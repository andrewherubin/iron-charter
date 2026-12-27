# Starter Deck Balance Analysis (Gen-1 Alpha)

Status: **Analysis snapshot + Proposed package.** This document records the
current starter decks, objective cost-model statistics, deterministic simulation
evidence, likely imbalances, a Proposed starter-deck package and tuning changes,
and Proposed measurable balance targets for the designer's 2026-12-27 brief:
each faction has a starter deck with **1 Leader + 1 Doctrine and only `tier_1`
cards**, and the five starters must be balanced against each other.

Implementation status note (current branch): `solo_starter` format and tier_1-only
8x5 starter decks (plus 4x10 Standard presets) are now implemented provisionally
(`DECISIONS.md` I-50; Underworld uses The Crime Lord `und_leader_2` as the
Proposed SD-U4 exception). Spare Parts T-4 is implemented via the
`destroyed_nontoken` trigger condition (`DECISIONS.md` I-49 and
`GAME_RULES.md` §10.5a). SD-U1/SD-U4 and other tuning decisions remain
Unresolved; this document remains the pre-implementation analysis snapshot for
the measurements below. (Costs in the tables are pre-I-56 single-pip model
snapshots; the cost model now uses intensified colored pips, I-56.)

Snapshot: Gen-1 content and engine at commit `2b32583` (`feat/core-mechanics-depth`,
"Add core mechanics depth and solo progression design", 2026-12-27; not merged to
`main` at the time of writing). Content was treated as read-only; no source,
content, schema, test, or tool file was modified for this analysis. The only
repository file created is this document. All simulations and temporary scripts
ran under `C:\Users\Andrew\AppData\Local\Temp\opencode` (see §8). The model
statistics below were refreshed against the committed `tools/card_cost.py`; the
simulation sandbox was copied from the pre-commit working tree, which differs
from `2b32583` only in non-behavioral-for-these-runs pin-cleanup and
empty-player token-creation ordering fixes (no tier_1 content or AI differences).

## 0. Classification key

Labels follow `DECISIONS.md` §0 and `docs/singleplayer-progression-design.md` §0:

| Label | Meaning in this document |
| --- | --- |
| **Established / Accepted** | Fixed by the handoff, accepted rules, or designer directives (e.g., 40-card deck size, `tier_1` shared cap 20 in Standard, P-12/P-16). |
| **Designer brief** | The 2026-12-27 request for tier_1-only starter decks balanced against each other (D1/D5 in the solo design brief). |
| **Proposed** | Concrete recommendation from this analysis. Safe to implement behind data/format/config where practical, but stays Proposed until the designer accepts it and post-tuning simulations pass. |
| **Unresolved** | Open question needing a designer decision (local IDs `SD-U1..SD-U8` until assigned DECISIONS U-items). |
| **Implementation choice / snapshot** | Technical detail or uncommitted/companion-design detail observed in the snapshot; not a designer decision. |

> Important snapshot caveat: the commit above lands the **Proposed** core-mechanics
> package (tokens, Shield, Debt, Pin, Graveyard recovery; `DECISIONS.md` I-48) and
> the **Proposed** solo/starter design (`docs/singleplayer-progression-design.md`,
> P-17/U-14). Those mechanics are implemented and documented in `GAME_RULES.md`
> §10.6 as Proposed pending designer confirmation. If the designer rejects or
> reworks any of those mechanics, the starter conclusions below must be re-run.

---

## 1. Current state (snapshot facts)

### 1.1 Current starter decks

All five current starters (`data/decks/<faction>_starter.json`) are **40-card
Standard-legal decks containing 4 copies of each of the faction's 10 cards**
(20 `tier_1` + 12 `tier_2` + 8 `tier_3`), plus the `_leader_1` Leader and
`_doctrine_1` Doctrine. They are **not** tier_1-only.

| Faction (deck name) | Leader | Doctrine | Card IDs (all x4) | Size | Tier split (t1/t2/t3) | Types (U/I/O/D) | MV curve (1/2/3/4/5) | Model points | Keywords |
| --- | --- | --- | --- | ---: | --- | --- | --- | ---: | --- |
| industry (Forge Starter) | Foreman Halden (`ind_leader_1`) | Assembly Line (`ind_doctrine_1`) | `ind_card_01` ... `ind_card_10` | 40 | 20/12/8 | 16/8/8/8 | 8/12/12/4/4 | 246.97 (avg 6.174) | overclock1 x8, retrofit1 x8, salvage1 x4, overclock2 x4 |
| military (Vanguard Starter) | Marshal Vance (`mil_leader_1`) | Combined Arms Command (`mil_doctrine_1`) | `mil_card_01` ... `mil_card_10` | 40 | 20/12/8 | 16/8/8/8 | 0/28/4/8/0 | 238.06 (avg 5.952) | formation1 x12, barrage1 x8 |
| commerce (Ledger Starter) | Chief Factor Marlow (`com_leader_1`) | Open Ledger (`com_doctrine_1`) | `com_card_01` ... `com_card_10` | 40 | 20/12/8 | 16/8/8/8 | 4/24/8/4/0 | 229.82 (avg 5.745) | dividend1 x12, brokerage1 x8, tariff1 x4, brokerage2 x4 |
| government (Charter Starter) | High Magistrate (`gov_leader_1`) | Civic Administration (`gov_doctrine_1`) | `gov_card_01` ... `gov_card_10` | 40 | 20/12/8 | 16/8/8/8 | 4/16/12/4/4 | 272.45 (avg 6.812) | levy1 x12, garrison1 x8, fortify1 x12, levy2 x4 |
| underworld (Shadow Starter) | The Spymaster (`und_leader_1`) | Black Market (`und_doctrine_1`) | `und_card_01` ... `und_card_10` | 40 | 20/12/8 | 16/8/8/8 | 0/28/4/8/0 | 234.86 (avg 5.872) | poison1 x8, exploit1 x8, exploit2 x4, hit1 x4, hit2 x4 |

Model points use the current `data/sim/card-cost-model.json` (`points_per_mana`
2.5, `card_base_points` 1.0, power/toughness 1.0 each, tier ratios 1.0/1.2/1.4/1.6)
and match `python tools/card_cost.py --check`.

### 1.2 Exact current starter contents (all 50 cards, 4 copies each)

Cost notation: `Ng` = N generic, `1 I/M/C/G/U` = one Industry/Military/Commerce/
Government/Underworld pip. `Points` are card-cost-model points; `Pts/MV` is
points per printed mana value. Keywords are shown as `<id><amount>`; abilities as
`kind:name(trigger)`.

