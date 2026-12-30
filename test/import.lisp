;;;; QQQ: stad's old formats read into the map form (import.lisp): test/data/small.txt (a vectors
;;;; file) and small.cor (a sheet's corrections) in the frame of their box's corner.

(in-package #:teig-tests)

(plan 18)

(defparameter *o* '(278700 6682100))
(defun data (name) (asdf:system-relative-pathname :teig (format nil "test/data/~a" name)))
(defun warnings (fn)
  "QQQ: (values fn's value, the texts of the warnings it gave)."
  (let ((ws nil))
    (values (handler-bind ((warning (lambda (w) (push (princ-to-string w) ws) (muffle-warning w)))) (funcall fn)) (reverse ws))))

(is (mapcar #'teig::-decimal '("279570.55" "-1.5e2" "3" ".5" "+2." "1.2.3" "-" "e5" "1e" "12,5" ""))
    '(5591411/20 -150 3 1/2 2 nil nil nil nil nil nil) "numbers exactly, words that are none nil")

(let* ((m (teig:import-vectors (data "small.txt") :crs "EPSG:25833" :origin *o*))
       (fs (teig:layer-features (first (teig:map-layers m)))))
  (destructuring-bind (w1 w2 r1 r2 a c) fs
    (is (mapcar #'teig:ft-type fs) '(:building :building :road :road :area :cover) "a feature a line")
    (is (list (teig:map-get m :crs) (teig:map-get m :origin) (teig:layer-name (first (teig:map-layers m)))) (list "EPSG:25833" *o* :map) "the header, one layer")
    (is (list (teig:ft-id w1) (teig:ft-get w1 :ref) (teig:ft-get w1 :kind) (teig:ft-get w1 :levels) (length (teig:ft-get w1 :loops)))
        '("w1" "7" :retail 2 2) "a footprint: its id, number, kind, levels, outline and hole")
    (is (list (teig:ft-get w2 :ref) (teig:ft-get w2 :levels) (getf (teig:ft-props w2) :kind)) '(nil nil :garage) "- for none: no key")
    (is (length (teig:ft-get w2 :loops)) 2 "its id again (a relation's outlines): its rings after the others")
    (is (coerce (first (teig:ft-get w2 :loops)) 'list) '(20d0 0d0 25.5d0 0d0 25.5d0 4.25d0 20d0 4.25d0) "in the map's frame, exactly")
    (is (list (teig:ft-id r1) (teig:ft-id r2) (teig:ft-get r1 :surface) (teig:ft-get r1 :w) (teig:ft-get r1 :source) (aref (teig:ft-get r1 :line) 0))
        '("r1" "r2" :asphalt 6.5d0 :nvdb -1.5d0) "roads: ids in their order, a line")
    (is (list (teig:ft-get a :kind) (teig:ft-get c :kind) (aref (first (teig:ft-get c :loops)) 0)) '(:parking :forest -100d0) "an area, a cover"))
  (is (with-output-to-string (s) (teig:write-map (teig:read-map (make-string-input-stream (with-output-to-string (s) (teig:write-map m s)))) s))
      (with-output-to-string (s) (teig:write-map m s)) "written, read and written: the same")
  (multiple-value-bind (l ws) (warnings (lambda () (teig:import-corrections (data "small.cor") :origin *o* :base m :from "small.cor")))
    (let ((fs (teig:layer-features l)))
      (flet ((f (id) (find id fs :key #'teig:ft-id :test #'equal)))
        (is (list (teig:layer-name l) (teig:layer-props l)) '(:edits (:from "small.cor" :site "small")) "the layer: its source and its sheet's site")
        (is (mapcar (lambda (f) (list (teig:ft-type f) (teig:ft-id f))) fs)
            '((:delete "w2") (:building "w1") (:building "new-1") (:building "new-1-p1") (:clear "clear-1") (:delete "r1") (:road "road-1"))
            "a feature an edit, an unroad the delete of its road")
        (is (teig:ft-props (f "w1")) '(:h 6.9d0 :roof :flat) "tags: numbers and keywords")
        (is (list (teig:ft-get (f "new-1-p1") :of) (teig:ft-get (f "clear-1") :ground) (teig:ft-get (f "road-1") :surface) (teig:ft-get (f "road-1") :w))
            '("new-1" :meadow :gravel 2) "a part's host, a clear's ground, a road's surface")
        (is (coerce (teig:ft-get (f "new-1") :ridge) 'list) '(40d0 5d0 50d0 5d0) "a ridge line its building's")
        (is ws '("no road of the map's from E 278730.00 N 6682100.00 to E 278731.00 N 6682120.00 to unroad"
                 "text 'h=3' at E 278700.0 N 6682130.0: in no outline" "a down line in nobody, which has none")
            "warned: an unroad off every road, the sheet's warnings as read, then a line in nothing")
        (setf (teig:map-layers m) (append (teig:map-layers m) (list l)))
        (multiple-value-bind (all gone) (teig:resolve m)
          (is (list (mapcar #'teig:ft-id all) (mapcar #'teig:ft-id gone))
              '(("w1" "r2" nil nil "new-1" "new-1-p1" "clear-1" "road-1") ("w2" "r1")) "resolved: the gone go, the new come last")))))
  (ok (handler-case (progn (teig:import-corrections (data "small.cor") :origin '(0 0) :base m) nil) (error () t)) "corrections in another frame than the map's: an error"))

(finalize)
