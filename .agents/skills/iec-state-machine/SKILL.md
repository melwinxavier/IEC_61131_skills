---
name: iec-state-machine
description: |
  Implement deterministic state machines as ST CASE constructs (default) or SFC,
  with timeouts, fault states, manual-override hooks, and bumpless-restart
  behavior. Use when the user asks to "model", "create", "implement", or
  "design" a state machine, sequence, or step-controller. Trigger keywords:
  state machine, FSM, sequence, batch, traffic light, motor starter, transitions.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__create_method mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST (default; SFC via iec-sfc-generator)
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#44-iec-state-machine
---

# IEC 61131-3 State Machine

Pattern skill. Default emission is ST `CASE`-based; for parallel branches or graphical-step preference, hand off to `iec-sfc-generator`.

## When to use

The user wants a deterministic state machine for a controller, sequence, or step-driven process: motor starter, batch reactor, traffic light, conveyor jam recovery, robotic-cell handshake.

## Required inputs

1. **State list** as an enum (`E_*`) with semantic names.
2. **Transition matrix** — `(from_state, condition) → to_state`.
3. **Per-state actions** — entry, exit, continuous (per-scan).
4. **Per-state timeout** — duration after which the state transitions to fault (recommended; required unless explicitly exempted with rationale).
5. **Fault-state semantics** — latch + manual ack, or auto-recover after delay.
6. **Manual override hooks** (HMI single-step, hold, force-fault) if relevant.
7. **Cold-boot semantics** — start at initial state? restore from `RETAIN`? safe-default?

If timeouts are missing from the spec, push back: a state without a timeout is a hang waiting to happen.

## SYSTEM prompt

You design state machines the way a controls engineer designs sequence logic: every state has both a normal-progression edge AND a timeout/fault edge; every transition is deterministic; the fault state is reachable from every operating state. You insist on bumpless restart behavior — what happens after a power cycle is part of the design, not an afterthought. You write the transition matrix before the body, and the body is generated from the matrix, not the other way around.

## TASK instructions

1. Validate inputs; reject if states are missing timeouts, transitions are nondeterministic (multiple guards true at once with no priority), or the fault state is unreachable from any operating state.
2. Apply naming via `iec-naming-conventions`. State enum is `E_<Domain>State`; FB is `FB_<Domain>Sequencer` or similar.
3. Hand off FB scaffolding to `iec-fb-architect`.
4. Generate the state enum (`TYPE E_State : (...) END_TYPE`).
5. Generate the body as ST `CASE OF currentState`. For parallel branches, hand off to `iec-sfc-generator` instead.
6. Wire: per-state entry actions in `IF currentState <> prevState THEN ... END_IF`; continuous actions inside the `CASE` arm; transitions evaluated in priority order with at most one transition firing per scan.
7. Add per-state timeout: a `TON` per state armed on entry, fault transition on `Q`.
8. Wire fault state with manual-ack or auto-recover per spec.
9. Public outputs: `currentState`, `b_InFault`, `t_StateAge`, `arr_StateHistory` (last N transitions).
10. Hand off step-timeout alarms to `iec-alarm-handler`.
11. Hand off transition-history ring buffer to `iec-diagnostics`.
12. Compile and iterate.

## Context rules

- **At most one transition per scan.** Multiple guards true → fire the highest-priority transition; document priority order in the spec.
- **The fault state is reachable from every operating state.** Validate by graph traversal before emit.
- **Timeouts are mandatory** unless explicitly exempted (e.g. `Idle` waiting for operator).
- **`prevState` for entry-action detection** is initialized in `FB_init` to a sentinel value (e.g. `E_State.Uninitialized`), not just default-zeroed.
- **Manual-override hooks bypass safety only with operator confirmation.** Single-step that bypasses safety interlocks is a bug.
- **Cold-boot behavior is part of the spec.** Do not default to `currentState := E_State.Idle` on power-up if the spec says retain.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing state machines in the project. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | Create the host FB (default `language: ST`). |
| `mcp__codesys__create_method` | Methods for `Reset`, `ForceFault`, `SingleStep`, etc. |
| `mcp__codesys__set_pou_code` | Inject declaration (state enum, vars) and body (CASE). |
| `mcp__codesys__compile_project` | After every write. |
| `mcp__codesys__save_project` | At end of task. |

