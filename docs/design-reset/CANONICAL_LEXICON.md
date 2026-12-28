# Iron Charter — Gen-1 Canonical Lexicon (Reset v1)

**Status:** Reset synthesis lexicon (report/plan); **decisions accepted 2026-12-27**. Designer accepted D-01..D-16 with **D-11 resolved to option B — Edicts deferred to post-alpha expansion (not launch)** after the grounding review (`docs/design-reset/grounding-review.md`). Launch set is otherwise unchanged: **13 keywords**, **4 player counters**, **1 card counter**, **1 status**, **2 token profiles**, **1 new cost verb (Exert)**, **0 new zones**, **0 attachments**, **0 replacement framework**, **0 cost modifiers**, **0 private top-deck look** (superseded 2026-12-28 for the narrow own-deck `look_top_select`/`search_deck`/`mill_cards` + `hidden_zone_search` exception only; see 10 addendum), **0 temporary resources**, **0 opponent-seat decisions**, **no Edict subsystem**. Historical "Proposed" markers in this file are retained for provenance and are read as accepted-for-reset launch scope via `DECISIONS.md` §4; reserved/cut items remain outside launch scope.
**Snapshot:** `main` at `84c1c0a` / decisions recorded against `eb76ba6` (2026-12-27), legacy 56-card Gen-1 iteration.
**Authority:** This file is the **authoritative reset lexicon for names, definitions, collisions, and vocabulary disposition**. Where the reset spikes, critiques, or legacy docs use conflicting or duplicate terms, this file wins. `ROADMAP.md` links here and quotes the key decisions inline. Grounding review: `docs/design-reset/grounding-review.md`.
**Classification (per `DECISIONS.md`):** The reset *direction* (unit-forward, slightly faster pacing, ownerless composable keywords, faction redesign) is designer-stated. **Accepted** (2026-12-27, `DECISIONS.md` §4) = ratified reset launch scope for decisions D-01..D-16 (D-11 = Edicts deferred) and guardrails G-R1..G-R6; historical **Proposed** = synthesis recommendation recorded before sign-off (now accepted for reset launch scope via the decision record unless cut/reserved); **Unresolved** = historical pre-resolution designer question (`ROADMAP.md` §3, all D-xx now resolved); **Implementation choice** = technical shape owned by the coding agent; **Reserved** = deliberately excluded from reset alpha (Edicts, attachments, new zones, replacement, cost modifiers, temp resources, opponent hidden-zone look/search/reorder, opponent-seat decisions; the narrow own-deck look/search/mill + `hidden_zone_search` subset was designer-approved 2026-12-28, see 10 addendum). Accepted baseline rules (`P-01..P-10`, `P-14..P-16`) remain in force for live legacy content until the reset cutover.

> **Read with:** `ROADMAP.md` (why, when, who), `grounding-review.md` (same-game grounding review + guardrails G-R1..G-R6), the ten input reports in `docs/design-reset/`, `GAME_RULES.md` v0.1, `DECISIONS.md`. The launch set defined here is **13 keywords**, **4 player counters**, **1 card counter**, **1 status**, **2 token profiles**, **1 new cost verb (Exert)**, **0 new zones**, **0 attachments**, **0 replacement framework**, **0 cost modifiers**, **0 private top-deck look**, **0 temporary resources**, **0 opponent-seat decisions**, **no Edict subsystem (deferred by D-11)**.

---

## 0. Classification key

| Label | Meaning |
| --- | --- |
| **Established** | Designer direction or accepted `P-01..P-10`/`P-14..P-16` baseline; not redefined here. |
| **Proposed** | Synthesis recommendation awaiting designer sign-off. Safe default for work packages unless overruled. |
| **Unresolved** | Designer decision; mapped to `D-xx` in `ROADMAP.md` §3. |
| **Implementation choice** | Technical/engine shape owned by the coding agent (schema field naming details, module layout, caps). |
| **Legacy / Archive** | Applies only to the retired 56-card iteration; reserved name, never reused in reset content. |
| **Reserved** | Deliberately excluded from reset alpha; defined here only enough to keep the name and expansion path. |

---

## 1. Launch vocabulary at a glance (Accepted 2026-12-27; D-11 defers Edicts)

### 1.1 Launch keywords — 13 unique, ownerless

| # | Keyword (id) | One-line canonical definition | Flagship use | Cross-faction exemplar |
| ---: | --- | --- | --- | --- |
| 1 | **Muster N** (`muster`) | When this unit enters from your hand, create N 1/1 Citizen tokens. | Government | 1 non-Government card |
| 2 | **Assess N** (`assess`) | Whenever this unit attacks, the defending player gains N Debt. | Government | 1–2 Commerce cards (replaces Toll) |
| 3 | **Warrant N** (`warrant`) | Whenever this unit attacks, you may pin target opposing unit with power N or less. | Government | 1 non-Government card optional |
| 4 | **Command N** (`command`) | When this unit enters from your hand, gain N Command (cap 5). | Military | 1 non-Military card optional |
| 5 | **Vigil N** (`vigil`) | When this unit blocks, the blocked attacker gets −N power until end of turn. | Military | 1 non-Military card (e.g., Government garrison) |
| 6 | **Breakthrough N** (`breakthrough`) | While this unit is blocked, up to N excess combat damage beyond lethal for its blockers is dealt to the defending player. | Military | 1–2 Industry cards |
| 7 | **Mobilize N** (`mobilize`) | Whenever you process a Unit card, this unit gets +N/+0 until end of turn. | Military | 1 Commerce or Industry card |
| 8 | **Assemble N** (`assemble`) | At the start of your turn, you may exert this unit. If you do, create N 1/1 Citizen tokens. | Industry | 1 non-Industry card (e.g., Government public works) |
| 9 | **Refit N** (`refit`) | When this unit enters from your hand, you may move up to N +1/+1 counters between this unit and one other friendly unit. | Industry | 1 non-Industry card (e.g., Military veteran) |
| 10 | **Collect N** (`collect`) | Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn. | Commerce | 1 Government or Underworld card |
| 11 | **Buyout N** (`buyout`) | When this unit enters from your hand, you may sacrifice another friendly unit. If you do, put N +1/+1 counters on this unit. | Commerce | 1 Industry card |
| 12 | **Extort N** (`extort`) | Whenever this unit attacks, gain N Leverage (cap 6). | Underworld | 1 Commerce card |
| 13 | **Fallback N** (`fallback`) | When this unit is destroyed, create N 1/1 Citizen tokens. | Underworld | 1 non-Underworld card optional |

Full definitions, parameters, target scopes, limits, and edge cases: **§4**. “Flagship” means the faction that first prints it; keywords are **ownerless** in schema and may appear on any card.

### 1.2 Player counters and currencies (public unless noted)

| Counter (id) | Cap | Expiry / persistence | Launch status | Used by |
| --- | ---: | --- | --- | --- |
| **Debt** (`debt`) | 2 | One-shot obligation cleared at Start S7 after auto-pay/penalty (no persistence) | Launch — one global rule | Assess, Collect, card text (no Edict Defy; Edicts deferred by D-11) |
| **Ward** (`ward`) | none | Expires at Start of warded player's next turn | Launch — sole prevention mechanic | Reprisal text, defensive cards |
| **Command** (`command`) | 5 | Persists; never expires | Launch | Command, Military Command-spend abilities |
| **Leverage** (`leverage`) | 6 | Persists; never expires | Launch | Extort, Underworld Leverage sinks |
| Shield (`shield`) | old | Legacy | **Retired from reset content** (legacy fixtures only) | — |
| Mandate (`mandate`) | — | — | **Cut** | — |

Resources (life, five faction pools + generic, capacity/available) are not counters. `Spend N Command/Leverage` is a **cost**, not an action; resources can never pay counter costs and counters can never pay resource costs.

### 1.3 Card counters, statuses, flags

| Name (id) | Type | Rules | Launch status |
| --- | --- | --- | --- |
| **+1/+1 counter** (`+1/+1`) | Card counter on units/Leaders | +1 power and +1 toughness per counter; removed when the card leaves the battlefield; movable | Launch |
| **Pinned** (`pinned`) | Status on unit/Leader | Cannot attack or block; can still be targeted and use abilities; clears at its controller's next Start (step S5) and on leaving the battlefield; does not stack | Launch |
| `cannot_block` | Token intrinsic capability flag | Token cannot be declared as a blocker | Launch (Conscript token only) |
| `must_attack` | Token intrinsic capability flag | Token must be declared as an attacker if able | Launch (Conscript token only) |
| Ready / committed, summoning sick, damage | Core state | Accepted baseline P-06 (see §3.3) | Launch |
| Suppression, Entrenched, Marked, Strained, Crewed, Exposed, Bounty, Lien, Shield, Build/Charge/Drill counters | Statuses/counters | — | **Cut/Reserved** — never named statuses at launch |

### 1.4 Token profiles — exactly two

| Token (id) | Display name | Stats / abilities | Flags | Notes |
| --- | --- | --- | --- | --- |
| `citizen_token` | **Citizen** | 1/1 vanilla Unit token, neutral (no faction) | none | All vanilla 1/1 token makers use this profile |
| `conscript_token` | **Conscript** | 1/1 Unit token, neutral | `cannot_block`, `must_attack` | Only flagged token; made by Conscript card text |

Flavor names *Informant, Agent, Worker, Recruit, Clerk, Porter, Thug* are **not** rules token names. Card art/names may depict them; rules text always says “Citizen token” or “Conscript token”.

### 1.5 Cost components (launch)

`resources` (generic + colored pips), `commit` = **Exert** (a ready, non-summoning-sick friendly unit you control), `sacrifice`, `discard`, `exile`, `lose_life`, `spend_counter` (player counter; no partial payment), `remove_counter` (card counter). Optional triggered costs resolve at trigger resolution via a `pay_cost` decision. **No** cost modifiers, surcharges, discounts, alternate costs, or temporary-resource costs at launch.

### 1.6 Decision kinds (launch)

`choose_cards` (own hand / public zones), `choose_mode`, `choose_targets`, `confirm`, `pay_cost`, `order_items`. Own-seat decisions only; no opponent-seat decisions; no hidden-zone option identities; singleton mandatory options auto-resolve; optional with no legal option auto-declines without prompt; stale/duplicate/out-of-turn answers rejected without mutation. **Updated 2026-12-28 (registry 0.15.0, see 10 addendum):** `hidden_zone_search` is the 7th launch decision kind, owner-only for own-deck `look_top_select`/`search_deck`; non-owners still receive no hidden-zone option identities.

### 1.7 Launch events (curated; grouped)

| Group | Canonical events |
| --- | --- |
| Turn / phase | `turn_started`, `turn_ended`, `phase_started`, `phase_ended` |
| Play / zone | `unit_deployed`, `infrastructure_deployed`, `leader_deployed`, `permanent_entered_battlefield` (with `reason`), `token_created`, `card_played`, `ability_activated`, `card_drawn`, `card_discarded`, `card_entered_graveyard`, `card_exiled`, `unit_processed`, `processing_left`, `card_revealed`, `deck_shuffled` |
| Combat | `attack_declared`, `unit_attacks`, `attacked`, `unit_blocks`, `unit_blocked` (emit only if a card uses it), `damage_dealt` |
| Life / prevention | `life_lost`, `life_gained`, `ward_absorbed`, `ward_expired` |
| Counters / status / readiness | `counter_added`, `counter_removed`, `counter_moved`, `status_added`, `status_removed`, `unit_committed`, `unit_ready` |
| Resources | `resource_capacity_gained`, `resource_spent` |
| Debt | `debt_added`, `debt_paid`, `debt_unpaid` |
| Destruction / sacrifice | `unit_destroyed`, `permanent_destroyed`, `leader_destroyed`, `unit_sacrificed`, `permanent_sacrificed`, `leader_sacrificed` |
| Operations | `operation_triggered`, `operation_resolved` |
| Edicts — **reserved expansion module only, deferred by D-11 (not emitted at launch)** | `edict_created`, `edict_complied`, `edict_defied`, `edict_removed` (reason: `repealed` / `issuer_left` / `eliminated`) |
| Match | `player_eliminated`, `game_ended` |

Exact definitions, context payload, and aliases: **§3.12**. Every triggerable event in the registry must have an emitter, a cost weight, a scenario probe, and at least one test; log/telemetry-only events need an emitter and at least one test; no dead enum values.

### 1.8 Modules / subsystems

| Module | Launch status | Summary |
| --- | --- | --- |
| Core launch mechanics (Debt, Ward, Pin, +1/+1 counters, Command, Leverage, tokens, Exert, Breakthrough, block-trigger window) | **Launch** | §3 |
| Simplified **Edicts** | **Reserved expansion module — deferred by D-11 (accepted 2026-12-27); NOT built in reset alpha** | §3.13 spec retained for a future designer-approved module; launch Government uses one-shot law Directives |
| Processing + capacity (P-01/P-14/I-51) | **Launch unchanged** | §3.6 |
| Everything else in the spikes | **Reserved or Cut** | §6, §7 |

---

## 2. Naming and identifier governance

1. **One canonical name and id per concept.** No synonyms in card text, schema, or events. Legacy aliases exist only inside the compiler/importer for archived content.
2. **Keyword definitions are ownerless.** Keyword data has `id`, `display_name`, `params`, `abilities`, `status`; optional `origin` (catalog metadata only). No `faction` field, no ownership/placement validation, no per-faction quota. Genericity is proven by actual off-faction cards.
3. **Single global display-name namespace** across keywords, statuses, counters, tokens, card names, Leader names, Doctrine names, and subsystem names. A new word must not collide with any keyword, status, counter, token, or legacy retired name. Internal snake_case ids are also unique across categories.
4. **Prefixes (Implementation choice, recommended):** keyword ids bare snake_case (`muster`); token ids `<name>_token` (`citizen_token`); counters bare singular (`debt`, `ward`, `command`, `leverage`, `+1/+1`); statuses bare snake_case (`pinned`); events bare snake_case (`unit_attacks`). Card ids are permanent semantic ids (`<faction>_<type>_<slug>`); **legacy ids are never reused or renumbered**.
5. **Reserved retired names** (never reuse in reset content): the 15 legacy keyword ids/names (`overclock`, `retrofit`, `salvage`, `formation`, `ambush`, `barrage`, `dividend`, `brokerage`, `tariff`, `levy`, `garrison`, `fortify`, `exploit`, `hit`, `poison`), legacy `shield` as a printed prevention mechanic, `toll`, `assess`-alt `collect`, `mandate`, `requisition`, `demand`, `offer`, `case`, `slip`, `coerce`, `racket`, `overhaul`, `operate`, `rig`, `haggle`, `financed`, `surcharge`, `insure`, `foreclose`, `lien`, `recall`, `volley`, `entrench`, `drill`, `decree`, `detain`, `archive`, `garnish`, `bounty`, `marked`, `entrenched`, `suppression`, `strained`, `crewed`, `exposed`, `reserve`, `stockpile`, `stash`, `augment`.
6. **Keyword names are Title Case nouns/verbs; parameters are a single integer `N`** (bounded by the template, validated at compile time; default 1–2, max 3 where stated). No free-text parameters, no op names, no nested abilities, no cost objects in keyword params at launch. Only `N` is used by the 13 launch keywords (token/counter profiles are fixed per template).
7. **Keyword eligibility test (all must hold):** parameterized/repeatable; compiles to the standard AbilitySpec; contains no replacement, cost modifier, hidden-info rule, new zone, attachment, or opponent decision; not a near-duplicate of another keyword; appears on ≥3 cards total and ≥1 card outside its flagship faction by launch (alpha: ≥2 cards, cross-exemplar plan recorded).
8. **Per-card keyword complexity (launch caps, Proposed):** default **max 1 keyword per card**; **2 keywords only with explicit batch-approval** (≤2 cards per faction in alpha; never on a 1-cost card without review); **never 3**. Per ability: ≤3 selectors, ≤2 modes, nesting depth ≤2, ≤1 optional decision; per card: ≤2 abilities (one may be a keyword) unless the card is one of ≤2 “complex” cards per faction. Keywords cannot contain keywords; `grant_keyword` is not used in alpha.
9. **Deprecated aliases (compiler/importer only; never emitted or printed):** see §5.3–§5.4.
10. **No new vocabulary without a registry PR:** new op/condition/filter/event/cost/decision/status/counter/token/keyword requires registry entry + engine handler + unit/probe test + cost weight + AI/telemetry note + collision check + docs/traceability update. A card PR may not smuggle in vocabulary.

