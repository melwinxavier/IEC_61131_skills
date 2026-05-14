# Repair Loop — Reference

Authoritative algorithm for `iec-evaluator`'s `repair` mode. Drives a
generate → test → evaluate → improve → re-test cycle until the rubric
threshold is met, the budget is exhausted, or a regression makes further
repair counter-productive.

---

## A. Loop signature

```
INPUTS:
    pou             — POU under evaluation (path + project)
    scenarios       — list of scenario YAMLs covering the POU
    threshold       — per-criterion floor (default 9.0)
    budget_iters    — max repair iterations (default 5)
    budget_wall     — max wall-clock time (default 30 min)

OUTPUT:
    final_scorecard — score per criterion at termination
    ledger          — chronological list of (iteration, repair_class, before_score, after_score, scenario_results)
    decision        — one of:
                       PASS_THRESHOLD_MET
                       STOP_BUDGET_EXHAUSTED
                       STOP_REGRESSION_DETECTED
                       STOP_REPAIR_CLASS_EXHAUSTED
                       FAIL_COMPILE
```

---

## B. Pseudocode

```
function repair_loop(pou, scenarios, threshold, budget_iters, budget_wall):
    ledger = []
    iter = 0
    t_start = now()

    # Pre-flight: must compile clean
    if not compile_clean(pou.project):
        return ledger, FAIL_COMPILE

    scenario_results_prev = run_scenarios(pou, scenarios)  # may be compile-only under R11
    scorecard_prev = score(pou, scenario_results_prev)

    while iter < budget_iters and (now() - t_start) < budget_wall:
        if passes(scorecard_prev, threshold):
            return scorecard_prev, ledger, PASS_THRESHOLD_MET

        target_criterion = lowest_scoring(scorecard_prev)
        repair_class    = pick_repair_class(pou, target_criterion, ledger)
        if repair_class is None:
            return scorecard_prev, ledger, STOP_REPAIR_CLASS_EXHAUSTED

        # Apply the repair via the matching skill — evaluator never edits directly
        pou_after = apply_repair(pou, repair_class)

        if not compile_clean(pou_after.project):
            rollback(pou_after)
            ledger.append(iter, repair_class, scorecard_prev, None, "compile_failed")
            mark_class_inapplicable(repair_class, pou)
            iter += 1
            continue

        scenario_results_after = run_scenarios(pou_after, scenarios)

        # Behaviour preservation: never accept a repair that loses scenarios.
        if regressed(scenario_results_prev, scenario_results_after):
            rollback(pou_after)
            ledger.append(iter, repair_class, scorecard_prev, None, "regression")
            mark_class_inapplicable(repair_class, pou)
            iter += 1
            continue

        scorecard_after = score(pou_after, scenario_results_after)

        # If the score went down or sideways on the target criterion, the
        # class is wrong for this POU; do not accept.
        if scorecard_after[target_criterion] <= scorecard_prev[target_criterion]:
            rollback(pou_after)
            ledger.append(iter, repair_class, scorecard_prev, scorecard_after, "no_improvement")
            mark_class_inapplicable(repair_class, pou)
            iter += 1
            continue

        # Accept the change.
        commit(pou_after)
        ledger.append(iter, repair_class, scorecard_prev, scorecard_after, "accepted")
        scorecard_prev = scorecard_after
        scenario_results_prev = scenario_results_after
        iter += 1

    if passes(scorecard_prev, threshold):
        return scorecard_prev, ledger, PASS_THRESHOLD_MET
    return scorecard_prev, ledger, STOP_BUDGET_EXHAUSTED
```

---

## C. Stop conditions in detail

| Condition | When | Operator follow-up |
| --- | --- | --- |
| `PASS_THRESHOLD_MET` | Every criterion ≥ threshold AND weighted mean ≥ threshold. | Commit; record the final scorecard in the POU header comment. |
| `STOP_BUDGET_EXHAUSTED` | `iter == budget_iters` or `(now() - t_start) >= budget_wall`. | Review the ledger; either extend the budget with rationale, accept the lower score with an override (`evaluation-rubric.md` §L), or hand the POU back to the originating skill for redesign. |
| `STOP_REGRESSION_DETECTED` | A repair caused scenarios to regress AND no other repair-class is applicable. | Investigate: usually a sign the POU's tests are too tight or the repair class is wrong; never silently relax tests. |
| `STOP_REPAIR_CLASS_EXHAUSTED` | Every repair class for every below-threshold criterion has been tried and marked inapplicable. | Human review; the POU likely needs a redesign rather than a patch. |
| `FAIL_COMPILE` | Pre-flight compile failed; we do not score un-compiling POUs. | Compile errors first, then re-invoke the loop. |

---

## D. Repair classes (per criterion)

