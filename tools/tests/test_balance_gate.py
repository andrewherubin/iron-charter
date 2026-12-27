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
    report = {
        "ok": True,
        "error": "",
        "errors": [],
        "scenario_probe": scenario,
        "faction_matrix": {
            "ok": True,
            "format": "1v1",
            "player_count": 2,
            "errors": [],
            "games_requested": 170,
            "games_completed": 170,
            "games_finished": 170,
            "unfinished": 0,
            "draws": 0,
            "total_turns": 170 * 11,
            "factions": {f: {"id": f, "games": 58, "wins": 28, "losses": 28, "draws": 2} for f in FACTIONS},
            "matchups": matchups,
            "teams": {},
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
            "format": "1v1",
            "errors": [],
            "games_completed": 80,
            "games_finished": 80,
            "unfinished": 0,
            "draws": 0,
            "entries": leader_entries,
        },
        "doctrine_matrix": {
            "ok": True,
            "format": "1v1",
            "errors": [],
            "games_completed": 120,
            "games_finished": 120,
            "unfinished": 0,
            "draws": 0,
            "entries": doctrine_entries,
        },
    }
    report["formats"] = {
        "1v1": {
            "format": "1v1",
            "ok": True,
            "error": "",
            "errors": [],
            "faction_matrix": report["faction_matrix"],
            "leader_matrix": report["leader_matrix"],
            "doctrine_matrix": report["doctrine_matrix"],
        },
        "2v2": _passing_team_matrix("2v2"),
        "3v3": _passing_team_matrix("3v3"),
        "ffa3": _passing_ffa_matrix("ffa3", 3),
        "ffa4": _passing_ffa_matrix("ffa4", 4),
        "ffa5": _passing_ffa_matrix("ffa5", 5),
        "ffa6": _passing_ffa_matrix("ffa6", 6),
    }
    return report


def _passing_ffa_matrix(format_id: str, players: int) -> dict:
    games = 60
    faction_games = games * players // 5
    leader_games = games * players // 10
    doctrine_games = games * players // 15
    cards = {}
    card_wins = games // players
    for i in range(75):
        card_id = f"card_{i:02d}"
        cards[card_id] = {
            "id": card_id,
            "faction": FACTIONS[i % 5],
            "type": "unit",
            "games_played": games,
            "wins_when_played": card_wins,
            "losses_when_played": games - card_wins,
            "draws_when_played": 0,
        }
    leaders = {
        f"leader_{i}": {
            "id": f"leader_{i}",
            "name": f"Leader {i}",
            "faction": FACTIONS[i % 5],
            "games": leader_games,
            "wins": 6,
            "losses": leader_games - 6,
            "draws": 0,
        }
        for i in range(10)
    }
    doctrines = {
        f"doctrine_{i}": {
            "id": f"doctrine_{i}",
            "name": f"Doctrine {i}",
            "faction": FACTIONS[i % 5],
            "games": doctrine_games,
            "wins": 4,
            "losses": doctrine_games - 4,
            "draws": 0,
        }
        for i in range(15)
    }
    first_wins = games // players
    return {
        "format": format_id,
        "ok": True,
        "errors": [],
        "faction_matrix": {
            "ok": True,
            "format": format_id,
            "player_count": players,
            "errors": [],
            "games_requested": games,
            "games_completed": games,
            "games_finished": games,
            "unfinished": 0,
            "draws": 0,
            "total_turns": games * 8 * players,
            "factions": {
                f: {
                    "id": f,
                    "games": faction_games,
                    "wins": 12,
                    "losses": faction_games - 12,
                    "draws": 0,
                }
                for f in FACTIONS
            },
            "teams": {},
            "matchups": {},
            "leaders": leaders,
            "doctrines": doctrines,
            "first_player": {
                "games": games,
                "first_player_wins": first_wins,
                "second_player_wins": games - first_wins,
                "draws": 0,
            },
            "mirror_first_player": {"games": 0, "first_player_wins": 0, "second_player_wins": 0, "draws": 0},
            "cards": cards,
            "coverage": {
                "cards_total": 75,
                "content_leaders": 10,
                "content_doctrines": 15,
            },
        },
    }


