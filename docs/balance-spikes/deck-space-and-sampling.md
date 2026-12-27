# Deck-Space Coverage, Sampling, and Audit Methodology (Spike Report)

Status: **Spike report + Proposed framework.** This document records measured
deck-space facts and a small deterministic simulation experiment, then proposes
a reusable methodology and implementation plan for assessing Iron Charter's
legal deck/meta space without exhaustive simulation of every combination. It
also defines two first-class workflows that the same deck-space utility must
serve: **(A) starter-deck derivation/selection** and **(B) unfair/degenerate
deck detection**.

Snapshot: worktree at commit `dde4cc4` ("Add starter format, Spare Parts
condition fix, and expanded HeuristicBot", 2026-12-27), which includes I-48
core mechanics, I-49 Spare Parts condition, I-50 `solo_starter` format, and the
updated `HeuristicBot`. All experimental scripts ran under
`C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_work` or an untracked
temporary file in the worktree; no existing repository file was modified. The
only repository file created is this report.

## 0. Classification key

Labels follow `DECISIONS.md` §0 and the starter-deck analysis notation:

| Label | Meaning in this document |
| --- | --- |
| **Established / Accepted** | Rules/design fixed by handoff, Rules Review 1, or designer directives (e.g., 40-card decks, Standard caps 20/12/8 + max 4, P-12/P-16). |
| **Measured** | Directly computed/enumerated or observed in the deterministic simulations described here (sample sizes and commands included). |
| **Proposed** | Concrete recommendation from this spike; safe to implement behind config/flags until designer/agent review and calibration. |
| **Unresolved** | Question needing designer or M5 calibration (local IDs `DS-U1..` until/unless promoted into `DECISIONS.md`). |
| **Implementation choice** | Technical detail owned by the agent; reversible. |

Important: `solo` unlocked format numbers below are a **Proposed design-doc
format** (from `docs/singleplayer-progression-design.md` §3 table), not a file
currently in `data/formats/` (only `standard` and `solo_starter` exist). The
spike injected it in memory in the temporary runner so every sampled deck was
still validated by the real `DeckValidation`/`MatchSetup` path.

---

## 1. Executive summary

### 1.1 Measured facts

1. **Current mono-faction deck spaces are singleton card-count spaces.**
   - **`solo_starter`** (40 cards, mono, `tier_1` only, max 8 copies, `tier_1`
     cap 40): each faction has exactly five `tier_1` cards, and 5 × 8 = 40, so
     there is **exactly 1 legal card-count vector per faction** (8 copies of
     each `tier_1` card) — 5 vectors total. Leader × Doctrine adds 2 × 2 = 4
     choices per faction → **20 legal starter configurations total** (5
     presets use 1 of 4).
   - **`standard` mono-faction** (40 cards, max 4, shared caps `tier_1` 20 /
     `tier_2` 12 / `tier_3` 8): caps sum to exactly 40 and each faction has
     exactly 5/3/2 cards per tier, and 5×4=20, 3×4=12, 2×4=8. Every tier cap
     must therefore be saturated, which forces 4 copies of every card: **exactly
     1 legal card-count vector per faction** (the existing `*_standard.json`
     4×10 preset) — 5 vectors, **20 legal Leader × Doctrine configurations**.
   - Thus for current mono Standard and `solo_starter`, the five starter/
     standard presets are **the entire card-count space**, not a sample.
     Card-choice deck balance is currently untestable in these spaces because
     there is no card-choice freedom; only Leader × Doctrine varies.
2. **Ordered coalitions are already huge even with zero dual-faction cards.**
   Standard ordered coalition (primary + secondary; primary-only ≥ 20,
   secondary-only ≤ 12, dual ≤ 8, tier caps 20/12/8, max 4/card):
   - **1,515,739,380** legal card-count vectors per ordered faction pair.
   - × 20 ordered pairs = **30,314,787,600** vectors (30,314,787,580 with at
     least one secondary card; 20 vectors are mono lists with a declared
     secondary faction).
   - × 4 primary Leader × Doctrine choices = **121,259,150,400** coalition
     configurations; plus 20 mono configurations = **121,259,150,420** legal
     Standard configurations overall.
3. **Expansion explodes the space immediately.** Under the Proposed `solo`
   unlocked format (40 cards; `tier_1` max 8, `tier_2`/`tier_3` max 4; caps
   40/12/8): **3,666,625** card-count vectors per faction (18,333,125 total;
   73,332,500 configurations with Leader × Doctrine). With future P-11-size
   pools (roughly 10/6/4 tier profile per faction) Standard mono becomes
   127.5 billion vectors per faction, and coalitions become ≈4.32 × 10^18
   vectors per ordered pair (8.65 × 10^19 total) before dual-faction cards.
   Sampling/search is mandatory for coalitions and future pools.
4. **Empirical 100-game spike (Measured; see §3 for full details)** used the
   Proposed `solo` format as a testbed (starter 8×5 and standard 4×10 are both
   legal endpoints inside it), 5 factions × 5 deck variants (starter, standard,
   one uniform random valid deck, one tier-3-heavy archetype recipe, one
   model-point-maximizing `surrogate_top` deck), each against all 4 other
   factions' standard presets (1 balanced game per opponent, 20 games per
   variant, 100 total, common cell seeds, deterministic `HeuristicBot`).
   Results: 100/100 games completed, 0 errors/draws/unfinished, all ended by
   `life_zero`, max 24 turns, 0 empty-deck losses. Pooled candidate win rates
   vs the four standard references: standard 60.0%, surrogate_top 55.0%,
   arch_t3 40.0%, rnd1 35.0%, starter 25.0% (20 games each, wide CIs).
   Paired against `standard` on identical opponent/seed/first cells, the
   8×5 starter card list was **−35.0 pp** (95% CI −60.7 to −9.3), uniform
   random **−25.0 pp** (−44.5 to −5.5), tier-3-heavy recipe **−20.0 pp**
   (−38.0 to −2.0), and the model-point maximizer **−5.0 pp** (−14.8 to +4.8).
   The Standard 4×10 preset is therefore not representative of uniform `solo`
   space, and model-point maximization was not significantly better. At
   4 games per deck, observed deck-win-rate spread is consistent with pure
   binomial noise (estimated true deck-quality SD = 0); the experiment
   cannot estimate deck-construction variance or certify a deck. Overall
   first-player win rate was 49.0% (49/100; CI 39.4–58.7%). Faction pooled
   ranges were Industry 75% to Underworld 10% (20 games/faction; directional
   only). All new mechanics appeared in telemetry (tokens 162, Shield 508,
   Debt 344, pinned 42, recovered 6). Full tables and caveats in §3.
5. **Current release sample sizes are statistically weak**, independent of deck
   space: a 50% win rate measured on 48 non-mirror 1v1 games/faction (current
   release profile: 6 games per ordered pairing across 20 ordered pairs) has a
   95% Wilson interval near [36%, 64%] (±14 pp). A ±5 pp half-width requires
   ≈385 games/faction; distinguishing 50% from 60% at 80% power requires ≈392
   games per arm (≈784 for two factions). The release gate is therefore a
   broad health screen, not a certification of tight balance (§4.7).

### 1.2 Recommended methodology (Proposed)

- **Represent decks as count vectors over cards plus Leader/Doctrine ids and
  precomputed feature vectors** (tier mix, type mix, mana curve, keyword/
  mechanic counts, model points, copy concentration, plus simulator telemetry).
- **Generate legally constrained decks by exact counting DP + sequential
  conditional sampling** (uniform or stratified/archetype-weighted), always
  re-validated by `DeckValidation` / `MatchSetup` (rules exist once). Use
  stratified/covering-array designs over feature bins, not pure uniform
  sampling, when the space is huge.
- **Multi-stage funnel**: exact enumeration where space is small → static/
  surrogate screening of large candidate sets → small seeded pilot with paired
  common-random-number cells → focused round-robin / coordinate/evolutionary
  search → multi-seed, multi-bot release certification. Allocate extra games
  by uncertainty/bandit rules.
- **Meta-game layer**: payoff matrix over sampled/champion decks, confidence
  intervals, worst-case matchup floor, dominance/meta-share (replicator or
  regret approximation), diversity/novelty metrics, and equilibrium/best-
  response cycling. Measure deck-construction, matchup, and seed/first-player
  variance separately so sample sizes are justified.
- **Two first-class workflows built on the same utility:**
  - **Starter derivation/selection** (§5): exhaustive 20-config Leader ×
    Doctrine sweep now, with full starter round-robin scoring on balance band,
    matchup spread, first-player, pacing/deck-out, identity expression, and
    robustness; reports recommended starter configs and content-change deltas.
    If the card space later grows (more `tier_1` cards or relaxed caps; e.g.,
    6 `tier_1` cards already yields 1,287 starter vectors/faction), the same
    sampler/cover-array + shortlist + full-eval funnel selects among card
    vectors too.
  - **Unfair/degenerate deck audit** (§6): exhaustive audit of current mono/
    `solo_starter` (20 configs each), static-extreme/template screening +
    evolutionary/coordinate best-response search over `solo`/coalition space,
    fairness thresholds with confidence bounds and degeneracy invariants,
    reproducible flagged decklists/seeds, and a release/content gate. Explicitly
    distinguishes **strong optimal deck** (inside bands, counterable) from
    **legal but unfair/broken deck** (statistically dominant/polarizing or
    degenerate/non-interactive/loop/stall), with designer review required before
    bans/nerfs.

### 1.3 Proposed architecture (summary)

Add a headless `DeckSpace` utility (GDScript, `src/sim/` or
`src/deckbuilding/`) + Python CLI/reporting (`tools/deck_space.py`,
`tools/deck_audit.py`), layered on existing `ContentDB` / `DeckValidation` /
`MatchSetup` / `BatchRunner` / `BalanceMetrics` / `HeuristicBot` with **no rules
duplicated**. Extend `BalanceSuite`/`BalanceFormats` to accept an explicit deck
catalog instead of only faction starter presets, extend report JSON/Markdown
and `balance_gate.py` with deck-space sections, and add a release deck-audit
profile. Full module list, interfaces, report schema, phased plan, and open
decisions are in §7–§8.

---

## 2. Quantified deck space (Measured)

### 2.1 Content and format parameters (snapshot `dde4cc4`)

From `data/generations/gen-01/{cards/cards.json,leaders.json,doctrines.json,
tiers.json}` and `data/formats/{standard,solo_starter}.json`:

- **Cards**: 50 total; 10 per faction; per faction **5 `tier_1`, 3 `tier_2`, 2
  `tier_3`**; types per faction **4 Units, 2 Infrastructure, 2 Operations, 2
  Directives**; **no dual-faction cards exist** (all 50 have one faction).
- **Leaders**: 10 total, 2 per faction, all `leader` tier.
- **Doctrines**: 10 total, 2 per faction.
- **Tiers** (`tiers.json`): `tier_1` shared cap 20, `tier_2` 12, `tier_3` 8,
  `leader` 1; mana-worth ratios 1.0/1.2/1.4/1.6 (provisional, U-13).
- **Standard** (`standard.json`): size 40, max copies 4, min primary-only 20,
  max secondary-only 12, max dual 8; `DeckValidation` also enforces shared tier
  caps from `tiers.json`.
- **Solo Starter** (`solo_starter.json`): size 40, max copies 8, mono-faction,
  `allowed_tiers: ["tier_1"]`, `tier_1` cap 40; primary-only min 40,
  secondary-only max 0, dual max 0.
- **Leader/Doctrine legality**: Leader and Doctrine belong to the primary
  faction; any independent pair is legal (2 × 2 = 4 pairs per faction; 20
  pairs total across mono factions; for coalitions the secondary choice does
  not affect Leader/Doctrine).

### 2.2 Method

Two independent exact calculations were used (temporary script
`C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_work\deck_space_counts.py`,
run with `C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe`):

1. **DP counting** of bounded compositions. `ways(n, target, m)` =
   coefficient of `x^target` in `(1 + x + ... + x^m)^n` via memoized
   recurrence; number of distinct card-count vectors within a tier group.
2. **Brute-force confirmation** for mono Standard (product of ranges: 5^5 ×
   5^3 × 5^2 was too big to naively triple-nest but per-tier products are
   trivial: 5^5=3125 etc.; `brute_prod` confirmed per-tier ways = 1) and an
   independent DP for coalitions summing over secondary tier splits
   `(s1, s2, s3)` with `s1+s2+s3 ≤ 12`.

Both give identical coalition totals (per pair 1,515,739,380).

### 2.3 Format counts

