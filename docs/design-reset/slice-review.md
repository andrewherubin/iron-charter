# RESET-30 — Gen-1 Vertical Slice Content (10 Cards, 5 Leaders, 5 Doctrines)

**Status:** Experimental slice content authored as YAML source under `data/generations/gen-01/source/` and compiled into `data/generations/gen-01/compiled/dev/` (tools/compiled artifacts committed; runtime accepted pool remains empty). **Not balanced; not accepted for the reset alpha.** Numbers, names, and costs were authored by the coding agent under delegated card-design authority and are for designer playtest/review. **RESET-31 verification + designer playtest package:** `docs/design-reset/slice-verification.md` (smoke, coverage, UI smoke, and playtest checklist).

> **RESET-45 pointer (2026-12-28):** this slice review is retained as historical design context for the slice-derived entries; the compiled dev bundle now holds the full 65-card / 10-Leader / 10-Doctrine alpha pool and 10 compiled experimental preset decks. See [`reset-alpha-pool.md`](reset-alpha-pool.md) and [`reset-alpha-initial-screen.md`](reset-alpha-initial-screen.md).

**Scope:** 10 cards (2 per faction, each faction has exactly 1 Unit + 1 non-Unit), 5 Leaders (1 per faction), 5 Doctrines (1 per faction) = 20 entries. All entries are `status: experimental`; the live legacy 56-card pool, legacy manifest, legacy golden replay hash, and `site/cards.html` are unchanged. No Edicts (D-11 deferral), no reserved systems, no new keywords/counters/ops/schema/engine changes. Slice Command/Leverage sinks use canonical source-authored `spend_counter` ability/optional cost components (no if-gated `remove_counter` stand-ins).

**Authoring pipeline:** The 13 keyword templates (`data/generations/gen-01/source/keywords/*.yaml`) and two token profiles (`citizen_token`, `conscript_token`) compile through `tools/content_compile.py`; card/Leader/Doctrine printed costs, mana values, keyword reminder text, and activated ability costs are derived by default from the deterministic cost model (`data/sim/card-cost-model.json` / `tools/card_cost.py`). Activated abilities and AST `may` optional triggers may author explicit RESET-14 component cost lists (`resources`, `commit`, `sacrifice`, `discard`, `exile`, `lose_life`, `spend_counter`, `remove_counter`) or the legacy resource map; authored costs are normalized/validated and rendered deterministically (for example `Pay 2 Military and spend 2 Command`). Lint passes with 0 issues.

**Tests:** `tools/tests/test_content_compile.py`, `test_content_lint.py`, and `test_keyword_templates.py` expectations cover the slice and the new component-cost authoring path (valid/invalid fixtures, bounds, modifier-key rejection, cost-phrase drift); `tests/unit/core/keyword_templates_test.gd` snapshot expectations were updated. New tests: `tests/unit/core/vertical_slice_test.gd`, `tests/unit/core/vertical_slice_probe_test.gd`, and `tests/unit/core/vertical_slice_fixture.gd` (fixture). The probe exercises every one of the 20 entries and all 33 compiled abilities (including keyword-expanded abilities) with no blocked abilities; curated tests cover structure/vocabulary, Ward + `lose_life`, Exert/sacrifice/spend_counter cost components, Conscript forced-attack/cannot-block flags, and Breach Column + Marshal Vane combat interaction.

---

## 1. Slice lineup

### Government — law made real: officials tax through attacks, administer Ward, and pin offenders

| Id | Name | Type / Tier | Cost (MV) | Stats | Keywords / Mechanics | Rules text (summary) | Intended play pattern |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `gov_u_tax_assessor` | Tax Assessor | Unit / `tier_1` | 1 generic + 2 Government (3) | 1/2 | **Muster 2**, **Assess 1** (approved keyword pair) | Muster 2; Assess 1 | Deploy for two Citizens, then attack to add Debt to the defending player. |
| `gov_x_enforcement_order` | Enforcement Order | Directive / `tier_2` | 2 Government (2) | — | Plain pin (Warrant mechanic stand-in) + Citizen token | Development: Pin target opposing unit. Create a 1/1 Citizen token. | One-shot removal of a blocker plus a body; clears a path for Assess attacks. |
| `gov_l_magistrate_aldous` | Magistrate Aldous | Leader / `leader` | 2 Government (2) | 2/3 | Assess-style attack Debt + Ward activation | Whenever this Leader attacks, defending player gains 1 Debt. Development (1/turn): Pay 1 Government: You gain 2 Ward. | Taxes on attack; banks Ward before the opponent's turn. |
| `gov_d_civic_ledger` | Civic Ledger | Doctrine | — | — | Defensive aura + Muster-style token engine | Friendly units get +0/+1. Development (1/turn): Pay 1 Government: Create a 1/1 Citizen token. | Grinds board presence through defensive stats and recurring Citizens. |

