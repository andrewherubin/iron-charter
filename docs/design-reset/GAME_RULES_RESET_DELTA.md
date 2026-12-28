# Iron Charter — Gen-1 Reset Rules Delta (Draft for `GAME_RULES.md` v0.2)

**Status:** **Superseded/merged (historical draft).** Its content was merged into the live normative [`GAME_RULES.md`](../../GAME_RULES.md) v0.2 at the 2026-12-28 RESET-50 cutover. Kept as RESET-23 provenance only; `GAME_RULES.md` v0.2 is authoritative if any wording here diverges.

**Original draft status:** **Draft normative delta for reset scope** (RESET-23, 2026-12-28; follow-up sync after RESET-17B/17C merges, main `bbf9590`). It restates the accepted Gen-1 design-reset rules as the candidate `GAME_RULES.md` v0.2 patch. **It is not yet the live normative rules document:** `GAME_RULES.md` v0.1 (Accepted baseline, Rules Review 1) remains normative for the live legacy 56-card iteration until the reset cutover, and this delta merges into `GAME_RULES.md` as v0.2 at **RESET-50** cutover (with the RESET-48 docs/site/CI sync). RESET-23 does not edit `GAME_RULES.md`; RESET-17C added a short non-normative reset draft note under `GAME_RULES.md` §6, while the full normative v0.2 patch remains this document until cutover.

**Rules version label:** `0.2-reset` (legacy label `0.1`). See `ROADMAP.md` §6.3 and `docs/design-reset/vocabulary-registry.md`.

**Authority and precedence:**
1. `docs/design-reset/CANONICAL_LEXICON.md` is the authoritative reset lexicon for names, ids, definitions, collisions, and launch vocabulary disposition. If this delta and the lexicon conflict, the lexicon wins and both documents are corrected.
2. `DECISIONS.md` §4 "Accepted Gen-1 design reset decisions (2026-12-27)" records accepted decisions **D-01..D-16** and guardrails **G-R1..G-R6**; `docs/design-reset/grounding-review.md` records the accepted "same game, played differently" grounding review. **D-11 resolved to option B: Edicts are deferred to post-alpha expansion and are NOT part of reset alpha.**
3. Accepted baseline rules `P-01..P-10`, `P-14..P-16` remain in force except where an accepted reset decision supersedes them **for reset only**. Legacy behavior remains the archive oracle until cutover.
4. Rule-to-test coverage for this delta is tracked in `docs/rules-traceability.md` §"Gen-1 reset delta traceability".

---

## 0. Classification, scope, and implementation status

### 0.1 Classification labels

| Label | Meaning |
| --- | --- |
| **Established** | Designer direction or fixed design-handoff baseline (`E-01..E-27`); not redefined here. |
| **Accepted** | Ratified reset scope: decisions **D-01..D-16** (accepted 2026-12-27, `DECISIONS.md` §4; D-11 = defer Edicts) and accepted baseline `P-01..P-10`/`P-14..P-16` carried forward. |
| **Proposed / tunable** | Values and tuning levers that remain configurable pending playtest/balance evidence (for example starting-life fallback, tier ratios, keyword `N` tuning weights, cap emphasis, prompt targets, escalation ladder, pool targets). Structure is Accepted; these numbers are tunable unless a decision fixes them. |
| **Implementation choice** | Technical shape owned by the coding agent (module layout, schema field names, deterministic defaults such as default payment order, error-code spellings, UI hints). |
| **Reserved / deferred** | Deliberately excluded from reset alpha (Edicts, attachments, new zones, replacement, cost modifiers, temp resources, private look, opponent-seat decisions). Name retained only for a future designer-approved module. |
| **Legacy / Archive** | Applies only to the retired 56-card iteration and `GAME_RULES.md` v0.1; never printed in reset content. |

Accepted is not a synonym for Established. Do not present a Proposed/tunable value or a Reserved item as Established or launch.

### 0.2 Accepted reset decisions at a glance

| Decision | Accepted resolution (reset scope) | Supersedes for reset only |
| --- | --- | --- |
| **D-01** | 13 ownerless keywords; 4 public player counters; 2 token profiles; 1 card counter; 1 status; default 1 keyword/card (2 only with approval, ≤2 cards/faction); everything else reserved or card text. | Legacy 15-keyword closed set/faction ownership. |
| **D-02** | One global Debt rule: cap 3; Start S7 auto-pay 1 available primary per point; unpaid point = 1 `lose_life`; persists; self-Debt allowed; events `debt_added`/`debt_paid`/`debt_unpaid`. | Legacy forgiving Debt (I-48) and spike variants. |
| **D-03** | Ward replaces Shield: player-level only; absorbs damage 1-for-1; expires Start S6 of warded player's next turn; `lose_life` never absorbed; `ward_absorbed`/`ward_expired`; no Shield in reset content. | Legacy persistent Shield. |
| **D-04** | Banked currencies Command (cap 5) and Leverage (cap 6); Mandate cut; generic player-counter map + atomic `spend_counter` cost; overflow logged; ≥4 sinks each (≥2 non-Leader/non-Doctrine). | None in legacy; no Mandate in reset. |
| **D-05** | Exert cost verb = commit a ready, non-summoning-sick friendly unit (pinned may exert); engine cost `commit`; event `unit_committed{reason:"exert"}`; `unit_exerted` alias only. | Government "sick can exert" proposal. |
| **D-06** | Hard Unit floor Units ≥24/40 (`UNIT_MAJORITY_MIN`) in Standard and Solo Starter; starter recipe 3 Unit + 1 Infrastructure + 1 Directive/Operation ×8 = 24U/8I/8X; pool floors for tier_1 designs. | Legacy `solo_starter` 8×5 exception. |
| **D-07** | Tier ceilings 24/16/12 (max 4 copies/card; ratios pending sim) + mandatory pool floors (≥8 Unit / ≥4 non-Unit designs/faction; tier floors/shares; ≥2 non-Unit types; Units ≥60% pool and ≥50% per tier). | Legacy P-16 exact caps 20/12/8. |
| **D-08** | Starting life 24 (26 fallback tunable); second-player initiative default 2 turns of +1 temporary primary capacity and +1 available (`second_player_bonus_capacity_turns` 0/1/2); alternative extra first-turn draw 0/1; keep skip-first-draw. | Legacy 30 life (P-04). |
| **D-09** | Coalition colored consistency: ≥8 secondary-only/dual-faction Units; secondary-only non-Unit cards ≤1 secondary pip (2+ only on dual-faction cards or with ≥10 secondary/dual Units); dual-faction Units choose processed faction. | Legacy coalition rules. |
| **D-10** | Combat extension (P-06 narrow amendment): Breakthrough N automatic capped excess damage to defending player (Ward absorbs, no prompt) + pre-damage block-trigger window for Vigil N. No other combat keywords. | P-06 alone for reset. |
| **D-11** | **Edicts deferred (option B) — NOT launch.** No Edict Start step, no `repeal_edict`, no player Edict list, no Edict definitions, no `issue_edict`, no `edict_*` events or launch `edict` life-loss cause. `LEX §3.13` retained as reserved expansion spec. | Synthesis Edicts proposal (option A). |
| **D-12** | Per-faction launch/reserve scope split per `ROADMAP.md` §2.3 / `LEX §6`; no faction-exclusive subsystems. | — |
| **D-13** | Content governance & tooling: legacy 56 archived read-only; manifest-driven contract tests; deterministic compiled content/manifest/site committed + `--check`; cost-model binding with reviewed overrides; agent drafts/designer batch-accepts; YAML authoring; archive tag `gen1-legacy-56`. | Legacy content-value/count test style. |
| **D-14** | Pool/Leader/Doctrine targets: alpha 65–70 cards (13–14/faction) + 2 Leaders + 2 Doctrines/faction; launch 100–120 mono (+ optional 10 dual); pool-shape floors; 40-card/5-hand/no mulligan. | Legacy P-11 targets. |
| **D-15** | FFA/team scope + non-combat ceiling: recurring Debt/life loss defaults to defending player/target opponent; `each opponent` only explicit and bounded (once-per-turn/one-shot), never per-attack; recurring each-opponent life loss ≤1/turn/source; non-combat life-loss ≤25–30% typical; FFA3–6/team gates. | Legacy content guidance. |
| **D-16** | Authoring medium: declarative YAML source + typed Python compiler to canonical JSON; designer reviews generated site/gallery + PR summary tables; no spreadsheet round-trip at launch. | — |

Guardrails **G-R1..G-R6** (`grounding-review.md` §7, `DECISIONS.md` §4): G-R1 same core game (no faction-exclusive subsystem/alternate win/resource/turn structure); G-R2 frozen launch vocabulary (no additions before reset alpha without designer approval + registry PR and a comparable cut); G-R3 keywords concrete/reusable, ownerless, plain reminders, sinks/cross-exemplars; G-R4 one-sentence public counters only (Debt, Ward, Command, Leverage, `+1/+1`, `pinned`); G-R5 identity through emphasis, all decks obey same formats; G-R6 reserved subsystems stay out.

### 0.3 Implementation status (synced on main `5a1d497` + RESET-31 slice verification, 2026-12-28)

