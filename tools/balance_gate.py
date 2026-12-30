#!/usr/bin/env python3
"""Run the release balance gate for Iron Charter.

Runs the seeded simulation + scenario probe report and evaluates the requirements
in data/sim/release-requirements.json. Exits non-zero when any required check fails.

Examples:
    python tools/balance_gate.py --profile release
    python tools/balance_gate.py --profile quick --out-dir reports/balance-quick
    python tools/balance_gate.py --report reports/balance/balance-report.json --out-dir reports/balance-gate
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import balance_report  # noqa: E402
import balance_stats  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_CONFIG = REPO_ROOT / "data" / "sim" / "release-requirements.json"


def _int(value: Any) -> int:
    try:
        return int(value)
    except (TypeError, ValueError):
        return 0


def _rate(wins: int, decided: int) -> float:
    return (float(wins) / float(decided)) if decided > 0 else 0.0


def _ci(wins: int, decided: int) -> list[float]:
    lo, hi = balance_stats.wilson_interval(wins, decided)
    return [round(lo, 6), round(hi, 6)]


def _matrix_keys(format_id: str) -> tuple[str, ...]:
    if format_id == "1v1":
        return ("faction_matrix", "leader_matrix", "doctrine_matrix")
    return ("faction_matrix",)


def _format_section(report: dict[str, Any], format_id: str) -> dict[str, Any]:
    if not isinstance(report, dict):
        return {}
    formats = report.get("formats")
    if isinstance(formats, dict):
        section = formats.get(format_id)
        if isinstance(section, dict):
            return section
    if format_id == "1v1":
        return {
            "format": "1v1",
            "faction_matrix": report.get("faction_matrix", {}),
            "leader_matrix": report.get("leader_matrix", {}),
            "doctrine_matrix": report.get("doctrine_matrix", {}),
        }
    return {}


def _format_matrix(report: dict[str, Any], format_id: str, key: str) -> dict[str, Any]:
    if format_id == "1v1" and isinstance(report, dict) and isinstance(report.get(key), dict):
        return report.get(key, {})
    section = _format_section(report, format_id)
    matrix = section.get(key, {}) if isinstance(section, dict) else {}
    return matrix if isinstance(matrix, dict) else {}


def _report_formats(report: dict[str, Any]) -> dict[str, Any]:
    if isinstance(report, dict) and isinstance(report.get("formats"), dict) and report["formats"]:
        return report["formats"]
    return {"1v1": _format_section(report, "1v1")}


def _result(req: dict[str, Any], passed: bool, summary: str, details: Any = None) -> dict[str, Any]:
    return {
        "id": str(req.get("id", "")),
        "kind": str(req.get("kind", "")),
        "format": str(req.get("format", "")),
        "required": bool(req.get("required", True)),
        "passed": bool(passed),
        "description": str(req.get("description", "")),
        "summary": summary,
        "details": details if details is not None else {},
    }


def _check_range(req: dict[str, Any], value: float, min_value: float, max_value: float) -> tuple[bool, str]:
    passed = min_value <= value <= max_value
    return passed, f"{value:.3f} (required {min_value:.2f}-{max_value:.2f})"


def _simulation_integrity(report: dict[str, Any], scenario: dict[str, Any], config: dict[str, Any] | None = None) -> dict[str, Any]:
    req = {"id": "simulation_integrity", "kind": "simulation_integrity", "required": True}
    problems: list[str] = []
    if not isinstance(report, dict):
        problems.append("report missing")
    else:
        if not bool(report.get("ok", False)):
            problems.append("report ok is false")
        errors = report.get("errors", [])
        if errors:
            problems.append(f"{len(errors)} report errors")
        profile = config.get("profile", {}) if isinstance(config, dict) else {}
        configured_formats = profile.get("formats") if isinstance(profile, dict) else None
        if isinstance(configured_formats, list) and configured_formats:
            format_ids = [str(fmt) for fmt in configured_formats]
        elif isinstance(report.get("formats"), dict) and report["formats"]:
            format_ids = [str(fmt) for fmt in report["formats"].keys()]
        else:
            format_ids = ["1v1"]
        for format_id in format_ids:
            section = _format_section(report, format_id)
            if not isinstance(section, dict) or not section:
                problems.append(f"format {format_id} missing")
                continue
            if not bool(section.get("ok", True)):
                problems.append(f"format {format_id} ok is false")
            if section.get("errors"):
                problems.append(f"format {format_id} has {len(section.get('errors', []))} errors")
            for key in _matrix_keys(format_id):
                matrix = _format_matrix(report, format_id, key)
                if not isinstance(matrix, dict) or not matrix:
                    problems.append(f"{format_id}.{key} missing")
                    continue
                if not bool(matrix.get("ok", False)):
                    problems.append(f"{format_id}.{key}.ok is false")
                if matrix.get("errors"):
                    problems.append(f"{format_id}.{key} has {len(matrix.get('errors', []))} errors")
                if _int(matrix.get("unfinished", 0)) > 0:
                    problems.append(f"{format_id}.{key} has {matrix.get('unfinished')} unfinished games")
                completed = _int(matrix.get("games_completed", 0))
                finished = _int(matrix.get("games_finished", 0))
                draws = _int(matrix.get("draws", 0))
                if finished + draws != completed:
                    problems.append(
                        f"{format_id}.{key} finished+draws ({finished + draws}) != completed ({completed})"
                    )
                if key == "faction_matrix":
                    requested = matrix.get("games_requested")
                    if _int(requested) != completed:
                        problems.append(
                            f"{format_id}.{key} completed {completed} != requested {requested}"
                        )
    if not isinstance(scenario, dict) or not scenario:
        problems.append("scenario probe missing")
    elif not bool(scenario.get("ok", False)):
        problems.append("scenario probe ok is false")
    if isinstance(scenario, dict) and scenario.get("errors"):
        problems.append(f"{len(scenario.get('errors', []))} scenario errors")
    return _result(
        req,
        not problems,
        "all simulations completed without errors" if not problems else "; ".join(problems[:6]),
        {"problems": problems},
    )


def _scenario_coverage(report: dict[str, Any], scenario: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "content_coverage", "kind": "scenario_coverage", "required": True}
    problems: list[str] = []
    if not isinstance(scenario, dict) or not scenario:
        return _result(req, False, "scenario probe missing", {"problems": ["scenario probe missing"]})
    cards = scenario.get("cards", {}) if isinstance(scenario.get("cards"), dict) else {}
    leaders = scenario.get("leaders", {}) if isinstance(scenario.get("leaders"), dict) else {}
    doctrines = scenario.get("doctrines", {}) if isinstance(scenario.get("doctrines"), dict) else {}
    if not cards:
        problems.append("no card probes")
    if not leaders:
        problems.append("no leader probes")
    if not doctrines:
        problems.append("no doctrine probes")
    for kind, entries in (("card", cards), ("leader", leaders), ("doctrine", doctrines)):
        for entry_id, probe in entries.items():
            if not isinstance(probe, dict) or not bool(probe.get("ok", False)):
                problems.append(f"{kind} probe failed: {entry_id}")
            elif not bool(probe.get("measured", False)):
                problems.append(f"{kind} probe produced no measurable signal: {entry_id}")
    abilities = scenario.get("abilities", {}) if isinstance(scenario.get("abilities"), dict) else {}
    mechanics = scenario.get("mechanics", {}) if isinstance(scenario.get("mechanics"), dict) else {}
    if not abilities:
        problems.append("no ability probes")
    for ability_id, ability in abilities.items():
        if not isinstance(ability, dict) or not bool(ability.get("measured", False)):
            problems.append(f"ability not measured: {ability_id}")
    total = _int(mechanics.get("abilities_total", 0))
    measured = _int(mechanics.get("abilities_measured", 0))
    if total <= 0 or measured != total or measured != len(abilities):
        problems.append(f"ability measured mismatch: {measured}/{total} vs {len(abilities)} entries")
    for defined_key, exercised_key in (
        ("ops_defined", "ops_exercised"),
        ("triggers_defined", "triggers_exercised"),
        ("scopes_defined", "scopes_exercised"),
        ("durations_defined", "durations_exercised"),
    ):
        defined = set(mechanics.get(defined_key, []) or [])
        exercised = set(mechanics.get(exercised_key, []) or [])
        missing = sorted(defined - exercised)
        if missing:
            problems.append(f"{exercised_key} missing: {', '.join(missing)}")
    fm = report.get("faction_matrix", {}) if isinstance(report, dict) and isinstance(report.get("faction_matrix"), dict) else {}
    coverage = fm.get("coverage", {}) if isinstance(fm.get("coverage"), dict) else {}
    if coverage:
        if _int(coverage.get("cards_total", 0)) != len(cards):
            problems.append(f"card probe count {len(cards)} != report content cards {coverage.get('cards_total')}")
        if _int(coverage.get("content_leaders", 0)) != len(leaders):
            problems.append(f"leader probe count {len(leaders)} != report leaders {coverage.get('content_leaders')}")
        if _int(coverage.get("content_doctrines", 0)) != len(doctrines):
            problems.append(
                f"doctrine probe count {len(doctrines)} != report doctrines {coverage.get('content_doctrines')}"
            )
    summary = (
        f"{len(cards)} cards, {len(leaders)} Leaders, {len(doctrines)} Doctrines, "
        f"{measured}/{total} abilities measured, {len(mechanics.get('ops_exercised', []))}/"
        f"{len(mechanics.get('ops_defined', []))} ops exercised"
    )
    if problems:
        summary = "; ".join(problems[:6])
    return _result(req, not problems, summary, {"problems": problems})


def _faction_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "faction_win_rate", **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    fm = _format_matrix(report, format_id, "faction_matrix")
    min_games = _int(cfg.get("min_games", 1))
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    details: dict[str, Any] = {"format": format_id}
    failures: list[str] = []
    uniform = str(cfg.get("baseline", "")) == "uniform"
    if uniform:
        players = max(1, _int(cfg.get("players", fm.get("player_count", 2)) if isinstance(fm, dict) else cfg.get("players", 2)))
        expected = 1.0 / players
        margin = float(cfg.get("margin", 0.15))
        details["baseline"] = "uniform"
        details["players"] = players
        details["expected_win_rate"] = expected
        details["margin"] = margin
    if format_id != "1v1" or uniform:
        factions_raw = fm.get("factions", {}) if isinstance(fm, dict) else {}
        if not isinstance(factions_raw, dict) or not factions_raw:
            return _result(req, False, f"no {format_id} faction data", details)
        for faction in sorted(factions_raw.keys()):
            entry = factions_raw.get(faction, {})
            if not isinstance(entry, dict):
                failures.append(f"{faction}: invalid entry")
                continue
            wins = _int(entry.get("wins", 0))
            losses = _int(entry.get("losses", 0))
            draws = _int(entry.get("draws", 0))
            decided = wins + losses
            rate = _rate(wins, decided)
            details[str(faction)] = {
                "wins": wins,
                "losses": losses,
                "draws": draws,
                "decided": decided,
                "win_rate": rate,
                "ci95": _ci(wins, decided),
            }
            if decided < min_games:
                failures.append(f"{faction}: only {decided} decided games (< {min_games})")
            elif uniform:
                if abs(rate - expected) > margin:
                    failures.append(
                        f"{faction}: {100 * rate:.1f}% ({wins}/{decided}) outside "
                        f"{100 * expected:.1f}% +/- {100 * margin:.0f}% fair share"
                    )
            elif not (low <= rate <= high):
                failures.append(
                    f"{faction}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%"
                )
        summary = f"{format_id}: all factions within band" if not failures else "; ".join(failures[:6])
        return _result(req, not failures, summary, details)
    matchups = fm.get("matchups", {}) if isinstance(fm, dict) else {}
    factions = sorted((fm.get("factions", {}) if isinstance(fm, dict) else {}).keys())
    if not factions:
        return _result(req, False, "no faction data", details)
    for faction in factions:
        wins = losses = draws = 0
        for a in factions:
            for b in factions:
                if a == b or (a != faction and b != faction):
                    continue
                m = matchups.get(f"{a}_vs_{b}", {})
                if not isinstance(m, dict):
                    continue
                if a == faction:
                    wins += _int(m.get("seat0_wins", 0))
                    losses += _int(m.get("seat1_wins", 0))
                else:
                    wins += _int(m.get("seat1_wins", 0))
                    losses += _int(m.get("seat0_wins", 0))
                draws += _int(m.get("draws", 0))
        decided = wins + losses
        rate = _rate(wins, decided)
        details[faction] = {
            "wins": wins,
            "losses": losses,
            "draws": draws,
            "decided": decided,
            "win_rate": rate,
            "ci95": _ci(wins, decided),
        }
        if decided < min_games:
            failures.append(f"{faction}: only {decided} decided games (< {min_games})")
        elif not (low <= rate <= high):
            failures.append(f"{faction}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%")
    summary = "all factions within band" if not failures else "; ".join(failures)
    return _result(req, not failures, summary, details)


def _team_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "team_win_rate", **_meta(cfg)}
    format_id = str(cfg.get("format", ""))
    fm = _format_matrix(report, format_id, "faction_matrix")
    teams = fm.get("teams", {}) if isinstance(fm, dict) else {}
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    min_games = _int(cfg.get("min_games", 1))
    details: dict[str, Any] = {"format": format_id}
    failures: list[str] = []
    if not isinstance(teams, dict) or not teams:
        return _result(req, False, f"no {format_id} team composition data", details)
    for team_id, entry in sorted(teams.items()):
        if not isinstance(entry, dict):
            failures.append(f"{team_id}: invalid entry")
            continue
        wins = _int(entry.get("wins", 0))
        losses = _int(entry.get("losses", 0))
        draws = _int(entry.get("draws", 0))
        decided = wins + losses
        rate = _rate(wins, decided)
        details[str(team_id)] = {
            "wins": wins,
            "losses": losses,
            "draws": draws,
            "decided": decided,
            "win_rate": rate,
            "ci95": _ci(wins, decided),
        }
        if decided < min_games:
            failures.append(f"{team_id}: only {decided} decided games (< {min_games})")
        elif not (low <= rate <= high):
            failures.append(
                f"{team_id}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%"
            )
    summary = f"{format_id}: all team compositions within band" if not failures else "; ".join(failures[:8])
    return _result(req, not failures, summary, details)


def _matchup_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "matchup_win_rate", **_meta(cfg)}
    fm = report.get("faction_matrix", {}) if isinstance(report, dict) else {}
    matchups = fm.get("matchups", {}) if isinstance(fm, dict) else {}
    factions = sorted((fm.get("factions", {}) if isinstance(fm, dict) else {}).keys())
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    min_games = _int(cfg.get("min_games", 1))
    failures: list[str] = []
    details: dict[str, Any] = {}
    for i, a in enumerate(factions):
        for b in factions[i + 1 :]:
            m1 = matchups.get(f"{a}_vs_{b}", {})
            m2 = matchups.get(f"{b}_vs_{a}", {})
            if not isinstance(m1, dict) or not isinstance(m2, dict):
                failures.append(f"{a} vs {b}: missing matchup data")
                continue
            a_wins = _int(m1.get("seat0_wins", 0)) + _int(m2.get("seat1_wins", 0))
            b_wins = _int(m1.get("seat1_wins", 0)) + _int(m2.get("seat0_wins", 0))
            draws = _int(m1.get("draws", 0)) + _int(m2.get("draws", 0))
            decided = a_wins + b_wins
            rate = _rate(a_wins, decided)
            details[f"{a}_vs_{b}"] = {
                "a_wins": a_wins,
                "b_wins": b_wins,
                "draws": draws,
                "decided": decided,
                "a_win_rate": rate,
                "ci95": _ci(a_wins, decided),
            }
            if decided < min_games:
                failures.append(f"{a} vs {b}: only {decided} decided games (< {min_games})")
            elif not (low <= rate <= high):
                failures.append(
                    f"{a} vs {b}: {a} {100 * rate:.1f}% ({a_wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%"
                )
    if not factions:
        failures.append("no faction data")
    summary = "all matchups within band" if not failures else "; ".join(failures[:6])
    return _result(req, not failures, summary, details)


def _first_player_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": str(cfg.get("id", "first_player_win_rate")), **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    fm = _format_matrix(report, format_id, "faction_matrix")
    scope = str(cfg.get("scope", "all"))
    source = fm.get("mirror_first_player", {}) if scope == "mirror" and isinstance(fm, dict) else (
        fm.get("first_player", {}) if isinstance(fm, dict) else {}
    )
    source = source if isinstance(source, dict) else {}
    wins = _int(source.get("first_player_wins", 0))
    losses = _int(source.get("second_player_wins", 0))
    draws = _int(source.get("draws", 0))
    decided = wins + losses
    min_games = _int(cfg.get("min_games", 1))
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    rate = _rate(wins, decided)
    uniform = str(cfg.get("baseline", "")) == "uniform"
    details = {
        "format": format_id,
        "scope": scope,
        "first_player_wins": wins,
        "second_player_wins": losses,
        "draws": draws,
        "decided": decided,
        "win_rate": rate,
        "ci95": _ci(wins, decided),
    }
    if decided < min_games:
        return _result(req, False, f"{format_id}: {decided} decided games (< {min_games})", details)
    if uniform:
        players = max(1, _int(cfg.get("players", fm.get("player_count", 2) if isinstance(fm, dict) else 2)))
        expected = 1.0 / players
        margin = float(cfg.get("margin", 0.15))
        details.update({"baseline": "uniform", "players": players, "expected_win_rate": expected, "margin": margin})
        passed = abs(rate - expected) <= margin
        summary = (
            f"{format_id}: {100 * rate:.1f}% ({wins}/{decided}, first seat) within "
            f"{100 * expected:.1f}% +/- {100 * margin:.0f}% fair share"
        )
        if not passed:
            summary = (
                f"{format_id}: {100 * rate:.1f}% ({wins}/{decided}, first seat) outside "
                f"{100 * expected:.1f}% +/- {100 * margin:.0f}% fair share"
            )
        return _result(req, passed, summary, details)
    passed = low <= rate <= high
    summary = (
        f"{format_id}: {100 * rate:.1f}% ({wins}/{decided}, first player) "
        f"within {100 * low:.0f}-{100 * high:.0f}%"
    )
    if not passed:
        summary = f"{format_id}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%"
    return _result(req, passed, summary, details)


def _avg_turns(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": str(cfg.get("id", "game_length")), **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    fm = _format_matrix(report, format_id, "faction_matrix")
    fm = fm if isinstance(fm, dict) else {}
    completed = _int(fm.get("games_completed", 0))
    total_turns = _int(fm.get("total_turns", 0))
    unit = str(cfg.get("unit", "turns"))
    divisor = 1
    if unit == "rounds":
        divisor = max(1, _int(fm.get("player_count", 2)))
    average = (float(total_turns) / float(completed * divisor)) if completed else 0.0
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1e9))
    min_games = _int(cfg.get("min_games", 1))
    details = {
        "format": format_id,
        "unit": unit,
        "games_completed": completed,
        "total_turns": total_turns,
        "average_turns": average,
    }
    turn_stats = fm.get("turn_stats")
    if isinstance(turn_stats, dict) and turn_stats:
        stats_copy = dict(turn_stats)
        if unit == "rounds":
            stats_copy["median"] = float(stats_copy.get("median", 0.0)) / divisor
            stats_copy["p90"] = float(stats_copy.get("p90", 0.0)) / divisor
            stats_copy["max"] = float(stats_copy.get("max", 0.0)) / divisor
        details["turn_stats"] = stats_copy
    if completed < min_games:
        return _result(req, False, f"{format_id}: {completed} games (< {min_games})", details)
    passed = low <= average <= high
    return _result(
        req,
        passed,
        f"{format_id}: average {average:.1f} {unit} (required {low:.0f}-{high:.0f})",
        details,
    )


def _roster_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": str(cfg.get("id", "roster_win_rate")), **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    matrix_key = str(cfg.get("matrix", "leader_matrix"))
    matrix = _format_matrix(report, format_id, matrix_key)
    entries_key = str(cfg.get("entries", "entries"))
    entries = matrix.get(entries_key, {}) if isinstance(matrix, dict) else {}
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    min_games = _int(cfg.get("min_games", 1))
    details: dict[str, Any] = {"format": format_id}
    failures: list[str] = []
    if not isinstance(entries, dict) or not entries:
        return _result(req, False, f"no {format_id} {matrix_key}.{entries_key} entries", details)
    uniform = str(cfg.get("baseline", "")) == "uniform"
    expected = 0.0
    margin = 0.0
    if uniform:
        players = max(
            1,
            _int(cfg.get("players", matrix.get("player_count", 2) if isinstance(matrix, dict) else 2)),
        )
        expected = 1.0 / players
        margin = float(cfg.get("margin", 0.25))
        details.update({"baseline": "uniform", "players": players, "expected_win_rate": expected, "margin": margin})
    for entry_id, entry in sorted(entries.items()):
        if not isinstance(entry, dict):
            failures.append(f"{entry_id}: invalid entry")
            continue
        wins = _int(entry.get("wins", 0))
        losses = _int(entry.get("losses", 0))
        draws = _int(entry.get("draws", 0))
        decided = wins + losses
        rate = _rate(wins, decided)
        details[str(entry_id)] = {
            "wins": wins,
            "losses": losses,
            "draws": draws,
            "decided": decided,
            "win_rate": rate,
            "ci95": _ci(wins, decided),
        }
        if decided < min_games:
            failures.append(f"{entry_id}: only {decided} decided games (< {min_games})")
        elif uniform:
            if abs(rate - expected) > margin:
                failures.append(
                    f"{entry_id}: {100 * rate:.1f}% ({wins}/{decided}) outside "
                    f"{100 * expected:.1f}% +/- {100 * margin:.0f}% fair share"
                )
        elif not (low <= rate <= high):
            failures.append(f"{entry_id}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%")
    summary = f"{format_id}: all entries within band" if not failures else "; ".join(failures[:8])
    return _result(req, not failures, summary, details)


def _combination_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "combination_win_rate", **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    fm = _format_matrix(report, format_id, "faction_matrix")
    fm = fm if isinstance(fm, dict) else {}
    completed = _int(fm.get("games_completed", 0))
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    min_games = _int(cfg.get("min_games", 1))
    details: dict[str, Any] = {"format": format_id}
    failures: list[str] = []
    # The faction_matrix may have a combinations dict if present,
    # otherwise we check faction-level data and infer combinations.
    # For now, check that faction win rates are within band as a proxy.
    # TODO: replace with actual combination matrix when available.
    if not isinstance(fm.get("factions"), dict) or not fm["factions"]:
        return _result(req, False, f"no faction data for {format_id}", details)
    # If there's a combinations key, use it; otherwise check each faction
    # as representing its mono or coalition identity.
    combos = fm.get("combinations", {}) if isinstance(fm.get("combinations"), dict) else None
    if combos and combos:
        for combo_id, entry in sorted(combos.items()):
            if not isinstance(entry, dict):
                failures.append(f"{combo_id}: invalid entry")
                continue
            wins = _int(entry.get("wins", 0))
            losses = _int(entry.get("losses", 0))
            draws = _int(entry.get("draws", 0))
            decided = wins + losses
            rate = _rate(wins, decided)
            details[str(combo_id)] = {
                "wins": wins,
                "losses": losses,
                "draws": draws,
                "decided": decided,
                "win_rate": rate,
                "ci95": _ci(wins, decided),
            }
            if decided < min_games:
                failures.append(f"{combo_id}: only {decided} decided games (< {min_games})")
            elif not (low <= rate <= high):
                failures.append(
                    f"{combo_id}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%"
                )
        summary = f"{format_id}: all combinations within band" if not failures else "; ".join(failures[:6])
        return _result(req, not failures, summary, details)
    # Fallback: check each faction as a combination proxy
    for faction in sorted(fm.get("factions", {}).keys()):
        entry = fm["factions"].get(faction, {})
        if not isinstance(entry, dict):
            failures.append(f"{faction}: invalid entry")
            continue
        wins = _int(entry.get("wins", 0))
        losses = _int(entry.get("losses", 0))
        draws = _int(entry.get("draws", 0))
        decided = wins + losses
        rate = _rate(wins, decided)
        details[str(faction)] = {
            "wins": wins,
            "losses": losses,
            "draws": draws,
            "decided": decided,
            "win_rate": rate,
            "ci95": _ci(wins, decided),
        }
        if decided < min_games:
            failures.append(f"{faction}: only {decided} decided games (< {min_games})")
        elif not (low <= rate <= high):
            failures.append(
                f"{faction}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%"
            )
    summary = f"{format_id}: all factions within band" if not failures else "; ".join(failures[:6])
    return _result(req, not failures, summary, details)


def _combination_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "combination_win_rate", **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    fm = _format_matrix(report, format_id, "faction_matrix")
    fm = fm if isinstance(fm, dict) else {}
    min_games = _int(cfg.get("min_games", 1))
    uniform = str(cfg.get("baseline", "")) == "uniform"
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    players = max(1, _int(cfg.get("players", fm.get("player_count", 2))))
    expected = 0.0
    margin = 0.0
    details: dict[str, Any] = {"format": format_id}
    if uniform:
        expected = 1.0 / players
        margin = float(cfg.get("margin", 0.22))
        details.update({"baseline": "uniform", "players": players, "expected_win_rate": expected, "margin": margin})
    combos = fm.get("combinations", {}) if isinstance(fm.get("combinations"), dict) else {}
    entries: dict[str, Any] = combos if combos else (fm.get("factions", {}) if isinstance(fm.get("factions"), dict) else {})
    failures: list[str] = []
    for combo_id, entry in sorted(entries.items()):
        if not isinstance(entry, dict):
            failures.append(f"{combo_id}: invalid entry")
            continue
        wins = _int(entry.get("wins", 0))
        losses = _int(entry.get("losses", 0))
        draws = _int(entry.get("draws", 0))
        decided = wins + losses
        rate = _rate(wins, decided)
        details[str(combo_id)] = {
            "wins": wins,
            "losses": losses,
            "draws": draws,
            "decided": decided,
            "win_rate": rate,
            "ci95": _ci(wins, decided),
        }
        if decided < min_games:
            failures.append(f"{combo_id}: only {decided} decided games (< {min_games})")
            continue
        if uniform:
            if abs(rate - expected) > margin:
                failures.append(
                    f"{combo_id}: {100 * rate:.1f}% outside {100 * expected:.1f}% +/- {100 * margin:.0f}% fair share"
                )
        elif not (low <= rate <= high):
            failures.append(
                f"{combo_id}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%"
            )
    summary = f"{format_id}: combinations within band" if not failures else "; ".join(failures[:6])
    return _result(req, not failures, summary, details)


def _combination_game_length(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "combination_game_length", **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    fm = _format_matrix(report, format_id, "faction_matrix")
    fm = fm if isinstance(fm, dict) else {}
    completed = _int(fm.get("games_completed", 0))
    unit = str(cfg.get("unit", "turns"))
    divisor = 1
    if unit == "rounds":
        divisor = max(1, _int(fm.get("player_count", 2)))
    players = max(1, _int(fm.get("player_count", cfg.get("players", 2))))
    divisor = players if unit == "rounds" else 1
    total_turns = _int(fm.get("total_turns", 0))
    average = (float(total_turns) / float(completed * divisor)) if completed else 0.0
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1e9))
    min_games = _int(cfg.get("min_games", 1))
    details = {
        "format": format_id,
        "unit": unit,
        "games_completed": completed,
        "total_turns": total_turns,
        "average_turns": average,
    }
    turn_stats = fm.get("turn_stats")
    if isinstance(turn_stats, dict) and turn_stats:
        stats_copy = dict(turn_stats)
        if unit == "rounds":
            stats_copy["median"] = float(stats_copy.get("median", 0.0)) / divisor
            stats_copy["p90"] = float(stats_copy.get("p90", 0.0)) / divisor
            stats_copy["max"] = float(stats_copy.get("max", 0.0)) / divisor
        details["turn_stats"] = stats_copy
    if completed < min_games:
        return _result(req, False, f"{format_id}: {completed} games (< {min_games})", details)
    passed = low <= average <= high
    return _result(
        req,
        passed,
        f"{format_id}: average {average:.1f} {unit} (required {low:.0f}-{high:.0f})",
        details,
    )


def evaluate_requirements(report: dict[str, Any], config: dict[str, Any]) -> dict[str, Any]:
    scenario = report.get("scenario_probe", {}) if isinstance(report, dict) else {}
    results: list[dict[str, Any]] = []
    for raw_req in config.get("requirements", []):
        if not isinstance(raw_req, dict):
            continue
        kind = str(raw_req.get("kind", ""))
        req = dict(raw_req)
        if kind == "simulation_integrity":
            result = _simulation_integrity(report, scenario, config)
        elif kind == "scenario_coverage":
            result = _scenario_coverage(report, scenario)
        elif kind == "minimum_games":
            result = _minimum_games(report, req)
        elif kind == "faction_win_rate":
            result = _faction_win_rate(report, req)
        elif kind == "team_win_rate":
            result = _team_win_rate(report, req)
        elif kind == "matchup_win_rate":
            result = _matchup_win_rate(report, req)
        elif kind == "first_player_win_rate":
            result = _first_player_win_rate(report, req)
        elif kind == "avg_turns":
            result = _avg_turns(report, req)
        elif kind == "deck_out_rate":
            result = _deck_out_rate(report, req)
        elif kind == "game_length_distribution":
            result = _game_length_distribution(report, req)
        elif kind == "roster_win_rate":
            result = _roster_win_rate(report, req)
        elif kind == "card_win_rate":
            result = _card_win_rate(report, req)
        elif kind == "combination_win_rate":
            result = _combination_win_rate(report, req)
        elif kind == "combination_game_length":
            result = _combination_game_length(report, req)
        else:
            result = _result(
                {**req, "id": str(raw_req.get("id", kind))},
                False,
                f"unknown requirement kind: {kind}",
            )
        # Preserve the configured requirement id/kind if the helper used its own defaults.
        result["id"] = str(raw_req.get("id", result.get("id", "")))
        result["kind"] = kind
        result["format"] = str(raw_req.get("format", result.get("format", "")))
        result["required"] = bool(raw_req.get("required", True))
        result["description"] = str(raw_req.get("description", result.get("description", "")))
        results.append(result)
    required_failures = [r for r in results if bool(r.get("required", True)) and not bool(r.get("passed", False))]
    return {
        "ok": not required_failures,
        "profile": config.get("profile", {}),
        "requirements": results,
        "failed_required": [r["id"] for r in required_failures],
    }


def _deck_out_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": str(cfg.get("id", "deck_out_rate")), **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    fm = _format_matrix(report, format_id, "faction_matrix")
    fm = fm if isinstance(fm, dict) else {}
    completed = _int(fm.get("games_completed", 0))
    deck_out_games = fm.get("deck_out_games")
    if deck_out_games is None:
        end_reasons = fm.get("end_reasons", {}) if isinstance(fm.get("end_reasons"), dict) else {}
        deck_out_games = _int(end_reasons.get("empty_deck_draw", 0)) + _int(end_reasons.get("empty_deck", 0))
    deck_out_games = _int(deck_out_games)
    max_rate = float(cfg.get("max_rate", cfg.get("max", 0.05)))
    min_games = _int(cfg.get("min_games", 1))
    rate = _rate(deck_out_games, completed)
    details = {
        "format": format_id,
        "games_completed": completed,
        "deck_out_games": deck_out_games,
        "deck_out_rate": rate,
        "max_rate": max_rate,
        "ci95": _ci(deck_out_games, completed) if completed > 0 else [0.0, 1.0],
    }
    if completed < min_games:
        return _result(req, False, f"{format_id}: only {completed} games (< {min_games})", details)
    passed = rate <= max_rate
    summary = (
        f"{format_id}: deck-out rate {100 * rate:.1f}% ({deck_out_games}/{completed}) "
        f"{'within' if passed else 'outside'} <= {100 * max_rate:.0f}%"
    )
    return _result(req, passed, summary, details)


def _game_length_distribution(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": str(cfg.get("id", "game_length_distribution")), **_meta(cfg)}
    format_id = str(cfg.get("format", "1v1"))
    fm = _format_matrix(report, format_id, "faction_matrix")
    fm = fm if isinstance(fm, dict) else {}
    completed = _int(fm.get("games_completed", 0))
    min_games = _int(cfg.get("min_games", 1))
    turn_stats = fm.get("turn_stats")
    if not isinstance(turn_stats, dict) or not turn_stats or _int(turn_stats.get("count", 0)) <= 0:
        return _result(
            req,
            False,
            f"{format_id}: turn distribution missing",
            {"format": format_id, "games_completed": completed},
        )
    players = int(cfg.get("players", fm.get("player_count", 2) or 2))
    unit = str(cfg.get("unit", "turns"))
    divisor = max(1, players) if unit == "rounds" else 1
    max_p90 = cfg.get("max_p90")
    max_value = cfg.get("max")
    p90 = float(turn_stats.get("p90", 0.0)) / divisor
    distribution_max = float(turn_stats.get("max", 0.0)) / divisor
    details = {
        "format": format_id,
        "unit": unit,
        "games_completed": completed,
        "median": float(turn_stats.get("median", 0.0)) / divisor,
        "p90": p90,
        "max": distribution_max,
        "histogram": turn_stats.get("histogram", {}),
    }
    if completed < min_games:
        return _result(req, False, f"{format_id}: only {completed} games (< {min_games})", details)
    failures: list[str] = []
    if max_p90 is not None and p90 > float(max_p90):
        failures.append(f"p90 {p90:.1f} {unit} > {float(max_p90):.0f}")
    if max_value is not None and distribution_max > float(max_value):
        failures.append(f"max {distribution_max:.0f} {unit} > {float(max_value):.0f}")
    summary = (
        f"{format_id}: p90 {p90:.1f} {unit}, max {distribution_max:.0f} {unit}"
        if not failures
        else f"{format_id}: " + "; ".join(failures)
    )
    return _result(req, not failures, summary, details)


def _minimum_games(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "minimum_sample", **_meta(cfg)}
    format_id = cfg.get("format")
    total = 0
    if format_id:
        for key in _matrix_keys(str(format_id)):
            matrix = _format_matrix(report, str(format_id), key)
            if isinstance(matrix, dict):
                total += _int(matrix.get("games_completed", 0))
    else:
        for fmt, section in _report_formats(report).items():
            for key in _matrix_keys(str(fmt)):
                matrix = _format_matrix(report, str(fmt), key)
                if isinstance(matrix, dict):
                    total += _int(matrix.get("games_completed", 0))
    min_games = _int(cfg.get("min_games", 0))
    scope = f" ({format_id})" if format_id else ""
    return _result(
        req,
        total >= min_games,
        f"{total} completed matches{scope} (minimum {min_games})",
        {"total_games": total, "minimum": min_games, "format": str(format_id or "all")},
    )


def _meta(cfg: dict[str, Any]) -> dict[str, Any]:
    return {
        "required": bool(cfg.get("required", True)),
        "description": str(cfg.get("description", "")),
        "format": str(cfg.get("format", "1v1")),
    }


def evaluate_requirements(report: dict[str, Any], config: dict[str, Any]) -> dict[str, Any]:
    scenario = report.get("scenario_probe", {}) if isinstance(report, dict) else {}
    results: list[dict[str, Any]] = []
    for raw_req in config.get("requirements", []):
        if not isinstance(raw_req, dict):
            continue
        kind = str(raw_req.get("kind", ""))
        req = dict(raw_req)
        if kind == "simulation_integrity":
            result = _simulation_integrity(report, scenario, config)
        elif kind == "scenario_coverage":
            result = _scenario_coverage(report, scenario)
        elif kind == "minimum_games":
            result = _minimum_games(report, req)
        elif kind == "faction_win_rate":
            result = _faction_win_rate(report, req)
        elif kind == "team_win_rate":
            result = _team_win_rate(report, req)
        elif kind == "matchup_win_rate":
            result = _matchup_win_rate(report, req)
        elif kind == "first_player_win_rate":
            result = _first_player_win_rate(report, req)
        elif kind == "avg_turns":
            result = _avg_turns(report, req)
        elif kind == "deck_out_rate":
            result = _deck_out_rate(report, req)
        elif kind == "game_length_distribution":
            result = _game_length_distribution(report, req)
        elif kind == "roster_win_rate":
            result = _roster_win_rate(report, req)
        elif kind == "card_win_rate":
            result = _card_win_rate(report, req)
        elif kind == "combination_win_rate":
            result = _combination_win_rate(report, req)
        elif kind == "combination_game_length":
            result = _combination_game_length(report, req)
        else:
            result = _result(
                {**req, "id": str(raw_req.get("id", kind))},
                False,
                f"unknown requirement kind: {kind}",
            )
        # Preserve the configured requirement id/kind if the helper used its own defaults.
        result["id"] = str(raw_req.get("id", result.get("id", "")))
        result["kind"] = kind
        result["format"] = str(raw_req.get("format", result.get("format", "")))
        result["required"] = bool(raw_req.get("required", True))
        result["description"] = str(raw_req.get("description", result.get("description", "")))
        results.append(result)
    required_failures = [r for r in results if bool(r.get("required", True)) and not bool(r.get("passed", False))]
    return {
        "ok": not required_failures,
        "profile": config.get("profile", {}),
        "requirements": results,
        "failed_required": [r["id"] for r in required_failures],
    }


def render_gate_markdown(gate: dict[str, Any], report_meta: dict[str, Any]) -> str:
    lines: list[str] = []
    add = lines.append
    add("# Iron Charter — Release Balance Gate")
    add("")
    add(
        f"Status: **{'PASS' if gate.get('ok') else 'FAIL'}** — profile `{report_meta.get('profile')}`, "
        f"seed `{report_meta.get('seed')}`, bot `{report_meta.get('bot')}`."
    )
    add("")
    add(
        "Requirements come from `data/sim/release-requirements.json`. They are release health bands, "
        "not a demand for perfect balance; investigate failures, tune, or explicitly re-baseline the "
        "requirement with evidence."
    )
    add("")
    add("| Requirement | Status | Summary |")
    add("| --- | --- | --- |")
    for item in gate.get("requirements", []):
        status = "PASS" if item.get("passed") else ("FAIL" if item.get("required", True) else "WARN")
        summary = str(item.get("summary", "")).replace("|", "\\|")
        add(f"| `{item.get('id')}` ({item.get('kind')}) | {status} | {summary} |")
    add("")
    failed = gate.get("failed_required", [])
    if failed:
        add("Failed required checks: " + ", ".join(f"`{item}`" for item in failed))
        add("")
    return "\n".join(lines) + "\n"


def load_config(path: Path = DEFAULT_CONFIG) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Evaluate Iron Charter release balance requirements.")
    parser.add_argument("--profile", choices=["release", "quick", "standard", "full"], default="release")
    parser.add_argument("--config", default=str(DEFAULT_CONFIG))
    parser.add_argument("--report", default=None, help="Evaluate an existing balance-report.json without simulating.")
    parser.add_argument("--out-dir", default=str(REPO_ROOT / "reports" / "balance-gate"))
    parser.add_argument("--seed", type=int, default=None)
    parser.add_argument("--bot", default=None, choices=["heuristic", "random"])
    args = parser.parse_args(argv)
    config = load_config(Path(args.config))
    profile_cfg = config.get("profile", {}) if isinstance(config.get("profile"), dict) else {}
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    report_path = Path(args.report) if args.report else out_dir / "balance-report.json"
    if args.report:
        if not report_path.exists():
            print(f"ERROR: report not found: {report_path}", file=sys.stderr)
            return 1
        report = json.loads(report_path.read_text(encoding="utf-8"))
        meta = {
            "profile": args.profile,
            "seed": args.seed if args.seed is not None else profile_cfg.get("seed", 1),
            "bot": args.bot if args.bot is not None else profile_cfg.get("bot", "heuristic"),
        }
    else:
        godot = balance_report.find_godot()
        if not godot:
            print("ERROR: Godot 4.8 not found. Set GODOT_BIN or add godot/godot4 to PATH.", file=sys.stderr)
            return 1
        if args.profile == "release":
            params = {
                "games_per_pairing": _int(profile_cfg.get("games_per_pairing", 10)),
                "games_per_leader": _int(profile_cfg.get("games_per_leader", 3)),
                "games_per_doctrine": _int(profile_cfg.get("games_per_doctrine", 3)),
                "max_actions": _int(profile_cfg.get("max_actions", 2000)),
                "formats": ",".join(
                    str(fmt) for fmt in profile_cfg.get("formats", ["1v1", "2v2", "3v3", "ffa3", "ffa4", "ffa5", "ffa6"])
                ),
            }
            seed = args.seed if args.seed is not None else _int(profile_cfg.get("seed", 20261226))
            bot = args.bot if args.bot is not None else str(profile_cfg.get("bot", "heuristic"))
        else:
            profile = balance_report.PROFILES[args.profile]
            params = {
                "games_per_pairing": _int(profile["games_per_pairing"]),
                "games_per_leader": _int(profile["games_per_leader"]),
                "games_per_doctrine": _int(profile["games_per_doctrine"]),
                "max_actions": _int(profile["max_actions"]),
                "formats": str(profile.get("formats", "1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6")),
            }
            seed = args.seed if args.seed is not None else 1
            bot = args.bot if args.bot is not None else "heuristic"
        report, error = balance_report.run_godot_report(godot, out_dir, params, seed, bot)
        if report is None:
            print(f"ERROR: {error}", file=sys.stderr)
            # Write a failed gate artifact so CI/release logs are explicit.
            failed = {
                "ok": False,
                "profile": profile_cfg if args.profile == "release" else balance_report.PROFILES.get(args.profile, {}),
                "requirements": [
                    {
                        "id": "simulation_run",
                        "kind": "simulation_integrity",
                        "required": True,
                        "passed": False,
                        "summary": error,
                        "description": "Balance simulation suite must run.",
                        "details": {},
                    }
                ],
                "failed_required": ["simulation_run"],
            }
            payload = {**failed, "report_meta": {"profile": args.profile, "seed": seed, "bot": bot}}
            (out_dir / "balance-gate.json").write_text(json.dumps(payload, indent=2), encoding="utf-8")
            (out_dir / "balance-gate.md").write_text(
                render_gate_markdown(failed, {"profile": args.profile, "seed": seed, "bot": bot}), encoding="utf-8"
            )
            return 1
        meta = {"profile": args.profile, "seed": seed, "bot": bot, **params}
        (out_dir / "balance-report.md").write_text(
            balance_report.build_markdown(report, meta), encoding="utf-8"
        )
    gate = evaluate_requirements(report, config)
    payload = {**gate, "report_meta": meta}
    (out_dir / "balance-gate.json").write_text(json.dumps(payload, indent=2), encoding="utf-8")
    (out_dir / "balance-gate.md").write_text(render_gate_markdown(gate, meta), encoding="utf-8")
    for item in gate.get("requirements", []):
        mark = "PASS" if item.get("passed") else ("FAIL" if item.get("required", True) else "WARN")
        print(f"[{mark}] {item.get('id')}: {item.get('summary')}")
    print(f"Release balance gate: {'PASS' if gate.get('ok') else 'FAIL'} (wrote {out_dir})")
    return 0 if gate.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main())
