# Diagnostic Patterns — Reference

Reference material for `iec-diagnostics`. Templates for watchdogs, scan-time monitoring, fault-history ring buffers, runtime stats, and retain handling.

---

## A. Watchdog FB

```iecst
FUNCTION_BLOCK FB_Watchdog
VAR_INPUT
    b_Enable        : BOOL := TRUE;
    t_Timeout       : TIME;
END_VAR
VAR_OUTPUT
    b_Tripped       : BOOL;
    t_TimeSinceLastKick : TIME;
END_VAR
VAR
    fbTimer         : TON;
    b_Tripped_RETAIN : BOOL;            (* survives warm restart for forensic visibility *)
END_VAR

METHOD Kick : BOOL
fbTimer(IN := FALSE);
fbTimer(IN := TRUE, PT := t_Timeout);
Kick := TRUE;
END_METHOD

(* main body *)
fbTimer(IN := b_Enable, PT := t_Timeout);
t_TimeSinceLastKick := fbTimer.ET;
IF fbTimer.Q THEN
    b_Tripped := TRUE;
    b_Tripped_RETAIN := TRUE;
END_IF
```

**Why `Kick` resets via `IN := FALSE` then `IN := TRUE`:** a `TON` only restarts its `ET` when `IN` transitions FALSE→TRUE. A single `IN := TRUE` assignment is idempotent.

**Why `b_Tripped_RETAIN`:** if the PLC reboots after a watchdog trip, operators need to know the trip happened. Without retain, the diagnostic evidence is lost.

---

## B. Watchdog-of-watchdog

The watchdog's main hazard is being frozen with the code it monitors. Mitigations, in preference order:

1. **Independent task.** Place `FB_Watchdog` in a high-priority task separate from the monitored code. If the monitored task hangs, the high-priority task still runs and detects the missed kick.
2. **External hardware watchdog.** Many CODESYS-supported PLCs expose a hardware watchdog driven by an output pulse. The PLC code toggles the output every scan; the hardware trips a relay if pulses stop.
3. **Cross-task heartbeat.** Two tasks watchdog each other — each kicks the other's watchdog. If either freezes, the other detects it.

Document the chosen mitigation in the FB header comment. If no mitigation is feasible (single-task project), say so explicitly:

```iecst
(*
   LIMITATION: this watchdog runs in the same task as the monitored code.
   If the task freezes, the watchdog freezes too. Recommend external
   hardware watchdog or migration to multi-task architecture.
*)
```

---

## C. Scan-time monitor

```iecst
FUNCTION_BLOCK FB_ScanTimeMonitor
VAR_INPUT
    t_Threshold     : TIME := T#15ms;       (* trip threshold *)
    n_WindowSize    : INT := 100;           (* rolling-window scan count *)
END_VAR
VAR_OUTPUT
    t_LastScan      : TIME;
    t_MinScan       : TIME := T#999s;       (* initialize high so first scan wins *)
    t_MaxScan       : TIME;
    t_AvgScan       : TIME;
    b_ScanOverThreshold : BOOL;
END_VAR
VAR
    dt_PrevScanStart : LTIME;
    dt_ThisScanStart : LTIME;
    arr_Recent      : ARRAY[0..127] OF LTIME;       (* ring of recent durations in ns *)
    n_Idx           : INT;
    n_Filled        : INT;
END_VAR

dt_ThisScanStart := LTIME_NS();
t_LastScan := LTIME_TO_TIME(dt_ThisScanStart - dt_PrevScanStart);

IF t_LastScan < t_MinScan THEN t_MinScan := t_LastScan; END_IF
IF t_LastScan > t_MaxScan THEN t_MaxScan := t_LastScan; END_IF

arr_Recent[n_Idx] := dt_ThisScanStart - dt_PrevScanStart;
n_Idx := (n_Idx + 1) MOD n_WindowSize;
IF n_Filled < n_WindowSize THEN n_Filled := n_Filled + 1; END_IF

(* rolling average: sum of buffer / filled count *)
(* (omitted for brevity; sum LTIME over [0..n_Filled-1]) *)

b_ScanOverThreshold := t_LastScan > t_Threshold;

dt_PrevScanStart := dt_ThisScanStart;
```

