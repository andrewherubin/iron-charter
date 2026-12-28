"""Tests for the keyword template pipeline and 13 launch keyword templates (RESET-16)."""

from __future__ import annotations

import contextlib
import copy
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parents[1]
TESTS_DIR = Path(__file__).resolve().parent
for p in (TOOLS_DIR, TESTS_DIR):
    if str(p) not in sys.path:
        sys.path.insert(0, str(p))

import card_cost  # noqa: E402
import content_compile  # noqa: E402
import content_lint  # noqa: E402
import validate_content  # noqa: E402
import vocabulary_registry as vr  # noqa: E402
from content_fixtures import (  # noqa: E402
    ALL_KEYWORDS,
    copy_tiny_content_repo,
    sample_unit,
    write_source_yaml,
)
from repo_snapshot import compiled_repo  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
LAUNCH_IDS = tuple(sorted(vr.LAUNCH_KEYWORD_IDS))
REMINDERS = {
    "muster": "When this unit enters from your hand, create {n} 1/1 Citizen tokens.",
    "assess": "Whenever this unit attacks, the defending player gains {n} Debt.",
    "warrant": "Whenever this unit attacks, you may pin target opposing unit with power {n} or less.",
    "command": "When this unit enters from your hand, gain {n} Command.",
    "vigil": "When this unit blocks, the blocked attacker gets -{n} power until end of turn.",
    "breakthrough": "When this unit is blocked, up to {n} excess combat damage beyond lethal damage for its blockers is dealt to the defending player.",
    "mobilize": "Whenever you process a Unit card, this unit gets +{n}/+0 until end of turn.",
    "assemble": "At the start of your turn, you may exert this unit. If you do, create {n} 1/1 Citizen tokens.",
    "refit": "When this unit enters from your hand, you may move up to {n} +1/+1 counters between this unit and one other friendly unit.",
    "collect": "Whenever this unit attacks, if the defending player has Debt, this unit gets +{n}/+0 until end of turn.",
    "buyout": "When this unit enters from your hand, you may sacrifice another friendly unit. If you do, put {n} +1/+1 counters on this unit.",
    "extort": "Whenever this unit attacks, gain {n} Leverage.",
    "fallback": "When this unit is destroyed, create {n} 1/1 Citizen tokens.",
}
EXPECTED_BOUNDS = {
    "muster": (1, 2, 1, None),
    "assess": (1, 2, 1, 3),
    "warrant": (1, 3, 1, None),
    "command": (1, 2, 1, None),
    "vigil": (1, 2, 1, None),
    "breakthrough": (1, 2, 1, 3),
    "mobilize": (1, 2, 1, None),
    "assemble": (1, 2, 1, None),
    "refit": (1, 2, 1, None),
    "collect": (1, 3, 1, None),
    "buyout": (1, 2, 1, None),
    "extort": (1, 2, 1, None),
    "fallback": (1, 2, 1, None),
}
ORIGINS = {
    "muster": "government",
    "assess": "government",
    "warrant": "government",
    "command": "military",
    "vigil": "military",
    "breakthrough": "military",
    "mobilize": "military",
    "assemble": "industry",
    "refit": "industry",
    "collect": "commerce",
    "buyout": "commerce",
    "extort": "underworld",
    "fallback": "underworld",
}


