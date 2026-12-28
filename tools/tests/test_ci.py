"""Tests for tools/ci.py argument parsing, step planning, and parallel scheduler."""

from __future__ import annotations

import contextlib
import io
import json
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import ci  # noqa: E402
import test_select  # noqa: E402


def make_task(task_id: str, *, deps=(), resource: str = "", order: int = 0) -> ci.Task:
    return ci.Task(
        id=task_id,
        step=task_id,
        name=f"Task {task_id}",
        command=("echo", task_id),
        deps=tuple(deps),
        order=order,
        resource=resource,
    )


def fake_runner_factory(behavior=None, *, delay: float = 0.0, record: list | None = None):
    behavior = behavior or {}
    lock = threading.Lock()

    def runner(task: ci.Task) -> ci.TaskResult:
        if record is not None:
            with lock:
                record.append(("start", task.id, time.monotonic()))
        if delay:
            time.sleep(delay)
        action = behavior.get(task.id, "ok")
        if callable(action):
            action(task)
        elif action == "fail":
            if record is not None:
                with lock:
                    record.append(("fail", task.id, time.monotonic()))
            return ci.TaskResult(task=task, exit_code=1, seconds=0.0, status="failed")
        if record is not None:
            with lock:
                record.append(("end", task.id, time.monotonic()))
        return ci.TaskResult(task=task, exit_code=0, seconds=0.0, status="success")

    return runner


