# Design

## Context

See proposal.md (Why) for motivation and the specs for the required behaviour.
The current state that shapes the approach:

- `scripts/map/minimap.gd` is a 220×220 `Control` in `HUD.tscn` (base viewport
  1280×720, stretch `canvas_items`). It owns a `SubViewport` with
  `own_world_3d = true`, an orthographic `Camera3D` 900 m above the player
  rotated by the character's `Visual` yaw, a `TextureRect` with
  `shaders/minimap_mask.gdshader` (circle, vignette, ring) and an `Overlay`
  `Control` that draws route, POIs, "N", zoom name and the arrow in 2D, using
  its own `_world_to_minimap()` maths. It refreshes the overlay at 20 Hz.
- `scripts/map/minimap_proxy_builder.gd` builds the minimap's world: one unlit
  `MultiMesh` per layer (background, sea/beach/river, island land, roads,
  highways, railways, blocks, parks, sea wall). It is used only by the minimap.
- `scripts/map/full_map.gd` draws everything in 2D on a `Control` canvas from
  `CityMapData`, with its own palette constants, district tints and an orange
  route.
- `GpsRouter.route` holds `points` (player position, graph nodes, target) and a
  `distance_m` computed once when the route is set. `RoadGraph` adjacency knows
  the road id of each edge; `CityMapData.roads[i]["name"]` holds names
  ("Avenida Principal", "Rua Residencial" in the scenario).
- The scenario is 100×100 m with two roads, four blocks and two plazas; the
  legacy 25 km² city code path still feeds the same structures and should keep
  working.
- The player has a `SpringArm/Camera3D` driven by `CameraDirector`; the active
  camera is reachable with `get_viewport().get_camera_3d()` from the HUD.

## Goals / Non-Goals

**Goals:**
- One shared style definition used by both maps, so their colours cannot drift.
- Keep the minimap's cost flat: a handful of unlit draw calls in its own world,
  independent of city size.
- Make the perspective consistent: anything that lies on the ground (roads,
  route, halo) foreshortens; anything that must be read (labels, badges, pin,
  "N", distance) stays upright and constant-size.

**Non-Goals:**
- No turn-by-turn instruction banner, ETA or voice guidance (only the remaining
  distance).
- No night or weather variant of the map palette.
- No change to route computation (A*, one-way handling) or to POI data.
- No minimap on/off or size settings menu.

## Decisions

### D1. Shared palette in `scripts/map/map_style.gd`

A `class_name MapStyle` script with constants: background/land, block, park,
water, sand, road fill, road outline, railway, route purple, route outline,
player purple, halo white, label text/halo, balloon fill, frame dark/light, plus
per-class road widths (map metres) and screen-space minimum width. Both
`minimap_proxy_builder.gd` and `full_map.gd` read only from it.

