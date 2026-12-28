# RESET-16 — Keyword Template Pipeline and 13 Launch Keyword Templates

**Status:** Implementation record for accepted reset scope (`CANONICAL_LEXICON.md` §1.1, §2, §4; D-01, D-11). Edicts and keyword grants are out of scope. Merged with RESET-17A on `main` (registry 0.8.0): 17A supplies player counters, `add_counter`/`remove_counter`/`add_status`, Debt/Ward events, and the Start S1-S9 pipeline; RESET-16 keeps `move_counter`/`breakthrough` marked planned for 17B/17C.
**Modules:** `data/generations/gen-01/source/keywords/*.yaml` (13 data-only templates), `tools/content_compile.py` (compile-time expansion), `tools/card_cost.py` + `data/sim/card-cost-model.json` (template-derived pricing/explanation), `data/content/effect-vocabulary.json` (registry 0.7.0), `src/core/content_runtime.gd` (literal compiled abilities; legacy runtime expansion preserved), `src/core/trigger_system.gd` (`event_filter`), `src/sim/keyword_probes.gd` + `scenario_probe_vocab.gd` (keyword probes).

## Pipeline

1. Keyword definitions are ownerless YAML data (no `faction`; optional catalog `origin` only), with typed `params.n` bounds/default/elite_max, exact §4 reminder template, and schema-v2 `abilities` using `{n}` placeholders (including signed `-{n}`).
2. `content_compile.py` validates source/schema and launch bounds, derives `cost_points_per_amount` from the template when not authored, and compiles keywords to schema-v2 `keywords.json`.
3. Card/Leader keyword refs are normalized to `{id, params:{n}}` and expanded **once at compile time** into literal canonical `AbilitySpec` abilities placed in the compiled `abilities` array (tagged `keyword_id`, keyword abilities first). Compiled definitions with keywords carry `keyword_expansion: "literal"`; `keywords` refs remain for metadata/lint/text.
4. `ContentRuntime` skips runtime keyword expansion when `keyword_expansion: "literal"` and consumes literal abilities; legacy v1 and legacy compiled v2 keyword refs still expand at runtime. Literal keyword abilities preserve `event_filter`, expression `condition`, `resolve_after_leave`, `keyword_id`, and named `selectors` (legacy runtime hashes unchanged).
5. `TriggerSystem` evaluates `event_filter` in addition to `condition` for triggered abilities. `ExpressionEvaluator` resolves self-subject, actor-seat and active-seat expressions against event/trigger context.
6. `card_cost.py` expands each keyword template for the card's actual `N`, prices the expanded ability through shared weights, applies the per-keyword `keyword_templates.by_keyword.<id>.cost_multiplier`, and includes `keyword_expansions` in breakdown/`--explain` output. `--explain-keyword <id> [--n]` prints a single template expansion.

## Canonical templates (summary)

Exact reminder wording, bounds and `AbilitySpec` shapes are documented in `docs/CARD_SYSTEM.md` §10.3 and asserted by `tools/tests/test_keyword_templates.py` and `tests/unit/core/keyword_templates_test.gd`.

- Muster: `unit_deployed` self filter → `create_token(citizen_token, N)`.
- Assess: `unit_attacks` self filter → `add_counter(debt, N)` to `defending_player` player selector.
- Warrant: `unit_attacks` self filter, `may` → `add_status(pinned)` targeting opposing unit with `power_lte N`.
- Command: `unit_deployed` self filter → `add_counter(command, N)` to self controller player.
- Vigil: `unit_blocks` self filter → `modify_stats(attacker, -N/+0, until_end_of_turn)` with selector `event_binding: attacker`.
- Breakthrough: static marker `breakthrough(amount=N)` (no trigger/prompt).
- Mobilize: `unit_processed` with `actor_seat == source.controller` → `modify_stats(self, +N/+0, until_end_of_turn)`.
- Assemble: `turn_started` with `active_seat == source.controller`; `may` cost `{type:commit,target:self_unit}` → `create_token(citizen_token, N)`.
- Refit: `unit_deployed` self filter; `may` → `choose(other_unit)` + `move_counter(+1/+1, N, up_to, direction:either)` between `source_unit`/`other_unit`.
- Collect: `unit_attacks` self filter; condition `gte(ref player.defending_player.debt, 1)` → `modify_stats(self, +N/+0, until_end_of_turn)`.
- Buyout: `unit_deployed` self filter; `may` cost `{type:sacrifice,target:other_unit}` → `add_counter(+1/+1, N, self_unit)`.
- Extort: `unit_attacks` self filter → `add_counter(leverage, N)` to self controller player.
- Fallback: `unit_destroyed` filter `subject == source AND not is_token(source)`, `resolve_after_leave: true` → `create_token(citizen_token, N, owner)`.

## Hook contracts for RESET-17A / 17B / 17C

See `docs/CARD_SYSTEM.md` §10.6 for the full table. Key contract points:

- **17A (landed on main)**: `add_counter` player targets (`debt`, `command`, `leverage`) with caps/overflow/events; `add_status(pinned)` on opposing unit/leader via `DerivedState.add_status`/`StatusHooks`; optional auto-skip when no legal target; Mobilize/Collect trigger filters/conditions evaluated at trigger resolution; Fallback destroyed-only snapshot semantics (with 17B/17C runtime token/combat pieces).
- **17B**: `move_counter` op resolves `source`/`destination` selector slots, honors `direction` (`source_to_destination`/`destination_to_source`/`either`), `up_to`/N cap, and the `choose` selection/decline in AST context, moves 1..min(N, available counters), emits `counter_moved` only, auto-skips when no pair/counters; `may` cost component arrays (`commit`/`sacrifice`) paid through `CostManager.pay_cost_offer` / `pay_trigger_cost` via `pay_cost` (wiring landed 2026-12-28), including Assemble's Exert at `turn_started` (Start S8/S9) and Buyout sacrifice. See `slice_engine_fixes_test.gd` and updated slice probe.
- **17C**: block-trigger window resolves `unit_blocks` before damage; selector `event_binding: "attacker"` binds to event context `attacker_instance_id`; Vigil `modify_stats` stacks and fizzles when source left/attacker no longer attacking. Breakthrough static op detection at damage assignment: lethal-first to ordered blockers, then `min(N, max(0, power - total_lethal))` to defending player, remainder excess to last blocker; Ward absorbs damage; no prompt; cap N per combat; final power after Vigil.
- **Events/triggers**: Muster is executable today (runtime test covers self filter, tokens, no retrigger on another unit's deploy); Fallback relies on `unit_destroyed` snapshot-before-leave resolution owned with 17C/17A.

## Assumptions and follow-ups

- Keyword pricing multipliers default to 1.0; calibration of per-keyword and reset-op weights belongs to RESET-46.
- Schema-v2 AST/counter/effect fields are expressive enough for keyword templates; deeper schema closure/UI validation can be tightened in later schema work without changing these templates.
- Runtime execution tests for keywords requiring 17A/B/C ops land with those packages; RESET-16 provides compile/expansion/probe coverage and Muster runtime coverage.
- No Edicts, no keyword grants, no new keywords beyond the accepted 13, no card/Leader/Doctrine content authored here.
