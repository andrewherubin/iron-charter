#!/usr/bin/env python3
"""Iron Charter mechanic lab lane CLI (WP0.1 + WP0.2; opt-in dev-only).

The lab lane lives entirely under ``data/lab/`` (source YAML, compiled bundle,
formats, decks) with generation id ``lab-01`` and never touches live ``gen-01``
source, compiled output, manifest, site, formats, decks, or hashes.

Commands:
    python tools/mechanic_lab.py compile [--check]
    python tools/mechanic_lab.py lint
    python tools/mechanic_lab.py check          # compile --check + lint (CI fast gate)
    python tools/mechanic_lab.py probe [--out PATH]
    python tools/mechanic_lab.py sim [--games N --seed S --decks a,b]
    python tools/mechanic_lab.py report [--in existing.json] [sim options]

Exit codes: 0 success, 1 failure/lint/probe/sim error, 2 usage error.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parent
REPO_ROOT = TOOLS_DIR.parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import content_compile  # noqa: E402
import content_lint  # noqa: E402
import validate_content  # noqa: E402

LAB_GENERATION_ID = "lab-01"
LAB_DIR = Path("data") / "lab"
LAB_FORMATS_DIR = LAB_DIR / "formats"
LAB_COMPILED_DEV_DIR = LAB_DIR / "compiled" / "dev"


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _lab_compiled_context(root: Path) -> dict[str, Any]:
    dev = root / LAB_COMPILED_DEV_DIR
    cards: list[dict[str, Any]] = []
    for card_file in sorted((dev / "cards").glob("*.json")):
        cards.extend(_load_json(card_file))
    return {
        "factions": [str(item["id"]) for item in _load_json(dev / "factions.json")],
        "leaders": _load_json(dev / "leaders.json"),
        "doctrines": _load_json(dev / "doctrines.json"),
        "tiers": _load_json(dev / "tiers.json"),
        "cards": cards,
    }


def lint_lab(root: Path = REPO_ROOT) -> list[str]:
    """Run the lab lint profile plus lab format/deck schema+semantics checks."""
    issues = list(content_lint.lint_source(root, LAB_GENERATION_ID, profile="lab"))
    messages = [issue.render() for issue in issues]
    validator = validate_content.ContentValidator(root)
    if validator.schema_errors:
        messages.extend(f"[LAB_SCHEMA] {error}" for error in validator.schema_errors)
        return messages
    formats_dir = root / LAB_FORMATS_DIR
    format_files = sorted(formats_dir.glob("*.json")) if formats_dir.is_dir() else []
    if not format_files:
        messages.append(f"[LAB_FORMAT_MISSING] {LAB_FORMATS_DIR}: no lab format JSON files found")
        return messages
    formats: dict[str, dict[str, Any]] = {}
    for path in format_files:
        rel = path.relative_to(root).as_posix()
        data = _load_json(path)
        for error in validator.validate_schema("format", data):
            messages.append(f"[LAB_FORMAT_SCHEMA] {rel}: {error}")
        format_id = str(data.get("id", ""))
        if format_id != path.stem:
            messages.append(f"[LAB_FORMAT_ID] {rel}: id '{format_id}' must match file stem '{path.stem}'")
        if str(data.get("generation", "")) != LAB_GENERATION_ID:
            messages.append(
                f"[LAB_FORMAT_GENERATION] {rel}: generation must be '{LAB_GENERATION_ID}', got '{data.get('generation')}'"
            )
        formats[format_id] = data
    dev = root / LAB_COMPILED_DEV_DIR
    decks_dir = dev / "decks"
    deck_files = sorted(decks_dir.glob("*.json")) if decks_dir.is_dir() else []
    if not deck_files:
        messages.append(f"[LAB_DECK_MISSING] {dev / 'decks'}: no compiled lab decks found")
        return messages
    context = _lab_compiled_context(root)
    for path in deck_files:
        rel = path.relative_to(root).as_posix()
        deck = _load_json(path)
        for error in validator.validate_schema("deck", deck):
            messages.append(f"[LAB_DECK_SCHEMA] {rel}: {error}")
        format_id = str(deck.get("format", ""))
        format_def = formats.get(format_id)
        if format_def is None:
            messages.append(f"[LAB_DECK_FORMAT] {rel}: unknown lab format '{format_id}'")
            continue
        semantic_error = validate_content._validate_deck_semantics(deck, format_def, context)
        if semantic_error:
            messages.append(f"[LAB_DECK_ILLEGAL] {rel}: {semantic_error}")
    return messages


def cmd_compile(args: argparse.Namespace) -> int:
    root = Path(args.root).resolve()
    bundle, files = content_compile.compile_source(root, LAB_GENERATION_ID)
    if bundle.diagnostics:
        print(f"Lab source compilation failed with {len(bundle.diagnostics)} error(s):", file=sys.stderr)
        for diagnostic in bundle.diagnostics:
            print(f"ERROR {diagnostic.render()}", file=sys.stderr)
        return 1
    if args.check:
        problems = content_compile.check_compiled_outputs(root, LAB_GENERATION_ID, files)
        if problems:
            for problem in problems:
                print(f"ERROR [STALE_COMPILED] {problem}", file=sys.stderr)
            return 1
        manifest = json.loads(files[_manifest_rel(root)])
        print(
            "Lab compiled output is up to date "
            f"(cards={manifest['counts']['cards']}; leaders={manifest['counts']['leaders']}; "
            f"doctrines={manifest['counts']['doctrines']}; keywords={manifest['counts']['keywords']}; "
            f"tokens={manifest['counts']['tokens']}; decks={manifest['counts']['decks']}; "
            f"content_fingerprint={manifest['content_fingerprint']})."
        )
        return 0
    content_compile.write_compiled_outputs(root, LAB_GENERATION_ID, files)
    manifest = json.loads(files[_manifest_rel(root)])
    print(
        f"Wrote {len(files)} lab compiled files for {LAB_GENERATION_ID} "
        f"(cards={manifest['counts']['cards']}; decks={manifest['counts']['decks']}; "
        f"content_fingerprint={manifest['content_fingerprint']})."
    )
    return 0


def _manifest_rel(root: Path) -> str:
    return content_compile._rel(root, content_compile.compiled_dir(root, LAB_GENERATION_ID) / "manifest.json")


def cmd_lint(args: argparse.Namespace) -> int:
    root = Path(args.root).resolve()
    messages = lint_lab(root)
    if messages:
        print(f"Lab lint failed with {len(messages)} issue(s):", file=sys.stderr)
        for message in messages:
            print(f"  {message}", file=sys.stderr)
        return 1
    bundle = content_compile.load_source_bundle(root, LAB_GENERATION_ID)
    print(
        "Lab lint passed (profile=lab): "
        f"{len(bundle.cards)} card(s), {len(bundle.leaders)} leader(s), "
        f"{len(bundle.doctrines)} doctrine(s), {len(bundle.keywords)} keyword(s), "
        f"{len(bundle.tokens)} token(s), 0 issue(s)."
    )
    return 0


def cmd_check(args: argparse.Namespace) -> int:
    root = Path(args.root).resolve()
    compile_args = argparse.Namespace(root=str(root), check=True)
    if cmd_compile(compile_args) != 0:
        return 1
    return cmd_lint(argparse.Namespace(root=str(root)))


def find_godot() -> str | None:
    configured = os.environ.get("GODOT_BIN", "").strip()
    if configured:
        candidate = Path(configured)
        if candidate.is_file():
            return str(candidate)
        found = shutil.which(configured)
        if found:
            return found
    for name in ("godot", "godot4"):
        found2 = shutil.which(name)
        if found2:
            return found2
    return None


def _run_godot(args: argparse.Namespace, command: str, out_path: Path | None) -> int:
    godot = find_godot()
    if godot is None:
        print(
            "ERROR: Godot 4.8 not found. Set GODOT_BIN or add godot/godot4 to PATH.",
            file=sys.stderr,
        )
        return 1
    tmp_file: Path | None = None
    write_path = out_path
    if write_path is None:
        handle, temp_name = tempfile.mkstemp(prefix=f"mechanic_lab_{command}_", suffix=".json")
        os.close(handle)
        tmp_file = Path(temp_name)
        write_path = tmp_file
    else:
        write_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        godot,
        "--headless",
        "--path",
        str(REPO_ROOT),
        "--script",
        "res://tools/mechanic_lab.gd",
        "--",
        "--command",
        command,
        "--out",
        str(write_path),
    ]
    if command == "sim":
        if args.games is not None:
            cmd += ["--games", str(args.games)]
        if args.seed is not None:
            cmd += ["--seed", str(args.seed)]
        if args.decks:
            cmd += ["--decks", str(args.decks)]
        if args.bot:
            cmd += ["--bot", str(args.bot)]
        if args.max_actions is not None:
            cmd += ["--max-actions", str(args.max_actions)]
        if args.bot_options:
            cmd += ["--bot-options", str(args.bot_options)]
        if args.verify_determinism:
            cmd += ["--verify-determinism"]
    completed = subprocess.run(cmd, cwd=REPO_ROOT, check=False)
    if not write_path.is_file():
        print(
            f"ERROR: mechanic lab {command} did not produce output JSON (exit {completed.returncode}).",
            file=sys.stderr,
        )
        if tmp_file is not None and tmp_file.exists():
            tmp_file.unlink()
        return completed.returncode if completed.returncode != 0 else 1
    try:
        payload = _load_json(write_path)
        if command == "probe":
            render_probe(payload)
        else:
            render_scorecard_summary(payload)
    finally:
        if tmp_file is not None and tmp_file.exists():
            tmp_file.unlink()
    if completed.returncode != 0 or not bool(payload.get("ok", False)):
        return 1
    return 0


def cmd_probe(args: argparse.Namespace) -> int:
    out_path = Path(args.out).resolve() if args.out else None
    return _run_godot(args, "probe", out_path)


def cmd_sim(args: argparse.Namespace) -> int:
    out_path = Path(args.out).resolve() if args.out else None
    return _run_godot(args, "sim", out_path)


def cmd_report(args: argparse.Namespace) -> int:
    if args.in_path:
        path = Path(args.in_path).resolve()
        if not path.is_file():
            print(f"ERROR: report input not found: {path}", file=sys.stderr)
            return 1
        payload = _load_json(path)
        render_scorecard_summary(payload)
        return 0 if bool(payload.get("ok", False)) else 1
    return cmd_sim(args)


def render_probe(payload: dict[str, Any]) -> None:
    coverage = payload.get("coverage", {}) if isinstance(payload.get("coverage"), dict) else {}
    print(
        f"Mechanic lab probe: ok={payload.get('ok')} generation={payload.get('generation')} "
        f"content_hash={payload.get('content_hash')}"
    )
    print(
        f"  cards {coverage.get('cards_probed', 0)}/{coverage.get('cards_total', 0)}, "
        f"leaders {coverage.get('leaders_probed', 0)}/{coverage.get('leaders_total', 0)}, "
        f"doctrines {coverage.get('doctrines_probed', 0)}/{coverage.get('doctrines_total', 0)}, "
        f"abilities {coverage.get('abilities_measured', 0)}/{coverage.get('abilities_total', 0)}, "
        f"all_covered={coverage.get('all_covered')}"
    )
    for error in payload.get("errors", []) or []:
        print(f"  ERROR: {error}")


def _fmt(value: Any, digits: int = 3) -> str:
    if isinstance(value, float):
        return f"{value:.{digits}f}"
    return str(value)


def render_scorecard_summary(payload: dict[str, Any]) -> None:
    scorecard = payload.get("scorecard", {}) if isinstance(payload.get("scorecard"), dict) else {}
    metrics = scorecard.get("metrics", {}) if isinstance(scorecard.get("metrics"), dict) else {}
    mechanics = scorecard.get("mechanics", {}) if isinstance(scorecard.get("mechanics"), dict) else {}
    advisory = scorecard.get("advisory", {}) if isinstance(scorecard.get("advisory"), dict) else {}
    meta = scorecard.get("meta", {}) if isinstance(scorecard.get("meta"), dict) else {}
    harness = payload.get("harness", {}) if isinstance(payload.get("harness"), dict) else {}
    print(
        f"Mechanic lab scorecard: ok={payload.get('ok')} generation={payload.get('generation')} "
        f"games={scorecard.get('games', 0)}/{meta.get('games_requested', harness.get('games', 0))} "
        f"seed_base={harness.get('seed_base', meta.get('seed_base'))} bot={harness.get('bot', meta.get('bot'))} "
        f"bot_options={harness.get('bot_options', meta.get('bot_options'))}"
    )
    print(f"  content_hash={payload.get('content_hash')} advisory_status={advisory.get('status')} (advisory only)")
    turns = metrics.get("turns", {}) if isinstance(metrics.get("turns"), dict) else {}
    pturns = metrics.get("player_turns", {}) if isinstance(metrics.get("player_turns"), dict) else {}
    print(
        "  turns: "
        f"mean={_fmt(turns.get('mean', 0.0), 2)} median={_fmt(turns.get('median', 0.0), 1)} "
        f"p90={_fmt(turns.get('p90', 0.0), 1)} | player_turns: mean={_fmt(pturns.get('mean', 0.0), 2)} "
        f"p90={_fmt(pturns.get('p90', 0.0), 1)}"
    )
    print(
        "  outcomes: "
        f"deck_out={metrics.get('deck_out_games', 0)} ({_fmt(metrics.get('deck_out_share', 0.0))}) "
        f"draws={metrics.get('draw_games', 0)} end_reasons={metrics.get('end_reasons', {})}"
    )
    print(
        "  anti-stall: "
        f"stalled_share_after_t4={_fmt(metrics.get('stalled_turn_share', 0.0))} "
        f"turns_without_attack_share={_fmt(metrics.get('turns_without_attack_share', 0.0))}"
    )
    print(
        "  economy/combat: "
        f"units/player-game={_fmt(metrics.get('units_deployed_per_player_game', 0.0), 2)} "
        f"processed/own_turn={_fmt(metrics.get('processed_per_own_turn', 0.0), 2)} "
        f"attacks/game={_fmt(metrics.get('attacks_per_game', 0.0), 2)} "
        f"blocks/game={_fmt(metrics.get('blocks_per_game', 0.0), 2)}"
    )
    blocks = metrics.get("blocks", {}) if isinstance(metrics.get("blocks"), dict) else {}
    print(
        "  block outcomes: "
        f"assignments={blocks.get('block_assignments', 0)} chump={blocks.get('chump_blocks', 0)} "
        f"(share={_fmt(blocks.get('chump_block_share', 0.0))}) trades={blocks.get('trades', 0)} "
        f"attacker_kills={blocks.get('attacker_kills', 0)} "
        f"blocker_death_share={_fmt(blocks.get('blocker_death_share', 0.0))}"
    )
    print(
        "  damage mix: "
        f"combat={_fmt(metrics.get('combat_damage_share', 0.0))} "
        f"effect={_fmt(metrics.get('effect_damage_share', 0.0))} "
        f"life_loss={_fmt(metrics.get('life_loss_share', 0.0))} "
        f"tokens/player-game={_fmt(metrics.get('tokens_per_player_game', 0.0), 2)} "
        f"peak_board_mean={_fmt(metrics.get('peak_board_units_mean', 0.0), 2)} "
        f"first_elim_round_mean={_fmt(metrics.get('first_elimination_round_mean', 0.0), 2)}"
    )
    option = metrics.get("option_telemetry", {}) if isinstance(metrics.get("option_telemetry"), dict) else {}
    print(
        "  decisions: "
        f"prompts/player-turn={_fmt(metrics.get('prompts_per_player_turn', 0.0), 2)} "
        f"decisions/player-turn={_fmt(metrics.get('decisions_per_player_turn', 0.0), 2)} "
        f"dev_turns_ge2_share={_fmt(option.get('development_turns_ge2_share', 0.0))} "
        f"legal_options(mean/max)={_fmt(option.get('legal_actions_mean', 0.0), 2)}/"
        f"{option.get('legal_actions_max', 0)} "
        f"dev_options(mean/max)={_fmt(option.get('development_options_mean', 0.0), 2)}/"
        f"{option.get('development_options_max', 0)}"
    )
    by_tag = mechanics.get("by_tag", {}) if isinstance(mechanics.get("by_tag"), dict) else {}
    if by_tag:
        print("  mechanic tags:")
        for tag in sorted(by_tag):
            entry = by_tag[tag]
            print(
                f"    {tag}: fires={entry.get('fires', 0)} games_with_fire={entry.get('games_with_fire', 0)}/"
                f"{scorecard.get('games', 0)} fire_rate={_fmt(entry.get('fire_rate', 0.0))}"
            )
    for label, key in (
        ("keywords fired", "keywords_fired"),
        ("keywords played", "keywords_played"),
        ("activated by source", "activated_by_source"),
        ("triggered by source", "triggered_by_source"),
        ("ops resolved", "ops_resolved"),
        ("counters added", "counter_added"),
        ("counters removed", "counter_removed"),
        ("trigger events", "trigger_events"),
    ):
        values = mechanics.get(key, {})
        if isinstance(values, dict) and values:
            print(f"  {label}: {values}")
    print("  advisory flags (not CI gates):")
    for check in advisory.get("checks", []) or []:
        print(
            f"    [{check.get('status')}] {check.get('id')}={_fmt(check.get('value'))} "
            f"({check.get('note', '')})"
        )
    errors = payload.get("errors", []) or []
    if errors:
        print(f"  errors: {errors}")


def _add_sim_arguments(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--games", type=int, default=None, help="Total deterministic lab games (default 12).")
    parser.add_argument("--seed", type=int, default=None, help="Base seed (default 20261228).")
    parser.add_argument("--decks", default=None, help="Comma-separated lab deck ids (default all).")
    parser.add_argument("--bot", default=None, help="Bot policy (default heuristic).")
    parser.add_argument("--max-actions", type=int, default=None, help="Max actions per game (default 2500).")
    parser.add_argument(
        "--bot-options",
        default=None,
        help="Ablation policy switches, e.g. optional_pay=always,attack_policy=never_attack,block_policy=always_block.",
    )
    parser.add_argument("--verify-determinism", action="store_true", help="Replay each game and compare hashes.")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Iron Charter mechanic lab lane CLI.")
    sub = parser.add_subparsers(dest="command", required=True)
    compile_p = sub.add_parser("compile", help="Compile lab YAML source to data/lab/compiled.")
    compile_p.add_argument("--root", default=str(REPO_ROOT))
    compile_p.add_argument("--check", action="store_true")
    compile_p.set_defaults(func=cmd_compile)
    lint_p = sub.add_parser("lint", help="Lint lab source with the lab profile + formats/decks.")
    lint_p.add_argument("--root", default=str(REPO_ROOT))
    lint_p.set_defaults(func=cmd_lint)
    check_p = sub.add_parser("check", help="Fast gate: compile --check + lint (no Godot).")
    check_p.add_argument("--root", default=str(REPO_ROOT))
    check_p.set_defaults(func=cmd_check)
    probe_p = sub.add_parser("probe", help="Run deterministic lab scenario probes in Godot.")
    probe_p.add_argument("--out", default=None, help="Write probe JSON to this path.")
    probe_p.set_defaults(func=cmd_probe)
    sim_p = sub.add_parser("sim", help="Run bounded seeded lab simulations + scorecard.")
    _add_sim_arguments(sim_p)
    sim_p.add_argument("--out", default=None, help="Write simulation/scorecard JSON to this path.")
    sim_p.set_defaults(func=cmd_sim)
    report_p = sub.add_parser("report", help="Render a scorecard summary from JSON or a fresh lab sim.")
    report_p.add_argument("--in", dest="in_path", default=None, help="Read an existing sim JSON instead of running.")
    _add_sim_arguments(report_p)
    report_p.add_argument("--out", default=None, help="With sim options, write JSON to this path.")
    report_p.set_defaults(func=cmd_report)
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    return int(args.func(args))


if __name__ == "__main__":
    raise SystemExit(main())
