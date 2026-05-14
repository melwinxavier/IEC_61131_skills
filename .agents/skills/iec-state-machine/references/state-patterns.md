# State Machine Patterns — `CASE`-based, ST

Reference material for `iec-state-machine`. Copy-paste-able templates and the rationale behind each.

---

## A. Enum + transition matrix

Treat the state enum and transition matrix as the spec; the body is generated from it.

```iecst
TYPE E_BatchState :
(
    Uninitialized := 0,   (* sentinel — only valid before FB_init runs *)
    Idle,
    Charging,
    Mixing,
    Reacting,
    Discharging,
    Cleaning,
    Faulted
);
END_TYPE
```

Document the transition matrix in the POU header comment or a sidecar `.md` so reviewers can audit it:

```text
| from           | guard                          | to            | priority |
| -------------- | ------------------------------ | ------------- | -------- |
| Idle           | i_StartBatch                   | Charging      | 1        |
| Charging       | r_Level_L >= r_BatchTarget_L   | Mixing        | 1        |
| Charging       | tonStepTimeout.Q               | Faulted       | 99       |
| Mixing         | t_StateAge >= t_MixDuration    | Reacting      | 1        |
| Mixing         | tonStepTimeout.Q               | Faulted       | 99       |
| ...            | ...                            | ...           | ...      |
```

**Why priority numbers:** if multiple guards are true in the same scan, the highest-priority transition wins. Without explicit priority, the order is the order the `CASE` arms happen to evaluate — silently order-dependent.

---

## B. Canonical CASE body

```iecst
VAR
    currentState : E_BatchState := E_BatchState.Uninitialized;
    prevState    : E_BatchState := E_BatchState.Uninitialized;
    tonStepTimeout : TON;
    b_FirstScanOfStep : BOOL;
END_VAR

(* edge detector: first scan after a state transition *)
b_FirstScanOfStep := currentState <> prevState;

(* state body *)
CASE currentState OF

    E_BatchState.Idle:
        IF b_FirstScanOfStep THEN
            (* entry actions for Idle *)
            q_PumpRun   := FALSE;
            q_HeaterOn  := FALSE;
            tonStepTimeout(IN := FALSE);
        END_IF
        (* continuous actions *)
        (* transitions *)
        IF i_StartBatch THEN
            currentState := E_BatchState.Charging;
        END_IF

    E_BatchState.Charging:
        IF b_FirstScanOfStep THEN
            q_FillValve := TRUE;
            tonStepTimeout(IN := TRUE, PT := t_ChargeTimeout);
        END_IF
        tonStepTimeout(IN := TRUE, PT := t_ChargeTimeout);
        IF r_Level_L >= r_BatchTarget_L THEN
            currentState := E_BatchState.Mixing;
        ELSIF tonStepTimeout.Q THEN
            currentState := E_BatchState.Faulted;
        END_IF

    (* ... other states ... *)

    E_BatchState.Faulted:
        IF b_FirstScanOfStep THEN
            (* de-energize-to-safe on entry to fault *)
            q_FillValve  := FALSE;
            q_HeaterOn   := FALSE;
            q_PumpRun    := FALSE;
            b_InFault    := TRUE;
        END_IF
        IF i_FaultAckEdge THEN
            currentState := E_BatchState.Idle;
        END_IF

END_CASE

(* update prevState AFTER the body so entry-edge detection works *)
prevState := currentState;
```

**Why the `b_FirstScanOfStep` pattern:** entry actions belong in `IF b_FirstScanOfStep THEN`. Continuous actions go below. Without this split, every entry action runs every scan in that state — common bug.

**Why `prevState` updates at the bottom:** if `prevState := currentState` ran at the top, `b_FirstScanOfStep` would always be FALSE on the scan after a transition.

**Why the sentinel `Uninitialized`:** `currentState := E_BatchState(0)` defaults to `Idle` (the first enum value) without an explicit `FB_init`. The sentinel forces the FB to declare its starting state explicitly via `FB_init`, eliminating the "what state am I in at cold boot?" ambiguity.

---

## C. Per-state timeout (mandatory unless exempted)

```iecst
(* one TON per state, armed on entry *)
VAR
    tonChargeTimeout   : TON;
    tonMixTimeout      : TON;
    tonReactTimeout    : TON;
END_VAR

(* inside Charging arm: *)
tonChargeTimeout(IN := currentState = E_BatchState.Charging,
                 PT := t_ChargeTimeoutMax);
IF tonChargeTimeout.Q THEN
    currentState := E_BatchState.Faulted;
    s_FaultReason := 'Charging step timeout';
END_IF
```

Alternative (single shared timer): one `TON` armed on every entry, reset on every exit. Lower memory cost but harder to read in the `CASE` body.

