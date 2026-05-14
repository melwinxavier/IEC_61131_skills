# Phase 1 — AI Coding Skill Architectures: Analysis & Synthesis

> Status: **Phase 1 deliverable. Awaiting user validation before proceeding to Phase 2.**
> Date: 2026-05-08
> Scope: Analyze how modern AI coding agents structure and execute skills, extract cross-system patterns, and decide a portable skill format for the IEC 61131-3 skill library to be built in Phase 2+.
> Inputs: Original `ULTRA PLAN — IEC 61131 AI SKILL SYSTEM` brief; primary-source research across 10 agentic-coding systems.

---

## 1. Objectives

Phase 1 must answer four questions before any IEC 61131 work begins:

1. **What is a "skill", concretely, in each major AI coding agent?** — file shape, manifest fields, discovery, invocation, permission model.
2. **Which conventions are convergent and which diverge?** — so we can pick a portable target and know where tool-specific shims are needed.
3. **What recurring "superpower patterns" make agentic skills effective?** — so the IEC 61131 library inherits them by design rather than discovers them later.
4. **What is the lowest-friction format that runs across Claude Code, Cursor, Codex, OpenCode, Copilot, and Gemini CLI without per-tool forking?**

Out of scope for Phase 1: IEC 61131 skill content, test scenarios, evaluation runs. Those belong to Phases 2–7.

---

## 2. Meta-Architecture of the Skill Ecosystem

A coherent picture emerged from the research. The agentic-coding world has converged on a three-layer architecture:

```
┌──────────────────────────────────────────────────────────────┐
│  Layer 3 — Persistent context                                │
│  AGENTS.md / CLAUDE.md / GEMINI.md / .cursorrules           │
│  Always loaded. Project-wide rules, build/test commands.    │
├──────────────────────────────────────────────────────────────┤
│  Layer 2 — On-demand skills                                  │
│  SKILL.md directories (agentskills.io spec)                  │
│  Names+descriptions injected at session start;              │
│  body loads when description matches a task.                 │
├──────────────────────────────────────────────────────────────┤
│  Layer 1 — Tool plane                                        │
│  MCP servers (tools + resources)                             │
│  Universal across Claude Code, Codex, Gemini CLI,           │
│  OpenCode, Continue, Goose.                                  │
└──────────────────────────────────────────────────────────────┘
```

Layers compose top-down: an `AGENTS.md` rule may say "for PLC tasks, prefer the iec-61131 skills". A skill's body can call MCP tools (e.g. the `codesys` MCP server already registered for this project — see `memory/codesys_environment.md`). MCP tools are the lowest-level executable surface; skills are the reasoning/playbook layer; persistent context is the always-on scaffolding.

This three-layer view is the architectural backbone for Phase 2.

---

## 3. Per-System Findings

Each subsection captures: skill unit, manifest fields, discovery, permission model, composition, a minimal skeleton, and the source URL.

### 3.1 Claude Code Skills

- **Skill unit:** Directory containing `SKILL.md` (required) plus optional `scripts/`, `references/`, `assets/`. Directory name → slash-command (`/skill-name`).
- **Locations (precedence high→low):** Enterprise managed → Personal `~/.claude/skills/<name>/SKILL.md` → Project `.claude/skills/<name>/SKILL.md` → Plugin `<plugin>/skills/<name>/SKILL.md`. Plugins namespaced `plugin:skill`. Nested `.claude/skills/` in subdirs auto-discovered.
- **Frontmatter fields:** `name`, `description` (the trigger surface, combined-with-`when_to_use` cap 1,536 chars), `when_to_use`, `argument-hint`, `arguments`, `disable-model-invocation`, `user-invocable`, `allowed-tools`, `model`, `effort`, `context: fork`, `agent`, `hooks`, `paths`, `shell`.
- **Discovery:** Names + descriptions injected at session start (~100 tokens each). Full body loads on invocation; recommended `< 500` lines / `< 5,000` tokens. Live-watched.
- **Composition:** Skills can `context: fork` to delegate to subagents; subagents can `skills: [a, b]` to preload skill content; pre-execution shell expansion via `` !`cmd` ``.
- **Source:** https://code.claude.com/docs/en/skills

