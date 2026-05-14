# ISA-18.2 Alarm Lifecycle — Reference

Reference material for `iec-alarm-handler`. The canonical state diagram, transition table, suppression / shelving rules, and the rationale for why PLC code must mirror ISA-18.2 semantics.

---

## A. The six states

| State | Meaning | HMI annunciation |
| --- | --- | --- |
| `Normal` | Condition false. No operator action required. | None. |
| `Unack` | Condition went true; operator has not acknowledged. | Flashing, audible, top priority. |
| `Ack` | Condition still true; operator acknowledged. | Steady (no flash, no audible). |
| `RTNUnack` | Condition cleared, but operator never acked while it was active. | Flashing (often a different style than `Unack`); audible may be suppressed per site policy. |
| `Shelved` | Operator temporarily silenced the alarm (e.g. during maintenance). | Indicated separately in a "shelved alarms" list; not in the main alarm summary. |
| `OOS` (Out-Of-Service) | Engineering / maintenance has taken the alarm out of service. | Indicated separately; requires elevated privileges to modify. |

---

## B. State transition diagram

```
                          ┌──────────────────────────────────────┐
                          │                                      │
                          │   condition rises (b_Condition T)    │
              ┌───────────▼──────────┐                           │
              │       Unack          │                           │
              │  (flash + audible)   │                           │
              └─────────┬────────────┘                           │
                        │ Ack (operator)                         │
                        │                                        │
              ┌─────────▼────────────┐  condition falls   ┌──────┴────────────┐
              │        Ack           │───────────────────▶│      Normal       │
              │  (steady, no audible)│                    │  (no annunciation)│
              └─────────┬────────────┘                    └─────────▲─────────┘
                        │ condition falls                           │
                        │                                           │
              ┌─────────▼────────────┐                              │
              │      RTNUnack        │── Ack (operator) ────────────┤
              │  (flash, no audible) │                              │
              └──────────────────────┘                              │
                                                                    │
              Shelve / Unshelve (operator)  ──┐                     │
                                              ▼                     │
              ┌──────────────────────┐                              │
              │      Shelved         │── auto-unshelve on expiry ───┤
              │  (separate list)     │                              │
              └──────────────────────┘                              │
                                                                    │
              OutOfService / InService (privileged) ─┐              │
                                                     ▼              │
              ┌──────────────────────┐                              │
              │        OOS           │── InService ─────────────────┘
              │  (separate list)     │
              └──────────────────────┘
```

---

## C. Transition table (priority order)

Multiple transition guards in the same scan are resolved by priority (highest first):

| Pri | From | Guard | To |
| --- | --- | --- | --- |
| 1 | * | `OutOfService` requested | `OOS` |
| 2 | `OOS` | `InService` requested | `Normal` (re-evaluate) |
| 3 | * | `Shelve` requested AND state in `{Unack, Ack, RTNUnack}` | `Shelved` |
| 4 | `Shelved` | `Unshelve` requested OR shelve expiry | `Normal` (re-evaluate) |
| 5 | `Normal` | `b_Condition` rises (after hold-on `TON`) | `Unack` |
| 6 | `Unack` | `Ack` AND `b_Condition` still true | `Ack` |
| 7 | `Unack` | `b_Condition` falls (after hold-off `TON`) | `RTNUnack` |
| 8 | `Ack` | `b_Condition` falls (after hold-off `TON`) | `Normal` |
| 9 | `RTNUnack` | `Ack` | `Normal` |

**Why this priority order:**
- `OutOfService` overrides everything (maintenance preempts operator action).
- `Shelve` preempts new annunciation (operator is busy with something else).
- Within active alarming, condition state changes pair with operator state changes; `Ack` and `condition-falls` are deliberately not racing because their target states (`Ack` vs `RTNUnack` vs `Normal`) are distinct.

---

## D. Hold-on and hold-off

```iecst
VAR
    tonHoldOn  : TON;
    tonHoldOff : TON;
    b_Filtered : BOOL;
END_VAR

tonHoldOn (IN := b_Condition,        PT := t_HoldOn);
tonHoldOff(IN := NOT b_Condition,    PT := t_HoldOff);

IF tonHoldOn.Q THEN
    b_Filtered := TRUE;
ELSIF tonHoldOff.Q THEN
    b_Filtered := FALSE;
END_IF
```

- **`t_HoldOn`** suppresses brief glitches that should not raise an alarm (a 100 ms pressure spike on a 10-second hold-on never alarms).
- **`t_HoldOff`** prevents alarm chatter when the condition oscillates near the threshold (the alarm must stay clear for `t_HoldOff` before transitioning to `Normal`).

**Constraint:** `t_HoldOn + t_HoldOff < t_MaxResponseRequirement`. Critical alarms (process safety) usually have `t_HoldOn := 0` and operator response budget swallowed elsewhere.

---

## E. Severity contract with operator

| Severity | Meaning | Typical operator response time |
| --- | --- | --- |
| `Critical` | Imminent danger to people, environment, or major equipment. | Immediate (< 1 min) |
| `High` | Process at risk of trip or significant impact. | < 5 min |
| `Medium` | Off-normal; needs attention this shift. | < 1 hour |
| `Low` | Informational; review on rounds. | < 8 hours |

