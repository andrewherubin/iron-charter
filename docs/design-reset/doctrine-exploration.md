# Doctrine Design Exploration Spike

**Status:** Design exploration report — **report only**. No existing repo files, content, schemas, code, tests, or decisions were modified, committed, or pushed by this spike.
**Snapshot:** `main` at `46bb52a` (2026-12-28), reset alpha dev content (65 cards, 10 Leaders, 10 Doctrines, 13 keywords, 2 tokens, 10 dev decks, all `experimental`; live cutover running separately and untouched).
**Classification:** Designer direction in the brief is **Established**: Doctrines should likely be more passive and broader, not rigid passive + activated engines. Every specific Doctrine redesign, contract wording, and revised E-07 text below is **Proposed** (awaiting designer approval and playtest); engine/tooling change descriptions are **Implementation choice** scope once the design direction is approved. Current E-07 and P-08 in `DECISIONS.md` remain **Established** until the designer ratifies a revision.

**Inputs read:** `AGENTS.md`, `DECISIONS.md` (E-07, E-08, D-01..D-16, G-R1..G-R6), `docs/design-reset/CANONICAL_LEXICON.md` §1–§4, `docs/design-reset/grounding-review.md`, `docs/design-reset/FACTION_VISION_OVERVIEW.md`, `docs/design-reset/reset-alpha-pool.md`, faction design-reset spikes, `docs/CARD_SYSTEM.md`, `data/generations/gen-01/source/doctrines/*.yaml`, `source/leaders/*.yaml`, `source/cards/**` samples, source/schema-v2 schemas, `tools/content_lint.py`, `tools/content_compile.py`, `tools/card_cost.py`, `tools/validate_content.py`, `tools/legacy_v2_compiler.py`, `src/core/content_runtime.gd`, `src/core/trigger_system.gd`, `src/core/legal_actions.gd`, `src/core/card_play_actions.gd`, `src/core/checkpoint.gd`, `src/core/derived_state.gd`, `src/core/stat_effects.gd`, `src/core/limits_ledger.gd`, `src/core/event_context.gd`, `src/core/event_emitters*.gd`, `src/core/effect_executor.gd`, `src/core/expression_evaluator.gd`, `src/core/selector_resolver.gd`, `src/core/selector_predicates.gd`, `src/core/library_hooks/*.gd`, `src/core/state/player_view.gd`, `src/ui/{active UI files}`, `src/ai/heuristic_bot.gd`, `src/sim/scenario_probe.gd`, and relevant tests (`alpha_mechanics_test.gd`, `alpha_dev_probe_test.gd`, `alpha_dev_test.gd`, `alpha_content_test.gd`, `scenario_probe_test.gd`, `slice_smoke_test.gd`, UI tests).

---

## 1. Audit of the Current 10 Alpha Doctrines

### 1.1 Exact current content

All 10 dev Doctrines are schema-v2 `abilities` arrays, `experimental`, compiled into `data/generations/gen-01/compiled/dev/doctrines.json`. Costs are either authored component lists or model-derived resource costs (`tools/card_cost.py`).

| Id | Faction | Name | Shape | Persistent/static | Activated ability (all Development, once per turn) | Role tags |
| --- | --- | --- | --- | --- | --- | --- |
| `gov_d_civic_ledger` | Government | Civic Ledger | Static + activated | Friendly units get +0/+1 | **Pay 1 Government** (derived): create 1/1 Citizen token | defense, token_maker |
| `gov_d_schedule_of_fines` | Government | Schedule of Fines | Static + activated | Friendly units get +1/+0 | **Pay 2 Government** (authored): target opponent gains 1 Debt; you gain 1 Ward | offense, debt_source, defense |
| `mil_d_field_discipline` | Military | Field Discipline | Static + activated | Friendly units get +1/+0 | **Pay 2 Military and spend 2 Command**: create two 1/1 Conscript tokens | token_maker, currency_sink |
| `mil_d_officer_cadre` | Military | Officer Cadre | Static + activated | Friendly units get +0/+1 | **Pay 2 Military and spend 2 Command**: friendly units get +1/+0 until end of turn | defense, currency_sink |
| `ind_d_output_quota` | Industry | Output Quota | Static + activated | Friendly units get +1/+0 | **Pay 1 Industry** (derived): create 1/1 Citizen token | token_maker |
| `ind_d_artificer_guilds` | Industry | Artificer Guilds | Static + activated | Friendly units get +0/+1 | **Pay 2 Industry** (authored): put a +1/+1 counter on target friendly unit; create 1/1 Citizen token | counter_growth, token_maker |
| `com_d_compound_ledger` | Commerce | Compound Ledger | Activated only | — | **Pay 2 Commerce** (derived): draw a card; target opponent gains 1 Debt | card_flow, debt_source |
| `com_d_creditors_docket` | Commerce | Creditors' Docket | Static + activated | Friendly units get +0/+1 | **Pay 2 Commerce** (authored): target opponent gains 1 Debt; friendly units get +1/+0 until end of turn | board_buff, debt_source |
| `und_d_street_network` | Underworld | Street Network | Activated only | — | **Pay 2 Underworld and spend 2 Leverage**: create two 1/1 Citizen tokens | token_maker, currency_sink |
| `und_d_long_ledger` | Underworld | The Long Ledger | Static + activated | Friendly units get +0/+1 | **Pay 1 Underworld and spend 2 Leverage**: target opponent loses 2 life | defense, reach, currency_sink |

### 1.2 Measured shape and narrowness

- **10/10 Doctrines have exactly one activated Development ability, once per turn.** There are **zero** triggered Doctrine abilities and **zero** passive-only Doctrines.
- **8/10** are "static team aura + pay X once/turn → token / counter / status / Debt / burst buff". The only two without a static aura (`com_d_compound_ledger`, `und_d_street_network`) are still "pay X once/turn → draw+Debt" and "pay X + spend 2 Leverage → two tokens".
- **8/10** static abilities are the same two templates: friendly units **+1/+0** (2) or **+0/+1** (6). Static Doctrine support is effectively one op (`modify_stats` friendly-unit aura); nothing else continuous is available to a Doctrine except a one-time setup effect.
- **7/10** activations create tokens, add a counter, or add Debt/status/buff as their primary output. Four spend a banked currency (`Command` ×2, `Leverage` ×2) as part of the activation cost.
- **Narrowness:** every Doctrine is a self-contained engine attached to the player, independent of board state except "can I pay the cost?". The passive half is usually an invisible stat adjustment; the active half is a button you press every turn when you have the mana/currency. None rewards a broad pattern of play such as attacking with Debt on the defender, blocking, processing, exerting, creating/receiving tokens, spending banked currency, or units dying, except through the fixed activation itself.
- **Overlap with Leaders and pool:**
  - Government: `Magistrate Aldous` has attack→Debt + paid once/turn Ward; `Schedule of Fines` duplicated Debt+Ward as a Doctrine activation. `Civic Ledger`'s paid Citizen duplicates the generic token stream already produced by Muster/Directives and Orla Vey in Commerce (not Government, but same engine shape).
  - Military: both Military Doctrines spend 2 Command + 2 Military; `Intendant Harrow` already converts processing→Command and spends 2 Command for +2/+2, and cards `Signal Relay`, `Siege Bombard`, `Fire Mission` already sink Command. The Doctrines add two more Command sinks but little new identity.
  - Industry: `Civic Ledger`/`Output Quota`/`Artificer Guilds` are all "paid token maker" variants; `Artificer Guilds` overlaps `Foreman Kessler`'s +0/+1 aura and paid counter, and `Treadle Mill`'s counter production. `Director Maren Holt` makes processing→Citizens and exert→counters, which `Artificer Guilds` and `Civic Ledger`/`Output Quota` echo mechanically rather than complementing.
  - Commerce: `Compound Ledger` is a repeatable draw + Debt engine (flagged in the Commerce spike and grounding guardrails as the exact anti-pattern Commerce should move away from: no repeatable raw draw in Commerce, no "draw + Debt" engine). `Creditors' Docket` is an aura + Debt + burst, overlapping `Guildmaster Orla Vey`'s paid token/aura engine in shape and Sera Quill's Debt reach in theme.
  - Underworld: `Street Network` is a Leverage→tokens button; `Dockboss Sable` already buffs tokens and spends Leverage for a Citizen. `The Long Ledger` is a Leverage→life-loss button; `Broker Vex` already converts paid Underworld mana into target-opponent life loss. The two Doctrines sit beside the two Leaders rather than expanding the faction's decision space.
- **UI/decision cost:** every Doctrine always shows a READY/USED badge, a "drag to activate" hint, and consumes the shared once-per-turn Doctrine activation allowance, even though the decision is almost always "activate if affordable".

### 1.3 How E-07 is actually encoded

E-07 ("Each faction has multiple Doctrines. A Doctrine combines a persistent strategic effect and a meaningful activated ability with costs/restrictions. Doctrines belong to the primary faction.") and P-08 are **Established** (`DECISIONS.md`). Their enforcement is uneven across layers:

| Layer | Current requirement / behavior | File(s) |
| --- | --- | --- |
| Design decisions | E-07 + P-08 say persistent effect **and** activated ability; P-08 says once per turn during own Development; U-03 freely combinable | `DECISIONS.md` §2, §4 |
| Rules text (live v0.1) | §8.2: each Doctrine has a persistent effect and an activated ability usable once per turn during Development | `GAME_RULES.md` §8 |
| Rules delta (reset) | §8.2 reproduced unchanged ("baseline P-08 unchanged") | `docs/design-reset/GAME_RULES_RESET_DELTA.md` §8 |
| Source YAML schema | **Does not require both**: `abilities` array, min 1, max 6, items are uniform AbilitySpec (`static`/`triggered`/`activated`). Already permits passive-only and triggered Doctrines | `data/schemas/source/doctrine.schema.json`, `source/common.schema.json` |
| Schema v2 compiled schema | **Does not require both**: `abilities` min 1, max 6, uniform AbilitySpec kinds | `data/schemas/schema-v2/doctrine.schema.json`, `schema-v2/common.schema.json` |
| Legacy v1 schema / compiler | **Requires both** flattened objects: `persistent_effect` (min 1 effect) and `activated_ability` (`kind: activated`, `timing` required), and `legacy_v2_compiler.compile_doctrine` emits static + activated abilities. This governs the live legacy 56-card iteration only | `data/schemas/doctrine.schema.json`, `tools/legacy_v2_compiler.py:261` |
| Source compiler | No static+activated rule; normalizes any abilities array, derives resource cost only for `activated` abilities without authored cost | `tools/content_compile.py` (`_normalize_ability`, `_assign_activated_costs`, `_compile_doctrine` branch) |
| Content lint | No static+activated rule and no doctrine ability-kind rule. Generic caps: **max 2 ability slots per definition** (`MAX_ABILITIES_PER_CARD = 2`, needs `design.complex_approval` above), max 3 selectors per ability; plus ID/path, cost-text, rules-text alignment, pool counts | `tools/content_lint.py` |
| Engine runtime adapter | **Hard-coded to the legacy split**: collects all `static` ability effects into `persistent_effects`; keeps only the **first** `activated` ability as flattened `effects`/`cost`/`cost_components`/`limits`/`timing`; **silently drops `triggered` Doctrine abilities and any extra activated abilities** | `src/core/content_runtime.gd:347` |
| Setup / persistent effects | Applies one-time setup ops `gain_resource_capacity`, `gain_life`, `draw_cards`, `gain_shield`, `create_token`; continuous `modify_stats` auras live in `DerivedState` layer 4, restricted to `friendly_unit`/`friendly_leader` scope with `while_source_on_battlefield` duration | `src/core/checkpoint.gd:201`, `src/core/derived_state.gd:802` |
| Trigger system | Collects triggers only from Operations in `operation_zone`, cards on `battlefield`, and cards in `graveyard`; **never scans the player's Doctrine**. Some events (`unit_destroyed`, `permanent_destroyed`, `unit_sacrificed`, `permanent_sacrificed`, `card_entered_graveyard`) carry pre-collected `trigger_entries` and no `trigger_seats`, which would also bypass a doc scan unless added as a separate hook | `src/core/trigger_system.gd:92`, `src/core/event_context.gd:396`, `src/core/event_emitters_state.gd`, `event_emitters_combat.gd:544` |
| Activation protocol / legal actions | `activate_doctrine` is always considered whenever config is non-empty and the shared allowance is unused; empty `effects` is accepted as a valid activation (so a passive-only config would still offer a no-op action); `PlayerView` exposes only the flattened activated `effects` to the owner | `src/core/card_play_actions.gd:145`, `src/core/legal_actions.gd:316`, `src/core/state/player_view.gd:103` |
| Scenario probe | For v2 Doctrines, `static` is marked measured without exercising it; `activated` is exercised via `activate_doctrine`; any `triggered` Doctrine ability returns `UNSUPPORTED_DOCTRINE_ABILITY_KIND` and fails `ok` | `src/sim/scenario_probe.gd:322` |
| Curated tests | Legacy alpha-content validator (`alpha_content_test.gd::_validate_doctrine`) requires persistent effects + activated Development once-per-turn; alpha dev probe tests assert the current activated Doctrine flows; `alpha_dev_test.gd` asserts Field Discipline/Street Network spend-counter costs; `slice_smoke_test.gd` asserts `doctrine_activated_field_discipline > 0` | `tests/unit/core/{alpha_content_test,alpha_dev_probe_test,alpha_dev_test,slice_smoke_test}.gd` |
| UI | Setup/detail previews read legacy `persistent_effect`/`activated_ability` fields (dev v2 defs fall back to `rules_text`); Doctrine widget always shows READY/USED and "drag to activate"; the shared activation allowance is always a visible resource | `src/ui/{setup_view,board_view,arena_view,card_presentation}.gd` |
| AI | Heuristic bot only scores `activate_doctrine` using flattened `doctrine.effects`; it has no explicit Doctrine trigger/static valuation hook (passive stats affect board evaluation indirectly) | `src/ai/heuristic_bot.gd:853` |
| Tooling that assumes `activated_ability` | `card_cost.py` check/apply reads `doctrine.get("activated_ability")` (legacy live path); `validate_content.py` and `vocabulary_registry.py` similarly scan legacy fields. These must be kept or adapted at cutover when the live file becomes schema-v2 `abilities` | `tools/{card_cost,validate_content,vocabulary_registry}.py` |

Key takeaway: **the source/schema-v2 format already permits passive-only and triggered Doctrines, but the rules text, legacy schema, runtime adapter, trigger system, probes, UI assumptions, and documentation still assume static aura + one activated ability.** The rigidity is in runtime/presentation/docs/tests, not in the new YAML ability schema itself.

### 1.4 Why the designer's instinct is right