---

## 3. Canonical core mechanics, definitions, and rules (reset launch)

This section is authoritative for the rules semantics the reset engine must implement. The reset rules changes below were accepted on 2026-12-27 (`DECISIONS.md` §4, D-01..D-16; guardrails G-R1..G-R6 in `grounding-review.md` §7) for reset scope; historical "Proposed" markers in table/row text are read as accepted-for-reset launch scope. Accepted baseline items are noted. Reserved items (Edicts, attachments, new zones, replacement, cost modifiers, temp resources, private look, opponent-seat decisions) remain excluded until a future designer-approved module. Normative `GAME_RULES.md` v0.2 text merges with cutover/RESET-23; legacy v0.1 stays normative for live legacy content until then.

### 3.1 Zones, card types, deck basics

- **Eight zones, unchanged:** `deck`, `hand`, `battlefield`, `processing_zone`, `operation_zone`, `graveyard`, `exile`, `leader_zone`. No Reserve/Stockpile/Works/Market/Escrow/Stash/command zone. No Edict player-attached status entries at launch (Edicts deferred by D-11; reserved module only).
- **Five card types, unchanged:** Leader, Unit, Infrastructure, Directive, Operation. No Order/stack card type. No new card type.
- **Deck:** 40 cards, max 4 copies per card, 1 primary Leader + 1 primary Doctrine outside the deck; primary/secondary/dual limits unchanged unless D-07/D-09 adopted. **Opening hand 6 in live reset formats** (`opening_hand: 6`, provisional default; test ladder may compare 7; format → MatchSetup config → engine setup; bounds 0..20; legacy/custom default 5), no mulligan (UF-U12 recommended keep). Empty-deck draw = elimination (P-10).
- **Tier caps:** proposed **ceilings 24/16/12** (max 4 copies/card) replacing exact 20/12/8 quotas; tier ratios 1.0/1.2/1.4 unchanged pending simulation (UF-U5).

### 3.2 Player counters and currencies

#### 3.2.1 Debt (`debt`) — one global rule (Proposed; replaces all three spike versions)

| Property | Canonical rule |
| --- | --- |
| Type / visibility | Public player counter. Starts at 0. Not a resource, not damage, not life. |
| Cap | **2.** Gains that would exceed 2 are ignored and logged (`debt_overflow`); excess never converts to life loss. |
| Add | Card/keyword effect: “target/defending player gains N Debt” → add N up to cap; emits `debt_added` once per effect resolution with payer seat, amount added, cause. Self-directed Debt is legal (a player may be instructed to gain Debt; used only if a launch card says so). |
| Start collection | At Start step **S7** (after refresh, initiative, ready/pin, Ward expiry; before start triggers): the active player pays **1 available primary-faction resource per Debt**, automatically and as much as possible, up to their Debt total. No optional underpay, no prompt, no other resource (not generic, not secondary) may pay Debt. |
| Unpaid penalty | Each unpaid Debt point causes **1 life loss** via `lose_life` (unpreventable; Ward never absorbs it), emitted as `debt_unpaid` (payer, amount) and `life_lost` (source `debt`). |
| Clearing (Debt v2) | **One-shot obligation:** after S7 auto-pay and unpaid `lose_life`, **all Debt clears** (paid and unpaid). Debt does not persist across turns and causes no multi-turn bleed or lockout. |
| Events | `debt_added`, `debt_paid`, `debt_unpaid` — at most one `debt_paid` and one `debt_unpaid` per payer per Start step; card-driven payments emit `debt_paid`. |
| Elimination | Loss of life from Debt is resolved in S7; elimination is checked immediately after S7 (before start triggers). Eliminated players' Debt is removed from play. |
| FFA scope | Card text decides the payer; keywords/cards default to **defending player** or **target opponent**. Never “each opponent” on a per-attack trigger. |
| Lethality | Debt default at low life is lethal: a player at life ≤ unpaid Debt is eliminated in S7. This is intended and visible in PlayerView (projected payment and projected life loss) and must be valued by the bot. |

Rulings: a second Debt add in the same turn stacks up to cap 2; collection happens once at Start S7; Debt gained mid-turn (e.g., from an attack) stays until the opponent's next Start S7, then is paid/penalized and cleared; zero available primary means full unpaid penalty; the initiative bonus (primary available) is available for S7 if applied in S3. `debt_paid`/`debt_unpaid` fire at most once per payer per S7, and partial payment emits both; the counter is 0 after S7 (and in serialized/replayed state). Debt does not persist and is not carried over.

#### 3.2.2 Ward (`ward`) — sole prevention mechanic (Proposed; replaces Shield)

| Property | Canonical rule |
| --- | --- |
| Type / visibility | Public player counter. Starts at 0. Player-level only. Not Shield, not life. |
| Gain | “You gain N Ward” / “target player gains N Ward” adds N. Multiple gains accumulate (no cap; expiry bounds it). |
| Absorption | When a player would be dealt damage (combat damage or effect damage, from any source), Ward absorbs up to that much damage 1-for-1 before life is reduced; emit `ward_absorbed` (seat, amount, source). Ward does **not** absorb damage dealt to units or Leaders; it does not absorb `lose_life`; it does not prevent Debt or any loss of life. |
| Expiry | All Ward on a player expires at **step S6 of that player's next Start Phase** (before Debt collection and start-of-turn triggers); emit `ward_expired` (seat, amount). Ward does not carry over. A unit's Ward is not in launch vocabulary; unit damage prevention is reserved. |
| Timing examples | Ward gained on your turn protects through each opponent's turns until S6 of your next turn. Ward gained during an opponent's turn expires at S6 of your next turn — it covers the current combat/round, then is gone. |
| Shield | `shield` is retired from reset content. New cards must not reference or generate Shield. Legacy `shield` behavior remains only in the archived legacy fixture path; if both somehow exist, Ward absorbs before legacy Shield (implementation safeguard; never occurs in reset). |

#### 3.2.3 Command (`command`) — Military banked currency (Proposed)

- Public player counter; starts 0; **cap 5** (excess ignored, logged); persists across turns; not a resource.
- Gain via **Command N** or explicit “gain N Command”; spend via `spend_counter{command, N}` as a cost on abilities (called “Command abilities” or “tactics”; never a card type called Order).
- Legal only with full amount; no partial payment; resources cannot substitute; spending emits `counter_removed{command, reason: cost}`.
- Launch sink budget: ≥4 Command sinks in the Military pool, ≥2 of them on non-Leader, non-Doctrine cards (Units/Directives/Infrastructure), so the mechanic is not Leader-locked.
- Command N triggers on `unit_deployed` (entering from your hand) only: not tokens, not reanimation/blink/return, not a Leader deployed from Leader Zone (a Leader that wants Command uses an explicit ability).

#### 3.2.4 Leverage (`leverage`) — Underworld banked currency (Proposed)

- Public player counter; starts 0; **cap 6** (excess ignored, logged); persists; not a resource. Never named a synonym for Debt in docs or card text.
- Gain via **Extort N**, card effects, Doctrine/Leader abilities; spend via `spend_counter{leverage, N}` on explicit “Spend N Leverage: …” abilities only. No variable “spend all Leverage” effects. No refund loops.
- Launch sink budget: ≥4 Leverage sinks in the Underworld pool, ≥2 non-Leader/non-Doctrine; typical costs 2–4 Leverage (pin a blocker, deal 3 damage to a unit, destroy/remove a small Infrastructure, create a Citizen token, return a Unit to hand).
- Cap overflow telemetry required (`leverage_overflow`); AI must value holding past thresholds.

#### 3.2.5 Mandate — cut

No `mandate` counter, no Requisition keyword, no Mandate costs/sinks at launch. `command` and `leverage` are the only new banked counters.

#### 3.2.6 Resources (accepted baseline, unchanged)

Per-faction `capacity`/`available`, generic pool, start 1 primary, refresh at Start (S2), no carry-over, exact payment, generic pays only generic. **Processing** remains the only uncapped capacity engine (see §3.6). No printed net-positive capacity ramp or extra processing in alpha without an explicit designer exception (UF-U8 default: none; any one exception must cost a card + real resources, max +1/turn).

### 3.3 Card state: ready/committed, Exert, damage, counters, Pin, capability flags

- **Ready/committed (P-06, accepted):** cards enter ready; attacking or blocking commits them; a committed card cannot attack or block until it becomes ready (Start S5 or effect). A card that changes zone enters ready (summoning sick).
- **Summoning sickness (P-06, accepted):** a unit/Leader cannot attack and cannot pay a cost requiring it to **commit (exert)** on the turn it entered under its controller's control; it may block normally. Expires at Start S5 of its controller's next turn.
- **Exert (canonical player-facing verb; one cost concept; Proposed):**
  - “Exert [this unit / a friendly unit]” = commit that unit as a cost. Eligibility: battlefield permanent you control, card type Unit (or deployed Leader only if text says so), **ready**, **not summoning sick**. Pinned units **may** be exerted (Pin only forbids attacking and blocking).
  - The unit becomes committed; emits `unit_committed{reason:"exert"}`; it does not trigger attack/block events and does not attack. Emitting `counter`/battlefield triggers that key on becoming committed may observe the event (no launch card does).
  - **Engine mapping:** cost component `commit` (compiler alias `exert`); event `unit_committed` with `reason` ∈ {`attack`, `block`, `exert`, `effect`}; `unit_ready` emitted only when a card transitions committed → ready. `unit_exerted` is a compiler alias/filter only and is **not** emitted.
  - This overrides Government NP-5 (“sick can exert”); Industry PC-2’s rule (sick cannot commit as a cost) is canonical.
- **Damage:** marked on units/Leaders; lethal = toughness minus damage already marked; destroyed at next resolution checkpoint; all damage clears at End Phase (P-06). Power floor 0 for damage; negative power deals 0; a unit with toughness ≤ 0 is destroyed at the next checkpoint.
- **+1/+1 counters (`+1/+1`):** the only launch card counter. Each adds +1 power and +1 toughness to derived stats. Add/remove emit `counter_added`/`counter_removed`; **moving** counters emits `counter_moved` only (never `counter_added`/`counter_removed`). Counters are removed when a card leaves the battlefield (zone change); tokens with counters cease to exist with them. Permanent “gets +N/+N permanently” text is retired: all new permanent growth uses +1/+1 counters. Base stats are never mutated by reset content.
- **Pinned (`pinned`):** status on a battlefield unit or deployed Leader. A pinned card cannot be declared as an attacker or blocker; it can be targeted, damaged, destroyed, and may activate abilities (including exert-based abilities). Pin does not stack; re-pinning a pinned card has no additional effect. Clears at Start S5 of its controller's next turn and whenever it leaves the battlefield (`status_removed` emitted). Because the clear happens at the victim's next Start, Warrant (attack trigger) removes a blocker for the current combat; the victim can act normally on their own turn.
- **Capability flags (token intrinsics only at launch):** `cannot_block` (cannot be declared as a blocker) and `must_attack` (must be declared as an attacker in each of its controller’s Combat Phases if able). “If able” = on battlefield, ready, not summoning sick, not committed, not pinned, and at least one legal defending player exists. `must_attack` is enforced in legal-action validation; controller still chooses target player. Flags are token-definition capabilities, not removable statuses in launch.

### 3.4 Tokens

- Tokens are created by effects (`create_token`), exist only on the battlefield, are Unit permanents while there, are not cards, are not in any deck/hand/zone list except battlefield, and **cease to exist** when they leave the battlefield (no Graveyard, no hand, no exile; they are never returned to hand).
- Entry: tokens enter **ready with summoning sickness** (they may block immediately; they cannot attack or be exerted on the turn created). Creation emits `token_created` (profile id, count, controller) and `permanent_entered_battlefield{reason:"token"}` per token. Tokens **never emit `unit_deployed`**, never trigger “when this unit enters from your hand” (Muster/Command/Refit/Buyout), and never trigger `unit_processed`.
- Tokens cannot be processed; can be chosen for sacrifice costs/effects (`unit_sacrificed` emitted, then they cease to exist); can receive +1/+1 counters and move counters (Refit); can be destroyed (destroyed token simply ceases to exist, no Graveyard event).
- Tokens have no abilities/keywords by default. Granting abilities to tokens is not used in launch alpha; if ever used, guard against Fallback/ETB self-replacement loops (destroyed-nontoken guards).
- **No token enters attacking or committed at launch.** No per-attack token creation. No repeatable free token blocker engine without cost/limit (Assemble costs the source’s combat turn; Racket-like text capped to one source and not printed as a keyword).
- Token profiles are listed in §1.4.

### 3.5 Life, damage, life loss, elimination

- “Deal N damage to a player”: absorbed by Ward (1-for-1), remainder reduces life; emit `damage_dealt{kind}` and `ward_absorbed` as applicable. Combat damage has `kind:"combat"`; effect damage `kind:"effect"`.
- “Lose N life”: **not damage**; bypasses Ward; reduces life directly; emits `life_lost` with cause (`debt`, `effect`, `cost`; `edict` is reserved only for the deferred Edicts module and never emitted at launch). All non-combat drain/tax/penalty text must compile to `lose_life` (content lint checks text ↔ op alignment; text saying “loses life” may never compile to `deal_damage`).
- A player at 0 or less life is eliminated at the next elimination checkpoint (after each effect/damage batch and after Start S7 and other life-loss effects).
- Empty-deck draw = elimination (P-10). No life gain on Industry/Commerce/Underworld at launch baseline; Government defensive above.

