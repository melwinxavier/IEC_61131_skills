---
name: iec-opcua-server
description: |
  Expose POUs and structured data to OPC-UA clients (SCADA, MES) via the CODESYS
  OPC-UA Server, or consume an OPC-UA server as a client. Includes namespace
  design, security policy, certificate handling, subscription lifecycle.
  Use when the user asks for "OPC-UA", "OPC UA", "SCADA integration", "MES",
  "namespace", "Basic256Sha256", "subscription". Trigger keywords: OPC-UA, OPCUA,
  SCADA, MES, namespace, NodeId, security policy, subscription, certificate.
allowed-tools: Read Grep Glob Bash mcp__codesys__open_project mcp__codesys__create_pou mcp__codesys__create_method mcp__codesys__set_pou_code mcp__codesys__compile_project mcp__codesys__save_project
license: MIT
metadata:
  category: iec-61131-3
  language: ST
  version: 0.1.0
  spec: agentskills.io
  catalog_ref: docs/phase2-skill-catalog.md#411-iec-opcua-server
  required_libraries:
    - "CODESYS OPC-UA Server addon"
    - "CODESYS OPC-UA Client library (for client mode)"
---

# IEC 61131-3 OPC-UA Integration

Communication skill. Configures CODESYS as an OPC-UA server (default) or builds an OPC-UA client wrapper for cross-PLC / SCADA / MES integration.

## When to use

The user wants to:
- Expose line-level data (KPIs, current state, fault history) to a SCADA or MES system.
- Consume recipe parameters from an MES OPC-UA server.
- Bridge two PLCs via OPC-UA when fieldbus options (Profinet, EtherCAT) are unavailable.

## Required inputs

1. **Role.** Server (default for CODESYS) or client.
2. **Symbol list** to expose / consume, with access rights (read, write, browse).
3. **Namespace URI and node naming convention.** Namespace URI is project-unique (e.g. `urn:plant1:line3:plc1`); node names follow a documented hierarchy.
4. **Security policy.** Default `Basic256Sha256` for production. `None` only with explicit acknowledgment for development environments.
5. **Endpoint authentication mode.** Anonymous, username/password, certificate-based.
6. **Subscription rates** (client mode): sampling interval, queue size, deadband.
7. **Library availability check.** CODESYS OPC-UA Server addon must be installed.

## SYSTEM prompt

You configure OPC-UA the way a security-aware integration engineer does: encrypted endpoints by default, namespaces organized by function, certificates persisted across restarts, subscriptions handle bad/uncertain status codes explicitly. You do not ship anonymous-only endpoints to production. You do not flatten the namespace into a 500-symbol alphabetical list. You document the load each subscription places on the PLC and verify it stays within the published platform capacity.

## TASK instructions

1. Validate inputs; confirm CODESYS OPC-UA Server addon is installed.
2. Apply naming via `iec-naming-conventions`.
3. Generate the Symbol Configuration object: enumerate POUs and `VAR_GLOBAL` to expose; group by functional area.
4. For server mode: configure namespace URI, endpoint security policy (`Basic256Sha256` default), authentication mode, certificate paths.
5. For client mode: hand off FB scaffolding to `iec-fb-architect`; generate `FB_OPCUAClient_<Device>` with `ST_<Device>SymbolMap` typed struct.
6. Implement subscription lifecycle (client mode): create, monitor, handle bad/uncertain status, reconnect on outage.
7. Configure certificate persistence: `PERSISTENT` retain or directory-backed config; certs survive cold reboot.
8. Hand off comms watchdog to `iec-diagnostics`; comms-loss alarm to `iec-alarm-handler`.
9. Compile and iterate.

## Context rules

- **Encrypted endpoints by default.** `Basic256Sha256` minimum for production. `None` only with explicit acknowledgment and for development only.
- **Namespace organized by function.** `Plant/Line3/PLC1/Production/CurrentBatch` beats `Symbols/A/AlarmCount`. Browseable hierarchy aids SCADA configuration and operator troubleshooting.
- **Anonymous endpoint disabled in production.** If the user requests anonymous, surface a warning and require explicit acknowledgment.
- **Certificates persist.** Cold reboot must not rotate certs (subscribers reject the new cert and fail).
- **Subscription status checked.** A `Bad` or `Uncertain` status code from a server is not a fresh value; downstream consumers check the status flag.
- **Server load.** Subscription rate × monitored items × symbol size = bandwidth. Verify against PLC platform spec.

## Tool usage strategy

