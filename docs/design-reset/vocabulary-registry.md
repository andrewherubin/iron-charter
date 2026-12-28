# Closed-Vocabulary Registry v0 (RESET-04)

**Status:** **Accepted** registry and drift-audit harness for the Gen-1 design reset (decisions D-01..D-16 accepted 2026-12-27 in `DECISIONS.md` §4; D-11 resolved to option B so Edicts are **reserved only / deferred to post-alpha expansion**; grounding review `docs/design-reset/grounding-review.md`). Registry version 0.9.0 adds RESET-17B library hooks pack B (`add_counter`/`remove_counter`/`move_counter` implemented, neutral launch token profiles `citizen_token`/`conscript_token`, intrinsic capability flags `cannot_block`/`must_attack`, `+1/+1` card counter, and scenario hook probes) on top of 0.8.0, which merged RESET-17A player-counter/status operations (`add_counter`, `remove_counter`, `add_status`; `pinned`; player counters `debt`/`ward`/`command`/`leverage`; Debt/Ward/overflow events emitted; zero quarantined gaps) and RESET-16 keyword templates (13 launch keywords compiled at compile time with template-derived cost weights and keyword probes; one launch capability op `breakthrough`, planned for RESET-17C) on top of 0.6.0, which added all eight launch cost components implemented (RESET-14) on top of 0.5.0, which records the RESET-13 canonical event contract/emitters/aliases and marks the six launch decision kinds and five AST nodes implemented (RESET-15) while registering the two log-only decision events (`decision_requested`, `decision_resolved`). Vocabulary counts change by those two decision log events and one keyword capability op, plus the RESET-16 schema/structure extensions for keyword templates and the RESET-17B token/capability/counter entries.
**Authority:** `docs/design-reset/CANONICAL_LEXICON.md` (names, dispositions; accepted launch scope per `DECISIONS.md` §4) plus the current pre-reset engine surface (`EffectExecutor`, `EffectTargeting`, `TriggerSystem`, schemas, cost model, scenario probe). Reserved/cut items remain outside accepted launch scope; this registry does not promote any reserved item.
**Snapshot:** initial registry snapshot `main` at `171a443` (`2026-12-27`), legacy 56-card iteration; integrated with `main` after RESET-02 split cards into per-faction `cards/*.json` loaded via `tools/content_io.py`; schema hygiene cleanup at registry 0.2.0 on `main` at `1228722` (RESET-06); accepted-decisions metadata update at registry 0.3.0 on `main` at `eb76ba6` (2026-12-27); selector/expression handlers implemented at registry 0.4.0 (RESET-11, `src/core/selector_resolver.gd`, `src/core/selector_predicates.gd`, `src/core/expression_evaluator.gd`); canonical event context/emitters/aliases and decision kinds/AST nodes implemented at registry 0.5.0 (RESET-13, `src/core/event_context.gd`, `src/core/event_emitters*.gd`; RESET-15, `src/core/decision_manager.gd`, `src/core/ast_nodes.gd`, `src/core/ast_nodes_support.gd`, `src/core/resolution_frame.gd`); cost components implemented at registry 0.6.0 (RESET-14, `src/core/cost_manager.gd`, `src/core/cost_components.gd`, `src/core/cost_targets.gd`); player counter/status hooks and Debt/Ward events implemented at registry 0.7.0 (RESET-17A, `src/core/library_hooks/*`, `src/core/event_emitters_hooks.gd`, `src/core/event_emitters_state.gd`, `src/core/effect_executor.gd`); keyword template pipeline merged and released at registry 0.8.0 alongside RESET-17A (RESET-16, `data/generations/gen-01/source/keywords/*.yaml`, `tools/content_compile.py`, `tools/card_cost.py`, `src/sim/keyword_probes.gd`, `tests/unit/core/keyword_templates_test.gd`); token profiles, capability flags, `+1/+1` counters, `move_counter`, and reset hook probes implemented at registry 0.9.0 (RESET-17B, `src/core/counter_ops.gd`, `src/core/token_helper.gd`, `src/core/combat_actions.gd`, `src/sim/reset_hook_probes.gd`, `tests/unit/core/reset17b_tokens_counters_test.gd`).
**Scope:** RESET-04 was additive only (registry JSON, Python loader/validator, drift test, this document; no schema/engine/validator/cost/src changes). RESET-06 burns down the RESET-06 quarantine group by removing dead schema vocabulary and aligning the schema enums, `EffectExecutor` dispatch, cost-model keys, and registry entries. RESET-11 implements the 19 launch selector filters (`other` included; reserved `cost_lte` stays fail-closed), 12 selector relations, all 16 expression operators, and legacy trigger condition ids in shared core modules; the drift audit scans those implemented sets and reports 0 drift. RESET-13 implements the canonical event payload contract (`event_id`, `type`, `actor_seat`, `subject`, `source`, `controller`, `amount`, `context`, `turn`, `phase`), canonical emitters for every launch event except the RESET-17A Debt/Ward hook events (since implemented by 17A), compiler-only aliases mapped to canonical ids without duplicate alias emission, schema-v2/source canonical trigger-event enums, event probes, and the `unit_destroyed` snapshot/batch event tests. RESET-15 implements the 6 launch decision kinds in `DecisionManager` and the 5 launch AST nodes in `AstNodes`, plus log-only `decision_requested`/`decision_resolved` events; the drift audit scans those implemented sets and reports 0 drift. RESET-14 implements all 8 launch cost components in `src/core/cost_manager.gd` (schema v2 component-list cost shape and limits shape; drift audit scans `IMPLEMENTED_COMPONENT_IDS`, schema v2 component types, content cost components, and probe cost-component vocab). RESET-17A implements player counter hooks (Debt/Ward/Command/Leverage), Pin/status hooks, `add_counter`/`remove_counter`/`add_status`, and the canonical Debt/Ward/overflow event emitters; schema/common, schema-v2, source, and cost-model enums/weights align with `EffectExecutor`/`EffectHookOps` dispatch, and the legacy alias quarantine is burned down to zero. RESET-16 implements the 13 ownerless launch keyword templates, compile-time literal `AbilitySpec` expansion, schema-v2/source keyword-template extensions, template-derived keyword pricing/explanation, and scenario keyword probes. RESET-17B implements neutral launch token profiles, intrinsic capability flags, `+1/+1` card counters, generic counter ops including `move_counter`, and reset hook probes.

