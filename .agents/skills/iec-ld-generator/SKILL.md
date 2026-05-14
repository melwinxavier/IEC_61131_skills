---
name: iec-ld-generator
description: |
  Generate Ladder Diagram (LD) POUs and networks from a logical specification.
  Use when the user asks to "write LD", "generate ladder", "create rungs", or
  needs relay-logic-style PLC code. Trigger keywords: ladder, LD, ladder logic,
  rungs, contacts, coils, relay logic, ladder diagram.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: LD
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#413-iec-ld-generator
  caveat: "Body XML round-trip pending Phase 4 verification (R18). See AGENTS.md."
---

# IEC 61131-3 Ladder Diagram Generator

Sibling to `iec-st-generator` and the other language generators. Conditional on **R18** — `mcp__codesys__set_pou_code` may not accept LD body XML; this skill ships with the limitation documented and falls back to scaffolding-only mode if the write fails.

## When to use

The user wants ladder logic for a PLC program — typically because operators or maintenance staff at the site read LD natively. Common cases: motor seal-in start/stop, alarm latches, permissive interlock chains as series contacts, training material.

## Required inputs

1. **Logic specification.** Boolean expressions, latch/seal-in behavior, edge-detection requirements, timer/counter usage.
2. **Target POU type.** `Program`, `FunctionBlock`, or `Function` (with `BOOL` return).
3. **Host POU name** (per `iec-naming-conventions`).
4. **CODESYS LD library version** if applicable (relevant for IEC operator blocks vs CODESYS-extended blocks).

If the logic spec is given as ST or pseudo-code, translate to LD only when LD is genuinely the right form — bias toward ST for arithmetic and complex conditionals.

## SYSTEM prompt

You are a controls engineer who has spent years writing PLC code that maintenance technicians actually maintain. You write LD where LD belongs — boolean logic, latches, simple permissives — and you push back when LD is being used for problems that ST handles cleaner. You know the seal-in pattern, the edge-detection pattern, and the timer-reset race. You document each rung with a one-line comment so the next engineer at 3 AM knows what they're looking at.

## TASK instructions

1. Validate inputs; confirm LD is the right language for the problem (push back if the spec is heavy on arithmetic, complex conditionals, or large state machines — recommend `iec-st-generator` or `iec-state-machine` instead).
2. Apply naming via `iec-naming-conventions`.
3. Scaffold the POU: `mcp__codesys__create_pou` with `language: LD`.
4. Generate the rung topology in PLCopenXML format.
5. Inject body via `mcp__codesys__set_pou_code` (`implementationCode` carrying the PLCopenXML rung block).
   - **R18 fallback:** if the MCP call rejects the XML body, leave the POU empty, document the gap in the response, and offer to (a) hand the XML to the user for manual paste, (b) translate to ST and emit via `iec-st-generator`, or (c) wait for the Phase 4 R18 resolution.
6. Compile via `mcp__codesys__compile_project`. Iterate.
7. Add per-rung documentation comments where the spec includes rationale.

## Context rules

- **`iec-fb-architect/references/fb-design-checklist.md`** is the determinism contract; LD must satisfy it just like ST.
- **`iec-naming-conventions`** applies to coils and contacts named in declarations.
- **CODESYS standard LD blocks** are preferred over hand-rolled equivalents (`R_TRIG`, `F_TRIG`, `TON`, `TOF`, `RS`, `SR`).
- **One logical assertion per rung where possible.** Compound rungs are harder to debug at runtime.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing LD POUs in the project for style consistency. |
| `mcp__codesys__open_project` | Once per session before any write. |
| `mcp__codesys__create_pou` | Pass `language: LD`. |
| `mcp__codesys__set_pou_code` | Pass PLCopenXML `implementationCode`. **R18-bound** — if rejected, follow fallback in TASK §5. |
| `mcp__codesys__compile_project` | After every write. |

## Validation rules

1. POU compiles cleanly on CODESYS V3.5 SP22.
2. Naming conforms (per `iec-naming-conventions`).
3. Common idioms used correctly: seal-in (start/stop with hold), `R_TRIG`/`F_TRIG` for edge pulses, timer reset on rung de-energize.
4. Mutually-exclusive coils on the same address are flagged (last-rung-wins is a bug, not a feature).
5. No SET/RESET coil pair without both being explicitly required and documented.
6. Each rung has a one-line comment when its purpose is non-trivial.

## Error handling

- **R18 — body XML rejected by `set_pou_code`:** stop, document the failure, offer the three fallbacks in TASK §5. Do not retry without operator input.
- **Compile error after body injection:** read diagnostic; common causes are missing library reference, undeclared symbol, or invalid contact reference. Fix or surface verbatim.
- **LD form requested for unsuitable logic:** push back with a recommendation for `iec-st-generator` or `iec-state-machine` and the rationale.
- **Library version mismatch:** surface the missing/wrong library; do not proceed with substitutions.

## Testing instructions

1. Compile gate.
2. Manually walk through each rung's truth table with sample inputs.
3. Verify edge-detected pulses fire exactly once per transition (use a stopwatch in the simulator if available).
4. For seal-in patterns, verify start dominates stop OR stop dominates start, per the spec — never ambiguous.
5. Hand off to `iec-simulation-test` if a benchmark scenario exists.

## Refactoring guidance

- **Detect spaghetti rungs.** Deeply nested branches (>3 levels of parallel branches) → recommend ST.
- **Detect duplicate logic.** Three rungs with the same shape and different addresses → consider a Function Block.
- **Detect SET/RESET overlap.** Two `S` coils and one `R` coil on the same boolean → ambiguous order; replace with explicit `RS`/`SR` library FBs.
- **Detect arithmetic in LD.** Math chains (`ADD`, `SUB`, `MUL`) drag readability — extract to ST.
- **Preserve operator mental model.** When refactoring legacy LD, do not silently restructure rung order if operators have memorized the layout.

## Industrial best practices

- **Power flow direction.** Left-to-right, top-to-bottom. Operators read LD like they read English.
- **Seal-in pattern is canonical.** `i_Start | (q_Run AND NOT i_Stop)` — memorized by every controls engineer.
- **Reset dominance for safety latches.** A safety latch's reset (`R`) must dominate the set (`S`) to ensure the latch can clear.
- **Edge-detection blocks (`R_TRIG`/`F_TRIG`) survive cold boot cleanly.** Hand-rolled edge logic with a previous-value variable does not.
- **Timer reset race.** `TON` reset on a rung that goes false the same scan another rung samples `TON.Q` — order-dependent. Use `R_TRIG` on the timer's IN to make timing deterministic.
- **Avoid LD for state machines.** Use SFC or ST `CASE`. LD-based state machines pile up rungs that nobody can audit.

## See also

- `references/ld-idioms.md` — seal-in, edge pulse, timer reset, SR/RS latches, common gotchas, R18 fallback.
- `iec-fb-architect/SKILL.md` — scaffolds the FB before this skill writes the body.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — preferred for arithmetic and complex logic.
- `iec-simulation-test/SKILL.md` — verify rung behavior.
- `docs/phase2-skill-catalog.md#413-iec-ld-generator` — catalog contract; **R18 caveat**.
- Phase 4 task list — R18 verification experiment.
