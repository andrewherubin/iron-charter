# Iron Charter - Starter, Deckbuilding, and Progression Balance Spike

Status: **Spike report - Proposed recommendations and Unresolved designer questions.**
Not an accepted rules change and not implemented in the repository. This report
supersedes nothing; it extends `docs/starter-deck-balance-analysis.md`,
`docs/singleplayer-progression-design.md`, the concurrent
`docs/balance-spikes/metrics-and-framework.md` (statistics/CI framework), and
`docs/balance-spikes/deck-space-and-sampling.md` (shared deck-space generator/
evaluator, Workflow A starter derivation and Workflow B unfair-deck audit) with
a larger deterministic simulation sample and deck/format/progression-specific
balance requirements.

Snapshot: worktree `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_starters`
(clean detached snapshot of `main` at **`f6d064a`**, "Merge pull request #150 from
andrewherubin/feat/core-mechanics-depth", 2026-12-27). No existing file in the
main repository was modified by this spike; the only repository change is the
new deliverable
`docs/balance-spikes/starters-and-deckbuilding.md`. All experimental scripts,
sandboxes, configs, logs, and simulation outputs live under
`C:\Users\Andrew\AppData\Local\Temp\opencode` (see §7).

## 0. Classification key

Labels follow `DECISIONS.md` §0 and use local IDs (`SD-P*`, `SD-U*`) only until
designer acceptance assigns real IDs:

| Label | Meaning here |
| --- | --- |
| **Established / Accepted** | Fixed by accepted rules or designer directives: 40-card Standard deck, `max_copies` 4, shared tier caps 20/12/8, primary-only ≥20, secondary-only ≤12, dual ≤8, primary-only Leader/Doctrine, 30 life/5-card opening hand/no mulligan/first player skips first draw (P-03/P-04/P-16, `GAME_RULES.md` §2, §4.6). |
| **Designer brief** | 2026-12-27 direction (P-17/U-14 / D1-D5): tier_1-only starter per faction with 1 Leader + 1 Doctrine, balanced starters, solo unlock progression, coalition starter unlock. |
| **Proposed** | Concrete recommendation of this spike; safe to implement behind data/formats/config where practical, stays Proposed until accepted and post-change simulations pass. |
| **Unresolved** | Question needing designer input; local IDs `SD-U1..SD-U12`. |
| **Implementation choice / snapshot** | Technical detail or temporary experiment harness detail, not a designer decision. |

> **Snapshot caveat (unchanged from prior analysis):** the five core mechanics
> (tokens, Shield, Debt, Pin, Graveyard recovery) and the solo/starter design
> are implemented/documented as **Proposed** pending designer confirmation
> (`DECISIONS.md` I-48, P-17; `GAME_RULES.md` §10.6). They are used as the
> snapshot baseline here. If the designer rejects or changes any of them, every
> tier_1/leader/doctrine/ladder conclusion below must be re-run.
>
> **Cross-snapshot note:** the parallel deck-space spike
> (`docs/balance-spikes/deck-space-and-sampling.md`) is pinned to a later commit
> `dde4cc4` that already includes I-49 (Spare Parts condition fix), I-50
> (`solo_starter` format) and an expanded `HeuristicBot`. Our experiments remain
> pinned to `f6d064a`, where the bot has no scoring for the five new ops and no
> `solo_starter` file exists; §3.5–§3.6 align our starter/audit approach with
> that report's Workflow A/B, and all simulation numbers below must be
> re-baselined after those later changes land (see §6).

---

## 1. Current state and objective content/model statistics

### 1.1 Rules and validation facts that constrain deckbuilding

- **Every non-Leader card is tiered** (`tiers.json`, P-16/`GAME_RULES.md` §4.6):
  `tier_1` Line (rank 1, shared cap **20**, ratio **1.0x**), `tier_2` Specialist
  (rank 2, shared cap **12**, ratio **1.2x**), `tier_3` Elite (rank 3, shared cap
  **8**, ratio **1.4x**), `leader` Leader (rank 4/highest, cap 1, ratio **1.6x**).
  Tier names/caps/ratios remain provisional content values (U-13).
- **The Standard shared tier caps are an exact quota, not merely ceilings.**
  The three non-Leader caps sum to 20 + 12 + 8 = 40 = Standard deck size. Because
  every 40-card Standard deck must contain at most 20/12/8 cards of each tier and
  must contain exactly 40 cards, **every legal 40-card Standard deck must contain
  exactly 20 `tier_1` + 12 `tier_2` + 8 `tier_3` cards**. Consequences:
  - the coalition/mono "faction mix" limits (primary ≥20, secondary ≤12, dual ≤8)
    operate *inside* fixed tier quotas; dual cards must displace cards of their
    own tier;
  - any future U-13 retune must keep the non-Leader cap sum ≥ deck size or
    Standard becomes unbuildable; if the sum is >40 the caps become real ceilings
    and the 20/12/8 quota invariant disappears;
  - the current mono Standard deck (4 copies of all 10 faction cards) and the
    base coalition deck both hit 20/12/8 exactly.
- **Format legality gap (Unresolved SD-U1):** Standard also enforces
  `max_copies` 4, so five `tier_1` cards × 4 copies = 20 cards cannot make a
  40-card tier_1-only deck. A tier_1-only 40-card starter needs either a new
  format with `tier_1` cap 40 and max 8 copies (the Proposed `solo_starter`
  format, SP-P1/P-17), a 30/20-card starter exception, or expansion of the
  tier_1 pool. `data/formats/standard.json` has only `size`,
  `max_copies`, `min_primary_only`, `max_secondary_only`, `max_dual_faction`;
  `format.schema.json` rejects extra fields (`additionalProperties: false`).
  `src/core/deck_validation.gd` reads tier caps only from `tiers.json` and one
  global `max_copies`, so per-format caps/allowed tiers are not expressible yet
  (SP-P1 notes this; temp sandbox patch described in §2.1).
- **Starter files today** (`data/decks/<faction>_starter.json`): 40 cards, 4
  copies of all 10 faction cards (20/12/8), `_leader_1` + `_doctrine_1`; all five
  are legal Standard decks. The solo design proposes moving them to
  `<faction>_standard.json` and making `<faction>_starter.json` tier_1-only 8×5
  under `solo_starter`; neither is implemented in this snapshot.
- **Content counts:** 5 factions, 50 cards (10/faction = 5 `tier_1`, 3 `tier_2`,
  2 `tier_3`), 10 Leaders (2/faction), 10 Doctrines (2/faction), 15 keywords
  (3/faction), 2 tokens, 1 format, 5 starter decks. `tools/card_cost.py --check`
  and `tools/validate_content.py --fixtures` pass on the snapshot.

### 1.2 Tier cost-model efficiency spread (objective)

Model: `points_per_mana` 2.5, tier ratios 1.0/1.2/1.4 (Leader 1.6), integer mana
value = `ceil(points / (2.5 × ratio))`. `eff` = model points / printed mana
value; `gap` = points − allowed ceiling (2.5 × ratio × MV); negative gap is
rounding waste (card gets fewer points than its mana bucket allows).

| Tier | Cards | Cap | Ratio | Allowed eff (pts/MV) | Mean eff | Min eff | Max eff | Mean gap | Sum of negative gaps |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `tier_1` | 25 | 20 | 1.0 | 2.50 | **2.06** | 1.50 (`ind_card_03`) | 2.50 (`mil_card_02`) | −0.85 | −21.28 |
| `tier_2` | 15 | 12 | 1.2 | 3.00 | **2.29** | 1.62 (`und_card_07`) | 2.88 (`gov_card_06`) | −1.73 | −25.91 |
| `tier_3` | 10 | 8 | 1.4 | 3.50 | **2.93** | 2.45 (`ind_card_10`) | 3.30 (`gov_card_09`) | −1.48 | −14.77 |

Findings:

1. **Realized efficiency is much lower than the nominal ratio ceilings and is
   not evenly spaced.** Realized mean points/MV ratio is roughly
   **1.00 : 1.11 : 1.42** (`tier_1` : `tier_2` : `tier_3`), not 1.0 : 1.2 : 1.4.
   `tier_2` captures only ~+11% over `tier_1` on average; its large negative gaps
   (mean −1.73) mean the 1.2x ratio often does not buy an earlier mana breakpoint
   compared with `tier_1`. If the designer wants tier efficiency to be felt as a
   deckbuilding incentive (U-13), the `tier_2` weight/ratio or card point totals
   need review — or accept that tier_2's value is card quality/utility, not raw
   points.
2. **No card exceeds its tier ceiling** (all gaps ≤ 0), because the cost model
   derives MV from points with `ceil`. The invariant "`points <= points_per_mana
   × ratio × mv` for every card/Leader" holds today and should be a permanent
   cost-model invariant.
3. **Per-faction tier_1 model totals do not track simulated strength** (see §2):
   Government has the highest tier_1 model total (195.50 per 40-card 8×5
   starter) and Industry the lowest (164.46), yet Industry is the dominant
   starter in simulation and Government is weak. Model points are a pricing
   consistency check, not a win-probability estimator.
4. **Cheap cards can be at ceiling** (e.g. Street Peddler and Cutpurse 2.50 at
   MV2; Formation Drummer 2.50 at MV3; Clerk of Edicts 2.50), while many 1–2 MV
   utility cards have large gaps (Fabrication Yard −2.00, Merchant Guild −2.00,
   Ambush Volley −2.00, Night Raid −1.92).

#### Tier_1 card table (all 25 legal starter cards)

| Faction | Card | Type | Cost | MV | Points | Pts/MV | Gap | Keywords / abilities |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| Faction | Card | Type | Cost | MV | Points | Pts/MV | Gap | Keywords / abilities |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| industry | `ind_card_01` Foundry Apprentice | unit | 2g+1I | 3 | 7.00 | 2.33 | -0.50 | overclock1 / - |
| industry | `ind_card_02` Assembly Worker | unit | 2g+1I | 3 | 6.65 | 2.22 | -0.85 | - / static:Assembly Line(None) |
| industry | `ind_card_03` Fabrication Yard | infrastructure | 1g+1I | 2 | 3.00 | 1.50 | -2.00 | retrofit1 / - |
| industry | `ind_card_04` Automated Turret | operation | 1I | 1 | 2.00 | 2.00 | -0.50 | - / triggered:Sentry Guns(attacked) |
| industry | `ind_card_05` Spare Parts | operation | 1I | 1 | 1.91 | 1.91 | -0.59 | - / triggered:Salvage Line(unit_destroyed) |
| military | `mil_card_01` Vanguard Scout | unit | 1g+1M | 2 | 4.44 | 2.22 | -0.56 | - / triggered:Vanguard Lead(attack_declared) |
| military | `mil_card_02` Formation Drummer | unit | 2g+1M | 3 | 7.50 | 2.50 | +0.00 | formation1 / - |
| military | `mil_card_03` Forward Command Post | infrastructure | 1g+1M | 2 | 4.50 | 2.25 | -0.50 | formation1 / - |
| military | `mil_card_04` Ambush Volley | operation | 1g+1M | 2 | 3.00 | 1.50 | -2.00 | - / triggered:Crossfire(attacked) |
| military | `mil_card_05` Counterattack | operation | 1g+1M | 2 | 3.64 | 1.82 | -1.36 | - / triggered:Answer the Horn(attacked) |
| commerce | `com_card_01` Street Peddler | unit | 1g+1C | 2 | 5.00 | 2.50 | +0.00 | dividend1 / - |
| commerce | `com_card_02` Factor | unit | 2g+1C | 3 | 7.00 | 2.33 | -0.50 | dividend1 / - |
| commerce | `com_card_03` Merchant Guild | infrastructure | 1g+1C | 2 | 3.00 | 1.50 | -2.00 | brokerage1 / - |
| commerce | `com_card_04` Fine Print | operation | 1g+1C | 2 | 3.94 | 1.97 | -1.06 | - / triggered:Hidden Clause(attacked) |
| commerce | `com_card_05` Liquidation | operation | 1C | 1 | 2.33 | 2.33 | -0.17 | - / triggered:Sell the Assets(unit_destroyed) |
| government | `gov_card_01` Tax Collector | unit | 2g+1G | 3 | 7.00 | 2.33 | -0.50 | levy1 / - |
| government | `gov_card_02` Clerk of Edicts | unit | 2g+1G | 3 | 7.50 | 2.50 | +0.00 | garrison1 / - |
| government | `gov_card_03` Public Works | infrastructure | 1g+1G | 2 | 3.50 | 1.75 | -1.50 | fortify1 / - |
| government | `gov_card_04` Curfew | operation | 1G | 1 | 2.24 | 2.24 | -0.26 | - / triggered:Lock the Gates(attacked) |
| government | `gov_card_05` Audit | operation | 1g+1G | 2 | 4.20 | 2.10 | -0.80 | - / triggered:Review the Books(attacked) |
| underworld | `und_card_01` Cutpurse | unit | 1g+1U | 2 | 5.00 | 2.50 | +0.00 | poison1 / - |
| underworld | `und_card_02` Gutter Guide | unit | 2g+1U | 3 | 7.00 | 2.33 | -0.50 | exploit1 / - |
| underworld | `und_card_03` Smuggler's Den | infrastructure | 1g+1U | 2 | 3.00 | 1.50 | -2.00 | exploit1 / - |
| underworld | `und_card_04` Night Raid | operation | 1g+1U | 2 | 3.08 | 1.54 | -1.92 | - / triggered:Fade into the Dark(attacked) |
| underworld | `und_card_05` Street Tax | operation | 1g+1U | 2 | 3.80 | 1.90 | -1.20 | - / triggered:Shake Down the Block(turn_started) |

### 1.3 Faction card-type curves and coverage

All five factions have **identical structural curves** in the snapshot (a good
structural baseline):

| Scope | Unit | Infrastructure | Operation | Directive | Tier split |
| --- | ---: | ---: | ---: | ---: | --- |
| Per faction, all 10 cards | 4 | 2 | 2 | 2 | 5 `tier_1` / 3 `tier_2` / 2 `tier_3` |
| Per faction, `tier_1` only (5 cards) | 2 | 1 | 2 | 0 | 5 `tier_1` |
| Per faction, `tier_2` only (3 cards) | 1 | 1 | 0 | 1 | 3 `tier_2` |
| Per faction, `tier_3` only (2 cards) | 1 | 0 | 0 | 1 | 2 `tier_3` |
| 40-card tier_1 starter (8×5) | 16 | 8 | 16 | 0 | 40 `tier_1` |
| 40-card Standard / base coalition (4x each) | 16 | 8 | 8 | 8 | 20/12/8 |
| Auto-deck k=1..4 | varies by fill | | | | see §1.6 |

Structural limitations of the `tier_1` pool (snapshot facts, not all bugs):

- **No `tier_1` Directives** (all 10 Directives are tier_2/tier_3); starter
  decks have no one-shot spell effects.
- **No `tier_1` effect destroys a permanent or removes an Infrastructure/
  Operation** (`destroy_permanent` appears only at tier_2/tier_3; only
  `und_card_04` bounces a unit and `gov_card_05` discards from hand). Stacked
  Street Tax / Public Works have no tier_1 main-deck answer.
- **No unconditional removal at tier_1**: all 10 tier_1 Operations are triggered
  traps/upkeep effects (`attacked`, `unit_destroyed`, `turn_started`) — reactive
  by design.
- **No tier_1 Pin** (`pin_unit` is Military tier_2 `mil_card_08` only).
- The tier_1 effect mix is otherwise symmetric in structure: each faction has
  one keyworded unit/body pair, one infrastructure, and two triggered Operations.

### 1.4 Starter recipes: model totals

Current all-tier Standard list (4 copies × 10 cards) vs uniform tier_1 recipes
(`k × 5` cards, all five `tier_1` cards at `k` copies):

| Recipe | Faction totals (Industry / Military / Commerce / Government / Underworld) | Size | Weighted pts/MV by faction (I/M/C/G/U) |
| --- | --- | ---: | --- |
| Current 4×10 Standard (`current_4x10`) | 246.97 / 238.06 / 229.82 / 272.45 / 234.86 | 40 | 2.375 / 2.381 / 2.498 / 2.523 / 2.349 |
| Tier_1 4×5 (`20`) | 82.23 / 92.31 / 85.07 / 97.75 / 87.51 | 20 | 2.056 / 2.098 / 2.127 / 2.222 / 1.989 |
| Tier_1 6×5 (`30`) | 123.34 / 138.47 / 127.61 / 146.62 / 131.26 | 30 | same per-card averages |
| Tier_1 8×5 (`40`) | 164.46 / 184.63 / 170.15 / 195.50 / 175.01 | 40 | same per-card averages |

Observations:

- Uniform tier_1 recipes are linear in deck size: 30-card values are 75% of 40;
  20-card values are 50%. All five factions keep the same copy ratio (5 distinct
  cards), so recipe symmetry is preserved across sizes.
- Faction tier_1 model spread is ~19% (Industry 164.46 vs Government 195.50 at
  40). Government's premium comes largely from Clerk of Edicts (7.50) and Public
  Works (3.50) and Levy/Garrison keyword pricing; simulation says it is not
  converted into wins (see §2).
- Opening-hand consistency for a specific card, hypergeometric P(≥1 copy in
  opening 5): **40 cards/8 copies 69.4%**, 40/6 57.7%, 40/4 42.7%, 40/3 33.8%;
  30/6 70.2%; 20/4 71.8%. Copy density is nearly identical across 40×8, 30×6,
  and 20×4 for the first copy; the real difference between sizes is deck-out
  timing (see §2).

### 1.5 Leaders and Doctrines (objective inputs)

- 2 Leaders and 2 Doctrines per faction = 4 independent pairings per faction,
  20 pairings total; U-03 current provisional rule is full independence.
- Leader model points at `leader` 1.6x ratio range 9.01 (Spymaster) to 15.20
  (Chancellor of Works); Doctrines are not fully priced by the model (activated
  ability floor 0.50 points; persistent effects not in the `--check` gate except
  raw report). Table of all 20 combos (raw sums for transparency; **not** a power
  ranking):

| Faction | Leader | Doctrine | Leader pts | Doctrine persist raw | Doctrine act raw | Raw sum |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| industry | `ind_leader_1` Foreman Halden | `ind_doctrine_1` Assembly Line | 12.07 | 0.55 | 3.60 | 16.22 |
| industry | `ind_leader_1` Foreman Halden | `ind_doctrine_2` Industrial Consolidation | 12.07 | 0.55 | 5.67 | 18.29 |
| industry | `ind_leader_2` Artificer Prime | `ind_doctrine_1` Assembly Line | 15.00 | 0.55 | 3.60 | 19.15 |
| industry | `ind_leader_2` Artificer Prime | `ind_doctrine_2` Industrial Consolidation | 15.00 | 0.55 | 5.67 | 21.22 |
| military | `mil_leader_1` Marshal Vance | `mil_doctrine_1` Combined Arms Command | 14.15 | 1.65 | 3.60 | 19.40 |
| military | `mil_leader_1` Marshal Vance | `mil_doctrine_2` Fire Superiority | 14.15 | 0.55 | 3.53 | 18.23 |
| military | `mil_leader_2` Captain of the Vanguard | `mil_doctrine_1` Combined Arms Command | 11.00 | 1.65 | 3.60 | 16.25 |
| military | `mil_leader_2` Captain of the Vanguard | `mil_doctrine_2` Fire Superiority | 11.00 | 0.55 | 3.53 | 15.08 |
| commerce | `com_leader_1` Chief Factor Marlow | `com_doctrine_1` Open Ledger | 11.30 | 1.54 | 5.30 | 18.14 |
| commerce | `com_leader_1` Chief Factor Marlow | `com_doctrine_2` Venture Capital | 11.30 | 1.15 | 3.73 | 16.18 |
| commerce | `com_leader_2` Trade Magnate | `com_doctrine_1` Open Ledger | 11.01 | 1.54 | 5.30 | 17.85 |
| commerce | `com_leader_2` Trade Magnate | `com_doctrine_2` Venture Capital | 11.01 | 1.15 | 3.73 | 15.89 |
| government | `gov_leader_1` High Magistrate | `gov_doctrine_1` Civic Administration | 14.65 | 1.44 | 3.77 | 19.86 |
| government | `gov_leader_1` High Magistrate | `gov_doctrine_2` Civil Defense | 14.65 | 0.55 | 2.44 | 17.64 |
| government | `gov_leader_2` Chancellor of Works | `gov_doctrine_1` Civic Administration | 15.20 | 1.44 | 3.77 | 20.41 |
| government | `gov_leader_2` Chancellor of Works | `gov_doctrine_2` Civil Defense | 15.20 | 0.55 | 2.44 | 18.19 |
| underworld | `und_leader_1` The Spymaster | `und_doctrine_1` Black Market | 9.01 | 1.54 | 3.41 | 13.96 |
| underworld | `und_leader_1` The Spymaster | `und_doctrine_2` Assassin's Guild | 9.01 | 0.55 | 3.29 | 12.85 |
| underworld | `und_leader_2` The Crime Lord | `und_doctrine_1` Black Market | 9.75 | 1.54 | 3.41 | 14.70 |
| underworld | `und_leader_2` The Crime Lord | `und_doctrine_2` Assassin's Guild | 9.75 | 0.55 | 3.29 | 13.59 |

Simulation evidence on Leader/Doctrine choices is in §2.3. The model cannot rank
Doctrines (e.g. Assembly Line raw activation 3.60 vs Industrial Consolidation
5.67, yet Assembly Line is much stronger in simulation before tuning; see §2.3).
Do not use raw model sums to choose starter Leaders/Doctrines.

### 1.6 Auto-deck progression (SP-P7) — objective properties

Proposed auto-deck for faction F at k unlocked non-`tier_1` cards (k = 0..5):
4 copies of each unlocked card in `(tier rank, card id)` order (`_06`→`_10`),
then fill the remaining `40 − 4k` slots with tier_1 cards in card-id order,
using 8 copies while slots remain then 4 for the remainder. Resulting copy
table (tier_1 cards `_01.._05`; non-tier_1 added in unlock order):

| k | Unlocked card (4x) | Tier_1 copies `_01.._05` | Tier totals (t1/t2/t3) | Type mix (U/I/O/D) |
| ---: | --- | --- | --- | --- |
| Faction | k | Unlocked added (4x) | Tier_1 copy fill | Tier mix | Type mix | Model pts | Avg pts/MV |
| --- | ---: | --- | --- | --- | --- | ---: | ---: |
| industry | 0 | - | 01:8, 02:8, 03:8, 04:8, 05:8 | 40/0/0 | 16/8/16/0 | 164.46 | 2.056 |
| industry | 1 | ind_card_06 | 01:8, 02:8, 03:8, 04:8, 05:4 | 36/4/0 | 20/8/12/0 | 194.83 | 2.118 |
| industry | 2 | ind_card_07 | 01:8, 02:8, 03:8, 04:4, 05:4 | 32/8/0 | 20/12/8/0 | 214.83 | 2.148 |
| industry | 3 | ind_card_08 | 01:8, 02:8, 03:4, 04:4, 05:4 | 28/12/0 | 20/8/8/4 | 218.97 | 2.190 |
| industry | 4 | ind_card_09 | 01:8, 02:4, 03:4, 04:4, 05:4 | 24/12/4 | 20/8/8/4 | 255.35 | 2.364 |
| industry | 5 | ind_card_10 | 01:4, 02:4, 03:4, 04:4, 05:4 | 20/12/8 | 16/8/8/8 | 246.97 | 2.375 |
| military | 0 | - | 01:8, 02:8, 03:8, 04:8, 05:8 | 40/0/0 | 16/8/16/0 | 184.63 | 2.098 |
| military | 1 | mil_card_06 | 01:8, 02:8, 03:8, 04:8, 05:4 | 36/4/0 | 20/8/12/0 | 212.07 | 2.209 |
| military | 2 | mil_card_07 | 01:8, 02:8, 03:8, 04:4, 05:4 | 32/8/0 | 20/12/8/0 | 216.07 | 2.251 |
| military | 3 | mil_card_08 | 01:8, 02:8, 03:4, 04:4, 05:4 | 28/12/0 | 20/8/8/4 | 211.27 | 2.201 |
| military | 4 | mil_card_09 | 01:8, 02:4, 03:4, 04:4, 05:4 | 24/12/4 | 20/8/8/4 | 233.27 | 2.333 |
| military | 5 | mil_card_10 | 01:4, 02:4, 03:4, 04:4, 05:4 | 20/12/8 | 16/8/8/8 | 238.06 | 2.381 |
| commerce | 0 | - | 01:8, 02:8, 03:8, 04:8, 05:8 | 40/0/0 | 16/8/16/0 | 170.15 | 2.127 |
| commerce | 1 | com_card_06 | 01:8, 02:8, 03:8, 04:8, 05:4 | 36/4/0 | 20/8/12/0 | 191.81 | 2.180 |
| commerce | 2 | com_card_07 | 01:8, 02:8, 03:8, 04:4, 05:4 | 32/8/0 | 20/12/8/0 | 198.05 | 2.251 |
| commerce | 3 | com_card_08 | 01:8, 02:8, 03:4, 04:4, 05:4 | 28/12/0 | 20/8/8/4 | 203.74 | 2.315 |
| commerce | 4 | com_card_09 | 01:8, 02:4, 03:4, 04:4, 05:4 | 24/12/4 | 20/8/8/4 | 227.74 | 2.475 |
| commerce | 5 | com_card_10 | 01:4, 02:4, 03:4, 04:4, 05:4 | 20/12/8 | 16/8/8/8 | 229.82 | 2.498 |
| government | 0 | - | 01:8, 02:8, 03:8, 04:8, 05:8 | 40/0/0 | 16/8/16/0 | 195.50 | 2.222 |
| government | 1 | gov_card_06 | 01:8, 02:8, 03:8, 04:8, 05:4 | 36/4/0 | 20/8/12/0 | 224.70 | 2.341 |
| government | 2 | gov_card_07 | 01:8, 02:8, 03:8, 04:4, 05:4 | 32/8/0 | 20/12/8/0 | 241.75 | 2.325 |
| government | 3 | gov_card_08 | 01:8, 02:8, 03:4, 04:4, 05:4 | 28/12/0 | 20/8/8/4 | 242.42 | 2.331 |
| government | 4 | gov_card_09 | 01:8, 02:4, 03:4, 04:4, 05:4 | 24/12/4 | 20/8/8/4 | 278.42 | 2.486 |
| government | 5 | gov_card_10 | 01:4, 02:4, 03:4, 04:4, 05:4 | 20/12/8 | 16/8/8/8 | 272.45 | 2.523 |
| underworld | 0 | - | 01:8, 02:8, 03:8, 04:8, 05:8 | 40/0/0 | 16/8/16/0 | 175.01 | 1.989 |
| underworld | 1 | und_card_06 | 01:8, 02:8, 03:8, 04:8, 05:4 | 36/4/0 | 20/8/12/0 | 203.83 | 2.123 |
| underworld | 2 | und_card_07 | 01:8, 02:8, 03:8, 04:4, 05:4 | 32/8/0 | 20/12/8/0 | 204.51 | 2.130 |
| underworld | 3 | und_card_08 | 01:8, 02:8, 03:4, 04:4, 05:4 | 28/12/0 | 20/8/8/4 | 213.19 | 2.221 |
| underworld | 4 | und_card_09 | 01:8, 02:4, 03:4, 04:4, 05:4 | 24/12/4 | 20/8/8/4 | 235.19 | 2.352 |
| underworld | 5 | und_card_10 | 01:4, 02:4, 03:4, 04:4, 05:4 | 20/12/8 | 16/8/8/8 | 234.86 | 2.349 |

Key objective properties (all verified programmatically):

1. **Legal by construction** for k=0..5 under the Proposed `solo` format (size
   40; per-card max 8 only for `tier_1`, 4 for `tier_2`/`tier_3`; tier caps
   40/12/8; primary-only 40). At k=5 the auto-deck equals the Standard 4×10
   faction deck exactly.
2. **Auto-deck is not "just add unlocks": each step also removes 4 copies of a
   specific tier_1 card.** k=1 cuts `_05` from 8→4, k=2 cuts `_04`, k=3 cuts
   `_03`, k=4 cuts `_02`, k=5 cuts `_01`. So unlock strength depends on what the
   new card replaces: e.g. k=1 in Industry replaces 4× Spare Parts (a token op
   the baseline bot cannot even set) with 4× Smelter Automaton. This coupling
   should be a named property in progression docs/tests, and explains why
   auto-deck power need not be monotonic.
3. **Model points are not monotonic across k** for every faction: e.g. Industry
   k=4 = 255.35 > k=5 = 246.97; Government k=4 = 278.42 > k=5 = 272.45;
   Underworld k=4 = 235.19 > k=5 = 234.86, because `_10` (a low-point Directive)
   replaces a `tier_1` card and `_09` already added the high-value Elite unit.
   Military, Commerce are monotonic. Escalation must therefore be tested in
   simulation + human playtest, not inferred from model points.
4. **Unlock order tautology:** card `_06` is always a `tier_2` Unit, `_07` tier_2
   Infrastructure, `_08` tier_2 Directive, `_09` tier_3 Unit, `_10` tier_3
   Directive for all five factions — symmetric across factions at the type level.
5. **Leader/Doctrine during the track:** SP-P5 sheet proposes `_doctrine_2`
   after step 3 and `_leader_2` after step 5. Because `_leader_2` unlocks only
   after the last step, the player's in-track Leader cannot be `_leader_2` at any
   step under an "unlocked-only" rule; only `_doctrine_2` can affect step 4/5
   (`swapdoc` policy in §2.6). SP-P7's wording "default to the `_2` pair" is
   ambiguous here (Unresolved SD-U9).

### 1.7 Coalition base decks (SP-P9) — objective properties

For ordered pair (P primary, S secondary), the Proposed base coalition deck is:
- 4 copies of P's 5 `tier_1` cards = 20 cards (`tier_1` quota),
- 4 copies of S's 3 `tier_2` cards = 12 cards (`tier_2` quota),
- 4 copies of P's 2 `tier_3` cards = 8 cards (`tier_3` quota),
- 0 dual cards (none exist in the 50-card pool),
- Leader/Doctrine = P's `_leader_1` + `_doctrine_1`.

All 20 ordered presets (10 unordered pairs × both orders) pass a programmatic
Standard legality check (40 cards, ≤4 copies/card, tier totals 20/12/8,
28 primary-only ≥20, 12 secondary-only ≤12, 0 dual ≤8, primary Leader/Doctrine).
Structural properties:

- **All 20 base coalition decks have the same type curve: 16 Unit / 8
  Infrastructure / 8 Operation / 8 Directive**, and the same 20/12/8 tier quota
  (28 primary / 12 secondary cards). Only which faction supplies which tier
  changes with order.
- **Order changes which tier identity each faction contributes:** primary
  contributes its tier_1 pool (20) + tier_3 Elites (8); secondary contributes its
  tier_2 Specialists (12). Model point range across the 20 presets is **227.85 to
  267.92** (avg/card 5.70 to 6.70).

| Primary | Secondary | Model pts | Avg pts/MV | Primary t1 pts | Sec t2 pts | Prim t3 pts | Legal |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| industry | military | 236.03 | 2.360 | 82.23 | 71.20 | 82.60 | True |
| military | industry | 249.00 | 2.394 | 92.31 | 82.14 | 74.55 | True |
| industry | commerce | 235.49 | 2.453 | 82.23 | 70.66 | 82.60 | True |
| commerce | industry | 241.30 | 2.413 | 85.07 | 82.14 | 74.08 | True |
| industry | government | 251.50 | 2.418 | 82.23 | 86.67 | 82.60 | True |
| government | industry | 267.92 | 2.481 | 97.75 | 82.14 | 88.03 | True |
| industry | underworld | 242.51 | 2.425 | 82.23 | 77.68 | 82.60 | True |
| underworld | industry | 239.33 | 2.301 | 87.51 | 82.14 | 69.68 | True |
| military | commerce | 237.52 | 2.474 | 92.31 | 70.66 | 74.55 | True |
| commerce | military | 230.36 | 2.400 | 85.07 | 71.20 | 74.08 | True |
| military | government | 253.53 | 2.438 | 92.31 | 86.67 | 74.55 | True |
| government | military | 256.99 | 2.471 | 97.75 | 71.20 | 88.03 | True |
| military | underworld | 244.54 | 2.445 | 92.31 | 77.68 | 74.55 | True |
| underworld | military | 228.39 | 2.284 | 87.51 | 71.20 | 69.68 | True |
| commerce | government | 245.83 | 2.458 | 85.07 | 86.67 | 74.08 | True |
| government | commerce | 256.44 | 2.564 | 97.75 | 70.66 | 88.03 | True |
| commerce | underworld | 236.84 | 2.467 | 85.07 | 77.68 | 74.08 | True |
| underworld | commerce | 227.85 | 2.373 | 87.51 | 70.66 | 69.68 | True |
| government | underworld | 263.46 | 2.533 | 97.75 | 77.68 | 88.03 | True |
| underworld | government | 243.86 | 2.345 | 87.51 | 86.67 | 69.68 | True |

- **Resource/processing constraint (not in the model):** players start with 1
  capacity in their primary faction and 0 in the secondary (`src/core/engine.gd`
  `_build_player`); capacity grows only via processing a mono-faction Unit or
  explicit `gain_resource_capacity`. A base coalition deck has **12 primary-only
  Units** (2 `tier_1` Unit cards ×4 = 8, plus 1 `tier_3` Unit card ×4 = 4), **4
  secondary-only Units** (the secondary's single `tier_2` Unit card ×4), and 0
  dual Units (16 Units total). To cast any secondary pip card, the player must
  first process secondary-faction Units (or gain secondary capacity from future
  dual/card effects). This makes the 12 secondary cards' castability dependent on
  processing decisions and is a key empirical question tested in §2.5. The
  simulation telemetry records primary/secondary processing and card plays.
- **No dual-faction content exists yet**, so P-11/P-17 dual limits (≤8) are
  untested in simulation; when dual cards exist, the exact quota arithmetic
  means they must displace same-tier cards, and coalition presets should be
  generated by a deterministic greedy builder validated by `DeckValidation`
  (SP design §7.3) rather than hand-authored 40-card lists.

---

## 2. Deterministic simulation evidence

### 2.1 Harness, method, and caveats

- **Engine path:** all matches use the sandbox copy of the real engine through
  `BatchRunner._prepare_match` / `_run_loop`, i.e. validated action protocol,
  invariant checks on every action, `HeuristicBot` over `PlayerView`/legal
  actions only, deterministic engine PRNG (`match_runner`/`pick` seeded from
  match seed), `max_actions` 1500 (smoke check 0 unfinished games).
- **Temp-only sandbox:** fresh copy of the worktree at
  `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_sandbox` (files `src/`,
  `data/`, `tools/`, `assets/`, `project.godot`; imported with Godot 4.8). The
  only source/rule-ish temp edits inside sandboxes are:
  1. new temp runner `tools/spike_runner.gd` (generalized from the prior
     `starter_sim.gd`: arbitrary entrants with mono/coalition decks, explicit or
     round-robin schedules with fixed seed starts, per-pairing telemetry
     including card plays, primary/secondary processing, tokens/shield/debt/
     pin/recover; no rules logic added);
  2. temp `src/core/deck_validation.gd` extension for two Proposed SP-P1 format
     fields: `allowed_tiers` and `max_copies_by_tier` (strictly additive; default
     behavior unchanged), used to validate `solo_starter`/`solo` ladders and
     8-copy tier_1 decks;
  3. content tuning copies `ic_spike_tuneA` (T-1 Assembly Line loses
     `extra_processing`), `ic_spike_tuneA_t2` (T-1 + T-2 Street Tax damage
     2→1), `ic_spike_tuneT3` (T-3 Civic Administration start Shield 3→2) —
     each passes its sandbox `tools/card_cost.py --check`; and
  4. `ic_spike_botS` with a crude temp-only `HeuristicBot` scoring patch for the
     five new ops (token count×14, Shield×9, Debt×7, Pin 22, recover×12;
     infrastructure deploy bonuses for Shield/token; pin in targeted potential)
     strictly for **bot sensitivity**, not a balance proposal.
  No content/rules/code file in the git worktree or main repo was edited.
- **Bot caveat (critical, unchanged from prior analysis):** the committed
  `HeuristicBot` at `f6d064a` still has **no scoring cases** for `create_token`,
  `gain_shield`, `add_debt`, `pin_unit`, or `recover_unit` in `_score_effect`
  (checked in `src/ai/heuristic_bot.gd`). Operations whose only effect is
  `create_token` (Industry Spare Parts, Military Counterattack) score 0 →
  `_score_set_operation` returns −10 → **never set**. Shield/Debt/Pin/recover
  effects likewise score 0. All baseline results below therefore understate
  token cards and Shield/Debt/Recover play; §2.4 quantifies the sensitivity with
  a patched bot. Treat all content tuning numbers as **exploratory until bot
  support lands** (SD-U7).
- **Statistics:** Wilson 95% CIs are reported for win rates; at n=128 cross
  faction games (our G=16 baseline), a 50% rate has 95% CI ≈ [41.4%, 58.6%];
  pooled two-bank n=256 → ±6.1 pts. Differences smaller than those are
  directional, not conclusive. Every variant comparison reuses the **same seed
  bank and exact seeds** as the baseline for matchups involving the changed
  faction, so variant rows are paired with baseline.
- **Reproduction check:** a G=8 (200-game, seed 1000) run of the new harness on
  the unchanged 40-card 8×5 `_1` baseline reproduced the prior analysis Row 4
  exactly: Industry 82.8% (53-11), Military 53.1% (34-30), Commerce 45.3%
  (29-35), Government 37.5% (24-40), Underworld 31.3% (20-44), cross avg turns
  15.01, cross first-player 56.3%, mirror first-player 62.5%, Government mirror
  3/8 deck-outs. This validates the new harness against the prior snapshot.

#### 2.1.1 Seed/schedule definitions (exact)

- **Five-faction round robin, `G` games per ordered pairing:** pairings are
  ordered `a` in `[industry, military, commerce, government, underworld]`, `b` in
  the same list with `b != a` (20 cross ordered pairings), then 5 mirrors `(a,a)`
  in the same order (25 pairings total). Pairing `p` (0..24) uses seeds
  `seed_base + p*G ... seed_base + p*G + G − 1`. Game `i` (0..G−1) in a pairing
  alternates first seat `i % 2` (seat 0 is entrant `a`, seat 1 is entrant `b`).
  Total games `25G` (20G cross + 5G mirror). Each faction plays `8G` cross games
  (4 opponents × 2 seat orders × G).
- **Paired variant schedule:** for a variant changing faction set `S`, only the
  ordered cross pairings `(a,b)` where `a ∈ S` or `b ∈ S` plus mirrors `(a,a)`
  for `a ∈ S` are simulated, each with `G=16` games and `seed_start =
  seed_base + p_index(a,b)*16` matching the baseline pairing exactly. Unchanged
  pairings are merged from the baseline JSON (seed/game counts asserted equal).
  This is mathematically identical to re-running the full round robin while
  preserving seed pairing at ~1/2–1/3 cost.
- **Baselines / variants / ladder seed banks:** see §7 for concrete seeds and
  sample counts.

### 2.2 Baseline starter packages and deck-size alternatives

All rows below are 1v1 cross non-mirror rates; each row is a full 25-pairing round robin (20 cross ordered pairings + 5 mirrors) with G=16 games per ordered pairing (400 games) unless noted; `tier1_40_pooled` pools two independent seed banks (800 games; 256 cross games per faction).

| Config | Seed | Industry | Military | Commerce | Government | Underworld | Spread | Cross 1st-player | Cross avg turns | Cross deck-outs | Mirror 1st-player | Mirror avg turns | Gov mirror |
| --- | --- | --- | --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: | ---: | --- |
| Tier_1 40 ×5 (8×5) baseline | 1000 | 77.3% (99-29) | 62.5% (80-48) | 41.4% (53-75) | 40.6% (52-76) | 28.1% (36-92) | 49.2 pts | 59.4% | 15.15 | 0/320 (0.0%) | 60.0% | 18.05 | 29.7 turns / 4/16 dout |
| Tier_1 40 ×5 baseline | 20261227 | 73.4% (94-34) | 57.8% (74-54) | 45.3% (58-70) | 46.1% (59-69) | 27.3% (35-93) | 46.1 pts | 57.5% | 15.17 | 1/320 (0.3%) | 52.5% | 17.19 | 27.1 turns / 3/16 dout |
| Tier_1 40 ×5 pooled | both | 75.4% (193-63) | 60.2% (154-102) | 43.4% (111-145) | 43.4% (111-145) | 27.7% (71-185) | 47.7 pts | 58.4% | 15.16 | 1/640 (0.2%) | 56.2% | 17.62 | 28.4 turns / 7/32 dout |
| Current 4×10 all-tier Standard starter | 1000 | 79.7% (102-26) | 45.3% (58-70) | 81.2% (104-24) | 32.0% (41-87) | 11.7% (15-113) | 69.5 pts | 56.9% | 14.25 | 1/320 (0.3%) | 56.2% | 18.38 | 31.4 turns / 3/16 dout |
| Tier_1 30 ×5 (6×5) | 1000 | 77.3% (99-29) | 63.3% (81-47) | 35.9% (46-82) | 46.9% (60-68) | 26.6% (34-94) | 50.8 pts | 57.2% | 15.13 | 20/320 (6.2%) | 61.3% | 17.31 | 25.9 turns / 6/16 dout |
| Tier_1 20 ×5 (4×5) | 1000 | 83.6% (107-21) | 71.9% (92-36) | 28.9% (37-91) | 59.4% (76-52) | 6.2% (8-120) | 77.3 pts | 54.7% | 14.42 | 109/320 (34.1%) | 58.8% | 15.32 | 20.6 turns / 16/16 dout |

Per-faction detail, pooled tier_1 40 baseline (n=256 cross games each, Wilson 95% CI):

| Faction | W-L | Cross WR [95% CI] | Avg turns | Deck-out losses | Tokens | Shield gained / absorbed | Debt added | Recovered |
| --- | --- | --- | ---: | ---: | ---: | --- | ---: | ---: |
| industry | 193-63 | 75.4% (193-63) [69.8,80.3] | 14.30 | 0 | 0 | 0 / 0 | 0 | 0 |
| military | 154-102 | 60.2% (154-102) [54.1,66.0] | 14.87 | 0 | 0 | 0 / 0 | 0 | 0 |
| commerce | 111-145 | 43.4% (111-145) [37.4,49.5] | 14.85 | 0 | 0 | 0 / 0 | 455 | 0 |
| government | 111-145 | 43.4% (111-145) [37.4,49.5] | 16.25 | 0 | 0 | 1947 / 2601 | 0 | 0 |
| underworld | 71-185 | 27.7% (71-185) [22.6,33.5] | 15.53 | 1 | 0 | 0 / 0 | 0 | 231 |

Two-bank stability for tier_1 40 baseline (same seeds each bank 400 games):

| Faction | Seed 1000 W-L (WR) | Seed 20261227 W-L (WR) | Two-bank same side of 50%? | Same side of 40–60 band? |
| --- | --- | --- | --- | --- |
| industry | 77.3% (99-29) | 73.4% (94-34) | yes | yes |
| military | 62.5% (80-48) | 57.8% (74-54) | yes | NO |
| commerce | 41.4% (53-75) | 45.3% (58-70) | yes | yes |
| government | 40.6% (52-76) | 46.1% (59-69) | yes | yes |
| underworld | 28.1% (36-92) | 27.3% (35-93) | yes | yes |

Pooled matchup matrix (row wins vs column across both seat orders and both seed banks; 64 games per unordered pair):

| Row faction wins vs → | Industry | Military | Commerce | Government | Underworld |
| --- | ---: | ---: | ---: | ---: | ---: |
| industry | - | 43-21 (67.2%) | 58-6 (90.6%) | 52-12 (81.2%) | 40-24 (62.5%) |
| military | 21-43 (32.8%) | - | 34-30 (53.1%) | 61-3 (95.3%) | 38-26 (59.4%) |
| commerce | 6-58 (9.4%) | 30-34 (46.9%) | - | 19-45 (29.7%) | 56-8 (87.5%) |
| government | 12-52 (18.8%) | 3-61 (4.7%) | 45-19 (70.3%) | - | 51-13 (79.7%) |
| underworld | 24-40 (37.5%) | 26-38 (40.6%) | 8-56 (12.5%) | 13-51 (20.3%) | - |

Pooled matchup extremes (all 10 unordered pairs, 64 games each):

| Faction A | Faction B | A wins | A WR [95% CI] |
| --- | --- | ---: | --- |
| commerce | government | 19-45 | 29.7% [19.9,41.8] |
| military | commerce | 34-30 | 53.1% [41.1,64.8] |
| military | underworld | 38-26 | 59.4% [47.1,70.5] |
| industry | underworld | 40-24 | 62.5% [50.3,73.3] |
| industry | military | 43-21 | 67.2% [55.0,77.4] |
| government | underworld | 51-13 | 79.7% [68.3,87.7] |
| industry | government | 52-12 | 81.2% [70.0,88.9] |
| commerce | underworld | 56-8 | 87.5% [77.2,93.5] |
| industry | commerce | 58-6 | 90.6% [81.0,95.6] |
| military | government | 61-3 | 95.3% [87.1,98.4] |

**Key findings from §2.2 (tier_1 40 baseline, two banks):**

- **Hard-band failures confirmed across both banks:** Industry is above 60% in
  both banks (77.3%, 73.4%; pooled 75.4% [69.8,80.3]) and Underworld is below
  40% in both banks (28.1%, 27.3%; pooled 27.7% [22.6,33.5]). Military is 62.5%
  in bank 1 but 57.8% inside the band in bank 2 (pooled 60.2%, CI [54.1,66.0])
  → not confirmed by two-bank same-side rule, but above the 45–55% target.
  Commerce and Government are both 43.4% pooled (inside 40–60% hard band, below
  45–55% target).
- **Matchup structure is extreme and non-transitive:** Government vs Military
  3–61 (4.7%), Commerce vs Industry 6–58 (9.4%), Government vs Industry 12–52
  (18.8%), Commerce vs Government 19–45 (29.7%) at the bottom; Commerce vs
  Underworld 56–8 (87.5%), Government vs Underworld 51–13 (79.7%), Industry vs
  Commerce 58–6 (90.6%), Industry vs Government 52–12 (81.2%), Industry vs
  Military 43–21 (67.2%) at the top. Only 3 of 10 unordered matchups are inside
  the 35–65% target (Military–Commerce 53.1%, Military–Underworld 59.4%,
  Industry–Underworld 62.5%); 6 of 10 have at least one side outside the 30–70%
  hard band (Industry–Commerce, Commerce–Government 29.7/70.3, Government–
  Underworld, Commerce–Underworld, Government–Industry, Military–Government).
  Fixing only faction averages will not fix these near-unwinnable matchups.
- **First-player:** cross first-player 58.4% pooled (bank1 59.4%, bank2 57.5%)
  is inside the 40–60% hard band but outside the 48–55% target; mirror
  first-player 56.2% pooled (bank1 60.0%, bank2 52.5%).
- **Pacing/deck-out:** cross deck-outs 1/640 (0.2%) is excellent for 40 cards
  (30-card 6.2%, 20-card 34.1%); average cross length 15.16 turns is inside
  8–16. But the **Government mirror is a hard pacing failure:** 29.7/27.1 turns
  (28.4 pooled) and 4/16 + 3/16 = 7/32 (21.9%) deck-outs, far above ≤16 turns /
  ≤5% deck-outs. Overall mirror deck-out rate 7/160 = 4.4% is just under 5%,
  carried almost entirely by Government mirrors.
- **Sizes:** 20-card 4×5 fails catastrophically on deck-out (34.1% cross, 16/16
  Government mirror deck-outs, 20.6 turns) and spread (77.3 pts; Underworld
  6.2%, Industry 83.6%). 30-card 6×5 fails deck-out >5% (6.2%), first-player
  mirror >60% (61.3%) and Government mirror pacing (25.9 turns, 6/16 douts)
  with no balance benefit over 40. 40-card is the only viable size among the
  three uniform recipes. The current 4×10 all-tier starters are severely
  imbalanced too (spread 69.5 pts; Commerce 81.2%, Industry 79.7%, Government
  32.0%, Underworld 11.7%).
- **Model points vs simulation:** Pearson correlation between 40-card starter
  model points and cross WR is **−0.31** for tier_1 40 and **−0.24** for
  current 4×10 (Government highest model, weak simulation; Industry lowest
  tier_1 model total, dominant simulation). Cost-model points are not a
  balance predictor; they are a pricing-consistency check only.

### 2.3 Leader/Doctrine and tuning variants (paired same-seed into tier_1 40 baseline seed 1000)

Each variant reruns only the ordered pairings involving the changed faction(s) with the **same seed positions** as the baseline (`seed_start = 1000 + p_index×16`), then merges with baseline pairings for unchanged factions (seed equality asserted in `analytics.merge_variant`). `*` marks the changed faction(s). Values are full merged standings, not standalone subset rates.

| Variant | Changed faction(s) | Ind | Mil | Com | Gov | Und | Changed-faction WR [95% CI] | Cross 1st | Cross avg turns | Gov mirror |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: | --- |
| Underworld leader -> Crime Lord (und_leader_2/BM) | underworld (base) | 75.0% (96-32) | 63.3% (81-47) | 32.0% (41-87) | 28.1% (36-92) | *51.6% (66-62) | 51.6% (66-62) [43.0,60.0] | 55.0% | 15.73 | 29.7 turns / 4/16 dout |
| T-1 Assembly Line drops extra_processing | industry (tuneA) | *68.0% (87-41) | 65.6% (84-44) | 44.5% (57-71) | 44.5% (57-71) | 27.3% (35-93) | 68.0% (87-41) [59.5,75.4] | 59.4% | 15.43 | 29.7 turns / 4/16 dout |
| T-1 + Underworld Crime Lord | industry, underworld (tuneA) | *64.1% (82-46) | 66.4% (85-43) | 35.2% (45-83) | 32.0% (41-87) | *52.3% (67-61) | industry: 64.1% (82-46) [55.5,71.9]; underworld: 52.3% (67-61) [43.7,60.8] | 56.2% | 16.04 | 29.7 turns / 4/16 dout |
| T-1 + Crime Lord + T-2 Street Tax 2->1 | industry, underworld (tuneA_t2) | *64.8% (83-45) | 71.1% (91-37) | 35.2% (45-83) | 32.0% (41-87) | *46.9% (60-68) | industry: 64.8% (83-45) [56.2,72.6]; underworld: 46.9% (60-68) [38.4,55.5] | 55.9% | 16.17 | 29.7 turns / 4/16 dout |
| Underworld Crime Lord + Assassin's Guild | underworld (base) | 78.1% (100-28) | 66.4% (85-43) | 31.2% (40-88) | 23.4% (30-98) | *50.8% (65-63) | 50.8% (65-63) [42.2,59.3] | 55.3% | 15.95 | 29.7 turns / 4/16 dout |
| Military leader -> Captain of the Vanguard | military (base) | 67.2% (86-42) | *70.3% (90-38) | 39.1% (50-78) | 44.5% (57-71) | 28.9% (37-91) | 70.3% (90-38) [61.9,77.5] | 60.6% | 14.55 | 29.7 turns / 4/16 dout |
| Commerce doctrine -> Venture Capital | commerce (base) | 55.5% (71-57) | 46.1% (59-69) | *98.4% (126-2) | 24.2% (31-97) | 25.8% (33-95) | 98.4% (126-2) [94.5,99.6] | 54.1% | 17.77 | 29.7 turns / 4/16 dout |
| Industry leader -> Artificer Prime | industry (base) | *75.8% (97-31) | 63.3% (81-47) | 43.8% (56-72) | 37.5% (48-80) | 29.7% (38-90) | 75.8% (97-31) [67.7,82.4] | 57.5% | 14.79 | 29.7 turns / 4/16 dout |
| Government leader -> Chancellor of Works | government (base) | 77.3% (99-29) | 62.5% (80-48) | 43.0% (55-73) | *37.5% (48-80) | 29.7% (38-90) | 37.5% (48-80) [29.6,46.1] | 56.9% | 15.43 | 28.9 turns / 1/16 dout |
| T-3 Civic Administration starts 2 Shield | government (tuneT3) | 78.9% (101-27) | 62.5% (80-48) | 41.4% (53-75) | *37.5% (48-80) | 29.7% (38-90) | 37.5% (48-80) [29.6,46.1] | 59.4% | 15.07 | 29.4 turns / 4/16 dout |

Changed-faction detail for variants (merged full tournament; 128 cross games for single changed faction, 256 for two):

| Variant | Faction | W-L [95% CI] | Avg turns | Deck-out losses | Tokens | Shield gain/absorb | Debt | Recovered |
| --- | --- | --- | ---: | ---: | ---: | --- | ---: | ---: |
| Underworld leader -> Crime Lord (und_leader_2/BM) | underworld | 51.6% (66-62) [43.0,60.0] | 16.90 | 0 | 0 | 0/0 | 0 | 132 |
| T-1 Assembly Line drops extra_processing | industry | 68.0% (87-41) [59.5,75.4] | 14.98 | 0 | 0 | 0/0 | 0 | 0 |
| T-1 + Underworld Crime Lord | industry | 64.1% (82-46) [55.5,71.9] | 15.14 | 0 | 0 | 0/0 | 0 | 0 |
| T-1 + Underworld Crime Lord | underworld | 52.3% (67-61) [43.7,60.8] | 16.92 | 0 | 0 | 0/0 | 0 | 134 |
| T-1 + Crime Lord + T-2 Street Tax 2->1 | industry | 64.8% (83-45) [56.2,72.6] | 15.21 | 0 | 0 | 0/0 | 0 | 0 |
| T-1 + Crime Lord + T-2 Street Tax 2->1 | underworld | 46.9% (60-68) [38.4,55.5] | 17.23 | 0 | 0 | 0/0 | 0 | 143 |
| Underworld Crime Lord + Assassin's Guild | underworld | 50.8% (65-63) [42.2,59.3] | 17.44 | 0 | 0 | 0/0 | 0 | 167 |
| Military leader -> Captain of the Vanguard | military | 70.3% (90-38) [61.9,77.5] | 13.23 | 0 | 0 | 0/0 | 0 | 0 |
| Commerce doctrine -> Venture Capital | commerce | 98.4% (126-2) [94.5,99.6] | 21.66 | 0 | 0 | 0/0 | 1345 | 0 |
| Industry leader -> Artificer Prime | industry | 75.8% (97-31) [67.7,82.4] | 13.39 | 0 | 0 | 0/0 | 0 | 0 |
| Government leader -> Chancellor of Works | government | 37.5% (48-80) [29.6,46.1] | 16.91 | 0 | 0 | 861/1159 | 0 | 0 |
| T-3 Civic Administration starts 2 Shield | government | 37.5% (48-80) [29.6,46.1] | 16.02 | 0 | 0 | 967/1166 | 0 | 0 |

Note: merged results replace only the pairing cells involving changed factions; unchanged pairing cells are copied from the baseline (same seeds). Telemetry columns are sums over all merged pairing cells for that faction (full tournament totals; token/Shield values may be low because the committed bot does not set token-only Operations or value Shield/Debt).

**Key findings from §2.3 (exploratory, single bank seed 1000, 128 cross games changed faction unless two-faction variant):**

- **No tested variant/package meets the starter hard bands.** Closest
  tournament spread is T-1 + Crime Lord (34.4 pts) but four factions remain
  outside 40–60%: Industry 64.1%, Military 66.4%, Commerce 35.2%, Government
  32.0% (Underworld 52.3% centered).
- **T-1** reduces Industry 77.3→68.0% (still >60%), raises Military/Commerce/
  Government slightly because they beat Industry more often, and leaves
  Underworld at 27.3%. **T-1 + Crime Lord** centers Underworld (52.3%) but
  leaves Commerce/Government at 35.2%/32.0%. **T-2** on top lowers Underworld
  52.3→46.9% as intended but pushes Military 66.4→71.1% (the Field becomes
  more favorable to Military when Underworld stops beating it).
- **Leader/Doctrine outliers:** Commerce Marlow + Venture Capital is
  **degenerate at 98.4% (126–2, CI [94.5,99.6])**; Military Captain of the
  Vanguard is **70.3%** (too strong); Underworld Crime Lord alone centers
  Underworld (51.6%) at Commerce/Government cost; Crime Lord + Assassin's Guild
  is 50.8% with a worse spread; Industry Artificer Prime 75.8% (neutral vs
  Halden 77.3%, so the Doctrine/engine is the Industry lever); Government
  Chancellor 37.5% and T-3 start-Shield-2 37.5% both fail to fix Government
  (and T-3 changes the Government mirror from 29.7 to 29.4 turns / 4→4 of 16
  deck-outs — no pacing fix).
- **Underworld Recover telemetry:** baseline Underworld recovers 231 Units
  across the two banks; Street Tax / Assassin's Guild recycling is active and
  contributes to game length/attrition but not enough to lift Underworld into
  band under Spymaster+Black Market.

### 2.4 Bot-update sensitivity (temp patched botS vs committed bot, same seed bank 1000, G=8 per ordered pairing = 200 games each)

| Faction | Committed bot baseline G=8 W-L (WR) | Patched-bot sensitivity G=8 W-L (WR) | Patched tokens | Patched Shield gain/absorb | Patched Debt | Patched recovered |
| --- | --- | --- | ---: | --- | ---: | ---: |
| industry | 82.8% (53-11) | 75.0% (48-16) | 84 | 0/0 | 0 | 0 |
| military | 53.1% (34-30) | 81.2% (52-12) | 292 | 0/0 | 0 | 0 |
| commerce | 45.3% (29-35) | 21.9% (14-50) | 0 | 0/0 | 374 | 0 |
| government | 37.5% (24-40) | 51.6% (33-31) | 0 | 606/750 | 0 | 0 |
| underworld | 31.2% (20-44) | 20.3% (13-51) | 0 | 0/0 | 0 | 45 |

Baseline G=8 aggregate: cross avg turns 15.01, cross first-player 56.2%, cross deck-outs 0/160, mirror first-player 62.5%, mirror avg turns 18.50, mirror deck-outs 3/40. Patched-bot aggregate: cross avg turns 14.46, cross first-player 56.2%, cross deck-outs 2/160, mirror first-player 65.0%, mirror avg turns 17.98, mirror deck-outs 4/40, errors 0.

The crude patch is deliberately not a proposed scoring policy; it demonstrates that the committed-bot balance conclusions (especially Military token strength and Commerce/Underworld evaluation) are not stable until `HeuristicBot` models the five new ops properly.

### 2.5 Coalition base presets (SP-P9) and mono Standard reference

**20 ordered base coalition presets** (10 unordered pairs × 2 orders), Standard rules, 20 entrants full round robin at G=2 per ordered pairing (380 cross ordered pairings + 20 mirrors = 400 pairings = **800 games**, seed bank 30000+, sharded 5 ways). Result: `completed=800`, `errors=0`, `draws=0`, cross avg turns 14.93, cross first-player 57.0% [53.4,60.5], cross deck-outs 1/760 (0.1%), mirror first-player 67.5%, mirror avg turns 15.55, mirror deck-outs 1/40.

Ordered preset standings (cross-only, 76 cross games each; Wilson 95% CI; `procP/S` = processed Units for primary/secondary resource; `playP/S` = cards played of primary/secondary faction):

| Rank | Preset (P pri / S sec) | Model pts | W-L | WR [95% CI] | Avg turns | D-out losses | procP/procS | playP/playS |
| ---: | --- | ---: | --- | --- | ---: | ---: | --- | --- |
| 1 | `com_pri_gov_sec` (commerce / government) | 245.83 | 57-19 | 75.0% [64.2,83.4] | 18.66 | 1 | 414/168 | 906/191 |
| 2 | `ind_pri_com_sec` (industry / commerce) | 235.49 | 56-20 | 73.7% [62.8,82.3] | 13.88 | 0 | 314/121 | 554/159 |
| 3 | `mil_pri_com_sec` (military / commerce) | 237.52 | 55-21 | 72.4% [61.4,81.2] | 15.24 | 0 | 368/124 | 425/139 |
| 4 | `ind_pri_gov_sec` (industry / government) | 251.50 | 51-25 | 67.1% [55.9,76.6] | 13.83 | 0 | 301/136 | 499/149 |
| 5 | `mil_pri_gov_sec` (military / government) | 253.53 | 49-27 | 64.5% [53.3,74.3] | 15.18 | 0 | 341/127 | 389/130 |
| 6 | `ind_pri_und_sec` (industry / underworld) | 242.51 | 46-30 | 60.5% [49.3,70.8] | 12.92 | 0 | 315/114 | 528/207 |
| 7 | `com_pri_und_sec` (commerce / underworld) | 236.84 | 45-31 | 59.2% [48.0,69.6] | 16.20 | 0 | 379/143 | 745/194 |
| 8 | `und_pri_com_sec` (underworld / commerce) | 227.85 | 45-31 | 59.2% [48.0,69.6] | 14.12 | 0 | 382/124 | 618/145 |
| 9 | `com_pri_ind_sec` (commerce / industry) | 241.30 | 42-34 | 55.3% [44.1,65.9] | 15.45 | 0 | 363/109 | 596/334 |
| 10 | `ind_pri_mil_sec` (industry / military) | 236.03 | 42-34 | 55.3% [44.1,65.9] | 13.18 | 0 | 317/101 | 513/174 |
| 11 | `gov_pri_com_sec` (government / commerce) | 256.44 | 41-35 | 53.9% [42.8,64.7] | 17.16 | 0 | 351/118 | 528/166 |
| 12 | `mil_pri_ind_sec` (military / industry) | 249.00 | 41-35 | 53.9% [42.8,64.7] | 14.16 | 0 | 306/116 | 407/172 |
| 13 | `com_pri_mil_sec` (commerce / military) | 230.36 | 37-39 | 48.7% [37.8,59.7] | 16.16 | 0 | 374/141 | 702/116 |
| 14 | `und_pri_gov_sec` (underworld / government) | 243.86 | 36-40 | 47.4% [36.5,58.4] | 14.63 | 0 | 345/143 | 622/146 |
| 15 | `mil_pri_und_sec` (military / underworld) | 244.54 | 28-48 | 36.8% [26.9,48.1] | 14.11 | 0 | 324/112 | 320/119 |
| 16 | `gov_pri_ind_sec` (government / industry) | 267.92 | 24-52 | 31.6% [22.2,42.7] | 16.01 | 0 | 293/95 | 428/226 |
| 17 | `gov_pri_und_sec` (government / underworld) | 263.46 | 19-57 | 25.0% [16.6,35.8] | 15.43 | 0 | 338/119 | 430/164 |
| 18 | `gov_pri_mil_sec` (government / military) | 256.99 | 18-58 | 23.7% [15.5,34.4] | 15.70 | 0 | 320/105 | 437/94 |
| 19 | `und_pri_ind_sec` (underworld / industry) | 239.33 | 18-58 | 23.7% [15.5,34.4] | 12.96 | 0 | 350/120 | 622/300 |
| 20 | `und_pri_mil_sec` (underworld / military) | 228.39 | 10-66 | 13.2% [7.3,22.6] | 13.58 | 0 | 363/112 | 595/28 |

Order spread (20 entrants): 13.2% to 75.0%. All 20 presets legal (runner errors 0); every preset completed all 76 cross games.
Secondary-resource telemetry across all 800 games: processed primary=6858, processed secondary=2448; primary-faction cards played=10864, secondary-faction cards played=3353 (23.6% of plays). Secondary cards played in every preset? yes

Unordered pair aggregation (both orders pooled; 152 cross games/pair; `direct order h2h` = wins of first-listed order vs reversed order in their direct pairings, 4 games: G=2 in each direction):

| Pair (A+B) | Pooled W-L | Pooled WR [95% CI] | A pri/B sec WR (pts) | B pri/A sec WR (pts) | Direct order h2h (A→B vs B→A) |
| --- | --- | --- | --- | --- | --- |
| industry+military | 83-69 | 54.6% [46.7,62.3] | 55.3% (236.0) | 53.9% (249.0) | 3-1 |
| industry+commerce | 98-54 | 64.5% [56.6,71.6] | 73.7% (235.5) | 55.3% (241.3) | 3-1 |
| industry+government | 75-77 | 49.3% [41.5,57.2] | 67.1% (251.5) | 31.6% (267.9) | 4-0 |
| industry+underworld | 64-88 | 42.1% [34.5,50.1] | 60.5% (242.5) | 23.7% (239.3) | 4-0 |
| military+commerce | 92-60 | 60.5% [52.6,67.9] | 72.4% (237.5) | 48.7% (230.4) | 3-1 |
| military+government | 67-85 | 44.1% [36.4,52.0] | 64.5% (253.5) | 23.7% (257.0) | 4-0 |
| military+underworld | 38-114 | 25.0% [18.8,32.4] | 36.8% (244.5) | 13.2% (228.4) | 1-3 |
| commerce+government | 98-54 | 64.5% [56.6,71.6] | 75.0% (245.8) | 53.9% (256.4) | 3-1 |
| commerce+underworld | 90-62 | 59.2% [51.3,66.7] | 59.2% (236.8) | 59.2% (227.8) | 3-1 |
| government+underworld | 55-97 | 36.2% [29.0,44.1] | 25.0% (263.5) | 47.4% (243.9) | 2-2 |

Pair-level pooled spread: 25.0% to 64.5%. Order-reversal direct h2h: ind>mil 3-1, ind>com 3-1, ind>gov 4-0, ind>und 4-0, mil>com 3-1, mil>gov 4-0, mil>und 1-3, com>gov 3-1, com>und 3-1, gov>und 2-2.

**Key findings from §2.5 coalition RR (exploratory, G=2 per ordered pairing):**

- **Legality/symmetry complete:** all 20 ordered base presets ran with 0 errors
  (800 games); all have the documented 28 primary / 12 secondary / 0 dual split
  and 20/12/8 tier quotas; secondary cards were played in every preset (3,353
  secondary-faction card plays = 23.6% of all card plays; 2,448 secondary
  resource processing events vs 6,858 primary). The SP-P9 recipe is technically
  playable; secondary resource access is not blocked in bot play.
- **Balance is far outside bands:** ordered preset cross WR spans **13.2%–75.0%**
  (76 games each; Wilson CI about ±11 pts); pair-pooled WR spans **25.0%–64.5%**
  (152 games/pair). Top: `com_pri_gov_sec` 75.0%, `ind_pri_com_sec` 73.7%,
  `mil_pri_com_sec` 72.4%. Bottom: `und_pri_mil_sec` 13.2%, `gov_pri_mil_sec`
  23.7%, `und_pri_ind_sec` 23.7%, `gov_pri_und_sec` 25.0%. Point estimates
  outside the provisional 30–70% ordered hard band need confirmation at larger
  G, but the direction matches the broken mono faction balance (Industry/
  Commerce strong; Government/Underworld weak).
- **Order matters strongly:** direct order-reversal head-to-head is decisive
  (3–1 or 4–0 for one order) in 9 of 10 pairs; only government+underworld is
  2–2. Largest reversals: industry+government
  (Ind primary 67.1% vs Gov primary 31.6%, direct 4–0), industry+underworld
  (60.5% vs 23.7%, direct 4–0), military+government (64.5% vs 23.7%, direct
  4–0). Primary (tier_1 + tier_3 + Leader/Doctrine) vs secondary (tier_2)
  power differences make order a major power lever, not a cosmetic choice.
- **Model points vs coalition order WR: Pearson r = −0.207**; the highest model
  total (`gov_pri_ind_sec`, 267.92) is 31.6% WR (rank 16), while
  `ind_pri_com_sec` (235.49) is 73.7% (rank 2). Again the model is not a power
  predictor.
- **Pacing:** cross avg turns 14.93, cross first-player 57.0% [53.4,60.5]
  (outside 48–55 target, inside 40–60 hard), mirror first-player 67.5%
  (27/40 — high; small sample), cross deck-outs 0.1%, mirror deck-outs 1/40.

**Coalition vs mono Standard reference** (each of 20 base coalition presets vs 5 mono Standard 4×10 decks, both directions, G=2 per ordered pairing = **400 games**, seed bank 40000+; exploratory, 20 games per coalition preset).

All coalitions vs all mono Standard: **175-225** = 43.8% [95% CI 39.0,48.6] (0 draws; completed errors 0).

| Mono Standard deck | vs all coalitions W-L | WR [95% CI] |
| --- | --- | --- |
| industry | 65-15 | 81.2% [71.3,88.3] |
| military | 38-42 | 47.5% [36.9,58.3] |
| commerce | 67-13 | 83.8% [74.2,90.3] |
| government | 40-40 | 50.0% [39.3,60.7] |
| underworld | 15-65 | 18.8% [11.7,28.7] |

Coalition preset vs mono record (20 games each; very small sample):

| Coalition preset | W-L vs mono | WR [95% CI] |
| --- | --- | --- |
| `com_pri_gov_sec` | 14-6 | 70.0% [48.1,85.5] |
| `ind_pri_mil_sec` | 14-6 | 70.0% [48.1,85.5] |
| `ind_pri_com_sec` | 12-8 | 60.0% [38.7,78.1] |
| `mil_pri_com_sec` | 12-8 | 60.0% [38.7,78.1] |
| `ind_pri_und_sec` | 12-8 | 60.0% [38.7,78.1] |
| `ind_pri_gov_sec` | 11-9 | 55.0% [34.2,74.2] |
| `mil_pri_gov_sec` | 10-10 | 50.0% [29.9,70.1] |
| `com_pri_ind_sec` | 10-10 | 50.0% [29.9,70.1] |
| `com_pri_und_sec` | 9-11 | 45.0% [25.8,65.8] |
| `gov_pri_com_sec` | 9-11 | 45.0% [25.8,65.8] |
| `mil_pri_ind_sec` | 9-11 | 45.0% [25.8,65.8] |
| `com_pri_mil_sec` | 9-11 | 45.0% [25.8,65.8] |
| `mil_pri_und_sec` | 8-12 | 40.0% [21.9,61.3] |
| `und_pri_com_sec` | 7-13 | 35.0% [18.1,56.7] |
| `und_pri_gov_sec` | 7-13 | 35.0% [18.1,56.7] |
| `gov_pri_ind_sec` | 6-14 | 30.0% [14.5,51.9] |
| `gov_pri_und_sec` | 5-15 | 25.0% [11.2,46.9] |
| `gov_pri_mil_sec` | 5-15 | 25.0% [11.2,46.9] |
| `und_pri_ind_sec` | 3-17 | 15.0% [5.2,36.0] |
| `und_pri_mil_sec` | 3-17 | 15.0% [5.2,36.0] |

**Key findings from coalition-vs-mono reference (exploratory, 400 games):** all
coalitions pooled win only **43.8%** [39.0,48.6] vs all mono Standard decks.
Mono Commerce 83.8% (67–13) and mono Industry 81.2% (65–15) dominate
coalitions; mono Underworld is 18.8% (15–65), Military 47.5%, Government 50.0%.
This reflects both the strength of full 4×10 mono packages (especially
Commerce/Industry) and the broken mono balance; it does not prove coalitions
are inherently weaker once core balance is fixed. Only 20 games per coalition
preset; treat as directional.

### 2.6 Solo ladder winnability and auto-deck progression

Heuristic-vs-heuristic solo proxy: player seat 0, simulated random first player (seeded `random_first_player`), **20 games per node**, 5 faction tracks × 7 nodes (steps 1–3 fixed policy; steps 4–5 fixed + swapdoc) = **700 games**, seed bank 500000+ (see `ladder_manifest.json`). Completed errors: **0**. Player deck = SP-P7 auto-deck at k = step−1; `fixed` = `_leader_1`/`_doctrine_1`; `swapdoc` = `_leader_1` + `_doctrine_2` from step 4 (milestone SP-P5 assumption). Opponent presets: step 1 starter L1D1, step 2 starter L2D1, step 3 Standard L1D1, step 4 Standard L2D2, step 5 mirror Standard L2D2.

| Player faction | Step | Policy | k | Opponent preset | Player W-L | WR [95% CI] | Avg turns | Deck-out P/O |
| --- | ---: | --- | ---: | --- | --- | --- | ---: | --- |
| industry | 1 | fixed | 0 | military starter_L1D1 | 14-6 | 70.0% [48.1,85.5] | 13.75 | 0/0 |
| industry | 2 | fixed | 1 | commerce starter_L2D1 | 19-1 | 95.0% [76.4,99.1] | 12.95 | 0/0 |
| industry | 3 | fixed | 2 | government standard_L1D1 | 9-11 | 45.0% [25.8,65.8] | 15.35 | 0/0 |
| industry | 4 | fixed | 3 | underworld standard_L2D2 | 19-1 | 95.0% [76.4,99.1] | 11.10 | 0/0 |
| industry | 4 | swapdoc | 3 | underworld standard_L2D2 | 16-4 | 80.0% [58.4,91.9] | 11.30 | 0/0 |
| industry | 5 | fixed | 4 | industry mirror_standard_L2D2 | 13-7 | 65.0% [43.3,81.9] | 11.20 | 0/0 |
| industry | 5 | swapdoc | 4 | industry mirror_standard_L2D2 | 8-12 | 40.0% [21.9,61.3] | 9.85 | 0/0 |
| military | 1 | fixed | 0 | commerce starter_L1D1 | 18-2 | 90.0% [69.9,97.2] | 12.95 | 0/0 |
| military | 2 | fixed | 1 | government starter_L2D1 | 20-0 | 100.0% [83.9,100.0] | 14.15 | 0/0 |
| military | 3 | fixed | 2 | underworld standard_L1D1 | 15-5 | 75.0% [53.1,88.8] | 12.85 | 0/0 |
| military | 4 | fixed | 3 | industry standard_L2D2 | 4-16 | 20.0% [8.1,41.6] | 12.80 | 0/0 |
| military | 4 | swapdoc | 3 | industry standard_L2D2 | 2-18 | 10.0% [2.8,30.1] | 10.70 | 0/0 |
| military | 5 | fixed | 4 | military mirror_standard_L2D2 | 11-9 | 55.0% [34.2,74.2] | 15.00 | 0/0 |
| military | 5 | swapdoc | 4 | military mirror_standard_L2D2 | 8-12 | 40.0% [21.9,61.3] | 13.95 | 0/0 |
| commerce | 1 | fixed | 0 | government starter_L1D1 | 2-18 | 10.0% [2.8,30.1] | 17.95 | 0/0 |
| commerce | 2 | fixed | 1 | underworld starter_L2D1 | 12-8 | 60.0% [38.7,78.1] | 14.25 | 0/0 |
| commerce | 3 | fixed | 2 | industry standard_L1D1 | 2-18 | 10.0% [2.8,30.1] | 11.20 | 0/0 |
| commerce | 4 | fixed | 3 | military standard_L2D2 | 17-3 | 85.0% [64.0,94.8] | 14.40 | 0/0 |
| commerce | 4 | swapdoc | 3 | military standard_L2D2 | 20-0 | 100.0% [83.9,100.0] | 13.75 | 0/0 |
| commerce | 5 | fixed | 4 | commerce mirror_standard_L2D2 | 0-20 | 0.0% [0.0,16.1] | 20.10 | 0/0 |
| commerce | 5 | swapdoc | 4 | commerce mirror_standard_L2D2 | 10-10 | 50.0% [29.9,70.1] | 29.55 | 0/0 |
| government | 1 | fixed | 0 | underworld starter_L1D1 | 14-6 | 70.0% [48.1,85.5] | 16.10 | 0/0 |
| government | 2 | fixed | 1 | industry starter_L2D1 | 7-13 | 35.0% [18.1,56.7] | 14.60 | 0/0 |
| government | 3 | fixed | 2 | military standard_L1D1 | 5-15 | 25.0% [11.2,46.9] | 15.10 | 0/0 |
| government | 4 | fixed | 3 | commerce standard_L2D2 | 0-20 | 0.0% [0.0,16.1] | 21.50 | 0/0 |
| government | 4 | swapdoc | 3 | commerce standard_L2D2 | 0-20 | 0.0% [0.0,16.1] | 18.75 | 0/0 |
| government | 5 | fixed | 4 | government mirror_standard_L2D2 | 19-1 | 95.0% [76.4,99.1] | 23.65 | 0/0 |
| government | 5 | swapdoc | 4 | government mirror_standard_L2D2 | 2-18 | 10.0% [2.8,30.1] | 29.55 | 0/0 |
| underworld | 1 | fixed | 0 | industry starter_L1D1 | 13-7 | 65.0% [43.3,81.9] | 15.20 | 2/0 |
| underworld | 2 | fixed | 1 | military starter_L2D1 | 7-13 | 35.0% [18.1,56.7] | 12.70 | 1/0 |
| underworld | 3 | fixed | 2 | commerce standard_L1D1 | 0-20 | 0.0% [0.0,16.1] | 15.05 | 0/0 |
| underworld | 4 | fixed | 3 | government standard_L2D2 | 3-17 | 15.0% [5.2,36.0] | 13.35 | 0/0 |
| underworld | 4 | swapdoc | 3 | government standard_L2D2 | 8-12 | 40.0% [21.9,61.3] | 15.05 | 0/0 |
| underworld | 5 | fixed | 4 | underworld mirror_standard_L2D2 | 7-13 | 35.0% [18.1,56.7] | 12.85 | 0/0 |
| underworld | 5 | swapdoc | 4 | underworld mirror_standard_L2D2 | 5-15 | 25.0% [11.2,46.9] | 12.70 | 0/0 |

Pooled by step across all five factions (100 games per cell where both policies exist; fixed policy shown for comparability):

| Step | Policy | Pooled W-L | Player WR [95% CI] | Avg turns |
| ---: | --- | --- | --- | ---: |
| 1 | fixed | 61-39 | 61.0% [51.2,70.0] | 15.19 |
| 2 | fixed | 65-35 | 65.0% [55.3,73.6] | 13.73 |
| 3 | fixed | 31-69 | 31.0% [22.8,40.6] | 13.91 |
| 4 | fixed | 43-57 | 43.0% [33.7,52.8] | 14.63 |
| 5 | fixed | 50-50 | 50.0% [40.4,59.6] | 16.56 |
| 4 | swapdoc | 46-54 | 46.0% [36.6,55.7] | 13.91 |
| 5 | swapdoc | 33-67 | 33.0% [24.6,42.7] | 19.12 |

Fixed-policy step means: step1=61.0%, step2=65.0%, step3=31.0%, step4=43.0%, step5=50.0%. Swapdoc steps 4/5: step4=46.0%, step5=33.0%. Step1→Step5 fixed change = -11.0 points.

Step 5 (mirror rival, fixed policy) by faction: industry 13-7 (65.0%); military 11-9 (55.0%); commerce 0-20 (0.0%); government 19-1 (95.0%); underworld 7-13 (35.0%).

Policy comparison on steps 4–5 (same opponents, paired by faction/step):

| Step | Fixed player doctrine | Swapdoc player doctrine | Δ (swapdoc − fixed) |
| ---: | --- | --- | ---: |
| 4 | 43-57 (43.0%) | 46-54 (46.0%) | +3.0 pts |
| 5 | 50-50 (50.0%) | 33-67 (33.0%) | -17.0 pts |

Card plays by auto-deck stage k (player side, summed across five factions; cards played ≥1 time shown; total plays in parentheses):

- k=0 (total 1085 plays): `com_card_04`×100, `und_card_04`×93, `com_card_05`×83, `und_card_02`×82, `gov_card_04`×66, `ind_card_04`×61, `ind_card_03`×60, `com_card_02`×59, `und_card_05`×55, `gov_card_02`×51
- k=1 (total 933 plays): `ind_card_03`×63, `ind_card_04`×61, `com_card_04`×61, `gov_card_04`×54, `mil_card_03`×49, `und_card_04`×49, `und_card_02`×48, `com_leader_1`×41, `com_card_06`×40, `mil_card_04`×34
- k=2 (total 866 plays): `ind_card_03`×72, `ind_leader_1`×42, `gov_card_02`×41, `und_card_02`×40, `und_leader_1`×38, `ind_card_02`×37, `und_card_04`×32, `ind_card_07`×31, `com_leader_1`×31, `und_card_05`×31
- k=3 (total 1810 plays): `und_leader_1`×92, `gov_card_02`×88, `gov_leader_1`×76, `gov_card_08`×74, `und_card_08`×70, `und_card_02`×68, `ind_leader_1`×64, `com_card_04`×62, `com_card_08`×62, `und_card_06`×61
- k=4 (total 2320 plays): `com_card_09`×134, `com_card_05`×114, `com_card_08`×104, `com_card_04`×102, `com_card_06`×84, `gov_card_08`×82, `gov_card_04`×80, `com_leader_1`×79, `gov_leader_1`×79, `und_card_08`×78

Unlocked-card uptake (plays in player track games at k ≥ unlock step; 5 factions; 20 games/faction per k, steps 4/5 include both policies):

| Unlock step | Card IDs (`_06`..`_10`) | Plays by faction (k of first availability onward) |
| ---: | --- | --- |
| 1 | `ind_card_06`, `mil_card_06`, `com_card_06`, `gov_card_06`, `und_card_06` | industry:98, military:66, commerce:188, government:112, underworld:135 |
| 2 | `ind_card_07`, `mil_card_07`, `com_card_07`, `gov_card_07`, `und_card_07` | industry:114, military:65, commerce:112, government:92, underworld:4 |
| 3 | `ind_card_08`, `mil_card_08`, `com_card_08`, `gov_card_08`, `und_card_08` | industry:105, military:38, commerce:166, government:156, underworld:148 |
| 4 | `ind_card_09`, `mil_card_09`, `com_card_09`, `gov_card_09`, `und_card_09` | industry:23, military:36, commerce:134, government:31, underworld:63 |
| 5 | `ind_card_10`, `mil_card_10`, `com_card_10`, `gov_card_10`, `und_card_10` | industry:0, military:0, commerce:0, government:0, underworld:0 |

Note: `_10` (unlock step 5) is never in the player's auto-deck during the track (maximum player k at step 5 is 4, because card `_10` unlocks only after winning step 5); it appears only in the post-track Standard 4×10 deck. `_06`–`_09` appear from their unlock step onward; `und_card_07` (Informant Ring) is played only 4 times across its eligible games (low bot uptake/utility flag).

**Key findings from section 2.6 solo ladder (heuristic proxy, 20 games/node, 0 errors):**

- **The SP-P6 ladder + SP-P7 auto-deck is not winnable/balanced as specified at this snapshot.** Pooled fixed-policy player WR by step is **61% -> 65% -> 31% -> 43% -> 50%** (100 games/step): step 2 is easier than step 1 (65% vs 61%) and step 3 is a severe difficulty cliff (31% [22.8,40.6]) exactly where the opponent switches from a starter to a full Standard 4x10 preset while the player still has only k=2 unlocked cards. Escalation is non-monotonic.
- **Brick nodes (<20% player WR) in this sample:** Government step 4 vs Commerce standard (0-20 = 0% under both policies), Commerce step 5 vs Commerce mirror with fixed `_1/_1` (0-20 = 0%), Underworld step 3 vs Commerce standard (0-20 = 0%), Military step 4 vs Industry standard (20% fixed / 10% swapdoc). Several other nodes sit in the 10-25% range (Commerce step 1 10%, Commerce step 3 10%, Government step 3 25%). These are below the Proposed 20% hard floor and far below the 35-65% target; even with n=20 per node and wide CIs, the pattern is consistent with the mono matchups (e.g., Government Standard is 32.0% vs Commerce 81.2% baseline) and the step-3 format cliff.
- **Step 5 mirror-rival is extremely faction-dependent** (fixed policy): Industry 65% (13-7), Military 55% (11-9), Commerce 0% (0-20), Government 95% (19-1), Underworld 35% (7-13). The opponent's `_leader_2`/`_doctrine_2` Standard loadout is sometimes much weaker (Government Civil Defense) or much stronger (Commerce Trade Magnate + Venture Capital) in the bot's hands. The ladder cannot be certified until these presets are tuned per faction.
- **Milestone Doctrine auto-swap policy is risky:** pooled step 5 swapdoc (`_doctrine_2` from step 4) is 33% vs fixed 50% (-17 pts); step 4 swapdoc is 46% vs fixed 43% (+3 pts). It is faction-dependent: Commerce step 5 goes 0% -> 50% with Venture Capital, while Government step 5 drops 95% -> 10% with Civil Defense. Do not auto-swap the player's Doctrine during the track without per-faction validation; keep `_doctrine_2` optional or expose per-faction recommended defaults in progression data.
- **Unlock uptake:** `_06`-`_09` are all played once available; `_10` is never playable in track auto-decks (only in post-track Standard lists) so step-5 reward value is untested in the track. `und_card_07` (Informant Ring) is nearly unused (4 plays across eligible games) - bot play-rate flag.
- **Ladder needs a difficulty-calibration redesign (not just card tuning):** use the shared generator/meta evaluator to pick legal opponent presets (or partial auto-deck opponents) per step whose measured win rate against the player's k-state sits near the target curve (e.g. early 60-70%, mid 50-60%, final 45-55%) with hard node floors 20% / 80% and no hidden seed rigging; record the chosen opponent deck/Leader/Doctrine as public progression data.

---

## 3. Structural balance requirements and Proposed gates

### 3.1 Structural invariants (hard content/validation gates; must always hold)

These are static/data/contract gates (fast, no simulation required to fail).
They implement the "symmetric recipe guarantees" and progress-coherence
requirements from P-17 / SP design §10.1 and extend them for generated decks.

| ID | Invariant | Proposed check / failure | Label |
| --- | --- | --- | --- |
| `S1` | **Starter recipe symmetry** | All five starters declare the same recipe id and match it: format, size 40, allowed tiers `tier_1`, copy rule, distinct card count (5), type curve (2U/1I/2O/0D for current pool, or documented recipe curve), 1 primary Leader + 1 primary Doctrine, mono-faction. Compare normalised deck signatures across factions; any deviation fails unless an explicit `starter_exception` record exists in DECISIONS with designer sign-off. | **Proposed** (extends SP §10.1.1) |
| `S2` | **Starter defaults/exception legality** | Each starter's Leader/Doctrine exists, belongs to primary faction, and is legal for the format. Default policy `<faction>_leader_1`/`<faction>_doctrine_1`; any exception (e.g. Underworld `und_leader_2`) must be declared in data and linked to a DECISIONS entry. | **Proposed** |
| `S3` | **Format expressiveness / Standard unchanged** | New `solo_starter`/`solo` formats declare `allowed_tiers`, `max_copies_by_tier`, per-format shared tier caps; Standard's existing fields and legal deck set remain byte-identical. `DeckValidation` is the single legality implementation; no balance script may override deck caps silently (temp overrides must be labelled). | **Proposed** |
| `S4` | **Tier-cap quota arithmetic** | For every 40-card format, `Σ shared caps (non-Leader) ≥ deck size`; with current 20+12+8=40 every Standard deck must hit exactly 20/12/8. Validator/generator asserts exact tier quotas for all authored Standard/coalition decks and reports if caps are retuned so quota becomes a ceiling. | **Proposed** (U-13) |
| `S5` | **Auto-deck legality/determinism** | For every faction and k=0..5 the auto-deck builder (shared constrained builder) returns exactly 40 cards; legal under `solo` per-tier caps (tier_1 ≤8/card, others ≤4/card; tier totals 40/12/8; mono primary only; unlocked cards only); k=0 equals the starter; k=5 equals the Standard 4×10 list; repeated generation identical; the fill rule (`_05` cut at k=1 … `_01` cut at k=5) is documented and tested. | **Proposed** |
| `S6` | **Coalition preset completeness/legality** | All 10 unordered pairs × both orders = 20 base presets exist; each validated by `DeckValidation` under Standard (40 cards, tier totals 20/12/8, primary-only ≥20, secondary-only ≤12, dual ≤8, ≤4 copies/card, primary-only Leader/Doctrine). Base builder uses the shared constrained generator; dual-premium upgrades (when M4 cards exist) generated by the documented greedy builder and validated; no hand-authored illegal preset. | **Proposed** |
| `S7` | **Unlock graph integrity** | Every non-`tier_1` card is a reward exactly once (25 rewards `_06.._10`), every `tier_1` card is in its starter only, every reward/opponent/format/Leader/Doctrine resolves, each faction track has one node per locked card with correct type/order, every milestone unlock (`_doctrine_2`, `_leader_2` if SP-P5) is reachable, pair unlocks grant both ordered presets, coalition tracks require matching order; graph acyclic; every node's player/opponent presets legal. | **Proposed** |
| `S8` | **Content coverage / cost-model invariants** | Every card, Leader, Doctrine, ability, op, trigger, scope, duration is exercised by `ScenarioProbe`; every content item is reachable in solo (starter, reward, milestone, or coalition unlock); per-faction counts/type curves match content policy; tier ratios strictly increasing (`tier_1 < tier_2 < tier_3 < leader`), highest tier is `leader`, only Leaders use `leader`; every card/Leader satisfies `points ≤ points_per_mana × ratio × mana_value` (cost check); `card_cost.py --check` passes. | **Proposed** (reuses existing tests) |
| `S9` | **Generated preset reproducibility** | Checked-in starter, Standard mono, coalition, and auto-deck presets equal the shared generator's deterministic output for current content + recipe + selection config (hash comparison); a hand edit or stale preset fails CI. Designer exceptions are inputs to the generator, not manual edits. | **Proposed** (new) |
| `S10` | **Tier_1 answer/coverage diagnostics** | Report a tier-by-effect "answer matrix" (removal/bounce for Unit/Infrastructure/Operation/Directive, Directives per tier, proactive vs reactive effects). Current snapshot: 0 tier_1 Directives, 0 tier_1 permanent answers, 0 tier_1 Pin. Not a failure by itself; flags designers when starter pool lacks counterplay (SD-U3). | **Proposed diagnostic** |

### 3.2 Empirical starter/ladder/coalition gates (Proposed; calibrated with companion framework spike)

Bands follow the companion `metrics-and-framework.md` recommendations:
hard bands are wide (confirmed across two independent banks, or CI exclusion on
adequate sample); tighter P-12 bands (`45–55%`, `35–65%`, `48–55%`) are
investigation targets. "Confirmed" below means two independent seed banks agree
on the same side of the band, or a pre-specified confirmation sample shows it
at adequate n; see §4.4.

| Area | Metric | Proposed hard band | Proposed target / investigation flag | Minimum sample (per entry) |
| --- | --- | --- | --- | --- |
| Starter round robin | Faction cross non-mirror WR | **40–60%** each (confirmed) | 45–55% | ≥128 cross games/faction/bank (G=16); release ≥320 pooled |
| Starter round robin | Unordered cross matchup | **30–70%** each (confirmed) | 35–65% | ≥40 decided/pair (G=16 two banks = 64) |
| Starter round robin | First-player WR (cross) | **40–60%** (confirmed) | 48–55% | ≥100 decided cross |
| Starter round robin | Mirror first-player WR | **40–60%** (confirmed) | 48–55% | ≥60 mirror decided |
| Starter round robin | Game length | avg cross **8–16** turns; mirror avg **8–16** (Government baseline currently fails) | 8–14; p90 ≤20 | ≥40 games |
| Starter round robin | Deck-out finishes | **≤5%** of all games in any bank | ≤2% cross, ≤5% mirrors | ≥40 games |
| Starter round robin | Leader/Doctrine/card skew | every Leader/Doctrine tested in package **20–80%** (confirmed; aligned companion); card controller WR **20–80** hard / 25–75 target at adequate sample | 30–70% Leader/Doctrine; card diagnostics ranked | Leader/Doctrine ≥24 games/bank; card ≥40 played games |
| Starter integrity | Errors/unfinished/invariants/replay | **0** (hard) | - | all games |
| Bot prerequisite | New-op bot coverage | **100%** closed-vocab ops explicitly scored/tested before certification | - | unit + report |
| Solo ladder | Per-node player WR (heuristic proxy) | **no node <20% or >90%** (brick/degenerate); flagged nodes confirmation | **35–65%** sanity target per node; report CIs | ≥20 games/node quick, ≥40 confirm |
| Solo ladder | Escalation trend | report mean WR by step; step 1→5 should not increase; flag if step 5 easier than step 2 | step 1–2 ≥ step 4–5; standard opponents stronger than starter vs reference | pooled across factions |
| Solo ladder | Auto-deck legality/determinism & unlock uptake | **100% legal/deterministic**; every unlocked card appears in auto-deck from its step and is played at least once in simulated track | investigate card play-rate <2% with ≥50 draws | k=0..5 × 5 factions |
| Coalition | Ordered preset completeness/legality | **20/20 legal** (hard) | - | static |
| Coalition | Ordered preset cross WR | **30–70%** each (confirmed; provisional) | 35–65%; pair pooled (both orders) 40–60 | ≥76 cross games/entrant quick; confirm ≥150 |
| Coalition | Order reversal | both orders viable (each inside hard band); report `WR(A→B) − WR(B→A)` with CI; flag if \|diff\| ≥20 pts or telemetry identical | order should visibly change play (`ORDER_DIFF` explained) | same |
| Coalition | Secondary-card use | report primary/secondary processing and plays; flag any preset with **0 secondary-card plays in sample** | expected secondary plays >0; secondary resource-starved decks are design bugs | ≥76 games/preset |
| Coalition | First-player/length/deck-out | same bands as starter round robin (applied to coalition matrix) | same targets | same |
| Deck-space audit | Unfair/degenerate legal deck | **zero confirmed** per §3.6; hard `deck_space_audit` requirement | investigation flags ranked + confirmed | audit budget (separate, §4.3) |

### 3.3 Candidate starter defaults and tuning package (Proposed; evidence in §2)

**Recipe (Proposed; SD-U1/SD-P1): adopt the 40-card, `tier_1`-only, 8 copies × 5 cards
`solo_starter` recipe.** Evidence at larger sample (G=16 per ordered pairing,
seed bank 1000, all 400 games each, 0 errors):

| Recipe | Cross deck-outs | Gov mirror | First-player cross / mirror | Balanced? | Verdict |
| --- | --- | --- | --- | --- | --- |
| 20-card 4×5 | 109/320 = **34.1%** (gov mirror 16/16 dout, 20.6 turns) | 20.6 turns | 54.7% / 58.8% | No: spread 77.3 pts; Und 6.2%, Ind 83.6% | **Reject** (unplayable deck-out rate; same as prior evidence). |
| 30-card 6×5 | 20/320 = **6.2%** (>5% hard), gov mirror 6/16 dout, 25.9 turns | 25.9 turns | 57.2% / **61.3%** (>60 hard) | No: spread 50.8 pts; Und 26.6%, Ind 77.3% | **Reject** for starters (same imbalances, more deck-outs/first-player skew; no size benefit). |
| **40-card 8×5** | **1/640 = 0.2% pooled** (0/320 bank1, 1/320 bank2) | 28.4 turns, 7/32 dout (still fails pacing) | 58.4% / 56.2% | No today (spread 47.7 pts: Ind 75.4%, Und 27.7% pooled; Mil 60.2 borderline; Com/Gov 43.4%) | **Adopt recipe** (preserves 40-card convention, lowest deck-out rate, unique legal list; balance requires the tuning in §2.3 / below). |
| Current 4×10 Standard starters | 0.3% | 31.4 turns, 3/16 dout | 56.9% / 56.2% | No: spread 69.5 pts (Com 81.2%, Ind 79.7%, Gov 32.0%, Und 11.7%) | Keep as post-track `<faction>_standard.json` presets; **not balanced today** either. |

The shared constrained generator (§3.5) proves that for each of 40/8×5, 30/6×5
and 20/4×5 the constraint set is tight (5 cards × max copies = deck size), so
there is exactly **one** legal list per faction per recipe; the recipe choice is
therefore a deck-size/format decision, not a card-list search, until content
expands the `tier_1` pool (M4: 1,287 lists per faction at 6 tier_1 cards).

**Starter package / Leader-Doctrine / tuning state (exploratory until bot fix):**
the committed-bot simulation does **not** produce any starter package that
passes the hard bands (see §2.2–§2.3). The evidence nominates a direction, not a
locked package:

1. **Industry:** baseline pooled 75.4% (hard fail, confirmed both banks).
   **T-1** (remove `extra_processing` from Assembly Line; cost stays `1g+1I`)
   lowers Industry to **68.0%** [59.5,75.4] on seed bank 1000 (still >60%);
   combined with Crime Lord it is 64.1%. T-1 is necessary but not sufficient;
   an additional Industry nerf (e.g. further Assembly Line/Halden/engine tuning
   after bot update) or compensating system change is still required. Swapping
   the Leader to Artificer Prime is neutral-to-slightly-lower (75.8% vs 77.3%
   seed1000), confirming the Doctrine/engine (Assembly Line), not Halden, is the
   primary Industry lever. Keep Halden + Assembly Line as the default shell,
   with T-1 Proposed.
2. **Military:** baseline pooled 60.2% [54.1,66.0] (seed1000 62.5%, bank2
   57.8% — borderline, not two-bank confirmed >60). Swapping leader to
   **Captain of the Vanguard** raises Military to **70.3%** [61.9,77.5] (too
   strong; matches prior 30-card direction). Keep Vance + Combined Arms Command;
   however the crude patched-bot run jumps Military from 53.1% to **81.2%** at
   G=8 (Counterattack now set and creates Recruits), so Military must be
   re-tested after bot scoring before certifying Vance/Combined Arms.
3. **Commerce:** baseline pooled 43.4% [37.4,49.5] (inside hard band, below
   45% target). **Marlow + Venture Capital is degenerate: 98.4% (126–2,
   [94.5,99.6])** across 128 cross games, collapsing Government to 24.2% and
   Underworld to 25.8% and stretching average turns to 21.7 for Commerce games.
   Do not use Venture Capital in the starter; flag the combo for full-pool /
   Standard / Leader-Doctrine matrix balance and deck-space fairness audit.
   Commerce still needs a Debt/drain nudge (SD-U2/SD-U8) and its weak matchups
   (Government, Underworld, Industry) re-checked after bot update.
4. **Government:** baseline pooled 43.4% [37.4,49.5] (inside hard band), but
   **Government mirror is a hard pacing failure** (28.4 turns, 7/32 = 21.9%
   deck-outs pooled). **T-3** (Civic Administration starts 2 Shield instead of
   3) makes Government 37.5% (down from 40.6% on seed1000) and mirror 29.4
   turns / 4/16 deck-outs — **no meaningful pacing fix**; Chancellor of Works
   also gives 37.5% and does not satisfy balance. Do not adopt T-3 on this
   evidence. Government needs a real clock/anti-stall or tier_1 answer/content
   change (SD-U3/SD-U8), not a Shield-start trim.
5. **Underworld:** baseline pooled 27.7% [22.6,33.5] (hard fail, confirmed).
   Swapping leader to **The Crime Lord** (keeping Black Market) raises
   Underworld to **51.6%** [43.0,60.0] (+23.5 pts on seed1000), but pushes
   Commerce 41.4→32.0% and Government 40.6→28.1%. Crime Lord + Assassin's Guild
   gives 50.8% with an even worse spread (Industry 78.1%, Gov 23.4%). This
   confirms the prior 30-card finding: **Crime Lord centers Underworld but
   absorbs wins from Commerce/Government**; the exception (SD-U4) is only
   viable if paired with compensating Commerce/Government changes and after
   bot scoring (Recover/Shield/Debt currently unscored). Keep the Underworld
   leader choice Unresolved; conditional Proposed default = Crime Lord +
   Black Market with Com/Gov compensation, fallback = tune Spymaster/Black
   Market/Underworld cards to make `_1/_1` viable.
6. **Tuning combinations measured (seed1000, merged same-seed):**
   T-1 alone: Ind 68.0 / Mil 65.6 / Com 44.5 / Gov 44.5 / Und 27.3 (spread
   40.6). T-1 + Crime Lord: 64.1 / 66.4 / 35.2 / 32.0 / 52.3 (spread 34.4).
   T-1 + Crime Lord + T-2 (Street Tax 2→1): 64.8 / 71.1 / 35.2 / 32.0 / 46.9
   (spread 39.1; T-2 lowers Underworld 52.3→46.9 as intended but Military
   rises 66.4→71.1 because Underworld stops beating it). None passes the
   hard bands; T-1 + Crime Lord is the closest starting point for the next
   iteration, while T-2 should only be adopted with a compensating Military
   check. Detailed variant table in §2.3.

**Do not lock starter numbers yet:** the bot blind spot (§2.4), the failed
bands above, the degenerate Commerce Venture Capital combo (§3.6 fairness
audit material), and the structural need for Commerce/Government attention mean
the starter package remains a **Proposed direction** pending bot support and a
second tuning iteration with two-bank confirmation (SD-U5..SD-U8). The shared
constrained generator + meta scorer (§3.5) must re-run this selection after
every content/bot change rather than freezing these hand-picked candidate rows.


### 3.4 Content-change, retuning, and re-derivation policy (Proposed)

1. **Derived artifacts, never hand-tuned lists.** Starter presets, Standard mono
   presets, coalition presets, and auto-decks are outputs of the shared
   constrained generator for the current content + recipe + selection config
   (§3.5). Changing content without regenerating and re-scoring is invalid.
2. **Change triggers:** any edit to cards/Leaders/Doctrines/keywords/tiers/
   cost-model weights/format caps/recipe/progression graph/bot policy marks the
   content or measurement instrument changed (hashes recorded). Minimum re-run:
   - card/Leader/Doctrine number or text change: paired starter quick run on
     affected faction pairings (`changed-factions` subset, same seed bank)
     + impacted solo-ladder nodes + affected coalition presets + targeted
     deck-space sample; two-bank confirmation before restoring release status.
   - tier cap/ratio, format, starter recipe, or auto-deck rule change:
     regenerate all presets and re-run full starter quick, ladder, coalition,
     and mono deck-space audit (re-derivation is automatic).
   - bot policy/scoring change: **re-baseline the measurement instrument**
     (bot hash in report metadata); old numbers are historical only; re-run
     bot-op coverage, starter quick, ladder quick; never compare tuned-with-new-
     bot against old-bot as if it were a content effect.
   - new mechanics/content (M4 dual/coalition cards): activate coalition upgrade
     builder + dual-aware coalition matrix + expanded deck-space audit.
3. **Paired same-seed tuning protocol:** one change at a time (or explicitly
   bundled package with interaction analysis); run baseline and variant on the
   same seed bank and exact seeds (rerun only pairings involving changed
   factions and merge unchanged pairings, as in §2.3); require two independent
   banks for any generalization/acceptance claim; never tune on a confirm bank;
   keep the last accepted baseline snapshot for diffing.
4. **Stop rule:** a starter/ladder/coalition state is acceptable when all
   structural gates pass, all hard empirical gates pass confirmed on two banks
   at required sample, the adversarial deck-space audit has zero confirmed
   unfair decks (or recorded disposition/regression), every remaining
   investigation flag is cleared, accepted by the designer, or recorded as an
   explicit Unresolved exception in DECISIONS, and human playtest notes exist
   for solo difficulty. "No flags" is not required; explicit disposition is.
5. **Regression/permanent tests:** every discovered starter exploit/unfair deck
   gets a canonical deck hash + exact seed + regression test in the permanent
   suite (consistent with AGENTS "every discovered rules bug/exploit gets a
   permanent regression test"); the 20 mono Standard Leader/Doctrine combos,
   base coalition presets, and auto-deck k=0..5 are enumerated in tests.

---

### 3.5 Starter-deck selection through the shared constrained deck-space utility (cross-spike requirement)

The parallel spike `docs/balance-spikes/deck-space-and-sampling.md` designs the
shared constrained deck generator/sampler, canonical deck record/feature
vector, and meta-scoring utility, and defines **Workflow A: starter-deck
derivation and selection** and **Workflow B: unfair/degenerate deck detection**
(its §5–§6; snapshot `dde4cc4`). This section explicitly aligns the starter
recommendations and deck-space audit of this report with those two workflows:
starter decks **must be produced and validated through that same
`DeckSpace`/features/evaluator utility**, not only through hand-picked fixed
presets, and the same generator/evaluator runs the adversarial fairness audit.
Our independently computed cardinalities in §3.5.1 match that report's §2
(1 vector/faction for `solo_starter` and mono Standard; 20 configs each;
1,515,739,380 vectors per ordered coalition pair; 1,287 vectors/faction at 6
tier_1 cards). The utility exposes two capabilities:

1. **Constrained generation/enumeration/sampling** of legal decks for a format
   spec (faction scope, tier quotas, per-card caps, primary/secondary/dual
   limits, allowed tiers/cards) returning canonical deck definitions and hashes;
2. **Shared evaluation/meta scoring** of evaluated decks against a gauntlet and
   seed bank (the same `BatchRunner`/`BalanceSuite`/`PlayerView` simulation path,
   producing matchup matrix, Wilson CIs, first-player/length/deck-out stats, and
   meta/fairness scores), deterministic and seeded.

#### 3.5.1 What the starter-deck candidate space looks like today (objective)

Using the current rules and 50-card pool, legal deck-list counts were computed
exactly (dynamic programming over card copy counts; script in §7):

| Space (current pool) | Legal card lists | × Leader/Doctrine (4/faction) | Consequence |
| --- | ---: | ---: | --- |
| Mono Standard 4×10 (per faction) | **1** (exactly 4 copies of all 10 cards, forced by 20/12/8 tier quota + max 4) | 4 per faction → **20 mono Standard decks total** | Exact enumeration over the whole mono Standard space is tractable today. |
| `solo_starter` 40 cards, 8 copies max, 5 tier_1 cards (per faction) | **1** (5 × max 8 = 40 forces 8 of each) | 4 per faction → 20 packages per recipe | Starter list is uniquely determined; only recipe size, Leader/Doctrine and content numbers vary. |
| Tier_1-only 30 cards, 6 copies max, 5 cards (per faction) | **1** (5 × 6 = 30 forces 6 each) | 4 per faction | Same uniqueness; chosen size is a recipe decision, not a card-list search. |
| Tier_1-only 20 cards, 4 copies max, 5 cards (per faction) | **1** (4 each) | 4 per faction | Same. |
| Same 40-card tier_1 starter if the pool grows to **6 / 7 / 8** tier_1 cards per faction (M4+) | **1,287 / 62,601 / 1,313,271** legal lists per faction | 5,148 / 250,404 / 5,253,084 | Shared constrained generator/sampler becomes mandatory once the tier_1 palette expands. |
| Ordered coalition base space under Standard, per ordered pair (20 cards available: P 10 + S 10; tier quotas 20/12/8; max 4; secondary ≤12) | **1,515,739,380** card lists (includes 1 zero-secondary degenerate list) | ×4 primary Leader/Doctrine = 6,062,957,520 per ordered pair; ×20 pairs ≈ **121.3 billion** (×30.3 billion card lists) | Cannot enumerate exhaustively; requires uniform/stratified sampling + value-guided/adversarial search. |

So in the current snapshot the shared utility's **enumeration** proves the
starter list is unique per faction/recipe and the mono Standard list is unique
per faction, while **sampling/search** is required for coalitions (and for all
future larger tier_1 pools). Starter recommendations below therefore combine
exhaustive legality/uniqueness proofs with simulation/meta scoring over the
remaining choices (recipe size × Leader × Doctrine × content tuning), and the
same machinery is what selects/validates starter decks after content changes.

#### 3.5.2 Proposed starter selection pipeline (generated, scored, reproducible)

1. **Declare the recipe as data.** A `starter_recipe` record in progression/
   format data: format id (`solo_starter`), deck size, allowed tiers
   (`tier_1` only), per-tier max copies (8), Leader/Doctrine policy (default
   `_leader_1`/`_doctrine_1` or a recorded exception), and faction scope (mono).
2. **Generate candidates with the shared generator.** For each faction and each
   candidate recipe (e.g. 20/30/40 and future content), enumerate all legal
   decklists (exact when count is small, e.g. 1 today; seeded stratified sample
   when > threshold, with sample count/seed/budget recorded). Cross with the
   candidate Leaders/Doctrines (4 per faction today; or the policy-restricted
   subset). Every candidate passes the same `DeckValidation`/format legality
   check used by the engine; canonical deck hash = sorted `(card_id,count)`,
   format, recipe, Leader, Doctrine.
3. **Score through the shared simulation/meta scorer.** Run the starter gauntlet
   (all candidate starter packages round-robin, both seat orders, alternating
   first player, fixed seed banks) and optionally a fixed reference gauntlet
   (e.g. Standard mono decks or a deck-space meta sample) so candidates are not
   scored only against each other. Keep per-candidate cross win rate with
   Wilson CI, matchup row, first-player/mirror, length/deck-out, and the shared
   meta score; use paired same-seed comparisons for content tunings.
4. **Select by an explicit deterministic objective.** First filter by hard
   structural gates (§3.1) and hard empirical gates (§3.2, two-bank/confirmed
   rules from the framework spike). Among surviving candidates choose the one
   minimizing a declared objective, e.g. minimax deviation
   `max_faction |WR_f − 0.50|` (or sum of squared deviations) with worst-bank
   robustness `max(dev_bankA, dev_bankB)` so the choice is not tuned to one
   seed bank; require bot-model sensitivity check (patched bot) if new mechanics
   are in the deck. Tie-break deterministically by canonical hash; if multiple
   candidates are within a tie tolerance or none passes, report the frontier and
   require designer resolution instead of silently picking.
5. **Persist and audit.** Emit `data/decks/<faction>_starter.json` and a
   selection report (recipe hash, content hash, generator version/seed, counts
   enumerated/evaluated, scores + CIs, selected canonical hashes, gate results).
   Add a regeneration test that reruns the pipeline and asserts the checked-in
   deck files/hashes match. **Starter deck JSON is generated output, never hand-
   edited**; a designer-requested exception (e.g. allowing `und_leader_2` in
   Underworld's starter) is recorded as an explicit `starter_exception` data
   field with rationale + evidence, not as an unexplained list edit.
6. **Re-derive on every content change (retuning policy).** Any change to cards,
   tier assignment, keywords, Leaders, Doctrines, cost model weights, format
   caps, starter recipe, or bot policy invalidates the selection: re-enumerate
   candidates, rerun score/gates, and if the selected starter list/Leader/
   Doctrine changes, ship the regenerated deck files + updated selection report
   in the same change. A change that breaks regeneration (no legal starter
   candidate, non-reproducible preset, new gate failure) fails content
   validation/CI. This makes the starter package a *derived artifact of content
   + recipe + evidence*, not a stale manual list.

Current-snapshot application: the generator proves each uniform recipe has one
legal list per faction; §2 evaluates the recipe sizes (20/30/40) and 10
Leader/Doctrine/tuning variants against a two-bank baseline, giving the
evidence from which a Proposed starter direction is chosen. It is **candidate
scoring evidence, not the final selection run**: the full Workflow A should
follow `deck-space-and-sampling.md` §5.2–§5.4 — exhaustive Leader×Doctrine
enumeration (4/faction; 4^5=1,024 joint sets), coordinate descent /
best-response selection over the joint set, pilot + holdout seed banks, the
full scorecard (faction win balance, matchup spread, first-player, pacing/
degeneracy, identity expression, robustness, transform/retention), and the
`starter-selection-report.json` output (per-candidate cards hash/features/
CIs/status, recommended set, joint balance, baseline deltas, flags, commands).
When content expands the `tier_1` pool (6 cards -> 1,287 vectors/faction; 7 ->
62,601), the same pipeline switches to staged card-vector selection instead of
assuming 8 copies of every card. The parallel report's Workflow A uses
Underworld Crime Lord + Black Market as the current Proposed default (SD-U4);
our §2 evidence supports that direction only conditionally pending the
Commerce/Government compensation noted in §3.3 and bot-update reconciliation.

### 3.6 Adversarial deck-space scan for unfair/degenerate non-starter decks (cross-spike requirement)

The same shared constrained generator/sampler + trained meta/deck evaluator
(`DeckSpace` + features + evaluator; Workflow B of
`deck-space-and-sampling.md` §6) is also the mechanism to detect whether
**any legal deck** (not just authored starters/presets) is completely unfair
or degenerate. Labels and bands below follow that report's §6.3–§6.4:
`PASS`, `STRONG` (inside bands; monitor), `WATCH`, `UNFAIR_FLAG` (statistical
dominance), `POLARIZING_FLAG` (matchup floor/counterplay), `DEGENERATE_FLAG`
(loop/stall/non-interaction/deck-out), with holdout-seed confirmation,
multiple-comparison/FDR control and multi-bot checks.

#### 3.6.1 What counts as "unfair/degenerate" (Proposed thresholds; calibrate with framework spike)

Screening is cheap and noisy; **hard unfairness is only declared after
confirmation** on an independent seed bank / adequate sample to survive the
multiple-comparisons effect of scanning large spaces. A candidate deck's
"fairness audit" records `n` and Wilson CI for every rate.

| Criterion | Investigation flag (screen) | Hard "unfair/degenerate" confirmation (release blocker unless fixed/waived) |
| --- | --- | --- |
| Dominant deck vs reference gauntlet | cross WR > 60% or < 40% (P-12 band) at n ≥ 40 | cross WR **> 65%** or **< 35%** on two independent banks (same side, n ≥ 50 cross games each) **or** pooled n ≥ 200 with Wilson 95% lower bound > 60% (upper < 40% for dud) |
| Polarized matchup | any matchup outside 35–65% at n ≥ 24 | any matchup **> 70% or < 30%** confirmed (two-bank same side or CI exclusion; n ≥ 40 decided per matchup) |
| First-player dependence (deck mirror or deck as first) | first-player WR > 55% or < 45% at n ≥ 40 | mirror first-player WR > 65% or < 35% confirmed; or deck's as-first WR > 65% at n ≥ 100 |
| Non-games / stalls | deck-out rate > 2% cross or > 5% mirrors; avg turns outside 8–14 (target) | any **deck-out > 5%** of its games, avg length outside **8–16** turns, mirror avg > 20 turns or mirror deck-out > 5%, or any unfinished/max-action game |
| Determinism / legality / rules integrity | any mismatch | any candidate failing `DeckValidation`/replay/error/invariant → hard tooling failure (not a "fair deck"), fix before audit counts |
| Degenerate pattern diagnostics | report only until baselined | e.g. >300 actions/game, zero-opponent-card-play rate, >50 tokens/stacked effects, or repeated loop-like telemetry; promote to hard only with evidence |

Notes: the >65%/<35% "single dominant deck" threshold is intentionally wider
than the 40–60% faction band because a legal deck using a strong card package
can legitimately sit at 58%; the 30–70% matchup band and non-game checks catch
the "completely unfair" cases (near-unwinnable matchup, deterministic deck-out
stall, first-player abuse). A deck that merely sits at 35–40% overall is
reported as weak/unviable, not necessarily ban-worthy unless the designer wants
a deck-viability gate. Thresholds are **Proposed** and calibrated with the
companion spike/false-positive math; search accounts for testing N candidates
(investigation flags ranked by `|z|` with BH-FDR or `|z| ≥ 3`; hard confirmation
only at the stricter two-bank/CI rule).

Alignment with `deck-space-and-sampling.md` §6.1/§6.3: use that report's full
threat taxonomy and labels rather than only win rate — e.g. field WR
**WATCH** at point >55% or upper CI >60% and **UNFAIR_FLAG** when the holdout
95% lower CI >60% or point >65%; matchup **POLARIZING_FLAG** when a matchup
lower bound <30% (target floor 35%) or an opponent >70% (target 65%) on
holdout; first-player outside 45–55% (target 48–55%) with CI confirming;
pacing **DEGENERATE_FLAG** for average >20 turns / >5% long-game tail (watch
outside 8–16 / >2% tail); deck-out >5% for a deck (watch >2%); any
loop/invariant/error/max-action **HARD FAIL**; non-interactive/solitaire flag
when >50% of wins show no meaningful opponent interaction while field WR >55%;
dominance watch at >25% equilibrium/tournament share and flag at >30% or top
archetype >50%. Use `PASS`/`STRONG`/`WATCH`/`UNFAIR_FLAG`/`POLARIZING_FLAG`/
`DEGENERATE_FLAG` labels in the report and gate; a merely weak deck (<35–40%
field WR) is reported as weak/unviable unless the designer adds a viability
gate. Multi-bot checks (HeuristicBot + RandomBot sanity + future search bot),
holdout seeds committed before search, FDR control, and scenario/replay review
follow §6.4.

#### 3.6.2 Scan workflow (deterministic, seeded, budgeted)

1. **Define subspaces and budgets per format** (all pinned in config):
   - *Exhaustive subspaces* (must be 100% enumerated): all 20 mono Standard
     Leader/Doctrine combinations today (card list is forced); all authored
     starter/standard/coalition presets; all 4 Leader/Doctrine combos per
     faction for starter recipes. This catches unfairness that is purely
     Leader/Doctrine-driven in the current small pool.
   - *Sampled coalition space*: for each ordered pair, draw a seeded uniform
     sample plus stratified samples by secondary card count (e.g. 0–12),
     curve/type emphasis, and top key cards from the current card pool; budget
     in candidate-decks × games recorded in the report. The current base
     coalition preset is one point in ~1.5B legal lists per pair.
   - *Adversarial search*: seeded mutation/evolution from high-scoring and
     extreme-usage candidates (e.g. maximize card counts/tier synergies), using
     the trained meta evaluator as fitness; retain canonical hashes to avoid
     duplication; a separate holdout seed bank confirms.
2. **Stage 1 screen:** evaluate candidates through the shared meta evaluator
   against a fixed reference gauntlet (starter/standard/current meta set; same
   decks for every candidate, paired seeds), low games per pairing (e.g. 4–8),
   cheap flags; keep top/bottom K and all screen outliers.
3. **Stage 2 confirm:** re-run retained/flagged candidates at n ≥ 50–100 cross
   games per bank on an independent bank/gauntlet (including other top sampled
   decks to avoid a single-deck counter artifact); compute all fairness
   criteria with CIs, matchup matrix, first-player, length, deck-out, end
   reasons and header diagnostics (cards/mechanics used).
4. **Stage 3 adjudicate & fix:** produce a deck-space audit report listing top/
   bottom candidates (full legal deck list + Leader/Doctrine + canonical hash),
   scores/CIs, matchups, fairness flags, plus search coverage/effort and the
   generator/search seeds. Any confirmed unfair deck is a **release blocker**:
   fix the offending card/Leader/Doctrine/format or exercise an explicit ban/
   waiver recorded in `DECISIONS.md`; add the offending deck (canonical hash +
   exact list + regression seeds) to a permanent **unfair-deck regression
   suite** that re-runs after every content change, and re-run the scan.
5. **Release-gate role:** add a Proposed requirement kind `deck_space_audit`:
   - **Hard:** the configured audit ran to budget with pinned generator/search/
     evaluator versions, bot op coverage complete, exhaustive subspaces 100%
     evaluated, determinism/replay verified, and **zero confirmed unfair decks**
     (or every finding has a recorded designer disposition + regression case).
   - **Report-only/investigation:** coverage/effort statistics, number of unique
     candidates evaluated per format, top/bottom decks, distribution of scores,
     search seeds and false-negative caveat. The gate cannot prove absence of an
     unfair deck across a 121-billion-deck coalition space; it certifies a
     bounded, reproducible, documented search plus exhaustive small subspaces,
     and tracks the landscape across releases. Any change to content or
     generator requires re-running the audit before release (same retuning
     policy as starters).
6. **Reporting fields:** for each candidate: canonical hash, format, factions
   (P/S/dual), Leader, Doctrine, legal deck counts, generator source (exact /
   uniform / stratified / mutation parent), seed, stage, games, W-L-D, WR CI,
   worst/best matchup + CI, first-player/mirror rates, avg turns, deck-out %,
   end reasons, fairness flags; audit-level: content/engine/bot/generator
   hashes, budgets, subspace counts, coverage, runtime, pass/fail per criterion,
   findings, and linked regression tests.

Search mechanics should follow `deck-space-and-sampling.md` §6.2–§6.4:
exhaustive small-space certification (20 mono Standard and 20 `solo_starter`
Leader×Doctrine configs), DP/exact-objective extreme candidates, all-in
single-card stacks for every card, archetype/template recipes, stratified +
covering-array field samples, multi-objective adversarial/evolutionary search
with a champion/elite archive, surrogate/bandit funnel allocation, and
equilibrium/meta-share analysis. The audit report should reuse that report's
§6.6 reproducible flag schema (`PASS`/`STRONG`/`WATCH`/`UNFAIR_FLAG`/
`POLARIZING_FLAG`/`DEGENERATE_FLAG`, search seeds, content/bot/generator
hashes, holdout confirmation, budget/coverage statement).

Current-snapshot status: the exhaustive mono Standard subspace is 20 decks and
the shared generator can enumerate it; the 20 base coalition presets were
simulated in this spike (§2.5) and all are legal, but a full adversarial
coalition scan was not run (limitation, §6). Our §2.3 variant scan already
found one concrete unfair legal configuration inside the current
`tier_1`-only 40-card space: Commerce Marlow + Venture Capital at **98.4%
(126–2, CI [94.5,99.6])** (plus Military Captain of the Vanguard at 70.3% and
Industry/Halden+AssemblyLine at 75–77%), which under the §3.6.1/§6.3 rules is
an `UNFAIR_FLAG` for the Leader/Doctrine combo and should enter the
unfair-deck regression suite alongside the exhaustive mono Standard audit. The
cross-spike agreement is that both starter selection (Workflow A) and the
deck-space audit (Workflow B) call the same `DeckSpace` generator, canonical
features, and simulation/meta evaluator; neither maintains a private deck list
or private legality rules. Note the cross-snapshot timing: our simulations are
on `f6d064a`, while `deck-space-and-sampling.md` is on `dde4cc4` which already
includes I-49 Spare Parts fix, I-50 `solo_starter` format, and an expanded
`HeuristicBot`; the starter/deck-space runs must be re-baselined on the newer
snapshot before certification.

## 4. Fit with the larger deterministic balance framework

This section states concrete data/tooling/schedule/report/gate changes so the
starter/solo/coalition/progression layer plugs into the companion framework
(`docs/balance-spikes/metrics-and-framework.md`) and shared deck-space utility
(`docs/balance-spikes/deck-space-and-sampling.md`) without parallel rules.

### 4.1 Data formats and schema additions (Proposed)

| Artifact | Proposed change |
| --- | --- |
| `data/schemas/format.schema.json` | Optional `deck.allowed_tiers` (array of tier ids), `deck.max_copies_by_tier` (tier→max copies map), `deck.tier_copy_limits` (format override for shared caps, e.g. `{"tier_1": 40}`); Standard JSON stays byte-identical with existing defaults. `additionalProperties: false` updated for these fields only. |
| `data/formats/solo_starter.json` | `deck`: size 40, max_copies 4, `max_copies_by_tier` {tier_1: 8, tier_2: 4, tier_3: 4}, `allowed_tiers` ["tier_1"], `tier_copy_limits` {tier_1: 40}, `min_primary_only` 20 (mono decks satisfy), secondary/dual 0; inherits life/hand/mulligan/first-draw from Standard. |
| `data/formats/solo.json` | size 40, max_copies 4, `max_copies_by_tier` {tier_1: 8, tier_2: 4, tier_3: 4}, `allowed_tiers` tier_1..tier_3, `tier_copy_limits` {tier_1: 40, tier_2: 12, tier_3: 8}, primary≥20/secondary≤12/dual≤8. |
| `data/decks/<faction>_starter.json` | Generated tier_1 8×5 `solo_starter` preset (5 files); old 4×10 lists move to `<faction>_standard.json` (5 files). |
| `data/decks/coalitions/<p>_pri_<s>_sec.json` | 20 generated Standard-legal ordered base presets (and dual-upgraded presets after M4 content, generated by the greedy builder). Naming exact format is an implementation choice, keep pair key canonical from `factions.json` order. |
| `data/generations/gen-01/progression/solo.json` + `data/schemas/progression.schema.json` | Per SP design §8: starter/solo formats, `starter_recipe`, faction tracks (5 nodes each with opponent preset, format, rewards), milestone rewards, pair unlocks, 20 ordered coalition base deck refs, coalition tracks placeholder; validation ensures references resolve. |
| `data/sim/starter-config.json` (or section in progression/sim config) | Recipe, candidate recipe sizes, Leader/Doctrine policy/candidate list, objective (`minimax_abs_dev_from_50`, tie-break canonical hash), selection seed banks/bot version; allows regenerate/compare without code edits. |
| `data/sim/seed-banks.json` | Bank ids and master seeds (align companion): e.g. `smoke`, `dev-a`, `dev-b`, `confirm-a`, `confirm-b`; starter/ladder/coalition/deck-space profiles reference bank ids. For this spike's numbers the raw literal seeds are recorded in §7; future derivation uses `BalanceSeeds.seed_for(...)`. |
| `data/sim/release-requirements.json` (v2) / `data/sim/starter-requirements.json` | New suites/requirement kinds for starter, ladder, coalition, auto-deck, deck-space audit with `severity`, `statistical_mode`, `min_games`, `min_banks`, `confirmation_required`, `suite` fields (§4.5). |
| `reports/` artifacts (gitignored) + compact committed baseline | `reports/starter-balance/report.json`, `games.jsonl`, `ladder.json`, `coalition.json`, `deck-space-audit.json`, `selection-report.json`; compact baseline summary committed under `data/sim/baselines/` per companion §3.6. |

### 4.2 Validation rules and tooling (Proposed)

- **Schema/static Python (`tools/validate_content.py`):**
  - validate new format fields (`allowed_tiers` references tiers; cap map keys
    valid tiers; `Σ tier_copy_limits` ≥ deck size; per-tier max copies positive;
    no contradiction with `max_copies`);
  - validate progression graph integrity, reward uniqueness/reachability,
    starter recipe consistency (`S1`/`S2`/`S7`), deck file cross-references
    (card/Leader/Doctrine/faction/tier exist; IDs referenced once), expected
    counts (5 starters, 5 Standard mono, 20 ordered coalitions), no orphan or
    unreachable unlock; validate starter/auto-deck/coalition **recipe
    signatures** and regeneration hashes (`S9`);
  - do **not** duplicate gameplay legality in Python; Python checks reference/
    structural invariants, while the single authoritative `DeckValidation`
    checks every deck/auto-deck via a headless Godot validation CLI/test
    (`tools/validate_decks.gd` + unit tests in `tests/unit/core/content_pipeline_test.gd`,
    `alpha_content_test.gd`); `tools/ci.py` runs both.
- **Engine/content layer (behind Proposed designer decisions only):**
  - `format.schema.json` + `ContentDB`: format registry loading
    `data/formats/*.json`, `load_format(id)`, `MatchSetup` accepts per-match
    format id/definition; `DeckValidation` honors `allowed_tiers`,
    `max_copies_by_tier`, format tier caps; existing Standard behavior tested
    byte-identical (`tests/unit/core/deck_validation` / content pipeline).
  - New stable error codes: `CARD_TIER_NOT_ALLOWED`, `TIER_COPY_LIMIT`
    (format-specific message may include tier), `WRONG_DECK_SIZE`,
    `TOO_MANY_COPIES`; progression-layer `CARD_NOT_UNLOCKED` is not engine
    `DeckValidation` (profile layer per SP design).
  - Deterministic builders as shared library functions or data-driven scripts:
    `starter deck builder` (recipe → candidate decks via shared generator),
    `auto-deck builder` (k → deck), `coalition builder` (order + unlocked duals
    → deck), all using canonical sorted output; generated files checked into
    `data/decks` with regeneration tests.
  - Bot: add scoring/targeting branches for `create_token`, `gain_shield`,
    `add_debt`, `pin_unit`, `recover_unit` + unit tests (companion Phase 0);
    report bot hash/version in all artifacts; bot coverage gate `bot_coverage`.
- **Harness layer:** extend `src/sim/balance_formats.gd`/`balance_suite.gd` with
  a format/deck-source registry (starter preset list for `solo_starter`,
  explicit entrant list for ladder/coalition) rather than hardcoded
  `ContentDB.load_starter_deck(faction)`; reuse `BatchRunner`,
  `BalanceMetrics`, `ScenarioProbe`, `PlayerView`. New runners:
  `tools/starter_balance.py` (+ `.gd` driver), `tools/solo_ladder_balance.py`,
  `tools/coalition_balance.py`, `tools/deck_space_audit.py` (delegating to shared
  generator/evaluator), plus `tools/balance_stats.py` shared Wilson/CI and
  `tools/balance_diff.py` paired diff. Sharding flags `--shard-index/--shard-count`
  or pairing-set jobs with deterministic merge (our spike validated the
  changed-pairing merge pattern: 16 pairings for two changed factions vs 25 full,
  seeds identical).

### 4.3 Simulation schedules, seed banks, and sharding (Proposed)

| Suite / profile | Schedule | Sample (quick / release) | Sharding & runtime notes |
| --- | --- | --- | --- |
| Starter smoke | starter round robin, `solo_starter` | 1 game/ordered pairing (25 games, mirrors included) or 2 games (50) | PR/`quality-gate`; legality, completion, determinism/replay only; no balance fail. |
| Starter quick (nightly/dev) | 25 ordered pairings × G=16, two dev banks (`dev-a`,`dev-b`) | 2 × 400 = **800 games**; 256 cross/faction pooled (CI ±6.1); 64/pair pooled | shard by bank (2 processes) × pairing chunks (e.g. 4 chunks) -> 6-8 processes. Measured in this spike on a heavily shared 6-core host (other agents running 30+ Godot processes): a 400-game round robin took 194–294 s wall per job; a 6-job baseline batch took 1,269 s wall, the 13-job essential ladder/coalition/variant batch 675 s, and the 12-job extra batch 478 s. Proposed nightly budget ~10–15 min sharded; uncontended estimate ~3–5 min. |
| Starter paired variant | only pairings involving changed factions, same seeds as baseline `dev-a` | 9 pairings × G=16 = 144 games (1 faction) or 16×16=256 (2 factions) | merged with baseline cells; deterministic identical full standings; runtime ~1/3–1/2 of full; 2-bank confirm on changed pairings before acceptance. |
| Starter release certification | 2 confirm banks (`confirm-a`,`confirm-b`) × G≥20 (G=20 = 500 games/bank) or G=40 targeted | ≥1,000 games; 320 cross/faction pooled (CI ±5.5); failing bands trigger pre-specified confirmation on larger targeted sample | sharded; gate fails only confirmed two-bank same-side / CI rule; never tune on confirm banks. |
| Solo ladder quick | 25 nodes × 20 games/node (+ swapdoc at steps 4–5 = +10 nodes) | 700 games (5 × 140) | one process per faction track (5 parallel) or shard by node; runtime ~700 games/5 ≈ 3-5 min sharded; explicit node manifest + seed derivations. |
| Solo ladder confirm | flagged nodes / all nodes × 40 games | 25 × 40 (+ variants) = 1,000+ games | targeted confirmation only for flagged nodes in normal releases; full in certify. |
| Coalition quick | 20 ordered presets full round robin (380 cross + 20 mirrors) × G=2 | 800 games/bank; 76 cross/preset (CI ±11), 152/pair pooled (CI ±8) | shard by a-index blocks (our spike used 5 chunks of 4 entrants, deterministic seed starts); ~800 games/5 ≈ 3-4 min sharded. |
| Coalition confirm | G=8 or 10 on flagged presets/top/bottom + pair-level | ≥150 cross/preset on flagged; total depends on findings | two-bank confirmation; never full G=10 all pairs unless certify (4,000 games). |
| Coalition vs mono reference | 20 coalitions × 5 mono Standard × both directions × G=2 | 400 games/bank | optional diagnostic for "coalitions not above/below mono" (our spike runs it). |
| Deck-space audit | Exhaustive mono subspace + seeded sampled coalitions + adversarial search budget | audit budget config: e.g. enumerate 20 mono combos; sample S decks/pair × gauntlet; screen top/flagged confirm | release/certify cadence (or nightly reduced budget); pinned generator/search seeds; report coverage/effort; not run in PR smoke. |
| Auto-deck/unlock legality | static: 5 factions × 6 k values; generation determinism; standard equality | 0 simulation needed | part of `quality-gate`; ladder covers gameplay uptake. |

All suites use deterministic seed-bank derivation (`BalanceSeeds.seed_for`)
once implemented; the raw seeds used in this spike are literal and fully listed
in §7 so results are reproducible today. Every artifact records content hash,
engine hash, bot hash, generator version, seed bank ids/master seeds, shard
metadata, and duration. Seed policy: `dev-*` for tuning/paired deltas,
`confirm-*` only for acceptance; two banks minimum for any generalization claim.

### 4.4 Report fields (Proposed; extends companion report schema v2)

`reports/starter-balance/report.json`:

- `schema_version`, `generated_at`, `tool_version`, `git_commit`,
  `content_hash`, `engine_hash`, `bot{id,version,hash}`, `generator{id,version,hash}`,
  `format_ids`, `recipe{id,format,size,allowed_tiers,max_copies_by_tier,tier_caps}`,
  `seed_bank{id,master_seed,derivation}`, `options{games_per_pairing,max_actions,shards}`,
  `duration_seconds`;
- `starter_candidates{recipe_sizes_evaluated, per_faction{legal_decklists_exact_or_sampled, evaluated_leaders_doctrines, selection_objective, selected_hash}}`;
- `starter{factions{faction:{games,wins,losses,draws,win_rate,ci95,cross_win_rate,ci95,avg_turns,deck_out_losses,seat0_wins,seat1_losses,...}},
  matchups{a_vs_b:{games,a_wins,b_wins,draws,a_rate,ci95}},
  mirrors{faction:{games,first_player_win_rate,turns,deck_outs}},
  overall{cross_first_player_wr,ci95,mirror_first_player_wr,avg_turns_cross,deck_out_rate,end_reasons}}`;
- `leader_doctrine{entries{id:{faction,leader,doctrine,games,wins,losses,win_rate,ci95}}, combos_tested}`;
- `cards{card_id:{in_starter_deck,played,games_played,play_rate,wins_when_played,losses_when_played,win_rate,ci95,sample_status}}`;
- `auto_deck{faction:{k:{tier_mix,type_mix,copies,points,legal,played_counts}}}`;
- `solo_ladder{nodes[{faction,step,policy,opponent_faction,opponent_preset,player_k,player_leader,player_doctrine,games,wins,losses,draws,win_rate,ci95,avg_turns,player_deck_out_losses,seed_range}],
  pooled_by_step, policy_comparison, escalation{trend, step_means}, unlock_uptake{card_id:played}}`;
- `coalition{ordered_presets{id:{primary,secondary,leader,doctrine,games,wins,losses,win_rate,ci95,avg_turns,deck_out_losses,processed_primary,processed_secondary,secondary_plays,primary_plays}},
  pairs{pair:{pooled_rate,ci95,order_rates,order_diff,ci95}}, order_reversal_flags, mono_reference{...}}`;
- `deck_space_audit{subspaces{id:{mode,seed,candidates_evaluated,unique,coverage}}, top_candidates[], bottom_candidates[], confirmed_unfair[], investigation_flags[], limits}`;
- `analysis{flags[{id,suite,metric,entity,value,ci95,n,target,status,severity,statistical_mode}], summary{hard_failures,investigations,inconclusive}}`;
- `games_file` (JSONL path), `shards`, `runtime`.

The solo/coalition/deck-space artifacts can be separate files referenced from a
top-level index, but must share the same metadata/flag schema so `balance_diff`
and the gate can compare runs.

### 4.5 Gate kinds, profiles, and CI placement (Proposed)

- **Extend `tools/balance_gate.py`** (after companion gate v2) with new kinds
  or parametrized existing kinds using a `suite`/`format` selector:
  `starter_recipe_symmetry` (static), `starter_faction_win_rate` (reuse
  `faction_win_rate` with suite=starter), `starter_matchup_win_rate`,
  `starter_first_player_win_rate`, `starter_game_length`, `starter_deck_out`,
  `roster_win_rate` (leader/doctrine/card), `deviation_objective`
  (max |WR−0.50| report/release check), `solo_ladder_node_floor`
  (no node <20%), `solo_ladder_escalation` (report/flag), `auto_deck_legality`
  (static), `unlock_uptake`, `coalition_preset_completeness`,
  `coalition_preset_win_rate`, `coalition_order_contrast`,
  `deck_space_audit` (zero confirmed unfair + coverage/min budget),
  `determinism_replay`, `bot_coverage`.
- **Statistical modes** reuse companion: `point`, `ci_exclusion`,
  `two_bank_same_side`, `confirmation_required`; hard bands are starter-specific
  (40–60 faction; 30–70 matchup; 40–60 first player; 8–16 turns; deck-out ≤5%;
  Leader/Doctrine 20–80 hard / 30–70 diagnostic; ladder node floor 20%;
  coalition preset 30–70 provisional; zero confirmed unfair decks).
- **Profiles/CI:**
  - `quality-gate` (PR): structural/static starter/format/deck/auto-deck/
    progression validation + regeneration hash + starter smoke (25-50 games) +
    determinism replay + scenario coverage + bot op coverage. Hard fail on
    structural/integrity; no balance fail.
  - Path-filtered PR/nightly balance job: starter quick (800 games two dev
    banks) + ladder quick (700 games) + coalition quick (800) on dev banks;
    paired diff vs baseline; hard fail only on confirmed regressions; flags as
    artifacts. Measured spike total (≈2,300 games) fits a sharded nightly
    budget (~15-20 min wall on uncontended 6-8 workers; our spike ran under
    heavy contention so treat as upper bound).
  - Release `balance-gate`: existing 7-format release suite **plus** starter
    confirm (2 banks), ladder confirm/flag confirmation, coalition confirm,
    and pinned deck-space audit (exhaustive mono + sampled coalitions budget);
    any confirmed hard failure blocks; waivers require DECISIONS record.
  - Certify (milestone/major redesign): 2-3 banks, larger G, bot-pool
    sensitivity (committed + updated/alternative policy), full ladder confirm,
    larger adversarial audit; human playtest notes required for solo difficulty.
- **Suggested implementation order (Proposed; respects milestone gates):**
  1. **Phase 0 (prerequisites):** designer decisions SD-U1..SD-U7 (format/recipe,
     starter Leader exception, new mechanics, bands); companion Phase 0 bot op
     coverage + telemetry/report schema; format registry/deck validation
     extension; shared deck-space utility interface lands (parallel spike).
  2. **Phase 1 (data foundation):** add `solo_starter`/`solo` formats +
     schema; generated decks (5 starter, 5 standard mono, 20 coalition base);
     progression data/schema + auto-deck/coalition builders + validation tests;
     no balance tuning yet (all behind Proposed format data; Standard unchanged).
  3. **Phase 2 (harness/report):** shared stats/diff; starter round-robin
     suite + ladder suite + coalition suite + sharding/merge; report schema +
     baseline snapshot; PR smoke + nightly quick gates; replay tests.
  4. **Phase 3 (starter/leader/doctrine tuning + reconciliation):** with updated
     bot and format foundation, run shared generator + meta scorer on current
     content, resolve candidate starter packages and tuning (T-1/T-2/T-3/
     content additions), bootstrapping ladder and coalition balance; update
     `docs/starter-deck-balance-analysis.md`/`DECISIONS.md` with accepted
     evidence.
  5. **Phase 4 (M4 expansion + adversarial audit):** dual/ordered coalition
     cards + coalition track presets generated by builder; activate full
     deck-space audit budget; re-derive starters/coalitions on content change.
  Ordering note: do not implement Phase 1/2 content/format changes before
  designer accepts P-17/format proposal and milestone order (M4/M5 per
  `IMPLEMENTATION_PLAN.md` / AGENTS.md); Phase 0 measurement fixes are safe
  now.

---

## 5. Unresolved designer decisions and open questions

Local IDs `SD-U*` are used until entries are accepted into `DECISIONS.md`
(P-17/U-14 already tracks solo open questions SP-Q1..SP-Q13; these map onto
them where noted).

| ID | Question | Why it matters | Recommendation / temporary assumption |
| --- | --- | --- | --- |
| `SD-U1` | **How are tier_1-only starters legal?** Adopt `solo_starter` format (40 cards, 8 copies × 5 tier_1, tier_1 cap 40, not Standard-legal), a 30-card starter format (6×5), a 20-card deck (4×5, unique list), or expand the tier_1 pool / raise Standard caps? | Standard (40 cards, max 4 copies, tier_1 cap 20) cannot build any tier_1-only 40-card deck. Format schema/DeckValidation currently cannot express allowed tiers, per-tier max copies, or per-format tier caps. | **Adopt 40-card 8×5 `solo_starter`** (unique legal list per faction) with the schema/validator additions of §4.1–4.2; keep Standard untouched. Evidence: §2.2 size comparison (20-card deck-outs, 30-card first-player/deck-outs vs 40); 40 preserves the established 40-card convention and matches SP-P1/P-17. |
| `SD-U2` | **Confirm/revise the I-48 core mechanics** (tokens, Shield, Debt, Pin, Graveyard recovery), especially Shield persistence (Government stalls) and Debt value/payment (weak vs life drain); also whether Shameless token loops (Spare Parts) are restricted. | Starter balance, ladder outcomes, card costs, and bot scoring all depend on them; they remain Proposed pending designer confirmation. | Keep mechanics Proposed; land bot scoring before final tuning; test T-3 start-Shield reduction and content answers; add Spare Parts nontoken/once-per-turn restriction candidate if token loop is confirmed (prior analysis found token deaths retrigger Spare Parts). |
| `SD-U3` | **Tier_1 content gaps:** add proactive/answer cards to `tier_1` (Directive, permanent/Operation answer, Pin?) or accept reactive starter limitations? | Starter decks have no tier_1 Directives, no way to destroy a permanent or remove Infrastructure/Operations, no tier_1 Pin; Government grinds/mirrors stall, stacked Street Tax/Public Works have no main-deck answer. M4 pool expansion changes starter deck-list space (1 → 1,287+ lists per faction). | Short term: tune existing cards (T-1/T-2/T-3 candidates) and accept current limitations; M4 content pass adds tier_1 options and re-runs shared generator/starter selection + deck-space audit. |
| `SD-U4` | **Underworld starter Leader exception:** may the starter use `und_leader_2` (The Crime Lord) instead of `und_leader_1` (The Spymaster), or should defaults `_1/_1` remain and Underworld cards/doctrine be tuned? | Under `_1/_1` Underworld is the weakest starter in baseline (see §2.2–2.3); Crime Lord improves attack pressure but shifts Commerce/Government matchups. SP-P2 §10.1.2 currently requires `_1/_1` defaults. | If sim confirms Crime Lord is needed and passes bands, record explicit `starter_exception` for Underworld in progression/starter config with designer sign-off; otherwise tune Spymaster/Black Market/Street Tax until `_1` is viable. Keep exception as data, not hand edit. |
| `SD-U5` | **Fixed starter packages vs selectable Leader/Doctrine / unlock policy:** should starters stay fixed presets, and when are `_doctrine_2`/`_leader_2` usable during the track? Auto-deck rule at step 4/5 (`fixed` vs `swapdoc`) is ambiguous in SP-P7 because `_leader_2` unlocks only after step 5. | Leader/Doctrine swings are large (e.g. prior/our variants); unlock timing affects ladder difficulty and reward value; player expectation/solo UX. | Keep starter presets fixed for onboarding/balance; unlock alternate Doctrine at step 3 and Leader at step 5, permit `_doctrine_2` from step 4 (our `swapdoc` policy) for players who choose it after unlock, default auto-deck can remain `fixed` until UI selection exists; document exact policy in progression data. |
| `SD-U6` | **Final bands, sample sizes, and confirmation statistics for starters/ladder/coalitions:** adopt aligned hard bands 40–60/30–70/40–60/8–16/≤5%, two-bank confirmation, and starter-specific ladder floors? Are 700-game ladder/800-game starter quick runs acceptable for nightly? | Prior starter doc proposed 45–55 hard bands and 40/100 games per pairing (~1,000/2,500 games), costly under current runtime; companion framework recommends wider hard bands + confirmed failures to avoid false-fails. | Adopt companion-aligned hard bands (40–60 faction, 30–70 matchup, 40–60 first player, 8–16 turns, ≤5% deck-out, Leader/Doctrine 20–80 hard/30–70 diagnostic, ladder floor 20% hard / 35–65% target), two dev banks G=16 quick (800 games) and 2 confirm banks G=20 release; calibrate with first baseline after bot fix. |
| `SD-U7` | **Bot update prerequisite and scoring policy:** how should `HeuristicBot` score tokens/Shield/Debt/Pin/recover, and is bot support mandatory before starter/leader/doctrine numbers can be finalized? | Committed bot never sets Spare Parts/Counterattack (token-only ops), ignores Shield/Debt/Recover; patched-bot sensitivity (§2.4) changes results; release balance gate uses same bot. | Treat bot op coverage as a hard prerequisite for certification; add deterministic scoring tests per closed-vocab op + primary-bot sensitivity run; re-baseline all starter/ladder/coalition numbers after bot change; keep both old/new-bot reports for comparison. |
| `SD-U8` | **Which tuning/tuning package to adopt** (T-1 Assembly Line, T-2 Street Tax, T-3 Civic Administration, T-6 Debt/Brokerage, new tier_1 cards) and how much Government mirror stall/length is acceptable? | Current baseline violates bands (see §2); several fixes interact and shift other factions; Government mirror remains a pacing fail unless addressed. | Adopt only packages that pass confirmed starter gates on two banks with no new matchup/length failure; start from T-1 if Industry still dominates after bot support, combine with Underworld leader/doctrine decision, test T-3/Government clock; record exactly which numbers changed and re-run ladder/coalition. |
| `SD-U9` | **Auto-deck fill rule and unlock order:** is replacing 4 copies of `_05`…`_01` at each unlock step acceptable, or should auto-deck preserve all tier_1 cards / allow custom decks? Should unlock order remain `_06.._10` by tier rank/id? | Auto-deck composition changes non-trivially with k and model totals can decrease at k=5 (Industry/Government/Underworld); unlock card value depends on what it cuts; SP-P7's literal rule currently specifies this fill. | Keep deterministic SP-P7 fill but expose it in data/tests; report per-step auto-deck structure and ladder winnability; if a step is a trap (e.g. card_10 unlock lowers win rate), reorder rewards or adjust card numbers through designer decision rather than informal edit. |
| `SD-U10` | **Base coalition construction and playability:** is SP-P9's 28 primary / 12 secondary-only (0 dual) base preset right? Secondary cards need secondary capacity from processing only 4 secondary Units; should base coalitions include secondary tier_1 units/dual units to make secondary cards castable? What are coalition viability/order thresholds? | Current pool has no dual cards; base coalition RR (§2.5) shows secondary plays/capacity behavior and whether the 12 secondary cards are usable; future dual cards alter all 20 presets. | If sim shows secondary cards are starved, revise base recipe (e.g., include secondary tier_1 unit package or rely on future dual/ramp) before locking coalition presets; keep ordered pair symmetry and Standard legality; adopt provisional 30–70 ordered preset hard / pair 40–60 target + order-difference review; M4 dual builder re-run. |
| `SD-U11` | **Deck-space fairness audit scope, thresholds, and gate role:** are >65%/<35% single-deck bands, confirmed two-bank rules, sampled coalition budget, and hard `deck_space_audit` requirement acceptable? | Space is ~121 billion ordered coalition decks; cannot prove no unfair deck exists; false positives/negatives and runtime/CI cost matter; shared deck-space utility design is still in progress (parallel spike). | Accept Proposed fairness criteria in §3.6 as starting thresholds; run exhaustive mono (20 decks) + pinned-budget sampled/adversarial coalitions at release/certify; hard gate requires zero confirmed unfair decks + recorded dispositions; refine thresholds with parallel spike's deck-space utility before implementation. |
| `SD-U12` | **Starter selection objective vs designer identity authority:** should starter package selection be purely minimax WR (generated), or can the designer choose a slightly weaker/identity-focused package as an explicit exception? | Shared generator/meta scorer can rank candidate recipes/packages, but the designer owns faction identity and strategic constraints; generator scoring must not override vision silently. | Use generated score + gates to nominate the recommended package; designer may pick any candidate on the Pareto frontier / override with rationale; exceptions recorded in `starter_config` + DECISIONS; all changes remain reproducible and re-derived on content changes. |

---

## 6. Limitations and what remains incomplete

- **Bot blind spot dominates content conclusions.** Committed `HeuristicBot` at
  `f6d064a` does not score any of the five new mechanics ops; token-only
  Operations (Industry Spare Parts, Military Counterattack) are never set, and
  Shield/Debt/Recover play is not optimized. Baseline numbers are therefore
  lower bounds for token/shield/debt cards. The temp patched bot only shows
  sensitivity; it is crude, not validated, and not a proposed scoring policy.
  Do not finalize starter/tuning numbers until the bot is updated and all
  numbers re-baselined (`SD-U7`).
- **Sample sizes/power:** baseline 40 tier_1 has two independent seed banks
  (16 games per ordered pairing each = 800 games pooled); current/t30/t20 use
  one bank (seed 1000, 16 games per ordered pairing); paired variants use one
  bank (seed 1000, 16 games per ordered pairing; each single changed faction
  has 128 cross games, two-faction variants 256; seed positions reused exactly
  from baseline); bot sensitivity is G=8 (200 games each, same seeds 1000–1199)
  compared with the G=8 committed-bot baseline; ladder is 20 games/node (700
  total); coalition round robin is 2 games per ordered pairing (76 cross games
  per preset, 800 total); coalition-vs-mono is 20 games per coalition (400
  total). Wilson CIs are reported; differences smaller than CI widths are
  directional. Variants and ladder/coalition runs were not confirmed on a
  second bank, so classify their results as **exploratory/incremental** except
  where consistent with the prior 30-card evidence/bot sensitivity.
- **Multiple comparisons:** 10 variants plus ladder nodes and 20 coalition
  presets are screened; at 95% CIs some flags are expected by chance. Treat
  isolated weak flags as investigation prompts; no multiplicity adjustment was
  applied to simulation CIs in this spike (companion framework proposes
  FDR/z-threshold for flags). Variants not run in this spike: Industrial
  Consolidation (`v_ind_cons`), Fire Superiority (`v_mil_fire`), Trade Magnate
  (`v_com_magnate`), Civil Defense (`v_gov_civdef`), Spymaster + Assassin's
  Guild (`v_und_spy_ag`); their prior 30-card evidence remains the only
  simulation input for them (the 20-card/30-card/40-card Leader/Doctrine combo
  matrix is therefore not exhaustively covered).
- **Ladder sample:** 20 games/node gives wide node CIs (e.g. 0–20 is 0% but
  [0,16.1]); pooled step rows (100 games) are more stable. The heuristic bot is
  a weak human proxy and several failures may change after bot scoring (tokens/
  Shield/Debt/Pin/Recover) updates; ladder conclusions are directional and need
  human playtest + confirm samples on flagged nodes.
- **Temp environment:** format legality was simulated with in-memory format
  overrides and a temp patch to sandbox `DeckValidation` (`allowed_tiers`,
  `max_copies_by_tier`); the actual repo has no format registry/new formats and
  `ContentDB.load_content` only loads `standard.json`. The proposed format
  schema/engine implementation is not written/tested in the repo here.
- **Temp content patches:** T-1/T-2/T-3 were applied only inside temp sandbox
  copies and checked with each sandbox `tools/card_cost.py --check`; rules text
  edits in sandbox were not regenerated via `--apply` (costs unchanged);
  `validate_content.py --fixtures` cannot run there because fixtures/tests were
  not copied; no repo validation gate was affected.
- **No shared deck-space utility in our simulation runs / cross-snapshot
  difference:** the parallel `docs/balance-spikes/deck-space-and-sampling.md`
  landed after our runs and is pinned to `dde4cc4` (which includes I-49 Spare
  Parts fix, I-50 `solo_starter` format, and an expanded `HeuristicBot`), while
  our worktree is pinned to `f6d064a` (before those changes). Our §3.5–§3.6
  have been aligned to that report's Workflow A/B terminology, thresholds and
  report labels; our independently computed space cardinalities match its §2.
  However, our simulations did not use its `DeckSpace` generator/feature/
  evaluator implementation (it did not exist during our runs), and we did not
  run the full adversarial coalition scan, mutation search, all-in card stacks,
  or its empirical `solo`-format checks. Only the exhaustive mono Standard
  space size (20 configs) and the 20 base coalition presets were evaluated here.
  Once I-49/I-50/expanded-bot land, all starter/ladder/coalition/variant
  numbers must be re-baselined on that snapshot (and the updated bot will
  change the token/Shield/Debt results again).
- **Solo ladder proxy:** heuristic-vs-heuristic simulation with player seat 0
  and seeded random first player is a proxy for human play; 20 games/node gives
  wide CIs; human playtest notes are required before locking solo difficulty
  (P-17 design). Ladder uses SP-P5 milestone assumption (`_doctrine_2` unlock at
  step 3; `_leader_2` at step 5) and two player policies (`fixed`, `swapdoc`);
  progression/profile code does not exist yet in repo.
- **Coalition scope:** current pool has no dual-faction/ordered-coalition cards,
  so dual limits (≤8) and coalition tracks (M4) are untested in simulation.
  Coalition RR measures only the 20 base SP-P9 presets, not the 1.5B-list
  coalition deck space; `coalition vs mono Standard` has very small n per
  coalition (20 games) and only 5 mono presets.
- **Not re-run:** the full 7-format release balance gate and scenario probe were
  not re-run in this spike beyond initial read-only checks; only 1v1
  starter/size/leader/doctrine/coalition/ladder evidence was generated.
  Runtime measurements are from a machine shared with other concurrent agents,
  so wall times are illustrative upper bounds.
- **First-player/mirror measurements** use alternating first seat `i % 2` for
  starter/coalition round robins (not random first; solo ladder uses seeded
  random first per match) and fixed seeds; results are snapshot/bot-specific.

---

## 7. Commands, seeds, sample sizes, and artifacts

All temporary artifacts live under `C:\Users\Andrew\AppData\Local\Temp\opencode`
(nothing committed to the main repo except this report). Main repo files were
never modified; no commit/push was made.

### 7.1 Read-only checks (worktree at `f6d064a`)

```powershell
cd C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_starters
& C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe tools\card_cost.py --check
& C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe tools\validate_content.py --fixtures
```

Results: `Card cost check passed: 50 cards, 10 Leaders, 10 Doctrines match model
'Iron Charter deterministic card cost model v1'`; `Content validation passed:
1 generation(s), 5 faction(s), 10 leader(s), 10 doctrine(s), 15 keyword(s), 4
tier(s), 2 token(s), 50 card(s), 1 format(s), 5 deck(s), 10 valid fixture(s),
10 expected-invalid fixture(s).`

### 7.2 Scripts and sandbox layout (all temp)

| Path | Purpose |
| --- | --- |
| `ic_spike_starters\` | Clean worktree snapshot of `main` `f6d064a` (never edited by this spike). |
| `spike_objective.py`, `spike_runs\objective.json` | Objective content/model stats: tier efficiency, tier_1 table, starter recipes, Leader/Doctrine raw combos, auto-deck table/legality, coalition presets/legality, opening-hand probabilities, ops by tier, exact deck-space cardinalities (§3.5). |
| `make_sandboxes.py` | Creates temp sandboxes `ic_spike_tuneA` (T-1), `ic_spike_tuneA_t2` (T-1+T-2), `ic_spike_tuneT3` (T-3), `ic_spike_botS` (crude new-op bot scoring) from `ic_spike_sandbox`; each content-tuned sandbox passes its own `tools/card_cost.py --check`. |
| `ic_spike_sandbox\tools\spike_runner.gd` | Temp generalized runner (arbitrary entrants mono/coalition, round-robin or explicit pairings with fixed seed starts, format/tier overrides, telemetry incl. token/shield/debt/recover/leader-death, card plays, primary/secondary processing, per-pairing cells). |
| `ic_spike_sandbox\src\core\deck_validation.gd` | Temp additive extension for `allowed_tiers` and `max_copies_by_tier` (for Proposed `solo_starter`/`solo` validation). |
| `spike_gen.py`, `spike_runs\configs\*.json` | Generates all 56 configs (RR baselines, variants, coalition RR chunks, coalition-vs-mono chunks, ladder configs, smoke configs) and `ladder_manifest.json`, `coal_manifest.json`. |
| `spike_jobs.py`, `spike_runs\jobs_*.json`, `run_jobs.ps1` | Parallel job scheduler (6 workers, per-job stdout/stderr logs in `spike_runs\logs\`). |
| `analytics.py`, `spike_analyze_starters.py`, `spike_analyze_coal.py`, `spike_analyze_ladder.py`, `gen_sim_markdown.py`, `gen_sim_markdown2.py`, `spike_tables.py`, `peek.py`, `assemble_report.py` | Wilson CIs, paired variant merge (asserts identical seeds/games), pooling across seed banks, matchup tables, ladder/coalition analysis, markdown table generation, report assembly; outputs `spike_runs\analysis_*.json`. |
| `spike_runs\out\*.json`, `spike_runs\logs\*.log` | Raw simulation summaries/aggregates (31 output JSONs; 5,764 games total) and per-job stdout/stderr logs. |

Simulation command pattern (all jobs use this exact form; jobs differ only in
sandbox/config/seed/out):

```powershell
$godot = 'C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe'
& $godot --headless --path 'C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_sandbox' `
  --script res://tools/spike_runner.gd -- `
  --config 'C:\Users\Andrew\AppData\Local\Temp\opencode\spike_runs\configs\rr_tier1_40.json' `
  --seed 1000 --out 'C:\Users\Andrew\AppData\Local\Temp\opencode\spike_runs\out\rr_t40_s1000.json'
```

Batch scheduler invocation:

```powershell
& 'C:\Users\Andrew\AppData\Local\Temp\opencode\run_jobs.ps1' `
  -JobsFile 'C:\Users\Andrew\AppData\Local\Temp\opencode\spike_runs\jobs_batch_a.json' -MaxParallel 6
```

### 7.3 Seeds and sample sizes (exact)

| Experiment | Config / sandbox | Schedule | Seeds | Games |
| --- | --- | --- | --- | ---: |
| Experiment | Config / sandbox | Entrants and schedule | Seeds | Games |
| --- | --- | --- | --- | ---: |
| Starter baseline tier_1 40 (8×5), bank 1 | `rr_tier1_40` / `ic_spike_sandbox` | 5 factions, 25 ordered pairings incl. mirrors, G=16 per pairing; pairing order `a` then `b≠a` in `[industry,military,commerce,government,underworld]`, then 5 mirrors; pairing `p` (0..24) uses `seed = 1000 + 16p + i`, `i=0..15`, first seat `i % 2` | 1000–1399 (contiguous 400) | 400 |
| Starter baseline tier_1 40 (8×5), bank 2 | `rr_tier1_40` / `ic_spike_sandbox` | same schedule | 20261227–20261626 (contiguous 400) | 400 |
| Current all-tier 4×10 starters | `rr_current_4x10` / `ic_spike_sandbox` | same schedule, Standard format | 1000–1399 | 400 |
| Tier_1 30-card 6×5 starters | `rr_tier1_30` / `ic_spike_sandbox` | same schedule, size 30, max 6, tier_1 cap 30 | 1000–1399 | 400 |
| Tier_1 20-card 4×5 starters | `rr_tier1_20` / `ic_spike_sandbox` | same schedule, size 20, max 4, tier_1 cap 20 | 1000–1399 | 400 |
| Paired single-faction variants: `v_und_crime`, `v_tuneA`, `v_und_crime_ag`, `v_gov_civic2`, `v_com_venture`, `v_mil_captain`, `v_gov_chancellor`, `v_ind_artificer` | config `v_*` / sandbox per job (`base`, `tuneA`, `tuneT3`) | only the 9 pairings involving the changed faction: its 8 ordered cross pairings + its mirror, G=16 each; `seed_start = 1000 + p_index(a,b)×16` matching baseline positions | subsets of 1000–1399 (reuses baseline cells for the other 16 pairings; merge asserts equal game/seed bounds) | 144 each (1,152 total) |
| Paired two-faction variants: `v_tuneA_crime`, `v_tuneA_crime_t2` | configs / `ic_spike_tuneA` or `ic_spike_tuneA_t2` | 14 cross ordered pairings involving Industry or Underworld + their 2 mirrors = 16 pairings × G=16 | subsets of 1000–1399 | 256 each (512 total) |
| Bot sensitivity G=8 | `rr_tier1_40_g8` / `ic_spike_botS` (committed-bot comparison from `smoke.json` G=8 run of same config) | full 25-pairing round robin, G=8; `seed = 1000 + 8p + i` | 1000–1199 (200 contiguous) | 200 |
| Coalition base presets round robin (5 shards) | `coal_rr_p0..p4` / `ic_spike_sandbox` | 20 ordered base presets; 380 ordered cross pairings + 20 mirrors = 400 pairings × G=2 = 800 games; entrant order per `coal_manifest.json`; cross pairing `(i,j)` index `i*19+(j if j<i else j-1)`, mirror `380+i`; `seed_start = 30000 + index×2`; shards = entrants `a` indices 0–3, 4–7, 8–11, 12–15, 16–19 | 30000–30799 (contiguous 800) | 800 |
| Coalition base presets vs mono Standard (5 shards) | `coal_vs_mono_p0..p4` / `ic_spike_sandbox` | 20 coalition presets × 5 mono Standard 4×10 decks (`_1/_1`), both directions, G=2 per ordered pairing = 400 games; shard `part`, coalition local index `gi=0..3`, mono index `j=0..4`, direction `dir`; `key = part*1000 + gi*100 + j*10 + dir`; `seed_start = 40000 + key*2` | 40000 + 2×key (unique per pairing; sparse range 40000–48682) | 400 |
| Solo ladder tracks (5 jobs) | `ladder_<faction>` / `ic_spike_sandbox` | per faction: steps 1–3 fixed policy + step 4 fixed/swapdoc + step 5 fixed/swapdoc = 7 nodes × G=20 = 140 games/faction; 5 factions = 700; node order = `ladder_manifest.json`; `first: random` (seeded `random_first_player`); `seed_start = 500000 + (faction_index×100 + pairing_index)×20` | industry 500000–500139; military 502000–502139; commerce 504000–504139; government 506000–506139; underworld 508000–508139 | 700 |
| **Total executed** | 5 sandboxes (base + 3 content tunes + 1 bot patch) | — | — | **5,764 games** |


### 7.4 Simulation results (raw summary)

Raw simulation summaries and aggregates are in
`C:\Users\Andrew\AppData\Local\Temp\opencode\spike_runs\out\*.json`
(one JSON per job; per-pairing cells contain win/loss, seat, first-player,
deck-out, turns and telemetry counters), with job stdout/stderr in
`spike_runs\logs\*.log`. The analysis tables in §2 are generated from these
files by `gen_sim_markdown.py`/`gen_sim_markdown2.py` and
`spike_analyze_*.py`; `spike_runs/analysis_*.json` holds JSON versions of the
same tables.
