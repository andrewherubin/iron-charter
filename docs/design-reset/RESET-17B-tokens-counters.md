# RESET-17B — Tokens, Capability Flags, +1/+1 Counters, move_counter

**Status:** Implementation record for accepted reset scope (`CANONICAL_LEXICON.md` §1.3–1.4, §3.3–3.4, §3.8, §3.12, §4; `ROADMAP.md` RESET-17B; D-04/D-10 context).
**Modules:** `src/core/token_helper.gd`, `src/core/counter_ops.gd` (new), `src/core/derived_state.gd` (existing counter/flag implementation consumed), `src/core/combat_actions.gd`, `src/core/legal_actions.gd`, `src/core/engine.gd`, `src/core/effect_executor.gd`, `src/core/effect_targeting.gd`, `src/core/ast_nodes*.gd`, `src/core/content_runtime.gd`, `src/ai/heuristic_bot.gd`, `src/sim/reset_hook_probes.gd` (new), `src/sim/scenario_probe*.gd`.
**Schema/content:** schema v2 and source token/common schemas add `capability_flags` and the `add_counter`/`remove_counter`/`move_counter` effect vocabulary (with `counter`, `source`, `destination` selector slots/inline selectors, and required-field conditionals); YAML source defines neutral `citizen_token` (1/1, no flags) and `conscript_token` (1/1, `cannot_block` + `must_attack`); compiled dev outputs regenerate via `content_compile.py`. Legacy archived tokens (`ind_worker_token`, `mil_recruit_token`) and the legacy 56-card content are unchanged.

## Tokens

- `create_token` uses registered token profiles (`citizen_token`, `conscript_token`). Tokens enter the battlefield ready, face-up, summoning sick, with `is_token = true`; capability flags are copied as card intrinsics, not statuses.
- Creation emits one `token_created` batch event (`token_profile`, `count`, `controller`) plus one `permanent_entered_battlefield{reason:"token"}` per token; tokens never emit `unit_deployed`.
- Tokens cannot be processed (`CARD_NOT_PROCESSABLE`, also excluded from legal process actions) and vanish on any leave-play path with no Graveyard/Exile entry event. For the two launch token profiles the legacy exile marker `card_exiled{token:true,to_exile:false}` is also suppressed; legacy custom tokens keep the historical marker path so legacy tests stay green.
- Tokens can be chosen for sacrifice, receive `+1/+1` counters, and move counters. Destroyed/sacrificed tokens emit `unit_destroyed`/`unit_sacrificed` with the token marker but no `card_entered_graveyard`.

## Capability flags and forced attackers

- `cannot_block` already blocks block declaration through `DerivedState.can_block`; combat validation, legal-action blocker options, and AI blocker scoring respect it.
- `must_attack` forced attackers are computed by `CombatActions.forced_attacker_ids(state, actor)`: battlefield, unit/leader, ready, not sick/committed/pinned, capability flips, and at least one legal defending player exists.
- Attack declarations must include every able forced attacker (`MUST_ATTACK_REQUIRED`); ending Combat without declaring is rejected while such an attacker exists. Legal attack options always include forced attackers and never drop them to combo caps (large-board fallback presets include all ready attackers). Controller target choice is preserved.
- `CombatActions.legal_attack_targets` is the shared target rule for validation and legal actions. The heuristic bot chooses a legal declaration containing forced attackers even when every attack outcome is unfavorable.

## Counters

- `+1/+1` is the launch card counter: effective P/T = base + counters + layered modifiers; base stats are never mutated. Counters clear on zone change (emitting `counter_removed{reason:"left_battlefield"}`) and vanish with tokens.
- `add_counter` / `remove_counter` (`CounterOps`) support card counters (`+1/+1` on battlefield units/leaders) and player counters (`debt`, `ward`, `command`, `leverage` through `DerivedState` maps, caps/overflow intact). `remove_counter` removes up to the available amount for effects (cost removal remains exact via `CostManager`).
- `move_counter` moves up to N counters of one kind between two distinct friendly battlefield units in one direction through `DerivedState._move_card_counter`; it emits `counter_moved` only (never `counter_added`/`counter_removed`), never creates net counters, rejects invalid/same/opposing targets, and recomputes derived stats. Supports explicit target pairs (`source_instance_id`/`destination_instance_id`, etc.) and selector-based `source`/`destination` references.
- Effect targeting (`EffectTargeting`) classifies counter ops by counter scope (card vs player), so selectors/legal actions/AST target resolution route player counters to players and card counters to cards. `move_counter` resolves as a pair op.

## Registry, probes, and tests

- Registry 0.9.0 marks `add_counter`/`remove_counter`/`move_counter`, the two launch token profiles, both capability flags, and the `+1/+1` card counter implemented with scenario probes; cost-model keys `effect_points.add_counter_per_point`, `effect_points.remove_counter_per_point`, and `reset_effect_points.move_counter_per_counter` back the three ops.
- `ScenarioProbe.run_all` now runs `ResetHookProbes` under `reset_hook_probes` (alongside RESET-17A `hook_probes`; `scenario_probe:event:*` event surface remains; token/capability/op hook probes exposed via `ScenarioProbeVocab.hook_probe_summary()`).
- Tests: `tests/unit/core/reset17b_tokens_counters_test.gd`, `tests/unit/architecture/reset17b_boundary_test.gd`, `tools/tests/test_reset17b_tokens_counters.py`, plus schema fixtures. Legacy `golden_replay_test.gd` hash remains `58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf` (unchanged).

## Follow-ups / out of scope

- Keyword templates (Muster/Refit/Buyout/Conscript card text) land in RESET-16/RESET-40..44; this WP tests raw abilities only.
- Debt/Ward lifecycle hooks and Start S1–S9 are owned by RESET-17A (merged); this branch routes player counter ops through the shared RESET-17A hooks (`DebtHook`/`PlayerCounters`) so caps/overflow and canonical Debt events stay single-sourced.
- Breakthrough/Vigil combat extension remains RESET-17C; combat_actions edits here are flag/forced-attacker only.
- UI token visuals, counter badges, and keyword tooltips remain RESET-22.
