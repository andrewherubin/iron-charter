# Implementation note: capability flags + decision-dense card primitives (2026-12-28)

**Classification:** Implementation choice / engine-primitive expansion within the accepted reset scope. It does not change the live 65-card alpha pool, the 13-keyword launch set, counters/statuses/zones, or reserved/deferred concepts. Registry version **0.11.0**. Synthetic engine golden replay hash remains `58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf` (no migration).

## 1. Capability flags are a registry-driven closed vocabulary

Capability flags are intrinsic, non-removable properties authorable on **any Unit card, Leader, or token profile** via source YAML `capability_flags` and schema-v2 `capability_flags`. They are not keywords and not statuses.

| Flag | Declarative modifier | Semantics |
| --- | --- | --- |
| `cannot_block` | deny `block` | Cannot be declared as a blocker. |
| `must_attack` | require `attack` | Must be declared as an attacker if able (ready, not sick/committed/pinned, legal defender exists). |
| `cannot_be_blocked` | deny `be_blocked` | No blocker may be assigned; resolves as unblocked (full power; Breakthrough no extra). Overrides `must_be_blocked` on the same card (deny beats require). |
| `must_be_blocked` | require `be_blocked` | Defending player must assign at least one legal blocker if able; deterministic declaration-order semantics in `GAME_RULES.md` §6.3. |

### Architecture

- **Data/validation:** `data/content/effect-vocabulary.json` (`capability_flags`, all `status: launch`, `handler_status: implemented`, probes `scenario_probe:capability_flag:<id>`) is the registry source. Source/schema-v2 card/leader/token schemas declare the same closed enum; `tools/content_compile.py` emits sorted flags; `tools/content_lint.py` validates flags from the registry allow-list and rejects flags on non-Unit cards (tokens/Leaders allowed); `tools/tests/test_combat_and_decision_expansion.py` asserts schema enums and runtime ids match the registry.
- **Runtime evaluation:** `src/core/capability_rules.gd` (`CapabilityRules`) defines, per flag, presentation metadata (label/badge/tooltip/color) plus declarative `modifiers: [{action, mode: "deny"|"require"}]`. Callers use generic `action_denied(card, action)` / `action_required(card, action)` (deny takes precedence) or typed helpers (`can_block`, `can_be_blocked`, `must_attack`, `must_be_blocked`, `cannot_be_blocked`). Flags are read from intrinsic `capability_flags` (array or dictionary) plus `granted_capability_flags` (extension seam for future grant/aura effects).
- **Single consumer layer:** `DerivedState` wraps `CapabilityRules`; `CombatActions`, `LegalActions`, AI scoring, UI badges/combat preview all query `CapabilityRules`/`DerivedState`. No hardcoded per-flag branches live in combat/UI/AI.
- **Combat enforcement:** `CombatActions.validate_assign_blockers` rejects assignments to `cannot_be_blocked` (`UNBLOCKABLE_ATTACKER`) and enforces each pending defender's `must_be_blocked` coverage for that defender's own complete submission (`MUST_BE_BLOCKED_REQUIRED`); pending submissions remain hidden from other seats in `PlayerView` until all defenders submit, then commit and reveal atomically in APNAP order. `validate_skip_blocks` accepts only pending defenders and rejects a skip while that defender has an unmet requirement (`MUST_BE_BLOCKED_REQUIRED`); non-defenders (including the attacker) are rejected with `NOT_DEFENDING_PLAYER`. Legal block-action enumeration offers each pending defender its own blockers/skip (skip omitted when a requirement exists), excludes unblockable targets and invalid allocations, and always includes a deterministic greedy covering assignment. `_resolve_blocked` defensively treats any assignment to an unblockable attacker as unblocked.
- **AI/UI/PlayerView:** AI blocker pool/attack valuation/block utility account for evasion, mandatory block, and fixed forced blocking choice; UI adds generic flag badges from `CapabilityRules.definition`, preview flags/line suffixes, block-step mandatory prompt; `PlayerView` projects `capability_flags` on canonical card instances (existing projection mechanism).
- **Probes:** `ResetHookProbes` probes all four flags including intrinsic Unit flags and precedence (`cannot_be_blocked` over `must_be_blocked`); `ScenarioProbeVocab` flag list mirrors registry.
- **Doctrine v2 / conditional static composition:** capability flags flow through `DerivedState.can_block`/`can_attack`, which the `can_block`/`can_attack` selector filters call, so conditional static abilities and Doctrine static expressions evaluated by the shared `ExpressionEvaluator`/`SelectorResolver` can test capability-backed board state (covered by `combat_capability_flags_test.gd::test_capability_filters_compose_with_conditional_static_aura`). Static/Doctrine capability grants still use the documented `granted_capability_flags` seam rather than a new live effect op.