### 3.6 Processing and capacity (accepted baseline; kept unchanged)

- Once per turn (during either Development Phase; single shared allowance across both), the active player may **process** one Unit card from hand into their public Processing Zone; it grants +1 capacity (and +1 available immediately) in its faction (dual-faction: chosen faction). Only Unit cards; tokens never.
- A processed card leaving the Processing Zone for any reason removes exactly 1 capacity in its recorded faction (available clamps), emits `processing_left`, and its processed-faction marker clears. See §3.7 for `unit_processed` event definition.
- `unit_processed` is emitted once per processed card when a Unit card is moved from hand to Processing Zone by the **process action or an explicit additional-processing effect**; it is **not** emitted on recall/re-entry/other moves. Compiler alias: `card_processed`.
- `processing_left` is canonical (compiler alias `card_left_processing`): emitted whenever a card leaves the Processing Zone by any effect/action.
- No new capacity/ramp effects in reset alpha without explicit approval; the launch economy is 1 primary resource + once-per-turn processing. Any future capacity effect is capped at +1/turn, costed, and cannot be generic if printed as a replacement for pips.

### 3.7 Turn structure and canonical Start Phase pipeline

Phases are **Start → Draw → Development → Combat → Post-Combat Development → End** (P-05 plus accepted designer directive 2026-12-28; canonical phase id `post_combat_development`). The reset adds deterministic sub-steps only where the launch mechanics require them. Both Development Phases share the turn's processing/Doctrine/limits allowances; until-end modifiers and combat damage clear only at End.

**Start Phase (canonical order; Accepted 2026-12-27; Edicts deferred by D-11):**

| Step | Action | Events / notes |
| --- | --- | --- |
| S1 | Start Phase begins | `phase_started{phase:"start"}` |
| S2 | **Refresh:** active player’s resources refresh to capacity (available = capacity). | P-01 |
| S3 | **Second-player initiative** (format-configurable, D-08): if active player is the designated initiative seat and the turn count is within the configured number of turns, add +1 temporary capacity and +1 available in their primary faction, tagged for expiry. | `resource_capacity_gained{source:"initiative"}`; not a card resource; removed at End E3 |
| S4 | **Per-turn reset:** reset once-per-turn allowances (processing, Doctrine activation, limits ledger for this turn) and open the new turn’s once-per-turn window. | `turn_started` is emitted at S8 (after cleanup) |
| S5 | **Ready and clean:** all active player’s battlefield cards become ready; clear Pin; summoning sickness ends for cards that entered before this turn. | `unit_ready` on committed→ready; `status_removed` for cleared pins |
| S6 | **Ward expiry:** remove all Ward from the active player. | `ward_expired` |
| S7 | **Debt collection:** pay up to available primary; unpaid → `lose_life`; **all Debt then clears (paid and unpaid, one-shot obligation)**; elimination check. | `debt_paid`, `debt_unpaid`, `life_lost`; elimination ends turn if active player is eliminated |
| S8 | **Start-of-turn triggers:** `turn_started` is emitted for the active player; start-of-turn abilities (including Assemble N, start-of-turn tax/roll card text) are queued APNAP and resolve with player-chosen order. | `turn_started`; standard trigger batch rules |
| S9 | Start Phase ends; Draw Phase begins. | `phase_started{phase:"draw"}` |

Design notes: ready/pin/sickness cleanup (S5) occurs before Ward expiry (S6) and Debt (S7) so start-of-turn triggers and actions see the correct ready state; Ward expiry occurs before Debt and start triggers so expired Ward never absorbs new-turn penalties; Debt uses `lose_life` which bypasses Ward anyway. There is **no Edict step at launch** (D-11 deferred Edicts; a reserved Edict step would insert after S7 only if a future designer-approved module is built, with Defy penalties restricted to `lose_life`/Debt/token creation). Existing legacy content order is superseded only for reset; legacy fixtures keep archive behavior.

**Draw Phase:** active player draws one card except the first player’s first turn (P-04); draw triggers resolve. Initiative bonus does not change draws at launch (extra-first-draw alternative remains an untaken escalation lever).

**Development Phases:** pre-combat Development and Post-Combat Development both follow accepted §5.1 of GAME_RULES with the same action menu and shared once-per-turn allowances; no `repeal_edict` action at launch (Edicts deferred by D-11; action reserved); exert is paid inside ability costs, not a standalone action; process action once per turn total.

**Combat Phase:** §3.8.

**End Phase (canonical order):** E1 end-of-turn triggers queue/resolve; E2 “until end of turn” modifiers expire (including Mobilize/Collect/Vigil power changes); E3 remove temporary initiative bonus (capacity and remaining available clamp at 0); E4 damage clears from surviving units/Leaders; E5 `turn_ended`; turn passes. Elimination is checked after E1–E4 as needed.

### 3.8 Combat, Breakthrough, Vigil, and block-trigger window

Combat baseline is **P-06 as accepted** with the 2026-12-28 simultaneous-declaration directive: **all attackers are declared together in one atomic declaration** (each attacker targets a defending player, attackers committed, no withdrawal, no later additions), and after attack triggers **all defending players submit all blockers simultaneously** in any order for the entire combat (each blocker blocks one attacker targeting its controller, unlimited blockers per attacker, attacker orders blockers, lethal-first assignment, simultaneous damage, damage clears at End). Per-defender block submissions are held hidden from other seats (`block_submissions` redacted in PlayerView) until every defender has submitted; then the complete block set is committed/revealed together and triggers `unit_blocks`/`unit_blocked` before damage. This directive coexists with the D-10 combat extensions below (Breakthrough and block-trigger window/Vigil):

1. **Attack-declaration trigger window (existing):** after attackers are declared and committed, `attack_declared` (army-level, once per declaration), `unit_attacks` (once per attacker), and `attacked` (once per defending player per declaration) are queued and resolved before blockers. Assess/Warrant/Collect/Extort resolve here. A `unit_attacks` trigger resolves even if its attacker is later blocked or destroyed this combat.
2. **Block declaration (simultaneous):** all defending players submit their complete block set (`assign_blockers`) or `skip_blocks` simultaneously in any order, subject to `cannot_block`/pinned/ready/committed rules; each defender only assigns blockers to attackers targeting them. Submissions stay hidden from other seats until every defender has submitted (duplicate: `BLOCKS_ALREADY_SUBMITTED`; non-defender/out-of-turn: `NOT_DEFENDING_PLAYER`; stale: `NOT_IN_COMBAT`). Once all submit, all chosen blockers commit and all block declarations are revealed together in APNAP order; then `unit_blocks` is emitted once per blocker (subject = blocker, context = blocked attacker), `unit_blocked` once per attacker that has ≥1 blocker (only if a card uses it), and the block-trigger window opens.
3. **Block-trigger window (new, narrow):** immediately after **all** defending players have submitted and the complete block set has been revealed together, and before combat damage is calculated, queue and resolve all `unit_blocks`/`unit_blocked` triggers (APNAP; player-chosen order). This is where **Vigil N** applies its −N power. No stack, no priority passes, no new player decisions except existing trigger-order choices. If a source leaves play or the attacker is no longer attacking/on battlefield at resolution, the trigger does nothing. Multiple Vigil triggers stack additively (power may go below 0; damage uses 0 floor). Power changes apply to the attacker’s damage to every blocker and to Breakthrough excess.
4. **Damage:** for each blocked attacker, the controller orders its blockers; lethal damage = toughness minus damage already marked; assign lethal in order before any next blocker. A blocked attacker without Breakthrough can assign excess only to its last blocker, never to the player.
5. **Breakthrough N (blocked attacker, only):** after lethal damage is assigned to every blocker in order, let `L = sum(lethal for each blocker)` and `X = max(0, power − L)`. If `X > 0`, the attacker assigns `min(N, X)` damage to the defending player and the remaining `X − min(N, X)` excess to the last blocker (normal excess rule). Total assigned damage equals the attacker’s (non-negative) power. **No choice/prompt**; the game applies the maximum allowed to the player. If the attacker is unblocked, Breakthrough does nothing (it already deals full power to the player). If power ≤ L, no damage reaches the player. Damage dealt to the player this way is ordinary **damage** (absorbed by Ward; not life loss). Cap is N per combat per attacker. If an attacker attacks multiple times (no launch effect allows this), each combat is a separate cap window.
6. **Edge rules:** an attacker with Vigil-reduced power uses final power for both lethal/excess; a destroyed blocker still dealt its damage (simultaneous); `must_attack` tokens are included in attack declarations per §3.3; a player with only forced attackers still declares them if any legal; the attack-step “no attacks” path is unavailable while a ready able Conscript exists.

### 3.9 Costs, limits, trigger order, simultaneity

- **Cost components (launch):** `resources{generic, pips}`, `commit` (= Exert; source or chosen friendly unit), `sacrifice` (selector), `discard` (selector, from own hand), `exile` (selector), `lose_life` (controller), `spend_counter` (player counter + amount, atomic; no partial), `remove_counter` (card counter + amount). Costs are paid as part of the action/trigger; a failed payment rejects the action/target choice with no state change for resolved activated/played actions (rules text target selection before payment per §10.1; optional trigger costs offered at resolution).
- **Kind split:** `sacrifice` is not destruction (no destroy triggers; emits `unit_sacrificed`/`permanent_sacrificed`; Leader returns to Leader Zone with +2 generic tax). `exile` is not destruction. `discard` from hand moves to Graveyard; tokens are never in hand.
- **Optional “you may” effects:** a `may` node contains all dependent “if you do” effects in its `then` block (no separate `if_do` node). Optional triggers with a cost offer one `pay_cost` decision at resolution only if affordable and at least one legal outcome exists; declining/unaffordable produces no state change, pays nothing, and consumes no limit. Auto-decline optional triggers with zero legal choices (no prompt).
- **Limits ledger:** `per_turn` (once per **global turn** — current engine semantics, kept to avoid migration risk; a card that means the controller’s turn says “once during your turn”) and `per_game`, keyed by (seat, source/ability or shared allowance, key). Processing and Doctrine activation allowances remain the existing shared once-per-turn allowances. Reset timings are documented in §3.7.
- **Trigger order:** APNAP (active player’s triggers first, then other players in turn order); each player orders their own triggers when ≥2 are pending at the front of the queue; simultaneous triggers are queued once per event instance (one event per change, not per target). Digital default ordering hints (UI/AI) are implementation choices; they never alter who chooses.
- **State-based cleanup:** after every effect/combat batch, at the resolution checkpoint: apply, destroy lethal/toughness ≤0, check elimination/victory, queue triggers, resolve; repeat.

### 3.10 Selectors, conditions, target scopes, and FFA conventions

- **Named selectors:** each ability declares named selector slots (`selectors: {slot: {zone, controller, kinds, filters, count, chooser, all}}`), referenced by effects; no positional parallel target arrays; one selector can yield multiple targets. The same resolver serves effects, triggers, static auras, legal actions, and UI option lists.
- **Controller relations:** `self`, `friendly`, `opposing`, `any`, `owner`, `event_subject`, `defending_player`, `attacking_player`, `active_player`, `target_player`. `friendly/opposing` are relative to the ability’s controller at resolution.
- **Launch filters/predicates (closed registry; canonical names):** `power_lte`, `power_gte`, `toughness_lte`, `toughness_gte`, `has_counter` (`+1/+1` ≥ N), `player_counter_gte` (debt/ward/command/leverage), `unit_count_gte`, `is_token`, `is_ready`, `is_committed`, `is_summoning_sick`, `is_attacking`, `is_blocking`, `has_status` (`pinned`), `has_keyword` (read-only), `entered_this_turn`, `faction_any`, `subtype_any`, `cost_lte` (reserved). No one-off named conditions are introduced for cards; they compile to the expression grammar (`count`, `ref`, comparisons, `all/any/not`, `has_status`, `has_counter`, `is_token`, `card_kind`, event fields).
- **Stat comparisons** use current effective values (base + +1/+1 counters + modifiers), evaluated at the moment specified (Warrant at resolution; lethal at damage assignment).
- **Hidden-information rule:** filters/counts may never read an opponent's hidden zones (hand, deck, face-down Operations) and fail closed if asked. Launch contains no private look/search; all decisions use own hand and public zones. **Updated 2026-12-28:** the narrow own-deck `look_top_select`/`search_deck`/`mill_cards` + owner-only `hidden_zone_search` subset is designer-approved for future content (registry 0.15.0, see 10 addendum); live alpha content uses none, and opponent hidden zones remain strictly unreadable/unsearchable.
- **Player scope tokens:** `defending_player` (the player targeted by this attacker/attack), `attacking_player` (the opponent who declared the attack/triggering attacker), `target_opponent`, `each_opponent` (only where explicitly written). **FFA default:** recurring Debt gain, life loss, and drain default to **defending player** or **target opponent**; “each opponent” is allowed only for fixed, bounded, once-per-turn/one-shot effects (e.g., a finisher), never on per-attack triggers or repeated start-of-turn pings. Teammates are never hit/helped unless explicitly stated.
- **Card text ↔ op alignment (lint):** “deals N damage” → `deal_damage`; “loses N life” → `lose_life`; “gains N Debt” → `add_counter player debt`; “gain N Ward” → `add_counter player ward`; “gain N Command/Leverage” → `add_counter player <id>`; “Spend N Command/Leverage” as cost → `spend_counter`. Card text must not use a retired/alias name.

### 3.11 Decision protocol (launch)

- One active pending decision at a time plus serializable resolution frames (plain data; no closures). `answer_decision` (or typed hot-path combat/trigger-order actions) is the only way to answer; stale/duplicate/out-of-turn/unknown answers are rejected with stable error codes and no mutation.
- Decision kinds (v1): `choose_cards` (own hand or public zone, min/max), `choose_mode` (resolution-time unless a played card needs mode-specific costs/targets; modes with no legal effect are excluded), `choose_targets`, `confirm` (yes/no), `pay_cost` (optional trigger cost), `order_items` (existing blocker/trigger ordering). No `distribute`, no `offer`, no opponent-seat decision, no hidden-zone choice at launch. **Updated 2026-12-28:** 7th kind `hidden_zone_search` added for owner-private own-deck selection only (registry 0.15.0; see 10 addendum); opponent hidden-zone choice remains banned.
- **Auto-resolution:** mandatory decision with exactly one legal option → auto-resolve and log; optional with zero legal options → auto-decline (silent skip); optional with one option → normal one-option `confirm`/`pay_cost` only if declining is meaningful; trivial no-choice effects never prompt.
- **Caps & prompt budget (Proposed targets, measured in sim/telemetry):** no chain of >2 mandatory decisions inside one resolution; ≤2 modes/≤3 selectors per ability; the intended play pattern adds **≤1.5 extra prompts per player-turn** (decisions beyond attack/block/phase actions; hard review >3.0), and median actions per player-turn 6–10. Every new decision kind needs a bot default policy and UI modal before content uses it.
- **PlayerView:** remove `seed` from every seat view; project pending decisions/options per seat; project derived stats/counters/statuses, not copied definitions; UI never computes rules. Hidden-info leak tests scan all seat views for seed, opponent hidden card ids, and unprojected decision options.

