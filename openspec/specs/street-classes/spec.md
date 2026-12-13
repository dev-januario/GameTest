# street-classes Specification

## Purpose

Defines how streets are classified by what their intersection end meets, the
lane layout and markings each class brings, and the right-hand traffic rule that
places direction-specific markings. Only the avenue-connected class is defined;
the class for streets meeting other streets is planned for a later change.

## Requirements

### Requirement: Every street arm declares its class

Each street arm SHALL declare a street class chosen by what its intersection end
meets; an arm meeting an avenue SHALL use the avenue-connected class. The class
SHALL decide the arm's lane layout and painted markings, so every arm of the class
gets the same pattern. Only the avenue-connected class is defined for now.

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

- **WHEN** the markings of the two avenue-connected arms are compared, after
  turning one arm onto the other about the center of the intersection
- **THEN** they match in position, size and color

#### Scenario: Avenue is not a classified street

- **WHEN** the avenue is inspected
- **THEN** it keeps its current layout and gets none of the street class
  markings

### Requirement: Vehicles keep to the right

The scenario SHALL follow right-hand traffic. On every street arm, the travel lane
toward the avenue (the approach lane) SHALL be the lane on the right-hand side of
a driver heading toward the avenue, and the lane away from the avenue SHALL be the
other one, on the far side of the center line. Any marking that applies to one
direction of travel only SHALL be placed on the lane of that direction.

#### Scenario: Approach lane is on the driver's right

- **WHEN** a driver heading toward the avenue is placed on either street arm
- **THEN** the approach lane is the travel lane between the center line and the
  parking lane on that driver's right-hand side

#### Scenario: The two arms mirror through the center

- **WHEN** the approach lanes of the two street arms are compared
- **THEN** they lie on opposite sides of the street axis, so each one is on the
  right of its own drivers heading toward the avenue
