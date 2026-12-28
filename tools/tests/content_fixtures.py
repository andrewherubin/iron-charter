"""Shared fixture builders for YAML content compiler/lint/scaffolder tests.

Two repo shapes are available:

- ``copy_tiny_content_repo``: schemas, registry, cost model, set.yaml, all
  launch keyword definitions, both token profiles, and two representative
  cards (``gov_u_tax_assessor`` and ``ind_i_assembly_jig``). Rule tests use
  this small pool so each compile/lint pass costs a fraction of the full pool.
- ``copy_minimal_repo``: the complete 65-card live source tree copied into a
  temporary directory. Tests that assert full-pool shape/counts use this.
"""

from __future__ import annotations

import shutil
from pathlib import Path
from typing import Any

import content_compile

REPO_ROOT = Path(__file__).resolve().parents[2]

TINY_CARD_PATHS = (
    "government/gov_u_tax_assessor.yaml",
    "industry/ind_i_assembly_jig.yaml",
)
TINY_TOKEN_FILES = ("citizen_token.yaml", "conscript_token.yaml")
TINY_KEYWORDS = ("muster", "assess", "fallback")
ALL_KEYWORDS = (
    "muster",
    "assess",
    "warrant",
    "command",
    "vigil",
    "breakthrough",
    "mobilize",
    "assemble",
    "refit",
    "collect",
    "buyout",
    "extort",
    "fallback",
)


def copy_base_config(destination: Path) -> None:
    """Copy schemas, the effect-vocabulary registry, and the cost model."""
    shutil.copytree(REPO_ROOT / "data" / "schemas", destination / "data" / "schemas")
    (destination / "data" / "content").mkdir(parents=True, exist_ok=True)
    shutil.copy2(
        REPO_ROOT / "data" / "content" / "effect-vocabulary.json",
        destination / "data" / "content" / "effect-vocabulary.json",
    )
    (destination / "data" / "sim").mkdir(parents=True, exist_ok=True)
    shutil.copy2(
        REPO_ROOT / "data" / "sim" / "card-cost-model.json",
        destination / "data" / "sim" / "card-cost-model.json",
    )


def copy_minimal_repo(destination: Path) -> Path:
    """Copy the minimal repository tree required to compile/lint the full YAML source."""
    copy_base_config(destination)
    source_root = REPO_ROOT / "data" / "generations" / "gen-01" / "source"
    source_copy = destination / "data" / "generations" / "gen-01" / "source"
    shutil.copytree(source_root, source_copy)
    # Isolate fixture suites from the repository's authored deck presets: tests
    # that want decks write their own into the temporary source tree.
    decks_dir = source_copy / "decks"
    for deck_path in sorted(decks_dir.glob("*.yaml")):
        deck_path.unlink()
    return destination


def copy_tiny_content_repo(
    destination: Path, *, keywords: tuple[str, ...] = TINY_KEYWORDS
) -> Path:
    """Copy a small but complete YAML source tree for fast rule tests."""
    copy_base_config(destination)
    repo_source = REPO_ROOT / "data" / "generations" / "gen-01" / "source"
    tiny_source = destination / "data" / "generations" / "gen-01" / "source"
    tiny_source.mkdir(parents=True, exist_ok=True)
    shutil.copy2(repo_source / "set.yaml", tiny_source / "set.yaml")
    keywords_dir = tiny_source / "keywords"
    keywords_dir.mkdir(parents=True, exist_ok=True)
    for keyword_id in keywords:
        shutil.copy2(
            repo_source / "keywords" / f"{keyword_id}.yaml",
            keywords_dir / f"{keyword_id}.yaml",
        )
    tokens_dir = tiny_source / "tokens"
    tokens_dir.mkdir(parents=True, exist_ok=True)
    for token_file in TINY_TOKEN_FILES:
        shutil.copy2(repo_source / "tokens" / token_file, tokens_dir / token_file)
    cards_dir = tiny_source / "cards"
    for rel_path in TINY_CARD_PATHS:
        destination_file = cards_dir / rel_path
        destination_file.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(repo_source / "cards" / rel_path, destination_file)
    return destination


def write_source_text(root: Path, rel_in_source: str, text: str) -> Path:
    path = content_compile.source_dir(root) / rel_in_source
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")
    return path


def write_source_yaml(root: Path, rel_in_source: str, value: Any) -> Path:
    return write_source_text(root, rel_in_source, content_compile.dump_yaml_text(value))


def sample_unit(
    definition_id: str, *, faction: str = "military", name: str = "Test Unit", **extra: Any
) -> dict[str, Any]:
    value: dict[str, Any] = {
        "id": definition_id,
        "name": name,
        "set": "core",
        "status": "experimental",
        "faction": faction,
        "type": "unit",
        "tier": "tier_1",
        "stats": {"power": 1, "toughness": 1},
        "design": {"intent": "Test fixture card.", "source_decision": "test"},
    }
    value.update(extra)
    return value
