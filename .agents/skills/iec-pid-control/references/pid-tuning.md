# PID Tuning and Implementation Reference

Reference material for `iec-pid-control`. Implementation formulas, tuning starting points, and the rationale behind each anti-foot-gun feature.

---

## A. Discrete PID with anti-windup and derivative on PV

Velocity (incremental) form is preferred for digital control — easier to implement bumpless transfer and anti-windup. Position form is shown for clarity, but the body emits the velocity form below.

### Position form (illustration)

```
e(k)     = SP(k) - PV(k)                           (* or PV - SP for reverse *)
I(k)     = I(k-1) + (Kp * Ts / Ti) * e(k)
D(k)     = -(Kp * Td / Ts) * (PV(k) - PV(k-1))     (* derivative on PV *)
u_raw(k) = Kp * e(k) + I(k) + D(k) + FF(k)
u(k)     = clamp(u_raw(k), OutMin, OutMax)
```

Anti-windup (back-calculation): when `u_raw <> u` (clamp engaged), correct the integral:

```
I(k) := I(k) + (Kc / Kp) * (u(k) - u_raw(k))       (* Kc = back-calc gain *)
```

Recommended `Kc = Kp` (one-cycle correction). Higher values are more aggressive but can introduce oscillation near the clamp.

### Velocity form (preferred for ST emission)

```iecst
(* on each scan *)
r_Error      := r_SP - r_PV;                              (* direct action *)
(* reverse action: r_Error := r_PV - r_SP *)

r_dError_dt  := -(r_PV - r_PV_prev) / r_Cycle_s;          (* on PV — no kick on SP step *)
r_DeltaU_P   := r_Kp * (r_Error - r_Error_prev);
r_DeltaU_I   := r_Kp * (r_Cycle_s / r_Ti_s) * r_Error;
r_DeltaU_D   := r_Kp * r_Td_s * r_dError_dt - r_dError_dt_prev;

r_Out_raw    := r_Out_prev + r_DeltaU_P + r_DeltaU_I + r_DeltaU_D + r_FF;
r_Out        := LIMIT(r_OutMin, r_Out_raw, r_OutMax);
b_OutSaturated := (r_Out_raw <> r_Out);

(* anti-windup: do not accumulate when clamped against the sign of error *)
IF b_OutSaturated AND (r_Error * (r_Out_raw - r_Out)) > 0 THEN
    (* clamp drove against the integral direction — back out the I term *)
    r_Out := r_Out - r_DeltaU_I;
END_IF

r_PV_prev    := r_PV;
r_Error_prev := r_Error;
r_dError_dt_prev := r_dError_dt;
r_Out_prev   := r_Out;
```

**Why velocity form for digital:** bumpless transfer is automatic — the controller computes `ΔU`, not `U` from scratch. Manual-mode output `r_Out := r_ManualOut` simply pre-seeds `r_Out_prev`.

---

## B. Bumpless transfer (Manual ↔ Auto)

```iecst
IF NOT b_Manual AND b_Manual_prev THEN
    (* Manual → Auto: seed Out_prev from the current manual output *)
    r_Out_prev := r_ManualOut;
    r_Error_prev := r_Error;        (* zero the proportional delta *)
END_IF

IF b_Manual THEN
    r_Out := r_ManualOut;
    r_Out_prev := r_ManualOut;      (* keep Auto in sync while Manual *)
    r_Error_prev := r_Error;
    r_dError_dt_prev := r_dError_dt;
END_IF

b_Manual_prev := b_Manual;
```

**Why pre-seed `r_Out_prev`:** without this, the first scan of Auto produces an output of `r_DeltaU_P + r_DeltaU_I + r_DeltaU_D` added to whatever `r_Out_prev` happened to be — a jump.

**Why track in Manual:** if the controller's history is stale, switching to Auto produces a transient as the integral catches up.

---

## C. Anti-windup variants

| Method | Pros | Cons |
| --- | --- | --- |
| **Back-calculation** (illustrated above) | Smooth release; `Kc` tunable; established theory | One extra multiply per scan |
| **Conditional integration** (`IF NOT b_OutSaturated THEN integrate`) | Cheap; one branch | Aggressive — locks integral; slow recovery on partial saturation |
| **Integral clamping** (clamp `I` to `[OutMin, OutMax]`) | Simple; bounded | Can be over-aggressive on small `Kp`; less common in industry |

Default in this skill: **back-calculation** with `Kc = Kp`. Document the choice in the FB header comment.

---

## D. Tuning starting points

### Ziegler-Nichols (open-loop step response)

Estimate `Kp_proc`, `tau`, `theta` from a step-test bump.

| Controller | Kp | Ti | Td |
| --- | --- | --- | --- |
| P | `tau / (Kp_proc * theta)` | — | — |
| PI | `0.9 * tau / (Kp_proc * theta)` | `3.3 * theta` | — |
| PID | `1.2 * tau / (Kp_proc * theta)` | `2 * theta` | `0.5 * theta` |

### Cohen-Coon (better for processes with significant dead time)

