# RESET-31 - Vertical Slice Verification and Designer Playtest Package

**Status:** Historical verification report and **designer playtest-gate package** for the RESET-30 experimental vertical slice (10 cards, 5 Leaders, 5 Doctrines = 20 entries). **Not a balance report; no alpha authoring/tuning has been done in this document.** All slice content remains `experimental` in the YAML source / compiled dev bundle; the runtime accepted pool is empty; the live legacy 56-card content, legacy manifest, `site/cards.html`, and legacy golden replay hash `58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf` are unchanged. Designer feel/scope sign-off is **not yet recorded** (prepared for designer review; see §7).

> **RESET-45 pointer (2026-12-28):** the compiled dev bundle now contains the full **65-card / 10-Leader / 10-Doctrine** reset alpha pool plus 10 compiled experimental preset decks, and the dev-only `SliceProxy`/slice tests were updated to read that full dev bundle (slice-derived curated behavior tests renamed to `tests/unit/core/alpha_dev_*`). See [`reset-alpha-pool.md`](reset-alpha-pool.md) and [`reset-alpha-initial-screen.md`](reset-alpha-initial-screen.md). The RESET-31 counts/observations below are retained as the historical slice verification record.

**Classification:** Accepted scope = `DECISIONS.md` §4 D-01..D-16 (D-11 defers Edicts; no Edicts at launch). Smoke telemetry below is **small-sample smoke observation only** (22 AI games + 2 scripted drills; one heuristic bot; two dev seed banks) - not balance claims, win-rate evidence, or tuning gates. Proposed/tunable values remain Proposed; nothing here promotes them.

---

## 1. Setup, assumptions, and fixture

### 1.1 Sources and fixture (dev/test-only proxy)

- **Compiled dev slice bundle:** `data/generations/gen-01/compiled/dev/` (cards 10, Leaders 5, Doctrines 5, keyword templates 13, tokens 2). Slice source: `data/generations/gen-01/source/**`; lineup/rules: `docs/design-reset/slice-review.md`.
- **Why a proxy fixture exists:** the slice has only 10 cards (one Unit per faction), so a normal 40-card `standard_reset` deck cannot reach the 24-Unit floor with 4-copy limits. `src/sim/slice_proxy.gd` (`SliceProxy`) loads the compiled dev bundle into memory, adds **clearly labeled dev/test-only filler Units** `slice_proxy_filler_<faction>_t1_a..f` (1/2 Unit, cost 1 generic, `"RESET-31 test/dev proxy filler Unit. Not production content."`) and a dev-only proxy format `slice_proxy_reset` (derived from `standard_reset`: 40 cards, max 8 copies/card, tier ceilings `tier_1` 32 / `tier_2` 16 / `tier_3` 12, `reset` tag + 24 life + initiative 2). No proxy format/deck/format file is written to `data/formats/`, `data/decks/`, source YAML, compiled dev output, or the site; `tests/unit/architecture/reset31_slice_boundary_test.gd` enforces this. Live formats/decks and legacy content are untouched.
- **Proxy decks (40 cards each, legal under `slice_proxy_reset` via `DeckValidation`):** 8 copies of the faction's slice Unit + 8 copies of the faction's slice non-Unit + 24 filler Units (4 copies each of 6 `tier_1` filler types) = 32 Units + 8 non-Units; tier totals: Government/Industry/Underworld `tier_1` 8+24=32, `tier_2` 8; Military/Commerce `tier_2` 8+8=16, `tier_1` 24. Each seat uses the faction's slice Leader + Doctrine. These decks are only smoke/playtest fixtures, never production decks.
- **Harness modules:** `src/sim/slice_coverage.gd` (event-log matched-play coverage + telemetry aggregation), `src/sim/slice_checks.gd` (all-seat hidden-info scan, serialization round-trip, full action replay), `src/sim/slice_drills.gd` (two deterministic scripted legal-action drills to cover sequences the baseline heuristic bot declines/rarely reaches), `src/sim/slice_smoke.gd` / `tools/slice_smoke.gd` (runner/CLI). `src/content/content_db.gd::load_dev_content` loads `compiled/dev` read-only.
- **Commands / tooling:** Godot 4.8 stable (`GODOT_BIN` set to the local console binary), Python tooling from the venv. The full smoke is intentionally run manually (bounded `tests/unit/sim/slice_smoke_test.gd` stays in the quality gate).

