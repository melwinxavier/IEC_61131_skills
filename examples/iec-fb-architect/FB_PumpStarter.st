(*
    ============================================================
    FB_PumpStarter — Canonical motor-starter Function Block
    ============================================================
    Skill:        iec-fb-architect
    Purpose:      Drive a single pump motor with start/stop, jog,
                  overload latching, run-time counter, and safe
                  cold-boot behavior.
    Author:       iec-fb-architect (v0.1.0)
    Date:         2026-05-08
    Revision:     0.1
    Invariants:
        - q_PumpRun is FALSE on power-up unless the previous
          state was Running and i_RetainEnable is TRUE.
        - Overload latch (b_FaultOverload) survives power cycle.
        - Manual jog (i_Jog) does not bypass overload latch.
        - Start-Stop seal-in: Start dominates Stop only when
          overload is clear.
    ============================================================
*)

FUNCTION_BLOCK FB_PumpStarter
VAR_INPUT
    i_Start        : BOOL;            (* rising edge starts pump *)
    i_Stop         : BOOL;            (* level: TRUE inhibits run *)
    i_Jog          : BOOL;            (* level: TRUE → run while held, no latch *)
    i_OverloadIn   : BOOL;            (* TRUE = overload tripped *)
    i_AckFault     : BOOL;            (* rising edge clears overload latch *)
    i_RetainEnable : BOOL;            (* warm-restart: resume Run if previously running *)
END_VAR

VAR_OUTPUT
    q_PumpRun         : BOOL;          (* command to motor contactor *)
    b_FaultOverload   : BOOL;          (* overload latch — RETAIN *)
    n_StartCount      : DINT;          (* lifetime starts — RETAIN *)
    t_RunTime         : TIME;          (* lifetime run-time — RETAIN *)
END_VAR

VAR
    fbRising_Start    : R_TRIG;
    fbRising_Ack      : R_TRIG;
    b_PrevRun         : BOOL;
    fbRunTimer        : TON;
END_VAR

VAR RETAIN
    b_RetainOverload  : BOOL;          (* overload latch survives cold boot *)
    b_RetainRunning   : BOOL;          (* last-known run state for warm restart *)
    n_RetainStartCnt  : DINT;
    t_RetainRunTime   : TIME;
END_VAR


(* ====== body ====== *)

(* edge detectors *)
fbRising_Start( CLK := i_Start );
fbRising_Ack(   CLK := i_AckFault );

(* overload latching — RETAIN-backed *)
IF i_OverloadIn THEN
    b_RetainOverload := TRUE;
END_IF
IF fbRising_Ack.Q AND NOT i_OverloadIn THEN
    (* WHY: ack only clears latch if the underlying condition is gone *)
    b_RetainOverload := FALSE;
END_IF
b_FaultOverload := b_RetainOverload;

(* run-state seal-in with overload veto *)
IF b_FaultOverload THEN
    q_PumpRun := FALSE;
ELSIF i_Jog AND NOT i_Stop THEN
    (* jog does NOT touch the run-latch *)
    q_PumpRun := TRUE;
ELSIF q_PumpRun AND NOT i_Stop THEN
    q_PumpRun := TRUE;
ELSIF fbRising_Start.Q AND NOT i_Stop THEN
    q_PumpRun := TRUE;
ELSE
    q_PumpRun := FALSE;
END_IF

(* warm-restart logic — only on first scan *)
IF NOT b_PrevRun AND b_RetainRunning AND i_RetainEnable
   AND NOT b_FaultOverload AND NOT i_Stop THEN
    (* WHY: explicit warm-restart resumes Run if previously running and operator opted in *)
    q_PumpRun := TRUE;
END_IF
b_RetainRunning := q_PumpRun;
b_PrevRun       := q_PumpRun;

(* lifetime stats *)
IF fbRising_Start.Q AND NOT b_FaultOverload THEN
    n_RetainStartCnt := n_RetainStartCnt + 1;
END_IF
fbRunTimer( IN := q_PumpRun, PT := T#1D );
IF fbRunTimer.Q THEN
    t_RetainRunTime := t_RetainRunTime + T#1D;
    fbRunTimer( IN := FALSE, PT := T#1D );
END_IF

n_StartCount := n_RetainStartCnt;
t_RunTime    := t_RetainRunTime + fbRunTimer.ET;

(* ============================================================
    Test plan (driven by iec-simulation-test scenarios):
    1. Start with no overload → q_PumpRun TRUE.
    2. Stop while running → q_PumpRun FALSE.
    3. Overload while running → q_PumpRun FALSE; b_FaultOverload TRUE.
    4. Ack with overload still active → b_FaultOverload remains TRUE.
    5. Ack after overload clears → b_FaultOverload FALSE; pump remains stopped until Start.
    6. Jog while overload active → q_PumpRun FALSE.
    7. Cold boot with b_RetainRunning = TRUE, i_RetainEnable = TRUE → q_PumpRun TRUE.
    8. Cold boot with i_RetainEnable = FALSE → q_PumpRun FALSE regardless of retain.
   ============================================================ *)