| Format / space (snapshot current pool) | Card-count vectors | Leader × Doctrine choices | Legal configurations | Notes |
| --- | ---: | ---: | ---: | --- |
| `solo_starter` (all factions) | **5** (1/faction) | 4 per faction | **20** | 5 presets are the defaults; all 5 card vectors are the 8×5 unique lists. |
| `standard` mono (all factions) | **5** (1/faction) | 4 per faction | **20** | 5 `*_standard.json` presets are the only mono vectors. |
| `standard` ordered coalitions (20 ordered pairs) | **30,314,787,600** (1,515,739,380/pair) | 4 per ordered pair | **121,259,150,400** | Includes 20 vectors (80 configs) with 0 secondary cards; 30,314,787,580 vectors have ≥1 secondary card. |
| `standard` total (mono + coalitions) | 30,314,787,605 | — | **121,259,150,420** | Coalitions + declared-secondary entries counted as distinct deck definitions. |
| Proposed `solo` unlocked (all factions; not yet in repo) | **18,333,125** (3,666,625/faction) | 4 per faction | **73,332,500** | Synthetic design-doc format; used as empirical testbed. Includes starter (1 vector) and Standard 4×10 vector (1 of 3,951 t1-sum-20 vectors). |
| P-11-scale hypothetical `standard` mono with tier profile (10,6,4)/faction | 637,717,045,375 (127,543,409,075/faction) | 4 per faction | 2,550,868,181,500 | No dual cards; illustrates scale after content expansion. |
| P-11-scale hypothetical ordered coalition with (10,6,4) per side | 86,463,581,277,157,006,000 (4.323×10^18/pair) | 4 per ordered pair | 345,854,325,108,628,024,000 | Before any dual-faction cards. |

**Exact proof for current mono Standard** (all factions identical profile):
tier totals `T1, T2, T3` satisfy `T1+T2+T3 = 40`, `T1 ≤ 20`, `T2 ≤ 12`,
`T3 ≤ 8`; the caps sum to 40, so `T1=20, T2=12, T3=8`. A tier with `n` cards
each ≤ 4 has maximum total `4n`; for `(n1,n2,n3)=(5,3,2)` maxima are
`(20,12,8)` exactly the required totals, so every card is at 4 copies. Number
of vectors = `ways(5,20,4) × ways(3,12,4) × ways(2,8,4) = 1 × 1 × 1 = 1`.
(Same argument for `solo_starter`: 5 `tier_1` cards × max 8 = 40 = size → all
8.) The `standard` format's `min_primary_only=20` and `max_secondary_only=12`
are automatically satisfied for mono; in a coalition with zero dual cards,
`secondary ≤ 12` implies `primary ≥ 28 ≥ 20`, and tier totals still must be
exactly `20/12/8`.

### 2.4 Expansion sensitivity (Measured from the same DP)

- **`solo_starter` if the `tier_1` pool grows** (40 cards, max 8 copies,
  `tier_1` cap 40): number of legal vectors per faction = `ways(n,40,8)`:
  `n=5 → 1`, `n=6 → 1,287`, `n=7 → 62,601`, `n=8 → 1,313,271`,
  `n=9 → 17,309,772`, `n=10 → 167,729,959`, `n=11 → 1,299,917,322`.
  A single added `tier_1` card per faction moves starter derivation from "no
  card choice" to "1,287 vectors/faction (6,435 with Leader×Doctrine)".
- **Standard mono if pools grow** with profile `(n1,n2,n3)` (still max 4,
  caps 20/12/8):
  - `(6,3,2)`: `126` vectors/faction (630; 2,520 configs with L×D).
  - `(7,4,3)`: `1,267,875` vectors/faction (6,339,375; 25,357,500 configs).
  - `(10,6,4)`: `127,543,409,075` vectors/faction (637,717,045,375;
    2,550,868,181,500 configs).
  - `(12,8,4)`: `29,052,645,791,400` vectors/faction.
- **Coalitions with dual-faction cards** (per ordered pair, profile `5/3/2`
  each side, adding `d=(d1,d2,d3)` dual cards; max 4 per card, dual total ≤ 8):

| Dual cards `(tier_1,tier_2,tier_3)` | Vectors per ordered pair | Vectors ×20 pairs |
| --- | ---: | ---: |
| `(0,0,0)` (current) | 1,515,739,380 | 30,314,787,600 |
| `(1,0,0)` | 14,313,443,230 | 286,268,864,600 |
| `(0,1,0)` | 12,588,687,704 | 251,773,754,080 |
| `(0,0,1)` | 10,780,744,917 | 215,614,898,340 |
| `(1,1,0)` | 107,759,894,594 | 2,155,197,891,880 |
| `(1,1,1)` | 522,081,719,884 | 10,441,634,397,680 |
| `(2,1,1)` | 1,997,128,678,465 | 39,942,573,569,300 |

Even one dual card per pair multiplies the search space by roughly 7–9× for
that pair; adding a full 20-card coalition cycle plus ~10 shared dual cards
(P-11 target) puts the space far beyond enumeration (likely >10^22
configurations). Physical deck orderings are irrelevant to strategy (shuffle is
uniform); e.g., one 4×10 list has `40!/(4!)^10 ≈ 1.29×10^34` physical orders;
the meaningful unit is the card-count vector.

### 2.5 Implications for testing

- **Current mono Standard and `solo_starter` can be exhaustively audited**:
  only 5 card vectors and 20 Leader×Doctrine configs each. No uniform sampling
  of card vectors is needed there; the useful search is over Leader×Doctrine
  and seeds/matchups.
- **The real sampling problem begins with:** (a) `solo` unlocked decks (3.67M
  vectors/faction), (b) Standard coalitions (1.5B vectors/ordered pair), and
  (c) future content expansion (P-11). The framework must also be ready when
  U-13 tier cap changes or a second `tier_1` card is added — both change mono
  counts immediately.

---

## 3. Empirical deck-space and variance spike (Measured)

### 3.1 Purpose and design

Because current `standard` mono and `solo_starter` each have only one card
vector per faction (§2), they cannot measure sampling variance. To exercise the
sampling/feature/evaluation pipeline on a real, large legal deck space, this
spike used the **Proposed `solo` unlocked format** from
`docs/singleplayer-progression-design.md` §3 (40 cards, mono, `tier_1` max 8
copies, `tier_2`/`tier_3` max 4 copies, caps `tier_1` 40 / `tier_2` 12 /
`tier_3` 8) which has **3,666,625 legal card-count vectors per faction**. It
contains both endpoints used by the game: the 8×5 tier_1-only starter list and
the 4×10 Standard list are both legal `solo` decks, plus 3,666,623 other
vectors. The format was injected in memory only in the temporary runner; every
deck passed the real `DeckValidation` through `MatchSetup` (all 100 games
validated; 0 setup errors).

**Deck variants per faction (5 factions × 5 variants = 25 deck configs):**

| Variant | Construction rule | Format used for validation |
| --- | --- | --- |
| `starter` | 8 copies of each of the 5 `tier_1` cards (8×5, the `solo_starter` list); Leader/Doctrine `_leader_1`/`_doctrine_1` for all factions to isolate card-list effect | `solo_starter` (real file) |
| `standard` | 4 copies of each of the 10 faction cards (4×10 preset) | `standard` (real file) |
| `rnd1` | Uniform random legal `solo` count vector using exact DP weights; deterministic seed `sha256("spike-20261227-<faction>-rnd1")[:8]` via Python `random.Random` | `solo` (synthetic Proposed) |
| `arch_t3` | Curated archetype recipe: tier split `tier_1=28, tier_2=4, tier_3=8` sampled uniformly within that split with the same deterministic seed method | `solo` (synthetic Proposed) |
| `surrogate_top` | Exact model-point-maximizing legal `solo` vector (bounded knapsack over `tools/card_cost.py` points; deterministic from content + cost model) | `solo` (synthetic Proposed) |

Sampling method (uniform `solo` vector): enumerate legal tier splits
`(n1,n2,n3)` with `n1+n2+n3=40`, `n2≤12`, `n3≤8`; weight each split by
`ways(5,n1,8)·ways(3,n2,4)·ways(2,n3,4)`; pick a split proportional to weight,
then sample each tier's counts sequentially conditional on its remaining sum
using the DP table `ways(n, remainder, max_copy)`. All sampled vectors are
checked against the DP total (3,666,625/faction; exact feature means computed
analytically, not by Monte Carlo).

Feature extraction (`spike_design.py`): per deck — tier counts, type counts
(Unit/Infrastructure/Operation/Directive), MV histogram 1..5, total and average
model points (`card_breakdown` from `tools/card_cost.py`), unit stat sum,
distinct card count, keyword counts, and card copy concentration. Exact uniform
means over the `solo` space are identical in shape across factions (since all
factions share the 5/3/2 tier and 4/2/2/2 type profile):
`tier_1=27.72, tier_2=7.37, tier_3=4.91`; `Unit=16.00, Infrastructure=8.00,
Operation=11.09, Directive=4.91`; mean model points by faction: Industry
215.11, Military 217.43, Commerce 206.78, Government 242.74, Underworld 211.75;
maximum model points: 285.94, 264.05, 256.51, 309.63, 260.73 respectively.

**Match schedule (100 games):**
- Each `(faction, variant)` candidate faces the **standard reference deck of
  each of the other four factions** (one game per opponent; 20 games per
  variant; 4 games per deck config).
- Candidate is seat 0; first-player assignment is balanced per faction (2
  opponents with candidate first, 2 with candidate second) and identical
  across all variants of a faction, so variant comparisons are paired on the
  same opponent, first-player assignment, and **same match seed** (common
  random numbers). One seed per `(candidate faction, opponent)` cell:
  `20261227 + 1000·faction_index + 100·opponent_index + 1`.
- `bot=heuristic`, `max_actions=2000`, all invariants checked after every
  action; `BatchRunner._prepare_match`/`_run_loop` (same path as
  `BatchRunner.run_match`), `HeuristicBot` receives only `PlayerView` + legal
  actions.
- Runner: temporary untracked `tools/deck_spike_runner.gd` in the worktree;
  schedule/decks/analysis under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_work\`.

Exact commands:

```powershell
cd C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_work
C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe deck_space_counts.py      # §2 exact counts
C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe spike_design.py          # sampler/features/25 deck configs + schedule
C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe make_sched_small.py      # 100-game main schedule
$godot = "C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_deckspace `
  --script res://tools/deck_spike_runner.gd -- `
  --schedule C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_work\main_schedule_small.json `
  --out C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_work\main_out.json
C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe analyze_spike.py
```

Ledger: **100 scheduled, 100 completed, 0 errors, 0 draws, 0 unfinished;
all 100 ended by `life_zero` elimination; 0 empty-deck outcomes; max turns 24.**
Average turns 14.19 across all games. All 25 deck configs were accepted by
`DeckValidation`.

### 3.2 Results

#### 3.2.1 Pooled results by deck variant (n=20 games each)

| Variant | Wins / n | Win rate | 95% Wilson CI | Avg turns | Empty-deck games |
| --- | ---: | ---: | --- | ---: | ---: |
| `starter` (8×5 tier_1-only) | **5/20** | **25.0%** | [11.2%, 46.9%] | 14.30 | 0 |
| `standard` (4×10) | **12/20** | **60.0%** | [38.7%, 78.1%] | 14.15 | 0 |
| `rnd1` (uniform random valid `solo`) | **7/20** | **35.0%** | [18.1%, 56.7%] | 15.45 | 0 |
| `arch_t3` (28/4/8 recipe) | **8/20** | **40.0%** | [21.9%, 61.3%] | 14.20 | 0 |
| `surrogate_top` (max model points) | **11/20** | **55.0%** | [34.2%, 74.2%] | 12.85 | 0 |
| Curated/non-random (`standard`+`arch_t3`+`surrogate_top`) | 31/60 | 51.7% | [39.3%, 63.8%] | — | 0 |
| Non-starter (`standard`+`rnd1`+`arch_t3`+`surrogate_top`) | 38/80 | 47.5% | [36.9%, 58.3%] | — | 0 |

Note: the `standard` 60% is **not** evidence that Standard decks beat Standard
decks 60% — the panel is an ordered, non-symmetrical subset of pairings and
only 20 games; the paired comparisons below are the reliable contrasts. Pooled
`starter` uses `_leader_1`/`_doctrine_1` for all factions (for Underworld this
is The Spymaster, not the implemented SD-U4 Crime Lord preset; see §3.2.4).

#### 3.2.2 Per-faction variant win rates (each cell 4 games; 95% Wilson CI)

| Faction | `starter` | `standard` | `rnd1` | `arch_t3` | `surrogate_top` | All variants (n=20) |
| --- | --- | --- | --- | --- | --- | --- |
| Industry | 3/4 (75%) [30,95] | 4/4 (100%) [51,100] | 1/4 (25%) [5,70] | 3/4 (75%) [30,95] | 4/4 (100%) [51,100] | 15/20 (75.0%) [53.1,88.8] |
| Military | 1/4 (25%) [5,70] | 1/4 (25%) [5,70] | 1/4 (25%) [5,70] | 1/4 (25%) [5,70] | 1/4 (25%) [5,70] | 5/20 (25.0%) [11.2,46.9] |
| Commerce | 0/4 (0%) [0,49] | 3/4 (75%) [30,95] | 2/4 (50%) [15,85] | 3/4 (75%) [30,95] | 3/4 (75%) [30,95] | 11/20 (55.0%) [34.2,74.2] |
| Government | 1/4 (25%) [5,70] | 3/4 (75%) [30,95] | 3/4 (75%) [30,95] | 1/4 (25%) [5,70] | 2/4 (50%) [15,85] | 10/20 (50.0%) [29.9,70.1] |
| Underworld | 0/4 (0%) [0,49] | 1/4 (25%) [5,70] | 0/4 (0%) [0,49] | 0/4 (0%) [0,49] | 1/4 (25%) [5,70] | 2/20 (10.0%) [2.8,30.1] |

