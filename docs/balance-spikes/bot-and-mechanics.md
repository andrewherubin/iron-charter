# Bot/AI Evaluation Validity and Mechanics/Content Outlier Spike

Status: **Spike report (Implementation snapshot + Proposed framework).** Read-only
analysis of the Gen-1 snapshot at baseline commit `f6d064a` (`main`). No existing
repository file was modified; the only repository artifact is this report.
All simulations, probes, and temporary bot patches ran under
`C:\Users\Andrew\AppData\Local\Temp\opencode\...` (see §8). Labels follow
`DECISIONS.md` §0: **Established/Accepted** facts are cited; findings about bot
policies, cost weights, cards, Leaders, Doctrines, and new I-48 mechanics are
**Implementation snapshot** observations or **Proposed** recommendations, not
new designer rulings. I-48 mechanics remain **Proposed pending designer
confirmation**.

## 0. Executive summary

- **The balance bot is blind to the I-48 mechanics.** Committed `HeuristicBot`
  has no scoring cases for `create_token`, `gain_shield`, `add_debt`,
  `pin_unit`, `recover_unit`; misses `pin_unit`/`add_debt` in its target-op
  list; and ignores `each` `discard_random` and `each` `add_debt`. In practice
  it **never sets Spare Parts or Counterattack** (their only effect is
  `create_token`, so operation potential is 0 and `_score_set_operation`
  returns -10), **never values Shield** (damage/lethal/block scores are
  identical with and without Shield), picks **Tactical Strike pin targets by
  lexicographic tie-break** (arbitrary; probe pinned the 2/1 over the 5/4),
  **mistakes pinned units for legal blockers**, and **can activate Exploit at
  1 life and eliminate itself**. It also values cards purely by printed
  stats (`power*3 + toughness*2`), so utility units such as Tax Collector,
  Street Peddler and Cutpurse are processed as fodder.
- **These are policy biases, not cosmetic gaps.** In a deterministic probe,
  the same state produced opposite decisions before/after a temporary
  mechanics-aware patch (Spare Parts/Counterattack set vs end_phase; 5/5 vs
  1/1 blocking at life 5 / Shield 5 was a chump block under baseline but a
  skip under the patch; attacks into a pinned blocker were skipped under
  baseline and taken under the patch; Exploit at 1 life was activated under
  baseline and skipped under the patch). A matched 100-game comparison is in
  §2. Tuning content against the committed bot risks baking these blind spots
  into numbers.
- **Hidden-information compliance of the bot itself is good; the shared
  `PlayerView` leaks some things.** `HeuristicBot` reads only the view and
  legal actions, uses no RNG/clock/global state, and is deterministic. However
  `PlayerView` exposes `seed` to every seat and canonicalizes
  `operation_trigger` pending decisions to opponents (probe: attacker saw the
  defender's face-down operation `instance_id` and trigger `'attacked'`
  before resolution). Redact these before network clients reuse `PlayerView`.
- **I-48 mechanics work, but several commonly repeated claims are wrong or
  incomplete.** Operations are **consumed after one trigger**, so Spare Parts
  is **not an infinite token loop** (2 copies -> 2 replacement tokens once,
  then both copies are in the Graveyard); Street Tax is **one-shot per copy**
  (8 copies = 8 triggers on one Start Phase, not 8 every turn). Counterattack
  tokens **can block immediately** (summoning sickness does not prevent
  blocking) and persist after combat. Shield persists across turns and absorbs
  every opponent life-loss effect because all opponent life loss is encoded as
  `deal_damage_to_player` (only self-costs use `lose_life`), which also creates
  a rules-text mismatch ("loses N life" vs Shield-absorbable damage). Debt is
  paid once from primary available resources and the remainder is forgiven
  (3 Debt at capacity 1 paid 1 / forgave 2). Pin clears at the controller's
  next Start Phase, so in practice it only suppresses blocking during the
  caster's current Combat, not the victim's next attack.
- **Content and cost-model outliers are real but confounded by bot/faction
  bias.** Baseline 200-game 1v1 faction matrix (seed 20261227, 8 games per
  ordered pairing, committed bot): cross-faction win rates Commerce 84.4%,
  Industry 76.6%, Government 39.1%, Military 39.1%, Underworld 10.9%; first
  player 58.0%; Government mirror averages 29.5 turns (vs 10-24 for other
  matchups) and Commerce mirror 24.4 turns. Never-played cards in 200 games:
  Spare Parts, Counterattack, Informant Ring. Card "win rate when played" is
  dominated by faction/leader strength (all Commerce cards 75-88%, all
  Underworld cards 10-28%), so raw card win rate is a poor outlier metric.
  Cost-model points are only weakly/negatively related to simulated strength
  (e.g. Government had the highest model total, Industry/Commerce the highest
  win rates). The cost model has concrete bugs/disconnections: untargeted
  self-ops default to `any_unit` 1.1x, `gain_shield` gets `self` 0.8x, keyword
  prices are disconnected from their own effect templates (Fortify 5.21x,
  Overclock 3.12x, Brokerage 0.75x), and Doctrine persistent effects are
  unpriced.
- **Proposed framework in §4:** bot tiers (random/fuzz, frozen baseline
  heuristic, mechanics-aware heuristic as the default, optional offline
  search/oracle), a coverage contract requiring every closed-vocabulary op /
  target / trigger to have explicit bot handling or a documented ignore, paired
  cross-bot/cross-seed evidence rules, hidden-info and replay/determinism
  audits, reporting of confidence intervals plus policy-sensitivity bands,
  outlier detection with causal classification, a cost-model calibration loop,
  and per-mechanic acceptance criteria/telemetry (including missing setup
  events and paid/forgiven Debt counters).

---

## 1. Balance-bot audit (`src/ai/heuristic_bot.gd`, `random_bot.gd`)

### 1.1 What the committed bot scores

`HeuristicBot` (836 lines, static, deterministic) receives `PlayerView` +
`legal_actions` + seat. `BatchRunner._choose_action` filters legal actions to
`actor == seat`, excludes `concede`, calls
`HeuristicBot.choose_action(engine.get_player_view(seat), filtered, seat)`.
Decision routing:

| Phase / pending | Policy |
| --- | --- |
| Setup | `start_match` |
| Development | Score `process_card`, `deploy_unit`, `deploy_leader`, `deploy_infrastructure`, `play_directive`, `set_operation`, `activate_doctrine`, `activate_ability`, `end_phase`; best score > 0 wins (ties by lexicographically smallest `JSON.stringify(action)`). |
| Combat declaration | `declare_attackers` (only if score > 0), `activate_ability` (score > 0), else `end_phase`; attack candidates can include multi-attacker/multi-target combos; score simulates blocker response greedily. |
| Combat pending | step `resolve` -> `resolve_combat`; step `blocks` -> enumerate `assign_blockers` candidates and compare `_block_utility` to skipping blocks; fallback |
| `operation_trigger` / `ability_trigger` | `_choose_target_resolution`: iterate legal target options, score effects on targets, best score (ties lexicographic). For operation triggers effects come from own operation card in `view`; for ability triggers from `pending.effects`. |
| `trigger_order` | Deterministic first candidate only (does not evaluate trigger resolution order). |

Card/effect values are hand-shaped integer heuristics, not a shared evaluator:
`_card_value = power*3 + toughness*2` (+5 leader, floor 6 for infrastructure,
min 1). `LIFE_WEIGHT=4, KILL_WEIGHT=6, DEATH_WEIGHT=6, DAMAGE_WEIGHT=1,
LETHAL_BONUS=10000`. Draw = 8/card, damage-to-player = 8 + threat bonus,
life gain = 8 (12 if <=10 life), capacity = 15/point, extra processing/
activation = flat 12, lose_life = -8/point, targeted destroy = 20 +
5*value (+10 leader), bounce = 10 + 4*value (enemy), stat delta = 10/point +
2*value, each-stat = 10/point + value per affected unit. These weights are
uncalibrated to any observed win-probability scale.

### 1.2 Op/target/trigger coverage gaps (closed vocabulary)

`EffectExecutor.TARGET_CARD_OPS`/`TARGET_PLAYER_OPS` treat `pin_unit` and
`add_debt` as targeted ops. `HeuristicBot.TARGET_OPS` omits both, and
`_score_effect` has no cases for `create_token`, `gain_shield`, `add_debt`,
`pin_unit`, `recover_unit`. `_score_each_effect` only handles `modify_stats`,
`deal_damage_to_player`, `deal_damage`; all content `discard_random` and
`add_debt` effects are `each=true`, so those score 0. `gain_shield` and
`create_token` fall through to 0; a targeted `pin_unit`/`add_debt` would also
score 0 with a missing-target mismatch relative to the engine.

Content items with unscored ops (derived from `data/generations/gen-01`;
`S` = some other scored effect exists):

| Item | Unscored effect(s) | Other scored effects? | Consequence under baseline bot |
| --- | --- | --- | --- |
| `ind_card_05` Spare Parts | create_token | none | operation potential 0 -> never set (confirmed) |
| `mil_card_05` Counterattack | create_token | none | operation potential 0 -> never set (confirmed) |
| `ind_card_08` Rolling Overtime | create_token | capacity 2, extra_processing | played for capacity; free token ignored |
| `mil_card_08` Tactical Strike | pin_unit | draw 1 | played for draw; pin target arbitrary tie-break (2/1 chosen over 5/4 in probe) |
| `gov_card_03` Public Works | gain_shield (Fortify) | none | infrastructure score 12 only; Shield bonus ignored |
| `gov_card_01/06/07/09`, `gov_leader_1/2`, `gov_card_08/10` | gain_shield (+ each discard for Audit/State of Emergency) | drain/removal/stat effects | playable but Shield and discard value ignored |
| `com_card_03/07/09`, `com_card_08/10`, `com_leader_2`, `com_doctrine_1/2` | add_debt | draw/bounce/destroy/damage | played for other effects; Debt never valued |
| `gov_card_05` Audit, `gov_card_10` State of Emergency, `und_card_08` Shakedown | discard_random (each) | drain/draw/extra_activation | discard ignored |
| `und_card_05` Street Tax | recover_unit | damage 2 each opponent | set for drain; recovery ignored |
| `und_doctrine_2` Assassin's Guild | recover_unit | damage 2 each opponent | activated for drain; recovery ignored |
| `mil_doctrine_1` Combined Arms Command | setup create_token | activation scored | setup token is automatic; not valued in any decision |
| `gov_doctrine_1` Civic Administration | setup/activation gain_shield | draw + damage | activated for draw/damage; Shield ignored |
| `und_card_07` Informant Ring | (scored: Hit 1 deal_damage) | n/a | infra score only 12+8=20; ranked below units/processing; never played in 200 games |
| `und_card_04` Night Raid, `mil_card_05`, etc. | push/return scored | n/a | triggered op bonuses only +4 for `attacked` |

### 1.3 Other scoring blind spots and policy biases

- **Card text/abilities are mostly invisible.** `_score_deploy_unit` and
  `_score_deploy_leader` use only stats (20/30 + value*4). Static auras
  (Assembly Worker, Halden, doctrines), keywords (Formation, Overclock,
  Levy...), and triggered abilities are not part of unit/leader play order.
  `_score_deploy_infrastructure` starts at 12 and only adds for
  `gain_resource_capacity` (amount*25+8), `deal_damage`,
  `deal_damage_to_player`, `destroy_permanent`, `draw_cards` (+8 each);
  `modify_stats` (Retrofit), `gain_shield`, `create_token`, `add_debt`,
  `recover_unit`, `pin_unit` add 0. Power Foundry scores 70 vs 12-20 for most
  other infrastructure, strongly steering deployments.
