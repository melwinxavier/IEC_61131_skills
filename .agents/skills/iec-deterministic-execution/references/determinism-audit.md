# Determinism Audit — Consolidated Checklist

Reference material for `iec-deterministic-execution`. Pulls together
the determinism rules that other skills line-item in their own
references, into one auditor-facing catalogue with severity, owning
skill (for repair routing), and the detection cue.

This document **does not redefine** any rule. Every entry points back
to the canonical rule in the owning skill's reference. If a rule
changes there, this catalogue points at the same text.

---

## A. Audit pipeline

```
1. Pre-flight: compile-clean required.
2. Walk declarations: type usage, RETAIN/PERSISTENT, pointers.
3. Walk implementation: pattern detection per §B.
4. Classify each finding by severity per §C.
5. Group by POU, severity, owning skill.
6. Emit report (machine-readable + human summary).
```

---

## B. Pattern catalogue

Each entry has:
- **ID** (stable for cross-reference).
- **Detection cue** (what to grep / parse for).
- **Owning skill** (which skill's reference is canonical, and which
  skill would apply the repair).
- **Severity defaults** for `cyclic` and `event-driven` task contexts.

### B.1 Recursion — `DET-001`

| | |
| --- | --- |
| Detection | Direct: a method or function calls itself. Indirect: A → B → A across two POUs. |
| Owning skill | `iec-fb-architect` (rule: `fb-design-checklist.md` §C); repair by `iec-st-generator`. |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `error` (always — IEC 61131-3 forbids recursion regardless of task) |
| Repair class | `bound-loop` is not applicable; require structural redesign — convert to an explicit iterative form. |

### B.2 Unbounded `WHILE` / `REPEAT` — `DET-002`

| | |
| --- | --- |
| Detection | `WHILE <cond> DO` or `REPEAT ... UNTIL <cond>` where `<cond>` has no strictly-decreasing variant AND the loop body has no iteration counter `EXIT`. |
| Owning skill | `iec-st-generator` (rule: `st-idioms.md` §"Bounded WHILE with decreasing variant"); repair by `iec-st-generator`. |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `warning` (acceptable in bounded-budget event handlers; document the bound) |
| Repair class | `bound-loop` |

### B.3 `FOR` upper bound from un-clamped input — `DET-003`

| | |
| --- | --- |
| Detection | `FOR n_i := 1 TO n_Limit DO ...` where `n_Limit` is a `VAR_INPUT` not range-checked at FB entry. |
| Owning skill | `iec-fb-architect` (rule: `fb-design-checklist.md` §C); repair by `iec-st-generator`. |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `warning` |
| Repair class | `bound-loop` (add clamp on the input). |

### B.4 Floating-point equality — `DET-004`

| | |
| --- | --- |
| Detection | `r_A = r_B` or `r_A <> r_B` where both operands are `REAL`/`LREAL`. |
| Owning skill | `iec-st-generator` (rule: `st-idioms.md` §"Floating-point comparison with epsilon"); repair by `iec-st-generator`. |
| Severity (cyclic) | `warning` (safety-relevant comparisons escalate to `error` per §D) |
| Severity (event-driven) | `warning` |
| Repair class | `replace-fp-equality` |

### B.5 Dynamic memory in cyclic code — `DET-005`

| | |
| --- | --- |
| Detection | `__NEW`, `__DELETE`, or any platform-specific allocator in code whose POU is assigned to a cyclic task. |
| Owning skill | `iec-fb-architect` (rule: `fb-design-checklist.md` §C); repair: structural — pre-allocate at `FB_init`. |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `warning` (acceptable for one-shot setup; document the lifetime) |
| Repair class | Not in the repair-loop catalogue — flag for human redesign. |

### B.6 Blocking call in cyclic code — `DET-006`

| | |
| --- | --- |
| Detection | Library FBs known to block (`SysFileOpen`, network calls, `SLEEP`) or unbounded `WHILE NOT b_Ready` polls. |
| Owning skill | `iec-scan-cycle` (rule: `scan-anti-patterns.md` §B); repair by `iec-st-generator` (state-machine wrapper). |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `info` (event handlers may block by design) |
| Repair class | Cross-reference §B of `scan-anti-patterns.md` (non-blocking state machine). |

### B.7 Multi-write output — `DET-007`

