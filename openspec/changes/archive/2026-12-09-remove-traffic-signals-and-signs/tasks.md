# Tasks

## 1. Remove signals and signs from the builder

- [x] 1.1 Delete `_build_signals()`, `_build_signs()` and `_sign_ground_y()` from
  `scenario_builder.gd`, and remove their calls in `build()`. Verify the project
  parses and `M_signal_body`/`M_sig_*`/`M_sign_*` meshes are absent from the scene.
- [x] 1.2 Drop the signal/sign loops from `_near_urban_furniture()` (keep the lamp
  loop). Verify trees still avoid lamp masts and the scene builds.
- [x] 1.3 Remove `signals`/`signs` from the `stats` dictionary and from
  `scenario_world.scenario_summary()` (format string + args). Verify the summary
  text no longer contains "semáforos"/"placas" and no other code reads those stats.
- [x] 1.4 Remove sign_* keys from `VISIBILITY_RANGE_KEYS` and any signal/sign keys
  from surface config lists. Verify no dangling key remains (`grep` clean).

## 2. Remove specs, materials and dead primitives

- [x] 2.1 Delete `signal_specs()` and `sign_specs()` from `scenario_plan.gd`. Verify
  no references remain outside this change.
- [x] 2.2 Remove signal/sign materials from `scenario_kit.gd` (`signal_body`,
  `signal_red/amber/green`, `sign_pole/red/white/blue/green/yellow`) and the `pole`
  material (used only by signals). Keep `lamp_pole`/`lamp_lens` and `_emissive()`
  (still used by lamps). Verify no references remain.
- [x] 2.3 Remove `disc()`, `plate()`, `triangle_sign()` from `scenario_mesh.gd`
  (used only by signals/signs; verified by grep). Verify no callers remain and the
  project parses.
- [x] 2.4 Update the stale comment in `tools/measure_performance.gd` that mentions
  signals/signs.

## 3. Tests and verification

- [x] 3.1 Replace validation items 20–23 in `tools/validate_scenario.gd` with: (a)
  zero signals, (b) zero signs, (c) lamp pole/lens meshes present, (d) lamp count
  equals `lamp_specs().size()`. Verify `validate_scenario.gd` reports the new items
  PASS.
- [x] 3.2 Run `./run_tests.sh` and confirm all suites pass with zero `[FAIL]`
  (foundation, movement, scenario, runtime, time, atmosphere, occlusion).
- [x] 3.3 Capture the intersection/avenue with `tools/capture_scenario.gd` (or a
  small capture) and confirm visually: no signals, no signs, poles remain.
- [x] 3.4 Measure performance (`tools/measure_performance.gd`) and confirm draw
  calls/primitives drop (fewer meshes) with no regression.
- [x] 3.5 Update `docs/` with a short report (what was removed, lamps preserved,
  before/after counts and captures).

## Workflow follow-up

- Archive the change after review requirements are satisfied.
- Prior changes `fix-sidewalk-corners-and-drain` and
  `fix-corner-gutter-band-and-remove-markings` are still unarchived; archive them
  too so `openspec/specs/` gets the capabilities.
