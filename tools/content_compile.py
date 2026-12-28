#!/usr/bin/env python3
"""Compile declarative Gen-1 YAML content source into canonical schema-v2 JSON.

The human-authored source of truth lives under
``data/generations/<generation>/source/`` (D-16 accepted) for live/release
generations and under ``data/lab/source/`` for the isolated mechanic lab lane
(generation id ``lab-*``; compiled to ``data/lab/compiled/``). This tool is a thin,
deterministic compiler -- it is not a scripting language: no expressions,
conditionals, macros, or arbitrary fragments are accepted. It:

- validates every YAML source file against ``data/schemas/source/*.schema.json``
  (strict YAML loading: no duplicate keys, no anchors/aliases, no custom tags);
- applies closed defaults/boilerplate (schema_version, generation, tags,
  selector defaults, keyword params, ability timing);
- derives printed ``cost``/``mana_value`` and activated ability costs from the
  shared deterministic cost model (``tools/card_cost.py``) so costs are never
  hand-authored;
- generates keyword reminder lines, cost phrases, and deterministic rules text
  for renderable abilities; optional hand-authored ``rules_text`` is allowed for
  unique abilities and lint-checked by ``tools/content_lint.py``;
- filters lifecycle status: only ``accepted`` entries enter the compiled
  runtime pool; ``draft``/``experimental`` compile into the dev bundle and
  manifest only; ``archived`` entries are recorded but excluded from pools;
- writes deterministic per-faction canonical JSON to
  ``data/generations/<generation>/compiled/{runtime,dev}/...`` plus
  ``manifest.json`` (RESET-07 contract: source hash, content hash, content
  fingerprint, counts, active pool, entries) and ``design-index.json``.

Live legacy v1 content (``data/generations/gen-01/cards/*.json`` etc.) is never
touched; the reset compiler output stays isolated until cutover.

Usage:
    python tools/content_compile.py compile
    python tools/content_compile.py compile --check
    python tools/content_compile.py --check
    python tools/content_compile.py compile --card gov_u_tax_assessor
    python tools/content_compile.py format
    python tools/content_compile.py format --check
    python tools/content_compile.py --root path/to/repo compile

Exit codes: 0 success, 1 compile/lint/stale-source error, 2 usage error.
"""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Iterable

try:
    import yaml
except ImportError as exc:  # pragma: no cover - dependency not installed
    print(
        "ERROR: PyYAML is required for the YAML source compiler. "
        "Install tooling with: python -m pip install -r tools/requirements-dev.txt",
        file=sys.stderr,
    )
    raise SystemExit(1) from exc

from jsonschema import Draft202012Validator
from jsonschema.exceptions import SchemaError
from referencing import Registry, Resource
from referencing.jsonschema import DRAFT202012

import build_manifest
import card_cost
import content_io
import legacy_v2_compiler
import validate_content

REPO_ROOT = Path(__file__).resolve().parent.parent
GENERATION_ID = "gen-01"
SOURCE_SCHEMA_BASE = "https://schemas.iron-charter.invalid/source/"
SOURCE_SCHEMA_NAMES = ("common", "card", "keyword", "token", "leader", "doctrine", "deck", "set")
COMPILER_ID = "content_compile"
COMPILER_VERSION = "1"
DEFAULT_RULES_VERSION = "0.2-reset"
ALL_STATUSES = ("draft", "experimental", "accepted", "archived")
DEFAULT_ACTIVE_STATUSES = ("accepted",)
DEFAULT_DEV_STATUSES = ("accepted", "experimental", "draft")
FACTION_ORDER = ("industry", "military", "commerce", "government", "underworld")
FACTION_PREFIXES = {
    "industry": "ind",
    "military": "mil",
    "commerce": "com",
    "government": "gov",
    "underworld": "und",
}
FACTION_DISPLAY = {
    "industry": "Industry",
    "military": "Military",
    "commerce": "Commerce",
    "government": "Government",
    "underworld": "Underworld",
}
TYPE_LETTERS = {"unit": "u", "infrastructure": "i", "directive": "x", "operation": "o"}
SOURCE_KIND_DIRS = {
    "keywords": "keyword",
    "tokens": "token",
    "leaders": "leader",
    "doctrines": "doctrine",
}
EFFECT_FIELD_ORDER = (
    "op",
    "node",
    "selector",
    "amount",
    "count",
    "take",
    "faction",
    "token",
    "counter",
    "status",
    "capability",
    "cause",
    "power",
    "toughness",
    "duration",
    "destination",
    "counter",
    "status",
    "source",
    "controller",
    "up_to",
    "direction",
    "then",
    "else",
    "body",
    "modes",
    "cost",
    "condition",
    "min",
    "max",
    "optional",
    "prompt",
    "purpose",
    "store",
    "as",
    "target_from",
    "description",
)
PLACEHOLDER_RE = re.compile(r"^-?\{([a-z][a-z0-9_]*)\}$")
ANY_PLACEHOLDER_RE = re.compile(r"\{([a-z][a-z0-9_]*)\}")
PLACEHOLDER_VALUE_FIELDS = ("amount", "count", "power", "toughness")
COST_COMPONENT_TYPES = frozenset(
    {
        "resources",
        "commit",
        "sacrifice",
        "discard",
        "exile",
        "lose_life",
        "spend_counter",
        "remove_counter",
    }
)
_COST_COMPONENT_FIELD_ORDER = {
    "resources": ("type", "generic", "pips"),
    "commit": ("type", "target"),
    "sacrifice": ("type", "target"),
    "discard": ("type", "selector"),
    "exile": ("type", "selector"),
    "lose_life": ("type", "amount", "player"),
    "spend_counter": ("type", "counter", "amount", "player"),
    "remove_counter": ("type", "counter", "amount", "target"),
}
# Mirrors CostTargets.LEGACY_SELECTOR_ALIASES plus the implicit source refs.
COST_SELECTOR_ALIASES = frozenset(
    {
        "self",
        "source",
        "friendly_unit",
        "friendly_leader",
        "friendly_permanent",
        "friendly_infrastructure",
        "opposing_unit",
        "opposing_infrastructure",
        "any_unit",
        "any_permanent",
        "own_hand",
        "own_graveyard",
        "own_graveyard_card",
        "opposing_graveyard_card",
        "own_processed",
        "opposing_processed",
    }
)

# Trigger-requiring/effect rules shared with validate_content.
TARGET_REQUIRING_OPS = validate_content.TARGET_REQUIRING_OPS

_EVENT_REGISTRY: dict[str, Any] | None = None


def _canonical_event_name(name: str, subject_kind: str = "") -> str:
    """Map compiler-only legacy event aliases to canonical launch events (LEX 5.2)."""
    global _EVENT_REGISTRY
    import vocabulary_registry as vr

    if _EVENT_REGISTRY is None:
        _EVENT_REGISTRY = vr.load_registry()
    return vr.canonical_event_name(_EVENT_REGISTRY, name, subject_kind)


class SourceYamlError(ValueError):
    """Raised when a YAML source file cannot be loaded strictly."""

    def __init__(self, message: str, code: str = "YAML_PARSE_ERROR") -> None:
        super().__init__(message)
        self.code = code


@dataclass(frozen=True)
class Diagnostic:
    code: str
    path: str
    message: str
    definition_id: str = ""

    def render(self) -> str:
        where = self.path
        if self.definition_id:
            where = f"{where} [{self.definition_id}]"
        return f"[{self.code}] {where}: {self.message}"


@dataclass
class SourceBundle:
    root: Path
    generation_id: str
    set_data: dict[str, Any]
    generation_def: dict[str, Any]
    faction_defs: list[dict[str, Any]]
    tier_defs: list[dict[str, Any]]
    sets: list[dict[str, Any]]
    policy: dict[str, Any]
    pool_targets: dict[str, Any] | None
    keywords: list[dict[str, Any]]
    tokens: list[dict[str, Any]]
    leaders: list[dict[str, Any]]
    doctrines: list[dict[str, Any]]
    cards: list[dict[str, Any]]
    decks: list[dict[str, Any]]
    raw_items: list[dict[str, Any]] = field(default_factory=list)
    compiled_by_id: dict[str, dict[str, Any]] = field(default_factory=dict)
    kind_by_id: dict[str, str] = field(default_factory=dict)
    path_by_id: dict[str, str] = field(default_factory=dict)
    status_by_id: dict[str, str] = field(default_factory=dict)
    set_by_id: dict[str, str] = field(default_factory=dict)
    design_by_id: dict[str, dict[str, Any]] = field(default_factory=dict)
    keyword_sources: dict[str, dict[str, Any]] = field(default_factory=dict)
    reminder_templates: dict[str, str] = field(default_factory=dict)
    keyword_params: dict[str, dict[str, Any]] = field(default_factory=dict)
    token_display: dict[str, dict[str, Any]] = field(default_factory=dict)
    deck_ids: dict[int, str] = field(default_factory=dict)
    deck_status: dict[str, str] = field(default_factory=dict)
    archived_records: dict[str, dict[str, Any]] = field(default_factory=dict)
    diagnostics: list[Diagnostic] = field(default_factory=list)

    def add(self, code: str, path: str, message: str, definition_id: str = "") -> None:
        self.diagnostics.append(Diagnostic(code, path, message, definition_id))

    @property
    def active_statuses(self) -> tuple[str, ...]:
        return tuple(self.policy["active_statuses"])

    @property
    def dev_statuses(self) -> tuple[str, ...]:
        return tuple(self.policy["dev_statuses"])

    @property
    def rules_version(self) -> str:
        return str(self.policy["rules_version"])


# ---------------------------------------------------------------------------
# Paths & YAML strict loading
# ---------------------------------------------------------------------------


LAB_GENERATION_PREFIX = "lab-"


def is_lab_generation(generation_id: str) -> bool:
    """True for the opt-in mechanic lab lane generation ids (e.g. ``lab-01``)."""
    return str(generation_id).startswith(LAB_GENERATION_PREFIX)


def generation_dir(root: Path, generation_id: str = GENERATION_ID) -> Path:
    # The lab lane lives at data/lab/ so live content validation, manifest
    # builders, site generation, and gen-01 pool/hash checks never scan it.
    if is_lab_generation(generation_id):
        return Path(root) / "data" / "lab"
    return Path(root) / "data" / "generations" / generation_id


def source_dir(root: Path, generation_id: str = GENERATION_ID) -> Path:
    return generation_dir(root, generation_id) / "source"


def compiled_dir(root: Path, generation_id: str = GENERATION_ID) -> Path:
    return generation_dir(root, generation_id) / "compiled"


def _rel(root: Path, path: Path) -> str:
    try:
        return path.resolve().relative_to(Path(root).resolve()).as_posix()
    except ValueError:
        return str(path)


def _format_yaml_error(exc: yaml.YAMLError) -> str:
    mark = getattr(exc, "problem_mark", None)
    problem = getattr(exc, "problem", None) or str(exc)
    if mark is not None:
        return f"{problem} (line {mark.line + 1}, column {mark.column + 1})"
    return str(exc)


# Prefer libyaml's C parser when available (same safe semantics, ~10x faster).
_BASE_SAFE_LOADER = getattr(yaml, "CSafeLoader", yaml.SafeLoader)


class _StrictLoader(_BASE_SAFE_LOADER):
    """SafeLoader that rejects duplicate mapping keys."""


def _construct_mapping_strict(loader: _StrictLoader, node: yaml.MappingNode, deep: bool = False) -> dict[str, Any]:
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


_StrictLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _construct_mapping_strict)


def load_yaml_text(text: str) -> Any:
    """Parse YAML text strictly (no aliases/anchors, no duplicate keys)."""
    try:
        for event in yaml.parse(text, Loader=_BASE_SAFE_LOADER):
            if isinstance(event, yaml.AliasEvent):
                raise SourceYamlError(
                    "YAML anchors/aliases are not allowed in source files",
                    code="YAML_ALIAS_NOT_ALLOWED",
                )
    except SourceYamlError:
        raise
    except yaml.YAMLError as exc:
        raise SourceYamlError(_format_yaml_error(exc), code="YAML_PARSE_ERROR") from exc
    try:
        return yaml.load(text, Loader=_StrictLoader)
    except yaml.constructor.ConstructorError as exc:
        message = str(exc)
        code = "DUPLICATE_KEY" if "duplicate mapping key" in message else "YAML_PARSE_ERROR"
        raise SourceYamlError(_format_yaml_error(exc), code=code) from exc
    except yaml.YAMLError as exc:
        raise SourceYamlError(_format_yaml_error(exc), code="YAML_PARSE_ERROR") from exc


def load_yaml_file(path: Path) -> Any:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise SourceYamlError(f"could not read source file: {exc}", code="SOURCE_READ_ERROR") from exc
    return load_yaml_text(text)


def dump_yaml_text(value: Any) -> str:
    """Canonical YAML text for source files (stable key order, no line wrapping).

    PyYAML does not preserve comments; source comments are intentionally not
    part of the canonical format (design rationale lives in the ``design``
    metadata block). ``format`` is idempotent for canonical files.
    """
    return yaml.safe_dump(
        value,
        sort_keys=False,
        allow_unicode=True,
        default_flow_style=False,
        width=10000,
    )


# ---------------------------------------------------------------------------
# Source JSON Schemas
# ---------------------------------------------------------------------------


_SOURCE_SCHEMA_CACHE: dict[str, tuple[dict[str, Draft202012Validator], list[str]]] = {}
_COMPILED_VALIDATOR_CACHE: dict[str, validate_content.ContentValidator] = {}


def _dir_content_key(directory: Path) -> str:
    """Content-only cache key (shared across temp copies with identical schemas)."""
    digest = hashlib.sha256()
    if directory.is_dir():
        for path in sorted(
            (p for p in directory.rglob("*") if p.is_file()),
            key=lambda p: p.relative_to(directory).as_posix(),
        ):
            digest.update(path.relative_to(directory).as_posix().encode("utf-8"))
            digest.update(b"\0")
            digest.update(path.read_bytes())
            digest.update(b"\0")
    return digest.hexdigest()


def load_source_schemas(root: Path) -> tuple[dict[str, Draft202012Validator], list[str]]:
    schema_dir = Path(root) / "data" / "schemas" / "source"
    if not schema_dir.is_dir():
        return {}, [f"{_rel(root, schema_dir)}: source schema directory not found"]
    cache_key = _dir_content_key(schema_dir)
    cached = _SOURCE_SCHEMA_CACHE.get(cache_key)
    if cached is not None:
        return cached
    errors: list[str] = []
    resources: list[tuple[str, Resource[Any]]] = []
    schemas: dict[str, dict[str, Any]] = {}
    for name in SOURCE_SCHEMA_NAMES:
        path = schema_dir / f"{name}.schema.json"
        try:
            schema = json.loads(path.read_text(encoding="utf-8"))
        except OSError as exc:
            errors.append(f"{_rel(root, path)}: could not read schema: {exc}")
            continue
        except json.JSONDecodeError as exc:
            errors.append(f"{_rel(root, path)}: invalid JSON: {exc.msg}")
            continue
        if not isinstance(schema, dict):
            errors.append(f"{_rel(root, path)}: schema root must be an object")
            continue
        try:
            Draft202012Validator.check_schema(schema)
        except SchemaError as exc:
            errors.append(f"{_rel(root, path)}: invalid JSON Schema: {exc.message}")
            continue
        expected_id = f"{SOURCE_SCHEMA_BASE}{name}.schema.json"
        if schema.get("$id") != expected_id:
            errors.append(
                f"{_rel(root, path)}: $id must be {expected_id!r}, got {schema.get('$id')!r}"
            )
            continue
        schemas[name] = schema
        resources.append(
            (expected_id, Resource.from_contents(schema, default_specification=DRAFT202012))
        )
    if errors:
        return {}, errors
    registry: Registry[Any] = Registry().with_resources(resources)
    validators = {
        name: Draft202012Validator(schema, registry=registry) for name, schema in schemas.items()
    }
    result = (validators, [])
    _SOURCE_SCHEMA_CACHE[cache_key] = result
    return result


def _format_path(parts: Iterable[Any]) -> str:
    out = "$"
    for part in parts:
        if isinstance(part, int):
            out += f"[{part}]"
        else:
            out += f".{part}"
    return out


def _validate_source(
    validator: Draft202012Validator, value: Any
) -> list[str]:
    errors: list[str] = []
    for error in validator.iter_errors(value):
        errors.append(f"{_format_path(error.absolute_path)}: {error.message}")
    return sorted(errors)


