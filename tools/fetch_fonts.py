#!/usr/bin/env python3
"""Fetch and verify the pinned OFL font files for Iron Charter.

The four-family font stack is accepted in ``docs/visual-spikes/DECISIONS.md``
(VD-03, 2026-12-28). All files are unmodified upstream WOFF2 builds or upstream
OFL 1.1 licence texts, pinned by URL commit, byte count, and SHA-256 so a
download is reproducible without trusting a moving branch. Licence texts are
normalized to LF line endings on download to match repository canonical text
(IBM Plex upstream OFL.txt uses CRLF); font binaries are untouched.

Usage:
    python tools/fetch_fonts.py
    python tools/fetch_fonts.py --check
    python tools/fetch_fonts.py --root path/to/repo --check

Exit codes: 0 ok, 1 verification/download failure, 2 usage error.
"""

from __future__ import annotations

import argparse
import hashlib
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
FONT_DIR = Path("assets/fonts")
USER_AGENT = "iron-charter-font-fetch/1"

# Exact upstream commits used when the Phase 0 font bundle was pinned.
BARLOW_COMMIT = "dc2940e2e04ef4ec96c07e23e0f02aefbddd343b"
IBM_PLEX_COMMIT = "63f350c122ddcf6d36be39d1a363bb623e45533a"
SOURCE_SERIF_COMMIT = "80d3f8894c09c937bebfa9011247d2e1c79fd6f4"
GOOGLE_FONTS_COMMIT = "d50d12f162efc7bde4ce60f64b03949c56c9f317"

BARLOW_RAW = f"https://raw.githubusercontent.com/jpt/barlow/{BARLOW_COMMIT}"
IBM_PLEX_RAW = f"https://raw.githubusercontent.com/IBM/plex/{IBM_PLEX_COMMIT}"
SOURCE_SERIF_RAW = f"https://raw.githubusercontent.com/adobe-fonts/source-serif/{SOURCE_SERIF_COMMIT}"
GOOGLE_FONTS_RAW = f"https://raw.githubusercontent.com/google/fonts/{GOOGLE_FONTS_COMMIT}"

# 8 static weights (8 files, 501,044 bytes total) + 4 LF-normalized OFL texts (17,503 bytes).
ARTIFACTS: tuple[dict[str, Any], ...] = (
    {
        "filename": "BarlowCondensed-SemiBold.woff2",
        "url": f"{BARLOW_RAW}/fonts/woff2/BarlowCondensed-SemiBold.woff2",
        "bytes": 60508,
        "sha256": "16a2eff3f132e6f603f3036ed99f21f5a8ddbc70ac2ccd614044c36faf292bfb",
        "kind": "font",
        "family": "Barlow Condensed",
        "weight": 600,
        "style": "normal",
    },
    {
        "filename": "BarlowCondensed-Bold.woff2",
        "url": f"{BARLOW_RAW}/fonts/woff2/BarlowCondensed-Bold.woff2",
        "bytes": 61060,
        "sha256": "2a68cbc9b65c87d7805b4e912545dc8f2426f9134affc0f07bec252782bd0bd0",
        "kind": "font",
        "family": "Barlow Condensed",
        "weight": 700,
        "style": "normal",
    },
    {
        "filename": "IBMPlexSans-Regular.woff2",
        "url": f"{IBM_PLEX_RAW}/packages/plex-sans/fonts/complete/woff2/IBMPlexSans-Regular.woff2",
        "bytes": 65080,
        "sha256": "78efbe80177406a1b80d5925e706e3366290bf0d5309d7b0bd2d7f0d607f3c4c",
        "kind": "font",
        "family": "IBM Plex Sans",
        "weight": 400,
        "style": "normal",
    },
    {
        "filename": "IBMPlexSans-SemiBold.woff2",
        "url": f"{IBM_PLEX_RAW}/packages/plex-sans/fonts/complete/woff2/IBMPlexSans-SemiBold.woff2",
        "bytes": 69388,
        "sha256": "0fe2655c3c88b0b4c578b0046333fde7fb60d18419b9d07b4a1e115ac893e7f6",
        "kind": "font",
        "family": "IBM Plex Sans",
        "weight": 600,
        "style": "normal",
    },
    {
        "filename": "IBMPlexMono-Medium.woff2",
        "url": f"{IBM_PLEX_RAW}/packages/plex-mono/fonts/complete/woff2/IBMPlexMono-Medium.woff2",
        "bytes": 50400,
        "sha256": "33faf307fa6031fb4062276d7320a6d632de890cbb347576fd80cfa01077bc25",
        "kind": "font",
        "family": "IBM Plex Mono",
        "weight": 500,
        "style": "normal",
    },
    {
        "filename": "IBMPlexMono-SemiBold.woff2",
        "url": f"{IBM_PLEX_RAW}/packages/plex-mono/fonts/complete/woff2/IBMPlexMono-SemiBold.woff2",
        "bytes": 50600,
        "sha256": "6a825b4824c01cbb401e829e5a066a1818411bcb3538b5a5792c5ca9b82343c3",
        "kind": "font",
        "family": "IBM Plex Mono",
        "weight": 600,
        "style": "normal",
    },
    {
        "filename": "SourceSerif4-SemiBold.woff2",
        "url": f"{SOURCE_SERIF_RAW}/WOFF2/TTF/SourceSerif4-Semibold.ttf.woff2",
        "bytes": 80732,
        "sha256": "457a13ac92e977d82e376038a2daac7fdb5433610910bf5787bdf6c1c3781865",
        "kind": "font",
        "family": "Source Serif 4",
        "weight": 600,
        "style": "normal",
    },
    {
        "filename": "SourceSerif4-SemiBoldItalic.woff2",
        "url": f"{SOURCE_SERIF_RAW}/WOFF2/TTF/SourceSerif4-SemiboldIt.ttf.woff2",
        "bytes": 63276,
        "sha256": "a49ea2a227bc8d6c56691203b1f456f80802368a9b7c3c577408859c408a4062",
        "kind": "font",
        "family": "Source Serif 4",
        "weight": 600,
        "style": "italic",
    },
    {
        "filename": "OFL-BarlowCondensed.txt",
        "url": f"{GOOGLE_FONTS_RAW}/ofl/barlowcondensed/OFL.txt",
        "bytes": 4377,
        "sha256": "186d750eb496a4c17a76385f82be6aea2ac1cf2de074a811d63786cf374ea73f",
        "kind": "license",
        "family": "Barlow Condensed",
    },
    {
        "filename": "OFL-IBMPlexSans.txt",
        "url": f"{GOOGLE_FONTS_RAW}/ofl/ibmplexsans/OFL.txt",
        "bytes": 4363,
        "sha256": "37784b44044a4ffd9256702b7c0982c37e5c8887ba90c6dca0479aea93dc898d",
        "kind": "license",
        "family": "IBM Plex Sans",
    },
    {
        "filename": "OFL-IBMPlexMono.txt",
        "url": f"{GOOGLE_FONTS_RAW}/ofl/ibmplexmono/OFL.txt",
        "bytes": 4363,
        "sha256": "37784b44044a4ffd9256702b7c0982c37e5c8887ba90c6dca0479aea93dc898d",
        "kind": "license",
        "family": "IBM Plex Mono",
    },
    {
        "filename": "OFL-SourceSerif4.txt",
        "url": f"{GOOGLE_FONTS_RAW}/ofl/sourceserif4/OFL.txt",
        "bytes": 4400,
        "sha256": "5f94c3fd3a23131a417ab5a0c8452de57e70c3cfb9f604d88241f7065ebf9fd9",
        "kind": "license",
        "family": "Source Serif 4",
    },
)

