# Commerce Faction Design Spike — Gen-1 Design Reset

**Status:** Design-reset proposal (spike). Nothing in this document is implemented or accepted content. It is a capability-first redesign brief for the **Commerce** faction; the current 56-card Gen-1 set and its Commerce cards are treated as legacy reference and lessons only.

**Reset mandate:** Per designer clarification for this spike, **prior faction-design decisions are not binding** — not I-47/I-45/I-60/I-61 card/keyword/Leader/Doctrine/archetype choices, not the legacy Dividend/Brokerage/Tariff or draw/debt identity, and not the legacy faction pillars, win conditions, strengths, or weaknesses. Only the high-level established framework (five factions in the dark-industrial Gen-1 setting, Leader/Doctrine primary-only, coalition structure, deterministic closed-vocabulary composable mechanics, no canonical capital owner, unit-forward/up-pacing goals) and the lore/fantasy in `docs/design-brief.md` and other design docs are retained. See §0.1 for the explicit discard/retain list. New mechanics, statuses, zones, actions, triggers, costs, and keywords are explicitly in scope (see §3.4).

**Repository basis:** `main` at `84c1c0a` (working tree otherwise untouched; this is the only new file).

**Classification key** (per `DECISIONS.md`):

- **Established** — fixed by the designer/handoff or accepted rules baseline; not re-opened here.
- **Proposed** — concrete recommendation from this spike, awaiting designer approval/playtest. All card, Leader, Doctrine, keyword, number, and most new-mechanic entries are Proposed.
- **Unresolved** — a decision that needs the designer/core-spike owner; recorded in §8.
- **Implementation choice** — technical detail the coding agent may pick (used sparingly here; this is a design spike, not an implementation spec).

**Established framework this spike respects (and only this):** five Gen-1 factions; dark-industrial institutional fantasy; gameplay first, no faction locked to real-world institutional stereotypes (Commerce is not automatically "the card-draw faction"); Leader and Doctrine are primary-faction only; mono or ordered two-faction coalitions, maximum two factions, primary dominant, dual-faction cards optional integration; no canonical owner of the capital; deterministic engine, validated action protocol, closed composable vocabulary, data-driven content; Operations are pre-invested automatic traps, Directives are one-shot Development cards; the tier/format deck-construction framework exists (current caps/ratios 20/12/8 and names are provisional tuning values, not design constraints); only Units can be processed for capacity under the current core rules (`P-01`/`P-14`, subject to parallel core-mechanics spikes); designer reset goals: **more unit-forward**, **slightly faster pacing**, **all decks must have Units as their most numerous card type** so processing reliably yields consistent capacity, and **keywords are generic reusable combinations of core mechanics, never faction-exclusive**.

---

## 0. Executive summary

- **Identity in one sentence:** Commerce is the faction of **exchange, obligation, and enterprise** — it wins by putting *commercial agents* (Units) on the board, turning their attacks into **Debt and leverage**, and cashing obligations in through combat rather than by drawing its deck or burning the opponent from hand.
- **What changed vs. legacy Commerce:** legacy Commerce was a solitaire draw/drain pile (19.1 draws/game, board power 3.19 at turn 5, 87.5% Standard win rate, 56% noninteractive wins, all 12 observed certification deck-outs on Commerce candidates, and Debt paid ~100% of the time for a 2–6% mana tax). The reset removes repeatable draw engines, unconditional/drain-stapled removal, automatic start-of-turn drain, and meaningless Debt.
- **Core mechanic package (Proposed):**
  1. **Units as commercial agents** — 24–28 Units per 40-card deck (60–70%; solo starter 3 Unit designs × 8 + 2 non-Unit designs × 8), all Combat/payoff engines printed on Units and Leaders.
  2. **Leverage / reworked Debt** — persistent, capped Debt resolved at Start Phase as **pay 1 primary resource per point to clear it, or lose 2 life per point** (Debt stays until paid; life loss bypasses Shield). Debt is applied by combat units and paid off through `Collect` units and conditional `Foreclosure` removal. No card both adds Debt and removes a unit; no card draws cards *and* adds Debt.
  3. **Credit / temporary resources** — a generic-only, End-Phase-expiring resource (`Borrow`/`Financed`) that buys tempo now and creates Debt later; this is Commerce's "financial leverage" and its pace accelerator.
  4. **Enterprise & exchange** — bounded 1/1 Agent tokens, optional sacrifice-to-grow (`Buyout`), processed-pile buy-back with capacity loss, card-neutral **looting** (`Haggle`: draw then discard, never net card advantage), and a bounded price/surcharge effect.
  5. **Combat commerce** — attack-triggered obligation (`Toll`), Debt-conditioned attack scaling (`Collect`), and conditional Debt-gated removal (`Foreclosure`); target ≥65% of damage from combat, ≤25–30% from Debt default, no repeatable drain.
- **Five generic keywords (Proposed; any faction can use all five):** **Toll N**, **Collect N**, **Buyout N**, **Haggle N**, **Financed N**. Each is a parameterized combination of two or more core mechanics, contains no faction-specific cost/status/token, and compiles to closed-vocabulary templates.
- **Leaders (Proposed, 3 concepts):**
  - **Guildmaster Aurel Voss** — wide trade-company/token engine (team aura + once-per-turn Agent token on deploy).
  - **Bailiff-Collector Sera Quill** — Debt enforcer (attacks add Debt; attacks scale when defender is indebted).
  - **Pawnbroker Ivo Marrow** — processing/reclaim value engine (process → temporary unit buff; pay generic to buy back a processed Unit to hand at -1 capacity).
- **Doctrines (Proposed, 3 concepts):**
  - **Charter of Enterprise** — wide board/token pressure (team power aura; paid Agent token activation).
  - **Strict Foreclosure** — Debt control (once/turn buff when an opponent gains Debt; paid **Foreclosure** removal against a unit whose controller has 3+ Debt).
  - **Market Speculation** — processing/loot value (once/turn buff when processing; paid draw-then-discard filter).
- **New primitives requested (highest priority):** Debt rework + Start-Phase payment choice (`C-01`); source-scoped combat triggers (`C-02`); parameterized conditions/target restrictions (`C-03`); chosen discard from hand (`C-04`); optional linked effects / opponent offer (`C-05`, `C-09`); economic trigger events `unit_processed`, `debt_added/paid/defaulted` (`C-06`); temporary resources/Credit (`C-07`); cost-surcharge layer (`C-08`); cross-player processed-zone operations (`C-10`, P2). Full table with priority and rationale in §3.4.
- **Important dependency:** `Collect` and `Foreclosure` are meaningful only if Debt can still be on an opponent during Commerce's turn. The legacy Debt clears at the victim's next Start, which breaks cross-turn leverage. `C-01` (persistent Debt) is therefore a **P0 dependency** for this design; fallback documented in §3.4/§8.

### 0.1 Design reset mandate — retained framework vs deliberately discarded prior designs

This is a **reset, not a rebalance**. No legacy Commerce card, Leader, Doctrine, keyword, archetype, or pillar is assumed to return; any name or mechanic that happens to resemble a legacy one is a fresh proposal. Prior faction-design records (`I-45`, `I-47`, `I-48` assignments, `I-60`, `I-61`, the old tiered alpha in `docs/CARD_SYSTEM.md`, and the old 56-card set) are reference evidence only, not constraints on Commerce's direction.

**Retained (established high-level framework + lore):**

- Five Gen-1 factions in the dark-industrial fantasy capital; institutional (not racial) factions; species secondary; magic pervasive; no canonical owner of the capital.
- Leader + Doctrine primary-faction only; mono or ordered two-faction coalitions (max two), primary dominant, dual-faction optional; Operations as pre-invested automatic traps; Directives as one-shot Development cards; tiers/format deck construction framework (numbers provisional).
- Deterministic, validated action protocol; closed, composable, data-driven vocabulary; CPU/AI and network use the same rules; hidden-information boundaries.
- Unit-forward direction, all decks have Units as the most numerous card type, slightly faster pacing, keywords as generic reusable combinations (not faction-locked).
- Lore/fantasy from `docs/design-brief.md` §5.3 (Commerce as capital, investment, contracts, trade, distribution, resource allocation, negotiation, commercial relationships, financial leverage; not simply the faction that draws the most cards or generates the most resources).

