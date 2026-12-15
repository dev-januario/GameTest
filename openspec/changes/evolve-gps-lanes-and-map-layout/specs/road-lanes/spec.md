# Spec Delta

## Purpose

Describes the lanes of every road (how many, how wide, where, which way, what
kind) and the surface a route may legally cover, so navigation can place a route
inside one real lane instead of on the road's centre line.

## ADDED Requirements

### Requirement: Every road has an explicit lane layout

Each road SHALL expose its lanes as an ordered list across its width, each with a
lateral position from the road axis, a width, a kind (travel, parking, bike or
median) and, for travel lanes, a direction (with or against the road's a→b
direction). Layouts SHALL come from the real scenario dimensions, not from a
generic guess, and SHALL NOT assume two lanes: the number of lanes is whatever the
road really has.

#### Scenario: Avenue layout
- **WHEN** the lanes of the avenue are read
- **THEN** there are three travel lanes of 3 m in each direction, on each side of
  a 6 m median, with a 1.6 m bike lane between the median and each carriageway

#### Scenario: Residential street layout
- **WHEN** the lanes of the residential street are read
- **THEN** there are, across the roadway, a parking lane, a travel lane in each
  direction and a parking lane, and the travel lanes are 3 m wide

#### Scenario: One-way road
- **WHEN** a one-way road is read
- **THEN** all its travel lanes have the same direction, the one-way direction

### Requirement: Traffic keeps to the right

For a two-way road, the travel lanes on the right of an observer facing the
direction of travel SHALL carry traffic in that direction. Lane directions SHALL
follow this rule on every two-way road.

#### Scenario: Right-hand lanes
- **WHEN** the travel lanes of the avenue are listed for travel toward the east
- **THEN** they are the lanes on the south side of the median and the lanes for
  westbound travel are on the north side

### Requirement: Roads without explicit lanes get a derived layout

A road with no explicit lane layout (for example from the legacy city generator)
SHALL get one derived from its width, declared lane count, median and one-way flag,
so every road always has at least one travel lane per allowed direction.

#### Scenario: Derived layout
- **WHEN** a road with width 12, 4 lanes, no median and two ways has no explicit
  layout
- **THEN** a layout with two travel lanes per direction fitting inside 12 m is
  derived, with no lane outside the road width

### Requirement: The drivable surface is queryable

The system SHALL answer whether a point is on the drivable surface: the union of
the travel lanes of every road, plus the junction areas where roads cross
(including the opening in a median where a street crosses an avenue). Sidewalks,
bike lanes, parking lanes, medians, lawns, parks, lots and buildings SHALL NOT be
drivable.

#### Scenario: Inside a travel lane
- **WHEN** a point lies at the centre of an avenue travel lane
- **THEN** it is drivable

#### Scenario: Median and sidewalk
- **WHEN** a point lies on the avenue median, on a bike lane or on a sidewalk
- **THEN** it is not drivable

#### Scenario: Junction opening
- **WHEN** a point lies on the avenue median inside the opening where the street
  crosses it
- **THEN** it is drivable
