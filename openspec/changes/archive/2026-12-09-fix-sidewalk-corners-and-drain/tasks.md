# Tasks

## 1. Corner-return geometry in `ScenarioPlan`

- [x] 1.1 Add `CORNER_RADIUS` and `corner_return(sx, sz)` returning the arc center,
  both tangent points, and a sampled polyline (e.g. 8–16 segments) tangent to the
  street curb line (`|x| = STREET_ASPHALT_HALF`) and the avenue curb line
  (`|z| = AVE_CARRIAGE_OUTER`). Verify by asserting the first/last arc points equal
  the two tangent points within 1 mm and that every sample lies on the arc of radius
  `CORNER_RADIUS` around the center (a temporary `--headless` snippet is enough).
- [x] 1.2 Add `corner_slab_polygon(sx, sz)` returning the sidewalk corner polygon:
  arc samples on the roadway side plus the outer rectangle corners at
  `(±STREET_HALF, ±AVE_HALF)`. Verify the polygon is convex, has ≥ 5 vertices, and
  its area equals the old rectangular pad minus the rounded-corner cut (assert
  numerically).
- [x] 1.3 Verify no existing `ScenarioPlan` value changes: run
  `godot --headless --path . --script tools/validate_scenario.gd` and confirm items
  44a–44e, 44f and 44aj still pass (proves widths/profile untouched).

## 2. Paved, rounded intersection corners

- [x] 2.1 Extend the street curb runs in `_build_sidewalks()` to end at
  `z = ±(AVE_CARRIAGE_OUTER + CORNER_RADIUS)` and the avenue curb runs to end at
  `x = ±(STREET_ASPHALT_HALF + CORNER_RADIUS)`, keeping outward normals unchanged.
  Verify the two previously-missing curb-top bands are now concrete by probing
  `(6.10, 14.50)` and `(7.00, 13.70)` — topmost surface must be `curb`, not `ground`.
- [x] 2.2 Emit the arc curb between the two tangent points using the polyline from
  1.1 (via the polyline-capable `_curb_run`, or a loop of short `_curb_run` calls
  with radial outward normals). Verify a stack probe every ~15° along each of the
  four arcs returns `curb` as topmost surface and never `ground`.
- [x] 2.3 Replace the rectangular corner pad slab with the `corner_slab_polygon`
  from 1.2 triangulated at `CURB_H`. Verify a dense grid over all four corner
  squares returns only `sidewalk`/`curb` (zero `ground`/`terrain` samples), and that
  the slab still reaches `|x| = STREET_HALF` and `|z| = AVE_HALF`.
- [x] 2.4 Re-seat `_access_ramp()` inside the rounded polygon so it stays on
  concrete, and add arc-following collision boxes replacing the corner pad's single
  box. Verify `godot --headless --path . --script tools/validate_scenario_runtime.gd`
  still passes and a downward ray at the ramp center lands on concrete.
- [x] 2.5 Add regression checks to `tools/validate_scenario.gd` (new items after
  44al): (a) zero grass samples in each corner square, (b) rounded corner present
  (arc samples are concrete and the corner is not a right angle), (c) corner
  collision is walkable with no hole and no wall. Verify `validate_scenario.gd`
  reports all new items PASS.

## 3. Drain collar integrated into curb + gutter

- [x] 3.1 Rebuild the collar in `_build_drains()` so it is confined to the gutter
  band and follows the `curb_profile()` recessed heights (no flat quad at `ROAD_Y`,
  no surface over the asphalt). Verify at `(5.60, 18.30)` there is no `curb` surface
  at `y = ROAD_Y` and the lane-side collar edge is at `|lateral| ≥ street_asphalt_edge()`
  (i.e. `≥ 5.65`), not `5.58`.
- [x] 3.2 Close the curb-side edge of the collar against the curb face so there is
  no lip/step. Verify a stack probe across the curb-side edge shows a single
  continuous concrete transition (no gap and no duplicate coplanar surface).
- [x] 3.3 Confirm the opening still reads as recessed with the box bottom above the
  grass plane. Verify `DRAIN_DEPTH` keeps the box bottom `> GROUND_Y - 0.10` and a
  top-down + grazing probe inside the opening never returns `ground`.
- [x] 3.4 Add regression checks to `tools/validate_scenario.gd`: (a) no coplanar
  duplicate at the drain (extend the 44m idea to a drain sample), (b) collar inside
  the gutter band, (c) drain depth above the grass plane. Verify `validate_scenario.gd`
  reports all new drain items PASS.

## 4. Full-suite and visual verification

- [x] 4.1 Run `./run_tests.sh` and confirm every suite passes with zero `[FAIL]`,
  including the previously passing 44-series items (no regression).
- [x] 4.2 Capture before/after close-ups of one drain and all four corners
  (`tools/capture_scenario.gd` plus targeted cameras) and confirm visually: no
  collar plate/edge, no grass wedge at any corner, rounded corners, no z-fighting
  speckle.
- [x] 4.3 Measure performance with `tools/measure_performance.gd` and confirm
  draw calls / primitives remain near the documented baseline (≈240 draws /
  213k prims) with no regression.
- [x] 4.4 Update `docs/` with a short report of the corner-return and drain-collar
  fix (cause, change, measurements) and record the verified constants
  (`CORNER_RADIUS`, collar margin).

## Workflow follow-up

- Archive the change after the project's review requirements are satisfied.
- Verify the archived result (`openspec status`, specs updated).