class CiArgumentParsingTests(unittest.TestCase):
    def test_defaults(self) -> None:
        args = ci.parse_args([])
        self.assertFalse(args.fast)
        self.assertIsNone(args.step)
        self.assertIsNone(args.since)
        self.assertFalse(args.staged)
        self.assertEqual(args.files, [])
        self.assertIsNone(args.jobs)
        self.assertIsNone(args.shard)
        self.assertFalse(args.timings)
        self.assertIsNone(args.timings_json)
        self.assertIsNone(args.godot_filter)
        self.assertEqual(args.godot_files, [])

    def test_combined_options(self) -> None:
        args = ci.parse_args(
            [
                "--fast",
                "--since",
                "origin/main",
                "--files",
                "a.gd,b.py",
                "c.gd",
                "--jobs",
                "3",
                "--shard",
                "2/3",
                "--timings",
                "--timings-json",
                "out/timings.json",
                "--godot-filter",
                "alpha",
                "--file",
                "res://tests/unit/ai/heuristic_bot_test.gd",
                "--godot-file",
                "heuristic_bot",
            ]
        )
        self.assertTrue(args.fast)
        self.assertEqual(args.since, "origin/main")
        self.assertEqual(args.files, ["a.gd", "b.py", "c.gd"])
        self.assertEqual(args.jobs, 3)
        self.assertEqual(args.shard, "2/3")
        self.assertTrue(args.timings)
        self.assertEqual(args.timings_json, Path("out/timings.json"))
        self.assertEqual(args.godot_filter, "alpha")
        self.assertEqual(
            args.godot_files,
            ["res://tests/unit/ai/heuristic_bot_test.gd", "heuristic_bot"],
        )

    def test_step_option_is_repeatable_and_splits_commas(self) -> None:
        args = ci.parse_args(["--step", "content", "python", "--step", "format,lint"])
        self.assertEqual(args.step, ["content", "python", "format", "lint"])
        self.assertEqual(
            ci.normalize_step_names(args.step),
            list(ci.CONTENT_JOB_STEP_IDS) + ["python", "format", "lint"],
        )
        args_commas = ci.parse_args(["--step", "python", "format", "--step", "lint"])
        self.assertEqual(ci.normalize_step_names(args_commas.step), ["python", "format", "lint"])

    def test_step_aliases_and_unknown_steps(self) -> None:
        self.assertEqual(ci.normalize_step_names(["content"]), list(ci.CONTENT_JOB_STEP_IDS))
        self.assertEqual(ci.normalize_step_names(["all"]), list(ci.DEFAULT_STEP_IDS))
        self.assertEqual(ci.normalize_step_names(["visual_tokens"]), ["visual_tokens"])
        self.assertIn("visual_tokens", ci.DEFAULT_STEP_IDS)
        self.assertEqual(
            ci.normalize_step_names(["content"]),
            list(ci.CONTENT_STEP_IDS) + list(ci.VISUAL_STEP_IDS),
        )
        self.assertEqual(ci.normalize_step_names(["lint-format"]), ["format", "lint"])
        self.assertEqual(ci.normalize_step_names(["python", "python"]), ["python"])
        with self.assertRaises(ValueError) as ctx:
            ci.normalize_step_names(["not_a_step"])
        self.assertIn("unknown step 'not_a_step'", str(ctx.exception))
        self.assertIn("validate", str(ctx.exception))

    def test_godot_dependent_steps_automatically_require_import(self) -> None:
        self.assertEqual(ci.prepare_selected_steps({"godot"}), {"godot", "import"})
        self.assertEqual(ci.prepare_selected_steps({"smoke"}), {"smoke", "import"})
        self.assertEqual(ci.prepare_selected_steps({"deep"}), {"deep", "import"})
        self.assertEqual(ci.prepare_selected_steps({"python", "format"}), {"python", "format"})
        steps = ci.prepare_selected_steps({"import", "godot", "smoke"})
        self.assertEqual(steps, {"import", "godot", "smoke"})

    def test_invalid_jobs_and_shard_exit_with_usage_error(self) -> None:
        for argv in (["--jobs", "0"], ["--jobs", "abc"], ["--shard", "0/2"], ["--shard", "3/2"], ["--shard", "x"]):
            with self.subTest(argv=argv):
                with contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as ctx:
                        ci.parse_args(argv)
                self.assertEqual(ctx.exception.code, 2)

    def test_parse_shard_spec(self) -> None:
        self.assertEqual(ci.parse_shard_spec("2/3"), (2, 3))
        self.assertIsNone(ci.parse_shard_spec(None))
        for bad in ("", "1", "0/2", "3/2", "1/0", "a/b", "1/2/3"):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    ci.parse_shard_spec(bad)

    def test_default_jobs_is_bounded(self) -> None:
        jobs = ci.default_jobs()
        self.assertGreaterEqual(jobs, 2)
        self.assertLessEqual(jobs, ci.MAX_PARALLEL_CHUNKS)

    def test_resolve_changed_files_uses_explicit_paths_without_git(self) -> None:
        args = ci.parse_args(["--files", "b.gd,a.gd", "b.gd"])
        self.assertEqual(ci.resolve_changed_files(args), ["a.gd", "b.gd"])

    def test_main_list_steps_prints_registry(self) -> None:
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            code = ci.main(["--list-steps"])
        self.assertEqual(code, 0)
        output = stdout.getvalue()
        self.assertIn("validate", output)
        self.assertIn("content", output)
        self.assertIn("deep", output)

    def test_main_unknown_step_returns_usage_error(self) -> None:
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            code = ci.main(["--step", "bogus"])
        self.assertEqual(code, 2)
        self.assertIn("unknown step 'bogus'", stderr.getvalue())

    def test_main_fast_docs_only_exits_zero_without_tooling(self) -> None:
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            code = ci.main(["--fast", "--files", "docs/design-reset/test-loop-speed-spike.md"])
        self.assertEqual(code, 0)
        self.assertIn("No Tier 0 checks selected", stdout.getvalue())


class CiSelectionToStepsTests(unittest.TestCase):
    def test_fast_step_ids(self) -> None:
        docs = test_select.select(["docs/a.md"])
        self.assertEqual(ci.fast_step_ids(docs), [])
        core = test_select.select(["src/core/engine.gd"])
        self.assertEqual(ci.fast_step_ids(core), ["python", "format", "lint"])
        self.assertEqual(ci.fast_step_ids(core, godot_files=["res://tests/unit/ai/x_test.gd"]), ["python", "format", "lint", "godot"])
        self.assertEqual(ci.fast_step_ids(docs, godot_filter="alpha"), ["godot"])
        source = test_select.select(["data/generations/gen-01/source/set.yaml"])
        self.assertEqual(
            ci.fast_step_ids(source),
            ["validate", "compile", "content_format", "content_lint", "manifest", "cost", "site", "python"],
        )

    def test_impact_step_ids(self) -> None:
        core = test_select.select(["src/core/engine.gd"])
        self.assertEqual(ci.impact_step_ids(core), ["python", "format", "lint", "godot", "smoke"])
        docs = test_select.select(["README.md"])
        self.assertEqual(ci.impact_step_ids(docs), [])
        deck = test_select.select(["data/decks/industry_standard.json"])
        self.assertEqual(
            ci.impact_step_ids(deck),
            ["validate", "compile", "content_format", "content_lint", "manifest", "cost", "site", "python", "godot"],
        )
        test_file = test_select.select(["tests/unit/ai/heuristic_bot_test.gd"])
        self.assertEqual(ci.impact_step_ids(test_file), ["format", "lint", "godot"])


