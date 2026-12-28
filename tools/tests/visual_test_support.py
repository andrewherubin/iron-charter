"""Shared fixture helpers for visual asset pipeline tests.

No image codecs are required: synthetic PNG/WebP/GLB/WOFF2 headers are enough
for header-only dimension/magic validation in the Phase 0 pipeline.
"""

from __future__ import annotations

import hashlib
import json
import struct
import sys
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import visual_common as vc  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]

# Small canonical configuration files are loaded once into memory so each tiny
# fixture writes only a few KB; no repository assets/fonts/images are copied.
_BUDGETS_TEXT = (REPO_ROOT / "data/visual/budgets.json").read_text(encoding="utf-8")
_PALETTE_TEXT = (REPO_ROOT / "data/visual/style/palette.json").read_text(encoding="utf-8")
_PROMPT_TEMPLATE_TEXT = (REPO_ROOT / "data/visual/style/prompt-template.md").read_text(
    encoding="utf-8"
)
_SCHEMA_TEXTS = {
    name: (REPO_ROOT / "data/schemas/visual" / name).read_text(encoding="utf-8")
    for name in (
        "asset-descriptor.schema.json",
        "visual-manifest.schema.json",
        "licenses.schema.json",
    )
}
_REAL_LEDGER = json.loads(
    (REPO_ROOT / "data/visual/LICENSES.json").read_text(encoding="utf-8")
)
_FIXTURE_LICENSE_TEXT = "Fixture OFL text.\n"
_FIXTURE_LICENSE_BYTES = _FIXTURE_LICENSE_TEXT.encode("utf-8")


def make_fake_webp(width: int, height: int, total_bytes: int = 64) -> bytes:
    if total_bytes < 30:
        total_bytes = 30
    header = bytearray()
    header += b"RIFF"
    header += struct.pack("<I", total_bytes - 8)
    header += b"WEBP"
    header += b"VP8X"
    header += struct.pack("<I", 10)
    header += b"\x00\x00\x00\x00"
    header += (width - 1).to_bytes(3, "little")
    header += (height - 1).to_bytes(3, "little")
    if len(header) < total_bytes:
        header += b"\x00" * (total_bytes - len(header))
    return bytes(header[:total_bytes])


def make_fake_png(width: int, height: int, total_bytes: int = 64) -> bytes:
    if total_bytes < 33:
        total_bytes = 33
    header = bytearray()
    header += b"\x89PNG\r\n\x1a\n"
    header += struct.pack(">I", 13)
    header += b"IHDR"
    header += struct.pack(">II", width, height)
    header += b"\x08\x06\x00\x00\x00"
    header += b"\x00\x00\x00\x00"
    if len(header) < total_bytes:
        header += b"\x00" * (total_bytes - len(header))
    return bytes(header[:total_bytes])


def make_fake_woff2(size: int = 512) -> bytes:
    return b"wOF2" + b"\x00" * (size - 4)


def make_fake_glb(size: int = 512) -> bytes:
    return b"glTF" + b"\x00" * (size - 4)


