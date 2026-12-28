"""RESET-17B data/schema/compiler/registry tests: token profiles, capability
flags, +1/+1 counters, and counter effect ops."""

from __future__ import annotations

import contextlib
import io
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import content_compile  # noqa: E402
import validate_content  # noqa: E402
import vocabulary_registry as vr  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


def _read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


class Reset17BDataTests(unittest.TestCase):
    def test_compiled_dev_tokens_have_launch_profiles_and_flags(self) -> None:
        tokens = _read_json(REPO_ROOT / "data" / "generations" / "gen-01" / "compiled" / "dev" / "tokens.json")
        by_id = {str(token["id"]): token for token in tokens}
        self.assertIn("citizen_token", by_id)
        self.assertIn("conscript_token", by_id)
        citizen = by_id["citizen_token"]
        conscript = by_id["conscript_token"]
        for token in (citizen, conscript):
            self.assertEqual(token["generation"], "gen-01")
            self.assertEqual(token["factions"], [], "reset tokens are neutral")
            self.assertEqual(token["power"], 1)
            self.assertEqual(token["toughness"], 1)
            self.assertEqual(token["abilities"], [])
        self.assertNotIn("capability_flags", citizen)
        self.assertEqual(conscript["capability_flags"], ["cannot_block", "must_attack"])
        # Legacy archived tokens remain untouched in the archived fixture copy.
        legacy = _read_json(
            REPO_ROOT / "tests" / "fixtures" / "archive" / "gen-01-iteration-1"
            / "data" / "generations" / "gen-01" / "tokens.json"
        )
        legacy_ids = sorted(str(token["id"]) for token in legacy)
        self.assertEqual(legacy_ids, ["ind_worker_token", "mil_recruit_token"])
        live = _read_json(REPO_ROOT / "data" / "generations" / "gen-01" / "tokens.json")
        self.assertEqual([str(token["id"]) for token in live], ["citizen_token", "conscript_token"])
        runtime = _read_json(REPO_ROOT / "data" / "generations" / "gen-01" / "compiled" / "runtime" / "tokens.json")
        self.assertEqual([str(token["id"]) for token in runtime], ["citizen_token", "conscript_token"],
                         "accepted reset tokens are in the live runtime pool")

    def test_schema_v2_token_capability_flags_validate(self) -> None:
        validator = validate_content.ContentValidator(REPO_ROOT)
        valid = _read_json(
            REPO_ROOT / "tests" / "fixtures" / "content-v2" / "valid" / "token" / "v2_conscript_token.json"
        )
        self.assertEqual(validator.validate_schema_v2("token", valid), [])
        invalid = _read_json(
            REPO_ROOT / "tests" / "fixtures" / "content-v2" / "invalid" / "token" / "unknown_capability_flag.json"
        )
        errors = validator.validate_schema_v2("token", invalid)
        self.assertTrue(errors, "unknown capability flag must fail schema v2 validation")
        too_many = dict(valid)
        too_many["capability_flags"] = ["cannot_block", "must_attack", "cannot_block"]
        self.assertTrue(validator.validate_schema_v2("token", too_many))

    def test_registry_marks_token_flags_and_counter_ops_implemented(self) -> None:
        registry = vr.load_registry()
        expected_weights = {
            "add_counter": "effect_points.add_counter_per_point",
            "remove_counter": "effect_points.remove_counter_per_point",
            "move_counter": "reset_effect_points.move_counter_per_counter",
        }
        for op_id, cost_weight in expected_weights.items():
            entry = vr.lookup(registry, "ops", op_id)
            self.assertIsNotNone(entry)
            self.assertEqual(entry["handler_status"], "implemented", op_id)
            self.assertEqual(entry["cost_weight"], cost_weight)
        for token_id in ("citizen_token", "conscript_token"):
            entry = vr.lookup(registry, "tokens", token_id)
            self.assertEqual(entry["handler_status"], "implemented", token_id)
            self.assertEqual(entry["probe"], f"scenario_probe:token:{token_id}")
        for flag_id in ("cannot_block", "must_attack"):
            entry = vr.lookup(registry, "capability_flags", flag_id)
            self.assertEqual(entry["handler_status"], "implemented", flag_id)
            self.assertEqual(entry["probe"], f"scenario_probe:capability_flag:{flag_id}")
        card_counter = vr.lookup(registry, "counters.card", "+1/+1")
        self.assertEqual(card_counter["handler_status"], "implemented")
        self.assertEqual(card_counter["probe"], "scenario_probe:counter:plus_one")
        # Cost-model keys exist for all three implemented ops.
        model = _read_json(REPO_ROOT / "data" / "sim" / "card-cost-model.json")
        self.assertIn("add_counter_per_point", model["effect_points"])
        self.assertIn("remove_counter_per_point", model["effect_points"])
        self.assertIn("move_counter_per_counter", model["reset_effect_points"])

    def test_compiler_accepts_counter_ops_and_token_flags(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            shutil.copytree(REPO_ROOT / "data" / "schemas", root / "data" / "schemas")
            (root / "data" / "content").mkdir(parents=True)
            shutil.copy2(
                REPO_ROOT / "data" / "content" / "effect-vocabulary.json",
                root / "data" / "content" / "effect-vocabulary.json",
            )
            (root / "data" / "sim").mkdir(parents=True)
            shutil.copy2(
                REPO_ROOT / "data" / "sim" / "card-cost-model.json",
                root / "data" / "sim" / "card-cost-model.json",
            )
            shutil.copytree(
                REPO_ROOT / "data" / "generations" / "gen-01" / "source",
                root / "data" / "generations" / "gen-01" / "source",
            )
            card = {
                "id": "mil_u_counter_probe",
                "name": "Counter Probe",
                "set": "core",
                "status": "experimental",
                "faction": "military",
                "type": "unit",
                "tier": "tier_1",
                "stats": {"power": 1, "toughness": 1},
                "rules_text": "Move counters.",
                "abilities": [
                    {
                        "kind": "triggered",
                        "trigger": "unit_deployed",
                        "selectors": {
                            "self_unit": {"controller": "self", "zone": "battlefield", "kinds": ["unit"]},
                            "src": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
                            "dst": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
                        },
                        "effects": [
                            {
                                "op": "add_counter",
                                "selector": "self_unit",
                                "counter": "+1/+1",
                                "amount": 1,
                            },
                            {
                                "op": "move_counter",
                                "counter": "+1/+1",
                                "amount": 1,
                                "source": "src",
                                "destination": "dst",
                            },
                        ],
                    }
                ],
                "design": {"intent": "Counter op compile probe.", "source_decision": "test"},
            }
            card_path = content_compile.source_dir(root) / "cards" / "military" / "mil_u_counter_probe.yaml"
            card_path.parent.mkdir(parents=True, exist_ok=True)
            card_path.write_text(content_compile.dump_yaml_text(card), encoding="utf-8", newline="\n")
            with contextlib.redirect_stdout(io.StringIO()):
                exit_code = content_compile.main(["--root", str(root), "compile"])
            self.assertEqual(exit_code, 0)
            bundle, _files = content_compile.compile_source(root)
            self.assertEqual([diag.render() for diag in bundle.diagnostics], [])
            compiled_card = next(c for c in bundle.cards if c["id"] == "mil_u_counter_probe")
            effects = compiled_card["abilities"][0]["effects"]
            self.assertEqual(effects[0]["op"], "add_counter")
            self.assertEqual(effects[0]["counter"], "+1/+1")
            self.assertEqual(effects[1]["op"], "move_counter")
            self.assertEqual(effects[1]["source"], "src")
            self.assertEqual(effects[1]["destination"], "dst")
            compiled_tokens = {token["id"]: token for token in bundle.tokens}
            self.assertEqual(compiled_tokens["conscript_token"].get("capability_flags"), ["cannot_block", "must_attack"])
            self.assertNotIn("capability_flags", compiled_tokens["citizen_token"])


if __name__ == "__main__":
    unittest.main()
