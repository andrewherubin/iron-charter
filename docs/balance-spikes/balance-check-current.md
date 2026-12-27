# Iron Charter — Current Gen-1 Balance Check (post-I-56 / I-60)


> **Historical snapshot:** measurements below predate the I-61 rebalance pass (`DECISIONS.md` I-61), which moved pooled starter/Standard faction spreads into 40-60% bands in two-seed heuristic probes. See `docs/CARD_SYSTEM.md` §6/§7 for current provisional tuning notes; this report remains the pre-I-61 audit baseline.
Status: **Read-only measurement/audit snapshot + Proposed recommendations.**
This report does not change content, decks, formats, framework thresholds, or
code. It is a fresh deterministic check of the current Gen-1 cut (56 cards,
colored-pip costs I-56, tuning pass I-60) using the implemented balance
framework (`tools/balance_report.py`) and deck-space utility
(`tools/deck_space.py`). Labels follow `DECISIONS.md` / `docs/BALANCE_FRAMEWORK.md`:

| Label | Meaning here |
| --- | --- |
| **Measured** | Directly observed in the deterministic runs listed in §1 (commands, seeds, sample sizes, runtimes included). |
| **Proposed** | Recommendation for the next rebalancing pass or threshold/utility policy. Not applied; needs review. |
| **Observation / implementation choice** | A fact about the tool/content snapshot or reversible utility behavior. |

Provenance:

- Worktree: `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_balance_check`, branch
  `feat/balance-check-current`, based on `main` commit `c7fc82d` (PR #152 merge:
  `feat/mechanics-ui-cert-tuning`, includes I-56 colored pips, I-59 Exile UI,
  I-60 showcase/outlier tuning).
- Tools: `tools/balance_report.py` (schema v2, `balance-report/2`),
  `tools/deck_space.py` / `src/sim/deck_space*.gd` (`deckspace.v1`), Godot 4.8
  stable (`GODOT_BIN=C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe`),
  Python `C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe`.
- Content hashes for this snapshot:
  - Deck-space canonical content hash: `a71a847f31fc60e248b5109018c23c7e082ec00c026aa3f89c018edd9525e6a6`
    (compare certification baseline `336b7e98...`; I-60 changed content).
  - Balance-report content hash: `sha256:689ce87bd1656e0c9ec6b22af71bc43a2fd0bdadb1d10ed2e3027bfab070bb34`.
  - Engine hash: `sha256:439c3ecad7bb01d79cc93c3528d91939a0cf8cf618b61b0def0a3b96cbfdbb82`.
  - Bot policy: `heuristic` / `heuristic/v2` (`sha256:276b7c71005b96793845ce03d6e61d0b94e6298b26f13880ad7d026d4b06c077`).
  - Harness hash: `sha256:affccf9d7714ec3e65fbf870a1c2320fb43f090a89a059b98e7f936aca3e4bd6`.
