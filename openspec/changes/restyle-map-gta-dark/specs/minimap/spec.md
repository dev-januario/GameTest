# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: The minimap uses the clean light palette`
- TO: `### Requirement: The minimap uses the dark street palette`

- FROM: `### Requirement: The route is a purple band on the ground`
- TO: `### Requirement: The route is a blue band on the ground`

- FROM: `### Requirement: The player is a blue paper plane on a ground halo`
- TO: `### Requirement: The player is a rounded arrow with a light-blue glow`

## MODIFIED Requirements

### Requirement: The minimap shows only what helps you find your way

The minimap SHALL draw land, city blocks, parks and plazas, water, sand, roads
with their lane markings (white dashed lane dividers and the centre line),
flat building footprints, railways, points of interest, the route, the
destination and the player. It SHALL NOT draw sidewalks, kerbs, crosswalk
markings, bike-lane paint, trees, poles, traffic signals, buildings in volume,
vehicles, shadows, lighting, fog of the 3D world or weather.

#### Scenario: Clean street
- **WHEN** the player stands at a junction with sidewalks, crosswalks, a traffic
  signal and trees
- **THEN** the minimap shows the two roads meeting with their lane dashes and the
  blocks and building footprints around them, and none of the sidewalks,
  crosswalks, signal or trees

#### Scenario: Lane markings
- **WHEN** the avenue is in view
- **THEN** white dashes separate the lanes of each carriageway and no dash is
  drawn over the median or outside the asphalt

#### Scenario: Flat buildings
- **WHEN** a block with buildings is in view
- **THEN** each building appears as a flat grey footprint with a subtle edge,
  with no height, walls or shadow

#### Scenario: Weather and time of day do not change the map
- **WHEN** the minimap is compared at noon in clear weather and at night in rain
- **THEN** its colours are the same

### Requirement: The minimap uses the dark street palette

The minimap SHALL use a dark palette: dark grey land and blocks, graphite asphalt
slightly lighter than the land, grey building footprints, dark green parks,
plazas and medians, dark teal water and muted sand for beaches. Roads SHALL be
graphite bands with a thin lighter edge that separates them from land and
blocks, and lane markings SHALL be white.

#### Scenario: Readable areas
- **WHEN** the minimap shows a road next to a block, a building and a plaza
- **THEN** the road is graphite with a lighter edge and white dashes, the block
  is dark grey, the building is a lighter grey and the plaza is dark green, and
  each is distinguishable from the others

#### Scenario: Water and green areas
- **WHEN** water and a park are both in view
- **THEN** the water is dark teal and the park is dark green

#### Scenario: Same colours as the full map
- **WHEN** the same block, building, park and road are compared on the minimap
  and the full map
- **THEN** each has the same colour on both maps

### Requirement: The route is a blue band on the ground

While a GPS route is active, the minimap SHALL draw it as a blue band with a
soft lighter glow lying on the ground along the lane, foreshortened by the tilt
like the roads, above roads and below the player and labels. The destination
SHALL be marked by a red GPS teardrop pin with a white hole and outline, at
least 24 px tall, standing upright on it. Without a route neither SHALL be drawn.

#### Scenario: Route follows the streets in perspective
- **WHEN** a destination is set and the route runs ahead along a street, then
  turns
- **THEN** the minimap shows a blue glowing band over that street that narrows
  with distance and turns where the route turns

#### Scenario: Destination pin
- **WHEN** the destination is inside the minimap's view
- **THEN** a red teardrop pin with a white hole and white outline, at least
  24 px tall, stands upright with its tip on the destination point

#### Scenario: Never an X
- **WHEN** any destination is shown
- **THEN** it is marked by the red teardrop pin and never by a cross or an
  orange marker

#### Scenario: No route
- **WHEN** no destination is set
- **THEN** no blue band and no pin are drawn

### Requirement: The player is a rounded arrow with a light-blue glow

The player SHALL be shown as a navigation arrow (chevron) with rounded corners,
filled white with a light-blue outline and a soft light-blue glow, at least
20 px across, mirror-symmetric about its nose-to-tail axis, lying flat on the
ground in the same perspective as the map, pointing in the character's heading,
on a soft translucent disc lying on the ground (so the tilt draws it as an
ellipse). The marker SHALL always be drawn above the map and the route.

#### Scenario: Player marker
- **WHEN** the minimap is shown
- **THEN** the player appears as a white rounded arrow with a light-blue glow, at
  least 20 px long, on a flattened halo in the lower third of the frame

#### Scenario: Rounded corners
- **WHEN** the arrow is inspected at its tip and wing ends
- **THEN** each corner is rounded, with no sharp spike

#### Scenario: Balanced arrow
- **WHEN** the character faces the same way as the camera
- **THEN** the arrow points straight up and its left and right halves are
  mirror images

#### Scenario: Arrow lies on the ground
- **WHEN** the character faces the same way as the camera
- **THEN** the arrow is drawn shorter than it is wide, like the ground around
  it, and its wings (closer to the camera) look wider than when it faces the
  camera

#### Scenario: Arrow follows the character
- **WHEN** the character turns left while the camera stays still
- **THEN** the arrow's nose turns left and the map does not turn