# ---------------------------------------------------------------------------
# Rendering helpers (rules text, cost phrases, keyword reminders)
# ---------------------------------------------------------------------------


def _render_resource_phrase(generic_value: Any, pips_value: Any) -> str:
    generic = generic_value
    if isinstance(generic, bool) or not isinstance(generic, int):
        generic = 0
    pips = pips_value if isinstance(pips_value, dict) else {}
    parts: list[str] = []
    if generic:
        parts.append(f"{generic} generic")
    ordered = [f for f in FACTION_ORDER if f in pips]
    ordered.extend(sorted(f for f in pips if f not in FACTION_ORDER))
    for faction in ordered:
        count = pips.get(faction, 0)
        if isinstance(count, bool) or not isinstance(count, int) or count <= 0:
            continue
        label = FACTION_DISPLAY.get(str(faction), str(faction).capitalize())
        parts.append(f"{count} {label}")
    if not parts:
        return "0 generic"
    if len(parts) == 1:
        return parts[0]
    return ", ".join(parts[:-1]) + " and " + parts[-1]


def _capitalize_first(text: str) -> str:
    if not text:
        return text
    return text[0].upper() + text[1:]


def _lower_first(text: str) -> str:
    if not text:
        return text
    return text[0].lower() + text[1:]


def _with_article(phrase: str) -> str:
    if not phrase:
        return phrase
    lower = phrase.lower()
    for prefix in ("this ", "that ", "target ", "each ", "your ", "a ", "an ", "the "):
        if lower.startswith(prefix):
            return phrase
    if lower[0] in "aeiou":
        return "an " + phrase
    return "a " + phrase


_COST_TARGET_ALIAS_PHRASES = {
    "friendly_unit": "a friendly unit",
    "friendly_leader": "a friendly leader",
    "friendly_permanent": "a friendly permanent",
    "friendly_infrastructure": "a friendly infrastructure",
    "opposing_unit": "an opposing unit",
    "opposing_infrastructure": "an opposing infrastructure",
    "any_unit": "a unit",
    "any_permanent": "a permanent",
    "own_hand": "a card from your hand",
    "own_graveyard": "a card from your graveyard",
    "own_graveyard_card": "a card from your graveyard",
    "opposing_graveyard_card": "a card from an opponent's graveyard",
    "own_processed": "a processed card you own",
    "opposing_processed": "an opponent's processed card",
}


def _cost_target_phrase(
    ref: Any,
    selectors: dict[str, Any] | None,
    *,
    default: str = "this unit",
) -> str:
    if ref is None:
        return default
    if isinstance(ref, dict):
        try:
            return _with_article(selector_phrase(ref))
        except Exception:
            return "a permanent"
    if isinstance(ref, str):
        if ref in ("self", "source"):
            return default
        if ref in _COST_TARGET_ALIAS_PHRASES:
            return _COST_TARGET_ALIAS_PHRASES[ref]
        if selectors and ref in selectors and isinstance(selectors[ref], dict):
            try:
                return _with_article(selector_phrase(selectors[ref]))
            except Exception:
                pass
        return _with_article(ref.replace("_", " "))
    return default


def _resources_component_is_zero(component: dict[str, Any]) -> bool:
    if isinstance(component.get("generic", 0), bool) or not isinstance(component.get("generic", 0), int):
        return False
    generic = int(component.get("generic", 0))
    pips = component.get("pips", {})
    if generic != 0:
        return False
    if isinstance(pips, dict):
        for count in pips.values():
            if isinstance(count, bool) or not isinstance(count, int) or count > 0:
                return False
    return True


def _render_cost_component_phrase(
    component: dict[str, Any], selectors: dict[str, Any] | None = None
) -> str:
    ctype = str(component.get("type", ""))
    if ctype == "resources":
        return "Pay " + _render_resource_phrase(component.get("generic", 0), component.get("pips", {}))
    if ctype == "commit":
        return "Exert " + _cost_target_phrase(component.get("target", "self"), selectors, default="this unit")
    if ctype == "sacrifice":
        return "Sacrifice " + _cost_target_phrase(component.get("target"), selectors, default="this permanent")
    if ctype == "discard":
        return "Discard " + _cost_target_phrase(component.get("selector"), selectors, default="a card from your hand")
    if ctype == "exile":
        return "Exile " + _cost_target_phrase(component.get("selector"), selectors, default="a card")
    if ctype == "lose_life":
        amount = component.get("amount", 0)
        return f"Lose {amount} life"
    if ctype == "spend_counter":
        amount = component.get("amount", 0)
        counter = str(component.get("counter", "")).capitalize()
        return f"Spend {amount} {counter}"
    if ctype == "remove_counter":
        amount = component.get("amount", 0)
        counter = str(component.get("counter", ""))
        noun = "counter" if amount == 1 else "counters"
        target = _cost_target_phrase(component.get("target"), selectors, default="this unit")
        return f"Remove {amount} {counter} {noun} from {target}"
    return ctype.replace("_", " ")


def render_cost_phrase(cost: Any, selectors: dict[str, Any] | None = None) -> str:
    """Deterministic player-facing cost phrase for a resource map or component list.

    Legacy resource maps keep returning only the resource phrase (for example
    ``2 Military``) so existing generated text and lint checks stay byte-stable.
    Explicit component lists return the complete action clause (for example
    ``Pay 2 Military and spend 2 Command``).
    """
    if isinstance(cost, dict):
        return _render_resource_phrase(cost.get("generic", 0), cost.get("pips", {}))
    if isinstance(cost, list):
        phrases: list[str] = []
        for raw_component in cost:
            if not isinstance(raw_component, dict):
                continue
            if str(raw_component.get("type", "")) == "resources" and len(cost) > 1 and _resources_component_is_zero(raw_component):
                continue
            phrases.append(_render_cost_component_phrase(raw_component, selectors))
        if not phrases:
            return "0 generic"
        rendered = [_capitalize_first(phrases[0])]
        rendered.extend(_lower_first(phrase) for phrase in phrases[1:])
        if len(rendered) == 1:
            return rendered[0]
        if len(rendered) == 2:
            return f"{rendered[0]} and {rendered[1]}"
        return ", ".join(rendered[:-1]) + ", and " + rendered[-1]
    return "0 generic"


def render_cost_clause(cost: Any, selectors: dict[str, Any] | None = None) -> str:
    """Action clause for an ability/may cost, with legacy resource maps prefixed by Pay."""
    if isinstance(cost, dict):
        return f"Pay {render_cost_phrase(cost, selectors)}"
    if isinstance(cost, list):
        return render_cost_phrase(cost, selectors)
    return ""


def substitute_placeholders(template: str, values: dict[str, Any]) -> str:
    def replace(match: re.Match[str]) -> str:
        name = match.group(1)
        if name in values:
            return str(values[name])
        return match.group(0)

    return ANY_PLACEHOLDER_RE.sub(replace, template)


def render_keyword_description(reminder: str, params: dict[str, Any]) -> str:
    display: dict[str, Any] = {}
    for name in params:
        display[name] = "N" if name == "n" else name.upper()
    return substitute_placeholders(reminder, display)


def render_keyword_line(
    ref: dict[str, Any],
    keyword_defs_by_id: dict[str, dict[str, Any]],
    reminder_templates: dict[str, str],
) -> str:
    keyword = keyword_defs_by_id[ref["id"]]
    params = ref.get("params", {})
    template = reminder_templates.get(ref["id"], str(keyword.get("description", "")))
    reminder = substitute_placeholders(template, params)
    if list(params.keys()) == ["n"]:
        label = f"{keyword['name']} {params['n']}"
    elif params:
        rendered = ", ".join(f"{key}={params[key]}" for key in sorted(params))
        label = f"{keyword['name']} {rendered}"
    else:
        label = str(keyword["name"])
    return f"{label} ({reminder})" if reminder else label


_KIND_WORD = {
    "unit": "unit",
    "infrastructure": "infrastructure",
    "directive": "directive",
    "operation": "operation",
    "leader": "Leader",
    "permanent": "permanent",
    "card": "card",
    "player": "player",
}


def _pluralize(phrase: str) -> str:
    if phrase.startswith("this "):
        return "these " + phrase[len("this ") :].split(" ")[0] + "".join(
            phrase[len("this ") :].split(" ")[1:]
        )
    words = phrase.split(" ")
    last = words[-1]
    if last.endswith("s"):
        return phrase
    words[-1] = last + "s"
    return " ".join(words)


def _filter_int(flt: dict[str, Any], *names: str) -> int | None:
    params = flt.get("params") if isinstance(flt.get("params"), dict) else {}
    for name in names:
        if name in params:
            value = params[name]
            if isinstance(value, int) and not isinstance(value, bool):
                return value
    value = flt.get("value")
    if isinstance(value, int) and not isinstance(value, bool):
        return value
    return None


def _filters_phrase(filters: list[Any], plural: bool) -> str:
    phrases: list[str] = []
    for flt in filters:
        if isinstance(flt, str):
            if flt == "other":
                phrases.append("other than this unit" if not plural else "other than this unit")
            elif flt == "teammate":
                phrases.append("controlled by a teammate")
            elif flt == "token":
                phrases.append("that are tokens" if plural else "that is a token")
            else:
                phrases.append(flt.replace("_", " "))
            continue
        if not isinstance(flt, dict):
            continue
        fid = str(flt.get("id", ""))
        if fid == "power_lte":
            n = _filter_int(flt, "n", "value")
            phrases.append(f"with power {n} or less")
        elif fid == "power_gte":
            n = _filter_int(flt, "n", "value")
            phrases.append(f"with power {n} or more")
        elif fid == "toughness_lte":
            n = _filter_int(flt, "n", "value")
            phrases.append(f"with toughness {n} or less")
        elif fid == "toughness_gte":
            n = _filter_int(flt, "n", "value")
            phrases.append(f"with toughness {n} or more")
        elif fid == "has_counter":
            n = _filter_int(flt, "n", "value")
            params = flt.get("params") if isinstance(flt.get("params"), dict) else {}
            counter = params.get("counter", flt.get("counter", "+1/+1"))
            phrases.append(f"with {n} or more {counter} counters")
        elif fid == "player_counter_gte":
            n = _filter_int(flt, "n", "value")
            params = flt.get("params") if isinstance(flt.get("params"), dict) else {}
            counter = params.get("counter", "counter")
            phrases.append(f"with {n} or more {counter}")
        elif fid == "unit_count_gte":
            n = _filter_int(flt, "n", "value")
            phrases.append(f"with {n} or more units")
        elif fid == "has_status":
            params = flt.get("params") if isinstance(flt.get("params"), dict) else {}
            status = params.get("status", flt.get("status", "pinned"))
            phrases.append(f"that {'are' if plural else 'is'} {status}")
        elif fid == "is_token":
            phrases.append("that are tokens" if plural else "that is a token")
        elif fid == "can_block":
            phrases.append("that can block")
        elif fid == "can_attack":
            phrases.append("that can attack")
        elif fid == "has_keyword":
            params = flt.get("params") if isinstance(flt.get("params"), dict) else {}
            keyword = params.get("keyword", flt.get("keyword", ""))
            phrases.append(f"with {keyword}")
        elif fid == "faction_any":
            params = flt.get("params") if isinstance(flt.get("params"), dict) else {}
            factions = params.get("factions", flt.get("factions", []))
            if isinstance(factions, list) and factions:
                phrases.append("of " + "/".join(str(f) for f in factions))
        elif fid == "subtype_any":
            params = flt.get("params") if isinstance(flt.get("params"), dict) else {}
            subtypes = params.get("subtypes", flt.get("subtypes", []))
            if isinstance(subtypes, list) and subtypes:
                phrases.append("with subtype " + "/".join(str(s) for s in subtypes))
        else:
            n = _filter_int(flt, "n", "value")
            if n is not None:
                phrases.append(f"with {fid} {n}")
            else:
                phrases.append(fid.replace("_", " "))
    if not phrases:
        return ""
    return " " + " ".join(phrases)


def selector_phrase(selector: dict[str, Any]) -> str:
    controller = str(selector.get("controller", "any"))
    kinds = [str(kind) for kind in selector.get("kinds", []) or []]
    if len(kinds) == 1:
        kind = kinds[0]
    elif "permanent" in kinds:
        kind = "permanent"
    elif "player" in kinds:
        kind = "player"
    else:
        kind = "card"
    count = selector.get("count", 1)
    plural = bool(selector.get("all", False)) or (
        not isinstance(count, bool) and isinstance(count, int) and count > 1
    )
    if controller == "self":
        base = "this unit" if kind == "unit" else f"this {_KIND_WORD.get(kind, kind)}"
    elif kind == "player":
        mapping = {
            "opposing": "target opponent",
            "any": "target player",
            "target_opponent": "target opponent",
            "each_opponent": "each opponent",
            "target_player": "target player",
            "defending_player": "defending player",
            "attacking_player": "attacking player",
            "active_player": "active player",
            "friendly": "target player",
            "owner": "target player",
            "event_subject": "that player",
            "self": "you",
        }
        base = mapping.get(controller, "target player")
        plural = controller == "each_opponent"
    else:
        adjective = {
            "friendly": "friendly",
            "opposing": "opposing",
            "any": "target",
            "owner": "target",
            "event_subject": "that",
            "defending_player": "defending",
            "attacking_player": "attacking",
            "active_player": "active",
            "target_player": "target",
            "target_opponent": "target",
            "each_opponent": "each",
        }.get(controller, "target")
        base = f"{adjective} {_KIND_WORD.get(kind, kind)}"
    if plural:
        base = _pluralize(base)
    return base + _filters_phrase(list(selector.get("filters", []) or []), plural)


def _effect_target(effect: dict[str, Any], selectors: dict[str, Any]) -> str | None:
    slot = effect.get("selector")
    if slot and str(slot) in selectors:
        return selector_phrase(selectors[str(slot)])
    return None


