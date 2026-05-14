# IEC 61131-3 Naming Conventions — Reference Table

Reference material for the `iec-naming-conventions` skill. Loaded on demand, not at session start.

---

## Project default: Hungarian-prefix variant

### Variable prefixes

| Prefix | Scope / Type | Example | Notes |
|---|---|---|---|
| `i_` | Physical input (mapped to hardware) | `i_PressureSensor_bar` | Always carry a unit suffix. |
| `q_` | Physical output (mapped to hardware) | `q_PumpRun`, `q_ValvePos_pct` | Unit suffix if analog. |
| `b_` | Boolean (internal, non-mapped) | `b_AlarmAck`, `b_FaultLatch` | No unit. |
| `n_` | Integer counter or index (`INT`, `DINT`, `UDINT`, `LINT`) | `n_RetryCount`, `n_BatchID` | No unit. |
| `r_` | Real / floating-point (`REAL`, `LREAL`) | `r_Setpoint_degC`, `r_Kp` | Unit suffix on physical quantities; tuning constants exempt. |
| `t_` | TIME, TIME_OF_DAY, LTIME | `t_DebounceDelay`, `t_StateAge` | No unit (TIME is its own unit). |
| `dt_` | DT (DATE_AND_TIME), DATE | `dt_FaultTimestamp` | |
| `s_` | STRING, WSTRING | `s_RecipeName` | |
| `arr_` | Array of any type | `arr_RecipeSteps : ARRAY[1..16] OF ST_Step` | Element type follows underscore. |
| `p_` | Pointer / reference (`POINTER TO`, `REFERENCE TO`) | `p_NextStep` | Use sparingly — pointers break determinism guarantees if mishandled. |

### Type-name prefixes

| Prefix | What | Example |
|---|---|---|
| `FB_` | Function Block type | `FB_PIDController`, `FB_ConveyorMotor` |
| `FUN_` | Function (no instance state) | `FUN_LinearInterpolate` |
| `PRG_` | Program | `PRG_Main`, `PRG_BatchSequencer` |
| `ST_` | STRUCT | `ST_AlarmRecord`, `ST_RecipeStep` |
| `E_` | ENUM | `E_PumpState`, `E_AlarmSeverity` |
| `IF_` | INTERFACE | `IF_Resettable`, `IF_Diagnosable` |
| `U_` | UNION | `U_RawSensorWord` |
| `GVL_` | Global Variable List | `GVL_PlantConfig`, `GVL_AlarmTags` |

### Engineering-unit suffixes (mandatory on physical signals and setpoints)

| Suffix | Quantity | Example |
|---|---|---|
| `_bar` | Pressure | `r_DischargePressure_bar` |
| `_kPa` / `_Pa` / `_psi` | Pressure (alternates) | `r_VacuumLevel_kPa` |
| `_degC` / `_degF` / `_K` | Temperature | `r_OvenTemp_degC` |
| `_pct` | Percent | `q_ValvePos_pct` |
| `_rpm` | Rotational speed | `r_MotorSpeed_rpm` |
| `_m_s` | Linear speed (m/s) | `r_BeltSpeed_m_s` |
| `_mm` / `_m` / `_cm` | Length / position | `r_PistonPos_mm` |
| `_kW` / `_W` | Power | `r_MotorLoad_kW` |
| `_A` / `_mA` | Current | `i_LoopCurrent_mA` |
| `_V` / `_mV` | Voltage | `i_AnalogInput_V` |
| `_Hz` | Frequency | `r_VFDFreq_Hz` |
| `_ms` / `_us` / `_s` | Duration (when stored as REAL/INT, not TIME) | `r_PulseWidth_ms` |
| `_kg` / `_g` / `_lb` | Mass | `r_BatchWeight_kg` |
| `_L` / `_mL` / `_gal` | Volume | `r_TankVolume_L` |
| `_ph` | pH | `r_pHReading_ph` |
| `_ppm` | Parts per million | `r_O2Level_ppm` |

A signal whose unit is not in this table gets a custom suffix; document the addition in §"Project-specific exceptions" below.

### POU naming patterns

- **Function Blocks:** `FB_<Domain><Action>` — e.g. `FB_PumpStarter`, `FB_ConveyorJog`, `FB_AlarmGroup`.
- **Programs:** `PRG_<Function>` — e.g. `PRG_Main`, `PRG_SafetyMonitor`.
- **Functions:** `FUN_<Action>` — e.g. `FUN_LinearScale`, `FUN_RingBufferPush`.
- **Methods on FBs:** verb-first — `Run`, `Stop`, `Reset`, `Calibrate`, `Tick`. No `FB_` prefix on methods.
- **Properties on FBs:** noun-first — `IsRunning`, `Setpoint`, `LastFault`. No `FB_` prefix.

---

## Reserved IEC 61131-3 keywords (do not use as identifiers)

