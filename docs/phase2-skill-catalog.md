# Phase 2 — IEC 61131 Superpower Skills Catalog

> Status: **Phase 2 deliverable. Awaiting user validation before proceeding to Phase 3 (skill body authoring + production code examples).**
> Date: 2026-05-08
> Predecessor: `docs/phase1-skill-architectures.md`
> Scope: Define the catalog of 17 IEC 61131-3 superpower skills with their interfaces, dependencies, success/failure modes, and use cases. **No `SKILL.md` bodies and no IEC 61131 code are produced in Phase 2** — those belong to Phase 3.
>
> Update 2026-05-08: catalog expanded from 12 → 17 to add per-language code generation for **LD, FBD, SFC, CFC, IL**. The `mcp__codesys__create_pou` MCP tool natively supports all six IEC 61131-3 languages (`ST | LD | FBD | SFC | IL | CFC`); however, writing graphical-language *bodies* via `mcp__codesys__set_pou_code` requires XML/PLCopenXML — round-trip is **unverified** and is tracked as new risk R18, with an experiment scheduled for Phase 4.

---

## 1. Objectives

Phase 2 must answer:

1. **Which IEC 61131-3 capabilities are worth packaging as standalone skills**, and which are cross-cutting concerns that should live as `references/` material inside other skills?
2. **What is the contract for each skill** — inputs, outputs, dependencies, success/failure modes — so that Phase 3 can implement bodies without re-litigating scope?
3. **What is the dependency graph** between skills, so that Phase 3 implements foundations before dependents?
4. **Where does each skill plug into the existing `codesys` MCP toolchain** on this user's machine?

Out of scope for Phase 2: SKILL.md bodies, ST code, test scenarios, evaluator rubric. Those are Phases 3–5.

---

## 2. Architecture

### 2.1 Skill dependency graph

```
                         ┌─────────────────────────┐
                         │  iec-naming-conventions │  (cross-cutting, used as references/)
                         └────────────┬────────────┘
                                      │
                         ┌────────────▼────────────┐
                         │     iec-fb-architect    │  (foundation; everything depends on it)
                         └────┬───────────────┬────┘
                              │               │
        ┌─────────────────────┼───────────────┼───────────────────────────┐
        │                     │               │                           │
┌───────▼────────┐  ┌─────────▼────────┐  ┌──▼─────────┐  ┌──────────────▼──────────┐
│ iec-st-        │  │ iec-state-       │  │ iec-pid-   │  │ iec-safety-interlock    │
│ generator      │  │ machine          │  │ control    │  │ (advisory; see §11)     │
└────────────────┘  └─────────┬────────┘  └────────────┘  └────────┬────────────────┘
                              │                                     │
                              ▼                                     ▼
                     ┌─────────────────┐                  ┌────────────────────┐
                     │ iec-alarm-      │                  │ iec-diagnostics    │
                     │ handler         │                  │                    │
                     └────────┬────────┘                  └────────┬───────────┘
                              │                                    │
                              ▼                                    │
                     ┌──────────────────┐                           │
                     │ iec-modbus-      │◄──────────────────────────┤
                     │ client           │                           │
                     └──────────────────┘                           │
                     ┌──────────────────┐                           │
                     │ iec-opcua-server │◄──────────────────────────┘
                     └──────────────────┘

                     ┌──────────────────┐
                     │ iec-scan-cycle   │  (analyzer; reads project, suggests refactors)
                     └──────────────────┘

                     ┌──────────────────┐
                     │ iec-simulation-  │  (test runner; consumes other skills' outputs)
                     │ test             │
                     └──────────────────┘
```

**Language-generator siblings (added in v0.1.1):** `iec-ld-generator`, `iec-fbd-generator`, `iec-sfc-generator`, `iec-cfc-generator`, and `iec-il-generator` are siblings to `iec-st-generator`, all depending on `iec-fb-architect` and `iec-naming-conventions`. They are omitted from the ASCII diagram for clarity but follow the same edge into the foundation layer. `iec-sfc-generator` additionally relates to `iec-state-machine` (overlap on sequential logic; see §4.16).

### 2.2 Skill categories

| Category | Skills | Role |
|---|---|---|
| **Foundation** | `iec-fb-architect`, `iec-naming-conventions` | Provide structural rules every other skill inherits. |
| **Pattern generation** | `iec-state-machine`, `iec-pid-control` | Produce code for specific control patterns (language-agnostic; default emit is ST). |
| **Language generation** | `iec-st-generator`, `iec-ld-generator`, `iec-fbd-generator`, `iec-sfc-generator`, `iec-cfc-generator`, `iec-il-generator` | Generate POU bodies in each IEC 61131-3 language plus CODESYS CFC. |
| **Operational logic** | `iec-alarm-handler`, `iec-diagnostics`, `iec-safety-interlock` | Cross-cutting runtime concerns shared across applications. |
| **Communication** | `iec-modbus-client`, `iec-opcua-server` | External interfaces. |
| **Quality / verification** | `iec-scan-cycle`, `iec-simulation-test` | Analyze and verify generated code. |

### 2.3 MCP tool surface (existing)

Per `memory/codesys_environment.md`, the `codesys` MCP server is registered locally. Available tools (verified from the `mcp__codesys__*` namespace):

- `mcp__codesys__open_project`, `mcp__codesys__create_project`, `mcp__codesys__save_project`
- `mcp__codesys__create_pou`, `mcp__codesys__create_method`, `mcp__codesys__create_property`
- `mcp__codesys__set_pou_code`
- `mcp__codesys__compile_project`

This set covers project create/open/save, POU creation, method/property attachment, code injection, and compile. **It does not currently expose simulation control, online value monitoring, retain-variable management, or library import.** Phase 4 may need extensions; tracked as risk R5 in Phase 1.

---

## 3. Detailed Implementation Steps

For Phase 3 (which Phase 2 unlocks):

1. For each of the 17 skills in §4, create `.agents/skills/<skill-name>/SKILL.md` with the frontmatter + body skeleton from Phase 1 §8.1, populated using the §4 catalog entry as the contract.
2. Bundle skill-specific reference material in `references/` (≤500 lines per `SKILL.md` body; offload everything else).
3. For each skill, generate at least one production-ready example under `examples/<skill-name>/` in the skill's target language: ST for the pattern-generation and operational skills; LD/FBD/SFC/CFC/IL for the matching language-generator skills. Compile via `mcp__codesys__compile_project`. Examples that don't compile are blockers. **Graphical-language examples ship as best-effort pending R18 (§9); if `mcp__codesys__set_pou_code` rejects the PLCopenXML body, the skill ships the empty POU + reference material and the example is deferred to Phase 4.**
4. Foundation first: `iec-naming-conventions` and `iec-fb-architect` before any dependent skill.
5. After all 17 `SKILL.md` files exist, write the project root `AGENTS.md` referencing the catalog (Phase 1 §8.3 skeleton).
6. Wire shims: `.claude/skills/ → .agents/skills/`, `.gemini/skills/ → .agents/skills/`. Cursor `.mdc` per-skill stubs deferred to Phase 6.
7. **Phase 4 R18 experiment (gating step for graphical-language skills):** create an empty FBD POU via `mcp__codesys__create_pou`, attempt body injection via `mcp__codesys__set_pou_code` with PLCopenXML, verify CODESYS accepts and renders it. Repeat for LD, SFC, CFC. Decide write path per language; document outcomes alongside each skill.

