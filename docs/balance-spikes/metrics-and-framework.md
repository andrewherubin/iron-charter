# Iron Charter — Deterministic Balance Measurement, Statistics, and CI Framework (Spike)

Status: **Proposed** framework and recommendations. Snapshot baseline: detached worktree at `f6d064a` (`main`, 2026-12-27), Godot 4.8 stable, heuristic bot, Gen-1 50-card content (10 Leaders, 10 Doctrines, 5 mono 40-card starter decks, all-tier Standard decks). This document is analysis only: no game, content, tool, test, or workflow file was changed for it. All experiments, temporary scripts, and measured reports live under `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_metrics_probe` (see Appendix A).

## 0. Classification key and scope

Labels follow `AGENTS.md` and `DECISIONS.md`:

| Label | Meaning in this document |
| --- | --- |
| **Established / Accepted** | Fixed by handoff, accepted rules, or designer directives: deterministic engine/seed replay (E-23, I-14), validated action interface for bots/sim (E-20), release balance gate requirement (I-27), no parallel rules (E-20 / AGENTS), tests required for new rules (E-25). |
| **Proposed** | Concrete recommendation from this spike. Safe to implement behind data/config where practical, but stays Proposed until the designer accepts it. Includes all new thresholds, profiles, schema fields, and statistical decision rules. |
| **Unresolved** | Open designer decision. Listed in §5; none of the Proposed numbers below should be treated as a final designer mandate. |
| **Implementation choice / observation** | A fact about the current snapshot/tools or an internal technical decision that does not need designer sign-off. |

This spike answers two questions: **(1) "Is the game balanced enough?"** (acceptance/health) and **(2) "Did this change improve or hurt?"** (paired causal comparison), without building a parallel rules system or an over-engineered statistics stack.

---

## 1. Inventory of existing balance infrastructure

### 1.1 Pipeline and files

| Layer | File(s) | What exists | Tests / CI |
| --- | --- | --- | --- |
| Simulation runner | `src/sim/batch_runner.gd` | `run_match(seed, seats, options, content)` and `run_batch`; uses the real `GameEngine`, validated actions, invariants after every action; `max_actions` loop guard; returns winner seat/team, winning seats, turns, actions, state hash; optional `telemetry` + `roles`. | Exercised through `tests/unit/sim/balance_suite_test.gd` (random bot, small samples). |
| Formats / pods | `src/sim/balance_formats.gd` | `1v1` (25 ordered faction pods: 20 cross + 5 mirrors), `2v2` (10 directed disjoint team pods covering all 10 two-faction teams once per side), `3v3` (10 pods covering all 10 three-faction teams once per side), `ffa3` (10 three-faction subsets), `ffa4` (5 four-faction subsets), `ffa5` (5 seat rotations), `ffa6` (5 all-faction pods each duplicating one faction, equal faction seat appearances). | Pod/seat coverage assertions in `balance_suite_test.gd`. |
| Suite / aggregation | `src/sim/balance_suite.gd` | `run_all`, `run_faction_matrix`, `run_leader_matrix`, `run_doctrine_matrix`; alternates first seat (`g % 2`; FFA `(pod_index + g) % players`), rotates faction Leaders/Doctrines in multi-seat pods, aggregates factions, ordered matchups, teams, Leaders, Doctrines, first-player, mirror first-player, cards, mechanics, coverage. | Determinism + coverage tests with random bot. |
| Telemetry | `src/sim/balance_metrics.gd` | Parses public `event_log` into per-seat cards/abilities/doctrines/triggers + 24 counters; recovers eliminated-seat Leader ID from `card_instances`; `player_roles` reads seat/team/faction/leader/doctrine. | Unit test with synthetic event log. |
| Scenario probe | `src/sim/scenario_probe.gd`, `src/sim/scenario_metrics.gd`, `tools/scenario_probe.gd` | Deterministic synthetic scenarios per card, Leader, Doctrine, ability, effect op, scope, duration, trigger; records measured state deltas and counters. | `scenario_coverage` gate requirement + unit tests. |
| Report runner | `tools/balance_report.gd`, `tools/balance_report.py` | Godot script runs suite + scenario probe and writes one JSON report; Python wrapper selects profile, invokes Godot, writes JSON + Markdown (`balance-report.json`, `balance-report.md`, `scenario-probe.json`). | Python render tests; no report JSON schema test. |
| Report renderer / provisional flags | `tools/balance_report_render.py` | Per-format Markdown sections, Wilson CI on rates, ordered matchup tables, Leaders/Doctrines, card table, mechanics, coverage, provisional flags computed in Python (separate from gate). | Markdown content tests only. |
| Release gate | `tools/balance_gate.py`, `data/sim/release-requirements.json` | Evaluates 56 requirements (see §1.4) against JSON + scenario probe; writes `balance-gate.json` / `balance-gate.md`; exits 0 pass / 1 fail. `--report` re-evaluates an existing JSON without simulating. | `tools/tests/test_balance_gate.py` uses a synthetic passing report + mutations; config test checks IDs. |
| Content costing | `tools/card_cost.py`, `data/sim/card-cost-model.json` | Deterministic mana-value/cost derivation and `--check`; cost-model weights are a design-time heuristic, not win-probability. | `tools/tests/test_card_cost.py`; `quality-gate`. |
| CI | `.github/workflows/ci.yml` (`quality-gate`, 15 min timeout), `.github/workflows/balance-gate.yml` (`balance-gate`, 30 min timeout) | `quality-gate` runs `tools/ci.py` (content validate, cost check, site check, Python tests, gdformat/gdlint, headless import, GDScript tests, smoke). `balance-gate` runs release profile only on `release: published`, `v*` tags, or manual dispatch. | No PR balance simulation; no nightly schedule. |
| Docs | `TESTING.md` §7, `docs/playtest-guide.md`, `docs/starter-deck-balance-analysis.md`, `docs/singleplayer-progression-design.md` §10, `DECISIONS.md` P-12/I-26/I-27/I-39/I-41/I-44/I-47/I-48, `docs/rules-traceability.md` | Methodology targets, historical quick snapshots, Proposed starter targets, solo invariants. | Docs are not executable; thresholds can drift from code. |

All game randomness comes from the match seed through `src/core/rng.gd` (xoshiro128** + SplitMix32); `heuristic` bot is deterministic over `PlayerView`; `random` bot uses `Rng(seed ^ 0x6A09E667)`. The same seed + same content + same bot always reproduces the same JSON (verified below and by `balance_suite_test.gd`).

### 1.2 Profiles, formats, and sample sizes (current snapshot)

Profile definitions in `tools/balance_report.py`:

| Profile | games per ordered pairing (`g`) | games per Leader / Doctrine | Formats | Total games |
| --- | ---: | ---: | --- | ---: |
| `quick` | 1 | 1 | all 7 | **150** |
| `standard` | 4 | 2 | all 7 | **440** |
| `full` | 12 | 4 | all 7 | **1,160** |
| release (`release-requirements.json`) | 6 | 2 | all 7 | **580** |

Derivation for the 150-game quick profile: 1v1 faction 25, Leader 10×4=40, Doctrine 10×4=40, 2v2 10, 3v3 10, ffa3 10, ffa4 5, ffa5 5, ffa6 5. Release: 1v1 faction 150, Leader 80, Doctrine 80, 2v2 60, 3v3 60, ffa3 60, ffa4 30, ffa5 30, ffa6 30 = 580. Scenario probe is 50 cards / 10 Leaders / 10 Doctrines / 91 abilities / 17 effect ops and adds ~1.5 s.

Effective samples at the release profile (important for §2):

| Metric entity | Release games behind one estimate | Per-entity Wilson 95% half-width at 50% |
| --- | ---: | ---: |
| 1v1 non-mirror faction win rate | 48 (4 opponents × 2 seat orders × 6) | ±14.1 pts |
| 1v1 unordered matchup | 12 (2 seat orders × 6) | ±28.3 pts |
| 1v1 mirror first-player | 30 (5 mirrors × 6) | ±17.9 pts |
| 1v1 Leader or Doctrine (separate matrix) | 8 (4 opponents × 2) | ±34.7 pts |
| 2v2 faction seat | 48 (240 seat-games / 5) | ±14.1 pts |
| 3v3 faction seat | 72 (360 seat-games / 5) | ±11.5 pts |
| 2v2 / 3v3 team composition | 12 (2 pods × 6) | ±28.3 pts |
| 2v2 / 3v3 Leader or Doctrine (rotated) | 24 / 36 | ±20.0 / ±16.3 pts |
| ffa3 faction seat | 36 | ±16.3 pts |
| ffa4 / ffa5 / ffa6 faction seat | 24 / 30 / 36 | ±20.0 / ±17.9 / ±16.3 pts |
| ffa3–ffa6 Leader or Doctrine (rotated) | 18 / 12 / 15 / 18 | ±23.1 / ±28.3 / ±25.3 / ±23.1 pts |
| Starter-deck card "when played" | 8–40 depending on play rate | ±23 to ±34 pts at 8–20 games |

### 1.3 What is measured today

| Category | Fields / behavior | Gaps / notes |
| --- | --- | --- |
| Factions / teams | `wins`, `losses`, `draws`, `games`; team compositions in `teams`; 1v1 ordered `matchups` (`seat0_wins`, `seat1_wins`, `draws`, turns, actions); FFA per-pod entries. | No CI in JSON; Markdown adds Wilson CI. `factions` counts include mirror games, while the release gate's 1v1 faction check sums only non-mirror matchups and report flags use the all-games `factions` counts (different metric). Faction rate is not conditioned on opponent strength (aggregate). Team/FFA faction rate mixes Leaders/Doctrines via rotation without reporting composition-adjusted rates. |
| First player | `first_player` (first-seat wins/losses/draws) all formats; `mirror_first_player` for 1v1 (team/FFA mirrors are zero/absent). | Mirror check exists only for 1v1; team formats never rotate first seat beyond seats 0/1; no seat×first-player cross table. |
| Game length | `total_turns`, `total_actions` only, converted to averages and rounds (`turns / player_count`) in renderer/gate. | No per-game distribution (median, p90, max, stdev, histogram), no per-matchup length distribution, no stall/outlier counter, no `end_reason`. |
| Leaders / Doctrines | 1v1 separate 10-entry matrices (each entry vs 4 cross-faction default opponents, 2 games each at release); multi-seat rotated across faction appearances; `games/wins/losses/draws`. | 8 games per entry at release; opponents always default Leaders/Doctrines in the roster matrix; no per-faction-relative comparison; no CI in JSON. |
| Cards | Per card: `drawn`, `played`, `processed`, `destroyed`, `abilities_activated`, `triggers_resolved`, `operations_resolved`, `in_starter_deck`, `games_in_deck`, `wins_when_in_deck`, `games_played`, `wins_when_played`, `losses_when_played`, `draws_when_played`. | No `discarded`, no "drawn but not played", no play rate, no faction/deck baseline conditioning, no drawn-conditioned win rate. `TESTING.md` §7.2's "discarded" and "contribution relative to eligible deck baseline" are not implemented. `min_eligible_cards=10` can let up to 40/50 cards escape scrutiny. Unplayed cards are invisible to win-rate checks. |
| Mechanics | 24 aggregate counters (draws, processed, attackers, blockers, damage, destruction, life, capacity, operations, abilities, triggers, doctrines, eliminations, tokens, shield, debt, pin, recover), by-faction split, trigger counts, top-25 ability uses, doctrine activations. | `eliminations` counts events without reason; no separate deck-out counter; no resource-unspent/capacity-by-turn curve; no stall/no-legal-action counters (only errors); by-faction `games` denominator is incremented only for seats present in telemetry, not total seat-games. |
| Coverage | Cards drawn/played/never played; content counts; scenario probe per card/Leader/Doctrine/ability with measured deltas; gate compares probe counts and `ops_exercised` vs `ops_defined`. | `ops_defined`, `triggers_defined`, `scopes_defined`, `durations_defined` are derived from current content, not from the closed schema vocabulary; removing the last card using an op silently shrinks the "defined" set. |
| Scenario probe | Deterministic synthetic state per item; single-scenario state deltas and counters. | Measures "has measurable signal", not match impact or frequency; not a substitute for card win analysis. |
| Reproducibility | Same seed + same content + same bot -> identical JSON (tested). | Report JSON has no schema version, git commit, content hash, bot version, Godot version, timestamp, duration, or per-game seed list. No per-game JSONL records (despite `DECISIONS.md` I-12). |

### 1.4 Release gate and reporting