| Faction | Card ID | Name | Tier | Type | Copies | Cost | MV | Points | Pts/MV | Keywords & abilities |
| --- | --- | --- | --- | --- | ---: | --- | ---: | ---: | ---: | --- |
| industry | `ind_card_01` | Foundry Apprentice | tier_1 | unit | 4 | 2g+1 I | 3 | 7.00 | 2.33 | overclock1 |
| industry | `ind_card_02` | Assembly Worker | tier_1 | unit | 4 | 2g+1 I | 3 | 6.65 | 2.22 | static:Assembly Line |
| industry | `ind_card_03` | Fabrication Yard | tier_1 | infrastructure | 4 | 1g+1 I | 2 | 3.00 | 1.50 | retrofit1 |
| industry | `ind_card_04` | Automated Turret | tier_1 | operation | 4 | 1 I | 1 | 2.00 | 2.00 | triggered:Sentry Guns(attacked) |
| industry | `ind_card_05` | Spare Parts | tier_1 | operation | 4 | 1 I | 1 | 1.91 | 1.91 | triggered:Salvage Line(unit_destroyed) |
| industry | `ind_card_06` | Smelter Automaton | tier_2 | unit | 4 | 3g+1 I | 4 | 9.50 | 2.38 | salvage1 |
| industry | `ind_card_07` | Power Foundry | tier_2 | infrastructure | 4 | 2g+1 I | 3 | 7.00 | 2.33 | overclock2 |
| industry | `ind_card_08` | Rolling Overtime | tier_2 | directive | 4 | 1g+1 I | 2 | 4.04 | 2.02 | activated:Work the Overtime |
| industry | `ind_card_09` | Siege Engine | tier_3 | unit | 4 | 4g+1 I | 5 | 15.74 | 3.15 | overclock1, retrofit1, triggered:Siege Barrage(attack_declared) |
| industry | `ind_card_10` | Mass Production | tier_3 | directive | 4 | 1g+1 I | 2 | 4.91 | 2.45 | activated:Mass Refit |
| military | `mil_card_01` | Vanguard Scout | tier_1 | unit | 4 | 1g+1 M | 2 | 4.44 | 2.22 | triggered:Vanguard Lead(attack_declared) |
| military | `mil_card_02` | Formation Drummer | tier_1 | unit | 4 | 2g+1 M | 3 | 7.50 | 2.50 | formation1 |
| military | `mil_card_03` | Forward Command Post | tier_1 | infrastructure | 4 | 1g+1 M | 2 | 4.50 | 2.25 | formation1 |
| military | `mil_card_04` | Ambush Volley | tier_1 | operation | 4 | 1g+1 M | 2 | 3.00 | 1.50 | triggered:Crossfire(attacked) |
| military | `mil_card_05` | Counterattack | tier_1 | operation | 4 | 1g+1 M | 2 | 3.64 | 1.82 | triggered:Answer the Horn(attacked) |
| military | `mil_card_06` | Assault Sergeant | tier_2 | unit | 4 | 3g+1 M | 4 | 10.50 | 2.62 | formation1 |
| military | `mil_card_07` | Mortar Battery | tier_2 | infrastructure | 4 | 1g+1 M | 2 | 4.00 | 2.00 | barrage1 |
| military | `mil_card_08` | Tactical Strike | tier_2 | directive | 4 | 1g+1 M | 2 | 3.30 | 1.65 | activated:Focused Fire |
| military | `mil_card_09` | Siege Breaker | tier_3 | unit | 4 | 3g+1 M | 4 | 13.00 | 3.25 | barrage1 |
| military | `mil_card_10` | Coordinated Push | tier_3 | directive | 4 | 1g+1 M | 2 | 5.64 | 2.82 | activated:Sound the Charge |
| commerce | `com_card_01` | Street Peddler | tier_1 | unit | 4 | 1g+1 C | 2 | 5.00 | 2.50 | dividend1 |
| commerce | `com_card_02` | Factor | tier_1 | unit | 4 | 2g+1 C | 3 | 7.00 | 2.33 | dividend1 |
| commerce | `com_card_03` | Merchant Guild | tier_1 | infrastructure | 4 | 1g+1 C | 2 | 3.00 | 1.50 | brokerage1 |
| commerce | `com_card_04` | Fine Print | tier_1 | operation | 4 | 1g+1 C | 2 | 3.94 | 1.97 | triggered:Hidden Clause(attacked) |
| commerce | `com_card_05` | Liquidation | tier_1 | operation | 4 | 1 C | 1 | 2.33 | 2.33 | triggered:Sell the Assets(unit_destroyed) |
| commerce | `com_card_06` | Contract Enforcer | tier_2 | unit | 4 | 2g+1 C | 3 | 7.74 | 2.58 | dividend1, triggered:Broker's Leverage(attack_declared) |
| commerce | `com_card_07` | Investment Fund | tier_2 | infrastructure | 4 | 1g+1 C | 2 | 5.50 | 2.75 | tariff1, brokerage1 |
| commerce | `com_card_08` | Hostile Takeover | tier_2 | directive | 4 | 1g+1 C | 2 | 4.42 | 2.21 | activated:Leverage the Deal |
| commerce | `com_card_09` | Commission Agent | tier_3 | unit | 4 | 3g+1 C | 4 | 13.00 | 3.25 | brokerage2 |
| commerce | `com_card_10` | Leveraged Buyout | tier_3 | directive | 4 | 1g+1 C | 2 | 5.52 | 2.76 | activated:Assume Control |
| government | `gov_card_01` | Tax Collector | tier_1 | unit | 4 | 2g+1 G | 3 | 7.00 | 2.33 | levy1 |
| government | `gov_card_02` | Clerk of Edicts | tier_1 | unit | 4 | 2g+1 G | 3 | 7.50 | 2.50 | garrison1 |
| government | `gov_card_03` | Public Works | tier_1 | infrastructure | 4 | 1g+1 G | 2 | 3.50 | 1.75 | fortify1 |
| government | `gov_card_04` | Curfew | tier_1 | operation | 4 | 1 G | 1 | 2.24 | 2.24 | triggered:Lock the Gates(attacked) |
| government | `gov_card_05` | Audit | tier_1 | operation | 4 | 1g+1 G | 2 | 4.20 | 2.10 | triggered:Review the Books(attacked) |
| government | `gov_card_06` | Magistrate | tier_2 | unit | 4 | 3g+1 G | 4 | 11.50 | 2.88 | levy1, garrison1 |
| government | `gov_card_07` | Tax Office | tier_2 | infrastructure | 4 | 2g+1 G | 3 | 6.50 | 2.17 | fortify1, levy1 |
| government | `gov_card_08` | Regulatory Writ | tier_2 | directive | 4 | 1g+1 G | 2 | 3.67 | 1.83 | activated:Enforce the Writ |
| government | `gov_card_09` | High Bailiff | tier_3 | unit | 4 | 4g+1 G | 5 | 16.50 | 3.30 | levy2, fortify1 |
| government | `gov_card_10` | State of Emergency | tier_3 | directive | 4 | 1g+1 G | 2 | 5.51 | 2.75 | activated:Declare Emergency |
| underworld | `und_card_01` | Cutpurse | tier_1 | unit | 4 | 1g+1 U | 2 | 5.00 | 2.50 | poison1 |
| underworld | `und_card_02` | Gutter Guide | tier_1 | unit | 4 | 2g+1 U | 3 | 7.00 | 2.33 | exploit1 |
| underworld | `und_card_03` | Smuggler's Den | tier_1 | infrastructure | 4 | 1g+1 U | 2 | 3.00 | 1.50 | exploit1 |
| underworld | `und_card_04` | Night Raid | tier_1 | operation | 4 | 1g+1 U | 2 | 3.08 | 1.54 | triggered:Fade into the Dark(attacked) |
| underworld | `und_card_05` | Street Tax | tier_1 | operation | 4 | 1g+1 U | 2 | 3.80 | 1.90 | triggered:Shake Down the Block(turn_started) |
| underworld | `und_card_06` | Black Market Dealer | tier_2 | unit | 4 | 3g+1 U | 4 | 11.00 | 2.75 | exploit2 |
| underworld | `und_card_07` | Informant Ring | tier_2 | infrastructure | 4 | 1g+1 U | 2 | 3.25 | 1.62 | hit1 |
| underworld | `und_card_08` | Shakedown | tier_2 | directive | 4 | 1g+1 U | 2 | 5.17 | 2.58 | activated:Show the Blade |
| underworld | `und_card_09` | Assassin | tier_3 | unit | 4 | 3g+1 U | 4 | 12.50 | 3.12 | hit2, poison1 |
| underworld | `und_card_10` | Extortion | tier_3 | directive | 4 | 1g+1 U | 2 | 4.92 | 2.46 | activated:Pay for Protection |

### 1.3 Deckbuilding constraints and the structural problem

- **Standard format (`data/formats/standard.json`, Established/Accepted P-03 + P-16):**
  40 cards, max 4 copies per card, shared tier copy limits `tier_1` 20 /
  `tier_2` 12 / `tier_3` 8 / `leader` 1, tier mana-worth ratios 1.0 / 1.2 / 1.4 /
  1.6 (tier names/caps/ratios remain provisional, U-13). Starting life 30,
  opening hand 5, no mulligan, first player skips first draw.
- **Each faction has exactly five `tier_1` cards** (`*_card_01`..`*_card_05`):
  2 Units, 1 Infrastructure, 2 Operations, 0 Directives. All five `tier_1` cards
  are identical in type mix and tier across factions.
- **A tier_1-only deck cannot be Standard-legal today.** Five `tier_1` cards at
  the Standard per-card max of 4 give only **20 cards**, which is also exactly the
  Standard `tier_1` shared cap. Standard requires 40 cards. Therefore the
  designer's brief requires either (a) a separate Starter format with its own
  deck size/copy rules (the companion `solo_starter` proposal: 40 cards, 8 copies
  of each of the 5 `tier_1` cards, `tier_1` cap 40), (b) a Standard rules change
  or expansion of the `tier_1` pool (10 `tier_1` cards per faction for a 4x10
  Standard deck, or a raised cap), or (c) a 20-card starter exception. This is
  **Unresolved (SD-U1)**; see §5.

### 1.4 Current starter deck empirical baseline (for comparison)

The current 40-card all-tier starters with their `_1` Leaders/Doctrines were run
through the same round robin as the tier_1-only experiments (§3): Industry
dominates (81.3%), Commerce is second (76.6%), Military/Government are near even
(43.8%/39.1%), and Underworld collapses (9.4%). The existing starter lists are
therefore **not** balanced today either; the tier_1-only rule is an opportunity
to rebuild them, not a preservation of a balanced baseline.

---

## 2. Objective model statistics

### 2.1 Tier-1 card pool (all cards legal in a tier_1-only starter)

Model points = `card_breakdown` total from `tools/card_cost.py`:
base 1.0 + power + toughness + keyword points + raw ability points.
`Rounding gap` = model points minus `2.5 x tier_ratio x mana_value` (tier_1 ratio
is 1.0); negative gap means the card gets fewer points than its mana bucket
allows, i.e., the ceil() pricing is wasting value.

| Faction | Card ID | Name | Type | Cost | MV | Points (base/stats/kw/ab) | Pts/MV | Rounding gap | Keywords / abilities | Rules text |
| --- | --- | --- | --- | --- | ---: | --- | ---: | ---: | --- | --- |
| industry | `ind_card_01` | Foundry Apprentice | unit | 2g + 1 I | 3 | 7.00 (1.00/3.00/3.00/0.00) | 2.33 | -0.50 | overclock1 | Overclock 1 (start of turn: +1 Industry capacity) |
| industry | `ind_card_02` | Assembly Worker | unit | 2g + 1 I | 3 | 6.65 (1.00/4.00/0.00/1.65) | 2.22 | -0.85 | static | Other friendly units get +0/+1 |
| industry | `ind_card_03` | Fabrication Yard | infrastructure | 1g + 1 I | 2 | 3.00 (1.00/0.00/2.00/0.00) | 1.50 | -2.00 | retrofit1 | Retrofit 1 (pay 1 Industry once/turn: friendly unit +1/+1 permanently) |
| industry | `ind_card_04` | Automated Turret | operation | 1 I | 1 | 2.00 (1.00/0.00/0.00/1.00) | 2.00 | -0.50 | triggered attacked | When attacked, deal 1 damage to each opposing unit |
| industry | `ind_card_05` | Spare Parts | operation | 1 I | 1 | 1.91 (1.00/0.00/0.00/0.91) | 1.91 | -0.59 | triggered unit_destroyed | When one of your units is destroyed, create a 1/1 Foundry Worker token |
| military | `mil_card_01` | Vanguard Scout | unit | 1g + 1 M | 2 | 4.44 (1.00/3.00/0.00/0.44) | 2.22 | -0.56 | triggered attack_declared | Whenever you attack, friendly units get +1 power until end of turn |
| military | `mil_card_02` | Formation Drummer | unit | 2g + 1 M | 3 | 7.50 (1.00/3.00/3.50/0.00) | 2.50 | +0.00 | formation1 | Formation 1 (whenever you attack, friendly units get +1/+1 until end of turn) |
| military | `mil_card_03` | Forward Command Post | infrastructure | 1g + 1 M | 2 | 4.50 (1.00/0.00/3.50/0.00) | 2.25 | -0.50 | formation1 | Formation 1 |
| military | `mil_card_04` | Ambush Volley | operation | 1g + 1 M | 2 | 3.00 (1.00/0.00/0.00/2.00) | 1.50 | -2.00 | triggered attacked | When attacked, deal 2 damage to each opposing unit |
| military | `mil_card_05` | Counterattack | operation | 1g + 1 M | 2 | 3.64 (1.00/0.00/0.00/2.64) | 1.82 | -1.36 | triggered attacked | When attacked, create two 1/1 Recruit tokens |
| commerce | `com_card_01` | Street Peddler | unit | 1g + 1 C | 2 | 5.00 (1.00/3.00/1.00/0.00) | 2.50 | +0.00 | dividend1 | Dividend 1 (whenever you deploy a unit, each opponent loses 1 life) |
| commerce | `com_card_02` | Factor | unit | 2g + 1 C | 3 | 7.00 (1.00/5.00/1.00/0.00) | 2.33 | -0.50 | dividend1 | Dividend 1 |
| commerce | `com_card_03` | Merchant Guild | infrastructure | 1g + 1 C | 2 | 3.00 (1.00/0.00/2.00/0.00) | 1.50 | -2.00 | brokerage1 | Brokerage 1 (pay 1 Commerce once/turn: draw a card, each opponent gains 1 Debt) |
| commerce | `com_card_04` | Fine Print | operation | 1g + 1 C | 2 | 3.94 (1.00/0.00/0.00/2.94) | 1.97 | -1.06 | triggered attacked | When attacked, draw a card, each opponent loses 2 life, you gain 1 life |
| commerce | `com_card_05` | Liquidation | operation | 1 C | 1 | 2.33 (1.00/0.00/0.00/1.33) | 2.33 | -0.17 | triggered unit_destroyed | When one of your units is destroyed, draw a card and each opponent loses 1 life |
| government | `gov_card_01` | Tax Collector | unit | 2g + 1 G | 3 | 7.00 (1.00/3.00/3.00/0.00) | 2.33 | -0.50 | levy1 | Levy 1 (when attacked, each opponent loses 1 life, you gain 1 Shield) |
| government | `gov_card_02` | Clerk of Edicts | unit | 2g + 1 G | 3 | 7.50 (1.00/4.00/2.50/0.00) | 2.50 | +0.00 | garrison1 | Garrison 1 (when attacked, friendly units get +1/+1 until end of turn) |
| government | `gov_card_03` | Public Works | infrastructure | 1g + 1 G | 2 | 3.50 (1.00/0.00/2.50/0.00) | 1.75 | -1.50 | fortify1 | Fortify 1 (whenever you deploy an infrastructure, gain 1 Shield) |
| government | `gov_card_04` | Curfew | operation | 1 G | 1 | 2.24 (1.00/0.00/0.00/1.24) | 2.24 | -0.26 | triggered attacked | When attacked, friendly units get +1/+2 until end of turn |
| government | `gov_card_05` | Audit | operation | 1g + 1 G | 2 | 4.20 (1.00/0.00/0.00/3.20) | 2.10 | -0.80 | triggered attacked | When attacked, each opponent discards a card at random and loses 1 life |
| underworld | `und_card_01` | Cutpurse | unit | 1g + 1 U | 2 | 5.00 (1.00/3.00/1.00/0.00) | 2.50 | +0.00 | poison1 | Poison 1 (whenever you attack, each opponent loses 1 life) |
| underworld | `und_card_02` | Gutter Guide | unit | 2g + 1 U | 3 | 7.00 (1.00/4.00/2.00/0.00) | 2.33 | -0.50 | exploit1 | Exploit 1 (lose 1 life once/turn: draw 1, each opponent loses 1 life) |
| underworld | `und_card_03` | Smuggler's Den | infrastructure | 1g + 1 U | 2 | 3.00 (1.00/0.00/2.00/0.00) | 1.50 | -2.00 | exploit1 | Exploit 1 |
| underworld | `und_card_04` | Night Raid | operation | 1g + 1 U | 2 | 3.08 (1.00/0.00/0.00/2.08) | 1.54 | -1.92 | triggered attacked | When attacked, return an opposing unit to its owner's hand |
| underworld | `und_card_05` | Street Tax | operation | 1g + 1 U | 2 | 3.80 (1.00/0.00/0.00/2.80) | 1.90 | -1.20 | triggered turn_started | At start of your turn, each opponent loses 2 life and recover the top Unit card from your Graveyard |

