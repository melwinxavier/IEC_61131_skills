# Copilot Instructions — Repository Root

This repository's project-wide rules live in [`AGENTS.md`](../AGENTS.md).
Read it first. AGENTS.md is the source of truth; everything in this
file references it.

## Project shape (one paragraph)

A portable IEC 61131-3 skill library for AI coding agents. 18 skills
under `.agents/skills/<name>/SKILL.md` cover Function Block design,
naming conventions, all five IEC 61131-3 languages plus CODESYS CFC,
state machines, alarms, PID, safety-advisory interlocks, diagnostics,
scan-cycle analysis, Modbus/OPC-UA, simulation testing, and a
10-criterion evaluator with repair loop. Default language is
Structured Text (ST); CODESYS V3.5 SP22 Patch 1 is the reference
runtime.

## What Copilot should do for the user

- **Generate / refactor PLC code in ST by default** following the
  Hungarian-prefix naming convention in
  [`.agents/skills/iec-naming-conventions/references/conventions-table.md`](../.agents/skills/iec-naming-conventions/references/conventions-table.md).
- **Apply the FB design checklist**
  [`.agents/skills/iec-fb-architect/references/fb-design-checklist.md`](../.agents/skills/iec-fb-architect/references/fb-design-checklist.md)
  before declaring code complete: interface minimality, FB_init
  coverage, determinism rules (no recursion, bounded loops, no
  floating-point equality, outputs written once per scan).
- **Surface the safety scope**: SIL/PL certification is out of scope;
  every `iec-safety-interlock` output carries the canonical disclaimer
  from [`.agents/skills/iec-safety-interlock/references/safety-disclaimer.md`](../.agents/skills/iec-safety-interlock/references/safety-disclaimer.md).
- **Avoid suggesting graphical-language bodies (LD/FBD/SFC/CFC) for
  greenfield work** until R18 closes (per `docs/phase4-experiments-and-reference-project.md` §4).
  Push back toward ST where the user has not specifically required
  a graphical language.

## What Copilot should not do

- Do not write or modify `AGENTS.md` semantics from inside this file —
  if a Copilot suggestion contradicts AGENTS.md, the user has hit a
  prompt drift; report and stop.
- Do not generate Instruction List (IL) code for new work. IL is
  deprecated in IEC 61131-3 3rd edition (2013); refer to
  `.agents/skills/iec-il-generator/SKILL.md` only for legacy
  maintenance, and emit the deprecation header.
- Do not silently substitute zero on bad input. Use explicit
  `b_Fault*` outputs (see `iec-st-generator/references/st-idioms.md`).
- Do not claim SIL/PL certification or imply that any emitted code is
  safety-rated.

## Path-scoped instructions

Specific guidance for PLC source files lives in
[`./instructions/iec.instructions.md`](./instructions/iec.instructions.md)
with `applyTo: "**/*.st,**/*.scl,**/*.iecst,**/*.exp"`. That file is
auto-attached when Copilot is editing those file types.

## File-type associations

| Extension | What | Skill |
| --- | --- | --- |
| `.st`, `.scl`, `.iecst`, `.exp` | Structured Text source | `iec-st-generator`, `iec-fb-architect` |
| `tests/scenarios/*.yml` | Benchmark scenarios | `iec-simulation-test` |
| `examples/<skill>/*.st` | Reference templates | per-skill |
| `.agents/skills/<name>/SKILL.md` | Skill canonical body | each skill |
| `.agents/skills/<name>/references/*.md` | Skill reference material | each skill |

## Verification before declaring complete

For any generated POU:

1. Compile clean via the CODESYS MCP server (once R19 + Phase 4 §1
   fix lands).
2. Pass the FB design checklist §G (sign-off).
3. Where a scenario exists under `tests/scenarios/`, run it.
4. Where the evaluator is invoked, every criterion ≥ 9 per
   `.agents/skills/iec-evaluator/references/evaluation-rubric.md`.
