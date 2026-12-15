# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: The interface follows the white panel style`
- TO: `### Requirement: The interface follows the dark panel style`

## MODIFIED Requirements

### Requirement: The full map shares the minimap palette

The full map SHALL draw land, blocks, building footprints, parks and plazas,
water, sand, roads and lane markings in the same dark colours as the minimap,
with roads as graphite bands with a thin lighter edge and white lane dashes,
wider for more important classes. It SHALL NOT tint the land by district.

#### Scenario: Same colours on both maps
- **WHEN** the same plaza, block, building and road are compared on the minimap
  and the full map
- **THEN** each has the same colour on both maps

#### Scenario: No district tint
- **WHEN** the full map shows two different districts
- **THEN** their land has the same colour, and each district is named by a text
  label only

#### Scenario: Road hierarchy
- **WHEN** an avenue and a residential street are visible on the full map
- **THEN** the avenue is drawn wider than the street, and both have a lighter
  edge

### Requirement: The full map shows only what helps you find your way

The full map SHALL draw the same kinds of information as the minimap (land,
blocks, flat building footprints, green areas, water, roads with lane markings,
railways, points of interest, route, destination, player) plus district and
street names, and SHALL NOT draw sidewalks, crosswalks, trees, street furniture
or buildings in volume.

#### Scenario: Clean map
- **WHEN** the full map is opened over the scenario and zoomed in
- **THEN** it shows roads with lane dashes, blocks, flat building footprints,
  plazas, the POI badges and the player, and no sidewalks, crosswalks, trees or
  signals

### Requirement: The full map uses the minimap's route and markers

The full map SHALL draw the active route as a blue glowing band in the centre of
a travel lane and the destination as the same red GPS teardrop pin used on the
minimap, for both places and free destinations. It SHALL draw the player as the
minimap's rounded white arrow with a light-blue glow, its nose pointing in the
character's heading relative to north. The route SHALL start at the player, like
on the minimap.

#### Scenario: Route and pin
- **WHEN** a destination is set and the full map is opened
- **THEN** the route is a blue band from the player to the destination, ending
  at a red pin

#### Scenario: Player heading
- **WHEN** the character faces east and the full map is opened
- **THEN** the player's arrow points to the right of the map

#### Scenario: Free destination uses the same pin
- **WHEN** the player marks an empty point
- **THEN** the pin has the same shape and colour as a place's destination pin,
  and no cross or orange marker is drawn

### Requirement: The interface follows the dark panel style

Side column panels SHALL be dark and translucent with white text, a discreet
light border, rounded corners and consistent inner margins, using blue for the
player and route, red only for the destination icon, purple for navigation
highlights and orange for actions and place distances.

#### Scenario: Panel style
- **WHEN** the header, destination panel, places block and controls table are
  inspected
- **THEN** each is a dark translucent panel with white text, rounded corners and
  a thin light border

### Requirement: The controls are shown as an aligned table

The side column SHALL show the controls as a compact list with rows CLIQUE →
"Marcar destino", DIREITO → "Limpar destino", SCROLL → "Zoom" and ARRASTAR →
"Mover mapa", with no header row. Each row SHALL be a dark key chip with white
bold text, a short vertical bar and the action in white. All chips SHALL have
the same width and left edge, all bars the same position, and all actions the
same left edge, with uniform spacing between rows.

#### Scenario: Alignment
- **WHEN** the table is inspected
- **THEN** all four key chips have equal width and equal left edge, the four bars
  share one horizontal position, and the four actions share one left edge

#### Scenario: No header
- **WHEN** the table is inspected
- **THEN** it has exactly the four command rows and no "COMANDO" or "AÇÃO" text

### Requirement: The full map interface lives in reserved areas

Controls and information SHALL sit in areas that take no space from the map: the
side column (zoom level, close button, destination panel, places block with its
category filters, controls table). The only overlays on the map viewport SHALL
be the district name, the scale bar and the callout card, and no two interface
elements SHALL overlap.

#### Scenario: Areas
- **WHEN** the full map is opened
- **THEN** zoom, close, destination panel, places block and controls are inside
  the side column, and the viewport only has the district name and the scale
  bar over it

#### Scenario: Nothing over the map
- **WHEN** the controls table and the places block are inspected
- **THEN** they are entirely outside the map viewport, never over streets,
  buildings or parks

### Requirement: Category filters sit in the side column

The full map SHALL show one chip per category present, with its icon and name,
inside the places block of the side column (not over the map). Clicking a chip
SHALL hide or show that category's icons and clusters on the map and its places
in the list; hidden categories SHALL show as dimmed chips. The selected place and
the active destination SHALL stay visible on the map even when their category is
hidden.

#### Scenario: Hide a category
- **WHEN** the player clicks the "Parque" chip
- **THEN** park icons disappear from the map and parks disappear from the list,
  the chip dims, and other icons stay

#### Scenario: Destination stays visible
- **WHEN** the destination is a park and the park category is hidden
- **THEN** the destination pin is still drawn

## ADDED Requirements

### Requirement: Side column blocks share one width

Every block of the side column (header, destination panel, places block,
controls table) SHALL have the same outer width and the same left and right
edges, whatever its content, in the column and in the narrow column.

#### Scenario: Equal widths
- **WHEN** the full map is opened at 1280×720 with a destination active
- **THEN** the header, destination panel, places block and controls table have
  the same width and the same left edge

#### Scenario: Narrow column
- **WHEN** the window is 800 px wide
- **THEN** the blocks still share one width and one left edge

### Requirement: The places block lists places with search

The side column SHALL have a "LUGARES" block with a search field and a list of
the places (points of interest) whose categories are shown, nearest to the
player first. Each row SHALL show the category icon, the place name and the
straight-line distance after an orange dot ("• 80 m"). Typing SHALL keep only
places whose name contains the text, ignoring case and accents. The list SHALL
scroll when it does not fit.

#### Scenario: Sorted by distance
- **WHEN** the full map is opened
- **THEN** the list shows the places nearest first, each with icon, name and
  "• N m"

#### Scenario: Search
- **WHEN** the player types "praca nor" in the search field
- **THEN** only "Praça Norte" stays in the list (case and accents ignored), and
  clearing the field brings all places back

#### Scenario: No match
- **WHEN** no place matches the search
- **THEN** the list shows "Nenhum lugar encontrado"

#### Scenario: Typing does not drive the map
- **WHEN** the search field has focus and the player types "m" or "+"
- **THEN** the letters go to the field, the map stays open and the zoom does not
  change; Esc leaves the field first

### Requirement: Choosing a listed place sets the destination

Clicking a place in the list SHALL set it as the GPS destination, centre the map
on it, open its callout card and update the destination panel, exactly as
setting that place from its callout card.

#### Scenario: Pick from the list
- **WHEN** the player clicks "Praça Norte" in the places list
- **THEN** the route goes to that place, the map centres on it with its card open
  and the destination panel shows its distance

### Requirement: The full map stays cheap to draw

Building footprints and lane markings SHALL NOT make the full map slow on weak
PCs: footprints SHALL only be drawn when zoomed in enough to tell them apart and
only for buildings inside the view, and glows SHALL be made of plain bands, not
special effects.

#### Scenario: Zoomed out
- **WHEN** the full map is zoomed out so far that one metre is less than 1.2 px
  on screen (a whole large city in view)
- **THEN** building footprints are not drawn and the blocks show as plain areas

#### Scenario: Zoomed in
- **WHEN** the full map is zoomed in to a block
- **THEN** the footprints of the buildings in view are drawn and buildings out
  of view are skipped
