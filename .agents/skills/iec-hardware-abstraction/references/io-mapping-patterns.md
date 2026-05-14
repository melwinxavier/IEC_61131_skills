# I/O Mapping Patterns — Reference

Reference material for `iec-hardware-abstraction`. The shape of the
engineering-side struct, variant-switch mechanism, validity-flag
conventions, and write-side acknowledgment patterns.

---

## A. Engineering-side struct — the contract

The struct that application FBs consume. Identical across hardware
variants. Lives in a global types file (`Application/GVL_HAL.types`)
that the HAL FBs import.

```iecst
TYPE ST_PumpStation_IO :
STRUCT
    (* ---- inputs (engineering values) ---- *)
    r_DischargePressure_bar     : REAL;
    b_DischargePressure_Valid   : BOOL;        (* sensor reports OK *)
    b_DischargePressure_Stale   : BOOL;        (* update timer expired *)
    b_DischargePressure_OutOfRange : BOOL;     (* outside calibration limits *)

    r_FlowRate_L_s              : REAL;
    b_FlowRate_Valid            : BOOL;
    b_FlowRate_Stale            : BOOL;
    b_FlowRate_OutOfRange       : BOOL;

    b_GateClosed                : BOOL;
    b_GateClosed_Valid          : BOOL;        (* discrete inputs can fail too *)

    (* ---- outputs (engineering values + acks) ---- *)
    q_PumpRun                   : BOOL;        (* command *)
    b_PumpRun_Ack               : BOOL;        (* hardware reports running *)

    r_ValvePos_pct              : REAL;        (* commanded *)
    r_ValvePos_pct_Ack          : REAL;        (* feedback *)
    b_ValvePos_Ack_Valid        : BOOL;

    (* ---- HAL-level diagnostics ---- *)
    n_StaleEvents_Total         : UDINT;       (* lifetime; PERSISTENT *)
    t_LastUpdate                : TIME;        (* age of most recent successful update *)
END_STRUCT
END_TYPE
```

**Why one struct per subsystem rather than per signal:** application
FBs that orchestrate a subsystem (`FB_PumpStation`) accept one struct
parameter rather than 30 individual variables. The struct's field list
is auditable; renaming a field surfaces in every consumer.

**Why validity flags are mandatory per signal:** without them, the
application has no way to tell "the value is zero because the pump is
off" from "the value is zero because the sensor is unplugged". PID
loops, alarms, and recipe sequences make qualitatively different
decisions in those two cases.

---

## B. Variant switch — single project constant

```iecst
(* In Application/GVL_HAL.constants *)
VAR_GLOBAL CONSTANT
    e_HardwareVariant : E_HardwareVariant := E_HardwareVariant.Simulator;
END_VAR

(* In E_HardwareVariant type definition *)
TYPE E_HardwareVariant :
(
    Simulator    := 0,
    Bench        := 1,
    Production_v1 := 2,
    Production_v2 := 3
);
END_TYPE
```

The variant constant is **read once at compile time**. The HAL
instantiation block selects which variant body executes:

```iecst
(* In Application/PRG_Main *)
VAR
    halSimulator    : FB_HAL_PumpStation_Simulator;
    halBench        : FB_HAL_PumpStation_Bench;
    halProd_v1      : FB_HAL_PumpStation_Production_v1;
    halProd_v2      : FB_HAL_PumpStation_Production_v2;
END_VAR

(* WHY: compile-time variant select. CODESYS will dead-code-eliminate
   the unreached branches when the constant is `CONSTANT`. *)
CASE e_HardwareVariant OF
    E_HardwareVariant.Simulator:
        halSimulator(io := pumpStation_IO);
    E_HardwareVariant.Bench:
        halBench(io := pumpStation_IO);
    E_HardwareVariant.Production_v1:
        halProd_v1(io := pumpStation_IO);
    E_HardwareVariant.Production_v2:
        halProd_v2(io := pumpStation_IO);
END_CASE

(* Application FBs see only pumpStation_IO — variant-blind *)
fbPumpCtrl(io := pumpStation_IO);
```

**Runtime switching is out of scope.** Building a system that flips
variants at runtime introduces hybrid behaviour (simulator-slow loop
running against production-fast hardware) that almost always produces
subtle bugs. Compile-time selection is the rule.

---

## C. HAL implementation — one variant body

