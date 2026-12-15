# minimap Specification

## Purpose

Defines the HUD minimap: its rectangular frame, its tilted view that turns with
the game camera, the clean map style that shows only what is needed to find your
way, and the route, player, label and distance information drawn on it.

## Requirements

### Requirement: The minimap is a framed rectangle in the bottom-left corner

The minimap SHALL be a landscape rectangle with a width-to-height ratio between
1.5 and 1.7, anchored to the bottom-left corner of the screen. It SHALL be
framed by a dark double-line border. No part of the map image SHALL be clipped
to a circle, darkened by a vignette or drawn outside the frame.

#### Scenario: Rectangle in the corner
- **WHEN** the HUD is visible at the project's 1280×720 reference resolution
- **THEN** the minimap is a rectangle about 288 px wide and 180 px high whose
  left and bottom edges are within 32 px of the screen's left and bottom edges,
  and it scales with the window like the rest of the HUD

#### Scenario: Map fills the frame to the corners
- **WHEN** the minimap is inspected near its four corners
- **THEN** map content is visible up to the inner line of the frame in every
  corner, with no circular cut-out and no dark vignette

#### Scenario: Double frame
- **WHEN** the minimap frame is inspected
- **THEN** it is drawn as two dark lines separated by a thin light gap

### Requirement: The minimap is seen tilted toward the horizon

The minimap SHALL show the ground in perspective from behind and above the
player, with the line of sight to the player about 28° above the ground (camera
pitch at most 30°: a "horizon" view, not an aerial one), so streets ahead
converge strongly toward the top of the frame. The player SHALL
sit on the horizontal centre line in the lower third of the frame. Ground far
from the player SHALL fade into the map background colour near the top edge.

#### Scenario: Streets converge ahead
- **WHEN** the player stands in the middle of a straight street and faces along it
- **THEN** the street's two edges near the top of the frame (its upper fifth) are
  drawn at most half as far apart as they are at the player

#### Scenario: More ground ahead than behind
- **WHEN** the minimap is shown during normal play
- **THEN** the player marker is in the lower third of the frame, horizontally
  centred, and the ground visible ahead of the player is at least twice as deep
  as the ground visible behind

#### Scenario: Soft horizon
- **WHEN** the top band of the minimap is inspected
- **THEN** far ground blends gradually into the background colour; there is no
  hard line where the map ends and no sky

### Requirement: The minimap turns with the game camera

The minimap SHALL rotate so that the direction the game camera faces on the
ground points up on the minimap. Turning the camera SHALL turn the map; turning
only the character's body without turning the camera SHALL NOT turn the map.

#### Scenario: Camera turns the map
- **WHEN** the player rotates the game camera 90° to the right
- **THEN** the minimap rotates so the ground that was on the right of the
  minimap is now ahead (up)

#### Scenario: Character turning alone does not rotate the map
- **WHEN** the character turns to walk sideways while the camera keeps its
  facing
- **THEN** the minimap does not rotate, and only the player's heading arrow turns

### Requirement: A north marker rides on the frame

The minimap SHALL show an "N" in a small circle on its frame, positioned where a
line from the player toward world north crosses the frame, and SHALL move it
along the frame as the map turns. The marker SHALL never leave the frame or
cover the distance readout.

#### Scenario: Facing north
- **WHEN** the game camera faces world north
- **THEN** the "N" marker sits on the top edge of the frame, horizontally centred

#### Scenario: Facing east
- **WHEN** the game camera faces world east
- **THEN** the "N" marker sits on the left edge of the frame

#### Scenario: Facing south
- **WHEN** the game camera faces world south
- **THEN** the "N" marker sits on the bottom edge of the frame

### Requirement: The minimap shows only what helps you find your way

The minimap SHALL draw land, city blocks, parks and plazas, water, sand, roads,
railways, points of interest, the route, the destination and the player. It
SHALL NOT draw sidewalks, kerbs, lane or crosswalk markings, bike-lane paint,
trees, poles, traffic signals, buildings in volume, vehicles, shadows, lighting,
fog of the 3D world or weather.

#### Scenario: Clean street
- **WHEN** the player stands at a junction with sidewalks, crosswalks, a traffic
  signal and trees
- **THEN** the minimap shows the two roads meeting and the blocks around them,
  and none of the sidewalks, crosswalks, signal or trees

#### Scenario: Weather and time of day do not change the map
- **WHEN** the minimap is compared at noon in clear weather and at night in rain
- **THEN** its colours are the same

