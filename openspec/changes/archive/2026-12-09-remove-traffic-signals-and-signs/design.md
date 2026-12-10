# Design

## Context

See `proposal.md` for motivation. This records the current state that shapes the
removal.

### Current signal/sign footprint (measured by grep over the scenario code)

| area | what exists today |
| --- | --- |
| `scenario_builder.gd` | `_build_signals()` (mast/arm/head/3 lenses + collision), `_build_signs()` (stop/orientation/pedestrian/speed30 plates + posts + collision), `_sign_ground_y()`, calls at `build()`, `stats["signals"]/["signs"]`, signal/sign loops in `_near_urban_furniture()` (tree clearance), `VISIBILITY_RANGE_KEYS` = sign_* keys |
| `scenario_plan.gd` | `signal_specs()` (4 signals), `sign_specs()` (8 signs) |
| `scenario_kit.gd` | `signal_body`, `signal_red/amber/green`, `sign_pole/red/white/blue/green/yellow`, `pole` (used only by `_build_signals`), `_emissive()` helper |
| `scenario_mesh.gd` | `disc()`, `plate()`, `triangle_sign()` — used ONLY by signals/signs |
| `scenario_world.gd` | `scenario_summary()` prints `%d semáforos · %d placas` from stats |
| `tools/validate_scenario.gd` | items 20–23 assert signals ≥4, signs ≥6, 2 PARE, red/green lenses present |
| `tools/measure_performance.gd` | a comment mentioning "semáforos, placas, marcações" |

Lamps are a separate, independent path: `_build_lamps()` → `lamp_specs()`, materials
`lamp_pole`/`lamp_lens`, `LAMP_NO_CAST_SHADOW`, and `scenario_lights.gd` reads
`lamp_specs()`. None of that touches signal/sign code.

## Goals / Non-Goals

**Goals**

- Remove all signal and sign geometry, specs, materials, stats, tests and dead refs.
- Keep lamps, roads, sidewalks, drains, bike lane and lots exactly as they are.

**Non-Goals**

- Changing lamp appearance, count or lighting behavior.
- Adding any replacement furniture.

## Decisions

### D1 — Delete at the source, not hide

Remove `_build_signals()`/`_build_signs()` and their call sites, and delete the spec
functions and materials. Alternatives (visibility flag, empty specs) rejected: they
leave dead geometry/material and stats that still report counts.

### D2 — Remove primitives only if truly unused

`disc`, `plate`, `triangle_sign` are used **only** by signals/signs (verified by
grep). Remove them to avoid dead code. `cylinder` and `box` stay (used by lamps,
walls, houses, etc.).

### D3 — Trim the shared `pole` material

`kit.pole` is referenced only by `_build_signals()` (the lamp uses `lamp_pole`).
Remove `kit.pole` along with the signal code. Keep `lamp_pole`/`lamp_lens`.

### D4 — Tree clearance keeps working

`_near_urban_furniture()` currently checks lamps + signals + signs. Drop the
signal/sign loops; keep the lamp loop (trees still avoid lamp masts).

### D5 — Tests describe the new contract

Replace items 20–23 with: (a) zero signals, (b) zero signs, (c) lamp mesh present,
(d) lamp count equals `lamp_specs().size()`. Keep it honest — assert absence, not
just "still runs".

## Risks / Trade-offs

- **[`scenario_summary()` still formats signal/sign counts]** → update the format
  string and arguments; verify no other caller depends on the old text.
- **[Some HUD/other tool parses the summary string]** → grep for consumers; the
  summary is debug-only text, no parser depends on the exact wording.
- **[`_emissive()` helper becomes unused after removing signal lenses]** → check
  other users; if only signals used it, remove it.
- **[Tree placement changes near old sign/signal spots]** → expected: trees may now
  be allowed where a sign/signal used to be; verify no tree overlaps a lamp and no
  test asserts tree clearance against signs.
- **[Collision count drop]** → removing signal/sign collision boxes lowers
  `collision_boxes`; verify runtime movement tests still pass (no reliance on those
  boxes).

## Migration Plan

Scene rebuild on next run; no persisted state. Rollback = revert the change.

## Open Questions

None affecting specs or tasks. Whether to also delete `_emissive()` is a cleanup
detail resolved by a grep during apply (remove only if unused).