`data/sim/release-requirements.json` (status: Proposed) has **56 requirements**: 2 other global (`simulation_integrity`, `content_coverage`), 8 `minimum_games` (global 200 + per format), 7 `faction_win_rate`, 1 `matchup_win_rate`, 2 `team_win_rate`, 8 `first_player_win_rate` (includes mirror), 7 `avg_turns`, 14 `roster_win_rate` (Leader/Doctrine), 7 `card_win_rate`. Requirements are evaluated per format; any failure in a required requirement makes `ok=false` and exit 1.

| Requirement family | Band (current Proposed config) | Sample per entry at release | Current gate behavior |
| --- | --- | --- | --- |
| 1v1 non-mirror faction | 40–60% | 48 | point estimate vs band; min 20 decided |
| 1v1 unordered matchup | 30–70% | 12 | point estimate vs band; min 8 decided |
| 2v2/3v3 team composition | 30–70% | 12 | point estimate vs band; min 6 decided |
| 2v2/3v3 faction seat | 40–60% | 48 (2v2) / 72 (3v3) | point estimate vs band; min 20 |
| 1v1 first player / mirror first player | 45–55% / 40–60% | 150 / 30 | point estimate vs band; min 40 / 20 |
| 2v2/3v3 first-player team | 40–60% | 60 | point estimate vs band; min 40 |
| FFA faction seat | 1/N ± 18 pts | 24–36 | point estimate vs fair share; min 20 |
| FFA first seat | 1/N ± 15 pts | 30–60 | point estimate vs fair share; min 20 |
| FFA Leader/Doctrine | 1/N ± 25 pts | 12–18 | point estimate vs fair share; min 6 |
| 1v1/team Leader/Doctrine | 30–70% | 8 / 24 (2v2) / 36 (3v3) | point estimate vs band; min 6 / 8 |
| Game length | 1v1 mean 8–16 turns; others 4–12 rounds | 30–150 | mean only |
| Starter-deck card when played | 25–75% (1v1/team), 1/N ± 22 pts (FFA) | min 12 (8 FFA) | only cards with sample; requires ≥10 eligible (8 FFA) |
| Scenario coverage | 100% probes measured, ops/triggers/scopes/durations exercised | 1 probe/item | content-derived, not schema-derived |

Reporting gaps: Markdown and JSON are written under gitignored `reports/`; nothing persists a baseline or trend. `compute_flags` / `_format_flags` in `balance_report_render.py` duplicates threshold logic that also lives in `balance_gate.py` and the JSON config; they already diverge in several places (provisional 45–55 vs release 40–60, game length 8–20 vs 8–16, team first player 48–55 vs 40–60). A concrete latent bug: `_format_flags` computes 1v1 matchup `n = m1.games + m2.games` (includes draws) while the gate divides by decided games, so the flag rate is biased when draws exist.

### 1.5 Measured runtime (2026-12-27, this spike)

The machine has 12 logical CPUs and was concurrently running 12–19 other Godot simulation processes from parallel spike agents, so timings are **contention-inflated**; single-agent CI runners will be faster. Included for planning and upper-bound risk:

| Run | Command (worktree root) | Games | Scenario | Wall time |
| --- | --- | ---: | --- | ---: |
| 1v1 smoke (no scenario) | `python tools/balance_report.py --profile quick --formats 1v1 --games-per-pairing 1 --games-per-leader 0 --games-per-doctrine 0 --skip-scenario --seed 1` | 25 | off | **32.3 s** |
| Scenario probe alone | `godot --headless --path . --script res://tools/scenario_probe.gd -- --out ...` | 0 | on | **1.5 s** |
| Full quick profile | `python tools/balance_report.py --profile quick --seed 1 --out-dir ...` | 150 | on | **241.5 s** (~4.0 min; ~1.6 s/game incl. startup/scenario; 476 KB JSON / 112 KB MD) |
| Release gate (attempted) | `python tools/balance_gate.py --profile release --out-dir ...` | 580 | on | **not completed / terminated at 2,056 s (34.3 min wall, 1,242 CPU s)**: still running when stopped under the concurrent load; no gate result or artifacts |

Implication: quick extrapolates (~150 games + 1.5 s scenario in 241.5 s) to roughly **15–16 minutes** for 580 games at the same per-game rate, and the real attempt exceeded 34 minutes wall under heavy parallel load (though only ~1,242 CPU seconds of actual compute were consumed before termination). The existing 30-minute `balance-gate` workflow timeout has little headroom even on a quiet single-process core, and this release run produced no pass/fail evidence. Scaling a release certificate to the sample sizes that make broad bands statistically reliable (§2, §4) will require sharding/parallel format jobs or a confirmation stage rather than simply multiplying a single Godot process.

### 1.6 Inventory gaps and defects (prioritized)

**P0 — measurement validity (fix before trusting balance numbers):**

1. **Heuristic bot blind spot for five implemented effect ops.** `src/ai/heuristic_bot.gd` `_score_effect` has no `match` arms for `create_token`, `gain_shield`, `add_debt`, `pin_unit`, `recover_unit` (they return 0). In the quick 1v1 sample, `ind_card_05` (Spare Parts, token op) and `mil_card_05` (Counterattack, token op) were **never set** (0 plays / 0 games played), and `und_card_07` (Informant Ring) was never played. Any card evaluation or release band that depends on these mechanics is currently measuring bot blindness, not card strength. `docs/starter-deck-balance-analysis.md` §3.1/§3.6 documents the same blind spot and its large sensitivity.
2. **Report is not self-describing and not traceable.** No schema version, content/git hash, bot policy version/hash, format list dependency, seed list, duration, or per-game records. You cannot prove two reports used the same content/bot, nor reconstruct paired before/after results, nor compare a report to a baseline.
3. **No deck-out or end-reason telemetry.** `BalanceMetrics` counts `player_eliminated` without reading payload `reason` (`empty_deck_draw`, `empty_deck`, `life_zero`); `BatchRunner` drops the event log. Game 1.6's deck-out loss condition and the documented Government-mirror stall/deck-out risk are invisible in all reports/gates.
4. **No game-length distribution.** Only `total_turns`/`total_actions` and a mean are kept; stalls, bimodal lengths, and long-tail outliers cannot be seen. No unfinished beyond loop-cap errors, no turn-count outlier counter.
5. **Gate statistical operating characteristics are not calibrated.** Current sample sizes make several release requirements fail with high probability even for perfectly balanced content (quantified in §2.3: e.g., 1v1 faction 40–60 at n=48/faction fails about 61% of the time under an idealized 50% round robin; the 10-entry Leader 30–70 requirement at n=8 fails about 97% of the time under 50% truth; matchup 30–70 at n=12 fails about 79%). This causes alarm fatigue and arbitrary release blockage, exactly the opposite of a useful gate.
6. **Card metrics have selection/survivorship bias.** "Win % when played" conditions on the card being played (a post-decision event correlated with winning), is confounded with the faction's overall win rate (a card in an 80% faction looks strong), and omits never-played/low-sample cards from the gate. `min_eligible_cards` of 10 (8 FFA) lets most of the 50-card pool escape.

**P1 — design/validity:**

7. **Seed policy is linear and overlaps.** Seeds are `start_seed + pod_index*games_per_pairing + g`; running `--seed 2` overlaps 24/25 quick or 149/150 release 1v1 seeds with `--seed 1`. Format offsets depend on position in the `--formats` list (`format_index * 1_000_000`), so a subset run uses different seeds than the same format inside a full run. Adjacent integer seeds are not independent seed banks.
8. **Seating/first-player design is incomplete in multi-seat formats.** In 2v2/3v3, `first_seat = g % 2` gives first turn only to seat 0 or seat 1 (never seats 2–5); team member order is fixed by sorted faction lists; mirror first-player is untested for team/FFA; 1v1 mirror first-player has only 5 games (quick) or 30 (release).
9. **No multiple-comparison control.** 56 requirements expand to >500 individual entry checks across formats/entities; provisional report flags fire at `decided >= 8` with 45–55 bands, where a true 50% entity is flagged 73% of the time at n=8 and still 27% at n=100. Investigation flags are effectively noise at quick sizes.
10. **Scenario coverage is content-derived, not vocabulary-derived.** `ops_defined` etc. come from scanning current content; the closed vocabulary/schema is not the reference. Deleting the only card using an op would remove it from the requirement.
11. **No paired comparison tooling/baseline/trend.** `BatchRunner.run_match` per-game results are discarded by `BalanceSuite`; there is no `balance_diff` command, no committed baseline summary, no snapshot history, no PR balance regression signal.
12. **Only one bot policy is exercised for balance.** `--bot random` exists as a sanity/smoke mode but is not a balance policy; no second deterministic policy, no bot sensitivity check, no bot coverage test over the closed effect-op vocabulary.

**P2 — hygiene/consistency:**

13. Duplicate threshold logic and Wilson implementation in `balance_report.py`, `balance_report_render.py`, and `balance_gate.py`; differing flag/gate thresholds, the matchup draw-denominator bug in renderer flags, and the all-games (mirror-inclusive) vs non-mirror faction metric mismatch between report flags and the 1v1 release faction check.
14. `by_faction` mechanics denominators are seats seen in telemetry rather than total seat-games; not all stats have denominator metadata.
15. Report table omits per-matchup Wilson CI for the unordered matrix and has no explicit "insufficient sample / inconclusive" state separate from pass/fail.
16. No JSON schema/fixture test for report or gate artifacts; config test hardcodes requirement IDs, so adding/renaming requirements requires updating tests.

---

## 2. Statistical and design soundness for deterministic seeded simulations

### 2.1 Determinism is not statistical certainty

Deterministic replay (same seed + content + actions -> same state hash) is **Established** and verified: in our paired run, replaying 5 seeds reproduced identical hashes/outcomes, and `balance_suite_test.gd` asserts JSON equality for repeated runs. But a balance verdict is a claim about the **population of games/seeds/decks/opponents**, not about one replayable match. Because a fixed seed list always yields the same output, re-running changes nothing; the only meaningful uncertainty is **seed-to-seed (and opponent/deck/bot) variation not sampled by the fixed bank**. Two practical consequences:

- Treat deterministic seed banks as **samples from a superpopulation of shuffles/tie-breaks** (and, for tuning, a space of opponents/decks). Report Wilson/CIs and power as if seeds were sampled, while being explicit that the interval is conditional on content, bot, deck set, and pod schedule, and that shared games/entities are correlated.
- The fixed-seed determinism has one dangerous benefit: it makes **overfitting to a seed bank** invisible. If you tune 20 candidate patches on one seed bank and pick the best, you can improve the bank's score without improving (or while hurting) held-out seeds. Cross-seed validation is mandatory before claiming an improvement.

### 2.2 Confidence intervals and minimum sample sizes

Wilson score intervals (used by the current renderer) are appropriate for a single proportion (they behave better than Wald near 0/1 and small n). Approximate 95% half-widths at p=0.50: **±18.2 pts at n=25, ±14.8 at n=40, ±13.4 at n=50, ±9.6 at n=100, ±6.9 at n=200, ±4.9 at n=400, ±3.1 at n=1000**. Full table generated with `stats.py`:

| n | p=.50 | p=.55 | p=.45 | p=.60 | p=.65 | p=1/3 | p=.25 | p=.20 | p=1/6 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 8 | 28.5 | 28.4 | 28.4 | 28.1 | 27.6 | 27.4 | 26.0 | 24.8 | 23.8 |
| 12 | 24.6 | 24.5 | 24.5 | 24.2 | 23.8 | 23.6 | 22.2 | 21.0 | 20.1 |
| 20 | 20.1 | 20.0 | 20.0 | 19.7 | 19.3 | 19.1 | 17.8 | 16.8 | 15.9 |
| 25 | 18.2 | 18.2 | 18.2 | 17.9 | 17.5 | 17.3 | 16.2 | 15.1 | 14.3 |
| 40 | 14.8 | 14.7 | 14.7 | 14.5 | 14.2 | 14.0 | 13.0 | 12.1 | 11.4 |
| 50 | 13.4 | 13.3 | 13.3 | 13.1 | 12.8 | 12.6 | 11.7 | 10.9 | 10.2 |
| 64 | 11.9 | 11.8 | 11.8 | 11.7 | 11.4 | 11.3 | 10.4 | 9.7 | 9.1 |
| 100 | 9.6 | 9.6 | 9.6 | 9.4 | 9.2 | 9.1 | 8.4 | 7.8 | 7.3 |
| 150 | 7.9 | 7.9 | 7.9 | 7.7 | 7.5 | 7.5 | 6.9 | 6.4 | 5.9 |
| 200 | 6.9 | 6.8 | 6.8 | 6.7 | 6.6 | 6.5 | 6.0 | 5.5 | 5.2 |
| 400 | 4.9 | 4.9 | 4.9 | 4.8 | 4.7 | 4.6 | 4.2 | 3.9 | 3.6 |
| 800 | 3.5 | 3.4 | 3.4 | 3.4 | 3.3 | 3.3 | 3.0 | 2.8 | 2.6 |
| 1600 | 2.4 | 2.4 | 2.4 | 2.4 | 2.3 | 2.3 | 2.1 | 2.0 | 1.8 |
| 2500 | 2.0 | 1.9 | 1.9 | 1.9 | 1.9 | 1.8 | 1.7 | 1.6 | 1.5 |

