"""Tests for the release balance gate evaluator and requirements config.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import copy
import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import balance_gate  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
FACTIONS = ["industry", "military", "commerce", "government", "underworld"]


def _passing_report() -> dict:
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
                    "total_actions": 1000,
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
                    "total_actions": 600,
                }
    cards = {}
    for i in range(75):
        card_id = f"card_{i:02d}"
        played = 20 if i < 20 else 4
        cards[card_id] = {
            "id": card_id,
            "faction": FACTIONS[i % 5],
            "type": "unit",
            "games_played": 20 if i < 20 else 4,
            "wins_when_played": 10 if i < 20 else 2,
            "losses_when_played": 10 if i < 20 else 2,
            "draws_when_played": 0,
        }
    leader_entries = {
        f"leader_{i}": {"id": f"leader_{i}", "games": 8, "wins": 4, "losses": 4, "draws": 0}
        for i in range(10)
    }
    doctrine_entries = {
        f"doctrine_{i}": {"id": f"doctrine_{i}", "games": 8, "wins": 4, "losses": 4, "draws": 0}
        for i in range(15)
    }
    scenario = {
        "ok": True,
        "errors": [],
        "cards": {f"card_{i:02d}": {"ok": True, "measured": True} for i in range(75)},
        "leaders": {f"leader_{i}": {"ok": True, "measured": True} for i in range(10)},
        "doctrines": {f"doctrine_{i}": {"ok": True, "measured": True} for i in range(15)},
        "abilities": {f"ability_{i}#0": {"measured": True} for i in range(96)},
        "mechanics": {
            "abilities_total": 96,
            "abilities_measured": 96,
            "ops_defined": ["deal_damage", "draw_cards"],
            "ops_exercised": ["deal_damage", "draw_cards"],
            "triggers_defined": ["attacked", "turn_started"],
            "triggers_exercised": ["attacked", "turn_started"],
            "scopes_defined": ["self", "opposing_unit"],
            "scopes_exercised": ["self", "opposing_unit"],
            "durations_defined": ["permanent"],
            "durations_exercised": ["permanent"],
        },
    }
    return {
        "ok": True,
        "error": "",
        "errors": [],
        "scenario_probe": scenario,
        "faction_matrix": {
            "ok": True,
            "errors": [],
            "games_requested": 170,
            "games_completed": 170,
            "games_finished": 170,
            "unfinished": 0,
            "draws": 0,
            "total_turns": 170 * 11,
            "factions": {f: {"id": f, "games": 58, "wins": 28, "losses": 28, "draws": 2} for f in FACTIONS},
            "matchups": matchups,
            "first_player": {"games": 170, "first_player_wins": 85, "second_player_wins": 85, "draws": 0},
            "mirror_first_player": {"games": 50, "first_player_wins": 25, "second_player_wins": 25, "draws": 0},
            "cards": cards,
            "coverage": {
                "cards_total": 75,
                "content_leaders": 10,
                "content_doctrines": 15,
            },
        },
        "leader_matrix": {
            "ok": True,
            "errors": [],
            "games_completed": 80,
            "games_finished": 80,
            "unfinished": 0,
            "draws": 0,
            "entries": leader_entries,
        },
        "doctrine_matrix": {
            "ok": True,
            "errors": [],
            "games_completed": 120,
            "games_finished": 120,
            "unfinished": 0,
            "draws": 0,
            "entries": doctrine_entries,
        },
    }


class BalanceRequirementsConfigTests(unittest.TestCase):
    def test_repository_config_loads_expected_requirements(self) -> None:
        config = balance_gate.load_config()
        self.assertEqual(config["schema_version"], 1)
        ids = {req["id"] for req in config["requirements"]}
        for expected in (
            "simulation_integrity",
            "content_coverage",
            "minimum_sample",
            "faction_win_rate",
            "matchup_win_rate",
            "first_player_win_rate",
            "mirror_first_player_win_rate",
            "game_length",
            "leader_win_rate",
            "doctrine_win_rate",
            "card_win_rate",
        ):
            self.assertIn(expected, ids)
        for req in config["requirements"]:
            self.assertIn("kind", req)
            self.assertIn("description", req)


class BalanceGateEvaluatorTests(unittest.TestCase):
    def setUp(self) -> None:
        self.config = balance_gate.load_config()
        self.report = _passing_report()

    def _evaluate(self, report: dict | None = None) -> dict:
        return balance_gate.evaluate_requirements(report or self.report, self.config)

    def _by_id(self, gate: dict, req_id: str) -> dict:
        for item in gate["requirements"]:
            if item["id"] == req_id:
                return item
        self.fail(f"missing requirement result {req_id}")

    def test_balanced_report_passes_every_requirement(self) -> None:
        gate = self._evaluate()
        self.assertTrue(gate["ok"], gate["failed_required"])
        self.assertEqual(gate["failed_required"], [])
        self.assertEqual(len(gate["requirements"]), len(self.config["requirements"]))
        for item in gate["requirements"]:
            self.assertTrue(item["passed"], f"{item['id']}: {item['summary']}")
            self.assertIn("description", item)

    def test_simulation_errors_and_unfinished_games_fail_integrity(self) -> None:
        report = copy.deepcopy(self.report)
        report["errors"] = [{"error": "UNFINISHED"}]
        report["faction_matrix"]["unfinished"] = 1
        report["leader_matrix"]["errors"] = [{"error": "UNFINISHED"}]
        gate = self._evaluate(report)
        self.assertFalse(gate["ok"])
        integrity = self._by_id(gate, "simulation_integrity")
        self.assertFalse(integrity["passed"])
        self.assertIn("simulation_integrity", gate["failed_required"])

    def test_scenario_coverage_fails_on_unmeasured_ability_or_missing_op(self) -> None:
        report = copy.deepcopy(self.report)
        scenario = report["scenario_probe"]
        scenario["abilities"]["ability_0#0"]["measured"] = False
        scenario["mechanics"]["ops_exercised"] = ["deal_damage"]
        scenario["cards"].pop("card_00")
        gate = self._evaluate(report)
        coverage = self._by_id(gate, "content_coverage")
        self.assertFalse(coverage["passed"])
        self.assertIn("content_coverage", gate["failed_required"])

    def test_faction_and_matchup_skew_fail(self) -> None:
        report = copy.deepcopy(self.report)
        fm = report["faction_matrix"]
        # Industry wins all cross-faction games as seat 0 in its pairings.
        for other in FACTIONS[1:]:
            fm["matchups"][f"industry_vs_{other}"]["seat0_wins"] = 6
            fm["matchups"][f"industry_vs_{other}"]["seat1_wins"] = 0
            fm["matchups"][f"{other}_vs_industry"]["seat1_wins"] = 6
            fm["matchups"][f"{other}_vs_industry"]["seat0_wins"] = 0
        gate = self._evaluate(report)
        self.assertFalse(self._by_id(gate, "faction_win_rate")["passed"])
        self.assertFalse(self._by_id(gate, "matchup_win_rate")["passed"])

    def test_first_player_and_game_length_fail_out_of_band(self) -> None:
        report = copy.deepcopy(self.report)
        fm = report["faction_matrix"]
        fm["first_player"]["first_player_wins"] = 120
        fm["first_player"]["second_player_wins"] = 50
        fm["mirror_first_player"]["first_player_wins"] = 40
        fm["mirror_first_player"]["second_player_wins"] = 10
        fm["total_turns"] = 170 * 25
        gate = self._evaluate(report)
        self.assertFalse(self._by_id(gate, "first_player_win_rate")["passed"])
        self.assertFalse(self._by_id(gate, "mirror_first_player_win_rate")["passed"])
        self.assertFalse(self._by_id(gate, "game_length")["passed"])

    def test_roster_skew_and_small_samples_fail(self) -> None:
        report = copy.deepcopy(self.report)
        report["leader_matrix"]["entries"]["leader_0"].update({"wins": 8, "losses": 0})
        report["leader_matrix"]["entries"]["leader_1"].update({"wins": 2, "losses": 1, "draws": 5})
        report["doctrine_matrix"]["entries"]["doctrine_0"].update({"wins": 0, "losses": 8})
        gate = self._evaluate(report)
        leader_result = self._by_id(gate, "leader_win_rate")
        doctrine_result = self._by_id(gate, "doctrine_win_rate")
        self.assertFalse(leader_result["passed"])
        self.assertFalse(doctrine_result["passed"])
        self.assertIn("leader_1", leader_result["summary"])
        self.assertIn("doctrine_0", doctrine_result["summary"])

    def test_card_win_rate_requires_sample_and_flags_outliers(self) -> None:
        report = copy.deepcopy(self.report)
        cards = report["faction_matrix"]["cards"]
        cards["card_00"].update({"wins_when_played": 20, "losses_when_played": 0})
        gate = self._evaluate(report)
        card_result = self._by_id(gate, "card_win_rate")
        self.assertFalse(card_result["passed"])
        self.assertIn("card_00", card_result["summary"])
        # Insufficient eligible card sample also fails.
        report2 = copy.deepcopy(self.report)
        for i in range(9, 75):
            report2["faction_matrix"]["cards"][f"card_{i:02d}"].update(
                {"games_played": 19, "wins_when_played": 9, "losses_when_played": 10}
            )
        gate2 = self._evaluate(report2)
        self.assertFalse(self._by_id(gate2, "card_win_rate")["passed"])

    def test_markdown_and_cli_report_evaluation(self) -> None:
        gate = self._evaluate()
        md = balance_gate.render_gate_markdown(gate, {"profile": "release", "seed": 1, "bot": "heuristic"})
        self.assertIn("Status: **PASS**", md)
        self.assertIn("faction_win_rate", md)
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            report_path = tmp_path / "balance-report.json"
            report_path.write_text(json.dumps(self.report), encoding="utf-8")
            exit_code = balance_gate.main(["--report", str(report_path), "--out-dir", str(tmp_path / "out")])
            self.assertEqual(exit_code, 0)
            payload = json.loads((tmp_path / "out" / "balance-gate.json").read_text(encoding="utf-8"))
            self.assertTrue(payload["ok"])
            self.assertTrue((tmp_path / "out" / "balance-gate.md").exists())

    def test_cli_returns_nonzero_for_failing_report(self) -> None:
        report = copy.deepcopy(self.report)
        report["faction_matrix"]["total_turns"] = 170 * 30
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            report_path = tmp_path / "balance-report.json"
            report_path.write_text(json.dumps(report), encoding="utf-8")
            exit_code = balance_gate.main(["--report", str(report_path), "--out-dir", str(tmp_path / "out")])
            self.assertEqual(exit_code, 1)
            payload = json.loads((tmp_path / "out" / "balance-gate.json").read_text(encoding="utf-8"))
            self.assertFalse(payload["ok"])
            self.assertIn("game_length", payload["failed_required"])


if __name__ == "__main__":
    unittest.main()