### 2.2 Tier-1 pool totals and curves by deck size

Uniform copy recipes: 20 cards = 4 copies x 5 cards; 30 cards = 6 copies x 5
cards; 40 cards = 8 copies x 5 cards. All models are for the 40-card (8-copy)
recipe used by the Proposed package; 30-card/20-card values scale linearly.

| Faction | 40-card model points (avg/card) | 30-card model points | 20-card model points | Types U/I/O/D (40 cards) | MV curve 1/2/3 (40 cards) | Keywords (40 cards) | Non-keyword abilities (40 cards) |
| --- | ---: | ---: | ---: | --- | --- | --- | --- |
| industry | 164.46 (4.112) | 123.35 | 82.23 | 16/8/16/0 | 16/8/16 | overclock1 x8, retrofit1 x8 | static x8, triggered x16 |
| military | 184.62 (4.616) | 138.47 | 92.31 | 16/8/16/0 | 0/32/8 | formation1 x16 | triggered x24 |
| commerce | 170.14 (4.254) | 127.61 | 85.07 | 16/8/16/0 | 8/24/8 | dividend1 x16, brokerage1 x8 | triggered x16 |
| government | 195.50 (4.887) | 146.62 | 97.75 | 16/8/16/0 | 8/16/16 | levy1 x8, garrison1 x8, fortify1 x8 | triggered x16 |
| underworld | 175.01 (4.375) | 131.26 | 87.50 | 16/8/16/0 | 0/32/8 | poison1 x8, exploit1 x16 | triggered x16 |

Observations:

- The **type mix and keyword counts are structurally symmetric per recipe**
  (same 2U/1I/2O, same 5 distinct cards, no Directives and no unconditional
  removal in any tier_1 pool). Only card strength and effects differ.
- **Model points do not predict starter strength.** Government has the highest
  tier_1 model total (195.50 per 40 cards) but was one of the weaker starters in
  simulation (37.5% baseline at 40 cards); Industry has the **lowest** model total
  (164.46) but was by far the strongest (82.8% baseline at 40 cards). The cost
  model prices static auras, repeatable draw/processing, and cheap 1-mana
  interaction too flatly to stand in for play strength.
- Several tier_1 cards carry large negative rounding gaps (e.g., Merchant Guild
  and Fabrication Yard `-2.00`, Ambush Volley `-2.00`, Night Raid `-1.92`,
  Street Tax `-1.20`), while 1-2 mana cards like Street Peddler and Formation
  Drummer hit `+0.00` efficiency. Cheap cards are not uniformly weak.
- Model-pricing quirk: `card_cost.py`'s `_effect_scope` maps `gain_shield` to
  `self` (0.8x), `add_debt` to `any_opponent` (1.0x), and `pin_unit` to
  `opposing_unit` (1.0x), but targetless `create_token` and `recover_unit`
  effects fall back to `any_unit` (1.1x). This is an Implementation snapshot
  detail for the cost-model owner, not a rules issue.

### 2.3 Leaders and Doctrines (model inputs)

Leader points are `card_breakdown` totals (leader tier ratio 1.6). Doctrine
values are approximate: persistent-effect raw points and activated-ability raw
effect points before cost credit. The model's `ability_points` floors every
Doctrine activation to the 0.50 minimum after cost credit, so it cannot rank
Doctrine activations; raw effect points are shown for transparency.

| Faction | Leader (`id`) | MV | Model points | Leader rules summary | Doctrine (`id`) | Persist raw | Act raw | Act cost (MV) | Doctrine summary |
| --- | --- | ---: | ---: | --- | --- | ---: | ---: | --- | --- |
| industry | Foreman Halden (`ind_leader_1`) | 4 | 12.07 | 3/4; other friendly units +1/+1; unit deploy -> +1 Industry capacity | Assembly Line (`ind_doctrine_1`) | 0.55 | 3.60 | 1g+1 I (2) | friendly units +1 power; pay 1g+1I: draw 1, +1 Industry capacity, extra processing |
| industry | Artificer Prime (`ind_leader_2`) | 4 | 15.00 | 2/4; Overclock 2; Retrofit 1 | Industrial Consolidation (`ind_doctrine_2`) | 0.55 | 5.67 | 2g+1 I (3) | friendly units +0/+1; pay 2g+1I: friendly unit +3/+3 permanent, draw 1 |
| military | Marshal Vance (`mil_leader_1`) | 4 | 14.15 | 2/4; Ambush 2; other friendly units +0/+1; pay 1M: deal 2 to opposing unit | Combined Arms Command (`mil_doctrine_1`) | 1.65 | 3.60 | 1g+1 M (2) | start with 1/1 Recruit token; pay 1g+1M: friendly units +2/+2 until EOT, draw 1 |
| military | Captain of the Vanguard (`mil_leader_2`) | 3 | 11.00 | 3/3; Formation 1; pay 1g+1M: draw 1, friendly units +2 power until EOT | Fire Superiority (`mil_doctrine_2`) | 0.55 | 3.53 | 1g+1 M (2) | friendly units +1 power; pay 1g+1M: deal 2 to each opposing unit, friendly units +2 power until EOT |
| commerce | Chief Factor Marlow (`com_leader_1`) | 3 | 11.30 | 2/3; Dividend 2; other friendly units +1/+1 | Open Ledger (`com_doctrine_1`) | 1.54 | 5.30 | 2g+1 C (3) | setup draw 1; pay 2g+1C: draw 2, each opponent gains 1 Debt, extra Doctrine activation |
| commerce | Trade Magnate (`com_leader_2`) | 3 | 11.01 | 3/4; Brokerage 1; unit deploy -> each opponent loses 1, you gain 1 life | Venture Capital (`com_doctrine_2`) | 1.15 | 3.73 | 1g+1 C (2) | start +3 life; pay 1g+1C: return opposing unit to hand, each opponent gains 1 Debt |
| government | High Magistrate (`gov_leader_1`) | 4 | 14.65 | 2/4; Levy 2; opposing units get -1 power | Civic Administration (`gov_doctrine_1`) | 1.44 | 3.95 | 1g+1 G (2) | start with 3 Shield; pay 1g+1G: gain 1 Shield, draw 1, each opponent loses 2 life |
| government | Chancellor of Works (`gov_leader_2`) | 4 | 15.20 | 2/4; Fortify 1; Garrison 2; infrastructure deploy -> each opponent loses 1 | Civil Defense (`gov_doctrine_2`) | 0.55 | 2.44 | 1g+1 G (2) | friendly units +0/+1; pay 1g+1G: friendly unit +0/+1 permanent, each opponent loses 2 life |
| underworld | The Spymaster (`und_leader_1`) | 3 | 9.01 | 2/3; Exploit 1; unit deploy -> draw 1, lose 1 life | Black Market (`und_doctrine_1`) | 1.54 | 3.41 | 1g+1 U (2) | setup draw 1; pay 1g+1U: draw 2, each opponent loses 1 life, lose 2 life |
| underworld | The Crime Lord (`und_leader_2`) | 3 | 9.75 | 3/2; Hit 1; Poison 1; pay 1U and lose 2 life: deal 2 to opposing unit | Assassin's Guild (`und_doctrine_2`) | 0.55 | 3.29 | 1g+1 U (2) | friendly units +1 power; pay 1g+1U: recover top Unit from Graveyard, each opponent loses 2 life |

---

## 3. Deterministic simulation evidence

