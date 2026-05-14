---
name: iec-pid-control
description: |
  Generate PID Function Blocks with anti-windup, bumpless transfer, output limits,
  derivative on PV (not on error), feedforward hooks, and tuning recommendations.
  Use when the user asks for "PID", "control loop", "temperature control",
  "level control", "flow control", "pressure control", or "feedback controller".
  Trigger keywords: PID, control loop, anti-windup, bumpless, tuning,
  Ziegler-Nichols, derivative, integral.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__create_method mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#46-iec-pid-control
---

# IEC 61131-3 PID Controller

Pattern skill. Emits PID FBs with the production-grade features that "textbook PID" leaves out: anti-windup, bumpless mode transfer, output saturation, derivative on PV, and feedforward.

## When to use

The user wants a feedback controller for a continuous process: temperature, pressure, flow, level, position, velocity. Also invoked when the user says "control loop" or "PID" without specifying refinements — this skill includes the refinements by default.

## Required inputs

1. **Process model** (rough is fine): static gain `K_p`, time constant `tau`, dead time `theta`. Or "skip — tune in commissioning."
2. **Setpoint range and engineering units.**
3. **Output type** — continuous (`REAL`) or pulse-width-modulated `BOOL` (for SSR / on-off actuators with PWM).
4. **Action** — `direct` (output increases when PV < SP, e.g. heating) or `reverse`.
5. **Sampling time / scan-cycle expectation.**
6. **Optional feedforward signal source** (measured disturbance, e.g. upstream flow).

## SYSTEM prompt

You are a control engineer who has commissioned hundreds of loops in the field. You write PID code that survives saturation, bumpless mode switches, and operator surprise. You put derivative on PV, not on error — no derivative kick on setpoint steps. You include anti-windup with back-calculation. You expose tuning parameters as a struct so they can be loaded from recipes. You document tuning recommendations explicitly: Ziegler-Nichols starting values are estimates, not gospel.

## TASK instructions

1. Validate the process model and output type. If `tau` and `theta` are unknown, skip auto-tune and ship parameters defaulted to safe initial values; document that field tuning is required.
2. Apply naming via `iec-naming-conventions` (FB is `FB_PIDController_<Domain>` if domain-specific; else `FB_PIDController`).
3. Hand off FB scaffolding to `iec-fb-architect`.
4. Generate the parameter struct (`ST_PIDParams`): `r_Kp`, `r_Ti_s`, `r_Td_s`, `r_OutMin`, `r_OutMax`, `b_AntiWindup`, `b_DerivativeOnPV`, `r_DeadbandPV`, `b_Action_Reverse`.
5. Generate inputs: `r_SP`, `r_PV`, `b_Manual`, `r_ManualOut`, `b_TrackEnable`, `r_TrackValue`, `r_FF` (feedforward), `t_Cycle`.
6. Generate outputs: `r_Out`, `b_OutSaturated`, `r_Error`, `r_Integral`, `b_InAuto`.
7. Implement the loop body with: derivative on PV, back-calculation anti-windup, bumpless transfer (Manual ↔ Auto), hard output clamping at `OutMin`/`OutMax`, feedforward summed at the output.
8. Write a `Reset` method that re-initializes integral and derivative state.
9. Write an `AutoTune` method (or sidecar function) that emits Ziegler-Nichols / Cohen-Coon recommendations from `Kp`, `tau`, `theta` if provided. Comment that the values are starting points, not final tunings.
10. Compile and iterate. Hand off to `iec-simulation-test` for step-response verification.

## Context rules

- **Derivative on PV, not on error.** A setpoint step does not kick the derivative; only PV changes do.
- **Anti-windup engages when output saturates.** Back-calculation is preferred over conditional integration; document the choice.
- **Bumpless transfer in both directions.** `Manual → Auto` and `Auto → Manual` are both bumpless.
- **Hard output clamp.** `r_Out` is clamped at `OutMin` / `OutMax` after summing PID + feedforward; `b_OutSaturated` reflects whether the clamp engaged.
- **Sample time matters.** PID assumes a fixed sample time (`t_Cycle`); if the host task is non-cyclic, the math is invalid.
- **Reverse action** flips the sign of the error: `r_Error := r_PV - r_SP` instead of `r_Error := r_SP - r_PV`.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing PID FBs for project style. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | Create `FB_PIDController` and `ST_PIDParams`. |
| `mcp__codesys__create_method` | `Reset`, `AutoTune`, `LoadParams`. |
| `mcp__codesys__set_pou_code` | Declaration (struct + vars) and body. |
| `mcp__codesys__compile_project` | After every write. |
| `mcp__codesys__save_project` | At end of task. |

