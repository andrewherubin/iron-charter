#!/usr/bin/env python3
"""Deck-space utility CLI (deckspace.v1): counts, sampling, features, starter
candidates, and unfair/degenerate deck audits.

Thin Python orchestration over the headless GDScript engine module
``src/sim/deck_space.gd`` (+ ``src/sim/deck_search.gd`` and
``src/sim/deck_evaluator.gd``). Rules are validated by ``DeckValidation`` /
``MatchSetup``; this wrapper only builds commands and renders Markdown.

Examples:
  python tools/deck_space.py counts --format standard --format solo_starter --out reports/deckspace/counts.json
  python tools/deck_space.py sample --format solo --faction industry --count 3 --seed 7 --out reports/deckspace/sample.json
  python tools/deck_space.py features --deck data/decks/industry_standard.json --out reports/deckspace/features.json
  python tools/deck_space.py starter --format solo_starter --evaluate synthetic --games-per-opponent 3 --out reports/starter.json
  python tools/deck_space.py starter --format solo_starter --results results.json --out reports/starter.json
  python tools/deck_space.py audit --format standard --evaluator synthetic --budget-evaluations 4 --out reports/audit.json
  python tools/deck_space.py audit --format solo --evaluator simulation --budget-evaluations 2 --games-per-opponent 1 --out reports/audit-sim.json

The Proposed ``solo`` unlocked format is injected in memory only (DS-U3).
Simulation evaluation is opt-in and bounded; defaults keep smoke runs small.
Requires Godot 4.8 via GODOT_BIN or PATH.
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
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

from deck_space_report import render_markdown  # noqa: E402

REPO_ROOT = TOOLS_DIR.parent


def find_godot() -> str | None:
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


def _build_engine_args(command: str, args: argparse.Namespace) -> list[str]:
    engine: list[str] = [command]
    if command == "counts":
        if args.format:
            for fmt in args.format:
                engine.extend(["--format", fmt])
        if args.factions:
            engine.extend(["--factions", args.factions])
        if args.synthetic_solo:
            engine.append("--synthetic-solo")
    elif command == "sample":
        engine.extend(["--format", args.format, "--faction", args.faction])
        if args.secondary:
            engine.extend(["--secondary", args.secondary])
        if args.leader:
            engine.extend(["--leader", args.leader])
        if args.doctrine:
            engine.extend(["--doctrine", args.doctrine])
        if args.seed is not None:
            engine.extend(["--seed", str(args.seed)])
        if args.count is not None:
            engine.extend(["--count", str(args.count)])
        if args.recipe:
            engine.extend(["--recipe", args.recipe])
        if args.synthetic_solo:
            engine.append("--synthetic-solo")
    elif command == "features":
        if args.deck:
            engine.extend(["--deck", args.deck])
        else:
            engine.extend(["--deck-json", args.deck_json])
        if args.synthetic_solo:
            engine.append("--synthetic-solo")
    elif command == "neighbors":
        engine.extend(["--deck", args.deck])
        if args.max_transfer is not None:
            engine.extend(["--max-transfer", str(args.max_transfer)])
        if args.max_neighbors is not None:
            engine.extend(["--max-neighbors", str(args.max_neighbors)])
        if args.synthetic_solo:
            engine.append("--synthetic-solo")
    elif command == "starter":
        engine.extend(["--format", args.format])
        if args.factions:
            engine.extend(["--factions", args.factions])
        if args.seed is not None:
            engine.extend(["--seed", str(args.seed)])
        if args.results:
            engine.extend(["--results", args.results])
        if args.evaluate:
            engine.extend(["--evaluate", args.evaluate])
            max_evals = args.max_evaluations
            if max_evals is None:
                max_evals = 20 if args.evaluate == "synthetic" else 5
            engine.extend(["--max-evaluations", str(max_evals)])
        if args.games_per_opponent is not None:
            engine.extend(["--games-per-opponent", str(args.games_per_opponent)])
        if args.bot:
            engine.extend(["--bot", args.bot])
        if args.max_actions is not None:
            engine.extend(["--max-actions", str(args.max_actions)])
        if args.exhaustive_limit is not None:
            engine.extend(["--exhaustive-limit", str(args.exhaustive_limit)])
        if args.min_games_recommendation is not None:
            engine.extend(["--min-games-recommendation", str(args.min_games_recommendation)])
        if args.synthetic_profile:
            engine.extend(["--synthetic-profile", args.synthetic_profile])
        if args.synthetic_solo:
            engine.append("--synthetic-solo")
    elif command == "audit":
        engine.extend(["--format", args.format])
        if args.seed is not None:
            engine.extend(["--seed", str(args.seed)])
        evaluator = args.evaluator
        engine.extend(["--evaluator", evaluator])
        budget = args.budget_evaluations
        if budget is None:
            budget = 2 if evaluator == "simulation" else 24
        engine.extend(["--budget-evaluations", str(budget)])
        for attr, flag in [
            ("restarts", "--restarts"),
            ("generations", "--generations"),
            ("offspring_per_generation", "--offspring-per-generation"),
            ("population_size", "--population-size"),
            ("sample_decks_per_faction", "--sample-decks-per-faction"),
            ("games_per_opponent", "--games-per-opponent"),
            ("max_actions", "--max-actions"),
        ]:
            value = getattr(args, attr, None)
            if value is not None:
                engine.extend([flag, str(value)])
        if args.factions:
            engine.extend(["--factions", args.factions])
        if args.sources:
            engine.extend(["--sources", args.sources])
        if args.bot:
            engine.extend(["--bot", args.bot])
        if args.synthetic_profile:
            engine.extend(["--synthetic-profile", args.synthetic_profile])
        if args.thresholds:
            engine.extend(["--thresholds", args.thresholds])
        if args.no_census:
            engine.append("--no-census")
        if args.reproduce_hash:
            engine.extend(["--reproduce-hash", args.reproduce_hash])
        if args.synthetic_solo:
            engine.append("--synthetic-solo")
    return engine


def run_engine(command: str, engine_args: list[str], out_path: Path | None) -> tuple[dict[str, Any] | None, str]:
    godot = find_godot()
    if godot is None:
        return None, "ERROR: Godot 4.8 not found. Set GODOT_BIN or add godot to PATH."
    if not (REPO_ROOT / ".godot").is_dir():
        # Fresh checkout: build the class cache so preloaded scripts resolve.
        subprocess.run(
            [godot, "--headless", "--path", str(REPO_ROOT), "--import"],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
    cleanup = False
    if out_path is None:
        fd, tmp_name = tempfile.mkstemp(prefix="ic_deckspace_", suffix=".json")
        os.close(fd)
        out_path = Path(tmp_name)
        cleanup = True
    out_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        godot,
        "--headless",
        "--path",
        str(REPO_ROOT),
        "--script",
        "res://tools/deck_space.gd",
        "--",
        *engine_args,
        "--out",
        str(out_path.resolve()),
    ]
    proc = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    summary_lines = []
    for line in proc.stdout.splitlines():
        stripped = line.strip()
        if stripped.startswith(("DECK_SPACE_", "STARTER_SELECT", "UNFAIR_AUDIT", "ERROR:")):
            summary_lines.append(stripped)
    report: dict[str, Any] | None = None
    if out_path.is_file():
        try:
            report = json.loads(out_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            return None, f"ERROR: invalid JSON output from engine: {exc}\n{proc.stdout}\n{proc.stderr}"
    if proc.returncode != 0:
        detail = "\n".join(summary_lines) if summary_lines else ""
        err = (proc.stderr or "").strip()
        msg = f"ERROR: engine command failed (exit {proc.returncode})"
        if detail:
            msg += f"\n{detail}"
        if err:
            msg += f"\n{err}"
        if report is not None and report.get("error"):
            msg += f"\nerror: {report.get('error')}"
        if cleanup:
            out_path.unlink(missing_ok=True)
        return None, msg
    if report is None:
        if cleanup:
            out_path.unlink(missing_ok=True)
        return None, f"ERROR: engine produced no JSON output.\n{proc.stdout}\n{proc.stderr}"
    if cleanup:
        out_path.unlink(missing_ok=True)
    return report, "\n".join(summary_lines)


def _add_output_args(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--out", type=Path, default=None, help="Write JSON report to this path.")
    parser.add_argument("--markdown", type=Path, default=None, help="Write Markdown summary to this path.")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_counts = sub.add_parser("counts", help="Exact legal deck-space census by format.")
    p_counts.add_argument("--format", action="append", default=None, help="Format id; repeatable (default standard,solo_starter).")
    p_counts.add_argument("--factions", default=None, help="Comma-separated faction filter.")
    p_counts.add_argument("--synthetic-solo", action="store_true", help="Include Proposed solo format (auto for --format solo).")
    _add_output_args(p_counts)

    p_sample = sub.add_parser("sample", help="Deterministically sample legal decks.")
    p_sample.add_argument("--format", required=True)
    p_sample.add_argument("--faction", required=True)
    p_sample.add_argument("--secondary", default=None)
    p_sample.add_argument("--leader", default=None)
    p_sample.add_argument("--doctrine", default=None)
    p_sample.add_argument("--seed", type=int, default=0)
    p_sample.add_argument("--count", type=int, default=1)
    p_sample.add_argument("--recipe", default=None, help="Recipe JSON string or @/path/to/file.json.")
    p_sample.add_argument("--synthetic-solo", action="store_true")
    _add_output_args(p_sample)

    p_features = sub.add_parser("features", help="Compute canonical hash and static feature vector.")
    group = p_features.add_mutually_exclusive_group(required=True)
    group.add_argument("--deck", help="Deck JSON file path.")
    group.add_argument("--deck-json", help="Inline deck JSON string.")
    p_features.add_argument("--synthetic-solo", action="store_true")
    _add_output_args(p_features)

    p_neighbors = sub.add_parser("neighbors", help="List legal neighbor decks (transfers/Leader/Doctrine swaps).")
    p_neighbors.add_argument("--deck", required=True)
    p_neighbors.add_argument("--max-transfer", type=int, default=1)
    p_neighbors.add_argument("--max-neighbors", type=int, default=500)
    p_neighbors.add_argument("--synthetic-solo", action="store_true")
    _add_output_args(p_neighbors)

    p_starter = sub.add_parser("starter", help="Starter-deck candidate enumeration, ranking, and bounded evaluation.")
    p_starter.add_argument("--format", default="solo_starter")
    p_starter.add_argument("--factions", default=None, help="Comma-separated faction filter.")
    p_starter.add_argument("--seed", type=int, default=20270101)
    p_starter.add_argument("--results", default=None, help="Supplied per-deck aggregated results JSON.")
    p_starter.add_argument("--evaluate", choices=["synthetic", "simulation"], default=None, help="Evaluate candidates directly (bounded).")
    p_starter.add_argument("--max-evaluations", type=int, default=None)
    p_starter.add_argument("--games-per-opponent", type=int, default=None)
    p_starter.add_argument("--bot", default=None)
    p_starter.add_argument("--max-actions", type=int, default=None)
    p_starter.add_argument("--exhaustive-limit", type=int, default=None)
    p_starter.add_argument("--min-games-recommendation", type=int, default=None)
    p_starter.add_argument("--synthetic-profile", choices=["balanced", "dominant", "degenerate"], default=None)
    p_starter.add_argument("--synthetic-solo", action="store_true")
    _add_output_args(p_starter)

    p_audit = sub.add_parser("audit", help="Unfair/degenerate deck audit with bounded deterministic search.")
    p_audit.add_argument("--format", required=True)
    p_audit.add_argument("--seed", type=int, default=20270101)
    p_audit.add_argument("--evaluator", choices=["synthetic", "simulation"], default="synthetic")
    p_audit.add_argument("--budget-evaluations", type=int, default=None, help="Default 24 (synthetic) or 2 (simulation) if omitted.")
    p_audit.add_argument("--restarts", type=int, default=None)
    p_audit.add_argument("--generations", type=int, default=None)
    p_audit.add_argument("--offspring-per-generation", type=int, default=None)
    p_audit.add_argument("--population-size", type=int, default=None)
    p_audit.add_argument("--sample-decks-per-faction", type=int, default=None)
    p_audit.add_argument("--factions", default=None)
    p_audit.add_argument("--sources", default=None, help="Comma-separated: preset,all_in,extremes,archetype,sample,leader_doctrine")
    p_audit.add_argument("--games-per-opponent", type=int, default=None)
    p_audit.add_argument("--bot", default=None)
    p_audit.add_argument("--max-actions", type=int, default=None)
    p_audit.add_argument("--synthetic-profile", choices=["balanced", "dominant", "degenerate"], default=None)
    p_audit.add_argument("--thresholds", default=None, help="Threshold overrides JSON string or path.")
    p_audit.add_argument("--no-census", action="store_true")
    p_audit.add_argument("--reproduce-hash", default=None, help="Filter report to one deck hash for reproduction.")
    p_audit.add_argument("--synthetic-solo", action="store_true")
    _add_output_args(p_audit)
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if getattr(args, "deck_json", None) and getattr(args, "deck_json").lstrip().startswith("@"):
        args.deck_json = Path(args.deck_json[1:]).read_text(encoding="utf-8")
    if getattr(args, "recipe", None) and getattr(args, "recipe").startswith("@"):
        args.recipe = Path(args.recipe[1:]).read_text(encoding="utf-8")
    if getattr(args, "results", None) and getattr(args, "results").startswith("@"):
        args.results = Path(args.results[1:]).read_text(encoding="utf-8")
    engine_args = _build_engine_args(args.command, args)
    out_path: Path | None = args.out if args.out else None
    report, message = run_engine(args.command, engine_args, out_path)
    if report is None:
        print(message, file=sys.stderr)
        return 1
    if args.out is None:
        print(json.dumps(report, indent=2, sort_keys=True))
    elif message:
        print(message)
    if args.markdown is not None:
        args.markdown.parent.mkdir(parents=True, exist_ok=True)
        args.markdown.write_text(render_markdown(report), encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
