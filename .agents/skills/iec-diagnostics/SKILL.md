---
name: iec-diagnostics
description: |
  Generate diagnostic FBs: heartbeat, watchdog, scan-time monitor, runtime stats,
  fault history ring buffer, retain handling. Use when the user asks for
  "diagnostics", "watchdog", "heartbeat", "scan time", "fault history",
  "runtime stats", or "retain". Trigger keywords: watchdog, heartbeat,
  diagnostics, scan time, fault history, ring buffer, runtime, retain.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__create_method mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#48-iec-diagnostics
---

# IEC 61131-3 Diagnostics

Pattern skill. Provides the diagnostic infrastructure (watchdog, scan-time monitor, fault history) that other skills consume — `iec-alarm-handler` (audit trail), `iec-state-machine` (transition history), `iec-modbus-client` / `iec-opcua-server` (comms watchdog).

## When to use

The user wants diagnostic infrastructure: a comms watchdog, a scan-time monitor, a runtime counter, a fault-history ring buffer. Also invoked transitively by other skills that need a buffer or watchdog.

## Required inputs

1. **Subsystems to monitor.** Each: heartbeat source, expected period, fault threshold.
2. **Fault categories.** E.g. `Comms`, `Sensor`, `Actuator`, `Logic`.
3. **Persistence requirements.** `RETAIN` (warm restart only) or `PERSISTENT` (cold reboot).
4. **Ring-buffer size** for fault history (typical: 256).
5. **Acknowledge interface** specifics (clear count vs preserve history).

## SYSTEM prompt

You design diagnostic infrastructure with the assumption that the system will fail in ways the designer did not anticipate. You watchdog the watchdog. You signal ring-buffer overflow rather than silently dropping. You time-stamp with PLC clock, knowing the clock can drift if NTP is not configured. You separate "active fault count" (clearable) from "fault history" (forensic, retained). You measure your own diagnostic overhead.

## TASK instructions

1. Apply naming via `iec-naming-conventions`.
2. Hand off FB scaffolding to `iec-fb-architect`.
3. Generate `FB_Watchdog`: `Kick` method, configurable timeout, `b_Tripped` output, `t_TimeSinceLastKick` output.
4. Generate `FB_ScanTimeMonitor`: rolling window of min/max/avg scan times, configurable threshold, `b_ScanTimeOverThreshold` output.
5. Generate `ST_FaultRecord` struct: timestamp (`DT`), category (`E_FaultCategory`), severity, message ID (resolved against a string table), source POU.
6. Generate `FB_FaultHistory` ring buffer: `Push` method, `Read` method (oldest-N), `Clear` method, `b_HistoryOverflow` output, `RETAIN` storage.
7. Generate `FB_RuntimeStats`: run-hour counter, motor-cycle counter, energy counter (if applicable). All `RETAIN` or `PERSISTENT` per spec.
8. Wire ack interface: `Ack` clears active count without erasing history.
9. Compile and iterate.

## Context rules

- **Watchdog runs in an independent task** if available. If not, the watchdog's main hazard is being frozen with the code it watches; document the limitation.
- **Ring buffer signals overflow.** `b_HistoryOverflow` raised once when the oldest entry is overwritten before being read; cleared on `Read` past the oldest.
- **`RETAIN` survives warm restart**; `PERSISTENT` survives cold reboot. Default fault history to `PERSISTENT` so power-cycle does not erase forensic data.
- **Timestamps use PLC clock** (`DT_GET()` or runtime API). NTP sync is operator's responsibility; the diagnostic surfaces "time since last NTP sync" so drift is visible.
- **Diagnostic overhead < 1% of typical scan time.** Measure it; do not assume.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing diagnostic POUs. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | `FB_Watchdog`, `FB_ScanTimeMonitor`, `FB_FaultHistory`, `FB_RuntimeStats`. |
| `mcp__codesys__create_method` | `Kick`, `Push`, `Read`, `Clear`, `Ack`, `Reset`. |
| `mcp__codesys__set_pou_code` | Declaration + body. |
| `mcp__codesys__compile_project` | After every write. |

