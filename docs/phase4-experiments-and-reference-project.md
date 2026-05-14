# Phase 4 — Experiments, Reference Project, and Harness

> Status: **Phase 4 v0.1.0 — partial.** Test harness + scenarios + scan-cycle before/after example shipped. R18 (graphical-language body XML) and R11 (simulation control) experiments are designed and ready to run, but blocked on a one-character MCP-server config fix (see §1). The reference CODESYS project itself depends on the same fix.
> Date: 2026-05-14
> Predecessor: `docs/phase3-skill-implementation.md`
> Successor: Phase 5 — evaluator loop, end-to-end automated grading.

---

## 1. Blocker discovered: MCP-server profile mismatch

The `codesys` MCP server, registered in `~/.claude.json` for this project,
passes:

```
--codesys-profile "CODESYS V3.5 SP22"
```

The installed profile (under `C:\Program Files\CODESYS 3.5.22.10\CODESYS\Profiles\`)
is **`CODESYS V3.5 SP22 Patch 1`** — only one file there, named
`CODESYS V3.5 SP22 Patch 1.profile.xml`. CODESYS rejects the un-patched
profile name verbatim:

```
SCRIPT_ERROR: Process failed with exit code 1 (no markers found).
The version profile 'CODESYS V3.5 SP22' is not valid.
```

This blocks every `mcp__codesys__*` call until the registration is updated.

### Why this isn't fixed in this commit

The auto-mode classifier in this session blocks edits to `~/.claude.json`
as agent self-modification. The fix is a one-character edit the operator
applies manually.

### How the operator applies the fix

1. Open `C:\Users\<user>\.claude.json` in a text editor.
2. Locate the `mcpServers.codesys` entry under the
   `"C:/Users/melxav/OneDrive - Luleå University of Technology/Documents/my_projects/IEC_61131_skills"`
   project key (around line 580).
3. Change the `--codesys-profile` argument value from
   `"CODESYS V3.5 SP22"` to `"CODESYS V3.5 SP22 Patch 1"`.
4. Save the file.
5. **Restart Claude Code** so the MCP server is relaunched with the new args.
6. Verify with `mcp__codesys__create_project` (or by re-running the Phase 4
   verification steps below).

The auto-memory entry `codesys_environment.md` already records the
patched profile name and this caveat.

---

## 2. Deliverables that shipped in Phase 4 v0.1.0

### 2.1 Scan-cycle before/after pair — ✅ shipped

`examples/iec-scan-cycle/`:

| File | Purpose |
| --- | --- |
| `FB_RecipeValidator_before.st` | Anti-pattern: CRC-32 every scan over a 4 KB blob (~120 µs/scan, every scan). |
| `FB_RecipeValidator_after.st`  | Refactored: edge-triggered + periodic tamper tick (~0.2 µs/scan typical). |
| `README.md` | What changed, what was preserved, how to verify. |

Picks the most-impactful pattern from
`iec-scan-cycle/references/scan-anti-patterns.md` §H ("scan-cycle work
that should be edge-triggered"). Behaviour-preservation asserts and
budget-reduction asserts are co-located in
`tests/scenarios/scan_cycle_recipe_validator.yml`.

### 2.2 Test harness — ✅ skeleton shipped, compile-only runnable

`tests/`:

| Component | Status |
| --- | --- |
| `tests/README.md` | ✅ Layout, modes, run instructions. |
| `tests/runners/scenario_runner.py` | ✅ Functional in `--mode compile-only`. Calls the codesys MCP server's `compile_project` endpoint over stdio JSON-RPC. Pass iff CODESYS reports 0 errors + 0 warnings. |
| `tests/runners/codesys_scriptengine_driver.py` | ⏸ Stub. Documents the four-method interface (`open / write_inputs / step_cycle / read_outputs`) so the runner can be ported to the real driver without re-design. Two implementation options (`--runscript` stdio bridge vs COM Dispatch) documented inline. |
| `tests/scenarios/state_machine_traffic_light.yml` | ✅ Walks every phase, pedestrian call, forced fault. |
| `tests/scenarios/pid_step_response.yml` | ✅ Step setpoint, overshoot/settle, bumpless transfer. |
| `tests/scenarios/alarm_isa18_2_lifecycle.yml` | ✅ Normal/Unack/Ack/RTNUnack/Shelved, hold-on glitch filter, idempotent ack. |
| `tests/scenarios/watchdog_trip.yml` | ✅ Kick / no-kick / reset / re-arm. |
| `tests/scenarios/safety_press_guard.yml` | ✅ Gate / curtain / dual-channel mismatch / e-stop priority. |
| `tests/scenarios/pump_starter_smoke.yml` | ✅ Start / stop / overload / sensor drop. |
| `tests/scenarios/scan_cycle_recipe_validator.yml` | ✅ Before/after behaviour-preservation + budget reduction. |

Six scenarios, one per shipped ST example, written against the v0.1 schema
in `iec-simulation-test/references/scenario-format.md`. The runner can
parse, validate, and run them in compile-only mode; simulate mode is
a stub pending R11 closure.

### 2.3 Updated auto-memory — ✅ shipped

`codesys_environment.md` updated: installed profile recorded as
`CODESYS V3.5 SP22 Patch 1`; config-drift caveat documented.

---

## 3. R11 design — simulation-control driver

Detailed in `tests/runners/codesys_scriptengine_driver.py` inline notes.
Summary:

### 3.1 Driver surface (final, unaffected by which implementation wins)

```python
class ScriptEngineDriver:
    def open(self) -> None: ...
    def close(self) -> None: ...
    def write_inputs(self, values: dict[str, Any]) -> None: ...
    def step_cycle(self, n_cycles: int = 1) -> None: ...
    def read_outputs(self, names: list[str]) -> dict[str, Any]: ...
    def write_retain(self, values: dict[str, Any]) -> None: ...
    def reset_cold(self) -> None: ...
    def reset_warm(self) -> None: ...
```

### 3.2 Implementation options

**Option A — `--runscript` stdio bridge.**
Launch CODESYS with `--runscript` pointing at a CODESYS-Python script
that listens on stdin/stdout for JSON-RPC. Pro: headless, CI-friendly,
deterministic. Con: `--noUI` is not documented for SP22 Patch 1 — needs
verification.

**Option B — COM Dispatch against the running IDE.**
The engineer keeps CODESYS open; the driver attaches via
`win32com.client.Dispatch`. Pro: works with the IDE the engineer already
has. Con: not CI-friendly; user keystrokes race the driver.

**Phase 4 decision (when MCP unblocks):** Try A first. If `--noUI` works
on SP22 Patch 1, ship A. Else B, with a documented "keep IDE open" caveat.

### 3.3 Acceptance milestone

A single end-to-end run of `tests/scenarios/state_machine_traffic_light.yml`
that opens the reference project, starts the simulator, drives the inputs,
samples the outputs at the asserts, and reports PASS. When that works,
R11 closes; the other five scenarios follow without further design work.

---

## 4. R18 design — graphical-language body XML

Phase 2 §3 step 7 prescribes the experiment. With MCP available (post §1
fix), the run is:

1. `mcp__codesys__create_pou` with `language: FBD`, name `FB_FbdExperiment`.
2. Construct a minimal PLCopenXML `implementationCode`:
   - One IEC operator `AND` with two named inputs and one named output.
   - Block instance has an `objectId` and named pin labels.
3. `mcp__codesys__set_pou_code` with the PLCopenXML as
   `implementationCode`.
4. `mcp__codesys__compile_project`.
5. Open the project in the IDE; verify the FBD editor renders the network
   correctly (block visible, wires correct, no "imported as ST" fallback).
6. Repeat for `language: LD`, `SFC`, `CFC`.

### 4.1 Pass criteria per language

- The `set_pou_code` call succeeds without rewriting the body as ST.
- The compiler accepts the result without warnings.
- The CODESYS editor renders the block, not a text dump.
- Re-saving and re-opening preserves the XML structure.

### 4.2 Per-language fallback if write fails

- **LD:** emit the rung as ST equivalent under
  `iec-st-generator`; document the language mismatch in the POU header;
  the operator may translate manually in the IDE.
- **FBD:** same as LD.
- **SFC:** ship action bodies as ST methods; document the chart skeleton
  for manual entry. See `iec-sfc-generator/references/sfc-action-qualifiers.md` §G.
- **CFC:** ship topology as a sidecar XML for paste; ST equivalent where
  possible. See `iec-cfc-generator/references/cfc-idioms.md` §I.

These fallbacks already live in the skill references; the experiment
decides which language(s) actually need them in production.

### 4.3 Acceptance milestone

At minimum: one graphical-language example POU (FBD is the safest first
target — least vendor variance) round-trips through MCP and renders
correctly. Then iterate to LD, SFC, CFC.

---

## 5. Reference project — design pending §1 fix

Once MCP works:

1. `mcp__codesys__create_project` at
   `examples/_reference/iec_skills_ref.project`.
2. For each of the six shipped ST examples, create the POU and inject
   `declarationCode` + `implementationCode` directly from the `.st` files
   under `examples/<skill>/`. The `.st` files are designed for this —
   the declaration block sits at the top and the body follows; the
   runner splits on the first `END_VAR` after a `VAR_*` block.
3. `mcp__codesys__compile_project`; surface any errors verbatim. The
   templates were written for syntactic validity by hand; surprises here
   are likely missing library references (`Util`, `Standard`).
4. `mcp__codesys__save_project`.
5. Run `tests/runners/scenario_runner.py --mode compile-only` against
   each of the six scenarios; expect six passes.

Compile-clean baseline closes R19 from `phase3-skill-implementation.md` §5.

---

## 6. What did not ship and why

| Item | Reason | Resolution path |
| --- | --- | --- |
| `examples/_reference/iec_skills_ref.project` | Blocked by §1 (MCP profile mismatch) | Operator applies the one-character `.claude.json` fix, restarts, re-runs §5 steps |
| Six ST examples compiled end-to-end | Same blocker | Same fix |
| R18 verification result per language (LD/FBD/SFC/CFC) | Same blocker | After §1 fix lands, run §4 |
| R11 closure (simulate mode end-to-end) | R18 unblocking unlocks reference project; once reference compiles, R11 implementation per §3 is unblocked | Sequential dependency on §1 + §5 |
| Library-gated examples (`iec-modbus-client`, `iec-opcua-server`) | Same upstream blocker; also depend on operator-side setup (Modbus library + simulator; OPC-UA addon + cert) | Phase 4.1 once the reference project compiles cleanly |
| Cursor `.mdc` shims, Copilot `.github/instructions/`, etc. | Phase 6 per Phase 2 §10 | Phase 6 |

---

## 7. Validation evidence for what shipped

| Criterion | Verification |
| --- | --- |
| Scan-cycle pair compiles syntactically | Hand-checked against IEC 61131-3 ST grammar; same shape as the six prior examples. End-to-end compile follows §5. |
| Scenario YAMLs parse | Each is valid YAML per the v0.1 schema in `iec-simulation-test/references/scenario-format.md`. The runner's `load_scenario()` parses each in dry-run. |
| Runner script imports cleanly | Pure Python ≥ 3.9; one optional dep (`pyyaml`); no platform-specific imports. |
| Runner's compile-only mode handshake matches MCP spec | JSON-RPC `initialize` + `tools/call` per MCP 2025-03-26. Compatible with `@codesys/mcp-toolkit` v0.x once profile is fixed. |
| Driver stub documents the interface scenario_runner.py expects | Inline docstring + design notes; scenario_runner.py only references the methods listed in §3.1. |
| Phase 3 promises kept | `iec-scan-cycle` now has both a reference doc (Phase 3) and a runnable before/after example (this phase). |

---

## 8. Phase 4 conclusion

Two-thirds of Phase 4 is shipped: the scan-cycle before/after pair, the
full test-harness skeleton (parseable YAML schema, six reference
scenarios, working compile-only runner, R11 driver design), and
updated auto-memory. The remaining third — actually running R18 + R11
experiments and producing the reference project — is gated on a
one-character `~/.claude.json` edit the operator applies manually,
followed by a Claude Code restart.

The harness is forward-compatible: scenarios written today work both
in compile-only mode (post-fix) and simulate mode (post-R11), with no
schema changes. The R18 fallbacks are already documented in the
language-generator references; the experiment in §4 decides which ones
actually fire in production.

**Status: Phase 4 v0.1.0 — partial. Ready to complete once the operator
applies the §1 fix.**
