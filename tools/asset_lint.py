#!/usr/bin/env python3
"""Lint the compiled visual manifest, assets, provenance, licences and budgets.

Validates:
  * manifest schema + deterministic freshness (--check compares against compiler)
  * descriptor/manifest ID guards (legacy IDs, hidden/face-down reserved IDs)
  * content snapshots and content-bound asset metadata
  * derivative files exist with matching bytes/SHA-256/format/dimensions
  * per-file hard caps, per-class caps, repo/site budgets, fonts sub-budgets
  * provenance/licence/review requirements per status and source kind
  * LICENSES.json schema, allowlist and file hashes

Usage:
    python tools/asset_lint.py --check --stats
    python tools/asset_lint.py --root path/to/repo --check --stats

Exit codes: 0 ok, 1 lint errors, 2 usage error.
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import asset_build
import visual_common as vc

ILLUSTRATION_KINDS = ("card_art", "leader_art", "doctrine_art", "token_art")


@dataclass
class LintResult:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)
    stats: dict[str, Any] = field(default_factory=dict)

    @property
    def ok(self) -> bool:
        return not self.errors


def _check_entry_provenance(
    root: Path,
    entry: dict[str, Any],
    kcfg: dict[str, Any],
    ledger: dict[str, Any],
    errors: list[str],
) -> None:
    label = f"{entry.get('asset_id', '<unknown>')}"
    status = str(entry.get("status", ""))
    derivatives = entry.get("derivatives") or []
    materialized = status in vc.MATERIALIZED_STATUSES or bool(derivatives)
    prov = entry.get("provenance") if isinstance(entry.get("provenance"), dict) else {}
    source_kind = prov.get("source_kind")
    license_value = prov.get("license")
    if materialized:
        if source_kind not in vc.SOURCE_KINDS:
            errors.append(f"{label}: status '{status}' requires provenance.source_kind")
        if not isinstance(license_value, str) or not license_value:
            errors.append(f"{label}: status '{status}' requires provenance.license")
        elif not vc.license_allowed(license_value, ledger):
            errors.append(f"{label}: license '{license_value}' is not allowlisted")
    elif isinstance(license_value, str) and license_value and not vc.license_allowed(license_value, ledger):
        errors.append(f"{label}: license '{license_value}' is not allowlisted")

    if source_kind in ("ai_assisted", "hybrid") and not kcfg.get("generative_ai_allowed", False):
        errors.append(f"{label}: AI-assisted finals are not allowed for kind '{entry.get('kind')}'")
    if source_kind in ("cc0", "cc_by", "ofl", "third_party"):
        item_id = prov.get("license_item_id")
        if not isinstance(item_id, str) or item_id not in vc.ledger_items_by_id(ledger):
            errors.append(f"{label}: license_item_id '{item_id}' not found in LICENSES.json")
    prompt_file = entry.get("prompt_file")
    if isinstance(prompt_file, str):
        target, error = vc.resolve_manifest_path(root, prompt_file)
        if error:
            errors.append(f"{label}: prompt_file: {error}")
        elif target is None or not target.is_file():
            errors.append(f"{label}: prompt_file does not exist: {prompt_file}")
    review = entry.get("review") if isinstance(entry.get("review"), dict) else {}
    if status in vc.SHIPPABLE_STATUSES:
        if kcfg.get("alt_text_required", False):
            alt_text = entry.get("alt_text")
            if not isinstance(alt_text, str) or not alt_text.strip():
                errors.append(f"{label}: status '{status}' requires non-empty alt_text")
        if not isinstance(review.get("approved_by"), str) or not str(review.get("approved_by", "")).strip():
            errors.append(f"{label}: status '{status}' requires review.approved_by")
        approved_on = review.get("approved_on")
        if not isinstance(approved_on, str) or not vc.DATE_RE.match(approved_on):
            errors.append(f"{label}: status '{status}' requires review.approved_on (YYYY-MM-DD)")
        if not isinstance(review.get("batch"), str) or not str(review.get("batch", "")).strip():
            errors.append(f"{label}: status '{status}' requires review.batch")
        if source_kind in ("ai_assisted", "hybrid"):
            for field_name in (
                "tool",
                "tool_version",
                "model",
                "model_revision",
                "model_license_snapshot_url",
                "terms_snapshot",
                "human_edits",
                "license",
            ):
                if not isinstance(prov.get(field_name), str) or not str(prov.get(field_name, "")).strip():
                    errors.append(f"{label}: {source_kind} provenance requires '{field_name}'")
            if "seed" not in prov:
                errors.append(f"{label}: {source_kind} provenance requires 'seed' (nullable)")
            if not isinstance(prov.get("params"), dict):
                errors.append(f"{label}: {source_kind} provenance requires 'params' object")
            if not isinstance(prov.get("references"), list):
                errors.append(f"{label}: {source_kind} provenance requires 'references' list")
            if not isinstance(prompt_file, str) or not prompt_file:
                errors.append(f"{label}: {source_kind} provenance requires prompt_file")
            else:
                target, error = vc.resolve_manifest_path(root, prompt_file)
                if not error and target is not None and target.is_file():
                    text = target.read_text(encoding="utf-8")
                    if "STYLE LOCK" not in text or "NEGATIVE" not in text:
                        errors.append(f"{label}: illustration prompt file must contain STYLE LOCK and NEGATIVE")
            master = prov.get("master_location")
            if not isinstance(master, str) or not master.startswith("art-source/"):
                errors.append(f"{label}: {source_kind} provenance requires master_location under art-source/")
        if source_kind == "cc_by":
            if prov.get("license") not in ("CC-BY-3.0", "CC-BY-4.0"):
                errors.append(f"{label}: cc_by asset must use CC-BY-3.0 or CC-BY-4.0")
            if not isinstance(prov.get("attribution"), str) or not str(prov.get("attribution", "")).strip():
                errors.append(f"{label}: cc_by asset requires provenance.attribution")
        if source_kind == "ofl" and prov.get("license") != "OFL-1.1":
            errors.append(f"{label}: ofl asset must use license OFL-1.1")
        if source_kind in ("cc0", "cc_by", "third_party") and source_kind != "cc0":
            if not isinstance(prov.get("attribution"), str) or not str(prov.get("attribution", "")).strip():
                errors.append(f"{label}: {source_kind} asset requires provenance.attribution")


def _check_derivative(
    root: Path,
    entry: dict[str, Any],
    derivative: dict[str, Any],
    rule: dict[str, Any],
    budgets: dict[str, Any],
    errors: list[str],
) -> dict[str, Any] | None:
    label = f"{entry.get('asset_id')}: derivative {derivative.get('path')}"
    kind = str(entry.get("kind"))
    role = str(derivative.get("role", ""))
    rel_path = derivative.get("path")
    if not isinstance(rel_path, str):
        errors.append(f"{label}: missing path")
        return None
    allowed_prefixes = rule.get("allowed_prefixes") or []
    if allowed_prefixes and not any(rel_path.startswith(prefix) for prefix in allowed_prefixes):
        errors.append(f"{label}: path must start with one of {allowed_prefixes}")
    target, path_error = vc.resolve_manifest_path(root, rel_path)
    if path_error or target is None:
        errors.append(f"{label}: {path_error}")
        return None
    if not target.is_file():
        errors.append(f"{label}: file does not exist")
        return None
    fmt = vc.path_format(rel_path)
    formats = rule.get("formats") or []
    if formats and fmt not in formats:
        errors.append(f"{label}: format '{fmt}' not in allowed formats {formats}")
        return None
    if derivative.get("format") != fmt:
        errors.append(
            f"{label}: manifest format '{derivative.get('format')}' does not match file extension '{fmt}'"
        )
    meta, meta_error = vc.inspect_file_metadata(target, fmt)
    if meta_error or meta is None:
        errors.append(f"{label}: {meta_error or 'unreadable file'}")
        return None
    for field_name in ("bytes", "sha256"):
        if derivative.get(field_name) != meta[field_name]:
            errors.append(
                f"{label}: manifest {field_name} mismatch (manifest {derivative.get(field_name)}, "
                f"actual {meta[field_name]})"
            )
    for field_name in ("width", "height"):
        if derivative.get(field_name) != meta[field_name]:
            errors.append(
                f"{label}: manifest {field_name} mismatch (manifest {derivative.get(field_name)}, "
                f"actual {meta[field_name]})"
            )
    if rule.get("width") is not None and meta["width"] != rule["width"]:
        errors.append(f"{label}: expected width {rule['width']} for role '{role}', got {meta['width']}")
    if rule.get("height") is not None and meta["height"] != rule["height"]:
        errors.append(f"{label}: expected height {rule['height']} for role '{role}', got {meta['height']}")
    hard_cap = rule.get("hard_cap_bytes")
    if kind == "standee":
        class_caps = budgets.get("standee_file_caps_bytes") or {}
        standee_class = entry.get("standee_class")
        if isinstance(standee_class, str) and standee_class in class_caps:
            hard_cap = class_caps[standee_class]
        elif not standee_class:
            errors.append(f"{label}: standee entry requires standee_class")
    if isinstance(hard_cap, int) and meta["bytes"] > hard_cap:
        errors.append(f"{label}: {meta['bytes']} bytes exceeds hard cap {hard_cap} bytes")
    return {
        "asset_id": entry.get("asset_id"),
        "kind": kind,
        "role": role,
        "path": rel_path,
        "bytes": meta["bytes"],
        "rule": rule,
    }


def _content_segment_stats(
    index: dict[str, Any],
    manifest: dict[str, Any],
) -> dict[str, Any]:
    coverage: dict[str, Any] = {}
    entries = manifest.get("entries") if isinstance(manifest.get("entries"), list) else []
    for kind in ILLUSTRATION_KINDS:
        content_kind = {
            "card_art": "card",
            "leader_art": "leader",
            "doctrine_art": "doctrine",
            "token_art": "token",
        }[kind]
        total = len(index["by_kind"].get(content_kind, {}))
        relevant = [entry for entry in entries if entry.get("kind") == kind]
        mapped = len(relevant)
        approved = len([entry for entry in relevant if entry.get("status") in vc.SHIPPABLE_STATUSES])
        coverage[kind] = {
            "content_kind": content_kind,
            "total": total,
            "mapped": mapped,
            "approved": approved,
            "missing_descriptors": max(total - mapped, 0),
        }
    return coverage


def lint(root: Path, *, check_drift: bool = True) -> LintResult:
    root = Path(root).resolve()
    result = LintResult()
    errors = result.errors
    warnings = result.warnings

    budgets = vc.load_budgets(root)
    for error in vc.validate_budgets_data(budgets):
        errors.append(error)
    ledger = vc.load_licenses(root)
    for error in vc.validate_licenses_data(ledger, root):
        errors.append(error)
    index = vc.load_content_index(root)

    manifest_path = root / vc.MANIFEST_PATH
    if not manifest_path.is_file():
        errors.append(f"{vc.MANIFEST_PATH.as_posix()} is missing (run python tools/asset_build.py)")
        result.stats = {"entries": 0}
        return result
    try:
        manifest = vc.load_json_file(manifest_path)
    except vc.VisualError as exc:
        errors.append(str(exc))
        return result

    for error in vc.validate_json_schema(root, vc.MANIFEST_SCHEMA_PATH, manifest, prefix="visual-manifest.json"):
        errors.append(error)

    if check_drift:
        for error in asset_build.check(root):
            if error not in errors:
                errors.append(error)
    else:
        # Even without full drift checking, stale descriptors/snapshots are lint errors.
        compiled_paths = {
            vc.source_rel_for(root, path) for path in vc.descriptor_paths(root)
        }
        manifest_sources = {
            str(entry.get("source_file"))
            for entry in (manifest.get("entries") or [])
            if isinstance(entry, dict)
        }
        for missing in sorted(compiled_paths - manifest_sources):
            errors.append(f"descriptor not in manifest: {missing} (run python tools/asset_build.py)")
        for extra in sorted(manifest_sources - compiled_paths):
            errors.append(f"manifest references missing descriptor: {extra}")

    if manifest.get("budgets_sha256") != vc.sha256_file(root / vc.BUDGETS_PATH):
        errors.append("visual-manifest.json budgets_sha256 does not match data/visual/budgets.json")
    if manifest.get("licenses_sha256") != vc.sha256_file(root / vc.LICENSES_PATH):
        errors.append("visual-manifest.json licenses_sha256 does not match data/visual/LICENSES.json")
    content_block = manifest.get("content") if isinstance(manifest.get("content"), dict) else {}
    if content_block.get("snapshot_sha256") != index["snapshot_sha256"]:
        errors.append("visual-manifest.json content snapshot is stale (run python tools/asset_build.py)")
    if content_block.get("generation") != index["generation"]:
        errors.append("visual-manifest.json content generation does not match live content manifest")
    contract = manifest.get("presentation_contract") if isinstance(manifest.get("presentation_contract"), dict) else {}
    if contract.get("hidden_face_down") != vc.HIDDEN_POLICY:
        errors.append("visual-manifest.json is missing the hidden/face-down resolution contract")
    if contract.get("content_lookup") != vc.CONTENT_LOOKUP_POLICY:
        errors.append("visual-manifest.json content lookup contract must be content-ID based")
    if contract.get("missing_art_fallback") != vc.MISSING_ART_FALLBACK:
        errors.append("visual-manifest.json missing-art fallback contract mismatch")

    kinds_cfg = budgets.get("kinds") if isinstance(budgets.get("kinds"), dict) else {}
    entries = manifest.get("entries") if isinstance(manifest.get("entries"), list) else []
    seen_asset_ids: dict[str, str] = {}
    seen_content_keys: dict[tuple[str, str], str] = {}
    seen_paths: dict[str, str] = {}
    derivative_records: list[dict[str, Any]] = []
    image_files_checked = 0
    seen_status: dict[str, int] = {}
    seen_kind: dict[str, int] = {}

    for entry in entries:
        if not isinstance(entry, dict):
            errors.append("manifest entry must be an object")
            continue
        asset_id = str(entry.get("asset_id", "<missing>"))
        kind = str(entry.get("kind", ""))
        asset_slug = str(entry.get("id", ""))
        status = str(entry.get("status", ""))
        if asset_id in seen_asset_ids:
            errors.append(f"duplicate asset_id in manifest: '{asset_id}'")
        seen_asset_ids[asset_id] = str(entry.get("source_file", ""))
        if kind not in vc.KINDS:
            errors.append(f"{asset_id}: unknown kind '{kind}'")
            continue
        if status not in vc.STATUSES:
            errors.append(f"{asset_id}: unknown status '{status}'")
        if asset_id != vc.expected_asset_id(kind, asset_slug):
            errors.append(f"{asset_id}: asset_id must equal '{vc.expected_asset_id(kind, asset_slug)}'")
        guard = vc.id_guard_error(asset_slug, "id")
        if guard:
            errors.append(f"{asset_id}: {guard}")
        content_id = entry.get("content_id")
        if isinstance(content_id, str):
            guard = vc.id_guard_error(content_id, "content_id")
            if guard:
                errors.append(f"{asset_id}: {guard}")
        raw_content_ids = entry.get("content_ids")
        if isinstance(raw_content_ids, list):
            for cid in raw_content_ids:
                if isinstance(cid, str):
                    guard = vc.id_guard_error(cid, "content_ids")
                    if guard:
                        errors.append(f"{asset_id}: {guard}")
        seen_status[status] = seen_status.get(status, 0) + 1
        seen_kind[kind] = seen_kind.get(kind, 0) + 1
        source_file = entry.get("source_file")
        if isinstance(source_file, str):
            if not (root / source_file).is_file():
                errors.append(f"{asset_id}: source descriptor missing: {source_file}")
        kcfg = kinds_cfg.get(kind)
        if not isinstance(kcfg, dict):
            errors.append(f"{asset_id}: budgets.json has no kind configuration for '{kind}'")
            continue
        rules = kcfg.get("derivative_rules", {})

        # Content binding checks.
        if kind in ILLUSTRATION_KINDS:
            content_kind = kcfg.get("content_kind")
            if not isinstance(content_id, str) or content_id != asset_slug:
                errors.append(f"{asset_id}: content-bound entry requires content_id equal to id")
            else:
                if content_kind and vc.content_meta_for_entry(index, str(content_kind), content_id) is None:
                    errors.append(f"{asset_id}: unknown content_id '{content_id}' (stale descriptor)")
                elif content_kind:
                    expected_content = vc.build_content_block(index, str(content_kind), content_id)
                    if entry.get("content") != expected_content:
                        errors.append(f"{asset_id}: content metadata is stale or does not match live content")
                    key = (str(content_kind), content_id)
                    if key in seen_content_keys:
                        errors.append(f"{asset_id}: duplicate content mapping {key}")
                    seen_content_keys[key] = asset_id
            if raw_content_ids != [content_id]:
                errors.append(f"{asset_id}: content_ids must match [content_id] for illustration kinds")
        elif kind == "standee":
            mapped_ids = raw_content_ids if isinstance(raw_content_ids, list) else []
            for cid in mapped_ids:
                found_kind = None
                for ck in ("card", "leader", "token"):
                    if vc.content_meta_for_entry(index, ck, cid) is not None:
                        found_kind = ck
                        break
                if found_kind is None:
                    errors.append(f"{asset_id}: standee content id '{cid}' is not in the live manifest")
                    continue
                key = (found_kind, cid)
                if key in seen_content_keys:
                    errors.append(f"{asset_id}: duplicate standee content mapping {key}")
                seen_content_keys[key] = asset_id
            if status in vc.SHIPPABLE_STATUSES and not entry.get("standee_class"):
                errors.append(f"{asset_id}: approved/published standee requires standee_class")
        else:
            if content_id is not None:
                errors.append(f"{asset_id}: content_id is only valid for content-bound kinds")
            if raw_content_ids not in (None, []):
                errors.append(f"{asset_id}: content_ids is only valid for standee descriptors")

        _check_entry_provenance(root, entry, kcfg, ledger, errors)

        # Resolution chain consistency.
        resolution = entry.get("resolution") if isinstance(entry.get("resolution"), dict) else {}
        derivatives = entry.get("derivatives") if isinstance(entry.get("derivatives"), list) else []
        expected_available = status in vc.SHIPPABLE_STATUSES and bool(derivatives)
        if resolution.get("available") is not expected_available:
            errors.append(f"{asset_id}: resolution.available must be {expected_available}")
        if not isinstance(resolution.get("chain"), list) or not resolution.get("chain"):
            errors.append(f"{asset_id}: resolution.chain must be a non-empty list")
        if not isinstance(resolution.get("fallback"), str) or not resolution.get("fallback"):
            errors.append(f"{asset_id}: resolution.fallback must be non-empty")

        # Derivative checks.
        declared_roles = {str(d.get("role")) for d in derivatives if isinstance(d, dict)}
        for role, rule in rules.items():
            if status in (rule.get("required_for") or []) and role not in declared_roles:
                errors.append(f"{asset_id}: status '{status}' requires derivative role '{role}'")
        for derivative in derivatives:
            if not isinstance(derivative, dict):
                continue
            role = str(derivative.get("role", ""))
            if role not in rules:
                errors.append(f"{asset_id}: derivative role '{role}' is not valid for kind '{kind}'")
                continue
            rel = derivative.get("path")
            if isinstance(rel, str):
                if rel in seen_paths:
                    errors.append(f"{asset_id}: derivative path '{rel}' already used by {seen_paths[rel]}")
                seen_paths[rel] = asset_id
            info = _check_derivative(root, entry, derivative, rules[role], budgets, errors)
            if info is not None:
                derivative_records.append(info)
                if vc.path_format(str(info.get("path", ""))) in vc.RASTER_FORMATS:
                    image_files_checked += 1

    # Budget aggregates.
    classes = budgets.get("budget_classes", {})
    class_totals: dict[str, int] = {}
    kind_totals: dict[str, int] = {}
    role_totals: dict[tuple[str, str], list[int]] = {}
    standee_models = 0
    for record in derivative_records:
        rule = record["rule"]
        budget_class = str(rule.get("budget_class", ""))
        class_totals[budget_class] = class_totals.get(budget_class, 0) + int(record["bytes"])
        kind_totals[record["kind"]] = kind_totals.get(record["kind"], 0) + int(record["bytes"])
        if budget_class == "standees":
            standee_models += 1
        avg_cap = rule.get("avg_cap_bytes")
        if isinstance(avg_cap, int):
            key = (record["kind"], record["role"])
            bucket = role_totals.setdefault(key, [0, 0])
            bucket[0] += int(record["bytes"])
            bucket[1] += 1

    for budget_class, total in sorted(class_totals.items()):
        if budget_class == "standees":
            cap_key = "standees_pilot" if standee_models <= 13 else "standees_full"
        else:
            cap_key = budget_class
        cap_info = classes.get(cap_key)
        if isinstance(cap_info, dict) and isinstance(cap_info.get("cap_bytes"), int):
            cap = cap_info["cap_bytes"]
            if total > cap:
                errors.append(f"budget class '{cap_key}' exceeded: {total} bytes > {cap} bytes")

    # Sub-budgets.
    fonts_dir = root / "assets" / "fonts"
    font_payload_suffixes = (".woff2", ".ttf", ".otf", ".txt")
    fonts_dir_bytes = 0
    if fonts_dir.is_dir():
        fonts_dir_bytes = sum(
            path.stat().st_size
            for path in fonts_dir.iterdir()
            if path.is_file() and path.suffix.lower() in font_payload_suffixes
        )
    fonts_cap = int(classes.get("fonts", {}).get("cap_bytes", 0))
    if fonts_cap and fonts_dir_bytes > fonts_cap:
        errors.append(f"fonts budget exceeded: assets/fonts is {fonts_dir_bytes} bytes > {fonts_cap} bytes")
    font_file_cap = int(classes.get("font_file", {}).get("cap_bytes", 0))
    if fonts_dir.is_dir():
        for path in sorted(fonts_dir.iterdir()):
            if path.is_file() and path.suffix.lower() in (".woff2", ".ttf", ".otf"):
                size = path.stat().st_size
                if font_file_cap and size > font_file_cap:
                    errors.append(f"font file over hard cap: {path.relative_to(root).as_posix()} ({size} bytes)")
                fmt = vc.path_format(path.name)
                meta, error = vc.inspect_file_metadata(path, fmt)
                if error or meta is None:
                    errors.append(f"invalid font file {path.relative_to(root).as_posix()}: {error}")
    sub_budgets = budgets.get("sub_budget_classes")
    if isinstance(sub_budgets, dict):
        for sub_name, sub_cfg in sub_budgets.items():
            if not isinstance(sub_cfg, dict):
                continue
            cap_info = classes.get(sub_name)
            if not isinstance(cap_info, dict) or not isinstance(cap_info.get("cap_bytes"), int):
                continue
            if sub_name == "fonts":
                total = fonts_dir_bytes
            else:
                sub_kinds = set(sub_cfg.get("kinds") or [])
                total = sum(kind_totals.get(kind, 0) for kind in sub_kinds)
            if total > cap_info["cap_bytes"]:
                errors.append(f"sub-budget '{sub_name}' exceeded: {total} bytes > {cap_info['cap_bytes']} bytes")
    site_fonts_bytes = vc.directory_bytes(root, "site/assets/fonts")
    site_fonts_cap = int(classes.get("site_fonts", {}).get("cap_bytes", 0))
    if site_fonts_cap and site_fonts_bytes > site_fonts_cap:
        errors.append(f"site_fonts budget exceeded: {site_fonts_bytes} bytes > {site_fonts_cap} bytes")

    # Repo and site payload budgets + single-file cap.
    inventory, inventory_method = vc.repo_file_inventory(root)
    tracked_bytes = sum(size for _rel, size in inventory)
    site_bytes = vc.directory_bytes(root, "site")
    tracked_cap = int(classes.get("tracked_repo_alpha", {}).get("cap_bytes", 0))
    site_cap = int(classes.get("site_alpha", {}).get("cap_bytes", 0))
    single_cap = int(classes.get("single_file", {}).get("cap_bytes", 0))
    if tracked_cap and tracked_bytes > tracked_cap:
        errors.append(f"tracked_repo_alpha budget exceeded: {tracked_bytes} bytes > {tracked_cap} bytes")
    if site_cap and site_bytes > site_cap:
        errors.append(f"site_alpha budget exceeded: {site_bytes} bytes > {site_cap} bytes")
    if single_cap:
        for rel, size in inventory:
            if size > single_cap:
                errors.append(f"single_file budget exceeded: {rel} is {size} bytes > {single_cap} bytes")

    for (kind, role), (total, count) in sorted(role_totals.items()):
        avg = total / count if count else 0
        cap = int(kinds_cfg[kind]["derivative_rules"][role]["avg_cap_bytes"])
        if avg > cap:
            warnings.append(
                f"average cap soft warning: {kind}/{role} average {int(avg)} bytes > {cap} bytes over {count} file(s)"
            )

    stats: dict[str, Any] = {
        "entries": {
            "total": len(entries),
            "by_status": dict(sorted(seen_status.items())),
            "by_kind": dict(sorted(seen_kind.items())),
        },
        "derivatives": {
            "count": len(derivative_records),
            "bytes": sum(int(record["bytes"]) for record in derivative_records),
            "image_files_checked": image_files_checked,
        },
        "content_coverage": _content_segment_stats(index, manifest),
        "budgets": {
            "tracked_repo_alpha": {"bytes": tracked_bytes, "cap_bytes": tracked_cap, "inventory": inventory_method},
            "tracked_repo_launch": {
                "bytes": tracked_bytes,
                "cap_bytes": int(classes.get("tracked_repo_launch", {}).get("cap_bytes", 0)),
            },
            "site_alpha": {"bytes": site_bytes, "cap_bytes": site_cap},
            "site_launch": {
                "bytes": site_bytes,
                "cap_bytes": int(classes.get("site_launch", {}).get("cap_bytes", 0)),
            },
            "fonts": {"bytes": fonts_dir_bytes, "cap_bytes": fonts_cap},
            "classes": {
                name: {"bytes": total, "cap_bytes": int(classes.get(name, {}).get("cap_bytes", 0))}
                for name, total in sorted(class_totals.items())
            },
        },
        "warnings": list(warnings),
    }
    result.stats = stats
    return result


def format_stats(stats: dict[str, Any]) -> str:
    lines: list[str] = ["Visual asset stats:"]
    entries = stats.get("entries", {})
    lines.append(f"  entries: {entries.get('total', 0)} by_status={entries.get('by_status', {})}")
    lines.append(f"  entries by_kind: {entries.get('by_kind', {})}")
    derivatives = stats.get("derivatives", {})
    lines.append(
        f"  derivatives: {derivatives.get('count', 0)} files, {derivatives.get('bytes', 0)} bytes, "
        f"{derivatives.get('image_files_checked', 0)} image file(s) header-checked"
    )
    budgets = stats.get("budgets", {})
    for key in ("tracked_repo_alpha", "tracked_repo_launch", "site_alpha", "site_launch", "fonts"):
        item = budgets.get(key, {})
        if item:
            extra = f" via {item['inventory']}" if "inventory" in item else ""
            lines.append(
                f"  {key}: {item.get('bytes', 0)} / {item.get('cap_bytes', 0)} bytes{extra}"
            )
    for name, item in (budgets.get("classes", {}) or {}).items():
        lines.append(f"  class {name}: {item.get('bytes', 0)} / {item.get('cap_bytes', 0)} bytes")
    coverage = stats.get("content_coverage", {})
    for kind, item in coverage.items():
        lines.append(
            f"  coverage {kind}: mapped={item['mapped']}/{item['total']} "
            f"approved={item['approved']}/{item['total']} "
            f"missing_descriptors={item['missing_descriptors']}"
        )
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Lint visual manifest, assets, provenance and budgets.")
    parser.add_argument("--root", type=Path, default=vc.REPO_ROOT)
    parser.add_argument("--check", action="store_true", help="Also verify manifest freshness against compiler.")
    parser.add_argument("--stats", action="store_true", help="Print summary statistics.")
    args = parser.parse_args(argv)
    result = lint(args.root, check_drift=args.check)
    if result.errors:
        for error in result.errors:
            print(f"ERROR: {error}", file=sys.stderr)
    for warning in result.warnings:
        print(f"WARN: {warning}", file=sys.stderr)
    if result.errors:
        return 1
    if args.stats:
        print(format_stats(result.stats))
    print("Visual asset lint passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
