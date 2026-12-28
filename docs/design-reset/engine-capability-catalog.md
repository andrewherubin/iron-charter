# Engine Capability Catalog & Cohesive Mechanic Library Spike

**Status:** Report only (spike deliverable). No existing repository file, rule, content, test, or branch was modified; nothing was committed or pushed. This is the only new file.
**Snapshot:** `main` at `403760d` ("reset: cut over live game to Gen-1 reset alpha", 2026-12-28); rules `GAME_RULES.md` v0.2; `rules_version` `0.2-reset`; registry `data/content/effect-vocabulary.json` v0.10.0; live pool 65 cards / 10 Leaders / 10 Doctrines / 13 keywords / 2 tokens / 10 decks / 118 compiled abilities. Legacy 56-card content is archive-only.
**Read-only inputs from in-flight branches:** `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_combat_v2` (branch `reset/combat-capabilities`, base `403760d`, uncommitted changes — inspected but not touched); `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_doctrine_v2` (branch `reset/doctrine-v2` — at inspection time the worktree was clean at `403760d` with no changes yet; this report treats the Doctrine passive/triggered framework as **planned/in flight**, and evaluates the design described in `docs/design-reset/doctrine-exploration.md` §4).
**Designer direction this answers (2026-12-28):** cards will likely be redone; conditional triggered passives (being added for Doctrines) are a core mechanic; stall-outs must be designed out; stop focusing on the current card implementations and build a robust engine that supports many mechanic types first, then choose a cohesive collection.

**Classification (per `DECISIONS.md` / `AGENTS.md`):**
- **Established / Accepted** — designer direction, `P-*`, `D-01..D-16`, `G-R1..G-R6`, `LEX`, `GAME_RULES.md` v0.2. Cited as context only.
- **Proposed** — an agent recommendation that is not designer-approved (`EC-P*`, `WP*`, `D-EC*` defaults).
- **Unresolved** — needs designer input before implementation (`U-EC*`).
- **Implementation choice** — technical shape owned by the coding agent; labeled where it could be overridden.
- **Reserved** — deliberately out of alpha per G-R6/D-11; listed with reasons so it is not silently promoted.

**Evidence base:** `src/core/*` (all modules listed in §8), `src/ai/*`, `src/ui/*`, `src/sim/*`, `src/content/*`, `data/schemas/{schema-v2,source}/*.json`, `data/content/effect-vocabulary.json`, `data/sim/card-cost-model.json`, `tools/{content_compile,content_lint,vocabulary_registry,validate_content,card_cost,ci}.py`, `data/generations/gen-01/source/**`, `tests/unit/**`, `docs/design-reset/{core-mechanics-spike,core-mechanics-critique,doctrine-exploration,reset-alpha-pool,reset-alpha-initial-screen,vocabulary-registry}.md`, `docs/design-reset/CANONICAL_LEXICON.md`, `GAME_RULES.md`, `DECISIONS.md`, `RESET-*.md` records, and read-only diff inspection of the two in-flight worktrees.

---

## 0. Executive summary

### 0.1 Verdict

The reset engine is a **clean, deterministic, registry-audited engine for the launch vocabulary**, not yet a **general mechanic engine**. It has excellent foundations: a single validated action protocol (`submit_action` / `answer_decision`), serializable state and resolution frames, seeded RNG, a headless core, a closed-vocabulary registry with a zero-drift audit, compile-time keyword templates, a probe/AI/UI stack, and PlayerView redaction. Almost every remaining limitation is the *same* limitation replicated: **the engine enumerates the launch mechanics explicitly instead of describing mechanic capabilities as data and dispatching through registered handlers.**

Concretely, "add any sort of mechanic" today means editing roughly 10–14 hand-maintained lists (engine `match` blocks and `IMPLEMENTED_*` constants, schema-v2 enums in `common.schema.json`, source-schema enums, the registry JSON, the cost model, `content_compile.py` text renderer/normalizer, `content_lint.py` allow-lists, `scenario_probe_vocab.gd`, probes, AI scoring, UI presentation, tests, and docs). Adding a card that uses *existing* primitives is cheap (S); adding a new status, counter, static effect, cost modifier, or ability source is not (M–L) and is exactly where the next iteration will want to go.

The Doctrine work in flight is the right first wedge, but it should be treated as the **first consumer** of a general continuous/passive/source model, not as a Doctrine-only patch. If it lands as a Doctrine special case (`if player.doctrine ...` in `TriggerSystem` and `DerivedState`), the next conditional passive on a Leader, Infrastructure, token, or player will require the same work again.

### 0.2 Top five missing / under-generalized primitives

| # | Primitive | Why it is the bottleneck | Current state / evidence |
| --- | --- | --- | --- |
| 1 | **Unified continuous-effect (static) layer** — data-defined static/conditional modifiers over stats, capability flags, keyword/ability grants, restrictions, and rule flags, with conditions and durations | Without it there are no real auras beyond `+X/+Y`, no conditional passives ("while you have 3+ Debt…"), no granted evasion/keywords, no rule modifiers, and every new aura is bespoke code | `DerivedState.recompute` (`src/core/derived_state.gd:748-840`) handles only `modify_stats` in two hardcoded loops: battlefield static abilities (layer 3) and Doctrine `persistent_effects` with `friendly_unit`/`friendly_leader` scope (layer 4). No static effect handler table; no static capability/grant; `grant_ability` exists only as an unused helper (`derived_state.gd:874`) |
| 2 | **Uniform ability host + source-agnostic trigger bus** — any card/Leader/Doctrine/player/attachment in any zone can host static, triggered, activated, delayed, and (later) replacement abilities; event dispatch finds all sources without per-emitter seat lists | Triggered/passive Doctrines fail today; hand/exile/deck/player/team/attached sources are impossible; new triggerable events silently miss sources; every emitter hand-picks `trigger_seats` | `content_runtime.gd:347-405` flattens Doctrines (static effects into `persistent_effects`, first activated only); `TriggerSystem._collect_triggers_for_seat` scans only `operation_zone`, `battlefield`, `graveyard`; `ability.source_zone` schema allows only `battlefield`/`graveyard` and graveyard only for triggered; `EventContext._queue_triggers` returns early if no seat entries were passed |
| 3 | **Data-defined counters, statuses, and capability flags with registered hooks** | New statuses/counters/currencies are the most common card-design request (Marked, Charge, Suppression, Entrenched, Exposed, Mandate…), and every one currently needs engine edits; flags are intrinsic-only and cannot be granted/removed by effects | `DerivedState.COUNTER_META` is a hardcoded const (`debt/ward/command/leverage/shield/+1/+1`); `CAPABILITY_FLAGS` is a hardcoded const; `StatusHooks`/`add_status` accept only `pinned`; cost components hardcode `spend_counter ∈ {command, leverage}` and `remove_counter ∈ {+1/+1}`; registry has 8 reserved statuses and 3 reserved card counters that cannot be used without engine edits |
| 4 | **Composable cost/resource pipeline + dynamic values** — cost modifiers/discounts/surcharges, alternate/additional costs, X / "for each" / "equal to its power" amounts, temporary resources, opponent-pay offers | Cost design is fixed printed cost + eight fixed component types; no dynamic amounts exist in schema (`effect_value` is an int or compile-time `{placeholder}` only); no way to express "costs 1 less", "pay X", "Exert instead of paying", "opponent may pay or suffer" | `CostManager` has no modifier hook; schema `cost` explicitly forbids modifiers; `CostManager.with_generic_added` exists only for the Leader +2 tax; `effect_value`/`effect_count` = integer or placeholder (`common.schema.json`); `may` costs are AST-level only |
| 5 | **General decision/selection substrate** — non-owner chooser routing, hidden-zone search/reveal/peek, forced opponent choices, `distribute`, >2 modes, `for_each` variable binding, "if you do" tracking | Opponent-pay/opponent-choose, reveal/search/peek, multi-mode cards, and true causal "if you do" cards are all blocked here; the schema already has dormant fields (`chooser: opponent`, `store`/`as`) that do not route | `AstNodes.MAX_MODES = 2`; `DecisionManager.IMPLEMENTED_DECISION_KINDS` = 6; `distribute`, `demand_offer`, `hidden_zone_search`, `schedule` are reserved; `SelectorResolver.normalize_selector` records `chooser` but no decision path routes to the opponent; `SelectorResolver.HIDDEN_OWN_HAND_RELATIONS` restricts hidden-zone access |
| 0 (meta) | **Single-source registry → generated surfaces** | Every primitive addition drifts across registry, schemas, cost model, lint, renderer, probes, AI, UI; the drift audit catches it but does not generate it | `tools/vocabulary_registry.py::scan_engine` text-scans GDScript `IMPLEMENTED_*` constant lists; schema enums are hand-written in `schema-v2/common.schema.json` and `source/common.schema.json`; `content_compile.py` has hand-written render maps; `content_lint.py` has hand-written allow-lists; AI has hand-written op scoring (`src/ai/launch_mechanics.gd`, `mechanics_scoring.gd`) |

A sixth, structural point belongs alongside these: **legal-action and AI enumeration scale by cloning and simulating** (`LegalActions.list_valid_actions` clones the engine per candidate; `pick_valid_action` simulates shuffled candidates; combat combo caps 256/128; decision responses 64 / combos 12). Richer modal/choice mechanics multiply candidates; the extension architecture must pair every new decision point with pruning/auto-resolution rules and cached legality, not just new handlers.

### 0.3 Recommended cohesive mechanic collection (summary — detail in §3)

**Build primitives now (Phase 1, not card-specific):** continuous/static effect engine; generic ability host + trigger bus (with the in-flight Doctrine work as first consumer); data-defined counters/statuses/flags with hooks; dynamic value expressions + cost modifier/alternate-cost hooks; minimal decision/chooser routing needed by the selected launch set.

**Launch-eligible curated mechanic library (post-primitives testbed, then alpha):**
1. **Conditional & triggered passives** on Doctrines, Leaders, Infrastructures, and units ("while…", "the first time each turn…", "whenever you gain/spend X…").
2. **Modal and optional-cost card text** using existing `choose_one`/`may` + unused cost components (`discard`, `exile`, `lose_life`, `remove_counter`) and **keyword-free shared ability templates** (Reprisal-style "when attacked" templates).
3. **Operations / reactive traps expansion** (2 → 6–10 designs across all factions; existing engine path, content + AI + probes only).
4. **Anti-stall combat package:** `cannot_be_blocked` (evasion) and `must_be_blocked` (vanguard) — already in flight; plus **attack/block-payoff triggers** ("whenever this attacks and isn't blocked…" needs a new event/condition), **token profile variants** (e.g., a token that cannot block or enters committed), and **for-format** anti-chump rules behind a format flag (test, do not default).
5. **Counter/status payoffs on existing counters** (`Command`, `Leverage`, `Debt`, `Ward`) and **"Marked"/generic status as the first data-defined status** if a second status is wanted.
6. **Reach finishers**: more `lose_life` and Breakthrough carriers, plus dynamic damage ("deals damage equal to its power") once dynamic values exist.
7. **Exert/commit economy** payoffs ("whenever you exert…") already supported; expand as a template, not new keywords.

**Post-alpha / expansion modules (defer, design hooks now):** replacement/prevention framework; attachments/upgrades (try "attachment-lite" persistent modifiers first); real cost modifiers/discounts and alternate/additional costs as cards; temporary resources/X-costs; hidden-zone search/peek/private look; opponent pay-or-bleed demands + Edicts; new zones (Reserve/Stockpile) only if a module demands; delayed effects (`schedule`); copy/transform/MDFC; first strike/deathtouch/double strike/extra combats; control change. **Likely never for Gen-1:** stack/priority/reaction windows (P-05), lanes/positions, per-card scripting.

### 0.4 Top architecture changes

1. **Continuous-effect compiler** replacing the two hardcoded stat loops: gather `(source, condition, selector, effect)` records from registered continuous-effect sources, sort deterministically, apply by layer (grants/flags → stats → restrictions/rules). Doctrines, Leaders, auras, status effects, and granted abilities all emit the same records.
2. **Ability-source provider registry + event bus**: `TriggerSystem` asks each registered source provider (card zones, Leader, Doctrine virtual source, player, attachment) for matching abilities on every emitted event; emitters stop choosing seats; source validity is per-source-kind; queue-time limits and per-event "first time" flags become generic.
3. **Rules-library definitions in data**: counters, statuses, capability flags, and later static-effect kinds/cost-modifier kinds defined once with metadata (`scope`, `cap`, `expiry`, `on_leave`, `hooks`, `ui`). Engine reads definitions; registry/schema/lint/cost/probe/AI metadata hang off the same entry.
4. **Cost/value evaluation pipeline**: `base → modifiers (from static effects/statuses) → alternate/additional cost offer → atomic payment`; `effect_value` accepts runtime expressions (`x`, `count(selector)`, `event_field`, `stat(selector)`, arithmetic) with keyword placeholders compiling to literals.
5. **Registry-driven codegen/validation for every surface**: generate schema enums/fragments, lint allow-lists, text renderer dispatch tables, probe lists, and AI metadata tables from the registry; keep one hand-written handler per entry but make forgetting a surface a test failure by construction rather than a drift scan.
6. **Dedicated mechanic testbed lane** (experimental source + dev bundle + lab decks + probe/AI auto-coverage + decoupled lint profile) so prototypes never touch live playtest content, formats, or golden hashes.

### 0.5 Immediate work packages (detail in §5)

| WP | Title | Effort | Depends on |
| --- | --- | --- | --- |
| WP0.1 | Mechanic lab lane + experimental content profile (no live impact) | S | — |
| WP0.2 | Mechanic scorecard: telemetry/AI-neutral probes for stall, decision density, interaction | S–M | WP0.1 |
| WP0.3 | Registry single-source cleanup + per-entry metadata conformance test | M | — |
| WP1.1 | Continuous-effect engine (conditional static abilities, capability grants, layered recompute) | M–L | WP0.3 |
| WP1.2 | Generic ability host + trigger bus; merge `reset/doctrine-v2` as first provider; merge `reset/combat-capabilities` as first flag consumers | M–L | WP1.1 (partial), WP0.3 |
| WP1.3 | Data-defined counters/statuses/capability flags + hooks (generic stat counters, grant/remove flags) | M | WP1.1, WP1.2 |
| WP1.4 | Dynamic values + cost modifier/alternate-cost pipeline (X, for-each, stat-based amounts; discount/surcharge hooks; `may` alternate costs) | M–L | WP0.3 |
| WP1.5 | Scoped decision substrate extension: opponent chooser routing, `reveal`/`peek`/`search` (pick only what §3 launch pack needs; likely reveal + opponent pay-or-suffer) | M | WP0.3 |
| WP2 | Mechanic testbed prototypes + lab decks + sim/human evaluation | M | WP0.1–1.5 |
| WP3 | Designer mechanic-collection selection workshop (this report §6) | S | WP2 |
| WP4 | Card pool redesign from the selected collection (content, not engine) | — | WP3 |
| WP5 | Expansion modules (replacement, attachments, hidden search, demand/offer+Edicts, cost cards, …) each as its own gated module | L each | WP3/4 |

### 0.6 Designer decisions (detail in §6)

Twelve decisions `D-EC1..D-EC12` with recommended defaults; reply "accept defaults" or list exceptions. The most consequential: **D-EC1** engine ambition now (four primitives now vs. content-only), **D-EC2** launch mechanic collection (the default curated set in §3.2), **D-EC3** which anti-stall levers are in vs. format-flagged, **D-EC4** keyword slate policy (the 13 keywords were built for the old card pool; proposals to replace/reauthor them should be explicit), **D-EC5** replacement/prevention & attachment-lite policy, **D-EC8** opponent decisions/hidden-zone timing, **D-EC11** testbed strategy.

---

## 1. Audit of the current engine and architecture

### 1.1 Module and capability inventory (current `main`)

**Legend:** ✅ present and exercised by tests/probes; ◐ present but narrower than the general capability; ➖ absent; 🔒 reserved by decision/registry with no implementation.

| Area | Where | What exists today | Status |
| --- | --- | --- | --- |
| Deterministic state & replay | `src/core/state/game_state.gd`, `engine.gd`, `checkpoint.gd`, `rng.gd` | Canonical `GameState` (players, card instances, 8 zones, pending decisions, resolution frames, limits ledger, temp effects, RNG state); `serialize`/`deserialize`/`clone`; action log; `content_hash` + `rules_version`; seeded xoshiro128** RNG with serializable state; legacy replay hash kept stable | ✅ |
| Action protocol | `engine.gd:13-34`, `_validate_action_internal`, `_apply_action_internal` | 20 typed actions: `start_match`, `end_phase`, `concede`, `process_card`, `deploy_unit`, `deploy_leader`, `deploy_infrastructure`, `play_directive`, `set_operation`, `activate_doctrine`, `activate_ability`, `resolve_operation`, `resolve_trigger`, `order_triggers`, `answer_decision`, `decline_operation`, `declare_attackers`, `assign_blockers`, `skip_blocks`, `resolve_combat`. Stable error codes; pending-state action gating; all mutations via validated actions | ✅ (but the action verb set is fixed; new *kinds* of actions need engine edits) |
| Turn/phase flow | `turn_flow.gd` | Reset Start S1–S9 pipeline, End E1–E5, Development, one Combat phase, Draw; legacy branch | ✅ (no extra phases/combats; fixed pipeline) |
| Zones & movement | `game_state.gd` (`ZoneName`), `zone_mover.gd`, `token_helper.gd` | 8 zones; one `ZoneMover.move_card` any→any with options (`position` top/bottom for deck, `ready/committed/summoning_sick`, `face_up`, `to_seat`); enter/leave hooks; processing capacity ±1; Leader tax; token vanish; cleanup on leave (statuses, counters, temp effects) | ✅ (8 fixed zones; no search/reveal/peek ops; no reserve/attachment zone) |
| Selectors | `selector_resolver.gd`, `selector_predicates.gd` | 12 relations (`self, friendly, opposing, any, owner, event_subject, target_player, defending_player, attacking_player, active_player, target_opponent, each_opponent`); 19 filters (`power_lte/gte, toughness_lte/gte, has_counter, player_counter_gte, unit_count_gte, is_token, is_ready, is_committed, is_summoning_sick, is_attacking, is_blocking, has_status, has_keyword, entered_this_turn, faction_any, subtype_any, other`; + `can_block`/`can_attack` in the combat branch); fields `controller, zone, kinds, filters, count(≤6), min, optional, all, chooser, event_binding`; hidden-owner-hand restriction; `event_subject`/bound-attacker resolution | ✅ for launch subset; ◐ filters/relations are fixed lists; hidden zones limited to own hand/owner; `chooser` is recorded but not routed |
| Expressions / conditions | `expression_evaluator.gd` | 16 operators: `all, any, not, eq, neq, lt, lte, gt, gte, count, ref, card_kind, event_field, has_status, has_counter, is_token`; path refs (`event.*, source.*, target.*, stat.*, counter.*, player.<name>.<field>, slot.*/selector.*, context.*, turn_number, phase`); three legacy condition ids | ✅/◐ no arithmetic, min/max/sum, exists-with-filter sugar, dynamic authored text; all operators hardcoded in a `match` |
| Effect ops | `effect_executor.gd`, `effect_targeting.gd`, `counter_ops.gd`, `library_hooks/*`, `combat_modifiers.gd` | 15 launch `EffectExecutor` ops + `breakthrough` static marker: `create_token, modify_stats, deal_damage, lose_life, gain_life, draw_cards, destroy_permanent, sacrifice, return_to_hand, exile, move_from_processing, add_counter, remove_counter, move_counter, add_status, breakthrough`. Legacy/experimental ops still live in dispatch: `add_debt, pin_unit, gain_shield, deal_damage_to_player, discard_random, spend_resource, extra_activation, extra_processing, gain_resource_capacity, recover_unit, reclaim_processed, blink, exile_on_death, return_from_exile` | ✅ launch ops; ◐ many mechanics would need new ops today (should instead be compositions); legacy ops are drift/confusion debt |
| Composable AST | `ast_nodes.gd`, `ast_nodes_support.gd`, `resolution_frame.gd` | 5 nodes: `if`, `may` (optional cost offers via `CostManager.pay_cost_offer`/`pay_trigger_cost`, auto-decline if unpayable), `choose_one` (≤2 modes, at resolution), `for_each` (deterministic snapshot), `choose` (own hand/public); max depth 8, max 8 effects/ability; serializable continuation frames; auto-resolve singleton/auto-decline | ✅; 🔒 `schedule` (delayed) reserved; no `choose` from hidden zones; no `if you do` marker beyond `may.then`; no `distribute` |
| Decisions | `decision_manager.gd`, `decision_probes.gd`, UI `decision_modal.gd`/`choice_modals.gd`, AI `launch_decisions.gd` | 6 kinds: `choose_cards, choose_mode, choose_targets, confirm, pay_cost, order_items`; one active canonical decision; per-seat projection; auto-resolve rules; caps 64 responses / 12 combo options; stale/duplicate/out-of-turn rejected; owner payment payloads; non-active-seat decisions work (e.g., optional `pay_cost` in `Quiet Knock`) | ✅; 🔒 `distribute, demand_offer, hidden_zone_search, schedule` reserved; ⚠ non-owner decisions exist only as trigger-owner prompts, no routed adversarial choice |
| Costs | `cost_manager.gd`, `cost_components.gd`, `cost_targets.gd` | 8 components: `resources, commit(Exert), sacrifice, discard, exile, lose_life, spend_counter, remove_counter`; atomic validate-then-pay; deterministic payment enumeration (cap 64); component cost offers for `may`; named selector cost targets; non-lethal `lose_life` cost; legacy shorthand costs | ✅; **no modifiers/discounts/surcharges/alternate or additional costs/temp resources**; `spend_counter` only command/leverage, `remove_counter` only `+1/+1`; no "up to" / X payment |
| Limits | `limits_ledger.gd` | `{per_turn, per_game, scope: source / player / shared, key}` in serialized state, reset at S4; legacy `once_per_turn`; shared processing/doctrine allowances; queue-time marking for legacy triggers; `pay_cost` deferred marking | ✅; no "first time each turn" flag, no per-other-player-turn reset, no counter-valued limits |
| Counters / statuses / flags | `derived_state.gd` (`COUNTER_META`, `COUNTER_PLUS_ONE_PLUS_ONE`, `STATUS_PINNED`, `CAPABILITY_FLAGS`), `library_hooks/player_counters.gd`, `debt_hook.gd`, `ward_hook.gd`, `status_hooks.gd`, `life_hook.gd` | Player counters `debt` (cap 3, persists, Start S7 auto-pay / unpaid = `lose_life`), `ward` (uncapped, absorbs damage 1:1, expires S6), `command` (cap 5), `leverage` (cap 6), legacy `shield`; card counter `+1/+1` (P/T bonus, cleared on leave); status `pinned` (cannot attack/block, clears S5/leaves); intrinsic flags `cannot_block`, `must_attack` (combat branch adds `cannot_be_blocked`, `must_be_blocked`); lifecycle hooks on damage, S7, S6, leave-play | ✅ for the launch set; **all metadata hardcoded**; no arbitrary counter/status; no counters/statuses as static modifiers; no counter auras |
| Derived state / static effects | `derived_state.gd:748-960`, `stat_effects.gd` | Stats recompute: base → `+1/+1` counters → temporary `modify_stats` → battlefield static `modify_stats` → Doctrine `persistent_effects` `modify_stats` (friendly unit/leader only). Durations: `until_end_of_turn`, `while_source_on_battlefield`, `permanent`. Bounded granted-ability helper (`grant_ability`: max 4, 1 layer) exists but is not exposed by any launch op. `temporary_effects` holds `modify_stats` (+ legacy `grant_ability`, `exile_on_death`) | ◐ **stats only**; static effects from cards/Doctrines only; no conditional static; no static grants/flags/restrictions |
| Triggers / events | `event_context.gd`, `event_emitters*.gd`, `trigger_system.gd` | Canonical event payload (`event_id, type, actor_seat, subject, source, controller, amount, context, turn, phase`); 46 triggerable launch events (55 launch total incl. 9 non-triggerable log/telemetry events) (turn/phase, deploy/enter, play/activate, draw/discard/graveyard/exile, process/leave-processing, attack/attacked/block/blocked, damage, life, ward, counter, status, commit/ready, resource, debt, destroyed/sacrificed, operation); compiler-only aliases; APNAP queue; player chooses own trigger order; snapshot triggers for destroyed source/resolve-after-leave (Fallback); graveyard-triggered abilities; top-level `event_filter` expression + `condition`; trigger probes | ✅ event contract; ◐ **collection is opt-in per emitter** (`trigger_seats`/`trigger_entries`), only battlefield/graveyard/operation_zone are scanned; no Doctrine/Leader/hand/exile sources; no replacement/prevention window; no "when blocked/unblocked at damage" window beyond block; persistent trigger limits mark at queue for legacy only |
| Combat | `combat_actions.gd`, `combat_modifiers.gd`, `legal_actions.gd`, `heuristic_combat.gd`, `combat_ui.gd` | Declare attackers (commit; must-attack forced; targets any living non-teammate), multi-defender APNAP blocking, one blocker per attacker (multiple blockers per attacker allowed), attacker orders blockers, lethal-first assignment, optional capped Breakthrough N to defending player, pre-damage block-trigger window (Vigil N: attacker −N power EOT), simultaneous damage, Ward absorption, lethal cleanup loop, End E2 damage clear; `combat` branch: `cannot_be_blocked` + `must_be_blocked` + `can_block`/`can_attack` filters | ✅ base + Breakthrough/Vigil; ◐ flags are intrinsic-only (cannot be granted/removed); damage clears at end of turn; no first strike/deathtouch/double strike/uncapped trample/ward-on-unit/extra combats/attack redirection |
| Tokens | `token_helper.gd`, `content_runtime.gd:300`, source `tokens/*.yaml` | Data token profiles (name, factions, power/toughness, `capability_flags`, `abilities`), tokens vanish on leave, never `unit_deployed`/processed; ETB/token-created events; current profiles `citizen_token`, `conscript_token` | ✅ profiles + flags; ◐ tokens always enter ready+sick; entering committed/attacking needs an option + rules call; no transform/copy/promotion |
| Doctrines / Leaders / Operations | `content_runtime.gd`, `checkpoint.gd`, `card_play_actions.gd`, `legal_actions.gd`, `trigger_system.gd` | Doctrine: static effects applied as setup (`gain_resource_capacity`, `gain_life`, `draw_cards`, `gain_shield`, `create_token`) + persistent stat auras in `DerivedState`; one activated ability flattened, once-per-turn shared allowance; triggered/extra abilities dropped. Leader: deployed from `leader_zone` for cost + +2 generic tax after leaving; behaves as unit-like permanent. Operation: set face-down in `operation_zone`, triggers on one event via flattened `trigger/condition/effects`, auto-prompt with optional targets, pre-paid, hidden from opponents | ◐ Doctrine passives/triggers **in flight** (`reset/doctrine-v2`); Leader has no distinct passive model beyond card abilities; Operations are rigid one-trigger cards (still usable broadly) |
| Resources / economy | `game_state.gd`, `turn_flow.gd`, `engine.gd`, `cost_manager.gd` | Per-player `resources` per 6 pools (5 factions + generic) with capacity/available; refresh S2; initiative +1 primary capacity/available for N turns; processing a Unit card from hand → processing zone (+1 faction capacity; leaving removes 1); generic can pay generic only; no carry-over; debt paid from primary at S7; legacy `shield` only legacy path | ✅ accepted baseline; **no resource effects in launch ops** except via cost/processing; no temp resources, conversion, cost modifiers, extra processing/capacity in launch (reserved) |
| AI | `src/ai/heuristic_bot.gd` (36 KB), `launch_mechanics.gd` (21 KB), `launch_decisions.gd`, `launch_effects.gd`, `mechanics_scoring.gd`, `heuristic_combat.gd`, `exile_scores.gd` | PlayerView + legal actions only; deterministic heuristic scoring per op, decision kind, keyword, counter, token, Exert/combat; decision defaults; hidden-info tests; no search/lookahead beyond one-ply candidate scoring | ✅ for launch vocabulary; **every new op/status/counter/capability/decision needs hand-written scoring** or the bot ignores/misvalues it; no generic fallback value model |
| View / UI | `src/ui/*` (`action_view.gd`, `decision_modal.gd`, `choice_modals.gd`, `combat_ui.gd`, `card_presentation.gd`, `counter_badges.gd`, `keyword_reminder.gd`, controller/boot) | Renders pending legacy decisions and six canonical decision kinds; card presentation from compiled definitions; decision labels/summaries in `action_view.gd:245-320`; combat UI shows Breakthrough/Vigil/must-block; content-driven card rendering | ✅ launch UI; **new decision kinds/op text/new counters/flags require UI edits**; reminder text for keywords comes from compiled templates |
| Content schema / compiler | `data/schemas/schema-v2/*.json`, `data/schemas/source/*.json`, `tools/content_compile.py` (132 KB), `src/core/content_runtime.gd`, `src/content/content_db.gd` | YAML source → strict schema → compiler (normalize/order/expand keywords/sort/render rules text/derive costs) → schema-v2 compiled JSON under `compiled/runtime` (accepted only) and `compiled/dev` (accepted+experimental+draft) + decks + manifest with hashes; runtime maps v2 → runtime dicts | ✅ strong pipeline; **enum lists duplicated in two schema families + compiler + runtime**; runtime flattening for Directive/Operation/Doctrine; rules-text renderer is hand-written per op/condition/trigger |
| Registry / drift audit | `data/content/effect-vocabulary.json` (162 KB, v0.10.0), `tools/vocabulary_registry.py`, `tools/tests/test_vocabulary_drift.py` | Single closed-vocabulary registry: 363 entries (187 launch / 114 legacy / 62 reserved): ops, ast_nodes, events, selector_filters, expression_operators, conditions, cost_components, decision_kinds, statuses, counters.player/card, capability_flags, tokens, keyword_param_types, keywords, subsystems, target_scopes, selector_relations, durations, processing_destinations, timings, ability_kinds, card_types, zones; metadata: handler status, cost weight key, probe id, aliases, follow-up WP; drift test scans engine source lists, schemas, cost model, probes, live content; 0 drift / 0 quarantined at v0.10.0 | ✅ **the single best architectural asset**; still a hand-synced metadata registry, not a generator; validation is text-scan based; reserved entries create shelfware |
| Cost model | `data/sim/card-cost-model.json`, `tools/card_cost.py` (59 KB) | Deterministic cost derivation for cards/keywords from expanded abilities; weights per op/trigger/scope/duration; `--explain`; `--check` gate | ✅; each new op/condition/keyword needs weights + pricing rules; not a balance oracle |
| Lint / validation | `tools/content_lint.py` (82 KB, ~59 codes), `tools/validate_content.py` (88 KB), tests | Pool shape, per-faction slot counts, tier share, keyword pairs/cross-exemplars, complexity caps (2 abilities/card default, 3 selectors/ability, 2 complex cards/faction), banned/reserved vocabulary, cost/text alignment, canonical Start/End templates, fixture validation | ✅ robust; **launch-scoped**: allow-lists mirror the launch registry; pool shape counts every non-archived card in the generation (so testbed cards in gen-01 source disturb it) |
| Probes / tests / CI | `src/sim/scenario_probe*.gd` (~40 KB), `launch_*_probes.gd`, `tests/unit/**` (106 test files), `tools/ci.py` | Scenario probes measure op/event/keyword/decision/selector/expression/cost coverage against compiled dev + live content; 12-step CI: validate, compile --check, lint, manifest, card cost, site cards, Godot import, Python tests, gdformat, gdlint, headless unit suite, smoke | ✅; probes are hand-maintained lists per op/keyword; every dev ability must be probed; no mechanic-level ("does this create decisions / stall?") scorecard yet |
| Formats / decks | `data/formats/*.json`, `src/core/deck_validation.gd`, `src/content/match_setup.gd`, `src/sim/alpha_smoke.gd` | `standard` and `solo_starter` reset formats with configurable starting life / initiative turns / extra draw; deck legality; deterministic smoke sim (260 games) + telemetry | ✅; `turn_flow`/`match_setup` consume format config; adding rule-variant flags is cheap here — good place for test-only anti-stall experiments |

