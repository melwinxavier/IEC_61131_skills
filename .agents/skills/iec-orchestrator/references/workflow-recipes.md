# Workflow Recipes — Reference

Reference material for `iec-orchestrator`. Eight canonical recipes
cover the recurring multi-step PLC engineering workflows. Each recipe
names the skill sequence, the input each step receives, the artefact
it produces, and the failure / fallback path.

The orchestrator does not redefine any sub-skill's contract — recipes
**reference** the contracts in each skill's SKILL.md.

---

## A. Shared phase template

Every recipe is composed from a five-phase template:

```
Foundation → Generation → Operational → Verification → Release
```

| Phase | Skills typically involved | What "done" means |
| --- | --- | --- |
| **Foundation** | `iec-naming-conventions`, `iec-fb-architect` | Naming convention applied, FB scaffold + interface declared. Compile clean. |
| **Generation** | `iec-st-generator` (default) OR the matching language generator OR a pattern skill (`iec-state-machine`, `iec-pid-control`) | Body emitted; compile clean. |
| **Operational** | `iec-alarm-handler`, `iec-diagnostics`, `iec-safety-interlock`, comms skills | Cross-cutting infrastructure wired (alarms, watchdogs, retain handling, comms). Compile clean. |
| **Verification** | `iec-simulation-test` (compile-only OR simulate per R11), `iec-scan-cycle`, `iec-deterministic-execution`, `iec-evaluator` (score-only) | Scenarios pass; static analysis clean; rubric ≥ 9/criterion (or R11-confidence-reduced). |
| **Release** | `iec-evaluator` (repair mode optional), `iec-library-packaging` | Threshold met; release artefact (or commit) produced. |

Phases are sequential within a recipe but may be revisited (e.g. the
evaluator may push back into Generation via a repair-class change).

---

## B. The eight recipes

### B.1 Recipe: **New control-loop FB** (PID-style)

*"Build me a temperature control loop FB with anti-windup and bumpless transfer."*

```
1. iec-naming-conventions      → confirm FB_<Domain>PID naming, unit suffixes
2. iec-fb-architect            → scaffold FB + ST_PIDParams + Reset method
3. iec-pid-control             → write velocity-form body w/ derivative on PV
4. iec-alarm-handler           → add saturation / setpoint-deviation alarms
5. iec-diagnostics             → wire scan-time monitor
6. iec-simulation-test         → run step-response scenario (R11-gated)
7. iec-evaluator (score-only)  → must reach ≥ 9 / criterion
8. (optional) iec-evaluator (repair) → iterate if score < 9
```

**Hand-off contract:**
- Step 1 → 2: confirmed names list.
- Step 2 → 3: empty FB with declaration block; `FB_init` method scaffold.
- Step 3 → 4: complete PID body; identified `b_OutSaturated` output.
- Step 4 → 5: alarm FB references attached to the PID FB.
- Step 5 → 6: complete project file ready to compile.
- Step 6 → 7: scenario pass / fail report.
- Step 7 → 8: scorecard.

**R11 caveat:** step 6 falls back to compile-only mode until R11 closes;
step 7 caps Correctness + Robustness at 7 with an explicit note.

**Reference example:** `examples/iec-pid-control/FB_PIDController.st`.

---

### B.2 Recipe: **New sequencer / state machine**

*"Build the batch reactor sequence: charge → mix → react → discharge → clean."*

```
1. iec-naming-conventions      → E_BatchState, FB_BatchSequencer
2. iec-fb-architect            → scaffold the FB; FB_init with sentinel state
3. iec-state-machine           → CASE-based body with priority transitions, per-state timeouts
4. iec-alarm-handler           → step-timeout alarms (one per state)
5. iec-diagnostics             → transition history ring buffer (PERSISTENT)
6. iec-safety-interlock        → wire interlocks (gate, e-stop, etc.) as transition guards
7. iec-simulation-test         → state-walk scenario covering every transition
8. iec-evaluator               → ≥ 9 / criterion, especially Reliability and Safety
```

