# RESET-17C — Combat Extension (Breakthrough N and Block-Trigger Window)

**Status:** Implementation record for accepted reset scope (`D-10`; `CANONICAL_LEXICON.md` §3.8, §4.5–4.6; `ROADMAP.md` §4 RESET-17C). Legacy `GAME_RULES.md` v0.1 §6 remains normative for live legacy content; the normative v0.2 rules text merges with cutover/RESET-23. `GAME_RULES.md` §6 carries a short draft delta note and `docs/rules-traceability.md` maps §6.7 to these tests.

## Modules

- **`src/core/combat_modifiers.gd` (new, headless, deterministic):** closed combat-extension helpers (`apply_card_combat_fields` keeps card keyword/combat state setup out of `engine.gd`).
  - `normalize_keyword_refs` canonicalizes legacy v1 `{id, amount}` and schema v2 `{id, params:{n}}` keyword refs.
  - `breakthrough_amount(card)` / `vigil_amount(card)` read keyword refs (`keywords`/`keyword_refs`, direct `breakthrough`/`vigil`, `combat_keywords`/`combat`, static marker abilities, plus raw triggered `unit_blocks` `modify_stats` negative power for Vigil preview).
  - `compute_attack_assignment(power, breakthrough_n, blockers)` is the single deterministic blocked-attacker algorithm: `L = sum(lethal)` (toughness minus marked damage), lethal-first allocation in blocker order, `X = max(0, max(0,power) − L)`, `player_damage = min(N, X)`, remaining excess `X − min(N, X)` to the last blocker; total blocker + player damage equals non-negative power. No prompt/choice.
  - `preview_attack` / `preview_blocked_attack` power UI/AI combat previews with the same arithmetic.
  - `event_attacker_id` / `attacker_is_attacking` / `has_implicit_event_target` support block-window triggers targeting the blocked attacker (`target_from: "event_attacker"` or target scope/path), fizzling when the attacker left the battlefield or is no longer in the current declarations.