class CiChunkAndTaskPlanTests(unittest.TestCase):
    def test_chunk_items(self) -> None:
        self.assertEqual(ci.chunk_items([], 4), [])
        self.assertEqual(ci.chunk_items(["a"], 4), [["a"]])
        self.assertEqual(ci.chunk_items(["a", "b", "c", "d"], 2), [["a", "b"], ["c", "d"]])
        self.assertEqual(ci.chunk_items(["a", "b", "c"], 2), [["a", "b"], ["c"]])
        self.assertEqual([x for chunk in ci.chunk_items(list("abcdefg"), 3) for x in chunk], list("abcdefg"))

    def test_content_plan_has_all_content_steps_without_deps(self) -> None:
        tasks = ci.build_tasks(["content"], tooling={"python": "python"}, full_scope=True)
        self.assertEqual([task.step for task in tasks], list(ci.CONTENT_JOB_STEP_IDS))
        self.assertEqual([task.id for task in tasks], list(ci.CONTENT_JOB_STEP_IDS))
        for task in tasks:
            self.assertEqual(task.deps, ())
            self.assertEqual(task.resource, "")
        visual = next(task for task in tasks if task.step == "asset_lint")
        self.assertEqual(
            list(visual.command),
            ["python", "tools/asset_lint.py", "--check", "--stats"],
        )

    def test_godot_plan_adds_import_dependency_and_resource_lock(self) -> None:
        tasks = ci.build_tasks(
            ["godot", "smoke"],
            tooling={"python": "python", "godot": "godot"},
            full_scope=False,
            selection={"godot_files": ["res://tests/unit/ai/heuristic_bot_test.gd"], "godot_dirs": ["res://tests/unit/ai"]},
            godot_dirs=["res://tests/unit/ai"],
            godot_files=["res://tests/unit/ai/heuristic_bot_test.gd"],
            godot_filter="bot",
        )
        self.assertEqual([task.id for task in tasks], ["import", "godot", "smoke"])
        by_id = {task.id: task for task in tasks}
        self.assertEqual(by_id["import"].resource, "godot")
        self.assertEqual(by_id["godot"].deps, ("import",))
        self.assertEqual(by_id["godot"].resource, "godot")
        self.assertEqual(by_id["smoke"].deps, ("import",))
        godot_command = list(by_id["godot"].command)
        self.assertIn("--dir", godot_command)
        self.assertIn("res://tests/unit/ai", godot_command)
        self.assertIn("--file", godot_command)
        self.assertIn("res://tests/unit/ai/heuristic_bot_test.gd", godot_command)
        self.assertIn("--filter", godot_command)
        self.assertIn("bot", godot_command)

    def test_deep_plan_runs_only_on_request_with_import(self) -> None:
        tasks = ci.build_tasks(["deep"], tooling={"python": "python", "godot": "godot"}, full_scope=True)
        self.assertEqual([task.id for task in tasks], ["import", "deep"])
        self.assertEqual(tasks[1].deps, ("import",))
        self.assertIn("--deep", tasks[1].command)

    def test_python_step_plan_splits_modules_with_jobs_and_shards(self) -> None:
        selection = {"python_modules": ["tools.tests.test_b", "tools.tests.test_a"]}
        combined = ci.build_tasks(
            ["python"],
            tooling={"python": "python"},
            jobs=1,
            full_scope=False,
            selection=selection,
        )
        self.assertEqual(len(combined), 1)
        self.assertEqual(
            list(combined[0].command[-4:]),
            ["unittest", "tools.tests.test_a", "tools.tests.test_b", "-v"][-4:],
        )
        self.assertIn("tools.tests.test_a", combined[0].command)
        self.assertIn("tools.tests.test_b", combined[0].command)
        split = ci.build_tasks(
            ["python"],
            tooling={"python": "python"},
            jobs=2,
            full_scope=False,
            selection=selection,
        )
        self.assertEqual([task.step for task in split], ["python", "python"])
        self.assertEqual([task.id for task in split], ["python:tools.tests.test_a", "python:tools.tests.test_b"])
        sharded = ci.build_tasks(
            ["python"],
            tooling={"python": "python"},
            jobs=1,
            full_scope=False,
            selection=selection,
            shard=(2, 2),
        )
        self.assertEqual(len(sharded), 1)
        self.assertIn("tools.tests.test_b", sharded[0].command)
        self.assertNotIn("tools.tests.test_a", sharded[0].command)

    def test_format_and_lint_plans_chunk_changed_files_and_shard(self) -> None:
        selection = {
            "format_files": ["a.gd", "b.gd", "c.gd", "d.gd"],
            "py_compile_files": ["tools/x.py"],
        }
        tasks = ci.build_tasks(
            ["format", "lint", "py_compile"],
            tooling={"python": "python", "gdformat": "gdformat", "gdlint": "gdlint"},
            jobs=2,
            full_scope=False,
            selection=selection,
        )
        ids = [task.id for task in tasks]
        self.assertEqual(ids, ["py_compile", "format:0", "format:1", "lint:0", "lint:1"])
        format_zero = next(task for task in tasks if task.id == "format:0")
        self.assertEqual(list(format_zero.command), ["gdformat", "--check", "a.gd", "b.gd"])
        lint_one = next(task for task in tasks if task.id == "lint:1")
        self.assertEqual(list(lint_one.command), ["gdlint", "c.gd", "d.gd"])
        py_compile_task = next(task for task in tasks if task.id == "py_compile")
        self.assertEqual(list(py_compile_task.command), ["python", "-m", "py_compile", "tools/x.py"])
        sharded = ci.build_tasks(
            ["format"],
            tooling={"python": "python", "gdformat": "gdformat"},
            jobs=1,
            full_scope=False,
            selection=selection,
            shard=(2, 2),
        )
        self.assertEqual(list(sharded[0].command), ["gdformat", "--check", "b.gd", "d.gd"])