**Why `LTIME_NS`** (nanosecond resolution): millisecond `TIME` is too coarse for sub-millisecond scan tasks. CODESYS exposes `LTIME` for high-resolution measurement.

**Why initialize `t_MinScan` high:** otherwise the first scan's value never updates `t_MinScan` (zero is unbeatable from below).

**Threshold trip is one-shot per overrun.** Re-arm logic depends on use case — usually it stays latched and feeds an alarm.

---

## D. Fault history ring buffer

```iecst
TYPE ST_FaultRecord :
STRUCT
    dt_Timestamp    : DT;
    e_Category      : E_FaultCategory;
    e_Severity      : E_FaultSeverity;
    n_MessageID     : UDINT;          (* index into a string table *)
    s_SourcePOU     : STRING(32);
    n_Sequence      : UDINT;          (* monotonic; survives wrap *)
END_STRUCT
END_TYPE

FUNCTION_BLOCK FB_FaultHistory
VAR
    arr_Buffer      : ARRAY[0..255] OF ST_FaultRecord;   (* PERSISTENT in declaration *)
    n_Head          : INT;             (* next slot to write *)
    n_Tail          : INT;             (* oldest valid; advances on overflow *)
    n_Count         : INT;
    n_NextSeq       : UDINT;
END_VAR
VAR_OUTPUT
    b_HistoryOverflow : BOOL;          (* raised when Tail advances *)
END_VAR

METHOD Push : BOOL
VAR_INPUT
    rec : ST_FaultRecord;
END_VAR

arr_Buffer[n_Head] := rec;
arr_Buffer[n_Head].dt_Timestamp := DT_GET();
arr_Buffer[n_Head].n_Sequence := n_NextSeq;
n_NextSeq := n_NextSeq + 1;

n_Head := (n_Head + 1) MOD 256;

IF n_Count < 256 THEN
    n_Count := n_Count + 1;
ELSE
    (* overwrote the oldest — raise the overflow indicator *)
    n_Tail := (n_Tail + 1) MOD 256;
    b_HistoryOverflow := TRUE;
END_IF

Push := TRUE;
END_METHOD

METHOD Read : ST_FaultRecord
VAR_INPUT
    n_OffsetFromOldest : INT;          (* 0 = oldest *)
END_VAR

IF n_OffsetFromOldest < n_Count THEN
    Read := arr_Buffer[(n_Tail + n_OffsetFromOldest) MOD 256];
END_IF
(* caller checks Read.dt_Timestamp <> DT#1970-01-01-00:00:00 to detect invalid offset *)
END_METHOD

METHOD AckOverflow : BOOL
b_HistoryOverflow := FALSE;
AckOverflow := TRUE;
END_METHOD
```

**Why monotonic sequence:** the ring wraps; without a monotonic field, consumers cannot tell whether `arr_Buffer[5]` is recent or 256 records old.

**Why `b_HistoryOverflow` (not silently drop):** during a flood, the earliest records of the cascade are the most diagnostically valuable. The indicator tells the operator "the buffer wrapped — events earlier than sequence N are lost."

**Why `PERSISTENT`:** cold reboot must not erase forensic data. The user must enable `PERSISTENT` in the project's retain configuration; the skill surfaces this requirement.

---

## E. Runtime statistics

```iecst
FUNCTION_BLOCK FB_RuntimeStats
VAR
    t_Cycle         : TIME;          (* set from host task period at FB_init *)
    r_RunHours_PERSIST     : LREAL;
    n_StartCount_PERSIST   : UDINT;
    r_EnergyKWh_PERSIST    : LREAL;
END_VAR
VAR_INPUT
    b_IsRunning     : BOOL;
    r_Power_kW      : REAL;
    b_StartEdge     : BOOL;
END_VAR

(* per-scan accumulation *)
IF b_IsRunning THEN
    r_RunHours_PERSIST := r_RunHours_PERSIST + TIME_TO_LREAL(t_Cycle) / 3.6E6;
    r_EnergyKWh_PERSIST := r_EnergyKWh_PERSIST + r_Power_kW * TIME_TO_LREAL(t_Cycle) / 3.6E6;
END_IF

IF b_StartEdge THEN
    n_StartCount_PERSIST := n_StartCount_PERSIST + 1;
END_IF
```