### Requirement: The minimap uses the clean light palette

The minimap SHALL use a light palette: very light grey land, blocks a slightly
darker grey, soft green for parks and plazas, light blue for water and pale sand
for beaches. Roads SHALL be white bands with a thin grey-blue outline that
separates them from land and blocks.

#### Scenario: Readable areas
- **WHEN** the minimap shows a road next to a block and a plaza
- **THEN** the road is white with a grey-blue edge, the block is light grey and
  the plaza is soft green, and each is distinguishable from the others

#### Scenario: Water and green areas
- **WHEN** water and a park are both in view
- **THEN** the water is light blue and the park is soft green

### Requirement: Road width shows road importance

Roads on the minimap SHALL be drawn wider for more important classes: highways
and arterials widest, avenues next, then streets, then residential and access
roads. Every road SHALL stay at least 2 px wide on screen. A road SHALL only be
drawn where it exists: its ends are extended to fill a junction only where they
meet another road, never at a dead end.

#### Scenario: No road past a dead end
- **WHEN** the end of the avenue at the scenario's edge, or the end of the street
  at a plaza, is in view
- **THEN** the road band stops at the road's real end and nothing road-like is
  drawn beyond it

#### Scenario: Avenue wider than street
- **WHEN** an avenue and a residential street are both visible at the same
  distance from the player
- **THEN** the avenue is drawn visibly wider than the street

### Requirement: The route is a purple band on the ground

While a GPS route is active, the minimap SHALL draw it as a purple band lying on
the ground along the roads, foreshortened by the tilt like the roads, above roads
and below the player and labels. The destination SHALL be marked by a pin at
least 24 px tall standing upright on it. Without a route neither SHALL be drawn.

#### Scenario: Route follows the streets in perspective
- **WHEN** a destination is set and the route runs ahead along a street, then
  turns
- **THEN** the minimap shows a purple band over that street that narrows with
  distance and turns where the route turns

#### Scenario: Destination pin
- **WHEN** the destination is inside the minimap's view
- **THEN** a teardrop pin with a white outline, at least 24 px tall, stands
  upright with its tip on the destination point

#### Scenario: No route
- **WHEN** no destination is set
- **THEN** no purple band and no pin are drawn

### Requirement: The route line starts at the player

The drawn route SHALL always start at the player's position and follow the
player as they move: the part already walked is not drawn, and the line runs
from the player along the carriageway the player is on to the next turn,
without crossing back over the road. When the player strays more than 20 m from
the route, the route SHALL be recomputed from the player's position.

#### Scenario: Line attached to the player
- **WHEN** a route is active and the player walks along it
- **THEN** the purple band always starts under the player marker

#### Scenario: Along the player's carriageway
- **WHEN** the player is on one side of a divided avenue and the route turns at
  the next junction
- **THEN** the band runs parallel to the avenue on the player's side up to the
  junction, instead of cutting diagonally across the avenue

#### Scenario: Straying recomputes the route
- **WHEN** the player walks 25 m away from the route
- **THEN** a new route from the player's position is drawn

### Requirement: The route follows the carriageways

On a divided road the drawn route SHALL run on a carriageway (the player's, or
the right-hand one after a turn), never along the median. The route SHALL leave
from the player's point on the road toward the side that reaches the
destination soonest, never first running away from it.

#### Scenario: Never on the median
- **WHEN** a route runs along the divided avenue
- **THEN** every part of the band along the avenue lies on a carriageway, at
  least half the median's width away from the avenue's axis

#### Scenario: No detour backwards at the start
- **WHEN** the player is 13 m from the avenue's east end and the destination lies
  west of them
- **THEN** the route leaves westward from the player, without first going to the
  avenue's east end

### Requirement: Divided roads show their median

A road with a central median SHALL show the median as a strip along the middle
of the road, so its two carriageways read as separate. The strip SHALL be
interrupted where another road crosses.

#### Scenario: Avenue median
- **WHEN** the scenario's avenue is in view
- **THEN** a median strip runs along its middle, separating the two carriageways

#### Scenario: Median open at the junction
- **WHEN** the junction of the avenue and the residential street is in view
- **THEN** the median strip stops on both sides of the street and the street
  crosses the avenue without a strip across it

### Requirement: The map image is slightly transparent

The minimap's map image SHALL be drawn at 85% opacity so the game shows faintly
through it. The frame, the player marker, the route pin, the street names,
the distance and the "N" SHALL stay fully opaque.

