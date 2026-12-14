# Spec Delta

## ADDED Requirements

### Requirement: The full map fills the screen

The full map SHALL cover the whole viewport, with the map itself edge to edge,
and SHALL NOT use a side panel, a framed white window or a legend column. The
game view SHALL NOT show through the map.

#### Scenario: Edge-to-edge map
- **WHEN** the full map is opened at 1280×720
- **THEN** map content is drawn up to every edge of the window and no side panel
  is visible

### Requirement: The full map HUD floats over the map and stays minimal

All controls and information SHALL float over the map in fixed screen corners
and SHALL NOT take space away from the map: district name at the top left,
destination chip at the top centre, zoom level and a close button at the top
right, category filters at the bottom left, scale bar at the bottom right and
a controls hint bar at the bottom centre. HUD elements SHALL NOT overlap each
other.

#### Scenario: Corners
- **WHEN** the full map is opened
- **THEN** each HUD element is inside its own corner or edge area and no two
  HUD elements overlap

#### Scenario: Controls hint bar
- **WHEN** the full map is opened
- **THEN** the hint bar lists the controls CLIQUE (destino), DIREITO (limpar),
  SCROLL (zoom) and ARRASTAR (mover)

### Requirement: The map is dragged with the mouse

Holding the left or middle mouse button and moving the mouse SHALL pan the map
so the point under the cursor follows it. Releasing the button SHALL stop the
pan. A press that moves less than a few pixels SHALL count as a click, not a
drag. The view SHALL NOT leave the city bounds.

#### Scenario: Drag moves the map
- **WHEN** the player drags 100 px to the left at zoom 4×
- **THEN** the map content moves 100 px to the left with the cursor and the
  world point under the cursor is the same as when the drag started

#### Scenario: Small movement is a click
- **WHEN** the player presses and releases the left button moving 2 px
- **THEN** the map does not move and the press is handled as a click

#### Scenario: Cannot drag away from the city
- **WHEN** the player drags far beyond the city edge
- **THEN** the view stops at the city bounds

### Requirement: Zoom is anchored on the cursor and shortcuts are available

Scrolling SHALL zoom between 1× and 8× keeping the point under the cursor fixed.
The keys "+" and "−" SHALL zoom around the screen centre, "Home" SHALL restore
the whole-city view and the space bar or "C" SHALL centre the view on the
player.

#### Scenario: Zoom keeps the point under the cursor
- **WHEN** the player scrolls up with the cursor over a plaza
- **THEN** the plaza remains under the cursor after the zoom

#### Scenario: Centre on the player
- **WHEN** the map is zoomed in away from the player and the player presses space
- **THEN** the view is centred on the player's marker, keeping the zoom level

#### Scenario: Zoom limits
- **WHEN** the player keeps scrolling out at 1× or in at 8×
- **THEN** the zoom does not go past those limits

### Requirement: Points of interest show a callout card

Clicking a point of interest SHALL open a callout card next to its icon with the
place name, category, route distance, walking time, the street the route follows
and the call to action "CLIQUE PARA MARCAR O DESTINO", with a thin leader line
to the icon. The card SHALL stay inside the map and SHALL NOT cover the icon, the
player marker or the HUD. Clicking the card or the icon again SHALL mark the
destination; clicking elsewhere SHALL close the card.

#### Scenario: Open the card
- **WHEN** the player clicks the park icon
- **THEN** a card with name, category, distance, time and the street appears
  beside the icon with a line to it

#### Scenario: Card kept inside the map
- **WHEN** the clicked icon is near the right or bottom edge
- **THEN** the card is placed on the side with room and is entirely visible

#### Scenario: Confirm destination from the card
- **WHEN** the card is open and the player clicks the card
- **THEN** that place becomes the destination, the route is drawn and the card
  closes

#### Scenario: Close the card
- **WHEN** the card is open and the player presses Esc or clicks empty land
- **THEN** the card closes; Esc does not close the map in that case

### Requirement: Icons react to the mouse

The icon under the cursor SHALL be highlighted (larger with a halo) and show its
name in a small label, and the cursor SHALL become a pointing hand over it.

#### Scenario: Hover
- **WHEN** the cursor is over an icon
- **THEN** the icon is enlarged with a halo and its name is shown

### Requirement: Category filters replace the legend

The full map SHALL show one chip per category present, with its icon and name.
Clicking a chip SHALL hide or show that category's icons and clusters; hidden
categories SHALL show as dimmed chips. The selected place and the active
destination SHALL stay visible even when their category is hidden.

#### Scenario: Hide a category
- **WHEN** the player clicks the "Parque" chip
- **THEN** park icons disappear, the chip dims, and other icons stay

#### Scenario: Destination stays visible
- **WHEN** the destination is a park and the park category is hidden
- **THEN** the destination pin is still drawn

### Requirement: Esc and M close the map in order

Esc SHALL first close an open callout card and only then close the map; M
SHALL always close the map. Opening the map SHALL start at the whole-city view
with no card open and no category hidden.

#### Scenario: Esc with card
- **WHEN** a card is open and the player presses Esc twice
- **THEN** the first press closes the card and the second closes the map

## MODIFIED Requirements

### Requirement: The full map uses the minimap's route and markers

The full map SHALL draw the active route as a purple band along the roads and
the destination as the same teardrop pin used on the minimap, for both places
and free destinations. It SHALL draw the player as the minimap's purple paper
plane with a white outline, its nose pointing in the character's heading
relative to north. The route SHALL start at the player, like on the minimap.

#### Scenario: Route and pin
- **WHEN** a destination is set and the full map is opened
- **THEN** the route is a purple band from the player to the destination, ending
  at a pin

#### Scenario: Player heading
- **WHEN** the character faces east and the full map is opened
- **THEN** the player's paper plane points to the right of the map

#### Scenario: Free destination uses the same pin
- **WHEN** the player marks an empty point
- **THEN** the pin has the same shape and colour as a place's destination pin

## REMOVED Requirements

### Requirement: Full map interaction is unchanged
**Reason**: The full map is redesigned around direct interaction; the sidebar,
the "Definir como destino GPS" and "Limpar rota" buttons and the legend column no
longer exist.
**Migration**: Use the callout card or a click on the map to set a destination,
right click to clear it, the category chips to filter, and keep M/Esc, zoom,
pan, the scale bar and POI clustering at low zoom, which are all preserved by the
new requirements.
