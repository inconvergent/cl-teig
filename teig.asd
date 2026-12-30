;;;; QQQ: teig, the map layer stad and campus share (docs/PLAN.md): a map form in lisp data, the
;;;; vector operations on it, and generators that work inside a patch. the files in the order they
;;;; use each other, each only what comes before it.

(asdf:defsystem #:teig
  :description "a map form in lisp data for real and generated places: areas, roads, footprints, trees and patches, and generators inside patches"
  :depends-on (#:veq #:gmsh)
  :serial t
  :encoding :utf-8
  :pathname "src/"
  :in-order-to ((asdf:test-op (asdf:test-op #:teig/tests)))
  :components ((:file "packages") (:file "grid") (:file "form") (:file "io") (:file "resolve") (:file "import") (:file "patch") (:file "gen")))

(asdf:defsystem #:teig/tests
  :depends-on (#:teig #:prove)
  :perform (asdf:test-op (o s) (uiop:symbol-call '#:teig-tests '#:run-tests))
  :pathname "test/"
  :serial t
  :components ((:file "run")))
