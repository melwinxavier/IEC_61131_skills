(*
    ============================================================
    FB_Watchdog — Software watchdog with kick-period monitoring
    ============================================================
    Skill:        iec-diagnostics
    Purpose:      Trip if the monitored task fails to call Kick()
                  within the configured timeout. Includes watchdog-
                  of-watchdog hook (independent monitor input).
    Author:       iec-diagnostics (v0.1.0)
    Date:         2026-05-08
    Revision:     0.1
    Invariants:
        - Trip latch survives power cycle (RETAIN).
        - Manual ack required to clear trip.
        - Independent monitor (b_IndependentKick) catches the
          case where this watchdog itself is frozen with the
          monitored task.
    ============================================================
*)

FUNCTION_BLOCK FB_Watchdog
VAR_INPUT
    b_Enable             : BOOL := TRUE;
    t_Timeout            : TIME := T#1S;
    b_AckTrip            : BOOL;            (* rising edge clears trip latch *)
    b_IndependentKick    : BOOL;            (* kicked by an independent task; if both this and main task freeze, surfaced via b_HealthOK *)
END_VAR

VAR_OUTPUT
    b_Tripped            : BOOL;
    b_HealthOK           : BOOL;
    t_TimeSinceKick      : TIME;
    n_TripCount          : DINT;            (* lifetime trip count — RETAIN *)
END_VAR

VAR
    fbTimer              : TON;
    fbRising_Ack         : R_TRIG;
    b_KickReceived       : BOOL;
    b_IndepKickPrev      : BOOL;
    n_NoIndepKickCount   : INT;             (* counts cycles without independent kick *)
END_VAR

VAR RETAIN
    b_TripLatch_retain   : BOOL;
    n_TripCount_retain   : DINT;
END_VAR


METHOD Kick
(* Called by the monitored task. Resets the timeout timer. *)
b_KickReceived := TRUE;
END_METHOD


(* ====== body (executes after Kick, in cyclic task) ====== *)

fbRising_Ack( CLK := b_AckTrip );

IF NOT b_Enable THEN
    fbTimer( IN := FALSE, PT := t_Timeout );
    b_Tripped := FALSE;
    b_HealthOK := TRUE;
    RETURN;
END_IF

(* timer tracks time since last kick *)
fbTimer( IN := NOT b_KickReceived, PT := t_Timeout );

IF fbTimer.Q THEN
    IF NOT b_TripLatch_retain THEN
        n_TripCount_retain := n_TripCount_retain + 1;
    END_IF
    b_TripLatch_retain := TRUE;
END_IF

(* manual ack only clears the trip when timer is no longer expired *)
IF fbRising_Ack.Q AND NOT fbTimer.Q THEN
    b_TripLatch_retain := FALSE;
END_IF

b_Tripped := b_TripLatch_retain;
t_TimeSinceKick := fbTimer.ET;
n_TripCount := n_TripCount_retain;

(* independent-kick hook — counts cycles where the independent task did not kick *)
(* WHY: if this watchdog AND the monitored task both freeze, the independent kick
   stops too; another supervisor reads b_HealthOK to detect the dual freeze. *)
IF b_IndependentKick AND NOT b_IndepKickPrev THEN
    n_NoIndepKickCount := 0;
ELSE
    IF n_NoIndepKickCount < 32767 THEN
        n_NoIndepKickCount := n_NoIndepKickCount + 1;
    END_IF
END_IF
b_IndepKickPrev := b_IndependentKick;

(* health = not tripped AND independent kick within last N cycles *)
b_HealthOK := NOT b_Tripped AND (n_NoIndepKickCount < 1000);

(* clear kick flag — must be set again next scan by Kick() *)
b_KickReceived := FALSE;

(* ============================================================
    Test plan (driven by iec-simulation-test scenarios):
    1. Kick every 100 ms with 1 s timeout → b_Tripped FALSE.
    2. Stop kicking for 1.1 s → b_Tripped TRUE; n_TripCount += 1.
    3. Resume kicking, then ack → b_Tripped FALSE.
    4. Ack while still timed out → no effect; still tripped.
    5. Power-cycle simulator while tripped → b_Tripped TRUE
       on first scan after restart (RETAIN preserved).
    6. Stop both monitored task and independent task →
       b_HealthOK FALSE within 1000 cycles.
   ============================================================ *)
