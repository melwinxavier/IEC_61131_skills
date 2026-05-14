# Evaluation Rubric — Reference

Authoritative rubric for `iec-evaluator`. Ten criteria, each scored 0–10
against the documented anchors. The aggregate uses the weights in §K.

A "pass" means **every criterion ≥ 9** *and* **weighted mean ≥ 9**. The
"every criterion" rule prevents a hot spot in one criterion (e.g.
performance) hiding a cold spot in another (e.g. safety).

---

## A. Correctness  (weight 1.5)

*"Does the POU produce the expected output for every documented input?"*

Evidence: pass count from `iec-simulation-test` scenarios. Without
scenarios, scored as `n/a-confidence-reduced` per Phase 4 R11.

| Score | Anchor |
| --- | --- |
| 10 | All scenarios pass; coverage ≥ 100% of documented inputs and edges; negative scenarios (bad-input → fault) included and pass. |
| 9 | All scenarios pass; coverage ≥ 90% of states/transitions; one minor case (e.g. one boundary value) untested but addressed by code review. |
| 7–8 | All scenarios pass but coverage < 90%, or one scenario marked "known-deferred" with documented rationale. |
| 5–6 | 1–2 scenario failures with clear root cause documented; fix planned. |
| 3–4 | ≥ 3 scenario failures or pervasive incorrect output on documented inputs. |
| 0–2 | Compile fails; or every scenario fails; or output sign / units inverted. |

R11-confidence reduction: when scenarios cannot run, cap correctness at
**7** with the note "R11 open — compile-only verification; runtime
correctness unverified." Operators must accept the reduction explicitly.

---

## B. Reliability  (weight 1.5)

*"Does the POU behave deterministically across scans, restarts, and partial failures?"*

Anchors trace back to `iec-fb-architect/references/fb-design-checklist.md` §C (Determinism) and §B (Initialization).

| Score | Anchor |
| --- | --- |
| 10 | No recursion; all loops bounded; FB_init covers every first-cycle dependency; warm-restart behaviour explicit; bumpless-restart tested. |
| 9 | Same as 10 but one minor RETAIN/PERSISTENT choice undocumented (clarification needed, not a defect). |
| 7–8 | Determinism rules satisfied but bumpless restart not tested; or one RETAIN var without an explicit initial value. |
| 5–6 | One determinism rule violated with a workaround in place (e.g. WHILE with bound far above any realistic count). |
| 3–4 | Determinism rule violated in a hot path (unbounded loop in cyclic code, FB_init missing for first-cycle dependency). |
| 0–2 | Recursion; floating-point equality in safety-critical compare; dynamic memory allocation in cyclic code. |

---

## C. Safety  (weight 2.0)

*"Does the POU follow safety-aligned conventions even when not SIL-certified?"*

Even non-safety-rated POUs are scored against safety conventions; explicit
SIL/PL certification is out of scope per AGENTS.md. The bar is "de-energize-to-safe
behaviour, explicit reset, dual-channel where applicable, traceable
diagnostic labels".

| Score | Anchor |
| --- | --- |
| 10 | De-energize-to-safe on power loss; explicit reset (no auto-reset on condition clear); dual-channel cross-check where redundancy exists; `(* SAFETY: ... *)` markers on every safety-relevant block; advisory disclaimer (`iec-safety-interlock/references/safety-disclaimer.md`) present if the POU is from `iec-safety-interlock`. |
| 9 | Same as 10 but one cross-check missing in a place where redundancy is operator-discretionary. |
| 7–8 | Safety conventions mostly applied; one omission documented (e.g. auto-reset accepted for a clearly non-safety alarm). |
| 5–6 | Safety conventions partially applied; missing markers or no fault-attribution string output. |
| 3–4 | Auto-reset on a safety-relevant condition; or a permissive that defaults TRUE on first scan. |
| 0–2 | Hidden bypass in code; or output drives energized state on power-up before checks evaluated; or POU claims SIL/PL certification (refuse). |

---

## D. Maintainability  (weight 1.2)

*"Can a maintenance engineer at 3 AM follow the code?"*

