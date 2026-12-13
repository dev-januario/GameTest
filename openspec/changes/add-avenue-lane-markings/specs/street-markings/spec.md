## MODIFIED Requirements

### Requirement: Bike lane is the only painted road surface

The scenario SHALL generate the red bike lane strip on the avenue as its only
painted lane surface. White or yellow paint MAY appear only as the bike lane's own
markings, the intersection crosswalks, the box junction and the markings of each
road arm's class, street or avenue. Every other road marking MUST NOT be
generated.

#### Scenario: Bike lane is present

- **WHEN** the avenue is inspected
- **THEN** the red bike lane strip is present on both sides of the median, spanning
  the avenue carriageway, and is rendered with its dedicated material

#### Scenario: Bike lane is continuous through the intersection

- **WHEN** the bike lane is sampled along the avenue on each side of the median,
  from one end of the avenue to the other, including across the street roadway at
  the intersection
- **THEN** every sample resolves to bike lane paint (the red surface or one of the
  bike lane's own markings), with no break at the median end, at the street curb
  line, over the street asphalt or under the box junction

#### Scenario: No painted markings exist

- **WHEN** the rendered scene's meshes are enumerated
- **THEN** no mesh carries forbidden road-marking paint, and every white or yellow
  paint vertex lies inside the bike lane band, inside a crosswalk area, inside the
  box junction area or inside a road arm's marking area

#### Scenario: No marking constants remain referenced

- **WHEN** the scenario is built
- **THEN** no arrow, parking-bay tick, curb paint or marking outside a road arm's
  class is emitted, and only the bike lane markings, the crosswalks, the box
  junction and the road class markings are drawn

### Requirement: Street class paint behaves like road paint

The street and avenue class markings SHALL sit flush with the other road paint,
just above the asphalt, with no gap showing ground, SHALL NOT overlap one another
or any other paint, SHALL NOT flicker against the asphalt at normal viewing
distances, and SHALL get wet in rain together with the asphalt.

#### Scenario: Paint sits just above the asphalt

- **WHEN** the street and avenue class paint is measured
- **THEN** it lies at the same height as the crosswalk paint and only asphalt is
  under it

#### Scenario: No stacked paint

- **WHEN** the topmost surfaces are sampled where a stop line meets a center line
  or a lane line and where it passes the end of a parking lane
- **THEN** each sample resolves to at most one paint surface

#### Scenario: Paint gets wet in rain

- **WHEN** the weather turns to rain
- **THEN** the street and avenue class paint darkens and becomes glossy together
  with the asphalt, and returns to dry with it when the rain stops

## ADDED Requirements

### Requirement: Avenue travel lanes are separated by a white line

Each avenue carriageway SHALL carry a white line between its two travel lanes,
which run in the same direction. On the approach side the line SHALL be solid on
the stretch next to the stop line and dashed with a regular pattern beyond it.
On the departure side the line SHALL be dashed from just past the crosswalk. The
line SHALL end before the boundary wall.

#### Scenario: Solid next to the stop line

- **WHEN** the lane line of the approach carriageway is sampled from the stop
  line outward along the solid stretch
- **THEN** every sample resolves to white paint, with no break

#### Scenario: Dashed elsewhere

- **WHEN** the lane line is sampled beyond the solid stretch on the approach
  side, and from just past the crosswalk on the departure side
- **THEN** the samples alternate between white paint and asphalt in a regular
  dash-and-gap pattern with dashes of equal length

#### Scenario: Departure side has no solid stretch

- **WHEN** the lane line of the departure carriageway is sampled right after the
  crosswalk
- **THEN** it starts with a gap and then a dash, with no solid stretch and no
  stop line

### Requirement: Stop line on each avenue approach

Each avenue arm SHALL carry a solid white stop line across its approach
carriageway, before the crosswalk, at the same distance from it as on the
street. The stop line SHALL run from the bike lane clearance to the edge of the
asphalt, across both travel lanes and the end of the parking lane, and SHALL NOT
cross the departure carriageway.

#### Scenario: Stop line only on the approach carriageway

- **WHEN** the avenue is sampled across both carriageways just past the crosswalk
  on each arm
- **THEN** white stop line paint is found on the approach carriageway and none on
  the departure carriageway

#### Scenario: Stop line stays clear of the bike lane and the gutter

- **WHEN** the stop line paint is compared with the bike lane and the gutter
- **THEN** it ends before the bike lane edge and before the gutter edge, and
  meets the lane line edge to edge without covering it

### Requirement: Parking bays along the avenue curb

Each avenue carriageway SHALL mark a parking bay along its outer curb: a white
outline around the parking lane. Each bay SHALL start at least 5 m from the
street's building alignment and, on the approach side, past the stop line; it
SHALL end before the boundary wall.

#### Scenario: Every carriageway has a bay on each arm

- **WHEN** each avenue arm is inspected
- **THEN** each carriageway shows one outlined parking bay covering its parking
  lane

#### Scenario: Bay stays clear of the intersection

- **WHEN** the start of each bay is measured
- **THEN** it lies at least 5 m from the street's building alignment, and past
  the stop line on the approach side

#### Scenario: Bay outline stays on the asphalt

- **WHEN** the bay outline is compared with the gutter, the drain inlets and the
  travel lanes
- **THEN** it ends before the gutter edge, covers no drain inlet, and its inner
  edge follows the border between the parking lane and the travel lane
