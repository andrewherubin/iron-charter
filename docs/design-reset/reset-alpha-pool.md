# Reset Alpha Pool — 65 Cards, 10 Leaders, 10 Doctrines

**Status:** **Live Gen-1 reset alpha content** (cutover 2026-12-28, RESET-50; Debt v2 cap 2 / clears at Start S7 and 2+ Debt thresholds revised 2026-12-28). Authored as YAML source under `data/generations/gen-01/source/` and compiled to schema-v2 runtime (`data/generations/gen-01/` and `compiled/runtime/`), dev bundle (`compiled/dev/`), and live decks (`data/decks/`). All source entries and all ten preset decks are `status: accepted`; generation/set status is `active`; manifest `rules_version` is `0.2-reset`. Legacy 56-card content remains untouched in `archive/gen-01-iteration-1/` and is not live. This document is a pool reference, not a balance certification; balance confirmation remains RESET-46/47/51 and initial screen observations live in [`reset-alpha-initial-screen.md`](reset-alpha-initial-screen.md).

**Classification:** Pool shape follows accepted `DECISIONS.md` §4 **D-01..D-16** (13 ownerless keywords, 4 public player counters, 2 token profiles, ≥8 Unit + ≥4 non-Unit designs/faction, 2 Leaders + 2 Doctrines/faction, alpha 65-70 cards; Edicts deferred by **D-11**). Leader/Doctrine structure and rules text follow the **accepted 2026-12-28 baseline** in [`faction-identities-and-leaders-doctrines.md`](faction-identities-and-leaders-doctrines.md). Individual card numbers and costs are **coding-agent authored tuning values** under delegated design authority; they are **not Established and not balance-certified**.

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
| Compiled abilities | **111** compiled live abilities including keyword expansions; ScenarioProbe measures 111/111 |
| Live/compiled decks | **10** accepted presets (5 Solo Starter + 5 Standard) mirrored in `compiled/runtime/decks`, `compiled/dev/decks`, and `data/decks/` |
| Runtime accepted pool | **65 cards / 10 Leaders / 10 Doctrines / 13 keywords / 2 tokens** live (`active_by_kind`); live formats `standard` and `solo_starter` active |

Per-faction type/type-by-tier composition (all 13 cards/faction = 9 Units + 4 non-Units):

| Faction | Units t1/t2/t3 | Non-Units | Leader / Doctrine | Source note |
| --- | --- | --- | --- | --- |
| **Government** | 4 / 3 / 2 | 2 Infrastructure (t1, t3), 2 Directive (t1, t2) | Magistrate Aldous, Master of Works / Civic Ledger, Schedule of Fines | Law made real; Muster/Assess/Warrant; Ward/Debt/Exert/Reprisal text |
| **Military** | 4 / 3 / 2 | 1 Infrastructure (t1 Signal Relay), 2 Directive (t1 Fire Mission, t2 Conscription Drive), 1 Operation (t3 Killing Ground) | Marshal Vane, Intendant Harrow / Field Discipline, Officer Cadre | Organized force; Command/Vigil/Breakthrough/Mobilize + Conscripts |
| **Industry** | 4 / 3 / 2 | 2 Infrastructure (t1 Treadle Mill, t2 Assembly Jig), 2 Directive (t1 Pressure Release, t3 Rolling Line) | Foreman Kessler, Director Maren Holt / Output Quota, Artificer Guilds | Production; Assemble/Refit, +1/+1 counters, Exert labor, Breakthrough cross |
| **Commerce** | 4 / 3 / 2 | 2 Infrastructure (t1 Counting House, t2 Collection Office), 2 Directive (t1 Collection Notice, t3 Receivership Order) | Bailiff Sera Quill, Guildmaster Orla Vey / Compound Ledger, Vested Interests | Exchange/obligation; Collect/Buyout, Assess cross, Foreclosure/Arrears gates |
| **Underworld** | 4 / 3 / 2 | 2 Infrastructure (t1 Backroom Ledger, t3 Cipher Wire), 1 Operation (t1 Quiet Knock), 1 Directive (t2 Call in Favors) | Broker Vex, Dockboss Sable / Street Network, The Long Ledger | Favors/leverage; Extort/Fallback, Muster/Refit cross, Leverage sinks |

