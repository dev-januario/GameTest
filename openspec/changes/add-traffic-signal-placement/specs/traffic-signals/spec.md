# Spec Delta

## MODIFIED Requirements

### Requirement: Avenue signal head layout

The avenue signal head SHALL have a "T" layout: two red lenses side by side on the
top row, then one amber lens and one green lens stacked below, centred under the
top row. A countdown timer SHALL sit on the head's right side on a short bracket,
and the mounting arm SHALL leave the timer's right side toward the pole.

#### Scenario: Avenue head lens arrangement

- **WHEN** the avenue head model is built
- **THEN** it has exactly two red lenses at the same height, one amber lens below
  them and one green lens below the amber, and the amber and green lenses are
  horizontally centred between the two red lenses

#### Scenario: Avenue head carries a timer

- **WHEN** the avenue head model is built
- **THEN** it has one countdown timer to the right of the housing, joined to it by a
  bracket

#### Scenario: Avenue head is held by an arm

- **WHEN** an avenue signal is installed
- **THEN** a horizontal arm starts at the right side of its timer and runs to the
  right, toward the pole

### Requirement: Street signal head layout

The street signal head SHALL be a vertical stack of red (top), amber (middle) and
green (bottom) lenses. A countdown timer SHALL sit on its right side on a bracket,
and the mounting arm SHALL leave the timer's right side toward the pole.

#### Scenario: Street head lens arrangement

- **WHEN** the street head model is built
- **THEN** it has exactly one red, one amber and one green lens, stacked vertically
  in that order from top to bottom

#### Scenario: Street head carries a timer and arm stub

- **WHEN** a street signal is installed
- **THEN** it has one countdown timer to the right of the housing, joined by a
  bracket, and its mounting arm starts at the right side of the timer and runs to
  the right, all the way to the pole

### Requirement: Light sequence and default durations

Each group SHALL cycle green → amber → red → green, never skipping amber and never
going from red straight to amber. Each group SHALL have its own green; amber (5 s)
and all-red (2 s) SHALL be the same at every change. A two-group junction SHALL
default to green 30 s per group (74 s cycle, 39 s red). A group's red SHALL always be
the rest of the cycle.

#### Scenario: Default timing

- **WHEN** a two-group junction runs with default durations
- **THEN** each group is green 30 s, amber 5 s and red 39 s, and the cycle repeats
  every 74 s

#### Scenario: Custom timing keeps the rules

- **WHEN** the durations are changed (for example green 23 s, keeping amber 5 s and
  all-red 2 s)
- **THEN** red becomes green + amber + 2 × all-red of the other group (32 s in the
  example), and the no-overlap and all-red rules still hold

#### Scenario: Different greens per group

- **WHEN** a junction gives its groups different greens
- **THEN** each group's red equals the cycle minus its own green and amber, and the
  no-overlap and all-red rules still hold

### Requirement: Signal showcase scene

A standalone test scene, separate from the scenario, SHALL show both head models on
their real pole and arm at the 5.50 m mounting height, and a junction test where
avenue heads and the heads of two opposing streets run the three-stage plan from one
controller, with an on-screen readout of each group's aspect and remaining time and
a control to speed time up.

#### Scenario: Both models visible

- **WHEN** the showcase scene is opened
- **THEN** an avenue head and a street head, each with its timer, arm and pole, are
  visible at the mounting height and their lights change according to the cycle

#### Scenario: Two heads run together

- **WHEN** the showcase runs through a full cycle
- **THEN** an avenue head and a street head never show green or amber at the same
  time, and the on-screen readout matches the lit lenses and timers

#### Scenario: Three groups run together

- **WHEN** the showcase runs through a full cycle
- **THEN** no two of the avenue, north street and south street groups show green or
  amber at the same time, and the on-screen readout matches the lit lenses and
  timers

#### Scenario: Speed-up keeps the rules

- **WHEN** time is sped up in the showcase
- **THEN** the cycle advances faster and the no-overlap and all-red rules still hold

## ADDED Requirements

### Requirement: Signal pole with cantilever arm

Every installed signal SHALL hang from a horizontal arm that starts at the timer's
right side and joins a vertical pole through a curved elbow at the pole's top. The
pole SHALL stand on the ground on the head's right; the arm length SHALL match the
distance between head and pole.

#### Scenario: Arm reaches the pole

- **WHEN** a signal is installed with its pole at a given distance to its right
- **THEN** the arm runs level from the timer to the elbow, the elbow bends down into
  the pole, and there is no gap between timer, arm, elbow and pole

#### Scenario: Pole stands on the ground

- **WHEN** a signal is installed on a sidewalk or a median
- **THEN** the pole's base sits on that surface's top, and the pole blocks the player
  like the lighting poles do

### Requirement: Signal mounting height

The bottom of every installed signal head SHALL be 5.50 m above the road surface
under it, measured from the top of the asphalt.

#### Scenario: Head clearance

- **WHEN** the lowest point of an installed head is measured
- **THEN** it is 5.50 m (±0.01 m) above the asphalt top under the head

### Requirement: Three-stage plan at an avenue–street junction

A junction where an avenue crosses two opposing street arms SHALL run three stages
from one controller: avenue (both directions), then the first street arm, then the
second street arm. Defaults SHALL be green 30 s for the avenue and 20 s for each
street, giving a 91 s cycle, 56 s of avenue red and 66 s of red per street.

#### Scenario: Stage order and durations

- **WHEN** the avenue–street junction runs with default durations
- **THEN** the avenue is green 30 s, amber 5 s and red 56 s; each street is green
  20 s, amber 5 s and red 66 s; and the order is avenue, north street, south street

#### Scenario: Opposing streets never open together

- **WHEN** the junction is sampled at least every 0.1 s over several cycles
- **THEN** the north and south street groups are never green or amber at the same
  time, and neither is ever open together with the avenue

#### Scenario: All-red between every stage

- **WHEN** any group goes from amber to red
- **THEN** every group stays red for 2 s before the next group turns green

### Requirement: Avenue left turns are permissive

Both avenue directions SHALL share the avenue stage. A driver turning left from the
avenue into a street SHALL yield to oncoming avenue traffic; there SHALL be no
separate left-turn stage and no turn arrow.

#### Scenario: Both avenue directions open together

- **WHEN** the avenue stage is green
- **THEN** the heads for both avenue directions show green together

### Requirement: Signals are readable from a distance

Signal heads SHALL be built at twice the size of the 200 mm module (400 mm lenses), and the countdown timer SHALL be 3.5 times its original size, so that its screen is 1.33 m wide and 1.05 m tall. When the timer's LED dots become smaller than about two pixels on screen, the dots SHALL merge into solid segments, so that the number stays readable from more than 10 m away.

#### Scenario: Enlarged head and timer
- **WHEN** a head of either model is built
- **THEN** its lens radius is 0.20 m and its timer screen is 1.33 × 1.05 m

#### Scenario: Number visible from the approach
- **WHEN** a driver looks at the signal of their approach from 26 m or more
- **THEN** the countdown number can be read on the timer

## REMOVED Requirements

### Requirement: Scenario stays free of signals for now

**Reason**: The signals are now placed at the avenue–street intersection.
**Migration**: Placement is defined by the `street-furniture` requirement "Traffic
signals at the avenue–street intersection".
