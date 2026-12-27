# Iron Charter Card System - Gen-1 Tiered Alpha

Status: **Provisional Gen-1 alpha content and tooling.** The tiered 50-card
pool, ten-keyword set, Directive designs, tier names/ratios/caps, and cost
weights are implementation choices authored by the coding agent under delegated
card-design authority (`DECISIONS.md` I-25, I-43, I-44, I-45, I-46, P-16).
They live in content data and are intentionally tunable from simulation reports;
the tier/deckbuilding and keyword framework requested by the designer is
established direction for Gen-1, while the exact content numbers remain
provisional and are not immutable core rules or designer-frozen canon.

## 1. Faction design pillars

The tiered set starts from five different mechanical loops instead of parallel
per-faction templates. Each faction has two keywords and two Directives that
reinforce its preferred playstyle and win condition.

| Faction | Keywords | Primary loop | Signature Directives | Tradeoff / weakness |
| --- | --- | --- | --- | --- |
| Industry | **Overclock**, **Salvage** | Accumulate permanent capacity, convert it into large units, extra processing, and permanent stat upgrades | **Rolling Overtime** (ramp + extra processing), **Mass Production** (team permanent buff + draw) | Needs time to set up; fewer disruptive interaction effects |
| Military | **Formation**, **Ambush** | Attack early and often; turn each attack into team-wide combat pressure and reach | **Tactical Strike** (damage + draw), **Coordinated Push** (team combat buff + drain + draw) | Runs out of cards and reach in long games; weak at non-combat interaction |
| Commerce | **Dividend**, **Tariff** | Convert deploy volume and upkeep into life drain, cards, and leverage | **Hostile Takeover** (bounce + drain), **Leveraged Buyout** (infrastructure removal + draw + drain) | Lower raw defense; needs a board/upkeep to realize value |
| Government | **Levy**, **Garrison** | Punish attacks, tax opponents, and win through edicts, life advantage, and restrictive authority | **Regulatory Writ** (any-permanent removal + drain), **State of Emergency** (drain + discard + extra Doctrine activation + life) | Slower proactive clock; relies on opponents committing or being taxed out |
| Underworld | **Exploit**, **Poison** | Trade life for cards, then convert attack and deploy pressure into drain and disruption | **Shakedown** (discard + drain), **Extortion** (heavy drain + draw with life loss) | Fragile units and life totals; weak at sustained defense |

The proposed exile/next-Draw-Phase-return "Council" dream card remains deferred
and is not part of this set. The engine does not yet implement an Exile zone or
delayed return effects.

## 2. Keywords

Keyword definitions live in
[`data/generations/gen-01/keywords.json`](../data/generations/gen-01/keywords.json)
and are schema-validated by
[`data/schemas/keyword.schema.json`](../data/schemas/keyword.schema.json).
Each definition contains:

- `id`, `name`, `generation`, `description`;
- `cost_points_per_amount` for the deterministic cost model;
- `ability_template`, a closed-vocabulary ability whose numeric parameters may
  use the `{amount}` placeholder.

Cards and Leaders reference keywords with `keywords: [{"id": "...", "amount": n}]`
(`common.schema.json#/$defs/keyword_ref`; `amount` defaults to 1 and is limited
to 1-5). Keywords are allowed on units, infrastructure, and Leaders only; they
are not allowed on Directives or Operations. Cards do not duplicate the
expanded keyword ability in their own `abilities` array. `ContentRuntime`
expands each reference from `keywords.json` at runtime by substituting
`{amount}` and mapping the template through the same closed ability pipeline as
hand-authored abilities. Python validation rejects unknown or duplicate keyword
references, and Godot tests reject templates that use vocabulary outside the
supported effect/trigger/scope/duration sets.

Ten keywords are defined, two per faction:

| Keyword | Faction | Template | Effect | Cost points / amount |
| --- | --- | --- | --- | --- |
| **Overclock** | Industry | Triggered, `turn_started` | Gain `{amount}` Industry capacity. | 3.00 |
| **Salvage** | Industry | Triggered, `unit_destroyed` | Whenever another friendly unit is destroyed, gain `{amount}` Industry capacity and each opponent loses 1 life. | 2.50 |
| **Formation** | Military | Triggered, `attack_declared` | Friendly units get `+{amount}/+0` until end of turn (`each` friendly scope) and each opponent loses 1 life. | 3.50 |
| **Ambush** | Military | Triggered, `attacked` | Deal `{amount}` damage to each opposing unit (`each` opposing-unit scope). | 2.50 |
| **Dividend** | Commerce | Triggered, `unit_deployed` | Each opponent loses `{amount}` life (`each` opponent scope). | 1.00 |
| **Tariff** | Commerce | Triggered, `turn_started` | Each opponent loses `{amount}` life (`each` opponent scope). | 2.50 |
| **Levy** | Government | Triggered, `attacked` | Each opponent loses `{amount}` life (`each` opponent scope). | 2.50 |
| **Garrison** | Government | Triggered, `attacked` | Friendly units get `+0/+{amount}` until end of turn (`each` friendly scope). | 1.50 |
| **Exploit** | Underworld | Activated, Development, once per turn, no resource cost | Lose `{amount}` life, draw a card, and each opponent loses 1 life (`each` opponent scope). | 2.50 |
| **Poison** | Underworld | Triggered, `attack_declared` | Each opponent loses `{amount}` life (`each` opponent scope). | 1.00 |

