## MODIFIED Requirements

### Requirement: Bike lane is the only painted road surface

The scenario SHALL generate the red bike lane strip on the avenue and MUST NOT
generate any other painted lane surface. White or yellow paint MAY appear only as
the bike lane's own markings, inside the bike lane band. No other white or yellow
road-marking geometry (avenue center double line, parking-edge line, dashed lane
dividers, parking-bay ticks, stop lines, or pedestrian crosswalk zebras) may be
present in the rendered scene.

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
  line or over the street asphalt

#### Scenario: No painted markings exist

- **WHEN** the rendered scene's meshes are enumerated
- **THEN** no mesh carries road-marking paint, and every white or yellow paint
  vertex lies inside the bike lane band on one side of the median

#### Scenario: No marking constants remain referenced

- **WHEN** the scenario is built
- **THEN** no crosswalk or marking placement geometry is emitted, and the build does
  not depend on crosswalk position constants to draw anything

## ADDED Requirements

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