## Files

| File | Purpose |
| --- | --- |
| `data/content/effect-vocabulary.json` | Single closed-vocabulary registry (tables + metadata + placeholders). |
| `tools/vocabulary_registry.py` | Deterministic loader, validator, summary/alias helpers, and read-only repo scanners used by the drift test. |
| `tools/tests/test_vocabulary_drift.py` | Drift audit against engine/schema/cost-model/probe/legacy content; explicit dated `QUARANTINED` legacy gaps; error-path and determinism tests. |
| `docs/design-reset/vocabulary-registry.md` | This document. |

Commands:

```bash
python tools/vocabulary_registry.py
python tools/tests/test_vocabulary_drift.py
python -m unittest discover -s tools/tests -v
python tools/ci.py
```

## Registry format

Top-level metadata (required by the validator):

- `registry_version` - registry format/data revision (`0.1.0` at RESET-04; `0.2.0` after RESET-06 removed dead legacy ops/events; `0.3.0` after the 2026-12-27 accepted-decisions metadata/description update; `0.4.0` after RESET-11 implemented selector filters/relations/expression operators; `0.5.0` after RESET-13 implemented canonical event emitters/aliases/probes and RESET-15 implemented decision kinds/AST nodes and registered decision log events; `0.6.0` after RESET-14 implemented the 8 cost components; `0.7.0` after RESET-17A implemented player counters/status/ops and Debt/Ward events with zero quarantined gaps; `0.8.0` after RESET-16 merged keyword template pipeline entries/cost weights/probes; `0.9.0` after RESET-17B implemented `add_counter`/`remove_counter`/`move_counter`, the two launch token profiles, both capability flags, and the `+1/+1` card counter).
- `rules_version` — label for the target rules baseline (`0.2-reset`, accepted reset delta 2026-12-27 per `DECISIONS.md` §4; normative `GAME_RULES.md` v0.2 text merges with cutover/RESET-23; legacy `GAME_RULES.md` v0.1 remains normative for live legacy content until cutover).
- `rules_version_label`, `classification` (`Accepted`; validator allows `Proposed`/`Accepted`), `authority`, `registry_snapshot`, `status_values` (`launch`, `legacy`, `reserved`), `placeholder_policy`.

Tables (each entry has `id`, `status`, `description`, and `follow_up_wp`; table-specific fields are enforced by the validator):

