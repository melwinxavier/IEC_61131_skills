# Simulation-Test Scenario Format

Reference material for `iec-simulation-test`. YAML schema for scenarios, R11 gap notes, harness plan for Phase 4.

---

## A. Status — R11 caveat

The `codesys` MCP server does not currently expose simulation control or online value access. Until Phase 4 closes **R11**, this skill ships in two modes:

| Mode | Trigger | What runs |
| --- | --- | --- |
| `compile-only` (default) | No external driver available | `mcp__codesys__compile_project` → pass/fail by compile result alone. |
| `simulate` (R11-closed) | External driver (CODESYS Python ScriptEngine, soft-PLC like Beremiz, or matiec) | Drive scenario inputs at scripted timestamps; sample outputs at asserts. |

Scenarios written today are forward-compatible: the same YAML drives both modes. `compile-only` ignores the input/assert sections.

---

## B. Scenario file location

```
tests/
├── scenarios/
│   ├── conveyor_jam_recovery.yml
│   ├── pid_step_response.yml
│   └── batch_reactor_happy_path.yml
└── runners/
    └── codesys_scriptengine_driver.py        (* Phase 4 *)
```

One scenario per file. Filenames lowercase-underscore. Group by POU under test when count exceeds ~15.

---

## C. YAML schema (v0.1)

```yaml
# tests/scenarios/conveyor_jam_recovery.yml
schema_version: "0.1"
scenario:
  name: conveyor_jam_recovery
  description: |
    Jam sensor trips during run; conveyor must stop within 200 ms,
    alarm raised, recoverable on operator reset.
  pou_under_test: FB_ConveyorController
  containing_project: examples/iec-state-machine/project.project
  cycle_time_ms: 10              # host cyclic task period
  max_cycles: 5000               # cap simulated runtime (5000 * 10 ms = 50 s)
  initial_state:
    inputs:
      i_RunRequest: false
      i_JamSensor: false
      i_EmergencyStop: false
      i_OperatorResetEdge: false
    retain:
      # values to preload into RETAIN before scan 1; emulates warm restart
      currentState_retained: Idle
  inputs:
    # ordered by t_ms; values applied at the start of the named scan
    - at_ms: 0
      i_RunRequest: true
    - at_ms: 1000
      i_JamSensor: true
    - at_ms: 5000
      i_OperatorResetEdge: true
    - at_ms: 5010
      i_OperatorResetEdge: false   # one-scan pulse
  asserts:
    - at_ms: 100
      q_ConveyorRun: true
      currentState: Running
    - at_ms: 1200                 # within 200 ms of jam at 1000
      q_ConveyorRun: false
      currentState: Faulted
      b_AlarmJamActive: true
    - at_ms: 5100                 # after operator reset
      currentState: Idle
      b_AlarmJamActive: false
  tolerance:
    # analog comparisons: { signal: tolerance }
    r_BeltSpeed_m_s: 0.05         # ± 0.05 m/s
  coverage:
    # state-machine coverage tracked over the run
    pou: FB_ConveyorController
    state_enum: E_ConveyorState
    expected_states_visited: [Idle, Starting, Running, Faulted]
    expected_transitions_fired:
      - { from: Idle, to: Starting }
      - { from: Starting, to: Running }
      - { from: Running, to: Faulted }
      - { from: Faulted, to: Idle }
```

---

## D. Required vs optional fields

| Field | Required | Notes |
| --- | --- | --- |
| `schema_version` | yes | Bump on breaking changes. |
| `scenario.name` | yes | Lowercase-underscore; matches filename without `.yml`. |
| `scenario.description` | yes | One paragraph, in plain English. The YAML *is* the spec; reviewers read this. |
| `scenario.pou_under_test` | yes | FB or Program name (not file path). |
| `scenario.containing_project` | yes | Path to `.project` file relative to repo root. |
| `scenario.cycle_time_ms` | yes | Host cyclic task period. |
| `scenario.max_cycles` | yes | Upper bound on simulated runtime; a hung POU fails on max. |
| `scenario.initial_state.inputs` | yes | Initial input vector. |
| `scenario.initial_state.retain` | optional | Preload `RETAIN` vars. Emulates warm restart. |
| `scenario.inputs` | yes | Ordered list of `at_ms` events. |
| `scenario.asserts` | yes (simulate mode) | Ordered list of `at_ms` checks. |
| `scenario.tolerance` | optional | Per-signal tolerance for analog comparisons. Default 0 (bit-exact). |
| `scenario.coverage` | optional | State-machine coverage tracking. |

---

## E. Time semantics

