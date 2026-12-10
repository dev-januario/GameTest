# Design

## Context

See `proposal.md` for motivation. This section records the current state that
shapes the approach, all measured on the running scene with a read-only triangle
stack probe (topmost surface at a given XZ).

### Measured: the corner gap

Street curb runs stop at `z = ±AVE_HALF` (16.1) and avenue curb runs stop at
`x = ±STREET_HALF` (8.0). The corner pad is a plain rectangle
`[6.2, 8.0] × [13.8, 16.1]`. Nothing draws curb top on the corner's inner edge, so
two straight strips plus the corner itself expose `ground` at `y = -0.10`:

| region | extent | topmost surface |
| --- | --- | --- |
| avenue curb-top band missing | `x ∈ [6.0, 8.0]`, `z ∈ [13.6, 13.8]` | `ground` (grass) |
| street curb-top band missing | `x ∈ [6.0, 6.2]`, `z ∈ [13.6, 16.1]` | `ground` (grass) |
| corner return | around `(6.0, 13.6)` | `ground` (grass) |

Probe samples `(6.10, 14.50)`, `(7.00, 13.70)`, `(7.50, 13.70)` and their three
sign-mirrors all returned `y=-0.1000 ground` — the gap is symmetric at all four
corners. The corner is a hard 90°, so the missing pieces read as an L-shaped grass
wedge.

### Measured: the drain collar

`_build_drains()` draws the concrete surround as four flat quads at
`top = ROAD_Y = 0.020` (road level), material `curb`, spanning
`v ∈ [-0.10, +0.40]` measured from the curb line toward the lane. Consequences,
measured:

- **Coplanar with asphalt** at `(5.63, 18.30)`: three surfaces at `y=+0.0200`
  (`asphalt`, `curb`, `curb`) → z-fighting speckle. This is the "border" the user
  sees.
- **Spills onto the lane** at `(5.60, 18.30)`: `asphalt` + `curb` both at `+0.0200`.
  The asphalt edge is `street_asphalt_edge() = 5.65`, so the collar reaches
  `5.58` — 7 cm onto the driving lane.
- **Overshoots the curb** toward the sidewalk: collar reaches `x = 6.38`, i.e.
  38 cm past the curb line, wider than `CURB_W = 0.20`. Hence "a border wider than
  the sidewalk's".
- The collar sits 13 cm **below** the curb top (`0.020` vs `CURB_H = 0.150`), so it
  reads as a plate laid on the road, not a recess in the curb.

### Constraints that must survive

`tools/validate_scenario.gd` items 44a–44al lock the current contract: curb
profile shape, `44k` no grass between asphalt and sidewalk, `44l` transition strip
100 % concrete, `44m` no coplanar surfaces at the asphalt edge, `44af`–`44al` curb
collision orientation/thickness/no lane intrusion, sidewalk width invariant. The
fix must keep all of them green. Gutter flow (`_gutter_runs`) and drain skip
mapping (`_skips_for`) are keyed to straight `a → b` runs.

## Goals / Non-Goals

**Goals**

- Close the corner gap at all four corners with concrete, and make the corner a
  rounded curb return (arc tangent to both curb lines).
- Make the drain read as a recess integrated into curb + gutter: no plate on the
  lane, no coplanar duplicate, no visible seam at the curb face.
- Keep collision consistent with the new geometry (walkable corner, passable
  gutter, no invisible wall).
- Keep every existing validation item green; add targeted regressions.

**Non-Goals**

- Changing curb/gutter profile dimensions, `CURB_H`, road/sidewalk widths, lane
  counts, lot layout, or drain spacing policy.
- Redesigning the drain box/grate proportions, wetness, or the gutter-flow shader
  visual.
- Touching markings, lamps, signals, signs, terrain hills.

## Decisions

### D1 — Corner geometry is owned by `ScenarioPlan`

Add to `scenario_plan.gd`:

- `const CORNER_RADIUS := 1.2` (m).
- `static func corner_return(sx: float, sz: float) -> Dictionary` returning the arc
  center `(sx*(STREET_ASPHALT_HALF + R), sz*(AVE_CARRIAGE_OUTER + R))`, the two
  tangent points (`(sx*STREET_ASPHALT_HALF, sz*(AVE_CARRIAGE_OUTER + R))` and
  `(sx*(STREET_ASPHALT_HALF + R), sz*AVE_CARRIAGE_OUTER)`), and the sampled
  polyline between them.
- `static func corner_slab_polygon(sx, sz) -> PackedVector2Array` — the sidewalk
  corner as `[arc samples…] + [outer rectangle corners]`, i.e. the rounded corner
  polygon.

Rationale: `ScenarioPlan` is already the single source of truth for every measured
surface; tests already import it. Alternatives considered: hard-code the arc in the
builder (rejected — tests could not assert it without duplicating numbers); use a
`CSGPolygon`/`Curve3D` primitive (rejected — the scenario is hand-built
`ArrayMesh`, and CSG would add draw cost and non-determinism).

### D2 — Generalize `_curb_run` to a polyline instead of adding a parallel arc path

`_curb_run(m, a, b, outward, skips)` becomes `_curb_run(m, pts, outward_per_seg,
skips_per_seg)` (or an overload that keeps the old signature and forwards). The
existing loop that walks the profile and emits gutter pan → face → chamfer → top
plus joints is reused per segment, so the drain-skip logic and `quad_facing` normal
handling stay in one place.

