# SFC Action Qualifiers — Reference

Reference material for `iec-sfc-generator`. The full IEC 61131-3 action-qualifier set with semantics, timing diagrams, and the common failure shapes.

---

## A. Qualifier summary

| Qualifier | Meaning | Time arg? | Persists across step exit? |
| --- | --- | --- | --- |
| `N` | Non-stored. Active while step active. | no | no |
| `R` | Reset a previously-`S`-set action. | no | n/a |
| `S` | Stored / set. Action active until an `R` clears it. | no | yes |
| `L` | Time-limited. Active while step active, but at most `T` time. | yes (`T`) | no |
| `D` | Delayed. After step entry waits `T`, then activates while step active. | yes (`T`) | no |
| `P` | Pulse. One scan on step entry. | no | no |
| `P0` | Pulse on step exit. | no | n/a (one shot on exit) |
| `P1` | Pulse on step entry. Synonymous with `P`. | no | no |
| `SD` | Stored-delayed. On step entry waits `T`, then sets stored. Cleared by `R`. | yes (`T`) | yes |
| `DS` | Delayed-stored. Same as SD with slightly different reset semantics — see §F. | yes (`T`) | yes |
| `SL` | Stored time-limited. On step entry sets stored; auto-clears after `T`. | yes (`T`) | yes (until expiry) |

---

## B. Timing diagrams

### `N` — Non-stored

```
Step:      _____|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|________
Action N:  _____|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|________
```

The simplest qualifier. Action runs while step active; stops when step deactivates.

**Use for:** drive a pump while the step is active. Run a heater. Light a lamp.

### `P` / `P1` — Pulse on entry

```
Step:      _____|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|________
Action P:  _____|‾|________________|________
              one scan
```

One-scan pulse on the transition into the step.

**Use for:** start a timer (`fbTimer(IN := FALSE); fbTimer(IN := TRUE, ...)`). Increment a counter. Trigger a one-shot command on a comms link.

**Common bug:** treating `P` as a level. `P`-qualified actions do not "hold" — they fire once and stop. If you need the action to continue, use `N`.

### `P0` — Pulse on exit

```
Step:      _____|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|________
Action P0: __________________________| |____
                                     one scan
```

One-scan pulse on the transition out of the step.

**Use for:** "tear-down" actions — close a valve we held open during the step, snapshot a measurement at end-of-step.

### `S` / `R` — Stored / Reset

```
Step A:    _____|‾‾‾‾‾|_____________________
Step B:    ___________________|‾‾‾‾|_________
Action X:  _____|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾| (R fires)
           (S in A)              (R in B)
```

`S` latches the action active. The action stays active across step exit / re-entry until an `R` qualifier on the same action fires.

**Use for:** open a valve in `Step_Charge`; close it later in `Step_Discharge`. Cross-step latches.

**Critical rule:** every `S` must have a matching `R` somewhere reachable in the chart. An `S` without a reachable `R` is a "forever-set" bug.

### `L` — Time-limited

```
Step:      _____|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|________
Action L:  _____|‾‾‾‾‾‾‾| (T elapses)|______
                  T
```

Active while step active, but **at most `T` time**. If the step deactivates before `T` elapses, action stops with it.

**Use for:** dispense a chemical for at most 30 s (safety bound) while the step is the dosing step. The step itself may continue but the action stops at `T`.

### `D` — Delayed

```
Step:      _____|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|________
Action D:  _____| T |‾‾‾‾‾‾‾‾‾‾‾‾‾|________
                delay
```

Waits `T` after step entry, then activates and runs until step exit.

**Use for:** "settle then act" — wait 5 s for a level to stabilize, then open the next valve. The step itself can have transition logic that fires earlier (e.g. on a measurement) but the action waits.

### `SD` — Stored-delayed

```
Step:      _____|‾‾‾‾‾|_____________________
Action SD: _____| T |‾‾‾‾‾‾‾‾‾‾‾‾‾| (R fires)
                delay
```

Waits `T` after step entry; then stored — survives step exit until `R`.

### `DS` — Delayed-stored

```
Step:      _____|‾‾‾‾‾‾|____________________
Action DS: _____|......|‾‾‾‾‾‾‾‾‾‾‾| (R fires)
                   T (delay continues
                      only while step active)
```

`SD` vs `DS` differ in **what happens if the step exits during the delay**:
- `SD`: the delay continues counting toward `T` even after step exit; once `T` elapses, the action sets.
- `DS`: the delay only counts while the step is active. If the step exits before `T`, the action never sets.

Vendors differ slightly on this; verify against the target runtime documentation. CODESYS implements both per IEC 61131-3 §2.6.5.

### `SL` — Stored time-limited

```
Step:      _____|‾‾‾‾‾|_____________________
Action SL: _____|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾| (T elapses)
                     L                    OR R
```