class KeywordSourceTests(unittest.TestCase):
    def test_all_13_launch_keyword_sources_exist_with_exact_bounds_and_reminders(self) -> None:
        keywords_dir = REPO_ROOT / "data" / "generations" / "gen-01" / "source" / "keywords"
        files = sorted(path.stem for path in keywords_dir.glob("*.yaml"))
        self.assertEqual(tuple(files), LAUNCH_IDS)
        for keyword_id in LAUNCH_IDS:
            raw = content_compile.load_yaml_file(keywords_dir / f"{keyword_id}.yaml")
            self.assertEqual(raw["id"], keyword_id)
            self.assertEqual(raw["status"], "accepted")
            self.assertEqual(raw["set"], "core")
            self.assertNotIn("faction", raw, "keywords are ownerless; no faction field is allowed")
            self.assertEqual(raw.get("origin"), ORIGINS[keyword_id])
            self.assertEqual(raw["reminder"], REMINDERS[keyword_id])
            self.assertEqual(list(raw["params"].keys()), ["n"])
            minimum, maximum, default, elite_max = EXPECTED_BOUNDS[keyword_id]
            n_spec = raw["params"]["n"]
            self.assertEqual(n_spec["type"], "bounded_int")
            self.assertEqual(n_spec["min"], minimum)
            self.assertEqual(n_spec["max"], maximum)
            self.assertEqual(n_spec["default"], default)
            self.assertEqual(n_spec.get("elite_max"), elite_max)
            self.assertTrue(raw["abilities"])

    def test_compiled_keywords_and_sample_cards_validate_schema_v2(self) -> None:
        validator = validate_content.ContentValidator(REPO_ROOT)
        bundle, _files = compiled_repo()
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        self.assertEqual(sorted(kw["id"] for kw in bundle.keywords), list(LAUNCH_IDS))
        for keyword in bundle.keywords:
            errors = validator.validate_schema_v2("keyword", keyword)
            self.assertEqual(errors, [], f"keyword/{keyword['id']}: {errors}")
            self.assertNotIn("faction", keyword)
            description = REMINDERS[keyword["id"]].replace("{n}", "N")
            self.assertEqual(keyword["description"], description)
            self.assertGreater(keyword["cost_points_per_amount"], 0.0, keyword["id"])
        for card in bundle.cards:
            errors = validator.validate_schema_v2("card", card)
            self.assertEqual(errors, [], f"card/{card['id']}: {errors}")
        sample = next(card for card in bundle.cards if card["id"] == "gov_u_tax_assessor")
        self.assertEqual(sample["keyword_expansion"], "literal")
        self.assertEqual(
            sample["rules_text"],
            "Muster 1 (When this unit enters from your hand, create 1 1/1 Citizen tokens.)\n"
            "Assess 1 (Whenever this unit attacks, the defending player gains 1 Debt.)",
        )
        self.assertEqual(len(sample["abilities"]), 2)
        self.assertEqual(sample["abilities"][0]["keyword_id"], "muster")
        self.assertEqual(sample["abilities"][0]["name"], "Muster 1")
        self.assertEqual(sample["abilities"][0]["effects"][0]["count"], 1)
        self.assertEqual(sample["abilities"][1]["keyword_id"], "assess")
        self.assertEqual(sample["abilities"][1]["name"], "Assess 1")
        self.assertEqual(
            sample["keywords"],
            [{"id": "muster", "params": {"n": 1}}, {"id": "assess", "params": {"n": 1}}],
        )


class KeywordPipelineTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self._temp_dir.name)
        copy_tiny_content_repo(self.root, keywords=ALL_KEYWORDS)

    def tearDown(self) -> None:
        self._temp_dir.cleanup()

    def compile(self):
        return content_compile.compile_source(self.root)

    def _assert_diag(self, bundle, code: str, definition_id: str) -> None:
        matching = [d for d in bundle.diagnostics if d.code == code and d.definition_id == definition_id]
        self.assertTrue(
            matching,
            f"missing {code} for {definition_id}; got {[d.render() for d in bundle.diagnostics]}",
        )

    def test_ownerless_keywords_work_on_any_faction_and_origin_is_catalog_only(self) -> None:
        write_source_yaml(
            self.root,
            "cards/government/gov_u_extort_carrier.yaml",
            sample_unit(
                "gov_u_extort_carrier",
                faction="government",
                name="Extort Carrier",
                keywords=[{"id": "extort", "n": 2}],
            ),
        )
        write_source_yaml(
            self.root,
            "cards/industry/ind_u_muster_carrier.yaml",
            sample_unit(
                "ind_u_muster_carrier",
                faction="industry",
                name="Muster Carrier",
                keywords=[{"id": "muster", "n": 1}],
            ),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_collect_carrier.yaml",
            sample_unit(
                "mil_u_collect_carrier",
                faction="military",
                name="Collect Carrier",
                keywords=[{"id": "collect", "n": 2}],
            ),
        )
        bundle, files = self.compile()
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        by_id = {card["id"]: card for card in bundle.cards}
        self.assertEqual(by_id["gov_u_extort_carrier"]["abilities"][0]["keyword_id"], "extort")
        self.assertEqual(by_id["gov_u_extort_carrier"]["abilities"][0]["effects"][0]["amount"], 2)
        self.assertIn(
            "Extort 2 (Whenever this unit attacks, gain 2 Leverage.)",
            by_id["gov_u_extort_carrier"]["rules_text"],
        )
        self.assertEqual(by_id["ind_u_muster_carrier"]["abilities"][0]["keyword_id"], "muster")
        self.assertEqual(by_id["mil_u_collect_carrier"]["abilities"][0]["keyword_id"], "collect")
        self.assertTrue(files)

    def test_keyword_source_rejects_faction_field_and_bad_param_bounds(self) -> None:
        path = self.root / "data" / "generations" / "gen-01" / "source" / "keywords" / "custom_keyword.yaml"
        bad = {
            "id": "custom_keyword",
            "name": "Custom Keyword",
            "set": "core",
            "status": "experimental",
            "faction": "government",
            "params": {"n": {"type": "bounded_int", "min": 1, "max": 2, "default": 1}},
            "reminder": "Do {n} things.",
            "abilities": [{"kind": "static", "effects": [{"op": "gain_life", "amount": 1}]}],
            "design": {"intent": "Invalid faction field fixture.", "source_decision": "test"},
        }
        write_source_yaml(self.root, "keywords/custom_keyword.yaml", bad)
        bundle = content_compile.load_source_bundle(self.root)
        self.assertNotIn("custom_keyword", [kw["id"] for kw in bundle.keywords])
        self.assertIn("SOURCE_SCHEMA", [d.code for d in bundle.diagnostics])
        path.unlink()
        muster_path = self.root / "data" / "generations" / "gen-01" / "source" / "keywords" / "muster.yaml"
        muster = content_compile.load_yaml_file(muster_path)
        altered = copy.deepcopy(muster)
        altered["params"]["n"]["max"] = 3
        write_source_yaml(self.root, "keywords/muster.yaml", altered)
        bundle2 = content_compile.load_source_bundle(self.root)
        self._assert_diag(bundle2, "KEYWORD_PARAM_BOUNDS", "muster")

    def test_parameter_validation_rejects_out_of_range_unknown_and_non_integer(self) -> None:
        cases: dict[str, tuple[dict[str, Any], str]] = {
            "mil_u_over_max": (
                sample_unit("mil_u_over_max", name="Over Max", tier="tier_1", keywords=[{"id": "muster", "n": 3}]),
                "KEYWORD_PARAM_BOUNDS",
            ),
            "mil_u_below_min": (
                sample_unit("mil_u_below_min", name="Below Min", keywords=[{"id": "muster", "n": 0}]),
                "KEYWORD_PARAM_BOUNDS",
            ),
            "mil_u_unknown_key": (
                sample_unit(
                    "mil_u_unknown_key",
                    name="Unknown Key",
                    keywords=[{"id": "muster", "params": {"n": 1, "m": 2}}],
                ),
                "UNKNOWN_KEYWORD_PARAM",
            ),
            "mil_u_assess_elite_bad": (
                sample_unit(
                    "mil_u_assess_elite_bad",
                    name="Elite Bad",
                    tier="tier_2",
                    keywords=[{"id": "assess", "n": 3}],
                ),
                "KEYWORD_PARAM_BOUNDS",
            ),
        }
        for card_id, (card_def, code) in cases.items():
            write_source_yaml(self.root, f"cards/military/{card_id}.yaml", card_def)
            bundle = content_compile.load_source_bundle(self.root)
            self._assert_diag(bundle, code, card_id)
            (
                self.root
                / "data"
                / "generations"
                / "gen-01"
                / "source"
                / "cards"
                / "military"
                / f"{card_id}.yaml"
            ).unlink()

    def test_boundary_param_reminder_text_and_elite_max(self) -> None:
        write_source_yaml(
            self.root,
            "cards/military/mil_u_muster_one.yaml",
            sample_unit("mil_u_muster_one", name="Muster One", keywords=[{"id": "muster", "n": 1}]),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_muster_two.yaml",
            sample_unit("mil_u_muster_two", name="Muster Two", keywords=[{"id": "muster", "n": 2}]),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_warrant_three.yaml",
            sample_unit("mil_u_warrant_three", name="Warrant Three", keywords=[{"id": "warrant", "n": 3}]),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_warrant_default.yaml",
            sample_unit("mil_u_warrant_default", name="Warrant Default", keywords=[{"id": "warrant"}]),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_collect_three.yaml",
            sample_unit("mil_u_collect_three", name="Collect Three", keywords=[{"id": "collect", "n": 3}]),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_assess_elite.yaml",
            sample_unit("mil_u_assess_elite", name="Assess Elite", tier="tier_3", keywords=[{"id": "assess", "n": 3}]),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_breakthrough_elite.yaml",
            sample_unit(
                "mil_u_breakthrough_elite",
                name="Breakthrough Elite",
                tier="tier_3",
                keywords=[{"id": "breakthrough", "n": 3}],
            ),
        )
        bundle, _files = self.compile()
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        cards = {card["id"]: card for card in bundle.cards}
        self.assertEqual(
            cards["mil_u_muster_one"]["rules_text"],
            "Muster 1 (When this unit enters from your hand, create 1 1/1 Citizen tokens.)",
        )
        self.assertEqual(
            cards["mil_u_muster_two"]["rules_text"],
            "Muster 2 (When this unit enters from your hand, create 2 1/1 Citizen tokens.)",
        )
        self.assertIn(
            "Warrant 3 (Whenever this unit attacks, you may pin target opposing unit with power 3 or less.)",
            cards["mil_u_warrant_three"]["rules_text"],
        )
        self.assertIn(
            "Warrant 1 (Whenever this unit attacks, you may pin target opposing unit with power 1 or less.)",
            cards["mil_u_warrant_default"]["rules_text"],
        )
        self.assertEqual(cards["mil_u_warrant_default"]["keywords"], [{"id": "warrant", "params": {"n": 1}}])
        self.assertIn(
            "Collect 3 (Whenever this unit attacks, if the defending player has Debt, this unit gets +3/+0 until end of turn.)",
            cards["mil_u_collect_three"]["rules_text"],
        )
        self.assertIn("Assess 3", cards["mil_u_assess_elite"]["rules_text"])
        self.assertEqual(cards["mil_u_assess_elite"]["abilities"][0]["effects"][0]["amount"], 3)
        self.assertIn("Breakthrough 3", cards["mil_u_breakthrough_elite"]["rules_text"])
        self.assertEqual(cards["mil_u_breakthrough_elite"]["abilities"][0]["effects"][0]["amount"], 3)
        self.assertEqual(cards["mil_u_muster_two"]["abilities"][0]["effects"][0]["count"], 2)

    def test_all_13_keyword_templates_compile_to_canonical_ability_specs(self) -> None:
        bundle, _files = self.compile()
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        keywords = {kw["id"]: kw for kw in bundle.keywords}
        self.assertEqual(tuple(sorted(keywords)), LAUNCH_IDS)

        def expanded(keyword_id: str, n: int = 1) -> dict[str, Any]:
            return card_cost.expand_keyword_abilities(keywords[keyword_id], {"n": n})[0]

        def no_placeholders(value: Any) -> bool:
            return "{n}" not in json.dumps(value)

        muster = expanded("muster", 2)
        self.assertEqual(muster["trigger"], "unit_deployed")
        self.assertEqual(muster["event_filter"]["op"], "eq")
        self.assertEqual(muster["event_filter"]["left"], {"op": "event_field", "field": "subject"})
        self.assertEqual(muster["event_filter"]["right"], {"op": "ref", "path": "source.instance_id"})
        self.assertEqual(
            muster["effects"][0],
            {"op": "create_token", "token": "citizen_token", "count": 2, "controller": "controller"},
        )

        assess = expanded("assess", 2)
        self.assertEqual(assess["trigger"], "unit_attacks")
        self.assertEqual(
            assess["effects"][0],
            {"op": "add_counter", "counter": "debt", "amount": 2, "selector": "defending_player"},
        )
        self.assertEqual(assess["selectors"]["defending_player"]["controller"], "defending_player")
        self.assertEqual(assess["selectors"]["defending_player"]["kinds"], ["player"])

        warrant = expanded("warrant", 3)
        self.assertEqual(warrant["trigger"], "unit_attacks")
        self.assertEqual(warrant["effects"][0]["op"], "may")
        self.assertEqual(
            warrant["effects"][0]["then"][0],
            {"op": "add_status", "status": "pinned", "selector": "target"},
        )
        self.assertEqual(warrant["selectors"]["target"]["filters"], [{"id": "power_lte", "params": {"n": 3}}])
        self.assertEqual(warrant["selectors"]["target"]["controller"], "opposing")

        command = expanded("command", 2)
        self.assertEqual(command["trigger"], "unit_deployed")
        self.assertEqual(
            command["effects"][0],
            {"op": "add_counter", "counter": "command", "amount": 2, "selector": "controller_player"},
        )
        self.assertEqual(command["selectors"]["controller_player"]["controller"], "self")

        vigil = expanded("vigil", 2)
        self.assertEqual(vigil["trigger"], "unit_blocks")
        self.assertEqual(vigil["selectors"]["attacker"]["event_binding"], "attacker")
        self.assertEqual(
            vigil["effects"][0],
            {
                "op": "modify_stats",
                "selector": "attacker",
                "power": -2,
                "toughness": 0,
                "duration": "until_end_of_turn",
            },
        )

        breakthrough = expanded("breakthrough", 2)
        self.assertEqual(breakthrough["kind"], "static")
        self.assertNotIn("trigger", breakthrough)
        self.assertEqual(breakthrough["effects"][0], {"op": "breakthrough", "amount": 2})

        mobilize = expanded("mobilize", 2)
        self.assertEqual(mobilize["trigger"], "unit_processed")
        self.assertEqual(
            mobilize["event_filter"],
            {
                "op": "eq",
                "left": {"op": "event_field", "field": "actor_seat"},
                "right": {"op": "ref", "path": "source.controller"},
            },
        )
        self.assertEqual(mobilize["effects"][0]["power"], 2)
        self.assertEqual(mobilize["effects"][0]["toughness"], 0)

        assemble = expanded("assemble", 2)
        self.assertEqual(assemble["trigger"], "turn_started")
        self.assertEqual(assemble["event_filter"]["left"], {"op": "event_field", "field": "active_seat"})
        self.assertEqual(assemble["effects"][0]["op"], "may")
        self.assertEqual(assemble["effects"][0]["cost"], [{"type": "commit", "target": "self_unit"}])
        self.assertEqual(assemble["effects"][0]["then"][0]["op"], "create_token")
        self.assertEqual(assemble["effects"][0]["then"][0]["count"], 2)

        refit = expanded("refit", 2)
        self.assertEqual(refit["trigger"], "unit_deployed")
        may = refit["effects"][0]
        self.assertEqual(may["op"], "may")
        self.assertEqual(may["then"][0]["op"], "choose")
        self.assertEqual(
            may["then"][1],
            {
                "op": "move_counter",
                "counter": "+1/+1",
                "amount": 2,
                "source": "source_unit",
                "destination": "other_unit",
                "up_to": True,
                "direction": "either",
            },
        )
        self.assertEqual(refit["selectors"]["other_unit"]["filters"], [{"id": "other"}])

        collect = expanded("collect", 2)
        self.assertEqual(collect["trigger"], "unit_attacks")
        self.assertEqual(
            collect["condition"],
            {"op": "gte", "left": {"op": "ref", "path": "player.defending_player.debt"}, "right": 1},
        )
        self.assertEqual(collect["effects"][0]["power"], 2)

        buyout = expanded("buyout", 2)
        self.assertEqual(buyout["trigger"], "unit_deployed")
        self.assertEqual(buyout["effects"][0]["cost"], [{"type": "sacrifice", "target": "other_unit"}])
        self.assertEqual(
            buyout["effects"][0]["then"][0],
            {"op": "add_counter", "counter": "+1/+1", "amount": 2, "selector": "self_unit"},
        )

        extort = expanded("extort", 2)
        self.assertEqual(extort["trigger"], "unit_attacks")
        self.assertEqual(
            extort["effects"][0],
            {"op": "add_counter", "counter": "leverage", "amount": 2, "selector": "controller_player"},
        )

        fallback = expanded("fallback", 2)
        self.assertEqual(fallback["trigger"], "unit_destroyed")
        self.assertTrue(fallback["resolve_after_leave"])
        self.assertEqual(fallback["event_filter"]["op"], "all")
        self.assertEqual(
            fallback["effects"][0],
            {"op": "create_token", "token": "citizen_token", "count": 2, "controller": "owner"},
        )

        for keyword_id in LAUNCH_IDS:
            minimum, maximum, _default, elite_max = EXPECTED_BOUNDS[keyword_id]
            candidates = {minimum, maximum}
            if elite_max is not None:
                candidates.add(elite_max)
            for n in sorted(candidates):
                self.assertTrue(no_placeholders(expanded(keyword_id, n)), f"{keyword_id} n={n}")


