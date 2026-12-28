# Reset Alpha Balance Spike - Card-Pool Pass Follow-Up (2026-12-28)

**Status:** **Proposed / analysis spike (not balance certification).** This document records the deterministic baseline screen, the structural card/deck pass response, and experiments on global tuning levers (starting life, opening hand, initiative, Debt v2 timing, and heuristic-bot policy). It accompanies the 2026-12-28 card-pool/structural balance pass on `reset/card-pool-pass`. **No live format default or core rule was changed by this spike**; implemented content changes are the card/deck pass itself plus test/tooling fixes (FFA loss and first-player aggregation in `src/sim/alpha_smoke.gd`, and dev-only format override flags in `tools/alpha_smoke.gd`). Any global lever below is **Proposed** pending designer review and playtest confirmation.

**Caveats:** All numbers are from the deterministic heuristic bot (`src/ai/heuristic_bot.gd`), not human playtests. Per-pair, per-Leader/Doctrine, and per-card samples are small. "Win rate when played" is conditioned on deck/faction strength and is not causal. This is a playable-alpha tuning aid, not a release balance gate.

---

## 1. Inputs and baseline

- **Baseline report:** `docs/design-reset/reset-alpha-initial-screen.md` is the older 260-game pre-Debt-v2/pre-Leader-baseline screen (historical only). The current baseline is `balance_baseline_2026-12-28` (temp report generated during this work; 480 games: 200 starter across two seed banks, 100 standard, 20 FFA, 160 same-deck standard swaps), run on `main` at `214056c` with Debt v2, opening hand 6, revised 10 Leaders / 10 passive Doctrines, and the own-deck primitives unused by live content.
- **Post-pass screen:** same seeds and `alpha_smoke.gd` harness on the card-pool branch; bank A starter and standard (100 games each, 4 games per ordered pairing same as baseline bank A) and FFA (20 games). The card-pass start uses the structural changes described in `docs/design-reset/reset-alpha-pool.md` (32 existing cards reworked in place, 10 decks updated, 4 non-Leader Military Command sinks, own-deck `look_top_select`/`search_deck`/`mill_cards` on six cards, 116 compiled abilities).
- **Commands:** see section 6. All runs used `max_actions=2500`, heuristic bot, 0 engine/setup errors, 0 unfinished games, 0 loops/draws.

### 1.1 Baseline headline (bank A starter / standard / FFA)

| Suite | Games | Commerce | Government | Industry | Military | Underworld | Deck-outs | Mean turns | Stalled share |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Starter bank A | 100 | 30.0% | 70.0% | **85.0%** | 35.0% | 30.0% | 17.0% | 24.00 | 66.2% |
| Starter pooled (A+B) | 200 | 23.8% | 68.8% | **87.5%** | 36.2% | 33.8% | 20.5% | 26.19 | 71.1% |
| Standard bank A | 100 | 32.5% | 52.5% | **85.0%** | 42.5% | 37.5% | 0.0% | 14.49 | 37.3% |
| FFA bank A | 20 | 18.8% | 31.2% | **62.5%** | 0.0% | 16.7% | 0.0% | 23.55 | 15.2% |

Baseline problems targeted: Industry's free/cheap engine cards dominated both formats (and won 7-8/8 same-deck swaps with any Leader/Doctrine); Commerce starter decked out in 31/41 deck-out seats and `Counting House` triggered 0 times in 120 1v1 Commerce games under Debt v2; Military was still below 45% in both formats; Underworld's `Long Ledger`/`Cipher Wire`/spending lines underdelivered; starter shells stalled heavily. Debt v2 paid out fully in every sample game (`debt_unpaid=0` in 300 alpha games) because Start S2 refresh precedes S7 collection.

---

## 2. Structural pass results (post card-pool pass)

| Suite | Games | Commerce | Government | Industry | Military | Underworld | Deck-outs | Mean turns | Stalled share |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Starter bank A | 100 | **70.0%** | 50.0% | 47.5% | **70.0%** | **12.5%** | 6.0% | 22.32 | 61.9% |
| Standard bank A | 100 | 25.0% | 55.0% | **77.5%** | 62.5% | 30.0% | 0.0% | 14.98 | 39.0% |
| FFA bank A | 20 | 43.8% | 25.0% | 18.8% | 31.2% | 8.3% | 0.0% | 27.20 | 18.4% |

