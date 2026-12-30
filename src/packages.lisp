;;;; QQQ: teig's packages (teig.asd): teig/grid, the grid tools teig and campus share, and teig,
;;;; the map layer stad and campus share.

(defpackage #:teig/grid
  (:use #:common-lisp)
  (:export
    #:*dirs* #:*n4* #:*n8* #:do-cells #:do-box #:near #:-perps
    #:cells-where #:cells-rect #:nearest #:cells-centre #:vote #:longest #:tally #:in-rect? #:sliver? #:grid-of
    #:-runs #:axis-runs #:sweep-edges #:pieces #:largest-piece #:cell-pieces #:rects #:-largest-rect
    #:dist #:spread #:-dilate #:-erode #:open-grid #:ring-fill! #:absorb! #:grow-fronts! #:route
    #:-shuffle #:pick-top #:row-of #:sorted-keys #:ensure-gethash #:rle #:unrle
    #:uv->xy #:frame2 #:edge0 #:axis-frame #:-strip #:-divide #:-signed-area #:-ccw #:-do-window #:-local
    #:*par* #:rf #:ri #:chance? #:weighted #:clamp #:fill-grower #:stamp-grower
    #:door-strip #:door-cands #:pick-doors #:zones #:*mask-ops* #:mask-op)
  (:documentation "QQQ: the tools the automata share, on 2d arrays indexed (x y), the draws, the
stamp grower, doors, zones and the mask ops: campus's, moved here (src/grid.lisp's top).
campus.core uses it and exports its names again."))

(defpackage #:teig
  (:use #:common-lisp #:teig/grid)
  (:export
    #:feature #:feature-p #:ft-type #:ft-id #:ft-props #:ft-layer #:ft-prior #:ft-get
    #:layer #:layer-p #:layer-name #:layer-props #:layer-features
    #:tmap #:tmap-p #:map-header #:map-layers #:map-get
    #:*loops-keys* #:*line-keys* #:read-map #:parse-map #:write-map #:resolve
    #:*paint-order* #:patch #:patch-p #:patch-feature #:patch-ox #:patch-oy #:patch-ux #:patch-uy #:patch-cell
    #:patch-nx #:patch-ny #:patch-in
    #:patch-at #:patch-gates #:patch-xy #:patch-ij #:patch-loops #:patch-line
    #:*gen-params* #:generate)
  (:documentation "QQQ: a map form in lisp data (areas, roads, footprints, trees, patches in
layers), the vector operations on it, and generators that work inside a patch and give back map
features: docs/PLAN.md."))