- **Merged and tested on `main`:** RESET-07 (manifest/contract tests), RESET-10 (schema v2 uniform `AbilitySpec`), RESET-11 (selector/expression), RESET-12 (ZoneMover/derived state/counters/statuses), RESET-13 (canonical events/aliases), RESET-14 (cost components/limits ledger/Exert), RESET-15 (decision protocol/AST), RESET-16 (keyword template pipeline + 13 templates), RESET-17A (player counters/Debt/Ward/Pin/`lose_life`/Start S1–S9/format config), **RESET-17B** (token profiles, capability flags, `+1/+1` card counters, `move_counter`, generic counter ops, ResetHookProbes), **RESET-17C** (Breakthrough damage assignment, block-trigger window/Vigil, combat preview/AI math, CombatExtensionProbes), RESET-19 (YAML compiler/lint), RESET-20 (reset formats/deck validation/content lint), RESET-18 (launch AI scoring/probes), RESET-22 (UI reset presentation), RESET-30 (experimental vertical-slice YAML + compiled dev bundle), RESET-31 (slice verification + designer playtest package; `docs/design-reset/slice-verification.md`).
- **All launch engine hooks are implemented and tested:** tokens/flags/`+1/+1`/`move_counter` (RESET-17B), generalized capability flags and `can_block`/`can_attack` filters with decision-dense AST authoring/runtime hardening (2026-12-28 expansion; registry 0.11.0), Breakthrough/Vigil block-trigger window (RESET-17C), Debt/Ward/Command/Leverage and Pin (RESET-17A), Exert and all 8 cost components (RESET-14), decision protocol/AST (RESET-15), canonical events (RESET-13), keyword templates (RESET-16), reset formats/deck validation/content lint (RESET-20). Registry version is 0.11.0 (`docs/design-reset/vocabulary-registry.md`); scenario probes include `ResetHookProbes` (`reset_hook_probes`), `CombatExtensionProbes` (`combat_extension_probes`), `LaunchMechanicProbes` (`launch_mechanic_probes`), and the RESET-31 slice smoke (`tools/slice_smoke.gd`). See `docs/design-reset/RESET-17B-tokens-counters.md`, `docs/design-reset/RESET-17C-combat-extension.md`, `docs/design-reset/RESET-18-ai-probes.md`, and `docs/design-reset/slice-verification.md`; exact test maps are in `docs/rules-traceability.md`.
- **Remaining later work (not launch rule gaps):** RESET-32 starter/pool skeleton fixtures; cost calibration RESET-46, balance/certification RESET-47, docs/site sync RESET-48, freeze RESET-49, cutover RESET-50. **RESET-45 alpha integration (dev-only, experimental):** the reset-alpha content batches (RESET-40..44) are integrated in the dev bundle as **65 cards + 10 Leaders + 10 Doctrines + 13 keywords + 2 tokens + 10 experimental source decks** (`docs/design-reset/reset-alpha-pool.md`); ScenarioProbe covers 85/85 compiled dev entries and 112/112 abilities (after the 2026-12-28 Doctrine v2 revision); deck legality/contracts are tested (`reset_alpha_decks_test.gd`, `test_reset45_alpha_decks.py`); the initial balance screen harness/report is `tools/alpha_smoke.gd` / `docs/design-reset/reset-alpha-initial-screen.md` (small-sample observations only). RESET-18/22/30/31 are complete: historical slice verification report `docs/design-reset/slice-verification.md` records 20/20 entries, 33/33 abilities, 16/16 ops, 13/13 keywords, 55/55 launch events; 22-game two-bank AI smoke + 2 deterministic legal-action drills with 0 errors/unfinished/loops/draws, replay/serialization determinism clean, hidden-info leaks 0, 20/20 entries + 25/25 mechanics combined, and slice UI smoke (tiny-n **smoke observations only**, no balance claims or tuning gates). Registry 0.10.0 marks launch op `breakthrough` implemented; registry 0.11.0 (2026-12-28) adds generalized capability flags (`cannot_be_blocked`/`must_be_blocked`) and `can_block`/`can_attack` selector filters with `CapabilityRules`; modal/optional/non-resource-cost AST authoring and runtime are implemented and tested. RESET-45 alpha screen also fixed attack-trigger optional-decision deferred-combat resumption (`src/core/engine.gd`; regression `alpha_mechanics_test.gd::test_attack_trigger_optional_decision_resumes_deferred_combat`).
- **Deferred / not built:** RESET-21 Edicts (D-11 — deferred/reserved only), reserved expansion modules (attachments, new zones, replacement, cost modifiers, temporary resources, private look, opponent-seat decisions). No reset content is active until RESET-49/50; legacy 56-card content stays live.
- **Implementation gating:** reset rules are selected by `rules_mode: "reset"` and/or reset formats (`standard_reset`, `solo_starter_reset`); legacy formats keep legacy behavior (`rules_mode: "legacy"`, 30 life, forgiving Debt, persistent Shield). Legacy golden replay hash stays `58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf` until cutover (RESET-17B/17C required no migration).

---

## 1. Players, teams, and victory (delta over v0.1 §1)

1.1 **Unchanged (Accepted baseline P-01..P-10):** a match has 2–6 players; FFA or teams; each player independently owns life, deck, hand, resources, battlefield, Operation Zone, Processing Zone, Graveyard, Exile, and Leader Zone. Teammates share nothing by default. Seating alternates where possible; turn order is not changed by seating; first player is chosen by seeded RNG or config.

1.2 **Starting life (Accepted D-08; legacy 30 superseded for reset):** each player starts at **24 life** in reset rules. 24 is the accepted default; **26 is a documented tunable fallback** only if simulation mean turns drop below 11 or control is unviable (grounding review §9). Life is per-player and public. Legacy formats retain 30 until cutover.

1.3 **Damage and elimination (Accepted baseline + D-03):** damage dealt to a player is absorbed by Ward 1-for-1 (if any) and the remainder reduces life; `lose_life` reduces life directly and is not damage. Life may not go below 0. A player at 0 or less life is eliminated at the next elimination checkpoint (after each effect/damage batch, after Start S7, and after other life-loss effects). See §10.3.

1.4 **Victory (Accepted baseline P-10):** FFA last living player wins; teams win when the opposing team has no living players; if all remaining players/teams are eliminated simultaneously the match is a draw.

1.5 **Elimination cleanup (Accepted baseline + reset E-23):** when a player is eliminated, their battlefield cards/tokens and set Operations leave active play; their Leader and Doctrine stop functioning; hand, deck, Processing Zone, Graveyard, Exile, and resources are removed from active play; their public counters (Debt, Ward, Command, Leverage; legacy Shield if present in legacy) and statuses are cleared; turn initiative markers and seat-owned pending decisions/resolution frames are cleared/discarded; pending combat involving that seat is discarded. Assets are not transferred to teammates. Eliminated players are skipped in turn order. If the active player is eliminated during their own turn, the turn ends immediately (any pending combat/decision discarded) and the next living player starts cleanly in Start S1.

1.6 **Empty deck (Accepted baseline P-10):** a player who must draw from an empty deck loses and is eliminated. This is not damage.

1.7 **Surrender (Unresolved U-08):** surrender/forfeit/reconnect policy remains unresolved and out of reset rules scope.

---

## 2. Decks, formats, and pre-match selection (delta over v0.1 §2)

### 2.1 Pre-match selection (Accepted baseline)

Each player selects one primary faction, optionally one different secondary faction (coalition; max two factions), exactly one primary-faction Leader, exactly one primary-faction Doctrine, and a legal deck for a reset format. Leader and Doctrine are never part of the 40-card deck.

### 2.2 Reset deck construction (Accepted D-06..D-09, D-14; legacy formats unchanged until cutover)

- **Deck size:** exactly 40 cards, excluding Leader and Doctrine.
- **Per-card copies:** at most 4 copies of any one card by name.
- **Unit floor (D-06):** at least **24 of 40 cards must be Unit cards** in both reset formats. Only Unit cards in the deck count (tokens, Leader, Doctrine do not); dual-faction and secondary-faction Units count. Error code: `UNIT_MAJORITY_MIN`.
- **Tier ceilings (D-07):** shared tier totals across the whole deck (including both factions in a coalition) are capped at **`tier_1` 24, `tier_2` 16, `tier_3` 12** (max 4 copies per card; ceilings sum to 52). Error code: `TIER_COPY_LIMIT`. Tier ratios and exact caps remain tunable/Proposed pending simulation (see §2.7).
- **Faction composition (baseline P-03 carried forward):** every card's printed factions must be a subset of `{primary, secondary}`; primary-only ≥20; secondary-only ≤12; dual-faction ≤8 (coalition only); mono-faction decks contain only primary-faction cards; Leader and Doctrine are primary-only.
- **Coalition colored consistency (D-09):** a coalition deck must contain **≥8 secondary-only or dual-faction Unit cards** (`COALITION_SECONDARY_UNITS_MIN`). A secondary-only non-Unit card may require **at most 1 secondary-faction pip**; 2+ secondary pips on a secondary-only non-Unit are legal only on dual-faction cards or when the deck has **≥10 secondary/dual Units** (`COALITION_SECONDARY_PIP`; relaxed at 10). Dual-faction Units choose one of their factions when processed (§3.3). All 20 ordered coalition pairs are validated with synthetic fixtures; dual/coalition alpha content remains later content work.
- **Tier metadata (P-16):** every card and Leader has a tier; `leader` tier applies only to the separately selected Leader.
- **Pool floors are content-authoring rules, not per-deck rules (D-07/D-14):** per faction ≥8 Unit and ≥4 non-Unit designs across ≥2 non-Unit types; tier_1 pool ≥3 Unit + ≥2 non-Unit designs; Units ≥60% of the faction pool and ≥50% of each tier; pool/tier mix targets (50/30/20) are content-lint checks (`docs/CARD_SYSTEM.md` §9.4), not deck legality.

### 2.3 Reset formats (feature-flagged until cutover)

`data/formats/standard_reset.json` and `data/formats/solo_starter_reset.json` are `status: "draft"` reset formats; legacy `data/formats/standard.json` and `data/formats/solo_starter.json` stay live and unchanged until RESET-50.

| Field | `standard_reset` | `solo_starter_reset` |
| --- | --- | --- |
| Deck size / copies | 40 / max 4 per card | 40 / max 8 per card, mono-faction, `tier_1` only |
| Tier copy ceilings | `tier_1` 24, `tier_2` 16, `tier_3` 12 | `tier_1` 40 (`tier_1` only) |
| Unit floor | Units ≥24 of 40 (`UNIT_MAJORITY_MIN`) | Units ≥24 of 40 (`UNIT_MAJORITY_MIN`) |
| Type rules | baseline primary-only ≥20, secondary-only ≤12, dual ≤8 | Starter recipe (D-06): 3 Unit + 1 Infrastructure + 1 Directive/Operation ×8 = **24U/8I/8X**; Infrastructure exactly 8 (`TYPE_COUNT_MIN`/`TYPE_COUNT_MAX`), Directive and Operation each ≤8; `CARD_TIER_NOT_ALLOWED` for non-`tier_1` cards |
| Coalition rules | D-09 coalition floors/pip cap | none (mono-faction only) |
| Starting life | 24 | 24 |
| Initiative | `second_player_bonus_capacity_turns: 2`, `second_player_first_turn_extra_draw: 0` | same |
| Opening hand / mulligan | 5 / none | 5 / none |
| First draw | first player skips first Draw Phase | same |

Reset-format detection in `MatchSetup`: format `tags` include `"reset"` or format id ends `_reset`; otherwise explicit match config `rules_mode: "reset"`. Reset formats resolve default reset rules (life 24, initiative 2 turns, extra draw 0) unless a config overrides. Legacy formats keep legacy rules.

### 2.4 Opening hand, turn order, first-turn compensation (baseline + D-08)

- Opening hand 5 cards; no mulligan (UF-U12 kept; mulligan remains reserved/out of launch).
- Turn order per seating; first player chosen by seeded engine RNG or configured seat.
- **First player skips drawing during their first Draw Phase.**
- **Second-player initiative (Accepted D-08):** `second_player_bonus_capacity_turns` ∈ {0, 1, 2} (reset default **2**): when the designated initiative seat starts a turn, for the first N such turns, add **+1 temporary capacity and +1 available in their primary faction** at Start S3; remove the temporary capacity at End E3 (available clamps to capacity, minimum 0). This is a format-level primary-pool bonus, not a card resource and not generic capacity; it is usable to pay Debt at S7 when applied at S3.
- **Alternative lever (Proposed/tunable):** `second_player_first_turn_extra_draw` ∈ {0, 1} (reset default **0**) grants one extra draw to the initiative seat's first Draw Phase if configured to 1. Escalation ladder per grounding review §9: 1 turn → 2 turns → extra first-turn card → combine only if residual edge; no Shield/life compensation. Starting-life 24 vs 26, initiative turns, and extra-draw choices are tuning levers validated on paired two-bank data; structural rules (S3/E3 placement, no other seat gets it) are Accepted.

### 2.5 Card tiers (delta over v0.1 §4.6)

Tiers remain content metadata (`data/generations/gen-01/tiers.json`): every card, Leader, Doctrine, token (if applicable), and keyword template is tier-aware as defined by schema/content tooling; non-Unit cards remain tiered; `leader` tier applies only to Leaders. For reset decks tiers define shared copy **ceilings** 24/16/12 instead of exact quotas 20/12/8. Mana-worth ratios used by the deterministic cost model remain tunable content values (`tier_1`/`tier_2`/`tier_3` currently 1.0/1.2/1.4; `leader` 1.6; pending simulation/calibration; U-13, RESET-46/47). Tier metadata does not otherwise change in-match engine rules.