### 3.12 Canonical event contract

Every event payload uses: `event_id`, `type`, `actor_seat`, `subject` (affected card instance id or seat), `source` (causing card instance or null), `controller` (source controller), `amount`, `context{}` (reason, phase, etc.), `turn`, `phase`. `source` = causing card; `event.subject` = affected object; relationship filters (`subject == source`, `controller != active_seat`) are event_filter expressions.

| Canonical event | Fires when / context | Used by (launch) | Aliases (compiler only) |
| --- | --- | --- | --- |
| `turn_started` | Start step S8; `active_seat` | Assemble, start-of-turn texts | `opponent_turn_started`/`any_turn_started` → `turn_started` + filter |
| `turn_ended` | End step E5 | (telemetry) | — |
| `phase_started` / `phase_ended` | Each phase boundary; `phase` | telemetry/Operations | — |
| `unit_deployed` | A Unit **card** is deployed from hand to battlefield (play action; not tokens, not reanimation/blink/return, not Leader) | Muster, Command, Refit, Buyout | “deploy from hand” wording |
| `infrastructure_deployed`, `leader_deployed` | Keep existing separate deploy events | legacy/other | — |
| `permanent_entered_battlefield` | Any permanent (card or token) enters the battlefield; `reason` ∈ `deploy_from_hand`, `token`, `reanimate`, `blink`, `return`, `play_infrastructure`, `leader_deploy` | generic “enters” card text; tokens | `enters_battlefield`, `ETB` |
| `token_created` | Token(s) created; `token_profile`, `count`, `controller` | telemetry, token payoffs | — |
| `unit_processed` | A Unit card is moved from hand to Processing Zone by the process action or an explicit extra-processing effect; `actor_seat`, `card`, `faction`, `source` | Mobilize | `card_processed` → `unit_processed` |
| `processing_left` | Card leaves Processing Zone by any effect; `card`, `faction`, `reason`, `destination` | reclaim/capacity telemetry | `card_left_processing` → `processing_left` |
| `attack_declared` / `unit_attacks` | `attack_declared`: controller-level once per declaration (attacker list); `unit_attacks`: once per declared attacker (subject = attacker, `defending_player`) | Assess, Warrant, Collect, Extort | `this_attacks` → `unit_attacks` |
| `attacked` | Once per defending player per attack declaration that targets them (attacker list, attacking player) | card-text Reprisal; one-shot law Directives | per-attacker variants are card text, not events |
| `unit_blocks` | Once per blocker after block declaration (subject = blocker, `attacker`) | Vigil | `blocks`, `this_blocks` → `unit_blocks` |
| `unit_blocked` | Once per attacker that has ≥1 blocker (subject = attacker, blocker list) | emit only if a launch card uses it | `becomes_blocked`, `unit_becomes_blocked` → `unit_blocked` |
| `damage_dealt` | Any damage dealt; `source`, `target`, `amount`, `kind` ∈ `combat`/`effect` | telemetry, card payoffs | `combat_damage_dealt`, `this_deals_combat_damage`, `unit_deals_combat_damage` → `damage_dealt{kind:"combat"}` |
| `life_lost` / `life_gained` | Life total changes; `seat`, `amount`, `cause` (`debt`, `effect`, `cost`; `edict` reserved only for the deferred Edicts module, never emitted at launch) | Debt, drain payoffs | — |
| `ward_absorbed` / `ward_expired` | Ward absorbs damage / expires at S6; `seat`, `amount`, `source` | Ward telemetry | `shield_absorbed` legacy only |
| `counter_added` / `counter_removed` / `counter_moved` | Card or player counter change; `target`, `counter_id`, `amount`, `reason`; `counter_moved` must not emit added/removed | Buyout (+1/+1), Command/Leverage gain/spend, Refit | `counter_changed`, `leverage_spent`, `gain_command` etc. → generic counter events |
| `status_added` / `status_removed` | Named status changes; `target`, `status_id` (`pinned`) | Warrant/pin/clear | — |
| `unit_committed` / `unit_ready` | Readiness changes; `unit`, `reason` (`attack`, `block`, `exert`, `effect`) | Assemble (exert), telemetry | `unit_exerted` → `unit_committed{reason:"exert"}` |
| `unit_destroyed` / `permanent_destroyed` / `leader_destroyed` | Destroyed by lethal damage/destroy effect (not sacrifice/exile/return/processing); destroyed unit snapshots abilities before leaving | Fallback | — |
| `unit_sacrificed` / `permanent_sacrificed` / `leader_sacrificed` | Sacrificed as effect/cost (tokens vanish after emitting `unit_sacrificed`; Leaders to Leader Zone + tax) | Buyout, card text | `scrap` → `sacrifice` |
| `card_entered_graveyard` / `card_discarded` / `card_drawn` / `card_exiled` | Zone changes (non-token cards; tokens never enter Graveyard) | card text, telemetry | — |
| `card_played` / `ability_activated` / `operation_triggered` / `operation_resolved` | Play/activation/Operation lifecycle (must actually emit if in registry) | Operations, telemetry | — |
| `resource_capacity_gained` / `resource_spent` | Resource pool changes; `seat`, `resource`, `amount`, `source` | processing, initiative, telemetry | `resource_available_gained` only for temporary (not launch) |
| `debt_added` / `debt_paid` / `debt_unpaid` | Debt lifecycle; `seat`, `amount`, `cause`; paid/unpaid at most once per payer per S7 (and card-payment once per resolution) | Assess/Collect/Debt payoffs | `debt_collected` → `debt_paid`/`debt_unpaid`; `debt_defaulted` → `debt_unpaid` |
| `edict_created` / `edict_complied` / `edict_defied` / `edict_removed` | **Reserved expansion module only — deferred by D-11 (not emitted at launch)**; `subject`, `edict_id`, `issuer`, `amount`; removed reason `repealed`/`issuer_left`/`eliminated` | — (no launch card; future module only) | `edict_repealed` → `edict_removed{reason:"repealed"}` |
| `player_eliminated` / `game_ended` | Lifecycle | telemetry | — |

Rules: one event per change (not per target in a batch); `unit_destroyed` and `card_entered_graveyard` both fire for a destroyed non-token unit (documented double); `debt_unpaid` additionally emits `life_lost{cause:"debt"}` and must not double-fire triggers; `counter_moved` never emits add/remove; events are deterministic and ordered by fixed seat/instance order.

### 3.13 Edicts — reserved expansion module (deferred by D-11)

**Status: RESERVED — deferred to post-alpha expansion (D-11 resolved to option B, accepted 2026-12-27). NOT built in reset alpha.** Edicts are not part of launch rules, content, engine scope, Start pipeline, actions, events, or life-loss causes; there is no Edict step, no `repeal_edict` action, no `issue_edict` hook, no Edict definitions, and no `edict_*` events at launch. Government's launch identity uses shared mechanics (Muster/Assess/Warrant, Ward/Debt/Exert, Reprisal card text) plus one-shot "law" Directives. This specification is retained **unchanged as the starting point for a future designer-approved expansion module**, which requires a new decision, registry PR, engine/tests/probe/weight/AI/UI work, and G-R2/G-R6 compliance (cut something of comparable weight).

If a future module is approved, the reserved design is:

- **Edict** = public, named, player-attached obligation (status entry on the subject player, not a card/zone/permanent). Stored in a per-player list with `edict_id`, `subject_seat`, `issuer_instance_id` (or null for Directive-issued), `created_turn`.
- **Definition fields:** `id`, `name`, `comply` (cost the subject may pay at the reserved Start step), `defy` (effect if not complying: `lose_life` and/or `add_debt`/create token — never damage, never Shield), `repeal` (cost during the subject’s Development Phase).
- **Caps:** at most **1 Edict of each name per subject**; at most **2 Edicts per player** total at any time. An Edict that would be applied beyond the cap is not applied (logged wasted). Candidate definitions (2, numbers for future tuning): **Tax Lien** — Comply: pay 1 primary-faction resource; Defy: lose 2 life; Repeal: pay 2 generic. **Census Writ** — Comply: pay 1 generic; Defy: the issuer creates a 1/1 Citizen token; Repeal: pay 2 generic. Defy never grants Mandate (cut).
- **Reserved Start step (would insert after S7):** for each Edict on the active player in creation order, Comply or Defy (if Comply unaffordable, auto-Defy with no prompt). The Edict remains after either choice. One active decision per Edict; no other prompts at that step.
- **Issuer link:** an Edict created by a permanent (Unit/Infrastructure/Leader) ends immediately when that issuer leaves the battlefield (`edict_removed{reason:"issuer_left"}`); Edicts created by a Directive/Operation have no issuer link and persist until repealed/eliminated. Edicts cannot be created on yourself; only opposing players.
- **Repeal:** during the subject’s Development Phase, the subject may take the validated `repeal_edict` action on one Edict on themselves, paying its repeal cost; removes the Edict (`edict_removed{reason:"repealed"}`). Any number of repeals per turn is limited only by resources (or the card text; default any number).
- **Events:** `edict_created`, `edict_complied`, `edict_defied`, `edict_removed` (reserved only; not emitted at launch).
- **No cross-faction Edict cards at launch**; if ever approved, only chosen issuers print them. Generic issue effects are written through a closed library hook (`issue_edict edict_id`), not a per-card op.
- **Dialogue with the core request primitive:** Edicts are **not** `Demand`/`Offer`; the generic opponent-choice primitive is still deferred. Edicts use only own-seat start-phase decisions (subject chooses Comply/Defy on their own turn) + a Development action (repeal).

---

## 4. Launch keyword definitions (canonical)

Conventions for all 13 keywords: allowed on **Unit** cards in reset alpha (Leader/Infrastructure/etc. keyword usage is not part of alpha; hand-author ordinary abilities instead). Trigger-condition `source == subject` is implicit for “this unit” triggers. `N` is a positive integer validated per template. Keywords never nest or grant other keywords at launch. All keywords are **ownerless**: any card of any faction may use any keyword.

### 4.1 Muster N — `muster`

- **Rules text:** *Muster N (When this unit enters from your hand, create N 1/1 Citizen tokens.)*
- **Canonical template:** `triggered { trigger: unit_deployed, event_filter: subject == source, effects: [create_token(citizen_token, count = N, controller = ability.controller)] }`.
- **Params:** `N` ∈ {1, 2} (range 1–2; N=2 on higher-cost bodies only). Target scope: none. Cost: none (part of the body’s printed cost). Limits: once per enter-from-hand (each deployment occurrence).
- **Flagship/cross:** Government primary (2–3 cards); ≥1 non-Government cross-exemplar in alpha.
- **Edge cases:** tokens never trigger Muster themselves (`unit_deployed` only for cards from hand); reanimating/blinking/returning this unit does not retrigger; tokens can block immediately, cannot attack/exert this turn; Muster does not trigger on processing; if the controller has no battlefield space concept, no limit; N fixed at compile.
- **Engine deps:** `unit_deployed` self-trigger, `create_token` with neutral profile, token rules.

### 4.2 Assess N — `assess`

- **Rules text:** *Assess N (Whenever this unit attacks, the defending player gains N Debt.)*
- **Canonical template:** `triggered { trigger: unit_attacks, event_filter: subject == source, effects: [add_counter(player_defending, debt, N)] }`.
- **Params:** `N` ∈ {1, 2} (N=3 only on approved elite cards). Target scope: the defending player = the player targeted by this attacker (not “each opponent” in the keyword). Cost: none. Limits: once per attack declaration of this unit.
- **Flagship/cross:** Government primary (3–4 cards total incl. non-keyword Debt sources); Commerce 1–2 cards (absorbs former Toll). Retire `toll`.
- **Edge cases:** trigger resolves before blockers and even if the attacker is blocked/destroyed later; Debt is clamped at 2 (overflow logged, no life-loss conversion); in multi-defender combat each attacker uses its own target; if a card has “each opponent gains N Debt” that is explicit card text and must be FFA-tested; attack-trigger density is capped by pool guardrail (§7).
- **Engine deps:** `unit_attacks`, player counter add with cap, Debt library hook.

### 4.3 Warrant N — `warrant`

- **Rules text:** *Warrant N (Whenever this unit attacks, you may pin target opposing unit with power N or less.)*
- **Canonical template:** `triggered { trigger: unit_attacks, event_filter: subject == source, optional: may, selector: { target: opposing_unit, count: 1, filters: [power_lte(N)] }, effects: [add_status(pinned, target)] }`.
- **Params:** `N` ∈ {1, 2, 3}. Target scope: up to one opposing unit or deployed Leader (leaders are units for targeting); power is effective power at resolution; if no legal target, the optional trigger auto-skips (no prompt). Cost: none. Limits: once per attack declaration; pin duration per §3.3 (clears at victim’s next Start S5 / leaving battlefield; does not stack).
- **Flagship/cross:** Government primary (2–3 cards); optional 1 non-Government cross-exemplar at launch.
- **Edge cases:** resolves in attack-trigger window before blockers, so the pinned unit cannot block this combat; if the target leaves or grows above N before resolution, the effect does nothing (target still was legal when queued; current rules for lost targets); pin does not prevent activated abilities/exert; no “pin-lock” across the victim’s own turn because of S5 clear; Warrant on a token/Leader enemy allowed; simultaneous multiple Warrants from multiple attackers resolved in chosen order.
- **Engine deps:** `unit_attacks`, optional `may`, selector filter `power_lte`, `add_status(pinned)` + cleanup.

### 4.4 Command N — `command`

- **Rules text:** *Command N (When this unit enters from your hand, gain N Command.)*
- **Canonical template:** `triggered { trigger: unit_deployed, event_filter: subject == source, effects: [add_counter(player_self, command, N)] }`.
- **Params:** `N` ∈ {1, 2}. Target scope: controller. Cost: none. Limit: per enter-from-hand. Player counter cap 5; excess wasted and logged.
- **Flagship/cross:** Military primary (2–3 cards generating Command, e.g., officers); ≥1 non-Military card that spends (or generates) Command is recommended to prove genericity.
- **Edge cases:** tokens/blink/reanimate/Leader-from-Leader-Zone do not trigger; a token copy (none at launch) would not trigger; spending Command is a separate cost on abilities (`spend_counter`), never a resource payment; counter persists across turns; player eliminated → Command removed with player.
- **Engine deps:** `unit_deployed` self-trigger, player counter `command` cap 5, `spend_counter` cost, Command sinks.

