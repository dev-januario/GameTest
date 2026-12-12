# Spec Delta

## MODIFIED Requirements

### Requirement: Bike lane is the only painted road surface

The scenario SHALL generate the red bike lane strip on the avenue and MUST NOT
generate any other painted lane surface. No white or yellow road-marking geometry
(center double line, parking-edge line, dashed lane dividers, parking-bay ticks,
stop lines, or pedestrian crosswalk zebras) may be present in the rendered scene.

#### Scenario: Bike lane is present

- **WHEN** the avenue is inspected
- **THEN** the red bike lane strip is present on both sides of the median, spanning
  the avenue carriageway, and is rendered with its dedicated material

#### Scenario: Bike lane is continuous through the intersection

- **WHEN** the red bike lane strip is sampled along the avenue on each side of the
  median, from one end of the avenue to the other, including across the street
  roadway at the intersection
- **THEN** every sample resolves to bike lane paint, with no break at the median
  end, at the street curb line or over the street asphalt

#### Scenario: No painted markings exist

- **WHEN** the rendered scene's meshes are enumerated
- **THEN** there is no mesh carrying white or yellow marking paint, and the count of
  marking meshes is zero

#### Scenario: No marking constants remain referenced

- **WHEN** the scenario is built
- **THEN** no crosswalk or marking placement geometry is emitted, and the build does
  not depend on crosswalk position constants to draw anything

### Requirement: Preserved surfaces

Removing the markings and adjusting the intersection asphalt SHALL NOT change road
widths, lane counts, sidewalk widths, curb/gutter profile, drains, or lot layout.
The bike lane SHALL keep its lateral bounds and height; only its length changes,
so that it runs continuously through the intersection.

#### Scenario: Bike lane geometry unchanged

- **WHEN** the bike lane strip is measured after the change
- **THEN** its inner/outer bounds across the avenue and its height above the road
  match the pre-change values

#### Scenario: Sidewalk width invariant holds

- **WHEN** the walkable concrete width is computed as curb top plus slab on each
  street side
- **THEN** it equals the configured nominal sidewalk width within tolerance
