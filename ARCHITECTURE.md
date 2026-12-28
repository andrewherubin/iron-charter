# Iron Charter — Architecture

Status: **Architecture baseline.** Milestone 1 foundations (deterministic RNG, headless test runner, schema draft v0, validator, CI) are implemented. Sections describing rules-engine, content-compiler, AI, simulation, and networking internals are planned for later milestones. Implementation choices are recorded in [`DECISIONS.md`](DECISIONS.md).

---

## 1. Principles

1. **One rules implementation.** Humans, CPUs, simulations, and network clients all exercise the same engine through the same action interface.
2. **Headless core.** `src/core/` depends only on GDScript built-ins and other core code. It must run without a scene tree, rendering, input, or network transport.
3. **Deterministic by construction.** Given initial state, action sequence, and seed, the event log and resulting state hash are identical. All randomness goes through an engine-owned PRNG.
4. **Data-driven content, closed behavior.** Cards, Leaders, Doctrines, and factions are JSON data compiled into typed runtime definitions. Effects are parameterized entries from a closed registry, not arbitrary scripts.
5. **Single source of truth for hidden information.** The full state never leaves the host. Views are produced by a projection layer (`PlayerView`) shared by AI and networking.
6. **Thin presentation.** UI renders views, gathers intentions, and displays events. It never computes outcomes, legality, or costs.
7. **Boring, testable boundaries.** Serialization, cloning, hashing, and replay are first-class engine features because tests, simulation, networking, and debugging all need them.

---

## 2. System boundaries and dependency direction

```text
                 ┌──────────────────────────────────────────┐
                 │              src/core                    │
                 │ state · actions · rules · combat · events│
                 │ zones · resources · triggers · effects   │
                 └───────────────▲───────────────▲──────────┘
                                 │               │
        ┌────────────────────────┘               └────────────────────────┐
        │                                                                 │
┌───────┴────────┐   ┌──────────────────┐   ┌──────────────────┐   ┌──────┴────────┐
│  src/content   │   │     src/ai       │   │     src/sim      │   │    src/net    │
│ schemas/loader │   │ PlayerView →     │   │ match runner,    │   │ host, lobby,  │
│ compiler, defs │   │ Action via legal │   │ batch configs    │   │ projection,   │
│ effect registry│   │ action interface │   │ (no transport)   │   │ ENet adapter  │
└───────┬────────┘   └──────────────────┘   └──────────────────┘   └──────┬────────┘
        │                                                                 │
        │                        ┌──────────────────┐                     │
        └───────────────────────▶│      src/ui      │◀────────────────────┘
                                 │ scenes, input,   │
                                 │ view models      │
                                 └──────────────────┘
```

Rules:

- `core` imports nothing from `content`, `ai`, `sim`, `net`, `ui` at the type level. The engine is constructed with plain definitions/registries supplied by the caller. (Content compiling into core data structures is fine; core does not reach out to load files.)
- `content` loads/validates JSON and builds definition objects and effect handlers.
- `ui` may depend on `core` view types and `net`/`sim` clients, never the reverse.
- `net` owns transport, sessions, and serialization boundaries; it does not implement rules.
- `ai` receives only `PlayerView` + legal actions. It cannot access full state or unrelated zones.
- An architecture test enforces forbidden imports/paths in `core`.

---

## 3. Core engine

### 3.1 State model

The canonical `GameState` contains:

- match metadata: mode, seats, teams, turn order, active seat, current phase/step, turn number, RNG state, next object/action ids;
- per-player state: primary/secondary faction, Leader/Doctrine selection, life, defeated flag, resources (capacity/available per faction), per-turn allowances;
- per-player zones: deck (ordered, hidden), hand, battlefield, processing zone, operation zone (with face-down entries), discard, leader zone;
- card instances: unique instance id, definition id, owner, controller, zone, readiness/committed, summoning-sick flag, damage marked, temporary modifiers, duration registry, chosen processing faction;
- continuous effects and delayed/triggered effect state;
- pending decision state (combat declaration, block assignment, trigger order, target choices);
- event log / replay metadata outside or alongside the canonical hashable state.

