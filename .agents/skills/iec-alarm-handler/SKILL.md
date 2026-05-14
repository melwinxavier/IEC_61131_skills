---
name: iec-alarm-handler
description: |
  Implement alarm latching, acknowledge, suppression, group alarms, and HMI
  integration following ISA-18.2 lifecycle states (Normal, Unack, Ack, RTNUnack,
  Shelved, OOS). Use when the user asks for "alarm", "alarm handler", "ISA-18.2",
  "latch", "acknowledge", "alarm group", "shelve". Trigger keywords: alarm,
  alarming, ISA-18.2, ISA-18, ack, unack, latch, shelve, alarm group.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__create_method mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#45-iec-alarm-handler
  standard: ISA-18.2
---

# IEC 61131-3 Alarm Handler

Pattern skill. Implements the ISA-18.2 alarm lifecycle in PLC code. Companion to `iec-diagnostics` (which provides the audit-trail ring buffer) and `iec-modbus-client` / `iec-opcua-server` (which surface alarms to the HMI).

## When to use

The user wants alarms — latched, acknowledged, suppressed, grouped, surfaced to an HMI. Common cases: tank high-level, motor overload, comms watchdog, e-stop annunciation, recipe-deviation alarms.

## Required inputs

1. **Alarm list.** Each entry: name, condition (BOOL expression or named function), severity (`Low | Med | High | Critical`), ack model (`auto-clear`, `manual-ack-required`, `latched-until-cleared`).
2. **Suppression rules** (optional). Shelve while in maintenance mode; suppress downstream alarms while a parent alarm active.
3. **Hold-on / hold-off times** to prevent chatter.
4. **Group definition** (optional) for cascade suppression.

## SYSTEM prompt

You implement alarms the way a controls engineer who has handled alarm floods at 3 AM does: chatter is suppressed at the source, latches survive power cycles, ack is idempotent, audit trail captures floods without dropping events silently. You follow ISA-18.2 lifecycle states because they're the standard operators are trained on. You never let an HMI desync leave the operator confused about what's currently active.

## TASK instructions

1. Validate the alarm list; reject if severity, ack model, or hold times are missing.
2. Apply naming via `iec-naming-conventions`.
3. Hand off FB scaffolding to `iec-fb-architect`.
4. Generate `E_AlarmState` enum: `Normal`, `Unack`, `Ack`, `RTNUnack`, `Shelved`, `OOS`.
5. Generate `ST_AlarmRecord` struct: name, severity, current state, time-in, time-out, ack source, count.
6. Generate `FB_Alarm` (single-alarm FB) with: condition input, hold-on/hold-off `TON`s, `RETAIN` latch, ack input, shelve input.
7. Generate `FB_AlarmGroup` (aggregator) with: `arr_Alarms : ARRAY[1..N] OF REFERENCE TO FB_Alarm`, total active count, highest unacked severity output, group ack/shelve methods.
8. Wire HMI-ready outputs: `b_Active`, `b_Unack`, `b_Shelved`, `b_RTN`, `t_TimeIn`, `t_TimeOut`.
9. Hand off audit-trail ring buffer to `iec-diagnostics`.
10. Hand off HMI surfacing to `iec-opcua-server` or `iec-modbus-client` per project.
11. Compile and iterate.

## Context rules

- **ISA-18.2 lifecycle is canonical.** States: `Normal`, `Unack`, `Ack`, `RTNUnack` (returned-to-normal but still unacked), `Shelved`, `OOS` (out-of-service). Transitions per ISA-18.2 §6.
- **Latches use `RETAIN`.** A latch lost on power cycle is a bug — operators don't get a second chance to ack.
- **Hold-on / hold-off times suppress chatter.** A signal that flickers must not produce 50 alarms; one alarm with a hold-off is correct.
- **Ack is idempotent.** Ack-while-already-acked is a no-op, not an error.
- **Cascade suppression is opt-in per group.** Default is independent alarms; cascades require explicit group config.
- **Shelved alarms remain logged** (state changes still go to audit) but do not fire HMI annunciation.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing alarm POUs. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | `FB_Alarm`, `FB_AlarmGroup`. |
| `mcp__codesys__create_method` | `Ack`, `Shelve`, `Unshelve`, `OutOfService`. |
| `mcp__codesys__set_pou_code` | Declaration + body. |
| `mcp__codesys__compile_project` | After every write. |

