(*
    ============================================================
    FB_PIDController — Production-grade PID with anti-windup,
                       bumpless transfer, derivative on PV.
    ============================================================
    Skill:        iec-pid-control
    Purpose:      Continuous PID feedback controller suitable for
                  temperature, level, flow, pressure loops.
    Author:       iec-pid-control (v0.1.0)
    Date:         2026-05-08
    Revision:     0.1
    Invariants:
        - Derivative term computed on PV (NOT error) to avoid kick.
        - Anti-windup via back-calculation when output saturates.
        - Bumpless transfer in both directions (Manual ↔ Auto).
        - Hard output clamp at OutMin/OutMax.
        - Sample time t_Cycle must match host cyclic-task period.
    ============================================================
*)

TYPE ST_PIDParams :
STRUCT
    r_Kp              : REAL := 1.0;     (* proportional gain *)
    r_Ti_s            : REAL := 10.0;    (* integral time, seconds; 0 disables I *)
    r_Td_s            : REAL := 0.0;     (* derivative time, seconds; 0 disables D *)
    r_OutMin          : REAL := 0.0;
    r_OutMax          : REAL := 100.0;
    r_Tt_s            : REAL := 10.0;    (* anti-windup tracking time *)
    b_Action_Reverse  : BOOL := FALSE;   (* TRUE: error = PV - SP (cooling); FALSE: error = SP - PV (heating) *)
    r_DeadbandPV      : REAL := 0.0;     (* zero error when |PV - SP| < deadband *)
END_STRUCT
END_TYPE

FUNCTION_BLOCK FB_PIDController
VAR_INPUT
    r_SP             : REAL;
    r_PV             : REAL;
    b_Manual         : BOOL;
    r_ManualOut      : REAL;
    b_TrackEnable    : BOOL;
    r_TrackValue     : REAL;
    r_FF             : REAL := 0.0;
    t_Cycle          : TIME := T#100MS;
    Params           : ST_PIDParams;
END_VAR

VAR_OUTPUT
    r_Out            : REAL;
    b_OutSaturated   : BOOL;
    r_Error          : REAL;
    r_Integral       : REAL;
    b_InAuto         : BOOL;
END_VAR

VAR
    r_PV_Prev        : REAL;
    r_TermP          : REAL;
    r_TermI          : REAL;
    r_TermD          : REAL;
    r_OutUnclamped   : REAL;
    r_BackCalc       : REAL;
    r_Ts             : REAL;             (* sample time as REAL seconds *)
    b_FirstScan      : BOOL := TRUE;
END_VAR


(* ====== body ====== *)

(* sample time conversion *)
r_Ts := TIME_TO_REAL(t_Cycle) / 1000.0;
IF r_Ts < 1.0E-6 THEN
    r_Ts := 0.001;   (* WHY: defend against zero/negative cycle config *)
END_IF

(* error with deadband and reverse action *)
IF Params.b_Action_Reverse THEN
    r_Error := r_PV - r_SP;
ELSE
    r_Error := r_SP - r_PV;
END_IF
IF ABS(r_Error) < Params.r_DeadbandPV THEN
    r_Error := 0.0;
END_IF

(* first-scan init *)
IF b_FirstScan THEN
    r_PV_Prev   := r_PV;
    r_Integral  := 0.0;
    b_FirstScan := FALSE;
END_IF

(* P term *)
r_TermP := Params.r_Kp * r_Error;

(* I term — back-calculation anti-windup *)
IF Params.r_Ti_s > 1.0E-6 THEN
    r_Integral := r_Integral + (Params.r_Kp / Params.r_Ti_s) * r_Error * r_Ts;
    (* back-calc applied below after saturation *)
ELSE
    r_Integral := 0.0;
END_IF
r_TermI := r_Integral;

(* D term on PV (NOT error) *)
IF Params.r_Td_s > 1.0E-6 THEN
    r_TermD := -Params.r_Kp * Params.r_Td_s * (r_PV - r_PV_Prev) / r_Ts;
    (* WHY: derivative on PV avoids derivative-kick on SP step *)
ELSE
    r_TermD := 0.0;
END_IF
r_PV_Prev := r_PV;

(* compute unclamped output *)
r_OutUnclamped := r_TermP + r_TermI + r_TermD + r_FF;

(* mode: manual or auto, with bumpless transfer *)
IF b_Manual THEN
    (* manual mode: output follows operator request, clamped *)
    r_Out := r_ManualOut;
    (* track integral so Auto resumes bumplessly *)
    r_Integral := r_Out - r_TermP - r_TermD - r_FF;
    b_InAuto := FALSE;
ELSIF b_TrackEnable THEN
    (* track external value (e.g. tag from cascaded loop) *)
    r_Out := r_TrackValue;
    r_Integral := r_Out - r_TermP - r_TermD - r_FF;
    b_InAuto := FALSE;
ELSE
    r_Out := r_OutUnclamped;
    b_InAuto := TRUE;
END_IF

(* hard clamp + back-calculation anti-windup *)
IF r_Out > Params.r_OutMax THEN
    r_BackCalc := r_Out - Params.r_OutMax;
    r_Out := Params.r_OutMax;
    b_OutSaturated := TRUE;
    IF b_InAuto AND Params.r_Tt_s > 1.0E-6 THEN
        r_Integral := r_Integral - r_BackCalc * (r_Ts / Params.r_Tt_s);
    END_IF
ELSIF r_Out < Params.r_OutMin THEN
    r_BackCalc := r_Out - Params.r_OutMin;
    r_Out := Params.r_OutMin;
    b_OutSaturated := TRUE;
    IF b_InAuto AND Params.r_Tt_s > 1.0E-6 THEN
        r_Integral := r_Integral - r_BackCalc * (r_Ts / Params.r_Tt_s);
    END_IF
ELSE
    b_OutSaturated := FALSE;
END_IF


(* ============================================================
    Test plan (driven by iec-simulation-test scenarios):
    1. Step setpoint, kp = 2.0, ti = 5s, td = 0:
       expect monotonic approach with overshoot < 10%.
    2. Hold output at OutMax for 5x ti, then PV drops:
       expect rapid release without windup.
    3. Switch Manual → Auto with mismatch:
       expect r_Out continuous, no step.
    4. Reverse action with PV > SP:
       expect r_Out decreasing for direct, increasing for reverse.
    5. Feedforward step:
       expect r_Out increases by ff magnitude, integral unchanged.
    6. Cycle Manual ↔ Auto 5x:
       expect no integral residue.
   ============================================================ *)