**Minimum n for 80% power** to detect a deviation with an exact two-sided binomial test (α=.05, one proportion vs a fixed baseline; generated by `stats.py`):

| Baseline -> true | Delta | n required |
| --- | ---: | ---: |
| 50% -> 52.5% | 2.5 pts | 3,143 |
| 50% -> 55% | 5 pts | 786 |
| 50% -> 57.5% | 7.5 pts | 352 |
| 50% -> 60% | 10 pts | 199 |
| 50% -> 65% | 15 pts | 90 |
| 50% -> 70% | 20 pts | 49 |
| 45% -> 50% | 5 pts | 789 |
| 35% -> 50% | 15 pts | 85 |
| 1/3 -> 50% | 16.7 pts | 68 |
| 1/4 -> 40% | 15 pts | 78 |
| 1/6 -> 1/3 | 16.7 pts | 53 |
| 60% -> 65% | 5 pts outside band | 744 |
| 65% -> 70% | 5 pts outside band | 701 |
| 65% -> 75% | 10 pts outside band | 167 |
| 25% -> 35% | 10 pts outside band | 165 |

The 45–55% target is a **precision target, not a 50-game check**: at n=50 its 95% CI is ±13.4 pts, so nearly any result overlaps it; to estimate a win rate to ±5 pts (95% Wilson) needs ~400 games; ±2.5 pts needs ~1,550 games. A true 55% faction needs ~786 games to be distinguished from 50% with 80% power.

### 2.3 What the current bands actually do at current sample sizes

The release gate compares a **point estimate** to fixed bands; it is not a hypothesis test, so its false-fail rate near the band center is governed by n. Exact pass probabilities (binomial model; `gate_power.py`):

| Check (actual release n) | Pass probability at listed truth p | Band |
| --- | --- | --- |
| Faction n=48 | **80.7%** at p=.50 (fail 19.3% per faction; **61.2%** family-wise for 5 factions in a 100k-trial 50% round-robin simulation) | 40–60 |
| Matchup n=12 | **85.4%** at p=.50 / 64.8% at p=.65 / 50.6% at p=.70 / 35.1% at p=.75 | 30–70 |
| Leader/Doctrine n=8 | **71.1%** at p=.50 / 63.5% at p=.60 / 43.7% at p=.70 | 30–70 |
| Team comp n=12 | **85.4%** at p=.50 / 75.9% at p=.60 / 50.6% at p=.70 | 30–70 |
| Card n=12 | **96.1%** at p=.50; ~85% at p=.65 | 25–75 |
| 1v1 first player n=150 | 77.9% at p=.50 / 72.6% at p=.52 / 58.3% at p=.54 / 49.2% at p=.55 / 39.8% at p=.56 | 45–55 |
| FFA3 faction n=36 | **98.0%** at p=1/3 / 78.0% at p=.45 / 51.8% at p=.51 | 1/3 ±18 |
| FFA4 faction n=24 | 97.0% at p=.25 / 81.6% at p=.35 / 53.3% at p=.43 | 1/4 ±18 |
| FFA3 Leader n=18 | 97.9% at p=1/3 / 55.0% at p=.10 | 1/3 ±25 |
| FFA3 card n=8 | 87.3% at p=1/3 / 73.1% at p=.45 | 1/3 ±22 |

Key consequences, computed exactly for the release config (`gate_power.py`):

- **1v1 `faction_win_rate` (5 factions, n=48 each, 40–60 band) false-fails ~61% of the time even when every faction is exactly 50%** (independent-entry bound 66%; a 100,000-trial simulation of a fair 5-faction round robin with 12 games per unordered pair gave 61.2%). The requirement is a coin flip against a healthy game.
- **1v1 `leader_win_rate` (10 entries × 8 games, 30–70) false-fails ~97% under fair 50% leaders** (single-entry pass 71.1%). At n=8, 0–2 or 6–8 wins (outside 30–70%) is a common outcome. Same for `doctrine_win_rate`.
- **1v1 `matchup_win_rate` (10 unordered matchups × 12 games, 30–70) false-fails ~79%** under fair matchups (single-pair pass 85.4%).
- **2v2/3v3 `team_win_rate` (10 teams × 12 games, 30–70)** has the same single-entry 85.4% pass; all-ten pass ~21% if independent (team outcomes are negatively correlated per game, but the requirement is still fragile).
- **Card gates**: 25–75 is wide (single-entry pass 96% at n=12), but with 20–50 eligible cards and within-faction correlation, a single outlier fails the whole requirement; FFA card gates at n=8 are near-noise (false-fail ~66% for 8 independent eligible cards at 1/3; they also miss true 45% cards 27% of the time).
- **FFA faction/first-seat bands are conservative**: low false-fail, low power (e.g., ffa4 true 35% faction passes 81.6%; ffa3 true 10% leader passes 55%).
- **Point-estimate boundary behavior**: a true 60% faction passes the 40–60 gate about 47% of the time at n=48 (and ~48% at n=300); the band boundary is a coin flip at any n. That is inherent to an inclusive point-estimate band, not a bug—but it must be understood. If the designer wants "fails only on statistically clear evidence", use CI-based rules (§3.5), accepting that they need larger n to have teeth.

Requirement-level false-fail numbers assume entries are independent; shared games make some requirements correlated (for factions, negatively), but the order of magnitude stands. This is the strongest argument to redesign gate semantics before trusting the gate's pass/fail signal.

### 2.4 Multiple comparisons, flags, and noise

The release gate has 56 requirement rows, which expand to well over 500 per-entity comparisons (5 factions × 7 formats, 10 matchups, 20 team comps, 7 first-seat checks, 70 Leader + 70 Doctrine entries, ~50 cards × 7 formats, length checks). Under independent nulls, family-wise false-positive risk at α=.05 is 22.6% for 5 checks, 40% for 10, 72% for 25, 97% for 70, and >99.9% for 150+. Report flags are even noisier: the provisional 45–55% band fires on a true 50% entity **72.7% of the time at n=8, 75.4% at n=10, 77.4% at n=12, 50.3% at n=20, 43.0% at n=40, and 27.1% at n=100**; at n=8 only 4/8 wins lands inside 45–55%. Consistent with this, the current quick profile (150 games, seed 1) emitted **34 flags**: in 1v1, all five factions (n=10 each), first player 15/25 (60%), and 14 cards; in 2v2, five factions + 1 card (6 flags); in 3v3, two factions + first player 2/10 (20%) + 4 cards (7 flags); in ffa3, first seat 2/10 (20%) (1 flag). Those are sample-size artifacts, not a usable to-do list.

Recommended handling (Proposed): treat the small set of primary, pre-registered checks as **gate candidates**; treat everything else as **diagnostics** ranked by standardized effect (estimate − target)/SE with Benjamini–Hochberg FDR or a simple z-threshold (e.g., |z| ≥ 3) and a minimum-n filter; never present raw provisional flags as pass/fail without CI and n. Investigation prompts should require either (a) 95% CI excludes the target band, or (b) the same direction appears in ≥2 independent seed banks. For exploratory card/Leader scans, require replication on a fresh bank before action.

### 2.5 Paired same-seed A/B comparisons

For "did this change improve or hurt?", comparing two independent arms is inefficient because match outcomes are largely determined by shared deck order/bot trajectory. With the **same seed bank** for baseline and candidate (paired/common-random-numbers design), only seeds where the change flips the outcome contribute information (discordant pairs). For binary win/loss with `b` = baseline-wins/candidate-loses and `c` = baseline-loses/candidate-wins, the paired difference is `(c-b)/n` with variance `((b+c)/n - delta^2)/n`; exact McNemar tests `b` vs `c`. Unpaired total required vs paired total pairs (80% power, two-sided α=.05; `stats.py`):

| True delta | Unpaired n per arm (total) | Paired McNemar pairs: q=.10 / .20 / .30 / .40 / .50 |
| ---: | ---: | --- |
| 5 pts | 1,569 (3,138) | 312 / 626 / 940 / 1,254 / 1,568 |
| 10 pts | 392 (784) | 77 / 155 / 234 / 312 / 391 |
| 15 pts | — | 33 / 68 / 103 / 138 / 173 |
| 20 pts | 97 (194) | 18 / 37 / 57 / 77 / 96 |
| 30 pts | — | 6 / 15 / 24 / 33 / 42 |

(`q` = fraction of games where the outcome changes; smaller `q` means bigger efficiency gain from pairing: paired/unpaired variance ratio ≈ `(q - delta^2) / (p1(1-p1)+p2(1-p2))`.)

**Empirical paired check (temporary harness `tools/_spike_paired.gd`, created in worktree for the run and deleted after; heuristic bot, alternating first seat, one fixed seat order per pairing, max_actions 2000, invariants on):**

- **Determinism + baseline:** 50 seeds 1000–1049 of industry (seat 0) vs military (seat 1): industry **43/50 = 86.0%** (first half 20/25, second half 23/25); 5/5 replayed seeds produced identical winner and state hash. Turn distribution: mean 12.1, median 12, sd 2.3, p90 16, max 17 (histogram in Appendix A). A shifted independent 50-seed block (11000–11049) gave industry **46/50 = 92.0%** (6-pt shift; 95% CI for the difference spans ±12 pts, so consistent with one strong effect plus seed noise). Compare quick seed 1's 1–1 result (2 games) for the same pairing: single games tell you nothing.
- **Corrected paired comparison:** nerfing all 4 Industry unit cards' power by 1 in the closer **commerce vs industry** pairing (35 seeds 1000..1034, 75 matches incl. 5 replay checks, **168.2 s**, 0 errors): commerce baseline **15/35 = 42.9%** -> variant **20/35 = 57.1%** (delta **+14.3 pts** toward commerce); paired table both-win 14, baseline-only 1, variant-only 6, neither 14 (`b=1, c=6`, discordant 7, `q=0.20`). Exact McNemar p=**0.125** — not statistically conclusive at 35 pairs even though the point estimate moved 14 pts; the variance-reduction worked as advertised (**paired SE 7.2 pts vs unpaired SE 11.8 pts, variance ratio 2.73×**) and 75 pairs would be needed for 80% power at the observed q/delta (consistent with the McNemar table: ~68–103 pairs for a 15-pt effect at q≈0.2–0.3). Variant state hashes differed on 35/35 seeds, turns differed on 16/35, 5/5 replays identical. This is exactly why a paired tuning workflow needs a pre-registered sample size and holdout confirmation instead of stopping at a promising 35-seed delta.
- **Methodological caution (observed during this spike):** the first harness version deep-copied the content dictionary, which broke the shared references between `cards` and `cards_by_id` used by `MatchSetup`; the "variant" was a no-op and produced **identical state hashes** on every seed while looking like a perfect paired null result. Comparing state hashes/content fingerprints caught it immediately. This is a concrete reason to store a content/definition hash and variant fingerprint in the report, assert baseline vs candidate configs differ only in intended fields, and never accept `q=0` without checking the change actually reached the engine.

Paired design still needs enough baseline balance/discordance to be informative; for saturated or near-ceiling matchups a small tweak may flip few/no seeds and should be reported as "no detectable effect on this bank", not "no effect." Recommended workflow (Proposed): persist per-game records from both runs; compare same seed/pod/game; report `b`, `c`, exact McNemar p and paired delta CI per primary metric; use paired bootstrap/permutation for turns/length; confirm on a disjoint holdout bank before accepting. Use a fresh independent bank *in addition to* the paired bank for generalization.

### 2.6 Cross-seed generalization vs overfitting

Current seed allocation invites false confidence:

