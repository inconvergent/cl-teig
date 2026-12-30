;;;; QQQ: teig's package (teig.asd): the map layer stad and campus share.

(defpackage #:teig
  (:use #:common-lisp)
  (:export
    #:feature #:feature-p #:ft-type #:ft-id #:ft-props #:ft-layer #:ft-prior #:ft-get
    #:layer #:layer-p #:layer-name #:layer-props #:layer-features
    #:tmap #:tmap-p #:map-header #:map-layers #:map-get
    #:*loops-keys* #:*line-keys* #:read-map #:parse-map #:write-map #:resolve
    #:import-vectors #:import-corrections
    #:*paint-order* #:patch #:patch-p #:patch-feature #:patch-cell #:patch-nx #:patch-ny #:patch-in
    #:patch-at #:patch-gates #:patch-xy #:patch-ij #:patch-loops #:patch-line
    #:*gen-params* #:generate)
  (:documentation "QQQ: a map form in lisp data (areas, roads, footprints, trees, patches in
layers), the vector operations on it, and generators that work inside a patch and give back map
features: docs/PLAN.md."))
