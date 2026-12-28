"""Tests for the pinned OFL font bundle and fetch script (fetch_fonts.py).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import fetch_fonts  # noqa: E402
import visual_common as vc  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


class VisualFontTests(unittest.TestCase):
    def test_pins_cover_eight_static_weights_and_four_ofl_texts(self) -> None:
        fonts = [a for a in fetch_fonts.ARTIFACTS if a["kind"] == "font"]
        licenses = [a for a in fetch_fonts.ARTIFACTS if a["kind"] == "license"]
        self.assertEqual(len(fonts), 8)
        self.assertEqual(len(licenses), 4)
        self.assertEqual(sum(a["bytes"] for a in fonts), 501044)
        self.assertEqual(sum(a["bytes"] for a in licenses), 17503)
        self.assertLessEqual(sum(a["bytes"] for a in fonts), 800000)
        self.assertEqual(len({a["filename"] for a in fetch_fonts.ARTIFACTS}), 12)
        for artifact in fetch_fonts.ARTIFACTS:
            self.assertTrue(str(artifact["url"]).startswith("https://"))
            self.assertRegex(str(artifact["sha256"]), r"^[0-9a-f]{64}$")
            self.assertGreater(int(artifact["bytes"]), 0)
        for font in fonts:
            self.assertLessEqual(int(font["bytes"]), 120000)
            self.assertTrue(str(font["filename"]).endswith(".woff2"))
        expected_families = {"Barlow Condensed", "IBM Plex Sans", "IBM Plex Mono", "Source Serif 4"}
        self.assertEqual({a["family"] for a in fonts}, expected_families)
        self.assertEqual({a["family"] for a in licenses}, expected_families)

    def test_fetch_normalizes_license_text_line_endings_only(self) -> None:
        license_artifact = next(a for a in fetch_fonts.ARTIFACTS if a["kind"] == "license")
        font_artifact = next(a for a in fetch_fonts.ARTIFACTS if a["kind"] == "font")
        self.assertEqual(
            fetch_fonts.normalize_artifact_bytes(license_artifact, b"line1\r\nline2\r\n"),
            b"line1\nline2\n",
        )
        self.assertEqual(
            fetch_fonts.normalize_artifact_bytes(font_artifact, b"wOF2\r\n"),
            b"wOF2\r\n",
        )

    def test_repo_fonts_are_present_real_fonts_and_match_pins(self) -> None:
        errors = fetch_fonts.check_fonts(REPO_ROOT)
        if any("missing" in error for error in errors):
            self.skipTest("pinned fonts not fetched yet; run python tools/fetch_fonts.py")
        self.assertEqual(errors, [])
        font_dir = REPO_ROOT / "assets/fonts"
        fonts = [a for a in fetch_fonts.ARTIFACTS if a["kind"] == "font"]
        total = 0
        for artifact in fonts:
            path = font_dir / str(artifact["filename"])
            data = path.read_bytes()
            self.assertTrue(data.startswith(b"wOF2"), f"{path.name} must be a real WOFF2 font")
            self.assertEqual(len(data), int(artifact["bytes"]))
            self.assertLessEqual(len(data), 120000)
            total += len(data)
        self.assertEqual(total, 501044)
        self.assertLessEqual(total, 800000)
        for artifact in fetch_fonts.ARTIFACTS:
            if artifact["kind"] != "license":
                continue
            text = (font_dir / str(artifact["filename"])).read_text(encoding="utf-8")
            self.assertIn("SIL Open Font License", text)
            self.assertIn("Version 1.1", text)

    def test_typography_font_files_exist_under_cap_and_are_in_ledger(self) -> None:
        typography = json.loads(
            (REPO_ROOT / "data/visual/style/typography.json").read_text(encoding="utf-8")
        )
        ledger = json.loads(
            (REPO_ROOT / "data/visual/LICENSES.json").read_text(encoding="utf-8")
        )
        self.assertEqual(vc.validate_json_schema(REPO_ROOT, vc.LICENSES_SCHEMA_PATH, ledger), [])
        ledger_files: set[str] = set()
        for item in ledger["items"]:
            self.assertEqual(item["license_spdx"], "OFL-1.1")
            self.assertEqual(item["license_text_file"], item["used_in"][-1])
            for file_entry in item["files"]:
                ledger_files.add(file_entry["path"])
                path = REPO_ROOT / file_entry["path"]
                if not path.is_file():
                    self.skipTest("pinned fonts not fetched yet; run python tools/fetch_fonts.py")
                self.assertEqual(path.stat().st_size, file_entry["bytes"])
                self.assertEqual(vc.sha256_file(path), file_entry["sha256"])
        referenced: set[str] = set()
        for family in typography["families"].values():
            for weight in family["weights"]:
                referenced.add(weight["file"])
                self.assertTrue((REPO_ROOT / weight["file"]).is_file(), weight["file"])
                self.assertTrue((REPO_ROOT / weight["license_text_file"]).is_file())
                self.assertIn(weight["file"], ledger_files)
        self.assertEqual(len(referenced), 8)
        self.assertEqual(vc.validate_licenses_data(ledger, REPO_ROOT), [])

    def test_absent_fonts_fail_check_gracefully_without_network(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            errors = fetch_fonts.check_fonts(root)
            self.assertEqual(len(errors), 12)
            self.assertTrue(all("missing" in error for error in errors))
            original_download = fetch_fonts.download_artifact
            fetch_fonts.download_artifact = lambda *_args, **_kwargs: (_ for _ in ()).throw(
                AssertionError("network must not be called by --check")
            )
            try:
                self.assertEqual(fetch_fonts.main(["--root", str(root), "--check"]), 1)
            finally:
                fetch_fonts.download_artifact = original_download


if __name__ == "__main__":
    unittest.main()
