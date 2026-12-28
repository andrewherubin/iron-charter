# Iron Charter Card System - Gen-1 Tiered Alpha (Faction Deep Dive)

> **Reset note (RESET-10):** Schema v1 remains the live legacy content format for the
> 56-card iteration described in this file. The new **schema v2** uniform
> `AbilitySpec` definition format, named selectors, typed keyword params, legacy
> compiler (`tools/legacy_v2_compiler.py`), and `content_hash` replay metadata are
> documented in [§8](#8-schema-v2-uniform-abilityspec-selectors-and-legacy-adapter-reset-10).

Status: **Provisional Gen-1 alpha content and tooling.** The tiered 56-card
pool (50 base + 6 showcase cards), 15-keyword set, Leader/Doctrine/Directive designs, tier names/ratios/caps,
and cost weights are implementation choices authored by the coding agent under
delegated card-design authority (`DECISIONS.md` I-25, I-43, I-44, I-45, I-46,
I-47, I-48, I-56, P-16). They live in content data and are intentionally tunable from
simulation reports. The designer-requested direction is established: all cards
including non-Units are tiered, tier efficiency rises with tier, each faction
has its own playstyle, and Leaders/Doctrines are powerful strategy-defining
pieces; exact numbers and names remain provisional and subject to playtest.

## 1. Faction design pillars

Each faction has three keywords (15 total) and two Directives that reinforce its
own engine and win condition. Five parallel faction deep-dive subagents drafted
the redesigns; the integrated set below is the current implemented baseline.

| Faction | Keywords | Primary loop | Signature Directives | Leader / Doctrine plan | Tradeoff / weakness |
| --- | --- | --- | --- | --- | --- |
| Industry | **Overclock**, **Retrofit**, **Salvage** | Compound Industry capacity into permanent stats, extra processing, tokens, and a wide/tall board; the only faction with deliberate capacity ramp | **Rolling Overtime** (capacity + Foundry Worker token + extra processing), **Mass Production** (team permanent buff + chosen unit extra buff + draw) | **Foreman Halden** wide deploy refunds + team aura; **Artificer Prime** Overclock/Retrofit tall engine; **Assembly Line** power aura + card/process engine; **Industrial Consolidation** toughness aura + permanent fortification | Slower setup, fragile infrastructure, limited interaction, needs board + cards |
| Military | **Formation**, **Ambush**, **Barrage** | Attack early and often; attacks buff the team and clear blockers before blocks; go wide with Recruit tokens and pin key blockers | **Tactical Strike** (pin an opposing unit + draw), **Coordinated Push** (team combat buff + AoE + draw) | **Marshal Vance** defensive sniper/paid ping (no static team aura); **Captain of the Vanguard** tempo draw + team pump; **Combined Arms Command** setup Recruit token + +1 power team pump/draw; **Fire Superiority** power aura + AoE/pump | Board-dependent, no life gain or noncombat reach, vulnerable to removal/bounce |
| Commerce | **Dividend**, **Brokerage**, **Tariff** | Drain and card flow through deploy/upkeep triggers, then tax the opponent's next turn with Debt and leverage tempo/damage | **Hostile Takeover** (2 damage + Debt), **Leveraged Buyout** (2 damage + 2 Debt) | **Chief Factor Marlow** Dividend 2 + team aura go-wide; **Trade Magnate** deploy drain/life + Brokerage Debt; **Open Ledger** setup draw + repeatable draw/drain activation; **Venture Capital** life buffer + repeatable drain/Debt | Low raw stats, mana-hungry engines, board-dependent assets |
| Government | **Levy**, **Garrison**, **Fortify** | Tax attacks, fortify the board with Shield, and grind with card flow, removal, and discard | **Regulatory Writ** (any-permanent removal + drain + Shield), **State of Emergency** (discard/drain + Shield + extra Doctrine activation) | **High Magistrate** Levy tax + opposing power debuff; **Chancellor of Works** Fortify/Garrison infrastructure engine; **Civic Administration** setup Shield + Shield/draw/drain engine; **Civil Defense** toughness aura + permanent fortification + drain | Slow proactive clock, dependent on opponent attacks or infrastructure; weak when ignored |
| Underworld | **Exploit**, **Hit**, **Poison** | Pay life for cards and tempo, ping blockers on attack, bleed opponents out, and recycle destroyed Units from the Graveyard | **Shakedown** (mass discard + drain + draw), **Extortion** (heavy drain + draw with life loss); **Street Tax** and **Assassin's Guild** recover Units | **The Spymaster** 3/4 deploy draw + drain + Exploit; **The Crime Lord** 3/3 Hit/Poison attack pressure + paid removal; **Black Market** setup draw + card/drain engine (lose 1); **Assassin's Guild** power aura + Graveyard recovery/drain | Fragile low-toughness bodies, self-damage, no life gain, can deck itself |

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

Fifteen keywords are defined, three per faction:

| Keyword | Faction | Template | Effect | Cost points / amount |
| --- | --- | --- | --- | --- |
| **Overclock** | Industry | Triggered, `turn_started` | Gain `{amount}` generic capacity. | 3.00 |
| **Retrofit** | Industry | Activated, Development, once/turn, pay 1 Industry | Friendly unit gets `+{amount}/+{amount}` permanently. | 2.00 |
| **Salvage** | Industry | Triggered, `unit_destroyed` | Whenever another friendly unit is destroyed, gain `{amount}` generic capacity and each opponent loses 1 life. | 2.50 |
| **Formation** | Military | Triggered, `attack_declared` | Friendly units get `+{amount}/+{amount}` until end of turn (`each` friendly scope). | 3.50 |
| **Ambush** | Military | Triggered, `attacked` | Deal `{amount}` damage to each opposing unit (`each` opposing-unit scope). | 2.50 |
| **Barrage** | Military | Triggered, `attack_declared` | Deal `{amount}` damage to each opposing unit (`each` opposing-unit scope). | 3.00 |
| **Dividend** | Commerce | Triggered, `unit_deployed` | Each opponent loses `{amount}` life (`each` opponent scope). | 1.00 |
| **Brokerage** | Commerce | Activated, Development, once/turn, pay 1 Commerce | Draw a card and each opponent gains `{amount}` Debt. | 2.00 |
| **Tariff** | Commerce | Triggered, `turn_started` | Each opponent loses `{amount}` life (`each` opponent scope). | 2.50 |
| **Levy** | Government | Triggered, `attacked` | Each opponent loses `{amount}` life and you gain 1 Shield. | 3.00 |
| **Garrison** | Government | Triggered, `attacked` | Friendly units get `+{amount}/+{amount}` until end of turn (`each` friendly scope). | 2.50 |
| **Fortify** | Government | Triggered, `infrastructure_deployed` | Whenever you deploy an infrastructure, gain `{amount}` Shield. | 2.50 |
| **Exploit** | Underworld | Activated, Development, once/turn, no resource cost | Lose `{amount}` life, draw that many cards, and each opponent loses 1 life. | 2.00 |
| **Hit** | Underworld | Triggered, `attack_declared` | Deal `{amount}` damage to an opposing unit (single target). | 2.25 |
| **Poison** | Underworld | Triggered, `attack_declared` | Each opponent loses `{amount}` life (`each` opponent scope). | 1.00 |

Keyword rules text is shown on card faces as, for example,
`Overclock 2 (At the start of your turn, gain 2 generic capacity.)`.
All keyword effects are built from the existing closed vocabulary; there is no
per-card script or eval hook. Salvage triggers only while its source unit is on
the battlefield, so it triggers when *another* friendly unit is destroyed.
Retrofit's template has a fixed 1-Industry activation cost and is used at amount
1 in Gen-1 alpha content. Fortify triggers from the `infrastructure_deployed`
event for the deploying player after the infrastructure enters the battlefield,
so a Fortify infrastructure triggers itself and any friendly Fortify/Chancellor
sources. Brokerage adds Debt and Levy/Fortify grant Shield through the
core-mechanics extension (`GAME_RULES.md` §10.6, `DECISIONS.md` I-48).

## 3. Tiers and deckbuilding

Tier definitions live in
[`data/generations/gen-01/tiers.json`](../data/generations/gen-01/tiers.json)
and are schema-validated by
[`data/schemas/tier.schema.json`](../data/schemas/tier.schema.json). Every card
and Leader carries a `tier` id, including **non-Unit cards (Infrastructure,
Directive, Operation)**. Leaders must use the `leader` tier (the highest rank);
other cards may use any non-leader tier.

| Tier | Rank | Shared copy limit in a deck | Mana-worth ratio |
| --- | --- | --- | --- |
| `tier_1` - Line | 1 | 20 total copies across all `tier_1` cards | 1.0x |
| `tier_2` - Specialist | 2 | 12 total copies across all `tier_2` cards | 1.2x |
| `tier_3` - Elite | 3 | 8 total copies across all `tier_3` cards | 1.4x |
| `leader` - Leader | 4 (highest) | 1 (Leader is selected separately, not in the 40-card deck) | 1.6x |

Formats may optionally extend deck construction for a named format id: `mono_faction`, `allowed_tiers`, `tier_copy_limits`, and `tier_max_copies` (`data/schemas/format.schema.json`). Gen-1 now includes `standard` (unchanged 40-card / max 4 / tier caps 20/12/8 rules) and the **Proposed** `solo_starter` format (40 cards, mono-faction, `tier_1` only, max 8 copies per card, `tier_1` shared cap 40). `DeckValidation` rejects cards outside a format's allowed tiers with `CARD_TIER_NOT_ALLOWED`; each deck file declares its `format` id and `MatchSetup` validates against it. The five starter presets use `solo_starter` (8 copies of each of the five `tier_1` cards per faction); five `*_standard.json` presets preserve the former 4x10 Standard lists. The Underworld starter currently uses The Crime Lord (`und_leader_2`) with Black Market (`und_doctrine_1`) as a Proposed SD-U4 exception pending designer sign-off.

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
   printed mana into more card worth: a 1.4x Elite card or 1.6x Leader needs
   fewer mana than a 1.0x Line card with the same point total.

Deck validation (`src/core/deck_validation.gd`) enforces the shared tier copy
limits and rejects an unknown tier or a non-Leader card using the `leader` tier
(`ILLEGAL_CARD_TIER`, `TIER_COPY_LIMIT`). All non-Unit cards are tiered and
consume the same shared tier caps as Units. Tier names, exact caps, and ratios
are provisional content tuning values (`DECISIONS.md` U-13).

## 4. Card set structure

- **56 mono-faction cards** (11–12 per faction: Industry 11, Military 11,
  Commerce 11, Government 12, Underworld 11), stored per faction in
  `data/generations/gen-01/cards/{industry,military,commerce,government,underworld}.json`
  (dual-faction cards, if any, in `dual_faction.json`) and loaded in sorted
  filename order by `tools/content_io.py` and `src/content/content_db.gd`. Each
  card has a tier, printed cost,
  and deterministic `mana_value` validated by the cost model. The original
  50-card base per faction has 4 Units, 2 Infrastructure, 2 Operations, and
  2 Directives distributed as 5 `tier_1`, 3 `tier_2`, 2 `tier_3`; six new
  `tier_2`/`tier_3` showcase cards exercise the new mechanics (see below).
- **10 Leaders** (2 per faction), all `leader` tier, designed as powerful
  build-around engines rather than stat-only bodies. Examples: Artificer Prime
  combines Overclock 2 with Retrofit 1; Captain of the Vanguard turns spare
  mana into cards and a team power swing; Chancellor of Works turns
  infrastructure deployment into Shield and drain; The Crime Lord turns
  attacks into targeted removal and board pressure.
- **10 Doctrines** (2 per faction). Each has a persistent starting/continuous
  effect and a once-per-turn Development ability. Continuous auras and setup
  effects make Doctrines true strategy engines: Assembly Line and Fire
  Superiority/Assassin's Guild/Civil Defense change every friendly unit;
  Industrial Consolidation and Civil Defense concentrate permanent stats;
  Combined Arms Command starts with a Recruit token; Civic Administration starts
  with 2 Shield; Black Market and Open Ledger provide setup draw and repeatable
  card/drain/Debt value; Assassin's Guild recovers Graveyard Units; Venture
  Capital drains opponents and adds Debt every turn.
- **10 Directives** (2 per faction) are one-shot Development spells tailored to
  each strategy: Rolling Overtime and Mass Production for Industry's engine,
  Tactical Strike (Pin + draw) and Coordinated Push for Military's combat math,
  Hostile Takeover and Leveraged Buyout for Commerce's damage and Debt,
  Regulatory Writ and State of Emergency for Government's removal/Shield,
  Shakedown and Extortion for Underworld's attrition/reach.
- **5 mono starter decks** (40 cards each, `solo_starter` format, Proposed).
  Each starter deck contains 8 copies of each of the faction's five `tier_1`
  cards (`*_card_01`..`*_card_05`), plus its primary-faction Leader and Doctrine
  (Underworld uses The Crime Lord `und_leader_2` provisionally; others use
  `_leader_1` / `_doctrine_1`).
- **5 Standard faction presets** (`*_standard.json`, `standard` format). Each
  preserves the 4 copies of all 10 faction cards (20 `tier_1` + 12 `tier_2` +
  8 `tier_3`) with `_leader_1` / `_doctrine_1`.

Gen-1 content is still mono-faction only. Dual-faction cards, ordered-coalition
cards, and deckbuilding presets remain M4 scope (P-11 remains Proposed).

## 5. Doctrine, trigger, and core-mechanics semantics

The closed vocabulary remains authoritative; no per-card scripts, hidden
information, stack, or new randomness is introduced. Deterministic engine
extensions support the redesigned Doctrines, keywords, and the 2026-12-27
core-mechanics package:

- **Continuous Doctrine stat auras.** `persistent_effect.effects` may contain
  `modify_stats` with scope `friendly_unit`/`friendly_leader`, non-zero
  power/toughness, and duration `while_source_on_battlefield` (meaning while
  the Doctrine owner is alive). `StatEffects.recompute` adds these auras to
  matching friendly cards on the battlefield; they do not mutate base stats,
  stack additively with temporary effects and static auras, apply to future
  deployments/deployed Leaders, and stop when the owner is eliminated.
- **One-time Doctrine setup draw.** `persistent_effect.effects` may contain
  `draw_cards`; `Checkpoint.apply_persistent_doctrine_effects` applies it once
  during setup after opening hands are dealt, drawing from the existing deck
  order and stopping without elimination if the deck is empty.
- **`infrastructure_deployed` trigger window.** Schema-validated
  `trigger_event` value emitted for the deploying player after an
  Infrastructure enters the battlefield under their control. Used by
  Fortify and infrastructure-matters Leaders/Doctrines.
- `extra_processing` and `extra_activation` reset the existing per-turn
  Processing/Doctrine flags, enabling explicit extra uses described by cards
  such as Rolling Overtime/Assembly Line and Open Ledger/State of Emergency.
  They do not reset other allowances.
- **Core-mechanics vocabulary (`GAME_RULES.md` §10.6, I-48):** `create_token`
  creates 1/1 token Units from `tokens.json` (Foundry Worker for Industry,
  Recruit for Military) which vanish when they leave the battlefield;
  `gain_shield` grants player-level Shield that absorbs the next damage to that
  player (combat or effect damage; `lose_life` bypasses it); `add_debt` gives
  opponents Debt paid from primary-faction available resources at their next
  Start Phase; `pin_unit` stops an opposing Unit/Leader from attacking or
  blocking until its controller's next Start Phase; and `recover_unit` returns
  the topmost Unit card from the Graveyard to hand. Setup persistent effects
  also support `gain_shield` (Civic Administration) and `create_token`
  (Combined Arms Command). `PlayerView` exposes `shield` and `debt`, and cards
  expose `pinned`/`is_token` metadata to the UI. This package is **Proposed**
  pending designer confirmation; numbers/costs are provisional tuning values.
- **Processed-pile reclaim (`GAME_RULES.md` §10.6b, I-51):** any card leaving
  Processing Zone removes the +1 capacity it granted (chosen faction for
  dual-faction), clamps available, clears `processed_faction`, and emits
  `resource_capacity_lost` + `processing_left`. `reclaim_processed` (deterministic
  own pile, count/faction filter) and `move_from_processing` (targeted
  `own_processed`/`opposing_processed`/`any_processed`, `each`) move cards to
  `hand`, `graveyard`, `battlefield`, or `deck_top` with destination cleanup.
  Showcase card: Industry `ind_card_11` **Reclamation Works** (triggered
  `processing_left` draw + activated `move_from_processing`/`reclaim_processed`).
- **Exile/blink/death prevention (`GAME_RULES.md` §10.6a, I-52):** per-player
  public face-up Exile zone (`GameState` SCHEMA_VERSION 2, PlayerView public,
  serialized/replay); `exile`, `blink`, `exile_on_death`, and `return_from_exile`
  ops; new `friendly_permanent`, graveyard-card, and exile-card scopes. Exiling
  is not destruction/death, tokens vanish, Leaders do not pay tax, and exiled
  cards cannot be recovered/revived by Graveyard effects. `blink` returns with
  summoning sickness and deployment triggers (`via: blink`); `exile_on_death`
  replaces destruction only. Showcase cards: Military `mil_card_11` **Withdraw
  and Fire** (`blink`), Government `gov_card_11` **Writ of Exile** (`exile` +
  `return_from_exile`, optional zero-target resolution), and Government `gov_card_12`
  **Continuity Bunker** (`exile_on_death`). Withdraw and Fire also creates a
  Recruit token and draws a card. UI support: public Exile pile tile/inspection
  modal, pile-card target selection/drag-drop for graveyard/exile/processed
  scopes, badges/details/trigger labels, and event feedback motion (I-59).
- **Graveyard-source triggers (`GAME_RULES.md` §10.6c, I-53):** optional ability
  `source_zone: graveyard` (triggered abilities on Units/Infrastructure only;
  rejected on Leaders/Operations/Directives/Tokens) and trigger event
  `card_entered_graveyard`; graveyard-source abilities trigger from public
  Graveyard with APNAP/player ordering, fizzle if source leaves before
  resolution, and support `another_card` anti-recursion condition. Showcase
  card: Commerce `com_card_11` **Probate Executor** (Graveyard draw trigger).
- **Sacrifice (`GAME_RULES.md` §10.6d, I-54):** `sacrifice` op with friendly,
  forced/opposing, and `each` permanent scopes; not destruction (no
  `*_destroyed` events/triggers), tokens vanish, Leaders to Leader Zone +2 tax;
  new trigger events `unit_sacrificed`, `permanent_sacrificed`,
  `leader_sacrificed` routed to the sacrificing/controller player; condition
  `sacrificed_nontoken`; true sacrifice-as-resource-cost deferred. Showcase
  card: Underworld `und_card_11` **Bone Broker** (sacrifice activation and
  sacrifice-trigger payoffs).
- **Generic resource pool (`GAME_RULES.md` §10.6e, I-55):** neutral `generic`
  resource in `GameState.RESOURCE_IDS`/`resources`, refresh/no carry-over,
  PlayerView/UI `GEN` chip, payment/default priority, `gain_resource_capacity`
  `faction: generic`, and conversion of current capacity-gain effects
  (Overclock, Salvage, Halden, Assembly Line, Rolling Overtime) to generic;
  processing stays colored; Debt remains primary-faction only.

**Trigger conditions.** Triggered abilities and Operations may declare a
schema-validated parameter-free `condition` id evaluated against the trigger
context; null/empty always passes and unknown ids fail closed. Gen-1 defines
`destroyed_nontoken` (used by Spare Parts), `another_card` (graveyard-entry
anti-self-recursion), and `sacrificed_nontoken`.

**Trigger events.** Baseline plus `infrastructure_deployed`,
`card_entered_graveyard` (non-token cards entering a player's Graveyard,
owner-scoped), `processing_left` (card leaves owner's Processing Zone),
`unit_sacrificed`, `permanent_sacrificed`, and `leader_sacrificed`.

Unsupported/deferred concepts: search, cost reductions, full replacement-effect
stacks (only `exile_on_death` on destruction is implemented), sacrifice-as-cost
target selection before resource payment. Engine coverage, six showcase cards,
and the Exile/pile/targeting UI cover processed reclaim, Exile/Blink/death-exile,
graveyard triggers, and sacrifice; unrepresented scopes/durations remain
engine-tested synthetic coverage.

## 6. Deterministic cost model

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
effective ratio = points_per_mana * tier.mana_worth_ratio * (1 + color_efficiency_bonus)
mana value      = max(eligible_min_mana, ceil(card points / effective ratio))
pips            = colored-pip schedule at mana value (<= mana value)
printed cost    = (mana value - pips) generic + pips colored pips
```

Raw ability points use the effect weights in the model, modified by scope and
`each` multipliers, duration multipliers for `modify_stats`, and ability-kind
multipliers (static, trigger event, or activated with cost credit and
once-per-turn adjustment). The `infrastructure_deployed` trigger has a 0.8
trigger multiplier. Non-Directive activated abilities and Doctrine activated
abilities receive a deterministic resource cost derived from their effect
points:

```text
effective ability mana = max(1, ceil(effect points / (ability_points_per_mana * (1 + color_efficiency_bonus))))
ability cost = (ability mana - pips) generic + pips colored pips
```

**Colored-pip intensification and multi-faction costs (Proposed, I-56):**
the cost model's `colored_pip_schedule` sets colored pips by mana value instead
of one pip per card: cards use thresholds `1->1, 2->2, 4->3, 6->4, 8->5, 10->6`
(max 6, clamped to mana value); abilities/Doctrines use
`1->1, 2->2, 4->3, 6->4` (max 4). Multi-faction costs allocate pips in primary
order: primary takes the remainder, each additional faction receives up to
`multicolor_secondary_pips` (1) pip when pips are available. `color_efficiency`
adds a provisional power/consistency tradeoff for heavier colored demands:
`+0.08` when the base pip demand spans multiple factions, plus
`+0.03 * (pips - pip_intensity_threshold + 1)` at or above threshold 4, capped
at 0.20, applied to cards and abilities from the base no-efficiency pip demand
(current Gen-1 mono cards/abilities do not reach the threshold, so no mana
values changed; future 2-color/heavy-pip cards can convert the harder colored
requirement into one mana of extra power). `card_cost.py --apply --check`
rewrites exact `generic` + per-faction pip splits; `--suggest --factions a,b
[--ability]` previews multi-faction plans. Gen-1 cards now commonly require 2-3
colored pips (e.g., MV2 = `0 generic + 2 faction`, MV4 = `1 generic + 3
faction`); all authored rules text cost lines were updated to match.

Directive abilities keep `cost: null` because the printed Directive card cost
is paid when the card is played. Core-mechanics effects are priced by the model
(`create_token` 1.5/count, `gain_shield` 0.6/amount, `add_debt` 0.9/amount,
`pin_unit` 2.0 flat, `recover_unit` 1.4/count, `reclaim_processed`/
`move_from_processing` 1.4 base with destination multipliers, `sacrifice` 1.5
signed by friendly/forced scope, `exile` 2.7, `blink` 2.0, `exile_on_death` 1.8
with duration multipliers, `return_from_exile` 1.2), all provisional tuning
values. Generic capacity uses a provisional `generic_capacity_multiplier` 0.95. Keyword templates with fixed activation costs
(Retrofit: 1 Industry; Brokerage: 1 Commerce; Exploit: no resource cost) carry
those costs in `keywords.json`; `card_cost.py` prices keyword cards from
`cost_points_per_amount`, while keyword template activation costs are
validated as schema data. Activated ability costs on cards and Leaders are
credited back into the card's total value by the model so cheap activated
abilities do not double-charge the printed card.

### Tuning workflow

1. Edit content JSON (`cards/{industry,military,commerce,government,underworld}.json`
   per faction, `leaders.json`, `doctrines.json`, `keywords.json`, `tiers.json`)
   and/or the data-driven weights in `card-cost-model.json`.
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

The 2026-12-27 earlier balance pass on the 75-card pool tuned keyword/cost
weights and AI scoring, and fixed `PlayerView` to expose only a player's own
Doctrine effects. The tiered 50-card pool was then expanded by the I-47
faction deep dive to 15 keywords and reworked Leaders/Doctrines/Directives. A
`--profile quick` seed `20261227` run over 150 matches across seven formats
completed with 0 errors; 1v1 averaged 11.5 turns, the scenario probe measured
50 cards / 10 Leaders / 10 Doctrines / 91 abilities and 12 ops, and the small
25-game faction matrix was directional only (Commerce 8-2, Government 8-2,
Industry 4-6, Military 4-6, Underworld 1-9; first player 17/25). The full
release-balance residual flags remain follow-up items and the release gate is
not waived or re-baselined.

After the I-48 core-mechanics pass, a fresh `--profile quick` seed `20261227` run
over 150 matches across seven formats again completed with 0 errors: 1v1 averaged
14.6 turns, the scenario probe measured 50 cards / 10 Leaders / 10 Doctrines /
91 abilities and 17 effect ops, and capacity gain happened only for Industry
(12.8 per 1v1 game; all other factions 0.0), confirming ramp is now concentrated.
The small 25-game 1v1 faction matrix was Commerce 9-1, Industry 7-3, Military 5-5,
Government 3-7, Underworld 1-9 (first player 15/25), and telemetry recorded
Shield, Debt, tokens, and Pinning in real matches. These samples are noisy and
directional only; faction/card tuning (particularly Underworld and Government)
and full release-gate certification remain follow-up work.

### Tuning pass notes (provisional)

The I-60 showcase/starter tuning pass fixed `Writ of Exile` (optional zero-target
`each`, opposing-unit target, Shield, clarified Leader return), buffed `Withdraw
and Fire` (adds a Recruit token + draw), reduced Military starter dominance
(Counterattack = 1 Recruit + 1 AoE damage, Combined Arms +1/+1, Vanguard
Scout/Formation Drummer 1/1, Vance loses static aura), and rebalanced Commerce
starter/Standard outliers (Open Ledger and Venture Capital changed, Contract
Enforcer 2/2, Commission Agent 3/3, Hostile Takeover loses draw, Leveraged
Buyout destroys an opposing unit + draw 1, Spymaster 3/4). A custom deterministic
starter round-robin (25 pairings x 8 games, HeuristicBot) moved spread from
71.8 to 25.0 points (single-bank final: Industry 54.7%, Military 62.5%, Commerce
39.1%, Government 56.2%, Underworld 37.5%); Standard Commerce remains the main
residual outlier and Government mirror pacing (~32 turns) remains unresolved.
See `docs/balance-spikes/certification-baseline.md` and `DECISIONS.md` I-60 for
commands, caveats, and remaining Proposed/Unresolved items.

### Rebalance pass notes (provisional, I-61)

The I-61 rebalance pass tuned Military (Counterattack creates 1 Recruit + 1
opponent life loss; Combined Arms activation +1 power only), Commerce (Fine
Print drain 3/gain 2; Investment Fund loses Brokerage; Hostile Takeover 2
damage + Debt; Leveraged Buyout 2 damage + 2 Debt; Open Ledger activation adds
1 drain), Government (Civic Administration starts 2 Shield, activation
1 generic + 2 Government gain 1 Shield/draw 1/drain 3), Underworld
(Spymaster 3/4 deploy draw+drain with no self-loss; Crime Lord 3/3; Black
Market self-loss 1) and Industry (Mass Production chosen-unit bonus +1/+1).
Two-seed deterministic HeuristicBot round-robin probes (G=8/ordered pairing,
400 games/format pooled, 128 cross games/faction pooled) moved starter spread
from 51.6 to 11.7 points and Standard spread from 53.2 to 12.5 points; all
pooled starter/standard faction rates fell within 40-60% (starter: Ind 43.0,
Mil 53.1, Com 48.4, Gov 50.8, Und 54.7; Standard: Ind 57.0, Mil 46.9, Com 55.5,
Gov 46.1, Und 44.5); Government mirrors improved to 23.9/29.3 turns with zero
probe mirror deck-outs. Residual structural issues remain Proposed/Unresolved:
Standard Government Shield-stall pacing, first-player edge (~57.5% cross),
starter Commerce/Underworld matchup polarization (21.9/78.1), Standard
Commerce shell still strongest (~55.5%) with Investment Fund near-unplayed,
and Underworld fragility/self-damage.

## 7. Published card list

`python tools/build_site_cards.py` renders the validated content into the
static GitHub Pages page `site/cards.html` (linked from the main site
navigation and hero). It lists every card, Leader, Doctrine, keyword, tier, and
starter deck with search and faction/type/kind filters, including tier tags on
cards and Leaders. `quality-gate` runs
`python tools/build_site_cards.py --check`, so content changes cannot leave the
published card list stale.

## 8. Schema v2: uniform AbilitySpec, selectors, and legacy adapter (RESET-10)

**Classification:** Implementation choice (schema/code shape), building on the
reset direction and Proposed launch vocabulary in `docs/design-reset/CANONICAL_LEXICON.md`.
This section describes the coexistence bridge while the legacy 56-card content
remains the live v1 pool; it does not promote any Proposed design rule to
Established.

### 8.1 Files and coexistence

- **Legacy v1 schemas** remain in `data/schemas/*.schema.json` and continue to
  validate the live `data/generations/gen-01/**` files unchanged.
- **Schema v2** lives in `data/schemas/schema-v2/`: `common.schema.json`
  (`$defs.ability`, `selector`, `effect`, `keyword_ref`, `keyword_param_spec`),
  `card.schema.json`, `leader.schema.json`, `doctrine.schema.json`,
  `keyword.schema.json`, `token.schema.json`, `instance.schema.json`
  (definition/instance split shape), and `manifest.schema.json`.
- **Fixtures**: `tests/fixtures/content-v2/{valid,invalid}/<schema>/` exercise
  valid and expected-invalid v2 shapes, including rejection of legacy
  `targets`/`target`/`each`, legacy keyword `amount`, flattened Doctrine
  `persistent_effect`/`activated_ability`, `ability_template`, and the reserved
  `replacement` ability kind.
- **Legacy compiler**: `tools/legacy_v2_compiler.py --check` deterministically
  compiles the live legacy v1 definitions (56 cards, 10 Leaders, 10 Doctrines,
  15 keywords, 2 tokens) into `data/compiled/gen-01-v2/` (`cards.json`,
  `leaders.json`, `doctrines.json`, `keywords.json`, `tokens.json`,
  `factions.json`, `tiers.json`, `generation.json`, and `manifest.json`).
  `quality-gate` runs `--check`, and `tools/validate_content.py` validates the
  compiled bundle against schema v2 and recomputes its `content_hash`.

### 8.2 Uniform AbilitySpec and named selectors

- Every definition kind (card types including Directive and Operation, Leaders,
  Doctrines, tokens, keywords) has one uniform `abilities: [AbilitySpec]` array.
  `AbilitySpec.kind` is `static`, `triggered`, or `activated`; `replacement` is
  reserved and not exposed in v2. Doctrines no longer use flattened
  `persistent_effect`/`activated_ability`; keywords no longer use
  `ability_template`; Directives/Operations are not reduced to a first ability
  in the definition.
- `target`/`targets`/`each` are removed from v2 capabilities and effects
  (`additionalProperties: false` rejects them). An ability declares named slots
  in `selectors: {<slot>: {controller, zone?, kinds?, filters?, count?, min?,
  optional?, all?, chooser?}}`; effects reference a slot with `"selector"`.
  `all: true` replaces legacy `each: true`; controller relations come from the
  canonical selector_relations table and zones/kinds are closed enums.
- Keyword parameters are typed: a keyword definition declares
  `params: {"n": {"type": "bounded_int", "min": 1, "max": 5, "default": 1}}`
  and its abilities use `{n}` placeholders; references use
  `keywords: [{"id": "muster", "params": {"n": 2}}]` (no legacy `amount`).
  Semantic validation checks placeholder names, reference param names, bounds,
  and defaults.
- The Godot `ContentRuntime` adapter accepts both v1 and v2 definitions and
  compiles them to the same runtime dictionary shape. Legacy v1 paths remain
  live: `card_def_to_runtime`, `leader_def_to_runtime`,
  `doctrine_def_to_runtime`, `token_def_to_runtime`, and
  `definition_abilities` detect `schema_version: 2` and map v2 abilities,
  selectors, and typed keyword params losslessly to the legacy runtime carrier
  fields (`effects`, `trigger`, `target`, `each`) required by the current
  engine. Directive/Operation runtime configs retain uniform `abilities` while
  also exposing the legacy carrier fields used by the engine during migration.

### 8.3 Definition/instance split and content_hash

- `GameState` card instances carry `card_id` identity plus per-instance state
  (zone, controller, readiness, damage, counters, etc.);
  `schema-v2/instance.schema.json` defines the target split shape (instances
  never embed definitions). During the strangler migration the engine still
  materializes runtime definition fields on instances for existing consumers;
  the split input path is available via
  `ContentRuntime.runtime_definition_registry(content)` +
  `ContentRuntime.reference_config(card_id)` (`{"card_id": ...}` deck/leader
  configs resolved by `GameEngine`), and `ContentDB.load_compiled_v2()` loads
  the compiled v2 bundle with its `schema_version: 2`, `rules_version`, and
  `content_hash`.
- `content_hash` is the deterministic SHA-256 over canonical content definitions
  plus schema/rules version (`ContentRuntime.content_hash`, mirrored by
  `tools/legacy_v2_compiler.py`; empty/whole-float/null canonicalization matches
  `GameState.canonicalize`). `MatchSetup` puts the loaded content's
  `content_hash` into match config; `GameState` stores it and includes it in
  snapshot/state hash when present; `GameEngine.serialize()` writes a top-level
  `content_hash` replay header and `deserialize()` restores it.
- **Golden replay parity:** synthetic configs without `content_hash` omit the
  field from `GameState.to_dict()`. The golden replay state hash is
  `58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf`
  after the RESET-13 intentional migration (canonical `turn_started`, phase
  start/end, and permanent-entry/play event emissions advance `next_event_seq`;
  state and replay determinism are unchanged). Legacy v1 and compiled v2 definitions compile to identical
  runtime configs (cards, Leaders, Doctrines, tokens, `definition_abilities`),
  and a seeded deterministic match run on both produces identical legal
  actions, event logs, and state hashes (`tests/unit/core/schema_v2_runtime_test.gd`).

### 8.4 Commands

```bash
python tools/legacy_v2_compiler.py --write     # regenerate data/compiled/gen-01-v2/
python tools/legacy_v2_compiler.py --check     # CI staleness check (in quality-gate)
python tools/validate_content.py --fixtures    # v1 + v2 schemas, fixtures, compiled bundle
python tools/tests/test_vocabulary_drift.py    # schema v2 + compiled content drift
```

Out of scope for RESET-10: new effect ops, AST evaluation/decisions, new
keywords/content, Edicts (deferred per D-11), and reset card authoring (later
work packages).

## 9. YAML source pipeline: schema, compiler, lint, scaffolder (RESET-19)

**Classification:** Implementation choice implementing accepted decisions
**D-13** (compiled artifacts/manifest/site committed + checked; contract tests;
archive policy) and **D-16** (declarative YAML source + typed Python compiler
into canonical JSON; no spreadsheet round-trip). **D-11** is respected: no Edict
content or vocabulary is added here.

### 9.1 Coexistence with the live legacy pool

The live legacy 56-card iteration remains the active runtime content: this
work package does **not** convert it to YAML and does **not** change
`data/generations/gen-01/cards/*.json`, `keywords.json`, `leaders.json`,
`doctrines.json`, `tokens.json`, `tiers.json`, `factions.json`, or the live
`manifest.json`. Reset content is authored as YAML under
`data/generations/gen-01/source/` and compiles into an isolated dev bundle:

```text
data/generations/gen-01/source/
  set.yaml                         # generation metadata, sets, status policy, pool targets, factions, tiers
  cards/<faction>/<card_id>.yaml   # cards/dual_faction/<id>.yaml for future dual cards
  keywords/<keyword_id>.yaml
  tokens/<token_id>.yaml
  leaders/<leader_id>.yaml
  doctrines/<doctrine_id>.yaml
  decks/<deck_id>.yaml             # compiled to dev/decks only; README explains MVP scope

data/generations/gen-01/compiled/  # generated; committed + checked (D-13c); never hand-edit
  runtime/                         # ONLY `accepted` source entries (the future cutover pool)
    generation.json, factions.json, tiers.json, keywords.json, tokens.json,
    leaders.json, doctrines.json, cards/<faction>.json [cards/dual_faction.json], [decks/<id>.json]
  dev/                             # `accepted` + `experimental` + `draft` entries (dev/review only)
    (same layout)
  manifest.json                    # RESET-07 contract + source_hash/compiler/status-filter/sets/pool_targets
  design-index.json                # design metadata, cost/mana_value, keyword refs, structured ability summaries
```

Lifecycle filtering: only `accepted` entries enter `compiled/runtime/`; the
sample reset cards are `experimental` so the runtime pool is currently empty
(no designer batch acceptance yet, D-13e). `draft`/`experimental` compile into
`compiled/dev/` and the manifest only. `archived` source entries are validated
at source-schema level but excluded from both compiled pools, manifest entries,
and design-index entries; they are recorded in `archived_ids` and
`design-index.json.archived` (with `replaced_by`/`archive_reason` in `design`).
The compiler never reads legacy JSON definitions or the legacy manifest.

Initial source (RESET-19) was two launch keyword templates, one token profile,
three experimental cards, one Leader, and one Doctrine. It has since grown into
the **RESET-30 vertical slice**: all 13 launch keyword templates
(`data/generations/gen-01/source/keywords/`), both token profiles
(`citizen_token`, `conscript_token`), 10 experimental cards (2 per faction, 1
Unit + 1 non-Unit), 5 Leaders, and 5 Doctrines, documented in
`docs/design-reset/slice-review.md`. These prove generated keyword reminders,
generated text, hand-authored rules-text drift checks, derived card/ability
costs, schema-v2 validation, and closed-vocabulary runtime probes without
touching the live pool. Token capability flags (`cannot_block`, `must_attack`)
are carried by the `conscript_token` source profile (RESET-17B).

### 9.2 Source schemas and strictness

Declarative JSON Schema draft 2020-12 files live in
`data/schemas/source/`: `common.schema.json`, `card.schema.json`,
`keyword.schema.json`, `token.schema.json`, `leader.schema.json`,
`doctrine.schema.json`, `deck.schema.json`, and `set.schema.json`. Source
shapes are closed (`additionalProperties: false`) and authoring-only fields
(`status`, `set`, `design`, keyword `reminder`) are stripped or transformed
before schema-v2 compiled output. Source `effect_op` / `trigger_event` /
duration / selector enums mirror schema-v2's closed enums today (drift test:
`test_source_schema_enums_match_schema_v2`); reset-only ops/events land when
RESET-13/16/17 extend schema v2 and this source schema together.

YAML loading is strict (`PyYAML==6.0.5` pinned in
`tools/requirements-dev.txt`): custom tags are impossible under `safe_load`, and
the compiler additionally rejects anchors/aliases (`YAML_ALIAS_NOT_ALLOWED`),
duplicate mapping keys (`DUPLICATE_KEY`), non-string keys, and malformed YAML
(`YAML_PARSE_ERROR`). There are no macros, fragments, expressions,
conditionals, or per-card code; source is data only (D-16). Effect/ability
shapes follow schema v2: uniform `abilities` (`static`/`triggered`/`activated`),
named `selectors` slots referenced by `selector`, typed keyword params, and no
legacy `targets`/`target`/`each`/`amount` fields.

Authoring defaults injected by the compiler: `schema_version: 2`,
`generation` from `set.yaml`, derived `tags`
(`[type, factions..., gen01, tier]` / `[keyword, gen01]` / `[token, factions...,
gen01]` / `[leader, faction, gen01, leader_tier]` / `[doctrine, faction,
gen01]`), unit-only `stats` (non-units emit `stats: null`), selector
`count`/`min` defaults (`min: 0` when `optional: true`), activated `timing:
development`, keyword params default-filled from the keyword definition, and
`flavor` → `flavor_text`. Printed card/Leader costs, `mana_value`, and
non-Directive activated ability costs are derived by default from the
deterministic model in `data/sim/card-cost-model.json` via `tools/card_cost.py`
(adapter in `content_compile.py` maps schema-v2 selectors back to cost-model
scopes).

**Authored ability costs (RESET-14 component authoring).** Activated ability
`cost` and AST `may` effect `cost` may now be authored in source as either:

- the simple legacy resource map `{generic: 0, pips: {military: 2}}`, or
- an explicit closed component list matching schema-v2 / RESET-14:
  `resources` (`generic` 0-20, `pips` 0-10 per faction), `commit` (= Exert,
  optional `target` defaulting to this unit), `sacrifice` (`target`),
  `discard` (`selector`), `exile` (`selector`), `lose_life` (`amount` 1-99,
  optional `player`: `controller`/`self`), `spend_counter` (`counter`:
  `command`/`leverage`, `amount` 1-99, optional `player`),
  `remove_counter` (`counter`: `+1/+1`, `amount` 1-99, `target`). Component
  lists hold 1-8 items; cost targets are a declared ability selector slot, a
  CostTargets legacy alias (`self`, `friendly_unit`, `own_hand`, ...), or an
  inline selector object. Cost modifiers, discounts, surcharges, alternate
  costs, and temporary-resource costs are reserved and rejected by both the
  source schema and lint (`COST_MODIFIER_NOT_ALLOWED`).

The compiler normalizes component key/pip order, validates component shape,
bounds, and selector references (`INVALID_ABILITY_COST`, `UNKNOWN_SELECTOR`),
and preserves authored costs instead of deriving a resource cost for that
ability. Directives are one-shot card-play effects (their `activated` ability
is flattened into card resolution by the runtime), so they cannot author an
activation cost (`ABILITY_COST_NOT_ALLOWED`); optional trigger costs belong on
an AST `may` effect's `cost` and triggered/static abilities cannot carry a
top-level `cost` (`SOURCE_SCHEMA`/`ABILITY_COST_NOT_ALLOWED`). Cards without an
authored activated cost keep the model-derived cost unchanged.

Cost text is deterministic for both forms: legacy resource maps render
`Pay <resource phrase>` (for example `Pay 1 Industry`) and component lists
render an action clause such as `Pay 2 Military and spend 2 Command` or
`Spend 2 Leverage` (`render_cost_phrase` / `render_cost_clause` in
`content_compile.py`). The clause is emitted in generated rules text and
checked against hand-authored text for ability and non-keyword `may` optional
costs. Cost-model evaluation is consistent with existing conventions:
`card_cost.mana_value` sums the resources part of either form, activated
ability points credit resource mana plus non-resource components via
`cost_component_points` weights scaled by `ability_cost_credit_per_mana`, and
`may` effect costs continue to subtract their `cost_component_points` value.
Example explicit component cost:

```yaml
- kind: activated
  name: Press the Ranks
  timing: development
  once_per_turn: true
  cost:
  - type: resources
    generic: 0
    pips: {military: 2}
  - type: spend_counter
    counter: command
    amount: 2
  effects:
  - op: create_token
    token: conscript_token
    count: 2
    controller: controller
```

### 9.3 Generated text, keyword reminders, and hand-authored rules text

The compiler always generates the keyword reminder line(s) from the keyword
definition (`Name N (reminder with {n} substituted)`) and prepends them to
`rules_text`. For non-keyword abilities it uses a deterministic renderer for
the closed schema-v2 effect vocabulary (`render_effect_phrase` /
`render_ability_line`), including trigger phrases, selector/filter phrases,
duration suffixes, `(once each turn)`, and the derived or authored cost phrase
(`render_cost_phrase`, e.g. `{generic: 1, pips: {industry: 2}}` → `1 generic
and 2 Industry`, and component lists → `Pay 2 Military and spend 2 Command`).
An AST `may` effect with a `cost` renders as `you may <cost clause> to
<effects>`. Cards with unique abilities whose wording cannot be generated
must supply hand-authored `rules_text` for the non-keyword portion
(`RULES_TEXT_REQUIRED` otherwise); keyword lines are still generated. The
hand-authored text is preserved in compiled output and lint-checked for:
keyword names/amounts (`TEXT_KEYWORD_MISSING`, `TEXT_KEYWORD_MISMATCH`), cost
phrase drift for ability costs and non-keyword `may` optional costs
(`TEXT_COST_MISMATCH`), op alignment (`LIFE_LOSS_OP_MISMATCH`,
`LIFE_LOSS_TEXT_MISMATCH`, `DAMAGE_OP_MISMATCH`, `DAMAGE_TEXT_MISMATCH`,
`DEBT_OP_MISMATCH`), banned vocabulary, and cost modifiers. This is the only
text drift gate — there is no free-form NLG for arbitrary ASTs in this MVP
(out of scope; RESET-16/17 may extend the phrase renderer as new ops land).

Sample keyword description: reminder `When this unit enters from your hand,
create {n} 1/1 Citizen tokens.` compiles to keyword `description` `... create
N 1/1 Citizen tokens.` and card text `Muster 2 (When this unit enters from
your hand, create 2 1/1 Citizen tokens.)`.

### 9.4 Lint rules (`tools/content_lint.py`)

`tools/content_lint.py` is the shared lint tool (`ContentLinter` is meant to be
extended by RESET-20 rather than forked). Rules implemented here, with stable
codes:

- banned legacy/reserved keywords and vocabulary: `BANNED_KEYWORD`,
  `BANNED_VOCABULARY` (15 legacy keywords plus reserved/cut names such as
  Shield, Mandate, Toll, Requisition, Racket, Operate, Drill, Stockpile,
  Augment; lexicon §2.5/§7);
- reserved/cut vocabulary in mechanics: `LEGACY_OP`, `RESERVED_OP`,
  `LEGACY_TRIGGER`, `RESERVED_TRIGGER`, `LEGACY_CONDITION`, `UNKNOWN_OP`,
  `UNKNOWN_TRIGGER`, `UNKNOWN_CONDITION`;
- allowed card types/status/sets: `CARD_TYPE_NOT_ALLOWED`, `STATUS_INVALID`,
  `STATUS_NOT_ALLOWED`, `UNKNOWN_SET`;
- keyword caps and placement: `KEYWORD_COUNT_MAX` (never 3),
  `KEYWORD_PAIR_NOT_APPROVED` (2 keywords require
  `design.keyword_pair_approval`), `KEYWORD_PAIR_FACTION_CAP` (≤2 approved
  two-keyword cards per faction), `KEYWORD_PLACEMENT` (keyword registry
  `allowed_card_types`, e.g. launch keywords are unit-only; no keywords on
  Directive/Operation);
- parameter bounds: `KEYWORD_PARAM_BOUNDS` (ref below min/above max;
  `elite_max` value allowed only on `tier_3`; keyword definition max/elite_max
  may not exceed registry launch bounds; launch keywords declare only `n`),
  plus compile-time `KEYWORD_PARAM_UNDECLARED`, `UNKNOWN_KEYWORD_PARAM`,
  `KEYWORD_MISSING_PARAM`, `UNKNOWN_KEYWORD`;
- text/op alignment and drift: `TEXT_KEYWORD_MISSING`, `TEXT_KEYWORD_MISMATCH`,
  `TEXT_COST_MISMATCH`, `LIFE_LOSS_OP_MISMATCH`, `LIFE_LOSS_TEXT_MISMATCH`,
  `DAMAGE_OP_MISMATCH`, `DAMAGE_TEXT_MISMATCH`, `DEBT_OP_MISMATCH`;
- FFA and cost policy: `EACH_OPPONENT_PER_ATTACK` (each_opponent selector/text
  on `unit_attacks`, `attack_declared`, `attacked`, `unit_blocks`,
  `unit_blocked`), `COST_MODIFIER_NOT_ALLOWED` (cost modifier keys such as
  `cost_modifier`/`discount`/`alternate_cost`/`surcharge` on abilities,
  components, or effects, top-level `cost` on non-activated abilities, or
  source text like "costs 1 less");
- authored component cost bounds/vocabulary: `COST_COMPONENT_NOT_ALLOWED`
  (unknown component type), `COST_COUNTER_NOT_ALLOWED` (`spend_counter` must
  be `command`/`leverage`; `remove_counter` must be `+1/+1`),
  `COST_PARAM_BOUNDS` (component list 1-8, `resources` generic 0-20 / pips
  0-10, `spend_counter` within launch caps Command 1-5 / Leverage 1-6,
  `lose_life`/`remove_counter` amounts 1-99, or invalid legacy resource map
  bounds), `COST_PARAM_INVALID` (unknown component fields, missing
  target/selector fields, invalid player enum), plus compiler diagnostics
  `INVALID_ABILITY_COST`, `ABILITY_COST_NOT_ALLOWED` (cost on a Directive or
  non-activated ability), and `UNKNOWN_SELECTOR` (cost target not a declared
  selector slot/CostTargets alias);
- allow-lists: `TOKEN_NOT_ALLOWED` (token definitions and `create_token` refs
  restricted to launch tokens `citizen_token`/`conscript_token`),
  `COUNTER_NOT_ALLOWED` (`debt`, `ward`, `command`, `leverage`, `+1/+1`),
  `STATUS_NOT_ALLOWED` (`pinned`);
- identity/names/paths: `ID_CONVENTION` (semantic IDs:
  `<fac>_<u|i|x|o>_<slug>`, dual `dual_<letter>_<slug>`, `<fac>_l_<slug>`,
  `<fac>_d_<slug>`, `<slug>_token`, bare keyword id), `CARD_PATH_FACTION`,
  `PATH_ID_MISMATCH`, `DUPLICATE_ID`, `DUPLICATE_NAME`, `NAME_COLLISION` with
  the global launch namespace (keywords/statuses/counters/tokens/subsystems);
- complexity budget (RESET-20, `LEX §2.8`): `CARD_COMPLEXITY_LIMIT` (more
  than 2 ability/keyword slots on one card unless `design.complex_approval`),
  `COMPLEX_FACTION_CAP` (≤2 approved complex cards per faction),
  `ABILITY_COMPLEXITY_LIMIT` (≤3 named selectors per ability);
- pool shape, cross-exemplar tracking, and compiled-artifact freshness
  (RESET-20; pool checks auto-run when the source pool reaches
  `pool_targets.cards_total.min`, or when `--pool-shape` forces them):
  `POOL_TOTAL_CARDS`, `POOL_FACTION_CARDS`, `POOL_FACTION_UNITS_MIN`,
  `POOL_FACTION_NON_UNITS_MIN`, `POOL_FACTION_NON_UNIT_TYPES_MIN`,
  `POOL_UNIT_SHARE_MIN`, `POOL_TIER_UNIT_FLOOR`, `POOL_TIER_NON_UNIT_FLOOR`,
  `POOL_TIER_UNIT_SHARE_MIN`, `POOL_NON_UNIT_TYPE_CAP`, `POOL_TIER_SHARE`,
  `POOL_FACTION_LEADERS_MIN`, `POOL_FACTION_DOCTRINES_MIN`,
  `KEYWORD_DEFINITION_MISSING`, `KEYWORD_CARD_MIN`, `CROSS_EXEMPLAR_MISSING`,
  `CROSS_EXEMPLAR_ALPHA_MIN`, `COMPILED_OUTPUT_STALE` (when
  `compiled/` exists and differs from freshly compiled source);
- compile diagnostics (schema/YAML/reference errors) are surfaced with their
  own stable codes (`SOURCE_SCHEMA`, `DUPLICATE_KEY`, `YAML_ALIAS_NOT_ALLOWED`,
  `UNKNOWN_SELECTOR`, `MISSING_SELECTOR`, `PLACEHOLDER_NOT_ALLOWED`,
  `RULES_TEXT_REQUIRED`, `COMPILED_SCHEMA`, `UNKNOWN_CARD`/`UNKNOWN_LEADER`/
  `UNKNOWN_DOCTRINE`, etc.).

`--all-statuses` is accepted (lint validates all source statuses);
`--card <id>` filters to a single definition; `--pool-shape`/`--no-pool-shape`
force or skip pool-shape/cross-exemplar checks. Pool targets live in
`set.yaml` (`pool_targets`), including per-faction Unit/non-Unit floors, tier
floors/shares, non-Unit type cap/share, keyword card minimum, and cross-exemplar
minimum.

### 9.4a Reset format flags and deck validation (RESET-20)

Feature-flagged reset formats live beside the untouched legacy formats until
cutover: `data/formats/standard_reset.json` and
`data/formats/solo_starter_reset.json`. They encode D-06..D-09:
`min_type_counts.unit = 24` (`UNIT_MAJORITY_MIN`; other type floors/ceilings use
`TYPE_COUNT_MIN`/`TYPE_COUNT_MAX`), `starting_life = 24`,
`second_player_bonus_capacity_turns = 2`, `second_player_first_turn_extra_draw =
0`, tier ceilings `24/16/12`, Solo Starter `tier_1`-only mono 3U+1I+1X x8
(Infrastructure required/exact 8, Directive/Operation max 8), and coalition
rules `min_secondary_dual_units = 8` (`COALITION_SECONDARY_UNITS_MIN`),
secondary-only non-Unit secondary pips ≤1 (`COALITION_SECONDARY_PIP`; relaxed at
10 secondary/dual Units; dual-faction cards are exempt). Enforcement is mirrored
in `src/core/deck_validation.gd`, `tools/validate_content.py`,
`src/sim/deck_counting.gd`/`deck_sampler.gd` (DP/sampling constraints),
`deck_features.gd` (`secondary_dual_units`, `secondary_only_non_unit_cards`),
`deck_candidates.gd`, and `deck_starters.gd`. Legacy `standard`/`solo_starter`
formats and decks remain unchanged and valid until RESET-50 cutover. Synthetic
passing/failing fixtures live in `tests/fixtures/decks/` (also covering
RESET-32 starter shape fixtures).

**Reset alpha source decks (RESET-45).** The ten experimental reset presets are
authored as explicit-card-list YAML source in
`data/generations/gen-01/source/decks/` (`<faction>_starter.yaml` and
`<faction>_standard.yaml`; schema `data/schemas/source/deck.schema.json`) and
compile to `data/generations/gen-01/compiled/dev/decks/*.json` (never to
`compiled/runtime/` or live `data/decks/` while `status: experimental`).
Starters use `solo_starter_reset` (40 cards, 8 copies × 3 tier_1 Units + 1
Infrastructure + 1 Directive/Operation); Standard presets use `standard_reset`
(40 cards, max 4 copies, 27 Units, all 13 faction pool cards, tier totals within
24/16/12). Each faction splits its two Leaders and two Doctrines across its
starter and standard preset. Deck legality and shape contracts are covered by
`tests/unit/core/reset_alpha_decks_test.gd` and
`tools/tests/test_reset45_alpha_decks.py`.

### 9.5 Scaffolder (`tools/card_new.py`)

Assigns a stable semantic ID from faction/type/name (for example Government
unit "Tax Assessor" → `gov_u_tax_assessor`), rejects duplicate IDs and
duplicate display names, and writes canonical YAML with `status` plus a
`design` block (intent, role, assumptions, source_decision, notes). Templates:

```bash
python tools/card_new.py --faction government --type unit --name "Tax Assessor"
python tools/card_new.py --type infrastructure --faction industry --name "Work Bench"
python tools/card_new.py --type directive --faction government --name "Public Notice"
python tools/card_new.py --type operation --faction underworld --name "Quiet Favor"
python tools/card_new.py --kind leader --faction government --name "Magistrate Aldous"
python tools/card_new.py --kind doctrine --faction government --name "Civic Ledger"
python tools/card_new.py --kind keyword --name "Relay Call"
python tools/card_new.py --kind token --name "Conscript"
python tools/card_new.py --faction government --secondary-faction industry --type unit --name "Joint Inspector"
```

Non-unit card templates include an explicitly temporary placeholder ability
marked in `design.assumptions`; drafts compile and lint immediately so the
author can replace mechanics and re-run compile/lint. IDs are never renumbered
or reused; `--id` is validated against the same convention.

### 9.6 Manifest and fingerprint integration (RESET-07)

`tools/build_manifest.py` was refactored into a shared `compose_manifest(...)`
plus `hash_content_map(...)` while preserving the live legacy manifest output
byte-for-byte (`build_manifest.py --check` remains unchanged). The source
compiler calls the same composer with `schema_version: 2`, `rules_version` from
`set.yaml` (`0.2-reset`), `status_lookup` from source lifecycle, and the policy
`active_statuses` (`["accepted"]`). The compiled manifest keeps the RESET-07
contract fields (`manifest_version`, `schema_version`, `rules_version`,
`generation`, `generation_name`, `active_set`, `content_hash`,
`content_fingerprint`, `counts`, `active_pool`, `entries`) and adds:
`compiler`, `compiler_version`, `source_hash` (over sorted source YAML files),
`source_status_filter` (`runtime_statuses`/`dev_statuses`), `sets`,
`pool_targets` (from `set.yaml`), `source_file_count`, `archived_ids`, and
`content_hash` hashed over compiled runtime+dev JSON (manifest/design-index
excluded). `content_fingerprint` is the normalized-id-based RESET-07
fingerprint over compiled gameplay definitions. `--check` detects stale/edited
compiled output, missing/unexpected compiled files, and text drift.

### 9.7 Commands and CI

```bash
python tools/content_compile.py compile            # regenerate compiled/{runtime,dev}/, manifest, design-index
python tools/content_compile.py --check            # CI: compile + stale/edited output + text drift
python tools/content_compile.py compile --card gov_u_tax_assessor   # single-card JSON to stdout
python tools/content_compile.py format             # canonicalise YAML source (idempotent)
python tools/content_compile.py format --check
python tools/content_lint.py                       # shared lint (all statuses)
python tools/content_lint.py --card gov_u_tax_assessor
python tools/card_new.py --faction government --type unit --name "Tax Assessor"
```

`tools/ci.py` (`quality-gate`) now runs `content_compile.py --check` and
`content_lint.py` alongside the existing checks; the CI job name/contract is
unchanged. `format` canonicalises YAML through PyYAML and does not preserve
comments — design rationale belongs in the `design` metadata block, not YAML
comments.

### 9.8 Out of scope / follow-ups

- RESET-16 completed the full 13-keyword template pipeline, typed params/probes,
  compile-time literal expansion, and template-derived keyword cost weights (see §10).
- RESET-13/16/17: extend schema-v2/source effect/trigger vocabulary for
  reset-only ops/events and token capability flags; then extend the phrase
  renderer and lint allow-lists.
- RESET-20: pool-shape/composition, cross-exemplar, complexity-budget lint
  rules built on `ContentLinter`/manifest targets.
- RESET-45: explicit starter/Standard source decks and 65-card alpha dev
  bundle are integrated (`data/generations/gen-01/source/decks/` →
  `compiled/dev/decks/`; see §9.9 and `docs/design-reset/reset-alpha-pool.md`);
  recipe/derivation macros remain out of scope. RESET-48: v2-aware
  site/catalog rendering (`build_site_cards.py` still reads legacy v1 keyword
  `amount` shape; live `site/cards.html` is unchanged).
- Godot loading: the compiled dev bundle is schema-v2 validated and mirrors the
  RESET-10 v2 bundle shape; `ContentDB.load_dev_content("gen-01")` loads the
  read-only compiled dev bundle for dev/test harnesses, probes, and UI preview
  without touching the live legacy path (`ContentDB.load_content`), which stays
  live until cutover. `ContentDB.load_compiled_v2` still targets the fixed
  legacy `data/compiled/gen-01-v2/` path.
- No legacy 56-card YAML migration (D-13a); no spreadsheet import/round-trip
  (D-16); no full NLG rules text for arbitrary ASTs; no macros/fragments/
  archetypes; no generated behavior tests or dashboards.

### 9.9 Reset alpha dev bundle, decks, and initial screen (RESET-45/47)

The compiled dev bundle `data/generations/gen-01/compiled/dev/` now carries the
full experimental reset alpha pool and presets: **65 cards** (13/faction = 9
Units + 4 non-Units), **10 Leaders**, **10 Doctrines**, **13 keyword
templates**, **2 tokens**, **10 compiled decks**, **118 compiled abilities**
including keyword expansions. All entries/decks remain `status: experimental`;
the runtime accepted pool is empty (`active_cards=0`) and live legacy 56-card
content/formats/decks/site/golden replay are untouched until RESET-50.

- **Content reference:** `docs/design-reset/reset-alpha-pool.md` (per-faction
  index, keyword/cross-exemplar matrix, decklists, derived cost observations).
- **Initial screen report:** `docs/design-reset/reset-alpha-initial-screen.md`
  (small-sample observations only; not certification).
- **Scenario probe:** `godot --headless --path . --script res://tools/scenario_probe.gd -- --out reports/scenario-probe.json`
  covers all 85 dev entries and 118/118 compiled dev abilities plus launch
  coverage (`all_covered=true`).
- **Alpha dev harness/tests:** `src/sim/alpha_smoke.gd` + `tools/alpha_smoke.gd`
  (dev-only seeded smoke over compiled dev content/decks; no production
  formats/decks), bounded in CI by `tests/unit/sim/alpha_smoke_test.gd`.
  Curated engine tests: `tests/unit/core/alpha_dev_fixture.gd`,
  `alpha_dev_test.gd`, `alpha_dev_probe_test.gd`, `alpha_mechanics_test.gd`,
  `reset_alpha_decks_test.gd`; Python deck contracts:
  `tools/tests/test_reset45_alpha_decks.py`. The historical RESET-31
  `SliceProxy`/`slice_smoke` dev helpers now read the same full compiled dev
  bundle and its compiled standard preset decks (no filler Units).

## 10. Keyword template pipeline and 13 launch keyword templates (RESET-16)

**Classification:** Implementation choice implementing accepted designer decisions
**D-01** (13 launch keywords, bounded integer `N`, 1 keyword/card default, ownerless)
and **D-11** (Edicts deferred; no Edict vocabulary in launch content).

### 10.1 Source definitions and ownerless schema

The 13 launch keywords live as data-only YAML under
`data/generations/gen-01/source/keywords/<keyword_id>.yaml` and follow the
RESET-19 source pipeline (`status: experimental`, `set: core`). Every definition
declares:

- `id` (bare snake_case), `name` (Title Case), optional `origin` catalog
  metadata only (`government`, `military`, `industry`, `commerce`, `underworld`);
- `params.n` as `bounded_int` with per-keyword `min` / `max` / `default` and
  optional `elite_max`;
- `reminder` template using `{n}` (rendered as `N` for the keyword description
  and substituted per card for rules text);
- executable `abilities` in schema-v2 `AbilitySpec` form (placeholders allowed
  only in keyword definitions);
- `design` metadata (intent/role/assumptions/edge cases).

Keywords are **ownerless**: there is no `faction` field, no ownership validation
and no per-faction quota. The schema rejects a `faction` key on keyword sources;
`origin` is catalog metadata only and any card of any faction may reference any
keyword. `tools/content_compile.py` compiles each definition into schema-v2
`keywords.json` (with `cost_points_per_amount` derived from the template when not
authored), validates placeholder declarations, and enforces launch parameter
bounds against the registry.

### 10.2 Single compile-time expansion

Keyword references stay typed on the card (`keywords: [{"id", "params": {"n"}}]`)
for text/lint/design metadata, but the compiler performs the **one** expansion
into literal canonical `AbilitySpec` abilities and writes them into the card's
`abilities` array (keyword abilities first, each tagged `keyword_id`), setting
`keyword_expansion: "literal"`. Reminder text is generated from the reminder
template and appears on the compiled `rules_text` line.

`ContentRuntime` consumes literal compiled abilities for schema-v2 definitions
with `keyword_expansion: "literal"` and does not re-expand their keyword refs.
Legacy v1 content and the legacy compiled v2 bundle (no literal marker) keep the
existing runtime keyword interpreter for backward compatibility. `event_filter`
expressions are evaluated by `TriggerSystem` alongside `condition`; literal
abilities preserve their structured `event_filter`, expression `condition`, and
named `selectors` map in the runtime ability (only for keyword-tagged literal
abilities, keeping legacy runtime hashes byte-for-byte unchanged).

### 10.3 The 13 launch keyword templates

`N` bounds/defaults are enforced at compile time; `elite_max: 3` on Assess and
Breakthrough is accepted only on `tier_3` cards. Reminder text shown on cards is
the parenthetical wording below with `N` substituted.

| Keyword (`id`) | Params `N` | Reminder text | Canonical compiled AbilitySpec |
| --- | --- | --- | --- |
| **Muster** (`muster`) | 1–2, default 1 | When this unit enters from your hand, create N 1/1 Citizen tokens. | `triggered` `unit_deployed`, `event_filter subject == source`, `create_token(citizen_token, count=N, controller=controller)` |
| **Assess** (`assess`) | 1–2 (elite max 3), default 1 | Whenever this unit attacks, the defending player gains N Debt. | `triggered` `unit_attacks`, self filter, selector `defending_player` (player relation), `add_counter(debt, N, defending_player)` |
| **Warrant** (`warrant`) | 1–3, default 1 | Whenever this unit attacks, you may pin target opposing unit with power N or less. | `triggered` `unit_attacks`, self filter, selector `target` (opposing battlefield unit, filter `power_lte n`), `may` → `add_status(pinned, target)` |
| **Command** (`command`) | 1–2, default 1 | When this unit enters from your hand, gain N Command. | `triggered` `unit_deployed`, self filter, selector `controller_player` (`self` player), `add_counter(command, N, controller_player)` |
| **Vigil** (`vigil`) | 1–2, default 1 | When this unit blocks, the blocked attacker gets -N power until end of turn. | `triggered` `unit_blocks`, self filter, selector `attacker` (`event_binding: attacker`), `modify_stats(power=-N, toughness=0, until_end_of_turn)` |
| **Breakthrough** (`breakthrough`) | 1–2 (elite max 3), default 1 | When this unit is blocked, up to N excess combat damage beyond lethal damage for its blockers is dealt to the defending player. | `static`, `breakthrough(amount=N)` combat capability marker (no trigger, no prompt) |
| **Mobilize** (`mobilize`) | 1–2, default 1 | Whenever you process a Unit card, this unit gets +N/+0 until end of turn. | `triggered` `unit_processed`, `actor_seat == controller` filter, selector `self_unit`, `modify_stats(+N/+0, until_end_of_turn)` |
| **Assemble** (`assemble`) | 1–2, default 1 | At the start of your turn, you may exert this unit. If you do, create N 1/1 Citizen tokens. | `triggered` `turn_started`, `active_seat == controller` filter, selector `self_unit`, `may` with cost `[{type: commit, target: self_unit}]` → `create_token(citizen_token, N)` |
| **Refit** (`refit`) | 1–2, default 1 | When this unit enters from your hand, you may move up to N +1/+1 counters between this unit and one other friendly unit. | `triggered` `unit_deployed`, self filter, selectors `source_unit`/`other_unit`, `may` → `choose(other_unit)` then `move_counter(+1/+1, amount=N, up_to=true, direction=either)` |
| **Collect** (`collect`) | 1–3, default 1 | Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn. | `triggered` `unit_attacks`, self filter, condition `gte(ref player.defending_player.debt, 1)`, `modify_stats(+N/+0, until_end_of_turn)` |
| **Buyout** (`buyout`) | 1–2, default 1 | When this unit enters from your hand, you may sacrifice another friendly unit. If you do, put N +1/+1 counters on this unit. | `triggered` `unit_deployed`, self filter, selectors `self_unit`/`other_unit`, `may` with cost `[{type: sacrifice, target: other_unit}]` → `add_counter(+1/+1, N, self_unit)` |
| **Extort** (`extort`) | 1–2, default 1 | Whenever this unit attacks, gain N Leverage. | `triggered` `unit_attacks`, self filter, selector `controller_player`, `add_counter(leverage, N, controller_player)` |
| **Fallback** (`fallback`) | 1–2, default 1 | When this unit is destroyed, create N 1/1 Citizen tokens. | `triggered` `unit_destroyed`, filter `subject == source AND not is_token(source)`, `resolve_after_leave: true`, `create_token(citizen_token, N, controller=owner)` |

All 13 templates compile to literal schema-v2 abilities and are covered by
Python source/compile/cost/registry-drift tests and Godot template-expansion
probes. Muster additionally executes end-to-end through the existing
`__unit_deployed__`/event-filter/`create_token` primitives; the other keyword
operations resolve through the RESET-17A/B/C hook contracts below.

### 10.4 Template-derived cost weights and explanation

`data/sim/card-cost-model.json` adds with RESET-16 (on top of RESET-17A's
`effect_points` weights for `add_counter`/`remove_counter`/`add_status`):

- `keyword_templates.by_keyword.<id>.cost_multiplier` — the per-keyword tuning
  knob (1.0 at RESET-16; calibration belongs to RESET-46);
- `keyword_templates.optional_effect_multiplier` — discount applied to optional
  `may` blocks;
- `reset_effect_points` — weights for RESET-16/RESET-17B/C capability ops
  (`move_counter`, `breakthrough`);
- `cost_component_points` — weights for optional triggered cost components
  (Exert/`commit`, `sacrifice`, resources, etc.).

`tools/card_cost.py` expands each schema-v2 keyword template for the card's
actual `N` and prices the expanded ability through the shared trigger/scope/
duration/effect weights, multiplied by the keyword's `cost_multiplier`. Legacy
keyword definitions keep the `cost_points_per_amount * amount` path. Cost
breakdowns include a `keyword_expansions` array with params, multiplier, points
and expanded abilities; `python tools/card_cost.py --explain <card_id>` (including
dev compiled cards) and `python tools/card_cost.py --explain-keyword <id> --n 2`
print the expansion. Registry keyword entries use `cost_weight:
"card_cost:<keyword_id>"` and `probe: "scenario_probe:keyword:<keyword_id>"`.

### 10.5 Schema v2 extensions used by keyword templates

- `ability.event_filter` (expression), `ability.condition` expression object
  (`anyOf` legacy id/null/expression), `ability.resolve_after_leave`,
  `ability.keyword_id`, card/leader `keyword_expansion: "literal"`.
- Keyword `origin` (optional catalog metadata only; no ownership validation).
- `effect.op` accepts atomic launch ops (`add_counter`, `remove_counter`,
  `move_counter`, `add_status`, `breakthrough` added to schema-v2/source) and
  the five AST node ids (`if`, `may`, `choose_one`, `for_each`, `choose`).
- Effect fields for counters/status/move/AST: `counter`, `status`, `source`,
  `destination`, `controller`, `then`, `else`, `body`, `modes`, `cost`,
  `condition`, `min`, `max`, `optional`, `prompt`, `purpose`, `store`, `up_to`,
  `direction`, `target_from`; effect `selector` may be a named slot or inline
  selector; signed placeholders `-{n}` are accepted in effect values.
- Selector `event_binding` (block-trigger window attacker binding for Vigil) and
  placeholder-capable filter values/params (`power_lte` with `{n}`).
- Pipeline internals (`event_filter`, `condition` objects, selectors) are
  runtime-honored only for literal keyword abilities; legacy definitions keep
  their byte-identical runtime mapping and golden replay.

### 10.6 Hook contracts for RESET-17A / 17B / 17C

RESET-16 compiles the canonical abilities and documents these contracts; the
library hooks themselves are owned by RESET-17A/B/C and are not duplicated here.
RESET-17A landed on `main` during RESET-16 integration (player counters,
`add_counter`/`remove_counter`/`add_status`, Debt/Ward events, Start S1-S9);
remaining execution hooks are RESET-17B (`move_counter`, tokens/flags/+1/+1
counters) and RESET-17C (Vigil block-trigger window and Breakthrough combat
damage assignment).

| Keyword / op | Hook owner | Contract |
| --- | --- | --- |
| `add_counter` (player `debt`, `command`, `leverage`) | 17A (landed; player counters/op dispatch) | Target selector resolves to a player seat (`defending_player` player relation or `controller_player` self player). Adds up to cap (Debt 3, Command 5, Leverage 6), logs overflow, emits `debt_added` or `counter_added{reason:keyword}`. Trigger already resolved before blockers. RESET-16 selector filters map to `EffectTargeting` player scopes. |
| `add_status` (`pinned`) | 17A (landed) | Target selector resolves to opposing battlefield unit/leader with effective power <= N at resolution. Apply via `DerivedState.add_status`/`StatusHooks`; emit `status_added`; non-stacking; cleanup at victim Start S5 / leaving battlefield. Lost/invalid target does nothing; optional `may` auto-skips when zero legal targets (no prompt). Warrant runtime target filter consumes the selector map. |
| `may` with component-list `cost` (Assemble Exert, Buyout sacrifice) | 14/15 follow-up + 17A/B | AstNodes/DecisionManager accept component cost arrays (`commit`, `sacrifice`): use `CostManager.pay_cost_offer` / `pay_trigger_cost`; auto-decline unaffordable/zero-legal; Exert commits source via `unit_committed{reason:"exert"}`. Assemble trigger is `turn_started` (Start S8/S9, active_seat filter). |
| `move_counter` (Refit) | 17B | `amount=N`, `up_to:true`, `direction:either`, `source`/`destination` selector slots (`source_unit`, `other_unit`). Moves 1..min(N, source +1/+1 counters) between this unit and one other friendly unit in one direction; emits `counter_moved` only; auto-skip when no pair/counters; tokens may hold counters until leaving play. `choose` selects the other unit when a prompt is needed. |
| `modify_stats` on `attacker` with `event_binding: attacker` (Vigil) | 17C block-trigger window | After all blockers are declared and before damage, resolve `unit_blocks` triggers (APNAP); selector with `event_binding:"attacker"` binds to event context `attacker_instance_id`; apply -N power until end of turn; stack additively; fizzle if source left play or attacker no longer attacking; expiry E2. |
| `breakthrough` static marker | 17C combat damage | `kind: static`, `effects: [{op:"breakthrough", amount:N}]`. Combat detection scans the attacker's effective abilities for op `breakthrough`. Damage assignment: lethal-first to ordered blockers, then `min(N, max(0, power - total_lethal))` to the defending player, remainder excess to last blocker; unblocked no special effect; Ward absorbs damage 1-for-1; no prompt; cap N per combat per attacker; final effective power after Vigil. |
| `create_token` Fallback with `resolve_after_leave` | 17B/17C (events landed in 13/17A) | Trigger `unit_destroyed` only (not sacrifice/exile/return/processing); event filter excludes tokens; snapshot abilities before leave and resolve after Graveyard placement; tokens controlled by owner-at-destruction; skip if controller eliminated or game ended; tokens enter with summoning sickness and never emit `unit_deployed`. |
| Mobilize `unit_processed` / Collect condition | 13/17A | Mobilize filter `actor_seat == source.controller` at `unit_processed`; Collect condition `gte(ref player.defending_player.debt,1)` evaluated at trigger resolution using effective player counters. |
| Muster | executable now | Runtime-tested: `unit_deployed` self filter creates N Citizen tokens; tokens/return/blink do not retrigger; other units deploying do not trigger this Muster. |

### 10.7 Tests and commands

- `tools/tests/test_keyword_templates.py`: source bounds/reminders/origin,
  schema v2 compiled keyword/card validation, ownerless any-faction use,
  parameter rejection, boundary reminder snapshots, all 13 canonical
  expansions, template-derived cost/explain, registry drift.
- `tools/tests/test_vocabulary_drift.py`: 0 drift; keyword probes/weights
  registered; 13 launch keyword set.
- `tests/unit/core/keyword_templates_test.gd`: compiled dev templates,
  boundary param substitution (including signed `-{n}`), literal
  ContentRuntime consumption, legacy v2 runtime compatibility, Muster runtime
  trigger execution.
- `tests/unit/sim/scenario_probe_test.gd` + `src/sim/keyword_probes.gd`:
  scenario probe cases for all 13 keywords (`scenario_probe:keyword:<id>`).

```bash
python tools/content_compile.py --check
python tools/content_lint.py
python -m unittest discover -s tools/tests -v
python tools/card_cost.py --explain gov_u_tax_assessor
python tools/card_cost.py --explain-keyword assemble --n 2
godot --headless --path . --script res://tests/run_tests.gd
```