### Adding a new capability later

1. Add a `capability_flags` entry to `data/content/effect-vocabulary.json` (`status: launch`, `scope`, `handler_status: implemented`, `cost_weight: none`, `probe`, description).
2. Add the id to the closed schema enums in `data/schemas/source/{card,leader,token}.schema.json` and `data/schemas/schema-v2/{card,leader,token}.schema.json`.
3. Add a `DEFINITIONS` row in `src/core/capability_rules.gd` with UI metadata and declarative action modifiers. If the new capability is a new kind of rule (e.g., damage restriction/protection/ability grant), add a dedicated hook in `CapabilityRules` and consume it from the single owning rule module; do not branch on flag ids in UI/AI/combat.
4. Extend `DerivedState`/combat/AI/UI helpers only through `CapabilityRules`; update `tests/unit/core/combat_capability_flags_test.gd` + Python drift/schema tests and probes. Static “all friendly units have X” auras can later feed `granted_capability_flags` during recompute or pass state into an extended `CapabilityRules` source resolver; that seam is intentionally not yet wired to an effect op to avoid scope creep.
5. Update `GAME_RULES.md`, `docs/CARD_SYSTEM.md`, `docs/rules-traceability.md`, `docs/design-reset/vocabulary-registry.md`, and this note.

## 2. Decision-dense card tools hardened (no new vocabulary)

The existing launch AST (`if/else`, `may` + optional cost, `choose_one`, `for_each`, `choose`) and 8 cost components are now verified end-to-end on ordinary cards of every type.

- **Authoring/shape validation:** source/schema-v2 common effect schemas gained `allOf` structural requirements for AST nodes; `content_compile._validate_ast_effect_shape` emits `INVALID_AST_NODE` with clear messages; `AstNodes` runtime shape validation remains the runtime guard.
- **Gap fixed:** compiler/validator previously required a named selector for target-requiring ops even when an AST body used `target_from` (`for_each_item`, `chosen`, event bindings). Both now allow `target_from`.
- **Gap fixed:** compiler rules-text renderer had no renderer for `choose_one`, `for_each`, or `if/else` branches, forcing every modal/iterative card to hand-write text. Deterministic renderers were added (`for each <selector>, <body>`, `choose one — <mode A> or <mode B>`, conditional branches).
- **Gap fixed:** lint text↔op alignment did not account for `lose_life` inside cost component arrays (e.g., "may lose 2 life to..."), falsely flagging legal cards. Lint now treats `lose_life` cost components as life-loss ops for alignment.
- **Probes/AI:** decision probes now cover component-cost `pay_cost` and modal `choose_one`; AI default answers for modal/pay-cost decisions are tested deterministic; `decision_dense_runtime_test.gd` drives schema-v2 defs through `ContentRuntime` and validated engine actions for Directive modal, Unit triggered `may` with every cost component, Infrastructure activated `lose_life`, `if/else` + `for_each`, and selector-filter conditions (`can_block`, `can_attack`, `other`).

## 3. Board-state condition plumbing for anti-stall/decision cards

Added two closed launch selector filters: `can_block` and `can_attack`. They reuse `DerivedState.can_block`/`can_attack`, so they automatically respect readiness, commitment, Pin, summoning sickness (attack only), and capability flags (`cannot_block`). Data cards can now express:

- “if the defending player has no blockers” — `eq(count(selector {controller: defending_player, zone: battlefield, kinds: [unit, leader], filters: [can_block]}), 0)`
- “if you control no other units” — `eq(count(selector {controller: friendly, zone: battlefield, kinds: [unit], filters: [other]}), 0)` (with `other` excluding the ability source)
- board-count/ratio conditions via `count` on arbitrary selectors.

Together with the new flags, this unlocks evasive reach, mandatory-block vanguards, anti-swarm pressure, and “empty-board/undefended” payoffs without new subsystems or keywords.

## 4. Tests / gates

- New GDScript tests: `tests/unit/core/combat_capability_flags_test.gd` (9), `tests/unit/core/decision_dense_runtime_test.gd` (5); expanded `tests/unit/ui/combat_extension_ui_test.gd`, `tests/unit/ai/combat_extension_ai_test.gd`; scenario probe suite unchanged contract.
- New Python tests: `tools/tests/test_combat_and_decision_expansion.py` (8 tests covering registry/schema drift, valid/invalid flag authoring, valid/invalid modal/cost authoring across Unit/Directive/Operation/Infrastructure, lint/rules text).
- Full gate: `python tools/ci.py` with `GODOT_BIN` set to Godot 4.8 headless; golden hash unchanged. Remaining follow-ups: curated cards using the new primitives, static/aura capability grants (extension seam documented above), and designer review of the curated mechanic collection.