Read these as **directional only**: each faction×variant cell is 4 games
(95% CI half-width ≥30 pp). The wide spread (Industry 75% vs Underworld 10%,
non-overlapping CIs in this sample) is consistent with the known Industry/
Underworld imbalance flagged in the earlier starter analysis, but this sample
cannot quantify it and is affected by the variant mix and the fixed standard
references. No balance verdict should be drawn from these 20-game faction rows.

#### 3.2.3 Paired deck comparisons vs the `standard` deck (same faction, opponent, seed, first assignment; 20 paired cells)

| Comparison | Mean paired difference | 95% CI | Discordant cells (a wins, b wins) |
| --- | ---: | --- | --- |
| `starter` − `standard` | **−35.0 pp** | [−60.7, −9.3] | (1, 8) |
| `rnd1` − `standard` | **−25.0 pp** | [−44.5, −5.5] | (0, 5) |
| `arch_t3` − `standard` | **−20.0 pp** | [−38.0, −2.0] | (0, 4) |
| `surrogate_top` − `standard` | −5.0 pp | [−14.8, +4.8] | (0, 1) |

Interpretation (Measured for the `solo` testbed, with caveats):
- The **4×10 Standard list outperforms the 8×5 starter list and the uniform
  random / tier_3-heavy solo decks** by 20–35 pp on paired cells. This is
  expected structurally: uniform `solo` space has mean tier split
  `27.7/7.4/4.9` (mean model points ~207–243 depending on faction), while the
  Standard list sits at `20/12/8` (near the maximum tier-2/tier-3 caps;
  model points 230–273). `starter` is the `40/0/0` endpoint.
- **The model-point-maximizing deck is not significantly better than the
  Standard preset** despite 26–39 more model points (paired −5 pp,
  CI [−14.8, +4.8]; 0 wins / 1 loss discordant). Its shape is extreme
  (24 Units, few/no Operations; e.g., Industry `surrogate_top` has 24
  Unit / 8 Infrastructure / 0 Operation / 8 Directive vs Standard 16/8/8/8),
  showing that a linear points-maximizer drops cheap Operations/interaction
  and does not capture synergy or the tempo value of low-cost cards.
- **Starter/canonical decks are not representative of the uniform solo legal
  space**: both are special/extreme points (tier1-only or cap-saturated).
  Evaluating only presets would overstate the strength of an under-tiered
  random deck, and evaluating `surrogate_top` alone would overstate what card
  cost-model points mean. A deck-space screen must include both curated and
  stratified/random samples and report which population it is averaging over.
- **Underworld SD-U4 check (small targeted follow-up):** changing only the
  starter card list's Leader from `und_leader_1` (The Spymaster) to
  `und_leader_2` (The Crime Lord) on the same four paired cells changed
  Underworld's starter result from 0/4 to 1/4 (4 extra games, 0 errors; still
  far too small to judge the exception). This illustrates why starter
  selection must run a properly powered paired design rather than infer from
  one or two cells.

#### 3.2.4 Variance decomposition (Measured, underpowered; 100 games)

Binary outcome `y=1` if candidate wins; overall `p=0.430`, total variance
`p(1−p)=0.2451`. Sequential ANOVA sums of squares over the design (candidate
faction, variant nested in faction, opponent nested in faction, variant ×
opponent interaction, marginal first-player assignment):

| Source | SS | η² of total SS | df | MS |
| --- | ---: | ---: | ---: | ---: |
| Faction (candidate) | 5.260 | **21.5%** | 4 | 1.315 |
| Variant (deck) within faction | 4.500 | **18.4%** | 20 | 0.225 |
| Opponent within faction (includes first-player assignment) | 8.050 | **32.8%** | 15 | 0.537 |
| Variant × opponent within faction | 6.700 | **27.3%** | 60 | 0.112 |
| First-player assignment (marginal) | 0.010 | 0.0% | 1 | 0.010 |
| Residual (pure seed noise; no replication per cell) | 0.000 | 0.0% | 0 | — |
| Total | 24.510 | 100.0% | 99 | — |

**Critical caveat:** the design has exactly **one game per
(faction, variant, opponent) cell**, so the `variant × opponent` SS (27.3%) is
confounded with Bernoulli/seed noise; the 5-way saturated dummy model leaves
zero residual degrees of freedom. Method-of-moments estimates of true
deck-quality SD within faction and of true variant×opponent interaction SD are
both **0** because the observed variance across variant means (0.0563,
SD 0.237) is *smaller* than the expected binomial noise at 4 games/deck
(`p(1-p)/4 = 0.0613`). In plain terms: **at 4 games per deck, random-outcome
noise alone produces the observed spread of deck win rates; this experiment
cannot estimate true random-deck variance.** The reliable measured contrasts
are the paired mean shifts in §3.2.3, not these variance shares.

Practical implication for variance attribution (Proposed): budget for enough
games per deck/cell before interpreting variance components; with 4
games/deck, the binomial noise floor (~25 pp SD) dominates. To separate deck
construction from seed noise, use paired/common-random-number designs and
increase games per deck (formula in §4.7). Faction and opponent/matchup terms
are large and comparable/dominant here, which is consistent with the earlier
finding that matchup structure drives starter outcomes.

#### 3.2.5 First-player / seat effect (Measured)

- Candidate seat was always seat 0; 50 games candidate went first, 50 second
  (balanced per candidate faction × opponent).
- Candidate win rate as first: 42.0% (21/50); as second: 44.0% (22/50);
  difference −2.0 pp.
- **Overall first-player win rate: 49.0% (49/100), 95% Wilson CI [39.4%,
  58.7%]**. No first-player skew was detected in this 100-game sample; the CI
  is still wide (±9.7 pp) and the first-player effect may vary by matchup.
  The marginal SS for first-player assignment is 0.0% in this design partly
  because assignment is identical across variants and nested in opponent
  within faction; a balanced within-matchup first-player design is needed to
  isolate it.

#### 3.2.6 Surrogate/feature screening check (Measured; exploratory)

Pearson correlation between deck features and observed config win rate across
25 deck configs (each n=4 games; very noisy; not a validation):

| Feature | Pooled r | Within-faction r (demeaned) |
| --- | ---: | ---: |
| `model_points` | **+0.39** | **+0.54** |
| `avg_mv` | +0.34 | +0.54 |
| `tier_2` count | +0.45 | — |
| `tier_3` count | +0.31 | +0.44 |
| `type_unit` | +0.29 | +0.36 |
| `type_infrastructure` | −0.11 | — |
| `type_operation` | **−0.45** | **−0.64** |
| `type_directive` | **+0.47** | **+0.61** |
| `distinct_cards` | +0.38 | — |
| `kw_overclock` count | +0.56 | — |
| `kw_exploit` count | −0.51 | — |
| `kw_formation` count | −0.28 | — |

The positive `model_points` correlation is directionally consistent with the
cost model having some signal, but n=25 configs × 4 games cannot validate a
surrogate; operation-heavy decks underperform in this small `solo` sample
(possibly because Operations are reactive/slow under the heuristic bot and
cheap in model points), while Directives and Industry Overclock overperform.
The `surrogate_top` paired result (§3.2.3) is the stronger check: maximizing
model points did not yield a statistically higher win rate than Standard.
**Proposed:** treat surrogate as screening/priority only; always confirm with
simulation; report rank correlation on a holdout of dozens of decks × 16+
games before relying on it.

#### 3.2.7 Telemetry, degeneracy, and bot observations (Measured)

- Across 100 games: 534 attackers declared, 5143 damage to players, 207 units
  destroyed, 12 permanents destroyed, 1095 cards processed, 640 Doctrine
  activations, 357 Operations resolved, 509 capacity gained, 508 Shield
  gained, 344 Debt added, 162 tokens created, 42 units pinned, 6 cards
  recovered, 39 life gained, 454 life lost. Every new Proposed core mechanic
  was exercised by simulated play (HeuristicBot now scores
  `create_token`/`gain_shield`/`add_debt`/`pin_unit`/`recover_unit`, lines
  343–352 of `heuristic_bot.gd`).
- **No degeneracy signals in this sample:** 0 errors/invariant violations, 0
  draws/unfinished, 0 empty-deck losses, max 24 turns, mean turns 14.19
  (variant means: starter 14.30, standard 14.15, rnd1 15.45, arch_t3 14.20,
  surrogate_top 12.85). Thus the spike's adversarial-ish `arch_t3` and
  `surrogate_top` decks did not produce a loop/stall/deck-out flag under this
  schedule; this is a statement about 4 games per deck, not proof of absence
  (§6 covers search and confidence).
- **HeuristicBot limitations/caveats observed/to be aware of:**
  - It is one deterministic policy; win rates are policy-relative. The
    earlier starter analysis showed large swings when bot scoring changed
    (e.g., Military token surge only after scoring `create_token`); this spike
    uses the updated bot but did not run a second bot or human playtest.
  - It plays `end_phase`/attacks deterministically via value heuristics; it
    may undervalue complex/operation-heavy decks (consistent with operation
    count negative correlation and low operation counts in `surrogate_top`).
  - Telemetry shows 6 recovered cards vs 344 Debt / 508 Shield / 162 tokens,
    suggesting some mechanics are rarely exercised or weaker in `solo` sampled
    decks; any conclusion about those mechanics is sample- and bot-limited.
  - Invariant checking was on; all matches completed within `max_actions=2000`
    and no `NO_BOT_ACTION`/`ACTION_REJECTED` errors occurred.

### 3.3 What this spike does and does not establish

- **Established (Measured):** exact current deck-space counts (§2); the
  generator/feature pipeline works through real `DeckValidation`/`MatchSetup`/
  `BatchRunner`/`HeuristicBot`; 100-game deterministic run details; paired
  contrasts show the Standard 4×10 preset beats starter/random/tier_3-heavy
  `solo` decks in this sample by 20–35 pp and matches the model-point maximizer;
  uniform random `solo` decks are *not* representative of presets; 4 games/deck
  is too few to estimate deck-quality variance or single-deck strength.
- **Not established:** any balance verdict for the real `standard`/
  `solo_starter` formats beyond the singleton-space observation; true variance
  components; surrogate validity; cross-bot or human behavior; coalition
  behavior (no coalition games were simulated here); effect of Leader×Doctrine
  alternatives (only `_1/_1` plus the tiny Underworld check); team/FFA deck
  interactions.

---

## 3A. Sample-size implications (Measured inputs + standard formulas)

These are standard planning formulas using the measured discordance and
binomial variance; they explain why the funnel must be staged.

| Goal | Formula (p≈0.5 unless noted) | Required sample |
| --- | --- | ---: |
| 95% CI half-width ±5 pp on one faction win rate | `n = (1.96²·0.25)/0.05²` | **385 games/faction** |
| ±3 pp | same | 1,068 games/faction |
| ±2 pp | same | 2,401 games/faction |
| ±10 pp | same | 97 games/faction |
| ±14 pp (≈ current release 1v1 non-mirror sample: 48 games/faction) | same | ≈49 games/faction |
| Detect 50% vs 60% between two factions (80% power, α=.05, two-sided) | `n/arm = 2(1.96+0.842)²·0.25/0.10²` | **393 games/arm** (≈786 total) |
| Detect 50% vs 55% (80% power) | same | 1,570 games/arm |
| Paired deck comparison: detect 10 pp difference, observed paired-diff SD 0.572 (starter vs standard cells) | `cells = (1.96·0.572/0.10)²` | **126 paired cells** |
| Paired deck comparison: detect 5 pp (same SD) | same | 503 paired cells |
| Single deck win rate ±10 pp | `m = (1.96²·0.25)/0.10²` | 97 games/deck |
| Single deck win rate ±5 pp | same | 385 games/deck |
| Estimate mean of K decks/faction, m games each (true deck SD `σ_D`, 95% CI half-width 5 pp) | `K ≥ (σ_D² + 0.25/m)/(0.05/1.96)²` | see table below |

Deck-population table (Proposed planning, **σ_D is hypothetical** because this
spike could not measure it; shows why per-deck game count matters):

| Hypothetical true deck-quality SD `σ_D` | m=8 games/deck | m=16 | m=32 |
| --- | ---: | ---: | ---: |
| 0.05 (5 pp) | 52 decks/faction | 28 | 16 |
| 0.10 (10 pp) | 64 decks/faction | 40 | 28 |

So a quick pilot (e.g., 20–30 decks/faction × 2–4 games each) can only detect
very large average shifts; it must be followed by focused games on survivors
(paired, common seeds, 16–32 games/deck) before making deck-level claims.

---

---

## 4. Proposed methodology: assessing the deck/meta space without exhaustive enumeration

