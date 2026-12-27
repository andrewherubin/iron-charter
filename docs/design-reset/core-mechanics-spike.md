# Core Mechanics Spike — Capability-First Engine Vocabulary

Status: **Proposed design spike (report only; no code or content changed)**
Repository revision examined: `84c1c0a` (2026-12-27)
Classification note: this report uses **Established**, **Proposed**, **Unresolved**, and **Implementation choice** as defined in `DECISIONS.md`. Anything not explicitly marked Established (e.g., P-01..P-10, E-01..E-27) is a proposal or an open question. Existing 56-card Gen-1 content is treated as **legacy reference only**; it is not a constraint on the new mechanic space.

Scope: define what core mechanics, state primitives, and action/effect vocabulary the engine should support so a fresh Gen-1 card set can be designed capability-first. It covers the engine and content vocabulary, not the faction/card redesign itself. Sibling design-reset reports may cover content, balance, or UX.

---

## 0. Executive summary

1. **The current engine is a solid validated-action prototype with a narrow, content-shaped effect system.** It models zones, processing, colored + generic costs, combat, APNAP triggers, continuous stats, and a set of Gen-1 statuses well, with strong determinism/replay and hidden-information hygiene. Its biggest weakness is that the *data model* is flat and single-purpose: effects are a flat sequence of ad-hoc ops with positional targets, static/continuous effects are limited to `modify_stats`, and triggers/conditions are hard-coded enums and string switch statements.
2. **Five uniform primitives unlock most of the design space** (Section 3.1):
   - a **Selector** object (replaces target-scope enum + positional target arrays),
   - a **composable effect AST** (`if`, `may`, `choose_one`, `for_each`, `choose`, `schedule`) plus a closed **expression/condition** grammar,
   - a **resumable resolution frame + generic pending-decision protocol** (enables modal, optional, chosen-discard, search, opponent choices, trigger costs),
   - a **unified zone mover + derived-state recomputation + generic counters/statuses** (one place for movement cleanup, triggers, and continuous effects),
   - a **cost-component list + generalized usage limits** (non-resource costs, optional triggered costs, per-turn/per-game limits).
3. **Keep the accepted Gen-1 timing model** (P-05: no stack, no general priority, APNAP trigger order, declared out-of-turn windows). Structure the engine around *named windows/checkpoints* so reaction windows or a future stack can be added later without rewriting the effect vocabulary. Do not build a stack now.
4. **Keywords should be generation-scoped, parameterized ability templates compiled through the same pipeline as hand-authored abilities.** They must not be faction-exclusive engine mechanics; faction identity comes from which templates and payoffs a faction's cards use. (Section 2.15)
5. **Recommended Gen-1 build subset** (Section 4.3): Selector + multi-target, composition nodes (`if/may/choose_one/for_each`), expression/condition AST, generic pending decisions with resumable frames, generic cost components, expanded trigger events + event filters, generic counters/statuses, unified zone movement, delayed `schedule`, derived static/continuous modifiers (stats + capability flags + ability grants), and a vocabulary registry that drives schema, validation, cost weights, probe coverage, and engine dispatch. Defer: stack/priority passes, full replacement framework, attachments, control change, copy/transform, alternative costs, multi-controller permanents.
6. **Designer input is needed on** timing windows (U-CM1), modal-choice timing (U-CM9), combat extension budget (U-CM3), zone/counter/status scope (U-CM5/U-CM6), keyword complexity/composition rules (U-CM7), replacement scope (U-CM12), and content complexity budget (U-CM8/U-CM15). Full list in Section 4.2.

---

## 1. Audit of the current engine

### 1.1 What the current engine already models well

| Area | What exists today (verified in code) | Notes / keep |
| --- | --- | --- |
| Action protocol & determinism | `GameEngine.submit_action()` validates then applies; serializable actions `{action_id, actor, type, payload}`; canonical JSON state hash; deep clone; event log; `DeterministicRng` with serialized state; architecture tests forbid UI/net imports and global RNG. (`src/core/engine.gd`, `state/game_state.gd`, `rng.gd`, `tests/unit/architecture/*`) | Keep the envelope, monotonic action ids, no-mutation-on-reject, canonicalization, and replay tests. |
| Resources | Per-player `resources` map with `capacity`/`available` for five factions + `generic`; refresh at Start; no carry-over; colored pips + generic cost validation with explicit exact payment; player-chosen generic payment helpers. (`engine.gd::_validate_payment`, `LegalActions.payment_*`) | Accepted P-01 baseline plus Proposed generic pool. Keep the data-driven pools; generalize costs. |
| Processing | Once-per-turn Development action; Unit-only (P-14); public face-up `processing_zone`; dual-faction choice; leaving Processing removes 1 capacity and queues `processing_left`. (`engine.gd`, `zone_rules.gd`, `processed_effects.gd`) | Strong identity mechanic. Treat capacity-grant as a *zone hook*, not a special-case op. |
| Zones | Eight zones: `deck`, `hand`, `battlefield`, `processing_zone`, `operation_zone`, `graveyard`, `exile`, `leader_zone`; tokens cease off-battlefield; public Exile; projection hides hands/decks/face-down Operations. (`game_state.gd`, `player_view.gd`, `exile_helper.gd`) | Keep zone set; add generic zone metadata (visibility/owner/cleanup) and one mover. |
| Card/ability model | Four ability kinds: `static`, `triggered`, `activated`; card-level `effects`/`trigger`/`condition` flattened for Directives/Operations; keywords expanded from `keywords.json` templates with `{amount}`; Leaders/Doctrines are separate definitions. (`content_runtime.gd`, `common.schema.json`) | Right direction (closed, data-driven); needs one uniform ability spec. |
| Triggers | `TriggerSystem`: event collection from Operations, battlefield abilities, and public Graveyard sources; APNAP ordering; player-chosen `trigger_order`; `once_per_turn` on triggered/activated abilities; condition ids; fizzle rules for Operations; pending decisions for targeted automatic triggers. (`trigger_system.gd`) | Strong foundation. Keep APNAP + player ordering + hidden-trigger redaction. |
| Targeted effects | Closed set of scopes relative to controller (`friendly_unit`, `opposing_unit`, `any_permanent`, graveyard/exile/processed scopes, player scopes); `each` globals; `optional` each; source-subject context; restrictions `other`; hidden-Operation identity protection. (`effect_targeting.gd`, `effect_executor.gd`) | Semantics are good; representation is the problem (Section 1.2). |
| Combat | Attack declaration with per-attacker target players, commitment, summoning sickness, multiple blockers, sequential defender blocking in turn order, attacker-chosen blocker order, lethal-first damage assignment, simultaneous batch, lethal cleanup loop, deferred combat promotion after triggers. (`combat_actions.gd`, `trigger_system.gd`) | Robust and tested. Expose capability hooks, do not build a new combat system yet. |
| Continuous stat effects | Base stats + temporary `modify_stats` + static battlefield auras + persistent Doctrine auras; additive; recomputed at checkpoints; damage marked separately. (`stat_effects.gd`, `checkpoint.gd`) | Keep recompute model; generalize beyond stats to capability/ability/cost layers. |
| Library mechanics on top of primitives | Tokens, Shield, Debt, Pin, Graveyard recovery, processed reclaim, Exile/blink/exile-on-death, graveyard-source triggers, sacrifice, generic pool. Rules in `GAME_RULES.md` §10.6a–e. | Demonstrates demand for generic counters/statuses/replacement hooks; most are currently implemented as bespoke ops and flags. |
| Content pipeline & tests | JSON Schema draft 2020-12 + `tools/validate_content.py` + fixtures; deterministic cost model `data/sim/card-cost-model.json` + `tools/card_cost.py`; scenario probe for vocabulary coverage; golden replay/hash; fuzz random legal; hidden-info tests; headless test runner. | Keep the discipline; upgrade registry + per-op schemas. |
| AI/sim/UI boundary | AI receives only `PlayerView` + legal actions; `LegalActions` enumerates candidates; sim uses same engine; UI renders views/legal actions only and routes payment/blocker-order choices through validated actions. | Preserve. Generic decision protocol must stay PlayerView-based and compact. |

### 1.2 Hard-coded, awkward, or accidental parts of the current implementation

Concrete issues an implementer will hit when designing new mechanics:

1. **Schema and runtime flattening by card type.** `ContentRuntime.card_def_to_runtime` turns a Directive into `effects = _first_ability_effects(...)` (first ability only), an Operation into `trigger/condition/effects` from the *first* triggered ability only, and only Units/Infrastructure/Leaders get a runtime `abilities` array. Schema-level `ability.targets` is never copied into runtime (`_map_ability` omits it); per-effect `target` is the only one read. A Directive or Operation cannot have two independent abilities without changing the runtime shape.
2. **Target representation is positional and single-target.** `EffectExecutor.validate_effect_targets` indexes `targets[i]` in parallel with effects; `target_options_for_effects` returns `[]` (no legal action option) whenever an ability has more than one targeted effect (`effect_targeting.gd` lines 246–250). There is no named selection slot, no per-selector chooser, no multi-target ability, and no "target opponent chooses a card" pattern. Target filter support is a single restriction id, `other`.
3. **No mid-effect choices.** Player input happens at action submission (targets/payment baked into the action) or as a whole-trigger pending decision (`operation_trigger` / `ability_trigger`) only when an automatic trigger has targets. There is no way to pause inside an effect for: choose a mode, choose a card from hand to discard, choose which permanent to sacrifice *as the affected player*, choose whether to pay a triggered cost, search/reveal, order multiple selections, or split damage. `discard_random` is the only hand disruption op; choices are made by the acting player because target selection happens at action time.
4. **Conditions and triggers are hard-coded.** Trigger condition ids are exactly `destroyed_nontoken`, `another_card`, `sacrificed_nontoken` in a string `match` (`trigger_system.gd::_condition_passes`); unknown ids fail closed. Trigger events are an enum of 18 names, but only 14 are actually emitted:
   - **Emitted:** `turn_started`, `turn_ended`, `attack_declared`, `attacked`, `unit_deployed`, `infrastructure_deployed`, `leader_deployed`, `leader_destroyed`, `unit_destroyed`, `card_entered_graveyard`, `unit_sacrificed`, `permanent_sacrificed`, `leader_sacrificed`, `processing_left`.
   - **In schema enum but never emitted:** `card_played`, `block_declared`, `damage_dealt`, `operation_triggered`.
   - **Emitted as a domain event but not triggerable:** `permanent_destroyed` (destroying an Infrastructure produces the event but there is no trigger event for it), and there is no generic enter/leave-battlefield, dealt-damage, life-gained/lost, resource-gained/spent, card-drawn, or counter-change trigger. Context payloads are ad hoc per call site.
5. **Static/continuous effects are mostly one op.** `StatEffects.recompute` only reads `static` abilities whose effect is `modify_stats`; persistent Doctrine effects additionally only handle `friendly_unit`/`friendly_leader` scopes (`stat_effects.gd`). There is no continuous effect that grants abilities/keywords, modifies costs, changes combat capability, changes rules ("can block any attacker", "enters ready"), applies to players, or works from Graveyard/Exile/Leader Zone. Scope matching is duplicated between `EffectTargeting.can_target_card` and `StatEffects.scope_matches_static`.
6. **Feature state is a set of bespoke flags and fields.** `pinned` (bool on card), `exile_on_death` (bool + ad hoc `temporary_effects` entry), `processed_faction` (string), `leader.tax_generic` (int on player), `shield` and `debt` (ints on player), player `turn.has_processed` / `doctrine_activated`, `card.abilities_used` keyed by ability index → turn number, `state.declined_trigger_ops`, `state.deferred_combat`, phase-specific step enum. Each new status/counter means editing engine code, cleanup sites, PlayerView, UI badges, cost model, scenario probe, and tests.
7. **Permanent stat buffs mutate base stats and persist through zone changes.** `modify_stats` with `duration: permanent` increments `base_power`/`base_toughness` directly (`effect_executor.gd`). Combined with current rules for returning/blinking (damage/status cleared, permanent modifications preserved; §10.6a), a "permanently buffed" card keeps the buff in hand, Graveyard, Exile, and after redeployment. That may be intended for Gen 1, but it is not the same mental model as +1/+1 counters, and there is no way to implement counters or "remove the buff" without a real layered model.
8. **Resolution is recursive and scattered across modules.** Zone changes are re-implemented in `Checkpoint`, `ExileHelper`, `ProcessedEffects`, `TurnFlow`, `engine.gd`, and `EffectExecutor` with slightly different cleanup lists (e.g., clearing `pinned`, status flags, face-up, ready, damage). Temporary effects are a single untyped `state.temporary_effects` array shared by `modify_stats` and `exile_on_death`, with expiry split between `TurnFlow.clear_end_of_turn_damage` and `ZoneRules.remove_from_zone`. `EffectExecutor.apply_effect` calls `engine._run_checkpoint(events)` inside individual handlers, while `apply_effects` also loops and applies further effects after a checkpoint; trigger resolution can re-enter through `resolve_pending` guarded by `_resolving_triggers`. That is workable for the current op set but fragile once modal/delayed/nested decisions exist.
9. **Pending decisions are a monolith with hard-coded types.** `state.pending_decision` has `operation_trigger`, `ability_trigger`, `trigger_order`, `combat`; `engine.gd::_is_action_allowed_while_pending` whitelists action types per decision type. `PlayerView._project_pending` only redacts `trigger_order`. There is no generic "decision" shape, no decision id/staleness token beyond `next_action_id`, and no serializable continuation for partially resolved effects.
10. **Schema accepts vocabulary that the engine does not implement.** `effect_op` includes `search_deck`, `move_to_processing`, `set_operation`, and `custom`; none has an executor path (`search_deck`/`move_to_processing`/`set_operation` return `UNSUPPORTED_EFFECT_OP`; `custom` has no handler registry). `card.may` exists in runtime but optional triggers are not implemented (`TriggerSystem._set_pending` hard-codes `"may": false`; `validate_decline_operation` always rejects). `operation_triggered` trigger event exists in schema but never fires. Schema validation does not yet enforce op-specific required/forbidden fields; there are no invalid fixtures for misuse of ops/targets.
11. **Legacy skeleton files remain.** `src/core/action/action_protocol.gd` defines an unused `ActionType` enum (`PAY_GENERIC`, `PLAY_UNIT`, …) and no-op validation; `src/core/resources/{resources,combat,doctrine,operation,leader}_system.gd` are unimplemented stubs. They are not referenced by the working engine and are a trap for new contributors. Do not extend them.
12. **Instances copy full definitions; views expose more than needed.** `_create_card_instance` copies the card's entire `abilities` and `effects` arrays into each `card_instances` entry, so state hash/serialization scale with rules text and definitions are not separated from instance state. `PlayerView._project_instance` returns the full canonicalized card dict for public cards and own hand. Also, `PlayerView.build` exposes the match `seed` to every seat view (`player_view.gd` line 17) — convenient locally, but a hidden-information leak for network clients because the PRNG state is derived from it. Fix before multiplayer uses the generic view path.
13. **Legal-action enumeration can explode or silently disappear.** `LegalActions` pre-enumerates target choices per targeted effect, combat combinations up to fixed caps (`MAX_COMBAT_COMBOS = 256`, `MAX_BLOCK_COMBOS = 128`), and runs clone-and-submit validation in `list_valid_actions`/`pick_valid_action`. Adding modes × targets × multi-select will multiply choices; the architecture needs a structured decision response path rather than only pre-expanded actions.
14. **Smaller semantic quirks:**
    - `once_per_turn` is keyed to global `turn_number` (`abilities_used` / `_triggered_once_per_turn_available`), i.e., once per *player-turn*, including opponents' turns for triggered abilities. That is a reasonable convention but must be stated explicitly and distinguished from "once per round / per controller turn".
    - Triggered `once_per_turn` is marked used at *collection* time (`_collect_ability_triggers`), before the trigger resolves; a trigger that fizzles for lack of targets still consumes the use.
    - `extra_processing`/`extra_activation` reset specific boolean flags and do not generalize to other once-per-turn abilities; the ledger is not unified.
    - `destroy_permanent` has a special branch when targeting an `operation_zone` card ("destroy an Operation" moves it face-up to Graveyard), while Operations otherwise cannot be targeted by ordinary scopes. This is a useful rule but is implemented as an exception inside a generic op.
    - `each` effects are executed sequentially per target except mass `deal_damage`, which batches into one checkpoint. Ordering/independence semantics for "each" are not declarative.
    - `source_zone` is limited to `battlefield`/`graveyard`, and the validator forbids Leaders/Keywords from graveyard-source triggers. No hand/exile/deck-source abilities.
    - `may`/`optional` exists only as `target_spec.optional` for zero-target `each` effects; there is no general optional trigger/effect.