### Military — organized force: officers bank Command, disciplined blockers, capped breakthrough, process-driven Mobilize

| Id | Name | Type / Tier | Cost (MV) | Stats | Keywords / Mechanics | Rules text (summary) | Intended play pattern |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `mil_u_breach_column` | Breach Column | Unit / `tier_2` | 1 generic + 3 Military (4) | 3/2 | **Command 1**, **Breakthrough 1** (approved keyword pair) | Command 1; Breakthrough 1 | Banks Command on entry; blocked attacks leak 1 excess damage to the player. |
| `mil_x_conscription_drive` | Conscription Drive | Directive / `tier_2` | 2 Military (2) | — | Conscript token template (`cannot_block`, `must_attack`) | Development: Create 2 1/1 Conscript tokens. | Floods the board with forced attackers that cannot block. |
| `mil_l_marshal_vane` | Marshal Vane | Leader / `leader` | 2 Military (2) | 3/3 | Vigil-style block debuff + Mobilize-style processing payoff | When this Leader blocks, the blocked attacker gets -1 power until end of turn. Whenever you process a Unit card, this Leader gets +1/+0 until end of turn. | Rewards blocking and processing; a combat-statted Leader with no resource sink. |
| `mil_d_field_discipline` | Field Discipline | Doctrine | — | — | Offensive aura + Conscript engine with Command `spend_counter` ability cost | Friendly units get +1/+0. Development (1/turn): Pay 2 Military and spend 2 Command: Create 2 1/1 Conscript tokens. | Converts 2 Command into a Conscript pair; activation is illegal without 2 Command. |

### Industry — production: bodies from labor, tall +1/+1 investment, active Infrastructure, no artificial ramp

| Id | Name | Type / Tier | Cost (MV) | Stats | Keywords / Mechanics | Rules text (summary) | Intended play pattern |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `ind_u_line_crew` | Line Crew | Unit / `tier_1` | 1 generic + 2 Industry (3) | 2/2 | **Assemble 1**, **Refit 1** (approved keyword pair) | Assemble 1 (start of turn, exert for a Citizen); Refit 1 (on enter, move +1/+1 counters) | Bodies via Exert; moves +1/+1 counters between units. |
| `ind_i_assembly_jig` | Assembly Jig | Infrastructure / `tier_2` | 1 Industry (1) | — | Active Infrastructure card flow | Development (1/turn): Pay 1 Industry: Draw a card. | Repeated card filtering at a small resource cost. |
| `ind_l_foreman_kessler` | Foreman Kessler | Leader / `leader` | 1 generic + 2 Industry (3) | 2/4 | Defensive aura + +1/+1 counter investment | Friendly units get +0/+1. Development (1/turn): Pay 1 Industry: Put a +1/+1 counter on target friendly unit. | Builds tall units through +1/+1 counters while keeping the board durable. |
| `ind_d_output_quota` | Output Quota | Doctrine | — | — | Offensive aura + Citizen token engine | Friendly units get +1/+0. Development (1/turn): Pay 1 Industry: Create a 1/1 Citizen token. | Wide production clock backed by the +1/+0 aura. |

### Commerce — exchange and obligation: Debt clock, Collect payoff, Buyout growth, reach

