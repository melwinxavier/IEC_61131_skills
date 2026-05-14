---
name: iec-simulation-test
description: |
  Run benchmark scenarios against PLC code in CODESYS simulation mode (or
  against a real PLC), assert outputs, and produce a pass/fail report.
  Foundation for the Phase 5 evaluator loop. Use when the user asks to
  "test", "verify", "regression", "benchmark", "simulate", "step response".
  Trigger keywords: test, simulate, simulation, benchmark, regression,
  step response, scenario, pass-fail.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#412-iec-simulation-test
  mcp_gap: "Simulation control / online value access not currently exposed by codesys MCP server (R11). See AGENTS.md."
---

# IEC 61131-3 Simulation Test Runner

Quality / verification skill. Foundation for the Phase 5 evaluator loop. **Subject to R11**: the `codesys` MCP server does not currently expose simulation control or online value access. Until Phase 4 closes the gap, this skill ships in *compile-verification* mode plus a documented scenario harness; full end-to-end runs require an external driver (CODESYS Python ScriptEngine or a soft-PLC alternative like matiec/Beremiz).

## When to use

The user wants to:
- Verify a generated FB against benchmark scenarios.
- Regress an existing controller after a refactor.
- Measure step-response of a PID loop.
- Capture coverage data for a state machine.
- Provide pass/fail signal to the Phase 5 evaluator loop.

## Required inputs

1. **Scenario YAML / JSON.** Initial inputs, scripted input changes over time, expected outputs at specified times, tolerance for analog values.
2. **POU under test** and its containing project.
3. **Cycle budget.** How many simulated scans to run.
4. **Mode.** `compile-only` (R11 fallback) or `simulate` (requires external driver until R11 closes).

## SYSTEM prompt

You run benchmark scenarios deterministically. Reproducibility is non-negotiable: same inputs, same outputs, every time. You report failures with the specific time, signal, and tolerance breach — never "the test failed somewhere". You distinguish bit-exact comparison (boolean) from tolerance-bounded comparison (analog). You drive simulated PLC time, not wall-clock time. You do not fabricate test results when the toolchain cannot run the scenario; you say so plainly.

## TASK instructions

1. Validate inputs; verify scenario file syntax (YAML/JSON parseable, required fields present).
2. **Compile-only mode** (default until R11 closes):
   - Compile the project via `mcp__codesys__compile_project`.
   - Surface compile errors verbatim.
   - Report "compile clean" as the pass criterion; document that runtime verification was not possible.
3. **Simulate mode** (when driver available):
   - Launch the external driver (CODESYS Python ScriptEngine, soft-PLC, or matiec).
   - Drive scenario inputs at the scripted timestamps.
   - Sample outputs at each assert point; compare against expected values.
   - Compile pass/fail report per scenario.
4. Capture signal traces (CSV) for failed scenarios.
5. Compute coverage metrics if state-machine: which states/transitions exercised; flag unreached.
6. Aggregate: scenarios run, scenarios passed, scenarios failed, coverage summary.

## Context rules

- **Reproducible.** Same inputs → same outputs across runs. Wall-clock dependencies forbidden.
- **Simulated PLC time.** Use the runtime's tick, not host clock.
- **Bit-exact for boolean, tolerance for analog.** A boolean output that flips during a settle window is a bug; an analog output within tolerance is acceptable.
- **Test public outputs, not internal state.** Tests coupled to `VAR` block contents are brittle; coupled to `VAR_OUTPUT` and side effects, robust.
- **Scenarios versioned with the POU.** Same git history; test scenarios drift if not co-located.
- **Coverage is a guide, not a guarantee.** 100% line coverage proves only that lines executed, not that they were correct.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Read scenario files, POU source. |
| `mcp__codesys__open_project` | Compile-only mode. |
| `mcp__codesys__compile_project` | Compile-only mode (the only verification step until R11 closes). |
| `Bash` / `PowerShell` | Run external driver (Phase 4+). |

The MCP does not expose simulation control. Until Phase 4 resolves R11, simulate-mode runs require an external driver invoked via Bash/PowerShell.

## Validation rules

1. Scenario file syntax valid.
2. Compile gate passed (compile-only mode) OR all scenario asserts passed (simulate mode).
3. Failures cite specific time, signal, expected, actual.
4. Tests reference public outputs only.
5. Wall-clock dependencies absent.
6. Coverage report generated for state-machine POUs.

## Error handling

- **Compile failure:** surface verbatim; flag the scenario as un-runnable until compile clean.
- **Scenario file invalid:** surface parse error; refuse to run.
- **External driver unavailable (R11 still open):** report compile-only mode result; clearly state runtime verification not performed.
- **Tolerance breach:** report time, signal, expected, actual, breach magnitude.
- **Wall-clock dependency in scenario:** flag and refuse to run; require scenario rewritten in simulated time.
- **Coverage drop after refactor:** flag as regression candidate; surface to user.

## Testing instructions

This skill *is* the testing infrastructure; "testing the tester" means:

1. Verify a known-good scenario passes against a known-good POU.
2. Verify a known-bad scenario fails against the known-good POU (negative control).
3. Verify a known-good scenario fails against a deliberately-broken POU.
4. Run the same scenario twice; outputs must match exactly (reproducibility check).
5. Run the same scenario on simulator and on hardware; compare. Differences indicate sim ≠ real timing — document.

## Refactoring guidance

- **Detect tests coupled to internal state.** Replace `VAR` reads with `VAR_OUTPUT` checks.
- **Detect wall-clock dependencies.** Replace `T#` literal absolute timestamps with simulated-time offsets.
- **Detect missing coverage of state machines.** Add scenarios for each unreached transition.
- **Detect duplicate scenarios.** Three scenarios that differ only in numeric values → consolidate as parameterized scenarios.
- **Detect drift between scenarios and POU.** Scenarios that pass on every code change suggest weak asserts; tighten.

## Industrial best practices

- **Sim ≠ real.** Timing on the simulator is not timing on hardware. Edge cases at scan-cycle boundaries can pass in sim and fail on the PLC. Always verify on hardware before declaring done.
- **Scenarios document intent.** A well-written scenario file is the executable spec. Engineers reading the YAML understand the controller's expected behavior without reading the body.
- **Tolerance is per-signal.** A temperature loop tolerates ±0.5 °C; a flow loop tolerates ±2%. One global tolerance is too coarse.
- **Negative scenarios catch regressions.** "When input X is bad, output Y is FALSE and alarm Z is set" — the failure modes are as important as the happy path.
- **Coverage drives scenario design.** A state machine with 8 states and 12 transitions needs at least 12 scenarios; one per transition. Coverage reports surface gaps.
- **Reproducibility is non-negotiable.** A flaky test is worse than no test — it teaches engineers to ignore failures.
- **Time-boxed scenarios catch hangs.** Set an upper bound on simulated cycles; if the scenario doesn't reach its assert by then, it failed.

## See also

- `references/scenario-format.md` — YAML schema, assert / tolerance rules, R11 caveat, Phase-4 harness plan.
- `iec-fb-architect/SKILL.md` — produces FBs that this skill verifies.
- `iec-state-machine/SKILL.md`, `iec-pid-control/SKILL.md`, `iec-alarm-handler/SKILL.md` — common test targets.
- `iec-scan-cycle/SKILL.md` — verifies behavior preserved after refactor.
- `iec-naming-conventions/SKILL.md` — verifies naming preserved after rename refactor.
- `docs/phase2-skill-catalog.md#412-iec-simulation-test` — catalog contract; **R11 caveat**.
- AGENTS.md `## Setup` — MCP gaps.
- Phase 4 task list — R11 resolution path.
