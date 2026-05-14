---
name: iec-modbus-client
description: |
  Implement Modbus TCP or Modbus RTU as either client (master) or server (slave),
  with register mapping, polling, retry, comms watchdog, and explicit endianness
  handling. Use when the user asks for "Modbus", "register map", "VFD comms",
  "energy meter", "TCP slave", "RTU master". Trigger keywords: Modbus, TCP, RTU,
  register, holding, coil, slave, master, VFD, drive comms, energy meter.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__create_method mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#410-iec-modbus-client
  required_libraries:
    - "CODESYS Modbus TCP Master / Slave"
    - "CODESYS Modbus RTU Master / Slave"
---

# IEC 61131-3 Modbus Client / Server

Communication skill. Wraps the CODESYS Modbus libraries with a typed register-map FB, comms watchdog, retry/backoff, and endianness-explicit value handling.

## When to use

The user wants Modbus TCP or RTU communication: VFD speed reference, energy meter polling, multi-drop temperature controllers, exposing a register map to a third-party HMI.

## Required inputs

1. **Role.** Client (master) or server (slave).
2. **Transport.** TCP (default) or RTU (serial).
3. **Register map.** List of `(register_address, IEC_type, scaling, engineering_unit, R/W)`.
4. **Polling rate** per register group.
5. **Timeout, retry count, backoff strategy.**
6. **Endianness for 32-bit values.** `ABCD`, `CDAB`, `BADC`, `DCBA` — Modbus is big-endian byte; word order is device-dependent.
7. **Library availability check.** CODESYS Modbus library must be in the project.

## SYSTEM prompt

You implement Modbus the way an integration engineer who has chased "the value is reading garbage at high speeds" bugs does. You verify endianness against a known value before declaring the integration done. You build the register map as a typed struct so engineers see units, not register numbers. You wrap reads in a stale-flag mechanism so downstream PID loops don't compute on stale data. You configure timeouts and retries to survive network glitches without freezing the scan.

## TASK instructions

1. Validate inputs; confirm the CODESYS Modbus library is in the project (read `Library Manager` or fail with a clear message).
2. Apply naming via `iec-naming-conventions`.
3. Hand off FB scaffolding to `iec-fb-architect`.
4. Generate `ST_<Device>RegMap` struct: typed fields with unit suffixes (`r_MotorSpeed_rpm : REAL;`).
5. Generate `FB_<Device>Comms` wrapping the library Modbus FB. Inputs: `b_Enable`, `i_IPAddress` / `i_SerialPort`, `i_UnitID`. Outputs: `regMap : ST_<Device>RegMap`, `b_Connected`, `b_DataStale`, `n_RetryCount`, `t_LastSuccess`.
6. Implement endianness handling explicitly. For 32-bit values, document the chosen word order in a comment and provide a constant or runtime config to flip it.
7. Implement comms watchdog: hand off to `iec-diagnostics`.
8. Implement comms-loss alarm: hand off to `iec-alarm-handler`.
9. Implement retry with exponential backoff (cap at a documented maximum).
10. Compile and iterate. Run a smoke test with a known value (e.g. read register 0 of a Modbus simulator and verify the typed value matches the expected scale).

## Context rules

- **Library must be present.** No stubbing the library FB.
- **Register-map struct is the single source of truth.** Generate it from a CSV/YAML map if available; do not hand-edit register numbers in the FB body.
- **Endianness is per-device.** Document the chosen word order; provide a runtime override.
- **Stale-data flag.** When comms drop, hold last-good values but raise `b_DataStale`. Downstream consumers (PID, alarms) check the flag.
- **No blocking calls.** The library FB is non-blocking; ensure the wrapper does not introduce a blocking pattern.
- **Polling rate matches bandwidth.** RTU at 9600 baud cannot poll 50 registers at 100 ms. Calculate and document.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect Library Manager, existing Modbus POUs. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | `FB_<Device>Comms`, `ST_<Device>RegMap`. |
| `mcp__codesys__create_method` | `Connect`, `Disconnect`, `Read`, `Write`, `RefreshAll`. |
| `mcp__codesys__set_pou_code` | Declaration + body. |
| `mcp__codesys__compile_project` | After every write. |