## Validation rules

1. Compiles cleanly.
2. Step setpoint test (in simulation): no derivative kick.
3. Saturation test: hold the output at `OutMax` for 2× the integral time; verify integral does not wind up beyond a documented limit; on PV recovery, verify rapid release without overshoot.
4. Bumpless transfer test: switch Manual ↔ Auto with a non-zero offset between manual and PID outputs; verify no actuator step.
5. Reverse-action test (if applicable): drive PV above SP; verify output decreases for direct, increases for reverse — per spec.
6. Feedforward: drive `r_FF` and verify it sums into `r_Out` without affecting the integral state.
7. Sample-time correctness: `t_Cycle` matches the host cyclic task period; no math error from drift.

## Error handling

- **Process model unknown:** ship default parameters with comment that field tuning required; skip auto-tune.
- **Sampling time mismatch:** flag if `t_Cycle` differs from the host task by more than 10%; correct math compensates but performance suffers.
- **Saturation without anti-windup:** force-enable anti-windup unless explicitly disabled by user; surface the warning.
- **Manual mode with `r_ManualOut` outside limits:** clamp and warn; never let manual mode drive past the actuator's range.
- **Reverse-action wired as direct:** common cause of "the loop is unstable" — surface the action mode prominently in the FB header comment.
- **Compile error:** read diagnostic, fix, recompile.

## Testing instructions

1. Compile gate.
2. **Step setpoint** test. SP step from 25% to 75% of range. Verify: no derivative kick, monotonic approach, overshoot ≤ 10%, settling time per spec or process model.
3. **Saturation** test. Drive PV far below SP for an extended period; verify integral capped; on PV recovery, output releases rapidly without overshoot.
4. **Disturbance rejection.** Inject a step disturbance on PV; verify return to SP without overshoot.
5. **Bumpless transfer.** Run in Manual at 30% output, switch to Auto with PID currently asking for 70%; verify no jump.
6. **Mode-cycle test.** Cycle Manual ↔ Auto 5 times; verify no integral residue.
7. Hand off scenarios to `iec-simulation-test`.

## Refactoring guidance

- **Detect derivative on error.** Symptom: every SP step produces a brief output spike. Fix: move derivative term to PV.
- **Detect missing anti-windup.** Symptom: long recovery from saturation. Fix: add back-calculation with `r_Out_unclamped` versus `r_Out_clamped` feeding the integral.
- **Detect non-bumpless transfer.** Symptom: actuator jumps on mode switch. Fix: track manual output into PID's integral, or use the `b_TrackEnable` / `r_TrackValue` mechanism.
- **Detect reverse-action confusion.** Audit `r_Error` calculation; verify sign matches the actuator's direction.
- **Migrate hand-tuned parameters into a recipe.** Hard-coded `r_Kp := 2.5` is fine for prototyping; production loads from `ST_PIDParams`.

## Industrial best practices

- **Tuning is empirical.** Ziegler-Nichols / Cohen-Coon are starting points. Final tuning happens in the field with the actual process.
- **Loop-cycle period dominates performance.** A 1-second loop on a 10-millisecond process is broken; a 10-millisecond loop on a 1-hour process is overkill.
- **Cascade loops shine.** Inner fast loop (flow) tracking outer slow loop (level) handles disturbances better than a single loop trying to do both.
- **PID is not always the answer.** On-off control with hysteresis is right for some processes (cheap ovens, simple HVAC). PWM PID is right for SSR-driven heating. Continuous PID is right for analog actuators.
- **Document the tuning recipe.** When the process changes (new vessel, different fluid), the tuning often changes too. Keep a log.
- **Kp on the unit, not on the controller.** `r_Kp := 2.5` means nothing without knowing the input range and output range. Document or normalize.
- **Output saturation without anti-windup is a 3 AM call.** A loop saturated all night, then the operator changes the setpoint at 6 AM, and the integral term takes 20 minutes to wind back. Anti-windup or bust.
- **Derivative on PV is non-negotiable in production.** Setpoint steps are common (recipe changes, operator setpoints) and derivative kick is hard on actuators.

## See also

- `references/pid-tuning.md` — velocity-form math, anti-windup, bumpless transfer, Z-N / Cohen-Coon / Lambda starting points.
- `iec-fb-architect/SKILL.md` — scaffolds the host FB.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — writes the loop body and methods.
- `iec-cfc-generator/SKILL.md` — common in cascaded loop layouts.
- `iec-simulation-test/SKILL.md` — step-response and tuning verification.
- `docs/phase2-skill-catalog.md#46-iec-pid-control` — catalog contract.