- **Processing policy treats utility units as fodder.** `_score_process_action`
  starts at `36 + min(hand,6)*3 - _card_keep_value(card)`, where keep value is
  pure stat value (low-stat units cheapest to process). Because 1-mana/first
  turns often have no affordable unit and processing always beats end_phase,
  the bot processes cheap utility units rather than holding them. In the
  baseline 200-game matrix: Tax Collector drawn 115/played 18/processed 132;
  Street Peddler 185/31/189; Cutpurse 144/12/155; Vanguard Scout 97/12/131;
  Formation Drummer 91/10/111; Gutter Guide 133/24/129. Conversely directives/
  operations get inflated scores (`_score_effect_action = 10 + 2*effect_score`
  for directives; `set_operation = 22 + min(potential,80)` +4 attacked), so
  the bot often spends mana on Operations/Directives and processes/never
  deploys units. This biases card-level "played" telemetry and faction win
  rates (e.g. processing Underworld/Government/Military units starves their
  boards).
- **Operations are one-shot and under-set by baseline.** Only operations with
  nonzero potential and attack +4; Spare Parts/Counterattack are never set.
  Street Tax (potential 16 for drain only) scored 38, below units (~52-100)
  and processing (~40-55), so it was set in only 21 of 80 Underworld games
  despite being drawn 140 times; Night Raid set 53 times; Liquidation set 192
  times (potential 16 but Commerce engine). `operations_consumed` counter in
  `BalanceMetrics` actually counts `operation_consumed` events emitted only on
  no-target failure, while successful ops emit `operation_resolved`; naming is
  easy to misread (baseline had 593 resolved, 1 consumed/failed).
- **Shield-blind combat and damage math.** `_score_damage_player` and
  `_score_each_player_damage` ignore target `shield`: probe target life 30
  shield 0 vs shield 5 both scored 40 for 5 damage. Lethal bonuses check
  `life <= amount` instead of `life + shield <= amount`. `_score_attack_group`
  uses `target_life` without shield for lethal/threat. `_block_utility`
  subtracts `unblocked_damage >= life` lethal bonus ignoring shield, so the
  defender chump-blocks damage that Shield would absorb for free (probe:
  attacker 5/5, blocker 1/1, life 5, shield 5: baseline `assign_blockers`,
  patched `skip_blocks`; without shield both block).
- **Pinned blockers are treated as able to block.** `_blocker_pool` checks
  ready/committed/toughness but not `pinned`. Probe: attacker 2/2 vs a pinned
  defending 3/3; baseline chose `end_phase` because it simulated the pinned
  3/3 killing the attacker; patched (pinned excluded) declared the attack.
  This makes Tactical Strike's pin less valuable and causes the bot to skip
  correct attacks; conversely `_score_declare_attackers` ignores opponent
  `attacked`/`attack_declared` triggered abilities entirely (Ambush, Levy,
  Garrison, Barrage, Formation, Vanguard Scout, Hit, Poison and the defender's
  set reactive operations), so attack decisions are not threat-aware.
- **Self-damage has no self-lethal guard.** `lose_life` is scored `-8*amount`
  with no check against own life; combined with positive draw/damage effects
  the bot can choose suicide. Probe: Underworld at 1 life with Smuggler's Den
  (Exploit 1: lose 1, draw 1, opponent loses 1) legal actions `[concede,
  end_phase, activate_ability]`: baseline chose `activate_ability`; patched
  checked `lose_amount >= life` -> `-LETHAL_BONUS` and chose `end_phase`.
  Same risk exists for Black Market (-2 on activation), Extortion (-2),
  Crime Lord (-2) when life is low.
- **Tactical Strike/target tie-break.** All target choices for a directive tie
  when the only differentiating effect is unscored; `_best_scored_action`
  picks lexicographically smallest JSON. Probe with a 2/1 (`id=84`) and 5/4
  (`id=85`) on defense: baseline pinned `84` (2/1); patched scored pin value
  and picked `85` (5/4). This is content-independent arbitrary behavior for
  any future `pin_unit`/`add_debt` target and for any unscored targeting.
- **Draw/deck-out guard exists** (`deck_count < count` -> `-LETHAL_BONUS`;
  equal count -> -15), and zero-cost repeatable ability activation is
  conservatively rejected by `_ability_activation_safe` (avoids infinite
  activation loops). These are good; preserve them in any rewrite.
- **Determinism is sound.** No RNG/clock/global; `RandomBot` consumes only the
  caller's `DeterministicRng`; tie-breaks are deterministic JSON strings.
  `heuristic_bot_test.gd` already tests deterministic opening replay and
  legality. Caveat: the bot has no version/policy identifier in reports; a
  change to `heuristic_bot.gd` silently changes all historical baselines, so
  report JSON should record a bot policy id/hash.

### 1.4 Hidden-information compliance audit

- **Bot side:** `HeuristicBot` references only `view`, `legal_actions`, `seat`
  and constants (`GameState.Phase`, `ZONE_NAMES`). No engine/state access, no
  hidden zone access, no RNG. `BatchRunner` passes only the filtered legal
  actions for the acting seat plus `engine.get_player_view(seat)`. Existing
  test `test_player_view_exposes_own_doctrine_effects_only` protects own
  doctrine effects. Verified good.
- **PlayerView leaks found (shared by GUI/network/AI):**
  1. `view.seed` is included for every seat (`PlayerView.build` copies
     `engine_state.seed`). A network client/AI need not know the match seed
     or PRNG state trajectory; deterministic RNG makes seed exposure an
     unnecessary risk. Broader determinism means the seed is also visible in
     match setup; at minimum document it as public and consider removing from
     `PlayerView` for clients and bots.
  2. `_project_pending` only redacts `trigger_order` for non-owners; all other
     pending decisions are `GameState.canonicalize(pending)`. When a defender's
     face-down Operation triggers `attacked` during the attacker's declaration,
     the **attacker's** view during the defender's pending decision contains
     `{"type":"operation_trigger","seat":0,"instance_id":84,"trigger":"attacked",
     "may":false,"context":{...}}` (probe output). That reveals a hidden
     operation's instance id and trigger before resolution. Fix: for
     `operation_trigger` (and any future hidden-source pending), project
     `{type, seat, count/may}` to non-controller seats; reveal identity only
     when resolution moves it to Graveyard/public. `ability_trigger` from a
     revealed battlefield card is public text, but ensure hidden sources
     never include effects.
  3. Opponent `operation_zone` itself is correctly face-down (`{face_down:
     true}`), hands are counts only, decks counts only; own operations are
     revealed only to owner; own/opponent public zones are canonicalized.
     `view.event_count` is exposed (minor; not hidden content but leaks log
     length).
- **Legal-action list:** engine `list_legal_actions` emits only actions for
  the pending decision seat (or active seat) plus empty `concede` actions for
  all living seats; no hidden payloads observed. BatchRunner re-filters by
  acting seat. If network clients reuse the action list, keep this invariant
  covered by a hidden-info test.

---

## 2. Mechanics probes, exploits, and bot-sensitivity experiments

### 2.1 Direct deterministic probes (`tools/spike_mechanics.gd`, temp copy)

All probes used real Gen-1 content/starter configs with direct state setup and
public/validated actions where applicable; baseline bot probes ran in the
unmodified copy and patched probes in the temp copy (see §8 commands).

| Probe | Baseline mechanic result | Implication / regression test to add |
| --- | --- | --- |
| Spare Parts + token death | With 2 Spare Parts, Liquidation, Smelter Automaton, destroying 1 Foundry Worker token (+1 existing -> 2 tokens) queued 4 triggers, consumed all 3 operations, p2 life 30->28 (Liquidation 1 + Salvage 1), Industry capacity 1->2 (Salvage), Spare Parts in Graveyard. Second token death with ops gone -> no replacement. 1 Spare Parts: 1 token dies -> 1 replacement; killing replacement -> 0 tokens. | **No infinite loop** under current operation-consumption rule; each Spare Parts copy is a one-shot replacement. Still token deaths count as `unit_destroyed` for Spare Parts/Liquidation/Salvage; if operations ever become persistent/repeatable or a "may" trigger keeps source set, the loop returns. Keep regression test for token destruction triggers; do not implement T-4 "nontoken" restriction on the false premise of a loop (optional design choice only). |
| Counterattack + multiple copies | Military seat (with Combined Arms Command setup token) sets 2 Counterattack; attacking triggers `trigger_order` pending for defender, resolves to 4 new Recruit tokens (total 5 with setup token); pending combat `blocks` has 31 legal `assign_blockers` actions; assigning a token as blocker succeeds. Tokens persist after combat. | Tokens enter ready with summoning sickness and **can block immediately** (summoning sickness does not prevent blocking). Counterattack is effectively 2 blockers/attackers per copy for 2 mana, one-shot per copy. Bot must value it; check Formation synergy and whether 2 tokens at 2 mana is over budget after bot fix. |
| Shield persistence/absorption | Shield 5, life 30: 3 damage -> shield 2, life 30 (absorbed 3); 4 damage -> shield 0, life 28 (absorbed 2, 2 to life); `lose_life` 2 -> life 26 with shield unchanged (0); after turn cycles shield remained 5 (persists; no reset in `TurnFlow`). | Shield is a persistent pool with no cap/decay; combat and `deal_damage_to_player` use it 1:1; `lose_life` bypasses. Note all opponent life-loss content uses `deal_damage_to_player` (see §3.4), so Shield blanks all drain; wording mismatch. |
| Debt collection | Add 3 Debt to p2 with primary capacity 1: at p2 Start Phase after refresh `debt_collected` `{amount:3, paid:1, unpaid:2, faction:'military'}`, debt reset 0, primary available 0. | Debt is capped by primary capacity; unpaid forgiven; `BalanceMetrics` aggregates only `debt_added` (no paid/unpaid counter), so Debt's actual resource denial is unmeasured. |
| Pin lifecycle | Pin opposing unit -> `pinned=true`; at target controller's next Start Phase `ready_battlefield_cards` clears `pinned` before they can act (probe false). | Pin applied in your Development only prevents blocking in your current Combat; it does not skip the victim's next attack unless pinned during their turn. Bot must evaluate pin + attack synergy and must exclude pinned blockers. |
| Street Tax / Graveyard recovery | Underworld with 2 Street Tax set and Graveyard `[unit, nonunit, unit]`: at next own Start Phase (turn 3) `trigger_order` resolves both operations: p2 life 30->26 (-4 total), 2 units recovered to hand, non-unit stays in Graveyard, both operations moved to Graveyard (`ops_still_set=0`). | Each operation triggers once and is consumed; two copies each recover the next topmost Unit and drain 2. Recovery resets card state and clears stale pinned. Needs telemetry for recovered-card replayed rate and no-unit-recovered no-op events. |
| PlayerView redaction | Attacker view during defender's `operation_trigger`: pending exposes `instance_id=84`, `trigger='attacked'`, `context`, `seat`; `view.seed=77`; opponent operation zone still face-down `{count:1,cards:[{face_down:true}]}`. | Redact pending op triggers for non-owner; remove seed from PlayerView/network projection (see §1.4). |

### 2.2 Bot decision probe matrix (baseline vs temporary mechanics-aware patch)

Patch (temp copies, not committed; full diff snippets in §8): added
`pin_unit`/`add_debt` to `TARGET_OPS`; scored `create_token`,
`gain_shield`, `add_debt`, `pin_unit`, `recover_unit`, including `each`
`add_debt` and `each` `discard_random`; made player-damage/lethal/blocking
Shield-aware; excluded `pinned` from `_blocker_pool`; added self-lethal guard
for `lose_life`; added new-op handling to `_score_deploy_infrastructure` and
targeted-operation potential. All other baseline heuristics were left
unchanged (weights: TOKEN_VALUE=16, SHIELD_WEIGHT=8, DEBT_WEIGHT=7,
PIN_VALUE=24, RECOVER_WEIGHT=12).

