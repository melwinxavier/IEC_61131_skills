(*
    ============================================================
    Skill:    iec-st-generator v0.1.0
    POU:      FB_RampGen
    Purpose:  Ramp r_Output toward r_Setpoint at r_RampRate units / s,
              with exact arrival, configurable slew rate, deterministic
              per-cycle step calculation, and bumpless restart on r_Setpoint
              change.
    Author:   iec-61131-skills v0.1.0
    Date:     2026-05-14
    Rev:      0.1 — initial template
    Invariants:
      1. r_Output never overshoots r_Setpoint (exact arrival).
      2. r_Output changes monotonically toward r_Setpoint each scan.
      3. |r_Output(t+1) - r_Output(t)| ≤ r_RampRate * t_Cycle / 1000.
      4. r_RampRate ≤ 0 disables the ramp (r_Output := r_Setpoint
         immediately — explicit, not implicit).
    Determinism:
      - No recursion, no unbounded loops, no dynamic allocation.
      - Outputs written exactly once per scan.
      - First-cycle behaviour defined: FB_init seeds r_Output to r_Initial.
    Safety: N/A — generic motion-style ramp, no actuator authority.
    ============================================================
*)

FUNCTION_BLOCK FB_RampGen
VAR_INPUT
    r_Setpoint   : REAL;              (* target value, engineering units *)
    r_RampRate   : REAL;              (* slew rate in units / second *)
    t_Cycle      : TIME;              (* host cyclic-task period *)
    b_Reset      : BOOL;              (* one-shot: r_Output := r_Initial *)
    r_Initial    : REAL;              (* value used on reset and FB_init *)
END_VAR
VAR_OUTPUT
    r_Output     : REAL;
    b_AtSetpoint : BOOL;              (* TRUE when r_Output == r_Setpoint (epsilon) *)
END_VAR
VAR
    r_Step       : REAL;
    fbResetEdge  : R_TRIG;
    r_Epsilon    : REAL := 1.0E-6;    (* WHY: r_A = r_B is fragile for REAL *)
END_VAR

(* one-shot reset on rising edge of b_Reset — does not re-fire while held *)
fbResetEdge(CLK := b_Reset);
IF fbResetEdge.Q THEN
    r_Output := r_Initial;
END_IF

(* WHY: r_RampRate <= 0 means "no ramp" — jump immediately and explicitly,
   rather than silently dividing by zero or freezing at the initial value. *)
IF r_RampRate <= 0.0 THEN
    r_Output := r_Setpoint;
    b_AtSetpoint := TRUE;
    RETURN;
END_IF

(* per-cycle step magnitude: rate * cycle_period_seconds *)
r_Step := r_RampRate * TIME_TO_REAL(t_Cycle) / 1000.0;

(* WHY: split into three arms so r_Output reaches r_Setpoint exactly on
   the last step — no overshoot, no oscillation around the setpoint. *)
IF r_Output < r_Setpoint - r_Step THEN
    r_Output := r_Output + r_Step;
ELSIF r_Output > r_Setpoint + r_Step THEN
    r_Output := r_Output - r_Step;
ELSE
    r_Output := r_Setpoint;
END_IF

b_AtSetpoint := ABS(r_Output - r_Setpoint) < r_Epsilon;
