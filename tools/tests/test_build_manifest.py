"""Deterministic tests for the generation manifest builder (RESET-07).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import io
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_manifest  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
HASH_RE = re.compile(r"^sha256:[0-9a-f]{64}$")


def _write_json(path: Path, value: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8", newline="\n")


def _card(card_id: str, faction: str, tier: str = "tier_1", **overrides: object) -> dict[str, object]:
    value: dict[str, object] = {
        "schema_version": 1,
        "id": card_id,
        "name": card_id.title(),
        "generation": "gen-01",
        "factions": [faction],
        "tier": tier,
        "type": "unit",
        "cost": {"generic": 1, "pips": {faction: 1}},
        "stats": {"power": 1, "toughness": 1},
        "rules_text": "Test rules.",
        "abilities": [],
        "tags": ["test"],
    }
    value.update(overrides)
    return value


def _mini_repo(root: Path) -> Path:
    gen = root / "data" / "generations" / "gen-01"
    _write_json(
        gen / "generation.json",
        {
            "schema_version": 1,
            "id": "gen-01",
            "name": "Mini Generation",
            "description": "Tiny fixture generation for manifest tests.",
            "factions": ["alpha", "beta"],
            "status": "draft",
            "tags": ["test"],
        },
    )
    _write_json(
        gen / "factions.json",
        [
            {"schema_version": 1, "id": "alpha", "name": "Alpha", "generation": "gen-01", "tags": ["faction"]},
            {"schema_version": 1, "id": "beta", "name": "Beta", "generation": "gen-01", "tags": ["faction"]},
        ],
    )
    _write_json(
        gen / "tiers.json",
        [
            {
                "schema_version": 1,
                "generation": "gen-01",
                "id": "tier_1",
                "name": "Line",
                "rank": 1,
                "shared_copy_limit": 20,
                "mana_worth_ratio": 1.0,
                "tags": ["tier"],
            },
            {
                "schema_version": 1,
                "generation": "gen-01",
                "id": "tier_2",
                "name": "Specialist",
                "rank": 2,
                "shared_copy_limit": 12,
                "mana_worth_ratio": 1.2,
                "tags": ["tier"],
            },
            {
                "schema_version": 1,
                "generation": "gen-01",
                "id": "leader",
                "name": "Leader",
                "rank": 3,
                "shared_copy_limit": 1,
                "mana_worth_ratio": 1.4,
                "tags": ["tier"],
            },
        ],
    )
    _write_json(
        gen / "keywords.json",
        [
            {
                "schema_version": 1,
                "id": "spark",
                "name": "Spark",
                "generation": "gen-01",
                "description": "Test keyword.",
                "cost_points_per_amount": 1.0,
                "ability_template": {
                    "kind": "triggered",
                    "trigger": "turn_started",
                    "effects": [{"op": "gain_life", "amount": 1}],
                },
                "tags": ["keyword"],
            }
        ],
    )
    _write_json(
        gen / "tokens.json",
        [
            {
                "schema_version": 1,
                "id": "alpha_token",
                "name": "Alpha Token",
                "generation": "gen-01",
                "factions": ["alpha"],
                "power": 1,
                "toughness": 1,
                "rules_text": "",
                "abilities": [],
                "tags": ["token"],
            }
        ],
    )
    _write_json(
        gen / "leaders.json",
        [
            {
                "schema_version": 1,
                "id": "alpha_leader_1",
                "name": "Alpha Leader",
                "generation": "gen-01",
                "faction": "alpha",
                "tier": "leader",
                "cost": {"generic": 0, "pips": {}},
                "stats": {"power": 1, "toughness": 1},
                "rules_text": "Leader text.",
                "abilities": [{"kind": "static", "effects": [{"op": "modify_stats", "power": 1, "toughness": 0}]}],
                "tags": ["leader"],
            }
        ],
    )
    _write_json(
        gen / "doctrines.json",
        [
            {
                "schema_version": 1,
                "id": "alpha_doctrine_1",
                "name": "Alpha Doctrine",
                "generation": "gen-01",
                "faction": "alpha",
                "rules_text": "Doctrine text.",
                "persistent_effect": {"description": "Test", "effects": [{"op": "gain_life", "amount": 1}]},
                "activated_ability": {
                    "kind": "activated",
                    "timing": "development",
                    "cost": {"generic": 0, "pips": {}},
                    "effects": [{"op": "draw_cards", "count": 1}],
                    "once_per_turn": True,
                },
                "tags": ["doctrine"],
            }
        ],
    )
    _write_json(
        gen / "cards" / "alpha.json",
        [
            _card("alpha_unit_1", "alpha"),
            _card("alpha_unit_2", "alpha", "tier_2", keywords=[{"id": "spark", "amount": 1}]),
        ],
    )
    _write_json(gen / "cards" / "beta.json", [_card("beta_unit_1", "beta")])
    _write_json(
        root / "data" / "formats" / "test_format.json",
        {
            "schema_version": 1,
            "id": "test_format",
            "name": "Test Format",
            "generation": "gen-01",
            "status": "draft",
            "deck": {
                "size": 2,
                "max_copies": 2,
                "min_primary_only": 2,
                "max_secondary_only": 0,
                "max_dual_faction": 0,
            },
            "starting_life": 24,
            "opening_hand": 5,
            "mulligan": "none",
            "first_player_skips_first_draw": True,
            "banned_cards": [],
            "tags": ["test"],
        },
    )
    _write_json(
        root / "data" / "decks" / "alpha_test.json",
        {
            "schema_version": 1,
            "name": "Alpha Test Deck",
            "generation": "gen-01",
            "format": "test_format",
            "primary_faction": "alpha",
            "secondary_faction": None,
            "leader": "alpha_leader_1",
            "doctrine": "alpha_doctrine_1",
            "cards": [{"card": "alpha_unit_1", "count": 2}],
            "tags": ["test"],
        },
    )
    return gen


class BuildManifestTests(unittest.TestCase):
    def _temp_repo(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir = tempfile.TemporaryDirectory()
        root = Path(temp_dir.name)
        _mini_repo(root)
        return temp_dir, root

    def test_build_manifest_is_deterministic_and_complete(self) -> None:
        temp_dir, root = self._temp_repo()
        try:
            first = build_manifest.build_manifest(root)
            second = build_manifest.build_manifest(root)
            self.assertEqual(first, second)
            self.assertEqual(build_manifest.render_manifest(first), build_manifest.render_manifest(second))
            self.assertEqual(first["manifest_version"], 1)
            self.assertEqual(first["schema_version"], 1)
            self.assertEqual(first["generation"], "gen-01")
            self.assertIsInstance(first["rules_version"], str)
            self.assertTrue(first["rules_version"])
            self.assertRegex(first["content_hash"], HASH_RE)
            self.assertRegex(first["content_fingerprint"], HASH_RE)
            self.assertEqual(first["active_set"]["generation"], "gen-01")
            self.assertEqual(first["active_set"]["active_statuses"], ["accepted"])

            counts = first["counts"]
            self.assertEqual(counts["cards"], 3)
            self.assertEqual(counts["leaders"], 1)
            self.assertEqual(counts["doctrines"], 1)
            self.assertEqual(counts["keywords"], 1)
            self.assertEqual(counts["tokens"], 1)
            self.assertEqual(counts["tiers"], 3)
            self.assertEqual(counts["factions"], 2)
            self.assertEqual(counts["formats"], 1)
            self.assertEqual(counts["decks"], 1)
            self.assertEqual(counts["cards_by_type"], {"directive": 0, "infrastructure": 0, "operation": 0, "unit": 3})
            self.assertEqual(counts["cards_by_tier"], {"leader": 0, "tier_1": 2, "tier_2": 1})
            self.assertEqual(counts["cards_by_faction"], {"alpha": 2, "beta": 1})
            self.assertEqual(counts["leaders_by_faction"], {"alpha": 1, "beta": 0})
            self.assertEqual(counts["doctrines_by_faction"], {"alpha": 1, "beta": 0})
            self.assertEqual(first["active_pool"]["cards"], ["alpha_unit_1", "alpha_unit_2", "beta_unit_1"])

            for kind, entries in first["entries"].items():
                ids = [entry["id"] for entry in entries]
                self.assertEqual(ids, sorted(ids), f"{kind} entries must be sorted by id")
                for entry in entries:
                    for key in ("id", "name", "kind", "factions", "tier", "status"):
                        self.assertIn(key, entry, f"{kind} entry missing {key}")

            card_entries = {entry["id"]: entry for entry in first["entries"]["cards"]}
            self.assertEqual(card_entries["alpha_unit_2"]["tier"], "tier_2")
            self.assertEqual(card_entries["alpha_unit_2"]["factions"], ["alpha"])
            self.assertEqual(card_entries["alpha_unit_2"]["keywords"], ["spark"])
            deck_entry = first["entries"]["decks"][0]
            self.assertEqual(deck_entry["id"], "alpha_test")
            self.assertEqual(deck_entry["format"], "test_format")
            self.assertEqual(deck_entry["card_count"], 2)
            self.assertEqual(deck_entry["factions"], ["alpha"])
            # Writing the manifest must not change the hashes (manifest.json is excluded).
            self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
            after_write = build_manifest.build_manifest(root)
            self.assertEqual(after_write["content_hash"], first["content_hash"])
            self.assertEqual(after_write["content_fingerprint"], first["content_fingerprint"])
        finally:
            temp_dir.cleanup()

    def test_status_override_controls_active_pool_and_counts(self) -> None:
        temp_dir, root = self._temp_repo()
        try:
            gen = root / "data" / "generations" / "gen-01"
            alpha_cards = json.loads((gen / "cards" / "alpha.json").read_text(encoding="utf-8"))
            alpha_cards[1]["status"] = "draft"
            _write_json(gen / "cards" / "alpha.json", alpha_cards)
            keywords = json.loads((gen / "keywords.json").read_text(encoding="utf-8"))
            keywords[0]["status"] = "experimental"
            _write_json(gen / "keywords.json", keywords)

            manifest = build_manifest.build_manifest(root)
            cards = {entry["id"]: entry for entry in manifest["entries"]["cards"]}
            self.assertEqual(cards["alpha_unit_1"]["status"], "accepted")
            self.assertEqual(cards["alpha_unit_2"]["status"], "draft")
            self.assertEqual(manifest["entries"]["keywords"][0]["status"], "experimental")
            self.assertEqual(manifest["active_pool"]["cards"], ["alpha_unit_1", "beta_unit_1"])
            self.assertEqual(manifest["active_pool"]["keywords"], [])
            self.assertEqual(manifest["counts"]["active_by_kind"]["cards"], 2)
            self.assertEqual(manifest["counts"]["active_by_kind"]["keywords"], 0)
            self.assertGreaterEqual(manifest["counts"]["entries_by_status"]["draft"], 2)
            # Content counts still include non-active compiled entries; only active_pool filters.
            self.assertEqual(manifest["counts"]["cards"], 3)
        finally:
            temp_dir.cleanup()

    def test_check_mode_detects_missing_stale_and_current(self) -> None:
        temp_dir, root = self._temp_repo()
        try:
            self.assertEqual(build_manifest.main(["--root", str(root), "--check"]), 1)
            self.assertFalse(build_manifest.manifest_path(root).is_file())
            self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
            self.assertTrue(build_manifest.manifest_path(root).is_file())
            self.assertEqual(build_manifest.main(["--root", str(root), "--check"]), 0)

            cards_path = root / "data" / "generations" / "gen-01" / "cards" / "alpha.json"
            cards = json.loads(cards_path.read_text(encoding="utf-8"))
            cards[0]["stats"]["power"] = 5
            _write_json(cards_path, cards)
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                self.assertEqual(build_manifest.main(["--root", str(root), "--check"]), 1)
            self.assertIn("out of date", stderr.getvalue())
            self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
            self.assertEqual(build_manifest.main(["--root", str(root), "--check"]), 0)
        finally:
            temp_dir.cleanup()

    def test_content_hash_is_byte_sensitive_and_fingerprint_is_order_independent(self) -> None:
        temp_dir, root = self._temp_repo()
        try:
            baseline = build_manifest.build_manifest(root)
            cards_path = root / "data" / "generations" / "gen-01" / "cards" / "alpha.json"
            cards = json.loads(cards_path.read_text(encoding="utf-8"))

            # Reordering the compiled array changes bytes but not canonical content.
            reordered = list(reversed(cards))
            _write_json(cards_path, reordered)
            after_reorder = build_manifest.build_manifest(root)
            self.assertNotEqual(after_reorder["content_hash"], baseline["content_hash"])
            self.assertEqual(after_reorder["content_fingerprint"], baseline["content_fingerprint"])

            # Reformatting whitespace changes raw file bytes only.
            cards_path.write_text(json.dumps(reordered, separators=(",", ":")), encoding="utf-8")
            after_whitespace = build_manifest.build_manifest(root)
            self.assertNotEqual(after_whitespace["content_hash"], after_reorder["content_hash"])
            self.assertEqual(after_whitespace["content_fingerprint"], baseline["content_fingerprint"])

            # A gameplay-relevant edit changes both hashes.
            reordered[0]["stats"]["toughness"] = 4
            _write_json(cards_path, reordered)
            after_edit = build_manifest.build_manifest(root)
            self.assertNotEqual(after_edit["content_hash"], baseline["content_hash"])
            self.assertNotEqual(after_edit["content_fingerprint"], baseline["content_fingerprint"])
        finally:
            temp_dir.cleanup()

    def test_missing_generation_and_schema_mismatch_fail_cleanly(self) -> None:
        temp_dir, root = self._temp_repo()
        try:
            with self.assertRaises(build_manifest.ManifestError):
                build_manifest.build_manifest(root, "gen-99")
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                self.assertEqual(build_manifest.main(["--root", str(root), "--generation", "gen-99"]), 1)
            self.assertIn("could not build manifest", stderr.getvalue())

            cards_path = root / "data" / "generations" / "gen-01" / "cards" / "alpha.json"
            cards = json.loads(cards_path.read_text(encoding="utf-8"))
            cards[0]["schema_version"] = 2
            _write_json(cards_path, cards)
            with self.assertRaises(build_manifest.ManifestError):
                build_manifest.build_manifest(root)
        finally:
            temp_dir.cleanup()

    def test_repository_manifest_is_current(self) -> None:
        self.assertEqual(build_manifest.main(["--root", str(REPO_ROOT), "--check"]), 0)
        manifest = json.loads(build_manifest.manifest_path(REPO_ROOT).read_text(encoding="utf-8"))
        self.assertEqual(manifest["generation"], "gen-01")
        self.assertEqual(manifest["entries"]["cards"], sorted(manifest["entries"]["cards"], key=lambda e: e["id"]))
        self.assertEqual(manifest["counts"]["cards"], len(manifest["entries"]["cards"]))


if __name__ == "__main__":
    unittest.main()