def render_effect_phrase(effect: dict[str, Any], selectors: dict[str, Any]) -> str:
    """Render one closed-vocabulary effect as a deterministic English phrase."""
    op = str(effect.get("op", ""))
    target = _effect_target(effect, selectors)
    amount = effect.get("amount")
    count = effect.get("count")
    if op == "deal_damage":
        return f"deal {amount} damage to {target or 'target unit'}"
    if op == "deal_damage_to_player":
        return f"deal {amount} damage to {target or 'target opponent'}"
    if op == "draw_cards":
        if target and target not in ("target player",):
            if count == 1:
                return f"{target} draws a card"
            return f"{target} draws {count} cards"
        if count == 1:
            return "draw a card"
        return f"draw {count} cards"
    if op == "gain_life":
        if target and target not in ("target player",):
            return f"{target} gains {amount} life"
        return f"gain {amount} life"
    if op == "lose_life":
        if target and target not in ("target player",):
            return f"{target} loses {amount} life"
        return f"lose {amount} life"
    if op == "gain_resource_capacity":
        faction = str(effect.get("faction", "generic"))
        label = "generic" if faction == "generic" else FACTION_DISPLAY.get(faction, faction)
        return f"gain {amount} {label} capacity"
    if op == "spend_resource":
        faction = str(effect.get("faction", "generic"))
        label = "generic" if faction == "generic" else FACTION_DISPLAY.get(faction, faction)
        return f"spend {amount} {label}"
    if op == "grant_capability":
        capability = str(effect.get("capability", ""))
        labels = {
            "cannot_block": "Cannot block",
            "must_attack": "Must attack",
            "cannot_be_blocked": "Cannot be blocked",
            "must_be_blocked": "Must be blocked",
        }
        label = labels.get(capability, capability.replace("_", " ").capitalize())
        subject = target or "target unit"
        plural = subject.endswith("s") or subject.startswith("these ")
        verb = "gain" if plural else "gains"
        duration = str(effect.get("duration", "until_end_of_turn"))
        suffix = " until end of turn" if duration == "until_end_of_turn" else ""
        return f"{subject} {verb} {label}{suffix}"
    if op == "modify_stats":
        power = int(effect.get("power", 0))
        toughness = int(effect.get("toughness", 0))
        p_sign = f"+{power}" if power >= 0 else str(power)
        t_sign = f"+{toughness}" if toughness >= 0 else str(toughness)
        subject = target or "target unit"
        plural = subject.endswith("s") or subject.startswith("these ")
        verb = "get" if plural else "gets"
        duration = str(effect.get("duration", "until_end_of_turn"))
        suffix = ""
        if duration == "until_end_of_turn":
            suffix = " until end of turn"
        phrase = f"{subject} {verb} {p_sign}/{t_sign}{suffix}"
        return phrase
    if op == "create_token":
        token_id = str(effect.get("token", ""))
        info = {"name": token_id.replace("_token", "").replace("_", " ").title(), "power": 1, "toughness": 1}
        return f"create {count} {info['power']}/{info['toughness']} {info['name']} tokens"
    if op == "destroy_permanent":
        return f"destroy {target or 'target permanent'}"
    if op == "sacrifice":
        return f"sacrifice {target or 'a permanent'}"
    if op == "return_to_hand":
        return f"return {target or 'target card'} to its owner's hand"
    if op == "discard_random":
        return f"discard {count if count is not None else amount or 1} card(s) at random"
    if op == "extra_processing":
        return "you may process an additional Unit this turn"
    if op == "extra_activation":
        return "you may activate an additional Doctrine ability this turn"
    if op == "recover_unit":
        return "return the topmost Unit card from your graveyard to your hand"
    if op == "reclaim_processed":
        return f"return {count if count is not None else 1} processed card(s) to your hand"
    if op == "move_from_processing":
        destination = str(effect.get("destination", "hand"))
        return f"move a processed card to {destination.replace('_', ' ')}"
    if op == "pin_unit":
        return f"pin {target or 'target unit'}"
    if op == "add_debt":
        return f"add {amount} Debt to {target or 'target opponent'}"
    if op == "add_counter":
        counter = str(effect.get("counter", ""))
        if counter in ("debt", "ward", "command", "leverage"):
            label = counter.capitalize()
            if target and target not in ("you", "target player"):
                return f"{target} gains {amount} {label}"
            return f"gain {amount} {label}"
        return f"put {amount} {counter} counters on {target or 'target unit'}"
    if op == "remove_counter":
        counter = str(effect.get("counter", ""))
        if counter in ("debt", "ward", "command", "leverage"):
            label = counter.capitalize()
            if target and target not in ("you", "target player"):
                return f"{target} pays {amount} {label}"
            return f"pay {amount} {label}"
        return f"remove {amount} {counter} counters from {target or 'target unit'}"
    if op == "add_status":
        status = str(effect.get("status", "pinned"))
        if status == "pinned":
            return f"pin {target or 'target unit'}"
        return f"apply {status} to {target or 'target unit'}"
    if op == "gain_shield":
        return f"gain {amount} Shield"
    if op == "exile":
        return f"exile {target or 'target card'}"
    if op == "blink":
        return f"exile {target or 'target permanent'}, then return it to the battlefield"
    if op == "exile_on_death":
        return f"if {target or 'a permanent'} would be destroyed, exile it instead"
    if op == "return_from_exile":
        return f"return {target or 'target card'} from exile to the battlefield"
    if op == "add_counter":
        counter = str(effect.get("counter", "counter"))
        subject = target or "you"
        verb = "gain" if counter in ("debt", "ward", "command", "leverage") else "get"
        if subject in ("you",):
            return f"gain {amount} {counter}" if counter in ("debt", "ward", "command", "leverage") else f"put {amount} {counter} counters on this unit"
        return f"{subject} {verb}s {amount} {counter}"
    if op == "remove_counter":
        counter = str(effect.get("counter", "+1/+1"))
        return f"remove {amount} {counter} counter(s) from {target or 'target unit'}"
    if op == "move_counter":
        counter = str(effect.get("counter", "+1/+1"))
        return f"move up to {amount} {counter} counter(s) between friendly units"
    if op == "add_status":
        return f"{target or 'target unit'} is {str(effect.get('status', 'pinned'))}"
    if op == "breakthrough":
        return f"up to {amount} excess combat damage is dealt to the defending player"
    if op in ("look_top_select", "search_deck", "mill_cards"):
        return _deck_op_render(effect, selectors, op)
    if op == "may":
        then_effects = [child for child in effect.get("then", []) if isinstance(child, dict)]
        then_body = (
            _join_phrases([render_effect_phrase(child, selectors) for child in then_effects])
            if then_effects
            else "do nothing"
        )
        cost = effect.get("cost", None)
        if cost is not None:
            cost_clause = render_cost_clause(cost, selectors)
            if cost_clause:
                return "you may " + _lower_first(cost_clause) + " to " + then_body
        return "you may " + then_body
    if op == "choose":
        return "choose a legal option"
    if op == "choose_one":
        modes = effect.get("modes", [])
        rendered_modes: list[str] = []
        if isinstance(modes, list):
            for raw_mode in modes:
                label = ""
                mode_effects: list[Any] = []
                if isinstance(raw_mode, dict):
                    label = str(raw_mode.get("label", "") or "")
                    mode_effects = list(raw_mode.get("effects", []) or [])
                elif isinstance(raw_mode, list):
                    mode_effects = list(raw_mode)
                phrases: list[str] = []
                for child in mode_effects:
                    if isinstance(child, dict):
                        phrases.append(render_effect_phrase(child, selectors))
                if phrases:
                    rendered_modes.append(_join_phrases(phrases))
                elif label:
                    rendered_modes.append(label)
        if not rendered_modes:
            return "choose a mode"
        if len(rendered_modes) == 2:
            return f"choose one — {rendered_modes[0]} or {rendered_modes[1]}"
        return "choose one — " + ", ".join(rendered_modes[:-1]) + f", or {rendered_modes[-1]}"
    if op == "for_each":
        raw_selector = effect.get("selector", None)
        selected: dict[str, Any] = {}
        if isinstance(raw_selector, str):
            candidate = selectors.get(raw_selector)
            if isinstance(candidate, dict):
                selected = candidate
        elif isinstance(raw_selector, dict):
            selected = raw_selector
        selector_text = selector_phrase(selected) if selected else "item"
        body_effects = effect.get("body", effect.get("effects", []))
        body_phrases: list[str] = []
        if isinstance(body_effects, list):
            for child in body_effects:
                if isinstance(child, dict):
                    body_phrases.append(render_effect_phrase(child, selectors))
        body_text = _join_phrases(body_phrases) if body_phrases else "do nothing"
        return f"for each {selector_text}, {body_text}"
    if op == "if":
        then_effects = effect.get("then", [])
        else_effects = effect.get("else", [])
        then_text = (
            _join_phrases(
                [render_effect_phrase(child, selectors) for child in then_effects if isinstance(child, dict)]
            )
            if isinstance(then_effects, list) and then_effects
            else "do nothing"
        )
        if isinstance(else_effects, list) and else_effects:
            else_text = _join_phrases(
                [render_effect_phrase(child, selectors) for child in else_effects if isinstance(child, dict)]
            )
            return f"if able, {then_text}; otherwise {else_text}"
        return then_text
    raise KeyError(f"no renderer for op '{op}'")


def _join_phrases(phrases: list[str]) -> str:
    if len(phrases) == 1:
        return phrases[0]
    if len(phrases) == 2:
        return f"{phrases[0]} and {phrases[1]}"
    return ", ".join(phrases[:-1]) + ", and " + phrases[-1]


_DECK_KIND_LABELS = {
    "unit": "Unit",
    "leader": "Leader",
    "infrastructure": "Infrastructure",
    "directive": "Directive",
    "operation": "Operation",
    "permanent": "permanent",
    "card": "card",
}


def _deck_filter_phrase(effect: dict[str, Any], selectors: dict[str, Any]) -> str:
    raw_selector = effect.get("selector")
    selector: dict[str, Any] | None = None
    if isinstance(raw_selector, str):
        candidate = selectors.get(raw_selector)
        if isinstance(candidate, dict):
            selector = candidate
    elif isinstance(raw_selector, dict):
        selector = raw_selector
    if not isinstance(selector, dict):
        return "card"
    kinds = [str(kind) for kind in selector.get("kinds", []) or []]
    kind_id = kinds[0] if len(kinds) == 1 else "card"
    kind_word = _DECK_KIND_LABELS.get(kind_id, kind_id.replace("_", " "))
    base = "card" if kind_word == "card" else f"{kind_word} card"
    filters = selector.get("filters", [])
    if not isinstance(filters, list):
        filters = []
    suffix = _filters_phrase(filters, True).strip()
    return base if not suffix else f"{base} {suffix}"


def _deck_selector_phrase(effect: dict[str, Any], selectors: dict[str, Any]) -> str:
    desc = _deck_filter_phrase(effect, selectors)
    return "card" if desc == "card" else f"matching {desc}"


def _deck_pick_phrase(effect: dict[str, Any], selectors: dict[str, Any], take: Any) -> str:
    desc = _deck_selector_phrase(effect, selectors)
    take_count = take if isinstance(take, int) and not isinstance(take, bool) else 1
    if take_count == 1:
        return f"up to 1 {desc}"
    return f"up to {take_count} {desc}s"


def _deck_op_render(effect: dict[str, Any], selectors: dict[str, Any], op: str) -> str:
    count = effect.get("count", 1)
    take = effect.get("take", 1)
    if op == "look_top_select":
        top = "top card" if count == 1 else f"top {count} cards"
        return (
            f"look at the {top} of your deck, put {_deck_pick_phrase(effect, selectors, take)} "
            "into your hand, and put the rest on the bottom of your deck"
        )
    if op == "search_deck":
        return (
            f"search your deck for {_deck_pick_phrase(effect, selectors, take)}, "
            "reveal it, put it into your hand, then shuffle your deck"
        )
    if count == 1:
        return "put the top card of your deck into your graveyard"
    return f"put the top {count} cards of your deck into your graveyard"


_TRIGGER_PHRASES = {
    "unit_deployed": "When this unit enters from your hand, ",
    "unit_destroyed": "When this unit is destroyed, ",
    "unit_sacrificed": "When this unit is sacrificed, ",
    "permanent_sacrificed": "Whenever a permanent is sacrificed, ",
    "leader_deployed": "When your Leader is deployed, ",
    "leader_destroyed": "When your Leader is destroyed, ",
    "leader_sacrificed": "When your Leader is sacrificed, ",
    "turn_started": "At the start of your turn, ",
    "turn_ended": "At the end of your turn, ",
    "attacked": "Whenever you are attacked, ",
    "attack_declared": "Whenever you attack, ",
    "infrastructure_deployed": "Whenever you deploy an Infrastructure, ",
    "card_entered_graveyard": "Whenever a card enters your graveyard, ",
    "damage_dealt": "Whenever damage is dealt, ",
    "card_played": "Whenever a card is played, ",
    "operation_triggered": "Whenever an Operation triggers, ",
    "processing_left": "Whenever a card leaves your Processing Zone, ",
}

_CONDITION_PHRASES = {
    "destroyed_nontoken": " if it was a non-token",
    "another_card": " if it was another card",
    "sacrificed_nontoken": " if it was a non-token",
}


class RenderError(ValueError):
    """Raised when the deterministic renderer cannot express an ability."""


def render_ability_line(ability: dict[str, Any]) -> str:
    """Render one compiled AbilitySpec as a deterministic rules-text line."""
    kind = str(ability.get("kind", ""))
    selectors = ability.get("selectors", {})
    if not isinstance(selectors, dict):
        selectors = {}
    phrases: list[str] = []
    for effect in ability.get("effects", []) or []:
        try:
            phrases.append(render_effect_phrase(effect, selectors))
        except KeyError as exc:
            raise RenderError(str(exc)) from exc
    if not phrases:
        raise RenderError(f"ability '{ability.get('name', kind)}' has no renderable effects")
    body = _join_phrases(phrases)
    if kind == "triggered":
        trigger = str(ability.get("trigger", ""))
        prefix = _TRIGGER_PHRASES.get(trigger)
        if prefix is None:
            prefix = f"Whenever {trigger.replace('_', ' ')} happens, "
        suffix = _CONDITION_PHRASES.get(str(ability.get("condition", "")), "")
        sentence = prefix + body + suffix + "."
    elif kind == "static":
        sentence = body + "."
    elif kind == "activated":
        timing = str(ability.get("timing", "development"))
        timing_label = {"development": "Development", "combat": "Combat", "any": "Activated"}.get(
            timing, "Activated"
        )
        cost = ability.get("cost")
        cost_clause = ""
        if isinstance(cost, dict):
            cost_clause = f"Pay {render_cost_phrase(cost, selectors)}: "
        elif isinstance(cost, list):
            cost_clause = f"{render_cost_clause(cost, selectors)}: "
        suffix = " (once each turn)" if bool(ability.get("once_per_turn", False)) else ""
        body_capitalized = body[0].upper() + body[1:] if body else body
        sentence = f"{timing_label}: {cost_clause}{body_capitalized}{suffix}."
    else:
        raise RenderError(f"unknown ability kind '{kind}'")
    return sentence[0].upper() + sentence[1:]


# ---------------------------------------------------------------------------
# Compiler core
# ---------------------------------------------------------------------------


def _normalize_filter_value(value: Any) -> Any:
    if isinstance(value, bool):
        return value
    if isinstance(value, int):
        return int(value)
    if isinstance(value, str):
        return value
    return value