(Military non-Unit line above: 1 Infrastructure t1 Signal Relay, 1 Operation t3 Killing Ground, 2 Directives t1 Fire Mission + t2 Conscription Drive.)

---

## 2. Card index by faction

Format: `id` — Name (type, tier, MV; stats; keywords/mechanics; brief text). All costs are derived by `tools/card_cost.py` from `data/sim/card-cost-model.json`.

### Government — law made real

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `gov_u_tax_assessor` | Tax Assessor | Unit / t1 / 3 | 1/2 | **Muster 2, Assess 1** | Enters with 2 Citizens; attack adds 1 Debt. |
| `gov_u_pound_warden` | Pound Warden | Unit / t1 / 3 | 2/2 | **Warrant 1** | Attack may pin opposing unit with power ≤1. |
| `gov_u_street_works_crew` | Street Works Crew | Unit / t1 / 2 | 1/2 | **Mobilize 1** (cross) | Processing gives +1/+0 until end of turn. |
| `gov_u_census_clerk` | Census Clerk | Unit / t1 / 2 | 1/1 | **Muster 1** | Enters with 1 Citizen. |
| `gov_u_ledger_auditor` | Assessment Auditor | Unit / t2 / 3 | 2/3 | **Assess 1**; Exert | Attack adds 1 Debt; Exert for 1 Ward. |
| `gov_u_ward_constable` | Ward Constable | Unit / t2 / 3 | 2/3 | Reprisal text | When attacked: attacker +1 Debt, you +1 Ward. |
| `gov_u_circuit_reeve` | Circuit Reeve | Unit / t2 / 3 | 2/3 | **Warrant 2** | Attack may pin opposing unit with power ≤2. |
| `gov_u_grand_assessor` | Grand Assessor | Unit / t3 / 4 | 4/5 | **Assess 2** | Attack adds 2 Debt. |
| `gov_u_high_constable` | High Constable | Unit / t3 / 4 | 4/5 | Ward ETB; Exert | Enters with 2 Ward; Exert to add 1 Debt. |
| `gov_i_assessment_bureau` | Assessment Bureau | Infrastructure / t1 / 1 | — | Activated | Pay 1 Government: target opponent gains 1 Debt (once/turn). |
| `gov_x_notice_of_assessment` | Notice of Assessment | Directive / t1 / 1 | — | One-shot | Target opponent gains 1 Debt; create a Citizen. |
| `gov_x_enforcement_order` | Enforcement Order | Directive / t2 / 2 | — | One-shot pin | Pin target opposing unit; create a Citizen. |
| `gov_i_high_tribunal` | High Tribunal | Infrastructure / t3 / 2 | — | Static + Reprisal | Friendly units +0/+1; when attacked: attacker +1 Debt, you +2 Ward. |
| `gov_l_magistrate_aldous` | Magistrate Aldous | Leader / — / 2 | 2/3 | Attack Debt + payment Ward | Attack adds 1 Debt; first time each turn another player pays Debt, you gain 1 Ward. |
| `gov_l_master_of_works` | Master of Works | Leader / — / 3 | 2/4 | Process + Exert pin | Processing creates a Citizen; Exert to pin unit power ≤2 (once each turn). |
| `gov_d_civic_ledger` | Civic Ledger | Doctrine | — | Passive: first attack vs you | First time each turn another player attacks you: gain 1 Ward and that player gains 1 Debt. |
| `gov_d_schedule_of_fines` | Schedule of Fines | Doctrine | — | Passive: Debt given | First time each turn you give another player Debt: that player loses 1 life. |