### 1.2 Seeds, sample sizes, and scope of checks

- **Seed banks (dev/test):** `dev-bank-a` master seed `31001`; `dev-bank-b` master seed `42001`. Per-bank format pods: `1v1` 5 pods (10 games total across banks), `ffa3` 2 pods (4), `ffa4` 2 pods (4), `ffa5` 1 pod (2), `ffa6` 1 pod (2) = **11 games/bank, 22 games total**. Game seed = `master_seed + format_index*1000 + pod_index`; first player rotates by pod/format.
- **Bot:** heuristic bot, PlayerView + legal actions only (same interface as human/network clients). `max_actions` 2500 (no game reached it; max observed actions 346, max turns 31).
- **Checks per game:** invariants after every action; hidden-info scan across all seats at stride 5 actions and whenever pending decisions exist (3,490 seat views checked, 676 pending-decision views checked); JSON serialize/deserialize round-trip every 20 actions (214 round-trips); full recorded-action replay from the initial config for **all 22 games** (state hash + event-log hash equality); 0 rejected bot choices.
- **Scripted legal-action drills (2 extra real proxy matches, 1v1):** `industry-exert-refit` seed 51001 (industry vs government; plays Line Crew/Foreman, accepts Assemble Exert, moves a +1/+1 counter via Refit) and `military-command-field-discipline` seed 52001 (military vs government; processes for capacity, deploys Breach Columns for Command, activates Field Discipline for 2 Command + 2 Military). Drills use only validated legal actions / deterministic decisions in real matches; they complement the AI seed-bank smoke for coverage that the baseline bot policy self-selects away from (see §5). Drills also run all-seat hidden-info scans.
- **UI headless smoke:** `tests/unit/ui/slice_presentation_smoke_test.gd` (real slice engine states + compiled dev content) plus existing `tests/unit/architecture/reset22_ui_boundary_test.gd` (no UI rules computation) and new `tests/unit/architecture/reset31_slice_boundary_test.gd` (dev-only isolation + boot switch).
- **Probe coverage:** `tools/scenario_probe.gd` (`ScenarioProbe.run_all`), including `ScenarioProbe.run_dev_content_probes` over the compiled dev slice, `launch_mechanic_probes`, `launch_coverage`, legacy 56-card probe, hook/decision/keyword/combat-extension/reset probes.
- **Legacy invariant tests:** existing suite including `tests/unit/core/golden_replay_test.gd`, manifest/site/content compiler checks, and Python registry drift.

---

## 2. Commands and exact results

```powershell
# From the worktree root (local run):
$env:GODOT_BIN = 'C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe'

# Full slice scenario probe / launch coverage
godot --headless --path . --script res://tools/scenario_probe.gd -- --out <tmp>\slice_scenario_probe.json

# Full deterministic two-bank slice smoke (22 AI games + 2 scripted drills)
godot --headless --path . --script res://tools/slice_smoke.gd -- --hidden-stride 5 --out <tmp>\slice_smoke_final.json

# Focused slice tests (harness, probes, slice-engine fixes, UI smoke, boundary)
godot --headless --path . --script res://tests/run_tests.gd -- --filter slice

# Registry drift audit
python tools/tests/test_vocabulary_drift.py

# Full quality gate
python tools/ci.py
```

**Exact observed results (this worktree):**