Active on entry; persists across step exit; auto-clears after `T` (or earlier on `R`).

**Use for:** post-step cleanup that runs for a bounded duration regardless of which subsequent step is active.

---

## C. Anti-patterns

### `S` without reachable `R`

```
Step_Heat:  S Action_Heater
Step_Cool:  N Action_Chiller
            (* no R for Action_Heater anywhere *)
```

**Symptom:** the heater stays on forever, even in `Cool`.
**Fix:** add `R Action_Heater` in `Step_Cool` (or wherever the action should terminate).

### `P` used as level

```
Step_Run:  P Action_PumpStart
           N Action_PumpRun     (* the developer thinks this works *)
```

**Symptom:** the pump fires for one scan and stops.
**Fix:** use `N` for the pump action; use `P` only for one-shot triggers.

### Action qualifier on the wrong action

```
Step_Charge:  N Action_OpenInlet
              S Action_ClosingInhibit   (* wrong qualifier — inhibits closing *)
```

**Symptom:** inhibit latches but is never cleared; subsequent close attempts fail silently.
**Fix:** prefer `N` for inhibits that should follow the step's lifetime.

### Mixed parallel `S`/`R` racing on merge

```
Parallel divergence
   ├─ Step_A1:  S Action_Common
   └─ Step_A2:  R Action_Common      (* both legs touch the same action *)
Parallel convergence
```

**Symptom:** at the merge, the final state of `Action_Common` depends on which leg "wrote last" — runtime-dependent.
**Fix:** factor cross-leg actions out of parallel branches. The merge step (post-convergence) is the right place to assert final state.

---

## D. Chart-level invariants

- **Exactly one initial step.** Multiple initial steps are runtime-undefined.
- **Every non-initial step is reachable.** A step with no incoming transition is dead code.
- **Every transition has a defined target.** Dangling transitions are compile errors.
- **Parallel divergences pair with parallel convergences** (1:1). Selective divergences pair with selective convergences.
- **No transition without a guard.** A bare transition is allowed by the spec but unreadable; require an explicit `TRUE` and a comment for "unconditional".
- **Step timeouts (per `iec-state-machine/references/state-patterns.md` §C) are mandatory** unless explicitly exempted.

---

## E. Step-status outputs

Expose for HMI / diagnostics:

```iecst
VAR_OUTPUT
    e_ActiveStep    : E_StepID;
    t_StepAge       : TIME;
    n_StepNumber    : INT;          (* sequential, for HMI display *)
END_VAR
```

CODESYS exposes per-step `.X` (active) and `.T` (elapsed time) — surface these to the public interface for downstream consumers.

---

## F. Vendor variation

IEC 61131-3 §2.6.5 defines the qualifiers; CODESYS, Siemens, and Schneider have minor variations:

| Vendor | `SD` semantics during delay-vs-step-exit | `P0` support | Quirks |
| --- | --- | --- | --- |
| CODESYS V3.5 | Per spec — delay counts after step exit | Yes | `P` and `P1` are aliases |
| Siemens (Step 7 / TIA SFC) | Per spec | Yes | Action blocks separate from step |
| Schneider Unity | Per spec | Yes | Action qualifier list trimmed in some product variants |

When portability matters, stick to the unambiguous core: `N`, `P`, `S`, `R`, `L`. The compound qualifiers (`SD`, `DS`, `SL`) work everywhere but the edge cases differ.

---

## G. R18 fallback — action bodies as ST methods

If the MCP cannot write the SFC PLCopenXML body (R18 open), the skill emits action bodies as standalone ST methods and documents the SFC structure for manual paste:

```iecst
METHOD Action_OpenInlet : BOOL
(* SFC: Step_Charge, qualifier N *)
q_InletValve := TRUE;
Action_OpenInlet := TRUE;
END_METHOD

METHOD Action_PumpStart : BOOL
(* SFC: Step_Run, qualifier P (one-shot on entry) *)
b_PumpStartPulse := TRUE;
Action_PumpStart := TRUE;
END_METHOD
```

The chart skeleton (steps, transitions, action assignments) is documented in a sidecar `.md` for the engineer to enter in the CODESYS SFC editor manually. Phase 4 closes the gap.

---

## See also

- `iec-state-machine/references/state-patterns.md` — `CASE`-based alternative; same determinism rules.
- `iec-fb-architect/references/fb-design-checklist.md` §C Determinism — applies to SFC too.
- `iec-st-generator/references/st-idioms.md` — ST inside action bodies.
- `iec-alarm-handler/references/isa-18-2-lifecycle.md` — step-timeout alarm surfacing.
- IEC 61131-3 standard, 3rd edition (2013), §2.6 Sequential Function Chart — authoritative semantics.
- CODESYS Online Help — SFC editor, action qualifiers.