### Military — organized force

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `mil_u_checkpoint_guard` | Checkpoint Guard | Unit / t1 / 2 | 1/2 | **Vigil 1**; Exert | Blocked attacker −1 power; Exert: target friendly unit +2/+0. |
| `mil_u_ramshead_sapper` | Ramshead Sapper | Unit / t1 / 3 | 2/1 | **Breakthrough 1** | Blocked excess up to 1 to defender. |
| `mil_u_standard_bearer` | Standard Bearer | Unit / t1 / 2 | 2/1 | **Command 1** | Gains 1 Command on entry. |
| `mil_u_ration_runner` | Ration Runner | Unit / t1 / 2 | 2/1 | **Mobilize 1** | Processing gives +1/+0. |
| `mil_u_breach_column` | Breach Column | Unit / t2 / 4 | 3/2 | **Command 1, Breakthrough 1** | Command + capped breakthrough. |
| `mil_u_field_adjutant` | Field Adjutant | Unit / t2 / 3 | 2/2 | **Command 2** + Conscript | Gains 2 Command and creates a Conscript on entry. |
| `mil_u_supply_sergeant` | Supply Sergeant | Unit / t2 / 2 | 2/2 | **Mobilize 2** | Processing gives +2/+0. |
| `mil_u_rampart_captain` | Rampart Captain | Unit / t3 / 3 | 3/4 | **Vigil 2** + block Command | Blocked attacker −2; when blocking gain 1 Command. |
| `mil_u_siege_bombard` | Siege Bombard | Unit / t3 / 5 | 3/3 | **Breakthrough 3**; Command sink | Spend 2 Command: deal 2 damage to opposing unit (once/turn). |
| `mil_i_signal_relay` | Signal Relay | Infrastructure / t1 / 1 | — | Command sink | Spend 2 Command: draw a card (once/turn). |
| `mil_x_fire_mission` | Fire Mission | Directive / t1 / 2 | — | Damage + optional Command | Deal 2 damage to opposing unit; may spend 2 Command for friendly units +1/+1 EOT. |
| `mil_x_conscription_drive` | Conscription Drive | Directive / t2 / 2 | — | Conscripts | Create two 1/1 Conscript tokens (`cannot_block`, `must_attack`). |
| `mil_o_killing_ground` | Killing Ground | Operation / t3 / 2 | — | Defensive trap | When attacked: friendly units +2/+2 EOT; draw a card. |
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
| `ind_i_treadle_mill` | Treadle Mill | Infrastructure / t1 / 1 | — | Exert → counter | Exert a friendly unit: put a +1/+1 counter on target friendly unit (once/turn). |
| `ind_i_assembly_jig` | Assembly Jig | Infrastructure / t2 / 1 | — | Card draw | Pay 1 Industry: draw a card (once/turn). |
| `ind_x_pressure_release` | Pressure Release | Directive / t1 / 2 | — | Token + damage | Create a Citizen; deal 2 damage to opposing unit. |
| `ind_x_rolling_line` | Rolling Line | Directive / t3 / 2 | — | Tokens + buff | Create two Citizens; friendly units +2/+1 EOT. |
| `ind_l_foreman_kessler` | Foreman Kessler | Leader / — / 3 | 2/4 | Counter aura + counter trigger | Friendly units with a +1/+1 counter get +0/+1; first time each turn you put a +1/+1 counter on a friendly unit, that unit gets +1/+0 until end of turn. |
| `ind_l_director_maren_holt` | Director Maren Holt | Leader / — / 3 | 3/3 | Process token + Exert token | Processing creates a Citizen; first time each turn you exert a friendly unit, create a 1/1 Citizen token. |
| `ind_d_output_quota` | Output Quota | Doctrine | — | Passive: first token creation | First time each turn you create one or more token Units: create an additional 1/1 Citizen token. |
| `ind_d_artificer_guilds` | Artificer Guilds | Doctrine | — | Passive: exert + counter chain | First time each turn you exert a friendly unit: put a +1/+1 counter on it. First time each turn you put +1/+1 counters on a friendly unit: put an additional +1/+1 counter on that unit. |

