#!/usr/bin/env python3
"""Shared static content lint for Gen-1 YAML source (RESET-19; extended by RESET-20).

Rules implemented here (D-01/D-15/D-16 + CANONICAL_LEXICON):
- banned legacy/reserved names and keywords, reserved/cut vocabulary;
- allowed card types, statuses, sets, card/leader/doctrine ID conventions;
- keyword count caps (1 default; 2 only with explicit approval, never 3;
  at most 2 approved two-keyword cards per faction);
- keyword placement and typed parameter bounds (including elite_max on tier_3);
- life-loss / damage / Debt text-to-effect alignment;
- keyword reminder, cost phrase, and text drift checks;
- no each-opponent on per-attack triggers, no cost modifiers;
- status/counter/token allow-lists (launch vocabulary from the registry);
- duplicate display names and collisions with the global launch name namespace.

Pool-shape/composition and cross-exemplar checks are owned by RESET-20; this
module deliberately exposes ``ContentLinter`` so RESET-20 can extend the rule
set instead of forking validation.

Usage:
    python tools/content_lint.py
    python tools/content_lint.py --all-statuses
    python tools/content_lint.py --card gov_u_tax_assessor
    python tools/content_lint.py --root path/to/repo

Exit codes: 0 = no issues, 1 = lint issues, 2 = usage error.
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable

import content_compile
import vocabulary_registry as vr

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_GENERATION = content_compile.GENERATION_ID
CARD_TYPES = ("unit", "infrastructure", "directive", "operation")
ATTACK_TRIGGERS = frozenset(
    {"unit_attacks", "attack_declared", "attacked", "unit_blocks", "unit_blocked"}
)
COST_MODIFIER_KEYS = frozenset(
    {
        "cost",
        "cost_modifier",
        "cost_modifiers",
        "cost_reduction",
        "alternate_cost",
        "discount",
        "surcharge",
        "additional_cost",
    }
)

# Legacy keyword ids plus reserved/cut mechanic names that may never be reused
# in reset content (CANONICAL_LEXICON section 2.5 / 7).
BANNED_KEYWORD_IDS = frozenset(
    {
        # 15 legacy keywords
        "overclock",
        "retrofit",
        "salvage",
        "formation",
        "ambush",
        "barrage",
        "dividend",
        "brokerage",
        "tariff",
        "levy",
        "garrison",
        "fortify",
        "exploit",
        "hit",
        "poison",
        # retired/reserved/cut names
        "shield",
        "toll",
        "mandate",
        "requisition",
        "demand",
        "offer",
        "case",
        "slip",
        "coerce",
        "racket",
        "overhaul",
        "operate",
        "rig",
        "haggle",
        "financed",
        "surcharge",
        "insure",
        "foreclose",
        "lien",
        "recall",
        "volley",
        "entrench",
        "drill",
        "decree",
        "detain",
        "archive",
        "garnish",
        "bounty",
        "marked",
        "entrenched",
        "suppression",
        "strained",
        "crewed",
        "exposed",
        "reserve",
        "stockpile",
        "stash",
        "augment",
    }
)

BANNED_DISPLAY_NAMES = frozenset(
    {
        "overclock",
        "retrofit",
        "salvage",
        "formation",
        "ambush",
        "barrage",
        "dividend",
        "brokerage",
        "tariff",
        "levy",
        "garrison",
        "fortify",
        "exploit",
        "hit",
        "poison",
        "shield",
        "mandate",
        "requisition",
        "toll",
        "demand",
        "offer",
        "case",
        "slip",
        "coerce",
        "racket",
        "overhaul",
        "operate",
        "rig",
        "haggle",
        "financed",
        "surcharge",
        "insure",
        "foreclose",
        "lien",
        "recall",
        "volley",
        "entrench",
        "drill",
        "decree",
        "detain",
        "archive",
        "garnish",
        "bounty",
        "marked",
        "entrenched",
        "suppression",
        "strained",
        "crewed",
        "exposed",
        "reserve",
        "stockpile",
        "stash",
        "augment",
    }
)

COST_MODIFIER_TEXT_RE = re.compile(
    r"\bcosts?\s+(?:\d+|one|two|three|four)\s+(?:\w+\s+)?(?:less|more)\b"
    r"|\badditional cost\b"
    r"|\balternate cost\b"
    r"|\bcost reduction\b",
    re.IGNORECASE,
)
LIFE_LOSS_TEXT_RE = re.compile(r"\bloses?\b[^\n.]*\blife\b", re.IGNORECASE)
DAMAGE_TEXT_RE = re.compile(r"\bdeals?\b[^\n.]*\bdamage\b|\bdeal\b[^\n.]*\bdamage\b", re.IGNORECASE)
DEBT_GAIN_TEXT_RE = re.compile(r"\bgains?\b[^\n.]*\bDebt\b")
COST_PHRASE_RE = re.compile(r"\bPay\s+([^:\n.]+):")


@dataclass(frozen=True)
class LintIssue:
    code: str
    path: str
    message: str
    definition_id: str = ""

    def render(self) -> str:
        where = self.path
        if self.definition_id:
            where = f"{where} [{self.definition_id}]"
        return f"[{self.code}] {where}: {self.message}"


def _word_pattern(names: Iterable[str]) -> re.Pattern[str]:
    ordered = sorted({name for name in names if name}, key=lambda name: (-len(name), name))
    escaped = "|".join(re.escape(name) for name in ordered)
    return re.compile(rf"(?<![A-Za-z0-9_])({escaped})(?![A-Za-z0-9_])", re.IGNORECASE)


class ContentLinter:
    """Deterministic content lint pass over a compiled YAML source bundle."""

    def __init__(
        self,
        root: Path = REPO_ROOT,
        generation_id: str = DEFAULT_GENERATION,
        *,
        card_id: str | None = None,
        text_only: bool = False,
    ) -> None:
        self.root = Path(root).resolve()
        self.generation_id = generation_id
        self.card_id = card_id
        self.text_only = text_only
        self.bundle = content_compile.load_source_bundle(self.root, self.generation_id)
        self.issues: list[LintIssue] = []
        registry_path = self.root / "data" / "content" / "effect-vocabulary.json"
        self.registry = vr.load_registry(registry_path)
        self.ops = vr.entry_map(self.registry, "ops")
        self.events = vr.entry_map(self.registry, "events")
        self.conditions = vr.entry_map(self.registry, "conditions")
        self.tokens = vr.entry_map(self.registry, "tokens")
        self.statuses = vr.entry_map(self.registry, "statuses")
        self.counters_player = vr.entry_map(self.registry, "counters.player")
        self.counters_card = vr.entry_map(self.registry, "counters.card")
        self.keywords_registry = vr.entry_map(self.registry, "keywords")
        self.card_types_registry = vr.entry_map(self.registry, "card_types")
        self.launch_tokens = frozenset(vr.ids_by_status(self.registry, "tokens", "launch"))
        self.launch_statuses = frozenset(vr.ids_by_status(self.registry, "statuses", "launch"))
        self.launch_counters = frozenset(
            vr.ids_by_status(self.registry, "counters.player", "launch")
            + vr.ids_by_status(self.registry, "counters.card", "launch")
        )
        self.launch_keywords = frozenset(vr.ids_by_status(self.registry, "keywords", "launch"))
        self.banned_text_re = _word_pattern(BANNED_DISPLAY_NAMES | BANNED_KEYWORD_IDS)
        self.reserved_names: dict[str, str] = {}
        for keyword_id, entry in self.keywords_registry.items():
            if entry.get("status") == "launch":
                self.reserved_names[str(entry.get("display_name", keyword_id)).lower()] = (
                    f"keyword:{keyword_id}"
                )
        for token_id, entry in self.tokens.items():
            if entry.get("status") == "launch":
                self.reserved_names[str(entry.get("display_name", token_id)).lower()] = (
                    f"token:{token_id}"
                )
        for counter_id in self.counters_player:
            self.reserved_names[counter_id.lower()] = f"counter:{counter_id}"
        self.reserved_names["+1/+1"] = "counter_hint:+1/+1"
        for status_id in self.statuses:
            if self.statuses[status_id].get("status") == "launch":
                self.reserved_names[status_id.lower()] = f"status:{status_id}"
        self.reserved_names["edicts"] = "subsystem:edicts"
        self.keyword_display_by_id: dict[str, str] = {}
        self.keyword_id_by_display: dict[str, str] = {}
        for keyword_id, entry in self.keywords_registry.items():
            if entry.get("status") == "launch":
                display = str(entry.get("display_name", keyword_id))
                self.keyword_display_by_id[keyword_id] = display
                self.keyword_id_by_display[display.lower()] = keyword_id

    # ------------------------------------------------------------------ helpers
    def add(self, code: str, path: str, message: str, definition_id: str = "") -> None:
        self.issues.append(LintIssue(code, path, message, definition_id))

    def _raw_items(self) -> list[dict[str, Any]]:
        return list(self.bundle.raw_items)

    def _compiled_definitions(self) -> list[tuple[str, dict[str, Any]]]:
        out: list[tuple[str, dict[str, Any]]] = []
        for keyword in self.bundle.keywords:
            out.append(("keyword", keyword))
        for token in self.bundle.tokens:
            out.append(("token", token))
        for leader in self.bundle.leaders:
            out.append(("leader", leader))
        for doctrine in self.bundle.doctrines:
            out.append(("doctrine", doctrine))
        for card in self.bundle.cards:
            out.append(("card", card))
        return out

    @staticmethod
    def _iter_effects_abilities(value: Any) -> Iterable[dict[str, Any]]:
        if isinstance(value, dict):
            if "effects" in value and isinstance(value["effects"], list):
                yield value
            for child in value.values():
                yield from ContentLinter._iter_effects_abilities(child)
        elif isinstance(value, list):
            for child in value:
                yield from ContentLinter._iter_effects_abilities(child)

    @staticmethod
    def _iter_effects(value: Any) -> Iterable[dict[str, Any]]:
        if isinstance(value, dict):
            if isinstance(value.get("op"), str):
                yield value
            for child in value.values():
                yield from ContentLinter._iter_effects(child)
        elif isinstance(value, list):
            for child in value:
                yield from ContentLinter._iter_effects(child)

    def _scan_cost_modifier_keys(self, value: Any, path: str, definition_id: str, trail: str = "") -> None:
        if isinstance(value, dict):
            for key, child in value.items():
                key_str = str(key)
                child_path = f"{trail}.{key_str}" if trail else key_str
                if key_str in COST_MODIFIER_KEYS:
                    self.add(
                        "COST_MODIFIER_NOT_ALLOWED",
                        path,
                        f"cost modifier field '{child_path}' is not allowed in reset source",
                        definition_id,
                    )
                self._scan_cost_modifier_keys(child, path, definition_id, child_path)
        elif isinstance(value, list):
            for index, child in enumerate(value):
                self._scan_cost_modifier_keys(child, path, definition_id, f"{trail}[{index}]")

    # ------------------------------------------------------------------ entry
    def run(self) -> list[LintIssue]:
        for diagnostic in self.bundle.diagnostics:
            self.add(diagnostic.code, diagnostic.path, diagnostic.message, diagnostic.definition_id)
        self._scan_raw_items()
        if not self.text_only:
            self._check_names_and_ids()
            self._check_keywords()
            self._check_allow_lists_and_vocab()
            self._check_each_opponent_and_cost_modifiers()
        self._check_text_alignment()
        deduped: dict[tuple[str, str, str, str], LintIssue] = {}
        for issue in self.issues:
            if self.card_id is not None:
                if issue.definition_id and issue.definition_id != self.card_id:
                    continue
            deduped[(issue.path, issue.definition_id, issue.code, issue.message)] = issue
        return sorted(
            deduped.values(),
            key=lambda issue: (issue.path, issue.definition_id, issue.code, issue.message),
        )

    # ------------------------------------------------------------------ raw scans
    def _scan_raw_items(self) -> None:
        for item in self._raw_items():
            raw = item.get("data")
            path = str(item.get("path", ""))
            definition_id = str(raw.get("id", "")) if isinstance(raw, dict) else ""
            if not isinstance(raw, dict):
                continue
            self._scan_cost_modifier_keys(raw, path, definition_id)
            text_values: list[str] = []
            for key in ("rules_text", "reminder", "flavor"):
                if isinstance(raw.get(key), str):
                    text_values.append(str(raw[key]))
            for text in text_values:
                match = COST_MODIFIER_TEXT_RE.search(text)
                if match:
                    self.add(
                        "COST_MODIFIER_NOT_ALLOWED",
                        path,
                        f"rules text mentions a cost modifier ('{match.group(0)}')",
                        definition_id,
                    )
            if item.get("kind") == "keyword" and not self.text_only:
                keyword_id = str(raw.get("id", ""))
                keyword_name = str(raw.get("name", ""))
                if keyword_id.lower() in BANNED_KEYWORD_IDS or keyword_name.lower() in BANNED_DISPLAY_NAMES:
                    self.add(
                        "BANNED_KEYWORD",
                        path,
                        f"keyword '{keyword_name}' ({keyword_id}) is a retired/reserved name",
                        definition_id,
                    )
            if not self.text_only:
                if item.get("kind") == "card":
                    card_type = str(raw.get("type", ""))
                    if card_type not in CARD_TYPES or card_type not in self.card_types_registry:
                        self.add(
                            "CARD_TYPE_NOT_ALLOWED",
                            path,
                            f"card type '{card_type}' is not an allowed launch card type",
                            definition_id,
                        )
                self._scan_raw_vocabulary(raw, path, definition_id)
                refs = raw.get("keywords")
                if isinstance(refs, list):
                    for ref in refs:
                        if isinstance(ref, dict) and str(ref.get("id", "")).lower() in BANNED_KEYWORD_IDS:
                            self.add(
                                "BANNED_KEYWORD",
                                path,
                                f"keyword reference '{ref.get('id')}' is retired/reserved",
                                definition_id,
                            )
                # Token/status/counter allow-lists on any nested raw field.
                self._scan_raw_allow_lists(raw, path, definition_id)

    def _scan_raw_vocabulary(self, raw: dict[str, Any], path: str, definition_id: str) -> None:
        """Closed-vocabulary checks on raw (even schema-invalid) source items."""
        for effect in self._iter_effects(raw):
            op = str(effect.get("op", ""))
            entry = self.ops.get(op)
            if entry is None:
                self.add("UNKNOWN_OP", path, f"unknown effect op '{op}'", definition_id)
            elif entry.get("status") == "legacy":
                self.add(
                    "LEGACY_OP",
                    path,
                    f"legacy/reset-retired effect op '{op}' is not allowed in reset content",
                    definition_id,
                )
            elif entry.get("status") == "reserved":
                self.add(
                    "RESERVED_OP",
                    path,
                    f"reserved effect op '{op}' is not allowed in reset content",
                    definition_id,
                )
            if op in ("add_counter", "remove_counter", "move_counter"):
                counter = effect.get("counter")
                if isinstance(counter, str) and counter not in self.launch_counters:
                    self.add(
                        "COUNTER_NOT_ALLOWED",
                        path,
                        f"counter '{counter}' is not a launch counter",
                        definition_id,
                    )
        for ability in self._iter_effects_abilities(raw):
            if not isinstance(ability, dict):
                continue
            trigger = ability.get("trigger")
            if isinstance(trigger, str):
                entry = self.events.get(trigger)
                if entry is None:
                    self.add("UNKNOWN_TRIGGER", path, f"unknown trigger event '{trigger}'", definition_id)
                elif entry.get("status") == "legacy":
                    self.add(
                        "LEGACY_TRIGGER",
                        path,
                        f"legacy trigger event '{trigger}' is not allowed in reset content",
                        definition_id,
                    )
                elif entry.get("status") == "reserved":
                    self.add(
                        "RESERVED_TRIGGER",
                        path,
                        f"reserved trigger event '{trigger}' is not allowed in reset content",
                        definition_id,
                    )
            condition = ability.get("condition")
            if isinstance(condition, str):
                entry = self.conditions.get(condition)
                if entry is None:
                    self.add(
                        "UNKNOWN_CONDITION",
                        path,
                        f"unknown trigger condition '{condition}'",
                        definition_id,
                    )
                elif entry.get("status") == "legacy":
                    self.add(
                        "LEGACY_CONDITION",
                        path,
                        f"legacy condition '{condition}' is not allowed in reset content",
                        definition_id,
                    )

    def _scan_raw_allow_lists(self, value: Any, path: str, definition_id: str) -> None:
        if isinstance(value, dict):
            for key, child in value.items():
                key_str = str(key)
                if key_str == "token" and isinstance(child, str):
                    if child not in self.launch_tokens:
                        self.add(
                            "TOKEN_NOT_ALLOWED",
                            path,
                            f"token profile '{child}' is not a launch token ({sorted(self.launch_tokens)})",
                            definition_id,
                        )
                elif key_str == "status" and isinstance(child, str):
                    # Only treat a 'status' inside an ability/effect/selector as a status ref;
                    # top-level definition lifecycle 'status' is validated separately.
                    if child not in content_compile.ALL_STATUSES:
                        if child not in self.launch_statuses:
                            self.add(
                                "STATUS_NOT_ALLOWED",
                                path,
                                f"status '{child}' is not a launch status ({sorted(self.launch_statuses)})",
                                definition_id,
                            )
                elif key_str == "counter" and isinstance(child, str):
                    if child not in self.launch_counters:
                        self.add(
                            "COUNTER_NOT_ALLOWED",
                            path,
                            f"counter '{child}' is not a launch counter ({sorted(self.launch_counters)})",
                            definition_id,
                        )
                self._scan_raw_allow_lists(child, path, definition_id)
        elif isinstance(value, list):
            for child in value:
                self._scan_raw_allow_lists(child, path, definition_id)

    # ------------------------------------------------------------------ names/ids
    def _check_names_and_ids(self) -> None:
        seen_names: dict[str, tuple[str, str, str]] = {}
        seen_ids: dict[str, str] = {}
        for item in self._raw_items():
            if not item.get("schema_valid"):
                continue
            raw = item["data"]
            kind = str(item.get("kind", ""))
            path = str(item.get("path", ""))
            definition_id = str(raw.get("id", ""))
            if raw.get("status") == "archived":
                continue
            name = str(raw.get("name", ""))
            if definition_id in seen_ids:
                self.add(
                    "DUPLICATE_ID",
                    path,
                    f"duplicate id '{definition_id}' (also in {seen_ids[definition_id]})",
                    definition_id,
                )
            seen_ids[definition_id] = path
            normalized = name.lower()
            if normalized in seen_names:
                other_id, other_kind, other_path = seen_names[normalized]
                self.add(
                    "DUPLICATE_NAME",
                    path,
                    f"display name '{name}' already used by {other_kind} '{other_id}' in {other_path}",
                    definition_id,
                )
            else:
                seen_names[normalized] = (definition_id, kind, path)
            reserved_kind = self.reserved_names.get(normalized)
            if reserved_kind is not None:
                allowed = (kind == "keyword" and definition_id in self.launch_keywords) or (
                    kind == "token" and definition_id in self.launch_tokens
                )
                if not allowed:
                    self.add(
                        "NAME_COLLISION",
                        path,
                        f"display name '{name}' collides with reserved launch name ({reserved_kind})",
                        definition_id,
                    )
            if kind == "card":
                self._check_card_id_and_path(raw, path, definition_id)
            elif kind == "leader":
                self._check_leader_id_and_path(raw, path, definition_id)
            elif kind == "doctrine":
                self._check_doctrine_id_and_path(raw, path, definition_id)
            elif kind == "keyword":
                if raw.get("status") and raw["status"] not in content_compile.ALL_STATUSES:
                    self.add("STATUS_INVALID", path, f"unknown status '{raw['status']}'", definition_id)
                if not re.match(r"^[a-z][a-z0-9_]*$", definition_id):
                    self.add("ID_CONVENTION", path, "keyword id must be snake_case", definition_id)
                if Path(path).stem != definition_id:
                    self.add(
                        "PATH_ID_MISMATCH",
                        path,
                        f"keyword file stem '{Path(path).stem}' must match id '{definition_id}'",
                        definition_id,
                    )
            elif kind == "token":
                if definition_id not in self.launch_tokens:
                    self.add(
                        "TOKEN_NOT_ALLOWED",
                        path,
                        f"token definition '{definition_id}' is not a launch token profile",
                        definition_id,
                    )
                if not definition_id.endswith("_token"):
                    self.add(
                        "ID_CONVENTION",
                        path,
                        f"token id '{definition_id}' must end with '_token'",
                        definition_id,
                    )
                if Path(path).stem != definition_id:
                    self.add(
                        "PATH_ID_MISMATCH",
                        path,
                        f"token file stem '{Path(path).stem}' must match id '{definition_id}'",
                        definition_id,
                    )

    def _check_card_id_and_path(self, raw: dict[str, Any], path: str, definition_id: str) -> None:
        faction = str(raw.get("faction", ""))
        factions = [str(f) for f in raw.get("factions", [])] if "factions" in raw else []
        card_type = str(raw.get("type", ""))
        if card_type not in CARD_TYPES:
            self.add("CARD_TYPE_NOT_ALLOWED", path, f"card type '{card_type}' is not allowed", definition_id)
        if card_type not in self.card_types_registry:
            self.add(
                "CARD_TYPE_NOT_ALLOWED",
                path,
                f"card type '{card_type}' is not in the vocabulary registry",
                definition_id,
            )
        letter = content_compile.TYPE_LETTERS.get(card_type, "?")
        if factions:
            if not definition_id.startswith(f"dual_{letter}_"):
                self.add(
                    "ID_CONVENTION",
                    path,
                    f"dual-faction {card_type} id '{definition_id}' must start with 'dual_{letter}_'",
                    definition_id,
                )
            expected_folder = "dual_faction"
        else:
            prefix = content_compile.FACTION_PREFIXES.get(faction, "???")
            if not definition_id.startswith(f"{prefix}_{letter}_"):
                self.add(
                    "ID_CONVENTION",
                    path,
                    f"{faction} {card_type} id '{definition_id}' must start with '{prefix}_{letter}_'",
                    definition_id,
                )
            expected_folder = faction
        folder = ""
        parts = Path(path).parts
        for index, part in enumerate(parts):
            if part == "cards" and index + 1 < len(parts) - 1:
                folder = parts[index + 1]
                break
        if folder and folder != expected_folder:
            self.add(
                "CARD_PATH_FACTION",
                path,
                f"card file should live under source/cards/{expected_folder}/",
                definition_id,
            )
        if Path(path).stem != definition_id:
            self.add(
                "PATH_ID_MISMATCH",
                path,
                f"card file stem '{Path(path).stem}' must match id '{definition_id}'",
                definition_id,
            )

    def _check_leader_id_and_path(self, raw: dict[str, Any], path: str, definition_id: str) -> None:
        faction = str(raw.get("faction", ""))
        prefix = content_compile.FACTION_PREFIXES.get(faction, "???")
        if not definition_id.startswith(f"{prefix}_l_"):
            self.add(
                "ID_CONVENTION",
                path,
                f"{faction} Leader id '{definition_id}' must start with '{prefix}_l_'",
                definition_id,
            )
        if Path(path).stem != definition_id:
            self.add(
                "PATH_ID_MISMATCH",
                path,
                f"Leader file stem '{Path(path).stem}' must match id '{definition_id}'",
                definition_id,
            )

    def _check_doctrine_id_and_path(
        self, raw: dict[str, Any], path: str, definition_id: str
    ) -> None:
        faction = str(raw.get("faction", ""))
        prefix = content_compile.FACTION_PREFIXES.get(faction, "???")
        if not definition_id.startswith(f"{prefix}_d_"):
            self.add(
                "ID_CONVENTION",
                path,
                f"{faction} Doctrine id '{definition_id}' must start with '{prefix}_d_'",
                definition_id,
            )
        if Path(path).stem != definition_id:
            self.add(
                "PATH_ID_MISMATCH",
                path,
                f"Doctrine file stem '{Path(path).stem}' must match id '{definition_id}'",
                definition_id,
            )

    # ------------------------------------------------------------------ keywords
    def _scan_trigger_bounds(self, definition_id: str, path: str) -> None:
        # Registry-vocabulary checks for compiled definitions.
        for diagnostic in self.bundle.diagnostics:
            if diagnostic.code == "KEYWORD_PARAM_BOUNDS":
                self.add(diagnostic.code, diagnostic.path, diagnostic.message, diagnostic.definition_id)
        compiled_keywords = {str(kw["id"]): kw for kw in self.bundle.keywords}
        for keyword_id, keyword in compiled_keywords.items():
            key_path = self.bundle.path_by_id.get(keyword_id, path)
            params = keyword.get("params", {})
            if keyword_id in self.launch_keywords:
                registry_entry = self.keywords_registry.get(keyword_id, {})
                registry_params = registry_entry.get("params", {})
                if set(params) != {"n"}:
                    self.add(
                        "KEYWORD_PARAM_BOUNDS",
                        key_path,
                        f"launch keyword '{keyword_id}' must declare only param 'n'",
                        keyword_id,
                    )
                if "n" in params and isinstance(registry_params.get("n"), dict):
                    spec = params["n"]
                    reg_spec = registry_params["n"]
                    if isinstance(spec, dict):
                        if spec.get("type") != "bounded_int":
                            self.add(
                                "KEYWORD_PARAM_BOUNDS",
                                key_path,
                                f"launch keyword '{keyword_id}' param 'n' must be bounded_int",
                                keyword_id,
                            )
                        if int(spec.get("max", 0)) > int(reg_spec.get("max", 0)):
                            self.add(
                                "KEYWORD_PARAM_BOUNDS",
                                key_path,
                                f"keyword '{keyword_id}' max {spec.get('max')} exceeds launch max {reg_spec.get('max')}",
                                keyword_id,
                            )
                        if "elite_max" in spec:
                            reg_elite = reg_spec.get("elite_max")
                            if reg_elite is None or int(spec["elite_max"]) > int(reg_elite):
                                self.add(
                                    "KEYWORD_PARAM_BOUNDS",
                                    key_path,
                                    f"keyword '{keyword_id}' elite_max {spec['elite_max']} exceeds launch elite_max {reg_elite}",
                                    keyword_id,
                                )

    def _check_keywords(self) -> None:
        self._scan_trigger_bounds("", "")
        # Cards and Leaders: count caps, approval, placement, param bounds.
        for kind, definition in self._compiled_definitions():
            if kind not in ("card", "leader"):
                continue
            definition_id = str(definition["id"])
            path = self.bundle.path_by_id.get(definition_id, "")
            refs = list(definition.get("keywords", []) or [])
            if len(refs) > 2:
                self.add(
                    "KEYWORD_COUNT_MAX",
                    path,
                    f"{len(refs)} keywords on one card; maximum is 2 and never 3",
                    definition_id,
                )
            if len(refs) == 2:
                design = self.bundle.design_by_id.get(definition_id, {})
                approval = design.get("keyword_pair_approval")
                if not isinstance(approval, str) or not approval.strip():
                    self.add(
                        "KEYWORD_PAIR_NOT_APPROVED",
                        path,
                        "2 keywords require explicit design.keyword_pair_approval",
                        definition_id,
                    )
            placement_type = "leader" if kind == "leader" else str(definition.get("type", ""))
            if kind == "card" and placement_type in ("directive", "operation") and refs:
                self.add(
                    "KEYWORD_PLACEMENT",
                    path,
                    f"{placement_type} cards cannot have keywords",
                    definition_id,
                )
            tier = str(definition.get("tier", ""))
            for ref in refs:
                keyword_id = str(ref.get("id", ""))
                keyword_def = self.bundle.compiled_by_id.get(keyword_id)
                if not isinstance(keyword_def, dict) or self.bundle.kind_by_id.get(keyword_id) != "keyword":
                    continue
                registry_entry = self.keywords_registry.get(keyword_id)
                if registry_entry and registry_entry.get("status") == "launch":
                    allowed_types = registry_entry.get("allowed_card_types", [])
                    if allowed_types and "any" not in allowed_types and placement_type not in allowed_types:
                        self.add(
                            "KEYWORD_PLACEMENT",
                            path,
                            f"keyword '{keyword_id}' is not allowed on a {placement_type}",
                            definition_id,
                        )
                declared = keyword_def.get("params", {})
                for param_name, value in (ref.get("params", {}) or {}).items():
                    spec = declared.get(param_name)
                    if not isinstance(spec, dict):
                        continue
                    if isinstance(value, bool) or not isinstance(value, int):
                        self.add(
                            "KEYWORD_PARAM_BOUNDS",
                            path,
                            f"keyword '{keyword_id}' param '{param_name}' must be an integer",
                            definition_id,
                        )
                        continue
                    minimum = int(spec.get("min", 1))
                    maximum = int(spec.get("max", 1))
                    elite_max = spec.get("elite_max")
                    if value < minimum:
                        self.add(
                            "KEYWORD_PARAM_BOUNDS",
                            path,
                            f"keyword '{keyword_id}' param '{param_name}'={value} below min {minimum}",
                            definition_id,
                        )
                    elif value > maximum:
                        if (
                            isinstance(elite_max, int)
                            and value <= elite_max
                            and tier == "tier_3"
                        ):
                            continue
                        self.add(
                            "KEYWORD_PARAM_BOUNDS",
                            path,
                            f"keyword '{keyword_id}' param '{param_name}'={value} exceeds max {maximum}",
                            definition_id,
                        )
        # At most 2 approved two-keyword cards per faction.
        two_keyword_by_faction: dict[str, list[dict[str, Any]]] = {}
        for card in self.bundle.cards:
            if len(card.get("keywords", []) or []) != 2:
                continue
            factions = [str(f) for f in card.get("factions", [])]
            if len(factions) != 1:
                continue
            two_keyword_by_faction.setdefault(factions[0], []).append(card)
        for faction, cards in sorted(two_keyword_by_faction.items()):
            ordered = sorted(cards, key=lambda c: str(c["id"]))
            for card in ordered[2:]:
                self.add(
                    "KEYWORD_PAIR_FACTION_CAP",
                    self.bundle.path_by_id.get(str(card["id"]), ""),
                    f"at most 2 approved two-keyword cards per faction ({faction} has {len(ordered)})",
                    str(card["id"]),
                )

    # ------------------------------------------------------------------ vocab
    def _check_allow_lists_and_vocab(self) -> None:
        # Banned vocabulary in compiled text and names.
        for kind, definition in self._compiled_definitions():
            definition_id = str(definition["id"])
            path = self.bundle.path_by_id.get(definition_id, "")
            for field in ("name", "rules_text", "description"):
                text = definition.get(field)
                if not isinstance(text, str) or not text:
                    continue
                match = self.banned_text_re.search(text)
                if match:
                    self.add(
                        "BANNED_VOCABULARY",
                        path,
                        f"{field} uses banned legacy/reserved term '{match.group(0)}'",
                        definition_id,
                    )
        for item in self._raw_items():
            raw = item.get("data")
            if not isinstance(raw, dict):
                continue
            path = str(item.get("path", ""))
            definition_id = str(raw.get("id", ""))
            for field in ("name", "rules_text", "reminder"):
                text = raw.get(field)
                if not isinstance(text, str) or not text:
                    continue
                match = self.banned_text_re.search(text)
                if match:
                    self.add(
                        "BANNED_VOCABULARY",
                        path,
                        f"{field} uses banned legacy/reserved term '{match.group(0)}'",
                        definition_id,
                    )

    # ------------------------------------------------------------------ FFA/cost
    def _abilities_for(self, definition: dict[str, Any]) -> list[dict[str, Any]]:
        abilities = definition.get("abilities")
        return abilities if isinstance(abilities, list) else []

    def _check_each_opponent_and_cost_modifiers(self) -> None:
        for kind, definition in self._compiled_definitions():
            definition_id = str(definition["id"])
            path = self.bundle.path_by_id.get(definition_id, "")
            for ability in self._abilities_for(definition):
                if not isinstance(ability, dict):
                    continue
                trigger = ability.get("trigger")
                selectors = ability.get("selectors", {})
                if isinstance(selectors, dict):
                    for slot, selector in selectors.items():
                        if isinstance(selector, dict) and selector.get("controller") == "each_opponent":
                            if trigger in ATTACK_TRIGGERS:
                                self.add(
                                    "EACH_OPPONENT_PER_ATTACK",
                                    path,
                                    f"selector '{slot}' uses each_opponent on per-attack trigger '{trigger}'",
                                    definition_id,
                                )
            text = str(definition.get("rules_text", "") or definition.get("description", ""))
            if "each opponent" in text.lower():
                has_attack_trigger = any(
                    isinstance(ability, dict) and ability.get("trigger") in ATTACK_TRIGGERS
                    for ability in self._abilities_for(definition)
                )
                if has_attack_trigger:
                    self.add(
                        "EACH_OPPONENT_PER_ATTACK",
                        path,
                        "rules text targets each opponent on a per-attack trigger",
                        definition_id,
                    )
            for field in ("rules_text", "description"):
                value = definition.get(field)
                if isinstance(value, str):
                    match = COST_MODIFIER_TEXT_RE.search(value)
                    if match:
                        self.add(
                            "COST_MODIFIER_NOT_ALLOWED",
                            path,
                            f"{field} mentions a cost modifier ('{match.group(0)}')",
                            definition_id,
                        )

    # ------------------------------------------------------------------ text
    def _check_text_alignment(self) -> None:
        compiled_keywords = {str(kw["id"]): kw for kw in self.bundle.keywords}
        keyword_names = dict(self.keyword_id_by_display)
        for keyword_id, keyword in compiled_keywords.items():
            keyword_names[str(keyword["name"]).lower()] = keyword_id
        keyword_name_re = None
        if keyword_names:
            names = sorted(keyword_names, key=lambda name: (-len(name), name))
            keyword_name_re = re.compile(
                r"\b(" + "|".join(re.escape(name) for name in names) + r")\s+(\d+)\b",
                re.IGNORECASE,
            )

        for kind, definition in self._compiled_definitions():
            definition_id = str(definition["id"])
            path = self.bundle.path_by_id.get(definition_id, "")
            if kind == "keyword":
                text = str(definition.get("description", ""))
            else:
                text = str(definition.get("rules_text", ""))
            effects = list(self._iter_effects(definition))
            ops = {str(effect.get("op", "")) for effect in effects}
            has_lose_life = "lose_life" in ops
            has_damage = bool(ops & {"deal_damage", "deal_damage_to_player"})
            has_debt_gain = "add_debt" in ops or any(
                str(effect.get("op")) == "add_counter"
                and str(effect.get("counter", "")) == "debt"
                for effect in effects
            )
            ref_ids = [
                str(ref.get("id", ""))
                for ref in definition.get("keywords", []) or []
                if isinstance(ref, dict)
            ]
            if "assess" in ref_ids:
                has_debt_gain = True
            if text:
                text_life = bool(LIFE_LOSS_TEXT_RE.search(text))
                text_damage = bool(DAMAGE_TEXT_RE.search(text))
                text_debt = bool(DEBT_GAIN_TEXT_RE.search(text))
                if text_life and not has_lose_life:
                    self.add(
                        "LIFE_LOSS_OP_MISMATCH",
                        path,
                        "rules text says a player loses life but the card has no lose_life op",
                        definition_id,
                    )
                if has_lose_life and not text_life:
                    self.add(
                        "LIFE_LOSS_TEXT_MISMATCH",
                        path,
                        "card has a lose_life op but its rules text does not say 'lose ... life'",
                        definition_id,
                    )
                if text_damage and not has_damage:
                    self.add(
                        "DAMAGE_OP_MISMATCH",
                        path,
                        "rules text says damage is dealt but the card has no deal_damage op",
                        definition_id,
                    )
                if has_damage and not text_damage:
                    self.add(
                        "DAMAGE_TEXT_MISMATCH",
                        path,
                        "card has a deal_damage op but its rules text does not say 'deal ... damage'",
                        definition_id,
                    )
                if text_debt and not has_debt_gain:
                    self.add(
                        "DEBT_OP_MISMATCH",
                        path,
                        "rules text says a player gains Debt but the card has no Debt-gain effect/keyword",
                        definition_id,
                    )
                # Life-loss alignment: text saying "loses life" must never be deal_damage-only.
                if text_life and has_damage and not has_lose_life:
                    self.add(
                        "LIFE_LOSS_OP_MISMATCH",
                        path,
                        "'loses life' text must compile to lose_life, not damage",
                        definition_id,
                    )

            # Keyword reminder/name drift on cards and leaders.
            if kind in ("card", "leader"):
                declared_ids = set(ref_ids)
                for ref in definition.get("keywords", []) or []:
                    keyword_id = str(ref.get("id", ""))
                    keyword_def = compiled_keywords.get(keyword_id)
                    if not keyword_def:
                        continue
                    params = ref.get("params", {})
                    if list(params.keys()) == ["n"]:
                        expected = f"{keyword_def['name']} {params['n']}"
                    else:
                        expected = str(keyword_def["name"])
                    if expected.lower() not in text.lower():
                        self.add(
                            "TEXT_KEYWORD_MISSING",
                            path,
                            f"rules text is missing keyword line '{expected}'",
                            definition_id,
                        )
                if keyword_name_re is not None:
                    for match in keyword_name_re.finditer(text):
                        name = match.group(1)
                        keyword_id = keyword_names.get(name.lower())
                        if keyword_id and keyword_id not in declared_ids:
                            self.add(
                                "TEXT_KEYWORD_MISMATCH",
                                path,
                                f"rules text mentions keyword '{name}' which is not on this card",
                                definition_id,
                            )
            # Cost phrase drift (cards, Leaders, Doctrines with derived ability costs).
            if kind in ("card", "leader", "doctrine"):
                expected_phrases: set[str] = set()
                for ability in self._abilities_for(definition):
                    if not isinstance(ability, dict):
                        continue
                    cost = ability.get("cost")
                    if isinstance(cost, dict):
                        phrase = content_compile.render_cost_phrase(cost)
                        expected_phrases.add(phrase)
                        if f"Pay {phrase}" not in text:
                            self.add(
                                "TEXT_COST_MISMATCH",
                                path,
                                f"rules text is missing generated cost phrase 'Pay {phrase}'",
                                definition_id,
                            )
                for match in COST_PHRASE_RE.finditer(text):
                    phrase = match.group(1).strip()
                    if phrase not in expected_phrases:
                        self.add(
                            "TEXT_COST_MISMATCH",
                            path,
                            f"rules text cost phrase 'Pay {phrase}' does not match any derived ability cost",
                            definition_id,
                        )


def lint_source(
    root: Path = REPO_ROOT,
    generation_id: str = DEFAULT_GENERATION,
    *,
    card_id: str | None = None,
    text_only: bool = False,
) -> list[LintIssue]:
    """Return deterministic sorted lint issues for the YAML source tree."""
    linter = ContentLinter(root, generation_id, card_id=card_id, text_only=text_only)
    return linter.run()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Lint Gen-1 YAML content source.")
    parser.add_argument("--root", type=Path, default=REPO_ROOT, help="Repository root.")
    parser.add_argument("--generation", default=DEFAULT_GENERATION, help="Generation id.")
    parser.add_argument("--card", default=None, help="Lint a single card id only.")
    parser.add_argument(
        "--all-statuses",
        action="store_true",
        help="Explicitly lint all source statuses (draft/experimental/accepted/archived).",
    )
    args = parser.parse_args(argv)
    root = args.root.resolve()
    linter = ContentLinter(root, args.generation, card_id=args.card)
    issues = linter.run()
    if issues:
        print(f"Content lint failed with {len(issues)} issue(s):", file=sys.stderr)
        for issue in issues:
            print(f"  {issue.render()}", file=sys.stderr)
        return 1
    bundle = linter.bundle
    print(
        "Content lint passed: "
        f"{len(bundle.cards)} card(s), {len(bundle.leaders)} leader(s), "
        f"{len(bundle.doctrines)} doctrine(s), {len(bundle.keywords)} keyword(s), "
        f"{len(bundle.tokens)} token(s), 0 issue(s)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
