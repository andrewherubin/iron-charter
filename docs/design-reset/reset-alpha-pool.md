# Reset Alpha Pool — 65 Cards, 10 Leaders, 10 Doctrines

**Status:** **Live Gen-1 reset alpha content** (cutover 2026-12-28, RESET-50; Debt v2 cap 2 / clears at Start S7 and 2+ Debt thresholds revised 2026-12-28; **card-pool/structural balance pass 2026-12-28**). Authored as YAML source under `data/generations/gen-01/source/` and compiled to schema-v2 runtime (`data/generations/gen-01/` and `compiled/runtime/`), dev bundle (`compiled/dev/`), and live decks (`data/decks/`). All source entries and all ten preset decks are `status: accepted`; generation/set status is `active`; manifest `rules_version` is `0.2-reset`. Legacy 56-card content remains untouched in `archive/gen-01-iteration-1/` and is not live. This document is a pool reference, not a balance certification; balance confirmation remains RESET-46/47/51 and initial screen observations live in [`reset-alpha-initial-screen.md`](reset-alpha-initial-screen.md).

**Classification:** Pool shape follows accepted `DECISIONS.md` §4 **D-01..D-16** (13 ownerless keywords, 4 public player counters, 2 token profiles, ≥8 Unit + ≥4 non-Unit designs/faction, 2 Leaders + 2 Doctrines/faction, alpha 65-70 cards; Edicts deferred by **D-11**). Leader/Doctrine structure and rules text follow the **accepted 2026-12-28 baseline** in [`faction-identities-and-leaders-doctrines.md`](faction-identities-and-leaders-doctrines.md). Individual card numbers, costs, and the 2026-12-28 card-pool pass are **coding-agent authored tuning values** under delegated design authority; they are **not Established and not balance-certified** (final number tuning remains a follow-up pass).

---

## 1. Pool summary

| Dimension | Count / shape |
| --- | --- |
| Cards (non-Leader/Doctrine) | **65** = 13 per faction |
| Leaders | **10** = 2 per faction |
| Doctrines | **10** = 2 per faction |
| Unit designs | **45** = 9 per faction (all 65% of pool; ≥60% floor) |
| Non-Unit designs | **20** = 4 per faction across ≥2 non-Unit types |
| Non-Unit type split | Infrastructure 9, Directive 9, Operation 2 |
| Tier split (cards) | `tier_1` 30 (46.2%), `tier_2` 20 (30.8%), `tier_3` 15 (23.1%) — within ±0.1 tolerance of 50/30/20 |
| Keywords | **13** launch templates, all ownerless, all printed on alpha Units |
| Cross-exemplar keywords | **7** distinct keywords off their flagship faction (8 card occurrences) |
| Tokens | **2** (`citizen_token`, `conscript_token`) |
| Public counters | `debt`, `ward`, `command`, `leverage` (+ card counter `+1/+1`, status `pinned`) |
| Two-keyword approved cards | 6 cards: Tax Assessor, Breach Column, Line Crew, Collection Agent, Principal Receiver, Grave Runner (≤2/faction) |
| Own-deck card-flow primitive users | **6 cards across all 5 factions**: `look_top_select` (Signal Relay, Assessment Auditor, Collection Notice), `search_deck` (Assembly Jig), `mill_cards` (Sootline Lookout, Dockside Bagman) |
| Compiled abilities | **116** compiled live abilities including keyword expansions; ScenarioProbe measures 116/116 |
| Live/compiled decks | **10** accepted presets (5 Solo Starter + 5 Standard) mirrored in `compiled/runtime/decks`, `compiled/dev/decks`, and `data/decks/` |
| Runtime accepted pool | **65 cards / 10 Leaders / 10 Doctrines / 13 keywords / 2 tokens** live (`active_by_kind`); live formats `standard` and `solo_starter` active |

Per-faction type/type-by-tier composition (all 13 cards/faction = 9 Units + 4 non-Units):

| Faction | Units t1/t2/t3 | Non-Units | Leader / Doctrine | Source note |
| --- | --- | --- | --- | --- |
| **Government** | 4 / 3 / 2 | 2 Infrastructure (t1, t3), 2 Directive (t1, t2) | Magistrate Aldous, Master of Works / Civic Ledger, Schedule of Fines | Law made real; Muster/Assess/Warrant; Ward/Debt/Exert/card selection text |
| **Military** | 4 / 3 / 2 | 1 Infrastructure (t1 Signal Relay), 2 Directive (t1 Fire Mission, t2 Conscription Drive), 1 Operation (t3 Killing Ground) | Marshal Vane, Intendant Harrow / Field Discipline, Officer Cadre | Organized force; Command/Vigil/Breakthrough/Mobilize + Conscripts; 4 Command sinks |
| **Industry** | 4 / 3 / 2 | 2 Infrastructure (t1 Treadle Mill, t2 Assembly Jig), 2 Directive (t1 Pressure Release, t3 Rolling Line) | Foreman Kessler, Director Maren Holt / Output Quota, Artificer Guilds | Production; Assemble/Refit, +1/+1 counters, Exert labor, Breakthrough cross, search_deck |
| **Commerce** | 4 / 3 / 2 | 2 Infrastructure (t1 Counting House, t2 Collection Office), 2 Directive (t1 Collection Notice, t3 Receivership Order) | Bailiff Sera Quill, Guildmaster Orla Vey / Compound Ledger, Vested Interests | Exchange/obligation; Collect/Buyout, Assess/Extort cross, Foreclosure/Arrears gates, look_top_select |
| **Underworld** | 4 / 3 / 2 | 2 Infrastructure (t1 Backroom Ledger, t3 Cipher Wire), 1 Operation (t1 Quiet Knock), 1 Directive (t2 Call in Favors) | Broker Vex, Dockboss Sable / Street Network, The Long Ledger | Favors/leverage; Extort/Fallback, Muster/Refit cross, Leverage sinks, self-mill |

