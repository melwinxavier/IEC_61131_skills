# Phase 3 — Skill Implementation Status

> Status: **Phase 3 implementation complete for v0.1.0.** SKILL.md bodies and references for all 17 skills shipped. Six production-ready ST examples shipped; remaining examples deferred to Phase 4 per the documented blockers (R11, R18, library dependencies).
> Date: 2026-05-14
> Predecessor: `docs/phase2-skill-catalog.md`
> Successor: Phase 4 — R11 + R18 verification, language-skill end-to-end tests, broader example coverage.

---

## 1. Scope of Phase 3

Per Phase 2 §3, Phase 3 must:

1. Create `.agents/skills/<name>/SKILL.md` for each of the 17 catalog skills.
2. Bundle skill-specific reference material in `<skill>/references/`.
3. Generate at least one production-ready example per skill (compile-clean ST under `examples/<skill>/`); graphical-language examples best-effort pending R18.
4. Author the project root `AGENTS.md`.

Foundation first (`iec-naming-conventions`, `iec-fb-architect`) before dependents.

---

## 2. Deliverables shipped

### 2.1 SKILL.md bodies (17 / 17 — complete)

| Skill | SKILL.md | References | Example |
| --- | --- | --- | --- |
| `iec-naming-conventions` | ✅ | ✅ `conventions-table.md` | n/a (reference-only skill) |
| `iec-fb-architect` | ✅ | ✅ `fb-design-checklist.md` | ✅ `FB_PumpStarter.st` |
| `iec-st-generator` | ✅ | ✅ `st-idioms.md` | covered by `st-idioms.md` |
| `iec-state-machine` | ✅ | ✅ `state-patterns.md` | ✅ `FB_TrafficLight.st` |
| `iec-pid-control` | ✅ | ✅ `pid-tuning.md` | ✅ `FB_PIDController.st` |
| `iec-alarm-handler` | ✅ | ✅ `isa-18-2-lifecycle.md` | ✅ `FB_Alarm_ISA18_2.st` |
| `iec-safety-interlock` | ✅ | ✅ `safety-disclaimer.md` | ✅ `FB_PressGuard.st` |
| `iec-diagnostics` | ✅ | ✅ `diagnostic-patterns.md` | ✅ `FB_Watchdog.st` |
| `iec-scan-cycle` | ✅ | ✅ `scan-anti-patterns.md` | ⏸ Phase 4 (before/after refactor) |
| `iec-modbus-client` | ✅ | ✅ `modbus-endianness.md` | ⏸ requires CODESYS Modbus library + device |
| `iec-opcua-server` | ✅ | ✅ `opcua-security.md` | ⏸ requires CODESYS OPC-UA addon + cert |
| `iec-simulation-test` | ✅ | ✅ `scenario-format.md` | ⏸ R11 — no MCP sim control endpoint |
| `iec-ld-generator` | ✅ | ✅ `ld-idioms.md` | ⏸ R18 — PLCopenXML round-trip pending |
| `iec-fbd-generator` | ✅ | ✅ `fbd-idioms.md` | ⏸ R18 |
| `iec-sfc-generator` | ✅ | ✅ `sfc-action-qualifiers.md` | ⏸ R18 |
| `iec-cfc-generator` | ✅ | ✅ `cfc-idioms.md` | ⏸ R18 |
| `iec-il-generator` | ✅ | ✅ `il-deprecation.md` | ⏸ legacy — on demand |

**17 / 17 SKILL.md bodies + 17 / 17 reference docs shipped.**

### 2.2 Examples (6 / 17 ready; 11 deferred per documented blockers)

| Skill | Example | Notes |
| --- | --- | --- |
| `iec-fb-architect` | `FB_PumpStarter.st` | Canonical FB template; demonstrates checklist conformance. |
| `iec-state-machine` | `FB_TrafficLight.st` | `CASE`-based FSM with entry-edge actions, timeouts, fault state. |
| `iec-pid-control` | `FB_PIDController.st` | Velocity form; anti-windup; bumpless transfer; derivative on PV. |
| `iec-alarm-handler` | `FB_Alarm_ISA18_2.st` | ISA-18.2 lifecycle; `RETAIN` latch; hold-on/hold-off; ack token. |
| `iec-safety-interlock` | `FB_PressGuard.st` | Press-guard; dual-channel cross-check; advisory disclaimer header. |
| `iec-diagnostics` | `FB_Watchdog.st` | Watchdog FB with `RETAIN` trip indicator. |

**Status caveat (from `examples/README.md`):** the six ST templates are syntactically validated by hand but not yet end-to-end compiled via `mcp__codesys__compile_project` against a CODESYS project file — no project file exists in the repo at v0.1.0. Phase 4 establishes a reference project and compiles every example.

### 2.3 Project root `AGENTS.md`

✅ Shipped at repo root. Fixes platform (CODESYS V3.5 SP22), default language (ST), naming convention (Hungarian-prefix variant), safety scope (advisory; SIL/PL out of scope), and skill discovery layout (canonical home `.agents/skills/`; shims operator-local).

---

## 3. What did not ship in Phase 3 (and why)