Everything in §4 is **Proposed** unless labeled Measured/Established. It is
designed to work for current mono/`solo_starter` spaces (exhaustive), future
`solo` unlocked spaces (millions), and Standard coalitions (billions+).

### 4.1 Canonical deck record and feature vector

Represent every evaluated deck as:

```json
{
  "deck_id": "industry__arch_aggro__001",
  "deck_hash": "sha256(canonical_json)",
  "source": "preset|random|stratified|cover|archetype|surrogate|coordinate|evolution|starter_candidate",
  "format": "standard|solo_starter|solo",
  "primary_faction": "industry",
  "secondary_faction": null,
  "leader": "ind_leader_1",
  "doctrine": "ind_doctrine_1",
  "cards": [{"card": "ind_card_01", "count": 4}],
  "feature_version": "deckspace.v1"
}
```

- `deck_id` is human-readable and stable per generation seed/recipe; `deck_hash`
  is over sorted counts + Leader/Doctrine + format + content hash so identical
  decks from different generators deduplicate.
- **Feature vector** for sampling/clustering/surrogate screening (cached per
  content hash; all deterministic from content JSON + `tools/card_cost.py`, no
  simulation):
  - **Tiers**: counts `tier_1`, `tier_2`, `tier_3`; tier shares; number at each
    tier cap; `leader`/`doctrine` categorical one-hot.
  - **Types**: counts `unit`, `infrastructure`, `operation`, `directive`; shares.
  - **Curve**: counts at MV 1,2,3,4,5+; mean MV; cheap (<2), mid (2–3), top
    (≥4) shares; unit vs non-unit curve. Optional derived consistency feature:
    hypergeometric probability of seeing ≥1 card of MV≤t in opening 5 + first t
    draws (for t=1..5), no mulligan (P-04 baseline).
  - **Card strength**: total and average model points (`card_breakdown`), sum
    of unit power/toughness, count of “above-curve” cards (points − 2.5 ×
    ratio × MV).
  - **Mechanics/keywords**: counts per 15 keywords (by template op class:
    damage/drain/draw/shield/debt/token/pin/recover/ramp/buff), counts per
    closed-vocabulary effect op, ability kind counts (static/triggered/
    activated/doctrine), trigger event counts.
  - **Concentration/consistency**: distinct cards, max copies of one card,
    Herfindahl index `Σ(count_i/40)²`, number of singleton cards.
  - **Leader/Doctrine features**: persistent effect ops, activated ability
    cost/effects, keyword references (from content), one-hot Leader/Doctrine ids.
  - **Derived “package” flags**: has token generator, has shield generator, has
    Debt source, has pin, has recover, has capacity ramp, has draw engine,
    has direct removal/damage, has discard, has +stats aura; useful for
    template generation and interpretable clustering.
- Proposed concrete dimension: **40–56 numeric features** (3 tier + 4 type + 5
  curve + 3 strength + 15 keyword + ~8 op-class + 4 concentration + 4 derived
  consistency) plus one-hot Leader/Doctrine (or 2–4 dimensional embeddings).
  Start with 48 dims; drop zero-variance dimensions per content snapshot.

### 4.2 Constrained deterministic generation and stratified / covering-array sampling

**Generator contract (Proposed).** A single format-aware headless module
(`DeckSpace`, GDScript, deterministic) exposes:

- `count_vectors(format_id, faction, constraints) -> int` — exact count using
  DP over tiers/cards/copy limits / faction quotas from format/tier data.
- `enumerate_vectors(format_id, faction, constraints) -> Array` — only when
  count ≤ `enumerate_limit` (e.g., 50,000).
- `sample_vector(format_id, faction, recipe, rng_state) -> deck_def` — uniform
  or recipe-constrained sample; recipe can pin tier quotas, type quotas,
  specific cards/copies, Leader/Doctrine; sequential conditional sampling from
  DP counts (same algorithm as spike §3.1).
- `validate(deck_def)` — delegates to existing
  `DeckValidation.validate_deck` through `MatchSetup`/`ContentDB`; no copied
  format/cap logic in the generator. If generator-side pruning is used for
  performance, it is an optimization only and every emitted deck is validated
  against the authoritative validator (test property: 10,000 generated decks
  100% valid; invalid generation throws/logs and is never scheduled).
- `features(deck_def) -> Dictionary` — vector in §4.1.
- `neighbors(deck_def) -> Array` — legal single-move neighbours for search
  (move 1–k copies from card A to B, swap Leader or Doctrine, change recipe
  quota), generated by proposing and validating (or via DP feasibility).

**Randomization and determinism (Proposed).** Engine-side sampling uses the
existing deterministic RNG (`DeterministicRng`/xoshiro128** from `rng.gd`) or a
documented SHA-256/SplitMix64 domain function implemented identically in
Python and GDScript. Seed derivation:

```
seed64 = splitmix64( FNV1a64(domain) XOR suite_seed XOR content_hash64
                     XOR deck_index XOR opponent_index XOR game_index )
```

Domain tags such as `"ic.deckspace.vector.v1"`, `"ic.deckspace.schedule.v1"`.
Record exact integer seeds (fits 32-bit schedule API; truncate/mask per
documented rule) and schedule hash in reports; same content/deck/schedule seed
must yield byte-identical deck list and game results. For Python prototype
only, `random.Random(sha256(label)[:8])` as in §3 is deterministic on Python
3.13; production should use the documented SplitMix64/engine RNG for
cross-language reproducibility.

**Sampling designs (use in this order as space grows):**

1. **Exhaustive enumeration** when legal configurations ≤ threshold (Proposed:
   ≤ 5,000 static configs for fast audit, ≤ 500 for routine PR). Current
   Standard mono = 20, `solo_starter` = 20 → exhaustive always. Future (6,3,2)
   mono = 2,520 → fast exhaustive.
2. **Stratified sampling** by tier split and type mix: for each stratum with
   legal count (e.g., `(n1,n2,n3)` split, or tier-3 count bin), allocate sample
   size proportional to legal count (or equal per non-empty stratum for
   representation). Guarantees extremes such as `tier_3=8`, all-units,
   all-operations are represented if they exist. Report per-stratum coverage.
3. **Pairwise/covering-array sampling over feature bins** (for spaces where
   uniform samples miss interactions): define 3–4 level bins for key features
   (e.g., tier_3 count: 0 / 1–3 / 4–6 / 7–8; tier_2 count: 0–2 / 3–6 / 7–9 /
   10–12; unit share low/mid/high; curve average low/mid/high; operation count
   none/some/many; directive count none/some; keyword/mechanic focus: none /
   faction A / faction B / mixed; Leader × Doctrine pair levels). Generate a
   deterministic pairwise covering array (IPOG or greedy set-cover; target
   strength 2, optionally strength 3 for the 5–6 most important factors) and
   for each row sample a legal deck satisfying the bin constraints via
   rejection from stratified/uniform sampler or constrained DP. Covering array
   only needs O(levels² · log factors) rows (e.g., 24–48 rows for 8–10 factors)
   instead of the full product. Add explicit boundary recipes that covers may
   miss: all-min-tier deck, max-copies-of-one-card, max tier_3, zero units,
   all operations/directives, every single card maxed in turn.
4. **Curated archetype recipes**: specify recipes in data
   (`data/sim/deck-archetypes.json`, Proposed) using feature constraints rather
   than only card ids so they survive content changes: e.g., “aggro” = MV≤3
   share ≥70%; “control” = tier_3=8, removal/board clear package; “tier2
   midrange”, “keyword package”, “no-unit all non-unit”, “tokens/shield/debt/
   pin/recover package”. Also allow named templates with specific card ids for
   known decks/champions.
5. **Surrogate-extreme candidates**: exact optimization of linear feature
   objectives over legal vectors via bounded knapsack/DP (e.g., maximize model
   points, maximize one card's copies, maximize keyword count, minimize average
   MV, maximize direct damage/ops, maximize consistency) — cheap and finds
   best/worst corners without enumerating.

**Coverage reporting (Proposed):** every sample set reports: legality pass
rate, per-stratum counts vs legal weights, feature-bin coverage matrix,
pairwise coverage %, card inclusion (every card appears in ≥1 evaluated deck),
Leader/Doctrine coverage, and sample entropy. A sample that misses a whole
feature bin or card cannot support a “deck space is healthy” claim.

### 4.3 Archetypes, champions, and adversarial/evolutionary search

**Archetype clustering and representatives (Proposed).**

- Standardize features on the evaluated candidate pool; deterministic k-means
  (k-means++ seeded from a fixed domain seed, or Ward hierarchical for small
  pools) with k chosen by silhouette/elbow or fixed k=3–6 per faction.
- Pick cluster **medoid** (closest real legal deck) as the **champion**; label
  by top loading features/card inclusions; keep cluster size/share.
- Maintain a small **stalwart panel** per faction (3–5 champions):
  current starter/standard presets, an aggro/low-curve representative, a
  control/high-tier or removal representative, and a synergy/mechanic-focused
  representative. These are for focused play and opponent panels, not a
  substitute for sampling.
- Diversity metrics over pool: pairwise feature distance mean/quantiles,
  effective number of clusters (`exp(Shannon entropy)`), distinct cards
  represented, feature-space convex-hull/coverage bins hit, novelty
  (distance to nearest previously evaluated deck).

**Adversarial / evolutionary / coordinate search (Proposed).** Used only after
screening to find dominant/degenerate corners and hidden best responses.

- **Coordinate ascent / greedy best-response**:
  1. Start from candidate seeds: champions, `surrogate_top`, all-in
     single-card decks, every Leader×Doctrine pair with best static shell,
     current flagged decks.
  2. Proposal moves: move 1–4 copies from card A to card B (same or different
     tier, respecting caps/max copies, size/faction quotas); add/remove
     specific counter card; swap Leader/Doctrine; adjust archetype recipe
     quota. Validate each proposal with `DeckValidation`.
  3. Evaluate candidate against a **panel**: current meta champions (one per
     opponent faction/archetype) or evolved opponent population; use paired
     common seeds, balanced first-player, minimum `m_eval` games per panel
     opponent (pilot m_eval=1–2 paired, then promote survivors to 8–16).
  4. Fitness = worst-case matchup win rate (maximin) or `mean_WR − λ·spread` or
     upper-confidence-bound of win rate; accept improvements above noise
     threshold/confidence; run until no improvement or budget exhausted; keep
     a novelty/exploration restart.
- **Evolutionary deck search**: population P=16–32 per faction or across
  factions; genome = count vector + Leader + Doctrine; selection = tournament
  by fitness with paired evaluation; crossover = mix two legal count vectors
  (e.g., per-card average/random inherit preserving sum, then project/repair
  to legal via feasibility/DP or validate-and-redraw); mutation = move copies
  between cards, change 1 Leader/Doctrine, occasionally extreme template;
  elitism 2–4; novelty/entropy pressure to avoid premature collapse. Fitness
  should test against a **co-evolving opponent pool** (self-play) plus fixed
  reference panel to avoid overfitting one opponent; hold out seeds for final
  confirmation.
- **Best-response / meta cycling**: compute best response to current meta
  distribution; add to archive; update meta shares; repeat for G generations
  (e.g., 10–30). Detect dominant strategy if the same deck/archetype remains
  best response and holds high share; detect rock-paper-scissors cycles if
  support rotates.
- Offer **multiple deterministic restarts** (e.g., 4–8) and record search
  traces (generation, candidate deck hash, proposal move, seed, fitness) so
  flagged decks are reproducible without rerunning the whole search.

### 4.4 Meta-game and population evaluation

For a set of evaluated decks `D` (champions + sampled + search elites +
presets), construct the payoff matrix `M[i,j]` = estimated win rate of deck
`i` vs deck `j` (and/or vs faction reference panel) from seeded games, with
game counts and confidence intervals per cell.

Metrics (Proposed):

- **Worst-case matchup**: `min_j M[i,j]` (maximin score); report with CI and
  opponent identity.
- **Matchup spread/polarization**: `max_j M[i,j] − min_j M[i,j]`; variance
  across opponents; hard-counter flags (e.g., win rate outside 30–70% or
  35–65% with confirmation).
- **Field win rate**: weighted average vs representative field panel
  (champions or stratified sample weights; report weights).
- **Meta share / approximate equilibrium**: deterministic multiplicative-
  weights / fictitious play / regret matching over `M` for fixed iterations
  (e.g., 1,000) gives approximate zero-sum meta shares `s` and exploitability
  `max_i (M s)_i − s^T M s`. Also report naive top-deck share,
  tournament-win share, and Herfindahl index.
- **Dominance/health**: whether one deck/archetype exceeds fair share
  (e.g., 1/5=20% for five factions; 30% proposed investigation threshold for a
  deck archetype), equilibrium support size, best-response cycle length.
- **Diversity/novelty**: effective number of archetypes, feature dispersion,
  distinct card coverage, share of evaluated space strata hit.
- **Format extension**: same matrix machinery applies to team/FFA pods using
  existing `BalanceFormats` pods; deck-space searches for teams/FFA would need
  deck-per-seat or team-deck population products (defer; run 1v1 deck audit
  first, then extend to team/FFA champions).

