# Faction Identities, Leaders, and Doctrines — Accepted Reset Baseline

**Status:** **Accepted design baseline (designer-approved 2026-12-28)** for the live Gen-1 reset alpha Leaders and Doctrines. Recorded in `DECISIONS.md` §4 (accepted 2026-12-28 baseline entry). Individual card/Leader/Doctrine numbers, costs, and tuning remain coding-agent-owned under delegated design authority and are **not balance-certified** (RESET-46/47/51 follow-ups).

**Scope:** This document fixes the live Leader/Doctrine structure and exact Leader/Doctrine rules text in `data/generations/gen-01/source/leaders/*.yaml` and `doctrines/*.yaml`. It does not change the 65-card pool, keywords, counters, statuses, zones, DeckValidation, formats, or the combat/turn rules. **Debt v2** (cap/threshold-card direction) and **opening hand 6** were accepted *directions* owned by separate implementation branches; both have since merged (Debt cap 2/clear-at-S7, opening hand 6), and the 2026-12-28 card-pool/structural balance pass later reworked 32 existing cards and updated all 10 preset decks (live compiled abilities 116/116; Leaders/Doctrines here unchanged). See [`reset-alpha-pool.md`](reset-alpha-pool.md) and [`balance-spike-2026-12-28.md`](balance-spike-2026-12-28.md).

---

## 1. Shared faction core deck, sideboard-style Leader/Doctrine tweaks

