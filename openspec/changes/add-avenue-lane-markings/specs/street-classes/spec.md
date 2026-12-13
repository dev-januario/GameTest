## MODIFIED Requirements

### Requirement: Every street arm declares its class

Each road arm, from the intersection out to its far end, SHALL declare a class.
A street arm SHALL choose it by what its intersection end meets; an arm meeting
an avenue SHALL use the avenue-connected class. Each side of the avenue at the
intersection SHALL be an avenue arm using the avenue class. The class SHALL
decide the arm's lane layout and painted markings, so every arm of a class gets
the same pattern.

#### Scenario: Current street arms are avenue-connected

- **WHEN** the street arms of the scenario are listed
- **THEN** there are two arms, one on each side of the avenue, and both use the
  avenue-connected class

#### Scenario: The class decides the layout

- **WHEN** the lane layout of an avenue-connected arm is read
- **THEN** it has, across the roadway, a parking lane, a travel lane toward the
  avenue, a travel lane away from the avenue and a parking lane, matching the
  existing street widths

#### Scenario: Same pattern on every arm of the class

- **WHEN** the markings of the two arms of the same class are compared, after
  turning one arm onto the other about the center of the intersection
- **THEN** they match in position, size and color, for the two street arms and
  for the two avenue arms

#### Scenario: Avenue is not a classified street

- **WHEN** the avenue is inspected
- **THEN** its two arms use the avenue class, not a street class, and get none
  of the avenue-connected street markings

### Requirement: Vehicles keep to the right

The scenario SHALL follow right-hand traffic on every road arm, street or avenue.
On each arm, the roadway toward the intersection (the approach side) SHALL be on
the right-hand side of a driver heading toward the intersection, and the roadway
away from it SHALL be on the other side. Any marking that applies to one
direction of travel only SHALL be placed on the side of that direction.

#### Scenario: Approach lane is on the driver's right

- **WHEN** a driver heading toward the intersection is placed on any street arm
- **THEN** the approach lane is the travel lane between the center line and the
  parking lane on that driver's right-hand side

#### Scenario: The two arms mirror through the center

- **WHEN** the approach sides of the two arms of the same class are compared
- **THEN** they lie on opposite sides of the road axis, so each one is on the
  right of its own drivers heading toward the intersection

#### Scenario: Avenue carriageways follow the rule

- **WHEN** a driver heading toward the intersection is placed on either avenue
  arm
- **THEN** the approach carriageway is the one on that driver's right-hand side,
  so the carriageway on one side of the median carries traffic in one direction
  along the whole avenue and the other carriageway carries the opposite one

## ADDED Requirements

### Requirement: Avenue arms use the avenue class layout

Each avenue arm SHALL have, on each side of the median, a carriageway made of the
bike lane next to the median, two travel lanes in the same direction and a
parking lane along the outer curb, matching the existing avenue widths. The
carriageway on the approach side SHALL carry traffic toward the intersection and
the other one traffic away from it.

#### Scenario: Avenue arms are listed with their class

- **WHEN** the avenue arms of the scenario are listed
- **THEN** there are two arms, one on each side of the street, and both use the
  avenue class

#### Scenario: Carriageway layout

- **WHEN** the lane layout of an avenue carriageway is read, from the median
  outward
- **THEN** it has the bike lane, two travel lanes and a parking lane, matching
  the existing avenue widths
