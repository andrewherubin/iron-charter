# Iron Charter — Gen-1 Reset Grounding Review

**Status:** Accepted grounding review (2026-12-27). Companion to `DECISIONS.md` §4, `ROADMAP.md`, and `CANONICAL_LEXICON.md`.
**Snapshot:** `main` at `eb76ba6` (2026-12-27); legacy live content: 56 cards, 10 Leaders, 10 Doctrines, 15 keywords, 2 tokens.
**Decision record:** `DECISIONS.md` §4 "Accepted Gen-1 design reset decisions (2026-12-27)" (Decisions D-01..D-16; guardrails G-R1..G-R6).
**Authority:** `CANONICAL_LEXICON.md` owns names, ids, definitions, and launch rules; this review records the "same game, played differently" grounding check that accompanied acceptance of D-01..D-16.

---

## 1. Purpose

The designer accepted the recommended Gen-1 reset decisions on 2026-12-27 with one condition: **make sure the game does not become too abstract, and that everyone is playing the same game differently rather than a completely different game.** This review answers that question against the resolved launch scope and records the one change required by the check.

The review asks three concrete questions:

1. **Shared backbone ("same game"):** do all five factions use the same resource/processing economy, turn/phase pipeline, combat base, zones, card types, deck structure, tokens, and shared keywords?
2. **Faction differentiation ("played differently"):** does each faction have a distinct, concrete plan inside that shared backbone, expressed through emphasis on shared keywords, Leaders/Doctrines, and ordinary card text rather than exclusive subsystems?
3. **Abstraction audit:** is every launch keyword, counter, status, token, and combat extension tied to a plain board event or visible state with immediate, explainable effect and reminder text?

## 2. Verdict

**Pass with one change: D-11 is resolved to option B — Edicts are deferred to post-alpha expansion and are not part of reset alpha.**

With Edicts deferred, the launch slate passes the "same game played differently" test:

- Every faction plays the same units, the same processing/capacity economy, the same Start→Draw→Development→Combat→End pipeline, the same P-06 combat base plus one narrow extension (Breakthrough + block-trigger window), the same 8 zones and 5 card types, the same 40-card / 24+ Unit deck rules, and the same shared 13 ownerless keywords.
- Each faction's identity is carried by keyword emphasis, its 2 Leaders + 2 Doctrines, and plain card text inside those shared rules — not by an exclusive subsystem, alternate win condition, alternate resource, or separate turn structure.
- No launch keyword is an abstract umbrella: every keyword names a plain trigger or static rule with an immediate visible board effect and a short reminder text. All four player counters fit on a public tracker and can each be explained in one sentence.
- Deferring Edicts removes the only launch proposal that added a new subsystem (player-attached obligation list, new Start sub-step, new action, 4 events, UI row, and recurring Start-phase prompts). Government keeps its identity through shared mechanics and one-shot "law" Directives.

All other decisions D-01..D-10 and D-12..D-16 are accepted as recommended defaults (option A).

---

## 3. Shared backbone ("same game")

All launch content, all five factions, and all formats (Standard, Solo Starter, coalition, FFA/team) share the following. No faction gets an exception in reset alpha (G-R1, G-R5).