Each class corresponds to a specific change pattern. The evaluator picks
the highest-value class that has not been marked inapplicable for the
POU in the current loop.

### Correctness (§A of rubric)

| Class | Action | Owning skill |
| --- | --- | --- |
| `add-missing-scenario` | Add a scenario for an untested input/edge. | `iec-simulation-test` |
| `fix-output-sign` | Flip a misdirected output / error term. | `iec-st-generator` |
| `fix-state-transition` | Repair a missing or wrong transition guard. | `iec-state-machine` |
| `fix-pid-direction` | Flip direct/reverse PID action where wired backward. | `iec-pid-control` |

### Reliability (§B)

| Class | Action | Owning skill |
| --- | --- | --- |
| `bound-loop` | Replace unbounded `WHILE` with bounded `FOR` + fault flag. | `iec-st-generator` |
| `add-fb-init` | Initialize first-cycle vars in `FB_init`. | `iec-fb-architect` |
| `replace-fp-equality` | Replace `r_A = r_B` with epsilon comparison. | `iec-st-generator` |
| `explicit-retain-init` | Document warm-vs-cold restart behaviour for a `RETAIN` var. | `iec-fb-architect` |

### Safety (§C)

| Class | Action | Owning skill |
| --- | --- | --- |
| `add-de-energize-to-safe` | Make output FALSE on power loss / fault. | `iec-safety-interlock` |
| `add-dual-channel-crosscheck` | Add channel-A vs channel-B comparison + mismatch latch. | `iec-safety-interlock` |
| `convert-auto-to-manual-reset` | Replace auto-reset with operator-edge reset. | `iec-safety-interlock` |
| `add-safety-marker` | Add `(* SAFETY: ... *)` to a safety-relevant block. | `iec-st-generator` |
| `embed-disclaimer` | Embed canonical advisory disclaimer. | `iec-safety-interlock` |

### Maintainability (§D)

| Class | Action | Owning skill |
| --- | --- | --- |
| `add-header-comment` | Add purpose/author/date/rev/invariants header. | `iec-fb-architect` |
| `split-long-method` | Extract sub-method when body > ~60 lines. | `iec-fb-architect` |
| `add-why-comment` | Document a non-obvious WHY decision. | `iec-st-generator` |
| `remove-narrating-comment` | Delete WHAT-narrating comment. | `iec-st-generator` |

### Reusability (§E)

| Class | Action | Owning skill |
| --- | --- | --- |
| `parameterise-magic-number` | Move hard-coded constant to `VAR CONSTANT` or `VAR_INPUT`. | `iec-fb-architect` |
| `decouple-from-globals` | Pass dependency as parameter instead of `VAR_GLOBAL` read. | `iec-fb-architect` |
| `add-unit-suffix` | Add engineering-unit suffix to a physical signal. | `iec-naming-conventions` |

### Readability (§F)

| Class | Action | Owning skill |
| --- | --- | --- |
| `rename-to-convention` | Rename a non-conforming identifier. | `iec-naming-conventions` |
| `consistent-indentation` | Re-indent to the project standard. | `iec-st-generator` |
| `document-exception` | Add an entry to `references/conventions-table.md` §"Project-specific exceptions" for an intentional deviation. | `iec-naming-conventions` |

### Robustness (§G)

| Class | Action | Owning skill |
| --- | --- | --- |
| `add-range-check` | Validate input range; emit `b_FaultRange` on out-of-range. | `iec-st-generator` |
| `add-last-good-cache` | Hold last-good value with `b_DataStale` on external-source failure. | `iec-st-generator` |
| `add-saturation-flag` | Emit `b_OutputSaturated` when output clamp engages. | `iec-pid-control` (and others) |

### Performance (§H)

| Class | Action | Owning skill |
| --- | --- | --- |
| `edge-trigger` | Wrap rarely-changing computation in change-detect guard. | `iec-scan-cycle` |
| `reduce-array-copy` | Copy-on-trigger instead of every scan. | `iec-scan-cycle` |
| `lreal-to-real` | Switch `LREAL` to `REAL` where precision permits. | `iec-scan-cycle` |
| `extract-fb-instance` | Move per-scan FB call out of a loop into an instance array. | `iec-scan-cycle` |

### Modularity (§I)

| Class | Action | Owning skill |
| --- | --- | --- |
| `split-responsibility` | Decompose an FB whose purpose statement contains "and". | `iec-fb-architect` |
| `consolidate-inputs` | Group ≥ 5 related `VAR_INPUT`s into a parameter struct. | `iec-fb-architect` |
| `remove-leaky-output` | Move a `VAR_OUTPUT` used internally to `VAR`. | `iec-fb-architect` |

### Agent-compatibility (§J)