### Commerce — exchange and obligation

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `com_u_notice_server` | Notice Server | Unit / t1 / 2 | 1/2 | **Assess 1** (cross) | Attack adds 1 Debt. |
| `com_u_ledger_runner` | Ledger Runner | Unit / t1 / 2 | 2/1 | **Collect 1** | Attack bonus +1/+0 if defender has Debt. |
| `com_u_repossession_crew` | Repossession Crew | Unit / t1 / 3 | 2/2 | **Buyout 1** | Entry may sacrifice another friendly unit for a counter. |
| `com_u_bond_enforcer` | Bond Enforcer | Unit / t1 / 2 | 2/1 | **Extort 1** (cross) | Attack gains 1 Leverage. |
| `com_u_collection_agent` | Collection Agent | Unit / t2 / 2 | 2/2 | **Collect 1, Buyout 1** | Attack bonus vs Debt; Buyout counter. |
| `com_u_consolidator` | Consolidator | Unit / t2 / 3 | 3/3 | **Buyout 2** | Entry may sacrifice another friendly unit for 2 counters. |
| `com_u_ledger_auditor` | Ledger Auditor | Unit / t2 / 3 | 2/3 | Debt payoff | Whenever you give an opponent Debt, +1/+1 counter on this unit. |
| `com_u_principal_receiver` | Principal Receiver | Unit / t3 / 4 | 4/5 | **Assess 2, Collect 2** | Attack adds 2 Debt; attack bonus +2/+0 if defender has Debt. |
| `com_u_arrears_adjudicator` | Arrears Adjudicator | Unit / t3 / 3 | 3/4 | Foreclosure/Arrears gate | Pay 2 Commerce: if each opponent has 2+ Debt, destroy target opposing unit (once/turn). |
| `com_i_counting_house` | Counting House | Infrastructure / t1 / 1 | — | Debt-conditioned start trigger | Start of your turn, if an opponent has Debt: create a Citizen. |
| `com_i_collection_office` | Collection Office | Infrastructure / t2 / 1 | — | Activated Debt | Pay 1 Commerce: target opponent gains 1 Debt (once/turn). |
| `com_x_collection_notice` | Collection Notice | Directive / t1 / 1 | — | Debt + draw | Target opponent gains 1 Debt; draw a card. |
| `com_x_receivership_order` | Receivership Order | Directive / t3 / 2 | - | Foreclosure/Arrears gate | If each opponent has 2+ Debt, destroy target opposing unit; create a Citizen. |
| `com_l_sera_quill` | Bailiff Sera Quill | Leader / - / 2 | 2/3 | Attack Debt + payment reach | Attack adds 1 Debt; first time each turn another player pays Debt, that player loses 1 life. |
| `com_l_guildmaster_orla_vey` | Guildmaster Orla Vey | Leader / - / 2 | 2/4 | Sacrifice counter trigger | First time each turn you sacrifice a friendly unit, put a +1/+1 counter on target friendly unit. |
| `com_d_compound_ledger` | Compound Ledger | Doctrine | — | Passive: attack vs 2+ Debt | First time each turn a friendly unit attacks a player who has 2 or more Debt: that player gains 1 Debt and loses 1 life. |
| `com_d_vested_interests` | Vested Interests | Doctrine | — | Passive: sacrifice optional cost | First time each turn you sacrifice a friendly unit, you may pay 1 Commerce; if you do, create a 1/1 Citizen token. |

(Commerce has exactly 9 Units: Notice Server, Ledger Runner, Repossession Crew, Bond Enforcer, Collection Agent, Consolidator, Ledger Auditor, Principal Receiver, Arrears Adjudicator.)