(Military non-Unit line above: 1 Infrastructure t1 Signal Relay, 1 Operation t3 Killing Ground, 2 Directives t1 Fire Mission + t2 Conscription Drive.)

**Structural pass notes (2026-12-28):** Military was structurally buffed (bigger tier_1/tier_2 bodies, 1-Command Signal Relay and Fire Mission sinks, Standard Bearer attack anthem, Supply Sergeant Command-on-process, 4/5 Siege Bombard, 4/4 Rampart Captain, must_be_blocked Sapper, Killing Ground restored as a 4th Command sink). Government/Industry token and free-engine density was cut (Tax Assessor Muster 1 at 2/2, no Ward on Ward Constable, High Constable 1 Ward, High Tribunal +1/+0 offensive aura and 1 Ward, Treadle Mill costs 1 Industry + Exert, Assembly Jig is a 2-Industry search, Pressure Release no longer makes a Citizen, Rolling Line pump reduced to +1/+0). Commerce's Counting House was reworked for Debt v2 (debt_added counter trigger instead of a nearly-dead start-of-turn Debt check), Repossession Crew is 3/2, and Collection Notice uses private look_top_select. Underworld gets self-mill/Leverage entry bodies, 2/2 Grave Runner, a standalone Chopshop Fitter counter, and a stronger Call in Favors. No cards or ids were added or replaced; all 65 ids, types, tiers, keywords, tokens, counters, statuses, ops, and cost components are preserved.

---

## 2. Card index by faction

Format: `id` — Name (type, tier, MV; stats; keywords/mechanics; brief text). All costs are derived by `tools/card_cost.py` from `data/sim/card-cost-model.json`.

### Government — law made real

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `gov_u_tax_assessor` | Tax Assessor | Unit / t1 / 3 | 2/2 | **Muster 1, Assess 1** | Enters with 1 Citizen; attack adds 1 Debt. |
| `gov_u_pound_warden` | Pound Warden | Unit / t1 / 3 | 2/2 | **Warrant 1** | Attack may pin opposing unit with power ≤1. |
| `gov_u_street_works_crew` | Street Works Crew | Unit / t1 / 2 | 1/2 | **Mobilize 2** (cross) | Processing gives +2/+0 until end of turn. |
| `gov_u_census_clerk` | Census Clerk | Unit / t1 / 2 | 1/1 | **Muster 1** | Enters with 1 Citizen. |
| `gov_u_ledger_auditor` | Assessment Auditor | Unit / t2 / 3 | 2/3 | **Assess 1**; Exert | Attack adds 1 Debt; Exert to look at top 3, take up to 1 to hand, bottom the rest. |
| `gov_u_ward_constable` | Ward Constable | Unit / t2 / 3 | 2/3 | Reprisal text | When attacked: target opponent gains 1 Debt (no Ward). |
| `gov_u_circuit_reeve` | Circuit Reeve | Unit / t2 / 3 | 2/3 | **Warrant 2** | Attack may pin opposing unit with power ≤2. |
| `gov_u_grand_assessor` | Grand Assessor | Unit / t3 / 4 | 4/5 | **Assess 2** | Attack adds 2 Debt. |
| `gov_u_high_constable` | High Constable | Unit / t3 / 4 | 4/5 | 1 Ward ETB; Exert | Enters with 1 Ward; Exert to make target opponent gain 1 Debt. |
| `gov_i_assessment_bureau` | Assessment Bureau | Infrastructure / t1 / 1 | — | Activated | Pay 1 Government: target opponent gains 1 Debt (once/turn). |
| `gov_x_notice_of_assessment` | Notice of Assessment | Directive / t1 / 1 | — | One-shot | Target opponent gains 1 Debt; create a Citizen. |
| `gov_x_enforcement_order` | Enforcement Order | Directive / t2 / 2 | — | One-shot pin | Pin target opposing unit; create a Citizen. |
| `gov_i_high_tribunal` | High Tribunal | Infrastructure / t3 / 2 | — | Static + Reprisal | Friendly units get +1/+0; when attacked: target opponent gains 2 Debt, you gain 1 Ward. |
| `gov_l_magistrate_aldous` | Magistrate Aldous | Leader / — / 2 | 2/3 | Attack Debt + payment Ward | Attack adds 1 Debt; first time each turn another player pays Debt, you gain 1 Ward. |
| `gov_l_master_of_works` | Master of Works | Leader / — / 3 | 2/4 | Process + Exert pin | Processing creates a Citizen; Exert to pin unit power ≤2 (once each turn). |
| `gov_d_civic_ledger` | Civic Ledger | Doctrine | — | Passive: first attack vs you | First time each turn another player attacks you: gain 1 Ward and that player gains 1 Debt. |
| `gov_d_schedule_of_fines` | Schedule of Fines | Doctrine | — | Passive: Debt given | First time each turn you give another player Debt: that player loses 1 life. |

