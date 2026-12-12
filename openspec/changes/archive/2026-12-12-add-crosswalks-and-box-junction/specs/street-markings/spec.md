## MODIFIED Requirements

### Requirement: Bike lane is the only painted road surface

The scenario SHALL generate the red bike lane strip on the avenue as its only
painted lane surface. White or yellow paint MAY appear only as the bike lane's own
markings, the intersection crosswalks and the box junction. Every other road
marking MUST NOT be generated.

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
  paint vertex lies inside the bike lane band, inside a crosswalk area or inside
  the box junction area

#### Scenario: No marking constants remain referenced

- **WHEN** the scenario is built
- **THEN** no avenue center double line, parking-edge line, dashed lane divider,
  parking-bay tick or stop line geometry is emitted, and only the bike lane
  markings, the crosswalks and the box junction are drawn

## ADDED Requirements

### Requirement: Zebra crosswalks on every arm of the intersection

Each of the four arms of the intersection SHALL carry a white zebra crosswalk made
of evenly spaced stripes parallel to the vehicle travel direction. The street arms
SHALL have one crosswalk across the full street roadway. The avenue arms SHALL
have one crosswalk across each carriageway, on each side of the median. Each
crosswalk SHALL start past the end of the rounded corner curb, and its paint SHALL
stay on the asphalt.

#### Scenario: Every arm has a crosswalk

- **WHEN** the roadway is sampled on each of the four arms of the intersection,
  just past the rounded corner curbs
- **THEN** the street arms each show one crosswalk spanning the street roadway,
  and the avenue arms each show one crosswalk on each carriageway

#### Scenario: Stripes are regular and parallel to traffic

- **WHEN** a crosswalk is sampled across the roadway it spans
- **THEN** the samples alternate between white paint and asphalt with a constant
  stripe width and a constant gap, and each stripe runs parallel to the vehicle
  travel direction of that roadway

#### Scenario: Crosswalk paint stays on the asphalt

- **WHEN** the crosswalk paint is compared with the gutters, drain inlets, bike
  lane and median
- **THEN** no crosswalk stripe covers a gutter pan, a drain inlet, the bike lane or
  the median, and each stripe ends before the gutter edge

#### Scenario: Crosswalks keep the crossing walkable

- **WHEN** the player walks across the avenue or the street over a crosswalk
- **THEN** the walk is not blocked or lifted by the paint, as before the change

### Requirement: Box junction marks the intersection conflict area

The intersection interior SHALL carry a yellow box junction marking: a solid
border and a grid of diagonal lines at 45 degrees. Because the bike lane crosses
the intersection and stays continuous, the box junction SHALL be split into three
rectangles: one on each avenue carriageway and one in the central gap between the
two bike lane strips, each with its own border. The marking SHALL stay on the
asphalt, inside the street roadway width.

#### Scenario: Box junction covers the conflict area

- **WHEN** the intersection interior is sampled
- **THEN** a yellow box junction is present on each avenue carriageway and in the
  central gap, bounded by the street roadway width and by the avenue curb lines

#### Scenario: Grid is diagonal and regular

- **WHEN** the grid lines of each rectangle are measured
- **THEN** they run at 45 degrees in both directions with a constant spacing and
  line width, and the pattern is symmetric about the center of the intersection

#### Scenario: Bike lane crosses the box junction unbroken

- **WHEN** the bike lane is sampled across the intersection
- **THEN** no yellow box junction paint lies on the bike lane, and a margin of
  asphalt separates each box border from the bike lane edge

#### Scenario: Grid crossings form one surface

- **WHEN** the topmost surfaces are sampled at the crossings of grid lines and at
  the joints between grid lines and the border
- **THEN** each sample resolves to exactly one yellow paint surface, with no
  coplanar or stacked pair of paint pieces

### Requirement: Intersection paint behaves like road paint

The crosswalk and box junction paint SHALL sit just above the asphalt with no gap
showing ground, SHALL NOT flicker against the asphalt at normal viewing distances,
and SHALL get wet in rain together with the asphalt and the bike lane.

#### Scenario: Paint sits just above the asphalt

- **WHEN** the crosswalk and box junction paint is measured
- **THEN** it lies a few millimeters above the asphalt it covers, no higher than
  the bike lane paint, and only asphalt is under it

#### Scenario: Paint gets wet in rain

- **WHEN** the weather turns to rain
- **THEN** the crosswalk and box junction paint darken and become glossy together
  with the asphalt, and return to dry with it when the rain stops
