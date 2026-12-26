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

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_CONFIG = REPO_ROOT / "data" / "sim" / "release-requirements.json"


def _int(value: Any) -> int:
    try:
        return int(value)
    except (TypeError, ValueError):
        return 0


def _rate(wins: int, decided: int) -> float:
    return (float(wins) / float(decided)) if decided > 0 else 0.0


def _result(req: dict[str, Any], passed: bool, summary: str, details: Any = None) -> dict[str, Any]:
    return {
        "id": str(req.get("id", "")),
        "kind": str(req.get("kind", "")),
        "required": bool(req.get("required", True)),
        "passed": bool(passed),
        "description": str(req.get("description", "")),
        "summary": summary,
        "details": details if details is not None else {},
    }


def _check_range(req: dict[str, Any], value: float, min_value: float, max_value: float) -> tuple[bool, str]:
    passed = min_value <= value <= max_value
    return passed, f"{value:.3f} (required {min_value:.2f}-{max_value:.2f})"


def _simulation_integrity(report: dict[str, Any], scenario: dict[str, Any]) -> dict[str, Any]:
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
        for key in ("faction_matrix", "leader_matrix", "doctrine_matrix"):
            matrix = report.get(key, {})
            if not isinstance(matrix, dict):
                problems.append(f"{key} missing")
                continue
            if not bool(matrix.get("ok", False)):
                problems.append(f"{key}.ok is false")
            if matrix.get("errors"):
                problems.append(f"{key} has {len(matrix.get('errors', []))} errors")
            if _int(matrix.get("unfinished", 0)) > 0:
                problems.append(f"{key} has {matrix.get('unfinished')} unfinished games")
            completed = _int(matrix.get("games_completed", 0))
            finished = _int(matrix.get("games_finished", 0))
            draws = _int(matrix.get("draws", 0))
            if finished + draws != completed:
                problems.append(f"{key} finished+draws ({finished + draws}) != completed ({completed})")
        fm = report.get("faction_matrix", {}) if isinstance(report.get("faction_matrix"), dict) else {}
        if _int(fm.get("games_requested", 0)) != _int(fm.get("games_completed", 0)):
            problems.append(
                f"faction_matrix completed {fm.get('games_completed')} != requested {fm.get('games_requested')}"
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
    fm = report.get("faction_matrix", {}) if isinstance(report, dict) else {}
    matchups = fm.get("matchups", {}) if isinstance(fm, dict) else {}
    factions = sorted((fm.get("factions", {}) if isinstance(fm, dict) else {}).keys())
    min_games = _int(cfg.get("min_games", 1))
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    details: dict[str, Any] = {}
    failures: list[str] = []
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
        details[faction] = {"wins": wins, "losses": losses, "draws": draws, "decided": decided, "win_rate": rate}
        if decided < min_games:
            failures.append(f"{faction}: only {decided} decided games (< {min_games})")
        elif not (low <= rate <= high):
            failures.append(f"{faction}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%")
    summary = "all factions within band" if not failures else "; ".join(failures)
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
    fm = report.get("faction_matrix", {}) if isinstance(report, dict) else {}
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
    details = {
        "scope": scope,
        "first_player_wins": wins,
        "second_player_wins": losses,
        "draws": draws,
        "decided": decided,
        "win_rate": rate,
    }
    if decided < min_games:
        return _result(req, False, f"{decided} decided games (< {min_games})", details)
    passed = low <= rate <= high
    summary = f"{100 * rate:.1f}% ({wins}/{decided}, first player) within {100 * low:.0f}-{100 * high:.0f}%"
    if not passed:
        summary = f"{100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%"
    return _result(req, passed, summary, details)


def _avg_turns(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": str(cfg.get("id", "game_length")), **_meta(cfg)}
    fm = report.get("faction_matrix", {}) if isinstance(report, dict) else {}
    fm = fm if isinstance(fm, dict) else {}
    completed = _int(fm.get("games_completed", 0))
    total_turns = _int(fm.get("total_turns", 0))
    average = (float(total_turns) / completed) if completed else 0.0
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1e9))
    min_games = _int(cfg.get("min_games", 1))
    details = {"games_completed": completed, "total_turns": total_turns, "average_turns": average}
    if completed < min_games:
        return _result(req, False, f"{completed} games (< {min_games})", details)
    passed = low <= average <= high
    return _result(
        req,
        passed,
        f"average {average:.1f} turns (required {low:.0f}-{high:.0f})",
        details,
    )


