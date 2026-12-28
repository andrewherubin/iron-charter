"""Tests for the deterministic impact mapper (tools/test_select.py)."""

from __future__ import annotations

import contextlib
import io
import json
import sys
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import test_select  # noqa: E402


class TestSelectDocsAndArchiveTests(unittest.TestCase):
    def test_empty_change_set_selects_no_code_checks(self) -> None:
        result = test_select.select([])
        self.assertTrue(result["docs_only"])
        self.assertTrue(result["no_code"])
        self.assertFalse(result["full"])
        self.assertEqual(result["content_steps"], [])
        self.assertEqual(result["python_modules"], [])
        self.assertEqual(result["godot_dirs"], [])

    def test_docs_only_allowlist(self) -> None:
        result = test_select.select(["docs/design-reset/test-loop-speed-spike.md", "README.md", "TESTING.md"])
        self.assertTrue(result["docs_only"])
        self.assertTrue(result["no_code"])
        self.assertFalse(result["full"])
        self.assertEqual(result["python_modules"], [])

    def test_non_markdown_docs_path_falls_back_to_full(self) -> None:
        result = test_select.select(["docs/design-reset/diagram.svg"])
        self.assertTrue(result["full"])
        self.assertTrue(any("unknown path" in reason for reason in result["full_reasons"]))

    def test_docs_plus_code_runs_code_checks_not_docs_only(self) -> None:
        result = test_select.select(["docs/a.md", "src/ui/controller.gd"])
        self.assertFalse(result["docs_only"])
        self.assertFalse(result["full"])
        self.assertIn("res://tests/unit/ui", result["godot_dirs"])
        self.assertEqual(result["format_files"], ["src/ui/controller.gd"])

    def test_archive_and_deep_paths_are_not_default_pr_checks(self) -> None:
        archived = test_select.select(["tests/archive/gen-01-iteration-1/old_test.gd", "archive/gen-01-iteration-1/x.gd"])
        self.assertTrue(archived["archived_only"])
        self.assertTrue(archived["no_code"])
        self.assertFalse(archived["full"])
        self.assertEqual(archived["format_files"], [])
        deep = test_select.select(["tests/deep/sim/balance_suite_full_test.gd"])
        self.assertTrue(deep["deep_only"])
        self.assertTrue(deep["no_code"])
        self.assertFalse(deep["full"])
        self.assertEqual(deep["godot_files"], [])


class TestSelectSourceMappingTests(unittest.TestCase):
    def test_src_core_maps_core_architecture_probes_and_smoke(self) -> None:
        result = test_select.select(["src/core/engine.gd"])
        self.assertFalse(result["full"])
        self.assertEqual(result["godot_dirs"], ["res://tests/unit/architecture", "res://tests/unit/core"])
        self.assertIn("res://tests/unit/sim/scenario_probe_test.gd", result["godot_files"])
        self.assertIn("res://tests/unit/core/alpha_dev_probe_test.gd", result["godot_files"])
        self.assertTrue(result["godot_smoke"])
        self.assertEqual(result["format_files"], ["src/core/engine.gd"])
        self.assertIn("tools.tests.test_vocabulary_drift", result["python_modules"])

    def test_src_ai_sim_ui_and_content(self) -> None:
        ai = test_select.select(["src/ai/heuristic_bot.gd"])
        self.assertEqual(ai["godot_dirs"], ["res://tests/unit/ai"])
        self.assertIn("res://tests/unit/sim/slice_smoke_test.gd", ai["godot_files"])
        sim = test_select.select(["src/sim/balance_suite.gd"])
        self.assertEqual(sim["godot_dirs"], ["res://tests/unit/sim"])
        self.assertIn("tools.tests.test_balance_gate", sim["python_modules"])
        self.assertIn("tools.tests.test_deck_space", sim["python_modules"])
        ui = test_select.select(["src/ui/controller.gd"])
        self.assertEqual(ui["godot_dirs"], ["res://tests/unit/ui"])
        self.assertTrue(ui["godot_smoke"])
        scenes = test_select.select(["scenes/main.tscn"])
        self.assertEqual(scenes["godot_dirs"], ["res://tests/unit/ui"])
        self.assertTrue(scenes["godot_smoke"])
        content = test_select.select(["src/content/content_db.gd"])
        self.assertEqual(set(content["content_steps"]), set(test_select.CONTENT_STEPS))
        self.assertIn("tools.tests.test_content_compile", content["python_modules"])
        self.assertTrue(content["godot_smoke"])

    def test_unknown_src_subpath_forces_full(self) -> None:
        result = test_select.select(["src/unknown/file.gd"])
        self.assertTrue(result["full"])
        self.assertTrue(any("unknown path" in reason for reason in result["full_reasons"]))


