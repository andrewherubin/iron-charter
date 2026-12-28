"""Tests for the deterministic visual manifest compiler (asset_build.py).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import copy
import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
TESTS_DIR = Path(__file__).resolve().parent
for _dir in (TOOLS_DIR, TESTS_DIR):
    if str(_dir) not in sys.path:
        sys.path.insert(0, str(_dir))

import asset_build  # noqa: E402
import asset_lint  # noqa: E402
import asset_new  # noqa: E402
import asset_review  # noqa: E402
import visual_common as vc  # noqa: E402
from visual_test_support import (  # noqa: E402
    add_art,
    make_fake_webp,
    make_mini_repo,
    write_file,
    write_yaml,
)


class AssetBuildTests(unittest.TestCase):
    def test_manifest_compile_is_deterministic_schema_valid_and_self_contained(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            asset_new.scaffold(root, kind="emblem", asset_id="charter_seal", status="placeholder")
            add_art(root, "gov_u_tax_assessor")
            first = asset_build.render_manifest_text(root)
            second = asset_build.render_manifest_text(root)
            self.assertEqual(first, second)
            self.assertNotIn("\r\n", first)
            asset_build.build(root)
            self.assertEqual((root / vc.MANIFEST_PATH).read_text(encoding="utf-8"), first)
            self.assertEqual(asset_build.check(root), [])
            self.assertEqual(asset_build.main(["--root", str(root), "--check"]), 0)
            manifest = vc.load_json_file(root / vc.MANIFEST_PATH)
            self.assertEqual(
                vc.validate_json_schema(root, vc.MANIFEST_SCHEMA_PATH, manifest), []
            )
            self.assertEqual(manifest["schema_version"], 1)
            self.assertEqual(manifest["generator"], "asset_build")
            self.assertEqual(manifest["presentation_contract"]["hidden_face_down"], vc.HIDDEN_POLICY)
            self.assertEqual(
                manifest["presentation_contract"]["content_lookup"], vc.CONTENT_LOOKUP_POLICY
            )
            self.assertEqual(len(manifest["licenses"]), 1)
            self.assertEqual(manifest["licenses"][0]["asset_id"], "font.fixture_tiny")
            self.assertEqual(
                manifest["licenses_sha256"], vc.sha256_file(root / vc.LICENSES_PATH)
            )
            self.assertEqual(manifest["budgets_sha256"], vc.sha256_file(root / vc.BUDGETS_PATH))
            index = vc.load_content_index(root)
            self.assertEqual(manifest["content"]["snapshot_sha256"], index["snapshot_sha256"])
            self.assertEqual(manifest["content"]["content_hash"], index["content_hash"])
            entries = {entry["asset_id"]: entry for entry in manifest["entries"]}
            self.assertEqual(
                entries["emblem.charter_seal"]["resolution"]["fallback"], "procedural_fallback"
            )
            self.assertFalse(entries["emblem.charter_seal"]["resolution"]["available"])
            self.assertTrue(entries["card_art.gov_u_tax_assessor"]["resolution"]["available"])
            self.assertEqual(set(manifest["resolution_defaults"]), set(vc.KINDS))

    def test_compiled_entry_records_content_metadata_derivatives_and_provenance(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            path = add_art(root, "gov_u_tax_assessor", status="approved")
            manifest = asset_build.compile_manifest(root)
            entry = next(e for e in manifest["entries"] if e["asset_id"] == "card_art.gov_u_tax_assessor")
            self.assertEqual(entry["title"], "Test Art")
            self.assertEqual(entry["content_id"], "gov_u_tax_assessor")
            self.assertEqual(entry["content_ids"], ["gov_u_tax_assessor"])
            content = entry["content"]
            self.assertEqual(content["content_kind"], "card")
            self.assertEqual(content["content_id"], "gov_u_tax_assessor")
            self.assertEqual(content["name"], "Tax Assessor")
            self.assertEqual(content["primary_faction"], "government")
            self.assertEqual(content["factions"], ["government"])
            self.assertEqual(content["card_type"], "unit")
            self.assertEqual(content["tier"], "tier_1")
            self.assertEqual(content["keywords"], ["muster", "assess"])
            self.assertTrue(vc.SHA256_RE.match(content["content_sha256"]))
            self.assertEqual(entry["focal"], [0.54, 0.58])
            self.assertEqual(entry["alt_text"], "A test illustration.")
            self.assertEqual(entry["provenance"]["source_kind"], "original")
            self.assertEqual(entry["provenance"]["license"], "pending-U-01")
            self.assertEqual(
                entry["review"],
                {"approved_by": "designer", "approved_on": "2026-12-28", "batch": "test-batch"},
            )
            self.assertEqual(
                [d["role"] for d in entry["derivatives"]], ["runtime_small", "runtime_zoom"]
            )
            for derivative in entry["derivatives"]:
                self.assertEqual(derivative["format"], "webp")
                target = root / derivative["path"].removeprefix("res://")
                self.assertEqual(derivative["bytes"], target.stat().st_size)
                self.assertEqual(derivative["sha256"], vc.sha256_file(target))
                self.assertEqual(derivative["width"] in (512, 1024), True)
                self.assertEqual(derivative["height"] in (448, 896), True)
            self.assertTrue(entry["resolution"]["available"])
            self.assertEqual(
                entry["resolution"]["chain"],
                ["manifest_approved_runtime", "procedural_charter_plate_fallback"],
            )
            self.assertEqual(manifest["counts"]["by_status"]["approved"], 1)
            self.assertEqual(manifest["counts"]["by_kind"]["card_art"], 1)
            self.assertEqual(manifest["content"]["counts"]["cards"], 3)
            # Deterministic: rebuild is byte-identical.
            text_before = vc.dumps_canonical(manifest)
            asset_build.build(root)
            self.assertEqual((root / vc.MANIFEST_PATH).read_text(encoding="utf-8"), text_before)
            result = asset_lint.lint(root, check_drift=True)
            self.assertTrue(result.ok, result.errors)
            self.assertTrue(path.is_file())

    def test_build_check_detects_tampering_missing_and_stale_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            self.assertEqual(asset_build.main(["--root", str(root), "--check"]), 1)
            self.assertEqual(asset_build.main(["--root", str(root)]), 0)
            self.assertEqual(asset_build.check(root), [])
            manifest_path = root / vc.MANIFEST_PATH
            original = manifest_path.read_text(encoding="utf-8")
            manifest_path.write_text(original.replace('"total": 1', '"total": 2'), encoding="utf-8")
            errors = asset_build.check(root)
            self.assertEqual(len(errors), 1)
            self.assertIn("out of date or tampered", errors[0])
            self.assertEqual(asset_build.main(["--root", str(root), "--check"]), 1)
            manifest_path.write_text(original, encoding="utf-8")
            self.assertEqual(asset_build.check(root), [])
            # Modifying a derivative file makes the compiled manifest stale.
            target = root / "assets/card_art/gen-01/art/gov_u_tax_assessor_512.webp"
            target.write_bytes(make_fake_webp(512, 448, 96))
            errors = asset_build.check(root)
            self.assertTrue(errors)
            self.assertIn("out of date or tampered", errors[0])
            # Missing derivative file fails compile entirely.
            target.unlink()
            errors = asset_build.check(root)
            self.assertTrue(any("does not exist" in error for error in errors))
            manifest_path.unlink()
            self.assertTrue(asset_build.check(root))

    def test_placeholder_and_planned_entries_resolve_to_fallbacks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            asset_new.scaffold(
                root,
                kind="emblem",
                asset_id="charter_seal",
                status="placeholder",
                faction="neutral",
            )
            # Add a planned card_art descriptor with no derivatives/prompt.
            planned = {
                "schema_version": 1,
                "asset_id": "card_art.com_u_principal_receiver",
                "kind": "card_art",
                "id": "com_u_principal_receiver",
                "status": "planned",
                "title": "Principal Receiver",
                "content_id": "com_u_principal_receiver",
                "style_version": vc.STYLE_VERSION,
                "focal": [0.54, 0.58],
                "brief": "Planned illustration.",
                "prompt_file": "data/visual/prompts/card_art/com_u_principal_receiver.md",
                "provenance": {"source_kind": None, "license": "pending-U-01"},
                "review": {"approved_by": None, "approved_on": None, "batch": None},
                "derivatives": [],
            }
            write_file(root / "data/visual/prompts/card_art/com_u_principal_receiver.md", b"planned prompt\n")
            write_yaml(root / "data/visual/source/card_art/com_u_principal_receiver.yaml", planned)
            manifest = asset_build.compile_manifest(root)
            entries = {entry["asset_id"]: entry for entry in manifest["entries"]}
            emblem = entries["emblem.charter_seal"]
            self.assertFalse(emblem["resolution"]["available"])
            self.assertEqual(emblem["resolution"]["fallback"], "procedural_fallback")
            self.assertEqual(emblem["derivatives"], [])
            card = entries["card_art.com_u_principal_receiver"]
            self.assertFalse(card["resolution"]["available"])
            self.assertEqual(card["resolution"]["chain"], ["procedural_charter_plate_fallback"])
            self.assertEqual(card["resolution"]["fallback"], "procedural_charter_plate")
            self.assertEqual(card["content"]["primary_faction"], "commerce")
            self.assertIsNone(card["review"]["approved_by"])
            asset_build.build(root)
            result = asset_lint.lint(root, check_drift=True)
            self.assertTrue(result.ok, result.errors)

    def test_content_add_and_rename_are_tolerated_with_fallback_and_stale_detection(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            content_path = root / vc.CONTENT_MANIFEST_PATH
            content = json.loads(content_path.read_text(encoding="utf-8"))
            # Add a new card with no descriptor: allowed, covered by procedural fallback.
            content["entries"]["cards"].append(
                {
                    "id": "gov_u_tax_collector",
                    "name": "Tax Collector",
                    "kind": "card",
                    "type": "unit",
                    "factions": ["government"],
                    "tier": "tier_1",
                    "status": "accepted",
                    "keywords": [],
                }
            )
            content_path.write_text(json.dumps(content, indent=2) + "\n", encoding="utf-8")
            # Existing manifest becomes stale until rebuilt.
            self.assertTrue(asset_build.check(root))
            asset_build.build(root)
            result = asset_lint.lint(root, check_drift=True)
            self.assertTrue(result.ok, result.errors)
            coverage = result.stats["content_coverage"]["card_art"]
            self.assertEqual(coverage["total"], 4)
            self.assertEqual(coverage["mapped"], 1)
            self.assertEqual(coverage["approved"], 1)
            self.assertEqual(coverage["missing_descriptors"], 3)
            # Rename the mapped card: old descriptor becomes unknown/stale.
            for card in content["entries"]["cards"]:
                if card["id"] == "gov_u_tax_assessor":
                    card["id"] = "gov_u_tax_auditor"
                    card["name"] = "Tax Auditor"
            content_path.write_text(json.dumps(content, indent=2) + "\n", encoding="utf-8")
            with self.assertRaises(asset_build.AssetBuildError) as stale:
                asset_build.compile_manifest(root)
            self.assertIn("unknown content_id 'gov_u_tax_assessor'", str(stale.exception))
            # Remove the stale descriptor: new IDs are allowed to use fallback art.
            (root / "data/visual/source/card_art/gov_u_tax_assessor.yaml").unlink()
            asset_build.build(root)
            result = asset_lint.lint(root, check_drift=True)
            self.assertTrue(result.ok, result.errors)
            self.assertEqual(result.stats["content_coverage"]["card_art"]["mapped"], 0)
            self.assertEqual(result.stats["content_coverage"]["card_art"]["missing_descriptors"], 4)
            # Descriptor title refresh: compiled content name always comes from live content.
            add_art(root, "gov_u_tax_auditor")
            asset_build.build(root)
            manifest = vc.load_json_file(root / vc.MANIFEST_PATH)
            entry = next(e for e in manifest["entries"] if e["asset_id"] == "card_art.gov_u_tax_auditor")
            self.assertEqual(entry["content"]["name"], "Tax Auditor")
            self.assertTrue(asset_lint.lint(root, check_drift=True).ok)

    def test_invalid_descriptors_fail_with_diagnostic_errors(self) -> None:
        def legacy_placeholder(root: Path) -> None:
            write_yaml(
                root / "data/visual/source/card_art/ind_card_01.yaml",
                {
                    "schema_version": 1,
                    "asset_id": "card_art.ind_card_01",
                    "kind": "card_art",
                    "id": "ind_card_01",
                    "content_id": "ind_card_01",
                    "status": "placeholder",
                },
            )

        def hidden_placeholder(root: Path) -> None:
            write_yaml(
                root / "data/visual/source/emblem/face_down.yaml",
                {
                    "schema_version": 1,
                    "asset_id": "emblem.face_down",
                    "kind": "emblem",
                    "id": "face_down",
                    "status": "placeholder",
                },
            )

        def unknown_content(root: Path) -> None:
            write_yaml(
                root / "data/visual/source/card_art/gov_u_ghost.yaml",
                {
                    "schema_version": 1,
                    "asset_id": "card_art.gov_u_ghost",
                    "kind": "card_art",
                    "id": "gov_u_ghost",
                    "content_id": "gov_u_ghost",
                    "status": "placeholder",
                },
            )

        def wrong_filename(root: Path) -> None:
            write_yaml(
                root / "data/visual/source/emblem/wrong_name.yaml",
                {
                    "schema_version": 1,
                    "asset_id": "emblem.other_name",
                    "kind": "emblem",
                    "id": "other_name",
                    "status": "placeholder",
                },
            )

        cases = [
            (legacy_placeholder, "legacy"),
            (hidden_placeholder, "hidden"),
            (unknown_content, "unknown content_id"),
            (wrong_filename, "descriptor path must be"),
        ]
        for writer, expected in cases:
            with self.subTest(expected=expected), tempfile.TemporaryDirectory() as tmp:
                root = make_mini_repo(Path(tmp))
                writer(root)
                with self.assertRaises(asset_build.AssetBuildError) as caught:
                    asset_build.compile_manifest(root)
                self.assertIn(expected, str(caught.exception).lower())

    def test_duplicate_derivative_paths_and_malformed_yaml_fail(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            add_art(root, "com_u_principal_receiver")
            desc_path = root / "data/visual/source/card_art/com_u_principal_receiver.yaml"
            desc = vc.load_yaml_file(desc_path)
            desc["derivatives"] = copy.deepcopy(
                vc.load_yaml_file(root / "data/visual/source/card_art/gov_u_tax_assessor.yaml")["derivatives"]
            )
            write_yaml(desc_path, desc)
            with self.assertRaises(asset_build.AssetBuildError) as duplicate:
                asset_build.compile_manifest(root)
            self.assertIn("already used", str(duplicate.exception))
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            bad = root / "data/visual/source/emblem/bad.yaml"
            bad.parent.mkdir(parents=True, exist_ok=True)
            bad.write_text("id: a\nid: b\n", encoding="utf-8")
            with self.assertRaises(asset_build.AssetBuildError) as malformed:
                asset_build.compile_manifest(root)
            self.assertIn("bad.yaml", str(malformed.exception))

    def test_ledger_changes_are_reflected_and_invalid_ledger_fails_build(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            manifest_a = asset_build.compile_manifest(root)
            ledger_path = root / vc.LICENSES_PATH
            ledger = json.loads(ledger_path.read_text(encoding="utf-8"))
            ledger["note"] = ledger["note"] + " Updated."
            ledger_path.write_text(json.dumps(ledger, indent=2) + "\n", encoding="utf-8")
            manifest_b = asset_build.compile_manifest(root)
            self.assertNotEqual(manifest_a["licenses_sha256"], manifest_b["licenses_sha256"])
            self.assertEqual(manifest_b["licenses_sha256"], vc.sha256_file(ledger_path))
            ledger["items"][0]["license_spdx"] = "CC-BY-NC-4.0"
            ledger_path.write_text(json.dumps(ledger, indent=2) + "\n", encoding="utf-8")
            with self.assertRaises(asset_build.AssetBuildError) as bad:
                asset_build.compile_manifest(root)
            self.assertIn("allowlist", str(bad.exception))

    def test_derivative_render_hook_is_deferred_to_phase_2(self) -> None:
        with self.assertRaises(vc.VisualError) as ctx:
            asset_build.render_derivatives()
        self.assertIn("Phase 2", str(ctx.exception))

    def test_review_contact_sheet_renders_entries_and_kind_filter(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            add_art(root, "gov_u_tax_assessor")
            asset_new.scaffold(root, kind="emblem", asset_id="charter_seal", status="placeholder")
            asset_build.build(root)
            out = root / "reports/asset-review/index.html"
            code = asset_review.main(["--root", str(root), "--out", str(out)])
            self.assertEqual(code, 0)
            text = out.read_text(encoding="utf-8")
            self.assertIn("card_art.gov_u_tax_assessor", text)
            self.assertIn("emblem.charter_seal", text)
            self.assertIn("procedural_charter_plate", text)
            filtered = root / "reports/asset-review/emblems.html"
            code = asset_review.main(
                ["--root", str(root), "--out", str(filtered), "--kind", "emblem"]
            )
            self.assertEqual(code, 0)
            filtered_text = filtered.read_text(encoding="utf-8")
            self.assertIn("emblem.charter_seal", filtered_text)
            self.assertNotIn("card_art.gov_u_tax_assessor", filtered_text)


if __name__ == "__main__":
    unittest.main()