| Score | Anchor |
| --- | --- |
| 10 | POU header comment present with purpose/author/rev/invariants; `(* WHY: ... *)` on every non-obvious decision; no narrating-WHAT comments; functions and methods ≤ ~60 lines; no nesting > 3 levels. |
| 9 | Same as 10 with one minor cleanup left (e.g. one long method 70 lines that could split). |
| 7–8 | Header comment present; most non-obvious decisions documented; one or two long methods. |
| 5–6 | Header comment present but invariants section missing or terse; method lengths uneven. |
| 3–4 | Several methods > 100 lines; or WHAT-narrating comments throughout; or no header comment. |
| 0–2 | Code is uncommented; identifiers like `x`, `tmp`, `flag`. |

---

## E. Reusability  (weight 1.0)

*"Can this POU be used by another project with minimal modification?"*

| Score | Anchor |
| --- | --- |
| 10 | No hard-coded magic numbers; no project-specific globals read inside the body; engineering units explicit on every physical signal; FB_init parameterised; library dependencies documented in metadata. |
| 9 | Same as 10 with one minor parameter inlined as a `VAR CONSTANT` (operator-acceptable). |
| 7–8 | Mostly reusable; one or two project-specific assumptions baked in. |
| 5–6 | Reusable with effort; several hard-coded values; some project-specific globals. |
| 3–4 | Project-coupled; rewriting for reuse would be most of the effort. |
| 0–2 | Hard-coded to one piece of hardware; rewriting from scratch is faster than adapting. |

---

## F. Readability  (weight 1.2)

*"Is the code visually scannable? Are the names load-bearing?"*

Anchors trace back to `iec-naming-conventions/references/conventions-table.md`.

| Score | Anchor |
| --- | --- |
| 10 | Every identifier follows the Hungarian-prefix convention; engineering-unit suffixes on physical signals; consistent indentation; reserved keywords avoided; no acronyms outside the project glossary. |
| 9 | One minor convention deviation explicitly listed in §"Project-specific exceptions". |
| 7–8 | Convention followed by ~90% of identifiers; few stragglers in legacy refactor scope. |
| 5–6 | Mixed conventions (some Hungarian, some PLCopen). |
| 3–4 | Inconsistent naming throughout; renaming pass needed. |
| 0–2 | Identifiers meaningless (`fb1`, `myVar`); convention ignored. |

---

## G. Robustness  (weight 1.5)

*"Does the POU handle bad input, partial failures, and saturation explicitly?"*

Like §A, scenarios are the primary evidence; R11 reduces confidence.

| Score | Anchor |
| --- | --- |
| 10 | Every input range-checked; bad input → explicit `b_Fault*` output; saturation → explicit flag; last-good cache with stale flag for external-source values; recovery path documented. |
| 9 | Same as 10 with one recovery path documented but un-tested. |
| 7–8 | Most inputs range-checked; one or two silent fall-through behaviours acceptable for non-safety paths. |
| 5–6 | Partial robustness; some bad inputs silently substituted with zero. |
| 3–4 | Bad input causes wrong output without any indication. |
| 0–2 | Crashes / corrupts state on bad input; or no recovery path at all. |

R11-confidence reduction: when negative scenarios cannot run, cap
robustness at **7** with the note "R11 open — bad-input behaviour
unverified at runtime."

---

## H. Performance  (weight 1.0)

*"Does the POU stay within the cycle budget without compromising determinism?"*

Anchors trace back to `iec-scan-cycle/references/scan-anti-patterns.md`.

| Score | Anchor |
| --- | --- |
| 10 | No anti-patterns from `scan-anti-patterns.md`; transcendental math avoided where lookup tables suffice; FB instances reused (not duplicated); no scan-cycle work that should be edge-triggered. |
| 9 | One minor opportunity (e.g. `LREAL` where `REAL` suffices) flagged but acceptable. |
| 7–8 | No serious anti-patterns; one or two opportunities for refactor. |
| 5–6 | One serious anti-pattern present (e.g. large array copy every scan); fix planned. |
| 3–4 | Multiple anti-patterns; cycle budget at risk. |
| 0–2 | Unbounded loop in cyclic code; blocking call in cyclic code; cycle budget violated. |

---

## I. Modularity  (weight 1.0)

*"Does the POU have one responsibility and a minimal interface?"*

Anchors trace back to `iec-fb-architect/references/fb-design-checklist.md` §A and §E.

