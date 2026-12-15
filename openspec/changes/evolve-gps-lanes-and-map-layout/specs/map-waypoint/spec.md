# Spec Delta

## ADDED Requirements

### Requirement: The destination panel shows distance and walking time

While a destination is active the full map SHALL show a compact white destination
panel at the top of the side column with the title "DESTINO" (no "GPS"), an
orange location icon, the remaining route distance in purple and the estimated
walking time with a blue walking icon, both updating as the player moves. The
panel SHALL NOT show addresses, descriptions or other secondary text.

#### Scenario: Panel content
- **WHEN** the remaining route is 70 m long
- **THEN** the panel reads "DESTINO", "70 m" and "1 min a pé" with the icons

#### Scenario: Panel hidden without destination
- **WHEN** no destination is active
- **THEN** the destination panel is not shown

#### Scenario: Panel outside the map
- **WHEN** the panel is shown
- **THEN** it lies entirely inside the side column and does not overlap the map
  viewport