| | |
| --- | --- |
| Detection | The same output (`q_*` or `VAR_OUTPUT` var) is assigned in more than one branch / loop iteration / rung within the same scan. |
| Owning skill | `iec-fb-architect` (rule: `fb-design-checklist.md` §C "Outputs written exactly once per scan"); repair by `iec-st-generator`. |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `error` |
| Repair class | Structural — consolidate to a single end-of-scan assignment from a `VAR`. |

### B.8 Undocumented evaluation-order dependency — `DET-008`

| | |
| --- | --- |
| Detection | Boolean expression with a side-effecting sub-expression (FB call inside `AND`/`OR`). E.g. `IF fbTimer.Q AND fbCounter(CU := i_Pulse).Q THEN`. |
| Owning skill | `iec-st-generator` (rule: implicit; cross-reference IEC 61131-3 evaluation-order semantics). |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `error` |
| Repair class | Hoist the side-effecting call to its own statement above the `IF`; evaluate the boolean from temporaries. |

### B.9 `RETAIN` without explicit warm-vs-cold handling — `DET-009`

| | |
| --- | --- |
| Detection | `VAR RETAIN` or `VAR PERSISTENT` declared in an FB or Program, with no `FB_init` discriminating `bInitRetains` cold-vs-warm. |
| Owning skill | `iec-state-machine` (rule: `state-patterns.md` §D); repair by `iec-fb-architect`. |
| Severity (cyclic) | `warning` (`error` if the FB is state-machine-style per inferring from context) |
| Severity (event-driven) | `warning` |
| Repair class | `explicit-retain-init` |

### B.10 Missing `FB_init` for first-cycle dependency — `DET-010`

| | |
| --- | --- |
| Detection | A `VAR` is read before being written in the same scan, and is not initialized in `FB_init` or via `:= default` in the declaration. |
| Owning skill | `iec-fb-architect` (rule: `fb-design-checklist.md` §B); repair by `iec-fb-architect`. |
| Severity (cyclic) | `error` (first-scan undefined behaviour) |
| Severity (event-driven) | `error` |
| Repair class | `add-fb-init` |

### B.11 Hand-rolled edge detection — `DET-011`

| | |
| --- | --- |
| Detection | `IF b_Curr AND NOT b_Prev THEN ...; b_Prev := b_Curr;` pattern with no `R_TRIG`/`F_TRIG` library FB. |
| Owning skill | `iec-st-generator` (rule: `st-idioms.md` §"Edge detection"); repair by `iec-st-generator`. |
| Severity (cyclic) | `warning` (cold-boot bug: if input is TRUE at boot, fires spuriously) |
| Severity (event-driven) | `warning` |
| Repair class | Replace with `R_TRIG`/`F_TRIG`. |

### B.12 Mixed SET/RESET coils on same output — `DET-012`

| | |
| --- | --- |
| Detection | `S` and `R` coils on the same boolean address from different rungs (LD) or `q_X := TRUE; ...; q_X := FALSE;` from different branches (ST). |
| Owning skill | `iec-ld-generator` (rule: `ld-idioms.md` §"SR/RS latches"); repair by `iec-ld-generator` or `iec-st-generator`. |
| Severity (cyclic) | `error` (last-rung-wins surprise) |
| Severity (event-driven) | `error` |
| Repair class | Replace with explicit `RS` or `SR` FB. |

### B.13 SFC `S` qualifier without reachable `R` — `DET-013`

| | |
| --- | --- |
| Detection | An `S Action_X` qualifier in an SFC body with no `R Action_X` in any reachable step. |
| Owning skill | `iec-sfc-generator` (rule: `sfc-action-qualifiers.md` §C "Anti-patterns"). |
| Severity (cyclic) | `error` (forever-set bug) |
| Severity (event-driven) | `error` |
| Repair class | Add `R Action_X` to the step where the action should terminate. |

### B.14 State without timeout — `DET-014`

| | |
| --- | --- |
| Detection | A state in a `CASE OF` (or SFC step) with no timeout transition and no documented exemption. |
| Owning skill | `iec-state-machine` (rule: `state-patterns.md` §C); repair by `iec-state-machine`. |
| Severity (cyclic) | `warning` (state can hang) |
| Severity (event-driven) | `info` (depends on the event model) |
| Repair class | Add `TON` armed on entry; fault transition on `Q`. |

### B.15 Implicit feedback in graphical bodies — `DET-015`

| | |
| --- | --- |
| Detection | FBD/CFC network where a block's output feeds back to its own input without an explicit storage block (`SR`, `RS`, feedback box). |
| Owning skill | `iec-fbd-generator` / `iec-cfc-generator` (rule: `fbd-idioms.md` §D / `cfc-idioms.md` §C). |
| Severity (cyclic) | `warning` (one-scan delay; not strictly non-deterministic but reader-confusing) |
| Severity (event-driven) | `warning` |
| Repair class | Insert explicit storage block. |