### 3.1 Method and caveats

- Harness: temporary copy of the project under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_sandbox` with a temp-only
  `tools/starter_sim.gd` round-robin runner. It calls the real
  `BatchRunner._prepare_match` / `_run_loop` (validated actions, invariants every
  action, `HeuristicBot` over `PlayerView`), with in-memory Starter-format
  overrides exactly matching the simulated recipe (deck size, max copies, tier-1
  cap) and fixed `_leader`/`_doctrine` overrides per config. No repo content was
  edited; tuning experiments used separate temp copies (§8).
- Schedule per configuration: 5 factions, all 20 ordered cross-faction pairings
  x 8 games each = **160 cross-faction games** plus 5 mirror pairings x 8 games =
  **40 mirror games**, seed base 1000, alternating first player by game index,
  `bot=heuristic`, `max_actions=1500`, 0 errors, 0 draws in every run reported.
  Each faction plays 64 cross-faction games (4 opponents x 2 seat orders x 8).
- **Statistics:** at n=64, a 50% win rate has a 95% Wilson CI of roughly
  [38%, 62%]. Differences smaller than ~12 points are directional, not
  conclusive. All comparisons below use the **same seed bank**, so variant rows
  are paired with baseline rows.
- **Bot caveat (critical):** the committed `HeuristicBot` has **no scoring cases**
  for `create_token`, `gain_shield`, `add_debt`, `pin_unit`, or `recover_unit`.
  In particular, operations whose only effect is `create_token` (Spare Parts,
  Counterattack) score `-10` in `_score_set_operation` and are **never set** by
  the bot, and Public Works' Shield-only Fortify trigger receives no extra value.
  The baseline simulations therefore systematically understate Military
  (Counterattack never played), Industry (Spare Parts never set), and Government
  (Public Works undervalued), and do not optimize Shield/Debt/Pin/recover play.
  A crude temp-only bot patch (adding flat scores for the new ops) changed results
  drastically (§3.6); it is a sensitivity warning, not a balance verdict. Do not
  finalize starter numbers until the bot scores the new mechanics.

### 3.2 Master results table (original committed heuristic bot, seed 1000, 8 games/ordered pairing)

Win rates are cross-faction non-mirror win rates (wins-losses in parentheses).
"Deck-outs" counts cross-faction games decided by `empty_deck_draw` elimination;
mirror deck-outs are games where any seat decked out.

| # | Configuration | Deck size | Industry | Military | Commerce | Government | Underworld | Avg turns | First-player WR | Deck-outs (cross) | Mirror first-player WR / deck-outs |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 1 | Current starters, 4 x 10 all tiers + `_1` defaults (Standard) | 40 | 81.3% (52-12) | 43.8% (28-36) | 76.6% (49-15) | 39.1% (25-39) | 9.4% (6-58) | 14.09 | 54.4% | 0/160 | 75.0% / 5/40 |
| 2 | Tier_1-only, 4 x 5, `_1` defaults | 20 | 87.5% (56-8) | 73.4% (47-17) | 32.8% (21-43) | 53.1% (34-30) | 3.1% (2-62) | 14.47 | 51.3% | 61/160 (38.1%) | 65.0% / 21/40 |
| 3 | Tier_1-only, 6 x 5, `_1` defaults | 30 | 75.0% (48-16) | 51.6% (33-31) | 45.3% (29-35) | 50.0% (32-32) | 28.1% (18-46) | 15.46 | 60.6% | 9/160 (5.6%) | 60.0% / 2/40 |
| 4 | **Tier_1-only, 8 x 5, `_1` defaults = `solo_starter` recipe baseline** | 40 | 82.8% (53-11) | 53.1% (34-30) | 45.3% (29-35) | 37.5% (24-40) | 31.3% (20-44) | 15.01 | 56.3% | 0/160 | 62.5% / 3/40 |
| 5 | Row 4 + Assembly Line tune (no extra processing), `_1` defaults | 40 | 70.3% (45-19) | 56.3% (36-28) | 50.0% (32-32) | 43.8% (28-36) | 29.7% (19-45) | 15.32 | 57.5% | 0/160 | 57.5% / 3/40 |
| 6 | Row 5 + Underworld starter Leader = The Crime Lord (`und_leader_2`) | 40 | 68.8% (44-20) | 56.3% (36-28) | 40.6% (26-38) | 31.3% (20-44) | 53.1% (34-30) | 15.94 | 55.6% | 1/160 | 65.0% / 3/40 |
| 7 | Row 6 + Street Tax damage 2 -> 1 | 40 | 70.3% (45-19) | 57.8% (37-27) | 42.2% (27-37) | 31.3% (20-44) | 48.4% (31-33) | 16.02 | 56.3% | 1/160 | 65.0% / 3/40 |
| 8 | Tier_1-only, 6 x 5, `_1` defaults + Assembly Line tune | 30 | 56.3% (36-28) | 56.3% (36-28) | 46.9% (30-34) | 56.3% (36-28) | 34.4% (22-42) | 15.84 | 64.4% | 7/160 | 57.5% / 2/40 |
| 9 | Row 8 + Underworld starter Leader = The Crime Lord | 30 | 60.9% (39-25) | 65.6% (42-22) | 34.4% (22-42) | 39.1% (25-39) | 50.0% (32-32) | 16.23 | 60.6% | 9/160 | 50.0% / 2/40 |

Key findings from §3.2:

1. **20-card starters are not viable.** 38.1% of cross-faction games ended by
   deck-out at 20 cards (61/160; Underworld lost 35 of 64 games to deck-out,
   Commerce 19 of 64; even mirrors decked out 21/40). The companion solo design
   reached the same conclusion for Alt B. Reject 20 cards.
2. **The current all-tier starters are badly imbalanced** (9.4% to 81.3% spread),
   and the existing `_1` packages remain imbalanced under the tier_1-only rule:
   40-card baseline is 31.3% (Underworld) to 82.8% (Industry).
3. **Industry is the dominant outlier** in every tier_1-only configuration
   (75-82.8% at 30/40 cards with `_1` defaults). The dominant lever is **Assembly
   Line**, not the Leader: at 30 cards, swapping Halden -> Artificer Prime kept
   Industry at 76.6% (vs 75.0%), while swapping Assembly Line -> Industrial
   Consolidation dropped Industry to 31.3% (32-44 by 20-44). Removing only
   `extra_processing` from Assembly Line's activation dropped Industry to 56.3%
   at 30 cards and 70.3% at 40 cards; removing only the draw dropped it to 62.5%
   at 30 cards (not as good).
4. **Underworld is the weakest starter under `_1` defaults** (28.1% at 30, 31.3%
   at 40), and its own draw engine causes deck-outs (6/64 cross losses at 30-card
   default; Black Market draws 2 per activation, Exploit draws 1 per source).
   Swapping its starter Leader to **The Crime Lord** raises Underworld to 50.0%
   at 30 and 53.1% at 40; swapping only Doctrine to Assassin's Guild gives 53.1%
   at 30; both together 57.8% at 30. Using Crime Lord with Black Market at 40
   cards plus the Assembly Line tune gives 53.1% Underworld (Row 6).
5. **Commerce and Government pay for Underworld's improvement.** In Row 6,
   Underworld 53.1% coincides with Commerce 40.6% and Government 31.3%; Underworld
   absorbs wins from those two slower factions (Commerce vs Underworld and
   Government vs Underworld are its best matchups). At 30 cards, Underworld's
   baseline only wins 2-14 vs Commerce and 2-14 vs Government; after Crime Lord,
   it wins those matchups 10-6 and 13-3 (aggregate), while Military still beats it
   13-3. Starter balance therefore needs either (a) compensating Commerce/Government
   tuning, or (b) accepting that Underworld's identity counters slow drain decks
   and fixing those matchups directly.
6. **Government mirrors stall and deck out.** At 40 cards the only cross/mirror
   deck-outs in baseline were 3/8 Government mirror games; Government mirror
   averaged **32.3 turns** (258 turns across 8 games) versus 13-16 turns for all
   other mirrors. Government's tier_1 kit is reactive (Levy/Garrison/Fortify/
   Curfew/Audit), has no unconditional removal or proactive clock, and Civic
   Administration + Public Works stack persistent Shield. This is a pacing and
   degenerate-state flag independent of faction win rate.
7. **First-player advantage is high in tier_1-only 30-card games** (60.6-64.4%
   cross) but closer at 40 cards (55.6-57.5% cross) except mirrors (57.5-65.0%).
   The 40-card size also eliminates cross-faction deck-outs (0-1/160) except the
   Government mirror; this supports the 40-card `solo_starter` recipe over 30.

### 3.3 Leader/Doctrine alternatives (30-card tier_1-only, original bot, same seed bank)

Each row changes exactly one Leader or Doctrine on one faction from the 30-card
baseline (Row 3: 75.0 / 51.6 / 45.3 / 50.0 / 28.1 for Ind/Mil/Com/Gov/Und).
Other factions' rates shift too, because they play against the changed faction.

| Faction | Variant | Changed faction win rate | Notable effect on others / notes |
| --- | --- | ---: | --- |
| Industry | Leader: Artificer Prime (keeps Assembly Line) | 76.6% | No meaningful change; Assembly Line is the problem. |
| Industry | Doctrine: Industrial Consolidation (keeps Halden) | 31.3% | Drops 44 points; Ind Cons is much weaker than Assembly Line in starter context. |
| Industry | Both: Artificer + Ind Cons | 31.2% | Same conclusion. |
| Military | Leader: Captain of the Vanguard (keeps Combined Arms) | 68.8% | Too strong (+17); Captain draws a card every turn. |
| Military | Doctrine: Fire Superiority (keeps Vance) | 54.7% | Roughly neutral (+3). |
| Commerce | Leader: Trade Magnate (keeps Open Ledger) | 39.1% | Weaker than Marlow (-6). |
| Commerce | Doctrine: Venture Capital (keeps Marlow) | 92.2% | **Degenerate**; Commerce games averaged 20.7 turns (overall 17.7) because repeatable bounce + Debt + Marlow drain stalls; deck-outs 11/160. Do not use in starter; flag for full-pool balance. |
| Government | Leader: Chancellor of Works (keeps Civic Admin) | 43.8% | Slightly weaker (-6); Chancellor's infrastructure trigger has only 1 infra card in tier_1 pool. |
| Government | Doctrine: Civil Defense (keeps High Magistrate) | 23.4% | Much weaker (-27); Shield generation drops to Levy/Tax Collector only. |
| Underworld | Leader: The Crime Lord (keeps Black Market) | 50.0% | +21.9; best centered Underworld variant with current default doctrine. |
| Underworld | Doctrine: Assassin's Guild (keeps Spymaster) | 53.1% | +25.0; removes Black Market draw/deck-out pressure. |
| Underworld | Both: Crime Lord + Assassin's Guild | 57.8% | Strongest Underworld result; upper edge / slightly above target band. |

### 3.4 Tuning experiments (original bot, same seed bank)

Three proposed content changes were applied only inside temp sandbox copies and
verified with the sandbox's `tools/card_cost.py --check` (all passed, no printed
cost changes needed):

- **Assembly Line tune A:** remove `extra_processing` from Run the Line. New
  text: "Friendly units get +1 power. Development: Pay 1 generic and 1 Industry:
  Run the Line - draw a card and gain 1 Industry capacity (once each turn)."
  Raw effect points 3.60 -> 2.60; ability cost remains `1g + 1 I` (MV 2) under
  `ability_points_per_mana` 2.0.
- **Assembly Line tune C:** remove `draw_cards` from Run the Line (cost also
  remains `1g + 1 I`). Tune A performed better than Tune C at 30 cards (Industry
  56.3% vs 62.5%; Government 56.3% vs 57.8%; Underworld 34.4% vs 28.1%).
- **Street Tax tune:** `deal_damage_to_player` amount 2 -> 1 ("At the start of
  your turn, each opponent loses 1 life and recover the top Unit card from your
  Graveyard"). Model still prints `1g + 1 U` (MV 2); check passed.
- **Merchant Guild Brokerage 1 -> 2** (draw 1, each opponent gains 2 Debt) also
  passed the cost check with no cost change, but in a 30-card test it only moved
  the Debt counter from 93 to 99 across 160 games and produced **identical**
  win/loss records (Commerce 22-42). Debt is low-impact; doubling this source did
  not fix Commerce. Not recommended as a balance lever on its own.

Full results are Rows 5-9 in §3.2. Summary of tuning at 40 cards (the Proposed
deck size):

| 40-card recipe | Ind | Mil | Com | Gov | Und | Spread (low-high) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `_1` defaults (Row 4) | 82.8% | 53.1% | 45.3% | 37.5% | 31.3% | 31.3-82.8 |
| + Assembly Line tune A (Row 5) | 70.3% | 56.3% | 50.0% | 43.8% | 29.7% | 29.7-70.3 |
| + tune A + Underworld Crime Lord (Row 6) | 68.8% | 56.3% | 40.6% | 31.3% | 53.1% | 31.3-68.8 |
| + tune A + Crime Lord + Street Tax 1 (Row 7) | 70.3% | 57.8% | 42.2% | 31.3% | 48.4% | 31.3-70.3 |

No tested combination reaches the 45-55% target band on every faction under the
current bot, but Rows 5-7 move three factions (Mil/Com/Und or Mil/Com/Gov) into
or near the release 40-60% band and cut the spread roughly in half versus the
current all-tier starters. Remaining Industry over-performance and Government
under-performance need follow-up tuning after the bot update; a 30-card recipe is
not better on these metrics (and has more deck-out and first-player skew).

### 3.5 New core-mechanics branch effects (working-tree/commit `2b32583` content)

All five mechanics are **Proposed** in `GAME_RULES.md` §10.6 / I-48; the
following is what they do to tier_1-only starter balance in this snapshot:

| Mechanic | Where it appears in tier_1 starters | Simulation/telemetry observation | Balance implication |
| --- | --- | --- | --- |
| **Tokens** (`create_token`) | Industry `ind_card_05` Spare Parts (when your unit is destroyed -> 1/1 Foundry Worker); Military `mil_card_05` Counterattack (when attacked -> two 1/1 Recruits). Also tier_2 Rolling Overtime and Combined Arms Command setup. | Original bot: 0 tokens created by Spare Parts/Counterattack (never set because `create_token` scores 0). Temp-patched bot: Industry 89-100 tokens, Military 286-318 tokens across 160 games; Military jumped from 51.6% to 82.8%, Industry 75.0% to 78.1%, Commerce collapsed to 12.5%. | Highest-variance new mechanic. Counterattack may be overtuned once bots/humans use it (2 bodies on a 2-mana trap with Formation synergy); Spare Parts has a possible self-replacement loop (tokens emit `unit_destroyed`, so a dying token triggers Spare Parts and creates another token; with multiple copies it multiplies). Needs bot support, rule/test coverage, and likely a nontoken restriction or once-per-turn tuning. |
| **Shield** (`gain_shield`) | Government `gov_card_01` Tax Collector (Levy 1), `gov_card_03` Public Works (Fortify 1), `gov_doctrine_1` Civic Administration (start 3 Shield; activation gains 1 Shield), plus tier_2/3. | Original bot: Government gained 492-582 Shield and absorbed 595-733 damage across 160 cross games; yet Government was 31-44% at 40 cards. Government mirrors averaged 32.3 turns with 3/8 deck-outs at 40 cards. Shield absorbs all `deal_damage_to_player` and combat damage, including drain; `lose_life` bypasses it. | Persistent Shield makes Government extremely grindy and stalls mirrors, but does not give Government a proactive win clock; it overperforms vs drain and underperforms vs fast token/Formation boards. Tune/test shield duration or Civic Administration/Public Works numbers, or add a proactive tier_1 Government card. |
| **Debt** (`add_debt`) | Commerce `com_card_03` Merchant Guild (Brokerage 1), `com_doctrine_1` Open Ledger (activation adds 1 Debt), plus tier_2/3. | Brokerage changed from life drain to Debt and its point weight rose 1.5 -> 2.0 (Merchant Guild MV 1 -> 2). Original bot: 122-134 Debt added across 160 games; increasing Merchant Guild to Brokerage 2 changed Debt 93 -> 99 but wins stayed identical (22-42). | Debt is a much weaker payoff than direct life loss: it only taxes next-turn primary mana (unpaid forgiven) and gives no reach. Commerce 45.3% baseline at 40, 50.0% with Assembly Line tune, 40.6-42.2% when Underworld improves. Revisit Brokerage/Debt points or add a Debt payoff if Commerce needs help; don't rely on Brokerage amount alone. |
| **Pin** (`pin_unit`) | **Not in any tier_1 card.** Only Military tier_2 Tactical Strike (`mil_card_08`). | Current all-tier starter sims recorded 36 pins across 160 games (bot plays Tactical Strike for its draw + pin). | Tier_1-only Military loses its only pin/removal/draw spell; starter Military is all-in on Formation/tokens. If pin is meant to be a Military starter identity, add/move it into tier_1 or accept that it appears only after unlocks. |
| **Recover** (`recover_unit`) | Underworld `und_card_05` Street Tax (start of turn: each opponent loses 2 life and recover top Unit) and `und_doctrine_2` Assassin's Guild (recover + drain 2), plus tier_3/4 interactions. | Original bot: 49-67 recoveries across variants. Street Tax stacks per copy (up to 8 copies in a 40-card starter = up to 16 life/turn + 8 recoveries if all set) and has no tier_1 answer (no tier_1 card can destroy an Operation). | Recover is Underworld's grind engine and helps it against slow factions, but Crime Lord + Street Tax pushes Commerce/Government down; Street Tax damage 2 -> 1 (Row 7) centers Underworld (48.4%) without changing its cost. Watch multi-copy stacking. |

### 3.6 Bot-update sensitivity (temp-only patch; not a content proposal)

To measure how much the new-mechanics blind spot matters, a temp-only copy of
`src/ai/heuristic_bot.gd` added flat scores for the five new ops (token count *
14, Shield amount * 9, Debt amount * 7, Pin 22, recover 12; plus infrastructure
play bonuses). Same seed bank, 30-card `_1` baseline:

| Bot (30-card tier_1-only, `_1` defaults) | Ind | Mil | Com | Gov | Und | Avg turns | Notes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Committed heuristic bot | 75.0% | 51.6% | 45.3% | 50.0% | 28.1% | 15.46 | Spare Parts/Counterattack never set; Public Works undervalued. |
| Temp patched bot (new-op scores) | 78.1% | 82.8% | 12.5% | 53.1% | 23.4% | 13.67 | Tokens: Ind 98, Mil 300; Military surges, Commerce collapses vs token boards; Underworld still weak. |

This is deliberately not presented as balance truth - the patch is crude and not
validated. It shows the starter answer is **not stable** until `HeuristicBot`
models tokens/Shield/Debt/Pin/recover properly and is re-tested. The same warning
applies to the existing release balance gate, which currently runs the same bot.

### 3.7 Current tier_1-only 40-card matchup matrix (Row 4 baseline, aggregated both seat orders, 16 games per unordered pair)

| Row faction wins vs column | Industry | Military | Commerce | Government | Underworld |
| --- | ---: | ---: | ---: | ---: | ---: |
| Industry | - | 13-3 | 16-0 | 15-1 | 9-7 |
| Military | 3-13 | - | 6-10 | 15-1 | 10-6 |
| Commerce | 0-16 | 10-6 | - | 5-11 | 14-2 |
| Government | 1-15 | 1-15 | 11-5 | - | 11-5 |
| Underworld | 7-9 | 6-10 | 2-14 | 5-11 | - |

Matchup structure: Industry beats every faction except a near-even Underworld;
Military beats Government 15-1 but loses to Industry and Commerce; Government
beats only Commerce and Underworld; Underworld beats Industry (9-7) and loses
badly to Commerce (2-14). This rock-paper-scissors shape is why simple
leader/doctrine swaps shift other factions' win rates so strongly.

---

## 4. Likely power imbalances under "1 Leader + 1 Doctrine + tier_1-only deck"

1. **Industry (currently strongest; 75-83% in tier_1-only with `_1` defaults).**
   Assembly Line's persistent +1 power and its repeatable draw + capacity +
   extra-processing activation combine with Halden's +1/+1 aura, Halden's
   capacity-on-deploy trigger, Assembly Worker's +0/+1 aura, Fabrication Yard's
   permanent Retrofit, and two 1-mana defensive/recursive operations. In a pool
   with no tier_1 removal, once Industry sticks a board it snowballs and the extra
   processing converts spare cards into more capacity. Model points understate
   this because static auras and cheap repeatable activation value are flat.
   **Assembly Line is the primary tuning lever (swap drops Industry to 31%;
   removing only `extra_processing` drops it to 56% at 30/70% at 40 cards);
   Halden vs Artificer makes little difference.**
2. **Underworld (currently weakest under `_1` defaults; 30-34% at 30/40 cards).**
   Spymaster's deploy draw-life trigger and Black Market's draw-2 activation
   cannibalize a small deck and push Underworld toward deck-out, while its bodies
   (Cutpurse 2/1, Gutter Guide 2/2) trade poorly into Formation/token boards.
   Switching the starter Leader to **The Crime Lord** (attack pressure + targeted
   damage) raises Underworld to ~50-53% at 30/40 cards; Assassin's Guild doctrine
   is an alternative (~53% at 30). Its best matchups are Commerce/Government and
   its worst are Military/Industry, so this fix must be paired with Commerce/
   Government attention.
3. **Government (low at 40 cards; 31-44%; mirror stall).** High Magistrate +
   Civic Administration generate a lot of defensive value (Shield absorbs drain;
   Levy/Garrison/Curfew/Audit punish attacks) but Government lacks a proactive
   clock and has no tier_1 removal; when an opponent does not attack (e.g.,
   Industry/Underworld setting Operations) Government cannot leverage its traps,
   and in mirrors both sides accumulate Shield until someone decks out (32.3-turn
   average, 3/8 deck-outs). Higher model point total (195.50) overstates its
   actual strength. Needs either an anti-stall/clock tuning or a tier_1 content
   addition.
4. **Military (near middle on baseline; hidden token risk).** Vance + Combined
   Arms Command sits near 53-56% in baseline runs, but the bot never sets
   Counterattack. With even a crude bot patch, token flood + Formation jumps
   Military to ~83%. The tier_1 Military curve (all 2-3 drops; 0 one-drops) is
   also the most fragile to variance; Counterattack and Combined Arms' free
   Recruit are the likely over-performers once played correctly.
5. **Commerce (middle; loses reach with Debt).** Marlow + Open Ledger is 45-50%
   with `_1` defaults and Assembly Line tuned, but drops to ~41-42% when
   Underworld gets Crime Lord; its Brokerage now gives Debt instead of life loss,
   and Debt has almost no measurable effect on wins (Merchant Guild Brokerage 1 ->
   2 changed Debt 93 -> 99 but zero win/loss changes). Commerce's best matchup is
   Underworld and worst is Government; if Underworld rises, Commerce needs either
   a stronger Debt/attrition payoff or a nudge (e.g., restore some life drain on
   one Commerce card, or improve Merchant Guild/Liquidation/Fine Print numbers).
   Also flag **Marlow + Venture Capital = 92.2%** (stall/bounce grind, 20.7-turn
   Commerce games) as a non-starter/full-pool outlier.
6. **Structural risks specific to tier_1-only decks:**
   - **No tier_1 card can destroy a permanent or remove an Infrastructure/
     Operation.** Only Underworld Night Raid bounces units and Government Audit
     discards from hand. Stacked Street Tax (Underworld) and Public Works
     (Government) have no main-deck answer; this contributes to Underworld's
     matchup polarization and Government mirror stalls.
   - **No tier_1 Directives exist.** All 10 Directives are tier_2/tier_3. Starter
     decks are only Units, 1 Infrastructure, and Operations; faction identity in
     the starter is carried almost entirely by Leader + Doctrine + keywords.
   - **Deck-out pressure:** Underworld Exploit (12 cards in 40-card starter) and
     Black Market, plus Commerce Brokerage/Liquidation/Fine Print draw engines,
     can deck the player if the game goes long. 40-card size removes cross-faction
     deck-outs in baseline but not Government mirrors.
   - **Spare Parts token loop:** `Checkpoint.destroy_nonleader` emits
     `unit_destroyed` for tokens too (with `token: true` payload), and Spare
     Parts has no nontoken filter; a dying Foundry Worker can trigger Spare Parts
     to create another, and multiple Spare Parts multiply. This needs an engine
     restriction or test/regression during tuning (Proposed/Unresolved).
   - **Shield persistence** (I-48 Proposed) absorbs poison/dividend/drain and
     creates slow Government mirrors; if Shield duration or stacking changes in
     designer review, re-evaluate Government.
   - **Debt unpaid forgiveness** (current implementation choice) means Debt can
     be wasted if the victim has few primary resources available at Start Phase;
     it never closes out games like old life drain.

---

## 5. Proposed starter-deck package

### 5.1 Recommendation summary

**Proposed (SD-P1): adopt the companion `solo_starter` recipe**: 40 cards, mono
faction, **only `tier_1` cards**, **8 copies of each of the faction's five
`tier_1` cards** (5 x 8 = 40), with 1 primary-faction Leader and 1 primary-faction
Doctrine. Recommended over 20-card (38% deck-outs) and 30-card (5.6% deck-outs and
60.6% first-player rate; 30 also violates the same 40-card deck-size convention
and needs a different copy exception). This matches `docs/singleplayer-progression-design.md`
SP-P1/SP-P2 (Alt A) and preserves the Standard 40-card deck size. **Unresolved
SD-U1:** designer must confirm the `solo_starter` format exception (tier_1 cap 40,
max 8 copies) versus expanding the tier_1 pool or changing Standard; it is not
legal under current Standard.

**Proposed (SD-P2): use these starter packages** (all five use the identical
40-card 8 x 5 recipe; only Leader/Doctrine differ):

| Faction | Starter Leader (Proposed) | Starter Doctrine (Proposed) | 40-card list (8 copies each) | Types U/I/O/D | MV curve 1/2/3 | Model points (avg/card) | Keywords | Non-keyword abilities |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Industry | Foreman Halden (`ind_leader_1`) | Assembly Line (`ind_doctrine_1`) + **Proposed tune T-1** | 8 x `ind_card_01`, 8 x `ind_card_02`, 8 x `ind_card_03`, 8 x `ind_card_04`, 8 x `ind_card_05` | 16/8/16/0 | 16/8/16 | 164.46 (4.112) | overclock1 x8, retrofit1 x8 | static x8, triggered x16 |
| Military | Marshal Vance (`mil_leader_1`) | Combined Arms Command (`mil_doctrine_1`) | 8 x `mil_card_01`, 8 x `mil_card_02`, 8 x `mil_card_03`, 8 x `mil_card_04`, 8 x `mil_card_05` | 16/8/16/0 | 0/32/8 | 184.62 (4.616) | formation1 x16 | triggered x24 |
| Commerce | Chief Factor Marlow (`com_leader_1`) | Open Ledger (`com_doctrine_1`) | 8 x `com_card_01`, 8 x `com_card_02`, 8 x `com_card_03`, 8 x `com_card_04`, 8 x `com_card_05` | 16/8/16/0 | 8/24/8 | 170.14 (4.254) | dividend1 x16, brokerage1 x8 | triggered x16 |
| Government | High Magistrate (`gov_leader_1`) | Civic Administration (`gov_doctrine_1`) | 8 x `gov_card_01`, 8 x `gov_card_02`, 8 x `gov_card_03`, 8 x `gov_card_04`, 8 x `gov_card_05` | 16/8/16/0 | 8/16/16 | 195.50 (4.887) | levy1 x8, garrison1 x8, fortify1 x8 | triggered x16 |
| Underworld | **The Crime Lord (`und_leader_2`) - Proposed starter exception** | Black Market (`und_doctrine_1`) | 8 x `und_card_01`, 8 x `und_card_02`, 8 x `und_card_03`, 8 x `und_card_04`, 8 x `und_card_05` | 16/8/16/0 | 0/32/8 | 175.01 (4.375) | poison1 x8, exploit1 x16 | triggered x16 |

Why this package preserves identity and parity:

- **Industry** keeps its capacity/permanent-upgrade/wide-board identity through
  Halden + Assembly Line + Overclock + Retrofit + Foundry Worker tokens, but the
  Assembly Line tune removes the free extra processing that made its engine
  snowball.
- **Military** keeps Formation/Ambush attack math and its new Recruit-token
  identity via Vance + Combined Arms Command (starts with one Recruit; pump +
  draw activation), while remaining vulnerable to bounce/removal and still
  lacking life gain/noncombat reach.
- **Commerce** keeps Dividend deploy drain, Brokerage Debt, reactive draw/drain
  (Fine Print/Liquidation), and go-wide Marlow; it still has low raw defense and
  needs a board/engine to convert. Watch its weak matchup vs Underworld and Debt
  underperformance.
- **Government** keeps Levy/Shield/Garrison defense, Civic Administration's
  Shield/draw/drain activation, and its reactive-tax identity; its slow proactive
  clock and mirror stall remain real weaknesses to monitor/tune.
- **Underworld** swaps Spymaster for **The Crime Lord** so the starter expresses
  Hit + Poison attack pressure and paid removal, with Black Market's life-for-cards
  engine and Street Tax's Graveyard recovery as sustain. It remains fragile,
  self-damaging, and deck-out-prone in long games. **Note:** this is a deviation
  from the companion solo design's default `<faction>_leader_1` / `<faction>_doctrine_1`
  invariant (SP-P2 #3 / §10.1.2); it requires designer sign-off (**Unresolved
  SD-U4**). If defaults must stay `_1`, keep Spymaster and compensate by tuning
  Spymaster/Underworld cards (currently 29.7-31.3% at 40 cards - not acceptable
  without changes).

### 5.2 Proposed tuning changes (all **Proposed**, not implemented in the repo)

| ID | Card/Doctrine | Current | Proposed change | Model impact | Evidence/status |
| --- | --- | --- | --- | --- | --- |
| T-1 | Assembly Line (`ind_doctrine_1`) Run the Line | Pay 1 generic + 1 Industry: draw 1, gain 1 Industry capacity, may process an additional Unit this turn | **Remove `extra_processing`**: "draw a card and gain 1 Industry capacity (once each turn)." | Raw activation 3.60 -> 2.60; cost stays `1g + 1 I` (MV 2); sandbox `card_cost.py --check` passes | Ind 82.8% -> 70.3% at 40 cards, 75.0% -> 56.3% at 30 cards. Still above target at 40; may need a second Industry nerf after bot update (e.g., Assembly Line aura +1 power -> +0/+1, or Halden aura/trigger reduction). |
| T-2 | Street Tax (`und_card_05`) | Start of turn: each opponent loses 2 life and recover top Unit | **Reduce loss 2 -> 1** ("each opponent loses 1 life and recover...") | Raw effect lower; cost stays `1g + 1 U` (MV 2); sandbox check passes | With tune T-1 + Crime Lord: Und 53.1% -> 48.4%, Com 40.6% -> 42.2%, Mil 56.3% -> 57.8% at 40 cards; centers Underworld without changing cost. Optional; re-test before adopting. |
| T-3 | Civic Administration (`gov_doctrine_1`) | Start with 3 Shield; activation gain 1 Shield, draw 1, each opponent loses 2 life | **Candidate:** start with 2 Shield (and/or review Shield persistence in I-48) | Persistent effect not cost-checked; activation unchanged | Government mirror averaged 32.3 turns with 3/8 deck-outs at 40 cards. Could lower Government win rate (already 31-44% at 40), so pair with a Government buff or add a proactive tier_1 Government card; **needs simulation before adoption**. |
| T-4 | Spare Parts (`ind_card_05`) | Whenever one of your units is destroyed, create a 1/1 Foundry Worker token | **Implemented** (`DECISIONS.md` I-49, `GAME_RULES.md` §10.5a): restrict to non-token units using `condition: destroyed_nontoken`; rules text now "Whenever one of your non-token units is destroyed, create a 1/1 Foundry Worker token." | Cost unchanged; check passes | Regression coverage added in `tests/unit/core/spare_parts_trigger_test.gd`; token deaths no longer retrigger Spare Parts. |
| T-5 | Counterattack (`mil_card_05`) / Combined Arms Command (`mil_doctrine_1`) | When attacked, create two 1/1 Recruits; start with a 1/1 Recruit | **Candidate only if post-bot simulations exceed band:** Counterattack creates one 1/1 Recruit (model drops cost to 1 mana: 2.32 points), or Combined Arms activation cost/effect reduced | Changes require `card_cost.py --apply --check` | Temp patched-bot Military hit 82.8% (tokens 300); original bot never sets Counterattack. Re-evaluate after proper bot support before tuning. |
| T-6 | Commerce Debt/Brokerage (`com_card_03`, `com_doctrine_1`) | Brokerage 1 adds 1 Debt; Open Ledger adds 1 Debt | **Candidate:** restore some life drain or raise Debt payoff; Merchant Guild Brokerage 1 -> 2 alone was tested and had no win-rate effect | Brokerage 2 passes check, MV stays 2; other Debt changes may alter ability cost (Open Ledger Debt 2 would require `3g+1C`, check failed at current cost) | Debt is low-impact; Commerce drops to ~41-42% when Underworld improves. Needs design decision on Debt value (**Unresolved SD-U2**), not just a number bump. |
| T-7 | Industrial Consolidation (`ind_doctrine_2`) | 2g+1I: friendly unit +3/+3 permanent, draw 1 | **Candidate:** improve alternate doctrine if deck variety desired (e.g., cheaper/smaller effect that prices to 2 mana) | Would need cost-model apply/check | Swapping Assembly Line -> Ind Cons drops Industry to 31%; optional alt doctrine work, not required for starter. |

Other Proposed content additions to consider (not yet simulated; **Proposed**):
- A proactive tier_1 Government card or a tier_1 removal/Operation-hate card to
  break reactive/mirror stalls and give all starters an answer to stacked Street
  Tax/Public Works. This is a content expansion (M4 pool direction), not a
  numbers tweak; **Unresolved SD-U3**.
- If the designer wants Standard-legal 40-card tier_1-only starters instead of a
  `solo_starter` exception, expand each faction's `tier_1` pool to 10 cards (or
  raise the tier_1 shared cap to 40) and re-derive all numbers. Keep Standard
  untouched otherwise.

### 5.3 Alternative deck sizes (for SD-U1)

| Option | Recipe | Pros | Cons / evidence |
| --- | --- | --- | --- |
| **40-card `solo_starter` (recommended)** | 8 copies x 5 `tier_1` cards | Matches 40-card convention; 0 cross-faction deck-outs in baseline; first-player 55.6-57.5% cross; matches companion solo design SP-P1/SP-P2 | Needs format exception (cap 40, max 8); 8x repetition; Government mirror stall remains |
| 30-card Starter format (alternative) | 6 copies x 5 `tier_1` cards | Fewer duplicate copies; smaller content-free change | 5.6% cross deck-outs; 60.6% first-player rate; no better faction spread; still needs a format exception |
| 20-card Standard-caps deck (rejected) | 4 copies x 5 `tier_1` cards | Legal under current tier_1 cap and max 4 if deck size 20 allowed; no new copies rule | 38.1% cross deck-outs (Underworld 35/64 losses by deck-out), 21/40 mirrors decked out; rejected (also Alt B in solo design) |
| Expand tier_1 pool (long-term) | 10 `tier_1` cards/faction x 4 copies = 40 | Standard-legal, no copy exception | Content work (15 new/re-tiered cards per faction? 5 additional per faction), cost model rebalance; M4 scope |

---

## 6. Proposed measurable balance targets and deterministic verification

### 6.1 Proposed starter balance targets (SD-P3; calibrate with M5)

Consistent with P-12 (`DECISIONS.md`), `TESTING.md` §7.3/§7.5, and
`docs/singleplayer-progression-design.md` §10.2. Suggested starter-specific
release bands (hard gates) and investigation bands (soft flags):

| Metric (1v1 starter round robin) | Proposed hard band (release gate) | Proposed target / investigation flag | Notes |
| --- | --- | --- | --- |
| Faction starter non-mirror win rate | 40-60% each (release requirement style) | 45-55% each (P-12) | 95% Wilson CI should overlap 45-55% at release sample; report CI, not just point estimate |
| Cross-faction starter matchup | No unordered matchup outside 30-70% (release style) | No matchup outside 35-65% (P-12) | With 5 starters = 10 unordered matchups |
| First-player win rate (cross-faction) | 45-55% (current release band) | 48-55% (P-12) | Alternating first seat by game index, both seat orders |
| Mirror first-player win rate | 40-60% (current release band) | 48-55% | Same starter both seats, alternating first seat |
| Average game length | 8-16 turns (current release band) | 8-14 turns (P-12 / TESTING) | Per-starter average + overall; Government mirror currently ~32 turns -> fail/flag |
| Empty-deck finishes (deck-out) | <= 5% of all starter games | <= 2% cross-faction, <= 5% mirrors | New starter-specific metric; targets Underworld/Commerce draw engines and Government mirror; 20-card = 38% fails this |
| Starter deck legality/invariants | 100% pass | - | Every starter: 40 cards, mono faction, only tier_1, equal recipe (5 distinct x 8), 1 primary Leader + 1 primary Doctrine, legal under `solo_starter`; all 5 cards exercised by scenario probe |
| Determinism | 100% identical results/hash on re-run | - | Same seed + same actions -> identical state hash/event log; replay test for one fixed seed per starter pairing |
| Engine integrity | 100% completed, 0 errors, 0 invariant violations, 0 unfinished | - | Every starter game uses `BatchRunner`/validated actions |
| Card/Leader/Doctrine skew | Card controller WR 25-75% with >=12 played games; every Leader/Doctrine 30-70% | Investigation flags | Release-requirement style; with only 25 starter cards, raise min sample to 40+ played games per card at scale |
| Bot coverage (prerequisite) | 100% of new effect ops scored/exercised in bot tests | - | `create_token`, `gain_shield`, `add_debt`, `pin_unit`, `recover_unit` must be handled by `HeuristicBot` before final tuning |

### 6.2 Proposed deterministic verification harness (SD-P4)

1. **Starter round-robin command (new harness to add under `tools/`, Proposed):**
   e.g. `python tools/starter_balance.py --profile quick --seed 20261227 --out-dir reports/starter-balance`
   (or a Godot script `res://tools/starter_balance.gd` driven by Python like
   `balance_report.py`). It must:
   - load all five `data/decks/<faction>_starter.json` under `solo_starter`
     format (once SP-P1 exists; until then validate against a documented
     temp/format fixture);
   - schedule all 25 ordered pairings (20 cross + 5 mirrors) with both seat
     orders, alternating first player (`first_player_seat = i % 2`), fixed seed
     bank (`seed = base + index`), `bot=heuristic`, `max_actions=1500`,
     invariants on;
   - reuse `BatchRunner`/`BalanceSuite`/`BalanceMetrics` and `PlayerView` only
     (no parallel rules);
   - write JSON/Markdown under `reports/` (gitignored) and exit non-zero on any
     hard band failure, incomplete game, or invariant error.
