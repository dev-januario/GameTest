# Spec Delta

## Purpose

Defines how the GPS finds a route over the real road network: conventional
direction first, wrong-way travel only as a fallback, blocked segments, and the
distance and time it reports.

## ADDED Requirements

### Requirement: Routes follow the real road network

The route SHALL be computed over the connected network of road segments and
junctions, never as a straight line between player and destination, and SHALL
only use connections that exist between roads. If origin and destination are not
connected, no route SHALL be created.

#### Scenario: Route follows roads
- **WHEN** a destination is set across a block from the player
- **THEN** the route goes along roads and through junctions, with no stretch cutting
  across a block, lawn or building

#### Scenario: Not connected
- **WHEN** the destination is on a part of the network not connected to the player's
- **THEN** no route is created and the previous route is kept or cleared as
  before

### Requirement: Conventional direction is preferred

When a route exists that only travels in the conventional direction of every
road, the GPS SHALL choose the best such route, even if a wrong-way route would be
shorter.

#### Scenario: Conventional route exists
- **WHEN** a conventional route A → B → D and a shorter wrong-way route both exist
- **THEN** the GPS chooses A → B → D

### Requirement: Wrong-way travel is a fallback, not an error

When no conventional route exists, the GPS SHALL search again allowing travel
against the conventional direction, still over real road geometry. Wrong-way
segments SHALL be marked as such in the route result and SHALL NOT be reported as
errors.

#### Scenario: Wrong-way alternative
- **WHEN** the only route to the destination uses a one-way road against its
  direction
- **THEN** a route is returned that uses that road wrong-way, with that segment
  marked wrong-way

#### Scenario: Never impossible geometry
- **WHEN** a wrong-way route is computed
- **THEN** it still uses only existing roads and junctions, with no jump between
  unconnected segments

### Requirement: Alternatives when a segment is unavailable

The GPS SHALL be able to mark a road segment (one direction or both) as
unavailable and SHALL recompute so the route avoids it, preferring conventional
alternatives, then wrong-way ones. Freeing the segment SHALL allow routes through
it again.

#### Scenario: Blocked main path
- **WHEN** the main path A → B → D is blocked at B and A → C → D exists
- **THEN** the route becomes A → C → D, and its distance, time and drawn line are
  updated

#### Scenario: Blocked path needs wrong-way
- **WHEN** B is blocked and the only other path A → C → D uses a lane against the
  conventional direction
- **THEN** the route uses A → C → D with the wrong-way part marked

#### Scenario: Segment freed
- **WHEN** the blocked segment is freed
- **THEN** a later recomputation may use it again

### Requirement: Distance and time follow the drawn route

The reported remaining distance SHALL be the length of the route actually
drawn (lanes, lane changes, corners and connectors), measured from the player's
progress along it, never the straight-line distance. Time SHALL be that distance
at walking speed. When the route changes, distance, time, drawn line and
destination SHALL change together.

#### Scenario: Not straight line
- **WHEN** the destination is 100 m away in a straight line but the route goes
  around a block
- **THEN** the remaining distance is the longer drawn route

#### Scenario: Nearby destination
- **WHEN** the destination is 70 m away along the route
- **THEN** the panel shows 70 m and 1 min a pé

#### Scenario: Remaining distance decreases
- **WHEN** the player walks 30 m along the route
- **THEN** the remaining distance decreases by about 30 m without recomputing the
  route

### Requirement: Routes are recomputed only when something relevant changes

The route SHALL be recomputed only when the destination changes, the player
leaves the route by more than the reroute distance, a segment's availability
changes or the road network changes. It SHALL NOT be recomputed every frame, and
drawing it SHALL reuse a cached line while none of those changes happen.

#### Scenario: Standing still
- **WHEN** the player stands still for 300 frames with a destination set
- **THEN** the route is computed once and the line is not rebuilt

#### Scenario: Leaving the route
- **WHEN** the player moves more than 20 m away from the route
- **THEN** a new route is computed from the player's position and the drawn line
  and the figures are updated

### Requirement: Navigation logic is separate from presentation

Road geometry, lanes, the navigation graph, the routing engine, the route line
and the interface SHALL be separate parts, so the route can be computed and
tested without any map UI.

#### Scenario: Headless routing
- **WHEN** a route is requested with no map interface present
- **THEN** the routing result, with lanes and distance, is available
