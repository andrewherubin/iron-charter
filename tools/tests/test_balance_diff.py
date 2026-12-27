"""Deterministic tests for tools/balance_diff.py."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import balance_diff  # noqa: E402

FACTIONS = ["industry", "military", "commerce", "government", "underworld"]


def _minimal_report(
    *,
    industry_wins: int = 30,
    industry_decided: int = 60,
    deck_out_games: int = 2,
    content_hash: str = "sha256:content",
    turns: int = 11,
) -> dict:
    matchups = {}
    for a in FACTIONS:
        for b in FACTIONS:
            if a == b:
                matchups[f"{a}_vs_{b}"] = {
                    "faction_0": a,
                    "faction_1": b,
                    "games": 10,
                    "seat0_wins": 5,
                    "seat1_wins": 5,
                    "draws": 0,
                    "total_turns": 110,
                    "total_actions": 500,
                }
            else:
                matchups[f"{a}_vs_{b}"] = {
                    "faction_0": a,
                    "faction_1": b,
                    "games": 6,
                    "seat0_wins": 3,
                    "seat1_wins": 3,
                    "draws": 0,
                    "total_turns": 66,
                    "total_actions": 300,
                }
    # Set industry cross-faction record for deterministic faction/matchup metrics.
    # Eight ordered cells involve industry (4 opponents x 2 seat orders).
    cells = []
    for other in FACTIONS[1:]:
        cells.append((matchups[f"industry_vs_{other}"], True))
        cells.append((matchups[f"{other}_vs_industry"], False))
    base_games, rem_games = divmod(industry_decided, 8)
    remaining_wins = industry_wins
    for idx, (cell, industry_is_seat0) in enumerate(cells):
        games = base_games + (1 if idx < rem_games else 0)
        wins = min(remaining_wins, games)
        remaining_wins -= wins
        losses = games - wins
        if industry_is_seat0:
            cell["seat0_wins"] = wins
            cell["seat1_wins"] = losses
        else:
            cell["seat1_wins"] = wins
            cell["seat0_wins"] = losses
        cell["games"] = games
    assert remaining_wins == 0
    report = {
        "ok": True,
        "schema_version": 2,
        "content_hash": content_hash,
        "engine_hash": "sha256:engine",
        "bot_policy": {"id": "heuristic", "version": "heuristic/v2", "hash": "sha256:bot"},
        "seed_bank": {"id": "dev-a", "master_seed": 1000},
        "formats": {
            "1v1": {
                "format": "1v1",
                "faction_matrix": {
                    "ok": True,
                    "format": "1v1",
                    "player_count": 2,
                    "games_completed": 160,
                    "games_finished": 160,
                    "unfinished": 0,
                    "draws": 0,
                    "total_turns": turns * 160,
                    "end_reasons": {"life_zero": 160 - deck_out_games, "empty_deck_draw": deck_out_games},
                    "deck_out_games": deck_out_games,
                    "turn_stats": {
                        "count": 160,
                        "mean": turns,
                        "median": turns,
                        "p90": turns + 3,
                        "max": turns + 5,
                        "stdev": 2.0,
                        "histogram": {str(turns): 160},
                    },
                    "factions": {
                        f: {"id": f, "games": 60, "wins": 30, "losses": 30, "draws": 0} for f in FACTIONS
                    },
                    "matchups": matchups,
                    "teams": {},
                    "first_player": {
                        "games": 160,
                        "first_player_wins": 80,
                        "second_player_wins": 80,
                        "draws": 0,
                    },
                    "mirror_first_player": {
                        "games": 50,
                        "first_player_wins": 25,
                        "second_player_wins": 25,
                        "draws": 0,
                    },
                    "cards": {
                        "card_a": {
                            "wins_when_played": 10,
                            "losses_when_played": 10,
                            "draws_when_played": 0,
                            "games_played": 20,
                            "games_drawn": 30,
                        }
                    },
                },
                "leader_matrix": {
                    "entries": {
                        "leader_a": {"games": 8, "wins": 4, "losses": 4, "draws": 0},
                    }
                },
                "doctrine_matrix": {
                    "entries": {
                        "doctrine_a": {"games": 8, "wins": 4, "losses": 4, "draws": 0},
                    }
                },
            }
        },
    }
    return report


class BalanceDiffTests(unittest.TestCase):
    def test_compare_reports_extracts_metrics_and_ci_deltas(self) -> None:
        before = _minimal_report()
        after = _minimal_report(industry_wins=38, industry_decided=60, deck_out_games=4, turns=12)
        diff = balance_diff.compare_reports(before, after)
        self.assertTrue(diff["metadata"]["comparable"])
        self.assertTrue(diff["metadata"]["provenance_checked"])
        self.assertEqual(diff["metadata"]["differences"], [])
        metrics = diff["metrics"]
        faction_key = "1v1:faction_non_mirror:industry"
        self.assertIn(faction_key, metrics)
        faction = metrics[faction_key]
        self.assertEqual(faction["before"]["decided"], 60)
        self.assertAlmostEqual(faction["before"]["rate"], 0.5)
        self.assertAlmostEqual(faction["after"]["rate"], 38 / 60)
        self.assertAlmostEqual(faction["delta"], 38 / 60 - 0.5)
        self.assertIsNotNone(faction["delta_ci95"])
        self.assertLess(faction["delta_ci95"][0], faction["delta"])
        self.assertGreater(faction["delta_ci95"][1], faction["delta"])
        deck = metrics["1v1:deck_out:all"]
        self.assertAlmostEqual(deck["before"]["rate"], 2 / 160)
        self.assertAlmostEqual(deck["after"]["rate"], 4 / 160)
        turns = metrics["1v1:avg_turns:all"]
        self.assertEqual(turns["before"]["value"], 11)
        self.assertEqual(turns["after"]["value"], 12)
        self.assertAlmostEqual(turns["delta"], 1.0)
        self.assertIn("1v1:matchup:industry_vs_military", metrics)
        self.assertIn("1v1:leader:leader_a", metrics)
        self.assertIn("1v1:card:card_a", metrics)
        self.assertEqual(metrics["1v1:card:card_a"]["before"]["games_drawn"], 30)

    def test_metadata_mismatch_marks_incomparable(self) -> None:
        before = _minimal_report(content_hash="sha256:old")
        after = _minimal_report(content_hash="sha256:new")
        diff = balance_diff.compare_reports(before, after)
        self.assertFalse(diff["metadata"]["comparable"])
        self.assertEqual(diff["metadata"]["differences"], ["content_hash"])
        md = balance_diff.render_diff_markdown(diff)
        self.assertIn("Provenance comparable: **no", md)

    def test_metadata_absent_reports_are_unknown_not_rejected(self) -> None:
        before = _minimal_report()
        after = _minimal_report()
        for report in (before, after):
            for key in ("content_hash", "engine_hash", "harness_hash", "bot_policy"):
                report.pop(key, None)
        diff = balance_diff.compare_reports(before, after)
        self.assertFalse(diff["metadata"]["provenance_checked"])
        self.assertTrue(diff["metadata"]["comparable"])

    def test_regression_flags_only_confirmed_or_clear_cases(self) -> None:
        before = _minimal_report(deck_out_games=1)
        after = _minimal_report(deck_out_games=12)
        diff = balance_diff.compare_reports(before, after)
        findings = balance_diff.find_regressions(diff, threshold=0.03)
        kinds = {finding["metric_key"] for finding in findings}
        self.assertIn("1v1:deck_out:all", kinds)
        # Small/noisy delta should not be flagged as confirmed regression.
        tiny = balance_diff.compare_reports(_minimal_report(), _minimal_report(deck_out_games=2, turns=11))
        self.assertEqual(balance_diff.find_regressions(tiny, threshold=0.03), [])

    def test_band_exit_regression(self) -> None:
        before = _minimal_report(industry_wins=30, industry_decided=60)  # 50%
        after = _minimal_report(industry_wins=51, industry_decided=60)  # 85%
        diff = balance_diff.compare_reports(before, after)
        findings = balance_diff.find_regressions(diff, threshold=0.03)
        self.assertTrue(any(f["kind"] == "band_exit" for f in findings))

    def test_paired_records_mcnemar_and_turns(self) -> None:
        before = [
            {
                "seed": 1,
                "format": "1v1",
                "matrix": "faction_matrix",
                "seats": [
                    {"seat": 0, "faction": "industry", "team": ""},
                    {"seat": 1, "faction": "military", "team": ""},
                ],
                "winning_seats": [0],
                "turns": 12,
            },
            {
                "seed": 2,
                "format": "1v1",
                "matrix": "faction_matrix",
                "seats": [
                    {"seat": 0, "faction": "industry", "team": ""},
                    {"seat": 1, "faction": "military", "team": ""},
                ],
                "winning_seats": [0],
                "turns": 10,
            },
        ]
        after = [
            {
                "seed": 1,
                "format": "1v1",
                "matrix": "faction_matrix",
                "seats": [
                    {"seat": 0, "faction": "industry", "team": ""},
                    {"seat": 1, "faction": "military", "team": ""},
                ],
                "winning_seats": [1],
                "turns": 11,
            },
            {
                "seed": 2,
                "format": "1v1",
                "matrix": "faction_matrix",
                "seats": [
                    {"seat": 0, "faction": "industry", "team": ""},
                    {"seat": 1, "faction": "military", "team": ""},
                ],
                "winning_seats": [0],
                "turns": 13,
            },
            {
                "seed": 99,
                "format": "1v1",
                "matrix": "faction_matrix",
                "seats": [],
                "winning_seats": [],
                "turns": 0,
            },
        ]
        paired = balance_diff.compare_paired_records(before, after)
        self.assertEqual(paired["matched"], 2)
        self.assertEqual(paired["unmatched_after"], 1)
        seat0 = paired["entities"]["seat:0"]
        self.assertEqual(seat0["b"], 1)
        self.assertEqual(seat0["c"], 0)
        self.assertAlmostEqual(seat0["delta"], -0.5)
        faction = paired["entities"]["faction:industry"]
        self.assertEqual(faction["b"], 1)
        self.assertEqual(faction["c"], 0)
        self.assertIsNotNone(paired["turns"])
        self.assertEqual(paired["turns"]["changed_count"], 2)
        self.assertAlmostEqual(paired["turns"]["delta"], 1.0)

    def test_snapshot_and_cli_round_trip(self) -> None:
        report = _minimal_report()
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            before_path = tmp_path / "before.json"
            after_path = tmp_path / "after.json"
            before_path.write_text(json.dumps(report), encoding="utf-8")
            after = _minimal_report(industry_wins=38, industry_decided=60)
            after_path.write_text(json.dumps(after), encoding="utf-8")
            out_dir = tmp_path / "diff"
            exit_code = balance_diff.main(
                ["--before", str(before_path), "--after", str(after_path), "--out-dir", str(out_dir)]
            )
            self.assertEqual(exit_code, 0)
            payload = json.loads((out_dir / "balance-diff.json").read_text(encoding="utf-8"))
            self.assertEqual(payload["kind"], "balance-diff")
            md = (out_dir / "balance-diff.md").read_text(encoding="utf-8")
            self.assertIn("Provenance comparable", md)
            baseline_path = tmp_path / "baseline.json"
            exit_code = balance_diff.main(["--snapshot", str(before_path), "--out", str(baseline_path)])
            self.assertEqual(exit_code, 0)
            baseline = json.loads(baseline_path.read_text(encoding="utf-8"))
            self.assertEqual(baseline["kind"], "balance-baseline")
            self.assertEqual(baseline["content_hash"], "sha256:content")
            self.assertIn("1v1:faction_non_mirror:industry", baseline["metrics"])
            self.assertNotIn("formats", baseline)

    def test_cli_fail_on_regression_returns_one(self) -> None:
        before = _minimal_report(deck_out_games=1)
        after = _minimal_report(deck_out_games=12)
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            before_path = tmp_path / "before.json"
            after_path = tmp_path / "after.json"
            before_path.write_text(json.dumps(before), encoding="utf-8")
            after_path.write_text(json.dumps(after), encoding="utf-8")
            exit_code = balance_diff.main(
                [
                    "--before",
                    str(before_path),
                    "--after",
                    str(after_path),
                    "--fail-on-regression",
                ]
            )
            self.assertEqual(exit_code, 1)


if __name__ == "__main__":
    unittest.main()