Observations at this point:
- **Starter deck-outs improved sharply:** 17.0% -> **6.0%** on bank A (pooled baseline was 20.5% across two banks); mean turns 24.00 -> 22.32, stalled 66.2% -> 61.9%, first-player 55% -> 58%. Commerce no longer self-decks (0 starter deck-outs; Government/Underworld 3 each), and Counting House is live.
- **Starter faction spread swung rather than compacted:** Commerce 30% -> 70% and Military 35% -> 70%, Government 70% -> 50%, Industry 85% -> 47.5%, Underworld 30% -> 12.5%. Counting House/Collection Notice and the Military curve/anthem/Command package are strong in 8-copy starter shells; Underworld's pin/Leverage shell lags when Backroom Ledger still costs 2 Leverage and Long Ledger needs regular spending. Sample n=100 per bank A only.
- **Industry is down but still the standard outlier** (85.0% -> 77.5%): `Treadle Mill` still won 82.8% when played (83 activations), `Assembly Jig` 71.9%, `Crane Overseer` 88.5% (47 triggers), `Pressure Release` 83.3%, `Rolling Line` 81.5%. Same-deck weakness/strength remains card/deck-driven rather than Leader/Doctrine-driven.
- **Military standard improved strongly** (42.5% -> 62.5%), with Checkpoint Guard 2/2, Standard Bearer attack anthem, Supply Sergeant Command-on-process, 4th Command sink (Killing Ground), and the 4/5 Siege Bombard.
- **Standard Commerce fell** (32.5% -> 25.0%) and Underworld fell (37.5% -> 30.0%). `Counting House` now triggers (116 triggers/40 Commerce standard seat-games, up from 0), but the deck still lacks closing power and `unit_sacrificed` remains scarce (30 total sacrifices in 100 standard games); Orla/Vested Interests triggers remain rare. `Call in Favors`/`Backroom Ledger`/`Cipher Wire`/`Chopshop Fitter` underperform in Underworld.
- **FFA (20 games, tiny n):** faction spread changed dramatically (Commerce 3->7 wins, Military 0->5, Industry 10->3, Government 5->4, Underworld 2->1), showing the card pass moved FFA off Industry; not enough games for conclusions.

---

## 3. Global lever experiments

### 3.1 Starting life 20 vs 24 (same card pass, same seeds)

To test whether shorter games reduce starter deck-outs/stalls and improve faction spread without changing core rules, the dev-only `alpha_smoke.gd` override was used with `--starting-life 20` on the same bank A seeds and sample (starter 100 games / standard 100 games; no live format files changed).

| Suite | Starting life | Games | Commerce | Government | Industry | Military | Underworld | Deck-outs | Mean turns | Stalled share | First-player |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Starter bank A | 24 | 100 | 70.0% | 50.0% | 47.5% | 70.0% | 12.5% | 6.0% | 22.32 | 61.9% | 58.0% |
| Starter bank A | 20 | 100 | 72.5% | 52.5% | 42.5% | 67.5% | 15.0% | 5.0% | 19.89 | 62.0% | 57.0% |
| Standard bank A | 24 | 100 | 25.0% | 55.0% | 77.5% | 62.5% | 30.0% | 0.0% | 14.98 | 39.0% | 48.0% |
| Standard bank A | 20 | 100 | 27.5% | 50.0% | 75.0% | 57.5% | 40.0% | 0.0% | 13.80 | 41.8% | 45.0% |

Standard at starting life 20: Underworld improved +10.0 points (30.0% -> 40.0%), Commerce +2.5 (25.0% -> 27.5%), while Industry eased -2.5 (77.5% -> 75.0%), Government -5.0 (55.0% -> 50.0%), and Military -5.0 (62.5% -> 57.5%). Games shortened by ~1.2 turns (14.98 -> 13.80 mean), first-player moved from 48% to 45%, and stalled-turn share rose slightly (39.0% -> 41.8%) even with fewer turns. No deck-outs at either value in standard.

Starter at starting life 20: deck-outs edged down 6.0% -> 5.0%, mean turns fell 22.32 -> 19.89, and first-player stayed ~57-58%; faction spread barely moved (Commerce +2.5, Government +2.5, Industry -5.0, Military -2.5, Underworld +2.5; stalled share flat ~62%). So the lower life total mainly shortens games and slightly helps Underworld/standard without destroying first-player fairness, but it does **not** replace card/deck/bot tuning for the large starter and standard outliers. Sample is 100 games per suite on one seed bank (not two-bank confirmation).

**Recommendation (Proposed):** Keep **starting life 24** as the live default for now (Accepted D-08) and fix the remaining outliers through Commerce/Underworld/Industry card tuning plus bot policy and starter consistency. If two-bank confirmation on the merged branch shows starter deck-outs/stalls still too high or standard Underworld still too low, test **starting life 20** (or 22) as a paired experiment; it is a safe one-line format config change with clear short-game benefit, but evidence here is not strong enough to silently change an accepted default. Starting life remains **24** in `data/formats/*.json`; the experiment is reproducible via the dev-only `--starting-life` override.

### 3.2 Opening hand, initiative, and first player

