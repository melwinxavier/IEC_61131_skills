"""Scenario runner — Phase 4 v0.1.0.

Drives YAML scenarios against CODESYS projects. Two modes:

  compile-only  Calls the CODESYS MCP server's compile_project endpoint via
                stdio-MCP and reports pass iff the build is clean. The only
                runnable mode until R11 closes.

  simulate      Delegates to codesys_scriptengine_driver to drive the
                simulator and sample outputs. STUB in v0.1.0 — pending R11.

Exit codes:
    0  all scenarios pass
    1  at least one scenario failed an assert OR compile error OR config error
    2  invalid invocation / unreadable scenario file
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

# yaml is the only third-party dep; if unavailable, fall back to a minimal subset.
try:
    import yaml  # type: ignore
except ImportError:
    yaml = None


SCHEMA_VERSION = "0.1"


# ---------- scenario model ----------------------------------------------------


@dataclass
class InputEvent:
    at_ms: int
    values: dict[str, Any]


@dataclass
class AssertEvent:
    at_ms: int
    expected: dict[str, Any]


@dataclass
class Scenario:
    name: str
    description: str
    pou_under_test: str
    containing_project: str
    cycle_time_ms: int
    max_cycles: int
    initial_inputs: dict[str, Any] = field(default_factory=dict)
    initial_retain: dict[str, Any] = field(default_factory=dict)
    inputs: list[InputEvent] = field(default_factory=list)
    asserts: list[AssertEvent] = field(default_factory=list)
    tolerance: dict[str, float] = field(default_factory=dict)
    coverage: dict[str, Any] = field(default_factory=dict)


def load_scenario(path: Path) -> Scenario:
    if yaml is None:
        raise SystemExit(
            f"PyYAML required to parse {path}; pip install pyyaml or use the "
            "JSON variant of the scenario file."
        )
    raw = yaml.safe_load(path.read_text(encoding="utf-8"))
    if raw.get("schema_version") != SCHEMA_VERSION:
        raise SystemExit(
            f"{path}: schema_version {raw.get('schema_version')!r} not supported; "
            f"runner expects {SCHEMA_VERSION!r}."
        )
    s = raw["scenario"]
    return Scenario(
        name=s["name"],
        description=s["description"],
        pou_under_test=s["pou_under_test"],
        containing_project=s["containing_project"],
        cycle_time_ms=int(s["cycle_time_ms"]),
        max_cycles=int(s["max_cycles"]),
        initial_inputs=s.get("initial_state", {}).get("inputs", {}),
        initial_retain=s.get("initial_state", {}).get("retain", {}),
        inputs=[
            InputEvent(at_ms=int(ev["at_ms"]), values={k: v for k, v in ev.items() if k != "at_ms"})
            for ev in s.get("inputs", [])
        ],
        asserts=[
            AssertEvent(at_ms=int(ev["at_ms"]), expected={k: v for k, v in ev.items() if k != "at_ms"})
            for ev in s.get("asserts", [])
        ],
        tolerance={k: float(v) for k, v in s.get("tolerance", {}).items()},
        coverage=s.get("coverage", {}),
    )


# ---------- compile-only mode -------------------------------------------------


def run_compile_only(project: Path) -> tuple[bool, str]:
    """Invoke `mcp__codesys__compile_project` via the stdio-MCP shim.

    Returns (passed, diagnostic_text). passed is True iff CODESYS reports
    zero errors and zero warnings.
    """
    cmd = os.environ.get(
        "CODESYS_MCP_CMD",
        r"C:\Users\melxav\AppData\Roaming\npm\codesys-mcp-tool.cmd",
    )
    # The MCP server uses stdio JSON-RPC. We send a single tool call and read
    # one response. This avoids pulling in the mcp SDK as a runtime dep.
    request = {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "tools/call",
        "params": {
            "name": "compile_project",
            "arguments": {"projectFilePath": str(project)},
        },
    }
    init = {
        "jsonrpc": "2.0",
        "id": 0,
        "method": "initialize",
        "params": {
            "protocolVersion": "2025-03-26",
            "capabilities": {},
            "clientInfo": {"name": "scenario_runner", "version": "0.1"},
        },
    }
    payload = json.dumps(init) + "\n" + json.dumps(request) + "\n"
    try:
        proc = subprocess.run(
            [cmd],
            input=payload,
            capture_output=True,
            text=True,
            timeout=300,
            check=False,
        )
    except FileNotFoundError:
        return False, f"CODESYS MCP shim not found at {cmd!r}; set CODESYS_MCP_CMD."

    # The MCP shim emits one JSON response per request, line-delimited.
    # We accept the first response whose id == 1 as the compile result.
    for line in proc.stdout.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except json.JSONDecodeError:
            continue
        if msg.get("id") == 1:
            if "error" in msg:
                return False, json.dumps(msg["error"], indent=2)
            content = msg.get("result", {}).get("content", [])
            text = "\n".join(c.get("text", "") for c in content if c.get("type") == "text")
            # Heuristic: passes iff the report says 0 errors and 0 warnings.
            ok = "0 error" in text.lower() and "0 warning" in text.lower()
            return ok, text
    return False, f"no compile response from MCP; stderr={proc.stderr!r}"


# ---------- simulate mode (stub) ----------------------------------------------


def run_simulate(scenario: Scenario, project: Path, trace_out: Path | None) -> tuple[bool, str]:
    return False, (
        "simulate mode is a stub — R11 is open. Wire "
        "tests/runners/codesys_scriptengine_driver.py per Phase 4 §3 to close it. "
        "Until then, use --mode compile-only."
    )


# ---------- entrypoint --------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--mode", choices=["compile-only", "simulate"], required=True)
    p.add_argument("--project", required=True, type=Path)
    p.add_argument("--scenario", required=True, type=Path)
    p.add_argument("--trace-out", type=Path, default=None)
    args = p.parse_args(argv)

    if not args.scenario.is_file():
        print(f"[error] scenario not found: {args.scenario}", file=sys.stderr)
        return 2
    if not args.project.is_file():
        print(f"[error] project not found: {args.project}", file=sys.stderr)
        return 2

    try:
        scenario = load_scenario(args.scenario)
    except SystemExit as e:
        print(f"[error] {e}", file=sys.stderr)
        return 2

    print(f"[scenario] {scenario.name}: {scenario.description.strip().splitlines()[0]}")
    print(f"[scenario] POU: {scenario.pou_under_test}; cycle: {scenario.cycle_time_ms} ms; "
          f"budget: {scenario.max_cycles} cycles")

    if args.mode == "compile-only":
        ok, diag = run_compile_only(args.project)
    else:
        ok, diag = run_simulate(scenario, args.project, args.trace_out)

    print(diag)
    print(f"[result] {'PASS' if ok else 'FAIL'} ({scenario.name})")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
