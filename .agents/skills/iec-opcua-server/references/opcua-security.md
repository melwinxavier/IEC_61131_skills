# OPC-UA Security and Namespace Reference

Reference material for `iec-opcua-server`. Security policies, certificate handling, namespace design, subscription lifecycle, and the rationale behind each "production-default" stance.

---

## A. Security policy ladder

| Policy | Encryption | Integrity | Production use |
| --- | --- | --- | --- |
| `None` | none | none | Dev only. Never production. |
| `Basic128Rsa15` | AES-128, RSA-1.5 | SHA-1 | Deprecated; weak. Avoid. |
| `Basic256` | AES-256, RSA-OAEP | SHA-1 | Deprecated; SHA-1 weak. Avoid. |
| `Basic256Sha256` | AES-256, RSA-OAEP | SHA-256 | **Default for production.** |
| `Aes128_Sha256_RsaOaep` | AES-128-GCM, RSA-OAEP | SHA-256 | Modern; acceptable. |
| `Aes256_Sha256_RsaPss` | AES-256-GCM, RSA-PSS | SHA-256 | Modern; preferred for new deployments. |

**Default policy emitted by this skill: `Basic256Sha256`.** Stronger policies (`Aes256_Sha256_RsaPss`) are emitted if the user explicitly requests "modern" or if the OPC-UA Server addon version supports them.

**`None` requires explicit acknowledgment.** The skill refuses to emit `None` for production-mode targets without a documented dev-mode flag.

---

## B. Endpoint authentication modes

| Mode | Strength | When to use |
| --- | --- | --- |
| Anonymous | None | Dev. Anonymous in production is a configuration smell. |
| Username/Password | Moderate (transport encrypts the password) | Common; sufficient when paired with `Basic256Sha256`. Rotate passwords periodically. |
| X.509 Certificate | Strong | Preferred for unattended service-to-service connections (SCADA, MES). |

**Production default emitted by this skill:** Certificate-based for service accounts; username/password for human-readable HMI sessions; anonymous disabled.

Surface the configuration steps that fall outside MCP tool scope (creating user accounts, importing certs) explicitly to the operator.

---

## C. Certificate lifecycle

```
generate  →  install (server)  →  install (client trust list)
                                              ↓
                                          renew (before expiry)
                                              ↓
                                          revoke (on compromise / decommission)
```

- **Generation.** CODESYS auto-generates a self-signed cert on first boot. For production, replace with a CA-signed cert (internal PKI or vendor-issued).
- **Trust list.** Server keeps a trust list of authorized client certs. Client keeps a trust list of authorized server certs. Mutual trust required for a connection.
- **Renewal.** Default cert lifetime is 365 days. Production should track expiry and renew with at least 30 days margin. Surface `t_TimeUntilCertExpiry` as a diagnostic output; alarm if below threshold.
- **Persistence.** Certs survive cold reboot only if stored in the runtime's persistent cert store (CODESYS: `<RuntimeDir>/PlcLogic/Certificates/`). Verify the project's retain/persistent configuration.

---

## D. Namespace organization

**Anti-pattern (flat):**

```
ns=2;s=AlarmCount
ns=2;s=AlarmHighest
ns=2;s=Setpoint
ns=2;s=PV
ns=2;s=Output
ns=2;s=StateBatch1
ns=2;s=StateBatch2
...
```

500 symbols sorted alphabetically. SCADA dashboards configured against this break every time a symbol is renamed.

**Production-ready (hierarchical):**

```
ns=2;s=Plant/Line3/PLC1/Production/CurrentBatch
ns=2;s=Plant/Line3/PLC1/Production/BatchCount_Today
ns=2;s=Plant/Line3/PLC1/Loops/TempLoop/SP
ns=2;s=Plant/Line3/PLC1/Loops/TempLoop/PV
ns=2;s=Plant/Line3/PLC1/Loops/TempLoop/Out
ns=2;s=Plant/Line3/PLC1/Alarms/Active_Count
ns=2;s=Plant/Line3/PLC1/Alarms/HighestUnack_Severity
ns=2;s=Plant/Line3/PLC1/Diagnostics/ScanTime_LastMs
```

**Why hierarchical:**
- SCADA developers configure dashboards by browsing the hierarchy, not by reading an alphabetical list of 500 symbols.
- Functional grouping reflects the plant model; aligns with ISA-95.
- Renaming a leaf affects only the leaf's consumers, not the whole tree.

Namespace URI is project-unique: `urn:<company>:<site>:<line>:<plc>`. Increment a version segment (`urn:acme:plant1:line3:plc1:v2`) on breaking changes — never silently rename the namespace.

---

## E. Subscription parameters

| Parameter | Meaning | Typical value |
| --- | --- | --- |
| `PublishingInterval` | Server batches updates and sends at this rate | 100–500 ms for HMI; 1–10 s for trending |
| `SamplingInterval` (per monitored item) | Server samples the source variable | Equal to publishing interval or faster |
| `QueueSize` | Server buffers this many samples per item before dropping | 10–100; depends on burst tolerance |
| `Deadband` | Server only sends updates when value changes by ≥ deadband | 0.5% for trending; 0 for state changes |
| `DiscardOldest` | When queue full, drop oldest (TRUE) or newest (FALSE) | TRUE — keep latest for HMI display |