### Military — organized force

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `mil_u_checkpoint_guard` | Checkpoint Guard | Unit / t1 / 3 | 2/2 | **Vigil 1**; Exert | Blocked attacker −1 power; Exert: target friendly unit +2/+0 EOT. |
| `mil_u_ramshead_sapper` | Ramshead Sapper | Unit / t1 / 3 | 2/1 | **Breakthrough 1**; `must_be_blocked` | Blocked excess up to 1 to defender; defending player must block it if able. |
| `mil_u_standard_bearer` | Standard Bearer | Unit / t1 / 2 | 2/1 | **Command 1**; attack anthem | Gains 1 Command on entry; attacks pump other attacking friendly units +1/+0 EOT. |
| `mil_u_ration_runner` | Ration Runner | Unit / t1 / 2 | 2/1 | **Mobilize 2** | Processing gives +2/+0 EOT. |
| `mil_u_breach_column` | Breach Column | Unit / t2 / 4 | 3/3 | **Command 1, Breakthrough 1** | Command + capped breakthrough. |
| `mil_u_field_adjutant` | Field Adjutant | Unit / t2 / 3 | 2/3 | **Command 2** + Conscript | Gains 2 Command and creates a Conscript on entry. |
| `mil_u_supply_sergeant` | Supply Sergeant | Unit / t2 / 2 | 2/2 | **Mobilize 1**; process Command | Processing gives +1/+0 EOT and gains 1 Command. |
| `mil_u_rampart_captain` | Rampart Captain | Unit / t3 / 3 | 4/4 | **Vigil 2** + block Command | Blocked attacker −2; when blocking gain 1 Command. |
| `mil_u_siege_bombard` | Siege Bombard | Unit / t3 / 4 | 4/5 | **Breakthrough 1**; Command sink | Spend 2 Command: deal 2 damage to target opposing unit (once/turn). |
| `mil_i_signal_relay` | Signal Relay | Infrastructure / t1 / 1 | — | Command sink + look_top_select | Spend 1 Command: look at top 3, put up to 1 Unit into hand, rest bottom (once/turn; private). |
| `mil_x_fire_mission` | Fire Mission | Directive / t1 / 2 | — | Damage + optional Command | Deal 3 damage to target opposing unit; may spend 1 Command for friendly units +1/+1 EOT. |
| `mil_x_conscription_drive` | Conscription Drive | Directive / t2 / 2 | — | Conscripts + Command | Create two 1/1 Conscript tokens (`cannot_block`, `must_attack`); gain 1 Command. |
| `mil_o_killing_ground` | Killing Ground | Operation / t3 / 2 | — | Defensive trap + Command sink | When attacked: friendly units +2/+2 EOT; may spend 1 Command to deal 2 damage to target opposing unit. |
| `mil_l_marshal_vane` | Marshal Vane | Leader / — / 3 | 3/3 | Vigil + attack aura | Blocking gives attacker −1; while you attack with 2+ units, attacking friendly units get +1/+0. |
| `mil_l_intendant_harrow` | Intendant Harrow | Leader / — / 2 | 2/3 | Process Command + spend trigger | Processing gains 1 Command; first time each turn you spend Command, target friendly unit cannot be blocked this turn. |
| `mil_d_field_discipline` | Field Discipline | Doctrine | — | Passive: first block | First time each turn a friendly unit blocks: gain 1 Command and that unit gets +1/+1 until end of turn. |
| `mil_d_officer_cadre` | Officer Cadre | Doctrine | — | Passive: Command gain | First time each turn you gain Command: create a 1/1 Conscript token. |