| Decision probe | Baseline `HeuristicBot` | Mechanics-aware patch |
| --- | --- | --- |
| Hand only Spare Parts, 2 mana, Development | `end_phase` | `set_operation` |
| Hand only Counterattack, 3 mana, Development | `end_phase` | `set_operation` |
| Tactical Strike vs 2/1 (`id 84`) and 5/4 (`id 85`) | `play_directive` target `84` (2/1; lexicographic tie) | target `85` (5/4; pin value) |
| Block decision: attacker 5/5 vs blocker 1/1, life 5, Shield 5 | `assign_blockers` (chump blocks shielded damage) | `skip_blocks` |
| Same without Shield | `assign_blockers` | `assign_blockers` |
| Attack decision: 2/2 vs pinned 3/3 blocker | `end_phase` (thinks pinned unit blocks) | `declare_attackers` |
| Exploit 1 at 1 life, only `concede/end_phase/activate_ability` legal | `activate_ability` (self-eliminates) | `end_phase` |
| `_score_damage_player(5)` target life 30 shield 0 / shield 5 | 40 / 40 (Shield-blind) | 45 / 30 (Shield-aware) |

### 2.3 Matched bot-policy sensitivity run (baseline vs mechanics-aware temp patch)

Design: same seed bank `20261227`, 1v1 faction matrix, 25 ordered pairings x
4 games = **100 games per bot** (80 cross-faction + 20 mirror games; each
faction 32 cross games + 4 mirror games counted twice in raw win/loss totals),
max 2000 actions, invariants on, 0 errors / 0 draws / 100 finished for both.
This is a moderate screen, not a release certification. Raw per-faction
`wins-losses` in the report include both seats of mirror games; cross-faction
WR below excludes mirrors (each faction n=32 cross games, Wilson 95% CI
about +/-16 pts at 50%).

| Faction | Baseline cross WR (W-L, n=32) | Patched cross WR (W-L, n=32) | Delta |
| --- | --- | --- | ---: |
| Commerce | 84.4% (27-5) [68-93%] | 87.5% (28-4) [72-95%] | +3.1 |
| Industry | 68.8% (22-10) [51-82%] | 78.1% (25-7) [61-89%] | +9.4 |
| Government | 43.8% (14-18) [28-61%] | 40.6% (13-19) [26-58%] | -3.1 |
| Military | 40.6% (13-19) [26-58%] | 37.5% (12-20) [23-55%] | -3.1 |
| Underworld | 12.5% (4-28) [5-28%] | 6.2% (2-30) [2-20%] | -6.3 |

Other macro results: average turns 14.99 -> 15.13; first-player WR 57.0%
(57-43) -> 51.0% (51-49); Government mirror average turns 30.8 (patched) vs
29.5 baseline 200-game; Commerce mirror ~21-24.

**Mechanics usage changed dramatically (counts per 100 games):**

| Counter | Baseline | Patched | Delta |
| --- | ---: | ---: | ---: |
| tokens_created | 74 | 190 | +157% |
| units_pinned | 10 | 68 | +580% |
| cards_recovered | 4 | 7 | +75% |
| shield_gained | 613 | 738 | +20% |
| debt_added | 301 | 433 | +44% |
| operations_resolved | 281 | 373 | +33% |
| attackers_declared | 559 | 603 | +8% |
| attackers/attacker_count | 890 | 987 | +11% |
| damage_to_players | 5141 | 5499 | +7% |
| damage_to_units | 2199 | 1777 | -19% |
| processed | 1083 | 1167 | +8% |
| life_lost | 410 | 354 | -14% |
| blockers_assigned | 171 | 175 | +2% |

By-faction mechanic usage (base -> patch): Military `tokens_created` 0 -> 82
(Counterattack only; setup Combined Arms tokens still uncounted),
`units_pinned` 10 -> 68 (Tactical Strike played 10 -> 68); Industry
`tokens_created` 74 -> 108 (Rolling Overtime 68 + Spare Parts 40);
Commerce `debt_added` 301 -> 433; Government `shield_gained` 613 -> 738;
Underworld `cards_recovered` 4 -> 7; Underworld `operations_resolved` 27 ->
38 (Street Tax plays 14 -> 38).

**Card play counts shifted strongly for bot-artifact cards (base -> patch,
same 100 seeds):** Spare Parts 0 -> 63 plays; Counterattack 0 -> 49 (41
triggers -> 82 tokens); Tactical Strike 10 -> 68; Street Tax 14 -> 38 (13 ->
21 triggers); Shakedown 66 -> 92; Public Works 17 -> 26 (41 -> 56 Fortify
triggers); Audit 37 -> 63; Tax Office 17 -> 30 (67 -> 139 Fortify/Levy
triggers); Commission Agent 67 -> 80; Contract Enforcer 44 -> 67; while
Ambush Volley 51 -> 27, Factor 20 -> 1 (processed 82 -> 102), Cleric of
Edicts 31 -> 19, High Bailiff 34 -> 22, Vanguard Scout 6 -> 3, Mortar Battery
25 -> 19, Black Market Dealer 18 -> 10. Informant Ring remained 0 plays in
both. Average turns stayed ~15; token creation +157%, pin +580%, shield +20%,
debt +44%, operations +33%.

**Interpretation / limits of this experiment:**
1. The baseline bot's missing I-48 scoring makes card/mechanic usage metrics
   **severely biased** (Spare Parts/Counterattack never recorded; Tactical
   Strike under-played and mis-targeted; Street Tax/recovery under-played;
   Shield/Debt value absent). Any balance conclusion about those cards from
   baseline data is invalid.
2. Faction win-rate shifts are mostly within the +/-16-pt uncertainty at n=32
   (and the same baseline bot moved Industry 68.8% at n=32 vs 76.6% at n=64
   on the 200-game run). Do not claim a faction balance verdict from this
   screen. The patch nevertheless raises Industry (+9.4, driven by Spare
   Parts/Shield-aware play) and lowers Underworld further; under the current
   content, fixing the bot does **not** rescue Military/Underworld by itself.
3. The patch is a diagnostic, not a finished `heuristic_v2`: e.g., it scores
   Pin value in directive play even when no attack is available, so Tactical
   Strike plays jumped 10 -> 68 without a Military WR gain; it uses arbitrary
   flat weights (TOKEN_VALUE=16, SHIELD_WEIGHT=8, DEBT_WEIGHT=7, PIN_VALUE=
   24, RECOVER_WEIGHT=12) and still ignores most card text/triggered/static
   abilities and attacked-trigger threat. This is exactly why §4 requires
   versioned policies, coverage tests, attack-timing-aware pin value, and a
   cross-policy veto on tuning decisions.
4. Missing setup telemetry persists in both runs: Military setup Recruit and
   Government setup Shield are not counted in `tokens_created`/
   `shield_gained` (Counterattack 41 triggers * 2 = 82 tokens matches Military
   tokens_created=82 with zero setup contribution; Government setup 3 Shield
   per game is absent from 738).

**Baseline 200-game reference vs matched 100-game subset (same bot, seed
20261227 but different games-per-pairing schedules):** cross WR Com 84.4 vs
84.4, Ind 76.6 vs 68.8, Gov 39.1 vs 43.8, Mil 39.1 vs 40.6, Und 10.9 vs 12.5.
The spread across sample schedules is a reminder that <=100-game screens are
directional (+/-~10 points typical swing), while mechanic/card-usage counters
are much less noisy.

---

## 3. Content, Leader, Doctrine, and mechanics outlier analysis

### 3.1 Baseline simulation picture (committed bot, seed 20261227)

**Sample:** 200-game 1v1 faction matrix (25 ordered pairings x 8 games; each
faction appears in 72 actual games: 64 cross-faction + 8 mirror; raw W-L
totals count both mirror seats so 80 results per faction; 0 errors, 0 draws,
average 15.4 turns / 143.3 actions; first-player 116-84 = 58.0% [51-65%];
mirror first-player 24-16 = 60.0% [45-74%]). Variants: leader matrix 120 games
(10 Leaders x 4 opponents x 3 games) and doctrine matrix 120 games (10
Doctrines x 4 opponents x 3 games) in a separate 0-error run (avg 14.2 / 14.9
turns). All CIs Wilson 95%.

| Faction | Cross-faction WR (W-L) | 95% CI | Model points total (4x10 cards) | Model avg efficiency |
| --- | --- | --- | ---: | ---: |
| Commerce | 84.4% (54-10) | [74-91%] | 229.80 | 0.848 |
| Industry | 76.6% (49-15) | [65-85%] | 247.00 | 0.783 |
| Government | 39.1% (25-39) | [28-51%] | 272.48 | 0.839 |
| Military | 39.1% (25-39) | [28-51%] | 238.08 | 0.794 |
| Underworld | 10.9% (7-57) | [5-22%] | 234.88 | 0.782 |

Unordered cross matchups (row wins vs column over 16 games; both seat orders
aggregated): Commerce beat Government 16-0, Military 15-1, Underworld 14-2
and split Industry 9-7 (56%). Industry beat Government 12-4 (75%), Military
15-1 (94%), Underworld 15-1 (94%) and lost to Commerce 7-9. Government beat
Underworld 15-1 (94%) and Military 6-10 (38%), lost to Industry 4-12 (25%)
and Commerce 0-16. Military beat Underworld 13-3 (81%) and Government 10-6
(62%), lost to Industry 1-15 and Commerce 1-15. Underworld beat only Military
3-13 (19%), plus Commerce 2-14, Government 1-15, Industry 1-15. The matchup
triangle is extreme under the baseline bot.

**Matchup pacing:** average turns by matchup ranges 10.4 (Industry-Underworld)
to 29.5 (Government mirror) and 24.4 (Commerce mirror). Government mirror
averaged 29.5 turns / 281.5 actions vs 10.9-13.6 for other mirrors; Commerce
mirror 24.4 turns / 213.5 actions. This supports the Shield-mirror stall flag
(Civic Administration + Public Works/Levy persistent Shield), although no
deck-out draws occurred in these 200 games (average 15.4 turns overall).

**Leaders (default `_1` Doctrine, starter deck; 12 games each, +/-~25 pts CI):**
Commerce Marlow 10-2 (83.3%) and Trade Magnate 11-1 (91.7%); Industry Halden
8-4 (66.7%) and Artificer Prime 8-4 (66.7%); Government High Magistrate 3-9
(25.0%) and Chancellor of Works 3-9 (25.0%); Military Captain of the Vanguard
5-7 (41.7%) vs Marshal Vance 1-11 (8.3%); Underworld Spymaster 1-11 (8.3%)
and Crime Lord 2-10 (16.7%). Baseline bot cannot set Counterattack (Military
weakness), ignores Shield/Debt/recover/pin values, ignores Leader text, so
these are policy-contaminated; still, Commerce both Leaders at 83-92% and both
Underworld Leaders at 8-17% under the same default decks are strong directional
flags (faction power dominates Leader choice; Leader tuning cannot fix a
77-vs-11% faction gap alone).

**Doctrines (default `_1` Leader; 12 games each):** Commerce Open Ledger 9-3
(75.0%), Venture Capital 10-2 (83.3%); Industry Assembly Line 8-4 (66.7%),
Industrial Consolidation 7-5 (58.3%); Government Civic Administration 4-8
(33.3%), Civil Defense 4-8 (33.3%); Military Combined Arms Command 5-7
(41.7%), Fire Superiority 3-9 (25.0%); Underworld Black Market 1-11 (8.3%),
Assassin's Guild 1-11 (8.3%). Note starter-analysis tier_1-only conclusions
(Assembly Line 82.8% -> 31.3% when swapped; Venture Capital 92.2% Marlow
stall) are much larger than the current full-starter 12-game sample; treat
differences as format/content/bot-confounded and re-test with mechanics-aware
bot and larger samples before locking doctrine numbers.