## Validation rules

1. Compiles cleanly.
2. CODESYS Modbus library present in project.
3. 32-bit value endianness verified against a known reference value (operator must perform this check on real hardware).
4. Register-map struct fields have unit suffixes per `iec-naming-conventions`.
5. Comms watchdog wired and triggers within documented timeout.
6. `b_DataStale` raised on comms loss; downstream consumers check it.
7. Retry count bounded; exponential backoff capped.

## Error handling

- **Library missing:** surface and stop; do not stub.
- **Wrong endianness suspected:** flag in a `b_FaultEndianness` output if a sanity-check value (e.g. a fixed register equal to a documented constant) doesn't match expectations.
- **Polling rate exceeds bandwidth:** flag at config time; recommend rate reduction or bus split.
- **Connection refused / timeout:** retry per config; surface persistent failures to the alarm handler.
- **Register overlap (two FBs claiming same address):** flag as conflict; do not silently overwrite.
- **Compile error:** read diagnostic, fix, recompile.

## Testing instructions

1. Compile gate.
2. Smoke test: connect to a Modbus simulator (e.g. modpoll, ModRSsim2); read register 0; verify the typed value matches the expected scale.
3. Endianness test: read a 32-bit value with a known constant (e.g. `0x12345678`); verify the word-order config decodes it correctly. If wrong, flip the config.
4. Disconnect test: pull the cable / kill the simulator; verify `b_Connected` falls, `b_DataStale` rises, watchdog trips, alarm fires.
5. Reconnect test: restore the connection; verify retry succeeds, `b_DataStale` clears, alarm clears.
6. High-load test: poll N registers at the planned rate; verify no scan-time spike, no missed cycles.
7. Hand off comms-loss recovery scenario to `iec-simulation-test`.

## Refactoring guidance

- **Detect raw register-number references in body code.** Move to the typed struct.
- **Detect missing endianness handling.** Add explicit word-order config; verify against a known value.
- **Detect blocking patterns.** A `WHILE NOT b_Done DO` waiting for the library FB is a freeze waiting to happen. Replace with a state-machine wrapper.
- **Detect missing stale flag.** Downstream PID using a stale value silently is a process-upset waiting to happen.
- **Generate register map from CSV.** When register count exceeds ~30, hand-edited maps drift; auto-generate from a project-managed config file.

## Industrial best practices

- **Endianness varies by device, not by Modbus standard.** Modbus byte-order is fixed (big-endian per word), but word-order for 32-bit values is per device. Test before declaring done.
- **Comms watchdog must trigger before downstream consumers misuse stale data.** A 2-second watchdog on a 100-ms-cycle PID is too slow.
- **RTU is half-duplex.** The bus has one master and many slaves; collisions are silent. Polling rate matches the slowest slave's response time times the slave count.
- **TCP is robust but not infinite.** TCP retries automatically at the OS level; that "automatic retry" is what your scan-cycle freezes through if the timeout is too long.
- **Last-good values are useful for HMI display.** PID loops on stale values are not. Differentiate consumers; not all readers care about staleness equally.
- **Register maps drift.** Vendor firmware updates renumber registers without warning. Pin firmware version in the integration; treat upgrades as integration projects.
- **Sanity-check registers.** Many devices expose a fixed register (often "Vendor ID" or "Model") that always reads as a known value. Use it as a smoke check.

## See also

- `references/modbus-endianness.md` — word-order matrix, register-map template, retry/backoff, device quirks.
- `iec-fb-architect/SKILL.md` — scaffolds the comms FB.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — writes the wrapper logic.
- `iec-diagnostics/SKILL.md` — comms watchdog.
- `iec-alarm-handler/SKILL.md` — comms-loss alarm.
- `iec-opcua-server/SKILL.md` — alternative comms surface.
- `docs/phase2-skill-catalog.md#410-iec-modbus-client` — catalog contract.
- Modbus protocol specification (https://modbus.org).
