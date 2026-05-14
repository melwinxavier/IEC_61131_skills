# Ladder Diagram Idioms — Reference

Reference material for `iec-ld-generator`. Canonical rung patterns with rationale. ST equivalents shown for portability.

---

## A. Seal-in (start / stop)

```
   |---[ i_Start ]----+----( q_Run )---|
   |                  |                 |
   |---[ q_Run    ]---+---[/ i_Stop ]--|
```

The "memorized by every controls engineer" pattern. `i_Start` energizes `q_Run`; `q_Run` seals itself in through its own contact while `i_Stop` is not active.

**ST equivalent:**

```iecst
q_Run := (i_Start OR q_Run) AND NOT i_Stop;
```

**Start-dominant vs stop-dominant:**

- **Start-dominant** (above): if `i_Start` and `i_Stop` are both pressed, motor runs. Use when "start commands win" (e.g. recovery from stop).
- **Stop-dominant:**

  ```
  |---[ i_Start ]----+----[/ i_Stop ]---( q_Run )---|
  |---[ q_Run    ]---+                              |
  ```

  Equivalent ST: `q_Run := (i_Start OR q_Run) AND NOT i_Stop;` (same as above — they're equivalent in LD, but read differently). For true stop-dominance use:

  ```iecst
  IF i_Stop THEN q_Run := FALSE;
  ELSIF i_Start THEN q_Run := TRUE;
  END_IF
  ```

**Safety latches:** stop dominance is the convention because emergency-stop must always win.

---

## B. Edge-triggered pulse

```
   |---[ R_TRIG  ]---( b_RisingPulse )---|
   |     CLK := i_Button                  |
```

`R_TRIG` (rising trigger) outputs TRUE for exactly one scan when `CLK` transitions FALSE→TRUE. `F_TRIG` does the same for FALSE→TRUE→FALSE.

**ST equivalent:**

```iecst
VAR
    fbRising : R_TRIG;
END_VAR
fbRising(CLK := i_Button);
b_RisingPulse := fbRising.Q;
```

**Why use the library FB rather than manual edge detection (`b_Curr AND NOT b_Prev`):** the library FB initializes its `M` state correctly so a TRUE input on the first scan does not produce a spurious pulse. Manual edge detection with a `BOOL := FALSE` default fires on cold-boot if the input was already TRUE.

---

## C. Timer with reset-race-free `TON`

**Anti-pattern (the race):**

```
   |---[ b_Cond ]---|TON| ---( q_Timer )---|
   |                |IN |                   |
   |                |PT |                   |
   |                |Q  |                   |
```

If `b_Cond` is the rising edge of a sensor and falls the same scan another rung samples `q_Timer`, the order is implementation-defined.

**Fix:**

```iecst
VAR
    fbEdge : R_TRIG;
    fbTimer : TON;
END_VAR

fbEdge(CLK := b_Cond);
fbTimer(IN := fbEdge.Q, PT := T#1s);   (* deterministic edge on IN *)
```

Wrap the sensor in an `R_TRIG` so the timer's `IN` rises on a clean edge.

---

## D. SR / RS latches

```
   |---[ b_Set   ]---|SR|---( q_Output )---|
   |---[ b_Reset ]---|R |                   |   (* RESET dominant — RS *)
```

| FB | Dominance | Use case |
| --- | --- | --- |
| `SR` | SET dominates | Run latches where "start wins on conflict" |
| `RS` | RESET dominates | Safety latches, alarm latches — reset must always clear |

**ST:**

```iecst
fbLatch_SR( SET1 := b_Set,  RESET := b_Reset );
q_Output := fbLatch_SR.Q1;
```

Vendor variation: some IEC libraries name them `R_S` and `S_R`; same semantics, check the library.

**Anti-pattern:** SET and RESET coils on the same boolean address from different rungs. The behavior is last-rung-wins — silently order-dependent. Use the explicit FB.

---

## E. Counter

```
   |---[ R_TRIG  ]---|CTU|---( q_AtLimit )---|
   |     CLK := i_Pulse  CU                   |
   |                   PV := 100              |
   |---[ b_Reset ]----R                       |
```

`CTU` increments on rising edge of `CU`; `Q` rises when count reaches `PV`. `R` clears the count.

**ST:**

```iecst
fbCounter(CU := i_Pulse, R := b_Reset, PV := 100);
q_AtLimit := fbCounter.Q;
n_Count := fbCounter.CV;
```

**Common bug:** wiring `CU := i_Sensor` directly. `CTU` already detects the rising edge internally, but if the sensor is TRUE for multiple scans, you get one count — not multiple. That's correct, but operators often expect "increment per scan while TRUE" behavior. Document the intent.

---

## F. Permissive interlock chain

```
   |---[ i_GateClosed ]---[ i_LightCurtainClear ]---[ i_EStopOK ]---( b_Permit )---|
```

Series contacts = `AND`. The permissive is true only when every condition is true.

**ST:**

```iecst
b_Permit := i_GateClosed AND i_LightCurtainClear AND i_EStopOK;
```

**Why LD is good here:** maintenance technicians can see which contact is open by reading the rung — the broken interlock is the one whose contact is unpowered. ST equivalent is correct but visually opaque.

**Add diagnostic:** name each input with the interlock it represents (`i_GateClosed`, not `i_DigitalInput7`). The naming convention is the documentation.

---

## G. Alarm latch with manual reset

```
   |---[ b_Condition ]---+-------|S|---( b_AlarmLatch )---|
   |                     |       |R|                       |
   |---[ b_ResetEdge ]---+-------+                         |
```

Latches on alarm rise; clears only on operator reset edge.

Better as `RS` (reset-dominant):

```iecst
fbAlarmLatch(SET := fbCondRise.Q, RESET1 := fbResetRise.Q);
b_AlarmLatch := fbAlarmLatch.Q1;
```

**Why reset-dominant:** if the alarm condition is still present when the operator hits reset, the latch should stay set. `SR` would clear and immediately re-latch — fine for a level signal but reset-dominant matches the operator's mental model of "reset means clear now, even if it re-fires next scan."

---

## H. Jog (momentary run)

```
   |---[ i_JogButton ]---[/ b_RunActive ]---( q_Jog )---|
```

While the button is held AND the auto-run is not active, the jog output is on.

**ST:**

```iecst
q_Jog := i_JogButton AND NOT b_RunActive;
```

**Safety overlay:** jog typically requires a permissive (e.g. safety interlocks satisfied) even though it's a momentary command:

```iecst
q_Jog := i_JogButton AND NOT b_RunActive AND b_SafetyPermit;
```

---

## I. State-machine in LD — anti-pattern

LD-based state machines pile up rungs that are hard to audit. A 6-state machine becomes 30+ rungs. **Push back: use SFC or ST `CASE`** unless the operator population has a documented preference for LD.

If you must emit LD-based state code, separate "current state" coils per state and use mutually-exclusive transitions. Document the matrix as a sidecar.

---

## J. Arithmetic — keep it minimal

LD supports `ADD`, `SUB`, `MUL`, `DIV`, `LIMIT`, `MOVE`, but the readability degrades fast. **One ST function called from LD reads better than a chain of LD math blocks.**

```
   |---[ b_Cond ]---|FUN_LinearScale|---( r_Scaled )---|
```

Call ST helper functions from LD where math is needed; keep LD body for boolean topology.

---

## K. Hidden gotchas

| Gotcha | Symptom | Fix |
| --- | --- | --- |
| Multiple coils on same address | Last-rung-wins; silently order-dependent | Use SET/RESET coil pairs with explicit `RS`/`SR` FB |
| Edge detection from manual `b_Curr AND NOT b_Prev` | Spurious cold-boot pulse | Use `R_TRIG`/`F_TRIG` |
| Timer reset race | Order-dependent `TON.Q` sampling | Wrap `IN` in `R_TRIG` |
| Coil placement on right side only | Some LD editors won't allow contacts after a coil | Re-arrange so coil is at the rung end |
| `JMP` to a label | Skips evaluation of intermediate rungs | Avoid; use guards and structure |
| Power-flow direction | Right-to-left ignored on most platforms | Always left-to-right |

---

## L. R18 fallback

If `mcp__codesys__set_pou_code` rejects the PLCopenXML LD body (R18 still open):

1. Emit the rung topology as PLCopenXML in a sidecar `.xml` file.
2. Document the equivalent ST inline in the response.
3. Offer the user three options:
   - Paste the PLCopenXML into the CODESYS editor manually.
   - Switch the implementation to ST via `iec-st-generator` (the equivalent ST is already prepared).
   - Wait for Phase 4 R18 closure.

Do not auto-fall-back to ST without operator consent — the operator may have chosen LD for a reason (maintenance population, training material).

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — applies to LD too.
- `iec-st-generator/references/st-idioms.md` — ST equivalents.
- `iec-state-machine/references/state-patterns.md` — recommended for non-trivial sequence logic.
- `iec-safety-interlock/SKILL.md` — permissive chains; LD is often readable here.
- IEC 61131-3 standard, 3rd edition (2013), §3 Ladder Diagram — authoritative grammar.
- CODESYS Online Help — LD editor, standard library FBs (`R_TRIG`, `TON`, `CTU`, `RS`, `SR`).
