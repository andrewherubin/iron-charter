# Iron Charter Card System — Gen-1 Reset Alpha (Live)

**Status:** Live reset-alpha content system after the 2026-12-28 cutover (RESET-50). Rules version **`0.2-reset`**.

**Timing alignment (2026-12-28 accepted directives):** timing values `development` (and `any`) are usable in both Development Phases (pre-combat Development and Post-Combat Development); turn-scoped limits/processing/Doctrine allowances are shared across both phases. Combat uses atomic simultaneous attack declaration and hidden-until-complete simultaneous multi-defender block declaration; see `GAME_RULES.md` §5.1/§6.1/§6.3. **Leader/Doctrine baseline (accepted 2026-12-28):** all 10 Leaders and 10 Doctrines follow the shared-deck sideboard baseline in [`docs/design-reset/faction-identities-and-leaders-doctrines.md`](design-reset/faction-identities-and-leaders-doctrines.md) — passive/triggered defaults, only Master of Works and Broker Vex with activated abilities, all 10 Doctrines passive-only (Vested Interests replaced Creditors' Docket). **Card-pool/structural balance pass (2026-12-28):** existing card ids/types/tiers were retained while 32 card entries were reworked (Military curve/Command sinks, Government/Industry token/engine cuts, Debt-v2 Counting House, own-deck card-flow primitives on six cards, Underworld self-mill); compiled live abilities total 116.

The Gen-1 reset alpha is the active game: **65 cards** (13 per faction; 45 Units and 20 non-Units), **10 Leaders** (2/faction), **10 Doctrines** (2/faction), **13 ownerless keywords**, **2 token profiles**, **4 tiers** (`tier_1`/`tier_2`/`tier_3`/`leader`), **2 live formats** (`standard`, `solo_starter`), and **10 legal decks** (5 Solo Starters + 5 Standard presets). Card numbers, costs, and tuning remain coding-agent-authored under delegated design authority and are **not balance-certified**; the initial balance screen is in [`docs/design-reset/reset-alpha-initial-screen.md`](design-reset/reset-alpha-initial-screen.md).

The legacy 56-card iteration is preserved untouched under `archive/gen-01-iteration-1/` and is never loaded by default. Legacy compiler/fixture bundles live under `tests/fixtures/archive/gen-01-iteration-1/`; legacy-only tests live under `tests/archive/gen-01-iteration-1/`. Full card and keyword references remain in [`docs/design-reset/reset-alpha-pool.md`](design-reset/reset-alpha-pool.md) and [`docs/design-reset/CANONICAL_LEXICON.md`](design-reset/CANONICAL_LEXICON.md).

## 1. Faction identities and pool shape

Each faction has 9 Unit designs and 4 non-Unit designs across at least two non-Unit types. Keywords are ownerless; each faction carries a flagship cluster plus cross-faction exemplars.

| Faction | Identity | Flagship keywords | Leader / Doctrine examples |
| --- | --- | --- | --- |
| Industry | Production, bodies from labor, tall `+1/+1` investment, active Infrastructure | Assemble, Refit | Foreman Kessler, Director Maren Holt / Output Quota, Artificer Guilds |
| Military | Organized force: Command banking, disciplined blockers, capped Breakthrough, processing Mobilize | Command, Vigil, Breakthrough, Mobilize | Marshal Vane, Intendant Harrow / Field Discipline, Officer Cadre |
| Commerce | Exchange and obligation: Debt clock, Collect payoff, Buyout growth, foreclosure gates | Collect, Buyout | Bailiff Sera Quill, Guildmaster Orla Vey / Compound Ledger, Vested Interests |
| Government | Law made real: attack Debt, administration, Ward, Exert control | Muster, Assess, Warrant | Magistrate Aldous, Master of Works / Civic Ledger, Schedule of Fines |
| Underworld | Favors and leverage: Extort, Fallback, Leverage sinks | Extort, Fallback | Broker Vex, Dockboss Sable / Street Network, The Long Ledger |

Pool totals from `data/generations/gen-01/manifest.json`: 65 cards = 5 × 13; types: 45 Unit, 9 Infrastructure, 9 Directive, 2 Operation; tiers: `tier_1` 30, `tier_2` 20, `tier_3` 15 (plus 10 Leaders on `leader` tier). Public counters are `debt` (cap 2, one-shot obligation cleared after Start S7 collection), `ward` (uncapped, expires at Start S6), `command` (cap 5), `leverage` (cap 6); the only card counter is `+1/+1`; the only named status is `pinned`. Tokens are `citizen_token` (1/1 vanilla) and `conscript_token` (1/1 with `cannot_block` + `must_attack`); the closed capability-flag vocabulary additionally supports `cannot_be_blocked` and `must_be_blocked` on Units/Leaders/tokens (§4.1). See `GAME_RULES.md` §4 and §10 for rules.

## 2. Live formats and deck construction

Formats are active JSON under `data/formats/`. Both live formats are reset formats (`tags` include `"reset"`; starting life 24; `second_player_bonus_capacity_turns: 2`; `second_player_first_turn_extra_draw: 0`; opening hand **6** (`opening_hand: 6`, provisional default; format → `MatchSetup` config → engine setup; validated 0..20; legacy/custom engine default 5 when omitted); first player skips first draw).

| Rule | `standard` | `solo_starter` |
| --- | --- | --- |
| Deck size | 40 cards | 40 cards |
| Per-card copies | max 4 | max 8 |
| Factions | mono or ordered coalition (primary ≥20, secondary-only ≤12, dual ≤8 for non-mono; D-09 coalition rules) | mono-faction only |
| Unit floor | ≥24 Units (`UNIT_MAJORITY_MIN`) | ≥24 Units (`UNIT_MAJORITY_MIN`) |
| Type rules | — | Infrastructure ≥8 and ≤8, Directive ≤8, Operation ≤8; starter recipe 3 Unit + 1 Infrastructure + 1 Directive/Operation ×8 = 24U/8I/8X |
| Tiers allowed | `tier_1`, `tier_2`, `tier_3` | `tier_1` only (`CARD_TIER_NOT_ALLOWED`) |
| Shared tier ceilings | `tier_1` 24, `tier_2` 16, `tier_3` 12 (`TIER_COPY_LIMIT`) | `tier_1` 40 |
| Coalition rules | ≥8 secondary/dual Units (`COALITION_SECONDARY_UNITS_MIN`); secondary-only non-Unit ≤1 secondary pip, relaxed at ≥10 secondary/dual Units (`COALITION_SECONDARY_PIP`) | none |

Tier definitions in `data/generations/gen-01/tiers.json` (schema v2) carry default shared limits 20/12/8/1 and ratios 1.0/1.2/1.4/1.6; the live reset formats carry the accepted deck ceilings **24/16/12** which take precedence for deck validation. All ten preset decks live in `data/decks/` and mirror `data/generations/gen-01/compiled/runtime/decks/` and `compiled/dev/decks/`; each is 40 cards and validates under its declared format. The 5 Solo Starters are 5 designs × 8 copies; the 5 Standard presets use all 13 faction designs (27 Units each). See `docs/design-reset/reset-alpha-pool.md` §4 for the full decklists.

## 3. Authoring source and compiled artifacts

Live content is authored as YAML under `data/generations/gen-01/source/` (D-13/D-16) and compiled by `tools/content_compile.py` into the accepted schema-v2 runtime:

```text
data/generations/gen-01/
  source/
    set.yaml                    # generation/set status, rules policy, pool targets
    cards/<faction>/<id>.yaml   # 65 cards, split by faction
    leaders/<id>.yaml           # 10 Leaders
    doctrines/<id>.yaml         # 10 Doctrines
    keywords/<id>.yaml          # 13 keyword templates (ownerless)
    tokens/<id>.yaml            # 2 token profiles
    decks/<deck_id>.yaml        # 10 deck presets
  compiled/
    runtime/                    # accepted live bundle (cards/*.json, leaders, doctrines, keywords, tokens, tiers, factions, generation, decks/*.json)
    dev/                        # accepted + experimental/draft bundle for dev/test harnesses and --slice-proxy
    manifest.json               # compile summary (decks, source files, hashes, pool targets)
    design-index.json           # designer-facing card index
  cards/*.json, leaders.json, doctrines.json, keywords.json, tokens.json, tiers.json, factions.json, generation.json, manifest.json
                                # live schema-v2 runtime files (mirror compiled/runtime; manifest schema_version 2, rules_version 0.2-reset)
data/formats/standard.json, solo_starter.json
data/decks/<faction>_starter.json, <faction>_standard.json
```

Source entries are `status: accepted`; generation/set status is `active`; live manifest active pool is 65 cards / 10 Leaders / 10 Doctrines / 13 keywords / 2 tokens. The compiler is the single source of truth for derived costs, keyword expansion, rules-text cost/keyword phrases, and deck legality; never hand-edit compiled JSON or printed costs.

An opt-in **mechanic lab lane** lives separately under `data/lab/` (generation `lab-01`; lab-only formats/decks; lab lint profile; CLI `tools/mechanic_lab.py`). It never loads on live content boot and never alters live `gen-01` source, bundles, hashes, or tests. See [`docs/design-reset/mechanic-lab.md`](design-reset/mechanic-lab.md) for the prototype workflow and scorecard/telemetry reference.

## 4. Schema v2 content model and runtime adapter

Live definitions use **schema v2** (`data/schemas/schema-v2/`) with one uniform `abilities: [AbilitySpec]` array for cards, Leaders, Doctrines, keywords, and tokens:

- `AbilitySpec.kind` is `static`, `triggered`, or `activated`; `replacement` is reserved and rejected on live content.
- Effects reference **named selector slots** (`selectors: {slot: {controller, zone, kinds, filters, count, min, optional, all, chooser}}`); positional `target`/`targets`/`each` are rejected on v2.
- Keywords use typed bounded params (`params: {"n": {type: bounded_int, min, max, default}}`; `params.n: N` refs; no legacy `amount`). Keyword references compile into literal `AbilitySpec` abilities at compile time; v2 runtime consumes the literal abilities. Legacy v1/legacy-v2 expansion is fixture-only.
- Doctrines use uniform abilities (no flattened `persistent_effect`/`activated_ability` in v2) under the passive-first flexible contract: **at least one passive ability** (`static` or `triggered`) and **optional at most one bounded `activated` ability**. Static and triggered passives on any persistent source are evaluated generically (conditional static `modify_stats`/`grant_capability` auras via the unified continuous-effect layer and shared expression evaluator; triggered abilities through the persistent-source event scan with queue-time limit marking). All 10 live alpha Doctrines are passive-only triggered policies with no blanket stat auras; live Leaders default to passive/triggered abilities with only Master of Works (Exert) and Broker Vex (Spend 2 Leverage) maintaining bounded activated abilities. Conditional static auras recompute on attack declaration and after combat (e.g., Marshal Vane's attacking-two-units aura). Selector-filter `params` source authoring accepts string values alongside integers/placeholders (used by `has_counter` with a counter id such as `+1/+1`).
- `content_hash` is the deterministic SHA-256 over canonical content definitions plus `schema_version`/`rules_version` (`ContentRuntime.content_hash`). `MatchSetup` places the loaded `content_hash` into match config; `GameState` stores it and includes it in serialize/replay metadata. The live manifest records file `content_hash` and normalized gameplay `content_fingerprint`.

`ContentDB.load_content("gen-01")` loads the live schema-v2 files directly (`schema_version: 2`, `rules_version: "0.2-reset"`), including live decks/formats and manifest metadata. `ContentDB.load_dev_content` loads the dev bundle; `ContentDB.load_compiled_v2` remains only for archive fixture compatibility and points at the retired legacy compiled path, so no live consumer calls it.

### 4.1 Capability flags, modal AST hooks, and non-resource costs (engine expansion 2026-12-28)

**Capability flags are a closed, registry-driven primitive, not card-specific logic.** Any Unit card, Leader, or token profile may declare source YAML `capability_flags` (schema-v2 `capability_flags`, sorted on compile). The closed launch vocabulary is `cannot_block`, `must_attack`, `cannot_be_blocked`, `must_be_blocked`; validation is driven by `data/content/effect-vocabulary.json` (`capability_flags`, registry 0.15.0) in schemas, compiler, and `content_lint.py` (lint rejects unknown flags and flags on non-Unit cards; Leaders and tokens may use them). `src/core/capability_rules.gd` (`CapabilityRules`) is the single runtime evaluation layer: each flag definition declares label/badge/tooltip and declarative action modifiers (`deny` or `require` on actions such as `block`, `attack`, `be_blocked`), and deny takes precedence over require. Combat validation, legal actions, AI scoring, and UI badges/preview query `CapabilityRules`/`DerivedState`; future flags (protection, damage restrictions, ability grants) extend there and in the registry/schemas rather than branching across modules. `grant_capability` (registry 0.13.0, launch op) now grants these flags: static `grant_capability` abilities are collected by `src/core/continuous_effects.gd` as layer-0 continuous grants, and triggered/activated effects grant flags temporarily (`until_end_of_turn`/`while_source_on_battlefield`) or permanently to battlefield friendly Units/Leaders, with derived flags in `continuous_capability_flags` and runtime-permanent grants in `granted_capability_flags` (cleared on leave). The live 65-card pool uses intrinsic `cannot_block` + `must_attack` on the Conscript token, intrinsic `must_be_blocked` on Ramshead Sapper (vanguard), and `grant_capability` (`cannot_be_blocked` until end of turn) on Intendant Harrow; new flags and grants remain authoring primitives for future cards. Full semantics are in `GAME_RULES.md` §4.4/§6.3.

**Modal/optional/conditional AST + cost authoring is general.** The five launch AST nodes (`if`/`else`, `may` with optional cost, `choose_one` with up to 2 conditional modes, `for_each` deterministic iteration, `choose`) and all eight cost components (`resources`, `commit`/Exert, `sacrifice`, `discard`, `exile`, `lose_life`, `spend_counter`, `remove_counter`) compose on any ordinary card type and any ability kind. Source YAML/schema-v2 validation enforces closed node fields; the compiler validates AST shapes (`INVALID_AST_NODE`), allows `target_from` (`for_each_item`/`chosen`/event bindings) to satisfy target-requiring ops inside AST bodies, and deterministically renders `choose_one`/`for_each`/`if` in generated rules text (hand-authored `rules_text` remains allowed). Optional trigger costs (`may` + component array) resolve through `CostManager.may_cost_offer`/`pay_trigger_cost` and the canonical `pay_cost` decision; all component types execute on Unit/Directive/Operation/Infrastructure abilities with decline/no-mutation behavior. Selector filters `can_block` and `can_attack` (registry 0.11.0) enable board-state conditions such as "if the defending player has no blockers" and "if you control no other units" (with `count` + `other`) without new card-specific code. Examples/tests live in `tests/unit/core/decision_dense_runtime_test.gd` and `tools/tests/test_combat_and_decision_expansion.py`; the extension guide is `docs/design-reset/combat-capability-flags-and-decisions.md`.

### 4.2 Own-deck card-flow primitives + `hidden_zone_search` (2026-12-28 designer-approved, registry 0.15.0)

**Own-deck look/search/mill is a closed, own-deck-only vocabulary.** Designer approval (2026-12-28) reopened the narrow own-deck subset of the previously reserved private look/search space; opponent hidden-zone look/search/reorder and every other reserved subsystem remain banned. **Live alpha usage (card-pool pass 2026-12-28):** `mil_i_signal_relay` (look_top_select top 3 Unit, 1 Command activation), `gov_u_ledger_auditor` (look_top_select top 3 any via Exert), `com_x_collection_notice` (look_top_select top 2 any plus Debt), `ind_i_assembly_jig` (search_deck for Unit, public reveal + shuffle, 2 Industry activation), `und_u_sootline_lookout` and `und_u_dockside_bagman` (mill_cards 2 on entry, gaining Leverage). Cards using these ops are covered by `tests/unit/core/alpha_card_pass_test.gd` and `ScenarioProbe`.

- `look_top_select`: `count` (top N, 0..10 default 1), `take` (K, 0..6 default 1), optional `selector` restricted to the owner's own deck (`controller: self|owner`, `zone: deck`, allowed filters/kinds). Looked cards stay private; taken matching cards move to hand; unselected looked cards return to the bottom of the owner's deck preserving looked top-to-bottom order. Auto-resolves without a prompt when no match exists, `count <= 0`/`take <= 0`, the short deck has no matches, or `take` covers all legal matches.
- `search_deck`: `take` (K, 0..6 default 1), optional own-deck `selector`; `count` is rejected. Matching cards are selected privately, revealed publicly (`card_revealed` with `card_ids`), moved to hand, then the owner's deck is shuffled with the seeded `DeterministicRng` and `deck_shuffled` is emitted. A failed search (no match or `take <= 0`) changes nothing and does not shuffle (`SEARCH_FAILURE_SHUFFLES := false`).
- `mill_cards`: `count` (N, 0..10 default 1) only; `take`/`selector` are rejected. Top N cards move to the public graveyard with `card_entered_graveyard` per card; no prompt.

`hidden_zone_search` is the activated 7th launch decision kind (`DecisionManager.IMPLEMENTED_DECISION_KINDS`). It is owner-only, uses response `{"instance_ids": [...]}` (`min=1`, `max=take`, `optional=true`; empty array declines), and options expose only eligible own-deck card metadata (`instance_id`, `card_id`, `name`, `label`, `zone`, `kind`, `owner_seat`, `controller_seat`). `search_deck` options are sorted by instance id; `look_top_select` options preserve looked top-to-bottom order. Non-owners see only `{decision_id, kind, seat}` in `pending_decisions`. Named selectors compile/resolve through `ContentRuntime` to inline selector dicts without producing a `target`. Selected ids are canonicalized and sorted for resolution; events follow canonical selected order then the deterministic shuffle/top-to-bottom mill order.

**Validation surfaces:** source/v2 schemas carry optional `selector` and conditional field bounds; runtime `src/core/deck_ops.gd` (`DeckOps`) validates closed fields, bounds, and own-deck-only selectors with stable `INVALID_EFFECT` errors; `tools/content_compile.py` renders deterministic text and rejects invalid fields; `tools/content_lint.py` reports `DECK_OP_FIELD_INVALID`, `DECK_OP_PARAM_INVALID`, `DECK_SELECTOR_NOT_OWNED`, and `DECK_FILTER_NOT_ALLOWED`; `tools/validate_content.py` mirrors semantic checks. Cost weights in `data/sim/card-cost-model.json` (`look_top_select_per_card` 1.6, `search_deck_per_card` 3.0, `mill_cards_per_card` -0.2; scope `self`) feed `tools/card_cost.py`. Registry `data/content/effect-vocabulary.json` is version 0.15.0 (20 launch ops, 7 decision kinds); probes cover each op (`scenario_probe:op:{look_top_select,search_deck,mill_cards}`) and `decision:hidden_zone_search`; AI scores deck effects from `PlayerView` deck counts only (no hidden identities) and answers `hidden_zone_search` from owner-projected options; UI renders the modal label "Deck Selection" with mode-specific instructions and non-owner neutral notice. Deferred follow-ups: search-then-discard/loot variants, recursion, and any opponent hidden-zone interaction. Tests: `tests/unit/core/deck_selection_primitives_test.gd` (10), `tests/unit/ui/deck_selection_ui_test.gd` (3), `tools/tests/test_deck_selection_primitives.py` (9). Full semantics: `GAME_RULES.md` 4.3/10.2/10.6/10.11.

## 5. Keyword templates

The 13 reset keywords live as YAML templates and compile to literal abilities in cards. They are ownerless, Unit-card-only in alpha, use bounded integer `N`, and default to one keyword per card (six approved two-keyword cards: Tax Assessor, Breach Column, Line Crew, Collection Agent, Principal Receiver, Grave Runner). Exact reminders, `N` bounds, rulings, and the cross-exemplar matrix are in `GAME_RULES.md` §10.9 and `docs/design-reset/CANONICAL_LEXICON.md` §4; the per-card table is in `docs/design-reset/reset-alpha-pool.md` §3.

The implemented keyword list is `assemble`, `assess`, `breakthrough`, `buyout`, `collect`, `command`, `extort`, `fallback`, `mobilize`, `muster`, `refit`, `vigil`, `warrant`. Legacy keyword names/ids (Overclock, Retrofit, Salvage, Formation, Ambush, Barrage, Dividend, Brokerage, Tariff, Levy, Garrison, Fortify, Exploit, Hit, Poison) are banned in reset source/content by `content_lint.py` and are reserved/archived.

## 6. Deterministic cost model

`tools/card_cost.py` derives printed costs and `mana_value` from `data/sim/card-cost-model.json` (stat weights, effect/trigger/scope/duration weights, template-derived keyword weights, color-efficiency and colored-pip schedule). `--check` runs in `quality-gate`; `--explain` prints a breakdown; `--apply` rewrites source costs/rules phrases. The model **binds** printed costs: authored source costs must match model output unless an explicit reviewed override exists.

With the revised passive-first alpha Doctrines, none of the 10 live Doctrines has an activated ability, so there are no Doctrine ability costs or `reviewed_ability_cost_overrides`; the three former overrides (`com_d_creditors_docket`, `gov_d_schedule_of_fines`, `mil_d_officer_cadre`) were removed (Creditors' Docket itself was later replaced by Vested Interests in the 2026-12-28 Leader/Doctrine baseline). The cost model still prices any future optional activated Doctrine ability deterministically. Leader costs are derived from the same model (baseline Leader costs range MV2–MV3; Vane is MV3 and Orla Vey is MV2 after the baseline). Cost-model calibration and balance confirmation remain RESET-46/47/51 follow-ups.

## 7. Validation, site, and testing

Live CI gates (`python tools/ci.py`) cover:

- `python tools/validate_content.py --fixtures` — live schema-v2 content, manifest consistency, generation/faction/tier schemas, and schema/semantic fixtures (including 24 valid / 42 expected-invalid fixture files);
- `python tools/content_compile.py --check` — YAML source compiles deterministically to `compiled/runtime` + `compiled/dev` with no stale/edited outputs or text drift;
- `python tools/content_lint.py` — pool shape, complexity budget, banned legacy/reserved vocabulary, text↔op alignment, token/counter/status allow-lists;
- `python tools/build_manifest.py --check` — live manifest contract (`schema_version: 2`, `rules_version: 0.2-reset`, active pool/counts/entries);
- `python tools/card_cost.py --check` — derived costs and reviewed overrides;
- `python tools/build_site_cards.py --check` - `site/cards.html` regenerated from live reset content;
- `python tools/build_visual_tokens.py --check` - generated `src/ui/ui_tokens.gd` and `site/assets/tokens.css` match `data/visual/style/palette.json` + `typography.json`;
- `python tools/asset_build.py --check` - `data/visual/visual-manifest.json` is deterministic and current;
- `python tools/asset_lint.py --check --stats` - visual assets/descriptors, provenance/licence ledger and size budgets (Phase 0 foundations; see `docs/visual-spikes/VISUAL_PIPELINE.md`);
- Godot headless tests, formatting/lint, and smoke check; `tests/unit/core/live_reset_cutover_test.gd` asserts the normal boot loads 65/10/10/13/2, 2 formats, and 10 legal reset decks and can start a reset match; `tests/unit/core/alpha_card_pass_test.gd` covers the reworked cards and own-deck primitive/Military Command-sink end-to-end uses.

The legacy v1→v2 compiler (`tools/legacy_v2_compiler.py`) is fixture-only now; `legacy_v2_compiler.py --check` is no longer a live CI step. Its regression tests run against `tests/fixtures/archive/gen-01-iteration-1/`. Legacy fixture formats/decks/cards are loaded only by archive/legacy test paths, never by live `ContentDB.load_content` or the default site.

## 8. Historical references

- Legacy 56-card card system (Overclock/Retrofit/Salvage, 15 keywords, `data/compiled/gen-01-v2/`): archived under `archive/gen-01-iteration-1/`, `docs/design-reset/GAME_RULES_v0.1.md`, and `tests/fixtures/archive/gen-01-iteration-1/`. Do not use those names in live content or docs that describe live behavior.
- Reset design authority and vocabulary: `docs/design-reset/CANONICAL_LEXICON.md`, `docs/design-reset/ROADMAP.md`, `docs/design-reset/reset-alpha-pool.md`, `docs/design-reset/reset-alpha-initial-screen.md`.
