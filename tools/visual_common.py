#!/usr/bin/env python3
"""Shared helpers for the Iron Charter visual asset pipeline (Phase 0).

Pure stdlib + PyYAML + (optional jsonschema) helpers used by asset_new.py,
asset_build.py and asset_lint.py. No network access and no image decoding:
image files are inspected only through their container headers (PNG/WebP/JPEG)
so the pipeline stays fast and headless-safe.
"""

from __future__ import annotations

import hashlib
import json
import re
import struct
import subprocess
from pathlib import Path
from typing import Any

try:
    import yaml
except ImportError as exc:  # pragma: no cover - dependency not installed
    raise SystemExit(
        "ERROR: PyYAML is required for the visual asset pipeline. "
        "Install tooling with: python -m pip install -r tools/requirements-dev.txt"
    ) from exc

REPO_ROOT = Path(__file__).resolve().parent.parent

VISUAL_DIR = Path("data/visual")
SOURCE_DIR = VISUAL_DIR / "source"
PROMPTS_DIR = VISUAL_DIR / "prompts"
STYLE_DIR = VISUAL_DIR / "style"
BUDGETS_PATH = VISUAL_DIR / "budgets.json"
LICENSES_PATH = VISUAL_DIR / "LICENSES.json"
MANIFEST_PATH = VISUAL_DIR / "visual-manifest.json"
CONTENT_MANIFEST_PATH = Path("data/generations/gen-01/manifest.json")
SCHEMA_DIR = Path("data/schemas/visual")
DESCRIPTOR_SCHEMA_PATH = SCHEMA_DIR / "asset-descriptor.schema.json"
MANIFEST_SCHEMA_PATH = SCHEMA_DIR / "visual-manifest.schema.json"
LICENSES_SCHEMA_PATH = SCHEMA_DIR / "licenses.schema.json"

SCHEMA_VERSION = 1
GENERATION_ID = "gen-01"
STYLE_VERSION = "black-plate-charter-v1"
HIDDEN_POLICY = "never_resolve_art_name_sound_standee_for_hidden_or_face_down"
CONTENT_LOOKUP_POLICY = "by_content_kind_and_content_id_never_display_name"
MISSING_ART_FALLBACK = "procedural_charter_plate"

KINDS = (
    "card_art",
    "leader_art",
    "doctrine_art",
    "token_art",
    "emblem",
    "icon",
    "font",
    "ui",
    "env",
    "standee",
    "vfx",
    "audio",
)
STATUSES = ("planned", "pilot", "approved", "published", "archived", "placeholder")
SHIPPABLE_STATUSES = ("approved", "published")
MATERIALIZED_STATUSES = ("pilot", "approved", "published")
SOURCE_KINDS = (
    "original",
    "ai_assisted",
    "hybrid",
    "cc0",
    "cc_by",
    "commissioned",
    "procedural",
    "ofl",
    "third_party",
)
FACTIONS = ("government", "military", "industry", "commerce", "underworld")
PROJECT_LICENSE_PENDING = "pending-U-01"
STANDEE_CLASSES = ("token", "line", "leader")

SLUG_RE = re.compile(r"^[a-z][a-z0-9_]*$")
DATE_RE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")

LEGACY_ID_PATTERNS: tuple[tuple[re.Pattern[str], str], ...] = (
    (
        re.compile(r"^(ind|mil|com|gov|und)_card_[0-9]+$"),
        "legacy iteration-1 card ID; use a live reset card content ID",
    ),
    (
        re.compile(r"^(ind|mil|com|gov|und)_leader_[0-9]+$"),
        "legacy iteration-1 Leader ID; use a live reset Leader content ID",
    ),
    (
        re.compile(r"^(ind|mil|com|gov|und)_doctrine_[0-9]+$"),
        "legacy iteration-1 Doctrine ID; use a live reset Doctrine content ID",
    ),
    (
        re.compile(r"^(ind|mil|com|gov|und)_(worker|recruit)_token$"),
        "legacy iteration-1 token ID; use a live reset token content ID",
    ),
)
RESERVED_HIDDEN_IDS = frozenset(
    {
        "hidden",
        "face_down",
        "facedown",
        "card_back_hidden",
        "unrevealed",
        "unknown",
        "secret_card",
    }
)

RASTER_FORMATS = ("png", "webp", "jpg", "jpeg", "gif")


class VisualError(ValueError):
    """Raised for visual pipeline configuration or semantic errors."""


class VisualYamlError(ValueError):
    """Raised when a visual YAML source cannot be loaded strictly."""


# ---------------------------------------------------------------------------
# Deterministic IO helpers
# ---------------------------------------------------------------------------


def dumps_canonical(value: Any) -> str:
    """Canonical repository JSON text: 2-space indent, UTF-8, LF newline."""
    return json.dumps(value, indent=2, ensure_ascii=False) + "\n"