def _normalize_selector(selector: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {"controller": str(selector["controller"])}
    if "zone" in selector:
        out["zone"] = str(selector["zone"])
    if "kinds" in selector:
        out["kinds"] = [str(kind) for kind in selector["kinds"]]
    if "filters" in selector:
        filters: list[Any] = []
        for flt in selector["filters"]:
            if isinstance(flt, str):
                filters.append(flt)
            elif isinstance(flt, dict):
                entry: dict[str, Any] = {"id": str(flt["id"])}
                if "value" in flt:
                    entry["value"] = _normalize_filter_value(flt["value"])
                if "params" in flt:
                    entry["params"] = {
                        str(key): _normalize_filter_value(flt["params"][key])
                        for key in sorted(flt["params"])
                    }
                filters.append(entry)
        out["filters"] = filters
    optional = bool(selector.get("optional", False))
    count = selector.get("count", 1)
    min_value = selector.get("min", 0 if optional else 1)
    out["count"] = int(count)
    out["min"] = int(min_value)
    if optional:
        out["optional"] = True
    if bool(selector.get("all", False)):
        out["all"] = True
    if "chooser" in selector:
        out["chooser"] = str(selector["chooser"])
    if "event_binding" in selector:
        out["event_binding"] = str(selector["event_binding"])
    return out


def _order_effect(effect: dict[str, Any]) -> dict[str, Any]:
    ordered = {key: effect[key] for key in EFFECT_FIELD_ORDER if key in effect}
    for key in sorted(effect):
        if key not in ordered:
            ordered[key] = effect[key]
    return ordered


def _order_ability(ability: dict[str, Any]) -> dict[str, Any]:
    order = (
        "kind",
        "name",
        "trigger",
        "event_filter",
        "condition",
        "source_zone",
        "resolve_after_leave",
        "cost",
        "effects",
        "selectors",
        "once_per_turn",
        "limits",
        "timing",
        "keyword_id",
    )
    ordered = {key: ability[key] for key in order if key in ability}
    for key in sorted(ability):
        if key not in ordered:
            ordered[key] = ability[key]
    return ordered


def _collect_placeholders(value: Any) -> set[str]:
    found: set[str] = set()
    if isinstance(value, str):
        for match in ANY_PLACEHOLDER_RE.finditer(value):
            found.add(match.group(1))
    elif isinstance(value, list):
        for item in value:
            found.update(_collect_placeholders(item))
    elif isinstance(value, dict):
        for item in value.values():
            found.update(_collect_placeholders(item))
    return found


def _order_cost_pips(raw_pips: Any) -> dict[str, int]:
    pips: dict[str, int] = {}
    if not isinstance(raw_pips, dict):
        return pips
    for faction in FACTION_ORDER:
        if faction in raw_pips:
            pips[faction] = int(raw_pips[faction])
    for faction in sorted(str(key) for key in raw_pips):
        if faction not in pips:
            pips[faction] = int(raw_pips[faction])
    return pips


def _normalize_cost_selector_ref(
    value: Any,
    bundle: SourceBundle,
    rel_path: str,
    owner_id: str,
    *,
    selectors: dict[str, Any],
    context_label: str,
) -> tuple[bool, Any]:
    if isinstance(value, dict):
        try:
            return True, _normalize_selector(value)
        except Exception:
            bundle.add(
                "INVALID_ABILITY_COST",
                rel_path,
                f"{context_label} has an invalid inline selector",
                owner_id,
            )
            return False, None
    if isinstance(value, str):
        if value in COST_SELECTOR_ALIASES or value in selectors:
            return True, value
        bundle.add(
            "UNKNOWN_SELECTOR",
            rel_path,
            f"{context_label} references unknown cost selector '{value}'",
            owner_id,
        )
        return False, None
    bundle.add(
        "INVALID_ABILITY_COST",
        rel_path,
        f"{context_label} has an invalid selector reference",
        owner_id,
    )
    return False, None


def _normalize_cost(
    raw_cost: Any,
    bundle: SourceBundle,
    rel_path: str,
    owner_id: str,
    *,
    selectors: dict[str, Any],
    context_label: str,
) -> Any | None:
    """Validate/normalize a source resource map or explicit component cost list."""
    if isinstance(raw_cost, dict):
        generic = raw_cost.get("generic", 0)
        if isinstance(generic, bool) or not isinstance(generic, int) or generic < 0 or generic > 20:
            bundle.add(
                "INVALID_ABILITY_COST",
                rel_path,
                f"{context_label} generic cost must be an integer 0..20",
                owner_id,
            )
            return None
        return {"generic": generic, "pips": _order_cost_pips(raw_cost.get("pips", {}))}
    if not isinstance(raw_cost, list):
        bundle.add(
            "INVALID_ABILITY_COST",
            rel_path,
            f"{context_label} must be a resource cost map or component list",
            owner_id,
        )
        return None
    if len(raw_cost) > 8:
        bundle.add(
            "INVALID_ABILITY_COST",
            rel_path,
            f"{context_label} has more than 8 cost components",
            owner_id,
        )
        return None
    components: list[dict[str, Any]] = []
    ok = True
    for index, raw_component in enumerate(raw_cost):
        label = f"{context_label}[{index}]"
        if not isinstance(raw_component, dict):
            bundle.add("INVALID_ABILITY_COST", rel_path, f"{label} must be an object", owner_id)
            ok = False
            continue
        ctype = str(raw_component.get("type", ""))
        if ctype not in COST_COMPONENT_TYPES:
            bundle.add(
                "INVALID_ABILITY_COST",
                rel_path,
                f"{label} has unknown cost component type '{ctype}'",
                owner_id,
            )
            ok = False
            continue
        comp: dict[str, Any] = {"type": ctype}
        if ctype == "resources":
            generic = raw_component.get("generic", 0)
            if isinstance(generic, bool) or not isinstance(generic, int) or generic < 0 or generic > 20:
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} generic cost must be an integer 0..20",
                    owner_id,
                )
                ok = False
                continue
            if "generic" in raw_component:
                comp["generic"] = generic
            if "pips" in raw_component:
                comp["pips"] = _order_cost_pips(raw_component.get("pips", {}))
        elif ctype in ("commit", "sacrifice"):
            if "target" in raw_component:
                ref_ok, ref = _normalize_cost_selector_ref(
                    raw_component.get("target"),
                    bundle,
                    rel_path,
                    owner_id,
                    selectors=selectors,
                    context_label=label,
                )
                if not ref_ok:
                    ok = False
                    continue
                comp["target"] = ref
            elif ctype == "sacrifice":
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} sacrifice cost requires a target selector",
                    owner_id,
                )
                ok = False
                continue
        elif ctype in ("discard", "exile"):
            if "selector" not in raw_component:
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} {ctype} cost requires a selector",
                    owner_id,
                )
                ok = False
                continue
            ref_ok, ref = _normalize_cost_selector_ref(
                raw_component.get("selector"),
                bundle,
                rel_path,
                owner_id,
                selectors=selectors,
                context_label=label,
            )
            if not ref_ok:
                ok = False
                continue
            comp["selector"] = ref
        elif ctype == "lose_life":
            amount = raw_component.get("amount", 0)
            if isinstance(amount, bool) or not isinstance(amount, int) or amount < 1 or amount > 99:
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} lose_life amount must be an integer 1..99",
                    owner_id,
                )
                ok = False
                continue
            comp["amount"] = amount
            if "player" in raw_component:
                comp["player"] = str(raw_component["player"])
        elif ctype == "spend_counter":
            counter = str(raw_component.get("counter", ""))
            if counter not in ("command", "leverage"):
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} spend_counter counter must be command or leverage",
                    owner_id,
                )
                ok = False
                continue
            amount = raw_component.get("amount", 0)
            if isinstance(amount, bool) or not isinstance(amount, int) or amount < 1 or amount > 99:
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} spend_counter amount must be an integer 1..99",
                    owner_id,
                )
                ok = False
                continue
            comp["counter"] = counter
            comp["amount"] = amount
            if "player" in raw_component:
                comp["player"] = str(raw_component["player"])
        elif ctype == "remove_counter":
            counter = str(raw_component.get("counter", ""))
            if counter != "+1/+1":
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} remove_counter counter must be +1/+1",
                    owner_id,
                )
                ok = False
                continue
            amount = raw_component.get("amount", 0)
            if isinstance(amount, bool) or not isinstance(amount, int) or amount < 1 or amount > 99:
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} remove_counter amount must be an integer 1..99",
                    owner_id,
                )
                ok = False
                continue
            if "target" not in raw_component:
                bundle.add(
                    "INVALID_ABILITY_COST",
                    rel_path,
                    f"{label} remove_counter cost requires a target selector",
                    owner_id,
                )
                ok = False
                continue
            ref_ok, ref = _normalize_cost_selector_ref(
                raw_component.get("target"),
                bundle,
                rel_path,
                owner_id,
                selectors=selectors,
                context_label=label,
            )
            if not ref_ok:
                ok = False
                continue
            comp["counter"] = counter
            comp["amount"] = amount
            comp["target"] = ref
        order = _COST_COMPONENT_FIELD_ORDER[ctype]
        ordered = {key: comp[key] for key in order if key in comp}
        for key in sorted(comp):
            if key not in ordered:
                ordered[key] = comp[key]
        components.append(ordered)
    return components if ok else None


def _is_bounded_int(value: Any, minimum: int, maximum: int) -> bool:
    return (
        isinstance(value, int)
        and not isinstance(value, bool)
        and minimum <= value <= maximum
    )


def _deck_selector_owned(selector: Any) -> bool:
    if not isinstance(selector, dict):
        return True
    controller = str(selector.get("controller", "self"))
    if controller not in ("self", "owner"):
        return False
    if str(selector.get("zone", "deck")) != "deck":
        return False
    kinds = selector.get("kinds", [])
    if isinstance(kinds, list):
        for kind in kinds:
            if str(kind) == "player":
                return False
    return True


def _validate_deck_effect_fields(
    effect: dict[str, Any],
    selectors: dict[str, Any],
    op: str,
    label: str,
    bundle: SourceBundle,
    rel_path: str,
    owner_id: str,
) -> bool:
    ok = True
    if op == "mill_cards":
        if "take" in effect or "selector" in effect:
            bundle.add(
                "INVALID_EFFECT_FIELD",
                rel_path,
                f"{label}: mill_cards only accepts 'count'",
                owner_id,
            )
            ok = False
        if not _is_bounded_int(effect.get("count", 1), 0, 10):
            bundle.add(
                "INVALID_EFFECT_FIELD",
                rel_path,
                f"{label}: mill_cards count must be an integer 0..10",
                owner_id,
            )
            ok = False
        return ok
    if op == "search_deck" and "count" in effect:
        bundle.add(
            "INVALID_EFFECT_FIELD",
            rel_path,
            f"{label}: search_deck does not accept 'count' (use 'take')",
            owner_id,
        )
        ok = False
    if op == "look_top_select" and not _is_bounded_int(effect.get("count", 1), 0, 10):
        bundle.add(
            "INVALID_EFFECT_FIELD",
            rel_path,
            f"{label}: look_top_select count must be an integer 0..10",
            owner_id,
        )
        ok = False
    if not _is_bounded_int(effect.get("take", 1), 0, 6):
        bundle.add(
            "INVALID_EFFECT_FIELD",
            rel_path,
            f"{label}: {op} take must be an integer 0..6",
            owner_id,
        )
        ok = False
    raw_selector = effect.get("selector", None)
    resolved = None
    if isinstance(raw_selector, str):
        resolved = selectors.get(raw_selector)
    elif isinstance(raw_selector, dict):
        resolved = raw_selector
    if resolved is not None and not _deck_selector_owned(resolved):
        bundle.add(
            "DECK_SELECTOR_NOT_OWNED",
            rel_path,
            f"{label}: {op} selector must target the owner's own deck (controller self/owner, zone deck)",
            owner_id,
        )
        ok = False
    return ok


def _normalize_effect_list(
    raw_effects: Any,
    bundle: SourceBundle,
    rel_path: str,
    owner_id: str,
    *,
    allow_placeholders: bool,
    keyword_param_names: set[str],
    selectors: dict[str, Any],
    context_label: str,
) -> tuple[list[dict[str, Any]], bool]:
    effects: list[dict[str, Any]] = []
    ok = True
    if not isinstance(raw_effects, list):
        return effects, True
    for index, raw_effect in enumerate(raw_effects):
        if not isinstance(raw_effect, dict):
            continue
        effect = copy.deepcopy(raw_effect)
        label = f"{context_label}[{index}] effect '{effect.get('op')}'"
        op = str(effect.get("op", ""))
        if op in ("if", "may", "choose_one", "for_each", "choose"):
            shape_ok, shape_message = _validate_ast_effect_shape(effect)
            if not shape_ok:
                bundle.add("INVALID_AST_NODE", rel_path, f"{label}: {shape_message}", owner_id)
                ok = False
        if "cost" in effect and effect.get("cost") is not None:
            normalized_cost = _normalize_cost(
                effect["cost"],
                bundle,
                rel_path,
                owner_id,
                selectors=selectors,
                context_label=f"{label} cost",
            )
            if normalized_cost is None:
                ok = False
            else:
                effect["cost"] = normalized_cost
        # Recurse into nested AST lists / modes.
        for key in ("then", "else", "body"):
            if isinstance(effect.get(key), list):
                nested, nested_ok = _normalize_effect_list(
                    effect[key], bundle, rel_path, owner_id,
                    allow_placeholders=allow_placeholders,
                    keyword_param_names=keyword_param_names,
                    selectors=selectors,
                    context_label=f"{label}.{key}",
                )
                effect[key] = nested
                ok = ok and nested_ok
        if isinstance(effect.get("modes"), list):
            modes = []
            for mi, raw_mode in enumerate(effect["modes"]):
                if isinstance(raw_mode, dict):
                    mode = copy.deepcopy(raw_mode)
                    if isinstance(mode.get("effects"), list):
                        nested, nested_ok = _normalize_effect_list(
                            mode["effects"], bundle, rel_path, owner_id,
                            allow_placeholders=allow_placeholders,
                            keyword_param_names=keyword_param_names,
                            selectors=selectors,
                            context_label=f"{label}.modes[{mi}]",
                        )
                        mode["effects"] = nested
                        ok = ok and nested_ok
                    modes.append(mode)
                elif isinstance(raw_mode, list):
                    nested, nested_ok = _normalize_effect_list(
                        raw_mode, bundle, rel_path, owner_id,
                        allow_placeholders=allow_placeholders,
                        keyword_param_names=keyword_param_names,
                        selectors=selectors,
                        context_label=f"{label}.modes[{mi}]",
                    )
                    modes.append(nested)
                    ok = ok and nested_ok
                else:
                    modes.append(raw_mode)
            effect["modes"] = modes
        # Selector references (atomic effect selector or AST choose/for_each selector slot).
        slot = effect.get("selector")
        if isinstance(slot, str) and op not in ("choose", "for_each"):
            if slot not in selectors:
                bundle.add(
                    "UNKNOWN_SELECTOR",
                    rel_path,
                    f"{label} references unknown selector '{slot}'",
                    owner_id,
                )
                ok = False
        elif op in ("choose", "for_each") and isinstance(slot, str):
            if slot not in selectors:
                bundle.add(
                    "UNKNOWN_SELECTOR",
                    rel_path,
                    f"{label} references unknown selector '{slot}'",
                    owner_id,
                )
                ok = False
        elif slot is None and op in TARGET_REQUIRING_OPS and not str(effect.get("target_from", "")):
            bundle.add(
                "MISSING_SELECTOR",
                rel_path,
                f"{label} requires a named selector (or target_from)",
                owner_id,
            )
            ok = False
        for ref_field in ("source", "destination"):
            if op == "move_counter" and ref_field in effect:
                pair_value = effect.get(ref_field)
                if isinstance(pair_value, str):
                    if pair_value not in selectors:
                        bundle.add(
                            "UNKNOWN_SELECTOR",
                            rel_path,
                            f"{label} references unknown selector '{pair_value}' in '{ref_field}'",
                            owner_id,
                        )
                        ok = False
                elif isinstance(pair_value, dict):
                    if "controller" in pair_value:
                        effect[ref_field] = _normalize_selector(pair_value)
        if op in ("look_top_select", "search_deck", "mill_cards"):
            deck_check_ok = _validate_deck_effect_fields(
                effect, selectors, op, label, bundle, rel_path, owner_id
            )
            ok = ok and deck_check_ok
            if op in ("look_top_select", "search_deck") and isinstance(effect.get("selector"), dict):
                inline_selector = effect.get("selector")
                if isinstance(inline_selector, dict) and "controller" in inline_selector:
                    effect["selector"] = _normalize_selector(inline_selector)
        # Placeholder validation recursively for the whole effect object.
        found = _collect_placeholders(effect)
        if allow_placeholders:
            for name in sorted(found):
                if name not in keyword_param_names:
                    bundle.add(
                        "KEYWORD_PARAM_UNDECLARED",
                        rel_path,
                        f"{label} uses undeclared placeholder '{{{name}}}'",
                        owner_id,
                    )
                    ok = False
        else:
            if found:
                for field in PLACEHOLDER_VALUE_FIELDS:
                    value = effect.get(field)
                    if isinstance(value, str) and PLACEHOLDER_RE.match(value):
                        bundle.add(
                            "PLACEHOLDER_NOT_ALLOWED",
                            rel_path,
                            f"{label} uses placeholder '{value}' outside a keyword",
                            owner_id,
                        )
                        ok = False
                        break
                else:
                    bundle.add(
                        "PLACEHOLDER_NOT_ALLOWED",
                        rel_path,
                        f"{label} uses placeholder outside a keyword",
                        owner_id,
                    )
                    ok = False
        effects.append(_order_effect(effect))
    return effects, ok


def _validate_ast_effect_shape(effect: dict[str, Any]) -> tuple[bool, str]:
    """Closed structural validation for composite AST nodes (mirrors AstNodes)."""
    op = str(effect.get("op", ""))
    if op == "if":
        if "condition" not in effect or effect.get("condition") is None:
            return False, "if node requires a condition"
        if not isinstance(effect.get("then"), list) or not effect.get("then"):
            return False, "if node requires a non-empty then list"
        if "else" in effect and not isinstance(effect.get("else"), list):
            return False, "if node else must be a list"
        return True, ""
    if op == "may":
        if not isinstance(effect.get("then"), list) or not effect.get("then"):
            return False, "may node requires a non-empty then list"
        return True, ""
    if op == "choose_one":
        modes = effect.get("modes")
        if not isinstance(modes, list) or not 1 <= len(modes) <= 2:
            return False, "choose_one node requires 1..2 modes"
        for raw_mode in modes:
            if isinstance(raw_mode, dict):
                if not isinstance(raw_mode.get("effects"), list) or not raw_mode.get("effects"):
                    return False, "choose_one mode requires a non-empty effects list"
            elif isinstance(raw_mode, list):
                if not raw_mode:
                    return False, "choose_one mode list cannot be empty"
            else:
                return False, "choose_one mode must be an object or effect list"
        return True, ""
    if op == "for_each":
        if "selector" not in effect or effect.get("selector") is None:
            return False, "for_each node requires a selector"
        if not isinstance(effect.get("body"), list) or not effect.get("body"):
            return False, "for_each node requires a non-empty body list"
        return True, ""
    if op == "choose":
        if "selector" not in effect or effect.get("selector") is None:
            return False, "choose node requires a selector"
        return True, ""
    return True, ""