| Id | Name | Type / Tier | Cost (MV) | Stats | Keywords / Mechanics | Rules text (summary) | Intended play pattern |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `com_u_collection_agent` | Collection Agent | Unit / `tier_2` | 2 Commerce (2) | 2/2 | **Collect 1**, **Buyout 1** (approved keyword pair) | Collect 1 (attack bonus if defender has Debt); Buyout 1 (sacrifice another friendly unit for a +1/+1 counter) | Attacks into an indebted defender; converts spare bodies into counters. |
| `com_i_collection_office` | Collection Office | Infrastructure / `tier_2` | 1 Commerce (1) | — | Repeatable Debt source | Development (1/turn): Pay 1 Commerce: Target opponent gains 1 Debt. | Turns on Collect and the Start-phase Debt clock once per turn. |
| `com_l_sera_quill` | Bailiff Sera Quill | Leader / `leader` | 2 Commerce (2) | 2/3 | Debt on attack + `lose_life` reach | Whenever this Leader attacks, defending player gains 1 Debt. Development (1/turn): Pay 1 Commerce: Target opponent loses 1 life. | Keeps Debt flowing and converts obligation into unpreventable life loss. |
| `com_d_compound_ledger` | Compound Ledger | Doctrine | — | — | Card flow + Debt | Development (1/turn): Pay 2 Commerce: Draw a card. Target opponent gains 1 Debt. | Slow value engine that also feeds Collect. |

### Underworld — favors and leverage: public Leverage, extortion on attack, resilience through Fallback, reach

| Id | Name | Type / Tier | Cost (MV) | Stats | Keywords / Mechanics | Rules text (summary) | Intended play pattern |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `und_u_grave_runner` | Grave Runner | Unit / `tier_1` | 1 generic + 2 Underworld (3) | 2/1 | **Extort 1**, **Fallback 1** (approved keyword pair) | Extort 1; Fallback 1 | Banks Leverage on attack and leaves a Citizen behind when destroyed. |
| `und_x_call_in_favors` | Call in Favors | Directive / `tier_2` | 1 Underworld (1) | — | Optional `spend_counter` Leverage cost (`may`) + `lose_life` reach | Target opponent loses 1 life. You may spend 2 Leverage to have that opponent lose 1 additional life. | Converts accumulated Leverage into extra reach. |
| `und_l_broker_vex` | Broker Vex | Leader / `leader` | 2 Underworld (2) | 2/3 | Extort-style attack Leverage + `lose_life` reach | Whenever this Leader attacks, gain 1 Leverage. Development (1/turn): Pay 1 Underworld: Target opponent loses 1 life. | Steady Leverage income plus an unpreventable reach activation. |
| `und_d_street_network` | Street Network | Doctrine | — | — | Token engine with Leverage `spend_counter` ability cost | Development (1/turn): Pay 2 Underworld and spend 2 Leverage: Create 2 1/1 Citizen tokens. | Converts 2 Leverage into a wider board; activation is illegal without 2 Leverage. |

---

## 2. Coverage matrix

### 2.1 The 13 launch keywords

Because launch keywords are unit-only (registry `allowed_card_types: ["unit"]`) and the slice has exactly one Unit per faction, at most 10 keyword references can appear literally across the slice (each Unit uses the approved 2-keyword pair). Ten keywords are therefore printed as literal keyword references, and three (`Warrant`, `Vigil`, `Mobilize`) are represented by closed-vocabulary plain abilities on the non-Unit entries, as the slice brief permits.