---

## 3. Resources and Processing (unchanged baseline P-01/P-14/I-51/I-55)

3.1 **Resources:** each player has `capacity` and `available` per faction resource (Industry, Military, Commerce, Government, Underworld) plus a neutral **generic** pool. Spending moves available to spent; capacity is not reduced by spending; unspent available does not carry over (Start S2 refreshes available to capacity). Generic starts at 0 capacity/available; generic capacity pays only generic cost portions, never colored pips. Starting resources: capacity 1 in primary faction, 0 in all others and generic, all available.

3.2 **Costs:** each cost has a generic amount payable by generic and/or any faction resource, plus colored pips each payable only by its own faction resource. An explicit payment must total exactly generic + pips (no underpay/overpay); colored pips are paid first from their factions in the default implementation choice. When multiple generic allocations are legal and a player must choose, the validated action protocol rejects an invalid payment without mutation. All costs are non-negative integers. No cost modifiers, discounts, surcharges, alternate costs, or temporary-resource costs at launch (reserved). See §10.5 for component costs.

3.3 **Processing (Accepted baseline P-01/P-14, I-51):** once during their Development Phase, the active player may process one **Unit** card from hand into their public face-up **Processing Zone** (displayed as Processed). Only Unit cards may be processed; tokens never. A processed mono-faction Unit grants **+1 capacity and +1 available** in its faction; a processed dual-faction Unit grants that in one chosen faction, permanent for that card until it leaves the Processing Zone. Processing is not playing/destroying/sacrificing and does not trigger destruction/sacrifice/leave-battlefield abilities. A processed card cannot be processed again or played from Processing by ordinary means. When a processed card leaves the Processing Zone by any effect, the owner loses exactly 1 capacity in the recorded faction, available clamps to the new capacity (never below 0), the processed marker clears, `processing_left` is emitted, and the card takes the destination/cleanup named by the effect (`reclaim_processed`/`move_from_processing`; `reclaim_processed` is authoring sugar, not a keyword). `unit_processed` is emitted only when a Unit card is moved from hand to Processing Zone by the process action or an explicit additional-processing effect; it is never emitted by recall/reclaim/other moves.

3.4 **Policy (Accepted D-14/G-R1):** reset alpha prints no net-positive capacity ramp or extra-processing cards; processing is the only uncapped capacity engine. Any future exception requires explicit designer approval, costs a card + real resources, and is capped at +1/turn. Capacity has no default maximum; resource/capacity/processing contents/spent-available are public.

---

## 4. Cards, zones, counters, statuses, tokens (delta over v0.1 §4)

### 4.1 Zones and card types (unchanged baseline)

- **Eight zones:** `deck`, `hand`, `battlefield`, `processing_zone`, `operation_zone`, `graveyard`, `exile`, `leader_zone`. No new zones; no Edict player-attached status entries at launch.
- **Five card types:** Leader, Unit, Infrastructure, Directive, Operation. No Order/instant type; no stack/priority. Doctrines are not cards and never enter a zone.
- A card is in exactly one zone or has left active play. Tokens exist only on the battlefield and cease to exist when they leave it.
- **Exile** remains a public face-up zone with the existing baseline rules (not destruction; tokens cease; exiled cards are not ordinary recovery targets). Legacy-only closed hooks (e.g., `exile_on_death`) remain legacy behavior; no new replacement framework at launch.

### 4.2 Leaving the battlefield (baseline + reset cleanup)

Destroyed/sacrificed/otherwise-leaving non-Leader non-token cards go to their owner's Graveyard unless an effect says otherwise. A Leader that would be destroyed or sacrificed goes to its leader's Leader Zone instead and its redeployment tax increases by **+2 generic** (§7.3). Tokens cease to exist when they leave the battlefield (never Graveyard/hand/exile). Sacrifice is not destruction (no destroy triggers; emits sacrifice events). Exiling is not destruction (no destroy triggers; no Leader tax). Card counters (including `+1/+1`) and named statuses (`pinned`) clear when a card changes zones; damage clears; summoned/committed state resets as defined by ZoneMover/derived-state rules.

### 4.3 Information and public state (baseline + reset)

Hands, deck order, and face-down Operation identities are hidden. Life, Debt, Ward, Command, Leverage, resources (including generic), battlefield, Processing Zone, Graveyards, Exile zones, number of set Operations, pending decision ownership/projections as specified, and public board state are public. `PlayerView` removes `seed` from every seat view, projects pending decisions only to their owner (non-owners see only decision id/kind/seat), and never projects resolution frames or opponent hidden zones. Hidden-zone filters/counts fail closed.

### 4.4 Card counters, statuses, and capability flags

- **`+1/+1` counter (`+1/+1`):** the only launch card counter, on Units/Leaders (tokens may carry counters). Each counter adds +1 power and +1 toughness to derived stats. `add_counter`/`remove_counter` emit `counter_added`/`counter_removed`; moving counters emits **`counter_moved` only** (never added/removed). Counters are removed when the card leaves the battlefield (`counter_removed{reason:"left_battlefield"}`); base stats are never mutated by reset content. Implemented and tested in **RESET-17B** (`src/core/counter_ops.gd`, `DerivedState`, `EffectExecutor`/`EffectTargeting`; `tests/unit/core/reset17b_tokens_counters_test.gd`, `tests/unit/core/zone_mover_derived_state_test.gd`). `move_counter` moves 1..N counters of one kind between two distinct friendly battlefield Units in one direction, never creates net counters, and rejects invalid/same/opposing targets.
- **Pinned (`pinned`):** the only launch named status, on a battlefield Unit or deployed Leader. A pinned card cannot be declared as attacker or blocker; it can still be targeted, damaged, destroyed, and may activate abilities, including exert-based abilities. Pin does not stack; re-pinning is a no-op (no extra event). It clears at its controller's next Start S5 (`status_removed{reason:"start_s5"}`) and whenever the card leaves the battlefield (`status_removed{reason:"left_battlefield"}`). Implemented and tested in RESET-17A (`src/core/library_hooks/status_hooks.gd`; `tests/unit/core/player_hooks_test.gd`, `zone_mover_derived_state_test.gd`).
- **Capability flags (closed four-flag vocabulary; engine expansion 2026-12-28):** intrinsic `capability_flags` may be authored on any Unit card, Leader, or token profile (source YAML `capability_flags`, schema-v2 `capability_flags`, compiled sorted list; token profiles still use the same field). The closed launch vocabulary is `cannot_block`, `must_attack`, `cannot_be_blocked`, and `must_be_blocked`; registry entries live in `data/content/effect-vocabulary.json` (`capability_flags`) and runtime evaluation is centralized in `src/core/capability_rules.gd` (`CapabilityRules`, declarative `modifiers` per flag + generic `action_denied`/`action_required`; **deny takes precedence over require for the same action**). `DerivedState`, combat validation, legal actions, AI scoring, and UI badges/preview all query `CapabilityRules`/`DerivedState` rather than checking hardcoded flag names ad hoc.
  - `cannot_block` — denies `block`: the card cannot be declared as a blocker (excluded from legal blockers; block declaration rejected as `INVALID_BLOCKER`).
  - `must_attack` — requires `attack`: if able ("if able" = on battlefield, ready, not summoning sick, not committed, not pinned, and at least one legal defending player exists), the card must be declared as an attacker in each of its controller's Combat Phases. Enforced in validation/legal actions (`MUST_ATTACK_REQUIRED`; forced attackers survive action caps; Combat cannot end while an able forced attacker exists) and AI attack selection; controller still chooses the target player.
  - `cannot_be_blocked` — denies `be_blocked`: no blocker may be assigned to this attacker. Block declarations targeting it are rejected with `UNBLOCKABLE_ATTACKER`; it is excluded from legal blocker-assignment targets; it deals damage as an unblocked attacker (full Power to defending player; Breakthrough adds nothing extra). `cannot_be_blocked` takes precedence over `must_be_blocked` (evasion wins; the `must_be_blocked` demand is ignored).
  - `must_be_blocked` — requires `be_blocked`: see §6.3 for deterministic multi-attacker forced-block semantics; unmet demand rejects block declarations/skips with `MUST_BE_BLOCKED_REQUIRED`.
  - Flags are intrinsic card/Leader/token capabilities, not removable statuses (Pin/status clearing never removes flags). Runtime `granted_capability_flags` is the extension seam for future grant/aura effects; static/aura grants are not authored in the live alpha pool yet. Flags are not keywords and do not alter the 13-keyword launch set. The live 65-card alpha pool uses only the existing Conscript token flags; new flags are available authoring primitives for future cards/curated mechanics.
  - Implementation/tests: `src/core/capability_rules.gd`, `src/core/derived_state.gd`, `src/core/combat_actions.gd`, `src/core/legal_actions.gd`, `src/ai/heuristic_combat.gd`, `src/ai/mechanics_scoring.gd`, `src/ai/launch_mechanics.gd`, `src/ui/card_presentation.gd`, `src/ui/combat_ui.gd`, `src/core/content_runtime.gd`, `tools/content_compile.py`, `tools/content_lint.py`, `data/schemas/{source,schema-v2}/{card,leader,token}.schema.json`, `src/sim/reset_hook_probes.gd`, `tests/unit/core/combat_capability_flags_test.gd`, `tests/unit/ui/combat_extension_ui_test.gd`, `tests/unit/ai/combat_extension_ai_test.gd`, `tools/tests/test_combat_and_decision_expansion.py`; `tests/unit/core/reset17b_tokens_counters_test.gd` retains the token-intrinsic baseline.
- No other named statuses or counters exist at launch (Suppression, Entrenched, Marked, Strained, Crewed, Exposed, Bounty, Build/Charge/Drill counters are cut/reserved).

### 4.5 Tokens (Accepted D-01/D-04; implemented and tested in RESET-17B)

Exactly two neutral token profiles in `data/generations/gen-01/tokens.json` (authored on the reset side as YAML source `data/generations/gen-01/source/tokens/citizen_token.yaml` / `conscript_token.yaml` and compiled into `compiled/dev/tokens.json`):

| Token id | Display name | Stats/rules | Flags |
| --- | --- | --- | --- |
| `citizen_token` | **Citizen** | 1/1 vanilla Unit token, neutral (no faction) | none |
| `conscript_token` | **Conscript** | 1/1 Unit token, neutral | `cannot_block`, `must_attack` |

Tokens are created by effects (`create_token`), are Unit permanents while on the battlefield, are not cards, and are not in any deck/hand/zone list except battlefield. Entry: a token enters **ready with summoning sickness** (may block immediately; cannot attack or be exerted on the turn created); no token enters attacking or committed at launch. Creation emits one `token_created` batch (profile, count, controller) and `permanent_entered_battlefield{reason:"token"}` per token. Tokens **never emit `unit_deployed`** and never trigger "enters from your hand"/`unit_processed`. Tokens cannot be processed (`CARD_NOT_PROCESSABLE`, excluded from legal process actions); on any leave-play path they vanish with no Graveyard/Exile entry event (launch-profile legacy exile marker suppressed; legacy custom tokens keep their historical marker path); they can be chosen for sacrifice (`unit_sacrificed` emitted, then cease to exist), can receive/move `+1/+1` counters, and can be destroyed (cease to exist; no Graveyard event). Tokens have no abilities/keywords by default and granting keywords to tokens is not used in launch alpha. Flavor names (Worker, Recruit, Informant, Agent, Clerk, Thug) are never rules names. Legacy tokens (`ind_worker_token`, `mil_recruit_token`) are archive-only. Implementation: `src/core/token_helper.gd`, `src/core/combat_actions.gd`, `src/core/legal_actions.gd`, `src/core/counter_ops.gd`, `src/sim/reset_hook_probes.gd`; tests `tests/unit/core/reset17b_tokens_counters_test.gd`, `tests/unit/architecture/reset17b_boundary_test.gd`, `tools/tests/test_reset17b_tokens_counters.py`.

