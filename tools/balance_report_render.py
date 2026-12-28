"""Markdown rendering and provisional flags for balance reports (1v1/2v2/3v3)."""

from __future__ import annotations

from typing import Any

import balance_stats


def wilson(wins: int, n: int, z: float = 1.96) -> tuple[float, float]:
    """Backward-compatible alias for balance_stats.wilson_interval."""
    return balance_stats.wilson_interval(wins, n, z)


def pct(wins: int, n: int) -> str:
    if n <= 0:
        return "n/a"
    return f"{100.0 * wins / n:.1f}%"


def rate_ci(wins: int, n: int) -> str:
    if n <= 0:
        return "n/a"
    lo, hi = wilson(wins, n)
    return f"{100.0 * wins / n:.1f}% [{100.0 * lo:.0f}–{100.0 * hi:.0f}%]"


def table(headers: list[str], rows: list[list[str]]) -> list[str]:
    out = [
        "| " + " | ".join(headers) + " |",
        "| " + " | ".join(["---"] * len(headers)) + " |",
    ]
    for row in rows:
        out.append("| " + " | ".join(str(c).replace("|", "\\|") for c in row) + " |")
    return out


def avg(total: float | int, n: int) -> float:
    return (float(total) / float(n)) if n else 0.0


def frac(num: int, den: int) -> float:
    return (float(num) / float(den)) if den else 0.0


def _nonzero_counters(counters: dict, limit: int = 6) -> str:
    items = [(k, int(v)) for k, v in counters.items() if int(v or 0) > 0]
    items.sort(key=lambda kv: (-kv[1], kv[0]))
    return ", ".join(f"{k}={v}" for k, v in items[:limit])


def _scenario_signal(probe: dict) -> str:
    parts: list[str] = []
    counters = _nonzero_counters(probe.get("counters", {}))
    if counters:
        parts.append(counters)
    deltas = probe.get("state_deltas", {})
    key_map = {
        "opp_life_delta": "opp_life",
        "own_life_delta": "own_life",
        "own_capacity_delta": "own_cap",
        "opp_capacity_delta": "opp_cap",
        "own_hand_delta": "hand",
        "own_deck_delta": "deck",
        "opp_hand_delta": "opp_hand",
        "own_processed_delta": "processed",
        "own_units_delta": "own_units",
        "opp_units_delta": "opp_units",
        "own_unit_power_delta": "own_power",
        "own_unit_toughness_delta": "own_tough",
        "opp_unit_power_delta": "opp_power",
        "opp_unit_toughness_delta": "opp_tough",
    }
    delta_parts = []
    for key, label in key_map.items():
        val = int(deltas.get(key, 0))
        if val != 0:
            delta_parts.append(f"{label}{val:+d}")
    if delta_parts:
        parts.append("deltas " + " ".join(delta_parts))
    return "; ".join(parts) if parts else "no measurable signal"


def _format_sections(report: dict) -> dict[str, dict]:
    raw_formats = report.get("formats") if isinstance(report, dict) else None
    if isinstance(raw_formats, dict) and raw_formats:
        return {
            str(fmt): section
            for fmt, section in raw_formats.items()
            if isinstance(section, dict)
        }
    return {
        "1v1": {
            "format": "1v1",
            "faction_matrix": report.get("faction_matrix", {}) if isinstance(report, dict) else {},
            "leader_matrix": report.get("leader_matrix", {}) if isinstance(report, dict) else {},
            "doctrine_matrix": report.get("doctrine_matrix", {}) if isinstance(report, dict) else {},
        }
    }


def _section_games(section: dict) -> int:
    total = 0
    for key in ("faction_matrix", "leader_matrix", "doctrine_matrix"):
        matrix = section.get(key)
        if isinstance(matrix, dict):
            total += int(matrix.get("games_completed", 0) or 0)
    return total


def _roster_entries(section: dict, kind: str) -> dict:
    matrix = section.get(f"{kind}_matrix")
    if isinstance(matrix, dict) and isinstance(matrix.get("entries"), dict) and matrix["entries"]:
        return matrix["entries"]
    fm = section.get("faction_matrix", {})
    key = "leaders" if kind == "leader" else "doctrines"
    entries = fm.get(key, {}) if isinstance(fm, dict) else {}
    return entries if isinstance(entries, dict) else {}


