# teig

The map layer stad and campus share (teig: Norwegian for a strip or parcel of land). One map form
in lisp data for areas, roads, footprints, trees and patches, in layers: a site's own data, the
edits drawn on its sheets, and what generators make inside its patches. A map comes from a site
(stad's `sites/`), from a generator, or both: real surroundings with a patch generated in them.
stad and campus build and render it; teig depends on gmsh and veq only.

```
./run-tests.sh            # every test file, or ./run-tests.sh NAME ...
```

- `teig.asd`: the system and its tests. `src/`: its files, each one's top says how its part works:
  `grid.lisp` (the package `teig/grid`: the grid tools teig's generators and campus share, moved
  here from campus: grow, erode, pieces, spread, route; the draws; the stamp grower; doors;
  zones; the mask ops), `form.lisp` (the map form, features, layers, maps), `io.lisp` (reading
  and writing), `resolve.lisp` (layers applied in order), `import.lisp` (stad's vectors file and
  correction lines read into the form), `patch.lisp` (a patch's grid: what is in and round it, its
  gates, and cells back to loops and lines), `gen.lisp` (a generator in a patch: its rules as data,
  campus's steps, its layer).
- `test/`: a file per part, and in `data/` small inputs: `small.map` (the form), `small.txt` (a
  vectors file) and `small.cor` (a sheet's corrections); and `gen-1.map`, the generator's seed 1
  on its test patch, a reference.
- `docs/PLAN.md`: what teig is for, the owner's decisions, the milestones and the open questions.
