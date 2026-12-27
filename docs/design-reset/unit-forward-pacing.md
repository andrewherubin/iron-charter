# Unit-Forward Composition and Pacing — Gen-1 Design-Reset Cross-Cutting Spike

Status: **Proposed design-reset spike report (analysis + proposed rules/targets).**
Nothing in this document is implemented or accepted. It creates one new report
file only; no existing repository file, rule, schema, content file, test, or
engine code is modified by this deliverable.

Snapshot: `main` at `84c1c0a` (2026-12-27), Godot 4.8 stable, 56-card Gen-1
legacy content. The designer is restarting the Gen-1 card set from scratch with
cross-cutting goals: **make the game more unit-forward**, **raise the pace a
little**, and ensure **Units are the most numerous card type in every deck and
naturally in every viable deck**, because Units are needed for consistent
capacity. The existing 56-card pool, its tier/type layout, and its balance
numbers are treated as **legacy reference only** (failure-mode evidence and
engine constraints), not as a content baseline to preserve. The high-level
reset constraints stated by the designer and recorded in the parallel reset
spikes are treated as direction, not as final numeric rules; every numeric
target below is **Proposed** or **Unresolved** unless labelled Established.

Local IDs `UF-P#` (Proposed package items), `UF-G#` (guardrails), `UF-M#`
(metrics), and `UF-U#` (unresolved designer decisions) are used in this report
to avoid colliding with `DECISIONS.md` IDs. They should be mapped to DECISIONS
entries if accepted.

## 0. Classification key and executive summary

| Label | Meaning in this report |
| --- | --- |
| **Established / Accepted** | Fixed by the design handoff, accepted rules (`P-01..P-10`, `P-14`, `P-15`, `P-16`), or recorded designer direction. Not reopened here; any change is flagged in §6.2. |
| **Reset direction** | Stated by the designer for the Gen-1 reset: more unit-forward, slightly faster pacing, Units the most numerous card type, keywords generic/composable, faction redesigns non-binding on legacy content. Numeric implementation is still Proposed/Unresolved. |
| **Proposed** | Concrete recommendation of this spike (`UF-P#`, `UF-G#`, `UF-M#`), awaiting designer approval and post-reset simulation/playtest evidence. |
| **Unresolved** | Open designer decision (`UF-U#`); the recommended default is stated but not assumed to be approved. |
| **Measured / Implementation fact** | Observed fact about commit `84c1c0a`, legacy content, or this spike's deterministic math/experiments. Not a design ruling. |

### 0.1 Executive summary

1. **Legacy economics makes Units the only capacity fuel, but legacy deck
   construction squeezes Units into a 40–50% band.** Only Unit cards can be
   processed (`P-14`, `GAME_RULES.md` §3.4) for permanent +1 faction capacity
   (and +1 available immediately). Yet in the legacy 56-card pool every mono
   Standard deck is capped at **16–20 Units out of 40 (40–50%)** by the
   interaction of tier caps (20/12/8, which sum to exactly 40 and force exact
   quotas), the 4-copy limit, and the pool's Unit count per tier. No legal mono
   Standard deck can reach 22+ Units. The legacy `solo_starter` decks contain
   **16 Units and 16 Operations (40% each)** — Units are *tied* for largest
   type, not more numerous. A "Units are the largest type by plurality" rule is
   therefore already partly true in legacy Standard and still fails the intent;
   the reset needs a **share floor**, not merely plurality.
2. **A 60% Unit floor (24/40) is the evidence-based minimum.** Exact
   hypergeometric/DP math (no extra draw, opening 5, one draw per turn) shows
   legacy 16/40 Units gives only a **93.5%** chance of a Unit in the opening
   hand and **67.7%** of at least two; **24/40 gives 99.3% / 92.7%**. More
   importantly, each Unit is either processed or deployed: by the start of own
   turn 6 a first player has seen only ~4.0 Units at 40% density vs ~6.0 at 60%
   and ~7.0 at 70% (no extra draw). At 24/40 a process-first policy averages
   **4.38 processes + 1.62 deployments** over turns 1–6 (second player
   4.56 + 2.04); at legacy 16/40 it is **3.15 + 0.85**. **60% is a floor;
   65–70% (26–28 Units) is the comfortable typical band**, with token
   generation/recovery/modest card selection as pressure valves. Extra
   capacity ramp is not needed to make this work and recreates legacy
   snowball/stall risk.
3. **Tier-quota arithmetic and pool shape, not player preference, warped legacy
   decks.** Because 20/12/8 sums to 40 and max copies is 4, every mono Standard
   deck must saturate all three tier caps; every faction's legal mono vector is
   almost completely forced. Legacy `tier_3` contains zero Infrastructure and
   zero Operations, and only **one Unit card type per faction** (5 Unit cards
   across 5 factions = 1 each), so every mono Standard deck is forced to include
   at least 4 copies of `tier_3` Directive(s) and at most 4 `tier_3` Units. The
   reset should treat **tier caps as
   ceilings that sum above 40** (Proposed e.g. 24/16/12) and require enough Unit
   designs per tier (Proposed minimum **8 Unit designs/faction**, with at least
   3/2/2 tier_1/tier_2/tier_3) so 24–32-Unit decks are buildable from every
   faction. Starter pools need **3 tier_1 Unit designs + 2 tier_1 non-Unit
   designs** per faction.
4. **Legacy pacing is 15–17 player-turns cross-faction, with Government mirrors
   at 24–32+ turns and deck-outs, and a first-player edge of ~57–59% cross /
   ~69% mirror (n=80, legacy probe).** The core causes are structural: 30 life,
   uncapped persistent Shield that absorbs all opponent life-loss because legacy
   content encodes “loses life” as `deal_damage_to_player`, unlimited blockers
   with end-of-turn damage clearing and no excess-to-player damage, no
   inevitability besides deck-out, and non-Unit engines that do not need Units.
   **Target for the reset (Proposed): 1v1 cross-faction mean 12–14
   player-turns (6–7 rounds), hard band 10–16; p90 ≤18; games >24 turns ≤2%;
   mirrors mean ≤16, control mirrors hard ≤18–20; zero mirror deck-outs;
   team/FFA 5–7 rounds target, hard 4–9.** This is “up a little,” not a rush
   format: hard gates reject means under 10 player-turns or over 16.
5. **Bounded legacy rule probes confirm pacing lever directions, and expose a
   first-player warning.** On legacy starter decks (same seeds, 100–150 games
   per config; legacy content only, directional): starting life 30→24 cut
   cross average **16.1→14.7** at G=4 and Government mirror **26.8→22.5**;
   routing non-combat drains through life-loss-bypasses-Shield cut Government
   mirror **26.8→21.0** with cross length unchanged. The combined package
   (24 life + drain bypasses Shield + second-player initiative) at G=6 cut
   starter cross **15.88→14.39**, all-mirror **20.33→16.33**, Government
   mirror **24.33→17.33**, >20-turn games **16%→8%** with 0 errors/draws/
   deck-outs and unchanged starter cross FP (51.7%); on legacy standard G6 it
   cut cross **15.14→13.58**, p90 **20→18**, all-mirror **15.73→13.57**,
   Government mirror **25.67→18.17**, >20-turn games **11.3%→4.0%**, >24-turn
   games **2.7%→0%**, with 0 errors/draws/deck-outs. **But** standard legacy
   already had 60.8% cross FP; the one-turn initiative package rose to 64.2%.
   Two stronger second-player options kept the pacing gains (13.71–13.73
   cross) and reduced cross FP to **57.5%** (extra card on second player's
   first turn; mirror 50%) and **55.0% / mirror 43.3%** (two turns of +1 temp
   capacity). So first-player compensation must be re-tuned on reset content;
   do not assume one lever fits every format. These are legacy-content probes,
   not reset balance claims.
6. **Recommended package:** hard **Units ≥24/40 (60%)** in Standard and Solo
   Starter; starter recipe **3 Unit + 1 Infrastructure + 1 Directive/Operation**
   tier_1 designs ×8 copies; per-faction pool floors (8 Unit / 4 non-Unit
   designs); tier caps as ceilings summing >40; **starting life 24**;
   **temporary prevention (Ward/expiring Shield) + strict lose-life bypass**;
   **second-player initiative** (configurable; default two turns of +1 temp
   capacity for the second player, or extra card on their first turn — chosen
   per format by two-bank evidence; keep skip-first-draw); coalition
   **≥8 secondary/dual Units** and ≤1 secondary pip on secondary-only non-Unit
   cards; hard guardrails against net-positive capacity ramp, uncapped
   persistent prevention, repeatable free blockers, and indefinite locks; and
   the acceptance gates in §5.
7. **No existing rule is silently redefined.** Changes to accepted baseline
   `GAME_RULES.md` (`P-01/P-04/P-14/P-16` areas) are listed explicitly in
   §6.2 for designer approval. Key unresolved designer decisions are in §6.4
   (`UF-U1..UF-U13`).

---

## 1. Scope, provenance, and method

### 1.1 What was read

- Governance and vision: `AGENTS.md`, `docs/design-brief.md`, `GAME_DESIGN.md`,
  `GAME_RULES.md` v0.1 (Rules Review 1 baseline), `DECISIONS.md` (accepted
  `P-01..P-16`, unresolved `U-06`, `U-13`, `U-14..U-18`, legacy `I-47..I-61`).
- Current rules/engine: `src/core/engine.gd`, `turn_flow.gd`,
  `card_play_actions.gd`, `combat_actions.gd`, `legal_actions.gd`,
  `effect_executor.gd`, `deck_validation.gd`, `state/game_state.gd`,
  `src/content/match_setup.gd`, `src/content/content_db.gd`.
- Content/data/schemas: `data/generations/gen-01/*` (56 cards, 10 Leaders, 10
  Doctrines, 15 keywords, 2 tokens, tiers), `data/formats/*`, `data/decks/*`,
  `data/sim/*`, `data/schemas/*`.
- Balance evidence: `docs/balance-spikes/*` (economy/ramp, starters/deckbuilding,
  bot/mechanics, deck-space/sampling, metrics/framework, certification-baseline,
  balance-check-current), `docs/starter-deck-balance-analysis.md`,
  `docs/singleplayer-progression-design.md`, `docs/BALANCE_FRAMEWORK.md`,
  `docs/CARD_SYSTEM.md`, and parallel reset spikes in `docs/design-reset/`
  (core mechanics, card library, five factions) for cross-faction consistency.

### 1.2 What was computed/run (all temp only)

