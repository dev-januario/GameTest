# Proposal

## Why

The signal models and their timing were approved in the showcase
(`add-traffic-signal-models`). The user now wants them on the street: hung from a
pole with a cantilever arm, with the bottom of each signal 5.50 m above the road,
centred over the approach it controls, at the positions of the user's sketch for the
avenue–street intersection.

Running both street approaches together is unsafe: a car from one street turning
left onto the avenue crosses the path of a car from the other street going straight.
So the junction needs **three stages**: the avenue, the north street and the south
street, each with its own green.

## What Changes

- **Pole with cantilever arm** (reference photo): a vertical galvanised pole on the
  right of the approaching traffic, a curved elbow at the top and a horizontal arm
  reaching over the road to the timer's right side. The arm length is set per
  signal. It replaces the street head's short arm stub; the avenue head gains the
  same arm.
- **Mounting height**: the bottom of every signal head is **5.50 m** above the road
  surface.
- **Four signals at the avenue–street intersection**, as in the sketch, each ahead
  of the traffic it controls, beyond its stop line, and facing it:
  - two **avenue** models, one per avenue direction, each centred over its own
    carriageway (the three traffic lanes, not counting the bike lane), just past
    the far avenue crosswalk, with the pole on the outer sidewalk;
  - two **street** models, one per street arm, each centred over the **travel lane
    toward the avenue** (not the whole street), hanging over the middle of the
    avenue, with the pole on the median nose.
- **Three-stage plan** for this junction, all from one controller: avenue → north
  street → south street. Greens: **avenue 30 s, each street 20 s**, plus amber 5 s
  and all-red 2 s at every change. Cycle **91 s**; red lasts **56 s** on the avenue
  and **66 s** on each street.
- **Left turns from the avenue stay permissive**: both avenue directions keep the
  same green, and a driver turning left yields to oncoming traffic (Brazilian
  traffic code). No extra stage and no sign in this change.
- **Scenario integration**: the four signals, poles and controller are built into
  the scenario (with pole collision). Their geometry is merged per material and per
  group so the city can grow without one mesh per lens. The scenario summary
  reports the signal count.
- **Showcase update**: the models are shown on their real pole and arm at 5.50 m,
  and the junction test runs the same three-stage plan.
- **Tests and evidence**: placement, height, centring, facing, clearances and the
  three-stage timing, plus captures from the driver's and pedestrian's view, by day
  and by night.

Out of scope: pole-mounted near-side repeater heads (as in the reference photo),
pedestrian signals, turn arrows, signs, vehicle or NPC behaviour at signals, and
signals at other junctions.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `traffic-signals`: both head models get a mounting arm; new requirements for the
  pole and arm, the 5.50 m mounting height, the three-stage avenue–street plan and
  the permissive avenue left turn; durations become per group; the showcase shows
  the real pole; the "scenario stays free of signals" requirement is removed.
- `street-furniture`: the scenario now places traffic signals at the avenue–street
  intersection (positions, centring, facing, pole clearances), and the summary
  reports them. Vertical signs stay absent and the lighting poles stay unchanged.

The `traffic-signals` main spec is created when `add-traffic-signal-models` is
archived, so that change must be archived before this one.

## Impact

- `scripts/traffic/`: shared head geometry (so the showcase and the scenario build
  the same model), the pole and arm builder, a junction node that merges meshes per
  group, and per-group durations in the plan.
- `scripts/scenario/scenario_plan.gd`: `signal_specs()` with the four placements;
  `scenario_builder.gd`: build the signals, controller and pole collision, keep trees
  clear of poles, count signals; `scenario_world.gd`: summary.
- `scripts/testing/traffic_signal_showcase.gd`: real poles at 5.50 m, three groups.
- Tests: `tools/validate_scenario.gd` (items 20–21 now expect the four signals) and
  `tools/validate_traffic_signals.gd` (pole, height, three stages).
- `tools/measure_scenario_cost.gd`: the mesh ceiling goes up by the 14 signal
  meshes (188 → 202). The triangle budget has only 51 triangles left today, so it
  gets a new baseline for the signals (about +1,300 triangles); if the measured
  increase goes past +1,500, the work stops to ask first.
- New capture tool and report under `docs/`.
