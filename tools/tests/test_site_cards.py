"""Tests for the generated GitHub Pages card list (manifest-driven contracts).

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

import build_manifest  # noqa: E402
import build_site_cards  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
GENERATION_DIR = REPO_ROOT / "data" / "generations" / "gen-01"


class SiteCardsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.manifest = json.loads((GENERATION_DIR / "manifest.json").read_text(encoding="utf-8"))
        cls.output = (REPO_ROOT / "site" / "cards.html").read_text(encoding="utf-8")

    def test_generated_card_list_is_current(self) -> None:
        self.assertEqual(self.output, build_site_cards.render_site(REPO_ROOT))

    def test_card_list_includes_every_manifest_content_item(self) -> None:
        entries = self.manifest["entries"]
        for kind in ("cards", "leaders", "doctrines", "keywords", "tiers"):
            for item in entries[kind]:
                self.assertIn(
                    html.escape(str(item["name"])),
                    self.output,
                    f"missing {kind[:-1]} {item['id']} ({item['name']})",
                )
        for faction in entries["factions"]:
            self.assertIn(
                html.escape(str(faction["name"])),
                self.output,
                f"missing faction {faction['id']}",
            )
        for deck in entries["decks"]:
            self.assertIn(
                html.escape(str(deck["name"])),
                self.output,
                f"missing deck {deck['id']} ({deck['name']})",
            )

    def test_card_list_counts_match_manifest(self) -> None:
        counts = self.manifest["counts"]
        self.assertEqual(self.output.count('data-kind="card"'), counts["cards"])
        self.assertEqual(self.output.count('data-kind="leader"'), counts["leaders"])
        self.assertEqual(self.output.count('data-kind="doctrine"'), counts["doctrines"])
        self.assertIn(f'data-count-for="card">{counts["cards"]}<', self.output)
        self.assertIn(f'data-count-for="leader">{counts["leaders"]}<', self.output)
        self.assertIn(f'data-count-for="doctrine">{counts["doctrines"]}<', self.output)
        self.assertIn(f"<strong>{counts['keywords']}</strong><span>Keywords</span>", self.output)
        self.assertEqual(self.output.count('<article class="deck-card '), counts["decks"])
        self.assertIn(f"Showing all {counts['cards']} cards", self.output)
        self.assertIn("Tiers", self.output)

    def test_main_page_links_to_card_list(self) -> None:
        index = (REPO_ROOT / "site" / "index.html").read_text(encoding="utf-8")
        self.assertIn('href="cards.html"', index)
        self.assertIn("Browse All Cards", index)
        self.assertIn('href="index.html"', self.output)

    def test_generation_is_deterministic(self) -> None:
        first = build_site_cards.render_site(REPO_ROOT)
        second = build_site_cards.render_site(REPO_ROOT)
        self.assertEqual(first, second)
        self.assertEqual(build_manifest.build_manifest(REPO_ROOT)["generation"], "gen-01")


if __name__ == "__main__":
    unittest.main()