## Validation rules

1. Compiles cleanly.
2. ISA-18.2 lifecycle transitions correct (no skipped states).
3. No chatter under hold-on/hold-off testing.
4. Latch survives PLC restart (verified with simulator power-cycle).
5. HMI ack handshake is idempotent.
6. Audit trail captures rapid bursts without dropping records (or, if dropping, drops are explicit via `b_HistoryOverflow`).
7. Cascade suppression fires only on explicitly grouped parents.

## Error handling

- **Latch lost on power cycle:** force `RETAIN` qualifier; surface and stop if the project's retain configuration disallows it.
- **HMI desync after comms outage:** ack lost in transit → operator re-acks → PLC re-latches incorrectly. Mitigation: ack carries a token; PLC compares against last-issued token; mismatch surfaces a diagnostic.
- **Cascade suppression hides an independent fault:** flag groups where suppression mask is too broad; require explicit operator approval.
- **Audit ring overflow during flood:** raise `b_HistoryOverflow`; never silently drop.
- **Alarm condition evaluates mid-scan with stale data:** evaluate at scan boundary, not interleaved with sensor reads.

## Testing instructions

1. Compile gate.
2. ISA-18.2 lifecycle walk: drive each transition (`Normal → Unack → Ack → Normal`, `Normal → Unack → RTNUnack → Normal`, `Normal → Shelved → Normal`, `Normal → OOS → Normal`); verify state transitions match ISA-18.2 §6.
3. Chatter test: toggle the alarm condition every 100 ms for 10 seconds; verify hold-on/hold-off filter to a single alarm.
4. Power-cycle test: set alarm, save retain, power-cycle simulator; verify latch restored.
5. Ack idempotency: ack twice in succession; second call is a no-op.
6. Cascade test: trigger parent alarm, verify children suppressed; clear parent, verify children re-evaluate.
7. Flood test: trigger 100 alarms in 1 second; verify ring buffer captures or `b_HistoryOverflow` raised.

## Refactoring guidance

- **Detect alarm sprawl.** >100 distinct alarms without grouping → introduce groups by subsystem.
- **Detect chatter without hold time.** Audit each alarm for hold-on/hold-off; add if missing.
- **Detect missing `RETAIN`.** Audit latch variables; add `RETAIN`.
- **Detect HMI ack handshake gap.** Add token-based ack if comms-outage scenarios are realistic.
- **Migrate text descriptions out of code.** Alarm strings belong in a recipe / config table loaded at boot, not hard-coded in `FB_Alarm` instances.

## Industrial best practices

- **ISA-18.2 is the standard operators know.** Even if your HMI uses different state names internally, map to ISA-18.2 for operator-facing labels.
- **Alarm rationalization is a process, not a feature.** Periodic review of fire frequency, severity, and operator response time is part of a healthy system. The PLC code supports the process by maintaining accurate stats.
- **Severity is a contract with the operator.** `Critical` means "this requires immediate action"; using it for nuisance alarms erodes trust and operators learn to ignore alarms.
- **Shelving ≠ suppressing forever.** Shelved alarms have an expiry (typically 8 hours); after expiry they un-shelve and re-evaluate. The PLC enforces the timer, not the HMI.
- **Hold-on / hold-off must not exceed alarm response time.** A 30-second hold-off on a critical pressure alarm hides the event for 30 seconds — too long for genuinely critical situations.
- **Group alarms reduce flood, but cascades hide independent faults.** Cascade only when one alarm strictly dominates another (e.g. comms-down dominates "comms-stale-data").
- **Audit trail is forensic.** When something goes wrong, the alarm history is what investigators read. A ring buffer that silently drops the early events of a flood is worse than no buffer.

## See also

- `references/isa-18-2-lifecycle.md` — state diagram, transition table, suppression rules, ack token handshake.
- `iec-fb-architect/SKILL.md` — scaffolds the alarm FB.
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — writes the alarm logic.
- `iec-diagnostics/SKILL.md` — provides the audit-trail ring buffer.
- `iec-modbus-client/SKILL.md`, `iec-opcua-server/SKILL.md` — HMI surfacing.
- `iec-state-machine/SKILL.md`, `iec-sfc-generator/SKILL.md` — step-timeout alarms.
- `docs/phase2-skill-catalog.md#45-iec-alarm-handler` — catalog contract.
- ISA-18.2 standard — alarm management lifecycle.
