## Context

Today: `RoadGraph` is intersection-level (nodes at crossings, directed edges, A*), `GpsRouter.display_path` derives a drawn line by offsetting the centre line with `_lane_offset = med*0.5 + (w-med)*0.25`, and keeps the player's lateral offset on the first segment. There is no lane layer, no wrong-way edges, no blocked segments, and `display_path` is recomputed often. The full map draws its HUD over the map. Scenario geometry is known: avenue 33.2 m (median 6, bike 1.6 each side, 3 lanes × 3 m per side, sidewalks), street 12 m (parking 3 / travel 3 / travel 3 / parking 3), junction median opening, corner radii. Traffic keeps right (Brazil).

## Goals / Non-Goals

**Goals:** route always inside a real lane; smart conventional-first routing with wrong-way fallback; layered architecture testable without UI; map viewport + side column.
**Non-Goals:** traffic rules enforcement, fines, police, changes to movement/camera/3D/physics/HUD; rewriting `RoadGraph` from scratch.

## Architecture (A–F)

| Layer | Module | Responsibility |
|---|---|---|
| A Road network | `road_graph.gd` (existing) | roads, junction nodes, spatial queries |
| B Lane system | new `road_lanes.gd` | lane layout per road, lane centre offset, `is_drivable(point)` |
| C Navigation graph | `road_graph.gd` extended | directed edges per road direction, with `wrong_way` flag and `blocked` set |
| D Routing engine | `gps_router.gd` (API kept) | A*, two phases, preview, recompute policy, distance/time |
| E Route renderer | new `route_line.gd` | polyline in world coords from route + lanes (cached by route revision) |
| F Interface | `full_map.gd` + new side-panel drawing | viewport, DESTINO panel, filters, controls table |

Rule: A–E have no UI imports; F only reads `GpsRouter.route` and the cached line.

## Decisions

- **Lane layout from scenario constants.** One function builds layouts from the scenario plan constants (avenue, street); legacy roads derive a layout from `width`, `lanes`, `median`, `one_way`. Lane = `{kind, offset (from axis, signed), width, dir (+1 a→b, -1 b→a, 0 none)}`. Right-hand traffic: forward lanes on the right of a→b.
- **Two-phase routing.** Phase 1 A* with conventional edges only. If no path, phase 2 adds opposite-direction edges with a cost multiplier (~3×, tunable) so wrong-way is used only where needed and as little as needed. Alternative to a single penalised pass: chosen because the user wants conventional routes strictly preferred even when much longer.
- **Blocked segments.** `RoadGraph.set_blocked(road_id, dir_or_both, bool)`; bumps a graph revision; router recomputes on revision change. Simulated in tests; no gameplay source yet.
- **Lane choice by manoeuvre.** For each road run of the route: look at the turn at its end (angle sign). Right → outermost travel lane of the direction, left → innermost, straight/last → outermost. Wrong-way runs use the innermost lane of the opposite carriageway. Lane changes ramp over ≥10 m per lane crossed, ending before the junction.
- **Turns.** Rounded fillet between incoming-lane end and outgoing-lane start; every sample is tested with `is_drivable`; if a fillet leaves the surface its radius shrinks until it fits, falling back to a polyline through the junction centre area (still inside the junction).
- **Connectors.** Only off-road parts: player → lane entry and lane end → door. Drawn dashed and lighter. Free destinations end on the lane with no connector.
- **Distance.** Length of the route polyline from the player's progress projection to its end, plus connector lengths; time = distance / `WALK_SPEED`. No recompute per frame: progress is a projection onto the cached line.
- **Recompute policy.** Recompute route on: destination change, leaving route by >20 m, graph revision change. The line is rebuilt only when the route revision changes. Movement alone updates remaining distance only.
- **Layout.** Map viewport is its own `SubViewport`-style region (a `Control` with clipping and its own origin/size; all projection uses its rect, not the screen). Side column fixed width ~260 px (min ~200 at <900 px wide), bottom band below 640 px. Top: zoom + close; DESTINO panel; filters (middle, scrolls if needed); controls table at the bottom. District name stays top-left and scale bar bottom-right inside the viewport; callout card stays inside the viewport.
- **Spec ordering.** Deltas are ADDED because the targeted requirements are not yet in the main specs; at archive, REMOVE superseded `interactive-world-map` requirements.

## Test mapping (spec → `tools/validate_gps.gd` / `validate_maps.gd`)

T1 two-way street in lane · T2 multi-lane avenue per-lane geometry · T3 one-way direction · T4 blocked main path → alternative · T5 wrong-way when needed · T6 intersections stay on the surface (sample every metre against `is_drivable`) · T7 zoom/pan alignment · T8 panels outside viewport at 960×540, 1280×720, 1920×1080 · T9 near-destination distance/time · T10 reroute updates the line.

## Risks / Trade-offs

- Fillet vs. surface checks in odd corners → shrink radius, fallback to junction centre; verified by dense sampling.
- Lane-count mismatch between 3D scenario and layout → single source of constants, a test compares them.
- Legacy city roads lack real lane data → derived layout (approximate but always inside road width).
- Wrong-way penalty tuning → constant, adjustable; documented.

## Open Questions

- Wrong-way penalty multiplier (proposal: 3×).
- Whether parking lanes should be allowed as drivable in dead-end cases (assumed: no).
