# RESET-18 — AI Scoring and Scenario-Probe Coverage for the Launch Vocabulary

**Status:** Implementation record for accepted reset scope (`CANONICAL_LEXICON.md` §1, §3–§4, §8; `ROADMAP.md` RESET-18; D-01..D-16 accepted, D-11 defers Edicts). Rules behavior is unchanged; the legacy 56-card golden replay hash remains `58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf`.

## Modules and files

- **`src/ai/launch_mechanics.gd` (new):** `LaunchMechanics` — deterministic, PlayerView-only scoring helpers for the launch vocabulary:
  - Debt add/remove math (cap 3, primary-capacity paid vs unpaid points, lethal-Debt detection, self-Debt avoidance, prioritize Debt payment);
  - Ward marginal value (low life / incoming damage, diminishing past expected damage), damage-before-Ward/`lose_life` bypass math;
  - Command/Leverage shared sink discovery from public hand/battlefield/leader/doctrine data, hold-vs-spend thresholds, cap overflow waste, `spend_counter` opportunity cost;
  - Exert opportunity cost (power/toughness/combat keywords/abilities), Assemble pay-cost benefit vs cost, prompt-benefit parsing;
  - Pin target scoring (strongest ready opposing unit, skips pinned);
  - token profile bodies (Citizen vs Conscript `cannot_block`/`must_attack` downside);
  - Refit counter-move choice scoring; Buyout sacrifice candidate costs (tokens cheapest) and payment-option selection;
  - keyword card value for all 13 keywords, Mobilize processing bonus, launch-keyword effect scoring, AST `may`/`choose_one`/`for_each`/`if` value support;
  - `decision_response_score` / `decision_prefers_low` deterministic defaults for `choose_cards`, `choose_mode`, `choose_targets`, `confirm`, `pay_cost` (including component-cost payment options), and `order_items`.
- **`src/ai/heuristic_bot.gd`, `src/ai/mechanics_scoring.gd`:** route launch decisions through `LaunchMechanics`; handle `add_counter`, `remove_counter`, `move_counter`, `add_status`, targeted/`each` `lose_life`, player-targeted `deal_damage`, newer token profiles, keyword unit deploy value, AST effect scoring, component/exert/sacrifice cost penalties on abilities/directives, Mobilize process bonus, Ward-aware player damage/attack lethal checks/block utility, and pinned/status handling. All state reads remain limited to the public PlayerView + legal actions.
- **`src/core` wiring fixes required to execute the launch keyword templates end-to-end:**
  - `ast_nodes.gd`: `may` accepts component-list costs, enumerates deterministic affordable payments, passes `pay_cost` decisions with `payment_options`, pays via `CostManager` atomically on accept, auto-declines unaffordable/zero-legal, and includes source id/effect metadata in owner-only decisions; `choose`/`choose_one` decisions carry source id for Refit/Assemble-style defaults.
  - `decision_manager.gd`: `pay_cost` decisions accept `payment_options`, expose one `{"pay": true, "payment": ...}` response per option plus decline, validate optional payment selection, and preserve legacy resource-cost responses.
  - `trigger_system.gd`: passes ability `selectors` into effect context for triggered abilities (consumed by cost selector resolution).
  - `content_runtime.gd`: preserves named-selector metadata on v2 abilities when needed by runtime named cost selectors or keyword_ids (legacy v1/compiled-v2 parity preserved); preserves selector filter parameters (e.g. Warrant `power_lte`, Collect/condition selectors) when converting named selectors to legacy target specs.
  - `counter_ops.gd`: `move_counter` honors `direction: "either"` (Refit moves from whichever pair member holds counters).
  - These are completion of the RESET-14/15/17B documented follow-ups, not new rules; legacy behavior and golden replay hash are unchanged.