```iecst
FUNCTION_BLOCK FB_HAL_PumpStation_Production_v1
VAR_IN_OUT
    io : ST_PumpStation_IO;
END_VAR
VAR
    (* ---- physical I/O (vendor-specific) ---- *)
    i_DischargePressure_raw     AT %IW10 : INT;
    i_FlowRate_raw              AT %IW11 : INT;
    i_GateClosed                AT %IX12.0 : BOOL;
    i_GateValid                 AT %IX12.1 : BOOL;     (* contactor with side-aux *)
    q_PumpRun                   AT %QX20.0 : BOOL;
    i_PumpRunFeedback           AT %IX13.0 : BOOL;
    q_ValvePos_raw              AT %QW21 : INT;
    i_ValvePos_feedback         AT %IW14 : INT;

    (* ---- scaling constants ---- *)
    r_PressureScale_bar_per_count : REAL := 0.01;     (* 0..10000 → 0..100 bar *)
    r_FlowScale_L_s_per_count   : REAL := 0.001;
    r_PressureMin_bar           : REAL := 0.0;
    r_PressureMax_bar           : REAL := 100.0;

    (* ---- diagnostic state ---- *)
    fbPressureStaleTon          : TON;
    t_StaleTimeout              : TIME := T#500ms;
END_VAR

(* ---- inputs: raw → engineering, populate validity flags ---- *)
io.r_DischargePressure_bar := INT_TO_REAL(i_DischargePressure_raw) * r_PressureScale_bar_per_count;
io.b_DischargePressure_OutOfRange :=
       (io.r_DischargePressure_bar < r_PressureMin_bar)
    OR (io.r_DischargePressure_bar > r_PressureMax_bar);
io.b_DischargePressure_Valid := NOT io.b_DischargePressure_OutOfRange;

(* WHY: the discrete input has its own validity wire from the contactor;
   if both contacts agree on "closed" the input is trusted. *)
io.b_GateClosed       := i_GateClosed;
io.b_GateClosed_Valid := i_GateValid;

(* ---- outputs: engineering → raw, capture acks ---- *)
q_PumpRun := io.q_PumpRun;
io.b_PumpRun_Ack := i_PumpRunFeedback;

(* WHY: clamp commanded valve to the actuator's documented range before scaling *)
q_ValvePos_raw := REAL_TO_INT(LIMIT(0.0, io.r_ValvePos_pct, 100.0) / r_PressureScale_bar_per_count);
io.r_ValvePos_pct_Ack := INT_TO_REAL(i_ValvePos_feedback) * r_PressureScale_bar_per_count;
io.b_ValvePos_Ack_Valid := TRUE;     (* feedback always present on this drive *)

(* ---- stale detection ---- *)
fbPressureStaleTon(IN := io.b_DischargePressure_Valid = FALSE, PT := t_StaleTimeout);
io.b_DischargePressure_Stale := fbPressureStaleTon.Q;
IF fbPressureStaleTon.Q AND NOT fbPressureStaleTon_prev THEN
    io.n_StaleEvents_Total := io.n_StaleEvents_Total + 1;
END_IF
fbPressureStaleTon_prev := fbPressureStaleTon.Q;

io.t_LastUpdate := <runtime API: time-since-last-pdo-update>;
```

**Anti-pattern (refuse):** an `IF e_HardwareVariant = ... THEN` branch
inside a single HAL body. Different variants → different FB types.
The compile-time switch in §B is the contract.

---

## D. Simulator variant — drives the engineering-side struct synthetically

```iecst
FUNCTION_BLOCK FB_HAL_PumpStation_Simulator
VAR_IN_OUT
    io : ST_PumpStation_IO;
END_VAR
VAR_INPUT
    (* test-bench override controls *)
    r_StimPressure_bar          : REAL;
    r_StimFlow_L_s              : REAL;
    b_StimGateClosed            : BOOL;
    b_ForceStale                : BOOL;
END_VAR

(* WHY: the simulator HAL stimulates the engineering struct from
   scenario YAMLs (via runner-injected inputs) or from test-bench
   controls. The application sees the same struct as production. *)
io.r_DischargePressure_bar := r_StimPressure_bar;
io.b_DischargePressure_Valid := NOT b_ForceStale;
io.b_DischargePressure_Stale := b_ForceStale;
io.b_DischargePressure_OutOfRange := FALSE;

io.r_FlowRate_L_s := r_StimFlow_L_s;
io.b_FlowRate_Valid := NOT b_ForceStale;
io.b_FlowRate_Stale := b_ForceStale;
io.b_FlowRate_OutOfRange := FALSE;

io.b_GateClosed := b_StimGateClosed;
io.b_GateClosed_Valid := TRUE;

(* outputs echo back instantly *)
io.b_PumpRun_Ack := io.q_PumpRun;
io.r_ValvePos_pct_Ack := io.r_ValvePos_pct;
io.b_ValvePos_Ack_Valid := TRUE;
```

The simulator is **always shipped first** — it lets CI run before the
production HAL even exists. Variants Production_v1 etc. are added
when the hardware lands.

---

## E. Validity flag conventions

