# Spec Delta

## MODIFIED Requirements

### Requirement: Uniform curb profile on every raised edge

Every raised paved edge in the scenario SHALL be built from the same transverse
curb profile — gutter pan, curb face, chamfer and top. No raised edge may be a
plain vertical wall without a gutter pan and a chamfered top edge.

#### Scenario: Median edge uses the full curb profile

- **WHEN** the median edge is inspected in cross-section
- **THEN** it presents a gutter pan on the roadway side, an inclined curb face, a
  chamfer at the top, and a flat top of the configured curb width

#### Scenario: Plaza edge uses the full curb profile

- **WHEN** the plaza edge facing the street is inspected in cross-section
- **THEN** it presents the same gutter pan, inclined face, chamfer and top as any
  street curb, with no bare vertical wall

#### Scenario: Median gutter is visible from above all around the median

- **WHEN** the topmost upward-facing surface is sampled on the gutter band of the
  median curb, along both sides, around both rounded corners and across the
  straight end, on both sides of the intersection
- **THEN** every sample resolves to the concrete gutter pan below road level, and
  none resolves to bike lane paint, asphalt or ground covering it

#### Scenario: Plaza gutter is visible from above along the street end

- **WHEN** the topmost upward-facing surface is sampled on the gutter band of the
  plaza edge, across the full street width, at both ends of the street
- **THEN** every sample resolves to the concrete gutter pan below road level, and
  none resolves to asphalt or ground covering it

#### Scenario: Plaza gutter meets the street gutter without a gap or overlap

- **WHEN** the inside corner where a street curb meets the plaza curb is
  inspected, comparing the last cross-section of each curb and sampling the
  corner area from above
- **THEN** both curbs share the same cross-section at the corner, every sample
  resolves to one concrete surface, no two paved surfaces share a height, and no
  ground is visible

#### Scenario: Gutter pans add no coplanar surface or exposed ground

- **WHEN** the area around the median end and along the plaza edge is sampled on
  a dense grid
- **THEN** no two paved surfaces share the same height at any point, and every
  upward-facing sample resolves to pavement, bike lane, curb or median surface
