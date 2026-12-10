# Spec Delta

## MODIFIED Requirements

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
