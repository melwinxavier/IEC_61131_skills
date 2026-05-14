# Phase 6 — Tool-Specific Shims and Deferred Skills

> Status: **Phase 6 v0.1.0 — complete.** Cursor / Copilot / OpenCode integration shims shipped for every skill. `iec-st-generator` promoted from references-only to a runnable example. Two deferred skills (`iec-motion-control`, `iec-hardware-abstraction`) added — catalog grows from 18 to 20.
> Date: 2026-05-14
> Predecessor: `docs/phase5-evaluator-loop.md`
> Successor: Phase 7 — library packaging + deterministic-execution review surface (the last two items from Phase 2 §11).

---

## 1. Scope of Phase 6

Phase 6 picks up the items Phase 2 §10 and §11 deferred:

1. Cursor `.cursor/rules/*.mdc` per-skill shims with `applyTo` globs.
2. GitHub Copilot root + path-scoped instructions.
3. OpenCode subagent-mode wrapper for `iec-evaluator` (`mode: subagent`,
   `permission.edit: deny`).
4. Promote `iec-st-generator` from references-only to a runnable example.
5. Add `iec-motion-control` skill (deferred Phase 2 §11).
6. Add `iec-hardware-abstraction` skill (deferred Phase 2 §11).

None of these depend on the Phase-4 MCP profile fix; Phase 6 is
pure documentation + skill authoring.

---

## 2. Deliverables shipped

### 2.1 Cursor shims — `.cursor/rules/`

| File | Skill | Pattern |
| --- | --- | --- |
| `iec-fb-architect.mdc` | Foundation | One-line `description` + `globs` + body pointing at SKILL.md |
| `iec-naming-conventions.mdc` | Foundation | Same |
| `iec-st-generator.mdc` | Pattern | Same |
| `iec-ld-generator.mdc` | Language | Same + R18 caveat in body |
| `iec-fbd-generator.mdc` | Language | Same + R18 |
| `iec-sfc-generator.mdc` | Language | Same + R18 |
| `iec-cfc-generator.mdc` | Language | Same + R18 |
| `iec-il-generator.mdc` | Legacy | Same |
| `iec-state-machine.mdc` | Pattern | Same |
| `iec-alarm-handler.mdc` | Operational | Same |
| `iec-pid-control.mdc` | Pattern | Same |
| `iec-safety-interlock.mdc` | Operational | Same + advisory note |
| `iec-diagnostics.mdc` | Operational | Same |
| `iec-scan-cycle.mdc` | Quality | Same |
| `iec-modbus-client.mdc` | Communication | Same |
| `iec-opcua-server.mdc` | Communication | Same |
| `iec-simulation-test.mdc` | Quality | Same + R11 caveat + extended glob to include `tests/scenarios/*.yml` |
| `iec-evaluator.mdc` | Quality | Same + extended glob + R11 caveat |
| `iec-motion-control.mdc` | New (deferred) | Same |
| `iec-hardware-abstraction.mdc` | New (deferred) | Same |

**Total: 20 shims**, one per skill in the now-20-skill catalog. Each
is ≤ 12 lines. The `description` field mirrors the SKILL.md frontmatter
so Cursor's auto-attach picks up the same triggers as Claude Code.

