#!/usr/bin/env python3
"""Deterministic impact mapper for Iron Charter local test selection.

Given changed repository paths, return the checks a developer should run locally
(Tier 0/1). This selector is advisory: the required CI `quality-gate` always runs
the full default suite. Unknown or globally sensitive paths force the full gate.

Usage:
    python tools/test_select.py docs/README.md
    python tools/test_select.py --files src/core/engine.gd tests/unit/ai/heuristic_bot_test.gd
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Iterable

REPO_ROOT = Path(__file__).resolve().parents[1]

CONTENT_STEPS = (
    "validate",
    "compile",
    "content_format",
    "content_lint",
    "manifest",
    "cost",
    "site",
)

CONTENT_PY_MODULES = (
    "test_build_manifest",
    "test_card_cost",
    "test_card_new",
    "test_color_constraints",
    "test_content_compile",
    "test_content_contracts",
    "test_content_io",
    "test_content_lint",
    "test_event_aliases",
    "test_keyword_templates",
    "test_legacy_v2_compiler",
    "test_processed_reclaim",
    "test_reset17b_tokens_counters",
    "test_reset18_launch_coverage",
    "test_reset45_alpha_decks",
    "test_site_cards",
    "test_validate_content",
    "test_vocabulary_drift",
)

BALANCE_PY_MODULES = (
    "test_balance_diff",
    "test_balance_gate",
    "test_balance_stats",
    "test_deck_space",
)

VISUAL_STEPS = ("visual_tokens", "asset_build", "asset_lint")
ASSET_TEST_MODULES = (
    "test_asset_build",
    "test_asset_lint",
    "test_asset_new",
)
VISUAL_TEST_MODULES = (*ASSET_TEST_MODULES, "test_visual_fonts", "test_visual_tokens")
VISUAL_TOKEN_FILES = frozenset(
    {
        "data/visual/style/palette.json",
        "data/visual/style/typography.json",
        "site/assets/tokens.css",
    }
)
VISUAL_TOOL_MAP: dict[str, dict[str, object]] = {
    "build_visual_tokens.py": {
        "content_steps": ("visual_tokens",),
        "python_modules": ("test_visual_tokens",),
    },
    "asset_build.py": {
        "content_steps": ("asset_build", "asset_lint"),
        "python_modules": ASSET_TEST_MODULES,
    },
    "asset_lint.py": {
        "content_steps": ("asset_build", "asset_lint"),
        "python_modules": ASSET_TEST_MODULES,
    },
    "asset_new.py": {
        "content_steps": ("asset_build", "asset_lint"),
        "python_modules": ASSET_TEST_MODULES,
    },
    "asset_review.py": {
        "content_steps": ("asset_build", "asset_lint"),
        "python_modules": ASSET_TEST_MODULES,
    },
    "visual_common.py": {
        "content_steps": ("asset_build", "asset_lint"),
        "python_modules": VISUAL_TEST_MODULES,
    },
    "fetch_fonts.py": {
        "content_steps": ("asset_build", "asset_lint"),
        "python_modules": ("test_visual_fonts",),
    },
}

CONTENT_SOURCE_PY_MODULES = (
    "test_build_manifest",
    "test_card_cost",
    "test_color_constraints",
    "test_content_compile",
    "test_content_lint",
    "test_keyword_templates",
    "test_processed_reclaim",
    "test_reset17b_tokens_counters",
    "test_reset45_alpha_decks",
    "test_site_cards",
    "test_validate_content",
)

CONTENT_TOOL_TEST_MAP: dict[str, tuple[str, ...]] = {
    "content_compile.py": (
        "test_content_compile",
        "test_content_lint",
        "test_card_new",
        "test_keyword_templates",
        "test_validate_content",
        "test_color_constraints",
    ),
    "content_lint.py": (
        "test_content_lint",
        "test_content_compile",
        "test_card_new",
        "test_color_constraints",
    ),
    "validate_content.py": (
        "test_validate_content",
        "test_content_contracts",
        "test_reset17b_tokens_counters",
        "test_reset45_alpha_decks",
        "test_color_constraints",
        "test_content_io",
    ),
    "build_manifest.py": (
        "test_build_manifest",
        "test_content_compile",
        "test_validate_content",
        "test_reset45_alpha_decks",
    ),
    "card_cost.py": (
        "test_card_cost",
        "test_keyword_templates",
        "test_content_compile",
    ),
    "build_site_cards.py": ("test_site_cards",),
    "card_new.py": ("test_card_new",),
    "legacy_v2_compiler.py": ("test_legacy_v2_compiler",),
    "vocabulary_registry.py": (
        "test_vocabulary_drift",
        "test_event_aliases",
        "test_content_contracts",
        "test_content_lint",
    ),
    "content_io.py": ("test_content_io", "test_content_compile", "test_validate_content"),
    "balance_gate.py": ("test_balance_gate",),
    "balance_stats.py": ("test_balance_stats",),
    "balance_diff.py": ("test_balance_diff",),
    "deck_space.py": ("test_deck_space",),
}

CONTENT_TOOL_FILES = frozenset(CONTENT_TOOL_TEST_MAP) - {
    "balance_gate.py",
    "balance_stats.py",
    "balance_diff.py",
    "deck_space.py",
    "build_site_cards.py",
}

TOOL_GD_SCRIPT_MAP: dict[str, dict[str, object]] = {
    "scenario_probe.gd": {
        "godot_files": (
            "tests/unit/sim/scenario_probe_test.gd",
            "tests/unit/core/scenario_probe_mechanics_test.gd",
            "tests/unit/core/alpha_dev_probe_test.gd",
        ),
    },
    "alpha_smoke.gd": {
        "godot_files": ("tests/unit/sim/alpha_smoke_test.gd",),
    },
    "slice_smoke.gd": {
        "godot_files": ("tests/unit/sim/slice_smoke_test.gd",),
    },
    "ci_smoke.gd": {"godot_smoke": True},
    "balance_report.gd": {
        "godot_files": ("tests/unit/sim/balance_suite_test.gd",),
        "python_modules": BALANCE_PY_MODULES,
    },
    "deck_space.gd": {
        "godot_files": ("tests/unit/sim/deck_space_reset_test.gd",),
        "python_modules": ("test_deck_space",),
    },
    "run_sim.gd": {
        "godot_files": ("tests/unit/sim/match_runner_test.gd", "tests/unit/sim/batch_runner_test.gd"),
    },
    "run_match.gd": {
        "godot_files": ("tests/unit/sim/match_runner_test.gd",),
    },
    "mechanic_lab.gd": {
        "godot_files": ("tests/unit/sim/mechanic_lab_test.gd",),
    },
    "play_vs_ai.gd": {
        "godot_smoke": True,
    },
}

FORCE_FULL_PATHS = frozenset(
    {
        "project.godot",
        ".gdformatrc",
        ".gdlintrc",
        "tools/ci.py",
        "tools/test_select.py",
        "tools/requirements-dev.txt",
    }
)

FORCE_FULL_PREFIXES = (
    ".github/",
    "tests/framework/",
)

PROBE_GODOT_FILES = (
    "tests/unit/sim/scenario_probe_test.gd",
    "tests/unit/core/scenario_probe_mechanics_test.gd",
    "tests/unit/core/alpha_dev_probe_test.gd",
)


def normalize_path(path: str) -> str:
    normalized = str(path).strip().replace("\\", "/")
    while normalized.startswith("./"):
        normalized = normalized[2:]
    return normalized


def _module_name(stem: str) -> str:
    return f"tools.tests.{stem}"


def _test_stem(test_filename: str) -> str:
    name = Path(test_filename).name
    if name.startswith("test_") and name.endswith(".py"):
        return name[:-3]
    return name


def _is_docs_path(path: str) -> bool:
    if path.endswith(".md") and "/" not in path:
        return True
    return path.startswith("docs/") and path.endswith(".md")


def _add_godot_dir(selection: dict, repo_root: Path, rel_dir: str) -> None:
    directory = repo_root / rel_dir
    if directory.is_dir():
        selection["godot_dirs"].add(f"res://{rel_dir}")


def _add_content_all(selection: dict) -> None:
    selection["content_steps"].update(CONTENT_STEPS)


def _add_python(selection: dict, stems: Iterable[str]) -> None:
    for stem in stems:
        name = stem if stem.startswith("test_") else f"test_{stem}"
        selection["python_modules"].add(_module_name(name))


def _add_godot_file(selection: dict, rel_path: str) -> None:
    selection["godot_files"].add(f"res://{rel_path}")


def _scan_unknown_reason(selection: dict, path: str) -> None:
    selection["full"] = True
    selection["full_reasons"].append(f"unknown path: {path}")


def _classify_source_gd(selection: dict, path: str, repo_root: Path) -> bool:
    if not path.startswith("src/"):
        return False
    _add_python(selection, ("test_vocabulary_drift",))
    selection["format_files"].add(path)
    if path.startswith("src/core/"):
        _add_godot_dir(selection, repo_root, "tests/unit/core")
        _add_godot_dir(selection, repo_root, "tests/unit/architecture")
        for probe in PROBE_GODOT_FILES:
            _add_godot_file(selection, probe)
        selection["godot_smoke"] = True
        return True
    if path.startswith("src/content/"):
        _add_content_all(selection)
        _add_python(selection, CONTENT_PY_MODULES)
        _add_godot_dir(selection, repo_root, "tests/unit/core")
        _add_godot_dir(selection, repo_root, "tests/unit/architecture")
        for probe in PROBE_GODOT_FILES:
            _add_godot_file(selection, probe)
        selection["godot_smoke"] = True
        return True
    if path.startswith("src/ai/"):
        _add_godot_dir(selection, repo_root, "tests/unit/ai")
        _add_godot_file(selection, "tests/unit/sim/slice_smoke_test.gd")
        return True
    if path.startswith("src/sim/"):
        _add_godot_dir(selection, repo_root, "tests/unit/sim")
        _add_python(selection, BALANCE_PY_MODULES)
        if "mechanic" in Path(path).name:
            _add_python(selection, ("test_mechanic_lab",))
        return True
    if path.startswith("src/ui/"):
        _add_godot_dir(selection, repo_root, "tests/unit/ui")
        _add_godot_file(selection, "tests/unit/sim/slice_smoke_test.gd")
        selection["godot_smoke"] = True
        if path == "src/ui/ui_tokens.gd":
            selection["content_steps"].add("visual_tokens")
            _add_python(selection, ("test_visual_tokens",))
        return True
    return False


def select(changed_paths: Iterable[str], repo_root: Path = REPO_ROOT) -> dict:
    """Return a deterministic selection dictionary for ``changed_paths``."""
    changed = sorted({normalize_path(path) for path in changed_paths if normalize_path(path)})
    selection: dict = {
        "changed": changed,
        "full": False,
        "full_reasons": [],
        "docs_only": False,
        "archived_only": False,
        "no_code": False,
        "content_steps": set(),
        "python_modules": set(),
        "py_compile_files": set(),
        "godot_dirs": set(),
        "godot_files": set(),
        "godot_smoke": False,
        "format_files": set(),
        "deep_only": False,
    }
    if not changed:
        selection["docs_only"] = True
        selection["no_code"] = True
        return _finalize(selection)

    non_docs = [path for path in changed if not _is_docs_path(path)]
    if not non_docs:
        selection["docs_only"] = True
        selection["no_code"] = True
        return _finalize(selection)

    archived_only = True
    for raw_path in non_docs:
        path = raw_path
        if path.endswith(".gd") and not path.startswith("tests/archive/") and not path.startswith("archive/"):
            selection["format_files"].add(path)
        if path in FORCE_FULL_PATHS or any(
            path == prefix.rstrip("/") or path.startswith(prefix) for prefix in FORCE_FULL_PREFIXES
        ):
            selection["full"] = True
            selection["full_reasons"].append(f"full-gate path: {path}")
            continue
        if path.startswith("docs/") and path.endswith(".md"):
            continue
        if path.startswith("archive/"):
            continue
        archived_only = False
        if path.startswith("tests/archive/"):
            archived_only = True
            continue
        if path.startswith("tests/deep/"):
            selection["deep_only"] = True
            continue
        if path.startswith("tests/fixtures/runner/"):
            _add_godot_dir(selection, repo_root, "tests/unit/framework")
            _add_godot_dir(selection, repo_root, "tests/integration/framework")
            continue
        if path.startswith("tests/fixtures/"):
            _scan_unknown_reason(selection, path)
            continue
        if path.startswith("tests/"):
            rel = path[len("tests/") :]
            parts = rel.split("/")
            if len(parts) >= 2 and parts[0] in ("unit", "integration", "regression", "e2e"):
                area_dir = f"tests/{parts[0]}/{parts[1]}"
                if path.endswith("_test.gd"):
                    _add_godot_file(selection, path)
                else:
                    _add_godot_dir(selection, repo_root, area_dir)
                continue
            _scan_unknown_reason(selection, path)
            continue
        if path.startswith("src/"):
            if path.endswith(".gd") and _classify_source_gd(selection, path, repo_root):
                continue
            _scan_unknown_reason(selection, path)
            continue
        if path.startswith("scenes/"):
            _add_godot_dir(selection, repo_root, "tests/unit/ui")
            _add_godot_file(selection, "tests/unit/sim/slice_smoke_test.gd")
            selection["godot_smoke"] = True
            continue
        if path.startswith("data/generations/gen-01/source/"):
            _add_content_all(selection)
            _add_python(selection, CONTENT_SOURCE_PY_MODULES)
            _add_godot_dir(selection, repo_root, "tests/unit/core")
            _add_godot_dir(selection, repo_root, "tests/unit/architecture")
            _add_godot_file(selection, "tests/unit/sim/scenario_probe_test.gd")
            continue
        if path.startswith("data/generations/gen-01/compiled/") or (
            path.startswith("data/generations/gen-01/") and path.endswith(".json")
        ):
            _add_content_all(selection)
            _add_python(
                selection,
                (
                    "test_content_compile",
                    "test_content_contracts",
                    "test_content_io",
                    "test_reset18_launch_coverage",
                    "test_reset45_alpha_decks",
                    "test_validate_content",
                    "test_build_manifest",
                    "test_card_cost",
                    "test_site_cards",
                    "test_reset17b_tokens_counters",
                ),
            )
            _add_godot_dir(selection, repo_root, "tests/unit/core")
            _add_godot_file(selection, "tests/unit/sim/scenario_probe_test.gd")
            _add_godot_file(selection, "tests/unit/sim/deck_space_reset_test.gd")
            continue
        if path.startswith("data/decks/") or path.startswith("data/formats/"):
            _add_content_all(selection)
            _add_python(
                selection,
                (
                    "test_reset45_alpha_decks",
                    "test_validate_content",
                    "test_build_manifest",
                    "test_card_cost",
                    "test_site_cards",
                    "test_deck_space",
                ),
            )
            _add_godot_dir(selection, repo_root, "tests/unit/core")
            _add_godot_file(selection, "tests/unit/sim/deck_space_reset_test.gd")
            continue
        if path.startswith("data/lab/"):
            selection["content_steps"].add("mechanic_lab")
            _add_python(selection, ("test_mechanic_lab",))
            _add_godot_file(selection, "tests/unit/sim/mechanic_lab_test.gd")
            continue
        if path in VISUAL_TOKEN_FILES:
            selection["content_steps"].add("visual_tokens")
            _add_python(selection, ("test_visual_tokens",))
            continue
        if path.startswith("data/schemas/visual/") or path.startswith("data/visual/"):
            selection["content_steps"].update(("asset_build", "asset_lint"))
            _add_python(selection, ASSET_TEST_MODULES)
            continue
        if path.startswith("assets/") or path.startswith("site/assets/"):
            selection["content_steps"].update(("asset_build", "asset_lint"))
            _add_python(selection, ("test_visual_fonts",))
            continue
        if path in (
            "data/content/effect-vocabulary.json",
            "data/sim/card-cost-model.json",
        ) or path.startswith("data/schemas/"):
            _add_content_all(selection)
            if path.startswith("data/schemas/"):
                selection["content_steps"].add("mechanic_lab")
            _add_python(selection, CONTENT_PY_MODULES)
            if path.startswith("data/schemas/"):
                _add_python(selection, ("test_mechanic_lab",))
            _add_godot_dir(selection, repo_root, "tests/unit/core")
            _add_godot_dir(selection, repo_root, "tests/unit/architecture")
            for probe in PROBE_GODOT_FILES:
                _add_godot_file(selection, probe)
            selection["godot_smoke"] = True
            continue
        if path.startswith("data/sim/"):
            _add_python(selection, (*BALANCE_PY_MODULES, "test_card_cost"))
            continue
        if path.startswith("site/"):
            selection["content_steps"].add("site")
            _add_python(selection, ("test_site_cards",))
            continue
        if path.startswith("tools/tests/"):
            name = Path(path).name
            if name.endswith(".py") and name.startswith("test_"):
                _add_python(selection, (_test_stem(name),))
                selection["py_compile_files"].add(path)
            elif name == "visual_test_support.py":
                _add_python(selection, VISUAL_TEST_MODULES)
                selection["py_compile_files"].add(path)
            elif name.endswith(".py"):
                _add_python(selection, CONTENT_PY_MODULES)
                selection["py_compile_files"].add(path)
            else:
                _scan_unknown_reason(selection, path)
            continue
        if path.startswith("tools/") and "/" not in path[len("tools/") :]:
            name = path[len("tools/") :]
            if name.endswith(".py"):
                selection["py_compile_files"].add(path)
                if name == "mechanic_lab.py":
                    selection["content_steps"].add("mechanic_lab")
                    _add_python(selection, ("test_mechanic_lab",))
                    continue
                visual_mapping = VISUAL_TOOL_MAP.get(name)
                if visual_mapping is not None:
                    selection["content_steps"].update(visual_mapping.get("content_steps", ()))
                    _add_python(selection, visual_mapping.get("python_modules", ()))
                    continue
                test_stems = CONTENT_TOOL_TEST_MAP.get(name)
                if test_stems is None:
                    _scan_unknown_reason(selection, path)
                    continue
                _add_python(selection, test_stems)
                if name in CONTENT_TOOL_FILES:
                    _add_content_all(selection)
                elif name == "build_site_cards.py":
                    selection["content_steps"].add("site")
                continue
            if name.endswith(".gd"):
                mapping = TOOL_GD_SCRIPT_MAP.get(name)
                if mapping is None:
                    _scan_unknown_reason(selection, path)
                    continue
                for godot_file in mapping.get("godot_files", ()):
                    _add_godot_file(selection, str(godot_file))
                for module in mapping.get("python_modules", ()):
                    _add_python(selection, (str(module),))
                if bool(mapping.get("godot_smoke", False)):
                    selection["godot_smoke"] = True
                continue
            _scan_unknown_reason(selection, path)
            continue
        _scan_unknown_reason(selection, path)

    selection["archived_only"] = archived_only
    selection["no_code"] = archived_only or bool(selection["deep_only"])
    return _finalize(selection)


def _finalize(selection: dict) -> dict:
    for key in (
        "content_steps",
        "python_modules",
        "py_compile_files",
        "godot_dirs",
        "godot_files",
        "format_files",
    ):
        selection[key] = sorted(selection[key])
    selection["full_reasons"] = sorted(set(selection["full_reasons"]))
    if selection["full"]:
        selection["no_code"] = False
    return selection


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Select local checks for changed paths.")
    parser.add_argument("paths", nargs="*", help="Changed repository-relative paths.")
    parser.add_argument(
        "--files",
        nargs="+",
        action="extend",
        default=[],
        help="Changed repository-relative paths (comma-separated values are split).",
    )
    args = parser.parse_args(argv)
    raw = list(args.paths)
    for item in args.files:
        raw.extend(part for part in str(item).split(",") if part)
    result = select(raw)
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
