; QQQ: OLD FORMATS. stad's text files read into the map form, so a site's data and its sheets'
; corrections go through the one form until their tools write it. both are lines of words: E N
; (EPSG:25833, to the cm, moved into the map's frame: less its origin, exactly), other numbers,
; and words, which become keywords (kinds, surfaces) but for ids and names, strings; # a comment.
; THE VECTORS FILE (stad's tools/geodata/nannestad_vectors.py's: its top has the sources):
;   building OSM REF KIND LEVELS ring E N ... [hole E N ...]   (:building :id OSM :ref REF :kind
;                                     KIND :levels LEVELS :loops ...); REF, LEVELS - for none. an
;                                     OSM id again (a relation's outlines, a line each) is its
;                                     feature's: its rings after the others (outlines counter-
;                                     clockwise, each before its holes, clockwise)
;   road SURFACE W SOURCE KIND E N ...  (:road :id "rK" :surface :w :source :kind :line): rK the
;                                     road's place among them, from 1, as a sheet numbers them
;   area SURFACE SOURCE KIND ring ...   (:area :surface :source :kind :loops)
;   cover KIND ring ...                 (:cover :kind :loops): the horizon's land use
; THE CORRECTIONS (a sketch sheet's, stad's tools/geodata/sketch_read.py's), an edits layer:
;   sheet SITE W S E N                the layer's :site
;   delete OSM                        (:delete :id OSM)
;   building OSM [TAGS] [ring ...]    (:building :id OSM TAGS :loops): an amend
;   new NAME [TAGS] ring ...          (:building :id NAME TAGS :loops): a new id
;   part NAME of HOST [TAGS] ring ... (:building :id NAME :of HOST TAGS :loops)
;   clear, tidy, tree NAME [TAGS] ring ...  (:clear :id NAME TAGS :loops), :tidy's, :tree's
;   road NAME [TAGS] line E N ...     (:road :id NAME TAGS :line), its ground= :surface
;   unroad E N E N                    (:delete :id "rK"): the base map's road with these ends (5 cm,
;                                     either way round); one it has not is warned of
;   line ridge|down in NAME E N ...   NAME's :ridge or :down (its first)
;   # warning: TEXT                   warned of
; TAGS are words k=v before the first ring or line: v a number, else a keyword (h=16 roof=flat:
; :h 16 :roof :flat).
(in-package #:teig)

(defun -words (line) "QQQ: line's words, blanks apart." (remove "" (uiop:split-string line :separator '(#\Space #\Tab #\Return)) :test #'string=))
(defun -kw (w) "QQQ: the word w as a keyword." (intern (string-upcase w) :keyword))

(defun -decimal (w)
  "QQQ: the number the word w is, exactly (279570.55 is 5591411/20), or nil: a sign, digits, a
point and digits, an exponent (e: a sign and digits), nothing else."
  (let ((k 0) (n (length w)))
    (labels ((at? (&rest cs) (and (< k n) (member (char w k) cs :test #'char-equal) (incf k)))
             (sign () (cond ((at? #\-) -1) (t (at? #\+) 1)))
             (digits () ; QQQ: (values their integer, how many)
               (loop with v = 0 for d = (and (< k n) (digit-char-p (char w k))) while d
                     do (setf v (+ (* 10 v) d)) (incf k) count t into nd finally (return (values v nd)))))
      (let ((s (sign)))
        (multiple-value-bind (a na) (digits)
          (multiple-value-bind (b nb) (if (at? #\.) (digits) (values 0 0))
            (let ((e (if (and (plusp (+ na nb)) (at? #\e))
                         (let ((es (sign))) (multiple-value-bind (v nv) (digits) (if (plusp nv) (* es v) (return-from -decimal nil))))
                         0)))
              (when (and (plusp (+ na nb)) (= k n))
                (* s (+ a (/ b (expt 10 nb))) (expt 10 e))))))))))

(defun -num (w what)
  "QQQ: the word w's number: an integer, else a double; what says whose."
  (let ((r (or (-decimal w) (error "teig: ~a: ~s is not a number" what w)))) (if (integerp r) r (float r 1d0))))

(defun -pts (ws origin what)
  "QQQ: the words ws, E N ..., a dvec in the frame of origin (E N)."
  (unless (evenp (length ws)) (error "teig: ~a: an odd number of coordinates" what))
  (let ((v (make-array (length ws) :element-type 'double-float)) (o (mapcar #'rational origin)))
    (loop for w in ws for k from 0
          do (setf (aref v k) (float (- (or (-decimal w) (error "teig: ~a: ~s is not a number" what w)) (nth (mod k 2) o)) 1d0)))
    v))

(defun -rings (ws origin what)
  "QQQ: the words ws, ring E N ... [hole E N ...]..., a list of dvecs in the frame of origin."
  (unless (member (first ws) '("ring" "hole") :test #'string=) (error "teig: ~a: ~s, not ring" what (first ws)))
  (loop for (w . more) on ws
        when (member w '("ring" "hole") :test #'string=)
          collect (-pts (ldiff more (member-if (lambda (w) (member w '("ring" "hole") :test #'string=)) more)) origin what)))

(defun -ft (type &rest kv)
  "QQQ: a feature of type with the keys kv but those whose value is nil."
  (apply #'feature type (loop for (k v) on kv by #'cddr when v nconc (list k v))))

(defun -map-lines (fn in)
  "QQQ: (fn words line what) for each line of in (a stream, or a file's path) with words; what:
where it is, to say so."
  (flet ((each (s) (loop for line = (read-line s nil) for n from 1 while line
                         for ws = (-words line)
                         when ws do (funcall fn ws line (format nil "~a, line ~d" (if (streamp in) "the input" (namestring in)) n)))))
    (if (streamp in) (each in) (with-open-file (s in :external-format :utf-8) (each s)))))

(defun -comment? (ws) (char= (char (first ws) 0) #\#))

(defun import-vectors (in &rest header &key (origin '(0 0)) &allow-other-keys)
  "QQQ: the map of the vectors file in (a stream or a path: OLD FORMATS), one layer, :map, in the
frame of origin (E N); header its header (:origin, :crs...)."
  (let ((fs nil) (roads 0) (seen (make-hash-table :test #'equal)))
    (-map-lines (lambda (ws line what)
                  (declare (ignore line))
                  (block -line
                   (unless (-comment? ws)
                    (destructuring-bind (kind . more) ws
                      (flet ((opt (w) (unless (string= w "-") w)))
                        (push (cond ((string= kind "building")
                                     (destructuring-bind (osm ref k levels . rest) more
                                       (let ((old (gethash osm seen)) (rings (-rings rest origin what)))
                                         (if old
                                             (progn (setf (getf (ft-props old) :loops) (append (getf (ft-props old) :loops) rings))
                                                    (return-from -line))
                                             (setf (gethash osm seen)
                                                   (-ft :building :id osm :ref (opt ref) :kind (-kw k) :levels (when (opt levels) (-num levels what))
                                                                  :loops rings))))))
                                    ((string= kind "road")
                                     (destructuring-bind (surface w source k . rest) more
                                       (-ft :road :id (format nil "r~d" (incf roads)) :surface (-kw surface) :w (-num w what)
                                                  :source (-kw source) :kind (-kw k) :line (-pts rest origin what))))
                                    ((string= kind "area")
                                     (destructuring-bind (surface source k . rest) more
                                       (-ft :area :surface (-kw surface) :source (-kw source) :kind (-kw k) :loops (-rings rest origin what))))
                                    ((string= kind "cover") (-ft :cover :kind (-kw (first more)) :loops (-rings (rest more) origin what)))
                                    (t (error "teig: ~a: a line of ~s: building, road, area or cover" what kind)))
                              fs))))))
                in)
    (apply #'tmap (list (layer :map (nreverse fs))) (if (getf header :origin) header (list* :origin origin header)))))

(defun -ends? (line ax ay bx by &optional (tol 0.05d0))
  "QQQ: the dvec line runs from (ax, ay) to (bx, by), either way round, its ends within tol."
  (let ((n (- (length line) 2)))
    (flet ((at (k x y) (< (+ (expt (- (aref line k) x) 2) (expt (- (aref line (1+ k)) y) 2)) (* tol tol))))
      (or (and (at 0 ax ay) (at n bx by)) (and (at 0 bx by) (at n ax ay))))))

(defun import-corrections (in &key (origin '(0 0)) base (name :edits) from)
  "QQQ: the layer name (from: its :from) of the corrections in (a stream or a path: OLD FORMATS), in
the frame of origin (E N), an unroad's road found in the map base (resolved), which has it too."
  (when (and base (not (equal (map-get base :origin) origin)))
    (error "teig: corrections in the frame of ~a, the map's ~a" origin (map-get base :origin)))
  (let ((fs nil) (lines nil) (site nil)
        (roads (when base (remove :road (resolve base) :key #'ft-type :test-not #'eq))))
    (-map-lines
     (lambda (ws line what)
       (if (-comment? ws)
           (when (equal (second ws) "warning:") (warn "~a" (string-trim " " (subseq line (+ (search "warning:" line) 8)))))
           (destructuring-bind (kind &optional nm &rest more) ws
             (flet ((tagged (type id ws &rest kv)
                      (let* ((r (position-if (lambda (w) (member w '("ring" "hole" "line") :test #'string=)) ws))
                             (tags (loop for w in (subseq ws 0 r) for i = (position #\= w)
                                         for k = (if i (-kw (subseq w 0 i)) (error "teig: ~a: ~s is not a tag, k=v" what w))
                                         for v = (subseq w (1+ i))
                                         nconc (list (if (and (eq type :road) (eq k :ground)) :surface k)
                                                     (if (-decimal v) (-num v what) (-kw v))))))
                        (push (apply #'-ft type :id id (append kv tags (cond ((null r) nil)
                                                                             ((string= (nth r ws) "line") (list :line (-pts (nthcdr (1+ r) ws) origin what)))
                                                                             (t (list :loops (-rings (nthcdr r ws) origin what))))))
                              fs))))
               (cond ((string= kind "sheet") (setf site nm))
                     ((string= kind "delete") (push (feature :delete :id nm) fs))
                     ((member kind '("building" "new") :test #'string=) (tagged :building nm more))
                     ((string= kind "part") (tagged :building nm (cddr more) :of (second more)))
                     ((member kind '("clear" "tidy" "tree" "road") :test #'string=) (tagged (-kw kind) nm more))
                     ((string= kind "unroad")
                      (let* ((e (-pts (rest ws) origin what))
                             (r (find-if (lambda (r) (-ends? (ft-get r :line) (aref e 0) (aref e 1) (aref e 2) (aref e 3))) roads)))
                        (if r
                            (push (feature :delete :id (ft-id r)) fs)
                            (warn "no road of the map's from E ~{~a N ~a~^ to E ~} to unroad" (rest ws)))))
                     ((string= kind "line")
                      (unless (and (member nm '("ridge" "down") :test #'string=) (equal (first more) "in"))
                        (error "teig: ~a: a line is line ridge|down in NAME E N ..." what))
                      (push (list (-kw nm) (second more) (-pts (cddr more) origin what)) lines))
                     (t (error "teig: ~a: a line of ~s: sheet, delete, building, new, part, clear, tidy, tree, road, unroad or line" what kind)))))))
     in)
    (setf fs (nreverse fs))
    (loop for (k id pts) in (nreverse lines)
          for f = (find id fs :key #'ft-id :test #'equal)
          do (cond ((null f) (warn "a ~(~a~) line in ~a, which has none" k id))
                   ((not (ft-get f k)) (setf (ft-props f) (append (ft-props f) (list k (-dvec pts 2 id)))))))
    (apply #'layer name fs (loop for (k v) in `((:from ,from) (:site ,site)) when v nconc (list k v)))))
