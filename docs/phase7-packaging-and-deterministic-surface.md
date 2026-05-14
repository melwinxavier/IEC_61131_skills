# Phase 7 — Library Packaging and Deterministic-Execution Surface

> Status: **Phase 7 v0.1.0 — complete.** The final two skills from Phase 2 §11's deferral list land. Catalog grows from 20 to **22 skills**. The original ULTRA PLAN's catalog work is done; only MCP-blocked runtime closure (Phase 4 §1) remains.
> Date: 2026-05-14
> Predecessor: `docs/phase6-tool-shims-and-deferred-skills.md`
> Successor: none planned — runtime closure picks up in Phase 4 finish + Phase 4.1 after the operator applies the MCP profile fix.

---

## 1. Scope of Phase 7

Phase 7 ships the final two items from Phase 2 §11 deferred list:

1. **`iec-library-packaging`** — gated on "v0.1 produces the first
   reusable library worth packaging". The project now has 8 runnable
   examples and 22 reference docs; the criterion is met.
2. **`iec-deterministic-execution`** — gated on "promoted only if a
   dedicated review surface is needed". Decision documented in §3.

No new tool-shim work, no new examples; this phase is pure skill
authoring.

---

## 2. Deliverables shipped

### 2.1 `iec-library-packaging` skill

`.agents/skills/iec-library-packaging/SKILL.md` — full agentskills.io
contract:

- **Inputs**: library scope, name, version, public surface, dependencies,
  deprecation list.
- **Task instructions** (9 numbered steps): generate `LIBRARY.yml`,
  generate `PUBLIC.yml`, validate semver bump, generate `CHANGELOG.md`,
  pre-flight compile against the canonical consumer (the reference
  project once Phase 4 §1 closes), surface CODESYS UI steps for the
  `.library` export, tag the git commit.
- **Context rules**: semver is the contract; public/internal split is
  enforced; dependencies pinned not floated; deprecation has a removal
  version; pre-flight against canonical consumer is mandatory.

References shipped:

| File | Content |
| --- | --- |
| `references/semver-rules.md` | Breaking-change matrix (13 classes), MINOR additions catalogue, PATCH internal-only catalogue, 0.x series rules, bump-decision heuristic, dependency pin policies (`exact` / `minimum` / `range`), deprecation policy with 2-MINOR-warning cycle, upgrade-test ritual, changelog format, common pitfalls. |
| `references/library-manifest-template.md` | Full `LIBRARY.yml` template (manifest schema, identity, publication metadata, compatibility, dependencies, change_summary, artefact, verification), full `PUBLIC.yml` template (public POUs + types + constants + internal lists), `CHANGELOG.md` format (Keep a Changelog 1.1.0), 11-step release ritual, namespace conventions, CODESYS pragma cheat sheet. |

### 2.2 `iec-deterministic-execution` skill

`.agents/skills/iec-deterministic-execution/SKILL.md` — full
agentskills.io contract, with promotion rationale documented in
`metadata.promotion_rationale`:

> *"Phase 2 §11 conditioned this skill on 'a dedicated review surface
> is needed'. After Phase 5 shipped iec-evaluator with the rubric
> splitting Correctness and Reliability, and after Phase 6 added
> motion-control + hardware-abstraction (each with their own
> determinism dependencies), the surface area for determinism review
> grew to the point where consolidated audit is more valuable than
> scattered line-items. The skill does not REDEFINE rules — it
> CROSS-CHECKS them."*

The skill is a **cross-cutting auditor**, not a rule-definer:

- It walks a POU / project looking for **20 distinct determinism
  patterns** (`DET-001` through `DET-020`).
- Each pattern points back at the **canonical rule** in the owning
  skill's reference (e.g. `DET-002` points at
  `iec-st-generator/references/st-idioms.md` §"Bounded WHILE").
- Each finding routes the suggested fix through the **owning skill**
  — the auditor does not edit code.
- Severity differs between **cyclic** and **event-driven** task
  contexts (a blocking call in cyclic is `error`; in event-driven is
  `info`).
- The auditor's findings vocabulary matches `iec-evaluator/references/repair-loop.md` §D Reliability — same repair classes, same owning skills.

References shipped:

| File | Content |
| --- | --- |
| `references/determinism-audit.md` | 20-pattern catalogue with detection cues, owning-skill mapping, severity defaults for both task classes, escalation rules (safety-marker blocks escalate severity by one step), JSON report format, cross-reference table to every canonical rule, R11 confidence-reduction caveat. |

### 2.3 Two more Cursor shims — `.cursor/rules/`

`iec-library-packaging.mdc` and `iec-deterministic-execution.mdc`
following the Phase-6 pattern. Catalog now has **22 Cursor shims**
matching the 22 skills.

