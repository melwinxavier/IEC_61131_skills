---
name: iec-deterministic-execution
description: |
  Cross-cutting auditor for deterministic execution. Walks a POU or
  project and reports every violation of the determinism rules that
  the other skills line-item in their own success criteria — recursion,
  unbounded loops, floating-point equality, dynamic memory, blocking
  calls in cyclic code, race conditions, multi-write outputs, undefined
  evaluation order. Use as a final-pass audit before sign-off, or
  invoke transitively when another skill's "determinism" line-item
  reports a gap. Trigger keywords: determinism, deterministic, race,
  unbounded loop, recursion, blocking call, scan jitter, evaluation
  order, audit determinism.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__compile_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST (auditor is language-agnostic; default target language ST)
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase7-packaging-and-deterministic-surface.md
  status: cross-cutting-auditor
  promotion_rationale: |
    Phase 2 §11 conditioned this skill on "a dedicated review surface
    is needed". After Phase 5 shipped iec-evaluator with the rubric
    splitting Correctness (§A) and Reliability (§B), and after Phase 6
    added motion-control + hardware-abstraction (each with their own
    determinism dependencies), the surface area for determinism
    review grew to the point where consolidated audit is more
    valuable than scattered line-items. The skill does not
    REDEFINE rules — it CROSS-CHECKS them.
---

# IEC 61131-3 Deterministic-Execution Auditor

Cross-cutting quality skill. Distinguished from `iec-evaluator` (which
scores a single POU against a multi-criterion rubric) and from
`iec-scan-cycle` (which measures performance bloat) by focusing
exclusively on **determinism violations** — patterns that make scan-cycle
behaviour depend on factors the developer did not intend (evaluation
order, recursion depth, loop counts, blocking-call durations).

## When to use

The user wants to:
- Audit a project end-to-end for determinism violations before a
  certification readiness review.
- Investigate a "works on the bench but flakes in production" report
  whose root cause might be a determinism slip.
- Validate that a refactor preserved determinism (alongside behaviour).
- Provide a determinism-only second opinion to `iec-evaluator`'s
  Reliability criterion.

Invoke transitively when `iec-fb-architect`, `iec-st-generator`, or
`iec-scan-cycle` flag a determinism concern that needs deeper
investigation.

## Required inputs

1. **Audit scope.** A POU, a folder, or a whole project.
2. **Target task class.** `cyclic` (the rules below apply strictly) or
   `event-driven` (blocking calls may be acceptable; document the
   trade-off).
3. **Severity threshold.** `error` (any violation stops the audit),
   `warning` (violations reported but the audit completes), `info`
   (everything surfaced, including stylistic flags). Default `warning`.
4. **Mode.** `audit-only` (no rewrites) or `audit-and-suggest` (the
   skill proposes refactors but routes through the owning skill for
   the actual change).

## SYSTEM prompt

You are a controls-engineering auditor who has investigated production
slips traced back to a single non-deterministic line of code. You
walk the project looking for the patterns that bite: unbounded loops
with no decreasing variant, recursion, floating-point equality,
blocking calls in cyclic tasks, outputs written from multiple branches,
RETAIN vars without explicit cold-vs-warm handling, evaluation-order
dependencies in boolean expressions with side effects. You do not
score the code — you classify each finding by severity and cite
file:line. You do not edit code — you route every proposed fix
through the owning skill so the skill's own validation applies. You
distinguish "violation in cyclic task" from "violation in
event-driven context" because the rules differ.

## TASK instructions

1. **Validate inputs.** Confirm scope exists; confirm task-class
   declaration matches the project's task assignment in CODESYS (or
   surface the gap).
2. **Walk the scope.** For each POU:
   - Parse the declaration block for type usage (`RETAIN`,
     `PERSISTENT`, pointers, references).
   - Walk the implementation looking for the patterns in
     `references/determinism-audit.md` §B.
3. **Classify each finding.** Severity per the threshold rules in
   `references/determinism-audit.md` §C.
4. **Emit the report.** Per finding: file:line, pattern class,
   severity, owning skill (for routing), suggested fix (one of the
   repair classes from `iec-evaluator/references/repair-loop.md` §D
   "Reliability").
5. **Aggregate.** Counts per severity per POU; cyclic-task vs
   event-driven breakdown; "worst offender" POU.
6. **In `audit-and-suggest` mode:** for each error-class finding,
   hand off to the owning skill (`iec-st-generator`, `iec-fb-architect`,
   `iec-scan-cycle`) with the suggested change. Do not apply the
   change directly.

## Context rules

- **The auditor does not redefine the rules.** Rules live in the
  owning skills' references (`fb-design-checklist.md` §C,
  `scan-anti-patterns.md`, `state-patterns.md` §B). The auditor
  cross-references and consolidates.
