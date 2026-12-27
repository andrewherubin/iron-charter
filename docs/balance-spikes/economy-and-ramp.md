# Economy, Resource Ramp, and Pacing Balance Spike (Gen-1 Alpha)

Status: **Analysis snapshot + Proposed economic/pacing framework.** This report models
and measures the resource economy, capacity ramp, card draw, life/board pacing, and
inevitability/deck-out profile of the current Gen-1 alpha content to inform a
deterministic balance framework. It is a read-only spike: no existing repository
file was modified; the only repository artifact created is this document.

Snapshot: git worktree `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_economy`
detached at baseline commit `f6d064a` on `main` ("Merge pull request #150 from
andrewherubin/feat/core-mechanics-depth", 2026-12-27). Content, engine, and cost model
were treated as read-only. All experiments and temporary scripts ran under
`C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike` (see §6).

## 0. Classification key

Labels follow `DECISIONS.md` §0 and `docs/starter-deck-balance-analysis.md` §0:

| Label | Meaning in this document |
| --- | --- |
| **Established / Accepted** | Fixed by the handoff, accepted rules (P-01..P-10, P-16), or designer directives (40-card decks, Standard tier caps 20/12/8, starting life 30, opening hand 5, no mulligan, first player skips first draw, +2 generic Leader tax, etc.). |
| **Proposed** | Concrete recommendation from this analysis (IDs `ER-P#`). Safe to implement behind data/format/config where practical, but stays Proposed until the designer accepts it and post-tuning simulations pass. |
| **Unresolved** | Open question needing a designer decision (local IDs `ER-U#` until assigned DECISIONS U-items). |
| **Implementation choice / snapshot** | Observed code/content/simulation detail in commit `f6d064a`; not a designer decision. |

> Caveat carried from the companion analysis: the **Proposed** core-mechanics package
> (tokens, Shield, Debt, Pin, Graveyard recovery; `DECISIONS.md` I-48, `GAME_RULES.md`
> §10.6) is implemented and simulated in this snapshot but still awaits designer
> confirmation. The tier_1-only 40-card `solo_starter` recipe used in the tier_1
> experiments is also **Proposed** (companion SD-P1/SD-P2) and is not Standard-legal
> today. If the designer reworks either, re-run this spike.

---

## 1. Rules model of the action economy

### 1.1 Established inputs

- **Starting state (Accepted P-01/P-04):** 30 life; opening hand 5 cards from a
  40-card deck (35 left); capacity 1 in the primary faction and 0 elsewhere, all
  available; no mulligan; first player skips their first Draw Phase.
- **Resources (Accepted P-01):** each faction has capacity and available. Start Phase
  refreshes available to capacity; unspent mana does not carry over. Costs are integer
  generic + colored pips (`GAME_RULES.md` §3.3).
- **Processing (Accepted P-01 + P-14):** once per own Development Phase, process one
  **Unit card** from hand into the Processing Zone: permanently +1 capacity in its
  faction (mono faction) and **+1 available immediately**. Only Unit cards can be
  processed; non-Units cannot become resources.
- **Capacity gains (Accepted P-01/P-16 content):** effects that gain capacity add to
  capacity **and** to currently available resources (`EffectExecutor._gain_resource_capacity`).
  Ramp therefore does not consume the current turn's mana when the gain is at least the
  cost paid: it refunds available mana while permanently raising the per-turn ceiling.
- **Capacity has no cap (Accepted §3.5).** There is no maximum capacity, no cap on
  capacity gain per turn, and no diminishing return.
- **Other economic levers (Proposed I-48):** tokens (battlefield Units only; not
  cards, never processed), Shield (absorbs damage 1-for-1, persists), Debt (paid from
  primary available at next Start Phase, unpaid Debt forgiven), Pin, Graveyard recovery
  (returns a Unit card to hand, re-enabling processing/deploy).
- **Deck-out (Accepted P-10):** drawing from an empty deck eliminates that player.
  Effect draw (`draw_cards`) eliminating the controller also ends that player; there is
  no hand-size limit.

### 1.2 Baseline no-ramp mana schedule (derived)

If a player processes one Unit every own turn and gains no other capacity:

| Own turn *t* | Capacity at start | Available during turn if process (+1) | Cards seen by first player | Cards seen by second player |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 1 | 2 | 5 (skip draw) | 6 |
| 2 | 2 | 3 | 5 | 7 |
| 3 | 3 | 4 | 6 | 8 |
| 4 | 4 | 5 | 7 | 9 |
| 5 | 5 | 6 | 8 | 10 |
| 6 | 6 | 7 | 9 | 11 |
| 8 | 8 | 9 | 11 | 13 |
| 10 | 10 | 11 | 13 | 15 |

Cumulative mana available through own turn *T* is `T(T+3)/2` (2, 5, 9, 14, 20, 27, 35,
44, 54, 65). Two structural consequences:

1. **Draw is ramp.** Each extra card drawn is ~40% likely to be a Unit in current
   40-card recipes (16 Units / 40 cards) and can become +1 permanent capacity through
   processing. Draw-heavy factions (Commerce, Underworld) therefore ramp their *base*
   capacity faster than Military/Government even with zero printed capacity-gain cards.
2. **Unit supply caps processing.** A 40-card deck contains 16 Unit cards (4 Units x 4
   copies in current starters; 2 Units x 8 in the tier_1 40 recipe). Processing one Unit
   every turn consumes `t` Units by turn `t`; with an expected 2.0 Units in the opening
   hand and ~0.4 Units per natural draw, sustainable processing is roughly
   `2 + 0.4*t` Units by turn `t` absent extra draw or recovery. Extra draw and recover
   directly buy extra capacity; a deck that over-draws can deck out.

### 1.3 Capacity-gain arithmetic of the current ramp cards

Because capacity gain also adds available mana, several Industry cards are
**mana-neutral or mana-positive on the turn played** while permanently raising
capacity:

- **Overclock N** (`turn_started`): +N capacity and +N available every turn from the
  next Start Phase onward, for as long as the source is on the battlefield. It costs no
  mana after deployment and stacks without limit.
- **Rolling Overtime** (`ind_card_08`, cost 2 = 1g + 1I, Directive): gain 2 capacity
  (+2 available), create a 1/1 Foundry Worker token, may process an additional Unit
  this turn. Net on the turn played: pay 2, immediately gain 2 -> **0 net mana**, +2
  permanent capacity, +1 body, and a second processing (+1 capacity/+1 available if a
  spare Unit is in hand) -> **+3 capacity and +1 available for 2 mana**, i.e. net mana
  positive.
- **Assembly Line** (`ind_doctrine_1`, activation 2 = 1g + 1I): draw 1, gain 1 capacity
  (+1 available), extra processing. Pay 2, gain 1 available, then the extra processing
  adds +1 capacity/+1 available if a Unit is available: **net 0 mana for +2 permanent
  capacity and a card drawn** each turn it is activated. Its persistent +1 power aura
  also applies to tokens and all units.
- **Halden** (`ind_leader_1`): each Unit card deployed from hand while Halden is on
  the battlefield gives +1 Industry capacity (+1 available immediately) at no extra
  mana; a repeatable refund engine on top of a static +1/+1 aura. (Tokens created by
  `create_token` do not emit `unit_deployed`, and Halden's own Leader deployment does
  not trigger it either.)
- **Artificer Prime** (`ind_leader_2`): Overclock 2 every turn (+2 capacity/mana at
  start of turn) plus Retrofit 1.
- **Salvage N** (`unit_destroyed`): +N capacity and +1 available per friendly unit death
  while the source is on the battlefield; with tokens (Spare Parts) this can recur.
- **Mass Production** (`ind_card_10`, tier_3, cost 2): permanent team buff + extra buff
  + draw 1; **Smelter Automaton** (`ind_card_06`, tier_2, cost 4): Salvage 1; **Power
  Foundry** (`ind_card_07`, tier_2, cost 3): Overclock 2.

No card, Leader, Doctrine, or keyword outside Industry prints `gain_resource_capacity`
or `extra_processing`. (`ind_doctrine_1` is the only `extra_processing` source in the
pool; `ind_card_08` is the only card with it.) Every other faction's capacity growth is
limited to its once-per-turn processing (plus any extra cards drawn/recovered enabling
more processing).

---

## 2. Static economic access map and cost-model audit

Model numbers below use the committed cost model (`data/sim/card-cost-model.json`,
`points_per_mana` 2.5, `ability_points_per_mana` 2.0, base 1.0, P/T 1.0 each, tier
ratios 1.0/1.2/1.4/1.6) and `tools/card_cost.py` breakdowns. `Allowed` = model budget
`2.5 * tier_ratio * mana_value`; `gap` = points minus allowed (negative = points left
unused because of rounding/ceil pricing).

### 2.1 Starter recipe model totals (current 40-card vs tier_1-only 40-card)

Current starters: 4 copies of all 10 faction cards (20 tier_1 + 12 tier_2 + 8 tier_3;
types 16 Unit / 8 Infrastructure / 8 Operation / 8 Directive). Tier_1 40 recipe:
8 copies of the 5 tier_1 cards (16 Unit / 8 Infrastructure / 16 Operation / 0
Directive; `solo_starter` exception used only in-memory in simulation).

| Faction | Current 40 points | Allowed | Gap | Avg MV | Tier_1 40 points | Allowed | Gap | Avg MV |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Industry | 246.97 | 306.00 | -59.03 | 2.60 | 164.46 | 200.00 | -35.54 | 2.00 |
| Military | 238.06 | 290.00 | -51.94 | 2.50 | 184.62 | 220.00 | -35.38 | 2.20 |
| Commerce | 229.82 | 268.00 | -38.18 | 2.30 | 170.14 | 200.00 | -29.86 | 2.00 |
| Government | 272.45 | 316.00 | -43.55 | 2.70 | 195.50 | 220.00 | -24.50 | 2.20 |
| Underworld | 234.86 | 290.00 | -55.14 | 2.50 | 175.01 | 220.00 | -44.99 | 2.20 |

Gap by card type across all 50 cards: Unit mean -0.82; Operation -0.99; Infrastructure
-1.77; Directive -1.79. By tier: tier_1 -0.85; tier_2 -1.73; tier_3 -1.48. Only four
cards hit a zero gap (Formation Drummer, Street Peddler, Clerk of Edicts, Cutpurse).
**Model totals are anti-correlated with observed starter strength:** Government has the
highest point total and Industry among the lowest, yet Industry is the dominant starter
(§3). A gap of ~-59 points per 40 cards (~2.5 mana-worth of "free" value per 4-card
playset) is a systematic cost-model calibration issue rather than a single card issue.

### 2.2 Keyword price vs identical template effect (cost-model inconsistency)

`card_cost.py` prices a card's keyword references from
`keywords.json.cost_points_per_amount`, but prices the *same closed-vocabulary
template* written as a normal ability from the effect weights in
`card-cost-model.json`. The two prices are not derived from one another:

| Keyword | Faction | `cost_points_per_amount` (used for card pricing) | Template raw effect points | Template priced as written ability (`ability_points`) | Ratio keyword / ability |
| --- | --- | ---: | ---: | ---: | ---: |
| Overclock | Industry | 3.00 | 0.96 | 0.82 | 3.68x |
| Retrofit | Industry | 2.00 | 1.38 | 0.50 | 4.00x |
| Salvage | Industry | 2.50 | 1.83 | 1.01 | 2.48x |
| Formation | Military | 3.50 | 1.03 | 0.88 | 3.99x |
| Ambush | Military | 2.50 | 1.25 | 1.00 | 2.50x |
| Barrage | Military | 3.00 | 1.25 | 1.06 | 2.82x |
| Dividend | Commerce | 1.00 | 0.88 | 0.70 | 1.43x |
| Brokerage | Commerce | 2.00 | 2.67 | 0.57 | 3.49x |
| Tariff | Commerce | 2.50 | 0.88 | 0.74 | 3.36x |
| Levy | Government | 3.00 | 1.35 | 1.08 | 2.77x |
| Garrison | Government | 2.50 | 1.03 | 0.82 | 3.03x |
| Fortify | Government | 2.50 | 0.48 | 0.38 | 6.51x |
| Exploit | Underworld | 2.00 | 2.14 | 1.18 | 1.69x |
| Hit | Underworld | 2.25 | 1.00 | 0.85 | 2.65x |
| Poison | Underworld | 1.00 | 0.88 | 0.74 | 1.34x |

Implications: (a) keyword pricing is a separate hand-tuned table, so the "deterministic"
cost model cannot explain or predict keyword card costs from its own effect weights;
(b) the distortion is uneven across keywords (1.3x to 6.5x), e.g. Fortify is charged
2.50 points per Shield trigger while `gain_shield` is weighted 0.6 x trigger 0.8; (c)
some keyword templates have activation costs (Retrofit 1 Industry, Brokerage 1
Commerce, Exploit no resource cost) that receive `ability_points` cost credit only in
the template path, not in the keyword path; (d) Overclock's 3.0 points per capacity
makes every Overclock body look expensive in model terms even though measured play
shows ramp far exceeds its price (see §3).

Additional snapshot cost-model notes:

- `card_cost.py::_effect_scope` maps `gain_shield` to `self` (0.8x), `add_debt` to
  `any_opponent` (1.0x), `pin_unit` to `opposing_unit` (1.0x), but targetless
  `create_token` and `recover_unit` fall back to `any_unit` (1.1x) — inconsistent scope
  multipliers.
- `ability_points` clamps every activated ability to `minimum_points` 0.5 after cost
  credit. All ten Doctrine activations clamp to 0.50 even though raw effect points
  range 2.44–5.67, so Doctrine activation values cannot rank Doctrine power at all.
- `gain_resource_capacity` = 1.2 points per capacity (×0.8 self = 0.96) under the
  general weights, i.e. a repeatable, unlimited, mana-refunding +1 capacity/turn is
  priced below one card draw (1.4) and far below a 1.5-point 1/1 token. Static auras
  are multiplied by 3.0 (`static_ability.multiplier`) but `modify_stats` applies
  `modify_stats_per_point` 0.55 x duration 1.0, so an unlimited team +1/+1 aura on
  Halden prices low relative to its measured board impact.

### 2.3 Economic access by faction (cards, keywords, Leaders, Doctrines)

Counts are **distinct cards** in the 50-card pool and in the tier_1 pool (5 cards per
faction), then **effect instances in the 40-card starter** (current = 4 copies of each
of 10 cards; tier_1 = 8 copies of each of 5 cards). Every faction has identical type
structure per tier recipe (current 4U/2I/2O/2D types x4 = 16/8/8/8; tier_1 2U/1I/2O x8
= 16/8/16/0), so access differences are purely card effects.

| Faction | Capacity ramp | Extra processing | Card draw / recover | Tokens | Shield | Debt | Unit removal | Permanent removal / discard | Player damage / inevitability | Self life loss |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Industry** | 5 cards full (01 Overclock1, 06 Salvage1, 07 Overclock2, 08 Rolling Overtime, 09 Overclock1); tier1 1 (01); 20 / 8 instances; plus Halden trigger, Artificer Overclock2, Assembly Line +1 cap | 1 card (08); tier1 0; 4 / 0; plus Assembly Line activation | 1 card (10 Mass Production); tier1 0; 4 / 0; plus Assembly Line activation draw1 | 2 cards (05 Spare Parts, 08); tier1 1 (05); 8 / 8; Foundry Worker 1/1 | 0 | 0 | 1 card (04 Turret, attacked AoE 1); tier1 1; 4 / 8; no pin/bounce/destroy | 0 | 2 cards (06 Salvage drain1, 09 attack drain1); tier1 0; 8 / 0; permanent buffs (Retrofit 8 instances) | 0 |
| **Military** | 0 | 0 | 2 cards (08 Tactical Strike draw1, 10 Coordinated Push draw1); tier1 0; 8 / 0; plus doctrine/leader activations draw1 | 1 card (05 Counterattack: 2 Recruits on attacked); tier1 1; 4 / 8; + Combined Arms setup Recruit | 0 | 0 | 4 cards (04 Ambush Volley AoE2, 07 Barrage1, 09 Barrage1, 10 AoE2); tier1 1 (04); 16 / 8; pin 1 card (08) tier1 0; 4 / 0 | 0 | Attack buffs (Formation 12 instances current / 16 tier1; Barrage 8 / 0); no life gain, no noncombat reach | 0 |
| **Commerce** | 0 | 0 | 7 cards (03,04,05,07,08,09,10); tier1 3 (03 Merchant Guild, 04 Fine Print, 05 Liquidation); 28 / 24; plus Open Ledger activation draw2 | 0 | 0 | 5 cards (03,07,08,09,10); tier1 1 (03); 20 / 8; plus Open Ledger/Venture Capital activations | 1 (08 Hostile Takeover bounce unit) tier1 0; 4 / 0; + Venture Capital bounce | 1 destroy permanent (10 Leveraged Buyout tier3) tier1 0; 4 / 0; discard 0 | 6 drain cards (01,02,04,05,06,07); tier1 4; 28 / 32; life gain 1 card (04) 4 / 8 | 0 |
| **Government** | 0 | 0 | 0 cards; only Civic Administration activation draw1 (+ State of Emergency extra activation) | 0 | 7 cards (01,03,06,07,08,09,10); tier1 2 (01 Tax Collector levy1, 03 Public Works fortify1); 36 / 16; + Civic Admin start 3 Shield & +1/activation; Levy/Garrison/Fortify keywords | 0 | 0 cards with unit damage/pin/bounce; discard 2 (05 Audit, 10 State of Emergency) tier1 1; 8 / 8 | 1 destroy permanent (08 Regulatory Writ tier2) tier1 0; 4 / 0; no Operation hate | 7 damage cards (01,05,06,07,08,09,10); tier1 2; 28 / 16; plus Civic Admin activation 2 drain; all conditional/reactive, no evasion | 0 |
| **Underworld** | 0 | 0 | 5 cards (02,03,06,08,10); tier1 2 (02 Gutter Guide exploit1, 03 Smuggler's Den exploit1); 20 / 16; plus Black Market draw2; recover 1 card (05 Street Tax) 4 / 8 + Assassin's Guild activation | 0 | 0 | 0 | 2 cards (07 Informant Ring hit1, 09 Assassin hit2); tier1 0; 8 / 0; + Crime Lord Hit/Poison/paid removal; bounce 1 (04 Night Raid) tier1 1; 4 / 8 | 0 destroy; discard 1 (08 Shakedown) tier1 0; 4 / 0 | 8 drain cards (01,02,03,05,06,08,09,10); tier1 4; 32 / 32; Poison 8/8, Street Tax 2-drain triggers | 4 cards (02,03,06,10); tier1 2; 16 / 16; Exploit 16 / 16 instances; Black Market/extortion/Crime Lord/Spymaster |

Exact keyword instances in the two 40-card starter recipes:

| Faction | Current 40-card keyword instances | Tier_1 40-card keyword instances |
| --- | --- | --- |
| Industry | overclock 12, retrofit 8, salvage 4 | overclock 8, retrofit 8 |
| Military | formation 12, barrage 8 | formation 16 |
| Commerce | dividend 12, brokerage 12, tariff 4 | dividend 16, brokerage 8 |
| Government | levy 16, garrison 8, fortify 12 | levy 8, garrison 8, fortify 8 |
| Underworld | poison 8, exploit 12, hit 8 | poison 8, exploit 16 |

Leaders and Doctrines (economic summary; costs are printed costs, points from
`card_breakdown`; Doctrine activation model points are all 0.50 due to the clamp):

| Faction | Leader 1 | Leader 1 economics | Leader 2 | Leader 2 economics | Doctrine 1 | Doctrine 1 economics | Doctrine 2 | Doctrine 2 economics |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Industry | Foreman Halden (3g+1I, 3/4, 12.07 pts) | static other units +1/+1; unit deploy -> +1 Industry capacity (+available) | Artificer Prime (3g+1I, 2/4, 15.00) | Overclock 2 each turn; Retrofit 1 | Assembly Line (persist +1 power; 1g+1I: draw1, +1 capacity, extra processing) | persistent aura + repeatable net-free +2 cap/turn and draw | Industrial Consolidation (+0/+1; 2g+1I: +3/+3 permanent + draw1) | slow single-target permanent buff |
| Military | Marshal Vance (3g+1M, 2/4, 14.15) | Ambush 2; other units +0/+1; 1M: deal 2 to opposing unit once/turn | Captain of the Vanguard (2g+1M, 3/3, 11.00) | Formation 1; 1g+1M: draw1 + team +2 power EOT | Combined Arms Command (setup 1/1 Recruit; 1g+1M: team +2/+2 EOT + draw1) | free body + repeatable team buff/draw | Fire Superiority (+1 power aura; 1g+1M: 2 AoE damage + team +2 power EOT) |
| Commerce | Chief Factor Marlow (2g+1C, 2/3, 11.30) | Dividend 2; other units +1/+1 | Trade Magnate (2g+1C, 3/4, 11.01) | Brokerage 1; unit deploy -> opp lose1, you gain1 | Open Ledger (setup draw1; 2g+1C: draw2, opp +1 Debt, extra activation) | repeatable draw2/Debt/self-reset while mana lasts | Venture Capital (start +3 life; 1g+1C: bounce unit + opp +1 Debt) | life buffer + repeatable slow bounce |
| Government | High Magistrate (3g+1G, 2/4, 14.65) | Levy 2; opposing units -1 power | Chancellor of Works (3g+1G, 2/4, 15.20) | Fortify 1; Garrison 2; infra deploy -> opp lose1 | Civic Administration (start 3 Shield; 1g+1G: +1 Shield, draw1, opp lose2) | stabilizer + slow clock; repeatable Shield+draw | Civil Defense (+0/+1 aura; 1g+1G: +0/+1 permanent, opp lose2) | slow drain/defense, no card draw |
| Underworld | The Spymaster (2g+1U, 2/3, 9.01) | Exploit 1; unit deploy -> draw1, lose1 | The Crime Lord (2g+1U, 3/2, 9.75) | Hit 1, Poison 1; 1U + lose2 life: deal 2 to opposing unit | Black Market (setup draw1; 1g+1U: draw2, opp lose1, lose2) | draw engine that consumes deck/life | Assassin's Guild (+1 power aura; 1g+1U: recover top Unit, opp lose2) | recursive Units; no draw, no deck-out pressure |

Key access asymmetries (static):

- **Ramp is Industry-only**, and Industry is the only faction with extra processing,
  unlimited repeatable capacity, and mana-refunding ramp. Other factions only grow via
  draw/recover -> processing.
- **Card draw is concentrated in Commerce (7 cards / 28 starter instances) and
  Underworld (5 cards / 20; plus Black Market draw2 and Spymaster), with Industry and
  Military getting draw only through 1–2 cards / activations and Government having zero
  draw cards and a single draw-1 Doctrine activation.** Draw is economically double-
  counted for Commerce/Underworld because it feeds processing.
- **Tokens only exist for Industry (Foundry Worker) and Military (Recruit)**; the tier_1
  recipes give 8 token-card instances each (Spare Parts; Counterattack) plus Combined
  Arms Command's setup Recruit.
- **Shield only Government; Debt only Commerce; Graveyard recover only Underworld** — the
  three new mechanics define those factions' attrition plans but are also the mechanics
  least represented in bot scoring (see §3.1).
- **Permanent removal:** only two cards in the whole pool destroy a permanent
  (Commerce `com_card_10` tier_3; Government `gov_card_08` tier_2), and neither is
  tier_1. **No card in the pool can target a set Operation** (see §3.5): `any_permanent`
  in `EffectExecutor._can_target_card` matches only `battlefield` units/leaders/
  infrastructure, not `operation_zone`; the `destroy_permanent`/`return_to_hand`
  handlers have unreachable `operation_zone` branches and no card uses the
  `opponent_operation` scope.
- **Tier_1 pools contain 0 Directives and 0 permanent/Operation removal.** All ten
  Directives are tier_2/tier_3. Tier_1 interaction is limited to attacked-trigger
  Operations (Turret, Ambush Volley, Counterattack, Fine Print, Curfew, Audit, Night
  Raid) and Street Tax/Spare Parts/Liquidation trigger actions.

---

## 3. Deterministic simulation results

### 3.1 Method, sample sizes, and caveats

- **Harness:** temp-only `tools/_spike_econ.gd` in the detached worktree (§6.2),
  driving the real `GameEngine` through validated actions and the committed
  deterministic `HeuristicBot` (bot receives only `PlayerView` + legal actions).
  Invariants from `BatchRunner._invariants_hold` are checked after every action;
  `max_actions=1500`; first-player seat alternates by game index; both seat orders
  of every unordered matchup are played. Checks all returned 0 errors, 0 unfinished,
  0 draws.
- **Samples:** four main configs at **16 games per ordered pairing** (25 pairings =
  400 games/config: 320 cross-faction + 80 mirrors; 128 cross games per faction;
  Wilson 95% half-width ~±8.6 pts for faction WR, ±5.5 pts for first-player cross
  rate, ~±11 pts for mirror first-player). Five sensitivity configs at **6 games per
  ordered pairing** (150 games/config: 48 cross games/faction, ±14 pts; 12 games per
  unordered matchup) — directional screen only. Same seed bank (base 1000) is reused
  across configs so variants are paired by seed.
- **Decks compared:** (a) **current 40-card starters** (4 copies of each faction's
  10 cards, all tiers, default `_1` Leader/Doctrine); (b) **Proposed tier_1-only
  40-card recipe** (8 copies of each of the 5 tier_1 cards, default `_1` Leaders),
  using an in-memory `solo_starter`-like format override (deck size 40, max copies 8,
  tier_1 shared cap 40) because Standard cannot legally build it today; (c) variants
  with The Crime Lord as Underworld Leader and with Assembly Line's
  `extra_processing` removed (Proposed T-1); (d) six content-removal sensitivity
  probes (removing Assembly Line `extra_processing`, Assembly Line capacity gain,
  Halden's deploy capacity trigger, or Overclock keyword capacity gain) plus three
  matched g=6 baselines (`tier1_40_sens`, `tier1_40_crime_sens`, `current_sens`).
- **Turn convention:** `turn_number` counts individual player turns (2 player turns =
  1 full round), matching the existing `balance_report`/release-gate convention.
  "Own turn *t*" means the *t*-th turn taken by that seat; capacity/available/hand/
  board curves are sampled at the Start Phase of own turn *t*. Curves at *t*≥6 are
  survivor-conditioned (only seats whose game lasted that long; n shown in §3.3);
  curves at *t*≤5 have n=128 (full cross sample) in the main configs.
- **Bot caveat (critical, unchanged from companion analysis):** `HeuristicBot._score_effect`
  has **no scoring cases for `create_token`, `gain_shield`, `add_debt`, `pin_unit`,
  `recover_unit`** (they score 0). Consequently Spare Parts (`ind_card_05`) and
  Counterattack (`mil_card_05`) operations are never set by the bot (their only
  effect is `create_token`), Public Works' Fortify Shield is undervalued, and
  Debt/Pin/recover are not optimized. This understates token/shield/debt/pin/recover
  cards and makes all conclusions about those mechanics conditional. A crude
  temp-only bot patch in the companion analysis raised Military from 51.6% to 82.8%
  and created ~300 tokens across 160 games; treat token-flood risk as high but
  unmeasured here.
- **Other caveats:** single seed bank in this spike (two-bank certification proposed
  in §4); the data is from the deterministic heuristic bot, not human play; the
  tier_1 40-card recipe is Proposed and not Standard-legal; `tokens_created`
  telemetry counts gameplay `tokens_created` events and excludes Combined Arms
  Command's setup Recruit (which appears as a starting battlefield unit); all
  statistics are observational except the paired content-removal probes, so
  correlations (e.g., ramp vs win) are not causal by themselves.

### 3.2 Outcomes: win rates, length, first player, deck-out

**Main configs (16 games per ordered pairing; 400 games/config: 320 cross + 80 mirrors; 0 errors).**

| Config | Industry | Military | Commerce | Government | Underworld | Avg turns cross (mirror) | FP cross | FP mirror | Deck-outs all (cross / mirror) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `current_defaults` | 79.7% (102-26) | 45.3% (58-70) | 81.2% (104-24) | 32.0% (41-87) | 11.7% (15-113) | 14.25 (18.38) | 56.9% (182/320) | 56.2% (45/80) | 2.5% (1 / 9) |
| `tier1_40_defaults` | 77.3% (99-29) | 62.5% (80-48) | 41.4% (53-75) | 40.6% (52-76) | 28.1% (36-92) | 15.15 (18.05) | 59.4% (190/320) | 60.0% (48/80) | 1.5% (2 / 4) |
| `tier1_40_crime` | 75.0% (96-32) | 63.3% (81-47) | 32.0% (41-87) | 28.1% (36-92) | 51.6% (66-62) | 15.73 (18.43) | 55.0% (176/320) | 55.0% (44/80) | 1.2% (1 / 4) |
| `tier1_40_crime_tuneA` | 64.1% (82-46) | 66.4% (85-43) | 35.2% (45-83) | 32.0% (41-87) | 52.3% (67-61) | 16.04 (19.15) | 56.2% (180/320) | 52.5% (42/80) | 1.2% (1 / 4) |

*Point-estimate 95% Wilson CI half-widths at these samples: faction cross WR ±8.6 pts (n=128), first-player cross ±5.5 pts (n=320), mirror first-player ±11 pts (n=80), friendlier comparisons of two configs on the same seeds are paired but still ~±10-12 pts at this n. Cross-faction games are 320 per config; 80 mirrors.*

Reading the main table:

1. **Both current and tier_1-only starters are imbalanced, with different culprits.**
   In current all-tier starters, two factions run away: **Industry 79.7%** and
   **Commerce 81.2%**, against Government 32.0% and Underworld 11.7% (spread 69.5
   points; Tier_1 with default Leaders narrows it to 49.2 points: Industry 77.3% vs
   Underworld 28.1%). `current_defaults` broadly reproduces the published baseline
   (companion row 1: 81.3/43.8/76.6/39.1/9.4).
2. **Commerce's dominance is an all-tier phenomenon, not a tier_1 one.** Switching
   to the tier_1-only recipe (dropping tier_2/tier_3 cards and doubling tier_1
   copies) drops Commerce from 81.2% to 41.4%, and lifts Military from 45.3% to 62.5%
   (in all-tier, Military beats Commerce only 3.1% of the time — tier_2/tier_3
   draw/drain/removal is what suppresses it). Industry only falls from
   79.7% to 77.3%, i.e. its tier_1 kit alone (Foundry Apprentice/Assembly Worker/
   Fabrication Yard/Automated Turret/Spare Parts + Halden + Assembly Line) carries
   almost all of its edge; this is the **ramp** problem quantified in §3.3–3.4.
3. **Underworld's recovery via Crime Lord costs Commerce and Government.**
   Swapping `und_leader_1` (The Spymaster) for `und_leader_2` (The Crime Lord) raises
   Underworld 28.1% -> **51.6%** (+23.5 pts), cutting Commerce 41.4% -> 32.0% (-9.4)
   and Government 40.6% -> 28.1% (-12.5); Industry slips only 2.3 pts. This confirms
   the companion analysis's finding that Underworld's default starter is not viable
   and that its fix shifts wins from slower, drain-based factions.
4. **Assembly Line `extra_processing` removal (tuneA) is necessary but not sufficient.**
   On top of the Crime Lord variant (`tier1_40_crime`), removing only
   `extra_processing` from Assembly Line drops Industry **75.0% -> 64.1%** (-10.9
   pts; CI overlaps ~±8-10), while Underworld rises slightly (51.6 -> 52.3), Military
   63.3 -> 66.4, Commerce 32.0 -> 35.2, Government 28.1 -> 32.0. Industry remains far
   above band, Military is now the highest at 66.4%, and Commerce/Government remain
   below 40%. One number tweak does not restore balance; §5 pairs this with
   complementary levers (Commerce/Debt, Government clock, Underworld package).

**Mirror games (16 per faction per config):**

| Config | Industry mirror | Military mirror | Commerce mirror | Government mirror | Underworld mirror |
| --- | --- | --- | --- | --- | --- |
| `current_defaults` | 11.69t; FP 56%; DO 0/16 | 14.31t; FP 56%; DO 0/16 | 22.94t; FP 50%; DO 6/16 | 31.44t; FP 56%; DO 3/16 | 11.50t; FP 62%; DO 0/16 |
| `tier1_40_defaults` | 14.25t; FP 62%; DO 0/16 | 15.38t; FP 62%; DO 0/16 | 16.69t; FP 50%; DO 0/16 | 29.69t; FP 56%; DO 4/16 | 14.25t; FP 69%; DO 0/16 |
| `tier1_40_crime` | 14.25t; FP 62%; DO 0/16 | 15.38t; FP 62%; DO 0/16 | 16.69t; FP 50%; DO 0/16 | 29.69t; FP 56%; DO 4/16 | 16.12t; FP 44%; DO 0/16 |
| `tier1_40_crime_tuneA` | 17.88t; FP 50%; DO 0/16 | 15.38t; FP 62%; DO 0/16 | 16.69t; FP 50%; DO 0/16 | 29.69t; FP 56%; DO 4/16 | 16.12t; FP 44%; DO 0/16 |

*Cell = average player-turns; FP = first-player win rate; DO = deck-out games / 16. Mirror games are shared between configs that differ only in non-mirror matchups/factions.*

- **Government mirrors stall and deck out in every tier_1 config:** 29.69
  player-turns (14.8 rounds) and **4/16 deck-outs (25%)** in `tier1_40_defaults`,
  `tier1_40_crime` and `tier1_40_crime_tuneA`; 31.44 turns and 3/16 deck-outs in
  current. No content change tested here fixes it because it is intrinsic to the
  Government tier_1 kit (Shield + reactive Levy/Garrison/Fortify/Curfew/Audit, no
  proactive clock, no draw cards) — see §3.5 D.
- **Commerce mirrors deck out only in the all-tier starter** (22.94 turns, 6/16
  deck-outs) because tier_2/tier_3 draw engines (Brokerage/Investment Fund/Commission
  Agent/Open Ledger loops) accelerate natural deck depletion; the tier_1 recipe
  reduces its mirror to 16.69 turns, 0 deck-outs.
- **First-player mirror rates:** 44/80 to 48/80 (55–60%); tier_1 Underworld mirror
  11/16 (69%) though n=16 is noisy. Every mirror cell above 50% is a signal that turn
  order matters even in symmetric decks.

**First-player economy split (cross-faction games; first seat alternates by game index):**

| Config | First own turns | Second own turns | First mana spent | Second mana spent | First damage dealt | Second damage dealt | First cap t3/t5 | Second cap t3/t5 | First WR |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `current_defaults` | 7.41 | 6.82 | 35.40 | 32.49 | 25.26 | 21.08 | 3.49 / 5.67 | 3.69 / 5.89 | 56.9% |
| `tier1_40_defaults` | 7.83 | 7.31 | 35.15 | 33.61 | 25.30 | 22.55 | 3.08 / 4.89 | 3.23 / 5.23 | 59.4% |
| `tier1_40_crime` | 8.12 | 7.60 | 35.29 | 34.59 | 25.40 | 24.18 | 3.08 / 4.76 | 3.23 / 5.09 | 55.0% |
| `tier1_40_crime_tuneA` | 8.28 | 7.75 | 35.21 | 34.02 | 25.86 | 23.34 | 2.96 / 4.50 | 3.06 / 4.70 | 56.2% |

- The first player gets **~0.5–0.6 extra own turns per game**, spends ~1.5–2.9 more
  mana, and deals ~1.2–4.2 more damage; the edge shows up as tempo/damage, not as a
  higher capacity curve at turn 5 (second players' t5 capacity is slightly higher in
  this sample). **Seat 0 cross WR is 47.5% (current) / 49.4% (tier_1)** — close to
  50% — while the *first-seat* WR is 56.9% / 59.4%, confirming the skew is turn order,
  not the fixed seat-0 faction assignment.
- Even with the accepted skip-first-draw compensation (P-04), first-player cross WR
  is **outside the 45–55% release band in `tier1_40_defaults` (59.4%, CI 53.9–64.6)**
  and near/above its upper edge in the other main configs; mirror first-player rates
  are 52.5–60.0% (CI ±11). This is a live pacing/fairness flag (ER-U2).

**Matchups (row faction win rate vs column, aggregated both seat orders; 32 games per unordered pair in main configs; CI roughly ±15-17 pts per cell, so read structure not exact values):**

**current_defaults**

| Row vs Col | Industry | Military | Commerce | Government | Underworld |
| --- | ---: | ---: | ---: | ---: | ---: |
| Industry | - | 84.4% (27-5) | 53.1% (17-15) | 87.5% (28-4) | 93.8% (30-2) |
| Military | 15.6% (5-27) | - | 3.1% (1-31) | 78.1% (25-7) | 84.4% (27-5) |
| Commerce | 46.9% (15-17) | 96.9% (31-1) | - | 90.6% (29-3) | 90.6% (29-3) |
| Government | 12.5% (4-28) | 21.9% (7-25) | 9.4% (3-29) | - | 84.4% (27-5) |
| Underworld | 6.2% (2-30) | 15.6% (5-27) | 9.4% (3-29) | 15.6% (5-27) | - |

**tier1_40_defaults**

| Row vs Col | Industry | Military | Commerce | Government | Underworld |
| --- | ---: | ---: | ---: | ---: | ---: |
| Industry | - | 65.6% (21-11) | 93.8% (30-2) | 81.2% (26-6) | 68.8% (22-10) |
| Military | 34.4% (11-21) | - | 65.6% (21-11) | 96.9% (31-1) | 53.1% (17-15) |
| Commerce | 6.2% (2-30) | 34.4% (11-21) | - | 34.4% (11-21) | 90.6% (29-3) |
| Government | 18.8% (6-26) | 3.1% (1-31) | 65.6% (21-11) | - | 75.0% (24-8) |
| Underworld | 31.2% (10-22) | 46.9% (15-17) | 9.4% (3-29) | 25.0% (8-24) | - |

**tier1_40_crime_tuneA**

| Row vs Col | Industry | Military | Commerce | Government | Underworld |
| --- | ---: | ---: | ---: | ---: | ---: |
| Industry | - | 53.1% (17-15) | 81.2% (26-6) | 65.6% (21-11) | 56.2% (18-14) |
| Military | 46.9% (15-17) | - | 65.6% (21-11) | 96.9% (31-1) | 56.2% (18-14) |
| Commerce | 18.8% (6-26) | 34.4% (11-21) | - | 34.4% (11-21) | 53.1% (17-15) |
| Government | 34.4% (11-21) | 3.1% (1-31) | 65.6% (21-11) | - | 25.0% (8-24) |
| Underworld | 43.8% (14-18) | 43.8% (14-18) | 46.9% (15-17) | 75.0% (24-8) | - |

- **Industry beats every faction in every main config**; only Crime Lord Underworld
  keeps it close (68.8% -> 59.4% with crime; 56.2% after tuneA). Commerce vs Industry
  is 6.2% (tier1) / 46.9% (current all-tier where Commerce has its premium engines).
- **Military vs Government is the most extreme fixed matchup** (Military 96.9% in
  both tier_1 configs; Government's reactive Shield/attack-tax kit has no answer to
  Formation/Barrage board pump), while **Government vs Underworld is 75.0% with
  Spymaster but 25.0% with Crime Lord** (Crime Lord's direct pings/removal flip it).
- **Commerce vs Underworld is 90.6% under Spymaster defaults but 53.1% after Crime
  Lord**; Commerce vs Government stays 34.4% (Government wins 65.6%) in tier_1
  because Government's attack taxes/Shield counter Commerce's low-power drain board.
- The structure is rock-paper-scissors with one dominant faction (Industry): changing
  Underworld's Leader moves points between Underworld, Commerce and Government
  without touching Industry's top position.

### 3.3 Economy: mana, ramp, card flow, board, damage, and durability

**Capacity curves (mean capacity at Start Phase of own turn *t*; base = processing-only curve *t*; R_t = capacity − base; n=128 for t<=4/5 except where noted; t6 survivor-conditioned):**

| Config / Faction | t1 | t2 | t3 | t4 | t5 | t6 | R2 | R3 | R4 | R5 | n(t6) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| *base (process only)* | 1.00 | 2.00 | 3.00 | 4.00 | 5.00 | 6.00 | 0.00 | 0.00 | 0.00 | 0.00 | - |
| `current_defaults` industry | 1.00 | 4.48 | 6.41 | 9.06 | 11.39 | 14.82 | +2.48 | +3.41 | +5.06 | +6.39 | 84 |
| `current_defaults` military | 1.00 | 1.98 | 2.90 | 3.70 | 4.44 | 5.12 | -0.02 | -0.10 | -0.30 | -0.56 | 97 |
| `current_defaults` commerce | 1.00 | 1.98 | 2.88 | 3.70 | 4.45 | 5.16 | -0.02 | -0.12 | -0.30 | -0.55 | 122 |
| `current_defaults` government | 1.00 | 1.93 | 2.80 | 3.59 | 4.31 | 5.00 | -0.07 | -0.20 | -0.41 | -0.69 | 117 |
| `current_defaults` underworld | 1.00 | 1.98 | 2.96 | 3.92 | 4.82 | 5.66 | -0.02 | -0.04 | -0.08 | -0.18 | 89 |
| `tier1_40_defaults` industry | 1.00 | 3.34 | 4.34 | 6.19 | 7.99 | 9.89 | +1.34 | +1.34 | +2.19 | +2.99 | 123 |
| `tier1_40_defaults` military | 1.00 | 1.96 | 2.89 | 3.77 | 4.62 | 5.35 | -0.04 | -0.11 | -0.23 | -0.38 | 117 |
| `tier1_40_defaults` commerce | 1.00 | 1.99 | 2.88 | 3.66 | 4.17 | 4.79 | -0.01 | -0.12 | -0.34 | -0.83 | 111 |
| `tier1_40_defaults` government | 1.00 | 1.92 | 2.84 | 3.55 | 4.12 | 4.57 | -0.08 | -0.16 | -0.45 | -0.88 | 124 |
| `tier1_40_defaults` underworld | 1.00 | 1.98 | 2.82 | 3.59 | 4.38 | 5.19 | -0.02 | -0.18 | -0.41 | -0.62 | 124 |
| `tier1_40_crime` industry | 1.00 | 3.34 | 4.34 | 6.20 | 7.95 | 9.83 | +1.34 | +1.34 | +2.20 | +2.95 | 122 |
| `tier1_40_crime` other factions | 1.00 | 1.92–1.99 | 2.84–2.88 | 3.41–3.75 | 3.79–4.59 | 4.21–5.29 | ≤0 | ≤0 | ≤0 | ≤0 | - |
| `tier1_40_crime_tuneA` industry | 1.00 | 2.62 | 3.62 | 4.62 | 6.33 | 7.83 | +0.62 | +0.62 | +0.62 | +1.33 | 127 |
| `tier1_40_crime_tuneA` other factions | 1.00 | 1.92–1.99 | 2.82–2.88 | 3.41–3.75 | 3.80–4.59 | 4.22–5.32 | ≤0 | ≤0 | ≤0 | ≤0 | - |

*Full row values for `tier1_40_crime` and `tier1_40_crime_tuneA` are in the economy tables below. Curves are survivor-conditioned from t6 onward (only seats whose game lasted to own turn 6; e.g., Industry t6 mean 14.82 in `current_defaults` is n=84 and reflects games that went long, often wins; use t<=5 for cross-config comparisons).*

**Per-faction economy detail (cross-faction games; averages per seat/game; 128 games per faction per main config):**

**current_defaults**

| Faction | Own turns | Cap t1→t6 | Non-process cap gain/game [breakdown] | Processed (per turn) | Mana spent | Unspent at turn end | Util | Draws (effect) | Hand t1→t5 | Units t1/t3/t5 | Dmg dealt/game (combat+effect) | Dmg/own turn | Shield gained/abs | Debt recv/paid/forgiven | Last-turn deck | Deck-out losses |
| --- | ---: | --- | --- | ---: | ---: | ---: | ---: | ---: | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| industry | 6.32 | 1.00→14.82 | 17.91 [proc 4.09 / doc 4.72 / card 3.32 / trig 9.87] | 4.09 (0.672) | 53.05 | 24.04 | 0.688 | 12.19 (6.37) | 4.91→2.88 | 0.0/1.01/1.77 | 34.91 (33.62+1.29) | 5.88 | 0/0 | 1.91/1.79/0.0 | 22.59 | 0/128 |
| military | 6.95 | 1.00→5.12 | 0 (proc only 5.28) | 5.28 (0.778) | 25.51 | 3.68 | 0.874 | 12.38 (5.93) | 4.90→5.50 | 0.88/0.54/0.72 | 19.77 (19.77+0) | 2.78 | 0/0 | 1.77/1.48/0.01 | 22.35 | 0/128 |
| commerce | 8.14 | 1.00→5.16 | 0 (proc only 6.19) | 6.19 (0.773) | 37.49 | 1.98 | 0.950 | 19.11 (11.49) | 5.93→4.21 | 0.0/0.34/1.11 | 27.35 (15.44+11.91) | 3.48 | 0/0 | 0/0/0 | 14.84 | 1/128 |
| government | 7.75 | 1.00→5.00 | 0 (proc only 5.09) | 5.09 (0.663) | 28.99 | 3.92 | 0.881 | 11.16 (3.91) | 4.98→4.17 | 0.0/0.02/0.40 | 17.47 (1.20+16.27) | 2.22 | 10.88/13.44 | 1.97/1.66/0.0 | 23.84 | 0/128 |
| underworld | 6.41 | 1.00→5.66 | 0 (proc only 5.76) | 5.76 (0.911) | 24.68 | 3.54 | 0.875 | 17.48 (11.56) | 5.92→7.62 | 0.0/0.24/0.83 | 16.36 (2.91+13.45) | 2.61 | 0/0 | 1.62/1.44/0.0 | 12.08 | 0/128 |

**tier1_40_defaults**

| Faction | Own turns | Cap t1→t6 | Non-process cap gain/game [breakdown] | Processed (per turn) | Mana spent | Unspent at turn end | Util | Draws (effect) | Hand t1→t5 | Units t1/t3/t5 | Dmg dealt/game (combat+effect) | Dmg/own turn | Shield gained/abs | Debt recv/paid/forgiven | Last-turn deck | Deck-out losses |
| --- | ---: | --- | --- | ---: | ---: | ---: | ---: | ---: | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| industry | 7.22 | 1.00→9.89 | 8.88 [proc 4.12 / doc 5.48 / card 0 / trig 3.40] | 4.12 (0.579) | 47.88 | 12.23 | 0.797 | 12.20 (5.48) | 5.00→3.41 | 0.0/0.68/1.58 | 32.21 (32.21+0) | 4.61 | 0/0 | 0.29/0.29/0.0 | 22.20 | 0/128 |
| military | 7.40 | 1.00→5.35 | 0 (proc only 5.82) | 5.82 (0.800) | 30.48 | 3.91 | 0.886 | 13.12 (6.23) | 5.00→6.68 | 1.00/0.83/1.27 | 26.34 (26.34+0) | 3.72 | 0/0 | 0.31/0.30/0.0 | 21.09 | 0/128 |
| commerce | 7.41 | 1.00→4.79 | 0 (proc only 5.27) | 5.27 (0.714) | 31.17 | 1.42 | 0.956 | 15.65 (8.73) | 6.00→3.79 | 0.0/0.46/1.17 | 18.58 (3.81+14.77) | 2.53 | 0/0 | 0/0/0 | 18.42 | 1/128 |
| government | 7.96 | 1.00→4.57 | 0 (proc only 4.80) | 4.80 (0.608) | 29.24 | 3.42 | 0.895 | 12.56 (5.10) | 5.00→5.12 | 0.0/0.42/0.96 | 19.51 (3.63+15.88) | 2.40 | 7.69/10.22 | 0.95/0.84/0.0 | 22.13 | 0/128 |
| underworld | 7.86 | 1.00→5.19 | 0 (proc only 6.54) | 6.54 (0.848) | 33.12 | 3.72 | 0.899 | 22.68 (15.39) | 6.00→7.42 | 0.0/1.18/1.51 | 23.00 (7.01+15.99) | 2.98 | 0/0 | 0.33/0.30/0.0 | 5.46 | 1/128 |

**tier1_40_crime**

| Faction | Own turns | Cap t1→t6 | Non-process cap gain/game [breakdown] | Processed (per turn) | Mana spent | Unspent | Util | Draws (effect) | Hand t1→t5 | Dmg dealt/game | Shield gained/abs | Debt recv/paid | Last-turn deck |
| --- | ---: | --- | --- | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| industry | 7.28 | 1.00→9.83 | 9.04 [proc 4.09 / doc 5.56 / trig 3.48] | 4.09 (0.572) | 48.65 | 12.48 | 0.796 | 12.34 (5.56) | 5.00→3.39 | 32.95 | 0/0 | 0.29/0.29 | 22.06 |
| military | 8.22 | 1.00→5.29 | 0 (proc 6.20) | 6.20 (0.781) | 33.62 | 6.97 | 0.828 | 14.04 (6.32) | 5.00→6.38 | 27.92 | 0/0 | 0.31/0.30 | 20.18 |
| commerce | 7.49 | 1.00→4.80 | 0 (proc 5.28) | 5.28 (0.708) | 31.64 | 1.44 | 0.957 | 16.05 (9.06) | 6.00→3.81 | 18.78 | 0/0 | 0/0 | 18.16 |
| government | 7.75 | 1.00→4.52 | 0 (proc 4.64) | 4.64 (0.604) | 28.10 | 3.20 | 0.898 | 12.20 (4.95) | 5.00→5.20 | 19.26 | 7.61/10.20 | 0.95/0.84 | 22.50 |
| underworld | 8.55 | 1.00→4.21 | 0 (proc 5.27) | 5.27 (0.634) | 32.70 | 3.20 | 0.911 | 14.91 (6.91) | 6.00→4.52 | 25.04 | 0/0 | 0.30/0.27 | 14.16 |

**tier1_40_crime_tuneA**

| Faction | Own turns | Cap t1→t6 | Non-process cap gain/game [breakdown] | Processed (per turn) | Mana spent | Unspent | Util | Draws (effect) | Hand t1→t5 | Dmg dealt/game | Shield gained/abs | Debt recv/paid | Last-turn deck |
| --- | ---: | --- | --- | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| industry | 7.64 | 1.00→7.83 | 8.20 [proc 3.57 / doc 4.98 / trig 3.23] | 3.57 (0.471) | 44.86 | 9.70 | 0.822 | 12.12 (4.98) | 5.00→3.98 | 30.07 | 0/0 | 0.39/0.39 | 21.58 |
| military | 8.34 | 1.00→5.32 | 0 (proc 6.30) | 6.30 (0.783) | 34.34 | 7.09 | 0.829 | 14.22 (6.38) | 5.00→6.38 | 28.74 | 0/0 | 0.31/0.30 | 20.00 |
| commerce | 7.68 | 1.00→4.78 | 0 (proc 5.35) | 5.35 (0.701) | 32.66 | 1.48 | 0.957 | 16.62 (9.45) | 6.00→3.83 | 19.43 | 0/0 | 0/0 | 17.65 |
| government | 7.86 | 1.00→4.52 | 0 (proc 4.66) | 4.66 (0.597) | 28.56 | 3.42 | 0.893 | 12.41 (5.05) | 5.00→5.21 | 19.71 | 7.84/10.38 | 0.95/0.84 | 22.29 |
| underworld | 8.56 | 1.00→4.22 | 0 (proc 5.28) | 5.28 (0.635) | 32.66 | 3.26 | 0.909 | 14.90 (6.88) | 6.00→4.51 | 25.05 | 0/0 | 0.30/0.27 | 14.48 |

*Breakdown labels: proc = processing-event capacity (`card_processed`); doc = Doctrine activation (Run the Line); card = Directive (Rolling Overtime); trig = triggered ability capacity (Overclock keyword, Salvage keyword, Halden "Full Shift" deploy trigger, queued trigger resolution). Trigger/card attribution uses the action context and is exact at the aggregate level for these mono-faction decks (`current_defaults` Industry non-process = 17.91: card 3.32, doctrine 4.72, triggered 9.87). Processing column is separate from non-process cap gain.*

Key economy observations:

- **Only Industry grows capacity beyond one-per-turn processing.** Across every
  non-Industry seat in every config, non-processing capacity gain is exactly 0 and
  capacity curves track the base processing curve within -0.88 to -0.02 at turn 5.
  The shortfall is explained by missed processing/draw differences (Government
  lowest at 0.60–0.66 processes/turn and R5 -0.69 to -0.88; Underworld highest early
  at 0.85–0.91 processes/turn when Spymaster/Exploit draws feed Units).
- **Industry's ramp is a turn-2 snowball, not a slow late-game payoff.**
  `current_defaults`: mean capacity at turn 2 is **4.48** vs base 2 (78% of Industry
  seats have >=4 at turn 2; 94% have >=5 at turn 4); t5 11.39 vs base 5. Sources per
  game: triggered abilities 9.87 (Overclock + Halden + queued triggers), doctrine
  (Assembly Line) 4.72, Rolling Overtime Directive 3.32, processing 4.09.
  `tier1_40_defaults`: cap t2 3.34 (67% >=4), t5 7.99; sources: doctrine 5.48,
  triggered 3.40, processing 4.12. In tier_1, Assembly Line alone is ~62% of
  non-process growth; Halden's deploy refund + Overclock fill the rest.
- **Assembly Line `extra_processing` removal (`tuneA`) halves Industry's ramp excess
  at turn 5 and drops its win rate ~11 points.** Industry cap t2/t4/t5 goes
  3.34→2.62 / 6.20→4.62 / 7.95→6.33 (R5 +2.95→+1.33); non-process gain 9.04→8.20
  (doctrine 5.56→4.98, triggered 3.48→3.23, processing 4.09→3.57); win rate
  75.0%→64.1%. It still leaves R5 +1.33 and Industry at 64.1%, and the remaining
  non-process gain (8.20/game) is still nearly double the old tier_1 baseline's
  doctrine+trigger share — additional levers are needed for band.
- **Industry's ramp outruns its ability to spend.** Mana utilization is lowest for
  Industry (`current` 0.688, `tier1` 0.797, `tuneA` 0.822 vs 0.83–0.96 for other
  factions), with 24.04 unspent mana per game (current) / 12.23 (tier1) and >=4 mana
  left unspent at end of 25.3% (current) / 17.6% (tier1) of Industry turns vs <=2.2%
  for all other factions. Yet Industry still wins 79.7%/77.3%: the value is in the
  early burst (Rolling Overtime/Halden/Assembly Line refunds make ramp mana-neutral
  or positive on the turn played) and board snowball (Industry combat damage
  33.6–32.2 per game at 5.88/4.61 per own turn), not in using every point of late mana.
- **First-player economy is a tempo edge:** first seat gets 7.41 vs 6.82 own turns
  (current) / 7.83 vs 7.31 (tier1), spends 35.4 vs 32.5 / 35.2 vs 33.6 mana and deals
  25.3 vs 21.1 / 25.3 vs 22.6 damage; see §3.2.
- **Commerce lives on draw, not board or ramp.** Current: 19.11 draws/game (11.49
  effect draws), 0.95 utilization (spends almost everything), 37.49 mana spent,
  board power at turn 5 only 3.19 vs Industry 10.27, damage 27.35 (15.44 combat +
  11.91 effect drain). Tier_1: 15.65 draws (8.73 effect), 18.58 damage (3.81 combat
  + 14.77 effect), board power 2.43 at t5. Extra opening card from Open Ledger makes
  Commerce hand t1 6.0 (5.93 current) vs 5.0 for everyone else. Its all-tier win
  engine is the premium draw/drain suite; its tier_1 deck is mid/low because it has
  no tier_1 permanent removal and only one Debt card (Merchant Guild).
- **Debt is a tiny, almost-always-paid mana tax.** Debt received per victim in cross
  games is only 0.29–0.39/game in tier_1 configs (0.3–0.95 for Government/Industry
  depending on matchup) and 1.6–2.0/game in current all-tier; aggregate payment rate
  is ~100% (forgiven ≈0.00–0.01/game; 99–100% of Debt events paid in full). Debt
  reduces the victim's next-turn mana by roughly its amount (1–2 mana per game, ~4–6%
  of the victim's 30–48 total mana spent), never decks or damages. It is not a
  primary cause of Commerce's current dominance (the all-tier drain/draw suite is),
  and in tier_1 it is too small to close Commerce's gap. The model prices Debt at
  0.9 points vs player damage 0.7 despite this weak measured impact.
- **Underworld with Spymaster/Black Market over-draws, bloats its hand, and kills
  itself.** Tier_1 defaults: 22.68 draws/game (15.39 from effects, 2.94/own turn),
  hand at own turn 5 **7.42** (and 9.15 by turn 8 in surviving games), last-turn
  deck only **5.46 cards**, self-inflicted life loss **15.74/game** (Exploit/Black
  Market/other self-loss) versus 12.99 taken from the opponent — over half its life
  loss is self-inflicted — and only 23.00 total damage dealt while winning 28.1%.
  Current all-tier: 17.48 draws, hand 7.62 at t5, 10.52 self-loss vs 22.12 taken;
  last-turn deck 12.08. It is a deck-out risk in slow games and loses the life race
  in fast ones. With Crime Lord (`tier1_40_crime`), draws fall to 14.91 (effect
  6.91), hand t5 4.52, last-turn deck 14.16, self-loss 10.90, damage 25.04, win
  51.6%: removing Spymaster's draw-life trigger/Exploit engine and adding Hit/
  Poison pressure fixes both sides of the problem.
- **Government generates Shield but not a clock.** Current: shield gained 10.88,
  absorbed 13.44/game (absorbed 30% of attempted incoming: 13.44 vs 31.35 life lost);
  tier_1: gained 7.69, absorbed 10.22 (25% of incoming; 22.84 combat + 7.10 effect
  taken). Its board is nearly empty (units at start of turn 5: 0.40 current / 0.96
  tier_1; combat damage dealt only 1.20 / 3.63 per game), damage is almost entirely
  non-combat (`effect_damage` 16.27/15.88 from Levy/Doctrine/Audit etc.), and it has
  no card-draw card (only Civic Administration's draw 1 on activation). Shield
  absorbs damage but does not stop the opponent's board from growing; in mirrors both
  sides accumulate Shield and neither can close, producing 29.7–31.4-turn mirror
  games with 19–25% deck-outs (natural draw exhaustion). Government also has the
  worst processing rate (0.60–0.66/turn) and a high `R5` shortfall (-0.69 to -0.88).
- **Card draw converts to capacity for every faction via processing, but only
  Industry prints capacity.** Non-Industry curves are slightly below base because
  processing misses occur (gov 4.8 tier1; commerce 5.27; military 5.82; underworld
  6.54/game). Underworld's extra draw actually raises its processed count (0.85/turn)
  and curves close to base early; its failure is the life/deck cost of that draw,
  not lack of mana.

### 3.4 Sensitivity probes: which ramp pieces actually drive Industry?

Five extra configs at **6 games per ordered pairing (150 games/config: 120 cross + 30 mirrors; 48 cross games/faction, CI ~±14 pts; 12 games per unordered matchup)** share the same seed bank as each other. `tier1_40_sens`, `tier1_40_crime_sens` and `current_sens` are matched baselines (no overrides, same seeds/schedule) for the probes. These are directional screens, not release evidence, but the large paired shifts are informative.

| Config | Matched baseline | Industry WR | Military | Commerce | Government | Underworld | Ind cap t5 | Ind non-process gain/game [doctrine / triggered / card / process] | First cross WR | Avg turns cross |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: |
| `tier1_40_sens` | — (tier_1 defaults) | 79.2% (38-10) | 62.5% | 37.5% | 50.0% | 20.8% | 7.94 | 8.69 [5.46 / 3.23 / 0 / 4.10] | 57.5% | 15.49 |
| `tier1_40_tuneA` | `tier1_40_sens` | **60.4%** (29-19) | 64.6% | 41.7% | 58.3% | 25.0% | 6.10 | 7.71 [4.96 / 2.75 / 0 / 3.81] | 61.7% | 16.05 |
| `current_sens` | — (current starters) | 72.9% (35-13) | 47.9% | 85.4% | 39.6% | 4.2% | 10.09 | 17.25 [4.75 / 9.42 / 3.08 / 4.27] | 51.7% | 14.28 |
| `current_tuneA` | `current_sens` | **64.6%** (31-17) | 50.0% | 87.5% | 43.8% | 4.2% | 9.70 | 18.96 [4.33 / 11.56 / 3.06 / 3.77] | 48.3% | 14.50 |
| `tier1_40_crime_sens` | — (tier_1 + Crime Lord) | 77.1% (37-11) | 60.4% | 29.2% | 31.2% | 52.1% | 7.92 | 8.54 [5.48 / 3.06 / 0 / 4.06] | 53.3% | 15.88 |
| `tier1_40_crime_no_overclock` | `tier1_40_crime_sens` | **77.1%** (37-11) | 60.4% | 29.2% | 31.2% | 52.1% | 7.81 | 8.08 [5.46 / 2.62 / 0 / 4.06] | 53.3% | 15.88 |
| `tier1_40_crime_no_halden_cap` | `tier1_40_crime_sens` | **70.8%** (34-14) | 62.5% | 31.2% | 31.2% | 54.2% | 6.96 | 6.06 [5.60 / 0.46 / 0 / 4.29] | 50.8% | 16.17 |
| `tier1_40_crime_no_line_cap` | `tier1_40_crime_sens` | **27.1%** (13-35) | 70.8% | 43.8% | 43.8% | 64.6% | 4.52 | 1.46 [0 / 1.46 / 0 / 4.52] | 50.0% | 16.60 |

What the paired probes isolate (tier_1 + Crime Lord baseline, same seeds):

- **Overclock capacity is nearly irrelevant in the tier_1 Industry starter.**
  Removing `gain_resource_capacity` from all `overclock` keyword templates changed
  Industry's non-processing capacity gain by only ~0.46/game (8.54→8.08; cap t5 7.92→7.81) and
  produced **identical win/loss/turn outcomes** in all 150 games (only 3 games differ
  in action count). Foundry Apprentice (2g+1I, 2/1, Overclock 1, 8 copies in the
  recipe) is often processed away or is too slow/expensive relative to Assembly Line
  and Halden; when it is deployed its Overclock triggers contribute ~0.44 capacity/game.
  Conclusion: **Overclock is not the tier_1 offender**, even though it is the poster
  keyword for Industry ramp. (Caveat: 6-game screen; small effect could still matter
  at 16-40 games, but it cannot explain a 77% win rate.)
- **Halden's "Full Shift" deploy trigger is a moderate contributor.** Removing
  `gain_resource_capacity` from `ind_leader_1` ability index 1 cuts non-processing
  capacity gain 8.54→6.06 (-2.48/game; triggered 3.06→0.46, leaving only Overclock), cap t5
  7.92→6.96, and Industry WR 77.1%→70.8% (-6.3 pts); other factions move ≤3 pts.
  Useful secondary lever, not sufficient alone.
- **Assembly Line's capacity gain is the dominant lever.** Removing only
  `gain_resource_capacity` from `ind_doctrine_1`'s activation (keeping draw 1, extra
  processing, and the +1 power aura) cuts doctrine capacity gain 5.48→0,
  non-processing capacity gain 8.54→1.46, cap t5 7.92→4.52 (near base), and **Industry WR
  77.1%→27.1% (37-11 → 13-35; -50 pts)**, with Underworld 52.1→64.6 and Military
  60.4→70.8 as the freed wins redistribute. Note this is a stronger intervention
  than `tuneA`: removing only `extra_processing` (`tuneA`) cuts cap t5 7.92→6.10 and
  Industry WR 77.1%→60.4% in the matched tier_1 sensitivity pair (-18.8 pts;
  `tier1_40_tuneA` vs `tier1_40_sens`). The capacity-gain part is worth more than
  the extra processing because it is a guaranteed +1 capacity/+1 available every
  activation even without a spare Unit, and because without it Assembly Line is no
  longer mana-neutral.
- **In current all-tier starters, removing `extra_processing` only dents Industry**
  (`current_sens` 72.9%→`current_tuneA` 64.6%, -8.3 pts) because Rolling Overtime
  (3.06/game) and the triggered suite (Overclock/Halden/Salvage 9.42-11.56/game)
  remain; Commerce is unaffected in relative terms and actually rises to 87.5% while
  Underworld stays at 4.2% (2-46). Tuning only Assembly Line's extra processing does
  not fix all-tier Commerce/Underworld either.
- Directional conclusion: for tier_1 starters, **Assembly Line should be tuned first
  (remove `extra_processing` at minimum; consider removing/limiting its capacity gain
  or making it not refund mana)**, then Halden's trigger if needed; Overclock is a
  low-yield target at starter power level. In all-tier decks, Rolling Overtime and
  the stacked trigger suite also need attention.

### 3.5 Root causes (with measured evidence and uncertainty)

**A. Industry capacity ramp dominance (primary, high confidence).**
Measured: Industry is the only faction with non-processing capacity growth (17.91/game
current, 8.88-9.04 tier_1; every other faction exactly 0). Its capacity at own turn
2 is 4.48 (base 2; 78% of seats ≥4) in current and 3.34 (67% ≥4) in tier_1, reaching
11.39/7.99 at turn 5 (base 5). Seat-level association is strong but confounded:
seats with ≥6 non-process capacity gain win 76-89% of cross games (n=99-122; 82-89%
in the three non-tuneA main configs) vs 42-46% for zero gain (n=512); turn-4
capacity excess ≥3 wins 82-85% vs ≤0 43-46% in main configs.
The 6-game removal probes show causality is concentrated in **Assembly Line's
capacity gain** (removal collapses Industry to 27.1%), less in Halden (-6.3 pts), and
not measurably in Overclock (0 pts). Mechanically, `gain_resource_capacity` adds both
capacity and available mana, so Rolling Overtime (pay 2, gain 2 + token + extra
processing), Assembly Line (pay 2, gain 1 available + extra processing = net 0 mana
for +2 capacity and a draw) and Halden (free +1 capacity per deploy) are
mana-refunding ramp; Industry's capacity outruns its spending (25.3%/17.6% of turns
end with ≥4 unspent mana vs ≤2.2% for others) yet still wins on early tempo and board
scaling. Uncertainty: single seed bank, bot plays ramp greedily; does not change the
magnitude.

**B. Cost-model mismatches (high confidence, structural).**
The deterministic cost model ranks factions inversely to measured strength: 40-card
starter model totals vs cross WR give negative rank correlation (current Spearman
-0.30; tier_1 -0.50); Government has the highest model total (272.45 current / 195.50
tier_1) and is among the weakest (32.0%/40.6%), while Industry has the lowest tier_1
total (164.46) and is strongest (77.3%). Every starter leaves 24.5–59.0 model points
unspent due to ceil/rounding (mean gap -0.61 to -1.12/card tier_1; infrastructure and
directives average -1.77/-1.79). Keyword pricing is separate from template pricing:
ratio `cost_points_per_amount` vs `ability_points(template)` ranges 1.34x (Poison) to
6.51x (Fortify), with Overclock 3.68x, Brokerage 3.49x, Formation 3.99x, Retrofit
4.00x. `gain_resource_capacity` is weighted 1.2 points (x0.8 self) despite being an
unlimited repeatable, mana-refunding +1/turn; `draw_cards` is 1.4; static auras are
x3 but stat deltas are only 0.55 raw. All ten Doctrine activations clamp to 0.50
model points (raw 2.44–5.67), so the model cannot rank Doctrines; `create_token` and
`recover_unit` fall back to `any_unit` 1.1x scope while `gain_shield` uses `self`
0.8x. Uncertainty: model points are pricing inputs, not a win-probability claim —
but the stated goal is a deterministic balance framework, and today the model cannot
explain why Industry/Commerce win or why Government loses.

**C. Commerce vs Underworld vs Government gaps (high confidence for direction).**
The three non-ramp "engine/attrition" factions fail for different economic reasons:
- **Commerce** is a draw/drain engine whose power is concentrated in tier_2/3
  cards. In current all-tier it wins 81.2% (and beats Military 31-1) via 19.1
  draws/game, 37.5 mana spent, 0.95 utilization and 11.9 effect damage; in tier_1 it
  drops to 41.4% (32.0% with Crime Lord in the pool) because its tier_1 kit has no
  permanent removal, only one Debt card and lower board stats (power at turn 5: 2.43
  tier_1 vs 8.02 Industry), leaving it unable to answer Industry/Military board
  snowballs (6.2% vs Industry, 34.4% vs Military tier_1). It still hard-counters
  Underworld-with-Spymaster (90.6%) but loses to Government (34.4%; Government's
  attack taxes/Shield counter Commerce's low-power drain board), so its tier_1
  matchup spread is extreme (6.2%–90.6%). In current all-tier the premium cards flip
  that: Commerce is near-even with Industry (46.9% in Commerce's row; Industry 53.1%)
  and beats Military 96.9%, Government 90.6% and Underworld 90.6%.
- **Underworld** with default Spymaster + Black Market over-draws and self-damages:
  tier_1 22.68 draws/game (15.39 effect), hand 7.42 at turn 5 (9.15 at turn 8),
  last-turn deck 5.46, self life loss 15.74 vs 12.99 taken from opponents, win 28.1%;
  current 17.48 draws, hand 7.62 at t5, self-loss 10.52 vs 22.12 taken, win 11.7%.
  Its largest win-rate swing is the Leader swap (+23.5 pts to 51.6% in main, +31.3 pts
  in the 6-game tier_1 baseline comparison 20.8%→52.1%), which removes Spymaster's
  draw-life trigger and replaces it with Hit/Poison pressure + paid removal and cuts
  draws/hand bloat (14.9 draws, hand 4.5, deck end 14.2 in `tier1_40_crime`). Even
  with Crime Lord, Underworld keeps 10.9 self-loss/game and is still fragile, but it
  moves into band at the expense of Commerce/Government. Under the current bot,
  Spare Parts (`ind_card_05`) is never set (token-only operation scores zero), so
  Industry's token tool is understated (see G); Night Raid/Audit/etc. are set
  because their bounce/discard/damage effects score positive, and Street Tax is set
  for its start-of-turn damage (recover is unscored but positive damage carries it).
- **Government** has a defensive engine without a clock: 7.7–10.9 Shield gained and
  10.2–13.4 absorbed per game (25–30% of attempted incoming damage), but units at
  turn 5 under 1.0 and combat damage dealt 1.2–3.6/game (versus 15–34 for others);
  32.0%/40.6% cross WR, 3.1% vs Military in both tier_1 configs, 25% vs Crime Lord
  Underworld. Shield delays losses but does not kill; its mirrors stall to 29.7–31.4
  turns with 19–25% deck-outs. Uncertainty: bot undervalues Shield slightly and does
  not optimize reactive Operations perfectly; direction is robust across configs.

**D. Government Shield stalls and mirror length (high confidence).**
Government mirror averages 31.44 player-turns (15.7 rounds) and 3/16 deck-outs in
current; 29.69 turns (14.8 rounds) and 4/16 deck-outs (25%) in every tier_1 config
tested. No other mirror exceeds 22.94 turns (current Commerce) or 17.88 turns (tier_1
max non-Government). Cause: both sides start with Civic Administration's 3 Shield,
gain ~7.6–10.9 Shield/game (Fortify/Levy/Civic activation), and carry only reactive
attack-triggered attacks/Levy; neither can force 30 damage through the other's Shield
+ Garrison/Curfew blocks before natural draw exhaustion (40-card deck). Shield is
uncapped and persists across turns; `lose_life` bypass exists only in Underworld
(absent in mirror), and no card can destroy set Operations or Shield. The mirror is a
pacing gate failure independent of faction win rate.

**E. First-player edge (high confidence in direction; exact size ±5.5 pts).**
With the accepted skip-first-draw compensation, first-player cross WR is 56.9%
(current, CI 51.4–62.2) and 59.4% (tier_1, CI 53.9–64.6; outside 45–55 hard band);
first-player mirror WR 56.2%/60.0% (CI ±11). First player gets ~0.5–0.6 extra own
turns, spends 1.5–2.9 more mana, deals 1.2–4.2 more damage; seat 0 cross WR is
~47.5–49.4% showing the effect is turn order, not seat. Note all main configs also
share turn-order effects from the aggressive early board/tempo; whether a different
compensation (ER-U2) or less snowball-y ramp reduces it needs a paired rule test.
Uncertainty: the mirror samples are small (n=80; 75–80 mirrors for certification).

**F. Debt is weak in practice because it is small and almost always paid (high
confidence for tier_1; medium for all-tier).**
Measured Debt received per victim per game: tier_1 0.29–0.95 (Commerce only plays
Merchant Guild/Open Ledger Debt sparingly and Commerce is in 4/5 matchups), current
1.6–2.0; payment rate ≈100% (forgiven 0.00–0.01/game; 99–100% of Debt events paid in
full), so Debt is effectively a 1–2 mana tax in a single next turn — ~2–6% of the
victim's total mana spent and never lethal or card-denying. Because the victim
almost always has primary capacity ≥ Debt at Start Phase, unpaid-forgiveness rarely
triggers, but also there is no Debt payoff/carryover. Observational win-rate
conditioning is confounded by Commerce's matchup strength (victims of 2+ Debt in
current are mostly facing 81%-WR Commerce; in tier_1 2+ Debt victims win 44.2% vs
49.5% with zero Debt, CI noise) — do not treat this as causal. Model prices `add_debt`
at 0.9 vs `deal_damage_to_player` 0.7 despite this weak realized effect. Also see
companion analysis: Merchant Guild Brokerage 1→2 did not change wins. Recommendation:
decide Debt's intended value (ER-U3) after bot scores Debt; do not tune Debt by amount
alone.

**G. Token flood potential is real but unmeasured under the current bot (medium
confidence; explicit uncertainty).**
`HeuristicBot._score_effect` has no `create_token` case; `_score_set_operation`
therefore never sets Spare Parts (`ind_card_05`) or Counterattack (`mil_card_05`)
(their only effect is create_token → potential 0). In all main/sensitivity runs,
gameplay `tokens_created` is 0 for Military/Commerce/Government/Underworld and only
1.65/game for current Industry (from Rolling Overtime, `ind_card_08`); tier_1
Industry has 0 gameplay tokens (Rolling Overtime is tier_2). Combined Arms Command's
setup Recruit is not in `tokens_created` (TokenHelper does not emit the event during
setup) but appears as Military units_start t1=1.0 in tier_1. Thus token
strength of Spare Parts/Counterattack/Combined Arms cannot be judged from these
simulations. Risks from static + companion sensitivity: (1) Spare Parts triggers on
any friendly unit destroyed including tokens (tokens emit `unit_destroyed`), so a
dying Foundry Worker can create another and multiple Spare Parts multiply — a
self-replacing loop (companion T-4); (2) a crude temp bot patch in the companion
analysis raised Military from 51.6% to 82.8% and created ~300 tokens/160 games —
if real, Counterattack (two 1/1 Recruits on a 2-mana attacked trap with Formation)
and Combined Arms' free body are overtuned. Resolve bot scoring first (ER-P1), then
re-run token counts/win rates and apply ER-P7 if needed.

**H. Removal and Operation-hate scarcity (high confidence, static + engine).**
Static: tier_1 pools contain **0 Directives** and **0 cards that destroy a permanent**;
tier_1 unit interaction is limited to damage/pin/bounce (Industry Automated Turret
attacked-AoE 1; Military Ambush Volley attacked-AoE 2; Underworld Night Raid bounce
unit; Government Audit discard). **No card in the entire 50-card pool can target a
set Operation**: `EffectExecutor._can_target_card` for scope `any_permanent` matches
only `battlefield` unit-like/infrastructure cards (`effect_executor.gd` lines
833-834), so the `operation_zone` branches inside `_destroy_permanent` and
`_return_to_hand` are unreachable; no card uses scope `opponent_operation`. Yet set
Operations are central to tier_1 attrition: operations resolved per game in tier_1
defaults are Commerce 5.32, Government 4.48, Underworld 4.46, Industry 2.55,
Military 1.88 (largely Street Tax/Merchant Guild/Public Works/Audit/Night Raid/
Fine Print/Liquidation); once set, they cannot be removed except by their own
trigger/attacking into them (e.g., Night Raid/Audit/Ambush Volley are attacked
traps). Consequences: Street Tax stacking (8 copies = up to 16 life/turn + recover),
Public Works + Fortify Shield, Merchant Guild draw/Debt have no counterplay; matches
polarize (e.g., Underworld vs Commerce 9.4% vs 90.6%, Gov vs Underworld 75%→25%
depending on Crime Lord) and Government mirrors stall. Also tier_1 has no Directives
at all, so all proactive non-permanent spells are tier_2+; starter identity rests on
Units/1 Infrastructure/2 Operations + Leader/Doctrine. Uncertainty: adding answers
may require M4 content work; changing `any_permanent` to include operations is a
targeting rule/implementation decision (ER-U6).

**I. Deck-out risk (medium confidence; concentrated).**
All-game deck-out rate is 1.2–2.5% in main configs, within the ≤5% release band, but
strongly concentrated: (1) Government mirror 4/16 (25%) in every tier_1 config and
3/16 current (29.69–31.44 turns); (2) current Commerce mirror 6/16 (37.5%, 22.94
turns) because all-tier draw engines accelerate depletion; (3) Underworld sits at the
edge in tier_1: last-turn deck end mean 5.46 cards with 22.68 draws/game (min 0 in
some games) and 1 of 128 cross-faction losses by empty-deck draw/empty deck (it
usually dies by life loss first), but any slower matchup/deck size reduction (e.g., 30-card starter)
would convert this into mass deck-outs (companion 30-card runs). In tier_1, Commerce
mirror no longer decks out (16.69 turns, 0/16) because premium draw cards are
tier_2/3. Watch the E5/D1 thresholds in §4.2.

**J. Card-cost-model breakdown highlights by faction (static).**
- **Industry:** 5 of 10 cards print capacity gain; total starter model points lowest
  in tier_1 (164.46) with gap -35.54; Overclock priced 3.0 points vs template 0.82;
  Rolling Overtime priced 4.04 points (MV2, allowed 5.0, gap -1.97) despite being
  measured as a 3.32-capacity/game card plus token/process; Assembly Line activation
  model raw 3.60 but clamped to 0.50.
- **Military:** 184.62 tier_1 points (2nd highest) but mid/high WR; model pays
  Formation 3.5/amount (template 0.88) and Ambush 2.5 (template 1.0), so Military
  cards look expensive for their actual board impact; Counterattack's two tokens
  are priced 3.64 points total (MV2, gap -1.36) but the card is never played by the
  current bot (targetless create_token scores zero).
- **Commerce:** 229.82 current points (lowest, gap -38.18) but 81.2% current WR; 7
  draw cards and 5 Debt cards concentrate value in tier_2/3 (MV3-4 enablers) while
  tier_1 has only Merchant Guild's Brokerage and 3 draw cards; Brokerage priced 2.0
  whereas raw template 2.67/ability 0.57.
- **Government:** highest model total in both recipes (272.45/195.50) and smallest
  tier_1 gap (-24.50) yet 32–41% WR; Shield priced 0.6/point (`gain_shield`) and
  Fortify keyword 2.5/amount (template 0.38, ratio 6.51x), Levy 3.0 (template 1.08);
  defense is overpaid relative to measured value because Shield does not generate a
  clock/board.
- **Underworld:** 234.86 current points, 175.01 tier_1 (gap -44.99, worst tier_1
  gap); Exploit priced 2.0 (raw template 2.14, ability 1.18), Hit 2.25 (template
  0.85), self-life-loss priced negative -0.25 only in the general weights (Exploit's
  lose_life is part of its template; template ability 1.18 includes -0.25 penalty),
  so the model under-prices the deck/draw death spiral and over-prices/ignores the
  race. Recovery priced 1.4 with fallback any_unit 1.1x.

---

## 4. Proposed economic and pacing balance framework

Status: **Proposed** (framework IDs `FW-P1`..`FW-P3`; content/rule levers in §5 use
`ER-P#`/`ER-U#`. Bands are provisional until calibrated on two seed banks after the
bot update). The framework is descriptive/measurement-only: it adds no rules and can
be computed from the public event log and `BalanceMetrics` extensions without a
parallel engine.

### 4.1 Telemetry required to run the framework (FW-P1)

Current `BalanceMetrics` exposes aggregate counters and card/ability stats, but not
the curves needed to diagnose the economy. Measured gaps in the committed telemetry:
no per-turn capacity/available/spent/unspent curve, no ramp-source attribution, no
deck-out reason (`player_eliminated` payload is ignored), no shield absorbed count,
no Debt paid/forgiven split, no per-game turn distribution or end-of-game deck/hand
sizes. The spike's temporary runner computed these from the public event log plus
per-action state snapshots (the bot still sees only `PlayerView`); they can be
implemented in `BalanceMetrics`/`BalanceSuite` as additive fields:

| Telemetry group | Fields (per seat, per own turn *t*) | Source events |
| --- | --- | --- |
| Mana curve | capacity at Start Phase, available at start of Development, mana spent in turn (sum of `payment` fields), unspent available at end of own turn | `start_phase_began`, `card_processed`, `resource_capacity_gained`, card/ability/doctrine payment payloads, turn end |
| Ramp attribution | capacity gained by source: `process`, `start_of_turn_trigger` (Overclock/Tariff-type), `card` (Directive/other), `ability` (Retrofit/Halden-type), `doctrine`, `trigger`/operation | `resource_capacity_gained`, `card_processed`, `ability_activated`, `doctrine_activated`, `resolve_operation`/`resolve_trigger` context |
| Flow | hand size start/end, deck size start/end, draws (natural vs effect), cards played/processed/recovered/discarded, tokens created/alive | `card_drawn` (`source`), `unit_deployed`, `card_processed`, `card_recovered`, `tokens_created`, `card_discarded_random` |
| Board & combat | units/power/toughness at start/end of own turn, attackers/blockers, damage to players (combat vs effect vs `lose_life`), damage to units | deploy/destroy events, `attackers_declared`, `combat_damage_to_player`, `effect_damage_to_player`, `life_lost` |
| Durability & inevitability | shield gained/absorbed/final, Debt added to victim/paid/forgiven per collection event, operations set/resolved/failed/consumed, units/Leaders lost, elimination reason and turn | `shield_gained`, `shield_absorbed`, `debt_added`, `debt_collected`, `operation_*`, `player_eliminated` (`reason`), `leader_left_battlefield` |
| Per-card | effect volume (capacity, draws, damage, tokens, shield, debt, removal), played/processed/drawn counts, controller WR vs faction baseline, never-played reason (`bot_unsupported` vs `situational`) | existing card stats + new effect-volume attribution |

### 4.2 Metrics, target bands, and diagnostic thresholds (FW-P2)

Bands combine existing accepted/Proposed targets (P-12, `TESTING.md` §7, release
requirements) with economy/pacing bands this spike proposes. "Target" is the healthy
range; "Hard flag" is a release-blocking investigation threshold. All rates are
reported with Wilson 95% CIs; at small samples a flag triggers investigation rather
than automatic re-tune.

| # | Metric (1v1 unless noted) | Definition | Target (healthy) | Hard flag / diagnostic | Min sample |
| ---: | --- | --- | --- | --- | --- |
| O1 | Faction non-mirror WR | cross-faction wins / decided games per faction | 45–55% | outside 40–60% (release gate); CI excludes 50% at quick size is directional only | 128/faction (g=16); 320/faction (g=40) |
| O2 | Unordered matchup WR | wins / decided games per pair, both seat orders | 40–60% | outside 30–70% | 32/pair (g=16); 100/pair (g=40) |
| O3 | First-player WR (cross) | first-seat wins / decided cross games | 48–55% | outside 45–55% | ≥320 cross games (CI ±5.5) |
| O4 | Mirror first-player WR | same-faction first-seat wins / decided | 48–55% | outside 40–60% | ≥80 mirror games; certify ≥200 |
| O5 | Game length | average player-turns (`turn_number`) and full rounds; report p25/p50/p75/p90 and per-matchup | 10–15 player-turns (5–7.5 rounds) | outside 8–16 player-turns (existing release band); any mirror mean >20 player-turns (10 rounds) or any cross matchup >20 | ≥32 games/matchup |
| O6 | Deck-out rate | games ending `empty_deck_draw`/`empty_deck` / all games | ≤2% | >5% all games; any faction deck-out loss share >8% of its cross games; any mirror >1/16 deck-outs | ≥150 games; mirrors ≥80 |
| O7 | Elimination mix & integrity | `life_zero` share of decided games; draws; errors/unfinished | life-zero ≥95%; 0 draws/errors | life-zero <90%; any error/unfinished | all games |
| E1 | Capacity curve | mean capacity at Start Phase of own turn *t* for *t*=1..8; `RampExcess R_t = cap_t − t` (processing-only baseline = *t*) | non-ramp factions mean `R_t` in [−1, +1] for *t*=3..6; ramp faction mean `R_4` 0–1.5 and `R_5` 1.0–2.0 (observed: current +5.06/+6.39; tier_1 defaults +2.19/+2.99; tier_1 tuneA +0.62/+1.33) | any non-ramp faction mean `R_5` > +1.5; ramp faction mean `R_4` > 3.0 or `R_5` > 4.0 (hard) / > 2.5 (investigation); any game `R_5` > +8 | ≥128 cross seats/faction at g=16 (all present at t4/t5); t6+ is survivor-conditioned |
| E2 | Ramp source mix | share of capacity growth from processing vs non-processing sources | ramp faction: processing still ≥50% of total growth; non-ramp: non-process capacity gain = 0 | any non-ramp faction prints/gains non-process capacity (content audit); ramp faction non-process share >50% and WR >55% -> tighten | all cross seats |
| E3 | Mana utilization | `U = spent / (spent + unspent_end)` over own turns; also zero-spend turn share, spend/own turn, and share of turns ending with ≥4 unspent | U 0.70–0.92; zero-spend turns ≤10%; turns ending with ≥4 unspent ≤10% | U <0.60 (stalled/flooded) or >0.95 (no slack/no choices); zero-spend turns >15%; ≥25% of turns ending with ≥4 unspent (ramp outpacing card flow, as observed for current Industry) | ≥192 cross seats (128/faction at g=16) |
| E4 | Processing rate | cards processed per own turn (and share of own turns with a process) | 0.55–0.90 processed/own turn (observed non-ramp 0.60–0.91; ramp factions may sit lower only if extra processing is used) | <0.40 (Unit supply too low or non-Units crowding hand); non-ramp faction <0.55 signals missed processing | ≥192 seats |
| E5 | Card flow & draw | draws per own turn, effect draws/game, hand at own turn start/end, last-turn deck size | hand start 2–5; effect draws not causing deck-out; last-turn deck end ≥8 | mean last-turn deck <6; any faction deck-out loss >8%; hand start <1 or >6 | ≥192 seats |
| E6 | Board & damage clock | units and total power at start of own turns 3/5/8; damage dealt to players per own turn (combat + effect + `lose_life` if applicable) | units at turn 5: 2–5; damage/own turn ~2.0–4.5 (must reconcile with O5); at least one proactive clock per faction | units at turn 5 <1.5 (board stall) or >6.5 (board clog); damage/own turn <1.5 with turns >16 | ≥128 seats at t=5 |
| D1 | Shield budget | shield gained, absorbed, share of attempted damage absorbed; Government mirror length/deck-outs; final shield | absorbed ≤35% of attempted damage to that player; Government mirror mean ≤20 player-turns, deck-outs ≤1/16 | absorbed >50% of attempted damage; average shield gained >20/game; any mirror >24 turns or deck-out rate >5% | ≥80 Government games; ≥80 mirror games |
| D2 | Debt budget | Debt received per victim per game, paid, forgiven, events, payment rate `paid/(paid+forgiven)`, Debt as share of victim mana spent; Debt-induced win delta | payment rate ≥80%; meaningful volume: mean Debt received ≥1.5/game in matchups containing a Debt source and Debt mana tax ≥4% of victim total mana spent; Debt priced ≈0.4–0.6x damage of same amount | payment rate <60% or forgiven share >25%; mean Debt received <1.0/game or mana tax <2% (as observed tier_1 0.29–0.95/game, ~2–4%) -> reprice/rework; Debt win contribution indistinguishable from zero in ≥200 paired games | ≥200 games with Debt; per Debt-source card sample |
| D3 | Token budget | tokens created/game, alive at end, board units; Spare Parts token-loop test; Counterattack/Combined Arms contribution | no infinite/self-replacing token loop; tokens created ≤6/game average; board units at turn 5 ≤6 | average tokens >8/game; any repeatable deterministic token loop; token cards with bot-unsupported op counted as "never played" | all games; dedicated regression scenario for loop |
| D4 | Removal & Operation answerability | set Operations resolved per game; share of set Operations answered/removable by any card effect; tier_1 answer coverage per permanent class (unit / infrastructure / set Operation) | every set Operation class has ≥1 legal answer in the pool; tier_1 pool has ≥1 answer to set Operations and ≥1 permanent removal answer across the format | zero legal answers to any Operation in the whole pool (current state); zero tier_1 answer to permanent destruction; an Operation with no legal answer resolves in >75% of games in which it is set | content audit + ≥192 seats |
| C1 | Cost-model coherence | rounding gap `points − allowed` per card; keyword price / template ability price ratio; `_effect_scope` fallback coverage; Doctrine activation points clamped | mean abs(gap) ≤1.0; keyword ratio ≤1.5x with documented keyword multiplier; 0 unclamped-fallback ops | mean gap <−1.0 with faction WR inverted vs model total; any keyword ratio >2.0x without documented rationale; any op unscored by bot | full content (50 cards) + 15 keywords + 10 doctrines |
| C2 | Bot/coverage prerequisite | share of closed-vocabulary effect ops scored by `HeuristicBot._score_effect`; ops exercised in gameplay | 100% ops scored and exercised | any op with zero scoring (currently `create_token`, `gain_shield`, `add_debt`, `pin_unit`, `recover_unit`) -> suspend balance conclusions for cards depending on it | static test + sim |

### 4.3 Calibration notes for economy bands

- The `R_t = cap_t − t` baseline uses processing-only capacity growth. A faction that
  misses processing (no Unit in hand) has `R_t < 0`; a draw-heavy faction can have
  `R_t ≈ 0` while processing more units if it draws extra Units. Report both `cap_t`
  and `processed` so a negative R is not misread as "no ramp".
- The ramp faction band should be set **after** the bot fix and one multi-seed sweep.
  Calibration from §3: `current_defaults` R4/R5 = +5.06/+6.39 (hard fail),
  `tier1_40_defaults` +2.19/+2.99 (investigation flag), `tier1_40_crime_tuneA`
  +0.62/+1.33 (inside the proposed ramp band, yet Industry is still 64.1% — the
  outcome gate O1 catches remaining strength from Halden/auras/card efficiency, so
  E1 is a guardrail, not a substitute for O1). Proposed starting envelope: mean R4
  0–1.5, R5 1.0–2.0; investigation flag R5 >2.5; hard flag R4 >3.0 or R5 >4.0.
  Report both `cap_t` and processed counts because a draw-heavy faction can have
  higher processed count with `R_t ≈ 0`.
- Utilization and damage bands are 1v1-calibrated; for 2v2/3v3/FFA recompute per
  player-seat share and use the existing release bands for outcome metrics only.
- Sample sizes: the paired quick screen is g=16 per ordered pairing (400 1v1 games,
  128 cross games/faction, Wilson ±8.6 pts; 80 mirrors, ±11 pts) — enough to detect
  ≥12-point shifts with the same seeds before/after. Certification uses g=40 (1,000
  games; ±5.5 pts/faction) or g=100 (2,500 games; ±3.5 pts/faction), two independent
  seed banks. Never lock content on a single bank or on g<8 screening numbers.

### 4.4 Diagnostic decision tree (what a flag means)

1. **Outcome band fails for one faction** -> check sample CI, then its matchup
   matrix and first-player split; if the faction is above band, check E1–E4/E5 for
   excess ramp/draw/utilization; if below, check D1–D4 (no clock, no answers, Debt
   weak) and E4/E5 (stalled hand/processing).
2. **Ramp flag (E1/E2)** -> identify source attribution (`ramp_capacity_gained` by
   source); if non-processing share exceeds target or capacity refunds make ramp
   mana-neutral, apply a ramp lever (§5) and re-check E1 while keeping O1 in band.
3. **First-player flag (O3/O4)** -> compare first/second own-turn counts, mana spent,
   damage and capacity curves in §3-style telemetry; if second player is behind by
   one own turn in most games, first test second-player compensation variants
   (`ER-U2`) paired on the same seeds before touching faction content.
4. **Deck-out/stall flag (O5/O6/D1)** -> inspect draws vs deck size (E5), shield
   absorbed share (D1), and removal access (D4); apply draw/Shield/Operation-hate
   levers.
5. **Model flag (C1/C2)** -> stop content tuning; fix bot coverage or cost-model
   coherence first, otherwise all card/matrix deltas are measuring the model or bot.

### 4.5 Proposed acceptance profile for economy/pacing (FW-P3)

- **PR smoke (fast):** deterministic scenario probes + 1–2 games per ordered pairing
  (25–50 games) asserting telemetry fields exist and invariants hold; no band claim.
- **Pairing screen:** g=6–8 (150–200 games) only for direction after a change; never
  a release criterion.
- **Quick balance:** g=16 (400 games, one seed bank; run a second bank if any band is
  marginal); requires O1–O7, E1–E6, D1–D4, C1–C2 computed and reported with CIs.
- **Certification:** g=40 (1,000 games) on two independent seed banks (e.g., base
  1000 and base 777000; avoid adjacent seed overlap), then g=100 if a band is within
  2 points of a hard flag. Deterministic re-run must reproduce identical aggregate
  JSON/hash.

---

## 5. Prioritized levers, Proposed vs Unresolved decisions

Ordered by priority: **P0 = measurement validity**, **P1 = existing-content/number
tuning**, **P2 = structural rules/cost-model/pool changes**. All are **Proposed** or
**Unresolved**; none is implemented in the main repository by this spike.

### 5.1 Proposed levers (evidence-backed, existing content/rules)

| ID | Layer | Lever | Predicted effect | Evidence / status |
| --- | --- | --- | --- | --- |
| ER-P1 | Tooling / AI (P0) | Extend `HeuristicBot._score_effect` with `create_token`, `gain_shield`, `add_debt`, `pin_unit`, `recover_unit` scoring + bot tests; add §4.1 economy telemetry to `BalanceMetrics`/`BalanceSuite` | Restores missing plays (Spare Parts, Counterattack, Public Works, Debt/Pin/Recover valuation) and makes D1–D4 measurable | **Proposed, prerequisite.** Current bot has no match arms for five ops; `ind_card_05`/`mil_card_05` operations are never set; Government/Commerce/Underworld conclusions are bot-limited (§3.1, §3.5 G). Do not tune new-mechanic cards before this lands. |
| ER-P2 | Content / number (P1) | Industry ramp: remove `extra_processing` from Assembly Line (`ind_doctrine_1`, companion T-1); then, if still above band, trim Halden's deploy capacity trigger (once per turn or first unit only) and/or reduce Assembly Line's capacity gain/refund; deprioritize Overclock nerfs at tier_1 power | Lowers Industry capacity curve (`R_5`), mana refunds and win rate toward band without deleting ramp identity | **Proposed.** Measured: `extra_processing` removal drops Industry 75.0%→64.1% (-10.9 pts) in main `tier1_40_crime` and 77.1%→60.4% (-18.8 pts) in matched sensitivity `tier1_40_sens`→`tier1_40_tuneA`, and 72.9%→64.6% (-8.3 pts) in current all-tier; removing Halden's capacity trigger drops 77.1%→70.8% (-6.3 pts); removing Overclock capacity changes outcomes 0 pts (identical 150-game outcomes); removing Assembly Line's capacity gain collapses Industry to 27.1% (-50 pts). One lever is not enough: after tuneA Industry is still 60–65% and Military/Commerce/Government need complementary work. |
| ER-P3 | Content / number (P1) | Underworld starter: use The Crime Lord (`und_leader_2`) as Underworld starter Leader (companion SD-U4) and consider Street Tax damage 2 -> 1 if Commerce/Government fall below band | Raises Underworld win rate, cuts self-deck-out/self-life-loss pressure, reduces reliance on Spymaster draw+life trigger | **Proposed; designer sign-off needed** (deviates from `_1/_1` starter default invariant). Measured tier_1: Underworld 28.1%→51.6% (+23.5 pts main; 20.8%→52.1% sensitivity); draws 22.68→14.91, hand t5 7.42→4.52, last-turn deck 5.46→14.16, self-loss 15.74→10.90; cost: Commerce 41.4→32.0, Government 40.6→28.1. |
| ER-P4 | Content / cost model (P1–P2) | Commerce/Debt: either restore some immediate life drain on one Debt source (e.g., Merchant Guild/Brokerage) or make Debt matter more (payment carryover/payoff; see ER-U3), and align `add_debt` model weight with measured value | Closes Commerce's drain/reach gap once Underworld improves; makes Debt a real tempo tax rather than a mostly free 1-mana delay | **Proposed / Unresolved ER-U3.** Measured tier_1 Debt received only 0.29–0.95/game per victim, payment rate ~100%, forgiven ≈0 (effective 1–2 mana tax per game, ~2–4% of victim mana spent); current 1.6–2.0/game. Commerce is 32.0–41.4% tier_1, 81.2% all-tier; companion found Brokerage 1 -> 2 did not change wins. Needs bot Debt scoring (ER-P1) before locking a fix. |
| ER-P5 | Content / number (P1) | Government anti-stall: reduce Civic Administration starting Shield 3 -> 2 (or apply Shield decay at Start Phase; ER-U4), and add at least one proactive tier_1 clock (e.g., repeatable drain/evasion or a tier_1 Directive) | Shortens Government mirrors (currently long/deck-out prone) and gives Government a way to win when the opponent does not attack | **Proposed / Unresolved ER-U4.** Measured: Government mirror 29.69 player-turns with 4/16 deck-outs in every tier_1 config (31.44 turns, 3/16 current) vs 14.2–17.9 turns for other tier_1 mirrors (11.5–22.9 across current mirrors); Government has 7.7–10.9 shield gained / 10.2–13.4 absorbed per game, <1 unit at turn 5, 1.2–3.6 combat damage/game, 32–41% WR. |
| ER-P6 | Content / pool (P1–P2) | Add tier_1 interaction: at least one tier_1 card per faction (or shared starter rule) that can answer a set Operation/infrastructure, and fix `any_permanent` targeting to include `operation_zone` if intended (ER-U6); add tier_1 Directives or expand tier_1 pool | Creates counterplay to stacked Street Tax/Public Works/Merchant Guild; reduces matchup polarization and Government mirror stalls | **Proposed / Unresolved ER-U5/ER-U6.** Static audit: zero cards in the whole 50-card pool can target a set Operation (`any_permanent` matches battlefield only); tier_1 has 0 Directives and 0 permanent destruction; tier_1 Operations resolve 1.9–5.3/game (Commerce 5.32, Govt 4.48, Und 4.46) with no direct answer. |
| ER-P7 | Content / number (P1) | Restrict Spare Parts (`ind_card_05`) to non-token deaths (or once per turn); only after ER-P1, revisit Counterattack/Combined Arms Command token counts (companion T-4/T-5) | Prevents self-replacing token loops and token-flood overperformance; caps board/trigger loops | **Proposed / Unresolved ER-U7.** Bot blind spot hides it today: gameplay `tokens_created` is 0 for Military in all runs (0 tokens from Spare Parts/Counterattack; only current Industry 1.65/game from Rolling Overtime; Combined Arms setup Recruit appears as t1 unit); companion temp-patched bot sensitivity (Military 82.8%, ~300 tokens/160 games) shows high risk. |
| ER-P8 | Cost model / tiers (P2) | Make keyword pricing derived from template effect weights x explicit keyword multiplier, or document per-keyword multipliers; fix `_effect_scope` fallbacks (`create_token`, `recover_unit`), unclamp Doctrine activation points for ranking, recalibrate ramp/draw/static-aura weights; review tier ratios/rounding (U-13) | Aligns model points with measured play strength; makes cost model explainable and avoids inverse ranking (Government highest points, Industry lowest, Industry dominant) | **Proposed.** Static audit §2.2: keyword/template price ratio 1.34x–6.51x (Fortify 6.51x, Overclock 3.68x, Brokerage 3.49x); all Doctrine activation points clamp to 0.50 (raw 2.44–5.67); mean starter gap −38.2 to −59.0 points; model-total vs WR rank correlation −0.30 (current) / −0.50 (tier_1). |
| ER-P9 | Rule / model (P2) | First-player compensation experiment (only if O3/O4 stay outside band after content tuning): paired A/B of current skip-first-draw vs second player extra opening card or one-time capacity/coin (ER-U2) | Reduces first-player edge if it persists after content fixes | **Unresolved ER-U2.** Measured first-player cross WR 56.9% (CI 51.4–62.2) current, 59.4% (53.9–64.6) tier_1 defaults; mirrors 52.5–60.0%; first seat gets 0.5–0.6 extra own turns, 1.5–2.9 more mana spent, 1.2–4.2 more damage; seat 0 cross WR ~47.5–49.4% so effect is turn order. Do not change rules without paired multi-seed test. |
| ER-P10 | Rule (P2) | Ramp economics rule option: make `gain_resource_capacity` add capacity **without** adding available mana (new/investment semantics), or cap non-processing capacity gain per turn; paired test vs current | Removes net-zero/net-positive mana refunds on Rolling Overtime/Assembly Line/Overclock burst; makes ramp a real tempo investment and shrinks Industry's snowball without deleting its identity | **Unresolved ER-U1.** Evidence: no_line_cap probe (removing Assembly Line's 1-capacity refund component while keeping draw+extra processing) collapses Industry 77.1%→27.1% and cap t5 7.92→4.52; Rolling Overtime is net 0 mana for +2 capacity + token + extra processing; Assembly Line activation is net 0 mana for +2 capacity + draw. Rule change to P-01/P-16 effect semantics; requires DECISIONS entry, tests, and sandbox simulation. |
| ER-P11 | Starter format / tier (P1–P2) | Adopt the companion `solo_starter` 40-card tier_1 recipe (8 copies x 5 tier_1, tier_1 cap 40) or expand each faction's tier_1 pool to 10 cards for Standard-legal 40-card starters | Provides a legal, content-symmetric starter environment; the 8x5 recipe avoids 20-card deck-outs and 30-card first-player skew; expanding the pool is the longer-term fix for tier_1 interaction/directives | **Proposed / Unresolved ER-U5** (companion SD-U1/SD-U3). Our tier_1 runs use the in-memory 8x5 override; see §3. |

### 5.2 Unresolved designer decisions from this spike

| ID | Question | Why it matters | Recommended temporary assumption / next step |
| --- | --- | --- | --- |
| ER-U1 | Should capacity gains also add available mana in the same turn (current P-01/effect behavior), or can ramp be made an investment (capacity only / capped gain per turn)? | Current refund semantics make Rolling Overtime/Assembly Line net-free and Overclock immediate mana; this is the mechanical root of Industry's snowball. Changing it is a baseline rule change. | Keep current behavior for now; sandbox-test "capacity only, no immediate available" and "max +2 non-processing capacity/turn" variants against paired seeds before proposing a rule amendment. |
| ER-U2 | If first-player win rate remains outside 45–55% (or mirror outside 40–60%) after content tuning, which compensation is acceptable? (skip-first-draw only today; alternatives: second player extra opening card, one-time +1 capacity/mana, or other) | First-player edge is a fairness/feel issue; skip-draw is accepted baseline P-04 but tunable under U-06. | Keep current skip-first-draw; if flag persists after content fixes, run paired A/B experiments and report to designer. |
| ER-U3 | Should Debt remain a one-turn primary-mana tax with unpaid Debt forgiven, or carry over / convert unpaid Debt to life loss or another payoff? | Debt is uniquely weak vs direct drain and has no payoff card; Commerce loses reach. Changing it alters the Proposed I-48 package. | Keep current forgiveness implementation (implementation choice); with bot Debt scoring added, test carryover/payoff as a Proposed I-48 revision; do not rely on Brokerage amount increases alone. |
| ER-U4 | Is persistent uncapped Shield (Civic Administration start 3, Fortify/Levy stacking, Shield absorbs all damage) the intended Government identity, or should Shield decay/cap or Government get a proactive clock? | Shield stalls mirrors (long games/deck-outs) and overperforms vs drain while Government still lacks a proactive route to win. | Keep I-48 Shield rules; first try Civic Administration start 3 -> 2 and/or a proactive tier_1 Government card/directive; test Shield decay in sandbox as a rule alternative. |
| ER-U5 | Tier_1-only starter construction: adopt `solo_starter` 8x5 (40 cards) vs expand each faction's tier_1 pool to 10 cards (Standard-legal) vs 30-card option? Should tier_1 gain Directives/removal? | Current Standard cannot build tier_1-only 40-card decks; tier_1 pools have 0 Directives and 0 permanent/Operation removal, causing polarization and unreachable answers. | Recommend 40-card `solo_starter` for immediate starters (validated in companion and re-used here); schedule tier_1 pool expansion (new/re-tiered cards) for M4 content pass. |
| ER-U6 | Are set Operations legal targets for "destroy any permanent"/"return to hand" effects? (Today `any_permanent` excludes `operation_zone`, so no card in the pool can answer a set Operation.) | Stacked Street Tax/Public Works/Merchant Guild have no counterplay in any faction, not just tier_1; this drives matchup polarization and Government mirror stalls. | Treat as Implementation snapshot gap: either extend `any_permanent` to include set Operations (and add/retune tier_1/tier_2 interaction) or explicitly document that Operations are not permanents and design dedicated Operation-hate; designer decision needed. |
| ER-U7 | Token fairness: should Spare Parts trigger on token deaths (self-replacing loop) and are Counterattack (2 x 1/1) / Combined Arms Command (free setup Recruit) within band once the bot plays them? | Bot blind spot hides token power today; crude temp-patched bot sensitivity is extreme (Military 82.8%). | Restrict Spare Parts to non-token deaths as a Proposed content safeguard; re-run after ER-P1 before tuning Counterattack/Combined Arms numbers. |
| ER-U8 | Keyword cost policy: hand-tuned per-keyword points (current) vs derive from effect model x explicit keyword multiplier; should cost model distinguish "ramp" value by timing/refund? | Cost model currently cannot explain keyword cards; ramp/draw/static aura weights misprice measured strength (inverted ranking). | Keep current model for snapshot; Proposed refactor starts with deriving keyword prices from templates and adding measured multipliers, then `card_cost.py --apply --check`. |
| ER-U9 | Underworld starter Leader exception (`und_leader_2` The Crime Lord vs default `und_leader_1` Spymaster) and Street Tax drain 2 -> 1 | Underworld is far below band with Spymaster under current bot; Crime Lord raises it but taxes Commerce/Government (companion §3.2–3.4). | Recommend allowing `und_leader_2` for starter and pairing with Commerce/Government compensation (ER-P4/ER-P5) and bot update. |
| ER-U10 | Tier ratio / rounding gap policy (U-13): are large negative rounding gaps acceptable, and should tier ratios/caps change? | 40-card starters leave 38–59 model points unused; low-cost efficient cards (e.g., Street Peddler, Cutpurse, Formation Drummer) vs over-costed high-gap cards distort model vs play strength. | Keep current tier ratios/caps (1.0/1.2/1.4/1.6, 20/12/8/1) until a full model recalibration; revisit with measured multipliers once ER-P8 lands. |

---

## 6. Exact commands, seeds, sample sizes, and artifacts

### 6.1 Environment and read-only checks (run from the worktree)

```powershell
$wt = 'C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_economy'
$py = 'C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe'
$env:GODOT_BIN = 'C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe'
& $env:GODOT_BIN --headless --path $wt --import
& $py tools/card_cost.py --check
& $py tools/validate_content.py --fixtures
```

Results: import OK; `card_cost.py --check` passed (50 cards, 10 Leaders, 10
Doctrines match model `Iron Charter deterministic card cost model v1`);
`validate_content.py --fixtures` passed (1 generation, 5 factions, 10 Leaders, 10
Doctrines, 15 keywords, 4 tiers, 2 tokens, 50 cards, 1 format, 5 decks, 10 valid +
10 expected-invalid fixtures).

Sanity check of the committed report runner on the same snapshot:

```powershell
& $py tools/balance_report.py --profile quick --formats 1v1 --seed 20261227 `
  --skip-scenario --out-dir C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\br_quick_1v1
```

25-game 1v1 faction matrix: Commerce 9-1, Industry 7-3, Military 5-5, Government
3-7, Underworld 1-9; first player 15/25 (mirrors 5/5 first player); average 14.56
player-turns, 134.08 actions; 0 errors. This is the same 25-game quick snapshot
direction reported in `docs/playtest-guide.md` §5 and confirms the worktree behaves
like the published baseline. It is a smoke check only (n=25). (The report's
`factions` counts include mirror games for that 25-game sample; the spike runs below
separate cross-faction and mirror games explicitly.)

### 6.2 Temporary spike scripts (all outside the main repository)

- `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_economy\tools\_spike_econ.gd`
  — temp-only Godot runner in the detached worktree (not committed, no existing
  file edited). It uses `ContentDB.load_content("gen-01")`, `MatchSetup.build_match_config`,
  `GameEngine`, `LegalActions.list_legal_actions`, `HeuristicBot.choose_action` over
  `PlayerView`, checks the same invariants as `BatchRunner._invariants_hold` after
  every action, and records per-turn economy telemetry plus `BalanceMetrics` counters.
  Supports `--worker_index/--worker_count` deterministic pairing sharding and
  in-memory config overrides (tier_1 40-card format override: deck size 40, max
  copies 8, tier_1 shared cap 40; Leader/Doctrine overrides; effect-op removals for
  sensitivity probes). No content/rule/bot file in the worktree or main repo was
  modified.
- `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\static_audit.py`,
  `access_table.py`, `waste_audit.py`, `show_static.py`, `show_static2.py` —
  read-only cost-model/access extracts importing `tools/card_cost.py`
  (`card_breakdown`, `effects_points`, `ability_points`, `expand_keyword`). Outputs
  `ic_spike\static_audit.json`.
- `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\run_spike_all.py` —
  launches deterministic Godot worker processes (same worktree, stdout/stderr to
  per-worker logs), merges per-config JSON.
- `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\configs_v2.json` (9 main +
  first-wave sensitivity configs) and `configs_extra.json` (4 matched sensitivity
  baselines/probes, including the leader-effect removal probe after leader support
  was added to the temp runner) — the exact config lists below;
  `configs_main.json` is an earlier superseded config list.
- `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\analyze_runs.py` and
  `print_tables.py` — aggregate merged records into `summaries.json` and tables.
- Run artifacts: `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\runs\<config>\{config.json,worker_*.json,worker_*.log,merged.json}`.

### 6.3 Exact simulation command pattern

```powershell
# one config (deterministic worker shard e.g. 0 of 5); run in parallel per worker
& $env:GODOT_BIN --headless --path C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_economy `
  --script res://tools/_spike_econ.gd -- `
  --config C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\runs\<config>\config.json `
  --out C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\runs\<config>\worker_0.json `
  --worker_index 0 --worker_count 5

# orchestrator used for the reported runs (5 workers per config, 10 concurrent processes)
& $py C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\run_spike_all.py `
  C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\configs_v2.json 5 10
& $py C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\run_spike_all.py `
  C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\configs_extra.json 5 10

# aggregation
& $py C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\analyze_runs.py <config names...>
& $py C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\print_tables.py outcome <config names...>
& $py C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike\print_tables.py econ <config names...>
```

### 6.4 Seeds, scheduling, and sample sizes

Schedule per config: 5 factions -> 20 ordered cross-faction pairings `(a,b), a != b`
in the order `industry, military, commerce, government, underworld` (nested `a` then
`b`), plus 5 same-faction mirrors `(a,a)` (mirror index 20..24) = **25 ordered
pairings**. For game `g = 0..games-1` within pairing `p`: `seed = base_seed + p*games + g`,
seat 0 = `a`, seat 1 = `b`, `first_player_seat = g % 2` (alternating; across the two
ordered directions of an unordered pair both factions occupy both seats). Bot =
`heuristic`, `max_actions = 1500`, invariants checked after every action.

| Config | Mode / recipe | Overrides (in-memory only) | games/pairing | Seed base | Games (cross + mirrors) |
| --- | --- | --- | ---: | ---: | ---: |
| `current_defaults` | Current starters: 4 copies x 10 all-tier cards + `_1` Leader/Doctrine | none | 16 | 1000 | 400 (320 + 80) |
| `tier1_40_defaults` | tier_1 40: 8 copies x 5 tier_1 cards + `_1` Leader/Doctrine; in-memory format: size 40, max copies 8, tier_1 cap 40 | none | 16 | 1000 | 400 (320 + 80) |
| `tier1_40_crime` | tier_1 40 | Underworld Leader = `und_leader_2` (The Crime Lord) | 16 | 1000 | 400 (320 + 80) |
| `tier1_40_crime_tuneA` | tier_1 40 | Underworld Leader = `und_leader_2`; remove `extra_processing` from `ind_doctrine_1` activation | 16 | 1000 | 400 (320 + 80) |
| `tier1_40_crime_no_overclock` | tier_1 40 | Underworld Leader = `und_leader_2`; remove `gain_resource_capacity` effect from all `overclock` keyword templates | 6 | 1000 | 150 (120 + 30) |
| `tier1_40_crime_no_halden_cap` | tier_1 40 | Underworld Leader = `und_leader_2`; remove `gain_resource_capacity` from `ind_leader_1` ability index 1 (Full Shift); runner supports leader removals as well as cards | 6 | 1000 | 150 (120 + 30) |
| `tier1_40_crime_no_line_cap` | tier_1 40 | Underworld Leader = `und_leader_2`; remove `gain_resource_capacity` from `ind_doctrine_1` activation (keeps draw + extra processing) | 6 | 1000 | 150 (120 + 30) |
| `tier1_40_tuneA` | tier_1 40 | remove `extra_processing` from `ind_doctrine_1` activation (default `_1` Leaders) | 6 | 1000 | 150 (120 + 30) |
| `current_tuneA` | Current starters | remove `extra_processing` from `ind_doctrine_1` activation | 6 | 1000 | 150 (120 + 30) |
| `tier1_40_crime_sens` | tier_1 40 | Underworld Leader = `und_leader_2`; no removals (matched baseline for the three `crime_no_*` probes on the g=6 seed schedule) | 6 | 1000 | 150 (120 + 30) |
| `tier1_40_sens` | tier_1 40 | default `_1` Leaders; no removals (matched baseline for `tier1_40_tuneA`) | 6 | 1000 | 150 (120 + 30) |
| `current_sens` | Current starters | default `_1` Leaders; no removals (matched baseline for `current_tuneA`) | 6 | 1000 | 150 (120 + 30) |

Total reported: **4 x 400 + 9 x 150 = 2,950 deterministic matches** (main suite
2,350 via `configs_v2.json`, matched sensitivity baselines/probes 600 via
`configs_extra.json`), single seed bank 1000 (same seeds reused across configs for
paired comparison; sensitivity configs at 6 games/pairing share seeds with each other
but not with the 16-game main configs because `seed = 1000 + p*games + g`). At `games = 16`,
each faction has 4 opponents x 2 seat orders x 16 = **128 cross-faction games**
(Wilson 95% half-width ~±8.6 pts at 50%) and 16 mirror games; first-player cross
estimate uses 320 games (±5.5 pts); each unordered matchup has 32 games. At
`games = 6`, each faction has 48 cross games (±14 pts) and each unordered matchup
12 games — **sensitivity screen only, direction not verdict** (§3.4). Every
completed run is deterministic and reproducible from the config + worker shards
above; all runs reported 0 errors / 0 unfinished / 0 draws unless stated.