**Server-load arithmetic:**

```
LoadPerSec ≈ MonitoredItemCount * (1000 / PublishingInterval_ms)
```

For 500 items at 100 ms publishing: 5000 updates/s. CODESYS-typical PLC capacity: a few thousand updates/s; check platform spec. Reduce by:
- Increasing `PublishingInterval` (most effective).
- Applying `Deadband` to analog values (cuts traffic dramatically for slowly-changing signals).
- Reducing `MonitoredItemCount` — expose only what HMI actually displays.

---

## F. Subscription status handling

OPC-UA delivers samples with status codes. A `Good` status means the value is fresh. Other statuses carry information:

| StatusCode | Meaning | Client action |
| --- | --- | --- |
| `Good` | Value is current. | Use it. |
| `GoodLocalOverride` | Value is overridden locally (e.g. by operator). | Use it; note the override. |
| `UncertainSubNormal` | Value within range but instrument suspected. | Display with caution; do not feed PID. |
| `BadCommunicationError` | Server cannot read the source. | Treat as stale; hold last-good with stale flag. |
| `BadDeviceFailure` | Source device broken. | Treat as stale; alarm. |
| `BadSensorFailure` | Sensor broken. | Same as above. |

```iecst
IF e_StatusCode = E_StatusCode.Good OR e_StatusCode = E_StatusCode.GoodLocalOverride THEN
    r_PV := r_SubscribedValue;
    b_DataStale := FALSE;
ELSIF e_StatusCode = E_StatusCode.UncertainSubNormal THEN
    r_PV := r_SubscribedValue;
    b_DataUncertain := TRUE;
    (* PID consumers must check b_DataUncertain *)
ELSE
    (* Bad codes: hold last-good *)
    b_DataStale := TRUE;
END_IF
```

**Why differentiate Uncertain from Bad:** an `Uncertain` value is still in-range and may be useful for HMI display, but feeding it into a PID can cause windup as the loop fights a wrong measurement. Loop logic must check the flag.

---

## G. Reconnect strategy

OPC-UA subscriptions are stateful and die with the connection. After a reconnect, the client must re-create the subscription. Wrap behind a state machine so downstream consumers see "transparent" reconnection:

```
Disconnected → Connecting → ConnectedNoSub → SubCreating → SubActive
       ↑___________________________________________________|
            (on transport error or session timeout)
```

- Session keep-alive interval: 10–30 s. PLC sends a keep-alive ping; if no response within the limit, the session is dead and a new one is needed.
- Subscription republish: if a publish response is missed, the client requests a republish to fill the gap. Configure the server's publish queue large enough to allow this.

---

## H. Browse / Read / Write access control

| Role | Browse | Read | Write |
| --- | --- | --- | --- |
| SCADA developer | Yes | Yes | Limited (config nodes only) |
| HMI runtime | No | Yes | Yes (operator-controlled setpoints) |
| MES service account | No | Yes (recipe data) | Yes (recipe targets) |
| Engineering | Yes | Yes | Yes |
| Auditor | Yes (full) | Yes (read-only) | No |

**Default emitted by this skill:** `Browse` only for engineering and auditor roles; `Read` for everyone else; `Write` granted explicitly per node.

---

## I. CODESYS-specific configuration

CODESYS exposes OPC-UA via the **Symbol Configuration** object. Operator steps that fall outside the MCP tool scope:

1. Add the OPC-UA Server addon to the project (Device → Add Object → OPC UA Server).
2. Symbol Configuration → check the symbols to expose. Group by functional area.
3. Set access rights per symbol (Browse, Read, Write).
4. Configure the endpoint: Communication Settings → OPC-UA. Set security policy, authentication, and namespace URI.
5. Install certs: copy CA-signed cert + private key to `<RuntimeDir>/PlcLogic/Certificates/`.
6. Restart the runtime so the new configuration takes effect.

The skill surfaces these steps explicitly when MCP cannot perform them directly.

---

## J. Common smells and fixes

| Smell | Diagnosis | Fix |
| --- | --- | --- |
| Anonymous endpoint in production | Default not changed from dev | Switch to certificate or username/password |
| `None` policy in production | Dev configuration leaked | Enforce `Basic256Sha256` minimum |
| Certs lost after cold reboot | `PERSISTENT` retain not configured | Move certs to `PERSISTENT` store; verify project setting |
| Stale value treated as fresh | Subscription status not checked | Wrap subscription in a status-aware decoder |
| Reconnect loops every 5 s | Session keep-alive too aggressive | Increase keep-alive; add backoff on reconnect |
| Server load > platform spec | Too many items × too fast publishing | Apply deadband; increase publishing interval; reduce item count |
| Browse access for HMI runtime | Over-permissive default | Restrict; HMI rarely needs Browse |
| Flat namespace | Symbols sorted alphabetically | Reorganize hierarchically |

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — interface and determinism rules.
- `iec-diagnostics/references/diagnostic-patterns.md` §A Watchdog — comms watchdog.
- `iec-alarm-handler/references/isa-18-2-lifecycle.md` — surface comms alarms.
- OPC Foundation. *OPC Unified Architecture — Part 2: Security Model* (https://opcfoundation.org).
- OPC Foundation. *OPC UA Profiles* — authoritative security-policy catalog.
- CODESYS Online Help — OPC-UA Server addon configuration.
