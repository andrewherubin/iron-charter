"""Tests for the Gen-1 YAML card/definition scaffolder (RESET-19).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))
TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

import card_new  # noqa: E402
import content_compile  # noqa: E402
import content_lint  # noqa: E402
from content_fixtures import copy_tiny_content_repo  # noqa: E402
from repo_snapshot import repo_bundle  # noqa: E402
from test_content_compile import (  # noqa: E402
    compiled_path,
    read_json,
)

REPO_ROOT = Path(__file__).resolve().parents[2]


class CardNewTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self._temp_dir.name)
        copy_tiny_content_repo(self.root)

    def tearDown(self) -> None:
        self._temp_dir.cleanup()

    def _run(self, *args: str) -> tuple[int, str, str]:
        stdout = io.StringIO()
        stderr = io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            exit_code = card_new.main(["--root", str(self.root), *args])
        return exit_code, stdout.getvalue(), stderr.getvalue()

    def test_slug_and_id_derivation_are_stable(self) -> None:
        self.assertEqual(card_new.slugify("Tax Assessor"), "tax_assessor")
        self.assertEqual(card_new.slugify("  Rivet-Apprentice!! 2 "), "rivet_apprentice_2")
        self.assertEqual(card_new.slugify("7th Column"), "c_7th_column")
        self.assertEqual(
            card_new.derive_id(kind="card", name="Tax Assessor", faction="government", card_type="unit"),
            "gov_u_tax_assessor",
        )
        self.assertEqual(
            card_new.derive_id(
                kind="card", name="Tax Assessor", faction="government", card_type="unit"
            ),
            card_new.derive_id(
                kind="card", name="Tax Assessor", faction="government", card_type="unit"
            ),
        )
        self.assertEqual(
            card_new.derive_id(kind="leader", name="Ward Captain", faction="government"),
            "gov_l_ward_captain",
        )
        self.assertEqual(
            card_new.derive_id(kind="doctrine", name="Civic Ledger", faction="government"),
            "gov_d_civic_ledger",
        )
        self.assertEqual(card_new.derive_id(kind="keyword", name="Relay Call"), "relay_call")
        self.assertEqual(card_new.derive_id(kind="token", name="Citizen"), "citizen_token")
        self.assertEqual(card_new.derive_id(kind="token", name="Relay Token"), "relay_token")

    def test_scaffold_card_compiles_and_lints_with_design_metadata(self) -> None:
        exit_code, stdout, stderr = self._run(
            "--faction",
            "government",
            "--type",
            "unit",
            "--name",
            "Tax Collector",
        )
        self.assertEqual(exit_code, 0, stderr)
        self.assertIn("gov_u_tax_collector", stdout)
        path = content_compile.source_dir(self.root) / "cards" / "government" / "gov_u_tax_collector.yaml"
        self.assertTrue(path.is_file())
        data = content_compile.load_yaml_file(path)
        self.assertEqual(data["id"], "gov_u_tax_collector")
        self.assertEqual(data["status"], "draft")
        self.assertEqual(data["set"], "core")
        self.assertEqual(data["design"]["intent"], "Draft unit concept for government.")
        self.assertIn("assumptions", data["design"])
        self.assertEqual(data["design"]["source_decision"], "unassigned")
        self.assertEqual(data["stats"], {"power": 1, "toughness": 1})
        # Scaffolded file is canonical YAML and lints clean.
        self.assertEqual(content_compile.format_sources(self.root, "gen-01", check=True), [])
        self.assertEqual(content_lint.lint_source(self.root), [])
        # Compile: draft lands in dev bundle only, manifest records status draft.
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        dev = read_json(compiled_path(self.root, "dev", "cards", "government.json"))
        ids = [card["id"] for card in dev]
        self.assertIn("gov_u_tax_collector", ids)
        runtime = read_json(compiled_path(self.root, "runtime", "cards", "government.json"))
        self.assertNotIn("gov_u_tax_collector", [card["id"] for card in runtime])
        manifest = read_json(compiled_path(self.root, "manifest.json"))
        entry = next(e for e in manifest["entries"]["cards"] if e["id"] == "gov_u_tax_collector")
        self.assertEqual(entry["status"], "draft")
        design_index = read_json(compiled_path(self.root, "design-index.json"))
        self.assertEqual(design_index["entries"]["gov_u_tax_collector"]["status"], "draft")

    def test_scaffold_all_kinds_and_card_types_compile_and_lint(self) -> None:
        # Both launch token profiles now exist in repository source; remove one in
        # the temp copy so the token scaffolder still exercises creating it.
        existing_token = content_compile.source_dir(self.root) / "tokens" / "conscript_token.yaml"
        if existing_token.is_file():
            existing_token.unlink()
        requests = [
            ("--type", "unit", "--faction", "military", "--name", "Line Holder"),
            ("--type", "infrastructure", "--faction", "industry", "--name", "Work Bench"),
            ("--type", "directive", "--faction", "government", "--name", "Public Notice"),
            ("--type", "operation", "--faction", "underworld", "--name", "Quiet Favor"),
            ("--kind", "leader", "--faction", "commerce", "--name", "Market Warden"),
            ("--kind", "doctrine", "--faction", "government", "--name", "Civic Ledger Two"),
            ("--kind", "keyword", "--name", "Relay Call"),
            ("--kind", "token", "--name", "Conscript"),
        ]
        for args in requests:
            with self.subTest(args=args):
                exit_code, stdout, stderr = self._run(*args)
                self.assertEqual(exit_code, 0, f"{stderr}\n{stdout}")
        # Formatting is canonical for generated files.
        self.assertEqual(content_compile.format_sources(self.root, "gen-01", check=True), [])
        issues = content_lint.lint_source(self.root)
        self.assertEqual([issue.render() for issue in issues], [])
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        manifest = read_json(compiled_path(self.root, "manifest.json"))
        card_ids = {entry["id"] for entry in manifest["entries"]["cards"]}
        self.assertTrue(
            {
                "mil_u_line_holder",
                "ind_i_work_bench",
                "gov_x_public_notice",
                "und_o_quiet_favor",
            }.issubset(card_ids)
        )
        self.assertIn("com_l_market_warden", {e["id"] for e in manifest["entries"]["leaders"]})
        self.assertIn("gov_d_civic_ledger_two", {e["id"] for e in manifest["entries"]["doctrines"]})
        self.assertIn("relay_call", {e["id"] for e in manifest["entries"]["keywords"]})
        self.assertIn("conscript_token", {e["id"] for e in manifest["entries"]["tokens"]})

    def test_dual_faction_scaffold_uses_dual_id_and_folder(self) -> None:
        exit_code, stdout, stderr = self._run(
            "--type",
            "unit",
            "--faction",
            "government",
            "--secondary-faction",
            "industry",
            "--name",
            "Joint Inspector",
        )
        self.assertEqual(exit_code, 0, stderr)
        self.assertIn("dual_u_joint_inspector", stdout)
        path = content_compile.source_dir(self.root) / "cards" / "dual_faction" / "dual_u_joint_inspector.yaml"
        self.assertTrue(path.is_file())
        data = content_compile.load_yaml_file(path)
        self.assertEqual(data["factions"], ["government", "industry"])
        self.assertEqual(content_lint.lint_source(self.root), [])
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        dual = read_json(compiled_path(self.root, "dev", "cards", "dual_faction.json"))
        self.assertEqual([card["id"] for card in dual], ["dual_u_joint_inspector"])

    def test_duplicate_ids_and_names_are_rejected(self) -> None:
        exit_code, _stdout, stderr = self._run(
            "--faction", "government", "--type", "unit", "--name", "Duplicate Probe"
        )
        self.assertEqual(exit_code, 0, stderr)
        # Same derived id / name fails.
        exit_code, _stdout, stderr = self._run(
            "--faction", "government", "--type", "unit", "--name", "Duplicate Probe"
        )
        self.assertEqual(exit_code, 1)
        self.assertIn("already exists", stderr)
        # Same explicit id with a different name fails.
        exit_code, _stdout, stderr = self._run(
            "--faction",
            "government",
            "--type",
            "unit",
            "--name",
            "Another Probe",
            "--id",
            "gov_u_duplicate_probe",
        )
        self.assertEqual(exit_code, 1)
        self.assertIn("already exists", stderr)
        # Existing repository sample id cannot be reused.
        exit_code, _stdout, stderr = self._run(
            "--faction",
            "government",
            "--type",
            "unit",
            "--name",
            "Reused Sample",
            "--id",
            "gov_u_tax_assessor",
        )
        self.assertEqual(exit_code, 1)
        self.assertIn("already exists", stderr)
        # Duplicate display name across factions fails before writing.
        exit_code, _stdout, stderr = self._run(
            "--faction", "military", "--type", "unit", "--name", "Tax Assessor"
        )
        self.assertEqual(exit_code, 1)
        self.assertIn("display name", stderr)

    def test_explicit_id_and_required_argument_validation(self) -> None:
        cases = [
            (["--faction", "government", "--type", "unit", "--name", "Bad Id", "--id", "Bad_ID"], "snake_case"),
            (
                ["--faction", "government", "--type", "unit", "--name", "Mismatch", "--id", "mil_u_mismatch"],
                "must start with",
            ),
            (["--type", "unit", "--name", "No Faction"], "--faction is required"),
            (["--faction", "government", "--name", "No Type"], "--type is required"),
            (["--kind", "keyword", "--name", "Bad Faction", "--faction", "government"], "not valid"),
        ]
        for args, expected in cases:
            with self.subTest(args=args):
                exit_code, _stdout, stderr = self._run(*args)
                self.assertEqual(exit_code, 1)
                self.assertIn(expected, stderr)
        # Explicit valid id succeeds and experimental status is honored.
        exit_code, _stdout, stderr = self._run(
            "--faction",
            "government",
            "--type",
            "unit",
            "--name",
            "Custom Identifier",
            "--id",
            "gov_u_custom_ident",
            "--status",
            "experimental",
            "--intent",
            "Custom intent note.",
            "--source-decision",
            "reset-test",
        )
        self.assertEqual(exit_code, 0, stderr)
        data = content_compile.load_yaml_file(
            content_compile.source_dir(self.root) / "cards" / "government" / "gov_u_custom_ident.yaml"
        )
        self.assertEqual(data["status"], "experimental")
        self.assertEqual(data["design"]["intent"], "Custom intent note.")
        self.assertEqual(data["design"]["source_decision"], "reset-test")

    def test_dry_run_prints_yaml_without_writing(self) -> None:
        stdout = io.StringIO()
        stderr = io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            exit_code = card_new.main(
                [
                    "--root",
                    str(self.root),
                    "--faction",
                    "industry",
                    "--type",
                    "unit",
                    "--name",
                    "Dry Run Body",
                    "--dry-run",
                ]
            )
        self.assertEqual(exit_code, 0, stderr.getvalue())
        parsed = content_compile.load_yaml_text(stdout.getvalue())
        self.assertEqual(parsed["id"], "ind_u_dry_run_body")
        self.assertFalse(
            (
                content_compile.source_dir(self.root)
                / "cards"
                / "industry"
                / "ind_u_dry_run_body.yaml"
            ).exists()
        )

    def test_repository_source_unchanged_by_scaffolder_tests(self) -> None:
        # Sanity: the shared repo source remains lint clean after test suite operations.
        self.assertEqual(content_lint.lint_source(REPO_ROOT, bundle=repo_bundle()), [])


if __name__ == "__main__":
    unittest.main()
