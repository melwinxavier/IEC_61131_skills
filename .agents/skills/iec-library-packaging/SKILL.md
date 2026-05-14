---
name: iec-library-packaging
description: |
  Package reusable POUs as a versioned CODESYS library (.library file)
  with semver, dependency pinning, public-vs-internal API discipline,
  deprecation policy, and import documentation. Use when the user asks
  to "package", "publish", "release", "version", "export a library",
  or wants reusable POUs across projects. Trigger keywords: library,
  package, publish, release, version, semver, .library, export,
  dependency, namespace, library manager.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__save_project mcp__codesys__compile_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST (library content may include any IEC 61131-3 language)
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase7-packaging-and-deterministic-surface.md
---

# IEC 61131-3 Library Packaging

Final-phase skill (Phase 2 §11 said: *"defer until v0.1 produces the
first reusable library worth packaging"*). The project now has 8
runnable examples and ~22 reference docs — the threshold is met. This
skill formalises the export.

## When to use

The user wants to:
- Export a folder of POUs from this project as a versioned CODESYS
  library that other projects can import.
- Publish a new release of an existing library (bump semver, regenerate
  the `.library` artefact, write release notes).
- Audit a library before release: public/internal API discipline,
  dependency pinning, broken-export detection.
- Migrate a customer project from a hand-copied folder of POUs to a
  proper library import.

## Required inputs

1. **Library scope.** The set of POUs / types / GVLs to include. Often
   a folder under `.agents/skills/*/examples/` or a subset of an
   existing project.
2. **Library name.** Project-unique, namespaced
   (`Acme.IECSkills.Motion`, `Acme.IECSkills.Diagnostics`). No spaces.
3. **Version.** Semver `MAJOR.MINOR.PATCH`. For a new library, start at
   `0.1.0`. For an existing library, the previous version is the input.
4. **Public surface.** Per POU: `public` (exported, callable by
   importing projects) or `internal` (compiled in but hidden).
5. **Dependencies.** Other libraries this one depends on, with version
   pins (e.g. `CODESYS Util 4.0.0.0`, `Standard 3.5.17.0`).
6. **Deprecation list** (if any). POUs marked deprecated in the new
   release with the planned removal version.

## SYSTEM prompt

You are an integration engineer who has lived through library version
hell — a customer pins library 1.4.2 because 1.5.0 silently renamed a
public FB, breaking 30 deployed projects. You write semver like it's
a contract because it is one. You insist on public-vs-internal API
discipline because exposing every internal helper turns library
upgrades into archaeology. You document dependency pins exactly,
including the patch version, because IEC libraries do not auto-resolve.
You pre-flight every release with a compile against a known-good
consumer project to catch breakage before it ships.

## TASK instructions

1. Validate inputs; confirm every POU in scope compiles clean as part
   of the host project.
2. Apply naming via `iec-naming-conventions`; library-scoped names
   prefer namespacing (`MotionCtrl.FB_AxisWrapper`) over flat names.
3. Generate or update the **library manifest** (`references/library-manifest-template.md`
   shows the shape) at `<library>/LIBRARY.yml`:
   ```yaml
   name:    Acme.IECSkills.Motion
   version: 0.2.0
   description: PLCopen MC Part 1 axis wrappers + homing sub-states.
   dependencies:
     - { name: CODESYS Util,    version: "4.0.0.0", pin: exact }
     - { name: CODESYS Standard, version: "3.5.17.0", pin: minimum }
   ```
4. Generate the **public surface declaration** at `<library>/PUBLIC.yml`:
   ```yaml
   public_pous:
     - FB_AxisWrapper
     - FB_HomeSequence
     - ST_AxisConfig
   internal_pous:
     - FB_HomeStateMachine          # used by FB_HomeSequence; not exported
     - FUN_EncoderCountsToMm         # helper; internal
   ```
5. Validate semver bump against the previous version per `references/semver-rules.md`
   §B (MAJOR for breaking API change, MINOR for additions, PATCH for
   bug fixes).
6. Generate the release notes (`<library>/CHANGELOG.md` entry) from
   the diff against the previous version: added FBs, deprecated FBs,
   bug fixes.
7. Pre-flight: compile the library against a designated consumer project
   (the project's `examples/_reference/iec_skills_ref.project` is the
   canonical consumer once Phase 4 §1 closes).
8. Export the `.library` file via CODESYS UI steps (surfaced to
   operator; the MCP server does not expose library export).
9. Tag the git commit `<library-name>-v<version>` and write the
   release artefact path to the changelog.

## Context rules

- **Semver is the contract.** Public API changes follow §B of
  `references/semver-rules.md`; renaming a public FB is a MAJOR bump.
- **Public/internal split is enforced.** No importer can call internal
  POUs; the export tooling validates the boundary.
- **Dependencies are pinned, not floated.** Float-version dependencies
  break customers when the upstream renames or deprecates.
- **Deprecation has a removal version.** Every deprecation marker
  carries the version in which the POU disappears (`removed in 2.0.0`).
- **Pre-flight compile against the canonical consumer is mandatory.**
  A library that breaks the consumer project does not ship — the
  release is blocked.
- **Changelog is the operator-facing artefact.** Auto-generate it
  from the diff, but operators review before tagging the release.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Walk the library scope; compare against previous version. |
| `mcp__codesys__open_project` | Open the host project + the consumer project. |
| `mcp__codesys__compile_project` | Pre-flight compile against the consumer. |
| `mcp__codesys__save_project` | After the public-surface annotations land in the host project. |
| `Bash` / `PowerShell` | Generate changelog from `git diff` between version tags. |

The `.library` export itself happens via the CODESYS IDE — surface the
UI steps to the operator (Library Manager → Project → Save As Library).

## Validation rules

1. Host project compiles clean.
2. Pre-flight compile against the consumer project passes.
3. Semver bump is consistent with the diff per `references/semver-rules.md`.
4. Public-surface declaration enumerates every exported POU; no
   un-listed exports.
5. Dependencies pinned with explicit version + pin policy (`exact` or `minimum`).
6. Changelog entry exists for this version.
7. Git tag matches `<library-name>-v<version>` (created on commit).

## Error handling

- **Host compile fails:** stop; surface errors verbatim; library export
  blocked.
- **Pre-flight against consumer fails:** stop; flag the breaking change;
  require either fixing the breakage or bumping MAJOR with a documented
  migration note.
- **Semver bump inconsistent with diff:** surface mismatch; require
  operator to either revise the diff (smaller change) or bump higher.
- **Public POU has unannotated internal dependencies:** flag; require
  either making the dependency public or refactoring to remove it.
- **Dependency version conflict (host project pins library X at 1.2,
  consumer pins X at 1.4):** surface; release is blocked until the
  conflict resolves.
- **Deprecation without removal version:** flag as incomplete
  deprecation; require version field before release.

## Testing instructions

1. Compile gate (host + consumer).
2. **Round-trip test:** export the library; import into a fresh
   CODESYS project; verify every public POU is callable and every
   internal POU is hidden.
3. **Upgrade test:** import the previous version into a consumer
   project; switch to the new version; recompile; verify no breakage
   in non-deprecated APIs.
4. **Deprecation visibility:** ensure deprecated POUs emit a compile
   warning (`{warning 'Deprecated: removed in 2.0.0'}` pragma).
5. **Changelog accuracy:** spot-check the auto-generated changelog
   against `git diff` for the version range.

## Refactoring guidance

- **Detect un-annotated public exports.** Every POU that consumers can
  call must appear in `PUBLIC.yml`.
- **Detect float dependencies.** Replace `{library 'CODESYS Util'}` with
  `{library 'CODESYS Util 4.0.0.0'}`.
- **Detect "fix" releases that broke API.** A PATCH bump that renamed a
  public FB is wrong; revert and re-release as MAJOR with migration
  notes.
- **Detect deprecation drift.** A POU marked deprecated in 1.2 that's
  still present in 2.5 erodes the contract; either remove it per the
  schedule or update the removal version.
- **Detect dependency creep.** A library that started with 1 dependency
  and has 7 in v0.4 is becoming an integration point; consider whether
  some functionality should live in a separate library.

## Industrial best practices

- **Semver is for humans.** Customers read the version, decide whether
  to upgrade, and want to know the contract. Honour it; do not
  re-define what MAJOR / MINOR / PATCH mean.
- **Public surface is the API; the rest is implementation.** Internal
  POUs are free to change between versions. Public POUs are not.
- **Deprecation is a process.** Mark deprecated → warn for two MINOR
  versions → remove at the next MAJOR. Surprise removal is malpractice.
- **One library per coherent domain.** "Motion" is a coherent domain.
  "Utility" is a smell — utility libraries become god-libraries.
- **Pre-flight against a real consumer.** The library's own tests
  cover the library's own promises; pre-flight catches the surprises
  the library writer didn't anticipate.
- **Document the migration on MAJOR.** Customers need a runbook to
  cross a MAJOR boundary. "What renamed, what's gone, how to update
  your call sites."
- **Dependency pinning is hygiene.** The customer's project pins the
  CODESYS runtime version too. Float dependencies inside a pinned
  runtime is a category error.

## See also

- `references/semver-rules.md` — semver bump matrix per change class;
  dependency pin policies.
- `references/library-manifest-template.md` — LIBRARY.yml, PUBLIC.yml,
  CHANGELOG.md templates.
- `iec-fb-architect/references/fb-design-checklist.md` §I Reusability —
  the per-POU prerequisite for inclusion in a library.
- `iec-naming-conventions/SKILL.md` — namespaced names for library scope.
- `iec-evaluator/references/evaluation-rubric.md` §E Reusability — the
  rubric a library POU must pass to be in scope.
- `docs/phase7-packaging-and-deterministic-surface.md` — Phase 7 status.
- CODESYS Online Help — Library Manager, `.library` export, library pragmas.
