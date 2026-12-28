# Decision Protocol, Resolution Frames, and Bounded AST (RESET-15)

**Status:** Implementation record for RESET-15 (Lane B) — **Accepted launch scope** per `CANONICAL_LEXICON.md` §1.6 and §3.11 (`DECISIONS.md` §4; D-11 defers Edicts, so there is no Edict decision kind or `repeal_edict` action). Technical shapes below are **Implementation choice** where the lexicon leaves them open.

**Golden parity:** legacy matches keep `decision_protocol = "legacy"`, never touch the canonical decision fields, and preserve the historical golden state hash `9cc040779f5be11515dd7449b1e37a916a288de99eda818642917c3767579430`. New canonical fields are omitted from serialized state while untouched.

## Engine state

`GameState` owns the canonical protocol fields (all plain data, serialized via `to_dict`/`from_dict` and included in `state_hash` once touched):

- `pending_decisions: Array` — at most one active canonical decision.
- `resolution_frames: Array` — LIFO plain-data continuation frames (`ResolutionFrame`); never projected into `PlayerView`.
- `next_decision_id: int` — deterministic monotonic decision id (starts at 1).
- `answered_decision_ids: Array` — answered decision ids for duplicate rejection.
- `decision_protocol: String` — `"legacy"` (default) or `"canonical"` (match config `decision_protocol: "canonical"`). Currently opt-in only for canonical trigger ordering; AST effect lists use the canonical protocol regardless of this flag.

Legacy `pending_decision` / `operation_trigger` / `ability_trigger` / `trigger_order` / `combat` flows are untouched for v1 content and tests.

## Decision object and responses

A pending decision is a plain dictionary:
`{decision_id, kind, seat, prompt, options, min, max, optional, public, context, source, ...}` (kinds `pay_cost` adds `cost`; `choose` may add `objective`).

Canonical response shapes (validated by `DecisionManager.validate_response`):

| Kind | Response | Options |
| --- | --- | --- |
| `choose_cards` | `{"instance_ids": [int, ...]}` | card descriptors (own hand / public zones only) |
| `choose_mode` | `{"option_id": "mode_i"}` (or `{"mode": i}`) | mode options with `option_id`/`mode`/`label` |
| `choose_targets` | `{"targets": [{"instance_id": int} or {"seat": int}, ...]}` | target descriptors (`option_id`, `target`, `label`) |
| `confirm` | `{"accepted": bool}` | yes/no |
| `pay_cost` | `{"pay": bool}` | pay only offered when affordable |
| `order_items` | `{"order": [int, ...]}` (option ids or indices; strict permutation) | item descriptors (`option_id`, `label`) |
| `hidden_zone_search` (registry 0.15.0, 7th kind) | `{"instance_ids": [int, ...]}` (empty declines; `min=1`, `max=take`, `optional=true`) | owner-only eligible own-deck option descriptors (`instance_id`, `card_id`, `name`, `label`, `zone`, `kind`, `owner_seat`, `controller_seat`); `search_deck` sorted by instance id, `look_top_select` in looked order |

`answer_decision` action payload: `{"decision_id": int, "response": { ... }}` (optional `decision_kind` for logs/telemetry). Stable error codes in `GameEngine.ERROR_CODES`:

- `NO_PENDING_DECISION` — no canonical decision pending (and id not previously answered).
- `DECISION_STALE` — active decision exists with a different decision id.
- `DECISION_ALREADY_ANSWERED` — decision id was already answered (duplicate).
- `NOT_DECISION_CONTROLLER` — actor is not the decision's seat (out-of-turn).
- `INVALID_DECISION_RESPONSE` — malformed payload/response, out-of-range option, wrong min/max, or unaffordable `pay_cost`.
- `PENDING_DECISION` — any other action attempted while a decision is pending.
- `DUPLICATE_ACTION_ID` — existing validated-action envelope duplicate rejection.