| Flag | Set when | Cleared when |
| --- | --- | --- |
| `b_<sig>_Valid` | Signal source reports healthy (instrument validity wire, or fieldbus PDO present) | Source reports unhealthy or absent |
| `b_<sig>_Stale` | No update within `t_StaleTimeout` (typically 500 ms for fast loops, 5 s for slow) | A fresh update arrives |
| `b_<sig>_OutOfRange` | Engineering value outside calibration limits | Operator-acknowledged latch clear (do not auto-clear — it suggests a sensor problem the user needs to see) |
| `b_<sig>_Ack` (output side) | Feedback indicates the commanded state is reached | Command changes; ack re-asserts when feedback follows |
| `b_<sig>_Ack_Valid` | Feedback signal source healthy | Feedback signal lost |

**Why three input flags rather than one:** they encode three distinct
failures. "Valid" means "the sensor is talking to us"; "stale" means
"the sensor's last value is older than we trust"; "out-of-range" means
"the sensor is talking but the value is implausible". A PID consumer
might tolerate stale (use last-good) but refuse out-of-range
(switch to manual).

---

## F. Write-side acknowledgment pattern

For outputs whose physical state is visible (servo enable, valve
position, contactor command):

```iecst
(* HAL writes the command, captures the feedback *)
q_PumpRun := io.q_PumpRun;
io.b_PumpRun_Ack := i_PumpRunFeedback;
io.b_PumpRun_Ack_Valid := i_PumpRunAuxOK;        (* contactor side-aux healthy *)

(* Application FB reasons about the discrepancy *)
fbPumpRunAck(IN := io.q_PumpRun AND NOT io.b_PumpRun_Ack, PT := T#2s);
IF fbPumpRunAck.Q THEN
    b_FaultPumpFailedToStart := TRUE;
END_IF
```

The HAL never raises the fault itself — it only exposes the ack. The
application decides what the discrepancy means.

---

## G. Per-variant compile-out

CODESYS variant constants gated `IF NDEF ... END_IF` are not portable
to all IEC vendors. Prefer the compile-time `CONSTANT` approach in §B,
which relies on dead-code elimination — every modern IEC compiler
handles it.

Do not use:

```iecst
{IF defined(VARIANT_PRODUCTION_V1)}
   ...
{ELSE}
   ...
{END_IF}
```

— CODESYS-specific preprocessor; breaks portability.

---

## H. Common smells

| Smell | Diagnosis | Fix |
| --- | --- | --- |
| Application FB reads `AT %IX12.0` | Raw address leaked through abstraction | Move to HAL; expose via engineering struct |
| Engineering struct differs across variants | Contract broken | Re-define struct as variant-invariant; per-variant differences live in scaling/limits, not in struct shape |
| `b_Valid` always TRUE in production HAL | Validity never propagates | Wire to instrument validity signal or fieldbus PDO presence |
| HAL contains state-machine logic | Application logic in the wrong layer | Move to application; HAL is stateless except for diagnostics |
| Runtime variant switching | Hybrid bugs | Compile-time only |
| No simulator variant | CI cannot run | Build simulator first, production later |
| HAL writes engineering struct on output side | Confusing | HAL reads from `io.q_*`; writes physical output; reads physical feedback; writes `io.b_*_Ack` |

---

## I. Integration with comms skills

`iec-modbus-client` and `iec-opcua-server` produce typed register/symbol
structs that the HAL consumes:

```
fieldbus / comms       |  HAL                        |  application
ST_VFD_RegMap          |  FB_HAL_Conveyor_*          |  FB_ConveyorCtrl
(produced by Modbus)   |  consumes RegMap,           |  consumes ST_Conveyor_IO
                       |  produces ST_Conveyor_IO    |
```

The HAL sits **above** the comms layer (translates raw register values
to engineering struct) and **below** the application (which sees only
the engineering struct). Comms-layer staleness (`b_DataStale` from
Modbus) becomes engineering-side `b_*_Stale`.

---

## J. Documentation discipline

The engineering-side struct deserves its own document under
`references/<project>-io-contract.md`. Treat it as ABI: changes are
breaking; bump a version field; review every variant + every
consumer.

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — applies to HAL FBs (one responsibility: translate).
- `iec-naming-conventions/references/conventions-table.md` — engineering-unit suffixes; variable prefixes for I/O (`i_*` / `q_*`).
- `iec-modbus-client/references/modbus-endianness.md` — typed register-map structs flow into the HAL.
- `iec-opcua-server/references/opcua-security.md` — symbol structs flow into the HAL.
- `iec-diagnostics/references/diagnostic-patterns.md` — stale-event ring buffer.
- `iec-simulation-test/references/scenario-format.md` — scenarios drive the simulator variant.