def _roster_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": str(cfg.get("id", "roster_win_rate")), **_meta(cfg)}
    matrix_key = str(cfg.get("matrix", "leader_matrix"))
    matrix = report.get(matrix_key, {}) if isinstance(report, dict) else {}
    entries = matrix.get("entries", {}) if isinstance(matrix, dict) else {}
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    min_games = _int(cfg.get("min_games", 1))
    details: dict[str, Any] = {}
    failures: list[str] = []
    if not entries:
        return _result(req, False, f"no {matrix_key} entries", details)
    for entry_id, entry in sorted(entries.items()):
        if not isinstance(entry, dict):
            failures.append(f"{entry_id}: invalid entry")
            continue
        wins = _int(entry.get("wins", 0))
        losses = _int(entry.get("losses", 0))
        draws = _int(entry.get("draws", 0))
        decided = wins + losses
        rate = _rate(wins, decided)
        details[str(entry_id)] = {"wins": wins, "losses": losses, "draws": draws, "decided": decided, "win_rate": rate}
        if decided < min_games:
            failures.append(f"{entry_id}: only {decided} decided games (< {min_games})")
        elif not (low <= rate <= high):
            failures.append(f"{entry_id}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%")
    summary = "all entries within band" if not failures else "; ".join(failures[:8])
    return _result(req, not failures, summary, details)


def _card_win_rate(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "card_win_rate", **_meta(cfg)}
    fm = report.get("faction_matrix", {}) if isinstance(report, dict) else {}
    cards = fm.get("cards", {}) if isinstance(fm, dict) else {}
    low = float(cfg.get("min", 0.0))
    high = float(cfg.get("max", 1.0))
    min_games = _int(cfg.get("min_games", 1))
    min_eligible = _int(cfg.get("min_eligible_cards", 0))
    eligible: dict[str, Any] = {}
    failures: list[str] = []
    for card_id, card in sorted(cards.items()):
        if not isinstance(card, dict):
            continue
        wins = _int(card.get("wins_when_played", 0))
        losses = _int(card.get("losses_when_played", 0))
        decided = wins + losses
        if decided < min_games:
            continue
        rate = _rate(wins, decided)
        eligible[str(card_id)] = {"wins": wins, "losses": losses, "decided": decided, "win_rate": rate}
        if not (low <= rate <= high):
            failures.append(f"{card_id}: {100 * rate:.1f}% ({wins}/{decided}) outside {100 * low:.0f}-{100 * high:.0f}%")
    if len(eligible) < min_eligible:
        failures.append(f"only {len(eligible)} eligible cards with >= {min_games} played games (need {min_eligible})")
    summary = (
        f"{len(eligible)} eligible cards all within band"
        if not failures
        else "; ".join(failures[:8])
    )
    return _result(req, not failures, summary, {"eligible_cards": eligible, "failures": failures})


def _minimum_games(report: dict[str, Any], cfg: dict[str, Any]) -> dict[str, Any]:
    req = {"id": "minimum_sample", **_meta(cfg)}
    total = 0
    if isinstance(report, dict):
        for key in ("faction_matrix", "leader_matrix", "doctrine_matrix"):
            matrix = report.get(key, {})
            if isinstance(matrix, dict):
                total += _int(matrix.get("games_completed", 0))
    min_games = _int(cfg.get("min_games", 0))
    return _result(
        req,
        total >= min_games,
        f"{total} completed matches (minimum {min_games})",
        {"total_games": total, "minimum": min_games},
    )


def _meta(cfg: dict[str, Any]) -> dict[str, Any]:
    return {
        "required": bool(cfg.get("required", True)),
        "description": str(cfg.get("description", "")),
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
            result = _simulation_integrity(report, scenario)
        elif kind == "scenario_coverage":
            result = _scenario_coverage(report, scenario)
        elif kind == "minimum_games":
            result = _minimum_games(report, req)
        elif kind == "faction_win_rate":
            result = _faction_win_rate(report, req)
        elif kind == "matchup_win_rate":
            result = _matchup_win_rate(report, req)
        elif kind == "first_player_win_rate":
            result = _first_player_win_rate(report, req)
        elif kind == "avg_turns":
            result = _avg_turns(report, req)
        elif kind == "roster_win_rate":
            result = _roster_win_rate(report, req)
        elif kind == "card_win_rate":
            result = _card_win_rate(report, req)
        else:
            result = _result(
                {**req, "id": str(raw_req.get("id", kind))},
                False,
                f"unknown requirement kind: {kind}",
            )
        # Preserve the configured requirement id/kind if the helper used its own defaults.
        result["id"] = str(raw_req.get("id", result.get("id", "")))
        result["kind"] = kind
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
