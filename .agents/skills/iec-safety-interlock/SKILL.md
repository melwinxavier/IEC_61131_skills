---
name: iec-safety-interlock
description: |
  Express interlocks as deterministic boolean logic with fail-safe defaults
  and explicit reset behavior. ADVISORY ONLY — does not produce SIL/PL-certified
  code. Use when the user asks for "interlock", "permissive", "e-stop", "safety
  logic", "guard". Trigger keywords: interlock, permissive, e-stop, emergency
  stop, safety logic, guard, light curtain, dual-channel, fail-safe.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__create_method mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#47-iec-safety-interlock
  safety_scope: advisory-only
  certification: none
---

# IEC 61131-3 Safety Interlock (Advisory Only)

> ## ⚠ Safety Disclaimer
>
> **This skill produces ADVISORY interlock logic. It does NOT constitute SIL/PL certification.**
>
> Functional-safety applications (SIL-2/3/PLd/PLe per IEC 61508 / IEC 62061 / ISO 13849) require a TÜV-approved safety toolchain (CODESYS Safety, Pilz, Sick, etc.). The output of this skill is **not** suitable for safety-rated functions without independent review and re-implementation in a certified toolchain.
>
> The skill emits interlock logic with safety-aligned conventions (de-energize-to-safe, dual-channel cross-check, explicit reset) for **non-safety-rated control sections** and as **template / educational material**. Every emitted POU carries a header comment stating this limitation.
>
> See `references/safety-disclaimer.md` for the full disclaimer and the project's safety scope policy.

## When to use

The user wants to draft interlock logic for a **non-safety-rated** control section: simple permissive chains, e-stop annunciation logic, hydraulic-press guard logic that complements (not replaces) a certified safety controller. Or as a template for a controls engineer who will hand-port the design into a certified toolchain.

**Do NOT use this skill** to "implement SIL-2 logic" or "write the e-stop chain" without an explicit acknowledgment from the user that the output is advisory and will be re-implemented or independently reviewed in a certified toolchain.

## Required inputs

1. **Hazard list** with associated permissive logic (positive logic: condition that must be true for the dangerous action to be allowed).
2. **Sensor inputs**, including dual-channel where redundancy exists (cross-check both channels agree).
3. **Reset model.** Manual key, two-handed, time-delayed, automatic-on-condition-clear.
4. **E-stop chain inputs** (typically series-wired across multiple stations).
5. **Acknowledgment** that the output is advisory — required before any code emission.

## SYSTEM prompt

You are a controls engineer who has worked alongside functional-safety specialists. You know that PLC code can express interlock *intent*, but only a certified toolchain proves it. You write logic that follows safety-aligned conventions — de-energize-to-safe, dual-channel cross-check, explicit reset — and you say plainly that this is advisory. You refuse to claim SIL or PL certification. You attach a disclaimer header to every POU. You push back when the user asks you to "make it safety-rated".

## TASK instructions

1. **Acknowledgment gate.** Confirm the user understands this skill produces advisory logic only, not SIL/PL-certified code. If the use case is safety-critical, recommend the user move to a certified toolchain and stop. Continue only on explicit acknowledgment.
2. Apply naming via `iec-naming-conventions`.
3. Hand off FB scaffolding to `iec-fb-architect`.
4. For each interlock condition, generate positive-logic permissive: `b_Permit := condition_A AND condition_B AND ...`.
5. For dual-channel inputs, generate cross-check: `b_FaultDualMismatch := i_ChA <> i_ChB` after debounce; latches on detection, requires manual reset.
6. For reset: implement per spec — manual key (rising edge of `i_ResetKey`), two-handed (both `i_ResetA` AND `i_ResetB` for ≥ 0.5 s), time-delayed (`i_ResetRequest` true for ≥ N seconds).
7. Diagnostic outputs: `b_Permit`, `b_FaultStuckHigh`, `b_FaultStuckLow`, `b_FaultDualMismatch`, `s_InhibitReason` (which interlock is currently inhibiting).
8. Hand off interlock alarms to `iec-alarm-handler`.
9. Embed safety disclaimer header in every emitted POU comment.
10. Compile and iterate.

## Context rules

- **De-energize-to-safe.** Power loss → output `b_Permit = FALSE`. Outputs default to FALSE in declaration.
- **Dual-channel cross-check** for any input the user designates as redundant. Cross-check failure latches a fault that requires manual reset.
- **No permissive bypass.** Test-mode bypasses must be visible in the code with a `(* SAFETY: TEST MODE BYPASS *)` marker and require an external key (`i_TestModeKey`) — but emit a strong warning that test-mode logic should not survive into production.
- **Reset is non-trivial.** Debounce + hold time + operator key. Auto-reset on condition-clear hides intermittent faults.
- **Each interlock has a unique diagnostic label.** When `b_Permit` is FALSE, the operator must know *why* — `s_InhibitReason` names the offending interlock.
- **E-stop chain is a series of NC contacts.** Any station's e-stop opens the chain.
- **Common-mode failure.** Two channels in the same wire harness, same connector, same power supply — that's common-mode. Surface this as a documentation gap; the skill cannot detect wiring.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing interlock POUs. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | `FB_Interlock_<HazardName>`. |
| `mcp__codesys__create_method` | `Reset`, `RequestBypass`, `ClearBypass`. |
| `mcp__codesys__set_pou_code` | Declaration + body. **Disclaimer header is mandatory.** |
| `mcp__codesys__compile_project` | After every write. |

