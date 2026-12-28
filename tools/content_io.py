#!/usr/bin/env python3
"""Shared deterministic loader for split card content files.

Card definitions live in ``data/generations/<id>/cards/*.json``. Every
consumer loads them in the same stable order: file names sorted ascending,
then the entries in each file's array order. Duplicate card ids across files
(or within one file) are rejected with both source locations in the error.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any


class CardContentError(ValueError):
    """Raised when card content cannot be loaded or violates id uniqueness."""


def card_files(generation_dir: Path) -> list[Path]:
    """Return ``cards/*.json`` paths in sorted filename order."""
    cards_dir = Path(generation_dir) / "cards"
    if not cards_dir.is_dir():
        return []
    return sorted(
        (path for path in cards_dir.glob("*.json") if path.is_file()),
        key=lambda path: path.name,
    )


def load_card_groups(
    generation_dir: Path,
    *,
    errors: list[str] | None = None,
) -> list[tuple[Path, list[dict[str, Any]]]]:
    """Load card files in deterministic order as ``(path, cards)`` pairs.

    With ``errors is None`` malformed files/entries and duplicate card ids
    raise :class:`CardContentError` with path and id context. When an ``errors``
    list is supplied, diagnostics are appended and invalid/duplicate entries
    are skipped so validation can continue collecting all problems.
    """
    groups: list[tuple[Path, list[dict[str, Any]]]] = []
    seen: dict[str, tuple[Path, int]] = {}
    for path in card_files(generation_dir):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except OSError as exc:
            message = f"{path}: could not read card file: {exc}"
            if errors is None:
                raise CardContentError(message) from exc
            errors.append(message)
            continue
        except json.JSONDecodeError as exc:
            message = (
                f"{path}: invalid JSON: {exc.msg} (line {exc.lineno}, column {exc.colno})"
            )
            if errors is None:
                raise CardContentError(message) from exc
            errors.append(message)
            continue
        if not isinstance(data, list):
            message = f"{path}: card file root must be a JSON array"
            if errors is None:
                raise CardContentError(message)
            errors.append(message)
            continue
        accepted: list[dict[str, Any]] = []
        for index, item in enumerate(data):
            if not isinstance(item, dict):
                message = f"{path}[{index}]: card entry must be an object"
                if errors is None:
                    raise CardContentError(message)
                errors.append(message)
                continue
            card_id = item.get("id")
            if not isinstance(card_id, str) or not card_id:
                message = f"{path}[{index}]: card entry is missing a non-empty string 'id'"
                if errors is None:
                    raise CardContentError(message)
                errors.append(message)
                continue
            if card_id in seen:
                first_path, first_index = seen[card_id]
                message = (
                    f"{path}[{index}]: duplicate card id '{card_id}' "
                    f"(already defined in {first_path}[{first_index}])"
                )
                if errors is None:
                    raise CardContentError(message)
                errors.append(message)
                continue
            seen[card_id] = (path, index)
            accepted.append(item)
        groups.append((path, accepted))
    return groups


def load_cards(
    generation_dir: Path,
    *,
    errors: list[str] | None = None,
) -> list[dict[str, Any]]:
    """Load all cards across ``cards/*.json`` in stable sorted-file order."""
    return [
        card
        for _path, cards in load_card_groups(generation_dir, errors=errors)
        for card in cards
    ]


def dumps_canonical(value: Any) -> str:
    """Return repository-canonical JSON text (2-space indent, LF newline)."""
    return json.dumps(value, indent=2, ensure_ascii=False) + "\n"


def write_json(path: Path, value: Any) -> None:
    """Write content JSON using the repository's canonical formatting."""
    path.write_text(dumps_canonical(value), encoding="utf-8", newline="\n")