- Scenario probe: `SCENARIO_PROBE ok=true cards=56 leaders=10 doctrines=10 abilities=99/99 ops=24/24 dev_cards=10 dev_abilities=33/33 launch_covered=true errors=0`.
  - Slice dev content: **20/20 entries probed** (10 cards, 5 Leaders, 5 Doctrines), **33/33 abilities measured**, 0 blocked abilities, 0 errors.
  - Launch manifest: **16/16 launch ops covered**, **13/13 launch keywords** (template + runtime), **55/55 launch events covered**, `missing: []`, `launch_coverage.all_covered=true`.
  - Legacy content: 56 cards / 10 Leaders / 10 Doctrines, 99/99 abilities, 24/24 ops, unchanged.
- Slice smoke: `SLICE_SMOKE ok=true games=22 errors=0 unfinished=0 max_actions=0 draws=0 deck_out=0 entries=20/20 mechanics=25/25 replay_games=22 serialization=214 replay_mismatches=0 serialization_mismatches=0 hidden_leaks=0`.
  - Outcomes: 0 engine/setup errors, 0 unfinished/max-action loops, 0 draws / 0 non-rule draws, 0 deck-out games; 22/22 games ended by `life_zero` (48 eliminations, all `life_zero`).
  - Determinism: 22/22 games replayed to identical state hash + event-log hash; 214 JSON serialization round-trips, 0 mismatches; 0 rejected bot choices.
  - Hidden info: 3,490 seat views + 676 pending-decision views checked, **0 leaks** (no seed/resolution-frame leaks, no opponent hand/deck/face-down operation identities, opponent pending decisions/options redacted).
  - Coverage (see §4): AI-only smoke observed **19/20 entries**, **21/25 mechanics**; combined with the 2 scripted legal-action drills **20/20 entries**, **25/25 mechanics**, 20/33 abilities observed in live events (triggered/activated; static abilities are covered by entry observation/probes).
- Registry drift: `drift findings: 0`, `quarantined legacy gaps: 0`, `registry counts launch=187 legacy=114 reserved=62 total=363`, registry 0.10.0; `pending: 2` informational duration aliases (`end_of_turn` -> `until_end_of_turn`, `while_source` -> `while_source_on_battlefield`). `python -m unittest tools.tests.test_vocabulary_drift`: 19 tests OK.
- Full quality gate (`python tools/ci.py`): **all 13 gate steps passed, exit code 0** (`Ran 253 tests in 181.725s` Python tools tests OK; headless Godot suite `SUMMARY passed=655 failed=0 total=655 files=106`; headless smoke `SMOKE PASS`; content compile `--check`, content lint, legacy v2 `--check`, manifest `--check`, card/keyword cost `--check`, site `--check`, `gdformat --check`, `gdlint`, and headless import all green). Bounded `slice_smoke_test.gd` adds 1 harness test, UI slice test 4, architecture slice boundary 3; all passing.
- UI smoke (`tests/unit/ui/slice_presentation_smoke_test.gd`): 4/4 pass; architecture slice boundary 3/3 pass; existing `reset22_ui_boundary_test.gd` still green.

---

## 3. Smoke telemetry (tiny-n smoke observations only; NOT balance evidence)

22 AI games (10 1v1, 4 ffa3, 4 ffa4, 2 ffa5, 2 ffa6), heuristic bot, two dev seed banks; values are aggregate smoke observations. Scripted drills are excluded from these aggregates (they are deterministic walking scenarios, not sampled play).

| Metric | Smoke observation |
| --- | ---: |
| Games / player-turns / actions | 22 / 421 / 4,495 |
| Actions per player-turn | 10.68 (mean per-game 10.55, range 9.19-11.95) |
| Prompts / decisions | 635 / 923 |
| Prompts by kind | `ability_trigger` 229, `combat` 277, `trigger_order` 64, `pay_cost` 55, `choose_targets` 10 |
| Decisions by kind | `combat` 565, `ability_trigger` 229, `answer_decision` 65, `trigger_order` 64 |
| Triggers fired | 327 |
| Units deployed | 400 |
| Processed count / rate per own turn | 250 / 0.594 |
| Tokens created | 283 |
| Combat / effect / life-loss damage | 1,749 / 0 / 80 (shares 95.6% / 0% / 4.4%) |
| Stalled turns / share | 91 / 0.273 |
| Turns without attack / share | 170 / 0.404 |
| Peak board units (mean) | 20.59 |
| Units on battlefield at own turn 5 (mean) | 5.22 |
| First elimination round (mean; games observed) | 5.82; 22/22 |
| Second-player initiative bonus spent | 44 |
| Turn count: min / median / mean / p90 / max | 11 / 18.5 / 19.14 / 27 / 31 |
| Game length by format (turns mean) | 1v1 14.5, ffa3 19.5, ffa4 21.25, ffa5 26.5, ffa6 30.0 |
| Actions per game: min / median / mean / p90 / max | 107 / 196 / 204.3 / 305 / 346 |

