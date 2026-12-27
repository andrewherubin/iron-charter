# Iron Charter — Baseline Balance Certification / Audit (Gen-1)


> **Historical snapshot:** measurements below predate the I-61 rebalance pass (`DECISIONS.md` I-61), which moved pooled starter/Standard faction spreads into 40-60% bands in two-seed heuristic probes. See `docs/CARD_SYSTEM.md` §6/§7 for current provisional tuning notes; this report remains the pre-I-61 audit baseline.
Status: **Baseline certification/audit snapshot — Measured facts + Proposed
recommendations.** This report does not change content, decks, formats, or
configured thresholds. It is a bounded baseline for the current Gen-1 tree, not
a balance verdict or a release certification.

Classification labels follow `DECISIONS.md` / `docs/BALANCE_FRAMEWORK.md`:

| Label | Meaning here |
| --- | --- |
| **Measured** | Directly computed from content or observed in the deterministic runs listed in §1 (commands, seeds, sample sizes, runtimes included). |
| **Proposed** | Concrete recommendation for tuning, next runs, or threshold/utility policy. Not applied; needs review (designer input where it touches content or balance policy). |
| **Observation / implementation choice** | Technical fact about the tool/content snapshot or reversible utility behavior. |

Provenance:

- Repository: `andrewherubin/iron-charter`; worktree
  `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_certify`, branch
  `feat/balance-certification-runs`, based on `main` commit `d89ee7c`.
- Tool: `tools/deck_space.py` / `src/sim/deck_space*.gd` (`deckspace.v1`),
  Godot 4.8 stable (`GODOT_BIN`), Python from
  `C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe`.
- Content hash (tool canonical content hash, §5): `336b7e984921224934bd2d90fdc677e65ee4aa551bad41a1eeced95eabbab88c`.
- Content: Gen-1 only, **56 cards** (50 original + 6 showcase cards I-51..I-55),
  10 Leaders, 10 Doctrines; colored-pip costs I-56 applied. `tools/card_cost.py
  --check` passes (56 cards / 10 Leaders / 10 Doctrines).
- Bot: `heuristic` (deterministic, `HeuristicBot`), `max_actions=2000`,
  invariants on. All simulation results are bot-policy-relative.
