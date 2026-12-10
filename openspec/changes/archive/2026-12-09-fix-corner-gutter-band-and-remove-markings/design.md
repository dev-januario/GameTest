# Design

## Context

See `proposal.md` for motivation. This records the measured state that shapes the
approach.

### Measured: corner gutter buried by intersection asphalt

`_build_asphalt()` emits an "intersection box" quad covering
`x ∈ [-8, 8]`, `z ∈ [-16.1, 16.1]` at `y = ROAD_Y = 0.020`, on top of the corner
gutter pan (`curb`, `y ≈ 0.002–0.006`). Surface stacks at the corner:

| point | top surfaces (descending y) |
| --- | --- |
| `(6.01, 14.11)` | `asphalt 0.0200` ×2, `curb 0.0063`, `ground -0.10` |
| `(6.5, 13.8)` | `asphalt 0.0200` ×2, `curb 0.0126`, `curb 0.0020`, `ground` |

So the gutter exists but is hidden under the intersection asphalt on the half of
the arc nearer the corner. The straight-approach half stays visible — the band
"stops halfway".

Coverage analysis (analytic point-in-polygon over the real fillet, slab and arc
gutter polygons) shows that shrinking the intersection box to `z ∈ [-4.6, 4.6]`
(the median + bike gap, `x ∈ [-8, 8]`) leaves **0** points exposed to grass: the
street asphalt, avenue asphalt, bike lane, corner fillets, corner slabs and the arc
gutter band together cover the whole corner. The `z ∈ [-4.6, 4.6]` box is still
needed because the median is interrupted at the crossing and the street asphalt
(`|x| ≤ 5.65`) does not reach the avenue bike-lane band.

### Measured: marking surface inventory

`_build_markings()` produces exactly two meshes, `M_mark_white` and `M_mark_yellow`,
from `kit.marking_white` / `kit.marking_yellow` via `_strip_z`, `_strip_x`,
`_dashes_z`, `_dashes_x`, `_add_zebra_across_x`, `_add_zebra_across_z`. The bike lane
is a separate mesh `M_bike` (`kit.bike_lane`) built in `_build_median()` through
`_bike_strip()`; it does not touch the marking meshes. `CROSSWALK_STREET_Z`,
`CROSSWALK_AVE_X`, `CROSSWALK_DEPTH` are used only by `_build_markings()` and by
validation assertions.

## Goals / Non-Goals

**Goals**

- Make the corner gutter pan visible over the full arc at all four corners.
- Remove every painted road marking except the bike lane.
- Leave no dead marking material, constant, or helper behind.
- Keep the bike lane, curb/gutter profile, drains, sidewalk widths and lots exactly
  as they are.

**Non-Goals**

- Redrawing or relocating markings (the user wants them gone, not fixed).
- Changing the bike lane's color, width, or position.
- Reworking the corner fillet/slab geometry (only the asphalt box that overlaps it).

## Decisions

### D1 — Shrink the intersection asphalt box instead of trimming the gutter

The gutter pan is geometrically correct; the bug is a road-level quad drawn on top of
it. Two options:

- **(Chosen) Shrink the intersection box** to `x ∈ [-8, 8]`, `z ∈ [-4.6, 4.6]`. It
  keeps covering the only region with no other asphalt (the interrupted-median gap)
  and stops overlapping the corner gutter. Verified: 0 grass samples exposed.
- (Rejected) Trim the corner gutter to sit under the asphalt. Would re-hide the
  band and does not address the visible "half band".
- (Rejected) Lower the gutter. Would break the curb/gutter profile and the drain
  depth contract.

Rationale: minimal change, keeps the single-source-of-truth gutter, and the coverage
math proves no grass appears.

### D2 — Remove marking geometry wholesale; keep bike lane

Delete the body of `_build_markings()` and the call site, and remove the marking
materials/helpers/constants that become unused. Keep `M_bike` and `_bike_strip`
untouched. Remove `mark_white` / `mark_yellow` from the surface config lists so no
empty mesh or config entry lingers.

Rationale: the user wants markings gone, not adjusted. Removing at the source avoids
invisible or wasted geometry. Alternatives: hide via visibility flag (rejected —
leaves dead geometry and materials).

### D3 — Replace marking tests with "markings absent, bike present"

Items 17–19 currently assert marking meshes exist and crosswalk constants are
positive. Replace with: (a) no marking mesh exists, (b) the bike mesh exists and
covers the expected band, (c) a corner-gutter-full-arc check (no asphalt over gutter
on the arc), (d) the existing corner-no-grass and sidewalk-width invariants still
pass.

Rationale: tests must describe the new contract, not the removed one.

## Risks / Trade-offs

- **[Shrinking the box could expose grass at the median "throat"]** → verified
  analytically (0 uncovered) and will be re-verified with the runtime surface-stack
  probe after the edit; the corner-no-grass test (44am) stays as the guard.
- **[Removing `CROSSWALK_*` constants may break an unexpected reference]** → grep
  first; only `_build_markings()` and tests reference them; update both.
- **[Bike lane accidentally affected]** → it is built in `_build_median()` with its
  own material; add a test asserting `M_bike` still exists and its bounds are
  unchanged.
- **[Empty mesh / config key left behind]** → remove marking keys from
  `SURFACE_TILE_SIZE`, `SURFACE_NO_CAST_SHADOW`, and `VISIBILITY_RANGE_KEYS`.

## Migration Plan

Scene rebuild on next run; no persisted state. Rollback = revert the change.

## Open Questions

None that affect the specs or task breakdown. The exact minimal box height
(`4.6 = AVE_BIKE_OUTER`) is fixed by geometry; whether to also delete the
`CROSSWALK_*` constants outright vs. leave them unused is a cleanup detail that does
not change behavior (task chooses deletion after confirming no references).