**Exempted states:** `Idle` (waiting for operator input) and final states (`Completed`) usually don't time out. Mark each exemption with `(* SAFETY: timeout exempt — operator wait state *)`.

---

## D. Bumpless restart (warm boot)

Default `RETAIN`-stored state vs cold-boot-safe init:

```iecst
VAR RETAIN
    currentState_retained : E_BatchState := E_BatchState.Idle;
END_VAR
VAR
    currentState : E_BatchState;
END_VAR

METHOD FB_init : BOOL
VAR_INPUT
    bInitRetains : BOOL;
    bInCopyCode  : BOOL;
END_VAR

IF bInitRetains THEN
    (* cold boot — retained vars were zeroed *)
    currentState := E_BatchState.Idle;
ELSE
    (* warm restart — retain survived *)
    currentState := currentState_retained;
    (* WHY: do not auto-resume Charging on warm restart; force operator ack
       if we were in a mid-recipe state. *)
    IF currentState <> E_BatchState.Idle AND currentState <> E_BatchState.Faulted THEN
        currentState := E_BatchState.Faulted;
        s_FaultReason := 'Power cycle during active step — operator ack required';
    END_IF
END_IF

FB_init := TRUE;
```

**Why force ack on warm restart from active state:** mid-recipe power loss is rarely "just resume". The operator should confirm the process state physically (level, temperature, valve positions) before resuming. Auto-resume from `Mixing` after a power cycle can ignite a leak or scald a charge.

---

## E. State history ring buffer

Hand off to `iec-diagnostics` for the buffer itself. From the state machine side:

```iecst
IF currentState <> prevState THEN
    fbHistory.Push(
        from_state := prevState,
        to_state := currentState,
        timestamp := DT#1970-01-01-00:00:00 + TO_TIME(DT_GET()),
        reason := s_TransitionReason
    );
END_IF
```

**Why push on transition only:** pushing every scan floods the buffer and obscures the actual transitions.

---

## F. Manual override hooks

```iecst
IF i_SupervisorKey AND i_SingleStepRequest AND b_StepRequestEdge THEN
    (* SAFETY: bypassing the guard requires supervisor key. Without the key,
       single-step is ignored. *)
    currentState := nextStateInSequence(currentState);
END_IF

IF i_ForceFault THEN
    currentState := E_BatchState.Faulted;
    s_FaultReason := 'Operator forced fault';
END_IF
```

**Why supervisor key required:** in production, "single step" is a debugging tool that bypasses the entry guards. Without a key, it becomes a way to bypass safety in production.

---

## G. Transition guard composition

Multiple guards on the same transition combine with `AND`:

```iecst
IF r_Level_L >= r_BatchTarget_L
   AND r_Temperature_degC <= r_MaxChargeTemp_degC
   AND NOT b_AnyAlarmActive THEN
    currentState := E_BatchState.Mixing;
END_IF
```

Avoid `OR` in transition guards — it usually signals a missing intermediate state. If the guard reads "X or Y triggers Mix", consider whether X and Y are actually two different paths to two different states.

---

## H. Common failure-mode shapes

| Smell | Diagnosis | Fix |
| --- | --- | --- |
| Entry actions firing every scan | Missing `IF b_FirstScanOfStep` wrapper | Wrap entry actions in the edge check |
| Race: two transitions fire in same scan | Multiple guards true; no priority | Order arms by priority; document priority in matrix |
| State stuck at `0` after cold boot | No `FB_init`; default enum value not a safe state | Add `FB_init` setting `currentState := <safe>` |
| Fault state unreachable from some operating state | Missing fault edge in the matrix | Add fault edge to every operating state |
| Auto-recovery loop hides intermittent fault | Faulted → Idle on `i_ClearFault` without operator confirmation | Require `i_FaultAck` *edge* (R_TRIG), not level |
| State count > 12 | Single FSM doing too much | Decompose into nested FSMs by phase |

---

## I. SFC vs `CASE` decision

Use **`CASE`-based ST** when:
- Sequence is linear or branches selectively.
- Engineers and operators read ST natively.
- The project mixes the state machine with other ST control logic.

Use **SFC (via `iec-sfc-generator`)** when:
- Parallel branches are needed (`Heat || Mix` converging to `React`).
- Operators read SFC charts directly from the engineering station.
- The team has standardized on SFC for sequence logic.

Both must satisfy `iec-fb-architect/references/fb-design-checklist.md` §C (determinism).

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — interface and determinism rules.
- `iec-st-generator/references/st-idioms.md` — edge detection, first-scan guards, ramps.
- `iec-sfc-generator/references/sfc-action-qualifiers.md` — when SFC is the right form.
- `iec-alarm-handler/SKILL.md` — step-timeout alarms.
- `iec-diagnostics/SKILL.md` — transition-history ring buffer.
- IEC 61131-3 standard, 3rd edition (2013) — `CASE` syntax, SFC semantics.
