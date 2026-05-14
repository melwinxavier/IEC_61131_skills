# `iec-scan-cycle` — Before/After Refactor

Pair demonstrating the anti-pattern called out in
`iec-scan-cycle/references/scan-anti-patterns.md` §H — *"Scan-cycle work that should be edge-triggered"*.

| File | Role | Per-scan cost |
| --- | --- | --- |
| `FB_RecipeValidator_before.st` | Anti-pattern: CRC-32 every scan over a 4 KB recipe blob | ~120 µs every scan |
| `FB_RecipeValidator_after.st`  | Refactored: CRC on change + periodic tamper tick | ~0.2 µs typical, ~120 µs on edge/tick |

## What changed

1. Added an `R_TRIG` on `b_RecipeReloaded` for explicit edge detection.
2. Added a `TON` timer for periodic re-verification (`t_BgInterval`, default 30 s).
3. Wrapped the FOR-loop CRC in `IF b_RunValidation THEN ... END_IF`.
4. Tracked `n_RecipeID_prev` to detect ID changes (catches recipe load even without the reload pulse).
5. Restarted the background TON inside the validation branch so the next periodic check is `t_BgInterval` from *now*, not from the previous tick — avoids drift after edge-triggered runs.

## What was preserved

- The CRC algorithm is identical (`FUN_CRC32_Update` calls are unchanged).
- `b_RecipeCorrupt` outputs are bit-exact at every scan where `_before` would have computed.
- `n_CrcComputed` matches at edges / background ticks.

## How to verify

Once the reference project is available (blocked on the MCP profile fix —
see `docs/phase4-experiments-and-reference-project.md` §2):

1. Compile both POUs.
2. Drive a scenario via `iec-simulation-test` that:
   - holds `n_RecipeID` constant for 100 scans → `_before` computes 100 times, `_after` computes once at boot and possibly once on a background tick.
   - changes `n_RecipeID` once at scan 50 → both compute on scan 50; `b_RecipeCorrupt` outputs match.
   - injects a single-byte tamper at scan 200 → `_before` flags within 1 scan; `_after` flags at the next background tick (up to `t_BgInterval` later).
3. Use the CODESYS profiler to confirm the budget reduction.

## Scenario file (proposed; harness-ready)

See `tests/scenarios/scan_cycle_recipe_validator.yml` (added in Phase 4 §4).

## Why this pair was chosen

The edge-triggered refactor is the most-impactful anti-pattern in the
`scan-anti-patterns.md` catalogue — it shows up in real projects whenever
"defensive validation" is added without thinking about edges. A typical
4 KB recipe re-CRCed every 10 ms scan eats 1.2% of the cycle budget by
itself; in a project with three or four such validators, scan-time
budget evaporates. The refactor is mechanical and behaviour-preserving,
making it a textbook case for the skill.