**Card play / never-played / card-win-rate outliers (200-game baseline):**
- Never played: `ind_card_05` Spare Parts (0 plays, drawn 93), `mil_card_05`
  Counterattack (0, drawn 112), `und_card_07` Informant Ring (0, drawn 130).
  First two are bot-artifact (only effect is unscored `create_token`);
  Informant Ring is under-prioritized by infrastructure scoring (score 20 vs
  units/processing) and is also a model low-efficiency card (3.25 pts vs 6.0
  budget, eff 0.54).
- Under-played utility units due to processing: Tax Collector played 18 /
  processed 132; Street Peddler 31/189; Cutpurse 12/155; Vanguard Scout
  12/131; Formation Drummer 10/111; Gutter Guide 24/129; Clerk of Edicts
  42/97; Assassin played 101/processed 60 (higher stats kept).
- Raw card controller win rate is almost a faction label: every Commerce card
  is 75-88% (faction 84.4% cross), every Underworld card 10-28% (faction
  10.9%), Government 30-69% (faction 39.1%), Military 21-52% (faction 39.1%),
  Industry 69-77% (faction 76.6%). Even within faction: Industry Power Foundry
  77.3%, Fabrication Yard 76.9%, Siege Engine 75.9%, Assembly Worker 73.0%,
  Rolling Overtime 72.1%, Mass Production/Fine Print/etc all near faction;
  Government Tax Collector (played 13 games) 69.2% vs Clerk 38.7%, Tax Office
  30.0%, High Bailiff 52.5%; Military Tactical Strike 21.2% vs Siege Breaker/
  Mortar/Coordinated 47-52%; Underworld Street Tax 28.6% (n=14) vs Night Raid
  15.2%, Cutpurse 10.0%. These sample sizes are tiny (many 8-70 games) and
  confounded by when cards are played/processed; do not use raw card WR as a
  tuning gate alone (release gate min 12 games / 25-75% currently conflates
  faction strength with card power).

**Baseline mechanic telemetry over 200 games (all counters):**
`tokens_created=138` (all Industry: exactly `Rolling Overtime` plays 138 ->
1 token each; setup Combined Arms tokens are **not** counted), `shield_gained=
1236` (Government only; setup Civic Administration 3 Shield not counted),
`debt_added=646` (Commerce only; paid/forgiven not counted), `units_pinned=48`
(Military only; all from Tactical Strike), `cards_recovered=3` (Underworld
only; Street Tax plays 21 / resolved 15), `life_lost=861` (Underworld only;
self-costs), `capacity_gained=1535` (Industry only), `operations_resolved=593`,
`operations_consumed=1` (failure/no-target only), `abilities_activated=1066`,
`doctrines_activated=1260`, `triggered` etc. Per-faction by-faction table in
`base_fm_summary.txt` (temp).

### 3.2 Scenario probe coverage and signal

Fresh baseline scenario probe (`scenario_base.json`, temp): ok=true, 50 cards,
10 Leaders, 10 Doctrines, **91/91 abilities measured, 17/17 ops exercised**,
0 errors. Coverage dimensions: triggers defined/exercised 6 (`attack_declared`,
`attacked`, `infrastructure_deployed`, `turn_started`, `unit_deployed`,
`unit_destroyed`; engine also supports `turn_ended`, `leader_deployed`,
`leader_destroyed` not used by content); scopes defined/exercised only 4
(`any_opponent`, `any_permanent`, `friendly_unit`, `opposing_unit`;
schema/model contain many unused scopes); durations 3/3 (`permanent`,
`until_end_of_turn`, `while_source_on_battlefield`); timings `development`
only. Scenario event totals include `tokens_created=4`, `shield_gained=17`,
`debt_added=9`, `units_pinned=1`, `cards_recovered=2`, confirming every new
mechanic executes in isolation. Examples: Spare Parts probe set + destroy a
setup unit -> 1 token, operation in Graveyard; Counterattack -> 2 tokens; Public
Works -> shield_gained 2 (self + setup own infrastructure); Merchant Guild ->
draw 1 + opp debt 1; Tactical Strike -> draw 1 + units_pinned 1; Street Tax ->
opp life -2 + recovered 1 + operation resolved; Extortion -> opp life -4,
draw 2, own life -2; doctrine start bonuses: Combined Arms units +1, Civic
Admin shield +3, Open Ledger/Black Market hand +1 (setup draw), Venture
Capital life +3; Assassin's Guild recover 1 + opp life -2.

Caveat: scenario probe is a **synthetic coverage/regression harness, not a
balance magnitude estimate**. Its board is fixed (one 1/1 friendly, one 2/2
opponent, one infrastructure each, one seeded Graveyard unit, bumped 20
resources), triggered abilities are fired by synthetic trigger events, and
several probes show collateral state deltas unrelated to the card's marginal
match impact (e.g., all probes share setup cards; probe "own/opp" deltas can
include probe setup cards). It should gate coverage and catch broken hooks,
not rank card power; outlier ranking should use seeded games + cost model +
mechanics telemetry.

### 3.3 Cost-model audit (`data/sim/card-cost-model.json`, `tools/card_cost.py`)

**Model snapshot:** `points_per_mana=2.5`, `ability_points_per_mana=2.0`,
`card_base_points=1.0`, stats power/toughness 1.0 each, tier ratios
1.0/1.2/1.4/1.6, ceil() MV with min 1 mana. `--apply` always writes
`(MV-1) generic + 1 faction pip`; directive abilities are not cost-checked;
case/type mappings for `card_cost.py` use `get("type")` for cards and `faction`
for Leaders/Doctrines.

**Findings:**
1. **`_effect_scope` default bug:** untargeted `draw_cards`, `gain_life`,
   `lose_life`, `create_token`, `recover_unit`, `extra_processing`,
   `extra_activation` fall through to `any_unit` (1.1x), while `gain_shield`
   maps to `self` (0.8x). These are player-self effects and should use a
   player/self value (1.0) rather than unit-scope multipliers. 24 direct
   ability effects across 17 card/leader definitions change points if fixed
   (e.g., Counterattack 3.64 -> 3.40, Leveraged Buyout 5.52 -> 5.34, Rolling
   Overtime 4.04 -> 3.87, Extortion 4.92 -> 4.77, Fine Print 3.94 -> 3.80,
   Street Tax 3.80 -> 3.68, Regulatory Writ 3.67 -> 3.75, State of Emergency
   5.51 -> 5.60); no printed MV changes at current thresholds, but it is a
   systematic bias (draw/token/life overpriced 10%, Shield underpriced 20% +
   weight 0.6 vs shield value).
2. **Keyword weights are disconnected from their own templates.**
   `cost_points_per_amount` (manual) vs expanded template raw effect points:
   Fortify 2.50 vs 0.48 (**5.21x**), Formation 3.50 vs 1.03 (3.39x), Overclock
   3.00 vs 0.96 (3.12x), Tariff 2.50 vs 0.88 (2.86x), Garrison 2.50 vs 1.03
   (2.42x), Barrage 3.00 vs 1.25 (2.40x), Hit 2.25 vs 1.00 (2.25x), Levy 3.00
   vs 1.35 (2.21x), Ambush 2.50 vs 1.25 (2.00x), Retrofit 2.00 vs 1.38
   (1.45x), Salvage 2.50 vs 1.83 (1.36x), Dividend/Poison 1.00 vs 0.88
   (1.14x), Exploit 2.00 vs 2.14 (0.93x), Brokerage 2.00 vs 2.67 (0.75x).
   This makes Levy/Fortify cards price bodies harshly (Tax Collector 1/2 for
   3 mana; Public Works 2 mana for Shield-only) while Brokerage/Exploit
   engines effectively cost less than their templates; after I-48 changed
   Brokerage->Debt, Levy->Shield, Fortify->Shield, keyword weights were not
   re-derived.
3. **Doctrine persistent effects are unpriced.** Raw persistent points:
   Combined Arms setup token 1.65, Open Ledger/Black Market setup draw 1.54,
   Civic Administration setup Shield 3 = 1.44, Venture Capital +3 life 1.15,
   four friendly-unit auras 0.55 (Assembly Line, Industrial Consolidation,
   Fire Superiority, Civil Defense, Assassin's Guild). That is a ~3x spread
   in unpriced start/static power across Doctrines; Doctrine activation costs
   only price the activated ability (raw/2.0 ceil; most 2 mana, Open Ledger/
   Industrial Consolidation 3). The forced 0.50 floor in `ability_points`
   means `abilities` column is not useful for ranking Doctrine effects.
4. **Model points do not predict simulated strength; ranking is often
   inverted.** Starter model totals: Gov 272.5 > Ind 247.0 > Mil 238.1 > Und
   234.9 > Com 229.8; baseline cross WR: Com 84.4% > Ind 76.6% > Gov = Mil
   39.1% > Und 10.9% (Spearman rho = -0.30 across 5 factions; starter analysis
   found similar inversion on tier_1-only). Efficiency (points / `2.5*tier*
   MV`) top cards are Formation Drummer, Street Peddler, Clerk of Edicts,
   Cutpurse at 1.00; lowest are Informant Ring 0.54, Tactical Strike 0.55,
   Fabrication Yard/Ambush Volley/Merchant Guild/Smuggler's Den 0.60,
   Regulatory Writ 0.61, Night Raid 0.62, Mortar Battery/Rolling Overtime
   0.67, Public Works/Mass Production 0.70, Extortion 0.70, Tax Office 0.72,
   Counterattack 0.73, Hostile Takeover 0.74, Spare Parts/Street Tax 0.76.
   Several low-efficiency cards are actually high-repeatability engines
   (Fabrication Yard 362 activations, Power Foundry 251 triggers, Assembly
   Line 395 activations) or are unplayed only because the bot ignores their
   mechanics (Counterattack/Spare Parts). Conversely high-efficiency cards sit
   in weak factions (Cutpurse/Underworld, Clerk/Government). Efficiency is
   therefore a **rounding/ceil + weight artifact detector**, not a power
   ranking; use it only with play/win telemetry and after correcting known
   weight biases.
5. **Rounding/cliff behavior:** budget = 2.5 * ratio * MV; because MV =
   ceil(points/per_mana), low-raw cards land at a MV whose budget far exceeds
   their points (e.g., Tactical Strike 3.30 pts -> MV2 budget 6.0, gap -2.70;
   Informant Ring 3.25 -> 6.0; Fabrication Yard 3.00 -> 5.0). Conversely
   efficient cards hit exact budgets (7.5/7.5, 5.0/5.0). This produces a
   bimodal distribution of "efficiency" driven by arithmetic rather than
   intended card power; smoothing per-effect values or adding a per-tier
   floor/curve is worth evaluating before treating gaps as balance signals.
6. **Activated/static/each pricing is very flat:** activated ability
   `raw*0.65*0.85 (once/turn) - cost*0.9` floored 0.5 (repeatable each-turn
   engines under/over valued depending on activated points); static ability
   x3.0 flat (board-width blind); `each` x1.25 flat (board/player-count blind
   despite E-19); `modify_stats` uses abs(power)+abs(toughness), ignoring sign
   (de-buff vs buff) and beneficiary; triggers weighted by fixed multipliers
   (turn_started 0.85, attacked 0.80, attack_declared 0.85, unit_destroyed
   0.55, etc.) independent of format/board state. `card_cost.py` keyword
   templates are not cost-checked against effects (only unknown keywords);
   directive on-play abilities are excluded from activated-cost checks and
   priced as activated abilities inside card breakdown.

### 3.4 Specific outliers, suspects, and mechanic findings

- **Assembly Line (`ind_doctrine_1`) - primary Industry outlier.** Baseline
  full-starter sample has Industry 76.6% cross WR (49-15; CI 65-85%) and
  Assembly Line is the default doctrine, activated 395 times in 80 Industry
  games (~4.9/game; model raw 3.60 / 2 mana, aura +1 power unpriced). Its
  effect set (draw 1 + gain 1 capacity + extra_processing for 1g+1I) combines
  card flow, ramp, and an extra process/activation; starter-analysis tier_1
  runs showed at 30 cards swapping Assembly Line -> Industrial Consolidation
  dropped Industry 75.0% -> 31.3%, while removing only `extra_processing`
  cut Industry from 82.8% -> 70.3% at 40 cards and 75.0% -> 56.3% at 30 cards.
  Current 12-game full-starter doctrine matrix has Assembly Line 8-4 vs
  Industrial Consolidation 7-5 (too small/confounded); re-run with improved
  bot and >=40 games/doctrine before finalizing a nerf.
- **Commerce engine / Marlow / Open Ledger / Venture Capital.** Baseline
  Commerce 84.4% cross WR, both Leaders >=83%, both Doctrines >=75%;
  card-level Fine Print resolved 81 times, Liquidation played 192, Hostile
  Takeover 173, Leveraged Buyout 185, Commission Agent 127, Factor played 56
  with 92 triggers (all commerce card WRs 75-88%). Commerce profits from
  Dividend/Marlow deploy drain (which Shield automatically absorbs, yet
  Commerce still beats Government 16-0 through card flow/bounce/removal/
  directives). Venture Capital's repeatable bounce + Debt (3.73 raw) plus
  +3 life is cheap; starter-analysis tier_1-only had Marlow+Venture 92.2%
  (20.7-turn games, 11/160 deck-outs). Flag as non-starter/full-pool outlier;
  in the current full starter doctrine matrix Venture Capital is 10-2
  (83.3%) in 12 games, not distinguishable from other Commerce configs
  because Commerce is already at ceiling; needs matched larger matrix with
  mechanics-aware bot and possibly a lower-power Commerce deck.
- **Underworld collapse / Spymaster / Black Market / Street Tax recover.**
  Baseline Underworld 10.9% cross WR (7-57); leaders Spymaster 1-11 (8.3%),
  Crime Lord 2-10 (16.7%); both doctrines 1-11 (8.3%). Spymaster's deploy
  draw+lose 1 triggers 116 times but adds to self-life loss (`life_lost=861`,
  all Underworld) and deck pressure; Black Market draw-2/lose-2 accelerates
  deck-out/self-damage; Unit bodies (Cutpurse 2/1, Gutter Guide 2/2) are
  processed as fodder by the bot (Cutpurse played 12/processed 155; Gutter
  Guide 24/129). Street Tax recovery: played 21, resolved 15, **only 3 cards
  recovered across 200 games**; Street Tax is one-shot consumed (not the
  "8 copies stacking per turn" risk described in starter analysis).
  Assassin's Guild activation is mis-scored by baseline (recover unscored;
  only damage 2 scored). Underworld needs bot fixes (recover/Debt/Shield
  valuation, card-text-aware unit value) plus content remediation; don't
  conclude Crime Lord is weak from a 2-10 12-game sample when the faction is
  7-57 overall.
