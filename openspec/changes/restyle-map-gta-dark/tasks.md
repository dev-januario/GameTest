# Tasks

## 1. Palette and GPS symbols

- [x] 1.1 Add `RED`, `MAP_PANEL`, `MAP_PANEL_BORDER`, `CHIP` and `CHIP_BAR` to `UiTheme`. Switch `MapStyle` to the dark cartography (land, block, road, road edge, building, park, median, water, sand, lane dash, centre line, labels), the blue route with glow and core colours, the red pin and the white/sky player. Verify with a `validate_maps` test: luminance order land < block < road fill < building, white lane dash, red pin, blue route.
- [x] 1.2 Make `MapStyle.plane_template()` a rounded chevron (4-point arcs at each corner, symmetric, index 0 = nose on the axis). Make `draw_player_polygon()` draw glow, shadow, sky outline and white fill. Verify that the existing symmetry, heading and ground-perspective tests still pass, plus a new test that no corner angle is sharper than the arc allows.
- [x] 1.3 Make `draw_pin()` use `UiTheme.RED` with a white hole and outline. Check `full_map.gd`, `minimap.gd` and `hud.gd` for any remaining orange or "X" destination marker. Verify with a test that the pin's fill pixels are red on both maps, and with a test that purple, orange and sky text reach 4.5:1 on `MAP_PANEL`.

## 2. Shared marking geometry

- [x] 2.1 Create `scripts/map/map_markings.gd` with `lane_segments(data, lanes)` (same-direction dashes 3 m dash / 5 m gap, solid centre line where opposite lanes meet without a median, clipped out of junction boxes) and `building_rects` / `buildings_in(rect)` (50 m bucket grid). Run `godot --headless --path . --import` to refresh the class cache. Verify with `validate_gps` or `validate_maps` tests: the avenue gets dashes between its 3 lanes per side and no centre line (median); the street gets a centre line; no segment point falls inside a junction box or the median; `buildings_in` matches brute force.

## 3. Minimap

- [x] 3.1 Add the proxy layers `Buildings`, `BuildingEdge`, `LaneDash` and `LaneCentre` (0.35 m wide) to `MinimapProxyBuilder` with the new `LAYER_COLOR` entries, built once at setup. Hide the lane layers when the zoom factor is above 1.3. Verify with a test that the layers exist with one mesh each and toggle with zoom, and with a capture (`tools/capture_maps.gd`) of the minimap at the junction.
- [x] 3.2 Add the `RouteGlow` ribbon (2.2× route width, opaque blended colour) under the route outline in `minimap.gd`. Verify that the minimap route tests still pass and that the glow mesh follows `display_parts` (lane ribbon and connectors).
- [x] 3.3 Update the minimap tests that assumed the light palette or the purple route, keeping them behavioural. Verify that `validate_maps.gd` passes.

## 4. Full map cartography

- [x] 4.1 Draw building footprints in `FullMap._draw_map()` after the blocks: fill plus 1 px edge, only when `_px_per_m() ≥ 1.2`, via `buildings_in(view rect)`. Verify with a test that no footprints are drawn at minimum zoom, that zooming in on a block draws only in-view buildings (counter), and with a capture.
- [x] 4.2 Draw lane dashes and centre lines (`draw_multiline`) after the roads when `_px_per_m() ≥ 1.5`, and draw the route as glow, outline, fill and core, with dashed connectors in route colours. Verify with a test that the route colour sampled on screen is blue and with a capture of `mapa_com_rota`.

## 5. Side column

- [x] 5.1 Add the shared dark `_block_style()` and turn the header into a block. All blocks use `SIZE_EXPAND_FILL` horizontally. Order: header, DESTINO, LUGARES (expands), controls. In band mode, equal stretch ratios. DESTINO uses the red pin icon and the light purple distance. Verify with a `validate_maps` test that every block has the same width and left edge at 1280×720 and 800×480, and that the existing `_layout_issue` checks pass at all six resolutions.
- [x] 5.2 Rebuild the controls as four `Row_<KEY>` rows (fixed-width dark `Key` chip, `Bar`, white `Action`), with no header row. Verify with a test: equal chip width and left edge, one bar x position, one action left edge, no "COMANDO"/"AÇÃO" text.
- [x] 5.3 Build the LUGARES block: title, search `LineEdit` with placeholder and magnifier icon, the category chips moved in (they filter map and list), and a scroll list of rows (icon, name, orange "•" and distance), nearest first, capped at 50, with "Nenhum lugar encontrado" when empty. Refresh on open, text change, filter toggle and player moving more than 5 m. Verify with tests: sort order, "praca nor" keeps only "Praça Norte", clearing restores, a hidden category leaves the list, and no-match text.
- [x] 5.4 Clicking a row selects the place, centres the map, opens the card and emits `destination_requested`. Ignore map keys while the search field has focus; `handle_cancel()` releases focus first. Verify with tests: clicking "Praça Norte" sets the route and the DESTINO panel; "m" and "+" typed in the field leave the map open and the zoom unchanged; Esc leaves the field before closing.

## 6. Arrival

- [x] 6.1 Add `ARRIVAL_RADIUS_M := 6.0` and `has_arrived(pos)` to `GpsRouter`, measured to `destination_point(pos)`. Verify with `validate_gps` tests: true at 5 m, false at 10 m, works for a place and a free destination.
- [x] 6.2 In `hud.gd`, when the full map is closed and `has_arrived` is true, clear the GPS, refresh the minimap and show the "Você chegou ao seu destino!" toast for 3 s. Skip the check while the full map is open. Verify with a test that moves the player to the pin and expects no active route, the toast visible and then hidden after 3 s; a destination marked 3 m away survives while the map is open and clears on close; and a new destination after arriving routes again.

## 7. Documentation and integration

- [x] 7.1 Update `README.md` (dark map, GPS symbols and colour roles, LUGARES, controls, arrival rule) and `tools/capture_maps.gd` (shots: route, free destination, LUGARES search, 800×480, minimap at the junction). Verify that the captures render and the README matches the behaviour.
- [x] 7.2 Run `./run_tests.sh` (10 suites) and `openspec validate restyle-map-gta-dark --strict`. Verify that every suite passes and the change validates (archive-order infos expected).

## Workflow follow-up

- Archive `interactive-world-map`, `unify-ui-theme` and `evolve-gps-lanes-and-map-layout` (in that order) before archiving this change.