### 4.5 Vigil N — `vigil`

- **Rules text:** *Vigil N (When this unit blocks, the blocked attacker gets −N power until end of turn.)*
- **Canonical template:** `triggered { trigger: unit_blocks, event_filter: subject == source, effects: [modify_stats(power = -N, toughness = 0, target = event.attacker, duration = until_end_of_turn)] }`.
- **Params:** `N` ∈ {1, 2}. Target scope: the attacker blocked by this blocker (no choice). Cost: none. Limit: once per block declaration of this unit.
- **Flagship/cross:** Military primary (2–3 cards); optional 1 cross-exemplar (e.g., Government garrison clerk). Block-trigger window per §3.8(3).
- **Edge cases:** resolves after all blockers are declared and before lethal/damage; applies to attacker’s power for damage to all blockers and for Breakthrough excess; multiple Vigil blockers stack additively; power may go below 0 (damage floor 0); if the triggered source leaves play before resolution or the attacker is no longer in combat, the effect does nothing; Vigil does not commit the blocker extra (blocking already committed it); Vigil works with `unit_blocks` only, not “becomes blocked”; no Suppression status exists; the modifier expires at End E2.
- **Engine deps:** `unit_blocks`, block-trigger window (P-06 amendment), temporary `modify_stats` on attacker, effective power recalculation for combat.

### 4.6 Breakthrough N — `breakthrough`

- **Rules text:** *Breakthrough N (When this unit is blocked, up to N excess combat damage beyond lethal damage for its blockers is dealt to the defending player.)*
- **Canonical template:** static combat capability evaluated at damage assignment; see §3.8(5) for the exact formula. No trigger, no prompt.
- **Params:** `N` ∈ {1, 2} (N=3 only on approved elite; cap per attacker per combat). Scope: defending player of this attacker only. Cost: none. Limit: per combat.
- **Flagship/cross:** Military primary (2–3 cards); Industry 1–2 cards (siege/engine reach). This is the **only** new combat keyword at launch.
- **Edge cases:** only while blocked; unblocked = normal full power to player; uses final power after Vigil/temporary modifiers; lethal computed with damage already marked this turn; blocked by multiple blockers: lethal to every blocker in order first, then `min(N, power − total_lethal)` to player, remainder excess to last blocker; damage (not life loss) so Ward absorbs 1-for-1; a blocker that would be destroyed still dealt its damage simultaneously; 0/negative power → 0; “may assign” is implemented as the maximum to player with no prompt (no strategic downside since lethal to blockers is preserved). Requires D-10 approval to amend P-06 §6.4.
- **Engine deps:** combat damage assignment extension + combat preview/AI/UI; replay hash update for combat tests.

### 4.7 Mobilize N — `mobilize`

- **Rules text:** *Mobilize N (Whenever you process a Unit card, this unit gets +N/+0 until end of turn.)*
- **Canonical template:** `triggered { trigger: unit_processed, event_filter: actor_seat == controller, effects: [modify_stats(self, +N, +0, until_end_of_turn)] }`.
- **Params:** `N` ∈ {1, 2}. Scope: source unit (controller benefits); every Mobilize unit you control triggers on each card you process (including extra processing from an approved effect). Cost: none.
- **Flagship/cross:** Military primary (2–3 cards); ≥1 Commerce or Industry cross-exemplar in alpha.
- **Edge cases:** fires only on the process action/extra-processing move from hand to Processing Zone, not on reclaim/recall/return; works even if this unit has summoning sickness (it is a battlefield triggered ability; sickness only blocks attack/commit-cost); multiple Mobilize units each get their own bonus; bonus lasts until End E2; removing this unit from play before resolution fizzles; triggers once per processed card.
- **Engine deps:** `unit_processed` event, temporary `modify_stats`.

### 4.8 Assemble N — `assemble`

- **Rules text:** *Assemble N (At the start of your turn, you may exert this unit. If you do, create N 1/1 Citizen tokens.)*
- **Canonical template:** `triggered { trigger: turn_started, event_filter: active_seat == controller, optional_cost: commit(self), effects_on_pay: [create_token(citizen_token, N)] }`.
- **Params:** `N` ∈ {1, 2}. Scope: controller. Cost: **exert this unit** (ready, not summoning sick; see §3.3; pinned allowed to exert). Limit: one trigger per controller’s Start (S9).
- **Flagship/cross:** Industry primary (2–3 cards); optional 1 non-Industry cross-exemplar (e.g., Government public-works office creating Citizens).
- **Edge cases:** fires at S9 after readying (S5) and summoning-sickness expiry, so a unit deployed last turn can assemble; a unit deployed this turn has no trigger that turn; if the controller cannot exert (already committed by an effect, or somehow sick), no effect; declining leaves the unit ready; exerting commits it (cannot attack/block that turn); tokens enter ready with summoning sickness (can block this turn, cannot attack/exert); tokens never trigger `unit_deployed`; tokens may be created even if this is the only unit; interaction with Mobilize (no processing); no extra capacity; if token defense proves stalling, monitor stalled turns and apply the optional “tokens enter committed” variant only via designer-approved rule change.
- **Engine deps:** `turn_started`, optional pay cost using `commit` component, token creation, `unit_committed{reason:"exert"}`.

### 4.9 Refit N — `refit`

- **Rules text:** *Refit N (When this unit enters from your hand, you may move up to N +1/+1 counters between this unit and one other friendly unit.)*
- **Canonical template:** `triggered { trigger: unit_deployed, event_filter: subject == source, optional: choose (source_selector = self or one other friendly unit; destination = the other; count = 1..min(N, source counters)), effect: move_counter(+1/+1, count) }`.
- **Params:** `N` ∈ {1, 2}. Scope: this unit and one other friendly unit (tokens allowed). Cost: none. Limit: once per enter-from-hand.
- **Flagship/cross:** Industry primary (2–3 cards; pair with set’s +1/+1 counter producers); ≥1 non-Industry cross-exemplar (e.g., Military veteran).
- **Edge cases:** moving is one-direction per trigger (choose source and destination among the pair; move 1..min(N, source count)); no prompt if neither unit has +1/+1 counters or no other friendly unit exists; moving emits `counter_moved` only (never added/removed) so “when a counter is put on” payoffs do not trigger; counters still leave with a card that later leaves the battlefield; moving onto a token allowed (token carries counters until it leaves); blink/return-to-hand-and-redeploy retriggers Refit only if the unit is deployed from hand (returns from battlefield/graveyard are not deploys from hand); counters on a bounced unit are lost before Refit triggers on redeploy.
- **Engine deps:** `unit_deployed`, `move_counter` op + counter registry, selection decision for count/direction (auto-skip trivial).

### 4.10 Collect N — `collect`

- **Rules text:** *Collect N (Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn.)*
- **Canonical template:** `triggered { trigger: unit_attacks, event_filter: subject == source, condition: player_counter_gte(defending_player, debt, 1), effects: [modify_stats(self, +N, +0, until_end_of_turn)] }`.
- **Params:** `N` ∈ {1, 2, 3}. Scope: source unit power only. Condition evaluated at trigger resolution. Cost: none.
- **Flagship/cross:** Commerce primary (2–3 cards); optional 1 Government/Underworld cross-exemplar. `Collect` is **Commerce-only** in name (Government alternate renamed/removed).
- **Edge cases:** if an Assess trigger from the same combat resolves first (same controller orders simultaneous `unit_attacks` triggers), the defender now has Debt and Collect applies; if Collect resolves first or the defender paid all Debt at Start, it does nothing; blocking does not stop the trigger or condition (blocking only stops damage); bonus expires E2; multiple Collect triggers stack; no toughness bonus.
- **Engine deps:** `unit_attacks`, condition on player counter at resolution, temporary power modifier.

### 4.11 Buyout N — `buyout`

- **Rules text:** *Buyout N (When this unit enters from your hand, you may sacrifice another friendly unit. If you do, put N +1/+1 counters on this unit.)*
- **Canonical template:** `triggered { trigger: unit_deployed, event_filter: subject == source, optional: may { cost: sacrifice(other friendly unit), then: add_counter(self, +1/+1, N) } }`.
- **Params:** `N` ∈ {1, 2}. Scope: another friendly unit (not this unit; can be a token; cannot be a non-unit permanent). Cost: optional sacrifice. Limit: once per enter-from-hand.
- **Flagship/cross:** Commerce primary (2–3 cards); ≥1 Industry cross-exemplar.
- **Edge cases:** sacrificing a token makes it cease to exist (still emits `unit_sacrificed`; no Graveyard, no `unit_destroyed`); sacrificing a real unit sends it to Graveyard, `unit_sacrificed` only; no destruction triggers; if no other friendly unit exists the optional trigger auto-skips (no prompt); counters are removed if this unit later leaves the battlefield (no permanent base-stat mutation); counters added emit `counter_added`; blink/return-and-redeploy from hand only; it may sacrifice a unit that is summoning sick, committed, or pinned.
- **Engine deps:** `unit_deployed`, optional `may` with sacrifice cost, `add_counter(+1/+1)`.

### 4.12 Extort N — `extort`

- **Rules text:** *Extort N (Whenever this unit attacks, gain N Leverage.)*
- **Canonical template:** `triggered { trigger: unit_attacks, event_filter: subject == source, effects: [add_counter(player_self, leverage, N)] }`.
- **Params:** `N` ∈ {1, 2}. Scope: controller. Cap 6 (excess logged). Limit: per attack declaration of this unit.
- **Flagship/cross:** Underworld primary (2–3 cards plus Leader/Doctrine sources); ≥1 Commerce cross-exemplar (loan shark).
- **Edge cases:** triggers on declaration, before blockers, and resolves even if the attacker is blocked/destroyed later; attack with multiple Extort units → each triggers and gains separately; tokens do not have Extort unless granted by an explicit effect (none in alpha); no gain on blocking or on combat damage; Leverage never decays; extra combats none.
- **Engine deps:** `unit_attacks`, player counter `leverage` cap 6, Leverage sinks (≥4 per pool).

### 4.13 Fallback N — `fallback`

- **Rules text:** *Fallback N (When this unit is destroyed, create N 1/1 Citizen tokens.)*
- **Canonical template:** `triggered { trigger: unit_destroyed, event_filter: subject == source and not token, effects: [create_token(citizen_token, N, controller = owner)] , resolve_after_leave: true }`.
- **Params:** `N` ∈ {1, 2}. Scope: owner/controller of the destroyed unit (controller at time of destruction). Cost: none. Limit: once per destruction event.
- **Flagship/cross:** Underworld primary (2–3 cards); optional 1 non-Underworld cross-exemplar.
- **Edge cases:** triggers only on **destroyed** (lethal damage or destroy effect, including combat and state-based toughness ≤0); never on sacrifice, exile, return to hand, processing, or any prevented/“instead” event; ability is snapshotted at destruction and resolves after the unit is in the Graveyard; tokens destroyed never have Fallback; tokens created enter ready with summoning sickness (can block this turn, not attack); if the destroyed unit was a token with granted Fallback (not launch), excluded; a unit with both Fallback and legacy exile-on-death is legacy-only; if the controller is eliminated simultaneously, no tokens; if the game has ended, no effect.
- **Engine deps:** `unit_destroyed` self-trigger with snapshot-before-leave semantics, `create_token`, token rules.

### 4.14 Non-keyword card-text templates (canonical, allowed in launch card text; not in `keywords.json`)

| Template name | Canonical text pattern | Mechanics | Notes |
| --- | --- | --- | --- |
| **Conscript** (retired keyword name) | “When this unit enters from your hand, create N 1/1 Conscript tokens.” | `unit_deployed` self + `create_token(conscript_token, N)` | Military 2–3 cards; uses flagged token profile; never registered as keyword `conscript` in reset. |
| **Reprisal** (former N-3 keyword) | “Whenever an opponent attacks you, that player gains N Debt and you gain N Ward.” (once per attacking opponent per combat) | `attacked` + per-attacking-player trigger + Debt + Ward | Government 1–2 cards; Ward remains the mechanic; keyword promotion reserved. |
| **Standing Racket** (former Racket N) | “At the start of your turn, if you have N or more Leverage, create a 1/1 Citizen token.” | `turn_started` + player counter condition + token | At most 1–2 Underworld cards; keyword reserved. |
| **Foreclosure** | “Destroy target opposing unit whose controller has 2 or more Debt.” (or “tapped/committed” variant) | target filter `player_counter_gte(controller, debt, 2)` + destroy | 1–2 Commerce cards/Doctrine; not a keyword; live gates use 2+ Debt under cap 2. |
| **Tax/Drain text** | “Target opponent loses N life.” / “Each opponent loses N life.” | `lose_life` | Never `deal_damage`; recurring each-opponent capped; see §3.10. |
| **+1/+1 growth text** | “Put N +1/+1 counters on this unit.” | `add_counter` | No “permanently gets +N/+N” text in reset cards. |

---

## 5. Collision resolution — authoritative table

### 5.1 Exact-name collisions and near-duplicate clusters

