#!/usr/bin/env python3
"""Compute the next Iron Charter release tag for CI auto-releases.

The release workflow (``.github/workflows/release.yml``) runs this tool after a
successful ``CI`` run on ``main`` to decide whether a release is due and which
``vMAJOR.MINOR.PATCH`` tag it should carry next. The version auto-increments
from the highest existing ``v*`` tag based on the conventional-commit history
since that tag, matching the semver policy in ``docs/RELEASING.md``:

    * ``fix:`` and anything else  -> patch bump (default)
    * ``feat:``                   -> minor bump
    * a ``!`` before the ``:`` in the subject, or a ``BREAKING CHANGE:``
      footer                      -> major bump

The versioning helpers below are pure and unit-tested in
``tools/tests/test_release_version.py``. The CLI is a thin ``git`` wrapper:
it prints the next tag to stdout when a release is due, or prints nothing
(with the skip reason on stderr) when it is not.

Usage:
    python tools/release_version.py             # infer bump from commits
    python tools/release_version.py --bump patch
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from typing import Iterable, Optional, Sequence, Tuple

Version = Tuple[int, int, int]

PATCH = "patch"
MINOR = "minor"
MAJOR = "major"
AUTO = "auto"

DEFAULT_FIRST_VERSION: Version = (0, 1, 0)

_VERSION_RE = re.compile(r"^(?:v)?(\d+)\.(\d+)\.(\d+)$")

# ``type(scope)!: ...`` — type starts with a letter; ``!`` marks breaking.
_CONVENTIONAL_RE = re.compile(r"^(?P<type>[A-Za-z][A-Za-z0-9_-]*)(?:\([^)]*\))?(?P<bang>!)?:")

_BREAKING_BODY_RE = re.compile(r"\bBREAKING[ -]CHANGE[S]?:", re.IGNORECASE)


def parse_version(text: str) -> Optional[Version]:
    """Parse ``v1.2.3`` or ``1.2.3`` into ``(1, 2, 3)``; ``None`` if malformed."""
    match = _VERSION_RE.match((text or "").strip())
    if match is None:
        return None
    return (int(match.group(1)), int(match.group(2)), int(match.group(3)))


def format_version(version: Version) -> str:
    """Format ``(1, 2, 3)`` as the release tag ``v1.2.3``."""
    return "v%d.%d.%d" % version


def latest_version(tags: Iterable[str]) -> Optional[Version]:
    """Return the highest parsed ``(major, minor, patch)`` from tag names."""
    best: Optional[Version] = None
    for tag in tags:
        version = parse_version(tag)
        if version is None or (best is not None and version <= best):
            continue
        best = version
    return best


def commit_bump(message: str) -> str:
    """Classify one full commit message as ``major``, ``minor``, or ``patch``."""
    text = (message or "").strip()
    if not text:
        return PATCH
    if _BREAKING_BODY_RE.search(text):
        return MAJOR
    first_line = text.split("\n", 1)[0].strip()
    match = _CONVENTIONAL_RE.match(first_line)
    if match is not None and match.group("bang"):
        return MAJOR
    if match is not None and match.group("type").lower() == "feat":
        return MINOR
    return PATCH


def bump_from_messages(messages: Sequence[str]) -> str:
    """Aggregate commit messages into the strongest semver bump they require."""
    bump = PATCH
    for message in messages:
        level = commit_bump(message)
        if level == MAJOR:
            return MAJOR
        if level == MINOR:
            bump = MINOR
    return bump


def next_version(current: Version, bump: str) -> Version:
    """Apply a patch/minor/major bump to a version tuple."""
    major, minor, patch = current
    if bump == MAJOR:
        return (major + 1, 0, 0)
    if bump == MINOR:
        return (major, minor + 1, 0)
    return (major, minor, patch + 1)


def _git(*args: str) -> "subprocess.CompletedProcess[str]":
    return subprocess.run(["git", *args], capture_output=True, text=True)


def _tag_names() -> Sequence[str]:
    result = _git("tag", "-l", "v*")
    if result.returncode != 0:
        return []
    return [line.strip() for line in result.stdout.splitlines() if line.strip()]


def _messages_since(tag: Optional[str]) -> Sequence[str]:
    range_arg = f"{tag}..HEAD" if tag else "HEAD"
    listing = _git("rev-list", range_arg)
    if listing.returncode != 0:
        return []
    shas = [line.strip() for line in listing.stdout.splitlines() if line.strip()]
    messages: list[str] = []
    for sha in shas:
        show = _git("show", "-s", "--format=%B", sha)
        if show.returncode == 0 and show.stdout.strip():
            messages.append(show.stdout)
    return messages


def _skip(reason: str) -> None:
    sys.stderr.write(f"skip: {reason}\n")


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(prog="release_version.py", description=__doc__)
    parser.add_argument(
        "--bump",
        choices=[AUTO, PATCH, MINOR, MAJOR],
        default=AUTO,
        help="force a bump kind instead of inferring it from the commit history",
    )
    args = parser.parse_args(argv)

    tags = _tag_names()
    current = latest_version(tags)

    head = _git("rev-parse", "HEAD").stdout.strip()
    if not head:
        _skip("could not resolve HEAD")
        return 1

    if current is None:
        # No semver ``v*`` tag yet: publish the first release.
        next_tag = format_version(DEFAULT_FIRST_VERSION)
    else:
        latest_tag = format_version(current)
        tagged = _git("rev-parse", f"{latest_tag}^{{commit}}").stdout.strip()
        if tagged == head:
            _skip(f"HEAD is already released as {latest_tag}")
            return 0
        selected = args.bump if args.bump != AUTO else bump_from_messages(_messages_since(latest_tag))
        next_tag = format_version(next_version(current, selected))

    if next_tag in tags:
        _skip(f"{next_tag} already exists")
        return 0

    print(next_tag)
    return 0


if __name__ == "__main__":
    sys.exit(main())
