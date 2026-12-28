#!/usr/bin/env python3
"""Compile visual asset descriptors into the deterministic visual manifest.

Reads:
  * data/visual/source/<kind>/<id>.yaml  (one descriptor per asset)
  * data/visual/LICENSES.json
  * data/visual/budgets.json
  * data/generations/gen-01/manifest.json (live content snapshot)

Writes:
  * data/visual/visual-manifest.json

The compiler records file metadata (bytes, SHA-256, header-parsed dimensions)
for every derivative declared by a descriptor, embeds provenance and licence
information, derives content metadata for content-bound assets, and emits a
deterministic resolution/fallback chain per entry. No timestamps, no random
ordering, no network, no image decoding, no Pillow dependency.

Usage:
    python tools/asset_build.py
    python tools/asset_build.py --check
    python tools/asset_build.py --root path/to/repo --check

Exit codes: 0 ok, 1 validation/stale manifest error, 2 usage error.
"""

from __future__ import annotations

import argparse
import copy
import sys
from pathlib import Path
from typing import Any

import visual_common as vc


class AssetBuildError(ValueError):
    """Raised when descriptors or inputs cannot be compiled."""


ILLUSTRATION_KINDS = ("card_art", "leader_art", "doctrine_art", "token_art")


def _resolution_chain(kind: str, status: str) -> tuple[list[str], str]:
    if kind in ILLUSTRATION_KINDS:
        if status in vc.SHIPPABLE_STATUSES:
            return ["manifest_approved_runtime", "procedural_charter_plate_fallback"], "procedural_charter_plate"
        return ["procedural_charter_plate_fallback"], "procedural_charter_plate"
    if kind == "standee":
        return (
            [
                "hidden_face_down_skip",
                "explicit_model",
                "class_faction_default",
                "primitive_blockout",
                "2d_card_fallback",
            ],
            "2d_card",
        )
    if kind == "font":
        if status in vc.SHIPPABLE_STATUSES:
            return ["manifest_font_file", "fallback_font_warn_once"], "fallback_font_warn_once"
        return ["fallback_font_warn_once"], "fallback_font_warn_once"
    if status in vc.SHIPPABLE_STATUSES:
        return ["manifest_runtime", "procedural_fallback"], "procedural_fallback"
    return ["procedural_fallback"], "procedural_fallback"


def _resolution_for(kind: str, status: str, derivative_count: int) -> dict[str, Any]:
    chain, fallback = _resolution_chain(kind, status)
    available = status in vc.SHIPPABLE_STATUSES and derivative_count > 0
    return {"chain": chain, "fallback": fallback, "available": available}


def _normalize_review(desc: dict[str, Any]) -> dict[str, Any]:
    raw = desc.get("review") if isinstance(desc.get("review"), dict) else {}
    review: dict[str, Any] = {
        "approved_by": raw.get("approved_by"),
        "approved_on": raw.get("approved_on"),
        "batch": raw.get("batch"),
    }
    if raw.get("published_on") is not None:
        review["published_on"] = raw.get("published_on")
    return review


def _content_ids_for_descriptor(desc: dict[str, Any], content_kind: str | None) -> list[str]:
    kind = str(desc.get("kind"))
    if kind == "standee":
        return vc.standee_content_ids(desc)
    content_id = desc.get("content_id")
    if content_kind and isinstance(content_id, str):
        return [content_id]
    if content_kind:
        asset_id = desc.get("id")
        if isinstance(asset_id, str):
            return [asset_id]
    return []


