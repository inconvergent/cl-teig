; QQQ: THE MAP FORM. a map is lisp data, read and written as data (io.lisp):
;   (:map :name "nannestad" :crs "EPSG:25833" :origin (278700 6682100) :credit ("..." "...")
;    (:layer :map :from "nannestad_vectors.py"
;     (:building :id "w282119691" :ref "19209709" :kind :school :loops ((870.55 449.23 ...)))
;     (:road :id "r1" :surface :asphalt :w 6.5 :kind :enkel_bilveg_f :line (51.35 -107.24 ...)))
;    (:layer :edits :from "sheets/sentrum-edit.svg"
;     (:delete :id "r1")
;     (:building :id "w413990963" :h 6.9)))
; the header is a plist; :origin is the frame's E N in :crs. a layer is its name, a plist, then its
; features. a feature is its type, then a plist. values are keywords, strings, numbers and lists of
; them. geometry is in m in the map's frame, written to the cm: :loops is a list of rings (x y ...:
; an outline counter-clockwise, then its holes clockwise), each of *line-keys* one line. in memory
; each ring and line is a dvec (gmsh's loops).
; the layers apply in order (resolve.lisp): a feature with an id the map has amends that feature,
; and a :delete removes it.
(in-package #:teig)

(defparameter *loops-keys* '(:loops) "QQQ: the keys whose value is a list of rings.")
(defparameter *line-keys* '(:line :ridge :down) "QQQ: the keys whose value is one line.")

(defun -dvec (xs least what)
  "QQQ: xs (numbers x y ..., or a dvec) as a dvec of at least least points; what says whose."
  (let ((v (if (and (listp xs) (every #'realp xs))
               (make-array (length xs) :element-type 'double-float :initial-contents (mapcar (lambda (x) (float x 1d0)) xs))
               xs)))
    (unless (and (typep v 'veq:dvec) (evenp (length v)) (>= (length v) (* 2 least)))
      (error "teig: ~a: not ~d or more points (x y ...): ~s" what least xs))
    v))

(defun -geom (k v what)
  "QQQ: the value v of the key k, its geometry as dvecs; what says whose."
  (cond ((member k *loops-keys*)
         (unless (and v (listp v)) (error "teig: ~a: ~s is not a list of rings" what k))
         (mapcar (lambda (r) (-dvec r 3 what)) v))
        ((member k *line-keys*) (-dvec v 2 what))
        (t v)))

(defstruct (feature (:constructor -feature (type id props &optional layer prior)) (:conc-name ft-))
  "QQQ: a feature: its type (:building, :road...), its id (a string) or nil, its other keys (a
plist, geometry as dvecs), the name of the layer it is from, and the feature it amends or removes
(resolve's) or nil."
  type id props layer prior)

(defun feature (type &rest props)
  "QQQ: a feature of type with the keys props, :id among them or not; geometry as lists of numbers
or as dvecs."
  (let ((id (getf props :id)) (what (or (getf props :id) type)))
    (unless (keywordp type) (error "teig: a feature's type is a keyword, not ~s" type))
    (unless (and (evenp (length props)) (loop for k in props by #'cddr always (keywordp k)))
      (error "teig: ~a: not a plist: ~s" what props))
    (unless (or (null id) (stringp id)) (error "teig: ~a: an id is a string" what))
    (-feature type id (loop for (k v) on props by #'cddr unless (eq k :id) nconc (list k (-geom k v what))))))

(defun ft-get (f k &optional default)
  "QQQ: the value of the feature f's key k, or default."
  (if (eq k :id) (ft-id f) (getf (ft-props f) k default)))

(defstruct (layer (:constructor -layer (name props features)))
  "QQQ: a layer: its name (a keyword: :map, :edits, :generated...), its keys (a plist: :from...)
and its features."
  name props features)

(defun layer (name features &rest props)
  "QQQ: the layer name with features and the keys props; each feature's layer is name."
  (unless (keywordp name) (error "teig: a layer's name is a keyword, not ~s" name))
  (dolist (f features) (setf (ft-layer f) name))
  (-layer name props features))

(defstruct (tmap (:constructor tmap (layers &rest header)) (:conc-name map-))
  "QQQ: a map: its header (a plist: :name :crs :origin :credit...) and its layers, in order."
  header layers)

(defun map-get (m k &optional default) "QQQ: the value of the map m's header key k, or default." (getf (map-header m) k default))

(defun -moved (layer dx dy)
  "QQQ: a copy of layer with its features' geometry (*loops-keys*, *line-keys*) moved by dx dy, m."
  (flet ((mv (v) (let ((w (copy-seq v))) (loop for i from 0 below (length w) by 2 do (incf (aref w i) dx) (incf (aref w (1+ i)) dy)) w)))
    (-layer (layer-name layer) (layer-props layer)
            (mapcar (lambda (f) (-feature (ft-type f) (ft-id f)
                                          (loop for (k v) on (ft-props f) by #'cddr
                                                nconc (list k (cond ((member k *loops-keys*) (mapcar #'mv v)) ((member k *line-keys*) (mv v)) (t v))))
                                          (ft-layer f) (ft-prior f)))
                    (layer-features layer)))))

(defun join-maps (maps &aux (o (map-get (first maps) :origin)))
  "QQQ: one map of the layers of maps, in order, with the first's header: a map with another
:origin moved into the first's frame, so the layers are in one frame (to resolve as one)."
  (apply #'tmap (loop for m in maps for mo = (map-get m :origin)
                      nconc (if (or (equal mo o) (null mo) (null o))
                                (copy-list (map-layers m))
                                (let ((dx (float (- (first mo) (first o)) 1d0)) (dy (float (- (second mo) (second o)) 1d0)))
                                  (mapcar (lambda (l) (-moved l dx dy)) (map-layers m)))))
         (map-header (first maps))))
