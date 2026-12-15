## Context

The motivation is in `proposal.md` (Why) and the behaviour in the deltas under
`specs/`. Relevant current state:

- **Colours**: every map colour comes from `MapStyle`, which derives from
  `UiTheme`. The minimap is a 3D proxy of flat meshes, one merged mesh per layer
  (`MinimapProxyBuilder`, colour per layer in `LAYER_COLOR`). The full map is
  drawn with `CanvasItem` calls in `FullMap._draw_map()`.
- **Data available**:
  - `CityMapData.buildings` already carries each building's `rect`. Neither map
    draws it today.
  - `RoadLanes` (from `evolve-gps-lanes-and-map-layout`) already knows every
    road's lane layout: offsets, widths, directions, median.
- **Player marker**: the minimap projects `MapStyle.plane_template()` onto the
  ground (`player_ground_polygon`). The full map uses
  `MapStyle.draw_player()`. Both share the template, so changing it changes both.
- **Side column**: built in `FullMap._build_ui()` as a `BoxContainer` of
  `PanelContainer`s:
  - a header (zoom + close);
  - `DestinationPanel`;
  - `Filters`;
  - `Controls`, a table with `Commands` / `Separator` / `Actions` columns and a
    header row.
- **Arrival**: no logic exists. `GpsRouter.next_instruction()` only returns
  the text "Você chegou ao seu destino!". The HUD (`hud.gd`) owns the `GpsRouter`, polls it in
  `_update_gps_label()`, and clears it on `route_cleared`.
- **Keyboard**: the HUD handles M and Esc in `_unhandled_input()`. A focused
  `LineEdit` consumes key events before that, so typing in a search field does
  not toggle the map.
- **Archive order**: requirements renamed or modified here live in the
  unarchived changes `interactive-world-map`, `unify-ui-theme` and
  `evolve-gps-lanes-and-map-layout`. `openspec validate` reports
  "source not found" infos for them today, and they resolve once those changes
  are archived first.

## Goals / Non-Goals

**Goals:**
- **One dark palette**: a single dark palette and one set of GPS symbols, shared
  by both maps from one definition.
- **Shared marking geometry**: lane markings and building footprints computed
  once from map data and reused by both maps.
- **Weak PCs**: no frame-time regression. The minimap gains only merged meshes;
  the full map culls by view and zoom.

**Non-Goals:**
- **Faithful markings**: no textures, no aerial imagery, no 3D buildings.
  Crosswalks, arrows and yellow lines are left out (the reference's visual
  noise).
- **Routing**: no change to routing, lane choice or line geometry. Only the
  route's colour and glow change.
- **Game HUD**: no redesign. Only the arrival notice is added.

## Decisions

### 1. Palette lives in `UiTheme`, map colours in `MapStyle`

- **`UiTheme`** gains:
  - `RED` (destination);
  - `MAP_PANEL` (dark translucent, about `#12141A` at 0.88 alpha);
  - `MAP_PANEL_BORDER` (white at 0.10 alpha);
  - `CHIP` (`#2B2E37`) and `CHIP_BAR`.
- **`MapStyle`** switches its constants to the dark cartography. Starting values,
  tuned after screenshots:

  | Area | Value |
  | --- | --- |
  | Land | `#1D2024` |
  | Blocks | `#2A2E33` |
  | Road fill | `#36393E` |
  | Road edge | `#5A5F66` |
  | Buildings | `#42474E`, edge `#585E66` |
  | Parks | `#2E4A2B` |
  | Median | `#33502F` |
  | Water | `#143A4A` |
  | Sand | `#4B4636` |
  | Lane dash | white at 0.70 alpha |
  | Centre line | white at 0.85 alpha |

- **Route**: `#2E9BFF`, outline `#0B5FB8`, core highlight `#CDEBFF`.
- **Player**: white fill, `UiTheme.SKY` outline and glow.
- **Pin**: `UiTheme.RED`.
- **Street labels**: they already use a very light grey and stay as is. POI
  labels switch to light text on a dark halo.