- Live reset formats already use **opening_hand 6** and **2-turn second-player initiative** (no extra first-turn draw). First-player rates: baseline starter bank A 55.0%, standard bank A 57.0% (pooled baseline starter 54.5%); post-pass standard 48.0%, starter 58.0%; starting-life-20 standard 45.0%, starter 57.0%. Point estimates are near the 45-55% band with wide confidence intervals and no consistent red flag across formats; keep 6-card hand and initiative 2 for now.
- **Test ladder (Proposed):** compare opening hand **7** vs 6 only after starting-life decision, using the new `--opening-hand 7` override on the same seeds/banks; watch deck size (33 vs 34) and starter deck-out rate. Do not combine changes unless residual bias appears.

### 3.3 Debt v2 collection timing (designer decision needed)

- Baseline and post-pass data show `debt_unpaid=0` in every alpha screen sample (e.g., baseline: 0 unpaid across 300 alpha games; post-pass standard: 531 added, 455 paid, 0 unpaid; post-pass starter bank A: 1132 added, 1039 paid, 0 unpaid). Cause: Start S2 refreshes primary available to capacity before Start S7 auto-pay, and Debt cap 2 is almost always payable at capacity 2+.
- Consequence: Debt is currently a **resource-tax / trigger engine** (feeds `debt_paid` Leaders, `Schedule of Fines`, `Collect`, `Ledger Auditor`, `Counting House`), not a life-loss threat. This matches one-shot Debt v2 as implemented, but not the expectation that unpaid Debt can hurt.
- **Options (not implemented; accepted rule stays as-is):**
  - **A (status quo, recommended for alpha):** keep S2-refresh-before-S7; treat Debt as a tax/trigger; tune Debt payoffs around paid Debt, not persistent Debt. Card pass already retimed `Counting House` to `debt_added` and kept gates at 2+.
  - **B (Proposed rule experiment):** collect Debt at Start before S2 refresh (using end-of-previous-turn remaining resources) or deduct at S7 from *unspent* resources without refreshing first; needs playback/UX and balance validation; would make Debt a real life clock and likely requires re-tuning all Debt cards. Do not merge without explicit designer sign-off and rule tests.
  - **C (card-only pressure):** add `lose_life` clauses on Debt threshold cards (e.g., Compound Ledger/Schedule of Fines) or self-Debt cost cards; preserves accepted timing while giving Debt more bite.

### 3.4 Heuristic-bot policy follow-ups (recommended, not changed in this pass)

The bot is deterministic and rules-free, but several baseline/post-pass behaviors depress measured faction health and make AI opponents passive. Prioritized fixes for a follow-up AI branch with tests:
1. **Long-game stalling / no-attack turns:** `src/ai/heuristic_bot.gd::_choose_combat_declaration` only chooses `declare_attackers` if score > 0; `src/ai/heuristic_combat.gd::_score_attack_group` has no clock/deck-out urgency term. Add a modest chip-damage/clock bonus (or choose least-negative attack when own deck is low / turn is late) and test on stalled mirrors.
2. **Buyout/sacrifice underuse (Orla/Vested Interests):** `src/ai/launch_decisions.gd` / `src/ai/launch_mechanics.gd::sacrifice_candidate_cost` plus `prompt_benefit_score` default penalize sacrificing real units (card value 10-13 vs default benefit 10) and token creation is absent in Commerce lists; fix prompt parsing for unnumbered "+1/+1 counter" and lower sacrifice penalty when the sacrificed body is a token or trigger payoff is active.
3. **Zero-activation cards:** `gov_u_high_constable` Serve the Writ (0 activations/100 baseline standard games) and `com_u_arrears_adjudicator` (0 activations) are blank under the bot; inspect commit-cost scoring vs. `add_counter` debt target and AST `if`/`for_each` effect scoring in `_score_effects_on_targets` / `_score_target` (conditional/`if` branch may score 0 and veto activation).
4. **Optional/Operation/Leverage lines:** `und_o_quiet_knock` set only ~67/80 starter games on 8 copies; Leverage sinks and optional `may` prompts are under-valued (see `units_pumped`/`Leverage spent` telemetry). Raise operation-set value when opponent has units and `spend_counter` payoff reaches lethal/pressure.
5. **Process vs deploy balance:** Industry/AI processed key keyword bodies (`Line Crew` 51 processed vs 13 played in baseline) while unit deployment per seat remained below target; adjust `_score_process_action` keep-value / keyword retention.
6. **Harness fixes:** FFA faction-loss aggregation fixed in this pass (`src/sim/alpha_smoke.gd` counts non-winning seats as losses; regression in `tests/unit/sim/alpha_smoke_test.gd`), and first-player aggregation now compares the winner against `first_player_seat` instead of assuming seat 0 (regression added; raw-seat first-player rates in this report were already computed from game records). `card_stats` "drawn" still excludes opening hands; document or include opening hands in future reports.

### 3.5 Mechanic/card-direction candidates (already in pass vs. next)

