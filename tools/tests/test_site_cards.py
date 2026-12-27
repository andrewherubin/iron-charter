"""Tests for the generated GitHub Pages card list.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import html
import json
import sys
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_site_cards  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


class SiteCardsTests(unittest.TestCase):
    def test_generated_card_list_is_current(self) -> None:
        current = (REPO_ROOT / "site" / "cards.html").read_text(encoding="utf-8")
        self.assertEqual(current, build_site_cards.render_site(REPO_ROOT))

    def test_card_list_includes_every_content_item(self) -> None:
        output = (REPO_ROOT / "site" / "cards.html").read_text(encoding="utf-8")
        generation_dir = REPO_ROOT / "data" / "generations" / "gen-01"
        cards = json.loads((generation_dir / "cards" / "cards.json").read_text(encoding="utf-8"))
        leaders = json.loads((generation_dir / "leaders.json").read_text(encoding="utf-8"))
        doctrines = json.loads((generation_dir / "doctrines.json").read_text(encoding="utf-8"))
        keywords = json.loads((generation_dir / "keywords.json").read_text(encoding="utf-8"))
        tiers = json.loads((generation_dir / "tiers.json").read_text(encoding="utf-8"))
        for item in [*cards, *leaders, *doctrines, *keywords]:
            self.assertIn(html.escape(str(item["name"])), output, f"missing {item['id']}")
        self.assertEqual(output.count('data-kind="card"'), len(cards))
        self.assertEqual(output.count('data-kind="leader"'), len(leaders))
        self.assertEqual(output.count('data-kind="doctrine"'), len(doctrines))
        self.assertIn("Starter Decks", output)
        self.assertIn("Overclock", output)
        self.assertIn("Tiers", output)
        for tier in tiers:
            self.assertIn(html.escape(str(tier["name"])), output)
        self.assertIn("Rolling Overtime", output)
        self.assertIn("State of Emergency", output)

    def test_main_page_links_to_card_list(self) -> None:
        index = (REPO_ROOT / "site" / "index.html").read_text(encoding="utf-8")
        self.assertIn('href="cards.html"', index)
        self.assertIn("Browse All Cards", index)
        cards_page = (REPO_ROOT / "site" / "cards.html").read_text(encoding="utf-8")
        self.assertIn('href="index.html"', cards_page)

    def test_generation_is_deterministic(self) -> None:
        first = build_site_cards.render_site(REPO_ROOT)
        second = build_site_cards.render_site(REPO_ROOT)
        self.assertEqual(first, second)


if __name__ == "__main__":
    unittest.main()
