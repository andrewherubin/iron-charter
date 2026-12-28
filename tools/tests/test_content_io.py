"""Tests for the shared deterministic split-card loader.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import content_io  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
GENERATION_DIR = REPO_ROOT / "data" / "generations" / "gen-01"


def _card(card_id: str) -> dict[str, object]:
    return {"schema_version": 1, "id": card_id, "name": card_id}


class ContentIOTests(unittest.TestCase):
    def _make_generation(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir = tempfile.TemporaryDirectory()
        generation_dir = Path(temp_dir.name) / "gen-01"
        (generation_dir / "cards").mkdir(parents=True)
        return temp_dir, generation_dir

    def _write(self, path: Path, value: object) -> None:
        path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")

    def test_load_cards_uses_sorted_filenames_then_file_order(self) -> None:
        temp_dir, generation_dir = self._make_generation()
        try:
            cards_dir = generation_dir / "cards"
            self._write(cards_dir / "zeta.json", [_card("z_first"), _card("z_second")])
            self._write(cards_dir / "alpha.json", [_card("a_first")])
            self.assertEqual(
                [card["id"] for card in content_io.load_cards(generation_dir)],
                ["a_first", "z_first", "z_second"],
            )
            groups = content_io.load_card_groups(generation_dir)
            self.assertEqual(
                [path.name for path, _cards in groups],
                ["alpha.json", "zeta.json"],
            )
        finally:
            temp_dir.cleanup()

    def test_duplicate_ids_across_files_are_rejected_with_both_paths(self) -> None:
        temp_dir, generation_dir = self._make_generation()
        try:
            cards_dir = generation_dir / "cards"
            self._write(cards_dir / "alpha.json", [_card("dup_card")])
            self._write(cards_dir / "beta.json", [_card("dup_card")])
            with self.assertRaises(content_io.CardContentError) as caught:
                content_io.load_cards(generation_dir)
            message = str(caught.exception)
            self.assertIn("dup_card", message)
            self.assertIn("alpha.json", message)
            self.assertIn("beta.json", message)

            errors: list[str] = []
            cards = content_io.load_cards(generation_dir, errors=errors)
            self.assertEqual([card["id"] for card in cards], ["dup_card"])
            self.assertEqual(len(errors), 1)
            self.assertIn("duplicate card id 'dup_card'", errors[0])
        finally:
            temp_dir.cleanup()

    def test_duplicate_ids_in_same_file_are_rejected(self) -> None:
        temp_dir, generation_dir = self._make_generation()
        try:
            self._write(
                generation_dir / "cards" / "industry.json",
                [_card("dup_card"), _card("dup_card")],
            )
            with self.assertRaises(content_io.CardContentError) as caught:
                content_io.load_cards(generation_dir)
            self.assertIn("duplicate card id 'dup_card'", str(caught.exception))
        finally:
            temp_dir.cleanup()

    def test_malformed_card_files_are_rejected(self) -> None:
        temp_dir, generation_dir = self._make_generation()
        try:
            cards_dir = generation_dir / "cards"
            cases = [
                ("not_array.json", {"id": "x"}, "must be a JSON array"),
                ("not_object.json", ["x"], "must be an object"),
                ("missing_id.json", [{"name": "No id"}], "missing a non-empty string 'id'"),
            ]
            for file_name, payload, expected in cases:
                with self.subTest(file=file_name):
                    for existing in cards_dir.glob("*.json"):
                        existing.unlink()
                    self._write(cards_dir / file_name, payload)
                    with self.assertRaises(content_io.CardContentError) as caught:
                        content_io.load_cards(generation_dir)
                    message = str(caught.exception)
                    self.assertIn(file_name, message)
                    self.assertIn(expected, message)
        finally:
            temp_dir.cleanup()

    def test_missing_cards_directory_loads_empty(self) -> None:
        temp_dir, generation_dir = self._make_generation()
        try:
            (generation_dir / "cards").rmdir()
            self.assertEqual(content_io.load_cards(generation_dir), [])
        finally:
            temp_dir.cleanup()

    def test_repository_cards_use_per_faction_files_and_match_manifest(self) -> None:
        manifest = json.loads((GENERATION_DIR / "manifest.json").read_text(encoding="utf-8"))
        names = [path.name for path in content_io.card_files(GENERATION_DIR)]
        for faction in manifest["entries"]["factions"]:
            self.assertIn(f"{faction['id']}.json", names)
        self.assertNotIn("cards.json", names)
        self.assertEqual(names, sorted(names))
        cards = content_io.load_cards(GENERATION_DIR)
        ids = [str(card["id"]) for card in cards]
        self.assertEqual(len(ids), manifest["counts"]["cards"])
        self.assertEqual(set(ids), {entry["id"] for entry in manifest["entries"]["cards"]})
        self.assertEqual(len(ids), len(set(ids)))


if __name__ == "__main__":
    unittest.main()
