# Phase 5 — Evaluator Loop

> Status: **Phase 5 v0.1.0 — design complete; execution gated on R11 (simulate-mode runner) and on the Phase-4 MCP profile fix.** The 18th skill (`iec-evaluator`) and its two reference docs ship in this phase; the end-to-end loop becomes runnable when `iec-simulation-test` runs scenarios for real.
> Date: 2026-05-14
> Predecessor: `docs/phase4-experiments-and-reference-project.md`
> Successor: Phase 6 — tool-specific shims + deferred skills.

---

## 1. Scope of Phase 5

Per AGENTS.md `## Testing` §"Phase 5 evaluator":

> The (forthcoming) `iec-evaluator` skill scores generated FBs 0–10
> across correctness, reliability, safety, maintainability, reusability,
> readability, robustness, performance, modularity, and agent-compatibility.
> Repair loop: generate → test → evaluate → improve → re-test, until ≥ 9/10.

Phase 5 ships:

1. `iec-evaluator/SKILL.md` — the 18th skill, contract-complete.
2. `iec-evaluator/references/evaluation-rubric.md` — 10 criteria with 0–10 anchors per criterion + weights + override traceability.
3. `iec-evaluator/references/repair-loop.md` — generate → test → evaluate → improve → re-test algorithm + repair-class catalogue + ledger format.
4. This status doc.

Phase 5 does NOT ship the **runnable** repair loop — that depends on:

- R11 closure (so `iec-simulation-test` can produce real test evidence,
  not compile-only).
- The MCP profile fix from Phase 4 §1.
- A reference project to evaluate against (Phase 4 §5).

When those land, the evaluator runs end-to-end; the design in this phase
does not change.

---

## 2. Deliverables shipped (Phase 5 v0.1.0)

### 2.1 The 18th skill: `iec-evaluator`

`.agents/skills/iec-evaluator/SKILL.md` shipped, conforming to the
agentskills.io spec used by the other 17 skills:

| Section | Status |
| --- | --- |
| Frontmatter (`name`, `description`, `allowed-tools`, `metadata`) | ✅ |
| When to use | ✅ |
| Required inputs (5 items) | ✅ |
| SYSTEM prompt | ✅ |
| TASK instructions (6 numbered steps) | ✅ |
| Context rules (7 rules including R11 acknowledgment) | ✅ |
| Tool usage strategy | ✅ |
| Validation rules (7 rules) | ✅ |
| Error handling (6 paths) | ✅ |
| Testing instructions (testing the tester) | ✅ |
| Refactoring guidance | ✅ |
| Industrial best practices | ✅ |
| See also (links rubric + repair loop + dependent skills) | ✅ |

Frontmatter declares `threshold: 9.0` and `depends_on_runtime: [iec-simulation-test (gated on R11)]`.

### 2.2 The rubric

`evaluation-rubric.md` — 10 criteria, each with a 0–10 anchor table and
the rationale connecting it to prior phase artefacts:

| Criterion | Weight | Anchors trace to |
| --- | --- | --- |
| Correctness | 1.5 | `iec-simulation-test` scenario results |
| Reliability | 1.5 | `iec-fb-architect/fb-design-checklist.md` §B + §C |
| Safety | 2.0 | `iec-safety-interlock/references/safety-disclaimer.md` |
| Maintainability | 1.2 | Header comments, method length, WHY comments |
| Reusability | 1.0 | `iec-fb-architect/fb-design-checklist.md` §I |
| Readability | 1.2 | `iec-naming-conventions/references/conventions-table.md` |
| Robustness | 1.5 | Negative scenarios, fault outputs, last-good caches |
| Performance | 1.0 | `iec-scan-cycle/references/scan-anti-patterns.md` |
| Modularity | 1.0 | `iec-fb-architect/fb-design-checklist.md` §A + §E |
| Agent-compatibility | 1.0 | Header tags, scenario presence, link discipline |

Pass criterion: **every criterion ≥ 9 AND weighted mean ≥ 9**. The "every"
rule prevents one criterion hot-spot hiding another's cold-spot.