def _passing_team_matrix(format_id: str) -> dict:
    if format_id == "2v2":
        team_pairs = [
            ("industry", "military"),
            ("industry", "commerce"),
            ("industry", "government"),
            ("industry", "underworld"),
            ("military", "commerce"),
            ("military", "government"),
            ("military", "underworld"),
            ("commerce", "government"),
            ("commerce", "underworld"),
            ("government", "underworld"),
        ]
        players = 4
        faction_games = 48
        leader_games = 24
        doctrine_games = 16
        total_turns = 60 * 8 * players
    else:
        team_pairs = []
        for i, a in enumerate(FACTIONS):
            for j in range(i + 1, len(FACTIONS)):
                for k in range(j + 1, len(FACTIONS)):
                    team_pairs.append((a, FACTIONS[j], FACTIONS[k]))
        players = 6
        faction_games = 72
        leader_games = 36
        doctrine_games = 24
        total_turns = 60 * 8 * players
    teams = {}
    matchups = {}
    for idx, comp in enumerate(team_pairs):
        key = "+".join(sorted(comp))
        teams[key] = {
            "id": key,
            "factions": sorted(comp),
            "games": 12,
            "wins": 6,
            "losses": 6,
            "draws": 0,
        }
        opponent = "+".join(sorted(team_pairs[(idx + 1) % len(team_pairs)]))
        matchups[f"{key}_vs_{opponent}"] = {
            "team_0": key,
            "team_1": opponent,
            "games": 6,
            "team0_wins": 3,
            "team1_wins": 3,
            "draws": 0,
            "total_turns": 6 * 8 * players,
            "total_actions": 6 * 100,
        }
    cards = {}
    for i in range(75):
        card_id = f"card_{i:02d}"
        cards[card_id] = {
            "id": card_id,
            "faction": FACTIONS[i % 5],
            "type": "unit",
            "games_played": 20 if i < 20 else 4,
            "wins_when_played": 10 if i < 20 else 2,
            "losses_when_played": 10 if i < 20 else 2,
            "draws_when_played": 0,
        }
    leaders = {
        f"leader_{i}": {
            "id": f"leader_{i}",
            "name": f"Leader {i}",
            "faction": FACTIONS[i % 5],
            "games": leader_games,
            "wins": leader_games // 2,
            "losses": leader_games // 2,
            "draws": 0,
        }
        for i in range(10)
    }
    doctrines = {
        f"doctrine_{i}": {
            "id": f"doctrine_{i}",
            "name": f"Doctrine {i}",
            "faction": FACTIONS[i % 5],
            "games": doctrine_games,
            "wins": doctrine_games // 2,
            "losses": doctrine_games // 2,
            "draws": 0,
        }
        for i in range(15)
    }
    return {
        "format": format_id,
        "ok": True,
        "errors": [],
        "faction_matrix": {
            "ok": True,
            "format": format_id,
            "player_count": players,
            "errors": [],
            "games_requested": 60,
            "games_completed": 60,
            "games_finished": 60,
            "unfinished": 0,
            "draws": 0,
            "total_turns": total_turns,
            "factions": {
                f: {
                    "id": f,
                    "games": faction_games,
                    "wins": faction_games // 2,
                    "losses": faction_games // 2,
                    "draws": 0,
                }
                for f in FACTIONS
            },
            "teams": teams,
            "matchups": matchups,
            "leaders": leaders,
            "doctrines": doctrines,
            "first_player": {"games": 60, "first_player_wins": 30, "second_player_wins": 30, "draws": 0},
            "mirror_first_player": {"games": 0, "first_player_wins": 0, "second_player_wins": 0, "draws": 0},
            "cards": cards,
            "coverage": {
                "cards_total": 75,
                "content_leaders": 10,
                "content_doctrines": 15,
            },
        },
    }