| Score | Anchor |
| --- | --- |
| 10 | Single responsibility (purpose stated in one sentence without "and"); VAR_INPUT ≤ ~12; VAR_OUTPUT ≤ ~10; no internal-state vars in VAR_OUTPUT; no VAR_GLOBAL reads from library-style FBs. |
| 9 | Same as 10 with one borderline input that could be grouped into a parameter struct. |
| 7–8 | Single responsibility; interface slightly bloated (e.g. 14 inputs that should be a struct). |
| 5–6 | Two responsibilities lightly combined; refactor candidate. |
| 3–4 | Several responsibilities entangled; split needed. |
| 0–2 | God-FB; > 300 lines body; > 20 inputs/outputs; reads/writes project-wide globals freely. |

---

## J. Agent-compatibility  (weight 1.0)

*"Does the POU and its surroundings let an AI agent maintain or extend the code with high confidence?"*

This is the project's distinguishing criterion — it grades the artefact's
fitness for AI-driven workflows.

| Score | Anchor |
| --- | --- |
| 10 | POU header comment names the originating skill and version; `(* WHY: ... *)` on every non-obvious decision; the POU is independently testable (`iec-simulation-test` scenario exists); naming convention strictly followed (agents can grep for `r_*_degC` and find every temperature); references to AGENTS.md / SKILL.md present where relevant; no hidden globals an agent would not see by reading the POU. |
| 9 | Same as 10 with one minor reference missing. |
| 7–8 | Header comment present and naming followed but no scenario; or scenario exists but header missing originating skill. |
| 5–6 | Code is mechanically maintainable but a maintaining agent would need to guess at intent. |
| 3–4 | Header absent; naming inconsistent; agent maintenance produces high false-positive rate. |
| 0–2 | Magic numbers everywhere; no scenarios; opaque control flow; agent maintenance would be net-negative. |

---

## K. Aggregate computation

Weighted mean = `sum(score_i * weight_i) / sum(weight_i)`. Weights:

| Criterion | Weight |
| --- | --- |
| Correctness | 1.5 |
| Reliability | 1.5 |
| Safety | 2.0 |
| Maintainability | 1.2 |
| Reusability | 1.0 |
| Readability | 1.2 |
| Robustness | 1.5 |
| Performance | 1.0 |
| Modularity | 1.0 |
| Agent-compatibility | 1.0 |
| **Total weight** | **12.9** |

A POU at 10 on every criterion has weighted mean 10.0. A POU at 9 on
every criterion has weighted mean 9.0. A POU at 10 on most but 6 on Safety
has weighted mean ~9.4 — which **fails the "every criterion ≥ 9" rule**.
The aggregate alone is not a pass.

---

## L. Override and traceability

When the operator must lower the threshold for a specific POU, the
evaluator records:

```
Override:
  POU:        <name>
  Original:   threshold = 9.0, criterion = Safety
  Override:   threshold = 7.0
  Reason:     <free text>
  Operator:   <credentials>
  Date:       <ISO-8601>
  Sunset:     <ISO-8601 — when override expires and POU is re-scored>
```

Overrides do not roll forward silently; sunset is enforced.

---

## M. Common pitfalls when applying the rubric

| Pitfall | What goes wrong | Fix |
| --- | --- | --- |
| Score-inflation under deadline pressure | Operator rounds 7s up to 9s to ship | The rubric anchors are publicly visible; deviations show up in audit |
| Hot-spot averaging | Aggregate 9.4 hides Safety = 6 | The "every criterion ≥ 9" rule prevents this |
| Compile-only treated as runtime | R11 confidence reduction ignored | The evaluator emits `n/a-confidence-reduced` verbatim — must be surfaced |
| Repair raises score by breaking scenarios | Behaviour-preservation regression | Repair loop refuses the change (`repair-loop.md` §G) |
| Override granted without sunset | Threshold permanently lowered | Sunset is mandatory; review on sunset re-evaluates |

---

## See also

- `repair-loop.md` — the algorithm that drives improvements when scores fall short.
- `iec-fb-architect/references/fb-design-checklist.md` — many anchors trace here.
- `iec-naming-conventions/references/conventions-table.md` — readability anchors.
- `iec-scan-cycle/references/scan-anti-patterns.md` — performance anchors.
- `iec-safety-interlock/references/safety-disclaimer.md` — safety anchors.
- `iec-simulation-test/references/scenario-format.md` — evidence format.
- `docs/phase5-evaluator-loop.md` — Phase 5 contract.
