"""Tests for visual asset linting, provenance and budget gates (asset_lint.py).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import copy
import io
import json
import sys
import tempfile
import time
import unittest
from pathlib import Path
from typing import Any, Callable

TOOLS_DIR = Path(__file__).resolve().parents[1]
TESTS_DIR = Path(__file__).resolve().parent
for _dir in (TOOLS_DIR, TESTS_DIR):
    if str(_dir) not in sys.path:
        sys.path.insert(0, str(_dir))

import asset_build  # noqa: E402
import asset_lint  # noqa: E402
import asset_new  # noqa: E402
import visual_common as vc  # noqa: E402
from visual_test_support import (  # noqa: E402
    REPO_ROOT,
    add_art,
    make_fake_glb,
    make_fake_webp,
    make_mini_repo,
    write_file,
    write_json,
    write_text,
    write_yaml,
)


def _build_and_lint(root: Path) -> asset_lint.LintResult:
    asset_build.build(root)
    return asset_lint.lint(root, check_drift=True)


def _tamper_manifest(root: Path, mutate: Callable[[dict[str, Any]], None]) -> asset_lint.LintResult:
    manifest_path = root / vc.MANIFEST_PATH
    original = manifest_path.read_text(encoding="utf-8")
    manifest = json.loads(original)
    mutate(manifest)
    write_json(manifest_path, manifest)
    try:
        return asset_lint.lint(root, check_drift=False)
    finally:
        manifest_path.write_text(original, encoding="utf-8")


def _entry(manifest: dict[str, Any], asset_id: str) -> dict[str, Any]:
    return next(entry for entry in manifest["entries"] if entry["asset_id"] == asset_id)


def _ai_provenance(**overrides: Any) -> dict[str, Any]:
    prov: dict[str, Any] = {
        "source_kind": "ai_assisted",
        "tool": "ComfyUI",
        "tool_version": "0.3",
        "model": "FLUX.1 schnell",
        "model_revision": "sha256:test",
        "model_license_snapshot_url": "https://example.invalid/model-license@2026-12-28",
        "seed": 12345,
        "params": {"steps": 4, "aspect": "8:7"},
        "references": [],
        "master_location": "art-source/card_art/gov_u_tax_assessor/master.png",
        "human_edits": "Krita paint-over and crop",
        "reviewer": "coding-agent",
        "license": "pending-U-01",
        "terms_snapshot": "https://example.invalid/model-license@2026-12-28",
    }
    prov.update(overrides)
    return prov


PROMPT_TEXT = (
    "# Prompt - card_art.gov_u_tax_assessor\n\nSTYLE LOCK - Black-Plate Charter v1\n\nNEGATIVE:\ntext\n"
)


class AssetLintTests(unittest.TestCase):
    def test_accepted_budget_caps_match_review_decision(self) -> None:
        # Pure configuration test: reads one small JSON file, no asset scan.
        budgets = vc.load_budgets(REPO_ROOT)
        self.assertEqual(vc.validate_budgets_data(budgets), [])
        classes = budgets["budget_classes"]
        expected_caps = {
            "card_runtime_art": 24_000_000,
            "web_art": 9_000_000,
            "site_alpha": 12_000_000,
            "site_launch": 14_000_000,
            "tracked_repo_alpha": 70_000_000,
            "tracked_repo_launch": 90_000_000,
            "shell_env_fonts": 8_000_000,
            "standees_pilot": 1_000_000,
            "standees_full": 4_000_000,
            "vfx": 1_600_000,
            "audio": 2_000_000,
            "fonts": 800_000,
            "font_file": 120_000,
            "single_file": 1_000_000,
        }
        for key, cap in expected_caps.items():
            self.assertEqual(classes[key]["cap_bytes"], cap, key)
        self.assertEqual(budgets["vram_budgets_mib"]["ui_steady"], 64)
        self.assertEqual(budgets["vram_budgets_mib"]["with_standees"], 96)
        self.assertEqual(budgets["vram_budgets_mib"]["hard"], 128)
        card_rules = budgets["kinds"]["card_art"]["derivative_rules"]
        self.assertEqual((card_rules["runtime_small"]["width"], card_rules["runtime_small"]["height"]), (512, 448))
        self.assertEqual(card_rules["runtime_small"]["avg_cap_bytes"], 55_000)
        self.assertEqual(card_rules["runtime_small"]["hard_cap_bytes"], 90_000)
        self.assertEqual((card_rules["runtime_zoom"]["width"], card_rules["runtime_zoom"]["height"]), (1024, 896))
        self.assertEqual(card_rules["runtime_zoom"]["avg_cap_bytes"], 180_000)
        self.assertEqual(card_rules["runtime_zoom"]["hard_cap_bytes"], 260_000)
        self.assertEqual((card_rules["web_thumb"]["width"], card_rules["web_thumb"]["height"]), (320, 280))
        self.assertEqual(card_rules["web_thumb"]["avg_cap_bytes"], 25_000)
        self.assertEqual(card_rules["web_thumb"]["hard_cap_bytes"], 30_000)
        self.assertEqual((card_rules["web_dialog"]["width"], card_rules["web_dialog"]["height"]), (512, 448))
        self.assertEqual(card_rules["web_dialog"]["avg_cap_bytes"], 65_000)
        self.assertEqual(card_rules["web_dialog"]["hard_cap_bytes"], 90_000)
        self.assertEqual(budgets["kinds"]["font"]["derivative_rules"]["font"]["hard_cap_bytes"], 120_000)

    def test_placeholder_fixture_lint_stats_cli_determinism_and_zero_image_opens(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            asset_new.scaffold(root, kind="emblem", asset_id="charter_seal", status="placeholder")
            asset_new.scaffold(root, kind="ui", asset_id="card_back", status="placeholder")
            result = _build_and_lint(root)
            self.assertTrue(result.ok, result.errors)
            self.assertEqual(result.stats["entries"]["total"], 2)
            self.assertEqual(result.stats["entries"]["by_status"], {"placeholder": 2})
            self.assertEqual(result.stats["derivatives"]["count"], 0)
            self.assertEqual(result.stats["derivatives"]["bytes"], 0)
            self.assertEqual(result.stats["derivatives"]["image_files_checked"], 0)
            self.assertEqual(result.stats["budgets"]["fonts"]["bytes"], 18)
            self.assertEqual(result.stats["budgets"]["fonts"]["cap_bytes"], 800000)
            coverage = result.stats["content_coverage"]
            self.assertEqual(coverage["card_art"]["total"], 3)
            self.assertEqual(coverage["card_art"]["mapped"], 0)
            self.assertEqual(coverage["leader_art"]["total"], 1)
            self.assertEqual(coverage["doctrine_art"]["total"], 1)
            self.assertEqual(coverage["token_art"]["total"], 2)
            # Deterministic repeat: same errors/warnings/stats/render text.
            again = asset_lint.lint(root, check_drift=True)
            self.assertEqual(result.errors, again.errors)
            self.assertEqual(result.warnings, again.warnings)
            self.assertEqual(result.stats, again.stats)
            self.assertEqual(asset_lint.format_stats(result.stats), asset_lint.format_stats(again.stats))
            out = io.StringIO()
            err = io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                code = asset_lint.main(["--root", str(root), "--check", "--stats"])
            self.assertEqual(code, 0, err.getvalue())
            self.assertIn("Visual asset stats:", out.getvalue())
            self.assertIn("0 image file(s) header-checked", out.getvalue())
            self.assertIn("coverage card_art: mapped=0/3", out.getvalue())
            self.assertIn("fonts: 18 / 800000 bytes", out.getvalue())
            self.assertIn("Visual asset lint passed.", out.getvalue())

    def test_approved_and_published_art_pass_and_update_coverage(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor", status="approved")
            result = _build_and_lint(root)
            self.assertTrue(result.ok, result.errors)
            self.assertFalse(result.warnings)
            self.assertEqual(result.stats["derivatives"]["image_files_checked"], 2)
            coverage = result.stats["content_coverage"]["card_art"]
            self.assertEqual((coverage["mapped"], coverage["approved"], coverage["missing_descriptors"]), (1, 1, 2))
            add_art(root, "com_u_principal_receiver", status="published")
            result = _build_and_lint(root)
            self.assertTrue(result.ok, result.errors)
            self.assertEqual(result.stats["derivatives"]["image_files_checked"], 6)
            coverage = result.stats["content_coverage"]["card_art"]
            self.assertEqual((coverage["mapped"], coverage["approved"]), (2, 2))
            manifest = vc.load_json_file(root / vc.MANIFEST_PATH)
            published = _entry(manifest, "card_art.com_u_principal_receiver")
            self.assertEqual(
                [d["role"] for d in published["derivatives"]],
                ["runtime_small", "runtime_zoom", "web_dialog", "web_thumb"],
            )
            self.assertTrue(published["resolution"]["available"])

    def test_lint_detects_missing_tampered_and_malformed_derivative_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            self.assertTrue(_build_and_lint(root).ok)
            # Tamper manifest hash only (file unchanged) -> standalone lint catches mismatch.
            def tamper_sha(manifest: dict[str, Any]) -> None:
                _entry(manifest, "card_art.gov_u_tax_assessor")["derivatives"][0]["sha256"] = "0" * 64

            result = _tamper_manifest(root, tamper_sha)
            self.assertTrue(any("sha256 mismatch" in error for error in result.errors))
            # Tamper actual file: size/sha mismatch and rebuild needed.
            target = root / "assets/card_art/gen-01/art/gov_u_tax_assessor_512.webp"
            target.write_bytes(make_fake_webp(512, 448, 128))
            result = asset_lint.lint(root, check_drift=True)
            self.assertTrue(result.errors)
            self.assertTrue(any("out of date or tampered" in error for error in result.errors))
            result = asset_lint.lint(root, check_drift=False)
            self.assertTrue(any("sha256 mismatch" in error for error in result.errors))
            self.assertTrue(any("bytes mismatch" in error for error in result.errors))
            # Missing derivative file.
            asset_build.build(root)
            target.unlink()
            result = asset_lint.lint(root, check_drift=False)
            self.assertTrue(any("file does not exist" in error for error in result.errors))
            with self.assertRaises(asset_build.AssetBuildError):
                asset_build.compile_manifest(root)
            # Wrong image dimensions.
            target.write_bytes(make_fake_webp(640, 432, 64))
            with self.assertRaises(asset_build.AssetBuildError) as dims:
                asset_build.compile_manifest(root)
            self.assertIn("expected width 512", str(dims.exception))
            # Invalid magic bytes.
            target.write_bytes(b"not-an-image")
            with self.assertRaises(asset_build.AssetBuildError) as magic:
                asset_build.compile_manifest(root)
            self.assertIn("RIFF/WEBP", str(magic.exception))
            # Over the 90 KB per-file hard cap.
            target.write_bytes(make_fake_webp(512, 448, 90_001))
            with self.assertRaises(asset_build.AssetBuildError) as cap:
                asset_build.compile_manifest(root)
            self.assertIn("hard cap", str(cap.exception).lower())

    def test_lint_aggregate_budgets_repo_site_fonts_and_single_file(self) -> None:
        def lower_class(root: Path, class_key: str, cap: int) -> None:
            budgets_path = root / vc.BUDGETS_PATH
            budgets = json.loads(budgets_path.read_text(encoding="utf-8"))
            budgets["budget_classes"][class_key]["cap_bytes"] = cap
            budgets_path.write_text(json.dumps(budgets, indent=2) + "\n", encoding="utf-8")

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            lower_class(root, "card_runtime_art", 100)
            result = _build_and_lint(root)
            self.assertFalse(result.ok)
            self.assertTrue(any("card_runtime_art" in error and "exceeded" in error for error in result.errors))

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            lower_class(root, "tracked_repo_alpha", 10)
            result = _build_and_lint(root)
            self.assertTrue(any("tracked_repo_alpha" in error for error in result.errors))

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            write_file(root / "site/assets/large.bin", b"x" * 100)
            lower_class(root, "site_alpha", 50)
            result = _build_and_lint(root)
            self.assertTrue(any("site_alpha" in error for error in result.errors))

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            lower_class(root, "fonts", 10)
            result = _build_and_lint(root)
            self.assertTrue(any("fonts budget exceeded" in error for error in result.errors))

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            lower_class(root, "single_file", 10)
            result = _build_and_lint(root)
            self.assertTrue(any("single_file budget exceeded" in error for error in result.errors))

    def test_average_cap_breach_is_soft_warning_not_failure(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            budgets_path = root / vc.BUDGETS_PATH
            budgets = json.loads(budgets_path.read_text(encoding="utf-8"))
            budgets["kinds"]["card_art"]["derivative_rules"]["runtime_small"]["avg_cap_bytes"] = 10
            budgets_path.write_text(json.dumps(budgets, indent=2) + "\n", encoding="utf-8")
            add_art(root, "gov_u_tax_assessor")
            result = _build_and_lint(root)
            self.assertTrue(result.ok, result.errors)
            self.assertTrue(any("average cap soft warning" in warning for warning in result.warnings))

    def test_ai_assisted_policy_and_provenance_requirements(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(
                root,
                "gov_u_tax_assessor",
                status="approved",
                provenance=_ai_provenance(),
                prompt_text=PROMPT_TEXT,
            )
            result = _build_and_lint(root)
            self.assertTrue(result.ok, result.errors)
            manifest = vc.load_json_file(root / vc.MANIFEST_PATH)
            entry = _entry(manifest, "card_art.gov_u_tax_assessor")
            self.assertEqual(entry["provenance"]["source_kind"], "ai_assisted")
            self.assertEqual(entry["prompt_file"], "data/visual/prompts/card_art/gov_u_tax_assessor.md")
            # Remove the required prompt file.
            (root / "data/visual/prompts/card_art/gov_u_tax_assessor.md").unlink()
            result = asset_lint.lint(root, check_drift=False)
            self.assertTrue(any("prompt_file does not exist" in error for error in result.errors))
            # Missing required provenance field on manifest entry.
            def drop_model(manifest_data: dict[str, Any]) -> None:
                _entry(manifest_data, "card_art.gov_u_tax_assessor")["provenance"]["model"] = None

            result = _tamper_manifest(root, drop_model)
            self.assertTrue(any("requires 'model'" in error for error in result.errors))

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(
                root,
                "gov_u_tax_assessor",
                status="approved",
                provenance=_ai_provenance(human_edits=""),
                prompt_text=PROMPT_TEXT,
            )
            with self.assertRaises(asset_build.AssetBuildError) as missing:
                asset_build.compile_manifest(root)
            self.assertIn("human_edits", str(missing.exception))

    def test_ai_finals_forbidden_for_shell_emblems(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            write_file(root / "assets/ui/emblems/government.svg", b"<svg xmlns='http://www.w3.org/2000/svg'></svg>")
            descriptor = {
                "schema_version": 1,
                "asset_id": "emblem.government",
                "kind": "emblem",
                "id": "government",
                "status": "approved",
                "title": "Charter Gate",
                "faction": "government",
                "alt_text": "Charter Gate emblem",
                "style_version": vc.STYLE_VERSION,
                "provenance": _ai_provenance(license="pending-U-01"),
                "review": {"approved_by": "designer", "approved_on": "2026-12-28", "batch": "test"},
                "derivatives": [{"role": "runtime", "path": "res://assets/ui/emblems/government.svg"}],
            }
            write_yaml(root / "data/visual/source/emblem/government.yaml", descriptor)
            with self.assertRaises(asset_build.AssetBuildError) as forbidden:
                asset_build.compile_manifest(root)
            self.assertIn("AI-assisted finals are not allowed", str(forbidden.exception))

    def test_provenance_license_review_and_status_rules(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            self.assertTrue(_build_and_lint(root).ok)

            mutations = {
                "missing alt": lambda m: _entry(m, "card_art.gov_u_tax_assessor").update(alt_text=None),
                "missing reviewer": lambda m: _entry(m, "card_art.gov_u_tax_assessor")["review"].update(
                    approved_by=None
                ),
                "missing date": lambda m: _entry(m, "card_art.gov_u_tax_assessor")["review"].update(
                    approved_on=None
                ),
                "bad license": lambda m: _entry(m, "card_art.gov_u_tax_assessor")["provenance"].update(
                    license="CC-BY-NC-4.0"
                ),
                "missing source kind": lambda m: _entry(m, "card_art.gov_u_tax_assessor")["provenance"].update(
                    source_kind=None
                ),
                "missing license item": lambda m: _entry(m, "card_art.gov_u_tax_assessor")["provenance"].update(
                    source_kind="cc_by",
                    license="CC-BY-4.0",
                    attribution="Some Author",
                ),
            }
            expected_fragments = {
                "missing alt": "alt_text",
                "missing reviewer": "approved_by",
                "missing date": "approved_on",
                "bad license": "not allowlisted",
                "missing source kind": "source_kind",
                "missing license item": "not found in LICENSES.json",
            }
            for name, mutator in mutations.items():
                with self.subTest(name=name):
                    result = _tamper_manifest(root, mutator)
                    self.assertTrue(
                        any(expected_fragments[name] in error for error in result.errors),
                        result.errors,
                    )
                    asset_build.build(root)

    def test_required_role_and_third_party_license_ledger_rules(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            manifest_path = root / vc.MANIFEST_PATH
            asset_build.build(root)
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            entry = _entry(manifest, "card_art.gov_u_tax_assessor")
            entry["derivatives"] = [d for d in entry["derivatives"] if d["role"] != "runtime_zoom"]
            write_json(manifest_path, manifest)
            result = asset_lint.lint(root, check_drift=False)
            self.assertTrue(any("requires derivative role 'runtime_zoom'" in error for error in result.errors))

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            asset_build.build(root)
            ledger_path = root / vc.LICENSES_PATH
            ledger = json.loads(ledger_path.read_text(encoding="utf-8"))
            ledger["items"][0]["files"][0]["sha256"] = "0" * 64
            ledger_path.write_text(json.dumps(ledger, indent=2) + "\n", encoding="utf-8")
            result = asset_lint.lint(root, check_drift=False)
            self.assertTrue(any("sha256 mismatch" in error for error in result.errors))
            ledger["items"][0]["files"][0]["sha256"] = "0" * 64
            ledger["items"][0]["license_spdx"] = "CC-BY-NC-4.0"
            ledger_path.write_text(json.dumps(ledger, indent=2) + "\n", encoding="utf-8")
            result = asset_lint.lint(root, check_drift=False)
            self.assertTrue(any("forbidden licence marker" in error for error in result.errors))
            self.assertTrue(any("not in allowlist_spdx" in error for error in result.errors))

    def test_approved_font_fixture_validates_stat_hash_without_image_parsing(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            font_bytes = b"wOF2" + b"\x00" * 60
            font_path = root / "assets/fonts/TinyFixture.woff2"
            write_file(font_path, font_bytes)
            ledger_path = root / vc.LICENSES_PATH
            ledger = json.loads(ledger_path.read_text(encoding="utf-8"))
            item = ledger["items"][0]
            item["used_in"].append("assets/fonts/TinyFixture.woff2")
            item["files"].append(
                {
                    "path": "assets/fonts/TinyFixture.woff2",
                    "bytes": len(font_bytes),
                    "sha256": vc.sha256_bytes(font_bytes),
                }
            )
            write_json(ledger_path, ledger)
            descriptor = {
                "schema_version": 1,
                "asset_id": "font.fixture_tiny",
                "kind": "font",
                "id": "fixture_tiny",
                "status": "approved",
                "title": "Fixture Tiny",
                "style_version": vc.STYLE_VERSION,
                "provenance": {
                    "source_kind": "ofl",
                    "license": "OFL-1.1",
                    "license_item_id": "font.fixture_tiny",
                    "license_url": "https://openfontlicense.org/",
                    "terms_snapshot": "Synthetic fixture terms snapshot.",
                    "obtained_on": "2026-12-28",
                    "attribution": "Fixture Tiny (test fixture), OFL-1.1.",
                },
                "review": {"approved_by": "test", "approved_on": "2026-12-28", "batch": "fixture"},
                "derivatives": [{"role": "font", "path": "res://assets/fonts/TinyFixture.woff2"}],
            }
            write_yaml(root / "data/visual/source/font/fixture_tiny.yaml", descriptor)
            result = _build_and_lint(root)
            self.assertTrue(result.ok, result.errors)
            self.assertEqual(result.stats["derivatives"]["count"], 1)
            self.assertEqual(result.stats["derivatives"]["bytes"], len(font_bytes))
            self.assertEqual(result.stats["derivatives"]["image_files_checked"], 0)
            self.assertEqual(result.stats["budgets"]["fonts"]["bytes"], 18 + len(font_bytes))
            manifest = vc.load_json_file(root / vc.MANIFEST_PATH)
            entry = _entry(manifest, "font.fixture_tiny")
            self.assertEqual(entry["derivatives"][0]["format"], "woff2")
            self.assertIsNone(entry["derivatives"][0]["width"])
            self.assertEqual(entry["resolution"]["fallback"], "fallback_font_warn_once")

    def test_standee_kind_resolution_ai_policy_and_file_caps(self) -> None:
        def standee_descriptor(class_name: str, size: int) -> tuple[dict[str, Any], Path]:
            model_path = "res://assets/models/standees/industry_line_riveter.glb"
            return (
                {
                    "schema_version": 1,
                    "asset_id": "standee.industry_line_riveter",
                    "kind": "standee",
                    "id": "industry_line_riveter",
                    "status": "approved",
                    "title": "Industry Line Riveter",
                    "content_ids": ["ind_i_treadle_mill"],
                    "faction": "industry",
                    "standee_class": class_name,
                    "alt_text": "Chunky tabletop mini of an industry riveter crew.",
                    "style_version": vc.STYLE_VERSION,
                    "provenance": {
                        "source_kind": "original",
                        "tool": "Blender",
                        "tool_version": "4.5",
                        "human_edits": "kitbash and vertex paint",
                        "license": "pending-U-01",
                        "master_location": "art-source/standee/industry_line_riveter.blend",
                    },
                    "review": {"approved_by": "designer", "approved_on": "2026-12-28", "batch": "pilot"},
                    "derivatives": [{"role": "model", "path": model_path}],
                },
                root / "assets/models/standees/industry_line_riveter.glb",
            )

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            descriptor, model_path = standee_descriptor("line", 20_000)
            write_file(model_path, make_fake_glb(20_000))
            write_yaml(root / "data/visual/source/standee/industry_line_riveter.yaml", descriptor)
            result = _build_and_lint(root)
            self.assertTrue(result.ok, result.errors)
            manifest = vc.load_json_file(root / vc.MANIFEST_PATH)
            entry = _entry(manifest, "standee.industry_line_riveter")
            self.assertEqual(entry["standee_class"], "line")
            self.assertEqual(entry["content_ids"], ["ind_i_treadle_mill"])
            self.assertEqual(entry["content"]["content_kind"], "card")
            self.assertEqual(entry["resolution"]["fallback"], "2d_card")
            self.assertIn("hidden_face_down_skip", entry["resolution"]["chain"])
            self.assertEqual(result.stats["budgets"]["classes"]["standees"]["bytes"], 20_000)

        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            descriptor, model_path = standee_descriptor("token", 20_000)
            write_file(model_path, make_fake_glb(20_000))
            write_yaml(root / "data/visual/source/standee/industry_line_riveter.yaml", descriptor)
            with self.assertRaises(asset_build.AssetBuildError) as token_cap:
                asset_build.compile_manifest(root)
            self.assertIn("over hard cap 10000", str(token_cap.exception))

    def test_manifest_hidden_contract_legacy_ids_and_duplicate_detection(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            asset_build.build(root)
            result = _tamper_manifest(
                root, lambda m: m["presentation_contract"].update(hidden_face_down="allowed")
            )
            self.assertTrue(any("hidden/face-down resolution contract" in error for error in result.errors))

            result = _tamper_manifest(
                root, lambda m: m["content"].update(snapshot_sha256="0" * 64)
            )
            self.assertTrue(any("content snapshot is stale" in error for error in result.errors))

            def legacy_id(manifest: dict[str, Any]) -> None:
                entry = _entry(manifest, "card_art.gov_u_tax_assessor")
                entry["id"] = "ind_card_01"
                entry["asset_id"] = "card_art.ind_card_01"

            result = _tamper_manifest(root, legacy_id)
            self.assertTrue(any("legacy" in error for error in result.errors))

            def hidden_id(manifest: dict[str, Any]) -> None:
                entry = _entry(manifest, "card_art.gov_u_tax_assessor")
                entry["id"] = "face_down"
                entry["asset_id"] = "card_art.face_down"

            result = _tamper_manifest(root, hidden_id)
            self.assertTrue(any("hidden" in error for error in result.errors))

            def duplicate_entry(manifest: dict[str, Any]) -> None:
                manifest["entries"].append(copy.deepcopy(manifest["entries"][0]))

            result = _tamper_manifest(root, duplicate_entry)
            self.assertTrue(any("duplicate asset_id" in error for error in result.errors))

            def duplicate_path(manifest: dict[str, Any]) -> None:
                entry = _entry(manifest, "card_art.gov_u_tax_assessor")
                entry["derivatives"][1]["path"] = entry["derivatives"][0]["path"]

            result = _tamper_manifest(root, duplicate_path)
            self.assertTrue(any("already used" in error for error in result.errors))

            def bad_resolution(manifest: dict[str, Any]) -> None:
                _entry(manifest, "card_art.gov_u_tax_assessor")["resolution"]["available"] = False

            result = _tamper_manifest(root, bad_resolution)
            self.assertTrue(any("resolution.available" in error for error in result.errors))

    def test_placeholder_without_provenance_is_valid_and_cli_failure_exit(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            write_yaml(
                root / "data/visual/source/emblem/charter_seal.yaml",
                {
                    "schema_version": 1,
                    "asset_id": "emblem.charter_seal",
                    "kind": "emblem",
                    "id": "charter_seal",
                    "status": "placeholder",
                },
            )
            result = _build_and_lint(root)
            self.assertTrue(result.ok, result.errors)
            # Break the manifest and verify CLI exit code/messages.
            manifest_path = root / vc.MANIFEST_PATH
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["entries"][0]["status"] = "bogus"
            write_json(manifest_path, manifest)
            out = io.StringIO()
            err = io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                code = asset_lint.main(["--root", str(root), "--check", "--stats"])
            self.assertEqual(code, 1)
            self.assertIn("ERROR:", err.getvalue())
            self.assertNotIn("Visual asset lint passed.", out.getvalue())

    def test_pilot_without_provenance_fails_build(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            descriptor = {
                "schema_version": 1,
                "asset_id": "card_art.gov_u_tax_assessor",
                "kind": "card_art",
                "id": "gov_u_tax_assessor",
                "status": "pilot",
                "content_id": "gov_u_tax_assessor",
                "provenance": {"license": "pending-U-01"},
                "derivatives": [],
            }
            write_yaml(root / "data/visual/source/card_art/gov_u_tax_assessor.yaml", descriptor)
            with self.assertRaises(asset_build.AssetBuildError) as missing:
                asset_build.compile_manifest(root)
            self.assertIn("provenance.source_kind", str(missing.exception))


if __name__ == "__main__":
    unittest.main()