class BalanceRequirementsConfigTests(unittest.TestCase):
    def test_repository_config_loads_expected_requirements(self) -> None:
        config = balance_gate.load_config()
        self.assertEqual(config["schema_version"], 1)
        self.assertEqual(
            config["profile"]["formats"],
            ["1v1", "2v2", "3v3", "ffa3", "ffa4", "ffa5", "ffa6"],
        )
        ids = {req["id"] for req in config["requirements"]}
        for expected in (
            "simulation_integrity",
            "content_coverage",
            "minimum_sample",
            "minimum_sample_2v2",
            "minimum_sample_3v3",
            "faction_win_rate",
            "faction_win_rate_2v2",
            "faction_win_rate_3v3",
            "team_win_rate_2v2",
            "team_win_rate_3v3",
            "matchup_win_rate",
            "first_player_win_rate",
            "first_player_win_rate_2v2",
            "first_player_win_rate_3v3",
            "mirror_first_player_win_rate",
            "game_length",
            "game_length_2v2",
            "game_length_3v3",
            "leader_win_rate",
            "leader_win_rate_2v2",
            "leader_win_rate_3v3",
            "doctrine_win_rate",
            "doctrine_win_rate_2v2",
            "doctrine_win_rate_3v3",
            "card_win_rate",
            "card_win_rate_2v2",
            "card_win_rate_3v3",
        ):
            self.assertIn(expected, ids)
        for fmt in ("ffa3", "ffa4", "ffa5", "ffa6"):
            for prefix in (
                "minimum_sample",
                "faction_win_rate",
                "first_player_win_rate",
                "game_length",
                "leader_win_rate",
                "doctrine_win_rate",
                "card_win_rate",
            ):
                self.assertIn(f"{prefix}_{fmt}", ids)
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
                {"games_played": 11, "wins_when_played": 5, "losses_when_played": 6}
            )
        gate2 = self._evaluate(report2)
        self.assertFalse(self._by_id(gate2, "card_win_rate")["passed"])

    def test_team_format_skew_fails_team_and_faction_requirements(self) -> None:
        report = copy.deepcopy(self.report)
        matrix = report["formats"]["2v2"]["faction_matrix"]
        for team in matrix["teams"].values():
            team.update({"wins": 12, "losses": 0})
        matrix["factions"]["industry"].update({"wins": 48, "losses": 0})
        matrix["cards"]["card_00"].update({"wins_when_played": 20, "losses_when_played": 0})
        gate = self._evaluate(report)
        self.assertFalse(self._by_id(gate, "team_win_rate_2v2")["passed"])
        self.assertFalse(self._by_id(gate, "faction_win_rate_2v2")["passed"])
        self.assertFalse(self._by_id(gate, "card_win_rate_2v2")["passed"])
        self.assertTrue(self._by_id(gate, "team_win_rate_3v3")["passed"])
        self.assertTrue(self._by_id(gate, "faction_win_rate_3v3")["passed"])

    def test_team_format_first_player_length_and_rosters_fail(self) -> None:
        report = copy.deepcopy(self.report)
        matrix = report["formats"]["2v2"]["faction_matrix"]
        matrix["first_player"].update({"first_player_wins": 55, "second_player_wins": 5})
        matrix["total_turns"] = 60 * 20 * 4
        matrix["leaders"]["leader_0"].update({"wins": 24, "losses": 0})
        matrix["doctrines"]["doctrine_0"].update({"wins": 0, "losses": 16})
        gate = self._evaluate(report)
        self.assertFalse(self._by_id(gate, "first_player_win_rate_2v2")["passed"])
        self.assertFalse(self._by_id(gate, "game_length_2v2")["passed"])
        self.assertFalse(self._by_id(gate, "leader_win_rate_2v2")["passed"])
        self.assertFalse(self._by_id(gate, "doctrine_win_rate_2v2")["passed"])
        self.assertTrue(self._by_id(gate, "first_player_win_rate_3v3")["passed"])
        self.assertTrue(self._by_id(gate, "game_length_3v3")["passed"])

    def test_ffa_format_fair_share_and_length_failures(self) -> None:
        report = copy.deepcopy(self.report)
        matrix = report["formats"]["ffa4"]["faction_matrix"]
        matrix["factions"]["industry"].update({"wins": 48, "losses": 0})
        matrix["first_player"].update({"first_player_wins": 55, "second_player_wins": 5})
        matrix["leaders"]["leader_0"].update({"wins": 24, "losses": 0})
        matrix["doctrines"]["doctrine_0"].update({"wins": 16, "losses": 0})
        matrix["cards"]["card_00"].update({"wins_when_played": 60, "losses_when_played": 0})
        matrix["total_turns"] = 60 * 20 * 4
        gate = self._evaluate(report)
        self.assertFalse(self._by_id(gate, "faction_win_rate_ffa4")["passed"])
        self.assertFalse(self._by_id(gate, "first_player_win_rate_ffa4")["passed"])
        self.assertFalse(self._by_id(gate, "leader_win_rate_ffa4")["passed"])
        self.assertFalse(self._by_id(gate, "doctrine_win_rate_ffa4")["passed"])
        self.assertFalse(self._by_id(gate, "card_win_rate_ffa4")["passed"])
        self.assertFalse(self._by_id(gate, "game_length_ffa4")["passed"])
        self.assertTrue(self._by_id(gate, "faction_win_rate_ffa5")["passed"])
        self.assertTrue(self._by_id(gate, "first_player_win_rate_ffa3")["passed"])
        self.assertTrue(self._by_id(gate, "game_length_ffa6")["passed"])

    def test_missing_team_format_fails_integrity_and_sample(self) -> None:
        report = copy.deepcopy(self.report)
        report["formats"].pop("3v3")
        gate = self._evaluate(report)
        self.assertFalse(self._by_id(gate, "simulation_integrity")["passed"])
        self.assertFalse(self._by_id(gate, "minimum_sample_3v3")["passed"])

    def test_markdown_and_cli_report_evaluation(self) -> None:
        gate = self._evaluate()
        md = balance_gate.render_gate_markdown(gate, {"profile": "release", "seed": 1, "bot": "heuristic"})
        self.assertIn("Status: **PASS**", md)
        self.assertIn("faction_win_rate", md)
        self.assertIn("team_win_rate_2v2", md)
        import balance_report

        report_md = balance_report.build_markdown(
            self.report,
            {"profile": "release", "seed": 1, "bot": "heuristic", "formats": "1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6"},
        )
        self.assertIn("## Format: 1v1", report_md)
        self.assertIn("## Format: 2v2", report_md)
        self.assertIn("## Format: 3v3", report_md)
        self.assertIn("## Format: ffa3 (3 players)", report_md)
        self.assertIn("Team composition performance (2v2)", report_md)
        self.assertIn("Ordered team matchup details (3v3)", report_md)
        self.assertIn("FFA pod schedule details (ffa4)", report_md)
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


