#!/usr/bin/env python3
"""Compare two balance reports with CI-aware deltas and optional paired games.

Examples:
    python tools/balance_diff.py --before reports/base/balance-report.json \\
        --after reports/cand/balance-report.json --out-dir reports/diff
    python tools/balance_diff.py --snapshot reports/base/balance-report.json \\
        --out reports/baselines/gen01-base.json
    python tools/balance_diff.py --before old.json --after new.json \\
        --games-before reports/base/games.jsonl --games-after reports/cand/games.jsonl

Analysis-only: never touches game rules or content. The tool reports metadata
comparability, per-format metric deltas with 95% intervals, optional paired
McNemar/delta summaries from per-game JSONL, and a compact baseline snapshot
format suitable for a reviewed baseline file.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any, Iterable

import balance_stats

REPO_ROOT = Path(__file__).resolve().parent.parent
PROVENANCE_KEYS = (
    ("content_hash", "content_hash"),
    ("engine_hash", "engine_hash"),
    ("harness_hash", "harness_hash"),
    ("bot_policy.hash", "bot_policy"),
)
FACTION_BAND_1V1 = (0.4, 0.6)
MATCHUP_BAND = (0.3, 0.7)


def _fmt_sections(report: dict[str, Any]) -> dict[str, dict[str, Any]]:
    raw = report.get("formats") if isinstance(report, dict) else None
    if isinstance(raw, dict) and raw:
        return {str(fmt): section for fmt, section in raw.items() if isinstance(section, dict)}
    return {
        "1v1": {
            "format": "1v1",
            "faction_matrix": report.get("faction_matrix", {}) if isinstance(report, dict) else {},
            "leader_matrix": report.get("leader_matrix", {}) if isinstance(report, dict) else {},
            "doctrine_matrix": report.get("doctrine_matrix", {}) if isinstance(report, dict) else {},
        }
    }


def _get_meta(report: dict[str, Any], key: str) -> Any:
    if key == "bot_policy.hash":
        policy = report.get("bot_policy")
        return policy.get("hash") if isinstance(policy, dict) else None
    return report.get(key)


def compare_metadata(before: dict[str, Any], after: dict[str, Any]) -> dict[str, Any]:
    """Check whether two reports were produced with compatible instruments/content."""
    checked: dict[str, Any] = {}
    differences: list[str] = []
    checked_fields = 0
    for key, _label in PROVENANCE_KEYS:
        b = _get_meta(before, key)
        a = _get_meta(after, key)
        if b is None and a is None:
            continue
        checked_fields += 1
        checked[key] = {"before": b, "after": a, "same": b == a}
        if b != a:
            differences.append(key)
    seed_bank_differs = False
    b_bank = before.get("seed_bank") if isinstance(before.get("seed_bank"), dict) else {}
    a_bank = after.get("seed_bank") if isinstance(after.get("seed_bank"), dict) else {}
    if b_bank or a_bank:
        seed_bank_differs = (
            b_bank.get("id") != a_bank.get("id")
            or b_bank.get("master_seed") != a_bank.get("master_seed")
        )
    return {
        "provenance_checked": checked_fields > 0,
        "comparable": not differences,
        "differences": differences,
        "checked": checked,
        "seed_bank_differs": seed_bank_differs,
        "before": {
            "schema_version": before.get("schema_version"),
            "profile": before.get("profile"),
            "seed": before.get("seed"),
            "bot": before.get("bot"),
            "seed_bank": b_bank,
            "content_hash": before.get("content_hash"),
            "engine_hash": before.get("engine_hash"),
            "harness_hash": before.get("harness_hash"),
            "bot_policy": before.get("bot_policy"),
        },
        "after": {
            "schema_version": after.get("schema_version"),
            "profile": after.get("profile"),
            "seed": after.get("seed"),
            "bot": after.get("bot"),
            "seed_bank": a_bank,
            "content_hash": after.get("content_hash"),
            "engine_hash": after.get("engine_hash"),
            "harness_hash": after.get("harness_hash"),
            "bot_policy": after.get("bot_policy"),
        },
    }


def _rate_metric(wins: int, decided: int, draws: int = 0, games: int | None = None) -> dict[str, Any]:
    rate = (wins / decided) if decided > 0 else 0.0
    lo, hi = balance_stats.wilson_interval(wins, decided)
    out = {
        "kind": "rate",
        "wins": int(wins),
        "decided": int(decided),
        "draws": int(draws),
        "rate": rate,
        "ci95": [lo, hi],
    }
    if games is not None:
        out["games"] = int(games)
    return out


def _mean_metric(value: float, count: int, stdev: float | None = None) -> dict[str, Any]:
    out: dict[str, Any] = {"kind": "mean", "value": float(value), "count": int(count)}
    if stdev is not None:
        out["stdev"] = float(stdev)
    return out


def extract_metrics(report: dict[str, Any], include_cards: bool = True) -> dict[str, dict[str, Any]]:
    """Extract primary per-format metrics keyed by stable metric IDs."""
    metrics: dict[str, dict[str, Any]] = {}
    for format_id, section in _fmt_sections(report).items():
        fm = section.get("faction_matrix", {})
        if not isinstance(fm, dict) or not fm:
            continue
        players = int(fm.get("player_count", 2) or 2)
        extra_base = {"format": format_id}
        factions = fm.get("factions", {})
        if format_id == "1v1":
            matchups = fm.get("matchups", {}) if isinstance(fm.get("matchups", {}), dict) else {}
            names = sorted(factions.keys()) if isinstance(factions, dict) else []
            for faction in names:
                wins = losses = draws = 0
                for a in names:
                    if a == faction:
                        continue
                    a_wins = b_wins = d = 0
                    m1 = matchups.get(f"{faction}_vs_{a}", {})
                    m2 = matchups.get(f"{a}_vs_{faction}", {})
                    if isinstance(m1, dict):
                        a_wins += int(m1.get("seat0_wins", 0) or 0)
                        b_wins += int(m1.get("seat1_wins", 0) or 0)
                        d += int(m1.get("draws", 0) or 0)
                    if isinstance(m2, dict):
                        a_wins += int(m2.get("seat1_wins", 0) or 0)
                        b_wins += int(m2.get("seat0_wins", 0) or 0)
                        d += int(m2.get("draws", 0) or 0)
                    wins += a_wins
                    losses += b_wins
                    draws += d
                decided = wins + losses
                metrics[f"1v1:faction_non_mirror:{faction}"] = {
                    **_rate_metric(wins, decided, draws),
                    "kind": "rate",
                    "format": format_id,
                    "entity": faction,
                    "metric": "faction_non_mirror_win_rate",
                }
            for i, a in enumerate(names):
                for b in names[i + 1 :]:
                    m1 = matchups.get(f"{a}_vs_{b}", {})
                    m2 = matchups.get(f"{b}_vs_{a}", {})
                    if not isinstance(m1, dict) or not isinstance(m2, dict):
                        continue
                    a_wins = int(m1.get("seat0_wins", 0) or 0) + int(m2.get("seat1_wins", 0) or 0)
                    b_wins = int(m1.get("seat1_wins", 0) or 0) + int(m2.get("seat0_wins", 0) or 0)
                    draws = int(m1.get("draws", 0) or 0) + int(m2.get("draws", 0) or 0)
                    metrics[f"1v1:matchup:{a}_vs_{b}"] = {
                        **_rate_metric(a_wins, a_wins + b_wins, draws),
                        "format": format_id,
                        "entity": f"{a}_vs_{b}",
                        "metric": "matchup_win_rate",
                    }
        elif isinstance(factions, dict):
            for faction, entry in sorted(factions.items()):
                if not isinstance(entry, dict):
                    continue
                wins = int(entry.get("wins", 0) or 0)
                losses = int(entry.get("losses", 0) or 0)
                draws = int(entry.get("draws", 0) or 0)
                metrics[f"{format_id}:faction_seat:{faction}"] = {
                    **_rate_metric(wins, wins + losses, draws, games=int(entry.get("games", 0) or 0)),
                    "format": format_id,
                    "entity": faction,
                    "metric": "faction_seat_win_rate",
                }
        teams = fm.get("teams", {})
        if isinstance(teams, dict):
            for team_id, entry in sorted(teams.items()):
                if not isinstance(entry, dict):
                    continue
                wins = int(entry.get("wins", 0) or 0)
                losses = int(entry.get("losses", 0) or 0)
                draws = int(entry.get("draws", 0) or 0)
                metrics[f"{format_id}:team:{team_id}"] = {
                    **_rate_metric(wins, wins + losses, draws, games=int(entry.get("games", 0) or 0)),
                    "format": format_id,
                    "entity": team_id,
                    "metric": "team_win_rate",
                }
        fp = fm.get("first_player", {})
        if isinstance(fp, dict) and fp:
            wins = int(fp.get("first_player_wins", 0) or 0)
            losses = int(fp.get("second_player_wins", 0) or 0)
            metrics[f"{format_id}:first_player:all"] = {
                **_rate_metric(wins, wins + losses, int(fp.get("draws", 0) or 0)),
                "format": format_id,
                "entity": "all",
                "metric": "first_player_win_rate",
            }
        mfp = fm.get("mirror_first_player", {})
        if isinstance(mfp, dict) and int(mfp.get("games", 0) or 0) > 0:
            wins = int(mfp.get("first_player_wins", 0) or 0)
            losses = int(mfp.get("second_player_wins", 0) or 0)
            metrics[f"{format_id}:mirror_first_player:all"] = {
                **_rate_metric(wins, wins + losses, int(mfp.get("draws", 0) or 0), games=int(mfp.get("games", 0) or 0)),
                "format": format_id,
                "entity": "all",
                "metric": "mirror_first_player_win_rate",
            }
        completed = int(fm.get("games_completed", 0) or 0)
        total_turns = int(fm.get("total_turns", 0) or 0)
        if completed > 0:
            turn_stats = fm.get("turn_stats") if isinstance(fm.get("turn_stats"), dict) else {}
            divisor = players if format_id != "1v1" and players > 0 else 1
            metrics[f"{format_id}:avg_turns:all"] = {
                **_mean_metric(
                    total_turns / (completed * divisor),
                    completed,
                    float(turn_stats.get("stdev", 0.0)) / divisor if turn_stats else None,
                ),
                "format": format_id,
                "entity": "all",
                "metric": "average_game_length",
                "unit": "turns" if format_id == "1v1" else "rounds",
            }
            if turn_stats and int(turn_stats.get("count", 0) or 0) > 0:
                metrics[f"{format_id}:p90_turns:all"] = {
                    **_mean_metric(float(turn_stats.get("p90", 0.0)) / divisor, completed),
                    "format": format_id,
                    "entity": "all",
                    "metric": "p90_game_length",
                    "unit": "turns" if format_id == "1v1" else "rounds",
                }
        end_reasons = fm.get("end_reasons") if isinstance(fm.get("end_reasons"), dict) else {}
        if "deck_out_games" in fm or end_reasons:
            deck_out = fm.get("deck_out_games")
            if deck_out is None:
                deck_out = int(end_reasons.get("empty_deck_draw", 0) or 0) + int(end_reasons.get("empty_deck", 0) or 0)
            deck_out = int(deck_out)
            metrics[f"{format_id}:deck_out:all"] = {
                **_rate_metric(deck_out, completed),
                "kind": "rate",
                "format": format_id,
                "entity": "all",
                "metric": "deck_out_rate",
                "games_completed": completed,
            }
        # Roster matrices (1v1 separate matrices; other formats rotated in faction matrix).
        for roster_kind, matrix_key in (("leader", "leader_matrix"), ("doctrine", "doctrine_matrix")):
            matrix = section.get(matrix_key, {})
            entries = matrix.get("entries", {}) if isinstance(matrix, dict) else {}
            if roster_kind == "leader" and not entries:
                entries = fm.get("leaders", {})
            if roster_kind == "doctrine" and not entries:
                entries = fm.get("doctrines", {})
            if not isinstance(entries, dict):
                continue
            for entry_id, entry in sorted(entries.items()):
                if not isinstance(entry, dict):
                    continue
                wins = int(entry.get("wins", 0) or 0)
                losses = int(entry.get("losses", 0) or 0)
                draws = int(entry.get("draws", 0) or 0)
                metrics[f"{format_id}:{roster_kind}:{entry_id}"] = {
                    **_rate_metric(wins, wins + losses, draws, games=int(entry.get("games", 0) or 0)),
                    "format": format_id,
                    "entity": str(entry_id),
                    "metric": f"{roster_kind}_win_rate",
                }
        if include_cards:
            cards = fm.get("cards", {})
            if isinstance(cards, dict):
                for card_id, card in sorted(cards.items()):
                    if not isinstance(card, dict):
                        continue
                    wins = int(card.get("wins_when_played", 0) or 0)
                    losses = int(card.get("losses_when_played", 0) or 0)
                    if wins + losses <= 0 and int(card.get("games_drawn", 0) or 0) <= 0:
                        continue
                    metrics[f"{format_id}:card:{card_id}"] = {
                        **_rate_metric(wins, wins + losses, int(card.get("draws_when_played", 0) or 0),
                                       games=int(card.get("games_played", 0) or 0)),
                        "format": format_id,
                        "entity": str(card_id),
                        "metric": "card_win_rate_when_played",
                        "games_drawn": int(card.get("games_drawn", 0) or 0),
                        "game_count": int(card.get("games_played", 0) or 0),
                    }
    return metrics


def _delta_between(before: dict[str, Any] | None, after: dict[str, Any] | None) -> dict[str, Any]:
    if before is None or after is None:
        return {"delta": None, "delta_ci95": None}
    if before.get("kind") == "rate" and after.get("kind") == "rate":
        if before.get("decided", 0) > 0 and after.get("decided", 0) > 0:
            result = balance_stats.difference_ci(
                int(before.get("wins", 0)),
                int(before.get("decided", 0)),
                int(after.get("wins", 0)),
                int(after.get("decided", 0)),
            )
            return {"delta": result["delta"], "delta_ci95": result["ci95"]}
        return {"delta": float(after.get("rate", 0.0)) - float(before.get("rate", 0.0)), "delta_ci95": None}
    if before.get("kind") == "mean" and after.get("kind") == "mean":
        delta = float(after.get("value", 0.0)) - float(before.get("value", 0.0))
        ci = None
        if (
            before.get("stdev") is not None
            and after.get("stdev") is not None
            and int(before.get("count", 0)) > 0
            and int(after.get("count", 0)) > 0
        ):
            se = math.sqrt(
                (float(before["stdev"]) ** 2) / int(before["count"])
                + (float(after["stdev"]) ** 2) / int(after["count"])
            )
            ci = [delta - 1.96 * se, delta + 1.96 * se]
        return {"delta": delta, "delta_ci95": ci}
    return {"delta": None, "delta_ci95": None}


def compare_reports(
    before: dict[str, Any], after: dict[str, Any], include_cards: bool = True
) -> dict[str, Any]:
    """Return metadata comparison and per-metric CI-aware deltas."""
    metadata = compare_metadata(before, after)
    before_metrics = extract_metrics(before, include_cards=include_cards)
    after_metrics = extract_metrics(after, include_cards=include_cards)
    keys = sorted(set(before_metrics.keys()) | set(after_metrics.keys()))
    metrics: dict[str, dict[str, Any]] = {}
    for key in keys:
        b = before_metrics.get(key)
        a = after_metrics.get(key)
        delta_info = _delta_between(b, a)
        status = "both" if b is not None and a is not None else ("removed" if a is None else "added")
        template = b if b is not None else a
        assert template is not None
        metrics[key] = {
            "metric": template.get("metric"),
            "format": template.get("format"),
            "entity": template.get("entity"),
            "before": b,
            "after": a,
            "delta": delta_info["delta"],
            "delta_ci95": delta_info["delta_ci95"],
            "status": status,
        }
    return {
        "schema_version": 1,
        "kind": "balance-diff",
        "metadata": metadata,
        "metrics": metrics,
        "summary": {
            "metric_count": len(metrics),
            "changed": sum(
                1
                for m in metrics.values()
                if m["delta"] is not None and abs(float(m["delta"])) > 1e-12
            ),
            "comparable": metadata["comparable"],
        },
    }


def find_regressions(diff: dict[str, Any], threshold: float = 0.03) -> list[dict[str, Any]]:
    """Conservative regression flags (hard-ish signals only, never raw noise).

    - deck-out rate increases by at least max(threshold, 0.02) with a delta CI
      whose lower bound is above zero (or enough evidence when CI is missing).
    - a 1v1 faction non-mirror rate leaves the 40-60% band with a delta CI
      excluding zero; a 1v1 matchup leaves 30-70% similarly.
    """
    findings: list[dict[str, Any]] = []
    deck_threshold = max(float(threshold), 0.02)
    for key, item in diff.get("metrics", {}).items():
        if item.get("status") != "both":
            continue
        delta = item.get("delta")
        if delta is None:
            continue
        ci = item.get("delta_ci95")
        before = item.get("before") or {}
        after = item.get("after") or {}
        metric = str(item.get("metric", ""))
        significant = ci is not None and (
            (float(delta) > 0 and float(ci[0]) > 0) or (float(delta) < 0 and float(ci[1]) < 0)
        )
        if metric == "deck_out_rate":
            if float(delta) >= deck_threshold and (significant or ci is None):
                findings.append(
                    {
                        "metric_key": key,
                        "kind": "deck_out_regression",
                        "delta": delta,
                        "delta_ci95": ci,
                        "reason": f"deck-out rate increased by {100 * float(delta):.1f} pts",
                    }
                )
            continue
        if metric == "faction_non_mirror_win_rate":
            band = FACTION_BAND_1V1
        elif metric == "matchup_win_rate":
            band = MATCHUP_BAND
        else:
            continue
        if before.get("kind") != "rate" or after.get("kind") != "rate":
            continue
        before_side = balance_stats.band_side(
            int(before.get("wins", 0)), int(before.get("decided", 0)), band[0], band[1]
        )
        after_side = balance_stats.band_side(
            int(after.get("wins", 0)), int(after.get("decided", 0)), band[0], band[1]
        )
        if before_side == "" and after_side != "" and (significant or ci is None):
            findings.append(
                {
                    "metric_key": key,
                    "kind": "band_exit",
                    "delta": delta,
                    "delta_ci95": ci,
                    "reason": f"rate moved outside {int(band[0] * 100)}-{int(band[1] * 100)}% band",
                }
            )
    return findings


def make_baseline_summary(report: dict[str, Any]) -> dict[str, Any]:
    """Compact, reviewable baseline snapshot (no per-game bloat)."""
    metadata = compare_metadata(report, report)
    metrics = extract_metrics(report)
    return {
        "schema_version": 1,
        "kind": "balance-baseline",
        "source_schema_version": report.get("schema_version"),
        "tool_version": report.get("tool_version"),
        "profile": report.get("profile"),
        "seed": report.get("seed"),
        "bot": report.get("bot"),
        "bot_policy": report.get("bot_policy"),
        "seed_bank": report.get("seed_bank"),
        "content_hash": report.get("content_hash"),
        "engine_hash": report.get("engine_hash"),
        "harness_hash": report.get("harness_hash"),
        "metadata": metadata["after"],
        "metrics": metrics,
    }


def write_baseline_file(report: dict[str, Any], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(make_baseline_summary(report), indent=2, sort_keys=True) + "\n", encoding="utf-8")


def load_jsonl(path: Path) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line:
            records.append(json.loads(line))
    return records


def _winning_seats(record: dict[str, Any]) -> set[int]:
    if bool(record.get("is_draw", False)):
        return set()
    raw = record.get("winning_seats")
    seats: set[int] = set()
    if isinstance(raw, list):
        for value in raw:
            try:
                seats.add(int(value))
            except (TypeError, ValueError):
                pass
    if not seats:
        try:
            winner = int(record.get("winner_seat", -1))
            if winner >= 0:
                seats.add(winner)
        except (TypeError, ValueError):
            pass
    return seats


def _record_entities(record: dict[str, Any]) -> dict[str, bool]:
    winning = _winning_seats(record)
    entities: dict[str, bool] = {}
    seats = record.get("seats") if isinstance(record.get("seats"), list) else []
    for raw_seat in seats:
        if not isinstance(raw_seat, dict):
            continue
        try:
            seat = int(raw_seat.get("seat", -1))
        except (TypeError, ValueError):
            continue
        if seat < 0:
            continue
        won = seat in winning
        entities[f"seat:{seat}"] = won
        faction = str(raw_seat.get("faction", ""))
        if faction:
            entities[f"faction:{faction}"] = bool(entities.get(f"faction:{faction}", False) or won)
        team = str(raw_seat.get("team", ""))
        if team:
            entities[f"team:{team}"] = bool(entities.get(f"team:{team}", False) or won)
    return entities


def compare_paired_records(
    before_records: Iterable[dict[str, Any]], after_records: Iterable[dict[str, Any]]
) -> dict[str, Any]:
    """Pair JSONL records by (format, matrix, seed) and summarize paired outcomes."""
    before_map: dict[tuple[str, str, int], dict[str, Any]] = {}
    after_map: dict[tuple[str, str, int], dict[str, Any]] = {}
    for record in before_records:
        key = (str(record.get("format", "")), str(record.get("matrix", "faction_matrix")), int(record.get("seed", -1)))
        before_map[key] = record
    for record in after_records:
        key = (str(record.get("format", "")), str(record.get("matrix", "faction_matrix")), int(record.get("seed", -1)))
        after_map[key] = record
    matched_keys = sorted(set(before_map.keys()) & set(after_map.keys()))
    entity_outcomes: dict[str, tuple[list[bool], list[bool]]] = {}
    turns_before: list[float] = []
    turns_after: list[float] = []
    for key in matched_keys:
        b = before_map[key]
        a = after_map[key]
        b_entities = _record_entities(b)
        a_entities = _record_entities(a)
        for entity in sorted(set(b_entities.keys()) | set(a_entities.keys())):
            bucket = entity_outcomes.setdefault(entity, ([], []))
            bucket[0].append(bool(b_entities.get(entity, False)))
            bucket[1].append(bool(a_entities.get(entity, False)))
        turns_before.append(float(b.get("turns", 0) or 0))
        turns_after.append(float(a.get("turns", 0) or 0))
    entities: dict[str, dict[str, Any]] = {}
    for entity in sorted(entity_outcomes.keys()):
        before_outcomes, after_outcomes = entity_outcomes[entity]
        table = balance_stats.paired_table_from_outcomes(before_outcomes, after_outcomes)
        summary = balance_stats.paired_binary_summary(
            table["b"], table["c"], table["n"], both_win=table["both_win"], neither=table["neither"]
        )
        summary["win_rate_before"] = sum(before_outcomes) / table["n"] if table["n"] else 0.0
        summary["win_rate_after"] = sum(after_outcomes) / table["n"] if table["n"] else 0.0
        entities[entity] = summary
    turns_summary: dict[str, Any] | None = None
    n = len(matched_keys)
    if n > 0:
        diffs = [a - b for b, a in zip(turns_before, turns_after)]
        mean_diff = sum(diffs) / n
        mean_before = sum(turns_before) / n
        mean_after = sum(turns_after) / n
        if n > 1:
            variance = sum((d - mean_diff) ** 2 for d in diffs) / n
            se = math.sqrt(variance / n)
            ci: list[float] | None = [mean_diff - 1.96 * se, mean_diff + 1.96 * se]
        else:
            se = 0.0
            ci = None
        turns_summary = {
            "n": n,
            "mean_before": mean_before,
            "mean_after": mean_after,
            "delta": mean_diff,
            "se": se,
            "ci95": ci,
            "changed_count": sum(1 for d in diffs if abs(d) > 1e-9),
        }
    return {
        "matched": n,
        "unmatched_before": len(set(before_map.keys()) - set(after_map.keys())),
        "unmatched_after": len(set(after_map.keys()) - set(before_map.keys())),
        "entities": entities,
        "turns": turns_summary,
    }


def render_diff_markdown(diff: dict[str, Any]) -> str:
    lines: list[str] = []
    add = lines.append
    metadata = diff.get("metadata", {})
    add("# Iron Charter — Balance Report Diff")
    add("")
    comparable = "yes" if metadata.get("comparable") else "no (instrument/content changed)"
    add(f"- Provenance comparable: **{comparable}**")
    if metadata.get("differences"):
        add(f"- Differing provenance fields: {', '.join(metadata['differences'])}")
    if not metadata.get("provenance_checked"):
        add("- Provenance not present on one/both reports; comparability unknown.")
    if metadata.get("seed_bank_differs"):
        add("- Seed bank differs between reports; deltas include seed-bank variation (use paired JSONL for causal deltas).")
    add("")
    add("## Rate / mean deltas")
    add("")
    add("| Metric | Before | After | Delta | Delta 95% CI |")
    add("| --- | --- | --- | --- | --- |")

    def _format_metric(metric: dict[str, Any] | None) -> str:
        if not metric:
            return "n/a"
        if metric.get("kind") == "rate":
            lo, hi = metric.get("ci95", [0.0, 1.0])
            return (
                f"{100 * float(metric.get('rate', 0.0)):.1f}% "
                f"({metric.get('wins', 0)}/{metric.get('decided', 0)}) "
                f"[{100 * lo:.0f}-{100 * hi:.0f}%]"
            )
        return f"{float(metric.get('value', 0.0)):.2f} (n={metric.get('count', 0)})"

    for key, item in sorted(diff.get("metrics", {}).items()):
        if item.get("status") != "both":
            continue
        before = item.get("before") or {}
        after = item.get("after") or {}
        delta = item.get("delta")
        ci = item.get("delta_ci95")
        if before.get("kind") == "rate":
            delta_text = f"{100 * float(delta):+.1f} pp" if delta is not None else "n/a"
            ci_text = (
                f"[{100 * float(ci[0]):+.1f}, {100 * float(ci[1]):+.1f}] pp" if ci is not None else "n/a"
            )
        else:
            delta_text = f"{float(delta):+.2f}" if delta is not None else "n/a"
            ci_text = f"[{float(ci[0]):+.2f}, {float(ci[1]):+.2f}]" if ci is not None else "n/a"
        add(f"| `{key}` | {_format_metric(before)} | {_format_metric(after)} | {delta_text} | {ci_text} |")
    add("")
    paired = diff.get("paired")
    if isinstance(paired, dict):
        add("## Paired per-game comparison (same seeds)")
        add("")
        add(
            f"- Matched games: **{paired.get('matched', 0)}** "
            f"(unmatched before {paired.get('unmatched_before', 0)}, after {paired.get('unmatched_after', 0)})"
        )
        turns = paired.get("turns")
        if isinstance(turns, dict):
            ci = turns.get("ci95")
            ci_text = f"[{ci[0]:+.2f}, {ci[1]:+.2f}]" if ci else "n/a"
            add(
                f"- Turns: before {turns.get('mean_before', 0):.2f}, after {turns.get('mean_after', 0):.2f}, "
                f"delta {turns.get('delta', 0):+.2f} (95% CI {ci_text}); changed on {turns.get('changed_count', 0)} games"
            )
        add("")
        add("| Entity | n | Before | After | Delta | McNemar p | Discordant (b/c) |")
        add("| --- | ---: | ---: | ---: | ---: | ---: | --- |")
        for entity, summary in sorted(paired.get("entities", {}).items()):
            add(
                f"| `{entity}` | {summary.get('n', 0)} | {100 * summary.get('win_rate_before', 0):.1f}% | "
                f"{100 * summary.get('win_rate_after', 0):.1f}% | {100 * summary.get('delta', 0):+.1f} pp | "
                f"{summary.get('p_value', 1.0):.3f} | {summary.get('b', 0)}/{summary.get('c', 0)} |"
            )
        add("")
    findings = diff.get("regressions") or []
    if findings:
        add("## Regression flags")
        add("")
        for finding in findings:
            add(f"- `{finding.get('metric_key')}`: {finding.get('reason')}")
        add("")
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Compare balance report JSONs and/or per-game JSONL.")
    parser.add_argument("--before", default=None, help="Baseline balance-report.json")
    parser.add_argument("--after", default=None, help="Candidate balance-report.json")
    parser.add_argument("--snapshot", default=None, help="Report JSON to turn into a compact baseline snapshot")
    parser.add_argument("--out", default=None, help="Output path for --snapshot")
    parser.add_argument("--out-dir", default=None, help="Directory for balance-diff.json and balance-diff.md")
    parser.add_argument("--games-before", default=None, help="Baseline per-game JSONL")
    parser.add_argument("--games-after", default=None, help="Candidate per-game JSONL")
    parser.add_argument("--no-cards", action="store_true", help="Omit card metrics from the diff")
    parser.add_argument("--fail-on-regression", action="store_true")
    parser.add_argument("--regression-threshold", type=float, default=0.03)
    args = parser.parse_args(argv)

    if args.snapshot:
        if not args.out:
            print("ERROR: --snapshot requires --out PATH", file=sys.stderr)
            return 2
        report_path = Path(args.snapshot)
        if not report_path.exists():
            print(f"ERROR: report not found: {report_path}", file=sys.stderr)
            return 1
        report = json.loads(report_path.read_text(encoding="utf-8"))
        write_baseline_file(report, Path(args.out))
        print(f"Wrote {args.out}")
        return 0
    if not args.before or not args.after:
        print("ERROR: --before and --after are required (or use --snapshot)", file=sys.stderr)
        return 2
    before_path = Path(args.before)
    after_path = Path(args.after)
    for path in (before_path, after_path):
        if not path.exists():
            print(f"ERROR: report not found: {path}", file=sys.stderr)
            return 1
    before = json.loads(before_path.read_text(encoding="utf-8"))
    after = json.loads(after_path.read_text(encoding="utf-8"))
    diff = compare_reports(before, after, include_cards=not args.no_cards)
    if args.games_before or args.games_after:
        if not (args.games_before and args.games_after):
            print("ERROR: provide both --games-before and --games-after", file=sys.stderr)
            return 2
        games_before_path = Path(args.games_before)
        games_after_path = Path(args.games_after)
        for path in (games_before_path, games_after_path):
            if not path.exists():
                print(f"ERROR: games JSONL not found: {path}", file=sys.stderr)
                return 1
        diff["paired"] = compare_paired_records(
            load_jsonl(games_before_path), load_jsonl(games_after_path)
        )
    if args.fail_on_regression:
        diff["regressions"] = find_regressions(diff, threshold=args.regression_threshold)
    payload = json.dumps(diff, indent=2, sort_keys=True) + "\n"
    if args.out_dir:
        out_dir = Path(args.out_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "balance-diff.json").write_text(payload, encoding="utf-8")
        (out_dir / "balance-diff.md").write_text(render_diff_markdown(diff), encoding="utf-8")
        print(f"Wrote {out_dir / 'balance-diff.json'}")
        print(f"Wrote {out_dir / 'balance-diff.md'}")
    else:
        print(render_diff_markdown(diff))
    print(
        f"Comparable={diff['metadata']['comparable']} "
        f"metrics={diff['summary']['metric_count']} changed={diff['summary']['changed']}"
    )
    if args.fail_on_regression:
        findings = diff.get("regressions") or []
        if findings:
            print(f"Regression flags found: {len(findings)}")
            return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