### 4.5 Surrogate / model-based screening

Two levels, both deterministic and cheap:

1. **Static heuristic scoring** (no simulation): model points, curve
   smoothness, colored-pip feasibility, “above/below curve” card quality,
   keyword/mechanic density, Leader/Doctrine package synergy counts, count of
   dead/uncastable cards (e.g., high-MV count vs expected capacity curve),
   hypergeometric draw consistency. Combine into an interpretable score
   (weights in `data/sim/deck-screen-weights.json`, Proposed) or multiple
   objective screens (max points, max curve consistency, max synergy package).
2. **Data-driven surrogate** trained from pilot simulation results: fit a
   regularized linear/logistic model (or small k-NN/kernel if stdlib only) on
   standardized features → predicted field win rate / flag probability. Use
   only to rank and allocate simulation budget; never as certification.
   Validate on held-out decks: Spearman rank correlation, top-k recall,
   calibration; require e.g., ρ ≥ 0.3 and top-20% recall above baseline before
   trusting for promotion. Retrain/version with content hash. With small data
   (e.g., 25 configs), report that surrogate is unvalidated (as in §3.2.6).
3. **Red-flag screens**: flag for immediate simulation priority any static
   extreme: max copies of a single card, all cards of one type (e.g., all
   Operations), `tier_3` cap saturated with removal/draw, zero-unit deck,
   hyper-consistency one-card stacks, capacity-ramp density above threshold,
   “potential loop” keyword combinations (cards with `recover_unit` +
   `unit_destroyed` triggers + tokens), etc. Static screens prioritize; they
   do not declare unfairness.

### 4.6 Multi-stage funnel and active learning / bandit allocation

**Stage table (Proposed).** Thresholds are starting budgets to calibrate.

| Stage | Input | Actions | Output | Budget target |
| --- | --- | --- | --- | --- |
| **0. Static census** | Content + formats | Exact count/enumeration via DP; classify exhaustive vs sampled; coverage strata | Counts, legal-space report, exhaustive flag | <1 s CPU; always run |
| **1. Static/surrogate screen** | Large candidate pool (thousands–millions) | Stratified + pairwise cover sample (24–48 rows/faction), extreme recipes, surrogate score; dedupe; shortlist | 12–24 decks/faction (60–120 configs) + champions | Seconds–minutes CPU; 0 matches |
| **2. Seeded pilot** | Shortlist × champion/opponent panel (e.g., 4 references) | Paired cells (same faction/opponent/seed; balanced first), 1 game/cell initially | Ranked decks with paired deltas/Wilson CIs, variance estimate, survivor list | e.g., 12–20 shortlisted decks/faction × 4 reference opponents × 1 balanced game = 48–80 games/faction (240–400 total across 5 factions) |
| **3. Focused round-robin / evolution** | Top 6–10 decks/faction + champions + suspicious templates | Round-robin among top pool (8–16 games per unordered pair on common seeds, held-out seed split), coordinate/evolution rounds, meta equilibrium | Payoff matrix, meta shares, best-response/dominant candidates, refined survivors (top 20–30%) | ~600–3,000 games per format |
| **4. Release certification** | Final candidates + flags + full preset matrices | Multi-seed held-out bank, ≥2 bot policies (HeuristicBot + RandomBot sanity; future stronger bot), all required pods/formats, confirmation runs, coverage/CI report | PASS/WATCH/FLAG report, gate decision, reproducible artifacts | ~3,000–20,000 games per release (async/parallel; current engine ~1.5–5 s/match/process at snapshot load) |

**Active learning / bandit allocation (Proposed):** at stages 2–3, allocate
next games to cells maximizing uncertainty or decision value:

- For each deck keep Wilson upper/lower bounds; play next game on decks whose
  interval crosses a threshold band (e.g., 45–55% or 60% ceiling) or has
  widest CI. Use deterministic UCB/LCB or Thompson sampling with an RNG seeded
  from suite seed + iteration; record the allocation trail so schedule is
  reproducible from report hash.
- Start with broad shallow coverage (1 game/cell) then promote top and
  borderline candidates via sequential halving/racing (e.g., keep top 50%
  every round) until budget or CI precision target reached.
- Allocate more to matchups with surprising results (large interaction) and to
  deck archetypes near fairness thresholds; reserve budget for mandatory fixed
  cells (all faction matchups/presets) for reproducibility.

### 4.7 Statistical design and certification semantics

