"""CODESYS Python ScriptEngine driver — Phase 4 stub (R11).

The codesys MCP server does not expose simulation control or online value
access (Risk R11, Phase 2 §9). This script is the planned external driver
that closes the gap: it talks to a running CODESYS IDE via its built-in
Python ScriptEngine to start/stop the simulator, write inputs, read outputs,
and advance cycles deterministically.

Status: STUB. The shape of the call interface is documented here so that
scenario_runner.py can be ported to it without re-litigating the design.

Reference:
    CODESYS Online Help → Engineering → Programming with Python →
    ScriptEngine. The engineering interface is COM-based on Windows; under
    the hood, CODESYS exposes the same APIs that drive the IDE itself.

How this script is expected to run:
    Option A (preferred): launch CODESYS with the --runscript switch and
        a script that opens an MCP-server-style listener on stdio. The
        scenario_runner.py then talks to that listener over stdio.

    Option B (fallback): keep CODESYS open in the IDE; this script connects
        to the running instance via COM (`win32com.client.Dispatch`) and
        drives the engineering interface directly.

In both options the public surface of the driver is the same — the four
methods below. scenario_runner.py only depends on this surface.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any


@dataclass
class DriverError(Exception):
    """Raised when the driver cannot start, attach, or sustain the session."""

    detail: str

    def __str__(self) -> str:  # pragma: no cover
        return self.detail


class ScriptEngineDriver:
    """Stub for the planned ScriptEngine-based driver.

    The four public methods constitute the contract. Implementation lands in
    Phase 4 once we pick Option A or B; the runner code is unaffected.
    """

    # -- session lifecycle -----------------------------------------------------

    def __init__(self, project_path: str, codesys_exe: str | None = None) -> None:
        self.project_path = project_path
        self.codesys_exe = codesys_exe
        self._attached = False

    def open(self) -> None:
        """Open the project in CODESYS and start the simulator."""
        raise DriverError(
            "ScriptEngineDriver.open() not implemented yet. "
            "See Phase 4 §3 — Option A (--runscript stdio bridge) or "
            "Option B (COM Dispatch). Until then, use scenario_runner.py "
            "in --mode compile-only."
        )

    def close(self) -> None:
        """Stop the simulator and detach. Idempotent."""
        self._attached = False

    # -- scenario drive --------------------------------------------------------

    def write_inputs(self, values: dict[str, Any]) -> None:
        """Apply input values at the current scan boundary.

        Keys are fully-qualified variable names (e.g. 'Application.FB_X.i_Foo').
        Values are bool / int / float / str / TIME literal as appropriate.
        Called before each cycle the scenario specifies.
        """
        raise DriverError("write_inputs: not implemented; see Phase 4 §3")

    def step_cycle(self, n_cycles: int = 1) -> None:
        """Advance the simulator by n_cycles. Returns when those cycles complete.

        The simulator's cycle time is set per the host task in the project;
        scenario YAML's cycle_time_ms must match for time math to line up.
        """
        raise DriverError("step_cycle: not implemented; see Phase 4 §3")

    def read_outputs(self, names: list[str]) -> dict[str, Any]:
        """Return the current value of each named symbol.

        Names are fully-qualified. Returned values use Python native types:
            BOOL  → bool
            INT/DINT/UDINT/UINT → int
            REAL/LREAL → float
            STRING → str
            TIME  → int (milliseconds)
            ENUM  → str (the symbolic name)
        """
        raise DriverError("read_outputs: not implemented; see Phase 4 §3")

    # -- helpers ---------------------------------------------------------------

    def write_retain(self, values: dict[str, Any]) -> None:
        """Preload RETAIN variables before scan 1. Used for warm-restart tests."""
        raise DriverError("write_retain: not implemented; see Phase 4 §3")

    def reset_cold(self) -> None:
        """Cold-reset the simulator (clears RETAIN, re-runs FB_init)."""
        raise DriverError("reset_cold: not implemented; see Phase 4 §3")

    def reset_warm(self) -> None:
        """Warm-reset the simulator (preserves RETAIN, re-runs scan from cycle 1)."""
        raise DriverError("reset_warm: not implemented; see Phase 4 §3")


# ---- design notes (Option A vs B) --------------------------------------------
#
# Option A — `--runscript` + stdio bridge
# ---------------------------------------
#   Launch:
#       CODESYS.exe --profile "CODESYS V3.5 SP22 Patch 1" \
#                   --runscript "<this_repo>/tests/runners/codesys_runscript.py" \
#                   --noUI
#
#   The runscript opens stdin/stdout and listens for JSON-RPC requests
#   matching the ScriptEngineDriver method names. scenario_runner.py
#   subprocess.Popen's CODESYS once per scenario suite and reuses the
#   running instance — amortising the multi-second startup.
#
#   Pro: headless; CI-friendly; deterministic; per-scenario isolation.
#   Con: --noUI is undocumented in some CODESYS releases; verify against
#        SP22 Patch 1.
#
# Option B — COM Dispatch against running IDE
# -------------------------------------------
#   Requires the engineer to have the CODESYS IDE open with the project
#   loaded. The driver attaches via:
#       import win32com.client
#       codesys = win32com.client.Dispatch("CoDeSys.AutomationPlatform.<id>")
#
#   Pro: works with the existing IDE the engineer already has open.
#   Con: not CI-friendly; user keystrokes can race the driver; harder to
#        isolate scenarios.
#
# Decision (Phase 4): pick A if --runscript supports stdio; else B for v0.1
# of the harness with a documented "engineer must keep IDE open" caveat.
#
# ---- minimum acceptable Phase 4 milestone ------------------------------------
# A single end-to-end run of tests/scenarios/conveyor_jam_recovery.yml that:
#   1. Opens the reference project.
#   2. Starts the simulator.
#   3. Drives the inputs at the scenario's timestamps.
#   4. Samples outputs at the asserts.
#   5. Reports PASS or FAIL with the trace dumped to CSV.
# When this works, R11 closes.