---

## 5. Turn structure and timing (delta over v0.1 §5)

### 5.1 Phases (Accepted baseline P-05 + reset Start/End pipelines)

A turn has five phases in order: **Start → Draw → Development → Combat → End**. There is no stack and no general priority.

### 5.1a Canonical Start Phase pipeline S1–S9 (Accepted 2026-12-27; **no Edict step — D-11**)

| Step | Action | Events / notes |
| --- | --- | --- |
| **S1** | Start Phase begins. | `phase_started{phase:"start"}` |
| **S2** | **Refresh:** active player's resources refresh to capacity (available = capacity). | P-01 |
| **S3** | **Second-player initiative** (format config, D-08): if active player is the designated initiative seat and turns are within `second_player_bonus_capacity_turns`, add +1 temporary capacity and +1 available in their primary faction, tagged for expiry. | `resource_capacity_gained{source:"initiative"}`; removed End E3. |
| **S4** | **Per-turn reset:** reset processing/Doctrine shared once-per-turn allowances and reset the limits ledger for the new global turn; open the new turn's once-per-turn window. | `turn_started` is at S8, not S4. |
| **S5** | **Ready and clean:** all active player's battlefield cards become ready (committed→ready emits `unit_ready`); clear Pin (`status_removed{reason:"start_s5"}`); summoning sickness ends for cards that entered before this turn. | `unit_ready`, `status_removed` |
| **S6** | **Ward expiry:** remove all Ward from the active player. | `ward_expired` |
| **S7** | **Debt collection:** auto-pay up to available primary resources (1 per Debt, no prompt/underpay; generic/secondary never pay); each unpaid point = 1 `lose_life` (bypasses Ward); Debt persists with paid amount removed; elimination check; if active player is eliminated, turn ends before S8. | `debt_paid`, `debt_unpaid`, `life_lost{cause:"debt"}` |
| **S8** | **Start-of-turn triggers:** emit `turn_started` for the active player; queue and resolve start-of-turn triggers (including Assemble N) APNAP with player-chosen order. | `turn_started`; standard trigger batch rules. |
| **S9** | **Start Phase ends; Draw Phase begins.** | `phase_started{phase:"draw"}` |

**No Edict step exists at launch.** A reserved Edict step would insert after S7 only if a future designer-approved Edict module is built (`LEX §3.13`); it is not part of S1–S9, has no action, events, counters, or decision kind at launch. Design ordering rationale: S5 ready/pin/sickness before S6 Ward expiry before S7 Debt before S8 start triggers, so start triggers/actions see clean ready state and expired Ward never absorbs new-turn penalties.

### 5.1b Draw, Development, Combat

- **Draw:** active player draws one card (first player skips their first Draw); then draw-related triggers resolve. If configured, the initiative seat's first Draw may get the optional extra draw (`second_player_first_turn_extra_draw: 1`; default 0). Initiative does not otherwise change draws.
- **Development:** active player may take any number of Development actions in any order: process one Unit card (if allowance unused); deploy a Unit from hand; deploy their Leader from Leader Zone; play an Infrastructure from hand; play a Directive from hand; set an Operation face-down from hand; activate a permanent/Doctrine ability subject to costs/timing; end the phase. Exert is a cost inside abilities, not a standalone action; there is no `repeal_edict` action at launch.
- **Combat:** §6 below; if no attacks are possible/declared the phase ends.

### 5.1c Canonical End Phase E1–E5 (Accepted)

| Step | Action |
| --- | --- |
| **E1** | End-of-turn triggers queue and resolve (APNAP, player-chosen order). |
| **E2** | "Until end of turn" modifiers expire (including Mobilize/Collect/Vigil power changes and temporary stat modifiers). |
| **E3** | Remove temporary initiative bonus (capacity and remaining available clamp at 0 minimum). |
| **E4** | Damage clears from all surviving units/Leaders. |
| **E5** | Emit `turn_ended`; turn passes to the next living player. |

Elimination is checked after E1–E4 as needed; if the active player is eliminated, cleanup/advance follows §1.5.

### 5.2 Ready/committed, summoning sickness, Exert (Accepted baseline P-06 + D-05)

- Cards enter the battlefield **ready**. Attacking or blocking **commits** them. A committed card cannot attack or block until it becomes ready (Start S5 or effect); `unit_ready` is emitted only when a card transitions committed → ready.
- **Summoning sickness:** a Unit/Leader cannot attack and cannot pay a cost requiring it to commit/exert on the turn it entered under its controller's control; it may block normally. It ends at Start S5 of its controller's next turn.
- **Exert (D-05):** "exert" = commit that unit as a cost. Eligibility: battlefield permanent you control, Unit (or deployed Leader only when text says so), **ready**, not summoning sick; pinned units may exert. Committed cards cannot exert. Exerting sets committed and emits `unit_committed{reason:"exert"}`; it triggers no attack/block events. `unit_committed.reason` ∈ {`attack`, `block`, `exert`, `effect`}. `unit_exerted` is a compiler alias/filter only and is never emitted.
- Attacking and blocking commit; commit does not happen at declare time for non-attacking/non-blocking actions except via Exert/effect.

### 5.3 Timing, checkpoint, trigger order, legality (Accepted baseline P-05/P-10)

- **No stack/general priority:** active player takes Development actions one at a time; each action/effect/trigger resolves completely. Out-of-turn decisions happen only in declared windows: declaring blockers, resolving declared trigger windows, and explicit effects/decisions.
- **Resolution checkpoint:** after each effect or combat damage batch: (1) apply effect/damage; (2) destroy Units/Leaders with lethal damage or toughness ≤ 0 (Leaders replaced per §7); (3) check elimination/victory (stop if ended); (4) queue triggers generated by events and resolve in trigger order, running the checkpoint after each trigger.
- **Trigger order:** APNAP — active player's triggers first in any order chosen by that player, then other players in turn order; each player orders their own triggers. When a player has 2+ pending triggers at the APNAP front, that player chooses (`order_items` canonical decision or `order_triggers` legacy path); opponents see only that an ordering decision is pending, never hidden trigger sources.
- **Action legality:** only the appropriate player/phase/window; illegal actions rejected with no state change and stable error codes. Stale/duplicate/out-of-turn actions/decisions rejected without mutation.
- **Limits semantics:** once-per-turn = once per **global turn** (kept implementation semantics); a card meaning only the controller's turn says "once during your turn". Processing and Doctrine shared allowances remain separate keys in the limits ledger (§10.5). `per_turn` counts reset at Start S4; `per_game` persists.

---

## 6. Combat (P-06 baseline + D-10 reset extension)

### 6.1 Attackers and targets (Accepted baseline P-06)

During the Combat Phase the active player declares a subset of their ready, uncommitted, unpinned, non-summoning-sick Units and deployed Leaders as attackers. Cards with `must_attack` (e.g., Conscript tokens or any Unit/Leader authored with the flag) must be declared as attackers if able ("if able" per §4.4). Each attacker independently chooses a living opponent as target (FFA: any other living player; teams: any living opponent; teammates cannot be attacked). All attackers commit on declaration and cannot be withdrawn. If a `must_attack` card can legally attack, the "no attackers" pass is unavailable; a player with only forced attackers must declare them.

### 6.2 Attack-trigger window (baseline + canonical event names)

After attackers are declared and committed, queue and resolve attack triggers before blockers: `attack_declared` (army-level once per declaration), `unit_attacks` (once per declared attacker, with defending player), and `attacked` (once per defending player per declaration targeting them). `Assess N`, `Warrant N`, `Collect N`, `Extort N`, and attacked-trigger card text (e.g. Reprisal) resolve here. A `unit_attacks` trigger resolves even if its attacker is later blocked, removed, or destroyed this combat. Removing an attacker prevents its damage but does not undo commitment.

### 6.3 Blockers (Accepted baseline P-06)

Defending players in turn order declare blockers from their ready, uncommitted, unpinned Units/Leaders that lack `cannot_block`. Each blocker blocks exactly one attacker targeting its controller; any number of blockers may block the same attacker; declaring commits the blocker. Teammates cannot block for another player unless a card explicitly permits it. A defender with no legal blocker assigns none.

**Blocking capability flags (`cannot_be_blocked`, `must_be_blocked`):** these are intrinsic capability flags (§4.4), not keywords. A `cannot_be_blocked` attacker can never be assigned a blocker; attempting to assign one is rejected with `UNBLOCKABLE_ATTACKER`, legal blocker options exclude it, and it resolves as unblocked. `cannot_be_blocked` overrides `must_be_blocked` on the same attacker. For `must_be_blocked`, each defender's demand is computed deterministically when blockers are assigned: consider declarations targeting that defender in declaration order whose attacker has `must_be_blocked` and not `cannot_be_blocked`; let `B` be the number of that defender's legal blockers and `N` the number of such declared attackers. If `B > 0`, the first `min(B, N)` such attackers in declaration order each require at least one assigned blocker (if `B < N`, all legal blockers must be used to cover the earliest-declared attackers); if `B = 0`, no block is required and skipping is legal. A block declaration not covering every required attacker is rejected with `MUST_BE_BLOCKED_REQUIRED`; `skip_blocks` is rejected for that defender (and for attacker-side skip-all) whenever any pending defender has an unmet requirement. Legal block-action enumeration filters out invalid allocations, excludes `cannot_be_blocked` attackers from blocker targets, and always includes at least one deterministic covering assignment (greedy declaration-order / legal-blocker-order assignment) even when combination caps apply. Additional blockers may still be assigned to an already-covered attacker. A defender is never forced to assign an illegal blocker (only ready, uncommitted, unpinned Units/Leaders without `cannot_block` are legal blockers; summoning-sick cards may block). Teammates cannot be forced to block for another player. Implemented and tested 2026-12-28 (`tests/unit/core/combat_capability_flags_test.gd`, UI/AI expansion tests).

### 6.4 Block-trigger window (Accepted D-10, new narrow window; implemented and tested in RESET-17C)

Immediately after **all** defending players have declared blockers and **before combat damage is calculated**, queue and resolve all `unit_blocks`/`unit_blocked` triggers (APNAP; player-chosen order). Each blocker emits `unit_blocks` once (subject = blocker, context = blocked attacker); `unit_blocked` fires once per attacker with ≥1 blocker only if a card uses it. This window is where **Vigil N** applies −N power until end of turn. No stack, no priority passes, no new player decisions other than existing trigger-order choices. Multiple Vigil triggers stack additively (power may go below 0; damage floor 0). If the source has left play or the attacker is no longer attacking/on the battlefield at resolution, the trigger does nothing. Power changes apply to damage against every blocker and to Breakthrough excess; the modifier expires End E2. Vigil keys on `unit_blocks`, not "becomes blocked"; there is no Suppression status. Implementation: `src/core/combat_actions.gd` (block events when all defenders finish, `deferred_combat` block-trigger window, APNAP trigger ordering), `src/core/trigger_system.gd` (stable block-window sort, condition/event_filter, `promote_deferred_combat`), `src/core/combat_modifiers.gd` (`vigil_amount`, `event_attacker_id`/`attacker_is_attacking`), `src/core/effect_targeting.gd` + `src/core/ast_nodes*.gd` (implicit `event_attacker` targeting, fizzle if gone), `src/ui/combat_ui.gd` preview, `src/ai/mechanics_scoring.gd`/`src/ai/heuristic_bot.gd`, `src/sim/combat_extension_probes.gd`. Tests: `tests/unit/core/combat_extension_test.gd`, `tests/unit/ui/combat_extension_ui_test.gd`, `tests/unit/ai/combat_extension_ai_test.gd`, `tests/unit/sim/combat_extension_probe_test.gd`.

