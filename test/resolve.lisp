;;;; QQQ: resolving a map's layers (resolve.lisp), on test/data/small.map and small maps made here.

(in-package #:teig-tests)

(plan 11)

(defun ids (fs) (mapcar #'teig:ft-id fs))
(defun keys (f) (loop for k in (teig:ft-props f) by #'cddr collect k))
(defun area (id) (teig:feature :area :id id :loops '((0 0 1 0 1 1))))

(let ((m (teig:read-map (asdf:system-relative-pathname :teig "test/data/small.map"))))
  (multiple-value-bind (fs gone) (teig:resolve m)
    (let ((w1 (first fs)))
      (is (ids fs) '("w1" nil "new-1") "the road went, the new building came last")
      (is (list (teig:ft-get w1 :h) (teig:ft-get w1 :kind) (length (teig:ft-get w1 :loops))) '(6.9d0 :retail 2) "an amended footprint has the keys of both")
      (is (keys w1) '(:ref :kind :levels :loops :h :roof :ridge) "the old keys first, then the new")
      (is (list (teig:ft-layer w1) (teig:ft-layer (teig:ft-prior w1)) (teig:ft-get (teig:ft-prior w1) :h)) '(:edits :map nil) "its prior is the map's")
      (is (list (ids gone) (teig:ft-type (teig:ft-prior (first gone)))) '(("r1") :road) "gone: the delete, its prior the road")))
  (multiple-value-bind (fs gone) (teig:resolve m :layers '(:map))
    (is (list (ids fs) gone (teig:ft-get (first fs) :h)) '(("w1" "r1" nil) nil nil) "the map layer alone")))

(let ((m (teig:tmap (list (teig:layer :map (list (area "a") (area "b")))
                          (teig:layer :edits (list (teig:feature :delete :id "a") (area "a")))))))
  (is (ids (teig:resolve m)) '("b" "a") "deleted, then made again: it comes last"))

(is (ids (teig:resolve (teig:tmap (list (teig:layer :map (list (area "a") (teig:feature :road :line '(0 0 1 1)) (area "a")))))))
    '("a" nil) "two of one id in a layer: the second amends the first; features without ids stay")

(ok (handler-case (progn (teig:resolve (teig:tmap (list (teig:layer :edits (list (teig:feature :delete :id "x")))))) nil)
      (warning () t))
    "deleting what is not there warns")

(is-error (teig:resolve (teig:tmap (list (teig:layer :map (list (area "a"))) (teig:layer :edits (list (teig:feature :road :id "a" :line '(0 0 1 1)))))))
          'error "an amend of another type is an error")

(is (teig:ft-get (first (teig:resolve (teig:tmap (list (teig:layer :map (list (area "a")))
                                                         (teig:layer :edits (list (teig:feature :area :id "a" :loops '((5 5 6 5 6 6))))))))) :loops)
    (list (make-array 6 :element-type 'double-float :initial-contents '(5d0 5d0 6d0 5d0 6d0 6d0)))
    :test #'equalp "an amend's loops replace the old")

(finalize)