### Industry — production

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `ind_u_line_crew` | Line Crew | Unit / t1 / 3 | 2/2 | **Assemble 1, Refit 1** | Start of turn Exert for Citizen; entry counter move. |
| `ind_u_shift_bell_crew` | Shift Bell Crew | Unit / t1 / 2 | 1/1 | **Assemble 1** | Start of turn Exert for Citizen. |
| `ind_u_rivet_fitters` | Rivet Fitters | Unit / t1 / 2 | 1/2 | **Refit 1** | Entry counter move. |
| `ind_u_boiler_tender` | Boiler Tender | Unit / t1 / 2 | 2/1 | Exert ping | Exert: deal 1 damage to target opposing unit. |
| `ind_u_charterworks_crew` | Charterworks Crew | Unit / t2 / 3 | 2/2 | **Assemble 2** | Start of turn Exert for two Citizens. |
| `ind_u_acquisition_broker` | Acquisition Broker | Unit / t2 / 3 | 2/3 | **Buyout 1** (cross) | Entry may sacrifice another friendly unit for a +1/+1 counter. |
| `ind_u_demolition_frame` | Demolition Frame | Unit / t2 / 4 | 4/3 | **Breakthrough 1** (cross) | Blocked excess up to 1 to defender. |
| `ind_u_cogwork_leviathan` | Cogwork Leviathan | Unit / t3 / 4 | 4/5 | **Refit 2** | Entry may move up to 2 +1/+1 counters. |
| `ind_u_crane_overseer` | Crane Overseer | Unit / t3 / 4 | 5/5 | Exert payoff | Once/turn when you Exert: +1/+1 counter on this unit. |
| `ind_i_treadle_mill` | Treadle Mill | Infrastructure / t1 / 1 | — | Paid Exert → counter | Pay 1 Industry and exert a friendly unit: +1/+1 counter on target friendly unit (once/turn). |
| `ind_i_assembly_jig` | Assembly Jig | Infrastructure / t2 / 1 | — | search_deck engine | Pay 2 Industry: search deck for up to 1 Unit, reveal it, put it into hand, shuffle (once/turn). |
| `ind_x_pressure_release` | Pressure Release | Directive / t1 / 2 | — | Damage + team pump | Deal 2 damage to target opposing unit; friendly units +1/+0 EOT. |
| `ind_x_rolling_line` | Rolling Line | Directive / t3 / 1 | — | Tokens + pump | Create two Citizens; friendly units +1/+0 EOT. |
| `ind_l_foreman_kessler` | Foreman Kessler | Leader / — / 3 | 2/4 | Counter aura + counter trigger | Friendly units with a +1/+1 counter get +0/+1; first time each turn you put a +1/+1 counter on a friendly unit, that unit gets +1/+0 until end of turn. |
| `ind_l_director_maren_holt` | Director Maren Holt | Leader / — / 3 | 3/3 | Process token + Exert token | Processing creates a Citizen; first time each turn you exert a friendly unit, create a 1/1 Citizen token. |
| `ind_d_output_quota` | Output Quota | Doctrine | — | Passive: first token creation | First time each turn you create one or more token Units: create an additional 1/1 Citizen token. |
| `ind_d_artificer_guilds` | Artificer Guilds | Doctrine | — | Passive: exert + counter chain | First time each turn you exert a friendly unit: put a +1/+1 counter on it. First time each turn you put +1/+1 counters on a friendly unit: put an additional +1/+1 counter on that unit. |

### Commerce — exchange and obligation

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `com_u_notice_server` | Notice Server | Unit / t1 / 2 | 1/2 | **Assess 1** (cross) | Attack adds 1 Debt. |
| `com_u_ledger_runner` | Ledger Runner | Unit / t1 / 2 | 2/1 | **Collect 1** | Attack bonus +1/+0 if defender has Debt. |
| `com_u_repossession_crew` | Repossession Crew | Unit / t1 / 3 | 3/2 | **Buyout 1** | Entry may sacrifice another friendly unit for a counter. |
| `com_u_bond_enforcer` | Bond Enforcer | Unit / t1 / 2 | 2/1 | **Extort 1** (cross) + Leverage payoff | Attack gains 1 Leverage; may spend 1 Leverage for +1/+0 EOT. |
| `com_u_collection_agent` | Collection Agent | Unit / t2 / 2 | 2/2 | **Collect 1, Buyout 1** | Attack bonus vs Debt; Buyout counter. |
| `com_u_consolidator` | Consolidator | Unit / t2 / 3 | 3/3 | **Buyout 2** | Entry may sacrifice another friendly unit for 2 counters. |
| `com_u_ledger_auditor` | Ledger Auditor | Unit / t2 / 3 | 2/3 | Debt payoff | Whenever you give an opponent Debt, +1/+1 counter on this unit. |
| `com_u_principal_receiver` | Principal Receiver | Unit / t3 / 4 | 4/5 | **Assess 2, Collect 2** | Attack adds 2 Debt; attack bonus +2/+0 if defender has Debt. |
| `com_u_arrears_adjudicator` | Arrears Adjudicator | Unit / t3 / 3 | 3/4 | Foreclosure/Arrears gate | Pay 2 Commerce: if each opponent has 2+ Debt, destroy target opposing unit (once/turn). |
| `com_i_counting_house` | Counting House | Infrastructure / t1 / 1 | — | Debt-given counter trigger | Whenever you give another player Debt, put a +1/+1 counter on target friendly unit (once/turn). |
| `com_i_collection_office` | Collection Office | Infrastructure / t2 / 1 | — | Activated Debt | Pay 1 Commerce: target opponent gains 1 Debt (once/turn). |
| `com_x_collection_notice` | Collection Notice | Directive / t1 / 1 | — | Debt + look_top_select | Target opponent gains 1 Debt; look at top 2, put up to 1 into hand, rest bottom (private). |
| `com_x_receivership_order` | Receivership Order | Directive / t3 / 2 | — | Foreclosure/Arrears gate | If each opponent has 2+ Debt, destroy target opposing unit; create a Citizen. |
| `com_l_sera_quill` | Bailiff Sera Quill | Leader / - / 2 | 2/3 | Attack Debt + payment reach | Attack adds 1 Debt; first time each turn another player pays Debt, that player loses 1 life. |
| `com_l_guildmaster_orla_vey` | Guildmaster Orla Vey | Leader / - / 2 | 2/4 | Sacrifice counter trigger | First time each turn you sacrifice a friendly unit, put a +1/+1 counter on target friendly unit. |
| `com_d_compound_ledger` | Compound Ledger | Doctrine | — | Passive: attack vs 2+ Debt | First time each turn a friendly unit attacks a player who has 2 or more Debt: that player gains 1 Debt and loses 1 life. |
| `com_d_vested_interests` | Vested Interests | Doctrine | — | Passive: sacrifice optional cost | First time each turn you sacrifice a friendly unit, you may pay 1 Commerce; if you do, create a 1/1 Citizen token. |

