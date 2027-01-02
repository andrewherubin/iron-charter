#!/usr/bin/env python3
"""Generate the static GitHub Pages card list from validated Gen-1 content.

The generated ``site/cards.html`` is self-contained (inline CSS/JS, no build
runtime needed on Pages) and lists every card, Leader, Doctrine, keyword,
starter deck, and Standard preset deck. Run after content or cost changes:

  python tools/build_site_cards.py
  python tools/build_site_cards.py --check
"""

from __future__ import annotations

import argparse
import html
import json
import sys
from pathlib import Path
from typing import Any

import content_io

REPO_ROOT = Path(__file__).resolve().parent.parent
GENERATION_DIR = REPO_ROOT / "data" / "generations" / "gen-01"
DECKS_DIR = REPO_ROOT / "data" / "decks"
OUTPUT_PATH = REPO_ROOT / "site" / "cards.html"

FACTIONS = [
    ("industry", "Industry", "Assemble"),
    ("military", "Military", "Command"),
    ("commerce", "Commerce", "Collect"),
    ("government", "Government", "Muster"),
    ("underworld", "Underworld", "Extort"),
]
CARD_TYPES = ["unit", "infrastructure", "directive", "operation"]
STARTER_DECKS = [
    ("industry", "industry_starter.json"),
    ("military", "military_starter.json"),
    ("commerce", "commerce_starter.json"),
    ("government", "government_starter.json"),
    ("underworld", "underworld_starter.json"),
]
STANDARD_DECKS = [
    ("industry", "industry_standard.json"),
    ("military", "military_standard.json"),
    ("commerce", "commerce_standard.json"),
    ("government", "government_standard.json"),
    ("underworld", "underworld_standard.json"),
]


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _esc(value: Any) -> str:
    return html.escape(str(value), quote=True)


def _cost_text(cost: dict[str, Any] | None, factions: list[str] | None = None) -> str:
    if not isinstance(cost, dict):
        return "0"
    parts: list[str] = []
    generic = int(cost.get("generic", 0))
    if generic:
        parts.append(f"{generic} generic")
    pips = cost.get("pips", {})
    pip_factions: set[str] = set()
    if isinstance(pips, dict):
        for faction, count in pips.items():
            if int(count):
                parts.append(f"{int(count)} {str(faction).capitalize()}")
                pip_factions.add(str(faction))
    # For dual-faction cards, add missing faction pips (1 each) if not in cost
    if factions:
        for faction in factions:
            if str(faction) not in pip_factions:
                parts.append(f"1 {str(faction).capitalize()}")
    return " + ".join(parts) if parts else "0"


def _cost_html(cost: dict[str, Any] | None, mana_value: Any, *, label: str = "MV", factions: list[str] | None = None) -> str:
    cost_text = _cost_text(cost, factions)
    mv_text = f"{label} {int(mana_value)}" if mana_value is not None else label
    return (
        f'<span class="cost-pill" title="Cost: {_esc(cost_text)}">'
        f"<strong>{_esc(mv_text)}</strong>"
        f"<span>{_esc(cost_text)}</span></span>"
    )


def _keywords_for(definition: dict[str, Any], keywords_by_id: dict[str, dict[str, Any]]) -> list[str]:
    out: list[str] = []
    for ref in definition.get("keywords", []) or []:
        if not isinstance(ref, dict):
            continue
        keyword_def = keywords_by_id.get(str(ref.get("id", "")))
        if keyword_def is None:
            continue
        params = ref.get("params", {}) if isinstance(ref.get("params", {}), dict) else {}
        amount = int(params.get("n", ref.get("amount", 1)) or 1)
        out.append(f"{keyword_def['name']} {amount}")
    return out


def _keyword_chips(
    definition: dict[str, Any], keywords_by_id: dict[str, dict[str, Any]]
) -> str:
    names = _keywords_for(definition, keywords_by_id)
    if not names:
        return ""
    chips = "".join(f'<span class="keyword-chip">{_esc(name)}</span>' for name in names)
    return f'\n            <div class="keyword-row">{chips}</div>'


def _search_blob(definition: dict[str, Any], extra: list[str]) -> str:
    parts = [
        str(definition.get("id", "")),
        str(definition.get("name", "")),
        str(definition.get("rules_text", "")),
        str(definition.get("flavor_text", "")),
        str(definition.get("faction", "")),
        str(definition.get("type", "")),
        *extra,
    ]
    return " ".join(parts).lower()


def _tier_label(definition: dict[str, Any], tiers_by_id: dict[str, dict[str, Any]]) -> str:
    tier_id = str(definition.get("tier", ""))
    tier = tiers_by_id.get(tier_id, {})
    if not isinstance(tier, dict) or not tier:
        return ""
    return f'T{int(tier.get("rank", 0))} {tier.get("name", tier_id)}'