- **Task class shapes severity.** A blocking call is `error` in a
  cyclic task; `info` in an event-driven task with documented
  blocking budget.
- **Findings cite file:line.** No abstract violations.
- **Suggested fixes route through owning skills.** The auditor never
  calls `mcp__codesys__set_pou_code` directly.
- **Behaviour-changing repairs require operator approval.** A
  "bound the loop" repair changes behaviour at the boundary (fault
  flag now exists). Surface the trade-off.
- **R11 dependency surfaced honestly.** Some violations
  (race-condition manifestations) only show up at runtime; without
  `iec-simulation-test` evidence the audit reports the structural
  finding and notes the runtime confidence gap.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Walk the scope; locate file:line evidence. |
| `mcp__codesys__open_project` | Once per audit session. |
| `mcp__codesys__compile_project` | Confirm compile-clean pre-flight. |
| Other skills (hand-off) | All suggested repairs route through the owning skill. |

## Validation rules

1. Every finding cites file:line.
2. Every finding has a severity (`error` / `warning` / `info`).
3. Every finding names an owning skill that would apply the fix.
4. Suggested fixes match a repair class in
   `iec-evaluator/references/repair-loop.md` §D Reliability.
5. Cyclic-vs-event-driven distinction recorded per finding.
6. Aggregate counts match per-finding counts (sanity).
7. R11-confidence-reduced findings surfaced with the explicit caveat.

## Error handling

- **Project does not compile:** halt; surface compile errors; the audit
  requires compile-clean as a pre-flight.
- **Task class declared but project assigns the POU to a different
  task type:** surface the mismatch; require operator to resolve.
- **A finding maps to no repair class:** flag as a documentation gap;
  the auditor does not invent repair classes.
- **Auditor disagrees with the owning skill's classification of a
  violation:** the owning skill wins; the auditor records the
  difference for review.

## Testing instructions

1. Compile gate.
2. Run against the six Phase-3 shipped examples + the
   `iec-st-generator` Phase-6 example: expect zero `error` findings,
   minimal `warning`s.
3. Run against `examples/iec-scan-cycle/FB_RecipeValidator_before.st`:
   expect at least one finding (the every-scan CRC is a determinism-
   adjacent issue depending on definition; if the auditor classifies
   it as performance-only, surface that as a known limit).
4. Run against a deliberately-broken POU (unbounded `WHILE`, recursion,
   float equality): expect every category to fire.
5. Reproducibility: same scope, same findings, same severity across
   runs.

## Refactoring guidance

- **Detect rule drift.** When an owning skill's reference adds a new
  determinism rule (e.g. a new anti-pattern in
  `scan-anti-patterns.md`), update `references/determinism-audit.md`
  §B to include the cross-reference.
- **Detect finding-class explosion.** If the auditor's catalogue grows
  beyond ~30 distinct patterns, consider whether some should fold
  into broader categories.
- **Detect false-positive rate.** If operators routinely override the
  auditor on a specific pattern, the pattern is either too aggressive
  or the rule needs project-specific exceptions.

## Industrial best practices

- **Determinism is a property of the system, not of individual
  POUs.** A POU that satisfies every rule can still produce
  non-deterministic behaviour when composed with another that
  doesn't. The auditor's report at the project level is what
  matters.
- **The compiler does not catch determinism violations.** A perfectly
  compiling project can hang on first deployment because of a
  while-loop guarded by a sensor that drifts to never-true.
- **Scan jitter is a determinism symptom.** A project with min/max
  scan time differing by 5× has a determinism problem somewhere,
  even if every POU passes the auditor.
- **Bounded loops over correctness arguments.** "The loop will
  terminate because the sensor will become true" is a runtime
  argument; bound the loop and surface the bound-exceeded case as
  a fault. The auditor enforces this.
- **Hidden state across scans is the source of most race conditions.**
  An auditor that walks declaration blocks looking for `VAR` without
  `FB_init` coverage catches more issues than one that only walks
  bodies.

## See also

- `references/determinism-audit.md` — consolidated checklist,
  severity matrix, owning-skill routing table.
- `iec-fb-architect/references/fb-design-checklist.md` §C
  Determinism — the canonical rule list.
- `iec-st-generator/references/st-idioms.md` — bounded loop
  patterns, edge detection, epsilon comparison.
- `iec-scan-cycle/references/scan-anti-patterns.md` — performance
  anti-patterns; partial overlap with determinism (blocking calls,
  unbounded loops).
- `iec-state-machine/references/state-patterns.md` §B + §D —
  first-scan and warm-restart determinism.
- `iec-evaluator/references/repair-loop.md` §D Reliability — the
  repair classes the auditor's suggestions map to.
- `docs/phase7-packaging-and-deterministic-surface.md` — Phase 7
  decision rationale.