2. **Sample sizes (deterministic, same seed bank before/after tuning):**
   - PR/integration smoke: 1-2 games per ordered pairing (25-50 cross + mirrors)
     -> legality, completion, determinism, zero errors.
   - Quick balance check (during iteration): **40 games per ordered pairing**
     (20 x 40 = 800 cross + 5 x 40 = 200 mirrors = 1,000 games); each faction
     gets 320 cross games -> Wilson 95% CI about ±5.5 points at 50%.
   - Release / designer-visible certification: **100 games per ordered pairing**
     (2,000 cross + 500 mirrors = 2,500 games); each faction gets 800 cross games
     -> CI about ±3.5 points; per-matchup 200 games -> ±6.9 points.
   - Run at least two independent seed banks (e.g., 1000 and 20261227) and report
     pooled + per-bank results; never tune on one seed. (The experiments in §3 use
     8 games per ordered pairing / seed 1000 as an exploratory screen only.)
3. **Determinism/replay tests:**
   - Fixed-seed replay for each starter mirror and representative cross match:
     re-run in a fresh process and assert identical canonical state hash and
     event log (`GameState.canonicalize` / golden hash patterns).
   - Content/validation unit tests: `solo_starter` deck validation accepts the
     5 starters, rejects tier_2/tier_3 cards, >8 copies, wrong faction, missing
     Leader/Doctrine; all starter card IDs exist and every starter card/Leader/
     Doctrine is exercised by `ScenarioProbe` (`tests/unit/core/alpha_content_test.gd`
     + content pipeline tests).
   - Regression tests for new-mechanic starter risks: Spare Parts token-death
     behavior, Counterattack token creation and Formation interaction, Shield
     absorption vs `lose_life`, Debt payment/unpaid forgiveness, Street Tax
     stacking/recover; add permanent regression tests for any exploit found.