def _format_flags(format_id: str, section: dict) -> list[str]:
    flags: list[str] = []
    fm = section.get("faction_matrix", {})
    if not isinstance(fm, dict):
        return flags
    is_ffa = format_id.startswith("ffa")
    is_team = format_id in ("2v2", "3v3")
    players = max(1, int(fm.get("player_count", 2) or 2))
    fair_share = 1.0 / players
    factions = fm.get("factions", {})
    if isinstance(factions, dict):
        for fid, entry in sorted(factions.items()):
            if not isinstance(entry, dict):
                continue
            decided = int(entry.get("wins", 0) or 0) + int(entry.get("losses", 0) or 0)
            if decided >= 8:
                wr = frac(int(entry.get("wins", 0) or 0), decided)
                if is_ffa:
                    if abs(wr - fair_share) > 0.10:
                        flags.append(
                            f"Faction **{fid}** seat win rate {100 * wr:.1f}% outside provisional fair-share "
                            f"band ({100 * fair_share:.1f}% +/- 10%) ({entry.get('wins', 0)}/{decided})."
                        )
                elif wr < 0.45 or wr > 0.55:
                    flags.append(
                        f"Faction **{fid}** win rate {100 * wr:.1f}% outside provisional 45-55% band "
                        f"({entry.get('wins', 0)}/{decided})."
                    )
    if format_id == "1v1":
        matchups = fm.get("matchups", {})
        names = sorted(factions.keys()) if isinstance(factions, dict) else []
        if isinstance(matchups, dict):
            for i, a in enumerate(names):
                for b in names[i + 1 :]:
                    m1 = matchups.get(f"{a}_vs_{b}", {})
                    m2 = matchups.get(f"{b}_vs_{a}", {})
                    if not isinstance(m1, dict) or not isinstance(m2, dict):
                        continue
                    a_wins = int(m1.get("seat0_wins", 0) or 0) + int(m2.get("seat1_wins", 0) or 0)
                    b_wins = int(m1.get("seat1_wins", 0) or 0) + int(m2.get("seat0_wins", 0) or 0)
                    # Win-rate denominator is decided games, not games including draws.
                    decided = a_wins + b_wins
                    if decided >= 8:
                        wr = frac(a_wins, decided)
                        if wr < 0.35 or wr > 0.65:
                            flags.append(
                                f"Matchup **{a} vs {b}** looks skewed: {a} {100 * wr:.1f}% "
                                f"({a_wins}/{decided})."
                            )
    elif is_team:
        teams = fm.get("teams", {})
        if isinstance(teams, dict):
            for team_id, entry in sorted(teams.items()):
                if not isinstance(entry, dict):
                    continue
                decided = int(entry.get("wins", 0) or 0) + int(entry.get("losses", 0) or 0)
                if decided >= 8:
                    wr = frac(int(entry.get("wins", 0) or 0), decided)
                    if wr < 0.35 or wr > 0.65:
                        flags.append(
                            f"Team **{team_id}** win rate {100 * wr:.1f}% outside provisional 35-65% band "
                            f"({entry.get('wins', 0)}/{decided})."
                        )
    fp = fm.get("first_player", {})
    if isinstance(fp, dict):
        decided = int(fp.get("first_player_wins", 0) or 0) + int(fp.get("second_player_wins", 0) or 0)
        if decided >= 8:
            wr = frac(int(fp.get("first_player_wins", 0) or 0), decided)
            if is_ffa:
                if abs(wr - fair_share) > 0.08:
                    flags.append(
                        f"First-seat win rate {100 * wr:.1f}% outside provisional fair-share band "
                        f"({100 * fair_share:.1f}% +/- 8%) ({fp.get('first_player_wins', 0)}/{decided})."
                    )
            elif wr < 0.48 or wr > 0.55:
                flags.append(
                    f"First-player win rate {100 * wr:.1f}% outside provisional 48-55% band "
                    f"({fp.get('first_player_wins', 0)}/{decided})."
                )
    mfp = fm.get("mirror_first_player", {})
    if isinstance(mfp, dict):
        mdec = int(mfp.get("first_player_wins", 0) or 0) + int(mfp.get("second_player_wins", 0) or 0)
        if mdec >= 8:
            wr = frac(int(mfp.get("first_player_wins", 0) or 0), mdec)
            if wr < 0.45 or wr > 0.55:
                flags.append(
                    f"Mirror first-player win rate {100 * wr:.1f}% "
                    f"({mfp.get('first_player_wins', 0)}/{mdec}) suggests first-player/seating effects."
                )
    completed = int(fm.get("games_completed", 0) or 0)
    turns = avg(fm.get("total_turns", 0), completed)
    if completed >= 8:
        if format_id == "1v1":
            if turns < 8 or turns > 20:
                flags.append(
                    f"Average game length {turns:.1f} turns outside rough target range "
                    "(8-14 target, flagging outside 8-20)."
                )
        else:
            rounds = turns / players
            if rounds < 4 or rounds > 12:
                flags.append(
                    f"Average game length {turns:.1f} turns ({rounds:.1f} rounds) outside rough target range "
                    "(4-10 rounds target, flagging outside 4-12)."
                )
    for lid, entry in sorted(_roster_entries(section, "leader").items()):
        if not isinstance(entry, dict):
            continue
        decided = int(entry.get("wins", 0) or 0) + int(entry.get("losses", 0) or 0)
        if decided >= 8:
            wr = frac(int(entry.get("wins", 0) or 0), decided)
            if is_ffa:
                if abs(wr - fair_share) > 0.22:
                    flags.append(
                        f"Leader **{lid}** ({entry.get('name', '')}) win rate {100 * wr:.1f}% outside provisional "
                        f"fair-share band ({100 * fair_share:.1f}% +/- 22%) ({entry.get('wins', 0)}/{decided})."
                    )
            elif wr < 0.35 or wr > 0.65:
                flags.append(
                    f"Leader **{lid}** ({entry.get('name', '')}) win rate {100 * wr:.1f}% "
                    f"({entry.get('wins', 0)}/{decided})."
                )
    for did, entry in sorted(_roster_entries(section, "doctrine").items()):
        if not isinstance(entry, dict):
            continue
        decided = int(entry.get("wins", 0) or 0) + int(entry.get("losses", 0) or 0)
        if decided >= 8:
            wr = frac(int(entry.get("wins", 0) or 0), decided)
            if is_ffa:
                if abs(wr - fair_share) > 0.22:
                    flags.append(
                        f"Doctrine **{did}** ({entry.get('name', '')}) win rate {100 * wr:.1f}% outside provisional "
                        f"fair-share band ({100 * fair_share:.1f}% +/- 22%) ({entry.get('wins', 0)}/{decided})."
                    )
            elif wr < 0.35 or wr > 0.65:
                flags.append(
                    f"Doctrine **{did}** ({entry.get('name', '')}) win rate {100 * wr:.1f}% "
                    f"({entry.get('wins', 0)}/{decided})."
                )
    cards = fm.get("cards", {})
    if isinstance(cards, dict):
        for cid, c in sorted(cards.items()):
            if not isinstance(c, dict):
                continue
            decided = int(c.get("wins_when_played", 0) or 0) + int(c.get("losses_when_played", 0) or 0)
            if decided >= 8:
                wr = frac(int(c.get("wins_when_played", 0) or 0), decided)
                if is_ffa:
                    if abs(wr - fair_share) > 0.18:
                        flags.append(
                            f"Card **{cid}** win% when played {100 * wr:.1f}% outside provisional fair-share "
                            f"band ({100 * fair_share:.1f}% +/- 18%) ({c.get('wins_when_played', 0)}/{decided})."
                        )
                elif wr < 0.35 or wr > 0.65:
                    flags.append(
                        f"Card **{cid}** win% when played {100 * wr:.1f}% "
                        f"({c.get('wins_when_played', 0)}/{decided}) - investigate context/sample size."
                    )
    return flags