class KeywordCostTests(unittest.TestCase):
    def test_cost_weights_are_template_derived_and_explain_shows_expansion(self) -> None:
        model = card_cost.load_model()
        self.assertEqual(sorted(model["keyword_templates"]["by_keyword"]), list(LAUNCH_IDS))
        keywords = {kw["id"]: kw for kw in card_cost.load_keywords()}
        dev_keywords = json.loads(
            (REPO_ROOT / "data" / "generations" / "gen-01" / "compiled" / "dev" / "keywords.json").read_text(
                encoding="utf-8"
            )
        )
        for kw in dev_keywords:
            keywords[kw["id"]] = kw
        tiers = {tier["id"]: tier for tier in card_cost.load_tiers()}
        dev_cards = json.loads(
            (
                REPO_ROOT
                / "data"
                / "generations"
                / "gen-01"
                / "compiled"
                / "dev"
                / "cards"
                / "government.json"
            ).read_text(encoding="utf-8")
        )
        card = next(c for c in dev_cards if c["id"] == "gov_u_tax_assessor")
        breakdown = card_cost.card_breakdown(card, model, keywords, tiers)
        self.assertEqual(len(breakdown["keyword_expansions"]), 2)
        expansion = next(e for e in breakdown["keyword_expansions"] if e["id"] == "muster")
        self.assertEqual(expansion["params"], {"n": 1})
        self.assertEqual(expansion["abilities"][0]["effects"][0]["count"], 1)
        self.assertGreater(expansion["points"], 0.0)
        self.assertAlmostEqual(
            breakdown["keywords"], sum(e["points"] for e in breakdown["keyword_expansions"])
        )
        tuned = copy.deepcopy(model)
        tuned["keyword_templates"]["by_keyword"]["muster"]["cost_multiplier"] = 2.0
        self.assertAlmostEqual(
            card_cost.keyword_points({"id": "muster", "params": {"n": 1}}, keywords, tuned),
            expansion["points"] * 2.0,
        )
        for keyword_id in LAUNCH_IDS:
            base_points = card_cost.keyword_points({"id": keyword_id, "params": {"n": 1}}, keywords, model)
            self.assertGreater(base_points, 0.0, keyword_id)
        for keyword_id in ("muster", "assess", "command", "assemble", "collect", "extort", "buyout", "fallback"):
            p1 = card_cost.keyword_points({"id": keyword_id, "params": {"n": 1}}, keywords, model)
            p2 = card_cost.keyword_points({"id": keyword_id, "params": {"n": 2}}, keywords, model)
            self.assertGreater(p2, p1, keyword_id)

    def test_explain_cli_shows_keyword_expansion(self) -> None:
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            code = card_cost.main(["--explain", "gov_u_tax_assessor"])
        self.assertEqual(code, 0)
        payload = json.loads(stdout.getvalue())
        self.assertEqual(payload["keyword_expansions"][0]["id"], "muster")
        self.assertEqual(payload["keyword_expansions"][0]["abilities"][0]["effects"][0]["count"], 1)
        stdout2 = io.StringIO()
        with contextlib.redirect_stdout(stdout2):
            code2 = card_cost.main(["--explain-keyword", "assemble", "--n", "2"])
        self.assertEqual(code2, 0)
        keyword_payload = json.loads(stdout2.getvalue())
        self.assertEqual(keyword_payload["params"], {"n": 2})
        self.assertEqual(keyword_payload["abilities"][0]["effects"][0]["then"][0]["count"], 2)
        self.assertEqual(keyword_payload["abilities"][0]["effects"][0]["cost"][0]["type"], "commit")
        self.assertGreater(keyword_payload["points"], 0.0)