| Table | Contents / key fields |
| --- | --- |
| `ops` | Effect ops: `params`, `handler` placeholder, `handler_status` (`implemented`/`planned`/`reserved`/`dead`/`legacy`), `cost_weight`, `probe`. |
| `ast_nodes` | Composite AST nodes (`if`, `may`, `choose_one`, `for_each`, `choose`; `schedule` reserved) with field/child metadata; RESET-15 implements the five launch nodes in `src/core/ast_nodes.gd`. |
| `events` | Canonical events and legacy log events: `emitter_status` (`emitted`/`planned`/`emit_if_used`/`module_only`/`legacy`/`dead`), `triggerable`, `aliases` (compiler-only), `cost_weight`, `probe`. RESET-15 adds the non-triggerable log-only events `decision_requested` and `decision_resolved`. |
| `selector_filters` | Parameterized selector predicates/filters (launch list from lexicon §3.10; `cost_lte` reserved; `other` legacy restriction compatibility). RESET-11 implements the launch entries in `src/core/selector_predicates.gd`. |
| `expression_operators` | Condition/expression grammar operators (`all`/`any`/`not`, comparisons, `count`/`ref`/`card_kind`/`event_field`, shared predicates). RESET-11 implements all 16 in `src/core/expression_evaluator.gd`. |
| `conditions` | Legacy named condition ids (`destroyed_nontoken`, `another_card`, `sacrificed_nontoken`), implemented in `ExpressionEvaluator` and delegated from `TriggerSystem` (RESET-11). |
| `cost_components` | Launch cost components (`resources`, `commit`/`exert`, `sacrifice`, `discard`, `exile`, `lose_life`, `spend_counter`, `remove_counter`), all implemented in `src/core/cost_manager.gd` (RESET-14). |
| `decision_kinds` | Launch `choose_cards`/`choose_mode`/`choose_targets`/`confirm`/`pay_cost`/`order_items`, implemented in `src/core/decision_manager.gd` (RESET-15); legacy pending types; reserved kinds. |
| `statuses` | Launch `pinned`; reserved/cut named statuses. |
| `counters.player`, `counters.card` | Player counters (`debt` cap 3, `ward` uncapped/S6 expiry, `command` cap 5, `leverage` cap 6; legacy `shield`; reserved `mandate`) and card counters (`+1/+1`; reserved build/charge/drill). Caps/expiry/overflow references are validated. |
| `capability_flags` | Token intrinsic flags (`cannot_block`, `must_attack`). |
| `tokens` | `citizen_token`, `conscript_token` launch; legacy `ind_worker_token`, `mil_recruit_token`. |
| `keyword_param_types` | `bounded_int` launch (display `N`); reserved non-launch param types. |
| `keywords` | 13 launch keywords with bounded `params.n`, `flagship`, `cross_status`, `cross_notes`, `allowed_card_types`, `trigger_event`, `handler_status`, `cost_weight`, `probe`; 15 legacy keywords; reserved names. |
| `subsystems` | `core_launch_mechanics`, `processing`, `combat_extension` (D-10 accepted), `edicts` (reserved only — deferred by D-11 to post-alpha expansion; not launch). |
| `target_scopes` | Legacy schema `target_scope` values (for drift audit; replaced by selector relations). |
| `selector_relations` | Launch controller relations and player scope tokens (`self`, `friendly`, `opposing`, `any`, `owner`, `event_subject`, `target_player`, `defending_player`, `attacking_player`, `active_player`, `target_opponent`, `each_opponent`). RESET-11 implements all 12 in `src/core/selector_resolver.gd`. |
| `durations`, `processing_destinations`, `timings`, `ability_kinds`, `card_types`, `zones` | Closed supporting tables used by content, probe vocab, schema enums, and cost-model keys. |

Current entry counts (`python tools/vocabulary_registry.py`): **launch 187 / legacy 114 / reserved 62 / total 363** (RESET-06 removed 4 dead legacy ops and 1 dead legacy event; RESET-15 added 2 launch log-only decision events; RESET-16 added 1 launch keyword capability op `breakthrough`; legacy ops 12, legacy events 46).

Notable launch table counts: 16 ops (15 + RESET-16 `breakthrough` static combat capability marker), 5 AST nodes, 55 events (incl. RESET-15 decision log events), 19 selector filters, 16 expression operators, 8 cost components, 6 decision kinds, 1 status, 4 player + 1 card counters, 2 capability flags, 2 tokens, 13 keywords, 12 selector relations, 8 zones.

### Status rules

