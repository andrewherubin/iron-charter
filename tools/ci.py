#!/usr/bin/env python3
"""Run the full Iron Charter quality gate locally or in CI.

Steps:
  1. Validate content and schema fixtures.
  2. Check YAML source compilation (RESET-19 --check).
  3. Lint YAML source content (RESET-19).
  4. Check the isolated mechanic lab lane (compile --check + lab lint profile).
  5. Check the generated generation manifest (--check).
  6. Validate card and keyword costs.
  7. Check the generated GitHub Pages card list.
  8. Check generated visual tokens (visual_tokens; palette/typography -> UiTokens + tokens.css).
  9. Check the visual asset manifest (asset_build --check).
  10. Lint visual assets, provenance, licences, and size budgets (asset_lint --check --stats).
  11. Import the Godot project headlessly.
  12. Run Python validator/contract tests.
  13. Check GDScript formatting with gdformat.
  14. Lint GDScript with gdlint.
  15. Run the headless GDScript test suite.
  16. Run the headless smoke check.

The legacy v1->v2 compiler is fixture-only after the reset cutover; its
regression tests run against tests/fixtures/archive/gen-01-iteration-1/ and it
is no longer a live content staleness gate.

Godot 4.8 is located through the GODOT_BIN environment variable or PATH.
gdformat and gdlint are resolved next to the running Python interpreter first,
then through PATH. Install Python tooling with:
    python -m pip install -r tools/requirements-dev.txt

Exit codes: 0 = all gates passed, 1 = a gate failed or tooling is missing.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Sequence

ROOT = Path(__file__).resolve().parents[1]
REQUIRED_GODOT_PREFIX = "4.8"
GDSCRIPT_PATHS = ("src", "tests", "tools")


def _find_python_tool(name: str, python_dir: Path) -> str | None:
    executable = f"{name}.exe" if os.name == "nt" else name
    candidate = python_dir / executable
    if candidate.is_file():
        return str(candidate)
    return shutil.which(name)


def _find_godot() -> str | None:
    configured = os.environ.get("GODOT_BIN", "").strip()
    if configured:
        candidate = Path(configured)
        if candidate.is_file():
            return str(candidate)
        return shutil.which(configured)
    for name in ("godot", "godot4"):
        found = shutil.which(name)
        if found:
            return found
    return None


def _godot_version(godot: str) -> tuple[str | None, str]:
    try:
        result = subprocess.run(
            [godot, "--version"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
    except OSError as exc:
        return None, str(exc)
    output = (result.stdout + result.stderr).strip()
    if result.returncode != 0:
        return None, output or f"exit code {result.returncode}"
    first_line = output.splitlines()[0].strip() if output else ""
    return first_line, ""


def _run_step(name: str, command: Sequence[str]) -> bool:
    print(f"\n==> {name}", flush=True)
    print(f"    {subprocess.list2cmdline(list(command))}", flush=True)
    try:
        completed = subprocess.run(list(command), cwd=ROOT, check=False)
    except OSError as exc:
        print(f"\nFAILED: {name}: could not start command: {exc}", file=sys.stderr)
        return False
    if completed.returncode != 0:
        print(
            f"\nFAILED: {name} (exit code {completed.returncode})",
            file=sys.stderr,
        )
        return False
    return True


def main() -> int:
    python_dir = Path(sys.executable).resolve().parent
    missing: list[str] = []
    gdformat = _find_python_tool("gdformat", python_dir)
    gdlint = _find_python_tool("gdlint", python_dir)
    if gdformat is None:
        missing.append("gdformat")
    if gdlint is None:
        missing.append("gdlint")
    if missing:
        print(
            "ERROR: missing Python tooling: "
            + ", ".join(missing)
            + ". Run: python -m pip install -r tools/requirements-dev.txt",
            file=sys.stderr,
        )
        return 1

    godot = _find_godot()
    if godot is None:
        print(
            "ERROR: Godot 4.8 not found. Install it, add it to PATH, or set GODOT_BIN.",
            file=sys.stderr,
        )
        return 1

    version, version_error = _godot_version(godot)
    if version is None:
        print(f"ERROR: could not run Godot at {godot}: {version_error}", file=sys.stderr)
        return 1
    if not version.startswith(REQUIRED_GODOT_PREFIX):
        print(
            f"ERROR: Godot {REQUIRED_GODOT_PREFIX} is required, found {version} at {godot}.",
            file=sys.stderr,
        )
        return 1
    print(f"Tooling: Python {sys.version.split()[0]}, Godot {version}")
    print(f"Godot binary: {godot}")

    assert gdformat is not None and gdlint is not None
    gd_paths = list(GDSCRIPT_PATHS)
    steps: list[tuple[str, list[str]]] = [
        (
            "Validate content and schema fixtures",
            [sys.executable, "tools/validate_content.py", "--fixtures"],
        ),
        (
            "Check YAML source compilation",
            [sys.executable, "tools/content_compile.py", "--check"],
        ),
        (
            "Lint YAML source content",
            [sys.executable, "tools/content_lint.py"],
        ),
        (
            "Check mechanic lab content",
            [sys.executable, "tools/mechanic_lab.py", "check"],
        ),
        (
            "Check generation manifest",
            [sys.executable, "tools/build_manifest.py", "--check"],
        ),
        (
            "Validate card and keyword costs",
            [sys.executable, "tools/card_cost.py", "--check"],
        ),
        (
            "Check GitHub Pages card list",
            [sys.executable, "tools/build_site_cards.py", "--check"],
        ),
        # Visual foundations (standalone steps; impact-map keys: visual_tokens,
        # asset_build, asset_lint). Relevant paths: data/visual/**, assets/**,
        # site/assets/**, tools/asset_*.py, tools/build_visual_tokens.py,
        # tools/visual_common.py, palette/typography JSON, fonts.
        (
            "Check visual tokens (visual_tokens)",
            [sys.executable, "tools/build_visual_tokens.py", "--check"],
        ),
        (
            "Check visual asset manifest (asset_build)",
            [sys.executable, "tools/asset_build.py", "--check"],
        ),
        (
            "Lint visual assets and budgets (asset_lint)",
            [sys.executable, "tools/asset_lint.py", "--check", "--stats"],
        ),
        (
            "Import Godot project headlessly",
            [godot, "--headless", "--path", ".", "--import"],
        ),
        (
            "Run Python validator tests",
            [sys.executable, "-m", "unittest", "discover", "-s", "tools/tests", "-v"],
        ),
        ("Check GDScript formatting", [gdformat, "--check", *gd_paths]),
        ("Lint GDScript", [gdlint, *gd_paths]),
        (
            "Run headless GDScript tests",
            [godot, "--headless", "--path", ".", "--script", "res://tests/run_tests.gd"],
        ),
        (
            "Run headless smoke check",
            [godot, "--headless", "--path", ".", "--script", "res://tools/ci_smoke.gd"],
        ),
    ]

    for name, command in steps:
        if not _run_step(name, command):
            return 1

    print("\nAll Iron Charter quality gates passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
