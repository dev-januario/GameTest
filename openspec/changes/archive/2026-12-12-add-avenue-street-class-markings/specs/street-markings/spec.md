## MODIFIED Requirements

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

## ADDED Requirements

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