class TestSelectDataAndToolMappingTests(unittest.TestCase):
    def test_content_source_maps_content_checks_and_content_tests(self) -> None:
        result = test_select.select(["data/generations/gen-01/source/cards/government/gov_u_tax_assessor.yaml"])
        self.assertFalse(result["full"])
        self.assertEqual(set(result["content_steps"]), set(test_select.CONTENT_STEPS))
        self.assertIn("tools.tests.test_content_compile", result["python_modules"])
        self.assertIn("tools.tests.test_content_lint", result["python_modules"])
        self.assertIn("tools.tests.test_keyword_templates", result["python_modules"])
        self.assertIn("tools.tests.test_validate_content", result["python_modules"])
        self.assertIn("res://tests/unit/core", result["godot_dirs"])
        self.assertIn("res://tests/unit/sim/scenario_probe_test.gd", result["godot_files"])

    def test_compiled_live_decks_and_formats(self) -> None:
        for path in (
            "data/generations/gen-01/compiled/runtime/cards/industry.json",
            "data/generations/gen-01/manifest.json",
            "data/decks/industry_standard.json",
            "data/formats/standard.json",
        ):
            with self.subTest(path=path):
                result = test_select.select([path])
                self.assertFalse(result["full"], result["full_reasons"])
                self.assertEqual(set(result["content_steps"]), set(test_select.CONTENT_STEPS))
                self.assertIn("res://tests/unit/core", result["godot_dirs"])
                self.assertTrue(result["python_modules"])

    def test_schema_and_vocabulary_and_cost_model_map_all_content_modules(self) -> None:
        for path in (
            "data/schemas/source/card.schema.json",
            "data/content/effect-vocabulary.json",
            "data/sim/card-cost-model.json",
        ):
            with self.subTest(path=path):
                result = test_select.select([path])
                self.assertFalse(result["full"])
                expected_steps = set(test_select.CONTENT_STEPS)
                expected_modules = {f"tools.tests.{name}" for name in test_select.CONTENT_PY_MODULES}
                if path.startswith("data/schemas/"):
                    expected_steps.add("mechanic_lab")
                    expected_modules.add("tools.tests.test_mechanic_lab")
                self.assertEqual(set(result["content_steps"]), expected_steps)
                self.assertEqual(set(result["python_modules"]), expected_modules)
                self.assertEqual(
                    result["godot_dirs"],
                    ["res://tests/unit/architecture", "res://tests/unit/core"],
                )
                self.assertTrue(result["godot_smoke"])

    def test_mechanic_lab_mapping(self) -> None:
        for path in (
            "data/lab/source/cards/government/lab_gov_u_assessor.yaml",
            "data/lab/compiled/runtime/leaders.json",
        ):
            with self.subTest(path=path):
                lab = test_select.select([path])
                self.assertFalse(lab["full"])
                self.assertEqual(lab["content_steps"], ["mechanic_lab"])
                self.assertEqual(lab["python_modules"], ["tools.tests.test_mechanic_lab"])
                self.assertIn("res://tests/unit/sim/mechanic_lab_test.gd", lab["godot_files"])
        tool = test_select.select(["tools/mechanic_lab.py"])
        self.assertFalse(tool["full"])
        self.assertEqual(tool["content_steps"], ["mechanic_lab"])
        self.assertEqual(tool["python_modules"], ["tools.tests.test_mechanic_lab"])
        self.assertEqual(tool["py_compile_files"], ["tools/mechanic_lab.py"])
        gd_tool = test_select.select(["tools/mechanic_lab.gd"])
        self.assertFalse(gd_tool["full"])
        self.assertIn("res://tests/unit/sim/mechanic_lab_test.gd", gd_tool["godot_files"])
        lab_gd = test_select.select(["src/sim/mechanic_lab.gd"])
        self.assertIn("tools.tests.test_mechanic_lab", lab_gd["python_modules"])
        self.assertIn("res://tests/unit/sim", lab_gd["godot_dirs"])

    def test_visual_foundation_mapping(self) -> None:
        tokens = test_select.select(["data/visual/style/palette.json"])
        self.assertFalse(tokens["full"])
        self.assertEqual(tokens["content_steps"], ["visual_tokens"])
        self.assertIn("tools.tests.test_visual_tokens", tokens["python_modules"])
        typography = test_select.select(["data/visual/style/typography.json"])
        self.assertEqual(typography["content_steps"], ["visual_tokens"])
        generated_css = test_select.select(["site/assets/tokens.css"])
        self.assertEqual(generated_css["content_steps"], ["visual_tokens"])
        self.assertEqual(generated_css["python_modules"], ["tools.tests.test_visual_tokens"])
        tokens_gd = test_select.select(["src/ui/ui_tokens.gd"])
        self.assertIn("visual_tokens", tokens_gd["content_steps"])
        self.assertIn("tools.tests.test_visual_tokens", tokens_gd["python_modules"])
        self.assertIn("res://tests/unit/ui", tokens_gd["godot_dirs"])
        for path in ("data/visual/source/emblem/industry.yaml", "data/schemas/visual/asset-descriptor.schema.json"):
            with self.subTest(path=path):
                visual = test_select.select([path])
                self.assertFalse(visual["full"])
                self.assertEqual(visual["content_steps"], ["asset_build", "asset_lint"])
                for module in test_select.ASSET_TEST_MODULES:
                    self.assertIn(f"tools.tests.{module}", visual["python_modules"])
        for path in ("assets/fonts/IBMPlexSans-Regular.woff2", "site/assets/other.css"):
            with self.subTest(path=path):
                assets = test_select.select([path])
                self.assertFalse(assets["full"])
                self.assertEqual(assets["content_steps"], ["asset_build", "asset_lint"])
                self.assertIn("tools.tests.test_visual_fonts", assets["python_modules"])
        build_tokens = test_select.select(["tools/build_visual_tokens.py"])
        self.assertEqual(build_tokens["content_steps"], ["visual_tokens"])
        self.assertEqual(build_tokens["python_modules"], ["tools.tests.test_visual_tokens"])
        common = test_select.select(["tools/visual_common.py"])
        self.assertEqual(common["content_steps"], ["asset_build", "asset_lint"])
        for module in test_select.VISUAL_TEST_MODULES:
            self.assertIn(f"tools.tests.{module}", common["python_modules"])
        fonts = test_select.select(["tools/fetch_fonts.py"])
        self.assertEqual(fonts["python_modules"], ["tools.tests.test_visual_fonts"])
        support = test_select.select(["tools/tests/visual_test_support.py"])
        self.assertIn("tools.tests.test_visual_fonts", support["python_modules"])
        asset_new = test_select.select(["tools/asset_new.py"])
        self.assertIn("tools.tests.test_asset_new", asset_new["python_modules"])

    def test_sim_data_and_site(self) -> None:
        sim = test_select.select(["data/sim/release-requirements.json"])
        self.assertFalse(sim["full"])
        self.assertIn("tools.tests.test_balance_gate", sim["python_modules"])
        self.assertEqual(sim["content_steps"], [])
        site = test_select.select(["site/index.html"])
        self.assertFalse(site["full"])
        self.assertEqual(site["content_steps"], ["site"])
        self.assertEqual(site["python_modules"], ["tools.tests.test_site_cards"])

    def test_content_tool_mapping(self) -> None:
        result = test_select.select(["tools/content_compile.py"])
        self.assertFalse(result["full"])
        self.assertEqual(set(result["content_steps"]), set(test_select.CONTENT_STEPS))
        for module in (
            "tools.tests.test_content_compile",
            "tools.tests.test_content_lint",
            "tools.tests.test_keyword_templates",
            "tools.tests.test_validate_content",
        ):
            self.assertIn(module, result["python_modules"])
        self.assertEqual(result["py_compile_files"], ["tools/content_compile.py"])
        balance = test_select.select(["tools/balance_gate.py"])
        self.assertEqual(balance["python_modules"], ["tools.tests.test_balance_gate"])
        self.assertEqual(balance["content_steps"], [])
        site = test_select.select(["tools/build_site_cards.py"])
        self.assertEqual(site["python_modules"], ["tools.tests.test_site_cards"])
        self.assertEqual(site["content_steps"], ["site"])

    def test_tool_script_and_test_file_mapping(self) -> None:
        gd_tool = test_select.select(["tools/scenario_probe.gd"])
        self.assertFalse(gd_tool["full"])
        self.assertIn("res://tests/unit/sim/scenario_probe_test.gd", gd_tool["godot_files"])
        smoke = test_select.select(["tools/ci_smoke.gd"])
        self.assertTrue(smoke["godot_smoke"])
        changed_test = test_select.select(["tools/tests/test_content_compile.py"])
        self.assertEqual(changed_test["python_modules"], ["tools.tests.test_content_compile"])
        self.assertEqual(changed_test["py_compile_files"], ["tools/tests/test_content_compile.py"])
        helper = test_select.select(["tools/tests/content_fixtures.py"])
        self.assertIn("tools.tests.test_content_compile", helper["python_modules"])
        self.assertFalse(helper["full"])

    def test_unknown_tool_path_forces_full(self) -> None:
        for path in ("tools/brand_new_tool.py", "tools/unknown_script.gd", "tools/requirements-extra.txt"):
            with self.subTest(path=path):
                result = test_select.select([path])
                self.assertTrue(result["full"], path)

    def test_godot_test_and_fixture_paths(self) -> None:
        test_file = test_select.select(["tests/unit/ai/heuristic_bot_test.gd"])
        self.assertEqual(test_file["godot_files"], ["res://tests/unit/ai/heuristic_bot_test.gd"])
        self.assertEqual(test_file["format_files"], ["tests/unit/ai/heuristic_bot_test.gd"])
        helper = test_select.select(["tests/unit/core/alpha_dev_fixture.gd"])
        self.assertEqual(helper["godot_dirs"], ["res://tests/unit/core"])
        integration = test_select.select(["tests/integration/framework/run_tests_cli_test.gd"])
        self.assertEqual(integration["godot_files"], ["res://tests/integration/framework/run_tests_cli_test.gd"])
        runner_fixture = test_select.select(["tests/fixtures/runner/pass/pass_suite_test.gd"])
        self.assertIn("res://tests/unit/framework", runner_fixture["godot_dirs"])
        self.assertIn("res://tests/integration/framework", runner_fixture["godot_dirs"])
        other_fixture = test_select.select(["tests/fixtures/decks/standard_reset_24u_pass.json"])
        self.assertTrue(other_fixture["full"])
        self.assertTrue(test_select.select(["tests/run_tests.gd"])["full"])
        self.assertTrue(test_select.select(["tests/framework/test_case.gd"])["full"])

    def test_global_paths_force_full(self) -> None:
        for path in (
            "project.godot",
            ".gdformatrc",
            ".gdlintrc",
            "tools/ci.py",
            "tools/test_select.py",
            "tools/requirements-dev.txt",
            ".github/workflows/ci.yml",
            "tests/framework/probe_cache.gd",
        ):
            with self.subTest(path=path):
                result = test_select.select([path])
                self.assertTrue(result["full"], path)
                self.assertTrue(result["full_reasons"])

    def test_selection_is_deterministic_and_sorted(self) -> None:
        paths = [
            "src/ui/controller.gd",
            "tests/unit/ai/heuristic_bot_test.gd",
            "docs/a.md",
            "tools/content_lint.py",
            "src/core/engine.gd",
        ]
        forward = test_select.select(paths)
        reversed_result = test_select.select(list(reversed(paths)))
        self.assertEqual(forward, reversed_result)
        self.assertEqual(forward["changed"], sorted(paths))
        self.assertEqual(forward["python_modules"], sorted(forward["python_modules"]))

    def test_cli_prints_json_selection(self) -> None:
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            code = test_select.main(["--files", "src/ai/heuristic_bot.gd,docs/a.md"])
        self.assertEqual(code, 0)
        payload = json.loads(stdout.getvalue())
        self.assertEqual(payload["godot_dirs"], ["res://tests/unit/ai"])
        self.assertEqual(payload["changed"], ["docs/a.md", "src/ai/heuristic_bot.gd"])


if __name__ == "__main__":
    unittest.main()