Design rules:

- Cards are **instances** referencing immutable **definitions**. Two copies of the same card have distinct instance ids.
- All mutations go through engine command methods after validation. UI/test code never mutates state fields directly. Tests may build states via fixtures/builders.
- The state must be deep-cloneable and serializable to canonical JSON for snapshots and hashing.
- Invariants are explicit functions (zone exclusivity, life range, resource bounds, card counts, legal pending decisions).

### 3.2 Action protocol

All participants interact through serializable actions:

```json
{
  "action_id": 42,
  "actor": 1,
  "type": "process_card",
  "payload": {"card": "c_0017", "faction": null},
  "protocol_version": 1
}
```

The engine exposes:

- `get_legal_actions(seat, view_or_full_state)` → structured action descriptors (includes parameters needed to build an action);
- `validate_action(action)` → legal / illegal with a stable reason code;
- `submit_action(action)` → applies atomically, returns ordered `GameEvent`s or an error with no state change;
- `get_player_view(seat)` → redacted public + private information for that seat;
- `get_pending_decision(seat)` → what input, if any, is required and from whom.

Action categories are fixed and versioned: e.g., `process_card`, `deploy_card`, `play_directive`, `set_operation`, `activate_ability`, `end_development`, `declare_attackers`, `assign_blockers`, `order_blockers`, `resolve_operation_decision`, `choose_targets`, `concede`. The exact list is frozen in `GAME_RULES.md`/protocol docs during M2.

Complex choices (blocking assignments, multi-target selection) are represented as structured actions or as explicit sequential decisions. The engine never requests free-form input.

Errors carry stable machine-readable codes (`NOT_ACTIVE_PLAYER`, `WRONG_PHASE`, `INSUFFICIENT_RESOURCES`, `ILLEGAL_TARGET`, `STALE_ACTION`, ...), not display strings.

### 3.3 Events and replay

- Engine actions emit typed **domain events** (e.g., `card_processed`, `resource_spent`, `unit_deployed`, `attack_declared`, `blocker_assigned`, `damage_dealt`, `unit_destroyed`, `leader_returned`, `operation_triggered`, `player_eliminated`, `match_ended`).
- Events are for presentation, logs, UI animation, and tests. They are not a second rules implementation: state transitions are computed once in engine code.
- A replay is `{format_version, initial_setup, seed, action_sequence}` plus the resulting event log hash/state hash. Replays are fixtures for tests and bug reports.
- Event serialization and snapshot hashing use a canonical JSON form (sorted keys, integer-only numerics, explicit nulls) so Windows/Linux comparisons match.

### 3.4 Determinism

- **PRNG:** `DeterministicRng` (`src/core/rng.gd`) implements xoshiro128** with SplitMix32 seeding, masked 32-bit arithmetic, rejection-sampled bounded integers, Fisher-Yates shuffle, and serializable four-word state. Unit tests and the headless smoke check lock fixed reference vectors. Game randomness must use this class (or an engine service built on it); never use global `randi()`, `Array.shuffle()`, or time. Shuffling is an explicit engine operation driven by this PRNG.
- **Iteration order:** no reliance on dictionary insertion order for rules-relevant loops; iterate seats/objects by stable sorted ids.
- **Time:** rules never depend on wall-clock time, frame time, or unseeded IDs.
- **Testing hooks:** replay same seed + actions → compare event log canonical bytes and state hash. A determinism fuzz test runs short random games and re-simulates them.

### 3.5 Effect system

Effects are data, not per-card code. The content compiler turns effect JSON into validated entries resolved by an `EffectRegistry`.

Structure:

- **Target selectors** (`TargetSpec`): scope from the controlled vocabulary, optional filters (type, faction, ready/committed, controller, max cost, etc.), min/max count, and a `chooser` (controller or opponent). Target scopes are relative to the effect's controller at resolution.
- **Atomic effects** (`EffectSpec`): e.g., `deal_damage`, `draw_cards`, `gain_resource_capacity`, `spend_resource`, `deal_damage_to_player`, `gain_life`, `lose_life`, `modify_stats`, `create_token`, `destroy_permanent`, `return_to_hand`, `discard_random`, `search_deck`, `move_to_processing`, `set_operation`, `extra_processing`, `extra_activation`, `counter_triggered_ability` (only if a rule needs it), `custom` (named, reviewed handler).
- **Composition:** sequences and conditional wrappers ("then", "if", "for each", "may", "choose one") are explicit nodes; no implicit ordering hidden in card text. A card's rules text is generated/validated against its effect definition where practical so data and display text cannot drift.
- **Abilities:** static/continuous effects, triggered abilities (event + condition + optional cost + effect), activated abilities (cost + timing + once-per-turn flag + effect), and replacement effects if a concrete card requires them. Replacement effects are added only with a demonstrated need.
- **Durations:** `until_end_of_turn`, `while_source_on_battlefield`, `permanent`, `until_next_turn` (only if needed). The engine layer orders continuous effects deterministically by timestamp (stable sequence) and applies them through a defined calculation pipeline.
- **Custom handlers:** if a card cannot be expressed with existing atoms, add a named handler with its own unit tests after design review. Do not add an eval/scripting runtime.

### 3.6 Combat and turn state machines

Combat is an explicit sub-state machine inside the Combat Phase: `attackers_declared → attack_triggers → blockers_assigned → (trigger batch if any) → damage_assigned → damage_dealt → cleanup → combat_ended`. Pending decisions record exactly which seat must act and what is required; illegal or stale responses are rejected without mutating state.

Turn phases use the same pattern. `end_development` and similar actions are explicit even when no decision is pending. Eliminated players' pending decisions are invalidated by the elimination checkpoint.

### 3.7 PlayerView and hidden information

`PlayerView` is constructed only from full state plus a seat, and includes:

- public state: life, faction choices, resource capacity/available, battlefield cards with public stats/damage/status, public zones (processing, discard, operations count, Leader Zone), turn/phase/combat state, public log events;
- private state for the owning seat: hand card identities, identities of own face-down Operations, own full pending decisions;
- counts/sizes for hidden zones rather than identities.

Any event or field not safe for a seat is omitted or redacted before reaching AI/clients. The match seed and RNG state are never included in `PlayerView` (they remain in host state, match setup, and debug serialization). Pending decisions are projected per seat: non-owner seats see only type/seat (plus candidate count for `trigger_order`) for hidden-source decisions, while combat decisions are public. Leak tests serialize the view and probe for seed, opponent hand/deck/face-down identities, and unprojected pending-decision internals.

---

## 4. Content system and data schemas

### 4.1 Format and tooling

- Generation content is JSON (UTF-8, LF, 2-space indent) under `data/generations/gen-01/`: `generation.json`, `factions.json`, `leaders.json`, `doctrines.json`, `keywords.json`, `tokens.json`, and `cards/*.json` (each cards file is an array of card definitions). `data/sim/card-cost-model.json` holds the tunable deterministic card-cost weights.
- Format definitions live in `data/formats/*.json`; decklists live in `data/decks/*.json`. These root-level locations are an M1 implementation choice and can be revisited before alpha content freeze.
- JSON Schema (draft 2020-12) under `data/schemas/` defines structural validity; `tools/validate_content.py` (`jsonschema`) enforces schemas plus current cross-file checks. Current cross-file checks cover generation directory/id agreement, faction membership, definition-id uniqueness across a generation, keyword-reference validity (including duplicate/unknown keyword rejection and placement limits), and `create_token` references to defined tokens. `tools/card_cost.py --check` separately verifies printed card/Leader mana values and costs plus activated/Doctrine ability costs against the cost model. The Godot content compiler (M2/M3) repeats semantic checks so the game fails fast on bad data without Python.
- Matching valid and expected-invalid fixtures for every schema live under `tests/fixtures/content/{valid,invalid}/<schema>/`. `python tools/validate_content.py --fixtures` requires the expected-invalid fixtures to be rejected and the valid fixtures to be accepted.
- No content file may reference an effect/target/keyword id that is not registered with the compiler once the content compiler lands.
- Schema versions are integers. Breaking schema changes bump the version and include a migration note.
- **Schema v2 coexistence (RESET-10):** `data/schemas/schema-v2/` defines the uniform `abilities: [AbilitySpec]` array (static/triggered/activated; replacement reserved/not exposed), named `selectors` map, typed keyword params, and instance/manifest schemas. Live legacy v1 content stays valid and active; `tools/legacy_v2_compiler.py` deterministically compiles it to `data/compiled/gen-01-v2/` with a `content_hash`, and `ContentRuntime` adapts both v1 and v2 definitions to the same runtime shape. `content_hash` travels in match config/snapshot/replay (`GameEngine.serialize`) while legacy synthetic golden replay hash parity is preserved. See `docs/CARD_SYSTEM.md` §8.