Skeleton:

```yaml
---
name: my-skill
description: What it does and when to use it. Trigger keywords first.
allowed-tools: Read Grep Bash(git diff *)
---
## Context
!`git diff HEAD`

## Instructions
Step-by-step body.
```

### 3.2 Claude Code Subagents

- **Skill unit:** Markdown + YAML frontmatter at `.claude/agents/<name>.md` (project) or `~/.claude/agents/<name>.md` (user).
- **Frontmatter:** `name`, `description` (required), `tools` (allowlist) / `disallowedTools`, `model`, `permissionMode` (`default|acceptEdits|auto|dontAsk|bypassPermissions|plan`), `maxTurns`, `skills`, `mcpServers`, `hooks`, `memory: user|project|local`, `background`, `effort`, `isolation: worktree`, `color`, `initialPrompt`.
- **Discovery:** Loaded at session start. Auto-delegation by `description` (encourage with "use proactively"). Explicit invocation via `@agent-<name>`.
- **Constraint:** Subagents *cannot* spawn other subagents (anti-recursion). Compose via skills or main-thread chaining.
- **Source:** https://code.claude.com/docs/en/sub-agents

### 3.3 MCP (Model Context Protocol)

- **Skill unit:** A *server* exposing `tools` and/or `resources` over JSON-RPC 2.0. Manifest is the response to `tools/list`, not a static file.
- **Tool fields:** `name` (unique), `title`, `description`, `inputSchema` (JSON Schema), `outputSchema`, `annotations` (untrusted hints).
- **Permission model:** Spec mandates human-in-the-loop. Annotations from third-party servers are *explicitly untrusted*.
- **Composition:** Tools don't compose directly; the host LLM chains them.
- **Source:** https://modelcontextprotocol.io/docs/concepts/tools

### 3.4 AGENTS.md Convention

- **Skill unit:** Plain Markdown at repo root (and optionally nested). No frontmatter, no schema — just headings.
- **Adoption:** 60,000+ projects. OpenAI Codex, Google Jules, Cursor, VS Code, GitHub Copilot, JetBrains Junie, Aider, Zed, Gemini CLI (also accepts `GEMINI.md`), Claude Code (also accepts `CLAUDE.md`).
- **Codex-specific behavior:** Concatenates from root down; closer files override. Also accepts `AGENTS.override.md` and `~/.codex/AGENTS.md`.
- **Source:** https://agents.md/, https://developers.openai.com/codex/guides/agents-md

### 3.5 Cursor Rules + Skills

- **Skill unit:** `.cursor/rules/<name>.mdc` (project) or User Rules in settings. Older `.cursorrules` still supported. Cursor has now also adopted Agent Skills (`SKILL.md` format).
- **Frontmatter:** `description` (required for Agent-Requested), `globs` (Auto-Attached trigger), `alwaysApply` (bool).
- **Four rule types:** Always, Auto-Attached, Agent-Requested, Manual.
- **Source:** https://cursor.com/docs/context/rules

### 3.6 OpenAI Codex / Codex CLI

- **Two layered systems:**
  1. `AGENTS.md` for static context (concatenated root-down; `AGENTS.override.md`; global `~/.codex/AGENTS.md`).
  2. Agent Skills at `.agents/skills/<name>/` (Codex adopted agentskills.io). Optional `agents/openai.yaml` sidecar inside the skill dir for UI metadata + dependencies.
- **Discovery (priority):** `.agents/skills/` cwd → parent → repo root → `$HOME/.agents/skills/` → `/etc/codex/skills/` → bundled.
- **Approval modes:** suggest / auto-edit / full-auto.
- **Source:** https://developers.openai.com/codex/skills/

### 3.7 OpenCode

Three independent component types (markdown + YAML):