1. **It narrows the design space.** Requiring an activated ability on every Doctrine means every Doctrine must have a repeatable, costed action. That pushes designs toward the same templates: pay mana → token, pay mana → +1/+1 counter, pay mana → Debt, pay mana → team pump. Broad passive ideas (rule-of-play triggers, attack/block/process/exert payoffs, death/attrition engines, event filtering, protection/recursion, conditional bonuses) cannot be expressed in today's Doctrine runtime at all because triggered Doctrines are silently dropped.
2. **Doctrines start to feel like extra engines or Leaders.** Leaders are deployable units with abilities and a board presence; when Doctrines also have a paid once-per-turn engine, both layers compete for the same design space (pay X each turn for value) and overlap with Leaders (Aldous' paid Ward, Orla Vey's paid Citizen, Kessler's paid counter, Sable's paid Citizen, Harrow's Command sink all look like Doctrine activations). E-08 separates Leader and Doctrine conceptually; mandatory activated Doctrines blur that separation in practice.
3. **It encourages repetitive play.** Once a Doctrine has a costed once-per-turn activation, the default play pattern is "if affordable, press the button". That is not a strategic decision; it is a mana sink on rails. It also puts every Doctrine behind the same shared once-per-turn activation allowance, so Doctrines feel interchangeable rather than identity-defining.
4. **UI and rules clutter.** Every Doctrine needs a ready/used badge, an activate affordance, a target prompt when relevant, a payment prompt when generic allocation is ambiguous, and a line in the action menu. Doctrines with no activated ability need none of that: they are read once, then observed through their triggers/auras.
5. **It suppresses the passive half.** Because the activation carries the power budget, the passive half is usually a flat stat aura (+0/+1 or +1/+0) rather than an interesting strategic posture. The current pool has 8/10 Doctrines sharing those two auras, and no static Doctrine effect other than `modify_stats` is supported.
6. **Auras + buttons are invisible or repetitive.** Static stat auras are low-agency and stack invisibly with tokens; the activated button is the only visible event. Passive triggered effects tied to events the player already performs ("when you exert", "when a friendly unit blocks", "when you give Debt", "when you gain Leverage") are visible, teach the faction's play pattern, and reward playing the shared game well.

### 1.5 Counterarguments (and why they do not require mandatory activations)

- **Player agency and decision density.** Activated abilities give a player a deliberate choice each turn, particularly when mana would otherwise go unused, and can create tactical options (when to activate, which target, whether to hold up resources). A pool of 100% passive Doctrines risks the game feeling on autopilot or "set and forget", especially for a player who likes planning around an engine.
- **Late-game mana/currency sinks.** Activated abilities can absorb surplus resources or banked Command/Leverage, providing reach or a way to convert a stalled board into value. Removing all Doctrine sinks reduces the number of places to spend currency (though the current Military/Underworld sink budgets still pass without Doctrine sinks — see §4).
- **Agency can be preserved without a mandatory button.** Conditional triggers, optional `may` costs on triggers, and one genuinely meaningful activated ability (modal/tactical/setup-dependent, not "pay X → token/counter/buff") preserve choice while avoiding the rigid template. That is exactly what **Model B** below is for.
- **Designer preference, not a ban.** "Generally more passive" is compatible with keeping the activated ability *available* in the framework and using it selectively (perhaps 0–2 of 10 alpha Doctrines after playtest). It should not be structurally mandatory.

---

## 2. Models / Options for Doctrines

### 2.1 Comparison

| Model | Definition | Pros | Cons / risks | Engine/tooling fit |
| --- | --- | --- | --- | --- |
| **A. Pure passive / always-on policy** | Every Doctrine has only static and/or triggered abilities. No activated abilities at all; `activate_doctrine` removed/never offered | Cleanest mental model; zero button clutter; fastest UI/readability; all Doctrines become visible rule-of-play posture; decisions come from when to trigger conditions (attack, block, exert, process, spend, deploy), not from a button | No intentional mana/currency sink on Doctrines; players who like "hold up mana and activate" lose that axis; if a future Doctrine concept genuinely needs an on-demand tactical option, the framework cannot express it | Requires the same Doctrine-trigger support as B; simpler because no activated presentation/action path needed (keep legacy support while old content lives) |
| **B. Flexible passive-first, optional activated ability** | Every Doctrine has 1–2 abilities. At least one is passive (static or triggered). An activated ability is **optional**, and when present must be limited and materially strategic (not a default pay-X engine). Default alpha designs use none | Preserves the designer's desired direction while keeping the door open for the rare Doctrine where an on-demand choice adds real agency/late-game use; rules/lint can allow the option without forcing it; supports mixed designs after playtest | Slightly more complex contract/UI than A (must detect passive-only vs activated-capable and present both cleanly); temptation to drift back to default buttons unless strong guidance/lint | Best structural fit: schema-v2 already supports any mix; needs doctrine-trigger runtime + passive-only guards/UI; activated path already works and stays |
| **C. Current mandatory static + activated** | E-07/P-08 as written; each Doctrine must have a static persistent effect and an activated Development once/turn ability | Existing engine/tests/UI; guarantees every Doctrine has a visible button and a baseline passive effect | Rigid template; narrow design space; repetitive play; overlaps Leaders; UI clutter; blocks all triggered/passive Doctrine design; difficult to make broad without another aura | Today's runtime path; but triggered Doctrines explicitly unsupported (`UNSUPPORTED_DOCTRINE_ABILITY_KIND`), so this model cannot evolve without changes anyway |

### 2.2 Recommendation

**Adopt Model B (flexible passive-first, optional activated ability) as the default Doctrine contract, and make the recommended 10 alpha Doctrines fully passive (10/10, 0 activated) to directly test the designer's instinct.** Keep the activated ability supported in schema/runtime/UI as a *selective* option for future Doctrines or post-playtest revisions, but do not require it. Model A is the fallback if playtesting shows even optional activated Doctrines drift back into button-spam design; choosing B now costs almost nothing extra over A and preserves the option (and keeps old legacy content working during cutover).

This is not a quiet deletion of E-07's intent: it keeps "persistent strategic effect" as the mandatory core, keeps "meaningful activated ability with costs/restrictions" as an allowed option when genuinely meaningful, and removes the word "and" as a universal requirement. E-08 (Doctrine and Leader are separate concepts, both primary-faction) is unchanged and is reinforced by avoiding duplicate roles.

### 2.3 Proposed Doctrine design contract

**What a Doctrine is:** an organization-wide strategic posture and identity statement, selected pre-match outside the deck, belonging to the primary faction, always active while its owner is alive (not a card, not a permanent, cannot be targeted or destroyed). It should describe *how the organization fights, administers, produces, trades, or collects favors* — not a single card combo or a repeatable button.

**Ability composition (default alpha):**
- **1–2 abilities total** (matches the existing lint cap `MAX_ABILITIES_PER_CARD = 2`; above 2 requires explicit `design.complex_approval`).
- **At least one passive ability** (static or triggered) in alpha.
- **Activated ability: optional.** At most one per Doctrine. If present, it must be once per turn / explicit limit and must be a genuinely strategic decision (choice of mode/target, timing tension, conversion of a real board/currency state, or setup-dependent payoff). Avoid "Development: pay X → create a token / put a counter / add Debt / gain Ward / minor buff" as the default template.
- **Static passives:** currently engine-supported only for continuous `modify_stats` auras on friendly units/leaders with `while_source_on_battlefield`. Static auras should be broad (army-wide or a clearly typed group like tokens or counter-bearers), not hidden mini-engine text. Do not assume conditional static auras (e.g., "while you have X") without new engine support; express conditional behavior as a triggered ability with a condition.
- **Triggered passives:** built only from the frozen launch event registry, expression conditions, selector filters, and closed ops. Prefer:
  - **own-action triggers** (you attack, block, exert, process, deploy, create a token, gain/spend a counter) over opponent-action triggers where diagonal in teams/FFA;
  - **once-per-turn (or otherwise bounded)** for repeatable free value (especially token creation or extra counters);
  - **automatic/no-prompt** where possible (use `event_subject` or `all` selectors; avoid per-trigger target prompts unless the trigger itself is the decision);
  - **team-safe wording/scopes**: use "another player" for triggers that would otherwise fire on a teammate's event unless a team-aware opponent predicate is added; default recurring Debt/life-loss to target/defending player; each-opponent only explicit and bounded (D-15).
- **Complexity:** max 2 abilities, ≤3 selectors per ability, one condition/trigger per ability, no nested replacement/prevention, no new zones/counters/statuses/tokens/cost types. UI should be readable in 1–3 short lines (the `rules_text` is the contract; triggered lines state trigger + effect; no debug terms).
- **Breadth:** each Doctrine should support at least two cards or one archetype plus a general fallback, and should not depend on a single specific card being in play. It should complement **both** of its faction's Leaders without duplicating either Leader's unique activated/triggered role (E-08). Ideally it works whether the Leader is deployed or not.
- **Power level:** comparable to the current alpha Doctrine package (one broad baseline + one bounded payoff), but evaluated after removing paid cost: free triggers must be lower-rate than paid activations. Target: a Doctrine should feel worth choosing for its identity and should never be an auto-win or a snowball/looping engine. No printed capacity ramp, no repeatable raw draw engine in Commerce, no recursion engine in Underworld, no self-damage draw; respect D-12/grounding guardrails.
- **Doctrine identity vs card identity:** Doctrines should not just replicate a keyword or Leader activated ability. They can *amplify* a faction's shared mechanics (e.g., Ward gain, Debt given, block/Vigil, Command gain, token creation, Exert, +1/+1 counters, Leverage gain/spend) but should attach a different, broad consequence.

### 2.4 Proposed revised E-07 wording (for designer approval)

Current (`DECISIONS.md`, **Established** — not changed by this report):

> **E-07:** Each faction has multiple Doctrines. A Doctrine combines a persistent strategic effect and a meaningful activated ability with costs/restrictions. Doctrines belong to the primary faction.

**Proposed replacement (Status: Proposed, awaiting designer approval):**

> **E-07 (Proposed revision):** Each faction has multiple Doctrines. A Doctrine is an organization-wide strategic posture belonging to the primary faction. It provides a persistent strategic effect expressed through one or more **passive abilities** (always-on static effects and/or rule-of-play triggered abilities); an **activated ability is optional**, and if present must be bounded (for example once per turn or an explicit limit) and must create a meaningful strategic choice rather than a routine repeatable value engine. Doctrines are primary-faction only and must not duplicate a Leader's role.

**Companion rules wording proposal (for `GAME_RULES.md` §8.2 / reset delta §8.2 and P-08, Proposed):**

> 8.2 Each Doctrine has one or more abilities defined in data using the closed ability model: passive abilities are always active while the owner is in the game (static effects apply continuously; triggered abilities trigger automatically when their event and condition are met), and a Doctrine may additionally have an activated ability usable during its owner's Development Phase (or as stated) by paying its cost and obeying its restrictions. No Doctrine is required to have an activated ability. `extra_activation` permits an additional use of the Doctrine activation allowance only if the Doctrine has an activated ability.

Keep P-08 note: the shared once-per-turn Doctrine activation allowance (`player.turn.doctrine_activated`) still exists for Doctrines that have an activated ability; passive-only Doctrines neither consume nor need it. U-03 (free Leader×Doctrine pairing within primary faction) remains unchanged.

---

## 3. Proposed Redesigned 10 Alpha Doctrines (Recommended Set)

All entries are **Proposed**, retain the existing ids so decks/manifests/presets do not churn, and use **only** existing closed-vocabulary ops, events, conditions, selectors, counters, tokens, and triggers. **All 10 are passive-only (static and/or triggered); none has an activated ability.** That intentionally tests Model B's passive-first default; §3.4 gives alternatives (including optional activated ideas) if the designer wants to keep some button agency in alpha.

### 3.1 Summary table

| Faction | Id / Name | Abilities (kind) | Rules text (proposed) | Strategic posture |
| --- | --- | --- | --- | --- |
| Government | `gov_d_civic_ledger` / **Civic Ledger** | Static + triggered | Friendly units get +0/+1. Whenever you gain Ward, create a 1/1 Citizen token. (once each turn) | Civic defense: resilient officials and wards raise citizen levies |
| Government | `gov_d_schedule_of_fines` / **Schedule of Fines** | Static + triggered | Friendly units get +1/+0. Whenever you give another player Debt, that player loses 1 life. (once each turn) | Tax enforcement: an aggressive board plus Debt-to-bleed pressure |
| Military | `mil_d_field_discipline` / **Field Discipline** | Static + triggered | Friendly units get +0/+1. The first time a friendly unit blocks each turn, it gets +1/+1 until end of turn. | Disciplined defense: blockers win exchanges; Vigil-friendly |
| Military | `mil_d_officer_cadre` / **Officer Cadre** | Static + triggered | Friendly units get +1/+0. The first time you gain Command each turn, create a 1/1 Conscript token. | Officer corps: banked Command becomes forced-march bodies |
| Industry | `ind_d_output_quota` / **Output Quota** | Static + triggered | Friendly units get +1/+0. The first time you create one or more token Units each turn, create an additional 1/1 Citizen token. | Production: offensive output and token amplification |
| Industry | `ind_d_artificer_guilds` / **Artificer Guilds** | Triggered + triggered | The first time you exert a friendly unit each turn, put a +1/+1 counter on it. The first time you put one or more +1/+1 counters on a friendly unit each turn, put an additional +1/+1 counter on that unit. | Craft and labor: Exert and counters snowball visibly but are capped per turn |
| Commerce | `com_d_creditors_docket` / **Creditors' Docket** | Static + triggered | Friendly units get +0/+1. The first time you give another player Debt each turn, friendly units get +1/+0 until end of turn. | Obligation as leverage: Debt payments harden your whole board |
| Commerce | `com_d_compound_ledger` / **Compound Ledger** | Triggered + triggered | Whenever a friendly unit attacks a player who has 2 or more Debt, it gets +1/+1 until end of turn. The first time each turn another player pays Debt, create a 1/1 Citizen token. | Compounding obligation: debtors bleed in combat and their payments feed your board |
| Underworld | `und_d_street_network` / **Street Network** | Triggered + triggered | The first time you gain Leverage each turn, gain 1 additional Leverage. The first time a friendly non-token Unit is destroyed each turn, create a 1/1 Citizen token. | Street resilience and favor flow: wider Leverage income and Fallback insurance |
| Underworld | `und_d_long_ledger` / **The Long Ledger** | Static + triggered | Friendly units get +0/+1. The first time you spend Leverage each turn, target opponent loses 1 life. | Favors come due: protecting the crew while turning Leverage sinks into unpreventable reach |

### 3.2 Detailed proposals

Format: rules text; ability mapping; why it is broad/interesting; Leader/card fit; power/complexity risk. Full feasibility is summarized in §4.2.

#### Government

**1. Civic Ledger (`gov_d_civic_ledger`) — Proposed**
- **Rules text:** "Friendly units get +0/+1. Whenever you gain Ward, create a 1/1 Citizen token. (once each turn)"
- **Mapping:**
  - Ability 1 `static`: selector `allies` friendly battlefield units `all: true`; `modify_stats` power 0 / toughness 1 / `while_source_on_battlefield`.
  - Ability 2 `triggered`: `trigger: counter_added`, `once_per_turn: true`; `condition`: `all(eq(event_field.counter_id, "ward"), eq(event_field.subject, ref player.self.seat))`; effect `create_token` (`citizen_token`, count 1, controller controller).
- **Purpose:** Defensive civic posture. The aura keeps officials and Citizens alive; any Ward gain (from Aldous, Assessment Auditor, Ward Constable, High Constable, High Tribunal, future Ward cards) musters a Citizen.
- **Breadth:** Baseline aura works in every Government deck, including with Master of Works (no Ward source needed); the trigger ties into multiple Ward cards and both Government playstyles (defensive/midrange). Not tied to one card.
- **Leader interaction:** Aldous attacks for Debt and gains Ward — each Ward gain now adds a body; Master of Works processes for Citizens and pins attackers — aura protects the board. Neither duplicates the other. Civic Ledger no longer competes with Aldous for the same "pay mana for Ward" job.
- **Power/complexity risk:** Two friendly passive lines, no button. Risk: Ward chains (e.g., High Tribunal's attacked trigger + Aldous) give a free Citizen; already capped once per turn and draws no cards. Could dial to token `conscript_token` or require "first time each turn" wording (same). Watch board stall in mirrors; `+0/+1` and free Citizen may lengthen games, so consider toughness/wall watch in balance.

**2. Schedule of Fines (`gov_d_schedule_of_fines`) — Proposed**
- **Rules text:** "Friendly units get +1/+0. Whenever you give another player Debt, that player loses 1 life. (once each turn)"
- **Mapping:**
  - Ability 1 `static`: friendly units +1/+0 `while_source_on_battlefield`.
  - Ability 2 `triggered`: `trigger: debt_added`, `once_per_turn: true`; `condition`: `all(eq(event_field.actor_seat, ref player.self.seat), neq(event_field.subject, ref player.self.seat))`; selector `payer` controller `event_subject`, kinds `player`, count 1; effect `lose_life` amount 1 selector `payer`.
- **Purpose:** Attack + tax posture. Makes every Debt source a little sharper without being a repeatable activation; the life loss bypasses Ward (by rules) and stacks with Debt's own unpaid penalty.
- **Breadth:** Rewards every Government Debt source (`Tax Assessor`, `Assessment Auditor`, `Grand Assessor`, `High Constable`, `High Constable`'s Exert, `Assessment Bureau`, `Notice of Assessment`, `Ward Constable` reprisal, Aldous) plus any cross-faction Debt card. The +1/+0 aura makes every attacker relevant, not only Assess units.
- **Leader interaction:** Aldous's attack triggers Debt → free 1 life loss in addition to his own damage; Master of Works can pin blockers so Debt-adding attacks connect. No duplicate of either Leader's paid abilities.
- **Power/complexity risk:** Free recurring 1 life/turn on top of Debt; 1/turn cap prevents multi-attacker Debt chaining from bleeding too fast. Uses "another player" for team-safety; FFA it targets whichever debtor you picked, not each opponent. If House playtest shows Government too strong, change "loses 1 life" to "you gain 1 Ward" (requires substituting `add_counter` ward) or raise the trigger to "Debt 2+".

#### Military

**3. Field Discipline (`mil_d_field_discipline`) — Proposed**
- **Rules text:** "Friendly units get +0/+1. The first time a friendly unit blocks each turn, it gets +1/+1 until end of turn."
- **Mapping:**
  - Ability 1 `static`: friendly units +0/+1.
  - Ability 2 `triggered`: `trigger: unit_blocks`, `once_per_turn: true`; `condition`: `eq(event_field.actor_seat, ref player.self.seat)`; selector `blocker` controller `event_subject`, zone `battlefield`, kinds `unit`, count 1; effect `modify_stats` power 1 / toughness 1 / `until_end_of_turn` selector `blocker`. Resolves in the pre-damage block-trigger window, so the block bonus applies before combat damage.
- **Purpose:** Defensive discipline. Rewards the Military block plan and works with Vigil; turns one key block each turn into a favorable trade or a brick wall.
- **Breadth:** Any Military unit can block; works with wide Conscript/Citizen boards (though Conscripts cannot block — use real Units) and tall Rampart Captain/Siege Bombard lines. Doesn't require Command or a specific keyword.
- **Leader interaction:** Marshal Vane's own block debuff + Field Discipline's bonus on the same block makes blocking math decisive; Intendant Harrow can still buff a blocker and process for Command. Field Discipline no longer needs Harrow/Command sinks at all, so it works equally with Vane.
- **Power/complexity risk:** Low complexity. Potential defensive stall; once-per-turn cap limits it. If stalls appear, drop to `+1/+0` or remove the toughness component. Note the forced-attack Conscripts bypass the block plan (good faction tension).

**4. Officer Cadre (`mil_d_officer_cadre`) — Proposed**
- **Rules text:** "Friendly units get +1/+0. The first time you gain Command each turn, create a 1/1 Conscript token."
- **Mapping:**
  - Ability 1 `static`: friendly units +1/+0.
  - Ability 2 `triggered`: `trigger: counter_added`, `once_per_turn: true`; `condition`: `all(eq(event_field.subject, ref player.self.seat), eq(event_field.counter_id, "command"))`; effect `create_token` (`conscript_token`, count 1, controller controller).
- **Purpose:** Officer corps that converts newly banked Command into forced-march bodies. It rewards deploying Command units and processing with Harrow, and gives the active aggressive Military posture a steady stream of Conscripts without needing a Command-sink activation.
- **Breadth:** Any source of Command gain triggers it once per turn (`Standard Bearer`, `Field Adjutant`, `Breach Column`, Harrow's processing, future Command cards). The +1/+0 aura supports every attacker including the Conscripts themselves — a clean synergy, because +1/+0 Conscripts hit for 2 and must attack.
- **Leader interaction:** Intendant Harrow gains Command from processing then creates a Conscript and still spends Command on his own +2/+2; Marshal Vane gets a wider board to attack with and benefits from the aura. Officer Cadre no longer duplicates Harrow's benefit from *spending* Command; it rewards *gaining* Command.
- **Power/complexity risk:** Conscript forces attacks, so it pressures the Military player too (cannot hold back for defense). Once per turn caps it. Reset-alpha Command sinks after redesign: `Signal Relay`, `Siege Bombard`, `Fire Mission` (optional), Harrow = 4 total, 3 non-Leader/Doctrine, still meets D-04's ≥4/≥2 minimum but with zero margin — flag to watch if any sink card changes. Could swap the token to Citizen (defensive) or gain Command? No, token is thematic.

#### Industry

**5. Output Quota (`ind_d_output_quota`) — Proposed**
- **Rules text:** "Friendly units get +1/+0. The first time you create one or more token Units each turn, create an additional 1/1 Citizen token."
- **Mapping:**
  - Ability 1 `static`: friendly units +1/+0.
  - Ability 2 `triggered`: `trigger: token_created`, `once_per_turn: true`; `condition`: `eq(event_field.actor_seat, ref player.self.seat)`; effect `create_token` (`citizen_token`, count 1, controller controller).
- **Purpose:** Offensive production. The +1/+0 aura keeps the board aggressive; any token creation (Assemble units, Pressure Release, Rolling Line, cross-faction Muster/Stack cards) pays out an extra Citizen once per turn. Turns Assemble and token engines into slightly wider boards without a mana button.
- **Breadth:** Aura applies to all units including non-tokens; trigger rewards every token producer (Assemble on Line Crew/Shift Bell Crew/Charterworks Crew, Pressure Release, Rolling Line, and cross-faction token cards). Works with both Leaders (Kessler wants units to attack; Maren Holt generates Citizens herself via processing and then gets an extra one on first creation).
- **Leader interaction:** Kessler's +0/+1 defensive aura and paid +1/+1 counter still give a tall axis; Maren Holt's processing→Citizen is the first token creation each turn, now doubled once/turn. Neither is duplicated; Output Quota is the wide-production posture.
- **Power/complexity risk:** Once-per-turn extra body is bounded but free; token count is already a known Industry/Government balance pressure. If too strong, raise to "The first time you create two or more token Units each turn..." (requires condition count or event `amount`? `token_created` event payload amount = created count; condition `gte(event_field.amount, 2)` works — feasible with `event_field`). Recursion safe if `once_per_turn` is marked at trigger collection (the extra Citizen's own `token_created` will not re-trigger); must verify engine implementation marks at queue time.

**6. Artificer Guilds (`ind_d_artificer_guilds`) — Proposed**
- **Rules text:** "The first time you exert a friendly unit each turn, put a +1/+1 counter on it. The first time you put one or more +1/+1 counters on a friendly unit each turn, put an additional +1/+1 counter on that unit."
- **Mapping:**
  - Ability 1 `triggered`: `trigger: unit_committed`, `once_per_turn: true`; `condition`: `all(eq(event_field.reason, "exert"), eq(event_field.controller, ref player.self.seat))`; selector `unit` controller `event_subject`, zone `battlefield`, kinds `unit`, count 1; effect `add_counter` counter `+1/+1`, amount 1, selector `unit`.
  - Ability 2 `triggered`: `trigger: counter_added`, `once_per_turn: true`; `condition`: `all(eq(event_field.counter_id, "+1/+1"), eq(event_field.controller, ref player.self.seat))`; selector `unit` controller `event_subject`, zone `battlefield`, kinds `unit`, count 1; effect `add_counter` counter `+1/+1`, amount 1, selector `unit`.
- **Purpose:** Guild craftsmanship. Rewards Exert labor (Assemble, Boiler Tender, Treadle Mill, Maren Holt) with visible permanent growth, and amplifies every first counter placement each turn (Treadle Mill, Kessler, Crane Overseer, its own exert payoff). The two triggers can both fire on the first exert of the turn (one counter from Exert, one from the counter trigger), making the first investment of the turn feel impactful.
- **Breadth:** Works with Exert/Assemble units and all counter producers; no static aura needed, so the "craft/tall" posture is distinct from Output Quota's wide/offensive posture. Still uses units and combat.
- **Leader interaction:** Kessler's paid counter plus Artificer's first counter add an extra counter; Maren Holt's Exert-to-counter trigger and Crane Overseer trigger Artificer. It rewards playing the Industry board rather than a single card. Note `counter_moved` (Refit) is explicitly not `counter_added` and does not double-trigger the second ability (good: Refit moves counters, does not create them); moving counters with Refit still supports tall distribution.
- **Power/complexity risk:** Highest snowball potential in the set because the two triggers chain on the first exert; both are once/turn. Counter growth is permanent and interacts with Kessler/Maren/Treadle Mill/Crane Overseer. If playtest shows too much, cut ability 2 (leaving only the exert→counter trigger) or make ability 2 `+0/+1`/only on Treadle Mill-like effects; start with both but mark as high-watch. Nested `counter_added` must not exceed once per turn (mark at queue time).

#### Commerce

**7. Creditors' Docket (`com_d_creditors_docket`) — Proposed**
- **Rules text:** "Friendly units get +0/+1. The first time you give another player Debt each turn, friendly units get +1/+0 until end of turn."
- **Mapping:**
  - Ability 1 `static`: friendly units +0/+1.
  - Ability 2 `triggered`: `trigger: debt_added`, `once_per_turn: true`; `condition`: `all(eq(event_field.actor_seat, ref player.self.seat), neq(event_field.subject, ref player.self.seat))`; selector `allies` friendly battlefield units `all: true`; effect `modify_stats` power 1 / toughness 0 / `until_end_of_turn` selector `allies`.
- **Purpose:** Debt as leverage. Issuing Debt firms up the whole board for a turn, rewarding Debt sources with tempo. No card draw, no life gain, no Shield; keeps Commerce's "no repeatable raw draw" guardrail intact.
- **Breadth:** Works with every Debt source (Notice Server Assess, Principal Receiver, Sera Quill, Collection Office, Collection Notice, Arrears Adjudicator etc.) and all attack-based Commerce units because Debt given during attack triggers before damage (attack triggers resolve before blockers/damage), so the +1/+0 applies to the current combat. Both Leaders use it (`Sera Quill` attacks for Debt; `Orla Vey` aura + Citizen plan).
- **Leader interaction:** Sera Quill's attack adds Debt and turns on the burst; Orla Vey's +1/+0 aura stacks with the temporary +1/+0 for a strong attack turn but doesn't give tokens the way Orla's paid ability does. Neither duplicates the other.
- **Power/complexity risk:** Strong attack burst if you have a Debt trigger during combat; once per global turn and requires Debt source + attack. FFA/team wording says "another player" so it is accurate if you ever give a teammate Debt (rare). Watch alpha-strike math with Sera Quill; if too strong, change burst to `+1/+0` single target or condition "attacking player"? Keep as proposed; tune numbers.

**8. Compound Ledger (`com_d_compound_ledger`) — Proposed**
- **Rules text:** "Whenever a friendly unit attacks a player who has 2 or more Debt, it gets +1/+1 until end of turn. The first time each turn another player pays Debt, create a 1/1 Citizen token."
- **Mapping:**
  - Ability 1 `triggered`: `trigger: unit_attacks`; `condition`: `all(eq(event_field.actor_seat, ref player.self.seat), gte(ref player.defending_player.debt, 2))`; selector `attacker` controller `event_subject`, zone `battlefield`, kinds `unit`, count 1; effect `modify_stats` power 1 / toughness 1 / `until_end_of_turn` selector `attacker`. No `once_per_turn` (applies per qualifying attacker), bounded by needing 2+ Debt on the defending player.
  - Ability 2 `triggered`: `trigger: debt_paid`, `once_per_turn: true`; `condition`: `neq(event_field.subject, ref player.self.seat)`; effect `create_token` (`citizen_token`, count 1, controller controller).
- **Purpose:** Compounding obligation. Debtors in combat take extra damage from every attacker (a broad Collect-like pressure that doesn't need Collect cards), and when debtors actually pay down Debt, the ledger pays you back with a Citizen. It complements Assess/Debt-pressure and Foreclosure-style decks without drawing cards or handing out free Debt itself.
- **Breadth:** Any Commerce attack deck gets value once the defender is at 2+ Debt; all Debt sources and both Leaders can turn it on. The payment trigger rewards opponents' Debt payments (i.e., the Debt clock itself) and gives a small body; works even when you're not attacking.
- **Leader interaction:** Sera Quill/Tax collectors set Debt; Compound Ledger turns that Debt into combat damage and a body when paid. Orla Vey's aura + Citizens benefit from extra bodies; no duplicate of either.
- **Power/complexity risk:** Attack trigger has no 1/turn cap (per attacker) but condition is real (defender 2+ Debt); because `unit_attacks` resolves before damage, the attacker gets +1/+1 for its own combat. Payment trigger wording "another player" is team-safe; in FFA it can create up to one Citizen on each player's turn if multiple other players pay Debt (one per global turn), so watch token generation in 5–6 player FFA. If too much, drop payment trigger or change to "another player pays Debt" life loss; or restrict to one attacker? Keep simple.

#### Underworld

**9. Street Network (`und_d_street_network`) — Proposed**
- **Rules text:** "The first time you gain Leverage each turn, gain 1 additional Leverage. The first time a friendly non-token Unit is destroyed each turn, create a 1/1 Citizen token."
- **Mapping:**
  - Ability 1 `triggered`: `trigger: counter_added`, `once_per_turn: true`; `condition`: `all(eq(event_field.subject, ref player.self.seat), eq(event_field.counter_id, "leverage"))`; selector `self_player` controller `self`, kinds `player`, count 1; effect `add_counter` counter `leverage`, amount 1, selector `self_player`.
  - Ability 2 `triggered`: `trigger: unit_destroyed`, `once_per_turn: true`; `condition`: `all(eq(event_field.controller, ref player.self.seat), eq(event_field.token, false))`; effect `create_token` (`citizen_token`, count 1, controller controller).
- **Purpose:** The street remembers. Leverage arrives faster (any Extort attack, Dockside Bagman, Broker Vex, or future Leverage gain gives an extra once per turn), and losing a real crew member leaves a Citizen behind (broad Fallback-style insurance for non-tokens; doesn't duplicate the Fallback keyword's specific units, and tokens dying do not trigger it). Supports both wide and value builds.
- **Breadth:** Any Leverage gain triggers ability 1; any friendly non-token Unit destroyed triggers ability 2 (units, not Leaders; non-token guard; once per turn). Not tied to a single card; pairs with Extort units, Fallback units, sacrifice/trade strategies, and both Leaders.
- **Leader interaction:** Broker Vex attacks gain Leverage → extra Leverage once/turn, and his paid life-loss reach gets online faster. Dockboss Sable's token army benefits from additional bodies from destroyed units, and extra Leverage fuels her token sink. No duplication of Sable's token aura or Vex's reach.
- **Power/complexity risk:** Extra Leverage pushes the 6 cap/overflow and can accelerate high-end sinks (Tallyhouse 3 dmg, Cipher Wire, etc.); once per turn is bounded. The destroyed trigger requires `unit_destroyed` events to reach Doctrine triggers (framework must scan doctrines independently of `trigger_entries`; see §4). It is a token generator once/turn on trades; Underworld resilience identity; watch board stall/token count. Team-safe because only own units/destroyed units are checked. Condition `eq(event_field.token, false)` uses event payload context bool; if expression literal bool is awkward, use legacy condition `destroyed_nontoken` only after normalizing doctrine context to include `destroyed_token` (or keep expression).

**10. The Long Ledger (`und_d_long_ledger`) — Proposed**
- **Rules text:** "Friendly units get +0/+1. The first time you spend Leverage each turn, target opponent loses 1 life."
- **Mapping:**
  - Ability 1 `static`: friendly units +0/+1.
  - Ability 2 `triggered`: `trigger: counter_removed`, `once_per_turn: true`; `condition`: `all(eq(event_field.subject, ref player.self.seat), eq(event_field.counter_id, "leverage"))`; selector `target_opponent` controller `opposing`, kinds `player`, count 1; effect `lose_life` amount 1 selector `target_opponent`.
- **Purpose:** Favors come due. Keeps the defensive skirmisher aura, and turns every Leverage *spend* (Backroom Ledger pin, Tallyhouse damage, Cipher Wire sabotage, Call in Favors, Quiet Knock, Sable's tokens, or any future sink) into an extra unpreventable life loss once per turn. Encourages spending rather than hoarding Leverage and rewards using the faction's shared sinks instead of a Doctrine button.
- **Breadth:** Any Leverage sink triggers it (5 remaining non-Doctrine/non-Leader sinks + Sable; even Quiet Knock on an opponent's turn can trigger it once per that global turn), so it plays with every archetype and both Leaders. The static aura remains a universal defensive baseline.
- **Leader interaction:** Broker Vex's own paid reach is separate from the trigger; spending via Sable or Backroom Ledger triggers the life loss; Dockboss Sable's Leverage spend creates a Citizen and triggers Long Ledger's 1 life loss. No duplicate of a specific Leader ability.
- **Power/complexity risk:** `target_opponent` selection prompts in FFA only if more than one opponent; 1v1 auto. Trigger timing includes opponent's turn via Quiet Knock (correctly once per global turn). 1 life/turn is bounded and matches Underworld reach identity; Ward cannot absorb it (lose_life). Underworld initial screen already flagged fragility/weak performance, so this adds reach without board stats (aura stays +0/+1). Watch non-combat share in long games; 1/turn is small.

### 3.3 Current → redesigned comparison at a glance

| Doctrine | Old value pattern | New value pattern | Still works with all cards? |
| --- | --- | --- | --- |
| Civic Ledger | +0/+1 aura + paid 1G Citizen | +0/+1 aura + free Citizen once/turn when gaining Ward | Yes; more Ward synergy, no mana sink |
| Schedule of Fines | +1/+0 aura + paid 2G Debt+Ward | +1/+0 aura + 1 free life loss once/turn when giving Debt | Yes; more Debt synergy, no Ward generation |
| Field Discipline | +1/+0 aura + paid 2M+2C 2 Conscripts | +0/+1 aura + first block +1/+1 | Yes; no Command requirement |
| Officer Cadre | +0/+1 aura + paid 2M+2C team +1/+0 | +1/+0 aura + first Command gain gives 1 Conscript | Yes; no Command spend requirement |
| Output Quota | +1/+0 aura + paid 1I Citizen | +1/+0 aura + bonus Citizen on first token creation | Yes; no mana sink |
| Artificer Guilds | +0/+1 aura + paid 2I counter+Citizen | First exert → counter; first counter → extra counter | Yes; higher ceiling, no aura |
| Compound Ledger | paid 2C draw+Debt | Attackers vs 2+ Debt get +1/+1; other players' Debt payments give Citizen | Yes; removes repeatable draw, no button |
| Creditors' Docket | +0/+1 aura + paid 2C Debt+team +1/+0 | +0/+1 aura + free team +1/+0 once/turn when giving Debt | Yes; no mana sink |
| Street Network | paid 2U+2Leverage 2 Citizens | Extra Leverage once/turn; first non-token loss → Citizen | Yes; no button, keeps resilience |
| The Long Ledger | +0/+1 aura + paid 1U+2Leverage 2 life | +0/+1 aura + first Leverage spend → 1 life | Yes; encourages any Leverage sink |

Trade-off summary: Doctrines lose the intentional mana/currency sink and gain automatic/seeded value. Total free value is comparable to old "aura + paid once/turn minor effect" because old activations cost real resources/currency; the new triggers are capped once per turn (except Compound Ledger's conditional per-attacker buff) and require the player to already be doing the faction's core action. Primary balance watch items: Artificer Guilds (self-chain counters), Output Quota (free token), Military Command sink margin, Commerce Compound Ledger in FFA, and Government defensive stall.

### 3.4 Optional alternatives (1 per faction) — Proposed

| Faction | Alternative | Rules text | Notes |
| --- | --- | --- | --- |
| Government | Schedule of Fines (alt) | Friendly units get +1/+0. The first time a friendly unit attacks each turn, if the defending player has 2 or more Debt, that player loses 1 life. | Uses `unit_attacks` + `player.defending_player.debt` condition; slightly more conditional than debt_added, more "collection" flavor |
| Military | Officer Cadre (alt, demonstrates optional activated ability) | Friendly units get +1/+0. Development: Pay 2 Military: Create a 1/1 Conscript token. (once each turn) | Retains a button only if the designer wants one; still a template-y "pay → token" so not recommended for default 10 |
| Military | Field Discipline (alt) | Friendly units get +0/+1. Whenever a friendly unit blocks, it gets +1/+0 until end of turn. | Wider block reward (every blocker) without once/turn cap; stronger, more board math, more stall risk |
| Industry | Artificer Guilds (alt, simpler) | The first time you put one or more +1/+1 counters on a friendly unit each turn, put an additional +1/+1 counter on that unit. | Drops the exert trigger; lower power/self-chain risk if playtest shows snowball |
| Industry | Output Quota (alt) | Friendly units get +1/+0. The first time you create two or more token Units each turn, create an additional 1/1 Citizen token. | Requires token burst (Assemble 2/Rolling Line/Muster 2), less automatic; uses `event_field.amount` condition |
| Commerce | Compound Ledger (alt, simpler) | Whenever a friendly unit attacks a player who has 2 or more Debt, it gets +1/+1 until end of turn. | Single trigger; avoids FFA token-generating payment trigger if it scales too well |
| Commerce | Creditors' Docket (alt, optional activated example) | Friendly units get +0/+1. The first time you give another player Debt each turn, friendly units get +1/+0 until end of turn. Development: Pay 2 Commerce: Destroy target opposing unit whose controller has 3 or more Debt. (once each turn) | Shows a *meaningful* activated ability (Foreclosure) rather than routine value; only if Foreclosure text count (currently 2 cards per D-12) is adjusted |
| Underworld | Street Network (alt, demonstrable sink kept) | The first time you gain Leverage each turn, gain 1 additional Leverage. Development: Spend 2 Leverage: Create a 1/1 Citizen token. (once each turn) | Preserves an optional Leverage sink/agency but returns to the routine button pattern; not default |
| Underworld | The Long Ledger (alt) | Friendly units get +0/+1. Whenever you spend Leverage, target opponent loses 1 life. (once each turn) | Same as default; "spend Leverage" wording could be authored as trigger text |

If the designer wants at least one Doctrine in alpha to exercise the optional activated-ability path, the recommended minimal choice is **Creditors' Docket** with the conditional Foreclosure ability (and adjust the Foreclosure card count), or keep one Underworld Leverage sink on Street Network. Otherwise ship all 10 passive-only; the engine/schema/lint still support optional activated Doctrines for future content.

---

## 4. Engine, Tooling, and UI Implications

### 4.1 What currently fails if we add passive-only or triggered Doctrines

1. **Passive-only (static-only) Doctrine** works for the static aura, but:
   - `ContentRuntime.doctrine_def_to_runtime` produces `effects: []`, `cost: {}`, `timing: "development"` (falls back);
   - `LegalActions._append_doctrine_actions` still offers `activate_doctrine` (enumerating the empty cost) and `CardPlayActions.validate_activate_doctrine` accepts it, marking the shared allowance and emitting `doctrine_activated` for no effect;
   - UI shows READY/USED and "drag to activate" even though there is no ability; AI may see activation and score it.
2. **Triggered Doctrine abilities** are completely non-functional today:
   - `doctrine_def_to_runtime` drops every `triggered` ability;
   - `TriggerSystem` never scans `player.doctrine`;
   - `ScenarioProbe._probe_doctrine` returns `UNSUPPORTED_DOCTRINE_ABILITY_KIND` (fails `scenario_probe_test`);
   - `EventContext.emit` for `unit_destroyed`/`permanent_destroyed`/`*_sacrificed`/`card_entered_graveyard` passes only pre-collected `trigger_entries` (no `trigger_seats`), so a scan keyed only on `trigger_seats` would still miss those events.
3. **Once-per-turn Doctrine triggers** need persistent usage state. Card triggered abilities use legacy `source.abilities_used` written to the card instance; a Doctrine has no card instance. Using `state.limits` (existing ledger, omitted when empty) with a synthetic source id is the clean fit, but it must be marked **at trigger collection (queue) time** for once-per-turn (like legacy triggered behavior in `TriggerSystem` lines 173–180), otherwise self-triggering effects (`token_created` creating a token, `counter_added` adding a counter, `counter_removed`/gain leverage) can re-trigger or double-trigger during resolution.
4. **Setup persistent effects vs triggered**: `Checkpoint.apply_persistent_doctrine_effects` only handles one-time `gain_resource_capacity`, `gain_life`, `draw_cards`, `gain_shield`, `create_token`; it must not treat triggered/activated abilities as setup effects. Static `modify_stats` auras are handled separately by `DerivedState` layer 4, which currently supports only `friendly_unit`/`friendly_leader` scope with `while_source_on_battlefield`.
5. **Scenario probe, UI previews, tests, docs** assume old shape (see §1.3).

### 4.2 Feasibility of each proposed ability (closed vocabulary)

All 10 proposals use only existing launch vocabulary: ops `modify_stats`, `create_token`, `add_counter`, `lose_life`; events `counter_added`, `debt_added`, `unit_blocks`, `token_created`, `unit_committed`, `unit_attacks`, `debt_paid`, `unit_destroyed`, `counter_removed`; expression operators `all`, `eq`, `neq`, `gte`, `event_field`, `ref`; selectors with relations `friendly`, `self`, `event_subject`, `opposing`; existing tokens/counters/statuses. **No new op, event, condition, counter, status, token, keyword, zone, cost type, or decision kind is required.**

| Doctrine / ability | Closed mapping | Engine status | Notes / minor additions |
| --- | --- | --- | --- |
| Civic Ledger — static | `modify_stats` friendly units +0/+1 while_source | Works today (DerivedState layer 4) | Existing pattern |
| Civic Ledger — Ward→Citizen | `counter_added` (player ward, subject self) → `create_token` citizen | Needs Doctrine trigger framework | `emit_counter_player` emits `counter_added` with `counter_id` in context; condition `event_field.counter_id` + `event_field.subject` |
| Schedule of Fines — static | `modify_stats` friendly units +1/+0 | Works today | Existing pattern |
| Schedule of Fines — Debt→life | `debt_added` (actor self, subject other) → `lose_life` target `event_subject` player | Needs Doctrine trigger framework | `debt_added` has `trigger_seats` all alive; condition uses `event_field.actor_seat`, `event_field.subject`; team-safe wording "another player" |
| Field Discipline — static | `modify_stats` friendly units +0/+1 | Works today | Existing pattern |
| Field Discipline — block→+1/+1 | `unit_blocks` (actor self) → `modify_stats` selector `event_subject` +1/+1 EOT | Needs Doctrine trigger framework | Resolves in pre-damage block window; `unit_blocks` payload subject = blocker, actor_seat = defender; `event_subject` selector resolves instance id |
| Officer Cadre — static | `modify_stats` friendly units +1/+0 | Works today | Existing pattern |
| Officer Cadre — Command→Conscript | `counter_added` (player command, subject self) → `create_token` conscript | Needs Doctrine trigger framework | Command gain uses `add_counter` player `command` → `counter_added` with `counter_id=command`; token is `conscript_token` |
| Output Quota — static | `modify_stats` friendly units +1/+0 | Works today | Existing pattern |
| Output Quota — token→Citizen | `token_created` (actor self) → `create_token` citizen | Needs Doctrine trigger framework + queue-time limit mark | Self-trigger recursion is safe only with legacy-style once-per-turn mark at collection (or equivalent guard) |
| Artificer Guilds — exert→counter | `unit_committed` (reason exert, controller self) → `add_counter` +1/+1 selector `event_subject` | Needs Doctrine trigger framework | Event payload has `reason` in context and `controller`/`actor_seat`; selector `event_subject` resolves subject unit |
| Artificer Guilds — counter→extra counter | `counter_added` (counter_id "+1/+1", controller self) → `add_counter` +1/+1 selector `event_subject` | Needs Doctrine trigger framework | Existing Crane Overseer proves `unit_committed` + reason filter works on cards; nested counter event must be handled (queue-time limit mark); `event_field.controller` needed to restrict friendly units |
| Creditors' Docket — static | `modify_stats` friendly units +0/+1 | Works today | Existing pattern |
| Creditors' Docket — Debt→team burst | `debt_added` (actor self, subject other) → `modify_stats` all friendly units +1/+0 EOT | Needs Doctrine trigger framework | Existing `all: true` selector + EOT modifier pattern used by card Directives (`Rolling Line`) |
| Compound Ledger — attack vs indebted | `unit_attacks` (actor self, `player.defending_player.debt >= 2`) → `modify_stats` selector `event_subject` +1/+1 EOT | Needs Doctrine trigger framework | `unit_attacks` trigger context has `defending_player`/`target_seat`/`defending_seat`; expression `ref player.defending_player.debt` resolves via `context_defending_seat`; no once/turn (per attacker) |
| Compound Ledger — Debt payment→Citizen | `debt_paid` (subject != self) → `create_token` citizen | Needs Doctrine trigger framework | `debt_paid` payload subject = payer seat; wording "another player" avoids team ambiguity; FFA watch |
| Street Network — gain Leverage+1 | `counter_added` (player leverage, subject self) → `add_counter` leverage selector self player | Needs Doctrine trigger framework + queue-time limit mark | Self-recursion guard; cap 6 overflow handled; `player.self` selector |
| Street Network — non-token death→Citizen | `unit_destroyed` (controller self, token false) → `create_token` citizen | Needs Doctrine trigger framework **including events with only `trigger_entries`** | `unit_destroyed` currently has no `trigger_seats`; global doctrine pass must run regardless; condition uses `event_field.controller` and `event_field.token` |
| The Long Ledger — static | `modify_stats` friendly units +0/+1 | Works today | Existing pattern |
| The Long Ledger — spend Leverage→life | `counter_removed` (player leverage, subject self) → `lose_life` selector `target_opponent` | Needs Doctrine trigger framework | Spend counter uses `PlayerCounters.spend_counter` → `remove_counter` → `counter_removed` event; selector `target_opponent` prompts only with multiple opponents |

**Confirmations needed in implementation tests:** queue-time limit marking; `unit_destroyed` and `card_entered_graveyard` doctrine visibility; `event_field.token` boolean expression; `player.defending_player.debt` path in trigger condition; `event_subject` selector for player and card events; all-scope `modify_stats` in triggered abilities does not open target prompts.

### 4.3 Required changes (framework + content)

#### A. Engine (`src/core/`) — Implementation choice once direction is approved

1. **`content_runtime.gd::doctrine_def_to_runtime`**
   - Preserve the full mapped `abilities` array (static, triggered, activated).
   - Keep `persistent_effects` as the flattened **static** effects (for setup ops + aura layer compatibility with existing tests), but add:
     - `triggered_abilities`: mapped triggered abilities (or simply store all in `abilities` and have TriggerSystem scan them);
     - `has_activated_ability` / `activated_ability`: first activated ability only when present, otherwise `effects: []`, `cost: {}`, and no `cost_components`/`limits`;
     - do not derive a timing if no activated ability.
   - For legacy flattened definitions (`schema_version < 2`), behavior stays identical (legacy content unchanged until archive).
   - Optional: validate at most one activated ability per Doctrine in tools lint; if multiple ever supported in future, runtime needs an ability index/action payload (not required for alpha).
2. **`trigger_system.gd` + `event_context.gd` doctrine trigger collection**
   - Add a Doctrine trigger collection pass on every emitted triggerable event for all alive seats (independent of `trigger_seats`/`trigger_entries`, so `unit_destroyed`, `permanent_destroyed`, `*_sacrificed`, `card_entered_graveyard` are covered; avoids double-collecting card snapshot triggers while allowing enemy-deploy triggers if ever needed).
   - Represent the Doctrine as a virtual source: `source_kind: "doctrine"`, synthetic instance id `-2 - seat` (same convention as existing persistent aura source in `DerivedState`), pseudo source card dict `{instance_id, card_id: doctrine_id, kind: "doctrine", controller_seat: seat, factions: [faction], zone: "doctrine"}` stored in entry/context so `EffectExecutor`, `ExpressionEvaluator._source_card` (already accepts dict with `kind`), selector `self`/source paths, and event/ability logs work without adding it to `state.card_instances`.
   - Validate source in `_source_is_valid`/`_process_entry`/`resolve_entry`: valid while owner alive and not eliminated; no zone check; no card_instances lookup for the virtual source.
   - Conditions/event filters use existing ExpressionEvaluator; context should include event payload (`event`) plus trigger/legacy context and the virtual `source` dict.
   - Once-per-turn / limits: check and mark Doctrine triggered once-per-turn at queue time in `LimitsLedger` (or a doctrine ledger keyed by seat+doctrine+ability index) so recursive events (`token_created`, `counter_added`) cannot double-fire; explicit `limits.per_turn`/`per_game` supported via ledger using synthetic source id. No new serialized state needed if using `state.limits` (which is already omitted when empty; reset-mode golden hashes will change with content anyway).
   - Keep `once_per_turn` legacy shorthand semantics documented for Doctrine triggers as once per global turn (current engine convention).
3. **Activation guard (`card_play_actions.gd`, `legal_actions.gd`)**
   - Only offer/validate `activate_doctrine` when config has an activated ability (non-empty and flagged). For passive-only configs: `_append_doctrine_actions` returns early; `validate_activate_doctrine` returns `DOCTRINE_NOT_AVAILABLE`; no shared allowance consumption; no `doctrine_activated` event.
   - `extra_activation` still resets the allowance but is a no-op for passive-only Doctrines (correct).
4. **`checkpoint.gd` / `derived_state.gd`**
   - No change to setup handling if `persistent_effects` only contains static setup/aura effects; ensure a static `modify_stats` from a Doctrine does not trigger setup or get applied twice.
   - DerivedState layer 4 already handles `modify_stats` auras for `friendly_unit`/`friendly_leader` with selector restrictions; for a Doctrine with no static ability there is nothing to add.
   - Eliminated owners: `Elimination` clears player state; TriggerSystem must check `is_player_alive(seat)`; auras already skip deleted/eliminated players (`DerivedState` layer 4 checks `state.is_player_alive`).
5. **AI / PlayerView / telemetry (low-risk follow-ups)**
   - `HeuristicBot`: no `activate_doctrine` for passive-only (naturally falls out of legal actions); `doctrine.effects` remains activated only; optional add doctrine trigger awareness if simulation shows the bot under-values passive Doctrines (e.g., evaluate trigger potential); not blocking for human playtest, needed for meaningful balance sims.
   - `PlayerView`: keep own `doctrine.effects` projection as-is for compatibility; consider exposing `has_activated_ability` / ability kinds to views (public content anyway, but UI/network clients should not infer rules; exposing public definition metadata/flags via content or view is fine). No hidden info changes: Doctrine definitions are public content, triggered abilities use public events.
   - `BalanceMetrics` / telemetry: add doctrine-source attribution for triggered/passive payoffs (e.g., emit `ability_trigger_resolved` with `doctrine_id` or `source_kind: doctrine`, and/or `doctrine_triggered_<id>` counter) so playtest/sim reports can see whether passives fire and how often. Existing `doctrine_activated_<id>` only covers buttons.
6. **Scenario probe (`src/sim/scenario_probe.gd`)**
   - `_probe_doctrine`: for each Doctrine ability:
     - `static`: exercise/verify measurable impact (at minimum do not error; ideally deploy a unit and compare stats/aura before/after so it actually measures, unlike today's `measured_ab = true`);
     - `triggered`: exercise by firing the trigger event with synthetic context/virtual source (reuse `_prepare_trigger_probe_state`/`_trigger_probe_context` or a doctrine-specific probe that sets up required board/state such as a unit to block/attack, opponent with Debt, Leverage, etc.) and assert a measurable delta;
     - `activated`: only if present; same legal activate flow as today;
     - passive-only Doctrines pass with no `NO_LEGAL_ACTIVATE_DOCTRINE` / `UNSUPPORTED_DOCTRINE_ABILITY_KIND` errors.
   - Update `scenario_probe_test.gd` expectations and `balance_gate.py` scenario coverage checks if fields/counts change; ensure `dev_doctrines` 10/10 probed with `ok` and `measured`.

#### B. Tools / schema / content pipeline

1. **Schemas** (`data/schemas/source/doctrine.schema.json`, `data/schemas/schema-v2/doctrine.schema.json`, `common.schema.json` descriptions): no structural change needed (already allow any mix of abilities, min 1/max 6). Update descriptions to state the passive-first optional-activated contract; add fixtures for a valid passive-only/triggered Doctrine and an invalid multiple-activated? If lint enforces, fixture at lint/source level.
2. **`tools/content_lint.py`**: add stable checks (recommended):
   - `DOCTRINE_NEEDS_PASSIVE`: each Doctrine must have at least one `static` or `triggered` ability (Proposed contract; configurable if designer chooses Model C later);
   - `DOCTRINE_ACTIVATED_LIMIT`: at most one `activated` ability per Doctrine; if present must have `once_per_turn: true` or explicit `limits.per_turn`/`per_game`;
   - `DOCTRINE_ABILITY_KIND`: only static/triggered/activated (already schema-level);
   - `DOCTRINE_STATIC_SHAPE`: static Doctrine abilities must be `modify_stats` with `while_source_on_battlefield` on friendly units/leaders (matches engine support; catches unsupported static ops early);
   - Maybe `DOCTRINE_TRIGGER_LIMIT` warning/info for triggered abilities that create tokens/add counters without `once_per_turn` (soft at alpha, or lint warning code) to prevent accidental loops; keep errors only for real safety (at least `once_per_turn` or explicit limit on `token_created` self-triggering abilities? Could be too prescriptive; make it a warning/report field).
   - Existing `MAX_ABILITIES_PER_CARD = 2` already enforces 1–2 default; selectors max 3; rules-text cost/op alignment handles our authored text (ensure text uses "loses 1 life", "gains N Debt", etc.).
3. **`tools/content_compile.py`**: accepts all ability kinds for doctrines already. Verify `_build_rules_text` with authored text works for static+triggered (yes, hand-authored `rules_text` preserved; `render_ability_line` generic fallback would produce weak trigger phrasing/conditions so author text for all 10). No compiler semantic change needed beyond any new lint check. `data/generations/gen-01/compiled/dev/doctrines.json`, manifest/source hash, design-index, and `site/cards.html` regenerate.
4. **`tools/card_cost.py` / `validate_content.py` / `vocabulary_registry.py`**: pre-cutover they validate legacy `doctrines.json` (with `activated_ability`); leave legacy path intact. **At/after cutover**, live `doctrines.json` becomes schema-v2 `abilities` array; update `card_cost.py` (`check_content`, `apply_costs`) to iterate v2 `abilities` and skip/find activated only when present; update `validate_content.py` legacy-only paths similarly; vocabulary drift scanner should scan v2 compiled doctrines for abilities/ops/triggers (the v2 scanner already iterates `v2_doctrines` abilities, verify it's used for active reset content; avoid assuming `activated_ability`/`persistent_effect` on v2 files).
5. **`tools/build_site_cards.py`**: update the "Doctrines ... persistent effect plus a once-per-turn Development ability" blurb (line ~663) to "persistent strategic policy (passive abilities; optional activated ability)" and keep rendering ability kinds/rules text.
6. **`tools/card_cost.py` weighting of Doctrine passive abilities**: Doctrines have no printed cost, so passive abilities don't feed card mana; no costing change strictly needed. If future Doctrine power budgeting is desired, add an offline points report; not required for alpha.
7. **Source schema descriptions / `docs/CARD_SYSTEM.md` §5**: update doctrine semantics text to Model B.

#### C. UI presentation (`src/ui/`)

- **Determine passive-only from content:** `UiCardPresentation`/arena can inspect `doctrine_def.abilities` (any `kind == "activated"`); legacy defs without `abilities` fall back to non-empty `activated_ability`.
- **`UiCardPresentation.status_badges`:** for doctrine with an activated ability keep READY/USED; for passive-only show "PASSIVE" (or "ALWAYS ON") badge in muted/teal, never READY or USED.
- **`arena_view._update_doctrine_section`:** hint text "passive" for passive-only (instead of "drag to activate"/"ready"); no drag payload (already driven by `_playable_doctrines`, which will be empty because no legal action); keep clickable info modal; `badge_context` gets `passive: true`/`has_activated: false`.
- **`setup_view.doctrine_preview` and `board_view._doctrine_detail`:** read schema-v2 `abilities` (list static/triggered/activated names/lines) in addition to legacy `persistent_effect`/`activated_ability`; `rules_text` is already complete for new defs, but stripping raw debug and showing readable "Passive:" / "Triggered:" / "Activate:" labels keeps parity. Update `board_view.ability_text` if trigger labels missing (`counter_added`, `token_created`, `unit_committed`, `debt_added`, `debt_paid`, `counter_removed`, `unit_destroyed` friendly trigger names) for detail view readability.
- **`board_view` resource summary flag `doctrine used`**: only appears when `doctrine_activated` true (never for passive-only; fine).
- **`action_context` / `boot`**: no activate action for passive Doctrines (driven by legal actions); clicking Doctrine opens info modal (existing fallback when actions empty); ensure no "doctrine actions" empty menu.
- **Tests:** update card presentation/board view/arena helper tests for PASSIVE badge/hint and v2 preview; new tests for passive-only and active Doctrine rendering.

#### D. Tests and docs

- **New headless tests** (`tests/unit/core/doctrine_passive_test.gd` or extend `doctrine_aura_test.gd`/`gen1_doctrine_mechanics_test.gd`):
  - passive-only Doctrine: no `activate_doctrine` legal action, no allowance marked, no `DOCTRINE_ACTIVATED`/`doctrine_activated` event; static aura applies/recomputes/stops on owner elimination;
  - each new triggered ability fires exactly once per turn where capped (Ward→Citizen, Debt→life, block→+1/+1, Command→Conscript, token→Citizen, exert→counter, counter→extra counter, Debt→team burst, attack vs 2+ Debt→+1/+1 per attacker, Debt paid→Citizen, gain Leverage→extra Leverage, non-token destroyed→Citizen, spend Leverage→life loss);
  - non-firing conditions (wrong counter, wrong event, self vs other player, non-token guard, 2+ Debt threshold, no double events);
  - owner elimination stops triggers/auras; eliminated player doesn't trigger;
  - `unit_destroyed` Doctrine trigger coverage;
  - optional activated Doctrine (synthetic or alternative fixture) still works and consumes allowance; once-per-turn ledger;
  - UI tests for passive badge/hint/preview.
- **Update existing tests** that assert old activated Doctrines: `alpha_dev_probe_test.gd` (curated probes for Civic Ledger/Field Discipline/Output Quota/Compound Ledger/Street Network and any `_result` names), `alpha_dev_test.gd` (Field Discipline/Street Network spend_counter cost assertions), `alpha_mechanics_test.gd` (Long Ledger activation expectation), `slice_smoke_test.gd` (`doctrine_activated_field_discipline` assertion), `scenario_probe_test.gd` (now triggered/passive supported), UI tests that rely on legacy field formatting. Do not delete behavioral assertions; replace them with equivalent behavior checks for the new passives.
- **Docs sync after approval:** `DECISIONS.md` E-07/P-08 wording (Proposed until designer accepts), `GAME_RULES.md` §8 / reset delta §8, `docs/CARD_SYSTEM.md` §5/§9, `docs/design-reset/reset-alpha-pool.md` doctrine table/summary, `docs/design-reset/FACTION_VISION_OVERVIEW.md` if it mentions doctrine shape, `docs/design-reset/vocabulary-registry.md` only if registry version/status changes (no new vocabulary needed), generated site/manifest/source hashes.

---

## 5. Implementation Plan & Playtest Sequencing

### 5.1 Recommendation

**Do not hold up the in-flight cutover for Doctrine redesign.** Let the cutover finish with the existing 10 Doctrines as the baseline active set (the cutover worktree is separate and should not be touched by this spike). In parallel, on a new branch after cutover lands (or coordinated merge order if cutover is still open):

1. **Framework change first (must land now, before authoring further Doctrines):**
   - Model B contract + E-07 wording **Proposed** for designer approval; implementation can support all ability kinds concurrently.
   - Engine: doctrine triggered handler + virtual source + global event pass + queue-time limits; `doctrine_def_to_runtime` full ability preservation; activation guard for passive-only.
   - Tools: lint checks (`DOCTRINE_NEEDS_PASSIVE`, `DOCTRINE_ACTIVATED_LIMIT`, `DOCTRINE_STATIC_SHAPE`), probe support, UI passive state, schema descriptions; cutover tool updates (`card_cost.py`/`validate_content.py` v2 ability arrays) as needed on the cutover branch/integration.
   - Docs: E-07/P-08/GAME_RULES §8 updated only after designer approves the wording (mark Proposed in PR; if designer wants to play first, implement flexibility as an implementation choice under existing schema without changing E-07 text until sign-off, but do not let `alpha_content_test` legacy assertions block reset content).
   - Tests: new doctrine passive/triggered tests + update old doctrine tests.
   - **Effort estimate:** ~1.5–2.5 focused dev-days (engine ~0.75–1.25, tools/UI ~0.5, tests ~0.5; docs ~0.25). This is the only non-trivial engineering work; everything is within existing closed vocabulary.
2. **Content redesign second (fast follow-up):**
   - Update the 10 YAML files under `data/generations/gen-01/source/doctrines/` to the recommended passive set (or designer-chosen alternatives); keep ids and `experimental` status until designer batch sign-off; regenerate compiled dev bundle/manifest/site (`python tools/content_compile.py compile`, `python tools/content_compile.py --check`, lint, site build) and update curated tests/pool docs.
   - **Effort estimate:** ~0.5–1 day (10 small YAML files + regenerated artifacts + test/probe updates + doc table).
3. **Playtest sequence recommendation:**
   - If cutover is landing imminently: run cutover, then immediately run the framework PR (1–2 days) and content PR (same week). Use the first dedicated Doctrine playtest with the new passive set; if a playtest session happens during framework work, run it with the current Doctrines as an explicit baseline (and label it as such) — the feedback will be about buttons vs passives and can validate the direction before content changes.
   - If the designer wants to play *today* and not wait for framework: a minimal interim cut (passive-only static auras + activation guard/UI passive state only) is possible in hours for static-only Doctrines, but it would only explore a fraction of the passive space (no triggered passives) and would not exercise the recommended redesign. Since the engine trigger support is the real unlock and is ~1–2 days, do it once and do it properly rather than two partial changes.
4. **How playtesting informs cards/factions while the framework is locked:**
   - Lock the **framework** now (Model B contract: any Doctrine = 1–2 abilities, ≥1 passive, optional bounded activated; runtime/schema/lint/UI support all kinds). This removes the structural rigidity regardless of how the 10 designs evolve.
   - Treat the **specific 10 designs** as replaceable content experiments; playtest can swap or tune them without another framework change.
   - Instrument Doctrine impact: per-Doctrine win rate, trigger count/frequency (new passive telemetry), activation count (existing), and playtest questions:
     - Did the Doctrine's passive fire most turns, or was it invisible/rare?
     - Did it create a decision (e.g., attack now to turn on Debt, block to trigger, hold Leverage for a sink) or just happen?
     - Did it overlap or feel redundant with the Leader? Did one Leader+Doctrine pairing dominate?
     - Did any Doctrine create board stalls/snowballing (Industry counters/tokens, Government Ward/Citizens, Underworld tokens)?
     - Would you miss having a button? Would you want an activated ability on any specific Doctrine, and what decision would it add?
   - Use those answers to choose whether to keep all 10 passive, add 1–2 optional activated abilities (e.g., Creditors' Docket Foreclosure or Street Network Leverage sink), or tune numbers; do not reopen the framework unless passive-first itself fails playtest.

### 5.2 Branch/ownership notes (for the follow-up implementer)

- New branch work only; never push to `main`. If cutover is still open, do not edit the cutover worktree; either wait for its merge or branch from updated `main` afterwards. Hot files to coordinate with cutover: `data/generations/gen-01/source/doctrines/*.yaml`, `data/generations/gen-01/compiled/**`, `tools/card_cost.py`, `tools/validate_content.py`, `tools/vocabulary_registry.py`, `docs/CARD_SYSTEM.md`, `GAME_RULES.md` / reset delta, `docs/design-reset/reset-alpha-pool.md`, site/manifest outputs, and tests listed in §4.3D.
- Run full local gate before completion: `python tools/ci.py` (content validate + fixtures, content compile `--check`, lint, legacy v2 compiler, manifest, card_cost, site, gdformat, gdlint, Godot headless tests, smoke), plus scenario probe and relevant balance smoke. Report pass/fail counts and commands per `AGENTS.md`.

---

## 6. Open Designer Decisions / Questions

| # | Question | Recommendation |
| --- | --- | --- |
| D1 | Approve **Model B** (passive-first, optional bounded activated ability) and the revised **E-07** wording (Proposed in §2.4)? Or prefer stricter Model A (no activated abilities at all)? | Approve Model B + revised E-07; implement flexibility now, start alpha with 0 activated Doctrines. |
| D2 | Confirm the default Doctrine contract: 1–2 abilities, ≥1 passive, activated optional/at most one/bounded, broad support, no duplicate Leader role? | Adopt as listed in §2.3; enforce via lint (new stable codes). |
| D3 | Approve the recommended 10 passive redesigns (or select alternatives from §3.4)? Any names/themes to rename or keep? | Approve the 10 as Proposed; keep existing ids and names for minimal churn; names can change at content freeze. |
| D4 | Should alpha include at least one optional activated Doctrine to test agency/agency-loss (e.g., Creditors' Docket with Foreclosure, Street Network with Leverage sink), or all 10 passive? | Ship all 10 passive for the cleanest test of the designer's instinct; revisit after first playtest. |
| D5 | Playtest sequencing: proceed with framework + redesign in parallel with cutover (new extraction branch), or pause for cutover review? | Finish cutover first (untouched), then land framework PR immediately followed by content PR; use current set only as a labelled pre-redesign baseline if a playtest happens in the gap. |
| D6 | Wording/team behavior for triggers that would otherwise include teammates (Schedule of Fines, Creditors' Docket use "another player"; Compound Ledger "another player pays Debt"): acceptable, or add a team-aware "opponent" expression predicate? | Accept "another player" wording now (team-safe, no new expression op); consider an opponent predicate later only if content needs it. |
| D7 | Power band: should Doctrines be roughly comparable to current alpha Doctrines (free triggers instead of paid activations), or stronger/weaker relative to Leaders? | Keep comparable; watch free-value escalation after removing costs. |
| D8 | FFA scaling of once-per-global-turn reactive triggers such as Compound Ledger's "another player pays Debt" (can trigger once each player's turn). Accept or narrow? | Accept for alpha with FFA telemetry; if noisy, drop the payment trigger or restrict to opponents via future predicate. |
| D9 | Military Command sink budget: removing both Military Doctrine sinks leaves 4 sinks total (Signal Relay, Siege Bombard, optional Fire Mission, Harrow), 3 non-Leader/Doctrine — still meets D-04 minimum but with zero margin. Accept or add a non-Doctrine Command sink? | Accept for now and monitor; add a Command sink to a Military card only if Fire Mission's optional sink is removed/changed or D-04 margin is needed. |
| D10 | Doctrines' exact power numbers/tuning (e.g., Schedule of Fines 1 life, Compound Ledger 2+ Debt / +1/+1, Artificer Guilds double trigger) | Keep as Proposed; tune from playtest/balance data after framework + content land. |

---

## 7. Quick Summary for the Designer

- **Current state:** all 10 alpha Doctrines are rigid "aura + pay once/turn button" (8 static+activated, 2 activated-only); 8/10 share +0/+1 or +1/+0 auras; 10/10 have one activated Development ability; zero triggered/passive-only Doctrines; runtime/schema-v2 already allow other kinds, but engine/runtime/probes/UI/docs still assume the old shape and silently drop triggered Doctrine abilities.
- **Recommendation:** Model B (passive-first; activated optional and bounded, not mandatory) with revised E-07 wording **Proposed**; recommend all 10 alpha Doctrines become passive-only (static and/or triggered) with 1–2 abilities, broad across each faction's cards/Leaders, zero new vocabulary.
- **10 proposed Doctrines:** Civic Ledger (Ward→Citizen), Schedule of Fines (Debt→life loss), Field Discipline (first block +1/+1), Officer Cadre (first Command→Conscript), Output Quota (first token→extra Citizen), Artificer Guilds (first Exert→counter; first counter→extra counter), Creditors' Docket (Debt→team burst), Compound Ledger (attackers vs 2+ Debt +1/+1; other player pays Debt→Citizen), Street Network (first Leverage gain +1; first non-token death→Citizen), The Long Ledger (first Leverage spend→target opponent loses 1 life). All keep the existing Doctrine ids.
- **Engine/tooling changes:** doctrine triggered ability support (virtual source, global event collection incl. `unit_destroyed`, queue-time limits), full ability preservation in `doctrine_def_to_runtime`, passive-only activation guards, scenario probe/UI passive state, lint contract checks, docs/tests; no new ops/events/costs/selectors required. ~1.5–2.5 days framework, ~0.5–1 day content.
- **Sequencing:** let cutover finish with existing Doctrines (don't touch its worktree); in parallel/next, land flexible framework + redesigned 10 as a fast follow-up; first playtest can be the new set (or baseline with old set if a session happens earlier); lock the framework now so future Doctrine designs are never forced back into passive+activated.
- **Key open decisions:** E-07 approval (Model B), approve the 10 designs/alternatives, all-passive vs one optional activated, sequencing, team wording ("another player"), FFA scaling watch, Military Command sink margin.

*End of report.*