(Commerce has exactly 9 Units: Notice Server, Ledger Runner, Repossession Crew, Bond Enforcer, Collection Agent, Consolidator, Ledger Auditor, Principal Receiver, Arrears Adjudicator.)

### Underworld — favors and leverage

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `und_u_grave_runner` | Grave Runner | Unit / t1 / 3 | 2/2 | **Extort 1, Fallback 1** | Attack gains 1 Leverage; destroyed creates a Citizen. |
| `und_u_wharf_tallyman` | Wharf Tallyman | Unit / t1 / 2 | 2/1 | **Extort 1** | Attack gains 1 Leverage. |
| `und_u_lantern_row_recruiter` | Lantern Row Recruiter | Unit / t1 / 3 | 1/2 | **Muster 2** (cross) | Enters with two Citizens. |
| `und_u_sootline_lookout` | Sootline Lookout | Unit / t1 / 2 | 1/1 | **Fallback 1** + mill_cards | Enters: mill 2 own cards, gain 1 Leverage; destroyed creates a Citizen. |
| `und_u_dockside_bagman` | Dockside Bagman | Unit / t2 / 2 | 2/2 | Entry Leverage + mill_cards | Enters: mill 2 own cards, gain 2 Leverage. |
| `und_u_tallyhouse_enforcer` | Tallyhouse Enforcer | Unit / t2 / 3 | 2/3 | Leverage sink | Spend 3 Leverage: deal 3 damage to target opposing unit (once/turn). |
| `und_u_chopshop_fitter` | Chopshop Fitter | Unit / t2 / 3 | 2/3 | **Refit 2** (cross) + entry counter | Enters with a +1/+1 counter; may move up to 2 +1/+1 counters on entry. |
| `und_u_harbor_fixer` | Harbor Fixer | Unit / t3 / 4 | 4/5 | **Extort 2** | Attack gains 2 Leverage. |
| `und_u_cinder_row_reckoner` | Cinder Row Reckoner | Unit / t3 / 3 | 3/4 | **Fallback 2** + life loss | Enters: target opponent loses 2 life; destroyed creates two Citizens. |
| `und_i_backroom_ledger` | Backroom Ledger | Infrastructure / t1 / 1 | — | Leverage sink | Spend 2 Leverage: pin target opposing unit (once/turn). |
| `und_i_cipher_wire` | Cipher Wire | Infrastructure / t3 / 1 | — | Leverage-gated trigger + sink | Start of turn, if you have 3+ Leverage: create a Citizen; spend 3 Leverage: destroy target opposing Infrastructure (once/turn). |
| `und_o_quiet_knock` | Quiet Knock | Operation / t1 / 1 | — | Optional Leverage pin | When attacked: may spend 1 Leverage to pin target opposing unit. |
| `und_x_call_in_favors` | Call in Favors | Directive / t2 / 1 | — | Reach + optional Leverage | Target opponent loses 1 life; may spend 2 Leverage for 2 additional life loss. |
| `und_l_broker_vex` | Broker Vex | Leader / — / 2 | 2/3 | Attack Leverage + reach | Attack gains 1 Leverage; Development: Spend 2 Leverage: target opponent loses 2 life (once/turn). |
| `und_l_dockboss_sable` | Dockboss Sable | Leader / — / 3 | 2/4 | Token aura + token-death trigger | Friendly token units +1/+0; first time each turn a friendly token unit is destroyed, gain 1 Leverage. |
| `und_d_street_network` | Street Network | Doctrine | — | Passive: Leverage + attrition | First time each turn you gain Leverage: gain 1 additional Leverage. First time each turn a friendly non-token Unit is destroyed: create a 1/1 Citizen token. |
| `und_d_long_ledger` | The Long Ledger | Doctrine | — | Passive: spend Leverage reach | First time each turn you spend Leverage: each opponent loses 1 life. |

---

## 3. Keyword and cross-exemplar matrix

All 13 keywords are **ownerless** and appear as literal keyword references on Unit cards. The 7 cross-exemplar keywords satisfy the alpha ≥6 target; launch requires every keyword off-faction by launch planning (see `CANONICAL_LEXICON.md` §4 / `ROADMAP.md` §2.3).

