"""Tests for shared Gen-1 content lint rules (RESET-19).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import copy
import io
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))
TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

import content_compile  # noqa: E402
import content_lint  # noqa: E402
import vocabulary_registry  # noqa: E402
from content_fixtures import (  # noqa: E402
    copy_tiny_content_repo,
    sample_unit,
    write_source_text,
    write_source_yaml,
)
from repo_snapshot import repo_bundle  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


def codes(issues: list[content_lint.LintIssue]) -> set[str]:
    return {issue.code for issue in issues}


def card(definition_id: str, **extra: Any) -> dict[str, Any]:
    return sample_unit(definition_id, name=extra.pop("name", definition_id.title()), **extra)


LAUNCH_KEYWORDS = {
    "muster": "Muster",
    "assess": "Assess",
    "trample": "Trample",
    "mobilize": "Mobilize",
    "haste": "Haste",
    "buyout": "Buyout",
    "extort": "Extort",
}


def write_launch_keyword_definitions(root: Path) -> None:
    keywords_dir = content_compile.source_dir(root) / "keywords"
    if keywords_dir.is_dir():
        for existing in sorted(keywords_dir.glob("*.yaml")):
            existing.unlink()
    # Use registry definitions for accurate param bounds
    registry = vocabulary_registry.load_registry(REPO_ROOT / "data" / "content" / "effect-vocabulary.json")
    for keyword_id in LAUNCH_KEYWORDS.keys():
        reg_entry = None
        for entry in registry.get("keywords", []):
            if entry.get("id") == keyword_id:
                reg_entry = entry
                break
        if not reg_entry:
            continue
        params = reg_entry.get("params", {"n": {"type": "bounded_int", "min": 1, "max": 1, "default": 1}})
        write_source_yaml(
            root,
            f"keywords/{keyword_id}.yaml",
            {
                "id": keyword_id,
                "name": reg_entry.get("display_name", keyword_id),
                "set": "core",
                "status": "experimental",
                "params": params,
                "cost_points_per_amount": 1.0,
                "reminder": reg_entry.get("reminder", "Test keyword."),
                "abilities": reg_entry.get("abilities", []),
                "design": {"intent": "Test launch keyword fixture.", "source_decision": "test"},
            },
        )


def rewrite_pool_targets(root: Path, pool_targets: dict[str, Any]) -> None:
    set_path = content_compile.source_dir(root) / "set.yaml"
    set_data = content_compile.load_yaml_file(set_path)
    if pool_targets:
        set_data["pool_targets"] = pool_targets
    else:
        set_data.pop("pool_targets", None)
    set_path.write_text(content_compile.dump_yaml_text(set_data), encoding="utf-8", newline="\n")


def write_pool_cards(root: Path, extra_cards: list[dict[str, Any]] | None = None) -> None:
    cards_dir = content_compile.source_dir(root) / "cards"
    if cards_dir.is_dir():
        for existing in sorted(cards_dir.rglob("*.yaml")):
            existing.unlink()
    pair = {"keyword_pair_approval": "test-batch"}
    pool_cards = [
        card(
            "ind_u_kw_a",
            name="Industry Keyword Carrier",
            faction="industry",
            keywords=[{"id": "muster", "n": 1}, {"id": "assess", "n": 1}],
            design={"intent": "Cross-exemplar fixture.", "source_decision": "test", **pair},
        ),
        card(
            "com_u_kw_a",
            name="Commerce Keyword Carrier",
            faction="commerce",
            keywords=[{"id": "trample", "n": 1}, {"id": "mobilize", "n": 1}],
            design={"intent": "Cross-exemplar fixture.", "source_decision": "test", **pair},
        ),
        card(
            "mil_u_kw_a",
            name="Military Keyword Carrier",
            faction="military",
            keywords=[{"id": "haste", "n": 1}, {"id": "buyout", "n": 1}],
            design={"intent": "Cross-exemplar fixture.", "source_decision": "test", **pair},
        ),
        card(
            "gov_u_kw_a",
            name="Government Keyword Carrier",
            faction="government",
            keywords=[{"id": "extort", "n": 1}],
        ),
        card(
            "und_u_kw_a",
            name="Underworld Unit",
            faction="underworld",
        ),
    ]
    for extra in extra_cards or []:
        pool_cards.append(extra)
    for item in pool_cards:
        faction = str(item.get("faction", "military"))
        if item.get("type", "unit") != "unit":
            item.pop("stats", None)
        write_source_yaml(root, f"cards/{faction}/{item['id']}.yaml", item)


MINIMAL_POOL_TARGETS: dict[str, Any] = {
    "cards_total": {"min": 5, "max": 5},
    "per_faction_cards": {"min": 1, "max": 1},
    "per_faction_units_min": 1,
    "per_faction_non_units_min": 0,
    "per_faction_non_unit_types_min": 0,
    "tier_share_targets": {"tier_1": 1.0},
    "tier_share_tolerance": 0.1,
    "unit_share_min": 0.0,
    "tier_unit_share_min": 0.0,
    "non_unit_type_share_max": 0.25,
    "keyword_cards_min": 0,
    "cross_exemplars_min": 0,
}


class LintFixtures(unittest.TestCase):
    def setUp(self) -> None:
        self._temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self._temp_dir.name)
        copy_tiny_content_repo(self.root)

    def tearDown(self) -> None:
        self._temp_dir.cleanup()

    def add_keyword(self, keyword_id: str = "muster_two", name: str = "Muster Two") -> None:
        write_source_yaml(
            self.root,
            f"keywords/{keyword_id}.yaml",
            {
                "id": keyword_id,
                "name": name,
                "set": "core",
                "status": "experimental",
                "params": {"n": {"type": "bounded_int", "min": 1, "max": 2, "default": 1}},
                "cost_points_per_amount": 1.0,
                "reminder": "When this unit enters from your hand, create {n} 1/1 Citizen tokens.",
                "abilities": [
                    {
                        "kind": "triggered",
                        "trigger": "unit_deployed",
                        "effects": [
                            {"op": "create_token", "token": "citizen_token", "count": "{n}"}
                        ],
                    }
                ],
                "design": {"intent": "Test keyword fixture.", "source_decision": "test"},
            },
        )


class ContentLintRepositoryTests(unittest.TestCase):
    def test_repository_source_is_lint_clean_and_deterministic(self) -> None:
        bundle = repo_bundle()
        first = content_lint.lint_source(REPO_ROOT, bundle=bundle)
        second = content_lint.lint_source(REPO_ROOT, bundle=bundle)
        self.assertEqual([], [issue.render() for issue in first])
        self.assertEqual(first, second)
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            self.assertEqual(content_lint.main(["--root", str(REPO_ROOT)]), 0)
        self.assertIn("0 issue(s)", stdout.getvalue())
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_lint.main(["--root", str(REPO_ROOT), "--all-statuses"]), 0)

    def test_lint_source_reuses_supplied_bundle_without_recompiling(self) -> None:
        from unittest import mock

        bundle = repo_bundle()
        with mock.patch.object(
            content_compile,
            "load_source_bundle",
            side_effect=AssertionError("cached bundle should be reused"),
        ):
            issues = content_lint.lint_source(REPO_ROOT, bundle=bundle)
        self.assertEqual(issues, [])

    def test_lint_issue_rendering_and_shared_linter_entry_point(self) -> None:
        issue = content_lint.LintIssue("CODE", "path.yaml", "message", "id")
        self.assertEqual(issue.render(), "[CODE] path.yaml [id]: message")
        self.assertEqual(
            content_lint.LintIssue("CODE", "path.yaml", "message").render(),
            "[CODE] path.yaml: message",
        )
        self.assertTrue(hasattr(content_lint, "ContentLinter"))


class ContentLintRuleTests(LintFixtures):
    def test_banned_legacy_and_reserved_keywords_and_vocabulary(self) -> None:
        write_source_yaml(
            self.root,
            "keywords/overclock.yaml",
            {
                "id": "overclock",
                "name": "Overclock",
                "set": "core",
                "status": "experimental",
                "params": {"n": {"type": "bounded_int", "min": 1, "max": 2, "default": 1}},
                "cost_points_per_amount": 1.0,
                "reminder": "At the start of your turn, gain {n} generic capacity.",
                "abilities": [
                    {
                        "kind": "triggered",
                        "trigger": "turn_started",
                        "effects": [{"op": "draw_cards", "count": "{n}"}],
                    }
                ],
                "design": {"intent": "Banned legacy keyword fixture.", "source_decision": "test"},
            },
        )
        issues = content_lint.lint_source(self.root)
        self.assertIn("BANNED_KEYWORD", codes(issues))
        self.assertIn("BANNED_VOCABULARY", codes(issues))
        # Retired Shield vocabulary and legacy ops.
        write_source_yaml(
            self.root,
            "cards/government/gov_x_shield_legacy.yaml",
            {
                "id": "gov_x_shield_legacy",
                "name": "Old Shield Writ",
                "set": "core",
                "status": "experimental",
                "faction": "government",
                "type": "directive",
                "tier": "tier_1",
                "abilities": [
                    {
                        "kind": "activated",
                        "timing": "development",
                        "name": "Old Writ",
                        "effects": [
                            {"op": "gain_shield", "amount": 2},
                            {"op": "extra_processing"},
                        ],
                    }
                ],
                "rules_text": "Gain 2 Shield.",
                "design": {"intent": "Legacy vocab fixture.", "source_decision": "test"},
            },
        )
        issues = content_lint.lint_source(self.root)
        self.assertIn("LEGACY_OP", codes(issues))
        self.assertIn("RESERVED_OP", codes(issues))
        self.assertIn("BANNED_VOCABULARY", codes(issues))
        # Reserved op name appears even on a schema-invalid raw ability payload.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_reserved_op.yaml",
            card(
                "mil_u_reserved_op",
                name="Reserved Op Probe",
                abilities=[
                    {
                        "kind": "triggered",
                        "trigger": "unit_deployed",
                        "effects": [{"op": "grant_keyword", "selector": "x"}],
                    }
                ],
            ),
        )
        issues = content_lint.lint_source(self.root)
        self.assertIn("RESERVED_OP", codes(issues))
        self.assertIn("SOURCE_SCHEMA", codes(issues))

    def test_keyword_count_caps_pair_approval_and_faction_cap(self) -> None:
        self.add_keyword()
        # Isolate the fixture from repository cards so the pair cap counts only test cards.
        military_dir = content_compile.source_dir(self.root) / "cards" / "military"
        if military_dir.is_dir():
            for existing in sorted(military_dir.glob("*.yaml")):
                existing.unlink()
        # 3 keywords is never allowed.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_three_keywords.yaml",
            card(
                "mil_u_three_keywords",
                name="Three Keywords",
                keywords=[
                    {"id": "muster", "n": 1},
                    {"id": "fallback", "n": 1},
                    {"id": "muster_two", "n": 1},
                ],
            ),
        )
        issues = content_lint.lint_source(self.root)
        self.assertIn("KEYWORD_COUNT_MAX", codes(issues))
        # 2 keywords require explicit approval.
        pair_kw = [{"id": "muster", "n": 1}, {"id": "fallback", "n": 1}]
        write_source_yaml(
            self.root,
            "cards/military/mil_u_pair_a.yaml",
            card("mil_u_pair_a", name="Pair A", keywords=pair_kw),
        )
        issues = content_lint.lint_source(self.root)
        self.assertIn("KEYWORD_PAIR_NOT_APPROVED", codes(issues))
        # Approved pairs are allowed up to 2 per faction, then capped.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_pair_a.yaml",
            card(
                "mil_u_pair_a",
                name="Pair A",
                keywords=pair_kw,
                design={"intent": "Approved pair.", "keyword_pair_approval": "batch-1"},
            ),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_pair_b.yaml",
            card(
                "mil_u_pair_b",
                name="Pair B",
                keywords=pair_kw,
                design={"intent": "Approved pair.", "keyword_pair_approval": "batch-1"},
            ),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_pair_b")
        self.assertNotIn("KEYWORD_PAIR_FACTION_CAP", codes(issues))
        self.assertNotIn("KEYWORD_PAIR_NOT_APPROVED", codes(issues))
        write_source_yaml(
            self.root,
            "cards/military/mil_u_pair_c.yaml",
            card(
                "mil_u_pair_c",
                name="Pair C",
                keywords=pair_kw,
                design={"intent": "Third approved pair.", "keyword_pair_approval": "batch-1"},
            ),
        )
        issues = content_lint.lint_source(self.root)
        third_issues = [issue for issue in issues if issue.definition_id == "mil_u_pair_c"]
        self.assertIn("KEYWORD_PAIR_FACTION_CAP", codes(third_issues))
        self.assertNotIn("KEYWORD_PAIR_NOT_APPROVED", codes(third_issues))

    def test_keyword_placement_and_param_bounds(self) -> None:
        # Keyword placement: muster is unit-only in the registry.
        write_source_yaml(
            self.root,
            "cards/military/mil_i_keyworded.yaml",
            {
                "id": "mil_i_keyworded",
                "name": "Keyworded Works",
                "set": "core",
                "status": "experimental",
                "faction": "military",
                "type": "infrastructure",
                "tier": "tier_1",
                "keywords": [{"id": "muster", "n": 1}],
                "design": {"intent": "Placement fixture.", "source_decision": "test"},
            },
        )
        issues = content_lint.lint_source(self.root)
        self.assertIn("KEYWORD_PLACEMENT", codes(issues))
        # Param bounds exceed max.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_bad_param.yaml",
            card(
                "mil_u_bad_param",
                name="Bad Param",
                keywords=[{"id": "muster", "n": 3}],
            ),
        )
        issues = content_lint.lint_source(self.root)
        self.assertIn("KEYWORD_PARAM_BOUNDS", codes(issues))
        # Param below min.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_low_param.yaml",
            card(
                "mil_u_low_param",
                name="Low Param",
                keywords=[{"id": "muster", "n": 0}],
            ),
        )
        issues = content_lint.lint_source(self.root)
        low = [issue for issue in issues if issue.definition_id == "mil_u_low_param"]
        self.assertIn("KEYWORD_PARAM_BOUNDS", codes(low))
        # elite_max allows 3 only on tier_3 cards for a keyword that declares it.
        write_source_yaml(
            self.root,
            "keywords/breakthrough.yaml",
            {
                "id": "breakthrough",
                "name": "Breakthrough",
                "set": "core",
                "status": "experimental",
                "params": {
                    "n": {"type": "bounded_int", "min": 1, "max": 2, "default": 1, "elite_max": 3}
                },
                "cost_points_per_amount": 2.0,
                "reminder": "Excess combat damage probe {n}.",
                "abilities": [
                    {
                        "kind": "triggered",
                        "trigger": "unit_deployed",
                        "effects": [
                            {"op": "create_token", "token": "citizen_token", "count": "{n}"}
                        ],
                    }
                ],
                "design": {"intent": "Elite bound fixture.", "source_decision": "test"},
            },
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_elite_ok.yaml",
            card(
                "mil_u_elite_ok",
                name="Elite Breakthrough",
                tier="tier_3",
                keywords=[{"id": "breakthrough", "n": 3}],
            ),
        )
        write_source_yaml(
            self.root,
            "cards/military/mil_u_elite_bad.yaml",
            card(
                "mil_u_elite_bad",
                name="Nonelite Breakthrough",
                tier="tier_2",
                keywords=[{"id": "breakthrough", "n": 3}],
            ),
        )
        issues = content_lint.lint_source(self.root)
        elite_bad = [issue for issue in issues if issue.definition_id == "mil_u_elite_bad"]
        elite_ok = [issue for issue in issues if issue.definition_id == "mil_u_elite_ok"]
        self.assertIn("KEYWORD_PARAM_BOUNDS", codes(elite_bad))
        self.assertNotIn("KEYWORD_PARAM_BOUNDS", codes(elite_ok))
        # Keyword definition max exceeding launch registry max is rejected.
        muster_path = content_compile.source_dir(self.root) / "keywords" / "muster.yaml"
        muster = content_compile.load_yaml_file(muster_path)
        muster["params"]["n"]["max"] = 3
        muster_path.write_text(content_compile.dump_yaml_text(muster), encoding="utf-8", newline="\n")
        issues = content_lint.lint_source(self.root, card_id="muster")
        self.assertIn("KEYWORD_PARAM_BOUNDS", codes(issues))

    def test_life_loss_and_damage_op_alignment(self) -> None:
        mismatch = {
            "id": "gov_x_life_mismatch",
            "name": "Life Mismatch",
            "set": "core",
            "status": "experimental",
            "faction": "government",
            "type": "directive",
            "tier": "tier_1",
            "abilities": [
                {
                    "kind": "activated",
                    "timing": "development",
                    "name": "Drain",
                    "selectors": {"victim": {"controller": "opposing", "kinds": ["player"]}},
                    "effects": [{"op": "deal_damage", "selector": "victim", "amount": 2}],
                }
            ],
            "rules_text": "Target opponent loses 2 life.",
            "design": {"intent": "Alignment negative fixture.", "source_decision": "test"},
        }
        write_source_yaml(self.root, "cards/government/gov_x_life_mismatch.yaml", mismatch)
        issues = content_lint.lint_source(self.root, card_id="gov_x_life_mismatch")
        self.assertIn("LIFE_LOSS_OP_MISMATCH", codes(issues))
        self.assertIn("DAMAGE_TEXT_MISMATCH", codes(issues))
        ok = dict(mismatch)
        ok["id"] = "gov_x_life_ok"
        ok["name"] = "Life Ok"
        ok["abilities"] = [
            {
                "kind": "activated",
                "timing": "development",
                "name": "Drain",
                "effects": [{"op": "lose_life", "amount": 2}],
            }
        ]
        write_source_yaml(self.root, "cards/government/gov_x_life_ok.yaml", ok)
        issues = content_lint.lint_source(self.root, card_id="gov_x_life_ok")
        self.assertNotIn("LIFE_LOSS_OP_MISMATCH", codes(issues))
        self.assertNotIn("LIFE_LOSS_TEXT_MISMATCH", codes(issues))
        # Text says damage but the card only loses life.
        damage_mismatch = dict(ok)
        damage_mismatch["id"] = "gov_x_damage_mismatch"
        damage_mismatch["name"] = "Damage Mismatch"
        damage_mismatch["rules_text"] = "This card deals 2 damage to target opponent."
        write_source_yaml(self.root, "cards/government/gov_x_damage_mismatch.yaml", damage_mismatch)
        issues = content_lint.lint_source(self.root, card_id="gov_x_damage_mismatch")
        self.assertIn("DAMAGE_OP_MISMATCH", codes(issues))
        self.assertIn("LIFE_LOSS_TEXT_MISMATCH", codes(issues))

    def test_each_opponent_on_per_attack_trigger_rejected(self) -> None:
        bad = card(
            "mil_u_each_attack",
            name="Each Attack",
            tier="tier_2",
            stats={"power": 2, "toughness": 2},
            abilities=[
                {
                    "kind": "triggered",
                    "trigger": "attack_declared",
                    "selectors": {
                        "foes": {"controller": "each_opponent", "kinds": ["player"]}
                    },
                    "effects": [{"op": "deal_damage", "selector": "foes", "amount": 1}],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_each_attack.yaml", bad)
        issues = content_lint.lint_source(self.root, card_id="mil_u_each_attack")
        self.assertIn("EACH_OPPONENT_PER_ATTACK", codes(issues))
        # Bounded start-of-turn each-opponent effect is not a per-attack trigger.
        ok = card(
            "mil_u_each_turn",
            name="Each Turn",
            tier="tier_3",
            stats={"power": 1, "toughness": 2},
            abilities=[
                {
                    "kind": "triggered",
                    "trigger": "turn_started",
                    "selectors": {
                        "foes": {"controller": "each_opponent", "kinds": ["player"]}
                    },
                    "effects": [{"op": "deal_damage", "selector": "foes", "amount": 1}],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_each_turn.yaml", ok)
        issues = content_lint.lint_source(self.root, card_id="mil_u_each_turn")
        self.assertNotIn("EACH_OPPONENT_PER_ATTACK", codes(issues))

    def test_cost_modifiers_are_rejected(self) -> None:
        write_source_text(
            self.root,
            "cards/military/mil_u_cost_text.yaml",
            content_compile.dump_yaml_text(
                card(
                    "mil_u_cost_text",
                    name="Cost Text",
                    rules_text="Spells you cast cost 1 less.",
                )
            ),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_cost_text")
        self.assertIn("COST_MODIFIER_NOT_ALLOWED", codes(issues))
        # Authored cost fields are rejected at schema and lint level.
        write_source_text(
            self.root,
            "cards/military/mil_u_cost_field.yaml",
            content_compile.dump_yaml_text(
                card(
                    "mil_u_cost_field",
                    name="Cost Field",
                    abilities=[
                        {
                            "kind": "triggered",
                            "trigger": "unit_deployed",
                            "effects": [{"op": "draw_cards", "count": 1}],
                            "cost": {"generic": 1, "pips": {}},
                        }
                    ],
                )
            ),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_cost_field")
        self.assertIn("COST_MODIFIER_NOT_ALLOWED", codes(issues))
        self.assertIn("SOURCE_SCHEMA", codes(issues))

    def test_token_counter_status_allow_lists(self) -> None:
        # Token definitions must be one of the two launch profiles.
        write_source_yaml(
            self.root,
            "tokens/rogue_token.yaml",
            {
                "id": "rogue_token",
                "name": "Rogue",
                "set": "core",
                "status": "experimental",
                "factions": [],
                "power": 1,
                "toughness": 1,
                "rules_text": "",
                "abilities": [],
                "design": {"intent": "Rogue token fixture.", "source_decision": "test"},
            },
        )
        issues = content_lint.lint_source(self.root, card_id="rogue_token")
        self.assertIn("TOKEN_NOT_ALLOWED", codes(issues))
        (content_compile.source_dir(self.root) / "tokens" / "rogue_token.yaml").unlink()
        # Legacy token references in effects are rejected.
        legacy_token_card = {
            "id": "gov_x_legacy_token",
            "name": "Legacy Token",
            "set": "core",
            "status": "experimental",
            "faction": "government",
            "type": "directive",
            "tier": "tier_1",
            "abilities": [
                {
                    "kind": "activated",
                    "timing": "development",
                    "name": "Make Worker",
                    "effects": [
                        {"op": "create_token", "token": "ind_worker_token", "count": 1}
                    ],
                }
            ],
            "rules_text": "Create a 1/1 Foundry Worker token.",
            "design": {"intent": "Legacy token fixture.", "source_decision": "test"},
        }
        write_source_yaml(self.root, "cards/government/gov_x_legacy_token.yaml", legacy_token_card)
        issues = content_lint.lint_source(self.root, card_id="gov_x_legacy_token")
        self.assertIn("TOKEN_NOT_ALLOWED", codes(issues))
        # Counter/status allow-list rejects cut names in raw effect payloads.
        raw_effect = card(
            "mil_u_allow_list",
            name="Allow List Probe",
            abilities=[
                {
                    "kind": "triggered",
                    "trigger": "unit_deployed",
                    "effects": [
                        {
                            "op": "create_token",
                            "token": "citizen_token",
                            "count": 1,
                            "counter": "mandate",
                            "status": "suppression",
                        }
                    ],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_allow_list.yaml", raw_effect)
        issues = content_lint.lint_source(self.root, card_id="mil_u_allow_list")
        self.assertIn("COUNTER_NOT_ALLOWED", codes(issues))
        self.assertIn("STATUS_NOT_ALLOWED", codes(issues))

    def test_names_ids_paths_and_card_types(self) -> None:
        # Reserved launch name collision.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_muster_name.yaml",
            card("mil_u_muster_name", name="Muster"),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_muster_name")
        self.assertIn("NAME_COLLISION", codes(issues))
        # Duplicate source display name.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_tax_copy.yaml",
            card("mil_u_tax_copy", name="Tax Assessor"),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_tax_copy")
        self.assertIn("DUPLICATE_NAME", codes(issues))
        # ID convention mismatch (military faction card using government id prefix).
        write_source_yaml(
            self.root,
            "cards/military/gov_u_wrong_prefix.yaml",
            card("gov_u_wrong_prefix", name="Wrong Prefix", faction="military"),
        )
        issues = content_lint.lint_source(self.root, card_id="gov_u_wrong_prefix")
        self.assertIn("ID_CONVENTION", codes(issues))
        # Card folder must match primary faction.
        write_source_yaml(
            self.root,
            "cards/military/gov_u_wrong_folder.yaml",
            card("gov_u_wrong_folder", name="Wrong Folder", faction="government"),
        )
        issues = content_lint.lint_source(self.root, card_id="gov_u_wrong_folder")
        self.assertIn("CARD_PATH_FACTION", codes(issues))
        # File stem must match id.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_wrong_stem.yaml",
            card("mil_u_different_id", name="Different Id"),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_different_id")
        self.assertIn("PATH_ID_MISMATCH", codes(issues))
        # Leader / Doctrine id conventions.
        write_source_yaml(
            self.root,
            "leaders/gov_l_wrong_kind.yaml",
            {
                "id": "gov_x_wrong_kind",
                "name": "Wrong Kind Leader",
                "set": "core",
                "status": "experimental",
                "faction": "government",
                "stats": {"power": 1, "toughness": 1},
                "abilities": [
                    {
                        "kind": "activated",
                        "timing": "development",
                        "effects": [{"op": "draw_cards", "count": 1}],
                    }
                ],
                "design": {"intent": "Leader id fixture.", "source_decision": "test"},
            },
        )
        issues = content_lint.lint_source(self.root, card_id="gov_x_wrong_kind")
        self.assertIn("ID_CONVENTION", codes(issues))
        write_source_yaml(
            self.root,
            "doctrines/gov_d_wrong_kind.yaml",
            {
                "id": "gov_c_wrong_kind",
                "name": "Wrong Kind Doctrine",
                "set": "core",
                "status": "experimental",
                "faction": "government",
                "abilities": [
                    {
                        "kind": "activated",
                        "timing": "development",
                        "once_per_turn": True,
                        "effects": [{"op": "draw_cards", "count": 1}],
                    }
                ],
                "design": {"intent": "Doctrine id fixture.", "source_decision": "test"},
            },
        )
        issues = content_lint.lint_source(self.root, card_id="gov_c_wrong_kind")
        self.assertIn("ID_CONVENTION", codes(issues))
        # Allowed card types only.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_order_type.yaml",
            card("mil_u_order_type", name="Order Type", type="order"),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_order_type")
        self.assertIn("CARD_TYPE_NOT_ALLOWED", codes(issues))

    def test_keyword_text_and_cost_phrase_mismatch_codes(self) -> None:
        write_source_yaml(
            self.root,
            "cards/military/mil_u_keyword_text.yaml",
            card(
                "mil_u_keyword_text",
                name="Keyword Text Probe",
                stats={"power": 1, "toughness": 1},
                keywords=[{"id": "muster", "n": 1}],
                rules_text="Assess 2: draw a card.",
            ),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_keyword_text")
        self.assertIn("TEXT_KEYWORD_MISMATCH", codes(issues))
        write_source_yaml(
            self.root,
            "cards/military/mil_u_missing_keyword_line.yaml",
            card(
                "mil_u_missing_keyword_line",
                name="Missing Keyword Line",
                keywords=[{"id": "muster", "n": 2}],
                rules_text="Draw a card.",
            ),
        )
        linter = content_lint.ContentLinter(self.root, card_id="mil_u_missing_keyword_line")
        for compiled_card in linter.bundle.cards:
            if compiled_card["id"] == "mil_u_missing_keyword_line":
                compiled_card["rules_text"] = "Draw a card."
        issues = linter.run()
        self.assertIn("TEXT_KEYWORD_MISSING", codes(issues))
        write_source_yaml(
            self.root,
            "cards/industry/ind_i_cost_probe.yaml",
            {
                "id": "ind_i_cost_probe",
                "name": "Cost Probe",
                "set": "core",
                "status": "experimental",
                "faction": "industry",
                "type": "infrastructure",
                "tier": "tier_1",
                "abilities": [
                    {
                        "kind": "activated",
                        "timing": "development",
                        "once_per_turn": True,
                        "effects": [{"op": "draw_cards", "count": 1}],
                    }
                ],
                "rules_text": "Development: Pay 2 Industry: Draw a card (once each turn).",
                "design": {"intent": "Cost phrase drift fixture.", "source_decision": "test"},
            },
        )
        issues = content_lint.lint_source(self.root, card_id="ind_i_cost_probe")
        self.assertIn("TEXT_COST_MISMATCH", codes(issues))

    def test_component_cost_authoring_lint_bounds_and_text_alignment(self) -> None:
        def cost_card(
            card_id: str,
            cost: Any,
            *,
            rules_text: str = "Development: Pay 1 Military and spend 2 Command: Draw a card (once each turn).",
        ) -> dict[str, Any]:
            return {
                "id": card_id,
                "name": card_id.replace("_", " ").title(),
                "set": "core",
                "status": "experimental",
                "faction": "military",
                "type": "infrastructure",
                "tier": "tier_1",
                "abilities": [
                    {
                        "kind": "activated",
                        "name": "Cost Probe",
                        "timing": "development",
                        "once_per_turn": True,
                        "cost": cost,
                        "effects": [{"op": "draw_cards", "count": 1}],
                    }
                ],
                "rules_text": rules_text,
                "design": {"intent": "Component cost lint fixture.", "source_decision": "test"},
            }

        valid = cost_card(
            "mil_i_component_cost_ok",
            [
                {"type": "resources", "generic": 0, "pips": {"military": 1}},
                {"type": "spend_counter", "counter": "command", "amount": 2},
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_i_component_cost_ok.yaml", valid)
        issues = content_lint.lint_source(self.root, card_id="mil_i_component_cost_ok")
        self.assertEqual([issue.render() for issue in issues], [])
        # Missing or wrong generated component cost phrase is flagged.
        write_source_yaml(
            self.root,
            "cards/military/mil_i_component_cost_ok.yaml",
            cost_card(
                "mil_i_component_cost_ok",
                [
                    {"type": "resources", "generic": 0, "pips": {"military": 1}},
                    {"type": "spend_counter", "counter": "command", "amount": 2},
                ],
                rules_text="Development: Pay 1 Military: Draw a card (once each turn).",
            ),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_i_component_cost_ok")
        self.assertIn("TEXT_COST_MISMATCH", codes(issues))
        # Cost modifier keys are reserved and rejected on components.
        modifier = cost_card(
            "mil_i_cost_modifier",
            [
                {
                    "type": "spend_counter",
                    "counter": "command",
                    "amount": 2,
                    "discount": 1,
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_i_cost_modifier.yaml", modifier)
        issues = content_lint.lint_source(self.root, card_id="mil_i_cost_modifier")
        self.assertIn("COST_MODIFIER_NOT_ALLOWED", codes(issues))
        self.assertIn("SOURCE_SCHEMA", codes(issues))
        (content_compile.source_dir(self.root) / "cards" / "military" / "mil_i_cost_modifier.yaml").unlink()
        alternate = cost_card(
            "mil_i_alternate_cost",
            [
                {
                    "type": "resources",
                    "generic": 0,
                    "pips": {"military": 1},
                    "alternate_cost": {"generic": 0, "pips": {"military": 1}},
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_i_alternate_cost.yaml", alternate)
        issues = content_lint.lint_source(self.root, card_id="mil_i_alternate_cost")
        self.assertIn("COST_MODIFIER_NOT_ALLOWED", codes(issues))
        self.assertIn("SOURCE_SCHEMA", codes(issues))
        (content_compile.source_dir(self.root) / "cards" / "military" / "mil_i_alternate_cost.yaml").unlink()
        # Non-spendable counter (debt), out-of-bound amounts, and wrong card counter are rejected.
        for card_id, cost, expected_code in (
            (
                "mil_i_spend_debt",
                [{"type": "spend_counter", "counter": "debt", "amount": 1}],
                "COST_COUNTER_NOT_ALLOWED",
            ),
            (
                "mil_i_spend_over_cap",
                [{"type": "spend_counter", "counter": "command", "amount": 6}],
                "COST_PARAM_BOUNDS",
            ),
            (
                "mil_i_spend_zero",
                [{"type": "spend_counter", "counter": "leverage", "amount": 0}],
                "COST_PARAM_BOUNDS",
            ),
            (
                "mil_i_remove_wrong_counter",
                [{"type": "remove_counter", "counter": "command", "amount": 1, "target": "self"}],
                "COST_COUNTER_NOT_ALLOWED",
            ),
        ):
            write_source_yaml(
                self.root,
                f"cards/military/{card_id}.yaml",
                cost_card(
                    card_id,
                    cost,
                    rules_text="Development: Draw a card (once each turn).",
                ),
            )
            issues = content_lint.lint_source(self.root, card_id=card_id)
            self.assertIn(expected_code, codes(issues), f"{card_id}: {[i.render() for i in issues]}")
            (content_compile.source_dir(self.root) / "cards" / "military" / f"{card_id}.yaml").unlink()

    def test_text_only_mode_skips_structural_rules_but_keeps_text_drift(self) -> None:
        write_source_yaml(
            self.root,
            "cards/military/wrong_stem.yaml",
            card(
                "gov_u_text_only",
                name="Text Only Probe",
                faction="military",
                abilities=[
                    {
                        "kind": "triggered",
                        "trigger": "unit_deployed",
                        "selectors": {"victim": {"controller": "opposing", "kinds": ["player"]}},
                        "effects": [{"op": "deal_damage", "selector": "victim", "amount": 2}],
                    }
                ],
                rules_text="Target opponent loses 2 life.",
            ),
        )
        full = content_lint.lint_source(self.root, card_id="gov_u_text_only")
        text_only = content_lint.lint_source(
            self.root, card_id="gov_u_text_only", text_only=True
        )
        self.assertIn("ID_CONVENTION", codes(full))
        self.assertIn("PATH_ID_MISMATCH", codes(full))
        self.assertNotIn("ID_CONVENTION", codes(text_only))
        self.assertNotIn("PATH_ID_MISMATCH", codes(text_only))
        self.assertIn("LIFE_LOSS_OP_MISMATCH", codes(text_only))

    def _prepare_pool(
        self,
        *,
        extra_cards: list[dict[str, Any]] | None = None,
        targets: dict[str, Any] | None = None,
        keyword_defs: bool = True,
    ) -> None:
        if keyword_defs:
            write_launch_keyword_definitions(self.root)
        write_pool_cards(self.root, extra_cards)
        merged = dict(MINIMAL_POOL_TARGETS)
        if targets:
            merged.update(targets)
        rewrite_pool_targets(self.root, merged)

    def test_banned_reserved_and_cut_vocabulary_terms(self) -> None:
        terms = [
            "appraise",
            "overwatch",
            "provoke",
            "intercept",
            "reprisal",
            "survey",
            "rally",
            "bulwark",
            "edict",
            "edicts",
            "designated",
            "tax lien",
            "census writ",
        ]
        for index, term in enumerate(terms):
            card_id = f"mil_u_banned_term_{index}"
            write_source_yaml(
                self.root,
                f"cards/military/{card_id}.yaml",
                card(card_id, name=f"Term Probe {index}", rules_text=f"Fixture text with {term}."),
            )
            issues = content_lint.lint_source(self.root, card_id=card_id)
            with self.subTest(term=term):
                self.assertIn("BANNED_VOCABULARY", codes(issues))
        write_source_yaml(
            self.root,
            "cards/military/mil_u_banned_name.yaml",
            card("mil_u_banned_name", name="Overwatch"),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_banned_name")
        self.assertIn("BANNED_VOCABULARY", codes(issues))

    def test_card_and_ability_complexity_budget(self) -> None:
        abilities = [
            {
                "kind": "triggered",
                "trigger": "unit_deployed",
                "effects": [{"op": "draw_cards", "count": 1}],
            }
            for _ in range(3)
        ]
        write_source_yaml(
            self.root,
            "cards/military/mil_u_complex_three.yaml",
            card("mil_u_complex_three", name="Three Abilities", abilities=abilities),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_complex_three")
        self.assertIn("CARD_COMPLEXITY_LIMIT", codes(issues))
        approved_abilities = abilities + []
        for index in range(3):
            card_id = f"mil_u_complex_ok_{index}"
            design = {"intent": "Approved complex card.", "source_decision": "test",
                      "complex_approval": "batch-1"}
            write_source_yaml(
                self.root,
                f"cards/military/{card_id}.yaml",
                card(card_id, name=f"Approved Complex {index}", abilities=approved_abilities, design=design),
            )
            issues = content_lint.lint_source(self.root, card_id=card_id)
            if index < 2:
                self.assertNotIn("CARD_COMPLEXITY_LIMIT", codes(issues))
                self.assertNotIn("COMPLEX_FACTION_CAP", codes(issues))
            else:
                self.assertIn("COMPLEX_FACTION_CAP", codes(issues))
        four_selectors = {
            "a": {"controller": "friendly", "kinds": ["unit"]},
            "b": {"controller": "opposing", "kinds": ["unit"]},
            "c": {"controller": "friendly", "kinds": ["unit"]},
            "d": {"controller": "opposing", "kinds": ["unit"]},
        }
        write_source_yaml(
            self.root,
            "cards/military/mil_u_four_selectors.yaml",
            card(
                "mil_u_four_selectors",
                name="Four Selectors",
                abilities=[
                    {
                        "kind": "triggered",
                        "trigger": "unit_deployed",
                        "selectors": four_selectors,
                        "effects": [{"op": "draw_cards", "count": 1}],
                    }
                ],
            ),
        )
        issues = content_lint.lint_source(self.root, card_id="mil_u_four_selectors")
        self.assertIn("ABILITY_COMPLEXITY_LIMIT", codes(issues))
        self.assertIn("SOURCE_SCHEMA", codes(issues))

    def test_pool_shape_clean_small_pool_and_auto_gating(self) -> None:
        self._prepare_pool()
        linter = content_lint.ContentLinter(self.root)
        issues = linter.run()
        self.assertEqual([], [issue.render() for issue in issues])
        self.assertTrue(linter.pool_shape_report.get("checked"))
        # Partial pools auto-skip pool-shape checks unless forced.
        rewrite_pool_targets(
            self.root, {**MINIMAL_POOL_TARGETS, "cards_total": {"min": 6, "max": 6}}
        )
        partial_linter = content_lint.ContentLinter(self.root)
        partial_issues = partial_linter.run()
        self.assertFalse(partial_linter.pool_shape_report.get("checked"))
        self.assertNotIn("POOL_TOTAL_CARDS", codes(partial_issues))
        forced = content_lint.ContentLinter(self.root, pool_shape=True).run()
        self.assertIn("POOL_TOTAL_CARDS", codes(forced))
        forced_off = content_lint.ContentLinter(self.root, pool_shape=False).run()
        self.assertNotIn("POOL_TOTAL_CARDS", codes(forced_off))

    def test_pool_shape_faction_floors_shares_and_type_cap(self) -> None:
        self._prepare_pool(
            targets={
                "per_faction_units_min": 2,
                "per_faction_non_units_min": 1,
                "per_faction_non_unit_types_min": 2,
                "per_faction_cards": {"min": 2, "max": 2},
                "cards_total": {"min": 6, "max": 6},
                "tier_unit_floors": {"tier_2": 1},
                "tier_non_unit_floors": {"tier_1": 1},
            }
        )
        issues = content_lint.lint_source(self.root, pool_shape=True)
        found = codes(issues)
        for code in (
            "POOL_FACTION_UNITS_MIN",
            "POOL_FACTION_NON_UNITS_MIN",
            "POOL_FACTION_NON_UNIT_TYPES_MIN",
            "POOL_FACTION_CARDS",
            "POOL_TOTAL_CARDS",
            "POOL_TIER_UNIT_FLOOR",
            "POOL_TIER_NON_UNIT_FLOOR",
        ):
            self.assertIn(code, found)
        # Non-Unit share limits and tier share targets.
        extra = card(
            "ind_i_extra",
            name="Industry Extra NonUnit",
            faction="industry",
            type="infrastructure",
            tier="tier_1",
            rules_text="Fixture card text.",
        )
        self._prepare_pool(
            extra_cards=[extra],
            targets={
                "cards_total": {"min": 6, "max": 6},
                "per_faction_cards": {"min": 1, "max": 2},
                "unit_share_min": 0.9,
                "tier_unit_share_min": 0.75,
                "non_unit_type_share_max": 0.25,
                "tier_share_targets": {"tier_1": 0.0},
                "tier_share_tolerance": 0.01,
            },
        )
        issues = content_lint.lint_source(self.root, pool_shape=True)
        found = codes(issues)
        for code in (
            "POOL_UNIT_SHARE_MIN",
            "POOL_TIER_UNIT_SHARE_MIN",
            "POOL_NON_UNIT_TYPE_CAP",
            "POOL_TIER_SHARE",
        ):
            self.assertIn(code, found)

    def test_pool_shape_cross_exemplars_and_keyword_definitions(self) -> None:
        self._prepare_pool(targets={"keyword_cards_min": 2, "cross_exemplars_min": 8})
        issues = content_lint.lint_source(self.root, pool_shape=True)
        found = codes(issues)
        self.assertIn("KEYWORD_CARD_MIN", found)
        self.assertIn("CROSS_EXEMPLAR_ALPHA_MIN", found)
        # Move Assess to its flagship faction: it loses its off-faction exemplar.
        write_source_yaml(
            self.root,
            "cards/industry/ind_u_kw_a.yaml",
            card(
                "ind_u_kw_a",
                name="Industry Keyword Carrier",
                faction="industry",
                keywords=[{"id": "muster", "n": 1}],
            ),
        )
        write_source_yaml(
            self.root,
            "cards/government/gov_u_kw_a.yaml",
            card(
                "gov_u_kw_a",
                name="Government Keyword Carrier",
                faction="government",
                keywords=[{"id": "extort", "n": 1}, {"id": "assess", "n": 1}],
                design={"intent": "Pair fixture.", "source_decision": "test",
                        "keyword_pair_approval": "test-batch"},
            ),
        )
        issues = content_lint.lint_source(self.root, pool_shape=True)
        self.assertIn("CROSS_EXEMPLAR_MISSING", codes(issues))
        # Missing launch keyword definition is reported.
        (content_compile.source_dir(self.root) / "keywords" / "fallback.yaml").unlink()
        issues = content_lint.lint_source(self.root, pool_shape=True)
        self.assertIn("KEYWORD_DEFINITION_MISSING", codes(issues))
        linter = content_lint.ContentLinter(self.root, pool_shape=True)
        linter.run()
        report = linter.pool_shape_report
        self.assertTrue(report.get("checked"))
        self.assertEqual(report["per_faction"]["industry"]["units"], 1)
        self.assertIn("cross_exemplar_keywords", report)

    def test_repository_source_auto_checks_complete_pool_and_cli_flag_works(self) -> None:
        linter = content_lint.ContentLinter(REPO_ROOT, bundle=repo_bundle())
        issues = linter.run()
        self.assertEqual([], [issue.render() for issue in issues])
        self.assertTrue(linter.pool_shape_report.get("checked"))
        self.assertEqual(int(linter.pool_shape_report.get("cards", 0)), 85)

    def test_lint_checks_compiled_outputs_when_present(self) -> None:
        bundle, files = content_compile.compile_source(self.root)
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        content_compile.write_compiled_outputs(self.root, "gen-01", files)
        issues = content_lint.lint_source(self.root)
        self.assertNotIn("COMPILED_OUTPUT_STALE", codes(issues))
        manifest_path = content_compile.compiled_dir(self.root, "gen-01") / "manifest.json"
        manifest_path.write_text(
            manifest_path.read_text(encoding="utf-8") + "\n", encoding="utf-8", newline="\n"
        )
        issues = content_lint.lint_source(self.root)
        self.assertIn("COMPILED_OUTPUT_STALE", codes(issues))

    def test_cli_card_filter_and_failure_exit_codes(self) -> None:
        # Clean card filter passes even when another card has an issue.
        write_source_yaml(
            self.root,
            "cards/military/mil_u_bad_card.yaml",
            card("mil_u_bad_card", name="Bad Card", keywords=[{"id": "muster", "n": 3}]),
        )
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            self.assertEqual(
                content_lint.main(["--root", str(self.root), "--card", "gov_u_tax_assessor"]), 0
            )
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            self.assertEqual(
                content_lint.main(["--root", str(self.root), "--card", "mil_u_bad_card"]), 1
            )
        self.assertIn("KEYWORD_PARAM_BOUNDS", stderr.getvalue())
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            self.assertEqual(content_lint.main(["--root", str(self.root)]), 1)
        self.assertIn("Content lint failed", stderr.getvalue())

    def test_doctrine_model_b_shape_checks(self) -> None:
        doctrine_path = REPO_ROOT / "data" / "generations" / "gen-01" / "source" / "doctrines" / "gov_d_civic_ledger.yaml"
        base = content_compile.load_yaml_file(doctrine_path)
        triggered = base["abilities"][0]
        activated = {
            "kind": "activated",
            "name": "Test Activation",
            "timing": "development",
            "once_per_turn": True,
            "cost": {"generic": 0, "pips": {"government": 1}},
            "effects": [{"op": "draw_cards", "count": 1}],
        }

        def lint_with(abilities: list[dict[str, Any]]) -> set[str]:
            variant = dict(base)
            variant["abilities"] = abilities
            write_source_yaml(
                self.root,
                "doctrines/gov_d_civic_ledger.yaml",
                variant,
            )
            return codes(
                content_lint.lint_source(self.root, card_id="gov_d_civic_ledger")
            )

        passive_only = lint_with([triggered])
        self.assertFalse(any(code.startswith("DOCTRINE_") for code in passive_only), passive_only)
        optional_activated = lint_with([triggered, activated])
        self.assertFalse(
            any(code.startswith("DOCTRINE_") for code in optional_activated),
            optional_activated,
        )
        self.assertIn("DOCTRINE_NEEDS_PASSIVE", lint_with([activated]))
        unbounded = dict(activated)
        unbounded.pop("once_per_turn")
        self.assertIn("DOCTRINE_ACTIVATED_LIMIT", lint_with([triggered, unbounded]))
        self.assertIn(
            "DOCTRINE_ACTIVATED_LIMIT",
            lint_with(
                [copy.deepcopy(triggered), copy.deepcopy(activated), copy.deepcopy(activated)]
            ),
        )
        bad_static = {
            "kind": "static",
            "name": "Bad Static",
            "effects": [{"op": "draw_cards", "count": 1}],
        }
        self.assertIn("DOCTRINE_STATIC_SHAPE", lint_with([triggered, bad_static]))
        bad_kind = {
            "kind": "replacement",
            "name": "Unsupported Kind",
            "effects": [{"op": "draw_cards", "count": 1}],
        }
        self.assertIn("DOCTRINE_ABILITY_KIND", lint_with([triggered, bad_kind]))
        legacy_only = dict(base)
        legacy_only.pop("abilities")
        legacy_only["persistent_effect"] = {
            "description": "Friendly units get +0/+1.",
            "effects": [triggered["effects"][0]],
        }
        legacy_only["activated_ability"] = activated
        write_source_yaml(
            self.root,
            "doctrines/gov_d_civic_ledger.yaml",
            legacy_only,
        )
        legacy_codes = codes(content_lint.lint_source(self.root, card_id="gov_d_civic_ledger"))
        self.assertNotIn("DOCTRINE_NEEDS_PASSIVE", legacy_codes)


if __name__ == "__main__":
    unittest.main()