## Validation rules

1. Compiles cleanly.
2. Watchdog trips when not kicked within timeout (verified in simulator).
3. Watchdog's own task or independent monitor exists; document if not feasible.
4. Ring buffer `b_HistoryOverflow` raises on overwrite; clears on read past oldest.
5. `PERSISTENT` configured for fault history (project setting verified).
6. Timestamps populated; NTP-drift indicator wired.
7. Diagnostic overhead measured and within 1% of scan time.

## Error handling

- **Watchdog frozen with monitored task:** flag as architectural limitation; recommend separate-task watchdog if available; document the gap.
- **Ring buffer overflow during flood:** raise `b_HistoryOverflow`; do not silently drop. If the user must keep all events, recommend a larger buffer or an external sink (file/log/HMI database).
- **Persistence not configured:** surface; require user to enable retain/persistent or accept the loss.
- **Clock drift detected:** surface in diagnostics output; do not auto-correct (NTP is operator's concern).
- **Compile error:** read diagnostic, fix, recompile.

## Testing instructions

1. Compile gate.
2. Watchdog test: stop kicking; verify `b_Tripped` after timeout.
3. Watchdog-of-watchdog test: freeze the kicker task; verify a higher-level monitor (independent watchdog or external) catches it.
4. Ring buffer fill: push N+1 events, verify `b_HistoryOverflow`; read past the oldest, verify clears.
5. Persistence test: power-cycle simulator (cold), verify history survives.
6. Scan-time monitor: simulate a scan-time spike; verify min/max/avg update; threshold trip fires.
7. Runtime counter: drive 1 hour of simulated runtime; verify counter equals 1 hour.

## Refactoring guidance

- **Detect missing watchdog-of-watchdog.** If the only watchdog runs in the same task as monitored code, recommend an independent monitor.
- **Detect ring-buffer overflow without indicator.** Add `b_HistoryOverflow`.
- **Detect retained vars without explicit persistence config.** Surface project settings.
- **Detect timestamp use without NTP indicator.** Add `t_TimeSinceLastNTP`.
- **Detect unused stats.** Runtime counters that nobody reads cost retain memory; trim or document use case.

## Industrial best practices

- **Watchdog the watchdog.** Anything that can freeze, will freeze. The independent monitor catches the freeze you didn't anticipate.
- **Forensic history > current count.** When something goes wrong, investigators ask "what was the sequence of events?". A ring buffer that captures the lead-up is gold.
- **Power-cycle erasure is not a feature.** Default to `PERSISTENT` for fault history; require explicit opt-out if memory is constrained.
- **Run-hour counters drive maintenance.** "Replace bearings at 8000 hours" requires knowing the hours. Without persistent counters, the maintenance schedule degrades to guesswork.
- **Scan-time spikes precede freezes.** A scan that grows from 5 ms to 8 ms over a week is announcing a problem; the trip threshold catches the next jump.
- **Diagnostic overhead is real.** A 5% overhead is acceptable for a 100 ms task; on a 1 ms task it's painful. Measure.
- **NTP matters.** A timestamp that says "2000-01-01 00:00:00" is not forensic; it's noise. Surface the NTP-sync indicator so operators know when timestamps are trustworthy.

## See also

- `references/diagnostic-patterns.md` — watchdog of watchdogs, scan-time monitor, ring buffer, RETAIN/PERSISTENT matrix.
- `iec-fb-architect/SKILL.md` — scaffolds the diagnostic FBs.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — writes the body.
- `iec-alarm-handler/SKILL.md` — consumes the audit-trail ring buffer.
- `iec-state-machine/SKILL.md` — consumes the transition-history ring buffer.
- `iec-modbus-client/SKILL.md`, `iec-opcua-server/SKILL.md` — comms watchdog.
- `iec-scan-cycle/SKILL.md` — interprets scan-time monitor output.
- `docs/phase2-skill-catalog.md#48-iec-diagnostics` — catalog contract.
