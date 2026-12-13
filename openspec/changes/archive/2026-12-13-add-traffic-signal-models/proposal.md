# Proposal

## Why

The user wants traffic signals (semáforos) on the streets, but first wants to see
and approve the signal models — and their timing behavior — in isolation, before
deciding where they go, how high they are mounted, or what rules each junction
uses. Every signal in the city will carry a countdown timer (temporizador), so the
timer is part of the model from the start.

The naive timing (each head running its own red 30 s → yellow 5 s → green 30 s
loop) breaks at a junction: heads drift or start out of phase, and two crossing
approaches end up green at the same time. Real controllers avoid this by driving
every head of a junction from **one** cycle split into conflicting signal groups,
with an all-red clearance between them. The models must be built on that rule from
day one so placement later does not inherit a broken timer.

## What Changes

- **Two signal head models**, built procedurally following the user's sketch and
  the real-world references (dark housing, visors over each lens, unlit lenses that
  still read as tinted glass, bright lit lenses):
  - **Avenue head** — "T" layout: two red lenses side by side on top, amber and
    green stacked below, countdown box on the right on a short bracket.
  - **Street head** ("when needed") — classic vertical red/amber/green, countdown
    box on the right on a bracket, with an arm stub continuing to the right.
- **Countdown timer model** — dark box with a two-digit LED display showing the
  remaining seconds of the current light, in that light's color (red digits on red,
  green digits on green), as in the sketch and the reference photo.
- **One controller per junction** driving all heads: a single cycle made of two
  conflicting signal groups (group A = one road, group B = the crossing road), each
  going green → amber → red, with an **all-red clearance** between groups. The two
  groups can never be green or amber at the same time, by construction.
- **Default timing**: green 30 s, amber 5 s, all-red 2 s. Because a group must stay
  red while the other group runs green + amber + clearances, red lasts
  30 + 5 + 2 + 2 = **39 s** (cycle 74 s). The user's "red 30 s" cannot coexist
  with "green 30 s + amber 5 s" on a two-group junction without overlap; the
  durations are parameters, so red can be brought to 30 s later by shortening
  green to 23 s if preferred.
- **Signal showcase scene** (`scenes/testing/`), separate from the scenario: both
  models side by side plus a two-approach test where an avenue head (group A) and a
  street head (group B) run together from the same controller, with an on-screen
  readout of states and remaining time, and a speed-up key to watch whole cycles
  quickly. Launched by its own run script.
- **Automated validation** of the timing (no conflicting greens, all-red present,
  durations and cycle length, exactly the right lamps lit, countdown matching) and
  of the models (lens layout, timer present), added to `run_tests.sh`, plus a
  capture tool that saves screenshots of each state for review.

Out of scope (later changes): placing signals in the scenario, mounting height and
poles, per-junction rules (pedestrian phases, left-turn arrows, flashing amber at
night or on fault), and vehicle/NPC reaction to signals.

## Capabilities

### New Capabilities

- `traffic-signals`: signal head models (avenue and street), the countdown timer,
  and the junction controller contract (one cycle, conflicting groups, light
  sequence, clearance, durations) — independent of where signals are placed.

### Modified Capabilities

None. `street-furniture` still requires no traffic signals **in the scenario**;
this change keeps that true (the models live only in the showcase scene). The
placement change will modify `street-furniture` when signals go on the streets.

## Impact

- New code under `scripts/traffic/` (timing plan, junction controller, signal head
  and countdown) and a new countdown shader under `shaders/`.
- New scene `scenes/testing/TrafficSignalShowcase.tscn` with its script, and a new
  `run_signals.sh` launcher.
- New test suite `tools/validate_traffic_signals.gd`, wired into `run_tests.sh`.
- New capture tool `tools/capture_traffic_signals.gd`; screenshots under
  `docs/capturas/semaforos/` and a short report in `docs/`.
- No change to the scenario, `ScenarioBuilder`, `ScenarioKit`, the main scene, or
  existing tests. No new dependencies or external assets.
