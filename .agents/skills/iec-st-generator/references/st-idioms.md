# ST Idioms — Common Patterns

Reference material for `iec-st-generator`. Copy-paste-able fragments and the rationale behind each.

---

## Edge detection

```iecst
VAR
    fbRising_Start  : R_TRIG;
    fbFalling_Stop  : F_TRIG;
END_VAR

fbRising_Start( CLK := i_StartButton );
fbFalling_Stop( CLK := i_StopButton );

IF fbRising_Start.Q THEN
    (* one-scan pulse on rising edge of i_StartButton *)
END_IF

IF fbFalling_Stop.Q THEN
    (* one-scan pulse on falling edge of i_StopButton *)
END_IF
```

**Why:** ad-hoc edge detection (`IF i_StartButton AND NOT b_PrevStartButton THEN ...; b_PrevStartButton := i_StartButton;`) has a first-scan bug: `b_PrevStartButton` defaults to FALSE, so a button held during cold-boot fires a spurious pulse.

---

## Saturation / clamp

```iecst
FUNCTION FUN_Clamp_REAL : REAL
VAR_INPUT
    r_Value : REAL;
    r_Min   : REAL;
    r_Max   : REAL;
END_VAR

IF r_Value < r_Min THEN
    FUN_Clamp_REAL := r_Min;
ELSIF r_Value > r_Max THEN
    FUN_Clamp_REAL := r_Max;
ELSE
    FUN_Clamp_REAL := r_Value;
END_IF
```

**Why:** explicit clamping with named bounds — never `LIMIT` for the unaware reader, and never raw `MIN`/`MAX` chains that hide intent.

---

## Linear interpolation between two calibration points

```iecst
FUNCTION FUN_LinearInterp : REAL
VAR_INPUT
    r_X     : REAL;
    r_X1    : REAL;
    r_Y1    : REAL;
    r_X2    : REAL;
    r_Y2    : REAL;
END_VAR
VAR
    r_Span  : REAL;
END_VAR

r_Span := r_X2 - r_X1;
IF ABS(r_Span) < 1.0E-9 THEN
    (* WHY: degenerate calibration; return the midpoint to avoid divide-by-zero *)
    FUN_LinearInterp := 0.5 * (r_Y1 + r_Y2);
    RETURN;
END_IF
FUN_LinearInterp := r_Y1 + (r_X - r_X1) * (r_Y2 - r_Y1) / r_Span;
```

**Why:** divide-by-zero guard with epsilon (never `r_X1 = r_X2`). Early `RETURN` keeps the happy path on the bottom line.

---

## Ramp generator with configurable slew rate

```iecst
FUNCTION_BLOCK FB_RampGen
VAR_INPUT
    r_Setpoint   : REAL;
    r_RampRate   : REAL;   (* units per second *)
    t_Cycle      : TIME;   (* host cyclic-task period *)
END_VAR
VAR_OUTPUT
    r_Output     : REAL;
END_VAR
VAR
    r_Step       : REAL;
END_VAR

(* per-cycle step magnitude *)
r_Step := r_RampRate * TIME_TO_REAL(t_Cycle) / 1000.0;

IF r_Output < r_Setpoint - r_Step THEN
    r_Output := r_Output + r_Step;
ELSIF r_Output > r_Setpoint + r_Step THEN
    r_Output := r_Output - r_Step;
ELSE
    r_Output := r_Setpoint;
END_IF
```

**Why:** explicit step calculation avoids non-monotonic jumps near the setpoint. The `IF/ELSIF/ELSE` triple ensures one update per scan and exact arrival at the setpoint without overshoot.

---

## First-scan guard

```iecst
VAR
    b_FirstScan : BOOL := TRUE;
END_VAR

IF b_FirstScan THEN
    (* one-time initialization *)
    r_Output := r_Default;
    b_FirstScan := FALSE;
END_IF
```

**Better:** put initialization in `FB_init`. The `b_FirstScan` pattern is acceptable when `FB_init` is unavailable (Programs do not have one) or when first-scan logic depends on inputs not available at `FB_init`.