def _normalize_ability(
    raw: dict[str, Any],
    bundle: SourceBundle,
    rel_path: str,
    owner_id: str,
    *,
    allow_placeholders: bool,
    keyword_param_names: set[str] | None = None,
    subject_kind: str = "",
) -> dict[str, Any] | None:
    kind = str(raw.get("kind", ""))
    out: dict[str, Any] = {"kind": kind}
    if "name" in raw:
        out["name"] = str(raw["name"])
    if kind == "triggered":
        out["trigger"] = _canonical_event_name(str(raw["trigger"]), subject_kind)
    if "event_filter" in raw and raw.get("event_filter") is not None:
        out["event_filter"] = copy.deepcopy(raw["event_filter"])
    if "condition" in raw and raw.get("condition") is not None:
        out["condition"] = copy.deepcopy(raw["condition"])
    source_zone = raw.get("source_zone")
    if source_zone is not None and str(source_zone) != "battlefield":
        out["source_zone"] = str(source_zone)
    if bool(raw.get("resolve_after_leave", False)):
        out["resolve_after_leave"] = True

    selectors: dict[str, Any] = {}
    raw_selectors = raw.get("selectors")
    if isinstance(raw_selectors, dict):
        selectors = {
            str(slot): _normalize_selector(raw_selectors[slot])
            for slot in sorted(raw_selectors)
        }

    declared = keyword_param_names or set()
    cost_ok = True
    if raw.get("cost", None) is not None:
        if kind != "activated":
            bundle.add(
                "ABILITY_COST_NOT_ALLOWED",
                rel_path,
                f"{kind or 'unknown'} ability cannot author a cost; use an AST 'may' effect cost for triggered/optional costs",
                owner_id,
            )
            cost_ok = False
        else:
            normalized_cost = _normalize_cost(
                raw.get("cost"),
                bundle,
                rel_path,
                owner_id,
                selectors=selectors,
                context_label="ability cost",
            )
            if normalized_cost is None:
                cost_ok = False
            else:
                out["cost"] = normalized_cost
    effects, ok = _normalize_effect_list(
        raw.get("effects", []) or [],
        bundle,
        rel_path,
        owner_id,
        allow_placeholders=allow_placeholders,
        keyword_param_names=declared,
        selectors=selectors,
        context_label="ability",
    )
    ok = ok and cost_ok
    # Placeholders in ability-level fields (name / event_filter / condition / selectors).
    if allow_placeholders:
        ability_placeholders = set()
        for extra in (out.get("name"), out.get("event_filter"), out.get("condition"), selectors):
            ability_placeholders.update(_collect_placeholders(extra))
        for name in sorted(ability_placeholders):
            if name not in declared:
                bundle.add(
                    "KEYWORD_PARAM_UNDECLARED",
                    rel_path,
                    f"ability uses undeclared placeholder '{{{name}}}'",
                    owner_id,
                )
                ok = False
    else:
        ability_placeholders = set()
        for extra in (out.get("name"), out.get("event_filter"), out.get("condition"), selectors):
            ability_placeholders.update(_collect_placeholders(extra))
        if ability_placeholders:
            bundle.add(
                "PLACEHOLDER_NOT_ALLOWED",
                rel_path,
                "ability uses a keyword placeholder outside a keyword",
                owner_id,
            )
            ok = False

    if not ok:
        return None
    out["effects"] = effects
    if selectors:
        out["selectors"] = selectors
    if bool(raw.get("once_per_turn", False)):
        out["once_per_turn"] = True
    if isinstance(raw.get("limits"), dict):
        out["limits"] = copy.deepcopy(raw["limits"])
    if kind == "activated":
        out["timing"] = str(raw.get("timing", "development"))
    return _order_ability(out)


def _selector_scope(selector: dict[str, Any]) -> str | None:
    controller = selector.get("controller")
    kinds = list(selector.get("kinds", []) or [])
    zone = selector.get("zone")
    if zone is None and kinds and kinds != ["player"]:
        zone = "battlefield"
    filters = list(selector.get("filters", []) or [])
    def matches(pattern: dict[str, Any], *, check_filters: bool) -> bool:
        if pattern.get("controller") != controller:
            return False
        pattern_kinds = pattern.get("kinds")
        if pattern_kinds is not None and kinds != pattern_kinds:
            return False
        if pattern_kinds is None and kinds:
            return False
        pattern_zone = pattern.get("zone")
        if pattern_zone is not None and zone != pattern_zone:
            return False
        if check_filters:
            pattern_filters = pattern.get("filters")
            if pattern_filters is not None and filters != pattern_filters:
                return False
        return True

    for check_filters in (True, False):
        for scope, pattern in legacy_v2_compiler.SCOPE_TO_SELECTOR.items():
            if matches(pattern, check_filters=check_filters):
                return scope
    return None


def _cost_view_ability(ability: dict[str, Any]) -> dict[str, Any]:
    selectors = ability.get("selectors", {})
    if not isinstance(selectors, dict):
        selectors = {}
    effects: list[dict[str, Any]] = []
    for effect in ability.get("effects", []) or []:
        view = {key: copy.deepcopy(value) for key, value in effect.items() if key != "selector"}
        slot = effect.get("selector")
        if slot and str(slot) in selectors:
            selector = selectors[str(slot)]
            scope = _selector_scope(selector)
            if scope:
                view["target"] = {"scope": scope}
            if bool(selector.get("all", False)):
                view["each"] = True
        effects.append(view)
    out: dict[str, Any] = {
        "kind": ability.get("kind"),
        "effects": effects,
    }
    for key in ("trigger", "source_zone", "once_per_turn", "cost", "keyword_id"):
        if key in ability:
            out[key] = copy.deepcopy(ability[key])
    return out


def _keyword_amount(ref: dict[str, Any]) -> int:
    params = ref.get("params", {})
    if isinstance(params, dict):
        if "n" in params and isinstance(params["n"], int) and not isinstance(params["n"], bool):
            return int(params["n"])
        for value in params.values():
            if isinstance(value, int) and not isinstance(value, bool):
                return int(value)
    return 1


def _cost_keywords_map(keywords: list[dict[str, Any]]) -> dict[str, dict[str, Any]]:
    result: dict[str, dict[str, Any]] = {}
    for keyword in keywords:
        abilities = keyword.get("abilities", []) or []
        entry: dict[str, Any] = {
            "cost_points_per_amount": keyword.get("cost_points_per_amount", 0.0),
        }
        if keyword.get("ability_template"):
            entry["ability_template"] = keyword.get("ability_template")
        if abilities:
            entry["abilities"] = copy.deepcopy(abilities)
        if isinstance(keyword.get("params"), dict):
            entry["params"] = copy.deepcopy(keyword["params"])
        result[str(keyword["id"])] = entry
    return result


def _tiers_by_id(tier_defs: list[dict[str, Any]]) -> dict[str, dict[str, Any]]:
    return {
        str(tier["id"]): {"mana_worth_ratio": float(tier.get("mana_worth_ratio", 1.0))}
        for tier in tier_defs
    }


def _cost_view_card(
    *,
    tier: str,
    factions: list[str],
    stats: dict[str, Any] | None,
    keywords: list[dict[str, Any]],
    abilities: list[dict[str, Any]],
) -> dict[str, Any]:
    return {
        "tier": tier,
        "factions": list(factions),
        "stats": copy.deepcopy(stats) if isinstance(stats, dict) else None,
        "keywords": [{"id": ref["id"], "amount": _keyword_amount(ref)} for ref in keywords],
        "abilities": [_cost_view_ability(ability) for ability in abilities],
    }


def _derive_ability_cost(
    ability: dict[str, Any], factions: list[str], model: dict[str, Any]
) -> dict[str, Any]:
    view = _cost_view_ability(ability)
    return card_cost.suggested_ability_cost(view.get("effects", []), factions, model)


def _assign_activated_costs(
    abilities: list[dict[str, Any]],
    factions: list[str],
    model: dict[str, Any],
    *,
    directive: bool,
) -> list[dict[str, Any]]:
    result: list[dict[str, Any]] = []
    for ability in abilities:
        updated = copy.deepcopy(ability)
        if (
            updated.get("kind") == "activated"
            and not directive
            and updated.get("cost") is None
        ):
            updated["cost"] = _derive_ability_cost(updated, factions, model)
        result.append(_order_ability(updated))
    return result


def _cost_and_mana_for_card(
    *,
    tier: str,
    factions: list[str],
    stats: dict[str, Any] | None,
    keywords: list[dict[str, Any]],
    abilities: list[dict[str, Any]],
    model: dict[str, Any],
    cost_keywords: dict[str, dict[str, Any]],
    tiers: dict[str, dict[str, Any]],
) -> tuple[dict[str, Any], int]:
    view = _cost_view_card(
        tier=tier,
        factions=factions,
        stats=stats,
        keywords=keywords,
        abilities=abilities,
    )
    breakdown = card_cost.card_breakdown(view, model, cost_keywords, tiers)
    mana = int(breakdown["suggested_mana_value"])
    cost = breakdown["suggested_cost"]
    return cost, mana


def _generation_tag(generation_id: str) -> str:
    return generation_id.replace("-", "")


def _build_rules_text(
    *,
    keyword_refs: list[dict[str, Any]],
    abilities: list[dict[str, Any]],
    authored_rules_text: Any,
    keyword_defs_by_id: dict[str, dict[str, Any]],
    reminder_templates: dict[str, str],
    bundle: SourceBundle,
    rel_path: str,
    definition_id: str,
    require_non_empty: bool = False,
) -> str | None:
    lines: list[str] = []
    for ref in keyword_refs:
        lines.append(render_keyword_line(ref, keyword_defs_by_id, reminder_templates))
    ability_lines: list[str] = []
    authored = authored_rules_text.strip() if isinstance(authored_rules_text, str) else ""
    if authored:
        ability_lines.append(authored)
    elif abilities:
        for ability in abilities:
            try:
                ability_lines.append(render_ability_line(ability))
            except RenderError as exc:
                bundle.add(
                    "RULES_TEXT_REQUIRED",
                    rel_path,
                    f"cannot generate rules text for a unique ability ({exc}); "
                    "add hand-authored rules_text",
                    definition_id,
                )
                return None
    lines.extend(line for line in ability_lines if line)
    text = "\n".join(lines).strip()
    if require_non_empty and not text:
        bundle.add(
            "MISSING_RULES_TEXT",
            rel_path,
            "this definition kind requires non-empty rules text",
            definition_id,
        )
        return None
    return text


def _load_source_items(bundle: SourceBundle, root: Path, src_dir: Path) -> None:
    validators, schema_errors = load_source_schemas(root)
    if schema_errors:
        for error in schema_errors:
            bundle.add("SOURCE_SCHEMA_UNAVAILABLE", "data/schemas/source", error)
        return
    set_path = src_dir / "set.yaml"
    if not set_path.is_file():
        bundle.add("SOURCE_SET_MISSING", _rel(root, set_path), "set.yaml is required")
        return
    try:
        set_raw = load_yaml_file(set_path)
    except SourceYamlError as exc:
        bundle.add(exc.code, _rel(root, set_path), str(exc))
        return
    if not isinstance(set_raw, dict):
        bundle.add("SOURCE_SCHEMA", _rel(root, set_path), "set.yaml root must be a mapping")
        return
    set_errors = _validate_source(validators["set"], set_raw)
    if set_errors:
        for error in set_errors:
            bundle.add("SOURCE_SCHEMA", _rel(root, set_path), error)
        return
    bundle.set_data = set_raw

    yaml_files = sorted(
        (
            path
            for path in src_dir.rglob("*")
            if path.is_file() and path.suffix.lower() in (".yaml", ".yml")
        ),
        key=lambda path: _rel(root, path),
    )
    for path in yaml_files:
        rel_path = _rel(root, path)
        if path.resolve() == set_path.resolve():
            continue
        rel_in_source = path.resolve().relative_to(src_dir.resolve()).as_posix()
        parts = rel_in_source.split("/")
        kind = ""
        card_folder = ""
        if len(parts) == 2 and parts[0] in SOURCE_KIND_DIRS:
            kind = SOURCE_KIND_DIRS[parts[0]]
        elif len(parts) == 3 and parts[0] == "cards":
            kind = "card"
            card_folder = parts[1]
        elif parts[0] == "decks":
            kind = "deck"
        else:
            bundle.add(
                "SOURCE_PATH_UNKNOWN",
                rel_path,
                f"unrecognised source location '{rel_in_source}'",
            )
            continue
        try:
            raw = load_yaml_file(path)
        except SourceYamlError as exc:
            bundle.add(exc.code, rel_path, str(exc))
            continue
        if not isinstance(raw, dict):
            bundle.add("SOURCE_SCHEMA", rel_path, "source root must be a mapping")
            continue
        schema_name = kind if kind != "card" else "card"
        errors = _validate_source(validators[schema_name], raw)
        if errors:
            for error in errors:
                bundle.add("SOURCE_SCHEMA", rel_path, error, str(raw.get("id", "")))
            bundle.raw_items.append(
                {"kind": kind, "path": rel_path, "data": raw, "schema_valid": False, "card_folder": card_folder}
            )
            continue
        bundle.raw_items.append(
            {"kind": kind, "path": rel_path, "data": raw, "schema_valid": True, "card_folder": card_folder}
        )


def _compile_set(bundle: SourceBundle, root: Path) -> None:
    raw = bundle.set_data
    set_rel = _rel(root, source_dir(root, bundle.generation_id) / "set.yaml")
    generation_raw = dict(raw["generation"])
    gen_id = str(generation_raw["id"])
    if gen_id != bundle.generation_id:
        bundle.add(
            "GENERATION_ID_MISMATCH",
            set_rel,
            f"set.yaml generation id '{gen_id}' does not match generation '{bundle.generation_id}'",
        )
    gen_tag = _generation_tag(gen_id)
    factions_raw = list(raw["factions"])
    tiers_raw = list(raw["tiers"])
    sets_raw = list(raw["sets"])
    seen_factions: set[str] = set()
    for faction in factions_raw:
        fid = str(faction["id"])
        if fid in seen_factions:
            bundle.add("DUPLICATE_FACTION", "set.yaml", f"duplicate faction id '{fid}'")
        seen_factions.add(fid)
    seen_tiers: set[str] = set()
    ranks: dict[int, str] = {}
    for tier in tiers_raw:
        tid = str(tier["id"])
        if tid in seen_tiers:
            bundle.add("DUPLICATE_TIER", "set.yaml", f"duplicate tier id '{tid}'")
        seen_tiers.add(tid)
        rank = int(tier["rank"])
        if rank in ranks:
            bundle.add(
                "DUPLICATE_TIER_RANK",
                "set.yaml",
                f"tier rank {rank} shared by '{ranks[rank]}' and '{tid}'",
            )
        ranks[rank] = tid
    if "leader" not in seen_tiers:
        bundle.add("MISSING_LEADER_TIER", "set.yaml", "the 'leader' tier is required")
    elif ranks:
        top_rank = max(ranks)
        if ranks[top_rank] != "leader":
            bundle.add(
                "LEADER_TIER_NOT_HIGHEST",
                "set.yaml",
                f"highest tier rank {top_rank} must be 'leader', got '{ranks[top_rank]}'",
            )
    seen_sets: set[str] = set()
    for set_entry in sets_raw:
        sid = str(set_entry["id"])
        if sid in seen_sets:
            bundle.add("DUPLICATE_SET", "set.yaml", f"duplicate set id '{sid}'")
        seen_sets.add(sid)
    bundle.sets = [
        {
            "id": str(entry["id"]),
            "name": str(entry["name"]),
            "status": str(entry.get("status", "draft")),
        }
        for entry in sets_raw
    ]
    policy_raw = raw.get("policy") or {}
    active_statuses = list(policy_raw.get("active_statuses", DEFAULT_ACTIVE_STATUSES))
    dev_statuses = list(policy_raw.get("dev_statuses", DEFAULT_DEV_STATUSES))
    for status in active_statuses + dev_statuses:
        if status not in ALL_STATUSES:
            bundle.add("STATUS_INVALID", "set.yaml", f"unknown status '{status}' in policy")
    for status in active_statuses:
        if status not in dev_statuses:
            bundle.add(
                "STATUS_POLICY_MISMATCH",
                "set.yaml",
                f"active status '{status}' must also be listed in dev_statuses",
            )
    if "archived" in active_statuses:
        bundle.add("STATUS_POLICY_MISMATCH", "set.yaml", "archived entries cannot be active")
    bundle.policy = {
        "rules_version": str(policy_raw.get("rules_version", DEFAULT_RULES_VERSION)),
        "active_statuses": [str(status) for status in active_statuses],
        "dev_statuses": [str(status) for status in dev_statuses],
    }
    bundle.pool_targets = raw.get("pool_targets")
    bundle.faction_defs = [
        {
            "schema_version": 2,
            "id": str(faction["id"]),
            "name": str(faction["name"]),
            "generation": gen_id,
            "description": str(faction.get("description", "")),
            "resource_name": str(faction["resource_name"]),
            "tags": ["faction", gen_tag],
        }
        for faction in factions_raw
    ]
    bundle.tier_defs = [
        {
            "schema_version": 2,
            "generation": gen_id,
            "id": str(tier["id"]),
            "name": str(tier["name"]),
            "rank": int(tier["rank"]),
            "shared_copy_limit": int(tier["shared_copy_limit"]),
            "mana_worth_ratio": float(tier["mana_worth_ratio"]),
            "tags": ["tier", gen_tag],
        }
        for tier in tiers_raw
    ]
    bundle.generation_def = {
        "schema_version": 2,
        "id": gen_id,
        "name": str(generation_raw["name"]),
        "description": str(generation_raw.get("description", "")),
        "factions": [str(faction["id"]) for faction in factions_raw],
        "status": str(generation_raw.get("status", "draft")),
        "tags": [str(tag) for tag in generation_raw.get("tags", ["first_generation"])],
    }


