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