### 6.5 Combat damage (baseline P-06 + D-10 Breakthrough; implemented and tested in RESET-17C)

- All combat damage is calculated from final effective power/toughness (base + `+1/+1` counters + modifiers, after Vigil) and dealt simultaneously.
- **Unblocked attacker:** deals damage equal to its Power (minimum 0) to the defending player. Player damage is absorbed by Ward 1-for-1, then reduces life. Breakthrough does nothing extra when unblocked (full power already goes to the player).
- **Blocked attacker:** its controller orders its blockers (digital fallback: deterministic assignment order; explicit valid `attacker_orders` required when supplied). Lethal damage for a blocker = its Toughness minus damage already marked on it (minimum 0). The attacker must assign lethal to each blocker in order before assigning to the next; excess may normally go only to the last blocker, never the defending player, unless the attacker has Breakthrough.
- **Breakthrough N (blocked attacker only):** let `L` = sum of lethal damage for all blockers in order and `X = max(0, power − L)`. If `X > 0`, the attacker assigns `min(N, X)` damage to the defending player and the remaining `X − min(N, X)` as excess to the last blocker. Total assigned damage equals the attacker's non-negative power. **No choice/prompt:** the game applies the maximum allowed to the player. If `power ≤ L`, no damage reaches the player. Damage dealt to the player this way is ordinary damage (Ward absorbs; not `lose_life`). Cap is N per attacker per combat; final power after Vigil is used; 0/negative power gives 0. Lethal is computed with damage already marked this turn.
- Each blocker deals damage equal to its Power to the attacker it blocks, simultaneously and even if the blocker is destroyed by the same batch.
- A card deals damage equal to current Power to a minimum of 0 (negative Power deals 0); a card with Toughness ≤ 0 is destroyed at the next checkpoint and still deals its combat damage in the batch that destroys it.
- **No other combat keywords** at launch: first strike, deathtouch, double strike, extra combats, or new combat steps beyond the block-trigger window remain out. Evasion (`cannot_be_blocked`) and forced blocking (`must_be_blocked`) are supported as closed-vocabulary **capability flags** on Units/Leaders/tokens (§4.4/§6.3), not as new keywords; cards using them remain subject to the 13-keyword launch set.
- **Implementation (RESET-17C):** `src/core/combat_modifiers.gd::compute_attack_assignment` is the single deterministic blocked-attacker algorithm; `src/core/combat_actions.gd` (`_resolve_blocked`, `apply_resolve_combat`) applies it with final effective power after Vigil and adds Breakthrough player damage to the simultaneous player-damage batch through `EffectExecutor.apply_damage_to_player` (ordinary `damage_dealt{kind:"combat"}`, Ward absorbs 1-for-1, never `lose_life`; no prompt). `must_attack` forced attackers are enforced through `CombatActions.forced_attacker_ids` / `legal_actions.gd` (`MUST_ATTACK_REQUIRED`, caps cannot hide forced attackers). `src/ai/heuristic_bot.gd`/`mechanics_scoring.gd` account for Breakthrough lethal and Vigil reduction; `src/ui/combat_ui.gd::combat_preview` previews effective power/lethal/Breakthrough. Legacy golden replay hash is unchanged (`58ddd8f...`; no migration). Tests: `tests/unit/core/combat_extension_test.gd` (15 tests incl. multi-blocker lethal/marked damage, cap/excess, zero/negative floor, Vigil stack/order/fizzle/End E2, Ward path, multi-defender window, `must_attack`, keyword template execution), `tests/unit/ui/combat_extension_ui_test.gd`, `tests/unit/ai/combat_extension_ai_test.gd`, `tests/unit/sim/combat_extension_probe_test.gd`.

### 6.6 After damage, damage clearing (baseline)

Mark damage, then run the resolution checkpoint (§5.3). Destroyed non-Leader Units go to Graveyard; destroyed Leaders return to Leader Zone and increase redeployment tax (+2 generic; §7.3). Solve elimination/victory, then resolve triggers caused by combat. Damage on surviving units/Leaders remains until End E4, when it clears; damage does not persist across turns.

---

## 7. Leaders (baseline P-07 unchanged)

7.1 Exactly one Leader per player; begins in its owner's Leader Zone, not part of the deck. Leader and Doctrine are primary-faction only.

7.2 During their Development Phase a player may deploy their Leader from Leader Zone by paying its printed cost plus current redeployment tax; it enters ready but summoning sick (and may not exert that turn).

7.3 Redeployment tax starts at 0; each time the Leader is destroyed or sacrificed it returns to Leader Zone instead of Graveyard and the tax increases by **+2 generic** for the rest of the game (P-07 accepted override), added to its deployment cost each time. Exiling/blinking/returning does not increase the tax.

7.4 A deployed Leader is a unit for all purposes in combat (may attack/block/be targeted/destroyed). Destroying a Leader does not eliminate its controller or by itself cause life loss.

7.5 Leader abilities function only while on the battlefield unless text says otherwise; Leaders obey summoning sickness and Exert eligibility (deployed Leader may exert only when the ability/selector explicitly allows it).

---

## 8. Doctrines (flexible passive-first revision, designer-approved 2026-12-28; see live `GAME_RULES.md`)

8.1 A Doctrine is chosen pre-match from the player's primary faction. It is not a card, cannot be targeted or destroyed, and remains active while its owner is in the game. The designer-approved Model B revision supersedes the original mandatory static+activated P-08 wording: each Doctrine has at least one passive ability (static and/or triggered); an activated ability is optional.

8.2 Each Doctrine has one or more abilities defined in data using the closed ability model. Static passives apply continuously (including conditional auras via the shared condition evaluator); triggered passives trigger automatically when their event and condition are met through the general persistent-source trigger scan (limits marked at collection time to avoid recursion). A Doctrine may additionally have at most one bounded activated ability usable during its owner's Development Phase (or as stated), paying costs and obeying restrictions; passive-only Doctrines have no activation action and consume no activation allowance. Setup effects and static friendly-unit/leader `modify_stats` auras remain supported.

8.3 When present, the Doctrine activation allowance and Processing allowance remain separate shared once-per-turn allowances (`doctrine_activated` / `has_processed`), tracked through the limits ledger. Doctrines are not units and are not subject to summoning sickness unless stated.

---

## 9. Operations (baseline P-09 + designer clarification unchanged)

9.1 During Development a player may pay an Operation's cost and set it face-down in their Operation Zone; not revealed, not "played onto battlefield", does not resolve when set. Opponents see a face-down Operation exists but not its identity.

9.2 Each Operation has a machine-readable trigger condition and effect; the game checks conditions automatically at defined windows (turn start, attacked, deploy events, etc.). Setting does not resolve it; once set and condition met, it triggers and resolves automatically without manual activation.

9.3 On trigger, reveal and resolve the effect, then move to Graveyard. A triggered Operation with no legal resolution does not resolve as an effect; the trigger attempt is consumed and the card goes to Graveyard (implementation explicit). A set Operation removed without resolving goes to Graveyard unless an effect says otherwise. Trigger order follows §5.3/§10.7.

9.4 Operations are optional design space: decks with no Operations must remain fully playable; Operations are not required for basic interaction.

---

## 10. Effects, costs, counters, decisions, and events

### 10.1 Playing cards and targets (baseline)

Cards are played by paying costs and moving to the appropriate zone/state (Unit/Leader enters ready with summoning sickness; Infrastructure enters battlefield; Directive resolves then goes to Graveyard; Operation sets face-down). Targets are chosen before cost payment as specified by the engine/action protocol; if no legal targets exist the action is illegal unless text says otherwise. Illegal target on resolution is ignored; if all targets illegal the effect does nothing; no-target effects still resolve. No hidden-zone targeting by identity unless explicitly permitted (not at launch). All costs are non-negative integers.

### 10.2 Target scopes, selectors, conditions, FFA defaults (Accepted RESET-11 schema v2)

Abilities declare **named selector slots** (`selectors: {slot: {zone, controller, kinds, filters, count, min, optional, all, chooser}}`) referenced by effects; one shared `SelectorResolver`/`ExpressionEvaluator` serves effects, triggers, static auras, legal actions, and UI option lists. Closed launch controller relations: `self`, `friendly`, `opposing`, `any`, `owner`, `event_subject`, `defending_player`, `attacking_player`, `active_player`, `target_player`; player scope tokens include `target_opponent`, `each_opponent`. Launch filters/predicates include `power_lte`, `power_gte`, `toughness_lte`, `toughness_gte`, `has_counter`, `player_counter_gte`, `unit_count_gte`, `is_token`, `is_ready`, `is_committed`, `is_summoning_sick`, `is_attacking`, `is_blocking`, `has_status`, `has_keyword`, `entered_this_turn`, `faction_any`, `subtype_any`, `can_block` (battlefield Unit/Leader that can currently be declared as a blocker: ready, uncommitted, unpinned, lacks `cannot_block`; summoning sickness is irrelevant), and `can_attack` (battlefield Unit/Leader that can currently be declared as an attacker: ready, uncommitted, unpinned, not summoning sick) (plus legacy compatibility `other`; `cost_lte` reserved/fail-closed). `can_block`/`can_attack` enable data-only conditions such as "if the defending player has no blockers" (`count` of selector `{controller: defending_player, zone: battlefield, kinds: [unit, leader], filters: [can_block]}` equals 0) and "if you control no other units" (`count` of friendly battlefield Units with filter `other` equals 0); no per-card condition code is added. Expression operators cover comparisons, `all`/`any`/`not`, `count`, `ref`, `card_kind`, `event_field` and predicates. Stat comparisons use current effective values at the moment specified (e.g., Warrant at resolution; lethal at damage assignment).

**Hidden information:** filters/counts never read opponent hidden zones (hand/deck/face-down Operations) and fail closed. Launch has no private look/search; decisions use own hand and public zones.

**Player scope defaults (Accepted D-15):** recurring Debt/life-loss/drain defaults to `defending_player` or `target_opponent`. `each_opponent` is allowed only for explicit, bounded once-per-turn/one-shot effects, never on per-attack triggers or repeated start-of-turn pings. Teammates are never hit/helped unless explicitly stated.

**Card text ↔ op alignment (content lint):** "deals N damage" compiles to `deal_damage`; "loses N life" compiles to `lose_life`; "gains N Debt"/"gain N Ward"/"gain N Command/Leverage" compiles to `add_counter`; "Spend N Command/Leverage" as a cost compiles to `spend_counter`. Retired/alias names are banned from reset text. Global effects state per-player vs per-permanent behavior; `all: true`/`for_each` iterates deterministically by seat/instance order.

### 10.3 Life, damage, and `lose_life` (Accepted D-03)

