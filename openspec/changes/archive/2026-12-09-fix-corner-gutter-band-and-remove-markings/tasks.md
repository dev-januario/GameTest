# Tasks

## 1. Full corner gutter band

- [x] 1.1 In `_build_asphalt()`, shrink the intersection asphalt box from
  `x[-8,8] × z[-16.1,16.1]` to `x[-8,8] × z[-AVE_BIKE_OUTER, AVE_BIKE_OUTER]`
  (i.e. `z[-4.6,4.6]`), keeping `y = ROAD_Y`. Verify with a surface-stack probe that
  at `(6.01,14.11)` and `(6.5,13.8)` the topmost surface is `curb` (gutter), not
  `asphalt`, and that the gutter band is concrete along the whole arc (sample ~every
  15°).
- [x] 1.2 Confirm no grass is exposed after shrinking: sample the corner square at all
  four intersections and assert zero `ground`/`terrain` top samples (extend/reuse the
  44am probe). Verify `tools/validate_scenario.gd` item 44am still passes.
- [x] 1.3 Add a corner-gutter-full-arc regression to `tools/validate_scenario.gd`: for
  each corner, sample the arc gutter band and assert the topmost surface is concrete
  and never asphalt covering the gutter. Verify the new item reports PASS.

## 2. Remove painted markings, keep bike lane

- [x] 2.1 Delete the `_build_markings()` body and its call in `build()`; remove the
  now-unused marking helpers (`_strip_z`, `_strip_x`, `_dashes_z`, `_dashes_x`,
  `_add_zebra_across_x`, `_add_zebra_across_z`) if nothing else references them.
  Verify the project parses and `M_mark_white`/`M_mark_yellow` are absent.
- [x] 2.2 Remove marking materials from `scenario_kit.gd` (`marking_white`,
  `marking_yellow`, and `_marking_mat` if unused) and marking keys from
  `SURFACE_TILE_SIZE`, `SURFACE_NO_CAST_SHADOW`, `VISIBILITY_RANGE_KEYS`. Verify no
  references remain (`grep mark_white|mark_yellow` clean) and the scene builds.
- [x] 2.3 Delete the now-unused `CROSSWALK_STREET_Z`, `CROSSWALK_AVE_X`,
  `CROSSWALK_DEPTH` constants from `scenario_plan.gd` after confirming no remaining
  references. Verify `grep CROSSWALK` is clean outside this change.
- [x] 2.4 Confirm the bike lane is untouched: `_build_median()` / `_bike_strip()` and
  `M_bike` unchanged; verify the bike mesh still exists and its band matches
  `AVE_BIKE_INNER..AVE_BIKE_OUTER` at `ROAD_Y + 0.006`.
- [x] 2.5 Replace validation items 17–19 (`_test_markings`) with: (a) zero marking
  meshes exist, (b) `M_bike` exists and spans the expected band, (c) no marking
  constants are referenced. Verify `validate_scenario.gd` reports the new items PASS.

## 3. Full verification

- [x] 3.1 Run `./run_tests.sh` and confirm all suites pass with zero `[FAIL]`,
  including the corner (44am–44ao) and drain (44ap–44at) items (no regression).
- [x] 3.2 Capture close-ups of one corner (perspective + top-down) and the bike lane
  with `tools/capture_corners_drain.gd` (or a small capture) and confirm visually: the
  gutter band runs the full arc, no markings remain, the bike lane is intact.
- [x] 3.3 Measure performance (`tools/measure_performance.gd`) and confirm draw calls
  drop or stay flat (removing marking meshes) with no regression.
- [x] 3.4 Update `docs/` with a short report of the corner-gutter fix and the marking
  removal (cause, change, measurements, before/after captures).

## Workflow follow-up

- Archive the change after review requirements are satisfied.
- Note: the prior change `fix-sidewalk-corners-and-drain` is still unarchived; archive
  it first (or together) so `openspec/specs/` gets its capability.