def write_file(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def write_json(path: Path, value: Any) -> None:
    write_text(path, json.dumps(value, indent=2) + "\n")


def write_yaml(path: Path, value: Any) -> None:
    write_text(path, vc.dump_yaml_text(value))


def content_manifest() -> dict[str, Any]:
    return {
        "manifest_version": 2,
        "schema_version": 2,
        "rules_version": "test",
        "generation": "gen-01",
        "content_hash": "test-content-hash",
        "content_fingerprint": "test-content-fingerprint",
        "counts": {
            "cards": 3,
            "leaders": 1,
            "doctrines": 1,
            "tokens": 2,
        },
        "entries": {
            "cards": [
                {
                    "id": "gov_u_tax_assessor",
                    "name": "Tax Assessor",
                    "kind": "card",
                    "type": "unit",
                    "factions": ["government"],
                    "tier": "tier_1",
                    "status": "accepted",
                    "keywords": ["muster", "assess"],
                },
                {
                    "id": "com_u_principal_receiver",
                    "name": "Principal Receiver",
                    "kind": "card",
                    "type": "unit",
                    "factions": ["commerce"],
                    "tier": "tier_2",
                    "status": "accepted",
                    "keywords": ["collect"],
                },
                {
                    "id": "ind_i_treadle_mill",
                    "name": "Treadle Mill",
                    "kind": "card",
                    "type": "infrastructure",
                    "factions": ["industry"],
                    "tier": "tier_2",
                    "status": "accepted",
                    "keywords": [],
                },
            ],
            "leaders": [
                {
                    "id": "gov_l_magistrate_aldous",
                    "name": "Magistrate Aldous",
                    "kind": "leader",
                    "type": "leader",
                    "factions": ["government"],
                    "tier": "leader",
                    "status": "accepted",
                    "keywords": [],
                }
            ],
            "doctrines": [
                {
                    "id": "gov_d_civic_ledger",
                    "name": "Civic Ledger",
                    "kind": "doctrine",
                    "type": "doctrine",
                    "factions": ["government"],
                    "tier": None,
                    "status": "accepted",
                }
            ],
            "tokens": [
                {
                    "id": "citizen_token",
                    "name": "Citizen",
                    "kind": "token",
                    "type": "token",
                    "factions": [],
                    "tier": None,
                    "status": "accepted",
                },
                {
                    "id": "conscript_token",
                    "name": "Conscript",
                    "kind": "token",
                    "type": "token",
                    "factions": [],
                    "tier": None,
                    "status": "accepted",
                },
            ],
        },
    }


def make_mini_repo(root: Path) -> Path:
    """Create a minimal valid repository fixture under root.

    Writes only small synthetic files (content manifest, config copies, one tiny
    synthetic licence item and its licence text). No fonts, images or full
    repository asset trees are copied.
    """
    root = Path(root).resolve()
    write_json(root / vc.CONTENT_MANIFEST_PATH, content_manifest())
    write_text(root / "data/visual/budgets.json", _BUDGETS_TEXT)
    write_text(root / "data/visual/style/palette.json", _PALETTE_TEXT)
    write_text(root / "data/visual/style/prompt-template.md", _PROMPT_TEMPLATE_TEXT)
    for name, text in _SCHEMA_TEXTS.items():
        write_text(root / "data/schemas/visual" / name, text)
    write_file(root / "assets/fonts/OFL-fixture.txt", _FIXTURE_LICENSE_BYTES)
    ledger = {
        "schema_version": 1,
        "updated": "2026-12-28",
        "note": "Synthetic fixture licence ledger.",
        "allowlist_spdx": list(_REAL_LEDGER["allowlist_spdx"]),
        "forbidden_markers": list(_REAL_LEDGER.get("forbidden_markers") or []),
        "items": [
            {
                "asset_id": "font.fixture_tiny",
                "title": "Fixture Tiny Font",
                "author": "Test Fixture",
                "source_url": "https://example.invalid/font",
                "license_spdx": "OFL-1.1",
                "license_url": "https://openfontlicense.org/",
                "license_text_file": "assets/fonts/OFL-fixture.txt",
                "modifications": "None (test fixture).",
                "attribution_text": "Fixture Tiny Font (test fixture), OFL-1.1.",
                "used_in": ["assets/fonts/OFL-fixture.txt"],
                "obtained_on": "2026-12-28",
                "terms_snapshot": "Synthetic fixture terms snapshot.",
                "files": [
                    {
                        "path": "assets/fonts/OFL-fixture.txt",
                        "bytes": len(_FIXTURE_LICENSE_BYTES),
                        "sha256": hashlib.sha256(_FIXTURE_LICENSE_BYTES).hexdigest(),
                    }
                ],
            }
        ],
    }
    write_json(root / vc.LICENSES_PATH, ledger)
    (root / "data/visual/source").mkdir(parents=True, exist_ok=True)
    (root / "data/visual/prompts").mkdir(parents=True, exist_ok=True)
    (root / "site/assets").mkdir(parents=True, exist_ok=True)
    return root


def base_art_files(
    root: Path,
    content_id: str,
    *,
    small_bytes: int = 64,
    zoom_bytes: int = 64,
    thumb_bytes: int = 64,
    dialog_bytes: int = 64,
    include_web: bool = True,
    token: bool = False,
) -> list[dict[str, str]]:
    folder = "tokens" if token else "art"
    runtime_prefix = f"res://assets/card_art/gen-01/{folder}/"
    derivatives: list[dict[str, str]] = []
    write_file(root / f"assets/card_art/gen-01/{folder}/{content_id}_512.webp", make_fake_webp(512, 448, small_bytes))
    derivatives.append({"role": "runtime_small", "path": f"{runtime_prefix}{content_id}_512.webp"})
    write_file(root / f"assets/card_art/gen-01/{folder}/{content_id}_1024.webp", make_fake_webp(1024, 896, zoom_bytes))
    derivatives.append({"role": "runtime_zoom", "path": f"{runtime_prefix}{content_id}_1024.webp"})
    if include_web:
        write_file(root / f"site/assets/card_art/{content_id}_320.webp", make_fake_webp(320, 280, thumb_bytes))
        derivatives.append({"role": "web_thumb", "path": f"site/assets/card_art/{content_id}_320.webp"})
        write_file(root / f"site/assets/card_art/{content_id}_512.webp", make_fake_webp(512, 448, dialog_bytes))
        derivatives.append({"role": "web_dialog", "path": f"site/assets/card_art/{content_id}_512.webp"})
    return derivatives


def art_descriptor(
    content_id: str,
    *,
    kind: str = "card_art",
    status: str = "approved",
    title: str = "Test Art",
    alt_text: str | None = "A test illustration.",
    derivatives: list[dict[str, str]] | None = None,
    provenance: dict[str, Any] | None = None,
    review: dict[str, Any] | None = None,
    prompt_file: str | None = None,
    faction: str | None = None,
) -> dict[str, Any]:
    descriptor: dict[str, Any] = {
        "schema_version": 1,
        "asset_id": f"{kind}.{content_id}",
        "kind": kind,
        "id": content_id,
        "status": status,
        "title": title,
        "content_id": content_id,
        "style_version": vc.STYLE_VERSION,
        "focal": [0.54, 0.58],
        "brief": "Test art brief.",
    }
    if alt_text is not None:
        descriptor["alt_text"] = alt_text
    if faction is not None:
        descriptor["faction"] = faction
    if prompt_file is not None:
        descriptor["prompt_file"] = prompt_file
    if provenance is None:
        provenance = {
            "source_kind": "original",
            "tool": "test-suite",
            "tool_version": "1",
            "license": "pending-U-01",
            "master_location": "art-source/test/master.png",
        }
    descriptor["provenance"] = provenance
    if review is None:
        review = {
            "approved_by": "designer",
            "approved_on": "2026-12-28",
            "batch": "test-batch",
        }
    descriptor["review"] = review
    if derivatives is None:
        derivatives = []
    descriptor["derivatives"] = derivatives
    return descriptor


def add_art(
    root: Path,
    content_id: str,
    *,
    kind: str = "card_art",
    status: str = "approved",
    include_web: bool | None = None,
    token: bool = False,
    small_bytes: int = 64,
    zoom_bytes: int = 64,
    provenance: dict[str, Any] | None = None,
    review: dict[str, Any] | None = None,
    alt_text: str | None = "A test illustration.",
    prompt_text: str | None = None,
    prompt_file: str | None = None,
) -> Path:
    if include_web is None:
        include_web = status == "published"
    derivatives = base_art_files(
        root,
        content_id,
        small_bytes=small_bytes,
        zoom_bytes=zoom_bytes,
        include_web=include_web,
        token=token,
    )
    if prompt_text is not None:
        prompt_file = f"data/visual/prompts/{kind}/{content_id}.md"
        write_text(root / prompt_file, prompt_text)
    descriptor = art_descriptor(
        content_id,
        kind=kind,
        status=status,
        derivatives=derivatives,
        provenance=provenance,
        review=review,
        alt_text=alt_text,
        prompt_file=prompt_file,
    )
    path = root / f"data/visual/source/{kind}/{content_id}.yaml"
    write_yaml(path, descriptor)
    return path