### 1.3 Capability gap matrix (missing vs. partial vs. nice-to-have)

| Capability | Current state | Needed for | Priority |
| --- | --- | --- | --- |
| Composable effect AST (`if`, `may`, `choose_one`, `for_each`, `choose`, `schedule`) | Missing | Conditional, optional, modal, scaling, delayed, search cards | **Core now** |
| Named selectors with filters, multi-target, chooser | Partial (scope enum, one target) | "target X and Y", filtered targets, forced-sacrifice-by-owner, hidden-zone choice | **Core now** |
| Resumable decisions (pause/replay mid-effect) | Missing (only whole-trigger target decision) | Modal, chosen discard, search, opponent choice, trigger cost, distribute | **Core now** |
| Condition/expression AST (state predicates, counts, event context) | Missing (3 hard-coded ids) | "if you control…", "for each", "equal to its power", event filters | **Core now** |
| Cost components (resources, commit, sacrifice, discard, life, exile, counters) | Partial (resources only; effects fake sacrifice costs) | Real activated/triggered costs, optional triggers, "pay Y to do Z" | **Core now** |
| Trigger events expanded + event filters + source zones | Partial (14 events, 2 source zones) | Rich triggers, combat damage triggers, permanent destroyed, resource/life triggers, hand/exile abilities | **Core now** |
| Generic counters & statuses (typed, on cards/players) | Hard-coded fields (`pinned`, `shield`, `debt`, damage) | Reusable status/counter library, clean cleanup/display | **Core now** |
| Unified zone movement (any→any, enter options, triggers, cleanup) | Partial/scattered | Search, mill, reanimate, bounce, flicker, tokens, attachment moves | **Core now** |
| Delayed effects (`schedule` at turn/phase/event window) | Missing | "next turn", "end of turn", delayed return/tokens | **Core now** |
| Static/continuous effects beyond stats (ability grants, cost mods, capability flags, player effects) | Partial (stats only; Doctrine auras limited) | Auras, keywords, rule-changing Infrastructures, cost reducers | **Core now (stats + capability + grant)** |
| Generalized usage limits (`per_turn`, `per_game`, per-source) | Partial (`once_per_turn` boolean; two booleans for processing/doctrine) | Clear once-per-turn/once-per-game design, "first time each turn" | **Core now** |
| Vocabulary registry + per-op schema shapes | Partial (enum vs executor vs cost model drift) | Reliable validation, cost model coverage, probe coverage, docs | **Core now** |
| Replacement/prevention framework | Hard-coded (Shield absorption, `exile_on_death`) | "would be destroyed → exile instead", damage prevention/redirection, cost replacement | **Core Phase 3 / selective now** |
| Search / reveal / reorder top / peek | Missing | Tutors, scry-like effects | Core (search/reveal), reserve reorder |
| Graveyard/Exile source static & activated abilities | Partial (triggered graveyard only) | "while in graveyard", flashback-like abilities, exile cast | Stretch |
| Attachments/equipment-like relations | Missing | Equipment, enchantments, embedded teams | Reserve (relationship field first) |
| Control change / stolen permanents | Missing (single `controller_seat`) | "gain control of target unit" | Reserve (model owner/controller already separate) |
| Temporary/alternate costs, cost discounts | Missing | Cost design space | Defer (Phase 3) |
| Combat capability extensions (evasion, trample, first strike, must-block, etc.) | Missing (only base rules + pinned/ready) | Keyword depth in combat | Stretch hooks; reserve implementations |
| Player attributes/counters beyond life/Shield/Debt | Partial (ad hoc fields) | "infamy", "leverage", "poison counters on players" | Core generic player counters; reserve named systems |
| Face-down battlefield cards, transform/copy, multi-face cards | Missing | Mystery/trap permanents, transformation | Reserve / not Gen-1 |
| Stack / priority passes / Order card type | Missing by design (P-02/P-05) | Instant-speed interaction if ever adopted | Reserve only (U-11) |
| Team-shared resources / teammate blocking by default | Missing by design (E-16/E-17) | Team variants | Non-goal unless designer reopens |

---

## 2. Capability-first core mechanics and action vocabulary

### 2.1 Three tiers of mechanics

| Tier | Definition | Examples | Change control |
| --- | --- | --- | --- |
| **A. Core engine/rule primitives** | Always supported, data-driven, closed, composable, deterministic. No arbitrary per-card code. Every new card must compile to these. | Zones, zone mover, Selector, ability kinds, effect AST (`if/may/choose_one/for_each/choose/schedule`), atomic ops, cost components, trigger events/conditions, counters/statuses, derived continuous effects, limits, decision protocol, RNG ops, combat/phase windows. | Schema + vocabulary registry version; new primitive requires engine handler, tests, probe scenario, cost-model weight, docs. |
| **B. Library mechanics** | Named game concepts authored in data using only Tier-A primitives, optionally plus a small set of **rule hooks** registered in the engine (e.g., "damage is absorbed by Shield", "start of turn pay Debt"). Not new engine ops per card. | Shield, Debt, Pin, named counters (+1/+1, charge), named statuses (pinned, summoned), token definitions, keyword templates, doctrine definitions, combat keyword packages. | Content data + schema-validated definitions; can be shared by any faction. A library mechanic that needs a new hook must register the hook explicitly and be testable generically. |
| **C. Future / reserved capabilities** | Designed for extensibility, explicitly not implemented or not exposed in Gen 1. | Stack/priority windows, replacement-effect stack in full generality, attachments, control change, transform/copy, alternate costs, multi-face cards, team resources, battlefield face-down. | Requires an explicit designer/agent decision, phase gate, and migration note. Keep data model fields forward-compatible where cheap; do not build speculative machinery. |

Rule of thumb: if a proposed card mechanic cannot be expressed in Tier A + existing Tier-B hooks, the first question is "can a general primitive express this and future cards?", not "add `op: special_thing`". If the answer is a single card's unique rule, keep it out of Gen 1 or express it with a small set of hooks.

### 2.2 Action model and decision protocol

#### What to keep from the action protocol

- Serializable action envelope `{action_id, actor, type, payload}` with monotonic ids, duplicate rejection, and no mutation on rejection.
- **Typed actions for the core turn loop and combat**; **generic pending decisions** for choices produced *during* effect resolution.
- `LegalActions` should enumerate *decision responses* directly for pending choices, rather than pre-expanding every combination of targets/modes into full actions.
- Every state change (including a decision response) goes through one validated entry point. Humans, AI, simulation, and network use the same protocol.

#### Proposed action/verb taxonomy

| Verb | Category | Current equivalent | Recommendation |
| --- | --- | --- | --- |
| `start_match` | Match lifecycle | `start_match` | Keep. |
| `concede` | Match lifecycle | `concede` | Keep; allowed during pending decisions. |
| `end_phase` | Turn flow | `end_phase` | Keep (one action advances Start→Draw→Development→Combat→End→next turn). Later optional `pass_priority` for windows only if U-CM1 adds them. |
| `process_card` | Development action | `process_card` | Keep as a core verb; the capacity-grant is a `processing_zone` enter hook, not an op. |
| `play_card` (kind-specific aliases `deploy_unit`, `deploy_leader`, `deploy_infrastructure`, `play_directive`, `set_operation`) | Play from hand | Five separate actions | Keep the five names as external stable action types or introduce one `play_card` with `kind` derived from card; legal-action builders should not duplicate per-kind logic. A single internal `PlayCardSpec` per card drives validation. |
| `activate_ability` | Activated ability | `activate_ability` (+ separate `activate_doctrine`) | Generalize source: battlefield permanent, deployed Leader, Doctrine, card in Graveyard/Exile/Hand if the ability's `source_zone` allows. Keep `activate_doctrine` as an alias or migrate to `activate_ability` with source `"doctrine"`. |
| `resolve_trigger` / `order_triggers` | Trigger handling | same | Keep as fast-path actions; for triggers with more than simple targets, `resolve_trigger` carries a `decision_response` or opens a generic decision. |
| `answer_decision` | Generic effect choice | Missing (pending types only) | **New.** Payload `{decision_id, response}` where response validates against the decision schema (`choose_cards`, `choose_players`, `choose_mode`, `choose_option`, `order_items`, `confirm`, `pay_cost`, `distribute`, `choose_targets`). |
| `declare_attackers` | Combat | same | Keep. |
| `assign_blockers` / `skip_blocks` | Combat | same | Keep. |
| `resolve_combat` | Combat | same | Keep; blocker ordering can remain a payload field or become an `order_items` decision. |
| `mulligan` (reserved) | Pre-game | Missing | Reserve; do not implement until U-06 reopens. |
| `pass_priority` (reserved) | Timing | Missing | Reserve for window/priority option; no stack implementation implied. |

Design rule: **hot-path verbs stay explicit** (`end_phase`, `play_card`, `activate_ability`, combat declarations) so UI/AI/logs stay readable; **anything whose shape varies by card uses a generic decision**. Do not add a new action type per card mechanic (e.g., no `choose_discard_card` action; use `answer_decision` with kind `choose_cards`).

#### Generic pending decisions (the single most important protocol addition)

`state.pending_decision` should become `state.pending_decisions` (at most one active normally; multi-defender blocking can remain an ordered queue inside one decision or a list):

```json
{
  "decision_id": 17,
  "kind": "choose_cards",
  "seat": 1,
  "prompt": "Choose a card to discard",
  "source": {"instance_id": 42, "ability_index": 1},
  "options": [{"ref": {"instance_id": 7}, "label": "Card name", "known": true}],
  "min": 1,
  "max": 1,
  "optional": false,
  "constraints": {"distinct": true, "ordered": false},
  "public": false,
  "continuation": {"frame_id": 3, "slot": "chosen_discard"}
}
```

- `decision_id` ties a response to one decision; stale/duplicate responses return a stable error (`STALE_DECISION`) and never mutate state.
- `options` is **projected per seat**. When the choice involves hidden zones, each viewer gets either identities (own hand) or opaque option refs; the full state retains the mapping. Public decisions may show public options.
- Decisions with no meaningful choice (one legal option, `min == max == 1` and not optional) should auto-resolve deterministically without prompting, so the UI and bots are not spammed and replay logs stay small. This is an implementation choice; log the auto-choice.
- Every decision kind has a validator returning stable error codes and a list of legal responses for `LegalActions`.
- `PlayerView` includes the viewer's own decision fully; opponents see a redacted summary (`kind`, `seat`, `count`, `public` metadata) unless `public: true`. Never leak hidden card identities through prompts, option counts beyond what rules reveal, or source ability text belonging to a hidden source (e.g., face-down Operation identity).

#### Entry pipeline

```
validate action (envelope, seat, turn/phase/window, no pending decision unless allowed)
  -> validate card/ability exists in legal source zone and has legal targets/modes/cost payment
  -> pay costs atomically (cost components; see 2.6)
  -> push resolution frame {actor, source, ability_ref, context, selections, remaining_effects}
  -> run resolution loop:
       execute next effect node
       if a player choice is required: store frame, open pending decision, stop
       when an atomic effect or sequence step finishes: run checkpoint
         (state-based actions, elimination/victory, queue triggers, expire durations)
  -> resolve queued triggers in APNAP order, each with its own frame
  -> final checkpoint
```

The `resolution frame` is internal state (not a player-visible stack). It must be serializable (plain dictionaries keyed by ids/indexes, no closures) because `GameState` is cloned, hashed, serialized, and replayed. Keep it out of `PlayerView` except the derived pending decision.

### 2.3 State primitives: zones, statuses, counters

#### Zones (keep the eight; document properties and hooks)

| Zone | Visibility | Owner/controller | Notes |
| --- | --- | --- | --- |
| `deck` | Hidden order; count public | Owner | Ordered; search/shuffle/reorder only via explicit effects; RNG only for shuffle. |
| `hand` | Hidden | Owner | Owner-only selection unless a reveal/search effect applies. |
| `battlefield` | Public | Controller (owner may differ if control changes are ever added) | Contains Units, deployed Leaders, Infrastructures, tokens. |
| `processing_zone` | Public face-up | Owner/controller | Enter hook: grant +1 capacity in recorded faction; leave hook: remove capacity, queue `processing_left`. |
| `operation_zone` | Face-down identity hidden; existence public | Controller | Entries may carry a trigger+condition+effects ability. |
| `graveyard` | Public | Owner | Ordered newest-first for "topmost" lookups; `card_entered_graveyard` hook. |
| `exile` | Public | Owner | Not revivable by Graveyard/hand effects; only exile-specific moves. |
| `leader_zone` | Public | Owner | Leader starts here; destroyed/sacrificed Leader returns here + tax; exile removes it from here. |