class CiSchedulerTests(unittest.TestCase):
    def test_sequential_fail_fast_skips_remaining_tasks(self) -> None:
        tasks = [make_task("a", order=0), make_task("b", order=1), make_task("c", order=2)]
        record: list = []
        runner = fake_runner_factory({"a": "fail"}, record=record)
        results = ci.execute_tasks(tasks, jobs=1, runner=runner)
        self.assertEqual([result.task.id for result in results], ["a", "b", "c"])
        self.assertEqual([result.status for result in results], ["failed", "skipped", "skipped"])
        self.assertEqual([entry[1] for entry in record if entry[0] == "start"], ["a"])
        self.assertIn("previous step failed", results[1].skipped_reason)

    def test_dependencies_wait_for_completion(self) -> None:
        tasks = [
            make_task("a", order=0),
            make_task("b", deps=("a",), order=1),
            make_task("c", deps=("a", "b"), order=2),
        ]
        record: list = []
        runner = fake_runner_factory(delay=0.01, record=record)
        results = ci.execute_tasks(tasks, jobs=2, runner=runner)
        self.assertEqual([result.status for result in results], ["success", "success", "success"])
        events = [(kind, task_id) for kind, task_id, _ in record]
        self.assertLess(events.index(("end", "a")), events.index(("start", "b")))
        self.assertLess(events.index(("end", "b")), events.index(("start", "c")))

    def test_independent_tasks_run_concurrently(self) -> None:
        barrier = threading.Barrier(2, timeout=3.0)

        def wait_at_barrier(_task: ci.Task) -> None:
            barrier.wait()

        tasks = [make_task("a", order=0), make_task("b", order=1)]
        runner = fake_runner_factory({"a": wait_at_barrier, "b": wait_at_barrier})
        results = ci.execute_tasks(tasks, jobs=2, runner=runner)
        self.assertEqual([result.status for result in results], ["success", "success"])

    def test_parallel_results_are_in_plan_order_even_when_completion_differs(self) -> None:
        tasks = [make_task("slow", order=0), make_task("fast", order=1)]
        completed: list[str] = []

        def runner(task: ci.Task) -> ci.TaskResult:
            time.sleep(0.08 if task.id == "slow" else 0.01)
            return ci.TaskResult(task=task, exit_code=0, seconds=0.0, status="success")

        results = ci.execute_tasks(tasks, jobs=2, runner=runner, on_complete=lambda result: completed.append(result.task.id))
        self.assertEqual([result.task.id for result in results], ["slow", "fast"])
        self.assertEqual(completed, ["fast", "slow"])

    def test_parallel_failure_skips_dependents_and_unstarted_work(self) -> None:
        invoked: list[str] = []
        lock = threading.Lock()

        def runner(task: ci.Task) -> ci.TaskResult:
            with lock:
                invoked.append(task.id)
            time.sleep(0.02 if task.id == "a" else 0.05)
            status = "failed" if task.id == "a" else "success"
            return ci.TaskResult(
                task=task,
                exit_code=1 if status == "failed" else 0,
                seconds=0.0,
                status=status,
            )

        tasks = [
            make_task("a", order=0),
            make_task("b", deps=("a",), order=1),
            make_task("c", deps=("b",), order=2),
            make_task("d", order=3),
        ]
        results = ci.execute_tasks(tasks, jobs=2, runner=runner)
        by_id = {result.task.id: result for result in results}
        self.assertEqual(by_id["a"].status, "failed")
        self.assertEqual(by_id["b"].status, "skipped")
        self.assertEqual(by_id["c"].status, "skipped")
        self.assertNotIn("b", invoked)
        self.assertNotIn("c", invoked)
        self.assertEqual(len(results), 4)
        self.assertTrue(any("dependency failed" in by_id["b"].skipped_reason for _ in [0]))

    def test_resource_lock_serializes_same_resource_tasks(self) -> None:
        active = {"godot": 0}
        max_active = {"godot": 0}
        lock = threading.Lock()

        def runner(task: ci.Task) -> ci.TaskResult:
            if task.resource == "godot":
                with lock:
                    active["godot"] += 1
                    max_active["godot"] = max(max_active["godot"], active["godot"])
                time.sleep(0.03)
                with lock:
                    active["godot"] -= 1
            else:
                time.sleep(0.03)
            return ci.TaskResult(task=task, exit_code=0, seconds=0.0, status="success")

        tasks = [
            make_task("godot_a", resource="godot", order=0),
            make_task("godot_b", resource="godot", order=1),
            make_task("python_a", resource="", order=2),
        ]
        results = ci.execute_tasks(tasks, jobs=3, runner=runner)
        self.assertEqual([result.status for result in results], ["success", "success", "success"])
        self.assertEqual(max_active["godot"], 1)

    def test_invalid_task_graph_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            ci.execute_tasks([make_task("a"), make_task("a")], jobs=1, runner=fake_runner_factory())
        with self.assertRaises(ValueError):
            ci.execute_tasks([make_task("a", deps=("missing",))], jobs=1, runner=fake_runner_factory())

    def test_on_start_callback_and_empty_tasks(self) -> None:
        started: list[str] = []
        tasks = [make_task("a", order=0), make_task("b", deps=("a",), order=1)]
        ci.execute_tasks(
            tasks,
            jobs=2,
            runner=fake_runner_factory(),
            on_start=lambda task: started.append(task.id),
        )
        self.assertEqual(started, ["a", "b"])
        self.assertEqual(ci.execute_tasks([], jobs=4, runner=fake_runner_factory()), [])