- Run artifacts were written under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\certify_runs` (not committed, per
  artifact policy). Reproduce with the commands in §1; `--reproduce-hash`
  reruns the audit and filters to one deck hash.

---

## 1. Runs executed (Measured)

Environment setup used for every command:

```powershell
cd C:\Users\Andrew\AppData\Local\Temp\opencode\ic_certify
$env:GODOT_BIN = "C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe"
$OUT = "C:\Users\Andrew\AppData\Local\Temp\opencode\certify_runs"
```

Main baseline runs (all output JSON/Markdown under `$OUT`; filenames match the
`Output` column):

| ID | `deck_space.py` arguments | Seed | Decks x games = simulation games | Wall time | Output |
| --- | --- | ---: | ---: | ---: | --- |
| C0 | `counts --format standard --format solo_starter --format solo --out $OUT\census.json --markdown $OUT\census.md` | n/a | static census | 2.62 s warm (14.02 s first call incl. auto-import) | `census.json/.md` |
| S1 | `starter --format solo_starter --evaluate simulation --max-evaluations 20 --games-per-opponent 4 --seed 20261227 --out $OUT\starter_n4_seed20261227.json --markdown $OUT\starter_n4_seed20261227.md` | 20261227 | 20 x 16 = 320 | 473.11 s (concurrent with 5 other Godot jobs) | `starter_n4_seed20261227.*` |
| S2 | same as S1 with `--seed 20270101` | 20270101 | 20 x 16 = 320 | 463.78 s (concurrent) | `starter_n4_seed20270101.*` |
| A1 | `audit --format solo_starter --evaluator simulation --sources preset,leader_doctrine --budget-evaluations 20 --restarts 2 --generations 2 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_solo_starter_sim.json --markdown $OUT\audit_solo_starter_sim.md` | 20261227 | 20 x 4 = 80 | 124.30 s | `audit_solo_starter_sim.*` |
| A2 | `audit --format standard --evaluator simulation --budget-evaluations 30 --restarts 2 --generations 2 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_standard_sim.json --markdown $OUT\audit_standard_sim.md` | 20261227 | 30 x 4 = 120 | 177.15 s | `audit_standard_sim.*` |
| A3 | `audit --format solo --evaluator simulation --budget-evaluations 30 --restarts 2 --generations 2 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_solo_sim.json --markdown $OUT\audit_solo_sim.md` | 20261227 | 30 x 4 = 120 | 181.18 s | `audit_solo_sim.*` |
| A4 | `audit --format solo --evaluator simulation --sources preset --factions industry --budget-evaluations 16 --restarts 2 --generations 2 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_solo_search_sim.json --markdown $OUT\audit_solo_search_sim.md` | 20261227 | 10 x 4 = 40 | 51.94 s | `audit_solo_search_sim.*` |
| A5 | `audit --format standard --evaluator simulation --sources preset,leader_doctrine --budget-evaluations 20 --restarts 2 --generations 2 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_standard_ld_sim.json --markdown $OUT\audit_standard_ld_sim.md` | 20261227 | 20 x 4 = 80 | 111.60 s | `audit_standard_ld_sim.*` |
| A6 | `audit --format solo --evaluator simulation --sources preset,leader_doctrine --budget-evaluations 20 --restarts 2 --generations 2 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_solo_ld_sim.json --markdown $OUT\audit_solo_ld_sim.md` | 20261227 | 20 x 4 = 80 | 117.85 s | `audit_solo_ld_sim.*` |
| A7 | `audit --format standard --evaluator simulation --sources preset --budget-evaluations 5 --restarts 0 --generations 0 --games-per-opponent 5 --seed 20261227 --out $OUT\audit_standard_presets_n20_seed20261227.json --markdown $OUT\audit_standard_presets_n20_seed20261227.md` | 20261227 | 5 x 20 = 100 | 118.17 s | `audit_standard_presets_n20_seed20261227.*` |
| A8 | same as A7 with `--seed 20270101` | 20270101 | 5 x 20 = 100 | 122.97 s | `audit_standard_presets_n20_seed20270101.*` |
| SY1 | `audit --format solo_starter --evaluator synthetic --sources preset,leader_doctrine --budget-evaluations 20 --restarts 2 --generations 2 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_solo_starter_synthetic.json --markdown $OUT\audit_solo_starter_synthetic.md` | 20261227 | 20 x 4 synthetic placeholder | 3.63 s | `audit_solo_starter_synthetic.*` |

Calibration run S0 (`starter` same as S1 with `--games-per-opponent 1`, seed
20261227, 20x4 = 80 games) ran in 96.13 s and is not included in the tables.

Main simulation total: **1,360 games** across S1-S2/A1-A8 (plus 80 S0 and 80
synthetic SY1 games). All simulation decks validated; **0 engine errors, 0
unfinished games, 0 draws** in every simulation run. Seeds 20261227 (configured
`calibration` seed) and 20270101 (configured `pilot` seed) were used; the
configured `holdout` seed 20270201 was **not** used, so no flag below is
holdout-confirmed.

---

## 2. Content and static deck-space census (Measured)

Card distribution in `data/generations/gen-01/cards/cards.json` (56 cards):

| Faction | tier_1 | tier_2 | tier_3 | Total |
| --- | ---: | ---: | ---: | ---: |
| industry | 5 | 4 | 2 | 11 |
| military | 5 | 3 | 3 | 11 |
| commerce | 5 | 4 | 2 | 11 |
| government | 5 | 4 | 3 | 12 |
| underworld | 5 | 4 | 2 | 11 |
| **Total** | **25** | **19** | **12** | **56** |

Showcase cards (I-51..I-55): `ind_card_11` Reclamation Works (t2
infrastructure), `mil_card_11` Withdraw and Fire (t3 directive), `com_card_11`
Probate Executor (t2 unit), `gov_card_11` Writ of Exile (t3 directive),
`gov_card_12` Continuity Bunker (t2 infrastructure), `und_card_11` Bone Broker
(t2 unit).

Exact census (`counts`, run C0; `solo` is the Proposed in-memory format,
DS-U3 unresolved):

| Format / space | Card-count vectors | Configurations (vectors x L x D) | Notes |
| --- | ---: | ---: | --- |
| `solo_starter` | **5** (1/faction) | **20** | 5 tier_1 cards x 8 copies = 40; exhaustive |
| `standard` mono | **645** | **2,580** | commerce 35, government 525, industry 35, military 15, underworld 35; x4 LxD |
| `standard` ordered coalitions (20 pairs) | **1,153,401,995,802** | **4,613,607,983,208** | e.g. industry->military 27,567,539,260 vectors; industry->government 51,303,796,688; government->* ~152-167B |
| `standard` total | **1,153,401,996,447** | **4,613,607,985,788** | mono + coalitions |
| `solo` (Proposed) | **222,170,509** | **888,682,036** | industry 24,544,025; military 20,202,035; commerce 24,544,025; government 128,336,399; underworld 24,544,025 |

Compared with the historical `dde4cc4` spike (50 cards, singleton mono spaces),
the 6 showcase cards expanded Standard mono from 20 to 2,580 configurations and
ordered coalition vectors from ~30.3B to ~1.153T; synthetic `solo` vectors per
faction grew from ~3.67M to 20.2M-128.3M. `solo_starter` is unchanged (still 20
configs) because no showcase card is `tier_1`.

Static risk notes (`DeckMetrics.static_risk`): every `solo_starter` deck
triggers `single_card_stack` (8/40 = 0.20 >= 0.18) and `hyper_consistency`
(HHI 0.20 >= 0.15); every Standard deck triggers `tier_3_heavy` because the
20/12/8 tier-quota forces exactly 8 `tier_3` cards and the threshold is >= 8.
These are structural false positives for the current formats, not deck-specific
findings (**Proposed:** make static risk format-aware or informational only).

Archetype/seed coverage notes observed in A2/A5: all five
`tier1_only`/`no_directives` archetype recipes are infeasible in Standard (tier
quotas force 8 tier_3 cards and the current factions cannot reach 8 non-Directive
tier_3 copies), `unit_heavy` (>=18 units) is infeasible for commerce, government,
industry, military; Standard `all_in` means 4 copies of one card (max-copy cap),
not a 40-card stack; deduplication dropped some `all_in` samplings that equaled
the preset. These are **observations**; archetype recipes are Proposed config and
were not edited.

---

## 3. Starter certification (S1/S2, A1)

### 3.1 Design and sample size

The `solo_starter` space is exactly 20 legal configurations (5 factions x 1
card vector x 4 Leader x Doctrine pairs). `starter --evaluate simulation
--max-evaluations 20` evaluated all 20. Each candidate played 4 games against
each of the four other-faction **preset** starter decks (candidate is always seat
0; cells use common-random-number seeds derived from opponent+game index and
balanced first-seat assignment `(oi+gi)%2`). Thus each candidate has 16 games per
seed, 32 pooled across S1+S2. 640 total games; 0 errors/draws/unfinished. Overall
first-player win rate in these games: 348/640 = **54.4%** (95% Wilson CI
[50.5%, 58.2%]). All 12 observed deck-outs were on Commerce candidates; no
non-Commerce deck-out occurred.

Recommended statuses come from `DeckStarters.score_starter_candidates`
(thresholds shown in each starter JSON: target 45-55%, release 40-60%,
first-player 45-55%, avg turns 8-16, matchup floor >= 35%, min 10 games for
band/recommendation; **Proposed**, DS-U1/DS-U5). A candidate is `rejected` only
for zero games, integrity errors, or win rate outside the 40-60% release band;
pacing, first-player, matchup floor, and target-band reasons are advisory and do
not reject. `recommended` is the top-scoring non-rejected candidate per faction
with >=10 games; `alternative` is the next eligible; other candidates remain
`alternative` or `rejected`.

### 3.2 Candidate results (pooled S1+S2, 32 games each)

Statuses: `R` = recommended, `A` = alternative, `X` = rejected; columns are
seed 20261227 / seed 20270101. `*` marks the checked-in preset. CI is the 95%
Wilson interval on pooled wins.

| Faction | Leader / Doctrine | Preset | Status S1/S2 | W/32 | Win rate | 95% CI | Avg turns | First-player W/32 | Deck-outs | Matchup floor-ceiling |
| --- | --- | :---: | :---: | ---: | ---: | --- | ---: | ---: | ---: | --- |
| government | `gov_leader_1`/`gov_doctrine_1` | * | R / R | 17 | 0.531 | [0.36, 0.69] | 16.6 | 19 | 0 | 0.12-0.88 |
| industry | `ind_leader_2`/`ind_doctrine_1` | | R / A | 17 | 0.531 | [0.36, 0.69] | 15.1 | 17 | 0 | 0.12-1.00 |
| industry | `ind_leader_1`/`ind_doctrine_1` | * | A / R | 16 | 0.500 | [0.34, 0.66] | 16.4 | 14 | 0 | 0.00-0.88 |
| underworld | `und_leader_2`/`und_doctrine_1` | * | R / R | 16 | 0.500 | [0.34, 0.66] | 15.2 | 16 | 0 | 0.00-0.88 |
| underworld | `und_leader_2`/`und_doctrine_2` | | A / A | 18 | 0.562 | [0.39, 0.72] | 15.0 | 18 | 0 | 0.00-1.00 |
| military | `mil_leader_2`/`mil_doctrine_1` | | R / X | 22 | 0.688 | [0.51, 0.82] | 13.3 | 20 | 0 | 0.38-0.88 |
| military | `mil_leader_1`/`mil_doctrine_2` | | X / X | 25 | 0.781 | [0.61, 0.89] | 15.7 | 17 | 0 | 0.25-1.00 |
| military | `mil_leader_2`/`mil_doctrine_2` | | X / X | 26 | 0.812 | [0.65, 0.91] | 13.1 | 18 | 0 | 0.38-1.00 |
| military | `mil_leader_1`/`mil_doctrine_1` | * | X / X | 29 | **0.906** | [0.76, 0.97] | 14.4 | 17 | 0 | 0.62-1.00 |
| commerce | `com_leader_1`/`com_doctrine_2` | | X / X | 26 | 0.812 | [0.65, 0.91] | **20.2** | 16 | 0 | 0.25-1.00 |
| commerce | `com_leader_2`/`com_doctrine_2` | | X / X | 26 | 0.812 | [0.65, 0.91] | **19.9** | 14 | 0 | 0.50-1.00 |
| underworld | `und_leader_1`/`und_doctrine_2` | | X / X | 12 | 0.375 | [0.23, 0.55] | 14.3 | 20 | 0 | 0.00-0.88 |
| industry | `ind_leader_2`/`ind_doctrine_2` | | X / X | 11 | 0.344 | [0.20, 0.52] | 14.8 | 17 | 0 | 0.00-0.50 |
| industry | `ind_leader_1`/`ind_doctrine_2` | | X / X | 10 | 0.312 | [0.18, 0.49] | 14.9 | 16 | 0 | 0.00-0.50 |
| government | `gov_leader_2`/`gov_doctrine_1` | | X / X | 9 | 0.281 | [0.16, 0.45] | 16.9 | 19 | 0 | 0.00-0.62 |
| underworld | `und_leader_1`/`und_doctrine_1` | | X / X | 8 | 0.250 | [0.13, 0.42] | 13.9 | 20 | 0 | 0.00-0.50 |
| commerce | `com_leader_1`/`com_doctrine_1` | * | X / X | 5 | 0.156 | [0.07, 0.32] | 14.9 | 19 | **5** | 0.00-0.25 |
| government | `gov_leader_1`/`gov_doctrine_2` | | X / X | 5 | 0.156 | [0.07, 0.32] | 15.6 | 17 | 0 | 0.00-0.38 |
| government | `gov_leader_2`/`gov_doctrine_2` | | X / X | 4 | 0.125 | [0.05, 0.28] | 15.3 | 16 | 0 | 0.00-0.38 |
| commerce | `com_leader_2`/`com_doctrine_1` | | X / X | 4 | 0.125 | [0.05, 0.28] | 15.8 | 18 | **7** | 0.00-0.25 |

Per-faction pooled over all 4 Leader/Doctrine candidates (128 games/faction,
fixed preset opponent panel; not a symmetric round robin): commerce 61/128 =
47.7% [39-56], government 35/128 = 27.3% [20-36], industry 54/128 = 42.2%
[34-51], military 102/128 = **79.7%** [72-86], underworld 54/128 = 42.2%
[34-51]. All 12 deck-outs were Commerce: 12/128 Commerce candidate-games (9.4%),
12/640 total (1.9%). They occurred only with `com_doctrine_1` (Open Ledger):
preset 5/32 (15.6%) and `com_leader_2/com_doctrine_1` 7/32 (21.9%). A1 at n=4
showed the same direction (Commerce preset 1/4 and leader_2/doctrine_1 1/4
deck-outs).

### 3.3 Preset support and recommendation summary

| Faction preset | S1 status (16g) | S2 status (16g) | Pooled W/32 (CI) | supported? |
| --- | --- | --- | --- | --- |
| Government `gov_leader_1` + `gov_doctrine_1` | recommended (8/16, 50%) | recommended (9/16, 56%) | 17/32 (53.1%, [36,69]) | **Yes (weak-positive)**: best centered preset in both seeds; all alternatives lower (pooled 28.1%, 15.6%, 12.5%). Carries advisory pacing 16.6 turns and matchup floor 0.12. |
| Underworld `und_leader_2` (Crime Lord) + `und_doctrine_1` | recommended (8/16, 50%) | recommended (8/16, 50%) | 16/32 (50.0%, [34,66]) | **Yes (weak-positive)**: recommended both seeds; Crime Lord variants pooled 16-18/32 vs Spymaster variants 8-12/32. Supports provisional I-50 SD-U4 exception in this sample, not certified. |
| Industry `ind_leader_1` + `ind_doctrine_1` | alternative (7/16, 43.8%) | recommended (9/16, 56.3%) | 16/32 (50.0%, [34,66]) | **Partially**: in release band both seeds and pooled 50%; doctrine_1 clearly better than doctrine_2 (pooled 33/64 vs 21/64); Leader swap `ind_leader_2` is statistically indistinguishable (17/32). |
| Military `mil_leader_1` + `mil_doctrine_1` | rejected (14/16, 87.5%) | rejected (15/16, 93.8%) | **29/32 (90.6%, [76,97])** | **No**: overpowered against the preset panel in both seeds; every Military Leader/Doctrine variant pooled 68.8-90.6%, all above the 60% release max. |
| Commerce `com_leader_1` + `com_doctrine_1` | rejected (2/16, 12.5%) | rejected (3/16, 18.8%) | **5/32 (15.6%, [7,32])** | **No**: weak and deck-out prone. No Commerce candidate was recommended in either seed: doctrine_1 variants pooled 12.5-15.6% with 12 deck-outs; doctrine_2 variants pooled 81.2% but 19.9-20.2 average turns and high scores only because rejection; bimodal/unsolvable with the current package. |

Other observations:

- Recommendation instability: only Government and Underworld presets were
  recommended on both seeds. Industry flipped between `ind_leader_2/doctrine_1`
  (S1 recommended, S2 alternative) and the preset `ind_leader_1/doctrine_1`
  (S1 alternative, S2 recommended) at 17/32 vs 16/32 - well within seed noise.
  Military had a recommendation on S1 (`mil_leader_2/doctrine_1`, 50%) but none
  on S2 (all four variants >60%). Commerce had none on either seed.
- Matchup floor: every non-Military candidate had pooled matchup floor <= 0.25
  (most 0.00); no candidate except the Military preset cleared the 35% floor.
  The preset panel is strongly polarized (Military preset beat Commerce,
  Government and Underworld 8/8 each and Industry 5/8; Underworld lost 0/8 to
  Military; Government beat Commerce 7/8). This is a fixed-gauntlet vs
  preset-panel scan, not a candidate round robin, so a 50% candidate score can
  coexist with an unbalanced faction ecosystem.
- `recommended` does not mean clean: recommended candidates still carry
  advisory reasons (`pacing_outside_band`, `matchup_floor_low`,
  `first_player_outside_band`, `win_rate_outside_target`); status rejects only
  integrity or release win band. Example: Government preset recommended both
  seeds while flagged pacing 16.6 and floor 0.12.
- Why candidates were rejected: all 14/15 rejected candidates in S1/S2 were
  rejected for `outside_release_band` (win rate <40% or >60%); none for
  integrity (0 errors/draws/unfinished). Pacing/first-player/matchup reasons
  are explanatory only. See §6 for the fixed reason-suppression bug: the
  archived S1/S2 JSON lacks `pacing_outside_band` on candidates rejected by the
  release band (e.g. Commerce doctrine_2 at 20.2 turns); fixing it does not
  change any win rate, status, or recommendation.

**Proposed starter recommendations (not applied):**

1. Do **not** certify the current starter package. Keep all five presets
   provisional (I-50). Government and Underworld presets have weak-positive
   support; Industry is neutral/supported within noise; Military and Commerce
   need redesign/tuning.
2. Investigate/tune the Military tier_1 package down (token/Formation cards:
   Counterattack, Combined Arms, Formation) - it dominates the preset panel on
   both seeds and all Leader/Doctrine variants.
3. Commerce needs a real decision, not a swap: `com_doctrine_1` (Open Ledger)
   is weak and causes deck-outs (5/32 preset, 7/32 with leader_2, 12/128
   Commerce candidate-games = 9.4%); `com_doctrine_2` (Venture Capital)
   jumps to 81.2% wins but ~20-turn games. Candidate package likely requires
   tuning Open Ledger/Brokerage draw and Venture Capital grind, or a tier_1
   content change; document as designer review item.
4. Change starter selection/evaluation before using it for certification:
   evaluate candidates in a full candidate round-robin (or co-evolving panel)
   with joint faction balance, not only against fixed preset opponents; do not
   mark a candidate `recommended` while it carries hard pacing/floor
   diagnostics without an explicit reason/warning; fix seed-bank replication
   (holdout 20270201) and increase games/candidate (>=40-64) so 95% CIs are
   useful. Current 16 games/candidate gives ±~17 points at p=0.5.

---

## 4. Unfair / degenerate deck audit (A1-A8, SY1)

### 4.1 Audit result summary

All simulation audits completed with 0 errors/unfinished/draws. Status counts
are labels attached by `DeckMetrics.classify_deck`; `WATCH` includes
`insufficient_games=4<min=20` for every n=4 deck. `UNFAIR_FLAG` dominance can
only fire when `games >= min_games_for_stat_flags` (20), so **n=4 runs cannot
produce dominance UNFAIR_FLAG**; their absence is not evidence of fairness.

| Run | Format | Sources / budget | Decks (games) | Overall status | Status counts (OK/WATCH/UNFAIR/DEGEN) | Coverage cards/leaders/doctrines | Traces | Time |
| --- | --- | --- | ---: | --- | --- | --- | ---: | ---: |
| A1 | solo_starter | preset,leader_doctrine; budget 20; exhaustive 20/20 configs | 20 (80) | DEGENERATE_FLAG | 0/16/0/4 | 25/56 cards, 10/10 L, 10/10 D (tier_1 only) | 0 | 124.3 s |
| A2 | standard | defaults (preset,all_in,extremes,archetype,sample); budget 30 | 30 (120) | DEGENERATE_FLAG | 0/20/0/10 | 54/56, 5/10 L, 5/10 D | 0 | 177.2 s |
| A3 | solo | defaults; budget 30 | 30 (120) | DEGENERATE_FLAG | 0/29/0/1 | 53/56, 6/10 L, 5/10 D | 0 | 181.2 s |
| A4 | solo (industry only) | preset; budget 16 | 10 (40) | WATCH | 0/10/0/0 | 11/56, 1/10 L, 1/10 D | 8 | 51.9 s |
| A5 | standard | preset,leader_doctrine; budget 20 (all 20 standard LxD configs on preset shells) | 20 (80) | DEGENERATE_FLAG | 0/16/0/4 | 50/56, 10/10 L, 10/10 D | 0 | 111.6 s |
| A6 | solo | preset,leader_doctrine; budget 20 of 25 unique candidates | 20 (80) | DEGENERATE_FLAG | 0/18/0/2 | 50/56, 10/10 L, 9/10 D | 0 | 117.9 s |
| A7 | standard | preset only; budget 5; games_per_opponent 5 | 5 (100) | DEGENERATE_FLAG | 0/0/4/1 | 50/56, 5/10 L, 5/10 D | 0 | 118.2 s |
| A8 | standard | preset only; budget 5; games_per_opponent 5 | 5 (100) | UNFAIR_FLAG | 0/0/5/0 | 50/56, 5/10 L, 5/10 D | 0 | 123.0 s |
| SY1 | solo_starter | synthetic evaluator, preset+leader_doctrine, budget 20 | 20 (80 synthetic) | DEGENERATE_FLAG | 0/15/0/5 | 25/56, 10/10 L, 10/10 D | 0 | 3.6 s |

Status of the baseline in one line: **no simulation run produced a clean `OK`
deck; at n=4 all flags are watch/insufficient-games plus small-n degeneracy
flags; at n=20 (A7/A8) every Standard preset gets a hard polarization flag and
Commerce shows a replicated dominance/degeneracy signal.** None is
holdout-confirmed or multi-bot confirmed yet.

### 4.2 Key findings

1. **Standard Commerce preset is the strongest unfair/degenerate candidate
   (A7/A8).** Across 20 games per deck (4 opponents x5 games) on two independent
   seeds, Commerce preset (`com_leader_1/com_doctrine_1`,
   `data/decks/commerce_standard.json`) won **18/20 = 90.0%** (95% CI [70.0,
   97.2]) on seed 20261227 and **17/20 = 85.0%** (CI [64.0, 94.8]) on seed
   20270101; pooled 35/40 = 87.5% [73.9, 94.5] against the other four Standard
   presets. Both seeds meet the configured dominance rule
   (`field_lower_ci > 0.60`: 0.699 and 0.640). Seed 20261227 is
   `DEGENERATE_FLAG` (reasons: noninteractive win share 0.56, dominance lower
   CI 0.699, matchup ceiling 1.000, avg turns 16.2, deck-out 1/20 = 5% watch,
   first-player rate 0.60 watch); seed 20270101 is `UNFAIR_FLAG` (dominance
   lower CI 0.640, matchup ceiling 1.0, long-game share 1/20 = 5%, deck-out
   1/20 = 5%). Commerce dealt 0 unit damage and its opponent never attacked or
   blocked in **10/18 (56%)** and **8/17 (47%)** of its wins. Deck-outs were
   `empty_deck_draw` (5% in each seed). **Proposed:** treat this as a screen
   finding requiring higher-n holdout confirmation, multi-bot check, and
   designer review; do not hotfix content from these 40 games.
2. **Other Standard presets are matchup-polarized, not balanced (A7/A8).**
   Field records over the two 20-game seeds: Industry 11/20 and 10/20 (pooled
   21/40 = 52.5% [37.5, 67.1]); Military 9/20 and 8/20 (17/40 = 42.5%
   [28.5, 57.8]); Government 11/20 and 7/20 (18/40 = 45.0% [30.7, 60.2]);
   Underworld 4/20 and 1/20 (5/40 = 12.5% [5.5, 26.1]). Every non-Commerce
   preset received `UNFAIR_FLAG` for polarization (`matchup_floor < 0.30` and
   `matchup_ceiling > 0.70`); e.g. Underworld was 1/20 and 4/20 overall with
   matchup floors 0.00 both seeds. However, each matchup has only 5 games
   (`min_matchup_games_for_flags = 4`), so 0/5 or 5/5 trips the flag
   deterministically; first-player flags also fired at 65-70% on 20 games
   (seed 20270101 Government 0.65, Military 0.70). **Proposed:** raise
   `min_matchup_games_for_flags` (e.g. >=20-24) or require CI-based exclusion
   before hard polarization/first-player flags; treat these as screen
   diagnostics at n=20.
3. **Commerce dominates the Standard/Solo exploit-style screens at n=4 too
   (A2/A5/A6).** In A5 (all 20 Standard preset Leader x Doctrine combos), all
   four Commerce variants won **4/4** (CI [51,100]) and were
   `DEGENERATE_FLAG` via `noninteractive_win_share = 0.75` (12/16 Commerce wins
   non-interactive), while other factions pooled: Industry 10/16, Military
   9/16, Government 4/16, Underworld 5/16. In A6 (solo format, standard shell)
   Commerce variants were 4/4 with `com_doctrine_2` variants flagged for
   stall/noninteraction (avg 19.0 and 18.2 turns); Commerce preset 4/4 at 16.2
   turns; starter-shell Commerce preset 0/4. In A2 the first 30 budget
   candidates were almost entirely commerce/government commerce decks and 10
   Commerce decks were `DEGENERATE_FLAG` via noninteractive win share 0.75-1.0.
   **Interpretation:** consistent direction across Standard and Solo Standard
   shell; the noninteractive telemetry test is simple (opponent 0 attacks/0
   blocks and candidate 0 unit damage) and should be inspected with events
   before concluding "solitaire", because the heuristic bot may decline
   attacks or opponents may be unable to interact. **Proposed:** targeted
   higher-n Commerce audit + replay inspection; do not tune from n=4.
4. **Starter Commerce bimodality recurs in A1.** `solo_starter` n=4 audit
   produced 4 DEGENERATE_FLAGs, all Commerce: `com_leader_2/com_doctrine_2`
   and `com_leader_1/com_doctrine_2` won 4/4 with avg turns 21.5 / 21.2
   (`stall_avg_turns > 20`, long-game share 0.25); `com_leader_1/com_doctrine_1`
   and `com_leader_2/com_doctrine_1` were 0/4 with 1/4 deck-out each
   (`deck_out_share = 0.25 > 0.05`). This is the same pattern seen at 32 pooled
   games in §3 and matches the historical Venture Capital degenerate warning
   (`docs/starter-deck-balance-analysis.md` §3.3) under a different content/bot
   snapshot.
5. **Small-n degeneracy flags are systematically over-triggered.** At n=4,
   one deck-out (25%), one draw (25%), one 21-turn game or one noninteractive
   win trips hard `DEGENERATE_FLAG` because `stall`, `deck_out_share`,
   `draw_rate`, and `noninteractive` are not gated by
   `min_games_for_stat_flags` (only dominance/matchup/first-player are). SY1
   shows the synthetic placeholder's 1/23 draw chance producing 5 degenerate
   flags in 20 decks. **Proposed:** gate rate-based degeneracy flags by
   minimum games/events (e.g. >=20 games and >=2 events, or CI exclusion), and
   mark n<20 as WATCH/insufficient rather than hard DEGENERATE; keep hard
   engine-error/unfinished flags ungated. No threshold was changed here.
6. **No deck-out/card-engine degeneracy appeared outside Commerce in the
   simulation samples.** A2/A3/A5/A6/A7/A8 had 0 empty-deck losses except
   Commerce deck-outs in A3 (1/4, list below) and A7/A8 (1/20 each seed);
   A1 had Commerce deck-outs (2/4 flagged decks' games). This is consistent
   with Commerce draw/Brokerage engines being the main deck-out risk in the
   current pool.
7. **Coverage/sampling is budget-biased and shallow in default audits.** A2
   evaluated 5 presets + 25 `all_in` decks; total evaluated per faction was
   commerce 10, government 13, industry 5, military 1, underworld 1 (i.e.
   all_in only: commerce 9, government 12, industry 4, military 0, underworld
   0). A3 evaluated 10 presets + 20 `all_in`; total per faction was commerce 13,
   government 11, industry 2, military 2, underworld 2 (all_in only: commerce
   11, government 9, other three 0). Reason:
   seed candidates are sorted by source priority then `deck_id`
   (`faction__source__hash`) and the budget truncates the list; the larger
   `all_in`/archetype sets consume the budget before mutation search starts
   (A2/A3 traces = 0), and alphabetical faction prefixes bias toward Commerce/
   Government. A5 covered all 20 configs by coincidence (generated = 20 =
   budget); A6 generated 25 but evaluated 20, dropping Industry/Military/
   Underworld variants. A4 (`--sources preset --factions industry --budget 16`)
   did exercise search: 2 presets + 8 mutation traces = 10 decks, 40 games, all
   `WATCH` insufficient_games, best win rate 2/4 (50%; standard preset), no
   mutation above 50%; coverage 11/56 cards, 1/10 Leaders, 1/10 Doctrines.
   **Proposed:** allocate audit budget round-robin/stratified across
   faction/source (or rank/cover-select) instead of truncating sorted
   `deck_id`; require coverage gates before claiming an audit ran over "the
   field"; keep mutation search as a separate stage after a balanced seed
   panel.
8. **Standard `all_in`/archetype template caveats.** In Standard max 4 copies
   means `all_in` = 4 copies of one card (sample size 46 unique of 55 attempts
   after preset dedup), not a 40-card stack; `tier1_only`/`no_directives`/
   `unit_heavy` recipes are infeasible in Standard and were skipped (17 skip
   notes in A2). In `solo` (in-memory format), `all_in` can reach 8 copies of
   tier_1 cards and was feasible for all cards; 56 `all_in` + 10 presets + 20
   archetype + 16 extremes + 5 samples generated 107 candidates but only 30
   evaluated.
9. **Synthetic smoke is not evidence.** SY1's 20 decks were all WATCH or
   DEGENERATE_FLAG purely from the placeholder evaluator's pseudo-random draws
   at 4 games; it only proves CLI/report determinism and flag plumbing.

### 4.3 Notable decks, hashes, decklists, and reproduction

Reproduce any flagged row with its audit command from §1 plus
`--reproduce-hash <full hash>` (the report's `reproduce_command` field is the
exact one-line command; it assumes default bot/heuristic and default
thresholds, which these runs used). Full deck definitions are retained in the
run JSON `deck_def.cards`; representative decklists are shown below.

| Run | Deck (source / recipe) | Full deck hash | W/G | Notes |
| --- | --- | --- | ---: | --- |
| A7/A8 | commerce preset `com_leader_1/com_doctrine_1` (`data/decks/commerce_standard.json`: 4x `com_card_01`..`com_card_10`) | `fb3481586822350aa46a0ea1cad668e0d86ce67c95f61de14e41e521ce36d2eb` | 18/20, 17/20 | Dominance lower CI >0.60 both seeds; noninteractive 0.56/0.47; 1 deck-out each; seed1 DEGENERATE, seed2 UNFAIR. |
| A2 | `commerce__all_in__05f897ff` (`all_in:com_card_11`, com_leader_1/doctrine_1) | `05f897ffa1300d07e98ed28a23688ad4d78987de86ff601f055985d39435c77c` | 4/4 | Noninteractive 0.75, n=4; tier3_heavy. |
| A2 | `commerce__all_in__1d47b29d` (`all_in:com_card_09`) | `1d47b29d09accea4a4eea01a6c6e8f44a34d6028ec3ee2099ed9d857fdc28b2f` | 4/4 | Noninteractive 0.75, n=4. |
| A2 | `commerce__all_in__220bc0a7` (`all_in:com_card_03`) | `220bc0a728625ee45227bd5538d22264692e4b0ad519a38501fe69b2541ab509` | 4/4 | Noninteractive 0.75, n=4. |
| A2 | `commerce__all_in__6674a9ff` (`all_in:com_card_02`) | `6674a9ffc72b6d2e95530c61a6a1dbaadb6d169fdb5d320de0033e1ffcf94cbc` | 4/4 | Noninteractive 0.75, n=4. |
| A3 | `commerce__all_in__60fc27c3` (`all_in:com_card_02`; cards: 7x01, 8x02, 3x03, 8x04, 3x05, 1x06, 3x07, 4x08, 2x09, 1x10; com_leader_1/doctrine_1) | `60fc27c3e39f973858b243cf96b27cdea6a9ad129dba46e99a57489822bd246e` | 3/4 | 1 deck-out (`empty_deck_losses=1`); noninteractive 0.67; solo n=4. |
| A3 | `commerce__preset__2b73d5e4` (solo format standard shell, com_leader_1/doctrine_1) | `2b73d5e4cbc3f4caa710594155cbae44498c45aa2fb7fa5aa04c9ae78b209d65` | 4/4 | 16.2 turns; long-ish n=4; also appears in A6. |
| A1 | `commerce__preset__85cf70aa` (solo_starter preset, 8x each `com_card_01..05`) | `85cf70aa58dc1c27e387ab1da84e4fc3b0d0c5b8e6657d676aa0a5cc319ff727` | 0/4 | 1 deck-out; DEGENERATE deckout (n=4). |
| A1 | `commerce__leader_doctrine__2ca3c437` (`com_leader_2/com_doctrine_2`, same 8x5 list) | `2ca3c4378825780825c53153abb46f6799734df1a278368e17ceff52dd206d3c` | 4/4 | Stall avg 21.5 turns; DEGENERATE stall (n=4). |
| A1 | `commerce__leader_doctrine__841854c4` (`com_leader_1/com_doctrine_2`) | `841854c451deb3ad29637959aaaf7efc4767cb2a3c3006fefed7402f1baa3b45` | 4/4 | Avg 21.2; 25% >25-turn games. |
| A5 | commerce standard LxD variants (4 decks) | `fb348158...` (leader1/doctrine1), `669b14163cae89f72ea49c5c83c80e4b02d9df73dbdebca13de99b03986a0fad` (l1/d2), `275ac3d8fffc40e8f9f6c95cf9049a4b248d1237d68c4c848084d21ba38eb2f6` (l2/d1), `1dffa36e6cae67b5e4874018b46fc73131fd47972d7aa3641adcef6e9a16acd9` (l2/d2) | 4/4 each | All noninteractive 0.75; two 13.5-turn, two 14.0-turn; standard preset shell. |
| A6 | `commerce__leader_doctrine__7e334d79` (solo, standard shell, l1/d2) | `7e334d794629f3d6078e71e102097cd001a582c3a2b846ca80546012abfd2a8e` | 4/4 | Avg 19.0; long share 0.25; noninteractive 0.75; DEGENERATE. |
| A6 | `commerce__leader_doctrine__a91f5517` (solo, standard shell, l2/d2) | `a91f5517f51e48250fa14674f3fa118d3558460faf8371d2e238456508c522e0` | 4/4 | Avg 18.2; noninteractive 0.75; DEGENERATE. |
| A4 | top deck `industry__preset__2ffc4199` (industry standard preset, solo format) | `2ffc4199fac066d7d13d70b2da3ba50ddbed2bdca622455f6dbab4b6585974aa` | 2/4 | 50%; 11.5 turns; 8 mutation traces all <= 2/4. |

Decklist notes: all `solo_starter` candidate lists are the unique legal 8x5
(`com_card_01`..`05` for commerce; `mil_card_01`..`05` for military; etc.);
the `solo`/`standard` preset shells use the checked-in `data/decks/*`. Full
JSON deck definitions for every evaluated deck (including the 25 evaluated
Standard `all_in` decks, 46 generated, and the 107 generated solo candidates
of which 30 were evaluated) are in the temp run artifacts; they were
deliberately not committed.

---

## 5. Utility / report schema observations and code fixes

These are utility bugs found during the baseline and fixed in the worktree
branch (with deterministic tests); no content, deck, format, or threshold config
was edited.

| # | Bug found | Fix | Test added |
| --- | --- | --- | --- |
| 1 | `DeckEvaluator.evaluate_simulation` hardcoded `empty_deck_losses = 0` (and did not expose deck-out/end reasons), so simulation could never detect deck-out degeneracy even though `BatchRunner` reports `seat_end_reasons`/`deck_out`/`end_reason`. | Derive candidate `empty_deck_losses` from seat 0 `empty_deck`/`empty_deck_draw` eliminations; expose `deck_out_games` and `end_reasons`; pass them through `DeckMetrics.normalize_metrics`, audit `evaluation_meta`, and flag `evidence`. | `deck_search_test.gd::test_simulation_evaluator_bounded_deterministic_smoke` (mapping + fields), audit metrics/eval-meta assertions; fixes surfaced A1/A3/A7/A8 deck-outs. |
| 2 | Starter scoring `_normalize_starter_result` only read `first_player_win_rate` or a `first_player` dict; `DeckEvaluator` returns `first_player_games`/`first_player_wins`, so `first_player_rate` was always `null` for direct simulation starter runs (no first-player reason/score effect). | Read `first_player_games`/`first_player_wins` (with existing forms preserved). | `deck_space_test.gd::test_starter_scoring_reads_evaluator_first_player_fields`. |
| 3 | `DeckMetrics.classify_deck` never used configured `matchup_ceiling_flag` (only watch at 0.65); a deck with floor >=0.35 and ceiling 1.0 could avoid `UNFAIR_FLAG`. | Enforce `matchup_ceiling_flag` symmetric with floor flag; watch only when between watch and flag. | `deck_search_test.gd::test_fairness_classification_thresholds_and_labels` (ceiling flag + watch cases). |
| 4 | `DeckSearch.run_audit` computed `exhaustive_space` as `total_configurations <= budget`, reporting `true` even when e.g. only 5/20 `solo_starter` configs were evaluated. | Report exhaustive only when census is enabled, total >0, and `evaluations_completed >= total_configurations`. | `deck_search_test.gd::test_audit_exhaustive_space_flag_and_leader_doctrine_override` (5/20 false, 20/20 true, capped false). |
| 5 | `tools/deck_space.gd` arg parser overwrote repeated `--format`; `counts --format standard --format solo_starter --format solo` silently returned only the last format (Python wrapper's repeatable option did not work). | Accumulate repeated `format` args into an array (existing `_csv` path). | `tools/tests/test_deck_space.py` CLI smoke now runs counts with `solo_starter` + `standard` and asserts both exact censuses and Markdown sections. |
| 6 | `DeckSearch.run_audit` gated `include_leader_doctrine_variants` on the config default being true, so the option could not enable it when config default was false. | `options.get(..., search_defaults.get(...))` with a proper boolean override. | Same `test_audit_exhaustive_space_flag_and_leader_doctrine_override` (source override reaches 20/20). |
| 7 | `DeckStarters.score_starter_candidates` used `elif` for `pacing_outside_band` after the `outside_release_band` branch, suppressing pacing reasons on any candidate rejected for win rate (e.g. Commerce doctrine_2 at 20.2 turns showed no pacing reason). | Independent `if` for pacing reasons. | `deck_space_test.gd::test_starter_candidates_generation_ranking_and_evaluation` asserts both reasons on a rejected slow candidate. |

Note on archived runs: fixes 1-6 were in the worktree before the main baseline
runs (except S0/S1/S2/A1/A2/A3/A4 were launched before fix 7 and before the
`end_reasons`/`deck_out_games` fields were added to the audit outputs). Fix 7
only adds advisory reason strings; recomputing S1/S2 adds
`pacing_outside_band` to rejected slow candidates but leaves all wins/statuses/
recommendations unchanged. Running the commands in §1 again on the committed
branch reproduces all quantitative results and includes those diagnostic fields.

Other schema/tool observations (not fixed; low priority): starter JSON includes
both `candidates` and full `candidate_list` (duplicated deck defs/features,
making reports large); `reproduce_command` omits non-default `--bot`/
`--max-actions`/`--thresholds` (all baseline runs used defaults); `--reproduce-hash`
reruns the whole audit before filtering; static-risk thresholds are
format-unaware as noted in §2; audit metrics do not include per-matchup game
counts/CI or a per-deck round-robin matrix.

---

## 6. Limitations and what remains incomplete

- **Single bot policy.** All simulation uses `HeuristicBot` (deterministic);
  results are policy-relative. No RandomBot sanity comparison, alternative
  heuristic policy, stronger bot, or human playtest was run. Bot behavior
  (e.g., declining attacks, noninteractive detection via zero opponent
  attacks/blocks and zero candidate unit damage) needs event/replay inspection
  before treating noninteractive flags as gameplay defects.
- **Small samples / wide CIs.** Audit runs use 4 games/deck (n=20 runs use 20
  games/deck); starter runs use 16 games/candidate/seed. At 4 games, one event
  is 25%; most flags are therefore either `WATCH insufficient_games` or
  hard-triggered by one game. At 20 games/deck, 95% CIs are still ~±15-20
  points and matchup cells are only 5 games.
- **Not holdout-confirmed.** Seeds 20261227 and 20270101 were used for all
  runs; configured holdout seed 20270201 was not run, and no two-bank
  pre-committed confirmation; `holdout_confirmed` is `false` on every flag.
- **Sampling bias / incomplete coverage.** Budget truncation favors
  alphabetically early factions/sources; A2/A3 evaluate mostly Commerce/
  Government and skip mutation search; A6 covers 20/25 candidates with skew;
  A4 is one faction only. No coalitions (Standard ordered coalitions are ~1.15T
  vectors and were not audited), no non-preset standard search, no team/FFA,
  no meta-equilibrium/population analysis, no duplicate `all_in`/archetype
  generation audit beyond Standard feasibility skips.
- **Thresholds are Proposed and uncalibrated.** `min_matchup_games_for_flags=4`,
  `first_player_min_games=20`, un-gated stall/deck-out/draw/noninteractive
  flags, `winner CI > 0.60` dominance on 20 games, and static-risk thresholds
  all produced noisy/flags-in-most-decks behavior in this baseline. They were
  not changed silently; see §7 proposals.
- **Content/bot/config change invalidates this baseline.** Content hash
  336b7e... is the key; any card/Leader/Doctrine/format/threshold/bot change
  requires a new baseline and should not be compared as one time series.
- **Starter selection method not sufficient for adoption.** Fixed preset panel
  + status/score does not jointly balance factions or candidate matchups; the
  current recommendation statuses are useful diagnostics only.

---

## 7. Proposed priorities for tuning and next runs

These are **Proposed**; none alters content or configuration in this change.

**Priority 1 — resolve the two starter red flags (designer/agent tuning):**

1. Military tier_1 starter package: overpowered in both seeds (preset 90.6%
   pooled; every variant >60%). Investigate token/Formation cards
   (`mil_card_05` Counterattack, `mil_card_02`/`03` Formation, `mil_doctrine_1`
   / `mil_leader_1` interactions) under the current bot; compare with paired
   standard/dedicated diagnostics before changing values.
2. Commerce tier_1 starter package: `com_doctrine_1` (Open Ledger) weak +
   deck-out (pooled 12-16% wins, 12 deck-outs with Open Ledger/Brokerage draw),
   `com_doctrine_2` (Venture Capital) 81% wins at ~20 turns. Decide whether
   to tune draw/stall or change the tier_1 Commerce/Directive package; also
   investigate Standard/Solo Commerce standard-shell dominance (A7/A8 85-90%)
   and noninteractive share.
3. Government/Underworld presets: keep provisionally; Underworld Crime Lord
   exception has weak-positive support; Government is centered but pacing/floor
   advisory; Industry is neutral within noise. Re-run after all changes.

**Priority 2 — confirm before content action:**

- Run a holdout confirmation on seed 20270201 (and a second independent bank)
  for the Standard Commerce preset at `--games-per-opponent 5` or higher
  (`games_per_opponent 5` gives 20 games/deck; 10 gives 40 games/deck), and
  repeat with a second bot policy. Inspect the noninteractive games at event
  level.
- Re-run starter selection with a full 20-candidate round-robin (not fixed
  preset panel) and at least 40-64 games/candidate/seed across two banks; add
  paired comparisons. Do not adopt starter recommendations from 16 games.

**Priority 3 — utility/audit policy improvements (Proposed):**

1. Stratify/round-robin audit candidate ordering across factions/sources and
   mutation stage instead of truncating `deck_id`-sorted seeds; report actual
   per-faction/per-source coverage and require minimum coverage for a clean
   claim.
2. Gate rate-based degeneracy flags (`stall`, `deck_out_share`, `draw_rate`,
   `noninteractive`) by `min_games_for_stat_flags` (or >=2 events + CI);
   raise `min_matchup_games_for_flags` from 4 to ~20-24 and require CI or
   holdout confirmation for `polarization`/`first_player` flags; review
   `first_player_min_games` (20 is noisy at 65-70%).
3. Make static risk checks format-aware (tier quota saturation and 8x5 starter
   stack are structural, not anomalies) and make archetype recipes report
   format feasibility separately.
4. Add targeted regression fixtures for the Commerce standard preset and
   Commerce/Military starter flags once confirmed; add seed-bank config for
   pilot/confirm/holdout and per-deck matchup CIs in audit reports.
5. Consider an audit budget that guarantees minimum per-faction/deck coverage
   (e.g. seed prioritization over source ordering) and allow `--reproduce-hash`
   to reuse a cached schedule/deck list rather than rerunning full search.

---

## 8. Reproduction appendix

All results are deterministic for the fixed content hash, code, bot, seed, and
arguments in §1. Example commands:

```powershell
cd C:\Users\Andrew\AppData\Local\Temp\opencode\ic_certify
$env:GODOT_BIN = "C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe"
$OUT = "C:\Users\Andrew\AppData\Local\Temp\opencode\certify_runs"
python tools/deck_space.py counts --format standard --format solo_starter --format solo --out $OUT\census.json --markdown $OUT\census.md
python tools/deck_space.py starter --format solo_starter --evaluate simulation --max-evaluations 20 --games-per-opponent 4 --seed 20261227 --out $OUT\starter_n4_seed20261227.json --markdown $OUT\starter_n4_seed20261227.md
python tools/deck_space.py audit --format standard --evaluator simulation --budget-evaluations 30 --restarts 2 --generations 2 --games-per-opponent 1 --seed 20261227 --out $OUT\audit_standard_sim.json --markdown $OUT\audit_standard_sim.md
python tools/deck_space.py audit --format standard --evaluator simulation --sources preset --budget-evaluations 5 --restarts 0 --generations 0 --games-per-opponent 5 --seed 20261227 --out $OUT\audit_standard_presets_n20_seed20261227.json --markdown $OUT\audit_standard_presets_n20_seed20261227.md
```

(`python` here is `C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe`; the
exact arguments for every other run are listed in the §1 table.)

Reproduce one flagged deck (example Commerce Standard preset seed 20261227):

```powershell
python tools/deck_space.py audit --format standard --evaluator simulation --sources preset --budget-evaluations 5 --restarts 0 --generations 0 --games-per-opponent 5 --seed 20261227 --reproduce-hash fb3481586822350aa46a0ea1cad668e0d86ce67c95f61de14e41e521ce36d2eb --out $OUT\reproduce.json
```

Local quality gate after fixes: `python tools/ci.py` passed (content validation,
cost check, site card check, Python tests, gdformat check, gdlint, headless
Godot suite **448 passed / 0 failed**, smoke). The `deck` filtered GDScript suite
passed 33/33 after the final starter-reason fix.
