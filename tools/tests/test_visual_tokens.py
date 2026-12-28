"""Tests for visual token single-source generation (palette/typography -> UiTokens + tokens.css).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_visual_tokens as tokens  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
PALETTE_PATH = REPO_ROOT / "data/visual/style/palette.json"
TYPOGRAPHY_PATH = REPO_ROOT / "data/visual/style/typography.json"


class VisualTokenTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.palette = json.loads(PALETTE_PATH.read_text(encoding="utf-8"))
        cls.typography = json.loads(TYPOGRAPHY_PATH.read_text(encoding="utf-8"))
        cls.gdscript = (REPO_ROOT / "src/ui/ui_tokens.gd").read_text(encoding="utf-8")
        cls.css = (REPO_ROOT / "site/assets/tokens.css").read_text(encoding="utf-8")

    def test_canonical_palette_values_match_accepted_roadmap(self) -> None:
        materials = self.palette["materials"]
        self.assertEqual(materials["soot"], "#0B0D11")
        self.assertEqual(materials["graphite"], "#141A22")
        self.assertEqual(materials["iron"], "#2B323D")
        self.assertEqual(materials["steel"], "#7D8A99")
        self.assertEqual(materials["vellum"], "#E9DEC6")
        self.assertEqual(materials["brass"], "#C89A4D")
        self.assertEqual(materials["ember"], "#E3812F")
        factions = self.palette["factions"]
        expected = {
            "government": ("#11273F", "#2E5B86", "#7FB3DD", "#C8ECF2", "#8CC7EF"),
            "military": ("#1E261F", "#5A6A4E", "#AEB89A", "#FFE08A", "#E07070"),
            "industry": ("#2C1A12", "#D27A2E", "#F3B45F", "#6AD4F0", "#F59E5B"),
            "commerce": ("#0E2928", "#2F8A80", "#7EC9BD", "#9FE8B8", "#F2D975"),
            "underworld": ("#1D1324", "#7A3F78", "#C39AD0", "#C693FF", "#B49BF2"),
        }
        for faction, shades in expected.items():
            block = factions[faction]
            self.assertEqual(
                (block["deep"], block["mid"], block["light"], block["arcane"], block["ui"]),
                shades,
                faction,
            )
        semantic = self.palette["semantic"]
        self.assertEqual(semantic["ready"], "#65B98C")
        self.assertEqual(semantic["ward"], "#5FD6D0")
        self.assertEqual(semantic["debt"], "#FFB85C")
        self.assertEqual(semantic["command"], "#E88F70")
        self.assertEqual(semantic["leverage"], "#C2A3FA")
        self.assertEqual(semantic["buff"], "#7FEA9E")
        self.assertEqual(semantic["danger"], "#D24B40")
        self.assertEqual(semantic["pin"], "#A27BD0")
        self.assertEqual(semantic["life_loss"], "#D8CCFF")

    def test_canonical_typography_values_match_roadmap(self) -> None:
        families = self.typography["families"]
        self.assertEqual(families["barlow_condensed"]["family"], "Barlow Condensed")
        self.assertEqual(families["ibm_plex_sans"]["family"], "IBM Plex Sans")
        self.assertEqual(families["ibm_plex_mono"]["family"], "IBM Plex Mono")
        self.assertEqual(families["source_serif_4"]["family"], "Source Serif 4")
        files = [
            weight["file"]
            for family in families.values()
            for weight in family["weights"]
        ]
        self.assertEqual(len(files), 8)
        self.assertEqual(len(set(files)), 8)
        roles = self.typography["roles"]
        self.assertEqual(roles["card_name"]["sizes_px"]["board"], 9.0)
        self.assertEqual(roles["card_name"]["sizes_px"]["hand"], 8.5)
        self.assertEqual(roles["card_name"]["sizes_px"]["zoom_min"], 30.0)
        self.assertEqual(roles["card_name"]["sizes_px"]["zoom_max"], 32.0)
        self.assertEqual(roles["card_name"]["sizes_px"]["auto_shrink_floor"], 24.0)
        self.assertEqual(roles["pt"]["sizes_px"], {"board": 10.0, "hand": 9.0, "zoom": 30.0})
        self.assertEqual(
            roles["keyword_chip"]["sizes_px"], {"board": 7.5, "hand": 7.0, "zoom": 13.0}
        )
        self.assertEqual(roles["rules_reminder"]["sizes_px"]["zoom"], 14.0)
        self.assertEqual(roles["rules_reminder"]["min_px"], 12.0)
        self.assertEqual(roles["rules_reminder"]["line_height"], 1.35)
        self.assertEqual(roles["flavour"]["sizes_px"]["zoom"], 12.5)
        self.assertEqual(roles["board_chrome_label"]["sizes_px"]["min"], 10.0)
        self.assertEqual(roles["numerals"]["sizes_px"]["life_min"], 22.0)
        self.assertEqual(roles["numerals"]["sizes_px"]["life_max"], 24.0)
        minimums = self.typography["minimums"]
        self.assertEqual(minimums["absolute_text_px"], 7.0)
        self.assertEqual(minimums["rules_text_px"], 12.0)
        self.assertEqual(minimums["rules_line_height"], 1.35)
        self.assertFalse(minimums["fallback_font_shipped"])

    def test_generated_tokens_are_current_and_deterministic(self) -> None:
        outputs = tokens.render_outputs(REPO_ROOT)
        self.assertEqual(tokens.render_outputs(REPO_ROOT), outputs)
        self.assertEqual(set(outputs), {tokens.OUTPUT_GDSCRIPT, tokens.OUTPUT_CSS})
        for rel_path, expected in outputs.items():
            actual = (REPO_ROOT / rel_path).read_text(encoding="utf-8")
            self.assertEqual(actual, expected, f"{rel_path.as_posix()} is out of date")
            self.assertNotIn("\r\n", actual)
        self.assertEqual(tokens.check(REPO_ROOT), [])
        self.assertEqual(tokens.main(["--root", str(REPO_ROOT), "--check"]), 0)

    def test_gdscript_and_css_parity_with_palette_and_typography(self) -> None:
        self.assertTrue(self.gdscript.startswith("class_name UiTokens\nextends RefCounted\n"))
        self.assertIn("GENERATED FILE - DO NOT EDIT", self.gdscript)
        self.assertIn(":root {", self.css)
        for key, value in self.palette["materials"].items():
            self.assertIn(
                f'const MATERIAL_{key.upper()}: Color = Color("{value.lower()}")',
                self.gdscript,
                f"missing GDScript material {key}",
            )
            self.assertIn(f"--ic-material-{key.replace('_', '-')}: {value};", self.css)
        for faction, shades in self.palette["factions"].items():
            for shade, value in shades.items():
                const = f"FACTION_{faction.upper()}_{shade.upper()}"
                self.assertIn(
                    f'const {const}: Color = Color("{value.lower()}")',
                    self.gdscript,
                    f"missing GDScript {const}",
                )
                self.assertIn(
                    f"--ic-faction-{faction.replace('_', '-')}-{shade.replace('_', '-')}: {value};",
                    self.css,
                )
        for key, value in self.palette["semantic"].items():
            self.assertIn(
                f'const SEMANTIC_{key.upper()}: Color = Color("{value.lower()}")',
                self.gdscript,
            )
            self.assertIn(f"--ic-semantic-{key.replace('_', '-')}: {value};", self.css)
        for family_key, family in self.typography["families"].items():
            self.assertIn(f'const FONT_{family_key.upper()}: String = "{family["family"]}"', self.gdscript)
            self.assertIn(f"--ic-font-{family_key.replace('_', '-')}: {family['css_stack']};", self.css)
            for weight in family["weights"]:
                self.assertIn(weight["file"], self.gdscript)
        self.assertIn("const FONT_SIZE_CARD_NAME_BOARD: float = 9.0", self.gdscript)
        self.assertIn("--ic-font-size-card-name-board: 9px;", self.css)
        self.assertIn("const MIN_TEXT_PX: float = 7.0", self.gdscript)
        self.assertIn("--ic-min-text-px: 7px;", self.css)
        self.assertIn("const MIN_RULES_PX: float = 12.0", self.gdscript)
        self.assertIn("--ic-min-rules-px: 12px;", self.css)
        self.assertIn("const RULES_LINE_HEIGHT: float = 1.35", self.gdscript)
        self.assertIn("--ic-rules-line-height: 1.35;", self.css)

    def test_check_detects_drift_and_missing_outputs_in_fixture_root(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            style_dir = root / "data/visual/style"
            style_dir.mkdir(parents=True)
            shutil.copyfile(PALETTE_PATH, style_dir / "palette.json")
            shutil.copyfile(TYPOGRAPHY_PATH, style_dir / "typography.json")
            self.assertEqual(tokens.build(root), [tokens.OUTPUT_GDSCRIPT, tokens.OUTPUT_CSS])
            self.assertEqual(tokens.check(root), [])
            palette = json.loads((style_dir / "palette.json").read_text(encoding="utf-8"))
            palette["materials"]["ember"] = "#123456"
            (style_dir / "palette.json").write_text(json.dumps(palette, indent=2) + "\n", encoding="utf-8")
            errors = tokens.check(root)
            self.assertEqual(len(errors), 2)
            self.assertTrue(any("ui_tokens.gd" in error for error in errors))
            self.assertTrue(any("tokens.css" in error for error in errors))
            self.assertEqual(tokens.main(["--root", str(root), "--check"]), 1)
            self.assertEqual(tokens.main(["--root", str(root)]), 0)
            self.assertEqual(tokens.check(root), [])
            (root / tokens.OUTPUT_CSS).unlink()
            errors = tokens.check(root)
            self.assertEqual(len(errors), 1)
            self.assertIn("tokens.css is missing", errors[0])

    def test_validation_rejects_malformed_token_sources(self) -> None:
        bad_palette = json.loads(json.dumps(self.palette))
        bad_palette["materials"]["ember"] = "orange"
        del bad_palette["semantic"]["ward"]
        palette_errors = tokens.validate_palette(bad_palette)
        self.assertTrue(any("materials.ember" in error for error in palette_errors))
        self.assertTrue(any("semantic.ward is required" in error for error in palette_errors))
        bad_typography = json.loads(json.dumps(self.typography))
        bad_typography["license"] = "MIT"
        del bad_typography["roles"]["rules_reminder"]
        bad_typography["minimums"]["fallback_font_shipped"] = True
        type_errors = tokens.validate_typography(bad_typography)
        self.assertTrue(any("license must be OFL-1.1" in error for error in type_errors))
        self.assertTrue(any("roles.rules_reminder is required" in error for error in type_errors))
        self.assertTrue(any("fallback_font_shipped" in error for error in type_errors))
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            style_dir = root / "data/visual/style"
            style_dir.mkdir(parents=True)
            mismatch = json.loads(json.dumps(self.typography))
            mismatch["style_id"] = "different-style"
            (style_dir / "palette.json").write_text(json.dumps(self.palette), encoding="utf-8")
            (style_dir / "typography.json").write_text(json.dumps(mismatch), encoding="utf-8")
            with self.assertRaises(tokens.TokenError):
                tokens.render_outputs(root)


if __name__ == "__main__":
    unittest.main()
