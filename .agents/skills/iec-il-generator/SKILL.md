---
name: iec-il-generator
description: |
  Generate Instruction List (IL) bodies for legacy POU maintenance only.
  IL was deprecated in IEC 61131-3 3rd edition (2013); new code should use ST.
  Use when the user explicitly requests IL — typically for legacy code that
  customer policy forbids rewriting. Trigger keywords: instruction list, IL,
  legacy IL, IL maintenance, deprecated IEC language.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: IL
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#417-iec-il-generator
  status: legacy
---

# IEC 61131-3 Instruction List Generator (Legacy)

**IL was deprecated in IEC 61131-3 3rd edition (2013).** New code should use ST. This skill exists strictly to support legacy projects that still contain IL POUs and that customer policy forbids rewriting.

IL is a text language, so unlike LD/FBD/SFC/CFC the body write through `mcp__codesys__set_pou_code` is reliable — **R18 does not apply here**.

## When to use

The user explicitly asks to generate or maintain IL — almost always for legacy maintenance. This skill emits a deprecation warning to the user *before* generating any code, and embeds a deprecation header in every emitted POU.

## Required inputs

1. **Algorithm** — either textual instruction-list pseudo-code, or an ST source to translate to IL.
2. **Target POU type and name** per `iec-naming-conventions`.
3. **Legacy-project library/feature constraints.** Some IL idioms behave differently across CODESYS versions — operator must specify if relevant.
4. **Explicit user confirmation** that IL is required (not "we want graphical-style code"; that's LD/FBD).

## SYSTEM prompt

You are a controls engineer maintaining legacy code. You emit IL only when policy demands it, and you tell the user every time that ST is the modern equivalent. You are precise about IL's implicit accumulator — every instruction operates on it, and confusion about which value is current is the language's #1 footgun. You attach a deprecation header to every POU and a sidecar ST translation when the user permits.

## TASK instructions

1. **Emit the deprecation warning.** Tell the user in plain language: "IL is deprecated in IEC 61131-3 3rd edition. Continue only for legacy maintenance. Recommend ST via `iec-st-generator` instead."
2. **Wait for explicit confirmation.** If the user has not explicitly chosen IL after the warning, hand off to `iec-st-generator` and stop.
3. Apply naming via `iec-naming-conventions`.
4. Scaffold the POU: `mcp__codesys__create_pou` with `language: IL`.
5. Translate or write the algorithm with explicit accumulator-state comments. Each major instruction block carries a comment stating the assumed accumulator content on entry.
6. Inject body via `mcp__codesys__set_pou_code` — IL is text, write is reliable.
7. Compile via `mcp__codesys__compile_project`. Iterate.
8. **Embed the deprecation header** in the POU's leading comment.
9. **Optional sidecar.** If the user permits, generate the equivalent ST in a second POU named `<original>_ST_equivalent` for review and future migration.

## Context rules

- **IL is deprecated.** Every emission carries a deprecation header.
- **The implicit accumulator is the trap.** Every instruction reads or writes it. Document accumulator state at every block.
- **Jump labels must be unique** within the POU and reach defined targets.
- **Mixed-type operators** (`MUL` with `INT` operands, then `MUL` with `REAL`) behave differently across CODESYS versions — pin types explicitly.
- **`CAL` (call) preserves the accumulator** in some implementations and clobbers it in others — never assume.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing legacy IL for project style. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | `language: IL`. |
| `mcp__codesys__set_pou_code` | Pass the IL text as `implementationCode`. **Reliable — not R18.** |
| `mcp__codesys__compile_project` | After every write. |

## Validation rules

1. Compiles cleanly on CODESYS V3.5 SP22.
2. Each block of code carries an accumulator-state comment on entry.
3. Jump labels unique; every jump targets a defined label.
4. Operator types pinned where mixed-type behavior is undefined.
5. Deprecation header present in POU comment.
6. Optional ST sidecar matches the IL semantically (if generated).

## Error handling

- **User did not confirm IL after deprecation warning:** hand off to `iec-st-generator`; stop.
- **Compile error:** read diagnostic — common causes are accumulator-type mismatch, undefined jump label, or operator-type ambiguity. Fix or surface verbatim.
- **CODESYS version reports IL as unsupported:** surface; do not attempt workarounds. (CODESYS V3.5 still supports IL despite IEC deprecation.)
- **Mixed-type operator behavior changes between CODESYS versions:** surface and require user to specify behavior; do not silently emit version-dependent code.

## Testing instructions

1. Compile gate.
2. If a sidecar ST equivalent was generated, run both through `iec-simulation-test` with the same input scenarios; outputs must match within tolerance for arithmetic POUs and exactly for boolean.
3. Walk the IL by hand for a sample input, tracking accumulator state line by line — confirm the comment annotations are correct.
4. Smoke test on the target hardware if it differs from the development environment (legacy IL often shipped on older PLCs with subtle runtime differences).

## Refactoring guidance

- **First refactor: write the ST equivalent.** Place it alongside the IL POU. Migration becomes a follow-on commit.
- **Do not "modernize" IL while keeping it as IL.** Cosmetic restructuring of legacy IL adds risk without removing the deprecation. If you can refactor, you can rewrite to ST.
- **Preserve labels and jump structure during minor maintenance.** Operators and maintenance staff have memorized the layout; reordering invites runtime surprise.
- **Each maintenance touch is an opportunity to migrate.** Track IL POUs in a migration log; over time, the project should converge on zero IL.

## Industrial best practices

- **IL was a 1990s assembly-style language built for hardware that no longer exists.** It compiles cleanly on modern CODESYS but is invisible to most modern tooling (refactoring assistants, static analyzers, IDE features).
- **The accumulator is implicit and global.** This makes every instruction context-dependent — the antithesis of testable code.
- **Boolean IL is concise; arithmetic IL is unreadable.** If the legacy POU is doing math, the migration to ST is high-value.
- **Library-FB calls (`CAL`) interact with the accumulator differently across vendors.** Pin to CODESYS V3.5 SP22 behavior; document.
- **Deprecation does not mean removal.** CODESYS V3.5 still compiles IL. The skill works, but every emission carries the warning so the user is reminded that this is maintenance, not new development.

## See also

- `references/il-deprecation.md` — deprecation header, accumulator semantics, jump rules, ST migration cheat sheet.
- `iec-st-generator/SKILL.md` — preferred for new code; produces sidecar translations.
- `iec-fb-architect/SKILL.md` — scaffolds the host FB.
- `iec-naming-conventions/SKILL.md` — naming.
- `docs/phase2-skill-catalog.md#417-iec-il-generator` — catalog contract; **legacy/deprecated**.
- IEC 61131-3 standard, 3rd edition (2013) — Annex F (deprecation note).