- `launch` — part of the accepted reset launch vocabulary per `CANONICAL_LEXICON.md` and `DECISIONS.md` §4 (D-01..D-16 accepted 2026-12-27; guardrails G-R1..G-R6; launch vocabulary frozen by G-R2). Must carry complete metadata and a `follow_up_wp`; pending engine/schema work is carried explicitly by `handler_status`/`emitter_status` and `cost_weight`/`probe` placeholders (`TBD:RESET-nn`) rather than by hiding the entry.
- `legacy` — exists in the pre-reset 56-card iteration / schema v1 / legacy engine and is retained for drift coverage and migration. Legacy names are reserved for reset use unless the lexicon explicitly reuses one (`assess`, etc. are launch ids, not legacy). Legacy entries may not carry compiler aliases.
- `reserved` — expansion/cut names held to prevent collisions; **`edicts` and the Edict ops/events are reserved only — deferred by D-11 (2026-12-27) to post-alpha expansion, not built in reset alpha.** No launch card or launch ability may use a reserved entry without a new designer-approved registry PR and decision update (G-R2/G-R6).

### Aliases

Aliases are compiler/importer-only names and never emitted or printed. They live on the canonical entry (`aliases` array) and must:

- attach to a `launch` or `reserved` canonical entry (never a legacy entry);
- be unique within the table, not collide with any canonical id in that table, and not equal their own id.

Examples: events `card_processed -> unit_processed`, `this_attacks -> unit_attacks`, `shield_absorbed -> ward_absorbed`, `debt_collected -> debt_paid`; cost component `exert -> commit`; keyword `toll -> assess`.

### Cost-weight and probe placeholders

`cost_weight` accepts an existing model key (`effect_points.<op>`, `scope_multipliers.<scope>`, `trigger_multipliers.<event>`, `duration_multipliers.<key>`, `destination_multipliers.<dest>`), a legacy keyword reference (`card_cost:<key>`), an explicit placeholder (`TBD:RESET-nn`), or `none` (non-triggerable/telemetry-only). `probe` accepts `scenario_probe:<surface>`, `TBD:RESET-nn`, or `none`. The drift test verifies every non-placeholder key actually exists in `data/sim/card-cost-model.json` and that cost-model keys map back to registry entries; placeholders are reported as `pending` (not drift).

## How to add or change an entry

Per lexicon §2.10, a card PR may not smuggle in vocabulary. A vocabulary PR must:

1. Add/update the entry in `data/content/effect-vocabulary.json` (choose `status`; fill required fields; for engine-backed items set `handler_status`/`emitter_status` honestly; add `aliases` only on the canonical entry; add `follow_up_wp` for remaining work).
2. Add the engine handler/emitter, selector/expression support, cost weight, probe, and AI/telemetry note in the owning work package (RESET-10..18 etc.).
3. Update schema enums / generated data / traceability when the required decision allows; keep legacy entries until the cleanup WP removes them.
4. Add/adjust tests (including drift test expectations) and run `python tools/ci.py`.
5. Bump `registry_version` for data-shape changes. `classification` is `Accepted` for the accepted D-01..D-16 launch scope (`DECISIONS.md` §4, 2026-12-27; D-11 defers Edicts); keep `Proposed` only for an unratified future proposal.

## Drift audit and quarantine rules

`tools/tests/test_vocabulary_drift.py` compares the registry against:

- **Engine (Godot text source of truth):** `EffectExecutor` dispatch ops, `EffectTargeting` op lists/restrictions, `TriggerSystem` conditions, emitted/triggered event literals (including `EventContext.emit(...)` canonical emitter calls in RESET-13), pending decision types, implemented decision kinds/AST nodes (`DecisionManager`/`AstNodes`), duration-normalizer aliases, and `CostManager.IMPLEMENTED_COMPONENT_IDS`.
- **Compiled schema v2 content:** when `data/compiled/gen-01-v2/` exists, the drift audit scans its selector relations/zones, typed keyword params, and effect/trigger vocabulary alongside legacy content.
- **Cost model:** `data/sim/card-cost-model.json` `effect_points`, `scope_multipliers`, `trigger_multipliers`, `duration_multipliers`, `destination_multipliers` keys (mapped back to registry entries).
- **Probe vocabulary:** `src/sim/scenario_probe_vocab.gd` summary/scanned fields and `src/sim/scenario_probe.gd` trigger probe cases/special events.
- **Current content:** every op/trigger/condition/scope/restriction/duration/destination/timing/ability kind/source zone/token/keyword/cost component used by compiled legacy cards (`cards/*.json` loaded deterministically through the shared `tools/content_io.py` loader), Leaders, Doctrines, keywords, and tokens.