### 1.2 In-flight worktrees (read-only inspection)

| Worktree / branch | State at inspection | What it adds | Assessment |
| --- | --- | --- | --- |
| `…\Temp\opencode\ic_combat_v2` — `reset/combat-capabilities` | Uncommitted working tree on `403760d`; 24 files, +565/−52; new test `combat_capability_flags_test.gd` | Capability flags `cannot_be_blocked` and `must_be_blocked` added to schema-v2 + source card/leader/token schemas and runtime; `can_block`/`can_attack` selector filters; `must_be_blocked` declaration-order semantics (`CombatActions.must_be_blocked_attacker_ids` / `assignments_satisfy_must_be_blocked`), skip rejection, legal-action coverage, AI/UI/presentation hooks, registry 0.11.0, lint flag allow-list | Sound, conservative primitives that directly serve the anti-stall package. **Gaps to fold into the general design:** flags are strictly intrinsic (no granting/removal by static effects or effects), only token/card/leader definitions can carry them, and evasion has no "can only be blocked by X" predicate. Land it, then route flag reads through the future definitions registry instead of constants |
| `…\Temp\opencode\ic_doctrine_v2` — `reset/doctrine-v2` | Clean at `403760d`; no commits/changes at inspection | Planned per `doctrine-exploration.md` §4: preserve all Doctrine ability kinds in runtime; virtual Doctrine source (`source_kind: "doctrine"`, synthetic id `-2 - seat`) scanned by `TriggerSystem`; queue-time limit marking; passive-only activation guard; doctrine trigger collection independent of `trigger_seats`; probe/UI/AI updates | Right direction, but **do not leave it Doctrine-specific**. The same virtual-source/trigger-collection mechanism is exactly what "generic ability host + trigger bus" needs for Leaders, hand/exile sources, and player sources. Land as a provider of the general mechanism if timing allows; otherwise land now and refactor in WP1.2 with tests carried over |

### 1.3 Hardcoded assumptions and limitations (what blocks new mechanics)

Ordered by leverage; each is a concrete place a future card designer will hit a wall.

1. **Static abilities are stats-only and split across two code paths.** `DerivedState.recompute` applies static `modify_stats` from battlefield cards and from Doctrine `persistent_effects`, with two separate selector loops and a doctrine-only scope whitelist (`friendly_unit`/`friendly_leader`, `derived_state.gd:802-836`). There is no dispatch for any other static op. Consequences: an aura cannot grant `Vigil`, `cannot_block`, `must_be_blocked`, or a triggered ability; a Doctrine cannot say "your Operations cost 1 less" or "whenever a friendly unit is destroyed, draw"; a card cannot say "friendly units with `+1/+1` counters get +1/+0"; a card cannot modify a rule ("damage isn't cleared", "units can't block"). `grant_ability`/`grant_keyword` are reserved or unexposed (`DerivedState.grant_ability` has no caller).
2. **Ability hosting is flattened and source-limited.** `content_runtime.doctrine_def_to_runtime` (`content_runtime.gd:347-405`) turns static effects into `persistent_effects` and keeps only the first activated ability in flattened fields; `card_def_to_runtime` flattens a Directive to its first ability's effects and an Operation to its first triggered ability; `TriggerSystem._collect_triggers_for_seat` scans `operation_zone`, `battlefield`, and `graveyard` only; schema `ability.source_zone` is `battlefield|graveyard` and graveyard is only allowed for triggered abilities; activated timing only works for the active player in own Development/Combat (`card_play_actions.gd::_validate_ability_timing`). There is no host for player-attached, team, hand, exile, deck, or attached-card abilities, and no uniform source for Doctrines/Leaders.
3. **Trigger delivery is opt-in per emitter, not a bus.** `EventContext._queue_triggers` (`event_context.gd:~399-427`) only queues for seats supplied in `trigger_seats` or `trigger_entries`; if an emitter supplies neither, nothing is scanned for that event. Emitters that pass only `trigger_entries` (notably `unit_destroyed`, `permanent_destroyed`, `*_sacrificed`, `card_entered_graveyard`) cannot be observed by global sources (Doctrines, players, future "whenever any unit dies" cards) without changing each emitter. Adding a new triggerable source kind therefore requires auditing every emitter call site — a classic silent-gap generator. (`doctrine-exploration.md` §4.1.2 already documents this for `unit_destroyed`.)
4. **Counters, statuses, and flags are closed enums with hand-written behavior.** `DerivedState.COUNTER_META` (`derived_state.gd:20-65`) hardcodes scope, cap, expiry, and overflow event for five player counters + `+1/+1`; `CAPABILITY_FLAGS` hardcodes the combat flags; `StatusHooks` hardcodes `pinned`; `PlayerCounters` hardcodes expiry (S6 Ward) and collection (S7 Debt); `EffectTargeting.COUNTER_OPS` hardcodes which ops accept counters; `CostManager`/schema hardcode `spend_counter ∈ {command, leverage}` and `remove_counter ∈ {+1/+1}`. Adding "charge", "marked", "suppressed", or a grantable capability flag touches `derived_state.gd`, `status_hooks.gd`, `player_counters.gd`, `effect_executor.gd`/`effect_hook_ops.gd`, `counter_ops.gd`, `cost_components.gd`, `schema-v2/common.schema.json`, `source/common.schema.json`, registry, cost model, probes, AI, UI badge/labels, lint, tests. That is the definition of a non-extensible primitive.
5. **Effects are a fixed op switch with hardcoded target rules.** `EffectExecutor.apply_effect` is a `match` over op names; `EffectTargeting` keeps `TARGET_CARD_OPS`, `TARGET_PLAYER_OPS`, `COUNTER_OPS`, `EXILE_CARD_OPS`, `SACRIFICABLE_KINDS` as separate lists; each op's target kind/plurality is inferred by these lists. A new op means touching all of them plus `schema`, `registry`, `compile` renderer, `lint`, `cost model`, probes, AI. Several legacy ops (`add_debt`, `pin_unit`, `gain_shield`, `recover_unit`, `reclaim_processed`, `blink`, `exile_on_death`, `return_from_exile`, `extra_processing`, `gain_resource_capacity`, `spend_resource`, `discard_random`) still live in this switch even though reset content cannot use most of them. They are a temptation to add bespoke ops instead of composing.
6. **Costs and values are static.** `cost` schema is a union of legacy shorthand or an array of 8 closed component objects with `additionalProperties: false`; `CostManager` has no modifier hook; `with_generic_added` exists only for the Leader tax; payment enumeration is exact-resource only; `may` costs are only AST-level optional costs. `effect_value`/`effect_count` are `integer | "{placeholder}"` and placeholders are substituted at compile time. There is no runtime "X", no "for each", no "equal to its power/toughness", no "equal to the number of…", no spend-up-to, no cost reduction/increase, no alternate/additional cost, no temporary resources, no opponent-pays. `X`/dynamic values are arguably the highest-frequency missing card-design primitive after static effects.
7. **Decision/selection substrate is launch-shaped.** One active canonical decision at a time; `MAX_MODES = 2`; `MAX_LEGAL_RESPONSES = 64`; `MAX_COMBO_OPTIONS = 12`; no `distribute`; no opponent-seat chooser routing (`chooser` field normalized in `SelectorResolver.normalize_selector` but unused downstream); hidden-zone selection allows only own-hand/friendly/owner relations (`HIDDEN_OWN_HAND_RELATIONS`), and `choose` is limited to own hand/public zones; no reveal/peek/search/reorder ops exist as launch ops (reserved `look_top_select`); no `for_each` loop-variable binding or nested selector use beyond slot resolution; no "if you do" flag except structural nesting. `choose`/`for_each` support a `store`/`as` binding for chosen items within an ability, but there is no general variable/last-action-result binding across abilities or effects; `chooser: opponent` is accepted by `SelectorResolver.normalize_selector` but the decision path still asks the ability actor.
8. **No replacement/prevention/delayed mechanism.** Only closed hooks: Ward absorb, token vanish, Leader return+tax, legacy `exile_on_death`, `resolve_after_leave` snapshot triggers. `ability.kind = "replacement"` is registered as reserved and schema-v2 rejects it. `schedule` is reserved. A card cannot say "instead", "prevent", "the first time… would…", or "next turn".
9. **Combat is fixed to one phase and a narrow modifier set.** Damage is accumulated per turn and cleared at End (`turn_flow.clear_end_of_turn_damage`), so "wounds" do not persist. Only `Breakthrough` (capped N) and pre-damage `Vigil` exist as combat modifiers; the combat branch adds `cannot_be_blocked` / `must_be_blocked`. Capability flags are intrinsic to the card/token definition only. There is no first strike/double strike/deathtouch/uncapped trample/ward-on-unit/indestructible/"can block only"/"can't be blocked by"; no extra combat; no attack redirection; no "when this attacks and isn't blocked" event or condition. `unit_blocked` exists as an event (emitted at block declaration), and `damage_dealt` exists for post-hoc triggers.
10. **Zones are fixed and zone side effects are baked in.** `GameState.ZONE_NAMES` and schemas hardcode 8 zones. `processing_zone` is both a zone and a capacity engine hook; `operation_zone` is both a zone and a trigger host; `ZoneMover.move_card` already supports top/bottom placement and arbitrary `to_seat`, so basic "put on top/bottom", "return from graveyard/exile", "mill" are close, but no effect op or selector exposes deck search/top manipulation/reveal, and nothing can create a reserve/stockpile/attachment zone. `exile` is a public per-player list with no face-down card state; `face_up` fields exist on cards but hidden face-down battlefield cards are not a mechanic (only Operations use face-down in `operation_zone`).
11. **The view/AI/probe surfaces are vocab-specific, not mechanic-generic.** `PlayerView` exposes concrete fields (`debt, ward, command, leverage, counters`) and card instances; `HeuristicBot` scores ops/decision kinds in dedicated functions; UI's `action_view.gd` switches on decision kinds; probes have per-op/per-keyword functions and `scenario_probe_vocab.gd` scans fixed fields. A new mechanic without AI/UI/probe updates is legal but invisible to the bot, unrendered, and outside the coverage gate.
12. **Tooling duplicates the vocabulary in at least nine places.** `effect-vocabulary.json`; `schema-v2/common.schema.json`; `schema-v2/{card,leader,doctrine,keyword,token}.schema.json`; `source/common.schema.json` + source kind schemas; `content_compile.py` (normalizer + renderer maps `_TRIGGER_PHRASES`, `_CONDITION_PHRASES`, `render_effect_phrase`); `content_lint.py` allow-lists and cost/counter constants; `card-cost-model.json`; `scenario_probe_vocab.gd` scans; engine `IMPLEMENTED_*` constants and `match` statements; AI/presentation label maps. The drift test is good, but it is a detector, not a cure. Every new primitive is a 10–14 file change with easy-to-miss UI/AI/lint surfaces.
13. **Lint/testbed coupling.** `status: experimental | draft` compiles only into `compiled/dev` and never into live `compiled/runtime` (source `set.yaml` policy `active_statuses: [accepted]`, `dev_statuses: [accepted, experimental, draft]`), which is a real testbed hook. But `tools/content_lint.py::_pool_shape_enabled` counts **all non-archived cards in the generation** (experimental included), and `CARD_COMPLEXITY_LIMIT` etc. apply to all compiled definitions; there is no "lab" lint profile or separate generation. Adding prototype cards to `data/generations/gen-01/source` would perturb pool-shape gates and the dev content hash that probes/smoke expect.
14. **Scale of enumeration.** `LegalActions.list_legal_actions` builds candidates; `list_valid_actions`/`pick_valid_action` clone the whole `GameState` and call `submit_action` for each candidate; attack/block combo builders cap at 256/128 rather than pruning by legality; decision legal responses are enumerated eagerly per state (`DecisionManager.legal_responses_for_state`). With more modal/optional/opponent decisions, simple enumeration can dominate simulation cost and hide legal options behind caps (the combat branch already had to add a greedy guaranteed must-block assignment because the combo cap could hide required blocks). Any "all sorts of mechanics" engine needs legality-by-construction (pruning predicates) and legal-action budgets as first-class metadata.
15. **Observability for new mechanics is thin.** Telemetry (`src/sim/telemetry_tracker.gd`, `balance_metrics.gd`, `alpha_smoke.gd`) measures launch metrics (turns, stalled share, attacks, tokens, prompts, keyword counters). Passive Doctrines/static modifiers generate no activation events; `doctrine-exploration.md` notes triggered Doctrine attribution is missing. Without a generic "mechanic fired" attribution hook (source kind/id + mechanic tag), the team cannot tell from sims whether a new passive/mechanic is doing anything or whether a card pool using it is fun/stalling.
16. **Legacy/experimental residue in the registry.** 114 legacy entries and 62 reserved entries sit beside 187 launch entries in the drift-checked vocabulary. Some legacy ops are still implemented and reachable through schema-v2 enums (`add_debt, pin_unit, gain_shield, deal_damage_to_player, discard_random, spend_resource, extra_activation, extra_processing, gain_resource_capacity, recover_unit, reclaim_processed, blink, exile_on_death, return_from_exile`). They make the schema look more capable than launch rules allow, complicate cost-model and AI coverage, and invite accidental reuse. A clear post-alpha archive policy is needed before expansion vocabulary piles on top.

### 1.4 How easy is it to add a mechanic today?

Illustrative touchpoint counts (from reading the code and the drift scanner; estimates are agent judgement, not measured lead times):

| Kind of change | Files that must change (minimum) | Effort | Risk |
| --- | --- | --- | --- |
| **A. New keyword from existing primitives** (e.g., "Bulwark N: Whenever this blocks, gain N Ward" — trigger `unit_blocks`, `event_filter` self, `add_counter ward` player) | `source/keywords/<id>.yaml`; card YAMLs referencing it; registry `keywords` entry + cost weight; `card-cost-model.json` `keyword_templates` weight; probes (`keyword_probes.gd` or auto via template probe); optionally AI keyword value. Compile regenerates runtime/dev. | **S** (hours to ~1 day) | Low; drift test + compile + probe gate catch omissions |
| **B. New plain card text using existing AST/ops/costs** (modal `choose_one`, `may` + optional `pay_cost`, `discard`/`exile`/`lose_life`/`remove_counter` costs, `if` conditions, `for_each`) | Card YAML only (+ optional probe/AI scoring if bot should play it well). `choose_one` currently max 2 modes. | **S** (minutes to hours) | Low rules risk; AI may ignore or misvalue; UI renders existing decision kinds generically |
| **C. New keyword-free reusable ability template** (e.g., "Reprisal — whenever an opponent attacks you, …" shared by several cards) | Today: copy the ability into each card YAML, or add a new keyword (which prints a keyword label and enters the keyword registry/pair caps). There is **no non-keyword ability template registry**. Adding one needs compiler support for template refs/expansions. | **S today (duplicate) / M to add templates** | Duplication drifts; keyword caps and reminder text make some shared templates awkward as "keywords" |
| **D. New status or counter** (e.g., `marked` on cards, `charge` on units, `suppression` on enemy units as `-1/-0`) | `derived_state.gd` `COUNTER_META`/`STATUS_PINNED`/`_pin_card`; `status_hooks.gd` (if a rule hook); `effect_executor.gd`/`effect_hook_ops.gd`; `counter_ops.gd`; `cost_components.gd` + `cost_targets.gd` (if usable as cost); `schema-v2/common.schema.json` + `data/schemas/source/common.schema.json` enums; `effect-vocabulary.json` (statuses/counters + op params); `card-cost-model.json`; probes (`launch_probe_support.gd`, `reset_hook_probes.gd`); `scenario_probe_vocab.gd`; AI (`launch_mechanics.gd`/`heuristic_bot.gd`); UI (`counter_badges.gd`, `card_presentation.gd`, `ui_copy`/presentation labels); `content_lint.py` allow-lists (if not registry-driven); tests; docs/registry doc. | **M–L** (~2–4 days) | High surface count; missing a list fails drift tests or silently under-behaves |
| **E. New combat capability flag / selector filter** | Combat/schema/runtime/lint/AI/UI/probes/registry (exactly what `reset/combat-capabilities` touched: 24 files for 2 flags + 2 filters + `can_block` semantics). | **M** (~1–2 days) | Medium; semantics (declaration order, precedence) need careful tests |
| **F. New static effect** (e.g., "friendly units have Vigil 1" or "your Operations cost 1 less" or "friendly units can't be blocked") | No general path exists: extend `DerivedState.recompute` (new loop or generalize), define how static effects are represented in schema/registry (currently static accepts any op syntactically but runtime only reads `modify_stats`), `EffectExecutor`/cost pipeline, `content_compile.py` renderer, lint, cost model, probes, AI, UI, tests. | **L** (~1–2 weeks unless the continuous-effect engine exists) | High — must choose layer ordering, durations, conditional evaluation, and avoid double application |
| **G. New cost modifier / alternate cost / X value** | `CostManager` + `cost_components.gd` + `cost_targets.gd`; schema cost union; `AstNodes._process_may`; `DecisionManager` payment validation; `card_play_actions`/`legal_actions` payment enumeration; cost model; compile renderer; lint (`COST_MODIFIER_KEYS` currently bans); registry; AI; UI; tests. | **L** (~1–2 weeks) | High — payment UI/legal action explosion, determinism |
| **H. New event/trigger** | Emitter (in `event_emitters*.gd` or via `EventContext.emit`); `EventContext` aliases/payload; trigger scan wiring (`trigger_seats`/`trigger_entries`, or global source scan); schema `trigger_event` enum (both schema families); registry event + cost weight; probe (`_trigger_probe_context`); AI trigger scoring; content lint trigger phrase; renderer. | **M** (~1–2 days) | Medium; silent gaps if an emitter forgets seats or a source provider |
| **I. New decision kind / opponent choice** | `DecisionManager` (implementation + legal responses + validation); `AstNodes`; `PlayerView` projection; UI modal + `action_view`; AI `launch_decisions.gd` + `launch_mechanics.gd`; `scenario_probe_vocab.gd`/`decision_probes.gd`; schema enums; lint; tests incl. hidden-info leak tests. | **M–L** (~3–7 days) | High for hidden info/security and AI; UI complexity |
| **J. New keyword template (as a mechanic)** | Same as A plus schema keyword template params if a new param type; probes; template renderer/tests. | **S–M** | Low if it truly uses existing primitives; if it needs a new op/static/cost, see F/G/H |

**Where central registries are missing** (the recurring theme): (1) no registry of *static effect kinds* → handlers; (2) no *ability source provider* registry; (3) no *counter/status/flag definition* registry with hooks; (4) no *value expression* / *cost modifier* registry; (5) no *decision kind adapter* contract binding engine + view + UI + AI + probes; (6) no *non-keyword ability template* registry; (7) no registry-driven generation of schemas/lint/renderer/AI metadata. The existing `effect-vocabulary.json` is the right seed for all of these — it already has `params`, `handler`, `handler_status`, `cost_weight`, `probe`, `follow_up_wp` per entry — but today it is a documentation/drift artifact, not the code-generation source of truth.

---

## 2. Broad mechanic capability taxonomy ("all sorts of mechanics")

**Classification key (per mechanic family):**

- **A — Already supported (usable now):** can be authored in current YAML/schema-v2 and runs in the engine; may still need AI/probe/content work but no new primitive.
- **P — Partially supported / needs generalization:** some instance exists but the general form requires refactoring or new registry surface.
- **N — Not supported (new primitive required):** requires a new engine concept (static effect handler, source provider, replacement window, relation field, etc.).
- **R — Deliberately reserved / out of scope:** recommended to keep out of the next iteration for stated reasons (some are G-R6/D-11 reservations; some are engine-cost recommendations).

The classification is of the **mechanic family**, not of a particular card. A family marked P may have specific instances that are A. "Blockers" name the primitive(s) from §0.2 / §4 that unblock it.