- **Damage to a player:** combat or effect damage is absorbed by Ward 1-for-1 first; remainder reduces life; emit `damage_dealt{kind:"combat"|"effect"}` and `ward_absorbed` as applicable.
- **Damage to a unit/Leader:** marks damage on that card; never consults Ward; lethal = toughness minus marked damage; destroyed at next checkpoint. Damage to a player is not dealt to units unless effect says so.
- **Lose N life:** not damage; bypasses Ward and Shield; directly reduces life (floor 0); emits `life_lost{seat, amount, cause}` with launch causes `debt`, `effect`, `cost` (`edict` is reserved only for the deferred Edicts module and is never emitted at launch). It triggers the immediate elimination checkpoint. Effect ops `lose_life` support player selectors and `each`; targetless legacy use remains controller-only. `gain_life` exists but reset alpha baseline does not add life gain to Industry/Commerce/Underworld (content policy).
- **Elimination:** player at 0 or less life eliminated at next checkpoint; empty-deck draw eliminates (not damage). See §1.3/§1.6.

### 10.4 Player counters and currencies (Accepted D-02/D-03/D-04; implemented and tested in RESET-17A/17B)

All are public player counters stored in the canonical `player.counters` map (legacy scalar aliases exist for archived compatibility only). They are not resources, not damage, and not life. They start at 0; caps/overflow logging live in data/config and overflow is logged rather than converted to other effects.

| Counter (id) | Cap | Add / overflow | Expiry / persistence | Events |
| --- | ---: | --- | --- | --- |
| **Debt** (`debt`) | 3 | `add_counter`/debt adds up to cap; excess ignored and logged `debt_overflow` (never life loss); self-Debt legal when directed at self | Persists until paid. At Start S7 active player auto-pays `min(Debt, available primary)` (1 primary resource per Debt; no prompt, no underpay; generic/secondary cannot pay). Each unpaid point = 1 `lose_life` (bypasses Ward). Paid amount reduces Debt; unpaid persists. Elimination removes Debt. | `counter_added` + `debt_added`; S7 `debt_paid`/`debt_unpaid` (at most one each per payer per S7; both on partial); `life_lost{cause:"debt"}`; card-driven payment `debt_paid{cause:"effect"}` via `remove_counter` |
| **Ward** (`ward`) | none | `add_counter`/gain Ward accumulates; multiple gains add; player-level only | Expires fully at **Start S6 of the warded player's next turn** (before S7 Debt and S8 start triggers); never absorbs `lose_life` or damage to units/Leaders; not Shield | `counter_added` on gain; `ward_absorbed` (then damage event) on absorption; `ward_expired` |
| **Command** (`command`) | 5 | Gain via `Command N` or explicit effects; excess ignored and logged (overflow field on `counter_added`) | Persists across turns; never expires; not a resource; spent only via `spend_counter{command, N}` cost (exact full amount, no partial, resources never substitute) | `counter_added`; `counter_removed{reason:"cost"}` |
| **Leverage** (`leverage`) | 6 | Gain via `Extort N` or explicit effects; excess ignored/logged `leverage_overflow` | Persists across turns; never expires; never a synonym for Debt; spent via `spend_counter{leverage, N}` cost (exact full amount; no variable "spend all" at launch) | `counter_added`; `leverage_overflow`; `counter_removed{reason:"cost"}` |

**Legacy Shield:** retired from reset content; legacy `shield` behavior remains isolated in legacy mode only (never in reset state; if both somehow existed, Ward absorbs before legacy Shield as an engine safeguard). **Mandate** is cut (reserved only).

### 10.5 Costs and limits (Accepted D-04/D-05; implemented and tested in RESET-14/17A/17B)

**Launch cost components (closed list, 8):**

| Component | Rule |
| --- | --- |
| `resources` | Generic + colored pips exact payment (§3.2); generic pool only generic, colored pips need matching faction; multiple components merge. |
| `commit` (= **Exert**, compiler alias `exert`) | Commit a battlefield Unit controlled by payer (deployed Leader only if source/selector explicitly allows), ready, not committed, not summoning sick; pinned may exert; tokens follow Unit rules (sick cannot exert; once eligible may). Sets `ready=false`, `committed=true`, emits `unit_committed{reason:"exert"}`, no attack/block events. |
| `sacrifice` | Selected friendly battlefield permanent; uses non-destruction sacrifice path (emits `unit_sacrificed`/`permanent_sacrificed`/`leader_sacrificed`; token vanishes; Leader to Leader Zone +2 tax). |
| `discard` | Selected card from own hand (the card being played excluded from its own discard cost); to Graveyard; emits `card_discarded{reason:"cost"}` and `card_entered_graveyard`. |
| `exile` | Selected card matching selector from own/public zones; battlefield/graveyard via exile helper; emits `card_exiled{reason:"cost"}`. |
| `lose_life` | Controller only; not damage, bypasses Ward; emits `life_lost{cause:"cost"}`; lethal payment (`life <= amount`) is illegal (Implementation choice non-suicide default). |
| `spend_counter` | Only launch spendable player counters `command`/`leverage`; exact full amount, no partial payment, resources never substitute; emits `counter_removed{reason:"cost"}`. Debt/Ward/unknown counters are invalid cost definitions. |
| `remove_counter` | Card-scoped counter (`+1/+1` at launch) on a battlefield Unit/Leader; exact amount; emits `counter_removed{reason:"cost"}`. |

- **Atomic payment:** validation never mutates; the complete multi-component plan is validated before any component is applied; any unpayable component rejects the whole payment/action with no state change. Stable error codes include `INVALID_COST`, `CANNOT_PAY_COST`, `COST_CHOICE_REQUIRED` (resources keep `INSUFFICIENT_RESOURCES`/`INVALID_PAYMENT`).
- **No cost modifiers:** discounts/surcharges/alternate/additional-cost modifiers/temporary-resource costs are not implemented and rejected (`INVALID_COST`); `scrap` resolves only to canonical `sacrifice` alias.
- **Optional triggered costs:** `may` carries all dependent "if you do" effects in its `then` block; optional trigger with a cost offers one `pay_cost` decision at resolution only when affordable and legal; declining/unaffordable pays nothing, consumes no limit, and leaves state unchanged; zero-legal optional auto-declines without prompt. `CostManager.pay_cost_offer`/`pay_trigger_cost` are implemented and tested (`tests/unit/core/cost_manager_test.gd::test_triggered_limits_and_optional_pay_cost_interface`; `tests/unit/core/slice_engine_fixes_test.gd`; `tests/unit/core/decision_dense_runtime_test.gd`). The `may`/`pay_cost` path supports both legacy resource-map costs and full component-array costs (`resources`, `commit`/Exert, `sacrifice`, `discard`, `exile`, `lose_life`, `spend_counter`, `remove_counter`) on ordinary Units, Directives, Operations, Infrastructure, and triggered/activated abilities; declines/unaffordable costs pay nothing and consume no limit.
- **Limits ledger:** shape `{per_turn, per_game, scope}` with scopes `source` (source/ability key), `player` (seat), `shared` (shared key, e.g. processing/Doctrine allowances). `per_turn` counts reset at Start S4 of each global turn and entries store turn number; `per_game` counts persist for the match. Legacy `once_per_turn: true` is accepted as shorthand for `per_turn: 1` and maps to legacy per-card usage markers. Processing and Doctrine allowances stay separate shared once-per-turn allowances. Clone/serialize/hash preserve the ledger deterministically.

### 10.6 Decision protocol and bounded AST (Accepted RESET-15; implemented and tested)

- **Canonical protocol:** at most one active pending decision plus serializable plain-data resolution frames (no closures). `answer_decision` (or typed hot-path combat/trigger-order actions) is the only way to answer; own-seat decisions only; stale/duplicate/out-of-turn/malformed answers rejected with stable error codes and no mutation (`NO_PENDING_DECISION`, `DECISION_STALE`, `DECISION_ALREADY_ANSWERED`, `NOT_DECISION_CONTROLLER`, `INVALID_DECISION_RESPONSE`, `PENDING_DECISION`, `DUPLICATE_ACTION_ID`).
- **Launch decision kinds (6):** `choose_cards` (own hand or public zones, min/max), `choose_mode`, `choose_targets`, `confirm`, `pay_cost`, `order_items`. No `distribute`, `offer`, opponent-seat decision, hidden-zone choice, or Edict/repeal decision at launch. No `resolve_debt` action (S7 automatic).
- **Auto-resolution:** mandatory decision with exactly one legal option auto-resolves (logged `decision_resolved{auto:true}`); optional with zero legal options auto-declines silently; mandatory with zero options auto-fails/skips; optional with legal options prompts (one-option optional prompts only when declining is meaningful). Trivial no-choice effects never prompt.
- **Bounded AST nodes (5 launch):** `if` (condition/then/else), `may` (then + optional cost; contains all dependent effects), `choose_one` (modes, resolution-time; illegal modes excluded; 1 auto-selects, 0 skips, 2 prompts `choose_mode`), `for_each` (deterministic snapshot iteration by seat/instance order), `choose` (own hand/public zones; binds chosen targets). `schedule` is not built (no launch card requires it). Nesting depth and mode bounds are validated (depth 8, choose_one max 2 modes; nodes require their closed fields: `if` condition+then, `may` then, `choose_one` 1–2 modes each with non-empty effects, `for_each` selector+body, `choose` selector) in source schema, compiler (`INVALID_AST_NODE`), schema-v2, and runtime `AstNodes`; atomic effects execute through closed `EffectExecutor` handlers. `target_from` (`for_each_item`, `chosen`, event bindings) satisfies the target requirement for a selector-less effect inside AST bodies. These nodes and all 8 cost components compose on ordinary cards of any type; compiler-generated rules text covers them deterministically (with hand-authored `rules_text` still allowed).
- **PlayerView projection:** owner sees decision/options/legal responses; non-owners see only `{decision_id, kind, seat}`; resolution frames/seed never projected. Prompt-budget targets remain Proposed/tuning: no >2 chained mandatory decisions; ≤2 modes/≤3 selectors per ability; extra prompts target ≤1.5/player-turn (review >3.0).
- **UI/AI:** generic modal/AI defaults exist for every decision kind; owner-only; AI uses `PlayerView` + legal actions only. UI never computes rules.

### 10.7 State-based cleanup and trigger rules

After every effect/combat batch apply the resolution checkpoint (§5.3). Trigger collection is one event per change (not per target); a destroyed non-token unit emits both `unit_destroyed` and `card_entered_graveyard` (documented double); `debt_unpaid` additionally emits `life_lost{cause:"debt"}` and does not double-fire triggers; `counter_moved` never emits added/removed; re-entrant triggers resolve at the next checkpoint; simultaneous triggers from one event are queued once per event instance. Deterministic ordering by fixed seat/instance order; APNAP; player-chosen within-seat order.

### 10.8 Canonical events summary (Accepted RESET-13; reference `CANONICAL_LEXICON.md` §3.12)

Every event payload uses `event_id`, `type`, `actor_seat`, `subject` (affected card instance id or seat), `source` (causing card instance or null), `controller`, `amount`, `context{}`, `turn`, `phase`. Compiler aliases resolve only at compile time and are never emitted or printed.

