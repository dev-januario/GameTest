# Spec Delta

## ADDED Requirements

### Requirement: Stacked road surfaces close their edges

Where a road surface is laid slightly above the pavement it sits next to, such as
the bike lane paint over road level, every exposed edge of the upper surface SHALL
be closed down to the lower pavement, so no ground can be seen through the gap
between the two heights from any camera height the player can reach.

#### Scenario: Both bike lane edges are closed along the avenue

- **WHEN** the inner and outer edges of the bike lane paint are inspected along the
  full length of the avenue, on both sides of the median
- **THEN** each edge has a closing face from road level up to the paint height,
  facing away from the paint, with no gap along its length

#### Scenario: No grass line at a grazing view of the bike lane

- **WHEN** the outer edge of the bike lane is viewed from the avenue roadway with
  the camera between 0.3 m and 1.4 m above the road
- **THEN** no ground or grass is visible between the paint and the asphalt

### Requirement: Curved curbs shade smoothly along their length

A curb built along a curved path SHALL shade continuously along the path: the
surface normals of adjacent segments MUST agree at their shared station, so a
light reflection travels along the curve instead of lighting one flat segment at a
time. The transverse edges of the curb profile (gutter, face, chamfer and top)
SHALL stay sharp.

#### Scenario: Adjacent arc segments share their normals

- **WHEN** the normals of two consecutive segments of a curb arc are compared at
  their shared station, for each band of the curb profile
- **THEN** they differ by no more than a small tolerance

#### Scenario: Profile edges stay crisp

- **WHEN** the normals of two adjacent bands of the curb profile are compared at
  the same station
- **THEN** each band keeps its own direction, so the edge between face, chamfer
  and top does not appear rounded

#### Scenario: Wet curved curb shows no blocky highlight

- **WHEN** a rounded corner curb is viewed at night in the rain, under street
  lighting
- **THEN** the highlight on the curb face varies smoothly along the curve, with no
  single segment lit as a separate rectangle