| Keyword | Slice representation | Carrier(s) | Runtime status in slice probe |
| --- | --- | --- | --- |
| **Muster** | Literal keyword `Muster 2` | `gov_u_tax_assessor` | Works: deployment creates 2 Citizen tokens. |
| **Assess** | Literal keyword `Assess 1` | `gov_u_tax_assessor` | Works: attack adds 1 Debt to the defending player (via `resolve_trigger`). |
| **Warrant** | Mechanic-equivalent plain pin (no power cap) | `gov_x_enforcement_order` | Works: slice Directive pins target; literal Warrant keyword template compiles/probes and runtime-resolves the `power_lte N` parameter (pins legal target, auto-skips when none). Selector filter parameters now propagate from compiled/content runtime (see §3). |
| **Command** | Literal keyword `Command 1`; `spend_counter` Doctrine ability cost | `mil_u_breach_column`, `mil_d_field_discipline` | Command gain works; Field Discipline spends 2 Command as a real `spend_counter` cost (activation illegal without it). |
| **Vigil** | Mechanic-equivalent block trigger `unit_blocks` (-1 power) | `mil_l_marshal_vane` | Works through the RESET-17C block-trigger window. |
| **Breakthrough** | Literal keyword `Breakthrough 1` | `mil_u_breach_column` | Works: blocked attack deals capped excess damage to the defending player. |
| **Mobilize** | Mechanic-equivalent `unit_processed` trigger (+1/+0) | `mil_l_marshal_vane` | Works: processing gives the Leader +1/+0 until end of turn. |
| **Assemble** | Literal keyword `Assemble 1` | `ind_u_line_crew` | Works: compiled literal template opens a component-cost `pay_cost` Exert decision; paying commits the unit (`unit_committed{reason:"exert"}`) and creates N Citizens; declining/committed/non-ready auto-declines with no cost, no effect, and no limit consumed (see §3). |
| **Refit** | Literal keyword `Refit 1` | `ind_u_line_crew` | Works: compiled literal template resolves `direction: either`, `up_to N`, and the chosen other friendly unit; pulls counters from a host on entry or pushes own counters, caps at N, auto-skips when no counters/no other unit, and emits `counter_moved` only (see §3). |
| **Collect** | Literal keyword `Collect 1` | `com_u_collection_agent` | Works: +1/+0 on attack when the defending player has Debt. |
| **Buyout** | Literal keyword `Buyout 1` | `com_u_collection_agent` | Works: compiled literal template opens a component-cost `pay_cost` sacrifice decision (deterministic legal payments); paying sacrifices one other friendly unit (`unit_sacrificed`, not destruction) and adds N +1/+1 counters; declining/no other unit auto-skips without paying (see §3). |
| **Extort** | Literal keyword `Extort 1` | `und_u_grave_runner` | Works: attack gains 1 Leverage. |
| **Fallback** | Literal keyword `Fallback 1` | `und_u_grave_runner` | Works: destruction creates 1 Citizen token; not triggered by sacrifice. |

### 2.2 Core mechanics and vocabulary

| Mechanic | Slice evidence | Probe/runtime status |
| --- | --- | --- |
| **Debt** (cap 3, Start S7) | Assess keyword; `gov_l_magistrate_aldous` and `com_l_sera_quill` attack triggers; `com_i_collection_office`; `com_d_compound_ledger` | Debt gain works; `vertical_slice_test`/`player_hooks_test` cover reset Debt rules; no Debt-specific S7 probe in this file beyond reset config. |
| **Ward** (player-level, S6 expiry) | `gov_l_magistrate_aldous` activation; `gov_d_civic_ledger` was considered but moved to tokens | Works: grants 2 Ward; `vertical_slice_test` verifies damage absorption and `lose_life` bypass. |
| **Pin** (`pinned`) | `gov_x_enforcement_order` | Works: pins target opposing unit; pinned status set. |
| **Command** (cap 5) | `mil_u_breach_column` (Command 1); `mil_d_field_discipline` `spend_counter` ability cost | Works as gain + real `spend_counter` activation cost (2 Command; illegal without it; 2 Military also paid). |
| **Leverage** (cap 6) | `und_u_grave_runner` (Extort), `und_l_broker_vex` attack, `und_x_call_in_favors` optional `may` `spend_counter` cost, `und_d_street_network` `spend_counter` ability cost | Works as gain + real `spend_counter` costs: Street Network ability cost pays 2 Underworld + 2 Leverage (illegal without it); Call in Favors base 1 life loss plus optional `may` spend 2 Leverage for 1 additional life through the component-cost `pay_cost` path. |
| **Exert** (`commit` cost) | `ind_u_line_crew` Assemble keyword; direct cost probe in `vertical_slice_probe_test` | Works end-to-end: ready non-sick unit pays Exert through Assemble's optional `may`/`pay_cost` component-cost path (commits, emits `unit_committed{reason:"exert"}`, creates Citizens); committed/sick/unaffordable auto-declines without mutation. |
| **Citizen token** (`citizen_token`) | `gov_u_tax_assessor` Muster, `gov_x_enforcement_order`, `gov_d_civic_ledger`, `ind_d_output_quota`, `und_d_street_network`, `ind_u_line_crew` Assemble, `und_u_grave_runner` Fallback | Works; tokens enter ready/summoning sick and never trigger `unit_deployed`. |
| **Conscript token / flags** | `mil_x_conscription_drive`, `mil_d_field_discipline` | Works: 1/1 neutral with `cannot_block` + `must_attack`; `vertical_slice_test` verifies forced-attack legal actions and no end-phase while able. |
| **+1/+1 counters** | `ind_l_foreman_kessler` activation; `ind_u_line_crew` Refit; `com_u_collection_agent` Buyout | Works: counter raises derived P/T; Buyout adds counters through paid optional sacrifice trigger. |
| **Move counter / Refit** | `ind_u_line_crew` Refit; `move_counter` op | Works: direction (`source_to_destination`/`destination_to_source`/`either`), `up_to` cap, chosen destination, zero/no-pair auto-skip, `counter_moved` only, derived stats recomputed. |
| **Breakthrough / Vigil block window** | `mil_u_breach_column` + `mil_l_marshal_vane`; cross-interaction test | Works: block trigger resolves pre-damage (-1 power) and Breakthrough excess is capped; combined test shows reduced power yields 0 excess. |
| **Sacrifice (not destruction)** | Buyout keyword; `com_u_collection_agent` | Works: Buyout optional sacrifice cost pays through `CostManager` (`unit_sacrificed`, no `unit_destroyed`) and adds counters; declined/no-target pays nothing. |
| **`lose_life` reach** | `com_l_sera_quill`, `und_l_broker_vex`, `und_x_call_in_favors` | Works: unpreventable by Ward; direct life loss. |
| **AST `if` conditions** | No slice entry uses `if` | Engine supports `if` via canonical decisions; slice Command/Leverage sinks no longer use if-gated `remove_counter` stand-ins. |
| **Edicts / reserved vocabulary** | None | Confirmed absent: no Edict text/ids/ops, no legacy keywords, only launch counters/status/tokens/ops/triggers/cost components; probe test checks registry status. |

