# Library Manifest Templates

Reference material for `iec-library-packaging`. The three artefacts a
release ships: `LIBRARY.yml` (machine-readable), `PUBLIC.yml` (API
surface), `CHANGELOG.md` (human-readable). All three live in the
library root and are committed alongside the source.

---

## A. `LIBRARY.yml` — the manifest

```yaml
# Schema version of this manifest file; bump on incompatible changes
manifest_schema: "0.1"

# Library identity
name:        Acme.IECSkills.Motion        # namespaced, unique within the project's library registry
version:     0.3.0                        # semver MAJOR.MINOR.PATCH
description: |
  PLCopen Motion Control Part 1 axis wrappers, homing sub-states, and
  vendor-portable cam profile selection. Drop-in target for projects
  consuming SoftMotion / TF5000 / ACOPOS / PacDrive.

# Publication metadata
author:      "Acme Engineering, Industrial Controls"
license:     MIT
homepage:    "https://acme.example/libraries/iec-skills-motion"
repository:  "https://acme.example/git/iec-61131-skills"

# Compatibility
codesys_runtime:
  minimum:  "3.5.22.10"                   # earliest CODESYS runtime tested
  profile:  "CODESYS V3.5 SP22 Patch 1"   # profile name as registered

# Upstream library dependencies (see semver-rules.md §G)
dependencies:
  - name:    "CODESYS Util"
    version: "4.0.0.0"
    pin:     exact
  - name:    "CODESYS Standard"
    version: "3.5.17.0"
    pin:     minimum
  - name:    "Acme.IECSkills.Diagnostics"
    version: "0.2.0"
    pin:     range
    upper:   "0.3.0"

# What changed compared to the previous version (machine-readable summary;
# the human narrative lives in CHANGELOG.md)
change_summary:
  added:
    - "FB_HomeSequence"
    - "FB_CamProfile"
  changed:
    - "FB_AxisWrapper: BufferMode default made explicit"
  deprecated:
    - { pou: "FB_LegacyMove", removed_in: "1.0.0", replacement: "FB_AxisWrapper.IssueMove" }
  removed:    []
  fixed:
    - "FB_AxisWrapper: spurious b_Faulted on MC_Power rising edge"
  security:   []

# Build artefact (filled in by the release process)
artefact:
  filename:   "Acme.IECSkills.Motion.0.3.0.library"
  sha256:     "<computed at release time>"
  built_with: "CODESYS V3.5 SP22 Patch 1, Library Manager 1.4"
  built_on:   "2026-05-20T14:00:00Z"

# Pre-flight verification result (must be true to publish)
verification:
  host_compile_clean:       true
  consumer_compile_clean:   true       # against examples/_reference/iec_skills_ref.project
  scenarios_passed:         "<count>"
  scenarios_total:          "<count>"
  evaluator_score_min:      "<float>"  # min criterion across all public POUs
```

**Why YAML and not the CODESYS native library descriptor:** YAML is
human-readable, git-diff-friendly, and tool-portable. The CODESYS
library descriptor is regenerated from this YAML at export time.

---

## B. `PUBLIC.yml` — the API surface

```yaml
api_schema: "0.1"

# Every POU type that an importer can call
public_pous:
  function_blocks:
    - name: FB_AxisWrapper
      purpose: "Per-axis wrapper for PLCopen Motion Control Part 1."
      deprecated: false
    - name: FB_HomeSequence
      purpose: "Homing with explicit sub-state machine."
      deprecated: false
    - name: FB_CamProfile
      purpose: "Vendor-portable cam profile selector."
      deprecated: false
    - name: FB_LegacyMove
      purpose: "Legacy single-shot move FB."
      deprecated: true
      removed_in: "1.0.0"
      replacement: "FB_AxisWrapper.IssueMove"

  programs: []                    # libraries rarely export PROGRAM POUs
  functions:
    - name: FUN_DegreesToRadians
      purpose: "Convert degrees to radians."
    - name: FUN_EncoderCountsToMm
      purpose: "Convert encoder counts to engineering mm."

# Every TYPE that an importer can reference
public_types:
  structs:
    - { name: ST_AxisConfig,    purpose: "Axis configuration parameters." }
    - { name: ST_HomeProfile,   purpose: "Homing parameters: switch input, direction, offset." }
  enums:
    - { name: E_AxisDomainState,    purpose: "Project-domain state above PLCopen axis state." }
    - { name: E_HomeFault,          purpose: "Homing-specific fault codes." }
  interfaces:
    - { name: IF_Resettable,        purpose: "Implements Reset() method." }

# Every GVL constant an importer can reference
public_constants:
  - { name: "GVL_MotionDefaults.r_DefaultVelocity_m_s", type: "REAL" }
  - { name: "GVL_MotionDefaults.r_DefaultAccel_m_s2",   type: "REAL" }

# POUs / types / constants that are compiled into the library but
# inaccessible to importers. Listed so the boundary is auditable.
internal_pous:
  - FB_HomeStateMachine            # used by FB_HomeSequence; not exported
  - FUN_LinearInterp_internal       # helper variant of the public FUN_LinearInterp
internal_types:
  - ST_HomeContext                  # implementation detail of FB_HomeSequence
internal_constants:
  - GVL_HomeInternal.t_MinDebounce_ms
```