| Class | Action | Owning skill |
| --- | --- | --- |
| `add-originating-skill-tag` | Add `(* Skill: <name> v<ver> *)` to POU header. | `iec-fb-architect` |
| `add-scenario` | Create the matching scenario YAML for this POU. | `iec-simulation-test` |
| `link-references` | Add a `[[references/<file>.md]]`-style pointer in the header. | `iec-fb-architect` |

---

## E. Picking the next class

```
function pick_repair_class(pou, target_criterion, ledger):
    candidates = repair_classes_for(target_criterion)
    tried      = {c for (_, c, _, _, _) in ledger if c is not None}
    applicable = candidates - tried - inapplicable_set(pou)

    if not applicable:
        return None

    # Heuristic ordering: prefer classes that have raised the same criterion
    # in past evaluations of similar POUs (project-local history file).
    return sorted(applicable, key=lambda c: history_score(c, target_criterion))[0]
```

Project-local history lives in `tests/.evaluator-history.json` (created
on first run; gitignored). Without history, fall back to the order in
§D for the criterion (top-listed class first).

---

## F. Tie-breaking and determinism

If two repair classes have equal history scores, break ties:

1. Prefer the class with **smaller scope** (a `WHY` comment over a method
   extraction).
2. Prefer the class owned by the POU's **originating skill** (the skill
   that created it in the first place).
3. Lexical order by class name.

These three rules make repair-loop runs reproducible — same POU + same
scenarios + same history file → same ledger.

---

## G. Behaviour preservation (the regression check)

```
function regressed(before_results, after_results):
    # For every scenario in before: if it passed before and fails after,
    # that is a regression. The reverse (fail-to-pass) is allowed only
    # if the assertion is unchanged.
    for scenario in before_results:
        if scenario.passed and not after_results[scenario.name].passed:
            return True
    return False
```

**The check is one-way.** A repair may turn a failing scenario into a
passing scenario (that is the *point* of repair). It may not turn a
passing scenario into a failing one. The previous pass count is the
ratchet.

Edge case: a scenario newly added in the same iteration is treated as
"baseline" — it cannot regress against itself. The history pre-iteration
is what the regression check compares against.

---

## H. Budget calibration

| Project size | Typical iterations to reach 9 | Recommended budget |
| --- | --- | --- |
| 1 POU, small | 1–3 | 5 |
| 1 POU, medium | 2–5 | 8 |
| 5–10 POUs | 5–20 per POU | 50 total |
| Full project | 50–200 | by-POU triage, not single global budget |

Wall-clock budget is a back-stop; the iteration budget is the primary
gate. Wall-clock prevents pathological cases where each iteration takes
disproportionately long (e.g. heavy scenarios).

---

## I. Ledger format

```jsonc
{
  "pou":        "Application/FB_PIDController",
  "project":    "examples/_reference/iec_skills_ref.project",
  "started":    "2026-05-14T12:00:00Z",
  "threshold":  9.0,
  "iterations": [
    {
      "iter":             0,
      "target_criterion": "Robustness",
      "repair_class":     "add-saturation-flag",
      "owning_skill":     "iec-pid-control",
      "before_score":     { "Robustness": 7, "Performance": 9, ... },
      "after_score":      { "Robustness": 9, "Performance": 9, ... },
      "scenarios":        { "pass": 12, "fail": 0, "skipped": 0 },
      "decision":         "accepted",
      "duration_s":       42
    },
    { ... },
  ],
  "final": {
    "decision": "PASS_THRESHOLD_MET",
    "weighted_mean": 9.42,
    "min_criterion": 9
  }
}
```

The ledger is written to `tests/.evaluator-runs/<timestamp>-<pou>.json`.
Auditors read it; it is the deliverable of every repair-mode run.

---

## J. When the loop is wrong

The loop is wrong (not the code) when:

- Same repair-class is picked for 5 iterations without raising the score.
  → The class is the wrong instrument; mark inapplicable; pick next.
- A repair regresses behaviour every time it is attempted.
  → The scenarios may be over-specified (testing internal state). Review
  the scenarios; relaxing them is *not* a repair.
- Wall-clock dominates iteration time.
  → Scenarios are too heavy; reduce `max_cycles` or split.

These are operator-investigation conditions. The loop surfaces them; it
does not auto-correct.

---

## See also

- `evaluation-rubric.md` — the criteria the loop optimises toward.
- `iec-simulation-test/references/scenario-format.md` — scenario YAML format.
- `iec-fb-architect/references/fb-design-checklist.md` — many repair-class targets.
- `iec-scan-cycle/references/scan-anti-patterns.md` — performance repair classes.
- `iec-naming-conventions/references/conventions-table.md` — readability repair classes.
- `docs/phase5-evaluator-loop.md` — Phase 5 contract and Phase-6 hand-off.