---

## 3. Resolved engine gaps and remaining notes (RESET-31 update)

**Engine fix follow-up (2026-12-28):** the slice-engine fix package (component-cost `pay_cost`/AST `may` via `CostManager` + `DecisionManager`, selector filter parameter propagation in `ContentRuntime`/`SelectorResolver`, and `CounterOps.move_counter` direction/`up_to`/chosen-selection semantics) resolved the runtime gaps below; source-authored `spend_counter` ability/optional costs are now supported by the YAML schema/compiler/lint and replace the temporary if-gated `remove_counter` slice stand-ins. Regression coverage lives in `tests/unit/core/slice_engine_fixes_test.gd`, `tests/unit/core/vertical_slice_probe_test.gd` (no blocked abilities; no seeded-counter workaround), `tools/tests/test_content_compile.py`/`test_content_lint.py`, and existing keyword/cost/decision/selector suites. **RESET-31 re-verified all slice probe coverage (20/20 entries, 33/33 abilities) and registry metadata (see item 5).**

1. **Resolved — optional triggered component costs and source-authored ability costs.** `AstNodes._validate_may_shape`/`_process_may`/`_complete_decision` accept component cost arrays, build read-only offers with `CostManager.may_cost_offer` (`pay_cost_offer`), embed the plain-data offer in the `pay_cost` decision, validate/pay the selected component payment atomically with `CostManager.pay_trigger_cost`, and run `then` effects only on payment. Declining/unaffordable/zero-legal-target auto-declines with no cost/effect and consumes no trigger limit; ContentRuntime inlines named selector cost refs; trigger context carries ability selectors. YAML activated ability/may component costs are normalized/validated by the compiler and lint; Field Discipline/Street Network pay real `spend_counter` ability costs and Call in Favors uses an optional `spend_counter` `may` cost. Confirmed by `slice_engine_fixes_test.gd`, the source component-cost tests, and the slice probe (no `ability_trigger_failed`).
2. **Resolved — selector filter parameters propagate at runtime.** `ContentRuntime._selector_filters_to_restrictions` now preserves normalized filter dictionaries (id + params), and `SelectorResolver`/`SelectorPredicates` evaluate them. Literal Warrant N runtime pins only opposing units with effective power ≤ N (or auto-skips if none), and `power_lte`/`power_gte`/`toughness_lte`/`toughness_gte`/`has_counter`/`player_counter_gte`/`unit_count_gte` params are covered by regression tests.
3. **Resolved — Refit direction/selection semantics.** `CounterOps.move_counter` honors `direction` (`source_to_destination`/`destination_to_source`/`either`, including `source_to_target`/`target_to_source` aliases), `up_to` cap/no-net-creation, honors the `choose` destination in AST context, auto-skips when no counters/no legal other unit, recomputes derived stats, and emits `counter_moved` only. Refit's compiled/literal runtime path pulls counters from a host on entry or pushes counters with cap N; the slice probe no longer seeds a counter on the carrier.
4. **Multiple target-requiring effects in one non-AST ability list** (`EffectTargeting.target_options_for_effects` returns no options when more than one effect requires a target). The slice Directive `gov_x_enforcement_order` therefore uses one targeted effect (pin) plus a targetless token creation; future Directives with two targeted effects (e.g., target opponent + target unit) need an AST wrapper or engine action-enumeration support.
5. **Registry metadata (resolved in RESET-31):** `breakthrough` op in `data/content/effect-vocabulary.json` now has `handler_status: "implemented"` with handler `CombatModifiers.compute_attack_assignment` and handler discovery via `CombatModifiers.IMPLEMENTED_STATIC_OPS` (registry 0.10.0), matching RESET-17C combat damage assignment; `tools/tests/test_vocabulary_drift.py` reports 0 drift, 0 quarantined legacy gaps (2 informational duration aliases).