Board unit count at turn-start mean: turn 1 0.0, turn 4 3.0, turn 5 4.18, turn 6 5.41, turn 8 8.0, turn 10 11.18, turn 12 13.90, turn 15 15.81, turn 20 18.73. Histogram/turn start data and per-seat/per-faction buckets live in the smoke JSON output; no balance conclusions should be drawn from n=22 on a slice proxy fixture with filler Units. A heuristic-bot observation worth designer awareness (not a rules bug): the bot declines Assemble on 2/2 Line Crew (Exert opportunity cost 17 vs 1 Citizen token value 14), so Assemble Exert was exercised by the scripted legal-action drill rather than AI smoke.

---

## 4. Coverage matrix summary

### 4.1 Slice entries (20/20 in combined matched play)

AI smoke alone observed 19/20 entries (counts of plays/activations across 22 games): `com_i_collection_office` 24, `com_u_collection_agent` 29, `gov_u_tax_assessor` 21, `gov_x_enforcement_order` 28, `ind_i_assembly_jig` 44, `ind_u_line_crew` 11, `mil_u_breach_column` 6, `mil_x_conscription_drive` 29, `und_u_grave_runner` 21, `und_x_call_in_favors` 18; Leaders `com_l_sera_quill` 20, `gov_l_magistrate_aldous` 23, `ind_l_foreman_kessler` 16, `mil_l_marshal_vane` 18, `und_l_broker_vex` 13; Doctrines `com_d_compound_ledger` 31, `gov_d_civic_ledger` 53, `ind_d_output_quota` 70, `und_d_street_network` 10; **only missing AI entry: `mil_d_field_discipline` (0)** - baseline bot rarely reaches 2 Command + 2 Military in the same game. The scripted `military-command-field-discipline` drill activates Field Discipline once (`2 Command + 2 Military -> 2 Conscripts`), bringing combined entry coverage to **20/20**. All 33 abilities are probe-covered (scenario probe / `vertical_slice_probe_test.gd`); 20/33 triggered/activated abilities appear in matched-play events.

### 4.2 Launch mechanics (13 keywords + 12 core checks = 25/25 combined)