All scripts and outputs live under
`C:\Users\Andrew\AppData\Local\Temp\opencode\unit_forward_spike\` and temp work
copies under `...\unit_forward_work*` / `...\work_*`. No repository file was
modified except this report.

1. **Exact deck/processing math (Python, no simulation):**
   - Legacy census: 56 cards by faction/tier/type; deck type mixes; exhaustive
     mono Standard count vectors under tier caps 20/12/8, max copies 4, size 40
     (reproduced the documented 645 mono vectors and per-faction max Units).
   - Hypergeometric opening-hand and cards-seen probabilities by Unit density;
     coalition secondary-Unit funding probabilities; tier/pool arithmetic.
   - Exact dynamic-programming (DP) model of processing supply: 40-card deck,
     opening 5, one natural draw per turn (first player skips own turn 1,
     second player draws on own turn 1), Unit density U/40, three simple
     hand-unit policies over own turns 1–6: `process_only` (process if able),
     `process_first` (process one if able, then deploy one if still able), and
     `deploy_first` (reverse priority). No extra draw, tokens, recovery,
     reclaim, or non-Unit effects. Full table in §2.4.
2. **Bounded legacy rule probes (Godot 4.8 headless, real engine/validated
   actions/`HeuristicBot`, legacy starter/standard decks):** temp-only
   `spike_pacing.gd` harness running ordered 5-faction round robins (20 cross
   ordered pairs + 5 mirrors), alternating first seat by game index, G=4 or
   G=6 per ordered pairing, same seed schedule (`seed_base + pairing_index*G +
   game_index`, seed_base 1000), invariants on, max_actions 2000. Variants are
   temp copies of `engine.gd`/`turn_flow.gd`/`effect_executor.gd` only:
   `life24`, `life26`, `shield_cap5`, `drain_bypass` (non-combat
   `deal_damage_to_player` outcomes routed as unpreventable life loss),
   `comp` (second player gets +1 temporary capacity & available in primary on
   their first turn, removed when that turn ends), and `pkg` (life24 +
   drain_bypass + comp). Counts: G=4 = 80 cross + 20 mirror; G=6 = 120 cross +
   30 mirror. All runs: **0 errors, 0 draws, 0 deck-outs**.
   - **Caveat:** legacy content was not designed for these rules; results show
     *direction and magnitude of rule levers*, not reset balance. They use one
     deterministic bot policy and one seed bank; treat as paired screens.

---

## 2. Current rules, economy, and turn flow: how they drive composition and pacing

### 2.1 Binding structural rules (Established baseline)

| Rule (GAME_RULES / DECISIONS) | What it does mechanically | Composition / pacing consequence |
| --- | --- | --- |
| **40-card deck; max 4 copies; shared tier caps 20/12/8; primary-only ≥20, secondary ≤12, dual ≤8** (§2.2, P-03/P-16) | Caps sum to exactly 40, so every legal 40-card Standard deck has exactly 20/12/8 by tier. | Severe deckbuilding constraint: every deck fills each tier quota; type mix is largely determined by which types exist in each tier; mono Standard is nearly a singleton space. |
| **30 starting life; 5-card hand; no mulligan; first player skips first draw** (§1.2, §2.3, §2.5, P-04) | 30 damage to eliminate; hand variance un-mulliganed; one-card first-player compensation. | Base length 30 life; 5-card hand can brick on Units at low density; skip-draw is modest tempo compensation. |
| **Starting resources: 1 capacity primary faction, 0 elsewhere; refresh at Start; no carry-over** (§3.1–3.2, P-01) | Colored capacity gates each faction; secondary factions start at 0. | Primary-faction colored cards are castable early; secondary colored pips require processing secondary Units; generic capacity only pays generic portions. |
| **Processing: once per own Development Phase, only Unit cards from hand; face-up in Processing Zone; +1 capacity in its faction (+1 available immediately); dual-faction Unit chooses one faction; leaving removes 1 capacity** (§3.4, P-01/P-14/P-15/I-51) | Only Units can turn into permanent capacity; processing is free (no mana cost) and grants immediate available mana. | Units are triple-purpose: board bodies, capacity fuel, engine triggers. Non-Units cannot fuel capacity. Unit supply directly caps capacity growth; high Unit density is the only non-card way to get consistent capacity. |
| **Costs: generic + colored pips; current pip schedule gives 2–3 colored pips on MV≥2 cards; generic only pays generic** (§3.3, I-56/U-17) | Colored requirements demand capacity in specific factions; generic capacity is not flexible for pips. | Mono decks want primary Units; coalitions must fund both colors; non-Unit secondary cards with 2+ secondary pips can be stranded. |
| **Turn: Start → Draw → Development (any number actions) → Combat (one) → End; no stack/priority; Operations are automatic traps** (§5–9, P-05/P-09) | Active player develops, then attacks; defender assigns blockers; out-of-turn decisions only blocking, triggers/Operations, explicit choices. | Interaction is mostly proactive/trap-based; no instant-speed answers; board stalls can only be broken by attacks, reach, evasion, or burn. |
| **Combat: ready/committed, summoning sickness prevents attacking but not blocking; unlimited blockers per attacker; each blocker blocks one attacker; attacker orders blockers lethal-first; excess to last blocker only (not player); simultaneous damage; damage clears at End** (§6, P-06) | Attackers trade into blockers; unblocked Power = player damage; surviving damage does not accumulate across turns; no trample/excess-to-player by default. | Board parity leads to stalled boards: attacking into equal/bigger blockers is unprofitable and damage vanishes at End; no cheap inevitability. |
| **Shield: player pool, absorbs damage to player 1:1, persists until consumed; `lose_life` bypasses it** (§10.6, I-48) | Persistent, uncapped damage prevention. Legacy content implements almost all opponent life loss as `deal_damage_to_player`, so Shield absorbs drains too. | Defensive engines can accumulate persistent absorption with no clock; mirrors become long and deck-out. |
| **Debt: paid from primary available at next Start, 1:1, unpaid forgiven** (§10.6, I-48) | Small, temporary tempo tax; legacy measured ~0–2 Debt per game and ~100% paid. | Does not close games or create meaningful inevitability as implemented; mostly a soft tempo nuisance. |
| **Empty-deck draw = elimination/loss** (§1.6, P-10) | No hand-size limit; natural draw 1/turn; draw effects accelerate depletion. | At 40 cards, natural deck-out would occur around own turn 35–36; draw engines can create self-deck-out/inevitability conflicts. No hand limit allows hoarding. |
| **Leader: outside deck, primary-only, deployable unit-like permanent, +2 generic redeployment tax on destruction/sacrifice** (§7, P-07/P-08) | Leader is a free extra unit-like threat/engine but not part of 40-card Unit count. | Leader helps board presence but does not solve processing fuel; Leader tax supports attrition. |
| **Tokens: battlefield-only Unit-like objects; enter with summoning sickness, may block; not deck cards, cannot be processed** (§4.1, §10.6, I-48) | Extra bodies without deck slots; legacy tokens 1/1. | Tokens add board units without improving Unit deck density or capacity; repeated token generation risks board stalls. |
| **Tier efficiency ratios 1.0/1.2/1.4 (provisional; U-13)** (§4.6) | Higher-tier cards get more points per mana; capped copies per tier. | If caps sum >40, high-tier slots dominate; this report leaves ratio tuning to U-13. |

### 2.2 Action economy: the no-ramp capacity curve and Unit supply

If a player processes one Unit every own turn and gains no other capacity:

- At the **start** of own turn *t*, capacity = *t* (primary), available = *t*.
- During own turn *t*, after processing one Unit, available = *t+1* (for that Unit's faction).
- Earliest deployment without extra capacity: a 2-cost/2-pip card on turn 1 requires processing a primary Unit that turn (1 starting + 1 processed = 2 available). A 3-cost (1 generic + 2 pips) card first becomes castable on turn 2 (capacity 2 + process = 3 available), etc.
- Cumulative available mana through own turn *T* = `T(T+3)/2` (2, 5, 9, 14, 20, 27...). Missing a process permanently loses 1 capacity/available each later turn until made up by card effects.
- **Unit supply identity (no extra draw/tokens/recovery):** expected Unit cards seen by own turn *T* = `U/40 × cards_seen`, where first player sees `5 + (T−1)` cards and second player sees `5 + T`. Each Unit seen can be processed, deployed, or left in hand; **it cannot be both a processed resource and a body**. Extra card draw increases cards seen and therefore both options; tokens/recovery/reclaim increase bodies or recover spent Units; `gain_resource_capacity`/`extra_processing` bypass the Unit supply limit.

Expected Unit cards seen (no extra draw; first / second player):

| Unit density | Opening hand P(≥1) | Opening hand P(≥2) | T4 (8 / 9 seen) | T6 (10 / 11 seen) | T8 (12 / 13 seen) |
| --- | ---: | ---: | ---: | ---: | ---: |
| 16/40 (40%, legacy) | 93.5% | 67.7% | 3.2 / 3.6 | 4.0 / 4.4 | 4.8 / 5.2 |
| 20/40 (50%) | 97.6% | 82.9% | 4.0 / 4.5 | 5.0 / 5.5 | 6.0 / 6.5 |
| 22/40 (55%) | 98.7% | 88.5% | 4.4 / 5.0 | 5.5 / 6.1 | 6.6 / 7.2 |
| **24/40 (60%)** | **99.3%** | **92.7%** | 4.8 / 5.4 | 6.0 / 6.6 | 7.2 / 7.8 |
| 26/40 (65%) | 99.7% | 95.7% | 5.2 / 5.9 | 6.5 / 7.2 | 7.8 / 8.5 |
| **28/40 (70%)** | **99.9%** | **97.8%** | 5.6 / 6.3 | 7.0 / 7.7 | 8.4 / 9.1 |
| 32/40 (80%) | 99.99% | 99.65% | 6.4 / 7.2 | 8.0 / 8.8 | 9.6 / 10.4 |

Implications:

- **Turn-1 double action (process + deploy a 2-cost Unit)** needs two Units in
  hand: 67.7% at legacy 16/40 vs **92.7% at 24/40**. This is the single biggest
  opening-consistency jump.
- **By own turn 6**, a 60% Unit deck has seen ~6.0 (first) / 6.6 (second) Units
  without extra draw/tokens/recovery. That supports roughly **4 processes + 2
  deployments** (first player) or **4–5 processes + 2 deployments** (second
  player). To do 5 processes + 2 deployments reliably by turn 6 without any
  other supply, a deck needs ~7 Units → **~65–70% density** (or modest draw/
  token/recovery/reclaim).
- Legacy 40% Unit decks see only ~4.0–4.4 Units by turn 6: even if every one is
  processed, capacity is only ~5 at turn 6, and deploying even one or two Units
  cuts capacity to ~3–4. This is the direct mechanical reason legacy decks
  leaned on non-Unit engines, token cards, draw, and ramp, and why Government's
  low processing rate and Underworld's over-draw were structural symptoms.

### 2.3 Legacy census: Units were not numerically dominant enough

Legacy pool: **56 cards = 22 Units (39%), 12 Infrastructure (21%), 12
Directives (21%), 10 Operations (18%)**. By tier:

| Legacy tier | Cards | Unit | Infrastructure | Directive | Operation | Unit share |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `tier_1` | 25 | 10 | 5 | 0 | 10 | 40% |
| `tier_2` | 19 | 7 | 7 | 5 | 0 | 37% |
| `tier_3` | 12 | 5 | 0 | 7 | 0 | 42% |
| **Total** | **56** | **22** | **12** | **12** | **10** | **39%** |

Legacy deck presets (all five factions have identical type recipes):

| Recipe | Units | Infrastructure | Directive | Operation | Unit share | Note |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| `solo_starter` (8× five `tier_1` cards) | 16 | 8 | 0 | 16 | 40% | **Units tie Operations** for largest type; zero Directives; no permanent/Operation removal. |
| `standard` mono (4× ten faction cards) | 16 | 8 | 8 | 8 | 40% | Units are largest type by plurality, but only 40%; tier quotas force 4 copies of tier_3 Directive. |

Exhaustive legacy mono Standard census (`tier_1` 20 / `tier_2` 12 / `tier_3`
8, max 4 copies/card, size 40; verified 645 vectors):

| Faction | Legal mono vectors | Max Units possible | Unit designs per tier (t1/t2/t3) | Vectors with U≥20 | Vectors with U≥22 | Vectors with U≥24 |
| --- | ---: | ---: | --- | ---: | ---: | ---: |
| Industry | 35 | 16 (40%) | 2 / 1 / 1 | 0 | 0 | 0 |
| Military | 15 | 16 (40%) | 2 / 1 / 1 | 0 | 0 | 0 |
| Commerce | 35 | 20 (50%) | 2 / 2 / 1 | 5 | 0 | 0 |
| Government | 525 | 16 (40%) | 2 / 1 / 1 | 0 | 0 | 0 |
| Underworld | 35 | 20 (50%) | 2 / 2 / 1 | 5 | 0 | 0 |

**The legacy format cannot satisfy a 60% Unit floor for any faction, and no
legal mono Standard deck reaches 22+ Units.** The same arithmetic generalizes:
with exact tier caps 20/12/8 and 4-copy max, max Units per faction is
`min(20, 4×u1) + min(12, 4×u2) + min(8, 4×u3)` where `u_t` is the number of Unit
card types in tier *t*. Required pool shapes:

| Unit designs per tier (t1, t2, t3) | Max Units in mono Standard | Max share | Supports 24 floor? | Supports 28 typical? | Supports 32 swarm? |
| --- | ---: | ---: | :---: | :---: | :---: |
| (2, 1, 1) legacy | 16 | 40% | No | No | No |
| (2, 2, 1) legacy Commerce/Underworld | 20 | 50% | No | No | No |
| (3, 2, 1) | 24 | 60% | Yes (bare) | No | No |
| (3, 2, 2) | 28 | 70% | Yes | Yes | No |
| (4, 2, 2) or (3, 3, 2) | 32 | 80% | Yes | Yes | Yes |

Legacy pool/tier design therefore **caused** the non-Unit-heavy shape: 0
Directives at `tier_1`, a forced `tier_3` quota of 8 cards with only one Unit
type per faction (four factions), and no `tier_2` Operations. Deckbuilders did
not choose to run 60% non-Units; the content and tier arithmetic made anything
else illegal or unbuildable.

### 2.4 Processing consistency: exact supply model

Exact DP over turns 1–6 (40-card deck, opening 5, one natural draw per turn,
first player skips turn-1 draw; no extra draw/tokens/recovery/reclaim; no
mulligan). `process_first` = process one Unit if able, then deploy one more
Unit if able (so it uses spare supply for board); `process_only` = never
deploy; `deploy_first` = deploy first then process if able. `E[proc]` /
`E[dep]` are expected counts over turns 1–6.

**First player:**

| Units/40 | Opening P(≥2 Units) | `process_only`: P(all 6 processed) / E[proc] | `process_first`: P(all 6 processed) / E[proc] / E[dep] | `deploy_first`: E[proc] / E[dep] |
| --- | ---: | --- | --- | --- |
| 16 (40%, legacy) | 67.7% | 13.2% / 3.96 | 0.9% / 3.15 / 0.85 | 0.85 / 3.15 |
| 20 (50%) | 82.9% | 35.8% / 4.83 | 3.9% / 3.79 / 1.21 | 1.21 / 3.79 |
| 22 (55%) | 88.5% | 50.3% / 5.19 | 7.0% / 4.10 / 1.40 | 1.40 / 4.10 |
| **24 (60%)** | **92.7%** | **64.9% / 5.48** | **11.6% / 4.38 / 1.62** | 1.62 / 4.38 |
| 26 (65%) | 95.7% | 78.0% / 5.70 | 17.9% / 4.66 / 1.84 | 1.84 / 4.66 |
| **28 (70%)** | **97.8%** | **88.3% / 5.85** | **26.3% / 4.92 / 2.08** | 2.08 / 4.92 |
| 32 (80%) | 99.65% | 98.5% / 5.98 | 48.9% / 5.38 / 2.62 | 2.62 / 5.38 |

**Second player (draws on turn 1):**

| Units/40 | Opening P(≥2 Units) | `process_only`: P(all 6 processed) / E[proc] | `process_first`: P(all 6 processed) / E[proc] / E[dep] |
| --- | ---: | --- | --- |
| 16 (40%) | 67.7% | 21.3% / 4.32 | 1.2% / 3.31 / 1.09 |
| 20 (50%) | 82.9% | 50.0% / 5.17 | 5.2% / 3.96 / 1.54 |
| 22 (55%) | 88.5% | 65.3% / 5.48 | 9.2% / 4.27 / 1.78 |
| **24 (60%)** | **92.7%** | **78.7% / 5.71** | **15.1% / 4.56 / 2.04** |
| 26 (65%) | 95.7% | 88.9% / 5.86 | 22.9% / 4.83 / 2.32 |
| **28 (70%)** | **97.8%** | **95.3% / 5.94** | **32.9% / 5.08 / 2.62** |
| 32 (80%) | 99.65% | 99.7% / 6.00 | 57.9% / 5.52 / 3.28 |

Key readings (avoid over-claiming from a stylized model):

- **Legacy 16/40 is supply-starved.** Processing every turn from turn 1 is
  only a 13%/21% event by turn 6; expected processes are ~4.0–4.3 and almost
  no deployments are possible if processing is maintained. Legacy decks only
  look functional because of draw cards, extra processing, tokens, recovery,
  and ramp — the exact engine/ramp patterns that dominated or stalled legacy.
- **24/40 gives reliable opening action but is still a floor.** Opening hand
  has ≥1 Unit 99.3% and ≥2 Units 92.7%; pure processing can hit ~5.5
  processes over turns 1–6; but **every deployment costs a process**. A
  `process_first` policy at 24 Units splits ~4.4 processes and ~1.6
  deployments over turns 1–6 (first player) — enough for ~1 Unit per 3–4 turns
  in play plus 4–5 capacity growth, but not a board-flooding plus full-ramp
  curve.
- **65–70% (26–28 Units) is the comfort band**: process-first gives ~4.7–5.1
  processes and ~1.8–2.6 deployments over turns 1–6; `process_only` all-6
  reaches 78–95%. This matches the parallel faction spikes' 24–28 target.
- **Tokens/recovery/reclaim/draw are the intended pressure valves**, not
  printed capacity ramp: token creation supplies bodies without using hand
  Units, recovery/reclaim trades capacity for reusable Units, and modest
  selection/draw smooths Unit supply. Each must be costed and bounded (see
  §3.4 and §4.1).

### 2.5 Colored pips, generic capacity, and coalition deckbuilding

- Current legacy mono content requires 2–3 colored pips on most MV≥2 cards
  (I-56); generic capacity cannot pay those pips (I-55). Starting capacity is
  1 in primary and 0 in secondary (P-01).
- **Processing a secondary-faction Unit is the only way (absent explicit
  effects) to raise secondary capacity**, and each such process uses one of
  the one-per-turn processing slots, slowing primary capacity by one turn.
  After funding *p* secondary pips, primary capacity at own turn *t* lags by
  *p* relative to the all-primary curve.
- Probability of having seen enough secondary Units by own turn 4 or 6
  (hypergeometric, opening 5 + natural draws; first player sees 8 at T4 / 10
  at T6, second player 9 / 11):

| Secondary Unit cards in 40 | T4 P(≥2 seen) FP/SP | T6 P(≥2 seen) FP/SP | T6 P(≥3 seen) FP/SP |
| ---: | --- | --- | --- |
| 2 | 4% / 5% | 6% / 7% | 0% / 0% |
| 4 | 17% / 21% | 26% / 30% | 4% / 6% |
| 6 | 34% / 41% | 47% / 54% | 15% / 20% |
| **8** | **51% / 59%** | **66% / 72%** | **31% / 38%** |
| 10 | 66% / 73% | 80% / 85% | 49% / 57% |
| 12 | 77% / 84% | 89% / 92% | 64% / 73% |

- Consequence: a coalition deck with only 4–6 secondary Units often cannot
  cast secondary cards with 2+ secondary pips before the game is decided, and
  every secondary process delays primary capacity. Legacy base coalition
  presets had 12 primary Units + 4 secondary Units (plus 0 dual Units), making
  secondary cards structurally unreliable.
- **Design options:** (a) require a minimum secondary/dual Unit base in every
  coalition deck (recommended **≥8**, with ≥10 if any secondary card demands 2
  secondary pips); (b) cap secondary-only non-Unit cards at **≤1 secondary
  colored pip** (other pips generic/primary), leaving 2-pip secondary demands
  for dual-faction cards/Units; (c) use dual-faction Units as flexible
  processing fixers (existing rule: choose one faction when processed);
  (d) avoid paying for secondary non-Units with generic-only costs; generic
  does not solve colored demand. All are Proposed/deckbuilding guardrails, not
  changes to `P-01` (starting capacity 1 primary) or `I-56` payment rules.
- **Generic capacity** is economically narrow: it pays only generic portions
  and does not substitute for colored Units. If the generic pool survives the
  reset (U-16), it should remain a limited/conditional ramp tool, not the
  primary capacity engine; legacy Industry's generic capacity snowball was a
  pacing/balance failure (`economy-and-ramp.md`).

### 2.6 Turn flow, combat, and why legacy games stalled

#### 2.6.1 Measured legacy pacing (reference only)

| Source / config | 1v1 cross mean turns | p90 / max | First-player cross | Government mirror | Mirror deck-outs |
| --- | ---: | --- | ---: | ---: | --- |
| `starters-and-deckbuilding.md` tier_1 40 pooled (2 banks) | 15.16 (cross 15.16) | — | 58.4% | 28.4 turns | 7/32 (21.9%) |
| `economy-and-ramp.md` current starters | 14.25 | — | 56.9% | 31.44 turns | 3/16 (18.8%) |
| `balance-check-current.md` quick seed 20261227 (pre-I-61, 105 1v1 games incl roster) | 17.6 | 22 / 35 | 36% (n=25) | 35 max (mirror) | 0/150 all formats |
| I-61 probe summary (`CARD_SYSTEM.md` §7) | — | — | ~57.5% cross, 68.8% mirror (n=80) | 23.9 starter / 29.3 standard | 0 in probe |
| **This spike legacy baseline, starter G=6** (seed 1000, 150 games) | 15.88 | 20 / 27 | 51.7% (62/120) | 24.33 turns | 0/30 |
| **This spike legacy baseline, standard G=4** (seed 1000, 100 games) | 15.09 | 20 / 28 | 56.3% (45/80) | 29.25 turns | 0/20 |

Legacy evidence across snapshots consistently shows: **cross-faction 1v1
15–18 player-turns; Government mirror ~24–32; first-player edge ~57–59% cross
with a small mirror sample; deck-out concentrated in long mirrors.** The exact
numbers move with content versions and bot policy (legacy bot/telemetry issues
are documented in `docs/balance-spikes/*`), but the structural pattern is
stable.

#### 2.6.2 Structural causes of stalls and long games

1. **Uncapped persistent Shield + drain encoded as damage.** Legacy Shield
   absorbs every opponent life-loss effect because legacy content uses
   `deal_damage_to_player` for “loses life” text; `lose_life` (which bypasses
   Shield) is used only for self-costs. In Government mirrors, both sides gain
   Shield faster than they can push damage; neither has a non-Shield clock.
   Legacy `economy-and-ramp.md` measured 29.7–31.4-turn Government mirrors with
   19–25% deck-outs and no fix from content tweaks.
2. **Board-stall combat math.** Units that survive a block keep damage only
   until End Phase; no trample/excess-to-player; unlimited blockers; attacking
   into equal/bigger blockers is losing or neutral. Once both boards reach
   parity, neither player can profitably attack, and no non-combat clock may
   bypass Shield. The token-based or Formation-style legacy engines either
   made attacking worse (more blockers) or snowballed one side.
3. **No inevitability except drawing through the deck.** 30 life is a long
   clock when damage is mostly blocked; empty-deck loss arrives at natural draw
   ~turn 35+; draw engines accelerate the drawer toward losing. Debt is too
   small/forgiven to be a clock. There is no escalation/fatigue/objective
   pressure.
4. **30 starting life is high relative to average damage per turn.** Legacy
   1v1 deals ~50 total damage to players across ~15 turns (~3.2 per player
   turn), and persistent Shield absorbs 25–30% of attempted damage in legacy
   tests. Reducing effective life or increasing effective damage moves the
   endgame earlier.
5. **Non-Unit engines drive length without ending games.** Legacy Government
   board presence at turn 5 was 0.4–1.0 Units; damage was mostly non-combat and
   conditional. Legacy Underworld/Commerce draw engines extended turns and
   created deck-out risk. Non-Units that generate value without bodies do not
   pressure the opponent's life total.
6. **First-player tempo.** The first player develops first, attacks first, and
   on average gets ~0.5–0.6 extra own turns (legacy evidence); skipping the
   first draw does not fully offset the mana/board/tempo lead. In mirror
   samples the first player often sits near or above 55–60%.

### 2.7 Bounded legacy rule probes (directional evidence only)

All probes use legacy starter or standard decks, real engine/bot, seed 1000,
seeds `1000 + pairing_index*G + game_index`, first seat alternating by game
index. `life24`: `STARTING_LIFE=24`; `life26`: 26; `drain_bypass`: non-combat
`deal_damage_to_player` sets life directly (unpreventable); `comp`: second
player gets +1 temporary capacity & available in primary on their first turn
only; `pkg` = `life24` + `drain_bypass` + `comp`. Full per-game structure in
Appendix B.

| Config (decks) | G | Games | Cross mean | Cross p90 / max | Cross FP | Mirror mean | Gov mirror | Mirror FP | Games >20 turns | >24 turns | Deck-outs / errors |
| --- | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Baseline starter | 6 | 150 | 15.88 | 20 / 27 | 51.7% | 20.33 | 24.33 | 50.0% | 16% | 6.7% | 0 / 0 |
| `pkg` starter | 6 | 150 | **14.39** | 19 / 29 | 51.7% | **16.33** | **17.33** | 60.0% (n=30) | **8%** | 2.7% | 0 / 0 |
| Baseline starter | 4 | 100 | 16.11 | 20 / 32 | 53.8% | 20.15 | 26.80 | 60.0% | 18% | 10% | 0 / 0 |
| `life26` starter | 4 | 100 | 15.14 | 20 / 30 | 52.5% | 19.65 | 26.00 | 60.0% | 18% | 6% | 0 / 0 |
| `life24` starter | 4 | 100 | 14.66 | 20 / 28 | 51.3% | 18.25 | 22.50 | 65.0% | 16% | 5% | 0 / 0 |
| `drain_bypass` starter | 4 | 100 | 16.10 | 20 / 32 | 55.0% | 19.00 | 21.00 | 60.0% | 16% | 6% | 0 / 0 |
| `comp` starter | 4 | 100 | 16.13 | 21 / 26 | 46.3% | 19.60 | 26.20 | 45.0% | 19% | 6% | 0 / 0 |
| `pkg` starter | 4 | 100 | 14.39 | 19 / 25 | 45.0% | 16.95 | 16.50 | 45.0% | 10% | 2% | 0 / 0 |
| Baseline standard | 4 | 100 | 15.09 | 20 / 28 | 56.3% | 17.50 | 29.25 | 45.0% | 15% | 8% | 0 / 0 |
| `pkg` standard | 4 | 100 | **13.55** | 17 / 26 | 61.3% (n=80) | **14.30** | **19.50** | 50.0% | **7%** | 1% | 0 / 0 |
| Baseline standard | 6 | 150 | 15.14 | 20 / 25 | 60.8% | 15.73 | 25.67 | 53.3% | 11.3% | 2.7% | 0 / 0 |
| `pkg` standard | 6 | 150 | **13.58** | 18 / 24 | 64.2% | **13.57** | **18.17** | 53.3% | **4.0%** | **0%** | 0 / 0 |
| `pkg + extra card` standard (`pkg_card`) | 6 | 150 | 13.71 | 18 / 24 | 57.5% | 13.97 | 18.17 | 50.0% | 6.7% | 0% | 0 / 0 |
| `pkg + two-turn initiative` standard (`pkg_2turn`) | 6 | 150 | 13.73 | 19 / 26 | **55.0%** | 13.67 | 18.83 | 43.3% | 4.7% | 0.7% | 0 / 0 |

Reading (paired same-seed screens, legacy content, small n, one bot):

- `life24` alone: cross −1.45 turns (−9%), all-mirror −1.9, Government mirror
  −4.3 turns; no deck-out change; mirror FP rose to 65% (n=20, noise) — lower
  life can amplify first-player tempo if not paired with compensation.
- `drain_bypass` alone: Government mirror −5.8 turns (26.8→21.0); cross mean
  unchanged; shows persistent Shield absorbing drains is a primary stall
  driver, not a damage-rate issue alone.
- `comp` alone: cross FP 53.8→46.3, mirror FP 60→45 (n=20); cross length
  unchanged. Supports a small second-player initiative on starter decks, but
  standard-legacy G6 shows it is not sufficient in every shell (below).
- `pkg` G6 starter: cross −1.49 turns (−9.4%), all-mirror −4.0 turns,
  Government mirror −7.0 turns, >20-turn share halved, cross FP unchanged
  (51.7%). Standard G6: cross 15.14→13.58 (−1.56, −10.3%), p90 20→18, max
  25→24, all-mirror 15.73→13.57, Government mirror 25.67→18.17, >20 share
  11.3%→4.0%, >24 share 2.7%→0%. The pacing direction is consistent across
  both formats; content balance shifts in legacy (e.g., Government 28–20,
  Commerce 30–18) are not meaningful for the reset.
- **First-player warning from standard G6:** baseline standard legacy already
  has 60.8% cross FP (73/120); `pkg` (with one-turn initiative) rises to 64.2%
  (77/120). Replacing the one-turn initiative with **an extra card for the
  second player on their first turn** lowers cross FP to 57.5% (69/120) and
  mirror FP to 50%; replacing it with **two turns of +1 temporary primary
  capacity** lowers cross FP to 55.0% (66/120) and mirror FP to 43.3%, with
  pacing essentially unchanged (13.71–13.73 cross, p90 18–19). Both stronger
  options are directionally effective; two-turn initiative is strongest in
  this legacy probe. See §2.8 and Appendix B for the full comparison.
- `shield_cap5` alone had **zero effect** on legacy starter results (identical
  outcomes to baseline): legacy Shield rarely sits above 5 in starters, yet
  repeated small gains still wall damage. An effective fix must add
  expiry/decay or separate damage from unpreventable life loss, not just a cap.

### 2.8 First-player fairness

- **Established compensation:** first player skips their first draw; all
  players start with equal resources (P-04/P-01). **Measured legacy effect:**
  cross first-player ~56–59% in larger probes despite this; mirror ~50–69%
  depending on sample/content; first player gets ~0.5–0.6 extra own turns.
- **Why:** the first player gets the first Development and first Combat turn;
  the extra card for the second player is a delayed, random resource that does
  not recover the tempo loss. Faster formats (lower life, lower curve) can
  amplify first-player edges if no compensation is added (observed mirror FP
  65% at life24 alone in the G4 screen).
- **Options considered:**

| Option | Expected effect | Tradeoff / risk | Verdict |
| --- | --- | --- | --- |
| Keep skip-first-draw only | Baseline; legacy 56–59% cross (60.8% in this spike's standard G6 baseline) | Insufficient in legacy evidence; risk grows as pace increases | **Not sufficient alone** |
| Second player +1 temporary primary capacity/available on first turn only | Starter G4: cross FP 53.8→46.3%, mirror 60→45%; package starter G6 FP unchanged 51.7%; package standard G6 FP **64.2% vs 60.8% baseline** | Too weak in standard legacy shells; simple, colored-consistent, no late-game distortion | **Use only as starter/small-comp or first piece**; alone not sufficient default (UF-P6) |
| **Second player +1 temporary primary capacity/available on each of their first two turns** | Package standard G6: cross FP **55.0%** (66/120), mirror FP **43.3%**, pacing 13.73 cross / 13.67 mirror; starter G6: cross FP **47.5%** (57/120), mirror FP **53.3%**, pacing 14.23 / 16.20, >20-turn share 6.0%, >24 share 1.3%, Government mirror 17.3 | More early mana (2 total), colored-consistent, no card/deck depletion; needs per-seat “first two turns” state and slightly helps expensive-curve shells more; could overcorrect in some slow shells | **Recommended default for Standard and Solo Starter** (both legacy probes inside 45–55% cross); configurable per format |
| Second player draws an extra card on their first turn (so 7 cards seen on turn 1 vs first player's 5) | Package standard G6: cross FP **57.5%** (69/120), mirror FP **50.0%**, pacing 13.71 / 13.97; starter G6: cross FP **45.8%** (55/120), mirror FP **56.7%**, pacing 14.28 / 15.87, >20-turn share 8.0%, >24 share 2.0%, Government mirror 17.3 | Simple rule (“second player draws 2 on first turn”); helps unit supply/consistency and keeps p90 slightly lower; but bigger card advantage/variance (+2 card swing from symmetric), helps draw-hungry shells more, slightly accelerates deck depletion; pushes starter FP to the lower band edge and standard slightly above 55% in legacy probe | **Recommended alternative / escalation**, especially if reset tests show two-turn capacity over- or under-corrects, or a format needs card-based rather than mana-based catch-up |
| Second player starts with +1 Shield / life | Defensive catch-up | Adds persistence/stall incentive; faction-dependent (Shield asymmetry); not unit-forward | Not recommended |
| First player's first turn has no Development or no Combat | Strong structural symmetry | Confusing exception; first turn becomes do-nothing; slows game; violates simple turn flow | Not recommended |
| Give first player a small handicap (e.g., start with 1 fewer card?) | Direct nerf | Punishes going first; unfun; weird for FFA/teams | Not recommended |
| Paired/random seating + initiative in all formats; rotate first seat in tests | Fair measurement and modest compensation | Team/FFA fairness is more complex | Pair with initiative; keep alternating seats |

- **Recommended first-player package (Proposed, UF-P6):** keep skip-first-draw
  (P-04) + add a **configurable second-player initiative**. Default
  recommendation for Standard and Solo Starter: **on each of the second
  player's first two turns, they get +1 temporary capacity and +1 available in
  their primary faction** (applied after Start refresh; removed at end of each
  of those turns). In the legacy G6 probes this landed starter cross FP 47.5%
  / single-format mirror 53.3%, and standard cross FP 55.0% / mirror 43.3%,
  with pacing preserved. If the reset's own two-bank probes show two-turn
  capacity overcorrects in a format, use (a) one-turn +1 temp capacity or
  (b) second player draws one extra card on their first turn; pick one per
  format from paired evidence, do not stack blindly. Config fields:
  `second_player_bonus_capacity_turns` (0/1/2), `second_player_first_turn_extra_draw`
  (0/1). Target cross 48–55% (hard 45–55%), mirror 48–55% (target) / 42–58%
  (hard, wider due to sample size at n≥60). Require two independent banks;
  treat single-bank n<80 as screen only.
- **Escalation ladder if confirmed first-player rates still outside bands:**
  (1) two-turn +1 capacity (default) or extra first-turn card (alternative);
  (2) combine one-turn capacity + extra card only if evidence shows a large
  residual edge; (3) do not use Shield/life catch-up (stall incentive) or
  first-player handicaps. Re-test after every compensation change; compensate
  only enough to enter band, not to “win” for the second player.
- **Interaction windows:** no stack; out-of-turn decisions are blocking,
  triggered Operations/abilities, and explicit effect choices. Keep that
  simple; avoid adding repeatable out-of-turn choices that slow play. The
  second-player initiative is a turn-start rule, not a new decision window.

### 2.9 Structural diagnoses (what the reset must fix)

| ID | Diagnosis | Evidence | Reset requirement |
| --- | --- | --- | --- |
| D1 | Units are the only capacity fuel, but legacy pool/tier quotas cap Units at 40–50% in Standard and tie Units/Operations at 40% in starters. | Legacy census; 645 mono vectors; max Units 16–20; no U≥22. | Hard Unit share floor + pool shape; Units majority in every tier/deck. |
| D2 | Unit supply is the binding constraint on both processing and board; one Unit cannot be both processed and deployed. | Exact DP table; expected Units seen by T6 ~4 at 40% vs ~6 at 60%. | 60% floor, 65–70% typical; limited non-ramp supply valves (tokens/recovery/selection). |
| D3 | Tier arithmetic forces exact 20/12/8 and legacy `tier_3`/`tier_1` content forces non-Unit slots (4 tier_3 Directives, 0 tier_1 Directives). | Tier caps sum 40; legacy tier counts. | Tier caps as ceilings summing >40; pool floors per tier; starter 3U+1I+1X. |
| D4 | Coalition secondary colored cards are unreliable because secondary capacity starts 0 and requires secondary Units/processing turns. | Secondary funding probabilities; legacy coalition base 12 primary/4 secondary Units. | Coalition Unit floor and secondary pip cap; dual Units as fixers. |
| D5 | Persistent uncapped Shield absorbing all drains + no bypass creates mirrors that stall/deck out. | Legacy Government mirror 24–32 turns, 19–25% deck-outs; drain_bypass −5.8 turns. | Temporary prevention/decay + strict lose-life bypass; no persistent uncapped Shield. |
| D6 | Combat stalls at parity (clear-at-End damage, no excess-to-player/evasion, unlimited blockers); no inevitability besides deck-out. | Legacy board presence/unitless Government; long mirrors; zero-value attacks. | Proactive reach/evasion in every faction pool; anti-stall guardrails; maybe combat capabilities; no free chaff loops. |
| D7 | Legacy pacing is 15–17 cross and 24–32 Government mirrors; first player ~57–59%; 30 life too high for damage rate. | Legacy reports + our baselines; life24 probe. | 24 life; second-player initiative; drain bypass; target 12–14 cross / ≤16 mirrors. |
| D8 | Legacy deck/card balance was warped by non-Unit engines/draw/ramp and tier quotas, not by Unit play. | Legacy reports; bot processed utility Units; Government unitless; Underworld over-draw. | Unit-forward pool + processing guardrails; no net-positive ramp/draw loops; guardrails and gates in §4–5. |

---

## 3. Structural targets and invariants for the reset

Every numeric target in §3 is **Proposed** unless described as an Established
constraint. These are the cross-cutting targets that faction pools, starter
decks, format data, and the balance suite should share; the parallel faction
spikes' composition/pacing targets should be reconciled to this table where
they differ (most already converge on 24–28 Units / 60–70% and 10–14-turn
goals).

### 3.1 What “unit-forward” means numerically and structurally

**Proposed definition.** A reset deck is *unit-forward* when:

1. **Units are strictly the most numerous card type** in every legal deck and
   in every starter/preset, and **Units are at least 60% of the deck (≥24 of
   40 cards)** in Standard and Solo Starter. Count only Unit cards in the
   40-card deck: Leader and Doctrine are outside; tokens are not deck cards and
   do not count; dual-faction and secondary-faction Unit cards count as Units.
2. **The pool makes this natural:** at least 8 Unit designs per faction
   (distributed across tiers; see pool floors), Units are the majority design
   type overall and in every tier, and the majority of every faction's
   playable cards are Units.
3. **The typical deck lands above the floor:** 26–28 Units (65–70%) for
   midrange/board decks; 24–25 (60–62%) for unit-light control/engine
   archetypes; 30–32 (75–80%) for dedicated swarm/token-payoff decks where
   supported by pool. “Fewer units” is a real archetype band (24–25), not a
   loophole to play 40–50% non-Units.
4. **Play is unit-forward:** in Standard games, a typical player deploys
   ≥6 Units per game, processes ≥0.8 Units per own turn, and deals ≥60% of
   damage through combat/reach carried by Units (telemetry targets; see §5).

#### 3.1.1 How to guarantee it: options compared

| Option | Rule | Guarantee | Pros | Cons / risk | Verdict |
| --- | --- | --- | --- | --- | --- |
| **A. Hard share floor (recommended)** | In Standard and Solo Starter: `Units ≥ 24` of 40 (60%). Enforce in `DeckValidation`/format schema; error `UNIT_MAJORITY_MIN` (or `TYPE_MINIMUM`). Since 24 > 16, Units are automatically strictly more numerous than any other type. | **Every legal deck, always** | Simple, transparent, deckbuilder-safe, directly matches processing math, leaves 16 non-Unit slots for real decks, aligns with faction spikes, works in all formats with same floor | Restricts “fewer-unit” control to 24U/16 non-U; needs pool supply (8 Unit designs/faction) and tier-cap fix; some faction identities must express control through unit-borne engines/removal instead of spell-heavy lists | **Recommended (UF-P1)** |
| B. Plurality only | `Units > max(I, D, O)`; no count floor | Weak: 17U/16D/7O passes; legacy Standard already mostly passes this (16U vs ≤12) | Max flexibility | Does not fix processing consistency or “units most numerous” intent; a 40%-unit deck can pass; legacy proves it is near-vacuous | Reject |
| C. Lower floor 20–22 | Units ≥20 (50%) or ≥22 (55%) and strictly largest | Medium | More room for non-Unit archetypes | DP shows 20U (50%) still misses ≥2 Units in 17% of opening hands and averages only ~3.8 processes +1.2 deployments by T6; 22U ~4.1+1.4; below the consistency goal; “fewer-unit” at 20U undermines the stated reason for the rule | Not recommended; 22 may be a fallback only if playtest shows 24 too restrictive |
| D. Soft incentive only (mechanics/pool) | No deckbuilding rule; rely on processing consistency and pool shape | None (only natural meta) | Maximum deckbuilding freedom; no forced filler | Legacy demonstrates 40%-unit legal decks and non-Unit engine dominance; designers/bots can under-build; a future set can silently break unit-forward; no enforceable invariant for tests | Not sufficient alone |
| E. Per-type caps instead of Unit floor | e.g., each non-Unit type ≤8 → Units ≥16; or ≤5 → ≥25 | Medium/high | Limits any single non-Unit type | Cap of 8 only gives 40% Units; cap of 5 forces ≥62.5% and hurts 8-Directive/Operation archetypes; less clear than a Unit floor; doesn't guarantee enough Unit supply unless cap total <16 | Reject; possible secondary cap on a single non-Unit type if desired |
| F. Soft target + hard gate only in tests | Deck generators/presets target 24–28; release audit fails decks under 60% | Weak for human deckbuilder | Flexible for future formats | Legal non-compliant decks still exist in game/UI; violates “every legal deck” requirement | Not sufficient alone |

**Recommended combination:** **A (hard 24/40 floor in Standard and Solo
Starter)** + **pool floors (UF-P3/UF-P4)** + **soft target 26–28** +
**starter recipe 3U/1I/1X (UF-P2)**. If the designer prefers to preserve a
smaller construction exception for future formats, keep the hard floor in
Standard/Solo Starter and define explicit format flags (e.g.,
`min_type_counts: {"unit": 24}`) rather than hardcoding globally; still default
every constructed Gen-1 format to 24.

#### 3.1.2 Arithmetic implied by the 24/40 floor

| Property | Value under 24/40 floor |
| --- | --- |
| Minimum Units | 24 of 40 (60%) |
| Maximum non-Units | 16 of 40 (40%) |
| Maximum any single non-Unit type | ≤16 (practically 8–10 by archetype/curve; typical split 6–8/4–6/4) |
| Minimum distinct Unit cards in Standard (max 4 copies/card) | 6 (automatic: 24/4 = 6); target 8–10 distinct in 26–28 Unit lists; pool has 8 Unit designs so 28 Units uses ≥7 distinct |
| Starter distinct Units | 3 design cards (`solo_starter` 8 copies each) = 24 Units |
| Unit items in opening hand (60% density) | Expected 3.00; P(≥1)=99.3%; P(≥2)=92.7% |
| Expected Units seen by own turn 6 (no draw) | 6.0 first player / 6.6 second player |
| Process-first expectation turns 1–6 | 4.38 processes + 1.62 deployments (first); 4.56 + 2.04 (second) |
| Non-Unit slot budget | 16 cards = e.g., 4–8 Directives, 4–6 Infrastructure, 2–4 Operations, or 0 Operations if desired |

#### 3.1.3 Unit curve guidance (Proposed; relative cost bands)

The reset cost schedule is being spiked in parallel; treat “cheap/mid/top”
relative to the reset mana-value breakpoints (legacy: cheap = MV1–2 playable
turns 1–2, mid = MV3–4, top = MV5+).

| Unit band | Share of Unit cards | Target count in a 26–28 Unit deck | Role |
| --- | ---: | ---: | --- |
| Cheap / early (playable turns 1–2) | 35–45% of Units (~14–18% of deck) | 10–12 Units | Processing fuel and early board; 24/40 opening P(≥2)=92.7% enables turn-1 process + deploy; at least 8 Units should cost cheap enough to deploy by turn 2 after processing |
| Mid (turns 3–4) | 40–50% of Units (~26–35% of deck) | 10–14 Units | Core identity/engine Units, unit-borne interaction/reach; the bulk of the curve |
| Top-end (turn 5+) | 10–20% of Units (~7–14% of deck) | 4–6 Units | Finishers/payoff engines; no more than 4–6 cards in the whole deck that cannot be processed/deployed early |

- Across the whole deck (including non-Units): **cheap 35–45%, mid 40–45%,
  top 10–15%**; avoid more than 4–6 total cards that are dead before turn 4.
- **Starter curve guidance:** the 3 tier_1 Unit designs should include at
  least one cheap/early Unit, one mid/board Unit, and one that offers
  interaction/reach or a scaling payoff; the two non-Unit designs should
  include at least one proactive/interaction card (Directive preferred over a
  second Operation trap) so starters teach interaction and do not repeat the
  legacy 0-Directive/16-Operation pattern.

#### 3.1.4 Per-faction pool floors and tier interaction (Proposed)

Under the current exact 20/12/8 tier caps and 4-copy limit, 24 Units need at
least 6 Unit designs and 28 Units need at least 7; supporting 32-Unit swarm
needs 8. The reset pool should supply **at least 8 Unit designs per faction**
and **at least 4 non-Unit designs per faction** (minimum 12 designs; more is
fine under a P-11-size ~20-card faction pool, which should stay Unit-majority):

| Pool bucket | Minimum per faction | Purpose |
| --- | ---: | --- |
| `tier_1` Unit designs | ≥3 (4 recommended) | Starter 3 Units ×8; mono Standard cheap Unit slots; 12–16 copies at 4 each |
| `tier_2` Unit designs | ≥2 (3 recommended) | Mid-curve identity Units; 8–12 copies |
| `tier_3` Unit designs | ≥2 (not 1 as in legacy) | Elite finishers/payoff Units; allows 28-Unit decks under exact 20/12/8 and removes forced tier_3 Directives |
| **Total Unit designs** | **≥8** | Max 32 Unit copies/faction at max 4 copies; supports 24–32 Unit archetypes |
| `tier_1` non-Unit designs | ≥2 (covering both a proactive Directive and/or Infrastructure/Operation) | 16 non-Unit slots; starter 2 non-Unit designs ×8; at least one interaction/reach card in tier_1 |
| `tier_2` / `tier_3` non-Unit designs | ≥1 each tier; **≥4 non-Unit designs total across ≥2 non-Unit types** | Non-Unit utility variety; at least one non-Unit design in every tier for tier-cap filling; Operations optional in any individual deck |
| Type share of pool designs | Units ≥60% overall; Units ≥50% of designs in **every tier**; no non-Unit type >25% of pool | Prevents another tier from becoming a forced non-Unit slot; guarantees pool supports unit-forward decks |
| Per-faction non-Unit coverage | At least 2 of the 3 non-Unit types represented; Directive + Infrastructure recommended minimum; Operations recommended but optional | Prevents a faction from having no proactive non-Unit interaction; preserves GAME_RULES §9.5 (Operations optional in deck) |

**Tier caps (Proposed UF-P3):** keep the tier framework (all cards tiered;
P-16 accepted; names/caps/ratios still U-13) but **change non-Leader tier
shared caps from exact quotas (20/12/8, sum 40) to ceilings whose sum exceeds
40** so deckbuilders choose their tier mix. Example proposed ceiling set:
`tier_1 24 / tier_2 16 / tier_3 12` (sum 52) with max 4 copies/card unchanged;
ratios 1.0/1.2/1.4 are a separate U-13 tuning decision. If the designer
prefers to keep 20/12/8 exact, then the pool floors above (`tier_1 ≥3` Unit
designs, `tier_2 ≥2`, `tier_3 ≥2`; non-Units ≥2/1/1) are **mandatory** or
24–28-Unit decks are illegal for some factions, and the reset should record
that the exact quota intentionally forces 8 tier_3 cards in every deck.
- Why ceilings >40: exact caps remove deckbuilding choice (legacy mono
  Standard has 645 vectors total, 35 or fewer for 4/5 factions, and 1 vector
  for a full 4×10 list); they force tier_3 cards even when a unit-heavy deck
  wants 12 tier_1/8 tier_2/4 tier_3 Units. Ceilings keep efficiency pressure
  without a rigid quota.
- Non-Unit cards remain fully playable: a 24-Unit deck can use up to 16
  non-Units; a 28-Unit deck can use 12 non-Units (e.g., 4/4/4 across types).
  Nothing in the rule bans a non-Unit type or requires Operations.

#### 3.1.5 Starter and preset templates (Proposed)

| Template | Recipe | Type mix | Notes |
| --- | --- | --- | --- |
| **Solo Starter / `solo_starter` (recommended)** | 40 cards, mono, `tier_1` only, 8 copies × 5 designs: **3 Unit + 1 Infrastructure + 1 Directive/Operation** | **24 U / 8 I / 8 D or O = 60% Units** | Replaces legacy 2U+1I+2O (16U/16O tie). Every faction's tier_1 pool must contain ≥3 Unit designs and ≥2 non-Unit designs. The non-Infrastructure design should be the faction's starter interaction/reach card (Directive for proactive; Operation if that faction's identity is trap-based); no faction gets a second pure trap by default. |
| Standard faction preset | 26–28 Units / 12–14 non-Units, 40 cards, max 4 copies | e.g., 12–16 U tier_1 + 8 U tier_2 + 4 U tier_3 | Generated/validated by deck-space starter/preset workflow; must satisfy UF-P1 and tier caps. |
| Standard “unit-light control/engine” preset | 24 Units / 16 non-Units | e.g., 12 U t1 + 8 U t2 + 4 U t3; non-Units 8 D / 4 I / 4 O | Demonstrates that “fewer Units” is a legal, viable archetype at the floor. |
| Standard “swarm/token payoff” preset | 28–30 Units / 10–12 non-Units | e.g., 16 U t1 + 8–12 U t2 + 4 U t3 | Requires 8 Unit designs/faction and tier ceiling support; tokens supplement but do not count toward Unit deck count. |
| Coalition 40-card preset | Primary 24–28 total, secondary 8–12, dual 0–8; overall Units 26–30 | e.g., 18–20 primary Units + 6–8 secondary/dual Units + non-Units | Must satisfy UF-P1 (24 Units total) and UF-P7 (≥8 secondary/dual Units; secondary non-Unit pip cap). |

### 3.2 Pacing targets (Proposed)

**Convention:** a *player-turn* is one player's turn (the engine's
`turn_number` and existing balance report `turns` unit); a *round* is one turn
by every living player (for 1v1, 2 player-turns = 1 round; teams divide turns
by player count; FFA rounds ≈ turns divided by initial living players, with
eliminated seats skipped). All targets below are stated in both where useful.

| Format / metric | Target (Proposed) | Hard screen / release gate (Proposed) | Diagnostic / notes |
| --- | --- | --- | --- |
| **1v1 cross-faction mean** | **12–14 player-turns** (6–7 rounds) | **10–16 player-turns** (faster than legacy 15–17; tighter than current 8–16 lower side to prevent rush-only) | Report mean, median, p90, p99, histogram; compare to legacy 15–17 |
| **1v1 cross p90 / tail** | p90 ≤18 player-turns; games >20 turns ≤10%; games >24 turns ≤2% | p90 ≤20; games >20 ≤15%; games >24 ≤5%; no game >30 without review | Detect bimodal/stall; target max game ~24–26; hard cap on max_actions still applies |
| **1v1 mirrors mean** | ≤16 player-turns (≤8 rounds); worst/control matchup ≤18 | ≤18 mean; any single faction mirror >20 or >5% mirror deck-outs fails; max ≤24 target | Legacy Government mirrors 24–32; reset must not re-create them |
| **1v1 mirror deck-outs** | 0% target | >2% in any confirmed bank fails (hard >5% overall) | Legacy 19–25% Government mirror deck-outs |
| **1v1 first-player** | 48–55% (P-12 target) | 45–55% cross; 42–58% mirror (wider mirror band due n; confirm two banks) | Require n≥150 cross and n≥60 mirrors per bank for decisions; legacy 56–59% cross, ~50–69% mirror |
| **2v2 / 3v3** | **5–7 rounds** mean | **4–9 rounds** mean; p90 ≤9 rounds; deck-outs ≤2% target / >5% hard | Legacy legacy 2v2 6.0–6.5, 3v3 6.0; 4–12 old band is too wide; also track first elimination round (target ~3–5) |
| **FFA3–FFA6** | **5–7 rounds** mean | **4–9 rounds** mean; p90 ≤9; first-seat share within fair share ±15 pts (existing); deck-outs ≤2% / >5% hard | Legacy rounds 7.0/6.1/5.4/5.0; ensure total turns scale ~players × rounds |
| **Actions** | Median 6–10 actions per player-turn; 1v1 game mean ≤140 actions | >12 actions/player-turn or >170 actions/game flagged/fails after review | Distinguishes trigger/decision bloat/loops from intentional length; report action distribution by format |
| **Board/economy diagnostics** | Processing ≥0.8/own turn; Units deployed ≥6/player/game; Units on battlefield at start of own turn 5 ≥2.0; combat share of damage dealt ≥60%; stalled turns (no attackers declared after turn 4) ≤20% | Processing <0.65; Units deployed <4/player/game; turn-5 board <1.0; combat share <50%; stalled turns >35% → investigation/failure after confirmation | All from public event log; add counters in §5.3 |
| **Deck-out** | ≤2% of all games; 0% of mirrors; no deck-out as dominant plan | >5% any format/bank fails; mirror deck-out >2% fails | Empty-deck loss (`P-10`) unchanged; draw guardrails in UF-P8 |

**What “up the pacing a little” means here:** legacy 1v1 cross sits at
~15–17 player-turns and Government mirrors at ~24–32; the target moves cross
down ~15–20% to 12–14 (about 1–2 fewer turns per player) and cuts the mirror
tail roughly in half (≤16–18), while explicit lower bounds (hard 10 player-turns
mean cross, 4 rounds teams/FFA) prevent the game becoming an all-in rush.
Faction/archetype means should sit in a 10–15 band; a slow control faction may
average 14–15 but must not have >20-turn mirrors or deck-out as its win route.

### 3.3 Pacing levers considered (impact, tradeoff, risk, approval)

| Lever | Expected impact | Tradeoff / risk | Approval / classification | Verdict |
| --- | --- | --- | --- | --- |
| **Starting life 30 → 24** (alt 26) | Legacy probe: cross 16.1→14.7 (−9%), Government mirror 26.8→22.5 (−16%); 26 gives roughly half the speed-up; 6 fewer damage needed; simple global rule | Faster clock can amplify first-player/tempo; aggro and burn get stronger; defensive/control identity needs unit-borne defense; must pair with first-player compensation; changes accepted P-04 | **Designer approval required** (GAME_RULES §1.2; UF-P4) | **Recommended: 24** (26 as conservative fallback) |
| **Strict life-loss bypass + prevention expiry/rework** (Ward/decaying Shield; drains use `lose_life`) | Legacy probe: drain_bypass alone cut Government mirror 26.8→21.0; removes the “no clock + Shield wall” mirror; makes non-combat clocks meaningful | Government/defensive cards must be redesigned around temporary prevention or unit-borne defense; aggro/drain gets reach through prevention; changes I-48 Shield semantics if global; content validator must align rules text and op | **Designer approval required** for Shield/Ward rule (§10.6); content use of `lose_life` is also a rules-text/data semantics fix (UF-P5) | **Recommended**; cap alone is not enough (probe: zero effect) |
| **Second-player initiative (configurable): keep skip-first-draw + +1 temporary primary capacity on each of the second player's first two turns** (alt: extra card on their first turn; one-turn capacity if starter overcorrects) | Legacy starter probe one-turn: cross FP 53.8→46.3%, mirror 60→45% at G4; package starter G6 FP 51.7%. Standard G6 package: one-turn 64.2% (too weak), two-turn **55.0%** cross / 43.3% mirror, extra card **57.5%** / 50.0%; pacing remains ~13.7 cross | One-turn is too small in standard shells; two-turn/extra card are stronger and may overcorrect some formats; needs per-format config and two-bank paired validation; adds small turn-start state | **Designer approval required** (changes P-04 first-turn compensation; UF-P6) | **Recommended: two-turn temp capacity default; extra-card alt; config per format; validate on reset content and re-tune via escalation ladder** |
| **Combat capability hooks** (excess-to-player/trample, evasion/unblockable, must-block/taunt, first-strike-like; pin/removal) | Break board parity stalls; give attacking decisions and Unit-driven reach; reduce long games without lowering life | Adds combat keywords/complexity (core-mechanics spike defers full combat complexity to U-CM3); could snowball if cheap evasion; design space only, not a default rule | **Designer decision (U-CM3)**; implementation of hooks can be implementation choice if vocabulary approved | **Recommended as a small card-pool toolkit**, not baseline combat rewrite; preserve P-06 simultaneous/lethal-order rules |
| **Unit-majority floor + pool shape** (24/40, 8 Unit designs/faction) | Early board/process consistency; more Units deployed; reduces “do-nothing engine” decks; indirectly shortens games | Requires pool expansion/redesign; forces 24+ units even in spell/control shells; filler risk; test “fewer-unit” at floor remains viable | **Designer approval required** for hard format rule (UF-P1..P4) | **Recommended core enabler** |
| **Reduce non-Unit engine/draw loops; modest draw/selection** | Fewer non-interactive draws/deck-outs; preserves deck slots for Units; lowers hand hoarding; more combat | Some combo/control archetypes lose power; must keep non-Unit cards exciting; card-design/bot guardrails | Card design delegated to agent; rule changes only if caps/hand limit added (UF-P8/U-U9) | **Recommended guardrail** |
| **Starting resource curve** (start 2 capacity; free first process; reduce colored pips) | Would speed early turns | Snowballs (more mana faster), reduces Unit-as-resource tension, changes accepted P-01; legacy Industry ramp was already too fast; broad balance risk | **Designer approval required** (P-01) | **Not recommended**; keep 1 primary + once/turn processing |
| **Turn structure changes** (extra combat phase, upkeep/start escalation, draw 2/turn) | Extra draw could help Unit supply; extra combat speeds damage | Extra draw accelerates deck-out/variance and reduces processing tradeoff; extra combat snowballs board; changes P-04/P-05/P-06; UI/bot complexity | **Designer approval** | **Not recommended**; draw can be card-level/limited; keep 5-phase turn |
| **Deck size 40 → 30** | Shorter deck-out horizon; hand consistency | Legacy tests: 30-card starters had 6.2% cross deck-outs, 25.9-turn Government mirrors, worse spread; changes accepted P-03; deck-out becomes a clock | **Designer approval** (P-03/U-06) | **Not recommended**; keep 40 |
| **Cheap/repeatable board wipes & defensive tools** | Could reset stalls | Recurring wipes erase unit-forward boards, slow games, create control mirrors; violates unit-forward intent | Card-pool guardrail; rule change only if new wipe mechanics | **Limited/expensive only** (UF-P9) |
| **Hand-size limit / deck-out rule** | Hand limit punishes hoarding; changing deck-out to fatigue/damage speeds inevitability | New rule complexity; deck-out already punished and game should end before turn ~20; limits can hurt draw/processing sequences | Optional rule change (designer); content guardrail otherwise | **Keep P-10; optional hand limit 8 as later tuning (UF-U9)** |
| **Price/cap non-combat clocks** (Debt/Drain/bleed) | Gives shields a reason not to be enough; shortens control mirrors | Could make drain too strong/unfun; need counterplay; Shield interaction must be clarified | Card design / U-13; rule clarifications via UF-P5 | **Recommended** as part of UF-P5/P9 |

### 3.4 Processing, capacity consistency, and non-Unit playability

**Recommendation: keep the accepted processing core unchanged; solve
consistency with Unit density, not extra ramp.** Keep `P-01`/`P-14`/I-51:

- once per own Development Phase, process one **Unit** from hand into the
  Processing Zone; +1 capacity and +1 available immediately in its faction;
  dual-faction Unit chooses one faction; non-Units cannot be processed;
  leaving the Processing Zone removes 1 capacity (existing I-51, U-16).

Why no change is needed once the floor is 24/40:

- 24/40 already gives 99.3% opening P(≥1 Unit), 92.7% P(≥2), and ~0.9–1.0
  process/turn early. Extra processing is not needed for baseline consistency
  and re-creates the legacy snowball (legacy Assembly Line/extra processing
  probes showed large swing; `economy-and-ramp.md`).
- Processing is already the clean unit-density reward: more Units in deck →
  more fuel and bodies. Additional payoffs can be **card-level**
  (`unit_processed`/`card_processed` triggers, “when you process” payoffs,
  reclaim/recovery at the cost of capacity) rather than global ramp.

**Processing/capacity guardrails (UF-P8):**

1. **No net-positive capacity ramp loops.** A card/ability should not both
   refund its own cost and permanently increase capacity in the same turn, nor
   produce more available mana than it costs while raising capacity, unless
   explicitly temporary/conditional and capped. Prefer patterns: temporary
   “+N available this turn” credit with a drawback (e.g., cost/life/Debt
   choice), one-shot Infrastructure with a real cost, or conditional capacity
   (+1 only if condition) with once-per-turn limit.
2. **Cap permanent capacity growth outside processing.** If `gain_resource_capacity`
   /`extra_processing` exist at all, cap recurring capacity gain at **+1 per
   turn** per player/source, make extra processing **once per turn extra at
   most** and costed (mana/card/sacrifice), and never allow generic capacity
   to pay colored pips. No unlimited “gain N generic capacity each turn”
   passive without a real ongoing cost; cost model weights for capacity/extra
   processing must be recalibrated upward from legacy (legacy mispriced it and
   bots overvalued/abused it).
3. **Keep colored pips as the real constraint.** Generic capacity remains
   optional/limited (U-16); pips require faction Units/effects. Coalitions use
   secondary/dual Units (UF-P7) rather than generic substitution.
4. **Card draw/selection must not replace Units as the capacity engine.**
   Prefer deterministic selection/filtering, recovery/reclaim, or modest
   one-shot draw over repeatable “draw 2 every turn” engines. Avoid net
   card-positive loops (no free repeatable draw >1/turn; draw spells should
   cost mana and not also produce bodies/capacity for free). Total effect
   draws per player per game target ~2–6 (legacy Underworld 15+ draws/game was
   pathological); keep hand growth in check; optional hand size cap 8 (UF-U9).
   A deck with only occasional draw must remain fully viable.
5. **Tokens are supplementary, never the Unit-density loophole.** Tokens do
   not count toward the 24-Unit deck floor and cannot be processed. Token
   creation should be capped (once per turn / on deployment or one-shot
   Operations/Directives), tokens should not be free repeatable blockers
   (guardrails §3.5), and token-heavy decks still need 24+ real Unit cards.
6. **Keep non-Units high-impact and playable.** With 16 non-Unit slots and a
   24-Unit floor, non-Units need to matter: give each faction at least one
   proactive non-Unit interaction/reach card in `tier_1`, distribute non-Unit
   designs across tiers, avoid mandatory “you must draw Infrastructure or
   fall behind” engines, and keep Operations optional (`GAME_RULES` §9.5; a
   deck with zero Operations must be fully playable). Non-Units should be
   efficient at what Units cannot do (removal, controlled card flow,
   persistent engines, trap interaction), not strictly weaker Units; at the
   same time they must not be so efficient that 16 slots of them dominate
   Units.
7. **Validate the floor is not a trap.** In deck-space/audit simulations,
   test 24-Unit “unit-light” lists alongside 26–28 and 30–32; a faction whose
   24-Unit lists systematically lose to its 28-Unit lists is failing the
   “fewer unit archetype still viable” goal (investigate pool/payoffs, not
   raise the floor automatically).

### 3.5 Anti-stall: structural rules and card-pool guardrails

Stalls in legacy came from a small number of repeatable patterns. The reset
should prevent them at the rule/validator level where cheap, and otherwise at
the card-pool design and simulation-gate level.

| Rule / guardrail | Type | Requirement | Why / legacy evidence |
| --- | --- | --- | --- |
| **UF-P5a: Separate damage from life loss** | Rule clarification + content rule | Effects whose text says “loses N life” / tax / bleed must use unpreventable `lose_life` semantics (bypasses Shield/Ward/prevention). Shield/Ward absorbs only damage (combat/effect damage). In reset, make the distinction explicit in the effect vocabulary and validator; do not encode opponent life loss as shield-absorbable `deal_damage_to_player`. | Legacy `drain_bypass` probe cut Government mirror 26.8→21.0; rules already say `lose_life` bypasses Shield (§10.3/§10.6) while legacy content violated it. |
| **UF-P5b: Prevention must expire or be capped/decayed** | Rule change (Proposed) | Replace persistent uncapped Shield with temporary **Ward** (absorbs up to N damage, expires at start of your next turn) or, if Shield stays, cap it (e.g., ≤5) **and** decay it at start of owner's turn (e.g., −1/−2) or clear it; no repeatable free Shield each turn on a body/Infrastructure without cost/limit. | Legacy Shield persists/refills; cap 5 alone had zero effect on legacy starter results; Government mirrors 24–32 turns and 19–25% deck-outs. Temporary prevention keeps defense meaningful for a combat cycle without stacking into a wall. |
| **R4: Every faction has a proactive clock** | Pool guardrail + simulation gate | Each faction pool has at least 2 low/mid-tier proactive reach/evasion/attack-payoff cards that can end a game without the opponent attacking first; non-combat clocks use life-loss (not Shield-absorbable) and are costed/targeted; combat/reach clocks dominate damage dealt (≥60%). | Legacy Government was reactive/unit-light (0.4–1.0 Units at turn 5; ~7–20% combat damage share) and could not close; its only clock was the opponent attacking. |
| **R5: Board-stall breakers are Unit-driven and bounded** | Pool guardrail / core-mechanics hooks (U-CM3) | Provide reach through Units: excess damage to player/trample, evasion/unblockable, must-block/taunt, attack-triggered life loss, limited pin/removal. No cheap repeatable full board freeze or “skip combat” lock; mass removal costs ≥5 and is non-recurring (e.g., once per game or Sorcery-speed with real cost). Each faction gets at least one stall-breaker at low/mid tier. | Legacy combat: damage clears at End, unlimited blockers, no excess-to-player; at parity neither side attacks; legacy data show long mirrors and low attack damage in Government games. |
| **R6: Token/blocker loops blocked** | Pool guardrail | No repeatable free token blocker engine (e.g., “create a 1/1 every turn” at no cost) without payment/cap; tokens created once per turn/attack or by one-shot cards; tokens enter with summoning sickness and should not be strictly better blockers than real Units (consider `cannot_block` or must-attack token types per faction reset, U-CM/UF-U11); tokens can never be processed. | Legacy tokens could block immediately (summoning sickness allows blocking) and persisted; Spare Parts/Counterattack loops and crude bot patch caused token flood (~300 tokens/160 games, Military 82.8%). Tokens are fine as unit-forward bodies but must not replace real Units or create chaff stalls. |
| **R7: No indefinite lock loops** | Pool guardrail + tests | Pin/stun/tap effects: no repeatable zero/cheap lock on the same Unit without cost/limit; pin expires at controller's next Start Phase (existing); no “skip draw/development/combat” hard locks; no 2-card infinite loops; Operations are one-shot consumed on trigger; cost reductions capped. | Legacy Pin mostly lasted one combat; repeated Pin/Operation loops could deny attacks; one-shot Operations and deterministic loops must be tested with regression scenarios. |
| **R8: Draw/deck-out sanity** | Pool guardrail + rule kept | Keep empty-deck loss (P-10); cap raw/recursive draw (UF-P8); no “draw your deck” alternate win; no discard-lock that leaves opponent with zero playable cards; long-game checks at >20 turns. | Legacy Commerce/Underworld draw engines caused deck-out and non-interactive shares; Government mirror deck-outs. With faster target length, deck-out should be rare (≤2% games). |
| **R9: Defensive tools convert or expire** | Pool guardrail | Static defensive cards should either trade/attack later or convert to offense; aura/tax/punishment cards must have a finite effect (once per turn, capped) and not suppress all attacks; “when attacked” triggers should advance your clock (damage/life loss/token attacker) rather than only heal/prevent. | Legacy Government attack-tax + persistent Shield created passive mirrors; defensive tools should create decisions/clock, not remove combat. |

### 3.6 First-player fairness and interaction windows

- The recommended first-player package is in §2.8: keep skip-first-draw
  (P-04) + add a **configurable second-player initiative** (UF-P6). Default
  for Standard: **+1 temporary primary capacity/available on each of the
  second player's first two turns**; alternative: **second player draws one
  extra card on their first turn**. One-turn capacity remains useful for
  starter/slow shells where two-turn overcorrects, but it was insufficient in
  the legacy standard G6 probe. Store the choice in format config so it can
  be tuned per format after paired tests.
- **Escalation ladder if confirmed first-player rates remain outside bands on
  reset content:** (1) one-turn +1 temp primary capacity (smallest); (2)
  two-turn +1 temp primary capacity (recommended Standard default); (3)
  second player draws one extra card on first turn; (4) combine one-turn
  capacity + extra card only if residual edge is large; (5) do not use
  Shield/life catch-up (stall incentive) or first-player handicaps. Do not
  combine levers blindly; choose per format from paired results across two
  banks. Legacy standard G6 probe shows the one-turn compensation can be
  insufficient (package FP 64.2% vs 60.8% baseline; two-turn 55.0%, extra card
  57.5%); the reset must re-test, not assume.
- **Team/FFA:** alternating seating (`A-B-A-B`, `A-B-C-A-B-C`, FFA seat
  order) stays accepted (§2.4); first seat/team still gets first development;
  apply the same second-player/seat initiative only to the seat immediately
  after the first (FFA: seat after first) or test per format. Rotate first
  seat across all seats in simulations (existing metrics spike recommends
  this).
- **Interaction windows:** keep the accepted no-stack / no-priority baseline
  (P-05); Operations are the primary reactive window (P-09); avoid adding
  per-trigger choices that lengthen turns. Interaction should be proactive or
  unit-borne where possible so that board development and attacks remain the
  main pace drivers; existing Operations must remain optional (§9.5).

---

## 4. Proposed rule, economy, and format change package

Priority order: **P0 = designer decisions/format foundations that block
content/reset work; P1 = engine/content guardrails and simulation gates; P2 =
tuning and extensions.** Expected impact is directional; validate with paired
pre/post runs on reset content and two seed banks (see §5).

### 4.1 Prioritized package

| ID | Change | Type | Expected impact | Tradeoffs / risks | Classification / approval |
| --- | --- | --- | --- | --- | --- |
| **UF-P1** | **Unit-majority floor:** Standard and Solo Starter require Unit cards ≥24 of 40 (60%); Units strictly greater than any other type (automatic at 24/40). Add format schema field(s), e.g. `min_type_counts: {"unit": 24}` or `min_type_share: {"unit": 0.6}`; `DeckValidation` error `UNIT_MAJORITY_MIN`; validation/unit tests; deckbuilder UI hint. | Format + rule (deck construction) | Guarantees unit-forward every legal deck; lifts opening P(≥2 Units) from 67.7% to 92.7%; enables consistent processing/capacity without ramp; raises deployed Units/board presence; supports faster games | Cuts non-Unit slots to 16; limits “fewer-unit” archetypes to 24U/16 non-U; requires pool supply (UF-P3) and tier cap fix; could lead to filler Units if pool lacks quality cheap Units | **Proposed; designer approval needed** (changes P-03/P-16 §2.2 deck construction) |
| **UF-P2** | **Starter recipe:** `solo_starter` = 40 cards, mono, `tier_1` only, 8 copies × 5 designs: **3 Unit + 1 Infrastructure + 1 Directive/Operation**; every faction has ≥3 tier_1 Unit designs and ≥2 tier_1 non-Unit designs; include a starter interaction/reach card, avoid 0-Directive/two-Operation legacy pattern. | Format + pool/content | Fixes legacy starter tie (16U/16O); 24 Units (60%); reliable turn-1 process+deploy; teaches unit-forward play | Forces `tier_1` pool changes for all factions; if 8-copy starter recipe is changed, update decks/tests/progression docs (P-17/U-14); starter balance must be re-derived | **Proposed; designer approval** (starter format/content; P-17/U-14/U-15) |
| **UF-P3** | **Tier ceilings + pool floors:** change non-Leader tier shared caps from exact quota (20/12/8=40) to ceilings summing >40 (e.g., 24/16/12=52), max 4 copies/card; per faction pool ≥8 Unit designs (3+/2+/2+ across t1/t2/t3; 4/2/2 or 3/3/2 to support 32) and ≥4 non-Unit designs (≥2 non-Unit types; every tier represented; Units ≥60% of pool designs and ≥50% in every tier). If exact 20/12/8 is kept, enforce these pool floors as mandatory. | Format + content/pool | Lets 24–32-Unit decks exist across tiers; removes forced tier_3 Directive copies; lets deckbuilders choose tier mix; supports fewer-unit and swarm archetypes | Touches P-16/U-13 provisional tier values; changes deck-space/schema/tests/legacy presets; requires content authoring of more Unit designs; possible power shift toward high tiers if ratios unchanged (U-13 tune after) | **Proposed; designer approval** for cap values/ceilings (U-13); pool floors are implementation/content guardrails |
| **UF-P4** | **Starting life 30 → 24** (fallback 26). Update `GAME_RULES` §1.2, `format.schema`/formats, engine default, tests, balance docs. | Rule/economy (global) | Legacy probe: cross 16.1→14.7 (−9%), Government mirror 26.8→22.5; expected −1–2 turns cross and −3–6 turns mirrors on legacy; accelerates endgame without changing card balance | Faster clock aids aggro/burn and first-player tempo; reduces room for slow control; needs first-player comp + anti-stall rules together; changes accepted P-04 | **Proposed; designer approval required** (P-04/U-06 baseline) |
| **UF-P5** | **Damage vs life-loss separation + prevention rework:** (a) all non-combat drain/tax/life-loss effects use unpreventable `lose_life` semantics; prevention absorbs damage only; validator/lint enforces wording/op alignment. (b) Replace persistent uncapped Shield with temporary **Ward** (absorbs N damage, expires at start of your next turn) or, if Shield is kept, cap ≤5 + decay 2 at owner's Start Phase (or clear at start); no repeatable free Shield every turn without cost/limit. Update GAME_RULES §10.3/§10.6, effect vocabulary/schema (new Ward counter/status + expiry hook), UI, bot, tests, docs. | Rule + mechanics library + content | Eliminates Shield-wall mirrors; legacy drain bypass alone cut Government mirror 26.8→21.0; makes non-combat clocks real; reduces deck-out mirrors; supports unit-forward defense (Ward on units/players) | Government/defensive identities need redesign around expiring prevention/unit-borne defense; new status/hook work (core-mechanics spike already proposes generic counters/status hooks); cap-only fix was ineffective in legacy probe; changes I-48 Shield semantics | **Proposed; designer approval required** (I-48/GAME_RULES §10.6; core mechanics U-CM5/U-CM6) |
| **UF-P6** | **Second-player initiative:** keep skip-first-draw; add configurable compensation for the second player. Recommended default: **+1 temporary capacity and +1 available in their primary faction on each of their first two turns** (applied after Start refresh, removed at end of each turn). Alternative: **draw one extra card on their first turn**; smaller one-turn capacity option stays configurable. Format fields e.g. `second_player_bonus_capacity_turns` (0/1/2), `second_player_first_turn_extra_draw` (0/1). Update GAME_RULES §2.5, formats, engine start/turn flow, PlayerView/telemetry, tests. | Rule (turn order/fairness) | Legacy probes: starter G4 one-turn cross FP 53.8→46.3%, mirror 60→45%; starter G6 package one-turn FP 51.7%; standard G6 package one-turn 64.2% (insufficient), two-turn **55.0%** / mirror 43.3%, extra card 57.5% / mirror 50.0%; pacing kept (~13.7 cross) | Too weak in standard shells if one-turn only; stronger options can overcorrect; needs per-format tuning and paired validation; small per-seat state; changes P-04. Not a stall/Shield comp | **Proposed; designer approval required** (P-04 §2.5) |
| **UF-P7** | **Coalition colored consistency:** every coalition deck must include ≥8 secondary-only or dual-faction Units (of its 24+ total Units); secondary-only non-Unit cards should require at most 1 secondary colored pip (2+ secondary pips only on dual-faction cards or when ≥10 secondary/dual Units are present). Dual-faction Units choose either faction when processed (existing P-01). Enforce in format/DeckValidation or card schema/content lint; deckbuilder tooltip. | Deckbuilding rule + card-pool guardrail | Fixes secondary colored card stranding; makes coalitions genuinely playable and unit-forward; reduces “dead secondary non-Units” and primary capacity tax; gives dual Units a clear role | Restricts coalition deck construction and non-Unit pip design; needs dual/secondary Unit pool supply (≥2-3 secondary/dual Unit designs per pair?); secondary Unit floor may squeeze dual slots (≤8 dual, ≤12 secondary) — test all 20 ordered pairs | **Proposed; designer approval** for deck rule; pip guideline is content guardrail |
| **UF-P8** | **Processing/economy guardrails:** keep once-per-turn Unit-only processing (+1 capacity/+1 available; dual choice; leaving removes capacity). No net-positive ramp loops; cap any non-processing capacity/extra processing at +1 per turn, costed/conditional/temporary; generic capacity only pays generic; no free repeatable draw >1/turn; modest draw/selection; cost model reweights capacity/extra processing; tokens don't count toward Unit floor; optional `unit_processed` trigger for card payoffs. | Card-design guardrails + cost-model/config | Prevents legacy Industry-style ramp snowball and draw/deck-out engines; keeps Unit density as the ramp path; preserves non-Unit playability via impact/tempo not free mana | Designers lose easy ramp/draw archetypes; requires cost-model recalibration and bot updates; enforcing “no net-positive ramp” needs content lint/review rules; possible disputes on what counts as temporary | **Implementation choice within accepted P-01/P-14** for guardrails; cost-model weights/U-17 tuning; any rule text change → designer review |
| **UF-P9** | **Anti-stall pool guardrails (R4–R9):** every faction has ≥2 proactive low/mid-tier clock/reach cards; no repeatable free blockers/token floods/locks; defense expires or converts; wipes expensive/non-recurring; pin/removal costed; draw/deck-out caps; add combat reach tools (excess-to-player, evasion, must-block, pin) via core capability hooks (U-CM3). | Content/pool guardrails + optional combat vocabulary | Break parity stalls; shorten mirrors; keep games decided by board/combat/reach; ensure every faction can close | Kitchen-sink keyword risk; combat hooks/extra keywords add complexity and bot/UI work; some control identities need redesign (Ward/lose-life); requires scenario/regression tests for loops | **Card-design (agent delegated) + designer approval for new combat keywords (U-CM3)**; rules document if vocabulary added |
| **UF-P10** | **Deckbuilding/preset/curve guardrails:** Standard presets 26–28 Units; include 24-U “fewer-unit” and 28–30-U swarm exemplars; starter 24U; archetype recipes update `unit_heavy` min 18→24, add unit-light floor 24 and no-Operations valid recipe; distinct Unit targets; curve 35–45% cheap/40–45% mid/10–15% top; don't count tokens; presets derived/validated by deck-space tooling; all legal generated decks pass UF-P1/UF-P7. | Deckbuilding tooling/config + preset content | Makes unit-forward visible in shipped presets and tests; prevents deck-space generators from producing illegal/non-unit decks; measures archetype viability at floor/typical/swarm | Presets must be regenerated/rebalanced after pool creation; deck-space counts/census tests change; existing legacy presets are invalid under UF-P1 (expected for reset) | **Implementation choice** (tooling/config) + content under designer's reset direction |
| **UF-P11** | **Telemetry + acceptance gates:** add per-seat counters `units_deployed`, `cards_played_by_type`, `combat_damage_to_player` vs `effect_damage_to_player`/`life_lost`, `turns_without_attack`, `first_elimination_round`, `units_on_battlefield_at_turn5`, `processing_rate`, board-unit count histogram, `second_player_bonus_spent` etc.; add p90/p99/tail and deck-out metrics to release requirements; implement gates in `data/sim/release-requirements.json` / `balance_gate.py` and deck-space validators; paired A/B workflow with two seed banks. | Tooling/balance gates | Turns target into enforceable release checks; makes unit-forward and anti-stall measurable; prevents legacy silent regressions (mirror deck-outs, non-interactive wins, ramp snowballs) | Requires bot coverage of new ops/statuses (Ward/Debt/Edict etc.) before evidence is valid; larger samples for tail/first-player/mirror gates; gate calibration U-18; simulation time | **Implementation choice** (tooling) + **Proposed thresholds** (designer approves §5 bands) |

### 4.2 Card-pool and deckbuilding guardrails (summary register)

| ID | Guardrail | Scope / enforcement | Classification |
| --- | --- | --- | --- |
| UF-G1 | Legal decks have ≥24 Units (60%) and Units strictly largest type; Standard/Solo Starter default | Format schema + DeckValidation + tests + UI; all presets/generators | Proposed rule (designer approval) |
| UF-G2 | Per-faction pool ≥8 Unit designs + ≥4 non-Unit designs; ≥3/2/2+ Unit designs by tier; ≥2/1/1 non-Unit designs by tier; Units majority in every tier; ≥2 non-Unit types per faction | Content validation + design checklist | Proposed pool invariant |
| UF-G3 | Starter template 3U+1I+1X ×8 copies; tier_1 pool per faction has ≥3 Unit + ≥2 non-Unit designs; at least one interaction/reach card in tier_1 | `solo_starter` content + validation + progression docs | Proposed (designer approval for format) |
| UF-G4 | Every faction has a proactive clock/reach package; no repeatable full prevention/lock/free blocker loops; defensive tools expire/convert/cost; wipes expensive/non-recurring | Content review + scenario probe + regression tests + simulation gates | Proposed content guardrail |
| UF-G5 | No net-positive capacity ramp; non-processing capacity/extra processing capped +1/turn, costed/temporary; generic only pays generic; draw/selection bounded; no free repeatable draw >1/turn | Cost-model + content lint/review + bot tests + simulation telemetry | Proposed content/economy guardrail |
| UF-G6 | Coalition: ≥8 secondary/dual Units; secondary-only non-Unit cards ≤1 secondary pip unless ≥10 secondary/dual Units; dual Units choose faction when processed; dual ≥1 Unit design per pair if possible | Format schema/DeckValidation or content lint + all 20 ordered pair presets tested | Proposed (designer approval for deck rule) |
| UF-G7 | Tokens do not count toward Unit floor; cannot be processed; creation capped; repeated token generators limited; token bodies need a clear role and cannot be strictly better free blockers | Content design + validator/rules docs + telemetry (`tokens_created`, token wins/block share) | Proposed content guardrail |
| UF-G8 | Deck archetype envelopes: unit-light 24–25, standard 26–28, swarm 28–32; curve cheap 35–45% / mid 40–45% / top 10–15%; at least ~8 cheap Units in 26–28 lists; ≤4–6 dead-early cards; Standard ≥6 distinct Units (automatic at 24 with max 4); no 1-card stacks | Deck-space recipes/config + preset review + static metrics | Proposed tooling/content guardrail |
| UF-G9 | Non-Unit cards must be attractive but not mandatory: each faction has at least one non-Unit interaction/reach card in tier_1; Operations remain optional in decks; test 24-U lists with 0 Operations and 8+ Directives; non-Unit play rate tracked | Content review + deck-space audit + telemetry | Proposed pool guardrail |
| UF-G10 | Combat/stall tools: reserve capability hooks for excess-to-player/evasion/must-block/pin; cap cheap removal; mass removal ≥5 MV/non-recurring; no “prevent all damage for a turn” under 5 MV; no repeatable forced-skip-combat | Content design + core hooks (U-CM3) + scenario tests | Proposed guardrail (designer for new keywords) |

### 4.3 Starter, preset, and curve templates (summary)

- **Solo starter (8×5 tier_1):** 3 Unit (one cheap/early, one mid/board,
  one interaction/reach or scaling payoff), 1 Infrastructure, 1
  Directive/Operation interaction; Leader + Doctrine primary-only. 24 Units /
  8 Infrastructure / 8 other = 60% Units. Example template by role, not card
  names: `tier_1 Unit (cheap)` ×8, `tier_1 Unit (mid/board)` ×8,
  `tier_1 Unit (interaction/reach)` ×8, `tier_1 Infrastructure` ×8, `tier_1
  Directive/Operation` ×8.
- **Standard mono preset:** 26–28 Units (e.g., 12–16 tier_1 + 8 tier_2 + 4–8
  tier_3), 12–14 non-Units (4–6 Infrastructure, 4–6 Directive, 0–4 Operation);
  curve cheap 35–45% / mid 40–45% / top 10–15%; Units as largest type at 60–70%.
- **Standard unit-light control preset:** 24 Units / 16 non-Units (8
  Directive / 4 Infrastructure / 4 Operation or 6/6/4), 60% Units; must remain
  within 10–15 turns and not rely on deck-out; non-combat drain/removal
  uses life-loss or unit-borne clocks.
- **Coalition preset:** primary 16–20 Units + secondary/dual 8–10 Units (total
  24–30), secondary-only non-Unit cards mostly costed with generic/primary
  pips plus at most 1 secondary pip; dual Units flexible. Distinct Units target
  8–10 names.
- **Auto-deck/progression:** if single-player progression survives the reset,
  update auto-deck templates and unlock pools to preserve ≥24 Units at every
  step (or explicitly label starter-only exceptions with designer sign-off,
  U-14/U-15/U-17).

---

## 5. Measurable acceptance metrics and gates

Use the existing deterministic balance framework (`docs/BALANCE_FRAMEWORK.md`,
`tools/balance_report.py`, `tools/balance_gate.py`, deck-space utilities) with
two-bank confirmation and paired before/after comparisons. Gates below are
**Proposed**; existing `data/sim/release-requirements.json` values are
Proposed too. Do not hard-gate a metric until its bot/telemetry source covers
the relevant mechanics and the gate is calibrated (U-18).

### 5.1 Structural / deterministic gates (must always pass; CI-able without simulation except validation)

| ID | Check | Pass condition | Enforcement |
| --- | --- | --- | --- |
| UF-M1 | Unit floor in every legal deck | All legal Standard and Solo Starter decks (presets, archetype recipes, generators, valid deck fixtures) have Units ≥24/40 (60%) and Units > each other type; negative fixtures (16U/16O etc.) fail with `UNIT_MAJORITY_MIN` | `DeckValidation` tests, content validation, deck-space census |
| UF-M2 | Pool shape | Every faction has ≥8 Unit designs, ≥3/2/2 by tier, ≥4 non-Unit designs, ≥2/1/1 non-Unit by tier, ≥2 non-Unit types, Units ≥60% of pool designs and ≥50% per tier; `tier_1` has ≥3 Unit + ≥2 non-Unit designs | Content validation tests (`tools/validate_content.py`, Godot content tests) |
| UF-M3 | Starter recipe | All five `solo_starter` decks are 40 cards, mono, tier_1-only, 3 Unit/1 Infrastructure/1 other ×8 = 24 Units (60%); legal under UF-P1; default Leaders/Doctrines valid | Content/deck tests, deck-space legality |
| UF-M4 | Tier/format legality | Tier ceilings sum >40 (if UF-P3 adopted) or exact caps with pool floors; max 4 copies; primary ≥20/secondary ≤12/dual ≤8 for coalitions; all 20 ordered coalition presets legal; `unit_heavy` recipe min ≥24; no Operations required | Format/schema tests, deck-space counts/legality |
| UF-M5 | Safety invariants | 0 engine/setup errors, 0 unfinished/max-action loops, 0 draws except explicit draw rules, 100% scenario-probe coverage of cards/abilities/ops/triggers/scopes, 100% bot op coverage manifest, deterministic replay hash equality | Existing quality/balance gates + scenario probe + new content contracts |
| UF-M6 | Cost model / content contract | Card cost model invariants pass; capacity/extra-processing/draw weights calibrated (no under-priced ramp); card rules text matches op semantics (e.g., life loss vs damage) | `card_cost.py --check`, content lint/tests |

### 5.2 Empirical gates (1v1 primary; team/FFA; propose thresholds)

Samples: use dev banks for tuning; confirmation on two independent banks
(holdout/confirm, per framework). For primary 1v1 gates, minimum **n≥150
cross games per bank** (use ≥300 for faction win-rate verification); mirror
analysis n≥60 mirror games per bank; team/FFA as existing release plus tail
metrics. Report pooled estimates + per-bank estimates; investigate/confirm
single-bank failures; paired McNemar/paired bootstrap for before/after.

| Metric | Target (investigation) | Hard gate (Proposed) | Sample / decision |
| --- | --- | --- | --- |
| 1v1 cross mean turns | 12–14 player-turns | 10–16 | n≥150 cross; fail only confirmed on 2 banks or pooled; report median/p90 |
| 1v1 cross p90 / tails | p90 ≤18; games >20 ≤10%; >24 ≤2% | p90 ≤20; >20 ≤15%; >24 ≤5%; any game >30 review | Same bank; tail thresholds are Proposed first pass, calibrate after reset baseline |
| 1v1 mirror mean turns | ≤16; worst mirror ≤18 | ≤18 mean; any faction mirror >20 fails | n≥60 mirrors/bank; 2 banks |
| 1v1 mirror deck-outs | 0% | >2% in a confirmed bank fails | Report every mirror deck-out; legacy 19–25% must not recur |
| 1v1 first-player | 48–55% | 45–55% cross; 42–58% mirror | n≥150 cross; n≥60 mirror; 2 banks; if outside, apply UF-P6 escalation and re-test |
| 1v1 deck-out (all) | ≤2% | >5% | Existing framework threshold; report end reasons |
| 2v2 / 3v3 mean rounds | 5–7 rounds | 4–9 rounds; p90 ≤9; deck-outs >5% fails | Existing release pods/samples; add p90/median |
| FFA3–FFA6 mean rounds | 5–7 rounds | 4–9 rounds; p90 ≤9; deck-outs >5% fails; first-seat within ±15 pts (existing) | Existing release pods; rotate first seat |
| Faction win rates / matchups / teams / rosters | P-12 targets (45–55%; 35–65%) | Existing release bands (40–60%; 30–70%; team 30–70%; etc.) | Keep existing gates; fix sample calibration per framework U-18; our structural changes require re-verification |
| Processing rate (Standard, per own turn) | ≥0.8 | <0.65 flag/fail after confirm | New telemetry `processed`/seat/own turns |
| Units deployed per player per game (Standard) | ≥6 | <4 flag/fail | New telemetry `units_deployed` |
| Units on battlefield at start own turn 5 | ≥2.0 mean | <1.0 flag/fail | New telemetry board histogram |
| Combat share of player damage dealt | ≥60% | <50% flag/fail | Split combat vs effect damage/life loss |
| Stalled turns (no attackers declared after turn 4) | ≤20% | >35% flag/fail | New counter per turn |
| Non-Unit inclusion/playability | Non-Units played in typical games; 24-U unit-light lists viable (not systematically below 26–28-U lists) | Any non-Unit type near-zero play or 24-U archetype failing band → investigate | Deck-space audits + ITT card play-rate (fix opening-hand/recent-card measurement gaps) |
| Tail/outlier review | No identified infinite loop/dominant noninteractive strategy | Any >50% noninteractive win share, >35% long-game share, or recurrent loop fails | Fold in deck-space audit rules; fix small-n flag gating per framework |

**Bot/telemetry prerequisites (Implementation choice, blocking for valid
evidence):** the reset's bot must value Ward/Shield, life-loss vs damage,
Debt/unpaid penalties, tokens, pin, processing payoffs/reclaim, and new
faction mechanics; bot scoring has 100% op coverage tests; reports record bot
version/hash and content hash; telemetry adds per-seat type-played counts,
unit deployment, combat-vs-effect damage, board counts by turn, stall turns,
first-elimination round, and `second_player_bonus`/Ward expiry counters. Do
not tune card/mechanic power from legacy bot results for ops the bot ignores
(legacy lessons).

### 5.3 Gate rollout recommendation

1. **Now (with reset content creation):** add structural checks UF-M1–UF-M4
   as content/validation tests; add deck-space recipes/config changes; write
   down target bands in docs/DECISIONS.
2. **First playable reset build:** run paired smoke (1v1 G=4–6) on two dev
   banks; collect pacing/first-player/processing telemetry; fix bot coverage
   and outliers before anything is called balanced.
3. **Balance candidate:** run release screen (existing 580-game profile or
   larger) + targeted mirror/pace extension (n≥150 cross, n≥60 mirror per
   bank) on confirm banks; require structural gates + no confirmed hard
   failures; record accepted exceptions explicitly.
4. **Definition of done for the reset pacing/composition gate:** UF-M1–M6
   pass; 1v1 cross mean within 10–16 (target 12–14), mirrors ≤18, no confirmed
   first-player outside 45–55% / 42–58%; teams/FFA within 4–9 rounds; deck-out
   ≤2% target / ≤5% hard; processing ≥0.8 and units deployed ≥6 target; no
   confirmed stall/loop flags; faction/matchup bands healthy.

---

## 6. Established vs Proposed vs Unresolved register

### 6.1 Established / accepted constraints (not reopened here)

| Constraint | Source | Bearing on this spike |
| --- | --- | --- |
| Gen-1 only; five factions (Industry, Military, Commerce, Government, Underworld); dark-industrial institutional setting; gameplay first, no real-world institutional stereotype constraints; no canonical capital owner | E-01..E-05, GAME_DESIGN.md, reset direction | Pool/faction design frame; our targets are faction-neutral |
| 40-card deck; max 4 copies/card; tier-based shared caps; primary-only ≥20; secondary-only ≤12; dual-faction ≤8; primary Leader/Doctrine only | P-03, P-16, GAME_RULES §2.1–2.2 | Baseline for our 24/40 floor arithmetic; any change to size/caps/floor is flagged §6.2 |
| 30 starting life, 5-card opening hand, no mulligan, first player skips first draw | P-04, GAME_RULES §1.2, §2.3, §2.5 | Flagged for UF-P4/P6; baseline otherwise |
| Resource model: per-faction capacity/available, start 1 primary, refresh at Start, no carry-over; generic + colored pip costs; once-per-turn Unit-only processing (+1 capacity/+1 available; dual choose one; leaving removes capacity) | P-01, P-14, P-15, I-51/I-55, GAME_RULES §3 | Kept unchanged; our consistency fix is Unit density, not extra processing |
| Card types Leader/Unit/Infrastructure/Directive/Operation; no Order/stack in Gen 1; Operations are automatic traps consumed on trigger, optional in deck | P-02, P-09, GAME_RULES §4, §9 | Pool/guardrail frame; no stack/instant interaction added |
| Turn structure Start→Draw→Development→Combat→End; no stack/priority; back-and-forth timings only blocking/triggers/triggers choice windows | P-05, GAME_RULES §5 | Kept; initiative is a turn-start rule, not a timing window |
| Combat: attack any subset, per-attacker target player, ready/commit, summoning sickness (attack only), blockers unlimited per attacker/each blocks one, attacker orders blockers lethal-first, simultaneous damage, damage clears at End | P-06, GAME_RULES §6 | Kept baseline; combat capability keywords are optional hooks (U-CM3) |
| Leader: primary-only, separate from deck, deployable, +2 generic redeployment tax on destruction/sacrifice; Leader/Doctrine independent | P-07, P-08, GAME_RULES §7–8 | Kept; not counted in Unit deck floor |
| Empty-deck draw = loss/elimination; elimination/victory checks; damage-to-unit vs player; Shield absorbs damage, `lose_life` bypasses; tokens; Debt; Pin; recovery; Exile/etc. | P-10, GAME_RULES §1, §10.6, I-48/I-52..I-55 (Proposed mechanics package U-16) | Empty-deck loss kept; Shield/Ward change is Proposed UF-P5; other new mechanics remain Proposed/U-16 |
| Determinism/validated actions/headless core; AI sees only PlayerView/legal actions; all randomness from engine PRNG; no parallel rules | E-20/E-23, AGENTS.md | Our proposals must live in format/schema/engine/data/tests once approved; no parallel bot/UI rules |
| Designer reset direction: more unit-forward; slightly faster pacing; Units most numerous in every deck because needed for consistent capacity; keywords generic/composable; legacy 56-card content reference only; faction redesigns non-binding | 2026-12-27 designer brief (recorded from parallel reset spikes) | This report turns direction into numbers; numeric targets remain Proposed/Unresolved |

### 6.2 Accepted-baseline changes that need designer approval

| GAME_RULES / DECISIONS area | Current accepted baseline | Proposed change | UF ID | Why it needs approval |
| --- | --- | --- | --- | --- |
| §1.2 / P-04 starting life | 30 life | **24** (fallback 26) | UF-P4 | Changes accepted P-04/defaults and global balance curve |
| §2.2 / P-03, P-16 deck construction | 40 cards, max 4, tiers 20/12/8 exact, primary/secondary/dual limits | Add **Units ≥24 of 40** hard rule and keep Units strictly largest; if UF-P3 adopted, tier caps become ceilings 24/16/12 (sum 52) or similar | UF-P1/P3 | Adds new deck-construction legality rule; modifies tier caps (U-13) |
| §2.2a / P-17 starter format | `solo_starter` 8×5 tier_1 mono (currently 2U+1I+2O in content) | Starter recipe **3 Unit + 1 Infrastructure + 1 Directive/Operation** ×8 = 24U/8I/8X (60%); pool floor 3 tier_1 Unit + 2 non-Unit designs/faction | UF-P2 | Changes starter format/preset content and progression assumptions (U-14/U-15) |
| §2.5 / P-04 first-turn compensation | first player skips first draw only | Add **configurable second-player initiative**: default two turns of +1 temporary primary capacity/available for the second player (alt: extra card on their first turn; one-turn option configurable) | UF-P6 | New turn-order rule; affects P-04 defaults/fairness |
| §10.3 / §10.6 / I-48 (Shield) | Shield is a persistent uncapped player pool absorbing damage; `lose_life` bypasses Shield (but legacy content encodes drain as `deal_damage_to_player`) | Make **all noncombat life-loss effects use unpreventable life loss**; replace/patch Shield with **Ward/temporary prevention** (expires at start of your next turn) or cap+decay Shield; update engine status/counter, schema, UI, bot, tests | UF-P5 | Changes an implemented Proposed mechanics package (I-48/U-16) and rules vocabulary; needs designer confirmation of Ward/Shield model |
| §3.4 processing / P-01/P-14 | once/turn, Unit-only, +1 cap/+1 avail, dual choose, leaving removes cap | **No rule change proposed**; guardrails restrict future capacity/extra-processing cards (content/cost-model) | UF-P8 | No baseline rule change; if designer wants zero printed ramp, note as policy (UF-U8) |
| §6 combat / P-06 | no excess-to-player/evasion/must-block keywords | Keep baseline; optional combat capability hooks/keywords for reset cards (U-CM3) | UF-P9/P11 | New keywords/combat capability hooks require designer approval of complexity/vocabulary |
| Formats / balance gates (`data/formats`, `release-requirements.json`, framework U-18) | 8–16 turn band; first-player 45–55% cross, 40–60% mirror; deck-out/oversize not gated for turns distribution | Add target bands (12–14 target, 10–16 hard, p90/tail/deck-out/mirror gates) and structural unit gates | UF-P11 | Gate policy/threshold changes (Proposed; calibrate) |

### 6.3 Proposed items register (quick index)

| ID | Proposal | Priority | Approval |
| --- | --- | --- | --- |
| UF-P1 | Unit-majority deck floor 24/40 (60%) in Standard and Solo Starter + validation | P0 | Designer |
| UF-P2 | Starter recipe 3U+1I+1X ×8; tier_1 pool floors (≥3 Unit + ≥2 non-Unit designs/faction; interaction card) | P0 | Designer |
| UF-P3 | Tier caps as ceilings sum >40 (e.g., 24/16/12) + per-faction pool floors (8 Unit/4 non-Unit designs; ≥3/2/2 Unit tiers; ≥2/1/1 non-Unit tiers) | P0 | Designer (caps/U-13); pool floors implementation/content |
| UF-P4 | Starting life 24 (alt 26) | P0 | Designer |
| UF-P5 | Life-loss bypass + Ward/temporary prevention (or capped/decayed Shield) | P0 | Designer |
| UF-P6 | Configurable second-player initiative (default two turns of +1 temp primary capacity; alt extra first-turn card; one-turn option); escalation ladder | P0/P1 | Designer |
| UF-P7 | Coalition ≥8 secondary/dual Units; secondary-only non-Unit ≤1 secondary pip | P1 | Designer (deck rule) + content guardrail |
| UF-P8 | Processing/economy/ramp/draw/token guardrails + cost-model reweight | P1 | Implementation choice within P-01/P-14; U-16/U-17 for tuning |
| UF-P9 | Anti-stall pool guardrails R4–R9 + optional combat reach hooks | P1 | Content design; designer for new combat keywords |
| UF-P10 | Deckbuilding/preset/curve/archetype tooling guardrails | P1 | Implementation choice |
| UF-P11 | Telemetry + acceptance gates (§5) + paired/two-bank validation | P1 | Implementation choice + Proposed thresholds (designer/U-18) |

### 6.4 Unresolved designer decisions

| ID | Question | Why it matters | Recommendation / temporary assumption | Needed by |
| --- | --- | --- | --- | --- |
| **UF-U1** | Is “Units most numerous / ≥60%” a **hard deckbuilding/format rule** or a design guideline/soft incentive? | Determines whether every legal deck is guaranteed unit-forward or only the meta; affects deckbuilder/UI/validation and “fewer-unit” archetype freedom | **Hard rule** in Standard and Solo Starter (`Units ≥24/40`); guideline + soft target 26–28 elsewhere; local temp assumption if deferred: enforce in presets/generators only | Before reset format/schema freeze |
| **UF-U2** | Confirmed floor and band? 24/40 (60%) vs 22/55% vs 26/65% | Sets pool requirements and processing consistency; 24 is evidence-based minimum; 26 floor would reduce space for unit-light control | **24 floor**, target 26–28, swarm 28–32; 22 only if playtest shows 24 too restrictive | With UF-U1 |
| **UF-U3** | Starting life: 24 (recommended), 26 (conservative), or keep 30? | Primary pacing lever; changes every combat/damage clock and first-player dynamics | **24**, paired with UF-P5/P6; 26 fallback if mean drops below 11 or control too weak | Before balance/content freeze |
| **UF-U4** | Prevention model: replace Shield with temporary **Ward** (expires start of your next turn), or keep Shield with cap ≤5 + decay 2/start (or clear), or keep persistent Shield and restrict content only? | Mirrors stall because prevention persists/refills and absorbs drains; cap-only probe had zero effect; affects defensive faction identity, UI, bot, schema | **Ward/temporary prevention** for the reset (expires at start of your next turn; can sit on player or Units); if keeping Shield: cap+decay + strict life-loss bypass. Flag Rule change §10.6/I-48 | Before core mechanics/schema freeze (U-16/U-CM5/6) |
| **UF-U5** | Tier caps/ratios: keep exact 20/12/8 (U-13) with mandatory pool floors, or move to ceilings sum >40 (e.g., 24/16/12)? | Exact quotas force 8 tier_3 cards and eliminate deckbuilding choice; ceilings need rebalancing efficiency ratios; pool floors depend on caps | **Ceilings** 24/16/12 (or similar sum ~52) + max 4 copies; retain tier ratios provisionally (U-13) | Before pool/deck-space/schema finalization |
| **UF-U6** | First-player compensation model/strength: skip draw + one-turn +1 temp capacity; two-turn +1 temp capacity; or extra card on second player's first turn? | First-player edge legacy 56–59% and can rise with lower life; legacy probes: one-turn package standard G6 FP 64.2% vs 60.8% baseline; starter 51.7%; two-turn 55.0% standard / 47.5% starter; extra card 57.5% standard / 45.8% starter (mirror 50% / 56.7%) | **Default: keep skip draw + two turns of +1 temp primary capacity for the second player** (config `second_player_bonus_capacity_turns=2`); alternative extra first-turn card (`=1, extra_draw=1`) if format tests prefer cards or two-turn overcorrects; validate paired on two banks; target 48–55% cross, 45–55 hard; avoid Shield/life catch-up | During first reset balance loop |
| **UF-U7** | Coalition colored consistency: adopt ≥8 secondary/dual Units floor and ≤1 secondary pip on secondary-only non-Unit cards? | Coalitions are half the game; without it secondary cards stranded; with it deckbuilding restricted and pool needs more Units | **Adopt** both (8-unit floor; ≤1 secondary pip, 2+ pips only on duals or ≥10 secondary/dual Units); test all 20 ordered pairs | Before coalition content/preset freeze |
| **UF-U8** | Do we keep the generic capacity pool and any printed capacity ramp/extra processing (U-16)? If so, how capped? | Ramp was legacy Industry dominance source; unit density already gives consistent capacity; some factions may want a ramp identity | **Keep generic only as limited generic-only pool; no net-positive ramp; any capacity/extra-processing ≤+1/turn, costed/temporary/conditional**, or zero printed ramp if designer wants simplest pacing | Before core content/mechanics freeze |
| **UF-U9** | Card draw/hand size/deck-out policy: any hand-size limit (e.g., 8)? keep empty-deck loss? cap draw effects? | Draw affects deck-out, hand hoarding, game length, bot loops; empty-deck loss accepted P-10 | **Keep P-10; no new hand limit initially; content guardrail: no free repeatable draw >1/turn, effect draws ~2–6/player/game**; optional hand limit 8 if hoarding emerges | Before content freeze / first balance loop |
| **UF-U10** | Confirm pacing bands in §3.2/§5 (12–14 target / 10–16 hard cross; mirror ≤16/≤18; teams/FFA 5–7/4–9; first-player 48–55 target / 45–55 cross & 42–58 mirror; tail thresholds) | Targets define success and gate policy; need agreement with faction spikes and callers; avoiding “rush-only” requires lower bounds | **Adopt §3.2/§5 as Proposed defaults**; calibrate after first reset baseline; reconcile with `docs/BALANCE_FRAMEWORK.md`/U-18 | Before M5/first balance gate |
| **UF-U11** | Token policy and combat complexity: which token types can block/must attack? Add capability keywords (excess-to-player/trample, evasion, must-block, first strike)? | Tokens can stall or flood; combat keywords break stalls but add complexity; core-mechanics spike reserves U-CM3 | **Tokens don't count for Unit floor; no repeatable free token blockers; allow a small closed set of combat hooks/keywords** (excess-to-player/evasion/must-block/pin) after U-CM3; defer first strike/stack-like complexity | With core mechanics spike/combat vocabulary decision |
| **UF-U12** | Keep established 40-card/5-hand/no-mulligan/30→24 life defaults, or revisit deck size/mulligan? | Every target/arithmetic is at 40 cards; 30-card legacy tests were worse (deck-outs, spread); mulligan could reduce variance but affects pacing/complexity | **Keep 40 cards, 5-card hand, no mulligan** for reset; revisit mulligan only if playtest shows opening-hand bricks at 24+ Units (unlikely: 99.3% ≥1 Unit) | At reset format confirmation |
| **UF-U13** | Non-Unit pool/type coverage per faction: must every faction have Directive + Infrastructure + Operation designs, or allow faction-specific type absence? | Non-Unit design space and faction identity; Operations optional in deck but some factions may not have trap identity; need enough non-Unit slots to fill 16 cards | **At least 2 non-Unit types and ≥4 non-Unit designs per faction; ≥1 proactive non-Unit interaction in tier_1; Operations optional and may be omitted in a faction pool** if another non-Unit type fills the identity | Before content pool authoring freeze |

### 6.5 Temporary assumptions used in this report

- 40-card decks, 5-card opening hand, no mulligan, max 4 copies/card, 2–6
  players, and five faction names remain as in established docs pending
  designer confirmation (UF-U12).
- Tier names/caps/ratios remain as in legacy data for arithmetic examples;
  recommendation UF-P3 changes cap semantics/values provisionally pending U-13.
- Reset cost schedule unknown; curve guidance uses relative cheap/mid/top
  bands and legacy mana-value breakpoints only as illustration.
- Bounded legacy experiments are performed on commit `84c1c0a` temp copies;
  all reported legacy numbers are directional and must not be used as reset
  card-balance evidence.
- If the designer rejects UF-P1/P4/P5/P6, re-run the structural arithmetic for
  the chosen values (pool floors, life, prevention model, compensation) before
  content freeze.

---

## 7. Appendices

### Appendix A — Exact DP model for processing supply (§2.4)

Model assumptions: 40-card deck, opening hand 5 dealt uniformly without
replacement, U Unit cards, 40−U non-Unit cards; one natural draw at start of
each own turn (first player skips own turn 1; second player draws own turn 1);
no extra draw, no tokens, no recovery/reclaim, no mulligan; hand has no limit;
Unit cards in hand are homogeneous. Policies applied after the turn draw:

- `process_only`: if hand has ≥1 Unit, process one (hand Units −1); never deploy.
- `process_first`: if hand has ≥1 Unit, process one; then if hand has ≥1 Unit,
  deploy one (hand Units −1 for each). (Consumes up to two Units per turn;
  prioritizes capacity over board.)
- `deploy_first`: if hand has ≥1 Unit, deploy one; then if hand has ≥1 Unit,
  process one. (Prioritizes board; consumes up to two Units per turn.)

State: `(deck_units, deck_nonunits, hand_units, hand_nonunits, procs, deps,
all_processed)` with exact hypergeometric transition probabilities; results
are exact expectations/probabilities, not Monte Carlo. Script:
`...\unit_forward_spike\proc_consistency_fixed.py` (and related
`balanced_policy.py`, `composition_math.py`). Table reproduced in §2.4.

Interpretation limits: real decks differ in Unit costs/stats, cards that draw
or create tokens, recovery/reclaim, and player choices; this model isolates
the Unit-supply constraint and shows why 60% is a floor and why extra supply
valves matter. It does not predict actual win rates.

### Appendix B — Bounded legacy rule-probe details

Harness: temp-only `tools/spike_pacing.gd` (temp copy of `src/`, `data/`,
`tools/`, `assets/`, `project.godot`, `.godot` under
`C:\Users\Andrew\AppData\Local\Temp\opencode\unit_forward_work*`), real
`BatchRunner.run_match`, `HeuristicBot`, `max_actions=2000`, invariants on.
Five-faction ordered round robin: 20 cross ordered pairings + 5 mirrors; G
games per pairing; seeds `1000 + pairing_index*G + game_index`; first player
seat alternates `game_index % 2`; seat entries use legacy `data/decks` starter
or standard preset decks for each faction. Variants temp-edited only:

- `life24` / `life26`: `const STARTING_LIFE := 24`/`26` in `engine.gd`.
- `drain_bypass`: in `EffectExecutor._deal_damage_to_player`, subtract life
  directly (bypass Shield) and report absorbed 0 (tests content-level
  life-loss bypass).
- `comp`: in `TurnFlow.begin_start_phase`, at global turn 2 (second player's
  first turn in 1v1) add +1 capacity and available to primary resource; at
  next `advance_to_next_turn`, remove +1 capacity and clamp available.
- `shield_cap5`: in `_gain_shield`, cap total Shield at 5.
- `pkg`: `life24` + `drain_bypass` + `comp`.
- `comp_alt` probes (standard and starter G6): `pkg + extra draw on second
  player's first turn` (`pkg_card`: add a second `draw_card_for_turn` for the
  non-first seat during global turn 2's Draw Phase), and `pkg + temp capacity
  on second player's first two turns` (`pkg_2turn`: same temp-capacity patch
  applied at global turns 2 and 4 for the non-first seat in 1v1; in a general
  engine rule this would be that seat's first two own turns). Results in the
  table below; raw JSON in `...\unit_forward_spike\pkg_card_*_g6.json` and
  `pkg_2turn_*_g6.json`.

Summary tables (exact values from JSON; cross = 20 ordered non-mirror
pairings; mirror = 5 mirror pairings):

| Config | G | Cross n | Cross mean | p90 | max | Cross FP | Mirror mean | Gov mirror | Mirror FP | All >20 | All >24 | Deck-outs | Errors |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| starter baseline | 6 | 120 | 15.875 | 20 | 27 | 62/120 = 51.7% | 20.33 | 24.33 | 15/30 = 50.0% | 24/150 = 16% | 10/150 = 6.7% | 0 | 0 |
| starter `pkg` | 6 | 120 | 14.392 | 19 | 29 | 62/120 = 51.7% | 16.33 | 17.33 | 18/30 = 60.0% | 12/150 = 8% | 4/150 = 2.7% | 0 | 0 |
| standard baseline | 4 | 80 | 15.088 | 20 | 28 | 45/80 = 56.3% | 17.50 | 29.25 | 9/20 = 45.0% | 15/100 = 15% | 8/100 = 8% | 0 | 0 |
| standard `pkg` | 4 | 80 | 13.550 | 17 | 26 | 49/80 = 61.3% | 14.30 | 19.50 | 10/20 = 50.0% | 7/100 = 7% | 1/100 = 1% | 0 | 0 |
| starter baseline | 4 | 80 | 16.113 | 20 | 32 | 43/80 = 53.8% | 20.15 | 26.80 | 12/20 = 60.0% | 18/100 = 18% | 10/100 = 10% | 0 | 0 |
| starter `life26` | 4 | 80 | 15.138 | 20 | 30 | 42/80 = 52.5% | 19.65 | 26.00 | 12/20 = 60.0% | 18/100 = 18% | 6/100 = 6% | 0 | 0 |
| starter `life24` | 4 | 80 | 14.663 | 20 | 28 | 41/80 = 51.3% | 18.25 | 22.50 | 13/20 = 65.0% | 16/100 = 16% | 5/100 = 5% | 0 | 0 |
| starter `drain_bypass` | 4 | 80 | 16.100 | 20 | 32 | 44/80 = 55.0% | 19.00 | 21.00 | 12/20 = 60.0% | 16/100 = 16% | 6/100 = 6% | 0 | 0 |
| starter `comp` | 4 | 80 | 16.125 | 21 | 26 | 37/80 = 46.3% | 19.60 | 26.20 | 9/20 = 45.0% | 19/100 = 19% | 6/100 = 6% | 0 | 0 |
| starter `pkg` | 4 | 80 | 14.388 | 19 | 25 | 36/80 = 45.0% | 16.95 | 16.50 | 9/20 = 45.0% | 10/100 = 10% | 2/100 = 2% | 0 | 0 |
| standard `pkg` G6 | 6 | 120 | 13.583 | 18 | 24 | 77/120 = 64.2% | 13.57 | 18.17 | 16/30 = 53.3% | 6/150 = 4.0% | 0/150 = 0% | 0 | 0 |
| standard baseline G6 | 6 | 120 | 15.142 | 20 | 25 | 73/120 = 60.8% | 15.73 | 25.67 | 16/30 = 53.3% | 17/150 = 11.3% | 4/150 = 2.7% | 0 | 0 |
| standard `pkg_card` G6 | 6 | 120 | 13.708 | 18 | 24 | 69/120 = 57.5% | 13.97 | 18.17 | 15/30 = 50.0% | 10/150 = 6.7% | 0/150 = 0% | 0 | 0 |
| standard `pkg_2turn` G6 | 6 | 120 | 13.733 | 19 | 26 | 66/120 = 55.0% | 13.67 | 18.83 | 13/30 = 43.3% | 7/150 = 4.7% | 1/150 = 0.7% | 0 | 0 |
| starter `pkg_card` G6 | 6 | 120 | 14.283 | 18 | 28 | 55/120 = 45.8% | 15.87 | 17.33 | 17/30 = 56.7% | 12/150 = 8.0% | 3/150 = 2.0% | 0 | 0 |
| starter `pkg_2turn` G6 | 6 | 120 | 14.233 | 19 | 31 | 57/120 = 47.5% | 16.20 | 17.33 | 16/30 = 53.3% | 9/150 = 6.0% | 2/150 = 1.3% | 0 | 0 |

- Notes:
  - G=4 starter `comp` one-turn alone moved cross FP 53.8→46.3%, mirror
    60→45% (n=20); G=6 package one-turn kept starter cross FP at 51.7%
    (62/120), but standard legacy one-turn package FP rose to 64.2% (77/120)
    vs 60.8% baseline (73/120). The one-turn default is therefore **too weak
    for standard legacy shells**, even though starter legacy is fine.
  - Two-turn initiative (second player gets +1 capacity/available on each of
    their first two turns) kept pacing essentially identical (starter cross
    14.23, p90 19; standard 13.73, p90 19) and produced cross FP 47.5%
    (starter) and 55.0% (standard), mirror FP 53.3% / 43.3%. It is the most
    consistent option across both legacy formats.
  - Extra first-turn card (second player draws 2 on their first turn = 7
    cards seen vs first player's 5) produced cross FP 45.8% (starter, at the
    lower band edge) and 57.5% (standard, just above target, inside hard
    band), mirror 56.7% / 50.0%, with slightly lower p90/max (starter p90 18,
    max 28; standard p90 18, max 24). It is a simple single-rule alternative
    or escalation; watch overcorrection on starter-style shells and variance.
  - All comparisons share seed banks and are paired by seed schedule, but
    samples are legacy-content screens (120 cross games per G6 config; 80 at
    G4) and one deterministic bot; differences of a few points are within
    seed noise. Re-test on reset content, two banks; use §3.6 escalation.
  - Gov mirror values are means across the 6 (G=6) or 4 (G=4) mirror games;
    G=4 standard baseline `gov` games [30,32,23,32] avg 29.25; G=4 package
    gov mean 19.5. All raw JSON saved in the temp spike dir.

### Appendix C — Reference baseline numbers cited from legacy reports

- `docs/balance-spikes/starters-and-deckbuilding.md`: tier_1 40 pooled cross
  avg 15.16 turns; Government mirror 28.4 turns (29.7/27.1 across banks), 7/32
  mirror deck-outs; cross first-player 58.4%; model/pool composition tables
  (16U/8I/16O starter; 16U/8I/8D/8O standard).
- `docs/balance-spikes/economy-and-ramp.md`: current starters cross 14.25
  turns, Government mirror 31.44, 3/16 mirror deck-outs; tier_1 40 cross
  15.15, Government mirror 29.69, 4/16 deck-outs; first-player 56.9–59.4%;
  Industry non-processing capacity gain 8.9–17.9/game; Government Shield
  gained 7.7–10.9, absorbed 10.2–13.4; Legacy ramp/kw/cost-model audit.
- `docs/balance-spikes/bot-and-mechanics.md`: legacy bot blind spots (tokens/
  Shield/Debt/Pin/recover initially), token flood sensitivity (crude patch
  Military 82.8%), Government mirror 29.5 turns, bot processed utility Units
  (e.g., Tax Collector 18 played/132 processed, Street Peddler 31/189).
- `docs/balance-spikes/balance-check-current.md`: quick 1v1 avg 17.6 turns
  (seed 20261227), 1v1 per-seed spread; solo_starter 16U/16O; Standard
  Commerce dominance 87.5% pre-I-61; flags about pacing/Government.
- `docs/CARD_SYSTEM.md` §7 / DECISIONS I-61: post-I-61 pooled starter/standard
  faction rates inside 40–60%; residual Government mirror pacing 23.9 starter /
  29.3 standard, first-player ~57.5% cross / 68.8% mirror (n=80), Underworld
  fragility, Standard Commerce shell strongest.
- `docs/balance-spikes/metrics-and-framework.md`, `docs/BALANCE_FRAMEWORK.md`:
  statistical bands/sample sizes; seed-bank/holdout and paired-test
  recommendations; gate calibration concerns; turn-distribution/deck-out
  telemetry gaps that UF-P11 addresses.

### Appendix D — Temp artifacts produced by this spike

- `C:\Users\Andrew\AppData\Local\Temp\opencode\unit_forward_spike\proc_consistency_fixed.py`
  (exact DP), `proc_consistency.py` (initial buggy draft, not used),
  `balanced_policy.py`, `composition_math.py` (legacy census/max Units,
  coalition probabilities, pool arithmetic).
- `...\unit_forward_spike\{baseline,life26,life24,drainbypass,comp,pkg}_starter_g4.json`,
  `baseline_starter_g6.json`, `pkg_starter_g6.json`,
  `baseline_standard_g4.json`, `pkg_standard_g4.json`,
  `baseline_standard_g6.json`, `pkg_standard_g6.json`,
  `pkg_card_standard_g6.json`, `pkg_2turn_standard_g6.json`,
  `pkg_card_starter_g6.json`, `pkg_2turn_starter_g6.json`.
- Temp work copies: `...\unit_forward_work` (baseline), `...\work_life24`,
  `work_life26`, `work_shieldcap`, `work_drain`, `work_comp`, `work_pkg`,
  `work_pkg_card`, `work_pkg_2turn` (each contains a patched copy of
  `src/core` + temp `tools/spike_pacing.gd`). Nothing under these temp paths
  was committed; no repository file other than this report was created.

---

*End of report. All numeric reset targets are Proposed/Unresolved; the legacy
experiments are directional evidence only and must be re-run on the reset
content before acceptance.*

