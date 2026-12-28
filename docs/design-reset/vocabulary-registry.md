# Closed-Vocabulary Registry v0 (RESET-04)

**Status:** **Proposed** registry and drift-audit harness for the Gen-1 design reset.
**Authority:** `docs/design-reset/CANONICAL_LEXICON.md` (names, dispositions) plus the current pre-reset engine surface (`EffectExecutor`, `EffectTargeting`, `TriggerSystem`, schemas, cost model, scenario probe). Where the lexicon is Proposed, this registry is Proposed; it does not promote anything to Established.
**Snapshot:** initial registry snapshot `main` at `171a443` (`2026-12-27`), legacy 56-card iteration; integrated with `main` after RESET-02 split cards into per-faction `cards/*.json` loaded via `tools/content_io.py`.
**Scope:** additive only. RESET-04 adds the registry JSON, its Python loader/validator, the drift test, and this document. It does not change schemas, engine behavior, `tools/validate_content.py`, `tools/card_cost.py`, or `src/`.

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

- `registry_version` — registry format/data revision (`0.1.0` at RESET-04).
- `rules_version` — label for the target rules baseline (`0.2-reset`, Proposed reset delta; legacy `GAME_RULES.md` v0.1 remains normative for live legacy content until cutover).
- `rules_version_label`, `classification` (`Proposed`), `authority`, `registry_snapshot`, `status_values` (`launch`, `legacy`, `reserved`), `placeholder_policy`.

Tables (each entry has `id`, `status`, `description`, and `follow_up_wp`; table-specific fields are enforced by the validator):

| Table | Contents / key fields |
| --- | --- |
| `ops` | Effect ops: `params`, `handler` placeholder, `handler_status` (`implemented`/`planned`/`reserved`/`dead`/`legacy`), `cost_weight`, `probe`. |
| `ast_nodes` | Composite AST nodes (`if`, `may`, `choose_one`, `for_each`, `choose`; `schedule` reserved) with field/child metadata. |
| `events` | Canonical events and legacy log events: `emitter_status` (`emitted`/`planned`/`emit_if_used`/`module_only`/`legacy`/`dead`), `triggerable`, `aliases` (compiler-only), `cost_weight`, `probe`. |
| `selector_filters` | Parameterized selector predicates/filters (launch list from lexicon §3.10; `cost_lte` reserved; `other` legacy restriction compatibility). |
| `expression_operators` | Condition/expression grammar operators (`all`/`any`/`not`, comparisons, `count`/`ref`/`card_kind`/`event_field`, shared predicates). |
| `conditions` | Legacy named condition ids (`destroyed_nontoken`, `another_card`, `sacrificed_nontoken`) pending expression compilation (RESET-10/11). |
| `cost_components` | Launch cost components (`resources`, `commit`/`exert`, `sacrifice`, `discard`, `exile`, `lose_life`, `spend_counter`, `remove_counter`). |
| `decision_kinds` | Launch `choose_cards`/`choose_mode`/`choose_targets`/`confirm`/`pay_cost`/`order_items`; legacy pending types; reserved kinds. |
| `statuses` | Launch `pinned`; reserved/cut named statuses. |
| `counters.player`, `counters.card` | Player counters (`debt` cap 3, `ward` uncapped/S6 expiry, `command` cap 5, `leverage` cap 6; legacy `shield`; reserved `mandate`) and card counters (`+1/+1`; reserved build/charge/drill). Caps/expiry/overflow references are validated. |
| `capability_flags` | Token intrinsic flags (`cannot_block`, `must_attack`). |
| `tokens` | `citizen_token`, `conscript_token` launch; legacy `ind_worker_token`, `mil_recruit_token`. |
| `keyword_param_types` | `bounded_int` launch (display `N`); reserved non-launch param types. |
| `keywords` | 13 launch keywords with bounded `params.n`, `flagship`, `cross_status`, `cross_notes`, `allowed_card_types`, `trigger_event`, `handler_status`, `cost_weight`, `probe`; 15 legacy keywords; reserved names. |
| `subsystems` | `core_launch_mechanics`, `processing`, `combat_extension` (D-10 gate), `edicts` (reserved conditional launch, D-11 gate). |
| `target_scopes` | Legacy schema `target_scope` values (for drift audit; replaced by selector relations). |
| `selector_relations` | Launch controller relations and player scope tokens (`self`, `friendly`, `opposing`, `any`, `owner`, `event_subject`, `target_player`, `defending_player`, `attacking_player`, `active_player`, `target_opponent`, `each_opponent`). |
| `durations`, `processing_destinations`, `timings`, `ability_kinds`, `card_types`, `zones` | Closed supporting tables used by content, probe vocab, schema enums, and cost-model keys. |

Current entry counts (`python tools/vocabulary_registry.py`): **launch 184 / legacy 119 / reserved 62 / total 365**.