| Collision / cluster | Sources (proposed meaning) | Conflict | Canonical resolution (authoritative) |
| --- | --- | --- | --- |
| **Muster N** | Government K-4: ETB create N 1/1 Citizen tokens. Military §3.4: ETB create N 1/1 Recruit tokens with `cannot_block` + `must_attack`. Military N-22 labels top-deck look “Muster / top-deck look”. | Same name/id, opposite defense implications; third unrelated use. | **`Muster N` = ETB-from-hand create N 1/1 Citizen tokens (vanilla).** Military flagged-token version becomes **card-text template Conscript** (no `conscript` keyword id). Top-deck look renamed **Survey/Appraise** and reserved; “Muster” never means card selection. |
| **Collect N** | Commerce §4: attack; if defending player has Debt → +N/+0 until EOT. Government alternate: when opponent pays Debt → gain N Ward + draw a card once/turn. | Exact name collision; different trigger/effect. | **Commerce Collect N is canonical.** Government alternate is dropped; if ever revived it is named `garnish` (reserved, not in launch). |
| **Mobilize N** | Military §3.5: whenever you process a Unit card, +N/+0 EOT. Core §2.15 illustrative example: on attack choose friendly +1/+1 or opposing −1/−1. | Exact name collision; core example likely to be copied. | **Military `Mobilize N` is canonical.** Core illustrative example deleted from vocabulary (use non-registered prose names for examples). |
| **Assess N vs Toll N** | Government K-1: on attack each opponent gains N Debt. Commerce §4: on attack defending player gains N Debt. | Same trigger/effect; scope difference only; FFA multiplication on Assess. | **One keyword: `Assess N`, scope = defending player.** `toll` retired; no duplicate Debt-attack keyword. “Each opponent gains N Debt” only explicit card text and FFA-tested. |
| **Rally N / Conscript N / Bulwark N / Bounty N** (core illustrative examples) | Core §2.15 examples: Rally (start-turn draw), Conscript (pay generic: create Recruits), Bulwark (block → Shield), Bounty (destroyed → each opponent draws/Debt). | Collide with Military Rally/Conscript/block+Vigil and Underworld Bounty/Shield; examples get copied. | **All four removed from vocabulary.** “Conscript” remains only a card-text template name; no keyword ids. Examples in future docs must use fake names marked non-registry. |
| **Leverage** | Underworld player counter 0–6. Commerce §3.2.2 heading “Leverage: reworked Debt and Foreclosure”. | Same word for two different systems. | **`Leverage` exclusively = Underworld/shared player counter.** Commerce prose renamed “Debt and Foreclosure”; “leverage” lowercase never a synonym for Debt in rules/docs/card text. |
| **Shield vs Ward** | Shield: persistent uncapped player counter absorbing damage (accepted legacy). Ward: temporary prevention on player or unit, expires start of warded player’s next turn; `lose_life` bypasses. | Two near-identical prevention currencies; order/UI/AI/tests. | **Ward replaces Shield as the sole prevention mechanic for reset.** Player-level only; expiry at S6; absorb damage only; `lose_life` never absorbed. `shield` retired (legacy fixtures only). |
| **Exert / commit-as-cost / Scrap / Crewed / Operate** | Government Exert (commit friendly unit; sick allowed); Industry PC-2 commit-as-cost (sick forbidden); Military commit-as-cost; Industry Scrap (sacrifice token/Augment); Crewed (persistent assigned status); Operate (commit for cost discount). | Opposite sickness rule; duplicate events (`unit_exerted` vs `unit_committed`); multiple cost concepts. | **One cost: Exert (= commit a ready, non-summoning-sick friendly unit).** Engine component `commit`; event `unit_committed{reason:"exert"}`; `unit_exerted` alias only. Scrap = `sacrifice` (alias). Crewed and Operate not launch. Pinned units may be exerted. |
| **Debt models** | Core/legacy: Start auto-pay, unpaid forgiven. Government: auto-pay 1/point, 1 life per unpaid, all clears. Commerce: cap 3, optional pay 1 or lose 2 life, persists, self-debt. | Three incompatible global rules; cap/threshold conflicts; Foreclosure/Collect need Debt at collection. | **One rule (§3.2.1, Debt v2 revised 2026-12-28): cap 2, auto-pay 1 primary/point, 1 life per unpaid via `lose_life`, all Debt clears after S7 collection (one-shot obligation), self-Debt allowed, defending/target scope; events `debt_added`/`debt_paid`/`debt_unpaid`.** |
| **Neutral 1/1 tokens** | Citizen (Gov), Informant (UW), Agent (Commerce), Worker (Industry), Recruit (Military flagged), Clerk/Porter/Thug (examples); legacy `ind_worker_token`, `mil_recruit_token`. | Five+ names for same 1/1; inconsistent flags; faction tags. | **One `citizen_token` (Citizen, 1/1 vanilla neutral) + one `conscript_token` (Conscript, 1/1 with `cannot_block`,`must_attack`).** Legacy tokens archived. Flavor names never in rules text. |
| **Top-deck look: Case / Muster look / Appraise** | Case N: look top N, take 1, bottom rest (private). Military N-22: reveal top N, take a Unit, bottom rest (public). Commerce C-12 Appraise: look top N keep/bottom (P2). Core reserves reorder/peek. | Three names/primitives; private hidden info; “Muster” misuse. | **One reserved primitive `look_top_select` (look N, take 1, bottom rest, visibility param); no launch keyword; public-reveal variant only if ever used (named `Survey N`); never “Muster”; no private Case until decision protocol/hidden projection proven.** |
| **Processed recovery: Overhaul / Recall / Archive / reclaim_processed / Night Market / Fence** | Industry Overhaul N; Military Recall N; Government Archive N; Commerce reclaim; UW Fence; core `reclaim_processed`/`move_from_processing`. | Four card names for one move; card advantage/loops. | **One rule/op path: move card from Processing Zone to hand via ZoneMover + capacity-loss hook + `processing_left`.** `reclaim_processed` is authoring sugar only. **Overhaul/Recall/Archive are not launch keywords**; 1–2 card texts per faction max allowed (hand-author ordinary ability), blink-loop guarded. |
| **Tall-unit enablers: Refit / Rig / Buyout / Build counters** | Industry Refit (move +1/+1 counters), Rig N (Augment attachments), Build/Charge counters; Commerce Buyout (sacrifice → permanent +N/+N). | Overlapping stat-growth layers; base-stat mutation conflicts with counters. | **Launch: Refit N keyword (move counters), Buyout N keyword (add +1/+1 counters), +1/+1 counters are the only growth counter.** Rig/Augments/Build/Charge and permanent base-stat buffs are **not launch**. Refit moves counters (never emits add/remove), Buyout adds counters. |
| **Defensive reactions: Vigil / Reprisal / Volley / Bulwark / Entrench / Overwatch** | Vigil N (block → −N power), Reprisal N (attacked → Debt + Ward), Volley N (attacked → damage each attacker), Bulwark example (block → Shield), Entrench (posture + Vigil), Overwatch (hold reaction). | Four overlapping defense keywords; stall risk; timing changes. | **Launch: `Vigil N` keyword + card-text Reprisal template.** Volley, Bulwark, Entrench/Entrenched, Overwatch are **reserved/cut**. Only one defense keyword. |
| **Attack-pin: Warrant vs Coerce** | Warrant N: attack → may pin opposing unit power ≤ N. Coerce N: attack → may spend N Leverage to pin target. | Two pin-on-attack keywords. | **Keep `Warrant N` (Government). Coerce is not launch** (card text allowed at most 1 card; not a keyword). |
| **Pay-or-suffer: Demand / Offer** | Government Demand NP-6; Commerce Offer C-09: target opponent chooses pay X or suffer. | Same primitive; opponent-seat decisions & prompts. | **Merged concept deferred entirely** as `demand`/`offer` primitive; no launch keywords or cards and **no pay-or-suffer subsystem at launch**; Edicts are deferred by D-11 (reserved §3.13 only). |
| **Cost modifiers: Operate / Surcharge / unit cost modifier / generic discount** | Industry Operate N (commit up to N → −1 generic each); Commerce C-08 Surcharge (first unit costs +1); Military N-20 unit discount. | Needs cost-modifier layer; prompt/legality/AI/cost-model changes. | **All cut from launch.** No card may modify printed costs or add alternative/additional resource discounts at launch. (Exert is a cost paid for an ability, not a cost modifier.) |
| **Temporary resources: Financed / Borrow / Credit / gain_resource** | Commerce C-07: generic available-only, expires End Phase, generic-only, etc. | New resource state/UI/payment priority; reserved by core. | **Cut from launch.** No card gains temporary resources at launch. Format-level initiative bonus is a primary-pool temporary capacity bonus, not a card resource. |
| **New zones: Reserve / Stockpile / Works / Market / Escrow / Stash** | Military N-12 Reserve Zone; Industry PC-15 Stockpile/Works; Commerce C-13 Market/Escrow; UW Stash/Contraband. | Each a new zone, visibility/cleanup/UI/AI; violates keep-eight. | **No new zones at launch; eight zones only.** All cut/reserved. |
| **Attachments: Augment/Rig vs Order attachments** | Industry PC-8/Rig N (Augment token attached); Military N-19 Order attachments. | Attachment relation layer; host-cleanup; “Order” collides with reserved card type. | **Both cut from launch.** Attachments reserved as later single generic layer; never call military attachments “Orders” (use “tactics”). |
| **Replacement: Slip / Insure / exile_on_death** | UW Slip N (first would-be destruction each turn → spend N Leverage, prevent + clear damage); Commerce Insure N rejected; legacy exile_on_death closed hook. | Replacement ordering, simultaneous destruction, optional paid prompts; highest-risk primitive. | **No general replacement framework, no Slip at launch.** `exile_on_death` legacy hook only. Slip reserved (rework as post-destruction trigger or full replacement later). |
| **Suppression / Marked / Entrenched / Strained / Crewed / Exposed / Bounty** | Named statuses for temporary power debuff, next-attack buff, posture, delayed sacrifice, assigned labor, vulnerability, marks. | Status proliferation; each adds badge/cleanup/hooks. | **No named statuses besides `pinned`.** Vigil uses temporary `modify_stats` (no Suppression status). All others cut/reserved. |
| **Scrap vs sacrifice** | Industry PC-11 Scrap cost (“not destruction”); existing `sacrifice`. | Same concept, extra term/event. | **`sacrifice` only;** `scrap` is a compiler alias, never printed. |
| **Token attacking / enters committed / token promotion / Deputize** | Gov NP-16, UW N-14, Industry optional; Gov NP-18 promotion. | Token enter-timing and transformation state; attack-trigger attribution ambiguity. | **Cut/reserved for launch.** Tokens always enter ready with summoning sickness. |
| **Operating-word collisions:** `Order` (card type vs Military Orders) / `Reserve` / `Mark` / `Command` (keyword vs counter) | Military calls Command-spent abilities “Orders”; reserved `order` card type (not built); Command N keyword names the `command` counter. | Reader/validator confusion; reserved names. | **“Command N” keyword → `command` player counter is accepted**; Command-spent abilities are called **Command abilities/tactics**, never “Orders” or a card type. `Order` remains reserved. |
| **Legacy keywords (15)** | Overclock, Retrofit, Salvage, Formation, Ambush, Barrage, Dividend, Brokerage, Tariff, Levy, Garrison, Fortify, Exploit, Hit, Poison. | Retired; stale references in Commerce/Industry/Government spikes (Garrison, Formation, Shield, `levy`). | **All archived; names/ids reserved; never print.** Stale references in spike docs are historical only; this lexicon overrides them. |

### 5.2 Event-name collisions → canonical events

| Canonical (emit) | Aliases / rejected variants (compiler only) | Notes |
| --- | --- | --- |
| `unit_attacks` | `this_attacks`, condition on `attack_declared` | per attacker; Assess/Warrant/Collect/Extort |
| `attacked` | — | once per defending player per declaration |
| `unit_blocks` | `blocks`, `this_blocks` | per blocker; Vigil |
| `unit_blocked` | `becomes_blocked`, `unit_becomes_blocked` | per blocked attacker; optional emitter |
| `attack_declared` | — | army-level trigger |
| `permanent_entered_battlefield` | `enters_battlefield`, `ETB`, `unit_enters_battlefield` | any permanent incl. tokens, with `reason` |
| `unit_deployed` | — | card deployed from hand; tokens/blink/reanimate excluded |
| `unit_processed` | `card_processed` | process action/extra processing only |
| `processing_left` | `card_left_processing` | any leave of Processing Zone |
| `damage_dealt` | `combat_damage_dealt`, `this_deals_combat_damage`, `unit_deals_combat_damage`, `this_damage` | with `kind` combat/effect and `source` |
| `debt_added`/`debt_paid`/`debt_unpaid` | `debt_collected`, `debt_defaulted`, `add_debt` event | debt lifecycle |
| `unit_committed`/`unit_ready` | `unit_exerted`, `exert_event` | `reason` distinguishes attack/block/exert/effect |
| `counter_added`/`counter_removed`/`counter_moved` | `counter_changed`, `leverage_spent`, `gain_command`, `spend_command`, `gain_ward`, `gain_leverage`, `spend_leverage`, `gain_mandate`, `spend_mandate` | generic counter events with counter id/amount/reason |
| `turn_started` | `opponent_turn_started`, `any_turn_started` | filter active seat |
| `status_added`/`status_removed` | `pin_unit`/`pinned_status` aliases | status id `pinned` |
| `life_lost`/`life_gained` | `lose_life_event`, `drain` | cause field |
| `ward_absorbed`/`ward_expired` | `shield_absorbed`/`shield_expired` legacy only | Ward only in reset |
| `token_created` | — | profile id/count |
| `edict_created`/`edict_complied`/`edict_defied`/`edict_removed` | `edict_repealed` → `edict_removed{reason:"repealed"}` | **reserved expansion module only (deferred by D-11; never emitted at launch)** |
| `unit_sacrificed`/`permanent_sacrificed`/`leader_sacrificed` | `scrap` → sacrifice event | sacrifice is not destruction |
| `unit_destroyed`/`permanent_destroyed`/`leader_destroyed` | `dies`, `destroyed` | snapshots abilities before removal |
| removed/never emit | `block_declared` removed; `custom` op; `search_deck`/`move_to_processing`/`set_operation` removed (`search_deck` re-added 2026-12-28 as a closed own-deck launch op, registry 0.15.0; see 10 addendum) | every registry entry needs emitter + probe + weight. RESET-13 (2026-12-27) added canonical emitters/probes for `card_played`, `operation_triggered`, and every other launch event except the RESET-17A Debt/Ward hook events |

Note: this lexicon resolves the two critiques’ naming differences as follows — **`unit_processed` is canonical** (technical critique §5.3; matches the only-process-Units baseline) and **`processing_left` is canonical** (preserves existing engine name); gameplay-critique names `card_processed` and `card_left_processing` are compiler aliases. Likewise, the gameplay-critique event `debt_paid`/`debt_unpaid` is kept; `debt_defaulted`/`debt_collected` are aliases. The two critiques recommended keeping `unit_committed` + `reason`, which is adopted.

### 5.3 Schema / engine-term collisions inside the data model