### 4.2 Schema draft v0 (M1)

The exact machine-readable source of truth is `data/schemas/*.schema.json`; the summary below is orientation, not a second definition. Shared primitives live in `common.schema.json`: id patterns, generation/faction ids, cost, stats, target scopes/specs, trigger events, effect ops, durations, effects, abilities, and tags.

- **Card** (`card.schema.json`): `schema_version`, `id`, `name`, `generation`, `factions` (one faction, or two distinct factions with order significant), `type` (`unit`, `infrastructure`, `directive`, `operation`), `cost`, `stats` (required `{power, toughness}` object for units; `null` for other types), `rules_text`, `abilities` (each `static`, `triggered`, or `activated`), optional `keywords` (`{id, amount}` refs to `keywords.json`), optional `mana_value`, optional `flavor_text`, `tags`. Non-unit cards require non-empty `rules_text`; Directives/Operations require at least one ability, while Infrastructure requires at least one ability or keyword. Leaders are not a card `type`; they live in `leaders.json`.
- **Leader** (`leader.schema.json`): single primary `faction`, `cost`, `stats`, `rules_text`, `abilities` and/or `keywords` (at least one), optional `mana_value`, optional `flavor_text`, `tags`. Leaders never use a dual-faction list.
- **Doctrine** (`doctrine.schema.json`): single primary `faction`, `rules_text`, `persistent_effect` (`description`, non-empty `effects`), `activated_ability` (an activated `ability` with `timing`, cost, targets, effects, and once-per-turn flag), optional `flavor_text`, `tags`.
- **Keyword** (`keyword.schema.json`): `id`, `name`, `generation`, `description`, `cost_points_per_amount`, `ability_template` (a `common.schema.json` `keyword_ability` whose numeric parameters may use the `{amount}` placeholder), `tags`. Keywords are reusable closed-vocabulary templates referenced by cards/Leaders; see `docs/CARD_SYSTEM.md`.
- **Token** (`token.schema.json`): `power`, `toughness`, `factions` (zero, one, or two), optional `rules_text`, `abilities`, `tags`. Tokens are not deck cards.
- **Faction** (`faction.schema.json`): `id` from the five-faction enum, `name`, `generation`, `description`, `resource_name`, `tags`.
- **Generation** (`generation.schema.json`): `id` (`gen-NN`) that must match its directory name, `name`, `description`, non-empty `factions` list, optional `status`, `tags`.
- **Format** (`format.schema.json`): `id`, `name`, `generation`, `deck` rules (`size`, `max_copies`, `min_primary_only`, `max_secondary_only`, `max_dual_faction`), `starting_life`, `opening_hand`, `mulligan`, `first_player_skips_first_draw`, `banned_cards`, `tags`. Numeric format values are content, not hardcoded schema constants; proposed baseline values come from P-03/P-04 when format data is authored.
- **Deck** (`deck.schema.json`): `name`, `generation`, `primary_faction`, nullable `secondary_faction`, `leader`, `doctrine`, non-empty `cards` list of `{card, count}`, `tags`.