- Contiguous seeds mean `--seed 2` is not an independent replication of `--seed 1`: quick 1v1 faction 25 seeds (1..25 vs 2..26) overlap 24/25 (96%); release overlaps 149/150 (99%). Even `seed 1000` vs `1001` share nearly everything.
- Format offsets depend on `--formats` order: `format_index * 1_000_000`; running only `--formats 2v2` gives it index 0 seeds instead of index 1, so a subset is not reproducible from the full run.
- One seed bank is used for both tuning and the release gate (`20261226`), so repeated tuning against the gate's exact seeds is a garden-of-forking-paths risk; the gate's numbers become optimistic and seed-specific quirks (bot quirks, deterministic tie-breaks) get baked in.
- Single-game samples mislead dramatically: quick seed 1 (2 games, one per seat order) showed industry vs military 1–1, while 50 seeds 1000–1049 of the same pairing gave industry 43/50 (86%) and a shifted 50-seed bank gave 46/50 (92%). The quick 1v1 "faction matrix" has one game per ordered pairing; its 8–2 Commerce / 1–9 Underworld counts (`factions`, all games incl. mirror) are n=10 per faction (±26 pt Wilson half-width) and should not be compared across time as stable estimates.
- Published historical quick snapshots in `docs/playtest-guide.md` (seed 20261227 quick runs, seed 20261226 50-game sample, etc.) were taken with different content and single banks; they are directional history, not a trend line.

Proposed seed-bank policy: derive each game seed deterministically from `(bank_id, master_seed, format, pod_id, game_index)` via a fixed 32-bit hash/mix (e.g., SplitMix32 of a packed tuple, exposed in a small `BalanceSeeds` helper) so banks/subset runs are disjoint, order-independent, and reproducible. Keep at least **two roles** of banks: development banks D1–D3 (used for paired tuning and iteration, never authoritative alone) and holdout/confirmation banks H1–H2 (opened only at release/acceptance or when confirming a flag); for release, report pooled estimate plus per-bank estimates, and only accept a claim/flag if it replicates in direction (or CI) across banks. Never infer "improved" from a single bank or from a single 1v1 matchup; check affected matchups and factions. Treat any effect smaller than ~3–5 pts as "within seed noise" unless paired evidence on a sufficiently large bank demonstrates otherwise.

### 2.7 Non-transitivity, matchup structure, and matchup-first analysis

Marginal faction win rates can hide rock-paper-scissors: e.g., a 5-cycle where each faction goes 1-1 (50%) vs two and 0-2 vs two still averages 50% while individual matchups are 100–0 or 0–100. The existing `docs/starter-deck-balance-analysis.md` §3.7 already shows a concrete near-cycle in the Proposed tier-1 starter world (Industry beats all but Underworld; Underworld beats Industry; Military beats Government; Government beats Commerce; Underworld loses badly to Commerce). Current gate controls this only with a 30–70 unordered matchup check at n=12, which has ~35% power against a true 75% matchup and false-fails 79% family-wise at null (§2.3). Recommendations: (a) make the **unordered matchup matrix** a first-class report with Wilson CI per pair (both directions summed over decided games) and a readable CI matrix; (b) report cycle/RPS diagnostics: number/form of triangles with edges ≥60/40, best/worst matchup per faction, and matchup spread (max−min) per faction; (c) evaluate matchup checks before aggregate faction win rates (a faction at 50% with a 25% matchup is not healthy); (d) for release/confirmation, use larger per-matchup samples (e.g., n≥40 per unordered pair for ±15 pt CI at 50%, or targeted extra games only on pairs outside 35–65) rather than relying on 12 games; (e) check Leaders/Doctrines against matchup context (a Leader's win rate is not independent of its worst matchup); (f) never infer balance from a single faction aggregate or from mirror results alone.

### 2.8 Mirror and first-player/seating bias

- Quick seed 1: 1v1 mirror first-player **5/5** (95% CI [56.6%, 100%]), 1v1 all-games first-player **15/25 = 60%** [40.7, 76.6], and Leader/Doctrine matrices each **26/40 = 65%** [49.5, 77.9]. 3v3 first player 2/10 = 20% [5.7, 51.0]. Release sample (n=150 for 1v1 all-games) will give a tighter estimate; the historical snapshot in `docs/playtest-guide.md` also reports 58% first-player (29/50) and 28/12, 27/13 mirror splits earlier. This is a real first-player-effect investigation target, but quick n's cannot settle it.
- Sample sizes for mirror first-player: 5 games quick (CI half-width ±43.8 pts at 50%), 30 release (±17.9 pts). The 40–60 mirror band is very unlikely to catch a real problem at n=30. Recommendation: either run dedicated mirror games (all 5 mirrors at the same `g` as the cross matrix, with first seat balanced) or report mirror first-player as a diagnostic until n≥60–100.
- Multi-seat seating: in 2v2/3v3 `first_seat = g % 2` only ever selects seat 0 (Team A first member) or seat 1 (Team B first member). Since `pod_seats` fixes faction order within a team (sorted lists), a faction's seat position and first-player exposure are confounded with composition/opponent; seats 2–5 never start. Recommendation (Proposed): rotate `first_seat` over all `player_count` seats across games (or at least over each team's members) and rotate within-team faction order across pods; record seat×first-player counts and validate balance in tests (e.g., for every faction/team, first-seat appearances differ by ≤1 per bank). Keep first-player check per format (1v1 45–55 investigation / 40–60 release; teams 40–60 with n≥120; FFA 1/N ± margin) and report mirror first-player in all formats where mirrors exist (1v1 now; team formats if mirror pods are added).

### 2.9 Fixed-bot heuristic data: what it can and cannot answer

The balance simulation is **self-play of one deterministic `HeuristicBot`** over `PlayerView`/legal actions. It is valid for rules/invariant/coverage testing and for detecting large structural/mechanical imbalances, but weak as a final balance oracle:

- **Missing op scoring:** the five ops absent from `_score_effect` (tokens, Shield, Debt, Pin, recover) mean cards/Leaders/Doctrines built on them are under-played/under-valued. Quick 1v1 evidence: `ind_card_05` and `mil_card_05` never set; `und_card_07` never played. `docs/starter-deck-balance-analysis.md` §3.6 shows a crude bot patch changed 30-card faction win rates dramatically (e.g., Military 51.6%→82.8%, Commerce 45.3%→12.5%). Until the bot scores every op, card/Leader/card-mechanic metrics are not trustworthy for those mechanics, and release checks touching them are measuring the bot.
- **Systematic card-use artifacts:** in the quick 1v1 faction matrix `mil_card_01` was drawn 17 times, played 1 time, processed 21 times; `mil_card_02` drawn 16, played 1, processed 21; `gov_card_01` drawn 11, played 0, processed 17. The bot's play/process heuristic systematically turns some faction units into mana; card win rates and faction outcomes reflect that policy, not human evaluation.
- **Single policy, no robustness check:** a deck/card can win because the bot pilots it well or lose because the bot misuses it; one policy cannot separate "card is weak" from "bot is bad at this card". `random` bot is a smoke/sanity policy (and generates `NO_BOT_ACTION`/flailing risk), not a balance policy.
- **Bot version is unrecorded:** changing `heuristic_bot.gd` silently changes every historical comparison; `balance-report.json` only stores `"bot": "heuristic"`.

Proposed bot policy for balance (Proposed): (1) require 100% op coverage in bot scoring tests: iterate the closed effect-op set and assert each has an explicit scoring branch or a documented "intentionally neutral" decision; add tests for tokens/shield/debt/pin/recover decisions; (2) record `bot_id`, source hash/version, and a behavior fingerprint in report metadata; (3) after bot fixes, re-baseline all reports (old numbers are invalid for comparison) and version every baseline; (4) run a **bot sensitivity pool** on release/nightly: primary `heuristic`, plus at least one alternative deterministic policy (e.g., heuristic-v2 with different weights or a simple greedy policy; random only as smoke) and require that primary balance conclusions are not directionally contradicted (or flag bot-artifact for review); (5) never tune a card solely because one bot misplays it — fix the bot if the play pattern is a bot artifact (per `TESTING.md` §7.4).

### 2.10 Deck-out and game-length distributions

`GAME_RULES.md` §1.6 makes empty-deck draw a loss/elimination, and `docs/starter-deck-balance-analysis.md` shows deck-outs were the failure mode of 20-card starters (38% of cross games) and of the Government mirror at 40 cards (3/8 mirror games, 32.3 average turns). Current reports/gates capture none of this: they keep only average turns and error counts; `BalanceMetrics` discards elimination reasons; `BatchRunner` does not return end reason. Consequences: a deck that wins by decking the opponent vs by life is not distinguished; a stall that ends in a 40-turn mirror is invisible if the mean across all games stays 8–16; a 1% deck-out rate could be a real rules/pacing problem.

Proposed measurements (Proposed, low effort): record a per-game `end_reason` (winner condition: `life_zero`, `empty_deck_draw`, `draw`, `max_actions`, `error`), count games with any empty-deck elimination, per-seat elimination reasons, and turn/action distributions (mean, median, p90, max, stdev, histogram; rounds = turns/player_count) overall and per matchup/faction/team. Gate bands: keep average length bands (1v1 8–16 turns; others 4–12 rounds) and add p90/outlier caps (e.g., 1v1 p90 ≤ 22–24 turns or no more than 1% games > 2× band max; to be calibrated from baseline) plus deck-out rate (Proposed: hard fail >5% of games in any format/bank; investigation >2% cross-faction; mirrors reported separately). In the paired spike baseline (industry vs military, 50 seeds), turns were mean 12.1, median 12, sd 2.3, p90 16, max 17 with histogram `{7:3, 9:1, 10:3, 11:14, 12:12, 13:5, 14:5, 15:1, 16:4, 17:2}`; the current report would show only the mean (and a per-matchup mean). A real game-length diagnostic also needs the same breakdown for the mirrors/slow matchups that the starter analysis showed can run 32+ turns and deck out.

### 2.11 Selection, attribution, and survivorship bias

- **Card "when played" is post-treatment:** playing a card is chosen by the controller, correlated with having mana/board/winnable position; win% when played is not the card's causal contribution. Cards that are rarely drawn/played (or processed instead) disappear from "eligible" samples; `min_eligible_cards=10` can leave up to 40/50 cards unchecked (only the eligibility floor `min_eligible_cards` is enforced, not that every card is covered). A card in Commerce (7–1 non-mirror / 8–2 all-games quick 1v1) mechanically inherits a ~75–80% controller win rate regardless of its own power. Recommendation: report intent-to-treat-style card diagnostics — `games_in_deck` (baseline), games drawn (`drawn` copies / `games_drawn`), games played, play rate (`games_played / games_drawn`), win rate when drawn and when played, and **within-faction/format delta** `win_rate_when_played − same-faction overall win rate` (or a paired deck-swap experiment for suspected outliers). Treat low sample/never played as **insufficient evidence**, not as "balanced"; add a bot-coverage/play-rate diagnostic (e.g., card in starter deck with play rate <2% in n≥100 games where drawn → flag for bot review). FFA/team card win rate should be compared to 1/N or 50% with CI, not point estimates at n=8.
- **Eliminated-seat attribution:** `BalanceMetrics.player_roles` recovers the Leader from `card_instances` and reads Doctrine id after elimination (`Elimination.eliminate_player` keeps `player["doctrine"]["id"]`), so Leader/Doctrine attribution survives elimination; per-seat card events are counted before elimination. However, `roles`/telemetry are only attached when `telemetry=true` (faction matrices) and not to leader/doctrine matrices; and `by_faction.games` increments per seat seen in `counters_by_seat` (seats with zero counted events are omitted), so per-game mechanic averages can have a wrong denominator. In team/FFA, a winning team's win is credited to every seat on the team for player stats, while card stats credit only the controller's seat (correct); FFA placement (2nd/3rd) is ignored, so a faction that consistently places 2nd looks identical to one that is eliminated first except win rate. Recommendation: add elimination order/placement telemetry (sum of surviving placements; average placement in FFA), explicit `seat_games` denominators, and include `roles`/telemetry for roster matrices too.

---

## 3. Proposed deterministic balance framework

Everything in this section is **Proposed** unless labelled otherwise. It reuses the existing engine, `PlayerView`, validated action protocol, `BatchRunner`, `BalanceMetrics`, `BalanceSuite`, `ScenarioProbe`, and release gate; no rules live outside `src/core/` and `src/content/`.

### 3.1 Principles

1. **One rules implementation, one simulation interface.** Humans, bots, solo, coalition, nightly, and release all use the same engine/legal actions. The harness only schedules, measures, and decides; it never reimplements a rule.
2. **Deterministic seeds are experiment IDs; seed banks are replicates.** A replayable seed proves determinism, not balance. Generalization claims require independent banks and/or paired confirmation.
3. **Screen cheaply, confirm deliberately.** Quick/nightly runs generate hypotheses and catch regressions; release acceptance only fails on deterministic invariants, calibrated hard checks, or replicated (confirmed) evidence.
4. **Separate "hard" from "investigation".** Hard checks are few, pre-registered, and calibrated for false-fail; investigation diagnostics are ranked with CIs and never silently block at small n.
5. **Pair before/after on the same seeds, then validate on a fresh bank.** Paired McNemar/paired bootstrap answers "did this change help?"; holdout banks answer "does it generalize?".
6. **Every report is self-describing and diffable.** Content/bot/seed/schema provenance and per-game records make reports comparable to baselines and reproducible later.
7. **No single-bot or single-metric verdict.** Bot coverage is a prerequisite; bot pool sensitivity is checked before declaring a card/Leader item a balance problem. Report effect sizes and CIs, not just pass/fail.