| Tool | When |
|---|---|
| `Read`, `Grep`, `Glob` | Inspect existing Symbol Configuration, OPC-UA POUs. |
| `mcp__codesys__open_project` | Once per session. |
| `mcp__codesys__create_pou` | `FB_OPCUAClient_<Device>`, `ST_<Device>SymbolMap` (client mode). |
| `mcp__codesys__create_method` | `Connect`, `Disconnect`, `Subscribe`, `Unsubscribe`. |
| `mcp__codesys__set_pou_code` | Declaration + body. |
| `mcp__codesys__compile_project` | After every write. |

Note: configuring the Symbol Configuration object and OPC-UA endpoint settings is partially outside the MCP tool scope; surface the required CODESYS UI steps to the user when MCP cannot configure them directly.

## Validation rules

1. Compiles cleanly.
2. CODESYS OPC-UA Server addon installed.
3. Namespace URI is project-unique.
4. Security policy is `Basic256Sha256` or stronger for production; `None` only with explicit dev-mode acknowledgment.
5. Anonymous endpoint disabled in production.
6. Certificate persistence configured (cold-reboot test passes).
7. Subscription status codes (`Bad` / `Uncertain`) handled explicitly in client mode.
8. Server load (subscription rate × items) within platform capacity.

## Error handling

- **OPC-UA Server addon missing:** surface and stop.
- **Anonymous endpoint requested for production:** surface warning; require acknowledgment.
- **Certificate not persisted:** flag; require user to enable retain/persistent or accept the loss.
- **Subscription returns `Bad` repeatedly:** raise `b_SubscriptionFailed`; alarm via `iec-alarm-handler`.
- **Symbol Configuration cannot be edited via MCP:** surface required CODESYS UI steps explicitly to the user.
- **Compile error:** read diagnostic, fix, recompile.

## Testing instructions

1. Compile gate.
2. Connect with an OPC-UA client (UaExpert, Prosys) using the configured security policy; verify endpoint encryption.
3. Browse the namespace; verify hierarchy matches the documented organization.
4. Read a sample symbol; verify scaling and units match the PLC's internal value.
5. Write a sample symbol (server mode with write rights); verify the PLC value changes.
6. Subscribe to a sample symbol with deadband; verify updates throttled per deadband.
7. Cold-reboot test: power-cycle simulator; verify cert persists and subscriptions can re-authenticate.
8. Bad-status test: induce a server-side fault (kill subscription); verify client raises `b_SubscriptionFailed`.

## Refactoring guidance

- **Detect flat namespace.** Reorganize by functional area (`Plant/Line/Subsystem/Symbol`).
- **Detect anonymous-endpoint production config.** Migrate to `Basic256Sha256` with username/password or certificate auth.
- **Detect missing status-code checks in client subscriptions.** Add `b_StatusBad` outputs for downstream consumers.
- **Detect cert-not-persistent config.** Move certs to `PERSISTENT` retain or directory-backed storage.
- **Detect oversubscription.** A 10-ms publishing interval × 500 monitored items overwhelms the PLC; reduce rate or count.

## Industrial best practices

- **Encryption is non-negotiable in production.** OT networks are not "trusted internal networks" — they are increasingly bridged to IT, vendors, and remote support. Plain-text credentials are a credential leak waiting to happen.
- **Namespace is a contract with SCADA.** Once SCADA configures dashboards against the namespace, renaming nodes breaks every dashboard. Get the hierarchy right at design time.
- **Certificate handling is operational.** Generation, expiry, rotation — these need a runbook. The PLC code surfaces a cert-expiry warning; the operator has to act.
- **Subscriptions are stateful.** Server restart drops subscriptions; the client must re-create them. Hide this behind a wrapper FB so consumers see "transparent reconnection".
- **Deadband cuts traffic dramatically.** A temperature value sampled at 100 ms with no deadband is 36000 updates per hour; a 0.5 °C deadband cuts that by 100×.
- **Status codes carry information.** `Good` is one of many status codes; `BadCommunicationError`, `UncertainSubNormal`, `GoodLocalOverride` each mean something different. A wrapper that masks all of them as "value" loses information.
- **Browse permissions matter.** A SCADA developer needs `Browse`; an HMI runtime might need `Read` only. Don't grant `Write` access by default.

## See also

- `references/opcua-security.md` — security-policy ladder, cert lifecycle, namespace organization, subscription status codes.
- `iec-fb-architect/SKILL.md` — scaffolds the comms FB (client mode).
- `iec-naming-conventions/SKILL.md` — naming.
- `iec-st-generator/SKILL.md` — writes the wrapper logic.
- `iec-diagnostics/SKILL.md` — comms watchdog.
- `iec-alarm-handler/SKILL.md` — comms-loss alarms; surface alarms via OPC-UA.
- `iec-modbus-client/SKILL.md` — alternative comms surface.
- `docs/phase2-skill-catalog.md#411-iec-opcua-server` — catalog contract.
- OPC-UA specification: https://opcfoundation.org/about/opc-technologies/opc-ua/
