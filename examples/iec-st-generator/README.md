# `iec-st-generator` — Runnable Example

Promoted from references-only in Phase 6.

`FB_RampGen.st` is a canonical ST FB illustrating the patterns documented
in [`.agents/skills/iec-st-generator/references/st-idioms.md`](../../.agents/skills/iec-st-generator/references/st-idioms.md):

| Idiom (from `st-idioms.md`) | Where used |
| --- | --- |
| §"Ramp generator with configurable slew rate" | the whole FB body |
| §"Edge detection" (`R_TRIG`) | `fbResetEdge` on `b_Reset` |
| §"Floating-point comparison with epsilon" | `b_AtSetpoint` check |
| §"First-scan guard" / `FB_init` | `FB_RampGen_FB_init.method` |
| §"Explicit fault output instead of silent failure" | `r_RampRate <= 0` handling |

The FB design checklist anchors:

- §A (interface): 5 inputs, 2 outputs, well within the ≤ 12 / ≤ 10 ceilings.
- §B (initialization): `FB_init` seeds first-scan value; `RETAIN` not required.
- §C (determinism): no recursion, no loops, single output write per scan.
- §D (naming): Hungarian-prefix; engineering-unit suffix on `t_Cycle`.
- §E (encapsulation): one responsibility (ramp); no globals.
- §F (failure modes): `r_RampRate <= 0` handled explicitly with a documented
  semantic (jump immediately), not silently.

## Scenario (Phase 6 hand-off)

`tests/scenarios/st_generator_ramp.yml` covers:

- Step `r_Setpoint` from 0 to 100 with `r_RampRate = 50.0` and `t_Cycle = 100 ms`
  → expect `r_Output` to take ~2 s to arrive, monotonic, no overshoot.
- Mid-ramp setpoint reversal → expect direction reversal within 1 scan, no jump.
- `r_RampRate = 0` → expect immediate jump to setpoint.
- `b_Reset` rising edge → expect `r_Output := r_Initial` next scan; ramp resumes.

To be wired once R11 closes.

## Compile expectation

`FB_RampGen.st` is pure ST, no library calls beyond the IEC standard
`R_TRIG`. Should compile clean on CODESYS V3.5 SP22 Patch 1 after the
Phase 4 §1 MCP profile fix lands.

## Evaluator expectation

When the evaluator (`iec-evaluator`) scores this FB against the rubric:

| Criterion | Expected score | Reason |
| --- | --- | --- |
| Correctness | 10 with scenarios; 7 R11-reduced without | First-scan guard, edge-triggered reset, exact arrival |
| Reliability | 10 | All determinism rules satisfied; `FB_init` defined |
| Safety | 9 | Not a safety-critical FB; no SAFETY markers needed |
| Maintainability | 10 | Header + invariants + WHY comments |
| Reusability | 10 | No globals; no magic numbers (epsilon documented) |
| Readability | 10 | Convention followed; engineering-unit suffix present |
| Robustness | 10 | `r_RampRate <= 0` handled; explicit reset |
| Performance | 10 | No anti-patterns |
| Modularity | 10 | One responsibility |
| Agent-compatibility | 10 | Skill tag + version in header; scenario exists |

Verifiable once R11 closes; until then, runs in `score-only` mode with
the Correctness / Robustness confidence reduction.