### 3.2 Profiles and tiers (Proposed)

| Tier / profile | Trigger | Formats & sample | Seed banks | Scenario / replay | Target wall time | Blocking behavior | Artifacts |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `smoke` | Every PR (`quality-gate` or a small separate job) | 1v1 only, 1 game per ordered pairing (25 games) | Fixed smoke seed(s) | Scenario probe on; replay 1–2 fixed seeds in-process/fresh process | ≤2 min (current 25-game run + scenario ≈35 s under contention) | **Hard:** completion, 0 errors, invariants, scenario coverage, replay hash equality, report schema valid. No balance pass/fail. | JSON + JSONL + MD (small) |
| `pr` (balance smoke) | PRs touching `src/core/`, `src/ai/`, `src/sim/`, `data/generations/`, `data/decks/`, `data/sim/`; path-filtered | 1v1 faction matrix `g=2` (50 games) + Leader/Doctrine matrices `g=1` (80) = 130 games, or simply 1v1 `g=2` (50) if time-constrained | Dev bank A | Scenario on | ≤5 min | **Hard:** integrity/coverage/replay/bot-op-coverage only. Balance deltas/diagnostics non-blocking (artifact + comment). | JSON + JSONL + MD |
| `nightly` | Scheduled nightly + manual | All 7 formats: 1v1 faction `g=6`, Leader/Doctrine `g=2`, 2v2/3v3/ffa3 `g=6`, ffa4-6 `g=6` = 580 games per bank × 2 dev banks (1,160) | `dev-a`, `dev-b` (independent; hashed derivation) | Scenario on; replay check 2 seeds | ≤30–45 min (shard by format/bank across jobs) | **Hard:** integrity/coverage/replay/bot coverage + regression vs baseline for hard checks. Band diagnostics reported and alerted, not auto-blocking except confirmed regressions. | Full JSON/JSONL/MD + trend diff + baseline comparison |
| `release` (gate) | Release published / `v*` tags / manual | All 7 formats. **Option B (recommended pragmatic):** keep 580-game screen on `confirm-a`; any hard-band failure triggers a pre-specified confirmation run on `confirm-b` (or a targeted larger sample for the failing format/entity). **Option A (statistical):** two independent banks with n≥100/faction etc. (heavier; see §4.1). | `confirm-a` (+ `confirm-b` on failure); never used for tuning | Scenario on; replay check; bot coverage required | Screen ≤30 min; confirmation ≤30–60 min (sharded) | **Hard:** invariants/coverage/replay/sample sufficiency + hard bands confirmed (two-bank same-side or CI exclusion per §3.5). **Manual review:** inconclusive/insufficient sample, confirmed investigation outliers, re-baseline exceptions recorded in `DECISIONS.md`. | Gate JSON/MD, report, diff vs prior release baseline |
| `certify` (optional deeper) | Milestone/release candidate (async) | All formats, 2–3 banks, ≥2,000 games total; bot-pool sensitivity (heuristic + alternative policy) on 1v1 + one team format | `confirm-a/b` + holdout | Scenario on | hours / sharded | Deep hard bands + review; used for M5/M7 certification and major content redesigns | Full artifacts + baseline snapshot |

Exact per-format counts are unchanged from §1.2; profiles are just named parameter sets plus seed-bank selection. A subset run must reproduce the same per-format seeds as the full run (see §3.3).

### 3.3 Seed-bank policy and deterministic derivation (Proposed)

- Replace `start_seed + pod_index * g + gi` and `format_index * 1_000_000` / `+100000` / `+200000` with a pure function, e.g. `BalanceSeeds.seed_for(master_seed, bank_id, format_id, pod_id, game_index)` using 32-bit masked arithmetic (SplitMix32/FNV-1a-style mix of a packed tuple, with fixed unit test vectors and a golden list of seeds per bank). Properties: order-independent formats/subsets, disjoint banks, adjacent master seeds separate cheaply, portable across Windows/Linux.
- Seed banks are declared in `data/sim/seed-banks.json` (or constants in config): e.g. `smoke`, `dev-a`, `dev-b`, `dev-c`, `confirm-a`, `confirm-b`, each with a 32-bit master seed and a comment. Bank IDs are recorded in every report/gate artifact.
- **Bank roles:** `dev-*` for tuning/paired A/B and nightly; `confirm-*` for release acceptance only; never tune against a confirm bank. If a confirm bank is inspected and used to pick a fix, it is burned for that candidate and a fresh confirm bank or bank ID must be used (log this). Default minimum: 2 banks for any generalization claim/release; 1 bank only for smoke/direction.
- Seed-bank reproducibility tests: same bank produces identical JSONL across fresh processes; different banks produce disjoint seed sets; subset `--formats 2v2` produces the same per-game seed/hash as the 2v2 slice of a full run.

### 3.4 Report JSON and per-game records (Proposed)

Keep existing aggregate keys (backward compatible) and add:

```json
{
  "schema_version": 2,
  "generated_at": "2026-12-27T12:00:00Z",
  "tool_version": "balance-report/2",
  "git_commit": "f6d064a...",
  "content_hash": "sha256:...",
  "engine_hash": "sha256:...",
  "bot": {"id": "heuristic", "version": "heuristic/2", "hash": "sha256:..."},
  "godot_version": "4.8.stable",
  "profile": "release",
  "seed_bank": {"id": "confirm-a", "master_seed": 20261227, "derivation": "balance-seeds/v1"},
  "options": {"games_per_pairing": 6, "games_per_leader": 2, "games_per_doctrine": 2, "max_actions": 2000, "formats": ["1v1", "..."]},
  "duration_seconds": 0,
  "shard": {"index": 0, "count": 1},
  "formats": {
    "1v1": {
      "faction_matrix": {
        "games_requested": 150, "games_completed": 150, "games_finished": 150,
        "unfinished": 0, "draws": 0, "errors": [],
        "turn_stats": {"mean": 0, "median": 0, "p90": 0, "max": 0, "stdev": 0, "histogram": {}},
        "end_reasons": {"life_zero": 0, "empty_deck_draw": 0, "draw": 0, "max_actions": 0},
        "deck_out_games": 0, "deck_out_rate": 0.0,
        "seat_first_counts": {"0": {"first": 0, "second": 0}},
        "factions": {"commerce": {"games": 60, "wins": 0, "losses": 0, "draws": 0, "seat_games": 60}},
        "matchups": {"commerce_vs_government": {"games": 12, "decided": 12, "seat0_wins": 0, "seat1_wins": 0, "draws": 0, "turns": {}, "order_balance": {}}},
        "cards": {"com_card_04": {"drawn": 0, "games_drawn": 0, "played": 0, "games_played": 0, "wins_when_played": 0, "losses_when_played": 0, "draws_when_played": 0, "play_rate": 0.0, "win_when_drawn": null, "delta_vs_faction": null, "sample_status": "eligible|low_sample|never_played", "in_starter_deck": true}}
      }
    }
  },
  "analysis": {
    "flags": [{"id": "faction_win_rate:1v1:commerce", "severity": "investigation|hard", "format": "1v1", "entity": "commerce", "metric": "non_mirror_win_rate", "value": 0.8, "ci95": [0.49, 0.94], "n": 10, "target": [0.45, 0.55], "rule": "ci_exclusion", "status": "pass|fail|inconclusive"}],
    "summary": {"hard_failures": 0, "investigations": 0, "inconclusive": 0}
  },
  "games_file": "games.jsonl"
}
```

Per-game JSONL (`games.jsonl`, optional but default on for nightly/release and required for paired diffs): one object per scheduled game: `seed`, `bank_id`, `format`, `pod_id`, `game_index`, `seats` (faction, leader, doctrine, team), `first_player_seat`, `winner_seat`, `winning_seats`, `winner_team`, `is_draw`, `end_reason`, `turns`, `actions`, `state_hash`, `error` (if any), and optionally per-seat telemetry/card events. Keep scenario probe in its own file (already written as `scenario-probe.json`) with a checksum reference in the main report rather than embedding it twice. Add `data/schemas/balance-report.schema.json` + a `jsonschema` test and fixture; validate gate config/artifact too.

### 3.5 Gate architecture (Proposed)

**Requirement kinds:** keep the existing evaluator kinds and add:
- `determinism_replay`: rerun fixed seeds/actions, require identical state hash/event summary (hard).
- `bot_coverage`: every closed-vocabulary effect op has an explicit scoring/targeting branch or documented neutral decision; assert in unit tests plus report "ops played/never played" diagnostics (hard, test-level).
- `deck_out_rate`: max fraction of games with any empty-deck elimination per format (hard if >5%, investigation if >2%).
- `game_length_distribution`: extend `avg_turns` with `median`/`p90`/`max` constraints and turn histogram presence (mean band hard, p90/outlier investigation until baseline calibrated).
- `unplayed_card_rate` / `card_play_rate`: diagnostic requirement (investigation) for cards in starter decks; also make scenario coverage compare against the **closed schema vocabulary** (not content-derived lists), with explicit unused-op/trigger/scope/duration diagnostics.
- `faction_win_rate`, `matchup_win_rate`, `team_win_rate`, `first_player_win_rate`, `roster_win_rate`, `card_win_rate`: add fields `severity` (`hard` or `investigation`), `statistical_mode` (`point`, `ci_exclusion`, `two_bank_same_side`), `min_games`, `min_banks`, `alpha`, and optional `confirmation_required`. For `two_bank_same_side`, pass if not outside the band in the same direction in both banks (or pooled outside with both banks agreeing); else fail/confirm.

**Decision rules:**
- Hard band failure rule (recommended default for release): a single-bank point estimate outside a band is a **screen trigger, not an auto-fail**. Fail hard only if (a) the same direction occurs in a second independent bank or a pre-specified confirmation run (`two_bank_same_side`), or (b) a pre-agreed CI-exclusion rule is met on pooled/adequate samples (e.g., pooled 95% Wilson CI lies entirely outside the band with both banks agreeing). If the point is outside on bank A but does not reproduce on bank B, or the CI overlaps and the second bank is inside → `warn_investigation` (not blocking). If n is below the requirement's `min_games` → `inconclusive` (release cannot pass without explicit disposition/re-run; never silently pass).
- For `two_bank_same_side` and `ci_exclusion`, `min_games` applies to each included bank; if any required bank is below `min_games` the requirement is `inconclusive` (not pass, not hard fail) and must be topped up or explicitly dispositioned. The requirements evaluator should emit the exact per-bank counts (`n`, `decided`, `wins`) in details so the disposition is auditable.
- CI-exclusion alone is rigorous but needs large n to detect 5–10 pt breaches (see §2.2: ~700+ games to distinguish 60% vs 65%); two-bank same-side point confirmation is the practical compromise for the current 580-game budget. It keeps false-fail low (e.g., for 40–60 at n=48/bank, a truly 50% faction lands outside the same side on both banks ~1.9% per faction, ~9% family-wise; with n=100/bank it is ~0.06% per faction) while detecting clear outliers (true 65%: ~80% per bank; two-bank ≈63%; pooled/CI confirmation increases this). **This trade-off is an Unresolved designer decision** (§5).
- Investigation flags are ranked by standardized effect `|z| = |p_hat - target| / SE` with Benjamini–Hochberg FDR or `|z| >= 3`; never auto-fail. Minimum n for even a flag: faction ≥40 (1v1) / ≥24 (FFA), matchup ≥24 per pair, Leader/Doctrine ≥16 per entry per format (or pooled rotation), card ≥25 decided when-played games and ≥25 drawn games. Below that, status is `inconclusive` (with CI still shown).
- **Hard vs investigation default assignment (Proposed):** hard = simulation integrity, determinism/replay, scenario/closed-vocabulary coverage, bot op coverage, sample sufficiency, 1v1/team/FFA faction seat bands (wide enough / confirmed), 1v1/team matchup band 30–70 **confirmed**, team composition 30–70 confirmed, first-player bands (release 1v1 40–60; teams 40–60; FFA 1/N±15–18 pts), game-length mean bands, deck-out >5%, extreme Leader/Doctrine 20–80 confirmed at n≥24/bank. Investigation = P-12 tighter targets (45–55, 35–65, 48–55), Leader/Doctrine 30–70 at n=8, card 25–75/FFA card ±22 at small n, mechanic counters, play-rate/card skew, unplayed cards, team/FFA card bands.
- **Artifacts/exit codes:** gate JSON adds `status: pass|pass_with_review|fail|error`, `mode`, `report_meta`, `requirements[]` with `status` and `severity`, `failed_required`, `inconclusive`, `warnings`. Keep CLI compatibility: exit **0** = all required hard checks pass (warnings/investigations may exist; `--strict` can fail on warnings), **1** = one or more required hard checks fail or report/simulation cannot run, **2** = invalid arguments/config/tool error (argparse already uses 2). The existing `ok` field remains `true` only when no required failures. `render_gate_markdown` shows separate Hard / Investigation / Inconclusive sections and the exact next command for a confirmation run.
- **Shared stats module:** move `wilson`, `rate_ci`, band/CI rules into one Python module (`tools/balance_stats.py`) used by `balance_report.py`, `balance_report_render.py`, and `balance_gate.py`; fix the matchup draw-denominator bug; report CI in JSON for every rate.