- **Implemented in the structural pass:** `must_be_blocked` on Ramshead Sapper gives Military forced-block reach (existing capability flag); own-deck `look_top_select`/`search_deck`/`mill_cards` now live on six cards; 4th non-Leader Command sink restored on Killing Ground; Government/Industry token density cut; Counting House retimed for Debt v2; Orla/Vested synergy partially supported by 3/2 Repossession Crew and more sacrifice-payoff density.
- **Proposed follow-up content directions:** give Commerce a small repeatable token/sacrifice-fodder source so Orla/Vested Interests actually trigger in both human and bot games; reduce Underworld sink friction (`Backroom Ledger`/`Tallyhouse`/`Cipher Wire` Leverage costs) and strengthen `Call in Favors`; trim Industry's remaining engine outliers (`Treadle Mill` activation, `Crane Overseer`) if post-pass screen remains >65%; ensure `Vested Interests` optional cost is valued by bot.

---

## 4. Recommendations

1. **Accept the structural card/deck pass as baseline tuning** (not balance certification). It fixes structural problems (Military Command/curve, Government/Industry token/engine density, Debt-v2 Counting House, 4th Command sink, live deck-flow primitives), cuts starter deck-outs on bank A from 17.0% to 6.0%, moves standard Military from 42.5% to 62.5% and Industry from 85.0% to 77.5%, and shifts FFA away from Industry. It is not finished: starter spread swung to Commerce/Military 70% and Underworld 12.5%; standard Commerce (25%) and Underworld (30%) are low; Industry standard (77.5%) remains an outlier.
2. **Keep live defaults unchanged for now:** starting life 24, opening hand 6, 2-turn initiative, Debt cap 2/S7 clear, 10 passive Doctrines/Leader baseline. Re-run the full baseline command set on the merged branch, then decide starting life 20/22 and remaining numeric outliers with a fresh two-bank check.
3. **Designer review items:** (a) Debt v2 S7 timing — keep as resource tax or change to make unpaid Debt matter; (b) approve or reject starting-life 20/22 after two-bank confirmation (life 20 helped standard Underworld +10 points and shortened starter games by ~2.4 turns but left strict outliers); (c) agree bot-policy follow-up scope (attack/clock, sacrifice, zero-activation cards).
4. **Next tuning pass (after structural merge):** buff Commerce standard/Underworld (including a small sacrifice-fodder source such as adding a Citizen token to Collection Office), trim Industry's remaining engine outliers (Treadle Mill activation / Crane Overseer / Assembly Jig), trim the strong Commerce/Military starter shells if they persist across banks, re-measure with before/after same seeds, and add same-deck Leader/Doctrine swap checks for both starter and standard decks.

---

## 5. Classification and traceability

- Card/Leader/Doctrine numbers and deck compositions: coding-agent delegated tuning values; card-pool pass is **Implementation choice / baseline tuning**, not Established balance.
- Starting-life/opening-hand/initiative experiments: configurable tuning levers per D-08; **Proposed** values require designer review; no live defaults changed here.
- Debt v2 timing options: **Proposed/Unresolved for designer**; accepted Debt v2 rule unchanged.
- Bot-policy items: **Proposed** follow-up implementation choices; no AI policy changes in this pass except FFA aggregation fix and dev harness override.
- Traceability: `docs/rules-traceability.md` (card-pool row, FFA/harness tests), `docs/design-reset/reset-alpha-pool.md` (current pool/decks/cost notes), `TESTING.md` (alpha smoke overrides), `DECISIONS.md` (2026-12-28 balance pass/spike log entry).

---

## 6. Reproduction commands

```powershell
$env:GODOT_BIN = 'C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe'
# Fresh import (required after new global classes, e.g. DeckOps)
& $env:GODOT_BIN --headless --path . --import
# Structural pass bank-A screen (same seeds as baseline report bank A)
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites starter --banks dev-bank-a --starter-games 4 --out <tmp>\cardpass_starter_a.json
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites standard --banks dev-bank-a --standard-games 4 --out <tmp>\cardpass_standard_a.json
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites ffa --banks dev-bank-a --ffa-games 4 --out <tmp>\cardpass_ffa_a.json
# Dev-only starting-life experiment (in-memory override; no live format edits)
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites starter --banks dev-bank-a --starter-games 4 --starting-life 20 --out <tmp>\cardpass_life20_starter_a.json
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites standard --banks dev-bank-a --standard-games 4 --starting-life 20 --out <tmp>\cardpass_life20_standard_a.json
```

The baseline report/raw outputs are in `C:\Users\Andrew\AppData\Local\Temp\opencode\balance_baseline_2026-12-28.md` and adjacent JSON/logs; comparison script `compare_cardpass.py` and raw outputs live in the same temp directory (not committed).
