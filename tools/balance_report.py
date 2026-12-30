#!/usr/bin/env python3
"""Run the seeded balance simulation + scenario probe suite and generate reports.

Examples:
    python tools/balance_report.py --profile quick
    python tools/balance_report.py --profile release --seed 20261226 --out-dir reports/balance

The report aggregates faction matchups, first-player effects, Leader and Doctrine
performance, card/ability/mechanic telemetry, scenario-driven impact probes, and
provisional guardrail flags. Small samples are noisy; use CIs and sample sizes
before making tuning decisions. Release enforcement lives in tools/balance_gate.py.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import balance_stats  # noqa: E402

from balance_report_render import build_markdown, compute_flags  # noqa: E402,F401

REPO_ROOT = Path(__file__).resolve().parent.parent
REPORT_SCHEMA_VERSION = 2
TOOL_VERSION = "balance-report/2"

# Files whose contents define each provenance hash (sorted relative paths).
CONTENT_HASH_PATTERNS = (
    "data/generations/**/*.json",
    "data/formats/*.json",
    "data/decks/**/*.json",
    "data/sim/card-cost-model.json",
)
ENGINE_HASH_PATTERNS = ("src/core/**/*.gd",)
BOT_HASH_PATTERNS = ("src/ai/**/*.gd",)
HARNESS_HASH_PATTERNS = (
    "src/sim/**/*.gd",
    "tools/balance_report.gd",
    "tools/balance_report.py",
    "tools/balance_report_render.py",
    "tools/balance_stats.py",
)
PROFILES = {
    "quick": {
        "games_per_pairing": 1,
        "games_per_leader": 1,
        "games_per_doctrine": 1,
        "max_actions": 2000,
        "formats": "1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6",
    },
    "standard": {
        "games_per_pairing": 4,
        "games_per_leader": 2,
        "games_per_doctrine": 2,
        "max_actions": 2000,
        "formats": "1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6",
    },
    "full": {
        "games_per_pairing": 12,
        "games_per_leader": 4,
        "games_per_doctrine": 4,
        "max_actions": 2000,
        "formats": "1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6",
    },
}


def find_godot() -> str | None:
    env = os.environ.get("GODOT_BIN")
    if env:
        return env
    for name in ("godot", "godot4"):
        found = shutil.which(name)
        if found:
            return found
    return None


wilson = balance_stats.wilson_interval


def _hash_files(repo_root: Path, patterns: tuple[str, ...]) -> str:
    files: set[Path] = set()
    for pattern in patterns:
        for path in repo_root.glob(pattern):
            if path.is_file():
                files.add(path)
    digest = hashlib.sha256()
    for path in sorted(files, key=lambda p: p.relative_to(repo_root).as_posix()):
        rel = path.relative_to(repo_root).as_posix()
        digest.update(rel.encode("utf-8"))
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return f"sha256:{digest.hexdigest()}"


def collect_provenance(repo_root: Path = REPO_ROOT) -> dict[str, str]:
    """Return deterministic hashes for the content, core engine, bot, and harness."""
    return {
        "content_hash": _hash_files(repo_root, CONTENT_HASH_PATTERNS),
        "engine_hash": _hash_files(repo_root, ENGINE_HASH_PATTERNS),
        "bot_hash": _hash_files(repo_root, BOT_HASH_PATTERNS),
        "harness_hash": _hash_files(repo_root, HARNESS_HASH_PATTERNS),
    }


def augment_report_metadata(
    report: dict,
    *,
    profile: str,
    seed: int,
    bot: str,
    params: dict,
    bank_id: str = "default",
    repo_root: Path = REPO_ROOT,
) -> dict:
    """Attach schema/version/provenance metadata without touching balance results."""
    provenance = collect_provenance(repo_root)
    report["schema_version"] = REPORT_SCHEMA_VERSION
    report["tool_version"] = TOOL_VERSION
    report["profile"] = profile
    report["seed"] = int(seed)
    report["bot"] = bot
    report["bot_policy"] = {
        "id": bot,
        "version": "heuristic/v2" if bot == "heuristic" else "random/v1",
        "hash": provenance["bot_hash"],
    }
    report["content_hash"] = provenance["content_hash"]
    report["engine_hash"] = provenance["engine_hash"]
    report["harness_hash"] = provenance["harness_hash"]
    report["seed_bank"] = {
        "id": bank_id,
        "master_seed": int(seed),
        "derivation": "linear/v1",
    }
    existing_options = report.get("options")
    options = existing_options if isinstance(existing_options, dict) else {}
    options.update(params)
    options["bank_id"] = bank_id
    report["options"] = options
    report["telemetry_schema"] = balance_stats.TELEMETRY_SCHEMA
    report["telemetry_summary"] = balance_stats.report_telemetry_summary(report)
    return report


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


def run_godot_report(
    godot: str,
    out_dir: Path,
    params: dict,
    seed: int,
    bot: str,
    skip_scenario: bool = False,
    games_out: Path | None = None,
    bank_id: str = "default",
) -> tuple[dict | None, str]:
    out_dir.mkdir(parents=True, exist_ok=True)
    json_path = out_dir / "balance-report.json"
    cmd = [
        godot,
        "--headless",
        "--path",
        str(REPO_ROOT),
        "--script",
        "res://tools/balance_report.gd",
        "--",
        "--out",
        str(json_path.resolve()),
        "--seed",
        str(seed),
        "--games-per-pairing",
        str(params["games_per_pairing"]),
        "--games-per-leader",
        str(params["games_per_leader"]),
        "--games-per-doctrine",
        str(params["games_per_doctrine"]),
        "--max-actions",
        str(params["max_actions"]),
        "--bot",
        bot,
        "--formats",
        str(params.get("formats", "1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6")),
        "--bank-id",
        bank_id,
    ]
    if skip_scenario:
        cmd.append("--no-scenario")
    if games_out is not None:
        games_out.parent.mkdir(parents=True, exist_ok=True)
        cmd.extend(["--games-out", str(games_out.resolve())])
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.stderr:
        sys.stderr.write(proc.stderr)
    for line in proc.stdout.splitlines():
        if line.strip().startswith(("BALANCE_SUITE", "BALANCE_FORMAT", "SCENARIO", "ERROR:")):
            print(line.strip())
    if not json_path.exists():
        return None, f"balance suite failed (exit {proc.returncode})"
    try:
        report = json.loads(json_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        return None, f"invalid balance report JSON: {exc}"
    scenario = report.get("scenario_probe")
    if isinstance(scenario, dict):
        (out_dir / "scenario-probe.json").write_text(json.dumps(scenario, indent=2), encoding="utf-8")
    return report, ""


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run Iron Charter balance simulation suite and report.")
    parser.add_argument("--profile", choices=sorted(PROFILES), default="quick")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--games-per-pairing", type=int, default=None)
    parser.add_argument("--games-per-leader", type=int, default=None)
    parser.add_argument("--games-per-doctrine", type=int, default=None)
    parser.add_argument("--max-actions", type=int, default=None)
    parser.add_argument("--bot", default="heuristic", choices=["heuristic", "random"])
    parser.add_argument(
        "--formats",
        default=None,
        help="Comma-separated formats to simulate (default: 1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6)",
    )
    parser.add_argument("--skip-scenario", action="store_true")
    parser.add_argument("--out-dir", default=str(REPO_ROOT / "reports" / "balance"))
    parser.add_argument("--bank-id", default="default", help="Seed-bank label recorded in report metadata.")
    parser.add_argument(
        "--games-out",
        default=None,
        help="Per-game JSONL output path (default: <out-dir>/games.jsonl; use --skip-games-jsonl to disable).",
    )
    parser.add_argument("--skip-games-jsonl", action="store_true")
    parser.add_argument(
        "--write-baseline",
        default=None,
        help="Write a compact baseline summary JSON for balance_diff.py comparisons.",
    )
    args = parser.parse_args(argv)
    profile = PROFILES[args.profile]
    params = {
        "games_per_pairing": args.games_per_pairing
        if args.games_per_pairing is not None
        else profile["games_per_pairing"],
        "games_per_leader": args.games_per_leader
        if args.games_per_leader is not None
        else profile["games_per_leader"],
        "games_per_doctrine": args.games_per_doctrine
        if args.games_per_doctrine is not None
        else profile["games_per_doctrine"],
        "max_actions": args.max_actions if args.max_actions is not None else profile["max_actions"],
        "formats": args.formats if args.formats is not None else profile["formats"],
        "games_per_deck_pairing": args.games_per_deck_pairing if args.games_per_deck_pairing is not None else profile.get("games_per_deck_pairing", 1),
    }
    godot = find_godot()
    if not godot:
        print("ERROR: Godot 4.8 not found. Set GODOT_BIN or add godot/godot4 to PATH.", file=sys.stderr)
        return 1
    out_dir = Path(args.out_dir)
    games_out: Path | None = None
    if not args.skip_games_jsonl:
        games_out = Path(args.games_out) if args.games_out else out_dir / "games.jsonl"
    report, error = run_godot_report(
        godot,
        out_dir,
        params,
        args.seed,
        args.bot,
        skip_scenario=args.skip_scenario,
        games_out=games_out,
        bank_id=args.bank_id,
    )
    if report is None:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1
    augment_report_metadata(
        report,
        profile=args.profile,
        seed=args.seed,
        bot=args.bot,
        params=params,
        bank_id=args.bank_id,
    )
    json_path = out_dir / "balance-report.json"
    json_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
    meta = {
        "profile": args.profile,
        "seed": args.seed,
        **params,
        "bot": args.bot,
        "bank_id": args.bank_id,
    }
    md_path = out_dir / "balance-report.md"
    md_path.write_text(build_markdown(report, meta), encoding="utf-8")
    print(f"Wrote {json_path}")
    print(f"Wrote {md_path}")
    if games_out is not None and games_out.exists():
        print(f"Wrote {games_out}")
    if args.write_baseline:
        import balance_diff

        baseline_path = Path(args.write_baseline)
        baseline_path.parent.mkdir(parents=True, exist_ok=True)
        balance_diff.write_baseline_file(report, baseline_path)
        print(f"Wrote {baseline_path}")
    print(f"OK: {report.get('ok')} errors={len(report.get('errors', []))}")
    return 0 if report.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main())