- **Paired comparisons / common random numbers (CRN):** for two decks compared
  under the same opponent/first-player condition, use the same match seed
  (as in the spike's paired cells). This removes seed/deck-order variance from
  the difference; analyze paired differences and report discordant cells
  (McNemar-style) plus normal/bootstrap CI. For faction/field win rates, use
  mirrored seating and both first-player assignments within each matchup to
  cancel seat/first effects.
- **Multiple seed banks:** define fixed domain seeds:
  - calibration/development seeds (used during tuning; never for certification
    claims),
  - pilot seeds (`PILOT_SEED`, e.g., 20270101 — Proposed),
  - release seeds (`RELEASE_SEED`, e.g., 20270201 — Proposed; supersedes/extends
    existing release seed `20261226` for deck-space profile),
  - **holdout seeds** (`HOLDOUT_SEED`, e.g., 20270301 — Proposed) generated and
    committed by hash before looking at results; any flag or recommendation
    must replicate on holdout with same direction/band.
  Existing release profile seed 20261226 stays for current `balance_gate.py`
  unless re-baselined; deck-space profile may use its own constants recorded in
  report.
- **Intervals and tests:** Wilson 95% intervals for proportions (avoid normal
  approximation near 0/1); Wilson/Newcombe or paired bootstrap for differences;
  cluster bootstrap by deck/opponent for population-level generalization
  (deck quality as random effect); report exact wins/n and CI; for multiple
  decks/cards apply Benjamini–Hochberg FDR or pre-registered thresholds +
  CI-based confirmation to avoid “winner's curse”.
- **Sample-size planning:** use variance decomposition (§3.2.4, future better
  estimates) and formulas in §3A. Decide games per deck `m`, decks per faction
  `K`, and paired cells `C` from desired minimum detectable effect (MDE) and
  power before running. Never confuse “many games vs one deck” with “many
  decks”; both `K` and `m` matter, and selection bias (max over many decks)
  inflates apparent top-deck strength unless confirmed on held-out games/seeds.
- **Bot and policy generalization:** report bot name/version (content commit)
  for every result; run primary `HeuristicBot` plus at least `RandomBot` sanity
  (and future stronger/search bot when available) on finalists; if a
  recommendation depends on bot policy (e.g., operation value, token scoring),
  flag it rather than certify; human playtest remains the arbiter for fun/
  legibility (E-01).
- **What “certified” means (Proposed):**
  1. *Hard invariants:* all scheduled games complete without errors, invariant
     violations, loops, stalls, or unresolved actions (deterministic gate).
  2. *Exhaustive spaces:* every legal config evaluated on the prescribed
     multi-seed bank; bands/CI criteria applied to the whole space. (Current
     Standard mono and `solo_starter` are in this class.)
  3. *Sampled/large spaces:* report the exact population/weights, sample size
     and coverage achieved, confidence intervals, and search budget; a
     release claim is “no unfair/degenerate deck found within budget B and
     coverage C; estimated tail bound X at 95% confidence”, never “all decks
     fair”. To bound tail risk, combine uniform/stratified sampling with
     adversarial search and importance weighting; treat an unsearched region
     as an unknown risk, not as safe. A pass is a **certified health screen**
     under listed seeds/bots/coverage, with residual risk documented.

---

## 5. First-class workflow A: Starter-deck derivation and selection

**Purpose (designer requirement; links D1/D5 and SP-P2/SP-Q1).** Use the same
`DeckSpace` generator/features/evaluator to choose or validate each faction's
starter deck and Leader/Doctrine so the five starters are balanced, identity-
expressive, representative of the faction's strategy, and robust to content
changes — not hand-tuned in isolation.

### 5.1 Candidate space under current content

- Card lists: `solo_starter` has **exactly one** legal card vector per faction
  (8 copies of each of its 5 `tier_1` cards, §2). Therefore the only current
  starter decision is **Leader × Doctrine per faction** (2 × 2 = 4) and the
  joint set choice across five factions:
  - Per-faction candidates: Industry {Halden/Assembly Line, Halden/Industrial
    Consolidation, Artificer/Assembly Line, Artificer/Industrial
    Consolidation}, likewise 4 per other faction (names/ids in
    `leaders.json`/`doctrines.json`; Underworld currently defaults to Crime
    Lord + Black Market as Proposed SD-U4).
  - Joint starter assignments: `4^5 = 1,024` combinations (before content
    changes); evaluate selected sets via coordinate descent/best-response
    rather than all 1,024 × full round-robin (exhaustive static table is
    cheap; full simulation of 1,024 sets is not).
- If the designer accepts expanding the `tier_1` pool (SP-Q1 alternative) or
  the format copy cap changes, the generator's exact count immediately reports
  the new space: e.g., 6 `tier_1` cards/faction → 1,287 starter vectors/faction
  (6,435 with L×D); 7 → 62,601/faction. The same workflow then runs stage 1–
  4 over card vectors × Leader × Doctrine.
- For future Standard presets (4×10 currently unique; 150-card pool ≈1.27e11
  vectors/faction mono) or coalition starter decks (20 ordered pairs, 1.5B
  vectors/pair current), the generator/cover-array/shortlist/full-eval funnel
  is the only tractable approach; starter selection should use the same
  feature/archetype/identity templates.

### 5.2 Candidate generation rules (Proposed)

1. Enumerate all legal Leader×Doctrine pairs for the faction (primary-only).
2. Build candidate card vectors using, in order:
   - exhaustive enumeration if `count_vectors ≤ exhaustive_limit` (current
     starter: 1);
   - mandatory endpoints: uniform/recipe templates symmetric across factions
     (e.g., all `tier_1` at max copy, balanced tier split, “signature
     mechanic” recipe, max units, max operations/non-units, curve-low/high)
     plus current baseline and any designer exception;
   - stratified + pairwise covering-array sample (e.g., 32–64 card vectors/
     faction) over tier split, type mix, curve, mechanic-focus bins;
   - surrogate top decks (max model points, max consistency, max package
     synergy) as a shortlist.
3. Enforce **symmetric structural recipe** where required by D5/SP-P2 (same
   size/tier/copy/type-curve slot across factions) unless a designer-visible
   exception is recorded (as SD-U4 for Underworld Leader); record recipe id and
   exception id in the candidate metadata.
4. Validate every candidate with `DeckValidation` under its format and verify
   format/schema; dedupe by deck hash.

### 5.3 Scoring and selection (Proposed)

**Reference evaluation.** Build a starter round-robin schedule: all five
selected starters play every other starter (both first-player assignments,
mirrored seating), fixed seed bank with both pilot and holdout seeds; if only
one faction is being varied, hold the other four at current/reference starters
(iterative coordinate descent: optimize one faction's Leader/Doctrine against
the current other four, cycle until no improvement or fixed point; keep top
alternatives per faction). Also run candidate vs a broader reference panel
(e.g., other factions' standard or champion decks) as robustness; report both.

**Scorecard per candidate configuration** (report all components; do not hide
behind one scalar):

| Criterion | Proposed metric | Proposed band / rule | Notes |
| --- | --- | --- | --- |
| Faction win balance | Starter non-mirror win rate (all 4 opponents, both first players) with Wilson CI | Target inside **45–55%** (P-12); release gate **40–60%**; penalize distance outside target; prefer CI overlapping band | Starter D5; thresholds calibrated M5 |
| Matchup spread | Win rate vs each of the other 4 starters; min/max | No matchup outside **35–65%** (P-12) at release; flag hard counters; report matrix | Confirmation with CI/holdout |
| First-player sensitivity | First-player win rate (overall & mirrors) | Target **48–55%**; release 45–55% (mirrors 40–60%) | Same as P-12 |
| Pacing / degeneracy | Avg turns, long-game tail (>25 turns), empty-deck losses, draws, stalls, max-actions hits | Avg turns roughly 8–16; empty-deck loss share ≤2–5% (propose 5% for starter, calibrate); zero errors/stalls | Earlier starter analysis flagged Government mirror stall/deck-outs; encode as test |
| Identity expression | Feature alignment with faction identity (signature keywords/mechanics present; e.g., Industry ramp/tokens/retrofit, Military formation/ambush/barrage, Commerce drain/debt/brokerage, Government shield/levy/fortify, Underworld poison/exploit/hit/recover); telemetry counters per game for signature mechanics | Proposed: ≥1 signature keyword/mechanic package present in list; ≥1 signature counter/activation per game on average in played games; distinctiveness: feature distance between faction starter profiles above threshold; report all | Avoid designs that are balanced by erasing faction identity (E-06/E-07) |
| Robustness / generalization | Cross-seed consistency (pilot vs holdout same band/decision), cross-bot (HeuristicBot primary + RandomBot sanity; future stronger bot), sensitivity to opponent panel | Recommendation must hold on holdout seeds and not flip under second bot/panel; report CIs | Prevents overfitting a seed/bot |
| Transform/retention | (a) Strategy retention from starter to unlocked `solo`/Standard list: keyword/mechanic/Leader/Doctrine package overlap and whether starter's signature cards/mechanics remain core in the unlocked preset (feature cosine/Jaccard); (b) starter transform distance (how much curve/type/tier profile shifts at unlock); (c) retention/onboarding proxy: telemetry demonstrates the faction's loop is actually usable in starter games | Proposed: retention overlap ≥0.5 for signature feature set; transform distance report-only; human retention requires playtest telemetry/notes (not claimed from sim) | “Transform/retention” assumption: see DS-U6; no human retention data in deterministic sim |

**Selection algorithm (Proposed):**

1. Stage 0–1: enumerate/sample candidates and static features.
2. Stage 2 pilot: evaluate every per-faction L×D candidate vs the four current
   reference starters on paired seeds (current space: 20 configs → 5 × 4 × 4
   opponents × 2 first × 2 seed blocks = 320 games per candidate round if all
   at once; shortlist top 2 per faction by pilot first if budget-limited).
3. Coordinate descent over factions on full scorecard with pilot seeds; when an
   improving swap exists, evaluate full paired set; repeat to local optimum.
4. Full certification of recommended set (and runner-up where close) on
   holdout seeds with full round-robin (5 factions ×4 opponents ×2 first ×
   `B` seed blocks; e.g., B=8 → 320 games), plus sanity bot check; produce
   report.
5. Optional global check for current 4^5=1,024 sets using surrogate score to
   propose top sets, confirm top few on seeds; document coordinate descent
   local optimum and alternatives.

### 5.4 Report, deltas, and content-change loop (Proposed)

`starter-selection-report.json` fields:

```json
{
  "schema_version": 1,
  "workflow": "starter_selection",
  "format": "solo_starter",
  "content_hash": "...",
  "feature_version": "deckspace.v1",
  "candidate_space": {"vectors_per_faction": 1, "ld_pairs_per_faction": 4,
                      "joint_sets": 1024, "exhaustive": true},
  "seeds": {"pilot": [...], "holdout": [...]},
  "bots": ["heuristic"],
  "candidates": [{"deck_id": "...", "faction": "industry", "leader": "...",
                  "doctrine": "...", "cards_hash": "...", "features": {...},
                  "games": 64, "wins": 33, "win_rate": 0.516,
                  "ci95": [0.40, 0.63], "matchups": {...},
                  "first_player_rate": 0.50, "avg_turns": 14.2,
                  "empty_deck_losses": 0, "identity": {...},
                  "robustness": {...}, "retention": {...},
                  "score_components": {...}, "status": "recommended|alternative|rejected"}],
  "recommended": {"industry": {"leader": "ind_leader_1", "doctrine": "ind_doctrine_1"},
                  "military": {...}, "...": {}},
  "joint_balance": {"faction_win_rates": {...}, "matchup_matrix": {...},
                    "first_player_rate": {...}, "avg_turns": {...}},
  "baseline_delta": {"baseline_report": "...", "faction_win_rate_delta": {...},
                     "matchup_delta": {...}, "changed_cards": [...]},
  "flags": [], "commands": [...], "notes": [...]
}
```

- Markdown summary: recommended per faction (Leader/Doctrine/card recipe),
  runner-ups and trade-offs, balance table with CIs, identity/retention notes,
  and explicit unresolved items (e.g., SD-U4 exception).
- **Content-change delta:** keyed by content hash; when content/format/bot
  changes, rerun on the same seed bank + fresh seeds; report per-faction
  win-rate delta, rank changes, any band violation, which card/Leader/Doctrine
  changes drove it (static diff + telemetry), and whether the previous
  recommendation is still valid. If count space changes (e.g., new `tier_1`
  card), report new counts and switch from exhaustive L×D to staged card-vector
  selection automatically.
- Small empirical check in this spike: §3.2.3 shows the current starter card
  list is 20–35 pp weaker than the 4×10 Standard list in the `solo` testbed
  under the current bot (paired, 20 cells), and the Underworld Crime Lord swap
  moved 0/4 → 1/4 on four paired cells; both are too small to select a final
  starter, but they demonstrate why the full starter selection workflow must
  report CIs and run both pilot/holdout seeds rather than hand-tune from a
  handful of games. Historical starter-deck analysis (§3.3–3.5 of
  `docs/starter-deck-balance-analysis.md`) gives older-configuration
  directional hypotheses (Assembly Line, Crime Lord, Street Tax, etc.) to seed
  candidate templates, not conclusions to preserve.

---

## 6. First-class workflow B: Unfair / degenerate deck detection

**Purpose (designer requirement).** Use the same utility to search the full
legal deck space for decks that are unfair/broken/degenerate even if they are
not current presets: dominant, near-unbeatable, non-interactive, infinite/
loop, excessive stall/deck-out, matchup-polarizing, etc.; report them with
reproducible evidence and turn detection into a repeatable release gate.

### 6.1 Threat taxonomy and observable signals (Proposed)

| Class | Examples | Observable / invariant |
| --- | --- | --- |
| **Hard rule/engine degeneracy** | infinite/self-replacing loop (cf. Spare Parts fixed by I-49), stalled state, action rejection, invariant violation, non-termination | Any engine error/invariant failure; `max_actions` hit; unfinished/draw; repeated `(state_hash, action)` cycle; same-turn action explosion; permanent loop; regression test forever |
| **Stall / non-clock** | deck that wins only by decking opponent; endless shields/grind; no-damage turns; Government-mirror-style 32-turn games | Avg turns >16 band; long-tail >25 turns; empty-deck elimination share high; draws; zero-progress turns; time/action counts |
| **Statistical dominance** | one deck/archetype wins far above field/band, no bad matchups, high meta share | Field win-rate lower CI above ceiling; equilibrium/meta share above threshold; dominance over best responses |
| **Matchup polarizing** | wins ~everything except one hard counter, or near-auto-win vs most field | Worst-case matchup below floor; matchup range/spread above threshold; high variance across opponents |
| **Non-interactive / solitaire** | combo deck that ignores opponent; zero attacks/blocks/opponent-unit interaction while winning | Opponent interaction counters near 0; damage/removal/attacks metrics; short game with zero combat |
| **Deck-out / card-engine abuse** | extreme draw/discard/recover cycling, 8-copy tier_1 engines in `solo`, unlimited resources | Empty-deck rates, turns, cards drawn/processed, capacity growth curve, repeat-card counts |
| **Format/legality exploit** | deck accepted by validator but violates intent (e.g., second faction zero cards, format mismatch) | Validator passes but structural recipe differs from intended; flag for designer review (not automatically unfair) |
| **Economic/meta health** | one archetype suppresses diversity, rock-paper-scissors collapse | Effective archetypes below floor; feature coverage missing; equilibrium support tiny |
| **Pre-match exploit** | Leader/Doctrine mismatch etc. | Must be prevented by `DeckValidation` (hard error); deck-space generator property tests |

### 6.2 Search strategy by space size (Proposed)

1. **Exhaustive regime (config count ≤ budget):**
   - Current `standard` mono: **20 configs** (5 card vectors × 4 L×D; §2).
     Current `solo_starter`: **20 configs** as well.
   - **Exhaustive audit**: evaluate all 20 configs in a complete round-robin
     (for mono standard: all ordered config pairs; 20 configs with 4 per
     faction → cross-faction config pairs 160 unordered? compute: 10 faction
     pairs ×4×4=160 config pairs ×2 first =320 games; mirrors 5×C(4,2)? plus
     same-faction config mirrors 5×4×3/2×? Actually ordered config pairs 20×19
     =380 ordered pairs excluding self; if include mirrors 20×20=400; a single
     seed with both first assignments gives 760–800 games; quick pilot can
     screen with 1 first/1 seed then full-confirm suspects). For
     `solo_starter` 20 configs likewise. This is feasible and **should be a
     release gate for current mono/starter** (small-space exhaustive
     certification).
   - Any future space with ≤5,000 configs (e.g., (6,3,2) mono = 2,520) can use
     staged exhaustive: static table all; paired pilot all vs champions;
     full-confirm top/suspicious + held-out.
2. **Large static-screened regime (millions–10^12):**
   - DP/count + exact objective optimization over all legal vectors to produce
     extreme candidates (max points, max copies of each card, max/min tier,
     type, keyword/mechanic count, max cheap cards, max removal, etc.).
   - Covering-array + stratified uniform sample for representative field
     (fairness baseline) and novelty.
   - **All-in card stacks:** for every card `c` in content, build a legal
     deck maximizing copies of `c` under the format (e.g., 8 copies in `solo`,
     4 in Standard) plus best fill; evaluate each stack. This catches
     single-card engines (draw/ramp/recover/shield/op stacks) in O(cards)
     candidates without guessing combos. Also pair stacks for known engine
     pairs (e.g., discard/recover, token+sacrifice, infrastructure+Fortify;
     derive from keyword/ops co-occurrence).
   - Archetype/template recipes + Leader×Doctrine shells (every pair) at least
     as a static screen; simulate shortlisted ones.
3. **Adversarial / coordinate / evolutionary search** (§4.3) over large
   spaces, with:
   - opponent panel = current meta champions + faction references + elite
     archive from earlier generations (co-evolution);
   - fitness for unfairness = e.g., worst-case win rate / lower-confidence
     bound / field win rate with polarization penalty; maintain multiple
     objectives (dominance, polarization, non-interaction, stall) so search
     explores all threat classes, not only average win rate;
   - racing/bandit budget allocation to keep noisy evaluations from creating
     false flags;
   - held-out seed confirmation of top candidates before reporting.
4. **Meta-game layer:** after search, build payoff matrix among current
   presets/champions + found candidates; compute equilibrium/meta share,
   regret, best-response cycles; flag dominant archetypes and diversity
   collapse.

### 6.3 Fairness criteria and thresholds (Proposed; calibrate in M5)

These extend P-12/release bands to deck space; final thresholds need designer
approval (`DS-U1..`). Use confidence bounds + holdout confirmation, never point
estimates alone.

| Metric | Definition | Proposed PASS/WATCH/FAIL bands | Min evidence (proposal) |
| --- | --- | --- | --- |
| Field win rate (deck strength) | Win rate vs representative field (faction champions or stratified sample; weights reported) | PASS upper 95% CI ≤ 55% or point ≤60%? Define: **WATCH** point >55% or upper CI >60%; **UNFAIR_FLAG** lower 95% CI > **60%** (release ceiling) OR point >**65%** (P-12 target) on holdout | ≥60–100 games vs field, holdout seeds |
| Worst-case matchup floor | Min win rate vs representative opponent archetypes (per faction/champion) | **POLARIZING_FLAG** if lower-bound win <30% (P-12 floor 35%, release 30%) or any matchup opponent win >70% (release) / >65% target on holdout; report matrix | ≥16–32 games per relevant matchup for confirm; pilot may flag for promotion |
| Matchup spread | max−min matchup win rate | WATCH if >30 pp; FLAG if >40 pp + floor violation | same |
| Dominance / meta share | Approx equilibrium share or tournament share of top deck/archetype | WATCH >25% (fair share 20%); FLAG >30% or top archetype >50% of equilibrium support | Payoff matrix with games per pair; holdout confirmation |
| First-player dependence | First-player win rate / mirror asymmetry for the deck's matchups | Outside 45–55% release/48–55 target with CI confirming | ≥100 games/deck? or field aggregate |
| Pacing | Avg turns; long-game tail >25 turns; >16 avg | WATCH outside 8–16 avg or >2% long tail; FLAG average >20 or >5% long tail / stall | ≥60 games; telemetry |
| Deck-out / non-finish | Empty-deck elimination share, draws, unfinished/max-actions | FLAG deck-out share >5% for a deck or >2% field? (proposal; earlier starter 20-card had 38% deck-outs = clearly bad; current 40-card ~0–1/160); hard FLAG any unfinished/max-actions/invariant error | Exhaustive deterministic check for errors; ≥100 games for rates |
| Loop/invariant | Engine errors, invariant violations, repeated state cycle, action explosion | **HARD FAIL** immediate; permanent regression test; blocks gate | Any occurrence |
| Non-interactive / solitaire | Share of wins with zero/no meaningful opponent interaction (attacks declared by opponent=0, damage to opponent units=0, blocks=0) while winning high | FLAG if >50% of wins are non-interactive and field WR above 55% or game length extreme; inspect telemetry/replays | Dedicated telemetry fields; holdout review |
| Diversity health | Effective number of archetypes/clusters; feature coverage; missing cards/mechanics | WATCH if effective archetypes <2.5 of 5 or a card/mechanic never appears in any legal/strong deck | Pool coverage report |
| Legality/structure | Every deck passes `DeckValidation`; format recipe matches | Hard FAIL on invalid deck emitted; generator property test 10k samples | Every build |

**Distinguishing “legal but unfair” from “strong optimal deck”:** A deck is a
**strong optimal deck** if it is the best legal choice but remains inside the
accepted health bands (e.g., field WR in 55–60% below ceiling, has at least one
reasonable counter or worst-case matchup ≥35–40%, does not degenerate/stall,
meta share below dominance threshold). It is **legal but unfair/broken** if it
crosses hard bands with statistical confidence (e.g., field WR lower CI >60%
or point >65%, matchup floor/counterplay violated, dominance share beyond
threshold, or non-interactive/loop/stall). Report labels `PASS`, `STRONG`
(inside bands, monitor), `WATCH`, `UNFAIR_FLAG`, `DEGENERATE_FLAG`; only flags
trigger designer review/ban/nerf decisions; no automatic nerf from a raw top
sample.

### 6.4 False-positive / false-negative risks and mitigations (Proposed)

| Risk | Source | Mitigation |
| --- | --- | --- |
| **False positive (flagging a fair deck)** | Winner's curse/multiple comparisons across many searched decks; small n; seed/bot overfit; lucky matchup panel; surrogate mis-ranking; threshold cherry-picking | Holdout seeds generated/committed before search; require lower 95% CI beyond threshold and replication; FDR control across tested decks; blind confirmatory run; multiple bots; report raw effect sizes/CIs; designer review before nerf; pre-register bands in data file |
| **False positive from bot artifact** | HeuristicBot exploits/misses specific cards (e.g., never sets an Operation, overvalues tokens), making a deck look broken only vs bot | Multi-bot comparison (HeuristicBot + RandomBot sanity + future search bot); inspect replays/telemetry; scenario probes; human playtest for final; label policy-dependent vs rule-degenerate |
| **False negative (missing a broken deck)** | Search budget/convergence; template/surrogate blind spots; weak bot can't execute combo; rare matchup/team/FFA interaction; content update invalidates audit | Multiple deterministic restarts; all-in card/Leader shells; novelty archive; covering-array + uniform sample as breadth complement; exhaustive small spaces; coverage/budget statement; periodic reruns triggered by content hash; scenario probes; stronger/future bots; human playtest; team/FFA extension later |
| **Statistical illusion** | Treating 4-game/deck spread as real variance (as spike shows); p-hacking thresholds | Sample-size planning (§3A, §4.7); paired CRN; Wilson/CIs; pre-registration; separate pilot vs holdout seeds; report exact n |
| **False sense of completeness** | Claiming “all decks fair” from finite sample in 121B space | State certified scope: exhaustive spaces exact; sampled spaces “no flag found within budget/coverage + tail bound”; document residual risk and unsearched regions (e.g., dual cards before data exists); never present as proof |
| **Format/content drift** | Threshold or cost model tuned to one content version/bot | Key reports by content hash; re-run baseline + fresh seeds on content change; delta report; tests pin thresholds data version |

### 6.5 Small empirical check run in this spike (Measured; not a certification)

- **Exhaustive current spaces (static, exact):** `solo_starter` = 20 configs and
  `standard` mono = 20 configs; this already bounds the entire mono/starter
  configuration space. No unfair card-vector can be hidden there because there
  is only one vector per faction. Running the full 20-config round-robin is a
  tractable next step (not run in this spike due to time; §6.2 estimates
  ~760–800 games per seed block). Leader/Doctrine imbalance (e.g., Venture
  Capital under different content snapshots) remains detectable through the
  Leader×Doctrine axis.
- **`solo` probe (100 games):** the search-adjacent variants `arch_t3`
  (tier-3-heavy) and `surrogate_top` (model-point maximizer) were evaluated
  against all four standard references with 4 games each. Neither produced a
  fairness/degeneracy flag in this tiny sample: pooled win rates `arch_t3`
  40.0% (8/20, CI [21.9,61.3]), `surrogate_top` 55.0% (11/20, CI
  [34.2,74.2]) vs `standard` 60.0%; paired differences vs `standard` were
  −20.0 pp and −5.0 pp respectively; 0 errors, 0 draws, 0 empty-deck losses,
  max 24 turns. `surrogate_top` (the closest thing to a greedy static-search
  deck) had 24 units and few operations, and did **not** exceed the Standard
  preset.
- **What this shows:** the pipeline can generate legal extreme/archetype
  candidates and evaluate them through the real engine; a 4-games/deck sample
  is far too small to declare any deck unfair or to estimate tail risk. The
  proposed workflow must use exhaustive search for small spaces and a
  powered, holdout-confirmed search for large spaces; a clean 100-game screen
  is not evidence of absence.

### 6.6 Reproducible flag report, artifacts, and gate (Proposed)

- **Flag artifact** `unfair-deck-report.json` includes (schema sketch):

```json
{
  "schema_version": 1,
  "workflow": "unfair_deck_audit",
  "content_hash": "...", "format": "standard|solo_starter|solo",
  "tool_version": "deckspace.v1", "bot": "heuristic", "release": "dde4cc4",
  "search": {"strategy": ["exhaustive|static_extremes|cover|coordinate|evolution"],
             "restarts": 4, "generations": 10, "budget_games": 600,
             "coverage": "..."},
  "seeds": {"pilot": [...], "holdout": [...]},
  "decks": [{"deck_id": "...", "deck_hash": "...", "deck_def": {...},
             "label": "DEGENERATE_FLAG|UNFAIR_FLAG|STRONG|PASS|WATCH",
             "games": 120, "wins": 99, "win_rate": 0.825, "ci95": [0.74, 0.88],
             "matchups": {...}, "first_player": {...}, "avg_turns": 12.4,
             "empty_deck_losses": 0, "counters": {...},
             "reasons": ["field_lower_ci>0.60", "matchup_floor<0.30"], "seeds": [...]}],
  "flags": [{"flag_id": "F-001", "deck_hash": "...", "type": "dominance|polarization|stall|loop|noninteractive|deckout",
             "severity": "hard|soft", "evidence": {...}, "holdout_confirmed": true,
             "reproduce_command": "python tools/deck_audit.py --reproduce F-001 --report ..."}],
  "meta": {"payoff_matrix": {...}, "meta_shares": {...}, "regret": 0.02,
           "effective_archetypes": 3.1},
  "limitations": [...]
}
```

- **Reproduction:** each flag includes exact `deck_def` JSON (validated by
  `DeckValidation`), content hash, content commit, bot name/version, complete
  seed list and schedule hash, and a single command that re-runs the flagged
  cells and rechecks the claim (`--reproduce F-001`). Store reports under
  `reports/deckspace/` (not committed, per repo artifact policy); confirmed
  broken/exploit decks get minimized regression fixtures under
  `tests/fixtures/` or `tests/regression/` with a permanent test. For release,
  attach report artifact and summary in release notes/decision record.
- **Repeatable gate integration:**
  - *PR quality-gate (fast, deterministic):* static census tests (exact counts
    for current formats), generator legality property tests, `DeckValidation`
    matrix, scenario probes, and exhaustive **static** audit of current mono/
    `solo_starter` (20 configs each); no long simulation in PR by default.
  - *Nightly / M5 balance job:* quick deck audit profile (100–300 games) over
    current presets + sampled `solo`/coalition probes; report only unless hard
    degeneracy/invariant error.
  - *Release `balance-gate` (workflow `balance-gate` / new deck-audit profile):*
    exhaustive current mono/`solo_starter` runner with full seed bank;
    search audit for larger/upcoming formats with configured budgets; holdout
    confirmation; hard fail on simulation integrity/invariant/loop or
    confirmed `UNFAIR_FLAG`/`DEGENERATE_FLAG` beyond release ceilings unless
    explicitly waived/re-baselined in `DECISIONS.md` with evidence; store
    report + decklists as release artifact. Requirements live in
    `data/sim/deck-space-requirements.json` (Proposed).
  - *Content-change trigger:* body hash change re-runs static census (if space
    leaves singleton regime, report it), quick audit, and starter selection
    delta; any new card is automatically included in all-in stack templates and
    coverage checks.

---

## 7. Architecture and implementation plan

### 7.1 Proposed new modules, tools, and data

| Component | Type / path (Proposed) | Responsibility | Integrates with (no duplicate rules) |
| --- | --- | --- | --- |
| `DeckSpace` | `src/sim/deck_space.gd` (headless `RefCounted`, typed GDScript; could split `deck_features.gd`) | Format-aware exact count/enumeration via DP, uniform/stratified/recipe sampling, feature extraction, legality-aware neighbor generation, canonical deck hashing, deterministic RNG wrapper | `ContentDB.load_content`, `DeckValidation.validate_deck`, format/tier JSON, `card_cost`-equivalent static feature computation (port small deterministic breakdown or read cached model-derived feature file) |
| `DeckCatalog` / deck sets | `src/sim/deck_catalog.gd` + `data/sim/deck-archetypes.json` (Proposed), generated catalog files under `reports/` or `data/sim/generated/` (decide artifact policy) | Loads/saves named deck definitions, presets, champions, sampled pools, search archives; dedupe; metadata (`source`, seeds, recipes) | `ContentDB` deck loader, `MatchSetup.build_player` accepts existing `deck_def` format |
| `DeckEvaluator` / `DeckMatchScheduler` | `src/sim/deck_evaluator.gd` | Builds paired schedules (deck × opponent × seed × first-player), runs matches via `BatchRunner.run_match/_prepare_match` with explicit `seat_entries[].deck_def`, collects compact records + telemetry, supports bots | `BatchRunner`, `MatchSetup`, `HeuristicBot`/`RandomBot`, `PlayerView` (unchanged), `BalanceMetrics` |
| `DeckMeta` | `src/sim/deck_meta.gd` | Payoff matrix, Wilson/paired CIs, ANOVA/variance components, meta-share/regret/replicator approximation, diversity/coverage metrics, flag classification | Pure numeric over `DeckEvaluator` records; no rules |
| `DeckSearch` | `src/sim/deck_search.gd` | Static extremes, all-in shell generator, coordinate ascent, evolutionary search, best-response archive, bandit allocation; deterministic from seed/budget | `DeckSpace`, `DeckEvaluator`, `DeckMeta` |
| `StarterSelector` | `src/sim/starter_selector.gd` or Python orchestration over above | Starter candidate enumeration/sampling, scoring scorecard, coordinate descent, report/delta | `DeckSpace`, `DeckEvaluator`, `DeckMeta`; presets in `data/decks/*_starter.json` read-only |
| `deck_space.gd` CLI runner | `tools/deck_space.gd` (SceneTree script like `tools/balance_report.gd`) | Headless entry for counts/sample/evaluate/audit writing JSON to `--out` | Invoked by Python wrapper |
| Python tooling | `tools/deck_space.py`, `tools/starter_select.py`, `tools/deck_audit.py`, `tools/deck_space_report.py` (render), `tools/tests/test_deck_space*.py` | CLI orchestration, static Python summary/analysis for large candidate pools (optional), report rendering, gate evaluation; no rules ownership; engine remains authority | Existing `tools/balance_report.py`, `balance_gate.py`, `card_cost.py`, `sim.py` patterns |
| Report/requirements data | `data/sim/deck-space-requirements.json`, `data/sim/deck-archetypes.json` (both Proposed, schema-validated via existing validator or Python test) | Thresholds/bands, sample budgets, seed constants, archetype/feature bin definitions (data-driven, tunable without code) | `tools/validate_content.py` extension, `deck_audit.py` |
| Tests | `tests/unit/sim/deck_space_test.gd`, `tests/unit/sim/deck_meta_test.gd`, `tests/integration/sim/deck_evaluator_test.gd`, regression flags | Exact count fixture for current formats; sampler validity (10k generated decks pass `DeckValidation`); deterministic reproducibility; paired schedule balance; meta math; starter exhaustive enum; audit classifier; property tests | Existing headless runner, no UI/timing |
| Workflow | `.github/workflows/deck-audit.yml` (or extend `balance-gate.yml`), `tools/ci.py` static census check | Static census in PR; nightly/release audit profiles; artifact retention | Existing CI quality-gate/balance-gate conventions |

**Reuse boundaries:** `MatchSetup.build_player`/`BatchRunner._prepare_match`
already accept arbitrary `deck_def` and resolve formats from `deck_def.format`
or fallback; `BalanceSuite.run_faction_matrix` currently builds faction-only
seats (`_starter_decks` assumes starter preset for card attribution), so the
integration change is to let `BalanceFormats` pods/seat entries carry optional
`deck_def`/deck id and propagate into `BatchRunner.run_match` (existing
`seat_entries` dict already passes `deck_def` and leader/doctrine overrides).
`BalanceMetrics` per-seat telemetry already works for arbitrary decks; extend
report aggregation with `deck_id`/deck-hash attribution and deck-level
win/CI summaries. No new rules in generator/selector/report; all deck legality
asserted through `DeckValidation`/`MatchSetup`.

### 7.2 Proposed deterministic rules and interfaces

- Engine-side seed derivation (Proposed; documented in `docs/`): use
  `DeterministicRng`/32-bit mix (SplitMix32) over UTF-8 domain string + suite
  seed + content hash + deck hash + opponent hash + game index + first-player
  index; output non-negative 31-bit `int` for `BatchRunner` seed (configurable
  but recorded). All schedules emit exact seed list; runner writes per-game
  record `{deck_hash, opponent_hash, seed, first_player_seat, result, turns,
  counters}`; same inputs → same JSON bytes.
- CLI sketch (Proposed):

```bash
# Static deck-space census and sampling
python tools/deck_space.py counts --format standard
python tools/deck_space.py counts --format solo_starter --format solo
python tools/deck_space.py sample --format solo --faction industry \
    --design cover --rows 32 --seed 20270101 --out reports/deckspace/sample.json
python tools/deck_space.py features --deck reports/... --out ...

# Starter selection workflow
python tools/starter_select.py --format solo_starter \
    --factions all --leaders all --doctrines all \
    --seed-bank pilot --games-per-pair 4 --out-dir reports/starter-select
python tools/starter_select.py --format solo_starter --certify \
    --seed-bank holdout --baseline reports/starter-select/previous.json \
    --out-dir reports/starter-select-release

# Unfair / degenerate audit workflow
python tools/deck_audit.py --format standard --exhaustive \
    --seed-bank pilot --holdout-seed-bank holdout \
    --out-dir reports/deckspace/standard-audit
python tools/deck_audit.py --format solo --search cover,extremes,coordinate,evolution \
    --budget-games 600 --seed 20270101 --out-dir reports/deckspace/solo-audit
python tools/deck_audit.py --reproduce F-001 --report reports/deckspace/.../audit.json
```

### 7.3 Phased plan (Proposed)

| Phase | Scope | Deliverables | Gate/cadence |
| --- | --- | --- | --- |
| **Phase 0 — Spike (now)** | Counts, small `solo` testbed run, methodology + workflows + plan | This report; temporary scripts | No repo code; done |
| **Phase 1 — Static foundation** | `DeckSpace` counts/DP/enumeration/sampling/features/hash + GDScript tests; Python counts CLI; static census for `standard`, `solo_starter`, (optional synthetic `solo` only if designer accepts format); legality property tests; update `ContentDB` format list if `solo` accepted | `src/sim/deck_space.gd`, `tools/deck_space.py`, tests; exact counts asserted in tests (current: 5 mono vectors, 20 configs, 30.31B coalition vectors etc.); static report | PR quality-gate (fast, deterministic); no long sim |
| **Phase 2 — Evaluation + starter selection prototype** | `DeckEvaluator`/paired scheduler, `DeckMeta` CIs/variance, extend `BalanceSuite` deck-catalog input; `StarterSelector` exhaustive 20-config L×D workflow on current `solo_starter` with pilot/holdout seeds; report schema + delta | Starter selection report for current 5 factions with recommendations/alternatives and CIs; cost estimate runtime (~320 games/set run); update docs (`TESTING.md`, `DECISIONS.md` proposed entries) | Nightly/manual M5; review designer thresholds |
| **Phase 3 — Unfair-deck audit** | Exhaustive current mono/`solo_starter` audit; seed certificate/templates (all-in shells, static extremes), cover arrays; coordinate/evolutionary search prototype; meta matrix/meta-share; flag classifier + reproduce command; requirements JSON | `tools/deck_audit.py`, `src/sim/deck_search.gd`; audit reports; regression fixture path; release gate hook in `balance_gate.py`/workflow | PR static partial; release full audit (holdout confirmation); artifact retention |
| **Phase 4 — Expansion readiness (M4+)** | Generalize DP/sampler to coalitions with dual cards and unlock constraints; scale search/budget/parallel jobs; starter selection for Standard/coalition presets; multi-format (2v2/3v3/FFA) deck-population extensions; stronger bots/multi-bot certification | Updated counts/tests; P-11 content onboarding checklist; CI runtime budget plan | Release/M4 gates; reevaluate thresholds with M5 data |

### 7.4 Retention of reproduce artifacts (Proposed)

- Reports/decks/schedules copied into `reports/deckspace/<workflow>/<content_sha8>/<seed>/`
  (ignored by git per repo policy); each report embeds `content_hash`, tool
  version, bot name, exact seeds, deck definitions, schedule hash, command,
  and result records enough to replay a flagged game (`seed` + deck defs +
  first player). For CI, upload reports as workflow artifacts for release and
  nightly; for M5 balance records, copy summary + flagged decklists into
  decision/evidence notes. Do not commit generated reports/caches per
  `AGENTS.md`.

### 7.5 Open questions / decisions needed

| ID | Question / decision | Classification | Recommendation / temporary assumption |
| --- | --- | --- | --- |
| **DS-U1** | Deck-space fairness thresholds (field WR ceiling 60/65%, matchup floor 30/35/65%, dominance share 25–30%, deck-out/stall/non-interactive thresholds) | **Unresolved** — needs designer + M5 calibration | Implement as data in `deck-space-requirements.json`; start from P-12/release values (field WR 55/60 watch, 60/65 flag; matchup 35–65 target, 30–70 release; first-player 48–55/45–55; avg turns 8–16) and mark Proposed; do not enforce statistical flags as bans without designer review |
| **DS-U2** | Is “strong optimal deck” allowed without nerf if inside bands (strong = e.g., 55–60% field, counterable)? Ban/nerf only for `UNFAIR_FLAG`/`DEGENERATE_FLAG`? | **Unresolved** (designer policy) | Proposed: `STRONG` = monitor/tune optional; `UNFAIR_FLAG`/`DEGENERATE_FLAG` blocks release and triggers designer review; no automatic hotfix; record waivers in DECISIONS.md |
| **DS-U3** | Accept Proposed `solo` unlocked format (40 cards, t1 max 8, t2/t3 max 4, caps 40/12/8) in repo for sampling; confirm SP-Q1 (`solo_starter` exception) | **Unresolved** — user/designer decision; blocker for official `solo` deck audits | Temporary assumption: keep `solo` out of `data/formats/` until approved; spike injected in memory; counts reported as Proposed format. If rejected, deck-space tests target Standard/coalitions/solo_starter only |
| **DS-U4** | Confirm Underworld starter exception SD-U4 (Crime Lord vs Spymaster) with powered starter selection | **Unresolved** — existing SD-U4; this spike's 4-game check is insufficient | Run StarterSelector full L×D matrix (4 candidates for Underworld vs reference four) with pilot+holdout seeds before deciding; keep current I-50 file as implemented provisional |
| **DS-U5** | Starter scoring weights/criteria ordering (balance vs identity vs retention) and thresholds; what counts as “identity-expressive” and “representative” | **Unresolved** — designer input needed on vision; implementation proposes metrics | Proposed: hard structural invariants; balance bands and matchup floor first; identity as minimum feature/telemetry criteria; retention/transform reported; require designer review of scorecard trade-offs |
| **DS-U6** | “Transform/retention” definition in starter workflow | **Unresolved / clarification** | Temporary assumption in §5.3: (a) strategy/feature retention from starter to unlocked/Standard preset, (b) transform distance report, (c) identity/mechanic usage proxy; human player retention requires playtest/telemetry and is not inferred from sim |
| **DS-U7** | Bot policy used for deck-space certification (HeuristicBot only vs multi-bot; when a stronger bot exists) | **Unresolved / agent implementation choice pending bot roadmap** | Proposed: HeuristicBot primary + RandomBot sanity for screening; final flags require confirmation across ≥2 policies and holdout seeds; label any policy-dependent result; never tune thresholds to one bot |
| **DS-U8** | Sample budgets/runtime per CI stage (PR static, nightly pilot, release audit) and parallel simulation investment; threshold for exhaustive vs sampled | **Unresolved / agent implementation choice** | Proposed budgets in §4.6; phase 1 exact counts free, quick audit 100–300 games, release 3,000–20,000 games; start with single-process, revisit parallel jobs in M5/M6 (TESTING.md planned `--jobs`) |
| **DS-U9** | How to handle flags spanning formats/team/FFA and future dual cards/coalitions | **Unresolved** (M4+) | Phase 4; initial audit covers 1v1 standard mono/solo_starter/`solo`; extend pod schedules before M4 coalition content lands; new card additions trigger templates/coverage automatically |
| **DS-U10** | Whether `data/sim/deck-screen-weights.json` / archetypes / requirements should be schema-validated by existing `validate_content.py` or Python tests | **Implementation choice** | Prefer JSON schema + validator extension for data files; tests for deterministic math; no rules changes |

---

## 8. Reproducibility appendix

### 8.1 Sampled `solo` decks used in §3 (all 25 deck configs)

Columns are copies of `c01`..`c10` = the faction's `*_card_01`..`*_card_10`
in `cards.json` order (5 `tier_1`, 3 `tier_2`, 2 `tier_3`). Every row sums to
40 and passed `DeckValidation` under the labeled format (`starter` =
`solo_starter`; `standard` = `standard`; `rnd1`/`arch_t3`/`surrogate_top` =
synthetic `solo`). Leader/Doctrine were `_leader_1`/`_doctrine_1` for all
factions in the 100-game run.

| Faction | Variant | c01 | c02 | c03 | c04 | c05 | c06 | c07 | c08 | c09 | c10 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Industry | starter | 8 | 8 | 8 | 8 | 8 | 0 | 0 | 0 | 0 | 0 |
| Industry | standard | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 |
| Industry | rnd1 | 8 | 0 | 5 | 8 | 7 | 3 | 0 | 2 | 3 | 4 |
| Industry | arch_t3 | 5 | 8 | 7 | 2 | 6 | 2 | 1 | 1 | 4 | 4 |
| Industry | surrogate_top | 8 | 8 | 4 | 0 | 0 | 4 | 4 | 4 | 4 | 4 |
| Military | starter | 8 | 8 | 8 | 8 | 8 | 0 | 0 | 0 | 0 | 0 |
| Military | standard | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 |
| Military | rnd1 | 5 | 1 | 8 | 4 | 5 | 4 | 4 | 1 | 4 | 4 |
| Military | arch_t3 | 4 | 6 | 8 | 8 | 2 | 2 | 2 | 0 | 4 | 4 |
| Military | surrogate_top | 8 | 8 | 8 | 0 | 0 | 4 | 4 | 0 | 4 | 4 |
| Commerce | starter | 8 | 8 | 8 | 8 | 8 | 0 | 0 | 0 | 0 | 0 |
| Commerce | standard | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 |
| Commerce | rnd1 | 7 | 7 | 1 | 8 | 6 | 4 | 4 | 3 | 0 | 0 |
| Commerce | arch_t3 | 8 | 7 | 4 | 1 | 8 | 3 | 0 | 1 | 4 | 4 |
| Commerce | surrogate_top | 8 | 8 | 0 | 4 | 0 | 4 | 4 | 4 | 4 | 4 |
| Government | starter | 8 | 8 | 8 | 8 | 8 | 0 | 0 | 0 | 0 | 0 |
| Government | standard | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 |
| Government | rnd1 | 6 | 8 | 5 | 7 | 3 | 2 | 0 | 4 | 3 | 2 |
| Government | arch_t3 | 8 | 6 | 1 | 7 | 6 | 3 | 1 | 0 | 4 | 4 |
| Government | surrogate_top | 8 | 8 | 0 | 0 | 8 | 4 | 4 | 0 | 4 | 4 |
| Underworld | starter | 8 | 8 | 8 | 8 | 8 | 0 | 0 | 0 | 0 | 0 |
| Underworld | standard | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 | 4 |
| Underworld | rnd1 | 8 | 8 | 3 | 7 | 6 | 0 | 4 | 2 | 0 | 2 |
| Underworld | arch_t3 | 3 | 7 | 8 | 2 | 8 | 4 | 0 | 0 | 4 | 4 |
| Underworld | surrogate_top | 8 | 8 | 0 | 0 | 8 | 4 | 0 | 4 | 4 | 4 |

Machine-readable definitions/features are in
`C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_work\spike_decks.json`
and generated by `spike_design.py`; the targeted Crime Lord Underworld check
(4 games) is in `crimelord_out.json`.

### 8.2 Commands and artifacts

- Exact counts: `deck_space_counts.py` (§2); independent DP check included.
- Sampler/features/schedule: `spike_design.py`, `make_sched_small.py` (temp).
- Runner: `tools/deck_spike_runner.gd` (temporary untracked in worktree
  snapshot; do not commit without review/rename); strict copy of
  `BatchRunner.run_match` flow with `_prepare_match`/`_run_loop`, synthetic
  `solo` format in memory, JSONL incremental output.
- Results/analysis: `main_out.json` (100 records), `main_summary.json`,
  `analyze_spike.py`; targeted Underworld check `crimelord_out.json` (4 games).
- No temporary script was committed; worktree existing files were not
  modified. The only repository deliverable is this report.

### 8.3 What would make the empirical evidence production-grade

Repeat §3 with: (a) exhaustive current `standard` mono/solo_starter 20-config
round-robin on pilot + holdout seeds; (b) ≥160 games per sampled deck or a
properly powered hierarchical design (`K` decks × `m` games, §3A); (c)
multiple bots including RandomBot sanity and a future stronger bot; (d)
pre-registered seed banks; (e) full confidence intervals/FDR; (f) team/FFA and
coalition formats once content exists.