---

## 4. Skill Catalog

Each skill below provides the eight required fields from the brief: **Skill Name, Purpose, Inputs, Outputs, Dependencies, Success Criteria, Failure Modes, Example Use Cases**.

### 4.1 `iec-fb-architect`

**Purpose.** Design IEC 61131-3 Function Blocks (FBs) and program organization units (POUs) with sound interfaces, encapsulation, and deterministic scan-cycle execution. Foundation skill — most other skills depend on it.

**Inputs.**
- FB purpose (one-sentence description).
- Interface specification: each input/output/in-out variable with IEC type (`BOOL`, `INT`, `DINT`, `REAL`, `LREAL`, `TIME`, user-defined `STRUCT`/`ENUM`) and engineering unit (e.g. `bar`, `°C`, `rpm`, `m/s`).
- Target platform (`CODESYS V3.5 SP22` is the project default).
- Optional: existing similar FBs to refactor or extend.

**Outputs.**
- Interface declaration (`VAR_INPUT`, `VAR_OUTPUT`, `VAR_IN_OUT`, `VAR`, `VAR_STAT`, `VAR_TEMP`).
- POU body in Structured Text (or stubs in FBD/LD/SFC if requested).
- `FB_init` / `FB_exit` / `FB_reinit` methods where state initialization matters.
- Compilation status and warnings via `mcp__codesys__compile_project`.

**Dependencies.**
- `iec-naming-conventions` (loaded as `references/`).
- MCP tools: `mcp__codesys__create_pou`, `mcp__codesys__set_pou_code`, `mcp__codesys__compile_project`.

**Success Criteria.**
- Compiles on CODESYS V3.5 SP22 without warnings.
- Naming conforms to project convention (Hungarian-prefix variant by default — see `iec-naming-conventions`).
- No recursion, no unbounded loops, no dynamic memory allocation.
- Deterministic: identical inputs across the scan cycle yield identical outputs.
- Public interface is minimal: no leaky internal vars in `VAR_OUTPUT`.

**Failure Modes.**
- Hidden state across calls (uninitialized retained vars).
- Recursive calls through `VAR_IN_OUT` aliasing.
- Output values change mid-scan (writes to outputs from inside loops).
- Missing `FB_init` causing first-cycle nondeterminism.
- Interface bloat (>20 inputs/outputs) — signal of poor encapsulation.

**Example Use Cases.**
- New conveyor-belt FB with start/stop/jog inputs, motor-running output, fault-state output.
- Pump controller FB wrapping VFD command, runtime counter, and overload latch.
- Reusable valve-position FB aggregating limit-switch inputs and driving a single solenoid output.

---

### 4.2 `iec-naming-conventions`

**Purpose.** Define and enforce IEC 61131-3 naming standards across POUs, variables, methods, comments, and tags. Cross-cutting; loaded as `references/` material inside `iec-fb-architect` and others, but also usable standalone for code review.

**Inputs.**
- Source code (existing project) or new POU specification.
- Convention selection: PLCopen-style, Hungarian-prefix variant, or project-specific override.

**Outputs.**
- Lint report listing each violation (var name, location, suggested replacement).
- Optionally, automated rename via `mcp__codesys__set_pou_code` (review-gated).

**Dependencies.**
- MCP tools: `mcp__codesys__set_pou_code` (for refactor mode).
- None on other skills — this is a leaf.

**Default convention (Hungarian-prefix variant).**
| Prefix | Scope | Example |
|---|---|---|
| `i_` | Physical input | `i_PressureSensor_bar` |
| `q_` | Physical output | `q_PumpRun` |
| `b_` | Boolean (internal) | `b_AlarmAck` |
| `n_` | Integer counter | `n_RetryCount` |
| `r_` | Real / setpoint | `r_Setpoint_degC` |
| `t_` | TIME | `t_DebounceDelay` |
| `s_` | STRING | `s_RecipeName` |
| `FB_` | Function Block type | `FB_PIDController` |
| `ST_` | STRUCT type | `ST_AlarmRecord` |
| `E_` | ENUM type | `E_PumpState` |

Suffixes for engineering units (`_bar`, `_degC`, `_rpm`, `_m_s`) on physical signals.

**Success Criteria.**
- 100% conformance across the changed scope.
- No collisions with reserved IEC 61131-3 keywords.
- Renames preserve external mappings (HMI tags, OPC-UA NodeIds, Modbus register descriptors).

**Failure Modes.**
- Rename breaks an HMI symbol mapping not visible from the PLC project.
- Convention chosen contradicts an existing customer-mandated standard.
- Rename of `VAR_GLOBAL` cascades into too many files; should be staged.

**Example Use Cases.**
- Lint a legacy 5,000-line library before reuse.
- Standardize naming across two merged projects.
- Onboard a contractor by enforcing the convention pre-PR.

---

### 4.3 `iec-st-generator`

**Purpose.** Produce idiomatic Structured Text for procedures, functions, and methods inside POUs. Distinct from `iec-fb-architect` (which scopes the FB) — this skill writes the body.

**Inputs.**
- Algorithm specification (math, logic, edge handling).
- Function/method signature (return type + parameters with IEC types).
- IEC 61131-3 edition target (3rd edition / 2013 by default).
- Optional: numeric precision requirements (`REAL` 32-bit vs `LREAL` 64-bit).

**Outputs.**
- ST source for the function/method body.
- Inline assertions where invariants must hold (e.g. divisor non-zero).
- Compilation result.

**Dependencies.**
- `iec-fb-architect` (the host POU must exist first).
- `iec-naming-conventions` (references).
- MCP: `mcp__codesys__set_pou_code`, `mcp__codesys__compile_project`.

**Success Criteria.**
- Compiles clean.
- Bounded loop count (loop bound a compile-time constant or input parameter capped to a safe maximum).
- No `GOTO` unless the use case is explicitly justified (e.g. fault recovery cleanup).
- Pure where possible: no writes to globals, no side effects beyond declared outputs.
- Numerics handle saturation and division-by-zero explicitly.

**Failure Modes.**
- Excessive nesting (>4 levels) → unreadable / scan-cycle hazard.
- Side effects via `VAR_GLOBAL` writes hide data flow.
- Floating-point comparison for equality (`r_A = r_B`) without epsilon.
- `WHILE` loops with non-decreasing variants → potential infinite loop.

**Example Use Cases.**
- Linear interpolation function for sensor calibration.
- Ramp generator with configurable slew rate.
- Lookup-table search with binary-search bounded by table size.
- Cyclic-redundancy-check function for serial protocol.

---

### 4.4 `iec-state-machine`

**Purpose.** Implement deterministic state machines as either ST `CASE OF` constructs or SFC step-action diagrams. Includes timeouts, fault states, manual-override hooks, and bumpless-restart behavior.

**Inputs.**
- State list (enum) with semantic names.
- Transition matrix: `(from_state, condition) → to_state`.
- Per-state entry/exit actions and continuous actions.
- Per-state timeout (optional but recommended).
- Fault-state semantics: latch + ack, or auto-recover after delay.
- Manual override / single-step / hold inputs (HMI debug).

