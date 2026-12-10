# Proposal

## Why

The scenario still places traffic signals (semáforos) and vertical traffic signs
(placas) at the intersection and along the avenue. The user wants these removed so
the streets keep only the lighting poles (postes). Signals and signs are decorative
clutter that is not wanted in the current scene.

## What Changes

- **Remove all traffic signals** (mast + arm + tricolor head + lenses + their
  collision boxes) from the scenario.
- **Remove all vertical traffic signs** (stop, orientation, pedestrian, speed-limit
  plates, their posts and collision boxes) from the scenario.
- **Keep the lighting poles (postes) untouched** — `_build_lamps()`, lamp specs,
  lamp materials and lamp collision stay exactly as they are.
- Remove the now-dead signal/sign materials, specs, mesh builders, helpers, surface
  config keys, stats counters and HUD summary fields so nothing is left unused.
- Update the affected tests (signals/signs presence checks) to assert their absence
  and the presence of the poles.

## Capabilities

### New Capabilities

- `street-furniture`: the contract for what street furniture the scenario places at
  the intersection and along the avenue — currently only lighting poles, with no
  traffic signals and no vertical traffic signs.

### Modified Capabilities

None. `openspec/specs/` holds no archived capability specs (previous changes are
still unarchived), so this introduces a focused capability rather than editing one.

## Impact

- `scripts/scenario/scenario_builder.gd` — remove `_build_signals()`,
  `_build_signs()`, `_sign_ground_y()`, their calls, stats counters, surface/LOD
  keys; drop signal/sign loops from `_near_urban_furniture()`.
- `scripts/scenario/scenario_plan.gd` — remove `signal_specs()` and `sign_specs()`.
- `scripts/scenario/scenario_kit.gd` — remove signal/sign materials (and any helper
  used only by them).
- `scripts/scenario/scenario_mesh.gd` — remove `disc`, `plate`, `triangle_sign`
  primitives if nothing else uses them.
- `scripts/scenario/scenario_world.gd` — update `scenario_summary()` to drop the
  signals/signs counts.
- `tools/validate_scenario.gd` — replace items 20–23 with "no signals, no signs,
  poles present".
- `tools/measure_performance.gd` — update the stale comment (cosmetic).
- No new assets or dependencies. Lamps, roads, sidewalks, drains and bike lane are
  unchanged. No public API change.
