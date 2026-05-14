# Modbus Endianness and Register-Map Reference

Reference material for `iec-modbus-client`. Word-order matrix, common device quirks, register-map template, polling-budget arithmetic.

---

## A. Modbus byte / word order — the canonical confusion

Modbus is **big-endian per 16-bit register**. The bytes within one register are always `HI, LO`. The confusion is about **word order** for 32-bit values that span two registers.

For a 32-bit value `0x12345678`:

| Word order | Reg N (HI, LO) | Reg N+1 (HI, LO) | Common name |
| --- | --- | --- | --- |
| `ABCD` | `0x12, 0x34` | `0x56, 0x78` | Big-endian / Modbus standard |
| `CDAB` | `0x56, 0x78` | `0x12, 0x34` | Word-swapped / "Modicon" |
| `BADC` | `0x34, 0x12` | `0x78, 0x56` | Byte-swapped within word |
| `DCBA` | `0x78, 0x56` | `0x34, 0x12` | Little-endian / "Intel" |

**Most CODESYS-controllable PLCs are `ABCD`. Most VFDs and energy meters are `CDAB`.** Always test with a known value before declaring an integration done.

---

## B. Sanity-check protocol

Pick a register the device documents with a fixed value:
- A vendor-ID or model-number register.
- A firmware-version register.
- A `0xCAFE` test register if the device exposes one.

Read it; verify the decoded value matches the documented value. If not, try the next word order. Document the choice in the integration FB header:

```iecst
(* WHY: this device (Vendor X, Model Y, firmware 1.4.2) uses CDAB word order.
   Verified against the firmware-revision register at address 0x0100 which
   reads 0x00010402 when interpreted as CDAB. *)
```

---

## C. Word-swap helpers

```iecst
FUNCTION FUN_SwapWordsDWORD : DWORD
VAR_INPUT
    n_In : DWORD;
END_VAR
FUN_SwapWordsDWORD := SHL(n_In AND 16#0000FFFF, 16) OR SHR(n_In AND 16#FFFF0000, 16);
END_FUNCTION

FUNCTION FUN_SwapBytesWORD : WORD
VAR_INPUT
    n_In : WORD;
END_VAR
FUN_SwapBytesWORD := WORD( SHL(WORD_TO_UINT(n_In) AND 16#00FF, 8)
                         OR SHR(WORD_TO_UINT(n_In) AND 16#FF00, 8) );
END_FUNCTION

(* compose for 32-bit REAL on a CDAB device *)
FUNCTION FUN_DecodeREAL_CDAB : REAL
VAR_INPUT
    n_RegLo : WORD;
    n_RegHi : WORD;
END_VAR
VAR
    n_Combined : DWORD;
END_VAR
n_Combined := SHL(WORD_TO_DWORD(n_RegHi), 16) OR WORD_TO_DWORD(n_RegLo);
FUN_DecodeREAL_CDAB := DWORD_TO_REAL(n_Combined);
END_FUNCTION
```

**Why explicit helpers:** different IEC libraries expose different conversion utilities; relying on a generic `UNPACK` macro causes silent endianness bugs when the library version changes.

---

## D. Register-map struct template

```iecst
TYPE ST_VFD_RegMap :
STRUCT
    (* ---- Read-only status (read at 100 ms) ---- *)
    r_OutputFreq_Hz    : REAL;     (* reg 0x2000-0x2001, CDAB *)
    r_MotorCurrent_A   : REAL;     (* reg 0x2002-0x2003, CDAB *)
    r_MotorSpeed_rpm   : REAL;     (* reg 0x2004-0x2005, CDAB *)
    n_DriveStatus      : WORD;     (* reg 0x2010 — bitfield, see vendor manual *)
    n_FaultCode        : WORD;     (* reg 0x2011 *)

    (* ---- Read-write commands (write on change) ---- *)
    r_SpeedReference_Hz : REAL;    (* reg 0x3000-0x3001, CDAB *)
    n_ControlWord      : WORD;     (* reg 0x3010 — bitfield *)

    (* ---- Vendor identification (read at 10 s) ---- *)
    n_VendorID         : WORD;     (* reg 0x0001 — fixed, used for sanity check *)
    n_FirmwareVer      : DWORD;    (* reg 0x0010-0x0011, CDAB; expect 0x00010402 *)
END_STRUCT
END_TYPE
```

**Why struct, not loose vars:** the struct is the contract. Renaming a register or changing its scale requires a struct edit, surfacing the change in code review. Loose vars drift.

**Why polling groups in comments:** different registers have different update needs. Status registers want 100 ms; vendor ID wants 10 s. Mixing them in one polling cycle wastes bandwidth.

---

## E. Polling budget arithmetic

### Modbus RTU

```
T_char_us = 11 / baud  *  1e6     (* 1 start + 8 data + parity? + 1 stop = ~11 bits *)
T_msg_us  = (n_RegisterCount * 2 + 8 bytes overhead) * T_char_us
T_round   = T_msg_us + T_slave_response + T_msg_us(response) + T_inter_msg_gap
```

For `9600 baud`, `T_char_us ≈ 1146 us`. A 10-register read is ~14 chars * 1146 µs ≈ 16 ms; response is similar; plus slave response time (typically 5–50 ms). **Round-trip per query: 50–100 ms typical.**