**Deliberately discarded (not carried forward into Commerce's redesign):**

- **Legacy Commerce identity and pillars:** "card draw + deploy/upkeep life drain + Debt rider + go-wide Dividend aura"; the "drain/card-flow engine with low raw stats and mana-hungry assets" framing; any requirement that Commerce be the card-advantage or Debt faction.
- **Legacy keywords and templates:** `Dividend`, `Brokerage`, `Tariff` (and all `cost_points_per_amount` weights for them); the old Commerce keyword set is replaced wholesale by the five new generic combinations in §4 (none reuse legacy names).
- **Legacy Leaders/Doctrines:** Chief Factor Marlow, Trade Magnate, Open Ledger, Venture Capital — names, effects, numbers, and "draw/drain/Debt engine" roles are discarded; new Leaders/Doctrines are in §6.1–6.2.
- **Legacy cards/archetypes:** Street Peddler, Factor, Merchant Guild, Fine Print, Liquidation, Contract Enforcer, Investment Fund, Hostile Takeover, Leveraged Buyout, Commission Agent, and the showcase Probate Executor; the old starter/standard preset lists; the old "Directive removal + Debt" and "Operation draw + drain" patterns.
- **Legacy Debt implementation and tuning:** auto-pay from primary at next Start with unpaid forgiveness and full clear; Debt as a small always-paid mana tax; the `add_debt` 0.9 model weight; the old 2-damage+Debt removal package; the legacy Forged-in-playtest numbers (including all I-60/I-61 residual tuning and `U-13`/`U-17` values). The new Debt rule is proposed as `C-01`.
- **Legacy design-by-assignment assumptions:** we do **not** treat prior statements such as "Industry owns capacity ramp", "Underworld owns sacrifice/graveyard", "Government owns Shield", or "Military owns attack triggers/removal" as exclusive ownership of mechanics. Those are implementation/shared-library primitives any faction may reference; Commerce's exclusions in §1.3/§3.3 are **deliberate identity and anti-pattern choices for this package**, not claims that other factions forbid them. Likewise, partner-faction notes in §6.4 are coalition suggestions; partner spikes define their own mechanics.
- **Legacy pool shape and preset shells:** the old 56-card pool, old starter decks, old cost-model curves/weights/pip schedule, old keyword-count conventions ("3 keywords/faction"), and old card-slot distribution (e.g., 4 Units per faction) are discarded. This report proposes a new shape (24–28/40 Units; 5 generic keywords shared across factions; new primitives).

**Kept only as evidence (not design):** the balance-spike measurements of legacy failure modes (dominance, noninteractive wins, deck-outs, Debt non-impact, pacing) are cited in §2 solely to set guardrails that the new design must not repeat. Current engine/schema code is inspected only to judge feasibility and to identify new primitives needed — it is not a limit on what may be proposed.

---

## 1. Fantasy and identity

### 1.1 Institutional identity and goals

Commerce is not a shop, a bank, or a caricature of modern finance. In the dark-industrial capital it is the ecosystem of **chartered commercial institutions**: merchant houses, guild exchanges, counting-houses, bonded warehouses, canal and caravan combines, toll companies, pawnbrokers, insurance syndicates, and contract-enforcement offices. Its power is not production (Industry) or force (Military) or law (Government) or illicit networks (Underworld) — it is the **relationship** itself: who owes whom, who is bound to deliver, who holds the note, and who can call the debt at the worst possible moment.

**Goals in the capital:**

- Control the **flows** of the city — goods, credit, labor, passage, information — not the throne itself. Commerce does not own the capital canonically; it holds the charters, mortgages, toll rights, and supply lines *around* the capital, and it makes every contender pay a price to move through that web.
- Convert **every relationship into a ledger entry**: a favor becomes an obligation; a sale becomes a retainer; a loan becomes leverage.
- Make the opponent choose between **paying** (tempo/mana) and **bleeding** (life/board). That choice, repeated across a game, is the Commerce clock.

**Institutional tone:** ledger-cold, velvet-glove coercion, risk-hungry, contractual, theatrical with small print. A Commerce organization rarely shouts; it produces a sealed note with three signatures and a bailiff at the door. Magic is part of commerce — arcane scriveners, oath-bound ledgers, clockwork clearing-houses, minted scrip with binding runes — not a separate "spell" theme.

### 1.2 Motifs, roles, and species flavor

- **Visual/verbal motifs:** iron-stamped ledgers, wax seals and ribboned contracts, promissory notes, tally-chains, warehouse cranes, canal barges, toll gates and turnpikes, counting frames and coin-scales, bonded warehouses, contract bells, debtor ledgers, auction gavels, ledger-engines and clockwork clearing-houses.
- **Unit roles (all are Units first, not spells):** Factors and brokers (deal-makers, Debt appliers); Caravan outriders and warehouse guards (combat bodies, `Collect`); Bailiffs and bonded enforcers (Debt collection, `Foreclosure`); Clerks, scribes, and appraisers (`Haggle`, processing/reclaim); Porters, stevedores, and drivers (wide cheap bodies/token generators); Pawnbrokers and underwriters (reclaim, buy-back, `Buyout`); Toll-wardens and tax-farmers (attack taxes/`Toll`); Financiers and speculators (Credit/`Financed`, tempo).
- **Species flavor (secondary, never required):** humans run many counting-houses; dwarves are sought as mint-wardens, appraisers, and oath-keepers; goblins flourish as clerks, couriers, and fast-talking factors; construct porters and calculating engines are bonded assets; elves carry old-charter archives and brokerage houses; dragon-blooded or drake couriers serve as caravan glamour and insurance guarantees. No species is mechanically required, and no species is locked out of Commerce.

### 1.3 Anti-identity: deliberate exclusions for this Commerce package

These are **deliberate design exclusions for Commerce's baseline** (not claims that another faction exclusively owns the primitive, and not a ban on future shared cards). All shared primitives remain available to any faction; the point is that Commerce's chosen loop wins through commercial Units and obligations, not through the following:

- **Not the repeatable card-draw/drain engine:** no repeatable draw engine, no automatic "whenever you deploy, opponent loses life", no "draw 2 + Debt" engine, no setup-draw Doctrine, no unconditional drain loop.
- **Not permanent capacity ramp:** no permanent capacity gain or extra Processing in Commerce's baseline; `Financed`/Credit is temporary and debt-backed. (Unit density + `unit_processed` payoffs are how Commerce interacts with capacity.)
- **Not unconditional removal:** no unconditional destroy/damage-to-unit package; Commerce removal is Debt-gated `Foreclosure` (or at most one opponent-offer card), 1–2 cards total. Combat is the main interaction.
- **Not graveyard recursion or sacrifice-as-resource-cost:** no generic Graveyard recursion; no "sacrifice for mana/cards" loop. Commerce uses only bounded `Buyout` (sacrifice its own token/unit for permanent stats) and processed-pile buy-back with capacity loss.
- **Not Shield/stall/tax-lock:** no Shield gain, no life gain, no hard lock preventing play; Debt taxes tempo or life by the victim's choice. Life loss from Debt default bypasses Shield, so Commerce gets reach without a defensive engine.
- **Not "taxes everything" / institution mimicry:** Commerce prices **obligations, enterprise, and exchange** with Debt/leverage/temporary credit/Buyout, rather than taxing attacks or building institutions. This differentiates feel without constraining other factions' mechanics.

### 1.4 Strengths, weaknesses, play feel

**Strengths**

- **Unit-driven tempo with reach:** cheap to mid-cost Units that attack profitably when Debt is on the defending player; Debt default life loss bypasses Shield, giving Commerce reach through defensive walls.
- **Decision-dense obligations:** Debt forces the victim to choose between mana tempo and life each Start Phase; `Toll`/`Collect` convert attacks into compounding pressure.
- **Card quality without card advantage:** `Haggle` filters draws card-neutrally; `Buyout` turns spare tokens/units into permanent stats; reclaim turns processed fodder back into hand cards at the cost of capacity.
- **Flexible conversion and coalition glue:** Debt, token fodder, filtering, and `Buyout` are useful to every partner without depending on them.
- **Mid-game staying power through efficient attacks:** many bodies at 2–4 MV; tokens for wide attacks and chump blocks.

**Weaknesses**

- **Needs a board and attacks:** if Units are removed or cannot attack, Debt application, `Collect`, and `Buyout` stall. No drain bypass and no reach from hand.
- **No unconditional removal, no capacity ramp, no Shield, no life gain, minimal recursion:** must win through Unit combat and leverage, not attrition.
- **Slightly below-rate raw stats:** keyworded bodies pay for their abilities; a pure stat-check plan loses to Military/Industry curves.
- **Debt can be paid:** opponents with spare primary resources can clear Debt before it becomes lethal and turn off `Collect`/`Foreclosure` thresholds (though paying costs tempo).
- **Soft to board sweepers/pingers and to fast evasive/tall boards:** wide tokens die to AoE; Debt needs a turn or two to bite.

**Play feel (the "feel test"):** a Commerce game should feel like *running a campaign of accounts and collectors*: drop a bench of clerks, factors, and bailiffs; mark the opponent's ledger with attacks; watch them decide each Start Phase whether to pay their notes or bleed; then call in the notes with `Collect` attackers and a `Foreclosure` while the trade company closes with wide combat. Big plays come from `Financed`/`Borrow` tempo turns, not from drawing a fresh hand every turn.

### 1.5 Coalition offer and gain (summary; details in §6.4)

| Partner | What Commerce offers | What Commerce gains | Ordered organizational concepts |
| --- | --- | --- | --- |
| Industry | Combat Debt/leverage, `Haggle` filtering, `Buyout` sink for token fodder, priced tempo | Cheap bodies/token fodder, capacity ramp to pay for `Buyout`/engines, salvaged board resilience | **Commerce + Industry:** merchant house using manufactured stock and factory tokens as inventory; **Industry + Commerce:** industrial combine using commercial tolls, debt, and distribution to fund output |
| Military | Debt tax on blockers/attacks, `Collect` scaling, `Haggle` to find key fighters, `Buyout` on Recruit tokens | Combat buffs/removal/early pressure, disciplined blockers, Formation-style power | **Commerce + Military:** military-backed commercial enterprise (company stores, mercenary contracts); **Military + Commerce:** commercially financed military (war bonds, supply tolls) |
| Government | Debt pressure, combat clock, `Haggle` smoothing, `Buyout` stats | Shield/defensive stability, unconditional removal, Pin, taxation that slows the opponent | **Commerce + Government:** state-managed economy (public contracts, toll farms); **Government + Commerce:** chartered commercial institution (chartered monopoly, regulated exchange) |
| Underworld | Debt that can be called in, filtering, `Buyout` fodder conversion, token bodies | Cheap evasive/sacrificial bodies, graveyard value, pinpoint disruption/removal, `Exploit`-style reach | **Commerce + Underworld:** black-market enterprise (fences, loan sharks, bonded smugglers); **Underworld + Commerce:** commercial criminal network (protection rackets, contraband exchange) |

---

## 2. Lessons from legacy Commerce (measured evidence, not design constraint)

Legacy Gen-1 Commerce was not merely overtuned; it was structurally pointed at the wrong gameplay. Its card/keyword/Leader/Doctrine choices are **discarded** (see §0.1); we keep only the measured failure modes as guardrails so the fresh design does not recreate them. Evidence from the committed balance spikes:

- **Draw/drain engine dominance in Standard:** the Standard Commerce preset went **35/40 = 87.5%** pooled across two seeds (`docs/balance-spikes/certification-baseline.md`, `docs/balance-spikes/balance-check-current.md`), flagged dominance/unfair on both seeds (90% and 85%; beats Government 10/10, Underworld 10/10, Industry 9/10, Military 6/10). It won with **0 unit damage** and an opponent that never attacked or blocked in **47–56%** of wins ("noninteractive win share").
- **Draw quantity and deck-outs:** Commerce produced **19.1 draws/game** (11.5 effect draws) with 0.95 mana utilization in the economy spike; every observed certification deck-out (12/12; 9.4% of Commerce candidate-games) was a Commerce deck; Open Ledger (`com_doctrine_1`) candidates were weak/deck-out prone (15.6% win rate, 5/32), while Venture Capital (`com_doctrine_2`) candidates jumped to 81.2% wins but 19.9–20.2 average turns. Starter Commerce was bimodal and rejected both seeds (`docs/balance-spikes/certification-baseline.md` §3).
- **No board:** Commerce board power at turn 5 was **3.19** vs. Industry **10.27** (current pool); tier_1 board power was **2.43**; damage was split 15.44 combat / 11.91 effect drain; tier_1 was 3.81 combat / 14.77 effect.
- **Debt was a non-mechanic:** Debt received per victim was 0.29–0.95/game in tier_1 and 1.6–2.0/game current; payment rate **≈100%** with ~0.00–0.01/game forgiven; effective mana tax only **2–6%** of victim mana spent; Debt could not produce reach or lethal, and the model still priced `add_debt` at 0.9 points vs. 0.7 for player damage (`docs/balance-spikes/economy-and-ramp.md` §3.5.F).
- **Cheap removal + Debt value pileup:** `Hostile Takeover` and `Leveraged Buyout` were 2-damage removal spells with Debt attached; combined with 7 draw cards and 5 Debt cards in the pool, Commerce stacked value without board commitment.
- **Keyword/leader/doctrine shape:** Dividend (`unit_deployed` drain), Brokerage (`pay 1: draw 1 + Debt`), and Tariff (`turn_started` drain) were mostly automatic/engine triggers; Marlow added double drain + aura, Magnate added Brokerage + drain/heal; Open Ledger was setup draw + repeatable draw/drain; Venture Capital was life buffer + repeatable drain/Debt. Nothing about the faction asked the player to make a deal, price a risk, or attack for value.
- **Pacing:** current 1v1 averages sat around 16–18 turns with Government mirrors up to 35; the reset wants pacing **up a little** (spike target band 8–14 turns; our Commerce target 10–13 own turns / 8–14 total). Passive engines slow or degenerate games; attack-bound engines close them.

**Structural safeguards derived from the above (all Proposed):**

1. **No repeatable raw card draw in Commerce.** No setup-draw Doctrine, no "pay 1: draw" activated keyword, no draw on Debt/removal, no draw-on-deploy. Draw exists only as (a) one-shot paid Directives/Operations with tempo cost (e.g., 2-mana draw 2) and (b) card-neutral `Haggle` looting. Target ≤6 effect draws/game, ≤12 total cards drawn, 0% deck-out.
2. **No card both adds Debt and removes/damages an opposing unit/permanent.** Removal is **Foreclosure**: conditional on the target's controller already having 3+ Debt (or the opponent-offer variant documented in §8), one or two cards at most, no Debt rider.
3. **No automatic non-combat drain loops.** No "start of turn opponent loses life" or "whenever you deploy, opponent loses life" on Commerce cards. Non-combat damage comes only from Debt default, which is the opponent's own choice and is bounded by the Debt cap; target ≤25–30% of total damage from non-combat; ≥65% from combat.
4. **Debt must have a real choice and a real payoff:** persistent pay-or-bleed Debt (`C-01`), `Collect`/`Foreclosure` payoffs, and hard caps (max 3 Debt on a player, max 2 Debt per single effect, 1/turn on repeatable sources).
5. **Units are the deck's engine and the majority card type:** 24–28/40 Units, all keyword/payoff engines on Units/Leaders; non-Units are support only.

---

## 3. Desired core mechanics (capability-first)

### 3.1 Core loop

1. **Deploy commercial agents (Units)** on curve; build a board of factors, clerks, and bailiffs.
2. **Attack to apply obligations** (`Toll`/Debt on the defending player; `Collect` units scale off that Debt; tokens/`Buyout` create tall and wide threats).
3. **Force the Start-Phase ledger choice:** the opponent either spends primary resources to clear Debt (losing tempo, potentially turning off `Collect` and `Foreclosure` thresholds) or bleeds 2 life per unpaid point (bypassing Shield).
4. **Cash in obligations:** `Foreclosure` removes a debtor's Unit; Debt payoffs and `Collect` convert Debt into board advantage and life pressure.
5. **Convert surplus** with bounded exchange: `Haggle` filters, `Buyout` folds tokens/units into permanent stats, reclaim buys back processed cards at -1 capacity, `Financed`/`Borrow` accelerate a key turn at the price of later Debt.
6. **Close with Unit combat** (wide attacks, tokens, tall `Buyout` units, Debt default reach).

### 3.2 Mechanic pillars

#### 3.2.1 Unit-forward commercial agents and processing

- Every Commerce card design starts with a **Unit or Leader** role; non-Unit slots (Infrastructure/Directive/Operation) exist to support Units (Debt-gated removal, one-shot draw, reactive trap, surcharge) and are capped at 35–40% of the deck.
- **Deck shape:** Standard mono-Commerce = 24 Units + 16 non-Units (60% Units), allowed range 24–28 Units (60–70%); solo starter = 3 tier-1 Unit designs × 8 copies (24 Units) + 2 tier-1 non-Unit designs × 8 copies (16). Opening-hand and per-turn Unit availability numbers are in §5.2.
- **Processing is a first-class decision, not hidden ramp.** Because only Units can be processed (`P-14`), a unit-dense Commerce list reliably processes every turn for +1 capacity. Commerce adds:
  - `unit_processed` as a generic trigger event (`C-06`) so Units/Doctrines/Infrastructure can reward *choosing* to process a card (e.g., L3/ D3 give +1/+1 until end of turn; never extra capacity or raw cards).
  - **Processed-pile buy-back** (existing `reclaim_processed` semantics): returning a processed Unit to hand removes the 1 capacity it granted; bounded once per turn on a Unit/Doctrine. It is card-neutral (the card was already yours) and creates a real decision: keep the mana or recover a body for redeploy.
  - No Commerce-specific processing exception, no extra processing, no permanent capacity ramp (deliberately excluded from Commerce's package — see §0.1/§3.3).
- **Unit tokens:** Commerce's token is a vanilla **1/1 Agent** (`com_agent_token`), created in bounded, single-trigger amounts (e.g., L1 once per turn; a Tier-1 Unit's ETB; `Caravan Outrider`; Operation trap). Tokens cannot be processed and vanish when they leave play; they are fodder for `Buyout` and wide attacks, not a resource engine.

#### 3.2.2 Leverage: reworked Debt and Foreclosure

**Proposed Debt rule (`C-01`, shared core; replaces legacy auto-pay-and-forgive):**

- A player may have at most **3 Debt** (cap value provisional; tune 3–4). Debt is public.
- At the start of a player's turn (after resources refresh), for each point of Debt, that player may **pay 1 available primary-faction resource to clear that point**; each point not paid causes that player to **lose 2 life** and the Debt remains. (Alternative simpler auto-pay variant without choice is noted in §8; print/teach both as Proposed.)
- Paying requires primary-faction resources only (faction identity preserved; generic/other factions cannot pay Debt). `lose_life`-style consequences bypass Shield.
- This makes Debt persistent until paid, so it can be present on the opponent's turn for `Collect`/`Foreclosure`; it gives real tempo-vs-life decisions; it gives Commerce reach; and it fixes the legacy "almost always paid, 2–6% tax, never lethal" failure without raising Debt amounts.
- **Restrictions for Commerce:** Debt is added only by `Toll` attacks, Debt-focused Unit/Leader/Doctrine abilities at ≤2 Debt per effect, and at most one repeatable Debt source per card (no "add Debt + draw" or "add Debt + damage unit" cards). Debt effects are never stapled to card draw or unconditional removal.

**Foreclosure (conditional removal; not a keyword):** "Destroy target opposing Unit whose controller has 3 or more Debt." Only 1–2 cards/Doctrine activations in Commerce; no Debt rider; uses a new target restriction `controller_debt_at_least_N` (`C-03`). The opponent can escape by clearing Debt at Start (paying) — that is the counterplay and the intended tension. An opponent-choice alternative ("destroy unless its controller pays 2 generic", `C-09`) is a stretch candidate for one marquee card; see §8.

**Debt payoff types (no drain loops):**

- `Collect N` keyword (combat power for attacking an indebted player) — the main Unit payoff.
- Collection triggers on `debt_paid`/`debt_defaulted` (`C-06`) limited to once per turn on a Unit/Leader (e.g., create a 1/1 Agent; give a friendly Unit +1/+1 until end of turn) — optional 1–2 cards, no card draw.
- `Foreclosure` (conditional removal) and Doctrine aura/payoff.
- No "each opponent loses N life at start of turn" or "when opponent pays Debt, burn them" loops.

#### 3.2.3 Credit and tempo: temporary resources / Borrow / Financed

- **New primitive `C-07`:** **temporary generic resources** — added to `available` only (not capacity), usable for generic cost portions only (never colored pips), expiring at End Phase; UI shows a distinct expiring chip; payment planning spends expiring resources first (implementation choice).
- **Financed N** keyword and **Borrow N** card/Leader/Doctrine effect: "Gain N temporary generic resources; gain N Debt." Example: Leader/Doctrine or Directive "Borrow 2" accelerates a turn-3 play at the cost of 2 Debt (pay 2 primary later or lose 4 life total). Once-per-turn per source; Debt cap 3 limits abuse; no other resource transfer.
- This is the faction's "financial leverage" mechanic, raises pace (explosive turns) while keeping a real delayed cost, and does not generate card advantage or permanent ramp.

#### 3.2.4 Enterprise and exchange: tokens, sacrifice, reclaim, looting, surcharge

- **Buyout (sacrifice → permanent stats):** optional sacrifice of another friendly Unit/token on entry; tokens vanish, non-tokens go to Graveyard (fires `unit_sacrificed`); no destruction triggers; permanent `modify_stats`. Bounded once per entry; no "whenever you sacrifice" infinite loops (limit sacrifice payoffs to once/turn and non-token conditions where needed).
- **Reclaim/buy-back:** processed Unit → hand at -1 capacity (existing I-51 semantics), once per turn; 1–2 cards scale with processing; no extra card draw. Optional `C-10` P2 cross-player processed-zone "Audit/Acquisition" is explored in §8 but not baseline.
- **Looting, not drawing:** `Haggle N` = draw N, then discard N (card-neutral selection; new `discard_choice` primitive `C-04`). Commerce's card flow identity is **selection**: it puts the right Unit in hand, not more cards. No setup draw; no repeatable draw engine.
- **One-shot draw:** at most 1–2 Directive/Operation cards ("Letters of Credit", Tier-1 Directive, MV2, 2 Commerce pips: "Draw 2 cards.") with no Debt/removal rider; one-shot only.
- **Surcharge / price (`C-08`, P1):** temporary or persistent player-level generic surcharge, e.g. "The first Unit each opponent deploys each turn costs 1 more generic." One card/Doctrine at most; capped at +1, never applies to processing, existing Operations, or tokens; never stacks from multiple sources; it slows the opponent's board development without hard-locking. Optional if core rejects cost modifiers.

#### 3.2.5 Combat, interaction, and win conditions

- **Combat is the clock:** attack-triggered Debt (`Toll`), Debt-conditioned attack scaling (`Collect`), token/tall `Buyout` units, and team power auras (L1/D1) provide a midrange beatdown plan.
- **Interaction policy:** combat damage/blocking, Debt-gated `Foreclosure` (1–2 cards), pre-invested Operations (traps; e.g., "Escrow Guarantee": when attacked, create a 1/1 Agent and attacker gains 1 Debt), and optional opponent-offer removal (stretch, one card). No unconditional kill, no damage-based removal package, no discard.
- **Win conditions:** (1) primary: Unit combat + Debt default reach; (2) secondary: tall `Buyout`/token board overrun with `Collect`; (3) tempo finish: `Financed`/`Borrow` burst into a lethal attack or `Foreclosure` on a key blocker. No alternate non-combat win condition.
- **Damage mix targets (Proposed):** ≥65% combat damage; ≤25–30% Debt-default life loss; 0% automatic drain; no more than ~6 effect draws/game; 0% deck-out; average game 10–13 own turns (8–14 total).

### 3.3 Explicit non-goals / rejected for Commerce

| Rejected pattern | Reason / replacement |
| --- | --- |
| Repeatable draw engine (Brokerage/Open Ledger style) | Caused legacy dominance, deck-outs, noninteractive wins. Replaced by `Haggle`, bounded reclaim, one-shot Directive draw. |
| Removal + Debt / removal + draw value cards | Legacy Hostile Takeover/Leveraged Buyout value pileup. Replaced by Debt-gated Foreclosure with no rider. |
| Automatic start-of-turn or deploy-trigger drain (Tariff/Dividend style) | Noninteractive damage; replaced by attack-bound Debt and opponent's default choice. |
| Permanent capacity ramp / extra processing | Deliberately excluded from Commerce's baseline to keep pacing/math simple and avoid repeating the legacy ramp/engine power spiral; `Financed`/Credit is temporary and debt-backed only. |
| Shield gain / life gain / tax hard-lock / stall | Slows pacing and works against the unit-forward clock; Commerce closes with combat and Debt choice instead. |
| Unconditional removal or damage spells | Would erase Commerce's board- and Debt-dependence; removal is conditional on Debt (or an offer) and limited to 1–2 cards. |
| Graveyard recursion / sacrifice-as-resource-cost loop | Would blur Commerce with attrition/value-pile loops and slow games; Commerce uses bounded `Buyout` (own tokens/units) and processed reclaim only. |
| New named counters/Liens as baseline | Added complexity for marginal depth; Debt + `Collect`/`Foreclosure` carry the obligation fantasy; counters stay P2 optional. |

### 3.4 New primitives, actions, statuses, and rules support requested

The designer explicitly invited new mechanics beyond the legacy vocabulary. The list below is **all generic, closed-vocabulary, deterministic extensions** (not per-card scripts); each entry names priority, why Commerce needs it, and whether it is shared by any faction. **P0 = required for this Commerce baseline and its keywords; P1 = strongly desired (defines Commerce or enables its marquee cards); P2 = optional/stretch; P3 = deferred/not recommended.**

| ID | Primitive / rule support | Priority | Why Commerce needs it / use | Genericity |
| --- | --- | --- | --- | --- |
| **C-01** | **Debt rework + Start-Phase payment choice**: persistent Debt, cap (Proposed 3), Start-Phase pending decision/action `resolve_debt` (pay 1 primary per cleared point; lose 2 life per unpaid point; Debt remains), self-Debt allowed, events `debt_paid`/`debt_defaulted`, telemetry debt paid/defaulted/life lost, auto-policy for bots/UI | **P0** | Makes Debt a real choice and reach (fixes ~100% paid / 2–6% tax / never lethal); keeps Debt on opponent during Commerce's turn so `Collect`/`Foreclosure` work; enables `Financed` and `Toll`. | Generic shared core; any faction may add/pay Debt. |
| **C-02** | **Source-scoped combat triggers**: `this_attacks`, `this_blocks`, `this_deals_combat_damage` events carrying source instance + attacker/defender/blocker ids; context available to conditions/effects; block/combat-damage contexts; trigger still resolves per normal source rules | **P0** | `Toll`/`Collect` and all self-attack payoffs need "this unit attacks"; legacy `attack_declared` is army/controller-wide. | Generic; every faction can print self-combat keywords. |
| **C-03** | **Parameterized conditions and target restrictions**: condition schema params (e.g., `defending_player_debt_at_least_N`, `opponent_debt_at_least_N`, `self_friendly_units_at_least_N` optional), target restriction `controller_debt_at_least_N`; conditions checked at trigger resolution | **P0** | `Collect N` condition; `Foreclosure` target restriction; deterministic trigger-order interaction (Toll resolves first → Collect sees Debt). | Generic closed-vocab predicates. |
| **C-04** | **Chosen discard from own hand (`discard_choice`)**: pending decision/action to select N cards in hand (or choose up to N), deterministic bot policy (discard least valuable), UI multi-select, graveyard entry events per discarded non-token | **P0** | `Haggle N` and all card-neutral looting/filtering; replaces `discard_random` for self and enables selection identity. | Generic. |
| **C-05** | **Optional / linked effects**: structured optional action/cost with "if you do" gating subsequent effects (e.g., optional target for `sacrifice`, `gain_temporary_resource`, linked `add_debt`); controller-side choice; schema `optional_cost`/`if_do` grouping | **P0** | `Buyout N` (may sacrifice; if you do, buff), `Financed N` (may take loan; if you do, Debt), optional reclaim; avoids mandatory detrimental text. | Generic. |
| **C-06** | **Economic trigger events**: `unit_processed` (owner processes/moves a Unit to Processing Zone; context card/faction/capacity), `debt_added` (target seat, amount, source/creditor), `debt_paid`/`debt_defaulted` (seat, amount, life lost), optional `unit_reclaimed`; reuse `processing_left`; once-per-turn trigger support on any source | **P0** | L3/D3/processing payoffs; D2/collection payoffs; makes processing a first-class decision and lets any faction react to Debt/processing. | Generic. |
| **C-07** | **Temporary resources / Credit**: `gain_temporary_resource` (generic only; added to available, not capacity; expires End Phase; not usable for colored pips; payment UI/cleanup; public indicator); optional `borrow` action/effect; Debt cap interplay | **P1** | `Financed N`, `Borrow` tempo turns, financial leverage without permanent ramp/card advantage; pace accelerator. | Generic. |
| **C-08** | **Surcharge / cost-modifier layer**: player-level temporary/persistent generic surcharge or discount on first Unit per turn (capped +1; not on tokens/processing/Operations; folded into cost/legality/UI/AI; disappears when source leaves) | **P1** | One tariff/toll card or Doctrine activation ("first Unit each opponent deploys costs 1 more"); taxes plays without Debt/removal or hard locks. | Generic (cost modifiers usable by any faction). |
| **C-09** | **Opponent offer / pay-or-suffer choice**: non-active player pending decision (`offer`: pay X generic or suffer effect); deterministic bot policy; multiplayer pending-decision ownership/timeout; closed schema `offer` op with fixed modes | **P1/P2** (stretch; at most 1–2 marquee cards) | Negotiation/deal fantasy (e.g., "Foreclosure: destroy target opposing Unit unless its controller pays 2 generic"); must **not** be used in keywords (keeps prompts rare; preserves pacing). | Generic. |
| **C-10** | **Cross-player processed-zone operations**: move an opponent's processed card to its owner's Graveyard (Audit/Foreclose) or into the effect controller's hand with explicit ownership and playability rules (`C-10` needs rule for off-faction card play/colored pips); capacity loss applies to owner; token/summoning cleanup | **P2** | Optional "audit the market" interaction with processing piles; contested economic space; not baseline (risk of hating core processing). | Generic zone ops; Commerce-first optional. |
| **C-11** | **Named counters / markers on card instances** (counter map, add/remove/consume, public in view) | **P2** | Only if a unit-level Lien obligation is wanted later (e.g., Lien marker enables Foreclosure/disable); baseline uses Debt only. | Generic status/counter system. |
| **C-12** | **Top-deck peek / appraise**: look at top N, choose/keep, bottom/reorder the rest (choice from private deck; UI/AI) | **P2** | Alternative filtering engine ("Appraise 2: look at top 2, keep one and bottom one") if `Haggle` is not enough; never net-draw. | Generic. |
| **C-13** | **Shared Market row / Escrow zone** (public market cards buyable by either player; or face-up escrow deposits claimed later) | **P3 deferred** | Thematically strong "exchange", but a new shared zone + action protocol + multiplayer/UI/AI/balance cost is too heavy for the Gen-1 reset baseline; revisit only if core reset wants a shared-market subsystem. | Global. |
| **C-14** | **Player-to-player resource/capacity transfer** | **P3 rejected/deferred** | No clear gameplay need beyond Debt/Credit; generic pool + Debt covers leverage; transfer would blur faction resource pips. | Generic. |
| **Support** | **Schema/engine/support hooks**: keyword schema `allowed_card_types` (Toll/Collect only on Units/Leaders; Buyout/Haggle/Financed on Units/Leaders); cost-model weights for new ops/events/statuses; AI scoring/policies for Debt choice, `discard_choice`, optional effects, offers, surcharge payment, temporary resources; telemetry counters (debt added/paid/defaulted/life lost, temp resources gained/spent/expired, surcharges, unit_processed, trigger events, combat vs non-combat damage, effect draws, deck-out reason) | **P0/P1** | New mechanics cannot be tuned or validated without bot support and telemetry (legacy spikes repeatedly showed unscored ops distort results). | Generic tooling/rules support. |

**Notes on the P0 dependency:** `Collect` and `Foreclosure` assume persistent Debt (`C-01`). If the core reset keeps legacy clearing Debt (auto-paid and cleared at the victim's next Start), then (a) Debt is gone before Commerce's next attack, so `Collect` only works within the same combat via trigger ordering with `Toll`, and (b) `Foreclosure` can only be cast on the same turn Debt was applied. Fallback: keep Debt one-turn but add a separate unit-level `Lien`/mark (`C-11`) or apply Debt during the opponent's turn; this is strictly weaker and is **not** recommended. See §8 OQ-01.

---

## 4. Keywords as generic combinations of core mechanics

**Design rules applied to all five keywords (Proposed):**

- Each keyword is a **named, parameterized (`amount` N 1–5; recommended ranges below) template** combining **two or more core mechanics/primitives** (zones, costs, combat, statuses, resources, choices).
- **No faction lock:** templates reference only generic mechanics; they contain no Commerce resource pip, no Commerce-only token/status, no faction condition. Any faction may print any of these keywords, defined by its own flavor and numbers. The shared keyword library should remain faction-agnostic; Commerce is simply the first heavy user of this package.
- **Closed vocabulary, deterministic, no per-card scripts:** each expands via the content compiler/keyword schema into ordinary abilities. No keyword draws net cards, removes Units unconditionally, ramps capacity, or creates a prompt-heavy opponent choice.
- **Composable:** multiple keywords can appear on one card; triggers resolve in the normal APNAP/player-chosen trigger order. Suggested `allowed_card_types`: `unit`, `leader` (Unit-like; Infrastructure would need separate wording, so restrict these five at first).
- **Starting cost-model weights are provisional calibration hooks**, not final pricing; validate against new telemetry/bot scoring before locking (see §8 OQ-13).

| Keyword | Template rules text | Core-mechanics combination | Amount range | Starting weight (Proposed) | Pacing/role |
| --- | --- | --- | --- | --- | --- |
| **Toll N** | "Whenever this unit attacks, the defending player gains N Debt." | Combat attack declaration (`this_attacks`) + player obligation status (`Debt`) | 1–2 typical (1–3 max) | 1.0–1.2 points/amount | Applies obligation while attacking; drives the clock and sets up `Collect`/Foreclosure. |
| **Collect N** | "Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn." | Combat attack declaration (`this_attacks`) + parameterized obligation condition (`defending_player_has_debt`) + temporary stat modification (`modify_stats until_end_of_turn`) | 1–3; 2 typical | 1.5–1.8 points/amount | Payoff/combat scaling; closes games; turns opponent's unpaid Debt into combat power. |
| **Buyout N** | "When this unit enters the battlefield, you may sacrifice another friendly Unit. If you do, this unit gets +N/+N permanently." | Unit deployment event + optional sacrifice (zone move to Graveyard/token removal, `unit_sacrificed` event) + permanent stat modification | 1–2 typical (1–3 max) | 1.6–2.0 points/amount | Converts spare tokens/units into a tall permanent threat; unit-forward. |
| **Haggle N** | "When this unit enters the battlefield, draw N cards, then discard N cards." | Unit deployment event + card draw (`draw_cards`) + chosen discard from hand (`discard_choice`); zone/hand selection | 1–2 typical (1–2 max) | 0.5–0.8 points/amount | Card-neutral smoothing; replaces card-advantage engine. |
| **Financed N** | "When this unit enters the battlefield, you may gain N temporary generic resources. If you do, you gain N Debt." | Unit deployment event + optional temporary resource (Credit, generic-only, expires End Phase) + self-obligation (Debt) | 1–2 typical | 0.2–0.4 points/amount | Tempo accelerator with delayed cost; raises pace; bounded by Debt cap. |

### 4.1 Keyword details and rulings

**Toll N**
- Rules text: *Whenever this unit attacks, the defending player gains N Debt.*
- Template: triggered ability, event `this_attacks` (`C-02`), effect `add_debt` amount `{amount}`, target scope `defending_player` (in multiplayer only the targeted defender, not "each opponent"; FFA/team target is the unit's chosen target).
- Rulings/edge cases: triggers once per attack declaration; if attacker is removed before resolution the trigger still resolves per normal triggered-ability rules (no target selection needed); Debt cap clamps to 3 (any excess is not added — log it; no "instead damage" unless a future card says so).
- Why generic: any faction can have a "war-bond"/"protection"/"tax" unit that attacks to impose Debt.
- Cross-faction examples (illustrative): Government tax-farmer (`Toll 1`), Underworld loan enforcer (`Toll 1`), Military war-bond levy unit (`Toll 1`), Industry company-town overseer (`Toll 1`).

**Collect N**
- Rules text: *Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn.*
- Template: triggered ability, event `this_attacks`, condition `defending_player_debt_at_least_1` evaluated when the trigger resolves (`C-03`), effect `modify_stats` power `{amount}`, toughness 0, target self, duration `until_end_of_turn`.
- Rulings: condition is checked at resolution, so if a `Toll` unit's trigger resolves first in the same combat (same controller orders simultaneous triggers), the defending player now has Debt and `Collect` turns on. If the defender paid all Debt at their Start, `Collect` does nothing until Debt is reapplied. Bonus is power-only (no toughness; avoids defensive stalling) and expires at End Phase.
- Why generic: any faction can have a "collector"/"bounty hunter" that hits harder against indebted players.
- Cross-faction examples: Underworld loan shark (`Collect 2`), Military punitive expedition (`Collect 1`), Government bailiff (`Collect 2`), Industry debt-collection thug (`Collect 1`).

**Buyout N**
- Rules text: *When this unit enters the battlefield, you may sacrifice another friendly Unit. If you do, this unit gets +N/+N permanently.*
- Template: triggered ability on unit entry (`unit_deployed`/ETB), optional `sacrifice` target scope `friendly_unit` restriction `other`, linked condition "if you do" (`C-05`), `modify_stats` power `{N}`, toughness `{N}`, target self, duration `permanent`.
- Rulings: another friendly Unit may be a token (token vanishes, never enters Graveyard) or a non-token Unit (goes to owner's Graveyard, fires `unit_sacrificed`; sacrifice is not destruction, so no `unit_destroyed` triggers). Cannot sacrifice itself. If no other friendly Unit exists, the ability does nothing. Blinking/re-entering the unit triggers `Buyout` again normally, but each trigger requires sacrificing a real Unit/token; no free loop.
- Why generic: any faction can have a "consolidate/absorb" unit that trades a smaller unit/token for permanent stats.
- Cross-faction examples: Industry machine absorbing a Foundry Worker (`Buyout 2`), Underworld initiate consuming a lackey (`Buyout 2`), Military officer promoting after a recruit is spent (`Buyout 1`), Government office absorbing a clerk (`Buyout 1`).

**Haggle N**
- Rules text: *When this unit enters the battlefield, draw N cards, then discard N cards.*
- Template: triggered ability on unit entry, `draw_cards` count `{N}`, then `discard_choice` count `{N}` (new primitive `C-04`).
- Rulings: draw first, then choose N cards in hand to discard (hand always has at least N after drawing; if the deck empties during the draw, normal empty-deck elimination applies — the controller may decline to deploy near deck-out). Discarding non-token cards fires `card_entered_graveyard`; tokens are never in hand. Net card count is zero (selection only). AI/bot must pick worst cards deterministically; human gets a hand multi-select modal. Keep amount ≤2.
- Why generic: any faction can have a "smooth/filter" unit; it is the honest alternative to cantrip draw engines.
- Cross-faction examples: Government clerk (`Haggle 1`), Underworld fence (`Haggle 1`), Military quartermaster (`Haggle 1`), Industry requisitions officer (`Haggle 1`).

**Financed N**
- Rules text: *When this unit enters the battlefield, you may gain N temporary generic resources. If you do, you gain N Debt.*
- Template: triggered ability on unit entry, optional `gain_temporary_resource` amount `{N}`, faction `generic`, duration `end_of_turn` (`C-07`), linked `add_debt` amount `{N}` targeting self (`C-01` self-Debt support), optional linked effect `C-05`.
- Rulings: temporary generic resources are available-only (never capacity), can pay only generic cost portions (never colored pips), and expire at End Phase if unused; choosing the option is optional and only legal if adding N Debt would not exceed the Debt cap (or the player may decline; see §8 OQ-02 for cap-clamp policy). Debt resolves at the controller's next Start Phase under `C-01`. No net card/resource advantage: you borrow tempo and pay resources or life later.
- Why generic: any faction can print a "borrowed/leveraged/risky" unit that accelerates a turn; it is a reusable cost/status combination, not a Commerce-only rule.
- Cross-faction examples: Underworld smuggler financed by a loan (`Financed 1`), Military war-bond recruiter (`Financed 2`), Government deficit clerk (`Financed 1`), Industry expansion foreman (`Financed 2`).

### 4.2 Rejected keyword ideas (boundary check)

- **"Insure N" / pay-to-survive replacement** (replacement effect + resource payment): interesting defensively but adds a replacement-effect layer and slows games; rejected for baseline (complexity/pacing).
- **"Foreclose N" keyword** (Debt-gated destroy): removal should not be a keyword in the shared library; keep as one conditional card/Doctrine.
- **Pure drain keywords (`Tariff`/`Dividend` legacy)**: promote non-interaction; rejected.
- **Draw/Debt keyword (`Brokerage` legacy)**: violates the no-draw-with-Debt structural rule; rejected.
- **Named unique status keyword (`Lien`)**: requires counter system `C-11`; not needed for the core loop; P2 only.
- **Keyword with faction pip cost (legacy `Retrofit`/`Brokerage`)**: not generic by construction because it hardcodes a faction resource; generic keywords must use generic costs/no cost.

---

## 5. Unit-forward deck building, processing, and pacing fit

### 5.1 Typical composition and unit density

**Proposed target:** every Commerce constructed deck has **24–28 Units of 40 cards (60–70%)**, with Units always the largest card type; non-Units 12–16 cards. This is both a content-shape requirement (pool must contain enough playable Units) and a design guideline (no card type other than Units can exceed Units in a typical Commerce list).

**Illustrative Standard mono-Commerce skeleton** (10 designs × 4 copies = 40 cards; shown against the **current provisional** tier caps 20/12/8 — if the reset changes tier caps/ratios under U-13, rebalance the slot spread accordingly; the unit-majority principle is what carries over):

| Slot | Unit / non-Unit | Tier spread (designs × copies) | Card count | Share |
| --- | --- | --- | ---: | ---: |
| Units — cheap agents (2–3 designs) | Units | 3 tier_1 × 4 = 12 | 12 | 30% |
| Units — specialists (2 designs) | Units | 2 tier_2 × 4 = 8 | 8 | 20% |
| Units — elite payoff (1 design) | Units | 1 tier_3 × 4 = 4 | 4 | 10% |
| Infrastructure (2 designs, non-Unit) | Infrastructure | 2 tier_1 × 4 = 8 | 8 | 20% |
| Directive + Operation / second Directive (2 designs) | Directives/Operations | 1 tier_2 × 4 + 1 tier_3 × 4 = 8 | 8 | 20% |
| **Totals** | **24 Units / 16 non-Units** | **tier_1 20, tier_2 12, tier_3 8** | **40** | **60% Units** |

- A 28-Unit variant is legal (e.g., 12 tier_1 + 12 tier_2 + 4 tier_3 Units; 8 tier_1 + 0 tier_2 + 4 tier_3 non-Units = 20/12/8; 28/40 = 70% Units). A 24-Unit base is recommended for starter/preset stability.
- **Solo starter (tier_1 only, 40 cards, 8 copies × 5 designs):** **3 tier_1 Unit designs × 8 = 24 Units (60%) + 2 tier_1 non-Unit designs × 8 = 16 (40%)**. This fixes the legacy starter's 2 Units of 5 designs × 8 = 16 Units/40 (40%) while guaranteeing processable cards every turn.
- **Coalition 40-card guideline:** e.g., Commerce primary 24 (16 Units + 8 non-Units), secondary 10 (6 Units + 4 non-Units), dual 6 (4 Units + 2 non-Units) → 26/40 Units (65%); all primary ≥20, secondary ≤12, dual ≤8, shared tier caps 20/12/8 across both factions. Ensure primary Units outnumber secondary non-Units so Commerce remains the engine.
- **Pool content requirement:** each faction needs at least **6 Unit designs** (3 tier_1, 2 tier_2, 1 tier_3) plus **4 non-Unit designs** (2 tier_1, 1 tier_2, 1 tier_3) to support the standard skeleton; coalition/dual cards are extra. Non-Unit pool designs must not be required to reach unit-majority.

### 5.2 Processing and capacity consistency

Processing is the core resource decision (`P-01`, `P-14`): once per Development Phase, process one Unit from hand for +1 capacity of its faction (or chosen faction on a dual-faction Unit). With Units as the majority card type and no extra draw, the probability of having a Unit to process is high from opening hand onward (hypergeometric, no mulligan, 40-card deck; columns show probability of holding ≥1 Unit after opening 5 and by the start of own turn t assuming one natural draw per turn):

| Units / 40 (share) | Opening hand 5 | Start T2 (6 seen) | Start T3 (7 seen) | Start T4 (8 seen) |
| --- | ---: | ---: | ---: | ---: |
| Legacy Commerce starter 16/40 (40%) | 93.5% | 96.5% | 98.1% | 99.0% |
| **Proposed 24/40 (60%)** | **99.3%** | **99.8%** | **99.9%** | **100%** |
| 26/40 (65%) | 99.7% | 99.9% | 100% | 100% |

- The reset target is not merely "usually have fodder": it is **never missing a process** early while still having Units to deploy. 24 Units = 12–16 cheap deployable agents (MV1–2) + 8–12 mid/elite Units; processing a spare clerk/token-maker is a real choice against deploying it.
- **Commerce's processing hooks (Proposed):** `unit_processed` trigger (`C-06`) gives small attack-tempo buffs (L3, D3, `Counting House`-style Units) and **reclaim processed → hand** gives a recycle decision at the cost of the 1 capacity. No extra processing, no capacity ramp, no raw draw.
- **Why not more draw?** Extra draw would raise process reliability only marginally (99.3% opening hand already) while reintroducing deck-out and noninteractive card-advantage risk. Unit density is the safe, unit-forward way to hit consistent capacity.

### 5.3 Curve and pacing

- **Curve (Proposed standard mono-Commerce):** 1 MV: 4–8 cards; 2 MV: 8–12; 3 MV: 8–10; 4 MV: 4–8; 5+ MV: 0–4 (top-end only for elite payoffs). Most games should have a 1–2 MV Unit to deploy/process on turns 1–2 and a 3–4 MV threat/engine by turns 3–4.
- **Game length target:** Commerce average **10–13 own turns / 8–14 total turns**; no Commerce deck should have a >20-turn average or a mirror stall; zero deck-outs. This is faster than legacy (16–18 turns; Commerce Standard 16.1–16.7, Commerce mirror 24.4).
- **Why it closes:** attack-bound Debt, `Collect` scaling, `Buyout` tall units, token-wide attacks, team auras, and `Financed`/`Borrow` burst turns. No passive drain and no Shield/life gain to drag games out.
- **Damage/telemetry targets (Proposed validation):** combat damage share ≥65%; Debt-default life loss ≤25–30%; effect draws ≤6/game; total cards drawn ≤12–14; Units deployed per game ≥6; average processed per own turn ≥0.85; `Toll`/`Collect` triggers exercised every game with those cards.
- **Interaction/removal suite:** 1–2 conditional `Foreclosure` cards (Directive/Doctrine activation), 1–2 reactive Operations (e.g., Escrow Guarantee: attacked → create 1/1 Agent + attacker gains 1 Debt), combat blocks, and at most 1 marquee opponent-offer card (`C-09`) if adopted. No unconditional removal, no discard, no board sweep.
- **Deckbuilding pressure:** Tier caps make the 24-Unit skeleton exactly fill 20/12/8; choosing more Units means cutting non-Unit utility; choosing Foreclosure/surcharge (tier_2/3) competes with elite Units and other high-tier non-Units. This is intentional: unit-forward is the default, and utility is scarce.

### 5.4 Sample card concepts (illustrative, Proposed, not final pool)

| Card | Type / tier | Rough cost / stats | Rules sketch | Uses / archetype |
| --- | --- | --- | --- | --- |
| **Harbor Runner** | Unit / tier_1 | 1 MV (1C), 1/1 | **Toll 1** | Cheap obligation applier; wide/charter. |
| **Charter Clerk** | Unit / tier_1 | 2 MV (2C), 2/1 | **Haggle 1** | Filtering; clearing-house/any shell. |
| **Caravan Outrider** | Unit / tier_1 | 2 MV (2C), 1/2 | When this unit enters, create a 1/1 Agent token. | Wide board/token fodder; charter. |
| **Financier's Apprentice** | Unit / tier_1 | 2 MV (2C), 1/2 | **Financed 1** | Tempo/leverage acceleration; any shell. |
| **Consolidator** | Unit / tier_2 | 3 MV (1g+2C), 2/2 | **Buyout 2** (sacrifice another Unit → +2/+2 permanent) | Turns tokens/spare agents into a 4/4; clearing-house/wide. |
| **Pawnbroker's Factor** | Unit / tier_2 | 2 MV (2C), 1/2 | When this unit enters, you may return a Unit card from your Processing Zone to your hand. | Buy-back engine; clearing-house. |
| **Collection Bailiff** | Unit / tier_3 | 4 MV (1g+3C), 3/3 | **Toll 1. Collect 2.** | Debt enforcer/elite attacker; leverage shell. |
| **Letters of Credit** | Directive / tier_1 | 2 MV (2C) | Draw 2 cards. | One-shot draw only; no Debt/removal rider. |
| **Foreclosure** | Directive / tier_2 | 3 MV (1g+2C) | Destroy target opposing Unit whose controller has 3 or more Debt. | Debt-gated removal; leverage/control. |
| **Counting House** | Infrastructure / tier_1 | 2 MV (2C) | Whenever you attack, if the defending player has Debt, friendly Units get +1 power until end of turn. | Board-wide Debt payoff; leverage/wide. |
| **Toll Gate** | Infrastructure / tier_2 | 2–3 MV (2C/1g+2C) | The first Unit each opponent deploys each turn costs 1 more generic. | Surcharge (`C-08`, P1); optional; leverage/control. |
| **Escrow Guarantee** | Operation / tier_1 | 1–2 MV (1–2C) | When an opponent attacks you, create a 1/1 Agent token and the attacking player gains 1 Debt. | Reactive trap; wide/leverage; automatic (no choice). |

*All costs/stats above are illustrative only; printed costs must be derived by the deterministic cost model after weights and new primitives are calibrated.*

---

## 6. Leaders, Doctrines, archetypes, and coalitions

All entries are **Proposed** and are fresh proposals (none are carried over from legacy Marlow/Magnate/Open Ledger/Venture Capital); costs/stats are illustrative; each Leader/Doctrine is primary-faction Commerce and combines freely under the existing P-08/U-03 assumption (to be re-confirmed in the reset).

### 6.1 Leaders (3 concepts)

| Leader | Role / shell | Illustrative line | Abilities (rules text sketch) | New primitives used | Why it is unit-forward / anti-legacy |
| --- | --- | --- | --- | --- | --- |
| **Guildmaster Aurel Voss** | Wide trade company / tokens (with D1) | MV 4, 1 generic + 3 Commerce, 2/4 | **Charter Circle:** Other friendly Units get +1 power. **New Charters:** Once each turn, when you deploy a Unit, create a 1/1 Agent token. | None beyond Agent token def (`unit_deployed` + once/turn trigger) | Rewards deploying Units (not spells); token bodies attack and feed `Buyout`; no drain/draw. |
| **Bailiff-Collector Sera Quill** | Leverage / Debt enforcement (with D2) | MV 4, 1 generic + 3 Commerce, 3/3 | **Assessment:** Whenever this unit attacks, the defending player gains 1 Debt. **Call the Notes:** Whenever this unit attacks, if the defending player has 2 or more Debt, this unit gets +2/+0 until end of turn. | `C-01` Debt, `C-02` `this_attacks`, `C-03` condition `defender_debt_at_least_2` | Must attack to trigger both clauses; Debt paydown by opponent is real counterplay; no burn from hand. |
| **Pawnbroker Ivo Marrow** | Exchange / processing-reclaim value (with D3) | MV 3, 1 generic + 2 Commerce, 2/3 | **Layaway:** Once each turn, when you process a Unit, you may give a friendly Unit +1/+1 until end of turn. **Buy Back:** Development: Pay 1 generic: Return a Unit card from your Processing Zone to your hand (once each turn). | `C-06` `unit_processed`, `C-05` optional target, existing reclaim capacity-loss rule | Converts processing choices into board tempo; buy-back loses capacity and costs mana, so no free card advantage/ramp loop. |

### 6.2 Doctrines (3 concepts)

Each Doctrine has a **persistent strategic effect** and a **paid activated ability** with a real limitation (once per turn per baseline `P-08`).

| Doctrine | Strategy | Persistent effect | Activated ability (Development, once per turn) | New primitives used | Fit / risk controls |
| --- | --- | --- | --- | --- | --- |
| **Charter of Enterprise** | Wide board / token pressure (with L1) | Friendly Units get +1 power. | Pay 1 generic and 1 Commerce: Create a 1/1 Agent token. | None (existing continuous aura + `create_token`) | Unit-forward go-wide; paid token per turn is bounded, no card draw/capacity; check token board power in sims. |
| **Strict Foreclosure** | Debt control / midrange (with L2) | Once each turn, when an opponent gains Debt, give a friendly Unit +1/+1 until end of turn (optional target). | Pay 1 generic and 2 Commerce: Destroy target opposing Unit whose controller has 3 or more Debt. | `C-01`/`C-03`, `C-05` optional, `C-06` `debt_added`, triggered Doctrine persistent, target restriction `controller_debt_at_least_3` | No unconditional removal and no Debt added by the removal; opponent can pay Debt to turn off both payoff and Foreclosure; no draw/drain. |
| **Market Speculation** | Processing / card-quality value (with L3) | Once each turn, when you process a Unit, give a friendly Unit +1/+1 until end of turn. | Pay 1 generic: Draw a card, then discard a card. | `C-06` `unit_processed`, `C-04` `discard_choice`, existing `reclaim_processed` (via L3/cards) | Card-neutral looting (net 0 cards); costs 1 generic/turn; no setup draw; watch deck depletion in long games (draw-then-discard cycles 1 card/turn). |

**Doctrine anti-pattern check:** none has a setup draw, repeatable draw-2, drain, or capacity gain; all three push board play or card quality, not solitaire resource loops.

### 6.3 Archetype shells (4 concepts; 3 primary + 1 tempo package)

1. **Charter Companies — wide token/enterprise aggro (L1 + D1).** Flood 1–2 MV factors, clerks, and 1/1 Agents; team power aura; `Toll` and `Collect` convert attacks into Debt/default pressure. Typical list 26–28 Units (including 2–3 token-making Unit/Operation pieces, not more), 1–2 `Counting House`/team payoffs, 0–1 Foreclosure. Wins by turn 8–11 with wide attacks and Debt default; vulnerable to AoE and blockers.
2. **Bailiffs & Notes — Debt control/midrange (L2 + D2).** 24–26 Units; `Toll` appliers (Harbor Runner/Collection Bailiff), `Collect` finishers, `Counting House`, 1–2 `Foreclosure` (Directive/Doctrine), `Escrow Guarantee`/surcharge optional. Gameplay: apply Debt early, trade/block, force pay-or-bleed, `Foreclosure` key blockers, finish with `Collect`/combat. Strong vs slow/Shield decks (life loss bypasses Shield); weak to fast aggro that kills before Debt matters and to decks that pay Debt cheaply while racing.
3. **Clearing House — processing/exchange value (L3 + D3).** 24–26 Units; `Charter Clerk`/`Haggle`, `Pawnbroker's Factor`/reclaim Units, `Consolidator` (`Buyout 2`), token makers, `Warehouse`/processing payoffs. Gameplay: process fodder each turn, filter with `Haggle`/D3 loot, grow a `Buyout` threat, buy back key ETB Units at -1 capacity, attack with efficient bodies. No combo loop: each reclaim costs capacity + mana, each redeploy costs full mana; wins fair midrange.
4. **Leveraged Expansion — tempo/burst package (any Leader/Doctrine; strongest with L2/D3).** `Financed 1–2` units, `Borrow` Directive or Leader/Doctrine ability ("Development: Borrow 2…"), 4–5 MV threats/threat enhancers; borrow tempo to play a turn ahead, then pay Debt or use Debt payoffs. Typical 2–4 `Financed` cards + 1–2 Borrow effects; Debt cap 3 limits stacking; risky vs decks that punish self-Debt with Debt amplification? (opponents can't add Debt to you in baseline; your own default life loss is the cost). Intended as a splashable package inside shells 1–3, not a separate deck that ignores Units.

### 6.4 Coalitions

**Design requirement:** Commerce must offer something every faction wants and gain something from every faction without relying on them (mono-Commerce is fully functional). Commerce's offer is **generic**: Debt/leverage pressure, `Haggle` filtering, `Buyout` token/unit conversion, wide bodies; none of its keywords require a partner. Its gain is generic too: partner bodies/fodder/removal/defense/protection. **Note:** partner descriptions below are suggestions for coalition flavor/synergy only; under the reset, partner spikes define their own mechanics and prior I-45/I-47/I-60/I-61 assignments are not binding on them or on us. Ordered coalition concepts from `docs/design-brief.md` §8.5 remain the thematic foundation (E-10).

**Ordered coalition identity and dual-faction concepts (Proposed, illustrative):**

- **Commerce + Industry** (merchant house using production as inventory): Commerce adds Debt/`Collect` pressure and `Haggle` smoothing to Industrial token/capacity engines; Industry supplies cheap token/Unit fodder for `Buyout`, capacity to pay for engines, and resilient bodies. Dual concept: **Charter Foundry** (Unit/Infrastructure: "When you deploy a token, the defending player gains 1 Debt"? or "Buyout 2; when you sacrifice a token this way, create a 1/1 Agent" — keep bounded). Primary-Commerce deck runs Commerce Units + 8–12 Industry token/capacity support.
- **Industry + Commerce** (industrial combine using commercial distribution/tolls): Industry primary uses Commerce's `Toll`/`Debt` and `Haggle` to tax and find its payoffs, while Commerce Units provide early bodies and reach. Dual concept: **Toll Road Combine** / **Company Store** (Infrastructure: "Whenever you attack with three or more Units, the defending player gains 1 Debt" / or "First Unit each opponent deploys each turn costs 1 more generic").
- **Commerce + Military** (military-backed commercial enterprise): Military gives combat buffs/tempo/removal and Recruit tokens (fodder for `Buyout`); Commerce gives `Haggle` consistency, Debt tax on blockers, and `Collect` reach. Dual concept: **Mercenary Contract** (Unit/Directive: "Create two 1/1 Recruit tokens? or Recruit token with `Toll 1`"? Better: a 2/2 Unit with "Toll 1" and "When this unit enters, create a 1/1 Recruit token").
- **Military + Commerce** (commercially financed military): Military primary uses `Financed`/Borrow tempo, `Toll` war-bond triggers, `Haggle` to find formations; dual concept: **War Bond** (Directive/Operation: gain temporary resources? "Gain 2 temporary generic resources. Friendly Units get +1 power until end of turn." or Unit with `Toll 1` + attack buff).
- **Commerce + Government** (state-managed economy): Government's Shield/removal/Pin protect Commerce's board and clear blockers; Commerce's Debt pressure and `Collect`/`Foreclosure` give Government an independent clock; dual concept: **Chartered Mandate** (Directive/Infrastructure: "Gain 1 Shield for each opponent with Debt"? or "Foreclosure" with Shield? avoid value pileup; e.g., Unit with `Collect 1` and `Garrison 1`?).
- **Government + Commerce** (chartered commercial institution): Government primary grants legitimacy/Shield and uses Commerce's `Toll`/`Haggle` for tempo/consistency; Commerce adds reach through Debt default (bypasses enemy Shield). Dual concept: **Chartered Exchange** (Infrastructure: "The first Unit each opponent deploys each turn costs 1 more generic; you gain 1 Shield the first time each turn an opponent pays Debt"? bounded once/turn).
- **Commerce + Underworld** (black-market enterprise): Underworld's cheap evasive/sacrificial bodies and removal protect Debt appliers; Commerce gives `Buyout` fodder, `Haggle` consistency, Debt reach; dual concept: **Loan Shark** (Unit: "Whenever this unit attacks, defending player gains 1 Debt. Whenever an opponent defaults on Debt, create a 1/1 Agent token (once each turn).")
- **Underworld + Commerce** (commercial criminal network): Underworld primary uses `Toll`/`Debt` pressure and `Financed`/Borrow surprises alongside its cheap bodies/graveyard value; dual concept: **Protection Racket** (Operation/Directive: "When an opponent attacks you, they gain 1 Debt; create a 1/1 Agent token" / or Unit with `Toll 1` and "When this unit is destroyed, each opponent with Debt loses 1 life"? avoid death-drain; prefer Debt/token).
- **Dual-faction card notes:** dual-faction cards should be optional integration (max 8/40, not mandatory), primary identity remains dominant; each ordered pairing gets at least one signature dual concept in M4-style cycle, with shared duals supporting both orders. None of Commerce's five keywords is required to be tied to a dual card.

---

## 7. Weaknesses, counterplay, risks, and anti-patterns

### 7.1 Tradeoffs and counterplay (intended)

- **Kill the agents, stop the ledger:** Commerce's Debt appliers and `Collect` units are battlefield-bound; spot removal, combat trades, Pin, and AoE before Debt accumulates blunt the plan. `Toll` triggers require attacks; a wall of blockers stops the trigger and the damage (though blocking still fires `this_attacks` triggers — attacker triggers on declaration; blockers stop damage/`Collect` only by killing or blocking? `Collect` is attack buff, so blockers are needed to absorb).
- **Pay the Debt:** clearing Debt at Start costs primary resources (tempo) but turns off `Collect`/`Foreclosure` thresholds and prevents default life loss; decks with spare early resources or low curves can absorb 1–3 Debt while racing.
- **Race the clock:** Commerce has no Shield, no life gain, no unconditional removal; fast aggro/evasive boards can kill before Debt/default matters. Low base stats mean fair combat losses to Military/Industry curves.
- **Drain/board-sweep vulnerability:** tokens and small agents die to AoE; non-token `Buyout` targets can be removed in response to the sacrifice; sacrificing real Units is card disadvantage unless tokens are used.
- **`Haggle` is selection, not gas:** against attrition/control, Commerce runs out of cards eventually; `Market Speculation` loot does not increase hand size; `Letters of Credit` is a one-shot at sorcery speed.
- **Deckbuilding tension:** Foreclosure/surcharge compete for tier_2/3 slots with elite Units and D3/L3; `Financed` Debt can backfire into self-default life loss if the tempo gain is wasted.
- **Coalition counterplay:** opponents can attack Commerce's support (Government/Industry/Underworld) to remove the pieces that let Commerce survive; primary identity remains Commerce's own Units.

### 7.2 Risks, loops, and exploits to guard

| Risk / possible exploit | Guardrail (Proposed) |
| --- | --- |
| `Toll` + `Collect` stacking into fast Debt lock | Debt cap 3; default 2 life per unpaid point (choose pay/bleed); `Collect` power-only until EOT; max 2 Debt per single effect; reset test/tune in simulation. |
| `Buyout` + token generators / blink/re-entry loops | `Buyout` is once per entry and requires sacrificing a real Unit/token; tokens vanish; no "whenever you sacrifice" trigger without once-per-turn/non-token restriction; blink/redeploy costs full mana and cards; test Buyout + blink coalition explicitly (regression test scenario). |
| `Haggle` + graveyard triggers (`card_entered_graveyard`) / discard loops | `Haggle` amount ≤2; discard is chosen from hand, card-neutral; graveyard triggers constrained to once-per-turn/non-token conditions; no discard-to-draw chains on the same card. |
| `Financed`/`Borrow` self-Debt abuse (free mana) | Temporary generic only (no colored pips), expires End Phase, Debt cap 3, Debt persists until paid/life; `Borrow` once per turn per source; AI/bot must model self-Debt cost; no permanent capacity gain. |
| `Foreclosure`/removal value pileup | Target must already have controller Debt ≥3; no Debt or draw stapled to removal; 1–2 cards max; opponent can pay down Debt; no unconditional removal in Commerce. |
| Surcharge hard-lock / payment UI/AI desync | Cap surcharge +1, first Unit per turn only, not on tokens/processing/Operations, not stackable; cost legal-action validation and AI payment planning must include modifier; test affordability edge cases. |
| Opponent-choice offers slowing play / multiplayer timeouts | Keep out of keywords; at most 1–2 marquee cards; reuse pending-decision protocol; deterministic bot policy; explicitly timebox/auto-resolve in UX only if designer approves (`C-09`). |
| Reclaim loop with L3/D3 | Reclaim returns card at -1 capacity; redeploy pays full cost; trigger `unit_processed` only once per turn per source; no free card/ mana loop (tested with deterministic replay). |
| Non-interactive regression (old Commerce) | Validation gates: combat damage share ≥65%, effect draws ≤6/game, deck-outs 0%, no card with both Debt and draw/removal, noninteractive win share <15% in simulation reports; inspect replays before accepting any high win-rate outlier. |
| Complexity creep | 5 keywords, no new zones/counters baseline, one new status behavior (Debt rework), P1 primitives optional by card; track complexity budget in designer review. |

### 7.3 Complexity budget

- **Keywords:** 5, each 1–2 sentences, all parameterized, all generic. No nested/modal keywords.
- **New primitives:** 6 P0 + 3 P1 (+ optional P2). The P0 set is mostly engine-generic infrastructure (Debt decision, source triggers, conditions, chosen discard, optional link, economic events) that benefits every faction; only `C-01` changes a shared status behavior materially.
- **No baseline new zones, no new counters, no attachments, no stack/instant speed, no per-card scripts.** Opponent offers (`C-09`) and cross-player processed ops (`C-10`) are stretch/at-most-one-card mechanics.
- **Readability:** keyword rules text is one line; new mechanics (`Debt`, `Agent token`) are already public/on-board statuses.

### 7.4 Validation plan (what would prove the reset works)

- **Deterministic headless tests (when implemented):** Debt Start-Phase pay/bleed choice (paid vs default, cap, self-Debt, Shield bypass, elimination ordering, bot policy); `Toll`/`Collect` source-scoped triggers + trigger ordering (Toll before Collect) and condition-at-resolution; `Buyout` optional sacrifice with token/non-token; `Haggle` draw-then-chosen-discard + empty-deck; `Financed` temporary generic-only expiry + Debt cap; `Foreclosure` target restriction (debt <3 illegal / debt ≥3 legal); `unit_processed` event and reclaim capacity loss; surcharge cost/legality edges; offer pending decision (if adopted); regression scenarios for all guardrails above.
- **Simulation/telemetry:** per-game combat vs non-combat damage split, effect draws, total draws, deck-out count, processed/turn, Debt added/paid/defaulted/life lost, temp resources gained/spent/expired, surcharges, trigger counts per keyword, board power at turn 5, game length distribution, matchup matrix (especially vs defensive/Shield-style and token-swarm-style partner lists, as defined by parallel partner spikes), noninteractive win share; run at n≥200 seeded 1v1 and team/FFA once bot supports new primitives. Target 45–55% faction win band (Proposed P-12), 30–70 matchup floor/ceiling, 40–60 first player, 8–14 turns, ≤5% deck-out, 0% noninteractive dominance flags on Commerce presets (vs legacy 87.5% / 56%).
- **Cost-model updates:** weights for `add_debt`, temporary resources, `unit_processed` triggers, `discard_choice`, optional linked effects, keywords, and Doctrine persistent triggers before content tuning; document weights as Provisional.

---

## 8. Open questions and decisions needed (Proposed vs Unresolved)

| ID | Classification | Question | Why it matters | Recommendation / temporary assumption | Needed by |
| --- | --- | --- | --- | --- | --- |
| **OQ-01** | **Unresolved (core/designer)** | Adopt the Debt rework: persistent Debt, cap 3, Start-Phase choice pay 1 primary per point or lose 2 life per unpaid point, Debt persists until paid; self-Debt allowed? Or keep legacy one-turn auto-pay/forgive? | `Toll`/`Collect`/`Foreclosure`, pacing, and Debt's entire identity depend on it; legacy Debt measured ~100% paid and 2–6% tax, and clears before Commerce's next attack so cross-turn leverage fails. | Adopt persistent pay-or-bleed Debt (Proposed values: cap 3, pay 1 primary / lose 2 life; tune 1–2 life and cap 3–4 in playtest); allow self-Debt for `Financed`/Borrow; pending decision with deterministic default for bots. Fallback if rejected: one-turn Debt + same-combat `Toll`→`Collect` ordering only, and/or unit-level Lien (`C-11`). | Before content lock / M2 rules revision |
| **OQ-02** | **Proposed/Unresolved (core)** | Exact temporary-resource (Credit) semantics: generic-only, expiry at End Phase, cap on Debt, whether `Financed` can be chosen when Debt would exceed cap (decline vs clamp), whether Borrow is a card/Leader/Doctrine effect only or a universal action. | New primitive `C-07`; affects payment planning, AI, UI, pacing, and Debt cap. | Card/ability-only effects; generic-only; expire End Phase; `Financed` only legal if room for all N Debt (else decline); Borrow once per turn per source. | With C-07 implementation |
| **OQ-03** | **Proposed** | Adopt the shared cost-modifier/surcharge layer (`C-08`) with cap +1 on first Unit per opponent turn, or cut surcharge cards for complexity? | Adds engine/AI/UI work; token tax fantasy can be dropped if too costly. | Implement capped first-Unit surcharge as P1; if deferred, omit `Toll Gate`-type cards without changing the rest of Commerce. | Design review / engine planning |
| **OQ-04** | **Proposed (shared library)** | Approve the five keywords as **generic shared-library combinations** (`Toll`, `Collect`, `Buyout`, `Haggle`, `Financed`) and allow any faction to reference them; confirm names/amounts and initial cost weights. | Designer requires keywords not be faction-exclusive; parallel faction spikes may propose other names/mechanics; avoid collisions and ensure compiler/schema support. | Accept all five as generic; reserve no faction ownership; finalize names at content lock; starting amount ranges/weights in §4; add `allowed_card_types`. | Before card content lock |
| **OQ-05** | **Proposed (shared library)** | Approve P0 primitives (`C-01`..`C-06`) and P1 (`C-07`..`C-09`); choose whether `C-09` opponent offer is included in Gen-1 reset at all. | They cross faction boundaries (engine/schema/AI/UI) and affect other factions' designs; budget/complexity must be designer-visible. | Adopt C-01..C-06 required; C-07/C-08 P1; C-09 at most 1 marquee card, default defer if pacing/complexity tight. | Core reset integration |
| **OQ-06** | **Unresolved (designer)** | Should the "Units are the most numerous card type" constraint be enforced as a deck-legality rule, a format/starter rule, or only a content/pool-shape guideline? | Affects `DeckValidation`, deck-space tooling, and all factions; Commerce targets 60–70% Units. | Content-shape + starter composition rule (3 Unit designs ×8 + 2 non-Unit ×8); do **not** add a hard legality rule unless designer requests; monitor deck-space audits. | Deck-validation design / M4 |
| **OQ-07** | **Unresolved (designer)** | Is Debt-gated `Foreclosure` + combat enough interaction for Commerce, or should Commerce get the opponent-offer removal (`destroy unless pay 2`, `C-09`) or another interaction tool? | Affects matchup vs tall boards and removal availability; too much unconditional interaction erodes faction weaknesses. | Start with 1–2 Debt-gated Foreclosure effects; test; add one offer card only if Commerce win rates vs tall boards fall outside bands and designer wants negotiation play. | Playtest / M4 |
| **OQ-08** | **Proposed/Unresolved (designer)** | Should Commerce get any cross-player processed-zone interaction (`C-10` Audit/Foreclosure/Acquisition), and if cards are stolen to hand, what is the rule for playing off-faction cards/colored pips? | Risk of attacking the core processing/capacity mechanic (all decks rely on it); stolen-card playability needs a rule. | Defer (`P2`); if used, limit to "move an opponent's processed card to its owner's Graveyard; create a 1/1 Agent" without hand-steal, or add explicit off-faction play rule later. | Post-reset / expansion |
| **OQ-09** | **Proposed/Unresolved (designer)** | Pacing targets for Commerce: is 10–13 own turns (8–14 total) and ≥65% combat damage the right band; should any card heal/life gain or Shield be allowed as splash? | Reset asks pacing up "a little"; targets drive tuning and validation gates. | Use 8–14 overall target band, Commerce average 10–13; no Commerce life gain/Shield baseline; revisit from sims. | Playtest / M5 |
| **OQ-10** | **Proposed/Unresolved (designer)** | Token naming/sharing: should `Agent` (1/1 vanilla) be Commerce-specific or a neutral shared token; do other factions reuse it? | Shared tokens simplify keywords/card costs; faction identity of tokens matters for flavor and board readability. | Commerce-specific `com_agent_token` 1/1 Agent first; generalize only if multiple factions need neutral 1/1 tokens. | Content lock |
| **OQ-11** | **Proposed/Unresolved (core)** | Debt collection UX/bot policy in multiplayer/FFA: per-point choice prompt timing, default auto-pay policy for bots, timeout behavior, elimination cleanup (clear Debt on elimination). | Needed for deterministic replay, AI, and multiplayer interaction; prompt frequency affects pacing. | Start-Phase one decision (choose total to pay); deterministic bot heuristic (pay while life ≤ threshold / unless saving for lethal or key play); clear on elimination; no carry between eliminated players. | Engine/AI design |
| **OQ-12** | **Proposed (designer)** | Leader/Doctrine pairing freedoms for the reset: confirm Leader+Doctrine remain freely combinable (`U-03`) and no Leader/Doctrine is tied to a specific keyword exclusively. | Our 3×3 combos assume free pairing; shells are gradients. | Assume free pairing within primary faction as established baseline; tune outliers rather than locking pairs. | M4 start |
| **OQ-13** | **Proposed (tooling/implementation)** | Cost-model weights, AI scoring, telemetry, and bot support for new primitives (`C-01`..`C-09`) and keywords before any numeric tuning; which new mechanics are P0 for the reset's first engine cut? | Legacy spikes repeatedly showed unscored mechanics/bots distort all conclusions; tuning numbers before support would repeat that. | Implement/score/telemeter P0 first; provisional keyword weights in §4; run 200+ game seeded audits per validation plan before locking numbers. | Before numeric tuning / M5 |
| **OQ-14** | **Proposed** | Should Commerce have any Obstacle/Operation removal interaction or Operation-hate cards? (Legacy pool had zero ways to interact with set Operations.) | Operations are central traps; no counterplay caused polarizing starters in legacy spikes. | Not Commerce-specific; recommend core reset add generic Operation interaction/tech; Commerce's `Foreclosure` can stay Unit-targeted. | Core reset / M4 |

---

## 9. Quick reference: what this spike asks for

**Approved/unchanged context:** five factions, dark-industrial institutional fantasy, primary-only Leader/Doctrine, mono/ordered two-faction coalitions, tiers/40-card decks, deterministic closed-vocabulary engine, Operations as automatic traps, no canonical capital owner, unit-forward + faster pacing.

**Commerce in one page (all Proposed):**

- **Identity:** chartered commercial houses converting relationships into obligations and leverage through commercial Units; wins by Unit attacks + Debt/Collect/Foreclosure payoffs + Delayed `Buyout`/token growth; no draw/drain engine, no unconditional removal, no ramp/Shield/recursion.
- **Core mechanics:** Unit/processing-forward play; reworked persistent Debt (pay 1 primary per point or lose 2 life; cap 3; persists); `Toll` (attack → Debt), `Collect` (attack indebted → +N/+0), `Buyout` (optional sacrifice → permanent stats), `Haggle` (draw N/discard N), `Financed` (optional temporary generic → self-Debt); bounded tokens (1/1 Agent), reclaim processed (-1 capacity), Debt-gated Foreclosure, optional capped surcharge; slice support for `Borrow`/temporary resources.
- **Deck shape:** 24–28 Units/40 (60–70%); starter 24 Units (3×8) + 16 non-Units (2×8); 24 Units gives 99.3% opening-hand unit availability and 99.8% by turn 2.
- **Leaders:** Guildmaster Aurel Voss (wide), Bailiff-Collector Sera Quill (Debt), Pawnbroker Ivo Marrow (processing/reclaim).
- **Doctrines:** Charter of Enterprise (wide/tokens), Strict Foreclosure (Debt control + gated removal), Market Speculation (processing + card-neutral loot).
- **P0 new primitives:** `C-01` Debt rework + Start-Phase choice; `C-02` source-scoped combat triggers; `C-03` parameterized conditions/target restrictions; `C-04` chosen discard from hand; `C-05` optional/linked effects; `C-06` `unit_processed` + Debt events. **P1:** `C-07` temporary resources/Credit; `C-08` surcharge cost-modifier layer; `C-09` opponent offer (marquee only). **P2:** `C-10` cross-player processed ops, `C-11` counters/Lien, `C-12` top-deck peek. **P3:** `C-13` shared market/escrow zone; `C-14` resource transfer.
- **Top unresolved designer decisions:** OQ-01 (Debt rework persistence/choice), OQ-06 (unit-majority rule vs guideline), OQ-07 (Foreclosure/offer interaction level), OQ-08 (processed-zone attacks), OQ-09 (pacing targets), plus shared-library approval of keywords/primitives (OQ-04/OQ-05).

---

## 10. References read for this spike

- `AGENTS.md`, `docs/design-brief.md`, `GAME_DESIGN.md`, `GAME_RULES.md` (v0.1; §3 processing, §5–6 timing/combat, §7–9 Leaders/Doctrines/Operations, §10.5–10.6 effects/statuses), `DECISIONS.md` (E-01..E-27, P-01..P-16, I-43..I-63 design/mechanics/telemetry history).
- `docs/CARD_SYSTEM.md` (legacy Gen-1 tiered alpha, 15 keywords, Commerce leaders/doctrines/directives, cost model notes).
- `docs/balance-spikes/certification-baseline.md`, `docs/balance-spikes/economy-and-ramp.md`, `docs/balance-spikes/bot-and-mechanics.md`, `docs/balance-spikes/starters-and-deckbuilding.md`, `docs/balance-spikes/balance-check-current.md`, `docs/BALANCE_FRAMEWORK.md` (Commerce dominance, draw/deck-out, Debt value, bot scoring, pacing and noninteractive findings).
- Legacy content reference only: `data/generations/gen-01/cards/cards.json` (Commerce cards 01–11), `keywords.json`, `leaders.json`, `doctrines.json`, `tokens.json`, `tiers.json`, `data/schemas/common.schema.json` (existing closed vocabulary and trigger events), `src/core/effect_executor.gd` (existing op handling).