### Underworld — favors and leverage

| Id | Name | Type / Tier / MV | Stats | Keywords / mechanics | Text summary |
| --- | --- | --- | --- | --- | --- |
| `und_u_grave_runner` | Grave Runner | Unit / t1 / 3 | 2/1 | **Extort 1, Fallback 1** | Attack gains 1 Leverage; destroyed creates a Citizen. |
| `und_u_wharf_tallyman` | Wharf Tallyman | Unit / t1 / 2 | 2/1 | **Extort 1** | Attack gains 1 Leverage. |
| `und_u_lantern_row_recruiter` | Lantern Row Recruiter | Unit / t1 / 3 | 1/2 | **Muster 2** (cross) | Enters with two Citizens. |
| `und_u_sootline_lookout` | Sootline Lookout | Unit / t1 / 2 | 1/2 | **Fallback 1** | Destroyed creates a Citizen. |
| `und_u_dockside_bagman` | Dockside Bagman | Unit / t2 / 2 | 2/2 | Entry Leverage | Enters from hand: gain 2 Leverage. |
| `und_u_tallyhouse_enforcer` | Tallyhouse Enforcer | Unit / t2 / 3 | 2/3 | Leverage sink | Pay/Spend 3 Leverage: deal 3 damage to target opposing unit (once/turn). |
| `und_u_chopshop_fitter` | Chopshop Fitter | Unit / t2 / 3 | 2/3 | **Refit 2** (cross) | Entry may move up to 2 +1/+1 counters. |
| `und_u_harbor_fixer` | Harbor Fixer | Unit / t3 / 4 | 4/5 | **Extort 2** | Attack gains 2 Leverage. |
| `und_u_cinder_row_reckoner` | Cinder Row Reckoner | Unit / t3 / 3 | 3/4 | **Fallback 2** + life loss | Enters: target opponent loses 2 life; destroyed creates two Citizens. |
| `und_i_backroom_ledger` | Backroom Ledger | Infrastructure / t1 / 1 | — | Leverage sink | Spend 2 Leverage: pin target opposing unit (once/turn). |
| `und_i_cipher_wire` | Cipher Wire | Infrastructure / t3 / 1 | — | Leverage-gated trigger + sink | Start of your turn, if you have 3+ Leverage: create a Citizen; spend 3 Leverage: destroy target opposing Infrastructure (once/turn). |
| `und_o_quiet_knock` | Quiet Knock | Operation / t1 / 1 | — | Optional Leverage pin | When attacked: may spend 1 Leverage to pin target opposing unit. |
| `und_x_call_in_favors` | Call in Favors | Directive / t2 / 1 | — | Reach + optional Leverage | Target opponent loses 1 life; may spend 2 Leverage for 1 more life. |
| `und_l_broker_vex` | Broker Vex | Leader / — / 2 | 2/3 | Attack Leverage + reach | Attack gains 1 Leverage; Development: Spend 2 Leverage: target opponent loses 2 life (once/turn). |
| `und_l_dockboss_sable` | Dockboss Sable | Leader / — / 3 | 2/4 | Token aura + token-death trigger | Friendly token units +1/+0; first time each turn a friendly token unit is destroyed, gain 1 Leverage. |
| `und_d_street_network` | Street Network | Doctrine | — | Passive: Leverage + attrition | First time each turn you gain Leverage: gain 1 additional Leverage. First time each turn a friendly non-token Unit is destroyed: create a 1/1 Citizen token. |
| `und_d_long_ledger` | The Long Ledger | Doctrine | — | Passive: spend Leverage reach | First time each turn you spend Leverage: each opponent loses 1 life. |

---

## 3. Keyword and cross-exemplar matrix

All 13 keywords are **ownerless** and appear as literal keyword references on Unit cards. The 7 cross-exemplar keywords satisfy the alpha ≥6 target; launch requires every keyword off-faction by launch planning (see `CANONICAL_LEXICON.md` §4 / `ROADMAP.md` §2.3).

