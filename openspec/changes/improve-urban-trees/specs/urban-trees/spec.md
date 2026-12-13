## Purpose

Defines the scenario's trees: how they look, how big they are, where they may
stand, how the player and the wind interact with them, and what they may cost to
draw.

## ADDED Requirements

### Requirement: Trees have a trunk and a crown of cut-out foliage

Every broadleaf tree SHALL have a tapered trunk, visible branches leading into
the crown, and a crown made of many leaf or flower clusters with cut-out edges.
Every palm SHALL have a single unbranched trunk and a crown of arching fronds made
of cut-out leaflets. Crown outlines SHALL be irregular and partly see-through at
their edges. No crown SHALL be a single smooth or lumpy closed shape.

#### Scenario: Crown made of leaf clusters
- **WHEN** a broadleaf tree in the scenario is inspected
- **THEN** its crown is made of many leaf or flower clusters with cut-out edges, and
  sky or background shows through gaps near the crown's outline

#### Scenario: Branches under the crown
- **WHEN** a broadleaf tree is seen from below the crown
- **THEN** a trunk and at least three branches leading into the crown are visible

#### Scenario: Palm crown made of fronds
- **WHEN** a palm in the scenario is inspected
- **THEN** its trunk has no branches and its crown is made of at least twelve
  arching fronds with cut-out leaflets

#### Scenario: Short palm with a dense drooping crown
- **WHEN** a short palm is inspected
- **THEN** its trunk is slender (radius at most 0.3 m) and visibly curved, its
  crown has at least forty fronds, and its oldest fronds droop below the top of
  the trunk by at least 15% of the palm's height

### Requirement: Broadleaf crowns are foliage clumps on spreading branches

A broadleaf trunk SHALL fork low into thick limbs. Its crown SHALL be made of
separate foliage clumps, each at the end of a branch, with gaps between clumps
through which branches or sky show. Where its surroundings do not cut it back, a
broadleaf crown SHALL be clearly wider than it is tall.

#### Scenario: Crown made of separate clumps
- **WHEN** a broadleaf crown is inspected
- **THEN** it has at least ten foliage clumps, each at the end of a branch, and no
  two clumps sit closer than 1.3 times the clump radius

#### Scenario: Wide crown on a short trunk
- **WHEN** a park broadleaf tree whose crown was not cut back is inspected
- **THEN** its crown is at least 1.25 times as wide as it is tall, and its trunk
  forks within the lowest 30% of the tree's height

### Requirement: Tree species and variety

The scenario SHALL use five species inspired by common Brazilian urban trees
(shape and colour only):
- a dense green tree with a spreading crown;
- a spreading tree covered in pink bloom;
- a spreading tree covered in yellow bloom;
- a tall slender palm with arching fronds;
- a short palm with a slender curved trunk and a dense drooping crown.

Trees of the same species SHALL vary in size, rotation and shade so that no two
neighbours look identical.

#### Scenario: Species present
- **WHEN** the scenario is generated
- **THEN** all five species are present, with at least two pink-flowering and two
  yellow-flowering trees

#### Scenario: Neighbours differ
- **WHEN** two trees of the same species stand next to each other
- **THEN** they differ in height, rotation or crown shade

### Requirement: Realistic tree sizes

Tree heights SHALL follow the species and where the tree stands, each within
±15% of the nominal range:
- broadleaf trees: about 7–9 m on the avenue median, 5–7 m in front yards and
  8–12 m in parks;
- tall palms: about 8.5–10 m on the median and 9–12 m in plazas and parks;
- short palms: about 5.5–6.5 m, only in parks.

Trunk thickness and crown width SHALL grow with the tree's height.

#### Scenario: Heights per area
- **WHEN** the scenario is generated
- **THEN** every median tree is 6.0–10.4 m tall, every yard tree is 4.2–8.1 m tall,
  every plaza or park broadleaf tree or tall palm is 6.8–13.8 m tall, and every
  short palm is 4.7–7.5 m tall

#### Scenario: Taller than a person by far
- **WHEN** the player stands next to any tree
- **THEN** the tree is at least three times the player's height

### Requirement: Clear trunk over walking and riding areas

Where a crown reaches over a sidewalk, path, bike lane or driveway, its lowest
leaves or fronds SHALL be at least 2.4 m above that surface. No crown SHALL reach
over the road carriageway. Short palms, whose fronds hang low, SHALL stand only
where their crown reaches no walking or riding surface.