**Alternative for parallel branches:** swap step 3 for `iec-sfc-generator`
(R18-gated; fallback to action bodies as ST methods).

**Reference example:** `examples/iec-state-machine/FB_TrafficLight.st`.

---

### B.3 Recipe: **Add industrial communication**

*"Add Modbus TCP polling for the Carlo Gavazzi energy meter at 1 Hz, plus OPC-UA exposure of the plant KPIs."*

```
1. iec-naming-conventions      → ST_EM340_RegMap, FB_EM340Comms, ST_PlantKPI
2. iec-fb-architect            → scaffold the comms FBs and the KPI struct
3. iec-modbus-client           → register-map decode, retry/backoff, CDAB word-order
4. iec-diagnostics             → comms watchdog FB
5. iec-alarm-handler           → comms-loss alarm cascading per group
6. iec-opcua-server            → configure namespace, Basic256Sha256, expose ST_PlantKPI
7. iec-simulation-test         → comms-loss recovery scenario (R11-gated)
8. iec-evaluator               → ≥ 9 / criterion
```

**Library gate:** step 3 requires the CODESYS Modbus TCP library;
step 6 requires the OPC-UA Server addon. Both checked at step 1
boundary.

**Cross-skill ordering:** Modbus before OPC-UA because OPC-UA's
namespace organisation depends on knowing what fields the engineering
struct ultimately exposes — Modbus's register-map struct populates that.

---

### B.4 Recipe: **Audit existing project**

*"Audit my project before sign-off — find every determinism violation, scan-cycle hotspot, and rubric gap."*

```
1. iec-deterministic-execution → walk the scope; emit DET-001..DET-020 findings
2. iec-scan-cycle              → walk for anti-patterns; emit before/after suggestions
3. iec-naming-conventions      → lint pass; emit violations
4. iec-evaluator (score-only)  → score every public POU against the rubric
5. (orchestrator)              → aggregate report; rank POUs by worst-criterion
6. (operator decides)          → which findings warrant the repair-loop
7. iec-evaluator (repair mode) → per-POU repair-class iterations on accepted findings
```

**Output:** consolidated report. The orchestrator does not auto-fix —
audit findings are operator-reviewed before any repair iteration runs.

**Stop condition:** `STOP_BUDGET_EXHAUSTED` or operator pause.
Phase 4 §1 MCP fix required for the evaluator's runnable form;
compile-only mode otherwise.

---

### B.5 Recipe: **Refactor for performance**

*"This task overruns 10 ms; find and fix the worst offenders."*

```
1. iec-scan-cycle              → static analysis; rank top 5 candidates
2. (operator approves which to refactor)
3. iec-st-generator            → apply the refactor (per scan-anti-patterns.md repair class)
4. iec-simulation-test         → run pre-existing scenarios against the new body
5. iec-deterministic-execution → confirm no determinism regression
6. iec-evaluator (score-only)  → score Performance + Reliability; ≥ 9 on both
7. (cycle through other candidates if budget allows)
```

**Behaviour preservation:** step 4 is mandatory and one-way (per
`iec-evaluator/references/repair-loop.md` §G). A refactor that
regresses scenarios is rolled back.

**Reference example:** `examples/iec-scan-cycle/FB_RecipeValidator_before.st`
→ `FB_RecipeValidator_after.st`.

---

### B.6 Recipe: **Add motion axis**

*"Bring up an axis: home it, jog it, position-control it from a recipe."*

```
1. iec-naming-conventions      → FB_AxisCtrl_<Name>, E_AxisDomainState
2. iec-fb-architect            → wrapper FB; scaffold per-axis state machine
3. iec-motion-control          → MC_Power gate; named FB instances per logical move;
                                 explicit BufferMode; per-axis error state machine
4. iec-state-machine           → domain state layered above PLCopen axis state
5. iec-alarm-handler           → motion errors (limit, follower, drive fault)
6. iec-diagnostics             → axis runtime stats (PERSISTENT run-hours, etc.)
7. iec-simulation-test         → move-profile scenarios (R11-gated)
8. iec-evaluator               → ≥ 9 / criterion, especially Reliability + Safety
```