The report is deterministic (sorted findings, no timestamps/environment) and has three buckets:

- `drift` — unquarantined mismatch. **Must be zero**; CI fails on any new drift.
- `quarantined` — known legacy/schema gap listed explicitly in the test's dated `QUARANTINED` list with `area`, `item`, `reason`, `follow_up_wp`, and `since`. Matching is exact on `(area, item)`. A quarantine entry that no longer matches an observed finding fails the test (stale entry must be removed), so the list burns down honestly.
- `pending` — informational launch implementation/placeholder work tracked by registry metadata (`planned` handlers/emitters, `TBD:RESET-nn` weights/probes, duration aliases). Not failures.

RESET-04 baseline: **0 drift findings, 14 quarantined legacy gaps, 70 pending launch implementation/placeholder items.**

RESET-06 result: **0 drift findings, 7 quarantined legacy gaps (RESET-13/17A only), 70 pending items.** RESET-06 burned down its 7 entries and removed the dead vocabulary from the schema/registry/cost model: 4 dead schema `effect_op` values (`custom`, `move_to_processing`, `search_deck`, `set_operation`), the duplicate `friendly_permanent` in `target_scope` (schema and cost model), the missing cost-model `scope_multipliers.none` key, and the dead schema `trigger_event` `block_declared`; also removed the dead `ability.targets`/`keyword_ability.targets` schema field (empty and unread in legacy content) and the `handler` field/`custom` schema condition. Schema `effect_op`, `EffectExecutor` dispatch, cost-model `effect_points`, and implemented registry ops now match exactly (25 ops), and cost-model `scope_multipliers` covers every schema `target_scope`.

RESET-11 result: **0 drift findings, 7 quarantined legacy gaps (unchanged), 70 pending items.** Registry 0.4.0 marks the 19 launch selector filters (reserved `cost_lte` excluded), all 12 selector relations, and all 16 expression operators `handler_status: implemented`. The drift scanner extracts implemented filters from `SelectorPredicates.IMPLEMENTED_FILTER_IDS`, relations from `SelectorResolver.IMPLEMENTED_RELATION_IDS`, and operators/legacy condition ids from `ExpressionEvaluator`; engine implemented sets must match registry `handler_status` exactly. Scenario-probe vocabulary now reports selector relation/filter/expression-operator defined/exercised coverage alongside ops/triggers/scopes/durations/timings.

RESET-13 result: **0 drift findings, 2 quarantined legacy gaps (RESET-17A only), 48 pending items.** Registry 0.5.0 marks every non-RESET-17A launch event `emitter_status: emitted` (payload contract + probes in `EventContext`/`EventEmitters`/`EventEmittersCombat`/`EventEmittersState`); the RESET-13 quarantine group (`card_played`, `damage_dealt`, `operation_triggered`, `card_processed`, `tokens_created`) is burned down. Six Debt/Ward-hook events (`debt_paid`, `debt_unpaid`, `debt_overflow`, `leverage_overflow`, `ward_absorbed`, `ward_expired`) remain honestly `planned` for RESET-17A, and legacy `debt_collected`/`shield_absorbed` emissions remain the only quarantined gaps. Schema-v2 and source `trigger_event` enums list exactly the canonical launch triggerable events (aliases are compiler-only); `tools/vocabulary_registry.py` exposes `canonical_event_name` for compiler aliases; scenario probe exposes `scenario_probe:event:<id>` coverage for all 53 launch events.

RESET-15 result: **0 drift findings, 2 quarantined legacy gaps (RESET-17A only), 48 pending items.** Registry 0.5.0 marks the six launch decision kinds and five launch AST nodes `handler_status: implemented`; the drift scanner extracts implemented decision kinds from `DecisionManager.IMPLEMENTED_DECISION_KINDS` and AST nodes from `AstNodes.IMPLEMENTED_AST_NODE_IDS` and verifies launch entries match. Scenario-probe vocabulary now reports decision-kind and AST-node defined/exercised coverage, exercised by deterministic probes in `src/sim/decision_probes.gd`.