| Keyword | Flagship faction | Carriers (id: N) | Off-faction cross-exemplar(s) |
| --- | --- | --- | --- |
| **Muster N** | Government | `gov_u_census_clerk` 1, `gov_u_tax_assessor` 1 | `und_u_lantern_row_recruiter` 2 (Underworld) |
| **Assess N** | Government | `gov_u_tax_assessor` 1, `gov_u_ledger_auditor` 1, `gov_u_grand_assessor` 2 | `com_u_notice_server` 1, `com_u_principal_receiver` 2 (Commerce) |
| **Warrant N** | Government | `gov_u_pound_warden` 1, `gov_u_circuit_reeve` 2 | — (alpha) |
| **Command N** | Military | `mil_u_standard_bearer` 1, `mil_u_breach_column` 1, `mil_u_field_adjutant` 2 | — (alpha; Command sinks are generic cards) |
| **Vigil N** | Military | `mil_u_checkpoint_guard` 1, `mil_u_rampart_captain` 2 | — (alpha) |
| **Breakthrough N** | Military | `mil_u_ramshead_sapper` 1, `mil_u_breach_column` 1, `mil_u_siege_bombard` 1 | `ind_u_demolition_frame` 1 (Industry) |
| **Mobilize N** | Military | `mil_u_ration_runner` 2, `mil_u_supply_sergeant` 1 | `gov_u_street_works_crew` 2 (Government) |
| **Assemble N** | Industry | `ind_u_shift_bell_crew` 1, `ind_u_line_crew` 1, `ind_u_charterworks_crew` 2 | — (alpha) |
| **Refit N** | Industry | `ind_u_rivet_fitters` 1, `ind_u_line_crew` 1, `ind_u_cogwork_leviathan` 2 | `und_u_chopshop_fitter` 2 (Underworld) |
| **Collect N** | Commerce | `com_u_ledger_runner` 1, `com_u_collection_agent` 1, `com_u_principal_receiver` 2 | — (alpha) |
| **Buyout N** | Commerce | `com_u_repossession_crew` 1, `com_u_collection_agent` 1, `com_u_consolidator` 2 | `ind_u_acquisition_broker` 1 (Industry) |
| **Extort N** | Underworld | `und_u_wharf_tallyman` 1, `und_u_grave_runner` 1, `und_u_harbor_fixer` 2 | `com_u_bond_enforcer` 1 (Commerce) |
| **Fallback N** | Underworld | `und_u_sootline_lookout` 1, `und_u_grave_runner` 1, `und_u_cinder_row_reckoner` 2 | — (alpha) |

Counter/currency sinks (D-04 requires ≥4 sinks each, ≥2 non-Leader/Doctrine):

- **Command sinks:** `mil_i_signal_relay` (Pay 1 Command), `mil_u_siege_bombard` (Pay 2 Command), `mil_x_fire_mission` (optional Pay 1 Command), `mil_o_killing_ground` (optional Pay 1 Command) — **4 total; all 4 non-Leader/Doctrine**. D-04 ≥4/≥2 restored by reworking Killing Ground into a Command sink rather than adding a card.
- **Leverage sinks:** `und_i_backroom_ledger`, `und_u_tallyhouse_enforcer`, `und_i_cipher_wire`, `und_x_call_in_favors` (optional), `und_o_quiet_knock` (optional), `und_l_broker_vex` (Development, once/turn) — **6 total; 5 non-Leader/Doctrine**. `com_u_bond_enforcer` also includes an optional own-Leverage spend payoff.
- **Debt/Foreclosure gates:** `com_u_arrears_adjudicator`, `com_x_receivership_order` (2+ Debt under Debt v2 cap 2 / one-shot S7 clear); Debt-conditioned triggers on `com_i_counting_house`, `com_u_ledger_auditor`, and all Collect cards.
- **Own-deck card-flow primitives (registry 0.15.0):** `look_top_select` — `mil_i_signal_relay` (top 3 Unit), `gov_u_ledger_auditor` (top 3 any), `com_x_collection_notice` (top 2 any); `search_deck` — `ind_i_assembly_jig` (Unit, public reveal + shuffle); `mill_cards` — `und_u_sootline_lookout` (2), `und_u_dockside_bagman` (2). All selectors are own-deck only.
- **Exert/reprisal/card-text templates:** Exert costs on `gov_u_ledger_auditor`, `gov_u_high_constable`, `gov_l_master_of_works`, `ind_i_treadle_mill`, `ind_u_boiler_tender`, `mil_u_checkpoint_guard`, plus Assemble keyword; Reprisal-style text on `gov_u_ward_constable`, `gov_i_high_tribunal`.

---

## 4. Deck presets (source: `data/generations/gen-01/source/decks/`)

All ten decks are explicit `status: accepted` YAML source, compiled into `data/generations/gen-01/compiled/runtime/decks/*.json`, `compiled/dev/decks/*.json`, and live `data/decks/*.json`. Each faction's starter and standard split its two Leaders and two Doctrines. All are validated by `DeckValidation` (`tests/unit/core/reset_alpha_decks_test.gd`, `tests/unit/core/live_reset_cutover_test.gd`, `tools/tests/test_reset45_alpha_decks.py`).

### Solo Starters (`solo_starter`; 40 cards, 8 copies each, `tier_1` only, 24U/8I/8X)

| Faction | Units ×8 (3 designs) | Infrastructure ×8 | Directive/Operation ×8 | Leader | Doctrine |
| --- | --- | --- | --- | --- | --- |
| Government | Tax Assessor, Pound Warden, Street Works Crew | Assessment Bureau | Notice of Assessment (Directive) | Magistrate Aldous | Civic Ledger |
| Military | Checkpoint Guard, Ramshead Sapper, Standard Bearer | Signal Relay | Fire Mission (Directive) | Intendant Harrow | Field Discipline |
| Industry | Line Crew, Boiler Tender, Shift Bell Crew | Treadle Mill | Pressure Release (Directive) | Foreman Kessler | Output Quota |
| Commerce | Notice Server, Ledger Runner, Repossession Crew | Counting House | Collection Notice (Directive) | Bailiff Sera Quill | Compound Ledger |
| Underworld | Grave Runner, Wharf Tallyman, Lantern Row Recruiter | Backroom Ledger | Quiet Knock (Operation) | Dockboss Sable | The Long Ledger |