Keyword rules text is shown on card faces as, for example,
`Overclock 2 (At the start of your turn, gain 2 Industry capacity.)`.
All keyword effects are built from the existing closed vocabulary; there is no
per-card script or eval hook. Salvage triggers only while its source unit is on
the battlefield, so it triggers when *another* friendly unit is destroyed (the
source's own destruction does not trigger it).

## 3. Tiers and deckbuilding

Tier definitions live in
[`data/generations/gen-01/tiers.json`](../data/generations/gen-01/tiers.json)
and are schema-validated by
[`data/schemas/tier.schema.json`](../data/schemas/tier.schema.json). Every card
and Leader carries a `tier` id. Leaders must use the `leader` tier (the highest
rank); other cards may use any non-leader tier.

| Tier | Rank | Shared copy limit in a deck | Mana-worth ratio |
| --- | --- | --- | --- |
| `tier_1` - Line | 1 | 20 total copies across all `tier_1` cards | 1.0x |
| `tier_2` - Specialist | 2 | 12 total copies across all `tier_2` cards | 1.1x |
| `tier_3` - Elite | 3 | 8 total copies across all `tier_3` cards | 1.2x |
| `leader` - Leader | 4 (highest) | 1 (Leader is selected separately, not in the 40-card deck) | 1.3x |

Tiers serve two roles for Gen-1:

1. **Shared deck copy limit.** A deck may contain at most the tier's
   `shared_copy_limit` cards from that tier in total (summed across every card
   of the tier, not per card). Standard also keeps a per-card `max_copies` of 4
   in `data/formats/standard.json`. For a mono-faction 40-card deck using all
   ten faction cards at 4 copies each, the exact tier totals are 20 Line + 12
   Specialist + 8 Elite = 40. In coalition decks the shared tier caps bind
   across both factions (for example, only 8 Elite cards total may appear even
   though each faction has two Elite cards).
2. **Mana-worth-to-cost ratio.** The deterministic cost model divides card
   points by `points_per_mana * mana_worth_ratio`, so higher tiers turn each
   printed mana into more card worth: a 1.2x Elite card needs fewer mana than a
   1.0x Line card with the same point total.

Deck validation (`src/core/deck_validation.gd`) enforces the shared tier copy
limits and rejects an unknown tier or a non-Leader card using the `leader` tier
(`ILLEGAL_CARD_TIER`, `TIER_COPY_LIMIT`). Applying tiers to Infrastructure,
Directive, and Operation cards as well as Units is an implementation choice so
every card participates in the shared copy-limit system; Leaders are always the
top tier. Tier names, exact caps, and ratios are provisional tuning values (see
`DECISIONS.md` U-13).

## 4. Card set structure

- **50 mono-faction cards** (10 per faction), each with a tier, printed cost,
  and deterministic `mana_value` validated by the cost model. Per-faction
  structure: 4 Units, 2 Infrastructure, 2 Operations, and 2 Directives,
  distributed as 5 `tier_1`, 3 `tier_2`, and 2 `tier_3` cards.
- **10 Leaders** (2 per faction), all `leader` tier, mixing keyword bodies with
  distinct static or activated payoffs.
- **10 Doctrines** (2 per faction). Each has a persistent starting effect and a
  once-per-turn Development ability with a costed, faction-shaped effect.
- **5 mono starter decks** (40 cards each). Each starter deck contains 4 copies
  of all 10 cards of its faction (20 `tier_1` + 12 `tier_2` + 8 `tier_3`),
  plus its primary-faction Leader and Doctrine.
- **10 Directives** (2 per faction) are intentionally compact, high-impact
  one-shot spells tied to faction identity rather than interchangeable
  damage/draw templates. Examples: Industry's **Rolling Overtime** grants
  capacity and an extra process this turn, while its **Mass Production**
  permanently grows the whole board; Government's **State of Emergency** taxes
  and strips opponents' hands while resetting its Doctrine activation; Military
  turns attacks into a **Coordinated Push**; Commerce leverages removal and
  draws through **Leveraged Buyout**; Underworld cashes life into cards with
  **Extortion**.

Gen-1 content is still mono-faction only. Dual-faction cards, ordered-coalition
cards, and deckbuilding presets remain M4 scope (P-11 remains Proposed).

## 5. Deterministic cost model

The tunable weights live in
[`data/sim/card-cost-model.json`](../data/sim/card-cost-model.json). The model
is applied by [`tools/card_cost.py`](../tools/card_cost.py), which CI runs as
`python tools/card_cost.py --check`.

Card/Leader points and tier-adjusted mana value are:

```text
card points = card_base_points
            + power * unit_stat_weights.power
            + toughness * unit_stat_weights.toughness
            + sum(keyword cost_points_per_amount * keyword amount)
            + sum(raw ability points)
mana value  = max(eligible_min_mana,
                  ceil(card points / (points_per_mana * tier.mana_worth_ratio)))
printed cost = (mana value - 1) generic + 1 primary-faction pip
```

Raw ability points use the effect weights in the model, modified by scope and
`each` multipliers, duration multipliers for `modify_stats`, and ability-kind
multipliers (static, trigger event, or activated with cost credit and
once-per-turn adjustment). Non-Directive activated abilities and Doctrine
activated abilities receive a deterministic resource cost derived from their
effect points:

```text
ability mana = max(1, ceil(effect points / ability_points_per_mana))
ability cost = (ability mana - 1) generic + 1 faction pip
```

Directive abilities keep `cost: null` because the printed Directive card cost
is paid when the card is played. Activated ability costs on cards and Leaders
are credited back into the card's total value by the model so cheap activated
abilities do not double-charge the printed card.

### Tuning workflow

1. Edit content JSON (`cards.json`, `leaders.json`, `doctrines.json`,
   `keywords.json`, `tiers.json`) and/or the data-driven weights in
   `card-cost-model.json`.
2. Run `python tools/card_cost.py --apply --check` to rewrite all printed costs,
   `mana_value` fields, and activated/Doctrine ability costs from the model and
   verify consistency. Rules text is authored copy and is not regenerated by
   `--apply`, so update any changed cost text manually.
3. Use `python tools/card_cost.py --explain <card_or_leader_id>` and
   `python tools/card_cost.py --suggest <points>` while designing cards.
4. Run content validation (`python tools/validate_content.py --fixtures`),
   simulations, and the balance report/gate to evaluate win rates, pacing, and
   card contributions, then adjust content, tiers, or model weights and repeat.

The current weights and tier ratios are a transparent calibration, not final
empirical constants. They are deliberately isolated in data so balance sweeps
can tune them without editing Python or GDScript rules.

### Balance pass notes (provisional)

The 2026-12-27 balance pass on the earlier 75-card pool tuned keyword/cost
weights and AI scoring, and fixed `PlayerView` to expose only a player's own
Doctrine effects. The 50-card tiered pool (I-45) and its redesigned Directives
are newer and require their own simulation-driven tuning: a `--profile quick`
seed `20261227` run over 150 matches across seven formats completed with 0
errors, 1v1 averaging 13.9 turns, and the scenario probe measuring 50 cards /
10 Leaders / 10 Doctrines / 74 abilities / 12 ops; those small samples are
provisional (faction win rates spread 20-80% in the 25-game matrix). Full
release-balance residual flags remain follow-up items and the release gate is
not waived or re-baselined.

## 6. Published card list

`python tools/build_site_cards.py` renders the validated content into the
static GitHub Pages page `site/cards.html` (linked from the main site
navigation and hero). It lists every card, Leader, Doctrine, keyword, tier, and
starter deck with search and faction/type/kind filters, including tier tags on
cards and Leaders. `quality-gate` runs
`python tools/build_site_cards.py --check`, so content changes cannot leave the
published card list stale.