| Controller | Kp | Ti | Td |
| --- | --- | --- | --- |
| PI | `(1/Kp_proc) * (0.9 + theta/(12*tau)) * (tau/theta)` | `theta * (30 + 3*theta/tau) / (9 + 20*theta/tau)` | — |
| PID | `(1/Kp_proc) * (4/3 + theta/(4*tau)) * (tau/theta)` | `theta * (32 + 6*theta/tau) / (13 + 8*theta/tau)` | `theta * 4 / (11 + 2*theta/tau)` |

### Lambda tuning (more conservative; preferred when overshoot is unacceptable)

`Kp = tau / (Kp_proc * (lambda + theta))`, `Ti = tau`, where `lambda` is the desired closed-loop time constant. Typical `lambda = tau` for moderate tuning, `lambda = 3*tau` for very conservative.

**All formulas above are starting points.** Final tuning is empirical, against the actual process. Document the as-tuned parameters in the recipe / `ST_PIDParams` instance.

---

## E. Sample-time sanity check

| Process time constant `tau` | Recommended sample time `Ts` |
| --- | --- |
| < 1 s (motion, fast pressure) | 1–10 ms |
| 1–60 s (most flow, level) | 50–200 ms |
| 1–10 min (temperature loops) | 1–5 s |
| > 10 min (composition, slow batch) | 10–60 s |

Rule of thumb: `Ts` between `tau/30` and `tau/10`. Faster wastes CPU; slower introduces phase lag and instability.

---

## F. Output forms

### Continuous `REAL` (most common)

Output 0.0–100.0% mapping to actuator command (`q_ValvePos_pct`, VFD speed reference, etc.).

### Pulse-width-modulated `BOOL` (SSR-driven heating)

```iecst
VAR
    r_PWM_Period_ms : REAL := 1000.0;
    r_PWM_OnTime_ms : REAL;
    r_PWM_Elapsed_ms : REAL;
END_VAR

r_PWM_OnTime_ms := r_Out * r_PWM_Period_ms / 100.0;
r_PWM_Elapsed_ms := r_PWM_Elapsed_ms + TIME_TO_REAL(t_Cycle);
IF r_PWM_Elapsed_ms >= r_PWM_Period_ms THEN
    r_PWM_Elapsed_ms := 0.0;
END_IF

q_SSR := r_PWM_Elapsed_ms < r_PWM_OnTime_ms;
```

**Why PWM for heating:** SSRs (solid-state relays) switch fast enough to not wear out, and the thermal mass of the heater integrates the duty cycle. A 1-second period is fine for most ovens.

---

## G. Common failure shapes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Output spike on every SP step | Derivative on error, not PV | Move D term to PV |
| Slow recovery after long saturation | No anti-windup | Add back-calculation |
| Actuator jump on Manual→Auto switch | Not bumpless | Pre-seed `r_Out_prev` on transition |
| Oscillation with high `Kp` | Too aggressive; phase margin lost | Reduce `Kp` by 30–50%; increase `Ti` |
| Steady-state offset never clears | Integral term too slow or windup-locked | Reduce `Ti`; verify anti-windup releases |
| Output reverses sign of expected response | Reverse-action wired as direct (or vice versa) | Flip `b_Action_Reverse`; verify in header comment |
| Derivative kicks on noisy PV | Derivative without filter | Add a low-pass filter on the PV-derivative path: `D_filtered := alpha * D_raw + (1-alpha) * D_filtered_prev` |

---

## H. Feedforward composition

```iecst
r_FF_Scaled := r_FF_Gain * r_FF_Input;
r_Out_raw := <PID terms> + r_FF_Scaled;
```

**Why feedforward sits outside the integral:** it cancels a measured disturbance directly. Letting feedforward feed back through the integral creates a positive feedback loop that destabilizes the loop.

Examples:
- Pressure control with feedforward from upstream flow.
- Tank-level cascade where outer level loop sends a flow setpoint to the inner flow loop.

---

## I. Reverse action

`Direct` action (default): output increases when `SP > PV`. Cooling, ventilation, drain valves.
`Reverse` action: output increases when `SP < PV`. Heating, fill valves, pressurization.

Flip the sign of the error, **not** the sign of `Kp`:

```iecst
IF b_Action_Reverse THEN
    r_Error := r_PV - r_SP;
ELSE
    r_Error := r_SP - r_PV;
END_IF
```

**Why not flip Kp:** flipping `Kp` works for the proportional term but reverses the derivative direction too, producing wrong-sign derivative action. Flipping the error sign keeps the math consistent.

---

## J. Cascade-loop wiring

```
outer (slow, e.g. level)  →  setpoint of  →  inner (fast, e.g. flow)
                                              ↓ output
                                         actuator
```

- Inner loop must be 3–10× faster than outer.
- Outer loop's output saturates at inner loop's setpoint range — clamp.
- Bumpless cascade: when inner is in Manual, outer must track the inner's effective setpoint to avoid windup.

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — interface and determinism rules.
- `iec-st-generator/references/st-idioms.md` — ramp generators, saturation patterns.
- `iec-simulation-test/SKILL.md` — step-response verification.
- IEC 61131-3 standard, 3rd edition (2013) — `LIMIT`, `LIMIT_MIN`, `LIMIT_MAX` semantics.
- Åström & Hägglund, *Advanced PID Control* (ISA, 2006) — back-calculation rationale.
- Ziegler & Nichols, "Optimum settings for automatic controllers" (1942) — original Z-N rules.