def compute_flags(report: dict) -> list[str]:
    formats = _format_sections(report)
    flags: list[str] = []
    for format_id, section in formats.items():
        fmt_flags = _format_flags(format_id, section)
        if len(formats) > 1:
            flags.extend(f"[{format_id}] {flag}" for flag in fmt_flags)
        else:
            flags.extend(fmt_flags)
    return flags


def _append_scenario_probe(lines: list[str], scenario: dict) -> None:
    add = lines.append
    add("## Scenario-driven coverage and impact (every card, Leader, Doctrine, ability, op, keyword/mechanic)")
    add("")
    sm = scenario.get("mechanics", {})
    add(
        "Each content item is exercised in an isolated deterministic scenario using legal play/activate actions "
        "and isolated engine trigger events for triggered abilities. Deltas are relative to the scenario state "
        "before the item's play/ability; they are **single-scenario impact probes**, not match win rates."
    )
    add("")
    add(
        f"- Abilities measured: **{sm.get('abilities_measured', 0)}/{sm.get('abilities_total', 0)}**; "
        f"effect ops exercised: **{len(sm.get('ops_exercised', []))}/{len(sm.get('ops_defined', []))}**; "
        f"target scopes: **{len(sm.get('scopes_exercised', []))}/{len(sm.get('scopes_defined', []))}**; "
        f"triggers: **{len(sm.get('triggers_exercised', []))}/{len(sm.get('triggers_defined', []))}**; "
        f"durations: **{len(sm.get('durations_exercised', []))}/{len(sm.get('durations_defined', []))}**"
    )
    add(
        f"- Defined ops: {', '.join(sm.get('ops_defined', []))}  "
        f"| Triggers: {', '.join(sm.get('triggers_defined', []))}  "
        f"| Scopes: {', '.join(sm.get('scopes_defined', []))}  "
        f"| Durations: {', '.join(sm.get('durations_defined', []))}"
    )
    add(
        f"- Scenario event totals: {_nonzero_counters(sm.get('event_totals', {}), 20) or '(none)'}"
    )
    add("")
    add(f"### Card impact probes ({len(scenario.get('cards', {}))} cards)")
    add("")
    rows = []
    for cid, probe in sorted(
        scenario.get("cards", {}).items(), key=lambda kv: (kv[1].get("faction", ""), kv[1].get("type", ""), kv[0])
    ):
        rows.append(
            [
                probe.get("faction", ""),
                probe.get("type", ""),
                cid,
                probe.get("name", ""),
                "ok" if probe.get("ok") else f"FAIL: {probe.get('error', '')}",
                _scenario_signal(probe),
            ]
        )
    lines.extend(table(["Faction", "Type", "Card", "Name", "Probe", "Measured signal"], rows))
    add("")
    add(f"### Leader impact probes ({len(scenario.get('leaders', {}))} Leaders)")
    add("")
    rows = []
    for lid, probe in sorted(
        scenario.get("leaders", {}).items(), key=lambda kv: (kv[1].get("faction", ""), kv[0])
    ):
        rows.append(
            [
                probe.get("faction", ""),
                lid,
                probe.get("name", ""),
                "ok" if probe.get("ok") else f"FAIL: {probe.get('error', '')}",
                _scenario_signal(probe),
            ]
        )
    lines.extend(table(["Faction", "Leader", "Name", "Probe", "Measured signal"], rows))
    add("")
    add(f"### Doctrine impact probes ({len(scenario.get('doctrines', {}))} Doctrines)")
    add("")
    rows = []
    for did, probe in sorted(
        scenario.get("doctrines", {}).items(), key=lambda kv: (kv[1].get("faction", ""), kv[0])
    ):
        bonus = probe.get("start_bonus", {})
        bonus_text = f"start life {int(bonus.get('life', 0)):+d}, start cap {int(bonus.get('capacity', 0)):+d}"
        rows.append(
            [
                probe.get("faction", ""),
                did,
                probe.get("name", ""),
                "ok" if probe.get("ok") else f"FAIL: {probe.get('error', '')}",
                bonus_text,
                _scenario_signal(probe),
            ]
        )
    lines.extend(
        table(["Faction", "Doctrine", "Name", "Probe", "Persistent start bonus", "Activated effect signal"], rows)
    )
    add("")
    add("### Ability probe results")
    add("")
    rows = []
    for aid, ability in sorted(
        scenario.get("abilities", {}).items(),
        key=lambda kv: (kv[1].get("source_kind", ""), kv[1].get("source_id", ""), kv[1].get("ability_index", 0)),
    ):
        rows.append(
            [
                ability.get("source_kind", ""),
                ability.get("source_id", ""),
                str(ability.get("ability_index", "")),
                ability.get("kind", ""),
                ability.get("trigger", "") or ability.get("timing", ""),
                ", ".join(str(op) for op in ability.get("effects", [])),
                "measured" if ability.get("measured") else f"ERROR: {ability.get('error', '')}",
            ]
        )
    lines.extend(table(["Source kind", "Source", "Index", "Kind", "Trigger/Timing", "Ops", "Status"], rows))
    add("")


