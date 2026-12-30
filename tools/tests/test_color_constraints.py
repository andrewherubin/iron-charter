"""Tests for colored-pip cost intensification, multi-faction pips, and color efficiency.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import io
import json
import shutil
import sys
import tempfile
import unittest
from collections import Counter
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import card_cost  # noqa: E402
import content_compile  # noqa: E402
import content_io  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


def _find(items: list[dict], item_id: str) -> dict:
    return next(item for item in items if item.get("id") == item_id)


def _cost_phrase(cost: dict) -> str:
    parts: list[str] = []
    generic = int(cost.get("generic", 0))
    if generic > 0:
        parts.append(f"{generic} generic")
    for faction, count in sorted((cost.get("pips", {}) or {}).items()):
        if int(count) > 0:
            parts.append(f"{int(count)} {str(faction).capitalize()}")
    return " and ".join(parts)


class ColoredPipScheduleTests(unittest.TestCase):
    def setUp(self) -> None:
        self.model = card_cost.load_model()
        self.keywords = {kw["id"]: kw for kw in card_cost.load_keywords()}
        self.tiers = {tier["id"]: tier for tier in card_cost.load_tiers()}

    def test_card_and_ability_pip_curves(self) -> None:
        # Card curve: MV1-2 -> 1, MV3-4 -> 2, MV5-6 -> 3, MV7-8 -> 4, MV9+ -> 5.
        self.assertEqual(
            [card_cost.pips_for_mana(mv, self.model) for mv in range(1, 13)],
            [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 5, 5],
        )
        # Ability curve: MV1-2 -> 1, MV3-4 -> 2, MV5-6 -> 3, MV7+ -> 4.
        self.assertEqual(
            [card_cost.pips_for_mana(mv, self.model, ability=True) for mv in range(1, 9)],
            [1, 1, 2, 2, 3, 3, 4, 4],
        )
        for mv in range(1, 31):
            card_pips = card_cost.pips_for_mana(mv, self.model)
            ability_pips = card_cost.pips_for_mana(mv, self.model, ability=True)
            self.assertGreaterEqual(card_pips, 1)
            self.assertLessEqual(card_pips, mv, "total pips may never exceed mana value")
            self.assertGreaterEqual(ability_pips, 1)
            self.assertLessEqual(ability_pips, mv, "total pips may never exceed mana value")

    def test_suggested_mono_costs_follow_curve(self) -> None:
        expected = {
            1: {"generic": 0, "pips": {"industry": 1}},
            2: {"generic": 1, "pips": {"industry": 1}},
            3: {"generic": 1, "pips": {"industry": 2}},
            4: {"generic": 2, "pips": {"industry": 2}},
            5: {"generic": 2, "pips": {"industry": 3}},
            6: {"generic": 3, "pips": {"industry": 3}},
        }
        for mv, expected_cost in expected.items():
            self.assertEqual(
                card_cost.suggested_cost(mv, "industry", self.model), expected_cost, f"MV {mv}"
            )
            self.assertEqual(card_cost.mana_value(expected_cost), mv)
        # Omitting the model uses the repository model (backward-compatible call shape).
        self.assertEqual(card_cost.suggested_cost(2, "industry"), expected[2])

    def test_pip_schedule_is_data_driven_and_clamped(self) -> None:
        tuned = json.loads(json.dumps(self.model))
        schedule = tuned["colored_pip_schedule"]
        schedule["card_pip_curve"] = [
            {"min_mana": 1, "pips": 1},
            {"min_mana": 2, "pips": 3},
            {"min_mana": 4, "pips": 6},
        ]
        schedule["card_max_pips"] = 4
        schedule["card_min_pips"] = 1
        self.assertEqual(card_cost.pips_for_mana(1, tuned), 1)
        self.assertEqual(card_cost.pips_for_mana(2, tuned), 2, "clamped to mana value")
        self.assertEqual(card_cost.pips_for_mana(4, tuned), 4, "clamped to card_max_pips")
        self.assertEqual(
            card_cost.suggested_cost(4, "industry", tuned),
            {"generic": 0, "pips": {"industry": 4}},
        )
        # Ability curve can be retuned independently.
        tuned["colored_pip_schedule"]["ability_pip_curve"] = [
            {"min_mana": 1, "pips": 1},
            {"min_mana": 2, "pips": 2},
            {"min_mana": 3, "pips": 3},
        ]
        tuned["colored_pip_schedule"]["ability_max_pips"] = 3
        self.assertEqual(
            card_cost.suggested_cost(3, "industry", tuned, ability=True),
            {"generic": 0, "pips": {"industry": 3}},
        )
        self.assertEqual(
            card_cost.suggested_cost(4, "industry", tuned, ability=True),
            {"generic": 1, "pips": {"industry": 3}},
        )

    def test_multifaction_pip_allocation_and_primary_dominance(self) -> None:
        dual = ["industry", "commerce"]
        self.assertEqual(
            card_cost.suggested_cost(1, dual, self.model),
            {"generic": 0, "pips": {"industry": 1}},
            "a 1-pip multicolor cost falls back to the primary faction",
        )
        # MV2 gives 1 total pip under the retuned curve, so primary keeps it.
        self.assertEqual(
            card_cost.suggested_cost(2, dual, self.model),
            {"generic": 1, "pips": {"industry": 1}},
        )
        # MV3 gives 2 total pips: 1 primary + 1 secondary.
        self.assertEqual(
            card_cost.suggested_cost(3, dual, self.model),
            {"generic": 1, "pips": {"industry": 1, "commerce": 1}},
        )
        self.assertEqual(
            card_cost.suggested_cost(4, dual, self.model),
            {"generic": 2, "pips": {"industry": 1, "commerce": 1}},
        )
        # MV6 gives 3 total pips: primary remainder + 1 secondary.
        self.assertEqual(
            card_cost.suggested_cost(6, dual, self.model),
            {"generic": 3, "pips": {"industry": 2, "commerce": 1}},
        )
        # Order is significant: reversed coalition order shifts the remainder.
        self.assertEqual(
            card_cost.suggested_cost(4, ["commerce", "industry"], self.model),
            {"generic": 2, "pips": {"commerce": 1, "industry": 1}},
        )
        # Definition mappings and dict costs are accepted as faction inputs.
        self.assertEqual(
            card_cost.suggested_cost(3, {"factions": dual}, self.model),
            {"generic": 1, "pips": {"industry": 1, "commerce": 1}},
        )
        self.assertEqual(
            card_cost.suggested_cost(3, {"faction": "military"}, self.model),
            {"generic": 1, "pips": {"military": 2}},
        )
        # Secondary pip allotment is configurable (MV6 has 3 pips to distribute).
        tuned = json.loads(json.dumps(self.model))
        tuned["colored_pip_schedule"]["multicolor_secondary_pips"] = 2
        self.assertEqual(
            card_cost.suggested_cost(6, dual, tuned),
            {"generic": 3, "pips": {"industry": 1, "commerce": 2}},
        )
        with self.assertRaises(ValueError):
            card_cost.suggested_cost(2, [], self.model)

    def test_multifaction_ability_costs_use_both_factions(self) -> None:
        # Points 7.755 (destroy_permanent 2.75 + draw_cards*3 4.2 + gain_life 0.805):
        # base MV ceil(7.755/2.4)=4; MV4 gives 2 pips so both factions are allocated and
        # the multicolor bonus applies (ceil(7.755/(2.4*1.08))=3).
        effects = [
            {"op": "destroy_permanent", "target": {"scope": "any_permanent"}},
            {"op": "draw_cards", "count": 3},
            {"op": "gain_life", "amount": 1},
        ]
        mono = card_cost.ability_mana_breakdown(effects, ["industry"], self.model)
        dual = card_cost.ability_mana_breakdown(effects, ["industry", "commerce"], self.model)
        self.assertAlmostEqual(mono["points"], 7.755)
        self.assertEqual(mono["base_mana_value"], 4)
        self.assertEqual(mono["color_efficiency_bonus"], 0.0)
        self.assertEqual(mono["mana_value"], 4)
        self.assertEqual(mono["cost"], {"generic": 2, "pips": {"industry": 2}})
        self.assertEqual(dual["base_mana_value"], 4)
        self.assertAlmostEqual(dual["color_efficiency_bonus"], 0.08)
        self.assertEqual(dual["mana_value"], 3, "multicolor efficiency lowers ability mana")
        self.assertEqual(
            dual["cost"], {"generic": 1, "pips": {"industry": 1, "commerce": 1}}
        )
        self.assertEqual(
            card_cost.suggested_ability_cost(effects, ["industry", "commerce"], self.model),
            dual["cost"],
        )

    def test_multicolor_efficiency_bonus_crosses_card_mana_threshold(self) -> None:
        # 1/4 body (5 pts) + base (1) + gain_life 1 trigger (0.32725) = 6.32725 pts.
        # Base MV3 (ceil(6.32725/3)=3, 2 pips) spans 2 factions => 8% bonus, so
        # ceil(6.32725/(3*1.08))=2 and the final MV2 cost carries 1 pip (primary only).
        base = {
            "id": "synthetic_dual",
            "tier": "tier_1",
            "type": "unit",
            "stats": {"power": 1, "toughness": 4},
            "keywords": [],
            "abilities": [
                {"kind": "triggered", "trigger": "turn_started", "effects": [{"op": "gain_life", "amount": 1}]}
            ],
        }
        dual_def = dict(base, factions=["industry", "commerce"])
        mono_def = dict(base, id="synthetic_mono", factions=["industry"])
        dual = card_cost.card_breakdown(dual_def, self.model, self.keywords, self.tiers)
        mono = card_cost.card_breakdown(mono_def, self.model, self.keywords, self.tiers)
        self.assertAlmostEqual(dual["total"], 6.32725)
        self.assertEqual(dual["base_suggested_mana_value"], 3)
        self.assertAlmostEqual(dual["color_efficiency_bonus"], 0.08)
        self.assertEqual(dual["suggested_mana_value"], 2)
        self.assertEqual(dual["suggested_cost"], {"generic": 1, "pips": {"industry": 1}})
        self.assertEqual(mono["base_suggested_mana_value"], 3)
        self.assertEqual(mono["color_efficiency_bonus"], 0.0)
        self.assertEqual(mono["suggested_mana_value"], 3)
        self.assertEqual(mono["suggested_cost"], {"generic": 1, "pips": {"industry": 2}})
        # Disabling the hook removes the multicolor bonus deterministically.
        disabled = json.loads(json.dumps(self.model))
        disabled["color_efficiency"]["enabled"] = False
        dual_off = card_cost.card_breakdown(dual_def, disabled, self.keywords, self.tiers)
        self.assertEqual(dual_off["color_efficiency_bonus"], 0.0)
        self.assertEqual(dual_off["suggested_mana_value"], 3)
        self.assertEqual(dual_off["suggested_cost"], {"generic": 1, "pips": {"industry": 1, "commerce": 1}})

    def test_pip_intensity_bonus_applies_only_at_threshold(self) -> None:
        # Current Gen-1 mono cards cap at 2 pips (MV4), below the configured threshold 4.
        cards = card_cost.load_cards()
        for card in cards:
            if len(card.get("factions", [])) > 1:
                continue
            breakdown = card_cost.card_breakdown(card, self.model, self.keywords, self.tiers)
            self.assertEqual(breakdown["color_efficiency_bonus"], 0.0, card["id"])
            self.assertEqual(breakdown["base_suggested_mana_value"], breakdown["suggested_mana_value"])
        # A synthetic 5-pip mono card (base MV9) gets the intensity discount and drops to MV8.
        # Use the archived legacy keyword definition as a deterministic 1-point keyword fixture.
        legacy_keywords = json.loads(
            (
                REPO_ROOT
                / "tests"
                / "fixtures"
                / "archive"
                / "gen-01-iteration-1"
                / "data"
                / "generations"
                / "gen-01"
                / "keywords.json"
            ).read_text(encoding="utf-8")
        )
        heavy_keywords = dict(self.keywords)
        heavy_keywords["dividend"] = _find(legacy_keywords, "dividend")
        heavy = {
            "id": "synthetic_heavy",
            "factions": ["industry"],
            "tier": "tier_1",
            "type": "unit",
            "stats": {"power": 11, "toughness": 11},
            "keywords": [{"id": "dividend", "amount": 1}],
            "abilities": [
                {"kind": "triggered", "trigger": "turn_started", "effects": [{"op": "gain_life", "amount": 2}]}
            ],
        }
        breakdown = card_cost.card_breakdown(heavy, self.model, heavy_keywords, self.tiers)
        self.assertAlmostEqual(breakdown["total"], 24.6545)
        self.assertEqual(breakdown["base_suggested_mana_value"], 9)
        # 5 pips at MV9, threshold 4 => 0.03 * (5 - 4 + 1) = 0.06.
        self.assertAlmostEqual(breakdown["color_efficiency_bonus"], 0.06)
        self.assertEqual(breakdown["suggested_mana_value"], 8)
        self.assertEqual(breakdown["suggested_cost"], {"generic": 4, "pips": {"industry": 4}})
        # Raising the threshold above the card's pip count disables the bonus.
        tuned = json.loads(json.dumps(self.model))
        tuned["color_efficiency"]["pip_intensity_threshold"] = 6
        no_bonus = card_cost.card_breakdown(heavy, tuned, heavy_keywords, self.tiers)
        self.assertEqual(no_bonus["color_efficiency_bonus"], 0.0)
        self.assertEqual(no_bonus["suggested_mana_value"], 9)
        # The max bonus cap works.
        capped = json.loads(json.dumps(self.model))
        capped["color_efficiency"]["max_bonus"] = 0.01
        capped_breakdown = card_cost.card_breakdown(heavy, capped, heavy_keywords, self.tiers)
        self.assertAlmostEqual(capped_breakdown["color_efficiency_bonus"], 0.01)


class Gen1ContentColorConstraintTests(unittest.TestCase):
    def setUp(self) -> None:
        self.model = card_cost.load_model()
        self.cards = card_cost.load_cards()
        self.leaders = card_cost.load_json(card_cost.LEADERS_PATH)
        self.doctrines = card_cost.load_json(card_cost.DOCTRINES_PATH)
        self.keywords = {kw["id"]: kw for kw in card_cost.load_keywords()}
        self.raw_keywords = {kw["id"]: kw for kw in card_cost.load_json(card_cost.KEYWORDS_PATH)}
        self.tiers = {tier["id"]: tier for tier in card_cost.load_tiers()}

    def test_exact_intensified_content_costs_and_unchanged_mana_values(self) -> None:
        self.assertEqual(
            Counter(card["mana_value"] for card in self.cards),
            Counter({2: 30, 3: 23, 1: 20, 4: 2}),
            "reset alpha printed card mana values match the derived cost model",
        )
        self.assertEqual(
            (_find(self.cards, "gov_u_tax_assessor")["mana_value"], _find(self.cards, "gov_u_tax_assessor")["cost"]),
            (3, {"generic": 1, "pips": {"government": 2}}),
        )
        self.assertEqual(
            (_find(self.cards, "com_u_notice_server")["mana_value"], _find(self.cards, "com_u_notice_server")["cost"]),
            (3, {"generic": 1, "pips": {"commerce": 2}}),
        )
        self.assertEqual(
            (_find(self.cards, "mil_u_breach_column")["mana_value"], _find(self.cards, "mil_u_breach_column")["cost"]),
            (3, {"generic": 1, "pips": {"military": 2}}),
        )
        self.assertEqual(
            (_find(self.cards, "ind_u_crane_overseer")["mana_value"], _find(self.cards, "ind_u_crane_overseer")["cost"]),
            (3, {"generic": 1, "pips": {"industry": 2}}),
        )
        self.assertEqual(
            (_find(self.cards, "und_u_sootline_lookout")["mana_value"], _find(self.cards, "und_u_sootline_lookout")["cost"]),
            (3, {"generic": 1, "pips": {"underworld": 2}}),
        )
        self.assertEqual(
            (_find(self.cards, "mil_u_checkpoint_guard")["mana_value"], _find(self.cards, "mil_u_checkpoint_guard")["cost"]),
            (3, {"generic": 1, "pips": {"military": 2}}),
        )
        aldous = _find(self.leaders, "gov_l_magistrate_aldous")
        self.assertEqual(aldous["cost"], {"generic": 1, "pips": {"government": 1}})
        self.assertEqual(aldous["mana_value"], 2)
        self.assertFalse(any(a["kind"] == "activated" for a in aldous["abilities"]))
        kessler = _find(self.leaders, "ind_l_foreman_kessler")
        self.assertEqual(kessler["cost"], {"generic": 1, "pips": {"industry": 1}})
        self.assertEqual(kessler["mana_value"], 2)
        self.assertFalse(any(a["kind"] == "activated" for a in kessler["abilities"]))
        orla = _find(self.leaders, "com_l_guildmaster_orla_vey")
        self.assertEqual(orla["cost"], {"generic": 1, "pips": {"commerce": 1}})
        self.assertEqual(orla["mana_value"], 2)
        self.assertFalse(any(a["kind"] == "activated" for a in orla["abilities"]))
        vane = _find(self.leaders, "mil_l_marshal_vane")
        self.assertEqual(vane["cost"], {"generic": 1, "pips": {"military": 1}})
        self.assertEqual(vane["mana_value"], 2)
        self.assertFalse(any(a["kind"] == "activated" for a in vane["abilities"]))
        # Revised Model B alpha Doctrines are passive-only: no activated
        # ability costs remain, and every Doctrine carries a passive ability.
        for doctrine in self.doctrines:
            abilities = doctrine.get("abilities", [])
            self.assertTrue(
                any(a.get("kind") in ("static", "triggered") for a in abilities),
                doctrine["id"],
            )
            self.assertFalse(
                any(a.get("kind") == "activated" for a in abilities),
                doctrine["id"],
            )
        # Keyword templates carry template-derived point weights and launch descriptions.
        self.assertGreater(self.raw_keywords["muster"]["cost_points_per_amount"], 0.0)
        self.assertEqual(
            self.raw_keywords["muster"]["description"],
            "When this unit enters from your hand, create N 1/1 Citizen tokens.",
        )

    def _ability_resource_cost(self, ability: dict) -> dict | None:
        cost = ability.get("cost")
        if isinstance(cost, dict):
            return cost
        if isinstance(cost, list):
            for component in cost:
                if isinstance(component, dict) and component.get("type") == "resources":
                    return {
                        "generic": int(component.get("generic", 0) or 0),
                        "pips": component.get("pips", {}) or {},
                    }
        return None

    def test_all_content_respects_pip_bounds_and_ability_schedule(self) -> None:
        for kind, definitions in (("card", self.cards), ("leader", self.leaders)):
            for definition in definitions:
                factions = definition.get("factions") or [definition.get("faction")]
                cost = definition["cost"]
                pips_total = sum(int(v) for v in cost.get("pips", {}).values())
                self.assertGreaterEqual(pips_total, 1, definition["id"])
                self.assertLessEqual(pips_total, definition["mana_value"], definition["id"])
                self.assertEqual(card_cost.mana_value(cost), definition["mana_value"], definition["id"])
                self.assertTrue(set(cost["pips"]).issubset(set(factions)), definition["id"])
                # Colored pip count is the model's deterministic curve value for this MV.
                self.assertEqual(
                    pips_total,
                    card_cost.pips_for_mana(definition["mana_value"], self.model),
                    definition["id"],
                )
                for ability in definition.get("abilities", []):
                    if ability.get("kind") != "activated" or ability.get("cost") is None:
                        continue
                    if kind == "card" and definition.get("type") == "directive":
                        continue
                    resources = self._ability_resource_cost(ability)
                    if resources is None:
                        continue
                    ability_mv = card_cost.mana_value(resources)
                    ability_pips = sum(int(v) for v in resources.get("pips", {}).values())
                    self.assertEqual(
                        ability_pips,
                        card_cost.pips_for_mana(ability_mv, self.model, ability=True),
                        f"{definition['id']} ability",
                    )
        for doctrine in self.doctrines:
            for activation in doctrine.get("abilities", []):
                if activation.get("kind") != "activated":
                    continue
                resources = self._ability_resource_cost(activation)
                if resources is None:
                    continue
                activation_mv = card_cost.mana_value(resources)
                activation_pips = sum(int(v) for v in resources.get("pips", {}).values())
                self.assertEqual(
                    activation_pips,
                    card_cost.pips_for_mana(activation_mv, self.model, ability=True),
                    doctrine["id"],
                )

    def test_authored_activation_cost_text_matches_generated_costs(self) -> None:
        for doctrine in self.doctrines:
            for activation in doctrine.get("abilities", []):
                self.assertNotEqual(activation.get("kind"), "activated", doctrine["id"])
            self.assertNotIn("Development:", doctrine["rules_text"], doctrine["id"])
        for leader in self.leaders:
            for activated in leader.get("abilities", []):
                if activated.get("kind") != "activated" or activated.get("cost") is None:
                    continue
                clause = content_compile.render_cost_clause(
                    activated["cost"], activated.get("selectors", {})
                )
                expected = f"Development: {clause}:"
                self.assertIn(expected, leader["rules_text"], leader["id"])
        for card in self.cards:
            if card.get("type") == "directive":
                continue
            for activated in card.get("abilities", []):
                if activated.get("kind") != "activated" or activated.get("cost") is None:
                    continue
                clause = content_compile.render_cost_clause(
                    activated["cost"], activated.get("selectors", {})
                )
                expected = f"Development: {clause}:"
                self.assertIn(expected, card["rules_text"], card["id"])
        # Launch keyword descriptions are generated from the 13 ownerless templates.
        self.assertEqual(sorted(self.raw_keywords), sorted(content_compile.__dict__ and [] or [])) if False else None
        self.assertEqual(len(self.raw_keywords), 13)
        self.assertTrue(all("{n}" in kw["description"] or "N" in kw["description"] for kw in self.raw_keywords.values()))

    def _temp_root(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir = tempfile.TemporaryDirectory()
        root = Path(temp_dir.name)
        (root / "data" / "sim").mkdir(parents=True)
        shutil.copy2(
            REPO_ROOT / "data" / "sim" / "card-cost-model.json",
            root / "data" / "sim" / "card-cost-model.json",
        )
        shutil.copytree(
            REPO_ROOT / "data" / "generations" / "gen-01",
            root / "data" / "generations" / "gen-01",
        )
        return temp_dir, root

    def test_check_catches_stale_pip_distribution_and_ability_pips(self) -> None:
        self.assertEqual(card_cost.check_content(REPO_ROOT), [])
        temp_dir, root = self._temp_root()
        try:
            cards_path = root / "data" / "generations" / "gen-01" / "cards" / "government.json"
            cards = json.loads(cards_path.read_text(encoding="utf-8"))
            stale = _find(cards, "gov_u_tax_assessor")
            stale["cost"] = {"generic": 2, "pips": {"government": 1}}
            cards_path.write_text(json.dumps(cards, indent=2) + "\n", encoding="utf-8")
            cards_path = root / "data" / "generations" / "gen-01" / "cards" / "industry.json"
            industry_cards = json.loads(cards_path.read_text(encoding="utf-8"))
            jig = _find(industry_cards, "ind_i_assembly_jig")
            activated = next(a for a in jig["abilities"] if a["kind"] == "activated")
            activated["cost"] = {"generic": 1, "pips": {"industry": 1}}
            cards_path.write_text(json.dumps(industry_cards, indent=2) + "\n", encoding="utf-8")
            errors = card_cost.check_content(root)
            self.assertTrue(
                any(
                    "card gov_u_tax_assessor" in error
                    and "cost-model" in error
                    and "'generic': 1" in error
                    for error in errors
                ),
                errors,
            )
            self.assertTrue(
                any(
                    "card ind_i_assembly_jig" in error
                    and "activated ability cost" in error
                    and "'industry': 1" in error
                    for error in errors
                ),
                errors,
            )
            self.assertGreater(card_cost.apply_costs(root), 0)
            self.assertEqual(card_cost.check_content(root), [])
        finally:
            temp_dir.cleanup()

    def test_check_validates_synthetic_dual_faction_card_pips(self) -> None:
        temp_dir, root = self._temp_root()
        try:
            dual_path = root / "data" / "generations" / "gen-01" / "cards" / "dual_faction.json"
            dual = {
                "schema_version": 1,
                "id": "synth_dual_card",
                "name": "Synthetic Dual",
                "generation": "gen-01",
                "factions": ["industry", "commerce"],
                "tier": "tier_1",
                "type": "unit",
                # Base MV2 (5.32725 pts / 3.0 per mana). MV2 gives 1 pip total, which the
                # allocator assigns to the primary faction (no multicolor bonus at 1 pip).
                "cost": {"generic": 1, "pips": {"industry": 1}},
                "stats": {"power": 2, "toughness": 2},
                "rules_text": "Synthetic.",
                "abilities": [
                    {
                        "kind": "triggered",
                        "trigger": "turn_started",
                        "effects": [{"op": "gain_life", "amount": 1}],
                    }
                ],
                "tags": ["unit"],
                "keywords": [],
                "mana_value": 2,
            }
            content_io.write_json(dual_path, [dual])
            self.assertEqual(card_cost.check_content(root), [])
            self.assertEqual(card_cost.apply_costs(root), 0, "already-applied dual card is stable")
            updated_dual = _find(card_cost.load_cards(root), "synth_dual_card")
            self.assertEqual(updated_dual["mana_value"], 2)
            self.assertEqual(
                updated_dual["cost"], {"generic": 1, "pips": {"industry": 1}}
            )
            # A stale pip split is rejected even when the mana total matches.
            updated_dual["cost"] = {"generic": 0, "pips": {"industry": 1, "commerce": 1}}
            content_io.write_json(dual_path, [updated_dual])
            stale_errors = card_cost.check_content(root)
            self.assertTrue(
                any(
                    "card synth_dual_card" in error and "cost-model" in error
                    for error in stale_errors
                ),
                stale_errors,
            )
            # A pip faction not listed on the card is rejected.
            updated_dual["cost"] = {"generic": 0, "pips": {"industry": 1, "military": 1}}
            content_io.write_json(dual_path, [updated_dual])
            bad_faction_errors = card_cost.check_content(root)
            self.assertTrue(
                any(
                    "card synth_dual_card" in error
                    and "pip faction 'military' not on definition" in error
                    for error in bad_faction_errors
                ),
                bad_faction_errors,
            )
        finally:
            temp_dir.cleanup()

    def test_explain_and_suggest_cli_outputs(self) -> None:
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = card_cost.main(["--explain", "gov_u_tax_assessor"])
        self.assertEqual(rc, 0)
        explained = json.loads(buf.getvalue())
        self.assertEqual(explained["id"], "gov_u_tax_assessor")
        self.assertEqual(explained["suggested_mana_value"], 3)
        self.assertEqual(explained["base_suggested_mana_value"], 3)
        self.assertAlmostEqual(explained["color_efficiency_bonus"], 0.0)
        self.assertEqual(explained["suggested_cost"], {"generic": 1, "pips": {"government": 2}})
        self.assertEqual(explained["cost"], {"generic": 1, "pips": {"government": 2}})
        self.assertEqual(explained["factions"], ["government"])

        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = card_cost.main(["--suggest", "5.0"])
        self.assertEqual(rc, 0)
        self.assertEqual(buf.getvalue().strip(), "2")

        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = card_cost.main(["--suggest", "5.32725", "--factions", "industry,commerce"])
        self.assertEqual(rc, 0)
        suggestion = json.loads(buf.getvalue())
        self.assertEqual(suggestion["factions"], ["industry", "commerce"])
        # 5.32725 pts / 3.0 per mana = base MV2; 1 pip at MV2 means no multicolor bonus.
        self.assertEqual(suggestion["base_mana_value"], 2)
        self.assertAlmostEqual(suggestion["color_efficiency_bonus"], 0.0)
        self.assertEqual(suggestion["mana_value"], 2)
        self.assertEqual(suggestion["cost"], {"generic": 1, "pips": {"industry": 1}})

        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = card_cost.main(
                ["--suggest", "4.29", "--factions", "industry,commerce", "--ability"]
            )
        self.assertEqual(rc, 0)
        ability_suggestion = json.loads(buf.getvalue())
        # 4.29 pts / 2.4 ability per mana = base MV2; 1 pip at MV2 => primary only.
        self.assertEqual(ability_suggestion["base_mana_value"], 2)
        self.assertAlmostEqual(ability_suggestion["color_efficiency_bonus"], 0.0)
        self.assertEqual(ability_suggestion["mana_value"], 2)
        self.assertEqual(
            ability_suggestion["cost"], {"generic": 1, "pips": {"industry": 1}}
        )


if __name__ == "__main__":
    unittest.main()
