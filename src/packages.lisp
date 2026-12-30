;;;; QQQ: teig's package (teig.asd): the map layer stad and campus share.

(defpackage #:teig
  (:use #:common-lisp)
  (:export
    #:feature #:feature-p #:ft-type #:ft-id #:ft-props #:ft-layer #:ft-prior #:ft-get
    #:layer #:layer-p #:layer-name #:layer-props #:layer-features
    #:tmap #:tmap-p #:map-header #:map-layers #:map-get
    #:*loops-keys* #:*line-keys* #:read-map #:parse-map #:write-map #:resolve)
  (:documentation "QQQ: a map form in lisp data (areas, roads, footprints, trees, patches in
layers), the vector operations on it, and generators that work inside a patch and give back map
features: docs/PLAN.md."))