**Draft vocabulary notes:** `trigger` is a trigger-event enum (or `null`); `target_spec` carries a `target_scope` enum plus min/max/optional/registered restriction ids; effects are a flat draft object keyed by `op`, where `op: "custom"` requires a named `handler`. Keyword templates reuse the same ability/effect structure via `keyword_ability`/`keyword_effect` with `{amount}` placeholders substituted when content loads. Schema draft v0 does not yet enforce op-specific required fields, the target/condition/effect registry, full deck-vs-format legality, or every cross-file reference. Those checks belong to the M2/M3 content compiler and validator extensions. The vocabulary freezes for alpha content in M3 and changes additively in M4.

### 4.3 Compiler flow

`JSON files → schema validation → cross-reference + semantic validation → typed definitions → runtime ContentDB → engine + clients/AI/sim`.

The M1 validator reports file, JSON path, and human-readable message. Stable machine-readable error codes arrive with the content compiler. CI runs validation on every change.

---

## 5. AI architecture

- A bot is a policy: `choose_action(view: PlayerView, legal_actions: Array[ActionDescriptor], context) -> Action`.
- `PlayerView` is produced by the same projection used for network clients. No bot API accepts `GameState`.
- Policies planned for M5:
  1. `RandomLegal` — correctness/fuzz baseline, not a product opponent.
  2. `Heuristic` — resource/curve planning, sensible processing, combat evaluation, lethal detection, basic removal/target valuation.
  3. `HeuristicPlus` — limited lookahead/rollout for combat and sequencing; optional simulation-only.
- Bots are deterministic given view, legal actions, seat, and seed (if a policy randomizes among equals, it uses a bot-local seeded PRNG, never hidden state).
- AI decisions must be made from legal actions/descriptors; when a complex pending decision is not enumerable compactly, the engine offers a structured chooser API that still validates through the same submission path.
- Difficulty tiers and UI exposure are deferred (P-13).

---

## 6. Simulation architecture

- `src/sim/` is headless and transport-free. It constructs a match from config (seed, mode, seats, decks, bots), runs the same engine loop as UI/network, and returns a result record.
- A Python orchestrator (`tools/sim.py`) schedules batches, launches parallel Godot processes with fixed seed ranges, and aggregates JSONL result files. Each worker is deterministic; parallelism never affects game outcomes.
- Result record includes match id, seed, mode, seats/teams, factions/coalitions, Leaders/Doctrines, deck ids, winner/draw, turn count, wall-clock duration (for info only), per-card draw/play/process/discard counts, damage/resource curves, invariant errors, and event log hash.
- Reports aggregate with confidence intervals and per-card context; seeds and schedules are stored with the report so any result can be reproduced.
- Simulation must never import UI or network transport.

---

## 7. Networking architecture (M6)

**Model:** one host is authoritative. Clients send action intents; host validates with the same engine, applies legal actions, and sends each client a projection update/events.

```text
Client A ── intent(action_id, type, payload) ──▶ Host session
Client B ── intent(...) ──────────────────────▶   │ validate → engine.submit_action()
                                                   │ broadcast public events / per-seat views
Client A ◀── view/events for seat A (redacted) ───┤
Client B ◀── view/events for seat B (redacted) ───┘
```

- **Transport:** Godot `ENetMultiplayerPeer` on UDP, host binds address/port (documented in `docs/MULTIPLAYER.md`); default LAN/direct-IP support. Tailscale is only the private network path.
- **Lobby:** host creates session; clients connect; host assigns seats/teams or accepts preferences; host selects CPU filling; readiness/deck legality checked on host; match starts only when all seats are ready. Protocol version mismatch is rejected with a clear message.
- **Action reliability:** each client intent carries a monotonically increasing `action_id`; host ignores duplicates and rejects stale/out-of-turn actions. Only one pending decision per seat is normally active; simultaneous requests from multiple seats are queued by the host in arrival order and validated against current state (the first legal request wins; later conflicting requests get a stale/not-your-decision error).
- **State transfer:** send only per-seat `PlayerView` snapshots + public events; never broadcast full state. Snapshot format is versioned JSON (binary packing can be optimized later if profiling shows a need). Public events must not leak hidden identities (e.g., "Opponent set an Operation", not its name).
- **Reconnection:** host keeps seat/session records; a reconnect uses a seat token to resume and receives a fresh `PlayerView` snapshot plus missed public events where available. Disconnect grace period and auto-forfeit policy are defined in M6 (U-08). Host migration is out of scope.
- **Security boundary:** Tailscale provides private connectivity, not game authority. The host validates everything; no client input is trusted. No dedicated public server is required.
- **Networking tests:** multi-process headless peers on localhost exercise full matches, invalid/stale/duplicate actions, hidden-info probes (inspect every outbound payload), reconnect, elimination, mixed CPU, and all modes. Manual Tailscale checklist covers the real network path.