def _build_entry(
    root: Path,
    desc: dict[str, Any],
    source_rel: str,
    index: dict[str, Any],
    budgets: dict[str, Any],
) -> dict[str, Any]:
    kind = str(desc["kind"])
    asset_slug = str(desc["id"])
    asset_id = str(desc["asset_id"])
    status = str(desc["status"])
    kcfg = budgets["kinds"][kind]
    content_kind = kcfg.get("content_kind")
    content_id_value = desc.get("content_id")
    content_ids = _content_ids_for_descriptor(desc, content_kind)
    content_block: dict[str, Any] | None = None
    if kind in ILLUSTRATION_KINDS:
        content_block = vc.build_content_block(index, str(content_kind), str(content_id_value))
    elif kind == "standee" and len(content_ids) == 1:
        for ck in ("card", "leader", "token"):
            if vc.content_meta_for_entry(index, ck, content_ids[0]) is not None:
                content_block = vc.build_content_block(index, ck, content_ids[0])
                break
    entry_content_id = content_id_value if isinstance(content_id_value, str) else None

    derivatives: list[dict[str, Any]] = []
    raw_derivatives = desc.get("derivatives") if isinstance(desc.get("derivatives"), list) else []
    for raw in raw_derivatives:
        if not isinstance(raw, dict):
            continue
        rel_path = str(raw.get("path", ""))
        target, path_error = vc.resolve_manifest_path(root, rel_path)
        if path_error or target is None:
            raise AssetBuildError(f"{source_rel}: {path_error}")
        if not target.is_file():
            raise AssetBuildError(f"{source_rel}: derivative file missing: {rel_path}")
        fmt = vc.path_format(rel_path)
        meta, meta_error = vc.inspect_file_metadata(target, fmt)
        if meta_error or meta is None:
            raise AssetBuildError(f"{source_rel}: {rel_path}: {meta_error or 'unreadable file'}")
        derivatives.append(
            {
                "role": str(raw.get("role", "")),
                "path": rel_path,
                "format": meta["format"],
                "width": meta["width"],
                "height": meta["height"],
                "bytes": meta["bytes"],
                "sha256": meta["sha256"],
            }
        )
    derivatives.sort(key=lambda item: (item["role"], item["path"]))

    title = desc.get("title")
    if not isinstance(title, str) or not title.strip():
        if content_block is not None:
            title = content_block["name"]
        else:
            title = None
    alt_raw = desc.get("alt_text")
    alt_text = alt_raw if isinstance(alt_raw, str) and alt_raw.strip() else None
    focal = desc.get("focal")
    if focal is None and (kind in ILLUSTRATION_KINDS or kind == "standee"):
        focal = [0.54, 0.58]
    prompt_file = desc.get("prompt_file") if isinstance(desc.get("prompt_file"), str) else None
    provenance = copy.deepcopy(desc.get("provenance")) if isinstance(desc.get("provenance"), dict) else None
    return {
        "asset_id": asset_id,
        "kind": kind,
        "id": asset_slug,
        "status": status,
        "title": title,
        "content_id": entry_content_id,
        "content_ids": content_ids,
        "standee_class": desc.get("standee_class") if isinstance(desc.get("standee_class"), str) else None,
        "content": content_block,
        "focal": focal,
        "alt_text": alt_text,
        "prompt_file": prompt_file,
        "source_file": source_rel,
        "provenance": provenance,
        "review": _normalize_review(desc),
        "derivatives": derivatives,
        "resolution": _resolution_for(kind, status, len(derivatives)),
    }


def compile_manifest(root: Path) -> dict[str, Any]:
    root = Path(root).resolve()
    index = vc.load_content_index(root)
    budgets_path = root / vc.BUDGETS_PATH
    licenses_path = root / vc.LICENSES_PATH
    if not budgets_path.is_file():
        raise AssetBuildError(f"missing {vc.BUDGETS_PATH.as_posix()}")
    if not licenses_path.is_file():
        raise AssetBuildError(f"missing {vc.LICENSES_PATH.as_posix()}")
    budgets = vc.load_json_file(budgets_path)
    ledger = vc.load_json_file(licenses_path)
    config_errors = vc.validate_budgets_data(budgets)
    config_errors.extend(vc.validate_licenses_data(ledger, root))
    if config_errors:
        raise AssetBuildError("\n".join(config_errors))
    palette_path = root / vc.STYLE_DIR / "palette.json"
    style_version = str(vc.load_json_file(palette_path).get("style_id", vc.STYLE_VERSION))

    errors: list[str] = []
    seen_asset_ids: dict[str, str] = {}
    seen_content_keys: dict[tuple[str, str], str] = {}
    seen_derivative_paths: dict[str, str] = {}
    entries: list[dict[str, Any]] = []
    for path in vc.descriptor_paths(root):
        source_rel = vc.source_rel_for(root, path)
        try:
            desc = vc.load_yaml_file(path)
        except vc.VisualYamlError as exc:
            errors.append(f"{source_rel}: {exc}")
            continue
        desc_errors = vc.validate_descriptor(
            root, desc, index=index, budgets=budgets, ledger=ledger, source_path=path
        )
        if desc_errors:
            errors.extend(desc_errors)
            continue
        assert isinstance(desc, dict)
        asset_id = str(desc["asset_id"])
        if asset_id in seen_asset_ids:
            errors.append(f"{source_rel}: duplicate asset_id '{asset_id}' (also {seen_asset_ids[asset_id]})")
            continue
        seen_asset_ids[asset_id] = source_rel
        kcfg = budgets["kinds"][str(desc["kind"])]
        content_kind = kcfg.get("content_kind")
        content_ids = _content_ids_for_descriptor(desc, content_kind)
        if desc["kind"] in ILLUSTRATION_KINDS and content_kind:
            cid = str(desc.get("content_id"))
            key = (str(content_kind), cid)
            if key in seen_content_keys:
                errors.append(
                    f"{source_rel}: duplicate content mapping {content_kind}:{cid} "
                    f"(already mapped by {seen_content_keys[key]})"
                )
                continue
            seen_content_keys[key] = source_rel
        if desc["kind"] == "standee":
            for cid in content_ids:
                for ck in ("card", "leader", "token"):
                    if vc.content_meta_for_entry(index, ck, cid) is None:
                        continue
                    key = (ck, cid)
                    if key in seen_content_keys:
                        errors.append(
                            f"{source_rel}: duplicate standee mapping {ck}:{cid} "
                            f"(already mapped by {seen_content_keys[key]})"
                        )
                    else:
                        seen_content_keys[key] = source_rel
        for derivative in desc.get("derivatives") or []:
            if isinstance(derivative, dict) and isinstance(derivative.get("path"), str):
                rel = derivative["path"]
                if rel in seen_derivative_paths:
                    errors.append(
                        f"{source_rel}: derivative path '{rel}' already used by {seen_derivative_paths[rel]}"
                    )
                seen_derivative_paths[rel] = source_rel
        if errors:
            continue
        try:
            entries.append(_build_entry(root, desc, source_rel, index, budgets))
        except AssetBuildError as exc:
            errors.append(str(exc))
    if errors:
        raise AssetBuildError("\n".join(errors))

    entries.sort(key=lambda item: item["asset_id"])
    by_kind: dict[str, int] = {}
    by_status: dict[str, int] = {}
    for entry in entries:
        by_kind[entry["kind"]] = by_kind.get(entry["kind"], 0) + 1
        by_status[entry["status"]] = by_status.get(entry["status"], 0) + 1
    resolution_defaults = {
        kind: {
            "chain": _resolution_chain(kind, "approved")[0],
            "fallback": _resolution_chain(kind, "approved")[1],
        }
        for kind in vc.KINDS
    }
    licenses_items = sorted(
        copy.deepcopy(ledger.get("items") or []),
        key=lambda item: str(item.get("asset_id", "")),
    )
    return {
        "schema_version": 1,
        "generator": "asset_build",
        "generator_version": 1,
        "style_version": style_version,
        "presentation_contract": {
            "hidden_face_down": vc.HIDDEN_POLICY,
            "content_lookup": vc.CONTENT_LOOKUP_POLICY,
            "missing_art_fallback": vc.MISSING_ART_FALLBACK,
        },
        "content": {
            "generation": index["generation"],
            "source": index["source"],
            "content_hash": index["content_hash"],
            "content_fingerprint": index["content_fingerprint"],
            "snapshot_sha256": index["snapshot_sha256"],
            "counts": index["counts"],
        },
        "budgets_sha256": vc.sha256_file(budgets_path),
        "licenses_sha256": vc.sha256_file(licenses_path),
        "licenses": licenses_items,
        "resolution_defaults": resolution_defaults,
        "counts": {
            "total": len(entries),
            "by_kind": dict(sorted(by_kind.items())),
            "by_status": dict(sorted(by_status.items())),
        },
        "entries": entries,
    }


