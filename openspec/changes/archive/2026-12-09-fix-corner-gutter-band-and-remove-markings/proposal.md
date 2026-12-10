# Proposal

## Why

Two follow-up defects remain after the rounded-corner work:

1. **The corner gutter band is only half drawn.** Along the rounded curb return,
   the street gutter pan is visible only on the half nearer the straight approach.
   The other half — the part that curves around the corner — is missing from view.
2. **Road markings are all wrong except the bike lane.** The user reports that every
   painted marking (center lines, lane dividers, parking bays, stop lines, crosswalk
   zebras) is incorrect and should be removed. The red bike lane is the only marking
   that is right and must be kept.

Both are measured, not guessed — see the probe results recorded in `design.md`.

## What Changes

- **The corner gutter pan is drawn over its full arc, not half of it.**
  - Cause: the asphalt "intersection box" in `_build_asphalt()` fills
    `x[-8,8] × z[-16.1,16.1]` at road level (`y = ROAD_Y = 0.020`) and lies on top of
    the corner gutter pan (`curb`, `y ≈ 0.002–0.006`). That buries the half of the
    pan nearest the arc, so the concrete band visually "stops halfway".
  - Fix: shrink the intersection asphalt to the only region it must cover — the
    median/bike gap at `z[-4.6, 4.6]` (`x[-8,8]`) — so it no longer overlaps the
    corner gutter. The corner's asphalt fillet, sidewalk slab and gutter pan already
    cover the rest, so no grass is exposed.
- **All painted road markings removed; bike lane kept.**
  - Remove the white and yellow marking geometry (center double line, parking-edge
    line, dashed lane dividers, parking-bay ticks, stop lines, and all pedestrian
    crosswalk zebras) from the scenario.
  - Keep the red bike lane strip and its material untouched.
  - Remove the now-dead marking materials/constants/meshes so nothing is left unused.

## Capabilities

### New Capabilities

- `street-markings`: the contract for painted road-surface markings in the scenario
  — currently that the only painted lane surface is the bike lane, and no
  white/yellow line or crosswalk paint is generated.

### Modified Capabilities

None. `openspec/specs/` holds no archived capability specs (the previous change is
still unarchived), so this introduces a focused capability rather than editing one.
The corner-gutter repair is a defect fix inside the existing, not-yet-archived
`street-infrastructure` capability scope and is captured here as an ADDED requirement
in `street-markings` plus a note in the tasks; it does not change the durable
street-infrastructure contract.

## Impact

- `scripts/scenario/scenario_builder.gd` — shrink the intersection asphalt box in
  `_build_asphalt()`; remove the marking geometry in `_build_markings()` (and its
  helpers if unused); drop marking keys from surface config lists.
- `scripts/scenario/scenario_kit.gd` — remove the unused `marking_white` /
  `marking_yellow` materials (and the `_marking_mat` helper if unused).
- `scripts/scenario/scenario_plan.gd` — mark `CROSSWALK_*` constants as removed or
  unused (kept only if still referenced; otherwise deleted).
- `tools/validate_scenario.gd` — replace marking assertions (items 17–19) with
  assertions that no marking mesh exists and the bike lane is present; add a
  corner-gutter-full-arc check.
- No new assets or dependencies. Bike lane, curb, gutter, drains and sidewalks are
  unchanged. No public API change.
