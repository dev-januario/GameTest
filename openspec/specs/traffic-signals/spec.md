# traffic-signals Specification

## Purpose

Defines the traffic signal models (avenue and street heads), the countdown timer
every signal carries, and how a junction controller times all of its heads so that
crossing approaches never get right-of-way at the same time.

## Requirements

### Requirement: Avenue signal head layout

The avenue signal head SHALL have a "T" layout: two red lenses side by side on the
top row, then one amber lens and one green lens stacked below, centred under the
top row. A countdown timer SHALL sit on the head's right side on a short bracket.

#### Scenario: Avenue head lens arrangement

- **WHEN** the avenue head model is built
- **THEN** it has exactly two red lenses at the same height, one amber lens below
  them and one green lens below the amber, and the amber and green lenses are
  horizontally centred between the two red lenses

#### Scenario: Avenue head carries a timer

- **WHEN** the avenue head model is built
- **THEN** it has one countdown timer to the right of the housing, joined to it by a
  bracket

### Requirement: Street signal head layout

The street signal head SHALL be a vertical stack of red (top), amber (middle) and
green (bottom) lenses. A countdown timer SHALL sit on its right side on a bracket,
with an arm stub continuing to the right of the timer for later mounting.

#### Scenario: Street head lens arrangement

- **WHEN** the street head model is built
- **THEN** it has exactly one red, one amber and one green lens, stacked vertically
  in that order from top to bottom

#### Scenario: Street head carries a timer and arm stub

- **WHEN** the street head model is built
- **THEN** it has one countdown timer to the right of the housing, joined by a
  bracket, and an arm stub extending to the right of the timer

### Requirement: Signal head appearance

Every head SHALL have a dark housing and a visor (hood) over each lens. An unlit lens
SHALL read as dark tinted glass of its own color; a lit lens SHALL glow brightly in
its color and stay visible at night and in rain.

#### Scenario: Unlit lenses keep their tint

- **WHEN** a head shows red
- **THEN** its amber and green lenses are dark but still tinted amber and green, not
  black or grey

#### Scenario: Lit lens glows

- **WHEN** a lens is lit
- **THEN** it is emissive in its color, clearly brighter than the unlit lenses, by
  day and at night

### Requirement: Exactly one aspect lit per head

A head SHALL light only the lenses of its current aspect (red, amber or green) and
keep all other lenses unlit. On the avenue head, both red lenses SHALL light and go
out together.

#### Scenario: Red aspect

- **WHEN** a head's group is red
- **THEN** all its red lenses are lit and its amber and green lenses are unlit

#### Scenario: Amber aspect

- **WHEN** a head's group is amber
- **THEN** its amber lens is lit and its red and green lenses are unlit

#### Scenario: Green aspect

- **WHEN** a head's group is green
- **THEN** its green lens is lit and its red and amber lenses are unlit

### Requirement: Countdown timer display

The countdown timer SHALL show, as two digits, the whole seconds remaining in the
head's current aspect (rounded up), drawn in that aspect's color, and SHALL count
down once per second until the aspect changes.

#### Scenario: Timer shows remaining green

- **WHEN** a head turns green with a 30 s green
- **THEN** its timer shows "30" in green and reaches "01" in the last second of green

#### Scenario: Timer shows remaining red including clearances

- **WHEN** a head turns red on a junction with 30 s green, 5 s amber and 2 s all-red
- **THEN** its timer shows "39" in red, which is the time until that head turns green

#### Scenario: Timer follows the aspect color

- **WHEN** the head changes from green to amber
- **THEN** the timer switches to amber digits showing the remaining amber seconds

### Requirement: One controller times every head of a junction

All heads of a junction SHALL be timed by a single shared cycle; heads SHALL NOT keep
their own timers. Each head SHALL belong to one signal group, and heads of the same
group SHALL always show the same aspect and the same countdown.

#### Scenario: Same-group heads stay in step

- **WHEN** two heads belong to the same group and the cycle runs for several minutes,
  including frame-rate changes and speed-up
- **THEN** at every sampled instant they show the same aspect and the same countdown

### Requirement: Conflicting groups never have right-of-way together

Crossing approaches SHALL be in different signal groups, and at no instant SHALL two
conflicting groups both be green or amber. Between one group's red and the next
group's green there SHALL be an all-red interval in which every group is red.

#### Scenario: No overlap over many cycles

- **WHEN** a two-group junction is sampled at least every 0.1 s over several full
  cycles
- **THEN** at no sample are both groups green or amber at the same time

#### Scenario: All-red clearance between groups

- **WHEN** group A goes from amber to red
- **THEN** group B stays red for the all-red interval before turning green, and the
  same holds when group B hands over to group A

### Requirement: Light sequence and default durations

Each group SHALL cycle green → amber → red → green, never skipping amber and never
going from red straight to amber. Defaults SHALL be green 30 s, amber 5 s, all-red
2 s, giving a 74 s two-group cycle and 39 s of red per group; durations SHALL be
configurable per junction.

#### Scenario: Default timing

- **WHEN** a two-group junction runs with default durations
- **THEN** each group is green 30 s, amber 5 s and red 39 s, and the cycle repeats
  every 74 s

#### Scenario: Custom timing keeps the rules

- **WHEN** the durations are changed (for example green 23 s, keeping amber 5 s and
  all-red 2 s)
- **THEN** red becomes green + amber + 2 × all-red of the other group (32 s in the
  example), and the no-overlap and all-red rules still hold

### Requirement: Signal showcase scene

A standalone test scene, separate from the scenario, SHALL show both head models and a
junction test where an avenue head (group A) and a street head (group B) run together
from one controller, with an on-screen readout of each group's aspect and remaining
time and a control to speed time up.

#### Scenario: Both models visible

- **WHEN** the showcase scene is opened
- **THEN** an avenue head and a street head, each with its timer, are visible and
  their lights change according to the cycle

#### Scenario: Two heads run together

- **WHEN** the showcase runs through a full cycle
- **THEN** the group A head and the group B head never show green or amber at the
  same time, and the on-screen readout matches the lit lenses and timers

#### Scenario: Speed-up keeps the rules

- **WHEN** time is sped up in the showcase
- **THEN** the cycle advances faster and the no-overlap and all-red rules still hold

### Requirement: Scenario stays free of signals for now

Adding the models SHALL NOT place any signal in the scenario; signals SHALL exist
only in the showcase scene until a placement change defines where they go.

#### Scenario: Scenario unchanged

- **WHEN** the scenario is built after this change
- **THEN** it still has no traffic signal geometry, as the street-furniture spec
  requires