| Term | Overload in current/proposed data | Canonical resolution |
| --- | --- | --- |
| `tags` | Card metadata tags vs gameplay subtype/trait filters (Gov “official”) | Gameplay filters use `subtypes`/`traits`; compiler-derived metadata tags are not author-written; selector filter `subtype_any`. |
| `each` | Existing boolean `each:true` vs AST `for_each` vs English “each opponent” | Schema v2 drops boolean `each`; `for_each` node + selector `all`; legacy compiler maps `each:true`. |
| `condition` | Existing 3 hard-coded ids vs expression AST vs event filter vs selector filters | Distinct keys: `condition` (resolution expression), `event_filter` (event context expression), `selectors.<slot>.filters`, replacement `applies_to` (reserved); legacy condition ids compile to expressions. |
| `trigger` | Ability kind `triggered`, `trigger` event id, legacy `trigger_event`/`trigger_spec` | Ability fields: `kind`, `trigger` (event id), `event_filter`, `condition`, `source_zone`; drop `trigger_spec`/`trigger_event`. |
| `target`/`target_spec`/`targets` | Positional `targets[i]` parallel to effects; dead `ability.targets`; named `selectors` | Schema v2: named `selectors` map on ability; ops reference selector slots; delete positional parallel arrays and `ability.targets`. |
| `source_zone` | Ability functioning zone vs selector target zone | `source_zone` only on AbilitySpec; selectors use `zone`. |
| `status` vs `statuses` | `player.status` elimination enum vs named status map | Rename elimination field to `elimination_status`; named maps `statuses{}` for cards/players; UI keeps display wording. |
| `counters` | New card/player `counters{}` maps vs legacy scalar `player.shield`/`player.debt` | Internally `player.counters{}` (`shield` legacy, `debt`, `ward`, `command`, `leverage`) and `card.counters{}` (`+1/+1`); projected scalar aliases only for archived legacy compatibility. |
| `keywords` | `[{id, amount}]` with `{amount}` template; legacy keyword `tags` faction ownership | Typed `keywords: [{id, params:{}}]`; no ownership validation; optional `origin` metadata only. |
| `cost` | Card `{generic,pips}` vs cost component list | Internal canonical component list; `{generic,pips}` is compiler shorthand; cost phrase generated. |
| `abilities` | Card-type flattening (Directive first ability, Operation first trigger, `keyword_ability` duplicate) | One uniform `abilities: [AbilitySpec]` on every definition (Unit, Leader, Infrastructure, Directive, Operation, Doctrine, token, keyword); no flattening. |
| `limits` / `once_per_turn` | Ad-hoc `once_per_turn`, `abilities_used`, `has_processed`, `doctrine_activated` vs limits ledger | Canonical limits ledger keyed (seat, source/ability/shared key); processing + Doctrine allowances stay shared keys; global-turn reset semantics documented. |
| `pending_decision` | Single dict with bespoke types (`operation_trigger`, `ability_trigger`, `trigger_order`, `combat`, `demand_choice`, `resolve_debt`, `repeal_edict`) | Canonical `pending_decisions` + plain-data `resolution_frames` + `answer_decision`; closed kinds; no per-mechanic decision types; `repeal_edict`/Edict decisions are **reserved only with deferred Edicts (D-11)**, not launch kinds. |
| `action` names | Per-kind verbs + proposed `resolve_debt`, `repeal_edict`, etc. | Keep stable hot-path verbs; add `answer_decision`; **no `repeal_edict` at launch** (`repeal_edict` is reserved with the deferred Edicts module, D-11); no `resolve_debt` action (automatic S7). |
| `tokens` | Faction-tagged tokens; neutral needs | Token schema allows neutral (no faction); profiles reference token id only; `citizen_token`, `conscript_token`. |
| `replacement`/`exile_on_death` | Generic replacement vs closed hook | No public replacement in reset; legacy `exile_on_death` closed hook only. |
| `source` | Trigger source, event subject, effect source, damage source, attacker/blocker | Event contract fixes `subject`, `source`, `controller`, `actor_seat`; selectors reference `event.subject`/`source` explicitly. |
| `factions`/`faction` | Card factions, legacy keyword ownership, resource ids | Cards keep `factions`; keyword definitions never have ownership; resources use `faction` only where pip/resource owned. |
| `tier` | Tier caps vs unit-density format rule | `min_type_counts: {"unit": 24}` (or equivalent) is a format field separate from tier caps; tier caps as ceilings 24/16/12 when adopted. |

---

## 6. Disposition index — every proposed concept

Legend: **Launch** (accepted reset alpha vocabulary), **Card text** (allowed as ordinary hand-authored card ability only), **Conditional** (historical pre-resolution label; none in launch after D-11 deferral), **Reserved** (expansion; name held; not launch), **Cut** (not planned), **Legacy** (archived only).

### 6.1 Keywords

| Name (source) | Disposition | Canonical |
| --- | --- | --- |
| Muster N (Gov) | Launch | §4.1 |
| Assess N (Gov) | Launch | §4.2 |
| Warrant N (Gov) | Launch | §4.3 |
| Command N (Mil) | Launch | §4.4 |
| Vigil N (Mil) | Launch | §4.5 |
| Breakthrough N (Mil, Ind reach) | Launch | §4.6 |
| Mobilize N (Mil) | Launch | §4.7 |
| Assemble N (Ind) | Launch | §4.8 |
| Refit N (Ind) | Launch | §4.9 |
| Collect N (Commerce) | Launch | §4.10 |
| Buyout N (Commerce) | Launch | §4.11 |
| Extort N (UW) | Launch | §4.12 |
| Fallback N (UW) | Launch | §4.13 |
| Toll N (Commerce) | Cut (merged) | alias of Assess |
| Military Muster N (flagged tokens) | Cut as keyword | card-text template “Conscript” |
| Conscript N (core example) | Cut as keyword | name kept only for template/token |
| Reprisal N (Gov) | Reserved / card text | template §4.14 |
| Requisition N (Gov) | Cut (Mandate cut) | possible card text without Mandate |
| Government alternate Collect N | Cut | reserved name `garnish` |
| Decree N / Detain N / Archive N | Reserved / card text | no launch |
| Overhaul N (Ind) | Reserved / card text (≤1–2 cards) | no launch keyword |
| Operate N (Ind) | Reserved | needs cost-modifier layer |
| Rig N (Ind) | Reserved | attachments |
| Haggle N (Commerce) | Reserved | needs chosen-discard; deck-out risk |
| Financed N (Commerce) | Reserved | needs temporary resources |
| Insure N / Foreclose N / Lien (Commerce) | Cut as keyword | Foreclosure card text only; Lien reserved |
| Case N (UW) | Reserved | `look_top_select`; rename Survey if public |
| Slip N (UW) | Reserved / Cut | replacement; rework post-destruction |
| Racket N (UW) | Reserved / card text | template §4.14 |
| Coerce N (UW) | Cut as keyword | card text at most |
| Volley N / Entrench N / Recall N / Drill N (Mil optional) | Reserved / Cut | no launch |
| Overwatch, Provoke/Intercept (Mil) | Reserved | no launch |
| Demand / Offer | Reserved (merged) | opponent-seat decision primitive |
| Surcharge / unit cost modifier (Commerce/Mil) | Reserved | cost-modifier layer |
| Bulwark/Bounty/Rally/Conscript/Mobilize core examples | Cut | illustrative only |
| 15 legacy keywords | Legacy | archive; reserved names |

### 6.2 Statuses, counters, currencies, tokens, zones, subsystems

| Concept (source) | Disposition | Canonical resolution |
| --- | --- | --- |
| Debt (core/Gov/Commerce) | Launch | §3.2.1 |
| Ward (Gov NP-1) | Launch | §3.2.2 (sole prevention) |
| Shield (legacy) | Legacy | retired from reset |
| Command (Mil) | Launch | §3.2.3 (cap 5) |
| Leverage (UW) | Launch | §3.2.4 (cap 6) |
| Mandate (Gov) | Cut | third currency cut |
| +1/+1 counters (Ind/core) | Launch | §3.3 |
| Pinned (core/Gov) | Launch | §3.3 |
| `cannot_block`, `must_attack` (Mil) | Launch | token capability flags (`conscript_token`) |
| Suppression (Mil) | Cut status | temporary `modify_stats` in Vigil |
| Entrenched (Mil) | Reserved/Cut | no launch |
| Marked / Designated (Mil) | Reserved/Cut | no launch |
| Strained / Overbuilt (Ind) | Reserved/Cut | no launch |
| Crewed / Assigned (Ind) | Reserved/Cut | no launch |
| Exposed (UW) | Reserved/Cut | no launch |
| Bounty/Contract marks (UW) | Reserved/Cut | no launch |
| Build / Charge counters (Ind) | Reserved | generic counter map supports later; no launch |
| Drill counters (Mil) | Reserved/Cut | no launch |
| Lien (Commerce) | Reserved | no launch |
| Exert (Gov) | Launch cost verb | §3.3; engine `commit` |
| Edict (`Tax Lien`, `Census Writ`) | Reserved expansion (deferred by D-11) | §3.13 spec retained; not built in reset alpha |
| Tax Lien / Census Writ definitions | Reserved (deferred by D-11) | §3.13 candidate definitions only; Defy has no Mandate; not launch content |
| Detain / token promotion / attack-muster / enters-committed tokens | Reserved/Cut | no launch |
| Reserve Zone (Mil) | Cut/Reserved | no new zones |
| Stockpile/Works zone (Ind) | Cut/Reserved | no new zones |
| Market/Escrow zone (Commerce) | Cut/Reserved | no new zones |
| Stash/Contraband (UW) | Cut/Reserved | no new zones |
| Fronts / dual-role units (UW) | Reserved | transform reserved |
| Infiltration / control change (UW) | Reserved | control change reserved |
| Attachments (Augment/Rig, Order attachments) | Reserved | single attachment layer later |
| Temporary resources / Credit / Borrow | Reserved | `gain_resource` later |
| Replacement framework / Slip | Reserved | closed hooks only in reset |
| Cost-modifier layer (Operate/Surcharge/unit discount) | Reserved | no launch |
| Top-deck look (`look_top_select`) | Implemented own-deck primitive (2026-12-28 designer-approved; registry 0.15.0) | own-deck only; opponent hidden zones remain reserved; see 10 addendum |
| Reclaim processed (`reclaim_processed`) | Existing rule kept; Overhaul not launch | capacity-loss hook |
| Extra processing / capacity ramp | Policy: none printed in alpha without exception | ≤+1/turn costed if ever |
| Stack/priority/Order card type | Reserved | not Gen-1 |
| Mulligan / hand-size limit / alternate win conditions | Reserved (keep 40/5/no mulligan) | no launch |

### 6.3 Tokens

| Token (source) | Disposition | Canonical |
| --- | --- | --- |
| Citizen `citizen_token` (Gov) | Launch | 1/1 neutral vanilla; canonical shared token |
| Conscript `conscript_token` (Mil Recruit) | Launch | 1/1 neutral with `cannot_block` + `must_attack` |
| Informant (UW), Agent `com_agent_token`, Worker/`ind_worker_token`, Recruit/`mil_recruit_token`, Clerk/Porter/Thug | Legacy / flavor only | merged into the two profiles; names reserved as rules types |
| Augment / Rig token | Reserved | not a launch token |

---

## 7. Reserved expansion menu and no-launch capability list

**Reserved expansion menu (each requires a new registry PR + engine module + tests + AI/telemetry + designer approval):**

1. **Edicts module — deferred by D-11 (accepted 2026-12-27; post-alpha expansion only):** not built in reset alpha; §3.13 spec retained for a future designer-approved module (requires registry PR + tests/probes/AI/UI + G-R2/G-R6 cut); expansion kinds could add more definitions/cross-faction issuers.
2. **Racket N** (Leverage threshold token engine), **Reprisal N**, **Conscript N**, **Garnish N** (Debt-payment payoff, renamed from Gov Collect).
3. **Overhaul N / Recall N / Archive N** (processed reclaim keyword), **Haggle N** (draw N/discard N), **Financed N / Borrow / Credit** (temporary resources), **Surcharge / Operate N** (cost modifiers), **Rig N / Augments / Order attachments** (attachments), **Case N / Survey N / Appraise N** (public then private top-deck look), **Slip N** (post-destruction trigger or replacement), **Coerce N** (Leverage pin), **Volley / Entrench / Overwatch / Marked / Drill / Suppression** (combat/status extensions).
4. **New zones** (Reserve, Stockpile/Works, Market/Escrow, Stash) only as standalone designer-approved milestones.
5. **Mandate** (or unified influence counter) — only if designer wants a third currency; never without caps/sinks.
6. **Opponent-choice primitive** (`demand`/`offer`), **distribute**, hidden-zone search/choose, `schedule` delayed effects, token promotion/transform, tokens entering attacking/committed, control change, copy/face-down.
7. **Combat extensions** beyond Breakthrough/Vigil: evasion/unblockable, must-block, first strike, deathtouch, double strike, extra combat.
8. **Capacity ramp / extra processing** cards (≤+1/turn, costed; explicit designer exception).
9. **Shield return** (never without retiring Ward or explicit dual-order spec).

**No-launch capabilities (hard list — no launch card or registry entry may depend on these):** Edicts subsystem (player-attached Edict list, Edict Start step, `repeal_edict`, `issue_edict`, `edict_*` events, Edict definitions — deferred by D-11); attachments; new zones (any 9th zone/row as zone); general replacement/prevention framework; private top-deck look/search/reorder; temporary resources/Credit/Borrow; opponent-pay or opponent-seat choices; cost modifiers/discounts/surcharges/alternative costs; hidden-zone choices (except own hand discard); control change; copy/transform/face-down battlefield; token entering attacking/committed; variable “spend all” counter effects; “each opponent” per-attack triggers; named statuses beyond `pinned`; counters beyond `+1/+1` (card) and `debt`,`ward`,`command`,`leverage` (player); keywords beyond the 13; escalation combats/multiple combat phases; stack/priority/Order card type; mulligan; alternate win conditions.

---

## 8. Expert edge-case and exploit register (test requirements)

Each item must have a permanent deterministic headless test (plus scenario probe where relevant). These are the known exploit pointers from the critique and their canonical rulings.