### 3.6 Baseline snapshots, diagnostics, and trend tracking (Proposed)

- **Baseline artifact:** a compact, reviewable summary committed at e.g. `data/sim/baselines/gen01-<label>.json` (schema_version, git commit, content/engine/bot hashes, seed bank IDs + master seeds, profile, per-format primary metrics with n/CI, gate requirement statuses, known accepted exceptions). Generated by `balance_report.py --write-baseline <path> --summary-only`; updated by a normal reviewed commit when content/bot changes are intentional, with rationale in `DECISIONS.md`/balance changelog. Full per-game JSONL stays in CI artifacts/gitignored `reports/`.
- **Baseline invalidation:** any change to content, engine rules, bot policy/weights, or seed derivation changes hashes; diff tooling refuses to label a comparison "regression" across changed hashes and labels it "new baseline required / candidate change".
- **`tools/balance_diff.py`:** compare two reports (and optional paired JSONL): per-format/entity deltas with CIs, paired McNemar/paired bootstrap when seeds align, changed flags list, primary metric table; exit non-zero for confirmed regression thresholds (e.g., primary metric worse than baseline by ≥ max(3 pts, 2×SE) on both banks, or new hard failure).
- **Nightly alerts:** new hard failure; determinism/replay mismatch; new deck-out >2% or game-length p90 shift; a primary metric moving >3 pts (or 2×SE) vs baseline on both banks; new replicated investigation outlier; bot play-rate collapse for a card/Leader; bot coverage regression; runtime > budget. Alerts include report/JSONL paths and reproduction command.
- **Trend view:** a small generated Markdown/JSON table in artifacts (optionally `docs/balance/trend.md` if designer wants it committed) of release baselines over time: faction rates ±CI, matchup spread/cycle count, first-player, length median/p90, deck-out %, bot version, gate result. Because content and bot change, trend lines are annotated with baseline IDs and must not be read as one continuous balance scale across redesigns.

### 3.7 Paired tuning workflow and acceptance criteria (Proposed)

For a content/card/Leader/Doctrine number change or balance-affecting rule change:

1. **Pre-register:** state the change, the one primary metric it targets (e.g., "Underworld non-mirror win rate" or "Commerce vs Government matchup" or "1v1 game p90"), the predicted direction, and expected side effects (other factions/teams). Record in the PR or `docs/balance/changelog.md`.
2. **Baseline:** run the affected profile on dev bank(s) `dev-a` (and `dev-b` if claiming generalization) with per-game JSONL; capture baseline summary hash.
3. **Candidate:** apply the change; run the **same seeds/pods** on the same bank(s). If bot policy changed, establish a new bot baseline first (paired comparison is invalid across bot changes for "card change"; report old-vs-new-bot separately).
4. **Paired analysis:** `balance_diff.py --paired` produces McNemar `b/c`, delta + CI, paired turn/length delta; report per affected faction/matchup plus overall. Require enough discordant pairs before claiming improvement (e.g., ~155 pairs for a 10-pt delta at q=0.2, ~626 for 5 pts); if discordant pairs are too few, call it **inconclusive** and expand the bank rather than claiming a win. Never use "no detectable change on 50 seeds" as proof of no effect when baseline is saturated (see §2.5).
5. **Holdout validation:** freeze candidate, run on `confirm-a` (or `dev-c` not used for choosing the fix); accept only if direction replicates and no hard check regresses. If it fails to replicate, classify as seed/noise or bot artifact and do not merge as a balance improvement.
6. **Guardrails:** no new hard failure/inconclusive required check; no faction/team pushed out of a hard band; no new confirmed investigation outlier without disposition; no increase in deck-out/stall; all matchups touched by the change are shown (including second-order shifts, e.g., starter analysis showed improving Underworld pushed Commerce/Government down).
7. **Acceptance checklist for merging a content/rule change:** content validation + cost check (`card_cost.py --check`) + scenario coverage (`tools/scenario_probe.gd` via CI/tests) + card/Leader/Doctrine rules tests + deterministic replay; paired evidence recorded; baseline updated if intentional; docs (`GAME_RULES.md`/`DECISIONS.md`/`cards` site check) updated where behavior/rules changed. A pure rules refactor with no intended balance effect must still pass smoke + paired quick (same dev seeds) with no new hard failure; unexpected balance movement triggers the full workflow.
8. **Goal/stop rule:** "balanced enough" for release = all hard checks pass on confirmed evidence, required sample satisfied, all investigation items either cleared, accepted, or explicitly dispositioned by the designer/owner, and no unresolved P0 measurement defects (bot op coverage, determinism). It is not "zero flags".

### 3.8 Starter, solo, and coalition plug-in without parallel rules (Proposed)

The starter/solo/coalition design (`docs/singleplayer-progression-design.md`, P-17/U-14, `docs/starter-deck-balance-analysis.md`) is **Proposed** and not implemented in `src/core/`/`data/formats/` yet; its measures must plug into the same harness once format/progression data exists (Phase 4, after designer decisions and M4/M5 ordering per `AGENTS.md`).

- **Format registry, not parallel rules:** add a `FormatSpec`/deck-source field to `BalanceFormats` (or a small registry): `format_id`, `player_count`, pod generator, seat construction, `deck_source` ("starter" default, or preset list such as `solo_starter` decks), roster rotation policy. `BatchRunner`/`DeckValidation`/`MatchSetup` stay authoritative for deck legality; no balance-harness overrides of rules or deck caps. `solo_starter` (40 cards, 8 copies of five tier_1 cards, tier_1 cap 40) must exist in `data/formats/`/`DeckValidation` before starter simulation uses it for real; until then any simulation must explicitly label the temp legality assumption (as the starter analysis did).
- **Starter round-robin:** reuse `BalanceFormats`/`BalanceSuite` with all five starter presets (default `_leader_1`/`_doctrine_1` or the designer-approved exception, e.g. SD-U4), all 25 ordered pairings (20 cross + 5 mirrors), both seat orders, rotated first seat, same seed derivation/JSONL/report schema. Profiles: starter quick (screen) and starter release (two-bank certification at the sample sizes agreed in SD-U6; starter analysis §6.2 proposes 40 games/pairing quick and 100/pairing release — note those are 1,000 and 2,500 games, ~17–40 min even before sharding, so plan sharding or a screen+confirmation approach). Metrics: starter faction non-mirror rate, matchup matrix + cycle diagnostic, first-player/mirror, length distribution, deck-out rate, card play-rate/win metrics with intent-to-treat fields, Leader/Doctrine 30–70. Bands from starter analysis §6.1 remain Proposed pending SD-U6; default alignment with P-12/release is recommended rather than a second incompatible threshold set.
- **Solo ladder:** data-driven from progression nodes: for each faction track and step `n`, simulate node preset vs player auto-deck at `k = n-1` unlocks (same default Leader/Doctrine/deck rules), seeded, heuristic vs heuristic (or later declared bot tier). Report per-node player win share with CI, per-track escalation trend (e.g., Spearman rank or difference between step 1 and 5), and flag steps outside a sanity band (e.g., 35–65%) for human/designer review; exact target first-clear rate is an **Unresolved** designer question (SP-Q items/U-14). No hidden seed/difficulty rigging; bot tier/deck preset recorded per node. Do not reuse competitive faction-parity bands as solo-step pass/fail.
- **Coalition matrix:** when M4 coalition content/presets exist, add all 20 ordered coalition presets (A primary + B secondary) to a dedicated round-robin or subset matrix: every ordered pairing legal under Standard, aggregate win rate with CI, matchup matrix, order-reversal contrast (`A+B` vs `B+A` win rate difference with CI; non-degenerate = neither ordering collapses outside hard band and difference is explained/acceptable), card/mechanic telemetry for dual-faction cards separately. All reuse the same report schema, seed derivation, gate kinds, and baselines.

### 3.9 Implementation plan mapped to files and CI (Proposed)

| Phase | Scope | Files / touchpoints | Tests / docs |
| --- | --- | --- | --- |
| **0. Measurement truth** (1–2 days, highest ROI) | Bot op coverage for tokens/shield/debt/pin/recover; end reason + deck-out + elimination reason counters; turn/action histograms; card drawn/play-rate/intent-to-treat fields; report metadata + schema_version + hashes + duration; per-game JSONL; fix renderer matchup denominator; shared `tools/balance_stats.py` | `src/ai/heuristic_bot.gd`; `src/sim/balance_metrics.gd`, `balance_suite.gd`, `batch_runner.gd`; `tools/balance_report.gd`, `balance_report.py`, `balance_report_render.py`; new `tools/balance_stats.py`; `data/schemas/balance-report.schema.json` (new) | Bot scoring tests per op (iterate closed op set); telemetry tests for end reasons/deck-out/histograms; report schema + fixture test; deterministic JSONL replay test; update `TESTING.md` §7.2/§7.3. **Re-baseline after bot fix.** |
| **1. Seed banks, paired diff, baselines** (2–4 days) | Hashed seed derivation; bank IDs; order-independent formats/subsets; `balance_diff.py` (paired McNemar/bootstrap + report diff); compact baseline writer; baseline directory/config | new `src/sim/balance_seeds.gd` (+ unit vectors test); `BalanceSuite` seed calls; `tools/balance_diff.py` (new); `tools/balance_report.py` (`--bank-id`, `--seed-bank`, `--games-jsonl`, `--write-baseline`); `data/sim/seed-banks.json` (new) | Seed derivation golden tests; subset==full-slice seed/hash test; diff unit tests (paired/unpaired, draws, no-change, regression); README in `data/sim/baselines/` |
| **2. Gate v2** (2–4 days) | `severity`, `statistical_mode`, `min_games`/`min_banks`, `inconclusive`, confirmation on fail, new kinds (`determinism_replay`, `bot_coverage`, `deck_out_rate`, `game_length_distribution`, closed-vocabulary scenario coverage); separate hard/investigation/inconclusive rendering; exit codes + JSON status; shared stats; recalibrate config | `tools/balance_gate.py`; `data/sim/release-requirements.json` (`schema_version: 2`); `tools/balance_report_render.py`; `tools/tests/test_balance_gate.py`; `src/sim/scenario_probe.gd` (closed vocabulary comparison); `tools/validate_content.py` if schema counts change | Tests for each mode (point/CI/two-bank/confirmation/inconclusive), false-fail regression cases using generated null data, fixture reports; update `TESTING.md` §7.3/§7.5, `DECISIONS.md` P-12/I-27 notes |
| **3. Profiles, sharding, CI workflows** (2–4 days) | `smoke`/`pr`/`nightly`/`release` profiles; format/bank sharding + merge script; path-filtered PR smoke job (non-blocking on balance); nightly workflow; release workflow uses confirm-a/confirm-b, timeout/sharding, artifact retention | `tools/balance_report.py` (`PROFILES`); new shard/merge helper in Python or Godot (`--shard-index/--shard-count` or per-format jobs); `.github/workflows/balance-gate.yml`; new `.github/workflows/balance-nightly.yml`; optionally `ci.yml` step or separate `balance-pr.yml` | Workflow YAML lint/manual dispatch tests; merge determinism test (shards == single run bytes); docs `TESTING.md` §3.2/§9, `docs/playtest-guide.md` commands |
| **4. Starter / solo / coalition** (after designer decisions + content/format foundation) | `solo_starter` format + FormatSpec/deck-source registry; starter round-robin profile/CLI (`tools/starter_balance.py` or `--profile starter`); solo ladder simulation; coalition preset matrix; shared schema/seed/gate | `data/formats/solo_starter.json` (once accepted), `data/decks`/progression data; `src/sim/balance_formats.gd`, `balance_suite.gd`; `tools/starter_balance.py`; `tools/solo_balance.gd`/`.py`; `tools/coalition_balance.py` or unified suite; tests | Starter legality/coverage tests; deterministic starter/solo metatests; docs updates to `singleplayer-progression-design.md`, `starter-deck-balance-analysis.md`, `TESTING.md`; record decisions in `DECISIONS.md` |

