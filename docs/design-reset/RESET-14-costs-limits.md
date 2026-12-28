# RESET-14 — Cost Components, Limits Ledger, and Exert Cost

**Status:** Implementation record for accepted reset scope (D-04 Command/Leverage counters, D-05 Exert rule; `CANONICAL_LEXICON.md` §1.5, §3.2.3–3.2.4, §3.3, §3.9).
**Modules:** `src/core/cost_manager.gd` (public cost API), `src/core/cost_components.gd` / `src/core/cost_targets.gd` (internal normalization/selector/payment-plan helpers), `src/core/limits_ledger.gd`; integrated with `engine.gd`, `card_play_actions.gd`, `legal_actions.gd`, `trigger_system.gd`, `turn_flow.gd`, `content_runtime.gd`, `state/game_state.gd`.
**Schema:** `data/schemas/schema-v2/common.schema.json` (`$defs/cost_component`, `$defs/cost`, `$defs/limits`, `$defs/selector_ref`). Registry version 0.6.0 marks all 8 cost components implemented; registry 0.5.0 (RESET-15) remains the decision/AST version.

## Cost components (closed launch list)

`resources`, `commit` (= Exert; compiler alias `exert`), `sacrifice`, `discard`, `exile`, `lose_life`, `spend_counter`, `remove_counter`. All eight are implemented in `CostManager` and marked `implemented` in `data/content/effect-vocabulary.json`; `tools/vocabulary_registry.py` and `tools/tests/test_vocabulary_drift.py` scan the implemented list against the registry and schema v2 component types.

- **Canonical shape:** array of component objects discriminated by `"type"`, e.g.
  `[{"type":"resources","generic":0,"pips":{"industry":1}}, {"type":"commit","target":"self"}]`.
- **Legacy compatibility:** the v1/compiler shorthand `{"generic": n, "pips": {...}}` is accepted everywhere as a resources-only cost. Compiled legacy content, golden replay hash `9cc040779f5be11515dd7449b1e37a916a288de99eda818642917c3767579430`, and existing payment payloads are unchanged.
- **No cost modifiers:** discounts, surcharges, alternate costs, additional-cost modifiers, temporary-resource costs, and `Operate`/`Scrap`-style modifiers are not implemented; unknown component types and unknown fields (for example `cost_modifier`) fail with `INVALID_COST`. `scrap` resolves only to the canonical `sacrifice` component alias.
- **Payment payloads:** legacy resources-only costs keep the resource map payment (`{"industry": 1, "generic": 1}`). Component costs use `{"resources": {...}, "commit": <iid>, "sacrifice": <iid>, ...}`; repeated component types consume list values in cost order. A parallel array aligned to the component list is also accepted. `lose_life` and `spend_counter` are automatic (no payment entry). Selector components auto-resolve a singleton legal candidate; multiple legal candidates without a selection fail with `COST_CHOICE_REQUIRED`.
- **Atomicity:** `CostManager.validate` never mutates; `CostManager.pay` validates the complete plan for all components before applying any of them. Any unpayable component rejects the whole payment with no state change.
- **Stable error codes:** `INVALID_COST`, `CANNOT_PAY_COST`, `COST_CHOICE_REQUIRED`; resources keep `INSUFFICIENT_RESOURCES` / `INVALID_PAYMENT`.

### Component rules