Notable launch table counts: 15 ops, 5 AST nodes, 53 events, 19 selector filters, 16 expression operators, 8 cost components, 6 decision kinds, 1 status, 4 player + 1 card counters, 2 capability flags, 2 tokens, 13 keywords, 12 selector relations, 8 zones.

### Status rules

- `launch` — part of the reset launch vocabulary per `CANONICAL_LEXICON.md` (Proposed until designer ratification). Must carry complete metadata and a `follow_up_wp`; pending engine/schema work is carried explicitly by `handler_status`/`emitter_status` and `cost_weight`/`probe` placeholders (`TBD:RESET-nn`) rather than by hiding the entry.
- `legacy` — exists in the pre-reset 56-card iteration / schema v1 / legacy engine and is retained for drift coverage and migration. Legacy names are reserved for reset use unless the lexicon explicitly reuses one (`assess`, etc. are launch ids, not legacy). Legacy entries may not carry compiler aliases.
- `reserved` — expansion/cut names held to prevent collisions or marked conditional on a designer decision (`edicts` gated by D-11). No launch card or launch ability may use a reserved entry without a registry PR and decision update.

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
5. Bump `registry_version` for data-shape changes; keep `classification: Proposed` until the designer ratifies the underlying decision (`D-01..D-16`).

## Drift audit and quarantine rules

`tools/tests/test_vocabulary_drift.py` compares the registry against:

- **Engine (Godot text source of truth):** `EffectExecutor` dispatch ops, `EffectTargeting` op lists/restrictions, `TriggerSystem` conditions, emitted/triggered event literals, pending decision types, duration-normalizer aliases.
- **Schemas:** closed-vocabulary enums in `data/schemas/common.schema.json` and `data/schemas/card.schema.json` (effect_op, trigger_event, target_scope incl. duplicate detection, duration, processing_destination, ability kind/condition/source_zone/timing, card type).
- **Cost model:** `data/sim/card-cost-model.json` `effect_points`, `scope_multipliers`, `trigger_multipliers`, `duration_multipliers`, `destination_multipliers` keys (mapped back to registry entries).
- **Probe vocabulary:** `src/sim/scenario_probe_vocab.gd` summary/scanned fields and `src/sim/scenario_probe.gd` trigger probe cases/special events.
- **Current content:** every op/trigger/condition/scope/restriction/duration/destination/timing/ability kind/source zone/token/keyword used by compiled legacy cards (`cards/*.json` loaded deterministically through the shared `tools/content_io.py` loader), Leaders, Doctrines, keywords, and tokens.

The report is deterministic (sorted findings, no timestamps/environment) and has three buckets:

- `drift` — unquarantined mismatch. **Must be zero**; CI fails on any new drift.
- `quarantined` — known legacy/schema gap listed explicitly in the test's dated `QUARANTINED` list with `area`, `item`, `reason`, `follow_up_wp`, and `since`. Matching is exact on `(area, item)`. A quarantine entry that no longer matches an observed finding fails the test (stale entry must be removed), so the list burns down honestly.
- `pending` — informational launch implementation/placeholder work tracked by registry metadata (`planned` handlers/emitters, `TBD:RESET-nn` weights/probes, duration aliases). Not failures.

RESET-04 baseline: **0 drift findings, 14 quarantined legacy gaps, 70 pending launch implementation/placeholder items.**

Quarantine summary at baseline (all `since 2026-12-27`):

| Follow-up WP | Quarantined gaps |
| --- | --- |
| RESET-06 | 4 dead schema `effect_op` values (`custom`, `move_to_processing`, `search_deck`, `set_operation`), duplicate `friendly_permanent` in `target_scope`, missing cost-model `scope_multipliers` for `none`, dead schema `trigger_event` `block_declared`. |
| RESET-13 | Schema trigger enum values with no emitter yet (`card_played`, `damage_dealt`, `operation_triggered`), legacy engine alias emissions (`card_processed`, `tokens_created`). |
| RESET-17A | Legacy engine alias emissions (`debt_collected`, `shield_absorbed`) superseded by canonical Debt/Ward hooks. |

Quarantine is for legacy/schema gaps only, not for launch vocabulary metadata: every launch entry is valid and complete in the registry today; its unimplemented engine handlers/emitters and placeholder weights/probes are declared on the entry and summarized under `pending`.

## Assumptions and follow-ups

- Engine/schema/cost/probe scans are text-based on purpose for v0 (no Godot runtime needed in Python tests; no edits to engine files). New handlers or schema enums added without a registry entry fail `test_no_unquarantined_drift`.
- `data/content/effect-vocabulary.json` intentionally registers all current legacy vocabulary as `legacy` so drift checks can distinguish "known legacy" from "new/unregistered"; RESET-06 should remove dead enums and burn down its quarantine group, RESET-13/17A replace legacy event aliases, and RESET-16/10/11/12/14/15/17B/17C/46/21 consume the launch entries.
- Schema formatting/codegen from this registry is deliberately out of scope for RESET-04; later WPs read the same tables.