| Backbone layer | Shared rule at launch | Source |
| --- | --- | --- |
| **Resources** | Per-faction `capacity`/`available` + generic pool; start 1 primary; refresh at Start S2; no carry-over; generic pays only generic; colored pips need matching faction. No printed net-positive ramp or extra processing in alpha. | P-01, P-14, `LEX §3.2.6`, `§3.6` |
| **Processing** | Once per own Development Phase, process one Unit card from hand into the public Processing Zone for +1 capacity in its faction; leaving removes 1 capacity; tokens never processed. Same for every faction. | P-01, P-14, I-51, `LEX §3.6` |
| **Turn / phase pipeline** | Start → Draw → Development → Combat → End (no stack/priority). Start S1–S9: phase start, refresh, initiative (second seat only), per-turn resets, ready/pin/sickness, Ward expiry, Debt collection, `turn_started`/start triggers, Start ends/Draw. Development: process, deploy/play, activate, one Doctrine activation. Combat: P-06 base. End E1–E5. | P-05, `LEX §3.7`, `§3.9` |
| **Combat base** | P-06: attack and block both commit; summoning sickness blocks attacking/commit costs but not blocking; unlimited blockers per attacker, each blocker blocks one attacker; attacker orders blockers; lethal-first simultaneous damage; damage clears at End. One narrow extension only: Breakthrough N + block-trigger window for Vigil. | P-06, D-10, `LEX §3.8` |
| **Zones** | Eight zones, unchanged: `deck`, `hand`, `battlefield`, `processing_zone`, `operation_zone`, `graveyard`, `exile`, `leader_zone`. No new zones; no Edict status entries at launch. | `LEX §3.1` |
| **Card types** | Five types, unchanged: Leader, Unit, Infrastructure, Directive, Operation. Leader/Doctrine primary-faction only, outside the deck. | P-02, E-11, `LEX §3.1` |
| **Deck structure** | 40 cards, max 4 copies/card, opening hand 5, no mulligan; Units ≥24/40 in Standard and Solo Starter; starter = 3 Unit + 1 Infrastructure + 1 Directive/Operation ×8; tier ceilings 24/16/12 (max 4 copies) and pool floors (≥8 Unit + ≥4 non-Unit designs/faction); everyone obeys the same formats. | D-06, D-07, D-14, `LEX §3.1` |
| **Life and elimination** | Starting life 24 (26 fallback); 0 life or empty-deck draw eliminates at the next checkpoint; second-player initiative (default 2 turns of +1 temporary primary capacity/available); simultaneous elimination is a draw. | P-10, D-08, `LEX §3.5` |
| **Tokens** | Exactly two neutral profiles: `citizen_token` (Citizen 1/1 vanilla) and `conscript_token` (Conscript 1/1 with `cannot_block` + `must_attack`). Tokens enter ready and summoning sick, never emit `unit_deployed`, cannot be processed, and cease to exist on leaving the battlefield. | `LEX §3.4` |
| **Keywords** | 13 ownerless shared keywords (Muster, Assess, Warrant, Command, Vigil, Breakthrough, Mobilize, Assemble, Refit, Collect, Buyout, Extort, Fallback). Any faction may print any keyword; no ownership validation, no per-faction keyword quota. | D-01, `LEX §1.1`, `§4` |
| **Player counters / statuses** | Same public tracker for all players: Debt (cap 3), Ward (expires S6 of warded player's next Start), Command (cap 5), Leverage (cap 6). One card counter (`+1/+1`), one named status (`pinned`), two Conscript capability flags. No hidden counters/statuses. | D-02, D-03, D-04, `LEX §1.2–1.3` |
| **Costs / decisions** | Same cost components (`resources`, `commit`/Exert, `sacrifice`, `discard`, `exile`, `lose_life`, `spend_counter`, `remove_counter`); same six own-seat decision kinds; same prompt budget; no opponent-seat decisions, cost modifiers, replacement framework, or temporary resources. | `LEX §1.5–1.6`, `§3.9`, `§3.11` |
| **Combat extension** | One keyword (Breakthrough N) plus one pre-damage block-trigger window (Vigil N). No evasion/taunt/first-strike/deathtouch/extra-combat suite. | D-10, `LEX §3.8` |

---

## 4. Per-faction ("plays the same game differently")

Each faction uses the shared backbone above; only its emphasis, Leaders/Doctrines, and card text differ. All five decks still include ≥24/40 Units, use the same processing economy, and win through the same combat/life/elimination rules.

| Faction | Launch identity (one line) | Shared keywords emphasized | Signature mechanics & card text (all inside shared rules) | Reserved / not launch |
| --- | --- | --- | --- | --- |
| **Government** | Law made real: officials tax through attacks and administer by exerting. | Muster, Assess, Warrant | Ward, Debt, Exert; Reprisal card text ("when an opponent attacks you, that player gains N Debt and you gain N Ward"); one-shot "law" Directives (removal, modest `lose_life`, tax effects as ordinary card text); Citizen tokens from Muster. No Edict subsystem. | Edicts subsystem (deferred by D-11; `LEX §3.13` spec retained), Mandate, Requisition keyword, Collect alternate, Demand, Detain, token promotion, unit Ward, attacked-Muster. |
| **Military** | Organized force: officers bank Command, disciplined blockers, capped breakthrough, process-driven Mobilize. | Command, Vigil, Breakthrough, Mobilize | Conscript token creation as card text (1/1 `cannot_block` + `must_attack`); ≥4 Command sinks (≥2 non-Leader/non-Doctrine) on ordinary abilities; disciplined blocking via Vigil; capped excess damage via Breakthrough; processing payoff via Mobilize. | Muster keyword (uses card-text Conscript), Reserve Zone, Order attachments, Entrenched, Drill, Marked, Overwatch, Volley, Provoke/Intercept, top-deck look, unit cost modifier. |
| **Industry** | Production: bodies from labor, tall `+1/+1` investment, active Infrastructure, no artificial ramp. | Assemble, Refit | `+1/+1` counters as the only growth counter; Exert/commit labor; active Infrastructure abilities and card text; Breakthrough on 1–2 reach cards; same capacity/processing caps as everyone. | Operate, Overhaul, Rig/Augments, Build/Charge counters, Crewed/Strained/Overbuilt, Stockpile/Works zone, Scrap name, capacity ramp. |
| **Commerce** | Exchange and obligation: Debt clock, Collect payoff, Buyout growth, Foreclosure card text. | Collect, Buyout | Global Debt rule; Assess on 1–2 cards; Foreclosure card text 1–2 ("destroy target opposing unit whose controller has 3+ Debt"); Debt payoffs and `lose_life` reach as ordinary text; no life gain or Shield. | Toll name, Haggle, Financed/Borrow/Credit, Surcharge, Offer, Appraise, Lien, Market/Escrow, cross-player processed ops. |
| **Underworld** | Favors and leverage: public non-mana Leverage, extortion on attack, resilience through Fallback. | Extort, Fallback | Leverage sinks ≥4 (≥2 non-Leader/non-Doctrine: pin, removal, token, reach); ≤1–2 Racket-like card texts ("start of turn, if you have N+ Leverage, create a Citizen"); true `lose_life` reach; no recursion engine. | Case, Slip, Coerce keyword, Racket keyword, Bounty marks, Fronts, Stash, Infiltration, Exposed, self-damage draw. |

All cross-faction exemplars use these same shared keywords (no faction-locked vocabulary): at least 6 of the 13 keywords appear off-faction in alpha and all 13 by launch.

---

## 5. Keyword and counter abstraction audit

### 5.1 Keywords — concrete trigger/state → visible effect

Every launch keyword maps to a plain board event or static combat state with an immediate visible effect and plain reminder text. No keyword hides a separate phase, zone, decision prompt, or hidden-information rule.

| # | Keyword | Concrete trigger or state | Immediate visible effect | Reminder text (plain) | Primary / cross by launch |
| ---: | --- | --- | --- | --- | --- |
| 1 | **Muster N** | This unit enters from your hand | Create N 1/1 Citizen tokens | "When this unit enters from your hand, create N 1/1 Citizen tokens." | Government / ≥1 off-faction |
| 2 | **Assess N** | This unit attacks | Defending player gains N Debt (public counter, cap 3) | "Whenever this unit attacks, the defending player gains N Debt." | Government / 1–2 Commerce |
| 3 | **Warrant N** | This unit attacks | Optionally pin target opposing unit with power ≤ N | "Whenever this unit attacks, you may pin target opposing unit with power N or less." | Government / ≥1 off-faction |
| 4 | **Command N** | This unit enters from your hand | Gain N Command (public counter, cap 5) | "When this unit enters from your hand, gain N Command." | Military / ≥1 off-faction |
| 5 | **Vigil N** | This unit blocks | Blocked attacker gets −N power until end of turn | "When this unit blocks, the blocked attacker gets −N power until end of turn." | Military / ≥1 off-faction |
| 6 | **Breakthrough N** | This unit is blocked (static combat rule) | Up to N excess combat damage beyond lethal for its blockers goes to defending player | "When this unit is blocked, up to N excess combat damage beyond lethal damage for its blockers is dealt to the defending player." | Military / 1–2 Industry |
| 7 | **Mobilize N** | You process a Unit card | This unit gets +N/+0 until end of turn | "Whenever you process a Unit card, this unit gets +N/+0 until end of turn." | Military / ≥1 off-faction |
| 8 | **Assemble N** | Start of your turn (`turn_started`) | Optionally exert this unit; if you do, create N 1/1 Citizen tokens | "At the start of your turn, you may exert this unit. If you do, create N 1/1 Citizen tokens." | Industry / ≥1 off-faction |
| 9 | **Refit N** | This unit enters from your hand | Move up to N `+1/+1` counters between it and one other friendly unit | "When this unit enters from your hand, you may move up to N +1/+1 counters between this unit and one other friendly unit." | Industry / ≥1 off-faction |
| 10 | **Collect N** | This unit attacks while defending player has Debt | This unit gets +N/+0 until end of turn | "Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn." | Commerce / ≥1 off-faction |
| 11 | **Buyout N** | This unit enters from your hand | Optionally sacrifice another friendly unit; if you do, put N `+1/+1` counters on this unit | "When this unit enters from your hand, you may sacrifice another friendly unit. If you do, put N +1/+1 counters on this unit." | Commerce / ≥1 Industry |
| 12 | **Extort N** | This unit attacks | Gain N Leverage (public counter, cap 6) | "Whenever this unit attacks, gain N Leverage." | Underworld / ≥1 Commerce |
| 13 | **Fallback N** | This unit is destroyed | Create N 1/1 Citizen tokens | "When this unit is destroyed, create N 1/1 Citizen tokens." | Underworld / ≥1 off-faction |

### 5.2 Counters and statuses — one-sentence public tracker rules

| Counter / status | One-sentence rule (public tracker) | Cap / expiry |
| --- | --- | --- |
| **Debt** | At the start of your turn, pay 1 available primary resource per Debt automatically; each unpaid point costs you 1 life (`lose_life`, not damage); Debt stays until paid. | Cap 3 (`debt_overflow` logged). |
| **Ward** | Ward absorbs damage to you 1-for-1 before life is lost; it expires at the start of your next turn and never stops `lose_life`. | No cap; expires at Start S6 of the warded player's next turn. |
| **Command** | Gain Command from card effects (`Command N`); spend it on "Spend N Command" abilities as a cost. | Cap 5; persists. |
| **Leverage** | Gain Leverage from card effects (`Extort N`); spend it on "Spend N Leverage" abilities as a cost. | Cap 6; persists. |
| **+1/+1 counter** | Each `+1/+1` counter on a unit gives it +1 power and +1 toughness; counters leave with the card when it changes zone. | Card counter only; tokens may carry counters. |
| **Pinned** | A pinned unit cannot attack or block, but can still be targeted and use abilities; it clears at its controller's next Start. | Status only; does not stack. |

No hidden counters, no extra named statuses, and no named status beyond `pinned` at launch. Capability flags `cannot_block` and `must_attack` exist only on the Conscript token.

### 5.3 Tokens and combat extension

- **Tokens (2 profiles only):** `citizen_token` (Citizen, 1/1 vanilla neutral) and `conscript_token` (Conscript, 1/1 neutral with `cannot_block` + `must_attack`). Flavor names (Worker, Recruit, Informant, Agent, Clerk, Thug) are never rules names.
- **One combat extension:** Breakthrough N (automatic capped excess damage to the defending player; Ward absorbs; no prompt) plus the narrow pre-damage block-trigger window that lets Vigil N apply its −N power before damage. No other combat keywords, evasion, taunt, first strike, extra combats, or new combat steps beyond that window.

---

## 6. Edict deferral (D-11 resolved to option B)

**Resolution:** D-11 is **B — Edicts are deferred to post-alpha expansion and are not part of reset alpha.** This overrides the synthesis recommendation (option A: simplified Edicts as a conditional launch module).

**Why defer:**

1. **It was the only launch subsystem that broke "same game".** Every faction would have shared units, processing, combat, and deck rules, while only Government (and its opponents as subjects) carried a separate player-attached obligation list, a Start-phase sub-step, a Development action (`repeal_edict`), four events, an issue hook, and definition data. That is an expansion-sized subsystem layered onto reset alpha.
2. **It was the heaviest prompt/state addition remaining.** Even simplified, Edicts add an extra Start decision per Edict on the subject's own turn, issuer-link cleanup, caps, and a board/UI row; removing them reduces rule surface, prompt load, UI work, AI scoring, and rules-test burden — directly supporting the "not too abstract" goal.
3. **Government identity survives without it.** The grounding review confirmed Government's concrete identity through shared mechanics: Muster/Assess/Warrant, Ward/Debt/Exert, Reprisal card text, and one-shot "law" Directives. Government remains "law made real" without owning a subsystem.
4. **Clean launch vocabulary.** With Edicts deferred, the only new subsystem in reset alpha is the **Exert cost verb**. Launch vocabulary is 13 keywords, 4 player counters, 1 card counter, 1 status, 2 token profiles, 0 new zones, 0 new actions beyond `answer_decision` (Edict `edict_*` events, `issue_edict`, and `repeal_edict` remain reserved only).

**What changes with the deferral:**

- Remove the Edict Start step (former S8) from the launch pipeline; Start is S1–S9 (S8 `turn_started`/start triggers, S9 Start ends/Draw). An Edict step would insert after S7 only if the module is later approved.
- Remove `repeal_edict` from launch actions; remove the player-attached Edict list, the `issue_edict` hook, the 4 `edict_*` events, `edict` as a launch `life_lost` cause, the 2 launch Edict definitions, and Edict compliance telemetry from launch scope.
- Keep `CANONICAL_LEXICON.md §3.13` as a **reserved expansion module specification**; RESET-21 is **deferred** (not scheduled and not built for alpha). Any future Edict work requires a new designer approval, registry PR, and cuts something of comparable weight (G-R2, G-R6).
- Update `DECISIONS.md`, `ROADMAP.md`, `CANONICAL_LEXICON.md`, `data/content/effect-vocabulary.json`, and `docs/design-reset/vocabulary-registry.md` accordingly (this change).

---

## 7. Accepted grounding guardrails (G-R1..G-R6)

These guardrails are accepted alongside D-01..D-16 (recorded in `DECISIONS.md` §4). They govern reset alpha scope and content review.

| ID | Guardrail | Meaning at review / CI |
| --- | --- | --- |
| **G-R1** | **Same core game.** | All factions share the resource/processing economy, turn/phase pipeline, combat base, 8 zones, 5 card types, 40-card/24+ Unit deck structure, tokens, and shared keywords. No faction gets an exclusive subsystem, alternate win condition, alternate resource/ramp, or separate turn structure in reset alpha. |
| **G-R2** | **Frozen launch vocabulary.** | No new keyword, counter, status, event, cost type, zone, or subsystem beyond the frozen launch set before reset alpha. Any addition requires designer approval + a registry PR and should cut something of comparable weight. |
| **G-R3** | **Keywords are concrete and reusable.** | Every keyword maps to a plain board event/state and an immediate visible effect (enter from hand, attack, block, destroyed, process, exert, move counters, sacrifice); ownerless; plain reminder text; ≥1 off-faction carrier by launch (≥6 cross-exemplars in alpha). Command/Leverage are simple public counters gained/lost by plain card text ("gain N Command", "Spend N Leverage: …"), no new actions, ≥4 sinks each (≥2 non-Leader/Doctrine), and at least one off-faction interaction by launch. |
| **G-R4** | **One-sentence counters.** | Every player counter/status must be explainable in one sentence on a public tracker (Debt, Ward, Command, Leverage, `+1/+1`, `pinned`). No hidden counters and no extra named statuses. |
| **G-R5** | **Identity through emphasis.** | Faction identity comes from keyword emphasis, Leaders/Doctrines, and card text inside the shared game — not deck-structure exceptions. All decks still obey Units ≥24/40 and the same formats. |
| **G-R6** | **Reserved subsystems stay out.** | Edicts, attachments, new zones, replacement, cost modifiers, temp resources, private top-deck look, and opponent-seat decisions are not built in reset alpha; revisit only after alpha evidence and explicit designer approval. |

---

## 8. Resolved decision table (D-01..D-16)

All items are **Accepted** (2026-12-27) per `DECISIONS.md` §4. Option A is accepted except D-11, which is resolved to option B (defer Edicts). Decisions govern reset content, formats, and engine scope; the legacy 56-card content and P-01..P-17 remain normative for live legacy content until reset cutover (`ROADMAP.md` §6); normative `GAME_RULES.md` v0.2 text merges with cutover/RESET-23.

| ID | Topic | Resolution | Key details at launch |
| --- | --- | --- | --- |
| **D-01** | Complexity budget + keyword slate | **Accepted (A)** | 13 ownerless keywords (Muster, Assess, Warrant, Command, Vigil, Breakthrough, Mobilize, Assemble, Refit, Collect, Buyout, Extort, Fallback); 4 player counters; 2 token profiles; 1 keyword/card default (2 by approval cap); all else reserved/card text. |
| **D-02** | One global Debt rule | **Accepted (A)** | Cap 3; Start S7 auto-pay 1 available primary per point; 1 life per unpaid via `lose_life`; persists; self-Debt allowed; defending/target scope; events `debt_added`/`debt_paid`/`debt_unpaid`. |
| **D-03** | Ward replaces Shield | **Accepted (A)** | Player-level only; absorbs damage 1-for-1; expires S6 of warded player's next turn; `lose_life` never absorbed; `ward_absorbed`/`ward_expired`; Shield retired from reset content. |
| **D-04** | Banked currencies | **Accepted (A)** | Keep Command (cap 5) and Leverage (cap 6); cut Mandate; generic player-counter + `spend_counter` cost; ≥4 sinks each (≥2 non-Leader/Doctrine); overflow logged. |
| **D-05** | Exert cost verb | **Accepted (A)** | One cost verb: commit a ready, non-summoning-sick friendly unit (pinned may exert); engine `commit`; `unit_committed{reason:"exert"}`; no `unit_exerted` emitted. |
| **D-06** | Unit floor + starter recipe | **Accepted (A)** | Hard Units ≥24/40 in Standard and Solo Starter (`UNIT_MAJORITY_MIN`); starter 3U+1I+1X ×8 (24U/8I/8X); tier_1 pool ≥3 Unit + ≥2 non-Unit designs per faction. |
| **D-07** | Tier ceilings + pool floors | **Accepted (A)** | Ceilings 24/16/12 (max 4 copies; ratios 1.0/1.2/1.4 pending sim) + pool floors ≥8 Unit / ≥4 non-Unit per faction, ≥2 non-Unit types, Units ≥60% pool and ≥50% per tier. |
| **D-08** | Starting life + second-player initiative | **Accepted (A)** | Starting life 24 (26 fallback if mean <11 or control unviable); initiative default 2 turns of +1 temporary primary capacity & +1 available on the second seat (config 0/1/2; extra first-turn draw alternative 0/1); paired two-bank validation. |
| **D-09** | Coalition colored consistency | **Accepted (A)** | Coalition deck ≥8 secondary/dual Units; secondary-only non-Units ≤1 secondary pip (2+ only on duals or with ≥10 secondary/dual Units); dual Units choose processed faction. |
| **D-10** | Combat extension (P-06 amendment) | **Accepted (A)** | Breakthrough N (automatic capped excess to defending player, Ward absorbs, no prompt) + pre-damage block-trigger window for Vigil N; no other combat keywords. |
| **D-11** | Simplified Edicts | **Accepted — option B: Edicts deferred to post-alpha expansion; NOT launch** | No Edict subsystem in reset alpha: no Edict Start step, `repeal_edict` action, player Edict list, Edict definitions, `issue_edict`, or `edict_*` events/launch cause. Government uses Muster/Assess/Warrant, Ward/Debt/Exert, Reprisal card text, and one-shot law Directives. §3.13 retained as reserved spec; RESET-21 deferred. Overrides synthesis recommendation of conditional launch (A). |
| **D-12** | Faction launch/reserve scope split | **Accepted (A)** | Accept the per-faction launch/reserve split in `ROADMAP.md` §2.3 / `LEX §6`; no faction-exclusive subsystems; any swap must cut comparable weight. |
| **D-13** | Content governance & tooling policy | **Accepted (A)** | Legacy 56 archived read-only (no migration); manifest contract tests replace content-value/count/tuning assertions only (behavior/regressions stay); deterministic compiled content/manifest/site committed with `--check` (no reports/caches); cost model binding with reviewed overrides; agent manages draft/experimental, designer signs batch acceptance/freeze; gallery/PR summary review; archive tag/snapshot. |
| **D-14** | Pool / Leader / Doctrine targets | **Accepted (A)** | Alpha 65–70 cards (13–14/faction) + 2 Leaders + 2 Doctrines per faction; launch 100–120 mono (+ optional 10 dual); per-faction type mix ≥8 Unit / ≥4 non-Unit across ≥2 non-Unit types, Operations optional; tier mix 50/30/20; 40-card/5-hand/no mulligan. |
| **D-15** | FFA/team scope + non-combat ceiling | **Accepted (A)** | Default recurring Debt/life loss to defending player/target opponent; `each opponent` only explicit bounded once-per-turn/one-shot, never per-attack; recurring each-opponent life loss ≤1/turn/source; non-combat life-loss ≤25–30% typical; FFA3–6/team gates per `ROADMAP.md` §2.5. |
| **D-16** | Authoring medium & review tooling | **Accepted (A)** | YAML source + typed Python compiler to canonical JSON; agent authors YAML under delegated card design; designer reviews generated site/gallery + PR summary tables (CSV later); no spreadsheet round-trip at launch. |

---

## 9. Tuning notes and fallbacks

Accepted decisions fix structure and scope; the following remain configurable tuning levers (owned by implementation/balance, not new rules):

- **Keyword parameters:** `N` ranges 1–2 (max 3 only on approved elite cards for Assess/Breakthrough/Warrant); keyword cost weights template-derived and calibrated in RESET-46.
- **Counter caps:** Debt 3, Command 5, Leverage 6; Ward uncapped with S6 expiry; caps live in data/config and are logged on overflow.
- **Debt severity:** unpaid penalty defaults to 1 life per point at 24 starting life; the 2-life variant is a documented tuning lever only if 24-life data repeatedly shows Government/Commerce too strong, and requires re-baselining.
- **Starting life / initiative:** life 24 default; fallback 26 if mean turns drop below 11 or control is unviable; second-player initiative default 2 turns of +1 temporary primary capacity/available; escalation ladder: 1 turn → 2 turns → extra first-turn card (0/1) → combine only if residual edge; no Shield/life compensation.
- **Tier package:** ceilings 24/16/12 with max 4 copies; ratios 1.0/1.2/1.4 pending simulation; fallback to exact 20/12/8 only together with the mandatory pool floors.
- **Pool floors and targets:** ≥8 Unit / ≥4 non-Unit designs per faction, ≥3/2/2 Unit and ≥2/1/1 non-Unit by tier, ≥2 non-Unit types; alpha 65–70 cards; launch 100–120 mono (+ optional 10 dual).
- **Edicts:** reserved; if revisited after alpha evidence, `LEX §3.13` is the starting spec, but it must pass a designer-approved registry PR and G-R2 weight-for-weight cut before any build.
- **Non-combat ceiling and FFA defaults:** non-combat life loss ≤25–30% typical per deck/archetype; recurring `each opponent` life loss ≤1/turn/source; per-attack each-opponent never allowed.
- **What is not a tuning lever:** the shared backbone and frozen launch vocabulary (G-R1..G-R6). Tuning changes numbers, caps within agreed defaults, and card text within the vocabulary; it does not add subsystems, zones, statuses, or faction exceptions.

---

*End of grounding review. Decision record: `DECISIONS.md` §4. Launch rules: `CANONICAL_LEXICON.md`. Roadmap: `ROADMAP.md`.*
