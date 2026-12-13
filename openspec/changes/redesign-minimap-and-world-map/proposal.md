# Proposal

## Why

The HUD minimap is a 220 px circle that looks down from straight above on a grey
mock-up of the world: dark asphalt slabs, beige blocks, an orange route, a white
arrow and a vignette ring. The user finds it "very strange". They want a map
that reads like a ride-hailing or navigation app (Uber, Google Maps navigation):
nothing but the information needed to know what is near, how far it is, where
you are and where the green areas are. No sidewalks, no markings, no clutter.

The full map (key M) draws the same data in a different style of its own
(beige land, white roads, orange route, district tints). It should share the new
clean look so both maps read as one system.

The user's references:

- an Uber screen: light grey land, white and pale-blue roads, green parks, a
  route line and callout labels;
- a Google Maps navigation screen: the map is **tilted toward the horizon**
  instead of seen from above, the route is drawn on the ground, the player is a
  dot on a halo disc, and street names sit in callout balloons;
- a flat city map (the "base image"): very light grey land, white roads of a few
  widths, slightly darker grey blocks, soft green parks and light-blue water;
- the user's own sketch: a **rectangle** with a dark double frame, an "N" on the
  frame, a distance ("12,9km") in the top-left corner, a purple route with
  street-name balloons, and the player's dot at the bottom centre;
- GTA as the overall reference for how the minimap behaves in a third-person
  open-world game.

## What Changes

- **Minimap becomes a rectangle** (landscape, roughly 16:10) in the bottom-left
  corner, with a dark double-line frame. The circular mask, the vignette and the
  ring are removed.
- **Tilted "horizon" view**: the minimap camera looks forward and down at an
  angle instead of straight down. The player sits low in the frame (bottom
  centre), so most of the map shows what lies ahead. Far ground fades softly
  into the background colour near the top edge.
- **The map turns with the game camera** (GTA style): what is in front of the
  camera points up on the minimap. The "N" marker slides along the frame to
  stay on the side of world north.
- **Only the needed information** (clean "base image" style):
  - very light grey land, slightly darker grey blocks, soft green parks and
    plazas, light-blue water, pale sand;
  - roads as white bands with a thin grey-blue outline, wider for avenues and
    highways; no sidewalks, kerbs, lane markings, crosswalks, trees, poles or
    buildings;
  - no lighting, shadows or weather on the map.
- **Route and destination**: the GPS route becomes a purple band drawn on the
  ground (so it follows the tilt), with a destination pin. The street names
  along the route show in purple callout balloons.
- **Player marker**: a purple dot with a small white heading arrow, on a soft
  white halo disc lying on the ground.
- **Distance to destination**: while a route is active, the remaining road
  distance shows in the top-left corner ("850 m", "12,9 km"), updated as the
  player moves. Nothing shows there without a route.
- **Points of interest** keep their category badges, drawn upright over the
  tilted ground.
- **Full map (M) adopts the same palette**: same land, block, park, water, road
  and outline colours, purple route and destination pin, purple player dot, and
  street names written along the roads. It stays top-down and north-up (a
  planning map), keeps its panel, sidebar, legend, zoom, POI selection and
  clustering. District tints are dropped from the land so the map stays clean;
  district names stay as labels.
- The unused minimap zoom cycling (`cycle_zoom`, no caller) is replaced by a
  speed-based zoom: the minimap shows a bit more ground when the player runs.

## Capabilities

### New Capabilities
- `minimap`: the HUD minimap: shape, frame and position, tilted view and
  rotation, what it shows and in which style, route, player marker, labels,
  distance readout and its runtime cost.
- `world-map`: the full map opened with M: its visual style (shared palette with
  the minimap), route, player marker and street labels. Interaction (zoom, pan,
  POI selection, destination) is unchanged and only restated where the style
  touches it.

### Modified Capabilities
_None_. No existing spec covers the maps; the street specs describe the 3D
world, which this change does not touch.

## Impact

- `scripts/map/minimap.gd`: rewritten around a rectangular frame, a tilted
  perspective camera that follows the game camera's yaw, a ground route ribbon,
  a ground player halo, projected labels and the distance readout.
- `scripts/map/minimap_proxy_builder.gd`: new clean palette, road outlines,
  layer order; the mock-up stays a cheap unshaded `own_world_3d` scene.
- New shared palette script (e.g. `scripts/map/map_style.gd`) used by both maps.
- `scripts/map/full_map.gd`: palette, road outline drawing, purple route and
  pin, purple player marker, street-name labels, no district tints.
- `scripts/map/gps_router.gd`: remaining-distance query and road names along the
  route.
- `shaders/minimap_mask.gdshader`: removed (replaced by a rectangular frame drawn
  as UI) or replaced by a small horizon-fade shader.
- `scenes/main/HUD.tscn`: minimap node resized to the rectangle; `GpsInfo` label
  checked for overlap.
- `scripts/core/hud.gd`: comments describing the "circular" minimap.
- `tools/validate_project.gd`: minimap checks updated (rectangle, bottom-left,
  SubViewport, perspective camera); a capture tool for the new minimap and full
  map.
- No change to the 3D world, the road graph or the player.
