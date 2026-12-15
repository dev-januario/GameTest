## 1. Lane model and drivable surface (B)

- [x] 1.1 Create `scripts/map/road_lanes.gd` with the lane layout (kind, offset, width, dir) from scenario constants (avenue, street) and a derived fallback for legacy roads
- [x] 1.2 Add lane queries: travel lanes by direction, outermost/innermost lane, lane centre point along a road
- [x] 1.3 Add `is_drivable(point)` (travel lanes + junction areas + median openings) and a test that layout widths match the scenario plan
- [x] 1.4 Add lane tests (avenue, street, one-way, derived layout, drivable/median/sidewalk/opening)

## 2. Navigation graph and routing engine (C, D)

- [x] 2.1 Extend `RoadGraph` with wrong-way edges flagged `wrong_way` and a blocked-segment set with revision
- [x] 2.2 Implement two-phase search in `GpsRouter` (conventional first, wrong-way with penalty) while keeping its public API
- [x] 2.3 Mark wrong-way segments in the route result and support alternative routes when a segment is blocked or freed
- [x] 2.4 Compute remaining distance from the drawn route progress and time at walking speed; add recompute policy (destination, >20 m off, graph revision) with no per-frame recompute
- [x] 2.5 Add routing tests T3, T4, T5 and recompute-count tests

## 3. Route line geometry (E)

- [x] 3.1 Create `scripts/map/route_line.gd` building the lane polyline from a route (lane per road run by next manoeuvre, wrong-way inner lane)
- [x] 3.2 Add smooth lane changes (≥10 m per lane, before the junction) and rounded turns validated with `is_drivable`
- [x] 3.3 Add access connectors (player → lane, lane → door) drawn dashed; free destinations end on the lane with the pin at the line end
- [x] 3.4 Cache the line by route revision; use it on the full map and minimap with world-space coordinates
- [x] 3.5 Add tests T1, T2, T6 (dense surface sampling), T7, T9, T10

## 4. Map viewport and side column (F)

- [x] 4.1 Give the full map its own viewport rect and make zoom, pan, scale, projection and markers relative to it
- [x] 4.2 Build the right side column: zoom + close, DESTINO panel, category filters, controls table; remove the destination chip and hint bar from the map
- [x] 4.3 Implement the DESTINO panel (orange pin, purple distance, blue walking icon, time) and the aligned controls table in the white panel style
- [x] 4.4 Make the layout responsive (narrow column <900 px, bottom band <640 px) and keep scale bar, district name and callout card inside the viewport
- [x] 4.5 Update the existing interaction tests for the new rects and add test T8 for panels outside the viewport at several resolutions

## 5. Integration and verification

- [x] 5.1 Add `tools/validate_gps.gd` to `run_tests.sh`, update `tools/capture_maps.gd` shots and the README
- [x] 5.2 Run the whole test suite and review captures of routes (avenue, street, wrong-way) and side column at 960×540, 1280×720 and 1920×1080