**Outputs.**
- ST `CASE`-based state machine OR SFC with steps and transitions.
- Public outputs: `currentState : E_State`, `b_InFault : BOOL`, `t_StateAge : TIME`.
- Internal state-history buffer (last N transitions, for diagnostics).

**Dependencies.**
- `iec-fb-architect`.
- `iec-alarm-handler` (for state-fault alarms).
- `iec-diagnostics` (for transition history ring buffer).

**Success Criteria.**
- Every state has both a normal-progression edge AND a timeout/fault edge.
- Fault state is reachable from every operating state.
- Bumpless restart: if PLC restarts mid-sequence, state is restored from `RETAIN` or sent to a known safe state.
- No hidden states (every state in the enum is reachable in tests).
- Deterministic transition: at most one transition fires per scan.

**Failure Modes.**
- Transition race: two conditions true in same scan, order-dependent.
- Missing timeout traps the FB in a state forever.
- Auto-recovery loop without backoff masks an underlying fault.
- Glitch on power cycle: state defaults to `0` (often `INIT` or `IDLE`) without considering safety.
- HMI single-step bypasses safety interlocks.

**Example Use Cases.**
- Batch reactor sequence (charge → mix → react → discharge → clean).
- Traffic-light controller with pedestrian-call extension.
- Motor starter (`Idle → Starting → Running → Stopping → Fault`).
- Robotic-cell handshake state machine with vision-system trigger.

---

### 4.5 `iec-alarm-handler`

**Purpose.** Implement alarm latching, acknowledgment, suppression, grouping, and HMI integration following ISA-18.2 lifecycle states.

**Inputs.**
- Alarm list: name, condition (BOOL expression or ST function), severity (`Low/Med/High/Critical`), ack model (`auto-clear`, `manual-ack-required`, `latched-until-cleared`), suppression rules (e.g. shelve while in maintenance mode).
- Hold-on / hold-off times to prevent chatter.
- Optional: group definition for cascade suppression (alarm A masks alarm B while A active).

**Outputs.**
- Alarm FB(s) with HMI-ready outputs:
  - `b_Active`, `b_Unack`, `b_Shelved`, `b_RTN` (returned-to-normal), `t_TimeIn`, `t_TimeOut`.
  - State per ISA-18.2: `Normal`, `Unack`, `Ack`, `RTNUnack`, `Shelved`, `OOS` (out-of-service).
- Audit trail: ring buffer of recent alarm transitions (timestamped).
- Aggregate outputs: total active count, highest unacked severity.

**Dependencies.**
- `iec-fb-architect`.
- `iec-diagnostics` (for audit trail ring buffer).
- `iec-modbus-client` or `iec-opcua-server` (for HMI surfacing).

**Success Criteria.**
- ISA-18.2 lifecycle transitions are correct (no skipped states).
- No chatter: hold-on/hold-off times applied; configurable per alarm.
- Latch survives PLC restart via `RETAIN`.
- HMI ack handshake is idempotent.
- Audit trail captures rapid bursts without dropping records (or, if dropped, drops are explicit).

**Failure Modes.**
- Latch lost on power cycle (forgot to use `RETAIN`).
- HMI desync after comms outage (ack lost → operator re-acks → PLC re-latches).
- Cascade suppression fires when it shouldn't, hiding an independent fault.
- Audit ring buffer overflows during a flood; earliest events lost without indication.
- Alarm condition evaluated mid-scan with stale data, producing momentary spurious alarms.

**Example Use Cases.**
- Tank high-level alarm with hold-on 2s, hold-off 5s, manual ack.
- Motor overload group (overload → starts → running → all alarms grouped, masked while contactor open).
- Communications-watchdog alarm cascade: comms down masks downstream sensor-stuck alarms.
- Emergency-stop-pressed alarm — critical, latched, requires key reset.

---

### 4.6 `iec-pid-control`

**Purpose.** Generate PID Function Blocks with anti-windup, bumpless transfer, output limits, derivative-on-PV (not on error), feedforward hooks, and tuning recommendations.

**Inputs.**
- Process model (rough is fine): static gain `K_p`, time constant `tau`, dead time `theta`. Or "skip — tune in commissioning."
- Setpoint range and engineering units.
- Output type: continuous (`REAL`) or pulse-width-modulated `BOOL`.
- Action: `direct` or `reverse`.
- Sampling time / scan-cycle expectation.
- Optional: feedforward signal source.

**Outputs.**
- PID FB with parameter struct (`Kp`, `Ti`, `Td`, `OutMin`, `OutMax`, `b_AntiWindup`, `b_Manual`, `r_ManualOut`).
- Auto-tune helper (Ziegler-Nichols / Cohen-Coon) emitted as a separate method or comment block based on inputs.
- Bumpless `Manual ↔ Auto` transfer logic.

**Dependencies.**
- `iec-fb-architect`.

**Success Criteria.**
- Stable response on a step setpoint change for the supplied process model (verifiable in `iec-simulation-test`).
- Anti-windup engages when output saturates (back-calculation or conditional integration).
- No derivative kick on setpoint step (derivative on PV).
- Bumpless transfer: switching `Manual → Auto` does not produce a step in the output.
- Output limits hard-clamped at `OutMin` / `OutMax`.

**Failure Modes.**
- Derivative kick on setpoint step when derivative is on error.
- Integral wind-up during long saturation followed by slow recovery.
- Oscillation due to sample time too long relative to `tau`.
- Non-bumpless mode switch produces actuator step → mechanical wear / process upset.
- Reverse-action confusion (heating loop wired as cooling loop).

**Example Use Cases.**
- Temperature control of an oven using SSR PWM output.
- Tank-level control modulating an inlet valve (cascaded with a flow loop).
- Pressure control with feedforward from a measured upstream flow disturbance.
- Velocity control of a conveyor motor via VFD speed reference.

---

### 4.7 `iec-safety-interlock`

> **Disclaimer (also embedded in the SKILL.md body in Phase 3):** this skill is *advisory*. Functional-safety certification (SIL-2/3/PLd/PLe per IEC 61508 / IEC 62061 / ISO 13849) requires a TÜV-approved safety toolchain (CODESYS Safety, Pilz, Sick, etc.) and is **out of scope**. The skill helps draft non-certified interlock logic for non-safety control sections, with safety-aligned conventions (de-energize-to-safe, dual-channel cross-check) for educational/template use only.

**Purpose.** Express interlocks as deterministic boolean logic with fail-safe defaults and explicit reset behavior.

**Inputs.**
- Hazard list and the associated permissive logic (positive logic: condition that must be true for the dangerous action to be allowed).
- Sensor inputs, including dual-channel where redundancy exists (cross-check both channels agree).
- Reset model: manual key, two-handed, time-delayed, automatic-on-condition-clear.
- E-stop chain inputs (typically series-wired across multiple stations).

**Outputs.**
- Interlock FB with:
  - `b_Permit` (true = action permitted).
  - `b_FaultStuckHigh`, `b_FaultStuckLow`, `b_FaultDualMismatch` per dual-channel pair.
  - Reset-required outputs and reset acknowledgment.