- `at_ms` is **simulated PLC time**, not wall-clock.
- Time advances exactly `cycle_time_ms` per scan. A 1000 ms event fires at scan 100 for a 10 ms cycle.
- The runner does not interpolate sub-scan timing. An event at `at_ms: 105` on a 10 ms cycle is applied at scan 11 (next boundary), not exactly at 105 ms.
- One-scan pulses are explicit: declare TRUE at `at_ms: N`, then FALSE at `at_ms: N + cycle_time_ms`.

**Why simulated time, not wall-clock:**
- Reproducible: same scenario file → same trace → same pass/fail every run.
- Independent of runner speed: a slow CI agent does not break asserts.
- Cleanly distinguishes "controller is slow" (cycle budget) from "test is flaky" (timing noise).

---

## F. Assert comparison rules

- **Boolean.** Bit-exact. `b_Foo: true` requires the output to be exactly TRUE at the asserted scan. Tolerance does not apply.
- **Integer.** Bit-exact. Use tolerance only for derived counters where rounding may shift by 1.
- **REAL / LREAL.** Tolerance applies. Default 0 (bit-exact); override per signal in `tolerance`. Comparison: `abs(actual - expected) <= tolerance`.
- **Enum.** Bit-exact, compared by name (e.g. `currentState: Running` matches `E_ConveyorState.Running`).
- **TIME.** Treat as integer milliseconds; tolerance in ms.
- **STRING.** Bit-exact comparison.

---

## G. Failure report format

When an assert fails, the runner emits:

```
[FAIL] scenario: conveyor_jam_recovery
       assert at_ms=1200, scan=120
       signal: q_ConveyorRun
       expected: false
       actual:   true
       tolerance: 0 (boolean — bit-exact)

[trace] dumped to: tests/traces/conveyor_jam_recovery_2026-05-14T15-22-03.csv
```

CSV trace columns: `scan, t_ms, <all_inputs>, <all_outputs>, currentState`. The trace covers the full run, not just the failing assert. Operators load the trace into a spreadsheet or plot tool to investigate.

---

## H. Negative scenarios

Test failure modes explicitly:

```yaml
scenario:
  name: pid_anti_windup_release
  description: |
    Drive PV far below SP for 10 s; verify integral does not exceed
    documented limit. On PV recovery, output releases within 1 s.
  ...
  asserts:
    - at_ms: 9000
      b_OutSaturated: true
      r_Integral: { max: 200.0 }   # range comparison instead of exact value
    - at_ms: 11000
      b_OutSaturated: false
      r_Out: { tolerance: 5.0 }    # within 5% of target after recovery
```

**Range comparison** (`min`, `max`): the actual must fall within `[min, max]`. Useful when the exact value is implementation-dependent (e.g. anti-windup integral cap).

---

## I. Coverage report

For state-machine POUs:

```
Coverage: FB_ConveyorController
  States visited:        4 / 4   (Idle, Starting, Running, Faulted)
  Transitions fired:     5 / 6
    [missing] Starting → Faulted (timeout path)
  Coverage:              5/6 = 83%
```

A missing transition is a **scenario gap**, not necessarily a code bug — but it deserves an extra scenario.

---

## J. Phase-4 harness plan

Until R11 closes, the runner is the `mcp__codesys__compile_project` wrapper.

After R11, the planned harness:

1. **CODESYS Python ScriptEngine** drives the simulator via the engineering interface. Pro: native CODESYS, full fidelity. Con: requires the IDE in the loop.
2. **Soft-PLC alternative (Beremiz, matiec).** Pro: headless, scriptable, CI-friendly. Con: behavioral parity with CODESYS not guaranteed; needs validation per POU.
3. **MCP-server extension** exposing simulator control. Pro: cleanest integration with the rest of the toolchain. Con: requires upstream changes to `@codesys/mcp-toolkit`.

The decision is deferred to Phase 4; scenarios written today work with any of the three paths because the YAML format is runner-agnostic.

---

## K. Versioning and breaking changes

- `schema_version` increments on incompatible changes.
- Renames / removals require a `schema_version` bump and a migration note in the Phase doc.
- Additive changes (new optional fields) do not bump the version.

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — interface and determinism rules (the FB has to be testable in the first place).
- `iec-state-machine/references/state-patterns.md` §I — when SFC vs `CASE`; both forms are testable here.
- `iec-pid-control/references/pid-tuning.md` §G — failure modes that scenarios should catch.
- `docs/phase2-skill-catalog.md` §9 R11 — risk and resolution plan.
- AGENTS.md `## Setup` — current MCP gaps.