| Mechanic | AI smoke count | Drill count | Combined evidence |
| --- | ---: | ---: | --- |
| Muster | 21 | 0 | deploy Tax Assessor -> 2 Citizens |
| Assess | 50 | 0 | attack -> defender Debt |
| Warrant (plain pin representation) | 28 | 0 | Enforcement Order pins target; pin status |
| Command | 4 | 2 | Breach Column deploys -> Command gain |
| Vigil (Marshal Vane plain block debuff) | 2 | 0 | block -> -1 power in block window |
| Breakthrough | 3 | 0 | blocked attacker excess to player (Breach Column) |
| Mobilize (Marshal Vane plain process payoff) | 38 | 0 | processing -> +1/+0 until EOT |
| Assemble | 25 | 5 | trigger observed in AI; paid Exert/Citizen in industry drill |
| Refit / `counter_moved` | 0 | 1 | Refit moves +1/+1 counter in industry drill |
| Collect | 12 | 0 | attack with defender Debt -> +1/+0 |
| Buyout | 29 | 0 | pay sacrifice -> +1/+1 counter (1 sacrifice observed AI) |
| Extort | 17 | 0 | attack -> Leverage gain |
| Fallback | 12 | 0 | destroyed -> Citizen token |
| Exert (`unit_committed{reason:"exert"}`) | 0 | 5 | Assemble pay_cost Exert in industry drill |
| `+1/+1` counters | 6 | 5 | Foreman activation / Buyout / Refit |
| Pin (`status_added pinned`) | 28 | 0 | Enforcement Order |
| Debt | 332 | 0 | debt_added / S7 collection / tools |
| Ward | 102 | 0 | Magistrate grant, absorption, expiry |
| Command spend cost | 0 | 1 | Field Discipline `spend_counter` 2 Command + 2 Military |
| Leverage spend cost | 10 | 0 | Street Network / Call in Favors |
| Citizen token | 194 | 5 | Muster / Directive / Assemble / Fallback |
| Conscript token | 29 | 1 | Conscription Drive / Field Discipline |
| `lose_life` (effect) | 80 | 0 | Sera Quill / Broker Vex / Call in Favors |
| Sacrifice | 1 | 0 | Buyout |
| `counter_moved` | 0 | 1 | Refit |

**ALL 13 launch keywords** have compile/template/lint/probe/regression coverage (scenario probe manifest 13/13 runtime+template, 20/20 entries, 33/33 abilities, 16/16 ops, 55/55 launch events). Literal keyword carriers: `gov_u_tax_assessor` (Muster 2, Assess 1), `mil_u_breach_column` (Command 1, Breakthrough 1), `ind_u_line_crew` (Assemble 1, Refit 1), `com_u_collection_agent` (Collect 1, Buyout 1), `und_u_grave_runner` (Extort 1, Fallback 1). Plain closed-vocabulary representations: `gov_x_enforcement_order` (Warrant-style pin), `mil_l_marshal_vane` (Vigil-style block debuff + Mobilize-style processing payoff). Debt/Ward, Command/Leverage and `spend_counter` costs, Exert, tokens/flags, `+1/+1`, Pin, and `lose_life` all covered; no Edicts/reserved vocabulary appear.

---

## 5. Bugs / gaps found and resolved in RESET-31

- **`src/content/content_db.gd::load_dev_content`** added for the read-only dev bundle loader used by the proxy fixture (legacy/live loading unchanged).
- **Slice proxy fixture** (`src/sim/slice_proxy.gd`, proxy format `slice_proxy_reset` + in-memory filler Units) and harness (`slice_smoke.gd`, `slice_coverage.gd`, `slice_checks.gd`, `slice_drills.gd`, `tools/slice_smoke.gd`) added. Fixture is dev/test-only, isolated by `reset31_slice_boundary_test.gd`; live content/formats/decks/site untouched.
- **No new engine/rules bugs found.** Earlier RESET-30/31 slice-engine fixes (component-cost `pay_cost`/`may`, selector filter params, `move_counter` Refit semantics) were re-verified by probes and 24 matches; no invariant/rejection/determinism/hidden-info failures.
- **Registry metadata fixed:** `data/content/effect-vocabulary.json` op `breakthrough` now `handler_status: "implemented"`, handler `CombatModifiers.compute_attack_assignment`; `src/core/combat_modifiers.gd` exposes `IMPLEMENTED_STATIC_OPS := ["breakthrough"]`; `tools/vocabulary_registry.py` scans `implemented_static_ops`; `tools/tests/test_vocabulary_drift.py` accepts EffectExecutor dispatch or static-combat handling and aligns schema v2/source static op with implement/cost-model sets. Registry 0.10.0: **0 drift, 0 quarantined**.
- **AI coverage observation (not changed; flagged):** baseline heuristic bot declines Assemble Exert on 2/2 Line Crew (opportunity cost 17 vs Citizen token value 14) and rarely assembles 2 Command + 2 Military for Field Discipline. `tests/unit/ai/launch_mechanics_ai_test.gd` already covers paying Assemble on a small unit and declining on a large unit; slice verification uses deterministic legal-action drills for actual matched-play coverage (20/20 entries, 25/25 mechanics combined). No balance/AI tuning performed; designer/bot calibration belongs to later balance work.
- **UI dev preview wiring (`--slice-proxy`)** added behind a dev/test flag via `src/ui/dev_boot_content.gd` + `src/ui/boot.gd`; default boot remains legacy 56-card content. `slice_presentation_smoke_test.gd` exercises slice setup screen, match start, counters/tokens/counters/pin reminders, six decision modal kinds + all 8 cost component labels, real Assemble decision hidden-info redaction, combat preview (Breakthrough 1/Vigil -1/Ward 1), initiative indicator from a real slice match, elimination display, and dev-only boundary.
- **Stale documentation notes cleaned:** `slice-review.md` registry gap resolved; `rules-traceability.md` keyword rows/follow-up register updated; `GAME_RULES_RESET_DELTA.md` status/follow-ups updated; `vocabulary-registry.md` 0.10.0 result; `TESTING.md` commands/docs updated.

