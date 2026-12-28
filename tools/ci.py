#!/usr/bin/env python3
"""Run Iron Charter quality gates locally or in CI.

No arguments runs the full default quality gate (all default checks) in parallel
using a safe dependency graph. Focused tiers:

  python tools/ci.py --fast                     # Tier 0: changed files fast checks
  python tools/ci.py --since origin/main        # Tier 1: impact-mapped checks
  python tools/ci.py --step content python      # explicit logical steps
  python tools/ci.py --step import godot smoke  # Godot import then tests/smoke
  python tools/ci.py --list-steps               # list step ids and aliases
  python tools/ci.py --jobs 4 --timings         # parallel workers + timing summary

Default full-gate steps:
  1. Validate content and schema fixtures.
  2. Check YAML source compilation.
  3. Check YAML source canonical formatting.
  4. Lint YAML source content.
  5. Check the isolated mechanic lab lane (mechanic_lab).
  6. Check the generated generation manifest.
  7. Validate card and keyword costs.
  8. Check the generated GitHub Pages card list.
  9. Check generated visual tokens (visual_tokens).
  10. Check the visual asset manifest (asset_build).
  11. Lint visual assets, provenance, licences, and budgets (asset_lint).
  12. Import the Godot project headlessly.
  13. Run Python validator/contract tests.
  14. Check GDScript formatting with gdformat.
  15. Lint GDScript with gdlint.
  16. Run the headless GDScript test suite.
  17. Run the headless smoke check.

Deep/nightly-only step (not run by default): `--step import deep` runs the
excluded tests under `tests/deep` (full 7-format BalanceSuite.run_all).

The legacy v1->v2 compiler is fixture-only after the reset cutover; its
regression tests run against tests/fixtures/archive/gen-01-iteration-1/ and it
is no longer a live content staleness gate.

Godot 4.8 is located through the GODOT_BIN environment variable or PATH.
gdformat and gdlint are resolved next to the running Python interpreter first,
then through PATH. Install Python tooling with:
    python -m pip install -r tools/requirements-dev.txt

Exit codes: 0 = all selected gates passed, 1 = a gate failed or tooling is
missing, 2 = usage/selection error.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import heapq
import json
import os
import shutil
import subprocess
import sys
import threading
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Iterable, Sequence

ROOT = Path(__file__).resolve().parents[1]
TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import test_select  # noqa: E402

REQUIRED_GODOT_PREFIX = "4.8"
GDSCRIPT_PATHS = ("src", "tests", "tools")
MAX_PARALLEL_CHUNKS = 12


# ---------------------------------------------------------------------------
# Task graph and scheduler
# ---------------------------------------------------------------------------


@dataclass
class Task:
    id: str
    step: str
    name: str
    command: tuple[str, ...]
    deps: tuple[str, ...] = ()
    shard: str = ""
    order: int = 0
    resource: str = ""


@dataclass
class TaskResult:
    task: Task
    exit_code: int
    seconds: float
    output: str = ""
    status: str = "success"
    skipped_reason: str = ""


Runner = Callable[[Task], TaskResult]


def execute_tasks(
    tasks: Sequence[Task],
    jobs: int = 1,
    runner: Runner | None = None,
    *,
    on_start: Callable[[Task], None] | None = None,
    on_complete: Callable[[TaskResult], None] | None = None,
) -> list[TaskResult]:
    """Execute tasks respecting deps/resources; deterministic result order.

    `jobs == 1` streams sequentially and stops after the first failure (later
    tasks are reported skipped). `jobs > 1` runs independent tasks on a thread
    pool, captures output, honours exclusive resources (e.g. one Godot process
    at a time), and skips dependents/unstarted work after a failure.
    """
    if jobs < 1:
        raise ValueError("jobs must be >= 1")
    if runner is None:
        runner = _default_runner(ROOT, stream=jobs <= 1)
    if not tasks:
        return []
    task_by_id: dict[str, Task] = {}
    for task in tasks:
        if task.id in task_by_id:
            raise ValueError(f"duplicate task id: {task.id}")
        task_by_id[task.id] = task
    for task in tasks:
        for dep in task.deps:
            if dep not in task_by_id:
                raise ValueError(f"unknown dependency '{dep}' for task '{task.id}'")

    results: dict[str, TaskResult] = {}

    def emit(result: TaskResult) -> None:
        if on_complete is not None:
            on_complete(result)

    def invoke(task: Task) -> TaskResult:
        if on_start is not None:
            on_start(task)
        try:
            return runner(task)
        except Exception as exc:  # pragma: no cover - defensive
            return TaskResult(
                task=task,
                exit_code=1,
                seconds=0.0,
                output=f"runner exception: {exc}",
                status="failed",
            )

    if jobs <= 1:
        failed = False
        for task in tasks:
            if failed:
                result = TaskResult(
                    task=task,
                    exit_code=1,
                    seconds=0.0,
                    status="skipped",
                    skipped_reason="previous step failed",
                )
                results[task.id] = result
                emit(result)
                continue
            bad_dep = next(
                (
                    dep
                    for dep in task.deps
                    if dep not in results or results[dep].status != "success"
                ),
                None,
            )
            if bad_dep is not None:
                result = TaskResult(
                    task=task,
                    exit_code=1,
                    seconds=0.0,
                    status="skipped",
                    skipped_reason=f"dependency not successful: {bad_dep}",
                )
                results[task.id] = result
                emit(result)
                continue
            result = invoke(task)
            results[task.id] = result
            emit(result)
            if result.status != "success":
                failed = True
        return [results[task.id] for task in tasks]

    dependents: dict[str, list[Task]] = {task.id: [] for task in tasks}
    pending: dict[str, int] = {}
    for task in tasks:
        pending[task.id] = len(task.deps)
        for dep in task.deps:
            dependents[dep].append(task)
    ready: list[tuple[int, str]] = []
    for task in tasks:
        if pending[task.id] == 0:
            heapq.heappush(ready, (task.order, task.id))

    started: set[str] = set()
    active_resources: set[str] = set()
    stopped = False
    in_flight: dict[concurrent.futures.Future[TaskResult], Task] = {}
    resource_guard = threading.Lock()

    def skip_task(task: Task, reason: str) -> None:
        if task.id in results or task.id in started:
            return
        result = TaskResult(
            task=task,
            exit_code=1,
            seconds=0.0,
            status="skipped",
            skipped_reason=reason,
        )
        results[task.id] = result
        emit(result)
        for child in dependents[task.id]:
            skip_task(child, f"dependency not successful: {task.id}")

    def resource_free(task: Task) -> bool:
        if not task.resource:
            return True
        with resource_guard:
            return task.resource not in active_resources

    def launch_ready(pool: concurrent.futures.ThreadPoolExecutor) -> None:
        nonlocal stopped
        blocked: list[tuple[int, str]] = []
        while ready and len(in_flight) < jobs:
            order, task_id = heapq.heappop(ready)
            task = task_by_id[task_id]
            if task_id in started or task_id in results:
                continue
            if stopped:
                skip_task(task, "earlier failure prevented run")
                continue
            if not resource_free(task):
                blocked.append((order, task_id))
                continue
            started.add(task_id)
            if task.resource:
                with resource_guard:
                    active_resources.add(task.resource)
            if on_start is not None:
                on_start(task)
            future = pool.submit(runner, task)
            in_flight[future] = task
            while ready and len(in_flight) < jobs:
                # Peek for a resource-free task while preserving order.
                next_order, next_id = heapq.heappop(ready)
                next_task = task_by_id[next_id]
                if next_id in started or next_id in results:
                    continue
                if stopped:
                    skip_task(next_task, "earlier failure prevented run")
                    continue
                if not resource_free(next_task):
                    blocked.append((next_order, next_id))
                    continue
                started.add(next_id)
                if next_task.resource:
                    with resource_guard:
                        active_resources.add(next_task.resource)
                if on_start is not None:
                    on_start(next_task)
                in_flight[pool.submit(runner, next_task)] = next_task
        for item in blocked:
            heapq.heappush(ready, item)

    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        while True:
            launch_ready(pool)
            if not in_flight:
                if stopped:
                    while ready:
                        _, task_id = heapq.heappop(ready)
                        if task_id not in results and task_id not in started:
                            skip_task(task_by_id[task_id], "earlier failure prevented run")
                break
            done, _ = concurrent.futures.wait(
                list(in_flight.keys()), return_when=concurrent.futures.FIRST_COMPLETED
            )
            completed_pairs = sorted(
                ((future, in_flight.pop(future)) for future in done),
                key=lambda item: item[1].order,
            )
            for future, task in completed_pairs:
                if task.resource:
                    with resource_guard:
                        active_resources.discard(task.resource)
                try:
                    result = future.result()
                except Exception as exc:  # pragma: no cover - defensive
                    result = TaskResult(
                        task=task,
                        exit_code=1,
                        seconds=0.0,
                        output=f"runner exception: {exc}",
                        status="failed",
                    )
                results[task.id] = result
                emit(result)
                if result.status == "success":
                    for child in dependents[task.id]:
                        if child.id in started or child.id in results:
                            continue
                        pending[child.id] -= 1
                        if pending[child.id] == 0:
                            heapq.heappush(ready, (child.order, child.id))
                else:
                    stopped = True
                    for child in dependents[task.id]:
                        skip_task(child, f"dependency failed: {task.id}")
            if stopped:
                while ready:
                    _, task_id = heapq.heappop(ready)
                    if task_id not in results and task_id not in started:
                        skip_task(task_by_id[task_id], "earlier failure prevented run")
    for task in tasks:
        if task.id not in results:
            result = TaskResult(
                task=task,
                exit_code=1,
                seconds=0.0,
                status="skipped",
                skipped_reason="not run",
            )
            results[task.id] = result
            emit(result)
    return [results[task.id] for task in tasks]


def _default_runner(root: Path, *, stream: bool) -> Runner:
    def run(task: Task) -> TaskResult:
        started = time.perf_counter()
        try:
            if stream:
                completed = subprocess.run(list(task.command), cwd=root, check=False)
                code = completed.returncode
                output = ""
            else:
                completed = subprocess.run(
                    list(task.command),
                    cwd=root,
                    check=False,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                )
                code = completed.returncode
                output = completed.stdout or ""
        except OSError as exc:
            return TaskResult(
                task=task,
                exit_code=1,
                seconds=time.perf_counter() - started,
                output=f"could not start command: {exc}",
                status="failed",
            )
        seconds = time.perf_counter() - started
        return TaskResult(
            task=task,
            exit_code=code,
            seconds=seconds,
            output=output,
            status="success" if code == 0 else "failed",
        )

    return run


# ---------------------------------------------------------------------------
# Step registry
# ---------------------------------------------------------------------------

STEP_ORDER: tuple[str, ...] = (
    "validate",
    "compile",
    "content_format",
    "content_lint",
    "mechanic_lab",
    "manifest",
    "cost",
    "site",
    "visual_tokens",
    "asset_build",
    "asset_lint",
    "import",
    "py_compile",
    "python",
    "format",
    "lint",
    "godot",
    "smoke",
    "deep",
)

STEP_NAMES: dict[str, str] = {
    "validate": "Validate content and schema fixtures",
    "compile": "Check YAML source compilation",
    "content_format": "Check YAML source formatting",
    "content_lint": "Lint YAML source content",
    "mechanic_lab": "Check mechanic lab content",
    "manifest": "Check generation manifest",
    "cost": "Validate card and keyword costs",
    "site": "Check GitHub Pages card list",
    "visual_tokens": "Check visual tokens (visual_tokens)",
    "asset_build": "Check visual asset manifest (asset_build)",
    "asset_lint": "Lint visual assets and budgets (asset_lint)",
    "import": "Import Godot project headlessly",
    "py_compile": "Compile changed Python tools",
    "python": "Run Python validator tests",
    "format": "Check GDScript formatting",
    "lint": "Lint GDScript",
    "godot": "Run headless GDScript tests",
    "smoke": "Run headless smoke check",
    "deep": "Run deep/nightly Godot test suite",
}

CONTENT_STEP_IDS: tuple[str, ...] = (
    "validate",
    "compile",
    "content_format",
    "content_lint",
    "mechanic_lab",
    "manifest",
    "cost",
    "site",
)
VISUAL_STEP_IDS: tuple[str, ...] = (
    "visual_tokens",
    "asset_build",
    "asset_lint",
)
CONTENT_JOB_STEP_IDS: tuple[str, ...] = CONTENT_STEP_IDS + VISUAL_STEP_IDS
DEFAULT_STEP_IDS: tuple[str, ...] = (
    "validate",
    "compile",
    "content_format",
    "content_lint",
    "mechanic_lab",
    "manifest",
    "cost",
    "site",
    "visual_tokens",
    "asset_build",
    "asset_lint",
    "import",
    "python",
    "format",
    "lint",
    "godot",
    "smoke",
)
GODOT_DEPENDENT_STEPS = frozenset({"godot", "smoke", "deep"})
STEP_ALIASES: dict[str, tuple[str, ...]] = {
    "all": DEFAULT_STEP_IDS,
    "content": CONTENT_JOB_STEP_IDS,
    "lint-format": ("format", "lint"),
}


def normalize_step_names(raw_values: Sequence[str] | None) -> list[str]:
    if not raw_values:
        return []
    selected: set[str] = set()
    for raw in raw_values:
        for token in str(raw).split(","):
            name = token.strip()
            if not name:
                continue
            if name in STEP_ALIASES:
                selected.update(STEP_ALIASES[name])
            elif name in STEP_NAMES:
                selected.add(name)
            else:
                available = ", ".join(STEP_ORDER)
                raise ValueError(f"unknown step '{name}' (available: {available})")
    return [step for step in STEP_ORDER if step in selected]


def prepare_selected_steps(selected: Iterable[str]) -> set[str]:
    steps = set(selected)
    if steps & GODOT_DEPENDENT_STEPS:
        steps.add("import")
    return steps


# ---------------------------------------------------------------------------
# Tooling discovery
# ---------------------------------------------------------------------------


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


def resolve_tooling(needs_gd_tools: bool, needs_godot: bool) -> tuple[dict[str, str], str]:
    """Resolve required tools; returns (tooling, error_message)."""
    python_dir = Path(sys.executable).resolve().parent
    tooling: dict[str, str] = {"python": sys.executable}
    if needs_gd_tools:
        missing: list[str] = []
        gdformat = _find_python_tool("gdformat", python_dir)
        gdlint = _find_python_tool("gdlint", python_dir)
        if gdformat is None:
            missing.append("gdformat")
        if gdlint is None:
            missing.append("gdlint")
        if missing:
            return {}, (
                "ERROR: missing Python tooling: "
                + ", ".join(missing)
                + ". Run: python -m pip install -r tools/requirements-dev.txt"
            )
        assert gdformat is not None and gdlint is not None
        tooling["gdformat"] = gdformat
        tooling["gdlint"] = gdlint
    if needs_godot:
        godot = _find_godot()
        if godot is None:
            return {}, (
                "ERROR: Godot 4.8 not found. Install it, add it to PATH, or set GODOT_BIN."
            )
        version, version_error = _godot_version(godot)
        if version is None:
            return {}, f"ERROR: could not run Godot at {godot}: {version_error}"
        if not version.startswith(REQUIRED_GODOT_PREFIX):
            return {}, (
                f"ERROR: Godot {REQUIRED_GODOT_PREFIX} is required, found {version} at {godot}."
            )
        tooling["godot"] = godot
        tooling["godot_version"] = version
    return tooling, ""


# ---------------------------------------------------------------------------
# Git / changed files / arguments
# ---------------------------------------------------------------------------


class GitSelectionError(RuntimeError):
    pass


def _split_comma_values(values: Sequence[str] | None) -> list[str]:
    out: list[str] = []
    for raw in values or []:
        for part in str(raw).split(","):
            token = part.strip()
            if token:
                out.append(token)
    return out


def _positive_int(value: str) -> int:
    try:
        parsed = int(value)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"expected a positive integer, got {value!r}") from exc
    if parsed < 1:
        raise argparse.ArgumentTypeError(f"expected a positive integer, got {value!r}")
    return parsed


def parse_shard_spec(spec: str | None) -> tuple[int, int] | None:
    if spec is None:
        return None
    parts = str(spec).split("/")
    if len(parts) != 2:
        raise ValueError(f"--shard expects <index>/<count>, got {spec!r}")
    try:
        index = int(parts[0])
        count = int(parts[1])
    except ValueError as exc:
        raise ValueError(f"--shard expects <index>/<count>, got {spec!r}") from exc
    if count < 1 or index < 1 or index > count:
        raise ValueError(f"--shard expects 1 <= index <= count, got {spec!r}")
    return index, count


def _parse_shard_arg(value: str) -> str:
    try:
        parse_shard_spec(value)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(str(exc)) from exc
    return value


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Run Iron Charter quality gates (full gate by default).",
        allow_abbrev=False,
    )
    parser.add_argument(
        "--step",
        action="extend",
        nargs="+",
        default=None,
        metavar="STEP",
        help="Run only these logical steps/aliases (repeatable). Use --list-steps to list.",
    )
    parser.add_argument(
        "--list-steps",
        action="store_true",
        help="List logical step ids and aliases, then exit.",
    )
    parser.add_argument(
        "--fast",
        action="store_true",
        help="Tier 0 fast check of changed files (changed gdformat/gdlint, content checks, targeted tests).",
    )
    parser.add_argument(
        "--since",
        metavar="REF",
        default=None,
        help="Tier 1 impact selection for changes since REF (merge-base + working tree + untracked).",
    )
    parser.add_argument(
        "--staged",
        action="store_true",
        help="Use staged changes as the changed-file set.",
    )
    parser.add_argument(
        "--files",
        action="extend",
        nargs="+",
        default=[],
        metavar="PATH",
        help="Explicit changed repository paths (comma-separated values are split).",
    )
    parser.add_argument(
        "--jobs",
        type=_positive_int,
        default=None,
        help="Parallel worker count (default: min(12, max(2, CPU-2))).",
    )
    parser.add_argument(
        "--shard",
        type=_parse_shard_arg,
        default=None,
        help="Deterministic shard i/n for shardable steps (python/godot/format/lint).",
    )
    parser.add_argument(
        "--timings",
        action="store_true",
        help="Print a per-step timing summary table.",
    )
    parser.add_argument(
        "--timings-json",
        type=Path,
        default=None,
        metavar="PATH",
        help="Write per-step timings (JSON) to PATH.",
    )
    parser.add_argument(
        "--godot-filter",
        default=None,
        help="Pass --filter <text> to the Godot test runner (targeted recursive filter).",
    )
    parser.add_argument(
        "--file",
        "--godot-file",
        dest="godot_files",
        action="append",
        default=[],
        metavar="PATH_OR_SUBSTRING",
        help="Pass --file <path-or-substring> to the Godot test runner (repeatable).",
    )
    parser.add_argument(
        "--list-changed",
        action="store_true",
        help=argparse.SUPPRESS,
    )
    args = parser.parse_args(argv)
    args.files = _split_comma_values(args.files)
    if args.step is not None:
        normalized: list[str] = []
        for raw in args.step:
            normalized.extend(part.strip() for part in str(raw).split(",") if part.strip())
        args.step = normalized
    return args


def default_jobs() -> int:
    cpu = os.cpu_count() or 2
    return min(MAX_PARALLEL_CHUNKS, max(2, cpu - 2))


def _git_lines(arguments: Sequence[str], root: Path = ROOT) -> list[str]:
    try:
        completed = subprocess.run(
            ["git", *arguments],
            cwd=root,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
    except OSError as exc:
        raise GitSelectionError(f"could not run git: {exc}") from exc
    if completed.returncode != 0:
        detail = (completed.stderr or completed.stdout).strip()
        raise GitSelectionError(detail or f"git {' '.join(arguments)} failed")
    return [line.strip() for line in completed.stdout.splitlines() if line.strip()]


def resolve_changed_files(args: argparse.Namespace, root: Path = ROOT) -> list[str]:
    if args.files:
        return sorted({test_select.normalize_path(path) for path in args.files})
    if args.staged:
        return sorted(
            {test_select.normalize_path(path) for path in _git_lines(["diff", "--cached", "--name-only"], root)}
        )
    if args.since:
        bases = _git_lines(["merge-base", args.since, "HEAD"], root)
        if not bases:
            raise GitSelectionError(f"could not resolve merge-base for --since {args.since!r}")
        paths: set[str] = set()
        paths.update(_git_lines(["diff", "--name-only", f"{bases[0]}...HEAD"], root))
        paths.update(_git_lines(["diff", "--name-only", "HEAD"], root))
        paths.update(_git_lines(["ls-files", "--others", "--exclude-standard"], root))
        return sorted(test_select.normalize_path(path) for path in paths)
    if args.fast:
        paths = set(_git_lines(["diff", "--name-only", "HEAD"], root))
        paths.update(_git_lines(["ls-files", "--others", "--exclude-standard"], root))
        return sorted(test_select.normalize_path(path) for path in paths)
    return []


# ---------------------------------------------------------------------------
# Planning helpers
# ---------------------------------------------------------------------------


def discover_gd_files(root: Path = ROOT) -> list[str]:
    files: list[str] = []
    for relative in GDSCRIPT_PATHS:
        base = root / relative
        if not base.is_dir():
            continue
        for path in base.rglob("*.gd"):
            if path.is_file():
                files.append(path.relative_to(root).as_posix())
    return sorted(set(files))


def discover_python_modules(root: Path = ROOT) -> list[str]:
    tests_dir = root / "tools" / "tests"
    if not tests_dir.is_dir():
        return []
    return sorted(
        f"tools.tests.{path.stem}"
        for path in tests_dir.glob("test_*.py")
        if path.is_file()
    )


def chunk_items(items: Sequence[str], chunk_count: int) -> list[list[str]]:
    if not items:
        return []
    count = max(1, min(chunk_count, len(items)))
    size, remainder = divmod(len(items), count)
    chunks: list[list[str]] = []
    start = 0
    for index in range(count):
        length = size + (1 if index < remainder else 0)
        if length:
            chunks.append(list(items[start : start + length]))
        start += length
    return chunks


def _apply_shard(items: Sequence[str], shard: tuple[int, int] | None) -> list[str]:
    if shard is None:
        return list(items)
    index, count = shard
    return [item for position, item in enumerate(items) if position % count == index - 1]


def _runner_command(
    godot: str,
    *,
    dirs: Sequence[str] = (),
    files: Sequence[str] = (),
    filter_text: str | None = None,
    shard: tuple[int, int] | None = None,
    deep: bool = False,
) -> list[str]:
    command = [godot, "--headless", "--path", ".", "--script", "res://tests/run_tests.gd"]
    runner_args: list[str] = []
    for directory in dirs:
        runner_args.extend(["--dir", directory])
    for file_selector in files:
        runner_args.extend(["--file", file_selector])
    if filter_text:
        runner_args.extend(["--filter", filter_text])
    if shard is not None:
        runner_args.extend(["--shard", f"{shard[0]}/{shard[1]}"])
    if deep:
        runner_args.append("--deep")
    if runner_args:
        command.append("--")
        command.extend(runner_args)
    return command


def fast_step_ids(
    selection: dict, *, godot_filter: str | None = None, godot_files: Sequence[str] = ()
) -> list[str]:
    steps: set[str] = set(selection.get("content_steps", []))
    if selection.get("python_modules"):
        steps.add("python")
    if selection.get("py_compile_files"):
        steps.add("py_compile")
    if selection.get("format_files"):
        steps.add("format")
        steps.add("lint")
    if godot_filter or godot_files:
        steps.add("godot")
    return [step for step in STEP_ORDER if step in steps]


def impact_step_ids(selection: dict) -> list[str]:
    steps: set[str] = set(selection.get("content_steps", []))
    if selection.get("python_modules"):
        steps.add("python")
    if selection.get("py_compile_files"):
        steps.add("py_compile")
    if selection.get("format_files"):
        steps.add("format")
        steps.add("lint")
    if selection.get("godot_dirs") or selection.get("godot_files"):
        steps.add("godot")
    if selection.get("godot_smoke"):
        steps.add("smoke")
    return [step for step in STEP_ORDER if step in steps]


def build_tasks(
    selected_steps: Iterable[str],
    *,
    tooling: dict[str, str],
    root: Path = ROOT,
    jobs: int = 1,
    shard: tuple[int, int] | None = None,
    full_scope: bool = True,
    selection: dict | None = None,
    python_modules: Sequence[str] | None = None,
    godot_dirs: Sequence[str] = (),
    godot_files: Sequence[str] = (),
    godot_filter: str | None = None,
    auto_import: bool = True,
) -> list[Task]:
    normalized = normalize_step_names(list(selected_steps))
    if not normalized:
        return []
    selected = prepare_selected_steps(normalized) if auto_import else set(normalized)
    godot_deps = ("import",) if "import" in selected else ()
    python = tooling.get("python", sys.executable)
    tasks: list[Task] = []
    order_counter = [0]

    def add(
        task_id: str,
        step: str,
        command: Sequence[str],
        *,
        deps: Sequence[str] = (),
        shard_label: str = "",
        resource: str = "",
        name: str | None = None,
    ) -> Task:
        task = Task(
            id=task_id,
            step=step,
            name=name or STEP_NAMES[step],
            command=tuple(str(part) for part in command),
            deps=tuple(deps),
            shard=shard_label,
            order=order_counter[0],
            resource=resource,
        )
        order_counter[0] += 1
        tasks.append(task)
        return task

    content_commands: dict[str, list[str]] = {
        "validate": [python, "tools/validate_content.py", "--fixtures"],
        "compile": [python, "tools/content_compile.py", "--check"],
        "content_format": [python, "tools/content_compile.py", "format", "--check"],
        "content_lint": [python, "tools/content_lint.py"],
        "mechanic_lab": [python, "tools/mechanic_lab.py", "check"],
        "manifest": [python, "tools/build_manifest.py", "--check"],
        "cost": [python, "tools/card_cost.py", "--check"],
        "site": [python, "tools/build_site_cards.py", "--check"],
        "visual_tokens": [python, "tools/build_visual_tokens.py", "--check"],
        "asset_build": [python, "tools/asset_build.py", "--check"],
        "asset_lint": [python, "tools/asset_lint.py", "--check", "--stats"],
    }

    for step in STEP_ORDER:
        if step not in selected:
            continue
        if step in content_commands:
            add(step, step, content_commands[step])
        elif step == "import":
            add(
                "import",
                "import",
                [tooling["godot"], "--headless", "--path", ".", "--import"],
                resource="godot",
            )
        elif step == "py_compile":
            files = list(selection.get("py_compile_files", [])) if selection and not full_scope else []
            if files:
                add("py_compile", "py_compile", [python, "-m", "py_compile", *files])
        elif step == "python":
            modules: list[str]
            if python_modules is not None:
                modules = list(python_modules)
            elif selection is not None and not full_scope:
                modules = list(selection.get("python_modules", []))
            else:
                modules = discover_python_modules(root)
            modules = sorted(modules)
            if shard is not None:
                modules = _apply_shard(modules, shard)
            if not modules:
                continue
            if jobs > 1 and len(modules) > 1:
                for module in modules:
                    add(
                        f"python:{module}",
                        "python",
                        [python, "-m", "unittest", module, "-v"],
                        shard_label=module.rsplit(".", 1)[-1],
                    )
            else:
                add(
                    "python",
                    "python",
                    [python, "-m", "unittest", *modules, "-v"],
                )
        elif step in ("format", "lint"):
            if full_scope:
                files = discover_gd_files(root)
            else:
                files = list(selection.get("format_files", [])) if selection else []
            if shard is not None:
                files = _apply_shard(files, shard)
            if not files:
                continue
            chunks = chunk_items(files, jobs if jobs > 1 else 1)
            tool = tooling["gdformat"] if step == "format" else tooling["gdlint"]
            for index, chunk in enumerate(chunks):
                prefix = ["--check"] if step == "format" else []
                shard_label = f"{index + 1}/{len(chunks)}" if len(chunks) > 1 else ""
                add(
                    f"{step}:{index}",
                    step,
                    [tool, *prefix, *chunk],
                    shard_label=shard_label,
                )
        elif step == "godot":
            add(
                "godot",
                "godot",
                _runner_command(
                    tooling["godot"],
                    dirs=godot_dirs,
                    files=godot_files,
                    filter_text=godot_filter,
                    shard=shard,
                ),
                deps=godot_deps,
                resource="godot",
            )
        elif step == "smoke":
            add(
                "smoke",
                "smoke",
                [tooling["godot"], "--headless", "--path", ".", "--script", "res://tools/ci_smoke.gd"],
                deps=godot_deps,
                resource="godot",
            )
        elif step == "deep":
            add(
                "deep",
                "deep",
                _runner_command(tooling["godot"], deep=True, shard=shard),
                deps=godot_deps,
                resource="godot",
            )
    return tasks


# ---------------------------------------------------------------------------
# Output / timings
# ---------------------------------------------------------------------------


def _task_label(task: Task) -> str:
    if task.shard:
        return f"{task.name} [{task.shard}]"
    return task.name


def _print_result_block(result: TaskResult) -> None:
    task = result.task
    if result.status == "skipped":
        print(f"\nSKIPPED: {_task_label(task)} ({result.skipped_reason})", flush=True)
        return
    print(f"\n==> {_task_label(task)}", flush=True)
    print(f"    {subprocess.list2cmdline(list(task.command))}", flush=True)
    if result.output:
        text = result.output
        print(text, end="" if text.endswith("\n") else "\n", flush=True)
    if result.status != "success":
        print(
            f"\nFAILED: {_task_label(task)} (exit code {result.exit_code})",
            file=sys.stderr,
            flush=True,
        )


def print_timings(results: Sequence[TaskResult]) -> None:
    print("\nTiming summary:", flush=True)
    for result in results:
        task = result.task
        status = result.status
        exit_code = "-" if status == "skipped" else str(result.exit_code)
        print(
            f"  {status:8} {result.seconds:7.2f}s  exit={exit_code:>2}  "
            f"{task.step:14} {_task_label(task)}",
            flush=True,
        )
    total = sum(result.seconds for result in results if result.status != "skipped")
    print(f"  total {total:7.2f}s (wall-clock overlap may be shorter)", flush=True)


def write_timings_json(path: Path, results: Sequence[TaskResult]) -> None:
    payload = [
        {
            "id": result.task.id,
            "step": result.task.step,
            "name": result.task.name,
            "shard": result.task.shard,
            "command": list(result.task.command),
            "exit_code": result.exit_code,
            "status": result.status,
            "seconds": round(result.seconds, 4),
            "skipped_reason": result.skipped_reason,
        }
        for result in results
    ]
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def print_step_list() -> None:
    print("Default full-gate steps:")
    for step in DEFAULT_STEP_IDS:
        print(f"  {step:14} {STEP_NAMES[step]}")
    others = [step for step in STEP_ORDER if step not in DEFAULT_STEP_IDS]
    if others:
        print("Opt-in/extra steps:")
        for step in others:
            print(f"  {step:14} {STEP_NAMES[step]}")
    print("Aliases:")
    for alias, steps in STEP_ALIASES.items():
        print(f"  {alias:14} {', '.join(steps)}")


def _configure_console_encoding() -> None:
    """Avoid UnicodeEncodeError when replaying captured child output on Windows."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if reconfigure is not None:
            try:
                reconfigure(errors="replace")
            except (ValueError, OSError):  # pragma: no cover - defensive
                pass