def _tier_tag(definition: dict[str, Any], tiers_by_id: dict[str, dict[str, Any]]) -> str:
    label = _tier_label(definition, tiers_by_id)
    if not label:
        return ""
    return f'<span class="tier-tag">{_esc(label)}</span>'


def _render_card(
    card: dict[str, Any],
    keywords_by_id: dict[str, dict[str, Any]],
    tiers_by_id: dict[str, dict[str, Any]],
) -> str:
    factions = card.get("factions") or []
    faction = str(factions[0]) if factions else ""
    faction_display = " / ".join(str(f).capitalize() for f in factions) if factions else ""
    ctype = str(card.get("type", ""))
    stats = card.get("stats")
    stats_html = ""
    if isinstance(stats, dict):
        stats_html = (
            f'\n              <span class="stat-pill">{int(stats.get("power", 0))}/'
            f'{int(stats.get("toughness", 1))}</span>'
        )
    keyword_names = _keywords_for(card, keywords_by_id)
    search = _search_blob(card, [faction, ctype, _tier_label(card, tiers_by_id), *keyword_names])
    return f"""
          <article class="card-item f-{_esc(faction)}" data-kind="card" data-faction="{_esc(faction)}" data-type="{_esc(ctype)}" data-search="{_esc(search)}">
            <div class="card-head">
              <h3>{_esc(card.get("name", ""))}</h3>
              {_cost_html(card.get("cost"), card.get("mana_value"), factions=factions)}
            </div>
            <div class="meta-row">
              <span class="faction-tag">{_esc(faction_display)}</span>
              <span class="type-tag">{_esc(ctype.capitalize())}</span>
              {_tier_tag(card, tiers_by_id)}{stats_html}
              <span class="id-tag">{_esc(card.get("id", ""))}</span>
            </div>{_keyword_chips(card, keywords_by_id)}
            <p class="rules">{_esc(card.get("rules_text", "")) or '<span class="muted">No additional rules text.</span>'}</p>
            <p class="flavor">{_esc(card.get("flavor_text", ""))}</p>
          </article>"""


def _render_leader(
    leader: dict[str, Any],
    keywords_by_id: dict[str, dict[str, Any]],
    tiers_by_id: dict[str, dict[str, Any]],
) -> str:
    faction = str(leader.get("faction", ""))
    factions = [faction] if faction else []
    stats = leader.get("stats", {}) if isinstance(leader.get("stats"), dict) else {}
    stats_html = (
        f'<span class="stat-pill">{int(stats.get("power", 0))}/'
        f'{int(stats.get("toughness", 1))}</span>'
    )
    keyword_names = _keywords_for(leader, keywords_by_id)
    search = _search_blob(leader, ["leader", faction, _tier_label(leader, tiers_by_id), *keyword_names])
    return f"""
          <article class="card-item f-{_esc(faction)}" data-kind="leader" data-faction="{_esc(faction)}" data-type="leader" data-search="{_esc(search)}">
            <div class="card-head">
              <h3>{_esc(leader.get("name", ""))}</h3>
              {_cost_html(leader.get("cost"), leader.get("mana_value"), factions=factions)}
            </div>
            <div class="meta-row">
              <span class="faction-tag">{_esc(faction.capitalize())}</span>
              <span class="type-tag">Leader</span>
              {_tier_tag(leader, tiers_by_id)}
              {stats_html}
              <span class="id-tag">{_esc(leader.get("id", ""))}</span>
            </div>{_keyword_chips(leader, keywords_by_id)}
            <p class="rules">{_esc(leader.get("rules_text", "")) or '<span class="muted">No additional rules text.</span>'}</p>
            <p class="flavor">{_esc(leader.get("flavor_text", ""))}</p>
          </article>"""


def _render_doctrine(doctrine: dict[str, Any]) -> str:
    faction = str(doctrine.get("faction", ""))
    search = _search_blob(doctrine, ["doctrine", faction])
    return f"""
          <article class="card-item f-{_esc(faction)}" data-kind="doctrine" data-faction="{_esc(faction)}" data-type="doctrine" data-search="{_esc(search)}">
            <div class="card-head">
              <h3>{_esc(doctrine.get("name", ""))}</h3>
              <span class="cost-pill"><strong>Doctrine</strong></span>
            </div>
            <div class="meta-row">
              <span class="faction-tag">{_esc(faction.capitalize())}</span>
              <span class="type-tag">{_doctrine_shape_label(doctrine)}</span>
              <span class="id-tag">{_esc(doctrine.get("id", ""))}</span>
            </div>
            <p class="rules">{_esc(doctrine.get("rules_text", ""))}</p>
            <p class="flavor">{_esc(doctrine.get("flavor_text", ""))}</p>
          </article>"""