---

## 6. Remaining gaps, risks, and limits (honest scope)

- **No balance claims:** 22 AI games over a proxy fixture (24 filler Units/40-card deck; 8-copy slice density) is a verification sample, not a balance sample. All win-rate/pacing/cost observations are smoke telemetry only; balance/certification is RESET-47 after alpha pools exist. Example risks worth watching in later playtests: value engines (`ind_i_assembly_jig`, `com_i_collection_office`, `com_d_compound_ledger`), board-stall potential of aura/token Doctrines (smoke stalled-turn share 0.273 on a tiny proxy sample), `com_u_collection_agent` MV2 cost-model artifact, and Marshal Vane's 2-MV 3/3 Leader body. See `slice-review.md` §4.
- **AI bot policy gap (not a rules gap):** heuristic bot never pays Assemble on 2/2 Line Crew; buttoned-down AI smoke alone misses `exert`, `refit`/`counter_moved`, `command_spend_cost`, and Field Discipline. Scripted drills close verification coverage, but a designer playtest should judge whether Assemble 1 / Field Discipline feel worth using in real play; if not, adjust slice/alpha card text or bot weighting later (RESET-46/47), not via smoke verification.
- **Small matched-play event counts:** e.g. Vigil 2, Breakthrough 3, Refit 1, Field Discipline 1, sacrifice 1 in combined sample; proved reachable in real engine/AI/drill matches and probe/lint/tests, but not statistically meaningful.
- **Slice content scope:** experimental cards/Leaders/Doctrines only; no alpha pool, starters/presets, or balance tuning. Edicts remain deferred (D-11); no new vocabulary/schema/subsystems. `slice-review.md` §3 item 4 limitation (multiple target-requiring effects in one non-AST ability list; not needed by current slice) remains a future authoring/runtime note.
- **Designer sign-off not recorded:** slice gate requires designer feel/scope approval before RESET-40..44 alpha authoring; this report prepares that package.

---

## 7. Designer playtest package

### 7.1 What to play / view

- **Slice lineup & rules (20 entries):** `docs/design-reset/slice-review.md` §1 (Government: Tax Assessor, Enforcement Order, Magistrate Aldous, Civic Ledger; Military: Breach Column, Conscription Drive, Marshal Vane, Field Discipline; Industry: Line Crew, Assembly Jig, Foreman Kessler, Output Quota; Commerce: Collection Agent, Collection Office, Sera Quill, Compound Ledger; Underworld: Grave Runner, Call in Favors, Broker Vex, Street Network). All are marked experimental; proxy filler Units are only deck filler and are not slice entries.
- **Playable dev preview (no production change):**
  ```powershell
  # from the repository root; use Godot 4.8 with a display
  godot --path . -- --slice-proxy
  ```
  This dev/test-only flag (`src/ui/dev_boot_content.gd`, `src/ui/boot.gd`) loads the compiled dev slice + proxy fixture instead of legacy content, opens **Match Setup** with the five slice factions/Leaders/Doctrines, and starts a reset match with 40-card proxy decks. Without `--slice-proxy`, normal boot stays on the live legacy 56-card pool. Match Setup seed + choices fix the deterministic match; use **Help** for reset rules copy (Debt/Ward/Command/Leverage/Exert/tokens/Reminders), counter badges for rules tooltips, and the decision modal/cost lines/combat preview for presentation checks.
