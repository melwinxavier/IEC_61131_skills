# `.cursor/rules/` — Cursor MDC shims

Per-skill `.mdc` stubs that point at the canonical SKILL.md files under
`.agents/skills/<name>/`. Auto-attached when a PLC file (`.st`, `.scl`,
`.iecst`, `.exp`) is open in Cursor.

The stubs are intentionally thin — they hand off to the agentskills.io
spec body. Renaming, splitting, or editing a skill body happens in
`.agents/skills/<name>/SKILL.md`, not here.

## Pattern

Each `<skill>.mdc`:

```mdc
---
description: <one-line trigger description; matches the skill's frontmatter>
globs: **/*.st,**/*.scl,**/*.iecst,**/*.exp
alwaysApply: false
---

See `.agents/skills/<skill-name>/SKILL.md` for the canonical body.
```

## Files

18 shims (the 17 catalog skills + `iec-evaluator`). Operator-local: not
committed by default in the same way other tool shims are not committed
per `AGENTS.md` § Skill discovery. The files exist here so an operator
who works in Cursor on this repo gets the shims for free without
re-running a generator.

## When to update

When a skill's SKILL.md `description` changes, copy the new description
into the matching `.mdc` `description` frontmatter. Other fields are
parametric (the glob and `alwaysApply` values are the same for every
shim) and rarely change.