---

## Bounded `WHILE` with decreasing variant

```iecst
VAR
    n_Iter : INT := 0;
    n_MaxIter : INT := 100;
END_VAR

n_Iter := 0;
WHILE NOT bDone AND n_Iter < n_MaxIter DO
    (* loop body *)
    n_Iter := n_Iter + 1;
END_WHILE

IF n_Iter >= n_MaxIter THEN
    b_FaultLoopOverflow := TRUE;
END_IF
```

**Why:** the iteration counter is the bound. Without it, a `WHILE NOT bDone` can hang the scan if `bDone` never becomes true.

---

## Lookup table with linear search (small N)

```iecst
TYPE ST_Calibration :
STRUCT
    r_Raw      : REAL;
    r_Eng      : REAL;
END_STRUCT
END_TYPE

FUNCTION FUN_LookupCalibration : REAL
VAR_INPUT
    r_Raw    : REAL;
    arr_Cal  : ARRAY[1..16] OF ST_Calibration;
    n_Count  : INT;
END_VAR
VAR
    n_i : INT;
END_VAR

(* find first interval *)
FOR n_i := 1 TO n_Count - 1 DO
    IF r_Raw <= arr_Cal[n_i + 1].r_Raw THEN
        FUN_LookupCalibration := FUN_LinearInterp(
            r_X := r_Raw,
            r_X1 := arr_Cal[n_i].r_Raw,
            r_Y1 := arr_Cal[n_i].r_Eng,
            r_X2 := arr_Cal[n_i + 1].r_Raw,
            r_Y2 := arr_Cal[n_i + 1].r_Eng
        );
        RETURN;
    END_IF
END_FOR

(* extrapolation guard *)
IF r_Raw < arr_Cal[1].r_Raw THEN
    FUN_LookupCalibration := arr_Cal[1].r_Eng;
ELSE
    FUN_LookupCalibration := arr_Cal[n_Count].r_Eng;
END_IF
```

**Why:** `FOR` upper bound is `n_Count - 1`, capped at 15. No unbounded `WHILE`. Extrapolation outside the calibration range is explicit, not silently extended.

---

## Floating-point comparison with epsilon

```iecst
FUNCTION FUN_RealEquals : BOOL
VAR_INPUT
    r_A    : REAL;
    r_B    : REAL;
    r_Eps  : REAL := 1.0E-6;
END_VAR

FUN_RealEquals := ABS(r_A - r_B) < r_Eps;
```

**Why:** `r_A = r_B` may be FALSE for numerically equal values due to floating-point representation. Always use epsilon.

---

## Bumpless mode transfer

```iecst
(* on transition Manual -> Auto, copy current output to PID's tracking input
   so the PID's first-cycle output equals the manual output, then release. *)
IF fbRising_AutoMode.Q THEN
    fbPID.r_TrackValue := r_ManualOutput;
    fbPID.b_TrackEnable := TRUE;
END_IF
IF b_AutoMode AND NOT b_AutoMode_Prev THEN
    fbPID.b_TrackEnable := FALSE;  (* release on next scan after track aligns *)
END_IF
```

**Why:** without bumpless transfer, switching to Auto produces an actuator step equal to the difference between manual and PID outputs — process upset and mechanical wear.

---

## Explicit fault output instead of silent failure

```iecst
IF i_AnalogIn < r_RangeMin OR i_AnalogIn > r_RangeMax THEN
    b_FaultRange := TRUE;
    r_Output := r_LastGood;   (* hold last valid value *)
ELSE
    b_FaultRange := FALSE;
    r_Output := i_AnalogIn;
    r_LastGood := i_AnalogIn;
END_IF
```

**Why:** silently substituting zero on bad input is worse than a fault flag — downstream PID windups, alarms misfire, operator never knows.

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — interface and determinism rules.
- IEC 61131-3 standard, 3rd edition (2013) — language reference.
- CODESYS Online Help — `Util` library, `Standard` library function blocks.
