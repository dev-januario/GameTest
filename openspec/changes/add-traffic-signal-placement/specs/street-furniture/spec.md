# Spec Delta

## MODIFIED Requirements

### Requirement: Lighting poles are preserved

Removing signs and placing traffic signals SHALL NOT remove or alter the lighting
poles. The lamp masts, lamp lenses, lamp collision and lamp lighting behaviour MUST
remain as they are.

#### Scenario: Lamp poles remain

- **WHEN** the rendered scene's meshes are enumerated
- **THEN** the lamp pole mesh and lamp lens mesh are present

#### Scenario: Lamp count unchanged

- **WHEN** the scenario is built
- **THEN** the number of lamps equals the lamp specification count, and lamp specs
  still drive the lighting system

## ADDED Requirements

### Requirement: No dangling sign references

The build MUST NOT leave dead sign references — no unused sign specs, materials,
stats fields, surface-config keys, or HUD summary fields that report signs.

#### Scenario: Summary has no sign count

- **WHEN** the scenario summary text is produced
- **THEN** it does not include a sign count

#### Scenario: Build has no dangling sign references

- **WHEN** the scenario is built
- **THEN** no sign spec function is called and the build completes without errors

### Requirement: Summary reports the placed signals

The scenario summary SHALL include the number of traffic signals, taken from the
signals actually placed by the build.

#### Scenario: Signal count in the summary

- **WHEN** the scenario summary text is produced
- **THEN** it reports four traffic signals, the same number the builder placed

### Requirement: Traffic signals at the avenue–street intersection

The scenario SHALL place exactly four traffic signals at the avenue–street
intersection, one per approach: an avenue model for each avenue direction and a
street model for each street arm. Each SHALL face the traffic it controls from
beyond that traffic's stop line, out in the junction.

#### Scenario: Four signals, one per approach

- **WHEN** the scenario is built
- **THEN** it has four signals: two avenue models (one per avenue direction) and two
  street models (one per street arm), and the builder reports four signals

#### Scenario: Each signal faces its approach from beyond the stop line

- **WHEN** a driver approaches the intersection on any approach
- **THEN** the signal for that approach is ahead of the driver, beyond the stop line
  (past the far crosswalk on the avenue, over the avenue median for a street), and
  faces the driver

### Requirement: Avenue signals centred over their carriageway

Each avenue signal SHALL hang centred across the three traffic lanes of its own
direction, not counting the bike lane, just past the avenue crosswalk on the far
side, with its pole on that side's outer sidewalk.

#### Scenario: Centred over the traffic lanes

- **WHEN** the position of an avenue signal head is measured across the avenue
- **THEN** its centre is within 0.05 m of the middle of its direction's three traffic
  lanes

#### Scenario: Past the crosswalk

- **WHEN** the position of an avenue signal along the avenue is measured
- **THEN** the head and pole are beyond the far crosswalk, not over it

### Requirement: Street signals centred over the lane toward the avenue

Each street signal SHALL hang centred over its street arm's travel lane toward the
avenue — not the middle of the whole street — above the middle of the avenue, with
its pole on the median nose.

#### Scenario: Centred over the travel lane

- **WHEN** the position of a street signal head is measured across the street
- **THEN** its centre is within 0.05 m of the middle of the travel lane toward the
  avenue of the arm it controls

#### Scenario: Over the middle of the avenue

- **WHEN** the position of a street signal head along the street is measured
- **THEN** it is over the avenue median line, and its pole stands on the median nose
  on the right of the traffic it controls

### Requirement: Signal poles stay clear of paths and furniture

Signal poles SHALL stand on a sidewalk or the median, on the right of the traffic
they control, never on asphalt, a bike lane, a crosswalk, a curb ramp or a drain,
and SHALL keep clear of lighting poles and trees.

#### Scenario: Pole on a walkable surface, away from crossings

- **WHEN** each signal pole's footprint is checked
- **THEN** it lies entirely on sidewalk or median paving, at least 0.3 m from the curb
  face, and outside every crosswalk band and drain

#### Scenario: Clear of other furniture

- **WHEN** each signal pole is compared with lighting poles and trees
- **THEN** it is at least 1.5 m from any lighting pole and no tree grows within the
  furniture clearance of the pole

## REMOVED Requirements

### Requirement: No dangling furniture references

**Reason**: It required the summary to omit signal counts, but signals are now
placed and counted.
**Migration**: Split into "No dangling sign references" and "Summary reports the
placed signals".

### Requirement: No traffic signals in the scenario

**Reason**: Traffic signals are now placed at the avenue–street intersection.
**Migration**: See "Traffic signals at the avenue–street intersection" and the
placement requirements in this capability; the `traffic-signals` capability defines
the models, pole, height and timing.