- Content: Gen-1 only, **56 cards** (50 base + 6 showcase), 10 Leaders, 10
  Doctrines. `python tools/card_cost.py --check` passes ("56 cards, 10 Leaders,
  10 Doctrines match model").
- All simulations use `HeuristicBot`, `max_actions=2000`, invariants on. All
  results are bot-policy-relative and single-bot; no RandomBot/second policy or
  human playtest was run.
- Run artifacts were written under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\balance_check_runs` (not
  committed, per artifact policy). Reproduce with the §1 commands.

---

## 1. Runs executed (Measured)

Environment setup used for every command:

```powershell
cd C:\Users\Andrew\AppData\Local\Temp\opencode\ic_balance_check
$env:GODOT_BIN = "C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe"
$PY = "C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe"
$OUT = "C:\Users\Andrew\AppData\Local\Temp\opencode\balance_check_runs"
```

| ID | Command arguments (after `python tools/...`) | Seed | Sample (decks x games) | Simulation games | Wall time | Artifacts under `$OUT` |
| --- | --- | ---: | --- | ---: | ---: | --- |
| Q1 | `balance_report.py --profile quick --seed 20261227 --out-dir $OUT\quick_seed20261227` | 20261227 | 7 formats: 150 matches + scenario probe | 150 | 265.8 s | `quick_seed20261227\` (`balance-report.json/.md`, `games.jsonl`, `scenario-probe.json`) |
| Q2 | `balance_report.py --profile quick --seed 20270101 --formats 1v1 --out-dir $OUT\quick_1v1_seed20270101` | 20270101 | 1v1 only: 105 matches (25 faction + 40 leader + 40 doctrine) + scenario | 105 | 251.6 s | `quick_1v1_seed20270101\` |
| S1 | `deck_space.py starter --format solo_starter --evaluate simulation --max-evaluations 20 --games-per-opponent 4 --seed 20261227 --out $OUT\starter_n4_seed20261227.json --markdown $OUT\starter_n4_seed20261227.md` | 20261227 | 20 candidates x 16 | 320 | 341.0 s | `starter_n4_seed20261227.*` |
| S2 | same as S1 with `--seed 20270101` and `_seed20270101` filenames | 20270101 | 20 candidates x 16 | 320 | 761.5 s (host busy with other Godot jobs) | `starter_n4_seed20270101.*` |
| A1 | `deck_space.py audit --format standard --evaluator simulation --sources preset --budget-evaluations 5 --restarts 0 --generations 0 --games-per-opponent 5 --seed 20261227 --out $OUT\audit_standard_presets_n20_seed20261227.json --markdown $OUT\audit_standard_presets_n20_seed20261227.md` | 20261227 | 5 decks x 20 | 100 | 119.9 s | `audit_standard_presets_n20_seed20261227.*` |
| A2 | same as A1 with `--seed 20270101` and `_seed20270101` filenames | 20270101 | 5 decks x 20 | 100 | 136.5 s | `audit_standard_presets_n20_seed20270101.*` |
| A3 | `deck_space.py audit --format solo_starter --evaluator simulation --sources preset,leader_doctrine --budget-evaluations 20 --restarts 0 --generations 0 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_solo_starter_sim_seed20261227.json --markdown $OUT\audit_solo_starter_sim_seed20261227.md` | 20261227 | 20/20 configs x 4 | 80 | 128.4 s | `audit_solo_starter_sim_seed20261227.*` |
| A4 | `deck_space.py audit --format solo --evaluator simulation --sources preset,archetype,sample --budget-evaluations 16 --restarts 0 --generations 0 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_solo_sample_archetype_seed20261227.json --markdown $OUT\audit_solo_sample_archetype_seed20261227.md` | 20261227 | 16 of 36 generated x 4 | 64 | 81.7 s | `audit_solo_sample_archetype_seed20261227.*` |

Notes:

- Q1/S1/A1/A3/A4 overlapped in pairs on the machine; A2 was run alone.
  Q1 without contention took 265.8 s (4.4 min). An earlier Q1 launch that
  shared CPU with a concurrent starter run was stopped at the 600 s harness cap
  and is not used.
- Two other concurrent Godot launches (a first A2 attempt, 0.7 s, exit
  `3228369023`, and a first S2 attempt, 398.9 s, exit `4294967295`) failed with
  engine exit codes under multi-job contention (other Godot processes from
  parallel work were also present on the host); A2 was rerun sequentially and
  succeeded in 136.5 s; S2 was rerun sequentially and succeeded in 761.5 s
  (host was busy with other Godot jobs for part of that run). No numbers from
  failed launches are used.
- All completed runs: **0 engine errors, 0 unfinished games, 0 draws** (Q1/Q2
  scenario probe also passed: 56 cards, 10 Leaders, 10 Doctrines, 100/100
  abilities measured, 24/24 effect ops exercised).
- Completed simulation total: **1,239 games** (Q1 150 + Q2 105 + S1 320 +
  S2 320 + A1 100 + A2 100 + A3 80 + A4 64).

---

## 2. Content, census, and coverage facts (Measured)

Deck-space census in this snapshot (A1/A4/A3 census fields; unchanged from the
certification baseline's structural counts because no showcase card is
`tier_1` and no format caps changed):

| Space | Card-count vectors | Configurations (vectors x L x D) | Notes |
| --- | ---: | ---: | --- |
| `solo_starter` | 5 (1/faction) | 20 | 5 tier_1 cards x 8 copies = 40; exhaustive |
| `standard` mono | 645 | 2,580 | x4 LxD; showcase cards remain in mono spaces |
| `standard` ordered coalitions (20 pairs) | 1,153,401,995,802 | 4,613,607,983,208 | not audited in these runs |
| `solo` (Proposed, in-memory only, DS-U3) | 222,170,509 | 888,682,036 | `all_in`/archetype/sample only |

Static risks: every `solo_starter` deck reports `single_card_stack` +
`hyper_consistency` (8/40 = 0.20 structural), and every Standard preset reports
`tier_3_heavy` (the 20/12/8 quotas force eight `tier_3` cards). These remain
structural false positives (Proposed: make static-risk checks format-aware or
informational; not changed here).

Simulation card coverage is preset-bound:

- Q1/Q2 `balance_report` uses the five `solo_starter` decks for every format:
  25/56 cards in starter decks, 25 drawn, 24/23/22/19-24 played depending on
  format. All 31 `tier_2`/`tier_3` cards (including all 6 showcase cards:
  `ind_card_11`, `mil_card_11`, `com_card_11`, `gov_card_11`, `gov_card_12`,
  `und_card_11`) are never simulated in Q1/Q2; only the scenario probe exercises
  their abilities/ops.
- A1/A2 Standard presets cover 50/56 cards, 5/10 Leaders, 5/10 Doctrines; the 6
  showcase cards are in no checked-in preset deck and are missing.
- A4 `solo` budget 16/36 covered 53/56 cards (missing `ind_card_11`,
  `mil_card_11`, `und_card_11`), 5/10 Doctrines, 6/10 Leaders; all 5 generated
  `sample` decks went unevaluated (see §5.3).

---

## 3. General balance report — Q1 (all 7 formats) and Q2 (1v1 replication)

### 3.1 All-format summary (Q1, seed 20261227, 150 matches)

| Format | Games | Turns mean (rounds) | Median / p90 / max | First-player wins (rate, 95% CI) | Deck-outs | Flags |
| --- | ---: | ---: | --- | --- | ---: | ---: |
| 1v1 (faction 25 + leader 40 + doctrine 40 = 105) | 25 faction / 105 total | 17.6 | 16 / 22 / 35 | 9/25 = 36.0% [20-55] | 0 | 11 |
| 2v2 | 10 | 25.0 (6.2) | 24 / 29 / 33 | 6/10 = 60.0% [31-83] | 0 | 5 |
| 3v3 | 10 | 37.3 (6.2) | 34.5 / 48 / 59 | 2/10 = 20.0% [6-51] | 0 | 5 |
| ffa3 | 10 | 21.0 (7.0) | 20.5 / 26 / 27 | 7/10 = 70.0% [40-89] (first seat) | 0 | 1 |
| ffa4 | 5 | 29.2 (7.3) | 27 / 36 / 36 | 1/5 = 20.0% | 0 | 0 |
| ffa5 | 5 | 29.8 (6.0) | 28 / 35 / 35 | 1/5 = 20.0% | 0 | 0 |
| ffa6 | 5 | 35.4 (5.9) | 34 / 45 / 45 | 1/5 = 20.0% | 0 | 0 |

All 150 games ended `life_zero`; **0 deck-outs, 0 draws, 0 errors** across all
formats (contrast certification baseline's Commerce deck-out signal in
Starter/Standard audits; in these starter-deck quick games deck-out is absent).
1v1 average 17.6 turns is above the 8-14 target (within the current flag band
8-20); the 1v1 max 35 is the Government mirror (`government_vs_government`),
i.e. the known Government Shield-stall pacing issue persists at
`quick` sample. 2v2/3v3 rounds (6.2) and FFA rounds (5.9-7.3) are inside 4-10
but 3v3 player-turn totals are long (37.3, p90 48, max 59).

### 3.2 1v1 faction balance and seed replication (Q1 + Q2)

`1v1` faction matrix = 25 games (one per ordered pairing incl. 5 mirrors); each
faction has 10 games (8 non-mirror + 2 mirror). Q2 repeats the same 25-game
matrix on seed 20270101. CIs per seed are ±~18-20 points at n=10, so single-seed
faction flags are noise-level; pooling gives n=20.

| Faction | Q1 seed 20261227 | Q2 seed 20270101 | Pooled (n=20) | Pooled 95% CI (Wilson) |
| --- | ---: | ---: | ---: | --- |
| commerce | 6/10 = 60.0% | 4/10 = 40.0% | 10/20 = 50.0% | [30%, 70%] |
| government | 5/10 = 50.0% | 6/10 = 60.0% | 11/20 = 55.0% | [34%, 74%] |
| industry | 4/10 = 40.0% | 5/10 = 50.0% | 9/20 = 45.0% | [26%, 66%] |
| military | 7/10 = 70.0% | 6/10 = 60.0% | 13/20 = 65.0% | [43%, 82%] |
| underworld | 3/10 = 30.0% | 4/10 = 40.0% | 7/20 = 35.0% | [18%, 57%] |
| **First player** | **9/25 = 36.0%** [20-55] | **13/25 = 52.0%** [33-70] | **22/50 = 44.0%** | [31%, 58%] |

- Average 1v1 length: Q1 17.56 (median 16, p90 22, max 35); Q2 17.1 (median
  17, p90 21, max 25).
- Faction **point estimates** flip dramatically between seeds (e.g. Commerce
  60% -> 40%, Military 70% -> 60%, Industry 40% -> 50%, Underworld 30% -> 40%);
  only Military (65%) and Underworld (35%) sit outside 45-55% pooled, and both
  CIs include 50%. Treat single-seed faction flags as screen prompts only.
- First-player rate is 36% on Q1 (flag <48%) and 52% on Q2; pooled 44%
  [31-58%] is inside the 45-55% target's CI but below 50. Mirror first-player
  was 1/5 (20%) in Q1 and 4/5 (80%) in Q2 (n=5 each, pure noise). Current quick
  evidence does not establish a stable first-player edge for starter decks.

Q1/Q2 1v1 Leader/Doctrine matrices (40 games each per seed; each entry 4 games
per seed, so points are ±~40 pts wide; not flagged unless decided >=8 in a
single report):

- Leaders pooled across two seeds (8 games each): `mil_leader_1` 7/8 (87.5%),
  `mil_leader_2` 6/8 (75%), `ind_leader_2` 5/8, `com_leader_1` 4/8,
  `und_leader_1` 4/8, `com_leader_2` 3/8, `gov_leader_2` 3/8,
  `ind_leader_1` 3/8, `und_leader_2` 3/8, `gov_leader_1` 2/8.
- Doctrines pooled (8 games each): `mil_doctrine_1` **7/8 (87.5%)**,
  `gov_doctrine_1` 4/8, `mil_doctrine_2` 4/8, `ind_doctrine_1` 3/8,
  `ind_doctrine_2` 3/8, `com_doctrine_2` 3/8, `und_doctrine_2` 3/8,
  `com_doctrine_1` 2/8, `und_doctrine_1` 2/8, `gov_doctrine_2` **0/8 (0.0%)**.
  All are small-n; the zero for `gov_doctrine_2` (Civil Defense) recurs in the
  starter run (§4) and is the clearest Doctrine outlier to investigate.
- Team/FFA leader/doctrine tables in Q1 (2v2 4 games each, 3v3 6 games each)
  show `com_leader_2`/`com_doctrine_2` at 4/4 in 2v2 and 6/6 in 3v3 (10/10
  combined) and `mil_leader_2`/`gov_leader_1` 5/6 in 3v3. These are tiny
  samples confounded with rotated pods/teammates; treat as screen prompts, not
  evidence.

### 3.3 2v2 / 3v3 / FFA (Q1; small n)

- **2v2** (10 games): Commerce 7/8 = 87.5% [53-98] (flagged), Industry 1/8 =
  12.5% [2-47] (flagged), Government/Military/Underworld each 4/8 = 50%.
  Team compositions are 2 games each (e.g. commerce+government 2/2,
  commerce+underworld 2/2, industry+military 0/2), uninformative at this n.
- **3v3** (10 games): Commerce 7/12 = 58.3% (flagged), Underworld 5/12 = 41.7%
  (flagged), Government/Industry/Military 6/12 = 50% each. Team cells 2 games.
- **FFA** (5-10 games/format; every faction only 4-6 games in ffa4-6, below the
  formatter's `decided >= 8` flag gate, so the absence of faction flags in
  ffa4-6 is **not evidence of balance**). Raw records: ffa3 Commerce 3/6,
  Government 3/6, Industry **0/6**, Military 3/6, Underworld 1/6; ffa4 Commerce
  3/4, Government 2/4, Industry 0/4, Military 0/4, Underworld 0/4; ffa5
  Government 3/5, Commerce 1/5, Underworld 1/5, Industry 0/5, Military 0/5;
  ffa6 Commerce 3/6, Government 2/6, Industry 0/6, Military 0/6, Underworld
  0/6. **Industry is 0/21 seat-games across ffa3-ffa6** (expected ~5 at fair
  share; a ~0.3% screen-level event under uniform shares), and Military is
  3/21; both need a larger FFA-only sample before action. `ffa3` first-seat
  rate 7/10 = 70% triggered the +/-8% fair-share flag at n=10 (noisy).

### 3.4 Card/mechanic signals and Q1 flags

Card signals are `balance_report` simulation-only indicators from starter
decks. Never-played cards are all 31 non-starter cards; among starter cards,
`com_card_03` (Merchant Guild, 0-cost infrastructure) was **drawn 26 times and
played 0 times** in Q1 1v1 (0 processed, 0 games), while it was played in 3/7
games in 2v2 and 4/10 in 3v3; `und_card_01` (Cutpurse) was 0-for-5 games in 3v3
and 6/10 games in 1v1 (played 9, processed 36). These are bot play-rate / deck
selection anomalies worth reviewing before tuning (per framework Proposed
play-rate-review threshold).

Mechanic telemetry in Q1 1v1 (25 games): `tokens_created` 63 (2.52/g),
`shield_gained` 216 (8.64/g), `shield_absorbed` 233 (9.32/g), `processed` 302
(12.08/g), `capacity_gained` 111 (4.44/g, all generic), `cards_recovered` 15
(0.60/g), `draws` 782 (31.28/g), `life_gained` 36 (1.44/g). **Debt, Pin, Exile/
blink/reclaim, sacrifice and graveyard-trigger counters are 0 in 1v1** (the
tier_1 starter package has no Debt/Pin/exile/sacrifice cards and the showcase
cards are not in presets); Debt appears only in 2v2/3v3 (50/101 added,
47/85 paid, 0 forgiven). The simulation therefore does not currently measure
the 6 showcase cards' real-game impact; scenario probe covers functional
coverage only.

Q1 emitted **22 provisional flags**:

- 1v1 (11): Commerce 60% / Industry 40% / Military 70% / Underworld 30% outside
  45-55 (n=10 each, noisy); first player 36% (<48%, 9/25); cards `mil_card_03`
  87.5% (7/8), `mil_card_04` 66.7% (6/9), `mil_card_05` 70% (7/10),
  `und_card_02` 22.2% (2/9), `und_card_04` 33.3% (3/9), `und_card_05` 30%
  (3/10) win% when played (all n=8-10, context/sample noise).
- 2v2 (5): Commerce 87.5% (7/8), Industry 12.5% (1/8), first player 60% (6/10),
  cards `com_card_04` 87.5% (7/8), `ind_card_02` 12.5% (1/8).
- 3v3 (5): Commerce 58.3% (7/12), Underworld 41.7% (5/12), first player 20%
  (2/10), cards `gov_card_02` 66.7% (6/9), `gov_card_04` 66.7% (6/9).
- ffa3 (1): first seat 70% (7/10) vs 33.3% +/- 8% fair-share band.
- Q2 1v1 emitted 6 flags: Commerce 40%, Government 60%, Military 60%,
  Underworld 40% (all n=10), cards `mil_card_03` 75% (6/8), `und_card_02` 33.3%
  (3/9); no first-player flag (52%).

No Q1 flag is strong evidence on its own: every flag is n<=25 and most are
n=8-12, with the framework's own minimum-n guidance (faction >=40, matchup
>=24, card >=25) unmet. They are directional prompts for the targeted audits
below.

---

## 4. Starter certification — S1 (seed 20261227) and S2 (seed 20270101)

### 4.1 Design and sample (Measured)

The `solo_starter` space is exactly 20 legal configurations (5 factions x 1
card vector of 8x five `tier_1` cards x 4 Leader/Doctrine pairs). Each run
evaluates all 20 (`evaluated=20`, `candidate_space.exhaustive=true`,
`ld_pairs_per_faction=4`). Each candidate plays 4 games against each of the four
other-faction **preset** starter decks (candidate is always seat 0; cell seeds
are common across candidates, derived from opponent+game index; first-player
seat alternates `(oi+gi)%2`). Thus each candidate has 16 games per seed, 32
pooled across S1+S2. 0 errors/draws/unfinished in S1 and S2
(`evaluation.errors=[]` both; 640 games total). Overall candidate-game
first-player rate: S1 147/320 = 45.9%, S2 198/320 = 61.9%, pooled
**345/640 = 53.9%** (certification baseline pooled 348/640 = 54.4%, CI
[50.5, 58.2]); the two seeds differ by 16 points on identical decks, a direct
reminder not to act on one starter seed.

### 4.2 S1 candidate results (seed 20261227, 16 games each; full list)

Statuses: `R` = recommended, `A` = alternative, `X` = rejected. `*` marks the
checked-in preset (`data/decks/*_starter.json`). CI is 95% Wilson on 16 games.

| Faction | Leader / Doctrine | Preset | Status | W/16 | Win rate | 95% CI | Avg turns | First-player rate | Deck-outs | Matchup floor-ceiling | Reasons |
| --- | --- | :---: | :---: | ---: | ---: | --- | ---: | ---: | ---: | --- | --- |
| military | `mil_leader_1`/`mil_doctrine_1` | * | X | 12 | 0.750 | [0.51, 0.90] | 18.0 | 0.375 | 0 | 0.50-1.00 | outside_release_band, pacing_outside_band, first_player_outside_band, win_rate_outside_target |
| military | `mil_leader_2`/`mil_doctrine_2` | | X | 12 | 0.750 | [0.51, 0.90] | 14.3 | 0.500 | 0 | 0.25-1.00 | outside_release_band, matchup_floor_low, win_rate_outside_target |
| military | `mil_leader_1`/`mil_doctrine_2` | | X | 11 | 0.688 | [0.44, 0.86] | 17.6 | 0.438 | 0 | 0.25-1.00 | outside_release_band, pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| military | `mil_leader_2`/`mil_doctrine_1` | | X | 10 | 0.625 | [0.39, 0.82] | 14.7 | 0.375 | 0 | 0.50-1.00 | outside_release_band, first_player_outside_band, win_rate_outside_target |
| government | `gov_leader_1`/`gov_doctrine_1` | * | R | 9 | 0.562 | [0.33, 0.77] | 16.4 | 0.562 | 0 | 0.25-1.00 | pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| industry | `ind_leader_1`/`ind_doctrine_1` | * | A | 9 | 0.562 | [0.33, 0.77] | 17.3 | 0.312 | 0 | 0.25-1.00 | pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| underworld | `und_leader_2`/`und_doctrine_1` | * | R | 8 | 0.500 | [0.28, 0.72] | 15.9 | 0.500 | 0 | 0.00-0.75 | matchup_floor_low |
| underworld | `und_leader_2`/`und_doctrine_2` | | A | 8 | 0.500 | [0.28, 0.72] | 15.9 | 0.500 | 0 | 0.00-1.00 | matchup_floor_low |
| industry | `ind_leader_2`/`ind_doctrine_1` | | R | 7 | 0.438 | [0.23, 0.67] | 16.6 | 0.312 | 0 | 0.25-0.75 | pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| underworld | `und_leader_1`/`und_doctrine_2` | | A | 7 | 0.438 | [0.23, 0.67] | 15.4 | 0.688 | 0 | 0.25-1.00 | first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| commerce | `com_leader_2`/`com_doctrine_1` | | X | 6 | 0.375 | [0.18, 0.61] | 15.7 | 0.500 | 0 | 0.00-0.75 | outside_release_band, matchup_floor_low, win_rate_outside_target |
| commerce | `com_leader_2`/`com_doctrine_2` | | X | 6 | 0.375 | [0.18, 0.61] | 16.1 | 0.500 | 0 | 0.25-0.75 | outside_release_band, pacing_outside_band, matchup_floor_low, win_rate_outside_target |
| industry | `ind_leader_2`/`ind_doctrine_2` | | X | 6 | 0.375 | [0.18, 0.61] | 16.2 | 0.375 | 0 | 0.25-0.50 | outside_release_band, pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| underworld | `und_leader_1`/`und_doctrine_1` | | X | 6 | 0.375 | [0.18, 0.61] | 14.9 | 0.625 | 1 | 0.00-0.75 | outside_release_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| commerce | `com_leader_1`/`com_doctrine_1` | * | X | 5 | 0.312 | [0.14, 0.56] | 15.7 | 0.438 | 0 | 0.00-0.75 | outside_release_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| commerce | `com_leader_1`/`com_doctrine_2` | | X | 5 | 0.312 | [0.14, 0.56] | 16.2 | 0.438 | 0 | 0.25-0.50 | outside_release_band, pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| government | `gov_leader_2`/`gov_doctrine_1` | | X | 5 | 0.312 | [0.14, 0.56] | 17.3 | 0.438 | 0 | 0.25-0.50 | outside_release_band, pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| industry | `ind_leader_1`/`ind_doctrine_2` | | X | 5 | 0.312 | [0.14, 0.56] | 16.2 | 0.312 | 0 | 0.25-0.50 | outside_release_band, pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| government | `gov_leader_1`/`gov_doctrine_2` | | X | 0 | 0.000 | [0.00, 0.19] | 15.2 | 0.500 | 0 | 0.00-0.00 | outside_release_band, matchup_floor_low, win_rate_outside_target |
| government | `gov_leader_2`/`gov_doctrine_2` | | X | 0 | 0.000 | [0.00, 0.19] | 15.1 | 0.500 | 0 | 0.00-0.00 | outside_release_band, matchup_floor_low, win_rate_outside_target |

### 4.2b S2 candidate results (seed 20270101, 16 games each; compact)

| Faction | Leader / Doctrine (preset `*`) | S2 status | W/16 | Win rate [95% CI] | Turns / FP rate / deck-outs | Reasons |
| --- | --- | :---: | ---: | --- | --- | --- |
| military | `mil_leader_1`/`mil_doctrine_1` * | X | 12 | 0.750 [0.51, 0.90] | 16.6 / 0.500 / 0 | outside_release_band, pacing_outside_band, win_rate_outside_target |
| military | `mil_leader_1`/`mil_doctrine_2` | X | 12 | 0.750 [0.51, 0.90] | 17.0 / 0.500 / 0 | outside_release_band, pacing_outside_band, matchup_floor_low, win_rate_outside_target |
| military | `mil_leader_2`/`mil_doctrine_1` | X | 11 | 0.688 [0.44, 0.86] | 15.1 / 0.563 / 0 | outside_release_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| military | `mil_leader_2`/`mil_doctrine_2` | X | 11 | 0.688 [0.44, 0.86] | 14.6 / 0.563 / 0 | outside_release_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| government | `gov_leader_1`/`gov_doctrine_1` * | X | 11 | 0.688 [0.44, 0.86] | 15.6 / 0.813 / 0 | outside_release_band, first_player_outside_band, win_rate_outside_target |
| government | `gov_leader_2`/`gov_doctrine_1` | X | 5 | 0.312 [0.14, 0.56] | 17.9 / 0.688 / 0 | outside_release_band, pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| government | `gov_leader_1`/`gov_doctrine_2` | X | 2 | 0.125 [0.03, 0.36] | 14.4 / 0.500 / 0 | outside_release_band, matchup_floor_low, win_rate_outside_target |
| government | `gov_leader_2`/`gov_doctrine_2` | X | 1 | 0.062 [0.01, 0.28] | 14.6 / 0.438 / 0 | outside_release_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| industry | `ind_leader_1`/`ind_doctrine_1` * | X | 10 | 0.625 [0.39, 0.82] | 17.5 / 0.625 / 0 | outside_release_band, pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| industry | `ind_leader_2`/`ind_doctrine_1` | R | 8 | 0.500 [0.28, 0.72] | 15.3 / 0.625 / 0 | first_player_outside_band, matchup_floor_low |
| industry | `ind_leader_1`/`ind_doctrine_2` | X | 6 | 0.375 [0.18, 0.61] | 14.9 / 0.500 / 0 | outside_release_band, matchup_floor_low, win_rate_outside_target |
| industry | `ind_leader_2`/`ind_doctrine_2` | X | 6 | 0.375 [0.18, 0.61] | 14.9 / 0.500 / 0 | outside_release_band, matchup_floor_low, win_rate_outside_target |
| commerce | `com_leader_1`/`com_doctrine_1` * | X | 5 | 0.312 [0.14, 0.56] | 16.2 / 0.688 / 0 | outside_release_band, pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| commerce | `com_leader_2`/`com_doctrine_1` | A | 9 | 0.562 [0.33, 0.77] | 16.6 / 0.813 / 1 | pacing_outside_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| commerce | `com_leader_1`/`com_doctrine_2` | A | 8 | 0.500 [0.28, 0.72] | 15.9 / 0.625 / 0 | first_player_outside_band, matchup_floor_low |
| commerce | `com_leader_2`/`com_doctrine_2` | R | 8 | 0.500 [0.28, 0.72] | 16.4 / 0.625 / 0 | pacing_outside_band, first_player_outside_band, matchup_floor_low |
| underworld | `und_leader_2`/`und_doctrine_1` * | R | 8 | 0.500 [0.28, 0.72] | 15.1 / 0.625 / 0 | first_player_outside_band, matchup_floor_low |
| underworld | `und_leader_2`/`und_doctrine_2` | A | 7 | 0.438 [0.23, 0.67] | 14.1 / 0.688 / 0 | first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| underworld | `und_leader_1`/`und_doctrine_1` | X | 6 | 0.375 [0.18, 0.61] | 14.2 / 0.750 / 1 | outside_release_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |
| underworld | `und_leader_1`/`und_doctrine_2` | X | 6 | 0.375 [0.18, 0.61] | 13.9 / 0.750 / 0 | outside_release_band, first_player_outside_band, matchup_floor_low, win_rate_outside_target |

S2 recommended: Commerce `com_leader_2`/`com_doctrine_2` (8/16), Industry
`ind_leader_2`/`ind_doctrine_1` (8/16), Underworld
`und_leader_2`/`und_doctrine_1` (8/16). No Government or Military candidate is
recommended; `gov_leader_1`/`gov_doctrine_1` (the S1 recommended preset) is
rejected at 11/16 = 68.8% (outside release band). S2 candidate deck-outs: 2
(Commerce l2/d1, Underworld l1/d1).

Per-faction pooled over all 4 Leader/Doctrine variants (64 games/faction per
seed, fixed preset opponent panel, not a symmetric round robin):

| Faction | S1 pooled (64g) | S2 pooled (64g) | Current pooled (128g) | Current 95% CI | Baseline pooled (128g) |
| --- | ---: | ---: | ---: | --- | ---: |
| commerce | 22/64 = 34.4% | 30/64 = 46.9% | 52/128 = 40.6% | [32.5%, 49.3%] | 47.7% |
| government | 14/64 = 21.9% | 19/64 = 29.7% | 33/128 = 25.8% | [19.0%, 34.0%] | 27.3% |
| industry | 27/64 = 42.2% | 30/64 = 46.9% | 57/128 = 44.5% | [36.2%, 53.2%] | 42.2% |
| military | 45/64 = 70.3% | 46/64 = 71.9% | **91/128 = 71.1%** | **[62.7%, 78.2%]** | 79.7% |
| underworld | 29/64 = 45.3% | 27/64 = 42.2% | 56/128 = 43.8% | [35.5%, 52.4%] | 42.2% |

Deck-outs: S1 **1** candidate deck-out (Underworld
`und_leader_1`/`und_doctrine_1`, 1/16); S2 **2** (Commerce
`com_leader_2`/`com_doctrine_1` 1/16, Underworld `und_leader_1`/`und_doctrine_1`
1/16); 3/640 = 0.47% pooled, versus 12 Commerce candidate deck-outs in the
certification baseline. The S1/S2 cross-seed range shows how much the
fixed-preset panel moves with seeds: Commerce 34.4% -> 46.9%, Government 21.9%
-> 29.7%, while Military is stably far above 60% (70.3% / 71.9%).

### 4.3 Preset support and recommendations (S1 + S2)

| Faction preset | S1 status/W (16g) | S2 status/W (16g) | Pooled W/32 (CI) | Baseline pooled W/32 (CI) | Supported? |
| --- | --- | --- | --- | --- | --- |
| Government `gov_leader_1`+`gov_doctrine_1` | R, 9/16 (56.2%) | X, 11/16 (68.8%) | 20/32 = 62.5% [45.3, 77.1] | 17/32 (53.1%, [36,69]) | **Weak / unstable**: recommended S1, rejected S2 (>60%); doctrine_1 much better than doctrine_2 (3/64 across leaders), which is 0/32 S1 and 3/32 S2 |
| Underworld `und_leader_2` (Crime Lord)+`und_doctrine_1` | R, 8/16 (50.0%) | R, 8/16 (50.0%) | 16/32 = 50.0% [33.6, 66.4] | 16/32 (50.0%, [34,66]) | Weak-positive / provisional: recommended both seeds; Crime Lord variants 31/64 = 48.4% vs Spymaster 25/64 = 39.1% current |
| Industry `ind_leader_1`+`ind_doctrine_1` | A, 9/16 (56.2%) | X, 10/16 (62.5%) | 19/32 = 59.4% [42.3, 74.5] | 16/32 (50.0%, [34,66]) | Partial/unstable: preset recommended in neither seed (A then X); utility recommends `ind_leader_2/ind_doctrine_1` in both seeds (7/16 then 8/16; pooled 15/32 = 46.9%) |
| Military `mil_leader_1`+`mil_doctrine_1` | X, 12/16 (75.0%) | X, 12/16 (75.0%) | **24/32 = 75.0% [57.9, 86.7]** | 29/32 (90.6%, [76,97]) | **No**: improved from baseline 90.6% to 75.0%, but rejected in both seeds; all 4 Military variants pooled 65.6-75.0% (21-24/32), all rejected in both seeds |
| Commerce `com_leader_1`+`com_doctrine_1` | X, 5/16 (31.2%) | X, 5/16 (31.2%) | **10/32 = 31.2% [18.0, 48.6]** | 5/32 (15.6%, [7,32]) | **No**: improved from 15.6% to 31.2%, rejected in both seeds; deck-out cluster largely fixed (1 Commerce deck-out in S2/3 total across 640 candidate games vs 12 baseline), but all commerce variants remain <=46.9% pooled; S2 recommends `com_leader_2/com_doctrine_2` 8/16 (pooled 14/32 = 43.8%) |

Pooled two-seed candidate table (32 games each; CIs are Wilson):
Military 65.6-75.0% for all four variants (24, 23, 23, 21 /32);
Government `gov_leader_1/doctrine_1` 20/32 = 62.5%, `gov_leader_2/doctrine_1`
10/32 = 31.2%, `gov_leader_1/doctrine_2` **2/32 = 6.2%** (CI [1.7, 20.1]),
`gov_leader_2/doctrine_2` **1/32 = 3.1%** (CI [0.6, 15.7]);
Industry `ind_leader_1/doctrine_1` 19/32, `ind_leader_2/doctrine_1` 15/32,
`ind_leader_2/doctrine_2` 12/32, `ind_leader_1/doctrine_2` 11/32;
Commerce `com_leader_2/doctrine_1` 15/32, `com_leader_2/doctrine_2` 14/32,
`com_leader_1/doctrine_2` 13/32, `com_leader_1/doctrine_1` 10/32;
Underworld `und_leader_2/doctrine_1` 16/32, `und_leader_2/doctrine_2` 15/32,
`und_leader_1/doctrine_2` 13/32, `und_leader_1/doctrine_1` 12/32 (2
deck-outs). Across both seeds only Industry `ind_leader_2/doctrine_1` and
Underworld `und_leader_2/doctrine_1` are recommended on both seeds; S2
recommends Commerce `com_leader_2/doctrine_2` (8/16) and rejects Government's
preset at 11/16 (68.8%).

Observations and Proposed starter recommendations (not applied):

1. **Do not certify the current starter package.** Only 3/5 factions had a
   recommended candidate in either seed, and the set is unstable: S1 recommends
   Government doctrine_1, Industry `ind_leader_2/doctrine_1`, Underworld Crime
   Lord doctrine_1; S2 recommends Commerce `com_leader_2/doctrine_2`, Industry
   `ind_leader_2/doctrine_1`, Underworld Crime Lord doctrine_1. Only Industry
   `ind_leader_2/doctrine_1` and Underworld Crime Lord doctrine_1 are
   recommended on both seeds; Military and Commerce (S1) have **zero**
   candidates in the 40-60% release band, and Government's preset flips R ->
   X. Pooled per-faction spread is still ~45 points (Military 71.1% vs
   Government 25.8%).
2. **Military starter is still clearly over band** even after I-60 nerfs: all
   four variants 10-12/16 per seed, pooled 21-24/32 (65.6-75.0%; pooled faction
   **91/128 = 71.1% [62.7, 78.2]**, baseline 79.7%). The preset is 24/32 = 75%
   and rejected in both seeds; every Military candidate is rejected in both
   seeds. In S1 the preset beat Commerce 4/4, Government 3/4, Industry 2/4,
   Underworld 3/4. Keep monitoring token/Formation/tier_1 changes and do not
   restore starter certification yet; the I-60 nerfs reduced but did not
   remove the over-performance.
3. **Commerce starter improved but the preset is still under band:** preset
   31.2% in both seeds pooled 10/32 [18.0, 48.6]; S2 variants reach 46.9-56.2%
   (l2/d2 8/16 recommended, l2/d1 9/16 alternative) while S1 variants are
   31.2-37.5%. I-60's Open Ledger/Venture Capital changes removed the baseline
   Commerce deck-out cluster (3/640 total candidate deck-outs vs 12 baseline;
   only 1 commerce deck-out in S2) and pulled average turns to 14.1-16.6
   (baseline doctrine_2 variants ~20); pooled Commerce is 52/128 = 40.6%
   [32.5, 49.3], but the checked-in preset itself remains rejected at 31.2%.
   Needs a compensating Commerce/Debt or tier_1 clock tune without reverting
   deck-out fixes.
4. **Government is the weakest starter faction overall and `gov_doctrine_2`
   (Civil Defense) is a clear outlier:** pooled Government 33/128 = 25.8%
   [19.0, 34.0] (baseline 27.3%); `gov_leader_1`/doctrine_2 and
   `gov_leader_2`/doctrine_2 went **2/32 and 1/32 (3/64 = 4.7% pooled; 0/32 in
   S1)**, losing almost every matchup cell, and `gov_doctrine_2` also went 0/8
   across Q1+Q2 1v1 doctrine matrices. `gov_doctrine_1` (Civic Administration)
   is the only competitive Government doctrine (`gov_leader_1/doctrine_1`
   pooled 20/32, 62.5%); its S2 11/16 (68.8%) is outside the 60% release band
   so the preset's recommendation is seed-unstable. Investigate whether Civil
   Defense's +0/+1 aura and `2G` development drain are too slow under the
   current bot/meta.
5. **Underworld/Government presets remain weak-positive/provisional** and the
   Crime Lord exception is not contradicted: Underworld preset is 16/32 = 50%
   and recommended both seeds; Crime Lord variants pooled 31/64 = 48.4% vs
   Spymaster 25/64 = 39.1% (both Spymaster variants rejected both seeds);
   Underworld has 2 deck-outs (both Spymaster doctrine_1) and its pooled
   faction rate 56/128 = 43.8% [35.5, 52.4] is near band center but every
   non-Military matchup floor is low.
6. **Scorecard/selection caveat:** `recommended` picks the candidate closest to
   50% (e.g. S1 Industry `ind_leader_2/doctrine_1` 7/16, 43.75% over preset
   9/16, 56.25%; S2 Commerce l2/d2 8/16 over l2/d1 9/16, 56.2%), and many
   recommended candidates still carry `first_player_outside_band`,
   `pacing_outside_band`, `matchup_floor_low` or `win_rate_outside_target`
   reasons (e.g. S2 Underworld preset recommended with FP 0.625,
   floor 0.25). "Recommended" here means "least-bad candidate inside the
   release band", not certified balance. A full 20-candidate round robin /
   co-evolving panel, holdout seed 20270201, and >=40-64 games/candidate are
   still needed before adoption.

---

## 5. Unfair / degenerate deck audit

### 5.1 Standard presets — A1 (seed 20261227) + A2 (seed 20270101)

Command shape for both seeds in §1. Each deck plays 20 games (4 other-faction
Standard presets x 5 games; candidate seat 0, balanced first-player cells).
0 errors/unfinished/draws; all 20 games per deck ended `life_zero`; 0 deck-outs
across 200 games. Cards covered 50/56 (missing the 6 showcase cards); Leaders
5/10, Doctrines 5/10 (the five Standard presets use `_leader_1/_doctrine_1`).

Pooled two-seed results (n=40 per deck; labels are per-seed `classify_deck`
outputs; a seed's flag is shown even when the other seed differs):

| Faction preset (4x each 10 cards) | Deck hash (full) | S1 W/20 (label) | S2 W/20 (label) | Pooled W/40 | 95% CI | Avg turns S1/S2 | First-player rate S1/S2 (pooled) | Pooled matchups vs Com/Gov/Ind/Mil/Und |
| --- | --- | --- | --- | ---: | --- | --- | --- | --- |
| Commerce (`com_leader_1/com_doctrine_1`) | `a829abac57bfdfc9e2617481928d0195a64bba79f306c5dde830457d719d0c12` | 19/20 UNFAIR (dominance, ceiling 1.0) | 16/20 UNFAIR (point dominance 0.80, floor 0.2, ceiling 1.0) | **35/40 = 87.5%** | [73.9, 94.5] | 16.7 / 16.1 | 0.55 / 0.60 (23/40 = 57.5%) | 100% (10/10) vs Gov, 90% (9/10) vs Ind, 60% (6/10) vs Mil, 100% (10/10) vs Und |
| Industry (`ind_leader_1/ind_doctrine_1`) | `103b78ae6afa961dc46baf9e8765a5e860816bba7279ad46f01ccb30e2e93fc2` | 11/20 UNFAIR (polarization floor 0, ceiling 0.8) | 10/20 UNFAIR (floor 0, ceiling 1.0) | 21/40 = 52.5% | [37.5, 67.1] | 13.8 / 13.7 | 0.45 / 0.50 (19/40 = 47.5%) | vs Com 0/10 (0%), Gov 6/10 (60%), Mil 6/10 (60%), Und 9/10 (90%) |
| Government (`gov_leader_1/gov_doctrine_1`) | `05aa4b4a7dafa30cb4f897dcee67086f6aa3d0ee3d855f6077feef6b9937b317` | 9/20 UNFAIR (floor 0, ceiling 0.8, FP 0.65) | 8/20 UNFAIR (floor 0, ceiling 0.8, FP 0.70) | 17/40 = 42.5% | [28.5, 57.8] | 16.3 / 17.0 | 0.65 / 0.70 (27/40 = 67.5%) | vs Com 2/10 (20%), Ind 4/10 (40%), Mil 3/10 (30%), Und 8/10 (80%) |
| Military (`mil_leader_1/mil_doctrine_1`) | `666c2deb4434874e97c734e0c6524a391fc197a27c0e70e6d9e8125e8895f51f` | 4/20 UNFAIR (floor 0, long share 0.05, FP 0.60) | 8/20 UNFAIR (floor 0.2, FP 0.90) | 12/40 = 30.0% | [18.1, 45.4] | 15.0 / 16.0 | 0.60 / 0.90 (30/40 = 75.0%) | vs Com 1/10 (10%), Gov 4/10 (40%), Ind 3/10 (30%), Und 4/10 (40%) |
| Underworld (`und_leader_1/und_doctrine_1`) | `7275b5de4d56a39cc41e0308cd475af43108a73bc844e8ec7bd5d1acc6ea7125` | 6/20 UNFAIR (floor 0, ceiling 1.0) | 2/20 UNFAIR (floor 0, ceiling 0.2) | 8/40 = 20.0% | [10.5, 34.8] | 13.6 / 12.9 | 0.50 / 0.50 (20/40 = 50.0%) | vs Com 0/10 (0%), Gov 1/10 (10%), Ind 1/10 (10%), Mil 6/10 (60%) |

Seed-by-seed status counts: both seeds **5 UNFAIR_FLAG / 0 DEGENERATE_FLAG / 0
WATCH / 0 OK** (each deck 20 games, no small-n insufficient flag at n>=20).
Overall pooled first-player wins across all 200 candidate games:
**119/200 = 59.5% [52.6%, 66.1%]**.

Distinguishing robust signals from noisy threshold triggers:

- **Robust screen finding (two independent seeds, n=40):** Commerce standard
  preset dominance: 35/40 = 87.5% [73.9, 94.5], dominance flag in both seeds
  (S1 via lower CI 0.764 > 0.60; S2 via point 0.80 > 0.65), with 100% vs
  Government/Underworld and 90% vs Industry pooled. This is the same pooled
  share (35/40) as the certification baseline (18/20 + 17/20 = 35/40), despite
  I-60's Commerce tuning; I-60 did remove the S1 noninteractive/deck-out
  degenerate reasons (S1 non-interactive share 0.26 now vs 0.56 baseline; S2
  non-interactive share 0.50 is at the strict >0.50 threshold; 0 deck-outs vs
  1/20 each baseline). Treat as a confirmed two-bank **screen** for dominance
  requiring holdout seed 20270201 / multi-bot / targeted larger-n matchup
  confirmation before a content nerf; do not call it holdout-confirmed.
- **Replicated but cell-n=5 polarization:** every deck's per-seed polarization
  flags are triggered on 5-game matchup cells (`min_matchup_games_for_flags=4`).
  Directionally the key edges reproduce across seeds (Commerce beats
  Government/Underworld 10/10 and Industry 9/10; Industry beats Underworld 9/10
  and loses to Commerce 0/10; Government beats Underworld 8/10 and loses to
  Commerce 2/10; Underworld only beats Military 6/10). Because cells are n=5
  per seed/n=10 pooled with wide CIs, treat as a strong **matchup-structure**
  hypothesis (rock-paper-scissors with Commerce at the apex), not as five hard
  per-deck unfair verdicts.
- **Military decline versus baseline is notable but partially noisy:** pooled
  12/40 = 30.0% [18.1, 45.4] vs baseline A7/A8 pooled 17/40 = 42.5% (S1 4/20
  vs baseline 9/20; S2 8/20 same as baseline 8/20). The S1 drop follows I-60's
  military tier_1 body/doctrine nerfs; S2 recovers to 40%. CI includes 40%;
  screen for over-nerf/interaction, confirm on a third seed/holdout.
- **Underworld still low:** 8/40 = 20.0% [10.5, 34.8] vs baseline 5/40 =
  12.5%; slight improvement driven by beating Military 6/10, but 0/10 vs
  Commerce, 1/10 vs Government and 1/10 vs Industry. Replicates the baseline
  weakness and polarization.
- **First-player signal in Standard presets:** pooled 119/200 = 59.5%
  [52.6, 66.1], above the 45-55 P-12 target and near the 40-60 release max;
  Government deck games 67.5% [52.0, 79.9] and Military deck games 75.0%
  [59.8, 85.8] (S1 60% watch -> S2 90% flag for Military; Government 65% ->
  70% both >60). Because the pooled CI includes 60% and these are candidate
  perspective games (not a clean symmetric seat matrix), this is a replicated
  screen signal rather than hard proof; worth a larger dedicated Standard
  first-player check. Note Q1/Q2 starter-deck 1v1 pooled first-player was 44%
  (22/50), so the effect may be format/deck-dependent rather than engine-wide.
- **Per-deck flag thresholds are noisy:** S2 Military first-player 0.90 inside
  20 games is a real sample ratio but at n=20 the 95% CI is roughly [0.70,0.97];
  long-game share 0.05 (1/20) and 0.02 watch triggers are single-game events;
  `matchup_floor/ceiling` flags at 5-game cells fire for 0/5 or 5/5
  deterministically. Proposed (not applied): raise
  `min_matchup_games_for_flags` to ~20-24 or require CI exclusion; gate
  stall/long/deck-out/first-player flags behind larger n or two-bank
  confirmation; keep hard engine/integrity flags ungated.

Reproduction (example for Commerce seed 20261227; full `reproduce_command` is
in each JSON flag):

```powershell
$PY tools/deck_space.py audit --format standard --evaluator simulation --sources preset --budget-evaluations 5 --restarts 0 --generations 0 --games-per-opponent 5 --seed 20261227 --reproduce-hash a829abac57bfdfc9e2617481928d0195a64bba79f306c5dde830457d719d0c12 --out $OUT\repro_commerce_standard_seed20261227.json
$PY tools/deck_space.py audit --format standard --evaluator simulation --sources preset --budget-evaluations 5 --restarts 0 --generations 0 --games-per-opponent 5 --seed 20270101 --reproduce-hash a829abac57bfdfc9e2617481928d0195a64bba79f306c5dde830457d719d0c12 --out $OUT\repro_commerce_standard_seed20270101.json
```

### 5.2 `solo_starter` audit — A3 (seed 20261227)

Exhaustive 20/20 configs (`exhaustive_space=true`), 20 decks x 4 games = 80
games; 0 errors/unfinished/draws; all games `life_zero`; 0 deck-outs in any
audit metrics. Coverage: 25/56 cards (tier_1 only), 10/10 Leaders, 10/10
Doctrines. Status counts: **0 OK / 14 WATCH / 0 UNFAIR_FLAG / 6
DEGENERATE_FLAG** (vs certification baseline A1: 0 OK / 16 WATCH / 0 UNFAIR /
4 DEGENERATE, all four Commerce with deck-out/stall reasons).

All 6 hard flags are small-n stall triggers from one long game
(`stall_long_game_share=0.250>0.050`, plus `stall_avg_turns=23.0>20.0` for the
Military preset and `avg_turns` 16-19 watch on others), each carrying
`insufficient_games=4<min=20`. Flagged decks (full hashes in
`audit_solo_starter_sim_seed20261227.json`):

- `military__preset__b82793373d00...` (`b82793373d00c8c5fc9cbc786a3812a90034feefac50a6310a801083040c616e`):
  3/4, avg 23.0 turns, long share 0.25 -> DEGENERATE stall.
- `military__leader_doctrine__abb573014051...`
  (`abb573014051337648bb2a84c850407006397301bf69a515e6d1a89ff54c7164`):
  `mil_leader_2/mil_doctrine_2`, 3/4, avg 16.0, long share 0.25 -> DEGENERATE.
- `industry__leader_doctrine__33c40382...`
  (`33c403828bde6172963eec7ddab9df217e233b731aca0ed038edcce6fe8bcbb4`):
  `ind_leader_2/ind_doctrine_1`, 2/4, avg 18.0, long share 0.25 -> DEGENERATE.
- Government `gov_leader_2/gov_doctrine_2` (`04243b2c...`) and
  `gov_leader_1/gov_doctrine_2` (`dda45904...`): 1/4 each, avg 18.8, long
  share 0.25 -> DEGENERATE.
- Commerce `com_leader_2/com_doctrine_2` (`aa7c8957...`): 0/4, avg 18.0, long
  share 0.25 -> DEGENERATE.

No dominance UNFAIR flag can fire at n=4 (requires n>=20), so this run neither
confirms nor clears unfairness; it confirms the small-n degeneracy thresholds
are over-triggered. Notably the baseline's Commerce deck-out cluster is absent
(no deck-out share reasons, 0 empty-deck losses in S1 too).

### 5.3 `solo` sample/archetype audit — A4 (seed 20261227)

`--sources preset,archetype,sample --budget-evaluations 16` generated 36 seed
candidates (preset 10 = 5 starter + 5 standard shells; archetype 21; sample 5)
but evaluated only the first 16: all 10 presets + 6 archetypes (Government
low_curve, Commerce tier3_heavy/unit_heavy/low_curve/no_directives, Government
no_directives). **0/5 `sample` decks were evaluated** and 15/21 archetype decks
were cut by the budget; ordering is source-priority then `deck_id`, so
Commerce/Government alphabetical prefixes dominate. Coverage 53/56 cards
(missing `ind_card_11`, `mil_card_11`, `und_card_11`), 5/10 Doctrines, 6/10
Leaders. 0 errors/unfinished/draws; no deck-outs.

Status counts: **0 OK / 15 WATCH / 0 UNFAIR_FLAG / 1 DEGENERATE_FLAG**. The one
hard flag is `government__archetype__542ed285...` (`low_curve`, 2/4, avg 18.5,
long share 0.25, `stall_long_game_share` + `avg_turns`, plus
`insufficient_games=4<min=20`). Notable screen lead (not a flag): Commerce
`tier3_heavy` archetype (`9d4303e9fcf2035247e66c72c13e3d6c5a0d2a9e861358531f8a1cac2bd90bfd`,
4/4, 14.0 turns, 1 noninteractive win share 0.25) beat every preset opponent
4/4; at n=4 this is insufficient evidence, but if the next larger solo audit
confirms Commerce archetype dominance it should be triaged with the Standard
Commerce signal. The five preset shells in the synthetic `solo` format went
2/4, 2/4, 2/4, 2/4, 1/4 (standard shells) and 1/4 Commerce, 1/4 Government,
1/4 Industry, 1/4 Military, 0/4 Underworld (starter shells). `solo` remains a
Proposed in-memory format only (DS-U3 unresolved).

---

## 6. Utility/telemetry observations and Proposed policy changes (no code or threshold changes made)

No new hard functional defect was found in the deck-space starter/audit paths
this run (deterministic reruns matched; all decks validated; no legality/
setup/engine errors). The following are real observations surfaced by the
outputs; nothing was changed because this pass was read-only (fixes would
change harness/telemetry hashes and require new baselines/tests):

1. **Card ITT `games_drawn` omits opening hands -> `play_rate` can exceed
   100%.** `_setup_player_cards` deals the opening hand through
   `_draw_one_card`, which does not emit a `card_drawn` event; `BalanceMetrics`
   counts only `card_drawn` events for card `drawn`. Q1 shows examples where
   `games_played > games_drawn` and play rate >100%: 1v1 `gov_card_04`
   (10 played games / 9 drawn games), `und_card_05` (10/9); 2v2
   `com_card_04` (8/7), `gov_card_04` (8/7), `ind_card_05` (7/5); 3v3
   `com_card_04` (12/9), `com_card_05` (11/8), `gov_card_05` (12/11),
   `ind_card_04` (12/11), `ind_card_05` (12/11); ffa5/ffa6 similar. The
   existing `balance_suite_test.gd` assertion
   `games_drawn >= games_played` checks only the first card with
   `games_drawn > 0`, so it misses the violation. **Proposed:** count
   opening-hand cards as "seen/drawn" for ITT (or rename the metric and
   document its meaning), and make the regression assert the invariant for all
   cards. This changes telemetry/harness hash, so it should be a separate
   reviewed measurement fix + re-baseline, not part of a tuning pass.
2. **Small-n flags are over-triggered (threshold policy, not a bug).**
   `stall`/`long_game_share`/`deck_out_share`/`draw_rate`/`noninteractive`
   are not gated by `min_games_for_stat_flags`; A3 and A4 get 6/20 and 1/16
   `DEGENERATE_FLAG`s at n=4 from a single >25-turn game, while all carry
   `insufficient_games=4<min=20`. `min_matchup_games_for_flags=4` makes every
   5-game matchup cell (or 1-game cell at n=4) a hard polarization trigger;
   `matchup_ceiling_flag=0.70` also flags the dominant Commerce deck as
   polarized for beating opponents; `first_player_min_games=20` flags 60-90%
   rates on 20 games. Proposed (unchanged): gate rate-based degeneracy flags by
   minimum games/events (e.g., >=20 games and >=2 events or CI exclusion), raise
   matchup flag minimum toward 20-24 or require CI/two-bank, keep engine/
   integrity errors ungated. These are the same Proposed items as the
   certification baseline §7.
3. **Static-risk false positives remain format-blind.** Every
   `solo_starter` deck triggers `single_card_stack` + `hyper_consistency` and
   every Standard preset triggers `tier_3_heavy`; they carry no deck-specific
   information in current formats (Proposed: format-aware or informational).
4. **Audit candidate ordering/budget truncation biases coverage.** A4 generated
   36 candidates but evaluated 16 in source-name order: 10 presets + 6
   Commerce/Government archetypes and **zero sample decks**; A3 is exhaustive
   only because 20 configs equal budget. Proposed: stratify/round-robin across
   faction/source (and evaluate at least the curated sample decks), or report a
   coverage gate so a bounded audit cannot be described as covering "the
   field."
5. **Starter report omits evaluator fields and duplicates candidate list.**
   `_normalize_starter_result` keeps only games/wins/losses/errors/unfinished/
   `empty_deck_losses`/matchup floor-ceiling/first-player/avg turns; it drops
   `max_turns`, `deck_out_games` (including opponent deck-outs), `end_reasons`
   and `turns`, and the report also includes both `candidates` and
   `candidate_list` (duplicated deck defs). The single candidate deck-out count
   for S1 is therefore candidate-side only; total deck-outs/end reasons are not
   visible in the starter report without rerunning/expanding the evaluator
   mapping. Proposed: pass those fields through and drop/rock the duplicate
   list.
6. **`solo` remains synthetic in-memory** (`DS-U3` unresolved) and no
   coalition/team/FFA deck-space audits exist yet.
7. **Concurrency note:** under 3-way concurrent Godot load (plus other Godot
   processes on the host), two launches failed with engine exit codes
   `3228369023`/`4294967295`; sequential reruns succeeded. Keep heavy balance
   runs sequential or capped at ~2 Godot processes per machine until a resource
   limit is understood; no determinism difference was observed in completed
   reruns.

---

## 7. Top balance issues and prioritized recommendations for the rebalancing pass (Proposed)

Ordered by evidence strength and impact; none alters content now:

**Priority 1 — confirm and address Standard Commerce dominance.**

- Commerce Standard preset is 35/40 = 87.5% [73.9, 94.5] pooled across seeds
  20261227 and 20270101, flagged dominance in both seeds, beating Government
  10/10, Underworld 10/10, Industry 9/10, Military 6/10 (matchup cell n=10,
  pooled). Certification baseline pooled also 35/40, so I-60 did not change
  the aggregate. S1 noninteractive share fell from 0.56 to 0.26 and deck-outs
  fell to 0, but S2 noninteractive share is 0.50 (at the >0.50 strict flag
  boundary) and average turns 16.1-16.7.
- Confirm on holdout seed 20270201, a second bot policy, and larger
  games-per-opponent (e.g., 10-20 per matchup, n>=100/deck); inspect events
  for the noninteractive wins. Then tune the Commerce Standard engine
  (Brokerage/Debt, card draw, drain/removal) without re-creating the starter
  deck-out/stall cluster; consider whether the `com_doctrine_1`/standard shell
  versus starter shell needs different levers.

**Priority 2 — resolve the cross-format Military conflict.**

- In `solo_starter` the Military package is still the strongest: pooled
  91/128 = **71.1%** [62.7, 78.2] (S1 70.3%, S2 71.9%; all 4 L/D variants
  21-24/32 = 65.6-75.0%, rejected in both seeds; preset 24/32 = 75.0%), only
  improved from baseline 79.7%. In Standard presets Military is now the
  weakest: 12/40 = 30.0% [18.1, 45.4] pooled (S1 4/20 = 20%, S2 8/20 = 40%),
  down from baseline 17/40 = 42.5%, with 1/10 vs Commerce. Standard S2 shows
  severe first-player dependence in Military games (18/20 = 90% first-player
  wins; pooled 75% [59.8, 85.8]).
- Do not simply revert I-60 nerfs; test separate adjustments to tier_1
  bodies/tokens (`mil_card_01/02/03/05`, Combined Arms) versus tier_2/3
  Standard tools on paired seeds. Re-run a full 20-candidate starter round
  robin (not only fixed-preset panel) and a Standard n>=20 deck-by-deck
  matchup sample.

**Priority 3 — starter package still not certifiable; fix the two weakest
factions/doctrine.**

- Two-seed starter pooled: Commerce 52/128 = 40.6% [32.5, 49.3] (preset
  10/32 = 31.2%, rejected both seeds; variants pooled 31.2-46.9%), Government
  33/128 = 25.8% [19.0, 34.0] (CI upper 34 <40) with `gov_doctrine_2`
  (Civil Defense) **3/64 = 4.7%** (0/32 S1, 3/32 S2; 2/32 and 1/32 across
  leaders) and 0/8 in Q1+Q2 quick 1v1 doctrine matrix; Underworld preset 50%
  recommended both seeds; only Industry `ind_leader_2/doctrine_1` and
  Underworld Crime Lord doctrine_1 are recommended on both seeds; Military
  and (S1) Commerce have no recommended candidate.
- Investigate Civil Defense (`gov_doctrine_2`) and the Commerce tier_1 clock;
  re-run starter certification with holdout 20270201 and a full candidate
  round-robin at >=40-64 games/candidate before changing starter presets.
  Keep the I-60 Open Ledger/Venture Capital changes (deck-out regression fixed:
  3/640 candidate deck-outs vs 12 baseline, 0/32 Government/Military
  deck-outs) unless larger runs contradict.

**Priority 4 — Standard matchup polarization / Underworld.**

- Underworld is 8/40 = 20% [10.5, 34.8] pooled (baseline 5/40 = 12.5%), only
  positive vs Military 6/10; Industry is 0/10 vs Commerce but 9/10 vs
  Underworld; Government is 8/10 vs Underworld but 2/10 vs Commerce. Confirm
  with larger cell n (current per-seed cells n=5 trigger polarization
  automatically); if replicated, break the Commerce apex matchups and give
  Underworld/Government real interaction/clock rather than only tuning
  numbers.

**Priority 5 — first-player and pacing.**

- Standard preset candidate-game first-player win rate is 119/200 = 59.5%
  [52.6, 66.1], with Government 27/40 = 67.5% [52.0, 79.9] and Military
  30/40 = 75.0% [59.8, 85.8] (both seeds >60% for Government; Military 60%
  watch then 90% flag). Starter candidate-game first-player is pooled 345/640
  = 53.9% but splits 45.9% (S1) vs 61.9% (S2) on identical decks; starter 1v1
  quick pooled is 22/50 = 44.0% [31, 58] (Q1 36%, Q2 52%); 2v2/3v3/ffa3 small
  n (20-60%) need larger samples. Run a dedicated first-player test on Standard
  and team/FFA formats at n>=200 decided and a second bot before considering
  any rule compensation (ER-U2).
- Pacing: quick 1v1 mean 17.6/17.1 turns (target 8-14, within 8-20 flag band),
  max 35 in the Government mirror; Standard Government 16.3/17.0 turns,
  Commerce 16.1/16.7; all 150 quick games + 200 Standard audit games ended by
  life loss with 0 deck-outs. Government Shield-stall (mirror 35 turns remains
  the outlier) is still unresolved per I-60; keep an eye on 3v3 player-turn
  length (37.3, p90 48, max 59).

**Priority 6 — measure the showcase cards and the rest of the pool.**

- 6 showcase cards are in no preset deck and were simulated by none of
  Q1/Q2/A1/A2; Q1/A3 use only 25 tier_1 cards. Scenario probe passes 56
  cards/100 abilities/24 ops, but no win-rate/play-rate evidence exists for
  the showcase mechanics (except limited A4 solo archetypes). Add showcase
  cards to Standard/coalition presets or a targeted showcase audit (ind. 11,
  mil. 11, com. 11, gov. 11/12, und. 11) and run Standard/team/FFA samples so
  the new mechanics have balance evidence, not only coverage.
- Add a larger FFA sample: Industry is 0/21 seat-games across ffa3-6
  (small n; no flags possible at 4-6 games/faction), and ffa3 first seat 7/10
  flagged; treat as screen leads only.

**Priority 7 — utility/threshold policy (Proposed; separate from tuning).**

- Fix ITT opening-hand draw counting + all-card invariant test; gate rate-based
  degeneracy and polarization flags by min games/CI/two banks; make static
  risks format-aware; stratify audit candidate selection by source/faction;
  pass through evaluator deck-out/max-turn/end-reason fields in starter
  reports; adopt holdout/multi-bot confirmation before any hard verdict.
  Record these with designer decisions U-18/U-B*/DS-U*/ER-U* as applicable.

---

## 8. Limitations and what remains incomplete

- **Single bot, deterministic policy.** All numbers are `HeuristicBot`
  `heuristic/v2` relative; no RandomBot sanity, alternative heuristic, or human
  playtest. No holdout seed 20270201 or multi-bot confirmation was run; no flag
  is `holdout_confirmed`.
- **Sample sizes.** Quick format samples are 5-25 games; starter candidates
  16 games/seed (CI ~+/-20-35 pts at p~0.5); Standard audit 20 games/deck/seed
  (40 pooled) with 5-game matchup cells; solo audits 4 games/deck. Treat all
  flags as screens; single-seed flags on cards/leaders/doctrines (n=4-10) are
  noise-level.
- **Coverage.** Balance report quick uses `solo_starter` decks only;
  Standard presets cover 50/56 cards (no showcase cards); A4 covered 16/36
  candidates and 0 sample decks; no Standard ordered-coalition, team/FFA deck
  search, solo progression ladder, or meta-equilibrium analysis. `solo` format
  is synthetic in-memory (DS-U3 unresolved).
- **Content/tuning status.** I-56 colored pips, I-60 tuning values, I-51..I-55
  showcase mechanics, and the `solo_starter` format/starters remain
  Proposed/provisional as recorded in `DECISIONS.md`; this report adds no
  design decisions and changes no thresholds or content.
- **Artifacts.** JSON/JSONL/Markdown outputs live only in the temp run dir
  listed in §1 (not committed). This report is the only committed artifact.

---

## 9. Reproduction appendix

Artifacts and exact runs are listed in §1. Minimal commands for the primary
results:

```powershell
cd C:\Users\Andrew\AppData\Local\Temp\opencode\ic_balance_check
$env:GODOT_BIN = "C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe"
$PY = "C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe"
$OUT = "C:\Users\Andrew\AppData\Local\Temp\opencode\balance_check_runs"

# General balance report (all 7 formats) + 1v1 replication seed
& $PY tools/balance_report.py --profile quick --seed 20261227 --out-dir "$OUT\quick_seed20261227"
& $PY tools/balance_report.py --profile quick --seed 20270101 --formats 1v1 --out-dir "$OUT\quick_1v1_seed20270101"

# Starter certification (all 20 solo_starter candidates)
& $PY tools/deck_space.py starter --format solo_starter --evaluate simulation --max-evaluations 20 --games-per-opponent 4 --seed 20261227 --out "$OUT\starter_n4_seed20261227.json" --markdown "$OUT\starter_n4_seed20261227.md"
& $PY tools/deck_space.py starter --format solo_starter --evaluate simulation --max-evaluations 20 --games-per-opponent 4 --seed 20270101 --out "$OUT\starter_n4_seed20270101.json" --markdown "$OUT\starter_n4_seed20270101.md"

# Standard preset unfair/degenerate audit (both seeds)
& $PY tools/deck_space.py audit --format standard --evaluator simulation --sources preset --budget-evaluations 5 --restarts 0 --generations 0 --games-per-opponent 5 --seed 20261227 --out "$OUT\audit_standard_presets_n20_seed20261227.json" --markdown "$OUT\audit_standard_presets_n20_seed20261227.md"
& $PY tools/deck_space.py audit --format standard --evaluator simulation --sources preset --budget-evaluations 5 --restarts 0 --generations 0 --games-per-opponent 5 --seed 20270101 --out "$OUT\audit_standard_presets_n20_seed20270101.json" --markdown "$OUT\audit_standard_presets_n20_seed20270101.md"

# solo_starter exhaustive audit (n=4/deck) and solo sample/archetype audit (n=4/deck)
& $PY tools/deck_space.py audit --format solo_starter --evaluator simulation --sources preset,leader_doctrine --budget-evaluations 20 --restarts 0 --generations 0 --games-per-opponent 1 --seed 20261227 --out "$OUT\audit_solo_starter_sim_seed20261227.json" --markdown "$OUT\audit_solo_starter_sim_seed20261227.md"
& $PY tools/deck_space.py audit --format solo --evaluator simulation --sources preset,archetype,sample --budget-evaluations 16 --restarts 0 --generations 0 --games-per-opponent 1 --seed 20261227 --out "$OUT\audit_solo_sample_archetype_seed20261227.json" --markdown "$OUT\audit_solo_sample_archetype_seed20261227.md"
```

Reproduce a specific flagged deck: add `--reproduce-hash <full deck hash>` and
the same `--format/--seed/--sources/--budget/--games-per-opponent` arguments
(the flag's `reproduce_command` field contains the exact one-line command).
