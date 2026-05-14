# `tests/` — Benchmark Scenarios and Runner

Phase 4 deliverable: the harness that backs `iec-simulation-test`.

## Layout

```
tests/
├── README.md                          ← this file
├── scenarios/                         ← scenario YAMLs per skill / POU
│   ├── conveyor_jam_recovery.yml      ← state-machine
│   ├── pid_step_response.yml          ← PID
│   ├── alarm_isa18_2_lifecycle.yml    ← alarm
│   ├── watchdog_trip.yml              ← diagnostics
│   ├── safety_press_guard.yml         ← safety interlock
│   └── scan_cycle_recipe_validator.yml ← scan-cycle before/after
└── runners/
    ├── scenario_runner.py             ← Python harness (compile-only mode + ScriptEngine driver hooks)
    └── codesys_scriptengine_driver.py ← CODESYS Python ScriptEngine driver (R11 path; stub)
```

## Status (Phase 4 v0.1.0)

| Component | Status |
| --- | --- |
| Scenario YAML schema | ✅ Frozen at v0.1; documented in `.agents/skills/iec-simulation-test/references/scenario-format.md` |
| Six reference scenarios | ✅ Shipped (matching the six shipped ST examples) |
| `scenario_runner.py` — compile-only mode | ✅ Functional (calls `mcp__codesys__compile_project` via stdio-MCP) once MCP profile fix lands |
| `scenario_runner.py` — simulate mode | ⏸ Stub. Drives `codesys_scriptengine_driver.py`. **Blocked on R11.** |
| `codesys_scriptengine_driver.py` | ⏸ Stub. Closes R11 when implemented per Phase 4 §3. |

## How to run (target state after R11 closes)

```pwsh
# compile-only — uses the codesys MCP server
python tests/runners/scenario_runner.py --mode compile-only `
       --project examples/_reference/iec_skills_ref.project `
       --scenario tests/scenarios/conveyor_jam_recovery.yml

# simulate (Phase 4 R11 closure)
python tests/runners/scenario_runner.py --mode simulate `
       --project examples/_reference/iec_skills_ref.project `
       --scenario tests/scenarios/pid_step_response.yml `
       --trace-out traces/pid_step_response_2026-05-14T12-00-00.csv
```

Exit code 0 = pass; 1 = at least one assert failed or compile error.

## How scenarios are written

See `.agents/skills/iec-simulation-test/references/scenario-format.md` —
authoritative spec. Each scenario:

1. Defines initial inputs (and optional `RETAIN` preload for warm-restart tests).
2. Lists time-stamped input changes in **simulated PLC time**, not wall-clock.
3. Lists time-stamped assertions on public outputs.
4. Optionally lists a state-machine coverage expectation.

## R11 caveat (carried from Phase 2 §9)

The `codesys` MCP server does not expose simulation control or
online-value access. Until that closes:

- `compile-only` mode is real and runnable (after the MCP profile fix).
- `simulate` mode requires the operator to drive CODESYS via its
  Python ScriptEngine externally — the `codesys_scriptengine_driver.py`
  stub documents the interface but does not yet implement the calls.

Phase 4 §3 details the harness design. Phase 5 (the evaluator loop)
depends on `simulate` mode working end-to-end.