def _metadata_lines(report: dict) -> list[str]:
    lines: list[str] = []
    if report.get("schema_version") is not None or report.get("content_hash"):
        lines.append("## Provenance and report schema")
        lines.append("")
        if report.get("schema_version") is not None:
            lines.append(f"- Report schema version: **{report.get('schema_version')}** (`{report.get('tool_version', '')}`)")
        if report.get("profile"):
            lines.append(f"- Profile: `{report.get('profile')}`")
        if isinstance(report.get("seed_bank"), dict):
            bank = report["seed_bank"]
            lines.append(
                f"- Seed bank: `{bank.get('id', 'default')}` master seed `{bank.get('master_seed', '')}` "
                f"(derivation `{bank.get('derivation', '')}`)"
            )
        if isinstance(report.get("bot_policy"), dict):
            policy = report["bot_policy"]
            lines.append(
                f"- Bot policy: `{policy.get('id', '')}` / `{policy.get('version', '')}` "
                f"(hash `{str(policy.get('hash', ''))[:23]}`)"
            )
        if report.get("content_hash"):
            lines.append(f"- Content hash: `{report.get('content_hash')}`")
        if report.get("engine_hash"):
            lines.append(f"- Engine hash: `{report.get('engine_hash')}`")
        if report.get("telemetry_schema"):
            lines.append(f"- Telemetry schema: `{report.get('telemetry_schema')}`")
        if report.get("games_file"):
            lines.append(f"- Per-game records: `{report.get('games_file')}` ({report.get('games_count', '?')} games)")
        lines.append("")
    return lines


def _end_reason_line(fm: dict) -> str:
    end_reasons = fm.get("end_reasons")
    if not isinstance(end_reasons, dict) or not end_reasons:
        return ""
    parts = ", ".join(f"{k}={int(v)}" for k, v in sorted(end_reasons.items()))
    completed = int(fm.get("games_completed", 0) or 0)
    deck_out = int(fm.get("deck_out_games", 0) or 0)
    rate = (100.0 * deck_out / completed) if completed else 0.0
    return f"- End reasons ({completed} games): {parts}; deck-out games: {deck_out} ({rate:.1f}%)"


def _format_count_map(counts: dict, empty: str = "none") -> str:
    if not isinstance(counts, dict) or not counts:
        return empty
    items = [(str(k), int(v or 0)) for k, v in counts.items() if int(v or 0) != 0]
    if not items:
        return empty
    return ", ".join(f"{k}={v}" for k, v in items)


def _telemetry_lines(fm: dict, format_id: str) -> list[str]:
    summary = balance_stats.telemetry_summary(fm)
    if not summary.get("available"):
        return []
    lines: list[str] = []
    add = lines.append
    add(f"### Reset pacing & interaction telemetry ({format_id})")
    add("")
    apt = summary["actions_per_player_turn_stats"]
    add(
        f"- Actions: {summary['actions_taken']} total, mean {summary['actions_per_player_turn']:.2f} "
        f"per player-turn; per-game mean {apt['mean']:.2f}, median {apt['median']:.2f}, "
        f"p90 {apt['p90']:.2f}, max {apt['max']:.0f}"
    )
    add(
        f"- Prompts/decisions: prompts {summary['prompts']} "
        f"({summary['prompt_rate_per_player_turn']:.2f}/player-turn; "
        f"{_format_count_map(summary['prompts_by_kind'])}); decisions {summary['decisions']} "
        f"({summary['decision_rate_per_player_turn']:.2f}/player-turn; "
        f"{_format_count_map(summary['decisions_by_kind'])}); hidden-info decisions "
        f"{summary['hidden_info_decisions']}"
    )
    add(
        f"- Triggers fired: {summary['triggers_fired']}; tokens created: {summary['tokens_created']}; "
        f"second-player bonus spent: {summary['second_player_bonus_spent']} (placeholder until mechanic exists)"
    )
    add(
        f"- Deployment/processing: units deployed {summary['units_deployed']} "
        f"({summary['units_deployed_per_player_game']:.2f}/player-game); processed "
        f"{summary['processed_count']} ({summary['processing_rate_per_own_turn']:.2f}/own turn); "
        f"cards played by type: {_format_count_map(summary['cards_played_by_type'])}"
    )
    add(
        f"- Board/pacing: own-turn-5 board mean {summary['units_on_battlefield_at_turn5_mean']:.2f} "
        f"(observed {summary['units_on_battlefield_at_turn5_observed']}); peak board mean "
        f"{summary['peak_board_units_mean']:.2f}; stalled turns after turn 4 "
        f"{summary['stalled_turns']}/{summary['turns_after_turn4']} "
        f"({100.0 * summary['stalled_turn_share']:.1f}%); turns without attack "
        f"{summary['turns_without_attack']}/{summary['player_turns']} "
        f"({100.0 * summary['turns_without_attack_share']:.1f}%)"
    )
    first_stats = summary["first_elimination_round_stats"]
    add(
        f"- First elimination round: mean {summary['first_elimination_round_mean']:.2f}, "
        f"median {first_stats['median']:.2f}, p90 {first_stats['p90']:.2f} "
        f"(observed {summary['first_elimination_round_games']} games)"
    )
    add(
        f"- Player damage split: combat {summary['combat_damage_to_player']} "
        f"({100.0 * summary['combat_damage_share']:.1f}%), effect {summary['effect_damage_to_player']} "
        f"({100.0 * summary['effect_damage_share']:.1f}%), life loss {summary['life_lost']} "
        f"({100.0 * summary['life_loss_share']:.1f}%); life_lost by cause: "
        f"{_format_count_map(summary['life_lost_by_cause'])}"
    )
    board_turns = summary.get("board_units_by_turn_start", {})
    if isinstance(board_turns, dict) and board_turns:
        turn_parts = [
            f"t{k}={board_turns[k]['mean']:.2f}" for k in sorted(board_turns.keys(), key=lambda v: float(v))
        ]
        add(f"- Board units by turn start (mean): {', '.join(turn_parts)}")
    add(
        f"- Board-unit histogram by turn start: {_format_count_map(summary['board_unit_histogram'])}"
    )
    add("")
    by_seat = summary.get("by_seat", {})
    if isinstance(by_seat, dict) and by_seat:
        add(f"Per-seat telemetry ({format_id}):")
        add("")
        rows = []
        for seat_key in sorted(by_seat.keys(), key=lambda v: int(v) if str(v).lstrip("-").isdigit() else 999):
            bucket = by_seat[seat_key]
            rows.append(
                [
                    str(seat_key),
                    str(bucket["games"]),
                    f"{bucket['actions_per_player_turn']:.2f}",
                    f"{bucket['prompts_per_player_turn']:.2f}",
                    f"{bucket['decisions_per_player_turn']:.2f}",
                    f"{bucket['units_deployed_per_player_game']:.2f}",
                    f"{bucket['processed_per_own_turn']:.2f}",
                    f"{bucket['combat_damage_to_player']}/{bucket['effect_damage_to_player']}/"
                    f"{bucket['life_lost']}",
                    f"{100.0 * bucket['stalled_turn_share']:.1f}%",
                    f"{bucket['units_on_battlefield_at_turn5_mean']:.2f}",
                    f"{bucket['peak_board_units_mean']:.2f}",
                ]
            )
        lines.extend(
            table(
                [
                    "Seat",
                    "Seat-games",
                    "Actions/turn",
                    "Prompts/turn",
                    "Decisions/turn",
                    "Units deployed/game",
                    "Processed/own turn",
                    "Combat/effect/life-loss",
                    "Stalled turns",
                    "Board@own turn5",
                    "Peak board",
                ],
                rows,
            )
        )
        add("")
    by_faction = summary.get("by_faction", {})
    if isinstance(by_faction, dict) and by_faction:
        add(f"Per-faction telemetry ({format_id}):")
        add("")
        rows = []
        for faction in sorted(by_faction.keys()):
            bucket = by_faction[faction]
            rows.append(
                [
                    faction,
                    str(bucket["games"]),
                    f"{bucket['actions_per_player_turn']:.2f}",
                    f"{bucket['prompts_per_player_turn']:.2f}",
                    f"{bucket['units_deployed_per_player_game']:.2f}",
                    f"{bucket['processed_per_own_turn']:.2f}",
                    f"{bucket['combat_damage_to_player']}/{bucket['effect_damage_to_player']}/"
                    f"{bucket['life_lost']}",
                    f"{100.0 * bucket['stalled_turn_share']:.1f}%",
                    f"{bucket['units_on_battlefield_at_turn5_mean']:.2f}",
                ]
            )
        lines.extend(
            table(
                [
                    "Faction",
                    "Seat-games",
                    "Actions/turn",
                    "Prompts/turn",
                    "Units deployed/game",
                    "Processed/own turn",
                    "Combat/effect/life-loss",
                    "Stalled turns",
                    "Board@own turn5",
                ],
                rows,
            )
        )
        add("")
    return lines