| Keyword | Flagship faction | Carriers (id: N) | Off-faction cross-exemplar(s) |
| --- | --- | --- | --- |
| **Muster N** | Government | `gov_u_census_clerk` 1, `gov_u_tax_assessor` 2 | `und_u_lantern_row_recruiter` 2 (Underworld) |
| **Assess N** | Government | `gov_u_tax_assessor` 1, `gov_u_ledger_auditor` 1, `gov_u_grand_assessor` 2 | `com_u_notice_server` 1, `com_u_principal_receiver` 2 (Commerce) |
| **Warrant N** | Government | `gov_u_pound_warden` 1, `gov_u_circuit_reeve` 2 | — (alpha) |
| **Command N** | Military | `mil_u_standard_bearer` 1, `mil_u_breach_column` 1, `mil_u_field_adjutant` 2 | — (alpha; Command sinks are generic cards) |
| **Vigil N** | Military | `mil_u_checkpoint_guard` 1, `mil_u_rampart_captain` 2 | — (alpha) |
| **Breakthrough N** | Military | `mil_u_ramshead_sapper` 1, `mil_u_breach_column` 1, `mil_u_siege_bombard` 3 | `ind_u_demolition_frame` 1 (Industry) |
| **Mobilize N** | Military | `mil_u_ration_runner` 1, `mil_u_supply_sergeant` 2 | `gov_u_street_works_crew` 1 (Government) |
| **Assemble N** | Industry | `ind_u_shift_bell_crew` 1, `ind_u_line_crew` 1, `ind_u_charterworks_crew` 2 | — (alpha) |
| **Refit N** | Industry | `ind_u_rivet_fitters` 1, `ind_u_line_crew` 1, `ind_u_cogwork_leviathan` 2 | `und_u_chopshop_fitter` 2 (Underworld) |
| **Collect N** | Commerce | `com_u_ledger_runner` 1, `com_u_collection_agent` 1, `com_u_principal_receiver` 2 | — (alpha) |
| **Buyout N** | Commerce | `com_u_repossession_crew` 1, `com_u_collection_agent` 1, `com_u_consolidator` 2 | `ind_u_acquisition_broker` 1 (Industry) |
| **Extort N** | Underworld | `und_u_wharf_tallyman` 1, `und_u_grave_runner` 1, `und_u_harbor_fixer` 2 | `com_u_bond_enforcer` 1 (Commerce) |
| **Fallback N** | Underworld | `und_u_sootline_lookout` 1, `und_u_grave_runner` 1, `und_u_cinder_row_reckoner` 2 | — (alpha) |

Counter/currency sinks (D-04 requires ≥4 sinks each, ≥2 non-Leader/Doctrine):

- **Command sinks:** `mil_i_signal_relay`, `mil_u_siege_bombard`, `mil_x_fire_mission` (optional) — **3 total; all 3 non-Leader/Doctrine**. The 2026-12-28 Leader baseline converted `mil_l_intendant_harrow` from an activated Command sink to a Command-spend trigger, leaving the live pool below the original D-04 ≥4 sink budget; flagged for designer review/tuning.
- **Leverage sinks:** `und_i_backroom_ledger`, `und_u_tallyhouse_enforcer`, `und_i_cipher_wire`, `und_x_call_in_favors` (optional), `und_o_quiet_knock` (optional), `und_l_broker_vex` (Development, once/turn) — **6 total; 5 non-Leader/Doctrine**.
- **Debt/Foreclosure gates:** `com_u_arrears_adjudicator`, `com_x_receivership_order` (2+ Debt under Debt v2 cap 2 / one-shot S7 clear); Debt-conditioned triggers on `com_i_counting_house`, `com_u_ledger_auditor`, and all Collect cards.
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

### Standard Presets (`standard`; 40 cards, max 4 copies, 27 Units each, all 13 pool cards)