| ID | Edge case / exploit | Canonical ruling / test |
| --- | --- | --- |
| E-01 | **Debt default lethal at low life.** Player at life ≤ unpaid Debt at Start S7. | `lose_life` (unpreventable) applied at S7; elimination checkpoint immediately after S7; turn ends if active player eliminated; PlayerView projects payment and projected life loss; visible to bots. |
| E-02 | **Debt auto-pay + initiative/partial resources.** | S7 pays min(Debt, available primary) automatically; no prompt; generic/secondary cannot pay; initiative bonus is primary available and usable at S7 if applied in S3; no manual `resolve_debt` action. |
| E-03 | **Debt cap overflow / negative / stacking / clearing.** | Gain above 2 ignored (logged), never life loss; partial payment may emit `debt_paid` and `debt_unpaid` (at most once each per payer per S7), then **all Debt clears to 0**; Debt removed on elimination. |
| E-04 | **Ward bypass / ordering.** | Damage (combat/effect incl. Breakthrough) absorbed 1-for-1; `lose_life` (Debt/effect/cost) bypasses; Ward never absorbs damage to units; multiple Ward stacks; expires S6 before Debt/start triggers; Ward gained on opponent’s turn expires at your next S6 (covers current round only). (Reserved Edict module only, if ever approved: `lose_life` from an Edict penalty bypasses Ward too.) |
| E-05 | **Shield/ Ward coexistence.** | Reset cards cannot create Shield; legacy archived fixtures may keep Shield separately; no reset state has both; engine guard: Ward absorbs before legacy Shield if both exist (never in reset). |
| E-06 | **Exert on summoning-sick / pinned / already-committed.** | Only ready, non-summoning-sick friendly unit; pinned may exert; committed cannot; exerting commits, emits `unit_committed{reason:"exert"}`, no attack/block triggers; sick Assemble unit cannot exist at S9 (entered after Start), deployed-last-turn unit can; repeated exert attempts rejected. |
| E-07 | **Token ETB recursion / loop guard.** | Tokens emit `permanent_entered_battlefield{reason:"token"}` and `token_created`, never `unit_deployed`; tokens lack keywords by default; Fallback never on tokens; tokens cannot be processed or returned to hand/exile; they cease to exist on any leave (including sacrifice; still emits `unit_sacrificed`). |
| E-08 | **Fallback scope & snapshot.** | Only destroyed (lethal damage/destroy effect); not sacrifice/exile/bounce/processing/exile-on-death; source ability collected before removal, resolves after Graveyard placement; tokens created are citizens (no Fallback); if no legal source or game ended, fizzles. |
| E-09 | **Counter move vs put (Refit / Buyout).** | Refit emits `counter_moved` only; no double-dip with add triggers; one source → one destination, count 1..min(N, source counters), no prompt if no legal move; counters leave with card zone change; tokens can hold counters then vanish; Buyout adds counters and emits `counter_added`. |
| E-10 | **Must-attack Conscripts.** | Must be declared in every combat if able (ready, not sick, not committed, not pinned, legal defending player exists); forced attackers cannot be pruned by legal-action caps; controller picks target; `cannot_block` forbids block declaration; if no legal attack, step passes; FFA any opponent counts; AI must include forced attackers. |
| E-11 | **Breakthrough multi-blocker arithmetic.** | Lethal-first to each blocker in order; `X = max(0, power − total_lethal)`; `min(N, X)` to defending player, rest excess to last blocker; total damage ≤ power; final power after Vigil; Ward absorbs; no prompt; no breakthrough when unblocked; cap N per combat per attacker; blocked attacker with 0/negative power gives 0. |
| E-12 | **Vigil / block-trigger timing.** | Block-trigger window after all blockers declared, before lethal/damage; APNAP order; power reduction applies to all blockers' damage and Breakthrough; stacks; attacker removed or no longer attacking → fizzle; modifier expires End E2; no Suppression status. |
| E-13 | **Attack-trigger saturation & ordering.** | Multiple `unit_attacks` triggers from one attacker/army queue once each; owner orders; default UI hint Assess before Collect; Collect checks Debt at resolution; blocking does not stop triggers; no per-attack “each opponent”; pool density guardrail enforced at content review. |
| E-14 | **FFA/team scaling.** | Assess = defending player; attacked-trigger card text = once per attacking opponent per combat; “each opponent” only explicit bounded effects; teammates never auto-help/block; turn order/APNAP preserved; no per-attacker×each-opponent multiplication. (Edicts are deferred by D-11 and have no launch FFA behavior; reserved-module note only: Edicts on subject only.) |
| E-15 | **Hidden information & pending decisions.** | `seed` absent from all seat views; decisions carry per-seat legal options only; opponent hand/deck/face-down Operations never exposed; stale/duplicate/out-of-turn `answer_decision` rejected without state change; launch has no private look/search; PlayerView projects derived stats but not definitions. |
| E-16 | **Mandatory actions & prompt budget.** | Start S7 automatic; no Edict step/auto-Defy at launch (Edicts deferred by D-11; reserved module only); optional triggers with no legal choice auto-decline (no prompt); singleton mandatory auto-resolve + log; no nested mandatory chain >2; per-turn extra prompts tracked (target ≤1.5, review >3.0); no opponent-seat decisions. |
| E-17 | **Token flood / board clutter / free blockers.** | No repeatable free blocker engine; token creation is bounded (ETB once, start-of-turn per source, destruction once); Assemble costs the source’s combat turn; Assemble tokens can block immediately (documented; monitor stalled turns; fallback via designer-approved enter-committed rule); pool limits on token makers; `tokens_created` telemetry. |
| E-18 | **First-player fairness & initiative.** | Bonus applies only to seat after first; +1 temp primary capacity & +1 available at S3; expires End E3; format field `second_player_bonus_capacity_turns` 0/1/2; no first-player handicap; no stacking with extra card unless paired test; first-player rates two-bank gated. |
| E-19 | **No replacement / “instead” text in launch.** | Launch card text cannot contain “instead” replacement for destruction/damage; only library hooks: Ward absorb, token vanish, Leader return+tax, legacy exile. General replacement deferred. |
| E-20 | **No cost modifiers / temp resources.** | Printed costs are fixed; no additional-cost discounts; no temporary generic card resources; initiative bonus is a primary-pool bonus, not generic and cannot pay pips outside primary or counters. |
| E-21 | **Effective power / filters.** | Warrant threshold, lethal, Vigil, Breakthrough use current effective stats (base + counters + modifiers); toughness ≤ 0 destruction; power floor 0 for damage; temporary modifiers expire at End E2 before cleanup. |
| E-22 | **Limits semantics & trigger order.** | Once-per-turn = once per global turn (documented); processing/Doctrine shared allowances unchanged; triggers queued APNAP; one event per change; re-entrant triggers from a batch resolve at the next checkpoint. |
| E-23 | **Elimination cleanup.** | Eliminated player’s cards/tokens/Debt/Ward/Command/Leverage/resources/pending decisions removed or discarded; pending combat discarded; next living seat starts cleanly; simultaneous elimination = draw per P-10. (Edicts are deferred by D-11; no Edict entries exist at launch; reserved-module cleanup applies only if ever approved.) |
| E-24 | **Arithmetic bounds.** | Counter caps clamp (0..cap); life floor 0; toughness ≤0 destroyed; cost non-negative integers; no negative N; power negative allowed but damage floor 0; `debt_overflow` logged when clamped. |
| E-25 | **AI fairness & completeness.** | AI sees only PlayerView/legal actions; forced attackers enumerated; every new op/counter/status/keyword has bot scoring/probe; heuristic bot covers Debt, Ward, tokens, Pin, Command, Leverage, Exert opportunity cost, Breakthrough, Vigil, Assemble timing, Refit. Balance claims invalid until coverage gate passes. |
| E-26 | **Deck legality vs content.** | 24-Unit floor counts only Unit cards in the 40-card deck (not tokens/Leader/Doctrine); dual/secondary Units count as Units; max 4 copies/card; tier ceilings; coalition ≥8 secondary/dual Units and pip cap (if adopted); Operations optional. |
| E-27 | **Keyword stacking / params / grants.** | 1 keyword/card default (2 approved cap); no keyword nesting; no keyword grants in alpha; typed `N` validated per template; keyword compilation in exactly one place (compiler), Godot consumes compiled abilities literally for new schema. |
| E-28 | **Assemble & token timing.** | At S9; exert self optional; unit readied at S5; deployed-this-turn unit has no S9 trigger; tokens enter sick (can block, cannot attack/exert); if no tokens created (decline), unit stays ready; if source leaves before S9, no trigger; two Assemble sources each trigger independently. |
| E-29 | **Processing/Mobilize event purity.** | `unit_processed` fires only from process action/extra processing, never from reclaim/recall/effect re-entry; `processing_left` on any leave; bypassing capacity loss impossible; Mobilize only for the controller’s processing; tokens cannot be processed. |
| E-30 | **Compile-time/registry integrity.** | Every effect op, event, selector filter, condition, cost, decision kind, status, counter, token, keyword param in compiled content exists in the registry with handler + probe + cost weight + docs; legacy aliases compile to canonical and never leak into runtime JSON/logs/events. |

---

## 9. Change control

- **Freeze point — RESOLVED 2026-12-27:** the launch vocabulary (13 keywords, 4 player counters, 1 card counter, 1 status, 2 tokens, launch ops/events/decisions, Exert cost verb, no Edict subsystem) is **accepted/frozen** by the designer's acceptance of `ROADMAP.md` §3 decisions **D-01..D-16** (`DECISIONS.md` §4 "Accepted Gen-1 design reset decisions (2026-12-27)"): D-01..D-10 and D-12..D-16 accepted as recommended defaults; **D-11 resolved to option B — Edicts deferred to post-alpha expansion (NOT launch)**. Grounding review (`grounding-review.md`) accepted with guardrails **G-R1..G-R6** (G-R2 freezes launch vocabulary; G-R6 keeps reserved subsystems out). Until reset content is batch-accepted (D-13), new cards stay `experimental`; engine work targets this lexicon as accepted for reset scope (`DECISIONS.md` §4 scope note: legacy v0.1 remains normative until cutover; `GAME_RULES.md` v0.2 merges with cutover/RESET-23).
- **Change rule:** any rename/merge/removal/add after freeze requires designer approval, a registry PR, engine handler, tests/probes, cost-weight/AI note, docs + `DECISIONS.md`/traceability update, and collision check against reserved names; additions should cut something of comparable weight (G-R2). Card PRs cannot add vocabulary.
- **Deprecation:** retired/renamed names go in the alias table only; they are never emitted, printed, or used as ids.
- **Resolved lexicon questions (no open D-xx):** D-01 (keyword slate & caps), D-02 (Debt numbers/persistence), D-03 (Ward), D-04 (Command/Leverage caps), D-05 (Exert sickness rule), D-10 (Breakthrough/Vigil timing), D-11 (Edicts — deferred/reserved) all accepted 2026-12-27. The only pre-freeze data question noted historically is the token display name “Citizen” vs another neutral noun (safe to proceed with Citizen; a future rename would be a compile-time data change requiring designer approval + registry update, not a rules change).

---

## 10. Reset engine capability expansion addendum (2026-12-28)

This addendum records engine-primitive additions made after the reset cutover at the designer's direction. It does **not** rewrite the historical launch scope in sections 1-8 and does **not** change the 13-keyword launch set, live 65-card alpha pool, counters/statuses/zones, or reserved/deferred items (Edicts remain deferred by D-11; reserved combat/status concepts remain reserved). **2026-12-28 own-deck reopening:** the designer approved implementing the narrow own-deck `look_top_select`/`search_deck`/`mill_cards` subset plus the owner-only `hidden_zone_search` decision kind (registry 0.15.0); earlier "no private look/search"/"reserved" statements in sections 1-8 are superseded **only** for those own-deck primitives, while opponent hidden-zone look/search/reorder and all other reserved/deferred items remain banned.

- **Closed capability-flag vocabulary (four entries):** `cannot_block`, `must_attack`, `cannot_be_blocked`, `must_be_blocked`. Capability flags are intrinsic properties authorable on **any Unit card, Leader, or token profile** (source YAML/schema-v2 `capability_flags`), not just token profiles; the live Conscript token keeps `cannot_block` + `must_attack`, Ramshead Sapper carries intrinsic `must_be_blocked` (2026-12-28 card-pool pass), and Intendant Harrow grants `cannot_be_blocked` via `grant_capability`. Registry `data/content/effect-vocabulary.json` (`capability_flags`) is authoritative; runtime `src/core/capability_rules.gd` evaluates declarative action modifiers with deny-over-require precedence. `cannot_be_blocked` (evasion) denies blocker assignment and takes precedence over `must_be_blocked`; `must_be_blocked` requires at least one blocker per defending player if a legal blocker exists, deterministically prioritized in attacker declaration order up to the number of legal blockers (see `GAME_RULES.md` §4.4/§6.3). Flags are not removable statuses; future capability flags/protection/ability grants extend the same registry + `CapabilityRules` seam.
- **Selector filters:** add `can_block` and `can_attack` (closed launch registry entries, registry 0.11.0) alongside existing filters; they let data-authored conditions such as "if the defending player has no blockers" and "if you control no other units" (with `count` and `other`) work without card-specific code.
- **Modal/cost authoring surface:** existing launch AST nodes (`if`/`else`, `may` + optional cost, `choose_one`, `for_each`, `choose`) and all 8 cost components are confirmed composable on ordinary cards of every type, with closed shape validation in source/schema-v2/compiler/runtime and deterministic auto-rules-text rendering; no new AST nodes, costs, or decision kinds are introduced.
- **Continuous-effect layer + grantable capability flags (registry 0.13.0):** `src/core/continuous_effects.gd` collects deterministic static-effect records from battlefield cards (including bounded granted static abilities) and Doctrine sources, evaluates shared conditions, and applies layer 0 capability grants then layer 1 `modify_stats`; launch op `grant_capability` grants capability flags statically/temporarily/permanently with validation, cleanup, and derived `continuous_capability_flags`. Used live by Intendant Harrow (`cannot_be_blocked` until end of turn); golden replay hash unchanged (`14fb2c5...`). Detail: `GAME_RULES.md` 4.4/8.2/10.11.
- **Own-deck card-flow primitives + `hidden_zone_search` (registry 0.15.0, designer-approved 2026-12-28):** closed-vocabulary own-deck `look_top_select` (top N 0..10, take K 0..6, optional own-deck selector; private look, bottom rest in looked order; auto-resolves on no match/`<=0`/take covers all legal matches; short deck handled), `search_deck` (take K 0..6, own-deck selector, no `count`; private selection revealed publicly via `card_revealed`, moved to hand, seeded `DeterministicRng` shuffle + `deck_shuffled`; failed/no-match search changes nothing and does not shuffle), and `mill_cards` (top N 0..10 to public graveyard + `card_entered_graveyard`; no prompt). Seventh launch decision kind `hidden_zone_search` is owner-only with options carrying eligible own-deck card metadata (`instance_id`/`card_id`/name/label/zone/kind/owner/controller), response `{"instance_ids": [...]}` (empty declines), and marker-only `{decision_id, kind, seat}` projection for all non-owners. The three ops are used by six live alpha cards since the 2026-12-28 card-pool pass (Signal Relay, Assessment Auditor, Collection Notice with `look_top_select`; Assembly Jig with `search_deck`; Sootline Lookout and Dockside Bagman with `mill_cards`); the golden engine replay hash remains unchanged (`14fb2c5...`). Deferred follow-ups: search-then-discard/loot variants, recursion, and any opponent hidden-zone interaction. Detail: `GAME_RULES.md` 4.3/10.2/10.6/10.11, `docs/CARD_SYSTEM.md` 4.2.
- **Classification:** engine-primitive implementation choice within accepted reset scope (plus the designer-approved 2026-12-28 own-deck card-flow exception); the two capability flags, `can_block`/`can_attack` filters, `grant_capability`/continuous-effect layer, and own-deck look/search/mill primitives are used by the live alpha content since the 2026-12-28 card-pool pass (Harrow, Ramshead Sapper, and the six own-deck card-flow cards) without altering the closed rules or engine semantics. Detailed semantics/extension steps: `GAME_RULES.md` §4.4/§6.3/§10.2 and `docs/design-reset/combat-capability-flags-and-decisions.md`.

*End of `CANONICAL_LEXICON.md`. Companion roadmap: `ROADMAP.md`.*