def render_manifest_text(root: Path) -> str:
    return vc.dumps_canonical(compile_manifest(root))


def build(root: Path) -> Path:
    root = Path(root).resolve()
    text = render_manifest_text(root)
    target = root / vc.MANIFEST_PATH
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8", newline="\n")
    return target


def check(root: Path) -> list[str]:
    root = Path(root).resolve()
    try:
        expected = render_manifest_text(root)
    except (AssetBuildError, vc.VisualError) as exc:
        return [str(exc)]
    target = root / vc.MANIFEST_PATH
    if not target.is_file():
        return [f"{vc.MANIFEST_PATH.as_posix()} is missing (run python tools/asset_build.py)"]
    current = target.read_text(encoding="utf-8")
    if current != expected:
        return [
            f"{vc.MANIFEST_PATH.as_posix()} is out of date or tampered "
            "(run python tools/asset_build.py)"
        ]
    return []


def render_derivatives(*_args: Any, **_kwargs: Any) -> None:
    """Phase 2 hook for master -> WebP derivative export (Pillow/libwebp).

    Phase 0 intentionally ships no image processing dependency: descriptors and
    present derivatives are compiled and verified using stdlib header parsing.
    """
    raise vc.VisualError(
        "Derivative rendering is a Phase 2 hook; Phase 0 only compiles descriptors "
        "and verifies present derivative files."
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Compile or check data/visual/visual-manifest.json.")
    parser.add_argument("--root", type=Path, default=vc.REPO_ROOT)
    parser.add_argument("--check", action="store_true", help="Fail if the manifest is stale or tampered.")
    args = parser.parse_args(argv)
    root = args.root.resolve()
    try:
        if args.check:
            errors = check(root)
            if errors:
                for error in errors:
                    print(f"ERROR: {error}", file=sys.stderr)
                return 1
            manifest = vc.load_json_file(root / vc.MANIFEST_PATH)
            counts = manifest.get("counts", {})
            print(
                f"Visual manifest is up to date: {counts.get('total', 0)} entries "
                f"({counts.get('by_status', {})})."
            )
            return 0
        target = build(root)
        manifest = vc.load_json_file(target)
    except (AssetBuildError, vc.VisualError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    counts = manifest.get("counts", {})
    print(
        f"Wrote {vc.MANIFEST_PATH.as_posix()}: {counts.get('total', 0)} entries "
        f"({counts.get('by_status', {})})."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
