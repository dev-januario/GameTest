# Spec Delta

## ADDED Requirements

### Requirement: Horizontal pavement faces upward in every quadrant

Every horizontal paved surface (sidewalk slab, corner slab, asphalt fillet,
median top, median grass and median walkway) SHALL be visible from above. Its
rendered front face MUST point upward regardless of the quadrant it is built in
or the winding of the outline it was built from.

#### Scenario: Corner pieces are visible at all four corners

- **WHEN** the corner sidewalk slab and the corner asphalt fillet are inspected at
  each of the four intersection corners
- **THEN** every triangle of both surfaces has its front face pointing up, and
  none is culled when the camera looks down on it

#### Scenario: Median end top is visible on both sides of the crossing

- **WHEN** the top surface of the median end is inspected on the east and on the
  west side of the intersection
- **THEN** every triangle has its front face pointing up on both sides

#### Scenario: Any horizontal pavement mesh is upward-facing

- **WHEN** the triangles of every pavement mesh whose surface normal is close to
  vertical are enumerated
- **THEN** no triangle of a walkable or drivable top surface faces downward

### Requirement: No ground visible from above on paved areas

Where a paved surface is expected, the first surface a downward view hits SHALL
be pavement, considering only surfaces whose front face points up. A surface
that exists but faces downward MUST NOT count as covering the ground.

#### Scenario: Corner square shows no grass from above

- **WHEN** the corner square of each of the four intersection corners is sampled
  on a dense grid, keeping only upward-facing surfaces
- **THEN** every sample resolves to concrete or asphalt, and none resolves to
  ground, terrain or any grass material

#### Scenario: No grass triangle on the roadway outside the corner curb

- **WHEN** the roadway between the corner curb return and the straight asphalt
  edges is sampled at each corner, keeping only upward-facing surfaces
- **THEN** every sample resolves to asphalt or to the concrete gutter pan

### Requirement: Avenue median ends on the street curb line

On each side of the intersection, the avenue median SHALL end on the same line as
the street curb, so that the median end, the bike lanes and the outer avenue
sidewalks all meet the street at one straight edge. The median MUST NOT stop short
of that line nor protrude past it into the street roadway.

#### Scenario: Median end tip lies on the curb line

- **WHEN** the outermost point of the median curb face toward the street is
  measured on each side of the intersection
- **THEN** it lies on the street curb line within tolerance, matching the line
  where the outer avenue sidewalks meet the street

#### Scenario: Median keeps its nominal width

- **WHEN** the median is measured across the avenue after the change
- **THEN** its total width, the walkway width and the grass strip widths match the
  configured values

### Requirement: Median end uses the street corner return

The corners of the median end SHALL be rounded with the same radius and the same
curb cross-section as the street intersection corners. The end SHALL be straight
between its two rounded corners, and its curb MUST be continuous from the median
sides, around both rounded corners, across the end.

#### Scenario: Median end corners match the street corners

- **WHEN** the two rounded corners of a median end are sampled
- **THEN** their radius equals the street corner radius, and their cross-section
  presents the same curb face, chamfer and top as the street corner curb

#### Scenario: Median curb has no break or wedge

- **WHEN** the median curb is examined at the joints between the side runs, the
  rounded corners and the straight end
- **THEN** consecutive cross-sections coincide and no gap exposes the ground

### Requirement: Median surfaces stay inside the median curb

The median grass and the median walkway SHALL lie entirely inside the median curb
top. No median surface may overhang the curb, rest on the roadway, or sit at a
different height from the curb top where the two meet.

#### Scenario: Walkway ends flush at the median end

- **WHEN** the median walkway is inspected at the median end
- **THEN** it ends at the inner edge of the end curb top, at the same height as the
  curb top, and no part of it extends past the curb face

#### Scenario: Grass stays behind the curb

- **WHEN** the median grass is sampled along the median end and around its rounded
  corners
- **THEN** every grass sample lies inside the curb top outline, and no grass is
  visible beyond the curb face toward the street or the bike lane

#### Scenario: No coplanar overlap inside the median

- **WHEN** the surfaces covering points on the median walkway, grass and curb top
  are enumerated
- **THEN** exactly one paved or grass surface owns each point at the top height

### Requirement: No exposed ground between the street and the median

The area between the street asphalt edge and the median end, across the full
width of the median and both bike lanes, SHALL be covered by asphalt, bike lane or
median surfaces. No point in that area may expose the ground plane.

#### Scenario: Strip in front of the median is paved

- **WHEN** the area between the street asphalt edge and the median end curb is
  sampled on a dense grid on both sides of the intersection, keeping only
  upward-facing surfaces
- **THEN** every sample resolves to asphalt, bike lane, curb or median surface, and
  none resolves to ground or terrain grass

### Requirement: Collision follows the median end

The walkable collision of the median SHALL match its rendered outline: the median
top is walkable up to the end curb, and the strip in front of the median is
walkable at road level, with no invisible wall and no hole.

#### Scenario: Median end is walkable

- **WHEN** downward probes are cast over the median end, its rounded corners and
  the walkway end
- **THEN** each probe lands at curb-top height and none falls through to the ground

#### Scenario: Strip in front of the median is drivable

- **WHEN** downward probes are cast over the strip between the street asphalt edge
  and the median end curb
- **THEN** each probe lands at road level, and none is blocked above road level
  outside the curb outline