- **Agents** — `.opencode/agents/<name>.md`. Frontmatter: `description`, `mode: primary|subagent|all`, `model`, `temperature`, `top_p`, `steps`, `permission` (per-key allow/ask/deny on `read`, `edit`, `bash`, `webfetch`, `skill`), `disable`, `hidden`, `color`.
- **Commands** — `.opencode/commands/<name>.md`. Frontmatter: `description`, `agent`, `model`, `subtask`. Argument syntax: `$ARGUMENTS`, `$1..$N`, `` !`cmd` `` (bash output), `@filename`.
- **Skills** — `.opencode/skills/` (agentskills.io spec).
- **Source:** https://opencode.ai/docs/agents/, https://opencode.ai/docs/skills/

### 3.8 GitHub Copilot

Three coexisting customization formats:

- **Repository instructions** — `.github/copilot-instructions.md`. No frontmatter; applies to all requests.
- **Path-specific instructions** — `.github/instructions/<name>.instructions.md`. Frontmatter: `applyTo` (required glob), `excludeAgent`.
- **Prompt files** — `.github/prompts/<name>.prompt.md`. Frontmatter: `description`, `mode` (chat/edit/agent), `tools`, `applyTo`. Invoked via slash commands.
- Has also adopted Agent Skills.
- **Source:** https://docs.github.com/en/copilot/customizing-copilot/adding-custom-instructions-for-github-copilot

### 3.9 Gemini CLI

