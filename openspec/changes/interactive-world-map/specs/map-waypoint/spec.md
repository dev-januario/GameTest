# Spec Delta

## Purpose

Lets the player mark a destination at any point of the full map, not only on a
point of interest, and follow a route to it, like the waypoint of GTA maps.

## ADDED Requirements

### Requirement: A destination can be marked at any point of the map

The full map SHALL let the player mark a destination by clicking any free point
of the map land. The marked point SHALL become the active destination and the
route SHALL be computed to the nearest road point, replacing any previous
destination.

#### Scenario: Click on empty land
- **WHEN** the player clicks a point of land that has no point of interest
- **THEN** a destination pin appears at that point and a route from the player to
  the nearest road point is drawn on the full map and on the minimap

#### Scenario: New click replaces the destination
- **WHEN** a destination is active and the player clicks another point
- **THEN** the previous pin and route disappear and only the new ones remain

#### Scenario: Click on water
- **WHEN** the player clicks on the sea or a river
- **THEN** no destination is created and the current destination is unchanged

### Requirement: A free destination is named after where it is

A destination marked on an empty point SHALL be named "Destino marcado" with the
nearest named road as its subtitle (for example "perto da Av. Principal"). A
destination marked on a point of interest SHALL keep that place's name.

#### Scenario: Name of a free destination
- **WHEN** the player marks a point 12 m from "Av. Principal"
- **THEN** the destination chip and the HUD GPS text show "Destino marcado" and
  "perto da Av. Principal"

### Requirement: The destination chip shows distance and walking time

While a destination is active the full map SHALL show a chip with the remaining
route distance and the estimated time on foot, both updating as the player moves.

#### Scenario: Chip content
- **WHEN** the route is 310 m long
- **THEN** the chip reads "310 m" and about "4 min a pé"

#### Scenario: Chip hidden without destination
- **WHEN** no destination is active
- **THEN** the chip is not shown

### Requirement: The destination can be removed with the right mouse button

The player SHALL be able to remove the active destination and route by pressing
the right mouse button on the map. Pressing it with no destination SHALL do
nothing.

#### Scenario: Clear with right click
- **WHEN** a destination is active and the player right-clicks the map
- **THEN** the pin, the route and the chip disappear on both maps and the HUD GPS
  text returns to its idle message

### Requirement: The pin and route end together on the road

For a destination marked on empty land, the pin SHALL be drawn where the route
ends, on the lane of the nearest road, not where the player clicked. The last
stretch of the route SHALL run along the road lane, with no diagonal crossing a
median or a block.

#### Scenario: Pin at the end of the route
- **WHEN** the player clicks an empty block next to an avenue
- **THEN** the pin appears on the avenue lane at the end of the purple route

#### Scenario: No diagonal at the end
- **WHEN** the route to a free destination on a divided avenue is drawn
- **THEN** its last stretch is parallel to the avenue and does not cut across the
  median