| Faction | Units (27) | Non-Units (13) | Tier totals (t1/t2/t3) | Leader | Doctrine |
| --- | --- | --- | --- | --- | --- |
| Government | Tax Assessor 4, Pound Warden 3, Census Clerk 3, Street Works Crew 2, Circuit Reeve 4, Ward Constable 3, Assessment Auditor 3, Grand Assessor 3, High Constable 2 | Assessment Bureau 4, Notice of Assessment 2, Enforcement Order 4, High Tribunal 3 | 18 / 14 / 8 | Master of Works | Schedule of Fines |
| Military | Checkpoint Guard 4, Ramshead Sapper 3, Standard Bearer 3, Ration Runner 2, Breach Column 4, Field Adjutant 3, Supply Sergeant 2, Rampart Captain 3, Siege Bombard 3 | Signal Relay 4, Fire Mission 3, Conscription Drive 4, Killing Ground 2 | 19 / 13 / 8 | Marshal Vane | Officer Cadre |
| Industry | Line Crew 4, Boiler Tender 3, Rivet Fitters 3, Shift Bell Crew 2, Charterworks Crew 4, Demolition Frame 3, Acquisition Broker 3, Cogwork Leviathan 3, Crane Overseer 2 | Treadle Mill 4, Pressure Release 3, Assembly Jig 4, Rolling Line 2 | 19 / 14 / 7 | Director Maren Holt | Artificer Guilds |
| Commerce | Notice Server 4, Ledger Runner 4, Repossession Crew 3, Bond Enforcer 2, Collection Agent 4, Consolidator 3, Ledger Auditor 3, Principal Receiver 2, Arrears Adjudicator 2 | Counting House 4, Collection Notice 2, Collection Office 4, Receivership Order 3 | 19 / 14 / 7 | Guildmaster Orla Vey | Vested Interests |
| Underworld | Grave Runner 4, Lantern Row Recruiter 4, Wharf Tallyman 3, Sootline Lookout 2, Dockside Bagman 4, Tallyhouse Enforcer 3, Chopshop Fitter 3, Harbor Fixer 2, Cinder Row Reckoner 2 | Backroom Ledger 4, Quiet Knock 3, Call in Favors 4, Cipher Wire 2 | 20 / 14 / 6 | Broker Vex | Street Network |

Starter military uses its only tier_1 Operation option? Military's only tier_1 non-Unit type is Directive (Fire Mission) plus tier_1 Infrastructure Signal Relay; the Standard adds Killing Ground (Operation). Underworld starter uses Quiet Knock (Operation) in the Directive/Operation slot.

---

## 5. Derived cost observations (cost model, not hand-tuned)

Printed costs and `mana_value` are generated by `tools/card_cost.py` (`data/sim/card-cost-model.json`). Cost-model calibration remains **RESET-46** and balance tuning **RESET-47**; these observations are inputs, not conclusions.