### B.16 CFC blocks without explicit execution-order tags — `DET-016`

| | |
| --- | --- |
| Detection | CFC body with one or more blocks lacking execution-order tags. |
| Owning skill | `iec-cfc-generator` (rule: `cfc-idioms.md` §B). |
| Severity (cyclic) | `error` (runtime order undefined) |
| Severity (event-driven) | `error` |
| Repair class | Tag every block. |

### B.17 Motion FB call before `MC_Power.Status` — `DET-017`

| | |
| --- | --- |
| Detection | A PLCopen MC FB (`MC_MoveAbsolute`, `MC_Home`, etc.) invoked in a code path that does not gate behind `MC_Power.Status = TRUE`. |
| Owning skill | `iec-motion-control` (rule: SKILL.md "MC_Power first, always"). |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `error` |
| Repair class | Wrap the motion call behind `Status` check. |

### B.18 Shared motion-FB instance for multiple logical moves — `DET-018`

| | |
| --- | --- |
| Detection | Two distinct call sites pass different inputs to the same `MC_MoveAbsolute` instance within the same scan. |
| Owning skill | `iec-motion-control` (rule: `motion-state-model.md` implicit; SKILL.md "Named FB instances per logical move"). |
| Severity (cyclic) | `error` |
| Severity (event-driven) | `error` |
| Repair class | Split into per-move named instances. |

### B.19 Application code touching raw `AT %I*` / `%Q*` — `DET-019`

| | |
| --- | --- |
| Detection | A POU outside the HAL references `AT %I*` / `%Q*` / `%M*`. |
| Owning skill | `iec-hardware-abstraction` (rule: SKILL.md "No raw addresses in application code"). |
| Severity (cyclic) | `warning` (architectural smell; not strictly non-deterministic but cross-cuts variant portability) |
| Severity (event-driven) | `warning` |
| Repair class | Move to HAL; expose via engineering struct. |

### B.20 Modbus / OPC-UA value used without staleness check — `DET-020`

| | |
| --- | --- |
| Detection | `regMap.r_Pressure_bar` used in downstream logic without checking `regMap.b_DataStale`. |
| Owning skill | `iec-modbus-client` / `iec-opcua-server` (rule: SKILL.md "stale-data flag handshake"). |
| Severity (cyclic) | `warning` (PID computes on stale → behaviour is technically deterministic but practically wrong) |
| Severity (event-driven) | `warning` |
| Repair class | Gate consumer on the stale flag. |

---

## C. Severity rules

```
function severity(pattern_id, task_class, context):
    base = pattern.severity_default[task_class]

    # Escalation rule §D.1: safety-marker block → +1 step
    if context.in_safety_block:
        base = escalate(base)

    # Escalation rule §D.2: POU is the FB scaffold of an iec-safety-interlock
    #                       output → +1 step on Reliability-adjacent findings
    if context.pou_originating_skill == "iec-safety-interlock":
        if pattern_id in {"DET-002", "DET-003", "DET-008", "DET-010"}:
            base = escalate(base)

    # De-escalation rule §D.3: project-specific exception list
    if (pattern_id, file, line) in project_exception_list:
        base = "info"

    return base

function escalate(s):
    return {"info": "warning", "warning": "error", "error": "error"}[s]
```

Severity ordering: `info < warning < error`. `error` blocks the audit
(in `error`-threshold mode); `warning` is reported and the audit
continues; `info` is reported only when threshold = `info`.

---

## D. Owning-skill routing

Every finding routes the suggested fix through the **owning skill** —
the auditor itself never edits code:

| Pattern | Owning skill |
| --- | --- |
| DET-001 to DET-003 | `iec-fb-architect` → `iec-st-generator` |
| DET-004 | `iec-st-generator` |
| DET-005 | `iec-fb-architect` |
| DET-006 | `iec-scan-cycle` → `iec-st-generator` |
| DET-007 | `iec-fb-architect` → `iec-st-generator` |
| DET-008 | `iec-st-generator` |
| DET-009, DET-010 | `iec-fb-architect` |
| DET-011 | `iec-st-generator` |
| DET-012 | `iec-ld-generator` or `iec-st-generator` |
| DET-013 | `iec-sfc-generator` |
| DET-014 | `iec-state-machine` |
| DET-015 | `iec-fbd-generator` or `iec-cfc-generator` |
| DET-016 | `iec-cfc-generator` |
| DET-017, DET-018 | `iec-motion-control` |
| DET-019 | `iec-hardware-abstraction` |
| DET-020 | `iec-modbus-client` / `iec-opcua-server` (and the consuming application skill) |