#### Scenario: Map at 85%
- **WHEN** the minimap is shown over the game
- **THEN** the map image has 85% opacity and the markers and texts are opaque

### Requirement: Street names are written on the road

The minimap SHALL write the names of the roads in view on the road surface,
lying flat on the ground (foreshortened by the tilt like the road), along the
road, in a very light grey, using abbreviations ("Av." for Avenida, "R." for
Rua, and similar). Names SHALL never read upside down, SHALL sit on asphalt (not
on a median) and SHALL NOT be drawn in balloons.

#### Scenario: Names on the scenario's roads
- **WHEN** the avenue and the residential street are both in view
- **THEN** "Av. Principal" is written along the avenue and "R. Residencial"
  along the street, each lying on its road in light grey

#### Scenario: Readable after turning
- **WHEN** the camera turns 180°
- **THEN** the names flip so they still read left to right or bottom to top

#### Scenario: Not on the median
- **WHEN** the avenue's name is written
- **THEN** it lies on one of the avenue's carriageways, not on the median strip

#### Scenario: No balloons
- **WHEN** a route is active
- **THEN** no callout balloons are drawn

### Requirement: The player is a purple paper plane on a ground halo

The player SHALL be shown as a purple paper-plane arrow with a white outline,
at least 20 px across, mirror-symmetric about its nose-to-tail axis, lying flat
on the ground in the same perspective as the map, pointing in the character's
heading, on a soft
translucent white disc lying on the ground (so the tilt draws it as an
ellipse). The marker SHALL always be drawn above the map and the route.

#### Scenario: Player marker
- **WHEN** the minimap is shown
- **THEN** the player appears as a purple paper plane at least 20 px long on a
  flattened white halo in the lower third of the frame

#### Scenario: Balanced plane
- **WHEN** the character faces the same way as the camera
- **THEN** the plane points straight up and its left and right halves are mirror
  images

#### Scenario: Plane lies on the ground
- **WHEN** the character faces the same way as the camera
- **THEN** the plane is drawn shorter than it is wide, like the ground around it,
  and its wings (closer to the camera) look wider than when it faces the camera

#### Scenario: Plane follows the character
- **WHEN** the character turns left while the camera stays still
- **THEN** the plane's nose turns left and the map does not turn

### Requirement: The remaining distance to the destination shows in the corner

While a route is active, the minimap SHALL show in its top-left corner the
remaining road distance from the player to the destination, in metres below
1 km ("850 m") and in kilometres with one decimal and a comma from 1 km up
("12,9 km"). It SHALL update as the player moves along the route. Without a
route nothing SHALL be shown there.

#### Scenario: Distance shrinks while walking the route
- **WHEN** the player walks 100 m along the route
- **THEN** the readout decreases by about 100 m

#### Scenario: Kilometre format
- **WHEN** the remaining distance is 12 940 m
- **THEN** the readout shows "12,9 km"

#### Scenario: No readout without a route
- **WHEN** no destination is set
- **THEN** the top-left corner of the minimap shows no distance

### Requirement: Points of interest show as upright badges

Points of interest within the minimap's view SHALL be drawn as their category
badges, standing upright at their ground position and keeping a constant size on
screen. Badges outside the frame SHALL NOT be drawn.

#### Scenario: Plaza badge
- **WHEN** a plaza POI is ahead of the player within the view
- **THEN** its category badge is drawn upright over the plaza's position

### Requirement: The minimap zooms out with speed

The minimap SHALL show more ground while the player moves fast and return to its
closer view when the player slows down or stops. The change SHALL be smooth,
taking at least half a second.

#### Scenario: Running widens the view
- **WHEN** the player goes from standing still to running for a few seconds
- **THEN** the minimap gradually shows a wider area, and gradually returns when
  the player stops

### Requirement: The minimap is cheap to draw

The minimap SHALL render its own simplified world, unlit and without shadows,
SHALL NOT render the 3D game world, and SHALL keep its world in a small fixed
number of draw calls that does not grow with the number of roads or blocks.

#### Scenario: Own simplified world
- **WHEN** the minimap's viewport is inspected at runtime
- **THEN** it uses its own world containing only the simplified map layers, with
  unshaded materials and shadow casting off

#### Scenario: Hidden with the full map
- **WHEN** the full map is opened
- **THEN** the minimap is hidden, and it shows again, up to date, when the full
  map closes