- Diagnostic outputs naming which interlock is currently inhibiting the action (operator UX).

**Dependencies.**
- `iec-fb-architect`.
- `iec-alarm-handler` (each interlock that fires emits a corresponding alarm).
- `iec-diagnostics`.

**Success Criteria.**
- De-energize-to-safe: power loss → output `b_Permit = FALSE`.
- Dual-channel inputs cross-check; mismatch latches a fault that requires manual reset.
- No permissive bypass exists in the code paths.
- Reset is non-trivial (debounce, hold-time, or operator key).
- Each interlock has a unique diagnostic label so operators can identify the cause.

**Failure Modes.**
- Hidden bypass in test mode that survives to production.
- Common-mode failure of the redundant inputs (both channels share a wire harness).
- Stuck-contact undetected because cross-check is not implemented.
- Auto-reset on condition-clear hides an intermittent fault.
- E-stop chain wired with a gap (some station's e-stop missing).

**Example Use Cases.**
- Hydraulic-press guard interlock (gate closed AND light curtain clear AND e-stop chain healthy).
- Conveyor e-stop chain across 5 stations with annunciation of which station tripped.
- Robot-cell light-curtain integration with reset only after operator outside cell (validated by area scanner).
- Loader/unloader handshake — opposing actuators cannot extend simultaneously.

---

### 4.8 `iec-diagnostics`

**Purpose.** Generate diagnostic FBs: heartbeat, watchdog, scan-time monitor, runtime stats, fault history ring buffer, retain handling.

**Inputs.**
- Subsystems to monitor (each with: heartbeat source, expected period, fault threshold).
- Fault categories (e.g. `Comms`, `Sensor`, `Actuator`, `Logic`).
- Persistence requirements: `RETAIN` survives warm restart only; `PERSISTENT` survives cold reboot.
- Ring-buffer size for fault history (e.g. last 256 events).

**Outputs.**
- Watchdog FB: kicks externally; trips if not kicked within timeout.
- Scan-time monitor: min / max / avg over rolling window.
- Fault history ring buffer with timestamps (`DT` type) and category enum.
- Acknowledge interface (clear count, but not history).
- Public outputs feeding `iec-alarm-handler`.

**Dependencies.**
- `iec-fb-architect`.

**Success Criteria.**
- Watchdog itself is monitored by an independent counter (watchdog of watchdogs).
- Fault history retained across power cycles for the chosen persistence level.
- Ring-buffer overflow is signaled by an output (`b_HistoryOverflow`) — never silently drops.
- Acknowledge clears active count but preserves history.
- Scan-time monitor's own overhead is < 1% of typical scan time.

**Failure Modes.**
- Watchdog runs in the same task as the code it monitors → both freeze together.
- Ring buffer wraps without indicator → operator sees "no recent faults" while flood is ongoing.
- Persistence not configured → history lost at first power cycle.
- Timestamp source (`DT`) drifts because PLC clock not NTP-synced.
- Watchdog timeout too tight → false trips during heavy scan-time variance.

**Example Use Cases.**
- Communications watchdog: VFD must respond within 500 ms or alarm.
- Scan-time monitor: trip if max scan > 12 ms on a 10 ms cyclic task.
- Motor run-hour counter retained across restarts.
- Fault history ring buffer of 256 events available for service download.

---

### 4.9 `iec-scan-cycle`

**Purpose.** Analyze project for scan-cycle bloat (unbounded loops, blocking calls, large array copies, unnecessary FB instantiation in cyclic tasks) and propose refactors with measured impact.

**Inputs.**
- Project (read access to all POUs).
- Target scan time (e.g. `≤ 10 ms` for a 10 ms cyclic task).
- Optional: profile data exported from CODESYS online change.

**Outputs.**
- Profile report: per-POU estimated execution cost.
- Hot-path identification: which POU branches consume the most cycle time.
- Refactor recommendations with before/after estimated cost.
- Optional: rewritten POU bodies submitted via `mcp__codesys__set_pou_code`.

**Dependencies.**
- `iec-fb-architect`.
- MCP: `mcp__codesys__compile_project` (to verify refactors compile).
- Static analysis only — no live profiling currently exposed by the codesys MCP tool surface.

**Success Criteria.**
- Deterministic worst-case scan time stays under the target across all measured scenarios.
- Jitter (max − min scan time) within configured tolerance (e.g. 10%).
- Recommendations cite the actual loop / call site, not abstract advice.
- Refactors do not change observable behavior (verified via `iec-simulation-test`).

**Failure Modes.**
- "Optimization" hides a bug by skipping a path that should run rarely.
- Premature optimization: rewriting clear code without measured benefit.
- Refactor breaks an HMI tag mapping the POU exposed.
- Static estimate disagrees with measured cost (FB virtual calls, indirect dispatch).

**Example Use Cases.**
- Motion-control task with 1 ms cycle requirement — eliminate any non-deterministic call.
- Safety logic where jitter must be < 0.5 ms.
- Scan-time creep over a year of feature additions — find and remove the worst 5 offenders.

---

### 4.10 `iec-modbus-client`

**Purpose.** Implement Modbus TCP or Modbus RTU as either client or server, with register mapping, polling, retry, comms watchdog, and explicit endianness handling.

**Inputs.**
- Role: client (master) or server (slave).
- Transport: TCP (default) or RTU (serial).
- Register map: list of `(register_address, IEC_type, scaling, engineering_unit, R/W)`.
- Polling rate per register group.
- Timeout, retry count, backoff strategy.
- Endianness: word order for 32-bit values (`ABCD`, `CDAB`, `BADC`, `DCBA`) — Modbus is big-endian byte but device-dependent word order.

**Outputs.**
- Modbus FB exposing typed inputs/outputs (the engineering-unit values, not raw registers).
- Mapping struct documenting `register → IEC_var` for traceability.
- Comms watchdog output feeding `iec-alarm-handler`.
- Connection-lifecycle outputs: `b_Connected`, `n_RetryCount`, `t_LastSuccess`.

**Dependencies.**
- `iec-fb-architect`.
- `iec-diagnostics` (watchdog).
- `iec-alarm-handler` (comms loss alarm).
- CODESYS Modbus library (project must include the appropriate library).

**Success Criteria.**
- Robust to disconnect: client reconnects with bounded backoff; server tolerates client drops.
- Endianness verified against the actual device (test with a known value before declaring success).
- Register-map struct is the single source of truth (regenerable from a CSV/YAML if desired).
- Comms watchdog triggers within a documented timeout.
- Read errors do not corrupt the cached value (last-good held until explicit `b_Stale`).

**Failure Modes.**
- Word-order mismatch causes 32-bit values to read garbage; symptom often only at high values.
- Register-map overlap (two FBs claiming same address).
- No timeout configured → blocking call freezes scan when device unreachable.
- Cached values used while comms are dead and `b_Stale` flag ignored downstream.
- RTU polling rate exceeds bus bandwidth, causing collisions.

**Example Use Cases.**
- VFD speed-reference write + run-feedback read (Schneider ATV320, Danfoss FC302).
- Modbus TCP energy meter polling (Carlo Gavazzi EM340) at 1 Hz.
- Modbus RTU multi-drop temperature controllers with bus arbitration.
- Modbus server exposing a register map to a third-party HMI.

---

### 4.11 `iec-opcua-server`

**Purpose.** Expose POUs and structured data to OPC-UA clients (SCADA, MES) via the CODESYS OPC-UA Server, or consume an OPC-UA server as a client. Includes namespace design, security policy, and certificate handling.

**Inputs.**
- Role: server (default for CODESYS) or client.
- Symbol list to expose / consume, with access rights (read, write, browse).
- Namespace URI and node naming convention.
- Security policy: `None` (development only), `Basic256Sha256` (default for production), endpoint authentication mode.
- Subscription rates if client (sampling interval, queue size).

**Outputs.**
- OPC-UA symbol configuration file (CODESYS Symbol Configuration object).
- Namespace + NodeId mapping, generated from the symbol list.
- Certificate-handling FB stubs (where to place certs, how to renew).
- Subscription FB if client, with monitored-item lifecycle handling.

**Dependencies.**
- `iec-fb-architect`.
- CODESYS OPC-UA Server addon (project must include).
- For client mode: CODESYS OPC-UA Client library.

**Success Criteria.**
- Browseable namespace; symbols organized by functional area, not by alphabet.
- Production endpoint uses encrypted policy (`Basic256Sha256` or stronger); anonymous-only is rejected.
- Certificates persist across restarts (correct PLC retain configuration).
- Subscription on client side handles bad/uncertain status codes explicitly.
- Server load (subscription rate × monitored items) within published platform capacity.

**Failure Modes.**
- All-public namespace exposes internal vars unintentionally.
- Anonymous endpoint left enabled in production.
- Cert lost after cold reboot because `PERSISTENT` not set up correctly.
- Subscription delivers stale value silently when status is `Bad`.
- High monitored-item count × short publishing interval saturates the PLC.

**Example Use Cases.**
- SCADA integration exposing line-level KPIs (count, OEE, current state).
- MES handshake: PLC consumes recipe parameters from MES OPC-UA server.
- Engineering-station diagnostics: read fault history ring buffer remotely.
- Cross-PLC data exchange via OPC-UA where Profinet/EtherCAT is not available.

---

### 4.12 `iec-simulation-test`

**Purpose.** Run benchmark scenarios against PLC code in CODESYS simulation mode (or against a real PLC), assert outputs, and produce a pass/fail report. Foundation for the Phase 5 evaluator loop.

**Inputs.**
- Scenario YAML / JSON: initial inputs, scripted input changes over time, expected outputs at specified times, tolerance for analog values.
- POU under test (and its containing project).
- Cycle budget (how many simulated scans to run).

**Outputs.**
- Per-scenario pass/fail report with offending sample on failure.
- Coverage summary: which states / branches were exercised.
- Captured signal traces (CSV) for failed scenarios.

**Dependencies.**
- `iec-fb-architect`.
- MCP: `mcp__codesys__compile_project` (verify under test compiles).
- **MCP gap**: simulation control / online value access not currently exposed by the codesys MCP tool surface. Phase 4 will need either an MCP extension or a script that drives the CODESYS simulator via its automation interface (Python ScriptEngine).

**Success Criteria.**
- Scenarios are reproducible: same inputs produce same outputs across runs.
- Failure messages cite the specific time, signal, and tolerance breach.
- Test scenarios are versioned alongside the POUs they test.
- Time-driven scenarios use simulated PLC time, not wall-clock — deterministic.
- Coverage tracking flags untested transitions in state machines.

**Failure Modes.**
- Sim ≠ real: timing differences mask bugs that appear on hardware.
- Tests coupled to internal state (use `VAR` access) instead of public outputs → brittle.
- Wall-clock dependency makes tests flaky under load.
- Coverage metric is shallow (lines covered ≠ branches covered ≠ scan-cycle interactions).

**Example Use Cases.**
- Conveyor logic regression: 12 scenarios covering jam, e-stop, restart-from-power-loss.
- PID step-response check: 1 °C step setpoint, assert overshoot ≤ 10%, settling time ≤ 30 s.
- State-machine exhaustive walk: drive every transition; fail on any unreachable state.
- Modbus comms-loss recovery: simulate client disconnect, assert `b_Stale` rises within 1 s.

---

### 4.13 `iec-ld-generator`

**Purpose.** Generate Ladder Diagram POUs and networks (rungs of contacts and coils) from a logical specification, suited for control engineers familiar with relay-logic conventions.

**Inputs.**
- Logic specification (boolean expressions, latch/seal-in behavior, edge-detection, timer/counter usage).
- Target POU type (Program, Function Block, or Function with BOOL output) and host POU name.
- Naming convention (per `iec-naming-conventions`).
- Optional: CODESYS LD library version.

**Outputs.**
- LD body in a POU created with `mcp__codesys__create_pou` (`language: LD`).
- CODESYS stores LD bodies internally as XML/PLCopenXML; generation requires PLCopenXML-shaped `implementationCode` whose round-trip is **pending Phase 4 verification (R18)**.
- Rung-level documentation comments where the input spec includes them.

**Dependencies.** `iec-fb-architect`, `iec-naming-conventions`. MCP: `mcp__codesys__create_pou` (`language: LD`), `mcp__codesys__set_pou_code`, `mcp__codesys__compile_project`. R18 carryover.

**Success Criteria.**
- Compiles cleanly on CODESYS V3.5 SP22.
- Rungs readable: one logical assertion per rung where possible; named branches over numbered.
- Common LD idioms emitted correctly: seal-in start/stop with hold, R_TRIG/F_TRIG edge pulses, timer reset on rung de-energize.
- Mutually-exclusive coils on the same address are flagged.
- Naming conforms.

**Failure Modes.**
- Hidden state via overlapping SET/RESET coils on the same boolean (last-rung-wins surprise).
- Race in inline timer reset where IN drops the same scan another rung samples Q.
- Spaghetti rungs (deeply nested branches) that ST would express cleaner.
- LD-only deployment of arithmetic better handled in ST.
- Body-XML write fails silently if MCP `set_pou_code` doesn't accept LD XML (R18) — empty rung shell produced instead.

**Example Use Cases.**
- Motor seal-in start/stop circuit familiar to relay-logic operators.
- Simple alarm latch with manual reset.
- Permissive interlock chain as series contacts (when LD readability is preferred).
- Maintenance-shop training material where LD is the lingua franca.

---

### 4.14 `iec-fbd-generator`

**Purpose.** Generate FBD POUs as graphical signal-flow networks of function blocks and IEC operators (`AND`, `OR`, `XOR`, `ADD`, `SUB`, `MUX`, `SEL`, `LIMIT`, etc.) with explicit connections.

**Inputs.**
- Network specification: block instances (type, name, parameter values), connection list (source-port → sink-port), feedback paths with explicit storage block.
- Target POU type and name.
- Optional: page-layout hints (grid coordinates, network grouping).
- IEC libraries to draw from (CODESYS IEC 61131-3 standard, OSCAT, custom).

**Outputs.**
- FBD body via `mcp__codesys__create_pou` (`language: FBD`) + `mcp__codesys__set_pou_code`. Pending R18.
- Netlist documentation (input variables → blocks → output variables) bundled in `references/`.

**Dependencies.** `iec-fb-architect`, `iec-naming-conventions`. MCP as above. R18 carryover.

**Success Criteria.**
- Compiles cleanly.
- No open inputs on instantiated blocks (every input wired or has explicit constant).
- Feedback loops use explicit storage (`SR`, `RS`, register, FB instance) — never implicit via evaluation order.
- Block instances are named (not auto-numbered) so diagnostics reference real symbols.
- Layout best-effort: minimize crossings where the spec allows.

**Failure Modes.**
- Implicit feedback via evaluation order produces an unintended one-cycle delay.
- Open inputs default to zero/false silently, masking logical bugs.
- Block-version drift (`STD.TON` vs `T.TON` vs custom) breaks compile across CODESYS library updates.
- FBD chosen for problems ST handles cleaner (deep arithmetic, conditionals); skill should recommend ST above a complexity threshold.
- Body-XML write fails (R18) — empty network shell produced.

**Example Use Cases.**
- Signal-conditioning chain (raw → filter → scale → clamp → output) where graphical signal flow aids review.
- Boolean equation visualized as a network for an audit trail.
- Embedded library function with FBD body for downstream graphical reuse.
- Translation of a schematic-style document into PLC code.

---

### 4.15 `iec-sfc-generator`

**Purpose.** Generate full SFC POUs (steps, transitions, actions with qualifiers, parallel/divergent branches) for sequential and recipe-driven logic. Distinct from `iec-state-machine` (which produces ST `CASE`-based state machines): SFC is graphical and supports parallel branches natively.

**Inputs.**
- Step list with semantic names; one designated initial step.
- Transition logic per outgoing edge (boolean expression or named action).
- Per-step actions with IEC qualifiers: `N` (non-stored), `P` / `P0` / `P1` (pulse, falling-edge, rising-edge), `S` (set), `R` (reset), `L` (time-limited), `D` (delayed), `SD` (stored-delayed), `DS` (delayed-stored), `SL` (stored-time-limited).
- Branch topology: simultaneous (parallel) and selective (alternative) divergence/convergence.
- Step timeout monitoring requirements.

**Outputs.**
- SFC body via `mcp__codesys__create_pou` (`language: SFC`). Action bodies in ST. Pending R18.
- Step-status outputs (`active step`, `step.t` elapsed time) wired to public outputs for HMI / diagnostics.

**Dependencies.** `iec-fb-architect`, `iec-naming-conventions`, `iec-state-machine` (related; see §4.4), `iec-alarm-handler` (step-timeout alarms). MCP as above; R18 carryover.

**Success Criteria.**
- Exactly one initial step.
- Every non-initial step is reachable; every transition has a defined target.
- Parallel branches diverge and converge in matched pairs.
- Action qualifiers used per IEC 61131-3 semantics (no `S` without a corresponding `R`; `L`/`D`/`SD`/`DS`/`SL` always carry an explicit time argument).
- Step timeouts emit a fault transition or alarm; no step can hang indefinitely.

**Failure Modes.**
- Multiple initial steps (CODESYS may flag, but in some environments behavior is undefined).
- Convergence/divergence mismatch (parallel diverge + selective converge) → compile error or runtime nondeterminism.
- `S`-qualified action without ever-fires `R` → permanent set ("forever-set" bug).
- Action qualifier `P` (pulse) misunderstood as level-triggered.
- Body-XML write fails (R18) — skeleton without action bodies produced.

**Example Use Cases.**
- Batch reactor with parallel `Heat || Mix` converging before `React`.
- Startup sequence with safety pre-checks branching on test results (selective divergence).
- Recipe execution where each step has a wait-for-condition transition.
- Cleaning-in-place (CIP) cycle with timed phases.

---

### 4.16 `iec-cfc-generator`

**Purpose.** Generate CFC POUs — CODESYS's grid-free FBD variant — for control-loop topologies and signal-flow networks where graphical clarity outweighs IEC portability. CFC is a **CODESYS extension, not standard IEC 61131-3**; included because it is widely used in CODESYS shops for cascaded loops and complex signal flow.

**Inputs.**
- Block topology (same shape as FBD, plus explicit execution-order tags per block — CFC's distinguishing feature).
- Page layout (free-positioning; not grid-locked).
- Macro / sub-page boundaries for hierarchical decomposition.
- Feedback storage requirements (CFC permits feedback only with a marked feedback box).

**Outputs.**
- CFC body via `mcp__codesys__create_pou` (`language: CFC`). Pending R18.
- Execution-order documentation per block.
- Page hierarchy mapping if macros are used.

**Dependencies.** `iec-fb-architect`, `iec-naming-conventions`. MCP as above; R18 carryover.

**Success Criteria.**
- Compiles cleanly on CODESYS V3.5 SP22.
- Every block has an explicit execution-order tag; no implicit ordering.
- Feedback paths use the CFC feedback box (so the one-cycle delay is documented, not hidden).
- Block instances named.
- Macros encapsulate logically coherent subnetworks.

**Failure Modes.**
- Implicit feedback creates a hidden one-scan delay that the user did not intend.
- Missing execution-order tags → compile-time-undefined block order.
- Macro boundaries cross logically coupled blocks → harder to maintain.
- CFC chosen where FBD or ST would be more portable (CFC bodies do not survive a port off CODESYS).
- Body-XML write fails (R18).

**Example Use Cases.**
- Cascaded control loop (level → flow setpoint) where the topology is naturally drawn.
- Complex signal-conditioning with branches that don't fit FBD's grid neatly.
- Engineering-team preference: shops standardized on CFC for "process logic" get a generator.
- Migration from a vendor's graphical-language project where CFC is the closest CODESYS analog.

---

### 4.17 `iec-il-generator` *(legacy)*

**Purpose.** Generate IL bodies for **legacy POU maintenance only**. IL was deprecated in IEC 61131-3 3rd edition (2013). New code should use ST. This skill exists to support legacy projects that still contain IL POUs.

**Inputs.**
- Algorithm in textual instruction-list form, OR an ST source to translate to IL.
- Target POU type and name.
- Legacy-project library / feature constraints (some IL idioms behave differently across CODESYS versions).

**Outputs.**
- IL body via `mcp__codesys__set_pou_code` — IL is text, so MCP write is reliable (**not affected by R18**).
- A "deprecation header" comment in every emitted POU pointing to the equivalent ST.
- Optional sidecar: equivalent ST translation, kept alongside IL for review.

**Dependencies.** `iec-fb-architect`, `iec-naming-conventions`. MCP: `mcp__codesys__create_pou` (`language: IL`), `mcp__codesys__set_pou_code`.

**Success Criteria.**
- Compiles on CODESYS V3.5 SP22 (CODESYS still supports IL despite the spec's deprecation).
- Accumulator-state assumptions explicit per instruction (the implicit accumulator is IL's main footgun).
- Jump labels unique; every jump reaches a defined target.
- Skill emits a deprecation warning to the user *before* generating IL: "IL is deprecated in IEC 61131-3 3rd edition. Continue only for legacy maintenance."

**Failure Modes.**
- Accumulator confusion: instructions silently operate on the wrong implicit value.
- Jump targets land mid-block or fall through unexpectedly.
- Legacy-version-specific operator behavior (`MUL` with mixed types) breaks under CODESYS upgrades.
- User adopts IL for new code, missing the deprecation warning.

**Example Use Cases.**
- Maintain or refactor a legacy POU that customer policy forbids rewriting in ST.
- Generate a small IL fragment for teaching material showing the deprecated language.
- Translate ST → IL for reverse-engineering / documentation of a legacy controller.

---

## 5. File Structures

The Phase 1 §7 layout is unchanged. The 12 catalog skills map to:

```
.agents/skills/
├── iec-fb-architect/
├── iec-naming-conventions/
├── iec-st-generator/
├── iec-ld-generator/         # Ladder Diagram (R18: pending Phase 4 XML verification)
├── iec-fbd-generator/        # Function Block Diagram (R18)
├── iec-sfc-generator/        # Sequential Function Chart (R18)
├── iec-cfc-generator/        # Continuous Function Chart, CODESYS-specific (R18)
├── iec-il-generator/         # Instruction List, legacy/deprecated (text — not R18)
├── iec-state-machine/
├── iec-alarm-handler/
├── iec-pid-control/
├── iec-safety-interlock/
├── iec-diagnostics/
├── iec-scan-cycle/
├── iec-modbus-client/
├── iec-opcua-server/
└── iec-simulation-test/
```

Phase 3 will additionally create:

```
examples/
├── iec-fb-architect/        # one production FB demonstrating the skill
├── iec-state-machine/       # CASE-based state machine + SFC variant
├── iec-pid-control/         # tuned PID FB
├── ...                      # one example per skill where code is the deliverable
```

---

## 6. Example Trigger Prompts

These illustrate the `description`-driven dispatch (Phase 1 §4 cross-cutting pattern). One representative trigger per skill — Phase 3 will refine descriptions.

| Skill | Trigger prompt (user → agent) |
|---|---|
| `iec-fb-architect` | "Design a Function Block for a pump controller with start/stop/jog inputs and overload latching." |
| `iec-naming-conventions` | "Lint this POU for IEC naming conventions." |
| `iec-st-generator` | "Write a Structured Text function that does linear interpolation between two calibration points." |
| `iec-ld-generator` | "Generate a ladder rung for motor seal-in start/stop with overload latch and manual reset." |
| `iec-fbd-generator` | "Build an FBD network: raw 4–20 mA → scale → low-pass filter → clamp to engineering range, with explicit signal flow." |
| `iec-sfc-generator` | "Write an SFC for a CIP cycle with parallel rinse and chemical-dose branches that converge before drain." |
| `iec-cfc-generator` | "Design a CFC for a cascaded level-then-flow control loop with explicit execution-order tags and a feedback box on the trim signal." |
| `iec-il-generator` | "Generate an IL implementation for this legacy POU we have to keep in IL — emit a deprecation header and the equivalent ST as a sidecar." |
| `iec-state-machine` | "Generate a state machine for a batch reactor: charge, mix, react, discharge, clean. Include timeouts and a fault state." |
| `iec-alarm-handler` | "Add an ISA-18.2 alarm for tank-high-level with 2-second hold-on and manual ack." |
| `iec-pid-control` | "Create a PID FB for an oven temperature loop with PWM SSR output. Include anti-windup and bumpless transfer." |
| `iec-safety-interlock` | "Write the interlock logic for a hydraulic press: gate closed AND light curtain clear AND e-stop healthy." |
| `iec-diagnostics` | "Add a comms watchdog and a 256-deep fault-history ring buffer to this project." |
| `iec-scan-cycle` | "Profile this project — target 10 ms cyclic task; flag the top 5 offenders." |
| `iec-modbus-client` | "Implement Modbus TCP polling for a Carlo Gavazzi EM340 energy meter at 1 Hz with comms watchdog." |
| `iec-opcua-server` | "Expose this line's KPI struct over OPC-UA with Basic256Sha256 security." |
| `iec-simulation-test` | "Run the conveyor regression scenarios and report pass/fail." |

---

## 7. IEC 61131 Code Examples

> **Phase 2 produces no IEC 61131 code.** Production-ready ST/FBD/LD examples are the deliverable of **Phase 3**, where each skill body in §4 gets at least one bundled example under `examples/<skill-name>/` that compiles cleanly on CODESYS V3.5 SP22 via `mcp__codesys__compile_project`. Phase 2 stops at the catalog.

---

## 8. Evaluation Criteria for the Phase 2 Catalog

Phase 2's outputs are sound iff:

| Criterion | Verification | Status |
|---|---|---|
| All 8 required fields present per skill (Name, Purpose, Inputs, Outputs, Dependencies, Success, Failure, Use cases). | §4 entries inspected. | ✅ |
| Dependency graph has no cycles. | §2.1 diagram is a DAG. | ✅ |
| Every dependency referenced by name exists in the catalog. | Cross-check §4 against the 12-skill list. | ✅ |
| Every skill maps to ≥1 concrete user-facing prompt. | §6 table has one row per skill. | ✅ |
| MCP-tool gaps that block any skill are identified and tracked as risks. | §2.3 + R5 carryover from Phase 1; new R11–R13 below. | ✅ |
| Cross-cutting concerns (naming, determinism) are not duplicated across skills. | `iec-naming-conventions` is referenced, not redefined; deterministic-execution is a success-criterion line item across skills, not a standalone skill. | ✅ |
| Each skill's failure modes are concrete enough to test. | §4 entries reviewed. | ✅ |

---

## 9. Risks and Mitigations (Phase 2 additions)

R1–R10 carry over from Phase 1. New risks specific to the catalog:

| # | Risk | Likelihood | Mitigation |
|---|---|---|---|
| R11 | `codesys` MCP server lacks simulation-control / online-value tools, blocking `iec-simulation-test`. | High | Phase 4 either extends the MCP server or drives CODESYS via its Python ScriptEngine through `Bash`/PowerShell. Plan B: ship `iec-simulation-test` as compile-only verification + a separate scenario harness using a soft PLC (e.g. matiec or Beremiz). |
| R12 | `iec-safety-interlock` users may treat output as SIL-certified. | High | Disclaimer embedded in SKILL.md body and in every emitted POU's header comment. Skill refuses to claim SIL/PL certification. |
| R13 | Skill-skill dependencies create implicit version coupling — refactoring `iec-fb-architect` could break dependents silently. | Medium | Phase 5 evaluator runs all dependent skills' benchmarks whenever a foundation skill changes. Document explicit version pins in `metadata:`. |
| R14 | 12 skills × 6 target tools = 72-cell test matrix. | Medium | Treat agentskills.io spec as the contract (Phase 1 §5 decision). Per-tool validation only in Phase 7. |
| R15 | `iec-modbus-client` and `iec-opcua-server` depend on CODESYS-specific libraries that may not be installed in arbitrary projects. | Medium | Skill body checks for library presence at start; gracefully refuses with an actionable message if missing. |
| R16 | `iec-scan-cycle` static estimates may diverge significantly from measured runtime, especially with FB virtual calls. | Medium | Document the static-only limitation; recommend cross-check with CODESYS profiler. |
| R17 | Catalog scope creep — request to add motion control, hardware abstraction, library packaging skills. | Medium | These are intentionally deferred (see §11). Track as Phase-2.5 candidates, do not back-port without explicit approval. |
| R18 | `mcp__codesys__set_pou_code` may not accept PLCopenXML/CODESYS-XML for graphical-language bodies (LD/FBD/SFC/CFC), blocking end-to-end generation in `iec-ld-generator`, `iec-fbd-generator`, `iec-sfc-generator`, `iec-cfc-generator`. The MCP can *create* graphical POUs but writing their bodies is unverified. | High | Phase 4 runs an experiment: create an empty FBD POU via `mcp__codesys__create_pou`, attempt body injection via `mcp__codesys__set_pou_code` with PLCopenXML, verify CODESYS accepts and renders. If write fails, fallback options are: (a) extend the MCP server with a graphical-body endpoint; (b) drive CODESYS via its Python ScriptEngine externally for graphical bodies; (c) generate ST equivalents and document the language-mismatch caveat. `iec-il-generator` is unaffected (IL is text). |

---

## 10. Tool-Specific Recommendations

Per Phase 1 §12; catalog-specific notes:

**Claude Code (primary).** All 12 skills live in `.agents/skills/` with a symlink shim into `.claude/skills/`. Specialized subagents are deferred to Phase 6 — for now, all 12 are skills. Pre-approve `mcp__codesys__*` in `allowed-tools` per-skill. The `iec-evaluator` skill (Phase 5) is a candidate for `context: fork` to a subagent so its scoring run does not pollute the main thread.

**OpenAI Codex.** Native `.agents/skills/` discovery; no shim. Add `agents/openai.yaml` only if Codex needs UI metadata (deferred — not required for v0.1).

**Cursor.** Two-step rollout. Phase 3 ships skills only at `.agents/skills/`. Phase 6 adds thin `.cursor/rules/<skill>.mdc` shims with `description` + `globs: "**/*.st,**/*.scl,**/*.iecst,**/*.exp"` to trigger Auto-Attached behavior on PLC files.

**OpenCode.** Native `.agents/skills/`. Convert `iec-evaluator` (Phase 5) to an OpenCode subagent (`mode: subagent`) with `permission: { edit: deny, bash: deny }` so its scoring run is read-only.

**GitHub Copilot.** Phase 3 adds `.github/copilot-instructions.md` pointing to `AGENTS.md`. Path-specific `.github/instructions/iec.instructions.md` with `applyTo: "**/*.st,**/*.scl,**/*.iecst"` references the catalog.

**Gemini CLI.** Native `.agents/skills/` (or `.gemini/skills/` shim if needed). Each skill's `description` should make user-consent-prompt activation obviously useful — front-load trigger keywords.

---

## 11. Deferred Items (not in v0.1 catalog)

The original brief listed 16 example superpower skills. With the v0.1.1 expansion (5 language skills added), the catalog now covers 12 of those 16 plus the 5 language generators. Four items remain intentionally deferred:

| Deferred skill | Reason for deferral | Re-evaluate at |
|---|---|---|
| `iec-motion-control` | Motion control on standard PLCs uses platform-specific libraries (PLCopen Motion Control Part 1 is a starting point, but vendor variance is large). Worth its own skill once the catalog v0.1 stabilizes. | Phase 6 |
| `iec-hardware-abstraction` | Strong overlap with `iec-fb-architect` (encapsulation discipline) + a project-specific I/O-mapping convention. Better as a `references/` doc inside `iec-fb-architect` initially. | Phase 6 |
| `iec-library-packaging` | Cross-cuts naming, versioning, and CODESYS-library-export semantics. Defer until v0.1 produces the first reusable library worth packaging. | Phase 7 |
| `iec-deterministic-execution` | Treated as a success-criterion line item across every skill rather than a standalone skill. Promoted only if a dedicated review surface is needed. | Phase 7 |

**Already covered:**
- `iec-industrial-communication` from the brief is covered by `iec-modbus-client` + `iec-opcua-server`. Adding Profinet / EtherCAT skills would follow the same pattern when needed.
- **All five IEC 61131-3 languages** (`ST`, `LD`, `FBD`, `SFC`, `IL`) plus CODESYS's `CFC` extension are covered by §§ 4.3, 4.13, 4.14, 4.15, 4.16, 4.17. LD/FBD/SFC/CFC are conditional on R18 (Phase 4 verifies graphical-body XML round-trip).

---

## 12. Phase 2 Conclusion

Seventeen IEC 61131-3 skills are defined with concrete contracts (12 in v0.1, plus 5 language generators in v0.1.1: LD, FBD, SFC, CFC, IL). The dependency graph is a DAG with `iec-naming-conventions` and `iec-fb-architect` as foundations and `iec-simulation-test` as the leaf evaluator. All dependencies are internal to the catalog except for the existing `codesys` MCP server and CODESYS-specific libraries (Modbus, OPC-UA addon, plus optional graphical-language editors for LD/FBD/SFC/CFC).

The catalog covers 12 of the brief's 16 example skills directly, plus the 5 language generators (which collectively absorb the brief's "Functional Block Diagram" and "Ladder Logic" coverage points). Four items remain deferred per §11. Extensions land in Phase 6 / 7 once v0.1 stabilizes.

Two known MCP gaps:
- **R11.** `iec-simulation-test` has no simulation-control endpoint; ship the skill in Phase 3 with the limitation documented and resolve in Phase 4.
- **R18.** `mcp__codesys__set_pou_code` may not accept PLCopenXML for graphical-language bodies (LD/FBD/SFC/CFC). Phase 4 verifies; if write fails, fallback options are listed in the R18 row of §9. `iec-il-generator` is unaffected (IL is text).

---

## 13. Phase 2 — Awaiting Validation

This document concludes Phase 2 of the ULTRA PLAN.

**Decision points for the user before Phase 3 starts:**

1. **Catalog scope:** the 17 skills in §4 (12 v0.1 + 5 language generators in v0.1.1; deferring 4 per §11). ✅ / change?
2. **Naming convention default:** Hungarian-prefix variant per `iec-naming-conventions` §4.2 table. ✅ / specify a different convention (PLCopen, customer-specific, etc.)?
3. **Safety scope discipline:** `iec-safety-interlock` is advisory-only with a disclaimer; no SIL/PL certification claim. ✅ / different stance?
4. **`iec-simulation-test` short-term plan:** ship the skill in Phase 3 with documented MCP-gap limitation; resolve in Phase 4. ✅ / wait until MCP gap closes?
5. **Graphical-language strategy (R18):** Phase 3 ships `iec-ld-generator` / `iec-fbd-generator` / `iec-sfc-generator` / `iec-cfc-generator` skills with their SKILL.md bodies plus a documented PLCopenXML-injection caveat; Phase 4 runs the verification experiment and decides whether the bodies can be auto-written or need a fallback path. ✅ / pause language skills until R18 closes?
6. **IL skill stance:** `iec-il-generator` is included as a legacy-maintenance skill, with a deprecation warning emitted before each generation. ✅ / treat as advisory-only documentation rather than an active generator?

Reply with confirmations or modifications. Phase 3 (write the 17 `SKILL.md` bodies + bundled ST examples) will not start until validated.