**Library gate:** vendor PLCopen MC library required at step 1.
**Sub-recipe for homing:** step 3 internally invokes the homing sub-state machine
per `iec-motion-control/references/motion-state-model.md` §H.

---

### B.7 Recipe: **Multi-target HAL bring-up**

*"This project ships on three hardware variants (Simulator, Bench, Production_v1). Build the HAL."*

```
1. iec-naming-conventions      → ST_<Subsystem>_IO contract
2. iec-fb-architect            → engineering-side struct; FB_HAL_<Subsystem>_<Variant> scaffolds
3. iec-hardware-abstraction    → simulator variant first (CI-friendly); then bench; then production
4. iec-st-generator            → application FBs consume the engineering struct (variant-blind)
5. iec-diagnostics             → stale-event ring buffer; HAL-level scan-time
6. iec-simulation-test         → drive the simulator variant via scenario YAMLs
7. iec-evaluator               → ≥ 9 / criterion
```

**Build order matters:** Simulator first per `iec-hardware-abstraction`
SKILL.md (CI cannot run without it). Bench follows; Production_v1
last. Each variant's HAL body is its own FB; the application is
unchanged across all three.

---

### B.8 Recipe: **Release a library version**

*"Publish v0.3 of the Motion library."*

```
1. iec-evaluator (score-only)  → every public POU in the library scope
2. iec-deterministic-execution → audit on every public POU
3. iec-library-packaging       → semver bump decision; LIBRARY.yml + PUBLIC.yml regenerated
4. (host project compile)      → mcp__codesys__compile_project
5. iec-simulation-test         → consumer pre-flight (canonical consumer = examples/_reference)
6. iec-library-packaging       → CHANGELOG.md entry; operator approves
7. (operator)                  → export .library via CODESYS UI (MCP gap; surfaced)
8. (operator)                  → git commit + tag <library-name>-v<version>
```

**Pre-flight is the gate:** step 5 must compile clean against the
canonical consumer project AND every scenario must pass. A pre-flight
failure blocks the release; the orchestrator surfaces the failure and
stops.

**Semver bump decision:** step 3 uses
`iec-library-packaging/references/semver-rules.md` §F (diff →
bump). Mismatch surfaces; operator confirms.

---

## C. Composing custom workflows

When no recipe matches exactly, compose from the phase template (§A)
and the per-phase skill catalogue:

| Phase | Foundation | Generation | Operational | Verification | Release |
| --- | --- | --- | --- | --- | --- |
| Primary | `iec-naming-conventions`, `iec-fb-architect` | `iec-st-generator`, `iec-state-machine`, `iec-pid-control`, language generators (R18) | `iec-alarm-handler`, `iec-diagnostics`, `iec-safety-interlock`, `iec-modbus-client`, `iec-opcua-server`, `iec-motion-control`, `iec-hardware-abstraction` | `iec-simulation-test`, `iec-scan-cycle`, `iec-deterministic-execution`, `iec-evaluator` | `iec-library-packaging` |
| Constraint | Foundation always first | Pick one language generator per POU | Mix as needed | At least one verification skill per recipe | Only if releasing |

**Rule of thumb:** if a phase is skipped, document why. Skipping
verification is the most common slip; the orchestrator flags it.

---

## D. Hand-off contract format

The orchestrator's hand-off between steps follows a uniform shape:

```jsonc
{
  "from_step":   3,
  "from_skill":  "iec-pid-control",
  "to_step":     4,
  "to_skill":    "iec-alarm-handler",
  "artefact": {
    "pou_path":           "Application/FB_TempControl",
    "outputs_to_alarm":   ["b_OutSaturated", "r_SetpointDeviation_degC"],
    "compile_status":     "clean",
    "scenario_results":   null     // not yet at verification phase
  },
  "preconditions_for_next": [
    "iec-alarm-handler requires an existing FB with the named outputs",
    "iec-fb-architect skill has already been called to create the alarm FB scaffold"
  ]
}
```

