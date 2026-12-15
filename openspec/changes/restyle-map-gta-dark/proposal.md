## Why

The full map and the minimap still read as a light, generic schematic, far from
the "city seen from above" feel of a GTA map. The player picked a dark reference
map with recognisable asphalt, lane markings and building footprints, and asked
for real GPS symbols: a red pin, a blue route and a rounded player arrow. The
interface also has loose ends that bother the player:
- side blocks of different widths;
- a controls table with a header;
- no list of places;
- nothing happens when the player reaches the destination.

All of it must stay light enough for weak PCs.

## What Changes

- **Dark, lightweight cartography (full map and minimap)**:
  - **Ground and roads**: dark grey land and blocks, graphite asphalt.
  - **Green and water**: dark green parks and medians, dark teal water.
  - **Buildings**: flat grey building footprints with a subtle edge.
  - **Lane markings**: white dashed lane dividers and a centre line on the roads.
  - **Stays flat**: no volume, shadows, trees, sidewalks or crosswalks.
  - **BREAKING** (visual): replaces the light palette.
- **GPS symbols** on both maps:
  - **Destination**: the standard GPS teardrop pin turns **red**. Orange or an "X" never mark a destination.
  - **Route**: **blue** with a soft glow, still in the centre of one travel lane.
  - **Player**: a rounded **white arrow with a light-blue glow** replaces the sharp blue paper plane.
- **Dark, uniform side column**:
  - **Panels**: dark translucent, with white text, rounded corners and a discreet border.
  - **Width**: every block (header, DESTINO, LUGARES, controls) has the same width and margins.
- **LUGARES block**:
  - a search field;
  - the places listed nearest first, each with icon, name and distance (orange dot + "80 m");
  - the category filters become chips inside the block and filter both map and list;
  - clicking a place marks it as the destination and centres the map on it.
- **Controls**: each row is a fixed-width dark key chip, a vertical bar and the action. The COMANDO/AÇÃO header row goes away.
- **Arrival**: when the player reaches the marked point, the destination is cleared. Route and pin disappear from both maps and the HUD shows "Você chegou ao seu destino!" for a few seconds.
- **Colour roles**:
  - blue = route and player;
  - red = destination (pin and its panel icon only);
  - purple = navigation highlights (DESTINO distance, selection);
  - orange = action and place distances.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `minimap`:
  - **Palette**: dark cartography instead of the light palette.
  - **Content**: lane markings and flat building footprints are now drawn.
  - **Route and destination**: blue route, red pin.
  - **Player**: rounded white arrow with a light-blue glow instead of the paper plane.
- `world-map`:
  - **Palette and markers**: the same as the minimap.
  - **Side column**:
    - **Style**: dark panels instead of white ones.
    - **Blocks**: all the same width.
    - **Controls**: chip + bar table with no header.
    - **LUGARES**: new block with search, list and embedded filters.
- `map-waypoint`:
  - **DESTINO panel**: dark, with a red pin icon.
  - **Arrival**: new rule that clears the destination and shows "Você chegou ao seu destino!".
- `ui-theme`:
  - **Surfaces**: the map and its menu become dark.
  - **Colours**: red is added for the destination only, and the accent roles change.

## Impact

- **Code**:
  - `scripts/core/ui_theme.gd`: red, dark map surfaces, translucent panels.
  - `scripts/map/map_style.gd`: dark palette, red pin, glowing blue route, rounded arrow.
  - `scripts/map/minimap_proxy_builder.gd`: building and lane-marking layers, new colours.
  - `scripts/map/minimap.gd`: route glow, new arrow.
  - `scripts/map/full_map.gd`: buildings and lane markings, dark column, LUGARES block, controls table, arrival.
  - `scripts/map/gps_router.gd`: arrival detection.
  - `scripts/core/hud.gd`: "Você chegou ao seu destino!" notice and destination clearing.
- **Tests**:
  - `tools/validate_maps.gd`: palette, column, LUGARES, controls table, markers.
  - `tools/validate_gps.gd`: arrival.
  - `tools/capture_maps.gd`: new shots.
- **Docs**: `README.md`.
- **Archive order**: the deltas build on requirements that live in the unarchived changes `interactive-world-map`, `unify-ui-theme` and `evolve-gps-lanes-and-map-layout`. Archive those first, in that order.
- **Performance**:
  - **Minimap**: buildings and lane markings are one extra merged mesh per layer.
  - **Full map**: buildings are drawn only above a zoom level and only inside the view.
  - **Glow**: made from stacked bands, with no new shaders.
- **Out of scope**:
  - the game HUD (except the arrival notice);
  - movement, camera, 3D world and physics;
  - the lane routing logic (only its colour changes).
