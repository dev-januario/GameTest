# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: The player is a purple paper plane on a ground halo`
- TO: `### Requirement: The player is a blue paper plane on a ground halo`

## MODIFIED Requirements

### Requirement: The player is a blue paper plane on a ground halo

The player SHALL be shown as a blue paper-plane arrow with a white outline,
at least 20 px across, mirror-symmetric about its nose-to-tail axis, lying flat
on the ground in the same perspective as the map, pointing in the character's
heading, on a soft
translucent white disc lying on the ground (so the tilt draws it as an
ellipse). The marker SHALL always be drawn above the map and the route. The
route stays purple and the destination pin is orange.

#### Scenario: Player marker
- **WHEN** the minimap is shown
- **THEN** the player appears as a blue paper plane at least 20 px long on a
  flattened white halo in the lower third of the frame

#### Scenario: Balanced plane
- **WHEN** the character faces the same way as the camera
- **THEN** the plane points straight up and its left and right halves are mirror
  images

#### Scenario: Plane lies on the ground
- **WHEN** the character faces the same way as the camera
- **THEN** the plane is drawn shorter than it is wide, like the ground around it,
  and its wings (closer to the camera) look wider than when it faces the camera

#### Scenario: Plane follows the character
- **WHEN** the character turns left while the camera stays still
- **THEN** the plane's nose turns left and the map does not turn