R11 confidence reduction is built into Correctness (capped at 7 without
scenarios) and Robustness (same cap). Operators must accept the cap
explicitly; the evaluator does not paper it over.

Override mechanism (§L of rubric) supports lowering threshold per POU
with mandatory operator credentials, reason, and sunset date. Sunset is
enforced (no silent permanent overrides).

### 2.3 The repair loop

`repair-loop.md` — generate → test → evaluate → improve → re-test
algorithm with:

- Full pseudocode (`§B`).
- Five stop conditions (`§C`): `PASS_THRESHOLD_MET`, `STOP_BUDGET_EXHAUSTED`,
  `STOP_REGRESSION_DETECTED`, `STOP_REPAIR_CLASS_EXHAUSTED`, `FAIL_COMPILE`.
- **Repair-class catalogue (§D)** — a structured mapping from each rubric
  criterion to the concrete change patterns that raise it, with each class
  pointing at the **owning skill** that implements the change. The
  evaluator never edits code directly — it delegates to the matching
  skill so the skill's own validation rules apply.
- Behaviour preservation as a one-way ratchet (§G): a repair may turn
  failing scenarios into passing ones, never the reverse.
- Tie-breaking and determinism rules (§F) so the loop is reproducible
  across runs.
- Ledger format (§I) — JSON, per-iteration entries, stored under
  `tests/.evaluator-runs/<timestamp>-<pou>.json`.

Total repair classes documented: **30 classes across 10 criteria**, all
mapped to the prior 17 skills (no orphaned classes — every action has
a skill that owns it).

---

## 3. What did not ship and why

| Item | Reason | Resolution |
| --- | --- | --- |
| Runnable repair loop against the six shipped examples | R11 open → no runtime test evidence; rubric Correctness/Robustness fall to `n/a-confidence-reduced`. | Wire when R11 closes (Phase 4 §3). |
| `tests/runners/evaluator_runner.py` | Depends on `tests/runners/scenario_runner.py` simulate mode (which is itself a stub). | Build after R11 closes. |
| `tests/.evaluator-history.json` seed | Created on first real run; gitignored. | Populates organically. |
| First evaluator run against `FB_PIDController` | Depends on reference project compiling (Phase 4 §1 fix). | Run after the MCP fix lands. |
| Evaluator subagent wrapper (OpenCode `mode: subagent`) | Phase 6 per Phase 2 §10. | Phase 6. |

---

## 4. How the evaluator threads through the existing 17 skills

The skill catalog from Phase 2 §4 implicitly assumed each skill enforced
its own success criteria. The evaluator promotes those criteria to a
unified rubric that:

- **Reads** the existing references — no anchor invents a rule that the
  existing references don't already imply.
- **Delegates** every repair to the skill that owns it — so the
  `iec-pid-control` skill's validation logic kicks in when the evaluator
  applies an `add-saturation-flag` change.
- **Surfaces conflicts** when one criterion's repair degrades another.
  The evaluator does not silently optimise one dimension at another's
  expense.

This means the evaluator is **additive, not authoritative**: it scores
and orchestrates, it does not redefine any skill's contract. Phase 2's
17-skill catalog still holds; the evaluator is the orchestration layer
above it.

---

## 5. Risks specific to Phase 5

R1–R21 carry over. New risks discovered designing the evaluator:

| # | Risk | Likelihood | Mitigation |
| --- | --- | --- | --- |
| R22 | Score-inflation under deadline pressure (operator rounds 7s up to 9s). | Medium | Anchors publicly documented in `evaluation-rubric.md`; audit trail in ledger; override mechanism with mandatory sunset surfaces threshold-lowering instead of hiding it. |
| R23 | Repair loop oscillates between two classes (raises criterion A, drops criterion B; the next iteration raises B, drops A). | Medium | Loop demands the **next iteration's score on every criterion ≥ previous iteration's score** — if any criterion drops, the change is rejected as a "no-improvement" regression. |
| R24 | History file (`.evaluator-history.json`) drifts across forks of the same project. | Low | Gitignored by default; merge strategy is "concatenate then dedupe by (POU, class, timestamp)" — documented in `repair-loop.md` §E. |
| R25 | Behaviour-preservation check assumes scenarios are exhaustive; a repair could break an un-tested case while passing every scenario. | Medium | Scenario coverage is itself a rubric criterion (Correctness §A); insufficient coverage caps Correctness at 8 even when all written scenarios pass. |
| R26 | Operator pressure to add a new repair class that violates a skill's contract. | Low | Each class lists an **owning skill**; the skill's validation rules block the contract violation. The evaluator cannot apply a change a skill would reject. |

---

## 6. Validation evidence for what shipped

| Criterion | Verification |
| --- | --- |
| Skill conforms to agentskills.io spec | Same frontmatter shape as the 17 prior skills; `name`, `description`, `allowed-tools`, `metadata` populated; body sections present in the same order. |
| Rubric criteria match AGENTS.md statement | Names match the AGENTS.md `## Testing` paragraph verbatim. |
| Weights produce sensible aggregates on edge cases | A 10/10 POU sums to 10.0; a 9/9 POU sums to 9.0; a 10-everywhere-but-6-on-Safety POU sums to 9.38 and fails the "every criterion ≥ 9" rule. (Manually computed: `(10·1.5 + 10·1.5 + 6·2.0 + 10·1.2 + 10·1.0 + 10·1.2 + 10·1.5 + 10·1.0 + 10·1.0 + 10·1.0) / 12.9 = 121.0/12.9 ≈ 9.38`.) |
| Repair classes cover every criterion | Each of the 10 criteria has ≥ 3 repair classes; each class names an owning skill. |
| Owning skills exist | Every repair class points at a skill in the Phase 2 catalog (cross-checked: `iec-st-generator`, `iec-fb-architect`, `iec-pid-control`, `iec-state-machine`, `iec-safety-interlock`, `iec-simulation-test`, `iec-scan-cycle`, `iec-naming-conventions`). |
| R11 dependency surfaced honestly | Confidence reduction stated in SKILL.md, rubric (Correctness §A + Robustness §G), and repair-loop docs. |

---

## 7. Hand-off to Phase 6

Phase 6 picks up the remaining catalogue:

1. Cursor `.cursor/rules/*.mdc` per-skill shims (Phase 2 §10).
2. GitHub Copilot `.github/instructions/iec.instructions.md` + root `.github/copilot-instructions.md`.
3. OpenCode subagent-mode wrapper for `iec-evaluator` with `permission: { edit: deny, bash: deny }` so the scoring run is read-only (Phase 2 §10).
4. Promote `iec-st-generator` from references-only to a runnable example.
5. Add `iec-motion-control` skill (Phase 2 §11 deferred).
6. Add `iec-hardware-abstraction` skill (Phase 2 §11 deferred).

Phase 6 is mostly tool-shim plumbing plus the two deferred skills.
None of it blocks on the Phase-4 MCP fix in the same way Phase 5
end-to-end does; the shims are documentation, the deferred skills
follow the same agentskills.io pattern as the 18 existing.

Phase 7 (the final phase per Phase 2 §11) ships `iec-library-packaging`
and decides whether `iec-deterministic-execution` warrants a standalone
review surface.

---

## 8. Phase 5 conclusion

Phase 5 ships the design that makes the project's quality story
complete: a rubric anchored to the prior 17 skills, a repair loop that
delegates back to those skills, and a ledger format that makes audits
straightforward. The 18th skill (`iec-evaluator`) follows the same spec
as the prior 17 and depends only on `iec-simulation-test` for runtime
evidence.

The runnable form of the loop waits on R11 + the Phase-4 MCP fix; the
design does not. When R11 closes, the evaluator is ready to score the
six shipped examples without further design changes.

**Status: Phase 5 v0.1.0 — design complete and ready to execute when
R11 closes. Phase 6 unblocked (no dependencies on Phase 5 execution).**