- **`src/core/combat_actions.gd`:** block events now emit whenever all defenders finish (including via `skip_blocks`), then `_open_block_trigger_window` parks the combat decision in `state.deferred_combat`, APNAP-sorts queued triggers, and resolves them before damage; block-window triggers can open trigger-order/target decisions while combat waits. `_resolve_blocked` calls `CombatModifiers.compute_attack_assignment` with final effective power after Vigil/modifiers and returns Breakthrough player damage; `apply_resolve_combat` adds it to the simultaneous player-damage batch through the canonical `EffectExecutor.apply_damage_to_player` path (ordinary `damage_dealt{kind:"combat"}`, not life loss). Blockers still deal simultaneously regardless of destruction. Forced-attacker rules consume RESET-17B's `forced_attacker_ids` / `has_forced_attackers` / `MUST_ATTACK_REQUIRED` contract (Combat end-phase and attack declarations included).
- **`src/core/trigger_system.gd`:** stable APNAP sort for the block window; ability `condition` and `event_filter` evaluation (merged with RESET-16's `_ability_trigger_passes`); `promote_deferred_combat` restores a `"resolve"` window without reopening blocks.
- **`src/core/engine.gd` / `src/core/content_runtime.gd`:** preserve normalized keyword refs, `event_binding`, and raw combat config on runtime configs/card instances (legacy/v2 parity preserved); RESET-17B forced-attacker engine rejection (`MUST_ATTACK_REQUIRED`) applies in Combat.
- **`src/core/legal_actions.gd`:** RESET-17B's forced-attacker legal-action enumeration (forced attackers included in every offered declaration; caps/presets cannot hide them; `end_phase` omitted while forced attacker able).
- **`src/core/effect_targeting.gd` / `ast_nodes.gd` / `ast_nodes_support.gd`:** implicit event-attacker targeting is resolved by the bounded AST interpreter without prompting and skipped if the attacker is gone/no longer attacking.
- **`src/ui/combat_ui.gd`:** public `combat_preview` plus internal preview lines (effective power, lethal per blocker, Breakthrough cap/player damage), appended to combat summary/status only when cards expose stats/keywords. (`render_attack_builder` is internal `_render_attack_builder` so the file stays within the lint public-method cap.)
- **`src/ai/mechanics_scoring.gd` / `src/ai/heuristic_bot.gd`:** `blocked_attack_preview`, `breakthrough_player_damage`, `action_deals_lethal`, `attack_block_outcome`; heuristic attack/block scoring accounts for Breakthrough excess and Vigil power reduction (Breakthrough lethal search).
- **`src/sim/scenario_probe.gd` / `src/sim/combat_extension_probes.gd`:** `run_combat_extension_probes` wrapper delegates to `CombatExtensionProbes.run` (arithmetic, marked lethal, Vigil block-window engine flow, `must_attack` forced attack legality); included in `run_all` results/errors.

## Interface notes for parallel WPs

- **RESET-16 keyword templates:** Breakthrough is recognized from preserved keyword refs (`{"id":"breakthrough","params":{"n":N}}`), the compiled `static` ability `op: "breakthrough"` with `amount: N`, or a marker ability (`keyword`/`keyword_id`/`id`/name starting `breakthrough`). Vigil compiles as a `unit_blocks` triggered ability with `event_filter` and selector `event_binding: "attacker"`; `ContentRuntime` preserves `event_binding` into the runtime target spec and RESET-17C binds it to the trigger's blocked attacker without a prompt (`target_from: "event_attacker"` / target scope/path `event_attacker`/`event.attacker` are also accepted). `Vigil N` applies via the existing temporary `modify_stats` modifier (`duration: until_end_of_turn`), so modifiers expire at End E2 and `DerivedState` recomputes power (may go below 0; damage floor 0).
- **RESET-17B tokens/flags:** combat consumes `capability_flags` and `DerivedState._must_attack_now` (forced attackers) and existing `cannot_block` handling; token profile definitions/schema remain owned by RESET-17B.
- **RESET-17A Ward:** no Ward absorption logic is implemented here. Breakthrough player damage enters `EffectExecutor.apply_damage_to_player`, so RESET-17A's Ward hook absorbs it 1-for-1 automatically (and `lose_life` likewise bypasses it). After merging RESET-17A, the acceptance test verifies Ward absorbs Breakthrough damage through that canonical path and emits `ward_absorbed` before remaining life loss (`damage_dealt{kind:"combat"}`, never `life_lost`).

## Legacy parity / golden replay

No legacy content uses `unit_blocks`, `unit_blocked`, `breakthrough`, `vigil`, or `must_attack`, and block-window folding is skipped when no triggers are queued. The legacy golden replay state hash remains `58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf` (no intentional migration). Card instances built from content now carry normalized `keywords`; legacy v1 and compiled v2 runtime configs normalize identically (schema-v2 runtime parity tests stay green), while synthetic legacy golden configs without keywords are byte-identical.

## Tests

- `tests/unit/core/combat_extension_test.gd`: blocked/unblocked, Breakthrough single/multi-blocker lethal-first with marked damage and explicit order, cap/excess-to-last, 0/negative power floor, Vigil single/stack/trigger-order/negative power/`event_filter`, attacker removed before resolution, source left play, attacker no longer attacking, `unit_blocked` window trigger, Ward absorption through canonical player-damage path, `must_attack` matrix, multi-defender window wait + APNAP, keyword-ref normalization.
- `tests/unit/ui/combat_extension_ui_test.gd`: effective power/lethal/Breakthrough preview (`combat_preview`, internal preview lines) and combat status/summary text; unblocked and reduced-power preview.
- `tests/unit/ai/combat_extension_ai_test.gd`: AI preview with Vigil/Breakthrough, heuristic bot Breakthrough lethal attack through a blocker, no-Breakthrough control.
- `tests/unit/sim/combat_extension_probe_test.gd`: scenario probe coverage.
- Existing combat, trigger, event-context, schema-v2 parity, and golden replay suites remain green.

## Assumptions / follow-ups

- `event_attacker` implicit targeting is an implementation choice (no new vocabulary registry entry; `target_from` is already an AST/effect mechanism).
- RESET-16 keyword templates should use the documented interface above; merge conflict resolution should keep one Breakthrough recognizer and one Vigil template target mapping.
- RESET-17B token flags/schema are consumed from `capability_flags`/`DerivedState`; `must_attack` forced attackers are enforced in combat/legal actions and merge conflicts with 17B should keep both the flag definitions and these checks.
- Broader UI presentation (reminder text, counters) remains RESET-22; Edicts remain deferred (D-11).
