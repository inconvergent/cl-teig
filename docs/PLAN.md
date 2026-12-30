# teig: plan

teig (Norwegian: a strip or parcel of land) is the map layer stad and campus share: one map form
in lisp data for areas, roads, footprints, trees and patches, the vector operations on it, and
generators that work inside a patch and give their results back as map features. A site's map is
read from its data (stad's sites) or made by a generator, or both: real surroundings with a patch
generated in them.

Written 2026-12-30. A copy is in `~/y/teig-plan-2026-12-30.md`.

## Decisions (the owner's, 2026-12-30)

- **Scope:** the shared map layer only: the map form, vector operations, generators inside patches.
  stad and campus use it. Their builders and renderers stay where they are.
- **Buildings a generator makes:** massing (footprint, height, roof) and a recipe key, so campus can
  build the full building (facades, interiors) later.
- **Generator output:** vectors (polygons and road centre lines), not painted cells.
- **Place:** its own folder, `~/x/teig`, linked from `~/common-lisp/teig`. stad and campus depend on it.
- **Site data:** the map form replaces stad's vectors file and correction lines in time (done in
  milestone 2, step 2).
- **Frame:** metres in a local frame. The map's header gives the CRS and the origin's E,N. campus
  converts its mm at its edge.
- **Depends on:** gmsh (loops, geometry) and veq only. Materials stay in campus/kit.

## The map form (settled in stage 1: `src/form.lisp`'s top)

```lisp
(:map :name "nannestad" :crs "EPSG:25833" :origin (278700 6682100)
      :credit ("OpenStreetMap contributors, ODbL" "Statens vegvesen NVDB, NLOD")
 (:layer :map :from "nannestad_vectors.py"
  (:building :id "w282119691" :ref "19209709" :kind :school :loops ((870.55 449.23 ...)))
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
- Geometry is in metres in the map's frame, written to the cm. `:loops` is a list of rings (the
  outline counter-clockwise, then its holes clockwise); `:line`, `:ridge` and `:down` are one line
  each. In memory each ring and line is a dvec, as gmsh's loops are.
- Layers are applied in order (`teig:resolve`). A feature whose id the map already has amends it:
  its keys over the old ones, the rest kept. `(:delete :id ...)` removes it. Each amended or
  removed feature keeps the old one as its prior, so stad can still clear the ground under a
  footprint that went or shrank. There is no separate `new` or `unroad`: a new building is one
  with a new id, and a road goes by its id.
- It is read as data: `#` is no macro character and the only symbols are keywords (a bare word reads
  as one). Anything else is refused. Site files are shared.
- It is written a feature a line, so a diff shows features. Written, read and written again, the
  text is the same.

## Milestone 1 (done 2026-12-30)

Dated, the commits have the numbers; each file's top says how its part works.

- **Stage 0:** the library: `teig.asd` (gmsh, veq), the package, README, this plan, the tests.
- **Stage 1, the form** (`src/form.lisp`, `io.lisp`, `resolve.lisp`): one struct for every
  feature (type, id, props with geometry as dvecs, its layer, its prior); `read-map`,
  `write-map`, `resolve`. Nannestad's 803 features read in 4 ms.
- **Stage 2, stad's inputs through teig:** an import of stad's vectors files and correction lines
  (gone in milestone 2, step 2d); numbers read exactly into the map's frame (279570.55 less 278700
  is 870.55); an OSM relation's outlines one feature.
- **Stage 3, patches** (`src/patch.lisp`, PATCHES): a patch feature's grid in its own frame (`in`,
  `at`, `gates`), and back to vectors (`patch-loops`, `patch-line`).
- **Stage 4, a first generator** (`src/gen.lisp`, GENERATORS and MASKS): `teig:generate` grows
  buildings, doors, plazas, paths and lawn zones in a patch by campus's steps, its rules data
  (`*gen-params*`, a patch's keys over them), its output a `:generated` layer; `test/gen.lisp`
  on a made-up patch, seed 1's `test/data/gen-1.map` the reference. Not in: plots, car roads,
  trees, heights. Tried in sentrum-edit's cleared-lots strip (`~/stad-suggestions/sentrum-g1..3`).

## Milestone 2: stad, campus and teig together (done 2026-12-30)

The owner's order: the shared code first, so the generator's next features (trees from campus's
spots, squares from its largest rect, plots) are no more copies of campus's code.

- **Step 1, one grid core** (`src/grid.lisp`, the package `teig/grid`): campus's grid tools moved
  to teig and teig's copies went: the tools (1a), one evaluator for the mask ops (1b:
  `*mask-ops*`, `mask-op`; each host its own terms), the draws (1c: `ri`, `rf`, `chance?`,
  `weighted`, a key read with `*par*`), the stamp grower (1d), doors (1e) and zones (1f).
  `gen-1.map` remade for veq's shuffle and campus's single-float draws.
- **Step 2, the sites on the map form:** the Python tools write the maps (`geosite.py`), a sheet
  is an edits layer (`sketch_read.py`), stad makes the edits with `resolve`; the import went (2d).
- **Step 3, campus builds from a teig map:** a generated building's `:recipe` is a campus house
  kind (3a); campus makes a world of a map's building (3b: `world/of-map`, `campus.lisp map=FILE
  building=ID`); `world->scene :into :place` builds into another scene (3c); stad builds the
  tile's recipe buildings with campus, the terrain holed under them (3d). Open from it: campus
  picks its own doors, so teig's plazas may face a wall; its roof towers rise over the map's `:h`
  (strip-b1: 16.2 m for 9.6 m); on a slope the uphill ground floor is partly under the ground;
  the IFC carries rooms and furniture too.

## Review after milestone 2 (2026-12-30)

- **B, the seams:** `teig/grid` keeps the grid tools, the rest of 1a's (`row-of`, `tally`,
  `sorted-keys`, `rle`, ...) went back to campus, whose layers use `teig/grid` themselves; `on?`,
  `bits` and `-num` shared (`mask-op` lost its `num` argument); `join-maps` (stad's corrections,
  campus's `map=`); 10 unused exports gone.
- **C, one tracer:** `teig/grid:cell-loops` traces a window's cells as loops on their edges, from
  each loop's first corner; `patch-loops` and stad's outlines use it. `gen-1.map` the same.
- **D, small folds:** `patch-line` simplifies with gmsh's `line/simplify` (teig's `-dp` gone);
  the generator's halo and box use `do-box` and `cells-rect`, its cleanup one `clear!`;
  `spread` lost its unused `:taken`. Tests and `gen-1.map` the same.

## Open questions

Answered: edits are layers (1); campus's code is shared, in `teig/grid` (3); sheets, campus
worlds and the far and horizon files moved in milestone 2 (5 to 7). Still open:

2. **Road ids.** Map roads are numbered in file order (`r1`, `r2`, ...); a sheet is read at build
   time, so its road deletes find their ids in the map as it is then. An edits layer kept in a file
   would want NVDB's and OSM's own ids from `nannestad_vectors.py`.
4. **Heights in a patch.** Flat. Later the host passes a height function (stad's DTM, campus's
   height field), so teig needs no rasters of its own.
