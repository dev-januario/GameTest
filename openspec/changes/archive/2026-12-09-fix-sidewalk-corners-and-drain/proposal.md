# Proposal

## Why

Two concrete-geometry defects remain visible in the 100 × 100 m scenario:

1. **Drains are not integrated with the sidewalk.** The boca-de-lobo collar is drawn
   as a flat ring at road level (`ROAD_Y = 0.020`) with the same `curb` material as
   the curb top, which sits at `CURB_H = 0.150`. The ring therefore reads as a plate
   laid on the asphalt instead of a notch cut into the curb, and it is coplanar with
   the asphalt, producing z-fighting speckle. The user sees "a border wider than the
   sidewalk's".
2. **Every intersection corner has an unpaved gap.** The two curb-top bands that
   should turn the corner are simply absent (the street curb stops at `z = ±16.1`,
   the avenue curb stops at `x = ±8.0`), so the raw ground plane (`y = -0.10`) shows
   through as an L-shaped wedge of grass at all four corners. The corner is also a
   hard 90° angle, not a rounded curb return.

Both are measured, not guessed — see the probe results recorded in `design.md`.

## What Changes

- **Drain collar rebuilt as part of the curb/gutter, not a plate on the road.**
  - The concrete surround is confined to the gutter band (it no longer spills onto
    the asphalt lane) and no surface is emitted at `ROAD_Y` on top of the asphalt,
    removing the coplanar duplicates that cause the speckle.
  - The collar closes against the curb face so the opening reads as a recess in the
    curb with no visible seam or step where it meets the concrete.
  - The grate stays recessed below street level; depth stays above the visual grass
    plane so the ground plane cannot show inside the opening.
- **All four intersection corners fully paved.**
  - The missing curb-top bands are extended around the corner so no grass can show
    between the street sidewalk and the avenue sidewalk.
  - The corner is built as a **rounded curb return** (arc tangent to both curb
    lines) instead of a square corner; the gutter pan and the sidewalk follow the
    arc.
  - Collision follows the rounded corner (walkable, no invisible wall, no hole).
- **Regression tests** added to `tools/validate_scenario.gd` for: no grass in any
  corner square, rounded corner present, drain collar inside the gutter band, no
  coplanar duplicate at the drain, and drain depth above the grass plane.
- No change to road/sidewalk widths, lane counts, lot layout, or the drain spacing
  policy. The sidewalk-width invariant (curb top + slab = nominal width) is
  preserved.

Not in scope: curb/gutter profile shape, material colours, rain/wetness behaviour,
lane markings, lamp/signal/sign placement, and the terrain hill model.

## Capabilities

### New Capabilities

- `street-infrastructure`: the geometric contract for the road edge — curb, gutter,
  drain inlets, sidewalk slabs, and intersection corner returns — including how
  these surfaces meet each other without gaps, steps, coplanar overlap, or exposed
  ground.

### Modified Capabilities

None. `openspec/specs/` currently holds no capability specs, so this change
introduces the first one rather than modifying an existing delta.

## Impact

- `scripts/scenario/scenario_plan.gd` — new corner-return geometry source of truth
  (radius, arc sampling, sidewalk corner fill, drain-collar band limits).
- `scripts/scenario/scenario_builder.gd` — `_build_sidewalks()` corner construction,
  `_curb_run()` extended to accept a polyline/arc, `_build_drains()` collar rebuild,
  `_access_ramp()` re-seated inside the rounded corner.
- `scripts/scenario/scenario_terrain.gd` — corridor/edge handling only if the
  rounded corner exposes terrain at the new boundary (read-only check first).
- `tools/validate_scenario.gd` — new assertions (items after 44al).
- No new assets, shaders, or dependencies. No public API change; `ScenarioPlan`
  helpers are internal to the scenario.
