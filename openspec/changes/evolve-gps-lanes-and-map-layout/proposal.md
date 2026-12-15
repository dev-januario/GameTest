## Why

The GPS draws its route on the road centre line (with an approximate offset), keeps the player's own lateral position on the first segment, and has no concept of lanes, wrong-way travel or blocked segments, so the purple line often runs over sidewalks, medians and lawns. The full map also covers streets with the destination chip and the controls hint bar. The route logic must be fixed at its root (lane geometry plus a smarter router), not hidden behind layout changes.

## What Changes

- Add an explicit **lane model** per road (number, width, position, direction, kind) built from the real scenario dimensions, with a derived fallback for legacy roads, and a **drivable-surface** query (travel lanes plus junction areas and median openings).
- Evolve the **routing engine** (keep `GpsRouter` API): two-phase search (conventional direction first, wrong-way fallback with a penalty), blocked/released segments, distance from the drawn route, recompute only on relevant changes, cached line.
- New **route line** builder that places the route in the centre of one real lane, picks the lane from direction and next manoeuvre, makes smooth lane changes and rounded turns validated against the drivable surface, and joins player/door with dashed access connectors.
- Rework the full map layout: map has its own **viewport** plus a reserved **right side column** (zoom/close, DESTINO panel, filters, controls table); scale bar stays inside the viewport; responsive narrow column / bottom band.
- **DESTINO panel**: title "DESTINO" only, orange pin icon, purple distance, time with blue walking icon, compact white; replaces the "DESTINO GPS" chip.
- **Controls table**: aligned CLIQUE / DIREITO / SCROLL / ARRASTAR table in the side column, never over the map.
- No fines, police or penalties: only wrong-way marking is prepared.
- Out of scope: movement, camera, 3D world, physics, animations, main HUD, unrelated systems.

## Capabilities

### New Capabilities
- `road-lanes`: lane layout per road and the drivable-surface query.
- `gps-routing`: network routing with conventional-first/wrong-way fallback, blocked segments, distance/time, recompute policy, separation of concerns.
- `gps-route-line`: route geometry inside lanes, lane changes, turns, connectors, zoom/pan alignment.

### Modified Capabilities
- `world-map`: viewport + side column layout, reserved areas, controls table, white panel style, filters in the column.
- `map-waypoint`: DESTINO panel (replaces the destination chip).

## Impact

- Code: `scripts/map/road_graph.gd`, `scripts/map/gps_router.gd`, `scripts/map/full_map.gd`, `scripts/map/minimap.gd`, `scripts/map/map_style.gd`, scenario constants in `scripts/scenario/`; new `scripts/map/road_lanes.gd`, `scripts/map/route_line.gd` (and a side-panel UI part).
- Tests: `tools/validate_maps.gd` plus new `tools/validate_gps.gd` registered in `run_tests.sh`; `tools/capture_maps.gd` shots; README.
- Spec ordering: `world-map` and `map-waypoint` requirements this builds on still live in the unarchived `interactive-world-map` change. Deltas here are ADDED; archive `interactive-world-map` first, then REMOVE its superseded requirements (full map fills the screen, HUD floats, destination chip) when archiving this one.
