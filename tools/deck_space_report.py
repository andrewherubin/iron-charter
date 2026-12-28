#!/usr/bin/env python3
"""Markdown renderers for deckspace.v1 JSON reports (pure, no engine deps)."""

from __future__ import annotations

from typing import Any


def _fmt(value: Any, digits: int = 3) -> str:
    if isinstance(value, float):
        return f"{value:.{digits}f}"
    return str(value)


def _pct(wins: Any, games: Any) -> str:
    try:
        w = float(wins)
        g = float(games)
    except (TypeError, ValueError):
        return "n/a"
    if g <= 0:
        return "n/a"
    return f"{100.0 * w / g:.1f}%"


def _table(headers: list[str], rows: list[list[Any]]) -> list[str]:
    out = [
        "| " + " | ".join(headers) + " |",
        "| " + " | ".join(["---"] * len(headers)) + " |",
    ]
    for row in rows:
        out.append("| " + " | ".join(str(cell).replace("|", "\\|") for cell in row) + " |")
    return out


def render_counts_markdown(report: dict[str, Any]) -> str:
    lines = [
        "# Deck-Space Census",
        "",
        f"- Workflow: `{report.get('workflow', 'deck_space_counts')}`",
        f"- Tool: `{report.get('tool_version', '')}`",
        f"- Content hash: `{report.get('content_hash', '')}`",
        "",
    ]
    formats = report.get("formats", {})
    if isinstance(formats, dict):
        for format_id, census in sorted(formats.items()):
            if not isinstance(census, dict) or not census.get("ok", False):
                lines.append(f"## {format_id} — error: {census.get('error', 'unknown')}")
                continue
            totals = census.get("totals", {})
            lines.append(f"## {format_id}")
            lines.append("")
            lines.extend(
                _table(
                    ["Metric", "Value"],
                    [
                        ["Mono card-count vectors", totals.get("mono_card_vectors", 0)],
                        ["Mono configurations", totals.get("mono_configurations", 0)],
                        ["Ordered coalition pairs", totals.get("coalition_pairs", 0)],
                        ["Coalition card-count vectors", totals.get("coalition_card_vectors", 0)],
                        ["Coalition configurations", totals.get("coalition_configurations", 0)],
                        ["Total card-count vectors", totals.get("total_card_vectors", 0)],
                        ["Total configurations", totals.get("total_configurations", 0)],
                    ],
                )
            )
            lines.append("")
            mono = census.get("mono", {})
            if isinstance(mono, dict) and mono:
                rows = []
                for faction, entry in sorted(mono.items()):
                    rows.append(
                        [
                            faction,
                            entry.get("card_vectors", 0),
                            entry.get("leader_doctrine_pairs", 0),
                            entry.get("configurations", 0),
                        ]
                    )
                lines.extend(
                    _table(["Faction (mono)", "Card vectors", "Leader x Doctrine", "Configurations"], rows)
                )
                lines.append("")
            coalitions = census.get("coalitions", {})
            if isinstance(coalitions, dict) and coalitions:
                rows = []
                for pair, entry in sorted(coalitions.items()):
                    rows.append(
                        [
                            pair,
                            entry.get("card_vectors", 0),
                            entry.get("leader_doctrine_pairs", 0),
                            entry.get("configurations", 0),
                        ]
                    )
                lines.extend(
                    _table(
                        ["Ordered coalition", "Card vectors", "Leader x Doctrine", "Configurations"],
                        rows,
                    )
                )
                lines.append("")
    return "\n".join(lines) + "\n"


def render_sample_markdown(report: dict[str, Any]) -> str:
    lines = [
        "# Deck-Space Sample",
        "",
        f"- Format: `{report.get('format', '')}`, primary faction: `{report.get('primary_faction', '')}`",
        f"- Seeds: `{report.get('seeds', [])}`",
        f"- Content hash: `{report.get('content_hash', '')}`",
        "",
    ]
    rows = []
    for deck in report.get("decks", []):
        if not isinstance(deck, dict):
            continue
        feats = deck.get("features", {}) if isinstance(deck.get("features"), dict) else {}
        deck_def = deck.get("deck_def", {}) if isinstance(deck.get("deck_def"), dict) else {}
        cards = ", ".join(f"{e.get('card')}x{e.get('count')}" for e in deck_def.get("cards", []))
        rows.append(
            [
                deck.get("deck_id", ""),
                deck.get("seed", ""),
                deck.get("deck_hash", "")[:12],
                deck.get("leader", ""),
                deck.get("doctrine", ""),
                _fmt(feats.get("mv_mean", 0.0), 2),
                _fmt(feats.get("model_points_total", 0.0), 2),
                cards,
            ]
        )
    if rows:
        lines.extend(
            _table(
                ["Deck", "Seed", "Hash", "Leader", "Doctrine", "Avg MV", "Model pts", "Cards"],
                rows,
            )
        )
    else:
        lines.append("No decks generated.")
    lines.append("")
    return "\n".join(lines) + "\n"


