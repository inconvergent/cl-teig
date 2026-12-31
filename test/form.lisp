;;;; QQQ: the map form (form.lisp, io.lisp): reading test/data/small.map, writing it back to the
;;;; same text, numbers to the cm, and what the reader refuses.

(in-package #:teig-tests)

(plan 23)

(defparameter *small* (asdf:system-relative-pathname :teig "test/data/small.map"))
(defun text (m) (with-output-to-string (s) (teig:write-map m s)))
(defun from (string) (teig:read-map (make-string-input-stream string)))
(defvar *hit* nil)

(let* ((m (teig:read-map *small*))
       (fs (teig:layer-features (first (teig:map-layers m))))
       (w1 (first fs)) (r1 (second fs)) (rings (teig:ft-get w1 :loops)))
  (is (teig:map-get m :name) "small" "the header")
  (is (teig:map-get m :origin) '(278700 6682100) "the origin, E N")
  (is (mapcar #'teig:layer-name (teig:map-layers m)) '(:map :edits) "the layers, in order")
  (is (mapcar #'teig:ft-type fs) '(:building :road :area) "the map layer's features")
  (is (list (teig:ft-id w1) (teig:ft-get w1 :kind) (teig:ft-get w1 :levels) (teig:ft-layer w1)) '("w1" :retail 2 :map) "a footprint's keys")
  (ok (and (= (length rings) 2) (every (lambda (r) (typep r 'veq:dvec)) rings)) "its loops are dvecs, the outline and a hole")
  (is (aref (first rings) 2) 10d0 "a ring's numbers are doubles")
  (ok (typep (teig:ft-get r1 :line) 'veq:dvec) "a road's line is a dvec")
  (is (teig:ft-get r1 :w) 6.5d0 "a number read as a double")
  (is (text m) (uiop:read-file-string *small*) "written back, the same text")
  (is (text (from (text m))) (text m) "read and written again, the same text"))

(is (text (teig:tmap (list (teig:layer :g (list (teig:feature :road :line '(1.23456 -0.004 12.3 0.016 -1.996 7)))))))
    (format nil "(:map~% (:layer :g~%  (:road :line (1.23 0 12.3 0.02 -2 7))))~%")
    "geometry to the cm, no trailing zeros")

(let ((j (teig:join-maps (list (from "(:map :name a :origin (1 2) (:layer :m))") (from "(:map :name b :origin (1 2) (:layer :e))")))))
  (is (list (teig:map-get j :name) (mapcar #'teig:layer-name (teig:map-layers j))) '(:a (:m :e)) "joined: the first's header, the layers in order"))
(let ((j (teig:join-maps (list (from "(:map :origin (1 2))") (from "(:map :origin (11 3) (:layer :e (:area :loops ((0 0 1 0 1 1))) (:road :w 2 :line (0 0 5 5))))")))))
  (is (text j) (format nil "(:map :origin (1 2)~% (:layer :e~%  (:area :loops ((10 1 11 1 11 2)))~%  (:road :w 2 :line (10 1 15 6))))~%")
      "a map in another frame moved into the first's"))

(is (teig:map-get (from "(:map :name small)") :name) :small "a bare word reads as a keyword")
(is-error (from "(:map :name 'x)") 'error "a quote is not data")
(ok (progn (ignore-errors (from "(:map :a #.(setf teig-tests::*hit* t))")) (not *hit*)) "#. is not evaluated")
(is-error (from "(:map :a #S(:tmap))") 'error "#S makes nothing")
(is-error (from "(:area :loops ((0 0 1 0 1 1)))") 'error "a map is (:map ...)")
(is-error (from "(:map (:layer :m (:area :loops ((0 0 1 0)))))") 'error "a ring has three points or more")
(is-error (from "(:map (:layer :m (:area :id \"a\" :kind)))") 'error "a feature's keys have values")
(is-error (from "(:map (:layer :m (\"area\" :id \"a\")))") 'error "a feature's type is a keyword")
(is-error (from "(:map (:layer :m (:area :id a)))") 'error "an id is a string")

(finalize)