FONT_MAGIC = b"wOF2"


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def verify_bytes(artifact: dict[str, Any], data: bytes) -> list[str]:
    errors: list[str] = []
    filename = str(artifact["filename"])
    if len(data) != int(artifact["bytes"]):
        errors.append(f"{filename}: expected {artifact['bytes']} bytes, got {len(data)}")
    digest = sha256_bytes(data)
    if digest != artifact["sha256"]:
        errors.append(f"{filename}: sha256 mismatch (expected {artifact['sha256']}, got {digest})")
    if artifact["kind"] == "font" and not data.startswith(FONT_MAGIC):
        errors.append(f"{filename}: missing WOFF2 magic bytes 'wOF2'")
    return errors


def normalize_artifact_bytes(artifact: dict[str, Any], data: bytes) -> bytes:
    if artifact["kind"] == "license":
        return data.replace(b"\r\n", b"\n")
    return data


def download_artifact(artifact: dict[str, Any], timeout: float = 30.0) -> bytes:
    request = urllib.request.Request(str(artifact["url"]), headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=timeout) as response:  # noqa: S310 - pinned https URLs
        return normalize_artifact_bytes(artifact, response.read())


def check_fonts(root: Path) -> list[str]:
    root = Path(root).resolve()
    font_dir = root / FONT_DIR
    errors: list[str] = []
    for artifact in ARTIFACTS:
        path = font_dir / str(artifact["filename"])
        if not path.is_file():
            errors.append(f"missing {path.relative_to(root).as_posix()} (run python tools/fetch_fonts.py)")
            continue
        errors.extend(verify_bytes(artifact, path.read_bytes()))
    return errors


def fetch_fonts(root: Path) -> list[str]:
    root = Path(root).resolve()
    font_dir = root / FONT_DIR
    font_dir.mkdir(parents=True, exist_ok=True)
    errors: list[str] = []
    for artifact in ARTIFACTS:
        filename = str(artifact["filename"])
        path = font_dir / filename
        if path.is_file():
            existing = path.read_bytes()
            if not verify_bytes(artifact, existing):
                continue
        try:
            data = download_artifact(artifact)
        except (urllib.error.URLError, OSError, TimeoutError) as exc:
            errors.append(f"{filename}: download failed: {exc}")
            continue
        artifact_errors = verify_bytes(artifact, data)
        if artifact_errors:
            errors.extend(artifact_errors)
            continue
        path.write_bytes(data)
    return errors


def font_totals() -> tuple[int, int]:
    font_bytes = sum(int(a["bytes"]) for a in ARTIFACTS if a["kind"] == "font")
    license_bytes = sum(int(a["bytes"]) for a in ARTIFACTS if a["kind"] == "license")
    return font_bytes, license_bytes


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Fetch or verify pinned OFL fonts.")
    parser.add_argument("--root", type=Path, default=REPO_ROOT)
    parser.add_argument("--check", action="store_true", help="Verify present files against pinned hashes.")
    args = parser.parse_args(argv)
    root = args.root.resolve()
    if args.check:
        errors = check_fonts(root)
        if errors:
            for error in errors:
                print(f"ERROR: {error}", file=sys.stderr)
            return 1
        font_bytes, license_bytes = font_totals()
        print(f"Fonts are verified: 8 WOFF2 files ({font_bytes} bytes) + 4 OFL texts ({license_bytes} bytes).")
        return 0
    errors = fetch_fonts(root)
    if errors:
        for error in errors:
            print(f"ERROR: {error}", file=sys.stderr)
        return 1
    font_bytes, license_bytes = font_totals()
    print(f"Fetched {len(ARTIFACTS)} files into assets/fonts ({font_bytes} font bytes, {license_bytes} license bytes).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