**Anti-pattern: severity inflation.** When everything is `Critical`, operators learn to ignore alarms. Rationalize severity periodically; aim for `Critical` to be < 5% of distinct alarms.

---

## F. Shelving rules

```iecst
METHOD Shelve : BOOL
VAR_INPUT
    t_Duration : TIME;
    s_Reason   : STRING;
    s_Operator : STRING;
END_VAR

(* WHY: bounded shelving prevents permanent silencing-by-forgetting *)
IF t_Duration > t_MaxShelfDuration THEN
    Shelve := FALSE;     (* refuse; require OOS for indefinite silencing *)
    RETURN;
END_IF

currentState := E_AlarmState.Shelved;
t_ShelfExpiry := DT_GET() + t_Duration;
s_ShelfReason := s_Reason;
s_ShelvedBy := s_Operator;
fbHistory.Push(...);
Shelve := TRUE;
```

- **Default max shelf duration:** 8 hours.
- **Shelf expiry:** PLC enforces, not the HMI. On expiry the alarm un-shelves and re-evaluates.
- **Audit trail:** shelve / unshelve actions are logged with operator name and reason.
- **Cascade with maintenance mode:** if the project has a `b_MaintenanceMode` global, the alarm may auto-shelve when entered and auto-unshelve when exited — document the policy per alarm.

---

## G. Out-Of-Service vs Shelved

| Aspect | Shelved | OOS |
| --- | --- | --- |
| Who | Operator | Engineer / maintenance |
| Authorization | Standard operator credentials | Privileged credentials |
| Duration | Bounded (default ≤ 8 h) | Indefinite |
| Audit visibility | "Shelved alarms" list | "Out-of-service alarms" list |
| Re-evaluation | Automatic on unshelve / expiry | Manual on InService request |

**Why two mechanisms:** they encode different intents. Shelving says "I'm busy now, don't disturb me." OOS says "this alarm is broken or its instrument is broken, and we're not going to fix it today."

---

## H. Group / cascade suppression

```iecst
(* parent: comms-watchdog alarm
   children: comms-stale-data, comms-decode-error
   policy: while parent.b_Active, children evaluate but do not annunciate *)

IF fbParent.b_Active AND group.b_CascadeEnabled THEN
    child.b_AnnunciationSuppressed := TRUE;
END_IF
```

- **Cascade narrows operator focus** to the root cause.
- **Cascade hides independent faults** — only use when the parent strictly dominates (the children cannot fire without the parent being the root cause).
- **All cascaded children still log state changes** to the audit trail; only annunciation is suppressed.

---

## I. Audit trail invariants

- Every state transition pushes a record.
- Records carry: alarm name, from-state, to-state, timestamp, source (`Operator`, `Condition`, `System`), operator credentials if applicable.
- Ring buffer signals overflow (`b_HistoryOverflow`) rather than silently dropping.
- Storage uses `PERSISTENT` so cold-boot does not erase forensic data.

Hand off to `iec-diagnostics` for the actual ring buffer implementation.

---

## J. HMI handshake (idempotency and token)

The HMI may send a duplicate `Ack` if the network drops the reply. The PLC must treat duplicates as no-ops:

```iecst
METHOD Ack : BOOL
VAR_INPUT
    n_AckToken : DWORD;     (* unique per HMI ack action *)
    s_Operator : STRING;
END_VAR

IF n_AckToken = n_LastAckToken THEN
    Ack := TRUE;            (* duplicate — idempotent no-op *)
    RETURN;
END_IF

IF currentState = E_AlarmState.Unack THEN
    currentState := E_AlarmState.Ack;
ELSIF currentState = E_AlarmState.RTNUnack THEN
    currentState := E_AlarmState.Normal;
END_IF
n_LastAckToken := n_AckToken;
fbHistory.Push(s_Operator := s_Operator, ...);
Ack := TRUE;
```

**Why tokens:** without them, a duplicate-ack-after-comms-outage can race a new alarm and ack it before the operator sees it. Token mismatch surfaces the desync.

---

## K. Common smells and fixes

| Smell | Diagnosis | Fix |
| --- | --- | --- |
| Latch lost on power cycle | `b_Latch` not `RETAIN` | Add `RETAIN` qualifier; verify project retain config |
| Alarm flood without grouping | 50 alarms fire on a single comms drop | Introduce cascade group with comms watchdog as parent |
| Operator never sees a re-fire | `RTNUnack` skipped | Implement the `Unack → RTNUnack` transition properly |
| Shelf "forever" | No max shelf duration | Enforce bounded shelf in `Shelve` method |
| Critical inflation | 60% of alarms are `Critical` | Rationalization workshop; downgrade most to High/Medium |
| HMI re-acks every reconnect | No ack token | Add token; reject duplicates |

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — interface and determinism rules.
- `iec-diagnostics/SKILL.md` — audit-trail ring buffer.
- `iec-modbus-client/SKILL.md`, `iec-opcua-server/SKILL.md` — surface alarms to HMI.
- ISA-18.2-2016 — *Management of Alarm Systems for the Process Industries*. Authoritative spec.
- EEMUA 191 — *Alarm Systems: A Guide to Design, Management, and Procurement*. Industry-recognized supplementary guidance.