Starting values (tuned against the user's "base image"): land `#F2F3F5`, block
`#E3E5E9`, park `#C9E7C1`, water `#A9D3EC`, sand `#F3EBD3`, road fill `#FFFFFF`,
road outline `#C3CBD8`, railway `#B4B8C0`, route `#7B2FF7` with outline
`#5A1BC4`, player `#7B2FF7`.

*Alternative*: keep two palettes and copy values. Rejected: the specs require the
same colours on both maps, and the copies drifted before (beige vs grey today).

### D2. Tilted perspective camera that follows the game camera's yaw

The minimap camera becomes `PROJECTION_PERSPECTIVE` (narrow FOV, ~30°) placed
behind and above the player along the camera's facing, pitched ~55° down, with
its target point offset forward so the player lands in the lower third. The
camera distance scales with the zoom factor (D8). Each frame:

`yaw = active_game_camera.global_rotation.y` → camera basis = yaw then pitch;
position = player + back(yaw) · d·cos(pitch) + up · d·sin(pitch) − forward
offset handled through the look-at target.

Using the game camera (not `Visual`) matches the user's choice (GTA style) and
keeps the map still while the character strafes.

*Alternatives*: orthographic camera with a pitch (no convergence, does not read
as "horizon"); rendering the overlay as a skewed 2D image (cheap, but labels and
route would need hand-made projection and depth sorting). Rejected.

### D3. Horizon fade by distance in the proxy materials

Far ground must blend into the background colour (no sky, no hard edge). The
SubViewport background is set to the land colour (`Environment` with
`BG_COLOR`, no sky, no tonemap surprises — `TONE_MAPPER_LINEAR`, fog off), and
the proxy layers use one tiny shared `spatial` shader (`unshaded`,
`shadows_disabled`) that mixes the albedo toward the background colour by
camera distance (`smoothstep(fade_start, fade_end, dist)`). The fade distances
are uniforms updated with the zoom.

*Alternative*: Godot fog in the minimap environment. Rejected: depth fog in an
unshaded `own_world_3d` scene is harder to control and adds cost; a shader
uniform is exact and free.

### D4. Rectangular frame drawn as UI, mask shader removed

The `TextureRect` shows the SubViewport with no mask. A `Frame` `Control`
on top draws the double border (dark outer line, thin light gap, dark inner
line). `shaders/minimap_mask.gdshader` is deleted. The SubViewport renders at
the minimap's on-screen size times the content scale so text-free map lines stay
crisp, with MSAA 2× (cheap at ~288×180 base).

### D5. Roads with outlines in the proxy

Each road is drawn twice in two `MultiMesh` layers: an outline layer (road width
+ 2·outline) slightly below, and a fill layer on top. The drawing width is the
road's **real** width (`road["width"]`), with a per-class minimum from
`MapStyle` so the hierarchy holds and no street gets too thin. *Changed during
implementation*: a narrower "reading" width was tried first, but a player
standing on the real carriageway then appeared beside the road on the map
(scenario avenue: 8.5 m on the map vs ~28 m real). Drawing true width keeps
"where am I" correct; the minimap camera was raised (70 m at zoom 1) to keep
context around wide avenues. The outline is 6% of the width, clamped to
0.5–1.2 m. Junctions look clean because all outlines are below all fills.
Layer order (low → high): water, sand, island land, blocks, parks, sea wall,
railways, road outline, road fill, route outline, route fill, halo. Ordering
comes from `render_priority` with depth testing off (all layers are flat), so
there is no z-fighting at any distance.

### D6. Route ribbon and halo as ground meshes in the minimap world

- **Route**: an `ArrayMesh` triangle strip built from `GpsRouter.route.points`
  (offset left/right by half width with mitred joins), plus a wider darker strip
  beneath as outline. Rebuilt only when the route changes (compare a route
  revision counter or the points array), and trimmed to start at the player's
  projection on the route so the walked part disappears.
- **Halo**: a flat translucent disc mesh (unshaded, alpha) that follows the
  player at ground level, so perspective turns it into an ellipse.
- The purple dot and arrow stay as 2D overlay at the player's projected position
  (`camera.unproject_position`) so they keep a constant size and stay above
  everything.

*Alternative*: project the route polyline into 2D and draw it in the overlay.
Rejected: constant-width lines do not foreshorten and fight the tilt the user
asked for.

### D7. Overlay elements via `unproject_position`

The overlay keeps drawing in 2D, but the custom `_world_to_minimap()` is replaced
by `_camera.unproject_position(world)` scaled from SubViewport pixels to overlay
pixels, with `_camera.is_position_behind()` and a frame-rect test for culling.
Drawn in the overlay: POI badges (existing `PoiIcons.draw_badge`), the
destination pin, the player dot + arrow (arrow angle = character yaw − camera
yaw), callout balloons, the "N" marker and the distance readout.

- **"N" on the frame**: take the screen direction of world north from the
  player's projected position (project player + (0, 0, −50)) and intersect that
  ray with the frame rectangle inset by the marker radius. Clamp away from the
  top-left distance box.
- **Balloons** (superseded by D12: names are written on the road): for the current and next route roads, pick an anchor point on
  the route segment of that road that is inside the frame and away from the
  player (prefer the segment midpoint, then slide along); draw a rounded purple
  box with white text and a small tail toward the anchor; if two boxes overlap,
  push the second along its segment or drop it.

### D8. Speed-based zoom replaces `cycle_zoom`

A zoom factor between 1.0 (walking; camera 70 m up, ~75 m of ground ahead) and ~1.6 (sprinting or
vehicle speeds) follows the player's horizontal speed through a critically
damped smoothing (time constant ≥ 0.5 s). It scales camera distance and the fade
distances. `cycle_zoom()`/`zoom_name()` and the zoom label are removed (no
callers).

### D9. GPS helpers for distance and street names

`GpsRouter` gains:
- `remaining_distance(player_xz) -> float`: project the player onto the route
  polyline (closest segment), return the length from that projection to the end.
  The minimap calls it at the overlay rate (20 Hz) — routes are tens of points.
- per-segment road ids recorded when the route is built (from the edge used
  between consecutive path nodes; first and last legs take the nearest road), and
  `road_names_ahead(player_xz, count) -> Array[{name, segment}]` returning the
  current road and the next differently named road.

Format: below 1000 m → `"%d m"` rounded to 10 m; otherwise one decimal with a
comma (`"12,9 km"`).

### D10. Full map restyle in place

`full_map.gd` keeps its layout, input and clustering code. Its draw pass changes:
palette from `MapStyle`; roads drawn as outline pass then fill pass with
`MapStyle` widths scaled by zoom; district tint rectangles removed (names kept);
route as a purple polyline with outline; destination pin and purple player
marker drawn with the same helper as the minimap (a small static
`MapMarkers` drawer, or functions on `MapStyle`, taking a `CanvasItem`). Street
names: for each road, if its on-screen length exceeds the text width + margin,
draw the name rotated along the road (flip angle into −90°…90°) with a light
halo, skipping labels whose rotated rect overlaps an already-placed label or a
POI badge.

### D11. Adjustments after the first in-game test

- **Median**: roads may carry `median` (m); the scenario avenue sets
  `ScenarioPlan.AVE_MEDIAN_W`. `MinimapProxyBuilder.median_segments()` cuts the
  strip where another road crosses, by half that road's drawing width (the
  scenario median ends exactly at the street kerb), and both maps draw the same
  quads (outline + light green fill).
