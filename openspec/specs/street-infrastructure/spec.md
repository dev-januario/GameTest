# street-infrastructure Specification

## Purpose

Defines the geometric contract for the paved road edge — curb, gutter, drain
inlets, sidewalk slabs, and intersection corner returns — so that these surfaces
meet each other with no exposed ground, no step, no coplanar overlap, and no
invisible collision barrier.

## Requirements

### Requirement: Sidewalk coverage at intersection corners

At every intersection corner the walkable paved surface SHALL be continuous from
the street sidewalk to the avenue sidewalk. No point inside the corner square
bounded by the street sidewalk, the avenue sidewalk, and the two curb lines may
expose the ground plane or terrain grass as its topmost surface.

#### Scenario: Corner square is fully paved

- **WHEN** the topmost surface is sampled on a dense grid over the corner square
  at each of the four intersections
- **THEN** every sample resolves to concrete (curb or sidewalk) and none resolves
  to ground, terrain, or any grass material

#### Scenario: Corner gap is closed on all four corners

- **WHEN** the corner square is sampled at all four sign combinations of the
  street and avenue quadrants
- **THEN** the count of exposed-ground samples is zero at every corner, not only
  at the corner used during development

#### Scenario: Corner arc exposes no ground between its segments

- **WHEN** the surface under the corner arc is sampled along the arc between
  consecutive segment stations, not only at the stations themselves
- **THEN** every sample resolves to concrete and none resolves to ground,
  terrain, or grass

### Requirement: Rounded curb return at intersection corners

Each intersection corner SHALL be built as a rounded curb return whose arc is
tangent to both intersecting curb lines, replacing the square corner. The curb
top, the gutter pan, and the sidewalk edge SHALL follow the same arc.

#### Scenario: Corner is curved, not square

- **WHEN** the curb top is sampled along the corner
- **THEN** the boundary between paved surface and roadway follows a convex arc of
  the configured radius rather than a right angle, and no sample on the arc
  exposes ground or roadway material where concrete is expected

#### Scenario: Gutter follows the arc

- **WHEN** the gutter pan is sampled around the corner
- **THEN** the gutter band is continuous along the arc and joins both straight
  runs without a break or an overlap

#### Scenario: Arc segments share their cross-sections

- **WHEN** two consecutive segments of the corner arc are examined at the station
  they share, comparing the profile vertices of one segment with those of the
  next
- **THEN** the vertices coincide at every profile station from the outer gutter
  edge to the inner curb-top edge, so the arc has no wedge gap and no overlap

#### Scenario: Arc joins the straight curb without a gap

- **WHEN** the last cross-section of a straight curb run is compared with the
  first cross-section of the corner arc at the tangency point
- **THEN** both cross-sections coincide, leaving no step, wedge or uncovered
  strip where the straight run meets the arc

### Requirement: Drain inlet integrated into the curb and gutter

A drain inlet SHALL read as a recess in the curb and gutter, not as a plate laid
on the roadway. Its concrete surround MUST remain inside the gutter band and MUST
NOT extend over the asphalt lane. No inlet surface may be coplanar with the
asphalt at road level.

#### Scenario: Collar stays inside the gutter band

- **WHEN** the drain collar is measured from the curb face toward the lane
- **THEN** the collar's lane-side edge lies within the gutter width, so no part of
  the collar covers the asphalt lane

#### Scenario: No coplanar duplicate at the inlet

- **WHEN** surfaces covering a point on the drain collar are enumerated
- **THEN** there is exactly one concrete surface at that location, and no concrete
  surface shares road-level height with the asphalt

#### Scenario: Inlet joins the curb without a seam

- **WHEN** the drain opening is sampled across its curb-side edge
- **THEN** the concrete surround meets the curb face with no visible gap, lip, or
  step wider than the curb joint tolerance

### Requirement: Drain opening depth stays above the grass plane

The drain box interior SHALL be recessed below street level while keeping its
lowest surface above the visual grass plane, so the ground plane cannot be seen
inside the opening from any camera angle.

#### Scenario: Ground is not visible inside the inlet

- **WHEN** the drain opening is sampled from above and from a grazing angle
- **THEN** the visible surfaces inside the opening are the drain box and grate, and
  never the ground plane

### Requirement: Preserved road-edge dimensions

The fixes SHALL NOT change the nominal road and sidewalk widths, lane counts, lot
layout, or drain spacing policy. The invariant that the curb top plus the sidewalk
slab equals the nominal sidewalk width MUST continue to hold.

#### Scenario: Sidewalk width invariant holds

- **WHEN** the walkable concrete width is computed as curb top width plus slab
  width on each street side
- **THEN** it equals the configured nominal sidewalk width within tolerance, and
  the slab does not extend past the lot edge

#### Scenario: Drain spacing policy unchanged

- **WHEN** the drain positions are generated
- **THEN** the maximum spacing between inlets and the corner clearance remain
  within their configured limits, and no inlet is placed on the crossing or on a
  crosswalk

#### Scenario: Intersection centerline heights unchanged

- **WHEN** the surface heights are probed at the intersection crossing and at the
  straight road approaches after the refinement
- **THEN** the asphalt top, sidewalk top and curb top keep their previously
  established heights within tolerance

### Requirement: Collision follows the rounded corner and drain

Walkable surfaces SHALL be walkable and blocking surfaces SHALL block, matching
the rendered geometry. The rounded corner MUST NOT introduce an invisible wall or
an unpaved collision hole, and the gutter pan MUST remain passable.

#### Scenario: Rounded corner is walkable

- **WHEN** a downward probe is cast inside the rounded corner and along its arc
- **THEN** each probe lands on a paved surface at sidewalk height and none falls
  through to the ground plane

#### Scenario: Gutter stays passable

- **WHEN** a downward probe is cast along the gutter band, including across a drain
  inlet
- **THEN** no probe is blocked above street level by curb collision geometry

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

### Requirement: Runoff film stays inside its own gutter

The rain runoff film drawn over a gutter pan SHALL stay inside the gutter band of
the curb it belongs to. Where that curb ends in a mitred corner against another
curb, the film MUST end on the mitre line and MUST NOT extend over the other
curb's gutter.

#### Scenario: Street runoff ends on the plaza mitre

- **WHEN** the runoff film of a street curb is inspected at the corner where the
  street curb meets the plaza curb, during rain
- **THEN** every film vertex at that end lies on the mitre line of the corner, and
  no part of the film lies on the plaza side of that line

#### Scenario: Runoff film remains inside the gutter band elsewhere

- **WHEN** the runoff film of any curb run is measured across the gutter
- **THEN** it lies between the asphalt edge and the curb face, as before the change