- Each faction has **one shared core deck space** (the faction's 13-card pool and its mono/coalition deck-building space). A Leader and Doctrine are **sideboard-style tweaks** selected with the same base faction deck: swapping Leader or Doctrine must not require rewriting the faction's core deck to remain legal.
- **All 20 ordered coalitions must remain coherent.** Every primary/secondary ordering in `GAME_DESIGN.md` §6 and `GAME_RULES.md` §2 must have a viable shared game plan; no faction may be a trap partner and every ordered pairing keeps the primary faction's identity dominant.
- Leader and Doctrine are still separate pre-match choices, primary-faction only, outside the 40-card deck (`GAME_RULES.md` §2/§7/§8). The live preset decks split each faction's two Leaders and two Doctrines across Starter/Standard; any legal primary Leader/Doctrine combination remains valid with the same base card pool.

## 2. Soft faction speed grounding

Faction pacing is **soft grounding for design**, not a hard rule or a forced speed tier. The designer-approved ordering for baseline content is:

1. **Underworld** — fast tempo (cheap pressure, Extort/Leverage bursts, Fallback bodies).
2. **Military** — aggro-midrange (coordinated attacks, Vigil blocks, capped Breakthrough, Command banking).
3. **Commerce** — midrange/value (Debt pressure, Collect/Buyout, Foreclosure gates).
4. **Government** — slow control (Ward, Debt taxation, pin/administration, durable structures).
5. **Industry** — late engine (Assemble/Refit, +1/+1 investment, compounding production).

Soft grounding means faction identity is expressed through emphasis, costs, and synergies inside the shared rules; it does not add turn-order exceptions, alternate resources, or hard speed caps. Balance tuning may adjust individual numbers without redefining this identity ordering.

## 3. Leader and Doctrine rule defaults

- **Passive/triggered by default.** Leaders and Doctrines primarily use always-on static abilities and triggered abilities. This matches the passive-first Doctrine Model B contract (E-07/P-08) and the 2026-12-28 baseline.
- **Activated abilities are rare and tied to scarce resources or a real cost.** In the live baseline only two Leaders have an activated ability:
  - **Master of Works** — Development, once each turn: **Exert this unit** (commit cost; Leader must be ready and not summoning sick) to pin a target opposing unit with power 2 or less.
  - **Broker Vex** — Development, once each turn: **Spend 2 Leverage** (scarce banked currency, `spend_counter` cost) to make target opponent lose 2 life.
- **No other live Leader or Doctrine has an activated ability.** All 10 live Doctrines are passive-only; they offer no `activate_doctrine` action and consume no Doctrine activation allowance.
- **Closed launch vocabulary only.** The baseline adds no keywords, ops, statuses, counters, zones, decision kinds, or cost components. It uses existing triggered/static abilities, `add_counter`, `modify_stats`, `grant_capability`, `lose_life`, `create_token`, `add_status`, `spend_counter`, `commit`/Exert, and the existing `may` AST optional-cost node.

## 4. Live Leader baseline (10 Leaders, 2 per faction)

Stats and names/ids are unchanged. Printed costs are derived by `tools/card_cost.py` from the deterministic cost model (e.g., Vane is now 3 MV with 1 generic + 2 Military pips; Orla Vey is now 2 MV with 2 Commerce pips). All rules text below matches compiled `data/generations/gen-01/leaders.json` / `compiled/runtime/leaders.json`.

| Faction | Id | Leader | Stats | Cost (MV) | Abilities (rules text) |
| --- | --- | --- | --- | --- | --- |
| Government | `gov_l_magistrate_aldous` | Magistrate Aldous | 2/3 | 0 + 2 Gov (2) | Whenever this Leader attacks, the defending player gains 1 Debt. The first time each turn another player pays Debt, you gain 1 Ward. |
| Government | `gov_l_master_of_works` | Master of Works | 2/4 | 1 generic + 2 Gov (3) | Whenever you process a Unit card, create a 1/1 Citizen token. Development: Exert this unit: Pin target opposing unit with power 2 or less. (once each turn) — *retained unchanged* |
| Military | `mil_l_marshal_vane` | Marshal Vane | 3/3 | 1 generic + 2 Mil (3) | When this Leader blocks, the blocked attacker gets -1 power until end of turn. While you attack with two or more units, attacking friendly units get +1/+0. |
| Military | `mil_l_intendant_harrow` | Intendant Harrow | 2/3 | 0 + 2 Mil (2) | Whenever you process a Unit card, gain 1 Command. The first time each turn you spend Command, target friendly unit cannot be blocked until end of turn. |
| Industry | `ind_l_foreman_kessler` | Foreman Kessler | 2/4 | 1 generic + 2 Ind (3) | Friendly units with a +1/+1 counter get +0/+1. The first time each turn you put one or more +1/+1 counters on a friendly unit, that unit gets +1/+0 until end of turn. |
| Industry | `ind_l_director_maren_holt` | Director Maren Holt | 3/3 | 1 generic + 2 Ind (3) | Whenever you process a Unit card, create a 1/1 Citizen token. The first time each turn you exert a friendly unit, create a 1/1 Citizen token. |
| Commerce | `com_l_sera_quill` | Bailiff Sera Quill | 2/3 | 0 + 2 Com (2) | Whenever this Leader attacks, the defending player gains 1 Debt. The first time each turn another player pays Debt, that player loses 1 life. |
| Commerce | `com_l_guildmaster_orla_vey` | Guildmaster Orla Vey | 2/4 | 0 + 2 Com (2) | The first time each turn you sacrifice a friendly unit, put a +1/+1 counter on target friendly unit. |
| Underworld | `und_l_broker_vex` | Broker Vex | 2/3 | 0 + 2 Und (2) | Whenever this Leader attacks, gain 1 Leverage. Development: Spend 2 Leverage: Target opponent loses 2 life. (once each turn) |
| Underworld | `und_l_dockboss_sable` | Dockboss Sable | 2/4 | 1 generic + 2 Und (3) | Friendly token units get +1/+0. The first time each turn a friendly token unit is destroyed, gain 1 Leverage. |

### Leader trigger/edge decisions (Implementation choices within the accepted baseline)

- **Aldous / Sera `debt_paid` filter:** both trigger once per turn on the first `debt_paid` whose subject is not the owner's seat (`subject != player.self.seat`). Rules text says "another player", consistent with the existing Debt event team-safe pattern; in two-player/FFA that player is an opponent, and teammates are not treated as opponents by card text elsewhere. This baseline does not add a new team-aware expression predicate.
- **Vane static aura:** uses a static `modify_stats` effect with the shared `condition` count expression (`friendly battlefield units with is_attacking >= 2`) and selector filter `is_attacking`. `unit`-kind selector matching is unit-like and includes a deployed Leader, so an attacking Leader counts as an attacking unit and receives the aura. The engine recomputes derived state immediately when attackers are declared and again after combat clears so the attack-only aura turns on/off at the correct times.
- **Harrow Command spend:** triggers on `counter_removed` with `counter_id: command`, `reason: cost`, and `subject == owner seat`; grants target friendly unit `cannot_be_blocked` until end of turn via `grant_capability`. Spending Command for any other reason (not a cost) does not trigger.
- **Kessler counter static/trigger:** static aura filters friendly units with `has_counter` (`counter: "+1/+1", n: 1`). The source/schema-v2 selector-filter authoring schema accepts string parameter values (needed for counter ids such as `+1/+1`); no new filter id is added. The once-per-turn trigger fires on the first `counter_added` (`+1/+1`) event where owner is actor and controller and the event subject is a unit, then applies +1/+0 until end of turn to that unit.
- **Maren Holt / Orla Vey / Sable / Doctrine owner-only triggers:** owner-sourced events filter on the owner seat (`actor_seat` for `unit_committed`/`unit_sacrificed`, or `controller` for `unit_destroyed` as appropriate). Trigger limits are marked at trigger collection time so nested events cannot loop.
- **Vested Interests optional cost:** `may` AST with a resource-map cost (`1 Commerce`) and `create_token` in `then`. Paying resolves through the standard `pay_cost` decision; declining or being unable to pay produces no token and opens no prompt when unaffordable. "Friendly unit" includes any unit card/token; tokens can be sacrificed and count as units.

## 5. Live Doctrine baseline (10 Doctrines, 2 per faction)

Nine Doctrines are unchanged from the 2026-12-28 passive-first Doctrine v2 revision. **Creditors' Docket (`com_d_creditors_docket`) is removed** and replaced by **Vested Interests (`com_d_vested_interests`)**. All are triggered passive-only Doctrines (no activated ability).

| Faction | Id | Doctrine | Trigger / rules text |
| --- | --- | --- | --- |
| Government | `gov_d_civic_ledger` | Civic Ledger | First time each turn another player attacks you: gain 1 Ward and that player gains 1 Debt. *(unchanged)* |
| Government | `gov_d_schedule_of_fines` | Schedule of Fines | First time each turn you give another player Debt: that player loses 1 life. *(unchanged)* |
| Military | `mil_d_field_discipline` | Field Discipline | First time each turn a friendly unit blocks: gain 1 Command and that unit gets +1/+1 until end of turn. *(unchanged)* |
| Military | `mil_d_officer_cadre` | Officer Cadre | First time each turn you gain Command: create a 1/1 Conscript token. *(unchanged)* |
| Industry | `ind_d_output_quota` | Output Quota | First time each turn you create one or more token Units: create an additional 1/1 Citizen token. *(unchanged)* |
| Industry | `ind_d_artificer_guilds` | Artificer Guilds | First time each turn you exert a friendly unit: put a +1/+1 counter on it. First time each turn you put +1/+1 counters on a friendly unit: put an additional +1/+1 counter on that unit. *(unchanged)* |
| Commerce | `com_d_compound_ledger` | Compound Ledger | First time each turn a friendly unit attacks a player with 2 or more Debt: that player gains 1 Debt and loses 1 life. *(unchanged)* |
| Commerce | `com_d_vested_interests` | **Vested Interests** | **The first time each turn you sacrifice a friendly unit, you may pay 1 Commerce. If you do, create a 1/1 Citizen token.** *(new; replaces Creditors' Docket)* |
| Underworld | `und_d_street_network` | Street Network | First time each turn you gain Leverage: gain 1 additional Leverage. First time each turn a friendly non-token Unit is destroyed: create a 1/1 Citizen token. *(unchanged)* |
| Underworld | `und_d_long_ledger` | The Long Ledger | First time each turn you spend Leverage: each opponent loses 1 life. *(unchanged)* |

The live `commerce_standard` deck and all compiled/site/manifest/design-index references now point to `com_d_vested_interests` (Vested Interests); `com_d_creditors_docket` has no live source or compiled entry. `commerce_starter` remains Bailiff Sera Quill + Compound Ledger.

## 6. Directional items owned by separate implementation branches (not implemented here)

- **Debt v2 direction:** the designer accepted a direction toward Debt cap 2 and Debt-threshold cards in a separate branch. This branch does not change `DebtHook.CAP` (live rule remains cap 3), threshold card text, Debt rules events, or Debt tests other than the Leader/Doctrine content using existing `debt_paid` triggers.
- **Opening hand 6 direction:** the designer accepted a direction toward a 6-card starting hand in a separate implementation branch. This branch does not change `OPENING_HAND_SIZE` (engine remains 5), format files, setup draw tests, or deck-validity assumptions.
- Both directions are recorded as accepted direction in `DECISIONS.md` §4; live mechanics in this branch remain whatever the current `GAME_RULES.md` v0.2 says until those separate branches merge.

## 7. Implementation and traceability notes

- **Content:** updated all 10 `data/generations/gen-01/source/leaders/*.yaml`, removed `source/doctrines/com_d_creditors_docket.yaml`, added `source/doctrines/com_d_vested_interests.yaml`, updated `source/decks/commerce_standard.yaml` + `commerce_starter.yaml` metadata, and recompiled `compiled/runtime`, `compiled/dev`, `compiled/manifest.json`, `compiled/design-index.json`, live generation JSON, `data/decks/commerce_standard.json`, `manifest.json`, `site/cards.html`, and `data/visual/visual-manifest.json` content snapshot.
- **Schema/engine:** widened source/schema-v2 selector-filter `params` values to allow string ids alongside integers/placeholders (existing `has_counter` filter consumes `counter`), added attack-declaration and post-combat derived-state recomputation for `is_attacking` conditional static effects, and enriched generic ScenarioProbe event contexts so every compiled Leader/Doctrine ability probes end to end. No new vocabulary entries or registry version changes.
- **Tests:** added `tests/unit/core/leader_doctrine_baseline_test.gd` (focused deterministic coverage for all rewritten Leader abilities and triggers, including Vested Interests optional cost pay/decline/unaffordable/owner-only coverage in `doctrine_passive_test.gd`), updated curated probes in `alpha_dev_probe_test.gd`, `alpha_dev_test.gd`, `alpha_mechanics_test.gd`, `doctrine_passive_test.gd`, `color_pip_costs_test.gd`, `tools/tests/test_color_constraints.py`, `tools/tests/test_card_cost.py`, and `tools/tests/test_content_compile.py`.
- **Coverage:** at this baseline, compiled dev abilities became **111** (was 112; Orla Vey consolidated from two abilities to one; Doctrine count unchanged at 12 doctrine abilities total). ScenarioProbe covered 65/65 cards, 10/10 Leaders, 10/10 Doctrines, 111/111 abilities, and launch coverage reports no gaps. After the later 2026-12-28 card-pool/structural balance pass, live compiled abilities are **116/116** with 100% ScenarioProbe coverage.
- **Balance/cost notes:** Leader costs are derived automatically; Vane moved to MV3, Orla Vey to MV2, others unchanged. This is not a balance certification. **Command sink count:** after Intendant Harrow's conversion from an activated Command sink to a Command-spend trigger, the live Military pool has three Command sinks (`mil_i_signal_relay`, `mil_u_siege_bombard`, `mil_x_fire_mission` optional), all non-Leader; this is below the original D-04 ≥4 launch sink budget. Flagged for designer review/tuning (add a non-Leader Military Command sink or revise the D-04 budget) rather than silently adding new content in this baseline. Leverage still has ≥4 sinks (including Broker Vex's leader activation plus the existing non-Leader sinks).