def render_sample_markdown_check(report: dict[str, Any]) -> bool:
    return "decks" in report and "formats" not in report


def render_features_markdown(report: dict[str, Any]) -> str:
    feats = report.get("features", {}) if isinstance(report.get("features"), dict) else {}
    lines = [
        "# Deck Features",
        "",
        f"- Deck hash: `{report.get('deck_hash', '')}`",
        f"- Validation: `{report.get('validation', {})}`",
        f"- Feature version: `{feats.get('feature_version', '')}`",
        "",
    ]
    rows = []
    for key in [
        "size",
        "distinct_cards",
        "max_copies_single_card",
        "mv_mean",
        "mv_total",
        "model_points_total",
        "model_points_avg",
        "herfindahl",
        "primary_only",
        "secondary_only",
        "dual_count",
        "secondary_dual_units",
        "secondary_only_non_unit_cards",
    ]:
        rows.append([key, feats.get(key)])
    for key in [
        "tier_counts",
        "type_counts",
        "mv_counts",
        "keyword_counts",
        "keyword_amounts",
        "op_counts",
        "packages",
    ]:
        rows.append([key, feats.get(key)])
    lines.extend(_table(["Feature", "Value"], rows))
    lines.append("")
    return "\n".join(lines) + "\n"


def render_starter_markdown(report: dict[str, Any]) -> str:
    lines = [
        "# Starter-Deck Candidate Report",
        "",
        f"- Workflow: `{report.get('workflow', 'starter_selection')}`",
        f"- Format: `{report.get('format', '')}`",
        f"- Proposal status: `{report.get('proposal_status', 'Proposed')}`",
        f"- Content hash: `{report.get('content_hash', '')}`",
        f"- Candidate space: `{report.get('candidate_space', {})}`",
        f"- Evaluation: `{report.get('evaluation', {})}`",
        "",
    ]
    recommended = report.get("recommended", {})
    if isinstance(recommended, dict) and recommended:
        lines.append("## Recommended (if any)")
        lines.append("")
        rows = [
            [
                faction,
                entry.get("leader", ""),
                entry.get("doctrine", ""),
                entry.get("deck_id", ""),
                entry.get("deck_hash", "")[:12],
                entry.get("games", 0),
                _fmt(entry.get("win_rate", 0.0), 3),
                _fmt(entry.get("score", 0.0), 3),
            ]
            for faction, entry in sorted(recommended.items())
            if isinstance(entry, dict)
        ]
        lines.extend(
            _table(
                [
                    "Faction",
                    "Leader",
                    "Doctrine",
                    "Deck",
                    "Hash",
                    "Games",
                    "Win rate",
                    "Score",
                ],
                rows,
            )
        )
    else:
        lines.append("## Recommended (none)")
        lines.append("")
        lines.append(
            "No candidate satisfied the recommendation sample threshold; see candidate statuses below."
        )
    lines.append("")
    lines.append("## Candidates")
    lines.append("")
    rows = []
    for cand in report.get("candidates", []):
        if not isinstance(cand, dict):
            continue
        metrics = cand.get("metrics", {}) if isinstance(cand.get("metrics"), dict) else {}
        ci = metrics.get("ci95", [0.0, 0.0])
        rows.append(
            [
                cand.get("faction", ""),
                cand.get("leader", ""),
                cand.get("doctrine", ""),
                "yes" if cand.get("is_preset") else "",
                cand.get("status", ""),
                metrics.get("games", 0),
                metrics.get("wins", 0),
                _fmt(metrics.get("win_rate", 0.0), 3),
                f"[{_fmt(ci[0], 2)}, {_fmt(ci[1], 2)}]",
                _fmt(cand.get("score", 0.0), 3),
                ", ".join(cand.get("reasons", [])),
            ]
        )
    if rows:
        lines.extend(
            _table(
                [
                    "Faction",
                    "Leader",
                    "Doctrine",
                    "Preset",
                    "Status",
                    "Games",
                    "Wins",
                    "Win rate",
                    "CI95",
                    "Score",
                    "Reasons",
                ],
                rows,
            )
        )
    else:
        lines.append("No candidates.")
    flags = report.get("flags", [])
    if flags:
        lines.extend(["", "## Flags", "", f"`{flags}`"])
    notes = report.get("notes", [])
    if notes:
        lines.extend(["", "## Notes", ""])
        lines.extend(f"- {note}" for note in notes)
    lines.append("")
    return "\n".join(lines) + "\n"