4. **CI placement (Proposed):** keep `quality-gate` fast (content validation,
   `card_cost.py --check`, scenario probe/starter legality + 1-2 game smoke per
   pairing); run the 1,000-game quick starter round robin in the existing
   balance-gate/release workflow or nightly, and require the 2,500-game release
   certification before publishing. Starter deck content changes must trigger a
   re-run of the starter round robin and solo-ladder simulation (companion design
   §10.2.5).
5. **Pre-requisite bot update (Proposed):** add `HeuristicBot` scoring/targeting
   for `create_token`, `gain_shield`, `add_debt`, `pin_unit`, `recover_unit` with
   bot tests (hidden-info-safe, deterministic), then re-run Rows 4-9 and tuning
   candidates before locking numbers. Also update `data/sim/release-requirements.json`
   starter-deck card lists/legality references if `data/decks/*_starter.json`
   move to `solo_starter` (companion design §3.1 notes existing tooling assumes
   40-card Standard starter files).

### 6.3 Acceptance sequence (Proposed)

1. Designer resolves SD-U1 (Starter format / deck size), SD-U4 (Underworld starter
   Leader exception vs `_1` default invariant), and SD-U2 (new mechanics remain
   Proposed; Debt/Shield tuning appetite).
2. Bot support for the five new ops lands; baseline Row 4 is re-run at 40 games
   per ordered pairing on seed banks 1000 and 20261227; confirm which of the
   current imbalances persist.
