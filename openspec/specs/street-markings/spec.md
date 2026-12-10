# street-markings Specification

## Purpose

Defines which painted road-surface markings the scenario generates: the red bike
lane is the only painted lane surface, and no white or yellow paint (center lines,
lane dividers, parking-bay ticks, stop lines, crosswalk zebras) is produced.

## Requirements

### Requirement: Bike lane is the only painted road surface

The scenario SHALL generate the red bike lane strip on the avenue and MUST NOT
generate any other painted lane surface. No white or yellow road-marking geometry
(center double line, parking-edge line, dashed lane dividers, parking-bay ticks,
stop lines, or pedestrian crosswalk zebras) may be present in the rendered scene.

#### Scenario: Bike lane is present

- **WHEN** the avenue is inspected
- **THEN** the red bike lane strip is present on both sides of the median, spanning
  the avenue carriageway, and is rendered with its dedicated material

#### Scenario: No painted markings exist

- **WHEN** the rendered scene's meshes are enumerated
- **THEN** there is no mesh carrying white or yellow marking paint, and the count of
  marking meshes is zero

#### Scenario: No marking constants remain referenced

- **WHEN** the scenario is built
- **THEN** no crosswalk or marking placement geometry is emitted, and the build does
  not depend on crosswalk position constants to draw anything

### Requirement: Corner gutter band is drawn over the full arc

At each rounded intersection corner, the concrete gutter pan SHALL be visible along
the entire curb return — from the straight street approach, around the arc, to the
straight avenue approach — with no portion hidden beneath asphalt at road level.

#### Scenario: Gutter visible on the full corner arc

- **WHEN** the topmost surface is sampled along the corner arc, on the gutter band
  between the curb face and the asphalt edge
- **THEN** every sample resolves to concrete (curb/gutter), and none resolves to
  asphalt covering the gutter

#### Scenario: Corner still fully paved after the fix

- **WHEN** the corner square is sampled at all four intersections
- **THEN** no sample exposes ground or grass, and the corner remains fully paved

### Requirement: Preserved surfaces

Removing the markings and adjusting the intersection asphalt SHALL NOT change road
widths, lane counts, sidewalk widths, curb/gutter profile, drains, bike-lane
geometry, or lot layout.

#### Scenario: Bike lane geometry unchanged

- **WHEN** the bike lane strip is measured after the change
- **THEN** its inner/outer bounds and height match the pre-change values

#### Scenario: Sidewalk width invariant holds

- **WHEN** the walkable concrete width is computed as curb top plus slab on each
  street side
- **THEN** it equals the configured nominal sidewalk width within tolerance