Reserved zones/relations (do **not** add zones yet):
- Attachments are a **relation on permanents** (`attached_to: instance_id`, `attachments: [ids]`), not a new zone; if an attached card would leave the battlefield, it detaches or moves to its owner's Graveyard according to rules defined at implementation time.
- A "command/emblem/set-aside" zone is not needed for Gen 1; Doctrines are player state (not cards) and delayed effects live in `state.delayed_effects`.
- Face-down battlefield cards (morph-like) would require per-card face-down state and view/reveal rules; reserve.

#### Per-instance state (only mutable instance data; immutable definitions referenced by id)

| Field | Meaning |
| --- | --- |
| `instance_id`, `card_id` | Identity. Definition (name/type/factions/cost/abilities) lives in the content registry, not copied into every instance. Include a `content_hash` in snapshots/replays (implementation choice) so definitions are versioned without bloating each instance. |
| `owner_seat`, `controller_seat`, `zone` | Ownership/control/zone. `owner_seat` never changes; `controller_seat` can change if control-change is adopted later. |
| `face_up`, `ready`, `committed`, `summoning_sick` | Orientation and summoning state. |
| `damage` | Marked damage until cleanup (distinct from counters). |
| `counters` | `{counter_id: int}` typed counters (e.g., `+1/+1`, `charge`). Generic. |
| `statuses` | `{status_id: int | bool}` named statuses (e.g., `pinned`). Values are counts/booleans; each status has a library definition for display and rules hooks. |
| `temp_effects` (or centralized `state.effects`) | Per-card view not stored on the card; stored centrally for timestamp ordering. |
| `attached_to`, `attachments` | Reserved relationship fields (empty/unused in Gen 1) so attachments can be added without schema churn if adopted. |
| `entered_battlefield_turn`, `attacked_turn`, `flags` | Minimal per-turn history for queries ("entered this turn", "attacked this turn"); prefer one generic `turn_flags: {key: turn_number}` map over adding boolean fields. |
| `token` | `is_token: true` for token instances; tokens are removed from the game when they leave the battlefield. |

Do **not** store definition arrays (`abilities`, `effects`) on instances. Runtime resolves `card_id → definition` once. This shrinks state, `PlayerView`, and network payloads; makes state hash stable across unrelated card-text edits; and avoids stale copied definitions.

#### Statuses vs. counters vs. marked damage

- **Marked damage**: numeric `damage` used only for lethal checks; cleared at End Phase. Not a counter.
- **Counters**: named integers on a card or player (`add_counter`/`remove_counter`). They survive zone changes only as explicitly stated by their library definition (default: counters on a card are removed when it leaves the battlefield; counters on a player persist unless removed). +1/+1 counters modify computed power/toughness through the derived state layer; they are not base-stat mutations.
- **Statuses**: named markers with optional library semantics and cleanup rules (e.g., `pinned` prevents attacking/blocking and clears at the controller's next Start Phase or when leaving the battlefield). Statuses may be turn-scoped or duration-scoped. A status may carry an integer value if needed (e.g., "shielded 2" if Shield were card-level; player Shield is a player counter).
- **Player attributes** (keep explicit): `life`, `resources{capacity, available}`, plus generic `player.counters` (e.g., Shield, Debt live here as library counters) and per-turn `turn_flags`.
  - Shield = player counter; rule hook: when damage would be dealt to player, absorb up to Shield and decrement it (a replacement/prevention hook).
  - Debt = player counter; rule hook: at that player's Start Phase after refresh, pay min(available primary, Debt) and clear Debt. Unpaid forgiveness remains the current Proposed choice (I-48/U-16); model as library hook so it can change to carryover without engine changes.
- **Leader tax**: keep as explicit `leader.tax_generic` for now (accepted P-07), but it can be expressed later as a per-player counter/ledger keyed by leader instance.

#### State-level registries (all canonical, serialized, hashed)

| Registry | Purpose |
| --- | --- |
| `players[]` | Life, resources, counters, statuses, zones, doctrine, leader info, turn flags, per-player limits ledger. |
| `card_instances{}` | Instance state keyed by string instance id. |
| `pending_decision` (or list) | Current effect/trigger decision + serializable resolution frame reference. |
| `resolution_frames[]` | Stack of active effect resolutions (internal, serializable). |
| `pending_triggers[]` | APNAP-ordered queue of trigger entries with context. |
| `delayed_effects[]` | `{id, owner/controller, source, when, effects/frame, expiry, visibility}`. |
| `temporary_effects[]` | Timestamped continuous modifiers with duration (`end_of_turn`, `start_of_next_turn:<seat>`, `while_source_in_zone`, `permanent`). |
| `limits` | Usage ledger for `once_per_turn` / `per_game` per source/ability/player; reset hooks at turn/phase boundaries. Replace ad hoc `abilities_used`, `has_processed`, `doctrine_activated`. |
| `next_timestamp`, `next_effect_id`, `next_decision_id` | Deterministic ordering/tie-breaks. |
| `event_queue` / trigger queue | Events emitted during a step, drained at the checkpoint in deterministic order. |
| `rng_state` | Serialized PRNG state. |

### 2.4 Effect actions (closed vocabulary)

Organize atomic ops by what they change. Names are `snake_case`, verb-first. Existing names are kept where semantics match; aliases are allowed only in the compiler (the runtime sees canonical ops).

#### A. Player/life/damage

| Op | Parameters | Notes |
| --- | --- | --- |
| `deal_damage` | `target` (selector: card or player), `amount` (int/expression), `source?` | Single op for permanents and players; type is determined by the resolved target. Player damage goes through Shield hook. **Proposed** to replace `deal_damage`/`deal_damage_to_player` split with one op (keep old names as compiler aliases). |
| `lose_life` | `target` (player selector), `amount` | Bypasses Shield; can eliminate at checkpoint. |
| `gain_life` | `target` (player selector), `amount` | |
| `add_counter` / `remove_counter` | `target` (card/player selector), `counter`, `amount` | Generic counters (includes Shield/Debt/charge/+1/+1). |
| `add_status` / `remove_status` | `target` (card/player selector), `status`, optional `duration` | Generic statuses (e.g., pinned, stunned). |

#### B. Resources

| Op | Parameters | Notes |
| --- | --- | --- |
| `gain_resource_capacity` | `player` (default source controller), `resource` (faction or generic), `amount` | Increases capacity and available (current behavior). Keep name. Consider separate `gain_resource` (available only) if design needs temporary mana; reserved. |
| `spend_resource` | `player`, `resource`, `amount` | Spends available up to amount. |
| `set_resource_capacity` (reserved) | | Not needed for Gen 1; reserve. |
| `extra_processing` / `extra_activation` | | Keep as convenience ops backed by the generalized `limits` ledger (reset an allowance key). They should not create a parallel allowance system. |

#### C. Cards, zones, tokens

| Op | Parameters | Notes |
| --- | --- | --- |
| `draw_cards` | `player`, `count` | Empty-deck loss handled by rule hook. |
| `discard_cards` | `selector`/`target`, `mode: "choose" | "random"` | Replaces `discard_random`; `choose` requires a decision (own hand chosen by actor, or chooser by selector definition). `discard_random` remains a compiler alias for `mode: random`. |
| `mill_cards` (new) | `player`, `count` | Deck top → Graveyard. Optional; `move_card` can express it. |
| `move_card` | `target` (selector), `destination` (zone or relative like `owner_hand`), `position: "top" | "bottom" | "shuffle"` (for deck), `face_up?`, `enter_state?` | **Core unified move.** All zone changes go through it; library hooks determine cleanup/triggers (leader tax if leader leaves battlefield to leader zone, token disappearance, processing capacity, counter cleanup, etc.). |
| `search_deck` | `player`, `selector`, `destination`, `reveal?`, `shuffle: bool` | Declared in schema but unimplemented. Needs decision protocol for hidden-zone selection. |
| `shuffle_deck` | `player` | Uses engine RNG only. |
| `reveal` | `selector`, `to` (players) | Info-only op with event for UI/log; no state identity leak beyond reveal rules. |
| `create_token` | `token_id`, `count`, `controller?` | Keep; token definition is library data. |
| `destroy_permanent` | `target` (permanent selector) | Destruction. Replacement hooks (exile-on-death etc.) intercept "would be destroyed". Keep as sugar over `move_card` + destruction semantics. |
| `sacrifice` | `target` (selector whose controller sacrifices; chooser may differ) | Distinct from destroy; events/hook `sacrificed`. |
| `exile` / `blink` / `return_from_exile` | `target` selectors | Can be expressed with `move_card` + hooks, but keep as readable sugar ops compiled to canonical move semantics (and `exile_on_death` becomes a replacement/status hook, not an effect op). |
| `put_into_play` (alias of `move_card`) | `target`, `controller?`, `enter_options` | Reanimation / return from hand/Graveyard/Exile to battlefield with standard enter state (ready + summoning sick unless overridden). |
| `recover_unit` / `reclaim_processed` / `move_from_processing` | | Legacy-specific ops. Prefer selectors + `move_card` (`zone: graveyard`, `kind: unit`, `topmost: true`; `zone: processing_zone`). Keep old names as compiler aliases so existing tests remain meaningful during migration. |
| `attach` / `detach` (reserved) | | Only if attachments are adopted. |

#### D. Stats, counters, statuses, abilities on cards

| Op | Parameters | Notes |
| --- | --- | --- |
| `modify_stats` | `target`, `power`, `toughness`, `duration` | Temporary/duration-scoped modifiers are entries in derived state; **do not mutate base stats**. "Permanent" means duration `permanent` (persists while the card exists; decide whether zones clear it via library/duration policy). |
| `set_base_stats` (reserved) | `target`, `power`, `toughness` | Only if design needs type-defining base stats; not needed now. |
| `add_counter` / `remove_counter` | as above | Counters are separate from `modify_stats`; +1/+1 counters contribute to derived P/T and can be removed. |
| `grant_ability` / `revoke_ability` | `target` selector, `ability` (inline ability spec or keyword ref), `duration` | Enables "gains …", keyword-granting auras, temporary granted triggers. Granting **keywords** compiles to `grant_ability` with the keyword's template. |
| `grant_keyword` / `revoke_keyword` | sugar over grant/revoke ability | Keep authoring sugar in schema only. |
| `add_status` / `remove_status` | as above | `pin_unit` becomes `add_status(status: "pinned")` with library rule hook; keep `pin_unit` as alias. |
| `set_ready` / `commit_cards` | `target` selector | Ready/commit as effect (e.g., "doesn't ready next turn" uses add_status plus a ready hook). |
| `set_controller` (reserved) | | Model owner/controller already separate; do not implement until needed. |

#### E. Composite / control-flow nodes (see 2.8)

`if`, `may`, `choose_one`, `for_each`, `choose`, `schedule`, `distribute` (reserved unless a card needs it). `sequence` is implicit array order; explicit nesting is allowed for branches.

#### F. Processing, generation, and removal

- Processing is a **zone hook** (enter `processing_zone` → +1 capacity in chosen/recorded faction; leave → −1 capacity, clamp available, queue `processing_left`). Effects only use `move_card`/selectors.
- Debt/Shield/Pin behavior lives in **library rule hooks** registered by status/counter id (not in `EffectExecutor` op switch), so new named statuses don't touch the interpreter.

#### Naming conventions

- **Ops:** `snake_case`, verb-first (`deal_damage`, `draw_cards`, `add_counter`, `grant_ability`, `move_card`). Atomic op names are stable API; renames need a compiler alias + schema version bump.
- **Trigger events:** past-tense facts (`unit_deployed`, `card_entered_graveyard`, `damage_dealt`, `life_lost`). Events describe what happened; conditions/filters narrow them.
- **Selectors:** noun phrases with relation fields (`controller`, `zone`, `kinds`, `filters`, `chooser`). Do not bake "friendly/opposing" into op names.
- **Conditions:** predicate ids or structured expression objects (`has_status`, `count`, `compare`, `all`, `any`, `not`).
- **Durations:** `end_of_turn`, `start_of_next_turn`, `while_source_in_zone`, `permanent`; exactly one vocabulary shared by temp modifiers, statuses, delayed effects.
- **Limits:** `per_turn`, `per_game`, optional `scope: "source" | "player" | "card_name"`. `once_per_turn: true` compiles to `per_turn: 1` (define reset timing explicitly; see U-CM1/2.7).

### 2.5 Targeting and selection

Replace `target_scope` enum + `target_spec` with a **Selector**:

```json
{
  "id": "target_unit",
  "zone": "battlefield",
  "controller": "opposing",
  "kinds": ["unit", "leader"],
  "filters": {
    "ready": true,
    "non_token": true,
    "power_max": 3,
    "has_status": ["pinned"],
    "faction_any": ["industry", "commerce"]
  },
  "count": {"min": 1, "max": 1, "optional": false},
  "chooser": "controller",
  "all": false,
  "reveal": false
}
```

- **Relation fields:** `controller`: `self` (source), `friendly` (same player as effect controller), `opposing` (any other team/player), `any`, `teammate`, `specific_player`, `event_subject`, `trigger_player`, `defending_player`, `active_player`, `owner`, `not_controller`. `zone` can be a zone id or `any` with explicit filters; hidden zones require `reveal: true` or a chooser with appropriate permission.
- **Kinds/subtypes:** `kinds` (`unit`, `leader`, `infrastructure`, `directive`, `operation`, `token`, or `permanent` alias for unit/leader/infrastructure). Factions via `faction_any`/`faction_all`; tags/subtypes via `tag_any`. Do not encode these as new scopes.
- **Filters (closed):** compare fields and predicates on public state (`ready`, `committed`, `summoning_sick`, `damaged`, `token`, `status`, `counter`, `power`/`toughness` comparisons, `cost`/`mana_value` comparisons, `card_id`, `keyword`, `entered_this_turn`, `attacked_this_turn`, `is_attacking`, `is_blocking`). All readable predicates must be valid against `PlayerView` for the chooser/controller; triggers may only inspect public information plus the controller's own hidden zones as rules permit.
- **Named selection slots:** an ability declares `selectors: {slot_id: Selector}` for slots chosen when the action is initiated (targets/modes), and effects may also perform internal `choose` nodes that pause for a decision at resolution. `max` > 1 enables multi-target; `chooser` can be `opponent`, `affected_player`, or `each_player`. This directly supports "target player sacrifices a creature of their choice" (`chooser: "affected_player"`, selector `controller: "affected_player"`).
- **Global effects:** `all: true` means apply to every currently matching object. Per AGENTS.md, global effects must declare per-player vs per-permanent behavior explicitly: if a selector matches players, it resolves per player; if it matches permanents, it resolves per permanent. `each` in the old schema maps to `all: true`; resolution is a single simultaneous batch for damage/moves where rules say simultaneous, otherwise deterministic sorted order (seat ascending, then instance id ascending, or explicitly "in turn order starting with active player").
- **Chooser and hidden information:** a decision for a hidden zone exposes options only to the chooser (own hand: identities; opponent hand: only if reveal/search effect permits, otherwise the engine must present a permitted selection mechanism such as random selection). Prompt count must not leak more than rules allow.
- **Target legality timing (current rules §10.1):** targets are chosen before costs are paid for played cards/activated abilities. For triggered/modal effects, target selection happens when the trigger/effect goes on the queue (or when the mode is chosen). Changing this is a designer rule decision; keep current ordering as the default assumption.

### 2.6 Costs

Generalize `cost` from `{generic, pips}` to a **cost component list** while keeping the existing object as shorthand for a resource-only cost:

| Component | Meaning |
| --- | --- |
| `resources: {generic, pips}` | Existing resource payment; colored pips by faction, generic from generic/faction pools. Exact payment; auto-default + player choice for multi-pool generic. |
| `commit: "self"` | Commit source (tap/commit); requires ready source, obeys summoning sickness if the ability's rules require it. |
| `sacrifice: selector` | Sacrifice a selected permanent as cost (target chosen before payment; legality checks the selector). |
| `discard: selector` | Discard selected card(s) from hand as cost (decision if needed). |
| `exile: selector` | Exile card(s) from a stated zone as cost. |
| `lose_life: amount` | Lose life; cannot pay if it would be lethal? Define as "you may pay life only if life > amount" or allow self-elimination; default disallow suicide (designer decision, low stakes). |
| `remove_counter: {counter, amount, target?: selector}` | Remove counters as cost. |
| `process` (reserved) | Processing as an explicit cost? Not needed; processing is its own Development action. |

- Costs are paid atomically before effects; if any component cannot be paid, the action/trigger is illegal/declined (no partial payment). Payment validation returns the same stable error codes plus `CANNOT_PAY_COST`.
- **Optional triggered costs ("you may pay Y. If you do, Z"):** the trigger is queued; at resolution, open a `confirm`/`pay_cost` decision for its controller only if affordable (or always offer if the design wants bluffs — default offer only when legal; if declined, skip effects). If the trigger's cost includes targets, those targets are chosen as part of the decision. Marking `once_per_turn` happens **when the ability is actually used/paid**, not at trigger collection.
- **Mana-like activated abilities** (producing resources during Development/other windows) are currently absent because `activate_ability` timing only allows development/combat/any and resources only come from effects. If the design wants resource-producing activated abilities, use `timing: "any"`/named window and `gain_resource` available-only; no new cost type needed.
- Payment UI/AI: `LegalActions.payment_plan`/`payment_is_valid` generalize to any `resources` component; non-resource components are resolved via the normal decision/target flow.

### 2.7 Timing, triggers, conditions, and limits

#### Ability kinds (closed)

1. `activated`: player initiates by paying costs; has `timing` (named window), `cost[]`, `limits`, `selectors`, `effects`.
2. `triggered`: fires on a trigger event when filter/condition passes while its source is in a functioning zone; has `trigger`, `event_filter`, `condition`, optional `may`/`cost`, `limits`, `selectors`/`effects`.
3. `static` / `continuous`: applies continuously while its source is in a functioning zone; expresses derived effects (stat/capability/cost/ability grants/rules flags) and optionally fires no events. Source-zone aware.
4. `replacement` (Phase 3 / selective): applies to a "would happen" event, with ordering rules. Gen-1 uses only a small closed set of rule hooks (Shield, exile-on-death as status/hook) until designer confirms scope.
5. No `spell`/`order` kind; Directives are cards whose play action resolves an effect package. An Order/instant later would be a card type + timing window, not a new effect kind.

#### Trigger events (expanded taxonomy)

Events are facts emitted after state changes; triggers queue at the next checkpoint and resolve in APNAP order. Add event **filters** (`event_filter` expression against context) rather than a combinatorial enum, while keeping a curated event enum for discoverability and cost weights.

| Category | Events (core set; expand carefully) |
| --- | --- |
| Turn/phase | `turn_started`, `turn_ended`, `phase_started`, `phase_ended`, `draw_step_started` (or use `phase_started` with `phase`), `player_eliminated`, `game_ended` (no triggers normally) |
| Card movement | `card_entered_zone` / `card_left_zone` (generic with from/to), plus named: `unit_deployed`, `infrastructure_deployed`, `leader_deployed`, `permanent_entered_battlefield` (covers token/reanimate/blink distinctions via `reason`), `unit_destroyed`, `permanent_destroyed`, `unit_sacrificed`, `permanent_sacrificed`, `leader_destroyed`, `leader_sacrificed`, `card_entered_graveyard`, `card_exiled`, `card_returned_from_hand`? (use generic), `token_created`, `processing_left` |
| Combat | `attack_declared`, `attacked`, `block_declared`, `unit_blocked`, `damage_dealt` (unit/player, combat or effect; filter by `combat`/`source`), `combat_damage_dealt`, `unit_destroyed_in_combat` |
| Resources/life/status | `resource_capacity_gained`, `resource_spent`, `debt_collected`, `life_gained`, `life_lost`, `shield_absorbed`, `counter_added`, `counter_removed`, `status_added`, `status_removed` |
| Play/ability | `card_played` (any card type; filter by kind), `ability_activated`, `operation_triggered`, `operation_resolved`, `trigger_declined` (if optional) |
| Hidden-zone / library | `card_drawn`, `card_discarded`, `card_revealed`, `deck_shuffled` (usually not triggers; useful for "whenever you shuffle") |

Keep the existing baseline names to preserve content/tests where possible; add the missing ones (`permanent_destroyed` most notably) and emit them consistently from the unified zone mover. Do not let a trigger event exist in schema without an emitter + probe test.

#### Trigger specification shape

```json
{
  "kind": "triggered",
  "source_zone": "battlefield",
  "trigger": "unit_destroyed",
  "event_filter": {"all": [{"field": "subject.controller", "eq": "friendly"}, {"field": "subject.token", "eq": false}, {"field": "subject.instance_id", "not_eq": "source"}]},
  "condition": {"compare": [{"count": "friendly_artifacts"}, ">=", 2]},
  "optional": false,
  "cost": [],
  "limits": {"per_turn": 1},
  "selectors": {},
  "effects": []
}
```

- **Source zones:** `battlefield` (default), `graveyard`, `hand`, `exile`, `deck` (triggered abilities only if revealed/known), `leader_zone` (rare, e.g., tax/return interactions), with `functioning_zone` validated against card type. Static abilities should also be able to function from Graveyard/Exile/Leader Zone if their `source_zone` says so; do not make "while in graveyard" a one-off.
- **Condition/expression grammar (closed, safe, PlayerView-aware):**
  - literals, integer arithmetic (`add`, `sub`, `mul`, `min`, `max`)
  - `count(selector_id)` (respects visibility allowed for the evaluating seat/context)
  - `ref("source.power" | "source.toughness" | "source.counters.<id>" | "player.life" | "player.resources.<id>.available" | "event.<field>" | "context.<field>")`
  - comparisons `== != < <= > >=`, `all`/`any`/`not`, `exists(selector_id)`, `has_status`, `has_counter`, `in_zone`, `is_token`, `card_kind`.
  - Unknown or malformed expressions fail validation; runtime unknown/error evaluates **false** (fail closed), consistent with current unknown conditions.
- **Limits:** `{per_turn: n, per_game: n, scope: "source" | "player"}`; reset `per_turn` at that player's start or at global turn start (explicit; see U-CM1). `once_per_turn: true` is shorthand. Track in the centralized limits ledger keyed by (limit owner seat, source instance or capability id, limit key). `extra_processing`/`extra_activation` decrement/reset specific ledger keys rather than separate flags.
- **Triggers during resolution:** events emitted while resolving an effect/trigger queue up and are drained at the next checkpoint (after state-based actions/elimination/victory), matching §5.5. APNAP ordering: active player first, then turn order; each player orders their own triggers (`order_triggers`), and optional triggers prompt for pay/decline. A player with multiple identical triggers still orders them explicitly; auto-resolve only when the order cannot matter or is mandated (implementation optimization must preserve replay determinism).
- **Triggered costs:** optional triggers with a `cost` become a `confirm`/`pay_cost` decision when they are next to resolve, not at collection. If declined, the trigger is simply removed without effect.

#### Timing/window model (options for U-CM1)

| Option | Description | Cost/risk | Recommendation |
| --- | --- | --- | --- |
| **A. Current P-05 baseline** | No stack, no priority; active player Development actions one at a time; Operations auto-trigger/resolve; out-of-turn decisions only blocking, trigger resolution, and effect choices. | Lowest complexity; already accepted and implemented; reactive play relies on Operations and triggers. | **Keep for Gen 1.** |
| **B. Named windows without stack** | Engine defines named windows (`start_phase`, `attack_declared`, `blockers_declared`, `end_phase`, etc.) and can pause for non-active player optional actions/Ops before continuing. Order resolves immediately per action; no LIFO response chain. | Medium; needs pending decision/window state and action gating; still avoids stack complexity. | **Reserve engine hooks** (`window` ids, `pass`/`pass_priority` action). Add only if design wants manual reactiveness beyond auto-Operations. |
| **C. Stack + priority** | Full LIFO spell/ability stack with response priority passes. | High: new action protocol, AI branching, UI, rules text, new Order card type; contradicts P-02/P-05. | **Do not build**; defer to U-11 post-slice. |

Implement `phase_started`/`phase_ended` windows and keep current checkpoint timing as the default; make the window type a field in events so B is additive later.

### 2.8 Composition nodes (modal, optional, conditional, delayed)

All nodes are ordinary typed effect nodes in the same AST; nesting depth and node count are capped by schema/lint.

```json
{"op": "if", "condition": {"exists": "friendly_infrastructure"}, "then": [/* effects */], "else": []}
{"op": "may", "chooser": "controller", "then": [/* effects */]}
{"op": "choose_one", "chooser": "controller", "prompt": "Choose one", "modes": [
  {"label": "Deal 2 damage", "effects": [...]},
  {"label": "Draw a card", "effects": [...]}
]}
{"op": "for_each", "selector": "friendly_units", "as": "unit", "effects": [...]}
{"op": "choose", "selector": {"zone": "hand", "controller": "self", "kinds": ["unit"], "count": {"min": 1, "max": 1}}, "store": "chosen_card", "reveal": false}
{"op": "schedule", "trigger": "turn_started", "relative_to": "controller", "delay": 1, "effects": [...]}
```

- `if`: condition evaluated at resolution; may contain any nodes. `else` optional.
- `may`: controller (or specified chooser) may skip the `then` block; optional effects should resolve as a no-op rather than illegal if declined. For optional triggers with costs, prefer the trigger-level `optional` + `cost` form so payment and target choice are part of the trigger decision.
- `choose_one`: modes may vary; modes are chosen on resolution unless U-CM9 decides "on play". Mode choice is a pending decision unless exactly one mode is legal/meaningful. Legal-action/UI enumeration should show mode labels, not just "resolve trigger".
- `for_each`: iterates over the selector's current legal objects deterministically (sorted seat/instance ids, or turn order for players); `as` binds a loop variable usable in selectors/expressions (e.g., damage equal to each object's power). `for_each` over "each opponent" uses the same mechanism. Batch/simultaneous semantics declared per op (`deal_damage` batch vs sequential).
- `choose`: pauses resolution with a pending decision and stores the chosen selection in the frame under `store` so later effects/selectors reference it (`{"ref": "chosen_card"}`). This is the model for hidden-zone choices, search, "discard a card", "choose a creature you control to sacrifice".
- `schedule`: creates a `delayed_effect` in state with an owner/controller, source reference, expiry (turn number/phase), visibility, and trigger condition (relative turn/phase or event filter). Examples: "at the start of your next turn, create a token"; "return it at end of turn"; "when that unit next attacks, draw a card". Delayed effects are checked at every window/event in deterministic creation order; one-shot delayed effects remove themselves. If the source left play, the delayed effect persists unless the effect says otherwise (standard "the effect stays" ruling; document clearly).