def write_json(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(dumps_canonical(value), encoding="utf-8", newline="\n")


def load_json_file(path: Path) -> Any:
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise VisualError(f"missing file: {path}") from exc
    except json.JSONDecodeError as exc:
        raise VisualError(f"invalid JSON in {path}: {exc}") from exc


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_text(text: str) -> str:
    return sha256_bytes(text.encode("utf-8"))


def sha256_file(path: Path) -> str:
    return sha256_bytes(Path(path).read_bytes())


class _StrictLoader(yaml.SafeLoader):
    """SafeLoader that rejects duplicate mapping keys."""


def _construct_mapping_strict(
    loader: _StrictLoader, node: yaml.MappingNode, deep: bool = False
) -> dict[str, Any]:
    mapping: dict[str, Any] = {}
    for key_node, value_node in node.value:
        key = loader.construct_object(key_node, deep=deep)
        if not isinstance(key, str):
            raise yaml.constructor.ConstructorError(
                None,
                None,
                f"mapping keys must be strings, got {type(key).__name__}",
                key_node.start_mark,
            )
        if key in mapping:
            raise yaml.constructor.ConstructorError(
                None,
                None,
                f"duplicate mapping key '{key}'",
                key_node.start_mark,
            )
        mapping[key] = loader.construct_object(value_node, deep=deep)
    return mapping


_StrictLoader.add_constructor(
    yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _construct_mapping_strict
)


def load_yaml_text(text: str) -> Any:
    try:
        for event in yaml.parse(text, Loader=yaml.SafeLoader):
            if isinstance(event, yaml.AliasEvent):
                raise VisualYamlError("YAML anchors/aliases are not allowed in visual source files")
    except VisualYamlError:
        raise
    except yaml.YAMLError as exc:
        raise VisualYamlError(f"invalid YAML: {exc}") from exc
    try:
        return yaml.load(text, Loader=_StrictLoader)
    except yaml.YAMLError as exc:
        raise VisualYamlError(f"invalid YAML: {exc}") from exc


def load_yaml_file(path: Path) -> Any:
    try:
        text = Path(path).read_text(encoding="utf-8")
    except OSError as exc:
        raise VisualYamlError(f"could not read {path}: {exc}") from exc
    return load_yaml_text(text)


def dump_yaml_text(value: Any) -> str:
    return yaml.safe_dump(
        value,
        sort_keys=False,
        allow_unicode=True,
        default_flow_style=False,
        width=10000,
    )


# ---------------------------------------------------------------------------
# ID guards
# ---------------------------------------------------------------------------


def slug_ok(value: Any) -> bool:
    return isinstance(value, str) and bool(SLUG_RE.match(value)) and 2 <= len(value) <= 64


def legacy_id_reason(value: str) -> str | None:
    for pattern, reason in LEGACY_ID_PATTERNS:
        if pattern.match(value):
            return reason
    return None


def hidden_id_reason(value: str) -> str | None:
    lowered = value.lower()
    if lowered in RESERVED_HIDDEN_IDS:
        return "reserved hidden/face-down identifier"
    if "face_down" in lowered or "facedown" in lowered:
        return "identifier implies hidden/face-down state"
    if lowered.startswith("hidden_") or lowered.endswith("_hidden"):
        return "reserved hidden-state namespace"
    return None


def id_guard_error(value: str, label: str = "id") -> str | None:
    legacy = legacy_id_reason(value)
    if legacy:
        return f"{label} '{value}' is rejected: {legacy}"
    hidden = hidden_id_reason(value)
    if hidden:
        return f"{label} '{value}' is rejected: {hidden}"
    return None


# ---------------------------------------------------------------------------
# Content index
# ---------------------------------------------------------------------------


def load_content_index(root: Path) -> dict[str, Any]:
    root = Path(root).resolve()
    manifest_path = root / CONTENT_MANIFEST_PATH
    manifest = load_json_file(manifest_path)
    if not isinstance(manifest, dict):
        raise VisualError("content manifest root must be an object")
    entries = manifest.get("entries")
    if not isinstance(entries, dict):
        raise VisualError("content manifest is missing entries")
    group_kinds = (
        ("cards", "card"),
        ("leaders", "leader"),
        ("doctrines", "doctrine"),
        ("tokens", "token"),
    )
    by_kind: dict[str, dict[str, dict[str, Any]]] = {kind: {} for _key, kind in group_kinds}
    for group_key, content_kind in group_kinds:
        items = entries.get(group_key, [])
        if not isinstance(items, list):
            raise VisualError(f"content manifest entries.{group_key} must be a list")
        for item in items:
            if not isinstance(item, dict) or not isinstance(item.get("id"), str):
                continue
            by_kind[content_kind][item["id"]] = {
                "id": item["id"],
                "name": str(item.get("name", item["id"])),
                "kind": content_kind,
                "type": item.get("type"),
                "factions": list(item.get("factions") or []),
                "tier": item.get("tier"),
                "keywords": list(item.get("keywords") or []),
                "status": item.get("status"),
            }
    snapshot: list[dict[str, Any]] = []
    for content_kind in ("card", "leader", "doctrine", "token"):
        for content_id in sorted(by_kind[content_kind]):
            meta = by_kind[content_kind][content_id]
            snapshot.append(
                {
                    "id": meta["id"],
                    "name": meta["name"],
                    "kind": meta["kind"],
                    "type": meta["type"],
                    "factions": meta["factions"],
                    "tier": meta["tier"],
                    "keywords": meta["keywords"],
                    "status": meta["status"],
                }
            )
    return {
        "generation": str(manifest.get("generation", GENERATION_ID)),
        "source": CONTENT_MANIFEST_PATH.as_posix(),
        "content_hash": manifest.get("content_hash"),
        "content_fingerprint": manifest.get("content_fingerprint"),
        "snapshot_sha256": sha256_text(dumps_canonical(snapshot)),
        "counts": manifest.get("counts", {}),
        "by_kind": by_kind,
    }


def content_meta_for_entry(index: dict[str, Any], content_kind: str, content_id: str) -> dict[str, Any] | None:
    return index["by_kind"].get(content_kind, {}).get(content_id)


def build_content_block(index: dict[str, Any], content_kind: str, content_id: str) -> dict[str, Any]:
    meta = content_meta_for_entry(index, content_kind, content_id)
    if meta is None:
        raise VisualError(f"unknown content ID '{content_id}' for content kind '{content_kind}'")
    factions = list(meta.get("factions") or [])
    block: dict[str, Any] = {
        "generation": index["generation"],
        "content_kind": content_kind,
        "content_id": content_id,
        "name": meta["name"],
        "primary_faction": factions[0] if factions else None,
        "factions": factions,
        "card_type": meta.get("type"),
        "tier": meta.get("tier"),
        "keywords": list(meta.get("keywords") or []),
        "content_status": meta.get("status"),
    }
    block["content_sha256"] = sha256_text(dumps_canonical(block))
    return block


def standee_content_ids(desc: dict[str, Any]) -> list[str]:
    ids: list[str] = []
    if isinstance(desc.get("content_id"), str):
        ids.append(desc["content_id"])
    raw = desc.get("content_ids")
    if isinstance(raw, list):
        for item in raw:
            if isinstance(item, str) and item not in ids:
                ids.append(item)
    return ids


# ---------------------------------------------------------------------------
# Budgets / licences
# ---------------------------------------------------------------------------


def load_budgets(root: Path) -> dict[str, Any]:
    data = load_json_file(Path(root).resolve() / BUDGETS_PATH)
    if not isinstance(data, dict):
        raise VisualError("budgets.json root must be an object")
    return data


def validate_budgets_data(data: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    if data.get("schema_version") != 1:
        errors.append("budgets.json schema_version must be 1")
    classes = data.get("budget_classes")
    if not isinstance(classes, dict):
        errors.append("budgets.json budget_classes must be an object")
    else:
        for key in (
            "tracked_repo_alpha",
            "tracked_repo_launch",
            "site_alpha",
            "site_launch",
            "card_runtime_art",
            "web_art",
            "shell_env_fonts",
            "fonts",
            "site_fonts",
            "icons_emblems",
            "env_kits",
            "standees_pilot",
            "standees_full",
            "vfx",
            "audio",
            "single_file",
            "font_file",
        ):
            item = classes.get(key)
            if not isinstance(item, dict) or not isinstance(item.get("cap_bytes"), int):
                errors.append(f"budgets.json budget_classes.{key}.cap_bytes must be an integer")
    vram = data.get("vram_budgets_mib")
    if not isinstance(vram, dict):
        errors.append("budgets.json vram_budgets_mib must be an object")
    else:
        for key, expected in (("ui_steady", 64), ("with_standees", 96), ("hard", 128)):
            if vram.get(key) != expected:
                errors.append(f"budgets.json vram_budgets_mib.{key} must be {expected}")
    kinds = data.get("kinds")
    if not isinstance(kinds, dict):
        errors.append("budgets.json kinds must be an object")
    else:
        for kind in KINDS:
            config = kinds.get(kind)
            if not isinstance(config, dict):
                errors.append(f"budgets.json kinds.{kind} is missing")
                continue
            rules = config.get("derivative_rules")
            if not isinstance(rules, dict) or not rules:
                errors.append(f"budgets.json kinds.{kind}.derivative_rules must be a non-empty object")
                continue
            for role, rule in rules.items():
                if not isinstance(rule, dict):
                    errors.append(f"budgets.json kinds.{kind}.derivative_rules.{role} must be an object")
                    continue
                if not isinstance(rule.get("allowed_prefixes"), list):
                    errors.append(f"budgets.json kinds.{kind}.derivative_rules.{role}.allowed_prefixes missing")
                if not isinstance(rule.get("formats"), list):
                    errors.append(f"budgets.json kinds.{kind}.derivative_rules.{role}.formats missing")
                if not isinstance(rule.get("hard_cap_bytes"), int):
                    errors.append(f"budgets.json kinds.{kind}.derivative_rules.{role}.hard_cap_bytes missing")
    return errors


def load_licenses(root: Path) -> dict[str, Any]:
    data = load_json_file(Path(root).resolve() / LICENSES_PATH)
    if not isinstance(data, dict):
        raise VisualError("LICENSES.json root must be an object")
    return data


def ledger_items_by_id(data: dict[str, Any]) -> dict[str, dict[str, Any]]:
    items = data.get("items")
    if not isinstance(items, list):
        return {}
    return {
        str(item["asset_id"]): item
        for item in items
        if isinstance(item, dict) and isinstance(item.get("asset_id"), str)
    }


def validate_licenses_data(data: dict[str, Any], root: Path) -> list[str]:
    root = Path(root).resolve()
    errors = validate_json_schema(root, LICENSES_SCHEMA_PATH, data, prefix="LICENSES.json")
    allowlist = data.get("allowlist_spdx")
    forbidden_markers = [str(x).upper() for x in (data.get("forbidden_markers") or [])]
    items = data.get("items")
    if not isinstance(items, list):
        return errors
    seen_ids: set[str] = set()
    for index, item in enumerate(items):
        if not isinstance(item, dict):
            continue
        asset_id = str(item.get("asset_id", f"items[{index}]"))
        if asset_id in seen_ids:
            errors.append(f"LICENSES.json: duplicate asset_id '{asset_id}'")
        seen_ids.add(asset_id)
        spdx = str(item.get("license_spdx", ""))
        if isinstance(allowlist, list) and spdx not in allowlist:
            errors.append(f"LICENSES.json: {asset_id} license_spdx '{spdx}' is not in allowlist_spdx")
        upper_spdx = spdx.upper()
        spdx_tokens = set(re.split(r"[-.\s+/()]+", upper_spdx))
        for marker in forbidden_markers:
            if marker in ("NC", "ND", "SA", "GPL", "AGPL"):
                # Short copyleft/non-commercial markers must match an SPDX token,
                # not a substring (e.g. HPND must not match ND, Apache-2.0 must not match SA).
                if marker in spdx_tokens:
                    errors.append(f"LICENSES.json: {asset_id} uses forbidden licence marker '{marker}'")
            elif marker and marker.lower() in spdx.lower():
                errors.append(f"LICENSES.json: {asset_id} uses forbidden licence marker '{marker}'")
        used_in = item.get("used_in")
        if isinstance(used_in, list):
            for rel in used_in:
                if not isinstance(rel, str) or not is_safe_repo_path(rel):
                    errors.append(f"LICENSES.json: {asset_id} has unsafe used_in path {rel!r}")
                    continue
                if not (root / rel).is_file():
                    errors.append(f"LICENSES.json: {asset_id} used_in file missing: {rel}")
        text_file = item.get("license_text_file")
        if isinstance(text_file, str):
            if not is_safe_repo_path(text_file) or not (root / text_file).is_file():
                errors.append(f"LICENSES.json: {asset_id} license_text_file missing: {text_file}")
        files = item.get("files")
        if isinstance(files, list):
            for file_entry in files:
                if not isinstance(file_entry, dict):
                    continue
                rel = file_entry.get("path")
                if not isinstance(rel, str) or not is_safe_repo_path(rel):
                    errors.append(f"LICENSES.json: {asset_id} has unsafe file path {rel!r}")
                    continue
                path = root / rel
                if not path.is_file():
                    errors.append(f"LICENSES.json: {asset_id} listed file missing: {rel}")
                    continue
                data_bytes = path.read_bytes()
                if file_entry.get("bytes") != len(data_bytes):
                    errors.append(
                        f"LICENSES.json: {asset_id} {rel} bytes mismatch "
                        f"(ledger {file_entry.get('bytes')}, actual {len(data_bytes)})"
                    )
                digest = sha256_bytes(data_bytes)
                if file_entry.get("sha256") != digest:
                    errors.append(
                        f"LICENSES.json: {asset_id} {rel} sha256 mismatch "
                        f"(ledger {file_entry.get('sha256')}, actual {digest})"
                    )
    return errors


def license_allowed(license_value: str, ledger: dict[str, Any]) -> bool:
    if license_value == PROJECT_LICENSE_PENDING:
        return True
    allowlist = ledger.get("allowlist_spdx") or []
    return license_value in allowlist


# ---------------------------------------------------------------------------
# File paths, formats, headers
# ---------------------------------------------------------------------------


def is_safe_repo_path(value: str) -> bool:
    if not isinstance(value, str) or not value or "\\" in value:
        return False
    if value.startswith("/") or re.match(r"^[A-Za-z]:", value):
        return False
    parts = value.split("/")
    return all(part not in ("", ".", "..") for part in parts)


def resolve_manifest_path(root: Path, path: str) -> tuple[Path | None, str | None]:
    """Resolve a res:// or repo-relative manifest path under root."""
    root = Path(root).resolve()
    if not isinstance(path, str) or not path:
        return None, f"invalid path {path!r}"
    if path.startswith("res://"):
        rel = path[len("res://") :]
    else:
        rel = path
    if not is_safe_repo_path(rel):
        return None, f"unsafe path '{path}' (must be forward-slash relative, no '..')"
    target = (root / rel).resolve()
    try:
        target.relative_to(root)
    except ValueError:
        return None, f"path escapes repository root: '{path}'"
    return target, None


def path_format(rel_path: str) -> str:
    suffix = Path(rel_path).suffix.lower().lstrip(".")
    return "jpg" if suffix == "jpeg" else suffix


def check_file_magic(data: bytes, fmt: str) -> str | None:
    if fmt in RASTER_FORMATS:
        if fmt == "png":
            if not data.startswith(b"\x89PNG\r\n\x1a\n"):
                return "missing PNG signature"
        elif fmt == "webp":
            if not (len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP"):
                return "missing RIFF/WEBP header"
        elif fmt in ("jpg", "jpeg"):
            if not data.startswith(b"\xff\xd8\xff"):
                return "missing JPEG signature"
        elif fmt == "gif":
            if not data.startswith((b"GIF87a", b"GIF89a")):
                return "missing GIF signature"
    elif fmt == "svg":
        sample = data[:4096].lower()
        if b"<svg" not in sample:
            return "missing <svg> root"
    elif fmt == "woff2":
        if not data.startswith(b"wOF2"):
            return "missing WOFF2 magic 'wOF2'"
    elif fmt == "ttf":
        if not data.startswith((b"\x00\x01\x00\x00", b"true")):
            return "missing TTF magic"
    elif fmt == "otf":
        if not data.startswith(b"OTTO"):
            return "missing OTF magic 'OTTO'"
    elif fmt == "glb":
        if not data.startswith(b"glTF"):
            return "missing GLB magic 'glTF'"
    elif fmt == "ogg":
        if not data.startswith(b"OggS"):
            return "missing OggS magic"
    elif fmt == "wav":
        if not (len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WAVE"):
            return "missing RIFF/WAVE header"
    return None


def parse_image_dimensions(data: bytes, fmt: str) -> tuple[int, int] | None:
    if fmt == "png":
        if len(data) >= 24 and data[12:16] == b"IHDR":
            width, height = struct.unpack(">II", data[16:24])
            return int(width), int(height)
        return None
    if fmt == "webp":
        if not (len(data) >= 30 and data[:4] == b"RIFF" and data[8:12] == b"WEBP"):
            return None
        chunk = data[12:16]
        if chunk == b"VP8X" and len(data) >= 30:
            width = 1 + int.from_bytes(data[24:27], "little")
            height = 1 + int.from_bytes(data[27:30], "little")
            return width, height
        if chunk == b"VP8L" and len(data) >= 25 and data[20] == 0x2F:
            bits = int.from_bytes(data[21:25], "little")
            width = (bits & 0x3FFF) + 1
            height = ((bits >> 14) & 0x3FFF) + 1
            return width, height
        if chunk == b"VP8 ":
            start = data.find(b"\x9d\x01\x2a", 20, 40)
            if start != -1 and len(data) >= start + 7:
                width = int.from_bytes(data[start + 3 : start + 5], "little") & 0x3FFF
                height = int.from_bytes(data[start + 5 : start + 7], "little") & 0x3FFF
                return width, height
        return None
    if fmt in ("jpg", "jpeg"):
        index = 2
        while index + 9 < len(data):
            if data[index] != 0xFF:
                index += 1
                continue
            marker = data[index + 1]
            index += 2
            if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
                continue
            if index + 2 > len(data):
                break
            length = int.from_bytes(data[index : index + 2], "big")
            if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                if index + 7 <= len(data):
                    height = int.from_bytes(data[index + 3 : index + 5], "big")
                    width = int.from_bytes(data[index + 5 : index + 7], "big")
                    return width, height
                return None
            if length < 2:
                return None
            index += length
        return None
    if fmt == "gif":
        if len(data) >= 10 and data[:6] in (b"GIF87a", b"GIF89a"):
            width, height = struct.unpack("<HH", data[6:10])
            return int(width), int(height)
        return None
    return None


_METADATA_CACHE: dict[tuple[str, str, int, int], tuple[dict[str, Any] | None, str | None]] = {}
_SCHEMA_VALIDATOR_CACHE: dict[str, Any] = {}


def inspect_file_metadata(path: Path, fmt: str) -> tuple[dict[str, Any] | None, str | None]:
    """Return file metadata (bytes, sha256, width, height) or an error.

    Results are cached in-process by (path, format, mtime_ns, size) so callers
    that validate the same derivative/ledger file more than once (for example
    asset_lint running drift + independent checks) hash it only once. Image
    headers are read only for present raster derivatives; with no image
    derivatives no image header parsing occurs at all.
    """
    path = Path(path)
    try:
        stat = path.stat()
    except OSError as exc:
        return None, f"could not read file: {exc}"
    cache_key = (str(path.resolve()), fmt, stat.st_mtime_ns, stat.st_size)
    cached = _METADATA_CACHE.get(cache_key)
    if cached is not None:
        meta, error = cached
        return (dict(meta) if meta is not None else None), error
    try:
        data = path.read_bytes()
    except OSError as exc:
        return None, f"could not read file: {exc}"
    if not data:
        result: tuple[dict[str, Any] | None, str | None] = (None, "file is empty")
        _METADATA_CACHE[cache_key] = result
        return result
    magic_error = check_file_magic(data, fmt)
    if magic_error:
        result = (None, magic_error)
        _METADATA_CACHE[cache_key] = result
        return result
    width: int | None = None
    height: int | None = None
    if fmt in RASTER_FORMATS:
        dims = parse_image_dimensions(data, fmt)
        if dims is None:
            result = (None, f"could not parse {fmt.upper()} dimensions from header")
            _METADATA_CACHE[cache_key] = result
            return result
        width, height = dims
    meta = {
        "format": fmt,
        "width": width,
        "height": height,
        "bytes": len(data),
        "sha256": sha256_bytes(data),
    }
    _METADATA_CACHE[cache_key] = (meta, None)
    return dict(meta), None


# ---------------------------------------------------------------------------
# JSON Schema validation
# ---------------------------------------------------------------------------


def _schema_validator(root: Path, schema_path: Path) -> Any:
    try:
        from jsonschema import Draft202012Validator
    except ImportError as exc:  # pragma: no cover
        raise VisualError("jsonschema is required for visual schema validation") from exc
    resolved = (Path(root).resolve() / schema_path).resolve()
    try:
        raw = resolved.read_bytes()
    except OSError as exc:
        raise VisualError(f"could not read schema {resolved}: {exc}") from exc
    cache_key = sha256_bytes(raw)
    validator = _SCHEMA_VALIDATOR_CACHE.get(cache_key)
    if validator is None:
        try:
            schema = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise VisualError(f"invalid JSON in schema {resolved}: {exc}") from exc
        validator = Draft202012Validator(schema)
        _SCHEMA_VALIDATOR_CACHE[cache_key] = validator
    return validator


def validate_json_schema(
    root: Path,
    schema_path: Path,
    instance: Any,
    *,
    prefix: str = "",
) -> list[str]:
    validator = _schema_validator(root, schema_path)
    errors: list[str] = []
    for error in sorted(validator.iter_errors(instance), key=lambda item: list(item.absolute_path)):
        location = "/".join(str(part) for part in error.absolute_path) or "$"
        prefix_text = f"{prefix}: " if prefix else ""
        errors.append(f"{prefix_text}{location}: {error.message}")
    return errors


# ---------------------------------------------------------------------------
# Descriptor discovery & validation
# ---------------------------------------------------------------------------


def descriptor_paths(root: Path) -> list[Path]:
    source_root = Path(root).resolve() / SOURCE_DIR
    if not source_root.is_dir():
        return []
    return sorted(
        (path for path in source_root.glob("*/*.yaml") if path.is_file()),
        key=lambda path: path.relative_to(source_root).as_posix(),
    )


def source_rel_for(root: Path, path: Path) -> str:
    return path.resolve().relative_to(Path(root).resolve()).as_posix()


def expected_asset_id(kind: str, asset_slug: str) -> str:
    return f"{kind}.{asset_slug}"


def expected_prompt_path(kind: str, asset_slug: str) -> str:
    return f"{PROMPTS_DIR.as_posix()}/{kind}/{asset_slug}.md"


def validate_descriptor(
    root: Path,
    desc: Any,
    *,
    index: dict[str, Any],
    budgets: dict[str, Any],
    ledger: dict[str, Any],
    source_path: Path | None = None,
    validate_schema: bool = True,
) -> list[str]:
    root = Path(root).resolve()
    errors: list[str] = []
    label = source_path.name if source_path is not None else "descriptor"
    if not isinstance(desc, dict):
        return [f"{label}: descriptor root must be a mapping"]
    if validate_schema:
        for error in validate_json_schema(root, DESCRIPTOR_SCHEMA_PATH, desc, prefix=label):
            errors.append(error)
        if errors:
            return errors

    kind = str(desc.get("kind", ""))
    asset_slug = str(desc.get("id", ""))
    asset_id = str(desc.get("asset_id", ""))
    status = str(desc.get("status", ""))
    if kind not in KINDS:
        errors.append(f"{label}: unknown kind '{kind}'")
        return errors
    if not slug_ok(asset_slug):
        errors.append(f"{label}: id '{asset_slug}' must be snake_case (2-64 characters)")
        return errors
    if asset_id != expected_asset_id(kind, asset_slug):
        errors.append(
            f"{label}: asset_id '{asset_id}' must equal '{expected_asset_id(kind, asset_slug)}'"
        )
    if status not in STATUSES:
        errors.append(f"{label}: unknown status '{status}'")
    if source_path is not None:
        expected_rel = (SOURCE_DIR / kind / f"{asset_slug}.yaml").as_posix()
        actual_rel = source_rel_for(root, source_path)
        if actual_rel != expected_rel:
            errors.append(f"{label}: descriptor path must be {expected_rel}, found {actual_rel}")
    for field in ("id", "content_id"):
        value = desc.get(field)
        if isinstance(value, str):
            guard = id_guard_error(value, field)
            if guard:
                errors.append(f"{label}: {guard}")
    raw_content_ids = desc.get("content_ids")
    if isinstance(raw_content_ids, list):
        for content_id in raw_content_ids:
            if isinstance(content_id, str):
                guard = id_guard_error(content_id, "content_ids")
                if guard:
                    errors.append(f"{label}: {guard}")

    kcfg = budgets.get("kinds", {}).get(kind)
    if not isinstance(kcfg, dict):
        errors.append(f"{label}: budgets.json has no configuration for kind '{kind}'")
        return errors
    rules = kcfg.get("derivative_rules", {})

    content_kind = kcfg.get("content_kind")
    requires_content = bool(kcfg.get("requires_content_id"))
    content_id = desc.get("content_id")
    content_ids = desc.get("content_ids")
    if requires_content:
        if not isinstance(content_id, str) or not content_id:
            errors.append(f"{label}: kind '{kind}' requires content_id")
        else:
            if content_id != asset_slug:
                errors.append(f"{label}: content-bound descriptor id must equal content_id '{content_id}'")
            if content_kind and content_meta_for_entry(index, str(content_kind), content_id) is None:
                legacy = legacy_id_reason(content_id)
                detail = f" ({legacy})" if legacy else ""
                errors.append(
                    f"{label}: unknown content_id '{content_id}' for content kind "
                    f"'{content_kind}'{detail}; content may be renamed/removed, update or delete descriptor"
                )
            else:
                meta = content_meta_for_entry(index, str(content_kind), content_id) or {}
                faction = desc.get("faction")
                if isinstance(faction, str) and faction not in (meta.get("factions") or []):
                    errors.append(f"{label}: faction '{faction}' does not match content factions {meta.get('factions')}")
        if content_ids is not None:
            errors.append(f"{label}: content_ids is only valid for standee descriptors")
    else:
        if isinstance(content_id, str) and kind != "standee":
            errors.append(f"{label}: content_id is not valid for non-content kind '{kind}'")
        if kind == "standee":
            for cid in standee_content_ids(desc):
                found = any(
                    content_meta_for_entry(index, ck, cid) is not None
                    for ck in ("card", "leader", "token")
                )
                if not found:
                    errors.append(f"{label}: standee content id '{cid}' is not in the live manifest")
        elif isinstance(content_ids, list) and content_ids:
            errors.append(f"{label}: content_ids is not valid for kind '{kind}'")

    if kind == "standee":
        if isinstance(desc.get("standee_class"), str) and desc["standee_class"] not in STANDEE_CLASSES:
            errors.append(f"{label}: standee_class must be one of {STANDEE_CLASSES}")
        if status in SHIPPABLE_STATUSES and not desc.get("standee_class"):
            errors.append(f"{label}: approved/published standee requires standee_class")
        if desc.get("derivatives") and not desc.get("standee_class"):
            errors.append(f"{label}: standee with derivatives requires standee_class")
    elif desc.get("standee_class") is not None:
        errors.append(f"{label}: standee_class is only valid for standee descriptors")

    prompt_file = desc.get("prompt_file")
    if isinstance(prompt_file, str):
        expected_prompt = expected_prompt_path(kind, asset_slug)
        if prompt_file != expected_prompt:
            errors.append(f"{label}: prompt_file must be {expected_prompt}, found {prompt_file}")
        elif not (root / prompt_file).is_file():
            errors.append(f"{label}: prompt_file does not exist: {prompt_file}")

    prov = desc.get("provenance") if isinstance(desc.get("provenance"), dict) else {}
    derivatives = desc.get("derivatives") if isinstance(desc.get("derivatives"), list) else []
    review = desc.get("review") if isinstance(desc.get("review"), dict) else {}
    materialized = status in MATERIALIZED_STATUSES or bool(derivatives)

    if materialized:
        source_kind = prov.get("source_kind")
        if source_kind not in SOURCE_KINDS:
            errors.append(
                f"{label}: status '{status}' (or declared derivatives) requires provenance.source_kind"
            )
        license_value = prov.get("license")
        if not isinstance(license_value, str) or not license_value:
            errors.append(f"{label}: status '{status}' requires provenance.license")
        elif not license_allowed(license_value, ledger):
            errors.append(f"{label}: license '{license_value}' is not allowlisted (pending-U-01 or SPDX allowlist)")
    else:
        license_value = prov.get("license")
        if isinstance(license_value, str) and license_value and not license_allowed(license_value, ledger):
            errors.append(f"{label}: license '{license_value}' is not allowlisted")

    source_kind = prov.get("source_kind")
    if source_kind in ("ai_assisted", "hybrid") and not kcfg.get("generative_ai_allowed", False):
        errors.append(
            f"{label}: AI-assisted finals are not allowed for shell/brand/standee kind '{kind}' "
            "(see VD-05 split policy)"
        )
    if source_kind in ("cc0", "cc_by", "ofl", "third_party"):
        license_item_id = prov.get("license_item_id")
        if not isinstance(license_item_id, str) or not license_item_id:
            errors.append(f"{label}: source_kind '{source_kind}' requires provenance.license_item_id")
        elif license_item_id not in ledger_items_by_id(ledger):
            errors.append(f"{label}: license_item_id '{license_item_id}' not found in LICENSES.json")

    if status in SHIPPABLE_STATUSES:
        if kcfg.get("alt_text_required", False):
            alt_text = desc.get("alt_text")
            if not isinstance(alt_text, str) or not alt_text.strip():
                errors.append(f"{label}: status '{status}' requires non-empty alt_text")
        approved_by = review.get("approved_by")
        approved_on = review.get("approved_on")
        batch = review.get("batch")
        if not isinstance(approved_by, str) or not approved_by.strip():
            errors.append(f"{label}: status '{status}' requires review.approved_by")
        if not isinstance(approved_on, str) or not DATE_RE.match(approved_on):
            errors.append(f"{label}: status '{status}' requires review.approved_on (YYYY-MM-DD)")
        if not isinstance(batch, str) or not batch.strip():
            errors.append(f"{label}: status '{status}' requires review.batch")
        published_on = review.get("published_on")
        if published_on is not None and (not isinstance(published_on, str) or not DATE_RE.match(published_on)):
            errors.append(f"{label}: review.published_on must be YYYY-MM-DD")
        if source_kind in ("ai_assisted", "hybrid"):
            for field in (
                "tool",
                "tool_version",
                "model",
                "model_revision",
                "model_license_snapshot_url",
                "terms_snapshot",
                "human_edits",
                "license",
            ):
                value = prov.get(field)
                if not isinstance(value, str) or not value.strip():
                    errors.append(f"{label}: {source_kind} provenance requires '{field}'")
            if "seed" not in prov:
                errors.append(f"{label}: {source_kind} provenance requires 'seed' (nullable)")
            if not isinstance(prov.get("params"), dict):
                errors.append(f"{label}: {source_kind} provenance requires 'params' object")
            if not isinstance(prov.get("references"), list):
                errors.append(f"{label}: {source_kind} provenance requires 'references' list")
            if not isinstance(prompt_file, str) or not prompt_file:
                errors.append(f"{label}: {source_kind} provenance requires prompt_file")
            elif (root / prompt_file).is_file():
                prompt_text = (root / prompt_file).read_text(encoding="utf-8")
                if "STYLE LOCK" not in prompt_text or "NEGATIVE" not in prompt_text:
                    errors.append(f"{label}: illustration prompt file must contain STYLE LOCK and NEGATIVE")
            if not isinstance(prov.get("master_location"), str) or not prov["master_location"].startswith("art-source/"):
                errors.append(f"{label}: {source_kind} provenance requires master_location under art-source/")
        if source_kind == "cc_by":
            if prov.get("license") not in ("CC-BY-3.0", "CC-BY-4.0"):
                errors.append(f"{label}: cc_by asset must use CC-BY-3.0 or CC-BY-4.0")
            if not isinstance(prov.get("attribution"), str) or not prov["attribution"].strip():
                errors.append(f"{label}: cc_by asset requires provenance.attribution")
        if source_kind == "ofl":
            if prov.get("license") != "OFL-1.1":
                errors.append(f"{label}: ofl asset must use license OFL-1.1")
            if not isinstance(prov.get("license_item_id"), str) or prov["license_item_id"] not in ledger_items_by_id(ledger):
                errors.append(f"{label}: ofl asset requires a valid license_item_id in LICENSES.json")
        if source_kind in ("cc0", "cc_by", "third_party"):
            if not isinstance(prov.get("attribution"), str) or not prov["attribution"].strip():
                if source_kind != "cc0":
                    errors.append(f"{label}: {source_kind} asset requires provenance.attribution")

    # Derivative role requirements and file validation.
    declared_roles = {
        str(item.get("role")) for item in derivatives if isinstance(item, dict) and isinstance(item.get("role"), str)
    }
    for role, rule in rules.items():
        required_for = rule.get("required_for") or []
        if status in required_for and role not in declared_roles:
            errors.append(f"{label}: status '{status}' requires derivative role '{role}'")
    for index_num, derivative in enumerate(derivatives):
        if not isinstance(derivative, dict):
            continue
        where = f"{label}: derivatives[{index_num}]"
        role = str(derivative.get("role", ""))
        if role not in rules:
            errors.append(f"{where}: role '{role}' is not valid for kind '{kind}'")
            continue
        rule = rules[role]
        rel_path = derivative.get("path")
        if not isinstance(rel_path, str):
            errors.append(f"{where}: missing path")
            continue
        allowed_prefixes = rule.get("allowed_prefixes") or []
        if allowed_prefixes and not any(rel_path.startswith(prefix) for prefix in allowed_prefixes):
            errors.append(
                f"{where}: path '{rel_path}' must start with one of {allowed_prefixes}"
            )
        target, path_error = resolve_manifest_path(root, rel_path)
        if path_error:
            errors.append(f"{where}: {path_error}")
            continue
        if target is None or not target.is_file():
            errors.append(f"{where}: file does not exist: {rel_path}")
            continue
        fmt = path_format(rel_path)
        formats = rule.get("formats") or []
        if formats and fmt not in formats:
            errors.append(f"{where}: format '{fmt}' not in allowed formats {formats}")
            continue
        meta, meta_error = inspect_file_metadata(target, fmt)
        if meta_error or meta is None:
            errors.append(f"{where}: {meta_error or 'unreadable file'}")
            continue
        hard_cap = rule.get("hard_cap_bytes")
        if kind == "standee":
            standee_class = desc.get("standee_class")
            class_caps = budgets.get("standee_file_caps_bytes") or {}
            if isinstance(standee_class, str) and standee_class in class_caps:
                hard_cap = class_caps[standee_class]
        if isinstance(hard_cap, int) and meta["bytes"] > hard_cap:
            errors.append(
                f"{where}: '{rel_path}' is {meta['bytes']} bytes, over hard cap {hard_cap} bytes"
            )
        if rule.get("width") is not None and meta["width"] != rule["width"]:
            errors.append(
                f"{where}: expected width {rule['width']} for role '{role}', got {meta['width']}"
            )
        if rule.get("height") is not None and meta["height"] != rule["height"]:
            errors.append(
                f"{where}: expected height {rule['height']} for role '{role}', got {meta['height']}"
            )
        for declared in ("width", "height"):
            declared_value = derivative.get(declared)
            if declared_value is not None and declared_value != meta[declared]:
                errors.append(
                    f"{where}: declared {declared} {declared_value} does not match actual {meta[declared]}"
                )
    return errors


# ---------------------------------------------------------------------------
# File inventory helpers
# ---------------------------------------------------------------------------

_IGNORED_WALK_DIRS = frozenset(
    {
        ".git",
        ".godot",
        ".venv",
        "venv",
        "__pycache__",
        "node_modules",
        "build",
        "export",
        ".pytest_cache",
        "coverage",
        "art-source",
        "reports",
    }
)


def repo_file_inventory(root: Path) -> tuple[list[tuple[str, int]], str]:
    """Return ([(relative_posix_path, bytes)], method) for the tracked payload.

    Prefers `git ls-files --cached --others --exclude-standard`, which respects
    .gitignore and includes staged/untracked files (so local pre-commit gates
    see new files). Falls back to a deterministic directory walk for fixture
    repositories outside git.
    """
    root = Path(root).resolve()
    completed = None
    if (root / ".git").exists():
        try:
            completed = subprocess.run(
                ["git", "-C", str(root), "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                capture_output=True,
                check=False,
                timeout=15,
            )
        except (OSError, subprocess.SubprocessError):
            completed = None
    if completed is not None and completed.returncode == 0:
        files: list[tuple[str, int]] = []
        for raw in completed.stdout.split(b"\0"):
            if not raw:
                continue
            rel = raw.decode("utf-8", errors="replace")
            path = root / rel
            if path.is_file():
                files.append((rel, path.stat().st_size))
        files.sort(key=lambda item: item[0])
        return files, "git"
    files = []
    for path in sorted(root.rglob("*"), key=lambda p: p.relative_to(root).as_posix()):
        if not path.is_file():
            continue
        rel = path.relative_to(root).as_posix()
        parts = set(rel.split("/")[:-1])
        if parts & _IGNORED_WALK_DIRS:
            continue
        if rel.endswith((".pyc", ".pyo")):
            continue
        files.append((rel, path.stat().st_size))
    return files, "walk"


def directory_bytes(root: Path, directory: str) -> int:
    target = Path(root).resolve() / directory
    if not target.is_dir():
        return 0
    return sum(path.stat().st_size for path in target.rglob("*") if path.is_file())