def _registry_launch_keyword(keyword_id: str) -> dict[str, Any] | None:
    try:
        import vocabulary_registry as vr

        entry = vr.lookup(vr.load_registry(), "keywords", keyword_id)
    except Exception:
        return None
    if isinstance(entry, dict) and entry.get("status") == "launch":
        return entry
    return None


def _compile_keyword(
    bundle: SourceBundle,
    rel_path: str,
    raw: dict[str, Any],
) -> dict[str, Any] | None:
    keyword_id = str(raw["id"])
    gen_id = str(bundle.generation_def["id"])
    gen_tag = _generation_tag(gen_id)
    params: dict[str, Any] = {}
    ok = True
    registry_entry = _registry_launch_keyword(keyword_id)
    registry_params = registry_entry.get("params", {}) if isinstance(registry_entry, dict) else {}
    for name in sorted(raw["params"]):
        spec = raw["params"][name]
        minimum = int(spec["min"])
        maximum = int(spec["max"])
        default = int(spec.get("default", minimum))
        elite_max = int(spec["elite_max"]) if "elite_max" in spec else None
        if minimum > maximum:
            bundle.add("KEYWORD_PARAM_BOUNDS", rel_path, f"param '{name}' min exceeds max", keyword_id)
            ok = False
        if default < minimum or default > maximum:
            bundle.add("KEYWORD_PARAM_BOUNDS", rel_path, f"param '{name}' default outside bounds", keyword_id)
            ok = False
        if elite_max is not None and elite_max < maximum:
            bundle.add("KEYWORD_PARAM_BOUNDS", rel_path, f"param '{name}' elite_max below max", keyword_id)
            ok = False
        if registry_entry is not None:
            reg_spec = registry_params.get(name)
            if not isinstance(reg_spec, dict):
                bundle.add(
                    "KEYWORD_PARAM_BOUNDS",
                    rel_path,
                    f"launch keyword '{keyword_id}' declares unknown param '{name}'",
                    keyword_id,
                )
                ok = False
            else:
                if minimum < int(reg_spec.get("min", 1)) or maximum > int(reg_spec.get("max", 99)):
                    bundle.add(
                        "KEYWORD_PARAM_BOUNDS",
                        rel_path,
                        f"launch keyword '{keyword_id}' param '{name}' bounds {minimum}..{maximum} exceed launch bounds",
                        keyword_id,
                    )
                    ok = False
                reg_elite = reg_spec.get("elite_max")
                if elite_max is not None and (reg_elite is None or elite_max > int(reg_elite)):
                    bundle.add(
                        "KEYWORD_PARAM_BOUNDS",
                        rel_path,
                        f"launch keyword '{keyword_id}' param '{name}' elite_max {elite_max} exceeds launch elite_max {reg_elite}",
                        keyword_id,
                    )
                    ok = False
        param_def: dict[str, Any] = {
            "type": str(spec.get("type", "bounded_int")),
            "min": minimum,
            "max": maximum,
            "default": default,
        }
        if elite_max is not None:
            param_def["elite_max"] = elite_max
        params[name] = param_def
    if registry_entry is not None and set(params) != {"n"}:
        bundle.add(
            "KEYWORD_PARAM_BOUNDS",
            rel_path,
            f"launch keyword '{keyword_id}' must declare only param 'n'",
            keyword_id,
        )
        ok = False
    if not ok:
        return None
    reminder = str(raw["reminder"])
    declared = set(params)
    for name in sorted(_collect_placeholders(reminder)):
        if name not in declared:
            bundle.add(
                "KEYWORD_PARAM_UNDECLARED",
                rel_path,
                f"reminder uses undeclared placeholder '{{{name}}}'",
                keyword_id,
            )
            ok = False
    abilities: list[dict[str, Any]] = []
    for raw_ability in raw["abilities"]:
        ability = _normalize_ability(
            raw_ability,
            bundle,
            rel_path,
            keyword_id,
            allow_placeholders=True,
            keyword_param_names=declared,
        )
        if ability is None:
            ok = False
            continue
        abilities.append(ability)
    if not ok:
        return None
    derived_cost = float(raw.get("cost_points_per_amount", 0.0))
    if "cost_points_per_amount" not in raw:
        model_path = bundle.root / "data" / "sim" / "card-cost-model.json"
        try:
            model = json.loads(model_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            model = {}
        default_params = {
            name: int(spec.get("default", spec.get("min", 1))) for name, spec in params.items()
        }
        derived_cost = card_cost.keyword_template_base_points(keyword_id, abilities, default_params, model) if model else 0.0
    compiled: dict[str, Any] = {
        "schema_version": 2,
        "id": keyword_id,
        "name": str(raw["name"]),
        "generation": gen_id,
        "description": render_keyword_description(reminder, params),
    }
    if "origin" in raw:
        compiled["origin"] = str(raw["origin"])
    compiled.update(
        {
            "cost_points_per_amount": round(derived_cost, 4),
            "params": params,
            "abilities": abilities,
            "tags": ["keyword", gen_tag],
        }
    )
    return compiled


def _compile_token(
    bundle: SourceBundle, rel_path: str, raw: dict[str, Any]
) -> dict[str, Any] | None:
    token_id = str(raw["id"])
    gen_id = str(bundle.generation_def["id"])
    gen_tag = _generation_tag(gen_id)
    factions = [str(faction) for faction in raw.get("factions", []) or []]
    known_factions = {str(faction["id"]) for faction in bundle.faction_defs}
    for faction in factions:
        if faction not in known_factions:
            bundle.add(
                "UNKNOWN_FACTION",
                rel_path,
                f"faction '{faction}' is not declared in set.yaml",
                token_id,
            )
            return None
    abilities: list[dict[str, Any]] = []
    ok = True
    for raw_ability in raw.get("abilities", []) or []:
        ability = _normalize_ability(
            raw_ability, bundle, rel_path, token_id, allow_placeholders=False, subject_kind="unit"
        )
        if ability is None:
            ok = False
            continue
        abilities.append(ability)
    if not ok:
        return None
    compiled: dict[str, Any] = {
        "schema_version": 2,
        "id": token_id,
        "name": str(raw["name"]),
        "generation": gen_id,
        "factions": factions,
        "power": int(raw["power"]),
        "toughness": int(raw["toughness"]),
    }
    if "rules_text" in raw:
        compiled["rules_text"] = str(raw["rules_text"])
    raw_flags = raw.get("capability_flags", None)
    if isinstance(raw_flags, list) and raw_flags:
        compiled["capability_flags"] = sorted(str(flag) for flag in raw_flags)
    compiled["abilities"] = abilities
    compiled["tags"] = ["token", *factions, gen_tag]
    return compiled


def _compile_keyword_refs(
    bundle: SourceBundle,
    rel_path: str,
    owner_id: str,
    raw_refs: Any,
    *,
    tier: str = "",
) -> list[dict[str, Any]] | None:
    refs: list[dict[str, Any]] = []
    ok = True
    for raw_ref in raw_refs or []:
        if not isinstance(raw_ref, dict):
            continue
        keyword_id = str(raw_ref.get("id", ""))
        keyword_def = bundle.compiled_by_id.get(keyword_id)
        if keyword_def is None or bundle.kind_by_id.get(keyword_id) != "keyword":
            bundle.add("UNKNOWN_KEYWORD", rel_path, f"unknown keyword '{keyword_id}'", owner_id)
            ok = False
            continue
        if "n" in raw_ref:
            supplied = {"n": raw_ref["n"]}
        else:
            supplied = dict(raw_ref.get("params", {}) or {})
        declared = keyword_def.get("params", {})
        params: dict[str, Any] = {}
        for name in sorted(declared):
            spec = declared[name]
            if name in supplied:
                value = supplied[name]
            elif "default" in spec:
                value = spec["default"]
            else:
                bundle.add(
                    "KEYWORD_MISSING_PARAM",
                    rel_path,
                    f"keyword '{keyword_id}' missing param '{name}'",
                    owner_id,
                )
                ok = False
                continue
            if isinstance(value, bool) or not isinstance(value, int):
                bundle.add(
                    "KEYWORD_PARAM_TYPE",
                    rel_path,
                    f"keyword '{keyword_id}' param '{name}' must be an integer",
                    owner_id,
                )
                ok = False
                continue
            minimum = int(spec.get("min", 1))
            maximum = int(spec.get("max", 1))
            elite_max = spec.get("elite_max")
            if value < minimum:
                bundle.add(
                    "KEYWORD_PARAM_BOUNDS",
                    rel_path,
                    f"keyword '{keyword_id}' param '{name}'={value} below min {minimum}",
                    owner_id,
                )
                ok = False
                continue
            if value > maximum:
                allowed_elite = (
                    isinstance(elite_max, int)
                    and not isinstance(elite_max, bool)
                    and value <= elite_max
                    and tier == "tier_3"
                )
                if not allowed_elite:
                    bundle.add(
                        "KEYWORD_PARAM_BOUNDS",
                        rel_path,
                        f"keyword '{keyword_id}' param '{name}'={value} exceeds max {maximum}",
                        owner_id,
                    )
                    ok = False
                    continue
            params[name] = int(value)
        for name in sorted(supplied):
            if name not in declared:
                bundle.add(
                    "UNKNOWN_KEYWORD_PARAM",
                    rel_path,
                    f"keyword '{keyword_id}' does not declare param '{name}'",
                    owner_id,
                )
                ok = False
        refs.append({"id": keyword_id, "params": params})
    return refs if ok else None


def _expand_keyword_refs_for_definition(
    keyword_refs: list[dict[str, Any]],
    keywords_by_id: dict[str, dict[str, Any]],
) -> list[dict[str, Any]]:
    expanded: list[dict[str, Any]] = []
    for ref in keyword_refs:
        keyword_id = str(ref["id"])
        keyword_def = keywords_by_id.get(keyword_id)
        if not isinstance(keyword_def, dict):
            continue
        if isinstance(keyword_def.get("abilities"), list) and not keyword_def.get("ability_template"):
            abilities = card_cost.expand_keyword_abilities(keyword_def, ref.get("params", {}))
        else:
            abilities = []
        for ability in abilities:
            if isinstance(ability, dict):
                ability["keyword_id"] = keyword_id
                expanded.append(_order_ability(ability))
    return expanded


def _compile_cards_and_abilities(
    bundle: SourceBundle, root: Path, model: dict[str, Any]
) -> None:
    cost_keywords = _cost_keywords_map(bundle.keywords)
    tiers = _tiers_by_id(bundle.tier_defs)
    keywords_by_id = {str(kw["id"]): kw for kw in bundle.keywords}
    token_display = {
        str(token["id"]): {
            "name": token.get("name", ""),
            "power": token.get("power", 1),
            "toughness": token.get("toughness", 1),
        }
        for token in bundle.tokens
    }
    gen_id = str(bundle.generation_def["id"])
    gen_tag = _generation_tag(gen_id)
    faction_ids = {str(faction["id"]) for faction in bundle.faction_defs}
    tier_ids = {str(tier["id"]) for tier in bundle.tier_defs}

    for item in bundle.raw_items:
        if not item.get("schema_valid") or item["kind"] in ("keyword", "token"):
            continue
        kind = item["kind"]
        if kind == "deck":
            continue
        rel_path = item["path"]
        raw = item["data"]
        definition_id = str(raw["id"])
        status = str(raw["status"])
        if status == "archived":
            bundle.archived_records[definition_id] = {
                "id": definition_id,
                "kind": kind,
                "status": status,
                "name": str(raw.get("name", "")),
                "set": str(raw.get("set", "core")),
                "path": rel_path,
                "design": copy.deepcopy(raw.get("design", {})),
            }
            continue
        set_id = str(raw.get("set", "core"))
        if set_id not in {str(s["id"]) for s in bundle.sets}:
            bundle.add("UNKNOWN_SET", rel_path, f"unknown set '{set_id}'", definition_id)
            continue
        if kind == "card":
            faction_values: list[str] = []
            if "faction" in raw:
                faction_values = [str(raw["faction"])]
            else:
                faction_values = [str(faction) for faction in raw.get("factions", [])]
            for faction in faction_values:
                if faction not in faction_ids:
                    bundle.add(
                        "UNKNOWN_FACTION",
                        rel_path,
                        f"faction '{faction}' is not declared in set.yaml",
                        definition_id,
                    )
            if len(faction_values) == 1 and faction_values[0] not in faction_ids:
                continue
            if len(faction_values) == 2 and any(f not in faction_ids for f in faction_values):
                continue
            card_type = str(raw["type"])
            tier = str(raw["tier"])
            if tier not in tier_ids:
                bundle.add(
                    "UNKNOWN_TIER",
                    rel_path,
                    f"unknown tier '{tier}'",
                    definition_id,
                )
                continue
            if tier == "leader":
                bundle.add(
                    "ILLEGAL_CARD_TIER",
                    rel_path,
                    "only Leaders may use the 'leader' tier",
                    definition_id,
                )
                continue
            stats = (
                {"power": int(raw["stats"]["power"]), "toughness": int(raw["stats"]["toughness"])}
                if card_type == "unit"
                else None
            )
            keyword_refs = _compile_keyword_refs(
                bundle, rel_path, definition_id, raw.get("keywords"), tier=tier
            )
            if keyword_refs is None:
                continue
            abilities: list[dict[str, Any]] = []
            ok = True
            for raw_ability in raw.get("abilities", []) or []:
                ability = _normalize_ability(
                    raw_ability,
                    bundle,
                    rel_path,
                    definition_id,
                    allow_placeholders=False,
                    subject_kind=card_type,
                )
                if ability is None:
                    ok = False
                    continue
                if card_type == "directive" and ability.get("kind") == "activated" and ability.get("cost") is not None:
                    bundle.add(
                        "ABILITY_COST_NOT_ALLOWED",
                        rel_path,
                        "Directive one-shot abilities are card-play effects and cannot author an activation cost; use a may effect cost or card cost",
                        definition_id,
                    )
                    ok = False
                    continue
                abilities.append(ability)
            if not ok:
                continue
            abilities = _assign_activated_costs(
                abilities,
                faction_values,
                model,
                directive=card_type == "directive",
            )
            expanded_keyword_abilities = _expand_keyword_refs_for_definition(keyword_refs, keywords_by_id)
            rules_text = _build_rules_text(
                keyword_refs=keyword_refs,
                abilities=abilities,
                authored_rules_text=raw.get("rules_text"),
                keyword_defs_by_id=keywords_by_id,
                reminder_templates=bundle.reminder_templates,
                bundle=bundle,
                rel_path=rel_path,
                definition_id=definition_id,
                require_non_empty=card_type in ("infrastructure", "directive", "operation")
                or bool(keyword_refs),
            )
            if rules_text is None:
                continue
            cost, mana_value = _cost_and_mana_for_card(
                tier=tier,
                factions=faction_values,
                stats=stats,
                keywords=keyword_refs,
                abilities=abilities,
                model=model,
                cost_keywords=cost_keywords,
                tiers=tiers,
            )
            compiled: dict[str, Any] = {
                "schema_version": 2,
                "id": definition_id,
                "name": str(raw["name"]),
                "generation": gen_id,
                "factions": faction_values,
                "tier": tier,
                "type": card_type,
                "cost": cost,
                "stats": stats,
                "rules_text": rules_text,
            }
            if "flavor" in raw:
                compiled["flavor_text"] = str(raw["flavor"])
            raw_flags = raw.get("capability_flags", None)
            if isinstance(raw_flags, list) and raw_flags:
                compiled["capability_flags"] = sorted({str(flag) for flag in raw_flags})
            compiled["abilities"] = [*expanded_keyword_abilities, *abilities]
            compiled["tags"] = list(dict.fromkeys([card_type, *faction_values, gen_tag, tier]))
            if keyword_refs:
                compiled["keywords"] = keyword_refs
                if expanded_keyword_abilities:
                    compiled["keyword_expansion"] = "literal"
            compiled["mana_value"] = mana_value
            bundle.cards.append(compiled)
            bundle.compiled_by_id[definition_id] = compiled
            bundle.kind_by_id[definition_id] = "card"
            bundle.path_by_id[definition_id] = rel_path
            bundle.status_by_id[definition_id] = status
            bundle.set_by_id[definition_id] = set_id
            bundle.design_by_id[definition_id] = copy.deepcopy(raw.get("design", {}))
        elif kind == "leader":
            faction = str(raw["faction"])
            if faction not in faction_ids:
                bundle.add(
                    "UNKNOWN_FACTION",
                    rel_path,
                    f"faction '{faction}' is not declared in set.yaml",
                    definition_id,
                )
                continue
            stats = {"power": int(raw["stats"]["power"]), "toughness": int(raw["stats"]["toughness"])}
            keyword_refs = _compile_keyword_refs(
                bundle, rel_path, definition_id, raw.get("keywords"), tier="leader"
            )
            if keyword_refs is None:
                continue
            abilities: list[dict[str, Any]] = []
            ok = True
            for raw_ability in raw.get("abilities", []) or []:
                ability = _normalize_ability(
                    raw_ability,
                    bundle,
                    rel_path,
                    definition_id,
                    allow_placeholders=False,
                    subject_kind="leader",
                )
                if ability is None:
                    ok = False
                    continue
                abilities.append(ability)
            if not ok:
                continue
            abilities = _assign_activated_costs(abilities, [faction], model, directive=False)
            expanded_keyword_abilities = _expand_keyword_refs_for_definition(keyword_refs, keywords_by_id)
            rules_text = _build_rules_text(
                keyword_refs=keyword_refs,
                abilities=abilities,
                authored_rules_text=raw.get("rules_text"),
                keyword_defs_by_id=keywords_by_id,
                reminder_templates=bundle.reminder_templates,
                bundle=bundle,
                rel_path=rel_path,
                definition_id=definition_id,
                require_non_empty=bool(keyword_refs or abilities),
            )
            if rules_text is None:
                continue
            cost, mana_value = _cost_and_mana_for_card(
                tier="leader",
                factions=[faction],
                stats=stats,
                keywords=keyword_refs,
                abilities=abilities,
                model=model,
                cost_keywords=cost_keywords,
                tiers=tiers,
            )
            compiled = {
                "schema_version": 2,
                "id": definition_id,
                "name": str(raw["name"]),
                "generation": gen_id,
                "faction": faction,
                "cost": cost,
                "stats": stats,
                "rules_text": rules_text,
            }
            if "flavor" in raw:
                compiled["flavor_text"] = str(raw["flavor"])
            raw_flags = raw.get("capability_flags", None)
            if isinstance(raw_flags, list) and raw_flags:
                compiled["capability_flags"] = sorted({str(flag) for flag in raw_flags})
            compiled["abilities"] = [*expanded_keyword_abilities, *abilities]
            compiled["tags"] = ["leader", faction, gen_tag, "leader_tier"]
            if keyword_refs:
                compiled["keywords"] = keyword_refs
                if expanded_keyword_abilities:
                    compiled["keyword_expansion"] = "literal"
            compiled["mana_value"] = mana_value
            compiled["tier"] = "leader"
            bundle.leaders.append(compiled)
            bundle.compiled_by_id[definition_id] = compiled
            bundle.kind_by_id[definition_id] = "leader"
            bundle.path_by_id[definition_id] = rel_path
            bundle.status_by_id[definition_id] = status
            bundle.set_by_id[definition_id] = set_id
            bundle.design_by_id[definition_id] = copy.deepcopy(raw.get("design", {}))
        elif kind == "doctrine":
            faction = str(raw["faction"])
            if faction not in faction_ids:
                bundle.add(
                    "UNKNOWN_FACTION",
                    rel_path,
                    f"faction '{faction}' is not declared in set.yaml",
                    definition_id,
                )
                continue
            abilities: list[dict[str, Any]] = []
            ok = True
            for raw_ability in raw["abilities"]:
                ability = _normalize_ability(
                    raw_ability, bundle, rel_path, definition_id, allow_placeholders=False
                )
                if ability is None:
                    ok = False
                    continue
                abilities.append(ability)
            if not ok:
                continue
            abilities = _assign_activated_costs(abilities, [faction], model, directive=False)
            rules_text = _build_rules_text(
                keyword_refs=[],
                abilities=abilities,
                authored_rules_text=raw.get("rules_text"),
                keyword_defs_by_id=keywords_by_id,
                reminder_templates=bundle.reminder_templates,
                bundle=bundle,
                rel_path=rel_path,
                definition_id=definition_id,
                require_non_empty=True,
            )
            if rules_text is None:
                continue
            compiled = {
                "schema_version": 2,
                "id": definition_id,
                "name": str(raw["name"]),
                "generation": gen_id,
                "faction": faction,
                "rules_text": rules_text,
            }
            if "flavor" in raw:
                compiled["flavor_text"] = str(raw["flavor"])
            compiled["abilities"] = abilities
            compiled["tags"] = ["doctrine", faction, gen_tag]
            bundle.doctrines.append(compiled)
            bundle.compiled_by_id[definition_id] = compiled
            bundle.kind_by_id[definition_id] = "doctrine"
            bundle.path_by_id[definition_id] = rel_path
            bundle.status_by_id[definition_id] = status
            bundle.set_by_id[definition_id] = set_id
            bundle.design_by_id[definition_id] = copy.deepcopy(raw.get("design", {}))
    bundle.token_display = token_display


def _compile_decks(bundle: SourceBundle) -> None:
    gen_id = str(bundle.generation_def["id"])
    gen_tag = _generation_tag(gen_id)
    for item in bundle.raw_items:
        if item["kind"] != "deck" or not item.get("schema_valid"):
            continue
        rel_path = item["path"]
        raw = item["data"]
        deck_id = str(raw["id"])
        status = str(raw["status"])
        if status == "archived":
            bundle.archived_records[deck_id] = {
                "id": deck_id,
                "kind": "deck",
                "status": status,
                "name": str(raw.get("name", "")),
                "set": str(raw.get("set", "core")),
                "path": rel_path,
                "design": copy.deepcopy(raw.get("design", {})),
            }
            continue
        set_id = str(raw.get("set", "core"))
        if set_id not in {str(s["id"]) for s in bundle.sets}:
            bundle.add("UNKNOWN_SET", rel_path, f"unknown set '{set_id}'", deck_id)
            continue
        leader_id = str(raw["leader"])
        doctrine_id = str(raw["doctrine"])
        if bundle.kind_by_id.get(leader_id) != "leader":
            bundle.add("UNKNOWN_LEADER", rel_path, f"unknown leader '{leader_id}'", deck_id)
            continue
        if bundle.kind_by_id.get(doctrine_id) != "doctrine":
            bundle.add("UNKNOWN_DOCTRINE", rel_path, f"unknown doctrine '{doctrine_id}'", deck_id)
            continue
        card_entries: list[dict[str, Any]] = []
        ok = True
        for entry in raw["cards"]:
            card_id = str(entry["card"])
            if bundle.kind_by_id.get(card_id) != "card":
                bundle.add("UNKNOWN_CARD", rel_path, f"unknown card '{card_id}'", deck_id)
                ok = False
                continue
            card_entries.append({"card": card_id, "count": int(entry["count"])})
        if not ok:
            continue
        compiled = {
            "schema_version": 1,
            "name": str(raw["name"]),
            "generation": gen_id,
            "format": str(raw["format"]),
            "primary_faction": str(raw["primary_faction"]),
            "secondary_faction": raw.get("secondary_faction"),
            "leader": leader_id,
            "doctrine": doctrine_id,
            "cards": card_entries,
            "tags": [str(tag) for tag in raw.get("tags", ["deck", gen_tag])],
        }
        bundle.decks.append(compiled)
        bundle.compiled_by_id[deck_id] = compiled
        bundle.kind_by_id[deck_id] = "deck"
        bundle.path_by_id[deck_id] = rel_path
        bundle.status_by_id[deck_id] = status
        bundle.set_by_id[deck_id] = set_id
        bundle.design_by_id[deck_id] = copy.deepcopy(raw.get("design", {}))
        bundle.deck_status[deck_id] = status
        bundle.deck_ids[id(compiled)] = deck_id


def _compile_keywords_and_tokens(bundle: SourceBundle) -> None:
    gen_id = str(bundle.generation_def["id"])
    for item in bundle.raw_items:
        if not item.get("schema_valid"):
            continue
        raw = item["data"]
        rel_path = item["path"]
        definition_id = str(raw["id"])
        if item["kind"] in ("keyword", "token"):
            status = str(raw["status"])
            set_id = str(raw.get("set", "core"))
            if set_id not in {str(s["id"]) for s in bundle.sets}:
                bundle.add("UNKNOWN_SET", rel_path, f"unknown set '{set_id}'", definition_id)
                continue
            if status == "archived":
                bundle.archived_records[definition_id] = {
                    "id": definition_id,
                    "kind": item["kind"],
                    "status": status,
                    "name": str(raw.get("name", "")),
                    "set": set_id,
                    "path": rel_path,
                    "design": copy.deepcopy(raw.get("design", {})),
                }
                continue
            if item["kind"] == "keyword":
                bundle.keyword_sources[definition_id] = copy.deepcopy(raw)
                bundle.keyword_params[definition_id] = copy.deepcopy(raw["params"])
                bundle.reminder_templates[definition_id] = str(raw["reminder"])
                compiled = _compile_keyword(bundle, rel_path, raw)
                if compiled is None:
                    continue
                bundle.keywords.append(compiled)
            else:
                compiled = _compile_token(bundle, rel_path, raw)
                if compiled is None:
                    continue
                bundle.tokens.append(compiled)
            bundle.compiled_by_id[definition_id] = compiled
            bundle.kind_by_id[definition_id] = item["kind"]
            bundle.path_by_id[definition_id] = rel_path
            bundle.status_by_id[definition_id] = status
            bundle.set_by_id[definition_id] = set_id
            bundle.design_by_id[definition_id] = copy.deepcopy(raw.get("design", {}))


def _validate_compiled_against_v2(bundle: SourceBundle, root: Path) -> None:
    try:
        schemas_dir = Path(root) / "data" / "schemas"
        cache_key = _dir_content_key(schemas_dir)
        validator = _COMPILED_VALIDATOR_CACHE.get(cache_key)
        if validator is None:
            validator = validate_content.ContentValidator(root)
            _COMPILED_VALIDATOR_CACHE[cache_key] = validator
    except Exception as exc:  # pragma: no cover - defensive
        bundle.add("COMPILED_VALIDATOR_UNAVAILABLE", "data/schemas/schema-v2", str(exc))
        return
    schema_for = {
        "card": "card",
        "leader": "leader",
        "doctrine": "doctrine",
        "keyword": "keyword",
        "token": "token",
    }
    grouped = {
        "card": bundle.cards,
        "leader": bundle.leaders,
        "doctrine": bundle.doctrines,
        "keyword": bundle.keywords,
        "token": bundle.tokens,
    }
    for kind, definitions in grouped.items():
        schema_name = schema_for[kind]
        for definition in definitions:
            definition_id = str(definition.get("id", "?"))
            errors = validator.validate_schema_v2(schema_name, definition)
            for error in errors:
                bundle.add(
                    "COMPILED_SCHEMA",
                    bundle.path_by_id.get(definition_id, ""),
                    f"compiled {kind} fails schema v2: {error}",
                    definition_id,
                )
    for deck in bundle.decks:
        deck_id = next(
            (did for did, d in bundle.compiled_by_id.items() if d is deck), Path("").stem
        )
        errors = validator.validate_schema("deck", deck)
        for error in errors:
            bundle.add(
                "COMPILED_SCHEMA",
                bundle.path_by_id.get(deck_id, ""),
                f"compiled deck fails schema v1: {error}",
                deck_id,
            )


def _dedupe_diagnostics(diagnostics: list[Diagnostic]) -> list[Diagnostic]:
    seen: set[tuple[str, str, str, str]] = set()
    out: list[Diagnostic] = []
    for diag in diagnostics:
        key = (diag.code, diag.path, diag.message, diag.definition_id)
        if key in seen:
            continue
        seen.add(key)
        out.append(diag)
    return sorted(out, key=lambda d: (d.path, d.definition_id, d.code, d.message))


def load_source_bundle(
    root: Path = REPO_ROOT,
    generation_id: str = GENERATION_ID,
) -> SourceBundle:
    """Load, validate, and compile the YAML source tree (in memory)."""
    root = Path(root).resolve()
    src_dir = source_dir(root, generation_id)
    bundle = SourceBundle(
        root=root,
        generation_id=generation_id,
        set_data={},
        generation_def={},
        faction_defs=[],
        tier_defs=[],
        sets=[],
        policy={
            "rules_version": DEFAULT_RULES_VERSION,
            "active_statuses": list(DEFAULT_ACTIVE_STATUSES),
            "dev_statuses": list(DEFAULT_DEV_STATUSES),
        },
        pool_targets=None,
        keywords=[],
        tokens=[],
        leaders=[],
        doctrines=[],
        cards=[],
        decks=[],
    )
    if not src_dir.is_dir():
        bundle.add("SOURCE_MISSING", _rel(root, src_dir), "YAML source directory is missing")
        return bundle
    _load_source_items(bundle, root, src_dir)
    if not bundle.set_data:
        bundle.diagnostics = _dedupe_diagnostics(bundle.diagnostics)
        return bundle
    _compile_set(bundle, root)

    # Global duplicate id / display name checks across schema-valid source items.
    seen_ids: dict[str, str] = {}
    for item in bundle.raw_items:
        if not item.get("schema_valid"):
            continue
        raw = item["data"]
        item_id = str(raw.get("id", ""))
        if item_id in seen_ids:
            bundle.add(
                "DUPLICATE_ID",
                item["path"],
                f"duplicate definition id '{item_id}' (already defined in {seen_ids[item_id]})",
                item_id,
            )
            item["schema_valid"] = False
            continue
        seen_ids[item_id] = item["path"]

    # Duplicate checks within set-level ids are handled in _compile_set.
    _compile_keywords_and_tokens(bundle)
    model_path = root / "data" / "sim" / "card-cost-model.json"
    try:
        model = json.loads(model_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        bundle.add("COST_MODEL_UNAVAILABLE", _rel(root, model_path), f"could not load cost model: {exc}")
        model = {}
    if model:
        _compile_cards_and_abilities(bundle, root, model)
    _compile_decks(bundle)
    _validate_compiled_against_v2(bundle, root)
    bundle.diagnostics = _dedupe_diagnostics(bundle.diagnostics)
    return bundle


# ---------------------------------------------------------------------------
# Output artifact assembly
# ---------------------------------------------------------------------------


def _pool_definitions(
    bundle: SourceBundle,
    statuses: Iterable[str],
) -> dict[str, list[dict[str, Any]]]:
    allowed = set(statuses)
    status_lookup = bundle.status_by_id

    def status_of(kind: str, definition: dict[str, Any]) -> str:
        if kind == "decks":
            return status_lookup.get(bundle.deck_ids.get(id(definition), ""), "")
        return status_lookup.get(str(definition.get("id", "")), "")

    selected: dict[str, list[dict[str, Any]]] = {
        "keywords": sorted(bundle.keywords, key=lambda d: str(d["id"])),
        "tokens": sorted(bundle.tokens, key=lambda d: str(d["id"])),
        "leaders": sorted(bundle.leaders, key=lambda d: str(d["id"])),
        "doctrines": sorted(bundle.doctrines, key=lambda d: str(d["id"])),
        "cards": sorted(bundle.cards, key=lambda d: str(d["id"])),
        "decks": sorted(
            bundle.decks,
            key=lambda d: bundle.deck_ids.get(id(d), str(d.get("name", ""))),
        ),
    }
    return {
        kind: [definition for definition in definitions if status_of(kind, definition) in allowed]
        for kind, definitions in selected.items()
    }


def _write_pool_files(
    *,
    root: Path,
    bundle: SourceBundle,
    prefix: str,
    definitions: dict[str, list[dict[str, Any]]],
    statuses: set[str],
) -> dict[str, str]:
    files: dict[str, str] = {}
    files[f"{prefix}/generation.json"] = content_io.dumps_canonical(bundle.generation_def)
    files[f"{prefix}/factions.json"] = content_io.dumps_canonical(bundle.faction_defs)
    files[f"{prefix}/tiers.json"] = content_io.dumps_canonical(bundle.tier_defs)
    for key in ("keywords", "tokens", "leaders", "doctrines"):
        files[f"{prefix}/{key}.json"] = content_io.dumps_canonical(definitions[key])
    faction_ids = [str(faction["id"]) for faction in bundle.faction_defs]
    by_faction: dict[str, list[dict[str, Any]]] = {fid: [] for fid in faction_ids}
    dual_cards: list[dict[str, Any]] = []
    for card in definitions["cards"]:
        factions = [str(faction) for faction in card.get("factions", [])]
        if len(factions) >= 2:
            dual_cards.append(card)
            continue
        faction = factions[0] if factions else ""
        by_faction.setdefault(faction, []).append(card)
    for faction in sorted(by_faction):
        files[f"{prefix}/cards/{faction}.json"] = content_io.dumps_canonical(by_faction[faction])
    if dual_cards:
        files[f"{prefix}/cards/dual_faction.json"] = content_io.dumps_canonical(dual_cards)
    for deck in definitions["decks"]:
        deck_id = bundle.deck_ids.get(id(deck))
        if deck_id is None:
            continue
        files[f"{prefix}/decks/{deck_id}.json"] = content_io.dumps_canonical(deck)
    return files


def _design_summary(definition: dict[str, Any]) -> list[dict[str, Any]]:
    summary: list[dict[str, Any]] = []
    for ability in definition.get("abilities", []) or []:
        summary.append(
            {
                "kind": ability.get("kind"),
                "name": ability.get("name"),
                "trigger": ability.get("trigger"),
                "timing": ability.get("timing"),
                "once_per_turn": bool(ability.get("once_per_turn", False)),
                "cost": ability.get("cost"),
                "selectors": sorted((ability.get("selectors") or {}).keys()),
                "effects": [str(effect.get("op", "")) for effect in ability.get("effects", []) or []],
            }
        )
    return summary


def build_compiled_outputs(
    bundle: SourceBundle,
    *,
    root: Path | None = None,
    generation_id: str | None = None,
) -> dict[str, str]:
    """Return ``{repository-relative path: canonical text}`` for all compiled outputs."""
    root = Path(root) if root is not None else bundle.root
    gen_id = generation_id or bundle.generation_id
    base_rel = _rel(root, compiled_dir(root, gen_id))
    status_lookup = bundle.status_by_id

    all_definitions: dict[str, list[dict[str, Any]]] = {
        "keywords": sorted(bundle.keywords, key=lambda d: str(d["id"])),
        "tokens": sorted(bundle.tokens, key=lambda d: str(d["id"])),
        "leaders": sorted(bundle.leaders, key=lambda d: str(d["id"])),
        "doctrines": sorted(bundle.doctrines, key=lambda d: str(d["id"])),
        "cards": sorted(bundle.cards, key=lambda d: str(d["id"])),
        "decks": sorted(
            bundle.decks,
            key=lambda d: bundle.deck_ids.get(id(d), str(d.get("name", ""))),
        ),
    }
    runtime_defs = _pool_definitions(bundle, bundle.active_statuses)
    dev_defs = _pool_definitions(bundle, bundle.dev_statuses)

    files: dict[str, str] = {}
    runtime_files = _write_pool_files(
        root=root,
        bundle=bundle,
        prefix=f"{base_rel}/runtime",
        definitions=runtime_defs,
        statuses=set(bundle.active_statuses),
    )
    dev_files = _write_pool_files(
        root=root,
        bundle=bundle,
        prefix=f"{base_rel}/dev",
        definitions=dev_defs,
        statuses=set(bundle.dev_statuses),
    )
    files.update(runtime_files)
    files.update(dev_files)

    # Content hash covers compiled runtime + dev JSON files (excluding manifest/design index).
    content_hash = build_manifest.hash_content_map(
        [(rel, text.encode("utf-8")) for rel, text in sorted(files.items())]
    )

    source_files = sorted(
        path
        for path in source_dir(root, gen_id).rglob("*")
        if path.is_file() and path.suffix.lower() in (".yaml", ".yml")
    )
    source_hash = build_manifest.hash_content_map(
        [
            (
                _rel(root, path),
                path.read_bytes(),
            )
            for path in source_files
        ]
    )

    deck_pairs: list[tuple[str, dict[str, Any]]] = []
    for deck in all_definitions["decks"]:
        deck_id = bundle.deck_ids.get(id(deck))
        if deck_id is None:
            continue
        deck_pairs.append((f"{base_rel}/dev/decks/{deck_id}.json", deck))

    extra_fields: dict[str, Any] = {
        "compiler": COMPILER_ID,
        "compiler_version": COMPILER_VERSION,
        "source_hash": source_hash,
        "source_status_filter": {
            "runtime_statuses": list(bundle.active_statuses),
            "dev_statuses": list(bundle.dev_statuses),
        },
        "sets": bundle.sets,
        "source_file_count": len(source_files),
        "archived_ids": sorted(bundle.archived_records),
    }
    if bundle.pool_targets is not None:
        extra_fields["pool_targets"] = bundle.pool_targets

    manifest = build_manifest.compose_manifest(
        root,
        gen_id,
        generation=bundle.generation_def,
        factions=bundle.faction_defs,
        leaders=all_definitions["leaders"],
        doctrines=all_definitions["doctrines"],
        keywords=all_definitions["keywords"],
        tokens=all_definitions["tokens"],
        tiers=bundle.tier_defs,
        cards=all_definitions["cards"],
        format_pairs=[],
        deck_pairs=deck_pairs,
        content_hash_value=content_hash,
        rules_version=bundle.rules_version,
        status_lookup=status_lookup,
        active_statuses=bundle.active_statuses,
        schema_version=2,
        extra_fields=extra_fields,
    )
    files[f"{base_rel}/manifest.json"] = build_manifest.render_manifest(manifest)

    design_entries: dict[str, dict[str, Any]] = {}
    for definition_id, definition in sorted(bundle.compiled_by_id.items()):
        kind = bundle.kind_by_id.get(definition_id, "")
        if bundle.status_by_id.get(definition_id) == "archived":
            continue
        record: dict[str, Any] = {
            "id": definition_id,
            "kind": kind,
            "status": bundle.status_by_id.get(definition_id, ""),
            "set": bundle.set_by_id.get(definition_id, "core"),
            "source_path": bundle.path_by_id.get(definition_id, ""),
            "design": copy.deepcopy(bundle.design_by_id.get(definition_id, {})),
        }
        if kind in ("card", "leader"):
            record["cost"] = copy.deepcopy(definition.get("cost"))
            record["mana_value"] = definition.get("mana_value")
        if kind in ("card", "leader"):
            record["keyword_refs"] = copy.deepcopy(definition.get("keywords", []))
        record["ability_summary"] = _design_summary(definition)
        design_entries[definition_id] = record
    design_index = {
        "schema_version": 1,
        "generation": gen_id,
        "entries": design_entries,
        "archived": {
            key: copy.deepcopy(bundle.archived_records[key]) for key in sorted(bundle.archived_records)
        },
    }
    files[f"{base_rel}/design-index.json"] = content_io.dumps_canonical(design_index)
    return files


def write_compiled_outputs(root: Path, generation_id: str, files: dict[str, str]) -> None:
    root = Path(root)
    target = compiled_dir(root, generation_id)
    target.mkdir(parents=True, exist_ok=True)
    expected_paths = {root / rel for rel in files}
    for path in sorted(target.rglob("*")):
        if path.is_file() and path not in expected_paths:
            path.unlink()
    for rel, text in files.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="\n")
    # Remove now-empty directories left behind by stale outputs.
    for path in sorted((p for p in target.rglob("*") if p.is_dir()), reverse=True):
        try:
            path.rmdir()
        except OSError:
            pass


def check_compiled_outputs(root: Path, generation_id: str, files: dict[str, str]) -> list[str]:
    root = Path(root)
    target = compiled_dir(root, generation_id)
    problems: list[str] = []
    if not target.is_dir():
        return [f"{_rel(root, target)}: compiled output directory is missing (run content_compile.py compile)"]
    expected_paths = {root / rel for rel in files}
    for rel, text in files.items():
        path = root / rel
        if not path.is_file():
            problems.append(f"{rel}: missing compiled output (run content_compile.py compile)")
            continue
        current = path.read_text(encoding="utf-8")
        if current != text:
            problems.append(f"{rel}: stale or edited compiled output (run content_compile.py compile)")
    for path in sorted(target.rglob("*")):
        if path.is_file() and path not in expected_paths:
            problems.append(
                f"{_rel(root, path)}: unexpected compiled file not produced from source "
                "(remove or run content_compile.py compile)"
            )
    return problems


def compile_source(
    root: Path = REPO_ROOT,
    generation_id: str = GENERATION_ID,
) -> tuple[SourceBundle, dict[str, str]]:
    """Compile a source tree and return ``(bundle, output_files)``.

    Output files are computed only when there are no compile diagnostics.
    """
    root = Path(root).resolve()
    bundle = load_source_bundle(root, generation_id)
    if bundle.diagnostics:
        return bundle, {}
    return bundle, build_compiled_outputs(bundle, root=root, generation_id=generation_id)


# ---------------------------------------------------------------------------
# Formatting
# ---------------------------------------------------------------------------


def _source_yaml_paths(root: Path, generation_id: str) -> list[Path]:
    src = source_dir(root, generation_id)
    if not src.is_dir():
        return []
    return sorted(
        (
            path
            for path in src.rglob("*")
            if path.is_file() and path.suffix.lower() in (".yaml", ".yml")
        ),
        key=lambda path: _rel(root, path),
    )


def format_sources(root: Path, generation_id: str, *, check: bool) -> list[str]:
    problems: list[str] = []
    for path in _source_yaml_paths(root, generation_id):
        rel = _rel(root, path)
        try:
            data = load_yaml_file(path)
        except SourceYamlError as exc:
            problems.append(f"{rel}: {exc.code}: {exc}")
            continue
        formatted = dump_yaml_text(data)
        current = path.read_text(encoding="utf-8")
        if current == formatted:
            continue
        if check:
            problems.append(f"{rel}: not canonically formatted (run content_compile.py format)")
        else:
            path.write_text(formatted, encoding="utf-8", newline="\n")
    return problems


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def _extract_global_options(argv: list[str]) -> tuple[Path, str, list[str]]:
    root = REPO_ROOT
    generation = GENERATION_ID
    rest: list[str] = []
    index = 0
    while index < len(argv):
        token = argv[index]
        if token == "--root" and index + 1 < len(argv):
            root = Path(argv[index + 1])
            index += 2
            continue
        if token.startswith("--root="):
            root = Path(token.split("=", 1)[1])
            index += 1
            continue
        if token == "--generation" and index + 1 < len(argv):
            generation = argv[index + 1]
            index += 2
            continue
        if token.startswith("--generation="):
            generation = token.split("=", 1)[1]
            index += 1
            continue
        rest.append(token)
        index += 1
    if not rest or rest[0] not in ("compile", "format"):
        rest.insert(0, "compile")
    return root.resolve(), generation, rest


def main(argv: list[str] | None = None) -> int:
    raw_argv = list(sys.argv[1:] if argv is None else argv)
    root, generation, rest = _extract_global_options(raw_argv)
    parser = argparse.ArgumentParser(description="Compile/check/format Gen-1 YAML content source.")
    subparsers = parser.add_subparsers(dest="command", required=True)
    compile_parser = subparsers.add_parser("compile", help="Compile YAML source to canonical JSON.")
    compile_parser.add_argument("--check", action="store_true", help="Fail if compiled output is stale.")
    compile_parser.add_argument("--card", default=None, help="Compile and print a single card id as JSON.")
    format_parser = subparsers.add_parser("format", help="Canonicalise YAML source formatting.")
    format_parser.add_argument("--check", action="store_true", help="Fail if source files are not formatted.")
    args = parser.parse_args(rest)

    if args.command == "format":
        problems = format_sources(root, generation, check=bool(args.check))
        if problems:
            print("YAML source formatting problems:", file=sys.stderr)
            for problem in problems:
                print(f"  - {problem}", file=sys.stderr)
            return 1
        if args.check:
            print("YAML source formatting is canonical.")
        else:
            print("Formatted YAML source files.")
        return 0

    bundle, files = compile_source(root, generation)

    if args.card:
        card_id = str(args.card)
        target = next((card for card in bundle.cards if str(card["id"]) == card_id), None)
        relevant = [
            diag
            for diag in bundle.diagnostics
            if diag.definition_id == card_id
            or (not diag.definition_id and diag.path in (bundle.path_by_id.get(card_id, ""),))
        ]
        # Lint-mode text alignment checks for the single card.
        if target is not None and not relevant:
            import content_lint

            lint_issues = content_lint.lint_source(
                root, generation, card_id=card_id, bundle=bundle
            )
            if lint_issues:
                for issue in lint_issues:
                    print(f"ERROR {issue.render()}", file=sys.stderr)
                return 1
            sys.stdout.write(content_io.dumps_canonical(target))
            return 0
        if target is None and not bundle.diagnostics:
            print(f"ERROR [UNKNOWN_CARD] card '{card_id}' not found in YAML source", file=sys.stderr)
        elif target is None and relevant:
            for diag in relevant:
                print(f"ERROR {diag.render()}", file=sys.stderr)
        elif target is None:
            print(f"ERROR [UNKNOWN_CARD] card '{card_id}' not found in YAML source", file=sys.stderr)
            for diag in bundle.diagnostics:
                print(f"ERROR {diag.render()}", file=sys.stderr)
        else:
            for diag in relevant:
                print(f"ERROR {diag.render()}", file=sys.stderr)
        return 1

    if bundle.diagnostics:
        print(f"Source compilation failed with {len(bundle.diagnostics)} error(s):", file=sys.stderr)
        for diag in bundle.diagnostics:
            print(f"ERROR {diag.render()}", file=sys.stderr)
        return 1

    if args.check:
        problems = check_compiled_outputs(root, generation, files)
        import content_lint

        lint_issues = content_lint.lint_source(
            root, generation, text_only=True, bundle=bundle
        )
        if lint_issues:
            for issue in lint_issues:
                print(f"ERROR {issue.render()}", file=sys.stderr)
        for problem in problems:
            print(f"ERROR [STALE_COMPILED] {problem}", file=sys.stderr)
        if problems or lint_issues:
            return 1
        manifest_rel = _rel(root, compiled_dir(root, generation) / "manifest.json")
        manifest = json.loads(files[manifest_rel])
        print(
            "Compiled YAML source is up to date "
            f"(cards={manifest['counts']['cards']}; active_cards={len(manifest['active_pool']['cards'])}; "
            f"source_hash={manifest['source_hash']}; content_fingerprint={manifest['content_fingerprint']})."
        )
        return 0

    write_compiled_outputs(root, generation, files)
    manifest_rel = _rel(root, compiled_dir(root, generation) / "manifest.json")
    manifest = json.loads(files[manifest_rel])
    print(
        f"Wrote {len(files)} compiled source files for {generation} "
        f"(cards={manifest['counts']['cards']}; active_cards={len(manifest['active_pool']['cards'])}; "
        f"source_hash={manifest['source_hash']}; content_fingerprint={manifest['content_fingerprint']})."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
