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

**Stage 2: stad's nannestad inputs through it.** Done 2026-12-30.
- `src/import.lisp` (OLD FORMATS at its top): `teig:import-vectors` reads a vectors file (all of
  them: the tile's, the far and horizon ones, every site's) into a map, one layer `:map`;
  `teig:import-corrections` reads a sheet's correction lines into an edits layer. Numbers are read
  exactly and moved into the map's frame (279570.55 less 278700 is 870.55), so a file and its map
  form give the same doubles. Kinds and surfaces become keywords, ids and names stay strings.
- The corrections' words become map features: `new` a building with a new id, `part` a building
  with `:of`, `unroad` the delete of the base map's road with those ends (rK), a road's `ground=`
  its `:surface`, `line ridge|down` its building's `:ridge` or `:down`; the sheet's `# warning:`
  lines are warned of.
- stad reads every vectors file through teig, and a map file (`.map`) for `vectors=` and
  `corrections=` (a map file's layers are then its edits). Its own text readers are gone; its
  structs (footprints, roads, areas, covers, corrections) are made from the features, so the
  rest of stad is as it was. Roads keep their ids, so an unroad is a delete by id.
- Tests: `test/import.lisp` on `test/data/small.txt` and `small.cor`.
- Check, every stad case through teig:
  - read with the old rounding (E as a double, less the origin), `check/cmp.sh check/reference`
    gives 0 different: the import and stad's structs from the features are what stad had;
  - read exactly, every case but `sketch` changes a little: a road edge on a cell's boundary now
    falls on it, not off it by the doubles' error near 280 km (6e-11 m). n1: lawn +4, asphalt -3,
    leaf -1 of 4.2 million faces; one building's label point 0.2 m over. The reference wants
    these runs' txt files if exact is kept;
  - nannestad's vectors file and the test sheet's corrections written as map files, n1 n2 n3 and
    c1 read from them are the same as from the files.
- Found on the way: jernbanetorget has an OSM relation of 11 outlines (r9311179), a line each
  with one id; resolving made it one footprint. The import joins them into one feature, and stad
  makes a footprint an outline again (by the rings' turn).
- The far and horizon vectors files stay as they are (read through the import too).

**Stage 3: patches.** Done 2026-12-30.
- `src/patch.lisp` (PATCHES at its top). A patch is a feature: `(:patch :id "strip" :loops (...))`,
  with `:dir` (radians from east) and `:cell` (0.6 m, campus's) if it wants other than its longest
  edge's direction and campus's cells.
- `teig:patch` makes its grid from a resolved map's features: square cells in the patch's frame
  (x along :dir, y to its left), covering the outline and 16 cells round it, 2d arrays indexed
  (i j) as campus's are:
  - `in`: 1 where a cell's middle is in the patch;
  - `at`: the feature at a cell's middle, of the types in `*paint-order*` (cover, area, clear, road
    within half its :w, building, tree), the later over the earlier;
  - `gates`: where the map's roads cross the patch's edge, the patch's cell nearest each crossing,
    in the order of the roads and along each.
- Back to vectors: `teig:patch-loops` traces the cells a test holds for on their edges: for each
  4-connected piece its outline (counter-clockwise) and holes (clockwise), its corners only, or
  those `gmsh:loop/simplify` keeps within tol. Pieces that touch at a corner stay apart.
  `teig:patch-line` makes a route of cells a line: its ends and turns, or a douglas-peucker of them.
- Tests: `test/patch.lisp` on a square (cells, frame, what is round it, gates, loops with a hole,
  pieces at a corner, a stair, routes) and on an L turned 30 degrees (its frame, its 174 cells, its
  loop the L again) and one given a :dir.
- Check at full size: sentrum-edit's clear-6 (the cleared-lots strip, 4756 m2, 5 corners) as a patch
  over nannestad's map (803 features): a 235 by 100 grid in 0.03 s, 13219 cells in it (4759 m2; corrected in stage 4,
  the first run read the ring as single floats, 0.3 m off).
  The three old buildings in it, traced back from their cells, are within 1.3% of their area; the
  patch traced back is 30 corners, and 5 within a cell. Gates: 6, but the road along the strip's
  top edge (r163) crosses it 3 times, and r230 clips a corner (2 gates 1.5 m apart). Stage 4 picks
  from them.

**Stage 4: a first generator, in the cleared-lots strip.** Done 2026-12-30.
- `src/grid.lisp`: campus's grid tools, copied (from campus/src/core/grid.lisp): grow and erode bit
  grids, steps to the nearest cell out of a set, cells spread apart, fronts grown at once, the
  cheapest route (dial's buckets; its arrays not kept), draws from `*random-state*`.
- `src/gen.lisp` (GENERATORS and MASKS at its top): `teig:generate` grows buildings and ground in a
  patch by campus's steps, cut down, each with a "from campus/src/..." note:
  - gates: the patch's, none 40 cells or less from one before it;
  - seeds on `:buildable`; the stamp grower (campus's shapes: bar, L, T, Z, plate...), every building
    at once, `:bldg-gap` apart; the cleanup (close, open, largest piece, too small dropped);
  - doors: those nearest a gate (campus's: near a core), with 8 cells of lawn before them; a plaza
    before each;
  - paths: each plaza joined to the gates or a path before it, nearest first (campus's net is its
    roads; here the map's roads come in at the gates), `:path-w` wide, kept off the map's roads
    (`:busy` costs more);
  - lawn zones (campus's, without its fields), each a kind of `:zones`; one with a `:surface` (a
    square's paving) is an area.
- Its rules are data: `teig:*gen-params*` (a plist, in cells), the patch feature's keys over them and
  the caller's over those; masks a subset of campus's language over the patch's grid (`:in :inset
  :map :ground :bldg :other :gate`, `:and :or :not :near :far :erode :open :close :largest
  :chance`); a recipe of `:footprints` puts its keys over the rest while its building grows. Draws
  from the seed alone (`sb-ext:seed-random-state`).
- Its layer `(:layer :generated :from (:patch id :seed s) ...)`: deletes of the map's buildings half
  or more in the patch; the patch an area (`:base-surface`, meadow); plazas and zones with a surface
  areas; paths roads (centre lines, out to the patch's edge at a gate); buildings with `:h`
  (`:storeys` of `:storey-h`), `:roof`, `:storeys`, `:recipe` (the `:footprints` row) and `:shape`.
  Areas and paths within `:tol` (0.6 m) of their cells, buildings their cells' corners.
- Not in: the plot grower (a patch has no plots; campus's come from its districts); car roads and
  parking lots (a zone kind with `:surface :asphalt` is a parking area); trees; heights (flat).
- stad: an edit layer's `:area` is a clear with its ground (`src/corrections.lisp`, 5 lines), so a
  map file with a generated layer builds with `corrections=`.
- Tests: `test/gen.lisp` (17), on a made-up patch (72 by 30 m, a road ending in it at each end, a
  building outside it and one in it): the layer's form, its buildings in the patch and apart (and
  from the map's), every plaza on a path to a gate, masks, a route, the same seed the same layer,
  seed 1's the reference `test/data/gen-1.map`.
- Check in the strip: sentrum-edit's clear-6 as the patch over nannestad's map with sentrum-a's
  edits but the strip's (clear-6, 8, 9, 10, new-2 to 4, 9 trees, 4 roads), so the generator sees a's
  L and roads round it: a 235 by 100 grid, 4 gates of 6 kept. Seeds 1, 2, 3, 0.05 to 0.1 s each: 3,
  2 and 4 buildings (T, plate, T; Z, plate; T, Z, Z, bar), 9.6 to 16 m. Each written as
  `~/stad-suggestions/sentrum-g<seed>.map` (a's edits outside the strip, then the generated layer)
  and rendered as a to c were (`sentrum-g<seed>-plan.png`; side by side: `sentrum-abc-g123.png`).
  stad builds them as a sheet's edits: new buildings, clears with a ground, roads.
- Found on the way: joining the gates to each other ran a path along the strip's west edge beside
  the footway just outside it; the map's roads join the gates already, so the plazas join them.
  Next to a to c the strips are plainer: no trees, no square between the buildings, paths only to
  the doors.

## Milestone 2: stad, campus and teig together

The order is the owner's (2026-12-30), chosen for code quality and for the work after it. The
steps come first, before the generator gets more features: each feature it wants next (trees from
campus's spots, squares from its largest rect, plots) would otherwise be one more copy of campus's
code, and two mask languages would drift. The old formats can wait: their import is exact and
tested. Each step ends with its checks and a suggested commit, and waits for the owner.

**Step 1: one grid core** (open question 3). Done 2026-12-30.
- 1a. campus's grid tools (`campus/src/core/grid.lisp`, every one: none reads a world) move to
  teig as the package `teig/grid` (`src/grid.lisp`). campus depends on teig, and campus.core uses
  `teig/grid` and exports its names as before, so no other campus file changes. teig's copies go
  (`dist`, `spread`, `route`, `-pieces`, `-shuffle`, `-pick-top`, `*steps*`). Draws come from veq's
  `rnd`, as campus's do; both draw from `*random-state*`.
  Checks: campus's check suite gives the same results as at its last commit; teig's tests pass.
  `gen-1.map` is remade once, as rnd's shuffle draws in another order.
  Done: campus's 41 cases the same as at its last commit and as its reference; with teig's old
  shuffle put back, `gen-1.map` is the same (so only the shuffle changed it); teig's tests pass.
- 1b. Masks: one evaluator in teig for the ops that combine masks (`:and :or :not :near :far
  :erode :open :close :largest :chance`), each host giving its own terms (campus its kinds,
  regions and levels; teig's generator `:map :ground :bldg :gate`). Only if it fits campus's terms
  (defterms, help, checks) cleanly; otherwise both stay, with the ops named alike.
  Done: it fits as campus's `*term-generic*` does. `teig/grid` has `*mask-ops*` (the 11 ops as
  campus's `*terms*` rows: op, args with types `:mask` and `:num`, doc) and `mask-op` (their grid,
  given the host's sub-form and number functions; args counted from the specs). campus's `-mask`
  sends them there and its `-mask-term` keeps its 15 terms; `term-ops` gives `:cell` both, so a
  world's masks are checked and `help terms` prints them as before. teig's generator keeps its 7
  terms and gains `:enclosed`. Checks: campus's 41 cases and its definition checks the same;
  teig's tests pass (2 new, on `mask-op`), `gen-1.map` unchanged.
- 1c. Draws: campus's `ri`, `rf`, `chance?` and `weighted` move to `teig/grid` (DRAWS), and
  teig's copies go (`-ri`, `-chance?`, `-pick`, `-weighted`). A key in a draw is read with
  `*par*`, the host's parameter lookup: campus sets it to its `par`, teig's `generate` binds it to
  its own, so `(ri :storeys)` reads as campus's does, and teig's parameters may be `(:one-of ...)`.
  Done 2026-12-30: campus's 41 cases the same as its reference; with teig's double-float draws put
  back, `gen-1.map` is the same, so only the single floats campus draws changed it, and it is
  remade once; teig's tests pass (2 new, on the draws).
- 1d. The stamp grower: campus's shapes (`-wings`, now `-stamp-rects`), `-notches`,
  `-fill-grower` and `-clamp` move to `teig/grid` (STAMPS) as `stamp-grower`, `fill-grower` and
  `clamp`, and teig's copies go. `(stamp-grower shape d at box free? take!)` places in a box (campus:
  the world, teig: the patch's cells); the caller draws the shape and `:wing-d` and keeps them.
  campus's plot grower uses `fill-grower` and its wing grower `clamp`. Done 2026-12-30: campus's 41
  cases the same as its reference, its definition checks the same; `gen-1.map` unchanged; teig's
  tests pass.
- 1e. Doors: campus's `door-strip`, its door scan and its pick move to `teig/grid` (DOORS) as
  `door-strip`, `door-cands` (every door at a building's cell, the host's `own?`, `out?` and
  score, each marked clear when `:door-clear` is out before it) and `pick-doors` (up to n, of the
  three best, 4 widths apart), and teig's `-door-strip` and its own scan go. campus prefers clear
  doors (a street front), teig takes only those. Done 2026-12-30: campus's 41 cases the same as its
  reference, its definition checks the same; `gen-1.map` unchanged; teig's tests pass.
- 1f. Zones: campus's zone split (the lawn's pieces, seeds spread apart, one at the first cell of
  each piece big enough that none fell in, grown at once) moves to `teig/grid` (ZONES) as `zones`,
  and teig's copy goes. Each host draws the kinds: campus by area, with a seed's own random state,
  and its fields; teig from `:zones`. The seedless pieces' seeds go in front (campus's order; teig
  appended them), which changes no zone of `gen-1.map`. Done 2026-12-30: campus's 41 cases the
  same as its reference, its definition checks the same; `gen-1.map` unchanged; teig's tests pass.
  Step 1 is done with it.

**Step 2: the sites on the map form.** Done 2026-12-30. The owner's choices (2026-12-30): the Python tools write
the form themselves; a sheet is read at build time into an edits layer; stad applies the edits
with teig's `resolve`; the far and horizon files move too, so the import goes. Each part ends with
its checks and a suggested commit.
- 2a. Site data: `geosite.py` writes and reads the form (`write_map`, `read_map`).
  `nannestad_vectors.py` writes each site's `dat/<stem>.map`, `<stem>_far.map` and
  `<stem>_horizon.map` (site.txt's key `map`, was `vectors`); `sketch.py`, `intensity.py` and
  `--check` read it. Checks: every site's three maps are, byte for byte, the text teig's import
  of today's vectors files gives (`write-map`); stad's check reference unchanged. The vectors
  files go. Done 2026-12-30: the 12 maps (4 sites, 803 to 13,296 features) the same text as
  teig's; read back, `read_map` gives the doubles the old readers gave (sketch.py's shapes,
  intensity.py's roads, `--check`'s outlines) and writes the same text again; stad's 8 cases the
  same as its reference. In git: the tile's map (`.gitignore`); the far and horizon maps not.
- 2b. Sheets: `sketch_read.py` prints an edits layer, `(:layer :edits :from SHEET :site NAME
  ...)`. An unroad is the delete of the road with those ends, its id found in the site's map.
  stad reads the layer as a map's. Checks: c1 unchanged; the sketch case's text is the new form
  (its reference remade once), the plain and mangled saves the same. Done 2026-12-30: for the
  test edit and nannestad's sheets (sentrum, sentrum-edit, a, b, c) the layer is, byte for byte,
  what teig's import made of the old lines; its warnings are the layer's `:warnings`, which stad
  prints; the site comes from the original sheet (a mangled save may lose its own); c1 as it was,
  the sketch reference remade, plain and mangled the same (the check leaves out `:from`).
- 2c. Corrections by resolve: the site's map and its edits layers are resolved once (amended
  features with their priors, and the deletes that removed one). `correct-tile!` works from the
  edited features; stad's own id table, `-cor-of` and the correction struct go. Footprints, roads
  and areas stay stad's structs (its working data). Checks: stad's reference unchanged. Done
  2026-12-30: `read-edits` resolves the tile's map with the edits layers (their names must not
  be the map's, their frame the map's); an edited feature is one of theirs, an amend one with a
  prior of the map's (a reshape: its loops not its prior's), and `gone` gives what each delete
  removed (a building or a road). `correct-tile!` takes them in the order resolve gives (amends
  where the map has them, new ones as drawn). A building changed by two layers is now one change
  (its roof over its last outline). Checks: c1 the same; nannestad's sheet and sentrum-b built at crop 400 by this and by the last
  commit give the same OBJ, IFC and building csv; stad's reference unchanged.
- 2d. The import goes: teig's `src/import.lisp` and its tests, stad's paths to the old formats.
  Checks: teig's tests pass; stad's reference unchanged. Done 2026-12-30: `src/import.lisp`,
  `test/import.lisp` and its data (`small.txt`, `small.cor`) gone; stad reads only map files
  (`vectors=`, `corrections=`: a map file, or a sheet) and its `-origin` and `read-map` went.
  teig's 70 tests pass (the import's 18 gone); teig, campus and stad compile clean; stad's 8
  cases the same. Step 2 is done with it.

**Step 3: campus builds from a teig map** (open question 6). A generated building's recipe key is
built by campus (facades, interiors) in a stad site, and a campus world's ground can come from a
map's features. The owner's choices (2026-12-30): campus builds a map's recipe buildings straight
into stad's scene (stad depends on campus); their massing is the map's, exactly (campus's steps
that change an outline are off for them: setbacks, overhangs, steps, cut corners, arcades,
bridges); a recipe names one of campus's house kinds; in a stad site stad builds the ground,
campus only the buildings, each on the lowest ground under it. The parts, each ending with its
checks and a suggested commit:
- 3a. teig: the recipe key. A generated building's `:footprint` is teig's row (`:row`, `:block`)
  and its `:recipe` a campus house kind: the generator's `:recipe` (`:office`), a patch's key
  over it. Checks: teig's tests (`gen-1.map` changes by the keys only); stad's reference unchanged.
  Done 2026-12-30: a row of `:footprints` may set `:recipe` too. teig's 70 tests pass, `gen-1.map`
  the same but the keys; stad reads no `:recipe` (it compiles clean, no case generates); the
  suggestion maps `~/stad-suggestions/sentrum-g1..3.map` moved to the keys.
- 3b. campus: a world from a map. A map's building with a recipe gets a world of its own: its
  frame along its longest edge, a corner its origin, the map's cell (0.6 m: a generated building's
  cells come back exactly); its footprint level 0's cells, its storeys and its house kind (an
  unknown one an error), the outline steps off; the ground round it from the map's areas and
  roads. The facts the map gives are marked made; campus's passes make the rest. `campus.lisp
  map=FILE building=ID` builds one alone. Checks: campus's 41 cases unchanged; sentrum-g1's three
  buildings built and rendered small.
  Done 2026-12-30: campus's `src/map/from-map.lisp` (`world/of-map`, `step/map-ground`) and
  `*map-passes*` (view.lisp): the world is the building's patch (teig's, `:edge-clear` cells
  round it), level 0 its cells; its storeys the map's, `ftf` its `:h` over them, the ground floor
  as tall; `*map-keys*` turn off moves, arcades, colonnades, corners, round ends, facade stairs
  and a level's cleanup; the map's areas and roads (by `:kind`, else surface) are `:map` ground
  regions painted after `step/ground` in place of the gates and roads, other buildings plinths.
  `map=` takes a.map,b.map, resolved as one map. Campus's 41 cases the same, a new case `map`
  (`gen-1.map`'s p-b1); sentrum-g1..3's nine buildings come back cell for cell (the cells the
  loop's area, the same corners, within 1.3 cm: the map's cm); g1's three rendered. Open: campus
  picks its doors, not the generator's, so teig's plazas may face a wall.
- 3c. campus: a world into another scene. `world->scene` can build into a given scene, through a
  placement (an offset, a turn, a base height) at campus's three gmsh calls, and only the
  buildings' builders. None by default. Checks: campus's cases unchanged.
  Done 2026-12-30: `(world->scene wd :into sc :place p)`. The placement is gmsh's own
  (`gmsh:make-place`), applied once to the verts the builders made (`tx-range!`), so the three
  gmsh calls are untouched and gmsh is unchanged. Into a scene, only the builders with a
  `:build` run (`levels`, `shells`): no ground, rims, road lines, fences or land, no ground pieces
  (benches, site lights, outdoor plants: the only pieces on level 0 in no building's cell) and no
  camera. Campus's materials that the scene lacks are added; the scene's own stay. Checks:
  campus's 42 cases the same. gen-1.map's p-b1 built into an empty scene (22084 verts, the
  building's alone, 49 ground pieces left out, no material missing); placed turned 90 degrees and
  moved, every vert is exactly where expected; a turned copy into campus's own scene, rendered.
- 3d. stad: recipe buildings by campus. The tile's buildings with a `:recipe` are built by campus
  (3b) into the tile's scene (3c), each on the lowest ground under it; stad's own massing leaves
  them out; the OBJ and IFC exports carry them. A check case with sentrum-g1. Checks: stad's
  other cases unchanged.
  Done 2026-12-30:
  - **Build:** stad depends on campus whole. `correct-tile!` keeps a recipe building out of the
    footprints and clears its DOM to the ground. stad's `src/recipes.lisp` builds each one in
    the crop with campus's new `world/from-map` (the world and its patch) into the tile's scene
    (`world->scene :into`), placed by gmsh's placement (the patch's corner from the map's frame
    into the tile's, its x direction, z at the lowest DTM along the outline). Its seed comes
    from its id.
  - **Terrain:** it has a hole where a recipe building stands: the outline's points are terrain
    points on the bare ground, no cell inside is a vert, and a triangle whose middle is inside
    is dropped. So the ground meets the walls and never shows in the rooms.
  - **Exports:** each building is a mesh read back from the scene, for the OBJ
    (`building_<id>`, a csv row) and the IFC (a "Generated building" proxy, a surface model per
    family).
  - **Other changes:** campus's `world->scene :into` now sets campus's templates over the
    scene's of the same name (stad's raw lamp families get campus's sky-scaled ones). teig
    exports `patch-ox`, `patch-oy`, `patch-ux` and `patch-uy`.
  - **Checks:** sentrum-g1's three buildings built (crop 200, about 25k verts each, under a
    second in all) and rendered; a new stad case `g1`; stad's other cases the same; campus's 42
    cases the same.
  - **Open:** campus's roof towers rise up to 1.5 storeys over the map's `:h` (strip-b1: 16.2 m
    for 9.6 m). On a slope the uphill side's ground floor is partly under the ground (strip-b1:
    up to 1.06 m). The IFC carries rooms and furniture too (22 MB for the g1 crop).

**Review, batch B (2026-12-30):** the seams with campus and stad.
- `teig/grid` keeps the grid tools; those of 1a's that are not (`row-of`, `tally`, `sorted-keys`,
  `ensure-gethash`, `rle`, `unrle`, `-divide`, `-signed-area`, `-ccw`) went back to campus, their
  only user. campus's layers use `teig/grid` themselves, and campus.core no longer exports its
  names again.
- Shared with campus: `on?` (inline, typed), `bits` (a bit grid where a test holds) and `-num`
  (a number or a parameter's key, read with `*par*`; was `-key`). `mask-op` reads its numbers
  with `-num`, so it lost its `num` argument; the generator its own `on?` and `num`.
- `join-maps`: one map of several maps' layers, the first's header, an error when their
  `:origin` differ; stad's corrections and campus's `map=` use it.

**Review, batch C (2026-12-30):** one cell-edge tracer. `teig/grid:cell-loops` traces the cells
of a window that a test holds for as loops on their edges (outlines counter-clockwise, holes
clockwise, cells touching only at a corner apart), each from its first corner in order, with a
cell on its left. `patch-loops` and stad's building outlines use it; the patch's tracer and
stad's (its start a corner with one edge, in hash order) are gone. The patch tests and
`gen-1.map` are the same; stad's outlines start at another corner, so simplifying and squaring
move them a little (about half fit the cells better, half worse; the median by 1 cm).
- 10 exports nobody outside teig used are gone (`feature-p`, `map-header`, `parse-map`,
  `*paint-order*` and the like).
- Checks: teig's tests (72, 2 new on `join-maps`), `gen-1.map` unchanged.

## Open questions

1. **Edits: layers or one merged map?** Layers, as suggested (stage 1).
2. **Road ids.** Map roads have no ids today: the sheet numbers them in file order, and `unroad`
   matches a road by its ends. Can nannestad_vectors.py keep NVDB's and OSM's own ids? Until it
   can: the file order (`r1`, `r2`, ...), as the sheet does. Stage 2's import turns an unroad into
   a delete of the road with those ends (done). Step 2 keeps the file order: a sheet is read at
   build time, so its unroads find their ids in the map as it is then. An edits layer kept in a
   file would want the sources' own ids.
3. **campus's code: copy or share?** Copied for milestone 1. Shared from milestone 2 (step 1): the
   code lives in teig and campus uses it.
4. **Heights in a patch.** Flat in milestone 1. Later the host passes a height function (stad's DTM,
   campus's height field), so teig needs no rasters of its own.
5. **Sheets.** When should sketch_read.py write the map form? In milestone 2's step 2 (2b): it
   prints an edits layer, which stad reads at build time.
6. **campus worlds.** When does campus build from a teig map (a world's ground from map features)?
   In milestone 2's step 3: a recipe building gets a world of its own, its ground from the map
   round it; in a stad site campus builds only the building, into stad's scene.
7. **The far and horizon vectors files.** Moved to the map form with the tile's (step 2, 2a), so the
   import can go.
