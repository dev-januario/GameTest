# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: The interface mixes black surfaces and light map surfaces`
- TO: `### Requirement: The interface uses black and dark map surfaces`

- FROM: `### Requirement: Only three detail colours are used`
- TO: `### Requirement: Detail colours are limited to the accent set`

## MODIFIED Requirements

### Requirement: The interface uses black and dark map surfaces

The game HUD over the 3D scene and the loading screen SHALL use black or
near-black backgrounds. The minimap, the full map and its menu SHALL use dark
surfaces: a dark street map (graphite roads, dark grey blocks, dark green parks)
and dark translucent panels with white text.

#### Scenario: HUD panels
- **WHEN** the game HUD is shown over the 3D scene
- **THEN** its panels are near-black and their borders, headings and values use
  the accent colours only

#### Scenario: Dark map and menu
- **WHEN** the full map is open
- **THEN** the land and blocks are dark grey, parks are dark green, roads are
  graphite with white lane dashes, and the menu panels are dark translucent
  with white text

#### Scenario: Loading screen
- **WHEN** the loading screen is shown
- **THEN** its background is black and its title, status and progress use the
  accent colours

#### Scenario: No leftover colours
- **WHEN** the HUD, loading screen and map menu are inspected
- **THEN** none of them uses the former yellow, green, cream or blue-grey chrome
  colours, and the map menu has no white panels

### Requirement: Detail colours are limited to the accent set

Interface chrome (panels, borders, buttons, text, badges) SHALL use only purple,
orange and blue as detail colours, plus red for the destination marker only,
and white, black and greys for text and lines. No other hue SHALL be used for
chrome.

#### Scenario: One palette
- **WHEN** any interface screen is inspected
- **THEN** its chrome colours are white, black, greys, purple, orange or blue,
  and red appears only on the destination pin and its icon

### Requirement: Each accent colour has one role

Blue SHALL mean the player and the GPS route; red SHALL mean the destination
(its pin and the destination panel icon); purple SHALL mean navigation
highlights (remaining distance, selection); orange SHALL mean action and
emphasis (callout call to action, place distances in lists). A given kind of
element SHALL use the same colour on every screen.

#### Scenario: Route and destination
- **WHEN** a destination is active
- **THEN** the route is blue and the destination pin is red, on the minimap and
  the full map

#### Scenario: Information
- **WHEN** the full map shows the destination distance and the places list
  shows place distances
- **THEN** the destination distance is purple and the place distances have an
  orange dot

### Requirement: Text stays readable on black

Body text SHALL have a contrast ratio of at least 4.5:1 against its background
and large text (18 px or more) at least 3:1, for white, grey and each accent
colour on the interface backgrounds.

#### Scenario: Accent text contrast
- **WHEN** purple, orange and blue text is drawn on its dark panel
- **THEN** each text colour has a contrast ratio of at least 4.5:1 against it