3. Apply T-1 (Assembly Line) and Underworld package decision; iterate Government/
   Commerce/Industry tuning with paired same-seed comparisons until the hard
   bands pass on both seed banks, with no card/Leader/Doctrine skew flags and
   Government mirror length/deck-outs within band.
4. Add `solo_starter` validation + starter round-robin smoke/quick gate + replay
   tests; run full local gate `python tools/ci.py` and record the decision and
   evidence in `DECISIONS.md`.

---

## 7. Assumptions and unresolved items

### Assumptions used

- Snapshot content is commit `2b32583` (`feat/core-mechanics-depth`); new
  mechanics are Proposed (I-48) and still subject to designer confirmation.
- `tier_1` only means the five `*_card_01`..`*_card_05` per faction; retiering or
  adding cards is out of scope for the immediate package (SD-U3).
- Leader/Doctrine pairings are independent within the primary faction (U-03
  provisional); the starter package fixes one each for predictability.
- Standard match rules (30 life, 5-card hand, no mulligan, first player skips
  first draw) apply unchanged to starter games; only deck construction differs.
- `HeuristicBot` is the balance bot (P-13) and receives only `PlayerView`/legal
  actions; temporary sandbox edits/format overrides did not touch the repository.
- Cost-model points are deterministic pricing inputs, not measured win
  probability; doctrine activation model values are floor-clamped and therefore
  not used for ranking.

