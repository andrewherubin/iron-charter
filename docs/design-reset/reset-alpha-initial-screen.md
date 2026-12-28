# Reset Alpha — Initial Deterministic Smoke / Balance Screen

**Status:** **Initial screen observations only (2026-12-28; RESET-45/47 prep).** This is a small-sample, single-heuristic-bot screen over the experimental compiled dev pool and compiled dev preset decks. It is **NOT certification, a balance gate, or a tuned baseline**; thresholds from `ROADMAP.md` §2.5 are cited only as screening context. No production formats/decks/content were changed; legacy 56-card content/formats/decks/site/golden replay remain untouched.

> **Historical content note (Doctrine v2 + Leader/Doctrine baseline, 2026-12-28):** this screen was recorded before the designer-approved passive-first Doctrine revision and the accepted Leader/Doctrine baseline (`docs/design-reset/faction-identities-and-leaders-doctrines.md`). The live pool has 10 passive-only triggered Doctrines (Vested Interests replaced Creditors' Docket) and 116 compiled abilities after the later card-pool pass (118 at this screen; 112 after Doctrine v2; 111 after the Leader/Doctrine baseline); Doctrine/Leader activation and trigger findings below describe that earlier snapshot and were not re-run for this report. See [`reset-alpha-pool.md`](reset-alpha-pool.md) for current rules text.
>
> **Superseded / historical card-pool note (2026-12-28 card-pool pass):** the findings below also predate the 2026-12-28 structural card/deck pass (32 cards reworked in place; Military curve/Command-sink and Command-supply buffs; Government/Industry token/engine cuts; Counting House reworked for Debt v2; own-deck look/search/mill on six cards; reworked decks; 116 compiled abilities). The original observations are preserved unchanged as historical triage input, not current card text or a post-pass balance result; a fresh balance screen/tuning pass is still a follow-up (RESET-46/47/51).

**Content / provenance:** `ContentDB.load_dev_content("gen-01")` + compiled dev decks (`data/generations/gen-01/compiled/dev/decks/*.json`); 65 cards / 10 Leaders / 10 Doctrines / 13 keyword templates / 2 tokens / 10 decks / 118 compiled abilities. Dev-load content hash `f8d45ca3caa7e1a9294993b5c35e974e78f306bc1fdf808df9c78c5bb96f76af`; compiled manifest `content_hash sha256:b6c8f8ab927712eddc7d91a2993402e143cec5016f3eff36a98fec49aeb130c9`, `content_fingerprint sha256:68b47050a87ad9adb867dee5e6d50fa64fb0ee70f4ff53cbb877b899d0d061b2`, `source_hash sha256:6ce93957c59d60cb59b51eeddf82975cea540b61ca2b0fdaf6ed8f99b836adc1`, `rules_version 0.2-reset`. Pool/deck details: [`reset-alpha-pool.md`](reset-alpha-pool.md).

---

## 1. Harness, commands, seeds, and sample

- **Harness:** `src/sim/alpha_smoke.gd` (CLI `tools/alpha_smoke.gd`, dev/test-only) over the real engine via `MatchSetup`/`DeckValidation`/`BatchRunner`; deterministic heuristic bot (`src/ai/heuristic_bot.gd`, `PlayerView` + legal actions only); reset formats `solo_starter_reset` / `standard_reset` (24 starting life, 2-turn second-player initiative); `max_actions=2500`; invariants checked every action. No in-memory proxy filler Units or proxy format.
- **Seed banks:** `dev-bank-a` master seed `31001`; `dev-bank-b` master seed `42001`.
- **Seed formula (recorded in output):** `seed = bank.master_seed + suite_offset (starter 0, standard 500000, ffa 800000) + pair_or_pod_index * games_per_pairing + game_index`; 1v1 `first_player_seat = game_index % 2`; FFA first seat = `(pod_index + game_index) % player_count`.
- **Pairings:** 20 ordered cross-faction pairs + 5 faction mirrors (25 pairings) per bank/suite.
- **Suites/sample:**
  - **Starter** (`solo_starter_reset`, 5 starters): both banks, 4 games per pairing per bank → **200 games** (100/bank; 160 cross + 40 mirrors).
  - **Standard** (`standard_reset`, 5 presets): `dev-bank-a`, 2 games per pairing → **50 games** (40 cross + 10 mirrors).
  - **FFA** (starter decks): `dev-bank-a`, 5 pods (`ffa3` ×2, `ffa4` ×2, `ffa5` ×1) × 2 games → **10 games**.
  - **Total 260 games.**
- **Exact run commands (sharded across four parallel headless Godot processes; same seeds/sample as one default all-suite run; JSON outputs written to the session temp directory, not committed):**

```powershell
$env:GODOT_BIN = 'C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe'
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites starter --banks dev-bank-a --starter-games 4 --out <tmp>\ic_alpha_screen_starter_a.json
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites starter --banks dev-bank-b --starter-games 4 --out <tmp>\ic_alpha_screen_starter_b.json
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites standard --banks dev-bank-a --standard-games 2 --out <tmp>\ic_alpha_screen_standard_a.json
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --suites ffa --banks dev-bank-a --ffa-games 2 --out <tmp>\ic_alpha_screen_ffa_a.json
# Equivalent single default invocation (same 260 games/seeds):
& $env:GODOT_BIN --headless --path . --script res://tools/alpha_smoke.gd -- --out reports/alpha/initial_screen.json
```

- **Bug found and fixed during the screen (not a balance change):** the first screen pass hit `COMBAT_ALREADY_DECLARED` in FFA/standard games when an optional attack-trigger decision (e.g., Pound Warden Warrant 1 confirm/pin) finished while combat was parked in `deferred_combat`: the blockers step was not resumed after the decision. Fixed in `src/core/engine.gd` (promote `deferred_combat` after any action once no decision/trigger remains) with regression test `tests/unit/core/alpha_mechanics_test.gd::test_attack_trigger_optional_decision_resumes_deferred_combat`. Also fixed `src/sim/batch_runner.gd::_decision_seat` to honor `pending_decisions` owner (regression `tests/unit/sim/alpha_smoke_test.gd::test_batch_runner_decision_seat_uses_owner_of_pending_decisions`) after a non-active-seat optional `pay_cost` decision (Quiet Knock) produced `NO_BOT_ACTION`. Post-fix runs below have **0 errors**.

---

## 2. Outcomes (screen check)

| Suite | Games | Engine/setup errors | Unfinished | Max-action loops | Draws | Deck-out games | End reasons |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Starter (2 banks) | 200 | 0 | 0 | 0 | 0 | **15 (7.5%)** | `life_zero` 185, `empty_deck_draw` 15 |
| Standard (bank A) | 50 | 0 | 0 | 0 | 0 | 0 | `life_zero` 50 |
| FFA (bank A) | 10 | 0 | 0 | 0 | 0 | 0 | `life_zero` 10 |
| **Total** | **260** | **0** | **0** | **0** | **0** | **15 (5.8%)** | `life_zero` 245, `empty_deck_draw` 15 |

- **Screen check result:** 0 engine/setup errors, 0 unfinished games, 0 max-action loops, 0 rule draws, invariants held every action. Deterministic bounded harness test passes with replay state-hash verification (`tests/unit/sim/alpha_smoke_test.gd`, `--verify-determinism`).
- **Deck-outs (starter outlier):** all 15 are starter-deck games (15/200 = 7.5% > 5% screen threshold), concentrated in Commerce mirror (8/8 games), Government mirror (4/8 games, including 72-turn games), and a few Government/Commerce vs Underworld/Government cross games. Standard and FFA had 0 deck-outs. These are `empty_deck_draw` elimination events (one player unable to draw; winner is the other player; not a simultaneous draw). **Triage:** no setup/engine legality failure; starter packages are slow defensive/token shells with 40-card no-recursion decks. **RESET-47 recommendation:** revisit starter recipes/curve (more proactive reach/finishers, fewer pure defense/engine cards) or add a deck-out mitigation/clock in format tuning; do not treat as a rules bug.

---

## 3. Turns and first-player rate

| Metrics | Starter (200) | Standard (50) | FFA (10) | All 1v1 (250) |
| --- | ---: | ---: | ---: | ---: |
| Turn count min / median / mean / p90 / max | 9 / 15 / **18.36** / 30 / 72 | 8 / 13.5 / **14.22** / 19 / 24 | 17 / 22 / 24.80 / 28 / 43 | 8 / 14 / 17.53 / 26 / 72 |
| Cross 1v1 mean (median / p90 / max) | 16.10 (14 / 24 / 36) | 14.05 (13 / 19 / 24) | — | 15.69 (14 / 23 / 36) |
| Mirror mean (median / p90 / max) | **27.38** (18.5 / 40 / 72) | 14.90 (14 / 17 / 24) | — | 24.88 (17 / 38 / 72) |
| First-seat win rate (all 1v1) | 52.0% (104/200) | 44.0% (22/50) | FFA first seat 2/10 = 20.0% | 50.4% (126/250) |
| Cross first-seat win rate | 50.6% (81/160) | 55.0% (22/40) | — | 51.5% (103/200) |
| Mirror first-seat win rate | 47.5% (19/40) | 50.0% (5/10) | — | 48.0% (24/50) |

- **First-player:** 1v1 cross first-seat 51.5% (within 45–55% screen band), mirror 48.0% (42–58%); bank-A/B starter first-seat 50.0% / 54.0% (starter cross 51.25% / 50.0%). No first-player action recommended from this sample.
- **Turn length:** Standard cross mean 14.05 (target 12–14, hard 10–16) and mirrors 14.9 (≤16) are in-band for this sample. **Starter cross mean 16.10 is at/above the hard 16 ceiling**, p90 24 above target 18 / hard 20, and **starter mirrors mean 27.38** far above target/hard ≤18; Government starter mirrors mean 44.25 turns (max 72), Commerce 36.38, Underworld 20.0. Long starter games are concentrated in Government/Commerce/Underworld defensive/value starters (see deck-outs).
- **Mirrors by faction (starter / standard):** Commerce 36.38 / 19.5 turns; Government 44.25 / 15.5; Industry 18.75 / 13.5; Military 17.5 / 12.0; Underworld 20.0 / 14.0. (Starter n=8 per mirror; standard n=2; very small.)
- **FFA:** 10 games across 3–5 players, mean 24.8 total player-turns (roughly 5–8 rounds depending on pod size; small n); first-seat wins 2/10 (seat 0:1, seat 1:2, seat 2:7 winner-seat distribution; pod sizes mixed). No FFA fairness conclusion at n=10.

---

## 4. Faction win rates and matchup extremes

**1v1 faction win rates** (wins / decided games; mirrors counted for both seats; starter n=80/faction across 2 banks, standard n=20/faction, all-1v1 n=100/faction):

| Faction | Starter pooled (2 banks) | Starter bank A | Starter bank B | Standard (bank A) | All 1v1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| **Commerce** | 45.0% (36–44) | 45.0% (18–22) | 45.0% (18–22) | 55.0% (11–9) | 47.0% (47–53) |
| **Government** | **75.0%** (60–20) | 77.5% (31–9) | 72.5% (29–11) | 70.0% (14–6) | **74.0%** (74–26) |
| **Industry** | **78.8%** (63–17) | 77.5% (31–9) | 80.0% (32–8) | **75.0%** (15–5) | **78.0%** (78–22) |
| **Military** | **13.8%** (11–69) | 10.0% (4–36) | 17.5% (7–33) | **15.0%** (3–17) | **14.0%** (14–86) |
| **Underworld** | 37.5% (30–50) | 40.0% (16–24) | 35.0% (14–26) | 35.0% (7–13) | 37.0% (37–63) |

- **FFA faction outcomes (10 games, tiny n):** Industry won 7 of 10 games (7–1 across appearances), Government 3–5, Military 0–8, Commerce 0–8, Underworld 0–6. No conclusions beyond checking for crashes/loops.
- **Starter unordered cross-pair matrix (16 games per pair, both banks):** Commerce–Government 2–14; Commerce–Industry 0–16; Commerce–Military 14–2; Commerce–Underworld 12–4; Government–Industry 9–7; Government–Military 16–0; Government–Underworld 13–3; Industry–Military 16–0; Industry–Underworld 16–0; Military–Underworld 1–15.
- **Standard cross pairs (4 games per unordered pair):** Commerce–Government 1–3; Commerce–Industry 0–4; Commerce–Military 4–0; Commerce–Underworld 4–0; Government–Industry 2–2; Government–Military 4–0; Government–Underworld 3–1; Industry–Military 4–0; Industry–Underworld 3–1; Military–Underworld 1–3.
- **Extremes / triage (screen flag, not gate):** Military is below the ~25% screening floor in both presets and both starter banks (10–17.5% starter; 15% standard), while Industry and Government are at/above the ~75% screening ceiling (Industry 75–80% across starter/standard; Government 70–77.5%). **Not a mechanical failure:** ScenarioProbe measures 118/118 compiled dev abilities + launch coverage; all military cards/Leader/Doctrines are exercised by `ScenarioProbe`, curated `alpha_mechanics_test.gd`, and game telemetry (e.g., starter: Intendant Harrow 117 activations / 180 triggers, Standard Bearer 132 triggers, Signal Relay 18 activations, Fire Mission 21 plays across 36 military seat-games; standard: Marshal Vane 74 triggers, Killing Ground 12 resolves, Conscription Drive 22 plays, Officer Cadre activations present). Likely contributors are card/deck power (military tier_1 bodies are mostly 2/1 / 1/2 and lose to token/attrition boards; expensive Command sinks) and bot policy (starter Field Discipline activated only 1 time vs Harrow ability 117 times; standard Officer Cadre activated 1 time; heuristic bot prioritizes immediate stat activations over setting up Command sinks / casting Fire Mission). **RESET-46/47 recommendations:** review Military stats/curve and starter/standard composition, review Command sink costs and bot sink valuation, and evaluate Government/Industry token/engine density (Muster/Assemble Citizens, upkeep-free Start/Doctrine engines, `high_tribunal`/`ward_constable` defense). No content numbers were tuned in this integration pass.

---

## 5. Telemetry / pacing observations

All values are pooled over completed games in each suite; dev-only telemetry from `BalanceMetrics`/`BalanceTelemetry`.

| Metric | Starter (200) | Standard (50) | FFA (10) | All 1v1 (250) | All (260) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Actions / player-turn | 9.67 | 10.68 | 10.85 | 9.84 | 9.89 |
| Actions / game mean (min / median / p90 / max) | 177.5 (84 / 151.5 / 263 / 617) | 151.8 (81 / 140 / 208 / 274) | 269.1 (187 / 245.5 / 322 / 385) | 172.4 (81 / 148.5 / 253 / 617) | 176.1 (81 / 151.5 / 256 / 617) |
| Prompts / player-turn | 1.14 | 1.56 | 1.74 | 1.21 | 1.23 |
| Decisions / player-turn | 1.54 | 2.18 | 2.38 | 1.65 | 1.69 |
| Prompts / decisions totals | 4,175 / 5,658 | 1,106 / 1,552 | 432 / 591 | 5,281 / 7,210 | 5,713 / 7,801 |
| Triggers fired | 2,459 | 730 | 244 | 3,189 | 3,433 |
| Units deployed (per player-game) | 2,184 (5.46) | 359 (3.59) | 138 (3.63) | 2,543 (5.09) | 2,681 (4.98) |
| Processed cards / own turn | 1,616 / 0.44 | 446 / 0.627 | 135 / 0.544 | 2,062 / 0.471 | 2,197 / 0.475 |
| Tokens created | 2,094 | 519 | 145 | 2,613 | 2,758 |
| Combat / effect / life-loss damage | 7,139 / 0 / 376 | 2,196 / 0 / 106 | 994 / 0 / 18 | 9,335 / 0 / 482 | 10,329 / 0 / 500 |
| Shares (combat / effect / life-loss) | 95.0% / 0.0% / 5.0% | 95.4% / 0.0% / 4.6% | 98.2% / 0.0% / 1.8% | 95.1% / 0.0% / 4.9% | 95.4% / 0.0% / 4.6% |
| Stalled turns / share after turn 4 | 1,727 / 60.2% | 170 / 33.3% | 71 / 34.1% | 1,897 / 56.1% | 1,968 / 54.8% |
| Turns without attack share | 64.8% | 46.3% | 43.5% | 61.8% | 60.8% |
| Board Units at turn-start 5 mean | 3.20 | 3.15 | 3.77 | 3.19 | 3.22 |
| Peak board Units mean | 8.43 | 6.14 | 6.08 | 7.97 | 7.84 |
| First elimination round mean | 9.42 | 7.38 | 5.30 | 9.01 | 8.87 |
| Second-player bonus spent events | 400 | 100 | 20 | 500 | 520 |
| Cards played (unit/infra/directive/operation/leader) | 2184 / 1080 / 813 / 51 / 554 | 359 / 198 / 153 / 23 / 136 | 138 / 73 / 55 / 3 / 39 | 2543 / 1278 / 966 / 74 / 690 | 2681 / 1351 / 1021 / 77 / 729 |

- **Prompts by kind (all 260):** `ability_trigger` 1818, `combat` 2082, `pay_cost` 687, `trigger_order` 767, `choose_targets` 116, `confirm` 165, `choose_cards` 78. Decisions by kind: `ability_trigger` 1818, `answer_decision` 1046, `combat` 4170, `trigger_order` 767. Hidden-info decision telemetry = 0 (no hidden decisions).
- **Processing and Units deployed:** processing rate 0.44 (starter) / 0.627 (standard) / 0.544 (FFA) is below the 0.8 target and standard is near the <0.65 review line; units deployed per player-game 5.46 starter / 3.59 standard / 3.63 FFA is below the ≥6 target, with standard below the <4 screen. **Triage:** no rules failure (processing and unit deployment events fire; 27/28-Unit decks validate; bot processes early/spare units and deploys 3–5 bodies in short games). **RESET-47 recommendation:** inspect bot processing/deployment priorities and curve density (more cheap Units / earlier proactive plays) and evaluate starter/standard speed (mean 14–18 turns leaves ~7–9 own turns; reaching ≥6 Units deployed requires more low-curve deployment).
- **Stalls / combat share:** combat is 95.4% of player life reduction; effect damage is 0% because alpha cards use unit damage or `lose_life`, not face damage; life-loss reach is 4.6% (all `effect` cause; no unpaid-debt life loss occurred in this sample; Debt was paid/avoided in these games). Stalled-turn share is high in starter (60.2%) and moderate in standard/FFA (33–34%) vs target ≤20% / hard >35% review; turns without attacks 61–65% starter/1v1. **Triage:** starter boards stall behind tokens/defensive Starts; specifications expect token-defense stalls to be monitored. **RESET-47 recommendation:** starter pacing/reach tuning, watch token/aura engines (`Civic Ledger`, `Output Quota`, `Artificer Guilds`, `Street Network`, `Dockboss Sable`), and bot attack thresholds.
- **Prompts/actions:** actions/player-turn 9.7–10.9 (within 6–10 target band upper edge; mean actions/game 176 all vs ≤140 target / >170 review) and standard/FFA prompts/decisions per player-turn 1.56–2.38 (extra-decision target ≤1.5, review >3.0; `combat`/`ability_trigger` dominate). Report to RESET-47 as pacing/bot-load signals, not failures of the screen.
- **Non-Unit playability:** Directives/Infrastructure/Leaders see real play (e.g., all-1v1: 1,278 Infrastructure / 966 Directive / 690 Leader / 74 Operation plays across 250 games); Operations are the least played (only Military Killing Ground and Underworld Quiet Knock; 74 plays) but present. No non-Unit type is near-zero; starter decks play their 5 designs consistently.

---

## 6. Known caveats and follow-ups

- **Small sample / one bot:** 260 total games; 8 games per starter ordered cross pairing (4/bank), 2 per standard pairing, 10 FFA games total; only the heuristic bot. Balance bands cannot be certified from this screen; standard/FFA per-pair cells are n=2 or less, and FFA n=10. Use two-bank paired experiments with larger n (RESET-47) before tuning/freeze.
- **Experimental content/decks:** all cards/Leaders/Doctrines/decks are `experimental`; cost artifacts from `docs/design-reset/reset-alpha-pool.md` §5 remain open for RESET-46.
- **Determinism:** harness uses only seeded engine/goal RNG and fixed schedule; bounded test runs with `--verify-determinism` (replayed state hash equal); full screen JSON includes per-game `state_hash` per record. Run-to-run identical scheduling is verified by the bounded test; full-screen sharded outputs are deterministic given the same build/content (same seeds/schedule).
- **Do not confuse with gates:** no hard gate was enforced here. The screen flags starter mirror/deck-out/stall outliers and the Military (<25%) / Industry-Government (≥75%) win-rate skew for RESET-46/47 triage; only the 0 engine/setup errors + 0 unfinished/max-action loop crash/loop check is a pass criterion.