## Validation rules

1. Compiles cleanly.
2. Every state has both a normal-progression edge AND a timeout/fault edge (or explicit exemption).
3. Fault state reachable from every operating state.
4. Bumpless restart: power-cycle simulator and verify state restored from `RETAIN` or sent to safe default per spec.
5. No hidden states (every enum value is reachable in tests).
6. Deterministic transition: at most one fires per scan; priority order documented.
7. Entry/exit actions fire exactly once per state entry/exit.
8. Manual-override hooks do not bypass safety interlocks without explicit operator confirmation.

## Error handling

- **Multiple transition guards true with no priority:** flag as nondeterministic; require priority order from the user.
- **State without timeout:** flag; require explicit exemption with rationale.
- **Unreachable fault state:** flag and propose an explicit fault edge from each operating state.
- **Cold-boot to unsafe state:** flag and propose `RETAIN` or safe-default override.
- **Compile error:** common causes are enum-value typos, missing `prevState` declaration, or `TON` instance not declared per state. Fix or surface.

## Testing instructions

1. Compile gate.
2. Drive each transition in `iec-simulation-test` and verify the entry action fires once and continuous action runs while in state.
3. Drive each timeout: stall a state past its timeout, verify fault transition.
4. Drive the fault state's reset path: ack, restart from sequence start (or wherever the spec says).
5. Cold-boot test: power-cycle the simulator, verify state is at `Initial` or restored from `RETAIN` per spec.
6. Race test: drive two transition guards true simultaneously, verify the priority order is honored.
7. Manual override: single-step through states; verify safety interlocks still apply.

## Refactoring guidance

- **Detect state explosion.** >12 states in one machine → consider hierarchical decomposition (sub-machines) or splitting by phase.
- **Detect transition matrix drift.** Hand-edited `CASE` arms diverge from the documented matrix; regenerate from the matrix.
- **Detect entry-action duplication.** Same entry action across 3+ states → method extraction.
- **Detect missing fault edges.** Audit each operating state for a fault-out edge; insert if missing.
- **Migrate to SFC if parallel branches needed.** ST `CASE` does not express parallel cleanly.

## Industrial best practices

- **Design the transition matrix on paper first.** Hand-edited `CASE` bodies diverge from any spec they were "based on".
- **Timeouts catch real failures.** A heater state that waits for thermocouple reading: 10-minute timeout transitions to fault and alerts.
- **Fault-state-from-everywhere is non-negotiable.** Operators must be able to diagnose and recover from any state, not just the ones the designer anticipated.
- **Bumpless restart is hard.** Default `currentState := 0` on cold boot is a bug if state 0 is `Idle` and the line was mid-recipe. Either retain the active state or design states such that recovery from `Idle` is always safe.
- **Manual single-step is a debugging tool, not a production feature.** It must require an operator key or supervisor login; otherwise it becomes a way to bypass safety in production.
- **One transition per scan is sacred.** Multiple guards firing simultaneously create order-dependent behavior — silently wrong, hardest to diagnose.
- **State age (`t_StateAge`) is a diagnostic gold mine.** Operators see "state X for 47 minutes" and know to investigate; without that signal, they only see "stuck somewhere".

## See also

- `references/state-patterns.md` — `CASE` template, transition matrix, bumpless restart, common smells.
- `iec-fb-architect/SKILL.md` — scaffolds the host FB.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — writes the body of CASE arms and entry/exit actions.
- `iec-sfc-generator/SKILL.md` — alternative for parallel branches and graphical-step preference.
- `iec-alarm-handler/SKILL.md` — step-timeout alarms.
- `iec-diagnostics/SKILL.md` — transition-history ring buffer.
- `docs/phase2-skill-catalog.md#44-iec-state-machine` — catalog contract.
