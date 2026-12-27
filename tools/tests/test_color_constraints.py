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
        self.assertEqual(
            [card_cost.pips_for_mana(mv, self.model) for mv in range(1, 13)],
            [1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 6],
        )
        self.assertEqual(
            [card_cost.pips_for_mana(mv, self.model, ability=True) for mv in range(1, 9)],
            [1, 2, 2, 3, 3, 4, 4, 4],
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
            2: {"generic": 0, "pips": {"industry": 2}},
            3: {"generic": 1, "pips": {"industry": 2}},
            4: {"generic": 1, "pips": {"industry": 3}},
            5: {"generic": 2, "pips": {"industry": 3}},
            6: {"generic": 2, "pips": {"industry": 4}},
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
        self.assertEqual(
            card_cost.suggested_cost(2, dual, self.model),
            {"generic": 0, "pips": {"industry": 1, "commerce": 1}},
        )
        self.assertEqual(
            card_cost.suggested_cost(3, dual, self.model),
            {"generic": 1, "pips": {"industry": 1, "commerce": 1}},
        )
        self.assertEqual(
            card_cost.suggested_cost(4, dual, self.model),
            {"generic": 1, "pips": {"industry": 2, "commerce": 1}},
        )
        self.assertEqual(
            card_cost.suggested_cost(6, dual, self.model),
            {"generic": 2, "pips": {"industry": 3, "commerce": 1}},
        )
        # Order is significant: reversed coalition order shifts the remainder.
        self.assertEqual(
            card_cost.suggested_cost(4, ["commerce", "industry"], self.model),
            {"generic": 1, "pips": {"commerce": 2, "industry": 1}},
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
        # Secondary pip allotment is configurable.
        tuned = json.loads(json.dumps(self.model))
        tuned["colored_pip_schedule"]["multicolor_secondary_pips"] = 2
        self.assertEqual(
            card_cost.suggested_cost(4, dual, tuned),
            {"generic": 1, "pips": {"industry": 1, "commerce": 2}},
        )
        with self.assertRaises(ValueError):
            card_cost.suggested_cost(2, [], self.model)

    def test_multifaction_ability_costs_use_both_factions(self) -> None:
        effects = [
            {"op": "destroy_permanent", "target": {"scope": "any_permanent"}},
            {"op": "draw_cards", "count": 1},
        ]
        mono = card_cost.ability_mana_breakdown(effects, ["industry"], self.model)
        dual = card_cost.ability_mana_breakdown(effects, ["industry", "commerce"], self.model)
        self.assertAlmostEqual(mono["points"], 4.29)
        self.assertEqual(mono["base_mana_value"], 3)
        self.assertEqual(mono["color_efficiency_bonus"], 0.0)
        self.assertEqual(mono["mana_value"], 3)
        self.assertEqual(mono["cost"], {"generic": 1, "pips": {"industry": 2}})
        self.assertEqual(dual["base_mana_value"], 3)
        self.assertAlmostEqual(dual["color_efficiency_bonus"], 0.08)
        self.assertEqual(dual["mana_value"], 2, "multicolor efficiency lowers ability mana")
        self.assertEqual(dual["cost"], {"generic": 0, "pips": {"industry": 1, "commerce": 1}})
        self.assertEqual(
            card_cost.suggested_ability_cost(effects, ["industry", "commerce"], self.model),
            dual["cost"],
        )

    def test_multicolor_efficiency_bonus_crosses_card_mana_threshold(self) -> None:
        base = {
            "id": "synthetic_dual",
            "tier": "tier_1",
            "type": "unit",
            "stats": {"power": 2, "toughness": 2},
            "keywords": [],
            "abilities": [
                {"kind": "triggered", "trigger": "turn_started", "effects": [{"op": "gain_life", "amount": 1}]}
            ],
        }
        dual_def = dict(base, factions=["industry", "commerce"])
        mono_def = dict(base, id="synthetic_mono", factions=["industry"])
        dual = card_cost.card_breakdown(dual_def, self.model, self.keywords, self.tiers)
        mono = card_cost.card_breakdown(mono_def, self.model, self.keywords, self.tiers)
        self.assertAlmostEqual(dual["total"], 5.32725)
        self.assertEqual(dual["base_suggested_mana_value"], 3)
        self.assertAlmostEqual(dual["color_efficiency_bonus"], 0.08)
        self.assertEqual(dual["suggested_mana_value"], 2)
        self.assertEqual(dual["suggested_cost"], {"generic": 0, "pips": {"industry": 1, "commerce": 1}})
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
        # Current Gen-1 mono cards cap at 3 pips (MV5), below the configured threshold 4.
        cards = card_cost.load_json(card_cost.CARDS_PATH)
        for card in cards:
            breakdown = card_cost.card_breakdown(card, self.model, self.keywords, self.tiers)
            self.assertEqual(breakdown["color_efficiency_bonus"], 0.0, card["id"])
            self.assertEqual(breakdown["base_suggested_mana_value"], breakdown["suggested_mana_value"])
        # A synthetic 4-pip mono card (base MV6) gets the intensity discount and drops to MV5.
        heavy = {
            "id": "synthetic_heavy",
            "factions": ["industry"],
            "tier": "tier_1",
            "type": "unit",
            "stats": {"power": 5, "toughness": 5},
            "keywords": [{"id": "dividend", "amount": 1}],
            "abilities": [
                {"kind": "triggered", "trigger": "turn_started", "effects": [{"op": "gain_life", "amount": 2}]}
            ],
        }
        breakdown = card_cost.card_breakdown(heavy, self.model, self.keywords, self.tiers)
        self.assertAlmostEqual(breakdown["total"], 12.6545)
        self.assertEqual(breakdown["base_suggested_mana_value"], 6)
        self.assertAlmostEqual(breakdown["color_efficiency_bonus"], 0.03)
        self.assertEqual(breakdown["suggested_mana_value"], 5)
        self.assertEqual(breakdown["suggested_cost"], {"generic": 2, "pips": {"industry": 3}})
        # Raising the threshold disables the bonus for that same card.
        tuned = json.loads(json.dumps(self.model))
        tuned["color_efficiency"]["pip_intensity_threshold"] = 5
        no_bonus = card_cost.card_breakdown(heavy, tuned, self.keywords, self.tiers)
        self.assertEqual(no_bonus["color_efficiency_bonus"], 0.0)
        self.assertEqual(no_bonus["suggested_mana_value"], 6)
        # The max bonus cap works.
        capped = json.loads(json.dumps(self.model))
        capped["color_efficiency"]["max_bonus"] = 0.01
        capped_breakdown = card_cost.card_breakdown(heavy, capped, self.keywords, self.tiers)
        self.assertAlmostEqual(capped_breakdown["color_efficiency_bonus"], 0.01)


class Gen1ContentColorConstraintTests(unittest.TestCase):
    def setUp(self) -> None:
        self.model = card_cost.load_model()
        self.cards = card_cost.load_json(card_cost.CARDS_PATH)
        self.leaders = card_cost.load_json(card_cost.LEADERS_PATH)
        self.doctrines = card_cost.load_json(card_cost.DOCTRINES_PATH)
        self.keywords = {kw["id"]: kw for kw in card_cost.load_keywords()}
        self.raw_keywords = {kw["id"]: kw for kw in card_cost.load_json(card_cost.KEYWORDS_PATH)}
        self.tiers = {tier["id"]: tier for tier in card_cost.load_tiers()}

    def test_exact_intensified_content_costs_and_unchanged_mana_values(self) -> None:
        self.assertEqual(
            Counter(card["mana_value"] for card in self.cards),
            Counter({2: 30, 3: 11, 4: 7, 1: 6, 5: 2}),
            "colored-pip intensification must not change printed card mana values "
            "(50 base cards plus 6 mechanics showcase cards: +3 MV2, +1 MV3, +2 MV1)",
        )
        self.assertEqual(_find(self.cards, "ind_card_04")["cost"], {"generic": 0, "pips": {"industry": 1}})
        self.assertEqual(
            (_find(self.cards, "ind_card_01")["mana_value"], _find(self.cards, "ind_card_01")["cost"]),
            (3, {"generic": 1, "pips": {"industry": 2}}),
        )
        self.assertEqual(
            (_find(self.cards, "mil_card_01")["mana_value"], _find(self.cards, "mil_card_01")["cost"]),
            (2, {"generic": 0, "pips": {"military": 2}}),
        )
        self.assertEqual(
            (_find(self.cards, "ind_card_06")["mana_value"], _find(self.cards, "ind_card_06")["cost"]),
            (4, {"generic": 1, "pips": {"industry": 3}}),
        )
        self.assertEqual(
            (_find(self.cards, "ind_card_09")["mana_value"], _find(self.cards, "ind_card_09")["cost"]),
            (5, {"generic": 2, "pips": {"industry": 3}}),
        )
        mil_leader_2 = _find(self.leaders, "mil_leader_2")
        self.assertEqual(mil_leader_2["cost"], {"generic": 1, "pips": {"military": 2}})
        rally = next(a for a in mil_leader_2["abilities"] if a["kind"] == "activated")
        self.assertEqual(rally["cost"], {"generic": 0, "pips": {"military": 2}})
        mil_leader_1 = _find(self.leaders, "mil_leader_1")
        fire = next(a for a in mil_leader_1["abilities"] if a["kind"] == "activated")
        self.assertEqual(fire["cost"], {"generic": 0, "pips": {"military": 1}})
        self.assertEqual(
            _find(self.doctrines, "ind_doctrine_1")["activated_ability"]["cost"],
            {"generic": 0, "pips": {"industry": 2}},
        )
        self.assertEqual(
            _find(self.doctrines, "ind_doctrine_2")["activated_ability"]["cost"],
            {"generic": 1, "pips": {"industry": 2}},
        )
        # Keyword templates stay consistent with the 1-pip MV1 schedule point.
        for keyword_id, faction in (("retrofit", "industry"), ("brokerage", "commerce")):
            template_cost = self.raw_keywords[keyword_id]["ability_template"]["cost"]
            self.assertEqual(card_cost.mana_value(template_cost), 1)
            self.assertEqual(
                template_cost,
                card_cost.suggested_cost(1, [faction], self.model, ability=True),
            )
        self.assertEqual(self.raw_keywords["exploit"]["ability_template"]["cost"], {"generic": 0, "pips": {}})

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
                if definition["mana_value"] >= 2:
                    self.assertGreaterEqual(pips_total, 2, definition["id"])
                for ability in definition.get("abilities", []):
                    if ability.get("kind") != "activated" or ability.get("cost") is None:
                        continue
                    if kind == "card" and definition.get("type") == "directive":
                        continue
                    ability_mv = card_cost.mana_value(ability["cost"])
                    ability_pips = sum(int(v) for v in ability["cost"].get("pips", {}).values())
                    self.assertEqual(ability_pips, card_cost.pips_for_mana(ability_mv, self.model, ability=True))
                    if ability_mv >= 2:
                        self.assertGreaterEqual(ability_pips, 2, f"{definition['id']} ability")
        for doctrine in self.doctrines:
            activation = doctrine["activated_ability"]
            activation_mv = card_cost.mana_value(activation["cost"])
            activation_pips = sum(int(v) for v in activation["cost"].get("pips", {}).values())
            self.assertEqual(
                activation_pips, card_cost.pips_for_mana(activation_mv, self.model, ability=True)
            )
            if activation_mv >= 2:
                self.assertGreaterEqual(activation_pips, 2, doctrine["id"])

    def test_authored_activation_cost_text_matches_generated_costs(self) -> None:
        for doctrine in self.doctrines:
            cost = doctrine["activated_ability"]["cost"]
            expected = f"Development: Pay {_cost_phrase(cost)}:"
            self.assertIn(expected, doctrine["rules_text"], doctrine["id"])
        leaders_with_paid_text = ("mil_leader_1", "mil_leader_2", "und_leader_2")
        for leader_id in leaders_with_paid_text:
            leader = _find(self.leaders, leader_id)
            activated = [a for a in leader["abilities"] if a["kind"] == "activated"]
            self.assertTrue(activated, leader_id)
            cost = activated[0]["cost"]
            rules_text = leader["rules_text"]
            self.assertIn("Development: Pay ", rules_text, leader_id)
            shown = rules_text.split("Development: Pay ", 1)[1].split(":", 1)[0]
            expected = _cost_phrase(cost)
            self.assertTrue(
                shown == expected or shown.startswith(expected + " and lose "),
                f"{leader_id}: rules text shows '{shown}' but cost is {cost}",
            )
        for card_id in ("ind_card_11", "gov_card_12", "und_card_11"):
            card = _find(self.cards, card_id)
            activated = [
                a
                for a in card["abilities"]
                if a["kind"] == "activated" and a.get("cost") is not None
            ]
            self.assertTrue(activated, card_id)
            expected = f"Development: Pay {_cost_phrase(activated[0]['cost'])}:"
            self.assertIn(expected, card["rules_text"], card_id)
        # Keyword descriptions print their MV1 activation costs.
        self.assertIn("Development: Pay 1 Industry:", self.raw_keywords["retrofit"]["description"])
        self.assertIn("Development: Pay 1 Commerce:", self.raw_keywords["brokerage"]["description"])
        self.assertIn("Lose {amount} life:", self.raw_keywords["exploit"]["description"])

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
            cards_path = root / "data" / "generations" / "gen-01" / "cards" / "cards.json"
            cards = json.loads(cards_path.read_text(encoding="utf-8"))
            stale = _find(cards, "ind_card_01")
            stale["cost"] = {"generic": 2, "pips": {"industry": 1}}
            cards_path.write_text(json.dumps(cards, indent=2) + "\n", encoding="utf-8")
            leaders_path = root / "data" / "generations" / "gen-01" / "leaders.json"
            leaders = json.loads(leaders_path.read_text(encoding="utf-8"))
            rally = next(
                a for a in _find(leaders, "mil_leader_2")["abilities"] if a["kind"] == "activated"
            )
            rally["cost"] = {"generic": 1, "pips": {"military": 1}}
            leaders_path.write_text(json.dumps(leaders, indent=2) + "\n", encoding="utf-8")
            errors = card_cost.check_content(root)
            self.assertTrue(
                any(
                    "card ind_card_01" in error
                    and "cost-model" in error
                    and "'generic': 1" in error
                    for error in errors
                ),
                errors,
            )
            self.assertTrue(
                any(
                    "leader mil_leader_2" in error
                    and "activated ability cost" in error
                    and "'military': 2" in error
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
            cards_path = root / "data" / "generations" / "gen-01" / "cards" / "cards.json"
            cards = json.loads(cards_path.read_text(encoding="utf-8"))
            dual = {
                "schema_version": 1,
                "id": "synth_dual_card",
                "name": "Synthetic Dual",
                "generation": "gen-01",
                "factions": ["industry", "commerce"],
                "tier": "tier_1",
                "type": "unit",
                # Base MV3, reduced to MV2 by the 8% multicolor efficiency: 0 generic + 1/1 pips.
                "cost": {"generic": 0, "pips": {"industry": 1, "commerce": 1}},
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
            cards.append(dual)
            cards_path.write_text(json.dumps(cards, indent=2) + "\n", encoding="utf-8")
            self.assertEqual(card_cost.check_content(root), [])
            self.assertEqual(card_cost.apply_costs(root), 0, "already-applied dual card is stable")
            updated = json.loads(cards_path.read_text(encoding="utf-8"))
            updated_dual = _find(updated, "synth_dual_card")
            self.assertEqual(updated_dual["mana_value"], 2)
            self.assertEqual(
                updated_dual["cost"], {"generic": 0, "pips": {"industry": 1, "commerce": 1}}
            )
            # A stale mono-only pip split is rejected even when the mana total matches.
            updated_dual["cost"] = {"generic": 1, "pips": {"industry": 1}}
            cards_path.write_text(json.dumps(updated, indent=2) + "\n", encoding="utf-8")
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
            cards_path.write_text(json.dumps(updated, indent=2) + "\n", encoding="utf-8")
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
            rc = card_cost.main(["--explain", "ind_card_01"])
        self.assertEqual(rc, 0)
        explained = json.loads(buf.getvalue())
        self.assertEqual(explained["id"], "ind_card_01")
        self.assertEqual(explained["suggested_mana_value"], 3)
        self.assertEqual(explained["base_suggested_mana_value"], 3)
        self.assertAlmostEqual(explained["color_efficiency_bonus"], 0.0)
        self.assertEqual(explained["suggested_cost"], {"generic": 1, "pips": {"industry": 2}})
        self.assertEqual(explained["cost"], {"generic": 1, "pips": {"industry": 2}})
        self.assertEqual(explained["factions"], ["industry"])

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
        self.assertEqual(suggestion["base_mana_value"], 3)
        self.assertAlmostEqual(suggestion["color_efficiency_bonus"], 0.08)
        self.assertEqual(suggestion["mana_value"], 2)
        self.assertEqual(suggestion["cost"], {"generic": 0, "pips": {"industry": 1, "commerce": 1}})

        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = card_cost.main(
                ["--suggest", "4.29", "--factions", "industry,commerce", "--ability"]
            )
        self.assertEqual(rc, 0)
        ability_suggestion = json.loads(buf.getvalue())
        self.assertEqual(ability_suggestion["base_mana_value"], 3)
        self.assertAlmostEqual(ability_suggestion["color_efficiency_bonus"], 0.08)
        self.assertEqual(ability_suggestion["mana_value"], 2)
        self.assertEqual(
            ability_suggestion["cost"], {"generic": 0, "pips": {"industry": 1, "commerce": 1}}
        )


if __name__ == "__main__":
    unittest.main()