Validation completes before any state mutation: rejected answers do not consume the action id, event sequence, or RNG.

## Opponent chooser routing (`chooser: "opponent"`)

**Implementation choice (2026-12-28; dormant selector schema field enabled; no new decision kind).** Selectors default to `chooser: "controller"` with unchanged behavior. When a selector with `chooser: "opponent"` requires choosing a card or player target at resolution — AST `choose` nodes and atomic target specs compiled from schema-v2 selectors (including `ContentRuntime` preservation of `chooser` into runtime target specs) — the engine opens the existing `choose_cards` / `choose_targets` decision with `seat` set to a living opposing seat instead of the ability controller. The ability controller remains the actor stored on the resolution frame and source/effect actor; canonical response shapes and decision kinds are unchanged. A controller-supplied `targets` payload cannot bypass the opponent decision.

- **Relevant opponent seat:** explicit `target_opponent_seat` / target-player / defending / attacking context seat when it is a living opponent of the controller; else the unique living opposing controller among candidate cards/players; else the first living opponent in seat order (1v1: the only opponent; FFA/teams deterministic fallback). Teammates are never routed; with no living opponent the controller is the fallback.
- **Responses/order:** options and legal responses stay deterministic (sorted by instance id / player seat); owning seat answers via `answer_decision`; wrong-seat/stale/duplicate/malformed rejections use existing codes (`NOT_DECISION_CONTROLLER`, `DECISION_STALE`, `DECISION_ALREADY_ANSWERED`, `INVALID_DECISION_RESPONSE`).
- **Hidden information:** only the deciding seat receives options, legal responses, and hidden-zone identities; non-deciders (including the controller) still see only `{decision_id, kind, seat}`. Chooser-routed hidden-zone selection is allowed only for cards visible to the deciding seat (the chooser's own hand); a selector over the controller's hidden hand fails closed (mandatory auto-fail / optional auto-decline) without leaking identities.
- **Auto-resolution:** singleton mandatory and zero-option rules are unchanged; `decision_requested`/`decision_resolved` log the routed deciding seat.
- **UI/AI:** the generic decision modal and response entries work for the responding seat (owner projection); the controller receives the neutral pending notice. The deciding opponent's AI answers from its own `PlayerView` + legal actions; the controller's AI cannot answer for it.
- **Out of scope (still deferred):** `demand`/`offer` kinds, other public reveal kinds, opponent hidden-zone search/peek, `distribute`, Edicts, and scheduling; the narrow own-deck `look_top_select`/`search_deck`/`mill_cards` + owner-only `hidden_zone_search` subset was designer-approved 2026-12-28 (registry 0.15.0, see below). Tests: `tests/unit/core/opponent_chooser_test.gd`, `tests/unit/ui/decision_modal_test.gd::test_opponent_chooser_decision_modal_works_for_responding_seat`, `tools/tests/test_opponent_chooser.py`.

**Own-deck private selection (2026-12-28 designer-approved, registry 0.15.0).** `hidden_zone_search` is the activated 7th launch decision kind, used only by `DeckOps` for own-deck `look_top_select`/`search_deck`. It opens only when at least one legal match exists and the owner has a meaningful choice; `/N<=0`, `take<=0`, no match, short deck with no match, or `take` covering all legal matches auto-resolve without a prompt. Options expose only eligible own-deck card metadata to the deciding owner; non-owners (including in `PlayerView`) see only `{decision_id, kind, seat}`. Responses use `instance_ids` with deterministic canonical ordering; selected ids are sorted ascending for resolution, unselected looked cards return to the bottom in looked order, and `search_deck` reveals selected cards publicly (`card_revealed` with `card_ids`) then shuffles with the seeded engine PRNG (`deck_shuffled`). Failed searches change nothing and do not shuffle. UI label is `Deck Selection`; AI answers from owner-projected options using `LaunchDecisions.deck_option_value`; deck-effect scoring reads `PlayerView` deck counts only (never hidden identities). Tests: `tests/unit/core/deck_selection_primitives_test.gd` (10), `tests/unit/ui/deck_selection_ui_test.gd` (3), `tools/tests/test_deck_selection_primitives.py` (9).

## Auto-resolution and logging

- Mandatory decision with exactly one legal response → auto-resolved without a prompt (`decision_resolved` event `auto: true`).
- Optional decision with zero legal options → auto-declined silently (`decision_resolved` `declined: true`, no `decision_requested` event).
- Mandatory decision with zero legal responses → auto-failed/skipped (`decision_resolved` `failed: true`).
- Optional decisions with legal responses prompt (`confirm` / `pay_cost` / optional `choose` with a decline response).
- Optional `may` with a cost is only offered when the cost is affordable and its `then` block has a legal outcome; unaffordable or impossible optional triggers auto-decline.
- Events `decision_requested` and `decision_resolved` are log/telemetry-only (`triggerable: false`, `cost_weight: none`) and carry no hidden option identities. Telemetry already keys prompt counts off `decision_requested`/`decision_resolved`.

## Bounded AST (`AstNodes` / `AstNodesSupport`)

AST nodes are ordinary effect dictionaries with `"op"` (or `"node"`) equal to a launch node id. Validation bounds nesting depth (8) and `choose_one` modes (2). Atomic effects inside nodes still execute through `EffectExecutor` handlers.

- `if`: `{"op":"if","condition": <expression|legacy id|bool>, "then":[...], "else":[...]}` — condition evaluated at resolution via `ExpressionEvaluator`; branch executed.
- `may`: `{"op":"may","then":[...], "cost": {resources... | legacy {generic,pips}}, "prompt": "..."}` — optional block containing all dependent “if you do” effects. No cost prompts `confirm`; with cost prompts `pay_cost` when affordable and legal. Declining/auto-decline leaves state unchanged.
- `choose_one`: `{"op":"choose_one","modes":[{"label","effects", "condition"?}, ...]}` — illegal modes (false `condition`, impossible mandatory selection/target in block) are excluded. 1 legal mode auto-selects; 0 skips; 2 prompts `choose_mode`.
- `for_each`: `{"op":"for_each","selector": <selector|legacy target spec|named selector>, "body":[...], "as":"var"?}` — deterministic snapshot of `SelectorResolver.legal_items` sorted by player seat / instance id; body runs per item with context bindings (`for_each_item_target`, `for_each_item`, `event_subject_instance_id`/`event_subject_seat`, `for_each_index`, optional `as` variable). Hidden zone selectors fail closed.
- `choose`: `{"op":"choose","selector": <selector|legacy spec|named>, "min":1, "max":1, "prompt":"...", "store":"chosen", "purpose":"discard"?, "optional":false}` — own hand / public zones only. Card selectors prompt `choose_cards`; player selectors prompt `choose_targets`. Chosen targets bind into frame context (`chosen`, `chosen_instance_ids`, `store`). Follow-up effects use `"target_from": "chosen"` (or `"for_each_item"`).

`target_from` effects resolve target at execution time; when no target spec is present the effect uses `EffectTargeting.default_scope`. Atomic target ops inside AST lists with no pre-chosen target open a `choose_targets` decision at resolution. `schedule` is intentionally **not built** (no launch card requires it).

Content runtime: `ContentRuntime` maps schema-v2 AST nodes recursively (including `modes[].effects`, `then`/`else`/`body`, named ability selector resolution for `choose`/`for_each`) into runtime dictionaries. Schema-v2 schema exposure for AST node effect shapes is a follow-up (schema v2 redesign was out of scope for RESET-15); runtime acceptance is tested through `ContentRuntime` fixtures.

## Resolution frames and resumability

`ResolutionFrame` stores `effect_list` frames (`seat`, `effects`, `index`, `source` snapshot, `context`, `targets`, `awaiting`) and `trigger_order` frames (`seat`, `candidates`). When a node needs a decision it stores `awaiting = {kind, decision_id, ...}` on the frame and leaves its index on the node; `answer_decision` clears the pending decision, re-binds the response, and resumes the frame loop. Frames contain no callables/closures and survive `GameState.clone()`, `GameEngine.serialize()/deserialize()`, canonical hashing, and JSON round-trips.

Canonical `order_items` is used for same-seat simultaneous trigger ordering when a match opts into `decision_protocol: "canonical"`; the answer orders all of that seat's pending triggers at once and then resumes APNAP trigger resolution. Default legacy config keeps the old one-at-a-time `trigger_order` flow and pending shape.

## Per-seat projection, UI, AI, probes

- `PlayerView` adds `pending_decisions`: the deciding owner (ability controller by default, or the routed opposing seat for `chooser: opponent`) sees the canonical decision, options, and `legal_responses`; non-deciders see only `{decision_id, kind, seat}` (no prompt, options, responses, source/context, or hidden identities). `resolution_frames` and `seed` are never projected.
- UI (`choice_modals.gd` generic decision modal, `action_panel.gd`, `action_view.gd`, `board_view.gd`, `ui_presenter.gd`, `boot.gd`) renders owner-projected decisions and submits `answer_decision`; no UI rules.
- AI defaults (`mechanics_scoring.gd`, `heuristic_bot.gd`, `launch_decisions.gd`) select deterministic legal responses per kind: `choose_cards` highest keep value unless `objective`/`purpose` is `discard`/`worst`/`lowest`; `choose_mode` first legal option; `choose_targets` heuristic target value; `confirm`/`pay_cost` accept when legal; `order_items` preserves natural order; `hidden_zone_search` picks the highest `LaunchDecisions.deck_option_value` subset from owner-projected options. Ties break on canonical JSON.
- `src/sim/decision_probes.gd` probes every decision kind (and `for_each`) through real validated actions; `ScenarioProbeVocab` reports decision-kind/AST defined and exercised coverage.

## Assumptions and follow-ups

- `pay_cost` supports both legacy resource costs (`{generic,pips}` or `{resources:{generic,pips}}`) and RESET-14 component-list costs (Exert/`commit`, `sacrifice`, etc.). Component-cost `may` nodes embed a read-only `cost_offer` (`CostManager.pay_cost_offer`), auto-decline unpayable/no-legal options, validate/pay the deterministic default (or optional `payment_index`/`payment`) atomically via `CostManager.pay_trigger_cost`, and consume trigger limits only after successful payment (2026-12-28 wiring landed; tests in `tests/unit/core/slice_engine_fixes_test.gd`).
- `chooser: "opponent"` routes existing `choose_cards`/`choose_targets` decisions to an opponent seat (hidden hand limited to the chooser's own hand); `demand`/`offer`, `distribute`, other hidden-zone look/search/reveal (opponent zones), Edicts, `repeal_edict`, and `schedule` remain out of launch scope / D-11, except the narrow own-deck `look_top_select`/`search_deck`/`mill_cards` + `hidden_zone_search` subset approved 2026-12-28.
- Legacy `ability_trigger`/`operation_trigger` target prompts remain on the typed hot-path actions; AST/content using the canonical protocol resolves targets through `choose_targets`. A later migration can route legacy trigger prompts through `answer_decision` if desired without changing golden replay fixtures.
- UI modal renders owner `legal_responses` as buttons (including precomputed multi-select combinations); richer multi-select interaction can be layered in RESET-22 without changing the protocol.
- Tests: `tests/unit/core/decision_protocol_test.gd`, `tests/unit/ui/decision_modal_test.gd`, `tests/unit/sim/scenario_probe_test.gd`, `tests/unit/core/deck_selection_primitives_test.gd`, `tests/unit/ui/deck_selection_ui_test.gd`, `tools/tests/test_deck_selection_primitives.py`; full gate via `python tools/ci.py`.
