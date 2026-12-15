# Spec Delta

## Purpose

Describes the purple route line: where it lies on the road (inside one real lane),
how it changes lanes and turns, how it connects to the player and the destination,
and that it stays aligned to the roads at any zoom.

## ADDED Requirements

### Requirement: The route lies inside a travel lane

Every point of the route proper SHALL lie on the drivable surface, at the centre
of a travel lane, at least 0.5 m from the lane edge. It SHALL NOT cross sidewalks,
bike lanes, parking lanes, medians, lawns, parks, lots, buildings or fences.

#### Scenario: Straight avenue
- **WHEN** a route runs along the avenue
- **THEN** every sampled point is at the centre of one avenue travel lane, not on
  the road axis, the median or the bike lane

#### Scenario: Residential street
- **WHEN** a route runs along the residential street in the conventional
  direction
- **THEN** it is at the centre of the travel lane on the right of the direction
  of travel, not on the yellow centre line and not in a parking lane

### Requirement: The lane follows the direction and the next manoeuvre

On a road, the route SHALL use a lane of the direction of travel. Before a turn
it SHALL be in the lane suited to the turn (outermost for a right turn, innermost
for a left turn); otherwise it SHALL stay in the outermost travel lane. For
wrong-way travel it SHALL use a lane of the opposite carriageway, the innermost
one.

#### Scenario: Left turn from a multi-lane avenue
- **WHEN** the route turns left from the avenue into the street
- **THEN** before the junction the route is in the innermost travel lane of its
  direction

#### Scenario: Right turn
- **WHEN** the route turns right from the avenue
- **THEN** before the junction the route is in the outermost travel lane

#### Scenario: Wrong-way segment
- **WHEN** a route segment is marked wrong-way
- **THEN** its line lies in the innermost travel lane of the opposite direction

### Requirement: Lane changes and turns are smooth and stay on the road

Changes of lane SHALL be made with a gradual transition (at least 10 m of road
for each lane crossed, or the whole segment if shorter) ending before the
junction. Turns at junctions SHALL be rounded curves joining the lane of the
incoming road to the lane of the outgoing road. No point of a transition or of a
curve SHALL leave the drivable surface.

#### Scenario: Lane change
- **WHEN** the route moves from the outermost to the innermost lane on the avenue
- **THEN** the line moves gradually across the lanes, never beyond the carriageway,
  and reaches the inner lane before the junction

#### Scenario: Turn
- **WHEN** the route turns from the avenue into the street
- **THEN** the line is a rounded curve from the avenue lane to the street lane
  that stays on the asphalt and does not cut the median or a sidewalk corner

#### Scenario: Never off the surface
- **WHEN** every point of any route in the scenario is sampled every metre
- **THEN** all of them are on the drivable surface

### Requirement: Connectors join the route to the player and the destination

The player and a place's door are usually off the roadway. The route SHALL join
them to the route proper with short access connectors, drawn in a lighter, dashed
style so they are visibly not part of the lane route. A destination marked on empty
land SHALL have no connector: its pin SHALL sit at the end of the route proper.

#### Scenario: Player on the sidewalk
- **WHEN** the player is on a sidewalk and a route is active
- **THEN** a short dashed connector goes from the player to the lane entry point,
  and the solid purple line starts there

#### Scenario: Place destination
- **WHEN** the destination is a shop door beside the street
- **THEN** a dashed connector goes from the end of the lane route to the door

#### Scenario: Free destination
- **WHEN** the destination was marked on empty land
- **THEN** the pin is on the lane at the end of the solid line and there is no
  connector

### Requirement: The line stays aligned to the roads at any zoom and pan

The route SHALL be defined in world coordinates and only projected to the screen,
so it stays on the same road position at every zoom and after any pan, on the
full map and on the minimap.

#### Scenario: Zoom
- **WHEN** the full map is zoomed from 1× to 8× around any point
- **THEN** each route point projects to the same world position it had before, and
  stays inside its road drawn at the new zoom

#### Scenario: Pan
- **WHEN** the map is dragged
- **THEN** the line moves with the roads with no drift

### Requirement: The route is recomputed in the line when the plan changes

When the route changes (new destination, reroute, alternative path) the drawn
line, the lane selection and the destination marker SHALL all be replaced together.

#### Scenario: Reroute
- **WHEN** the player takes another road and the route is recalculated
- **THEN** the old line disappears, the new line starts from the player's new
  position and the destination marker is unchanged
