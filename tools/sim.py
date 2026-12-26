#!/usr/bin/env python3
"""Minimal seeded simulation runner wrapper for Iron Charter (M3/M5 bridge).

Runs a seeded batch of CPU-vs-CPU matches through the Godot engine and prints
the JSON summary emitted by res://tools/run_sim.gd.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path


def find_godot() -> str | None:
    env = os.environ.get("GODOT_BIN")
    if env:
        return env
    for name in ("godot", "godot4"):
        found = shutil.which(name)
        if found:
            return found
    return None


def main(argv: list[str] | None = None) -> int:
    args = list(argv if argv is not None else sys.argv[1:])
    godot = find_godot()
    if not godot:
        print("ERROR: Godot 4.8 not found. Set GODOT_BIN or add godot/godot4 to PATH.", file=sys.stderr)
        return 1
    root = Path(__file__).resolve().parent.parent
    cmd = [
        godot,
        "--headless",
        "--path",
        str(root),
        "--script",
        "res://tools/run_sim.gd",
        "--",
    ] + args
    proc = subprocess.run(cmd, capture_output=True, text=True)
    stdout_lines = [line for line in proc.stdout.splitlines() if line.strip()]
    payload = None
    for line in reversed(stdout_lines):
        try:
            parsed = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(parsed, dict):
            payload = parsed
            break
    if payload is None:
        sys.stdout.write(proc.stdout)
        sys.stderr.write(proc.stderr)
        return proc.returncode or 1
    print(json.dumps(payload, indent=2, sort_keys=True))
    return 0 if payload.get("ok") else (proc.returncode or 1)


if __name__ == "__main__":
    raise SystemExit(main())