class KeywordRegistryDriftTests(unittest.TestCase):
    def test_registry_launch_keywords_match_source_definitions_and_probes(self) -> None:
        registry = vr.load_registry()
        self.assertEqual(vr.validate_registry(registry), [])
        source_dir = REPO_ROOT / "data" / "generations" / "gen-01" / "source" / "keywords"
        self.assertEqual(tuple(sorted(vr.ids_by_status(registry, "keywords", "launch"))), LAUNCH_IDS)
        for keyword_id in LAUNCH_IDS:
            entry = vr.lookup(registry, "keywords", keyword_id)
            raw = content_compile.load_yaml_file(source_dir / f"{keyword_id}.yaml")
            self.assertEqual(entry["params"], raw["params"])
            self.assertEqual(entry["status"], "launch")
            self.assertEqual(entry["handler_status"], "implemented")
            self.assertEqual(entry["cost_weight"], f"card_cost:{keyword_id}")
            self.assertEqual(entry["probe"], f"scenario_probe:keyword:{keyword_id}")
            self.assertTrue(entry.get("ownerless"))
            self.assertEqual(entry["rules_text"], REMINDERS[keyword_id].replace("{n}", "N"))
            self.assertNotIn("faction", entry)
        vocab_text = (REPO_ROOT / "src" / "sim" / "scenario_probe_vocab.gd").read_text(encoding="utf-8")
        self.assertIn("KEYWORD_PROBE_IDS", vocab_text)
        self.assertIn("keyword_probes_exercised", vocab_text)
        for keyword_id in LAUNCH_IDS:
            self.assertIn(f'"{keyword_id}"', vocab_text)
        model = json.loads((REPO_ROOT / "data" / "sim" / "card-cost-model.json").read_text(encoding="utf-8"))
        self.assertEqual(sorted(model["keyword_templates"]["by_keyword"]), list(LAUNCH_IDS))
        for keyword_id in LAUNCH_IDS:
            self.assertIn(keyword_id, model["keyword_templates"]["by_keyword"])
        for op_id in ("add_counter", "remove_counter", "move_counter", "add_status", "breakthrough"):
            op_entry = vr.lookup(registry, "ops", op_id)
            self.assertIsNotNone(op_entry, op_id)
            self.assertEqual(op_entry["status"], "launch")
            weight = str(op_entry["cost_weight"])
            prefix, key = weight.split(".", 1)
            self.assertIn(prefix, ("effect_points", "reset_effect_points"), weight)
            self.assertIn(key, model[prefix])


if __name__ == "__main__":
    unittest.main()