`iec-library-packaging.mdc` has extended glob (`**/LIBRARY.yml,**/PUBLIC.yml,**/CHANGELOG.md`)
so Cursor auto-attaches when the operator is editing the manifest
artefacts.

### 2.4 Updated AGENTS.md

Phase 7 doc pointer added; deferral list from Phase 2 §11 is now
empty (everything either shipped, in scope, or explicitly out of scope).

---

## 3. The deterministic-execution promotion decision

Phase 2 §11 said: *"Treated as a success-criterion line item across
every skill rather than a standalone skill. Promoted only if a
dedicated review surface is needed."*

After Phases 3-6 shipped, the picture changed:

| Factor | Phase 2 view | End of Phase 6 view |
| --- | --- | --- |
| Where determinism rules live | One reference (`fb-design-checklist.md` §C) | **Eight references** — `fb-design-checklist.md` §C, `st-idioms.md`, `state-patterns.md` §B + §D, `scan-anti-patterns.md`, `sfc-action-qualifiers.md` §C, `ld-idioms.md` §D, `motion-state-model.md`, `io-mapping-patterns.md` |
| Number of distinct rules | ~8 | **20+** (catalogued in `determinism-audit.md` §B) |
| Cross-skill consistency | Implicit | Required (motion + HAL + comms all assume the same rules) |
| Repair routing | Direct (each skill knows its own rules) | Cross-skill (motion fault → state-machine repair → ST regenerate) |
| Audit surface | None | `iec-evaluator` Reliability criterion — but evaluator scores, doesn't audit |

The promotion is justified. The auditor consolidates without
duplicating — it points back at canonical rules, routes repairs
through owning skills.

The alternative (leaving determinism as line-items only) would have
required every skill to re-export the same rule list, drifting over
time. The auditor is one document that indexes the line-items.

---

## 4. Catalog at end of ULTRA PLAN

```
.agents/skills/                                                          (22 skills)
├── iec-fb-architect/         (foundation)                       — Phase 3
├── iec-naming-conventions/   (foundation)                       — Phase 3
├── iec-st-generator/         (language; runnable example)       — Phase 3, P6 example
├── iec-ld-generator/         (language — R18-gated)             — Phase 3
├── iec-fbd-generator/        (language — R18-gated)             — Phase 3
├── iec-sfc-generator/        (language — R18-gated)             — Phase 3
├── iec-cfc-generator/        (language — R18-gated, CODESYS-only) — Phase 3
├── iec-il-generator/         (language — legacy / deprecated)   — Phase 3
├── iec-state-machine/        (pattern)                          — Phase 3
├── iec-alarm-handler/        (operational)                      — Phase 3
├── iec-pid-control/          (pattern)                          — Phase 3
├── iec-safety-interlock/     (operational, advisory only)       — Phase 3
├── iec-diagnostics/          (operational)                      — Phase 3
├── iec-scan-cycle/           (quality — analyzer)               — Phase 3 + P4 example
├── iec-modbus-client/        (communication)                    — Phase 3
├── iec-opcua-server/         (communication)                    — Phase 3
├── iec-simulation-test/      (quality — test runner, R11-gated) — Phase 3
├── iec-evaluator/            (quality — scoring / repair loop)  — Phase 5
├── iec-motion-control/       (advanced)                         — Phase 6 (deferred from P2 §11)
├── iec-hardware-abstraction/ (architecture)                     — Phase 6 (deferred from P2 §11)
├── iec-library-packaging/    (release / distribution)           — Phase 7 (deferred from P2 §11)
└── iec-deterministic-execution/ (cross-cutting auditor)         — Phase 7 (deferred from P2 §11)
```

Every skill has SKILL.md + references + Cursor shim. 22 skills × ~2
docs each = ~44 markdown files in `.agents/skills/`.

Examples: 8 runnable folders + the scan-cycle before/after pair.

Scenarios: 7 YAML files covering 7 of the 8 runnable examples + the
scan-cycle pair.

Phase docs: 7 (phases 1, 2, 3, 4, 5, 6, 7).

Tool shims: Cursor (22 `.mdc`), Copilot (root + path-scoped), OpenCode
(evaluator subagent). Claude Code is native (no shim needed).

---

## 5. The deferred list is now empty

Phase 2 §11 had 4 items deferred:

| Item | Status |
| --- | --- |
| `iec-motion-control` | ✅ shipped Phase 6 |
| `iec-hardware-abstraction` | ✅ shipped Phase 6 (promoted from "overlap with fb-architect") |
| `iec-library-packaging` | ✅ shipped Phase 7 |
| `iec-deterministic-execution` | ✅ shipped Phase 7 (promoted per §3 above) |

