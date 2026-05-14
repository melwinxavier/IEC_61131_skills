---
applyTo: "**/*.st,**/*.scl,**/*.iecst,**/*.exp"
---

# IEC 61131-3 Source File Instructions

Auto-attached for PLC source files. The project root rules are in
[`AGENTS.md`](../../AGENTS.md). Use this file for the specific
guidance Copilot needs *while editing PLC source*.

## Language

Default: **Structured Text (ST)**. Do not switch to LD/FBD/SFC/CFC/IL
without an explicit user request — the round-trip story for graphical
bodies through the CODESYS MCP server is unverified (R18, see
`docs/phase4-experiments-and-reference-project.md` §4).

## Naming convention (Hungarian-prefix variant)

| Prefix | Use | Example |
| --- | --- | --- |
| `i_` | Physical input | `i_PressureSensor_bar` |
| `q_` | Physical output | `q_PumpRun` |
| `b_` | Boolean (internal) | `b_AlarmAck` |
| `n_` | Integer (counter / index) | `n_RetryCount` |
| `r_` | Real (REAL / LREAL) | `r_Setpoint_degC` |
| `t_` | TIME | `t_DebounceDelay` |
| `s_` | STRING | `s_RecipeName` |
| `dt_` | DT / TOD / DATE | `dt_FaultTimestamp` |
| `arr_` | Array | `arr_RecipeSteps` |
| `p_` | POINTER / REFERENCE | `p_NextStep` |
| `FB_` | Function Block type | `FB_PIDController` |
| `ST_` | STRUCT type | `ST_AlarmRecord` |
| `E_` | ENUM type | `E_PumpState` |
| `IF_` | INTERFACE type | `IF_Resettable` |
| `GVL_` | Global Variable List | `GVL_PlantConfig` |

Engineering-unit suffix is **mandatory** on every physical signal:
`_bar`, `_degC`, `_pct`, `_rpm`, `_m_s`, `_kW`, `_Hz`, `_ms`, etc.
Full table in [`conventions-table.md`](../../.agents/skills/iec-naming-conventions/references/conventions-table.md).

## Determinism rules — every POU

These are non-negotiable for cyclic code:

- **No recursion** (direct or indirect).
- **No unbounded loops.** Every `WHILE`/`REPEAT` has a strictly-decreasing
  variant; every `FOR` upper bound is compile-time-constant or an input
  clamped to a documented maximum.
- **No dynamic memory.** No `__NEW`/`__DELETE`; no vendor-specific
  allocation in cyclic code.
- **No floating-point equality.** Use epsilon: `ABS(r_A - r_B) < 1.0E-6`.
- **No blocking calls in cyclic tasks.** File I/O, network — wrap in
  explicit non-blocking state machines.
- **Outputs written exactly once per scan** in normal flow.
- **`FB_init` covers every first-cycle dependency.** No "default to zero
  and hope" patterns.

Full checklist: [`fb-design-checklist.md`](../../.agents/skills/iec-fb-architect/references/fb-design-checklist.md).

## Header comment template

Every emitted POU:

```iecst
(*
    Purpose:    <one sentence>
    Author:     <name>     | Date: <YYYY-MM-DD>     | Rev: <0.1>
    Invariants: <2–4 key invariants the POU upholds>
    Skill:      <originating skill name> v<version>
*)
```

Skill name + version makes the artefact's lineage auditable — required
for the `agent-compatibility` criterion in the evaluator rubric
(`evaluation-rubric.md` §J).

## ST idioms to use

- **Edge detection:** `R_TRIG` / `F_TRIG` (library FBs). Hand-rolled
  `b_Curr AND NOT b_Prev` is a cold-boot bug waiting to happen.
- **Clamp:** `LIMIT(r_Min, r_Value, r_Max)` for analog; for new
  functions, see `FUN_Clamp_REAL` in
  [`st-idioms.md`](../../.agents/skills/iec-st-generator/references/st-idioms.md).
- **Bounded loops:** `FOR n_i := 1 TO N_MAX DO ...; IF condition_met THEN EXIT; END_IF; END_FOR`.
- **Last-good cache:** on bad input, hold previous value and raise
  `b_DataStale`. Never substitute zero silently.
- **First-scan guard:** initialize in `FB_init` whenever possible;
  `b_FirstScan : BOOL := TRUE` only when `FB_init` is unavailable
  (e.g. inside a Program).

## Anti-patterns to refuse

- Output coil written on multiple rungs / branches without
  `RS`/`SR` explicit (last-rung-wins surprise).
- `S` action qualifier in SFC without a matching `R` (forever-set bug).
- Derivative on error in PID (kicks on setpoint step — use PV).
- PID without anti-windup that hits its output clamp (slow recovery).
- Modbus 32-bit values without explicit word-order config.
- OPC-UA endpoint with security policy `None` in production.

## When you're not sure

- Default to ST. Default to the Hungarian-prefix convention.
- When PID is involved: include anti-windup, bumpless transfer,
  derivative on PV — these are not optional in production.
- When safety is mentioned: emit the canonical disclaimer header from
  [`safety-disclaimer.md`](../../.agents/skills/iec-safety-interlock/references/safety-disclaimer.md).
- When the user wants graphical language but the spec is heavy on
  arithmetic / conditionals: push back toward ST.

## Compile gate

The compile result is part of the deliverable. Surface errors verbatim;
do not paraphrase. After Phase 4 §1 fix lands, this is done via
`mcp__codesys__compile_project`.