def _doctrine_shape_label(doctrine: dict[str, Any]) -> str:
    abilities = doctrine.get("abilities", [])
    kinds: list[str] = []
    if isinstance(abilities, list):
        for ability in abilities:
            if isinstance(ability, dict):
                kind = str(ability.get("kind", ""))
                if kind and kind not in kinds:
                    kinds.append(kind)
    if not kinds:
        kinds = ["static", "activated"]
    has_activated = "activated" in kinds
    has_passive = any(kind in ("static", "triggered") for kind in kinds)
    if has_passive and has_activated:
        return "Passive + activated"
    if has_activated:
        return "Activated"
    return "Passive"


def _render_tier(tier: dict[str, Any]) -> str:
    return f"""
          <article class="keyword-card">
            <div class="card-head">
              <h3>T{int(tier.get("rank", 0))} {_esc(tier.get("name", ""))}</h3>
              <span class="keyword-chip">{float(tier.get("mana_worth_ratio", 1.0)):.2f}x mana worth</span>
            </div>
            <div class="meta-row">
              <span class="type-tag">{int(tier.get("shared_copy_limit", 0))} shared copies</span>
              <span class="id-tag">{_esc(tier.get("id", ""))}</span>
            </div>
            <p class="rules">All cards in this tier share one deck copy limit. Higher tiers turn each printed mana into more card worth.</p>
          </article>"""


def _render_keyword(keyword: dict[str, Any]) -> str:
    description = (
        str(keyword.get("description", "")).replace("{amount}", "N").replace("{n}", "N")
    )
    return f"""
          <article class="keyword-card">
            <div class="card-head">
              <h3>{_esc(keyword.get("name", ""))}</h3>
              <span class="keyword-chip">{float(keyword.get("cost_points_per_amount", 0)):.2f} pts / amount</span>
            </div>
            <div class="meta-row">
              <span class="id-tag">{_esc(keyword.get("id", ""))}</span>
            </div>
            <p class="rules">{_esc(description)}</p>
          </article>"""


def _render_deck(
    faction: str,
    deck_def: dict[str, Any],
    cards_by_id: dict[str, dict[str, Any]],
    leaders_by_id: dict[str, dict[str, Any]],
    doctrines_by_id: dict[str, dict[str, Any]],
    format_name: str,
) -> str:
    leader = leaders_by_id.get(str(deck_def.get("leader", "")), {})
    doctrine = doctrines_by_id.get(str(deck_def.get("doctrine", "")), {})
    entries: list[tuple[int, str, str, int]] = []
    card_total = 0
    for entry in deck_def.get("cards", []):
        if not isinstance(entry, dict):
            continue
        card = cards_by_id.get(str(entry.get("card", "")), {})
        count = int(entry.get("count", 0))
        card_total += count
        entries.append(
            (
                int(card.get("mana_value", 0)),
                str(card.get("name", entry.get("card", ""))),
                str(card.get("type", "")),
                count,
            )
        )
    entries.sort(key=lambda item: (item[0], item[1]))
    card_rows = "\n".join(
        f'<li><strong>{count}&times;</strong> {_esc(name)} '
        f'<span class="muted">({_esc(ctype.capitalize())}, MV {mv})</span></li>'
        for mv, name, ctype, count in entries
    )
    return f"""
          <article class="deck-card f-{_esc(faction)}">
            <h3>{_esc(deck_def.get("name", ""))}</h3>
            <p class="muted">
              {card_total} cards &middot; {_esc(faction.capitalize())} &middot;
              Format: <strong>{_esc(format_name)}</strong> &middot;
              Leader: <strong>{_esc(leader.get("name", deck_def.get("leader", "")))}</strong> &middot;
              Doctrine: <strong>{_esc(doctrine.get("name", deck_def.get("doctrine", "")))}</strong>
            </p>
            <ul class="deck-list">
{card_rows}
            </ul>
          </article>"""


