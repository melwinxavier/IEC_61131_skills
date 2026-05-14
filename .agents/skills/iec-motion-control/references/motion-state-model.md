# PLCopen Motion Control — Axis State Model

Reference material for `iec-motion-control`. The state model is the
single most important concept in PLCopen MC Part 1 — every motion FB's
behaviour depends on which state the axis is in.

---

## A. The eight states (Part 1)

| State | Meaning |
| --- | --- |
| `Disabled` | `MC_Power` is FALSE or has not yet asserted. No motion possible. |
| `Errorstop` | An error has occurred; the axis is held stopped. Only `MC_Reset` can leave this state. |
| `Stopping` | `MC_Stop` is executing. No new motion commands accepted. |
| `Homing` | `MC_Home` is executing. |
| `Standstill` | Axis powered and stationary. New moves accepted. |
| `DiscreteMotion` | Executing a finite move (`MC_MoveAbsolute`, `MC_MoveRelative`, `MC_MoveAdditive`). |
| `ContinuousMotion` | Executing a velocity-controlled move (`MC_MoveVelocity`, `MC_HaltContinuous`). |
| `SynchronizedMotion` | Following a master (`MC_GearIn`, `MC_CamIn`, `MC_PhaseShift`). |

Exactly one state at any time. The axis cannot be in two states
simultaneously; transitions are atomic at the cycle boundary.

---

## B. Transition diagram (textual)

```
                          MC_Power(Enable:=FALSE) / Error
   ┌──────────────────────────────────────────────────────────────────────┐
   │                                                                      │
   │                                                                      ▼
   │                                                              ┌───────────────┐
   │         ┌────────────────────────────────────────────────────┤   Disabled    │
   │         │                                       MC_Power(TRUE)└───────────────┘
   │         │                                                ▲
   │         │                                                │ Error / MC_Reset (back to Stand-)
   │         ▼                                                │
   │  ┌───────────────┐ ─── MC_Home ───►  ┌───────────┐       │
   │  │  Standstill   │ ◄── Done/Stop ───  │  Homing   │       │
   │  └──┬──┬─────┬──┘                    └───────────┘       │
   │     │  │     │                                            │
   │     │  │     │ MC_GearIn / MC_CamIn                       │
   │     │  │     ▼                                            │
   │     │  │  ┌───────────────────────┐                       │
   │     │  │  │  SynchronizedMotion   │                       │
   │     │  │  └─────────┬─────────────┘                       │
   │     │  │            │ MC_GearOut / MC_CamOut              │
   │     │  │            ▼ (back to Standstill or other state) │
   │     │  │                                                  │
   │     │  │ MC_MoveAbsolute / MC_MoveRelative                │
   │     │  │ MC_MoveAdditive                                  │
   │     │  ▼                                                  │
   │     │ ┌─────────────────┐                                 │
   │     │ │ DiscreteMotion  │                                 │
   │     │ └────────┬────────┘                                 │
   │     │          │ Done                                     │
   │     │          ▼                                          │
   │     │  Standstill (after Done)                            │
   │     │                                                     │
   │     │ MC_MoveVelocity                                     │
   │     ▼                                                     │
   │ ┌─────────────────────┐                                   │
   │ │ ContinuousMotion    │                                   │
   │ └─────────┬───────────┘                                   │
   │           │ MC_Halt / MC_Stop                             │
   │           ▼                                               │
   │       Stopping                                            │
   │           │                                               │
   │           ▼                                               │
   │       Standstill                                          │
   │                                                           │
   │  any state ──── error ────► Errorstop ─── MC_Reset ───────┘
   │                                                           ▲
   └───────────────────────────────────────────────────────────┘
```

`Errorstop` is reachable from every operating state. `MC_Reset` is
the only exit; it returns to `Standstill` if the underlying error has
cleared, else loops back to `Errorstop`.

---

## C. Which motion FBs are valid in which state

