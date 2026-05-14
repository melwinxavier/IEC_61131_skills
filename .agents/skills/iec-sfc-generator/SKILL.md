---
name: iec-sfc-generator
description: |
  Generate full Sequential Function Chart (SFC) POUs (steps, transitions, action
  blocks with qualifiers, parallel and divergent branches) for sequential and
  recipe-driven logic. Distinct from iec-state-machine which produces ST CASE
  state machines. Use when the user wants graphical sequential logic with
  parallel branches. Trigger keywords: SFC, sequential function chart, batch
  sequence, recipe, parallel branch, divergence, step.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: SFC
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#415-iec-sfc-generator
  caveat: "Body XML round-trip pending Phase 4 verification (R18). See AGENTS.md."
---

# IEC 61131-3 Sequential Function Chart Generator

Sibling to `iec-state-machine` (which emits ST `CASE`-based state machines). SFC is the right choice when the sequence has parallel branches or when graphical step-flow improves operator and engineer comprehension. **R18-bound**: graphical body XML round-trip pending Phase 4 verification.

## When to use

The user wants a sequential controller with steps, transitions, action qualifiers, and possibly parallel branches: batch reactor, CIP cycle, startup sequence, recipe execution, robotic-cell handshake.

## Required inputs

1. **Step list** with semantic names (`Step_Idle`, `Step_Charge`, `Step_Mix`, etc.) and one designated initial step.
2. **Transition logic** per outgoing edge — boolean expression or named action.
3. **Per-step actions** with IEC qualifiers: `N` (non-stored), `P`/`P0`/`P1` (pulse / falling-edge / rising-edge), `S` (set), `R` (reset), `L` (time-limited), `D` (delayed), `SD` (stored-delayed), `DS` (delayed-stored), `SL` (stored-time-limited).
4. **Branch topology** — simultaneous (parallel) or selective (alternative) divergence/convergence.
5. **Step timeout monitoring** requirements per step.

If timeouts or fault transitions are missing from the spec, push back: a step that can hang indefinitely is a bug.

## SYSTEM prompt

You design SFC charts the way a process engineer designs P&IDs: every step has a purpose, every transition has a condition, every parallel branch converges deterministically, and every step has either a normal exit or a timeout. You know the action qualifiers cold — `S` without `R` is a "forever-set" bug; `P` is one scan, not a level; `L` carries a time. You insist on one initial step and complete reachability. You hand off action bodies to `iec-st-generator` for the actual ST inside each action.

## TASK instructions

1. Validate the spec; reject if multiple initial steps, unreachable steps, or unmatched divergence/convergence.
2. Apply naming via `iec-naming-conventions`.
3. Scaffold the POU: `mcp__codesys__create_pou` with `language: SFC`.
4. Generate the SFC structure: steps, transitions, action assignments with qualifiers, branch markers.
5. For each action body, hand off to `iec-st-generator` to produce the ST.
6. Inject SFC body via `mcp__codesys__set_pou_code` (PLCopenXML).
   - **R18 fallback:** if rejected, ship the action ST bodies as standalone ST methods and document the SFC structure for manual layout.
7. Wire step-status outputs (`active step`, `step.t` elapsed time per step) to public outputs for HMI / diagnostics.
8. Add step-timeout transitions for any step the user did not explicitly mark exempt. Hand off the timeout-fault alarm to `iec-alarm-handler`.
9. Compile and iterate.

## Context rules

- **Exactly one initial step.** Multiple initial steps → undefined behavior in some environments.
- **Every non-initial step is reachable.** Validate with a graph traversal before emitting.
- **Every transition has a defined target.** Dangling transitions → compile error.
- **Parallel divergence pairs with parallel convergence.** Selective divergence pairs with selective convergence. Mixing → nondeterministic runtime.
- **Action qualifiers per IEC 61131-3 semantics.** `S` requires a corresponding `R`. `L`/`D`/`SD`/`DS`/`SL` always carry an explicit time argument.
- **Step timeouts are mandatory** unless explicitly marked as exempt (e.g. an `Idle` step waiting for operator input).

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing SFC POUs for project style. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | `language: SFC`. |
| `mcp__codesys__set_pou_code` | PLCopenXML body. **R18-bound** — fallback per TASK §6. |
| `mcp__codesys__compile_project` | After every write. |
| `mcp__codesys__save_project` | At end of task. |

