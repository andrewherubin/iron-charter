"""Tests for the isolated mechanic lab lane (WP0.1) and its CLI.

Run from the repository root:
    python -m unittest tools.tests.test_mechanic_lab -v
"""

from __future__ import annotations

import contextlib
import io
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import content_compile  # noqa: E402
import content_io  # noqa: E402
import content_lint  # noqa: E402
import mechanic_lab  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
LAB_ID = mechanic_lab.LAB_GENERATION_ID


def _copy_lab_repo(destination: Path) -> Path:
    shutil.copytree(REPO_ROOT / "data" / "schemas", destination / "data" / "schemas")
    (destination / "data" / "content").mkdir(parents=True)
    shutil.copy2(
        REPO_ROOT / "data" / "content" / "effect-vocabulary.json",
        destination / "data" / "content" / "effect-vocabulary.json",
    )
    (destination / "data" / "sim").mkdir(parents=True)
    shutil.copy2(
        REPO_ROOT / "data" / "sim" / "card-cost-model.json",
        destination / "data" / "sim" / "card-cost-model.json",
    )
    shutil.copytree(REPO_ROOT / "data" / "lab", destination / "data" / "lab")
    return destination


def _capture_main(argv: list[str]) -> tuple[int, str, str]:
    stdout = io.StringIO()
    stderr = io.StringIO()
    with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
        code = mechanic_lab.main(argv)
    return code, stdout.getvalue(), stderr.getvalue()