### 2.1 Ability kinds, sources, and composition

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Triggered abilities on battlefield cards | "Whenever this unit attacks, you may pin target opposing unit with power 2 or less." | **A** | `kind: triggered`, one trigger event, `event_filter`, `condition`, `may` cost, selectors; emitted + tested (Warrant etc.) |
| Triggered abilities on Infrastructure / Leader / token | "Whenever you deploy a unit, gain 1 Ward." (on an Infrastructure, Leader, or token profile) | **A** (mostly) | Trigger scan covers any battlefield card under the player's zones, including Leaders and tokens; abilities are uniform enough. Verify Leader-specific cases; no special blocker |
| Graveyard-triggered abilities (incl. snapshot-before-leave) | "When this unit is destroyed, create 2 Citizens." (Fallback) | **A** | `source_zone: graveyard`, `resolve_after_leave`, snapshot collection; only triggered kind allowed there |
| Triggered ability from hand / exile / deck / leader zone | "When you draw this card, you may reveal it…"; "While this is exiled, whenever…" | **N** | Schema `source_zone` only battlefield/graveyard; `TriggerSystem` scans 3 zones; needs generic source providers (primitive #2) |
| Triggered ability on a player / team / Doctrine as passive policy | "The first time each turn you gain Command, create a Citizen." (Doctrine) | **P** (in flight) | `doctrine-exploration.md` §4 design; `reset/doctrine-v2` not yet visible in worktree; needs virtual Doctrine source, global trigger collection, queue-time limits. Generalize to player/Leader sources |
| "Whenever any player/opponent does X" global watchers | "Whenever an opponent gains Debt, they lose 1 life." | **P** | Event `trigger_seats` must include all seats for the event; some emitters pass only affected seats or only `trigger_entries`. Generic bus fixes this |
| "The first time each turn…" / "once per turn" / "once per game" | "The first time a friendly unit is destroyed each turn, draw a card." | **P** | `limits` supports `per_turn`/`per_game`/`scope`/`key`; "first time" is expressible as `per_turn` limit on a triggered ability, but there is no explicit turn-scoped "first" marker or counter, and limits do not reset per other-player turn or per phase. Easy wrapper once trigger host is general |
| Static/continuous abilities | "Friendly units get +0/+1." | **P** | Only `modify_stats` evaluated; only battlefield cards + Doctrine `persistent_effects`; no static handler registry; no conditions; no non-stat static |
| Conditional static ("while / as long as / if") | "While you have 3 or more Debt, friendly units get +1/+0."; "As long as you control an Infrastructure, this unit has Vigil 1." | **N** | Needs continuous effects with `condition` evaluated inside recompute; no static condition evaluation exists |
| Static grant of capability/keyword/ability | "Friendly units have Vanguard."; "Your units with Breakthrough get +1/+0."; "Friendly units gain 'When this is destroyed, create a Citizen.'" | **N** | Capability flags are intrinsic only; no static grant op; `DerivedState.grant_ability` exists as bounded helper but has no caller and no op; keyword grants explicitly reserved (`grant_keyword`) |
| Activated abilities (Development / Combat / any on own turn) | "Development: Pay 2 Industry: Draw a card. (once each turn)" | **A** | Card/Unit/Infrastructure/Leader abilities; timing `development / combat / any`, once-per-turn / explicit limits; only active player's turn |
| Activated abilities usable on opponent's turn / reactive instants | "When an opponent attacks, you may pay 1 Command: …" (beyond Operations) | **R** for now | Would be a reaction window; P-05/E-12: Operations + trigger prompts are the reactive channel. Operations cover the intended need |
| Activated ability from hand/graveyard/exile/Doctrine (multiple, non-first) | "Exile this from your graveyard: Draw a card."; Doctrine with 2 activated abilities | **P/N** | Graveyard/hand/exile activation not supported; Doctrine flattens to first activated only. General host + source-zone activation closes it; no decision on whether to allow out-of-zone activation soon |
| Modal abilities (choose one / choose N) | "Choose one — Destroy target unit; or draw a card." | **P** | `choose_one` implemented but `MAX_MODES = 2`; modes chosen at resolution; no "choose two" or mode-specific costs/targets at play time; schema allows up to 2 modes only |
| Optional effects / optional costs ("may", "unless you pay") | "When this attacks, you may exert it: it gets +2/+0." | **A** (may + `pay_cost`); **P** for "unless" on opponent | `may` nodes, `pay_cost` offers, component cost lists, decline/auto-decline; "unless you pay" as a cost on the affected player is not routed |
| "If you do" / causal linkage | "You may discard a card. If you do, draw 2 cards." | **P** | Workable by nesting inside `may.then`; no general boolean result/variable binding to test whether a prior optional action happened, or across separate abilities |
| Delayed effects ("next turn", "end of turn", "until your next upkeep") | "At the start of your next turn, create 2 Citizens."; "Exile it. Return it at end of turn." | **N** (R-lean) | `schedule` AST node and `schedule` decision kind reserved, no schedule state/timer; only EOT stat modifiers exist |
| Replacement effects ("would … instead") | "The first time a friendly unit would be destroyed each turn, return it to hand instead." | **N / R** | `ability.kind: replacement` reserved, rejected by schema; only closed library hooks (Ward, token vanish, Leader tax, legacy exile-on-death). G-R6 reserves general replacement |
| Prevention effects ("prevent the next N damage", "can't be damaged this turn") | "Prevent the first 2 damage that would be dealt to target friendly unit this turn." | **N / R** | No prevention shield/status; Ward is player-damage library hook only. Same framework as replacement |
| Triggered ability with "would" / pre-event window | "When a unit would be destroyed, you may exert it instead." | **N / R** | Needs event interception; only block-trigger pre-damage window exists as a special case |
| Ability with multiple trigger events ("when X or Y") | "Whenever this enters or is processed…" | **P** | One `trigger` per ability; workaround = 2 abilities (subject to complexity caps). Multi-trigger is a cheap registry/trigger-host extension |
| Triggered ability with "when this attacks and isn't blocked" | "Whenever this attacks and isn't blocked, it deals 2 damage to the defending player." | **N (small)** | `unit_attacks` resolves before block declaration; no `unit_unblocked` event or "is blocked" check at damage; needs new event/window in combat (no replacement framework needed) |
| For-each / repeat / iterate | "For each friendly token, create a 1/1 Citizen." | **P** | `for_each` over selector snapshot exists; no loop variable binding or dynamic count from a selector in `amount`/`count`; see dynamic values |
| Ability templates (non-keyword) | Reprisal-style "when attacked: attacker +1 Debt, you +1 Ward" shared across cards/Doctrines | **N (tooling)** | Only keywords are templates (printed keyword + reminder). Plain shared templates must be copy-pasted today; capability exists in AST, missing registry/compiler concept |
| Rule-changing static abilities ("rule modifiers") | "Damage isn't cleared at end of turn."; "Units can't block."; "Your maximum hand size is +2." | **N** | No rule-flag registry; combat/turn/cleanup read constants; needs `RuleModifiers` collected from continuous effects and consulted at defined points (or choose not to support) |

### 2.2 Targeting, selectors, and expression richness

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Controller relations and player scopes | "target opposing unit"; "each opponent"; "target friendly unit"; "the defending player" | **A** | 12 relations; `event_subject`; `defending/attacking/active/target_player`; `target_opponent`/`each_opponent`; team-aware `is_opponent` |
| Feature filters on cards | "target opposing unit with power 2 or less"; "a unit with a +1/+1 counter"; "a token"; "an unpinned ready unit"; "an Industry unit" | **A** (19 launch filters) | Filters exist for power/toughness, counters, player counters, unit count, token, ready/committed/sick/attacking/blocking, status, keyword, entered-this-turn, faction, subtype, other; combat branch adds can_block/can_attack |
| Missing card filters | "unit with cost 3 or less"; "unit with base toughness greater than this unit's power"; "card named X"; "non-token"; "unit without a counter"; "unit with a specific ability"; "card in a graveyard that was destroyed this turn" | **P** | `cost_lte` reserved; no `not`/negation wrapper for filters; `is_token` only positive (can use expression `not` in condition, not in selector filters); no `power_lt` comparisons to a reference; no name/id filter; no ability filter. Selector filter extension needed |
| Fixed-count multi-target & optional targets | "Target up to 2 friendly units"; "target creature and target player" | **A/P** | `count` 1–6; `min`/`optional`; `all`; but max 3 selector slots per ability (schema `maxProperties: 3`), max 6 filters per selector, max 6 kinds. Multi-slot targeting works within caps |
| Relative / comparative selectors ("another", "other", "with less power than this", "the chosen one") | "another friendly unit"; "target unit with lower power than this unit" | **P** | `other` filter excludes source; no `another` relation for players; no comparative predicates; `target.*`/`source.*` refs exist in expressions but not inside selector filters |
| Selector on event context | "the attacker"; "the destroyed unit's controller" | **A/P** | `event_subject`, `event_binding: attacker` (block window only), expression `event_field`; only one hardcoded binding key |
| Hidden-zone access | "discard a card from your hand"; "opponent discards a random card"; "look at the top 3 cards of your deck; put one into your hand and the rest on the bottom"; "target opponent reveals their hand; you choose a non-unit card" | **P/N** | Own-hand discard cost implemented; `discard_random` legacy op exists (not reset-allowed); `choose` restricted to own hand/public zones; `HIDDEN_OWN_HAND_RELATIONS`; no `reveal`, `search`, `peek`, `reorder`, `look_top_select` (reserved); hidden-zone decisions/projection partially designed (`hidden_zone_search` reserved) |
| Chooser ≠ controller ("target opponent chooses/sacrifices") | "Target opponent sacrifices a unit of their choice." | **P** | `selector.chooser = opponent` exists in schema and is normalized, but the decision path always asks the ability's actor/seat; no adversarial-seat routing or info-leak rules |
| Deck top/bottom manipulation (non-hidden) | "Put the top card of your deck into your graveyard."; "Put target card on top of its owner's deck." | **P** | `ZoneMover` supports index/position and `to_seat`, but no reset-legal op exposes it; hidden top-of-deck changes need reveal/logging rules |
| Expression operators & event fields | "if you control 3 or more units"; "if an opponent has 3+ Debt"; "if this unit's power is 4 or more" | **A** (16 ops) | `all/any/not`, 6 comparisons, `count`, `ref`, `card_kind`, `event_field`, 3 predicates; path lookups are rich (`player.*`, `stat.*`, `counter.*`, `source.*`, `event.*`) |
| Expression arithmetic / aggregation | "if your life is at least 10 less than an opponent's"; "if you have more units than target opponent"; "if the number of cards in your hand is 2 or more"; "for each 2 Debt target opponent has" | **P** | No arithmetic (`+ - * / min max`), no direct comparison of two `count`s without `eq(left count, right count)` (that works for counts); no `sum`, no `exists`, no thresholds; some can be expressed via nested comparisons; division/"for each N" extras missing |
| Dynamic amounts ("for each", "equal to", "X") | "Draw a card for each friendly unit."; "Deal damage equal to this unit's power."; "Pay X: Deal X damage to target unit." | **N** | `effect_value`/`effect_count` are compile-time ints/placeholders only; no runtime value expression; no X cost/amount; see §2.8 and §2.17 sketch E |
| Random selection / random target | "Discard a random card."; "Deal 2 damage to a random opposing unit." | **P** | Seeded RNG exists; only legacy `discard_random` uses it in an op; no generic "random from selector" target/value; deterministic logging pattern exists |
| "Target" choices during resolution vs at play | "Choose a mode on resolution"; "choose target when the trigger resolves" | **A** | Canonical decision protocol with resolution frames; auto-resolve singleton; pending decisions for triggers |
| Variable target counts ("up to X where X is…") | "Destroy up to X target units, where X is your Command." | **P/N** | `count` is a static schema integer; no dynamic count from a value/counter |

### 2.3 Counters and statuses

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Fixed launch player counters | Debt, Ward, Command, Leverage | **A** | Hooks implemented with caps, expiry, overflow events, PlayerView projection, AI scoring |
| Arbitrary named player counters / currencies | "Give target opponent 2 Heat."; "Remove 1 Favor from yourself: draw a card." | **N** | `COUNTER_META` hardcoded; `spend_counter`/`remove_counter` costs hardcode launch counters; schema enums fixed; needs data-defined counter defs + hooks (primitive #3) |
| Arbitrary card counters | "Put a charge counter on this Infrastructure."; "Remove 3 charge counters: deal 3 damage to target unit."; "-1/-1 counters" | **N** | Only `+1/+1`; `+1/+1` stat bonus hardcoded in `_base_plus_counters`; no stat-modifier counters; no "remove all"; no counter-specific derived effects |
| Counters as costs | "Exert a unit"; "Sacrifice a unit"; "Remove a +1/+1 counter from this unit"; "Spend 2 Command" | **A** (fixed set) / **P** (generic) | 8 cost components; `spend_counter` limited to command/leverage; `remove_counter` limited to `+1/+1`; `discard`/`exile`/`lose_life` implemented but unused in pool |
| Moving counters | "Move up to N +1/+1 counters from one friendly unit to another." | **A** (`+1/+1`) / **P** generic | `move_counter` implemented for `+1/+1` with `direction`; only two-card pair; no "move all of a kind from any number" |
| Counter caps, decay, expiry | "Ward expires at your next Start S6"; "Charge counters are removed at end of turn"; "Debt cannot exceed 3" | **P** | Caps/expiry hardcoded per counter; no data-driven expiry windows or decay count; temporary counters unsupported |
| Statuses with rule hooks | "Pinned: cannot attack or block; clears at your next Start S5."; "Marked: whenever this unit is attacked, the attacker gets +1/+0 until end of turn."; "Suppressed: −1/−0." | **N** (generic) / **A** (`pinned`) | `pinned` only; statuses cannot carry static modifiers, triggers, or capability changes; no duration/stacking rules; 8 reserved names have no behavior |
| Statuses as costs/conditions | "You may untap and remove Pinned from a unit."; "if target is Marked…" | **P** | `remove_status` reserved (not implemented as launch op), `has_status` filter works; duration parameter not present |
| Capability flags granted by effects/auras | "Target friendly unit gains Vanguard until end of turn."; "Friendly units have `cannot_block`." | **N** | Flags are intrinsic-only arrays on definitions/instances; no effect/static grant path; combat branch adds flags as data only on card/leader/token definitions |
| Negative/stat counters and temporary stats | "+1/+1 until end of turn"; "−2/−0 until end of turn"; "-1/-1 permanent via counter" | **A** (temporary `modify_stats`) / **P** (permanent counters) | `modify_stats` with `until_end_of_turn`/`while_source_on_battlefield`; `permanent` mutates base stats and is disallowed for reset cards by lint; `-1/-1` counters not supported (could be a generic stat counter in a data-defined counter system) |
| Player flags / conditions beyond counters | "has not attacked this turn"; "you may not gain life this turn"; "marked for elimination" | **P/N** | Some are `turn` dict booleans (e.g., `skips_next_draw`) or statuses on players (statuses map exists on players too); no generic player status library |
| Charge/maturity mechanisms | "This Infrastructure enters with 3 charge counters. At Start, remove 1… when none remain, …" | **P** | Compose from a new card-counter type + `turn_started` trigger + `remove_counter` cost/effect; needs generic counters and a per-source trigger, but no new subsystem |

### 2.4 Tokens, token profiles, transform, copy

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Token profiles as data (stats/flags/abilities) | Citizen 1/1; Conscript 1/1 `cannot_block`, `must_attack` | **A** | `tokens/*.yaml` → schema-v2 token defs → runtime `token_defs`; profile may carry `abilities`; flags copied at creation |
| New token profile variants | "Create a 2/2 Guard token with Vigil 1."; "Create a 1/1 Militia token that can't block." | **A** (new data profile) | Add a token YAML + registry token entry + cost weight + probe/AI. Keywords on tokens need compile-time expansion check (tokens have `abilities`, keyword expansion path may need verification); `is_launch_token` currently special-cases 2 ids |
| Token creation amounts/controllers | "Create N tokens"; "Create a token for target opponent" | **P** | `create_token` supports count and `controller` choices (`controller/self/owner/…`); inspect `_create_token` for opponent-seat support; count is static (dynamic amounts need primitive #4) |
| Token entry state | "Create a token tapped/committed"; "tokens enter attacking" | **N** (small) | `TokenHelper.create_token` hardcodes ready=true, committed=false, summoning_sick=true; `ZoneMover` supports options but token helper does not take them. Token entering committed is the anti-stall E3 variant |
| Token restrictions via profile flags | Conscripts cannot block; "must attack" | **A** (intrinsic) / **P** (grant to all tokens via aura) | Intrinsic flags work; static "your tokens have…" needs static flag grants |
| Token promotion / transform ("upgrade a Citizen into a 2/2 Enforcer") | "Promote target Citizen: replace it with a 2/2 Enforcer token." | **N / R** | No definition swap/transform; can be approximated by destroy/replace (new token, lose counters) or not at all; definition-swap has hash/state implications |
| Copy a card / token ("becomes a copy of…") | "This token becomes a copy of target unit." | **N / R** | Definition-swap + abilities copy + state/view complexity; reserve |
| Tokens with triggered/activated abilities | "Whenever this token attacks, gain 1 Command." | **A/P** | Token def `abilities` compile; TriggerSystem scans battlefield cards so abilities should fire once profile carries them; AI/probe coverage needs entries. Verify one test |

### 2.5 Attachments, upgrades, and card-attached auras

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| "Rigs"/Augments: persistent upgrade cards attached to a unit | "Rig — Attach to target friendly unit. Attached unit gets +2/+2. When attached unit leaves the battlefield, destroy this Rig." | **N / R** | No attachment relation on instances; no attach/detach ops; host-leave cleanup; no UI placement; G-R6 reserves attachments. Reserved keyword names include `rig`. |
| Attachment-lite: upgrade as a persistent modifier/ability grant on the unit (no physical attached card) | "Target friendly unit gets +2/+2 permanently and gains Vigil 1." (as a permanent modifier record or a granted-ability record) | **P** | Temporary `modify_stats` + `grant_ability` helper exist (cap 4, 1 layer, not exposed). With continuous-effect + grant primitive, this covers most upgrade fantasy without a new zone or attach semantics |
| Aura/curse attached to a permanent | "Enchant unit: at Start of its controller's turn, it deals 1 damage to them." | **N / R** | Same attachment infrastructure plus triggered abilities on attached cards; defer |
| Attached tokens / embedded teams | "Attach a token to a unit" | **N / R** | Same; no need unless a faction concept demands it |
| Equipment-like cost/re-equip ("Equip 1") | "Pay 1 generic: attach this Rig to target friendly unit." | **N / R** | Needs activated ability on attachment + attach op |

### 2.6 Zones and information

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Eight existing zones | deck, hand, battlefield, processing_zone, operation_zone, graveyard, exile, leader_zone | **A** | `GameState.ZONE_NAMES`; `ZoneMover`; `PlayerView` projection; processing/operation zone side rules |
| Zone-to-zone moves among the 8 | "Return target unit to hand"; "Exile target card from graveyard"; "Move a card from Processing to hand" | **A/P** | `move_from_processing` op; `exile`/`return_to_hand`/blink legacy; `ZoneMover` supports any→any; launch op set only exposes a few → new moves are cheap compositional ops or a generic `move_card` (recommended) |
| Top/bottom of deck moves (public/known) | "Put target card on top of its owner's deck."; "Put the top card of your deck into your graveyard." | **P** | `ZoneMover` `position: top / bottom`; no reset-legal op; needs generic move op + hidden-zone event/reveal policy |
| Shuffle | "Shuffle your deck." | **A** (RNG exists; legacy/effect path) | `Deck.shuffle` via RNG at setup; no reset op to shuffle on demand; `deck_shuffled` event exists (non-triggerable) |
| Draw / mill (deck→graveyard) | "Draw 2 cards"; "Put the top 3 cards of your deck into your graveyard." | **A** draw / **P** mill | `draw_cards`; mill is a move op + hidden-zone policy (what is revealed/logged?) |
| Search deck (tutor) | "Search your deck for a Unit, reveal it, put it into your hand, then shuffle." | **N / R** | Reserved `hidden_zone_search` decision; no search op; hidden-info UI/AI/decision design exists only as reserved; private look & search reserved by G-R6 |
| Reveal (public) | "Reveal the top card of your deck."; "Target opponent reveals their hand." | **N / R** (public reveal is the safer first slice) | `card_revealed` event exists (non-triggerable); no reveal op/decision; public reveal is much simpler than private look and recommended as the first info mechanic |
| Private look / peek / reorder ("Survey/Case/Appraise") | "Look at the top 3 cards of your deck. Put one into your hand and the rest on the bottom in any order." | **N / R** | `look_top_select` reserved with visibility param; needs hidden-zone decision projection + AI handling; reserved by G-R6 |
| Exile variants (face-down, linked, "exiled with this card") | "Exile target card face down."; "Return the cards exiled with this unit to their owners' hands." | **P/N** | `exile` is a public per-player list; cards carry `face_up`; no linked-exile metadata or face-down exile view projection |
| New zones (Reserve, Stockpile, Market/Escrow, Stash) | "Put a card into your Reserve." | **N / R** | Fixed 8 zones by `GameState.ZONE_NAMES`; reserved menu; adding a zone touches state/serialization/view/validation/UI/AI/deck/cleanup. Keep 8 unless a designed module demands it |
| Command zone / set-aside / "removed from game" | "Set this aside…" | **N / R** | No generic set-aside zone; not needed for unit-forward game |
| Graveyard/exile as resource or active zone | "Exile a card from your graveyard as an additional cost."; "Spend a card in your graveyard…" | **A** (exile cost) / **P** (active use) | Exile cost component supports selecting from own/public zones; graveyard triggered abilities work; activated/static from graveyard not supported |
| Face-down battlefield cards (morph-like) | "Deploy this face down as a 2/2." | **N / R** | Only Operations are face-down; view/sim complexity; reserve |
| Deck-out / empty deck | "If you would draw with an empty deck, you are eliminated." | **A** | P-10 elimination; observed 7.5% starter deck-outs |

### 2.7 Life, damage, prevention, shields, and loss

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Damage to units (persists within turn, cleared at End) | "Deal 2 damage to target unit." | **A** | `deal_damage` writes `card.damage`; lethal checked at checkpoints and End; damage clears at End (`turn_flow.clear_end_of_turn_damage`) |
| Damage to players, Ward absorption, Breakthrough | "Deal 2 damage to target opponent."; Breakthrough | **A** | `EffectExecutor.apply_damage_to_player` → `WardHook.absorb_damage`; combat and effect paths share it |
| Direct life loss (bypasses Ward) | "Target opponent loses 2 life." | **A** | `lose_life` op with player selectors; `LifeHook`; causes `debt/effect/cost` |
| Life gain | "Gain 2 life." | **A** | `gain_life`; Government use only by convention, not engine |
| Damage prevention / shields on units | "Prevent the next 2 damage that would be dealt to target unit this turn."; "Prevent all combat damage this turn." | **N / R** | No prevention record/status; Ward is player-level only and is a replacement hook, not a prevention API |
| Damage redirection | "If a friendly unit would be dealt damage, deal it to this unit instead." | **N / R** | Needs replacement/prevention + targeting redirect; defer |
| Indestructible / "can't be destroyed" / "survives lethal" | "This unit can't be destroyed by damage."; "The first time this unit would die each turn, it survives with 1 toughness." | **N** | Needs capability/status + lethal check bypass ("indestructible" is a rule hook); could be a data-defined status with hook once status registry exists; defer to post-alpha |
| Deathtouch / lethal-damage variants | "Whenever this unit deals damage to a unit, destroy that unit." | **P/N** | Can approximate as triggered ability on `damage_dealt` with source = this; true deathtouch changes damage assignment/blocking math (defender AI, lethal threshold); defer |
| Wither / -1/-1 counters | "Deal damage in the form of -1/-1 counters." | **P** | Needs generic stat counters; not supported today |
| Damage modification ("double all damage", "damage can't be prevented") | Static multipliers or flags | **N** | No rule-modifier/damage-pipeline hook; defer |
| Poison / infection / alt-loss counters | "At the start of your turn, if you have 10 poison counters, you lose the game." | **P** | Player counters + Start-phase hook needed (S-step hook or `turn_started` trigger on player counter thresholds); with generic counters and a player-source trigger, mostly composable |
| "You can't lose the game / opponents can't win" | Alternate win/loss prevention | **N / R** | Reserved (alternate win conditions are no-launch); elimination is life 0 / empty deck / concession only |
| Lethal threshold changes ("damage equal to toughness or more") | — | **A** | Standard lethal; Breakthrough uses lethal-first arithmetic |

### 2.8 Resources and economy

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Faction pools + generic, capacity/available, refresh | Pay 2 Industry; pay 1 generic + 1 Military | **A** | Resource model P-01/P-14; exact-payment; generic only pays generic; no overpay |
| Processing (Unit card hand→processing, +1 capacity) | "Development: Process a Unit card." | **A** | Core identity; once per own turn; leaving removes capacity; Mobilize; no tokens/others |
| Capacity ramp cards (extra processing / +capacity) | "Development: Pay 2: Gain +1 capacity." / extra processing | **R** (G-R6 / D-14) | Legacy ops `gain_resource_capacity`, `extra_processing`, `extra_activation` exist but are not launch-legal; reserved; any ramp must stay bounded/costed and designer-approved |
| Temporary resources | "Gain 2 temporary Industry this turn."; "Borrow 1 generic; repay at Start or lose 1 life." | **N / R** | No temp resource fields; reserved (`Financed`/`Credit`/`Borrow` reserved names); engine resources are `available/capacity` per pool, so a temporary add/expire hook is conceptually small but rules/economy risk |
| Cost modifiers (discounts, surcharges) | "Your Operations cost 1 less (minimum 1)."; "Units cost 1 more for opponents." | **N** | Reserved (`Surcharge`/`Operate` reserved names); `CostManager` has no hook; cost schema forbids `cost_modifier`; cost model/AI/UI payment previews must agree |
| Alternate / additional costs | "You may Exert a friendly unit instead of paying 1 generic."; "As an additional cost to play this, sacrifice a unit." | **P/N** | `may` + component cost covers optional triggered/activated costs; card play costs are single fixed costs; no alternate-cost enumerations in hand-play legal actions; "as an additional cost" not modeled |
| X costs / spend-all | "Pay X Industry: Deal X damage to target unit."; "Spend any amount of Command…" | **N / R** | No X cost; no variable "spend all" (explicitly no-launch in LEX §10.10); needs dynamic value + cost-payment choice over amounts |
| Resource conversion / color fixing | "Pay 1 generic: add 1 Industry."; "You may pay Commerce as though it were Industry." | **N / R** | Reserved style space; risks eroding faction pip identity; defer |
| Resources as effects on players | "Target opponent loses 1 available resource." | **P** | Legacy `spend_resource` op exists (actor-only); no launch resource ops; adding generic `modify_resources` needs rules guardrails |
| Resource-related triggers | "Whenever you spend a resource…", "Whenever capacity is gained…" | **A** (events exist: `resource_spent`, `resource_capacity_gained`) | Emitters exist; trigger effects AI/cost weights exist; usable now |
| Debt/Ward economy | Debt cap 3 auto-pay S7; Ward expiry S6 | **A** | Hooks implemented |
| New resource colors / seventh pool | — | **R** | G-R1/G-R6; five factions + generic only |

### 2.9 Combat and interaction

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Attack declaration, commit, targeting players | "Declare attackers; each attacks a player." | **A** | `DECLARE_ATTACKERS`; committed; must-attack enforcement; `attack_declared`, `unit_attacks`, `attacked` events |
| Blocking declaration, multi-defender, block window | "Assign blockers; Vigil reduces attacker power." | **A** | Blocks step; APNAP defenders; pre-damage block-trigger window; `unit_blocks`/`unit_blocked` events; attacker orders blockers |
| `cannot_block` / `must_attack` (forced attackers, Conscripts) | "This unit must attack each turn if able and can't block." | **A** | Intrinsic flags; legal action pruning; AI forced attackers; only intrinsic (no grant) |
| Evasion: `cannot_be_blocked` (unblockable) | "This unit can't be blocked." | **A in flight** (`reset/combat-capabilities`); **P** for granting/conditional evasion | Branch adds flag, legal block filtering, unblocked damage path, `UNBLOCKABLE_ATTACKER`; needs static/effect grant + conditional forms to be design-flexible |
| Forced blocking: `must_be_blocked` (vanguard/taunt) | "This unit must be blocked if able." | **A in flight**; **P** for granting/conditional | Branch adds declaration-order demand semantics, skip rejection, legal action fallback, AI; needs grant + precedence rules documented (evasion wins) |
| "Can only be blocked by…" / "can't be blocked by…" | "This unit can only be blocked by units with power 2 or more."; "Can't be blocked by tokens." | **N** | Needs block-legality predicate hook (`can_block(attacker, blocker)` from capabilities/static effects); `cannot_be_blocked` alone is binary |
| "Reach" / anti-evasion | "This unit can block units with evasion." | **N** | Same blocker-legality predicate hook; no flag today |
| Must-attack imposition on opponent's units (goad) | "Enemy units must attack this turn if able." | **P/N** | `must_attack` is per-card intrinsic; needs temporary/granted capability flag from effects + optional extra attack target restriction; forced attacker logic exists once flag is grantable |
| "Can't block" / "can't attack" restrictions beyond flags | "Units with power 2 or less can't block."; "Pinned" | **P** | Pinned is a status (blocks attack/block); arbitrary restrictions need static rule/condition-aware capability flags or statuses with hooks |
| First strike / double strike | "This unit deals combat damage before units without first strike." | **N / R** | Requires two damage steps in `combat_actions` + AI/UI ordering; combat complexity budget; defer unless data demands |
| Deathtouch / lethal variants | "Any amount of damage this deals to a unit destroys it." | **N / R** | Changes lethal thresholds/assignment; good anti-chump long-term but defer |
| Excess damage / trample (Breakthrough) | "Breakthrough N: up to N excess damage to defending player." | **A** (capped N) / **P** (uncapped "all excess") | `CombatModifiers.compute_attack_assignment`; uncapped excess could be `breakthrough N=large` or a flag; careful with balance; strong anti-chump lever |
| Damage assignment choices (attacker splits among blockers) | "You choose how this unit assigns combat damage." | **A** (deterministic lethal-first + order) | Attacker orders blockers; Breakthrough arithmetic deterministic; no manual split decisions (good for pacing) |
| Protection / damage immunity / "can't be targeted" | "This unit can't be targeted by opposing effects."; "Prevent all damage to this unit." | **N** | Needs targeting-eligibility hooks + prevention; defer |
| Combat triggers / payoffs | "Whenever this attacks…"; "Whenever this blocks…"; "Whenever this is attacked…"; "Whenever this deals damage to a player…" | **A** | `unit_attacks`, `unit_blocks`, `attacked`, `damage_dealt` triggers; block-trigger window; `unit_blocked` |
| Combat damage triggers with source binding | "Whenever this unit deals combat damage to a unit, destroy that unit." | **P** | `damage_dealt` event exists; need event `source/subject` binding and filters for combat/effect kind; `event_field` makes much of this possible; AI/probe support modest |
| "Attacks and isn't blocked" triggers | "Whenever this unit attacks and isn't blocked, draw a card." | **N (small)** | No unblocked event/condition; add `unit_unblocked` (after blockers) or damage-step window |
| Attack redirection / redirect to a unit ("must be blocked"/defender choice) | "You may have this unit's combat damage dealt to target friendly unit instead." | **N / R** | Needs combat damage redirect hook; defer |
| Extra combat phases / multiple combats | "After this phase, there is an additional Combat Phase." | **N / R** | Turn flow supports one combat; extra combat is a major rules/AI/UI change; reserved |
| Attack/block restrictions based on board ("can't attack if…") | "This unit can't attack if its controller controls another unit." | **P** | Needs conditional capability flags from continuous effects; with static conditions + capability flags it becomes expressible |
| Blocking restrictions as cost/tax ("Pay 1 to block this") | "Units must pay 1 to block this attacker." | **N / R** | No block tax/cost step; defer |
| Positions / lanes / frontlines | — | **R** | Non-goal per core-mechanics-spike; no board position layer; not needed |
| Combat with tokens entering committed (anti-stall rule variant) | "Tokens enter the battlefield committed." | **P** (format-flag experiment) | `TokenHelper`/`ZoneMover` option + rules call site + format flag; analyze §3.4; do not hardcode default without data |
| Damage persistence rule variant ("damage isn't cleared at end of turn") | — | **N** (format experiment) | Only makes sense as a format rule flag (`format_rules`) evaluated in `turn_flow.clear_end_of_turn_damage`; big balance impact; test, don't default |

### 2.10 Timing and windows

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Start S1–S9 / End E1–E5 pipelines, Draw, Development, Combat | Canonical turn | **A** | `turn_flow.gd`; events at each step; Start/End hooks hardwired |
| Attack-trigger window, block-trigger window, damage, post-damage | Attack → blockers → block triggers → damage → cleanup | **A** | Pre-damage block window is a narrow existing precedent; adding a new window is engine-local but must be named in rules + tested |
| Operations (face-down reactive traps, auto-trigger, pre-paid) | "When attacked, …"; "When an opponent deploys a unit, …" | **A** (engine) / content-starved | `operation_zone` cards with one trigger; `trigger_system` scans them; ready/cost paid at set; optional resolution; no intervention (designer clarification) |
| "At the start of [your/next] turn/phase" windows | "At the start of your turn, if…"; "At end of turn, …" | **A** (`turn_started`, `phase_started`, `turn_ended`, `phase_ended`) | Events emitted with phase in context; extra S-step hooks (e.g., "Start S6" ordering) are not author-selectable; fine for most cards |
| Replacement/pre-damage/pre-death interception | "If … would …, … instead." | **N / R** | See §2.1 |
| Out-of-turn activated abilities / instant speed | "Pay 1 Military to give target unit +1/+1 during an opponent's turn." | **R** | P-05/E-12: no stack/priority; Operations + triggered prompts are the reactive layer. Reopening is a major rules decision (`U-CM1`) |
| Stack / priority passes / reaction chains | — | **R** | P-02/P-05; reserved; do not build; keep named window hooks if ever reopened |
| Cancel / counter an effect or card ("Negate") | "Cancel target Directive." | **N / R** | Needs stack-like or pre-resolution interception plus hidden-info/bluff design; reserved |
| Delayed/triggered "next time" effects | "The next time you would be attacked this turn, …" | **N / R** | Requires delayed trigger records; `schedule` reserved |
| Simultaneous multi-player decisions | "Each player chooses…" then resolve | **P** | Decisions are serialized one at a time; `distribute` reserved; possible with sequential seat decisions, not designed |

### 2.11 Player, team, global, and rule-modifier effects

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Asymmetric single-player effects | "Target opponent gains 1 Debt."; "You draw a card." | **A** | Player selectors/refs; `lose_life`, `add_counter`, `draw_cards`, `gain_life` |
| "Each / all / every" player effects | "Each opponent gains 1 Debt." | **A** (bounded) | `each_opponent` relation; `all`/`for_each`; content rules restrict per-attack multiplication; `all` player selectors supported for some ops |
| "Another player" / "a player other than…" | "Another player draws a card." | **P** | `other` filter is card-only; no player exclusion filter; small selector extension |
| Team scoping | "Your teammates…"; "Target opponent's teammate…" | **P** | Team field exists; `is_opponent`/`is_teammate`; no teammate relation in launch selectors or teammate blocking; team variants not a focus (E-16/E-17) |
| Turn/phase modifiers | "Take an extra draw step"; "Skip your next draw"; "Units you deploy enter ready" | **P/N** | `skips_next_draw` and extra draw flags are hardcoded; `extra_processing`/`extra_activation` legacy ops; no general rule-modifier hooks; "enter ready" needs token/zone entry options + static rule |
| Hand size, draw cadence, cost/life/debt rules | "Maximum hand size 5"; "Debt cap is 5 this game" | **N / R** | Hidden/global rule hooks; no rule-modifier layer; defer |
| Rule modifiers ("units can't block", "damage isn't cleared") | See §2.9 | **N** | As above — would be served by a small `RuleModifier` registry collected from continuous effects; high design power, high regression surface; propose only a tiny whitelist when needed |
| Alternate win conditions / "you win the game if…" | "If you control 3 Infrastructures at Start, you win." | **R** | G-R1/G-R6 no-launch; elimination/life/deck-out only |
| Elimination / last stand / draw | "When you are eliminated…"; "Two players eliminated simultaneously = draw." | **A** | `elimination.gd`; P-10; life zero / empty deck / concession |
| Forced discard / hand disruption | "Target opponent discards a card at random."; "Target player discards a card of their choice." | **P** | `discard_random` legacy op exists; chosen discard from opponent hand is hidden-zone/chooser work; "discard your choice" own-hand cost exists |
| Deck/hand size interactions ("if your hand is empty…") | `count` on hand cards? | **P** | Hidden-zone counts may be queryable; `PlayerView` gives own hand; opponents' hand counts exposed; `count` selector on hidden own hand may be restricted by `_hidden_card_matches_opaque`; verify; most likely need explicit count selectors |
| Tax / levy / upkeep costs on players ("at Start, pay or lose") | Edicts | **R** (D-11 deferred; first expansion module) | Reserved spec in `CANONICAL_LEXICON.md` §3.13; needs Edict subsystem; not launch |
| Opponent pay-or-bleed choices ("Demand/Offer") | "Target opponent may pay 2 Commerce. If they don't, they gain 2 Debt." | **N** (reserved `demand_offer`) | Needs opponent-seat decision + costs paid by non-active seat; `pay_cost` decisions can already be owned by a non-active seat (Quiet Knock), so mostly a decision kind + optional cost flow; earmark as first interactive expansion after alpha |
| Persistent player policies / pacts | "Until your next turn, opponents can't…" | **N / R** | Needs delayed/continuous effects on players; defer |

### 2.12 Randomness and deterministic PRNG (only seeded)

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Deterministic shuffle, opening hands, seeded RNG | — | **A** | `rng.gd` xoshiro128** state serialized in `GameState.rng_state`; `Checkpoint._rng_next_int` for rule effects; seeds in match config; replay determinism |
| Random discard | "Discard a random card." | **P** | Legacy `discard_random` exists, not reset-legal; outcome logged via events; needs a reset-legal generic "random from selector" op/decision + AI/hidden-info rules |
| Random target/damage | "Deal 2 damage to a random opposing unit." | **N** (small) | Generic random selection op using engine RNG + public log; easy once selector/effect value generalized; keep rare for readability |
| Coin flips / bounded jitter ("flip a coin"; "random 1–3") | — | **N** (small, probably unnecessary) | Pure deterministic seeded RNG supports it; but Iron Charter's tone favours determinism; recommend avoiding coin flips; "jitter" only if designer asks |
| Random order ("shuffle your hand into your deck") | — | **P** | Shuffle via RNG exists at engine level; needs op; hidden info implications; defer |
| Random effect selection ("choose at random one of…") | — | **N** (small) | Could be `random` mode; not needed for alpha |

### 2.13 Usage limits, flags, and "charge/maturity"

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Once per turn / once per game / per-source / per-player / shared allowances | "(once each turn)"; "once per game: …" | **A** | `LimitsLedger` with scope source/player/shared; shared processing & doctrine activation; `once_per_turn` legacy; reset S4 |
| Once per turn per card / per name / "first time each turn" | "The first time each turn a unit you control is destroyed…" | **P** | Per-source limit exists if keyed by source; "first time each turn *any* …" needs a player/global limit key; gates are per-event, so `per_turn` on a triggered ability is essentially "first time" if trigger source is player/global. Needs generic non-card limit owner (player key) — partially present via scope `player`/`shared` |
| Per-opponent-turn / per-phase resets | "Once during each opponent's turn…" | **P** | Ledger resets at S4 per global turn; per-turn = global turn; per-opponent-turn needs new key semantics |
| Limit resets on a different clock (start of your turn vs global turn) | — | **P** | Current legacy shorthand = global turn; reset-mode S4 = global turn; need explicit reset clock registry |
| Usage counters ("has 3 charges, remove 1…") | "This Infrastructure enters with 3 uses…" | **P** | Generic card counters + `remove_counter` cost + `if has_counter`/`for_each` covers this; depends on primitive #3 |
| "Until X" locks ("can't use again until your next turn") | — | **P** | A temporary status/capability flag with expiry, or counter, once status registry exists |
| Limits on token creation / per-turn caps | "Create a Citizen. (once each turn)" | **A** | Limits on activated/triggered abilities; per-turn caps exist |

### 2.14 Card identities and definitions

| Mechanic family | Illustrative rules text | Class | Current state / blockers |
| --- | --- | --- | --- |
| Single-faced cards (Unit / Infrastructure / Directive / Operation), Leaders, Doctrines, tokens, keywords | — | **A** | Five card types + leader/doctrine/token/keyword definitions; compiled schema-v2 + runtime |
| Leaders as command-zone-like deployable with redeployment tax | "Deploy your Leader; +2 generic after it leaves." | **A** | `leader_zone`, deploy action, tax; leader passive abilities only card-static/triggered today (no dedicated passive layer) |
| Doctrines as persistent player-attached ability sources | Passive/triggered/activated Doctrine | **P** (in flight) | `reset/doctrine-v2` / `doctrine-exploration.md`; needs generic host/continuous layer to be reusable |
| Multi-face / modal double-faced / split cards | "Play either half." | **N / R** | Definition-swap/face model, view/replay/hash complexity; reserve |
| Transform / flip / meld | "Transform this unit." | **N / R** | Same; reserve |
| Deck construction / formats / tiers / coalition | Deck validation, tier caps, 24-Unit floor | **A** | `deck_validation.gd`, format JSON, `match_setup.gd`; format flags configurable |
| Mulligan / sideboard / pre-game choices | — | **R** | Reserved (mulligan) / out of scope |
| Card-name / property references in rules ("cards named X", "a unit with Breakthrough") | "Search your deck for a card named…" | **P/N** | `has_keyword` filter exists; no name/id filter, no card-name search; hidden-zone search reserved |
| "Choose a card type / name / faction" (open choices) | "Choose a faction." | **P** | `choose_cards`/`choose_mode` can model fixed options only; free-form/name choices would need option generation; defer |

### 2.15 Generalized persistent policies and conditional triggers (the doctrine pattern generalized)

This is the designer's explicit "core mechanic that should exist." The *pattern* — **"a persistent source defines a condition + event- or state-based effect that applies while present"** — should become a first-class, source-agnostic feature:

| Variant | Illustrative rules text | Class | Required primitives |
| --- | --- | --- | --- |
| Static conditional modifier (state-based) | "While you have 3 or more Debt, friendly units get +1/+0."; "As long as you control an Infrastructure, this unit gains Vigil 1." | **N** | Continuous-effect compiler with `condition` per record (primitive #1); static handlers beyond `modify_stats` |
| Triggered passive on a persistent source (event-based) | "The first time each turn you gain Command, create a Citizen." (Doctrine); "Whenever a friendly unit is destroyed, you may draw a card." | **P** | Generic ability host + trigger bus (primitive #2); queue-time limits; virtual non-card sources with validity rules |
| Triggered passive with condition on event and state | "Whenever a unit you control attacks, if the defending player has 3 or more Debt, it gets +1/+1 until end of turn." | **P** | `event_filter` + `condition` already exist on triggered abilities; carried on the generic host; `player.defending_player.debt` path exists |
| Triggered passive that modifies future events (policy / replacement) | "The first time a friendly unit would be destroyed each turn, return it to hand instead." | **N / R** | Replacement/prevention pipeline (post-alpha) |
| Player-attached persistent effect from any source (Leader, Infrastructure, token, player status) | "While this Leader is on the battlefield, your Operations cost 1 less." | **N** | Continuous-effect compiler + cost-modifier hook + source providers |
| "Whenever you do X for the first time each turn" counters / triggers | "Whenever you process a card for the first time each turn, gain 1 Command." | **P** | Generic trigger host + player/global limit key; `LimitsLedger` exists; "first time" per event key |

The in-flight Doctrine v2 work implements the row "triggered passive on a persistent source" for one source kind. **Recommendation (`EC-P2`, Proposed):** land it behind a small internal interface (`AbilitySourceProvider` + `ContinuousEffectProvider`) so adding Leader / player / attachment sources later is registration, not refactoring.

### 2.16 Meta-capabilities (not card mechanics, but prerequisites for "all sorts of mechanics")

| Capability | Class | Notes |
| --- | --- | --- |
| Executable rules text / renderer for new ops | **P** | `tools/content_compile.py` `render_effect_phrase` and phrase maps are hand-written per op/trigger/condition; each new primitive needs renderer coverage + lint text alignment |
| Structured mechanic metadata on cards | **N** | `design.intent/role` is free text; AI/telemetry/coverage cannot know which mechanics a card exercises. Add optional `mechanics: [ids]` compiled into definitions and used by probes/scorecard |
| Generic "mechanic fired" telemetry | **N** | Needed to measure whether a passive/static/trigger is doing anything (source id, mechanic tag); event log has `ability_activated` only for activations |
| AI coverage contract per mechanic | **P** | Every op needs scoring; proposal: each registry entry declares an `ai_policy` (score handler id or generic heuristic) and a test that the bot's score is non-zero for the mechanic's probe scenario |
| Probe/test coverage contract per mechanic | **P** (exists for current vocabulary) | `scenario_probe_vocab.gd` + drift test; extend to new tables (static effects, statuses, counters, cost modifiers, decisions) |
| Scenario/test authoring helpers | **P** | Probes use hand-built engines and `_spawn` helpers; a shared `LabScenario` builder would cut per-mechanic test cost |
| Hidden-information/leak tests per decision kind | **A** (pattern exists) | `player_view_hidden_info_test.gd`, `player_view.gd` redaction; new decision kinds need the same tests |
| Deterministic replay tests per rule variant | **A** (pattern exists) | `golden_replay_test.gd`, `content_hash_replay_test.gd`, fuzz suite; format flags need coverage |

### 2.17 High-value missing capability sketches (illustrative target shapes — Proposed)

All snippets below are **illustrative target shapes for discussion**, not current schema. Existing field spellings are reused where possible (`op`, `selector`, `condition`, `event_filter`, `cost`); new keys (`static`, `values`, `modifiers`, `replacement`) are proposals.

**A. Conditional static aura / capability grant (continuous-effect compiler).**

Rules text: "While you have 3 or more Debt, friendly units get +1/+0." and "Friendly units have Vanguard (`must_be_blocked`)."

```yaml
# Doctrine / Infrastructure / Leader / Unit static ability — target shape
- kind: static
  name: Leverage of the Docket
  conditions:
    - op: gte
      left: { op: ref, path: player.self.debt }
      right: 3
  effects:
    - op: modify_stats
      selector: allies            # { controller: friendly, zone: battlefield, kinds: [unit], all: true }
      power: 1
      toughness: 0
      duration: while_source_on_battlefield
    - op: grant_capability
      capability: must_be_blocked
      selector: allies
      duration: while_source_on_battlefield
```

Target compiled / runtime record (what `DerivedState` would collect):

```json
{
  "kind": "static", "source": {"instance_id": 41, "kind": "doctrine", "seat": 0},
  "condition": {"op": "gte", "left": {"op": "ref", "path": "player.self.debt"}, "right": 3},
  "effect": {"op": "grant_capability", "capability": "must_be_blocked",
             "selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"], "all": true},
             "duration": "while_source_on_battlefield"}
}
```

Engine implication: `DerivedState.recompute` becomes: collect all `ContinuousEffect` records (static abilities on battlefield cards, Doctrine/Leader/player sources, status effects, temporary effects, granted abilities) → evaluate conditions once against pre-layer state (or layered, documented) → apply per layer → write effective stats/capabilities. Granting `modify_stats` today keeps identical results for the existing 10 Doctrines (regression: aura tests + golden hash).

**B. Triggered passive on a persistent non-card source (Doctrine virtual source — planned in `doctrine-exploration.md` §4, shown as target shape).**

Rules text: "The first time each turn you gain Command, create a 1/1 Citizen token."

```yaml
- kind: triggered
  name: Cadre Pipeline
  trigger: counter_added
  event_filter:
    op: all
    args:
      - { op: eq, left: { op: event_field, field: counter_id }, right: command }
      - { op: eq, left: { op: event_field, field: subject }, right: { op: ref, path: source.controller_seat } }
  limits: { per_turn: 1 }
  effects:
    - op: create_token
      token: citizen_token
      count: 1
      controller: controller
```

Required internals: source provider for doctrines (virtual id `-2 - seat`, not in `card_instances`); event bus scans providers on every triggerable event (not only when `trigger_seats` names seats); limits marked at queue time for self-triggering recursion; source validity (`is_player_alive`).

**C. Data-defined counter and status (rules-library definition).**

Illustrative rules: "Marked — Whenever this unit becomes blocked, it gets −1/−1 until end of turn. Clears when it leaves the battlefield."; "Charge N — put a charge counter on this Infrastructure at Start; remove 3 charge counters: deal 3 damage."

```json
// data/content/rules-library.json (target shape) — one entry per counter/status/flag
{
  "counters": {
    "charge": {
      "scope": "card", "cap": 6, "ui": "badge",
      "stat_effect": null,
      "on_leave": "remove", "expiry": "persists",
      "spendable_by_default": false
    }
  },
  "statuses": {
    "marked": {
      "scope": "card", "stackable": false, "expiry": "leaves_battlefield",
      "hooks": [
        {"on": "unit_blocks", "filter": {"event_subject_is_source": true},
         "effect": {"op": "modify_stats", "target": "self", "power": -1, "toughness": -1, "duration": "until_end_of_turn"}}
      ],
      "capabilities": {}, "ui": "token"
    }
  },
  "capabilities": {
    "must_be_blocked": {"scope": "combat", "active": "attacker", "ai_weight": 2.0}
  }
}
```

Engine implication: `DerivedState` reads counter metadata from the registry; status hooks are registered into the same trigger/continuous machinery (triggered status hooks fire through the generic host with the status as source; static status hooks emit continuous-effect records); cost components look up `spendable_by_default`/cost tags instead of hardcoded lists. `add_status`/`has_status` accept any registered id (lint/cap restrictions stay content-side).

**D. Cost modifier and alternate cost (cost pipeline).**

Rules: "Your Operations cost 1 less (minimum 1)." and "When this attacks, you may exert it instead of paying 1 Command: pin target opposing unit with power 2 or less." (the second already works via `may` + `cost` components).

```yaml
# Static modifier on a Doctrine — target shape
- kind: static
  effects:
    - op: modify_cost
      applies_to: { card_type: operation, controller: friendly }
      resource: generic            # or {"any": true}, or specific pool
      delta: -1
      minimum: 1
      duration: while_source_on_battlefield
```

```yaml
# Alternate play cost on a card — target shape
play_cost:
  base: [{ type: resources, generic: 1, pips: { industry: 1 } }]
  alternates:
    - cost: [{ type: commit, target: { controller: friendly, zone: battlefield, kinds: [unit], count: 1 } }]
      label: "Exert a friendly unit instead"
```

Engine implication: `CostCalculator.cost_variants(engine, seat, source, context)` = printed base → apply modifier records (order documented: additive then floor) → enumerate alternates; `LegalActions` enumerates play actions per legal cost variant; `CostManager` still validates/pays atomically; UI payment preview and cost model read the same API. **This is also the hook for "costs 1 more", "costs 1 less for each…", and temporary discounts.**

**E. Dynamic value / X / for-each amounts.**

Rules: "Pay X Industry: Deal X damage to target unit."; "Draw a card for each friendly unit."; "Deal damage equal to this unit's power to target unit."

```yaml
# for-each amount — target shape
- op: deal_damage
  selector: target
  amount: { op: count, selector: { controller: friendly, zone: battlefield, kinds: [unit], all: true } }
# stat-based amount
- op: deal_damage
  selector: target
  amount: { op: ref, path: stat.self.power }
# X cost (activated ability) — target shape
cost: [{ type: resources, generic: "{x}", pips: {} }]
xs: [0, 5]          # bounds; legal_actions enumerates payment amounts
effects:
  - op: deal_damage
    selector: target
    amount: { op: ref, path: cost.x }
```

Engine implication: `ExpressionEvaluator.evaluate_value` generalizes to evaluate value expressions at resolution; `effect_value`/`effect_count` schema accepts `int | value_expression`; costs add `x` binding; keyword placeholders (`{n}`) still compile to integer literals (zero runtime cost for existing keywords); cost model/AI need value estimates.

**F. Replacement / prevention (post-alpha sketch).**

Rules: "The first time a friendly unit would be destroyed each turn, return it to hand instead."; "Prevent the first 2 damage that would be dealt to target friendly unit this turn."

```yaml
# Replacement ability — target shape (replacement kind is reserved)
- kind: replacement
  name: Emergency Evacuation
  event: permanent_destroyed       # or "unit_destroyed", "damage_dealt"
  would_happen: true
  applies_to:
    selector: { controller: friendly, zone: battlefield, kinds: [unit] }
  conditions:
    - { op: eq, left: { op: ref, path: limits.this_turn.count }, right: 0 }
  limits: { per_turn: 1 }
  replacement:
    - { op: return_to_hand, selector: replaced_subject }
```

Engine implication: an `InterceptPipeline` at defined checkpoints (destroy, damage, leave-play, cost payment, draw) calls registered replacement/prevention providers in APNAP/controller order with a finite loop guard; each provider returns `apply | modify | replace | prevent`; events log `replaced`/`prevented`. **Scope discipline:** start with one event kind + one provider shape post-alpha; do not build a general dependency-ordered replacement stack.

**G. Attachments / upgrade relation (post-alpha sketch).**

Rules: "Rig — Attach to target friendly unit. Attached unit gets +2/+2. When it leaves the battlefield, destroy this Rig."

```json
// instance relation — target shape
{ "attachments": [ {"attachment_instance_id": 88, "host_instance_id": 41} ] }
// or on the attachment: {"attached_to": 41}
```

Engine implication: host-leave cleanup in `ZoneMover.on_leave_zone`; continuous-effect provider reads attached card's static abilities as if sourced by host; UI placement row under host; PlayerView includes attachments publicly; cascading cleanup deterministic. **Possible shortcut (recommended first):** attachment-lite — a permanent `grant_ability` + `modify_stats` record on the host with a named source, no card attached; covers "+2/+2 and Vigil" upgrades without a new relation, zone, or UI layout.

**H. Opponent pay-or-suffer decision ("Demand") + public reveal (first interactive expansion slate).**

Rules: "Target opponent may pay 2 Commerce. If they don't, they gain 2 Debt."; "Reveal the top card of your deck. If it is a Unit, draw it."

```yaml
# demand/offer — target shape (demand_offer decision kind reserved)
- op: demand
  target: { controller: target_opponent, kinds: [player] }
  prompt: "Pay 2 Commerce or gain 2 Debt?"
  cost: [{ type: resources, generic: 0, pips: { commerce: 2 } }]
  on_pay: []
  on_decline:
    - { op: add_counter, counter: debt, amount: 2, selector: target }
```

Engine implication: `DecisionManager` gains a `demand_offer` kind whose `seat` can be a non-active player; options are pay / decline with legality based on that seat's resources; if unpayable, auto-decline (no prompt); payment uses `CostManager` for that seat; information projection: the deciding seat sees the demand and public state, other seats see the outcome; AI must evaluate pay-vs-suffer using `LaunchMechanics`-style counter math. Public reveal is simpler: `ZoneMover` moves top card from deck to public "revealed" context, emits `card_revealed`, logs type/name; optional `choose` from revealed cards, bottom the rest only if designer approves visible top-deck manipulation.

---

## 3. Cohesive mechanic collection for the next iteration

### 3.0 Selection criteria (what makes the cut)

A mechanic enters the collection only if it passes all of these:

1. **Iron Charter identity fit:** dark-industrial institutional fantasy; unit-forward processing economy; five factions contest a capital; "same core game, played differently" (G-R1). No faction-exclusive subsystem for launch.
2. **Anti-stall / decision value:** it either creates a meaningful choice (attack/block triage, pay-or-not, target/mode choice, resource trade) or directly pressures the free-blocker/stall equilibrium (see §3.3). It is not another automatic trigger that adds words without decisions.
3. **Closed deterministic vocabulary:** expressible as data through registered handlers/selectors/expressions/costs/decisions; no per-card code; no nondeterministic RNG; replay-safe.
4. **Executable rules text and bot/UI tractability:** the renderer, AI, and UI can be taught it once and reused across cards; at most 2–3 new decision kinds per iteration; prompts remain bounded.
5. **Content economy:** one mechanic should serve multiple factions/cards and reuse the shared primitives; no one-card gimmicks.
6. **Evidence before scale:** each mechanic is proved in the mechanic testbed on 1–2 synthetic cards + a lab deck and measured before the 65+ card pool is redesigned around it (Phase 2 → 3 → 4).

### 3.1 Tier A — Core engine primitives to build now

These are not "cards"; they are the leverage points that make the launch library and future expansions cheap to author. Build in roughly this order. Effort: S = ≤2 days, M = 3–7 days, L = 1–3 weeks (single experienced dev, including tests/tooling; agent estimates).

| Primitive | Objective / what it unlocks | Key files/touchpoints | Acceptance tests | Effort / risk | Proposed vs existing |
| --- | --- | --- | --- | --- | --- |
| **P1. Continuous-effect engine** | Unified static effects with conditions, durations, and handlers beyond stats: `modify_stats`, `grant_capability`, `grant_keyword`/`grant_ability`, `modify_cost`, restrictions/rule flags (tiny whitelist). Conditional passives ("while…", "as long as…") work on any source. | `derived_state.gd` (replace layers 3/4 with record collector + layered apply); new `static_effects.gd` handler registry; `content_runtime.gd` (normalize static abilities, keep Doctrine compatibility); registry + schema (`op` entries for static effects or `static_effect` table); `content_compile.py` renderer; lint; probes; AI (`launch_mechanics` static aura awareness); UI card text comes from compile renderer | Static conditional stat aura applies/removes when condition flips; static `grant_capability` makes a unit unblockable only while source present; Doctrine aura parity regression (existing 10 Doctrines unchanged + legacy golden hash untouched); deterministic layer order tests; probe for each static effect kind | **L**; risk: layer ordering/condition timing; double-application with temporary effects; performance of recompute on every action (cache by state revision if needed) | New |
| **P2. Generic ability host + trigger bus** | Any source kind (card in any zone, Leader, Doctrine, player, later attachment) can host static/triggered/activated abilities; every triggerable event is delivered to all registered source providers; source validity + queue-time limits + first-time keys; multi-trigger events. | `ability_sources.gd` (new provider registry: card-zone provider, doctrine provider, player provider); `trigger_system.gd` (iterate providers instead of hard-coded zones; global collection independent of `trigger_seats`); `event_context.gd` (emit always to bus; keep `trigger_entries` for snapshot/replaced legacy); `content_runtime.gd` (stop flattening Doctrines; keep flattened fields as read-only view); schema `source_zone` enum expanded (`hand, exile, deck, leader_zone, doctrine, player` as allowed) + restrict by kind; drift/registry; probes; AI; UI (doctrine presentation) | Doctrine passive-only/triggered probes (from `doctrine-exploration.md` §4.2 table, all 10 proposals); player-source trigger test; hand/exile source test; recursion guard (queue-time limit) test; `unit_destroyed` observed by a Doctrine; APNAP ordering preserved; existing card triggers unchanged | **L**; risk: re-entrancy/self-trigger loops; performance (scan all sources on every event — cache provider index by event/seat); merging with in-flight `reset/doctrine-v2` and `reset/combat-capabilities` | New / in flight |
| **P3. Data-defined counters, statuses, and capability flags** | Move `COUNTER_META`, statuses, and flags into a rules-library definition table with scope/cap/expiry/overflow/on-leave/stat-bonus/capability-modification/hooks; engine reads definitions; generic `add_counter/remove_counter/add_status/remove_status/grant_capability`; counters can be spending costs; auras can add counters/statuses via P1. | New `data/content/rules-library.json` (or sections in `effect-vocabulary.json`); `derived_state.gd` (`_counter_meta` lookup; `_base_plus_counters` sums stat-bearing counters; status hooks); `library_hooks/status_hooks.gd` general; `counter_ops.gd`/`effect_hook_ops.gd`; `cost_components.gd` (counter cost lookup); schema-v2/source enums (or data-refs); registry cost-model/lint/AI/UI badge; probes | Registry-driven metadata parity for launch counters; custom card counter with stat bonus; custom player counter with cap+overflow; status with triggered hook; status with static hook (uses P1); grant/remove capability flag via effect and via static aura; spending a custom counter as cost; serialization/replay | **M**; risk: hidden behavior in `PlayerCounters`/`WardHook`/`DebtHook` (keep those as registered hook implementations, not ad hoc branches); content lint must stay restrictive for live pool | New |
| **P4. Dynamic values + cost pipeline** | Runtime value expressions for `amount`/`count`/`power`/`toughness` (`x`, `count(selector)`, `ref stat.*/player.*/event.*`, arithmetic, min/max); `modify_cost` static handler from P1; `CostCalculator` producing cost variants (discounts/surcharges with floor, alternate costs on cards and `may`); optional-trigger costs already exist. | `expression_evaluator.gd` (value evaluation, arithmetic); schema `effect_value`/`effect_count` extended; `ast_nodes.gd`/`effect_executor.gd` resolve values; new `cost_calculator.gd`; `cost_manager.gd`/`cost_targets.gd` accept cost variants and `x`; `card_play_actions.gd`/`legal_actions.gd` enumerate variants (bounded) and X values; `content_runtime.gd`; registry; cost model (value weights); compile renderer; lint; AI; UI payment preview; probes | Existing keyword ints unchanged (compile-time substitution); "damage equal to power" probe; "draw for each unit" probe; "costs 1 less (min 1)" applies to all matching cards for the right seat; alternate Exert play cost enumerates and pays correctly; unaffordable alternate excluded; X bounded enumeration; golden hash unchanged | **L**; risk: legal-action explosion for X/variants (cap X ≤ 5 and enumerate deterministically); cost-model/AI fairness; interactions with payment UI | New |
| **P5. Scoped decision substrate extension** | Opponent chooser routing (`chooser: opponent` actually asks the opponent), optional `demand_offer` and public `reveal`, possibly `distribute`; `choose` from revealed/public zones; hidden-info-safe projection. Do **only** the subset the selected launch mechanics need (recommended: opponent chooser + demand/offer + public reveal; defer private peek/search). | `decision_manager.gd` (new kinds, legal responses, seat routing); `ast_nodes.gd` (`open_target_decision` uses chooser seat; auto-decline/auto-resolve); `selector_resolver.gd` (who chooses, hidden card handling); `player_view.gd` redaction per kind; `action_view.gd`/`decision_modal.gd`; AI `launch_decisions.gd`/`launch_mechanics.gd`; probes (`decision_probes.gd`); registry/lint/schema; leak tests | Opponent chooses which unit to sacrifice (owner not asked); opponent demand pay/decline with unpayable auto-decline; reveal top card logs + events; PlayerView never leaks opponent hand/deck identities; stale/wrong-seat answers rejected; AI handles all three | **M**; risk: hidden-information leaks; AI for adversarial choice; UI modal flow; don't build beyond needed kinds | Partial (planned/ reserved names exist) |
| **P6. Registry & tooling single source** | Make the registry the generator for schema enums/snippets, lint allow-lists, renderer phrase tables, probe IDs, cost-model key checks, AI coverage metadata; add a per-entry conformance test and `mechanics` content metadata. | `data/content/effect-vocabulary.json` (+ split if needed); `tools/vocabulary_registry.py` (validate richer per-entry schema `params_schema`, `surfaces`); new `tools/gen_schema.py` or codegen step wired into `content_compile.py --check`; `content_compile.py` renderer tables read/generated from registry; `content_lint.py` allow-lists from registry; `scenario_probe_vocab.gd` fields generated; `tests/unit/architecture/registry_conformance_test.gd`; docs | Every launch entry has handler, schema surface, cost weight, probe, AI policy, text template, tests; adding a dummy entry without surfaces fails one clear test; existing registry validation + drift tests pass; legacy archive still passes fixture tests | **M**; risk: over-engineering; keep codegen for enums/tables only, handlers stay hand-written; migrate incrementally (start with new primitives, not all 363 entries) | New / extends existing |
| **P7. Mechanic lab lane (testbed) + scorecard** | Isolated experimental content + lab decks + probe/bot coverage + measurement; no live impact. (Detailed in §5.2.) | New source area / generation (`data/generations/lab/…` or `tests/fixtures/lab/` compiled by `content_compile` + lint profile `--profile lab`); `src/sim/mechanic_scorecard.gd`; `tools/mechanic_lab.py` (sim runner); telemetry additions; CI step; docs | Lab content compiles to its own bundle only; live `content_hash`/golden hashes unchanged; CI fails if lab content leaks into live; scorecard produces deterministic JSON for a lab deck pair vs baseline | **S–M**; risk: low if separate from gen-01; watch test runtime | New |

**Dependencies:** P6 can start immediately and should guide P1–P4 (registry entries first, then handlers). P2 depends on nothing in P1 strictly, but P2's Doctrine static+trigger test benefits from P1. P3's status static hooks use P1; P3's triggered hooks use P2. P4's `modify_cost` uses P1. P5 is independent. P7 should start first so P1–P5 prototypes land in the lab rather than in live content.

### 3.2 Tier B — Launch/alpha-eligible curated mechanic library

The recommended cohesive collection for the next card iteration. Each entry says what it is, the illustrative text, required primitives, data/schema surface, edge cases, UI/AI/probe implications, effort/risk, and its keyword/template/system form. **All are Proposed** until designer sign-off (§6, D-EC2).

#### B1. Conditional and triggered passives (the Doctrine pattern, generalized)

- **What / why:** The designer's explicitly requested core mechanic. Persistent sources (Doctrines, Leaders, Infrastructures, later units/tokens) carry "while…" static effects and "whenever/the first time…" triggered effects. This is the identity layer that makes factions play differently without exclusive subsystems: Government "while each opponent has Debt…", Military "the first time you attack each turn…", Industry "whenever a unit becomes ready…", Commerce "whenever an opponent pays Debt…", Underworld "whenever you spend Leverage…". It also directly reduces autopilot because conditional passives change attack/block/sequence decisions.
- **Illustrative text:** "While you have 3 or more Command, friendly units get +1/+0."; "The first time each turn a friendly unit is destroyed, you may draw a card."; "Whenever an opponent pays Debt, they gain 1 Debt."; "As long as you control an Infrastructure, your Operations cost 1 less (minimum 1)."
- **Required primitives:** P1 (conditional static), P2 (triggered passive from any source, queue-time limits, first-time keys), P3 (only if statuses/counters beyond launch are used; not required for the initial set), P4 (only if static cost-modifier variants are included; can be deferred within Tier B).
- **Data/schema surface:** existing ability schema supports static/triggered; add static `condition` (or `conditions`) on abilities and/or per-effect conditions; Doctrine runtime no longer flattens (P2); `mechanics` tag for attribution. No new keyword required — **plain card-text template/system** rather than printed keyword (unless designer wants one unifying keyword label; recommend not).
- **Rules interactions / edge cases:** condition re-evaluated at resolution for triggers vs continuously for statics; static effect ordering when two auras interact (layer order deterministic by source instance id + effect index; document); source leaving mid-trigger (fizzle unless `resolve_after_leave`); once-per-turn marks at queue time to prevent self-trigger loops (`token_created`, `counter_added`); FFA "each opponent"/"another player" scope; triggers on events emitted after destruction (snapshot) vs global watchers.
- **UI/AI/probe:** UI already compiles rules text; static conditional text renderer must include condition phrasing ("While …"); AI must evaluate static auras/conditions (currently only `modify_stats` auras are crudely valued); probes: one per static condition pattern and per triggered source kind; telemetry: `mechanic_fired` with mechanic tag for passives.
- **Effort/risk:** engine L (mostly P1/P2), per-card content S. Risk: passive trigger loops and "invisible value" — mitigated by queue-time limits, probes, telemetry, and a content cap (≤X passives per faction in the first pass).
- **Form:** **system** (everyday card-text template; no printed keyword).

#### B2. Modal cards and optional/alternative costs (decision-density injection)

- **What / why:** Cheapest fun-per-slot in the current engine: `choose_one`, `may`, `pay_cost` and the unused cost components (`discard`, `exile`, `lose_life`, `remove_counter`) already work. The critique found only 3 ordinary cards with optional choice and 0 modal cards. Modal/optional text creates decisions *within* a card without new rules, and non-resource costs give factions distinct decision textures (Government pays Ward/life? Commerce discards/exiles? Underworld sacrifices?). Extend `choose_one` beyond 2 modes only if a clear card concept needs it (raise cap to 3 as a small engine change, or keep ≤2 and compose).
- **Illustrative text:** "Choose one — Destroy target opposing unit; or target opponent gains 2 Debt and you draw a card."; "Development: You may exert a friendly unit. If you do, draw a card."; "As an additional choice when you play this, you may discard a card; if you do, deal 2 damage to target unit."
- **Required primitives:** none beyond existing AST/costs/decisions for ≤2 modes; optional P5 if a mode is chosen by an opponent or costs differ by play-time mode; P4 for dynamic costs.
- **Edge cases:** illegal modes excluded at resolution; auto-skip if no legal mode; mode with no legal target at resolution resolves as much as possible (documented no-op per mode); optional cost auto-declines when unpayable; non-resource costs must check legality (cannot sacrifice the last unit if effect requires it? per cost validation); `pay_cost` prompt budget.
- **UI/AI/probe:** UI already renders `choose_mode`, `confirm`, `pay_cost`; AI has decision defaults; probes already exercise nodes — extend probes for cost components not in pool (`discard`, `exile`, `lose_life`, `remove_counter`); AI needs scoring for alternative costs (already has payment option scoring).
- **Effort/risk:** **S** (content + probes/AI tuning). Risk: decision fatigue/modal bloat — cap modal/optional density per faction (e.g., ≥1/3 of cards have a real choice; ≤2 modes unless approved).
- **Form:** **card-text template** (existing AST), no keyword.

#### B3. Operations / reactive traps expansion (existing system, content-starved)

- **What / why:** The designated reactive layer (P-09/E-12) has 2 designs in 65 cards and ~1.3% of plays; all are defensive `attacked` triggers. Expanding to 6–10 Operations across all five factions (1–2 each) is the cheapest surprise/interaction fix and uses existing engine vocabulary (`operation_zone` trigger cards, any canonical triggerable event, optional `may`/`pay_cost`, pre-paid). It gives bluff/tension because Operations are face-down; Operations with trigger conditions like "when an opponent deploys a unit", "when a friendly unit is processed", "when an opponent sets an Operation", "at the start of your turn if…" create out-of-turn decisions.
- **Illustrative text:** "When an opponent deploys a unit: you may pay 1 Industry; if you do, target opposing unit gets −1/−0 until end of turn."; "When you are attacked: gain 1 Command."; "When an opponent draws their second card in a turn: they gain 1 Debt."; "When a friendly unit is destroyed: create a Citizen." (cost/limit caveats: one-shot Operation by nature).
- **Required primitives:** none (A); P2 adds more trigger events/sources and better FFA scoping but is not required for the first expansion.
- **Edge cases:** Operations are set face-down and pre-paid; multiple Operations trigger ordering (APNAP, player chooses own order); an Operation triggered on an event caused by its own resolution; Operations that require targets open `operation_trigger` pending; hidden identity until triggered; `each opponent` scope rules (no per-attack multiplication); `operations` interact with "when opponent sets an Operation".
- **UI/AI/probe:** UI shows face-down Operations and trigger prompts; AI needs Operation scoring/valuation (currently weak); scenario probe must cover each Operation ability; playtest telemetry `operation_played/triggered/resolved/declined`.
- **Effort/risk:** **S–M** content + AI. Risk: "gotcha" feel if overly strong/costless; cap density (1–2 per faction); Operations that make attacking even worse could aggravate stalls — design them to reward attacks/blocks or provide catch-up, not just punish aggression.
- **Form:** **card type** (Operation) with plain card-text trigger; no new keyword.

#### B4. Anti-stall combat package (evasion, forced blocking, reach, token variants)

See §3.3 for full trade-off analysis. Summary of what is in the default curated set:

| Mechanic | Illustrative text | Class now | Required primitives | Form | Effort/risk |
| --- | --- | --- | --- | --- | --- |
| Evasion / unblockable | "**Evasive** — This unit can't be blocked." / conditional "can't be blocked by units with power 2 or less" | A in flight (`cannot_be_blocked`); P for granted/conditional | Combat branch now; P1/P3 for granting, conditional, and "can only be blocked by…" predicate later | Keyword `Evasive` (or reuse plain text) if designer wants | S–M; risk of non-interactive races; keep bodies small/costed |
| Vanguard / forced block | "**Vanguard** — This unit must be blocked if able." | A in flight (`must_be_blocked`); P for granted/conditional | Combat branch now; P1/P3 for grants/static "your units have Vanguard" | Keyword `Vanguard` (plain-text alternative) | S–M; risk of feel-bad chump blocks; pair with Vigil/Breakthrough payoffs |
| Attack payoff / "isn't blocked" | "Whenever this attacks and isn't blocked, it deals 2 damage to the defending player." | N (small) | New `unit_unblocked` event or damage-step window + trigger condition; AI/UI/probe | Plain card-text template | M; strong anti-stall reward for attacking; watch Breakthrough overlap |
| Reach / life-loss finishers | existing `lose_life`, `deal_damage` player targeting | A | None (content); dynamic damage after P4 | Plain text; maybe shared template "reach" | S; risk of burn dominance; budget per faction |
| Token profile variants | "Militia" token (1/1, cannot block); "Worker" token with Exert synergy; not every token is a free blocker | A (new token data) | Token YAML + registry/probe/AI; maybe P1 static "tokens have…" | System data (token profiles) | S; risk: token identity muddle; keep 2–4 profiles max |
| Token enters committed (format flag / rule variant) | "Tokens enter the battlefield committed." | P | `TokenHelper`/`ZoneMover` entry option + format_rules flag + rules doc/test; scorecard measurement | **Format rule flag** (experiment), not default keyword | S engine / M validation; risk: cripples token archetypes; test only |
| Goad-like "must attack" imposition | "Enemy units must attack this turn if able." | P/N | P3 grantable capability flag with duration/aura + forced-attacker logic (exists); optional target restriction | Plain text / status | M; adds forced-action tension; risk of abuse; defer until grants exist |
| Deathtouch-like "any damage destroys" | "Any amount of damage this unit deals to a unit destroys it." | N/R | Damage-model change (lethal threshold) + AI; post-alpha | Keyword later | M; strong anti-chump but changes combat math; test post-alpha |

- **Edge cases to lock with tests:** evasion vs forced-block precedence (evasion wins, documented in combat branch); multiple forced-block attackers vs scarce blockers (declaration order, combat branch semantics); forced attackers with evasion; "must attack" + pinned/sick; control change (none); teammates don't auto-block; Breakthrough + Vigil + evasion ordering at damage.
- **UI/AI/probe:** combat branch already touches `combat_actions`, `legal_actions`, `heuristic_combat`, `combat_ui`, `card_presentation`, probes, tests. New "isn't blocked" event needs UI animation/text and AI valuation of unblocked attackers; "must_be_blocked" AI blocking already in branch; telemetry for attacks/blockers/chump blocks.
- **Form:** 1–2 printed keywords max for the combat verbs (e.g., `Evasive`, `Vanguard`); others as plain templates/system.

#### B5. Counter/status payoffs and one data-defined status

- **What / why:** Existing counters (Debt, Ward, Command, Leverage, +1/+1) are underused as *conditionals* and *costs* in cards (see critique §3.4): add cards that care about counters, spend them at interesting timings, or punish thresholds; then if a second named status is desired (e.g., `Marked`), prove the P3 data-defined status path with it rather than hardcoding. Avoid a status zoo: G-R4 one-sentence trackers max per status.
- **Illustrative text:** "Whenever you spend Leverage, target opposing unit gets −1/−0 until end of turn."; "Development: Remove a +1/+1 counter from a friendly unit: it gets +1/+1 and gains Vigil 1 until end of turn."; "**Marked** — When this unit is destroyed, its controller loses 1 life." (Marked as a data-defined status with a hook).
- **Required primitives:** A for launch counters; P3 for any new counter/status; P1/P2 for status hooks and counter-conditioned auras.
- **Edge cases:** cap/overflow semantics on new counters; status stacking/no stacking; status cleanup on leave and at turn boundaries; counters leave with card zone change; counter costs atomic (already in `CostManager`); `+1/+1` removal updating lethal state/effective power.
- **UI/AI/probe:** badges and tooltips for counters; AI counter-spend valuation (exists for Command/Leverage); probes for add/remove/move/cost/hook for the new entry.
- **Effort/risk:** content S; new counter/status M via P3. Risk: counter soup/readability; keep ≤1 new counter and ≤1 new status in the first iteration.
- **Form:** existing counters = plain text/system; new status/counter = **system data** (rules library) with no printed keyword unless it recurs heavily.

#### B6. Exert / readiness economy and "reclaim from processing" templates

- **What / why:** Exert (commit cost/effect) is a healthy three-way tension (attack/block/exert) and already used across cards/Doctrines; "whenever you exert" payoffs (`Crane Overseer`) and Exert-as-cost choices are flavourful for Industry/Military/Government. Reclaim/leave-processing (`reclaim_processed` / `move_from_processing`) is allowed by the lexicon but unused; it reinforces processing without adding ramp (returning a processed card costs capacity, not adds it). Both are low-risk, zero-new-primitive patterns that add decisions.
- **Illustrative text:** "Whenever you exert a unit, you may pay 1 Industry: draw a card."; "Development: Return a card from your processing zone to your hand; gain 1 temporary Industry." (the second needs temp resource; simpler: "draw a card"); "When this unit is processed, it gets +1/+1 until end of turn." (Mobilize pattern).
- **Required primitives:** none/new none (Exert events exist; reclaim op exists; `move_from_processing` exists); a "temporary resource" is NOT included here.
- **Edge cases:** exerting a unit that is sick/pinned/committed (D-05/E-06); exert triggers only on `unit_committed{reason: exert}` not attack/block; processing once per turn; leaving processing reduces capacity and effects order; reclaim cannot re-add capacity.
- **UI/AI/probe:** Exert prompts already in combat/UI; AI already values Exert; add probes for reclaim plus AI reclaim scoring sanity.
- **Form:** plain card-text templates (no new keywords).

#### B7. First wave of data-defined static effects beyond stats (capability grants + cost modifier as proof)

Within P1/P4, the first concrete static effect kinds to enable (each is the seed of many cards, not one card):
1. `grant_capability` (Vanguard/Evasive/`cannot_block`/`must_attack` to selected cards, with duration/condition) — proves combat flags can be granted, not only intrinsic.
2. `grant_keyword` for one or two simple parameterless/parametric keywords (e.g., Vigil 1, Breakthrough 1) with duration — the long-reserved `grant_keyword`.
3. `modify_cost` (generic/resources delta with floor for a filtered card set/controller) — proves the cost pipeline and unlocks "Operations cost 1 less" style Doctrines.
4. `grant_ability` (attach a triggered ability like "when destroyed, create a Citizen" to selected units) — bounded; one grant layer; max 4 granted; proves composition and the Fallback-style aura.

Keep rule-modifier flags (damage persistence, no-block rules) out of the first wave unless a specific card concept needs one; add a whitelist only after P1 exists.

#### B8. Mechanic library summary table (curated candidate set)

| # | Mechanic | Tier | Primitives | Form | Effort | Anti-stall / decision value | Recommendation |
| --- | --- | --- | --- | --- | --- | --- | --- |
| B1 | Conditional & triggered passives (Doctrines, Leaders, Infra, units) | Launch | P1, P2 (+P3/P4 optional) | System / plain text | L engine + S content | High: changes when/how to attack, spend, process | **Include** |
| B2 | Modal cards + optional/alternative costs (incl. unused cost components) | Launch | existing; P4 for dynamic; P5 optional | Plain text templates | S | High: per-card decisions | **Include** |
| B3 | Operations expansion (6–10) | Launch | existing (A) | Card type / templates | S–M content + AI | High: surprise/reactive layer | **Include** |
| B4a | Evasion (`cannot_be_blocked`) + static/effect grants | Launch | in flight + P1/P3 | Keyword (`Evasive`) + grants | S–M | High anti-stall; risk of race | **Include (limited density, costed bodies)** |
| B4b | Forced block (`must_be_blocked`) + grants | Launch | in flight + P1/P3 | Keyword (`Vanguard`) + grants | S–M | High anti-stall; forces interaction | **Include (limited density, "if able")** |
| B4c | "Attacks and isn't blocked" payoff | Launch | new small event/window | Plain template | M | High anti-stall reward | **Include as template** |
| B4d | Token profile variants (militia/etc.) | Launch | data only | System data | S | Medium anti-chump; design texture | **Include 1–2 new profiles** |
| B4e | Reach/life-loss finishers + dynamic damage | Launch | existing; P4 | Plain text | S | High inevitability | **Include** |
| B4f | Goad / imposed must-attack | Later | P3 grants (+combat) | Plain/status | M | Medium; interaction | Defer to after P3 |
| B4g | Deathtouch / first strike / double strike / extra combat | Post-alpha | N | Keywords later | M–L | Anti-chump but math/complexity | Defer |
| B4h | Tokens enter committed (format flag) | Experiment | TokenHelper option + format flag | Format variant | S–M | Potentially very high anti-chump; blunt | **Test in lab/format only; do not default** |
| B4i | Persistent-damage format flag | Experiment | format flag in turn flow | Format variant | S | High; destabilizing | Only if data demands; not default |
| B5 | Counter/status payoffs (+1 new data-defined status/counter) | Launch | P3 for new; existing otherwise | System/plain | S / M | Medium–high decision depth | **Include; ≤1 new status or counter** |
| B6 | Exert payoffs + reclaim-from-processing | Launch | existing | Plain templates | S | Medium; readiness tension | **Include** |
| B7 | First static effects: grant_capability, grant_keyword, modify_cost, grant_ability | Launch (engine) | P1, P4 | Engine + cards | L | Enables B1/B4 flexibility | **Include as primitive proof** |
| B8 | Non-keyword shared ability templates (Reprisal etc.) | Launch | compiler/template registry | Template | S–M | Content quality/reuse | **Include (small)** |
| B9 | Ops/player-source triggers, hand/exile sources | Post-alpha | P2 generalizes | System | — | Future space | Defer content; build P2 general |

### 3.3 Anti-stall analysis: what actually breaks "play a creature and pass forever"

**Diagnosis from the current pool/screen (cite `core-mechanics-critique.md` §0, §2.1, §7.2 and `reset-alpha-initial-screen.md`):** stalled-turn share after turn 4 = 60.2% starter / 33.3% standard / 34.1% FFA against a ≤20% target; turns without attack 64.8%/46.3%/43.5%; combat = 95.4% of damage, non-combat reach 4.6%; tokens ≈10.4 per game; 8/10 Doctrines are flat team auras with pay-1→token/counter activations; free 1/1 Citizen blockers can block immediately; damage clears at End; Breakthrough is scarce/capped and needs excess beyond lethal. The screen is tiny-n/one-bot, so treat magnitudes as triage, but the structural causes are real. **Stall is not one bug; it is the product of (a) free chump blockers, (b) no cost to not attacking, (c) no carry-over damage/inevitability except scarce Breakthrough and life loss, (d) symmetric defensive auras/tokens, (e) attacker risk from traps being tiny (2 Operations).**

Rank the anti-stall levers by expected effect and risk:

| Lever | Why it works | Engine needs | Effect strength | Risk / failure mode | Verdict |
| --- | --- | --- | --- | --- | --- |
| **Evasion (unblockable / can't be blocked by X)** | Turns some threats into real clocks; chump blockers stop answering them | In flight (`cannot_be_blocked`); grants via P1; conditional/blocker-filtered via capability hook later | High | Non-interactive races; defender agency drops; "evasive + enchantment" feels unfair. Mitigate: costed/small bodies, conditional evasion ("if you control…"), answers exist (removal/pin/life-loss), limit density | **Include** limited; test density (e.g., ~1 in 4–5 units across factions) |
| **Forced block / Vanguard (`must_be_blocked`)** | Forces the defender to trade or chump; punishes wide token boards if paired with Vigil/Breakthrough; makes "if able" interactions matter | In flight; grants via P1/P3 | High | Feels bad if mandatory bad blocks; removes defender choice; chump-blocking a Vanguard unit is still a stall if tokens are free. Mitigate: "if able", attach to mid-size threats, pair with attack payoffs | **Include** limited; monitor feel in playtest |
| **Attack payoff / "isn't blocked" trigger** | Rewards attacking even when blockers exist; makes attacking +1/+0/-life a decision | New `unit_unblocked`/damage-step event | High | Snowballs; overlaps Breakthrough; must not make attacking free | **Include** as template |
| **Breakthrough / excess damage (existing, expand/tune)** | Chip damage through chump blocks accumulates toward lethal | Existing capped Breakthrough; possibly "all excess" variant later | Medium–High | Too much makes blocking pointless; needs answers | **Include** via content tuning (more carriers/higher N where costed) |
| **Reach/life loss (non-combat inevitability)** | Bypasses blockers entirely; gives slow decks a clock | Existing `lose_life`/damage to players; dynamic damage via P4 | Medium–High | Burn dominance; removes board interaction | **Include** as complementary, not primary |
| **Token profile variants / tokens can't block** | Defangs free chump blockers at the source; distinguishes "militia" from "citizen" | Data profiles (A); static token buffs via P1 | Medium–High | Token archetypes weakened; Muster/Assemble/Fallback need retune; identity confusion if too many profiles | **Include** 1–2 variants; not all tokens |
| **Tokens enter committed (format flag)** | Bluntly removes free blockers the turn they arrive; slows token engines | TokenHelper entry option + format flag + tests | Very High (blunt) | Kills token defense; hurts Government/Industry/Underworld identity; new balance equilibrium unknown; likely needs token buffs elsewhere | **Experiment in lab/format only**; adopt only with positive data + designer call |
| **"Must attack" imposition / goad** | Forces opponent's creatures to attack → combat happens; removes "sit back" | P3 grantable must_attack + forced logic exists; optional target restriction | Medium | Can force bad attacks for opponent → feel-bad; can be used defensively to clear blockers? (must attack only); rules complexity low | **Post-alpha**, after grants exist; test if stall persists |
| **Deathtouch/lethal-any-damage** | Chump blocking becomes unprofitable (blocker dies and attacker survives only if first strike; with deathtouch the attacker kills any blocker, so chump trading is 1-for-1 at best and bad against big bodies); shrinks boards | New damage/lethal hook + AI | High | Changes combat math everywhere; defender AI/UI complexity; can make evasive/removal redundant | **Post-alpha**; strong candidate for expansion |
| **First strike / double strike** | Makes blocking/attacking math richer; first strike + deathtouch etc. | New damage steps; AI/UI | Medium (anti-stall only indirectly) | Rules complexity, two damage steps in UI; pile of keyword interactions | **Post-alpha**; not needed for anti-stall |
| **Persistent damage (no end-of-turn clear)** | Chip damage accumulates → blockers wear down → inevitable | Format rule flag in `turn_flow` + AI/UI/test | High (structural) | Huge balance shift; bookkeeping; makes tokens even worse; breaks current design assumptions; digital-first bookkeeping is easy though | **Lab/format experiment only**; do not default |
| **Operations/reactive traps (punish/redirect)** | Creates out-of-turn interaction and surprise; if designed as attack/block incentives, makes combat non-trivial | Existing (A) | Medium (interaction), variable on stall | Defensive traps can worsen stalls ("don't attack into open mana"); design offensive/comeback traps | **Include** with design guardrail: no more than 1 "punish attack" trap per faction, at least half Operations reward attacking/blocking |
| **Board interaction (removal/pin/fight)** | Answers must exist so evasion/forced-block aren't unbeatable | Existing; "fight" via dynamic damage (P4) | Medium | Too much removal recreates empty-board stalls? (no, but can make units worthless) | **Include** as answers; keep costs |
| **Anti-pass pressure rules (escalation: attackers get +1/+0 each turn; no-attack penalty)** | Directly taxes passing; impossible to stall forever | New format/rule-modifier layer; would need rule hooks (`RuleModifiers`) | Very High | Feels artificial/board-gamey; changes core rules identity; G-R1/R2 concerns (global rule, not per-faction, but new subsystem) | **Do not default**; consider a single format variant (e.g., escalation for lab/starter) only if content levers fail; would be designer decision |
| **Lower life total / initiative / draw tuning** | Shortens games; changes math globally | Existing format config | Medium | Doesn't fix board stalls, just shortens them; balance side effects | Cheap experiment via config, not a mechanic |

**Why not just one lever:** evasion without answers creates races; forced block without token/variant changes just feeds free chump blockers; token variants without reach still let tokens clog the board as attackers; persistent damage alone breaks the current defensive design. The collection deliberately pairs **threats that demand blockers (Vanguard), threats that ignore blockers (Evasive/reach), payoffs for attacking (isn't-blocked/Breakthrough), and fewer free blockers (token variants, fewer token makers)** so that attacking is a real decision on both sides. All of this is testable in the lab lane before card mass-authoring.

**Guardrails for the anti-stall package (Proposed):**
- Keep "if able" semantics on all forced-block/forced-attack text; no "must block even if bad" (already in flight).
- Evasion must be paid for and conditional on board state where possible; avoid 1-drops with unconditional evasion + pump (race snowball).
- Every faction gets at least one answer/interaction card per 13-card block; no faction is pure "can't interact".
- Cap density: no more than ~25% of Units have a combat verb keyword; max 2 keywords/card (current caps); at least 40–50% of cards have a real optional/modal/conditional decision.
- Test format variants as flags: `tokens_enter_committed`, `damage_persists`, `starting_life`, `initiative_turns` — never hardcode defaults until data + designer sign-off.
- Measure per mechanic: stalled-turn share, % turns with an attack, blockers declared per attack, chump-block rate, average game turns, deck-outs, win-rate spread, decision prompts per turn, "skipped optional prompts" (decline rate), human fun ratings. Target: stalled share ≤20–25%, turns-without-attack ≤35–40% (first lab milestone; final thresholds designer-set).

### 3.4 Tier C — Post-alpha / expansion mechanics (design hooks now, build later)

Each is deferred with a reason and the hook that keeps it additive. None should be built during the next iteration.

| # | Expansion mechanic | Why defer | Hook to keep now | Prerequisite to build later |
| --- | --- | --- | --- | --- |
| C1 | **Replacement / prevention framework** ("would … instead", shields, indestructible, redirect) | Ordering/dependency rules are a classic complexity trap; G-R6; current pool has no "instead" cards (E-19) | `ability.kind = replacement` reserved; damage/destroy/zone-move checkpoints are localized (`Checkpoint`, `CombatActions`, `ZoneMover`); events carry payloads | Pick 1–3 event windows (destroy unit, damage to card/player); define provider order (controller/APNAP) and loop guard; start with library hooks (Ward-like) only; add effects when card concepts demand |
| C2 | **Real attachments / Rigs / Augments** | Needs relation field, host-leave cascade, UI layout, AI valuation; G-R6 | `ZoneMover` leave hooks; continuous-effect provider abstraction (P1); `grant_ability`/`grant_keyword` for attachment-lite | Try attachment-lite upgrades first (persistent grant + stats, no card attached). Only build physical attachments if a faction needs equip-like recurring value |
| C3 | **Cost modifiers/discounts, alternate & additional costs, X costs as cards** | Engine P4 hooks are worth having now, but printing cost-manipulation cards before base costs are stable invites balance chaos; G-R6 | `CostCalculator` in P4; cost model supports weights; `may` cost offers exist | After P4 + one iteration of cost data; start with one simple discount (Operations -1) and one alternate cost |
| C4 | **Temporary resources / Credit / Borrow** | Economy risk (violates ramp guardrails if unconstrained); reserved names `Financed/Credit/Borrow` | Resource state already per-pool `available/capacity`; adding a temp add/expire record is small | Designer-approved economy experiment with caps; tie to Underworld/Commerce identity; do not mix with generic ramp |
| C5 | **Hidden-zone search / private look / peek / reorder (Survey/Case/Appraise)** | Hidden-info decisions need per-seat projection, AI without peeking, UI for private cards; G-R6 | P5 decision substrate; `hidden_zone_search`/`schedule` reserved; `look_top_select` reserved; `PlayerView` redaction pattern | Start with **public reveal** (top card reveal / opponent hand reveal) and own-deck "look at top 1–2, may put on bottom" after P5; shuffle/reorder last |
| C6 | **Opponent pay-or-bleed (Demand/Offer) and Edicts** | Most interactive, highest rules surface; Edicts explicitly deferred D-11; needs opponent decisions and Start-step hook | `demand_offer` reserved; non-active-seat `pay_cost` decisions already occur (Quiet Knock); Start pipeline S1–S9 has clean insertion points; Edict spec retained in lexicon §3.13 | First expansion after alpha: build `demand_offer` single-card version (P5) before full Edict subsystem; run as a Government/Commerce identity module |
| C7 | **New zones (Reserve, Stockpile/Market/Escrow, Stash)** | High cost (state/serialization/view/AI/UI/deck validation) for unclear need; reserved menu; 8 zones are enough for unit-forward game | Zone enum centralized in `GameState.ZONE_NAMES`; `ZoneMover` generic; `PlayerView` zone loop is data-driven | Only as a standalone designer-approved module replacing something of comparable weight (G-R2); likely never needed |
| C8 | **Delayed effects (`schedule`) / "next turn" / "next time"** | Adds pending state/timers across turns; can be approximated by Start/End triggers on an attached/delayed record | `schedule` AST node + decision kind reserved; turn/phase events exist | Build a minimal `scheduled_effects` list in state with a fixed trigger window (next Start/End) if a key card concept requires; avoid general "at any future time" |
| C9 | **Copy / transform / MDFC / split cards** | Definition swap breaks replay/hash simplicity and view projection; reserved | Definitions keyed by id; instances reference `card_id`; could snapshot a definition id for transformed face | Only if designer wants a faction-defining transformation mechanic; likely never for Gen-1 |
| C10 | **First strike / deathtouch / double strike / extra combats / attack redirection** | Combat math/AI/UI cost; D-10 limited combat extension deliberately | Combat resolution localized in `combat_actions.gd`; `CombatModifiers` static modifier pattern; `unit_unblocked` event from B4c is first step | Re-evaluate after anti-stall data; deathtouch most promising anti-chump; extra combat likely never for Gen-1 pacing |
| C11 | **Control change ("gain control of target unit")** | Owner/controller are distinct fields, but control change interacts with Leader/Doctrine/tokens/leave cleanup, summoning sickness, AI; not needed | `owner_seat` vs `controller_seat` already separate; `ZoneMover` `to_seat` | Post-alpha if theft/bribery becomes an identity pillar; otherwise no |
| C12 | **Stack / priority / reaction windows / instant-speed cards** | Contradicts P-02/P-05 design choice; huge UI/AI cost; Operations + trigger prompts are the reaction layer; not needed if B3 works | Named windows + trigger queue exist; `priority_seat` field exists in state | Only if designer reopens `U-CM1`; even then start with one reaction window (e.g., attack declaration) rather than a full stack |
| C13 | **Rule modifiers as cards** ("damage isn't cleared", "units can't block") | Broad rules changes hard to balance/read; format flags serve experiments | P1 continuous effect records can carry rule-modifier records; `format_rules` for global flags | Tiny whitelist (≤5 flags) if a strong card concept needs one; otherwise format-only |
| C14 | **New resource colors / seventh pool / conversion** | Violates accepted economy identity (P-01, G-R1); high balance risk | Resource pools already map-like; no hardcoded 5 in cost math except schema enums | Not planned; would require explicit designer reopening |
| C15 | **Edicts subsystem** | D-11 deferred to post-alpha expansion; needs `demand_offer`, status store, Start step, repeal action, events, UI list | Reserved lexicon spec §3.13; Start pipeline insertion point; `issue_edict` reserved op | First expansion module after C6 primitive; designer-approved registry PR + module |

### 3.5 Keyword vs plain template vs system: how to package mechanics

| Mechanic shape | Best packaging | Why | Examples |
| --- | --- | --- | --- |
| Short combat/board verb with parameter or boolean, recurred widely, needs a reminder on many cards | **Printed keyword** (data template, compile-time expansion, reminder text) | Board legibility; players learn one word; cost model derives weights; keyword-cap/lint governs density | `Evasive`, `Vanguard`, `Vigil N`, `Breakthrough N`, `Evasive`; possibly `Marked N` only if pervasive |
| Reusable triggered/conditional structure that appears on several cards but is not a "verb" | **Plain card-text template** (shared ability template in compiled content; optionally a "named template" tag without printing a bold keyword) | Avoids keyword bloat and keyword-slot caps; still compiled once with tested expansion; readable rules text | "When this is attacked: …" (Reprisal-style), "Whenever you exert: …", "At Start, if …: …", "When this attacks and isn't blocked: …" |
| Persistent policy/source/passive pattern (Doctrine passives, "while…", "whenever you…") | **System / data-driven ability** (no keyword) | Needs conditions/triggers/sources, not a word; each card is plain text built from AST/cost/static vocabulary | Conditional statics, triggered passives, counter payoffs, static cost modifiers |
| Cross-cutting rules/objects with their own state/lifecycle (replacement, attachments, cost modifiers, hidden-zone search, demand/offer, Edicts, new zones) | **System** (engine module + registry + schemas + UI/AI/probe contracts + rules section) | Cannot be a template; changes timing/state/view; needs dedicated tests and designer approval | Replacement/prevention pipeline, attachment relation, `demand_offer`, Edicts, cost-modifier pipeline (engine part) |
| Token variants, alternative token bodies | **System data** (token profiles) | Already data; no keyword needed; reminder text only for abilities on them | "Militia" token, "Worker" token |

**Guideline:** printed keywords should be reserved for *verbs on cards that appear in combat/board repeatedly*; count them and keep the printed keyword vocabulary small per iteration (the current 13 keywords were shaped for the old pool and should be revisited with the designer, not treated as fixed). Non-keyword templates give most of the reuse benefit with none of the "13 keywords is the whole mechanic set" rigidity. `D-01`/`G-R2` currently freeze the 13-keyword list; replacing/retiring keywords for the redesigned pool is a designer decision (D-EC4).

### 3.6 What is deliberately NOT in the recommended collection (avoid the wishlist)

- **A general scripting/custom-card-code mechanism** — rejected outright (AGENTS.md closed vocabulary).
- **Stack/priority/instant-speed** — keep Operations + trigger prompts; do not build.
- **Replacement/prevention as cards now** — hooks only; build after alpha with a narrow scope.
- **Physical attachment cards** — try attachment-lite upgrades first; physical attachments are an expansion module.
- **New zones** — none; existing 8 zones + ZoneMover options cover what the launch library needs.
- **Hidden-zone search/peek/private look** — start with public reveal and opponent demand; private look/search is post-alpha.
- **New status/counter zoo** — at most one new data-defined status/counter in the first pass; prove P3 with it.
- **Temporary resources, cost-modifier *cards*, new colors, conversion** — P4 hooks yes; printed cards no until base costs settle.
- **Persistent damage / token committed default** — lab/format experiments, not defaults.
- **Combat keyword pile (first strike/deathtouch/double strike)** — post-alpha; anti-stall does not require them now.
- **Alternate win conditions, positions/lanes, multi-face cards, Edicts at launch** — reserved; not needed.
- **"Just more cards with the current 13 keywords"** — the current critique shows vocabulary novelty is not the bottleneck; decision novelty is.

### 3.7 One-line version of the collection

> **Passive/conditional engines + real in-card choices + more Operations + a small, costed anti-stall combat package (Evasive/Vanguard/attack payoffs/token variants) + counter payoffs + Exert/reclaim templates**, all resting on four primitives (continuous effects, generic ability host, data-defined counters/statuses/flags, dynamic values/cost pipeline) and one testbed lane.

---

## 4. Robust extensibility architecture recommendations

### 4.1 Principles

1. **One definition, many generated surfaces.** A mechanic is defined once in the registry/rules library; schemas, lint allow-lists, renderer dispatch, probe ids, cost-weight keys, AI coverage metadata, and docs are derived or checked against it. Handlers remain explicit code (closed vocabulary; no scripting), but forgetting a surface should fail a conformance test, not rely on a manual drift scan.
2. **Composition over special-case ops.** Before adding an op, ask whether existing ops + selectors + modifiers compose it. Prefer generic modifiers (`grant_capability`, `modify_cost`, `create_token` options) over per-card ops. Retire legacy bespoke ops instead of extending them.
3. **Data-defined game concepts with registered hooks.** Counters, statuses, capability flags, static-effect kinds, cost-modifier kinds, replacement hooks are data definitions with small registered hook handlers (headless).
4. **Source-agnostic abilities.** A card in any zone, a Leader, a Doctrine, a player, an attachment are all ability sources; the engine asks providers, never `if doctrine` / `if zone == graveyard` in trigger collection.
5. **Decisions are the unit of interaction; auto-resolve the trivial.** Every new mechanic must specify its pending decisions, their seat, their legal responses, their auto-resolution rules, and their PlayerView projection. Prefer fewer, richer decisions over chains of tiny ones.
6. **Future-proof hooks, not future features.** Keep reserved seams (replacement checkpoint call sites, cost pipeline, source provider interface, scheduled effects list) but implement only what the current phase needs (YAGNI; see §4.9).
7. **Experiments are flags and labs, not forks.** Rule variants are `format_rules` flags; prototype mechanics live in the lab lane; production content only changes after selection.
8. **Determinism, headless core, and hidden-info safety are non-negotiable** (AGENTS.md): all mutation through validated actions; all randomness through engine PRNG; no time/frame/UI state in `src/core/`; AI/view get only `PlayerView`/legal actions.

### 4.2 Target architecture (data + runtime)

```
                           ┌──────────────────────────────────────────────┐
  Authoring (YAML)         │ data/generations/<gen>/source/**.yaml        │
  + rules library          │ cards / leaders / doctrines / keywords /     │
                           │ tokens / decks / set.yaml                    │
                           └───────────────┬──────────────────────────────┘
                                           │ content_compile.py
  Registry / single source ┌───────────────▼──────────────────────────────┐
  data/content/            │ effect-vocabulary.json (ops/events/selectors/ │
  effect-vocabulary.json   │ expressions/costs/decisions/keywords/...)     │
  + rules-library.json     │ + rules-library.json (counters/statuses/      │
  (counters, statuses,     │   flags/static-effect kinds/cost-modifier     │
  flags, static kinds,     │   kinds/rule flags)                           │
  cost kinds, rule flags)  └───────┬───────────────────────┬──────────────┘
                                   │ generates/validates   │ generates/validates
                     ┌─────────────▼──────────┐  ┌─────────▼──────────────────┐
                     │ schemas (v2 + source)  │  │ tooling tables: lint allow-│
                     │ (enums/snippets, or    │  │ lists, cost-model keys,    │
                     │  $ref to registry ids) │  │ renderer dispatch, probe   │
                     └─────────────┬──────────┘  │ ids, AI metadata, docs     │
                                   │             └─────────┬──────────────────┘
                                   │ compile             │
                     ┌─────────────▼───────────────────────▼──────────────────┐
                     │ compiled schema-v2 (runtime for accepted; dev for      │
                     │ accepted+experimental+draft) + manifest/content_hash   │
                     └─────────────┬──────────────────────────────────────────┘
                                   │ ContentDB.load / ContentRuntime
                     ┌─────────────▼──────────────────────────────────────────┐
                     │ GameEngine (headless, deterministic)                   │
                     │  submit_action → validate → apply → events → triggers  │
                     │   ├─ AbilityHost / SourceProviders (cards zones,       │
                     │   │    doctrines, leaders, players, attachments)       │
                     │   ├─ ContinuousEffectCompiler → layers → DerivedState  │
                     │   ├─ EffectExecutor + handler table (ops)              │
                     │   ├─ ValueEvaluator (ints/exprs/x/for-each)            │
                     │   ├─ CostCalculator (base→modifiers→alternates→pay)    │
                     │   ├─ DecisionManager (kinds + seats + legal responses) │
                     │   ├─ Combat / TurnFlow / ZoneMover / Checkpoints       │
                     │   ├─ EventBus (canonical events) → TriggerQueue (APNAP)│
                     │   └─ RulesLibrary (counters/statuses/flags/hooks)      │
                     └───────┬───────────────────────────┬────────────────────┘
                             │                           │
                 ┌───────────▼─────────┐     ┌───────────▼──────────────────┐
                 │ PlayerView (seat)   │     │ Event log / telemetry        │
                 │ + legal actions     │     │ (mechanic attribution)       │
                 └─────┬─────────┬─────┘     └──────────────────────────────┘
                       │         │
              ┌────────▼──┐  ┌───▼─────────────┐
              │ AI (only   │  │ UI (decision     │
              │ view+legal)│  │ modals, board)   │
              └────────────┘  └──────────────────┘
```

**Data-flow contract for any new mechanic (checklist):**
`definition (registry/rules-library)` → `schema (generated/ref)` → `compile/normalize/renderer` → `runtime handler + hooks` → `events/telemetry` → `PlayerView projection` → `AI scoring` → `UI presentation` → `probe(s)` → `tests` → `cost-model weight` → `docs`.

### 4.3 Registry as single source of truth

Today `data/content/effect-vocabulary.json` holds 23 tables with per-entry metadata (`id, status, description, follow_up_wp, params, handler, handler_status, cost_weight, probe, aliases, …`). It is validated by `tools/vocabulary_registry.py` and drift-checked by `tools/tests/test_vocabulary_drift.py` against text-scanned engine constants, schemas, cost model, probes, and content. **Recommendation:** split/keep it as the canonical **vocabulary registry**, and add a companion **rules library** (definitions of game concepts: counters, statuses, flags, static-effect kinds, cost-modifier kinds, replacement hook kinds, rule flags, templates) — either a second JSON file or additional tables. Registry schema per entry should carry, at minimum:

| Field group | Fields | Consumed by |
| --- | --- | --- |
| Identity | `id`, `table`, `status` (`launch / lab / reserved / legacy / dead`), `aliases` | drift test, lint, compiler aliases |
| Shape | `params` / `params_schema` (names, types, bounds, defaults), `required_fields` | schema generation/validation, compiler normalizer, renderer, probe |
| Semantics | `handler` (module.function), `handler_status`, `target_kind` (`card / player / card_or_player / none / self`), `plurality` (`each / all / single`), `value_fields` | `EffectTargeting`/`EffectExecutor` dispatch, AST target decisions, AI |
| Costs/pricing | `cost_weight` key(s), `pricing` notes | `card-cost-model.json` validation, `card_cost.py` |
| Coverage | `probe` id, `ai_policy` (handler/scorer + default value), `ui_text_template`, `telemetry_tag` | probes, AI coverage test, renderer, telemetry |
| Governance | `classification`, `follow_up_wp`, `introduced_in` / `rules_version` | docs, release notes, drift |

**Generator strategy (incremental, not a rewrite):**
- Keep JSON as the source; generate `schema-v2/common.schema.json` and `source/common.schema.json` enum sections (and param field validation where practical) via a small `tools/gen_schema.py` run in `content_compile --check`/CI; never hand-edit generated sections.
- Generate lint allow-lists and cost-model key checks from the registry (the lint already imports `vocabulary_registry`; replace hardcoded frozensets with derived sets).
- Generate renderer dispatch tables from `ui_text_template`/handler metadata, or at minimum require a render test per registered entry (the renderer stays hand-written only for complex grammar).
- `scenario_probe_vocab.gd` and probes should enumerate registry launch/lab entries so a new entry without probe coverage fails automatically; add per-mechanic `LabScenario` builders instead of one-off probe functions.
- A single `tests/unit/architecture/registry_conformance_test.gd` loops over every launch/lab entry and asserts handler exists, schema accepts a minimal valid example, renderer produces a sentence, probe id exists, AI policy exists, cost-weight key exists.
- Registry entries for **rule variants** (`format_rules` keys) and **telemetry tags** live here too so config flags are documented and typed.

### 4.4 Engine dispatch and handler contracts (interface sketches)

These are **Implementation choices / Proposed** sketches in GDScript style; exact names are open.

```gdscript
# src/core/library/static_effects.gd  (new)
class_name StaticEffects
extends RefCounted
## One handler per registered static-effect kind. Pure-ish: returns continuous records
## or applies directly in a documented layer. Handlers are deterministic and headless.

static func handler_for(kind: String) -> Callable: ...
static func collect_continuous_effects(engine, state) -> Array[Dictionary]:
    # returns flat records {source, kind, selector, condition, params, layer, duration, order_key}
    ...
static func apply_layer(layer: String, records: Array, ctx: Dictionary) -> void: ...
```

```gdscript
# src/core/library/ability_sources.gd (new)
class_name AbilitySources
extends RefCounted
## Each provider returns "hosts" that can supply abilities for a seat/event/zone.
## Doctrine: virtual source id -2 - seat, kind "doctrine", zone "doctrine".
## Player: virtual source id -100 - seat, kind "player". Card zones: existing card instance lookups.

static func providers() -> Array: ...
static func collect_trigger_hosts(engine, event_type: String, payload: Dictionary) -> Array:
    # {seat, source_kind, source_id, source_dict, ability_index, ability, source_zone, snapshot?}
    ...
static func source_is_valid(engine, host: Dictionary) -> bool: ...
```

```gdscript
# src/core/library/rules_library.gd (new)
class_name RulesLibrary
extends RefCounted
## Loaded from data/content/rules-library.json (or compiled bundle), resolved once at content load.
## defs: counters, statuses, capabilities, static_effects, cost_modifiers, replacement_kinds, rule_flags

static func counter_def(counter_id: String) -> Dictionary: ...
static func capability_def(flag_id: String) -> Dictionary: ...
static func status_def(status_id: String) -> Dictionary: ...
```

```gdscript
# Handler contracts (documented in registry; implemented as static funcs)
# Effect op:        func(engine, actor, effect, source, events, target, context) -> Dictionary {ok, error?}
# Static effect:    func(engine, record) -> void  + declare layer/param schema in registry
# Trigger matcher:  event_type + event_filter(expression) + condition(expression) + source_zone rules
# Status hook:      {"on": "unit_blocks" | "continuous" | "start_s5", "effect": <effect or static record>}
# Cost modifier:    func(engine, seat, card, context) -> Array[{resource, delta, minimum}]
# Value resolver:   func(engine, seat, expr, context) -> {kind:"int", value:int}
# Decision adapter: UI/AI adapter keyed by decision kind; legal_responses_for_state(state, decision) in core
```

**Dispatch tables** replace `match` ladders where new entries are expected often: `effect_executor.gd` op switch can become a dictionary `{op_id: Callable}` (or a module-dispatch by op id) registered from a static table that the drift test already scans; `expression_evaluator.gd` operator switch becomes registered evaluators; `DerivedState` static loops become the continuous compiler. Keep hot-path functions static/typed where performance matters.

### 4.5 Concrete refactors and generalizations needed now

Ordered by leverage; each is a subset of the work packages in §5.

1. **`DerivedState.recompute` → `ContinuousEffectCompiler`.** Today: base stats → counters → temporary `modify_stats` → battlefield static `modify_stats` → Doctrine `persistent_effects` `modify_stats` (two hardcoded loops, Doctrine scope limited to friendly_unit/friendly_leader). Change:
   - Collect records from (a) battlefield cards' static abilities (any kind, with condition), (b) Doctrine/Leader/player sources via providers (P2), (c) status hooks (`continuous`), (d) temporary effect records (`until_end_of_turn`, `while_source_on_battlefield`), (e) granted abilities (already bounded).
   - Sort records deterministically (`layer`, `source order`, `effect index`).
   - Layers: L0 base stats; L1 counters (data-defined stat contributions); L2 ability/flag grants (collect flags/abilities before capability checks); L3 stat modifiers from records (temporary + static, preserving current result order so legacy/reset parity holds); L4 restrictions/rule flags (whitelist). Conditions evaluate against the state as currently derived (document: conditions see stats before the record's own layer, or after lower layers).
   - Cache by a state revision counter if profiling shows recompute cost; keep recompute deterministic and side-effect-free (no events emitted from recompute; emit diff events separately where needed).
   - Compatibility: existing `modify_stats` results identical; legacy golden hash untouched; Doctrine aura tests pass.
2. **`TriggerSystem` + `EventContext` → `AbilitySources` bus.** Every triggerable event is offered to the bus; providers enumerate (seat, host, ability) cheaply by indexing static lookups (e.g., abilities by trigger event built at content load/instance creation). Keep `trigger_entries`/`trigger_seats` as optimization/snapshot hints for card events, but correctness never depends on them for global sources. Doctrine virtual source uses `source_kind: "doctrine"`, synthetic id `-2 - seat`, pseudo source dict; validity per provider (`is_player_alive`, source on battlefield/zone, not silenced). Limits: queue-time mark for once-per-turn triggers that can be re-triggered by their own effects (legacy once_per_turn and explicit `limits.per_turn`); deferred mark after successful cost payment for `may` pay-cost triggers (existing behavior). Multi-trigger events: allow `trigger: [a, b]` or keep one per ability and raise `MAX_ABILITIES_PER_CARD` only for templates; simplest is a compiler/trigger-host expansion of a `triggers` list into one ability per event at compile time (no runtime change).
3. **`content_runtime.gd` flattening cleanup.** Stop deriving behavior from flattened fields for schema-v2 definitions. Keep `effects/trigger/condition` fields as *derived compatibility views* only until UI/AI/tests read `abilities` directly; Doctrine no longer drops triggered/static/extra activated abilities; Directive/Operation abilities are uniform (a Directive may have multiple abilities; an Operation is a triggered ability with `source_zone: operation_zone`). **Important:** legacy v1 content and existing reset-alpha compiled content must keep working; gate on `_is_v2` / `keyword_expansion` as today and run golden parity + full alpha tests.
4. **Counters/statuses/flags → data definitions.** Move `COUNTER_META` fields into `rules-library.json` entries; `DerivedState._counter_meta` loads from library (fallback built-ins for legacy); `_base_plus_counters` sums stat contributions from counter defs; player counter hooks (`DebtHook`, `WardHook`, `StatusHooks`) become registered hook implementations referenced by definition id, not hardcoded id checks; `EffectTargeting`/`CostManager` accept counters by definition (`scope` + `cost_spendable`), not hardcoded enum; schema enums for add_counter/remove_counter/move_counter/spend_counter use data-refs or generated enums covering live + lab; lint keeps the live pool restricted to approved ids. Capability flags become definitions with optional combat semantics implemented by a small hook table (`combat_rules.gd` reading flags through `DerivedState.capabilities()`); flags can be granted/removed by continuous records/temporary effects/statuses. Remove direct `card["capability_flags"].has(...)` reads outside `DerivedState` (the combat branch already centralizes most reads; enforce via test/grep).
5. **Values and costs.** `effect_value`/`effect_count` schema: `integer | placeholder | value_expression` where `value_expression` uses the expression grammar (`op` nodes) plus new arithmetic/aggregate ops and `x`/`event_field`/`stat`/`count` refs; `ExpressionEvaluator.evaluate_value` returns typed ints deterministically; runtime resolves values at execution (after targets/decisions where relevant, e.g., X from payment, count at resolution); keyword placeholders compile to literals so existing keywords are unaffected. `CostCalculator` pipeline: base components → `modify_cost` records (scope: card type/faction/controller/selector match; additive delta per pool/resource or `any`; floor per component; documented order) → legal cost variants (base + alternates, each a component list) → payment plans via existing `CostManager.enumerate_payments` (extended for X ranges, capped). Hand-play legal actions enumerate one action per valid cost variant (payload carries chosen variant id or emission); AI/UI show variant labels. `may` already supports cost offers; extend list if alternate-cost offers for triggers are needed.
6. **Decisions:** `DecisionManager.IMPLEMENTED_DECISION_KINDS` gets new kinds only as needed (`demand_offer`, `reveal`/`choose_from_revealed`, maybe `distribute` later); `request()` gains optional `seat` override from chooser (`selector.chooser == "opponent"` → chooser = opposing player resolved from context; ties/multiple opponents need a target choice first); `AstNodes._open_target_decision` uses chooser seat; `PlayerView._project_decision` already redacts by owner; add kind-specific projections only for hidden-zone info; UI `action_view.gd`/`decision_modal.gd` handle new kinds; AI `launch_decisions.gd` + `launch_mechanics.gd` score them. For `demand_offer`: seat = target opponent; options = `pay` (with payment options) / `decline`; auto-decline if no payable option; payment uses `CostManager` for that seat; log decisions; never leak hidden info; `legal_responses_for_state` must not expose secret option data to opponents (only the deciding seat sees its choices).
7. **Effect ops consolidation & legacy policy.** Add a generic `move_card` op (selector → destination zone, position, face_up, controller/target seat) to replace most one-off zone ops (`return_to_hand`, `exile`, `move_from_processing`, `recover_unit`, `blink`, `return_from_exile`) compositionally; keep launch ops as aliases or wrappers until content migrates; mark legacy ops `legacy` and exclude them from reset/lab schemas after alpha stabilizes. Do **not** add new bespoke ops for one card idea.
8. **`LegalActions` scaling.** Stop relying on clone-and-simulate as the primary legality filter: keep `list_valid_actions` for tests but have UI/AI use `list_legal_actions` whose builders prune by construction (combat combos, payment variants, alternate costs, X ranges, modal pre-checks). Add explicit budgets (`max_cost_variants`, `max_x`, `max_actions_per_phase`) and deterministic truncation rules that never hide required forced actions (combat branch's greedy must-block fallback is the precedent). Measure average candidates/actions per decision in the scorecard.
9. **Telemetry and mechanic metadata.** Add optional `mechanics: [tag]` to card/leader/doctrine/keyword/token source; compile into definitions; emit `mechanic_fired{tag, source_kind, source_id}` or structured telemetry counters for passive/static/triggered/decision events; balance metrics and scorecard read them. This is the only way to know whether "conditional passives" are actually firing and influencing games.
10. **Lint/testbed profile.** Add `--profile lab` (or separate set/generation) that relaxes pool-shape/complexity/cross-exemplar rules while keeping safety checks (vocabulary closure, cost/text alignment optional, schema validity, output path restricted to lab bundle). Never let lab source compile into live runtime/decks. Keep `status: experimental` dev-only compile as the mechanism.

### 4.6 Schema and content conventions

- **Additive schema evolution:** new optional fields/ops first; bump `registry_version`, `schema_version` only on breaking changes; keep legacy `schema_version`/v1 fixtures archived and runnable until removed by policy.
- **Schema-v2 and source schemas stay in lockstep** (test comparing enums/fields) or source is reduced to a thin overlay of schema-v2; today both are ~equal size and manually duplicated. Prefer generating the shared enum/field portions from the registry.
- **Ability object is uniform** across card/leader/doctrine/token/keyword/operation with `kind` and optional `source_zone`/`source_kind`; runtime never branches on card type for ability semantics.
- **Keywords and templates** are compile-time only; runtime consumes literal abilities (`keyword_expansion: "literal"`), as today; non-keyword templates should follow the same literal-expansion path with a template id and parameter placeholders so runtime never knows templates exist.
- **Reserved registry entries** are declarations of intent, not scaffolding. Keep them only where they encode an accepted future module (e.g., Edicts per D-11); do not add reserved entries for speculative mechanics (they create shelfware and lint confusion).
- **Content caps as lint data:** caps like `MAX_MODES`, `MAX_ABILITIES_PER_CARD`, static-effect counts per card, status/counter allow-lists per set are content-policy config, not engine constants, so lab/live sets can differ.

### 4.7 Determinism, headless core, PlayerView, AI, and UI contracts

- **Determinism:** recompute/order iteration over sorted ids; no dictionary-iteration-order-dependent logic; any RNG use goes through `engine._rng_next_int`/`Checkpoint` with logged outcome; new ops must not read wall-clock/frame/UI state; replay tests cover each new rule path (at least one deterministic scenario per mechanic; reset golden hashes refreshed only at documented content cutovers).
- **Headless core:** `StaticEffects`, `AbilitySources`, `RulesLibrary`, `CostCalculator`, value evaluator live under `src/core/` (or `src/core/library/`), typed GDScript, no scene/autoload/UI imports; boundary tests already exist (`tests/unit/architecture/*_boundary_test.gd`) — extend for new modules.
- **PlayerView:** any new decision kind or state (attachments, delayed records, revealed cards, scheduled effects, skilled counters) must project safely per seat; hidden-zone options only visible to the seat that legally knows them; log public outcomes (`decision_requested`/`decision_resolved`, events) without leaking options to opponents. Add leak tests per kind.
- **AI:** AI remains `PlayerView` + legal actions only. Prefer **generic scoring helpers** over per-card logic: value of a decision kind, value of a status/counter/flag from its definition (`ai_weight`), value of gaining a capability (evasion/forced-block), value of cost variants. Provide deterministic defaults for all new decision kinds so randomness-free play never stalls; add tests that the bot selects plausible options for each new mechanic in the lab.
- **UI:** `action_view.gd` summaries and `decision_modal.gd` must handle every implemented decision kind; card presentation reads compiled `rules_text` (so renderer coverage is a UI requirement too) and displays registered counters/statuses/flags from definitions (icon/tooltip/colors data-driven); combat UI displays capabilities via `DerivedState.capabilities` (combat branch does this). Hidden-zone decision UI is the biggest cost — defer.

### 4.8 Versioning, feature flags, legacy archive policy

- **`rules_version` (`0.2-reset` → e.g. `0.3-mechanics`)** is stored in content manifest/state; format config (`data/formats/*.json`, `format_rules`) drives variant flags. New rule-changing flags (e.g., `tokens_enter_committed`, `damage_persists`) must be explicit format fields with defaults preserving current rules and tested in both states.
- **Feature flags vs vocabulary status:** use registry `status: lab` (or content `status: experimental`) for mechanics in development; promote to `launch`/`accepted` with a registry PR + designer approval (per G-R2/G-R6 the launch vocabulary is frozen for the live alpha pool; the next iteration's vocabulary change should be an explicit designer decision, D-EC4).
- **Legacy archive policy (recommended):** after the next vocabulary/mechanic decision, move legacy ops/events/keywords that no live content uses out of reset/lab schemas and into an `archive` registry status/fixture set; keep their tests as archive-only. Do not delete the engine paths until fixtures migrate, but stop them counting as "available vocabulary" and stop paying AI/UI/probe maintenance on them. (Today 114 legacy entries are drift-scanned alongside live ones; that is fine for the audit but should not shape the design space.)

### 4.9 What NOT to build (YAGNI)

- No scripting/Lua/expression eval with arbitrary code; no per-card handlers or custom functions in content.
- No stack/priority/reaction-window subsystem for Gen-1 (Operations + triggers are the reaction layer).
- No general dependency-ordered replacement/prevention stack; only narrow post-alpha hooks when cards demand them.
- No new zones, attachments, copy/transform, multi-face, positions, or alternate win conditions in the next iteration.
- No generalized "rule engine DSL" for rule modifiers; a tiny whitelist (if any) with format flags for experiments.
- No full hidden-zone search/peek/AI simulation now; start with public reveal / opponent demand when P5 lands.
- No speculative registry entries for unnamed future mechanics; no reserved vocabulary without an approved module.
- No premature codegen of handlers or schema for all 363 legacy/reserved entries; generate enums/tables incrementally for new and active tables.
- No multiplayer/network work here (deterministic action protocol already supports authority; don't redesign).

### 4.10 Scaling and decision-explosion guardrails

- Record per-action legal-action candidate counts and per-decision option counts in the scorecard/sims; set budgets and alert when a mechanic raises mean options per decision beyond a threshold (designer-set; e.g., target ≤6 visible options, paginate beyond).
- Prefer pre-play mode/target selection for Directives/activated abilities (current P-04/P-05), resolution choice only for triggers/optional effects; avoid nested mandatory choice chains >2 deep.
- Auto-resolve singleton mandatory choices and auto-decline zero-option optionals (already implemented) — keep this invariant in every new decision kind.
- Use deterministic pruning in legal action builders, not post-hoc cloning; cache provider indexes (trigger abilities by event, static records by layer/source) with invalidation on zone changes; profile `recompute` and trigger scan in the scorecard.
- Cap `for_each`/dynamic counts and X ranges in schema/lint for live content; allow larger in lab for stress tests.

### 4.11 Risks and mitigations

| Risk | Why it is real | Mitigation |
| --- | --- | --- |
| Engine becomes a framework project with no cards/playtest progress | Primitives are broad; scope creep easy | Time-box Phase 1; each primitive lands with one lab mechanic proving it; designer gate at WP3 before card redesign |
| Passive/static combinations create infinite loops or hidden state drift | Triggered passives can trigger themselves (`token_created`, `counter_added`); static layers interact | Queue-time limit marking; deterministic layer order; recompute side-effect-free; loop guards + fuzz/property tests; per-mechanic regression tests |
| Legal-action / AI cost explodes | More choices/variants/X/modes multiply candidates; cloning per candidate | Prune by construction; budgets; auto-resolution; scorecard tracks candidate counts; bot uses structured decisions not brute force |
| Hidden-information leaks | Opponent decisions, reveal, hidden-zone choices touch projection | Per-decision-kind leak tests; PlayerView redaction by owner; public outcomes only in logs; security review before any hidden-zone op |
| Drift across registry/schema/lint/renderer/AI/UI | Nine hand-maintained surfaces today | P6 registry-driven codegen/conformance tests; CI drift gate stays mandatory |
| Content variety turns into word soup / status zoo | Easy to add counters/statuses once P3 lands | Content lint caps (≤1–2 new status/counter per iteration; ≤X statuses/player; card text complexity caps); readability playtest |
| Anti-stall mechanics swing to uninteractive races | Evasion/reach/persistent damage reduce interaction | Pair threats with answers; density caps; lab metrics on stalled share AND turn length AND interaction (blocks, operations, decisions); designer sign-off |
| Live playtest destabilized by experiments | Alpha pool and formats are live | Lab lane + `experimental` dev-only compile + format flags defaults-off; live content/format/golden hashes unchanged by lab work; CI check |
| Legacy/fixture complexity slows every change | 114 legacy entries, legacy rules mode, archive fixtures | Keep fixtures read-only and out of live schema over time; archive policy; don't let legacy constrain new vocabulary |

---

## 5. Implementation roadmap and work packages

### 5.1 Sequencing at a glance

```
Phase 0  Lab lane + scorecard + registry plan           (S–M, parallel; no live change)
Phase 1  Primitives:
         1.1 Continuous-effect engine   ──┐
         1.2 Ability host + trigger bus  ├─ with in-flight Doctrine/Combat branches folded in
         1.3 Data-defined counters/statuses/flags ─┘
         1.4 Dynamic values + cost pipeline
         1.5 Scoped decision extensions (only what launch pack needs)
         1.6 Registry/tooling single source (runs alongside)
Phase 2  Mechanic testbed prototypes for the curated launch pack + lab decks + sim/human evidence
Phase 3  Designer selection workshop (accept/adjust/cut mechanics; keyword slate; anti-stall policy)
Phase 4  Card pool redesign from selected mechanics (content, titles, templates, bot, playtest)
Phase 5  Expansion modules, each its own gated project (replacement, attachment, demand/Edicts, cost cards, ...)
```

**Ordering rules:** Phase 0 lab lane should exist before any primitive prototype content is authored so prototypes never touch `gen-01` live source. Phase 1 primitives can proceed in parallel once registry entries (P6) define their names/shapes; P1.1 must land before P1.3 status static hooks and before any "grant" static effect; P1.2 must land before Doctrine/Leader/player passive prototypes. Phase 2 starts per-mechanic as soon as its required primitive is on `main` (no need to wait for all of Phase 1). Phase 3 is a hard designer gate before Phase 4. Phase 4 is normal content work with the existing compile/lint/probe/AI/playtest loop. Phase 5 modules are gated individually by designer approval and evidence.

**What already helps:** `src/core/content_runtime.gd`, `DerivedState`, `TriggerSystem`, `DecisionManager`, `CostManager`, `zone_mover.gd` already have clean seams; the in-flight branches should merge first or be folded in as first consumers (avoid rebasing pain). The legacy archive and `rules_mode` branching are stable and should not block new work.

### 5.2 Mechanic testbed: the "lab lane"

**Goal:** prototype, test, and measure a mechanic end-to-end (content YAML → compile → engine → probes → bot → lab decks → sim/human) without touching the live `gen-01` accepted pool, live formats/decks, or golden/content hashes.

**Existing hooks we can use:**
- Source `status: experimental | draft` compiles only into `compiled/dev` (`set.yaml` `active_statuses: [accepted]`, `dev_statuses: [accepted, experimental, draft]`); live runtime uses only `accepted`. `ContentDB.load_dev_content("gen-01")` already loads dev (used by `alpha_smoke.gd`, slice tests, probes).
- `content_compile.py` takes `--generation`; `scenario_probe` runs dev-content probes automatically; `ContentDB` loads from a directory path; `alpha_smoke.gd` loads dev content + dev decks and runs deterministic matches.
- `content_lint.py` supports `--card`, `--pool-shape` override; it is Python and can take a lab profile.

**Gaps that make naive `experimental` in `gen-01` painful (must fix in WP0.1):**
- `_pool_shape_enabled` counts all non-archived cards (including experimental) toward per-faction/type/tier shape; adding 6–10 lab prototypes will trip `POOL_*`/`CARD_COMPLEXITY`/`KEYWORD_PAIR_*` and other live-pool rules.
- The dev content hash and slice smoke/probe expectations are pinned to the 65-card dev bundle; adding lab cards changes hashes/coverage expectations for live probes unless separated.
- Every dev ability must be probed; lab cards need probes too (good) but shouldn't drag live CI coverage numbers around.

**Recommended design (Implementation choice; options):**
- **Option 1 (recommended): separate lab source generation/directory**, e.g. `data/generations/lab-01/source/` (or `tests/fixtures/lab/content/source/`) with its own minimal `set.yaml` (`policy.active_statuses: []` or `[accepted]` lab-only; `status: experimental` or `lab`), its own manifest/bundle under `data/generations/lab-01/compiled/`, and its own lab decks/formats (`format_rules` with any experimental flags). `content_compile.py --generation lab-01`, `content_lint.py --generation lab-01 --profile lab`, `ContentDB.load_generation("lab-01")` / `load_dev_content("lab-01")` (already parameterized). Add a CI check that live `data/generations/gen-01/compiled/runtime` and `data/decks` are byte-identical to before when only lab changes.
- Option 2: use `status: experimental` in `gen-01` source but add a `--profile lab` lint that excludes non-accepted from pool shape and complexity caps, and split dev bundle hashing/coverage into `dev` vs `lab`. Less clean (lab still shares keywords/tokens/set with live).
- Either way: **lab content is never `accepted`; lab decks/formats are separate files; lab-only keywords/templates don't enter the live keyword registry** (mechanic definitions can use plain static/triggered abilities without a printed keyword until selected).
- **Lab decks:** 1 mono-faction lab deck per faction built around the mechanic under test (e.g., 40 cards with mechanic carriers + enablers + answers) and a shared baseline gauntlet (current standard presets or a fixed reference deck). Sim runner: extend `alpha_smoke.gd` or add `tools/mechanic_lab.py` + `src/sim/mechanic_lab.gd` that takes generation + deck + seeds and outputs scorecard JSON (deterministic). Do not commit reports; outputs to temp/reports ignored.
- **Lab probes:** a `lab_probes.gd` / auto-probe convention that runs each lab ability once with a measurable delta and records it; scenario probe coverage gate for lab bundle separately.
- **Lab bot:** heuristic bot must at least have generic scoring for new primitives; add lab-specific scoring only when the generic fallback is demonstrably misleading (test both a "baseline heuristic" and a "mechanic-aware heuristic" to avoid overfitting conclusions to one bot policy).
- **Lab metadata:** each prototype card/mechanic gets `mechanics: [id]` tags; telemetry counts trigger/fire/choice events by tag. Scorecard aggregates by tag, not by card.
- **Graduation:** a lab mechanic is promoted to live only by copying/authoring accepted YAML into `gen-01/source` (or the next generation source) after Phase 3 selection; lab entries stay in lab as regression fixtures/probes.

### 5.3 Evaluating "is this mechanic fun / anti-stall?" before mass card authoring

**Principles:** one bot is not evidence of fun; use deterministic sims as *triage* for structural pathologies (loops, stalls, degenerate rates, option explosion, bot confusion) and human playtest for feel/decision quality/clarity. Tiny samples are directional only (the initial screen was 260 games, and the critique warns about single-bot bias). Compare each prototype against a **baseline** (current standard presets or a lab baseline deck) under identical seeds/formats; never tune balance while measuring whether the mechanic works.

**Scorecard metrics (compute per deck pair and per mechanic tag):**

| Metric | Definition | Why / direction | Current baseline (initial screen, tiny-n, bot) |
| --- | --- | --- | --- |
| Stalled-turn share after turn 4 | share of turns with no attack/no damage to opponent/no meaningful board change (define precisely in scorecard; align with `balance_metrics.gd`) | Primary anti-stall signal; target ≤20%, review >35% | 60.2% starter / 33.3% standard / 34.1% FFA |
| Turns without an attack | share of player-turns with zero attackers declared | Direct measure of passivity | 64.8% / 46.3% / 43.5% |
| Mean / median / p90 game turns | player-turns per game | Pacing; target 12–14 mean for standard; mirrors ≤16 | 17.53 mean all-1v1; mirrors 24.88; starter mirrors 27.38 |
| Deck-outs (empty deck) | share of games ending by deck-out | Slow/low-pressure symptom | 7.5% starter (0 standard) |
| Damage mix | combat vs non-combat (life loss) share of opponent life lost | Reach presence; 95/5 today means little inevitability | 95.4% combat / 4.6% life loss |
| Attacks / blocks / chump blocks per game | counts; chump = blocking a unit that would survive/trade unfavorably? define | Whether new combat verbs change blocking behavior | n/a (new) |
| Tokens created per game; peak board size; board clog (units > X at start of own turn) | telemetry | Token flood/stall driver | ~10.4 tokens/game; mean board ~3.2–3.8, peak 6–8 |
| Optional/modal prompts per turn; prompts declined automatically vs answered; decision kinds per turn | `decision_requested`/`decision_resolved` + `pay_cost`/`choose_mode` events | Decision density; prompt budget target ≤1.5/turn, review >3.0 (E-16) | 4,175 prompts in 200 starter games; mostly combat |
| Mechanic fire rate | count of triggers/statics active/fired per game per tag | Is the passive actually doing anything? Zero = dead mechanic or wrong deck | n/a (new telemetry) |
| Choice sensitivity | For chosen card/mechanic: win-rate delta when bot flips a decision (e.g., always pay vs never pay; always block vs never block) using the same seeds | Detects decisions that don't matter (autopilot) — cheap deterministic experiment | n/a (new) |
| Legal-action candidates / decision options | mean/peak candidates enumerated per action | Cost/scale guardrail; catch option explosion | n/a (new metric) |
| Win-rate spread across factions in lab gauntlet | not balance truth; flags runaway synergy | Detect mechanic that only one faction abuses | baseline from current screen |
| AI vs random / AI vs ablated-policy win rate | sanity that the bot understands the mechanic; if mechanic-aware and baseline bots differ hugely, scoring is brittle | Bot validity | n/a |
| Human playtest ratings | "Did this mechanic change how you played? Was it clear? Did the game stall? Was it fun? Would you build around it?" 1–5 + comments, 4–8 players, mirror + cross | The real question | n/a |

**Protocol per mechanic (Phase 2):**
1. **Unit/probe proof:** lab probe and deterministic tests prove the rule works, edge cases hold, PlayerView doesn't leak, replay is deterministic; scenario coverage gate passes for the lab bundle.
2. **Structural sim:** 20–40 seeds per pairing for lab deck vs baseline and lab vs lab (tiny but directional) on 2–3 bot policies (mechanic-aware, baseline, random-move sanity) → check for loops, rule errors, deck-outs, turn count, stalled share, prompt counts, mechanic fire rate, option counts.
3. **Ablation / sensitivity check:** flip the key decision policy (never/always pay optional cost, never/always block vs take, always attack vs hold) on the same seeds. If outcomes/pacing barely change, the mechanic is not creating meaningful decisions as designed — revise card text before scaling.
4. **Anti-stall comparison (if applicable):** run lab deck using the anti-stall lever against a "stall deck" baseline (current defensive/token shell) and against aggro/midrange lab decks; look at stalled share, turns-without-attack, game length, and whether the lever creates non-games (one side can't interact).
5. **Human micro-playtest (when sim signals are plausible):** 2–4 players, lab decks printed/UI-driven, 30–45 min, scripted questions; do not wait for full polish (use existing reset UI, or even simple board state view if needed; lab cards render through compiled rules text automatically).
6. **Decision:** keep / revise / kill per mechanic with reasons recorded in a scorecard/decision log; only "keep" mechanics go to Phase 3 selection and Phase 4 card authoring.

**Pass/fail heuristics (Proposed, designer-set final):** hard fails = rule errors/loops/nondeterminism/hidden-info leak; red flags = stalled share worse than baseline by >5pp, mean turns >18, prompt >3/turn, option candidates >20/decision, fire rate 0 in most games, ablation invariance, deck-out >5%, one faction's lab deck >65% or <35% in the lab gauntlet for reasons intrinsic to the mechanic. Soft signals feed the designer review rather than automatic rejection.

### 5.4 Work packages (detailed)

Effort scale: S ≤ 2 days, M 3–7 days, L 1–3 weeks (single dev with agent; includes tests/tooling; rough relative sizing, not commitments). "Designer decisions" lists the `D-EC*` items in §6.

#### Phase 0 — Foundation for iteration

**WP0.1 — Mechanic lab lane + experimental content profile.**
- *Objective:* isolated place to author/compile/lint/probe/sim prototype mechanics and lab decks without changing live content, hashes, or formats.
- *Scope/touchpoints:* lab generation/source dir + set.yaml + decks; `content_compile.py` generation support/lab outputs; `content_lint.py --profile lab`; `ContentDB` loader for lab generation (or reuse `load_dev_content` with generation arg); `tools/mechanic_lab.py` CLI; CI step that compiles/lints lab + verifies live outputs unchanged; docs (`docs/design-reset/mechanic-lab.md`).
- *Dependencies:* none.
- *Tests/acceptance:* lab content compiles; live `content_hash`/golden replay unchanged; lab lint allows experimental pool shapes but still rejects reserved/unknown vocabulary; live lint/compile unaffected; CI runs both.
- *Effort/risk:* S–M; low risk if separate generation; avoid touching live pipeline semantics.
- *Designer decisions:* D-EC11 (testbed strategy); whether lab content may use planned new vocabulary before promotion (yes, if registry `lab` status).

**WP0.2 — Mechanic scorecard + telemetry + generic decision logging.**
- *Objective:* deterministic JSON scorecard for sims (metrics in §5.3) and generic mechanic metadata/tag telemetry.
- *Scope/touchpoints:* `src/sim/mechanic_lab.gd` / extend `alpha_smoke.gd`; `balance_metrics.gd`/`telemetry_tracker.gd` additions (decision counts, chump blocks, option counts, mechanic_fired); `mechanics` field in source schema + compile into definitions; `launch_mechanics`/bot policy flags for ablation (e.g., always/never pay) behind test config; `tools/balance_*` report readers if needed.
- *Dependencies:* WP0.1.
- *Tests/acceptance:* scorecard deterministic on fixed seeds; metric definitions unit-tested; ablation flags change action selection deterministically; no live format changes.
- *Effort/risk:* S–M; low–medium (touches telemetry/bot hooks; keep additive).
- *Designer decisions:* target thresholds for metrics (defaults in §5.3 proposed); which playtest questions matter most.

**WP0.3 — Registry single-source cleanup + conformance harness.**
- *Objective:* make adding a primitive one registry entry + handler + surfaces with automated consistency checks; start generating enums/allow-lists/renderer/probe/AI metadata.
- *Scope/touchpoints:* `data/content/effect-vocabulary.json` (schema per entry, `ai_policy`, `params_schema`, `value_fields`, `target_kind`; maybe split tables into multiple files); `tools/vocabulary_registry.py` validation; `tools/gen_schema.py` (new) called from compile/CI to regenerate enum fragments in both schema families; `content_lint.py` derived allow-lists; `content_compile.py` renderer tables from registry or render tests; `scenario_probe_vocab.gd`/probes auto-lists; new `tests/unit/architecture/registry_conformance_test.gd`; update `docs/design-reset/vocabulary-registry.md`.
- *Dependencies:* none (parallel with 0.1/0.2). Land in slices rather than a big-bang rewrite; start with new/lab vocabulary and incrementally migrate existing tables.
- *Tests/acceptance:* existing drift test stays green (0 drift/0 quarantined); generated schema files match `--check`; adding a fake registry entry without handler/schema/probe fails a conformance test; existing content compiles identically.
- *Effort/risk:* M; risk of churn in a 162 KB registry + 32 KB schemas; mitigate by generator reading the registry and writing sorted deterministic sections, plus a migration script.
- *Designer decisions:* none technical (implementation choice); confirm no objection to splitting registry data files if needed.

#### Phase 1 — Primitives

**WP1.1 — Continuous-effect engine (P1) + first static effects (`grant_capability`, `grant_keyword`, `grant_ability`, `modify_cost`).**
- *Objective:* conditional static effects over stats/flags/keywords/abilities/costs via layered deterministic evaluation from all sources; Doctrine stat auras preserved via the same path.
- *Scope/touchpoints:* new `src/core/static_effects.gd`; rewrite `derived_state.gd` layers/collector; `content_runtime.gd` static ability normalization (per-effect conditions, static op validation); schema-v2/source `ability` & `effect` fields for static condition, new static ops; registry entries (static-effect kinds, params, cost weights, probes, AI policy); `content_compile.py` renderer (`grant_capability`, `grant_keyword`, `grant_ability`, `modify_cost` phrasing); `content_lint.py` static op allow-lists; `scenario_probe` static probes; AI static aura/capability valuation; `tests/unit/core/continuous_effects_test.gd`, boundary test.
- *Dependencies:* WP0.3 registry shapes; coordinate with `reset/combat-capabilities` flag definitions and `reset/doctrine-v2` doctrine runtime.
- *Tests/acceptance:* conditional stat aura activates/deactivates with board state; static `grant_capability` (Vanguard/Evasive) respected by legal actions, combat, AI (blocking/attacking) and removed when source leaves/condition false; static `grant_keyword` (Vigil/Breakthrough) works; static `grant_ability` bounded (one grant layer, max 4, no recursive grants); `modify_cost` hook deferred to WP1.4 or stubbed; Doctrine aura regression + legacy golden hash untouched; ordering tests (two auras, temporary vs static); determinism/replay.
- *Effort/risk:* L; medium–high (core recompute rewrite; layer ordering; condition timing; performance).
- *Designer decisions:* D-EC1/D-EC5; which static effect kinds are allowed in the first wave (B7 list); whether static/auras can grant printed keywords (recommend yes for a tiny whitelist).

**WP1.2 — Generic ability host + trigger bus (P2); fold in `reset/doctrine-v2` and Doctrine passives.**
- *Objective:* source-agnostic static/triggered/activated hosting; every triggerable event delivered to all providers; Doctrine/Leader/player sources; queue-time limits; multi-trigger; source validity; no flattening.
- *Scope/touchpoints:* new `src/core/ability_sources.gd` (providers: card zones battlefield/graveyard/operation_zone (+hand/exile/leader_zone if schema allows), doctrine, leader, player); rewrite `trigger_system.gd` collection to iterate providers; `event_context.gd` trigger queue to always consult providers (keep fast paths); `content_runtime.gd` Doctrine normalization (full abilities; remove first-only flattening; keep compat views) + card/leader/operation flattening cleanup; schema `source_zone` values and ability `source_kind`/`source_zone` rules; registry/events metadata; `limits_ledger.gd` (queue-time mark for per_turn triggers; synthetic source keys for doctrines/players; "first time" key semantics); `probes` (doctrine passive/triggered probes per `doctrine-exploration.md` §4.2; player-source probe; hand/exile probe optional); AI (doctrine trigger/static awareness; capability/probes); UI (doctrine passive display if needed); tests (`doctrine_v2_test.gd`, `ability_sources_test.gd`, recursion/loop tests, `unit_destroyed` global watcher test).
- *Dependencies:* WP0.3; WP1.1 for static part of Doctrine abilities; in-flight `reset/doctrine-v2`, `reset/combat-capabilities` branches (coordinate; if doctrine-v2 lands first with its own tests, fold into provider architecture in this WP).
- *Tests/acceptance:* all 10 redesigned Doctrine proposals feasible & probed (per `doctrine-exploration.md` §4.2) including `unit_destroyed` watcher; passive-only Doctrine never offers activation/never consumes allowance/never emits `doctrine_activated`; triggered passive fires once per turn under recursion (token_created/counter_added); APNAP + owner order preserved; source leaves → fizzle; player/Leader source trigger works; existing card triggers/operations/golden hash unchanged.
- *Effort/risk:* L; medium–high (trigger system core; re-entrancy; perf scanning).
- *Designer decisions:* approve passive/triggered Doctrine contract (from `doctrine-exploration.md`); D-EC1 scope (include hand/exile sources now or only interface? recommend interface + battlefield/graveyard/op-zone/doctrine/leader/player providers now, hand/exile when a mechanic needs it).

**WP1.3 — Data-defined counters, statuses, capability flags + hooks (P3).**
- *Objective:* move counter/status/flag definitions to rules library; generic add/remove/grant/revoke; stat contributions; caps/expiry/overflow/on-leave; cost usage; status hooks; launch parity.
- *Scope/touchpoints:* new `data/content/rules-library.json` (+ `src/core/rules_library.gd`); `derived_state.gd` (meta from library, multi-counter stat sums, generic cap/expiry hooks, status hook dispatch); `library_hooks/*` (debt/ward/status hooks as registered defs rather than hardcoded ids, keeping exact rules); `counter_ops.gd`, `effect_hook_ops.gd`, `effect_executor.gd` (`remove_status`, `grant_capability`/`remove_capability` if not covered by P1 temp effects); `cost_components.gd`/`cost_targets.gd` (counter scope/cost eligibility from defs; stat/spendable counter support); schema-v2/source enums (or open data refs validated by registry); registry/cost-model/lint/probe/AI/UI definitions (badges/tooltips from defs); boundary/conformance tests; probes.
- *Dependencies:* WP1.1 (status static hooks, stat counter contributions could be independent), WP1.2 (triggered status hooks), WP0.3.
- *Tests/acceptance:* launch counters/status behave identically (all `player_hooks_test`, `reset17b_tokens_counters_test` pass; golden parity); custom card counter with stat bonus; custom player counter with cap + overflow + expiry; data-defined status with static hook and triggered hook; grant/remove capability via effect + static + temporary duration; spend custom counter as cost; cleanup on zone leave; unknown ids rejected; serialization/replay.
- *Effort/risk:* M; medium (touches many files but mostly data plumbing; keep Debt/Ward exact semantics).
- *Designer decisions:* D-EC5/D-EC2; which (if any) new counter/status to print in the first iteration (recommend ≤1 status or counter); G-R4 one-sentence rule retained.

**WP1.4 — Dynamic values + cost modifier/alternate-cost pipeline (P4).**
- *Objective:* runtime value expressions for effect amounts/counts and X costs; `modify_cost` static effects; alternate play costs; legal-action/AI/UI integration.
- *Scope/touchpoints:* `expression_evaluator.gd` (arithmetic/aggregates, value evaluation, `x`/`cost.*` refs); schema `effect_value`/`effect_count`/`value_expression`; `effect_executor.gd`/`ast_nodes.gd` value resolution at execution; new `src/core/cost_calculator.gd`; `cost_manager.gd`/`cost_targets.gd` (cost variants, X range, alternate components already supported); `card_play_actions.gd`/`legal_actions.gd` (variant enumeration/pruning, payload variant id/X), `engine.gd` payment validation; `content_runtime.gd`; schema card `cost_variants`/alternate; registry (value ops, cost modifier kinds, weights, probes, AI); `content_compile.py` renderer ("X", "for each", "costs 1 less", "instead of paying…"); `content_lint.py`; AI (value estimation, cost variant scoring, X choice); UI (`action_view`/payment summary, decision modal for pay_cost variants); probes/tests (`dynamic_values_test.gd`, `cost_pipeline_test.gd`, conformance).
- *Dependencies:* WP1.1 (`modify_cost` static records), WP0.3.
- *Tests/acceptance:* "damage equal to power"; "draw for each friendly unit"; "for each 2 Debt…" if supported; X activated cost bounded/enumerated deterministically; discount applies per pool/floor and not below floor; opponent-only surcharge scoped to opponent; alternate Exert play cost legal/illegal correctly and payment atomic; unplayable variants excluded; existing fixed costs pay identically; golden hash unchanged; replay deterministic.
- *Effort/risk:* L; high-ish (touches payment/legal/AI/UI; option explosion risk) — mitigate with caps/pruning and tests.
- *Designer decisions:* D-EC7 (cost modifiers/X now vs hooks only); whether alternate play costs print in first iteration; X range max (propose 0–5 in live content, larger in lab).

**WP1.5 — Scoped decision substrate extension (P5, minimal set).**
- *Objective:* enable opponent chooser, public reveal, and demand/offer (pay-or-suffer) — the subset the curated launch pack needs. Defer hidden-zone search/peek/distribute unless Phase 3 selects them.
- *Scope/touchpoints:* `decision_manager.gd` (`reveal_choose`? `demand_offer`; chooser seat support; legal responses; auto-resolve rules); `ast_nodes.gd`/`ast_nodes_support.gd` (chooser seat in target/choose decisions; `demand` node or effect op; `reveal` effect op via ZoneMover + `card_revealed`); `effect_executor.gd`/`effect_targeting.gd` (new ops if any); `selector_resolver.gd` (`chooser` honored); `player_view.gd` (projection for new kinds, hand/revealed handling); `action_view.gd`/`decision_modal.gd`/controller (UI for reveal/demand/opponent choice); AI `launch_decisions.gd`/`launch_mechanics.gd` (pay-vs-suffer math, reveal choices, opponent target choice); `content_compile.py` renderer; schema enums; registry/lint/probes; leak tests.
- *Dependencies:* WP0.3; `pay_cost` non-active-seat precedent exists.
- *Tests/acceptance:* opponent selects which unit to sacrifice (owner not prompted; public log correct; simultaneous/trigger ordering defined); demand pay/decline with unpayable auto-decline, payment for target seat, AI declines when correct, outcome events; public reveal top card (identity visible to all, hand/deck not leaked elsewhere); stale/wrong-seat rejection; hidden-info tests per kind; probes.
- *Effort/risk:* M–L; high (hidden info, UI, AI). If Phase 3 excludes opponent-pay mechanics from launch, shrink this WP to chooser routing only and defer reveal/demand to expansion.
- *Designer decisions:* D-EC8 (opponent decisions & hidden-zone timing).

**WP1.6 — Effect-op consolidation + legacy archive policy (can run late Phase 1 / early Phase 2).**
- *Objective:* reduce one-off ops; stop legacy vocabulary confusing new design; keep archive fixtures.
- *Scope/touchpoints:* add generic `move_card` op (or document existing composition); deprecate/archive legacy ops from reset/lab vocab; registry statuses; schema cleanups; lint; docs; `docs/rules-traceability.md` / `DECISIONS.md` update as needed.
- *Dependencies:* WP0.3, WP1.1–1.4 (avoid churn while primitives land); designer decisions on vocabulary freeze.
- *Tests/acceptance:* legacy archive fixture tests still pass; live content unchanged; drift report shows legacy entries explicitly archived; new vocab cannot use legacy ops in reset/lab.
- *Effort/risk:* S–M; low–medium.
- *Designer decisions:* D-EC12 (legacy cleanup / vocabulary change approval under G-R2).

#### Phase 2 — Mechanic testbed prototypes and evidence

**WP2.1 — Lab prototypes for the launch pack.**
- *Objective:* for each selected mechanic in §3.2 (B1–B8 subset after designer input), author 2–4 lab cards/entries (plus a Doctrine or Leader where relevant), lab probes, bot scoring fallback, and 1–2 lab decks. Not balanced final cards — proof of fun/decisions/edge cases.
- *Scope/touchpoints:* lab source generation (`cards/*.yaml`, `leaders/`, `doctrines/`, `keywords/` only for candidate printed keywords, `tokens/`, `decks/`), lab probes, AI scoring hooks, `mechanics` tags, scorecard configs.
- *Dependencies:* corresponding primitive WP; WP0.1/WP0.2.
- *Tests/acceptance:* lab bundle compiles + lints + all lab abilities probed; deterministic replay; each mechanic documented with rule text, decisions it creates, edges; scorecard JSON produced for baseline/lab pairs.
- *Effort/risk:* M (content+probes+AI); risk of bot under-valuing new mechanics → use mechanic-aware policy + ablation.
- *Designer decisions:* which mechanics to prototype first if time-boxed (recommend B1 conditional/triggered passives + B4a/b combat verbs + B2 modal/optional + B3 Operations first because they hit the designer's stated priorities).

**WP2.2 — Structural sims, ablation, and human micro-playtest.**
- *Objective:* produce evidence on decision value, stall, turns, prompt load, option counts, fire rates, and human clarity/fun for each mechanic.
- *Scope/touchpoints:* `tools/mechanic_lab.py`/`src/sim/mechanic_lab.gd`; scorecard summaries; human playtest script/questions; decision log (`docs/design-reset/mechanic-evidence.md` or similar, new doc if desired).
- *Dependencies:* WP2.1, WP0.2.
- *Tests/acceptance:* scorecard metrics; red-flag list reviewed; per-mechanic keep/revise/kill recommendation with data citations and caveats (tiny-n, bot bias).
- *Effort/risk:* S–M; low risk.
- *Designer decisions:* review evidence; thresholds for keep/kill; whether human playtest happens before or alongside sims.

#### Phase 3 — Designer selection gate

**WP3.1 — Cohesive mechanic collection selection workshop.**
- *Objective:* turn the candidate library + evidence into the approved mechanic collection for the next card pool; decide keyword slate, anti-stall policy, what stays deferred.
- *Outputs:* accepted decisions (in `DECISIONS.md` / a short selection record): which primitives/mechanics are in the next iteration, which keywords are printed/sunset (reopen D-01 scope explicitly), content density guardrails, format flags, expansion priority order.
- *Dependencies:* WP2.2.
- *Effort:* S (meeting + doc); gate before Phase 4.
- *Designer decisions:* D-EC1..D-EC12 formalized.

#### Phase 4 — Card pool redesign from the selected mechanics

*(Not an engine WP, listed for completeness; owning plan would be a content roadmap.)*
- Author faction archetypes using only selected mechanics; reuse templates/keywords/token profiles; content lint caps (complexity, keyword density, optional/modal density, status/counter limits); AI/probes for everything; iterative compile → lab/live playtest → balance. Engine work in this phase is bug fixes and small gaps discovered by real cards — resist adding new primitives without returning to the gate.

#### Phase 5 — Expansion modules (each gated individually)

- **M1 Replacement/prevention minimal framework + first cards** (C1): one event window (destroy unit / damage to unit), provider order rules, loop guard, probe/tests, AI, UI logs; only if designer selects it.
- **M2 Attachment-lite → physical attachments** (C2): start with permanent grant + modifiers (already enabled by P1/P4); physical attachments only if a faction needs recurring equip-like value; new relation + UI + cleanup.
- **M3 Demand/Offer full + Edicts module** (C6/C15): extend WP1.5; Start-step Edict hook; issue/repeal actions; player-attached Edict list; events; UI; per lexicon §3.13 reserved spec; explicit D-11 reopening.
- **M4 Hidden-zone reveal/look/search** (C5): public reveal → private look/reorder → search; per-seat projection; AI without peeking; UI; shuffle.
- **M5 Temporary resources / cost-modifier cards / alternate-cost cards** (C3/C4): economy experiments after base costs stable.
- **M6 Combat depth** (C10): deathtouch first if anti-stall data warrants; then maybe first strike; extra combat unlikely.
- Each module: registry PR, schema, engine, probes/tests, AI/UI, cost model, docs, designer approval, lab evidence first.

### 5.5 Relationship to live playtest, balance, and visual/test-loop work

- **Live playtest is not blocked or changed by Phases 0–2.** The current 65-card reset alpha, decks, formats, and golden hashes stay live; lab work compiles to a separate bundle; any in-flight Doctrine/combat merges should keep live content/format compatibility (keyword/flag additions are content-neutral until cards use them; if new flags are printed on live cards, that's a content change requiring the normal balance/playtest loop).
- **Feedback loop:** live playtest findings (stall feel, clarity, faction feel) feed the Phase 3 selection directly, alongside lab scorecard evidence. The critique's experiment slate (E1–E9) remains valid for the current pool; the lab lane complements it rather than replacing it.
- **Visual / presentation spikes** (`docs/visual-spikes/00-VISUAL_ROADMAP.md` and reset UI work) should be kept informed of mechanic direction only at the level of **decision UI needs**: more modal/optional/opponent/reveal decisions mean the decision modal/card text renderer/board counters must scale; no UI layouts for deferred mechanics (attachments, hidden search) are needed yet. Card text rendering (executable rules text) is already shared between compile, UI, and lint, so new static effects/cost modifiers must extend the renderer in Phase 1 so lab cards are legible in existing UI.
- **Observability:** scorecard/telemetry additions in WP0.2 benefit both lab and live (balance reports); keep telemetry naming canonical and documented.
- **Test loop / CI:** each WP adds deterministic headless tests, probes (lab/live separated), boundary tests, and registry conformance; CI remains the quality gate (`python tools/ci.py`); no lowering of existing gates. The registry drift test remains at 0 drift/0 quarantined; lab vocabulary gets a separate report section.

### 5.6 Phase gate checklist (what "done" looks like)

- **Gate 0→1:** lab lane exists and isolates experiments; scorecard deterministic; registry additions require full metadata and fail conformance if incomplete.
- **Gate 1→2:** P1–P4 land with tests/probes/AI parity; P5 scoped; live content/hashes unchanged; legacy archive still passes.
- **Gate 2→3:** each mechanic in the curated set has lab prototypes, probes, scorecard evidence, ablation results, and human notes; red flags resolved or documented; no open hidden-info leaks.
- **Gate 3→4:** designer-approved mechanic collection, keyword slate decision, anti-stall policy, density guardrails, and explicit deferred list recorded in `DECISIONS.md`/selection record; registry `launch` statuses updated only for approved vocabulary.
- **Gate 4→5:** new pool passes compile/lint/AI/probes/tests/playtest loop; expansion modules start only from a designer-approved brief reusing Phase 1 hooks.

---

## 6. Designer decision brief

**Reply format:** "Accept D-EC1..D-EC13 defaults" or list exceptions (e.g., "D-EC3: exclude X; D-EC4: keep keywords A,B,C; D-EC5: defer attachments entirely"). Everything in this table is **Proposed / Unresolved** until the designer decides; none of it is Established. Defaults are chosen to maximize mechanic leverage while protecting the live playtest and avoiding overbuilding.

| ID | Decision question | Why it matters | Recommended default (Proposed) | Alternatives / notes |
| --- | --- | --- | --- | --- |
| **D-EC1** | **How broad should engine work be now?** Build the four cross-cutting primitives (continuous effects, generic ability host/trigger bus, data-defined counters/statuses/flags, dynamic values + cost hooks) before card redesign, or fix only what current cards need? | Primitives are the difference between "each new mechanic = 2 weeks of engine surgery" and "content authoring"; the designer asked for a robust engine first. Overbuilding risks a framework with no fun cards. | **Build P1–P4 now (Phase 1), time-boxed, each proven by one lab mechanic.** Defer replacement/attachments/new zones/stack/copy. | Option B: content-first on current vocabulary only (fastest to cards, but blocks "all sorts of mechanics"); Option C: build P1–P4 + replacement + attachments + hidden-zone now (too much before evidence; not recommended). |
| **D-EC2** | **Which mechanics are in the next iteration's cohesive collection?** | Defines what Phase 2 prototypes and Phase 4 card pool are built from. | **Accept the §3.2 curated launch pack:** B1 conditional/triggered passives; B2 modal + optional/alternative costs; B3 Operations expansion (6–10); B4a/b/c/d/e anti-stall combat package (Evasive, Vanguard, "isn't blocked" payoff, token profile variants, reach finishers); B5 counter/status payoffs + ≤1 new data-defined status/counter; B6 Exert payoffs + reclaim-from-processing; B7 first static effects; B8 small non-keyword template library. | Add/remove items explicitly. Wishlist items outside the pack are Phase 5 (or never). |
| **D-EC3** | **Which anti-stall levers are allowed, and is any rule-level change authorized?** | Stall is the designer's stated pain; different levers have very different risk (evasion races, feel-bad forced blocks, token identity). | **Ship costed Evasive/Vanguard/attack payoffs/token variants/reach as mechanics (limited density); test `tokens_enter_committed` and `damage_persists` only as lab/format flags**, not defaults. No global escalation rule yet. | Options: (a) default `tokens_enter_committed` in the next live format (blunt; needs token buffs; designer call); (b) add a global anti-pass escalation rule (strong but artificial); (c) no rule-level levers, content only. See §3.3 for evidence/trade-offs. |
| **D-EC4** | **Keyword slate policy for redesigned cards.** The 13 launch keywords were shaped for the old 65-card pool and D-01/G-R2 freeze them for live alpha. For the next iteration, do we keep all 13, prune/replace, and how many printed keywords? | Keywords are the most visible mechanic surface; binding the pool to the old 13 may block the new collection; replacing all at once is churn and breaks current decks/telemetry comparison. | **Treat the 13 as a starting palette, not fixed:** keep those that fit selected mechanics (likely Muster/Assess/Warrant/Command/Vigil/Breakthrough/Mobilize/Assemble/Refit/Collect/Buyout/Extort/Fallback subset), and allow a **small number (2–4) of new printed verbs** from Phase 3 (e.g., `Evasive`, `Vanguard`); everything else is plain-text/system. Explicitly approve this as a D-01/G-R2 scope update for the next content iteration, not a live-alpha change. | Options: keep exactly 13 and no new keywords (limit design); replace keywords wholesale with a new set (clean slate, loses telemetry comparability/learning); no printed keywords at all (plain text only; more verbose cards but max flexibility). |
| **D-EC5** | **Replacement/prevention, attachments, and rule-modifiers now or later?** | These are the largest engine-cost items and G-R6 reserves them; the curated pack doesn't need them. | **Later (post-alpha modules).** Build seams only. For upgrades, try **attachment-lite** (persistent grant+modifier on the target, no physical attached card) before real attachments. For "instead" effects, keep closed hooks only. No rule-modifier cards in the next iteration. | If designer wants "Rig/Augment" equipment fantasy soon, add a small attachment-lite prototype to Phase 2 and a physical-attachment module (M2) after. |
| **D-EC6** | **How much hidden-zone / opponent-decision interaction in the next iteration?** | Opponent pay-or-bleed ("Demand") and reveals add the most interaction/surprise but cost the most in leaks/AI/UI. | **Next iteration: public reveal (simple, public info) and opponent *target* choice (chooser=opponent) only if selected mechanics need them; delay pay-or-bleed/demand/Edicts and private peek/search/reorder to expansion modules.** Revisit after the next playtest if interaction still feels low. | Option: include a single `demand_offer` card prototype in Phase 2 (needs WP1.5) to evaluate feel early; option: none until expansion. |
| **D-EC7** | **Cost modifiers, alternate costs, X/dynamic values, temporary resources?** | Dynamic values/X unlock many card texts; cost modifiers/temp resources risk economy guardrails (G-R1/D-14) and legal-action explosion. | **Build dynamic values (for-each/equal-to/X) + cost-modifier hooks (`modify_cost`) as engine primitives; print at most a couple of simple cost-modifier/alternate-cost cards in the next iteration; no temporary resources / X-as-standard yet (X allowed bounded 0–5 in lab, decide for live in Phase 3).** | Option: no cost-modifier cards yet (hooks only); option: temp resources as a small Underworld/Commerce module later. |
| **D-EC8** | **New counters/statuses beyond the existing five + pinned?** | Once P3 lands, adding concepts is easy; risk is status/counter soup and UI/readability. | **At most one new data-defined status or counter in the next iteration** (e.g., `Marked` or `Charge`), used across ≥1 faction and proven in lab; keep G-R4 one-sentence public tracker rule; reserved status names stay reserved until used. | Option: zero new counters/statuses (focus on existing debt/ward/command/leverage/+1/+1 + pinned); option: allow 2 if each has a clear faction owner. |
| **D-EC9** | **New zones, MDFC/copy/transform, positions, alternate win conditions?** | High engine/view/replay cost; G-R1/G-R6 no-launch; none needed for the curated pack. | **None. Keep 8 zones; no MDFC/copy/transform/positions/alt-win.** If a future module genuinely needs a new zone, it must replace something of comparable weight (G-R2) and be a standalone designer-approved milestone. | Only override if a faction identity depends on it. |
| **D-EC10** | **Timing model: keep no-stack/auto-Operations, or open reaction windows?** | Defines the game's core interaction feel and engine/AI/UI cost. | **Keep P-05/P-02 (no stack/priority; Operations + trigger prompts are the reactive layer).** Invest in Operations content (B3) and pre-damage/trigger windows as needed; do not build instant-speed or stack. | Reopen only if B3 Operations expansion fails to fix the surprise deficit in playtest. |
| **D-EC11** | **Testbed strategy and how much lab content to build.** | Determines cost of Phase 2 and confidence before mass card authoring. | **Separate lab generation/bundle (Option 1 in §5.2), `mechanics` tags, deterministic scorecard + ablation + small human micro-playtests; 2–4 prototype cards per mechanic + 1 lab deck per faction per mechanic cluster, not full sets.** Prototypes never enter live `gen-01` until selected. | Option: lighter testbed using synthetic runtime fixtures only (fast, less realistic decks); option: heavier full experimental set (slower, closer to production). |
| **D-EC12** | **Vocabulary governance and legacy archive.** | G-R2 freezes launch vocabulary for live alpha; the next iteration needs an explicit path to add/retire vocabulary; legacy entries add maintenance noise. | **New vocabulary enters the registry as `lab` first, promoted to `launch` only at Phase 3/4 with designer approval; legacy ops/events not used by the live pool move to archive status/fixtures after the next vocabulary cut, not before; live alpha vocabulary stays frozen until then.** | Option: keep legacy entries as-is forever (safe, noisier); option: archive immediately after Phase 3 approval. |
| **D-EC13** | **Density/quality guardrails for the redesigned pool (numbers).** | Prevent power/word-soup creep and autopilot relapse once mechanics are easy to print. | **Proposals:** ≤2 keywords per card; ≤~25–30% of Units carry a combat-verb keyword; ≥40–50% of cards have a real optional/modal/conditional choice; Operations 6–10 (1–2/faction); ≤1 new status/counter; prompt budget ≤~1.5/turn target (review >3); each faction has ≥1 answer/interaction card; Doctrines have ≤1 activated ability and ≥1 passive/triggered ability (per `doctrine-exploration.md`). Exact numbers tunable in Phase 3. | Designer sets final caps; defaults are starting guardrails for Phase 2/4 lint and review. |

### 6.1 "Accept defaults" bundle (for quick reply)

Accepting all defaults means:

- **D-EC1:** Build P1–P4 primitives now (continuous effects, generic ability host/trigger bus, data-defined counters/statuses/flags, dynamic values + cost hooks), each proven in the lab; defer replacement, attachments, new zones, copy/transform, stack.
- **D-EC2:** Next-iteration curated pack = conditional/triggered passives, modal/optional costs, Operations expansion, anti-stall combat package (Evasive/Vanguard/isn't-blocked payoff/token variants/reach), counter payoffs (+≤1 new status/counter), Exert/reclaim templates, first static effects, small template library.
- **D-EC3:** Costed combat mechanics limited density; token-committed and persistent-damage are lab/format flags only; no escalation rule.
- **D-EC4:** 13 keywords are a palette, not fixed; prune to fit and allow 2–4 new printed verbs at Phase 3; everything else plain text/system; next-iteration change explicitly approved under D-01/G-R2 scope.
- **D-EC5:** Replacement/prevention/attachments/rule-modifier cards deferred; attachment-lite first for upgrades.
- **D-EC6:** Next iteration gets public reveal + opponent target choice only if needed; demand/offer/Edicts and private look/search deferred.
- **D-EC7:** Dynamic values + cost-modifier hooks built; few printed cost-modifier/alternate-cost cards; bounded X; no temp resources yet.
- **D-EC8:** At most one new data-defined status or counter.
- **D-EC9:** No new zones, MDFC/copy/transform/positions/alternate win conditions.
- **D-EC10:** No stack/priority/instant-speed; Operations + trigger prompts.
- **D-EC11:** Separate lab lane + scorecard + ablation + small human micro-playtests; prototype cards not full sets.
- **D-EC12:** `lab` registry status first, `launch` only after Phase 3 approval; legacy archived after the next vocabulary cut; live alpha vocabulary stays frozen meanwhile.
- **D-EC13:** Proposed density guardrails (tunable in Phase 3).

### 6.2 What the designer gets at the next gate (Phase 3)

A one-page selection sheet: each candidate mechanic with lab evidence (decision sensitivity, stall/turn/prompt/fire-rate metrics, human notes, effort/risk), the keyword slate proposal, the anti-stall policy recommendation, the explicit deferred list, and the Phase 4 card-pool outline (faction × mechanic matrix). The designer then accepts/adjusts/cuts each item; only accepted items become `launch` vocabulary and card-pool requirements.

---

## Appendix A — Registry snapshot (main `403760d`, registry v0.10.0)

| Table | Counts / notes |
| --- | --- |
| `ops` | 34 total: 16 launch (`create_token, modify_stats, deal_damage, lose_life, gain_life, draw_cards, destroy_permanent, sacrifice, return_to_hand, exile, move_from_processing, add_counter, remove_counter, move_counter, add_status, breakthrough`; 15 `EffectExecutor` + 1 static marker); 4 reserved (`remove_status, grant_keyword, look_top_select, issue_edict`); rest legacy (e.g., `add_debt, pin_unit, gain_shield, deal_damage_to_player, discard_random, spend_resource, extra_activation, extra_processing, gain_resource_capacity, recover_unit, reclaim_processed, blink, exile_on_death, return_from_exile`) |
| `ast_nodes` | 6: 5 implemented (`if, may, choose_one, for_each, choose`); `schedule` reserved |
| `events` | 105 total: 55 launch / 46 legacy / 4 reserved; of the 55 launch, **46 triggerable** and 9 non-triggerable log/telemetry events (`card_revealed, deck_shuffled, debt_overflow, leverage_overflow, operation_resolved, player_eliminated, game_ended, decision_requested, decision_resolved`) |
| `selector_filters` | 20: 19 launch implemented; `cost_lte` reserved. Combat branch adds `can_block`, `can_attack` |
| `expression_operators` | 16 (`all, any, not, eq, neq, lt, lte, gt, gte, count, ref, card_kind, event_field, has_status, has_counter, is_token`) |
| `cost_components` | 8 launch implemented (`resources, commit, sacrifice, discard, exile, lose_life, spend_counter, remove_counter`); no modifiers |
| `decision_kinds` | 14: 6 launch implemented (`choose_cards, choose_mode, choose_targets, confirm, pay_cost, order_items`); 4 reserved (`distribute, demand_offer, hidden_zone_search, schedule`); 4 legacy (`combat, trigger_order, operation_trigger, ability_trigger`) |
| `statuses` | 9: `pinned` launch; 8 reserved (`suppression, entrenched, marked, strained, crewed, exposed, bounty, lien`) |
| `counters.player` | 6: `debt` (cap 3, S7), `ward` (uncapped, S6 expiry), `command` (cap 5), `leverage` (cap 6); `shield` legacy; `mandate` reserved |
| `counters.card` | 4: `+1/+1` launch; `build, charge, drill` reserved |
| `capability_flags` | 2 on main (`cannot_block, must_attack`); 4 in `reset/combat-capabilities` (+ `cannot_be_blocked, must_be_blocked`) |
| `tokens` | 4: `citizen_token`, `conscript_token` launch; 2 legacy |
| `keywords` | 56: 13 launch, 15 legacy, 28 reserved names (incl. `rig`, `survey`, `case`, `appraise`, `surcharge`, `operate`, `financed`, `demand`, `offer`, `garnish`, `coerce`, `volley`, `drill`, `suppression`, etc.) |
| `ability_kinds` | 4: `static, triggered, activated` launch; `replacement` reserved |
| `durations` | 3: `until_end_of_turn, while_source_on_battlefield, permanent` |
| `timings` | 3: `development, combat, any` |
| `zones` | 8: `deck, hand, battlefield, processing_zone, operation_zone, graveyard, exile, leader_zone` |
| `selector_relations` | 12 launch (`self, friendly, opposing, any, owner, event_subject, target_player, defending_player, attacking_player, active_player, target_opponent, each_opponent`) |
| Registry totals | 363 entries: 187 launch / 114 legacy / 62 reserved; drift 0 / quarantined 0; `tools/content_lint.py` ~59 diagnostic codes; `tests/unit` 106 test files |

## Appendix B — Touchpoint checklist for adding a mechanic (use in every PR)

**Registry / rules library first:**
- [ ] Entry in `data/content/effect-vocabulary.json` (or `rules-library.json`): id, status (`lab`/`launch`), description, params schema, handler + handler status, target kind/value fields, cost weight key, probe id, AI policy/weight, text template.
- [ ] If the mechanic changes state concepts: counter/status/flag/static-kind/cost-modifier definition with scope/caps/expiry/overflow/on-leave/hook metadata.

**Schema / compiler / lint:**
- [ ] Schema v2 `common.schema.json` (+ card/leader/doctrine/keyword/token as needed) and `source/*.schema.json` (or generated enum/snippet from registry).
- [ ] `tools/content_compile.py`: normalize/order/render rules text; keyword/template expansion if applicable.
- [ ] `tools/content_lint.py`: allow-lists/derived from registry; cap/validation; text↔code alignment.
- [ ] `data/sim/card-cost-model.json`: weight keys; `tools/card_cost.py` handles it.

**Engine (`src/core/`, headless):**
- [ ] Handler(s): effect op in `effect_executor.gd` (+ `effect_targeting.gd` kinds), static effect in `static_effects.gd` + `derived_state.gd`, trigger source in `ability_sources.gd`/`trigger_system.gd`, cost modifier in `cost_calculator.gd`/`cost_manager.gd`, value op in `expression_evaluator.gd`, decision kind in `decision_manager.gd` + `ast_nodes.gd`.
- [ ] Events emitted through `EventContext.emit`/emitters with canonical payload; triggers queued through the bus.
- [ ] Serialization/deserialization/clone handled for any new state (or stored in existing canonical maps); deterministic ordering.
- [ ] `LimitsLedger` semantics if usage-limited (queue-time vs deferred marking).

**View / AI / UI:**
- [ ] `PlayerView` projection + hidden-info tests (especially decisions, hidden zones, opponent choices).
- [ ] AI scoring/defaults in `src/ai/` (deterministic; available in legal actions); ablation policy if relevant.
- [ ] UI presentation/summary/modals (`src/ui/action_view.gd`, `decision_modal.gd`, `choice_modals.gd`, `card_presentation.gd`, `combat_ui.gd`, counters/badges) if new decision kind/state/status.

**Coverage / docs:**
- [ ] Probes: `src/sim/scenario_probe_vocab.gd` fields, `launch_*_probes.gd`/`lab_probes.gd`, trigger probe contexts, `scenario_probe.gd`; registry `probe` id.
- [ ] Tests: unit rules tests, edge-case register (`CANONICAL_LEXICON.md` §8 style), deterministic golden/replay where rule semantics change, architecture boundary test for new core modules, conformance test.
- [ ] Telemetry/balance metrics attribution (`mechanics` tag, fire counts).
- [ ] Docs: `GAME_RULES.md`, `docs/rules-traceability.md`, `docs/design-reset/vocabulary-registry.md`, `DECISIONS.md` if a decision changes; registry version bump where required.
- [ ] `python tools/ci.py` full gate green; no lowered thresholds.

## Appendix C — Files inspected (primary references)

- **Rules/decisions/design:** `AGENTS.md`, `DECISIONS.md` (§4 accepted D-01..D-16, G-R1..G-R6), `GAME_RULES.md` (v0.2), `docs/design-reset/GAME_RULES_RESET_DELTA.md`, `docs/design-reset/CANONICAL_LEXICON.md` (§1–§8 including reserved expansion menu and edge-case register), `docs/design-reset/grounding-review.md`.
- **Prior spikes:** `docs/design-reset/core-mechanics-spike.md` (§1, §2.15–2.16, §3.1, §4), `docs/design-reset/core-mechanics-critique.md` (§0, §1–§3, §6, §7), `docs/design-reset/doctrine-exploration.md` (§1–§6), `docs/design-reset/reset-alpha-pool.md`, `docs/design-reset/reset-alpha-initial-screen.md`, `docs/design-reset/vocabulary-registry.md`, `docs/design-reset/RESET-14-costs-limits.md`, `RESET-16-keyword-templates.md`, `RESET-17A-player-hooks.md`, `RESET-17B-tokens-counters.md`, `RESET-17C-combat-extension.md`, `RESET-18-ai-probes.md`.
- **Engine (`src/core/`):** `engine.gd`, `state/game_state.gd`, `state/player_view.gd`, `turn_flow.gd`, `zone_mover.gd`, `derived_state.gd`, `stat_effects.gd`, `trigger_system.gd`, `event_context.gd`, `event_emitters*.gd`, `effect_executor.gd`, `effect_targeting.gd`, `ast_nodes.gd`, `ast_nodes_support.gd`, `decision_manager.gd`, `resolution_frame.gd`, `cost_manager.gd`, `cost_components.gd`, `cost_targets.gd`, `limits_ledger.gd`, `counter_ops.gd`, `library_hooks/*.gd` (`player_counters, debt_hook, ward_hook, status_hooks, life_hook, effect_hook_ops`), `selector_resolver.gd`, `selector_predicates.gd`, `expression_evaluator.gd`, `combat_actions.gd`, `combat_modifiers.gd`, `token_helper.gd`, `checkpoint.gd`, `exile_helper.gd`, `processed_effects.gd`, `elimination.gd`, `content_runtime.gd`, `legal_actions.gd`, `card_play_actions.gd`, `deck_validation.gd`, `match_config.gd`, `rng.gd`, `zone_rules.gd`.
- **Content/AI/UI/sim:** `data/content/effect-vocabulary.json`, `data/sim/card-cost-model.json`, `data/schemas/schema-v2/*.json`, `data/schemas/source/*.json`, `data/generations/gen-01/source/**` (set, keywords, tokens, sample cards/doctrines), `data/formats/*.json`, `data/decks/*.json`, `src/content/content_db.gd`, `match_setup.gd`, `src/ai/*.gd`, `src/ui/*.gd` (decision modal/action view/combat UI/counter badges/presentation), `src/sim/*.gd` (`alpha_smoke.gd`, `launch_*_probes.gd`, `keyword_probes.gd`, `combat_extension_probes.gd`, `decision_probes.gd`, `reset_hook_probes.gd`, `scenario_probe*.gd`, `balance_metrics.gd`, `telemetry_tracker.gd`).
- **Tools/tests:** `tools/content_compile.py`, `tools/content_lint.py`, `tools/vocabulary_registry.py`, `tools/validate_content.py`, `tools/card_cost.py`, `tools/ci.py`, `tools/tests/test_vocabulary_drift.py`, `tests/unit/core/*` (106 test files incl. `alpha_dev_fixture.gd`, `cost_manager_test.gd`, `combat_extension_test.gd`, `decision_protocol_test.gd`, `keyword_templates_test.gd`, `player_hooks_test.gd`, `reset17b_tokens_counters_test.gd`), `tests/unit/architecture/*`.
- **In-flight (read-only):** `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_combat_v2` diff (24 files, +565/−52, branch `reset/combat-capabilities`, registry 0.11.0), `C:\Users\Andrew\AppData\Local\Temp\opencode\ic_doctrine_v2` (branch `reset/doctrine-v2`, clean at inspection).

---

*End of report. No existing repository files were modified; no commits or pushes were made.*