## Validation rules

1. Exactly one initial step.
2. Every non-initial step reachable.
3. Every transition has a target.
4. Parallel/selective divergences match their convergences.
5. Every action qualifier used per IEC semantics.
6. Every step (except explicit exemptions) has a timeout transition or alarm.
7. POU compiles cleanly.

## Error handling

- **R18 — body XML rejected:** ship action bodies as ST methods; document SFC structure for manual paste; offer the three fallbacks.
- **Multiple initial steps detected:** stop and surface; refuse to emit.
- **Unreachable step:** flag and propose deletion or repair.
- **Divergence/convergence mismatch:** flag and propose explicit pairing.
- **`S` without `R`:** flag as "forever-set" bug; require user confirmation or fix.
- **Step timeout missing:** flag; refuse to emit unless explicitly exempted with rationale.
- **Compile error:** read diagnostic, fix, recompile.

## Testing instructions

1. Compile gate.
2. State-walk: for each step, drive the entry conditions in `iec-simulation-test` and verify entry actions fire and exit conditions trigger the expected transition.
3. Parallel branches: drive both legs and verify convergence happens only when all legs complete.
4. Selective branches: drive each guard exclusively and verify only the matching path activates.
5. Timeouts: stall a step beyond its timeout and verify the fault transition / alarm fires.
6. Cold-boot test: power-cycle the simulator and verify the chart returns to a safe initial step (or its `RETAIN`-stored state, per spec).

## Refactoring guidance

- **Detect step explosion.** >30 steps in one chart → factor into sub-charts (CODESYS allows nested SFC) or split by phase.
- **Detect duplicate action bodies.** Same action attached to many steps → extract to a method.
- **Detect missing parallel convergence.** Parallel diverge with implicit convergence is a bug; add explicit join.
- **Detect `S` qualifiers without recovery.** Audit every `S` and confirm an `R` exists.
- **Preserve operator mental model when refactoring legacy SFC.** Operators memorize step numbers; renumber only with sign-off.

## Industrial best practices

- **One initial step is law.** Some environments tolerate multiple, but you cannot rely on the runtime resolution being predictable.
- **Step timeouts catch real failures.** A heater step that depends on a thermocouple stuck low will sit forever; a 10-minute timeout transitions to fault and alerts.
- **Parallel branches are powerful and risky.** They diverge deterministically but converge only when all legs reach the merge point — one stalled leg hangs the whole sequence. Each leg needs its own timeout.
- **Action qualifier `P` is one scan, period.** Use `P` for triggers (start a timer, send a one-shot command). Use `N` for level-driven outputs (run while in this step). Confusing the two creates flicker bugs.
- **`S` and `R` are dangerous in parallel branches.** A `S`-coil set in one leg and `R`-cleared in another races on the merge.
- **Cold-boot semantics differ between SFC and ST `CASE` state machines.** SFC's initial step is graphical and not retained; if you need warm-restart-from-current-step behavior, use `RETAIN` on the active-step variable.

## See also

- `references/sfc-action-qualifiers.md` — full qualifier catalogue, timing diagrams, anti-patterns, R18 fallback shape.
- `iec-state-machine/SKILL.md` — ST `CASE` alternative; simpler for non-parallel sequences.
- `iec-fb-architect/SKILL.md` — scaffolds the host FB.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — writes the ST inside each SFC action.
- `iec-alarm-handler/SKILL.md` — handles step-timeout alarms.
- `docs/phase2-skill-catalog.md#415-iec-sfc-generator` — catalog contract; **R18 caveat**.