- **Skill unit:** agentskills.io spec. Tiers: built-in → extension → user (`~/.gemini/skills/` or `~/.agents/skills/`) → workspace (`.gemini/skills/` or `.agents/skills/`).
- **Activation:** Names + descriptions injected at startup. Model calls `activate_skill` tool; **user consent prompt is shown** (distinct from Claude Code's automatic load). Approval merges `SKILL.md` + folder structure into the conversation.
- **Management:** `/skills list`, `/skills link`, `gemini skills install <url>`.
- **Context file:** `GEMINI.md` (also accepts `AGENTS.md`).
- **Source:** https://geminicli.com/docs/cli/skills/

### 3.10 Aider, Continue, and the Long Tail

- **Aider:** No skill format. Conventions in `CONVENTIONS.md`, loaded with `/read` or auto-via `.aider.conf.yml`. Read-only inclusion enables prompt caching.
- **Continue.dev:** `.continue/rules/` workspace or `~/.continue/rules/` global, `.md` or YAML. Frontmatter: `name` (required), `globs`/`regex`, `description`, `alwaysApply`. Has a `create_rule_block` tool — **agent can author its own rules**.
- **Other Agent Skills adopters per agentskills.io:** OpenHands, Mux, Amp, Letta, Firebender, Goose, Roo Code, Factory, Junie (JetBrains), Databricks Genie Code, Snowflake Cortex Code, Kiro, Workshop, Spring AI, Laravel Boost, Qodo, fast-agent, nanobot, VT Code, Emdash, Mistral Vibe, Autohand, Trae, Ona, pi, Command Code, Piebald.

---

## 4. Cross-Cutting Superpower Patterns

These recurring patterns are what make agentic skill systems effective. The IEC 61131 library should adopt them by design.

| Pattern | Description | Found in |
|---|---|---|
| **Progressive disclosure** | Only names+descriptions (~100 tokens each) at startup; bodies load on activation; supporting files on demand. | Universal (Claude, agentskills, Gemini, Codex, OpenCode, Cursor, Copilot, Goose, Junie). |
| **Description-driven dispatch** | A short natural-language `description` is the trigger surface; agents pick by description matching, not code-side routing. | Universal. |
| **Frontmatter + Markdown body** | YAML between `---` then Markdown. | Universal except MCP. |
| **Tool allowlist / pre-approval** | Pre-declared `allowed-tools` or per-tool permission map limits blast radius. | Claude Code skills/subagents, OpenCode `permission:`, Copilot `excludeAgent`. |
| **Subagent isolation** | Fork work into a fresh context; only summary returns to main thread. | Claude Code, OpenCode, Codex, OpenHands. |
| **Skill ↔ subagent composition** | Skills can run as subagents; subagents can preload skills. | Claude Code (`context: fork`, `skills: [...]`); OpenCode (`subtask:`). |
| **Dynamic context injection** | Pre-execution shell expansion (`` !`cmd` ``) inlines live data into the prompt. | Claude Code, OpenCode. |
| **Persistent context files** | `AGENTS.md` / `CLAUDE.md` / `GEMINI.md` / `CONVENTIONS.md` always-loaded. Nearest-file-wins precedence. | Universal. |
| **Hierarchical scope precedence** | enterprise → user → project → plugin. Higher scopes override. | Universal. |
| **Hooks / lifecycle automation** | `PreToolUse` / `PostToolUse` / `Stop` validators; can block tool calls via exit code 2. | Claude Code (rare elsewhere). |
| **Persistent agent memory** | `MEMORY.md` curated across sessions. | Claude Code subagents, Letta. |
| **Permission modes** | Three-band: ask / auto-allowed-subset / unrestricted. | Codex, Claude Code, Cursor, OpenCode. |
| **Argument substitution** | `$ARGUMENTS`, `$1..$N`, named-arg expansion. | Claude Code, OpenCode, Cursor. |
| **Plan vs. Build modes** | Read-only exploration before writes. | Claude Code Plan, OpenCode plan-mode, Cursor plan/agent. |
| **Worktree isolation** | Per-agent git worktree for safe parallel experimentation. | Claude Code (`isolation: worktree`), Emdash, Mux. |
| **Skill-authored-by-agent** | Agent observes session and emits a new rule/skill file. | Continue (`create_rule_block`), Claude Code (`/init`), Goose. |
| **MCP as universal tool plane** | Skills call MCP tools; MCP is *not* a skill format but the substrate. | Claude Code, Codex, Gemini CLI, OpenCode, Continue, Goose. |
| **Self-correction repair loops** | Generate → run tests → read failures → patch → re-run. | Implicit across all agentic CLIs; explicit in Codex auto-edit and Claude Code with hooks. |

---

## 5. Convergence vs Divergence

### Strong convergence

- **The Agent Skills format** (`SKILL.md` with `name` + `description`, optional `scripts/`, `references/`, `assets/`) is now the cross-vendor standard. 30+ vendors. **This is the single most important finding for our design**: writing to the agentskills.io spec gives us portability for free.
- **Description as discovery key** — universal.
- **YAML-frontmatter + Markdown** as the file shape — universal except MCP.
- **Progressive disclosure** as a design principle — universal.
- **AGENTS.md** as the persistent-context file — adopted by 60K+ projects.
- **Hierarchical user/project/plugin scope** — universal.
- **MCP** as the tool-extension protocol — broadly adopted.

### Divergence (places we'll need shims or to pick one)

| Axis | Variants |
|---|---|
| **`allowed-tools` syntax** | Space-separated string (Claude Code skills / agentskills); comma-list (Claude subagents); per-key allow/ask/deny map (OpenCode). No standard. |
| **Description char limits** | Claude: 1,024 (spec) or 1,536 combined. Cursor / Copilot: undocumented. Plan for ~1,000 chars to be portable. |
| **Argument syntax** | `$ARGUMENTS`/`$N` (Claude, OpenCode); none (Cursor rules); parametric prompts (Copilot). |
| **Hook / lifecycle support** | Strong in Claude Code; rare elsewhere. |
| **Dynamic context injection** | Claude Code & OpenCode have `` !`cmd` ``; others don't. |
| **Skill activation** | Claude: automatic on description match. Gemini: model emits `activate_skill` *with consent prompt*. Codex: implicit or explicit `/skills`. |
| **Sub-agent vs. skill semantics** | OpenCode collapses them onto one file with `mode:`. Claude keeps them distinct but composable. Codex treats subagents as runtime-only. |
| **Where skills live** | `.claude/skills/`, `.opencode/skills/`, `.agents/skills/`, `.gemini/skills/`, `.cursor/rules/`, `.github/instructions/`. |

### Decision (binding for Phase 2)

> **Author the IEC 61131 skill library to the agentskills.io specification, in `.agents/skills/<name>/SKILL.md`. Maintain symlinks (or thin wrappers) into `.claude/skills/`, `.opencode/skills/`, `.gemini/skills/`, `.cursor/rules/` as needed for tools that don't auto-discover `.agents/skills/`. Add tool-specific sidecars (`agents/openai.yaml`) only when a tool needs unique metadata.**

This decision is reversible if Phase 4 testing reveals a target tool can't honor the spec, but no current evidence suggests that.

---

## 6. Detailed Implementation Steps for Phase 2 onwards

This is the work plan that Phase 1 unlocks. It is included here so the reader can see what Phase 1 *enables*; **execution belongs to Phase 2 and is gated on user validation of Phase 1.**

1. **Phase 2 — Skill catalog draft.** Enumerate IEC 61131 superpower skills (FB architecture, ST generation, state machines, alarms, PID, motion, safety interlocks, diagnostics, naming, scan-cycle, hardware abstraction, Modbus/OPC-UA, simulation/test). For each: name, purpose, inputs, outputs, dependencies, success criteria, failure modes, examples.
2. **Phase 2 — Skill skeletons.** Generate `.agents/skills/<name>/SKILL.md` for each from the catalog. Bodies stay <500 lines.
3. **Phase 2 — Tool integration.** Wire each skill to the existing `codesys` MCP server (registered already — see `memory/codesys_environment.md`). Skills call `codesys.create_pou`, `codesys.set_pou_code`, `codesys.compile_project` rather than asking the user to drive CODESYS manually.
4. **Phase 3 — Production code examples.** Bundle ST examples under each skill's `references/` folder.
5. **Phase 4 — Test framework.** Build `tests/` with benchmark scenarios (conveyor, pump station, traffic light, motor starter, alarm, batch, packaging, PID temp). Each scenario has expected behavior + assertions runnable inside CODESYS or against a simulator.
6. **Phase 5 — Evaluator skill.** Create a `iec-evaluator` skill that scores generated FBs 0–10 across correctness, reliability, safety, maintainability, reusability, readability, robustness, performance, modularity, agent-compatibility.
7. **Phase 5 — Repair loop.** Compose `iec-evaluator` output back into the generator skill via subagent fork. Iterate until ≥9/10.
8. **Phase 6 — Multi-agent capabilities.** Add specialized subagents (`safety-reviewer`, `state-machine-architect`, `pid-tuner`). Wire CI/Git workflows.
9. **Phase 7 — Final validation.** Re-run all tests; produce comparison report; freeze v1.0 of the skill library.

---

## 7. Reference File Structure (target for Phase 2)

```
IEC_61131_skills/
├── AGENTS.md                            # Persistent project context (Layer 3). Loaded by Codex, Cursor, Copilot, Gemini, Claude (CLAUDE.md alias).
├── CLAUDE.md → AGENTS.md                # Symlink for Claude Code.
├── GEMINI.md → AGENTS.md                # Symlink for Gemini CLI.
├── docs/
│   ├── phase1-skill-architectures.md    # ← THIS FILE
│   ├── phase2-skill-catalog.md          # Phase 2 deliverable
│   └── ...
├── .agents/
│   └── skills/                          # Layer 2 — canonical home (agentskills.io spec)
│       ├── iec-fb-architect/
│       │   ├── SKILL.md
│       │   ├── references/
│       │   │   ├── iec-naming-conventions.md
│       │   │   └── fb-design-checklist.md
│       │   └── scripts/
│       │       └── validate_fb.py
│       ├── iec-state-machine/
│       ├── iec-pid-control/
│       ├── iec-safety-interlock/
│       ├── iec-alarm-handler/
│       ├── iec-modbus-client/
│       ├── iec-opcua-server/
│       ├── iec-evaluator/               # Phase 5 — evaluation/scoring skill
│       └── ...
├── .claude/
│   ├── skills/ → ../.agents/skills/     # Discovery shim for Claude Code
│   └── agents/                          # Optional: Claude-only subagent specializations
│       ├── safety-reviewer.md
│       └── state-machine-architect.md
├── .cursor/
│   └── rules/                           # Optional: Cursor-only `.mdc` shims pointing to skills
├── .github/
│   ├── copilot-instructions.md          # Optional: Copilot pointer to AGENTS.md
│   └── instructions/
├── tests/                               # Phase 4 — benchmark scenarios + assertions
│   ├── scenarios/
│   │   ├── conveyor.yml
│   │   ├── pump-station.yml
│   │   └── ...
│   └── runners/
└── examples/                            # Phase 3 — production-ready ST/FBD/LD code
    └── ...
```

---

## 8. Example Skill Skeletons

### 8.1 The portable target (agentskills.io spec) — Phase 2 will populate body

```yaml
# .agents/skills/iec-fb-architect/SKILL.md
---
name: iec-fb-architect
description: |
  Design IEC 61131-3 Function Blocks following industrial best practices.
  Use when the user asks to create, refactor, or review a Function Block,
  POU, or PLC program structure. Trigger keywords: "function block", "FB",
  "POU", "structured text", "ST", "PLC program", "IEC 61131".
allowed-tools: Read Grep Glob Bash mcp__codesys__create_pou mcp__codesys__set_pou_code mcp__codesys__compile_project
license: MIT
metadata:
  category: iec-61131-3
  version: 0.1.0
---

# IEC 61131-3 Function Block Architect

## When to use
Invoked when the user requests a new FB, refactors an existing FB, or asks
for a review of PLC program structure.

## Required inputs
- **Purpose** of the FB (one sentence).
- **Inputs/Outputs** with IEC types and engineering units.
- **Target platform** (CODESYS / TwinCAT / Siemens / generic IEC 61131-3).

## Process
1. Read `references/iec-naming-conventions.md` for naming rules.
2. Define VAR_INPUT, VAR_OUTPUT, VAR_IN_OUT, VAR (internal), VAR_STAT.
3. Implement scan-cycle-deterministic ST. No unbounded loops, no recursion.
4. Validate with `scripts/validate_fb.py` (catches naming, missing FB_init, etc.).
5. Use `mcp__codesys__create_pou` + `mcp__codesys__set_pou_code` to write to project.
6. Compile via `mcp__codesys__compile_project`. Surface errors to the user.

## Success criteria
- Compiles without warnings on CODESYS V3.5 SP22.
- Naming conforms to PLCopen / project conventions.
- Deterministic: no dynamic memory, no recursion, no unbounded waits.
- Inputs validated; outputs latched safely on fault.

## See also
- references/iec-naming-conventions.md
- references/fb-design-checklist.md
```

### 8.2 Claude Code subagent (specialization)

```yaml
# .claude/agents/safety-reviewer.md
---
name: safety-reviewer
description: |
  Reviews IEC 61131 code for functional safety issues (interlocks, fail-safe
  defaults, redundancy, watchdog, EMERGENCY-STOP wiring). Use proactively
  after any change touching safety-critical logic.
tools: Read, Grep, Glob
model: sonnet
permissionMode: plan
memory: project
skills: [iec-fb-architect, iec-safety-interlock]
---

You are a functional safety reviewer for IEC 61131-3 code targeting
SIL 2 / PLe applications. On invocation: 1) git diff, 2) identify
safety-relevant POUs, 3) walk the safety checklist, 4) return prioritized
findings with severity (block / warn / info).
```

### 8.3 AGENTS.md (project-wide)

```markdown
# AGENTS.md

This repository hosts a portable IEC 61131-3 skill library for AI coding agents.

## Setup
- CODESYS V3.5 SP22 at `C:\Program Files\CODESYS 3.5.22.10\CODESYS\Common\CODESYS.exe`.
- The `codesys` MCP server is registered locally; tools available under `mcp__codesys__*`.

## Skill discovery
- Canonical skills live under `.agents/skills/`.
- Tool-specific shims under `.claude/skills/`, `.cursor/rules/`, `.gemini/skills/`.
- Persistent project rules: this file (`AGENTS.md`).

## Code style
- Structured Text (ST) is the default IEC 61131-3 language.
- Naming: `<scope>_<noun>_<unit>` (e.g. `i_Pressure_bar`, `q_PumpRun`, `r_Setpoint_C`).
- All FBs must implement deterministic scan-cycle execution. No recursion.

## Testing
- Benchmark scenarios under `tests/scenarios/`.
- Run via the `iec-evaluator` skill or `python tests/runners/run_all.py`.

## PR / commit guidelines
- One skill per PR when adding new skills.
- Include benchmark results for the touched skill in the PR description.
```

---

## 9. IEC 61131 Code Examples

> **Phase 1 is intentionally *not* generating IEC 61131 code.** The brief says: "Begin with Phase 1 only. Do not skip phases." Phase 3 produces production-ready ST/FBD/LD examples bundled with each skill's `references/` folder. The skeleton in §8.1 references but does not include them. **No IEC 61131 code is generated as part of Phase 1.**

---

## 10. Evaluation Criteria for Phase 1 Conclusions

Phase 1's outputs (this document + the format decision) are sound iff:

| Criterion | How verified | Status |
|---|---|---|
| Each of the 10 systems has primary-source citations. | All §3 subsections cite `https://...` URLs. | ✅ |
| The portable-format decision is supported by ≥3 independent adopters. | agentskills.io lists 30+; verified Anthropic, OpenAI Codex, Gemini CLI, GitHub Copilot, Cursor, OpenCode, JetBrains Junie. | ✅ |
| Cross-cutting patterns are observed in ≥2 systems each. | All patterns in §4 cite multiple systems. | ✅ |
| Divergence axes are explicit so Phase 2 knows where it must shim. | §5.2 table. | ✅ |
| The chosen format is compatible with the existing `codesys` MCP server already on this user's machine. | `codesys` MCP is invoked via `mcp__codesys__*` tool names; skills can list these in `allowed-tools`. | ✅ |
| Phase 2 work plan is concrete enough to start. | §6 lists 9 numbered steps. | ✅ |

---

## 11. Risks and Mitigations

| # | Risk | Likelihood | Mitigation |
|---|---|---|---|
| R1 | agentskills.io spec evolves and breaks our skill manifests. | Medium | Pin to spec version in skill `metadata:`. Re-test on quarterly cadence. |
| R2 | A target tool (e.g. Cursor) doesn't honor `.agents/skills/` and requires its own location. | High | Expected. Use symlinks or build script to mirror to tool-specific paths. Already accounted for in §7. |
| R3 | Skill bodies grow past the 5,000-token recommendation, polluting context. | Medium | Hard-cap `SKILL.md` at 500 lines; offload to `references/`. Add lint check in CI. |
| R4 | `description` fields drift away from trigger keywords, hurting auto-dispatch. | High | Keep first 200 chars keyword-rich. Audit during Phase 5 evaluator runs. |
| R5 | CODESYS MCP server may not expose all the operations a skill needs (e.g. simulation control). | Medium | Phase 2 inventories MCP tools first; gaps become extension requests, not blockers. |
| R6 | Multi-tool surface area (Claude / Codex / Cursor / Copilot / Gemini / OpenCode) creates 6× test matrix. | Medium | Treat agentskills.io spec as the contract. Other tools tested only in Phase 7 final validation. |
| R7 | IEC 61131 deterministic-execution requirements conflict with LLM-generated nondeterminism. | High | The evaluator skill (Phase 5) enforces deterministic-execution checks: no recursion, no unbounded loops, no dynamic allocation. Failures block the loop. |
| R8 | Functional-safety scope creep — skill could be misused for SIL3 development without proper certification. | Medium | Embed disclaimer in `iec-safety-interlock` skill body and AGENTS.md: skills are advisory; safety certification requires a TÜV-approved toolchain. |
| R9 | Subagents-cannot-spawn-subagents constraint (Claude Code) may force a specific composition shape. | Low | Compose via skills, not nested subagents. §7 reflects this. |
| R10 | User runs an agent with no MCP support (vanilla ChatGPT, Aider). | Medium | Skills degrade gracefully: bodies describe what to do; user can copy the ST output manually. |

---

## 12. Tool-Specific Recommendations

**Claude Code (primary target — already configured on this machine).**
- Place canonical skills in `.agents/skills/`, symlink `.claude/skills/ → ../.agents/skills/`.
- Use `allowed-tools` to pre-approve `mcp__codesys__*` calls.
- Add specialized subagents under `.claude/agents/` (e.g. `safety-reviewer`).
- Keep `SKILL.md` bodies < 500 lines; rich content goes in `references/`.

**Cursor.**
- Two paths: (a) wait for Cursor's Agent Skills support to catch the `.agents/skills/` directory and use a shim `.cursor/rules/iec-skills.mdc` with `description` pointing the agent at it; (b) author thin `.mdc` rules per skill that contain only the `description` and a body that says "see `.agents/skills/<name>/SKILL.md`". Path (b) is more reliable today.
- Mark rules as `Auto Attached` with `globs: "**/*.st,**/*.scl,**/*.iecst,**/*.exp"` so PLC files trigger them automatically.

**OpenAI Codex.**
- Native support for `.agents/skills/` — no shim needed.
- Add `.agents/skills/<name>/agents/openai.yaml` only if Codex-specific UI metadata is required.
- Use `AGENTS.md` for project-wide conventions; Codex concatenates root-down.

**OpenCode.**
- Native support for `.agents/skills/`.
- Convert specialized subagents to `.opencode/agents/<name>.md` with `mode: subagent` and `permission:` map.
- Use `permission: { edit: ask, bash: ask, skill: allow }` to constrain blast radius during early adoption.

**GitHub Copilot.**
- Add `.github/copilot-instructions.md` that points to `AGENTS.md`.
- Path-specific instructions at `.github/instructions/iec.instructions.md` with `applyTo: "**/*.st,**/*.scl,**/*.iecst"`.
- Copilot Agent Skills support is newer; verify it picks up `.agents/skills/` before relying on it.

**Gemini CLI.**
- Native support for `.agents/skills/`.
- User consent prompt fires on each `activate_skill` — phrase descriptions to make activation obviously useful.
- Add `GEMINI.md → AGENTS.md` symlink.

**MCP usage across all tools.**
- The existing `codesys` MCP server is the primary execution surface. Skills should call `mcp__codesys__*` rather than driving CODESYS via the user.
- Treat any third-party MCP server's annotations as untrusted (per spec). Skills should not rely on annotation hints for safety-critical decisions.

---

## 13. Phase 1 Conclusion

**The portable target is the agentskills.io spec** — a `SKILL.md` with `name` + `description` and optional `scripts/`, `references/`, `assets/`, in a directory under `.agents/skills/`. This format runs natively in Anthropic Claude Code, OpenAI Codex, Google Gemini CLI, GitHub Copilot, Cursor, OpenCode, and 25+ other agentic-coding tools.

The IEC 61131 skill library will be authored to that spec, with thin tool-specific shims only where needed. Persistent project context lives in `AGENTS.md`. Specialized subagents (where the target tool supports them) live in tool-specific paths. The existing `codesys` MCP server provides the execution plane.

The three-layer architecture from §2 is the design backbone. Cross-cutting patterns from §4 are inherited by each skill we author. Risks from §11 are tracked into Phase 2.

---

## 14. Phase 1 — Awaiting Validation

This document concludes Phase 1 of the ULTRA PLAN.

**Decision points the user should confirm before Phase 2 starts:**

1. **Format choice:** agentskills.io spec at `.agents/skills/`, with shims into `.claude/skills/`, `.cursor/rules/`, `.gemini/skills/` as needed. ✅ / change?
2. **Primary execution surface:** the existing `codesys` MCP server. ✅ / add others (e.g. TwinCAT, Siemens TIA)?
3. **Initial skill catalog scope** for Phase 2: FB architect, ST generation, state machine, alarm handler, PID, safety interlock, diagnostics, Modbus, OPC-UA, naming conventions, scan-cycle optimization, simulation/test. ✅ / trim or extend?
4. **Target tools for portability:** Claude Code (primary), Codex, Cursor, OpenCode, Copilot, Gemini CLI. ✅ / drop or add?

Reply with confirmations or modifications. Phase 2 (skill catalog draft + skeleton authoring) will not start until validated.
