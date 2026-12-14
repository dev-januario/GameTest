# Spec Delta

## Purpose

Gives the whole game interface one identity: black game HUD and loading screen,
a light map with green parks and white roads, and purple, orange and blue as the
only detail colours, each with a fixed role, read from a single shared
definition.

## ADDED Requirements

### Requirement: The interface mixes black surfaces and light map surfaces

The game HUD over the 3D scene and the loading screen SHALL use black or
near-black backgrounds. The minimap, the full map and its menu SHALL use light
surfaces: a light map with green parks and white roads, and white panels with
dark text.

#### Scenario: HUD panels
- **WHEN** the game HUD is shown over the 3D scene
- **THEN** its panels are near-black and their borders, headings and values use
  purple, orange or blue only

#### Scenario: Light map and menu
- **WHEN** the full map is open
- **THEN** the land is light, parks are green, roads are white, and the menu
  panels are white with dark text and thin accents

#### Scenario: Loading screen
- **WHEN** the loading screen is shown
- **THEN** its background is black and its title, status and progress use the
  accent colours

#### Scenario: No leftover colours
- **WHEN** the HUD, loading screen and map menu are inspected
- **THEN** none of them uses the former yellow, green, cream or blue-grey chrome
  colours

### Requirement: Only three detail colours are used

Interface chrome (panels, borders, buttons, text, badges) SHALL use only purple,
orange and blue as detail colours, plus white, black and greys for text and
lines. No other hue SHALL be used for chrome.

#### Scenario: One palette
- **WHEN** any interface screen is inspected
- **THEN** its chrome colours are white, black, greys, purple, orange or blue

### Requirement: Each accent colour has one role

Purple SHALL mean route, path and navigation; orange SHALL mean action and
emphasis (callout call to action, selection, destination); blue SHALL mean
information (titles, filters, distances, supporting text). A given kind of
element SHALL use the same colour on every screen.

#### Scenario: Route and destination
- **WHEN** a destination is active
- **THEN** the route is purple and the destination pin and the callout's call
  to action are orange, on the minimap, the full map and the HUD

#### Scenario: Information
- **WHEN** the full map shows the destination distance and the minimap shows its
  distance readout
- **THEN** they are blue

### Requirement: Colours are defined once

All interface colours SHALL come from one shared theme definition. Screens SHALL
NOT hold their own colour literals for chrome, so changing a colour in the theme
changes it everywhere.

#### Scenario: Single source
- **WHEN** the theme's purple is changed
- **THEN** the minimap route, the full map route and the HUD navigation text all
  change to it without further edits

### Requirement: Text stays readable on black

Body text SHALL have a contrast ratio of at least 4.5:1 against its background
and large text (18 px or more) at least 3:1, for white, grey and each accent
colour on the interface backgrounds.

#### Scenario: Accent text contrast
- **WHEN** purple, orange and blue text is drawn on its panel (light accents on black panels,
  strong accents on white panels)
- **THEN** each text colour has a contrast ratio of at least 4.5:1 against it

### Requirement: Place badges use only the accent colours

Each place category SHALL be drawn in one of the three accent colours (grouped by
kind of place) on a white badge, instead of one colour per category. The same
category SHALL have the same colour on the minimap, the full map, its filter
chips and its callout card.

#### Scenario: Colour per group
- **WHEN** places of different categories are shown on the full map
- **THEN** every badge is purple, orange or blue, and badges of one
  category share a colour

#### Scenario: Same colour everywhere
- **WHEN** a category appears on the full map, as a filter chip and in the
  callout card
- **THEN** all three use the same colour