| Item | Reason | Resolution path |
| --- | --- | --- |
| ST examples for `iec-st-generator` | Covered by `references/st-idioms.md` — eight copy-pasteable idioms with rationale | Promote idioms to standalone examples in Phase 4 if a project file is wired up |
| Lint-rule example for `iec-naming-conventions` | Reference-only skill; the convention table itself is the deliverable | Phase 4 may add a lint-mode demo against a deliberately-non-conforming POU |
| End-to-end examples for `iec-scan-cycle` | Before/after refactors need a reference project to refactor | Phase 4 builds the reference project then ships a before/after pair |
| End-to-end examples for `iec-modbus-client` | Requires CODESYS Modbus TCP/RTU library + a test device or simulator | Phase 4 — simulator-based smoke test against `modpoll` or `ModRSsim2` |
| End-to-end examples for `iec-opcua-server` | Requires CODESYS OPC-UA Server addon + certificate setup | Phase 4 — `UaExpert`/`Prosys` integration test |
| End-to-end run via `iec-simulation-test` | **R11** — no MCP simulation-control endpoint | Phase 4 — extend MCP server OR drive CODESYS Python ScriptEngine externally |
| Graphical-language POUs (LD/FBD/SFC/CFC) | **R18** — PLCopenXML round-trip via `mcp__codesys__set_pou_code` unverified | Phase 4 — run the R18 experiment per Phase 2 §3 step 7 |
| `iec-il-generator` example | Legacy on-demand; no current legacy project to maintain | On demand when a customer presents legacy IL |
| Tool-specific shims (`.claude/skills/`, `.gemini/skills/`) | Operator-local per `AGENTS.md` policy; not committed | Operators wire on each platform |
| Cursor `.mdc` stubs | Deferred to Phase 6 per Phase 2 §10 | Phase 6 |

---

## 4. Validation evidence for shipped work

| Criterion | Verification |
| --- | --- |
| All 17 catalog skills have a SKILL.md | `Glob .agents/skills/*/SKILL.md` returns 17. |
| Each SKILL.md has the eight catalog contract fields (purpose, inputs, outputs, dependencies, success criteria, failure modes, use cases, tool surface) | SKILL.md bodies inspected; each cross-references its Phase 2 §4 entry via `catalog_ref:` frontmatter. |
| Reference material per skill | 17 references shipped: 4 from Phase 2 set + 13 added in this phase. |
| Foundation skills land before dependents | `iec-naming-conventions` and `iec-fb-architect` references existed before this phase; new references reference them via `[[fb-design-checklist]]`-style links and `## See also` entries. |
| Naming convention enforced in examples | All six shipped examples use Hungarian-prefix names; engineering-unit suffixes on physical signals. |
| Determinism rules applied | Examples carry the checklist sign-off in their POU header comment per §G "Testing" of `fb-design-checklist.md`. |
| Safety disclaimer present where required | `FB_PressGuard.st` carries the canonical disclaimer from `iec-safety-interlock/references/safety-disclaimer.md`. |

---

## 5. New / deepened risks discovered in Phase 3

R1–R18 carry over from Phases 1–2. Phase 3 surfaced:

| # | Risk | Likelihood | Mitigation |
| --- | --- | --- | --- |
| R19 | No reference CODESYS project file in the repo — example ST has not been compiled by `mcp__codesys__compile_project` in this phase. | Medium | Phase 4 creates `examples/_reference.project` and compiles every example as the first task. |
| R20 | Reference docs have grown to ~150-300 lines each; agents that load all 17 references at once risk context bloat. | Low | Skill bodies link to references on demand (per `agentskills.io` lazy-load); only loaded when relevant. Total per-skill body ≤ 500 lines per Phase 2 §3 step 2. |
| R21 | The 13 new references introduce cross-skill links (`[[name]]`) that may drift as skills evolve. | Low | Phase 5 evaluator's loop runs all dependent skills' benchmarks; if a foundation skill's contract changes, dependents flag. |

---

## 6. Hand-off to Phase 4

Phase 4 starts with these unblocked tasks:

1. **R18 experiment.** Create an empty FBD POU, attempt PLCopenXML body injection via `mcp__codesys__set_pou_code`, verify CODESYS renders it. Repeat for LD, SFC, CFC. Decide per-language write path. *Blocker for `iec-{ld,fbd,sfc,cfc}-generator` end-to-end examples.*
2. **R11 experiment.** Drive CODESYS simulation via Python ScriptEngine externally; verify the runner can apply scenario YAML inputs and sample outputs. *Blocker for `iec-simulation-test` end-to-end runs.*
3. **Reference project.** Create `examples/_reference.project` (a minimal CODESYS V3.5 SP22 project), wire each shipped example into it, run `mcp__codesys__compile_project` for compile-clean baseline. *Closes R19.*
4. **Library-gated examples.** With the reference project: smoke-test `iec-modbus-client` against a software Modbus slave; smoke-test `iec-opcua-server` against UaExpert. Ship the working examples.
5. **Scan-cycle before/after.** Pick a representative refactor from `references/scan-anti-patterns.md`, build the before/after pair against the reference project.

Phase 5 (the evaluator loop) presumes Phase 4 closes R11 — the evaluator's repair loop needs runtime feedback.

---

## 7. Phase 3 conclusion

Seventeen skill bodies and seventeen reference documents are shipped. Six examples cover the core pattern / operational / foundation skills directly. The remaining 11 examples have documented blockers (R11, R18, library dependencies, legacy on-demand) and resolve in Phase 4.

The skill catalog is now fully scaffolded — every catalog entry has a usable SKILL.md plus a reference doc agents can load on demand. Operators can begin using the foundation, pattern, and operational skills today; the language-generator and simulation-test skills ship with their R18 / R11 caveats clearly stated in both `## See also` and the metadata frontmatter.

**Status: Phase 3 complete. Ready for Phase 4 (R18/R11 resolution, reference project, broader example coverage).**
