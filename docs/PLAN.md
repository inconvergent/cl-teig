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
- **Site data:** the map form replaces stad's vectors file and correction lines in time. The old
  readers stay until each site is moved over, with checks showing nothing changed.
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
  (:building :id "gen-1" :h 13 :roof :flat :recipe :row :loops (...))))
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

## Milestone 1

Each stage ends with its checks and a suggested commit, and waits for the owner.

**Stage 0: the empty library.** The folder, `teig.asd` (gmsh, veq), the package, README, this plan,
a tests system, the `~/common-lisp/teig` link. The owner runs `git init`.

**Stage 1: the form.** Done 2026-12-30.
- One struct for every feature: type, id, props (a plist, geometry as dvecs), the layer it came
  from, and its prior. What a type means is up to the host (stad builds buildings, roads, areas).
- `teig:read-map`, `teig:write-map`, `teig:parse-map`, `teig:resolve`.
- Tests: `test/form.lisp` (reading, writing back the same text, numbers to the cm, what is refused)
  and `test/resolve.lisp`.
- Check at full size: nannestad's vectors file (803 features), written in the form by a scratch
  script, reads in 4 ms, writes in 3 ms and gives the same text. The form is a little smaller
  than the vectors file (155 KB against 165 KB).

**Stage 2: stad's nannestad inputs through it.**
- Import the vectors file and the correction lines (as sketch_read.py writes them) into the map
  form. The old-format readers move into teig, so stad can drop them later.
- stad gets `vectors=` and `corrections=` on a map file, and loads it through teig.
- Check: `check/run.sh` and `check/cmp.sh check/reference` give 0 different, with the same site
  read from the map form.
- The far and horizon vectors files stay as they are for now.

**Stage 3: patches.**
- A patch feature: its loops, its frame (the long edge's direction, or one it is given), and its
  cell size (0.6 m, campus's).
- The patch's grid:
  - a cell grid in the patch's frame;
  - the mask of cells inside the patch;
  - the gates where the map's roads and paths cross its edge;
  - what is around it (footprints, roads, areas) as cells with their kinds.
- Back to vectors:
  - cell regions to polygons, traced on cell edges and simplified with `gmsh:loop/simplify`;
  - routes to centre lines.
- Tests on a square and on a rotated, non-rectangular patch.

**Stage 4: a first generator, in the cleared-lots strip.**
- A small part of campus's map logic, copied with a "from campus/src/…" note, as campus did from
  office, and changed to work on a patch's grid:
  - building seeds and growth (the stamp and plot growers);
  - routes between the gates (roads, paths);
  - plazas at doors;
  - lawn zones.
- Its rules as data, a subset of campus's mask language over the patch's grid.
- Its output as a generated layer: footprints with h, roof and recipe; areas (park, plaza, parking);
  roads.
- stad builds these with what its corrections already do: new buildings, clears with a ground, roads.
- Check: a seed's output is a reference. Render the strip next to suggestions a–c.

## Open questions

1. **Edits: layers or one merged map?** Layers, as suggested (stage 1).
2. **Road ids.** Map roads have no ids today: the sheet numbers them in file order, and `unroad`
   matches a road by its ends. Can nannestad_vectors.py keep NVDB's and OSM's own ids? Until it
   can: the file order (`r1`, `r2`, ...), as the sheet does. Stage 2's import turns an unroad into
   a delete of the road with those ends.
3. **campus's code: copy or share?** Suggested: copy for milestone 1. Once the patch versions work,
   campus may move to teig's.
4. **Heights in a patch.** Flat in milestone 1. Later the host passes a height function (stad's DTM,
   campus's height field), so teig needs no rasters of its own.
5. **Sheets.** When should sketch_read.py write the map form? It can stay on correction lines until
   stage 2 has the import working.
6. **campus worlds.** When does campus build from a teig map (a world's ground from map features)?
   After milestone 1.
7. **The far and horizon vectors files.** Moved to the map form after the tile's file, or never.
