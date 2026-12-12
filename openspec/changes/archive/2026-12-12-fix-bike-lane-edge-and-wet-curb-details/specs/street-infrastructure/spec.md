# Spec Delta

## ADDED Requirements

### Requirement: Runoff film stays inside its own gutter

The rain runoff film drawn over a gutter pan SHALL stay inside the gutter band of
the curb it belongs to. Where that curb ends in a mitred corner against another
curb, the film MUST end on the mitre line and MUST NOT extend over the other
curb's gutter.

#### Scenario: Street runoff ends on the plaza mitre

- **WHEN** the runoff film of a street curb is inspected at the corner where the
  street curb meets the plaza curb, during rain
- **THEN** every film vertex at that end lies on the mitre line of the corner, and
  no part of the film lies on the plaza side of that line

#### Scenario: Runoff film remains inside the gutter band elsewhere

- **WHEN** the runoff film of any curb run is measured across the gutter
- **THEN** it lies between the asphalt edge and the curb face, as before the change