---

## 4. Tuning notes for designer playtest (not balance claims)

No balance sweeps, bot runs, or win-rate claims were performed (RESET-31 follows after RESET-18). Specific observations for playtest:

- **Cost-model artifacts:** `com_u_collection_agent` (2/2, Collect 1 + Buyout 1) comes out at only MV2 on `tier_2`; two keywords on a small efficient body may be underpriced under current template weights (RESET-46 calibration). `und_x_call_in_favors` is a `tier_2` Directive at MV1 because life-loss/removal effect weights are low/negative. `mil_u_breach_column` (3/2 Command+Breakthrough) lands at MV4; `gov_u_tax_assessor` (1/2 Muster 2 + Assess 1) and `ind_u_line_crew` (2/2 Assemble+Refit) land at MV3 on `tier_1`.
- **Value engines to watch:** `ind_i_assembly_jig` (draw a card for 1 Industry each turn) and `com_i_collection_office` (1 Debt each turn for 1 Commerce) are both MV1 `tier_2` engines; check play-rate and stale board states. `com_d_compound_ledger` pays 2 Commerce for draw 1 + Debt 1 and may be slow.
- **Board-stall risks:** `gov_d_civic_ledger` (+0/+1 aura + Citizen/turn) and `ind_d_output_quota` / `mil_d_field_discipline` (+1/+0 auras + token/turn) can add recurring bodies without attacking; watch stalled-turn and token-defense telemetry (UF metrics). `Assemble` also creates Citizens while committing the unit.
- **Combat feel:** `mil_l_marshal_vane` is a 2-MV 3/3 Leader with both Vigil-style defense and Mobilize-style processing payoff and no resource cost; test whether that dominates the Military Leader slot. `mil_u_breach_column` + Marshal Vane interaction in the test shows Vigil reducing Breakthrough excess to 0.
- **Command/Leverage sinks:** Field Discipline and Street Network now require paying 2 Command/Leverage on activation (no 1-token fallback); validate hold-vs-spend tension and whether dropping the fallback is too punishing. Call in Favors keeps its base 1 life loss and offers an optional 2-Leverage spend for 1 additional life; validate the 2-for-1 conversion rate.
- **Experimental costs:** printed card/Leader costs are derived by the cost model; activated/may component costs may be authored and are validated/rendered by the compiler/lint. Changing stats or keywords still regenerates printed costs via `content_compile.py compile` (never hand-author printed costs).

---

## 5. Verification commands

```bash
python tools/content_compile.py --check
python tools/content_lint.py
python -m unittest discover -s tools/tests -v
godot --headless --path . --script res://tests/run_tests.gd -- --filter vertical_slice
python tools/ci.py   # full quality gate
# RESET-31 slice verification (dev/test-only proxy fixture; full results in slice-verification.md):
godot --headless --path . --script res://tools/scenario_probe.gd -- --out reports/scenario-probe.json
godot --headless --path . --script res://tools/slice_smoke.gd -- --hidden-stride 5 --out reports/slice/smoke.json
godot --headless --path . --script res://tests/run_tests.gd -- --filter slice
```

The legacy 56-card live content, legacy manifest, `site/cards.html`, and the golden replay hash remain untouched; runtime accepted reset pool remains empty (`active_pool` counts all 0) until reset cutover. **RESET-31 verification report / designer playtest package:** `docs/design-reset/slice-verification.md`.
