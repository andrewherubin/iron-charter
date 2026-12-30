"""Generate deterministic legal decks for all 25 faction/coalition combos.

Used by balance testing to sample deck permutations per combo (A+B != B+A).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import random
from pathlib import Path
from typing import Any

REPO = Path(__file__).resolve().parents[1]


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def load_cards(generation: str = "gen-01") -> list[dict]:
    cards: list[dict] = []
    cards_dir = REPO / "data" / "generations" / generation / "cards"
    for p in sorted(cards_dir.glob("*.json")):
        data = _load_json(p)
        if isinstance(data, list):
            cards.extend(data)
    return cards


def load_leaders(generation: str = "gen-01") -> list[dict]:
    data = _load_json(REPO / "data" / "generations" / generation / "leaders.json")
    return data if isinstance(data, list) else []


def load_doctrines(generation: str = "gen-01") -> list[dict]:
    data = _load_json(REPO / "data" / "generations" / generation / "doctrines.json")
    return data if isinstance(data, list) else []


def load_format(format_id: str) -> dict:
    return _load_json(REPO / "data" / "formats" / f"{format_id}.json")


def combos(factions: list[str]) -> list[tuple[str, str | None]]:
    out: list[tuple[str, str | None]] = []
    for a in factions:
        out.append((a, None))
        for b in factions:
            if a != b:
                out.append((a, b))
    return out


def _card_factions(card: dict) -> list[str]:
    return [str(f) for f in card.get("factions", [])]


def _is_eligible(card: dict, primary: str, secondary: str | None) -> bool:
    facs = _card_factions(card)
    allowed = {primary} if secondary is None else {primary, secondary}
    return bool(facs) and all(f in allowed for f in facs) and (primary in facs or (secondary is not None and secondary in facs))


def _role(card: dict, primary: str, secondary: str | None) -> str:
    facs = _card_factions(card)
    if secondary is None:
        return "primary"
    has_p = primary in facs
    has_s = secondary in facs if secondary else False
    if has_p and has_s:
        return "dual"
    if has_p:
        return "primary"
    if has_s:
        return "secondary"
    return "other"


def _tier(card: dict) -> str:
    return str(card.get("tier", "tier_1"))


def _ctype(card: dict) -> str:
    return str(card.get("type", "unit"))


def _pip_count(card: dict) -> int:
    pips = (card.get("cost") or {}).get("pips") or {}
    if not isinstance(pips, dict):
        return 0
    return sum(int(v) for v in pips.values())


def _stable_seed(*parts: Any) -> int:
    h = hashlib.sha256("|".join(str(p) for p in parts).encode("utf-8")).hexdigest()
    return int(h[:8], 16)


def _pick(rng: random.Random, items: list[dict], n: int, used: dict[str, int], max_copies: int, tier_limits: dict[str, int], tier_used: dict[str, int], shuffle: bool = True) -> list[dict]:
    picked: list[dict] = []
    pool = items[:]
    if shuffle:
        rng.shuffle(pool)
    for card in pool:
        if len(picked) >= n:
            break
        cid = str(card["id"])
        if used.get(cid, 0) >= max_copies:
            continue
        t = _tier(card)
        if tier_used.get(t, 0) >= int(tier_limits.get(t, 99)):
            continue
        # prefer cards not already used to increase variety
        copies = 1
        if used.get(cid, 0) == 0 and len(picked) + 2 <= n and max_copies >= 2 and tier_used.get(t, 0) + 2 <= int(tier_limits.get(t, 99)):
            copies = 2
        for _ in range(copies):
            if len(picked) >= n:
                break
            if used.get(cid, 0) >= max_copies:
                break
            if tier_used.get(t, 0) >= int(tier_limits.get(t, 99)):
                break
            picked.append(card)
            used[cid] = used.get(cid, 0) + 1
            tier_used[t] = tier_used.get(t, 0) + 1
    return picked


def build_deck(cards: list[dict], leaders: list[dict], doctrines: list[dict], fmt: dict, primary: str, secondary: str | None, seed: int, variant: int) -> dict | None:
    rng = random.Random(_stable_seed(seed, primary, secondary, variant))
    # Variant strategy: 0=balanced, 1=aggro (prefer low tier), 2=top-end (prefer higher tier)
    strategy = variant % 3
    rules = fmt.get("deck") or {}
    size = int(rules.get("size", 40))
    max_copies = int(rules.get("max_copies", 4))
    tier_limits = {str(k): int(v) for k, v in (rules.get("tier_copy_limits") or {}).items()}
    min_primary_only = int(rules.get("min_primary_only", 40 if secondary is None else 20))
    max_secondary_only = int(rules.get("max_secondary_only", 0 if secondary is None else 12))
    max_dual = int(rules.get("max_dual_faction", 0 if secondary is None else 8))
    min_units = int((rules.get("min_type_counts") or {}).get("unit", 24))
    coalition = rules.get("coalition") or {}
    min_secondary_dual_units = int(coalition.get("min_secondary_dual_units", 8))
    sec_non_unit_pip_max = int(coalition.get("secondary_only_non_unit_max_pips", 1))
    sec_pip_relax_units = int(coalition.get("secondary_pip_cap_relax_units", 10))

    eligible = [c for c in cards if _is_eligible(c, primary, secondary)]
    primary_cards = [c for c in eligible if _role(c, primary, secondary) == "primary"]
    secondary_cards = [c for c in eligible if _role(c, primary, secondary) == "secondary"]
    dual_cards = [c for c in eligible if _role(c, primary, secondary) == "dual"]

    # partition by type
    def by_type(items: list[dict], t: str) -> list[dict]:
        return [c for c in items if _ctype(c) == t]
    def by_non_unit(items: list[dict]) -> list[dict]:
        return [c for c in items if _ctype(c) != "unit"]

    used: dict[str, int] = {}
    tier_used: dict[str, int] = {}
    chosen: list[dict] = []

    def _tier_bias(items: list[dict]) -> list[dict]:
        if strategy == 1:
            # aggro: prefer tier_1 then tier_2
            order = {"tier_1": 0, "tier_2": 1, "tier_3": 2}
        elif strategy == 2:
            # top-end: prefer tier_2/tier_3
            order = {"tier_2": 0, "tier_3": 1, "tier_1": 2}
        else:
            order = {"tier_1": 0, "tier_2": 0, "tier_3": 0}
        items2 = items[:]
        rng.shuffle(items2)
        items2.sort(key=lambda c: order.get(_tier(c), 1))
        return items2

    def add(cards_list: list[dict], n: int) -> None:
        if n <= 0:
            return
        # bias ordering but keep randomness
        biased = _tier_bias(cards_list)
        chosen.extend(_pick(rng, biased, n, used, max_copies, tier_limits, tier_used, shuffle=False))

    # ensure unit minimums
    # primary units first
    primary_units = by_type(primary_cards, "unit")
    secondary_units = by_type(secondary_cards, "unit")
    dual_units = by_type(dual_cards, "unit")

    if secondary is None:
        add(primary_units, min_units)
        add(by_non_unit(primary_cards), size - len(chosen))
        add(primary_cards, size - len(chosen))
    else:
        # coalition: satisfy secondary/dual unit minimum and pip rules
        sec_unit_target = max(6, min_secondary_dual_units // 2)
        dual_unit_target = max(2, min_secondary_dual_units - sec_unit_target)
        # choose secondary units (respect pip cap for non-units later)
        add(primary_units, max(16, min_units - sec_unit_target - dual_unit_target))
        add(secondary_units, sec_unit_target)
        add(dual_units, dual_unit_target)
        # ensure overall unit min
        unit_count = sum(1 for c in chosen if _ctype(c) == "unit")
        if unit_count < min_units:
            add(primary_units + secondary_units + dual_units, min_units - unit_count)
        # add dual non-units up to max_dual
        dual_total = sum(1 for c in chosen if _role(c, primary, secondary) == "dual")
        if dual_total < max_dual:
            add(by_non_unit(dual_cards), min(2, max_dual - dual_total))
        # fill with primary
        add(by_non_unit(primary_cards), min(6, size - len(chosen)))
        add(primary_cards, size - len(chosen))
        # if still short, allow secondary (respecting max_secondary_only and pip cap)
        if len(chosen) < size:
            sec_non_units = [c for c in by_non_unit(secondary_cards) if _pip_count(c) <= sec_non_unit_pip_max]
            sec_total = sum(1 for c in chosen if _role(c, primary, secondary) == "secondary")
            # relax pip cap if enough secondary/dual units
            sec_dual_units = sum(1 for c in chosen if _role(c, primary, secondary) in ("secondary", "dual") and _ctype(c) == "unit")
            if sec_dual_units >= sec_pip_relax_units:
                sec_non_units = by_non_unit(secondary_cards)
            room = max(0, max_secondary_only - sec_total)
            add(sec_non_units, min(room, size - len(chosen)))
        # last resort fill
        if len(chosen) < size:
            add(secondary_cards + dual_cards + primary_cards, size - len(chosen))

    if len(chosen) < size:
        # try harder: allow any eligible with copy limits
        for c in eligible:
            if len(chosen) >= size:
                break
            cid = str(c["id"])
            t = _tier(c)
            if used.get(cid, 0) >= max_copies or tier_used.get(t, 0) >= int(tier_limits.get(t, 99)):
                continue
            chosen.append(c)
            used[cid] = used.get(cid, 0) + 1
            tier_used[t] = tier_used.get(t, 0) + 1

    if len(chosen) != size:
        return None

    # enforce composition counts by trimming/swapping (best-effort simple)
    # build counts
    def count_role(r: str) -> int:
        return sum(1 for c in chosen if _role(c, primary, secondary) == r)

    # trim overages
    def trim_role(r: str, limit: int) -> None:
        over = count_role(r) - limit
        if over <= 0:
            return
        for i in range(len(chosen) - 1, -1, -1):
            if over <= 0:
                break
            if _role(chosen[i], primary, secondary) == r and _ctype(chosen[i]) != "unit":
                cid = str(chosen[i]["id"]); t = _tier(chosen[i])
                used[cid] -= 1; tier_used[t] -= 1
                chosen.pop(i); over -= 1
        for i in range(len(chosen) - 1, -1, -1):
            if over <= 0:
                break
            if _role(chosen[i], primary, secondary) == r:
                cid = str(chosen[i]["id"]); t = _tier(chosen[i])
                used[cid] -= 1; tier_used[t] -= 1
                chosen.pop(i); over -= 1

    if secondary is not None:
        trim_role("secondary", max_secondary_only)
        trim_role("dual", max_dual)
        # refill primary
        while len(chosen) < size:
            added = _pick(rng, primary_cards, size - len(chosen), used, max_copies, tier_limits, tier_used)
            if not added:
                break
            chosen.extend(added)
        while len(chosen) > size:
            # remove excess primary non-unit
            removed = False
            for i in range(len(chosen) - 1, -1, -1):
                if _role(chosen[i], primary, secondary) == "primary" and _ctype(chosen[i]) != "unit":
                    cid=str(chosen[i]['id']); t=_tier(chosen[i]); used[cid]-=1; tier_used[t]-=1; chosen.pop(i); removed=True; break
            if not removed:
                c=chosen.pop(); used[str(c['id'])]-=1; tier_used[_tier(c)]-=1

    # final validation-like checks (light)
    unit_count = sum(1 for c in chosen if _ctype(c) == "unit")
    if unit_count < min_units:
        # swap some non-units for units
        for i in range(len(chosen) - 1, -1, -1):
            if unit_count >= min_units:
                break
            if _ctype(chosen[i]) == "unit":
                continue
            role = _role(chosen[i], primary, secondary)
            # find replacement unit of same role
            pool = [c for c in eligible if _ctype(c) == "unit" and _role(c, primary, secondary) == role]
            rng.shuffle(pool)
            repl = None
            for cand in pool:
                cid=str(cand['id']); t=_tier(cand)
                if used.get(cid,0) >= max_copies or tier_used.get(t,0) >= int(tier_limits.get(t,99)):
                    continue
                repl=cand; break
            if repl is None:
                continue
            old=chosen[i]; used[str(old['id'])]-=1; tier_used[_tier(old)]-=1
            chosen[i]=repl; used[str(repl['id'])]=used.get(str(repl['id']),0)+1; tier_used[_tier(repl)]=tier_used.get(_tier(repl),0)+1
            unit_count += 1

    if len(chosen) != size or sum(1 for c in chosen if _ctype(c) == "unit") < min_units:
        return None
    if secondary is None and count_role("primary") != size:
        return None
    if secondary is not None:
        if count_role("primary") < min_primary_only: return None
        if count_role("secondary") > max_secondary_only: return None
        if count_role("dual") > max_dual: return None
        sec_dual_units = sum(1 for c in chosen if _role(c, primary, secondary) in ("secondary", "dual") and _ctype(c) == "unit")
        if sec_dual_units < min_secondary_dual_units: return None
        # pip cap on secondary-only non-units
        for c in chosen:
            if _role(c, primary, secondary) == "secondary" and _ctype(c) != "unit":
                if _pip_count(c) > sec_non_unit_pip_max and sec_dual_units < sec_pip_relax_units:
                    return None

    # leader/doctrine
    fac_leaders = [l for l in leaders if str(l.get("faction")) == primary]
    fac_doctrines = [d for d in doctrines if str(d.get("faction")) == primary]
    if not fac_leaders or not fac_doctrines:
        return None
    leader = fac_leaders[variant % len(fac_leaders)]
    doctrine = fac_doctrines[variant % len(fac_doctrines)]

    # compress to card/count entries
    counts: dict[str, int] = {}
    for c in chosen:
        cid=str(c['id']); counts[cid]=counts.get(cid,0)+1
    entries=[{"card": cid, "count": cnt} for cid,cnt in sorted(counts.items())]
    name = f"{primary.title()}" + (f"/{secondary.title()}" if secondary else "") + f" Sample {variant+1}"
    deck = {
        "schema_version": 1,
        "name": name,
        "generation": "gen-01",
        "format": "standard",
        "primary_faction": primary,
        "secondary_faction": secondary,
        "leader": str(leader["id"]),
        "doctrine": str(doctrine["id"]),
        "cards": entries,
        "tags": ["sample", "generated", primary] + ([secondary, "coalition"] if secondary else ["mono"]),
    }
    return deck


def generate_all(seed: int = 1, variants: int = 2, generation: str = "gen-01") -> list[dict]:
    cards = load_cards(generation)
    leaders = load_leaders(generation)
    doctrines = load_doctrines(generation)
    fmt = load_format("standard")
    factions = sorted({str(f) for c in cards for f in c.get("factions", [])})
    out = []
    for primary, secondary in combos(factions):
        for v in range(variants):
            deck = build_deck(cards, leaders, doctrines, fmt, primary, secondary, seed, v)
            if deck is None:
                # retry with different variant offset
                for extra in range(1, 6):
                    deck = build_deck(cards, leaders, doctrines, fmt, primary, secondary, seed, v + extra * 10)
                    if deck is not None:
                        break
            if deck is None:
                print(f"WARN: could not generate {primary}/{secondary} v{v}")
                continue
            suffix = f"{primary[:3]}" + (f"_{secondary[:3]}" if secondary else "_solo")
            deck["__id"] = f"sample_{suffix}_v{v+1}"
            out.append(deck)
    return out


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--variants", type=int, default=2)
    ap.add_argument("--out-dir", default="data/decks/sampled")
    ap.add_argument("--clean", action="store_true")
    args = ap.parse_args(argv)
    out_dir = REPO / args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)
    if args.clean:
        for p in out_dir.glob("sample_*.json"):
            p.unlink()
    decks = generate_all(seed=args.seed, variants=args.variants)
    for d in decks:
        did = d.pop("__id")
        p = out_dir / f"{did}.json"
        p.write_text(json.dumps(d, indent=2) + "\n", encoding="utf-8")
        print("wrote", p.relative_to(REPO))
    print(f"total {len(decks)} decks")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
