# Iron Charter Card System - Gen-1 Alpha Redesign

Status: **Provisional Gen-1 alpha content and tooling.** The redesigned card
pool, keyword set, and cost weights are implementation choices authored by the
coding agent under delegated card-design authority (`DECISIONS.md` I-25,
I-43, and I-44). They live in content data and are intentionally tunable from
simulation reports; they are not immutable core rules or designer-frozen canon.

## 1. Faction design pillars

The redesigned set starts from five different mechanical loops instead of
parallel per-faction templates. Shared basic effects still exist, but each
faction has its own keyword, preferred card types, payoff timing, and weakness.

| Faction | Keyword | Primary loop | Signature effects | Tradeoff / weakness |
| --- | --- | --- | --- | --- |
| Industry | **Overclock** | Accumulate permanent capacity, then convert it into large units and permanent stat upgrades | Capacity growth, permanent +power/+toughness upgrades, unit anthems, salvage production | Needs time to set up; fewer disruptive interaction effects |
| Military | **Formation** | Attack early and often; turn each attack into team-wide combat pressure and reach | Attack-triggered buffs/damage/draw, high combat stats, defensive ambush Operations | Runs out of cards and reach in long games; weak at non-combat interaction |
| Commerce | **Dividend** | Convert unit deployment volume into life drain, cards, and leverage | Deploy-triggered life drain, card draw, bouncing opposing units, destroying opposing infrastructure | Lower raw defense; needs a board to realize deploy value |
| Government | **Levy** | Punish attacks and win through edicts, life advantage, and restrictive authority | Life gain, defensive team buffs, permanent removal, discard, retaliation damage | Slower proactive clock; relies on opponents committing or being taxed out |
| Underworld | **Exploit** | Trade life for cards, then convert deploy/attack pressure into drain and disruption | Self-damage draw, direct player damage, discard, bounce, stat debuffs | Fragile units and life totals; weak at sustained defense |

The proposed exile/next-Draw-Phase-return "Council" dream card is deferred and
is not part of this set. The engine does not yet implement an Exile zone,
targeted triggers, or delayed return effects.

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

| Keyword | Template | Effect | Cost points / amount |
| --- | --- | --- | --- |
| **Overclock** | Triggered, `turn_started` | Gain `{amount}` Industry capacity. | 3.00 |
| **Formation** | Triggered, `attack_declared` | Friendly units get `+{amount}/+0` until end of turn (`each` friendly scope) and each opponent loses 1 life. | 3.50 |
| **Dividend** | Triggered, `unit_deployed` | Each opponent loses `{amount}` life (`each` opponent scope). | 1.00 |
| **Levy** | Triggered, `attacked` | Each opponent loses `{amount}` life (`each` opponent scope). | 2.50 |
| **Exploit** | Activated, Development, once per turn, no resource cost | Lose `{amount}` life, draw a card, and each opponent loses 1 life (`each` opponent scope). | 2.50 |

Keyword rules text is shown on card faces as, for example,
`Overclock 2 (At the start of your turn, gain 2 Industry capacity.)`.
All keyword effects are built from the existing closed vocabulary; there is no
per-card script or eval hook.

## 3. Card set structure

- **75 mono-faction cards** (15 per faction), each with a printed cost and
  deterministic `mana_value` validated by the cost model.
- **10 Leaders** (2 per faction), mixing keyword bodies with distinct static,
  triggered, or activated payoffs.
- **15 Doctrines** (3 per faction). Each has a persistent starting effect and a
  once-per-turn Development ability with a costed, faction-shaped effect; no
  two factions share a complete Doctrine template.
- **5 mono starter decks** (40 cards each). Each starter deck contains all 15
  cards of its faction with 3 copies of the ten lower-cost cards and 2 copies
  of the five higher-cost cards, plus its primary-faction Leader and Doctrine.

Gen-1 content is still mono-faction only. Dual-faction cards, ordered-coalition
cards, and deckbuilding presets remain M4 scope.

## 4. Deterministic cost model

The tunable weights live in
[`data/sim/card-cost-model.json`](../data/sim/card-cost-model.json). The model
is applied by [`tools/card_cost.py`](../tools/card_cost.py), which CI runs as
`python tools/card_cost.py --check`.

Card/Leader points are:

```text
card points = card_base_points
            + power * unit_stat_weights.power
            + toughness * unit_stat_weights.toughness
            + sum(keyword cost_points_per_amount * keyword amount)
            + sum(raw ability points)
mana value  = max(eligible_min_mana, ceil(card points / points_per_mana))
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

1. Edit content JSON and/or the data-driven weights in `card-cost-model.json`
   (or `keywords.json` for keyword point values).
2. Run `python tools/card_cost.py --apply --check` to rewrite all printed costs,
   `mana_value` fields, and activated/Doctrine ability costs from the model and
   verify consistency. Rules text is authored copy and is not regenerated by
   `--apply`, so update any changed cost text manually.
3. Use `python tools/card_cost.py --explain <card_or_leader_id>` and
   `python tools/card_cost.py --suggest <points>` while designing cards.
4. Run simulations and the balance report/gate to evaluate win rates, pacing,
   and card contributions, then adjust content or model weights and repeat.

The current weights are a transparent calibration from the first simulation-led
balance pass, not final empirical constants. They are deliberately isolated in
data so balance sweeps can tune them without editing Python or GDScript rules.

### Balance pass notes (provisional)

The 2026-12-27 balance pass replaced the initial life-gain-heavy shell with
drain/reach effects and shortened quick 50-game 1v1 samples from roughly 22
turns to roughly 15.5-16 turns, with faction win rates clustered in the
45-55% range in those samples. Seeded simulations also exposed two AI issues
that were fixed: `PlayerView` now exposes a player's own Doctrine effects (not
opponents'), and `HeuristicBot` scores targeted/each-scope Doctrine effects so
targeted buff and each-unit abilities are actually activated. The full release
balance sweep still has residual flags to resolve in later tuning (notably
first-player rate and small-sample Leader/Doctrine outliers); the release gate
is not waived or re-baselined.

## 5. Published card list

`python tools/build_site_cards.py` renders the validated content into the
static GitHub Pages page `site/cards.html` (linked from the main site
navigation and hero). It lists every card, Leader, Doctrine, keyword, and
starter deck with search and faction/type/kind filters. `quality-gate` runs
`python tools/build_site_cards.py --check`, so content changes cannot leave the
published card list stale.