A bus with 5 slaves polled at 100 ms each saturates ≥250 ms per cycle — the bus is full. Either reduce polling rate, reduce register count, or split the bus.

### Modbus TCP

TCP overhead is dominated by network latency rather than serial framing. Same-subnet LAN: 1–5 ms round-trip. WAN over VPN: 50–500 ms; treat as serial-equivalent.

---

## F. Retry / backoff strategy

```iecst
VAR
    n_RetryCount : INT;
    n_MaxRetries : INT := 5;
    t_BackoffBase : TIME := T#100ms;
    t_BackoffCap  : TIME := T#10s;
    t_NextRetry  : TIME;
END_VAR

IF b_TransactionFailed THEN
    n_RetryCount := n_RetryCount + 1;
    IF n_RetryCount <= n_MaxRetries THEN
        (* exponential with cap *)
        t_NextRetry := MIN(t_BackoffCap, t_BackoffBase * SHL(1, n_RetryCount));
        (* schedule retry after t_NextRetry *)
    ELSE
        b_PermanentFailure := TRUE;
        b_DataStale := TRUE;
        (* surface to alarm handler *)
    END_IF
ELSIF b_TransactionSucceeded THEN
    n_RetryCount := 0;
END_IF
```

**Why exponential with cap:** linear backoff floods the bus on persistent failures; uncapped exponential takes minutes to recover after a brief outage. Cap at 10 s gives 5 retries spanning ~30 s before declaring permanent failure — a reasonable middle ground.

---

## G. Stale-data flag handshake

```iecst
VAR_OUTPUT
    regMap        : ST_VFD_RegMap;
    b_Connected   : BOOL;
    b_DataStale   : BOOL;
    t_DataAge     : TIME;
END_VAR

IF b_TransactionSucceeded THEN
    (* decode new values into regMap *)
    t_LastSuccess := DT_GET();
    b_DataStale := FALSE;
END_IF

t_DataAge := <DT_GET - t_LastSuccess>;
IF t_DataAge > t_StaleThreshold THEN
    b_DataStale := TRUE;
    (* hold last-good values in regMap; downstream consumers check b_DataStale *)
END_IF
```

**Why hold last-good:** zeroing the struct on comms loss propagates `0` to downstream consumers (PID setpoints, alarms). A held last-good with a stale flag lets consumers make their own decision.

---

## H. Common device quirks

| Family | Quirk | Mitigation |
| --- | --- | --- |
| Schneider Modicon | CDAB word order on 32-bit | Document; use `FUN_DecodeREAL_CDAB` |
| Schneider ATV320 VFD | Speed reference scaled 0–10000 = 0–100% | Scale in the register-map decode |
| Danfoss FC302 VFD | Parameter ID system overlays register addresses | Use the parameter-ID variant, not raw register |
| Carlo Gavazzi EM340 | 32-bit power values are signed in CDAB | Decode as DINT, then convert |
| Generic RTU temp controllers | Slave response time 100–200 ms | Increase poll period; do not chain multiple reads |
| HMI-as-Modbus-server | Some HMIs lose the connection on configuration reload | Aggressive reconnect with backoff |
| Old PLCs as Modbus slaves | Cannot handle simultaneous queries from two masters | Token / lock if two masters share the bus |

Pin device firmware versions in the integration; firmware updates have historically re-numbered registers without notice.

---

## I. RTU multi-drop sanity

- One master, many slaves. Slaves never speak unless asked.
- Inter-message gap: ≥3.5 character times (silence period) between messages.
- Termination resistors at both bus ends.
- Cable: shielded twisted pair, ≤1 km at 9600 baud.
- Polling collisions are silent — if two masters share the bus (rare; usually a misconfig), values read are unpredictable.

---

## J. TCP-specific notes

- **Connection timeout** ≠ **transaction timeout**. Set both. TCP's automatic retransmission can hold the scan for tens of seconds if only the transaction timeout is set.
- **Keep-alive**: enable. Without it, a dead-but-not-RST connection appears live until the next transaction.
- **TCP NoDelay (Nagle off)**: enable for sub-second transactions. Otherwise the OS coalesces small writes and adds tens of ms.
- **Server-side connection limit**: some devices accept 1–2 concurrent clients. If you need more, use a Modbus gateway.

---

## K. Generating the register map from CSV

For register counts > ~30, hand-edited maps drift. Define the map in a CSV / YAML file under version control and generate the ST struct + decode logic.

CSV columns: `name | address | type | wordorder | scale | offset | unit | access | poll_group | comment`.

The skill emits a Python or PowerShell script (sidecar) that walks the CSV and produces the `TYPE ST_*RegMap` declaration and the per-register `decode` lines. The struct is then injected via `mcp__codesys__set_pou_code`.

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — interface and determinism rules.
- `iec-diagnostics/references/diagnostic-patterns.md` §A Watchdog — comms watchdog.
- `iec-alarm-handler/references/isa-18-2-lifecycle.md` — comms-loss alarm surfacing.
- Modbus Application Protocol Specification V1.1b3 (https://modbus.org).
- Vendor manuals — always the authoritative source for register addresses, scaling, and word order.
