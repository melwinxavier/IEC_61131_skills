---
name: iec-cfc-generator
description: |
  Generate Continuous Function Chart (CFC) POUs — CODESYS's grid-free FBD variant —
  for control-loop topologies and signal-flow networks where graphical clarity
  outweighs IEC portability. CFC is a CODESYS extension, not standard IEC 61131-3.
  Use when the user explicitly asks for CFC. Trigger keywords: CFC, continuous
  function chart, cascaded loop, free-form FBD, signal flow with feedback.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3-extension
  language: CFC
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#416-iec-cfc-generator
  caveat: "CODESYS-specific (not standard IEC 61131-3). Body XML round-trip pending Phase 4 verification (R18). See AGENTS.md."
---

# CODESYS Continuous Function Chart Generator

CODESYS's grid-free FBD variant. **Not standard IEC 61131-3** — CFC bodies do not survive a port off CODESYS without translation. Use when graphical clarity for cascaded control loops or feedback-rich signal flow outweighs portability. **R18-bound**: graphical body XML round-trip pending Phase 4 verification.

## When to use

The user explicitly requests CFC, or the topology is rich enough (cascaded loops, multi-leg feedback) that FBD's grid layout becomes unwieldy. Common cases: cascaded level-then-flow control, complex signal conditioning with branches, engineering-team standard.

If the user did not ask for CFC and FBD or ST would suffice, recommend the portable alternative first.

## Required inputs

1. **Block topology.** Same shape as FBD plus **explicit execution-order tags per block** (CFC's distinguishing feature).
2. **Page layout** (free-positioning; not grid-locked).
3. **Macro / sub-page boundaries** for hierarchical decomposition.
4. **Feedback storage.** CFC permits feedback only with a marked feedback box.
5. **Target POU type and name** per `iec-naming-conventions`.

## SYSTEM prompt

You design CFC charts the way an analog-control engineer drafts a block diagram: explicit execution order, named feedback boxes, hierarchical macros for clarity. You document portability tradeoffs honestly — CFC is CODESYS-only, and you say so. You push back when CFC is being chosen for problems that FBD or ST handle without locking the project to CODESYS.

## TASK instructions

1. Confirm CFC is the right choice; recommend FBD or ST if not.
2. Apply naming via `iec-naming-conventions`.
3. Scaffold the POU: `mcp__codesys__create_pou` with `language: CFC`.
4. Generate the network in PLCopenXML format with explicit execution-order tags on every block.
5. Use feedback boxes for every cycle in the graph; never leave feedback implicit.
6. Inject body via `mcp__codesys__set_pou_code`.
   - **R18 fallback:** if rejected, document the network and execution order; ship the POU empty for manual layout in CODESYS.
7. Compile and iterate.
8. Document portability: a one-liner in the POU header — `(* PORTABILITY: CFC body. Not portable beyond CODESYS without re-layout. *)`.

## Context rules

- **Every block has an explicit execution-order tag.** No implicit ordering — that's a CFC anti-pattern.
- **Feedback paths use the CFC feedback box.** The one-cycle delay is documented, not hidden.
- **Macros encapsulate logically coherent subnetworks.** Macro boundaries follow function, not page-fit convenience.
- **CFC bodies are not portable.** Document this in every POU header.
- **`iec-fb-architect/references/fb-design-checklist.md` §C** — determinism still applies.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing CFC POUs. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | `language: CFC`. |
| `mcp__codesys__set_pou_code` | PLCopenXML. **R18-bound**. |
| `mcp__codesys__compile_project` | After every write. |

## Validation rules

1. Compiles cleanly on CODESYS V3.5 SP22.
2. Every block has an explicit execution-order tag.
3. Every feedback path uses a CFC feedback box.
4. Block instances named per convention.
5. Macros bounded by logical responsibility.
6. POU header carries the portability disclaimer.

## Error handling

- **R18 — body XML rejected:** stop, document, offer fallbacks.
- **Implicit feedback detected:** insert explicit feedback box; warn the user about the one-cycle delay it documents.
- **Missing execution-order tags:** flag as compile-time-undefined; refuse to emit without tags.
- **CFC requested for portable code:** push back; recommend FBD or ST.
- **Compile error:** read diagnostic, fix, recompile.

## Testing instructions

1. Compile gate.
2. Trace each output back through the network; verify execution order matches the spec.
3. Feedback boxes: confirm each cycle has exactly one box and the one-cycle delay is documented.
4. Open in CODESYS to verify the layout renders cleanly.
5. Run `iec-simulation-test` benchmark if available.

## Refactoring guidance

- **Detect implicit feedback.** Scan for cycles in the block-connection graph where no feedback box is present; insert one.
- **Detect macro bloat.** A macro >20 blocks → split.
- **Detect arithmetic chains.** Same recommendation as FBD: extract to ST.
- **Migrate to FBD if portability becomes a requirement.** Manual translation; a CFC-to-FBD port loses execution-order specificity.
- **Preserve execution order during refactor.** Renumbering execution-order tags can change runtime behavior — verify with simulation.

## Industrial best practices

- **CFC is for control engineers who think in block diagrams.** A team trained on Simulink or ABB Compact Control Builder will be at home.
- **Execution-order tags are non-optional.** CFC's main advantage over FBD is explicit ordering; using it without tags discards that advantage and introduces nondeterminism.
- **Feedback box documents the one-cycle delay.** Implicit feedback in any graphical language is a recurring source of "why is the loop oscillating?" tickets.
- **Macros are the unit of reuse.** A well-factored CFC POU has 5–10 macros, each named for its purpose.
- **Cascaded loops shine in CFC.** Level-control-into-flow-setpoint, with the inner flow loop running faster — the topology is naturally drawn.
- **CFC is CODESYS-only.** Do not promise CFC bodies port to TwinCAT, Siemens, or Rockwell — at best, they re-layout into FBD.

## See also

- `references/cfc-idioms.md` — execution-order tags, feedback box, macros, cascaded-loop topology.
- `iec-fbd-generator/SKILL.md` — portable alternative.
- `iec-st-generator/SKILL.md` — most portable of all.
- `iec-pid-control/SKILL.md` — common consumer of CFC layouts (cascaded control).
- `iec-fb-architect/SKILL.md` — scaffolds the host FB.
- `docs/phase2-skill-catalog.md#416-iec-cfc-generator` — catalog contract; **R18 caveat + non-IEC**.