Cursor docs: `.cursor/rules/README.md` documents the pattern, when to
update (only when a skill's `description` changes), and the operator-local
status (operators add to `.gitignore` per project policy).

### 2.2 GitHub Copilot — `.github/`

| File | Role |
| --- | --- |
| `copilot-instructions.md` (root) | Project-wide rules; points at AGENTS.md; lists "do" / "don't" plus file-type associations |
| `instructions/iec.instructions.md` (path-scoped with `applyTo: "**/*.st,**/*.scl,**/*.iecst,**/*.exp"`) | Auto-attached while editing PLC source; carries the naming table, determinism rules, header comment template, ST idioms, anti-patterns to refuse |

The root file is the entry; the path-scoped one is the body Copilot
loads when actually editing PLC code. The split mirrors the agentskills.io
SKILL.md / references pattern.

### 2.3 OpenCode subagent — `.opencode/subagents/iec-evaluator.md`

`mode: subagent` + `permission.edit: deny` per Phase 2 §10:

- `context: fork` keeps the rubric application off the main thread.
- `Bash` permitted because the evaluator runs
  `tests/runners/scenario_runner.py` for test evidence.
- `Edit` denied — the subagent's scoring is read-only by construction;
  repairs go through the main agent and the matching skill.
- Output is a structured JSON scorecard.

### 2.4 `iec-st-generator` runnable example — `examples/iec-st-generator/`

| File | What |
| --- | --- |
| `FB_RampGen.st` | Production-grade ramp generator demonstrating six idioms from `st-idioms.md`: edge detection, FB_init, epsilon comparison, bounded arithmetic, explicit fault output, single output-write-per-scan |
| `FB_RampGen_FB_init.method` | `FB_init` body for cold-boot vs online-change discrimination |
| `README.md` | Skill-anchor table, FB design checklist mapping, expected evaluator scores |

Scenario added at `tests/scenarios/st_generator_ramp.yml` covering:
- Step setpoint with monotonic arrival.
- Mid-ramp reversal.
- Rate-disabled case (`r_RampRate <= 0` → immediate jump).
- Reset edge.

Examples directory tally:
- Phase 3: 6 examples (fb-architect, state-machine, pid, alarm-handler, safety-interlock, diagnostics).
- Phase 4: +1 (scan-cycle before/after pair).
- **Phase 6: +1 (st-generator). Now 8 example folders.**

### 2.5 Two new skills — catalog grows to 20

#### `iec-motion-control`

- Anchored on PLCopen Motion Control Part 1 (`MC_Power`,
  `MC_MoveAbsolute`, `MC_Home`, etc.) and its standardized axis
  state model (Disabled → Standstill → DiscreteMotion etc.).
- Reference doc covers the 8-state model with transition diagram,
  per-FB valid-state table, buffer modes, error codes, vendor variation
  matrix (CODESYS SoftMotion / Beckhoff TF5000 / B&R ACOPOS / Schneider PacDrive),
  the homing sub-state machine, and the synchronization sync-window
  pattern.
- Requires the vendor's PLCopen MC library (hard gate; refuses to stub).
- Depends on `iec-fb-architect`, `iec-state-machine`,
  `iec-alarm-handler`, `iec-naming-conventions`.

#### `iec-hardware-abstraction`

- HAL between physical I/O (vendor / fieldbus / direct-mapped
  `AT %I*` / `%Q*`) and application logic.
- Engineering-side struct is the variant-invariant contract; one HAL
  implementation per hardware variant (Simulator / Bench / Production_v1
  / Production_v2).
- Reference doc covers: engineering struct templates, compile-time
  variant switch via `CONSTANT`, validity flag conventions
  (`b_*_Valid` / `b_*_Stale` / `b_*_OutOfRange`), write-side
  acknowledgments, simulator-first build order, integration with
  the comms skills (HAL sits above Modbus / OPC-UA, below application).
- Promoted from Phase 2 §11 "strong overlap with `iec-fb-architect`"
  because multi-target projects benefit from an explicit layer.

### 2.6 Updated AGENTS.md

- Phase 6 doc pointer added.
- The skill discovery table already covers Cursor / Copilot / OpenCode
  (added in Phase 2); this phase populates the directories named there.

---

## 3. What did not ship

Nothing that was in scope for Phase 6. The MCP-blocker items
(reference project, R18 / R11 experiments, library-gated examples)
remain in their Phase 4 status — they don't roll into Phase 6 by
design.

---

## 4. Validation evidence

| Criterion | Verification |
| --- | --- |
| Each of the 20 skills has a `.cursor/rules/<skill>.mdc` | `Glob .cursor/rules/iec-*.mdc` returns 20. |
| Cursor shim description matches SKILL.md description | Each shim's `description` frontmatter is paraphrased from the SKILL.md frontmatter (one-line summary form). |
| Copilot root + path-scoped files present | `.github/copilot-instructions.md` + `.github/instructions/iec.instructions.md` exist; root points at AGENTS.md; path-scoped declares `applyTo` glob. |
| OpenCode subagent enforces read-only | `permission.edit: deny` set; bash allowed only to run scenario_runner.py. |
| `iec-st-generator` example compiles syntactically | Same level of hand-check as the 6 Phase-3 examples; full compile follows the Phase-4 §1 MCP fix. |
| `iec-st-generator` example scenario valid YAML | Conforms to schema v0.1 from `iec-simulation-test/references/scenario-format.md`. |
| Two new skills follow agentskills.io spec | Same frontmatter sections as the prior 18; SKILL.md body order matches; both have a `references/<file>.md` companion. |
| Skill catalog grew from 18 to 20 | `iec-motion-control` + `iec-hardware-abstraction` added; both deferred-from-Phase-2-§11. |
| Examples directory grew from 7 to 8 folders | `iec-st-generator/` added. |

---

## 5. Catalog as of end-of-Phase-6

```
.agents/skills/                                                          (20 skills)
├── iec-fb-architect/         (foundation)
├── iec-naming-conventions/   (foundation)
├── iec-st-generator/         (language — promoted to runnable example in P6)
├── iec-ld-generator/         (language — R18-gated)
├── iec-fbd-generator/        (language — R18-gated)
├── iec-sfc-generator/        (language — R18-gated)
├── iec-cfc-generator/        (language — R18-gated, CODESYS-only)
├── iec-il-generator/         (language — legacy / deprecated)
├── iec-state-machine/        (pattern)
├── iec-alarm-handler/        (operational)
├── iec-pid-control/          (pattern)
├── iec-safety-interlock/     (operational, advisory only)
├── iec-diagnostics/          (operational)
├── iec-scan-cycle/           (quality — analyzer)
├── iec-modbus-client/        (communication)
├── iec-opcua-server/         (communication)
├── iec-simulation-test/      (quality — test runner, R11-gated)
├── iec-evaluator/            (quality — scoring / repair loop, Phase 5)
├── iec-motion-control/       (deferred from Phase 2 §11, added Phase 6)
└── iec-hardware-abstraction/ (deferred from Phase 2 §11, added Phase 6)
```

Every skill has SKILL.md + references/ + Cursor shim. Eight have
runnable examples. Six have scenario YAMLs.

---

## 6. Hand-off to Phase 7

Phase 7 ships the **final** two items from the original deferral list:

1. `iec-library-packaging` — versioning + CODESYS-library-export
   semantics. Phase 2 §11 said "defer until v0.1 produces the first
   reusable library worth packaging" — the project now has 8 runnable
   examples, so the criterion is met.
2. **Decide** whether `iec-deterministic-execution` warrants a standalone
   review surface, or whether the determinism line-items across every
   skill's success criteria (e.g. `fb-design-checklist.md` §C) are
   sufficient. Phase 2 §11 noted: *"Promoted only if a dedicated review
   surface is needed."* Phase 7 makes the call.

Phase 7 unblocks immediately — like Phase 6, it does not depend on
the MCP profile fix.

After Phase 7, the original 17-skill catalog (now 20-skill) is fully
shipped, the tooling shims are in place, the evaluator + repair loop
exists, and the only outstanding work is the runtime closure (Phase
4 §1 MCP fix → R19 → R18 → R11 → end-to-end evaluator runs).

---

## 7. Phase 6 conclusion

Twenty skills, four tool-specific shim families, two new deferred skills
shipped, one new runnable example. The project is now usable from
Claude Code (native), Cursor, Copilot, and OpenCode without
re-litigating where the canonical body lives — each tool's shim points
at `.agents/skills/<name>/SKILL.md`.

**Status: Phase 6 v0.1.0 — complete. Phase 7 unblocked (no MCP dependency).**