- **Civic Administration + Shield mirrors / Public Works / Tax Collector.**
  Government 39.1% cross WR but Government mirror averages 29.5 turns /
  281.5 actions (only matchup >20 turns; next Commerce mirror 24.4); baseline
  shield_gained=1236 (Government, ~15.5/game across 80 Government games) and
  `units_pinned=48`; matchup Government beats Underworld 15-1 (94%), loses
  to Military 6-10 (38%), Commerce 0-16 and Industry 4-12 (25%).
  Shield is persistent (probe) and absorbs all opponent life-loss because
  all opponent life-loss content uses `deal_damage_to_player` (Dividend,
  Poison, Tariff, Levy, Fine Print, Liquidation, Shakedown, Extortion,
  State of Emergency, Civic Administration activation, Assassin's Guild,
  Street Tax, Salvage, Siege Engine, Trade Magnate, Hostile Takeover? etc);
  only Exploit/Black Market/Extortion/Blood Contract self-cost use
  `lose_life`. Consequences: (a) rules text "each opponent loses N life"
  does not match mechanics (it is damage absorbed by Shield; GAME_RULES 10.3
  says lose-life bypasses Shield); (b) Shield walls drain factions but
  doesn't give Government a proactive clock (Government still loses to
  Commerce 0-16 and Industry 4-16); (c) Public Works gets no baseline bot
  value for Fortify (infra score 12; 78 Fortify triggers, 48 plays, 36 games
  played, WR 55.6%); Tax Collector played 18/processed 132 because 1/2
  body + Levy model weight 3.0 sets 3-mana cost. Candidate designer
  decision: cap/decay/one-turn Shield, clarify lose-life vs damage wording,
  give Government proactive clock or retune Fortify/Levy.
- **Debt package (Brokerage, Open Ledger, Venture Capital, Hostile Takeover,
  Leveraged Buyout, Merchant Guild, Commission Agent, Tax Office).** Debt
  added 646 times in Commerce games but paid/forgiven not measured; probe
  shows Debt is paid only from primary available after refresh, remainder
  forgiven (3 at cap 1 -> paid 1, unpaid 2); Debt cannot produce reach
  or lethal. Cost model add_debt 0.9/point (each x1.25=1.125; scope
  any_opponent 1.0) but Brokerage keyword weight 2.0 vs template raw 2.67;
  Open Ledger activation raw 5.30 -> 3 mana; Merchant Guild 2-mana 3.0
  points (eff 0.60) yet baseline plays 35/activates 44. Starter analysis
  Merchant Guild Brokerage 1->2 changed Debt 93->99 with identical wins
  (22-42) - Debt is low-impact; Commerce wins via other effects. Bot baseline
  ignores add_debt; patched scores it. Recommend: add debt_paid/forgiven
  telemetry; consider replacing some Debt with life drain or make Debt affect
  capacity/next-turn play; don't rely on Brokerage amount alone.
- **Counterattack / Combined Arms Command / Military token package.**
  Baseline bot never sets Counterattack (0 plays, drawn 112) and ignores
  setup Recruit in decisions; military 39.1% cross WR, Vance 1-11 (8.3%),
  Combined Arms 5-7 (41.7%), Captain 5-7 vs Fire Superiority 3-9. Distributed
  probe: 2 copies Counterattack -> 4 Recruit tokens on attack declaration
  (plus setup Recruit = 5 tokens), token blockers legal (31 block actions),
  tokens persist, immediate chump-block capability; with bot fix Counterattack
  becomes a 2-mana 2-token instant blocker/board and Formation turns tokens
  into threats. Starter-analysis crude patch shot Military to 82.8% (300
  tokens; Commerce collapsed to 12.5%); that patch was crude/flat (token=14)
  but signals high sensitivity. Do not tune Counterattack/Combined Arms
  before mechanics-aware model; likely candidates for nerf if post-fix >60%:
  Counterattack 2 -> 1 Recruit (model 3.64 -> 2.32 pts, cost 1 mana?) or
  raise cost; Combined Arms activation/cost or setup token.
- **Tactical Strike / Pin.** 48 plays/pins in 80 Military games (0.6/game);
  model says 3.30 points vs 6.0 budget (eff 0.55) - model views it as
  overcosted 2-mana draw+pin; baseline bot plays it only for draw and picks
  target arbitrarily; pin clears at target's next Start Phase so pin in your
  Development only removes a blocker for this combat. Candidate: reduce to
  1 mana or make pin last through target's next combat/attack if designer
  wants a stronger tempo identity; bot must target highest-value blocker
  and follow with attack; add `pin-prevented-block` telemetry.
- **Informant Ring (`und_card_07`).** Never played in 200 games; model 3.25
  pts vs 6.0 (eff 0.54); 2-mana infrastructure whose only ability is Hit 1
  (attack_declared: deal 1 damage to opposing unit). Both bot (under-prioritized)
  and points model flag as weak; likely candidate for cost/stats/keyword
  redesign rather than pure bot fix.
- **Spare Parts (`ind_card_05`) / Liquidation / Salvage token death.**
  Spare Parts never set baseline; probe shows 1 copy replaces one dying unit
  with one 1/1 token and is then consumed; with 2 copies one dying unit gives
  two tokens; tokens dying trigger Liquidation (draw 1 + drain 1) and Smelter
  Automaton Salvage (gain 1 capacity + drain 1), observed 4 queued triggers
  and 30->28 life, capacity 1->2. No infinite loop because operations are
  one-shot; do not implement "nontoken" restriction on false loop premise;
  still add regression tests for token death triggers and note if operations
  ever become persistent the loop reappears.
- **Street Tax (`und_card_05`).** Baseline 21 plays / 15 resolves / 3 cards
  recovered; two copies in probe both trigger on one Start Phase (trigger
  order prompt), drain 4 total, recover 2 units, skip non-units, both go to
  Graveyard. Model 3.80 pts vs 5.0 budget (eff 0.76); raw drain 2 + recover
  priced 1.54 with scope bug; recovery load is low in actual games (only 3
  recovered) because Underworld units die/process into Processing Zone, not
  Graveyard, and operations are often held/never set by bot. Evaluation
  target: track recover attempts vs successes and recovered card replayed;
  consider increasing graveyard feed or reducing drain if Underworld rises.
- **Op one-shot/telemetry semantics.** Every operation resolves once and is
  consumed to Graveyard; `BalanceMetrics` calls successful resolution
  `operations_resolved` and only no-target failure `operation_consumed`
  (baseline 593 vs 1). This is a naming/tooling trap for future analysts.

### 3.5 Exploits / loops / rules-edge findings (summary; probes in §2.1)