Case-insensitive in CODESYS. Categories:

**Control flow.** `IF`, `THEN`, `ELSE`, `ELSIF`, `END_IF`, `CASE`, `OF`, `END_CASE`, `FOR`, `TO`, `BY`, `DO`, `END_FOR`, `WHILE`, `END_WHILE`, `REPEAT`, `UNTIL`, `END_REPEAT`, `EXIT`, `CONTINUE`, `RETURN`, `JMP`.

**Declarations.** `VAR`, `VAR_INPUT`, `VAR_OUTPUT`, `VAR_IN_OUT`, `VAR_GLOBAL`, `VAR_TEMP`, `VAR_STAT`, `VAR_CONFIG`, `VAR_EXTERNAL`, `END_VAR`, `RETAIN`, `PERSISTENT`, `CONSTANT`, `AT`.

**POU types.** `PROGRAM`, `END_PROGRAM`, `FUNCTION`, `END_FUNCTION`, `FUNCTION_BLOCK`, `END_FUNCTION_BLOCK`, `METHOD`, `END_METHOD`, `PROPERTY`, `END_PROPERTY`, `INTERFACE`, `END_INTERFACE`, `STRUCT`, `END_STRUCT`, `TYPE`, `END_TYPE`.

**Boolean / literal.** `TRUE`, `FALSE`, `NULL`.

**Type names.** `BOOL`, `BYTE`, `WORD`, `DWORD`, `LWORD`, `SINT`, `INT`, `DINT`, `LINT`, `USINT`, `UINT`, `UDINT`, `ULINT`, `REAL`, `LREAL`, `TIME`, `LTIME`, `DATE`, `TIME_OF_DAY`, `TOD`, `DATE_AND_TIME`, `DT`, `STRING`, `WSTRING`, `ANY`, `ANY_BIT`, `ANY_INT`, `ANY_NUM`, `ANY_REAL`, `POINTER`, `REFERENCE`.

**Operators.** `AND`, `OR`, `XOR`, `NOT`, `MOD`.

**SFC.** `STEP`, `END_STEP`, `INITIAL_STEP`, `TRANSITION`, `END_TRANSITION`, `ACTION`, `END_ACTION`, `FROM`, `TIME` (as step time qualifier).

**Object-orientation (3rd edition).** `EXTENDS`, `IMPLEMENTS`, `THIS`, `SUPER`, `ABSTRACT`, `FINAL`, `PUBLIC`, `PRIVATE`, `PROTECTED`, `INTERNAL`.

For a complete authoritative list, refer to the IEC 61131-3 standard, 3rd edition (2013), Annex C.

---

## Examples — good vs. bad

### Boolean

**Good.** `b_StartPressed`, `b_FaultLatch`, `b_AlarmAck`, `b_AutoMode`.
**Bad.** `Start1` (no prefix, ambiguous scope), `b_x` (uninformative), `IsTheMotorActuallyRunning` (overlong, no prefix).

### Real with units

**Good.** `r_Setpoint_degC`, `r_FlowRate_L_s`, `r_MotorLoad_kW`, `r_Kp` (tuning const, no unit).
**Bad.** `Setpoint` (no prefix, no unit), `r_Temp` (no unit; ambiguous between °C/°F), `rTemperatureInDegreesCelsius` (mixing case styles).

### Function Block

**Good.** `FB_PumpStarter`, `FB_PIDController`, `FB_AlarmGroup`.
**Bad.** `Pump1` (program-style name on a type), `MyFB` (uninformative), `pumpstarter_fb` (suffix inconsistent with project).

### STRUCT

**Good.** `ST_AlarmRecord`, `ST_RecipeStep`, `ST_PIDParams`.
**Bad.** `AlarmStruct`, `tAlarm`, `s_alarm` (s_ is reserved for STRING vars).

---

## Project-specific exceptions

Document any rule deviations here. Each entry: `<symbol> | <rule deviated> | <reason> | <approver>`.

(Empty at v0.1.0.)

---

## Companion conventions (informational, not enforced by this skill)

- **Retained variables:** group into a dedicated `VAR_GLOBAL RETAIN` block named `GVL_Retain` rather than scattering `RETAIN` qualifiers.
- **Globals:** keep `GVL_*` lists small and topical. A 500-line `GVL_Plant` is a smell.
- **Comments:** POU header comment carries `(* purpose, author, date, revision *)`. Inline comments only for non-obvious WHY.
- **Magic numbers:** prefer `VAR CONSTANT` blocks; name the constant; unit suffix where applicable.

---

## See also

- `AGENTS.md` (project root) — fixes the convention as Hungarian-prefix.
- IEC 61131-3 standard, 3rd edition (2013).
- PLCopen guidelines: https://plcopen.org/ (general; project does not adopt PLCopen-only by default).
