"""Tests for the deck-space Python wrapper/rendering and CLI smoke checks.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import deck_space_report  # noqa: E402

REPO_ROOT = TOOLS_DIR.parent


def _find_godot() -> str | None:
    env = os.environ.get("GODOT_BIN", "").strip()
    if env:
        candidate = Path(env)
        if candidate.is_file():
            return str(candidate)
        found = shutil.which(env)
        if found:
            return found
    for name in ("godot", "godot4"):
        found = shutil.which(name)
        if found:
            return found
    return None


class DeckSpaceReportTests(unittest.TestCase):
    def test_render_counts_markdown(self) -> None:
        report = {
            "workflow": "deck_space_counts",
            "tool_version": "deckspace.v1",
            "content_hash": "abc",
            "formats": {
                "solo_starter": {
                    "ok": True,
                    "totals": {
                        "mono_card_vectors": 5,
                        "mono_configurations": 20,
                        "coalition_pairs": 0,
                        "coalition_card_vectors": 0,
                        "coalition_configurations": 0,
                        "total_card_vectors": 5,
                        "total_configurations": 20,
                    },
                    "mono": {
                        "industry": {
                            "card_vectors": 1,
                            "leader_doctrine_pairs": 4,
                            "configurations": 4,
                        }
                    },
                    "coalitions": {},
                }
            },
        }
        md = deck_space_report.render_markdown(report)
        self.assertIn("# Deck-Space Census", md)
        self.assertIn("Mono configurations", md)
        self.assertIn("industry", md)
        self.assertIn("| 20 |", md)

    def test_render_audit_and_starter_markdown(self) -> None:
        audit = {
            "workflow": "unfair_deck_audit",
            "format": "solo",
            "status": "UNFAIR_FLAG",
            "evaluator_mode": "synthetic",
            "content_hash": "abc",
            "status_counts": {"OK": 0, "WATCH": 0, "UNFAIR_FLAG": 1, "DEGENERATE_FLAG": 0},
            "seeds": {"base": 1},
            "search": {"budget_evaluations": 1, "evaluations_completed": 1},
            "flags": [
                {
                    "flag_id": "F-001",
                    "label": "UNFAIR_FLAG",
                    "severity": "hard",
                    "type": "dominance",
                    "deck_hash": "abcdef",
                    "reasons": ["dominance:field_lower_ci=0.9>0.6"],
                    "reproduce_command": "python tools/deck_space.py audit --format solo",
                }
            ],
            "decks": [
                {
                    "deck_id": "x",
                    "source": "sample",
                    "label": "UNFAIR_FLAG",
                    "metrics": {
                        "games": 20,
                        "wins": 19,
                        "win_rate": 0.95,
                        "ci95": [0.76, 0.99],
                        "avg_turns": 12.0,
                    },
                    "reasons": ["dominance:field_lower_ci=0.9>0.6"],
                    "static_risks": [],
                }
            ],
            "traces": [{"child_hash": "abcdef"}],
            "limitations": ["bounded search"],
        }
        md = deck_space_report.render_markdown(audit)
        self.assertIn("Overall status: **UNFAIR_FLAG**", md)
        self.assertIn("F-001", md)
        self.assertIn("bounded search", md)
        starter = {
            "workflow": "starter_selection",
            "format": "solo_starter",
            "proposal_status": "Proposed",
            "content_hash": "abc",
            "candidate_space": {"total_candidates": 20},
            "recommended": {
                "industry": {
                    "leader": "ind_leader_1",
                    "doctrine": "ind_doctrine_1",
                    "deck_id": "x",
                    "deck_hash": "abcdef",
                    "games": 20,
                    "win_rate": 0.5,
                    "score": 1.03,
                }
            },
            "candidates": [
                {
                    "faction": "industry",
                    "leader": "ind_leader_1",
                    "doctrine": "ind_doctrine_1",
                    "status": "recommended",
                    "metrics": {
                        "games": 20,
                        "wins": 10,
                        "win_rate": 0.5,
                        "ci95": [0.3, 0.7],
                    },
                    "score": 1.03,
                    "reasons": [],
                }
            ],
            "notes": ["proposed"],
        }
        md_starter = deck_space_report.render_markdown(starter)
        self.assertIn("Starter-Deck Candidate Report", md_starter)
        self.assertIn("Recommended", md_starter)
        self.assertIn("ind_leader_1", md_starter)
        sample = {
            "workflow": "deck_space_sample",
            "format": "solo",
            "primary_faction": "industry",
            "seeds": [1],
            "content_hash": "abc",
            "decks": [
                {
                    "deck_id": "d",
                    "seed": 1,
                    "deck_hash": "abcdef",
                    "leader": "l",
                    "doctrine": "d",
                    "features": {"mv_mean": 2.4, "model_points_total": 230.0},
                    "deck_def": {"cards": [{"card": "c", "count": 40}]},
                }
            ],
        }
        self.assertIn("Deck-Space Sample", deck_space_report.render_markdown(sample))
        features = {
            "workflow": "deck_space_features",
            "deck_hash": "abc",
            "validation": {"ok": True},
            "features": {
                "feature_version": "deckspace.v1",
                "size": 40,
                "tier_counts": {"tier_1": 20},
                "type_counts": {},
                "mv_mean": 2.6,
            },
        }
        self.assertIn("Deck Features", deck_space_report.render_markdown(features))


class DeckSpaceConfigTests(unittest.TestCase):
    def test_requirements_and_archetypes_shapes(self) -> None:
        req = json.loads((REPO_ROOT / "data" / "sim" / "deck-space-requirements.json").read_text(encoding="utf-8"))
        self.assertEqual(req["status"], "Proposed")
        self.assertIn("thresholds", req)
        self.assertIn("search", req)
        for key in [
            "field_lower_ci_flag",
            "field_win_rate_flag_point",
            "matchup_floor_flag",
            "avg_turns_degenerate",
            "deck_out_share_flag",
        ]:
            self.assertIn(key, req["thresholds"])
        arch = json.loads((REPO_ROOT / "data" / "sim" / "deck-archetypes.json").read_text(encoding="utf-8"))
        self.assertIsInstance(arch.get("recipes"), list)
        self.assertGreaterEqual(len(arch["recipes"]), 3)
        for recipe in arch["recipes"]:
            self.assertTrue(recipe.get("id"))
            self.assertIsInstance(recipe.get("constraints"), dict)
            self.assertTrue(recipe["constraints"])
        # The Proposed solo format must not be committed under data/formats yet (DS-U3).
        self.assertFalse((REPO_ROOT / "data" / "formats" / "solo.json").exists())


@unittest.skipUnless(_find_godot(), "Godot 4.8 binary not available (set GODOT_BIN)")
class DeckSpaceCliSmokeTests(unittest.TestCase):
    def _run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        command = [sys.executable, str(TOOLS_DIR / "deck_space.py"), *args]
        env = os.environ.copy()
        godot = _find_godot()
        if godot:
            env.setdefault("GODOT_BIN", godot)
        return subprocess.run(
            command,
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            env=env,
        )

    def test_cli_counts_audit_and_features_smoke(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ic_ds_cli_") as tmp:
            tmp_dir = Path(tmp)
            counts_out = tmp_dir / "counts.json"
            counts_md = tmp_dir / "counts.md"
            proc = self._run_cli(
                "counts",
                "--format",
                "solo_starter",
                "--format",
                "standard",
                "--factions",
                "industry",
                "--out",
                str(counts_out),
                "--markdown",
                str(counts_md),
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            counts = json.loads(counts_out.read_text(encoding="utf-8"))
            self.assertEqual(set(counts["formats"].keys()), {"solo_starter", "standard"})
            # Exact reset-alpha census for Industry (mono). Full 5-faction
            # coalition-space counting is available but intentionally not part
            # of the default smoke test's time budget.
            census = counts["formats"]["solo_starter"]
            self.assertEqual(census["totals"]["mono_card_vectors"], 495)
            self.assertEqual(census["totals"]["total_card_vectors"], 495)
            self.assertEqual(census["totals"]["total_configurations"], 1980)
            self.assertEqual(census["factions"], ["industry"])
            standard_census = counts["formats"]["standard"]
            self.assertEqual(standard_census["totals"]["mono_card_vectors"], 2056210)
            self.assertEqual(standard_census["totals"]["total_card_vectors"], 2056210)
            self.assertEqual(standard_census["totals"]["total_configurations"], 8224840)
            self.assertEqual(standard_census["factions"], ["industry"])
            self.assertTrue(counts_md.exists())
            counts_md_text = counts_md.read_text(encoding="utf-8")
            self.assertIn("Mono configurations", counts_md_text)
            self.assertIn("## standard", counts_md_text)
            self.assertIn("## solo_starter", counts_md_text)

            features_out = tmp_dir / "features.json"
            proc = self._run_cli(
                "features",
                "--deck",
                str(REPO_ROOT / "data" / "decks" / "industry_standard.json"),
                "--out",
                str(features_out),
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            features = json.loads(features_out.read_text(encoding="utf-8"))
            self.assertEqual(len(features["deck_hash"]), 64)
            self.assertEqual(features["features"]["size"], 40)
            self.assertEqual(
                features["features"]["tier_counts"],
                {"tier_1": 19, "tier_2": 12, "tier_3": 9},
            )
            self.assertTrue(features["validation"]["ok"])

            sample_out = tmp_dir / "sample.json"
            proc = self._run_cli(
                "sample",
                "--format",
                "solo",
                "--faction",
                "industry",
                "--count",
                "2",
                "--seed",
                "9",
                "--recipe",
                '{"tier_counts":{"tier_3":8}}',
                "--out",
                str(sample_out),
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            sample = json.loads(sample_out.read_text(encoding="utf-8"))
            self.assertEqual(len(sample["decks"]), 2)
            for deck in sample["decks"]:
                self.assertEqual(deck["features"]["tier_counts"]["tier_3"], 8)
                self.assertEqual(sum(c["count"] for c in deck["deck_def"]["cards"]), 40)

            audit_out = tmp_dir / "audit.json"
            audit_md = tmp_dir / "audit.md"
            proc = self._run_cli(
                "audit",
                "--format",
                "solo",
                "--evaluator",
                "synthetic",
                "--factions",
                "industry",
                "--sources",
                "preset,sample",
                "--budget-evaluations",
                "2",
                "--restarts",
                "1",
                "--generations",
                "1",
                "--offspring-per-generation",
                "1",
                "--sample-decks-per-faction",
                "1",
                "--games-per-opponent",
                "5",
                "--seed",
                "123",
                "--out",
                str(audit_out),
                "--markdown",
                str(audit_md),
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            audit = json.loads(audit_out.read_text(encoding="utf-8"))
            self.assertTrue(audit["ok"])
            self.assertEqual(audit["workflow"], "unfair_deck_audit")
            self.assertEqual(audit["format"], "solo")
            self.assertEqual(len(audit["decks"]), 2)
            self.assertLessEqual(audit["search"]["evaluations_completed"], 2)
            for deck in audit["decks"]:
                self.assertIn(deck["label"], {"OK", "WATCH", "UNFAIR_FLAG", "DEGENERATE_FLAG"})
                self.assertEqual(len(deck["deck_hash"]), 64)
                self.assertEqual(sum(c["count"] for c in deck["deck_def"]["cards"]), 40)
            self.assertIn(audit["status"], {"OK", "WATCH", "UNFAIR_FLAG", "DEGENERATE_FLAG"})
            self.assertTrue(audit_md.exists())
            self.assertIn("Overall status", audit_md.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
