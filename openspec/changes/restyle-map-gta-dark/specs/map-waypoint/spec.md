# Spec Delta

## MODIFIED Requirements

### Requirement: The destination panel shows distance and walking time

While a destination is active the full map SHALL show a compact dark destination
panel at the top of the side column with the title "DESTINO" (no "GPS"), a red
location pin icon, the remaining route distance in purple and the estimated
walking time with a blue walking icon, both updating as the player moves. The
panel SHALL NOT show addresses, descriptions or other secondary text.

#### Scenario: Panel content
- **WHEN** the remaining route is 70 m long
- **THEN** the panel reads "DESTINO", "70 m" and "1 min a pé" with the red pin
  and blue walking icons

#### Scenario: Panel hidden without destination
- **WHEN** no destination is active
- **THEN** the destination panel is not shown

#### Scenario: Panel outside the map
- **WHEN** the panel is shown
- **THEN** it lies entirely inside the side column and does not overlap the map
  viewport

## ADDED Requirements

### Requirement: Reaching the destination clears it

When the player comes within 6 m of the destination point (the end of the drawn
route) while the full map is closed, the destination SHALL be cleared: the route
and the pin disappear from the minimap and the full map, the destination panel
hides, and the HUD shows "Você chegou ao seu destino!" for 3 seconds. This SHALL apply to places
and free destinations alike and SHALL happen once per destination.

#### Scenario: Arrive at a place
- **WHEN** a place is the destination and the player walks to within 6 m of its
  pin
- **THEN** the route and pin disappear from both maps and "Você chegou ao seu destino!" shows in
  the HUD for 3 seconds

#### Scenario: Arrive at a free destination
- **WHEN** an empty point is the destination and the player reaches it
- **THEN** it is cleared the same way

#### Scenario: Not yet there
- **WHEN** the player is 10 m from the destination point
- **THEN** the destination stays active

#### Scenario: Marked close to the player
- **WHEN** the player marks a point 3 m away on the full map
- **THEN** the route and pin stay visible while the map is open, and the
  destination is cleared with "Você chegou ao seu destino!" once the map closes

#### Scenario: New destination after arriving
- **WHEN** the player has arrived and then marks a new destination
- **THEN** the new route is shown and arrival is checked again for it
