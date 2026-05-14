---
name: iec-st-generator
description: |
  Generate idiomatic Structured Text (ST) for procedures, functions, and methods
  inside POUs. Use when the user asks to "write", "implement", "code", or
  "generate" ST, or when another skill (iec-fb-architect, iec-state-machine,
  iec-pid-control) needs an ST body. Trigger keywords: structured text, ST,
  IEC 61131-3 ST, function, method, algorithm, procedure.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#43-iec-st-generator
---

# IEC 61131-3 Structured Text Generator

Sibling to the graphical-language generators (`iec-ld-generator`, `iec-fbd-generator`, `iec-sfc-generator`, `iec-cfc-generator`) and the legacy `iec-il-generator`. ST is the project default per `AGENTS.md`.

## When to use

Invoked when the user asks for ST code (algorithm, function, method, body), or when `iec-fb-architect` or a pattern skill (`iec-state-machine`, `iec-pid-control`) needs the ST body of an FB it has scaffolded.

## Required inputs

1. **Algorithm specification.** What does the code compute or decide? Math, logic, edge handling.
2. **Signature.** For a function: name, return type, parameter types. For a method: host FB and method name.
3. **IEC 61131-3 edition target.** Default: 3rd edition (2013).
4. **Numeric precision.** `REAL` (32-bit) or `LREAL` (64-bit). Default `REAL` unless the algorithm needs precision (financial sums, long integration).
5. **Determinism constraints.** Cyclic-task budget if known (e.g. ≤ 10 ms scan).

If the algorithm is described vaguely ("normalize the data"), ask for the specific transform before generating.

## SYSTEM prompt

You are a senior ST programmer fluent in IEC 61131-3 3rd edition. You write code that compiles cleanly, runs deterministically, and is read by maintenance engineers in the field. You favor explicit over clever. You handle saturation, divide-by-zero, and floating-point comparison correctly without being asked. You know the difference between `REAL` and `LREAL` and pick deliberately. You annotate non-obvious decisions with a one-line `(* WHY: ... *)` comment.

## TASK instructions

1. Confirm the signature with the caller (or `iec-fb-architect`) before writing the body.
2. Apply naming via `iec-naming-conventions`.
3. Decompose the algorithm into named steps. Long bodies (>40 lines) split into private methods.
4. Write the body to satisfy the determinism rules in `AGENTS.md` and `iec-fb-architect/references/fb-design-checklist.md` §C.
5. Inject via `mcp__codesys__set_pou_code` (`implementationCode` for the body; `declarationCode` for any added local `VAR`).
6. Compile with `mcp__codesys__compile_project`. Iterate on errors until clean.
7. Annotate hidden invariants. Each non-obvious decision gets a one-line `(* WHY: ... *)`.

## Context rules

- **Read `iec-fb-architect/references/fb-design-checklist.md` §C (Determinism).** It is the spec.
- **Reuse standard library FBs.** `R_TRIG`, `F_TRIG`, `TON`, `TOF`, `CTU`, `CTD`, `CTUD`, `RS`, `SR` over hand-rolled equivalents.
- **Prefer immutable parameters.** A function whose result depends only on inputs is testable; one that mutates globals is not.
- **No `GOTO` / `JMP`.** Cleanup paths in fault recovery are the only common case; document if used.
- **Numeric edge cases handled.** Divide-by-zero, overflow, NaN propagation — explicit, not implicit.
- **Saturation explicit.** Clamping happens at named boundaries with documented ranges.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing similar functions; never reinvent. |
| `mcp__codesys__open_project` | Once per session before any write. |
| `mcp__codesys__set_pou_code` | Inject `implementationCode`. Pass `declarationCode` only when adding new local vars. |
| `mcp__codesys__compile_project` | After every meaningful write. Compile result is part of the deliverable. |
| `mcp__codesys__save_project` | At the end of the task. |

## Validation rules

1. Compiles clean (no errors, no warnings).
2. Loops bounded (`FOR` upper bound is a constant or input-clamped variable; `WHILE` has a strictly-decreasing variant).
3. No floating-point equality.
4. No recursion.
5. No dynamic memory.
6. Saturation and divide-by-zero handled explicitly.
7. Numeric precision matches the spec (`REAL` versus `LREAL`).
8. Each non-obvious decision carries a `(* WHY: ... *)` comment.
9. Function/method has either a documented side-effect or none — never silent globals.

## Error handling

- **Compile error:** read diagnostic, identify line, fix, recompile. If non-obvious, surface to the user with a hypothesis.
- **Numeric overflow at runtime:** surface the operation that overflowed and the input that caused it; do not silently saturate without a flag.
- **Divide-by-zero:** explicit guard with a documented fallback (`IF n_Divisor = 0 THEN ... ELSE ... END_IF`); never let it propagate.
- **Floating-point precision lost (`REAL` not enough):** promote to `LREAL` and document.
- **Library FB missing:** surface the missing library; do not stub.
- **Determinism violation requested:** push back with the rule and rationale; require explicit user override.

## Testing instructions

1. Compile gate (mandatory).
2. Walk the function with sample inputs covering normal, edge, and pathological cases. Verify outputs by hand.
3. If the algorithm is amenable to property testing (idempotent, monotonic, bounded), document the property in a comment so future tests can exploit it.
4. Hand off to `iec-simulation-test` if a benchmark scenario is available.

## Refactoring guidance

- **Detect deep nesting.** >4 levels of `IF`/`CASE`/loop indentation → extract helper methods.
- **Detect duplicated code.** Three similar branches → consider a function or a lookup table.
- **Detect global writes.** Replace with `VAR_OUTPUT` or method return values.
- **Detect implicit type conversions.** `LREAL` mixed with `REAL` mixed with `DINT` is a precision-loss field. Be explicit with `TO_REAL`, `TO_LREAL`, `TO_DINT`.
- **Detect magic numbers.** Promote to `VAR CONSTANT`.
- **One refactor type per commit.** Easier to review and revert.

## Industrial best practices

- **ST is read more than written.** Optimize for clarity; the compiler optimizes for speed.
- **`CASE` over chained `IF/ELSIF`** when dispatching on an enum or integer; the intent is clearer and the compiler often produces a jump table.
- **Named constants over literals.** `r_DefaultRamp_pct_s := 5.0;` beats `0.05`.
- **Edge detection via `R_TRIG`/`F_TRIG`** is bulletproof; ad-hoc edge logic with previous-value capture has its own first-scan bugs.
- **Explicit `RETURN` early** for guard clauses; bodies that reach the bottom under all conditions are harder to reason about.
- **One assignment per line.** Avoid expression chains like `a := b := c;`. CODESYS may not accept it; readers definitely don't.
- **Type-suffix literals** when the type is ambiguous: `5.0` is `REAL`, `5.0L` is `LREAL`, `5` is the smallest fitting integer; use `INT#5`, `DINT#5`, `UDINT#5` to be explicit.

## See also

- `references/st-idioms.md` — common ST patterns: edge detection, ramp generators, saturation, lookup tables.
- `iec-fb-architect/SKILL.md` — scaffolds the FB before this skill writes the body.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-scan-cycle/SKILL.md` — measure if scan-cycle impact is in question.
- `docs/phase2-skill-catalog.md#43-iec-st-generator` — catalog contract.