- **Why**: the theme stays the single source (ui-theme spec "Colours are defined
  once"), and `MinimapProxyBuilder.LAYER_COLOR` keeps reading from `MapStyle`.

### 2. Shared marking geometry in a new `MapMarkings` helper

`scripts/map/map_markings.gd` (static) holds three functions:

- **`lane_segments(data, lanes)`**:
  - **Output**: `{dashes: Array[PackedVector2Array], solid: Array[PackedVector2Array]}`.
  - **Dashes**: between adjacent travel lanes of the same direction, 3 m dash
    and 5 m gap.
  - **Solid centre line**: between opposite-direction travel lanes with no
    median between them.
  - **Clipping**: every marking is cut where it crosses another road's surface
    (junction boxes), so nothing is drawn inside junctions or over medians.
- **`building_rects(data)`**: the footprint rects.
- **`buildings_in(rect)`**: buildings in view, looked up in a 50 m bucket grid
  built once.

- **Why**: both maps need the same geometry. Computing it once keeps them
  identical and the per-frame cost flat.
- **Alternative**: draw markings from the 3D marking meshes. Rejected: those are
  heavy, carry sidewalk and crosswalk detail, and are not on the map plane.

### 3. Minimap layers

New proxy layers, each one merged mesh built at setup with the existing
`_mm_rects` / `_mm_quads` helpers:

- `Buildings` and `BuildingEdge`;
- `LaneDash` and `LaneCentre` (0.35 m wide, so they survive the minimap
  distance);
- `RouteGlow`: a wider ribbon (2.2× the route width) under the route outline.

The glow uses an **opaque** colour, the route blue blended 35 % over the land
colour, so it needs no transparency or sorting. It reads as a glow on the dark
map at no cost.

- **Alternative**: an alpha-blended or additive shader. Rejected: it needs
  transparency sorting and costs more on weak GPUs.

### 4. Full map drawing order and culling

Drawing order:
1. water;
2. island;
3. regions;
4. blocks;
5. building footprints, only when `_px_per_m() ≥ 1.2` and only inside the view
   rect, through `buildings_in`;
6. roads;
7. lane markings, only when `_px_per_m() ≥ 1.5` (`draw_multiline`);
8. railways;
9. route: glow (12 px, blended colour), outline (7 px), fill (4.5 px), core
   highlight (1.5 px);
10. labels, POIs, pin, player.

Dashed connectors keep the route colours.

### 5. Rounded arrow template

`MapStyle.plane_template()` becomes a rounded chevron:
- the same four corners (nose, right wing, notch, left wing);
- each corner replaced by a 4-point arc (radius 0.07 of the length);
- symmetric about the axis.

Index 0 stays the nose (the midpoint of the nose arc on the axis), so the
existing symmetry and heading tests keep working.

`draw_player_polygon()` draws:
1. a glow (the polygon scaled 1.3× around its centre, `SKY` at 0.35 alpha);
2. the shadow;
3. the `SKY` outline;
4. the white fill.

The minimap keeps projecting the template onto the ground, so the perspective
behaviour is unchanged.

### 6. Side column: one block style, equal widths

**Block style**:
- `_block_style()` returns the dark `MAP_PANEL` stylebox with radius 12, a
  1 px border and 12 px margins.
- Every block uses it and sets `SIZE_EXPAND_FILL` horizontally. The column `VBox`
  forces one width.
- The header becomes a block as well.

**Column order**:
1. header;
2. DESTINO (only with a destination);
3. LUGARES (`SIZE_EXPAND_FILL` vertically, takes the remaining height);
4. controls (bottom).

In band mode (< 640 px) the blocks sit side by side with equal stretch ratios.
LUGARES keeps search and list and hides its chips, as the filters do today.

### 7. LUGARES block

**Layout**, from top to bottom:
- the title "LUGARES";
- a `LineEdit` (placeholder "Pesquisar…", with a drawn magnifier icon);
- the category chips (the current filter chips, moved here);
- a `ScrollContainer` with rows.

**Each row** is a flat `Button` holding:
- the POI icon (`PoiIcons`);
- the name;
- an orange "•" and the distance.

**Data**:
- **Sorting**: straight-line distance from the player, nearest first, capped at
  50 rows (`PoiRegistry.sorted_by_distance` for the no-search case).
- **Search**: filters the whole registry, then sorts.
- **Accent-insensitive matching**: through a small `fold()` that lowercases and
  maps accented letters (á à â ã ä → a, ç → c, and so on).

**Refresh** happens on:
- `open()`;
- `text_changed`;
- a filter toggle;
- the player moving more than 5 m, checked every 0.5 s while the map is open.

**Clicking a row** calls the same path as the callout card:
- select the POI and centre on it;
- emit `destination_requested(poi)`;
- update the destination panel.

**Keyboard**:
- `handle_key()` and `_unhandled_key_input()` return early while the search
  field has focus.
- `handle_cancel()` first releases the field's focus, then clears the
  selection, then closes the map (Esc order).

### 8. Controls rows

**Rows**: four `HBoxContainer` rows `Row_<KEY>`, no header. Each holds:
- `Key`: a `PanelContainer` chip with fixed width `KEY_W` (84 px), `CHIP`
  background, radius 6 and centred bold white text;
- `Bar`: a `ColorRect` 2×16 px, `CHIP_BAR`;
- `Action`: a white label.

Equal widths come from the fixed chip width. The test checks each chip's left
edge and width, each bar's x position, and each action's left edge.

### 9. Arrival

**GpsRouter**:
- `ARRIVAL_RADIUS_M := 6.0`;
- `has_arrived(pos)` returns true when the player is within the radius of
  `destination_point(pos)` (the end of the drawn route, so a door connector
  counts).

**HUD**, in `_update_gps_label()`:
- when the full map is closed and `has_arrived` is true, it calls `_gps.clear()`,
  redraws the minimap and shows the toast;
- the toast is a near-black HUD label with the text "Você chegou ao seu destino!", hidden after
  3 s by a `Timer`.

**Why the HUD**: it already owns the router and the map-open state, and the
check runs at the HUD's existing update rate (no new per-frame work). Checking
only while the map is closed covers the "marked close to the player" scenario.
Clearing makes the rule fire once per destination.

## Risks / Trade-offs

- **Dark minimap over a dark night scene** (`MAP_OPACITY` 0.85): it could blend
  in. → Keep the frame light and the road edge lighter than the land; verify in a
  night capture.
- **Lane dashes on the minimap**: they could alias into noise at speed or when
  zoomed out. → The minimap hides them when its zoom factor is above 1.3 (fast
  travel), via layer visibility. This needs no rebuild.
- **City mode with thousands of buildings**: the minimap merged mesh grows. →
  One mesh per layer is still one draw call, and the full map culls by bucket
  grid.
- **Purple text on the dark panel**: it must reach 4.5:1. → Use the light
  `UiTheme.PURPLE` (not the strong variant) for the distance, and add a contrast
  test.
- **Tests written for the light palette and the old table**: they will fail. →
  Update them in the same tasks, and keep the checks behavioural (relative
  luminance, alignment) rather than tied to exact hex values.
- **Search field focus**: it could swallow Esc. → `handle_cancel()` releases
  focus first, covered by a test.

## Migration Plan

1. Archive `interactive-world-map`, then `unify-ui-theme`, then
   `evolve-gps-lanes-and-map-layout`. Then this change can be archived; the
   validate infos go away.
2. Rollback: the palette and symbols are confined to `UiTheme` and `MapStyle`.
   Reverting those two files restores the old look. The new layers and blocks
   are additive.

## Open Questions

- The exact hex values are tuned against screenshots during implementation. The
  roles and the relative ordering (land < block < road < building) are fixed.