- **Automated evidence if you want to reproduce without clicking:**
  ```powershell
  $env:GODOT_BIN = '<path to Godot 4.8 console exe>'
  godot --headless --path . --script res://tools/scenario_probe.gd -- --out reports/scenario-probe.json
  godot --headless --path . --script res://tools/slice_smoke.gd -- --hidden-stride 5 --out reports/slice/smoke.json
  godot --headless --path . --script res://tests/run_tests.gd -- --filter slice
  ```
  (Smoke observations only; not balance claims.)

### 7.2 Setup steps for the session

1. Check out the RESET-31 branch/worktree (or PR merge commit) with Godot 4.8; no `.venv` is needed to launch the UI.
2. Run the `--slice-proxy` command above; confirm Match Setup shows the slice Leaders/Doctrines (one per faction) and the UI copy mentions reset mechanics (no Edict/Shield entries).
3. Start a match (try at least Government vs Military, then Industry vs Commerce, then a second faction pair; use seed and factions from UI). Note: the dev preview uses a proxy format/deck; this is expected and is not a live production format.
4. Optional: run the probe/smoke commands above for exact counts, and open `reports/slice/smoke.json` for per-game/telemetry detail.
5. Record feedback against the checklist below; reply with sign-off or change requests to the RESET-31 PR/designer review.

### 7.3 Feel/scope checklist (8-12 steps)

1. **Identity pass:** read the 20 entries; does each faction's two cards + Leader + Doctrine feel like its accepted launch identity (Government law/tax/Ward/pin; Military Command/Vigil/Breakthrough/Conscript pressure; Industry tall +1/+1/labor/tokens; Commerce Debt/Collect/Buyout/reach; Underworld Leverage/Extort/Fallback/reach)? Any names, rules text, or cost/stat first impressions?
2. **Reset match setup/UI:** does the `--slice-proxy` setup flow present Leaders/Doctrines clearly; is 24 starting life + second-player initiative indicator understandable; are counter badges/tooltips (Debt cap 3, Ward expiry, Command 5, Leverage 6) and Help copy legible?
3. **Muster + Assess + Debt clock:** play Tax Assessor (two Citizens, attack creates Debt); observe Debt badge, Start auto-pay/life loss, and interaction with Opponent's Ward vs `lose_life` (Ward absorbs damage only, not life loss).
4. **Warrant/pin representation:** play Enforcement Order; confirm pin prevents attack/block but allows abilities/exert and clears at next Start; judge whether a pin-only Directive feels like the right slice representation of Warrant (the literal Warrant keyword template is unit-only and exists in the registry/probes).
5. **Ward/Leader:** deploy Magistrate Aldous; attack for Debt; activate Ward 2; check expiry timing and whether the value/feel is readable.
6. **Breakthrough/Vigil combat:** attack with Breach Column (Command gain, blocked excess preview) into Marshal Vane (block debuff preview); check the combat preview lines match actual resolution and whether the pre-damage block-trigger feel/readability works in the UI.
7. **Conscript flags/forced attacks:** play Conscription Drive; confirm tokens display Cannot block / Must attack, cannot block, and forced attacks are clear; check Field Discipline's 2 Command + 2 Military activation cost line when legal (may require accumulating two Breach Column entries; the scripted drill proves the path if hard to reach manually).
8. **Industry labor/counters:** play Line Crew (Assemble Exert Citizen, Refit +1/+1 move with Foreman Kessler counter) and Foreman's +0/+1 aura; Assembly Jig draw engine; Output Quota +1/+0 aura/token. Note baseline bot declines Assemble on 2/2 Line Crew: does the card feel worth exerting in manual play, or should Assemble 1 / stats be adjusted in alpha?
9. **Commerce payoff/reach:** Collection Agent (Collect into Debt; Buyout sacrifice for +1/+1), Collection Office recurring Debt, Sera Quill attack Debt + `lose_life`, Compound Ledger draw + Debt; check whether Debt pressure and Buyout decisions feel distinct from other factions and whether MV2 Collection Agent looks too cheap against feel.
10. **Underworld Leverage:** Grave Runner Extort/Fallback, Call in Favors base + optional 2-Leverage extra life loss, Broker Vex attack Leverage + reach, Street Network 2-Leverage/2-Underworld Citizens; check hold-vs-spend tension and Fallback (destroyed only, not sacrifice) clarity.
11. **Board/pacing feel (qualitative, not balance):** play a few full matches / observe boards; do token/aura Doctrines (`Civic Ledger`, `Output Quota`, `Field Discipline`) create stalls or satisfying engines; do Leaders/Doctrines feel like candidates for alpha (not final numbers)?
12. **Scope/complexity gate:** confirm slice uses only the accepted launch vocabulary (13 keywords, 4 player counters, 2 tokens, `+1/+1`, `pinned`, 6 decision kinds, 8 cost components; no Edicts/reserved systems), and decide whether to authorize alpha pool batches (RESET-40..44) or request slice changes first.