class CiTimingsTests(unittest.TestCase):
    def test_print_timings_and_write_json(self) -> None:
        task = ci.Task(id="a", step="validate", name="Validate", command=("python", "-V"), order=0)
        result = ci.TaskResult(task=task, exit_code=0, seconds=1.25, output="", status="success")
        skipped = ci.TaskResult(
            task=ci.Task(id="b", step="compile", name="Compile", command=("x",), order=1),
            exit_code=1,
            seconds=0.0,
            status="skipped",
            skipped_reason="previous step failed",
        )
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            ci.print_timings([result, skipped])
        output = stdout.getvalue()
        self.assertIn("Timing summary:", output)
        self.assertIn("validate", output)
        self.assertIn("skipped", output)
        with tempfile.TemporaryDirectory() as temp_dir:
            path = Path(temp_dir) / "nested" / "timings.json"
            ci.write_timings_json(path, [result, skipped])
            payload = json.loads(path.read_text(encoding="utf-8"))
        self.assertEqual(len(payload), 2)
        self.assertEqual(payload[0]["step"], "validate")
        self.assertEqual(payload[0]["seconds"], 1.25)
        self.assertEqual(payload[0]["status"], "success")
        self.assertEqual(payload[1]["status"], "skipped")
        self.assertIn("previous step failed", payload[1]["skipped_reason"])


if __name__ == "__main__":
    unittest.main()
