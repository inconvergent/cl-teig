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
  `form.lisp` (the map form, features, layers, maps), `io.lisp` (reading and writing),
  `resolve.lisp` (layers applied in order).
- `test/`: a file per part, and `data/small.map`, a small map in the form.
- `docs/PLAN.md`: what teig is for, the owner's decisions, the milestones and the open questions.