A motion FB called in an invalid state sets `Error := TRUE` with
`ErrorID = MC_FB_ERR_STATE`. The wrapper must gate calls per the table.

| FB | Valid source states |
| --- | --- |
| `MC_Power` | Any (it's the gating mechanism) |
| `MC_Reset` | `Errorstop` only |
| `MC_Home` | `Standstill` |
| `MC_MoveAbsolute` | `Standstill`, `DiscreteMotion`, `ContinuousMotion`, `SynchronizedMotion` |
| `MC_MoveRelative` | same as `MC_MoveAbsolute` |
| `MC_MoveAdditive` | `DiscreteMotion` (overlays an in-progress move) |
| `MC_MoveVelocity` | `Standstill`, `DiscreteMotion`, `ContinuousMotion`, `SynchronizedMotion` |
| `MC_Halt` | `DiscreteMotion`, `ContinuousMotion`, `SynchronizedMotion` |
| `MC_Stop` | Any operating state; transitions to `Stopping` |
| `MC_GearIn` | `Standstill`, `DiscreteMotion`, `ContinuousMotion`, `SynchronizedMotion` |
| `MC_GearOut` | `SynchronizedMotion` |
| `MC_CamIn` | same as `MC_GearIn` |
| `MC_CamOut` | `SynchronizedMotion` |

The wrapper FB validates state at call site; out-of-state calls are
logged but not issued.

---

## D. Buffer modes

Every move FB takes a `BufferMode` input:

| Mode | Behaviour |
| --- | --- |
| `MC_Aborting` | New move replaces in-progress move immediately. Previous move reports `CommandAborted := TRUE`. **Default if not specified.** |
| `MC_Buffered` | New move queued; starts when previous reports `Done`. |
| `MC_BlendingLow` | Blend at the lower of the two velocities. |
| `MC_BlendingPrevious` | Blend at the previous move's velocity. |
| `MC_BlendingNext` | Blend at the next move's velocity. |
| `MC_BlendingHigh` | Blend at the higher of the two velocities. |

**Rule:** the wrapper sets `BufferMode` **explicitly on every call**.
Defaulting silently to `Aborting` is technically correct per the spec
but hides a design decision.

---

## E. Common error codes

PLCopen defines a portable subset; vendors extend. The wrapper maps
the vendor codes back to PLCopen-canonical codes for HMI display.

| Code (sym) | Meaning | Recovery |
| --- | --- | --- |
| `MC_FB_ERR_STATE` | FB called in an invalid axis state | Wait for valid state; correct the wrapper's call gate |
| `MC_FB_ERR_INPUT` | Invalid input parameter (e.g. velocity ≤ 0) | Validate before issuing |
| `MC_FB_ERR_POSITION` | Target outside software limits | Clamp / refuse the move |
| `MC_FB_ERR_AXIS` | Axis-level error (drive fault, encoder loss) | Operator investigation; `MC_Reset` after cleared |
| `MC_FB_ERR_HOMING` | Home sequence failed | Operator: check home switch, encoder index, soft limits |

Vendor-specific codes go in a per-project `references/vendor-X-error-codes.md`.

---

## F. Axis-state mapping to project-domain states

The PLCopen state model is the **mechanism**. Most projects layer a
**domain state machine** above it: `Idle`, `Loading`, `Cycling`,
`Unloading`, `Faulted`. The mapping is many-to-one:

| Domain state | PLCopen states underneath |
| --- | --- |
| `Idle` | `Disabled`, `Standstill` (after homing) |
| `Homing` | `Homing` |
| `Cycling` | `DiscreteMotion`, `ContinuousMotion`, `SynchronizedMotion` |
| `Stopping` | `Stopping` |
| `Faulted` | `Errorstop` |

The wrapper exposes both views:
- `e_PlcOpenState` (mechanism) for diagnostics.
- `e_DomainState` (project-domain) for HMI and recipe sequencing.

The mapping is implemented in the wrapper's state-machine layer
(`iec-state-machine` consumes the PLCopen state as one of its inputs).

---

## G. Vendor variation matrix

| Concern | PLCopen Part 1 | CODESYS SoftMotion | Beckhoff TF5000 | B&R ACOPOS |
| --- | --- | --- | --- | --- |
| Jerk parameter on moves | optional | yes | yes | yes (extended) |
| Cam profile loading mid-motion | not standardized | via SMC_CamRegister | via MC_CamTableSelect | via vendor-extended FB |
| Velocity-feedforward | not in Part 1 | yes | yes | yes |
| Distributed clock / sync | not in Part 1 (Part 4) | EtherCAT DC | EtherCAT DC | POWERLINK / EtherCAT DC |
| Touch-probe (position capture) | Part 1 extended | via SMC_TouchProbe | via MC_TouchProbe | vendor FB |
| Coordinated motion (multi-axis path) | Part 4 | available | TF5400 | mapp Motion |

When the user pins a vendor in `AGENTS.md` § Setup or in the project
metadata, the skill applies the vendor's variant of each. When the
user wants vendor-portable code, the skill restricts itself to Part 1.

---

## H. Homing as a sub-state-machine

Homing is the most failure-prone single operation in a motion project.
Decompose into its own FB with explicit sub-states:

```
HomeIdle → HomeMovingToSwitch → HomeAtSwitch → HomeMovingToIndex
        → HomeAtIndex → HomeOffsetMove → HomeDone

failures (each reachable from above):
        → HomeFault_SwitchMissing
        → HomeFault_SwitchStuckActive
        → HomeFault_IndexNotDetected
        → HomeFault_LimitReached
        → HomeFault_Timeout
```

The wrapper invokes `MC_Home` and watches its outputs but also runs
its own homing timeout (the PLCopen homing FB does not always expose
fine-grained progress).

---

## I. Position-sync window for `MC_GearIn` / `MC_CamIn`

Synchronization FBs report `Active := TRUE` continuously while engaged
but do not, by spec, raise an error on loss of sync (the follower
drifts behind the master). Implement an explicit sync window:

```iecst
r_PositionError := r_FollowerPosition - (r_MasterPosition * r_GearRatio);
IF ABS(r_PositionError) > r_SyncErrorTolerance THEN
    b_SyncLost := TRUE;
    fbAlarmSyncLost(b_Condition := TRUE);
END_IF
```

`r_SyncErrorTolerance` is per-project; document the value in the
wrapper.

---

## J. Common pitfalls

| Pitfall | Symptom | Fix |
| --- | --- | --- |
| Calling motion FB before `MC_Power.Status` | `Error` with `MC_FB_ERR_STATE` | Gate all motion behind `Status` |
| Reusing FB instance for two logical moves | Inputs race, `Done` unreliable | One named instance per logical move |
| Implicit `BufferMode` defaulting to `Aborting` | Surprise abort when developer expected buffering | Set `BufferMode` explicitly |
| Software limits checked after issuing the move | Move starts, then errors halfway | Pre-check; refuse the call |
| Homing without explicit fault handling | Axis hangs at unreachable home position | Sub-state machine per §H |
| `MC_GearIn` without sync window | Follower drifts silently | Implement window per §I |
| Vendor-extension code in portable wrapper | Code fails when project moves to a different vendor | Move extensions to `references/vendor-X.md`; gate behind constant |

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — applies fully.
- `iec-state-machine/references/state-patterns.md` — domain-state layering.
- `iec-pid-control/references/pid-tuning.md` §B Bumpless transfer — same principle for mode switching.
- `iec-alarm-handler/references/isa-18-2-lifecycle.md` — surfaces motion errors as alarms.
- PLCopen — *Motion Control — Function blocks for motion control, Part 1: Basic specification* (the authoritative document).
- Vendor manuals (CODESYS SoftMotion / Beckhoff TF5000 / B&R ACOPOS / Schneider PacDrive) for extension semantics.
