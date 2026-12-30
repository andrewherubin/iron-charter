"""Tests for the Gen-1 YAML source compiler (RESET-19).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import io
import json
import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

TESTS_DIR = Path(__file__).resolve().parent
TOOLS_DIR = TESTS_DIR.parent
for p in (TOOLS_DIR, TESTS_DIR):
    if str(p) not in sys.path:
        sys.path.insert(0, str(p))

import build_manifest  # noqa: E402
import card_cost  # noqa: E402
import content_compile  # noqa: E402
import content_io  # noqa: E402
import content_lint  # noqa: E402
import validate_content  # noqa: E402
from content_fixtures import (  # noqa: E402
    copy_minimal_repo,
    copy_tiny_content_repo,
    sample_unit,
    write_source_text,
    write_source_yaml,
)
from repo_snapshot import compiled_repo  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
HASH_RE = re.compile(r"^sha256:[0-9a-f]{64}$")


def read_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def compiled_path(root: Path, *parts: str) -> Path:
    return content_compile.compiled_dir(root).joinpath(*parts)


class TempRepoCase(unittest.TestCase):
    use_tiny_repo = False

    def setUp(self) -> None:
        self._temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self._temp_dir.name)
        if self.use_tiny_repo:
            copy_tiny_content_repo(self.root)
        else:
            copy_minimal_repo(self.root)

    def use_full_repo(self) -> None:
        """Replace the current fixture with the full 75-card live source copy."""
        self._temp_dir.cleanup()
        self._temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self._temp_dir.name)
        copy_minimal_repo(self.root)

    def tearDown(self) -> None:
        self._temp_dir.cleanup()


class RepositorySourceTests(unittest.TestCase):
    def test_repository_source_compiles_and_compiled_output_is_current(self) -> None:
        bundle, files = compiled_repo()
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        self.assertTrue(files)
        self.assertIn("data/generations/gen-01/compiled/manifest.json", files)
        self.assertEqual(content_compile.check_compiled_outputs(REPO_ROOT, "gen-01", files), [])
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            exit_code = content_compile.main(["--check"])
        self.assertEqual(exit_code, 0, stdout.getvalue())
        self.assertIn("up to date", stdout.getvalue())
        # Live reset alpha content is the compiled schema-v2 runtime bundle.
        live_cards = content_io.load_cards(REPO_ROOT / "data" / "generations" / "gen-01")
        self.assertEqual(len(live_cards), 75)
        live_manifest = read_json(REPO_ROOT / "data" / "generations" / "gen-01" / "manifest.json")
        self.assertEqual(live_manifest["counts"]["cards"], 75)
        self.assertEqual(live_manifest["schema_version"], 2)
        self.assertEqual(live_manifest["rules_version"], "0.2-reset")
        runtime_cards = []
        runtime_dir = REPO_ROOT / "data" / "generations" / "gen-01" / "compiled" / "runtime" / "cards"
        for path in sorted(runtime_dir.glob("*.json")):
            runtime_cards.extend(read_json(path))
        self.assertEqual(
            {card["id"]: card for card in live_cards},
            {card["id"]: card for card in runtime_cards},
            "live content files mirror compiled/runtime",
        )

    def test_repository_sample_cards_validate_schema_v2_and_cost_model(self) -> None:
        validator = validate_content.ContentValidator(REPO_ROOT)
        bundle, files = compiled_repo()
        self.assertEqual(bundle.diagnostics, [])
        self.assertEqual(len(bundle.cards), 75)
        self.assertEqual(len(bundle.leaders), 10)
        self.assertEqual(len(bundle.doctrines), 10)
        self.assertEqual(len(bundle.decks), 10)
        self.assertEqual(len(bundle.keywords), 13)
        self.assertEqual(len(bundle.tokens), 2)
        model = card_cost.load_model(REPO_ROOT / "data" / "sim" / "card-cost-model.json")
        cost_keywords = content_compile._cost_keywords_map(bundle.keywords)
        tiers = content_compile._tiers_by_id(bundle.tier_defs)
        for schema_name, items in (
            ("card", bundle.cards),
            ("leader", bundle.leaders),
            ("doctrine", bundle.doctrines),
            ("keyword", bundle.keywords),
            ("token", bundle.tokens),
        ):
            for item in items:
                errors = validator.validate_schema_v2(schema_name, item)
                self.assertEqual(errors, [], f"{schema_name}/{item['id']}: {errors}")
                self.assertEqual(item["schema_version"], 2)
        for definition in [*bundle.cards, *bundle.leaders]:
            if "tier" in definition:
                view = content_compile._cost_view_card(
                    tier=str(definition["tier"]),
                    factions=[str(f) for f in definition.get("factions", [definition.get("faction", "")])],
                    stats=definition.get("stats"),
                    keywords=definition.get("keywords", []),
                    abilities=definition.get("abilities", []),
                )
                breakdown = card_cost.card_breakdown(view, model, cost_keywords, tiers)
                self.assertEqual(definition["cost"], breakdown["suggested_cost"], definition["id"])
                self.assertEqual(definition["mana_value"], breakdown["suggested_mana_value"], definition["id"])
            self.assertEqual(
                definition["cost"]["pips"] and sum(definition["cost"]["pips"].values()) > 0,
                True,
                f"{definition['id']} should require at least one colored pip",
            )
        # Generated keyword reminders, structured summaries, and cost phrases are present.
        cards = {str(card["id"]): card for card in bundle.cards}
        self.assertEqual(
            cards["gov_u_tax_assessor"]["rules_text"],
            "Muster 1 (When this unit enters from your hand, create 1 1/1 Citizen tokens.)\n"
            "Assess 1 (Whenever this unit attacks, the defending player gains 1 Debt.)",
        )
        jig = cards["ind_i_assembly_jig"]
        self.assertIn("Pay 1 Industry", jig["rules_text"])
        self.assertEqual(
            jig["rules_text"],
            "Development: Pay 1 Industry: Search your deck for up to 1 matching Unit card, reveal it, "
            "put it into your hand, then shuffle your deck. (once each turn)",
        )
        doctrine = next(d for d in bundle.doctrines if d["id"] == "gov_d_civic_ledger")
        self.assertEqual(
            doctrine["rules_text"],
            "The first time each turn another player attacks you, gain 1 Ward and that player gains 1 Debt.",
        )
        # Revised Model B alpha Doctrines are passive-only triggered abilities.
        for compiled_doctrine in bundle.doctrines:
            abilities = compiled_doctrine.get("abilities", [])
            self.assertTrue(
                any(a.get("kind") in ("static", "triggered") for a in abilities),
                compiled_doctrine["id"],
            )
            self.assertFalse(
                any(a.get("kind") == "activated" for a in abilities),
                compiled_doctrine["id"],
            )
        field_discipline = next(d for d in bundle.doctrines if d["id"] == "mil_d_field_discipline")
        field_triggered = next(a for a in field_discipline["abilities"] if a["kind"] == "triggered")
        self.assertEqual(field_triggered["trigger"], "unit_blocks")
        self.assertEqual(field_triggered["name"], "Hold the Line")
        self.assertEqual(
            field_discipline["rules_text"],
            "The first time each turn a friendly unit blocks, gain 1 Command and that unit gets +1/+0 until end of turn.",
        )
        street_network = next(d for d in bundle.doctrines if d["id"] == "und_d_street_network")
        self.assertEqual(
            [a["trigger"] for a in street_network["abilities"]],
            ["counter_added", "unit_destroyed"],
        )
        self.assertEqual(street_network["abilities"][0]["once_per_turn"], True)
        self.assertEqual(street_network["abilities"][1]["once_per_turn"], True)
        vested = next(d for d in bundle.doctrines if d["id"] == "com_d_vested_interests")
        self.assertEqual([a["kind"] for a in vested["abilities"]], ["triggered"])
        vested_ability = vested["abilities"][0]
        self.assertEqual(vested_ability["trigger"], "unit_sacrificed")
        self.assertEqual(vested_ability["once_per_turn"], True)
        vested_may = vested_ability["effects"][0]
        self.assertEqual(vested_may["op"], "may")
        self.assertEqual(vested_may["cost"], {"generic": 0, "pips": {"commerce": 1}})
        self.assertEqual(vested_may["then"][0]["op"], "create_token")
        kessler = next(l for l in bundle.leaders if l["id"] == "ind_l_foreman_kessler")
        kessler_static = next(a for a in kessler["abilities"] if a["kind"] == "static")
        self.assertEqual(
            kessler_static["selectors"]["invested_allies"]["filters"],
            [{"id": "has_counter", "params": {"counter": "+1/+1", "n": 1}}],
        )
        call_in_favors = cards["und_x_call_in_favors"]
        may_effect = next(e for e in call_in_favors["abilities"][0]["effects"] if e["op"] == "may")
        self.assertEqual(
            may_effect["cost"],
            [{"type": "spend_counter", "counter": "leverage", "amount": 2}],
        )
        self.assertNotIn("remove_counter", json.dumps([*bundle.cards, *bundle.leaders, *bundle.doctrines]))
        keywords = {str(kw["id"]): kw for kw in bundle.keywords}
        self.assertEqual(
            keywords["muster"]["description"],
            "When this unit enters from your hand, create N 1/1 Citizen tokens.",
        )
        # Compiled design index carries structured ability summaries and design metadata.
        design_index = json.loads(files["data/generations/gen-01/compiled/design-index.json"])
        self.assertIn("ind_i_assembly_jig", design_index["entries"])
        summary = design_index["entries"]["ind_i_assembly_jig"]["ability_summary"]
        self.assertEqual(summary[0]["kind"], "activated")
        self.assertEqual(summary[0]["effects"], ["search_deck"])
        self.assertEqual(summary[0]["cost"], {"generic": 0, "pips": {"industry": 1}})
        # Sample compiled cards carry the presentation fields consumed by site generation.
        for card in bundle.cards:
            for key in ("id", "name", "type", "cost", "rules_text", "abilities"):
                self.assertIn(key, card)
            if card.get("keywords"):
                self.assertIn("keywords", card)
        # The existing site builder can render compiled sample definitions (live site unchanged).
        sys.path.insert(0, str(TOOLS_DIR))
        import build_site_cards

        keywords_by_id = {str(kw["id"]): kw for kw in bundle.keywords}
        tiers_by_id = {str(tier["id"]): tier for tier in bundle.tier_defs}
        for sample_card in bundle.cards:
            rendered = build_site_cards._render_card(sample_card, keywords_by_id, tiers_by_id)
            self.assertIn(sample_card["id"], rendered)
        for sample_leader in bundle.leaders:
            self.assertIn(sample_leader["id"], build_site_cards._render_leader(sample_leader, keywords_by_id, tiers_by_id))
        for sample_doctrine in bundle.doctrines:
            self.assertIn(sample_doctrine["id"], build_site_cards._render_doctrine(sample_doctrine))
        for sample_keyword in bundle.keywords:
            self.assertIn(sample_keyword["id"], build_site_cards._render_keyword(sample_keyword))
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(build_site_cards.main(["--check"]), 0)

    def test_source_schema_enums_match_schema_v2(self) -> None:
        src_common = read_json(REPO_ROOT / "data" / "schemas" / "source" / "common.schema.json")
        v2_common = read_json(REPO_ROOT / "data" / "schemas" / "schema-v2" / "common.schema.json")
        src_defs = src_common["$defs"]
        v2_defs = v2_common["$defs"]
        for field in (
            "effect_op",
            "trigger_event",
            "duration",
            "processing_destination",
            "selector_relation",
            "selector_zone",
            "selector_kind",
        ):
            self.assertEqual(src_defs[field]["enum"], v2_defs[field]["enum"], field)
        self.assertEqual(
            src_defs["condition_id"]["enum"],
            v2_defs["ability"]["properties"]["condition"]["oneOf"][0]["enum"],
        )

    def test_source_cost_components_match_schema_v2(self) -> None:
        src_common = read_json(REPO_ROOT / "data" / "schemas" / "source" / "common.schema.json")
        v2_common = read_json(REPO_ROOT / "data" / "schemas" / "schema-v2" / "common.schema.json")
        src_branches = src_common["$defs"]["cost_component"]["oneOf"]
        v2_branches = v2_common["$defs"]["cost_component"]["oneOf"]
        src_types = sorted(branch["properties"]["type"]["const"] for branch in src_branches)
        v2_types = sorted(branch["properties"]["type"]["const"] for branch in v2_branches)
        self.assertEqual(src_types, v2_types)
        self.assertEqual(
            src_types,
            [
                "commit",
                "discard",
                "exile",
                "lose_life",
                "remove_counter",
                "resources",
                "sacrifice",
                "spend_counter",
            ],
        )
        src_by_type = {branch["properties"]["type"]["const"]: branch for branch in src_branches}
        v2_by_type = {branch["properties"]["type"]["const"]: branch for branch in v2_branches}
        for ctype in src_types:
            self.assertEqual(
                sorted(src_by_type[ctype]["properties"]),
                sorted(v2_by_type[ctype]["properties"]),
                ctype,
            )
            self.assertEqual(
                src_by_type[ctype].get("required"),
                v2_by_type[ctype].get("required"),
                ctype,
            )

    def test_pyyaml_is_pinned(self) -> None:
        requirements = (REPO_ROOT / "tools" / "requirements-dev.txt").read_text(encoding="utf-8")
        self.assertRegex(requirements, r"(?m)^PyYAML==\d+\.\d+\.\d+$")


class CompileBehaviorTests(TempRepoCase):
    use_tiny_repo = True

    def test_check_reuses_single_source_bundle_load(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        with mock.patch.object(
            content_compile,
            "load_source_bundle",
            wraps=content_compile.load_source_bundle,
        ) as spy:
            stdout = io.StringIO()
            with contextlib.redirect_stdout(stdout):
                self.assertEqual(content_compile.main(["--root", str(self.root), "--check"]), 0)
        self.assertEqual(spy.call_count, 1, "content_compile --check must compile the source once")
        self.assertIn("up to date", stdout.getvalue())

    def test_determinism_idempotence_and_format_round_trip(self) -> None:
        first_bundle, first_files = content_compile.compile_source(self.root)
        second_bundle, second_files = content_compile.compile_source(self.root)
        self.assertEqual(first_bundle.diagnostics, [])
        self.assertEqual(first_files, second_files, "compile output must be byte-deterministic")
        self.assertEqual(
            json.dumps(first_files, sort_keys=True),
            json.dumps(second_files, sort_keys=True),
        )
        # Format is idempotent and round-trip preserves compiled output.
        self.assertEqual(content_compile.format_sources(self.root, "gen-01", check=True), [])
        self.assertEqual(content_compile.main(["format", "--root", str(self.root)]), 0)
        self.assertEqual(content_compile.format_sources(self.root, "gen-01", check=True), [])
        _bundle, after_format = content_compile.compile_source(self.root)
        self.assertEqual(after_format, first_files)
        # Writing twice is stable and --check passes.
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        target = content_compile.compiled_dir(self.root, "gen-01")
        snapshot = {
            path.relative_to(target).as_posix(): path.read_text(encoding="utf-8")
            for path in sorted(target.rglob("*.json"))
        }
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        snapshot_again = {
            path.relative_to(target).as_posix(): path.read_text(encoding="utf-8")
            for path in sorted(target.rglob("*.json"))
        }
        self.assertEqual(snapshot, snapshot_again)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "--check"]), 0)

    def test_check_detects_stale_edited_and_unexpected_output(self) -> None:
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        manifest_path = compiled_path(self.root, "manifest.json")
        original_manifest = manifest_path.read_text(encoding="utf-8")
        dev_card_path = compiled_path(self.root, "dev", "cards", "government.json")
        original_cards = dev_card_path.read_text(encoding="utf-8")
        stderr = io.StringIO()
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(stderr):
            self.assertEqual(content_compile.main(["--root", str(self.root), "--check"]), 0)
        # Edited compiled output is detected.
        edited = json.loads(original_cards)
        edited[0]["name"] = "Edited By Hand"
        dev_card_path.write_text(json.dumps(edited, indent=2) + "\n", encoding="utf-8", newline="\n")
        problems = content_compile.check_compiled_outputs(
            self.root, "gen-01", content_compile.compile_source(self.root)[1]
        )
        self.assertTrue(any("stale or edited" in problem for problem in problems), problems)
        stderr = io.StringIO()
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(stderr):
            self.assertEqual(content_compile.main(["--root", str(self.root), "--check"]), 1)
        self.assertIn("STALE_COMPILED", stderr.getvalue())
        # Regenerating restores current output.
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        self.assertEqual(dev_card_path.read_text(encoding="utf-8"), original_cards)
        # Editing source without recompiling makes output stale.
        source_card = content_compile.source_dir(self.root) / "cards" / "government" / "gov_u_tax_assessor.yaml"
        data = content_compile.load_yaml_file(source_card)
        data["stats"]["toughness"] = 3
        source_card.write_text(content_compile.dump_yaml_text(data), encoding="utf-8", newline="\n")
        stderr = io.StringIO()
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(stderr):
            self.assertEqual(content_compile.main(["--root", str(self.root), "--check"]), 1)
        self.assertIn("STALE_COMPILED", stderr.getvalue())
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        # Editing the manifest itself is also caught.
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        manifest["counts"]["cards"] = 999
        manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")
        self.assertEqual(content_compile.main(["--root", str(self.root), "--check"]), 1)
        manifest_path.write_text(original_manifest, encoding="utf-8", newline="\n")
        # Unexpected leftover compiled files are flagged.
        stale = compiled_path(self.root, "dev", "cards", "stale.json")
        stale.write_text("[]\n", encoding="utf-8")
        problems = content_compile.check_compiled_outputs(
            self.root, "gen-01", content_compile.compile_source(self.root)[1]
        )
        self.assertTrue(any("unexpected compiled file" in problem for problem in problems), problems)
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        self.assertFalse(stale.exists())

    def test_status_filtering_runtime_vs_dev_vs_archived(self) -> None:
        self.use_full_repo()
        source = content_compile.source_dir(self.root)
        # Isolate this fixture from the repository's accepted live statuses.
        for card_path in sorted((source / "cards").rglob("*.yaml")):
            raw = content_compile.load_yaml_file(card_path)
            raw["status"] = "experimental"
            card_path.write_text(content_compile.dump_yaml_text(raw), encoding="utf-8", newline="\n")
        accepted = content_compile.load_yaml_file(
            source / "cards" / "government" / "gov_u_tax_assessor.yaml"
        )
        accepted["status"] = "accepted"
        write_source_yaml(self.root, "cards/government/gov_u_tax_assessor.yaml", accepted)
        write_source_yaml(
            self.root,
            "cards/military/mil_u_draft_guard.yaml",
            sample_unit("mil_u_draft_guard", name="Draft Guard", status="draft"),
        )
        write_source_yaml(
            self.root,
            "cards/commerce/com_u_old_guard.yaml",
            sample_unit(
                "com_u_old_guard",
                faction="commerce",
                name="Old Guard",
                status="archived",
                design={"intent": "Archived test card.", "replaced_by": "com_u_new_guard", "archive_reason": "test"},
            ),
        )
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        runtime_cards = read_json(compiled_path(self.root, "runtime", "cards", "government.json"))
        self.assertEqual([card["id"] for card in runtime_cards], ["gov_u_tax_assessor"])
        runtime_military = read_json(compiled_path(self.root, "runtime", "cards", "military.json"))
        self.assertEqual(runtime_military, [])
        dev_cards = {faction: read_json(compiled_path(self.root, "dev", "cards", f"{faction}.json")) for faction in ("government", "military", "commerce")}
        self.assertEqual(
            [card["id"] for card in dev_cards["government"]],
            [
                "gov_i_assessment_bureau",
                "gov_i_high_tribunal",
                "gov_u_census_clerk",
                "gov_u_circuit_reeve",
                "gov_u_grand_assessor",
                "gov_u_high_constable",
                "gov_u_ledger_auditor",
                "gov_u_pound_warden",
                "gov_u_street_works_crew",
                "gov_u_tax_assessor",
                "gov_u_ward_constable",
                "gov_x_enforcement_order",
                "gov_x_notice_of_assessment",
            ],
        )
        self.assertEqual(
            [card["id"] for card in dev_cards["military"]],
            [
                "mil_i_signal_relay",
                "mil_o_killing_ground",
                "mil_u_breach_column",
                "mil_u_checkpoint_guard",
                "mil_u_draft_guard",
                "mil_u_field_adjutant",
                "mil_u_rampart_captain",
                "mil_u_ramshead_sapper",
                "mil_u_ration_runner",
                "mil_u_siege_bombard",
                "mil_u_standard_bearer",
                "mil_u_supply_sergeant",
                "mil_x_conscription_drive",
                "mil_x_fire_mission",
            ],
        )
        self.assertEqual(
            [card["id"] for card in dev_cards["commerce"]],
            [
                "com_i_collection_office",
                "com_i_counting_house",
                "com_u_arrears_adjudicator",
                "com_u_bond_enforcer",
                "com_u_collection_agent",
                "com_u_consolidator",
                "com_u_ledger_auditor",
                "com_u_ledger_runner",
                "com_u_notice_server",
                "com_u_principal_receiver",
                "com_u_repossession_crew",
                "com_x_collection_notice",
                "com_x_receivership_order",
            ],
        )
        self.assertNotIn(
            "com_u_old_guard",
            [card["id"] for card in dev_cards["commerce"]],
            "archived cards must not compile into dev output",
        )
        manifest = read_json(compiled_path(self.root, "manifest.json"))
        self.assertEqual(manifest["active_pool"]["cards"], ["gov_u_tax_assessor"])
        self.assertEqual(manifest["archived_ids"], ["com_u_old_guard"])
        self.assertNotIn("com_u_old_guard", [entry["id"] for entry in manifest["entries"]["cards"]])
        self.assertEqual(manifest["counts"]["entries_by_status"].get("archive", 0), 0)
        status_by_id = {entry["id"]: entry["status"] for entry in manifest["entries"]["cards"]}
        self.assertEqual(status_by_id["gov_u_tax_assessor"], "accepted")
        self.assertEqual(status_by_id["mil_u_draft_guard"], "draft")
        design_index = read_json(compiled_path(self.root, "design-index.json"))
        self.assertIn("com_u_old_guard", design_index["archived"])
        self.assertNotIn("com_u_old_guard", design_index["entries"])

    def test_single_card_compile_outputs_canonical_json(self) -> None:
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            exit_code = content_compile.main(
                ["--root", str(self.root), "compile", "--card", "gov_u_tax_assessor"]
            )
        self.assertEqual(exit_code, 0)
        value = json.loads(stdout.getvalue())
        bundle, files = content_compile.compile_source(self.root)
        expected = next(card for card in bundle.cards if card["id"] == "gov_u_tax_assessor")
        self.assertEqual(value, expected)
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            exit_code = content_compile.main(
                ["--root", str(self.root), "compile", "--card", "unknown_card"]
            )
        self.assertEqual(exit_code, 1)
        self.assertIn("UNKNOWN_CARD", stderr.getvalue())

    def test_keyword_default_fill_and_keyword_ref_normalization(self) -> None:
        write_source_yaml(
            self.root,
            "cards/military/mil_u_muster_default.yaml",
            sample_unit(
                "mil_u_muster_default",
                name="Muster Default",
                keywords=[{"id": "muster"}],
            ),
        )
        bundle, _files = content_compile.compile_source(self.root)
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        card = next(card for card in bundle.cards if card["id"] == "mil_u_muster_default")
        self.assertEqual(card["keywords"], [{"id": "muster", "params": {"n": 1}}])
        self.assertEqual(
            card["rules_text"],
            "Muster 1 (When this unit enters from your hand, create 1 1/1 Citizen tokens.)",
        )

    def test_compile_errors_have_stable_codes(self) -> None:
        # Duplicate YAML mapping key.
        write_source_text(
            self.root,
            "cards/military/mil_u_dup_key.yaml",
            "id: mil_u_dup_key\nname: Dup\nname: Dup2\n",
        )
        bundle = content_compile.load_source_bundle(self.root)
        self.assertIn("DUPLICATE_KEY", [d.code for d in bundle.diagnostics])
        (content_compile.source_dir(self.root) / "cards" / "military" / "mil_u_dup_key.yaml").unlink()
        # YAML anchor/alias rejected.
        write_source_text(
            self.root,
            "cards/military/mil_u_alias.yaml",
            "id: mil_u_alias\nname: &n Alias\ndesign: *n\n",
        )
        bundle = content_compile.load_source_bundle(self.root)
        self.assertIn("YAML_ALIAS_NOT_ALLOWED", [d.code for d in bundle.diagnostics])
        (content_compile.source_dir(self.root) / "cards" / "military" / "mil_u_alias.yaml").unlink()
        # Unknown source field fails source schema.
        bad = sample_unit("mil_u_bad_field", name="Bad Field")
        bad["mystery"] = 1
        write_source_yaml(self.root, "cards/military/mil_u_bad_field.yaml", bad)
        bundle, files = content_compile.compile_source(self.root)
        self.assertIn("SOURCE_SCHEMA", [d.code for d in bundle.diagnostics])
        self.assertEqual(files, {})
        (content_compile.source_dir(self.root) / "cards" / "military" / "mil_u_bad_field.yaml").unlink()
        # Unknown selector reference.
        unknown_selector = sample_unit(
            "mil_u_unknown_selector",
            name="Unknown Selector",
            abilities=[
                {
                    "kind": "triggered",
                    "trigger": "unit_deployed",
                    "effects": [{"op": "destroy_permanent", "selector": "missing"}],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_unknown_selector.yaml", unknown_selector)
        bundle = content_compile.load_source_bundle(self.root)
        self.assertIn("UNKNOWN_SELECTOR", [d.code for d in bundle.diagnostics])
        (content_compile.source_dir(self.root) / "cards" / "military" / "mil_u_unknown_selector.yaml").unlink()
        # Target-requiring effect without selector.
        missing_selector = sample_unit(
            "mil_u_missing_selector",
            name="Missing Selector",
            abilities=[
                {
                    "kind": "triggered",
                    "trigger": "unit_deployed",
                    "effects": [{"op": "destroy_permanent"}],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_missing_selector.yaml", missing_selector)
        bundle = content_compile.load_source_bundle(self.root)
        self.assertIn("MISSING_SELECTOR", [d.code for d in bundle.diagnostics])
        (content_compile.source_dir(self.root) / "cards" / "military" / "mil_u_missing_selector.yaml").unlink()
        # Placeholder outside keyword ability.
        placeholder = sample_unit(
            "mil_u_placeholder",
            name="Placeholder",
            abilities=[
                {
                    "kind": "triggered",
                    "trigger": "unit_deployed",
                    "effects": [{"op": "draw_cards", "count": "{n}"}],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_placeholder.yaml", placeholder)
        bundle = content_compile.load_source_bundle(self.root)
        self.assertIn("PLACEHOLDER_NOT_ALLOWED", [d.code for d in bundle.diagnostics])

    def test_activated_component_cost_authoring_and_text_generation(self) -> None:
        fixture = sample_unit(
            "mil_u_component_costs",
            name="Component Costs Fixture",
            abilities=[
                {
                    "kind": "activated",
                    "name": "All Components",
                    "timing": "development",
                    "once_per_turn": True,
                    "selectors": {
                        "ally": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]}
                    },
                    "cost": [
                        {"type": "resources", "generic": 0, "pips": {"military": 1}},
                        {"type": "commit", "target": "self"},
                        {"type": "sacrifice", "target": "friendly_unit"},
                        {"type": "discard", "selector": "own_hand"},
                        {"type": "exile", "selector": "own_graveyard"},
                        {"type": "lose_life", "amount": 1},
                        {"type": "spend_counter", "counter": "command", "amount": 2},
                        {"type": "remove_counter", "counter": "+1/+1", "amount": 1, "target": "ally"},
                    ],
                    "effects": [{"op": "draw_cards", "count": 1}],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_component_costs.yaml", fixture)
        legacy_map = sample_unit(
            "mil_u_legacy_map_cost",
            name="Legacy Map Cost Fixture",
            abilities=[
                {
                    "kind": "activated",
                    "name": "Map Cost",
                    "timing": "development",
                    "once_per_turn": True,
                    "cost": {"generic": 1, "pips": {"military": 1}},
                    "effects": [{"op": "draw_cards", "count": 1}],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_legacy_map_cost.yaml", legacy_map)
        triggered_may = sample_unit(
            "mil_u_optional_cost",
            name="Optional Cost Fixture",
            abilities=[
                {
                    "kind": "triggered",
                    "name": "Optional Exert",
                    "trigger": "unit_deployed",
                    "selectors": {
                        "self_unit": {"controller": "self", "zone": "battlefield", "kinds": ["unit"]}
                    },
                    "effects": [
                        {
                            "op": "may",
                            "cost": [{"type": "commit", "target": "self_unit"}],
                            "then": [
                                {"op": "create_token", "token": "citizen_token", "count": 1}
                            ],
                        }
                    ],
                }
            ],
        )
        write_source_yaml(self.root, "cards/military/mil_u_optional_cost.yaml", triggered_may)
        bundle, files = content_compile.compile_source(self.root)
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        self.assertTrue(files)
        cards = {card["id"]: card for card in bundle.cards}
        compiled = cards["mil_u_component_costs"]
        ability = compiled["abilities"][0]
        self.assertEqual(
            ability["cost"],
            [
                {"type": "resources", "generic": 0, "pips": {"military": 1}},
                {"type": "commit", "target": "self"},
                {"type": "sacrifice", "target": "friendly_unit"},
                {"type": "discard", "selector": "own_hand"},
                {"type": "exile", "selector": "own_graveyard"},
                {"type": "lose_life", "amount": 1},
                {"type": "spend_counter", "counter": "command", "amount": 2},
                {"type": "remove_counter", "counter": "+1/+1", "amount": 1, "target": "ally"},
            ],
        )
        self.assertEqual(
            compiled["rules_text"],
            "Development: Pay 1 Military, exert this unit, sacrifice a friendly unit, "
            "discard a card from your hand, exile a card from your graveyard, lose 1 life, "
            "spend 2 Command, and remove 1 +1/+1 counter from a friendly unit: "
            "Draw a card (once each turn).",
        )
        # Authored legacy resource maps are preserved and not replaced by model derivation.
        self.assertEqual(
            cards["mil_u_legacy_map_cost"]["abilities"][0]["cost"],
            {"generic": 1, "pips": {"military": 1}},
        )
        self.assertEqual(
            cards["mil_u_legacy_map_cost"]["rules_text"],
            "Development: Pay 1 generic and 1 Military: Draw a card (once each turn).",
        )
        optional_any = next(e for e in cards["mil_u_optional_cost"]["abilities"][0]["effects"] if e["op"] == "may")
        self.assertEqual(optional_any["cost"], [{"type": "commit", "target": "self_unit"}])
        # Compiled output validates schema v2.
        validator = validate_content.ContentValidator(self.root)
        for item in (compiled, cards["mil_u_legacy_map_cost"], cards["mil_u_optional_cost"]):
            self.assertEqual(validator.validate_schema_v2("card", item), [], item["id"])
        # Cost-model evaluation handles component lists and repeated compiles are deterministic.
        model = card_cost.load_model(self.root / "data" / "sim" / "card-cost-model.json")
        self.assertEqual(
            card_cost.mana_value(
                [
                    {"type": "resources", "generic": 1, "pips": {"military": 2}},
                    {"type": "spend_counter", "counter": "command", "amount": 2},
                ]
            ),
            3,
        )
        resource_only_cost = [{"type": "resources", "generic": 0, "pips": {"military": 1}}]
        mixed_cost = resource_only_cost + [
            {"type": "spend_counter", "counter": "command", "amount": 2}
        ]
        self.assertGreater(
            card_cost.cost_component_points(mixed_cost, model),
            card_cost.cost_component_points(resource_only_cost, model),
        )
        base_ability = {
            "kind": "activated",
            "effects": [{"op": "draw_cards", "count": 4}],
        }
        self.assertLess(
            card_cost.ability_points({**base_ability, "cost": mixed_cost}, model),
            card_cost.ability_points({**base_ability, "cost": resource_only_cost}, model),
        )
        _bundle2, files2 = content_compile.compile_source(self.root)
        self.assertEqual(files2, files, "component-cost compile output is byte-deterministic")

    def test_activated_component_cost_invalid_fixtures_rejected(self) -> None:
        def cost_card(definition_id: str, cost: Any, *, kind: str = "activated") -> dict[str, Any]:
            ability: dict[str, Any] = {
                "kind": kind,
                "name": "Cost Probe",
                "effects": [{"op": "draw_cards", "count": 1}],
                "cost": cost,
            }
            if kind == "activated":
                ability["timing"] = "development"
            else:
                ability["trigger"] = "unit_deployed"
            return sample_unit(definition_id, name=definition_id.replace("_", " ").title(), abilities=[ability])

        schema_cases = {
            "mil_u_unknown_component": [{"type": "tax", "amount": 1}],
            "mil_u_spend_debt": [{"type": "spend_counter", "counter": "debt", "amount": 1}],
            "mil_u_spend_zero": [{"type": "spend_counter", "counter": "command", "amount": 0}],
            "mil_u_remove_debt": [{"type": "remove_counter", "counter": "debt", "amount": 1, "target": "self"}],
            "mil_u_remove_no_target": [{"type": "remove_counter", "counter": "+1/+1", "amount": 1}],
            "mil_u_resources_over": [{"type": "resources", "generic": 21, "pips": {}}],
            "mil_u_discount_key": [
                {"type": "resources", "generic": 1, "pips": {"military": 1}, "discount": 1}
            ],
            "mil_u_triggered_cost": {"generic": 1, "pips": {"military": 1}},
            "mil_u_map_missing_pips": {"generic": 1},
            "mil_u_empty_cost_list": [],
        }
        for card_id, cost in schema_cases.items():
            kind = "triggered" if card_id == "mil_u_triggered_cost" else "activated"
            write_source_yaml(
                self.root,
                f"cards/military/{card_id}.yaml",
                cost_card(card_id, cost, kind=kind),
            )
            bundle = content_compile.load_source_bundle(self.root)
            self.assertIn(
                "SOURCE_SCHEMA",
                [d.code for d in bundle.diagnostics],
                f"{card_id}: {[d.render() for d in bundle.diagnostics]}",
            )
            (content_compile.source_dir(self.root) / "cards" / "military" / f"{card_id}.yaml").unlink()
        # Unknown named cost selector is schema-valid but fails compiler resolution.
        unknown_selector = cost_card(
            "mil_u_unknown_cost_selector",
            [{"type": "commit", "target": "missing_slot"}],
        )
        write_source_yaml(
            self.root, "cards/military/mil_u_unknown_cost_selector.yaml", unknown_selector
        )
        bundle = content_compile.load_source_bundle(self.root)
        matching = [d for d in bundle.diagnostics if d.code == "UNKNOWN_SELECTOR"]
        self.assertTrue(matching, [d.render() for d in bundle.diagnostics])
        (content_compile.source_dir(self.root) / "cards" / "military" / "mil_u_unknown_cost_selector.yaml").unlink()
        # Directive one-shot abilities are card-play effects; authored ability costs are rejected.
        directive = {
            "id": "mil_x_directive_cost",
            "name": "Directive Cost Fixture",
            "set": "core",
            "status": "experimental",
            "faction": "military",
            "type": "directive",
            "tier": "tier_2",
            "abilities": [
                {
                    "kind": "activated",
                    "name": "One Shot",
                    "timing": "development",
                    "cost": [{"type": "spend_counter", "counter": "command", "amount": 1}],
                    "effects": [{"op": "draw_cards", "count": 1}],
                }
            ],
            "rules_text": "Draw a card.",
            "design": {"intent": "Directive cost fixture.", "source_decision": "test"},
        }
        write_source_yaml(self.root, "cards/military/mil_x_directive_cost.yaml", directive)
        bundle = content_compile.load_source_bundle(self.root)
        self.assertIn("ABILITY_COST_NOT_ALLOWED", [d.code for d in bundle.diagnostics])

    def test_text_drift_is_detected_by_check_and_lint(self) -> None:
        jig_path = content_compile.source_dir(self.root) / "cards" / "industry" / "ind_i_assembly_jig.yaml"
        data = content_compile.load_yaml_file(jig_path)
        data["rules_text"] = "Development: Pay 3 Industry: Draw a card (once each turn)."
        jig_path.write_text(content_compile.dump_yaml_text(data), encoding="utf-8", newline="\n")
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        stderr = io.StringIO()
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(stderr):
            self.assertEqual(content_compile.main(["--root", str(self.root), "--check"]), 1)
        self.assertIn("TEXT_COST_MISMATCH", stderr.getvalue())
        issues = content_lint.lint_source(self.root)
        self.assertIn("TEXT_COST_MISMATCH", [issue.code for issue in issues])

    def test_deck_source_compiles_to_dev_only_manifest_entry(self) -> None:
        self.use_full_repo()
        write_source_yaml(
            self.root,
            "decks/gov_sample.yaml",
            {
                "id": "gov_sample",
                "name": "Government Sample",
                "status": "draft",
                "set": "core",
                "format": "standard",
                "primary_faction": "government",
                "leader": "gov_l_magistrate_aldous",
                "doctrine": "gov_d_civic_ledger",
                "cards": [{"card": "gov_u_tax_assessor", "count": 4}],
                "design": {"intent": "Deck source compilation fixture.", "source_decision": "test"},
            },
        )
        self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        deck_path = compiled_path(self.root, "dev", "decks", "gov_sample.json")
        self.assertTrue(deck_path.is_file())
        self.assertFalse(compiled_path(self.root, "runtime", "decks", "gov_sample.json").exists())
        deck = read_json(deck_path)
        self.assertEqual(deck["schema_version"], 1)
        self.assertEqual(deck["format"], "standard")
        self.assertEqual(deck["cards"], [{"card": "gov_u_tax_assessor", "count": 4}])
        manifest = read_json(compiled_path(self.root, "manifest.json"))
        self.assertEqual(manifest["counts"]["decks"], 1)
        deck_entry = manifest["entries"]["decks"][0]
        self.assertEqual(deck_entry["id"], "gov_sample")
        self.assertEqual(deck_entry["status"], "draft")
        self.assertEqual(len(manifest["active_pool"]["cards"]), 75)

    def test_manifest_integration_preserves_reset07_contract(self) -> None:
        self.use_full_repo()
        _bundle, files = content_compile.compile_source(self.root)
        manifest = json.loads(files["data/generations/gen-01/compiled/manifest.json"])
        for key in (
            "manifest_version",
            "schema_version",
            "rules_version",
            "generation",
            "generation_name",
            "active_set",
            "content_hash",
            "content_fingerprint",
            "counts",
            "active_pool",
            "entries",
            "compiler",
            "compiler_version",
            "source_hash",
            "source_status_filter",
            "sets",
            "pool_targets",
            "archived_ids",
        ):
            self.assertIn(key, manifest)
        self.assertEqual(manifest["manifest_version"], 1)
        self.assertEqual(manifest["schema_version"], 2)
        self.assertEqual(manifest["rules_version"], "0.2-reset")
        self.assertEqual(manifest["active_set"]["active_statuses"], ["accepted"])
        self.assertRegex(manifest["content_hash"], HASH_RE)
        self.assertRegex(manifest["content_fingerprint"], HASH_RE)
        self.assertRegex(manifest["source_hash"], HASH_RE)
        self.assertEqual(manifest["compiler"], "content_compile")
        for kind in ("cards", "leaders", "doctrines", "keywords", "tokens", "tiers", "factions", "formats", "decks"):
            ids = [entry["id"] for entry in manifest["entries"][kind]]
            self.assertEqual(ids, sorted(ids), kind)
            self.assertEqual(manifest["counts"][kind], len(ids), kind)
        self.assertEqual(len(manifest["active_pool"]["cards"]), 75)
        # Live reset manifest is schema v2 with rules_version 0.2-reset.
        live = build_manifest.build_manifest(REPO_ROOT)
        self.assertEqual(live["schema_version"], 2)
        self.assertEqual(live["rules_version"], "0.2-reset")
        self.assertEqual(live["counts"]["cards"], 75)
        self.assertEqual(live["counts"]["formats"], 2)
        # 10 mono-faction source decks + 10 coalition hybrid decks.
        self.assertEqual(live["counts"]["decks"], 20)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(build_manifest.main(["--root", str(REPO_ROOT), "--check"]), 0)

    def test_compile_cli_defaults_to_compile_and_accepts_global_options(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "compile"]), 0)
        # Top-level --check form.
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "--check"]), 0)
        # Format command with --check.
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "format", "--check"]), 0)
        # Unformatted YAML fails format --check but format fixes it.
        path = content_compile.source_dir(self.root) / "tokens" / "citizen_token.yaml"
        text = path.read_text(encoding="utf-8")
        self.assertIn("status: accepted", text)
        path.write_text(text.replace("status: accepted", "status:   accepted"), encoding="utf-8", newline="\n")
        stderr = io.StringIO()
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(stderr):
            self.assertEqual(content_compile.main(["--root", str(self.root), "format", "--check"]), 1)
        self.assertIn("not canonically formatted", stderr.getvalue())
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "format"]), 0)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(content_compile.main(["--root", str(self.root), "format", "--check"]), 0)


if __name__ == "__main__":
    unittest.main()