Ordering note: Phase 0's bot coverage and Phase 1/2's report/gate scaffolding are independent of designer balance thresholds and are safe to implement first; Phase 4 depends on designer acceptance of `solo_starter`/P-17 and M4 content, so do not start it before those decisions.

---

## 4. Concrete implementation recommendations (thresholds, samples, commands)

### 4.1 Recommended sample sizes and thresholds (Proposed; calibrate at implementation)

**Stat computation (all reports):** Wilson 95% CI for every binary proportion (win/share/elimination/deck-out rate); for non-binary means (turns, actions) report mean, median, p90, max, stdev and histogram; show n and CI/percentiles in JSON and Markdown. Gate checks use `n_decided` (exclude draws from win-rate denominator) and explicitly report draw counts.

**Recommended target operating characteristics for hard bands:** false-fail at the center of the band ≤ ~1–2% per primary check (family-wise ≤ ~5–10%), and ≥80% power against an outlier ~10–15 pts beyond the band edge—**choose n or confirmation to meet this rather than assuming it**.

| Metric (format) | Proposed hard band | Required sample per entry | Decision mode | Investigation target / notes |
| --- | --- | --- | --- | --- |
| 1v1 faction non-mirror | 40–60% | n≥150 per faction (g≈19/pairing, 475 games) for single-bank point; **or** screen n=48/bank + confirm bank (n≥96 pooled or g=12) | Point on adequate n or two-bank same-side; fail only if confirmed | 45–55% (P-12) as diagnostic; CI shown |
| 1v1 unordered matchup | 30–70% | n≥40–48 per unordered pair for screening confidence; targeted confirmation +100 games on any pair outside 35–65 | Confirmed point (screen n=12 + targeted confirm) | 35–65% (P-12); cycle/spread diagnostic; do not claim balance from aggregate alone |
| 2v2/3v3 team composition | 30–70% | n≥40 per team for hard; screen n=12 + confirm | Confirmed point | 35–65% diagnostic; also rotate seats/first player |
| 2v2/3v3 faction seat | 40–60% | n≥150 per faction or two-bank confirm | Confirmed | same |
| 1v1 first player | **40–60%** hard (recommended change from 45–55% at n=150) | n≥150; 45–55% hard needs n≥371 (5% false-fail) / 651 (1%) | Point with n≥150 or CI confirmation | 48–55% P-12; mirror first player 40–60 with n≥60–100 (release currently 30; treat as diagnostic until enlarged) |
| Team first player | 40–60% | n≥120–150 decided (currently 60) | Point/two-bank | 48–55% diagnostic; rotate first seat across all seats |
| FFA faction seat | 1/N ±18 pts | n≥30–40 per seat (current 24–36 is near 5% false-fail) | Point | Fair-share; note ±18 pts around 1/6 has a mathematically negative lower bound — document as rate ≤ 34.7% or floor at 0 |
| FFA first seat | 1/N ±15 pts | n≥30–60 (current) | Point | Keep |
| 1v1/team Leader & Doctrine | **20–80% hard** at n≥24/bank (2 banks); 30–70% investigation | n≥24 per entry/bank; 30–70% hard would need ~50–60/entry | Confirmed hard only at 20–80; otherwise diagnostic + confirmation on flagged entry | 30–70% diagnostic; 1v1 roster matrices currently n=8 → cannot be hard; either enlarge g_leader/doctrine (e.g., 4–6 → 16–24 games) or keep diagnostic |
| FFA Leader & Doctrine | 1/N ±25 pts | n≥18–24 per entry | Investigation/diagnostic | Current 12–18 games; do not auto-fail |
| Card when played (1v1/team) | 15–85% hard confirmed at n≥30; 25–75 investigation | n≥30 decided/games played for hard; all 50 cards reported with `sample_status` | Confirmed extreme only; otherwise diagnostic ranking with within-faction delta | Intent-to-treat metrics (drawn/played/play rate/win when drawn); no gate from unplayed; bot play-rate review if <2% play rate with ≥50 draws |
| FFA card | 1/N ±22 pts | n≥25–30 per card for any gate; currently 8 | Diagnostic only | Report CI; no hard card gate at n=8 |
| Game length | mean: 1v1 8–16 turns; teams/FFA 4–12 rounds; p90/max caps TBD from baseline (proposal: investigate >20 turns 1v1 / >15 rounds others; hard max only if repeated stalls) | n≥40 per format (current 30–150) | Mean hard; distribution diagnostic until calibrated | Track median/p90/histogram; stall counter |
| Deck-out | hard >5% of games in any format/bank; investigate >2% cross or >5% mirrors | n≥40; report by format/faction/team | Hard after first baseline calibration | `end_reasons`, per-seat elimination reason, `empty_deck_draw` vs `empty_deck` |
| Unplayed cards | no card in a starter deck drawn ≥50 times with 0 plays without bot/play-rate review | n≥50 draws | Diagnostic/manual review | Catches bot blind spots |
| Bot op coverage | 100% of closed-vocabulary ops with explicit scoring/neutral test; 0 unexpected unsupported ops | unit test + release report | Hard | Prerequisite for balance certification |
| Scenario coverage | 100% content items + 100% closed vocab exercised (schema-defined, not content-derived) | probe | Hard | Unused ops listed as diagnostics |

**Affordable release options (Unresolved choice for designer):**

- **Option B (recommended):** current 580-game release screen on `confirm-a`; keep the hard bands calibrated with `two_bank_same_side` confirmation only for failures (run a confirmation bank or targeted larger sample on the failing format/entity; e.g., a second 1v1 matrix at g=12 for a failing faction/matchup group). Common path stays ~10–15 min; failing path adds confirmation time. Re-baseline release requirements to mark Leader/Doctrine 30–70 and sub-25-game card/FFA-card checks as investigation, making hard checks the calibrated subset.
- **Option A (statistical, heavier):** two banks at n≥100–150/faction for 1v1 and team formats, n≥40/pair for matchups, n≥50/Leader for Leader/Doctrine; roughly 1,500–2,500+ games per release, requiring sharding/parallel CI jobs and a raised timeout. Reserve for `certify`/milestone gates until runtime is solved.
- **Option C (not recommended):** keep the single 580-game bank and continue point-estimate gates at current n; results will keep false-failing healthy builds (~61% for 1v1 factions, ~97% for Leader matrices) and cannot distinguish subtle improvements.

### 4.2 Proposed commands (current vs future)

Current commands remain unchanged; new flags/commands below are **Proposed and not yet implemented**:

```bash
# Current (snapshot)
python tools/balance_report.py --profile quick --seed 1 --out-dir reports/balance
python tools/balance_gate.py --profile release --out-dir reports/balance-release
python tools/balance_gate.py --report reports/balance/balance-report.json --out-dir reports/balance-gate

# Proposed after Phases 0–2 (names illustrative; keep old CLI compatible)
python tools/balance_report.py --profile smoke --seed-bank smoke --out-dir reports/balance-smoke
python tools/balance_report.py --profile pr --seed-bank dev-a --out-dir reports/balance-pr
python tools/balance_report.py --profile nightly --seed-bank dev-a --games-jsonl reports/balance/dev-a/games.jsonl --out-dir reports/balance/dev-a
python tools/balance_report.py --profile nightly --seed-bank dev-b --games-jsonl reports/balance/dev-b/games.jsonl --out-dir reports/balance/dev-b
python tools/balance_diff.py --before reports/balance/base --after reports/balance/cand --out-dir reports/balance/diff
python tools/balance_gate.py --profile release --seed-bank confirm-a --confirm-on-fail --confirm-bank confirm-b --out-dir reports/balance-release
python tools/balance_report.py --profile nightly --seed-bank dev-c --write-baseline data/sim/baselines/gen01-<label>.json --summary-only

# Proposed starter/solo/coalition after Phase 4 prerequisites
python tools/starter_balance.py --profile starter-quick --seed-bank starter-a --out-dir reports/starter
python tools/solo_balance.py --profile solo-ladder --seed-bank solo-a --out-dir reports/solo
python tools/coalition_balance.py --profile coalition --seed-bank dev-a --out-dir reports/coalition
```

### 4.3 Config sketch for `release-requirements.json` v2 (Proposed)

```json
{
  "schema_version": 2,
  "status": "Proposed",
  "profile": {"formats": ["1v1","2v2","3v3","ffa3","ffa4","ffa5","ffa6"], "games_per_pairing": 6, "games_per_leader": 2, "games_per_doctrine": 2, "max_actions": 2000, "bot": "heuristic", "seed_bank": "confirm-a", "confirm_bank": "confirm-b"},
  "requirements": [
    {"id": "faction_win_rate", "kind": "faction_win_rate", "format": "1v1", "severity": "hard", "statistical_mode": "two_bank_same_side", "min": 0.40, "max": 0.60, "min_games": 40, "min_banks": 2, "description": "1v1 non-mirror faction win rate within 40-60% on confirmed evidence."},
    {"id": "leader_win_rate", "kind": "roster_win_rate", "format": "1v1", "matrix": "leader_matrix", "severity": "investigation", "statistical_mode": "ci_exclusion", "min": 0.30, "max": 0.70, "min_games": 8, "description": "Leader win rates are diagnostic at n=8; confirm before action."},
    {"id": "deck_out_rate", "kind": "deck_out_rate", "format": "1v1", "severity": "hard", "max_rate": 0.05, "min_games": 40},
    {"id": "game_length_p90", "kind": "game_length_distribution", "format": "1v1", "severity": "investigation", "unit": "turns", "max_p90": 22, "min_games": 40}
  ]
}
```

`determinism_replay`, `bot_coverage`, `scenario_coverage` remain mandatory hard checks independent of the statistical bands. The schema/config validator should reject unknown kinds/modes and require `min_games` consistent with `statistical_mode` (e.g., `two_bank` needs `min_banks: 2`).

---

## 5. Classification summary: Proposed vs Unresolved

**Established / Accepted inputs (unchanged):** deterministic seed replay and engine RNG (E-23/I-14); same validated action protocol and `PlayerView` for bots/sim (E-20); no rules in sim/UI/AI; release gate requirement and release workflow (I-27); M5 test requirement includes simulation reproducibility, balance report snapshots, regression tests (TESTING §5); bot heuristic policy is provisional (P-13); P-12 guardrails are **Proposed**; `docs/singleplayer-progression-design.md` (P-17/U-14) and starter analysis package are **Proposed**; I-48 core mechanics are **Proposed** pending designer confirmation.

**Proposed by this spike (safe to implement behind config; no new rules):**
- P0 fixes: bot op coverage for all 5 new ops + coverage test; end-reason/deck-out telemetry; game-length distributions; report metadata (`schema_version`, hashes, bot version, duration, seed bank); per-game JSONL; shared stats module + renderer bug fixes; closed-vocabulary scenario coverage; card drawn/play-rate/intent-to-treat fields; unplayed-card diagnostic.
- Seed-bank policy: hashed `seed_for(...)`, named banks, dev vs confirm separation, no adjacent-seed reuse, format-order independence; baseline summary storage + invalidation on hash change.
- Profiles `smoke`/`pr`/`nightly`/`release`/`certify`; sharding; PR smoke non-blocking on balance; nightly alerts; release screen+confirmation (Option B) or two-bank Option A.
- Gate v2: `severity`, `statistical_mode` (`point`/`ci_exclusion`/`two_bank_same_side`), `inconclusive`, hard vs investigation assignment, confirmation stage, statuses/exit codes, shared Wilson CI evaluation; new requirement kinds (`determinism_replay`, `bot_coverage`, `deck_out_rate`, `game_length_distribution`).
- Calibration proposals in §4.1: 1v1 first-player hard 40–60 (45–55 investigation); Leader/Doctrine hard 20–80 at n≥24/bank (30–70 investigation); card hard only confirmed extremes at n≥30 (25–75 investigation); FFA card diagnostic; deck-out >5% hard/2% investigation; mean length bands + p90 diagnostics; min-n thresholds for flags; FDR/z-ranking for diagnostics.
- Paired workflow: pre-register → same-seed paired A/B (McNemar/paired bootstrap) → holdout confirmation → guardrails → acceptance checklist; evidence recorded with baseline/changelog.
- Starter/solo/coalition plug-in via FormatSpec/deck-source registry, `solo_starter` legality in real format data, starter round robin, solo-ladder per-node CI/trend, coalition ordered matrix; no parallel rules.
- Bot pool sensitivity at nightly/certify; bot source/hash recorded; re-baseline after bot changes.