class BalanceReportFoundationTests(unittest.TestCase):
    def test_renderer_uses_decided_games_for_matchup_flags(self) -> None:
        import balance_report
        import balance_report_render

        report = _passing_report()
        fm = report["faction_matrix"]
        # 8/10 decided is 80% (outside 35-65) even though 8/20 games incl. draws is 40%.
        for a, b, key_a, key_b in (
            ("industry", "military", "industry_vs_military", "military_vs_industry"),
        ):
            m1 = fm["matchups"][key_a]
            m2 = fm["matchups"][key_b]
            m1.update({"games": 10, "seat0_wins": 4, "seat1_wins": 1, "draws": 5})
            m2.update({"games": 10, "seat0_wins": 1, "seat1_wins": 4, "draws": 5})
            flags = balance_report_render._format_flags("1v1", report["formats"]["1v1"])
            self.assertTrue(any(f"**{a} vs {b}**" in f and "(8/10)" in f for f in flags), flags)
        md = balance_report.build_markdown(
            report, {"profile": "quick", "seed": 1, "bot": "heuristic", "formats": "1v1"}
        )
        self.assertIn("## Format: 1v1", md)

    def test_report_provenance_metadata_and_markdown(self) -> None:
        import balance_report

        report = _passing_report()
        balance_report.augment_report_metadata(
            report,
            profile="quick",
            seed=7,
            bot="heuristic",
            params={"games_per_pairing": 1, "formats": "1v1"},
            bank_id="smoke",
        )
        self.assertEqual(report["schema_version"], 2)
        self.assertEqual(report["seed_bank"]["id"], "smoke")
        self.assertEqual(report["seed_bank"]["master_seed"], 7)
        self.assertTrue(report["content_hash"].startswith("sha256:"))
        self.assertTrue(report["engine_hash"].startswith("sha256:"))
        self.assertTrue(report["bot_policy"]["hash"].startswith("sha256:"))
        md = balance_report.build_markdown(
            report, {"profile": "quick", "seed": 7, "bot": "heuristic", "formats": "1v1"}
        )
        self.assertIn("## Provenance and report schema", md)
        self.assertIn("Report schema version: **2**", md)
        self.assertIn("Seed bank: `smoke`", md)
        # Provenance hashes are deterministic across calls.
        report2 = _passing_report()
        balance_report.augment_report_metadata(
            report2,
            profile="quick",
            seed=7,
            bot="heuristic",
            params={"games_per_pairing": 1, "formats": "1v1"},
            bank_id="smoke",
        )
        self.assertEqual(report["content_hash"], report2["content_hash"])
        self.assertEqual(report["bot_policy"]["hash"], report2["bot_policy"]["hash"])

    def test_renderer_end_reasons_and_turn_distribution(self) -> None:
        import balance_report

        report = _passing_report()
        fm = report["faction_matrix"]
        fm["end_reasons"] = {"life_zero": 155, "empty_deck_draw": 15}
        fm["deck_out_games"] = 15
        fm["turn_stats"] = {
            "count": 170,
            "mean": 11.0,
            "median": 11,
            "p90": 15,
            "max": 19,
            "stdev": 2.4,
            "histogram": {"11": 170},
        }
        md = balance_report.build_markdown(
            report, {"profile": "quick", "seed": 1, "bot": "heuristic", "formats": "1v1"}
        )
        self.assertIn("End reasons (170 games): empty_deck_draw=15, life_zero=155", md)
        self.assertIn("deck-out games: 15 (8.8%)", md)
        self.assertIn("Game length distribution: mean 11.0, median 11.0, p90 15.0, max 19", md)

    def test_gate_includes_ci_and_supports_distribution_kinds(self) -> None:
        report = _passing_report()
        report["faction_matrix"]["deck_out_games"] = 120
        report["faction_matrix"]["turn_stats"] = {
            "count": 170,
            "mean": 11.0,
            "median": 11,
            "p90": 26,
            "max": 30,
            "stdev": 3.0,
            "histogram": {"11": 170},
        }
        config = {
            "requirements": [
                {
                    "id": "faction_ci",
                    "kind": "faction_win_rate",
                    "format": "1v1",
                    "min": 0.4,
                    "max": 0.6,
                    "min_games": 20,
                },
                {
                    "id": "deck_out",
                    "kind": "deck_out_rate",
                    "format": "1v1",
                    "max_rate": 0.05,
                    "min_games": 40,
                },
                {
                    "id": "p90",
                    "kind": "game_length_distribution",
                    "format": "1v1",
                    "unit": "turns",
                    "max_p90": 22,
                    "min_games": 40,
                },
            ]
        }
        gate = balance_gate.evaluate_requirements(report, config)
        results = {item["id"]: item for item in gate["requirements"]}
        self.assertTrue(results["faction_ci"]["passed"], results["faction_ci"])
        for faction in FACTIONS:
            self.assertIn("ci95", results["faction_ci"]["details"][faction])
        self.assertFalse(results["deck_out"]["passed"])
        self.assertIn("deck-out rate 70.6%", results["deck_out"]["summary"])
        self.assertFalse(results["p90"]["passed"])
        self.assertIn("p90 26.0 turns", results["p90"]["summary"])
        # Passing distribution config.
        passing_config = {"requirements": [dict(config["requirements"][2], max_p90=30)]}
        passing = balance_gate.evaluate_requirements(report, passing_config)
        self.assertTrue(passing["ok"])


if __name__ == "__main__":
    unittest.main()
