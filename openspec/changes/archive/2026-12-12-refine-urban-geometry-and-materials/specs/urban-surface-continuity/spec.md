# Spec Delta

## Purpose

Defines the continuity and finish contract for every paved urban surface in the
scenario — curb, gutter pan, sidewalk slab, plaza, median and the intersection
corner return — so that adjacent surfaces meet as one continuous piece of
concrete rather than as separately placed parts.

## ADDED Requirements

### Requirement: Shared cross-section at every joint of a swept surface

Where a curb or gutter profile is swept along a path made of consecutive
segments, adjacent segments SHALL share the same cross-section at their common
station. The gap between the last vertex of one segment's cross-section and the
first vertex of the next SHALL be zero for every point of the profile.

#### Scenario: No wedge gap between consecutive arc segments

- **WHEN** two consecutive segments of a swept path are examined at their shared
  station, comparing the outer profile vertex of one segment with the inner
  profile vertex of the next
- **THEN** the two vertices coincide within floating-point tolerance at every
  profile station, from the outer gutter edge through the curb top inner edge

#### Scenario: No ground visible through the sweep

- **WHEN** the surface beneath a swept curb or gutter run is inspected along its
  entire length, including every internal station
- **THEN** no ground, terrain, or grass material is visible through any joint

### Requirement: Single surface ownership at overlapping pavement

Any point covered by paved geometry SHALL be owned by exactly one topmost
surface at a given height. Two surfaces of the same or different pavement
materials MUST NOT occupy the same height at the same point.

#### Scenario: Crossing interior has one asphalt surface

- **WHEN** the surfaces covering a point inside the intersection crossing are
  enumerated from above
- **THEN** exactly one asphalt surface is reported at road level, not several
  stacked copies

#### Scenario: No coplanar pair at a sidewalk-to-plaza seam

- **WHEN** the surfaces covering a point on the boundary between a sidewalk slab
  and a plaza are enumerated
- **THEN** the topmost paved surface at that point is a single surface, and no
  second paved surface shares its exact height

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

### Requirement: Approach surfaces sit flush with the pavement they join

A ramp or path that connects a lot to a sidewalk SHALL meet the sidewalk at the
sidewalk's top height, with no lip above it and no duplicated coplanar slab.

#### Scenario: Driveway ramp meets the sidewalk flush

- **WHEN** the driveway ramp surface is compared with the adjacent sidewalk top
  at their shared boundary
- **THEN** their heights differ by no more than a negligible tolerance, and the
  ramp does not sit above the sidewalk top

#### Scenario: No duplicated ramp surface

- **WHEN** the surfaces covering a point on a driveway ramp are enumerated
- **THEN** exactly one ramp surface is reported at that point

### Requirement: Fine, non-granular finish on stone-like materials

Asphalt, sidewalk and concrete materials SHALL present a compact, finely
textured surface. High-frequency luminance variation per texel and the derived
surface-normal relief MUST stay low enough that the material does not read as
sand or loose aggregate at the texel sizes actually used in the world.

#### Scenario: Asphalt does not read as loose aggregate

- **WHEN** an asphalt surface is inspected from a grazing camera angle at
  sidewalk distance
- **THEN** the visible variation is low-frequency wear rather than dominant
  per-texel speckle, and no bright or dark speckle pattern is individually
  resolvable

#### Scenario: Sidewalk joints read as joints, not cracks

- **WHEN** a sidewalk slab boundary is inspected at close range
- **THEN** the joint appears as a narrow, shallow groove of consistent width,
  and it does not appear as a dark crack or a hole in the surface

#### Scenario: Concrete curb face is compact

- **WHEN** a curb face is inspected at close range
- **THEN** its surface reads as solid compacted concrete with subtle tonal
  variation, and no granular texture pattern dominates

### Requirement: Preserved functional systems

This refinement SHALL NOT change player movement, camera behaviour, HUD, GPS,
minimap, lighting, weather or day-night cycles, vegetation placement, building
geometry, or the player collision surface heights.

#### Scenario: Player systems unchanged

- **WHEN** the player movement, camera and HUD checks are run after the
  refinement
- **THEN** they pass exactly as before the change

#### Scenario: Collision heights unchanged

- **WHEN** the walkable surface heights are probed on the road, sidewalk, curb
  top and corner
- **THEN** they match the previously established road, sidewalk and curb heights
  within tolerance