| Group | Canonical launch events | Notes |
| --- | --- | --- |
| Turn / phase | `turn_started`, `turn_ended`, `phase_started`, `phase_ended` | `turn_started` at S8 |
| Play / zone | `unit_deployed`, `infrastructure_deployed`, `leader_deployed`, `permanent_entered_battlefield` (with `reason`: `deploy_from_hand`, `token`, `reanimate`, `blink`, `return`, `play_infrastructure`, `leader_deploy`), `token_created`, `card_played`, `ability_activated`, `card_drawn`, `card_discarded`, `card_entered_graveyard`, `card_exiled`, `unit_processed`, `processing_left`, `card_revealed`, `deck_shuffled` | `unit_deployed` is Unit card from hand only (not tokens/Leader/reanimation/blink/return) |
| Combat | `attack_declared`, `unit_attacks`, `attacked`, `unit_blocks`, `unit_blocked` (emit only if a card uses it), `damage_dealt` (`kind: combat|effect`) | Attack triggers before blockers; block triggers in block-trigger window |
| Life / prevention | `life_lost` (`cause: debt|effect|cost`; `edict` reserved never emitted), `life_gained`, `ward_absorbed`, `ward_expired` | `lose_life` bypasses Ward |
| Counters / status / readiness | `counter_added`, `counter_removed`, `counter_moved`, `status_added`, `status_removed`, `unit_committed` (`reason: attack|block|exert|effect`), `unit_ready` | `counter_moved` only for moves; `unit_exerted` alias only |
| Resources | `resource_capacity_gained`, `resource_spent` | includes initiative & processing capacity events |
| Debt | `debt_added`, `debt_paid`, `debt_unpaid` (+ overflow `debt_overflow`, `leverage_overflow` log events) | at most one paid/unpaid per payer per S7 |
| Destruction / sacrifice | `unit_destroyed`, `permanent_destroyed`, `leader_destroyed`, `unit_sacrificed`, `permanent_sacrificed`, `leader_sacrificed` | destruction snapshots abilities before leave; sacrifice is not destruction |
| Operations | `operation_triggered`, `operation_resolved` | auto trigger/resolve |
| Decisions (log-only) | `decision_requested`, `decision_resolved` | non-triggerable; no hidden option identities |
| Match | `player_eliminated`, `game_ended` | lifecycle |
| **Edicts — reserved only (D-11; NOT emitted at launch)** | `edict_created`, `edict_complied`, `edict_defied`, `edict_removed` | reserved expansion module only; reasons `repealed`/`issuer_left`/`eliminated` |

Every launch event has a canonical emitter, probe, and test; log-only events need emitter + test; no dead enum values. Key compiler aliases (non-exhaustive): `card_processed → unit_processed`, `card_left_processing → processing_left`, `this_attacks → unit_attacks`, `blocks`/`this_blocks → unit_blocks`, `becomes_blocked`/`unit_becomes_blocked → unit_blocked`, `combat_damage_dealt`/`unit_deals_combat_damage` → `damage_dealt{kind:"combat"}`, `counter_changed`/`leverage_spent`/`gain_command`/`spend_command`/`gain_ward`/`gain_leverage`/`spend_leverage` → generic counter events, `shield_absorbed`/`shield_expired` legacy only, `debt_collected` → `debt_paid`/`debt_unpaid`, `unit_exerted → unit_committed{reason:"exert"}`, `edict_repealed → edict_removed{reason:"repealed"}` (reserved only).

### 10.9 Keywords (Accepted D-01; templates RESET-16; runtime hooks per §10.11)

**Conventions:** all 13 keywords are **ownerless** (data has `id`, `display_name`, `params`, `abilities`, optional `origin` catalog metadata; no `faction` field/ownership validation/quota; any faction may use any keyword). Allowed on **Unit cards** in reset alpha (Leader/Infrastructure keyword usage is not part of alpha; hand-author ordinary abilities there). `N` is a bounded positive integer per template validated at compile time; no free-text/nested/keyword-granting parameters. Default max **1 keyword/card**; **2 keywords** only with explicit batch approval (≤2 cards/faction, never 3). Keywords never nest or grant other keywords at launch. Keyword references compile in one place (compiler) into literal schema-v2 `AbilitySpec` abilities; schema-v2 runtime consumes compiled literal abilities (no runtime keyword interpreter for new-schema literal content; legacy v1/legacy compiled v2 keeps old runtime expansion for archive parity).

**Canonical quick reference — exact reminder text and rulings from `CANONICAL_LEXICON.md` §4 (source of truth for full definitions):**

| # | Keyword (id) | Reminder text (exact) | `N` bounds | Trigger / effect summary | Flagship / cross |
| ---: | --- | --- | --- | --- | --- |
| 1 | **Muster N** (`muster`) | *Muster N (When this unit enters from your hand, create N 1/1 Citizen tokens.)* | 1–2 | `unit_deployed` self; `create_token(citizen_token, N)`. Once per enter-from-hand; tokens never retrigger; blink/return/reanimate do not retrigger; tokens can block immediately, can't attack/exert this turn. | Government / ≥1 non-Government |
| 2 | **Assess N** (`assess`) | *Assess N (Whenever this unit attacks, the defending player gains N Debt.)* | 1–2 (elite max 3 on `tier_3`) | `unit_attacks` self; `add_counter(debt, N)` on defending player (clamped cap 3; overflow logged, no life-loss conversion); resolves before blockers even if attacker later blocked/destroyed; each attacker uses its own target; no "each opponent". | Government / 1–2 Commerce (absorbs Toll) |
| 3 | **Warrant N** (`warrant`) | *Warrant N (Whenever this unit attacks, you may pin target opposing unit with power N or less.)* | 1–3 | `unit_attacks` self, optional `may`; target one opposing unit/deployed Leader with effective power ≤ N at resolution; `add_status(pinned)`; auto-skips with no legal target (no prompt); resolves before blockers so pinned unit cannot block this combat; pin doesn't stop abilities/exert; no stacking/lock across victim's turn. | Government / optional ≥1 off-faction |
| 4 | **Command N** (`command`) | *Command N (When this unit enters from your hand, gain N Command.)* | 1–2 | `unit_deployed` self (cards from hand only; not tokens/blink/reanimate/Leader); `add_counter(command, N)` on controller; cap 5; overflow ignored/logged; persists; spending is separate `spend_counter` cost. | Military / ≥1 non-Military sink/generator |
| 5 | **Vigil N** (`vigil`) | *Vigil N (When this unit blocks, the blocked attacker gets −N power until end of turn.)* | 1–2 | `unit_blocks` self; `modify_stats` power −N/+0 until end of turn on blocked attacker; resolves in block-trigger window after all blockers declared, before damage; stacks; power may go below 0 (damage floor 0); applies to all blockers and Breakthrough; fizzles if source left/attacker no longer attacking; expires End E2; no Suppression status; not "becomes blocked"; blocking already committed blocker. | Military / optional 1 off-faction |
| 6 | **Breakthrough N** (`breakthrough`) | *Breakthrough N (When this unit is blocked, up to N excess combat damage beyond lethal damage for its blockers is dealt to the defending player.)* | 1–2 (elite max 3 on `tier_3`) | Static combat capability at damage assignment; no trigger/prompt. Lethal-first to ordered blockers; `L` = sum lethal, `X = max(0, power − L)`; `min(N, X)` to defending player, remaining excess to last blocker; total = non-negative power; unblocked does nothing special; Ward absorbs; cap N per attacker per combat; final effective power after Vigil; 0/negative power → 0; blocked only. | Military / 1–2 Industry |
| 7 | **Mobilize N** (`mobilize`) | *Mobilize N (Whenever you process a Unit card, this unit gets +N/+0 until end of turn.)* | 1–2 | `unit_processed` with `actor_seat == controller`; `modify_stats(self, +N/+0, until_end_of_turn)`; only process action/extra-processing hand→Processing move, never reclaim/recall/return; every Mobilize unit triggers on each own processed card; works while summoning sick; fizzles if source left; expires End E2. | Military / ≥1 Commerce or Industry |
| 8 | **Assemble N** (`assemble`) | *Assemble N (At the start of your turn, you may exert this unit. If you do, create N 1/1 Citizen tokens.)* | 1–2 | `turn_started` with `active_seat == controller`; optional `may` cost `commit(self)`; on pay `create_token(citizen_token, N)`. Fires at Start S8 after S5 readying/sickness expiry (unit deployed last turn may assemble; deployed this turn has no trigger); exert eligibility per §5.2 (pinned may exert; committed/sick cannot); declining leaves unit ready; tokens enter sick (can block, cannot attack/exert); tokens never `unit_deployed`; two Assemble sources trigger independently; optional token-enter-committed variant is reserved designer-approved tuning only. | Industry / optional 1 off-faction |
| 9 | **Refit N** (`refit`) | *Refit N (When this unit enters from your hand, you may move up to N +1/+1 counters between this unit and one other friendly unit.)* | 1–2 | `unit_deployed` self; optional `may`; choose source/destination among this unit and one other friendly unit (tokens allowed); move 1..min(N, source counters) in one direction; emits `counter_moved` only (never added/removed); no prompt if no legal pair/counters; counters still leave with card on zone change; blink/return redeploy triggers only if deployed from hand; bounced counters are lost before redeploy. | Industry / ≥1 off-faction |
| 10 | **Collect N** (`collect`) | *Collect N (Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn.)* | 1–3 | `unit_attacks` self; condition `defending player Debt ≥ 1` evaluated at trigger resolution; `modify_stats(self, +N/+0, until_end_of_turn)`; owner may order Assess before Collect in same combat; blocking doesn't stop trigger/condition; multiple stacks; no toughness bonus; expires End E2. | Commerce / optional 1 Government or Underworld |
| 11 | **Buyout N** (`buyout`) | *Buyout N (When this unit enters from your hand, you may sacrifice another friendly unit. If you do, put N +1/+1 counters on this unit.)* | 1–2 | `unit_deployed` self; optional `may` with cost `sacrifice(other friendly unit)` (not this unit; token allowed; non-unit permanent not legal), then `add_counter(+1/+1, N, self)`; sacrifice is not destruction (token vanishes, real unit to Graveyard, `unit_sacrificed` only, no destroy triggers); auto-skip if no other friendly unit; can sacrifice summoning-sick/committed/pinned unit; counters emit `counter_added`; counters leave if this unit leaves battlefield. | Commerce / ≥1 Industry |
| 12 | **Extort N** (`extort`) | *Extort N (Whenever this unit attacks, gain N Leverage.)* | 1–2 | `unit_attacks` self; `add_counter(leverage, N)` controller; cap 6 (overflow logged `leverage_overflow`); resolves on declaration before blockers even if blocked/destroyed; each Extort unit triggers separately; no gain on block/damage; Leverage never decays; extra combats none. | Underworld / ≥1 Commerce |
| 13 | **Fallback N** (`fallback`) | *Fallback N (When this unit is destroyed, create N 1/1 Citizen tokens.)* | 1–2 | `unit_destroyed` with filter `subject == source AND not is_token(source)`; snapshot ability before leave, `resolve_after_leave: true`; `create_token(citizen_token, N, controller=owner)`; triggers only on destroyed (lethal damage/destroy effect, incl. combat & toughness ≤0), never sacrifice/exile/return/processing/prevented; tokens enter ready sick; fallback never on tokens; fizzle if controller eliminated or game ended; no tokens if no legal source/game ended. | Underworld / optional 1 off-faction |

**Non-keyword card-text templates (canonical allowed text, NOT in `keywords.json`):**

