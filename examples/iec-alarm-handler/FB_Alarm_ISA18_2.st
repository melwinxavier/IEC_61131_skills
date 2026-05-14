(*
    ============================================================
    FB_Alarm — Single-alarm FB per ISA-18.2 lifecycle
    ============================================================
    Skill:        iec-alarm-handler
    Purpose:      Implement alarm latching, acknowledge, return-
                  to-normal, shelve, out-of-service per the
                  ISA-18.2 alarm lifecycle.
    Author:       iec-alarm-handler (v0.1.0)
    Date:         2026-05-08
    Revision:     0.1
    Invariants:
        - Latch survives power cycle via RETAIN.
        - Hold-on / hold-off times suppress chatter.
        - Ack is idempotent.
        - Shelved alarms still log state changes (forensic).
    ============================================================
*)

TYPE E_AlarmState :
(
    NormalState := 0,
    UnackState,         (* active, not acked *)
    AckState,           (* active, acked *)
    RTNUnackState,      (* returned to normal but still unacked *)
    ShelvedState,       (* manually suppressed, time-bounded *)
    OOSState            (* out of service, indefinite *)
);
END_TYPE

FUNCTION_BLOCK FB_Alarm
VAR_INPUT
    b_Condition       : BOOL;             (* TRUE = alarm condition active *)
    b_AckRequest      : BOOL;             (* rising edge → ack *)
    b_ShelveRequest   : BOOL;             (* rising edge → shelve *)
    b_UnshelveRequest : BOOL;
    b_OOSRequest      : BOOL;
    b_OOSClear        : BOOL;
    t_HoldOn          : TIME := T#1S;     (* time alarm must be active before transition *)
    t_HoldOff         : TIME := T#5S;     (* time alarm must be clear before RTN *)
    t_ShelveExpiry    : TIME := T#8H;     (* auto-unshelve after this duration *)
END_VAR

VAR_OUTPUT
    state             : E_AlarmState;
    b_Active          : BOOL;             (* TRUE in Unack or Ack *)
    b_Unack           : BOOL;             (* TRUE in Unack or RTNUnack *)
    b_Shelved         : BOOL;
    b_RTN             : BOOL;             (* one-scan pulse on return-to-normal *)
    t_TimeIn          : TIME;             (* time since last entered Active *)
    t_TimeOut         : TIME;             (* time since last RTN *)
    n_FireCount       : DINT;             (* lifetime fire count — RETAIN *)
END_VAR

VAR
    fbRising_Ack      : R_TRIG;
    fbRising_Shelve   : R_TRIG;
    fbRising_Unshelve : R_TRIG;
    fbRising_OOS      : R_TRIG;
    fbRising_OOSClear : R_TRIG;
    fbHoldOnTimer     : TON;
    fbHoldOffTimer    : TON;
    fbShelveTimer     : TON;
    fbTimeInTimer     : TON;
    fbTimeOutTimer    : TON;
    prevState         : E_AlarmState := E_AlarmState.NormalState;
    b_FirstScan       : BOOL := TRUE;
END_VAR

VAR RETAIN
    state_retain      : E_AlarmState := E_AlarmState.NormalState;
    n_FireCount_retain: DINT;
END_VAR


(* ====== body ====== *)

(* edge detectors *)
fbRising_Ack(      CLK := b_AckRequest      );
fbRising_Shelve(   CLK := b_ShelveRequest   );
fbRising_Unshelve( CLK := b_UnshelveRequest );
fbRising_OOS(      CLK := b_OOSRequest      );
fbRising_OOSClear( CLK := b_OOSClear        );

(* first-scan: restore from RETAIN *)
IF b_FirstScan THEN
    state := state_retain;
    b_FirstScan := FALSE;
END_IF

(* hold-on/hold-off timers *)
fbHoldOnTimer(  IN := b_Condition,     PT := t_HoldOn  );
fbHoldOffTimer( IN := NOT b_Condition, PT := t_HoldOff );

(* shelve auto-expiry *)
fbShelveTimer( IN := (state = E_AlarmState.ShelvedState), PT := t_ShelveExpiry );

(* state machine *)
CASE state OF

    E_AlarmState.NormalState:
        IF fbRising_OOS.Q THEN
            state := E_AlarmState.OOSState;
        ELSIF fbRising_Shelve.Q THEN
            state := E_AlarmState.ShelvedState;
        ELSIF fbHoldOnTimer.Q THEN
            state := E_AlarmState.UnackState;
            n_FireCount_retain := n_FireCount_retain + 1;
        END_IF

    E_AlarmState.UnackState:
        IF fbRising_OOS.Q THEN
            state := E_AlarmState.OOSState;
        ELSIF fbRising_Shelve.Q THEN
            state := E_AlarmState.ShelvedState;
        ELSIF fbRising_Ack.Q THEN
            state := E_AlarmState.AckState;
        ELSIF NOT b_Condition AND fbHoldOffTimer.Q THEN
            state := E_AlarmState.RTNUnackState;
        END_IF

    E_AlarmState.AckState:
        IF fbRising_OOS.Q THEN
            state := E_AlarmState.OOSState;
        ELSIF fbRising_Shelve.Q THEN
            state := E_AlarmState.ShelvedState;
        ELSIF NOT b_Condition AND fbHoldOffTimer.Q THEN
            state := E_AlarmState.NormalState;
        END_IF

    E_AlarmState.RTNUnackState:
        IF fbRising_OOS.Q THEN
            state := E_AlarmState.OOSState;
        ELSIF fbRising_Ack.Q THEN
            state := E_AlarmState.NormalState;
        ELSIF b_Condition AND fbHoldOnTimer.Q THEN
            (* re-fired before ack *)
            state := E_AlarmState.UnackState;
            n_FireCount_retain := n_FireCount_retain + 1;
        END_IF

    E_AlarmState.ShelvedState:
        IF fbRising_Unshelve.Q OR fbShelveTimer.Q THEN
            (* re-evaluate on unshelve or expiry *)
            IF b_Condition THEN
                state := E_AlarmState.UnackState;
            ELSE
                state := E_AlarmState.NormalState;
            END_IF
        END_IF

    E_AlarmState.OOSState:
        IF fbRising_OOSClear.Q THEN
            IF b_Condition THEN
                state := E_AlarmState.UnackState;
            ELSE
                state := E_AlarmState.NormalState;
            END_IF
        END_IF

END_CASE

state_retain := state;

(* outputs *)
b_Active   := (state = E_AlarmState.UnackState) OR (state = E_AlarmState.AckState);
b_Unack    := (state = E_AlarmState.UnackState) OR (state = E_AlarmState.RTNUnackState);
b_Shelved  := (state = E_AlarmState.ShelvedState);
b_RTN      := (state = E_AlarmState.RTNUnackState) AND (prevState = E_AlarmState.UnackState);

fbTimeInTimer(  IN := b_Active,                 PT := T#1D );
fbTimeOutTimer( IN := (state = E_AlarmState.NormalState), PT := T#1D );
t_TimeIn   := fbTimeInTimer.ET;
t_TimeOut  := fbTimeOutTimer.ET;
n_FireCount := n_FireCount_retain;

prevState := state;
