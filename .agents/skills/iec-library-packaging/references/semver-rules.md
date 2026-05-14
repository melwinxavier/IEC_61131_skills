# Semver Rules and Dependency Pin Policy

Reference material for `iec-library-packaging`. How to choose the next
version, what counts as a breaking change in an IEC library, and how
to pin upstream dependencies.

---

## A. Semver in the IEC 61131-3 library context

`MAJOR.MINOR.PATCH` — same shape as software libraries, with IEC-specific
clarifications.

| Component | Bumps when… | Customer-facing meaning |
| --- | --- | --- |
| `MAJOR` | A breaking change to the public API. | "Your code may not compile against this version without changes. Read the migration notes." |
| `MINOR` | A backward-compatible addition. | "Your existing code keeps working; new features are available." |
| `PATCH` | A backward-compatible bug fix or internal change. | "Upgrade freely; no functional change to your code." |

CODESYS adds a fourth field (`MAJOR.MINOR.PATCH.BUILD`) for build
numbering — use 0 for human-published versions; reserve increments for
automated build pipelines if applicable.

---

## B. Breaking-change matrix — what bumps MAJOR

A public-surface change in any of these categories is MAJOR:

| Change class | Example | Why MAJOR |
| --- | --- | --- |
| Public POU renamed | `FB_Pump` → `FB_PumpController` | Importers' call sites stop resolving |
| Public POU removed | `FB_LegacyPump` deleted | Same |
| Public method signature changed | `Run` gained a required parameter | Importers' calls fail compilation |
| Public method return type changed | `Run : BOOL` → `Run : E_RunResult` | Importers' downstream consumers may not accept the new type |
| Public struct field renamed | `r_Setpoint` → `r_TargetSetpoint` | Importers reading the field stop resolving |
| Public struct field removed | Drop `t_LegacyTimeout` | Same |
| Public struct field reordered (where order matters — rare in IEC) | Reorder fields of an exported `ST_*` accessed by index | Same |
| Public enum value renumbered | `E_State.Idle := 0` becomes `:= 1` | Importers with `RETAIN` of `E_State` shift after upgrade |
| Public enum value removed | Drop `E_State.LegacyMode` | Importers' `CASE` arms unreachable; warnings or errors |
| Public interface (IF_*) signature changed | `IF_Resettable.Reset` parameter added | All implementations break |
| Default value of public input changed | `r_Timeout : TIME := T#5s` → `T#10s` | Silent behavioural change; customers' tuning invalidated |
| Behavioural change without API change | A public FB's algorithm produces different outputs for the same inputs | Same as default-value change |

**Behavioural changes are MAJOR.** A "bug fix" that changes a public
FB's output for the same input is a breaking change — customers have
calibrated against the old behaviour.

---

## C. Non-breaking additions — MINOR

A MINOR bump is the right call for any of:

| Change | Example |
| --- | --- |
| New public POU added | New `FB_RampGen` exported |
| New optional input on a public method (with default) | `Run` gained `b_Verbose : BOOL := FALSE` |
| New output on a public method | `Run` gained `t_LastDuration : TIME` |
| New struct field appended (where order doesn't matter to importers) | Append `n_RetryCount` to `ST_AlarmRecord` |
| New enum value appended | `E_State` gained `E_State.Maintenance` (with a numeric value > any existing) |
| New interface (`IF_*`) added | New `IF_Diagnosable` introduced |
| New `VAR_GLOBAL CONSTANT` exposed | New tuning constant exposed |

**Rule of thumb:** if existing importer code compiles and behaves
identically after the upgrade, MINOR is correct.

---

## D. Internal-only changes — PATCH

PATCH bumps cover everything that is invisible to importers:

- Bug fix in a public POU **whose behaviour was already documented as
  the correct behaviour**. (If the bug fix changes the de-facto contract,
  it's MAJOR — see §B's last row.)
- Changes to internal POUs (`internal_pous` per `PUBLIC.yml`).
- Comment / documentation / cosmetic refactor.
- Performance improvement that doesn't change outputs.
- Library-internal dependency-version bump that doesn't change public API.

---

## E. Special case: 0.x.y series

Per semver convention, `0.y.z` is pre-1.0 unstable. Breaking changes
may land in MINOR (`0.1 → 0.2`). The first `1.0.0` release crystallises
the public API.

For this project's libraries, treat `0.x.y` as "work in progress" — do
not deploy to customer sites. Promote to `1.0.0` only when the public
API has stabilised across at least one full Phase-cycle of internal
use.

---

## F. Pre-flight diff → version bump heuristic

```
function decide_bump(previous_version, diff):
    if any change in diff matches §B (breaking):
        return MAJOR
    if any change in diff matches §C (additive):
        return MINOR
    return PATCH
```

The skill emits the decision **with the offending lines from the diff**,
so the operator can verify. If the operator disagrees, they edit the
classification — the skill does not silently override.

---

## G. Dependency pin policy

Every dependency lists a version and a pin policy:

| Policy | Meaning | Use for |
| --- | --- | --- |
| `exact` | Importer must use exactly this version. | Vendor-provided libraries where compatibility across versions is not guaranteed (e.g. CODESYS SoftMotion). |
| `minimum` | Importer must use at least this version; later compatible versions OK. | Stable upstream libraries with strong semver discipline (e.g. `CODESYS Standard`). |
| `range` | Importer must use a version in `[min, max)`. | Upstream libraries with known-bad versions in a range. |

**Default in this skill: `exact`.** It's the safest default; operators
relax to `minimum` only when they've verified the broader compatibility.

CODESYS-specific pragma form:

```iecst
{library 'CODESYS Util' 4.0.0.0}
{library 'Acme.IECSkills.Diagnostics' >= 0.2.0 < 0.3.0}
```

---

## H. Deprecation policy

A deprecation cycle has a deprecation version and a removal version:

```
v0.5.0  — FB_OldThing marked deprecated
          ({attribute 'deprecated' 'Use FB_NewThing instead; removed in 1.0.0'})
v0.6.0  — still present, still warned
v0.7.0  — still present, still warned
v1.0.0  — FB_OldThing removed (MAJOR bump)
```

Minimum two MINOR versions of warning before removal. Removal is always
a MAJOR bump (`§B` last row equivalent).

**Refuse to emit a deprecation without a removal version.** The whole
point of a deprecation is that the importer knows when the warning
becomes an error.

---

## I. Upgrade test (the canonical pre-flight)

For every release, the consumer project compiles cleanly against the
new version AND the new version's `iec-simulation-test` scenarios pass:

```
1. Open consumer project pinned to previous library version.
2. Bump pin to new library version.
3. Compile. (Pass = backward compatible for declared API surface.)
4. Run all scenarios. (Pass = no regression in behaviour.)
5. Iff (3) and (4) pass: tag and ship.
```

**A compile failure at step 3 means the version is wrong** — either
the change was breaking (need MAJOR) or the change was un-needed
(revert).

A scenario failure at step 4 with compile success at step 3 is the
sneaky case — the API didn't change but the behaviour did. That's
MAJOR per §B last row; do not ship as MINOR or PATCH.

---

## J. Changelog format (matches `LIBRARY.yml` machine-readable + human notes)

```markdown
# Changelog — Acme.IECSkills.Motion

## 0.3.0 — 2026-05-20

### Added
- FB_HomeSequence: sub-state machine for homing with index detection.
- FB_CamProfile: vendor-portable cam profile selector wrapper.

### Changed
- FB_AxisWrapper: `BufferMode` input now defaults to `MC_Aborting` explicitly.

### Deprecated
- FB_LegacyMove (use FB_AxisWrapper.IssueMove; removed in 1.0.0).

### Fixed
- FB_AxisWrapper: spurious `b_Faulted` on `MC_Power` enable rising edge.

## 0.2.1 — 2026-05-14
...
```

Auto-generated from `git log`; operator-reviewed before tagging the
release.

---

## K. Common pitfalls

| Pitfall | Symptom | Fix |
| --- | --- | --- |
| "Refactor" releases that rename internal helpers and break customers | Pre-flight catches it; release blocked | If the helper was actually internal, the customer was relying on undocumented behaviour — coordinate the fix. If it was de-facto public, bump MAJOR. |
| MINOR releases that add a new required parameter | Backward-incompatible by construction | Add the parameter with a default, OR bump MAJOR |
| PATCH releases that "improve" PID tuning | Customers' calibrations break silently | Behavioural change is MAJOR; expose new behaviour behind a new public POU or a config flag |
| Float-pinned dependency | Customer's project compiles today, breaks tomorrow when upstream pushes a "compatible" release | Pin `exact` until upstream's semver discipline is verified |
| Deprecation without removal version | Customers don't know when to act | Refuse to emit deprecation without `removed in <version>` |
| Library export without compile pre-flight | First customer report fixes the bug | Pre-flight is mandatory per §I |

---

## See also

- `library-manifest-template.md` — LIBRARY.yml, PUBLIC.yml, CHANGELOG.md shapes.
- `iec-fb-architect/references/fb-design-checklist.md` §I — per-POU reusability gate.
- `iec-evaluator/references/evaluation-rubric.md` §E — the rubric a library POU must clear.
- `iec-simulation-test/references/scenario-format.md` — the pre-flight scenario contract.
- Semantic Versioning 2.0.0 — https://semver.org (project follows verbatim).
- CODESYS Online Help — Library Manager, library pragmas (`{library ...}`).