- **`src/sim/launch_mechanic_probes.gd` (new):** deterministic runtime probes for all 13 keyword templates + edge cases (Muster from-hand vs process, Assess Debt + cap, Warrant pin target/no-target auto-skip, Command cap, Vigil block-window power and no damage leak, Breakthrough blocked excess + Ward absorption, Mobilize processing bonus + expiry, Assemble pay/decline/turn-start exert, Refit counter move + `counter_moved` only, Collect with/without Debt, Buyout sacrifice token + auto-skip, Extort Leverage cap, Fallback destroyed-only recursion/vanishing), launch op coverage (all 16 launch ops), and token/Exert/Debt/Ward/Pin mechanics edges. Headless, deterministic, no unseeded randomness.
- **`src/sim/scenario_probe.gd`, `scenario_probe_vocab.gd`, `tools/scenario_probe.gd`:** `ScenarioProbe.run_all` now runs `launch_mechanic_probes` and probes the current `compiled/dev` bundle (cards, Leaders, Doctrines, abilities) in addition to legacy content; outputs `mechanics.launch_coverage` manifest (`launch_ops`, `launch_events`, `launch_keywords` template+runtime, `dev_content`, `content_coverage`, `missing`, `all_covered`) and reports dev counts in the CLI summary. `_probe_doctrine` handles schema-v2 ability arrays; trigger probe contexts include subject/source/actor/active-seat fields so keyword `event_filter` templates are exercised, and attack-trigger probes give the defending player 1 Debt so Debt-conditioned triggers (Collect) resolve.
- **Cost weights (`data/sim/card-cost-model.json`, `data/content/effect-vocabulary.json`):** added trigger weights for the 32 triggerable launch events previously carrying `TBD:RESET-46` (all existing numbers unchanged): phase_started/ended (0.4), permanent_entered_battlefield (0.8), token_created (0.75), card_played/ability_activated (0.85), card_drawn (0.7), card_discarded (0.6), card_exiled (0.55), unit_processed (0.8), unit_attacks (0.9), unit_blocks (0.85), unit_blocked (0.8), damage_dealt (0.7), life_lost/debt_added (0.8/0.9), life_gained/ward_absorbed (0.7/0.75), ward_expired (0.5), counter_added/removed/moved (0.7/0.65/0.65), status_added/removed (0.8/0.5), unit_committed/ready (0.65/0.55), resource_capacity_gained/spent (0.9/0.5), debt_paid/unpaid (0.75/0.8), permanent_destroyed (0.55), operation_triggered (0.85). Launch ops/keywords already had weights (`effect_points.*`/`reset_effect_points.*`, `card_cost:<keyword>` backed by `keyword_templates.by_keyword`); registry now has no launch op/keyword/triggerable-event TBD placeholders. `data/generations/gen-01/compiled/dev/keywords.json` and the compiled manifest were regenerated by `content_compile.py compile`; the derived keyword cost points reflect the resolved trigger weights (no existing model weight was changed).
- **Tests:** `tests/unit/ai/launch_mechanics_ai_test.gd` (10 tests per mechanic + decision defaults + hidden-info/leak/determinism), `tests/unit/sim/scenario_probe_test.gd` (dev compiled content and launch manifest completion assertions), `tools/tests/test_reset18_launch_coverage.py` (cost-weight/registry/probe/AI contracts).

## Coverage summary

- **Launch ops/events/keywords:** `ScenarioProbe.run_all({}).mechanics.launch_coverage.all_covered == true` - 16/16 launch ops exercised by `LaunchMechanicProbes`; all launch events covered by the scenario event/decision probe surfaces; 13/13 launch keywords covered by both template expansion probes and runtime keyword probes. Slice cards also exercise Collect/Buyout/Assemble/Refit/Muster/Assess/Command/Breakthrough/Extort/Fallback through their compiled abilities.
- **Current compiled dev source (RESET-30 vertical slice):** all 20 entries and 33 compiled abilities probed with 100% measured coverage (10 cards, 5 Leaders, 5 Doctrines, 33/33 abilities; `dev_cards=10`, `dev_abilities=33/33`), including the 10 literal keyword carriers and optional component-cost triggers (Assemble/Buyout now resolve through the `pay_cost`/`may` wiring).
- **Current legacy content:** 56 cards / 10 Leaders / 10 Doctrines / 99/99 abilities, 24/24 ops exercised (unchanged existing scenario coverage).
- **Alpha-card coverage follow-up:** RESET-30 slice content and future RESET-40..44 cards compiled into `compiled/dev` are picked up automatically by `run_dev_content_probes`; the manifest fails if any dev card/ability/op/keyword is uncovered. Full alpha-card coverage is therefore tracked per content merge rather than hardcoded here.

## Commands and validation

```
python tools/ci.py
godot --headless --path . --import
godot --headless --path . --script res://tools/scenario_probe.gd -- --out <file.json>
godot --headless --path . --script res://tests/run_tests.gd
```

## Assumptions / implementation choices / follow-ups

- Heuristic point weights are deterministic implementation choices for the baseline bot; no balance claims are made here (RESET-47 calibration).
- `pay_cost` component-cost payments expose deterministic `payment_options`; the AI selects the best option, and the engine defaults to the first legal option when a response omits `payment` (legacy resource-cost responses unchanged).
- Scenario `launch_events` coverage uses the existing event/decision probe surfaces (per-event trigger contexts + decision probes); emitters remain verified by the vocabulary drift tests.
- Out of scope and untouched: Edicts (deferred D-11), new AI difficulty levels (P-13), balance tuning/card authoring (RESET-30), UI (RESET-22), and rules changes.