**Why explicit internal list:** the importer-tooling validates that
nothing un-listed is callable. Helps catch the case where a POU was
added with default-public visibility but should have been internal.

---

## C. `CHANGELOG.md` — the human narrative

Markdown, [Keep a Changelog](https://keepachangelog.com) format:

```markdown
# Changelog — Acme.IECSkills.Motion

All notable changes to this library are documented here. Format follows
Keep a Changelog 1.1.0; versioning follows semver 2.0.0
([rules]( ../../../.agents/skills/iec-library-packaging/references/semver-rules.md)).

## [0.3.0] — 2026-05-20

### Added
- `FB_HomeSequence`: sub-state machine for homing with explicit
  handling of switch missing / stuck / index-not-detected /
  limit-reached / timeout failure modes.
- `FB_CamProfile`: vendor-portable cam profile selector; wraps
  `SMC_CamRegister` / `MC_CamTableSelect` / vendor-extended FB
  per `e_HardwareVariant`.

### Changed
- `FB_AxisWrapper`: `BufferMode` input now defaults explicitly to
  `MC_Aborting` (was previously left unwired, depending on caller).
  Existing callers that wired `BufferMode` are unaffected.

### Deprecated
- `FB_LegacyMove` — use `FB_AxisWrapper.IssueMove` instead.
  Removed in 1.0.0.

### Fixed
- `FB_AxisWrapper`: spurious `b_Faulted` for one scan on `MC_Power`
  rising edge. Root cause: error-state evaluated before `MC_Power.Status`
  stable. Fix: gate error evaluation on `Status`.

### Migration notes
- None required for 0.2 → 0.3; this is a MINOR release.

## [0.2.1] — 2026-05-14
...
```

---

## D. Release ritual

```text
1. Author confirms scope of the release (which POUs in / out).
2. Author writes draft CHANGELOG entry.
3. Skill: validate semver bump per semver-rules.md §F against the
   git diff between previous-version tag and HEAD.
4. Skill: regenerate LIBRARY.yml and PUBLIC.yml from the source.
5. Skill: run host compile + consumer pre-flight per semver-rules.md §I.
6. Skill: run iec-simulation-test scenarios against the consumer project.
7. Skill: run iec-evaluator score-only on every public POU; capture
   weighted-mean and per-POU min criterion in LIBRARY.yml.verification.
8. Operator: open CODESYS, navigate Library Manager, export .library
   from the host project (UI step; not MCP-exposed).
9. Operator: stage and commit LIBRARY.yml / PUBLIC.yml / CHANGELOG.md
   together. Commit message: `<library-name>: release v<version>`.
10. Operator: tag git commit `<library-name>-v<version>`; push tag.
11. Operator: copy the .library artefact to the project's release
    bucket (path documented in CONTRIBUTING.md).
```

---

## E. Naming for the namespace

Library names follow a reverse-DNS or vendor.team.domain pattern:

```
Acme.IECSkills.Motion
Acme.IECSkills.Diagnostics
Acme.IECSkills.Communications.Modbus
Acme.IECSkills.Communications.OpcUa
```

POU names inside a library are unprefixed (`FB_AxisWrapper`, not
`Acme.IECSkills.Motion.FB_AxisWrapper`) — CODESYS resolves the
namespace at the library boundary. The convention rule from
`iec-naming-conventions/references/conventions-table.md` still applies
(Hungarian prefix on vars, type prefix on types).

---

## F. Pragma cheat sheet (CODESYS-specific)

```iecst
{library 'CODESYS Util' 4.0.0.0}                              (* pin a dependency *)
{library 'CODESYS Standard' >= 3.5.17.0}                       (* minimum-pin *)
{attribute 'qualified_only'}                                   (* on a GVL — forces fully-qualified access *)
{attribute 'symbol' := 'read write'}                           (* on a public symbol *)
{attribute 'hide'}                                             (* on an internal POU — hides from importer browsing *)
{attribute 'no_check'}                                         (* on a POU — disables compiler checks; use rarely with rationale *)
{attribute 'deprecated' 'Use FB_NewThing instead; removed in 1.0.0'}  (* deprecation marker *)
```

The skill emits these pragmas as part of its
`{attribute 'qualified_only'}` discipline on GVLs and
`{attribute 'hide'}` on internal POUs.

---

## See also

- `semver-rules.md` — version bump matrix, dependency pin policies.
- `iec-fb-architect/references/fb-design-checklist.md` §I — per-POU reusability gate.
- `iec-evaluator/references/evaluation-rubric.md` §E — the rubric a library POU must clear.
- Keep a Changelog 1.1.0 — https://keepachangelog.com.
- Semantic Versioning 2.0.0 — https://semver.org.
- CODESYS Online Help — Library Manager, library pragmas.