The hand-off is **explicit** — the orchestrator does not assume the
next skill can find what it needs by inference. Every output the next
step depends on is named.

---

## E. R11 and R18 caveat propagation

When any recipe step is R11- or R18-gated, the orchestrator's final
report carries the caveat verbatim:

```
[caveat] R11 — iec-simulation-test ran in compile-only mode.
                Runtime evidence not produced; iec-evaluator
                Correctness + Robustness scored as
                n/a-confidence-reduced (capped at 7).
                Phase 4 §3 closure unblocks runtime evidence.

[caveat] R18 — iec-fbd-generator emitted scaffolding only.
                PLCopenXML body injection pending Phase 4 §4
                verification. Fallback: ST equivalent emitted
                via iec-st-generator as a sidecar.
```

The orchestrator does not silently work around the gates — it surfaces
them so the operator can decide whether the gate is acceptable for the
current task.

---

## F. Recipe selection heuristic

```
function pick_recipe(request):
    keywords = tokenize(request.lower())

    # Strong-match keywords map directly to recipes
    if any(k in keywords for k in ["pid", "control loop", "anti-windup", "temperature control"]):
        return recipe_B1

    if any(k in keywords for k in ["state machine", "sequence", "batch", "step controller"]):
        return recipe_B2

    if any(k in keywords for k in ["modbus", "opc-ua", "scada", "comms"]):
        return recipe_B3

    if any(k in keywords for k in ["audit", "review", "sign-off", "gate"]):
        return recipe_B4

    if any(k in keywords for k in ["performance", "scan time", "refactor", "optimize"]):
        return recipe_B5

    if any(k in keywords for k in ["motion", "axis", "servo", "mc_"]):
        return recipe_B6

    if any(k in keywords for k in ["hal", "variant", "simulator", "bench"]):
        return recipe_B7

    if any(k in keywords for k in ["library", "release", "publish", "version"]):
        return recipe_B8

    # Composition fallback: ask user OR pick the closest phase template
    return compose_from_phases(request)
```

The heuristic is intentionally simple — the orchestrator's value is
that it **commits** to a plan early, not that it second-guesses the
mapping.

---

## G. When the orchestrator says "no"

The orchestrator refuses (surfaces the refusal; does not silently
proceed) when:

- The request is single-skill. *Route directly to that skill.*
- The request would require a skill whose library / addon is not
  installed. *Surface the gate; stop.*
- The request requires SIL/PL safety certification. *Per AGENTS.md,
  out of scope; redirect to a TÜV-approved toolchain.*
- The request would silently bypass an evaluator failure. *Override
  exists for that (rubric §L); use it explicitly with sunset.*
- The request mixes goals in conflict (e.g. "rewrite this in IL but
  keep the safety disclaimers" — IL is deprecated for new code).
  *Push back; restate the conflict.*

---

## H. Recipe versioning

Recipes evolve with the catalog. When a recipe changes:

1. Update `workflow-recipes.md` in the same PR as any skill-contract
   change.
2. Bump `metadata.version` in `iec-orchestrator/SKILL.md` if the
   change is recipe-shape (input contract changes).
3. Note the change in the release CHANGELOG.

---

## See also

- `iec-orchestrator/SKILL.md` — the canonical body that consumes these recipes.
- `docs/phase2-skill-catalog.md` §2.1 — the dependency graph the recipes respect.
- `docs/phase4-experiments-and-reference-project.md` — R11 / R18 status.
- `iec-evaluator/references/repair-loop.md` §D — the repair classes
  the orchestrator hands off when invoking the evaluator's repair mode.
- `iec-library-packaging/references/semver-rules.md` §F — the version
  bump decision the release recipe consumes.
- `iec-deterministic-execution/references/determinism-audit.md` — the
  audit recipe's pattern catalogue.