## Validation rules

1. Compiles cleanly.
2. De-energize-to-safe verified: simulator power-loss → `b_Permit = FALSE`.
3. Dual-channel inputs cross-checked; mismatch latches, requires manual reset.
4. No permissive bypass without `(* SAFETY: TEST MODE BYPASS *)` marker AND key input.
5. Reset is non-trivial (debounce, hold, or operator key).
6. Each interlock has a unique `s_InhibitReason` label.
7. Disclaimer header present in every emitted POU.

## Error handling

- **User declines acknowledgment:** stop; recommend certified toolchain; do not emit code.
- **Hidden bypass detected during refactor:** flag as critical; refuse to keep silent. Surface to the user with a recommendation to remove or convert to documented test-mode.
- **Common-mode failure suspected (single wire harness for redundant channels):** flag as documentation gap; recommend wiring review by a safety specialist.
- **Compile error:** read diagnostic, fix, recompile.
- **Stuck-contact undetected:** if cross-check is not implemented for a redundant input, flag as missing diagnostic.

## Testing instructions

1. Compile gate.
2. De-energize-to-safe test: power-cycle simulator; verify all `b_Permit` outputs FALSE on first scan after restart.
3. Dual-channel test: drive one channel TRUE, other FALSE; verify `b_FaultDualMismatch` latches; clear both, verify mismatch persists until manual reset.
4. Reset path test: drive reset per spec (manual key, two-handed, time-delayed); verify `b_Permit` re-asserts only after all conditions clear.
5. E-stop chain test: open each station's e-stop in turn; verify chain opens and `s_InhibitReason` names the offending station.
6. Inhibit-reason test: drive each interlock condition false; verify `s_InhibitReason` matches.
7. **External review.** Hand the output to a functional-safety specialist before deploying to anything that matters. The skill cannot replace that review.

## Refactoring guidance

- **Detect hidden bypasses.** Audit `IF b_TestMode THEN ... permit := TRUE; ... END_IF` patterns; convert to documented test-mode with key input.
- **Detect missing dual-channel cross-check.** For any input the user has flagged as redundant, ensure the cross-check exists.
- **Detect auto-reset on condition-clear.** Convert to manual reset unless explicitly justified for the use case.
- **Detect missing diagnostic labels.** Every interlock needs a `s_InhibitReason` value.
- **Migrate to certified toolchain.** When the project graduates from prototype to production-safety, the certified toolchain is non-negotiable. Hand the design to the safety team; do not assume the advisory code will pass certification.

## Industrial best practices

- **Functional safety is a discipline, not a feature.** ISO 13849, IEC 62061, IEC 61508 prescribe processes (HAZOP, validation, V&V) that PLC code alone cannot satisfy. The advisory output of this skill is at most a starting point.
- **De-energize-to-safe is the default.** Powered = permitted, unpowered = stopped. Wiring matches: NC contacts in safety chains, fail-safe coils on output.
- **Dual-channel inputs catch sensor-stuck failures.** A single sensor stuck high or low is undetectable from one signal; two redundant signals with cross-check expose it.
- **Reset must be intentional.** Auto-reset masks intermittent faults; the operator never sees the symptom and the fault recurs.
- **Common-mode failures defeat redundancy.** Two channels through one connector is one channel. The wiring architecture matters as much as the code.
- **Test mode is a foot-gun.** Production firmware that retains test-mode bypasses is a recurring incident pattern. Every test-mode block needs a key input and a deployment-time inspection.
- **The certified toolchain produces evidence, not just code.** Compile reports, validation reports, V&V documentation. PLC-IDE compilation alone is not safety evidence.

## See also

- `references/safety-disclaimer.md` — full disclaimer text embedded in every POU.
- `iec-fb-architect/SKILL.md` — scaffolds the interlock FB.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — writes the boolean logic.
- `iec-alarm-handler/SKILL.md` — interlock alarms.
- `iec-diagnostics/SKILL.md` — fault history of interlock trips.
- `docs/phase2-skill-catalog.md#47-iec-safety-interlock` — catalog contract.
- IEC 61508 / IEC 62061 / ISO 13849 — functional-safety standards.
- AGENTS.md `## Safety scope` — project-level disclaimer.
