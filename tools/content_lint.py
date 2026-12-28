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
        # Additional reserved/cut lexicon names (LEX sections 2.5, 6, 7).
        "appraise",
        "overwatch",
        "provoke",
        "intercept",
        "reprisal",
        "survey",
        "rally",
        "bulwark",
        "edict",
        "edicts",
        "tax_lien",
        "census_writ",
        "designated",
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
        "appraise",
        "overwatch",
        "provoke",
        "intercept",
        "reprisal",
        "survey",
        "rally",
        "bulwark",
        "edict",
        "edicts",
        "tax lien",
        "census writ",
        "designated",
    }
)

MAX_ABILITIES_PER_CARD = 2
MAX_COMPLEX_CARDS_PER_FACTION = 2
MAX_SELECTORS_PER_ABILITY = 3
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
COST_CLAUSE_RE = re.compile(
    r"\b((?:Pay|Spend|Exert|Sacrifice|Discard|Exile|Lose|Remove)\b[^:\n.]*):",
    re.IGNORECASE,
)
SPEND_COUNTER_CAPS = {"command": 5, "leverage": 6}
COST_COMPONENT_KEYS = {
    "resources": frozenset({"type", "generic", "pips"}),
    "commit": frozenset({"type", "target"}),
    "sacrifice": frozenset({"type", "target"}),
    "discard": frozenset({"type", "selector"}),
    "exile": frozenset({"type", "selector"}),
    "lose_life": frozenset({"type", "amount", "player"}),
    "spend_counter": frozenset({"type", "counter", "amount", "player"}),
    "remove_counter": frozenset({"type", "counter", "amount", "target"}),
}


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
        pool_shape: bool | None = None,
        profile: str = "release",
        bundle: content_compile.SourceBundle | None = None,
    ) -> None:
        if profile not in ("release", "lab"):
            raise ValueError(f"unknown lint profile '{profile}'")
        self.root = Path(root).resolve()
        self.generation_id = generation_id
        self.card_id = card_id
        self.text_only = text_only
        self.pool_shape_override = pool_shape
        self.profile = profile
        self.lab_lane = profile == "lab" and content_compile.is_lab_generation(generation_id)
        # Callers that already compiled the source (for example
        # `content_compile --check` or cached test snapshots) can pass the
        # bundle to avoid a second YAML parse/compile pass.
        self.bundle = (
            bundle
            if bundle is not None
            else content_compile.load_source_bundle(self.root, self.generation_id)
        )
        self.issues: list[LintIssue] = []
        self.pool_shape_report: dict[str, Any] = {"checked": False, "reason": "disabled"}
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
        self.launch_capability_flags = frozenset(vr.ids_by_status(self.registry, "capability_flags", "launch"))
        self.launch_counters = frozenset(
            vr.ids_by_status(self.registry, "counters.player", "launch")
            + vr.ids_by_status(self.registry, "counters.card", "launch")
        )
        self.launch_keywords = frozenset(vr.ids_by_status(self.registry, "keywords", "launch"))
        self.launch_selector_filters = frozenset(
            vr.ids_by_status(self.registry, "selector_filters", "launch")
            + vr.ids_by_status(self.registry, "selector_filters", "legacy")
        )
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
        self.reserved_names["edict"] = "subsystem:edicts"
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

    def _is_lab_scoped_id(self, definition_id: str) -> bool:
        """Lab-lane prototype ids are namespaced ``lab_...`` and may omit faction prefixes."""
        return self.lab_lane and definition_id.startswith("lab_")

    def _lab_token_id(self, token_id: str) -> bool:
        return self.lab_lane and token_id.startswith("lab_") and token_id.endswith("_token")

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
            for key, child in value.items():
                if str(key) in ("event_filter", "condition"):
                    continue
                yield from ContentLinter._iter_effects(child)
        elif isinstance(value, list):
            for child in value:
                yield from ContentLinter._iter_effects(child)

    @staticmethod
    def _iter_cost_components(value: Any) -> Iterable[dict[str, Any]]:
        if isinstance(value, dict):
            if isinstance(value.get("type"), str):
                yield value
            for child in value.values():
                yield from ContentLinter._iter_cost_components(child)
        elif isinstance(value, list):
            for child in value:
                yield from ContentLinter._iter_cost_components(child)

    def _scan_cost_modifier_keys(self, value: Any, path: str, definition_id: str, trail: str = "") -> None:
        if isinstance(value, dict):
            for key, child in value.items():
                key_str = str(key)
                child_path = f"{trail}.{key_str}" if trail else key_str
                if key_str in COST_MODIFIER_KEYS:
                    allowed_cost_field = key_str == "cost" and (
                        isinstance(value, dict)
                        and (
                            str(value.get("op", "")) in ("may", "if", "choose_one", "for_each")
                            or str(value.get("kind", "")) == "activated"
                        )
                    )
                    if not allowed_cost_field:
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

    @staticmethod
    def _is_int_in_range(value: Any, minimum: int, maximum: int) -> bool:
        return (
            isinstance(value, int)
            and not isinstance(value, bool)
            and minimum <= value <= maximum
        )

    def _check_cost_pips(
        self, pips: Any, label: str, path: str, definition_id: str
    ) -> None:
        if not isinstance(pips, dict):
            self.add("COST_PARAM_INVALID", path, f"{label} pips must be an object", definition_id)
            return
        for raw_faction, count in pips.items():
            faction = str(raw_faction)
            if faction not in content_compile.FACTION_ORDER:
                self.add(
                    "COST_PARAM_INVALID",
                    path,
                    f"{label} pip faction '{faction}' is not a launch faction",
                    definition_id,
                )
            if not self._is_int_in_range(count, 0, 10):
                self.add(
                    "COST_PARAM_BOUNDS",
                    path,
                    f"{label} pip count for '{faction}' must be an integer 0..10",
                    definition_id,
                )

    def _check_cost_value(self, cost: Any, label: str, path: str, definition_id: str) -> None:
        if isinstance(cost, dict):
            for key in sorted(str(k) for k in cost):
                if key not in ("generic", "pips") and key not in COST_MODIFIER_KEYS:
                    self.add(
                        "COST_PARAM_INVALID",
                        path,
                        f"{label} legacy resource map has unknown field '{key}'",
                        definition_id,
                    )
            if "generic" in cost and not self._is_int_in_range(cost.get("generic"), 0, 20):
                self.add(
                    "COST_PARAM_BOUNDS",
                    path,
                    f"{label} generic cost must be an integer 0..20",
                    definition_id,
                )
            if "pips" in cost:
                self._check_cost_pips(cost.get("pips"), label, path, definition_id)
            return
        if not isinstance(cost, list):
            self.add(
                "COST_PARAM_INVALID",
                path,
                f"{label} must be a resource cost map or component list",
                definition_id,
            )
            return
        if len(cost) < 1 or len(cost) > 8:
            self.add(
                "COST_PARAM_BOUNDS",
                path,
                f"{label} must contain 1..8 cost components",
                definition_id,
            )
        for index, raw_component in enumerate(cost):
            component_label = f"{label}[{index}]"
            if not isinstance(raw_component, dict):
                self.add(
                    "COST_PARAM_INVALID",
                    path,
                    f"{component_label} must be an object",
                    definition_id,
                )
                continue
            ctype = str(raw_component.get("type", ""))
            if ctype not in content_compile.COST_COMPONENT_TYPES:
                self.add(
                    "COST_COMPONENT_NOT_ALLOWED",
                    path,
                    f"{component_label} cost component '{ctype}' is not a launch cost component",
                    definition_id,
                )
                continue
            allowed_keys = COST_COMPONENT_KEYS[ctype]
            for key in sorted(str(k) for k in raw_component):
                if key not in allowed_keys and key not in COST_MODIFIER_KEYS:
                    self.add(
                        "COST_PARAM_INVALID",
                        path,
                        f"{component_label} has unknown field '{key}'",
                        definition_id,
                    )
            if ctype == "resources":
                if "generic" in raw_component and not self._is_int_in_range(
                    raw_component.get("generic"), 0, 20
                ):
                    self.add(
                        "COST_PARAM_BOUNDS",
                        path,
                        f"{component_label} generic cost must be an integer 0..20",
                        definition_id,
                    )
                if "pips" in raw_component:
                    self._check_cost_pips(
                        raw_component.get("pips"), component_label, path, definition_id
                    )
            elif ctype == "sacrifice":
                if "target" not in raw_component:
                    self.add(
                        "COST_PARAM_INVALID",
                        path,
                        f"{component_label} sacrifice cost requires a target selector",
                        definition_id,
                    )
            elif ctype in ("discard", "exile"):
                if "selector" not in raw_component:
                    self.add(
                        "COST_PARAM_INVALID",
                        path,
                        f"{component_label} {ctype} cost requires a selector",
                        definition_id,
                    )
            elif ctype == "lose_life":
                if not self._is_int_in_range(raw_component.get("amount"), 1, 99):
                    self.add(
                        "COST_PARAM_BOUNDS",
                        path,
                        f"{component_label} lose_life amount must be an integer 1..99",
                        definition_id,
                    )
                player = raw_component.get("player", "controller")
                if str(player) not in ("controller", "self"):
                    self.add(
                        "COST_PARAM_INVALID",
                        path,
                        f"{component_label} lose_life player must be controller or self",
                        definition_id,
                    )
            elif ctype == "spend_counter":
                counter = str(raw_component.get("counter", ""))
                if counter not in SPEND_COUNTER_CAPS:
                    self.add(
                        "COST_COUNTER_NOT_ALLOWED",
                        path,
                        f"{component_label} spend_counter counter '{counter}' is not a launch spendable player counter (command/leverage)",
                        definition_id,
                    )
                else:
                    cap = SPEND_COUNTER_CAPS[counter]
                    if not self._is_int_in_range(raw_component.get("amount"), 1, cap):
                        self.add(
                            "COST_PARAM_BOUNDS",
                            path,
                            f"{component_label} spend_counter {counter} amount must be an integer 1..{cap}",
                            definition_id,
                        )
                player = raw_component.get("player", "controller")
                if str(player) not in ("controller", "self"):
                    self.add(
                        "COST_PARAM_INVALID",
                        path,
                        f"{component_label} spend_counter player must be controller or self",
                        definition_id,
                    )
            elif ctype == "remove_counter":
                counter = str(raw_component.get("counter", ""))
                if counter != "+1/+1":
                    self.add(
                        "COST_COUNTER_NOT_ALLOWED",
                        path,
                        f"{component_label} remove_counter counter '{counter}' must be +1/+1",
                        definition_id,
                    )
                if not self._is_int_in_range(raw_component.get("amount"), 1, 99):
                    self.add(
                        "COST_PARAM_BOUNDS",
                        path,
                        f"{component_label} remove_counter amount must be an integer 1..99",
                        definition_id,
                    )
                if "target" not in raw_component:
                    self.add(
                        "COST_PARAM_INVALID",
                        path,
                        f"{component_label} remove_counter cost requires a target selector",
                        definition_id,
                    )

    def _scan_costs(self, raw: dict[str, Any], path: str, definition_id: str) -> None:
        raw_abilities = raw.get("abilities")
        if isinstance(raw_abilities, list):
            for index, ability in enumerate(raw_abilities):
                if isinstance(ability, dict) and ability.get("cost") is not None:
                    self._check_cost_value(
                        ability.get("cost"),
                        f"ability[{index}] cost",
                        path,
                        definition_id,
                    )
        seen_ids: set[int] = set()
        for effect in self._iter_effects(raw):
            if id(effect) in seen_ids:
                continue
            seen_ids.add(id(effect))
            if effect.get("cost") is not None:
                self._check_cost_value(
                    effect.get("cost"),
                    f"effect '{effect.get('op')}' cost",
                    path,
                    definition_id,
                )

    # ------------------------------------------------------------------ entry
    def run(self) -> list[LintIssue]:
        for diagnostic in self.bundle.diagnostics:
            self.add(diagnostic.code, diagnostic.path, diagnostic.message, diagnostic.definition_id)
        self._scan_raw_items()
        if not self.text_only:
            self._check_names_and_ids()
            self._check_keywords()
            self._check_complexity()
            self._check_doctrines()
            self._check_deck_ops()
            self._check_allow_lists_and_vocab()
            self._check_each_opponent_and_cost_modifiers()
            self._check_pool_shape()
            self._check_compiled_outputs()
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
            self._scan_costs(raw, path, definition_id)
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
                raw_flags = raw.get("capability_flags")
                if raw_flags is not None:
                    if item.get("kind") == "card" and str(raw.get("type", "")) != "unit":
                        self.add(
                            "CAPABILITY_FLAG_NOT_APPLICABLE",
                            path,
                            "capability_flags are only allowed on Unit cards, Leaders, and token profiles",
                            definition_id,
                        )
                    if isinstance(raw_flags, list):
                        for raw_flag in raw_flags:
                            flag_id = str(raw_flag)
                            if flag_id not in self.launch_capability_flags:
                                self.add(
                                    "CAPABILITY_FLAG_NOT_ALLOWED",
                                    path,
                                    f"capability flag '{flag_id}' is not a launch capability flag",
                                    definition_id,
                                )
                    else:
                        self.add(
                            "CAPABILITY_FLAG_NOT_ALLOWED",
                            path,
                            "capability_flags must be a list of launch capability flag ids",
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
                raw_abilities = raw.get("abilities")
                if isinstance(raw_abilities, list):
                    for ability in raw_abilities:
                        if not isinstance(ability, dict):
                            continue
                        selectors = ability.get("selectors")
                        if isinstance(selectors, dict) and len(selectors) > MAX_SELECTORS_PER_ABILITY:
                            self.add(
                                "ABILITY_COMPLEXITY_LIMIT",
                                path,
                                f"ability declares {len(selectors)} selectors; maximum is {MAX_SELECTORS_PER_ABILITY}",
                                definition_id,
                            )

    def _scan_raw_vocabulary(self, raw: dict[str, Any], path: str, definition_id: str) -> None:
        """Closed-vocabulary checks on raw (even schema-invalid) source items."""
        ast_node_ids = {"if", "may", "choose_one", "for_each", "choose"}
        for effect in self._iter_effects(raw):
            op = str(effect.get("op", ""))
            if op in ast_node_ids:
                continue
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
                    if child not in self.launch_tokens and not self._lab_token_id(child):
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
                elif key_str == "capability" and isinstance(child, str):
                    if child not in self.launch_capability_flags:
                        self.add(
                            "CAPABILITY_FLAG_NOT_ALLOWED",
                            path,
                            f"capability '{child}' is not a launch capability flag ({sorted(self.launch_capability_flags)})",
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
                if definition_id not in self.launch_tokens and not self._lab_token_id(definition_id):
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
        if self._is_lab_scoped_id(definition_id):
            if Path(path).stem != definition_id:
                self.add(
                    "PATH_ID_MISMATCH",
                    path,
                    f"card file stem '{Path(path).stem}' must match id '{definition_id}'",
                    definition_id,
                )
            return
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
        if not self._is_lab_scoped_id(definition_id) and not definition_id.startswith(f"{prefix}_l_"):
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
        if not self._is_lab_scoped_id(definition_id) and not definition_id.startswith(f"{prefix}_d_"):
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

    # ------------------------------------------------------------------ complexity
    def _check_complexity(self) -> None:
        approved_complex_by_faction: dict[str, list[dict[str, Any]]] = {}
        for kind, definition in self._compiled_definitions():
            if kind not in ("card", "leader"):
                continue
            definition_id = str(definition["id"])
            path = self.bundle.path_by_id.get(definition_id, "")
            abilities = [
                ability
                for ability in self._abilities_for(definition)
                if not (isinstance(ability, dict) and ability.get("keyword_id"))
            ]
            keywords = definition.get("keywords", []) or []
            slots = len(abilities) + len(keywords)
            if slots > MAX_ABILITIES_PER_CARD:
                design = self.bundle.design_by_id.get(definition_id, {})
                approval = design.get("complex_approval") if isinstance(design, dict) else None
                approved = isinstance(approval, str) and approval.strip() != ""
                if not approved:
                    self.add(
                        "CARD_COMPLEXITY_LIMIT",
                        path,
                        f"{slots} ability/keyword slots exceed default complexity budget "
                        f"{MAX_ABILITIES_PER_CARD}; needs design.complex_approval",
                        definition_id,
                    )
                elif kind == "card":
                    factions = [str(f) for f in definition.get("factions", [])]
                    if len(factions) == 1:
                        approved_complex_by_faction.setdefault(factions[0], []).append(definition)
            for ability in abilities:
                if not isinstance(ability, dict):
                    continue
                selectors = ability.get("selectors", {})
                if isinstance(selectors, dict) and len(selectors) > MAX_SELECTORS_PER_ABILITY:
                    self.add(
                        "ABILITY_COMPLEXITY_LIMIT",
                        path,
                        f"ability declares {len(selectors)} selectors; maximum is {MAX_SELECTORS_PER_ABILITY}",
                        definition_id,
                    )
        for faction, cards in sorted(approved_complex_by_faction.items()):
            ordered = sorted(cards, key=lambda c: str(c["id"]))
            for card in ordered[MAX_COMPLEX_CARDS_PER_FACTION:]:
                self.add(
                    "COMPLEX_FACTION_CAP",
                    self.bundle.path_by_id.get(str(card["id"]), ""),
                    f"at most {MAX_COMPLEX_CARDS_PER_FACTION} approved complex cards per faction "
                    f"({faction} has {len(ordered)})",
                    str(card["id"]),
                )

    # ------------------------------------------------------------------ deck ops
    def _check_deck_ops(self) -> None:
        for _kind, definition in self._compiled_definitions():
            definition_id = str(definition.get("id", ""))
            path = self.bundle.path_by_id.get(definition_id, "")
            for ability in self._abilities_for(definition):
                if not isinstance(ability, dict):
                    continue
                selectors = ability.get("selectors", {})
                selectors_map = selectors if isinstance(selectors, dict) else {}
                for effect in self._iter_effects(ability):
                    if not isinstance(effect, dict):
                        continue
                    op = str(effect.get("op", ""))
                    if op not in ("look_top_select", "search_deck", "mill_cards"):
                        continue
                    if op == "mill_cards":
                        if "take" in effect or "selector" in effect:
                            self.add(
                                "DECK_OP_FIELD_INVALID",
                                path,
                                "mill_cards only accepts 'count'",
                                definition_id,
                            )
                        if not self._is_int_in_range(effect.get("count", 1), 0, 10):
                            self.add(
                                "DECK_OP_PARAM_INVALID",
                                path,
                                "mill_cards count must be an integer 0..10",
                                definition_id,
                            )
                        continue
                    if op == "search_deck" and "count" in effect:
                        self.add(
                            "DECK_OP_FIELD_INVALID",
                            path,
                            "search_deck accepts 'take' (not 'count')",
                            definition_id,
                        )
                    if op == "look_top_select" and not self._is_int_in_range(
                        effect.get("count", 1), 0, 10
                    ):
                        self.add(
                            "DECK_OP_PARAM_INVALID",
                            path,
                            "look_top_select count must be an integer 0..10",
                            definition_id,
                        )
                    if not self._is_int_in_range(effect.get("take", 1), 0, 6):
                        self.add(
                            "DECK_OP_PARAM_INVALID",
                            path,
                            f"{op} take must be an integer 0..6",
                            definition_id,
                        )
                    raw_selector = effect.get("selector", None)
                    selector: Any = None
                    if isinstance(raw_selector, str):
                        selector = selectors_map.get(raw_selector)
                    elif isinstance(raw_selector, dict):
                        selector = raw_selector
                    elif raw_selector is None:
                        continue
                    if not isinstance(selector, dict):
                        continue
                    controller = str(selector.get("controller", "self"))
                    zone = str(selector.get("zone", "deck"))
                    kinds = [str(kind) for kind in selector.get("kinds", []) or []]
                    if controller not in ("self", "owner") or zone != "deck" or "player" in kinds:
                        self.add(
                            "DECK_SELECTOR_NOT_OWNED",
                            path,
                            f"{op} selector must target the owner's own deck "
                            "(controller self/owner, zone deck, non-player)",
                            definition_id,
                        )
                    filters = selector.get("filters", [])
                    if isinstance(filters, list):
                        for raw_filter in filters:
                            if isinstance(raw_filter, str):
                                filter_id = raw_filter
                            elif isinstance(raw_filter, dict):
                                filter_id = str(raw_filter.get("id", raw_filter.get("filter", "")))
                            else:
                                filter_id = ""
                            if filter_id and filter_id not in self.launch_selector_filters:
                                self.add(
                                    "DECK_FILTER_NOT_ALLOWED",
                                    path,
                                    f"selector filter '{filter_id}' is not a closed launch selector filter",
                                    definition_id,
                                )

    # ------------------------------------------------------------------ doctrines
    @staticmethod
    def _doctrine_abilities(definition: dict[str, Any]) -> list[dict[str, Any]]:
        """Return ability specs, falling back to legacy flattened Doctrine fields."""
        raw_abilities = definition.get("abilities")
        if isinstance(raw_abilities, list) and raw_abilities:
            return [ability for ability in raw_abilities if isinstance(ability, dict)]
        fallback: list[dict[str, Any]] = []
        persistent = definition.get("persistent_effect")
        if isinstance(persistent, dict):
            effects = persistent.get("effects", [])
            if isinstance(effects, list) and effects:
                static_ability: dict[str, Any] = {"kind": "static", "effects": effects}
                if persistent.get("condition") is not None:
                    static_ability["condition"] = persistent.get("condition")
                fallback.append(static_ability)
        activated = definition.get("activated_ability")
        if isinstance(activated, dict) and activated:
            legacy_activated = dict(activated)
            if not legacy_activated.get("kind"):
                legacy_activated["kind"] = "activated"
            fallback.append(legacy_activated)
        return fallback

    @staticmethod
    def _doctrine_limits_bounded(ability: dict[str, Any]) -> bool:
        if bool(ability.get("once_per_turn", False)):
            return True
        raw_limits = ability.get("limits")
        if not isinstance(raw_limits, dict):
            return False
        for key in ("per_turn", "per_game"):
            value = raw_limits.get(key)
            if (
                isinstance(value, int)
                and not isinstance(value, bool)
                and value > 0
            ):
                return True
        return False

    def _check_doctrine_shape(
        self,
        definition_id: str,
        path: str,
        definition: dict[str, Any],
        design: dict[str, Any],
    ) -> None:
        abilities = self._doctrine_abilities(definition)
        if not abilities:
            self.add(
                "DOCTRINE_NEEDS_PASSIVE",
                path,
                "Doctrine must declare at least one passive (static or triggered) ability",
                definition_id,
            )
            return
        kinds = [str(ability.get("kind", "")) for ability in abilities]
        for kind in kinds:
            if kind not in ("static", "triggered", "activated"):
                self.add(
                    "DOCTRINE_ABILITY_KIND",
                    path,
                    f"Doctrine ability kind '{kind}' is not static, triggered, or activated",
                    definition_id,
                )
        complex_approval = design.get("complex_approval") if isinstance(design, dict) else None
        if (
            len(abilities) > MAX_ABILITIES_PER_CARD
            and (not isinstance(complex_approval, str) or not complex_approval.strip())
        ):
            self.add(
                "DOCTRINE_ABILITY_LIMIT",
                path,
                f"Doctrine has {len(abilities)} abilities; default maximum is {MAX_ABILITIES_PER_CARD} "
                "without design.complex_approval",
                definition_id,
            )
        if not any(kind in ("static", "triggered") for kind in kinds):
            self.add(
                "DOCTRINE_NEEDS_PASSIVE",
                path,
                "Doctrine must have at least one passive (static or triggered) ability",
                definition_id,
            )
        activated = [
            ability for ability in abilities if str(ability.get("kind", "")) == "activated"
        ]
        if len(activated) > 1:
            self.add(
                "DOCTRINE_ACTIVATED_LIMIT",
                path,
                f"Doctrine has {len(activated)} activated abilities; maximum is 1",
                definition_id,
            )
        for ability in activated:
            if not self._doctrine_limits_bounded(ability):
                self.add(
                    "DOCTRINE_ACTIVATED_LIMIT",
                    path,
                    "activated Doctrine ability must be bounded by once_per_turn or explicit limits",
                    definition_id,
                )
        for ability in abilities:
            if str(ability.get("kind", "")) != "static":
                continue
            selectors = ability.get("selectors")
            selectors_map = selectors if isinstance(selectors, dict) else {}
            effects = ability.get("effects", [])
            if not isinstance(effects, list) or not effects:
                self.add(
                    "DOCTRINE_STATIC_SHAPE",
                    path,
                    "static Doctrine ability requires continuous modify_stats/grant_capability effects with while_source_on_battlefield",
                    definition_id,
                )
                continue
            for effect in effects:
                if not isinstance(effect, dict):
                    self.add(
                        "DOCTRINE_STATIC_SHAPE",
                        path,
                        "static Doctrine ability effects must be objects",
                        definition_id,
                    )
                    continue
                op = str(effect.get("op", ""))
                duration = str(effect.get("duration", "until_end_of_turn"))
                if op not in ("modify_stats", "grant_capability") or duration != "while_source_on_battlefield":
                    self.add(
                        "DOCTRINE_STATIC_SHAPE",
                        path,
                        "static Doctrine abilities must use modify_stats or grant_capability with duration "
                        "while_source_on_battlefield",
                        definition_id,
                    )
                    continue
                selector_ref = effect.get("selector")
                selector = (
                    selectors_map.get(str(selector_ref))
                    if isinstance(selector_ref, str)
                    else None
                )
                if not isinstance(selector, dict):
                    self.add(
                        "DOCTRINE_STATIC_SHAPE",
                        path,
                        "static Doctrine continuous effect must reference a named selector slot",
                        definition_id,
                    )
                    continue
                kinds_list = [str(kind) for kind in selector.get("kinds", []) or []]
                if str(selector.get("controller", "")) != "friendly" or not any(
                    kind in ("unit", "leader") for kind in kinds_list
                ):
                    self.add(
                        "DOCTRINE_STATIC_SHAPE",
                        path,
                        "static Doctrine continuous effect selector must target friendly units or leaders",
                        definition_id,
                    )

    def _check_doctrines(self) -> None:
        checked_ids: set[str] = set()
        for doctrine in self.bundle.doctrines:
            definition_id = str(doctrine.get("id", ""))
            checked_ids.add(definition_id)
            path = self.bundle.path_by_id.get(definition_id, "")
            design = self.bundle.design_by_id.get(definition_id, {})
            self._check_doctrine_shape(definition_id, path, doctrine, design)
        # Fallback for raw Doctrine definitions that did not compile (for example
        # schema-invalid legacy flattened fields or partial test fixtures).
        for item in self._raw_items():
            if str(item.get("kind", "")) != "doctrine":
                continue
            raw = item.get("data")
            if not isinstance(raw, dict):
                continue
            definition_id = str(raw.get("id", ""))
            if definition_id in checked_ids:
                continue
            design = raw.get("design") if isinstance(raw.get("design"), dict) else {}
            self._check_doctrine_shape(
                definition_id, str(item.get("path", "")), raw, design
            )

    # ------------------------------------------------------------------ pool shape
    def _pool_shape_enabled(self) -> tuple[bool, str]:
        if self.profile == "lab" and self.pool_shape_override is None:
            return False, "lab_profile"
        targets = self.bundle.pool_targets
        if not isinstance(targets, dict):
            return False, "no_pool_targets"
        if self.pool_shape_override is not None:
            return bool(self.pool_shape_override), "override"
        cards_total = targets.get("cards_total", {})
        min_total = 0
        if isinstance(cards_total, dict):
            min_total = int(cards_total.get("min", 0) or 0)
        if min_total > 0:
            cards = [
                c
                for c in self.bundle.cards
                if self.bundle.status_by_id.get(str(c.get("id", "")), "") != "archived"
            ]
            return len(cards) >= min_total, "complete_pool" if len(cards) >= min_total else "partial_pool"
        return True, "complete_pool"

    @staticmethod
    def _card_factions(card_def: dict[str, Any]) -> list[str]:
        raw = card_def.get("factions", [])
        if not isinstance(raw, list):
            return []
        return [str(item) for item in raw]

    def _check_pool_shape(self) -> None:
        if self.card_id is not None:
            return
        enabled, reason = self._pool_shape_enabled()
        if not enabled:
            self.pool_shape_report = {"checked": False, "reason": reason}
            return
        targets = self.bundle.pool_targets
        if not isinstance(targets, dict):
            self.pool_shape_report = {"checked": False, "reason": "no_pool_targets"}
            return
        cards = [
            c
            for c in self.bundle.cards
            if self.bundle.status_by_id.get(str(c.get("id", "")), "") != "archived"
        ]
        check_path = f"data/generations/{self.generation_id}/source/set.yaml"
        report: dict[str, Any] = {
            "checked": True,
            "cards": len(cards),
            "per_faction": {},
            "cross_exemplars": {},
        }
        cards_total = targets.get("cards_total")
        if isinstance(cards_total, dict):
            minimum = int(cards_total.get("min", 0) or 0)
            maximum = cards_total.get("max")
            if len(cards) < minimum:
                self.add(
                    "POOL_TOTAL_CARDS",
                    check_path,
                    f"pool has {len(cards)} non-archived cards; minimum is {minimum}",
                )
            if maximum is not None and len(cards) > int(maximum):
                self.add(
                    "POOL_TOTAL_CARDS",
                    check_path,
                    f"pool has {len(cards)} non-archived cards; maximum is {int(maximum)}",
                )
        per_faction_cards = targets.get("per_faction_cards")
        units_min = int(targets.get("per_faction_units_min", 0) or 0)
        non_units_min = int(targets.get("per_faction_non_units_min", 0) or 0)
        non_unit_types_min = int(targets.get("per_faction_non_unit_types_min", 0) or 0)
        unit_share_min = float(targets.get("unit_share_min", 0.0) or 0.0)
        tier_unit_share_min = float(targets.get("tier_unit_share_min", 0.0) or 0.0)
        non_unit_type_cap = targets.get("non_unit_type_share_max")
        tier_unit_floors = targets.get("tier_unit_floors", {})
        if not isinstance(tier_unit_floors, dict):
            tier_unit_floors = {}
        tier_non_unit_floors = targets.get("tier_non_unit_floors", {})
        if not isinstance(tier_non_unit_floors, dict):
            tier_non_unit_floors = {}
        tier_targets = targets.get("tier_share_targets", {})
        if not isinstance(tier_targets, dict):
            tier_targets = {}
        tier_names = sorted(
            {str(k) for k in tier_unit_floors}
            | {str(k) for k in tier_non_unit_floors}
            | {str(k) for k in tier_targets}
        )
        faction_order = list(content_compile.FACTION_ORDER)
        for faction in faction_order:
            faction_cards = [
                c for c in cards if self._card_factions(c) == [faction]
            ]
            total_f = len(faction_cards)
            unit_cards = [c for c in faction_cards if str(c.get("type", "")) == "unit"]
            non_unit_cards = [c for c in faction_cards if str(c.get("type", "")) != "unit"]
            type_counts: dict[str, int] = {}
            for card in non_unit_cards:
                card_type = str(card.get("type", ""))
                type_counts[card_type] = type_counts.get(card_type, 0) + 1
            tier_counts: dict[str, int] = {}
            tier_unit_counts: dict[str, int] = {}
            tier_non_unit_counts: dict[str, int] = {}
            for card in faction_cards:
                tier_id = str(card.get("tier", ""))
                tier_counts[tier_id] = tier_counts.get(tier_id, 0) + 1
                if str(card.get("type", "")) == "unit":
                    tier_unit_counts[tier_id] = tier_unit_counts.get(tier_id, 0) + 1
                else:
                    tier_non_unit_counts[tier_id] = tier_non_unit_counts.get(tier_id, 0) + 1
            report["per_faction"][faction] = {
                "total": total_f,
                "units": len(unit_cards),
                "non_units": len(non_unit_cards),
                "non_unit_types": sorted(type_counts),
                "tier_counts": tier_counts,
            }
            if isinstance(per_faction_cards, dict):
                f_min = int(per_faction_cards.get("min", 0) or 0)
                f_max = per_faction_cards.get("max")
                if total_f < f_min:
                    self.add(
                        "POOL_FACTION_CARDS",
                        check_path,
                        f"{faction}: {total_f} cards below per-faction minimum {f_min}",
                    )
                if f_max is not None and total_f > int(f_max):
                    self.add(
                        "POOL_FACTION_CARDS",
                        check_path,
                        f"{faction}: {total_f} cards above per-faction maximum {int(f_max)}",
                    )
            if len(unit_cards) < units_min:
                self.add(
                    "POOL_FACTION_UNITS_MIN",
                    check_path,
                    f"{faction}: {len(unit_cards)} Unit designs below minimum {units_min}",
                )
            if len(non_unit_cards) < non_units_min:
                self.add(
                    "POOL_FACTION_NON_UNITS_MIN",
                    check_path,
                    f"{faction}: {len(non_unit_cards)} non-Unit designs below minimum {non_units_min}",
                )
            if len(type_counts) < non_unit_types_min:
                self.add(
                    "POOL_FACTION_NON_UNIT_TYPES_MIN",
                    check_path,
                    f"{faction}: {len(type_counts)} non-Unit types below minimum {non_unit_types_min}",
                )
            if total_f > 0 and unit_share_min > 0.0:
                share = float(len(unit_cards)) / float(total_f)
                if share + 1e-9 < unit_share_min:
                    self.add(
                        "POOL_UNIT_SHARE_MIN",
                        check_path,
                        f"{faction}: Units are {share:.3f} of pool designs; minimum is {unit_share_min:.3f}",
                    )
            if non_unit_type_cap is not None and total_f > 0:
                cap_value = float(non_unit_type_cap)
                for card_type, count in sorted(type_counts.items()):
                    share_t = float(count) / float(total_f)
                    if share_t > cap_value + 1e-9:
                        self.add(
                            "POOL_NON_UNIT_TYPE_CAP",
                            check_path,
                            f"{faction}: non-Unit type '{card_type}' is {share_t:.3f} of pool designs; maximum is {cap_value:.3f}",
                        )
            for tier_id in tier_names:
                tier_total = int(tier_counts.get(tier_id, 0))
                tier_units = int(tier_unit_counts.get(tier_id, 0))
                tier_non_units = int(tier_non_unit_counts.get(tier_id, 0))
                unit_floor = int(tier_unit_floors.get(tier_id, 0) or 0)
                non_unit_floor = int(tier_non_unit_floors.get(tier_id, 0) or 0)
                if tier_units < unit_floor:
                    self.add(
                        "POOL_TIER_UNIT_FLOOR",
                        check_path,
                        f"{faction}: {tier_id} has {tier_units} Unit designs below floor {unit_floor}",
                    )
                if tier_non_units < non_unit_floor:
                    self.add(
                        "POOL_TIER_NON_UNIT_FLOOR",
                        check_path,
                        f"{faction}: {tier_id} has {tier_non_units} non-Unit designs below floor {non_unit_floor}",
                    )
                if tier_total > 0 and tier_unit_share_min > 0.0:
                    tier_share = float(tier_units) / float(tier_total)
                    if tier_share + 1e-9 < tier_unit_share_min:
                        self.add(
                            "POOL_TIER_UNIT_SHARE_MIN",
                            check_path,
                            f"{faction}: {tier_id} Units are {tier_share:.3f} of tier designs; minimum is {tier_unit_share_min:.3f}",
                        )
        leaders_target = int(targets.get("leaders_per_faction", 0) or 0)
        doctrines_target = int(targets.get("doctrines_per_faction", 0) or 0)
        if leaders_target > 0 or doctrines_target > 0:
            for kind, items, target, code in (
                ("leader", self.bundle.leaders, leaders_target, "POOL_FACTION_LEADERS_MIN"),
                ("doctrine", self.bundle.doctrines, doctrines_target, "POOL_FACTION_DOCTRINES_MIN"),
            ):
                if target <= 0:
                    continue
                for faction in faction_order:
                    count = sum(
                        1
                        for item in items
                        if str(item.get("faction", "")) == faction
                        and self.bundle.status_by_id.get(str(item.get("id", "")), "") != "archived"
                    )
                    if count < target:
                        self.add(
                            code,
                            check_path,
                            f"{faction}: {count} {kind} definitions below target {target}",
                        )
        if tier_targets and cards:
            tolerance = float(targets.get("tier_share_tolerance", 0.1) or 0.1)
            overall_tier_counts: dict[str, int] = {}
            for card in cards:
                tier_id = str(card.get("tier", ""))
                overall_tier_counts[tier_id] = overall_tier_counts.get(tier_id, 0) + 1
            for tier_id, target_share in sorted(tier_targets.items()):
                actual = float(overall_tier_counts.get(str(tier_id), 0)) / float(len(cards))
                if abs(actual - float(target_share)) > tolerance + 1e-9:
                    self.add(
                        "POOL_TIER_SHARE",
                        check_path,
                        f"overall {tier_id} share {actual:.3f} outside target {float(target_share):.3f} +/- {tolerance:.3f}",
                    )
        keyword_cards_min = int(targets.get("keyword_cards_min", 0) or 0)
        cross_exemplars_min = int(targets.get("cross_exemplars_min", 0) or 0)
        compiled_keyword_ids = {str(kw.get("id", "")) for kw in self.bundle.keywords}
        cross_covered: list[str] = []
        for keyword_id in sorted(self.launch_keywords):
            registry_entry = self.keywords_registry.get(keyword_id, {})
            keyword_name = str(registry_entry.get("display_name", keyword_id))
            kw_path = self.bundle.path_by_id.get(keyword_id, f"keywords/{keyword_id}.yaml")
            if keyword_id not in compiled_keyword_ids:
                self.add(
                    "KEYWORD_DEFINITION_MISSING",
                    kw_path,
                    f"launch keyword '{keyword_id}' has no source definition",
                    keyword_id,
                )
            flagship = str(registry_entry.get("flagship", "") or "")
            cards_with_keyword = []
            for card in cards:
                refs = card.get("keywords", [])
                if not isinstance(refs, list):
                    continue
                if any(isinstance(ref, dict) and str(ref.get("id", "")) == keyword_id for ref in refs):
                    cards_with_keyword.append(card)
            if len(cards_with_keyword) < keyword_cards_min:
                self.add(
                    "KEYWORD_CARD_MIN",
                    kw_path,
                    f"launch keyword '{keyword_id}' appears on {len(cards_with_keyword)} card(s); minimum is {keyword_cards_min}",
                    keyword_id,
                )
            off_faction_cards = [
                card
                for card in cards_with_keyword
                if flagship != "" and flagship not in self._card_factions(card)
            ]
            if off_faction_cards:
                cross_covered.append(keyword_id)
            elif str(registry_entry.get("cross_status", "")) == "required_alpha":
                self.add(
                    "CROSS_EXEMPLAR_MISSING",
                    kw_path,
                    f"launch keyword '{keyword_name}' has no off-faction ({flagship} flagship) cross-exemplar card",
                    keyword_id,
                )
            report["cross_exemplars"][keyword_id] = {
                "cards": len(cards_with_keyword),
                "off_faction_cards": len(off_faction_cards),
            }
        report["cross_exemplar_keywords"] = sorted(cross_covered)
        if cross_exemplars_min > 0 and len(cross_covered) < cross_exemplars_min:
            self.add(
                "CROSS_EXEMPLAR_ALPHA_MIN",
                check_path,
                f"{len(cross_covered)} launch keywords have an off-faction exemplar; minimum is {cross_exemplars_min}",
            )
        self.pool_shape_report = report

    def _check_compiled_outputs(self) -> None:
        if self.card_id is not None or self.bundle.diagnostics:
            return
        compiled_dir = content_compile.compiled_dir(self.root, self.generation_id)
        if not compiled_dir.is_dir():
            return
        try:
            files = content_compile.build_compiled_outputs(self.bundle)
        except Exception as exc:  # pragma: no cover - defensive
            self.add("COMPILED_OUTPUT_STALE", str(compiled_dir), f"could not rebuild compiled outputs: {exc}")
            return
        for problem in content_compile.check_compiled_outputs(
            self.root, self.generation_id, files
        ):
            path = problem.split(":", 1)[0]
            self.add("COMPILED_OUTPUT_STALE", path, problem)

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
            cost_component_types = {
                str(component.get("type", ""))
                for component in self._iter_cost_components(definition)
            }
            has_lose_life = "lose_life" in ops or "lose_life" in cost_component_types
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
            # Cost phrase drift (cards, Leaders, Doctrines with derived or authored ability costs).
            if kind in ("card", "leader", "doctrine"):
                expected_clauses: set[str] = set()
                expected_clauses_lower: set[str] = set()
                for ability in self._abilities_for(definition):
                    if not isinstance(ability, dict):
                        continue
                    selectors = ability.get("selectors", {})
                    if not isinstance(selectors, dict):
                        selectors = {}
                    cost = ability.get("cost")
                    if isinstance(cost, dict):
                        phrase = content_compile.render_cost_phrase(cost, selectors)
                        clause = f"Pay {phrase}"
                        expected_clauses.add(clause)
                        expected_clauses_lower.add(clause.lower())
                        if clause not in text:
                            self.add(
                                "TEXT_COST_MISMATCH",
                                path,
                                f"rules text is missing generated cost phrase '{clause}'",
                                definition_id,
                            )
                    elif isinstance(cost, list):
                        clause = content_compile.render_cost_clause(cost, selectors)
                        if clause:
                            expected_clauses.add(clause)
                            expected_clauses_lower.add(clause.lower())
                            if clause not in text:
                                self.add(
                                    "TEXT_COST_MISMATCH",
                                    path,
                                    f"rules text is missing generated cost phrase '{clause}'",
                                    definition_id,
                                )
                    if ability.get("keyword_id"):
                        continue
                    for effect in self._iter_effects(ability):
                        effect_cost = effect.get("cost")
                        if not isinstance(effect_cost, (dict, list)):
                            continue
                        clause = content_compile.render_cost_clause(effect_cost, selectors)
                        if not clause:
                            continue
                        expected_clauses.add(clause)
                        expected_clauses_lower.add(clause.lower())
                        if clause.lower() not in text.lower():
                            self.add(
                                "TEXT_COST_MISMATCH",
                                path,
                                f"rules text is missing optional cost phrase '{clause}'",
                                definition_id,
                            )
                for match in COST_CLAUSE_RE.finditer(text):
                    clause = match.group(1).strip()
                    if clause in expected_clauses or clause.lower() in expected_clauses_lower:
                        continue
                    self.add(
                        "TEXT_COST_MISMATCH",
                        path,
                        f"rules text cost phrase '{clause}' does not match any ability or optional cost",
                        definition_id,
                    )


def lint_source(
    root: Path = REPO_ROOT,
    generation_id: str = DEFAULT_GENERATION,
    *,
    card_id: str | None = None,
    text_only: bool = False,
    pool_shape: bool | None = None,
    profile: str = "release",
    bundle: content_compile.SourceBundle | None = None,
) -> list[LintIssue]:
    """Return deterministic sorted lint issues for the YAML source tree."""
    linter = ContentLinter(
        root,
        generation_id,
        card_id=card_id,
        text_only=text_only,
        pool_shape=pool_shape,
        profile=profile,
        bundle=bundle,
    )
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
    parser.add_argument(
        "--lab",
        action="store_true",
        help="Use the mechanic lab lint profile (skips gen-01 pool-shape/count/kinds targets; lab_* ids allowed).",
    )
    pool_group = parser.add_mutually_exclusive_group()
    pool_group.add_argument(
        "--pool-shape",
        action="store_true",
        help="Force pool-shape/cross-exemplar checks even for a partial pool.",
    )
    pool_group.add_argument(
        "--no-pool-shape",
        action="store_true",
        help="Skip pool-shape/cross-exemplar checks.",
    )
    args = parser.parse_args(argv)
    root = args.root.resolve()
    pool_override: bool | None = None
    if args.pool_shape:
        pool_override = True
    elif args.no_pool_shape:
        pool_override = False
    profile = "lab" if args.lab else "release"
    linter = ContentLinter(
        root, args.generation, card_id=args.card, pool_shape=pool_override, profile=profile
    )
    issues = linter.run()
    if issues:
        print(f"Content lint failed with {len(issues)} issue(s):", file=sys.stderr)
        for issue in issues:
            print(f"  {issue.render()}", file=sys.stderr)
        return 1
    bundle = linter.bundle
    pool_note = ""
    if linter.pool_shape_report.get("checked"):
        pool_note = (
            f" Pool shape checked ({linter.pool_shape_report.get('cards', 0)} cards, "
            f"{len(linter.pool_shape_report.get('cross_exemplar_keywords', []))} cross-exemplar keywords)."
        )
    elif profile == "lab":
        pool_note = f" Profile=lab ({linter.pool_shape_report.get('reason', 'pool shape skipped')})."
    print(
        "Content lint passed: "
        f"{len(bundle.cards)} card(s), {len(bundle.leaders)} leader(s), "
        f"{len(bundle.doctrines)} doctrine(s), {len(bundle.keywords)} keyword(s), "
        f"{len(bundle.tokens)} token(s), 0 issue(s).{pool_note}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