- **Player icon**: a paper plane traced from the Telegram glyph
  (`MapStyle.PLANE_RAW`), rotated so its nose points up, drawn purple with a
  white outline (24 px on the minimap, 28 px on the full map).
- **Route drawn from the player**: `GpsRouter.display_path()` starts at the
  player, keeps the player's lateral offset along the current road up to the next
  route vertex (so the line runs on the player's carriageway instead of cutting
  diagonally across a divided avenue) and drops points that would make the line
  turn back. The remaining distance is the length of that path.
  `reroute_if_needed()` recomputes the route from the player when they are more
  than 20 m from it (the HUD calls it at its 10 Hz refresh).
- **Pin**: teardrop built from tangent lines to the head, white outline, 26 px
  tall on the minimap (radius 9) and 32 px on the full map (radius 11).
- **Opacity**: only the minimap's map image is at 85% (`self_modulate` of the
  `Surface`); frame, plane, pin, distance and "N" stay opaque.

### D12. Adjustments after the second in-game test

- **Camera**: `Minimap.VIEW_ANGLE_DEG = 35` is the angle of the line of sight to
  the player above the ground; `camera_pitch_deg()` derives the tilt from it
  (≈25°, FOV 34°, height 50 m keeps the scale near the player). The top edge
  looks ~8° below the horizon, so the far ground fades out ~350 m away.
- **Player icon**: symmetric four-point paper plane (`MapStyle.PLANE_TEMPLATE`)
  with a lighter centre fold. On the minimap it is laid on the ground:
  `player_ground_polygon()` places the template in metres (8.5 m × zoom) around
  the player and projects it with the map camera, so it foreshortens like the
  streets. The full map keeps the flat 2D icon.
- **Road ends**: `road_quads()` extends a road end by half its width only where
  it meets another road; dead ends stop at the real end (scenario edge, plaza).
- **GPS on the carriageways**: `set_destination()` starts at the player's
  projection on the nearest road and picks the bracketing junction with the
  lower total cost, so it never goes to the far end first. `display_path()`
  offsets each segment laterally: the first keeps the player's offset when they
  are on the road (on a divided road, if they are outside the median), later
  segments on a divided road use the right-hand carriageway
  (`median/2 + (width − median)/4` from the axis); corners are line
  intersections. The line never runs along the median.
- **Street names on the road**: balloons were removed. The minimap pools 8
  `Label3D` nodes lying flat in the proxy world (unshaded, no depth test,
  priority above the median, `MapStyle.STREET_LABEL` light grey), abbreviated by
  `MapStyle.abbreviate_street()` ("Av.", "R.", "Tv."...). Each road picks the
  free spot closest to a point ahead of the player, away from junctions and the
  plane, fully inside the frame, on a carriageway (the player's side first, then
  the other); the text flips 180° when it would read upside down. The full map
  uses the same abbreviations and colour and treats median quads as obstacles.

## Risks / Trade-offs

- [Perspective makes labels jitter as the camera moves] → overlay updates
  positions every frame (cheap: a few points), only the rebuild of POI lists stays
  at 20 Hz.
- [Narrow FOV + tilt shows the map's outer edge at low zoom in the 100 m
  scenario] → background colour = land colour and the distance fade hide the
  edge; validate with a capture at the scenario border.
- [Game camera yaw is unavailable (cutscene, no current camera)] → fall back to
  the character's `Visual` yaw.
- [Route outline z-fighting with road fills] → separate fixed y offsets per
  layer (as today) and a small depth bias; the camera never looks from below.
- [Removing district tints loses information in the legacy city] → district
  names remain as labels; the scenario has a single district anyway.
- [Existing validation expects `MinimapViewport` and bottom-left anchoring] →
  keep the node name and anchoring; extend the checks rather than replace them.

## Migration Plan

Pure client-side visual change, no saved data. Implement minimap and full map in
separate steps so each can be verified with captures; rollback is reverting the
commits. The mask shader is removed only once the frame replaces it.

## Open Questions

- Exact pitch (45°–65°), FOV and colours will be tuned against captures with the
  user; the specs only bound them.