def render_site(root: Path = REPO_ROOT) -> str:
    generation_dir = root / "data" / "generations" / "gen-01"
    cards = content_io.load_cards(generation_dir)
    leaders = load_json(generation_dir / "leaders.json")
    doctrines = load_json(generation_dir / "doctrines.json")
    keywords = load_json(generation_dir / "keywords.json")
    keywords_by_id = {str(item["id"]): item for item in keywords}
    tiers = load_json(generation_dir / "tiers.json")
    tiers_by_id = {str(item["id"]): item for item in tiers}
    cards_by_id = {str(item["id"]): item for item in cards}
    leaders_by_id = {str(item["id"]): item for item in leaders}
    doctrines_by_id = {str(item["id"]): item for item in doctrines}
    formats_by_id: dict[str, dict[str, Any]] = {}
    formats_dir = root / "data" / "formats"
    if formats_dir.is_dir():
        for format_path in sorted(formats_dir.glob("*.json")):
            format_def = load_json(format_path)
            if isinstance(format_def, dict) and "id" in format_def:
                formats_by_id[str(format_def["id"])] = format_def

    def deck_format_name(deck_def: dict[str, Any]) -> str:
        format_id = str(deck_def.get("format", "standard"))
        format_def = formats_by_id.get(format_id, {})
        return str(format_def.get("name", format_id))

    card_html = "".join(_render_card(card, keywords_by_id, tiers_by_id) for card in cards)
    leader_html = "".join(_render_leader(leader, keywords_by_id, tiers_by_id) for leader in leaders)
    doctrine_html = "".join(_render_doctrine(doctrine) for doctrine in doctrines)
    keyword_html = "".join(_render_keyword(keyword) for keyword in keywords)
    tier_html = "".join(_render_tier(tier) for tier in tiers)
    deck_html_parts: list[str] = []
    standard_deck_html_parts: list[str] = []
    for deck_path in sorted((root / "data" / "decks").glob("*.json")):
        deck_def = load_json(deck_path)
        if not isinstance(deck_def, dict):
            continue
        faction = str(deck_def.get("primary_faction", "industry"))
        rendered = _render_deck(
            faction,
            deck_def,
            cards_by_id,
            leaders_by_id,
            doctrines_by_id,
            deck_format_name(deck_def),
        )
        if str(deck_def.get("format", "standard")) == "solo_starter":
            deck_html_parts.append(rendered)
        else:
            standard_deck_html_parts.append(rendered)
    deck_html = "".join(deck_html_parts)
    starter_deck_count = len(deck_html_parts)
    standard_deck_html = "".join(standard_deck_html_parts)
    standard_deck_count = len(standard_deck_html_parts)

    faction_buttons = "".join(
        f'<button type="button" class="filter-btn" data-filter-faction="{fid}">'
        f"{_esc(name)} <span>{_esc(keyword)}</span></button>"
        for fid, name, keyword in FACTIONS
    )
    kind_buttons = "".join(
        f'<button type="button" class="filter-btn" data-filter-kind="{kind}">{label}</button>'
        for kind, label in (
            ("all", "All content"),
            ("card", "Cards"),
            ("leader", "Leaders"),
            ("doctrine", "Doctrines"),
        )
    )
    type_buttons = "".join(
        f'<button type="button" class="filter-btn" data-filter-type="{ctype}">'
        f"{_esc(ctype.capitalize())}</button>"
        for ctype in CARD_TYPES
    )
    return f"""<!DOCTYPE html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>Iron Charter - Gen-1 Reset Alpha Card List</title>
    <meta
      name="description"
      content="Browse every Gen-1 reset alpha card, Leader, Doctrine, keyword, starter deck, and Standard preset deck for Iron Charter, the dark-industrial strategy card game."
    />
    <meta property="og:title" content="Iron Charter - Gen-1 Reset Alpha Card List" />
    <meta
      property="og:description"
      content="Every card, Leader, Doctrine, keyword, starter deck, and Standard preset deck in the live Iron Charter reset alpha."
    />
    <meta property="og:url" content="https://andrewherubin.github.io/iron-charter/cards.html" />
    <meta property="og:image" content="https://andrewherubin.github.io/iron-charter/gameplay.png" />
    <meta property="og:type" content="website" />
    <meta name="twitter:card" content="summary_large_image" />
    <meta name="theme-color" content="#0d1015" />
    <link rel="icon" type="image/png" href="icon.png" />
    <link rel="apple-touch-icon" href="icon.png" />
    <style>
      :root {{
        --bg: #0b0e13;
        --panel: #141a22;
        --panel-2: #1a222c;
        --line: #2b3643;
        --text: #e6ebf2;
        --muted: #94a1b2;
        --gold: #edc46d;
        --ember: #ff9a3c;
        --teal: #5fd6d0;
        --industry: #f59e5b;
        --military: #e07070;
        --commerce: #f2d975;
        --government: #8cc7ef;
        --underworld: #b49bf2;
      }}
      * {{ box-sizing: border-box; }}
      html {{ scroll-behavior: smooth; }}
      body {{
        margin: 0;
        background:
          radial-gradient(900px 500px at 50% -120px, rgba(255, 154, 60, 0.14), transparent 70%),
          radial-gradient(700px 400px at 100% 10%, rgba(95, 214, 208, 0.07), transparent 70%),
          var(--bg);
        color: var(--text);
        font-family: "Segoe UI", system-ui, -apple-system, sans-serif;
        line-height: 1.55;
      }}
      a {{ color: var(--gold); text-decoration: none; }}
      a:hover {{ text-decoration: underline; }}
      .wrap {{ max-width: 1180px; margin: 0 auto; padding: 0 22px; }}
      header.top {{
        border-bottom: 1px solid rgba(43, 54, 67, 0.8);
        background: rgba(11, 14, 19, 0.9);
        backdrop-filter: blur(8px);
        position: sticky;
        top: 0;
        z-index: 20;
      }}
      .nav {{ display: flex; align-items: center; flex-wrap: wrap; gap: 16px; padding: 12px 0; }}
      .brand {{
        display: flex; align-items: center; gap: 10px; font-weight: 700;
        letter-spacing: 0.14em; text-transform: uppercase; color: var(--text);
        font-size: 0.95rem; margin-right: auto;
      }}
      .brand img {{
        width: 34px; height: 34px; border-radius: 8px;
        box-shadow: 0 0 0 1px rgba(237, 196, 109, 0.35);
      }}
      .nav a.navlink {{ color: var(--muted); font-size: 0.9rem; }}
      .nav a.navlink:hover, .nav a.navlink[aria-current="page"] {{ color: var(--gold); }}
      main {{ padding: 34px 0 64px; }}
      .hero {{ padding: 12px 0 22px; }}
      .eyebrow {{
        display: inline-flex; align-items: center; gap: 8px;
        border: 1px solid rgba(237, 196, 109, 0.4);
        background: rgba(237, 196, 109, 0.08); color: var(--gold);
        border-radius: 999px; padding: 4px 12px; font-size: 0.78rem;
        letter-spacing: 0.08em; text-transform: uppercase;
      }}
      h1 {{
        font-size: clamp(2.2rem, 5vw, 3.8rem); line-height: 1; margin: 16px 0 10px;
        text-transform: uppercase; letter-spacing: 0.05em; color: #f6f1e7;
      }}
      h2 {{
        margin: 42px 0 8px; font-size: 1.45rem; color: #f3e8d4;
        display: flex; align-items: center; gap: 10px; flex-wrap: wrap;
      }}
      h2 .count {{
        font-size: 0.78rem; color: var(--teal); border: 1px solid var(--line);
        border-radius: 999px; padding: 2px 9px; font-weight: 600;
      }}
      .lead {{ color: var(--muted); max-width: 56rem; margin: 0 0 12px; }}
      .stat-strip {{
        display: grid; grid-template-columns: repeat(5, 1fr); gap: 10px; margin: 20px 0 8px;
      }}
      .stat {{
        background: linear-gradient(180deg, var(--panel-2), var(--panel));
        border: 1px solid var(--line); border-radius: 12px; padding: 12px 14px;
      }}
      .stat strong {{ display: block; font-size: 1.5rem; color: var(--gold); line-height: 1.1; }}
      .stat span {{ color: var(--muted); font-size: 0.78rem; text-transform: uppercase; letter-spacing: 0.06em; }}
      .filters {{
        position: sticky; top: 60px; z-index: 10; margin: 18px 0 6px;
        background: rgba(13, 16, 21, 0.94); border: 1px solid var(--line);
        border-radius: 14px; padding: 14px; backdrop-filter: blur(8px);
      }}
      .filter-grid {{ display: grid; gap: 10px; }}
      .filter-row {{ display: flex; flex-wrap: wrap; gap: 7px; align-items: center; }}
      .filter-label {{
        color: var(--muted); font-size: 0.74rem; letter-spacing: 0.08em;
        text-transform: uppercase; min-width: 78px;
      }}
      .filter-btn {{
        border: 1px solid var(--line); background: var(--panel); color: #cbd4df;
        border-radius: 999px; padding: 6px 11px; font: inherit; font-size: 0.8rem;
        cursor: pointer;
      }}
      .filter-btn span {{ color: var(--teal); font-size: 0.72rem; margin-left: 3px; }}
      .filter-btn:hover {{ border-color: rgba(237, 196, 109, 0.55); color: var(--text); }}
      .filter-btn.active {{
        border-color: rgba(237, 196, 109, 0.8); color: #1b1206;
        background: linear-gradient(180deg, #ffd77a, #f0a33c); font-weight: 700;
      }}
      .filter-btn.active span {{ color: #4b2c08; }}
      .search-wrap {{
        display: flex; align-items: center; gap: 10px; border: 1px solid var(--line);
        background: var(--panel); border-radius: 9px; padding: 0 10px;
      }}
      .search-wrap input {{
        flex: 1; min-width: 0; border: 0; outline: 0; background: transparent;
        color: var(--text); font: inherit; padding: 9px 0;
      }}
      .filter-summary {{ color: var(--muted); font-size: 0.8rem; margin: 10px 0 0; }}
      .card-grid {{
        display: grid; grid-template-columns: repeat(auto-fill, minmax(260px, 1fr));
        gap: 12px; margin-top: 14px;
      }}
      .card-item, .keyword-card, .deck-card {{
        --fc: var(--gold);
        background: linear-gradient(180deg, var(--panel-2), var(--panel));
        border: 1px solid var(--line); border-top: 3px solid var(--fc);
        border-radius: 12px; padding: 14px;
      }}
      .card-item[hidden] {{ display: none; }}
      .card-head {{
        display: flex; align-items: flex-start; justify-content: space-between;
        gap: 8px; margin-bottom: 6px;
      }}
      .card-head h3 {{ margin: 0; font-size: 1rem; color: #f5ecda; line-height: 1.25; }}
      .cost-pill {{
        display: inline-flex; flex-direction: column; align-items: flex-end; flex-shrink: 0;
        border: 1px solid rgba(237, 196, 109, 0.35); background: rgba(237, 196, 109, 0.08);
        border-radius: 8px; padding: 3px 7px; line-height: 1.18;
      }}
      .cost-pill strong {{ color: var(--gold); font-size: 0.78rem; white-space: nowrap; }}
      .cost-pill span {{ color: var(--muted); font-size: 0.66rem; white-space: nowrap; }}
      .meta-row {{
        display: flex; flex-wrap: wrap; align-items: center; gap: 5px 7px;
        margin: 0 0 8px; font-size: 0.72rem; color: var(--muted);
      }}
      .faction-tag {{ color: var(--fc); font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; }}
      .type-tag {{
        border: 1px solid var(--line); border-radius: 999px; padding: 1px 7px;
        color: #cbd4df;
      }}
      .stat-pill {{
        border: 1px solid rgba(237, 196, 109, 0.4); border-radius: 999px;
        padding: 1px 7px; color: #f6ecd6; font-weight: 700;
      }}
      .tier-tag {{
        border: 1px solid rgba(237, 196, 109, 0.35); border-radius: 999px;
        padding: 1px 7px; color: #e8c98f; font-weight: 600;
      }}
      .id-tag {{ margin-left: auto; font-family: Consolas, "Cascadia Mono", monospace; font-size: 0.66rem; color: #647487; }}
      .keyword-row {{ display: flex; flex-wrap: wrap; gap: 5px; margin: 0 0 7px; }}
      .keyword-chip {{
        border: 1px solid rgba(95, 214, 208, 0.35); background: rgba(95, 214, 208, 0.08);
        color: var(--teal); border-radius: 6px; padding: 1px 6px; font-size: 0.68rem;
        font-weight: 600;
      }}
      .rules {{ margin: 0 0 8px; font-size: 0.84rem; color: #d6dfe9; white-space: pre-line; }}
      .flavor {{ margin: 0; font-size: 0.76rem; font-style: italic; color: #7f8da0; white-space: pre-line; }}
      .muted {{ color: var(--muted); }}
      .f-industry {{ --fc: var(--industry); }}
      .f-military {{ --fc: var(--military); }}
      .f-commerce {{ --fc: var(--commerce); }}
      .f-government {{ --fc: var(--government); }}
      .f-underworld {{ --fc: var(--underworld); }}
      .keyword-grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(280px, 1fr)); gap: 12px; margin-top: 14px; }}
      .deck-grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(300px, 1fr)); gap: 12px; margin-top: 14px; }}
      .deck-card h3 {{ margin: 0 0 4px; color: var(--fc); font-size: 1rem; text-transform: uppercase; letter-spacing: 0.04em; }}
      .deck-card p {{ margin: 0 0 8px; font-size: 0.78rem; }}
      .deck-list {{ margin: 0; padding-left: 18px; color: #cbd4df; font-size: 0.8rem; }}
      .deck-list li {{ margin: 3px 0; }}
      footer {{
        border-top: 1px solid var(--line); color: var(--muted); font-size: 0.85rem;
        padding: 24px 0 40px; display: flex; flex-wrap: wrap; gap: 12px;
        justify-content: space-between;
      }}
      footer .links {{ display: flex; flex-wrap: wrap; gap: 14px; }}
      @media (max-width: 760px) {{
        .stat-strip {{ grid-template-columns: repeat(2, 1fr); }}
        .filters {{ position: static; }}
        .nav a.navlink {{ display: none; }}
        .nav a.navlink.mobile-keep {{ display: inline; }}
      }}
    </style>
  </head>
  <body>
    <header class="top">
      <div class="wrap nav">
        <a class="brand" href="index.html">
          <img src="icon.png" alt="Iron Charter crest" />
          <span>Iron Charter</span>
        </a>
        <a class="navlink" href="index.html#board">The Board</a>
        <a class="navlink" href="index.html#about">How It Plays</a>
        <a class="navlink" href="index.html#factions">Factions</a>
        <a class="navlink mobile-keep" href="cards.html" aria-current="page">Card List</a>
        <a class="navlink" href="index.html#download">Download</a>
        <a class="navlink" href="https://github.com/andrewherubin/iron-charter">GitHub</a>
      </div>
    </header>

    <main class="wrap" id="top">
      <section class="hero">
        <span class="eyebrow">Gen-1 Reset Alpha &middot; Live Content List</span>
        <h1>Card List</h1>
        <p class="lead">
          Every live Gen-1 reset alpha card, Leader, Doctrine, keyword, starter deck, and Standard preset deck in one place.
          Use the filters to browse by content kind, faction, card type, or rules text. Alpha card numbers are playtest-provisional.
        </p>
        <div class="stat-strip" aria-label="Content summary">
          <div class="stat"><strong>5</strong><span>Factions</span></div>
          <div class="stat"><strong>{len(cards)}</strong><span>Cards</span></div>
          <div class="stat"><strong>{len(leaders)}</strong><span>Leaders</span></div>
          <div class="stat"><strong>{len(doctrines)}</strong><span>Doctrines</span></div>
          <div class="stat"><strong>{len(keywords)}</strong><span>Keywords</span></div>
        </div>
      </section>

      <section class="filters" aria-label="Card list filters">
        <div class="filter-grid">
          <div class="search-wrap">
            <span class="filter-label">Search</span>
            <input id="card-search" type="search" placeholder="Name, keyword, rules text, faction..." autocomplete="off" />
          </div>
          <div class="filter-row" role="group" aria-label="Content kind">
            <span class="filter-label">Show</span>
            {kind_buttons}
          </div>
          <div class="filter-row" role="group" aria-label="Faction">
            <span class="filter-label">Faction</span>
            <button type="button" class="filter-btn active" data-filter-faction="all">All factions</button>
            {faction_buttons}
          </div>
          <div class="filter-row" role="group" aria-label="Card type">
            <span class="filter-label">Card type</span>
            <button type="button" class="filter-btn active" data-filter-type="all">All types</button>
            {type_buttons}
          </div>
        </div>
        <p class="filter-summary" id="filter-summary" aria-live="polite">Showing all {len(cards)} cards, {len(leaders)} Leaders, and {len(doctrines)} Doctrines.</p>
      </section>

      <section data-section="cards">
        <h2>Cards <span class="count" data-count-for="card">{len(cards)}</span></h2>
        <p class="lead">All 65 mono-faction Gen-1 reset alpha cards with printed costs derived from the deterministic card cost model.</p>
        <div class="card-grid">{card_html}
        </div>
      </section>

      <section data-section="leaders">
        <h2>Leaders <span class="count" data-count-for="leader">{len(leaders)}</span></h2>
        <p class="lead">Each faction fields two Leaders. Leaders are deployed from the Leader Zone and become units in combat.</p>
        <div class="card-grid">{leader_html}
        </div>
      </section>

      <section data-section="doctrines">
        <h2>Doctrines <span class="count" data-count-for="doctrine">{len(doctrines)}</span></h2>
        <p class="lead">Doctrines are selected before the match and provide a persistent strategic posture through passive abilities; an activated ability is optional and bounded when present.</p>
        <div class="card-grid">{doctrine_html}
        </div>
      </section>

      <section id="keywords">
        <h2>Keyword Glossary <span class="count">{len(keywords)}</span></h2>
        <p class="lead">The 13 ownerless launch keywords are schema-validated, reusable closed-vocabulary templates expanded at compile time. <a href="https://github.com/andrewherubin/iron-charter/blob/main/docs/CARD_SYSTEM.md">Read the card system notes</a>.</p>
        <div class="keyword-grid">{keyword_html}
        </div>
      </section>

      <section id="tiers">
        <h2>Tiers <span class="count">{len(tiers)}</span></h2>
        <p class="lead">Tiers set the mana-worth-to-cost ratio used by the deterministic cost model and default shared copy limits; live reset formats use Standard ceilings 24/16/12 and Solo Starter tier_1-only decks. The highest tier is Leader.</p>
        <div class="keyword-grid">{tier_html}
        </div>
      </section>

      <section id="starter-decks">
        <h2>Starter Decks <span class="count">{starter_deck_count}</span></h2>
        <p class="lead">Each faction's reset Solo Starter deck is 40 cards of only <code>tier_1</code> cards: 3 Unit designs + 1 Infrastructure + 1 Directive/Operation at 8 copies each (24 Units / 8 Infrastructure / 8 other), legal under the live <code>solo_starter</code> format (24 life, second-player initiative).</p>
        <div class="deck-grid">{deck_html}
        </div>
      </section>

      <section id="standard-decks">
        <h2>Standard Preset Decks <span class="count">{standard_deck_count}</span></h2>
        <p class="lead">Each faction's reset Standard preset uses all 13 faction pool cards: 40 cards, up to 4 copies per card, 27 Units, and tier totals within the live <code>standard</code> ceilings 24/16/12 (24 life, second-player initiative).</p>
        <div class="deck-grid">{standard_deck_html}
        </div>
      </section>
    </main>

    <footer>
      <div class="wrap" style="display:flex;flex-wrap:wrap;gap:12px;justify-content:space-between;padding:0">
        <span>Iron Charter &middot; the capital is never canonically owned.</span>
        <span class="links">
          <a href="index.html">Main page</a>
          <a href="index.html#download">Download</a>
          <a href="https://github.com/andrewherubin/iron-charter">GitHub</a>
          <a href="https://github.com/andrewherubin/iron-charter/blob/main/docs/playtest-guide.md">Playtest Guide</a>
          <a href="https://github.com/andrewherubin/iron-charter/issues">Issues</a>
        </span>
      </div>
    </footer>

    <script>
      (function () {{
        var search = document.getElementById("card-search");
        var summary = document.getElementById("filter-summary");
        var items = Array.prototype.slice.call(document.querySelectorAll(".card-item"));
        var state = {{ kind: "all", faction: "all", type: "all" }};

        function setActive(selector, attr, value) {{
          document.querySelectorAll(selector).forEach(function (button) {{
            var match = button.getAttribute(attr) === value;
            button.classList.toggle("active", match);
            button.setAttribute("aria-pressed", match ? "true" : "false");
          }});
        }}

        function applyFilters() {{
          var query = (search.value || "").trim().toLowerCase();
          var counts = {{ card: 0, leader: 0, doctrine: 0 }};
          items.forEach(function (item) {{
            var kind = item.getAttribute("data-kind");
            var faction = item.getAttribute("data-faction");
            var type = item.getAttribute("data-type");
            var haystack = item.getAttribute("data-search") || "";
            var show =
              (state.kind === "all" || state.kind === kind) &&
              (state.faction === "all" || state.faction === faction) &&
              (state.type === "all" || (kind === "card" && state.type === type)) &&
              (query === "" || haystack.indexOf(query) !== -1);
            item.hidden = !show;
            if (show) counts[kind] = (counts[kind] || 0) + 1;
          }});
          document.querySelectorAll("[data-count-for]").forEach(function (node) {{
            var kind = node.getAttribute("data-count-for");
            node.textContent = String(counts[kind] || 0);
          }});
          summary.textContent =
            "Showing " + counts.card + " cards, " + counts.leader + " Leaders, and " +
            counts.doctrine + " Doctrines.";
        }}

        document.querySelectorAll("[data-filter-kind]").forEach(function (button) {{
          button.addEventListener("click", function () {{
            state.kind = button.getAttribute("data-filter-kind");
            setActive("[data-filter-kind]", "data-filter-kind", state.kind);
            applyFilters();
          }});
        }});
        document.querySelectorAll("[data-filter-faction]").forEach(function (button) {{
          button.addEventListener("click", function () {{
            state.faction = button.getAttribute("data-filter-faction");
            setActive("[data-filter-faction]", "data-filter-faction", state.faction);
            applyFilters();
          }});
        }});
        document.querySelectorAll("[data-filter-type]").forEach(function (button) {{
          button.addEventListener("click", function () {{
            state.type = button.getAttribute("data-filter-type");
            setActive("[data-filter-type]", "data-filter-type", state.type);
            applyFilters();
          }});
        }});
        search.addEventListener("input", applyFilters);
        setActive("[data-filter-kind]", "data-filter-kind", "all");
        setActive("[data-filter-faction]", "data-filter-faction", "all");
        setActive("[data-filter-type]", "data-filter-type", "all");
        applyFilters();
      }})();
    </script>
  </body>
</html>
"""


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="Fail if site/cards.html differs from generated output.",
    )
    args = parser.parse_args(argv)
    output = render_site(REPO_ROOT)
    if args.check:
        if not OUTPUT_PATH.is_file():
            print("ERROR: site/cards.html is missing. Run python tools/build_site_cards.py", file=sys.stderr)
            return 1
        current = OUTPUT_PATH.read_text(encoding="utf-8")
        if current != output:
            print(
                "ERROR: site/cards.html is out of date. Run python tools/build_site_cards.py",
                file=sys.stderr,
            )
            return 1
        print("GitHub Pages card list is up to date.")
        return 0
    OUTPUT_PATH.write_text(output, encoding="utf-8", newline="\n")
    print(f"Wrote {OUTPUT_PATH.relative_to(REPO_ROOT)}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