This routing matches `iec-evaluator/references/repair-loop.md` §D
Reliability — the auditor's findings and the evaluator's repair classes
share the same vocabulary.

---

## E. Report format

```jsonc
{
  "audit_started":  "2026-05-14T15:00:00Z",
  "scope":          "examples/_reference/iec_skills_ref.project",
  "task_class":     "cyclic",
  "threshold":      "warning",
  "findings": [
    {
      "id":            "DET-002",
      "file":          "examples/iec-state-machine/FB_TrafficLight.st",
      "line":          42,
      "pattern":       "Unbounded WHILE / REPEAT",
      "severity":      "error",
      "owning_skill":  "iec-st-generator",
      "evidence":      "WHILE NOT b_PedestrianCleared DO ...",
      "suggested_fix": "bound-loop: add iteration counter; surface b_FaultLoopOverflow"
    },
    // ...
  ],
  "aggregate": {
    "error":   2,
    "warning": 5,
    "info":    11,
    "by_pou":  { "FB_TrafficLight": { "error": 1, "warning": 2 }, ... },
    "worst_offender": "FB_TrafficLight"
  },
  "r11_caveat":      false
}
```

---

## F. Cross-reference table — where each rule canonically lives

| Pattern | Canonical reference |
| --- | --- |
| DET-001 | `iec-fb-architect/references/fb-design-checklist.md` §C |
| DET-002 | `iec-st-generator/references/st-idioms.md` §"Bounded WHILE with decreasing variant" |
| DET-003 | `iec-fb-architect/references/fb-design-checklist.md` §C |
| DET-004 | `iec-st-generator/references/st-idioms.md` §"Floating-point comparison with epsilon" |
| DET-005 | `iec-fb-architect/references/fb-design-checklist.md` §C |
| DET-006 | `iec-scan-cycle/references/scan-anti-patterns.md` §B |
| DET-007 | `iec-fb-architect/references/fb-design-checklist.md` §C |
| DET-008 | IEC 61131-3 3rd edition (2013) §2.5.1 evaluation order |
| DET-009 | `iec-state-machine/references/state-patterns.md` §D |
| DET-010 | `iec-fb-architect/references/fb-design-checklist.md` §B |
| DET-011 | `iec-st-generator/references/st-idioms.md` §"Edge detection" |
| DET-012 | `iec-ld-generator/references/ld-idioms.md` §D |
| DET-013 | `iec-sfc-generator/references/sfc-action-qualifiers.md` §C |
| DET-014 | `iec-state-machine/references/state-patterns.md` §C |
| DET-015 | `iec-fbd-generator/references/fbd-idioms.md` §D, `iec-cfc-generator/references/cfc-idioms.md` §C |
| DET-016 | `iec-cfc-generator/references/cfc-idioms.md` §B |
| DET-017 | `iec-motion-control/SKILL.md` Context rules |
| DET-018 | `iec-motion-control/SKILL.md` Context rules |
| DET-019 | `iec-hardware-abstraction/SKILL.md` Context rules |
| DET-020 | `iec-modbus-client/SKILL.md` Context rules + `iec-opcua-server/SKILL.md` Context rules |

When a canonical rule changes, this table is the index to update.

---

## G. R11 confidence-reduction

Pattern detection in §B is **structural** — it walks the source and
finds patterns. Some violations (race conditions that only manifest
under specific input timing) require runtime evidence to confirm.
Without `iec-simulation-test` scenarios running in simulate mode:

- Structural findings are surfaced normally.
- A `r11_caveat: true` flag is added to the report.
- The auditor notes: *"Findings reflect structural analysis only.
  Runtime confirmation of race conditions / timing-sensitive
  violations awaits R11 closure."*

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` §C — the canonical
  determinism rules.
- `iec-evaluator/references/repair-loop.md` §D Reliability — repair
  classes the auditor's suggestions map to.
- `iec-scan-cycle/references/scan-anti-patterns.md` — performance
  anti-patterns; partial overlap with determinism.
- `docs/phase7-packaging-and-deterministic-surface.md` — Phase 7
  decision rationale for promoting this skill from "advisory line-item"
  to a standalone surface.