**Why `LREAL` (not `REAL`):** `REAL` runs out of precision around 10⁷ hours of accumulation — a 10-year operating window with 1 ms updates exceeds the mantissa. `LREAL` handles centuries.

**Why `PERSISTENT`:** maintenance schedules ("replace bearings at 8000 hours") need the counter to survive cold reboot.

---

## F. Timestamp source and NTP drift

```iecst
VAR_OUTPUT
    dt_Now              : DT;
    t_TimeSinceLastNTP  : TIME;        (* surfaces clock-drift risk *)
END_VAR

dt_Now := DT_GET();
(* CODESYS exposes runtime NTP sync time via SysTimeRtcEx_Implementation.LastSync()
   or platform-specific API — adapt per target. *)
t_TimeSinceLastNTP := <platform-specific>;
```

**Why surface NTP drift:** a forensic record stamped `2000-01-01 00:00:00` is noise, not data. Operators need to know when the clock is trustworthy. Hand off the value to `iec-alarm-handler` if `t_TimeSinceLastNTP > t_MaxAcceptableDrift` (typical 24 h).

---

## G. `RETAIN` vs `PERSISTENT` decision matrix

| Data | Storage | Reason |
| --- | --- | --- |
| Alarm latch | `RETAIN` | Survives warm restart; cold reboot is operator-driven re-init |
| Fault history | `PERSISTENT` | Cold-reboot erasure destroys forensic value |
| Run-hour counter | `PERSISTENT` | Maintenance schedule; cold reboot must not reset |
| Recipe parameters (active) | `RETAIN` | Recipe loaded by operator; cold reboot reloads default |
| Calibration constants | `PERSISTENT` | Set during commissioning; survives cold reboot until re-calibrated |
| Active state machine state | Typically `RETAIN` with explicit warm-vs-cold handling | See `iec-state-machine/references/state-patterns.md` §D |
| HMI session token | None | Session is per-connection; reboot invalidates by design |

**Project setting:** the CODESYS retain configuration must enable both `RETAIN` and `PERSISTENT` regions. Surface this to the user; document the configuration in `AGENTS.md` if non-default.

---

## H. Self-overhead measurement

Diagnostic overhead must be < 1% of typical scan time:

```iecst
VAR
    dt_DiagStart : LTIME;
    t_DiagOverhead_us : LTIME;
END_VAR

dt_DiagStart := LTIME_NS();
(* ... diagnostic work ... *)
t_DiagOverhead_us := LTIME_NS() - dt_DiagStart;
```

Report `t_DiagOverhead_us / t_TypicalScan` as a percentage. If > 1%, consider:
- Reducing ring buffer size.
- Computing rolling average less frequently (every N scans).
- Moving diagnostics to a slower task.

---

## I. Common smells

| Smell | Diagnosis | Fix |
| --- | --- | --- |
| Watchdog frozen with monitored task | Single-task architecture | Independent task or external HW watchdog |
| Ring buffer silently drops events | No `b_HistoryOverflow` | Add the indicator; never drop silently |
| Fault history wiped on cold boot | `RETAIN` instead of `PERSISTENT` | Switch to `PERSISTENT`; verify project retain config |
| `dt_FaultTimestamp` always `1970-01-01` | NTP never synced | Surface `t_TimeSinceLastNTP`; alarm if drift exceeds threshold |
| Scan-time `MIN` always equals first-scan value | Initialized at `0` | Initialize `t_MinScan` high (e.g. `T#999s`) |
| Run-hour counter resets after a year of operation | `REAL` overflow | Switch to `LREAL` |
| Diagnostic overhead > 5% | Excessive ring buffer or rolling-window work | Profile and trim per §H |

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` §B Initialization, §H Performance.
- `iec-alarm-handler/references/isa-18-2-lifecycle.md` — consumes the audit trail.
- `iec-state-machine/references/state-patterns.md` — consumes the transition history.
- `iec-scan-cycle/SKILL.md` — interprets scan-time monitor output.
- CODESYS Online Help — `SysTime`, `LTIME`, `RETAIN`, `PERSISTENT` semantics.