Starter notes after the 2026-12-28 pass: Government's Tax Assessor is Muster 1 at 2/2 and Street Works Crew is Mobilize 2; Military's three starters are 2/2 Checkpoint Guard, must_be_blocked 2/1 Ramshead Sapper, and attack-anthem 2/1 Standard Bearer with 1-Command Signal Relay and 3-damage/1-Command Fire Mission; Industry's Treadle Mill now also costs 1 Industry and Pressure Release pumps the team instead of making a Citizen; Commerce's Repossession Crew is 3/2, Counting House triggers on Debt given, and Collection Notice looks at the top 2; Underworld's Grave Runner is 2/2.

### Standard Presets (`standard`; 40 cards, max 4 copies, 27 Units each, all 13 pool cards)

| Faction | Units (27) | Non-Units (13) | Tier totals (t1/t2/t3) | Leader | Doctrine |
| --- | --- | --- | --- | --- | --- |
| Government | Tax Assessor 4, Pound Warden 3, Census Clerk 3, Street Works Crew 3, Circuit Reeve 3, Ward Constable 2, Assessment Auditor 3, Grand Assessor 3, High Constable 3 | Assessment Bureau 4, Notice of Assessment 2, Enforcement Order 3, High Tribunal 4 | 19 / 11 / 10 | Master of Works | Schedule of Fines |
| Military | Checkpoint Guard 4, Ramshead Sapper 3, Standard Bearer 4, Ration Runner 3, Breach Column 2, Field Adjutant 3, Supply Sergeant 3, Rampart Captain 3, Siege Bombard 2 | Signal Relay 4, Fire Mission 3, Conscription Drive 4, Killing Ground 2 | 21 / 12 / 7 | Marshal Vane | Officer Cadre |
| Industry | Line Crew 4, Boiler Tender 3, Rivet Fitters 3, Shift Bell Crew 2, Charterworks Crew 3, Demolition Frame 3, Acquisition Broker 3, Cogwork Leviathan 3, Crane Overseer 3 | Treadle Mill 4, Pressure Release 3, Assembly Jig 3, Rolling Line 3 | 19 / 12 / 9 | Director Maren Holt | Artificer Guilds |
| Commerce | Notice Server 4, Ledger Runner 4, Repossession Crew 3, Bond Enforcer 3, Collection Agent 4, Consolidator 3, Ledger Auditor 2, Principal Receiver 2, Arrears Adjudicator 2 | Counting House 4, Collection Notice 3, Collection Office 3, Receivership Order 3 | 21 / 12 / 7 | Guildmaster Orla Vey | Vested Interests |
| Underworld | Grave Runner 4, Lantern Row Recruiter 4, Wharf Tallyman 3, Sootline Lookout 2, Dockside Bagman 4, Tallyhouse Enforcer 3, Chopshop Fitter 3, Harbor Fixer 2, Cinder Row Reckoner 2 | Backroom Ledger 4, Quiet Knock 3, Call in Favors 4, Cipher Wire 2 | 20 / 14 / 6 | Broker Vex | Street Network |

Standard preset notes: Military leans on 2/1/3-cost early formation units and a cheaper Command suite; Government's Standard reduces Ward Constable and High Tribunal's defensive ward while adding proactive High Tribunal +1/+0 pressure; Industry caps Engines with paid Treadle Mill, 2-Industry Assembly Jig search, no token on Pressure Release, and a tempered Rolling Line; Commerce runs Bond Enforcer's Leverage-to-power payoff and the Debt-v2-compatible Counting House.

---

## 5. Derived cost observations (cost model, not hand-tuned)

Printed costs and `mana_value` are generated by `tools/card_cost.py` (`data/sim/card-cost-model.json`). Cost-model calibration remains **RESET-46** and final number tuning **RESET-47**; these observations are inputs, not conclusions.