#### Scenario: Head room on the sidewalk
- **WHEN** a crown reaches over a sidewalk, path, bike lane or driveway
- **THEN** no leaf over that surface is lower than 2.4 m above it

#### Scenario: Carriageway stays open
- **WHEN** the crowns are compared with the avenue and street carriageways
- **THEN** no leaf lies over a carriageway

### Requirement: Tree trunks block the player

Every tree trunk SHALL have collision from the ground up to at least 2.5 m, so the
player cannot walk through it. The crown SHALL have no collision.

#### Scenario: Walking into a trunk
- **WHEN** the player walks straight into a tree trunk
- **THEN** the player stops at the trunk and does not pass through it

#### Scenario: Every tree has trunk collision
- **WHEN** the scenario is generated
- **THEN** each tree has a collision shape at its trunk position, no wider than
  0.3 m beyond the trunk

### Requirement: Front-yard trees keep entrances clear

A front-yard tree SHALL stand neither in front of the house's door nor in front of
its garage or driveway. Its trunk SHALL be at least 1.0 m outside the corridor that
runs from the door or the garage straight to the sidewalk. Its crown SHALL leave at
least 2.4 m of head room over that corridor. Each front yard SHALL hold at most one
tree.

#### Scenario: Door corridor is free
- **WHEN** a house has a tree in its front yard
- **THEN** the trunk is at least 1.0 m from the corridor in front of the door, and
  no leaf over that corridor is lower than 2.4 m

#### Scenario: Garage and driveway are free
- **WHEN** a house with a garage has a tree in its front yard
- **THEN** the trunk is at least 1.0 m from the driveway, and no leaf over the
  driveway is lower than 2.4 m

#### Scenario: One tree per front yard
- **WHEN** the front yards are counted
- **THEN** none of them holds more than one tree

### Requirement: Trees keep clear of buildings, furniture and each other

No tree crown SHALL touch a building. No crown SHALL come within 0.5 m of a lamp
luminaire, a traffic-signal head or a signal arm. No trunk SHALL stand within 1.6 m
of a lamp or signal pole. Trunks of neighbouring trees SHALL be at least as far
apart as 70% of the sum of their crown radii.

#### Scenario: Buildings untouched
- **WHEN** the crowns are compared with the buildings
- **THEN** no crown overlaps a building's walls or roof

#### Scenario: Lamps and signals visible
- **WHEN** the crowns are compared with the luminaires, signal heads and signal arms
- **THEN** each of them is at least 0.5 m outside every crown

#### Scenario: Crowns do not merge
- **WHEN** two trees stand next to each other
- **THEN** their trunks are at least 70% of the sum of their crown radii apart

### Requirement: Trees sway in the wind

Crowns, branches and palm fronds SHALL always move with a gentle breeze. The sway
SHALL grow with the current weather's wind, and leaves and fronds SHALL flutter
slightly on top of the branch sway. The trunk base SHALL stay still. The movement SHALL be smooth and
continuous, and trees SHALL not all move in step.

#### Scenario: Breeze in calm weather
- **WHEN** the weather has no wind
- **THEN** the crown tops still move by about 1–5 cm, slowly and smoothly

#### Scenario: Stronger wind sways more
- **WHEN** the weather changes from calm to a storm
- **THEN** the crowns sway clearly more, up to about 25 cm at the top, without the
  trunk base moving

#### Scenario: Trees out of step
- **WHEN** two neighbouring trees are watched at the same time
- **THEN** their sway is not in the same phase

### Requirement: Tree drawing cost stays bounded

All trees together SHALL be drawn with at most five meshes, whatever their number.
Their real triangle count SHALL stay within the tree cost measured before this
change plus 10%. The lower graphics detail preset SHALL draw the same trees, in
the same places, with fewer triangles.

#### Scenario: Fixed mesh count
- **WHEN** the scenario's tree meshes are counted
- **THEN** there are at most five, and adding more trees does not add meshes

#### Scenario: Triangle budget
- **WHEN** the real triangles of all tree meshes are counted at the high detail
  preset
- **THEN** the total is at most 110% of the tree cost measured before this change

#### Scenario: Low detail preset
- **WHEN** the graphics detail is lowered
- **THEN** the same trees stay in the same places and the tree triangle count drops
