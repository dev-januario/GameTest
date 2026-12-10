# street-furniture Specification

## Purpose

Defines which street furniture the scenario places at the intersection and along
the avenue: only lighting poles, with no traffic signals and no vertical traffic
signs.

## Requirements

### Requirement: No traffic signals in the scenario

The scenario SHALL NOT generate any traffic signal geometry — no signal mast, arm,
tricolor head, red/amber/green lenses, or signal collision boxes.

#### Scenario: No signal meshes exist

- **WHEN** the rendered scene's meshes are enumerated
- **THEN** there is no signal body mesh, no signal lens mesh (red/amber/green), and
  the signal mesh count is zero

#### Scenario: No signal stats or specs are produced

- **WHEN** the scenario is built
- **THEN** the builder reports zero signals and no signal placement is emitted

### Requirement: No vertical traffic signs in the scenario

The scenario SHALL NOT generate any vertical traffic sign geometry — no stop,
orientation, pedestrian, or speed-limit plates, and no sign posts or sign collision
boxes.

#### Scenario: No sign meshes exist

- **WHEN** the rendered scene's meshes are enumerated
- **THEN** there is no sign pole or sign plate mesh (red/white/blue/green/yellow),
  and the sign mesh count is zero

#### Scenario: No sign stats or specs are produced

- **WHEN** the scenario is built
- **THEN** the builder reports zero signs and no sign placement is emitted

### Requirement: Lighting poles are preserved

Removing signals and signs SHALL NOT remove or alter the lighting poles. The lamp
masts, lamp lenses, lamp collision and lamp lighting behavior MUST remain as they
are.

#### Scenario: Lamp poles remain

- **WHEN** the rendered scene's meshes are enumerated
- **THEN** the lamp pole mesh and lamp lens mesh are present

#### Scenario: Lamp count unchanged

- **WHEN** the scenario is built
- **THEN** the number of lamps equals the lamp specification count, and lamp specs
  still drive the lighting system

### Requirement: No dangling furniture references

Removing signals and signs MUST NOT leave dead references in the build — no unused
signal/sign specs, materials, stats fields, surface-config keys, or HUD summary
fields that still report signals or signs.

#### Scenario: Summary no longer mentions signals or signs

- **WHEN** the scenario summary text is produced
- **THEN** it does not include signal or sign counts

#### Scenario: Build has no dangling spec references

- **WHEN** the scenario is built
- **THEN** no signal/sign spec function is called and the build completes without
  errors