### 7.4 Questions for designer sign-off

1. **Feel/scope verdict:** Does the 20-entry slice feel like the intended reset game (same core game, factions played differently) enough to authorize alpha authoring? Any entry to cut, rename, rethink, or re-scope (Exert/Assemble, Breakthrough/Vigil, plain-text Warrant/pin, Conscript flags, Debt/Ward, Leverage sinks)?
2. **Assemble/Exert feel:** Is Assemble 1 on a 2/2 Line Crew (baseline bot declines; scripted drill pays) acceptable as a slice candidate, or should alpha Assemble/Exert cards be designed so exerting is more often attractive?
3. **Command/Leverage sinks:** Are Field Discipline (`2 Command + 2 Military -> 2 Conscripts`) and Street Network (`2 Leverage + 2 Underworld -> 2 Citizens`) plus Call in Favors (`base 1 life; optional 2 Leverage -> 1 more life`) at sensible tension/rate for alpha, or too punishing/weak without fallback thresholds?
4. **Debt/Ward clarity:** Are the cap-3 auto-pay Debt rule, Ward S6 expiry, `lose_life` bypass, and projection/tooltip presentation clear and fun to play around?
5. **Combat extension:** Do Breakthrough N (automatic capped excess, Ward absorbs) and the pre-damage Vigil block window read/play well in preview and at the table, and should Marshal Vane's plain Vigil/Mobilize-style Leader stay as candidate design?
6. **Tokens/counters/stall risk:** Do Conscript `cannot_block`/`must_attack`, Citizen tokens, and `+1/+1` tall play feel right? Any concern from the smoke observation of token/aura board growth (stalled-turn share 0.273, turns-without-attack 0.404 on tiny n) that should shape alpha authoring?
7. **UI presentation:** Are counter badges/tooltips, token/flag visuals, keyword reminders, decision modal cost lines (all six kinds/8 components), combat preview, initiative/elimination displays, and `--slice-proxy` preview flow clear enough for alpha playtests? Any accessibility/legibility issues?
8. **Scope freeze/sign-off:** Confirm accepted launch scope only (no Edicts per D-11; no new vocabulary/schema/subsystems) and record one of: (a) slice approved -> authorize RESET-40..44 alpha batches; (b) approved with changes -> list changes/triage before alpha; (c) more slice iteration needed -> specify targets. Please record the decision in the RESET-31 PR or `DECISIONS.md` as appropriate.

*Prepared by RESET-31 (verification only); no alpha pool authoring, balance tuning, or designer sign-off has been performed.*