def main(argv: Sequence[str] | None = None) -> int:
    _configure_console_encoding()
    args = parse_args(argv)
    if args.list_steps:
        print_step_list()
        return 0

    try:
        shard = parse_shard_spec(args.shard)
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2
    jobs = args.jobs if args.jobs is not None else default_jobs()

    explicit_steps: list[str] | None = None
    if args.step:
        try:
            explicit_steps = normalize_step_names(args.step)
        except ValueError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 2
        if not explicit_steps:
            print("ERROR: no steps selected", file=sys.stderr)
            return 2

    impact_mode = explicit_steps is None and bool(args.fast or args.since or args.files or args.staged)
    selection: dict | None = None
    selected_names: list[str]
    full_scope = True
    fast_effective = bool(args.fast)
    godot_dirs: list[str] = []
    godot_files: list[str] = []

    if impact_mode:
        try:
            changed = resolve_changed_files(args)
        except GitSelectionError as exc:
            print(f"ERROR: could not determine changed files: {exc}", file=sys.stderr)
            return 2
        selection = test_select.select(changed)
        if args.list_changed:
            print(json.dumps(selection, indent=2, sort_keys=True))
            return 0
        print(f"Changed files ({len(selection['changed'])}): {', '.join(selection['changed']) or '(none)'}")
        if selection["full"]:
            print(
                "Impact selection forces full gate: "
                + "; ".join(selection["full_reasons"])
            )
            selected_names = list(DEFAULT_STEP_IDS)
            full_scope = True
            fast_effective = False
        elif fast_effective:
            selected_names = fast_step_ids(
                selection,
                godot_filter=args.godot_filter,
                godot_files=args.godot_files,
            )
            full_scope = False
            if args.godot_files:
                godot_files = list(args.godot_files)
            if not selected_names:
                print("No Tier 0 checks selected for these changes.")
                if selection.get("deep_only"):
                    print("Deep tests changed: run `python tools/ci.py --step import deep` for full simulation.")
                return 0
        else:
            selected_names = impact_step_ids(selection)
            full_scope = False
            if args.godot_files:
                godot_files = list(args.godot_files)
            elif selection.get("godot_files"):
                godot_files = list(selection["godot_files"])
            godot_dirs = list(selection.get("godot_dirs", []))
            if not selected_names:
                print("No Tier 1 checks selected for these changes.")
                if selection.get("deep_only"):
                    print("Deep tests changed: run `python tools/ci.py --step import deep` for full simulation.")
                return 0
        print(f"Selected steps: {', '.join(selected_names)}")
    else:
        selected_names = explicit_steps if explicit_steps is not None else list(DEFAULT_STEP_IDS)
        full_scope = True
        if args.godot_files:
            godot_files = list(args.godot_files)

    auto_import = not (fast_effective and (ROOT / ".godot").is_dir())
    if auto_import:
        steps = prepare_selected_steps(selected_names)
    else:
        steps = set(normalize_step_names(selected_names))
    needs_gd_tools = bool(steps & {"format", "lint"})
    needs_godot = bool(steps & {"import", "godot", "smoke", "deep"})
    tooling, error = resolve_tooling(needs_gd_tools, needs_godot)
    if error:
        print(error, file=sys.stderr)
        return 1
    print(f"Tooling: Python {sys.version.split()[0]}" + (
        f", Godot {tooling['godot_version']}" if needs_godot else ""
    ))
    if needs_godot:
        print(f"Godot binary: {tooling['godot']}")

    python_modules: list[str] | None = None
    if selection is not None and not full_scope:
        python_modules = list(selection.get("python_modules", [])) if "python" in steps else None

    tasks = build_tasks(
        steps,
        tooling=tooling,
        root=ROOT,
        jobs=jobs,
        shard=shard,
        full_scope=full_scope,
        selection=selection,
        python_modules=python_modules,
        godot_dirs=godot_dirs,
        godot_files=godot_files,
        godot_filter=args.godot_filter,
        auto_import=auto_import,
    )
    if not tasks:
        print("No checks to run.")
        return 0

    stream = jobs <= 1
    runner = _default_runner(ROOT, stream=stream)
    if stream:
        def on_start(task: Task) -> None:
            print(f"\n==> {_task_label(task)}", flush=True)
            print(f"    {subprocess.list2cmdline(list(task.command))}", flush=True)

        def on_complete(result: TaskResult) -> None:
            if result.status == "skipped":
                print(f"\nSKIPPED: {_task_label(result.task)} ({result.skipped_reason})", flush=True)
            elif result.status != "success":
                print(
                    f"\nFAILED: {_task_label(result.task)} (exit code {result.exit_code})",
                    file=sys.stderr,
                    flush=True,
                )

        results = execute_tasks(tasks, jobs=1, runner=runner, on_start=on_start, on_complete=on_complete)
    else:
        buffered: dict[str, TaskResult] = {}
        next_index = [0]

        def on_complete_parallel(result: TaskResult) -> None:
            buffered[result.task.id] = result
            while next_index[0] < len(tasks):
                task = tasks[next_index[0]]
                if task.id not in buffered:
                    break
                _print_result_block(buffered[task.id])
                next_index[0] += 1

        results = execute_tasks(tasks, jobs=jobs, runner=runner, on_complete=on_complete_parallel)
        # Flush any results not emitted by the ordered buffer (defensive).
        while next_index[0] < len(tasks):
            _print_result_block(buffered[tasks[next_index[0]].id])
            next_index[0] += 1

    if args.timings:
        print_timings(results)
    if args.timings_json is not None:
        write_timings_json(args.timings_json, results)
        print(f"Wrote timings JSON to {args.timings_json}")

    failed = any(result.status != "success" for result in results)
    if failed:
        return 1
    print("\nAll Iron Charter quality gates passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
