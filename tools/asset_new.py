#!/usr/bin/env python3
"""Scaffold a visual asset descriptor and prompt/authoring brief.

Creates (unless --dry-run):
  * data/visual/source/<kind>/<id>.yaml
  * data/visual/prompts/<kind>/<id>.md

Content-bound kinds (card_art, leader_art, doctrine_art, token_art) require
--id to be a live content ID from data/generations/gen-01/manifest.json and
derive content metadata automatically. Non-content kinds use a free snake_case
asset ID. Legacy iteration-1 IDs and hidden/face-down reserved IDs are rejected.

Statuses: planned | pilot | approved | published | archived | placeholder.
New descriptors start with pending-U-01 provenance placeholders; only fill
provenance/review fields and mark approved/published after the art exists and
has been reviewed.

Usage:
    python tools/asset_new.py --kind card_art --id gov_u_tax_assessor
    python tools/asset_new.py --kind emblem --id charter_seal --faction neutral --status placeholder
    python tools/asset_new.py --kind card_art --id gov_u_tax_assessor --dry-run

Exit codes: 0 created/printed, 1 validation/duplicate error, 2 usage error.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path
from typing import Any

import visual_common as vc

PROMPT_BLOCK_RE = re.compile(
    r"<!--\s*block:([a-z0-9_]+)\s*-->\s*(.*?)\s*<!--\s*/block:\1\s*-->",
    re.DOTALL,
)
REQUIRED_BLOCKS = (
    "style_lock",
    "negative",
    "composition",
    "shell_policy",
    "faction_government",
    "faction_military",
    "faction_industry",
    "faction_commerce",
    "faction_underworld",
    "type_unit",
    "type_infrastructure",
    "type_directive",
    "type_operation",
    "type_leader",
    "type_doctrine",
    "type_token",
)
ILLUSTRATION_KINDS = ("card_art", "leader_art", "doctrine_art", "token_art")


class ScaffoldError(ValueError):
    """Raised when an asset scaffold request is invalid."""


def load_prompt_template_blocks(root: Path) -> dict[str, str]:
    path = Path(root).resolve() / vc.STYLE_DIR / "prompt-template.md"
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise ScaffoldError(f"could not read prompt template {path}: {exc}") from exc
    blocks = {match.group(1): match.group(2).strip() for match in PROMPT_BLOCK_RE.finditer(text)}
    missing = [name for name in REQUIRED_BLOCKS if name not in blocks or not blocks[name]]
    if missing:
        raise ScaffoldError(f"prompt template is missing blocks: {', '.join(missing)}")
    return blocks


def _default_brief(kind: str, asset_id: str, meta: dict[str, Any] | None) -> str:
    if meta is not None:
        return (
            f"Illustrate {meta['name']} as a {kind.replace('_', ' ')}: describe one concrete "
            "institutional action with a clear silhouette, faction materials, a readable role prop, "
            "and one arcane accent tied to a drawn source."
        )
    return (
        f"Author the {kind.replace('_', ' ')} asset '{asset_id}': describe its concrete form, "
        "materials, and role in the Charter Table visual system."
    )


def render_prompt_markdown(
    *,
    kind: str,
    asset_id: str,
    asset_slug: str,
    status: str,
    title: str,
    brief: str,
    blocks: dict[str, str],
    meta: dict[str, Any] | None,
    standee_class: str | None = None,
) -> str:
    lines: list[str] = [
        f"# {'Prompt' if kind in ILLUSTRATION_KINDS else 'Authoring Brief'} - {asset_id}",
        "",
        f"- Status: `{status}`",
        f"- Kind: `{kind}`",
        f"- Title: {title}",
        "- Style version: `black-plate-charter-v1`",
    ]
    if meta is not None:
        lines.extend(
            [
                f"- Content: `{meta.get('kind')}:{meta.get('id')}` ({meta.get('name')})",
                f"- Factions: {', '.join(meta.get('factions') or []) or 'neutral (/token)'}",
                f"- Card type: `{meta.get('type')}`; tier: `{meta.get('tier')}`; keywords: "
                f"{', '.join(meta.get('keywords') or []) or 'none'}",
            ]
        )
    if standee_class:
        lines.append(f"- Standee class: `{standee_class}`")
    lines.append("- Scaffolded by: `tools/asset_new.py` (fill subject and provenance before generation)")
    lines.append("")

    if kind not in ILLUSTRATION_KINDS:
        lines.extend(
            [
                "## Policy",
                blocks["shell_policy"],
                "",
                "## Brief",
                brief,
                "",
                "## Authoring notes",
                "- Shell/brand/non-illustration asset: original vector, procedural, authored or Blender-kitbash work only.",
                "- No generative AI finals (VD-05 split policy). No real-world flags, insignia, religious/ideological symbols or trademarks.",
                "- Record author, tool/version, licence and files/hashes in the descriptor and `data/visual/LICENSES.json`.",
                "- Keep authoring sources in ignored `art-source/`; commit only optimized derivatives plus descriptor/prompt/manifest.",
                "- Original project art stays `license: pending-U-01` until U-01 is resolved.",
                "",
            ]
        )
        return "\n".join(lines)

    assert meta is not None
    type_key = "type_leader" if kind == "leader_art" else "type_doctrine" if kind == "doctrine_art" else "type_token" if kind == "token_art" else f"type_{meta.get('type')}"
    factions = meta.get("factions") or []
    faction_key = f"faction_{factions[0]}" if factions else None
    if faction_key and faction_key not in blocks:
        raise ScaffoldError(f"prompt template has no block for faction '{factions[0]}'")
    if type_key not in blocks:
        raise ScaffoldError(f"prompt template has no block for type '{type_key}'")

    lines.extend(
        [
            "## Rendered prompt",
            "",
            "### Faction style block",
            blocks[faction_key] if faction_key else "Neutral civic token - no faction materials; warm vellum/steel palette.",
            "",
            "### Type template",
            blocks[type_key],
            "",
            "### Subject / brief",
            brief,
            "",
            "### Composition / crop / safe area",
            blocks["composition"],
            "",
            "### Global style lock",
            blocks["style_lock"],
            "",
            "### Negative prompt",
            blocks["negative"],
            "",
            "## Generation parameters to record",
            "- Tool / version:",
            "- Model / revision / hash:",
            "- Licence snapshot URL + date:",
            "- Seed / params:",
            "- References (rights cleared, no living artists/studios/franchises):",
            "- Human finish / Krita edits / reviewer:",
            f"- Master location: `art-source/{kind}/{asset_slug}/master.png` (not committed)",
            "- Alt text (required before approved):",
            "",
            "## Iteration notes",
            "- Candidate 1:",
            "- Candidate 2:",
            "- Candidate 3:",
            "- Candidate 4:",
            "",
        ]
    )
    return "\n".join(lines)


def build_scaffold(
    root: Path,
    *,
    kind: str,
    asset_id: str,
    status: str = "planned",
    title: str | None = None,
    brief: str | None = None,
    alt_text: str | None = None,
    faction: str | None = None,
    standee_class: str | None = None,
    focal: list[float] | None = None,
    index: dict[str, Any] | None = None,
) -> tuple[dict[str, Any], str]:
    root = Path(root).resolve()
    if kind not in vc.KINDS:
        raise ScaffoldError(f"unknown kind '{kind}' (choose from {', '.join(vc.KINDS)})")
    if status not in vc.STATUSES:
        raise ScaffoldError(f"unknown status '{status}' (choose from {', '.join(vc.STATUSES)})")
    if not vc.slug_ok(asset_id):
        raise ScaffoldError(f"id '{asset_id}' must be snake_case (2-64 chars, ^[a-z][a-z0-9_]*$)")
    guard = vc.id_guard_error(asset_id)
    if guard:
        raise ScaffoldError(guard)
    index = index or vc.load_content_index(root)
    budgets = vc.load_budgets(root)
    kcfg = budgets["kinds"][kind]
    content_kind = kcfg.get("content_kind")
    meta: dict[str, Any] | None = None
    requires_content = bool(kcfg.get("requires_content_id"))
    if requires_content:
        if not content_kind:
            raise ScaffoldError(f"kind '{kind}' has no configured content kind")
        meta = vc.content_meta_for_entry(index, str(content_kind), asset_id)
        if meta is None:
            legacy = vc.legacy_id_reason(asset_id)
            suffix = f" ({legacy})" if legacy else ""
            raise ScaffoldError(
                f"unknown content ID '{asset_id}' for content kind '{content_kind}'{suffix}; "
                "content-bound assets must use a live manifest ID"
            )
        if faction:
            raise ScaffoldError("--faction is derived from content for content-bound kinds; omit it")
    else:
        if faction is not None and faction not in (*vc.FACTIONS, "neutral"):
            raise ScaffoldError(f"unknown faction '{faction}'")
        if standee_class is not None and kind != "standee":
            raise ScaffoldError("--standee-class is only valid for --kind standee")
        if kind == "standee" and standee_class is not None and standee_class not in vc.STANDEE_CLASSES:
            raise ScaffoldError(f"unknown standee class '{standee_class}'")

    asset_slug = asset_id
    asset_key = vc.expected_asset_id(kind, asset_slug)
    source_rel = (vc.SOURCE_DIR / kind / f"{asset_slug}.yaml").as_posix()
    prompt_rel = vc.expected_prompt_path(kind, asset_slug)
    source_path = root / source_rel
    prompt_path = root / prompt_rel
    if source_path.exists():
        raise ScaffoldError(f"descriptor already exists: {source_rel}")
    if prompt_path.exists():
        raise ScaffoldError(f"prompt file already exists: {prompt_rel}")

    if meta is not None:
        resolved_title = title or str(meta["name"])
        resolved_faction = None
    else:
        resolved_title = title or asset_slug.replace("_", " ").title()
        resolved_faction = faction
    resolved_brief = brief or _default_brief(kind, asset_slug, meta)

    descriptor: dict[str, Any] = {
        "schema_version": vc.SCHEMA_VERSION,
        "asset_id": asset_key,
        "kind": kind,
        "id": asset_slug,
        "status": status,
        "title": resolved_title,
    }
    if requires_content:
        descriptor["content_id"] = asset_slug
    if resolved_faction is not None:
        descriptor["faction"] = resolved_faction
    if standee_class is not None:
        descriptor["standee_class"] = standee_class
    descriptor["style_version"] = vc.STYLE_VERSION
    if focal is not None:
        descriptor["focal"] = focal
    elif kind in ILLUSTRATION_KINDS or kind == "standee":
        descriptor["focal"] = [0.54, 0.58]
    descriptor["brief"] = resolved_brief
    if alt_text is not None:
        descriptor["alt_text"] = alt_text
    descriptor["prompt_file"] = prompt_rel
    descriptor["provenance"] = {
        "source_kind": "procedural" if status == "placeholder" else None,
        "license": vc.PROJECT_LICENSE_PENDING,
    }
    descriptor["review"] = {
        "approved_by": None,
        "approved_on": None,
        "batch": None,
    }
    descriptor["derivatives"] = []
    blocks = load_prompt_template_blocks(root)
    prompt_text = render_prompt_markdown(
        kind=kind,
        asset_id=asset_key,
        asset_slug=asset_slug,
        status=status,
        title=resolved_title,
        brief=resolved_brief,
        blocks=blocks,
        meta=meta,
        standee_class=standee_class,
    )
    return descriptor, prompt_text


def scaffold(
    root: Path,
    *,
    kind: str,
    asset_id: str,
    status: str = "planned",
    title: str | None = None,
    brief: str | None = None,
    alt_text: str | None = None,
    faction: str | None = None,
    standee_class: str | None = None,
    focal: list[float] | None = None,
    dry_run: bool = False,
) -> tuple[str, str, dict[str, Any], str]:
    root = Path(root).resolve()
    descriptor, prompt_text = build_scaffold(
        root,
        kind=kind,
        asset_id=asset_id,
        status=status,
        title=title,
        brief=brief,
        alt_text=alt_text,
        faction=faction,
        standee_class=standee_class,
        focal=focal,
    )
    source_rel = (vc.SOURCE_DIR / kind / f"{asset_id}.yaml").as_posix()
    prompt_rel = vc.expected_prompt_path(kind, asset_id)
    if not dry_run:
        source_path = root / source_rel
        prompt_path = root / prompt_rel
        source_path.parent.mkdir(parents=True, exist_ok=True)
        prompt_path.parent.mkdir(parents=True, exist_ok=True)
        yaml_text = vc.dump_yaml_text(descriptor).replace("\r\n", "\n")
        source_path.write_text(yaml_text, encoding="utf-8", newline="\n")
        prompt_path.write_text(prompt_text, encoding="utf-8", newline="\n")
    return source_rel, prompt_rel, descriptor, prompt_text


def _parse_focal(value: str) -> list[float]:
    parts = [part.strip() for part in value.split(",")]
    if len(parts) != 2:
        raise argparse.ArgumentTypeError("--focal must be two comma-separated numbers, e.g. 0.54,0.58")
    try:
        parsed = [float(parts[0]), float(parts[1])]
    except ValueError as exc:
        raise argparse.ArgumentTypeError("--focal values must be numbers") from exc
    if not all(0.0 <= item <= 1.0 for item in parsed):
        raise argparse.ArgumentTypeError("--focal values must be between 0 and 1")
    return parsed


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Scaffold a visual asset descriptor and prompt/brief.")
    parser.add_argument("--root", type=Path, default=vc.REPO_ROOT)
    parser.add_argument("--kind", required=True, choices=vc.KINDS)
    parser.add_argument("--id", dest="asset_id", default=None, help="Asset ID or content ID for content-bound kinds.")
    parser.add_argument("--content-id", dest="content_id", default=None, help="Alias for --id on content-bound kinds.")
    parser.add_argument("--status", choices=vc.STATUSES, default="planned")
    parser.add_argument("--title", default=None)
    parser.add_argument("--brief", default=None)
    parser.add_argument("--alt-text", default=None)
    parser.add_argument("--faction", choices=(*vc.FACTIONS, "neutral"), default=None)
    parser.add_argument("--standee-class", choices=vc.STANDEE_CLASSES, default=None)
    parser.add_argument("--focal", type=_parse_focal, default=None)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)
    asset_id = args.asset_id or args.content_id
    if not asset_id:
        parser.error("--id (or --content-id) is required")
    if args.asset_id and args.content_id and args.asset_id != args.content_id:
        parser.error("--id and --content-id must match when both are supplied")
    try:
        source_rel, prompt_rel, descriptor, _prompt_text = scaffold(
            args.root,
            kind=args.kind,
            asset_id=asset_id,
            status=args.status,
            title=args.title,
            brief=args.brief,
            alt_text=args.alt_text,
            faction=args.faction,
            standee_class=args.standee_class,
            focal=args.focal,
            dry_run=args.dry_run,
        )
    except (ScaffoldError, vc.VisualError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    if args.dry_run:
        sys.stdout.write(vc.dump_yaml_text(descriptor).replace("\r\n", "\n"))
        return 0
    print(f"Created {source_rel} and {prompt_rel} (id={descriptor['asset_id']}, status={descriptor['status']}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
