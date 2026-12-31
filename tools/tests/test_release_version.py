"""Deterministic tests for tools/release_version.py.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import release_version as rv  # noqa: E402


class ParseVersionTests(unittest.TestCase):
    def test_parses_v_prefixed_and_bare(self) -> None:
        self.assertEqual(rv.parse_version("v0.1.0"), (0, 1, 0))
        self.assertEqual(rv.parse_version("0.1.0"), (0, 1, 0))
        self.assertEqual(rv.parse_version("v1.2.3"), (1, 2, 3))
        self.assertEqual(rv.parse_version("v10.20.30"), (10, 20, 30))
        self.assertEqual(rv.parse_version("  v0.1.0  "), (0, 1, 0))

    def test_rejects_malformed(self) -> None:
        for bad in (
            "",
            "0.1",
            "1.2.3.4",
            "v0.1.0-rc1",
            "x.y.z",
            "v0.1",
            "1.2",
            "version",
        ):
            self.assertIsNone(rv.parse_version(bad), bad)


class FormatVersionTests(unittest.TestCase):
    def test_round_trip(self) -> None:
        self.assertEqual(rv.format_version((0, 1, 0)), "v0.1.0")
        self.assertEqual(rv.format_version((1, 2, 3)), "v1.2.3")
        self.assertEqual(rv.format_version((10, 20, 30)), "v10.20.30")

    def test_format_of_parsed(self) -> None:
        self.assertEqual(rv.format_version(rv.parse_version("v0.1.0")), "v0.1.0")


class LatestVersionTests(unittest.TestCase):
    def test_picks_highest(self) -> None:
        tags = ["v0.1.0", "v0.1.9", "v0.1.10", "v0.2.0", "v1.0.0"]
        self.assertEqual(rv.latest_version(tags), (1, 0, 0))

    def test_ignores_non_semver_tags(self) -> None:
        self.assertEqual(rv.latest_version(["release", "v0.1.0", "not-a-tag"]), (0, 1, 0))

    def test_empty_list_returns_none(self) -> None:
        self.assertIsNone(rv.latest_version([]))


class CommitBumpTests(unittest.TestCase):
    def test_fix_and_misc_are_patch(self) -> None:
        for msg in (
            "fix: repair a bug",
            "fix(engine): resolve crash",
            "chore: update tooling",
            "docs: note the behavior",
            "Merge pull request #1 from x/y",
            "plain message without type",
        ):
            self.assertEqual(rv.commit_bump(msg), rv.PATCH, msg)

    def test_feat_is_minor(self) -> None:
        self.assertEqual(rv.commit_bump("feat: add a card"), rv.MINOR)
        self.assertEqual(rv.commit_bump("feat(balance): new keyword"), rv.MINOR)

    def test_breaking_subject_is_major(self) -> None:
        self.assertEqual(rv.commit_bump("feat!: drop legacy protocol"), rv.MAJOR)
        self.assertEqual(rv.commit_bump("fix(api)!: change schema"), rv.MAJOR)
        self.assertEqual(rv.commit_bump("refactor!: remove zone"), rv.MAJOR)

    def test_breaking_footer_is_major(self) -> None:
        msg = "feat: do a thing\n\nBREAKING CHANGE: zones renamed"
        self.assertEqual(rv.commit_bump(msg), rv.MAJOR)
        msg2 = "fix: small change\n\nBREAKING-CHANGE: engine hash moved"
        self.assertEqual(rv.commit_bump(msg2), rv.MAJOR)

    def test_multiline_body_does_not_false_negative(self) -> None:
        msg = "feat: add stuff\n\nsome description lines"
        self.assertEqual(rv.commit_bump(msg), rv.MINOR)


class BumpAggregationTests(unittest.TestCase):
    def test_empty_defaults_to_patch(self) -> None:
        self.assertEqual(rv.bump_from_messages([]), rv.PATCH)

    def test_major_wins(self) -> None:
        msgs = ["fix: a", "feat: b", "chore!: c"]
        self.assertEqual(rv.bump_from_messages(msgs), rv.MAJOR)

    def test_minor_wins_over_patch(self) -> None:
        msgs = ["fix: a", "feat: b", "docs: c"]
        self.assertEqual(rv.bump_from_messages(msgs), rv.MINOR)

    def test_patch_only(self) -> None:
        msgs = ["fix: a", "chore: b", "docs: c"]
        self.assertEqual(rv.bump_from_messages(msgs), rv.PATCH)


class NextVersionTests(unittest.TestCase):
    def test_patch_increments_patch(self) -> None:
        self.assertEqual(rv.next_version((0, 1, 0), rv.PATCH), (0, 1, 1))
        self.assertEqual(rv.next_version((1, 2, 3), rv.PATCH), (1, 2, 4))

    def test_minor_increments_minor_and_resets_patch(self) -> None:
        self.assertEqual(rv.next_version((0, 1, 9), rv.MINOR), (0, 2, 0))
        self.assertEqual(rv.next_version((1, 2, 3), rv.MINOR), (1, 3, 0))

    def test_major_increments_major_and_resets_rest(self) -> None:
        self.assertEqual(rv.next_version((0, 1, 9), rv.MAJOR), (1, 0, 0))
        self.assertEqual(rv.next_version((2, 3, 4), rv.MAJOR), (3, 0, 0))


if __name__ == "__main__":
    unittest.main()
