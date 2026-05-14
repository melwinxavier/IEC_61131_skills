# FB Design Checklist

Reference material for the `iec-fb-architect` skill. Walk this checklist for every new or refactored FB. Each item is either a pass or a documented exception with rationale.

---

## A. Interface

- [ ] **Purpose statement is one sentence.** Compound purposes ("does X and Y") signal a split.
- [ ] **`VAR_INPUT` count ≤ ~12.** Higher counts are a smell — consolidate into a `ST_*` parameter struct.
- [ ] **`VAR_OUTPUT` count ≤ ~10.** Higher counts indicate the FB is publishing internal state.
- [ ] **`VAR_IN_OUT` is justified.** Use only when the caller's variable must be both read and written via the same memory. Document the aliasing contract.
- [ ] **Every input has a documented type and unit.** No bare `INT counter` — it's `n_RetryCount : INT;` or `n_BatchID : DINT;`.
- [ ] **Every output is single-purpose.** No multiplexed outputs encoding two unrelated states.
- [ ] **No internal-state vars in `VAR_OUTPUT`.** If the value is read by the FB itself across scans, it's a `VAR`, not an output.
- [ ] **Defaults documented.** Each `VAR_INPUT` has either an explicit default value or a comment stating the assumption.
- [ ] **Range and saturation behavior documented for every analog input.** What happens at the extremes is not implicit.
- [ ] **Engineering-unit suffix on every physical signal.** `r_Setpoint_degC`, not `r_Setpoint`.

## B. Initialization

- [ ] **`FB_init` written when needed.** Any `VAR` whose first-scan value is read by logic must be initialized — by `FB_init`, by a `:= default` in declaration, or by an explicit `b_FirstScan` guard in the body.
- [ ] **Retained variables (`VAR RETAIN`) are explicitly intended.** Each `RETAIN` carries a comment justifying the decision.
- [ ] **`PERSISTENT` only with documented intent.** `PERSISTENT` survives cold reboot — explicitly state when a cold-boot value matters versus warm-restart only.
- [ ] **`FB_exit` written if the FB owns external resources** (file handles, sockets, hardware claims). Releases them on FB destruction.
- [ ] **`FB_reinit` written if the FB can be re-initialized at runtime** (rare; document the use case).
- [ ] **Cold-start safety stated.** What is the FB's behavior on cycle 1 after a cold boot? "Safe" means actuators are not jolted, alarms are not falsely cleared, and bath state is not corrupted.

## C. Determinism

- [ ] **No recursion.** Direct or indirect.
- [ ] **No unbounded loops.** Every `WHILE`/`REPEAT` has a strictly-decreasing variant. Every `FOR` upper bound is a compile-time constant or an input parameter clamped to a documented maximum.
- [ ] **No dynamic memory.** No `__NEW` / `__DELETE` (CODESYS). No vendor-specific dynamic allocation in cyclic code.
- [ ] **No floating-point equality.** Use epsilon: `ABS(r_A - r_B) < 0.001`.
- [ ] **No blocking calls in the cyclic task.** File I/O, network, sleeps — non-blocking with explicit state machines.
- [ ] **No relying on undocumented evaluation order.** Boolean expressions with side effects are forbidden.
- [ ] **Outputs written exactly once per scan in normal flow.** Multiple writes to the same output are a code smell (last-wins surprise).
- [ ] **No `GOTO` / `JMP` unless explicitly justified.** Cleanup paths in fault recovery are the only common case.

## D. Naming and documentation

- [ ] **Naming conforms to `iec-naming-conventions`.** Apply Hungarian-prefix variant; engineering-unit suffix on physical signals; `FB_/ST_/E_/IF_` type prefixes.
- [ ] **POU header comment.** `(* Purpose: ... | Author: ... | Date: YYYY-MM-DD | Rev: 0.1 | Invariants: ... *)`
- [ ] **Inline comments for non-obvious WHY.** Hidden constraints, workarounds, safety invariants.
- [ ] **No comments narrating WHAT.** Well-named identifiers carry that load.
- [ ] **Safety-related code marked.** `(* SAFETY: ... *)` on any block whose correctness is safety-critical.

## E. Encapsulation

- [ ] **One responsibility.** If you can describe the FB only with "and", split.
- [ ] **No `VAR_GLOBAL` reads from inside a generic FB.** Library-style FBs take their globals as parameters. Application-level FBs may read globals only when the dependency is explicitly documented.
- [ ] **No `VAR_GLOBAL` writes from inside a generic FB.** Writes go through `VAR_OUTPUT` or a method.
- [ ] **No reaching into the host context.** `THIS^.parent.something` chains break encapsulation; use interfaces or callbacks.
- [ ] **Methods over loose helpers.** Method-attached logic is testable in isolation; free-floating ST functions are not.

## F. Failure modes

- [ ] **Bad input → explicit fault output.** `b_FaultBadInput`, `b_FaultRange`, `b_FaultDualMismatch` — never silently substitute zero.
- [ ] **External resource failure → explicit fault output and last-good cache flag.** `b_CommsLost` + `b_DataStale`.
- [ ] **Saturation → explicit `b_OutputSaturated` if downstream behavior depends on it** (e.g. PID anti-windup).
- [ ] **Recovery path documented.** How does the FB clear a fault? Auto-reset on condition-clear, manual ack, key reset?
- [ ] **No silent output corruption.** Outputs in fault states are either held at last-good (with a stale flag) or driven to a documented safe value (`q_Pump := FALSE`), never garbage.

## G. Testing

- [ ] **Compile gate passed.** Zero errors and zero warnings (or warnings explicitly waived with rationale).
- [ ] **First-scan walk-through done.** Mental simulation of cycle 1 with cold and warm boot.
- [ ] **Worst-case-branch walk-through done.** Mental simulation of every conditional taking its slowest path.
- [ ] **Cold-boot retain walk-through done** if the FB uses `RETAIN` or `PERSISTENT`.
- [ ] **Smoke test executed if `iec-simulation-test` has a relevant scenario.** Otherwise documented gap.

## H. Performance

- [ ] **Scan-cycle impact estimated.** Qualitative is fine for small FBs. For loops or large FBs, hand off to `iec-scan-cycle`.
- [ ] **Library function-block instances are reused, not duplicated.** Don't instantiate `TON` 50 times when 5 will do.
- [ ] **Large array copies happen on edges, not every scan.** Recipe loads, parameter changes — once, on a trigger.
- [ ] **Method calls within cyclic code are bounded.** Virtual dispatch on interfaces has a cost; document if it matters.

## I. Reusability

- [ ] **No project-specific magic numbers in the body.** Configuration via `VAR_INPUT` or `VAR CONSTANT`.
- [ ] **No hard-coded global symbol references.** Pass dependencies as parameters or via interfaces.
- [ ] **Documented platform dependencies.** "Requires CODESYS V3.5 SP22 with `Util` library".

## J. Safety scope

- [ ] **No claim of SIL/PL certification.** Per `AGENTS.md`, this skill is advisory. Safety-critical FBs must additionally pass through a TÜV-approved toolchain.
- [ ] **`(* SAFETY: ... *)` markers present** on any logic the user designates as safety-relevant.
- [ ] **De-energize-to-safe stated** for any FB driving an actuator with a safety dimension.

---

## Sign-off

A new FB is "done" when every item above is either checked or has a documented exception in the POU header comment. Items checked but not actually verified are bugs in waiting.