### Unresolved designer decisions

| ID | Question | Why it matters | Recommendation / temporary assumption |
| --- | --- | --- | --- |
| SD-U1 | How are tier_1-only starters legally constructed? Adopt companion `solo_starter` (40 cards, 8 copies x 5 tier_1, tier_1 cap 40, not Standard-legal) vs 30-card Starter format, vs expand tier_1 pool / alter Standard caps. | Current Standard (40 cards, max 4 copies, tier_1 cap 20) cannot build any tier_1-only 40-card deck. | Adopt 40-card `solo_starter` per SP-P1/SP-P2 (validated in simulation: no cross-faction deck-outs, better first-player balance than 30/20); keep Standard untouched. If designer requires Standard legality, expand tier_1 pool or raise caps (larger content work). |
| SD-U2 | Confirm or revise the I-48 core mechanics (tokens, Shield, Debt, Pin, recover), especially Shield persistence and Debt unpaid forgiveness/value. | Starter balance and card costs depend on these; Debt is currently weak vs old life drain and persistent Shield creates Government mirror stalls. | Keep mechanics Proposed; tune content numbers first (T-2/T-3/T-6); require bot support before final balance. |
| SD-U3 | Should the starter-format change be paired with new tier_1 content (proactive Government card, Operation/Infrastructure interaction, more tier_1 Directives), or only tuning of existing cards? | Tier_1-only pools currently have no Directives and no permanent removal; some matchups/stalls are structural. | Immediate: tune existing cards (T-1..T-3) and accept starter limitations; M4/content pass: add tier_1 options and re-run. |
| SD-U4 | May the Underworld starter use The Crime Lord (`und_leader_2`) instead of `_leader_1` (The Spymaster), deviating from SP-P2's default `_1/_1` invariant? Or should Spymaster/Underworld cards be tuned to make `_1` viable? | Underworld is 29.7-31.3% at 40 cards with Spymaster + Black Market; Crime Lord raises it to ~53%, but costs Commerce/Government points. | Recommend allowing `und_leader_2` for Underworld starter only (or retuning Spymaster/Black Market/Street Tax until `_1` is viable); document designer-visible exception. |
| SD-U5 | Should starter decks be fixed presets only (1 Leader + 1 Doctrine each), or should alternate Leaders/Doctrines be selectable in starter mode? | Companion solo design uses defaults + unlocks; our data shows Leader/Doctrine choice swings factions by 20-40 points (e.g., Commerce Venture Capital 92%, Government Civil Defense 23%). | Keep fixed starter presets for balance and onboarding; expose alternates only after unlocks/custom modes. |
| SD-U6 | What are final starter balance bands and minimum sample sizes? | P-12 targets are Proposed; current release bands are broader. | Adopt §6.1 targets: hard 40-60% faction/30-70% matchup/45-55% first player/8-16 turns/deck-out <=5%, target 45-55%/35-65%/48-55%/8-14 turns; quick 1,000-game / release 2,500-game schedules. |
| SD-U7 | Is `HeuristicBot` update for new ops in scope for starter-balance certification (and release gate)? | Current bot never sets Counterattack/Spare Parts and undervalues Shield, so current simulation evidence for those cards is incomplete and token cards may be much stronger than baseline rows show. | Require bot update before final tuning; treat §3.2 rows as exploratory until then. |
| SD-U8 | Viability of weak/outlying non-starter cards discovered during analysis (Marlow + Venture Capital 92%, Captain of the Vanguard 68.8%, Industrial Consolidation 31%, Civil Defense 23%, Spymaster/Black Market 29.7-31.3%). | Affects full-pool balance and alternate Leader/Doctrine unlocks, not just starters. | Track as follow-up balance work after starter package; do not put Venture Capital in a starter; run full release balance gate after bot update. |

---

## 8. Exact commands, scripts, and artifacts used

All temporary artifacts live under `C:\Users\Andrew\AppData\Local\Temp\opencode`;
none were written into the repository.

### Read-only repository checks (run from `C:\Users\Andrew\iron-charter`)

```powershell
python tools/card_cost.py --check
python tools/validate_content.py
$env:GODOT_BIN = (Resolve-Path '.tools\godot\Godot_v4.8-stable_win64_console.exe').Path
python tools/sim.py --games 2 --seed 1 --p1 industry --p2 military --bot heuristic --max_actions 800
```

Results: card cost check passed (50 cards, 10 Leaders, 10 Doctrines match model
`Iron Charter deterministic card cost model v1`); content validation passed
(1 generation, 5 factions, 10 leaders, 10 doctrines, 15 keywords, 4 tiers, 2
tokens, 50 cards, 1 format, 5 decks); `tools/sim.py` smoke completed 2/2 games,
Industry won 2, average 11.0 turns / 103.5 actions. (`python tools/ci.py` was not
run because this task changed no code/content/tests; run it with any future
implementation of this proposal.)

### Temporary scripts and sandbox copies (not in repo)

- `C:\Users\Andrew\AppData\Local\Temp\opencode\starter_balance_stats.py`
  -> outputs `starter_balance_stats.json` + printed tables. Read-only import of
  `tools/card_cost.py` (`card_breakdown`, `mana_value`, `effects_points`,
  `ability_points`).
- `C:\Users\Andrew\AppData\Local\Temp\opencode\make_configs.py` -> creates
  `config_current.json`, `config_tier1_20.json` (4 copies x 5), `config_tier1_30.json`
  (6 copies x 5), `config_tier1_40.json` (8 copies x 5).
- `C:\Users\Andrew\AppData\Local\Temp\opencode\make_variant_configs.py` -> 10
  one-at-a-time Leader/Doctrine configs (`config_t1_30_*`); additional configs
  `config_t1_30_ind_both_alt.json`, `config_t1_30_und_both_alt.json`,
  `config_tier1_40_undleader.json`.
- Sandbox project copy `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_sandbox`
  (copied `src/`, `data/`, `tools/`, `assets/`, `project.godot`; ran
  `Godot_v4.8-stable_win64_console.exe --headless --path <sandbox> --import`).
- Temp-only runner `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_sandbox\tools\starter_sim.gd`
  (round robin using `BatchRunner._prepare_match`/`_run_loop`, `HeuristicBot`,
  in-memory format/tier-cap override and deck construction; logs win/loss, turn
  count, first-player, elimination reasons, and mechanic event counts).
- Tuning sandboxes (temp copies with patched content; each verified with its own
  `python <sandbox>\tools\card_cost.py --check`):
  - `ic_sandbox_tuneA`: `ind_doctrine_1` Run the Line without `extra_processing`
    (T-1) -> check passed.
  - `ic_sandbox_tuneC`: `ind_doctrine_1` Run the Line without `draw_cards` ->
    check passed.
  - `ic_sandbox_candC`: tuneA + Merchant Guild Brokerage 2 -> check passed.
  - `ic_sandbox_candE`: tuneA + Street Tax damage 1 (T-2) -> check passed.
  - `ic_sandbox_bot`: temp copy with crude `HeuristicBot` new-op scoring
    (sensitivity only) -> check/import passed.
- Summarizer `C:\Users\Andrew\AppData\Local\Temp\opencode\summarize_sims.py`:
  Wilson 95% CIs and matchup matrix formatting for the JSON outputs
  (`sim_current_g8.json`, `sim_tier1_20_g8.json`, `sim_tier1_30_g8.json`,
  `sim_tier1_40_g8.json`, `sim_v_*.json`, `sim_p_*.json`, `sim_tune*.json`,
  `sim_cand*.json`, `sim_t40_*.json`).

### Simulation command pattern

```powershell
$godot = 'C:\Users\Andrew\iron-charter\.tools\godot\Godot_v4.8-stable_win64_console.exe'
& $godot --headless --path 'C:\Users\Andrew\AppData\Local\Temp\opencode\ic_sandbox' `
  --script res://tools/starter_sim.gd -- `
  --config 'C:\Users\Andrew\AppData\Local\Temp\opencode\config_tier1_40.json' `
  --games 8 --seed 1000 --bot heuristic --max_actions 1500 `
  --out 'C:\Users\Andrew\AppData\Local\Temp\opencode\sim_tier1_40_g8.json'
```

Each configuration ran 20 ordered cross-faction pairings x 8 games + 5 mirror
pairings x 8 games = 200 matches, 0 errors, 0 draws. Tuning/patched-bot variants
used the same command with their sandbox path and config; the summaries in §3
are reproducible from the JSON outputs above with the same seeds.
