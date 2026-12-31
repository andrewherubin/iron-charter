"""RESET-45 reset alpha deck presets contract tests.

Validates the five Reset Solo Starter decks and five Reset Standard presets
compiled under ``data/generations/gen-01/compiled/dev/decks/`` against the
reset formats, with the same deck-semantics rules as DeckValidation, plus
expected counts, Unit floors, tier ceilings, and Leader/Doctrine coverage.
"""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import validate_content  # noqa: E402
from validate_content import ContentValidator, _validate_deck_semantics  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
DEV_DIR = REPO_ROOT / "data" / "generations" / "gen-01" / "compiled" / "dev"
FACTIONS = ("commerce", "government", "industry", "military", "underworld")


def _load(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


class ResetAlphaDeckPresetTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.dev_cards: list[dict[str, Any]] = []
        for path in sorted((DEV_DIR / "cards").glob("*.json")):
            cls.dev_cards.extend(_load(path))
        cls.cards_by_id = {str(card["id"]): card for card in cls.dev_cards}
        cls.leaders = _load(DEV_DIR / "leaders.json")
        cls.doctrines = _load(DEV_DIR / "doctrines.json")
        cls.tiers = _load(DEV_DIR / "tiers.json")
        cls.factions = _load(DEV_DIR / "factions.json")
        cls.context = {
            "factions": [str(item["id"]) for item in cls.factions],
            "leaders": cls.leaders,
            "doctrines": cls.doctrines,
            "tiers": cls.tiers,
            "cards": cls.dev_cards,
        }
        cls.formats = {
            name: _load(REPO_ROOT / "data" / "formats" / f"{name}.json")
            for name in ("solo_starter", "standard")
        }
        cls.decks = {
            path.stem: _load(path)
            for path in sorted((DEV_DIR / "decks").glob("*.json"))
        }

    def test_ten_source_decks_compiled_into_dev_bundle(self) -> None:
        self.assertEqual(len(self.dev_cards), 85)
        self.assertEqual(len(self.leaders), 10)
        self.assertEqual(len(self.doctrines), 10)
        expected_ids = {
            f"{faction}_{kind}" for faction in FACTIONS for kind in ("starter", "standard")
        }
        self.assertEqual(set(self.decks), expected_ids)
        manifest = _load(REPO_ROOT / "data" / "generations" / "gen-01" / "compiled" / "manifest.json")
        self.assertEqual(manifest["counts"]["decks"], 10)
        manifest_deck_ids = {entry["id"] for entry in manifest["entries"]["decks"]}
        self.assertEqual(manifest_deck_ids, expected_ids)
        for entry in manifest["entries"]["decks"]:
            self.assertEqual(entry["status"], "accepted")
            self.assertTrue(
                (REPO_ROOT / "data" / "generations" / "gen-01" / "source" / "decks" / f"{entry['id']}.yaml").is_file()
            )
        # Cutover: accepted reset alpha is now the live runtime pool.
        self.assertEqual(len(manifest["active_pool"]["cards"]), 85)
        self.assertEqual(manifest["counts"]["active_by_kind"]["cards"], 85)
        self.assertEqual(manifest["counts"]["active_by_kind"]["leaders"], 10)
        self.assertEqual(manifest["counts"]["active_by_kind"]["doctrines"], 10)
        self.assertEqual(manifest["counts"]["active_by_kind"]["keywords"], 13)
        self.assertEqual(manifest["counts"]["active_by_kind"]["tokens"], 2)
        live_manifest = _load(REPO_ROOT / "data" / "generations" / "gen-01" / "manifest.json")
        self.assertEqual(live_manifest["schema_version"], 2)
        self.assertEqual(live_manifest["rules_version"], "0.2-reset")
        self.assertEqual(live_manifest["counts"]["cards"], 85)
        self.assertEqual(live_manifest["counts"]["formats"], 2)
        # 10 mono-faction decks + 10 coalition decks (hybrid pair decks).
        self.assertEqual(live_manifest["counts"]["decks"], 20)
        self.assertEqual(len(live_manifest["active_pool"]["cards"]), 85)
        # Live decks mirror the compiled runtime decks for the 10 source decks.
        for deck_id, deck in self.decks.items():
            live_deck = _load(REPO_ROOT / "data" / "decks" / f"{deck_id}.json")
            runtime_deck = _load(
                REPO_ROOT / "data" / "generations" / "gen-01" / "compiled" / "runtime" / "decks" / f"{deck_id}.json"
            )
            self.assertEqual(live_deck, deck)
            self.assertEqual(runtime_deck, deck)
        # Coalition decks exist as live playable decks with hybrid cards.
        coalition_files = sorted((REPO_ROOT / "data" / "decks").glob("*_coalition.json"))
        self.assertEqual(len(coalition_files), 10)
        for path in coalition_files:
            deck = _load(path)
            self.assertEqual(deck["format"], "standard")
            self.assertTrue(deck.get("secondary_faction"))
            # at least one hybrid/dual-faction card included
            has_hybrid = any(len(self.cards_by_id[e["card"]].get("factions", [])) > 1 for e in deck["cards"])
            self.assertTrue(has_hybrid, path.name)

    def test_decks_pass_schema_v1_and_reset_format_semantics(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        for deck_id, deck in self.decks.items():
            with self.subTest(deck=deck_id):
                self.assertEqual(validator.validate_schema("deck", deck), [])
                format_id = str(deck["format"])
                self.assertIn(format_id, self.formats)
                self.assertEqual(
                    _validate_deck_semantics(deck, self.formats[format_id], self.context), ""
                )

    def test_starters_are_40_card_3u_1i_1x_8_copy_recipes(self) -> None:
        for faction in FACTIONS:
            with self.subTest(faction=faction):
                deck = self.decks[f"{faction}_starter"]
                self.assertEqual(deck["format"], "solo_starter")
                self.assertEqual(deck["primary_faction"], faction)
                self.assertIsNone(deck.get("secondary_faction"))
                self.assertEqual(len(deck["cards"]), 5)
                cards = [(self.cards_by_id[entry["card"]], int(entry["count"])) for entry in deck["cards"]]
                self.assertTrue(all(count == 8 for _, count in cards))
                self.assertEqual(sum(count for _, count in cards), 40)
                self.assertTrue(all(card["tier"] == "tier_1" for card, _ in cards))
                self.assertTrue(all(card["factions"] == [faction] for card, _ in cards))
                units = [card for card, _ in cards if card["type"] == "unit"]
                infra = [card for card, _ in cards if card["type"] == "infrastructure"]
                actions = [card for card, _ in cards if card["type"] in ("directive", "operation")]
                self.assertEqual(len(units), 3)
                self.assertEqual(len(infra), 1)
                self.assertEqual(len(actions), 1)
                self.assertEqual(sum(8 for _ in units), 24)
                self.assertEqual(sum(8 for _ in infra), 8)
                self.assertEqual(sum(8 for _ in actions), 8)

    def test_standard_presets_are_40_cards_with_unit_floor_tier_ceilings_and_full_pool(self) -> None:
        for faction in FACTIONS:
            with self.subTest(faction=faction):
                deck = self.decks[f"{faction}_standard"]
                self.assertEqual(deck["format"], "standard")
                self.assertEqual(deck["primary_faction"], faction)
                self.assertIsNone(deck.get("secondary_faction"))
                self.assertEqual(len(deck["cards"]), 13)
                total = 0
                type_counts = {"unit": 0, "infrastructure": 0, "directive": 0, "operation": 0}
                tier_counts = {"tier_1": 0, "tier_2": 0, "tier_3": 0}
                seen_ids: set[str] = set()
                for entry in deck["cards"]:
                    count = int(entry["count"])
                    self.assertGreaterEqual(count, 1)
                    self.assertLessEqual(count, 4)
                    card = self.cards_by_id[str(entry["card"])]
                    self.assertEqual(card["factions"], [faction])
                    seen_ids.add(str(card["id"]))
                    total += count
                    type_counts[str(card["type"])] += count
                    tier_counts[str(card["tier"])] += count
                self.assertEqual(total, 40)
                self.assertGreaterEqual(type_counts["unit"], 24)
                self.assertGreaterEqual(type_counts["unit"], 26)
                self.assertLessEqual(type_counts["unit"], 28)
                non_units = 40 - type_counts["unit"]
                self.assertGreaterEqual(non_units, 4)
                self.assertGreaterEqual(
                    sum(1 for kind in ("infrastructure", "directive", "operation") if type_counts[kind] > 0),
                    2,
                )
                self.assertLessEqual(tier_counts["tier_1"], 24)
                self.assertLessEqual(tier_counts["tier_2"], 16)
                self.assertLessEqual(tier_counts["tier_3"], 12)
                self.assertEqual(sum(tier_counts.values()), 40)
                expected_pool = {
                    str(card["id"]) for card in self.dev_cards if card["factions"] == [faction]
                }
                self.assertEqual(len(expected_pool), 13)
                self.assertEqual(seen_ids, expected_pool)

    def test_live_debt_threshold_cards_use_cap_two_condition(self) -> None:
        for card_id in ("com_u_arrears_adjudicator", "com_x_receivership_order"):
            with self.subTest(card=card_id):
                card = self.cards_by_id[card_id]
                self.assertIn("2 or more Debt", card["rules_text"])
                self.assertNotIn("3 or more Debt", card["rules_text"])
                abilities_text = json.dumps(card["abilities"])
                self.assertIn('"counter": "debt"', abilities_text)
                self.assertIn('"n": 2', abilities_text)
                self.assertNotIn('"n": 3', abilities_text)

    def test_starter_and_standard_split_both_leaders_and_both_doctrines(self) -> None:
        for faction in FACTIONS:
            with self.subTest(faction=faction):
                starter = self.decks[f"{faction}_starter"]
                standard = self.decks[f"{faction}_standard"]
                faction_leaders = sorted(
                    str(leader["id"]) for leader in self.leaders if leader["faction"] == faction
                )
                faction_doctrines = sorted(
                    str(doctrine["id"]) for doctrine in self.doctrines if doctrine["faction"] == faction
                )
                self.assertEqual(len(faction_leaders), 2)
                self.assertEqual(len(faction_doctrines), 2)
                self.assertNotEqual(starter["leader"], standard["leader"])
                self.assertNotEqual(starter["doctrine"], standard["doctrine"])
                self.assertEqual(sorted([starter["leader"], standard["leader"]]), faction_leaders)
                self.assertEqual(sorted([starter["doctrine"], standard["doctrine"]]), faction_doctrines)


if __name__ == "__main__":
    unittest.main()