class MechanicLabRepositoryTests(unittest.TestCase):
    def test_lab_source_compiles_and_compiled_bundle_is_current(self) -> None:
        bundle, files = content_compile.compile_source(REPO_ROOT, LAB_ID)
        self.assertEqual([diag.render() for diag in bundle.diagnostics], [])
        self.assertEqual(len(bundle.cards), 10)
        self.assertEqual(len(bundle.leaders), 2)
        self.assertEqual(len(bundle.doctrines), 2)
        self.assertEqual(len(bundle.decks), 2)
        self.assertIn("data/lab/compiled/manifest.json", files)
        self.assertIn("data/lab/compiled/design-index.json", files)
        self.assertEqual(content_compile.check_compiled_outputs(REPO_ROOT, LAB_ID, files), [])
        manifest = json.loads(files["data/lab/compiled/manifest.json"])
        self.assertEqual(manifest["generation"], LAB_ID)
        self.assertEqual(manifest["counts"]["cards"], 10)
        design_index = json.loads(files["data/lab/compiled/design-index.json"])
        entry = design_index["entries"]["lab_gov_u_notary"]
        self.assertIn("lab_token_creation", entry["design"]["mechanics"])
        # Lab ids are namespaced and lab content is never accepted live content.
        for card in bundle.cards:
            self.assertTrue(str(card["id"]).startswith("lab_"))
            self.assertEqual(card["generation"], LAB_ID)
        for item in bundle.raw_items:
            if item.get("schema_valid") and isinstance(item.get("data"), dict):
                self.assertNotEqual(item["data"].get("status"), "accepted")
        code, stdout, _ = _capture_main(["compile", "--check"])
        self.assertEqual(code, 0)
        self.assertIn("up to date", stdout)

    def test_lab_lint_profile_passes_and_lab_formats_decks_validate(self) -> None:
        self.assertEqual(mechanic_lab.lint_lab(REPO_ROOT), [])
        code, stdout, stderr = _capture_main(["lint"])
        self.assertEqual(code, 0, stderr)
        self.assertIn("profile=lab", stdout)
        formats_dir = REPO_ROOT / "data" / "lab" / "formats"
        format_def = json.loads((formats_dir / "lab_skirmish.json").read_text(encoding="utf-8"))
        self.assertEqual(format_def["generation"], LAB_ID)
        self.assertEqual(format_def["id"], "lab_skirmish")
        decks_dir = REPO_ROOT / "data" / "lab" / "compiled" / "dev" / "decks"
        decks = [json.loads(path.read_text(encoding="utf-8")) for path in sorted(decks_dir.glob("*.json"))]
        self.assertEqual({deck["generation"] for deck in decks}, {LAB_ID})
        for deck in decks:
            self.assertEqual(deck["format"], "lab_skirmish")
            self.assertEqual(sum(int(entry["count"]) for entry in deck["cards"]), 20)
        # Live gen-01 compiled source is untouched and contains no lab ids.
        live_bundle, live_files = content_compile.compile_source(REPO_ROOT)
        self.assertEqual([diag.render() for diag in live_bundle.diagnostics], [])
        self.assertEqual(content_compile.check_compiled_outputs(REPO_ROOT, "gen-01", live_files), [])
        live_cards = content_io.load_cards(REPO_ROOT / "data" / "generations" / "gen-01")
        self.assertFalse(any(str(card["id"]).startswith("lab_") for card in live_cards))
        live_formats = sorted(path.stem for path in (REPO_ROOT / "data" / "formats").glob("*.json"))
        self.assertEqual(live_formats, ["solo_starter", "standard"])

    def test_lab_lint_profile_exempts_pool_shape_but_keeps_vocab_rules(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = _copy_lab_repo(Path(temp_dir))
            set_path = content_compile.source_dir(root, LAB_ID) / "set.yaml"
            lab_set = content_compile.load_yaml_file(set_path)
            lab_set["pool_targets"] = {
                "cards_total": {"min": 1, "max": 1},
                "per_faction_cards": {"min": 1, "max": 1},
            }
            set_path.write_text(content_compile.dump_yaml_text(lab_set), encoding="utf-8", newline="\n")
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(mechanic_lab.main(["compile", "--root", str(root)]), 0)
            # Lab profile skips the gen-01 pool-shape/count/kinds/cross-exemplar targets.
            self.assertEqual(content_lint.lint_source(root, LAB_ID, profile="lab"), [])
            release_codes = {
                issue.code for issue in content_lint.lint_source(root, LAB_ID, profile="release")
            }
            self.assertTrue(
                any(code.startswith("POOL_") for code in release_codes),
                f"release profile should flag lab pool shape: {sorted(release_codes)}",
            )
            # Reserved/banned vocabulary is still rejected in the lab profile.
            bad_card = content_compile.source_dir(root, LAB_ID) / "cards" / "government" / "lab_gov_u_bad.yaml"
            bad_card.write_text(
                content_compile.dump_yaml_text(
                    {
                        "id": "lab_gov_u_bad",
                        "name": "Mandate",
                        "set": "lab",
                        "status": "experimental",
                        "faction": "government",
                        "type": "unit",
                        "tier": "tier_1",
                        "stats": {"power": 1, "toughness": 1},
                        "design": {"intent": "Fixtures must still reject banned vocabulary."},
                    }
                ),
                encoding="utf-8",
                newline="\n",
            )
            bad_codes = {issue.code for issue in content_lint.lint_source(root, LAB_ID, profile="lab")}
            self.assertIn("BANNED_VOCABULARY", bad_codes)
            self.assertFalse(any(code.startswith("POOL_") for code in bad_codes))

    def test_lab_check_cli_detects_stale_compiled_output_in_temp_copy(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = _copy_lab_repo(Path(temp_dir))
            self.assertEqual(mechanic_lab.main(["compile", "--check", "--root", str(root)]), 0)
            self.assertEqual(mechanic_lab.main(["lint", "--root", str(root)]), 0)
            self.assertEqual(mechanic_lab.main(["check", "--root", str(root)]), 0)
            card_path = (
                content_compile.source_dir(root, LAB_ID) / "cards" / "government" / "lab_gov_u_notary.yaml"
            )
            card = content_compile.load_yaml_file(card_path)
            card["design"]["intent"] = "Tampered source text invalidates the compiled design index."
            card_path.write_text(content_compile.dump_yaml_text(card), encoding="utf-8", newline="\n")
            code, _, stderr = _capture_main(["compile", "--check", "--root", str(root)])
            self.assertEqual(code, 1)
            self.assertIn("STALE_COMPILED", stderr)
            self.assertEqual(mechanic_lab.main(["check", "--root", str(root)]), 1)

    def test_report_renders_summary_from_sim_json(self) -> None:
        sample = {
            "ok": True,
            "generation": LAB_ID,
            "content_hash": "sha256:test",
            "harness": {"seed_base": 7, "bot": "heuristic", "bot_options": {}},
            "scorecard": {
                "games": 1,
                "metrics": {
                    "turns": {"mean": 12.0, "median": 12.0, "p90": 12.0},
                    "player_turns": {"mean": 12.0, "p90": 12.0},
                    "end_reasons": {"life_zero": 1},
                    "stalled_turn_share": 0.1,
                    "turns_without_attack_share": 0.2,
                    "units_deployed_per_player_game": 3.0,
                    "processed_per_own_turn": 0.5,
                    "attacks_per_game": 8.0,
                    "blocks_per_game": 5.0,
                    "blocks": {"block_assignments": 5, "chump_blocks": 1, "chump_block_share": 0.2},
                    "combat_damage_share": 1.0,
                    "effect_damage_share": 0.0,
                    "life_loss_share": 0.0,
                    "prompts_per_player_turn": 1.0,
                    "decisions_per_player_turn": 1.0,
                    "option_telemetry": {"development_turns_ge2_share": 1.0},
                },
                "mechanics": {"by_tag": {"lab_token_creation": {"fires": 2, "games_with_fire": 1, "fire_rate": 1.0}}},
                "advisory": {"status": "pass", "checks": [{"id": "turns_mean", "status": "pass", "value": 12.0, "note": "ok"}]},
            },
        }
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            mechanic_lab.render_scorecard_summary(sample)
        text = stdout.getvalue()
        self.assertIn("Mechanic lab scorecard", text)
        self.assertIn("advisory_status=pass", text)
        self.assertIn("lab_token_creation", text)
        self.assertIn("[pass] turns_mean", text)


if __name__ == "__main__":
    unittest.main()