def render_audit_markdown(report: dict[str, Any]) -> str:
    search = report.get("search", {}) if isinstance(report.get("search"), dict) else {}
    lines = [
        "# Unfair / Degenerate Deck Audit",
        "",
        f"- Workflow: `{report.get('workflow', 'unfair_deck_audit')}`",
        f"- Format: `{report.get('format', '')}`",
        f"- Overall status: **{report.get('status', '')}**",
        f"- Evaluator: `{report.get('evaluator_mode', '')}`",
        f"- Content hash: `{report.get('content_hash', '')}`",
        f"- Status counts: `{report.get('status_counts', {})}`",
        f"- Seeds: `{report.get('seeds', {})}`",
        f"- Search: `{search}`",
        "",
    ]
    flags = report.get("flags", [])
    lines.append("## Flags")
    lines.append("")
    if flags:
        rows = []
        for flag in flags:
            if not isinstance(flag, dict):
                continue
            rows.append(
                [
                    flag.get("flag_id", ""),
                    flag.get("label", ""),
                    flag.get("severity", ""),
                    flag.get("type", ""),
                    flag.get("deck_hash", "")[:12],
                    ", ".join(flag.get("reasons", [])),
                    flag.get("reproduce_command", ""),
                ]
            )
        lines.extend(
            _table(
                ["Flag", "Label", "Severity", "Type", "Deck hash", "Reasons", "Reproduce"],
                rows,
            )
        )
    else:
        lines.append("No flags in this bounded audit.")
    lines.append("")
    lines.append("## Evaluated Decks")
    lines.append("")
    rows = []
    for deck in report.get("decks", []):
        if not isinstance(deck, dict):
            continue
        metrics = deck.get("metrics", {}) if isinstance(deck.get("metrics"), dict) else {}
        ci = metrics.get("ci95", [0.0, 0.0])
        rows.append(
            [
                deck.get("deck_id", ""),
                deck.get("source", ""),
                deck.get("label", ""),
                metrics.get("games", 0),
                metrics.get("wins", 0),
                _fmt(metrics.get("win_rate", 0.0), 3),
                f"[{_fmt(ci[0], 2)}, {_fmt(ci[1], 2)}]",
                _fmt(metrics.get("avg_turns", 0.0), 1),
                ", ".join(deck.get("static_risks", [])),
                ", ".join(deck.get("reasons", [])),
            ]
        )
    if rows:
        lines.extend(
            _table(
                [
                    "Deck",
                    "Source",
                    "Label",
                    "Games",
                    "Wins",
                    "Win rate",
                    "CI95",
                    "Avg turns",
                    "Static risks",
                    "Reasons",
                ],
                rows,
            )
        )
    else:
        lines.append("No decks evaluated.")
    lines.append("")
    if report.get("traces"):
        lines.append(f"Search traces recorded: {len(report['traces'])} (see JSON `traces`).")
        lines.append("")
    limitations = report.get("limitations", [])
    if limitations:
        lines.append("## Limitations")
        lines.append("")
        lines.extend(f"- {item}" for item in limitations)
        lines.append("")
    return "\n".join(lines) + "\n"


def render_neighbors_markdown(report: dict[str, Any]) -> str:
    lines = [
        "# Deck Neighbors",
        "",
        f"- Deck hash: `{report.get('deck_hash', '')}`",
        f"- Neighbor count: `{report.get('count', 0)}` (truncated: `{report.get('truncated', False)}`)",
        "",
    ]
    rows = []
    for neighbor in report.get("neighbors", []):
        if isinstance(neighbor, dict):
            rows.append(
                [
                    neighbor.get("deck_hash", "")[:12],
                    neighbor.get("move", {}),
                ]
            )
    if rows:
        lines.extend(_table(["Hash", "Move"], rows))
    lines.append("")
    return "\n".join(lines) + "\n"


def render_markdown(report: dict[str, Any]) -> str:
    workflow = str(report.get("workflow", ""))
    if workflow == "deck_space_counts":
        return render_counts_markdown(report)
    if workflow == "deck_space_sample":
        return render_sample_markdown(report)
    if workflow == "deck_space_features":
        return render_features_markdown(report)
    if workflow == "starter_selection":
        return render_starter_markdown(report)
    if workflow == "unfair_deck_audit":
        return render_audit_markdown(report)
    if workflow == "deck_space_neighbors":
        return render_neighbors_markdown(report)
    # Fallback: infer by keys for ad-hoc/test reports.
    if "formats" in report:
        return render_counts_markdown(report)
    if "decks" in report:
        return render_sample_markdown(report)
    if "status_counts" in report or "traces" in report:
        return render_audit_markdown(report)
    if "candidates" in report or "recommended" in report:
        return render_starter_markdown(report)
    return json_fallback(report)


def json_fallback(report: dict[str, Any]) -> str:
    import json

    return "# Deck-Space Report\n\n```json\n" + json.dumps(report, indent=2, sort_keys=True) + "\n```\n"