---

## 8. Presentation architecture

- Initial UI is a single Godot project with scenes for Main Menu, Match Setup/Lobby, Match, Deckbuilder, Results; scenes are functional and text-first.
- UI holds a local `PlayerView` and renders it; user input is translated into action intents. In single-player, UI calls the local engine/session; in multiplayer, it sends to the host session. The UI uses the same action path in both.
- Match UI components: hand, battlefield grouped by controller, resources, life, phase/turn indicator, pending-decision prompt, combat staging/blocking UI, log panel, game-over overlay.
- No animations, frame timing, or visual state are required for rules tests. UI tests use the scene boundary and scripted actions only as a smoke check; all logic is tested headlessly.
- Six-player matches must remain readable: compact rows/panels, clear active/defending/eliminated indicators, hover/details for card text, and log filtering. No spatial board or lanes.

---

## 9. Testing architecture

- `tests/run_tests.gd` (headless) discovers test suites and runs `TestCase` files; it exits non-zero on failure and supports `--filter` and `--seed`.
- Tests construct `GameState` fixtures/builders directly, never through UI. Helpers exist for canonical card fixtures, deterministic seats, and scripted matches.
- Layers: unit (engine atoms), integration (multi-system sequences), end-to-end (full seeded matches, multiplayer peers), regression (specific bugs/exploits), simulation smoke (N seeded games), architecture tests (forbidden imports, schema validation).
- Python tools check content and reports independently of Godot where practical.

See [`TESTING.md`](TESTING.md) for commands, gates, and simulation methodology.

---

## 10. Repository layout

```text
project.godot
src/core/        # GameState, GameEngine, Actions, Events, Rules, Effects, PRNG, invariants, views
src/content/     # ContentDB, definition types, loader/compiler, effect & target registry
src/ai/          # BotPolicy interface, RandomLegal, Heuristic, HeuristicPlus
src/sim/         # MatchRunner, batch config, result records, headless entrypoints
src/net/         # HostSession, ClientSession, lobby, seat/team assignment, ENet adapter, projection/transport
src/ui/          # Godot scenes, control scripts, view models
data/schemas/    # JSON Schema definitions
data/generations/gen-01/  # Gen 1 content
data/decks/      # preset/test/sim decks
tests/           # run_tests.gd, unit/, integration/, e2e/, regression/, fixtures/
tools/           # validate_content.py, ci.py, sim.py, report.py, format/lint wrappers
docs/            # design brief, multiplayer runbook, generated guides
.github/workflows/
```

---

## 11. Technical decisions still to finalize

| Topic | Default | When |
| --- | --- | --- |
| PRNG algorithm constants | Engine-owned 32-bit PRNG with masked arithmetic, tested against reference vectors | M2.4 |
| Serialization/canonical JSON details | Sorted keys, explicit nulls, canonical integer formatting, versioned | M2.4 |
| Exact effect/target schema and composition nodes | Closed vocabulary derived from first 30 alpha cards | M1 drafts, M3 freeze for alpha, M4 additive |
| Trigger windows and operation timing | Baseline `GAME_RULES.md` §5/§9 | M2 |
| Network snapshot cadence and payload size | Snapshot + event batches; optimization only after profiling | M6 |
| Bot chooser API for large action spaces | Descriptors + structured pending-decision helpers validated by the same engine | M5 |
| CI Godot download caching | Pin 4.8 stable + checksum; cache between runs | M1 |
