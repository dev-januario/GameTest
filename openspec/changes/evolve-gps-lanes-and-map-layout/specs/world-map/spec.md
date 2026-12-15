# Spec Delta

## ADDED Requirements

### Requirement: The full map has its own viewport beside a side column

The full map screen SHALL be split into a map viewport, which holds the map
itself, and a reserved side column on the right with the destination panel at its
top and the controls table at its bottom. The map viewport SHALL be a real viewport of its
own (its size is the screen minus the column), and zoom, panning, scale,
projection, markers and drawing SHALL all work relative to it. The map SHALL
clip to the viewport and the game view SHALL NOT show through.

#### Scenario: Split layout
- **WHEN** the full map is opened at 1280×720
- **THEN** the map viewport and the side column do not overlap, and together
  they cover the whole screen

#### Scenario: Controls work in the viewport
- **WHEN** the player zooms and drags inside the viewport
- **THEN** the point under the cursor stays under it, using the viewport centre
  as origin, and clicks on the column do not move or mark the map

#### Scenario: Small window
- **WHEN** the window is narrower than 900 px
- **THEN** the column narrows; below 640 px it moves under the map as a
  horizontal band; in both cases no panel covers the map viewport

### Requirement: The full map interface lives in reserved areas

Controls and information SHALL sit in areas that take no space from the map: the
side column (zoom level, close button, destination panel, category filters,
controls table). The only overlays on the map viewport SHALL be the district
name, the scale bar and the callout card, and no two interface elements SHALL
overlap.

#### Scenario: Areas
- **WHEN** the full map is opened
- **THEN** zoom, close, destination panel, filters and controls are inside the
  side column, and the viewport only has the district name and the scale bar over
  it

#### Scenario: Nothing over the map
- **WHEN** the controls table is inspected
- **THEN** it is entirely outside the map viewport, never over streets, buildings
  or parks

### Requirement: The controls are shown as an aligned table

The side column SHALL show the controls as a compact table with rows CLIQUE →
"Marcar destino", DIREITO → "Limpar destino", SCROLL → "Zoom" and ARRASTAR →
"Mover mapa". Every command button SHALL have the same width and start at the same
horizontal position, with dark background and white text; the descriptions SHALL
start at the same position on a white background with dark text, with a vertical
separator between command and description and uniform spacing between rows.

#### Scenario: Alignment
- **WHEN** the table is inspected
- **THEN** all four command buttons have equal width and equal left edge, and all
  four descriptions have equal left edge

#### Scenario: Colours
- **WHEN** the table is inspected
- **THEN** the buttons are black or graphite with white text and the descriptions
  are dark text on white

### Requirement: The interface follows the white panel style

Panels SHALL be mostly white with black text, purple for the route and
navigation, blue for the player and movement, and orange for destination markers.
Panels SHALL have rounded corners, discreet borders and soft shadows, with
consistent spacing.

#### Scenario: Panel style
- **WHEN** the destination panel and the controls table are inspected
- **THEN** they are white, with rounded corners, a thin border and a soft shadow

### Requirement: Category filters sit in the side column

The full map SHALL show one chip per category present, with its icon and name,
in the side column (not over the map). Clicking a chip SHALL hide or show that category's icons and
clusters; hidden categories SHALL show as dimmed chips. The selected place and the
active destination SHALL stay visible even when their category is hidden.

#### Scenario: Hide a category
- **WHEN** the player clicks the "Parque" chip
- **THEN** park icons disappear, the chip dims, and other icons stay

#### Scenario: Destination stays visible
- **WHEN** the destination is a park and the park category is hidden
- **THEN** the destination pin is still drawn