1. **No infinite loops found in current I-48 content.** Spare Parts token
   replacement is finite because Operations are consumed. Token death still
   emits `unit_destroyed` and triggers Spare Parts/Liquidation/Salvage;
   tokens do **not** emit `unit_deployed` (Counterattack/Combined Arms tokens
   don't trigger Dividend/Spymaster/Halden) - document whether intended.
2. **Counterattack tokens can block the attack that created them** (ready;
   summoning sickness only blocks attacking/commit, not blocking) and then
   persist; 2 copies = 4 tokens + setup Recruit; huge defensive/tempo swing
   not visible to baseline bot.
3. **Shield is global vs all opponent life-loss** (all opponent drain is
   `deal_damage_to_player`), with rules-text "loses life" mismatch; persistent
   with no cap; creates 29.5-turn Government mirrors in baseline. Also
   `BalanceMetrics` does not count shield absorbed or setup Shield.
4. **Debt overflow is forgiven** (3 Debt vs cap 1 paid only 1); unpaid Debt
   is pure no-op; primary-only; no telemetry for paid/forgiven.
5. **Self-life costs can self-eliminate** (Exploit/Black Market/Extortion/
   Crime Lord); baseline bot does it at 1 life (probe).
6. **Pinned units are still treated as blockers by baseline bot**; pin clears
   at victim's Start Phase, so only same-turn block denial; `PlayerView`
   leaks opponent face-down operation trigger/instance while pending.
7. **Rule edge to clarify with designer:** tokens can be pinned (`pin_unit`
   targets `opposing_unit` incl. tokens); tokens cannot go to Graveyard/hand;
   setup persistent effects are applied before event_log reset so no
   telemetry; `lose_life` op has no target/opponent variant.

---

## 4. Proposed bot/AI evaluation and mechanics-balance framework

Status: **Proposed.** Implementation details can be staged; none of this
changes a designer-owned rule. It is written so a future implementation agent
can land it in small PRs behind tests.

### 4.1 Bot/Policy tiers and when to use each

| Policy ID (versioned) | Implementation | Purpose | Used for balance verdicts? | Gate/use |
| --- | --- | --- | --- | --- |
| `random_legal@1` | Existing `RandomBot` (uniform over legal non-concede actions, caller `DeterministicRng`) | Fuzz/invariant/determinism smoke; floor check; policy-diversity sanity | No (never as sole evidence) | Per-PR 1-2 games all formats; fuzz suite; sanity that heuristic beats random (e.g. >=90% over paired seeds, 1v1) |
| `heuristic_v1@f6d064a` | Frozen copy of committed `HeuristicBot` (baseline) | Historical continuity; measurement of policy bias; regression comparison | Only as one member of a cross-bot set, never alone | Release/quick reports optionally log its rate; used to quantify drift when the live bot changes |
| `heuristic_v2_mechanics` | Committed `HeuristicBot` rewritten/fixed per §4.2 | **Default balance bot** for all simulation, gates, and reports | Yes (primary) | Must pass bot coverage/decision tests; report includes policy id + source hash |
| `heuristic_v2_alt_*` (1-2 variants) | Same code with small parameter profiles (e.g., text-aware card values on/off, operation/unit preference, shield weight +/-) | Policy-sensitivity envelope; detect conclusions that depend on arbitrary weights | Used to validate robustness, not as primary gate | Run at quick sample on both seed banks for tuning candidates |
| `offline_oracle_search` (optional, offline only) | 1-ply/2-ply beam/rollout using cloned engine states and deterministic scoring; **full information, simulation only** | Exploit/bug finder and upper-bound sanity ("perfect-info player wins X% with card Y"); never shipped as AI, never used to justify hidden-info balance claims | No (exploratory/triage only) | Target probes for suspected loops/exploits; report explicitly as offline oracle |

Policy rules:
- All seats in a balance match use the **same** policy (self-play policy
  comparison). Mixed-policy games (heuristic vs random) are harness sanity
  checks only and are labelled separately.
- Every report records `bot_policy` (id + version/hash), content commit/hash,
  seed, options, and `max_actions`. `bot: "heuristic"` alone is insufficient.
- Tuning rule (aligns with `TESTING.md` §7.4): **never tune content from a
  single bot and single seed bank.** Require direction agreement across at
  least two policies (e.g. `heuristic_v2_mechanics` and either the frozen
  baseline or an alt profile) and two seed banks, or explicitly label the
  result as bot-specific and fix the bot first. `P-13` (Proposed: one
  heuristic policy + RandomLegal baseline for alpha, additional difficulty
  tiers post-vertical-slice) is respected: these tiers are evaluation
  policies, not shipped difficulty levels.

### 4.2 Bot coverage contract and required `HeuristicBot` fixes

**Closed-vocabulary coverage (must-have).**
1. Define explicit scoring for every effect op in the schema/`EffectExecutor`:
   `deal_damage`, `deal_damage_to_player`, `discard_random`, `draw_cards`,
   `gain_life`, `lose_life`, `gain_resource_capacity`, `spend_resource`,
   `modify_stats`, `destroy_permanent`, `return_to_hand`, `extra_processing`,
   `extra_activation`, `create_token`, `gain_shield`, `add_debt`, `pin_unit`,
   `recover_unit`. Maintain a bot-side `SCORED_OPS` list and a unit test that
   compares it against the engine op list; adding an op to the engine/schema
   without updating the bot must fail `heuristic_bot_test`.
2. Treat every op in `TARGET_CARD_OPS`/`TARGET_PLAYER_OPS` as a targeted op
   (currently `pin_unit`, `add_debt` are missing from `TARGET_OPS`). Score
   targets with the same semantics as the engine (`each` has no single target;
   non-each targeted effects use the engine's index-aligned target array).
3. Handle `each` variants explicitly for all ops that appear with `each=true`:
   in current content `deal_damage`, `deal_damage_to_player`, `modify_stats`,
   `discard_random`, `add_debt` (plus future ops by contract). `discard_random`
   each must score per opponent hand count.
4. Trigger/ability value: at minimum, card value/deploy/keep/process/attack
   heuristics must include visible ability text effects for static, triggered,
   and activated abilities (use ops/triggers present in `card.abilities` /
   `effect` data; never hardcode content IDs). Map each trigger type
   (`turn_started`, `turn_ended`, `attacked`, `attack_declared`,
   `unit_deployed`, `leader_deployed`, `leader_destroyed`,
   `unit_destroyed`, `infrastructure_deployed`) to a frequency/value policy
   or an explicit documented ignore decision; add tests. If a token definition
   is needed for valuation, derive from content/token runtime or treat tokens
   as 1/1 bodies with explicit token table; do not assume card IDs.
5. Target/tie-break policy: when scores tie, use a documented canonical
   comparator (e.g., action priority, numeric instance ids, not raw
   lexicographic JSON of digits); add target-selection tests for every
   targeted op.

**Mechanics-aware behaviors (must-have for `heuristic_v2`).**

| Area | Required behavior | Regression test (can mirror §2 probes) |
| --- | --- | --- |
| Tokens | Value token creation (body/board slot); set Counterattack/Spare Parts and other token-only ops; value setup tokens (doctrine/leader visible); understand token bodies in combat/blocking and card value | Hand-only Counterattack/Spare Parts -> `set_operation`; token-only Staying op potential > 0 |
| Shield | Damage-to-player score = life damage weighted higher + absorbed Shield value; lethal iff `amount >= life + shield`; block utility compares unblocked damage after Shield and only blocks if life/shield loss exceeds blocker cost; own Shield has positive value | `_score_damage_player(5)` with shield 0 vs 5 differs; lethal checks use life+shield; shield-block probe skips chump block |
| Debt | Value Debt added to opponent by target primary capacity (paid) and small value for forgiven overflow; never score self Debt as benefit; track self/opponent debt | `add_debt` targeted/each scores >0 for opponent, <0 self; Brokerage/Open Ledger valued |
| Pin | Value pin by target unit value/power and whether you can attack this turn; exclude pinned units from blocker pool; prefer pinning highest-value blocker before a lethal/favorable attack; do not assume pin stops victim's next turn (it clears at their Start Phase) | Pinned blocker attack probe (attack); Tactical Strike picks 5/4 over 2/1; pinned units not in `_blocker_pool` |
| Graveyard recovery | Check own Graveyard (public `view.you`/zones) for topmost Unit(s); value only when a unit exists and hand/deck state can use it; don't overvalue when hand full/low deck | Street Tax/Assassin's Guild value with vs without unit in Graveyard |
| Self-damage | Never choose an action that can self-eliminate unless it produces immediate opponent elimination first; treat `lose_life >= own life` as `-LETHAL_BONUS` | Exploit at 1 life -> `end_phase`; Extortion/Black Market/Crime Lord low-life tests |
| Discard each | Value opponent discard each by hand count; zero for empty hands | Audit/Shakedown/State of Emergency scoring increases with opponent hand |
| Combat triggers | In attack declaration, account for visible opponent `attacked`/static keywords (Ambush, Levy, Garrison) and own `attack_declared` buffs (Formation, Vanguard Scout, Hit/Poison/Barrage) and tokens from attacked triggers (Counterattack) when visible/owned; at least don't systematically ignore them; include deterministic simulation of simple blocker assignment with Shield | Attack/block probe tests; military board with Ambush/Levy visible should change attack score |
| Processing/curve | Keep utility units (text value included); prefer playing legal curve over processing; process only surplus/low-value units; never process if it prevents a legal deploy that turn unless deck/ramp value exceeds; include tests for Tax Collector/Street Peddler/Cutpurse/Formation Drummer style utility bodies | Bot deploys a 2/1 utility unit with 2 mana instead of processing it for ramp when no better play; hand/curve scenario |

**Decision/behavior probes to codify in `tests/unit/ai/heuristic_bot_test.gd`:**
- Determinism: same view/legal -> identical action; full seeded replay hash
  identical across two engines; random bot honors rng; no `randi`/clock.
- Op/target coverage: table-driven test for each op scoring direction and
  each targeted op's chosen target; `pin_unit`/`add_debt` target tests.
- Hidden-information isolation: construct two states with identical public
  view but different opponent hidden hand/deck; bot choice must be identical
  (or explicitly assert bot never reads hidden fields). Also assert
  `PlayerView` redaction for every pending type and every seat.
- Edge cases: self-lethal, last-card draw/deck-out, no-deck processing,
  pinned blocker, shield lethal/block, empty graveyard recovery, zero-cost
  repeatable ability guard, concede-only fallback.

### 4.3 Determinism, replay, invariants, and hidden-information checks

1. **State invariants every action** (extend `BatchRunner._invariants_hold`
   and test helpers): life >= 0, shield >= 0, debt >= 0; 0 <= available <=
   capacity? (capacity can rise; available cannot exceed capacity); every
   zone id unique and in exactly one player zone; card zone matches; tokens
   never in deck/hand/graveyard/processing/operation/leader_zone and
   `is_token` card exists only on battlefield; `pinned` only on battlefield
   unit/leader; operation_zone only operations; leader zone only leaders;
   pending decision references valid cards/seats; no pending triggers with
   stale sources; state next ids monotonic; event sequence monotonic.
2. **Replay/determinism CI:** existing golden replay + fresh-process
   double-run for one fixed seed per policy/format; assert identical
   canonical hash, event log hash, winner/turns/actions. Add `--replay-check`
   to `balance_report.py` or a test that runs `BatchRunner.run_match` twice.
   Ban unseeded randomness/time in `src/core`, `src/ai`, `src/sim` via
   existing `seeded_randomness_test` plus grep test for `randi(`, `randf(`,
   `Time.`, `OS.get_ticks`, `RandomNumberGenerator` without seed.
3. **Hidden-information redaction suite:** For every pending type
   (`operation_trigger`, `ability_trigger`, `trigger_order`, `combat`) and
   every viewer seat/team, assert projected view contains only allowed keys
   and no opponent hidden data: no opponent hand identities, deck identities/
   order, face-down operation identities/triggers/effects, opponent private
   doctrine effects, seed (recommended remove), or full state pointers.
   Specifically add regression: attacker view during defender
   `operation_trigger` must not contain operation `instance_id`/`trigger`/
   `context`; own `trigger_order` still exposes count/own candidates only.
4. **Provenance:** Reports include engine/content/bot source hashes, bot
   policy id, seed list, `max_actions`, scenario-probe version, and
   `bot_coverage` manifest (`ops_covered`, `triggers_covered`).
5. **Fuzz:** Extend `fuzz_random_legal_test.gd` to cover token/Shield/Debt/
   Pin/Recover actions, every new pending decision type, multi-player target
   choices, and assert invariants + no mutation on rejected actions. Add bot
   fuzz: for randomized legal views/actions, `choose_action` returns a
   legal action for the seat or `{}` only when no non-concede legal action.

### 4.4 Confidence and uncertainty discipline

- Report `wins-decided (n)` and Wilson 95% CI for every win rate; never a
  point estimate alone. Treat `n<32` per faction/matchup as directional.
- Paired comparisons: hold seed bank fixed across variants (same seed per
  pairing/game index); report paired difference in wins (and CI/sign test).
  Run at least two seed banks for tuning decisions (e.g., `1000` and
  `20261227`; release certification `20261226` as configured).
- Suggested minimum sample tiers (aligning with existing `TESTING.md` /
  starter analysis proposal):
  - PR/smoke: 1-2 games/ordered pairing (determinism/legality/coverage only).
  - Exploratory screen: 4-8 games/ordered pairing (100-200 games; ~32-64
    cross games/faction; Wilson CI ~+/-12-17 pts) - for direction and outliers
    only.
  - Quick balance gate: 40 games/ordered pairing (1,000 games; ~320 cross
    games/faction; CI ~+/-5.5 pts), 2 seed banks; Leader/Doctrine entries
    >=40-80 games each.
  - Release certification: 100 games/ordered pairing (2,500 games; +/-3.5 pts/
    faction; +/-6.9 pts/matchup), scenario probe + cross-bot sensitivity
    envelope.
- Policy sensitivity: report `bot_policy_range` = min..max faction WR across
  the policy set on the same seeds; if the range exceeds ~10-15 points or
  policy rank order differs, label the balance result **unresolved** and fix
  bot coverage/weights before tuning. Compare candidate changes only on
  paired seeds; do not chase noise from one seed/policy.
- Card/Leader/Doctrine metrics: report raw controller WR *and* within-faction
  residual (card WR minus same-faction/leader baseline in same games), play
  rate per game, processed rate, and sample n. Keep `release-requirements`
  card/roster minimums as broad sanity gates but increase them or add
  CI/overlap checks before using them as tuning triggers (e.g., 25-75% card
  band with min 12 games currently flags almost every card in a 77%-WR
  faction, as baseline data shows; make card flags relative to faction and
  require larger n).

### 4.5 Content outlier detection and cost-model calibration loop

**Analytics output (new tool `tools/balance_outliers.py`, Proposed):**
consume one or more report JSONs + `data/sim/card-cost-model.json` + content
+ scenario probe JSON; emit Markdown/JSON with:
- Card table: cost, MV, points, tier budget, efficiency, stats/keyword/ability
  breakdown, drawn/played/processed/destroyed, controller WR raw + CI +
  within-faction residual, ability activation/trigger rate, never-played flag,
  cost-vs-empirical residual; flags: `never_played`, `skewed_wr`, `efficient+
  overperforming (undercosted?)`, `inefficient+unplayed (overcosted/weak?)`,
  `high mechanic impact`.
- Leader/Doctrine table: WR with CI (n>=40), mirror/activation counts, setup
  bonus raw points, matchup splits; flags relative to faction baseline.
- Mechanic table: per-faction per-game counters, win rate when mechanic used,
  utilization, waste/failure counters; flags for dead mechanics (low
  occurrence) and dominant mechanics (high correlation with wins).
- Cost-model diagnostics: default-scope/default-weight violations, keyword
  weight vs template raw-effect divergence, unpriced doctrine persistent
  effects, rounding gaps >1.5 points, MV cliff list.

**Cost-model calibration checklist (deterministic model, empirical weights):**
1. Fix `_effect_scope`: self-benefit untargeted ops (`draw_cards`,
   `gain_life`, `lose_life`, `create_token`, `recover_unit`,
   `extra_processing`, `extra_activation`) should use a player/self scope
   (1.0), not fallback `any_unit` 1.1; `gain_shield` should use explicit
   player-self value (currently `self` 0.8 discounts Shield). Probe counted 24
   direct ability effects across 17 definitions changing points (no MV
   changes at current thresholds; examples in §3.1). Add unit tests for
   `effect_points`/`_effect_scope`.
2. Reconcile keyword points with templates: either derive
   `cost_points_per_amount` from the template's effect/ability points
   (single source of truth) or mark each manual override with rationale and
   add a drift warning test. Current ratios range 0.75x (Brokerage) to 5.21x
   (Fortify) - major source of card-cost mismatch (e.g., Levy/Fortify weights
   make Government bodies cost 2-3 mana for 1/2-2/2 stats; Overclock/Formation
   weights dominate bodies).
3. Model repeatable/static/activated/`each` effects with frequency/board/
   player-count parameters: activated abilities get expected activations per
   game (Infrastructure/Doctrine engines like Fabrication Yard/Assembly Line/
   Power Foundry/Open Ledger); static auras get expected board width; `each`
   effects get expected target count (and FFA player count per E-19);
   `modify_stats` weights should distinguish buff vs debuff/beneficiary and
   duration; draw/life/debt weights should reflect actual game impact, not
   raw equal scaling.
4. Give Doctrine persistent effects an explicit budget line (or report
   equalization): setup Shield 3 raw ~1.44, setup token ~1.65, setup draw
   ~1.54, +3 life ~1.15, auras ~0.55; currently unpriced and 3x-spread across
   doctrines. Decide whether this is intentional identity or needs
   pricing/telemetry.
5. Address `ceil` cliffs: many cards leave 1.5-2.75 points of budget unused
   (Tactical Strike/Informant Ring/Fabrication Yard/Merchant Guild/etc. land
   at 2 mana from 3.0-3.3 points). Either adjust point weights/card numbers
   so intended-MV cards fill budgets or document that low-raw utility cards
   pay a minimum 2-mana floor; measure correlation of efficiency with play/
   win residual after bot fixes.
6. Calibration loop: propose weight/parameter changes -> update
   `data/sim/card-cost-model.json` -> `python tools/card_cost.py --apply
   --check` (never hand-edit costs; remember `apply` always writes
   `generic=MV-1, pips={faction:1}` and only checks non-directive activated
   ability costs; hand-update `rules_text` if cost words are embedded) ->
   content validator/scenario probe -> bot coverage tests -> paired quick
   simulation across bot ensemble and two seed banks -> outlier report;
   accept only if outliers shrink without breaking release bands/faction
   identity; record decision + evidence. Keep deterministic integer costs.

**Outlier triage loop (mandatory before any content change):**
`detect (CI-aware, across bots/seeds) -> replay anomalous seeds and inspect
bot decisions + event log -> verify rules/mechanics probe and card cost
breakdown -> classify {rules bug/exploit, bot artifact, cost-model weight,
content power, structural/matchup, variance} -> smallest reversible change
(bot fix; cost weight/content number; rules clarification; or content
addition/designer input for identity) -> paired re-run across bots/seeds +
regression test -> document.`

### 4.6 I-48 mechanics acceptance criteria and telemetry

Current `BalanceMetrics` gaps: setup persistent effects are not logged/counted
(Combined Arms setup token, Civic Administration setup Shield, Open Ledger/
Black Market setup draw; `_setup_state` applies persistent effects then
clears `event_log`), `shield_absorbed` events are not counted,
`debt_collected` paid/unpaid are not counted, failed recovery/empty graveyard
is not counted, `operations_consumed` name is confusing (counts only failed/
no-target ops), `post-setup decks/draws` exclude opening hand ("drawn" is
in-game draws only), and there is no source attribution for self-life loss.
Proposed acceptance table (criteria are **Proposed**, pending designer
confirmation of the mechanics):

| Mechanic | Acceptance criteria (Proposed) | Required telemetry/events |
| --- | --- | --- |
| Tokens | Token cards viable (faction/leader in band); no degenerate token count/game; no infinite creation; tokens never enter Graveyard/hand; token blocks/formation interactions understood | `tokens_created` split by source/card (including setup; emit after setup log reset or initialize counters from state), tokens_destroyed, tokens_blocking/dealt damage, max battlefield tokens; unit_destroyed payload token flag |
| Shield | Shield decks not stalling (mirror average turns <=16, deck-outs <=5%); Shield does not nullify an archetype (matchup bands); choose persistence/cap/decay via designer; rules text matches op semantics | `shield_gained` by source; add `shield_absorbed` (from `shield_absorbed` event) and `damage_to_life` vs `damage_to_shield`; shield at game end; current `damage_to_players` double-role undercounts quality of effect damage (uses amount, not actual life loss) |
| Debt | Debt measurably costs victim resources (paid/added target; win-rate shift when paid>=2); not dead weight; bot values it; decide unpaid forgiveness/primary-only | `debt_added`; add `debt_paid`, `debt_forgiven` from `debt_collected`; source; per-turn capacity at collection |
| Pin | Pin used meaningfully (play rate, target value, follow-up attack/block prevented); clears correctly; rules clarity whether it stops next attack (currently no) | `units_pinned`; add pin target card kind/value, attacks/blocks prevented, pinned-then-attacked flag, pin cleared events |
| Graveyard recovery | Recovery succeeds when graveyard has units, not wasted; recovered cards replayed at non-trivial rate; no loop/deck-out abuse | add `recover_attempts`, `cards_recovered`, `recover_noops_empty_graveyard`, `recovered_cards_played`, source |
| Self-damage/life costs | No bot self-eliminations from life-cost actions; self-cost choices only when value justifies risk; life totals tracked | `life_lost` by source/card (add source/card_id to event payload); `self_eliminations`; bot tests |
| Operations | Operations set/resolved/failed tracked; one-shot consumption clear in docs/UI; no never-played operation cards after bot fix | `operations_set`, `operations_resolved`, `operation_trigger_failed`, `operations_consumed` rename or document, set/played by card; exhausted vs failed split |
| Combat/triggers | Attack decisions include visible `attacked`/`attack_declared` effects; no shield-blind lethal; formation/ambush telemetry | Existing attack/block/damage counters + `attack_triggers_resolved` by keyword/source; lethal/trade outcome audit; check game lengths |

### 4.7 Risks, open questions, and coordination with designer decisions

- **Unresolved designer mechanics (I-48 Proposed):** Shield persistence/cap/
  decay and whether all "loses life" card text should be damage (currently
  absorbed) or true life loss; Debt unpaid forgiveness and primary-only
  collection; Pin duration/clear timing (same-turn block denial vs skipping
  next attack); Recover topmost fixed vs choice; token summoning sickness/
  block-now rule and whether tokens should trigger `unit_deployed`/other
  triggers; whether Operations remain one-shot consumed (if not, Spare Parts
  token loop concern returns). Keep these configurable and do not silently
  change them while tuning numbers.
- **Bot/evaluation risks:** weights uncalibrated (`LIFE_WEIGHT=4`,
  `KILL_WEIGHT=6`, `LETHAL_BONUS=10000` etc); content-aware card values
  needed to avoid hardcoding; policy overfitting/circular tuning (cost model
  fitted to bot); hidden-info leaks in shared `PlayerView`;
  report provenance missing; single-seed/single-bot tuning; performance cost
  of lookahead/search; `P-13` scope (do not ship new difficulty tiers now;
  evaluation ensemble only).
- **Cost-model risks:** fixing scope defaults/weights can move printed costs
  or invalidate manual rules text; keyword templates and keyword weights can
  drift again after I-48; `each`/static/activated pricing is crude; rounding
  cliffs; FFA scaling (E-19) needs expected-player-count parameter.
- **Measurement risks:** first-player skew (baseline 58% overall, mirrors
  60%; starter analysis had 55-65% in some configs) confounds faction WR;
  card WR selection bias; small leader/doctrine matrices (12 games -> wide
  CIs); setup telemetry absent; scenario probe is synthetic/not a win-rate
  estimate; external temp/worktree cleanup can interrupt long runs (keep
  outputs in private temp dir and verify JSON completeness/error count).
- **Recommended next steps (ordered):** (1) land hidden-info redaction +
  deterministic invariant/coverage tests (fast, low risk); (2) implement
  `heuristic_v2_mechanics` per §4.2 with tests and bot-policy id in reports;
  (3) re-run baseline vs patched matched quick matrix on 2 seed banks, fix
  content/bot outliers using §4.5 triage; (4) fix cost-model scope/keyword
  drift and add outlier tooling; (5) send designer the I-48 open questions
  with probe evidence (especially Shield semantics/text, Pin timing, Debt
  forgiveness, token triggers); (6) only then tune starter/full-pool numbers
  against release bands.

## 5. Concrete temp findings and recommended next steps

### 5.1 Findings that change immediate work (highest leverage first)

1. **Do not tune I-48 cards/factions against committed `HeuristicBot`.** It
   never sets Spare Parts/Counterattack, ignores Shield/Debt/Pin/Recover in
   scoring/combat, mis-targets pin and pinned blockers, and self-destructs
   with life-cost abilities at 1 life. Its output understates usage of every
   new mechanic (baseline vs patch: tokens 74->190, pins 10->68, recover 4->7,
   shield 613->738, debt 301->433, ops resolved 281->373 per 100 games) and
   changes card play rates massively (Spare Parts 0->63, Counterattack 0->49,
   Tactical Strike 10->68, Street Tax 14->38).
2. **Fix shared `PlayerView` redaction before network reuse:** remove/limit
   `seed` exposure and redact `operation_trigger` pending identity/trigger for
   non-controllers (probe attacker saw defender face-down operation
   `instance_id=84`, trigger `attacked`). Bot itself is clean (view+actions
   only, deterministic).
3. **Correct the record on I-48 rules:** Operations are consumed after one
   trigger -> Spare Parts is not an infinite loop (don't implement T-4 for a
   false loop); Street Tax is one-shot per copy, not recurring stacking;
   Counterattack tokens can block immediately; Shield persists and absorbs
   all opponent drain (all opponent life loss uses `deal_damage_to_player`);
   Debt is primary-only, one-shot paid, remainder forgiven; Pin clears at
   victim Start Phase (same-turn block denial only). Update rules text or
   op semantics for "loses life" vs damage if Shield design stays.
4. **Fix telemetry before trusting mechanic balance:** setup persistent
   effects not counted (Combined Arms token, Civic Shield, setup draws), no
   `shield_absorbed`, no `debt_paid`/`debt_forgiven`, no recovery no-ops/
   replayed, `operations_consumed` naming trap, `damage_to_players` uses
   pre-shield amount. Add these counters/events and include source card ids.
5. **Repair the cost-model foundation before calibration:** self-op scope
   default bug (draw/token/etc 1.1x, Shield 0.8x), keyword weights vs
   template divergence 0.75x-5.21x, unpriced Doctrine persistent effects
   (0.55-1.65 raw), rounding cliffs, flat activated/static/each weights.
   Model total currently has weak/inverted relation to simulated faction
   WR (Spearman -0.30); do not use raw efficiency as tuning truth.
6. **Outliers to re-test with fresh bot and larger samples (not verdicts):**
   Commerce/Marlow/Open Ledger/Venture Capital (baseline cross WR 84.4%;
   Leaders 83-92%, Doctrines 75-83%, n=12); Industry/Assembly Line (76.6%
   cross; 395 activations/80 games; starter tier1 analysis showed big drop
   when swapped); Government Civic Administration/Public Works/Shield
   mirrors (29.5-turn Gov mirror, 0-16 vs Commerce, 15-1 vs Underworld,
   Tax Collector processed 132 vs played 18); Underworld/Spymaster/Black
   Market/Street Tax (10.9% cross; 3 cards recovered/200 games; units
   processed as fodder); Military/Marshal Vance/Counterattack/Combined Arms
   (39.1% cross, Vance 1-11, Counterattack never set baseline; probe shows
   4 tokens on attack declaration for 2 copies, can block immediately);
   Tactical Strike (model eff 0.55, baseline arbitrary target; pin needs
   attack follow-up); Informant Ring (never played, model eff 0.54);
   Debt cards (low impact, no paid telemetry); Spare Parts/Liquidation/
   Salvage token-death triggers (finite but real synergy).

### 5.2 Recommended next steps (actionable order / PR slices)

1. **PR A - Hardening/redaction (small, safe):**
   - `PlayerView`: redact `operation_trigger`/hidden-source pending for
     non-owner seats; remove `seed` from projected view (keep in match config/
     engine state) or gate behind host-only; add tests per pending type/seat.
   - Extend invariants + hidden-info tests; add provenance (`bot_policy`,
     content hash) to `BatchRunner.run_match`/balance reports.
2. **PR B - `heuristic_v2_mechanics` (required before any balance tuning):**
   - Implement §4.2 fixes + table-driven tests from §2.2; add op/trigger
     coverage test; add text-aware card value/deploy/keep for visible
     abilities/keywords; fix processing policy; make pin value require attack
     follow-up (don't play Tactical Strike at Development with no attackers/
     no planned combat); consider attack-trigger threat; keep deterministic.
   - Save frozen baseline as `heuristic_v1` reference; report policy id.
3. **PR C - Telemetry + mechanics acceptance instrumentation:**
   - Emit/aggregate setup persistent effects after setup reset or initialize
     counters from state; add `shield_absorbed`, `damage_to_life`,
     `debt_paid`, `debt_forgiven`, `recover_attempts/noops/replayed`,
     `operations_set/failed/consumed` names, self-life-loss source/elimination
     reason; update `release-requirements` doc descriptions if changed.
   - Add mechanics unit/regression tests: token death triggers (Spare Parts/
     Liquidation/Salvage), Counterattack immediate block, Shield persistence +
     lose_life bypass, Debt overflow, Pin lifecycle, Street Tax two-copy
     recovery; scenario probe remains coverage gate.
4. **PR D - Cost model correctness + outlier tool:**
   - Fix `_effect_scope` defaults; add tests; reconcile keyword weights with
     templates (or documented override table + drift check); add Doctrine
     persistent budget diagnostics; add `tools/balance_outliers.py` with
     CI-aware within-faction card residuals, leader/doctrine matrix CIs,
     mechanic usage, cost-model divergence.
5. **PR E - Re-baseline & designer gate:**
   - Re-run matched baseline-vs-v2 quick suites on two seed banks (e.g.
     quick: 40 games/ordered pairing = 1,000 games; plus 200-game screen),
     inspect outliers, then tune numbers/content with paired cross-bot rule.
   - Present designer with I-48 open questions + probe evidence (Shield
     persistence/damage semantics, Pin timing, Debt forgiveness, token block/
     deploy triggers, operation one-shot) before locking content.

---

## 6. Assumptions and limitations

- Snapshot baseline `f6d064a`; I-48 mechanics are **Proposed** pending
  designer confirmation; numbers/costs are provisional Implementation choices.
  Only one generation/format content pool; no dual-faction/coalition cards in
  data, so bot/coverage conclusions target 1v1 content and starter decks.
- `HeuristicBot` is a heuristic, not a solved game AI; all reported win rates
  are policy-relative. The temporary patch is intentionally minimal/diagnostic
  (flat weights, no search, naive pin timing, no triggered/static text in
  attack score) and is not a proposed final implementation.
- Sample sizes: 200-game baseline faction matrix (n=64 cross/faction) seed
  20261227, 8 games/ordered pairing (this run's leader/doctrine matrices were
  invalidated by an external temp-worktree cleanup mid-run; those rows were
  rerun separately as 120 leader + 120 doctrine games, 3 games per entry per
  opponent, 12 games/entry); matched bot comparison 100 games/bot (n=32 cross/
  faction), seed 20261227, 4 games/ordered pairing; scenario probe synthetic;
  mechanic probes synthetic deterministic states (not random samples).
  Original worktree `ic_spike_bot` was deleted externally mid-run; all final
  artifacts were kept/recreated under `ic_bot_mech_spike` (private temp dir).
  Re-run with fresh worktree copies for reproducibility; no repository code
  other than this report was changed.
- Wilson 95% CIs are approximate; leader/doctrine 12-game CIs are very wide
  (e.g. 4-8 is 33% [14-61%], 1-11 is 8% [1-35%]); do not treat differences
  within CI as established. Card win-rate-when-played is confounded by
  faction/leader/deck/selection; no causal claims made.
- Scenario probe measures isolated signal in a fixed synthetic board; it is a
  coverage/regression harness, not a balance ranking. Cost-model points are
  deterministic pricing inputs, not measured win probability; `--apply`
  rewrites costs/MV only and manual rules text/cost words must be updated
  separately.
- The machine was under heavy parallel load from other agents' Godot jobs;
  a 600s background timeout killed one earlier patched run (no output was
  used); final runs reported here completed with 0 errors and valid JSON
  (verified counts) and are the ones cited. Other temp dir names in
  `C:\Users\Andrew\AppData\Local\Temp\opencode` belong to other tasks/agents
  and were not modified.

---

## 7. Exact commands, seeds, sample sizes, and artifacts

All temp work is under `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_bot_mech_spike`
(scripts/reports) and its `base_project` subdir (pristine baseline copy with
true `f6d064a` `heuristic_bot.gd` restored via
`git -C C:\Users\Andrew\iron-charter show f6d064a:src/ai/heuristic_bot.gd`);
patched-bot copy was `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_spike_bot_sandbox`
(`patched_v2_heuristic_bot.gd` snapshot saved in temp; `patched_v1...` was a
pre-fix snapshot used only for the earlier probe, superseded by v2 for the
matched run). No files were written into `C:\Users\Andrew\iron-charter` except
this report.

Environment: `GODOT_BIN=C:\Users\Andrew\.cache\janus-tools\Godot_v4.8-stable_win64_console.exe`;
Python `C:\Users\Andrew\iron-charter\.venv\Scripts\python.exe` (3.13.9).

| # | Command (pattern) | Seed / sample | Result / artifact |
| ---: | --- | --- | --- |
| 1 | `godot --headless --path <baseline_copy> --script res://tools/balance_report.gd -- --out <out> --seed 20261227 --games-per-pairing 8 --games-per-leader 3 --games-per-doctrine 3 --max-actions 2000 --bot heuristic --formats 1v1 --no-scenario` | seed 20261227; 200 faction games 0 errors; leader/doctrine rows in that file invalidated by external cleanup (not used) | `base_1v1_s20261227.json`; summary `base_fm_summary.txt` |
| 2 | `godot --headless --path <base_project> --script res://tools/balance_report.gd -- --out <out> --seed 20261227 --games-per-pairing 0 --games-per-leader 3 --games-per-doctrine 3 --max-actions 2000 --bot heuristic --formats 1v1 --no-scenario` | seed 20261227; 120 leader + 120 doctrine games, 12 games/entry, 0 errors, 515.8s | `base_roster_s20261227.json`; summary `base_roster_summary.txt` |
| 3 | Same `balance_report.gd` with `--games-per-pairing 4 --games-per-leader 0 --games-per-doctrine 0 --formats 1v1 --no-scenario --seed 20261227`, baseline copy | seed 20261227; 100 games, 0 errors, 283.3s | `cmp_base_n4.json` |
| 4 | Same as #3 on patched sandbox (`patched_v2`) | seed 20261227; 100 games, 0 errors, 262.9s | `cmp_patch_n4.json`; comparison `compare_cmp.py` output |
| 5 | `godot --headless --path <base_project> --script res://tools/balance_report.gd -- --out <out> --seed 1 --games-per-pairing 0 --games-per-leader 0 --games-per-doctrine 0 --max-actions 200 --bot heuristic --formats 1v1` (scenario enabled) | synthetic, no match games | `scenario_base.json` (ok=true, 91/91 abilities, 17/17 ops) |
| 6 | `godot --headless --path <copy> --script res://tools/spike_mechanics.gd -- --tag baseline` / `--tag patched` | synthetic deterministic probes | printed `SPIKE|...` lines in §2.1/§2.2 (saved in shell logs; script at `base_project/tools/spike_mechanics.gd` and sandbox copy) |
| 7 | `python cost_audit.py`, `python cost_scope_fix.py`, `python stater_corr.py`, `python life_ops.py` | read-only import of `tools/card_cost.py`/content/report JSON | `cost_audit.json`, `base_fm_summary.txt`, console tables in §3.3 |

Wilson helper / summaries in `analyze_report.py`, `extra_fm.py`,
`compare_cmp.py`, `life_ops.py`, `compare_cmp.py` (all temp scripts in
`ic_bot_mech_spike`). `tools/card_cost.py --check` was not modified; content
validator/pytest were not rerun for repo changes because no repo code/content
was changed (only this docs report is new).

### 7.1 Quick path to re-run when implementing framework

```powershell
# 1) Read-only checks from the repo (expected green baseline)
python tools/validate_content.py
python tools/card_cost.py --check
python tools/ci.py   # includes headless tests/framework gates

# 2) Standard balance report (after bot/telemetry changes)
$env:GODOT_BIN = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
python tools/balance_report.py --profile quick --seed 20261227 --out-dir <temp>
python tools/balance_outliers.py <temp>/balance-report.json   # proposed tool

# 3) Determinism/replay smoke (same seed twice, fresh processes)
python tools/sim.py --games 2 --seed 1 --p1 industry --p2 military --bot heuristic --max_actions 800
```

---