- **resources:** existing exact-payment rules; generic pool pays only generic, colored pips require matching faction resources; no overpay. Multiple resources components merge.
- **commit (Exert, D-05):** target must be a battlefield Unit controlled by the payer (a deployed Leader only when the source/selector explicitly allows it), ready, not committed, not summoning sick. Pinned units may exert. Paying sets `ready=false`, `committed=true`, emits `unit_committed{reason:"exert"}` and no attack/block events. Tokens follow normal Unit rules (sick token cannot exert; once eligible it may).
- **sacrifice:** selected friendly battlefield permanent; uses `Checkpoint.sacrifice_permanent` (not destruction; emits `unit_sacrificed` / `permanent_sacrificed` / `leader_sacrificed`; Leader returns with +2 tax; token vanishes).
- **discard:** selected card from own hand (the card being played is excluded from its own discard cost). Moves to Graveyard, emits `card_discarded{reason:"cost"}` and `card_entered_graveyard`.
- **exile:** selected card matching selector from own/public zones (battlefield/graveyard via `ExileHelper.exile_card`, other zones via `ZoneMover`); emits `card_exiled{reason:"cost"}`.
- **lose_life:** controller only; not damage, bypasses Ward; emits `life_lost{cause:"cost"}`. Lethal payment (`life <= amount`) is illegal (implementation choice following the core-mechanics spike's non-suicide default).
- **spend_counter:** only launch spendable player counters `command` and `leverage`; exact full amount required, no partial payment, resources never substitute; emits `counter_removed{reason:"cost"}`. Debt/Ward/unknown counters are invalid cost definitions.
- **remove_counter:** card-scoped counter (`+1/+1` at launch) on a battlefield Unit/Leader; exact amount required; emits `counter_removed{reason:"cost"}`.

## Limits ledger

- **Shape:** `{per_turn, per_game, scope}` (`scope` in `source`, `player`, `shared`, optional `key`) on schema v2 `AbilitySpec.limits`; legacy `once_per_turn: true` remains accepted as a shorthand for `per_turn: 1`.
- **Storage:** new explicit limits live in `GameState.limits` (`{per_turn: {key: {turn, count}}, per_game: {key: count}}`). The field is omitted from serialization while empty, so legacy state hashes are unchanged. Keys include seat and source/ability (`source:sN:iX:aY[:key]`), seat (`player:sN[:key]`), or seat/shared key.
- **Reset:** `per_turn` counts reset at Start S4 of each global turn (`LimitsLedger.reset_for_turn`, called from `TurnFlow.begin_start_phase`); stored entries also carry the turn number so stale turns read as zero. `per_game` counts persist for the match. Clone/serialize/deserialize preserve the ledger deterministically.
- **Legacy shims:** `once_per_turn` on activated and triggered abilities reads/writes the existing `card.abilities_used[ability_index] = turn_number` marker through `LimitsLedger`; legacy state shape and golden behavior are unchanged.
- **Shared allowances:** Processing and Doctrine activation remain the existing per-seat shared once-per-turn allowances (`player.turn.has_processed`, `player.turn.doctrine_activated`) exposed through `LimitsLedger.shared_available` / `mark_shared_used`. `legal_actions.gd` and `card_play_actions.gd` route through these helpers so the ledger and legacy flags agree.

## Optional triggered costs (`pay_cost`) and RESET-15 follow-up

`CostManager.pay_cost_offer(engine, seat, source_instance_id, ability, options)` returns plain-data `{ok, payable, payments, cost, error}` without mutating state or consuming limits; an unpayable optional trigger returns `payable=false` (auto-decline). `CostManager.pay_trigger_cost(...)` validates and pays atomically on acceptance.

**Small wiring follow-up for RESET-15 merge/rebase (not duplicated here):** RESET-15's canonical decision protocol has since merged into `main`; its `pay_cost` kind currently snapshots/validates resource-only costs through `DecisionManager.normalize_resource_cost` / `payment_for_cost` / `cost_affordable`, and AST `may` nodes use that path. The wiring follow-up on the merged tree is: when a `pay_cost` decision is opened for a triggered/optional ability with a component cost, call `CostManager.pay_cost_offer` with the pending source/ability/selectors (keeping the plain-data offer in the decision); auto-decline when `payable` is false; on the accepting `answer_decision`, resolve the chosen payment with `CostManager.pay_trigger_cost` (instead of the resource-only `apply_payment` path) and on success call `LimitsLedger.mark_used` (only paid triggers consume a limit), then resolve the dependent effects; on decline resolve nothing and consume nothing. This was kept as a documented follow-up to avoid duplicating or rewriting RESET-15's decision protocol/AST in this cost/limits work package.

## Integration

- `engine.gd`, `card_play_actions.gd`, `legal_actions.gd`: hand card play (unit/infrastructure/directive/operation), Leader deployment (including redeployment tax as extra generic), activated abilities (source/ability context and named selectors), and Doctrine activation all validate/pay through `CostManager`; `payment_cost_for_action` / `payment_is_valid` report/delegate to the same rules. `CostManager.enumerate_payments` supplies deterministic legal-action payments.
- `content_runtime.gd`: component-list v2 costs map to legacy runtime shorthand for resources-only parity and preserve `cost_components` when non-resource components are present; `limits` and `cost_components` map onto runtime abilities/doctrines. Schema v2 fixtures cover a valid component cost/limits card and reject cost-modifier fields and unknown limit scopes.
- `scenario_probe_vocab.gd`: scans `cost_components_defined` / `cost_components_exercised` alongside the other vocabulary surfaces; drift audit verifies cost-component scanner fields.
- `ui_presenter.gd` / `heuristic_bot.gd`: payment summary/total safely ignore non-numeric component entries (UI presentation of component costs is out of scope until RESET-22).

## Tests

- `tests/unit/core/cost_manager_test.gd`: normalization/rejection of modifiers, resources validation/payment, Exert eligibility matrix (ready/sick/committed/pinned/token/opposing/infrastructure/Leader self vs friendly selector/chosen unit), sacrifice/discard/exile/lose_life/spend_counter/remove_counter, multi-component atomic rejection and success, limits per-turn/per-game/player scope/legacy once_per_turn/shared allowances/serialization, triggered limits + `pay_cost` offer/pay interface, schema v2 component cost runtime + card play + activated ability integration.
- `tests/unit/architecture/reset14_boundary_test.gd`: headless core boundary and contract surfaces.
- `tests/unit/sim/scenario_probe_test.gd`: cost-component probe vocab coverage.
- `tools/tests/test_vocabulary_drift.py`: cost components implemented/drift/schema v2 alignment and no cost modifiers.
- `tests/unit/core/golden_replay_test.gd`: legacy replay hash unchanged.