The original brief's "16 example superpower skills" is covered:

| Original brief | Status |
| --- | --- |
| Function Block design | `iec-fb-architect` |
| Structured Text | `iec-st-generator` |
| Ladder Logic | `iec-ld-generator` |
| Functional Block Diagram | `iec-fbd-generator` |
| Sequential Function Chart | `iec-sfc-generator` |
| Instruction List | `iec-il-generator` (legacy disclaimer) |
| State machine | `iec-state-machine` |
| PID control | `iec-pid-control` |
| Alarm handling | `iec-alarm-handler` |
| Safety interlocks | `iec-safety-interlock` (advisory disclaimer) |
| Diagnostics | `iec-diagnostics` |
| Industrial communication | `iec-modbus-client` + `iec-opcua-server` |
| Naming conventions | `iec-naming-conventions` |
| Scan-cycle analysis | `iec-scan-cycle` |
| Simulation testing | `iec-simulation-test` |
| Motion control | `iec-motion-control` |
| Hardware abstraction | `iec-hardware-abstraction` |
| Library packaging | `iec-library-packaging` |
| Deterministic execution | `iec-deterministic-execution` |
| Evaluation / repair loop | `iec-evaluator` (added in Phase 5) |

Plus the additions discovered in scope (CFC for CODESYS, the evaluator
as a meta-skill).

---

## 6. What remains after Phase 7

The **catalog work is done**. Three workstreams remain, all gated on
the Phase 4 §1 MCP profile fix:

1. **Phase 4 finish** (4 steps): reference project creation, wire the
   eight shipped examples, R18 graphical-body experiment, R11
   ScriptEngine driver.
2. **Phase 4.1** (2 steps): library-gated examples for
   `iec-modbus-client` (simulator-driven smoke test) and
   `iec-opcua-server` (UaExpert connection test).
3. **End-to-end evaluator runs** (gated on R11): score every shipped
   example against the rubric; expected all-9-or-better outcomes per
   `examples/iec-st-generator/README.md` and the equivalents in the
   other examples' READMEs.

None of these require new skill authoring. The skills are the
infrastructure; runtime closure is the validation.

---

## 7. Validation evidence

| Criterion | Verification |
| --- | --- |
| All 22 skills have SKILL.md + references + Cursor shim | `Glob .agents/skills/*/SKILL.md` returns 22; `Glob .agents/skills/*/references/*.md` returns 22+ (some skills have multiple); `Glob .cursor/rules/iec-*.mdc` returns 22. |
| Library-packaging follows agentskills.io spec | Same frontmatter shape as the prior 21; SKILL.md section order matches. |
| Library-packaging references match the SKILL.md "See also" links | Both `semver-rules.md` and `library-manifest-template.md` cross-reference each other and point at the SKILL.md. |
| Deterministic-execution does not redefine rules | Every pattern in §B of `determinism-audit.md` cites a "canonical reference" in another skill's documentation; the cross-reference table §F maps each. |
| Promotion decision documented | §3 of this doc + `metadata.promotion_rationale` in the skill frontmatter. |
| Deferred list empty | §5 above. |
| Original brief 100% covered | §5 table above. |

---

## 8. Phase 7 conclusion — and the ULTRA PLAN's end

Phases 1-7 are now complete. The IEC 61131-3 skill library has:

- **22 skills**, each with a canonical SKILL.md, a structured reference
  doc (or two), and a Cursor `.mdc` shim.
- **Tool integration** for Claude Code (native), Cursor (`.mdc` shims),
  GitHub Copilot (`.github/instructions/iec.instructions.md`), and
  OpenCode (`iec-evaluator` subagent).
- **8 runnable ST examples** + 1 scan-cycle before/after pair.
- **7 scenario YAMLs** covering the examples.
- **A test harness skeleton** with a compile-only runner that talks to
  the CODESYS MCP server, and a documented driver design for the
  R11-blocked simulate mode.
- **A 10-criterion evaluator** with a 30-class repair loop, both
  delegating to the matching skills.
- **A cross-cutting determinism auditor** indexing 20 patterns across
  every skill's canonical rules.
- **A library-packaging discipline** anchored on semver + dependency
  pinning + public/internal split + 11-step release ritual.

The remaining work — Phase 4 finish, Phase 4.1, end-to-end evaluator
runs — is **runtime closure**, not authoring. It unblocks the moment
the operator applies the one-line `~/.claude.json` profile fix
described in `docs/phase4-experiments-and-reference-project.md` §1
and restarts Claude Code.

**Status: ULTRA PLAN catalog work complete. Phase 4 runtime closure
is the only outstanding workstream; entirely operator-gated.**
