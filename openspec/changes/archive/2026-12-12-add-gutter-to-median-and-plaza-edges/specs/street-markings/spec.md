# Spec Delta

## MODIFIED Requirements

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
