# world-map Specification

## Purpose

Defines the full map opened with M: a clean, top-down, north-up planning map that
shares the minimap's palette and markers, so the player reads the city the same
way on both maps.

## Requirements

### Requirement: The full map is top-down and north-up

The full map SHALL show the city from straight above with world north at the top
of the map area. It SHALL NOT tilt or rotate with the camera or the player.

#### Scenario: North at the top
- **WHEN** the full map is opened while the game camera faces south
- **THEN** world north is still at the top of the map area

### Requirement: The full map shares the minimap palette

The full map SHALL draw land, blocks, parks and plazas, water, sand and roads in
the same colours as the minimap, with roads as white bands with a thin grey-blue
outline, wider for more important classes. It SHALL NOT tint the land by
district.

#### Scenario: Same colours on both maps
- **WHEN** the same plaza, block and road are compared on the minimap and the
  full map
- **THEN** each has the same colour on both maps

#### Scenario: No district tint
- **WHEN** the full map shows two different districts
- **THEN** their land has the same colour, and each district is named by a text
  label only

#### Scenario: Road hierarchy
- **WHEN** an avenue and a residential street are visible on the full map
- **THEN** the avenue is drawn wider than the street, and both have a grey-blue
  outline

### Requirement: The full map shows only what helps you find your way

The full map SHALL draw the same kinds of information as the minimap (land,
blocks, green areas, water, roads, railways, points of interest, route,
destination, player) plus district and street names, and SHALL NOT draw
sidewalks, markings, trees, street furniture or buildings.

#### Scenario: Clean map
- **WHEN** the full map is opened over the scenario
- **THEN** it shows roads, blocks, plazas, the POI badges and the player, and no
  sidewalks, markings, trees or signals

### Requirement: Street names are written along the roads

The full map SHALL write each named road's name along the road, readable
(never upside down), in the same very light grey and abbreviations as the
minimap ("Av.", "R."), when the road is long enough on screen to hold the name.
Names SHALL NOT overlap each other, POI badges, the route or a median.

#### Scenario: Names of the scenario's roads
- **WHEN** the full map is opened over the scenario at default zoom
- **THEN** "Av. Principal" is written along the avenue and "R. Residencial"
  along the street, both readable left to right or bottom to top

#### Scenario: Short roads unlabelled
- **WHEN** a road is shorter on screen than its name
- **THEN** its name is not drawn

### Requirement: The full map uses the minimap's route and markers

The full map SHALL draw the active route as a purple band along the roads and
the destination as the same teardrop pin used on the minimap. It SHALL draw the
player as the minimap's purple paper plane with a white outline, its nose
pointing in the character's heading relative to north. The route SHALL start at
the player, like on the minimap.

#### Scenario: Route and pin
- **WHEN** a destination is set and the full map is opened
- **THEN** the route is a purple band from the player to the destination, ending
  at a pin

#### Scenario: Player heading
- **WHEN** the character faces east and the full map is opened
- **THEN** the player's paper plane points to the right of the map

### Requirement: The full map shows avenue medians

The full map SHALL draw a road's central median as a strip along its middle,
interrupted where another road crosses, the same way as the minimap.

#### Scenario: Median on the full map
- **WHEN** the full map is opened over the scenario
- **THEN** the avenue shows a median strip on both sides of the junction and none
  across the residential street

### Requirement: Full map interaction is unchanged

Restyling SHALL NOT change how the full map is used: it opens and closes with M,
keeps its zoom and pan, the POI sidebar with selection and "set destination",
the legend, the scale bar and POI clustering at low zoom.

#### Scenario: Set a destination from the restyled map
- **WHEN** the player opens the full map, selects a POI and presses the
  destination button
- **THEN** the route is computed and appears as a purple band on both the full
  map and the minimap