**Unresolved — designer input needed (do not treat recommended numbers as final):**
- **U-B1 (P-12/U-07):** Are 45–55% faction, 35–65% matchup, 48–55% first-player still the desired **investigation targets**, and what are the final **hard release bands**? Should hard bands be widened (e.g., first-player 40–60, Leader/Doctrine 20–80) or sample sizes raised to keep tighter bands?
- **U-B2:** Release gate blocking policy: Option B (580-game screen + confirmation on failure, recommended) vs Option A (two-bank statistical certification, heavier) vs keeping single-bank 580 gates; what false-fail rate is acceptable and is an explicit `inconclusive`/manual-review release state allowed? Who signs off on re-baselines?
- **U-B3:** Runtime budget per tier (PR smoke, nightly, release, certify) and whether CI minutes/timeouts can be raised or sharded; is a nightly job (and PR path-filtered smoke) approved?
- **U-B4:** Bot authority: is fixing `HeuristicBot` op scoring + requiring 100% op coverage a prerequisite for release certification? Is a second/alternative bot policy required at release, or only nightly/certify? (overlaps P-13/U-09 bot tiers.)
- **U-B5:** Is deck-out a hard release metric (and at what threshold/length quantile caps), or a diagnostic? Should FFA/solo deck-out differ from 1v1?
- **U-B6:** Leader/Doctrine/card measurement budget: should release spend substantial extra games to measure them (e.g., g_leader=4–6), or keep them diagnostic and accept that 1v1 Leader/Doctrine balance is only screened?
- **U-B7:** Starter/solo/coalition balance thresholds and sample sizes (existing SD-U1..SD-U8, SD-U6, U-14/SP-Q items; solo step win-share targets, first-clear expectations, coalition order-reversal tolerance). These remain owned by the starter/solo design docs until accepted; this framework only supplies measurement.
- **U-B8:** Baseline commit policy: commit compact baseline summaries in `data/sim/baselines/` (recommended) vs artifacts only; who approves baseline updates?
- **U-B9:** Whether to make intentional balance exceptions part of the release gate artifact (with issue/decision link) or require requirement re-baseline commits.

**Implementation choices (not designer decisions):** hash function/seed layout and bank IDs; exact JSON field names/schema file; per-game JSONL format; sharding/merge mechanics; SQLite/CSV/HTML extras (defer; JSON+JSONL+MD is sufficient); whether report embeds or links scenario probe; choice of paired bootstrap vs permutation implementation; CI job decomposition; helper module names.

---

## 6. Risks, limitations, and what this spike did not do

- **Snapshot-specific numbers.** All empirical numbers come from commit `f6d064a` content, current `HeuristicBot`, and seed 1/1000/20261226 under heavy parallel-agent CPU contention. Other agents are editing `main`; content/bot changes invalidate comparisons. The release run's outcome is one bank, not a verdict on balance.
- **Bot blind spot distorts current evidence.** The five unscored ops mean today's card/faction numbers for token/shield/debt/pin/recover content are incomplete; bot artifact and content power cannot be separated until scoring + tests land. Quick 1v1 evidence (token ops never set; cheap military units processed 20+ times) is a direct symptom.
- **Binomial independence approximation.** CI/power/family-wise numbers assume independent games per entry; real games share bots, decks, factions, pods, and seed structure, so per-entity Wilson CIs are optimistic for correlated entities and requirement-level false-fail simulations are approximations (1v1 faction false-fail uses an explicit fair round-robin simulation; others use independence bounds). Use cluster/seed-bank bootstrap once per-game JSONL exists; treat reported CI widths as lower bounds on uncertainty when effects are shared across games.
- **Deterministic seeds:** one seed bank is a finite, fixed sample. Repeated tuning on the same seeds overfits; adjacent seed integers overlap almost completely today. The framework's proposed hashed multi-bank/holdout policy fixes this but is not yet implemented.
- **Runtime measurements are contention-inflated and the release run did not finish.** Quick (241.5 s / 150 games), paired runs (168–258 s / 65–85 games), and the release attempt (>34 min wall, 1,242 CPU s, terminated unfinished) occurred while 12–19 other Godot simulation processes shared 12 logical CPUs. Quiet-machine timings will be lower, but the observed CPU time and quick extrapolation (~15–16 min for 580 games) mean the release gate has little headroom under its 30-minute workflow timeout, and increasing sample sizes without sharding will not fit. CI runner single-core performance may differ from this Windows machine.
- **Paired experiment scope is tiny:** 30–50 seeds, one seat order, one bot, one content tweak on one closer matchup plus the industry-vs-military baseline; it demonstrates determinism, harness pitfalls, and the mechanics of paired analysis, not general variance-reduction factors or balance conclusions.
- **Unresolved designer targets:** recommended bands/sample sizes are Proposed defaults, not accepted final rules; P-12 and starter/solo targets remain open. Do not silently convert them to Established.
- **Not done:** no game/content/tool/test/workflow file in `main` was modified; no full `standard`/`full` profile runs; `tools/ci.py` was not run (no implementation change); no sharding/merge prototype; no starter/solo/coalition harness prototype (only design/handoff); no schema JSON written.
- **Temporary worktree artifacts (discardable):** `tools/_spike_paired.gd` was temporarily created in the worktree for the paired prototype and deleted after the runs (worktree `git status` is clean); `.godot/` import cache created by `--import` is gitignored; no tracked file in the worktree was modified. All other scripts/output live under `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_metrics_probe` (Appendix A).

---

## Appendix A — Spike runs, scripts, and artifacts (all temporary; none committed)

Repository/worktree: `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_metrics` (detached at `f6d064a`). One-time `godot --headless --path . --import` populated `.godot/` (gitignored). No tracked worktree files were edited. Deliverable written to `C:\Users\Andrew\iron-charter\docs\balance-spikes\metrics-and-framework.md` only.

Tools/binaries:
- Python: `C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe` (3.13.9)
- Godot: `C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe`
- Temp directory: `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_metrics_probe\`

Runs:
1. **Quick profile full** (seed 1, heuristic, all 7 formats, scenario on): `python tools/balance_report.py --profile quick --seed 1 --out-dir <temp>\quick`. Result: exit 0; 150 games, 0 errors, scenario 91/91 abilities, 17/17 ops; **241.5 s**; outputs `quick/balance-report.json` (476,227 bytes), `quick/balance-report.md` (111,660 bytes). 1v1 `factions` counts (all games incl. mirror): commerce 8-2, industry 7-3, military 6-4, government 3-7, underworld 1-9; non-mirror (gate metric): commerce 7-1, industry 6-2, military 5-3, government 2-6, underworld 0-8; first player 15/25; mirror first 5/5; leader/doctrine first 26/40 each; 3v3 first player 2/10; 34 provisional flags total.
2. **1v1 smoke** (`--formats 1v1 --games-per-pairing 1 --games-per-leader 0 --games-per-doctrine 0 --skip-scenario`): 25 games in **32.3 s**, 0 errors.
3. **Scenario probe alone**: `godot --headless --path . --script res://tools/scenario_probe.gd -- --out <temp>\scenario.json` -> 1.48 s; 50 cards, 10 Leaders, 10 Doctrines, 91/91 abilities, 17/17 ops, 0 errors.
4. **Release gate full** (seed 20261226, release profile): `python tools/balance_gate.py --profile release --out-dir <temp>\release`. Result: **terminated unfinished after 2,056.2 s (34.3 min) wall / ~1,242 CPU s** while 12–19 other Godot simulation processes were running on the 12-logical-CPU machine; Python reported `balance suite failed (exit 4294967295)` when the Godot child was stopped. No `balance-release` report or gate JSON was produced, so this spike makes no claim about whether the current content would pass the release gate (the statistical analysis in §2.3 predicts substantial false-fail risk from the Leader/Doctrine, matchup, and faction checks at the current sample sizes).
5. **Paired same-seed prototype** (temporary `tools/_spike_paired.gd` created in worktree, run via Godot, deleted after; heuristic, max_actions 2000, invariants on, one fixed seat order, alternating first seat): baseline evidence from the 50-pair industry (P0) vs military (P1) run (seeds 1000–1049, 200 matches because it included 3 extra arms, **191 s** under contention, 0 errors): industry 43/50 (86.0%); 5/5 replayed baseline seeds identical winner/hash; shifted seeds 11000–11049 industry 46/50 (92.0%); turns mean 12.1 / median 12 / sd 2.3 / min 7 / max 17 / p90 16, histogram `{7:3, 9:1, 10:3, 11:14, 12:12, 13:5, 14:5, 15:1, 16:4, 17:2}`. A first harness version deep-copied content and silently made variant arms no-ops (identical hashes); fixed by loading a separate content instance and modifying the shared card definitions. Corrected paired run (35 pairs, commerce vs industry, all 4 industry unit powers −1, seeds 1000..1034, 75 matches, **168.2 s**, 0 errors): baseline commerce 15/35 (42.9%), variant 20/35 (57.1%), delta +14.3 pts; paired both-win 14 / base-only 1 / variant-only 6 / neither 14, q=0.20; exact McNemar p=0.125; paired SE 7.2 pts vs unpaired SE 11.8 pts (variance ratio 2.73×); 75 pairs needed for 80% power at observed q/delta; variant state hash differed 35/35 seeds; turns differed 16/35; 5/5 deterministic replay checks identical; turns mean 15.11 baseline vs 15.63 variant (min/max baseline 6/24). A 5-pair smoke check after the fix confirmed variant state hashes changed on 5/5 seeds and turn counts changed on 2/5 while winners were unchanged.
6. **Statistics scripts** (temp): `stats.py` (Wilson/power/McNemar/multiple-testing/flag false-fail tables), `gate_power.py` (release sample sizes, exact band pass/fail, 100k-trial fair round-robin faction false-fail, seed overlap, flag noise), `thresholds.py` (n for ≤5%/≤1% false-fail per band, candidate-sample power, 1v1 sample mapping, mirror CI), `analyze_quick.py` / `analyze_quick2.py` (quick report inspection), `analyze_paired_fixed.py` (corrected paired stats; earlier `analyze_paired.py` for the superseded no-op prototype). Outputs in `stats_out.txt` and console logs; `paired.json`, `paired_fixed.json`, `quick/`, `release/` live there. The initial prototype files `paired_mil.json`/`paired_ci.json` are retained only as the no-op deep-copy bug evidence (identical hashes between arms); do not use their variant arms.
7. **Code read** (worktree): all files listed in the task context plus `src/ai/heuristic_bot.gd`, `src/core/elimination.gd`, `src/content/content_db.gd`, `src/sim/scenario_probe.gd`, `src/sim/scenario_metrics.gd`, `.github/workflows/ci.yml`, `tools/tests/test_balance_gate.py`, `tests/unit/sim/balance_suite_test.gd`, `docs/playtest-guide.md`, `docs/starter-deck-balance-analysis.md`, `docs/singleplayer-progression-design.md` §10, `DECISIONS.md` (P-12/I-26/I-27/I-39/I-41/I-44/I-47/I-48/P-13/P-17/U-07/U-14), `GAME_RULES.md` §1–2/§4/§10.

## Appendix B — Key formulas used

- Wilson interval for `p_hat = k/n`, `z = 1.96`: centre `(p_hat + z²/(2n)) / (1 + z²/n)`, half-width `z * sqrt(p_hat(1-p_hat)/n + z²/(4n²)) / (1 + z²/n)`.
- Exact binomial two-sided power at `(n, p1)` under `H0: p0`: sum of binomial pmf `P1` over the rejection region `k ≤ lo` or `k ≥ hi`, with `P0(k ≤ lo) ≤ α/2` and `P0(k ≥ hi) ≤ α/2`.
- Paired binary (McNemar): `b` = baseline win/candidate loss, `c` = baseline loss/candidate win, `delta = (c-b)/n`, `Var_paired(delta) = ((b+c)/n − delta²)/n`; exact two-sided p = two-sided binomial test of `b` vs `c` at 0.5. Unpaired two-proportion variance uses `p1(1−p1)/n + p2(1−p2)/n`; required paired/unpaired total from normal approximation (see tables).
- Point-estimate band pass probability: `P(lo ≤ k/n ≤ hi)` under `Bin(n, p)` with `lo, hi` inclusive; for release bands n and p are per-entity as listed in §1.2/§2.3.
- Two-bank same-side false-fail for a band: `P_bank(fail high)² + P_bank(fail low)²` under independent banks (ignores shared content; gives design intuition; exact values via `thresholds.py`/`gate_power.py` style computation).
- CI-exclusion rule for band `[L,U]`: fail when Wilson lower bound `> U` or upper bound `< L`; its false-fail at the boundary is ~2.5% per side (not 50%), but it needs large n for moderate outlier power (see §2.3/§4.1).

