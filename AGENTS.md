# AGENTS.md

Persistent project context for AI coding agents. Loaded automatically by Claude Code, OpenAI Codex, Cursor, GitHub Copilot, Gemini CLI, OpenCode, Aider, JetBrains Junie, Zed, and any other tool that honors the [agents.md](https://agents.md/) convention.

This file is the source of truth for project-wide rules. Skill bodies, subagent definitions, and tool-specific configs reference it; they do not redefine its content.

---

## Project

**Purpose.** A portable IEC 61131-3 skill library for AI coding agents. Skills generate, refactor, evaluate, and test PLC code (Function Blocks, state machines, alarms, PID, safety interlocks, communications) across CODESYS and any IEC-61131-3-compatible runtime.

**Phase docs.**
- `docs/phase1-skill-architectures.md` — analysis of agentic skill architectures; format decision (agentskills.io spec).
- `docs/phase2-skill-catalog.md` — 17-skill catalog with contracts, dependency graph, risks.
- `docs/phase3-skill-implementation.md` — Phase 3 status: SKILL.md bodies + references shipped; 6 examples; what defers to Phase 4 (R11, R18, library-gated).
- `docs/phase4-experiments-and-reference-project.md` — Phase 4 v0.1.0: scan-cycle before/after + test harness skeleton (6 scenario YAMLs + compile-only runner + R11 driver design). Reference project / R18 / R11 end-to-end gated on a one-character `~/.claude.json` profile fix the operator applies.
- `docs/phase5-evaluator-loop.md` — Phase 5 v0.1.0: 18th skill `iec-evaluator` shipped (SKILL.md + evaluation-rubric.md + repair-loop.md). Runnable repair loop gated on R11 closure; design holds independently.
- `docs/phase6-tool-shims-and-deferred-skills.md` — Phase 6 v0.1.0: 20 Cursor `.mdc` shims, Copilot root+path-scoped instructions, OpenCode subagent for evaluator, `iec-st-generator` runnable example, two new skills (`iec-motion-control`, `iec-hardware-abstraction`). Catalog grew 18 → 20.
- `docs/phase7-packaging-and-deterministic-surface.md` — Phase 7 v0.1.0: final two skills shipped — `iec-library-packaging` and `iec-deterministic-execution`. Catalog reaches **22 skills**. ULTRA PLAN catalog work complete; only Phase-4 runtime closure remains.
- **Post-plan addition** (2026-05-14): `iec-orchestrator` — meta-skill (23rd) that decomposes high-level requests into sequenced calls through the 22 specialized skills. Deployed across all four AI tools — Claude Code (native), Codex (native), Cursor (`.cursor/rules/iec-orchestrator.mdc`), OpenCode (`.opencode/subagents/iec-orchestrator.md` planner subagent). Eight canonical workflow recipes in `iec-orchestrator/references/workflow-recipes.md`.

---

## Setup

**CODESYS.** V3.5 SP22 at `C:\Program Files\CODESYS 3.5.22.10\CODESYS\Common\CODESYS.exe`. Profile name: `CODESYS V3.5 SP22`.

**MCP server.** The `codesys` MCP server (`@codesys/mcp-toolkit`, johannesPettersson80) is registered at local scope. Tools available under `mcp__codesys__*`:
- `mcp__codesys__open_project`, `mcp__codesys__create_project`, `mcp__codesys__save_project`
- `mcp__codesys__create_pou` (supports `language: ST | LD | FBD | SFC | IL | CFC`)
- `mcp__codesys__create_method`, `mcp__codesys__create_property`
- `mcp__codesys__set_pou_code`
- `mcp__codesys__compile_project`

**Known MCP gaps.**
- No simulation-control endpoint → blocks `iec-simulation-test` end-to-end (tracked as risk R11).
- Graphical-language body injection via `mcp__codesys__set_pou_code` (LD/FBD/SFC/CFC PLCopenXML) is unverified (risk R18). Phase 4 runs the verification experiment.

---

## Skill discovery

**Canonical home:** `.agents/skills/<name>/SKILL.md` (agentskills.io specification). All 17 skills live here.

**Tool-specific shims (operator runs these manually on each platform):**

| Tool | Path | How |
|---|---|---|
| Claude Code | `.claude/skills/` | Symlink or directory junction → `.agents/skills/`. Windows: `mklink /J .claude\skills .agents\skills` (no admin needed). |
| Gemini CLI | `.gemini/skills/` | Same pattern. |
| OpenCode | `.opencode/skills/` | Same pattern. |
| Cursor | `.cursor/rules/` | Per-skill `.mdc` stub pointing to `.agents/skills/<name>/SKILL.md` (Phase 6). |
| Codex | `.agents/skills/` | Native — no shim. |
| Copilot | `.github/instructions/` | `iec.instructions.md` with `applyTo: "**/*.st,**/*.scl,**/*.iecst"` referencing this file (Phase 6). |

Operator note: shims are not committed by default — set them up locally for each tool.

---

## Code style

### Default language

**Structured Text (ST)** for all new code unless the task explicitly requests another IEC 61131-3 language. ST round-trips reliably through `mcp__codesys__set_pou_code`; graphical languages depend on PLCopenXML round-trip (R18, pending Phase 4).

### Naming convention (Hungarian-prefix variant)

| Prefix | Scope | Example |
|---|---|---|
| `i_` | Physical input | `i_PressureSensor_bar` |
| `q_` | Physical output | `q_PumpRun` |
| `b_` | Boolean (internal) | `b_AlarmAck` |
| `n_` | Integer counter | `n_RetryCount` |
| `r_` | Real / setpoint | `r_Setpoint_degC` |
| `t_` | TIME | `t_DebounceDelay` |
| `s_` | STRING | `s_RecipeName` |
| `dt_` | DT / TOD | `dt_FaultTimestamp` |
| `FB_` | Function Block type | `FB_PIDController` |
| `ST_` | STRUCT type | `ST_AlarmRecord` |
| `E_` | ENUM type | `E_PumpState` |
| `IF_` | Interface type | `IF_Resettable` |

Suffixes for engineering units on physical signals: `_bar`, `_degC`, `_rpm`, `_m_s`, `_ms`, `_pct`, `_kW`. Skill `iec-naming-conventions` enforces this; exceptions go in `references/conventions-table.md`.

### Determinism rules (apply to every POU)

- No recursion.
- No unbounded loops. Every `WHILE`/`REPEAT` has a strictly-decreasing variant; every `FOR` has a compile-time-constant or input-bounded upper limit.
- No dynamic memory allocation.
- No floating-point equality (`r_A = r_B`); use epsilon comparison.
- Outputs written exactly once per scan in normal control flow.
- `FB_init` initializes any state that must be defined on the first cycle.
- Long-running operations (file I/O, network) are non-blocking with explicit state machines.

### Comments

- Header comment on every POU: purpose, author/date, revision history (terse).
- Inline comments only for non-obvious WHY (hidden constraints, workarounds, safety invariants). Do not narrate the code.
- Safety-related blocks carry an explicit `(* SAFETY: ... *)` marker.
- IL POUs (legacy) carry a deprecation header per `iec-il-generator`.

---

## Testing

**Benchmark scenarios.** Live under `tests/scenarios/<name>.yml`; runners under `tests/runners/`. Phase 4 builds these out alongside the `iec-simulation-test` skill.

**Compile gate.** Every POU emitted by a skill must compile cleanly via `mcp__codesys__compile_project`. Skills surface compiler errors back to the user verbatim — do not paraphrase.

**Phase 5 evaluator.** The (forthcoming) `iec-evaluator` skill scores generated FBs 0–10 across correctness, reliability, safety, maintainability, reusability, readability, robustness, performance, modularity, and agent-compatibility. Repair loop: generate → test → evaluate → improve → re-test, until ≥9/10.

---

## Safety scope

**Functional safety (SIL/PL) is out of scope.** The `iec-safety-interlock` skill is *advisory only*; it produces interlock logic with safety-aligned conventions (de-energize-to-safe, dual-channel cross-check, explicit reset) but **does not constitute SIL/PL certification**. SIL-2/3 / PLd/PLe applications require a TÜV-approved safety toolchain (CODESYS Safety, Pilz, Sick, etc.) per IEC 61508 / IEC 62061 / ISO 13849.

Every emitted POU from `iec-safety-interlock` carries a header comment stating this limitation.

---

## PR / commit guidelines

- One skill per PR when adding new skills. One example per PR when adding examples.
- PR description includes:
  - Which skill changed.
  - For new skills: link to the relevant Phase 2 §4 catalog entry.
  - Compile result (pass / fail with errors).
  - Benchmark results if `iec-simulation-test` covers the change.
- Commit messages reference the skill by name (`iec-pid-control: add anti-windup back-calculation`).
- Do not commit tool-specific shim symlinks (`.claude/skills/`, `.gemini/skills/`) — operator-local.
- Do not commit `.codesys-cache/` or compiled artifacts.

---

## Directory layout

```
IEC_61131_skills/
├── AGENTS.md                            ← this file
├── LICENSE
├── docs/
│   ├── phase1-skill-architectures.md
│   ├── phase2-skill-catalog.md
│   └── ...
├── .agents/skills/                      ← canonical skills (23)
│   ├── iec-fb-architect/                  (foundation)
│   ├── iec-naming-conventions/            (foundation)
│   ├── iec-st-generator/                  (language)
│   ├── iec-ld-generator/                  (language; R18-gated)
│   ├── iec-fbd-generator/                 (language; R18-gated)
│   ├── iec-sfc-generator/                 (language; R18-gated)
│   ├── iec-cfc-generator/                 (language; R18-gated, CODESYS-only)
│   ├── iec-il-generator/                  (language; legacy)
│   ├── iec-state-machine/                 (pattern)
│   ├── iec-alarm-handler/                 (operational)
│   ├── iec-pid-control/                   (pattern)
│   ├── iec-safety-interlock/              (operational; advisory only)
│   ├── iec-diagnostics/                   (operational)
│   ├── iec-scan-cycle/                    (quality; analyzer)
│   ├── iec-modbus-client/                 (communication)
│   ├── iec-opcua-server/                  (communication)
│   ├── iec-simulation-test/               (quality; R11-gated)
│   ├── iec-evaluator/                     (quality; 10-criterion + repair loop, Phase 5)
│   ├── iec-motion-control/                (advanced; Phase 6)
│   ├── iec-hardware-abstraction/          (architecture; Phase 6)
│   ├── iec-library-packaging/             (release; Phase 7)
│   ├── iec-deterministic-execution/       (cross-cutting auditor; Phase 7)
│   └── iec-orchestrator/                  (meta; cross-tool — Claude Code / Codex / Cursor / OpenCode)
├── .cursor/rules/                       ← 23 .mdc shims (Phase 6/7 + orchestrator)
├── .github/                             ← copilot-instructions.md + path-scoped (Phase 6)
├── .opencode/subagents/                 ← evaluator subagent (Phase 6)
├── examples/                            ← 8 runnable example folders
├── tests/                               ← 7 scenario YAMLs + runner skeleton (Phase 4)
└── docs/                                ← 7 phase docs (phases 1–7)
```

---

## When in doubt

- **Ambiguous IEC version?** Target IEC 61131-3 3rd edition (2013).
- **Ambiguous platform?** Target CODESYS V3.5 SP22 (the project default).
- **Cross-skill conflict?** The skill body wins over the brief; the brief wins over assumptions; assumptions are surfaced to the user, never hidden.
- **Disagreement with this file?** Update this file in the same PR — do not silently work around it.
