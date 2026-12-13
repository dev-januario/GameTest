# street-markings Specification

## Purpose

Defines which painted road-surface markings the scenario generates: the red bike
lane is the only painted lane surface; white and yellow paint appears only as the
bike lane's own edge lines and dashed center line, the zebra crosswalks on each arm
of the intersection, the yellow box junction in its interior, and the markings of
each street arm's class (for the avenue-connected class: a yellow center line, a
stop line on the approach lane and outlined parking bays). The avenue carries no
other markings (center lines, lane dividers, parking lines, stop lines).

## Requirements

### Requirement: Bike lane is the only painted road surface

The scenario SHALL generate the red bike lane strip on the avenue as its only
painted lane surface. White or yellow paint MAY appear only as the bike lane's own
markings, the intersection crosswalks, the box junction and the markings of each
street arm's class. Every other road marking MUST NOT be generated.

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
  box junction area or inside a street arm's marking area

#### Scenario: No marking constants remain referenced

- **WHEN** the scenario is built
- **THEN** no avenue center line, avenue lane divider, avenue parking line or
  avenue stop line geometry is emitted, and only the bike lane markings, the
  crosswalks, the box junction and the street class markings are drawn

### Requirement: Corner gutter band is drawn over the full arc

At each rounded intersection corner, the concrete gutter pan SHALL be visible along
the entire curb return — from the straight street approach, around the arc, to the
straight avenue approach — with no portion hidden beneath asphalt at road level.

#### Scenario: Gutter visible on the full corner arc

- **WHEN** the topmost surface is sampled along the corner arc, on the gutter band
  between the curb face and the asphalt edge
- **THEN** every sample resolves to concrete (curb/gutter), and none resolves to
  asphalt covering the gutter

#### Scenario: Corner still fully paved after the fix

- **WHEN** the corner square is sampled at all four intersections
- **THEN** no sample exposes ground or grass, and the corner remains fully paved

### Requirement: Preserved surfaces

Removing the markings and adjusting the intersection asphalt SHALL NOT change road
widths, lane counts, sidewalk widths, curb/gutter profile, drains, or lot layout.
The bike lane SHALL keep its outer bound and its height, and SHALL run
continuously through the intersection. Its inner bound SHALL be the outer edge of
the median gutter pan: the nominal bike lane width includes the gutter pan, as a
street lane includes its gutter, and the red paint starts where the gutter ends.

#### Scenario: Bike lane geometry unchanged

- **WHEN** the bike lane strip is measured after the change
- **THEN** its outer bound across the avenue and its height above the road match
  the pre-change values

#### Scenario: Bike lane paint starts at the median gutter edge

- **WHEN** the inner edge of the bike lane paint is measured along the avenue,
  including across the intersection
- **THEN** it lies at the median curb line plus the gutter pan width, so the paint
  meets the median gutter pan edge to edge and does not cover it

#### Scenario: Sidewalk width invariant holds

- **WHEN** the walkable concrete width is computed as curb top plus slab on each
  street side
- **THEN** it equals the configured nominal sidewalk width within tolerance

### Requirement: Bike lane carries edge lines and a dashed center line

Each bike lane strip SHALL carry the usual bike lane markings: a solid white edge
line along each of its two edges and a dashed yellow center line on its axis,
separating the two directions of travel. The markings SHALL run the full length of
the bike lane, including across the street at the intersection, and SHALL keep the
bike lane's width, height and collision unchanged.

#### Scenario: White edge lines are solid along both edges

- **WHEN** each bike lane strip is sampled along its length, from one end of the
  avenue to the other, just inside each edge of the red paint
- **THEN** every sample on each edge line resolves to white paint, with no break,
  and a thin margin of red paint remains between each white line and the edge of
  the strip

#### Scenario: Yellow center line is dashed on the strip axis

- **WHEN** each bike lane strip is sampled along its axis
- **THEN** the samples alternate between yellow paint and red paint in a regular
  dash-and-gap pattern, with dashes of equal length, and the pattern is symmetric
  about the center of the intersection

#### Scenario: Markings run through the intersection

- **WHEN** the bike lane is sampled over the street roadway at the intersection
- **THEN** the white edge lines and the yellow dashed center line continue across
  it with the same pattern as along the median

#### Scenario: Markings are flush with the red paint

