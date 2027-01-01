# teig: plan

teig (Norwegian: a strip or parcel of land) is the map layer stad and campus share: one map form
in lisp data for areas, roads, footprints, trees and patches, the vector operations on it, and
generators that work inside a patch and give their results back as map features. A site's map is
read from its data (stad's sites) or made by a generator, or both: real surroundings with a patch
generated in them.

## Decisions (the owner's)

- **Scope:** the shared map layer only: the map form, vector operations, generators inside patches.
  stad and campus use it. Their builders and renderers stay where they are.
- **Buildings a generator makes:** massing (footprint, height, roof), a recipe key (a campus
  house kind) and the patch's `:campus` (campus's parameters), so campus builds the full building
  (facades, interiors). A patch's own keys go over the host's.
- **Generator output:** vectors (polygons and road centre lines), not painted cells.
- **Place:** its own folder, `~/x/teig`, linked from `~/common-lisp/teig`. stad and campus depend on it.
- **Site data:** the map form is stad's map and its sheets' edits.
- **Frame:** metres in a local frame. The map's header gives the CRS and the origin's E,N. campus
  converts its mm at its edge.
- **Depends on:** gmsh (loops, geometry) and veq only. Materials stay in campus/kit.
- **Shared code:** the grid tools teig's generators and campus both use are teig's (`teig/grid`),
  so a generator's next feature copies none of campus's code.

## The map form (`src/form.lisp`'s top)

```lisp
(:map :name "nannestad" :crs "EPSG:25833" :origin (278200 6681600)
      :credit ("OpenStreetMap contributors, ODbL" "Statens vegvesen NVDB, NLOD")
 (:layer :map :from "nannestad_vectors.py"
  (:building :id "w282119691" :ref "19209709" :kind :school :loops ((1370.55 949.23 ...)))
  (:road :id "r17" :surface :asphalt :w 6.5 :source :nvdb :kind :enkel_bilveg_f :line (...))
  (:area :surface :paving :source :osm :kind :parking :loops (...)))
 (:layer :edits :from "sheets/sentrum-edit.svg"
  (:delete :id "w617688594")
  (:building :id "w413990963" :h 6.9)
  (:building :id "new-1" :h 13 :loops (...)))
 (:layer :generated :from (:patch "strip" :seed 3)
  (:building :id "gen-1" :h 13 :roof :flat :recipe :office :footprint :row :loops (...))))
```

- A feature is a keyword, then a plist. Values are keywords, strings, numbers and lists of them.
- Geometry is in metres in the map's frame, written to the cm and read exactly into it (279570.55
  less 278200 is 1370.55). `:loops` is a list of rings (the outline counter-clockwise, then its
  holes clockwise); `:line`, `:ridge` and `:down` are one line each. In memory each ring and line
  is a dvec, as gmsh's loops are.
- Layers are applied in order (`teig:resolve`). A feature whose id the map already has amends it:
  its keys over the old ones, the rest kept. `(:delete :id ...)` removes it. Each amended or
  removed feature keeps the old one as its prior, so stad can still clear the ground under a
  footprint that went or shrank. There is no separate `new` or `unroad`: a new building is one
  with a new id, and a road goes by its id. `join-maps` joins maps' layers in order, a map in
  another frame moved into the first's.
- It is read as data: `#` is no macro character and the only symbols are keywords (a bare word reads
  as one). Anything else is refused. Site files are shared.
- It is written a feature a line, so a diff shows features. Written, read and written again, the
  text is the same.

## Open

Not planned; each its own step when wanted.

- **The generator, further:** trees (from campus's spots), squares (from its largest rect),
  plots, car roads, heights.
- **Road ids.** Map roads are numbered in file order (`r1`, `r2`, ...); a sheet is read at build
  time, so its road deletes find their ids in the map as it is then. An edits layer kept in a file
  would want NVDB's and OSM's own ids from `nannestad_vectors.py`.
- **Heights in a patch.** Flat. Later the host passes a height function (stad's DTM, campus's
  height field), so teig needs no rasters of its own.
- **A recipe building in stad:** campus picks its own doors, so teig's plazas may face a wall; its
  roof towers rise over the map's `:h` (strip-b1: 16.2 m for 9.6 m); on a slope the uphill ground
  floor is partly under the ground; the IFC carries rooms and furniture too.