def _turn_stats_line(fm: dict) -> str:
    stats = fm.get("turn_stats")
    if not isinstance(stats, dict) or not stats or int(stats.get("count", 0) or 0) == 0:
        return ""
    return (
        f"- Game length distribution: mean {float(stats.get('mean', 0)):.1f}, "
        f"median {float(stats.get('median', 0)):.1f}, p90 {float(stats.get('p90', 0)):.1f}, "
        f"max {float(stats.get('max', 0)):.0f}, stdev {float(stats.get('stdev', 0)):.1f}"
    )


def build_markdown(report: dict, meta: dict) -> str:
    formats = _format_sections(report)
    scenario = report.get("scenario_probe", {})
    errors = report.get("errors", [])
    lines: list[str] = []
    add = lines.append
    add("# Iron Charter — Balance Simulation Report")
    add("")
    add(
        f"Generated by `tools/balance_report.py` (profile `{meta['profile']}`, seed `{meta['seed']}`, "
        f"bot `{report.get('bot', 'heuristic')}`, formats `{', '.join(formats.keys())}`)."
    )
    add("")
    add(
        "> **Provisional analysis.** Small samples and a single heuristic bot are noisy. Treat guardrail "
        "flags as investigation prompts, not automatic balance verdicts (see `DECISIONS.md` P-12, "
        "`TESTING.md` §7)."
    )
    add("")
    lines.extend(_metadata_lines(report))
    add("## Run summary")
    add("")
    total_games = sum(_section_games(section) for section in formats.values())
    add(f"- Total simulated matches across formats: **{total_games}**")
    for format_id, section in formats.items():
        fm = section.get("faction_matrix", {})
        if not isinstance(fm, dict):
            fm = {}
        completed = int(fm.get("games_completed", 0) or 0)
        players = int(fm.get("player_count", 2) or 2)
        turns = avg(fm.get("total_turns", 0), completed)
        rounds = turns / max(1, players)
        add(
            f"- **{format_id}** ({players} players): {_section_games(section)} matches "
            f"(faction/team matrix {completed}, {fm.get('games_finished', 0)} finished, "
            f"{fm.get('draws', 0)} draws, {fm.get('unfinished', 0)} unfinished), "
            f"average {turns:.1f} turns / {rounds:.1f} rounds"
        )
        end_line = _end_reason_line(fm)
        if end_line:
            add("  " + end_line)
        stats_line = _turn_stats_line(fm)
        if stats_line:
            add("  " + stats_line)
    if scenario:
        sm = scenario.get("mechanics", {})
        add(
            f"- Scenario probe: ok={scenario.get('ok')} — {len(scenario.get('cards', {}))} cards, "
            f"{len(scenario.get('leaders', {}))} Leaders, {len(scenario.get('doctrines', {}))} Doctrines, "
            f"{sm.get('abilities_measured', 0)}/{sm.get('abilities_total', 0)} abilities measured, "
            f"{len(sm.get('ops_exercised', []))}/{len(sm.get('ops_defined', []))} effect ops exercised"
        )
    else:
        add("- Scenario probe: skipped")
    if errors:
        add(f"- **Errors:** {len(errors)} (see JSON details)")
    else:
        add("- Errors: 0")
    add("")

    for format_id, section in formats.items():
        fm = section.get("faction_matrix", {})
        if not isinstance(fm, dict):
            fm = {}
        players = int(fm.get("player_count", 2) or 2)
        is_ffa = format_id.startswith("ffa")
        is_team = format_id in ("2v2", "3v3")
        add(f"## Format: {format_id} ({players} players)")
        add("")
        add(
            f"- Format faction/team matrix: {fm.get('games_finished', 0)}/{fm.get('games_completed', 0)} finished, "
            f"{fm.get('draws', 0)} draws, {fm.get('unfinished', 0)} unfinished, "
            f"{len(fm.get('errors', []))} errors"
        )
        add(
            f"- Average game length: {avg(fm.get('total_turns', 0), fm.get('games_completed', 0)):.1f} turns / "
            f"{avg(fm.get('total_turns', 0), fm.get('games_completed', 0)) / max(1, players):.1f} rounds "
            f"({avg(fm.get('total_actions', 0), fm.get('games_completed', 0)):.1f} actions)"
        )
        for extra_line in (_turn_stats_line(fm), _end_reason_line(fm)):
            if extra_line:
                add(extra_line)
        add("")

        add(f"### First-player effect ({format_id})")
        add("")
        fp = fm.get("first_player", {})
        mfp = fm.get("mirror_first_player", {})
        other_label = "Other seats win" if is_ffa else "Second wins"
        rows = [
            [
                "All format games",
                str(fp.get("games", 0)),
                str(fp.get("first_player_wins", 0)),
                str(fp.get("second_player_wins", 0)),
                str(fp.get("draws", 0)),
                rate_ci(
                    int(fp.get("first_player_wins", 0)),
                    int(fp.get("first_player_wins", 0)) + int(fp.get("second_player_wins", 0)),
                ),
            ],
        ]
        if not is_ffa:
            rows.append(
                [
                    "Mirror teams" if is_team else "Mirror factions",
                    str(mfp.get("games", 0)),
                    str(mfp.get("first_player_wins", 0)),
                    str(mfp.get("second_player_wins", 0)),
                    str(mfp.get("draws", 0)),
                    rate_ci(
                        int(mfp.get("first_player_wins", 0)),
                        int(mfp.get("first_player_wins", 0)) + int(mfp.get("second_player_wins", 0)),
                    ),
                ]
            )
        lines.extend(
            table(
                [
                    "Scope",
                    "Games",
                    "First seat wins" if is_ffa else "First wins",
                    other_label,
                    "Draws",
                    "First win% [95% CI]",
                ],
                rows,
            )
        )
        if is_ffa:
            add("")
            add(f"FFA fair share for the first seat is 1/{players} ({100.0 / players:.1f}%).")
        add("")

        add(f"### Faction performance ({format_id})")
        add("")
        by_faction = fm.get("mechanics", {}).get("by_faction", {})
        rows = []
        for fid, entry in sorted(
            fm.get("factions", {}).items(),
            key=lambda kv: -(kv[1].get("wins", 0) + kv[1].get("losses", 0) + kv[1].get("draws", 0)),
        ):
            decided = int(entry.get("wins", 0)) + int(entry.get("losses", 0))
            mech = by_faction.get(fid, {}) if isinstance(by_faction, dict) else {}
            counters = mech.get("counters", {})
            games = int(mech.get("games", 0))
            rows.append(
                [
                    fid,
                    str(entry.get("games", 0)),
                    str(entry.get("wins", 0)),
                    str(entry.get("losses", 0)),
                    str(entry.get("draws", 0)),
                    rate_ci(int(entry.get("wins", 0)), decided),
                    f"{avg(counters.get('draws', 0), games):.1f}",
                    f"{avg(counters.get('damage_to_players', 0) + counters.get('damage_to_units', 0), games):.1f}",
                    f"{avg(counters.get('units_destroyed', 0), games):.1f}",
                    f"{avg(counters.get('abilities_activated', 0) + counters.get('triggers_resolved', 0), games):.1f}",
                    f"{avg(counters.get('capacity_gained', 0), games):.1f}",
                    f"{avg(counters.get('life_gained', 0), games):.1f}",
                ]
            )
        lines.extend(
            table(
                [
                    "Faction",
                    "Games",
                    "Wins",
                    "Losses",
                    "Draws",
                    "Win% [95% CI]",
                    "Draws/g",
                    "Dmg/g",
                    "Units destroyed/g",
                    "Ability+trigger/g",
                    "Cap gained/g",
                    "Life gained/g",
                ],
                rows,
            )
        )
        if is_ffa:
            add("")
            add(
                f"FFA faction win% is a seat win rate; fair share is 1/{players} "
                f"({100.0 / players:.1f}%) per seat, not 50%."
            )
        add("")

        teams = fm.get("teams", {})
        if is_team and isinstance(teams, dict) and teams:
            add(f"### Team composition performance ({format_id})")
            add("")
            rows = []
            for team_id, entry in sorted(
                teams.items(),
                key=lambda kv: -(kv[1].get("wins", 0) + kv[1].get("losses", 0) + kv[1].get("draws", 0)),
            ):
                decided = int(entry.get("wins", 0)) + int(entry.get("losses", 0))
                rows.append(
                    [
                        team_id,
                        "+".join(str(f) for f in entry.get("factions", [])),
                        str(entry.get("games", 0)),
                        str(entry.get("wins", 0)),
                        str(entry.get("losses", 0)),
                        str(entry.get("draws", 0)),
                        rate_ci(int(entry.get("wins", 0)), decided),
                    ]
                )
            lines.extend(
                table(
                    ["Team", "Factions", "Games", "Wins", "Losses", "Draws", "Win% [95% CI]"],
                    rows,
                )
            )
            add("")

        if format_id == "1v1":
            add("### Faction matchup matrix (1v1)")
            add("")
            matchups = fm.get("matchups", {})
            factions = sorted(fm.get("factions", {}).keys())
            matrix_rows = []
            for a in factions:
                row = [a]
                for b in factions:
                    if a == b:
                        m = matchups.get(f"{a}_vs_{a}", {})
                        row.append(f"mirror: {m.get('seat0_wins', 0)}/{m.get('seat1_wins', 0)}")
                    else:
                        w = int(matchups.get(f"{a}_vs_{b}", {}).get("seat0_wins", 0)) + int(
                            matchups.get(f"{b}_vs_{a}", {}).get("seat1_wins", 0)
                        )
                        n1 = int(matchups.get(f"{a}_vs_{b}", {}).get("games", 0))
                        n2 = int(matchups.get(f"{b}_vs_{a}", {}).get("games", 0))
                        row.append(f"{pct(w, n1 + n2)} ({w}/{n1 + n2})")
                matrix_rows.append(row)
            lines.extend(table(["Row faction \\ Col faction"] + factions, matrix_rows))
            add("")
            add("Ordered matchup details (seat 0 vs seat 1):")
            add("")
            rows = []
            for key, m in sorted(matchups.items()):
                n = int(m.get("games", 0))
                rows.append(
                    [
                        key,
                        str(n),
                        rate_ci(int(m.get("seat0_wins", 0)), n),
                        rate_ci(int(m.get("seat1_wins", 0)), n),
                        str(m.get("draws", 0)),
                        f"{avg(m.get('total_turns', 0), n):.1f}" if n else "n/a",
                    ]
                )
            lines.extend(table(["Matchup", "Games", "Seat0 win% [CI]", "Seat1 win% [CI]", "Draws", "Avg turns"], rows))
            add("")
        elif is_ffa:
            add(f"### FFA pod schedule details ({format_id})")
            add("")
            rows = []
            for _key, m in sorted(fm.get("matchups", {}).items()):
                n = int(m.get("games", 0))
                rows.append(
                    [
                        " / ".join(str(f) for f in m.get("factions", [])),
                        str(n),
                        str(m.get("draws", 0)),
                        f"{avg(m.get('total_turns', 0), n):.1f}" if n else "n/a",
                        f"{avg(m.get('total_actions', 0), n):.1f}" if n else "n/a",
                    ]
                )
            lines.extend(table(["Pod seating", "Games", "Draws", "Avg turns", "Avg actions"], rows))
            add("")
        else:
            add(f"### Ordered team matchup details ({format_id})")
            add("")
            rows = []
            for key, m in sorted(fm.get("matchups", {}).items()):
                n = int(m.get("games", 0))
                rows.append(
                    [
                        m.get("team_0", key),
                        m.get("team_1", ""),
                        str(n),
                        rate_ci(int(m.get("team0_wins", 0)), n),
                        rate_ci(int(m.get("team1_wins", 0)), n),
                        str(m.get("draws", 0)),
                        f"{avg(m.get('total_turns', 0), n):.1f}" if n else "n/a",
                    ]
                )
            lines.extend(
                table(
                    ["Team 0", "Team 1", "Games", "Team0 win% [CI]", "Team1 win% [CI]", "Draws", "Avg turns"],
                    rows,
                )
            )
            add("")

        add(f"### Leaders ({format_id})")
        add("")
        leader_entries = _roster_entries(section, "leader")
        rows = []
        for lid, entry in sorted(leader_entries.items(), key=lambda kv: (kv[1].get("faction", ""), kv[0])):
            decided = int(entry.get("wins", 0)) + int(entry.get("losses", 0))
            rows.append(
                [
                    entry.get("faction", ""),
                    entry.get("name", lid),
                    lid,
                    str(entry.get("games", 0)),
                    str(entry.get("wins", 0)),
                    str(entry.get("losses", 0)),
                    str(entry.get("draws", 0)),
                    rate_ci(int(entry.get("wins", 0)), decided),
                ]
            )
        lines.extend(
            table(["Faction", "Leader", "ID", "Games", "Wins", "Losses", "Draws", "Win% [95% CI]"], rows)
        )
        add("")
        if is_team:
            add(
                "Team-format Leaders are rotated across seats of their faction within the format matrix "
                "(same balanced pod schedule as factions)."
            )
        elif is_ffa:
            add(
                "FFA Leaders are rotated across seats of their faction within the format matrix "
                "(fair-share win rate is 1/player count)."
            )
        else:
            add(
                "Each Leader was paired against every other faction, alternating seats and first-player assignment; "
                "compare primarily within a faction."
            )
        add("")

        add(f"### Doctrines ({format_id})")
        add("")
        doctrine_entries = _roster_entries(section, "doctrine")
        rows = []
        for did, entry in sorted(doctrine_entries.items(), key=lambda kv: (kv[1].get("faction", ""), kv[0])):
            decided = int(entry.get("wins", 0)) + int(entry.get("losses", 0))
            rows.append(
                [
                    entry.get("faction", ""),
                    entry.get("name", did),
                    did,
                    str(entry.get("games", 0)),
                    str(entry.get("wins", 0)),
                    str(entry.get("losses", 0)),
                    str(entry.get("draws", 0)),
                    rate_ci(int(entry.get("wins", 0)), decided),
                ]
            )
        lines.extend(
            table(["Faction", "Doctrine", "ID", "Games", "Wins", "Losses", "Draws", "Win% [95% CI]"], rows)
        )
        if is_team:
            add("")
            add(
                "Team-format Doctrines are rotated across seats of their faction within the format matrix "
                "(same balanced pod schedule as factions)."
            )
        elif is_ffa:
            add("")
            add(
                "FFA Doctrines are rotated across seats of their faction within the format matrix "
                "(fair-share win rate is 1/player count)."
            )
        add("")

        add(f"### Mechanic telemetry ({format_id})")
        add("")
        mechanics = fm.get("mechanics", {})
        coverage = fm.get("coverage", {})
        mcounters = mechanics.get("counters", {})
        add(
            "Aggregated from public match events across the format matrix. Counts are raw totals; divide by "
            "format-matrix games for per-game rates."
        )
        add("")
        if mcounters:
            rows = [
                [k, str(v), f"{avg(v, int(fm.get('games_completed', 0))):.2f}"]
                for k, v in sorted(mcounters.items())
            ]
            lines.extend(table(["Counter", "Total", "Per game"], rows))
            add("")
        trigger_counts = mechanics.get("triggers", {})
        if trigger_counts:
            add(f"Trigger resolutions by trigger type ({format_id}):")
            add("")
            rows = [[str(k), str(v)] for k, v in sorted(trigger_counts.items(), key=lambda kv: (-int(kv[1]), kv[0]))]
            lines.extend(table(["Trigger", "Resolved"], rows))
            add("")
        abilities = mechanics.get("abilities", {})
        if abilities:
            add("Observed ability uses (top 25 by activations + trigger resolutions):")
            add("")
            rows = []
            for key, ab in sorted(
                abilities.items(),
                key=lambda kv: -(int(kv[1].get("activations", 0)) + int(kv[1].get("triggers_resolved", 0))),
            )[:25]:
                rows.append([key, str(ab.get("activations", 0)), str(ab.get("triggers_resolved", 0))])
            lines.extend(table(["Ability (card#index)", "Activations", "Trigger resolutions"], rows))
            add("")
        if coverage:
            add(f"Simulation content coverage ({format_id}):")
            add("")
            add(
                f"- Cards in content: {coverage.get('cards_total', 0)}; in starter decks: "
                f"{coverage.get('cards_in_starter_decks', 0)}; drawn: {coverage.get('cards_drawn', 0)}; "
                f"played: {coverage.get('cards_played', 0)}"
            )
            add(
                f"- Defined abilities: {coverage.get('defined_abilities', 0)}; observed abilities: "
                f"{coverage.get('abilities_observed', 0)}; defined trigger types: "
                f"{coverage.get('trigger_types_defined', 0)}; observed trigger types: "
                f"{coverage.get('trigger_types_observed', 0)}; doctrines activated: "
                f"{coverage.get('doctrines_activated', 0)}"
            )
            never = coverage.get("cards_never_played", [])
            if never:
                add(f"- Never played in this sample ({len(never)}): " + ", ".join(str(c) for c in never))
            add("")

        lines.extend(_telemetry_lines(fm, format_id))

        add(f"### Card signals ({format_id})")
        add("")
        add(
            "Simulation-only indicators from format matches. `Games played` counts games where at least "
            "one copy was played/set/deployed; win% is the controller's result in those games. `Games drawn`/"
            "`Play rate` are intent-to-treat diagnostics (selection-biased win% alone is not causal). Small "
            "per-card samples are noisy."
        )
        add("")
        rows = []
        for cid, c in sorted(
            fm.get("cards", {}).items(),
            key=lambda kv: -(int(kv[1].get("games_played", 0)) + int(kv[1].get("drawn", 0))),
        ):
            gp = int(c.get("games_played", 0))
            decided = int(c.get("wins_when_played", 0)) + int(c.get("losses_when_played", 0))
            games_drawn = int(c.get("games_drawn", 0) or 0)
            play_rate = f"{100.0 * gp / games_drawn:.0f}%" if games_drawn else "n/a"
            drawn_decided = int(c.get("wins_when_drawn", 0)) + int(c.get("losses_when_drawn", 0))
            rows.append(
                [
                    cid,
                    c.get("faction", ""),
                    c.get("type", ""),
                    str(c.get("drawn", 0)),
                    str(c.get("played", 0)),
                    str(c.get("processed", 0)),
                    str(c.get("destroyed", 0)),
                    str(c.get("abilities_activated", 0)),
                    str(c.get("triggers_resolved", 0)),
                    str(gp),
                    str(games_drawn),
                    play_rate,
                    rate_ci(int(c.get("wins_when_played", 0)), decided),
                    rate_ci(int(c.get("wins_when_drawn", 0)), drawn_decided) if drawn_decided else "n/a",
                ]
            )
        lines.extend(
            table(
                [
                    "Card",
                    "Faction",
                    "Type",
                    "Drawn",
                    "Played",
                    "Processed",
                    "Destroyed",
                    "Abilities",
                    "Triggers",
                    "Games played",
                    "Games drawn",
                    "Play rate",
                    "Win% when played [CI]",
                    "Win% when drawn [CI]",
                ],
                rows,
            )
        )
        add("")

        add(f"### Provisional investigation flags ({format_id})")
        add("")
        fmt_flags = _format_flags(format_id, section)
        if fmt_flags:
            for flag in fmt_flags:
                add(f"- {flag}")
        else:
            add("- No provisional flags at this sample size (or thresholds not yet crossed).")
        add("")

    if scenario:
        _append_scenario_probe(lines, scenario)
        add(
            "Provisional flags use tighter investigation thresholds than the release gate. Release requirements "
            "are configured in `data/sim/release-requirements.json` and enforced by `tools/balance_gate.py`; "
            "see `TESTING.md` §7 for methodology and targets."
        )
        add("")
    return "\n".join(lines) + "\n"