- **WHEN** the topmost surfaces are sampled across the bike lane band
- **THEN** each sample resolves to exactly one paint surface (red, white or
  yellow), all at the same height as the red paint, with no coplanar or stacked
  pair and no asphalt or ground showing between them

#### Scenario: Markings get wet with the bike lane

- **WHEN** the weather turns to rain
- **THEN** the white and yellow paint darken and become glossy together with the
  red paint, and return to dry with it when the rain stops

#### Scenario: Bike lane geometry is preserved

- **WHEN** the bike lane is measured after the markings are added
- **THEN** its inner and outer bounds, its height above the road, its closed edges
  and its collision match the values before the change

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

### Requirement: Avenue-connected street carries a yellow center line

Each avenue-connected street arm SHALL carry a yellow center line on the street
axis, separating the two directions of travel. The line SHALL be solid on the
stretch next to the avenue, starting at the stop line, and dashed with a regular
pattern on the rest of the arm. The line SHALL end before the far end of the
street.

#### Scenario: Solid next to the avenue

- **WHEN** the street axis is sampled from the stop line outward along the solid
  stretch
- **THEN** every sample resolves to yellow paint, with no break

#### Scenario: Dashed after the solid stretch

- **WHEN** the street axis is sampled beyond the solid stretch
- **THEN** the samples alternate between yellow paint and asphalt in a regular
  dash-and-gap pattern with dashes of equal length

#### Scenario: Center line stays off the crosswalk and the plaza

- **WHEN** the center line paint is compared with the crosswalk and the street's
  far end
- **THEN** no center line paint lies on the crosswalk, between the crosswalk and
  the stop line, or on the gutter at the far end of the street

### Requirement: Stop line on the lane approaching the avenue

Each avenue-connected street arm SHALL carry a solid white stop line across its
approach lane, before the crosswalk, at a fixed distance from it. The stop line
SHALL run from the center line to the edge of the asphalt, across the approach
lane and the end of the parking lane on that side, and SHALL NOT cross the lane
leaving the avenue.

#### Scenario: Stop line only on the approach side

- **WHEN** the roadway is sampled across the street just before the crosswalk
- **THEN** white stop line paint is found on the approach lane side and none on
  the lane leaving the avenue

#### Scenario: Stop line keeps its distance from the crosswalk

- **WHEN** the gap between the stop line and the crosswalk is measured
- **THEN** it is the same on both arms and shows only asphalt

#### Scenario: Stop line stays on the asphalt

- **WHEN** the stop line paint is compared with the gutter and the center line
- **THEN** it ends before the gutter edge and meets the center line edge to edge
  without covering it

### Requirement: Parking bays outlined on both sides

Each avenue-connected street arm SHALL mark a parking bay on each side of the
street: a white outline around the parking lane, along the curb. Each bay SHALL
start past the stop line, at least 5 m from the avenue's building alignment, and
SHALL end before the far end of the street. The bays on the two sides SHALL span
the same stretch of the arm.

#### Scenario: Both sides have a bay

- **WHEN** each avenue-connected arm is inspected
- **THEN** each side of the street shows one outlined parking bay covering its
  parking lane

#### Scenario: Bay stays clear of the intersection

- **WHEN** the start of each bay is measured
- **THEN** it lies past the stop line and at least 5 m from the avenue's building
  alignment

#### Scenario: Bay outline stays on the asphalt

- **WHEN** the bay outline is compared with the gutter, the drain inlets and the
  travel lanes
- **THEN** it ends before the gutter edge, covers no drain inlet, and its inner
  edge follows the border between the parking lane and the travel lane

### Requirement: Street class paint behaves like road paint

The street class markings SHALL sit flush with the other road paint, just above
the asphalt, with no gap showing ground, SHALL NOT overlap one another or any
other paint, SHALL NOT flicker against the asphalt at normal viewing distances,
and SHALL get wet in rain together with the asphalt.

#### Scenario: Paint sits just above the asphalt

- **WHEN** the street class paint is measured
- **THEN** it lies at the same height as the crosswalk paint and only asphalt is
  under it

#### Scenario: No stacked paint

- **WHEN** the topmost surfaces are sampled where the stop line meets the center
  line and where it passes the end of the parking lane
- **THEN** each sample resolves to at most one paint surface

#### Scenario: Paint gets wet in rain

- **WHEN** the weather turns to rain
- **THEN** the street class paint darkens and becomes glossy together with the
  asphalt, and returns to dry with it when the rain stops
