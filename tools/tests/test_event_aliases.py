"""RESET-13 compiler alias mapping tests for canonical events."""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import content_compile  # noqa: E402
import legacy_v2_compiler  # noqa: E402
import vocabulary_registry as vr  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


class _DummyBundle:
    def __init__(self) -> None:
        self.diagnostics: list[tuple] = []

    def add(self, code: str, path: str, message: str, definition_id: str = "") -> None:
        self.diagnostics.append((code, path, message, definition_id))


class EventCompilerAliasTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.registry = vr.load_registry()

    def test_canonical_event_name_resolves_lexicon_aliases(self) -> None:
        cases = {
            "card_processed": "unit_processed",
            "card_left_processing": "processing_left",
            "this_attacks": "unit_attacks",
            "blocks": "unit_blocks",
            "this_blocks": "unit_blocks",
            "becomes_blocked": "unit_blocked",
            "enters_battlefield": "permanent_entered_battlefield",
            "ETB": "permanent_entered_battlefield",
            "combat_damage_dealt": "damage_dealt",
            "this_damage": "damage_dealt",
            "combat_damage_to_player": "damage_dealt",
            "effect_damage_to_unit": "damage_dealt",
            "tokens_created": "token_created",
            "unit_exerted": "unit_committed",
            "debt_collected": "debt_paid",
            "debt_defaulted": "debt_unpaid",
            "shield_absorbed": "ward_absorbed",
            "pin_unit": "status_added",
            "edict_repealed": "edict_removed",
            "unit_attacks": "unit_attacks",
        }
        for alias, canonical in cases.items():
            with self.subTest(alias=alias):
                self.assertEqual(vr.canonical_event_name(self.registry, alias), canonical)
        self.assertEqual(vr.canonical_event_name(self.registry, "dies", "unit"), "unit_destroyed")
        self.assertEqual(vr.canonical_event_name(self.registry, "dies", "leader"), "leader_destroyed")
        self.assertEqual(vr.canonical_event_name(self.registry, "destroyed"), "permanent_destroyed")
        self.assertEqual(vr.canonical_event_name(self.registry, "scrap", "unit"), "unit_sacrificed")
        self.assertEqual(vr.canonical_event_name(self.registry, "scrap", "leader"), "leader_sacrificed")

    def test_source_compiler_normalizes_alias_triggers_to_canonical(self) -> None:
        bundle = _DummyBundle()
        raw = {
            "kind": "triggered",
            "trigger": "this_attacks",
            "effects": [{"op": "gain_life", "amount": 1}],
        }
        compiled = content_compile._normalize_ability(
            raw, bundle, "source/cards/test.yaml", "test_card", allow_placeholders=False, subject_kind="unit"
        )
        self.assertIsNotNone(compiled)
        self.assertEqual(compiled["trigger"], "unit_attacks")
        raw_leader = {
            "kind": "triggered",
            "trigger": "dies",
            "effects": [{"op": "gain_life", "amount": 1}],
        }
        compiled_leader = content_compile._normalize_ability(
            raw_leader,
            bundle,
            "source/leaders/test.yaml",
            "test_leader",
            allow_placeholders=False,
            subject_kind="leader",
        )
        self.assertIsNotNone(compiled_leader)
        self.assertEqual(compiled_leader["trigger"], "leader_destroyed")

    def test_legacy_v2_compiler_maps_alias_triggers_to_canonical(self) -> None:
        compiled = legacy_v2_compiler._compile_ability(
            {
                "kind": "triggered",
                "trigger": "card_processed",
                "effects": [{"op": "draw_cards", "count": 1}],
            }
        )
        self.assertEqual(compiled["trigger"], "unit_processed")

    def test_schema_v2_and_source_event_enums_are_canonical_launch_triggers(self) -> None:
        v2 = json.loads((REPO_ROOT / "data" / "schemas" / "schema-v2" / "common.schema.json").read_text())
        source = json.loads((REPO_ROOT / "data" / "schemas" / "source" / "common.schema.json").read_text())
        v2_enum = v2["$defs"]["trigger_event"]["enum"]
        source_enum = source["$defs"]["trigger_event"]["enum"]
        self.assertEqual(v2_enum, source_enum)
        expected = sorted(
            entry["id"]
            for entry in self.registry["events"]
            if entry["status"] == "launch" and entry.get("triggerable")
        )
        self.assertEqual(sorted(v2_enum), expected)
        event_aliases = vr.alias_map(self.registry, "events")
        for alias in event_aliases:
            self.assertNotIn(alias, v2_enum, "compiler aliases must not appear in schema v2 enums")
        for event_id in ("debt_paid", "ward_absorbed", "unit_attacks", "permanent_entered_battlefield"):
            self.assertIn(event_id, v2_enum)


if __name__ == "__main__":
    unittest.main()