### 2.9 Continuous modifiers and derived state

Compute **derived state** from base definitions + instance state + active continuous effects at every checkpoint and after every state change that can affect queries (or lazily with caching; deterministic either way). Never mutate base stats for temporary/continuous modifiers.

Minimal effective layers (evaluated in order, each additive within its layer; timestamp asc, then instance id asc as tie-break):

1. **Base values** from card definition (+ library-defined base modifications such as "set base stats" only if ever adopted).
2. **Counters:** +1/+1 counters add to power/toughness; other counters expose named values for queries/hooks.
3. **Continuous stat modifiers** (`modify_stats` with `end_of_turn`, `start_of_next_turn`, `while_source_in_zone`, `permanent`) from static abilities, granted abilities, temp effects, and Doctrine auras.
4. **Capability flags / restrictions:** derived booleans/rules from static abilities, statuses, and library hooks (`can_attack`, `can_block`, `must_block`, `enters_ready`, `ignores_summoning_sickness`, `can_use_abilities`, damage modifiers for later). Combat and legal actions consult capability queries (`Query.can_attack(card)`, `Query.can_block(card, attacker)`) instead of reading flags directly.
5. **Granted abilities/keywords:** static/granted abilities contribute to the list of abilities a card currently has for trigger collection, activation, and aura evaluation. Granting a keyword is just granting its compiled ability spec(s). Avoid recursive dependency loops by evaluating grants from a snapshot of sources and forbidding a granted ability from creating new continuous sources that depend on themselves (or cap iterations deterministically; Phase 1 can restrict granted abilities to triggered/activated/stat/static with no self-referential grants).
6. **Cost modifiers** (if adopted later): base cost → additions/reductions → final cost, with floor 0; keep separate from effects.
7. **Damage / lethal:** `damage` marked vs effective toughness; state-based destruction at checkpoint. Deathtouch/indestructible-like effects would be capability flags/hooks later.

