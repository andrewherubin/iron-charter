#!/usr/bin/env python3
"""Generate the Iron Charter visual token outputs from one source of truth.

Reads:
  * data/visual/style/palette.json
  * data/visual/style/typography.json

Writes (deterministic LF text):
  * src/ui/ui_tokens.gd   (class_name UiTokens; pure constants + color lookup)
  * site/assets/tokens.css (CSS custom properties)

Usage:
    python tools/build_visual_tokens.py
    python tools/build_visual_tokens.py --check
    python tools/build_visual_tokens.py --root path/to/repo --check

Exit codes: 0 ok, 1 validation/drift error, 2 usage error.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
PALETTE_PATH = Path("data/visual/style/palette.json")
TYPOGRAPHY_PATH = Path("data/visual/style/typography.json")
OUTPUT_GDSCRIPT = Path("src/ui/ui_tokens.gd")
OUTPUT_CSS = Path("site/assets/tokens.css")

HEX_COLOR_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")
STYLE_ID_RE = re.compile(r"^[a-z][a-z0-9-]*$")
REQUIRED_MATERIALS = ("soot", "graphite", "iron", "steel", "vellum", "brass", "ember")
REQUIRED_FACTIONS = ("government", "military", "industry", "commerce", "underworld")
REQUIRED_FACTION_SHADES = ("deep", "mid", "light", "arcane", "ui")
REQUIRED_SEMANTIC = (
    "ready",
    "ward",
    "debt",
    "command",
    "leverage",
    "buff",
    "danger",
    "pin",
    "life_loss",
)
REQUIRED_FAMILIES = ("barlow_condensed", "ibm_plex_sans", "ibm_plex_mono", "source_serif_4")
REQUIRED_ROLES = (
    "card_name",
    "pt",
    "keyword_chip",
    "card_microcopy",
    "rules_reminder",
    "flavour",
    "board_chrome_label",
    "board_body",
    "numerals",
    "charter_title",
)


class TokenError(ValueError):
    """Raised when visual token sources fail validation."""


def _load_json_with_digest(path: Path) -> tuple[dict[str, Any], str]:
    try:
        raw = path.read_bytes()
    except FileNotFoundError as exc:
        raise TokenError(f"missing token source: {path}") from exc
    except OSError as exc:
        raise TokenError(f"could not read token source {path}: {exc}") from exc
    try:
        value = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise TokenError(f"invalid JSON in {path}: {exc}") from exc
    if not isinstance(value, dict):
        raise TokenError(f"{path} must contain a JSON object")
    return value, hashlib.sha256(raw).hexdigest()


def _validate_color_map(section: str, mapping: Any) -> list[str]:
    errors: list[str] = []
    if not isinstance(mapping, dict) or not mapping:
        return [f"{section} must be a non-empty object"]
    for key, value in mapping.items():
        if not isinstance(key, str) or not re.match(r"^[a-z][a-z0-9_]*$", key):
            errors.append(f"{section} key '{key}' must be snake_case")
        if not isinstance(value, str) or not HEX_COLOR_RE.match(value):
            errors.append(f"{section}.{key} must be a #RRGGBB hex string, got {value!r}")
    return errors


def validate_palette(palette: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    if palette.get("schema_version") != 1:
        errors.append("palette.json schema_version must be 1")
    style_id = palette.get("style_id")
    if not isinstance(style_id, str) or not STYLE_ID_RE.match(style_id):
        errors.append("palette.json style_id must be kebab-case")
    materials = palette.get("materials")
    errors.extend(_validate_color_map("materials", materials))
    if isinstance(materials, dict):
        for key in REQUIRED_MATERIALS:
            if key not in materials:
                errors.append(f"materials.{key} is required")
    surfaces = palette.get("surfaces")
    if surfaces is not None:
        errors.extend(_validate_color_map("surfaces", surfaces))
    factions = palette.get("factions")
    if not isinstance(factions, dict) or not factions:
        errors.append("factions must be a non-empty object")
    else:
        for faction in REQUIRED_FACTIONS:
            if faction not in factions:
                errors.append(f"factions.{faction} is required")
        for faction, shades in factions.items():
            block_errors = _validate_color_map(f"factions.{faction}", shades)
            errors.extend(block_errors)
            if isinstance(shades, dict):
                for shade in REQUIRED_FACTION_SHADES:
                    if shade not in shades:
                        errors.append(f"factions.{faction}.{shade} is required")
    semantic = palette.get("semantic")
    errors.extend(_validate_color_map("semantic", semantic))
    if isinstance(semantic, dict):
        for key in REQUIRED_SEMANTIC:
            if key not in semantic:
                errors.append(f"semantic.{key} is required")
    return errors


def _validate_number(value: Any, where: str) -> list[str]:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return [f"{where} must be a number, got {value!r}"]
    return []


def validate_typography(typography: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    if typography.get("schema_version") != 1:
        errors.append("typography.json schema_version must be 1")
    style_id = typography.get("style_id")
    if not isinstance(style_id, str) or not STYLE_ID_RE.match(style_id):
        errors.append("typography.json style_id must be kebab-case")
    if typography.get("license") != "OFL-1.1":
        errors.append("typography.json license must be OFL-1.1")
    families = typography.get("families")
    if not isinstance(families, dict):
        errors.append("families must be an object")
    else:
        for family_key in REQUIRED_FAMILIES:
            if family_key not in families:
                errors.append(f"families.{family_key} is required")
        for family_key, family in families.items():
            if not isinstance(family, dict):
                errors.append(f"families.{family_key} must be an object")
                continue
            for field in ("family", "role", "css_stack"):
                if not isinstance(family.get(field), str) or not family[field].strip():
                    errors.append(f"families.{family_key}.{field} must be a non-empty string")
            weights = family.get("weights")
            if not isinstance(weights, list) or len(weights) < 1:
                errors.append(f"families.{family_key}.weights must be a non-empty list")
                continue
            for index, entry in enumerate(weights):
                where = f"families.{family_key}.weights[{index}]"
                if not isinstance(entry, dict):
                    errors.append(f"{where} must be an object")
                    continue
                if not isinstance(entry.get("name"), str) or not entry["name"].strip():
                    errors.append(f"{where}.name must be a non-empty string")
                weight = entry.get("weight")
                if isinstance(weight, bool) or not isinstance(weight, int) or not (100 <= weight <= 900):
                    errors.append(f"{where}.weight must be an integer 100-900")
                if entry.get("style") not in ("normal", "italic"):
                    errors.append(f"{where}.style must be normal or italic")
                for field in ("file", "license_text_file"):
                    value = entry.get(field)
                    if not isinstance(value, str) or not value.startswith("assets/fonts/"):
                        errors.append(f"{where}.{field} must be a path under assets/fonts/")
    roles = typography.get("roles")
    if not isinstance(roles, dict):
        errors.append("roles must be an object")
    else:
        for role_name in REQUIRED_ROLES:
            if role_name not in roles:
                errors.append(f"roles.{role_name} is required")
        for role_name, role in roles.items():
            if not isinstance(role, dict):
                errors.append(f"roles.{role_name} must be an object")
                continue
            family_key = role.get("family")
            if family_key not in REQUIRED_FAMILIES:
                errors.append(f"roles.{role_name}.family references unknown family {family_key!r}")
            if "alternate_family" in role and role["alternate_family"] not in REQUIRED_FAMILIES:
                errors.append(f"roles.{role_name}.alternate_family references unknown family")
            for field in ("min_px", "line_height", "min_contrast_ratio"):
                if field in role and role[field] is not None:
                    errors.extend(_validate_number(role[field], f"roles.{role_name}.{field}"))
            sizes = role.get("sizes_px")
            if sizes is not None:
                if not isinstance(sizes, dict):
                    errors.append(f"roles.{role_name}.sizes_px must be an object")
                else:
                    for size_key, value in sizes.items():
                        errors.extend(_validate_number(value, f"roles.{role_name}.sizes_px.{size_key}"))
    minimums = typography.get("minimums")
    if not isinstance(minimums, dict):
        errors.append("minimums must be an object")
    else:
        for field in (
            "absolute_text_px",
            "rules_text_px",
            "rules_target_px",
            "rules_line_height",
            "contrast_ratio_primary",
            "contrast_ratio_secondary",
        ):
            if field not in minimums:
                errors.append(f"minimums.{field} is required")
            else:
                errors.extend(_validate_number(minimums[field], f"minimums.{field}"))
        if minimums.get("fallback_font_shipped") is not False:
            errors.append("minimums.fallback_font_shipped must be false")
    return errors


def _const_name(*parts: str) -> str:
    return "_".join(re.sub(r"[^A-Za-z0-9]+", "_", part).strip("_").upper() for part in parts)


def _gd_float(value: Any) -> str:
    text = f"{float(value):.4f}".rstrip("0")
    if text.endswith("."):
        text += "0"
    return text


def _css_number(value: Any) -> str:
    text = f"{float(value):.4f}".rstrip("0").rstrip(".")
    return text


def _palette_hex_lower(value: str) -> str:
    return value.lower()


def _gdoc_color(hex_color: str) -> str:
    return f'Color("{_palette_hex_lower(hex_color)}")'


def generate_gdscript(
    palette: dict[str, Any],
    typography: dict[str, Any],
    palette_sha: str,
    typography_sha: str,
) -> str:
    lines: list[str] = [
        "class_name UiTokens",
        "extends RefCounted",
        "## GENERATED FILE - DO NOT EDIT.",
        "## Source: data/visual/style/palette.json (sha256 %s)" % palette_sha,
        "## Source: data/visual/style/typography.json (sha256 %s)" % typography_sha,
        "## Regenerate: python tools/build_visual_tokens.py",
        "## Pure visual constants and lookups only; no rules, state, or scene dependencies.",
        "",
        'const STYLE_VERSION: String = "%s"' % palette["style_id"],
        "",
        "# Materials",
    ]
    for key, value in palette["materials"].items():
        lines.append(f"const MATERIAL_{_const_name(key)}: Color = {_gdoc_color(value)}")
    surfaces = palette.get("surfaces") or {}
    if surfaces:
        lines.extend(["", "# Surfaces"])
        for key, value in surfaces.items():
            lines.append(f"const SURFACE_{_const_name(key)}: Color = {_gdoc_color(value)}")
    lines.extend(["", "# Faction plates, arcane accents, and UI signal accents"])
    factions = palette["factions"]
    for faction in REQUIRED_FACTIONS:
        shades = factions[faction]
        for shade, value in shades.items():
            lines.append(
                f"const FACTION_{_const_name(faction)}_{_const_name(shade)}: Color = "
                f"{_gdoc_color(value)}"
            )
    for faction in factions:
        if faction in REQUIRED_FACTIONS:
            continue
        for shade, value in factions[faction].items():
            lines.append(
                f"const FACTION_{_const_name(faction)}_{_const_name(shade)}: Color = "
                f"{_gdoc_color(value)}"
            )
    lines.extend(["", "# Semantic tokens"])
    for key, value in palette["semantic"].items():
        lines.append(f"const SEMANTIC_{_const_name(key)}: Color = {_gdoc_color(value)}")
    lines.extend(["", "# Typography families"])
    for family_key, family in typography["families"].items():
        lines.append(f'const FONT_{_const_name(family_key)}: String = "{family["family"]}"')
    lines.extend(["", "# Font files (runtime res:// paths)"])
    for family_key, family in typography["families"].items():
        for weight in family["weights"]:
            const = _const_name("FONT", family_key, weight["name"], "FILE")
            lines.append(f'const {const}: String = "res://{weight["file"]}"')
    lines.extend(["", "# Typography role sizes"])
    for role_name, role in typography["roles"].items():
        sizes = role.get("sizes_px") or {}
        for size_key, value in sizes.items():
            const = _const_name("FONT_SIZE", role_name, size_key)
            lines.append(f"const {const}: float = {_gd_float(value)}")
        if role.get("min_px") is not None:
            const = _const_name("FONT_SIZE", role_name, "MIN")
            lines.append(f"const {const}: float = {_gd_float(role['min_px'])}")
    minimums = typography["minimums"]
    lines.extend(
        [
            "",
            "# Typography minimums",
            f"const MIN_TEXT_PX: float = {_gd_float(minimums['absolute_text_px'])}",
            f"const MIN_RULES_PX: float = {_gd_float(minimums['rules_text_px'])}",
            f"const RULES_TARGET_PX: float = {_gd_float(minimums['rules_target_px'])}",
            f"const RULES_LINE_HEIGHT: float = {_gd_float(minimums['rules_line_height'])}",
            f"const CONTRAST_PRIMARY: float = {_gd_float(minimums['contrast_ratio_primary'])}",
            f"const CONTRAST_SECONDARY: float = {_gd_float(minimums['contrast_ratio_secondary'])}",
            "",
            "# Faction shade lookup table",
            "const FACTION_COLOR_TABLE: Dictionary = {",
        ]
    )
    for faction in REQUIRED_FACTIONS + tuple(name for name in factions if name not in REQUIRED_FACTIONS):
        lines.append(f'\t"{faction}":')
        lines.append("\t{")
        shades = factions[faction]
        ordered_shades = [name for name in REQUIRED_FACTION_SHADES if name in shades]
        ordered_shades.extend(name for name in shades if name not in ordered_shades)
        for shade in ordered_shades:
            const = _const_name("FACTION", faction, shade)
            lines.append(f'\t\t"{shade}": {const},')
        lines.append("\t},")
    lines.extend(
        [
            "}",
            "",
            "",
            'static func faction_color(faction: String, shade: String = "ui") -> Color:',
            "\tvar shades: Dictionary = FACTION_COLOR_TABLE.get(faction, {})",
            "\tvar color: Color = shades.get(shade, MATERIAL_STEEL)",
            "\treturn color",
            "",
        ]
    )
    return "\n".join(lines)


def generate_css(
    palette: dict[str, Any],
    typography: dict[str, Any],
    palette_sha: str,
    typography_sha: str,
) -> str:
    lines: list[str] = [
        "/* GENERATED FILE - DO NOT EDIT.",
        f" * Source: data/visual/style/palette.json (sha256 {palette_sha})",
        f" * Source: data/visual/style/typography.json (sha256 {typography_sha})",
        " * Regenerate: python tools/build_visual_tokens.py",
        " */",
        ":root {",
        f'  --ic-style-version: "{palette["style_id"]}";',
        "",
        "  /* Materials */",
    ]
    for key, value in palette["materials"].items():
        lines.append(f"  --ic-material-{key.replace('_', '-')}: {value};")
    surfaces = palette.get("surfaces") or {}
    if surfaces:
        lines.extend(["", "  /* Surfaces */"])
        for key, value in surfaces.items():
            lines.append(f"  --ic-surface-{key.replace('_', '-')}: {value};")
    lines.extend(["", "  /* Faction plates, arcane accents, and UI signal accents */"])
    for faction, shades in palette["factions"].items():
        for shade, value in shades.items():
            lines.append(
                f"  --ic-faction-{faction.replace('_', '-')}-{shade.replace('_', '-')}: {value};"
            )
    lines.extend(["", "  /* Semantic tokens */"])
    for key, value in palette["semantic"].items():
        lines.append(f"  --ic-semantic-{key.replace('_', '-')}: {value};")
    lines.extend(["", "  /* Typography families */"])
    for family_key, family in typography["families"].items():
        css_name = family_key.replace("_", "-")
        lines.append(f"  --ic-font-{css_name}: {family['css_stack']};")
    lines.extend(["", "  /* Typography role sizes */"])
    for role_name, role in typography["roles"].items():
        css_role = role_name.replace("_", "-")
        sizes = role.get("sizes_px") or {}
        for size_key, value in sizes.items():
            css_size = size_key.replace("_", "-")
            lines.append(f"  --ic-font-size-{css_role}-{css_size}: {_css_number(value)}px;")
        if role.get("min_px") is not None:
            lines.append(f"  --ic-font-size-{css_role}-min: {_css_number(role['min_px'])}px;")
    minimums = typography["minimums"]
    lines.extend(
        [
            "",
            "  /* Typography minimums */",
            f"  --ic-min-text-px: {_css_number(minimums['absolute_text_px'])}px;",
            f"  --ic-min-rules-px: {_css_number(minimums['rules_text_px'])}px;",
            f"  --ic-rules-target-px: {_css_number(minimums['rules_target_px'])}px;",
            f"  --ic-rules-line-height: {_css_number(minimums['rules_line_height'])};",
            f"  --ic-contrast-primary: {_css_number(minimums['contrast_ratio_primary'])};",
            f"  --ic-contrast-secondary: {_css_number(minimums['contrast_ratio_secondary'])};",
            "}",
            "",
        ]
    )
    return "\n".join(lines)


def render_outputs(root: Path) -> dict[Path, str]:
    root = Path(root).resolve()
    palette, palette_sha = _load_json_with_digest(root / PALETTE_PATH)
    typography, typography_sha = _load_json_with_digest(root / TYPOGRAPHY_PATH)
    errors = validate_palette(palette) + validate_typography(typography)
    if palette.get("style_id") != typography.get("style_id"):
        errors.append("palette.json and typography.json must share the same style_id")
    if errors:
        raise TokenError("; ".join(errors))
    return {
        OUTPUT_GDSCRIPT: generate_gdscript(palette, typography, palette_sha, typography_sha),
        OUTPUT_CSS: generate_css(palette, typography, palette_sha, typography_sha),
    }


def build(root: Path) -> list[Path]:
    outputs = render_outputs(root)
    written: list[Path] = []
    for rel_path, text in outputs.items():
        target = Path(root).resolve() / rel_path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8", newline="\n")
        written.append(rel_path)
    return written


def check(root: Path) -> list[str]:
    root = Path(root).resolve()
    outputs = render_outputs(root)
    errors: list[str] = []
    for rel_path, expected in outputs.items():
        target = root / rel_path
        if not target.is_file():
            errors.append(f"{rel_path.as_posix()} is missing (run python tools/build_visual_tokens.py)")
            continue
        current = target.read_text(encoding="utf-8")
        if current != expected:
            errors.append(f"{rel_path.as_posix()} is out of date (run python tools/build_visual_tokens.py)")
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate or check visual token outputs.")
    parser.add_argument("--root", type=Path, default=REPO_ROOT)
    parser.add_argument("--check", action="store_true", help="Fail if generated token files differ.")
    args = parser.parse_args(argv)
    try:
        if args.check:
            errors = check(args.root)
            if errors:
                for error in errors:
                    print(f"ERROR: {error}", file=sys.stderr)
                return 1
            print("Visual tokens are up to date.")
            return 0
        written = build(args.root)
    except TokenError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    for rel_path in written:
        print(f"Wrote {rel_path.as_posix()}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