| Template | Canonical text pattern | Mechanics / notes |
| --- | --- | --- |
| **Conscript** (retired keyword name) | "When this unit enters from your hand, create N 1/1 Conscript tokens." | `unit_deployed` self + `create_token(conscript_token, N)`; Military 2–3 cards; uses flagged token profile; never registered as keyword `conscript`. |
| **Reprisal** (former keyword) | "Whenever an opponent attacks you, that player gains N Debt and you gain N Ward." (once per attacking opponent per combat) | `attacked` per-attacking-player trigger + Debt + Ward; Government 1–2 cards; Ward remains mechanic; keyword promotion reserved. |
| **Standing Racket** (former Racket N) | "At the start of your turn, if you have N or more Leverage, create a 1/1 Citizen token." | `turn_started` + counter condition + token; ≤1–2 Underworld cards; keyword reserved. |
| **Foreclosure** | "Destroy target opposing unit whose controller has 3 or more Debt." (or committed variant) | target filter `player_counter_gte(controller, debt, 3)` + destroy; 1–2 Commerce cards/Doctrine; not a keyword. |
| **Tax/Drain text** | "Target opponent loses N life." / "Each opponent loses N life." | `lose_life` only, never `deal_damage`; recurring each-opponent capped per D-15. |
| **+1/+1 growth text** | "Put N +1/+1 counters on this unit." | `add_counter`; no "permanently gets +N/+N" text in reset cards. |

### 10.10 Edicts expressly reserved/deferred (D-11) and reserved subsystems

- **Edicts (RESET-21) are deferred to post-alpha expansion and are NOT launch.** There is no Edict Start step (Start is S1–S9; a reserved Edict step would insert after S7 only if a future designer-approved module is built), no `repeal_edict` action, no player-attached Edict list/status entries, no Edict definitions/content, no `issue_edict` hook, no `edict_*` emitted events, no launch `edict` `life_lost` cause, and no Edict compliance telemetry. The historical spec in `CANONICAL_LEXICON.md` §3.13 is retained unchanged as a reserved expansion specification only; any future Edict work requires new designer approval, a registry PR, engine/tests/probe/cost weight/AI/UI work, and G-R2/G-R6 compliance (cut something of comparable weight). Government's launch identity is carried by Muster/Assess/Warrant, Ward/Debt/Exert, Reprisal card text, and one-shot "law" Directives.
- **Hard no-launch capability list (G-R6/LEX §7):** attachments/attached tokens; new zones (Reserve/Stockpile/Works/Market/Escrow/Stash or any 9th zone); general replacement/prevention/"instead" framework (library hooks only); cost modifiers/discounts/surcharges/alternate/additional costs; temporary resources/Credit/Borrow; private top-deck look/search/reorder; opponent-seat/opponent-pay decisions (`demand`/`offer`); hidden-zone choices beyond own-hand discard; Mandate or third currency; Shield; named statuses beyond `pinned`; counters beyond player Debt/Ward/Command/Leverage and card `+1/+1`; keywords beyond the 13; evasion/taunt/must-block/first-strike/deathtouch/double-strike/extra-combat suite; `each opponent` per-attack triggers; variable "spend all" counter effects; token promotion/transform/tokens entering attacking or committed; combat changes beyond Breakthrough + block-trigger window; stack/priority/Order card type; mulligan; alternate win conditions; capacity ramp/extra-processing cards without explicit designer exception.
- **Reserved names:** legacy keyword names/ids and cut/reserved names in `CANONICAL_LEXICON.md` §2.5 are never reused in reset content. Compiler aliases stay compiler-only and are never printed or emitted.

### 10.11 Implementation status of reset vocabulary hooks (synced after RESET-17B/17C; see traceability)

- **Implemented and tested (all launch engine hooks merged on `main`):**
  - **RESET-17A:** player counters Debt/Ward/Command/Leverage, Pin, `lose_life`/damage split, `add_counter`/`remove_counter`/`add_status` (player/status holes), Start S1–S9/End E3, format config (`src/core/library_hooks/*`, `src/sim/scenario_probe_hooks.gd`; `tests/unit/core/player_hooks_test.gd`).
  - **RESET-17B:** launch token profiles (`citizen_token`, `conscript_token`; source YAML + compiled dev tokens), token ETB/never-`unit_deployed`/no-`unit_processed`/vanish-on-leave, capability flags `cannot_block`/`must_attack` enforced in combat/legal actions/AI (`MUST_ATTACK_REQUIRED`, forced attackers survive caps), `+1/+1` card counters with derived P/T and zone cleanup, generic `add_counter`/`remove_counter` for card/player counters, `move_counter` (`counter_moved` only; `src/core/counter_ops.gd`, `token_helper.gd`, `derived_state.gd`, `combat_actions.gd`, `legal_actions.gd`, `effect_executor.gd`, `effect_targeting.gd`, `ast_nodes*.gd`, `content_runtime.gd`, `engine.gd`, `src/ai/heuristic_bot.gd`, `src/sim/reset_hook_probes.gd`; `tests/unit/core/reset17b_tokens_counters_test.gd`, `tests/unit/architecture/reset17b_boundary_test.gd`, `tools/tests/test_reset17b_tokens_counters.py`). Registry 0.9.0 marks token profiles, flags, `+1/+1`, and `add/remove/move_counter` implemented.
  - **RESET-17C:** Breakthrough N damage assignment (`src/core/combat_modifiers.gd::compute_attack_assignment`) and block-trigger window/Vigil (`src/core/combat_actions.gd`, `trigger_system.gd`, `engine.gd`, `content_runtime.gd`, `effect_targeting.gd`, `ast_nodes*.gd`, `src/ui/combat_ui.gd`, `src/ai/mechanics_scoring.gd`/`heuristic_bot.gd`, `src/sim/combat_extension_probes.gd`; `tests/unit/core/combat_extension_test.gd`, `tests/unit/ui/combat_extension_ui_test.gd`, `tests/unit/ai/combat_extension_ai_test.gd`, `tests/unit/sim/combat_extension_probe_test.gd`). Breakthrough player damage enters the canonical `EffectExecutor.apply_damage_to_player` path so Ward absorbs it; legacy replay hash unchanged.
  - **Also merged:** 8 cost components/limits ledger/Exert (RESET-14; `src/core/cost_manager.gd`/`limits_ledger.gd`; `tests/unit/core/cost_manager_test.gd`), 6 decision kinds/5 AST nodes (RESET-15; `decision_manager.gd`/`ast_nodes*.gd`; `tests/unit/core/decision_protocol_test.gd`), canonical events/aliases (RESET-13; `event_context.gd`/`event_emitters*.gd`; `tests/unit/core/event_context_test.gd`, `tools/tests/test_event_aliases.py`), selector/expression/derived state (RESET-11/12), keyword templates (RESET-16; 13 templates compile to literal `AbilitySpec`s, template-derived cost, probes), reset formats/deck validation/content lint (RESET-20).
- **Keyword runtime coverage:** Muster's runtime self-trigger/token creation is covered by `tests/unit/core/keyword_templates_test.gd`; Vigil and Breakthrough compiled templates execute end-to-end in combat (`tests/unit/core/combat_extension_test.gd::test_reset16_vigil_and_breakthrough_templates_execute_in_combat`). Hook operations for the other keywords are tested directly (Debt/Ward/Pin/Command/Leverage, counter ops, move_counter, sacrifice, token profiles, Exert cost). End-to-end keyword trigger/runtime coverage for Assess, Warrant, Command, Mobilize, Collect, Extort, Refit, Fallback, Assemble/Buyout optional costs, and all slice entries now lands through RESET-30/31 content, probes, and smoke (`tests/unit/core/vertical_slice_test.gd`, `vertical_slice_probe_test.gd`, `slice_engine_fixes_test.gd`, `tests/unit/sim/slice_smoke_test.gd`, `tests/unit/ui/slice_presentation_smoke_test.gd`, `tools/slice_smoke.gd`).
- **Remaining follow-ups (not launch rules gaps):** RESET-32 starter/pool skeleton fixtures; reset alpha content/cost/certification (RESET-40..49); RESET-50 cutover. Slice-scope follow-ups (AST `may` component-cost `pay_cost` wiring, `breakthrough` registry metadata, RESET-18 AI/probes, RESET-22 UI, RESET-30/31 slice verification) are complete; `docs/design-reset/slice-verification.md` reports tiny-n smoke observations only and the designer feel/scope playtest sign-off remains pending (prepared package in that report).
- **Deferred:** Edicts (RESET-21/D-11, reserved spec only), reserved expansion modules (attachments/new zones/replacement/cost modifiers/temp resources/private look/opponent-seat decisions).

### 10.12 Information, randomness, and determinism (baseline §11 + reset)

All randomness uses the engine's seeded deterministic PRNG (xoshiro128** with SplitMix32 seeding, serializable state); no card/bot/UI uses unseeded RNG/time/frame state. Hidden-zone selection reveals only what rules/effects require; results logged publicly as needed. No hidden-card targeting by identity unless explicitly permitted (none at launch). Determinism contract: same seed + validated action list => identical event log and canonical state hash; clone/serialize/deserialize round-trips preserve state including pending decisions, resolution frames, limits ledger, counters/statuses, and content/rules version metadata (`rules_version: 0.2-reset`, `content_hash` when loaded from compiled content). Legacy golden replay/expected hash remains unchanged (`58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf`) until documented reset cutover; test coverage in `tests/unit/core/golden_replay_test.gd`, fuzz invariant suite, and `schema_v2_runtime_test.gd`.

### 10.13 Edge-case register (canonical test requirements)

`CANONICAL_LEXICON.md` §8 defines E-01..E-30 (Debt lethal/auto-pay/overflow, Ward bypass/ordering/coexistence, Exert legality, token loops/ETB, Fallback snapshot, Refit/Buyout counter move vs add, Conscript forced attack/cannot block, Breakthrough multi-blocker arithmetic, Vigil timing, attack-trigger ordering/saturation, FFA/team scaling, hidden info/pending decisions, prompt budget, token flood/free blockers, first-player fairness/initiative, no replacement/cost modifiers, effective power filters, limits/trigger order, elimination cleanup, arithmetic bounds, AI fairness/completeness, deck legality/content, keyword stacking/params/grants, Assemble timing, processing event purity, registry integrity). Each item requires a permanent deterministic headless test (plus scenario probe where relevant); mapping and follow-up status live in `docs/rules-traceability.md`.

---

## 11. Cutover and document maintenance

- `GAME_RULES.md` v0.1 remains the live normative rules document for the legacy 56-card iteration during the dual-track build. This delta is the reset normative patch candidate and is **not** merged into `GAME_RULES.md` until RESET-50 cutover (scheduled with RESET-48 docs/site/CI sync).
- At cutover: merge this delta (and the RESET-17C §6 draft note) as `GAME_RULES.md` v0.2 (with a "Legacy v0.1 (archived)" note; old legacy keyword section moves to archive/historical appendix), mark legacy `I-*` entries historical in `DECISIONS.md`, confirm `docs/rules-traceability.md` is synced (RESET-17B/17C rows already cite merged tests; resolve remaining follow-up rows as they land), regenerate golden hashes with `rules_version`/`content_hash`, and keep legacy archive fixtures opt-in only.
- Until cutover, every change to accepted reset rules must update `CANONICAL_LEXICON.md` (if vocabulary/definitions), `DECISIONS.md` (if a decision changes), this delta, `docs/rules-traceability.md`, schemas/registry, tests, and `docs/CARD_SYSTEM.md` as applicable in the same change. Do not promote Proposed/tunable values or deferred/reserved items without the recorded approval path.