Duration expiry:
- `end_of_turn`: expires in End Phase cleanup.
- `start_of_next_turn` (relative to controller or target's controller): expiry at that player's next Start Phase (e.g., summoning-sick clearing is a built-in rule, not an effect).
- `while_source_in_zone`: expires immediately when source leaves that zone (the unified zone mover invalidates).
- `permanent`: remains while the card exists (zone-change persistence policy must be explicit; default for negative/counter-like effects: cleared when leaving battlefield unless the library definition says otherwise; for Gen 1, preserve existing accepted behavior for permanent stat boosts until designer revisits).
- Static Doctrine auras exist while owner alive (as today) but should use the same general static-ability engine with a `doctrine` source provider instead of a separate path in `StatEffects`.

Player-level continuous effects (e.g., "your maximum hand size +2", "opponents' units enter committed") belong in derived player/rule modifiers, even if few are exposed at launch.

### 2.10 Replacement and prevention effects

Current hard-coded replacements:
- Damage to player absorbed by Shield (`EffectExecutor.apply_damage_to_player`, also used by combat).
- Destruction replaced by exile when `exile_on_death` is set (`Checkpoint.destroy_nonleader`, `TurnFlow.destroy_or_sacrifice_leader`).
- Processing-zone capacity removal on leave (zone hook).

Proposed model (Phase 3, with selective Gen-1 hooks):

```json
{
  "kind": "replacement",
  "source_zone": "battlefield",
  "would": "card_destroyed",
  "applies_to": {"controller": "friendly", "kinds": ["unit"], "zone": "battlefield"},
  "condition": {},
  "optional": false,
  "replacement": [{"op": "move_card", "target": {"ref": "event.subject"}, "destination": "exile"}]
}
```

- "Would" events: `damage_dealt` (prevent/modify/redirect), `card_destroyed`, `card_entered_zone` (e.g., "enters with a counter" — can also be modeled as an enter replacement), `life_gained/lost`, `card_drawn`, `resource_gained`, `turn_started` (skip/extra), `attack_declared` etc.
- **Ordering rule must be defined before exposing multiple replacements to content:** affected player/controller chooses order (standard) or APNAP/timestamp; self-replacements ("instead") apply once to avoid infinite loops; deterministic cap and event for prevented/replaced.
- **Recommendation for Gen 1:** don't ship a general replacement framework yet. Keep Shield/Debt/Pin/exile-status as **closed library hooks** with explicit engine tests, and design the hook registration so a `replacement` ability kind can be added without changing the effect AST. If the new card set wants one or two "would be destroyed instead…" cards, implement the minimal `replacement` kind for `card_destroyed` + `damage_dealt` only. (U-CM12)

### 2.11 Zone movement and cleanup

One `ZoneMover.move(engine, instance_id, destination, options, events)` used by everything (play, deploy, process, destroy, sacrifice, discard, exile, blink, search, reanimate, delayed return, token removal, leader return).

Movement contract:
1. Determine owner/holder and current zone; remove from old zone; run **leave-zone hook** (Processing capacity loss + `processing_left`; battlefield: invalidate/drop temp effects sourced/targeted to it, remove statuses per cleanup policy; token leaving battlefield → remove from game, no Graveyard).
2. Determine destination state:
   - `hand`/`deck`: face down; clear combat/summoning/damage/statuses; counters cleared unless library says otherwise.
   - `graveyard`/`exile`: face up; clear combat/summoning/damage/statuses; counters cleared; leader tax applies only for battlefield→leader_zone on destruction/sacrifice; exile does not increase tax.
   - `battlefield`: face up; ready = true; summoning_sick = true unless `enter_options` says otherwise; damage 0; counters per effect; insert at owner's battlefield. **Enter hook** emits the right deploy/enter event (`unit_deployed`/`infrastructure_deployed`/`leader_deployed` or generic `permanent_entered` with reason: play/reanimate/blink).
   - `processing_zone`: face up; recorded processed faction; +1 capacity. Only Units normally; if effects allow others, rules explicitly define capacity grant (or forbid non-Unit entering by validation/effect).
   - `operation_zone`: face down (identity hidden), no trigger until later.
   - `leader_zone`: face up; leader instance pointer remains player.leader; tax increments only on destroy/sacrifice paths.
3. Emit zone events once, then queue triggers; callers do not emit duplicate deploy/enter events (today `exile_helper.emit_enter_battlefield` duplicates the deploy logic from `engine`/`card_play_actions`; consolidate).
4. Call `StatEffects`/derived-state recompute and run checkpoint at the right boundary.

"Enter state overrides" for reanimation/blink:
```json
{"enter_options": {"ready": true, "summoning_sick": true, "face_up": true, "reason": "reanimate", "grant_status": []}}
```
Blink = move to Exile then move back with `reason: "blink"`, preserving permanent stat effects per current §10.6a; tokens cease to exist instead of returning.

### 2.12 Combat

Keep current combat rules (P-06) and state machine. Only expose **capability hooks** now so future combat keywords are data, not engine rewrites:

- `Query.can_attack(card, target_player)`, `Query.can_block(card, attacker)`, `Query.must_block(card, attacker)`, `Query.combat_damage_modifier(...)` as derived-state queries. Today's `ready/committed/pinned/summoning_sick` checks move behind these queries.
- Blocks/permission: allow a future static ability to set `can_block_for_teammate` / `unblockable_by` flags; not needed now.
- Damage assignment hooks: future trample/excess-to-player/first-strike/deathtouch-like rules would modify the combat batch; reserve slots in the combat pipeline (`before_damage`, `assign_damage`, `after_damage`) rather than special-casing keywords inside `CombatActions`.
- Attacker/blocker events: implement `block_declared`/`unit_blocked`/`damage_dealt` emission if those triggers are wanted; there is no requirement to add new combat keywords for Gen 1. (U-CM3)

### 2.13 Resource and economy model

Keep the accepted baseline (P-01 + generic pool):
- Per-player per-resource `{capacity, available}` for five factions + `generic`; refresh to capacity at Start; no carry-over.
- Costs: generic portion payable by any faction resource or generic; colored pips only by their faction; exact payment validation; default payment generic-first then faction order, player can choose allocation.
- Processing: Unit from hand during Development once per turn; +1 capacity in faction (dual chooses one); leaving removes it.
- Debt: player-level library counter; Start Phase payment from primary-faction available resources after refresh. Unpaid forgiveness is current Proposed implementation choice (I-48); make it configurable in library hook data so carryover can be tested without engine changes.
- Shield: player-level library counter absorbing damage to player; `lose_life` bypasses; persists until consumed.

Generalizations to support richer design without changing the accepted model:
- `cost` component list (Section 2.6) so "pay 2 life", "sacrifice a unit", "commit this" are real costs rather than effect hacks.
- Resource **hooks**: `resource_capacity_gained`, `resource_spent` events; capacity-gain scope can target any player (e.g., "each player gains 1 generic capacity"), not only actor. Today most effects implicitly target the actor; Selector-based `player` parameter fixes this.
- Temporary resources / delayed resource gain: express via `gain_resource` (available only) and `schedule`; avoid adding new pool kinds unless a set demands it.
- Cost modifiers / alternative costs: **reserve**; not in Gen-1 core subset.
- Do not hard-code faction identity into resources beyond ids: generic is not a faction and never a pip; any card's effects may touch any resource id.

### 2.14 Determinism, randomness, ordering

- All randomness uses the engine-owned `DeterministicRng` seeded from match seed; no global RNG/time/frame APIs (`tests/unit/architecture/seeded_randomness_test.gd`). Keep `rng_state` in canonical state.
- Randomness operations (closed, explicit): `shuffle_deck(player)`, `discard_random(player, count)`, `random_select(selector, count)` (searches/steals from hidden zones), random order for deck top/bottom. Each consumes RNG in a documented order (draw one integer per selection/shuffle step) and emits an event; result is part of replay.
- **Stable iteration order everywhere:** prefer sorted instance ids / explicit zone order arrays / seat order / turn order; never rely on dictionary insertion order for rules-relevant loops. Distinctly sort simultaneous targets when rules do not say "turn order starting with active player"; `each` on players uses turn order from active player.
- **Timestamps:** monotonically increasing `next_timestamp` assigned when continuous/temporary/delayed entries are created; ties broken by stable id. Derived-state layer evaluation is deterministic.
- **Decisions and auto-resolution:** deterministic option order; auto-resolve only when exactly one legal option or choice is mandated; log auto-choices as events. Stale decisions rejected with no mutation.
- **Event logs** carry `seq`, `type`, actor, turn, phase, payload (already canonicalized). Add decision events (`decision_pending`, `decision_resolved`) with public-safe payloads; hidden option identities never go in public events.
- Replays include initial setup, seed, action sequence (including `answer_decision` responses); state hash + event log hash remain the golden regression oracle. Add a content/definition hash to replays so card data changes don't silently alter replay meaning.

### 2.15 Library mechanics and keyword rules (Tier B)

**Library mechanics** are named data definitions built on Tier A primitives plus, at most, a registered rule hook. Examples:

| Library mechanic | Built from | Rule hook (if any) |
| --- | --- | --- |
| Token | `create_token` + token definition (`tokens.json`), `is_token` instance flag | Token leaving battlefield is removed from game (built-in zone rule). |
| Shield | player counter `shield`; `add_counter`/`remove_counter` | Damage-to-player replacement: absorb up to Shield value. |
| Debt | player counter `debt`; `add_counter` | Start Phase payment hook after refresh; configurable forgiveness/carryover. |
| Pin | status `pinned` on card; `add_status` | `can_attack`/`can_block` false; clears at controller's next Start Phase and on leaving battlefield. |
| Named card counters | `counters` map; `add_counter`; +1/+1 modifiers in derived state | Cleanup on zone change (default cleared); player counters persist. |
| Status/condition packages | `statuses` map + derived queries/capability flags | Registered hook if the status changes base rules (e.g., "cannot be blocked", "doesn't ready"). |

**Keywords**:
- A keyword is a **named, parameterized ability template** in `keywords.json` (generation-scoped data) with:
  - `id`, display `name`, `parameters` (e.g., `amount` integer with bounds, or typed parameters `N`, `cost`, `mode`),
  - `description`/reminder text template with parameter placeholders,
  - `abilities`: one or more ability specs (static/triggered/activated) compiled through the **same** pipeline as hand-authored card abilities,
  - optional cost-model metadata (`cost_points_per_ability`/per parameter) or derived from expanded specs.
- **No faction-exclusive keywords:** the engine never attaches keywords to factions; faction tags on keyword definitions are catalog/design metadata only. Any card/Leader/Token of any faction may reference any keyword template if the set's design wants it (e.g., an Industry card using a Military-origin combat keyword is allowed). Faction identity comes from which mechanics, payoffs, and enablers a faction combines, not ownership of vocabulary.
- **Keywords combine mechanics; they do not add bespoke ops.** The expanded abilities must use only Tier A ops/selectors/conditions. If a keyword needs a new op/hook, that primitive is promoted and tested generically with its own unit tests and cost weight; the keyword then becomes a thin template.
- **Composition rules (Proposed):** keyword templates may contain static, triggered, and activated abilities; max 2 abilities and max depth 1 composite node unless designer approves; keyword parameters may feed amounts/selectors/counts but not arbitrary op names; keywords may be referenced inside `grant_keyword`/`grant_ability` on other cards (e.g., an aura grants Overclock 1). Keyword expansion happens once at content compile time into immutable ability specs; runtime never parses keyword text.
- **Card-facing rules text** must be generated from or checked against keyword/template data where practical (existing `rules_text` is authored copy; keep a lint/warn if it omits a referenced keyword name/description, and a test that the compiled text matches the template's rendered description).
- **Keyword granularity:** keywords may be parameterized templates or just named composite abilities without parameters (e.g., a fixed triggered ability). Prefer parameterized templates for reusable numeric mechanics and plain named abilities for one-off shared patterns.

Examples:
- Existing Gen-1 keywords (`Overclock`, `Retrofit`, `Salvage`, `Formation`, …) all fit as templates: triggered/activated/static abilities with `{amount}` in amounts/selectors and a fixed or parameterized cost.
- New mechanics expressible without any engine change once Tier A is in place:
  - "**Bulwark N** — Whenever this blocks, gain N Shield." (triggered `block_declared` + `add_counter` player)
  - "**Bounty N** — When this is destroyed, each opponent draws… / gains N Debt." (triggered `unit_destroyed`, owner-scoped, `add_counter` debt)
  - "**Rally N** — At the start of your turn, if you control N+ units, draw a card." (triggered `turn_started` + `if` count condition + `draw_cards`)
  - "**Conscript N** — Development: Pay 1 generic: create N 1/1 Recruit tokens (once each turn)." (activated + cost + `create_token`)
  - "**Mobilize** — Whenever you attack, choose one: friendly units get +1/+1 until end of turn; or target opposing unit gets -1/-1 until end of turn." (triggered + `choose_one` + selectors)

### 2.16 Future / reserved capabilities (Tier C) — optional, with risk notes

| Capability | Why reserve | Complexity / risk / YAGNI |
| --- | --- | --- |
| Stack / priority / Order cards (U-11) | Future interactivity | High rules + UI + AI + protocol cost; contradicts P-02/P-05. Keep window hooks; do not build. |
| Full replacement stack + prevention + redirection | Rich damage/death systems | Ordering/dependency ambiguity, infinite-loop guards, huge rules burden. Build selective hook model first (2.10). |
| Attachments/equipment relation | Equipment/infrastructure mods | Needs move/cleanup/trigger semantics for attached cards + UI; reserve instance relation fields only. |
| Control change | Steal/bribe themes | Complex with Leaders/Doctrines, owner vs controller zones/hand, summoning sickness; reserve `controller_seat` separation (already present). |
| Copy/transform/meld/multi-face | Identity tricks | Definition-swap/hash/replay/view complexity; avoid unless a set demands. |
| Alternate/additional costs, cost discounts | Deckbuilding depth | Interacts with cost model and payment UI; defer until base cost components proven. |
| Face-down battlefield cards (morph-like) | Hidden board info | New view redaction/reveal/simulation complexity; not Gen 1. |
| Reorder top / scry / peek-and-choose | Card selection depth | Needs hidden-info decisions/reveal policy; implement `choose` + `search_deck` + `reveal` first; reorder reserved. |
| Multi-player simultaneous choices / distributed damage | Complex cards | UI + decision protocol complexity; `distribute` reserved. |
| Team-shared resources or default teammate blocking | Team variants | Contradicts E-16/E-17 defaults; require designer reopening. |
| Planes/positioning/lanes | Non-goal | Do not build. |
| Campaign/meta systems | Non-goal | Not engine mechanics. |

---

## 3. Schema, engine architecture, and phasing

### 3.1 Minimal uniform primitives (highest leverage first)

1. **Selector** (Section 2.5). Replaces `target_scope` + `restrictions` + positional target indices. Unlocks filtered targets, multi-target, chooser variety, hidden-zone selection, global/permanent semantics uniformly. Also unify static-aura matching (`StatEffects.scope_matches_static` should call the same selector resolver) — one definition of "friendly unit".
2. **Composable AST + expression/condition grammar** (2.7/2.8). Unlocks conditional, optional, modal, scaling, delayed cards with a bounded vocabulary.
3. **Resumable resolution frame + generic pending decisions** (2.2). Unlocks any effect that needs a choice mid-resolution. Must be serializable state; do not use GDScript closures/lambdas for continuations.
4. **Unified `ZoneMover` + derived-state recompute + generic counters/statuses** (2.3/2.9/2.11). Eliminates duplicated cleanup, makes triggers consistent, enables counters/auras/status hooks and future attachments (as a relation) safely.
5. **Cost components + limits ledger** (2.6/2.7). Unlocks real costs and clean once-per-turn/per-game design.
6. **Vocabulary registry** (3.4). A single data source for ops/events/selectors/filters/conditions/composition/limits with per-entry schema fragments, parameter specs, cost weights, and documentation/reminder templates. Schema, validator, engine dispatch, cost model, scenario probe, AI scoring, and docs all read from it.

Nice-to-have but not leverage points: new zones, combat keyword implementations, replacement framework, alternate costs, attachments. Keep them out of the critical path.

### 3.2 Proposed schema shape

Illustrative schema conventions (not implemented; `schema_version` would bump):

- A **card** holds: identity/metadata (`id`, `name`, `generation`, `factions`, `type`, `tier`, `cost`, `stats`, `rules_text`, `flavor_text`, `tags`), optional `keywords` refs, and `abilities: [AbilitySpec]`. **Do not** flatten Directives/Operations into card-level fields; a Directive is simply a card with `play_effects` or a single ability resolved on play (compile from the same `AbilitySpec`), and an Operation is a card with one or more triggered abilities active while in `operation_zone`.
- An **ability** (`AbilitySpec`) is one uniform object; kind-specific field sets are validated by a discriminated union on `kind`:

```json
{
  "kind": "triggered | activated | static | replacement",
  "name": "optional label",
  "source_zone": "battlefield | graveyard | hand | exile | leader_zone | operation_zone | doctrine",
  "timing": "development | combat | any | <named window>",
  "trigger": "<event id>",
  "event_filter": { /* condition expression on event fields */ },
  "condition": { /* condition expression */ },
  "optional": false,
  "cost": [ { "type": "resources", "generic": 0, "pips": {"industry": 1} } ],
  "limits": {"per_turn": 1, "per_game": null},
  "selectors": {"<slot>": { /* Selector */ }},
  "effects": [ /* EffectNode[] */ ]
}
```

  - `once_per_turn: true` is accepted as shorthand for `limits.per_turn = 1`.
  - Legacy `{generic, pips}` base cost shapes remain valid where a resource cost is expected; new authored content should use the component list.
  - `selectors` are declared once per ability/effect scope and referenced by id from ops and composite nodes; bindings from `for_each`/`choose` (`{"ref": "chosen_card"}`, `{"ref": "event.subject"}`, `{"ref": "source"}`) are resolved at runtime.

- An **effect node** is either a composite (`op` in the closed set `if`, `may`, `choose_one`, `for_each`, `choose`, `schedule`) or an atomic op (`op` from the vocabulary). Each atomic op has an explicit parameter schema in the registry; `additionalProperties: false`; required fields enforced per op. No `custom` op in authored content; a named handler registry is only for reviewed engine features and must be documented + tested like any op.

- **Keywords** (`keywords.json`): `{id, name, generation, description, parameters[], abilities: [AbilitySpec with {param} placeholders]}`. Expansion uses a generic placeholder substitution (only in numeric/selector/string fields marked parameterized, not structural field names). Cost model metadata attaches to keyword id + per-parameter weights, or is derived from expanded abilities.

- **Tokens**: existing token definition shape (`id`, `name`, `factions`, `stats`, `abilities?`, `rules_text?`); token abilities compile through the same `AbilitySpec` pipeline.

- **Doctrine**: `persistent_effect` becomes `static_abilities: [AbilitySpec kind=static]` (or one static AbilitySpec with multiple effects) + `activated_ability` as a normal activated AbilitySpec with `source_zone: "doctrine"` and `timing`. No separate ad hoc fields (`cost`/`effects` flattened) at runtime.

- **Definition vs instance**: compiled content registry keyed by id (`ContentDB` → immutable compiled specs). Game state stores only instance state (2.3). `content_hash` included in snapshots/replays. This is an Implementation choice with a migration (old `to_dict` state changes; replay hash updates).

### 3.3 Concrete JSON sketches (illustrative target vocabulary)

The sketches below show the **proposed** schema shape. They are intentionally concise ability fragments, not full card files.

**Sketch 1 — "When X, pay Y to do Z" (optional triggered ability with cost and targets):**
"When a friendly non-token unit is destroyed, you may pay 1 Industry. If you do, gain 1 Shield and draw a card."

```json
{
  "kind": "triggered",
  "name": "Retention Plan",
  "source_zone": "battlefield",
  "trigger": "unit_destroyed",
  "event_filter": {"all": [
    {"field": "subject.controller", "eq": "friendly"},
    {"field": "subject.token", "eq": false},
    {"field": "subject.instance_id", "not_eq": "source"}
  ]},
  "optional": true,
  "cost": [{"type": "resources", "generic": 0, "pips": {"industry": 1}}],
  "limits": {"per_turn": 1},
  "effects": [
    {"op": "add_counter", "target": {"ref": "self_player"}, "counter": "shield", "amount": 1},
    {"op": "draw_cards", "player": {"ref": "self_player"}, "count": 1}
  ]
}
```

**Sketch 2 — activated ability with non-resource costs and a filter:**
"Development, once each turn: Sacrifice another friendly unit and commit this card: draw a card."

```json
{
  "kind": "activated",
  "name": "Recycle",
  "source_zone": "battlefield",
  "timing": "development",
  "cost": [
    {"type": "sacrifice", "selector": "other_friendly_unit"},
    {"type": "commit", "source": "self"}
  ],
  "limits": {"per_turn": 1},
  "selectors": {
    "other_friendly_unit": {
      "zone": "battlefield", "controller": "friendly", "kinds": ["unit"],
      "filters": {"other": true}, "count": {"min": 1, "max": 1}, "chooser": "controller"
    }
  },
  "effects": [{"op": "draw_cards", "player": {"ref": "self_player"}, "count": 1}]
}
```

**Sketch 3 — modal choice with targets inside modes:**
"Choose one — Deal 2 damage to target opposing unit; or draw a card and lose 1 life."

```json
{
  "kind": "triggered",
  "trigger": "turn_ended",
  "effects": [
    {
      "op": "choose_one",
      "chooser": "controller",
      "prompt": "Choose one",
      "modes": [
        {
          "label": "Deal 2 damage",
          "selectors": {
            "enemy": {"zone": "battlefield", "controller": "opposing", "kinds": ["unit", "leader"], "count": {"min": 1, "max": 1}}
          },
          "effects": [{"op": "deal_damage", "target": {"ref": "enemy"}, "amount": 2}]
        },
        {
          "label": "Draw and bleed",
          "effects": [
            {"op": "draw_cards", "player": {"ref": "self_player"}, "count": 1},
            {"op": "lose_life", "target": {"ref": "self_player"}, "amount": 1}
          ]
        }
      ]
    }
  ]
}
```

Note: if a mode has no legal target, it is not offered (or the mode is offered and resolves as no-op per U-CM9); by default exclude illegal modes from the decision options. Modes may declare local selectors as shown.

**Sketch 4 — delayed trigger:**
"At the start of your next turn, create a 1/1 Foundry Worker token."

```json
{
  "kind": "activated",
  "timing": "development",
  "cost": [{"type": "resources", "generic": 1, "pips": {}}],
  "limits": {"per_turn": 1},
  "effects": [
    {
      "op": "schedule",
      "relative_to": "controller",
      "trigger": "turn_started",
      "delay_turns": 1,
      "effects": [{"op": "create_token", "token": "tok_industry_worker", "count": 1}]
    }
  ]
}
```

**Sketch 5 — status/counter interactions and conditional:**
"Put a charge counter on target friendly Infrastructure. If it has 3 or more counters, sacrifice it and draw two cards." plus "Pin target opposing unit with power 3 or less."

```json
[
  {
    "op": "add_counter", "target": {"ref": "target_infra"}, "counter": "charge", "amount": 1
  },
  {
    "op": "if",
    "condition": {"compare": [{"ref": "target_infra.counters.charge"}, ">=", 3]},
    "then": [
      {"op": "sacrifice", "target": {"ref": "target_infra"}},
      {"op": "draw_cards", "player": {"ref": "self_player"}, "count": 2}
    ]
  }
]
```

**Sketch 6 — filtered target with per-target effect and scaling ("for each"):**
"Deal 1 damage to each opposing unit for each friendly Infrastructure you control."
"Target player sacrifices a creature of their choice with the greatest power."

```json
{
  "op": "for_each",
  "selector": {"zone": "battlefield", "controller": "opposing", "kinds": ["unit"], "all": true},
  "as": "enemy_unit",
  "effects": [
    {"op": "deal_damage", "target": {"ref": "enemy_unit"}, "amount": {"count": "friendly_infrastructures"}}
  ],
  "selectors": {
    "friendly_infrastructures": {"zone": "battlefield", "controller": "friendly", "kinds": ["infrastructure"], "all": true}
  }
}
```

```json
{
  "kind": "triggered",
  "trigger": "card_played",
  "event_filter": {"field": "subject.kind", "eq": "directive"},
  "effects": [
    {
      "op": "sacrifice",
      "target": {
        "zone": "battlefield", "controller": "opposing", "kinds": ["unit", "leader"],
        "filters": {"greatest_power": true},
        "count": {"min": 1, "max": 1}, "chooser": "opposing"
      }
    }
  ]
}
```

**Sketch 7 — zone movement / search / reanimation with enter overrides:**
"Search your deck for a Unit card, reveal it, put it into your hand, then shuffle."
"Return target Unit card from your graveyard to the battlefield under your control. It enters with a -1/-1 counter."

```json
[
  {"op": "search_deck", "player": {"ref": "self_player"},
   "selector": {"zone": "deck", "kinds": ["unit"], "count": {"min": 0, "max": 1}, "chooser": "controller", "reveal": true},
   "destination": "hand", "reveal": true, "shuffle": true}
]
```

```json
[
  {
    "op": "move_card",
    "target": {"zone": "graveyard", "controller": "friendly", "kinds": ["unit"], "count": {"min": 1, "max": 1}},
    "destination": "battlefield",
    "enter_options": {"ready": true, "summoning_sick": true, "reason": "reanimate"},
    "then": [
      {"op": "add_counter", "target": {"ref": "moved_card"}, "counter": "-1/-1", "amount": 1}
    ]
  }
]
```

**Sketch 8 — static aura and granted ability/keyword:**
"Other friendly Units get +1/+1."
"Friendly Units have Overclock 1." / "While this is on the battlefield, friendly Units you control have 'When this attacks, gain 1 Shield'."

```json
{
  "kind": "static",
  "source_zone": "battlefield",
  "effects": [
    {
      "op": "modify_stats",
      "target": {"zone": "battlefield", "controller": "friendly", "kinds": ["unit", "leader"], "filters": {"other": true}, "all": true},
      "power": 1, "toughness": 1, "duration": "while_source_in_zone"
    }
  ]
}
```

```json
{
  "kind": "static",
  "source_zone": "battlefield",
  "effects": [
    {
      "op": "grant_ability",
      "target": {"zone": "battlefield", "controller": "friendly", "kinds": ["unit"], "all": true},
      "duration": "while_source_in_zone",
      "ability": {
        "kind": "triggered",
        "trigger": "attack_declared",
        "event_filter": {"field": "subject.instance_id", "eq": "self"},
        "effects": [{"op": "add_counter", "target": {"ref": "self_player"}, "counter": "shield", "amount": 1}]
      }
    }
  ]
}
```

**Sketch 9 — replacement (Phase 3; illustrative only):**
"If a friendly non-token Unit would be destroyed, you may exile it instead."

```json
{
  "kind": "replacement",
  "source_zone": "battlefield",
  "would": "card_destroyed",
  "applies_to": {"zone": "battlefield", "controller": "friendly", "kinds": ["unit"], "filters": {"token": false}},
  "optional": true,
  "replacement": [
    {"op": "move_card", "target": {"ref": "event.subject"}, "destination": "exile", "reason": "replacement"}
  ]
}
```

**Sketch 10 — keyword template (generation data, no faction ownership):**
```json
{
  "id": "bulwark",
  "name": "Bulwark",
  "generation": "gen-01",
  "description": "Whenever this blocks, gain {amount} Shield.",
  "parameters": [{"name": "amount", "type": "int", "min": 1, "max": 5}],
  "abilities": [
    {
      "kind": "triggered",
      "trigger": "block_declared",
      "event_filter": {"field": "subject.instance_id", "eq": "self"},
      "effects": [{"op": "add_counter", "target": {"ref": "self_player"}, "counter": "shield", "amount": "{amount}"}]
    }
  ],
  "tags": ["keyword"]
}
```

Note the `subject` binding: trigger events must expose a consistent `event.subject` (the card or player the event is about) and `self`/`source` binding in `event_filter`/`effects`. Define this event context contract once (see 3.5) instead of ad hoc context keys per call site.

### 3.4 Validation and closed-vocabulary governance

**Single registry** (Implementation choice; e.g., `data/vocab/core.json` or typed GDScript table used to generate JSON Schema fragments and Python/tooling tables):
- entries for `effect_ops` (params with types/bounds/required, allowed target kinds, cost weight, scenario-probe template),
- `composite_ops`, `trigger_events` (with context fields), `selectors`/`filters`, `conditions`/expressions, `durations`, `limit scopes`, `cost_types`, `statuses`/`counters` hooks,
- `keywords` reference op/trigger ids symbolically.

Validation layers:
1. **JSON Schema structural validation** (draft 2020-12): per-op/per-node `oneOf` discriminated unions; `additionalProperties: false`; enum values generated from the registry; bounds/depth caps.
2. **Semantic validator** (`tools/validate_content.py` + Godot compiler): every referenced op/event/selector/condition/duration exists; selectors are compatible with target zones/kinds (e.g., `destroy_permanent` cannot target a hand card; `move_card` destination/entry options valid); source zones legal for card type; keyword parameter placeholders legal and substituted; keyword templates compile; `create_token` ids exist; `grant_ability` nested specs validate; costs valid for card factions (pips only on definition's factions; `generic` never a pip); limits sane; no unknown conditions; `custom` handler id registered with engine test coverage; complexity budget (max nodes, max selector count, max modes, max `for_each` nesting, max targets) enforced.
3. **Engine compiler** repeats semantic checks and fails fast; runtime fails closed (unknown op/trigger/condition/cost/selector → reject/illegal/false; never silently no-op), with stable error codes/logged diagnostic.
4. **Coverage checks:**
   - cost model (`tools/card_cost.py`): every op/trigger/selector/filter has a weight or an explicit "unpriced content is rejected" policy; every card/ability cost validates; keyword template costs cover parameters.
   - scenario probe (`ScenarioProbe`): at least one deterministic synthetic scenario per registered op, trigger event emission, selector relation/filter, composite node, condition form, limit, cost type, decision kind, status/counter hook. CI fails if a registered vocabulary item has zero probe/unit coverage.
   - schema fixtures: valid + expected-invalid fixture per op/composite/selector/condition and keyword misuse.
   - rules docs: vocabulary registry generates or cross-checks the effect/trigger/scope reference tables in `GAME_RULES.md`/`docs/CARD_SYSTEM.md` (or a generated appendix linked from them) to prevent doc drift.
5. **No silent aliases:** legacy op names (e.g., `deal_damage_to_player`, `pin_unit`, `reclaim_processed`, `discard_random`) compile to canonical ops; their old spellings are only accepted in legacy content migrations and are listed in a deprecation table with tests.

### 3.5 Engine module architecture (proposed; Implementation choices)

Keep `src/core` headless, deterministic, typed GDScript, no UI/net imports (existing architecture tests). Replace the sprawl of helper scripts with cohesive modules (names illustrative):

| Module | Responsibility | Notes |
| --- | --- | --- |
| `GameState` | Canonical serializable state (2.3). | Only state; no rule logic beyond simple getters/lookup. Canonicalization/hash unchanged in style. |
| `ContentRegistry` (in `src/content`, injected into core) | Immutable compiled definitions: cards, leaders, doctrines, tokens, keywords; vocabulary metadata. | Core receives plain compiled data/ids; core never loads files. |
| `DecisionManager` + `LegalActions` | Opens/validates pending decisions; enumerates legal responses per decision/action; maps typed actions to validation. | All decisions have stable kinds/validators; auto-resolve trivial; PlayerView projections. |
| `TurnFlow` / `WindowManager` | Phase/step flow, named windows/checkpoints, start/end resets (refresh, debt hook, ready/status expiry, damage clear, limits reset), victory/elimination. | Keep existing phase order. Windows are ids even before any non-active choices exist. |
| `ResolutionEngine` | Pushes/executes/resumes resolution frames, runs effect AST, triggers checkpoints, schedules delayed effects. | Deterministic loop; no GDScript recursion into triggers; serialize frames as plain data. |
| `SelectorResolver` + `ExpressionEvaluator` | Candidate enumeration from state/view; filter/relation/chooser; expression/condition evaluation (fail closed). | Shared by effects, triggers, static auras, legal actions, AI hints. |
| `CostManager` | Cost component validation/payment; payment plans/defaults; affordability; payment choice. | Reuses existing `_validate_payment` semantics for resource components. |
| `ZoneMover` | Single move API with leave/enter hooks, cleanup, state overrides, token rules, processing capacity, leader tax, event emission. | All ops/callers use it. Eliminates duplicated logic in `Checkpoint`, `ExileHelper`, `ProcessedEffects`, `TurnFlow`, `CardPlayActions`. |
| `DerivedState` (evolve `StatEffects`) | Recomputes effective stats, counters, capabilities, granted abilities, player/rule modifiers from base + continuous effects + counters; timestamps; cleanup on source leave. | Queried by combat, legal actions, effects, UI via view. |
| `TriggerEngine` | Event queue, trigger collection from all functioning zones/sources (battlefield, Graveyard, hand, Exile, Leader Zone, Doctrine, Operation Zone), filtering, APNAP/order, optional/cost decisions, deferred combat promotion. | Emits/consumes structured event contexts (`subject`, `controller`, `source`, `amount`, `turn`, etc.). |
| `HookRegistry` | Small closed rule hooks for library mechanics (Shield absorb, Debt collection, status capability restrictions, enter/leave modifications, replacement hooks later). | Each hook has generic unit tests; not a per-card handler. |
| `CombatActions` | Existing combat on top of `DerivedState` queries and `ZoneMover`. | Add capability hooks; avoid new keywords now. |
| `GameEngine` | Public action API: validate/submit, action→handler dispatch, event logging, serialization, clock. | Thin facade; stable action types. |
| `PlayerView` | Projection: public + own private + redacted decisions/events; strip `seed` and definition bloat; include content hash/version metadata as appropriate. | Same view for AI and network. |

Resolution loop details:
- **Event context contract:** Every emitted event carries `{event_id, type, actor_seat, subject: {kind: card|player, instance_id|seat, ...}, card_id?, controller_seat?, source_instance_id?, context: {...}}` plus event-specific fields. Triggers/conditions use named context fields (`event.subject`, `event.amount`, `event.source`). This replaces ad hoc per-call dict keys and makes filters composable/validated.
- **Checkpoints:** After each atomic effect/resolution step (and at combat damage batch boundaries), run: (1) derived-state recompute, (2) state-based cleanup (lethal damage `>= toughness`, toughness `<= 0`; destruction via `ZoneMover`; token vanish), (3) elimination/victory checks, (4) queue triggers from emitted events, (5) if triggers pending, resolve next APNAP trigger (open decisions as needed), (6) expire durations/limits at phase boundaries. Do not interleave checkpoints inside an atomic effect's own steps except where the rules require instantaneous state-based actions; batch cleanly to keep replays deterministic.
- **No partial payment on failed resolution:** Costs paid before pushing frame. If all targets become illegal before resolution, the effect/trigger behaves per rules: for played cards/activated abilities, no legal targets should have prevented the action (or fizzle per §10.1); for triggers, fizzle ignoring illegal targets; for modal `choose_one`, modes with no legal targets are not offered (default; see U-CM9). Payment is never refunded because of fizzle (standard TCG behavior; document in rules).
- **`for_each`/`each`:** Each iteration resolves with the same frame context plus loop binding; triggers produced are queued and resolved after the sequence/batch completes unless the op is declared per-step. For simultaneous ops (e.g., mass damage), apply all changes first, then one checkpoint. Declare this per composite/op in the registry, not per card.

### 3.6 Determinism, replay, PlayerView, AI/sim/UI implications

- **Determinism:** Keep `DeterministicRng`; add RNG-consuming ops to registry with documented draw order. Stable ordering: sorted instance ids for all candidate sets; seat order for players; explicit zone order; timestamps for continuous effects/delayed effects/replacements. No dictionary-order-dependent loops. Canonical hash covers state incl. resolution frames/delayed effects/limits; decisions and auto-resolutions are recorded in logs.
- **Replay/versioning:** Replays include content/definition hash (new) so a card data edit cannot silently change replay outcomes; old replay fixtures need hash update as part of migration. Keep golden replay tests and event-log hash. Store frames/decisions as canonical JSON.
- **PlayerView:**
  - Remove `seed` from seat views (especially network); keep seed only in match setup/host/debug snapshot outside views.
  - Project decisions with viewer-specific options/visibility; never leak hidden hand/deck/face-down Operation identities via prompts, option ordering, counts, or source labels. Public events must not include hidden `card_id`s unless revealed.
  - Project card instances without copying full definitions: send `card_id` + instance state + derived public fields (effective stats/counters/statuses/derived text), so payloads stay small and definitions are not versioned per instance. Instances in hidden zones are only `{instance_id?}` counts or opaque refs; own hand includes identities.
  - Include derived/effective info the UI needs (effective power/toughness, keywords/ability summaries, status/counter labels, pending decision options with labels) so UI stays rules-free. Do not make UI recompute derived state.
- **AI:** AI gets only `PlayerView` + legal responses/legal actions. For large decision spaces, expose structured `legal_responses(decision)` rather than enumerating all combinations; the engine should ensure enumerable small sets, and for `choose` from many cards use option lists + scoring helpers (AI picks an index). Keep deterministic tie-breaking. Bots should not see hidden option identities.
- **UI action protocol:**
  - Card play/activation actions with selectors require selecting targets before submitting (and mode if mode-on-play is chosen by U-CM9). UI builds selections from legal option payloads; does not compute legality.
  - Generic decision modal handles `choose_cards`, `choose_players`, `choose_mode`, `confirm`, `pay_cost`, etc., with cancel disabled when mandatory (`optional: false`), and supports minimizing like existing trigger/block dialogs.
  - Payment modal remains only for resource cost components where multiple pools are legal; non-resource cost selectors are chosen via normal target/decision UI.
  - Trigger/optional-cost prompts show source, ability name, cost, and effect summary from view data; never require the player to know hidden info opponents don't have.
  - Combat staging/confirmation (I-46) and blocker-order modal stay; move their hard-coded action names into the action/decision catalogue.
- **Simulation:** Deterministic batch runner unchanged conceptually; scenario probe must synthesize card definitions exercising every vocabulary entry; balance metrics need per-vocabulary usage counters (trigger fired, decision kind, status applied) to see whether new mechanics are actually used.

### 3.7 Testing strategy

- **Vocabulary conformance suite:** one test file (or data-driven cases) per registry category:
  - each atomic op: happy path + invalid target/param (no mutation) + event payload;
  - each composite node: normal, empty set, illegal mode exclusion, nested cap;
  - each trigger event: emitted when expected, APNAP ordering, filter/condition pass/fail, once-per-turn/per-game limits, source-zone behavior, fizzle/optional-cost decline;
  - each selector relation/filter/chooser: candidate enumeration matches view-visible info; hidden zone chooser leakage tests;
  - each cost component: affordability, atomic failure, payment choice, no partial payment;
  - each status/counter library hook: cleanup on zone change/turn end/source leave, view projection, probe coverage;
  - each decision kind: legal response enumeration, stale/duplicate/out-of-turn rejection without mutation, PlayerView redaction, AI response via legal responses only;
  - delayed effects: due window firing, expiry, source leaving, ordering, visibility;
  - replacement hooks (when added): ordering, optional decline, loop guard.
- **Scenario probe registry coverage gate:** fail CI when any registered op/trigger/selector/condition/composite/cost/decision kind has no scenario-probe entry or test mapping.
- **Determinism tests:** same seed+actions → same state hash/events; random-op draw order locked; fuzz random legal games incl. decisions; golden replays updated intentionally with content hash; clone/equality invariants (deep clone, serialize/deserialize round-trip mid-decision).
- **Hidden-information leak tests:** serialize seat views and scan for opponent hand/deck/face-down identities and `seed`; decision prompts/options included.
- **Keyword tests:** every keyword expands to a schema-valid ability, its rendered description matches template + params, and its expanded behavior has at least the scenario probe coverage of the ops it uses. Any keyword used by a card must have explicit tests (via probe or unit test).
- **Content validation tests:** valid/invalid fixtures for each op/composite/selector/condition/keyword/cost; cost model rejects unpriced ops; rules-text sync check.

### 3.8 Phasing and migration

Do not rewrite everything before the designer confirms the core decisions in Section 4. The existing engine is a useful oracle/regression fixture; the new content set is a clean start, so the schema/interpreter cut-over can be deliberate.

| Phase | Scope | Exit criteria |
| --- | --- | --- |
| **0. Freeze vocabulary & decisions** | Resolve U-CM1/3/5/6/7/8/9/12 with designer recommendations; write registry (`data/vocab/*`) and schema v-next draft; list Gen-1 allowed ops/composites/costs/events. | Registry reviewed; decisions logged in `DECISIONS.md`; schema fixtures drafted; no engine code churn yet. |
| **1. Uniform data & interpreter foundation** | New instance/definition split; `SelectorResolver` (+filters, chooser, multi-target); Expression/Condition evaluator; ability spec union; `ZoneMover`; `DecisionManager` + resumable frames; composite `if/may/choose_one/for_each/choose`; generic `answer_decision`; expanded event context; registry-driven schema validation + dispatch; derived state for stats/capabilities/counters/statuses/limits. | All legacy ops expressible via new pipeline (aliases); selector/decision/composition/zone tests green; replay/hash tests updated; old content passes via compiler if kept as fixture. |
| **2. Gen-1 capability completion** | Cost components (commit/sacrifice/discard/life/counter); schedule/delayed effects; generic counters/statuses + Shield/Debt/Pin hooks; static aura/grant ability/keyword expansion; limit ledger; search/reveal + chosen discard decisions; full PlayerView projection; AI/UI generic decision adapter; cost-model + scenario-probe registry coverage. | Gen-1 recommended subset (4.3) fully tested; probe covers every registry entry; UI/AI can answer all decision kinds; no bespoke per-card handlers. |
| **3. Selective richness (if set/design demands)** | Replacement kind (would-destroy/would-damage), attachments relation, graveyard/exile static/activated sources, cost modifiers, reorder/scry, combat capability keywords, opponent-choice/global-per-player patterns. | Each feature gated by designer/agent decision + tests + probe; content uses them only with budget. |
| **4. Reserved** | Stack/windows (if U-CM1 reopens), control change, transform/copy, alternate costs, multi-face/face-down battlefield, team resources. | Explicit future decision; not in Gen-1 implementation. |

Implementation notes for next agents:
- Prefer **additive new modules + new schema version** over patching bespoke switches in `EffectExecutor`; retire `src/core/action/action_protocol.gd` and `src/core/resources/*_system.gd` stubs or clearly mark them obsolete so they are not mistaken for live code.
- Keep current validated action protocol semantics (atomic rejection, stable error codes, canonical hashing, event log). Changing action types is cheap while UI/AI are adapted; changing determinism/replay discipline is not.
- As soon as the registry exists, make `tools/validate_content.py`, `tools/card_cost.py`, the Godot compiler, `ScenarioProbe`, `LegalActions`, and `PlayerView` all consume it; drift between enum lists is currently a real maintenance risk.

---

## 4. Proposed and Unresolved decisions, and Gen-1 priority subset

Decision IDs below are local to this spike (`CM-*`) and should be folded into `DECISIONS.md` when accepted. **Proposed** = concrete recommendation; **Unresolved** = designer input needed.

### 4.1 Proposed (agent-recommended; not designer-established)

| ID | Proposal | Rationale / notes |
| --- | --- | --- |
| CM-P1 | Adopt the Tier A/B/C layering and the five uniform primitives (Selector, composable AST + condition/expression grammar, resumable decision protocol, unified ZoneMover + derived state + generic counters/statuses, cost components + limits ledger). | Maximizes design space with a small closed vocabulary; eliminates per-card engine edits; keeps determinism and validation. |
| CM-P2 | Implement one uniform `AbilitySpec` kind set (`activated`, `triggered`, `static`, `replacement` reserved) for cards, Leaders, Doctrines, tokens, keywords, and Operations; remove per-card-type flattening. | Fixes the single largest schema awkwardness; keyword and card abilities share one compiler/interpreter. |
| CM-P3 | Keep P-05 Gen-1 timing (no stack, no general priority, auto Operations, APNAP + player-chosen trigger order); add named windows/checkpoints internally and reserve `pass_priority`/window action hooks for a later option B. | Honors accepted baseline while preventing a rewrite if reaction windows are ever wanted. |
| CM-P4 | Keep target/mode choice before paying costs for played cards and activated abilities; optional triggered costs are offered at trigger resolution. | Matches current GAME_RULES §10.1/9.3 and avoids retroactive payment weirdness; couples with decision frames. |
| CM-P5 | Convert hard-coded mechanics into library definitions + closed hooks: Shield/Debt/Pin, tokens, +1/+1 and named counters, statuses. Processing stays a core zone hook; Leader tax stays explicit (accepted P-07). | Keeps engine generic; new statuses/counters need no interpreter edits; old mechanics stay behaviorally identical. |
| CM-P6 | Keep the accepted resource model (five colored pools + generic, refresh/no carryover, capacity/available, exact payment); generalize cost to component lists; keep Debt forgiveness configurable via library hook pending U-16. | No designer reopening of P-01; unlocks design affordances without changing economy rules. |
| CM-P7 | Definitions live in registry keyed by id; instances store only state + `card_id`; `content_hash` in replay/snapshot; remove `seed` from seat views; project derived fields to UI/AI. | State/view size, replay stability, hidden-info hygiene. |
| CM-P8 | Keywords are generation-scoped parameterized ability templates compiled through the same pipeline; any faction may use any keyword; formula: templates combine Tier A mechanics only; max 2 abilities / bounded nesting unless designed otherwise. | Satisfies "no faction-exclusive keyword mechanics" and keeps keywords compositional. |
| CM-P9 | Generic pending-decision protocol with per-seat projection, auto-resolving trivial choices, and serializable resolution frames; typed actions for hot-path verbs, generic `answer_decision` for effect choices. | Enables modal/optional/hidden-zone/delayed patterns; keeps AI/UI/network on one validated path. |
| CM-P10 | Registry-driven validation: per-op schema shapes, semantic checks, cost-weight coverage, scenario-probe coverage gate, invalid fixtures per vocabulary entry. | Prevents schema/engine/cost-model/documentation drift. (Implementation choice.) |

### 4.2 Unresolved designer decisions

| ID | Question | Why it matters | Recommendation / temporary assumption | Stage |
| --- | --- | --- | --- | --- |
| **U-CM1** | Should new Gen-1 keep P-05 (no stack, auto Operations, no manual priority) or add explicit reaction/priority windows (option B)? | Determines timing rules, UI prompts, AI branching, rules text complexity, and whether Players can act on opponents' turns beyond Operations. | **Keep P-05 for Gen 1**; build named windows internally so option B is additive. Temporary assumption: current baseline. | Before Phase 1 freeze |
| **U-CM2** | Semantics of "once each turn" for triggered abilities: once per global player-turn (current) or once per controller's turn cycle? Should trivial auto-choices be logged? | Affects card wording/power and limits ledger design. | Keep current global-turn semantics, document it; auto-resolve only when exactly one legal response and log event. | Phase 1 (limits) |
| **U-CM3** | Combat complexity budget: keep current combat (attack players, blockers, lethal-first ordering, simultaneous damage, summoning sickness, commit) and only add capability hooks, or add combat keywords (evasion, first strike, trample, etc.) in Gen 1? | Combat keywords add rules/UI/AI burden and can dominate faction identity if added too early. | Keep base combat; expose capability hooks; add at most 1–2 simple keyword packages if the new set design demands and budget allows. | Phase 2/3 content freeze |
| **U-CM4** | Any changes to the resource model (e.g., separate temporary mana, extra resource pools, resource-producing activated abilities, different Debt carryover)? | Resource model shapes every card cost and balance. | Keep P-01 + generic + processing unchanged; allow resource ops to target any player; no new pools in Gen 1. | Phase 0/2 |
| **U-CM5** | Zone set: keep the eight existing zones, or add/repurpose any (attachments as relations, command/set-aside zone, face-down battlefield)? | New zones affect view, replay, cleanup, and UI. | Keep eight; attachments as relation fields only if adopted; no new zones in Gen 1. | Phase 0 |
| **U-CM6** | Scope of counters/statuses in Gen 1: which named statuses/counters are allowed (Shield, Debt, Pin, +1/+1, charge, others? statuses like stunned/silenced?)? | Defines rules surface, UI badges, cleanup rules, library definitions. | Engine supports arbitrary typed counters/statuses; Gen-1 library starts with Shield, Debt, Pin, +1/+1 counters; add others only when new set uses them; default counters clear on zone change. | Phase 0/2 |
| **U-CM7** | Keyword composition rules and complexity budget: how many abilities/nodes per keyword, whether keywords can nest/grant each other, whether keywords are shared across factions with no restriction, and whether keyword names are global or per-generation. | Directly bounds card complexity, cost model, and faction uniqueness. | Keywords are reusable templates, not faction-owned; max 2 abilities and depth 1 by default; granting keywords is allowed via `grant_ability`; keywords live per-generation data but may reuse same ids/definitions across generations. Residual complexity cap is a designer call. | Phase 0 (content design) |
| **U-CM8** | Effect complexity caps: maximum targets per ability, mode counts, nesting depth, `for_each` over hidden zones, opponent-choice frequency. | Prevents unbounded decision spaces that hurt UI/AI/replays and card readability. | Provisional caps: ≤3 selectors per ability, ≤1 `choose_one` per resolution path, nesting depth ≤2, ≤2 modes unless approved; validate in schema/lint. | Phase 0/1 |
| **U-CM9** | Modal/target timing: are modes chosen when the card/ability is played (costs/targets can differ by mode) or on resolution? What happens if a mode has no legal target? | Affects legality, counterplay, UI, targeted triggers; opponent decisions on resolution may expose info. | Modes chosen on resolution for triggered/static grants; for Directives/activated abilities choose on play only if modes need different costs/targets, otherwise resolution is simpler. Illegal-target modes excluded from options; a chosen mode always resolves as no-op if targets disappear. | Phase 0/1 |
| **U-CM10** | How much hidden-zone interaction is allowed in Gen 1: search deck, reveal, chosen discard from hand (own/opponent), peek/reorder top? | Adds decision/visibility complexity and AI information constraints. | Implement `choose` + `search_deck` + `reveal` in Phase 2; chosen own-hand discard allowed; opponent-hand choices only with reveal/random; no peek/reorder in Gen 1 unless a set demands it. | Phase 2 |
| **U-CM11** | Replacement/prevention scope in Gen 1: only closed library hooks (Shield, exile-on-death style), or generic replacement effects? | Replacement ordering is a classic rules-complexity trap. | Ship closed hooks only; add minimal `replacement` kind for `card_destroyed`/`damage_dealt` only if the new set has an explicit need; full ordering rules then. | Phase 3 / content freeze |
| **U-CM12** | Randomness policy: which random effects are acceptable (random discard, random selection from hidden zones, random order), and how much randomness in the starter set? | Fairness/feel, UI info, replay readability. | Engine supports explicit seeded random ops with logged outcomes; keep starter/Gen-1 set mostly deterministic, random only if designer wants variance. | Phase 2 |
| **U-CM13** | Legacy content migration: should the 56-card Gen-1 set be kept as engine regression fixtures/migrated into the new schema, or deleted/replaced entirely? | Affects test workload and whether old ops remain aliases; content reset scope is designer-owned. | Keep legacy JSON/tests as read-only migration fixtures until the new set replaces them; do not let legacy card patterns constrain new vocabulary. | Phase 1 cut-over |
| **U-CM14** | `permanent` stat buffs and counters across zone changes: should permanent buffs live on the card through bounce/exile/redeploy (current behavior) or be cleared when leaving the battlefield? | Determines rules meaning of "permanently", and counter cleanup semantics. | Keep current accepted behavior for legacy `permanent` stat effects until designer decides; new counters clear on zone change by default. Flag for Core Loop Review. | Phase 2 content |
| **U-CM15** | AI/UI read-complexity budget: how many distinct decision kinds can a turn realistically surface (e.g., could opponent face a "choose one of 3 modes + target + pay cost" chain)? | Play experience, bot quality, mobile/readability. | Cap per-decision options (e.g., ≤6 options or paginate), avoid chained mandatory decisions >2 deep; prefer `may` optional trigger prompts over nested choices. | Phase 1/2 |

### 4.3 Recommended Gen-1 implementation subset (build now vs. later)

**Build now (Phase 1–2; unlocks the new Gen-1 set without overbuilding):**

| Capability | Specific scope | Why now |
| --- | --- | --- |
| Selector + multi-target + filters/chooser | Named selectors; `controller`/`zone`/`kinds`/`filters`/`count`/`chooser`/`all`; multi-select; hidden-zone `choose`; replace `target_scope`/`restrictions`; shared with static matching. | Nearly every richer card ("target X and Y", filtered targets, opponent chooses, sacrifice of choice) needs it. |
| Uniform AbilitySpec + effect AST | `activated`/`triggered`/`static` (replacement reserved); per-op typed schemas; remove Directive/Operation flattening. | Removes the main schema/engine awkwardness; keyword/card parity. |
| Composition nodes | `if`, `may`, `choose_one`, `for_each`, `choose`, `schedule` (delayed). | Unlocks conditional/modal/optional/scaling/delayed cards with closed vocabulary. |
| Expression/condition grammar | `count`, `ref`, comparisons, `all`/`any`/`not`, status/counter/zone predicates, event fields; fail-closed. | Replaces 3 hard-coded condition ids; lets triggers/effects scale off state. |
| Resumable resolution + generic decisions | `answer_decision`; decision kinds choose_cards/players/mode/option/targets/confirm/pay_cost; auto-resolve trivial; per-seat projection; stale rejection. | Required for mid-effect choices, optional triggers, hidden zones, opponent choices, search. |
| Trigger event expansion + event filters | Emit consistent events incl. `permanent_destroyed`, `card_played`, `block_declared`, `damage_dealt`, life/resource/counter/status events where cheap; `event.subject` contract; source zones battlefield/graveyard/hand/exile/leader_zone/operation_zone/doctrine. | Makes triggers design-space-complete; `permanent_destroyed` is an obvious current hole. |
| Cost components + limits ledger | Resources, commit, sacrifice, discard, life, counter removal; optional triggered costs; `per_turn`/`per_game`; ledger replaces ad hoc flags. | "Pay Y to do Z" and real costs; unifies allowances. |
| Generic counters/statuses + library hooks | `add_counter`/`remove_counter`/`add_status`/`remove_status`; player counters; hooks for Shield absorb, Debt collection, Pin capability; cleanup on zone change; +1/+1 counters in derived P/T. | Turns current bespoke mechanics into reusable patterns; enables new status/counter designs without engine edits. |
| Unified ZoneMover + derived state | Single move API with enter/leave hooks and cleanup; recompute stats/capabilities/counters/statuses; duration expiry incl. `while_source_in_zone`; temp effects central; no base-stat mutation. | Correctness/consistency; prerequisite for reanimation/search/blink/counters/auras. |
| Static effects: stats + capabilities + granted abilities | Auras with selectors/durations; capability flags for combat/legality; `grant_ability`/`grant_keyword`; Doctrine static abilities through same engine. | Auras and "gains …" are core card design space; current stat-only limitation is a major constraint. |
| Keyword template pipeline | Parameterized `abilities` templates, placeholders in allowed fields, compile-time expansion, shared validator/cost/probe coverage, no faction ownership. | Needed to let the new set define reusable mechanics cleanly. |
| Registry-driven validation & tooling | Registry → schema fragments, semantic checks, cost weights, scenario probe coverage gate, invalid fixtures, rules-reference generation. | Prevents the drift already visible between schema enum, executor, cost model, and docs. |
| PlayerView/AI/UI adaptation | Strip `seed`; project decisions with redaction; card-instance minimal projection + derived fields; generic decision dialogs; legal responses for AI; keep typed hot-path actions. | Required for multiplayer safety, AI legal-action use, and usable modal/multi-select UI. |

**Stretch / set-dependent (build only if the Gen-1 set explicitly wants it):**

- `search_deck` + `reveal` + chosen discard from opponent hand (if U-CM10 allows hidden-zone interaction).
- `grant_ability` from Graveyard/Exile/Leader Zone (`source_zone` static/activated).
- Combat capability extensions (evasion/trample/first-strike-like) via capability hooks + one or two keyword templates (U-CM3).
- Minimal replacement kind for `card_destroyed`/`damage_dealt` (U-CM11).
- Attachments relation (only if equipment-like Infrastructure is part of the set).
- Cost modifiers / alternate costs (if deckbuilding/cost design wants them).
- `reorder_top`/peek (if card-selection mechanics are central).

**Reserve only (design fields/hooks, do not implement):**

- Stack/priority passes / Order card type / reaction windows beyond current baseline (U-CM1/U-11).
- Full replacement stack/prevention/redirection with ordering.
- Control change, transform/copy/multi-face, face-down battlefield.
- Multi-controller permanents, team-shared resources, teammate blocking by default.
- Extra zones beyond the eight.
- Named resource systems beyond five factions + generic unless the economy is deliberately redesigned.
- Per-card custom handlers/scripts (closed vocabulary only; hooks must be generic and tested).

### 4.4 Risks and anti-patterns to avoid

1. **Per-card bespoke ops.** Don't add a new op for every card concept (the current `pin_unit`, `add_debt`, `gain_shield`, `exile_on_death`, `reclaim_processed` set is a warning). Ask whether a generic selector/counter/status/zone-move/cost/composite combination covers it first; promote only genuinely reusable primitives with generic hooks.
2. **Flattening at runtime.** Keep schema and runtime uniform across card types, keywords, Leaders, Doctrines, tokens, Operations. No "first ability only" shortcuts.
3. **Hidden-state leakage through decisions/views.** Design PlayerView projection together with each decision kind and selector; add leak tests before shipping multiplayer.
4. **Unbounded decision/enumeration explosion.** Every grid of selectors × modes × targets multiplies legal actions. Prefer structured decisions with caps, auto-resolve no-choice cases, and avoid pre-validating every combination by cloning the engine.
5. **Accretion of ad hoc status flags.** New statuses/counters must be data definitions with registered hooks and cleanup rules, not new booleans on cards/players.
6. **Premature stack/priority/replacement machinery.** They are the highest-complexity features; keep hooks/windows extensible and defer implementation until the designer explicitly reopens them.
7. **Keyword creep.** Keywords should be concise, readable templates that combine existing primitives; avoid hidden exceptions that require engine changes per keyword. Keep a complexity budget.
8. **Legacy trap files.** Retire or clearly mark `action/action_protocol.gd` and `resources/*_system.gd`; new work must not extend stubs.
9. **Definition/instance conflation.** Don't keep copying definitions into state/view; it bloats hashes/network payloads and couples replay hash to rules text.
10. **Testing after the fact.** For each new vocabulary primitive or hook, write the unit test + scenario probe + invalid fixture together with the handler; make the coverage gate fail on unregistered/unused vocabulary.

---

*End of spike report. No existing repository files were modified; this document is the only deliverable. Next step: designer review of Section 4.2 and fold accepted CM-P decisions into `DECISIONS.md` before Phase 0 schema/registry freeze.*
