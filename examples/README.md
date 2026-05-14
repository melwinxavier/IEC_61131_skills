# Examples — Production-ready IEC 61131-3 Templates

Compile-clean reference code, one folder per skill (where applicable). These are the deliverable of **Phase 3 §3** ("For each skill, generate at least one production-ready example").

## Status

| Skill | Example | Status |
|---|---|---|
| `iec-fb-architect` | `FB_PumpStarter.st` | ✅ template ready |
| `iec-state-machine` | `FB_TrafficLight.st` | ✅ template ready |
| `iec-pid-control` | `FB_PIDController.st` | ✅ template ready |
| `iec-alarm-handler` | `FB_Alarm_ISA18_2.st` | ✅ template ready |
| `iec-safety-interlock` | `FB_PressGuard.st` | ✅ template ready (advisory; see disclaimer) |
| `iec-diagnostics` | `FB_Watchdog.st` | ✅ template ready |
| `iec-st-generator` | (covered by `iec-st-generator/references/st-idioms.md`) | n/a |
| `iec-naming-conventions` | (covered by `iec-naming-conventions/references/conventions-table.md`) | n/a |
| `iec-ld-generator`, `iec-fbd-generator`, `iec-sfc-generator`, `iec-cfc-generator` | — | ⏸ deferred to Phase 4 (R18); per-skill `references/*.md` ship the patterns + R18 fallback |
| `iec-il-generator` | — | ⏸ legacy; on demand. `references/il-deprecation.md` ships the accumulator semantics and ST migration cheat sheet |
| `iec-modbus-client` | — | ⏸ requires CODESYS Modbus library + device for end-to-end; `references/modbus-endianness.md` ships the register-map template + retry/backoff |
| `iec-opcua-server` | — | ⏸ requires CODESYS OPC-UA addon + cert configuration; `references/opcua-security.md` ships the security ladder + namespace design |
| `iec-scan-cycle` | — | ⏸ analyzer skill; example is a before/after refactor — Phase 4. `references/scan-anti-patterns.md` ships the patterns |
| `iec-simulation-test` | — | ⏸ requires R11 resolution before runnable scenarios. `references/scenario-format.md` ships the YAML schema |

## How to use

1. Copy the `.st` file content into a CODESYS V3.5 SP22 project as a new POU body.
2. Add the matching declaration block (header comments specify what types and `VAR_*` blocks are expected).
3. Compile. Examples are tested for **syntactic validity** by hand; they have not been run through `mcp__codesys__compile_project` against a project yet (no project file exists in this repo at v0.1.0). Phase 4 will compile each example end-to-end.
4. Adapt naming, library references, and engineering units to your project.

## Conventions

- File extension `.st` for ST templates.
- Naming follows `iec-naming-conventions/references/conventions-table.md` (Hungarian-prefix variant).
- Each file carries a header comment with: skill, purpose, author/date, revision, invariants, and (where applicable) safety disclaimer.
- Determinism rules per `iec-fb-architect/references/fb-design-checklist.md` §C.

## Status caveat

These templates are **canonical patterns**, not turnkey solutions. They show the shape an `iec-fb-architect`-conforming FB takes. Use them as starting points; adapt to your specific I/O, library versions, and engineering units. All examples include `(* WHY: ... *)` comments where decisions are non-obvious — read those before adapting.