Rationale: the corner is exactly a curved curb; duplicating the profile extrusion
for arcs would fork the normal math that previously caused the inverted-winding
bug. Alternatives: emit the arc as many tiny `a → b` calls from the caller
(acceptable, simplest, no signature change — chosen as the fallback if a polyline
refactor proves invasive). Either way the *arc points come from `D1`*.

### D3 — Extend both straight curb runs to the arc, then bridge with the arc

- Street curb: end at `z = sz*(AVE_CARRIAGE_OUTER + R)` instead of `±AVE_HALF`.
- Avenue curb: end at `x = sx*(STREET_ASPHALT_HALF + R)` instead of `±STREET_HALF`.
- Arc curb: from the street tangent point to the avenue tangent point, outward
  normal = radial (away from arc center, toward the roadway).

This covers the two missing straight curb-top bands as a side effect (the curb top
is 0.20 wide from the asphalt edge) and closes the corner. `_skips_for` is evaluated
per segment; the arc has no drains, so `skips = []`.

### D4 — Corner sidewalk slab becomes the rounded polygon

Replace the rectangular corner pad `_slab(sw, Rect2(cx0, cz0, walk_w, awalk_w), top)`
with a triangulated polygon from `D1.corner_slab_polygon`. The slab keeps `CURB_H`
and the same outer edges (`x = STREET_HALF`, `z = AVE_HALF`) but its inner corner
follows the arc, so it never overhangs the roadway and no strip is left unpaved.

### D5 — Collision from the same polyline

Keep the existing `_add_collision_box` for straight runs. For the arc, add one thin
box per arc segment (same style as the straight curb collision). The corner pad's
rectangular collision box is replaced by a box inset to the arc's chord so it never
covers roadway. `_access_ramp` is re-seated inside the rounded polygon (its center
moves toward the block side) so it stays on concrete.

Rationale: matches the existing collision idiom, keeps `44ag`/`44ah` semantics.
Alternatives: one rotated box approximating the arc (rejected — leaves a hole or an
overhang); a `ConcavePolygonShape3D` for the corner (rejected — heavier, and the
scenario uses primitive boxes everywhere else).

### D6 — Drain collar is a gutter-only recessed ring, not a road-level plate

Rebuild the surround so that:

- Its lane-side edge sits **inside** the gutter (`v ≥ -GUTTER_W + margin`), never
  over the asphalt. Concretely the collar spans `v ∈ [-(GUTTER_W - 0.02), 0]` (the
  gutter band) plus the curb face.
- It follows the gutter pan's recessed profile heights (from `curb_profile()`)
  instead of a flat `ROAD_Y` plane, so it is **not coplanar** with the asphalt.
- The curb-side edge closes against the curb face (`s = 0` of the profile) so the
  opening reads as a recess with no lip or step.
- The end pieces (along `u`) and the curb-side piece are kept; the flat
  `ROAD_Y` ring quads are deleted.
- `DRAIN_DEPTH` still keeps the box bottom above `GROUND_Y - 0.10`.

Rationale: the artifact is caused by a flat `curb`-material quad at road level; the
minimal correct fix is to make the surround part of the gutter surface. Alternatives:
just nudge the collar down a millimetre (rejected — hides z-fighting but leaves the
collar over the lane and below the curb); make the collar a raised box around the
opening (rejected — would create a bump the player trips on and a lip at the curb).

## Risks / Trade-offs

- **[Gutter-flow `_gutter_runs` expects `a → b`]** → emit one `_gutter_runs` entry
  per polyline segment; assert the entry count in a test.
- **[Arc collision boxes may trip `44ag`/`44ah` heuristics]** → arc segments are
  short (`long < 5`), so `44ah` already ignores them; verify `44ag` penetration is
  measured from the true asphalt edge and keep arc boxes fully on the sidewalk side.
- **[Rounded corner removes a small sidewalk triangle]** → intended (curb return);
  confirm the removed area is roadway, not walkway, and that `_access_ramp` still
  lands on concrete.
- **[New coplanar surfaces at the corner (slab vs curb top vs pad)]** → keep the
  established separation: slab starts at `*_walk_inner()` (curb top + 0.20) and the
  curb top owns `[edge, edge+0.20]`; extend `44m` to corner samples.
- **[Terrain edge may reappear at the new boundary]** → the corner is inside the
  `_in_corridor` flat region (`|x| ≤ 8`, `|z| ≤ 16.1`), so no terrain is generated
  there; verify with a probe before changing `scenario_terrain.gd` (expected: no
  change needed).
- **[Performance]** → adds a handful of triangles per corner (4 corners × ~12 arc
  segments) and removes some collar quads; net draw calls unchanged (same material
  meshes). Verify draw/prims stay near the documented baseline (240 draws /
  213k prims).

## Migration Plan

Single-shot scene rebuild on next run; no persisted state, no save migration.
Rollback = revert the change. Because this is pure geometry generation, there is no
partial-deploy concern.

## Open Questions

None that affect the specs or task breakdown. Exact `CORNER_RADIUS` (1.2 m proposed)
and collar margin (0.02 m proposed) are tuning constants to confirm visually during
apply; they do not change the contract.