- Mean MV by faction/tier (cards): Commerce 1.83 / 2.25 / 3.00; Government 2.00 / 2.75 / 3.33; Industry 2.00 / 2.75 / 3.33; Military 2.00 / 2.75 / 3.33; Underworld 2.00 / 2.25 / 2.67 (t1 / t2 / t3).
- Known slice-derived artifacts remain: `com_u_collection_agent` (2/2 with Collect 1 + Buyout 1) lands at MV2; `und_x_call_in_favors` is a tier_2 Directive at MV1; `mil_u_breach_column` lands at MV4.
- New cost-model artifacts to watch: `und_i_cipher_wire` (tier_3 Infrastructure) and `com_x_receivership_order` (tier_3 conditional removal + token) print at low MV because `spend_counter`/conditional removal and life-loss effect weights are currently low/credit-heavy; `com_u_arrears_adjudicator` (3/4 body with conditional removal) prints at MV3 while `com_u_principal_receiver` / `gov_u_grand_assessor` / `gov_u_high_constable` print at MV4; `mil_u_supply_sergeant` (2/2 Mobilize 2) and `mil_u_siege_bombard` (3/3 Breakthrough 3 + sink) are on the cheap side of the tier curve. These are candidate RESET-46/47 calibration items, not changes made here.
- Non-Unit engine cards: `ind_i_assembly_jig` and `com_i_collection_office` remain MV1 value engines; `gov_i_assessment_bureau`/`mil_i_signal_relay`/`ind_i_treadle_mill`/`und_i_backroom_ledger` are MV1 tier_1 engines; `com_x_collection_notice` and `gov_x_notice_of_assessment` are MV1 tier_1 Directives.
- Leaders after the 2026-12-28 baseline (all costs derived automatically): 2-MV Leaders are `gov_l_magistrate_aldous`, `mil_l_intendant_harrow`, `com_l_sera_quill`, `com_l_guildmaster_orla_vey`, and `und_l_broker_vex`; 3-MV Leaders are `gov_l_master_of_works`, `mil_l_marshal_vane` (up from MV2 with its static attack aura), `ind_l_foreman_kessler`, `ind_l_director_maren_holt`, and `und_l_dockboss_sable`. Balance remains uncertified (RESET-46/47/51).

---

## 6. Known concerns / follow-ups

- **Live but not balance-certified:** content cut over 2026-12-28 as `accepted`/`active` with schema-v2 manifest `rules_version: 0.2-reset`; no designer balance freeze/certification (RESET-47/51) yet. All 65 cards, 10 Leaders, 10 Doctrines, 13 keywords, 2 tokens, and 10 decks are live.
- **Initial screen (RESET-47/51 follow-up):** small-sample initial smoke results, outliers, starter deck-out/stall observations, and heuristic-bot caveats are recorded in [`reset-alpha-initial-screen.md`](reset-alpha-initial-screen.md). That report is triage input, not a certification; known observations include Military underperformance, Industry/Government strength, and starter deck-out/stall risk.
- **Cost model:** artifacts listed in §5 remain open for RESET-46 calibration. The revised passive-only Doctrines (2026-12-28) have no activated abilities or activation costs; the three former `reviewed_ability_cost_overrides` were removed from `data/sim/card-cost-model.json`. Printed costs must be regenerated via `content_compile.py compile`, never hand-edited.
- **Bot/UI coverage of newer constructs:** optional `may` costs (`Fire Mission`, `Quiet Knock`, `Call in Favors`, `Vested Interests`), Leverage-gated start triggers (`Cipher Wire`), Debt-conditioned start trigger (`Counting House`), Foreclosure/Arrears gates (`Arrears Adjudicator`, `Receivership Order`), token-only aura (`Dockboss Sable`), conditional attacking aura (`Marshal Vane`), `debt_paid` triggers (`Magistrate Aldous`, `Bailiff Sera Quill`), `counter_added` aura/trigger (`Foreman Kessler`), `counter_removed` Command trigger (`Intendant Harrow`), `unit_committed` Exert trigger (`Director Maren Holt`), `unit_sacrificed` triggers (`Guildmaster Orla Vey`, `Vested Interests`), and `unit_destroyed` token trigger (`Dockboss Sable`) are covered by `ScenarioProbe` 100% ability coverage (111/111) and focused tests (`tests/unit/core/leader_doctrine_baseline_test.gd`, `doctrine_passive_test.gd`, `alpha_mechanics_test.gd`). The heuristic bot may underuse some optional lines; that is a bot-policy tuning item, not a rules gap.
- **Legacy archived:** legacy 56-card content remains untouched under `archive/gen-01-iteration-1/`; legacy fixtures/tests live under `tests/fixtures/archive/gen-01-iteration-1/` and `tests/archive/gen-01-iteration-1/` and are not loaded by live runtime/CI default paths.
