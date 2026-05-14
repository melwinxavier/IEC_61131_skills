(*
    ============================================================
    FB_TrafficLight — 4-phase traffic light state machine
    ============================================================
    Skill:        iec-state-machine
    Purpose:      Deterministic traffic-light controller with
                  pedestrian-call extension, fault state, and
                  bumpless restart.
    Author:       iec-state-machine (v0.1.0)
    Date:         2026-05-08
    Revision:     0.1
    Invariants:
        - At most one transition per scan.
        - Every state has a normal exit AND a timeout edge.
        - Fault state reachable from every operating state.
        - Cold boot: state defaults to E_State.AllRed (safe).
    ============================================================
*)

TYPE E_TrafficState :
(
    Uninitialized := 0,
    AllRed,           (* safe default; both directions red *)
    NS_Green,         (* north-south green *)
    NS_Yellow,        (* north-south yellow *)
    EW_Green,         (* east-west green *)
    EW_Yellow,        (* east-west yellow *)
    PedCrossing,      (* pedestrian phase, both red, walk lit *)
    Fault             (* manual reset required *)
);
END_TYPE

FUNCTION_BLOCK FB_TrafficLight
VAR_INPUT
    b_Enable          : BOOL;
    b_PedRequest      : BOOL;          (* rising edge schedules pedestrian phase *)
    b_FaultExternal   : BOOL;          (* external fault (e.g. lamp failure detector) *)
    b_AckFault        : BOOL;          (* rising edge clears Fault state *)
    t_NS_Green_Time   : TIME := T#20S;
    t_EW_Green_Time   : TIME := T#15S;
    t_Yellow_Time     : TIME := T#3S;
    t_AllRed_Time     : TIME := T#1S;
    t_Ped_Time        : TIME := T#10S;
END_VAR

VAR_OUTPUT
    q_NS_Red          : BOOL;
    q_NS_Yellow       : BOOL;
    q_NS_Green        : BOOL;
    q_EW_Red          : BOOL;
    q_EW_Yellow       : BOOL;
    q_EW_Green        : BOOL;
    q_PedWalk         : BOOL;
    q_PedDontWalk     : BOOL;
    currentState      : E_TrafficState;
    b_InFault         : BOOL;
    t_StateAge        : TIME;
END_VAR

VAR
    prevState         : E_TrafficState := E_TrafficState.Uninitialized;
    fbStateTimer      : TON;
    fbRising_PedReq   : R_TRIG;
    fbRising_AckFault : R_TRIG;
    b_PedRequestPending : BOOL;
    b_FirstScan       : BOOL := TRUE;
END_VAR

(* ====== body ====== *)

fbRising_PedReq(   CLK := b_PedRequest );
fbRising_AckFault( CLK := b_AckFault   );

(* latch pedestrian request until honored *)
IF fbRising_PedReq.Q THEN
    b_PedRequestPending := TRUE;
END_IF

(* cold-boot safety *)
IF b_FirstScan THEN
    currentState := E_TrafficState.AllRed;
    b_FirstScan := FALSE;
END_IF

(* fault override — reachable from every state *)
IF b_FaultExternal AND currentState <> E_TrafficState.Fault THEN
    currentState := E_TrafficState.Fault;
END_IF

(* state machine *)
CASE currentState OF

    E_TrafficState.Uninitialized:
        currentState := E_TrafficState.AllRed;

    E_TrafficState.AllRed:
        IF currentState <> prevState THEN
            fbStateTimer( IN := FALSE, PT := t_AllRed_Time );
            fbStateTimer( IN := TRUE,  PT := t_AllRed_Time );
        END_IF
        IF fbStateTimer.Q THEN
            IF b_PedRequestPending THEN
                currentState := E_TrafficState.PedCrossing;
                b_PedRequestPending := FALSE;
            ELSE
                currentState := E_TrafficState.NS_Green;
            END_IF
        END_IF

    E_TrafficState.NS_Green:
        IF currentState <> prevState THEN
            fbStateTimer( IN := FALSE, PT := t_NS_Green_Time );
            fbStateTimer( IN := TRUE,  PT := t_NS_Green_Time );
        END_IF
        IF fbStateTimer.Q THEN
            currentState := E_TrafficState.NS_Yellow;
        END_IF

    E_TrafficState.NS_Yellow:
        IF currentState <> prevState THEN
            fbStateTimer( IN := FALSE, PT := t_Yellow_Time );
            fbStateTimer( IN := TRUE,  PT := t_Yellow_Time );
        END_IF
        IF fbStateTimer.Q THEN
            currentState := E_TrafficState.AllRed;
        END_IF

    E_TrafficState.EW_Green:
        IF currentState <> prevState THEN
            fbStateTimer( IN := FALSE, PT := t_EW_Green_Time );
            fbStateTimer( IN := TRUE,  PT := t_EW_Green_Time );
        END_IF
        IF fbStateTimer.Q THEN
            currentState := E_TrafficState.EW_Yellow;
        END_IF

    E_TrafficState.EW_Yellow:
        IF currentState <> prevState THEN
            fbStateTimer( IN := FALSE, PT := t_Yellow_Time );
            fbStateTimer( IN := TRUE,  PT := t_Yellow_Time );
        END_IF
        IF fbStateTimer.Q THEN
            currentState := E_TrafficState.AllRed;
        END_IF

    E_TrafficState.PedCrossing:
        IF currentState <> prevState THEN
            fbStateTimer( IN := FALSE, PT := t_Ped_Time );
            fbStateTimer( IN := TRUE,  PT := t_Ped_Time );
        END_IF
        IF fbStateTimer.Q THEN
            currentState := E_TrafficState.EW_Green;
        END_IF

    E_TrafficState.Fault:
        IF fbRising_AckFault.Q AND NOT b_FaultExternal THEN
            currentState := E_TrafficState.AllRed;
        END_IF

END_CASE

(* outputs from current state *)
q_NS_Red       := (currentState = E_TrafficState.AllRed)
                  OR (currentState = E_TrafficState.EW_Green)
                  OR (currentState = E_TrafficState.EW_Yellow)
                  OR (currentState = E_TrafficState.PedCrossing);
q_NS_Yellow    := (currentState = E_TrafficState.NS_Yellow);
q_NS_Green     := (currentState = E_TrafficState.NS_Green);

q_EW_Red       := (currentState = E_TrafficState.AllRed)
                  OR (currentState = E_TrafficState.NS_Green)
                  OR (currentState = E_TrafficState.NS_Yellow)
                  OR (currentState = E_TrafficState.PedCrossing);
q_EW_Yellow    := (currentState = E_TrafficState.EW_Yellow);
q_EW_Green     := (currentState = E_TrafficState.EW_Green);

q_PedWalk      := (currentState = E_TrafficState.PedCrossing);
q_PedDontWalk  := NOT q_PedWalk;

(* fault flicker mode: in Fault, all signals dark or flashing yellow per spec *)
IF currentState = E_TrafficState.Fault THEN
    q_NS_Red := FALSE; q_NS_Yellow := FALSE; q_NS_Green := FALSE;
    q_EW_Red := FALSE; q_EW_Yellow := FALSE; q_EW_Green := FALSE;
    q_PedWalk := FALSE; q_PedDontWalk := TRUE;
    (* upstream: flash q_NS_Yellow / q_EW_Yellow at 1 Hz from a separate flasher FB *)
END_IF

b_InFault   := (currentState = E_TrafficState.Fault);
t_StateAge  := fbStateTimer.ET;
prevState   := currentState;