- Overall card mana-value distribution after the pass: MV1 13, MV2 22, MV3 21, MV4 9, MV5 0 (the former 5-MV `mil_u_siege_bombard` outlier moved to MV4 4/5).
- Mean MV by faction/tier (cards): Commerce 1.83 / 2.25 / 3.00; Government 2.00 / 2.75 / 3.33; Industry 2.00 / 2.75 / 3.00; Military 2.17 / 2.75 / 3.00; Underworld 2.00 / 2.25 / 2.67 (t1 / t2 / t3).
- Known cost-model artifacts remain: `mil_u_ramshead_sapper` (2/1 Breakthrough 1) lands at MV3 because the static Breakthrough keyword is priced heavily; `com_u_collection_agent` (2/2 with Collect 1 + Buyout 1) lands at MV2; `und_x_call_in_favors` is a tier_2 Directive at MV1; `und_i_cipher_wire` is a tier_3 Infrastructure at MV1; `com_x_receivership_order` is a tier_3 Directive at MV2; `mil_u_breach_column` lands at MV4; `ind_x_pressure_release` and `ind_x_rolling_line` are MV2/MV1 Directives because Directives carry a low cost multiplier. These are candidate RESET-46/47 calibration items, not further changes made here.
- Own-deck primitive users: `mil_i_signal_relay` MV1 (1-Command activation), `ind_i_assembly_jig` MV1 (2-Industry activation derived from `search_deck` take 1), `gov_u_ledger_auditor` MV3 (Exert activation), `com_x_collection_notice` MV1, `und_u_sootline_lookout` MV2, `und_u_dockside_bagman` MV2.
- Non-Unit engines: `com_i_collection_office`, `ind_i_treadle_mill`, `mil_i_signal_relay`, `und_i_backroom_ledger`, `gov_i_assessment_bureau`, `com_i_counting_house`, `ind_i_assembly_jig` are MV1 tier_1/tier_2 engines; `gov_x_notice_of_assessment` and `com_x_collection_notice` are MV1 tier_1 Directives.
- Leaders/Doctrines are unchanged from the 2026-12-28 accepted baseline. Compiled abilities rose 111 -> 116 overall because five cards gained plain abilities (Standard Bearer, Supply Sergeant, Sootline Lookout, Chopshop Fitter, and Bond Enforcer; Dockside Bagman's entry ability was reworked in place). Leaders: `gov_l_magistrate_aldous`, `mil_l_intendant_harrow`, `com_l_sera_quill`, `com_l_guildmaster_orla_vey`, `und_l_broker_vex` at MV2; `gov_l_master_of_works`, `mil_l_marshal_vane`, `ind_l_foreman_kessler`, `ind_l_director_maren_holt`, `und_l_dockboss_sable` at MV3.

---

## 6. Known concerns / follow-ups

- **Live but not balance-certified:** content cut over 2026-12-28 as `accepted`/`active` with schema-v2 manifest `rules_version: 0.2-reset`; the 2026-12-28 card-pool pass is a structural/baseline tuning pass, not a designer balance freeze/certification (RESET-47/51). All 65 cards, 10 Leaders, 10 Doctrines, 13 keywords, 2 tokens, and 10 decks are live.
- **Initial screen (RESET-47/51 follow-up):** small-sample initial smoke results, outliers, starter deck-out/stall observations, and heuristic-bot caveats are recorded in [`reset-alpha-initial-screen.md`](reset-alpha-initial-screen.md) (historical findings preserved). That report is triage input, not a certification. This pass targets its structural outliers (Military underperformance, Industry/Government token/engine strength, slow Commerce/Government shells, generic draw) without claiming the outliers are closed; final numeric tuning and a fresh balance screen remain follow-up.
- **Post-pass balance spike (2026-12-28):** baseline-vs-pass deterministic screen, dev-only starting-life-20 experiments, Debt-v2 timing observation, and heuristic-bot policy proposals are recorded in [`balance-spike-2026-12-28.md`](balance-spike-2026-12-28.md) (analysis only; not a balance certification and no live format/rule defaults changed).
- **Cost model:** artifacts listed in §5 remain open for RESET-46 calibration. The revised passive-only Doctrines (2026-12-28) have no activated abilities or activation costs; the three former `reviewed_ability_cost_overrides` were removed from `data/sim/card-cost-model.json`. Printed costs must be regenerated via `content_compile.py compile`, never hand-edited.
- **Bot/UI coverage of newer constructs:** optional `may` costs (`Fire Mission`, `Killing Ground`, `Quiet Knock`, `Call in Favors`, `Vested Interests`, `Bond Enforcer`, `Chopshop Fitter` Refit), Leverage-gated start triggers (`Cipher Wire`), Debt-conditioned/triggered abilities (`Counting House`, `Ledger Auditor`), Foreclosure/Arrears gates (`Arrears Adjudicator`, `Receivership Order`), token-only aura (`Dockboss Sable`), conditional/attack auras (`Marshal Vane`, `Standard Bearer`, `High Tribunal`), `debt_paid` triggers (`Magistrate Aldous`, `Bailiff Sera Quill`), `counter_added` aura/trigger (`Foreman Kessler`), `counter_removed` Command trigger (`Intendant Harrow`), `unit_committed` Exert trigger (`Director Maren Holt`), `unit_sacrificed` triggers (`Guildmaster Orla Vey`, `Vested Interests`), `unit_destroyed` token trigger (`Dockboss Sable`), `mill_cards`/`look_top_select`/`search_deck` and `hidden_zone_search`, and intrinsics `must_be_blocked`/`cannot_block`/`must_attack` are covered by `ScenarioProbe` 100% ability coverage (116/116) and focused tests (`tests/unit/core/alpha_card_pass_test.gd`, `leader_doctrine_baseline_test.gd`, `doctrine_passive_test.gd`, `alpha_mechanics_test.gd`, `deck_selection_primitives_test.gd`). The heuristic bot may underuse some optional lines; that is a bot-policy tuning item, not a rules gap.
- **Follow-up tuning candidates for the tuning agent:** play-pattern verification of Military curve (many 2-3 MV units) and 4/5 Siege Bombard; whether Government's High Tribunal debt-2 trigger is too swingy; whether Industry's 2-Industry search is worth its tempo; Commerce starter deck-out risk after Counting House counter shift; Underworld self-mill deck-out risk; Command/must_be_blocked cost-model boundary cases noted in §5.
- **Legacy archived:** legacy 56-card content remains untouched under `archive/gen-01-iteration-1/`; legacy fixtures/tests live under `tests/fixtures/archive/gen-01-iteration-1/` and `tests/archive/gen-01-iteration-1/` and are not loaded by live runtime/CI default paths.
