"""Tests for visual asset scaffolding (asset_new.py).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import io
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
import visual_common as vc  # noqa: E402
from visual_test_support import make_mini_repo  # noqa: E402


class AssetNewTests(unittest.TestCase):
    def test_scaffold_card_art_creates_descriptor_and_prompt(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            source_rel, prompt_rel, descriptor, prompt_text = asset_new.scaffold(
                root, kind="card_art", asset_id="gov_u_tax_assessor"
            )
            self.assertEqual(source_rel, "data/visual/source/card_art/gov_u_tax_assessor.yaml")
            self.assertEqual(prompt_rel, "data/visual/prompts/card_art/gov_u_tax_assessor.md")
            self.assertTrue((root / source_rel).is_file())
            self.assertTrue((root / prompt_rel).is_file())
            self.assertEqual(descriptor["asset_id"], "card_art.gov_u_tax_assessor")
            self.assertEqual(descriptor["kind"], "card_art")
            self.assertEqual(descriptor["status"], "planned")
            self.assertEqual(descriptor["content_id"], "gov_u_tax_assessor")
            self.assertEqual(descriptor["title"], "Tax Assessor")
            self.assertEqual(descriptor["prompt_file"], prompt_rel)
            self.assertIsNone(descriptor["provenance"]["source_kind"])
            self.assertEqual(descriptor["provenance"]["license"], "pending-U-01")
            self.assertEqual(descriptor["derivatives"], [])
            loaded = vc.load_yaml_file(root / source_rel)
            self.assertEqual(loaded, descriptor)
            # Prompt renders the locked style template blocks and content metadata.
            self.assertIn("STYLE LOCK", prompt_text)
            self.assertIn("NEGATIVE:", prompt_text)
            self.assertIn("GOVERNMENT - Law made real", prompt_text)
            self.assertIn("UNIT ILLUSTRATION", prompt_text)
            self.assertIn("COMPOSITION / CROP / SAFE AREA", prompt_text)
            self.assertIn("Tax Assessor", prompt_text)
            self.assertIn("muster, assess", prompt_text)
            self.assertNotIn("\r\n", (root / source_rel).read_text(encoding="utf-8"))
            # A planned scaffold compiles and lints as a non-shipping fallback entry.
            asset_build.build(root)
            result = asset_lint.lint(root, check_drift=True)
            self.assertTrue(result.ok, result.errors)
            manifest = vc.load_json_file(root / vc.MANIFEST_PATH)
            entry = next(e for e in manifest["entries"] if e["asset_id"] == "card_art.gov_u_tax_assessor")
            self.assertEqual(entry["status"], "planned")
            self.assertEqual(entry["resolution"]["fallback"], "procedural_charter_plate")
            self.assertFalse(entry["resolution"]["available"])

    def test_scaffold_uses_type_and_faction_blocks_for_all_illustration_kinds(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            cases = [
                ("card_art", "ind_i_treadle_mill", "INDUSTRY - Productive conversion", "INFRASTRUCTURE ILLUSTRATION"),
                ("leader_art", "gov_l_magistrate_aldous", "GOVERNMENT - Law made real", "LEADER PORTRAIT"),
                ("doctrine_art", "gov_d_civic_ledger", "GOVERNMENT - Law made real", "DOCTRINE BROADSIDE"),
                ("token_art", "citizen_token", "Neutral civic token", "TOKEN ILLUSTRATION"),
                ("card_art", "ind_i_treadle_mill", "INDUSTRY - Productive conversion", "INFRASTRUCTURE ILLUSTRATION"),
            ]
            seen: set[tuple[str, str]] = set()
            for kind, content_id, faction_text, type_text in cases:
                if (kind, content_id) in seen:
                    continue
                seen.add((kind, content_id))
                _rel, _prompt_rel, descriptor, prompt_text = asset_new.scaffold(
                    root,
                    kind=kind,
                    asset_id=content_id,
                    faction="industry" if kind == "emblem" else None,
                )
                self.assertEqual(descriptor["content_id"], content_id)
                self.assertIn(faction_text, prompt_text)
                self.assertIn(type_text, prompt_text)
                self.assertIn("STYLE LOCK", prompt_text)
                self.assertIn("NEGATIVE:", prompt_text)

    def test_scaffold_non_illustration_kinds_use_shell_policy(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            source_rel, prompt_rel, descriptor, prompt_text = asset_new.scaffold(
                root,
                kind="emblem",
                asset_id="charter_seal",
                status="placeholder",
                title="Charter Seal",
                faction="neutral",
            )
            self.assertEqual(descriptor["faction"], "neutral")
            self.assertEqual(descriptor["provenance"]["source_kind"], "procedural")
            self.assertIn("SHELL / BRAND POLICY", prompt_text)
            self.assertIn("no generative AI finals", prompt_text)
            self.assertNotIn("STYLE LOCK", prompt_text)
            self.assertTrue((root / source_rel).is_file())
            self.assertTrue((root / prompt_rel).is_file())
            # Standee scaffold carries class/focal and shell policy.
            _s, _p, standee, standee_prompt = asset_new.scaffold(
                root,
                kind="standee",
                asset_id="industry_line_riveter",
                status="planned",
                faction="industry",
                standee_class="line",
            )
            self.assertEqual(standee["standee_class"], "line")
            self.assertEqual(standee["focal"], [0.54, 0.58])
            self.assertIn("SHELL / BRAND POLICY", standee_prompt)
            self.assertIn("Standee class: `line`", standee_prompt)

    def test_dry_run_prints_descriptor_without_writing(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            out = io.StringIO()
            err = io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                code = asset_new.main(
                    ["--root", str(root), "--kind", "card_art", "--id", "com_u_principal_receiver", "--dry-run"]
                )
            self.assertEqual(code, 0)
            self.assertIn("asset_id: card_art.com_u_principal_receiver", out.getvalue())
            self.assertFalse((root / "data/visual/source/card_art").exists())
            self.assertFalse((root / "data/visual/prompts/card_art").exists())

    def test_cli_content_id_alias_and_output_message(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = asset_new.main(
                    ["--root", str(root), "--kind", "card_art", "--content-id", "gov_u_tax_assessor"]
                )
            self.assertEqual(code, 0)
            self.assertIn("Created data/visual/source/card_art/gov_u_tax_assessor.yaml", out.getvalue())
            self.assertTrue((root / "data/visual/prompts/card_art/gov_u_tax_assessor.md").is_file())

    def test_rejects_unknown_legacy_and_hidden_content_ids(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            with self.assertRaises(asset_new.ScaffoldError) as unknown:
                asset_new.scaffold(root, kind="card_art", asset_id="gov_u_not_a_real_card")
            self.assertIn("unknown content ID", str(unknown.exception))
            with self.assertRaises(asset_new.ScaffoldError) as legacy:
                asset_new.scaffold(root, kind="card_art", asset_id="ind_card_01")
            self.assertIn("legacy", str(legacy.exception).lower())
            with self.assertRaises(asset_new.ScaffoldError) as hidden:
                asset_new.scaffold(root, kind="emblem", asset_id="face_down")
            self.assertIn("hidden", str(hidden.exception).lower())
            with self.assertRaises(asset_new.ScaffoldError) as wrong_kind:
                asset_new.scaffold(root, kind="leader_art", asset_id="gov_u_tax_assessor")
            self.assertIn("unknown content ID", str(wrong_kind.exception))

    def test_rejects_bad_kinds_statuses_ids_and_duplicates(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_mini_repo(Path(tmp))
            with self.assertRaises(asset_new.ScaffoldError):
                asset_new.scaffold(root, kind="not_a_kind", asset_id="thing")
            with self.assertRaises(asset_new.ScaffoldError):
                asset_new.scaffold(root, kind="emblem", asset_id="Bad-ID")
            with self.assertRaises(asset_new.ScaffoldError):
                asset_new.scaffold(root, kind="emblem", asset_id="charter_seal", status="draft")
            with self.assertRaises(asset_new.ScaffoldError):
                asset_new.scaffold(root, kind="card_art", asset_id="gov_u_tax_assessor", faction="government")
            with self.assertRaises(asset_new.ScaffoldError):
                asset_new.scaffold(root, kind="emblem", asset_id="charter_seal", faction="government", standee_class="line")
            asset_new.scaffold(root, kind="emblem", asset_id="charter_seal", faction="neutral")
            with self.assertRaises(asset_new.ScaffoldError) as duplicate:
                asset_new.scaffold(root, kind="emblem", asset_id="charter_seal", faction="neutral")
            self.assertIn("already exists", str(duplicate.exception))

    def test_scaffold_is_deterministic_across_roots(self) -> None:
        outputs = []
        for _index in range(2):
            with tempfile.TemporaryDirectory() as tmp:
                root = make_mini_repo(Path(tmp))
                _source_rel, _prompt_rel, descriptor, prompt_text = asset_new.scaffold(
                    root, kind="card_art", asset_id="gov_u_tax_assessor"
                )
                outputs.append((vc.dump_yaml_text(descriptor), prompt_text))
        self.assertEqual(outputs[0], outputs[1])


if __name__ == "__main__":
    unittest.main()
