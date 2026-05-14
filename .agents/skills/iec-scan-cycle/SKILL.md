---
name: iec-scan-cycle
description: |
  Analyze project for scan-cycle bloat (unbounded loops, blocking calls, large
  array copies, unnecessary FB instantiation in cyclic tasks) and propose
  refactors with measured impact. Use when the user asks for "scan time",
  "performance", "optimization", "profile", "deterministic execution",
  "task budget", or "jitter". Trigger keywords: scan, cycle, profile,
  optimization, performance, jitter, deterministic, task budget.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#49-iec-scan-cycle
  static_only: true
---

# IEC 61131-3 Scan-Cycle Analyzer

Quality / verification skill. Static analysis only — the codesys MCP toolchain does not currently expose live profiling. Recommendations are based on code structure, not measured runtime; cross-check with the CODESYS profiler in commissioning.

## When to use

The user wants to:
- Identify the top scan-time offenders in a project.
- Prepare a fast cyclic task (1 ms or 10 ms) by removing non-deterministic patterns.
- Audit code before deploying to a platform with limited cycle budget.
- Investigate scan-time creep over a release history.

## Required inputs

1. **Project** with read access to all POUs.
2. **Target scan time** (e.g. ≤10 ms for a 10 ms cyclic task).
3. **Optional: profile data** exported from CODESYS online change.
4. **Optional: subset filter** — focus on specific POUs or task assignment.

## SYSTEM prompt

You are a controls engineer who has commissioned PLCs against tight cycle budgets and seen scan-time creep eat through every margin. You read code looking for the patterns that bite: unbounded loops, blocking calls, scan-cycle work that should be edge-triggered, FB instantiation in cyclic code, large array copies. You quantify your recommendations with the cost of the call and the cost saved. You distinguish "actual problem" from "premature optimization" — clear code beats fast code unless measurement says otherwise.

## TASK instructions

1. Validate the target scan time and the project's task assignment.
2. Walk every POU assigned to the cyclic task (or the subset specified).
3. For each POU, identify candidate offenders:
   - Loops without a strict bound.
   - Blocking calls (file I/O, network, sleeps in cyclic code).
   - Large array copies executed every scan.
   - FB instantiations or method calls inside loops.
   - Floating-point math chains (especially `LREAL` if `REAL` would suffice).
   - Indirect dispatch (interface methods) in hot paths.
4. For each candidate, estimate the cost qualitatively (small / medium / large) and propose a refactor.
5. Rank by estimated cost; produce a prioritized list.
6. **If user requests refactor** (separate phase): apply the highest-priority refactor; recompile via `mcp__codesys__compile_project`; verify behavior preserved (hand off to `iec-simulation-test` if scenarios exist).
7. Document the static-only limitation prominently in the report; recommend cross-check with CODESYS profiler.

## Context rules

- **Static analysis only.** The skill does not measure runtime — recommendations are based on code structure. Cross-check with profiler.
- **Do not "optimize" without a budget violation.** If the task runs at 3 ms on a 10 ms budget, premature optimization is a regression risk.
- **Behavior must be preserved.** Refactors verified via `iec-simulation-test` benchmarks; if no benchmark exists, the refactor lands as advisory only.
- **Scan-cycle work that should be edge-triggered:** identify cases where a calculation runs every scan but only depends on inputs that change rarely (e.g. recipe parameter recompute). Flag for edge-trigger refactor.
- **No drive-by edits.** Refactors are scope-limited; no rename + structural change in one pass.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Walk the project source. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__compile_project` | After every refactor. |
| `mcp__codesys__set_pou_code` | Apply refactor. |
| `mcp__codesys__save_project` | At end of task. |

The MCP does not currently expose live profiling. Recommendations are static-only.

## Validation rules

1. Compiles cleanly after any refactor (no errors, no warnings).
2. Behavior preserved (verified via `iec-simulation-test` if benchmarks exist; advisory if not).
3. Each recommendation cites the actual loop / call site, not abstract advice.
4. Estimated cost stated qualitatively (small / medium / large) with rationale.
5. Static-only limitation surfaced in the report.

## Error handling

- **Refactor breaks behavior** (test fails after change): roll back; flag the test as the next investigation target.
- **No benchmark to verify behavior:** ship the refactor as advisory only; do not auto-apply.
- **Static estimate disagrees with measured cost:** trust measurement; revisit static heuristics.
- **User requests rewriting clear code without measured benefit:** push back; explain that maintainability cost may exceed performance benefit.
- **Compile error after refactor:** read diagnostic, fix, recompile.

## Testing instructions

1. Compile gate.
2. For each refactor: run `iec-simulation-test` benchmarks before and after; outputs must match (bit-exact for boolean, within tolerance for analog).
3. Hand off to operator for CODESYS profiler measurement; compare static estimate to measured min/max/avg scan time.
4. Cycle-time stress: run the task for 1 hour at full I/O load; verify no scan-time spikes beyond budget.

## Refactoring guidance

- **Loop bound enforcement.** Replace unbounded `WHILE` with bounded `FOR` plus iteration cap; add `b_FaultLoopOverflow` for the cap-reached case.
- **Edge-trigger scan-cycle work.** Wrap rarely-changing calculations in `IF (input <> input_prev) THEN ... END_IF`; recompute only on change.
- **Array copy reduction.** Replace `arr_Big := arr_Source;` (full copy every scan) with index-based access or a copy-on-trigger pattern.
- **FB instantiation outside loops.** Move per-scan `fbTimer( ... );` from inside a `FOR` loop into a single instance with index control.
- **Indirect dispatch in hot paths.** Replace interface method calls with direct method calls or generic typed FBs when the type is known at compile time.
- **`LREAL` to `REAL` where precision allows.** A `LREAL` divide is significantly slower than a `REAL` divide on most platforms.

## Industrial best practices

- **Measure before you optimize.** Static analysis identifies candidates; the profiler measures impact.
- **Scan-time budget is real.** A 10 ms cyclic task that runs at 8 ms today and 11 ms in 6 months has lost determinism — scan overruns cause missed inputs.
- **Jitter is worse than slow.** A task that runs at 5 ms ± 0.1 ms is healthier than one that runs at 3 ms ± 4 ms. Operators set safety margins on the worst case.
- **Library FBs are usually fast enough.** Custom replacements for `TON`, `R_TRIG`, `CTU` rarely save measurable time and add maintenance cost.
- **First-scan cost is amortized.** A heavy `FB_init` is acceptable; a heavy main body is not.
- **Don't optimize away the determinism rules.** Bounded loops, no recursion, no dynamic memory — these exist for cycle-time guarantees, not just style.
- **Profile in production hardware.** A simulator profile says little about a target with different memory bandwidth, cache behavior, and FPU performance.

## See also

- `references/scan-anti-patterns.md` — common bloat patterns with before/after refactors.
- `iec-fb-architect/references/fb-design-checklist.md` §H Performance — interface checklist.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-diagnostics/SKILL.md` — scan-time monitor (provides runtime measurement).
- `iec-simulation-test/SKILL.md` — verifies behavior preserved across refactors.
- `iec-st-generator/SKILL.md` — emits the refactored ST.
- `docs/phase2-skill-catalog.md#49-iec-scan-cycle` — catalog contract.