RESET-14 result: **0 drift findings, 2 quarantined legacy gaps (RESET-17A only), 48 pending items.** Registry 0.6.0 marks all eight launch cost components `handler_status: implemented`; the drift scanner extracts `CostManager.IMPLEMENTED_COMPONENT_IDS` and schema v2 `cost_component` types and verifies launch entries match. Scenario-probe vocabulary reports cost-component defined/exercised coverage (legacy shorthand costs scan as `resources`; all eight components are exercised by `tests/unit/core/cost_manager_test.gd`).

RESET-17A result: **0 drift findings, 0 quarantined legacy gaps, 36 pending items.** Registry 0.7.0 marks the four launch player counters (`debt`, `ward`, `command`, `leverage`), `pinned`, and `add_counter`/`remove_counter`/`add_status` `handler_status: implemented`; all six remaining Debt/Ward hook events (`debt_paid`, `debt_unpaid`, `debt_overflow`, `leverage_overflow`, `ward_absorbed`, `ward_expired`) are `emitter_status: emitted`. `QUARANTINED` is now empty (legacy `debt_collected`/`shield_absorbed` alias emissions removed; legacy Debt/Shield paths emit canonical events while preserving legacy rules). The remaining `pending` bucket is RESET-46 cost-weight placeholders, duration aliases, and RESET-17B `move_counter` handler work. Schema-v1/v2/source `effect_op` enums and the cost model include the three newly implemented ops (`add_counter_per_point`, `remove_counter_per_point`, `add_status`).

Quarantine is for legacy/schema gaps only, not for launch vocabulary metadata: every launch entry is valid and complete in the registry today; its unimplemented engine handlers/emitters and placeholder weights/probes are declared on the entry and summarized under `pending`.

RESET-16 result: **0 drift findings, 0 quarantined legacy gaps, 36 pending items (merged with RESET-17A; registry 0.8.0).** Registry 0.8.0 marks all 13 launch keywords `handler_status: implemented` in the compile-time template pipeline (`data/generations/gen-01/source/keywords/*.yaml` → schema-v2 `keywords.json`), with `cost_weight: "card_cost:<keyword_id>"`, `probe: "scenario_probe:keyword:<keyword_id>"`, exact LEX §4 descriptions/reminders, and typed bounded `n` params. Keyword cost weights are template-derived via `data/sim/card-cost-model.json` (`keyword_templates`, `effect_points`/`reset_effect_points`, `cost_component_points`); `card_cost.py --explain` / `--explain-keyword` show the expansion. Scenario probe vocabulary adds `keywords_defined` / `keywords_exercised` (all 13 exercised by `src/sim/keyword_probes.gd`). New op `breakthrough` (launch, planned for RESET-17C) is the only added launch vocabulary entry at 0.8.0; RESET-17A’s `add_counter`/`remove_counter`/`add_status` are implemented in the merged tree. Schema v2/source extensions (`event_filter`, expression `condition`, `origin`, `keyword_expansion`, AST/counter/effect fields, `event_binding`, signed placeholders) are registered/scanned with 0 drift.

RESET-17B result: **0 drift findings, 0 quarantined legacy gaps, registry 0.9.0.** `move_counter` and its `reset_effect_points.move_counter_per_counter` cost weight are implemented alongside `add_counter`/`remove_counter`; the two launch token profiles (`citizen_token`, `conscript_token`), both capability flags (`cannot_block`, `must_attack`), and the `+1/+1` card counter are `handler_status: implemented` with token/capability/counter scenario probes. Reset hook probes run in `ScenarioProbe.run_all` under `reset_hook_probes` alongside the RESET-17A `hook_probes`.

## Assumptions and follow-ups

- Engine/schema/cost/probe scans are text-based on purpose for v0 (no Godot runtime needed in Python tests; no edits to engine files). New handlers or schema enums added without a registry entry fail `test_no_unquarantined_drift`.
- `data/content/effect-vocabulary.json` intentionally registers all current legacy vocabulary as `legacy` so drift checks can distinguish "known legacy" from "new/unregistered"; RESET-06 removed the dead enums and burned down its quarantine group, RESET-13 burned down the event-contract group and canonicalized all emitters/probes, RESET-17A burned down the final Debt/Ward alias group and implemented player-counter/status hooks, and RESET-16/10/11/12/14/15/17B/17C/46 consume the launch entries. RESET-21 (Edicts) is **deferred by D-11**, so the reserved Edict entries are not part of launch implementation work.
- Schema formatting/codegen from this registry is deliberately out of scope for RESET-04; later WPs read the same tables.
