# Underworld — Gen-1 Design Reset Spike

**Status:** Design spike report — **Proposed, not Established.** Written for the Gen-1 card-set reset (repository base `84c1c0a`). This report creates one new file only; it does not modify rules, schemas, content, engine code, tests, or existing docs. No simulation was run for this spike.

**Reset scope (designer clarifications applied):**
- This is a **reset**, not a preservation pass. The legacy 56-card Gen-1 set, its 15 keywords, Leaders, Doctrines, tuning numbers, and prior faction decisions (I-45, I-47, I-60, I-61, and the Exploit/Hit/Poison/self-damage/graveyard-recovery Underworld package) are **historical reference only**. They are explicitly discarded where this report says so.
- This spike is **not limited to the current engine or its preliminary primitive menu**. New mechanics, player counters, costs, triggers, replacement hooks, actions, and keywords are proposed where they make Underworld more distinctive and playable. Each is listed with priority and rationale in §2.5.
- Designer constraints for the reset: **more unit-forward**, **pacing up a little**, **Units are the most numerous card type in every deck**, and **keywords are generic, parameterized combinations of core mechanics that any faction could reference** (never faction-exclusive).
- Preserved high-level framework: five factions in the dark-industrial Gen-1 setting; Leader + Doctrine primary-faction only; mono-faction or ordered two-faction coalitions (max two factions); primary identity dominant; no canonical owner of the capital; deterministic, data-driven, closed-vocabulary composable mechanics; Operations as pre-invested automatic traps; Directives as one-shots; tiers/format deckbuilding.
- Parallel reset work in this directory (`core-mechanics-spike.md`, `card-library-spike.md`, `faction-government.md`, `faction-military.md`) was read for alignment only. Those files may still change; this report notes where Underworld can share their generic primitives rather than duplicating them.

## 0. Classification, inputs, and executive summary

### 0.1 Classification key

| Label | Meaning in this report |
| --- | --- |
| **Established** | Fixed by the original handoff, accepted rules (P-01..P-10, P-14, P-16), or explicit reset constraints above. |
| **Proposed** | This spike's concrete recommendation: new mechanics, keywords, Leaders, Doctrines, card concepts, numbers, and targets. Awaiting designer approval and playtest/simulation evidence. |
| **Unresolved** | A meaningful decision that needs designer input (local IDs `UW-U*`; not yet `DECISIONS.md` IDs). |
| **Historical reference** | Measured behaviour or cards from the legacy 56-card set and its balance spikes. Used as a lesson, not as design authority. Bot-policy-relative and pre-reset. |

**Terminology note:** Where this report says **Ward**, it means the temporary damage-prevention primitive proposed in the parallel Government reset spike (`faction-government.md`), not an established rule. "Shield/Ward" means existing Shield and/or that proposed Ward. "Citizen token" means the neutral 1/1 token concept proposed by the Government spike; "Informant" is this spike's name for an equivalent neutral 1/1 token (see UW-U5).

### 0.2 Executive summary

Underworld's reset identity is **the syndicate of favors, pressure, and quiet collection**: an unofficial institution whose **Units turn attacks into Leverage, convert Leverage into tempo and bodies, and keep coming back through fallback networks**. It is still a crime-and-shadow-power faction, but it is **no longer the self-damage, glass-cannon, pay-life-to-draw, sacrifice/graveyard faction**.

Five structural moves define this spike:

1. **Leverage is the spine (new shared player counter, not a new resource pool).** A public per-player counter, starting at 0, capped at 6. Underworld Units gain it by attacking (**Extort**), holding a network (**Racket**), or using crimes; it is spent on pinning blockers, removing threats, making Informants, filtering draws, reaching past blockers, and saving units.
2. **Attacks are never wasted, and removal is softened by networks.** **Extort** pays even when an attacker is blocked or dies; **Fallback** turns a destroyed Unit into 1/1 Informant tokens; **Slip** lets a key Unit spend Leverage to survive one destruction per turn. Units are mid-size skirmishers first, not 1-toughness glass cannons.
3. **Card advantage is selection and reuse, not self-destructive draw.** **Case** looks at the top N cards, takes one, and bottoms the rest; **Fence**-style Units recover a Unit from the Graveyard; **Night Market** turns processing into Leverage. There is no repeatable "lose life: draw 2" engine and no raw-draw deck-out spiral.
4. **Two honest clocks close games.** Combat with Extort/Informant pressure is primary; Leverage-funded **true life loss** (`lose_life`, bypassing Shield/Ward) and a fixed-cost finisher are secondary reach. Underworld does not win by decking the opponent or by stalling with prevention.
5. **Units are the deck.** Target **24/40 Units (60%)** in Standard and mono starters (three of five `tier_1` cards are Units in an 8x5 solo starter), with 22–26 Units as the normal range. Tokens are extra bodies on top; they are not cards and are never processed.

The proposed keyword library is **Extort N, Fallback N, Case N, Slip N, Racket N** — all generic combinations of shared mechanics, with no faction owner. The proposed Leaders are **The Syndic** (token swarm), **The Collector** (attack pressure plus Leverage removal), and **The Whisper** (tempo, card quality, hold-versus-spend tension). The proposed Doctrines are **Protection Racket** (attack/Informant engine), **Night Market** (processing/recovery engine), and **The Underwire** (defensive Leverage plus Pin tempo).

Key new-primitive requests, in priority order: **Leverage player counter + rule hook + counter-as-cost**; **per-unit attack trigger attribution** (shared with Government's request); **optional paid triggers**; **self-destruction trigger collection**; **private top-deck selection ("dig")** (shared with Military's top-deck look request); **minimal `would be destroyed` replacement** (for Slip); **targeted `lose_life`** (shared with Government); and a **neutral 1/1 Informant token** (unify with Government's neutral Citizen token if only one neutral body is wanted).

### 0.3 Deliberately discarded from legacy Underworld

| Legacy Underworld element (historical reference only) | Disposition in this spike | Why |
| --- | --- | --- |
| **Exploit** (pay life: draw cards, each opponent loses 1) and Black Market/Spymaster draw engines | **Discarded as a faction pillar.** No self-life-for-cards engine in the starter, core, or keyword library. | Legacy tier_1 Underworld drew ~22.7 cards/game, lost ~15.7 life to itself per game, ended games with ~5.5 cards in deck, and won ~28% with default Leader/Doctrine. Self-damage did not buy wins; it bought deck-out and fragility. |
| **Hit** and **Poison** (attack triggers that only deal damage / drain life) | **Discarded as keywords.** Attack payoffs are now Leverage, tokens, protection, and pinning. | Pure numeric damage/drain variants are not wanted as keywords; they do not fix the board's fragility or give strategic decisions. |
| **The Crime Lord** (Hit + Poison + pay-life removal), **The Spymaster** (draw/drain on deploy + Exploit) | Replaced by **The Syndic / The Collector / The Whisper**. | Legacy reliance on fragile bodies and self-damage; reset Leaders must be strategy engines, not stat-plus-drain packages. |
| **Street Tax / Assassin's Guild auto-recover**, **Bone Broker sacrifice value**, **Shakedown random discard**, **Extortion drain/draw** | **Not core.** Recover, sacrifice, exile, and graveyard triggers survive only as optional 2–3 card support/tech (e.g., one Fence Unit), never as the identity or starter engine. | Designer warning: Underworld must not be merely sacrifice, graveyard recursion, or disruption. Those systems created grind and deck-out without giving a reliable board or clock. |
| 16/40 Unit shells (40% Units; five `tier_1` cards = 2 Units + 1 Infrastructure + 2 Operations) | Replaced by **24/40 Unit shells (60%)**; `tier_1` solo starter = **3 Units + 1 Operation + 1 Infrastructure**. | Unit density is the structural fix for consistent processing, board presence, and the unit-forward mandate. |
| 1-toughness glass cannons (Cutpurse 2/1, Assassin 4/2) as the default body profile | Replaced by skirmisher bodies at 2–4 toughness (plus 1-toughness tokens only). | Legacy fragility meant any ping/AoE erased the board; Underworld now trades bodies and replaces them via Fallback/Slip. |
| Prior faction keywords/Leaders/Doctrines/tuning choices from I-45/I-47/I-60/I-61 (Exploit/Hit/Poison, Black Market, Assassin's Guild) | **Not preserved.** New keyword names and mechanics below. | This is a reset; legacy numbers are not a design constraint. |

### 0.4 Historical problems this reset solves structurally

| Legacy problem (historical, bot-relative evidence) | Root cause | Structural answer in this spike |
| --- | --- | --- |
| **Fragile board:** cheap low-toughness Units and no replacement; ping/AoE blanked Underworld. | Units were stat-negative or glass cannons; identity was drained into Operations/Infrastructure; no death value. | 24/40 Units; skirmisher bodies; **Fallback** leaves Informant tokens; **Slip** spends Leverage to survive; **Fence** recovers Units. Removal is a trade, not a wipe. |
| **Self-damage and deck-out:** `lose life: draw` engines accelerated both life loss and deck exhaustion. | Life-for-cards was the card-advantage engine; 22+ draws/game; no cap. | **Leverage** replaces life as the fuel for cards/tempo. Card advantage is **Case** (top-N selection, one card taken, rest bottomed — not extra drawing) and **Graveyard recovery** (no deck depletion). No repeatable draw-2 engine. |
| **Weak Standard/starter play:** historically Underworld was bottom of starter/Standard samples (default starter 28.1% cross; Crime Lord swap ~51.6% mainly by removing the draw/self-loss package; Standard preset audit 12.5% pre-I-61). | The faction spent cards/mana on effects that did not affect the board, and its Units died to anything. | Proactive curve with 2–3 cost bodies; Leverage-gated removal that actually answers blockers/Infrastructure; **reach** via `lose_life`; ETB value; resilient tokens. Not an all-in glass aggro deck. |
| **No answer to key assets / Shield stalls:** legacy kit had almost no main-deck Infrastructure removal and its drains were Shield-absorbable. | Removal was scarce, conditional, or non-existent; all "loss of life" was implemented as damage. | **Inside Man**-style optional paid sabotage answers Infrastructure; **The Collector / The Big Score** use true `lose_life` (bypasses Shield/Ward); **Leverage** gives repeatable but capped removal. |
| **Identity drift toward sacrifice/graveyard/disruption:** Bone Broker, Street Tax, Shakedown, Extortion. | The faction's most distinctive cards were attrition engines, not a proactive plan. | Core loop is **attack → Leverage → convert → attack**. Sacrifice/recover/reclaim/exile exist only as optional support; no sacrifice keyword, no "when sacrificed" ladder, no starter recursion engine. |

---

## 1. Fantasy and identity

### 1.1 Who the Underworld is

Underworld is **the unofficial institution of the capital**. It is not a chaotic mob and it is not the absence of order; it is a **parallel order** built on arrangements. The formal city runs on charters, permits, tariffs, and writs. The Underworld runs on **who owes whom, who knows what, who can move a crate past a checkpoint, and who can make a problem disappear**. It mirrors the other four factions without wearing their uniforms:

- Industry's production without permits (unlicensed foundries, night shifts, ghost freight).
- Military force without uniforms (crews, enforcers, strike teams, dock toughs).
- Commerce contracts without courts (favors, protection, contraband, off-ledger loans).
- Government authority without legitimacy (fixers, bagmen, informants, corrupted clerks).

Its goal is not to sit on the formal throne. It wants to **make the city's official institutions and rival organizations pay tribute, owe favors, and look the other way** — to be the power behind the charter. In game terms that is **Leverage**: accumulated pressure, secrets, favors, and fear that can be cashed in at the right moment. The capital remains contested; no faction, including Underworld, owns it canonically.

**Tone:** street-level noir with institutional scale — wry, tense, watchful, never gratuitous. Threats are as likely to be a ledger, a lifted mask, a quiet knock, or a crate that was never on the manifest as a drawn blade. Names and art can carry dark-industrial atmosphere: soot-stained back rooms, wet dock lanterns, foundry shadows, pawn tickets, cipher marks, black wax, tally-sticks, a hollow coin, telegraph wire.

### 1.2 Goals, motifs, roles, and species flavor

- **Institutional goals:** control the capital's *unofficial flows* — contraband, unlicensed labor, off-ledger arcane components, information, protection, and quiet access. Convert fear and favors into permanent influence; make rivals depend on the network; never be the one left holding the official blame.
- **Motifs:** the **long ledger** / favors ledger; the **hollow coin** (payment that is also a threat); **cipher marks and knotted wire** (the network); **masks and hoods**; **black wax seals**; **tally marks** for Leverage; dock manifests; soot and amber gaslight. Visual text can show sealed envelopes going into the ledger and coming out as a pistol, a token, or a pin.
- **Roles (card concepts):** **Fixer** (connector, dealer in leverage), **Collector** (extortion and debt collection), **Bagman** (carries payment, information, and blame), **Lookout/Spotter**, **Informant**, **Fence**, **Smuggler**, **Enforcer**, **Forger**, **Cleaner**, **Whisper-broker**. These are organizational roles, not classes; any species can fill any of them.
- **Species flavor (secondary, never required):** a goblin tunnel-runner who knows which cellar wall is false; a dwarf forger whose stamps are good enough to fool a customs house; a human or elf fixer in a borrowed uniform; a construct ledger-minder that never forgets a debt; an urchin courier of any species. **No species synergies in the core** and no species requirements; species is flavor and occasional card identity, matching the handoff.
- **Who is not Underworld:** ordinary merchants, honest soldiers, dutiful clerks, or inventors belong to other factions. Underworld is the organization that makes the system bend off the books. It is not an ethnic or species faction, and it is not a real-world political allegory.

### 1.3 Strengths and weaknesses (Proposed)

| Strengths | Weaknesses |
| --- | --- |
| **Attacks always buy something.** Extort/Leverage means a blocked or dying attacker still advanced the plan; chump blockers do not nullify the turn. | **No ramp, no Shield/Ward, no life gain.** Underworld cannot out-last a stabilized Industry/Military/Government engine if Leverage runs dry; its defense is tempo and trades. |
| **Resilient, replaceable board.** Fallback tokens, Slip, recover, and high Unit density make removal a trade rather than a blowout. | **Leverage dependency and cap.** Many payoffs are mediocre without attacks or a Leverage engine; the cap (6) prevents banking a huge alpha turn. |
| **Targeted tempo.** Leverage funds removal/sabotage and pinning; Case finds the right tool; Underworld can break board stalls. | **Bodies are skirmishers, not walls.** Most Units have 2–3 toughness; mass damage (Barrage-style effects) and giant blockers can punish token swarms. |
| **Reach that ignores walls.** True life loss and Leverage finishers close through blocked boards and Shield/Ward; no pure stall. | **Conditional, priced interaction.** Removal costs Leverage or cards; no universal hard answer. Underworld must choose whether to spend Leverage on defense, cards, or reach. |
| **High Unit density = smooth processing.** Spare Units are good deployment, good trade bodies, and good processing fuel; no dead non-Unit hands. | **Card advantage is quality, not quantity.** Without raw draw engines, Underworld can run out of gas if Case and recovery do not find action; sequencing matters. |
| **Flexible identities:** token swarm, midrange Leverage control, or attack tempo, all from one shared mechanic. | **No native resilience to being ignored/denied:** if opponents remove Extort Units and refuse profitable attacks, Underworld needs its non-attack Leverage sources (Night Market, Dead Drop, Racket) to keep functioning. |

### 1.4 Coalition offer and gain (Proposed)

| Ordered pairing | Organizational concept | Underworld offers | Underworld gains | Mechanical hook |
| --- | --- | --- | --- | --- |
| **Industry -> Underworld** | Shadow industry | Cheap protectors, Extort attackers, sabotage/removal for rival Infrastructure, Case filtering to find key pieces. | Larger bodies, Infrastructure, scaling production; a reason for slow Industry assets to survive. | Underworld Units pressure early while Industry ramps; Underworld attacks/Slip protect Industry's investments. |
| **Underworld -> Industry** | Criminal-industrial syndicate | Tempo, Informant bodies, Leverage removal, and sabotage to defend the fledgling syndicate. | Top-end constructs, big bodies, production capacity; secondary Industry Units can be processed for Industry capacity. | Underworld attacks for Leverage; Industry's elite Units convert temporary pressure into permanent board. |
| **Military -> Underworld** | Irregular military network | Informant screens, cheap bodies, pin/sabotage, and Leverage reach to finish. | Formation-style attacks, disciplined blockers, and attack triggers that make Extort attacks lethal. | Military buffs make every Extort attacker matter; Underworld removes the blocker that would stop the formation. |
| **Underworld -> Military** | Paramilitary syndicate | Extort/Leverage tempo, pin access, tokens, and reach. | Durable troops, counter-punch Operations, and Military attack power; secondary Military Units process for Military capacity. | Attack-first Underworld shell splashes Military heavy hitters and formation payoffs. |
| **Commerce -> Underworld** | Black-market enterprise | Extort attackers, Informant tokens, Leverage removal, true life-loss pressure. | Debt, value generation, and economic support; Underworld benefits from resource-denial partners. | Debt squeezes the opponent's next turn while Leverage squeezes their board; avoid stacking raw-draw engines. |
| **Underworld -> Commerce** | Commercial criminal network | Fast board, removal, and blackmail reach; protection for Commerce's investments. | Value engines, Debt, and card quality; secondary Commerce cards supply late-game leverage. | Underworld's attack clock forces blocks while Commerce's value cards convert Leverage into long-game advantage. |
| **Government -> Underworld** | Covert state network | Deniable operators, off-books pressure, and a second axis of life-loss pressure. | Ward/defense, taxation, structure, and removal; the state protects the network's engines. | Government's Ward keeps Underworld Units alive; Underworld's `lose_life` punishes opponents who over-invest in prevention. |
| **Underworld -> Government** | Captured or corrupted institutions | Tempo, tokens, and blackmail pressure from turn one. | Shield/Ward, law/removal, and infrastructure; secondary Government cards supply defense and a late clock. | Underworld primary forces early trades; Government's tools keep the syndicate from folding to a sweep. |

**Coalition design rule:** Underworld must be worth splashing even when it is the secondary faction (it offers attack-payoff, removal, and card quality), and it must gain a real structural tool from every primary faction. Dual-faction cards are optional integration, not a requirement.

---

## 2. Desired core mechanics

### 2.1 Capability brief (what Underworld must be able to do)

Capability-first, the faction needs:

1. **C1 — Convert board presence into sustained advantage.** Every attack turn must advance the plan, even when blocked.
2. **C2 — Survive interaction without stat superiority or opponent mistakes.** Removal must not erase the faction's investment in one card; bodies must be replaceable or protectable.
3. **C3 — Generate card quality and recover resources without self-damage or deck-out.** No life-for-cards engine; no repeatable draw-2 loop.
4. **C4 — Answer blockers and key non-Unit assets.** Pin, sabotage, and Leverage-gated removal; a way to break a stabilized board and hit Infrastructure.
5. **C5 — Close games reliably.** Combat plus non-combat true life-loss reach; no pure control/stall win condition.
6. **C6 — Stay Unit-forward in both deckbuilding and play.** At least 22–26 Units in a 40-card deck; all engine pieces are Units or serve Units.
7. **C7 — Function from behind.** Non-attack Leverage sources (processing, start-of-turn, being attacked) and ETB effects that do not require an existing board.
8. **C8 — Keep the interface deterministic and readable.** One public player counter, one neutral token, bounded triggers, no hidden-hand guessing, no extra zones.

### 2.2 The spine: Leverage (new shared player counter)

**Proposed rules definition (library mechanic on the generic player-counter framework):**

- **Leverage** is a public **player counter** (like Shield/Debt), **not** a resource pool. Each player starts at 0 Leverage.
- **Maximum 6 Leverage.** Gains above 6 are ignored (wasted). Leverage persists across turns; it does not refresh, decay, or convert into resources.
- **Gain N Leverage** adds N (up to the cap). **Spend N Leverage** is a cost or optional cost; it is legal only if the player has at least N and reduces the total by N. Resources cannot pay Leverage costs, and Leverage cannot pay resource or generic costs.
- Leverage is **not** damage, Shield, Ward, Debt, or life; Shield/Ward do not absorb it, and nothing prevents gaining it except the cap.
- **Visibility:** all players see all Leverage totals; it is part of `PlayerView`, UI, log, and telemetry. A player at 5–6 Leverage is visibly dangerous and can be played around.

**Why Leverage is the right spine:**

- **It externalizes the fantasy.** Leverage is not mana (which refreshes and is spent on anything); it is **stored social pressure** — favors, fear, secrets, IOUs. You build it by applying pressure (attacking), holding a network (Racket), or working the market (processing/Night Market), and you cash it in for specific outcomes. That is the Underworld's identity in one visible track.
- **It makes attacks matter without making them exponential.** Extort on attack declaration pays even if the attacker is blocked, so the opponent cannot blank the turn with chump blocks. The cap and specific costs prevent hoarding into one game-ending burst.
- **It supplies both offense and defense.** Leverage pays for pinning blockers, removing threats, saving a Unit via Slip, making Informants, filtering draws, and reach. Every turn has a real spend-or-save decision.
- **It is generic and reusable.** Any faction can print "gain Leverage" or "spend Leverage" cards; Underworld is the first flagship user, not the owner. It is not a colored resource and adds no new cost color.
- **It does not reproduce the legacy failure modes.** No life payment, no automatic extra card draw, no ramp; only a bounded public counter with explicit sinks.

**Sources (deliberately spread so Underworld is not helpless when behind):**

| Source type | Examples (Proposed) | Why |
| --- | --- | --- |
| Attack declaration (`unit_attacks`, per unit) | **Extort N** keyword; specific cards. | Core unit-forward engine; rewards attacking. |
| Processing | **Night Market** Doctrine ("once each turn, when you process a Unit, gain 1 Leverage"). | Guarantees a trickle even when attacks are unprofitable; ties to processing. |
| Start of turn | **Dead Drop** (Infrastructure), **Racket N** (conditional token engine, not direct gain). | Steady engine that forces opponents to interact with it. |
| Being attacked | **The Underwire** Doctrine ("once each turn, when you are attacked, gain 1 Leverage"). | Defensive decks are not passive; being attacked fuels next turn's response. |
| One-shot effects/ETBs | **Dirty Laundry** Directive; specific Unit ETBs. | Burst setup without adding repeatable draw. |

**Sinks (what Leverage buys):**

| Sink | Examples (Proposed) | Typical cost |
| --- | --- | --- |
| Pin a blocker | **The Underwire** activation; bespoke Unit text such as a Shakedown Artist. | 2 Leverage or 1 Underworld pip |
| Remove a threat | **The Collector** ("spend 3 Leverage: deal 3 damage to target opposing unit"); **Inside Man** ("spend 2 Leverage: destroy target opposing Infrastructure"). | 2–4 Leverage once per turn / on a Unit ETB |
| Make bodies | **The Syndic** activation; **Protection Racket** activation. | 2 Leverage → 1/1 Informant token |
| Save a Unit | **Slip N** keyword. | 1–2 Leverage per prevention, once per turn per Unit |
| Card quality | **The Whisper** activation (look at top 3, take 1, bottom rest). | 2 Leverage, once per turn |
| Reach / finish | **The Big Score** ("spend 4 Leverage: each opponent loses 4 life; create two 1/1 Informant tokens"). | 4 Leverage + card + mana, once |
| Recover a Unit | **Night Market** activation (return topmost Unit from your Graveyard to hand). | 2 Leverage, once per turn |

**What Leverage is not:** not a second mana pool for generic costs; not a deck-out clock; not hidden information (public); not a random/coin-flip resource; not an unrestrained "spend all Leverage, deal that much damage" variable burn effect (fixed costs only, to keep pacing predictable and avoid holding-six alpha lethals).

### 2.3 Supporting mechanics

**A. Informant tokens (neutral 1/1 token Unit).** Fallback, Racket, The Syndic, Lookout, and some Directives create 1/1 Informant tokens. They enter ready with summoning sickness, can block immediately, vanish when they leave the battlefield, are not cards, cannot be processed, never enter the Graveyard, and **do not trigger `unit_deployed`** (consistent with existing token rules, which prevents tokens from firing "when you deploy a Unit" engines). They have no abilities by default. **Neutral-token note:** the parallel Government spike proposes a neutral 1/1 `citizen_token` for its Muster keyword; the reset should either use **one shared neutral 1/1 token** (with whichever name the designer prefers) or accept two mechanically identical token types. This report uses "Informant" for flavor and flags unification in §7.

**B. Case / top-deck selection (card quality without deck-out).** Case looks at the top N cards, puts one into hand, and bottoms the rest in any order. It is **not a draw**: it does not trigger draw effects, does not cause empty-deck elimination, and only removes one card from the deck (the chosen card). If the deck has fewer than N cards, look at all of them; if it has none, do nothing. Only the controller sees the looked-at cards (private decision); opponents see that a Unit entered and that a card was taken. This is Underworld's "information/planning" expression and a direct fix for legacy overdraw.

**C. Attack-to-Leverage extortion.** Extort triggers on **attack declaration**, before blockers, on the individual attacking Unit. It is not contingent on combat damage. This makes attacks worthwhile even into a wall and speeds games toward resolution; the counterplay is to remove/block the Unit before future turns, not to nullify the current attack.

**D. Resilience without inflated stats.** Fallback creates a replacement body when a Unit is destroyed; Slip spends Leverage to survive the first destruction each turn; Fence-style recovery returns a Unit from the Graveyard; the baseline body profile is skirmisher-grade (commonly 2/2 for 2, 3/2 or 2/4 for 3, 4/3 for 4) rather than 1-toughness glass cannons. One-toughness bodies are reserved for 1/1 Informant tokens, not the default Unit.

**E. Sabotage and reach.** Leverage-gated damage/destruction and Infrastructure removal give Underworld real answers; pinning (via Leverage or Doctrine activation) breaks stalls; true `lose_life` gives reach through Shield/Ward. None of this requires a stack or instant-speed cards; all of it fits the existing Development/Combat/Operations timing.

**F. Support-only legacy tools (optional, not core).** The reset retains the closed vocabulary for graveyard triggers, sacrifice, processed reclaim, exile/blink, and recovery if a particular card needs them. Underworld may use **one Fence-style recovery Unit** and perhaps **one optional sacrifice-payoff card at higher tier** (e.g., sacrificing an Informant or a spare Unit for value), but:
- no sacrifice keyword; no "when sacrificed" ladder;
- no sacrifice payoffs in the tier_1 starter;
- no repeatable Graveyard or processed-zone engine without a per-turn limit and clear cost;
- no `reclaim_processed`/capacity-loss loop as a core plan (a single "Fence" card can return a processed Unit at the cost of the lost capacity if designer wants that tension later).

### 2.4 How the mechanics fit the unit-forward and pacing goals

- **Unit-forward:** 24/40 Units, 3/5 tiers_1 cards are Units in the starter, and every non-Unit card points at Units (Lookout makes an Informant; Dead Drop funds Leverage; Dirty Laundry sets up attacks; The Big Score makes more Informants). No non-Unit engine is required to make the deck function.
- **Processing consistency:** 24/40 Units gives an expected 3.00 Units in the opening five and ~0.60 Unit per natural draw. Target processing rate is 0.55–0.80 Units per own turn; Underworld is **not** a capacity-ramp faction (no printed capacity gain in mono Underworld; processing alone supplies the standard 1→2→3→4+ curve). Token bodies do not dilute Unit card density and cannot be processed.
- **Pacing:** attacks always generate Leverage, Leverage converts to blockers removed/damage pushed, and true-life-loss finishers close through stalls. Target Underworld average game length is **9–13 player-turns** (roughly 5–6.5 rounds), with a small number of 14–16 turn grind games; the goal is "up a little," not a turn-4 lottery. No self-damage clock races against the Underworld player's own life.
- **Interaction timing:** all proactive effects are Directives, ETBs, attack triggers, or once-per-turn abilities; reactive effects are Operations or attacked triggers. No stack is introduced. Optional pay decisions occur at trigger resolution (e.g., Slip, Inside Man, Coerce-style text), consistent with core `pay_cost` decisions.

### 2.5 New primitives, actions, and rules support requested (prioritized)

Priority scale: **P0** = required for the core Leverage + keyword loop to function in the first playable; **P1** = required for the full 5-keyword / 3-Leader / 3-Doctrine package; **P2** = valuable optional depth or cross-faction alignment; **P3** = defer.

This list is written against the core-mechanics reset spike's Tier A/B direction (Selectors, effect AST, resumable decisions, generic counters/statuses, cost components, replacement hooks, expression grammar). Where a sibling spike already asked for the same generic primitive, that is noted so core does not implement it twice.

| ID | Primitive / action / rule support | Category | What it does exactly | Needed by | Priority | Notes / fallback |
| --- | --- | --- | --- | --- | --- | --- |
| **UW-N1** | **Leverage library counter + rule hook** | Player counter / library mechanic | Named player counter `leverage`: starts 0, public, persists, **cap 6** (excess gains wasted), no refresh, not a resource. Generic `add_counter`/`remove_counter` on a player selector with a per-counter hook that clamps at 6 and emits `counter_changed`. Add to PlayerView/UI/telemetry/AI scoring/cost-model weights. | Core loop; Extort, Slip, Racket; all Leaders/Doctrines; all sinks | **P0** | Not a new resource pool (aligns with core spike's generic player counters). If the core rejects named counters, fallback is Underworld-only Debt-like scalar, but that weakens generic reuse. |
| **UW-N2** | **Player-counter-as-cost (`spend_counter`)** | Cost component | Extend cost components with `spend_counter: {counter: "leverage", amount: N}` (or general `remove_counter` from a player) for activated abilities, optional costs, and additional costs. Legal only if enough; no partial payment; no resources can substitute. UI must show the counter cost; AI must value it. | Every "Spend N Leverage" ability/Directive; Slip, Slip-like cards, Inside Man, The Collector, The Big Score | **P0** | Core's cost list currently covers resources/commit/sacrifice/discard/exile/life/counter-removal on cards; player-counter cost is the missing generic case. If not added, each Leverage sink would need a bespoke "if count ≥ N, subtract" effect workaround; not recommended. |
| **UW-N3** | **Optional paid trigger / at-resolution pay prompt** | Trigger / decision protocol | Triggered abilities and keywords can be `optional` with a cost (`spend_counter`, resources, etc.). At resolution, the controller gets a `confirm`/`pay_cost` decision; if affordable and accepted, pay atomically and resolve; if declined/unaffordable, skip with no state change. Mark once-per-turn use only when paid. | **Slip N**; Inside Man ETB; any "you may spend N Leverage" card | **P0** | Core spike already proposes optional triggered costs; Underworld needs it for the `may spend` pattern, not just `may` effects. If unavailable, Slip/Inside Man can be rephrased as mandatory "if able" or activated pre-combat abilities, but that loses the hold-vs-spend tension. |
| **UW-N4** | **Per-unit attack trigger attribution (`unit_attacks` / `event.subject == source`)** | Trigger filter / event | A Unit's own attack trigger fires only when **that Unit** is declared as an attacker, not when any friendly Unit attacks. Provide attacker context (attacker instance, defending player). | **Extort N**; any Extort-like "this Unit attacks" card | **P0** | Shared with Government's NP-3 (`unit_attacks`). Without it Extort must be team-wide (an attack with five Units would gain 5×N for each, exploding). |
| **UW-N5** | **Self-destruction trigger collection** | Trigger semantics | A Unit's "when this Unit is destroyed" trigger is collected and resolves even though the source has left the battlefield (subject = destroyed card, not token unless stated). Only **destroyed** (lethal damage, destroy effects) triggers; **sacrifice, exile, return to hand, processing, and replacement-prevented destruction do not**. Must not be collected from tokens without an explicit condition. | **Fallback N**; any on-death Unit payoff | **P1** | Core's `unit_destroyed` + event filters already express the predicate; ensure TriggerSystem snapshots destroyed-source abilities before removing the instance. Fallback tokens should not have Fallback by default. |
| **UW-N6** | **Neutral 1/1 Informant token data** | Token definition (content/data) | A neutral 1/1 Unit token, no abilities, ready with summoning sickness, can block, leaves game off battlefield, not a card, unprocessable, does not emit `unit_deployed`. | **Fallback N**, **Racket N**, The Syndic, Lookout, The Big Score | **P1** | Align with Government's `citizen_token` (NP-4). Prefer one shared neutral 1/1 token (`agent`/`informant`/`citizen`) to avoid duplicate identical tokens; all keyword text can say "1/1 Informant tokens" or the chosen shared name. |
| **UW-N7** | **Private top-deck selection ("Case"/dig)** | Effect op + pending decision + view projection | Look at the top N cards of your deck, choose one to hand, put the rest on the bottom in any order. Private to the controller; opponents see only the event. Empty/short deck is legal and never causes empty-deck elimination (not a draw). Needs resumable frame storing chosen/bottomed cards and deterministic ordering; PlayerView redaction. | **Case N**; The Whisper activation | **P1** | Aligns with Military's N-21 top-deck look primitive; unify on one generic `look_top_select` (parameter: number looked at, number taken, destination of rest). Fallback if private look is too costly for Gen-1: **reveal** the top N publicly, choose one to hand, bottom the rest — same balance, less hidden-info handling. Core currently reserves reorder/peek; this set explicitly demands it. |
| **UW-N8** | **Minimal `would be destroyed` replacement with optional paid cost** | Replacement / prevention | For a Unit (or per-card permission), the first time each turn it **would be destroyed**, its controller may pay N Leverage; if paid, prevent that destruction and clear all marked damage. If declined/unaffordable, destruction proceeds normally. Does not prevent sacrifice, exile, return-to-hand, or processing. Reset the per-turn counter at the start of each turn (or controller's turn — see UW-U7). | **Slip N** | **P1** | Core spike U-CM11 recommends adding a minimal `replacement` kind only if the set explicitly needs one; Underworld and likely other factions do. If deferred, Slip can fallback to "when destroyed, you may spend N Leverage: return this card to hand" (uses Graveyard-source trigger/recover, weaker and less clean), or Slip is cut from the launch keywords. |
| **UW-N9** | **Generic player-counter conditions & filters** | Condition grammar / Selector | Conditions such as "while you have 2 or more Leverage", "if you have at least N Leverage", and Selectors filtered by owner counters; static/continuous modifiers conditioned on them. Also filters for token vs non-token, keyword, and controller for Leader/Doctrine payoffs. | **The Whisper** static; **Racket N**; card conditions | **P2** | Core expression grammar supports `count(player.counters.leverage) >= N` once player counters exist; ensure derived state recomputes when Leverage changes. Token/keyword filters also help The Syndic's token buff. |
| **UW-N10** | **Targeted `lose_life` (opponent-facing true life loss)** | Effect op (generalized selector) | `lose_life(target=player selector, amount)` that bypasses Shield/Ward and cannot be prevented by damage prevention. Must be consistently distinguished from `deal_damage`; emit `life_lost` for triggers/telemetry. | **The Collector**, **The Big Score**, future reach | **P1** | Core spike already proposes `lose_life` with a player selector; current engine only applies self. Shared with Government's tax-drain request. If not available, Underworld reach is damage and gets absorbed by Shield/Ward, materially weakening its anti-stall plan. |
| **UW-N11** | **Displayed/structured counter-spending event (`counter_removed` / optional `leverage_spent`)** | Trigger event | Emit a generic event when named counters are removed from a player (with counter id, amount, reason), so cards/Doctrines can later care about spending Leverage without a bespoke event. | Optional future payoffs (Leader/Doctrine/card text) | **P2** | Prefer filtering core's generic `counter_removed`/`counter_changed` event over a bespoke `leverage_spent`; not required for the five core keywords or three Leaders below. |
| **UW-N12** | **Source-tracked combat-damage-to-player trigger** (`combat_damage_dealt`) | Trigger event | Emits when a Unit deals combat damage to a player, with source Unit, damaged player, and amount, so "when this Unit deals combat damage, gain Leverage / draw / etc." can be authored. | Optional evasion/collect cards and later expansions | **P2** | Core trigger taxonomy includes `combat_damage_dealt` / `damage_dealt`; not needed for Extort (attack declaration), but valuable for future Underworld cards that want "connect" payoffs. |
| **UW-N13** | **Operation-zone targeting for sabotage** (`opponent_operation` selector) | Selector / rules support | Allow effects to target and remove/exile a set Operation (not its identity unless revealed) via normal targeting/cleanup rules. | Optional Inside-Job/Operation-hate card; broader game health | **P2** | Legacy pool had no answer to set Operations; this is generic, not Underworld-only. Use only if designer wants Operation interaction in Gen-1; not needed for the five keywords. |
| **UW-N14** | **Token created attacking / attacking-enter option** | Enter option / token effect | `create_token` during attack declaration can create a token that enters committed and attacking (does not trigger Extort/attack triggers unless stated). | Optional `Coerce`-style candidate or "bring muscle" cards | **P3** | Government NP-8 / Military token flags; not in core five. Only add if playtests want more immediate token pressure. |

**Primitive summary:** 1 new library player counter (Leverage), 1 generic cost type (player-counter spend), 1 generic optional paid-trigger pattern, 1 trigger-collection semantics change (self-destruction), 1 top-deck private selection op, 1 minimal replacement hook, 1 neutral token, 1 targeted life-loss op, plus optional condition/event extensions. Everything else reuses existing/core-proposed primitives: tokens, Pin, `draw_cards`, `lose_life`, `deal_damage`, `destroy_permanent`, `recover_unit`, `exile`, `sacrifice`, and closed-vocabulary ability templates.

**Concrete action/verb additions requested (short form):**

- `add_counter(target player, "leverage", N)` / `remove_counter(target player, "leverage", N)` — generic player-counter ops with a **cap-6 Leverage library hook**; no bespoke `gain_leverage` op needed.
- `spend_counter` cost component (`{counter: "leverage", amount: N}`) — usable in activated abilities, optional triggers, and additional costs; one atomic payment check; UI/AI-aware.
- Optional paid trigger / `pay_cost` decision — "you may spend N Leverage. If you do, ..." resolves at trigger/effect resolution; only offered when legal; no state change on decline.
- `look_top_select` (dig/private selection) — look at top N, choose one to hand, bottom the rest in chosen order; private decision projection; empty-deck-safe; not a draw.
- `replacement` on `card_destroyed` with optional `spend_counter` cost and once-per-turn limit — Slip.
- Trigger events/filters — per-unit `unit_attacks` (`Extort`), self-subject `unit_destroyed` (Fallback), start-of-turn + player-counter comparison (`Racket`), optional `combat_damage_dealt` later; `counter_changed`/`counter_removed` for Leverage spend tracking.
- `lose_life` with a player selector — true life loss to each/target opponent, bypassing Shield/Ward; `create_token` for the neutral Informant/Citizen token.
- **No new zone, no new card type, no new colored resource, and no new status token are required for the core loop.** Blue-sky zone/status ideas below are explicitly deferred.

**Blue-sky ideas considered but deferred (not in the initial cut):**

| Idea | Why it fits Underworld | Why deferred |
| --- | --- | --- |
| **Fronts / dual-role Units** (a Unit can enter as a "front" Infrastructure-like asset and later turn into an operative) | Perfect deception/infiltration fantasy; gives Underworld a unique board texture. | Needs transform/dual-face/face-down logic and hidden or modal board state; core spike reserves transform/face-down. Prototype later if the faction needs more texture. |
| **Bounty / Contract marks** (public marks on opposing Units/players that pay the collector) | Very thematic blackmail/contract system; gives opponents visible choices. | Overlaps Military's optional Marked status and adds another status; Leverage + Pin + removal already supply targeted pressure. Can be a later Directive/Operation using existing status hooks. |
| **Stash / Contraband cache zone** (face-down pre-invested cards outside hand/deck) | Smuggling routes and hidden planning. | Adds a zone, view rules, and replay/UI complexity; Operations already cover pre-invested traps; keep eight zones. |
| **Infiltration / turncoat** (temporary control of an opposing asset) | Infiltration fantasy. | Control-change is reserved by core spike (high complexity, owner/controller UI, AI); not Gen-1. |
| **Exposed / Compromised unit status** | Sabotage/vulnerability. | Pin, removal, Slip, and true life-loss already cover the tactical space; avoid a second unit-status vocabulary alongside Military's Suppression/Marked and Government's Ward. |

---

## 3. Keywords as generic combinations (shared keyword library)

**Design rule (reset constraint):** keywords are named, parameterized **combinations of core mechanics** in a shared, generation-scoped library. They have **no owning faction, no faction tag, and no faction restriction in schema or engine**. Underworld is the first flagship user of the five below; any card, token, or Leader of any faction may reference any keyword. Faction identity comes from which mechanics, payoffs, and enablers a faction combines — not from vocabulary ownership.

All five templates use the standard numeric parameter N and compile to the core ability pipeline (Tier A ops + Leverage counter hook). None is a pure damage or life-drain variant. Reminder text is proposed rule text; exact wording to be tightened at rules review.

| Keyword | Exact proposed rules text (with reminder) | Core-mechanic combination | Parameter range | Strategic decisions | Pacing fit | Generic cross-faction use (examples) |
| --- | --- | --- | --- | --- | --- | --- |
| **Extort N** | "Whenever this unit attacks, gain N Leverage." | Per-unit attack trigger (`unit_attacks`) + player-counter gain (Leverage) | N = 1–2 (N=3 rare Elite) | Attack now even into a bad block to bank Leverage; sequence attacks to cross thresholds; decide whether to extend or hold blockers; opponent must remove/block the Unit before future turns. | Rewards aggression without "attack = win" snowball; triggers before blocks so chump blocks do not blank it; cap bounds accumulation. | Government tax enforcer, Commerce loan shark, Military pressgang officer, Industry company-store collector, any faction's attacker. |
| **Fallback N** | "When this unit is destroyed, create N 1/1 Informant tokens." | Self-destruction trigger (`unit_destroyed` with subject = this) + token creation | N = 1–2 (N=2 on higher-cost/Elite only) | Trade aggressively; block with Fallback Units knowing a body remains; decide whether to protect with Slip (preventing destruction, so no token) or let it die for tokens; opponent chooses whether removing it is worth the token. | Softens removal and board wipes without adding card draw or life loss; 1/1s enter summoning-sick so they defend first, attack later; no immediate free attacker. | Government deputies, Military irregulars, Industry apprentices, Commerce subcontractors, any faction's "replaceable" Unit. |
| **Case N** | "When this unit enters the battlefield, look at the top N cards of your deck. Put one into your hand and put the rest on the bottom in any order." | Enter-battlefield trigger (`permanent_entered_battlefield`, reason play/blink/reanimate) + private top-deck selection/bottoming | N = 2–3 | Which card to take; what to bottom; whether to play Case Units before or after processing; sequencing with known top card; opponent sees a card was taken but not which. | Card quality without extra deck depletion (one card taken, not N); empty-deck-safe; no self-damage; keeps Unit supply flowing for processing. | Government clerk, Commerce broker, Military scout, Industry engineer, any faction's planner/searcher Unit. |
| **Slip N** | "The first time this unit would be destroyed each turn, you may spend N Leverage. If you do, prevent that destruction and remove all damage from it." | Minimal destruction-replacement hook + optional paid player-counter cost + per-turn limit | N = 1–2 | Decide whether saving this Unit is worth N Leverage versus removal/tokens/reach; opponent can force a second destruction in one turn; attacker can spend Leverage to survive a bad trade; pairs with Extort as a resource loop (attack → Leverage → Slip). | Keeps key Units alive without persistent damage prevention or inflated toughness; priced in Leverage, once per turn, so it cannot create an unkillable board; no reset-to-hand loops. | Military veteran, Government official, Commerce magnate, Industry overseer, any faction's protected/key Unit. |
| **Racket N** | "At the start of your turn, if you have at least N Leverage, create a 1/1 Informant token." | Turn-start trigger + player-counter threshold condition + token creation | N = 2–4 (typical 3; higher N = cheaper/more conditional) | Hold N Leverage as "working capital" to keep the network producing bodies, or spend below N for tempo and lose the next token; encourages opponents to attack the Racket source or force Leverage spending. | Steady board growth without cards; bounded to one token per Racket source per turn; gives a reason to hold Leverage, creating a second axis to the spend-or-save decision; no combat needed to get a token. | Government political machine/clerk, Commerce guild, Military garrison, Industry guild hall, any faction's threshold engine using shared Leverage. |

**Optional/deferred keyword candidate (not in the core five):**

- **Coerce N** — *"Whenever this unit attacks, you may spend N Leverage. If you do, pin target opposing unit."* (per-unit attack trigger + optional paid Leverage cost + Pin). It is a clean combination, but the parallel Government spike already proposes **Warrant N** as an attack + power-threshold Pin keyword; adding Coerce would give the shared library two very similar pin keywords. Keep Coerce as reserve or as bespoke card text (see optional **Shakedown Artist** card concept) until the designer sees whether the shared library wants both a threshold pin and a paid pin.

### 3.1 Keyword edge cases and rules notes

- **Extort timing:** resolves in the `attack_declared` trigger window, before blockers are assigned. A Unit that is destroyed during combat still gained its Leverage. Tokens do not have Extort unless explicitly granted (e.g., The Syndic). Multiple Extort Units each trigger separately. If a Unit attacks multiple times in a turn (future extra-combat effect), each declaration triggers.
- **Fallback timing and scope:** triggers only on **destroyed** (lethal damage, destroy effect, state-based destruction). It does **not** trigger on sacrifice, exile, bounce, processing, or a destruction prevented by Slip. Tokens created are 1/1 Informants, enter ready with summoning sickness, and have **no abilities and no Fallback** by default. If an effect grants Fallback to tokens, use the existing `destroyed_nontoken` guard/condition precedent or forbid it in card text; never allow self-replacing token loops.
- **Case timing and hidden information:** triggers whenever the Unit "enters the battlefield" (deploy, reanimate, blink, recovered and redeployed), not only when played from hand. It is not a draw; empty/short decks are safe; if at least one card is seen, exactly one must be taken and the rest bottomed (no "may leave all on top"). Private look is the default; if core's hidden-info budget is tight, the public-reveal variant is rules-equivalent for balance and easier to implement.
- **Slip timing and scope:** replacement applies to "would be destroyed" events (combat lethal damage, destroy effects, toughness ≤ 0 destruction). It does not stop sacrifice, exile, return-to-hand, processing, or being removed by a replacement that exiles instead. If multiple Slip Units would be destroyed in one batch, each replacement is handled separately (controller chooses/pays for each; order does not change payment legality). "Each turn" reset must be defined precisely (see UW-U7). If the cost cannot be paid or is declined, destruction proceeds. `Slip` and `Fallback` on the same Unit create a real choice: prevent destruction (no tokens) or take the tokens. No extra damage is marked after Slip.
- **Racket timing:** triggers at the start of the controller's turn after Start-Phase refreshes/triggers in the normal start-of-turn window. It uses current Leverage at resolution. Multiple Racket sources each trigger; keep Racket on a small number of designs and never on tokens by default. Racket does not consume Leverage; it only checks the threshold.
- **Leverage cap interactions:** gains that would exceed 6 are wasted (e.g., Extort 2 at 5 Leverage gives 1). Spending Leverage for Slip/removal/tokens is checked at resolution of the trigger/ability; if not enough, the optional action is unavailable or the mandatory action is illegal.

### 3.2 Generic-library governance and benchmarking

- **No faction field in keyword definitions.** Keyword ids are generic (`extort`, `fallback`, `case`, `slip`, `racket`); card references are just `{id, amount}`. Underworld's initial pool carries most of them, but at least **one or two non-Underworld cards** in the reset set should reference a keyword unchanged (e.g., a Government clerk with Case 2, a Commerce attaché with Extort 1, a Military irregular with Fallback 1) to prove the library is genuinely shared. This is Proposed, not mandatory for the first internal test.
- **Costing:** derive keyword point values from their expanded Tier A templates (the legacy spike found hand-set keyword weights diverging 1.3x–6.5x from their own templates). Suggested starting relative values: Extort 1 is cheaper than 1 direct damage (Leverage is capped and needs a sink); Fallback 1 is roughly a discounted body plus token; Case 2 is near a card-quality cantrip but slightly below raw draw (no Graveyard/draw triggers, bottomed cards); Slip is priced as conditional prevention with a paid cost; Racket gets cheaper as N rises (harder threshold). All exact weights are tunable and must be checked by deterministic simulation.
- **Complexity per keyword:** each is one triggered or replacement template with at most one optional cost. They stay within the "≤2 abilities / bounded decision depth" direction from the core spike. Coerce and token-created-attacking are deliberately held back.

---

## 4. Deck, unit-forward, and pacing fit

### 4.1 Composition targets and unit density (Proposed)

| Slot | Mono Standard (40 cards) | `solo_starter` tier_1-only (40 cards) | Coalition shell (Underworld primary; 40 cards) |
| --- | --- | --- | --- |
| **Units (card type)** | **22–26, target 24** | **24 (3 Unit cards x 8 copies)** | Primary Underworld 14–18 Units + secondary 4–8 Units; **Units must remain the largest card type in the final deck**; at least 4–6 secondary Units so secondary resource pips can be online by turn 3–4 via processing. |
| Operations | 2–4 | 8 (1 Operation card x 8) | 2–4 |
| Directives | 4–8 | 0 (current convention: no tier_1 Directives; if tier_1 Directives become legal, cap at 1 card / 8 copies and keep Units largest) | 3–6 |
| Infrastructure | 2–4 | 8 (1 Infrastructure card x 8) | 2–4 |
| **Totals** | 40 (24 Units = 60%) | 40 (24 Units + 8 Op + 8 Infra = 60% Units) | 40; enforce Units > any other single type; target >=22 Units |

**Processing math:** With 24 Units in 40 cards, the opening five contain an expected **3.00 Units** (hypergeometric), and each natural draw is 60% likely to be a Unit. That supports processing about **0.55–0.80 Units per own turn** while still deploying most turns. Underworld prints **no extra capacity or extra processing** in its mono core; its capacity curve comes from standard processing (roughly capacity 1 at turn 1, 2 at turn 2, 3 at turn 3, 4 at turn 4, 5+ later). Case, Fence-style recovery, and Racket tokens keep Unit supply flowing without adding extra draws. Non-Unit slots are intentionally capped: every non-Unit added above 16 (40%) directly reduces processing consistency and board density.

### 4.2 Curve and illustrative 40-card shell (numbers illustrative only)

**Curve targets:** average mana value ~2.3–2.6; plenty of 1–3 cost Units so the deck affects the board from turn 1–2 (after processing); a small 4+ top end.

| Mana value | Units (count) | Non-Units (count) | Role |
| ---: | ---: | ---: | --- |
| 1 | 2–4 | 0–2 | Cheap Extort/Lookout setup; cheap removal/pin or Dead Drop-like engine. |
| 2 | 6–8 | 2–3 | Core Extort/Case/Fallback Units; Dirty Laundry/Directive/Operation. |
| 3 | 6–8 | 2–3 | Racket/sabotage/value Units; removal/pin/engine. |
| 4+ | 4–6 | 2–3 | Elite threats, The Big Score-style finisher, larger answer/engine. |

**Illustrative mono Standard shell (10 distinct cards x 4 copies = 40; Propose-only, not final cards):**

| Tier / copies | Cards | Type / count |
| --- | --- | --- |
| `tier_1` — 20 | 4x **Gutter Lookout** (Unit), 4x **Bagman** (Unit), 4x **Corner Crew** (Unit), 4x **Lookout** (Operation), 4x **Dead Drop** (Infrastructure) | 12 Units, 4 Operations, 4 Infrastructure |
| `tier_2` — 12 | 4x **Racket Boss** (Unit), 4x **Fence** (Unit), 4x **Dirty Laundry** (Directive) | 8 Units, 4 Directives |
| `tier_3` — 8 | 4x **Syndicate Enforcer** (Unit), 4x **The Big Score** (Directive) | 4 Units, 4 Directives |
| **Total** | 6 Unit card types, 2 non-Directive non-Unit card types (1 Operation, 1 Infrastructure), 2 Directive card types | **24 Units, 4 Operations, 4 Infrastructure, 8 Directives** |

**Illustrative `solo_starter` (tier_1 only):** 8x Gutter Lookout, 8x Bagman, 8x Corner Crew, 8x Lookout, 8x Dead Drop = **24 Units, 8 Operations, 8 Infrastructure**, 40 cards. This starter is 60% Units, includes three distinct Unit plans (attack/Leverage, filter, resilience), and expresses the faction without a single rare or Directive. If the tier/format reset changes copy caps, preserve the shape (three tier_1 Unit cards, one Operation, one Infrastructure, Units largest).

**Coalition shape:** Underworld primary uses 20+ primary cards, most of them Units; secondary cards are 8–12, at least half Units so secondary colors come online via processing. Underworld secondary contributes Extort/removal/Case Units plus maybe one Directive; coalition decks must still have Units as the largest type. Dual-faction cards are optional and should highlight integration (e.g., Industry production + Underworld extortion; Government covert network; Military paramilitary cell).

### 4.3 Win conditions and game arc (Proposed)

- **Primary win path — combat + Extort:** deploy cheap/mid Units, attack for damage and Leverage, use Coerce-style pins and Leverage removal to clear blockers, convert Fallback tokens and Racket Informants into a second wave. The opponent loses life through combat; Underworld's board survives via Fallback/Slip/recovery.
- **Secondary win path — Leverage reach:** The Collector turns each first Leverage gain into 1 life loss; **The Big Score** converts 4 Leverage into 4 true life loss plus two Informants; other cards can add fixed `lose_life` reach. This bypasses Shield/Ward stalling and closes when the board is clogged by blockers.
- **Attrition path — quality and recovery:** The Whisper's Case 3 and threshold power buff, Fence-style recovery, Night Market's processing/recovery engine, Inside Man-style sabotage; win by out-valuing a slower opponent, not by decking them. No alternate win condition; all wins are by reducing opponents to 0 life (or last player standing).
- **Game arc:** turns 1–2 establish 1–2 Units and an engine (or case/filter); turns 3–5 attack, accumulate Leverage, deploy Leader/Doctrine, clear blockers; turns 5–9 convert Leverage into lethal combat or true life loss. Against control/stall, save 4–6 Leverage for reach and use Case/recovery to keep pressure. Against aggro, trade Fallback units and use Slip/removal to blunt the first wave.
- **Multiplayer/FFA note:** "each opponent loses" finishers are much stronger in 5–6 player FFA; The Collector's once-per-turn 1-life ping is modest, but The Big Score's 4 life to each opponent is a potential FFA outlier. Tune by using "target opponent loses 4 life" or by scalar testing per player count (`each_opponent` evaluation per E-19).

### 4.4 Interaction suite

- **Removal/sabotage:** `Inside Man`-style ETB optional paid destroy for Infrastructure; The Collector's paid 3 damage to a Unit; one higher-tier Directive removal; no unconditional cheap universal destroy at tier_1. Costs are Leverage-gated or tier-gated.
- **Board-breaking tempo:** Pin via The Underwire activation and optional bespoke Coerce-style Unit text; The Whisper's +1 power threshold aura.
- **Rally/recovery:** Fence's ETB return a Unit from Graveyard; Night Market's paid recovery; both gated/once-per-turn and never touch the deck.
- **Defensive reaction:** Lookout Operation (when attacked, create Informant + gain Leverage); optional attacked-trigger cards; no mass Shield/Ward generation.
- **Card flow:** Case Units; Dirty Laundry (gain 2 Leverage, draw 1); no repeatable card-draw ability. Target natural + effect draws in a 10–12 turn game: 12–15 natural draws + 2–4 effect draws; Case picks are quality, not extra cards. Last-turn deck size target ≥8.
- **No required Operations:** Underworld's core loop works with zero Operations; Operations are optional support (Lookout, optional Inside Job-style trap).

### 4.5 Pacing and health targets for simulation (Proposed)

| Metric | Target (Proposed) | Guardrail / investigation |
| --- | --- | --- |
| Underworld non-mirror win rate | 45–55% (P-12 target) | Outside 40–60% is a failure |
| Matchup floor/ceiling | 35–65% vs each faction; no auto-loss | Investigate below 30/above 70 |
| Underworld average game length | **9–13 player-turns** (roughly 5–6.5 rounds) | Below 8 or above 15 (avg) flags; mirrors >18 flags |
| Elimination reason | >=90% life zero; zero self-eliminations | Any deck-out share >2% flags; >5% failure |
| Unit density | 22–26 Units/40 in legal/reset decks; Unit type strictly largest | Any generated deck with non-Unit largest type = content/recipe bug |
| Processing rate | 0.55–0.80 Units/own turn | Below 0.45 indicates non-Unit bloat or Unit shortage |
| Leverage flow | Average 2–4 gained per own turn while attacking; 70%+ of gained Leverage spent over game; overflow (gains wasted at cap 6) <15% of gains | <1.5 gained/turn = engine too weak; >5 gained/turn or overflow >30% = Extort/Racket too loose |
| Tokens created per game | <=6 average (all sources); no unbounded/token-replacement loop | >8 or any deterministic loop = failure |
| Case/draw deck pressure | Last-turn deck size >=8; empty-deck losses <=2% | Deck <6 or >5% deck-out = cut raw draws/Case counts |
| First-player rate | 48–55% target (cross and Underworld mirror) | Outside 45–55% flags; Legacy first-player edge ~57–59% must not recur |
| Removal/answer coverage | At least one main-deckable Infrastructure saboteur and one Unit-removal Leverage sink at tier_2 or below in the final pool | No answer to Shield/Ward or giant blockers = failure |
| Leader/Doctrine spread | All 3 Leaders x 3 Doctrines playable within 45–55% faction rate; no single auto-pick | One option >65% or <35% inclusion/win share flags |

All numeric targets above are **Proposed** and must be re-baselined with a Leverage-aware bot after implementation; legacy bot data cannot evaluate Leverage, Slip, optional costs, Case, or Racket.

---

## 5. Leaders, Doctrines, and archetype shells

All entries below are **Proposed** concepts; names, stats, costs, and numbers are illustrative and subject to costing and simulation. Leader costs assume the existing `leader` tier and colored-pip conventions; all Leaders are primary-faction Underworld only. Doctrines combine a persistent effect and a once-per-turn Development activation with a real cost/restriction.

### 5.1 Leader concepts (choose 3 for the reset pool)

| Leader | Cost / stats (illustrative) | Proposed rules text | Strategy and why it is distinct |
| --- | --- | --- | --- |
| **The Syndic** | 2 generic + 1 Underworld; 2/3 | "Friendly Informant tokens get +1/+0 and have Extort 1.<br>Development: Spend 2 Leverage: Create a 1/1 Informant token (once each turn)." | **Token-swarm engine.** Turns every Informant (from Fallback, Racket, Lookout, The Big Score) into a 2/1 attacker that gains Leverage, then reinvests Leverage into more tokens. Rewards going wide and protecting the Leader. Weakness: Leader-dependent; tokens still die to mass damage; Slip/Fallback make the board resilient but not unkillable. |
| **The Collector** | 1 generic + 2 Underworld; 3/3 | "The first time you gain Leverage each turn, each opponent loses 1 life.<br>Development: Spend 3 Leverage: Deal 3 damage to target opposing unit (once each turn)." | **Midrange pressure and Leverage removal.** Every attack turns on a 1-life clock (true `lose_life`, bypassing Shield/Ward) and builds toward repeatable removal. Gives Underworld a real answer to blockers and a way to close through stalls. Weakness: no card advantage; 3/3 body; needs Leverage flow; if kept off the board, relies on other threats. |
| **The Whisper** | 1 generic + 2 Underworld; 2/3 | "Friendly units get +1 power while you have 2 or more Leverage.<br>Development: Spend 2 Leverage: Look at the top 3 cards of your deck. Put one into your hand and put the rest on the bottom in any order (once each turn)." | **Tempo/quality Leader with a hold-versus-spend decision.** Holding at least 2 Leverage buffs the whole team; spending on removal, Slip, or pin-style tempo can turn the buff off. The Case 3 activation keeps Unit supply and answers flowing without extra draw. Weakness: 2/3 body; conditional aura; only selection, not raw cards; rewards planning. |

**Leader design notes:**
- All three are **engines** (they generate/convert leverage or tokens/quality), not stat sticks; each has a different relationship to Leverage (spend to make bodies / gain for pings and removal / hold for team power and spend for quality).
- None relies on self-damage, sacrifice, or graveyard loops.
- None is mandatory for the faction's basic function: a deck with any Leader still has Extort, Fallback, Case, Racket, and the shared Leverage sinks.
- The Syndic requires static keyword-granting to a filtered token scope (core's `grant_ability`/`grant_keyword` + token filter, UW-N9). The Collector requires once-per-turn "first gain" tracking (limit ledger) and targeted `lose_life` (UW-N10). The Whisper requires player-counter threshold conditions (UW-N9) and Case/dig (UW-N7).

### 5.2 Doctrine concepts (choose 3; persistent effect + once-per-turn activation)

| Doctrine | Persistent effect (always active) | Activated ability (Development, once each turn) | Strategy / role | Risk / tuning note |
| --- | --- | --- | --- | --- |
| **Protection Racket** | "Once each turn, when you attack, gain 1 Leverage." | "Spend 2 Leverage: Create a 1/1 Informant token." | **Go-wide attack engine.** Any attack—even by a 1/1 Informant—starts Leverage flowing; converts it into more bodies. Pairs naturally with The Syndic, Fallback, and Racket. | Modest baseline if the board is empty; activation once per turn; ensure The Syndic + Protection Racket + Fallback does not exceed token/board targets (§4.5). |
| **Night Market** | "Once each turn, when you process a Unit, gain 1 Leverage." | "Spend 2 Leverage: Return a Unit card from your Graveyard to your hand." | **Processing/recovery value engine.** Guarantees Leverage even when attacks are unprofitable, rewards Unit density/processing, and turns destroyed Units into a recoverable supply without drawing cards or causing deck-out. Pairs with Fence, Case, and longer games. | Graveyard-dependent; slower against fast starts; recovery must be once per turn and not recover itself (Fence ETB cannot target itself). No capacity ramp. |
| **The Underwire** | "Once each turn, when you are attacked, gain 1 Leverage." | "Pay 1 Underworld: Pin target opposing unit." | **Defensive tempo/control engine.** Opponents who attack feed Leverage; the activation proactively clears a blocker or attacker during Development. Pairs with removal, Pin payoffs, and The Collector/Whisper. | If opponents never attack, the persistent is dead; the Pin activation still works on your turn. Track pin-lock; cost 1 Underworld each turn. |

**Doctrine design notes:** Each is usable by itself (no specific card required), has a persistent effect that changes how the player approaches the turn, and a real cost/restriction on its activation. No persistent Shield/Ward, no card draw engine, no life payment, no self-damage. The Underwire is the only Pin source in the core Doctrine set; any additional Pin cards should be templated and tested for lock duration.

### 5.3 Archetype shells and illustrative card concepts

| Archetype | Leaders / Doctrines | Core plan | Signature cards (concepts) | Strengths | Weaknesses / counterplay |
| --- | --- | --- | --- | --- | --- |
| **A. Racket / Extortion Crew** (go-wide midrange) | The Syndic or The Collector; Protection Racket or Night Market | Deploy cheap Extort/Fallback Units; attack to farm Leverage; spend on Informants (The Syndic/Protection Racket), pin/removal, and The Big Score. | Gutter Lookout, Corner Crew, Racket Boss, Lookout, Protection Racket, Dirty Laundry, The Big Score | Reliable chip damage and board width; Fallback/Slip make removal inefficient; excellent vs single-target removal and slow decks. | Mass damage/AoE (Barrage-style), Shield/Ward plus life gain; overextending into a wipe; token flood can slow the client/board; keep tokens <=6/game. |
| **B. Long Con / Whisper Network** (midrange value/control) | The Whisper or The Collector; Night Market or The Underwire | Use Case Units (Bagman, The Whisper) and Fence/Night Market to out-quality; use Pin/removal/Inside Man to answer key assets; hold/grow Leverage and finish with Collector/Whisper-buffed attacks or Big Score. | Bagman, Fence, The Whisper, Inside Man, Lookout, Dirty Laundry | Card quality and resilience; answers Infrastructure; thrives in longer games; less all-in than Racket. | Slower start; Leverage-hungry; weak to fast aggression if it spends early Leverage on defense; must not become passive control. |
| **C. Heist / Shakedown Tempo** (aggro-tempo) | The Collector or The Whisper; Protection Racket or The Underwire | Force early damage with Extort attackers; use optional paid pin/removal to clear blockers; protect key Units with Slip; finish with Collector's life loss or a fixed-cost Big Score. | Gutter Lookout, Shakedown Artist (optional bespoke pin card), Slip-carrying Syndicate Enforcer, Inside Man, The Big Score, Lookout | Fast, proactive, sets the pace; attacks force reactions; great vs decks that rely on one big blocker. | Runs out of steam if attacks are denied and Leverage is not replenished; weak to mass removal; the most matchup-sensitive build. |

**Optional fourth shell (for later expansion): "Informant Swarm"** — all-in The Syndic + Racket + Fallback + token generators; watch board count/token caps and make sure it is not the only competitive Underworld plan. Not included as a core archetype yet.

### 5.4 Reference card concepts (illustrative only — names, costs, stats, and numbers are not final)

| Card | Type / tier | Cost / stats (illustrative) | Proposed rules text | Archetype / role |
| --- | --- | --- | --- | --- |
| **Gutter Lookout** | Unit, `tier_1` | 1 generic + 1 Underworld; 1/2 | **Extort 1** *(Whenever this unit attacks, gain 1 Leverage.)* | Cheap Extort engine; enables turn-3 Leverage. |
| **Bagman** | Unit, `tier_1` | 1 generic + 1 Underworld; 2/2 | **Case 2** *(When this unit enters the battlefield, look at the top 2 cards of your deck. Put one into your hand and put the rest on the bottom in any order.)* | Value two-drop; filters into Units/answers without extra draw. |
| **Corner Crew** | Unit, `tier_1` | 2 generic + 1 Underworld; 3/2 | **Fallback 1** *(When this unit is destroyed, create a 1/1 Informant token.)* | Trades aggressively; leaves a body; discourages chump-blocking. |
| **Lookout** | Operation, `tier_1` | 1 generic + 1 Underworld | When you are attacked, create a 1/1 Informant token and gain 1 Leverage. | Pre-invested defensive trap; token blocks immediately; fuels next-turn Leverage. |
| **Dead Drop** | Infrastructure, `tier_1` | 1 generic + 1 Underworld | At the start of your turn, gain 1 Leverage. | Non-attack Leverage source; lets a behind board rebuild; opponent must answer it. |
| **Racket Boss** | Unit, `tier_2` | 2 generic + 1 Underworld; 2/4 | **Racket 3** *(At the start of your turn, if you have at least 3 Leverage, create a 1/1 Informant token.)* | Holds the threshold; produces steady Informants; pairs with The Syndic/Protection Racket. |
| **Fence** | Unit, `tier_2` | 2 generic + 1 Underworld; 2/3 | When this unit enters the battlefield, return a Unit card from your Graveyard to your hand. | Recovery and Unit supply; no draw; pairs with Fallback/trades; cannot return itself. |
| **Inside Man** | Unit, `tier_2` | 2 generic + 1 Underworld; 2/3 | When this unit enters the battlefield, you may spend 2 Leverage. If you do, destroy target opposing Infrastructure. | Main-deck sabotage/answer; optional paid trigger; fits Underworld's "unconventional access." |
| **Shakedown Artist** (optional; demonstrates Coerce text without a keyword) | Unit, `tier_2` | 2 generic + 2 Underworld; 2/4 | Whenever this unit attacks, you may spend 2 Leverage. If you do, pin target opposing unit. | Tempo attacker; clears blockers; alternative if a paid-pin keyword is not adopted. |
| **Dirty Laundry** | Directive, `tier_2` | 1 generic + 1 Underworld | Gain 2 Leverage. Draw a card. | Burst setup + modest card flow; no repeatable engine; one copy count across deck. |
| **Syndicate Enforcer** | Unit, `tier_3` | 3 generic + 2 Underworld; 4/3 | **Extort 2**; **Slip 1**. | Elite threat; generates Leverage and protects itself; prime removal target. |
| **The Big Score** | Directive, `tier_3` | 2 generic + 1 Underworld | Spend 4 Leverage: Each opponent loses 4 life. Create two 1/1 Informant tokens. | Finisher/reach; bypasses Shield/Ward; FFA scaling check needed. |

**Art/name direction (flavor, not binding):** Gutter Lookout (a small figure on a catwalk with a mirror), Bagman (a courier with a sealed ledger), Corner Crew (three dockhands around a brazier), Lookout (a lamp signal flashing across wet rooftops), Dead Drop (a loose brick in a grate), Racket Boss (a well-dressed fixer in a front shop), Fence (a pawnbroker's back room), Inside Man (a clerk with two sets of keys), Dirty Laundry (steam and ink in a basement), Syndicate Enforcer (a broad figure with a hollow coin), The Big Score (the ledger closing on a table of coins and deeds).

### 5.5 Leader / Doctrine / archetype map

| Archetype | Best Leaders | Best Doctrines | Game plan | Main risk |
| --- | --- | --- | --- | --- |
| Racket / Extortion Crew | The Syndic, The Collector | Protection Racket, Night Market | Go wide, farm Leverage, convert to Informants/pins/reach, win via combat + Big Score. | AoE/sweeps; token board clutter; overextending. |
| Long Con / Whisper Network | The Whisper, The Collector | Night Market, The Underwire | Filter/recover, answer key assets, hold Leverage for team buff, win by quality + reach. | Too slow vs fast aggro; Leverage-hungry; can drift into passive control (avoid). |
| Heist / Shakedown Tempo | The Collector, The Whisper | Protection Racket, The Underwire | Attack early, pin blockers, protect key Unit with Slip, finish with Collector/Big Score. | Runs out of gas if attacks are denied; vulnerable to mass removal. |

### 5.6 Coalition value summary

Underworld is a **force multiplier for combat factions** (Extort + attack triggers, pin, removal, reach) and a **tempo/quality partner for value factions** (Case, recovery, Leverage sabotage). It gives every primary faction a way to convert attacks into advantage or clear blockers, and it gains from each primary: Industry's scale, Military's attack buffs and bodies, Commerce's Debt/value, Government's Ward/law/removal. As primary, it can adopt any secondary faction's top end or defense without losing its attack-to-Leverage identity; as secondary, it contributes 8–12 cards (mostly Units) that remain useful due to shared generic keywords and Leverage sinks.

---

## 6. Weaknesses, counterplay, risks, loops, and complexity budget

### 6.1 Tradeoffs and counterplay by opponent

| Opponent approach | How it pressures Underworld | Underworld's answer | Residual weakness |
| --- | --- | --- | --- |
| **Kill Extort/Racket engines early** | Removes Leverage inflow; forces reliance on Dead Drop/Night Market/Underwire. | Fallback bodies, Slip protection, Fence recovery, Case to find replacements; non-attack Leverage sources. | If multiple engines die and Leverage is at 0–1, Underworld has a real dead turn. |
| **Block efficiently, don't feed attacks** | Chump/block to prevent damage; although Extort still pays on declaration, blocks kill attackers. | Leverage-funded pin/removal; Slip to survive bad blocks; Informant tokens to trade; The Collector's life loss. | Needs to spend Leverage to keep attacking; spending on removal competes with reach. |
| **Mass damage / sweeps** | Kills Informants and small skirmishers; Fallback tokens die too if sweep repeats. | Slip key Units, recover with Fence/Night Market, rebuild with Racket/The Syndic; don't overextend. | True board-wide sweeps are Underworld's worst matchup; keep bodies at 2–4 toughness and do not rely on 1-toughness Units as engines. |
| **Shield/Ward + life gain/stall** | Absorbs damage, prolongs game; Underworld has no ramp/inevitability engine. | True `lose_life` reach (Collector/Big Score) bypasses prevention; Inside Man destroys Infrastructure/Ward source; Leverage removal clears blockers. | If Shield/Ward is uncapped/stacking, Underworld must rely heavily on true life loss; this is a shared rules concern (see §7). |
| **Aggressive race** | Underworld has no Shield/Ward or life gain; its Units are skirmishers, not walls. | Fallback tokens block; Slip saves blockers; Lookout trap makes an Informant + Leverage; removal kills attackers. | Losing the race is possible; Collector's ping and true life loss are the comeback mechanisms. |
| **Targeted discard / hand disruption** | Can strip Underworld's few non-Unit payoffs; redundant Units are less painful than losing a key Racket/Leader. | High Unit density (many redundant bodies), Case to reload, recovery. | No hand-size protection; discard can still hurt if it hits the only removal/answer. |
| **Disrupt Leverage threshold** | Forces spending or attacks Leader; The Whisper loses aura below 2, Racket stops producing below N. | Hold just enough; use surplus; Extort on tokens rebuilds; multiple Racket sources. | Requires continual small decisions; misjudging the threshold can cost a turn of tempo. |

### 6.2 Loops, exploits, and rules edges (with guardrails)

| Risk / loop | How it could happen | Guardrail / rule (Proposed) | Test to add |
| --- | --- | --- | --- |
| **Token self-replacement loop** (Fallback/Spare Parts-style) | Tokens granted Fallback, or a Fallback Unit converting into tokens that themselves trigger; sacrificing a Fallback Unit for value. | Tokens created by Fallback have no abilities/Fallback; Fallback triggers on **destroyed only**, not sacrifice/exile/return/processing; if an effect grants Fallback to tokens, apply `destroyed_nontoken` or forbid; Racket appears on a small number of non-token cards; token creation per turn bounded. | Destroy a Fallback Unit with a token on board; sacrifice the same Unit; wipe multiple Fallback Units; assert one token per Fallback, no recursive tokens, no triggers on sacrifice. |
| **Leverage loop / infinite spending** | A card says "when you spend Leverage, gain Leverage" or refunds full cost; zero-cost sinks; repeated triggering of a once-per-turn effect. | No card refunds Leverage equal to or greater than its cost without a once-per-turn positive net cost; Leverage cap 6; once-per-turn limits on payoffs; optional paid triggers resolve once per event; no untap-like reuse. | Goldfish/two-card loop probes: Slip + Extort + refund; ensure Leverage cannot grow net-positive without attacks/external gains; fuzz invariants (0 <= Leverage <= 6). |
| **Hoarding 6 Leverage for an uninteractive alpha finish** | Saving Leverage to 6 and spending on fixed removal/reach plus an attack. | Cap 6; fixed-cost sinks (no "spend all Leverage, deal that much"); The Big Score fixed 4 life + 2 tokens costs a card + mana; opponent sees Leverage and can attack/remove sources/keep blockers. | Simulation telemetry: games where player starts turn at 6 Leverage and wins that turn; target <10% and no non-interactive share spike; compare to P-12/matchup bands. |
| **Slip + board wipe / simultaneous destruction** | Multiple Slip Units would be destroyed after an AoE; each tries to pay; choice order could matter if Leverage is shared. | Resolve each replacement sequentially in controller-chosen order; payment optional and atomic; no partial payment; if insufficient, remaining Units die; once-per-turn per Unit cleared explicitly at turn start. | Test 2 Slip Units, 1–2 Leverage, AoE 3 damage; verify legal outcomes, deterministic order, no negative Leverage, damage cleared. |
| **Case hidden-info leak / empty-deck timing** | Private look reveals cards to opponent or AI; empty deck incorrectly triggers elimination; bottoming order nondeterministic. | Private pending decision projected only to controller; opponents see event count only; no empty-deck elimination because not a draw; deterministic bottom order taken from decision payload; AI receives only its own looked-at cards. | Hidden-info projection test for every seat; empty/short deck test; determinism/replay hash test for Case choices. |
| **Slip/Fallback interaction ambiguity** | If Slip prevents destruction, does Fallback trigger? If a Unit is sacrificed, does Fallback trigger? | Slip prevents destruction → Fallback does not trigger; sacrifice/exile/return/processing do not count as destroyed → no Fallback; explicit reminder text and tests. | Test both interactions and token creation; test exile-on-death replacement precedence. |
| **Racket token flood** | Multiple Racket sources create multiple tokens per turn; tokens chump-block forever; board clutter/stall. | Keep Racket on 1–2 card concepts, none on tokens; Racket 3-4 thresholds; token budget telemetry <=6/game; no token anthems below Elite; mass-damage answers exist in other factions. | 4x Racket Boss ideal hand simulation; compare token counts and game length; if >6 tokens/game or mirrors >18 turns, raise N/limit once per turn globally. |
| **Pin-lock** (Underwire or optional Shakedown Artist) | Pinning the same key blocker each turn denies attacks indefinitely. | Pin clears at the pinned Unit's controller's next Start Phase; optional costs; The Underwire requires 1 Underworld each turn and only once per turn; track consecutive pinned turns; add "if not already pinned" or power threshold if >2-turn locks appear. | Telemetry: consecutive turns a Unit is pinned; game length when Underwire is active; adjust. |
| **True life loss vs Shield/Ward rules mismatch** | `deal_damage` used for text that says "loses life," making Shield/Ward absorb it; or vice versa. | Use `lose_life` for The Collector/Big Score and all "loses life" text; use `deal_damage` for actual damage; lint rules text vs effect op; document Shield/Ward interaction. | Unit test: Shield/Ward do not reduce `lose_life`; `deal_damage` is absorbed; rule text matches effect op. |
| **FFA scaling of "each opponent loses"** | The Big Score drains every opponent in 5–6 player games; Collector pings each opponent each turn. | Evaluate per player count; prefer "target opponent" for large life-loss amounts; limit each-opponent effects to small once-per-turn amounts; run 3–6 FFA balance suite. | FFA3–FFA6 games with Underworld; compare win rate to uniform fair share; tune per-player scaling if needed. |
| **Deck-out from Case / Dirty Laundry / excessive draw** | Case is a card taken each time; Dirty Laundry draws; any extra draw engine accelerates deck. | Case counts as a pick, not N draws; limit Case to Units and 2–3 card concepts; no repeatable draw-2; deck-end >=8 target; empty-deck-safe Case. | Telemetry: last-turn deck size, deck-out loss share, total cards taken by Case; tune Case counts/costs. |

### 6.3 Complexity budget

- **Global additions:** **1 named player counter (Leverage)** with a simple cap/hook, **1 neutral 1/1 token**, and **5 simple keywords** (each one short template). No new zone, no new card type, no new color/resource, no hidden battlefield, no stack.
- **Engine additions requested:** Leverage counter hook, player-counter cost, optional paid triggers, self-destruction trigger collection, private top-deck selection decision, minimal destruction replacement, targeted `lose_life`, conditions on player counters. These are all generic primitives that should live in the core vocabulary, not Underworld-specific code.
- **Decision depth per turn:** attack/block choices + one optional Leverage spend (removal/token/quality/protection) + occasional Case choice; no chained modal choices deeper than 2. Slip prompts only when a Unit would be destroyed and Leverage is available. Racket triggers automatically. This stays within a reasonable UI/AI budget.
- **Recommended launch subset if scope is tight:** **Extort, Fallback, Case, Slip** (4 keywords) + Leverage + Informant tokens; hold **Racket** and "Coerce" text for the next content pass. If replacement or private dig is too expensive for the first engine pass: drop **Slip** (4 keywords) and use public-reveal Case; Underworld still functions (Extort/Token/Case/removal/reach). Do **not** drop Leverage or Extort — they are the identity.
- **Content budget:** roughly 5 tier_1 cards (3 Units, 1 Operation, 1 Infrastructure), 3–4 tier_2 cards (2 Units, 1–2 non-Units), 2 tier_3 cards (1 Unit, 1 finisher Directive) per faction; Underworld's initial pool should have **≥7 Unit cards** across tiers and only 1–2 sacrifice/recover niche cards total. Exact pool size follows the card-library reset targets.

### 6.4 Anti-patterns to avoid

1. **Do not make Underworld the self-damage/draw faction again.** No "lose N life: draw N" engines; no life payment on starter cards; no deck-out-as-plan.
2. **Do not make Underworld the sacrifice/graveyard/disruption faction.** Recover/sacrifice/exile are support only; no "when sacrificed" ladder, no mandatory graveyard engine, no discard/drain core.
3. **Do not print fragile glass cannons as the default Unit.** No 1-toughness non-token Units unless they have immediate ETB/Case value or Fallback; save 1-toughness for tokens.
4. **Do not make keywords pure numeric damage/drain variants.** Extort/Leverage, tokens, selection, protection, and threshold engines are combos; direct damage/life loss lives on a small number of cards, not in the keyword library.
5. **Do not lock keywords to Underworld (or any faction).** No faction tags in keyword definitions or engine checks; prove genericity with at least one non-Underworld card using a keyword.
6. **Do not let Leverage become a second mana pool.** It cannot pay resource/generic costs, has no refresh, is capped at 6, and only pays explicit Leverage costs. Do not print "gain Leverage" on every card; keep it to attacks, processing, start-of-turn, attacked, and selected spells.
7. **Do not over-rely on Leaders/Doctrines.** Every card should have a reasonable floor without a specific Leader; Leader/Doctrine choices change the plan, not enable basic function.
8. **Do not add new zones/statuses just for flavor.** No Stash zone, no Exposed status, no Bounty tokens in the first cut; use Leverage/Pin/tokens/Case/recovery.
9. **Do not make Underworld a passive control deck.** It should attack, trade, and decide how to spend Leverage; avoid a pure "pin/remove everything and wait" build. The Collector and The Big Score exist to close, not to stall.
10. **Do not print mass FFA "each opponent loses" on cheap/repeatable cards.** Reserve each-opponent life loss for modest once-per-turn pings or big fixed finishers; test 5–6 player games.
11. **Do not use random discard/hand peeking as Underworld's "information" identity.** Use Case (private top-deck selection), visible Leverage, and public tokens/Operations; hidden-hand attack is frustrating, AI-heavy, and inconsistent with the deterministic clean info model.

### 6.5 What to test/simulate first (once implemented)

- **Rule tests:** Leverage gain/cap/spend/optional payment; Extort per-unit attack trigger; Fallback on destruction vs sacrifice/exile/Slip; Case choice/bottoming/empty deck/hidden projection; Slip replacement per turn/multiple units/AoE; Racket threshold/token; The Syndic keyword grant; The Whisper threshold aura/removal; Night Market process/recover; Underwire attack trigger/Pin; targeted `lose_life` vs Shield/Ward; Inside Man optional paid destroy; Big Score FFA scaling.
- **Deck tests:** all generated legal decks have Units as largest type; starter 24/40 Units; Standard 4x10 shell 24/40; coalition Unit density; curve and tier compliance; no non-Underworld data uses Underworld-specific tags (there are none).
- **Bot/AI requirements:** Leverage valuation (cap, thresholds, current sinks); optional pay decisions (Slip, Inside Man); Case choice value; Fallback token valuation; Racket threshold awareness; attack planning around Extort; no self-lethal loops; no hidden-info reads (only own Case cards). Legacy bot cannot be used for balance conclusions.
- **Simulation metrics:** §4.5 table on multiple seeds and at least two bot policies; matchup bands, average turns, deck-out share, token/Leverage telemetry, removal/answer usage, Leader/Doctrine spread, FFA scaling. Re-baseline against any core rules changes (Shield/Ward/Debt/Pin timings).

---

## 7. Open questions (Proposed vs Unresolved)

| ID | Classification | Question | Why it matters | Recommendation / proposed default | Needed by |
| --- | --- | --- | --- | --- | --- |
| **UW-U1** | **Unresolved** (designer) | Accept **Leverage** as a shared named player counter (public, 0–6, persists, not a resource) with a cap-6 hook? | It is the faction's spine and a new generic mechanic any faction can reference; adding a named counter is a core-vocabulary decision. | **Proposed default:** accept as a shared library player counter, modeled like Shield/Debt but with cap 6 and no refresh/decay. If rejected, Underworld loses its clean attack-to-payoff identity and must lean on Debt/Pin/Exile instead (not recommended). | Before rules freeze / core Phase 2 |
| **UW-U2** | **Unresolved** (designer) | Approve the five generic keywords **Extort, Fallback, Case, Slip, Racket** as ownerless shared-library entries (with Coerce as reserve)? | Defines keyword schema, complexity budget, and shared-library governance; keywords must not be faction-exclusive. | **Proposed default:** approve all five if the engine delivers UW-N1..N8; if scope is tight, launch with Extort, Fallback, Case, Slip and hold Racket; add ≥1 non-Underworld card referencing one keyword to prove genericity. | Before card pool authoring |
| **UW-U3** | **Unresolved** (designer) | Confirm legacy self-damage / pay-life-for-cards is removed from Underworld's core and starter, not merely tuned down? | Directly reverses the former Exploit/Black Market/Spymaster identity; needed to avoid regression to deck-out/fragility. | **Proposed default:** remove from core/starter entirely; no pay-life draw engine. A rare optional "blood price" card can be tested later only if data supports it. | Before content authoring |
| **UW-U4** | **Unresolved** (designer) | Should true `lose_life` bypass Shield (and Government's proposed Ward) for Underworld's reach, and should the engine support opponent-targeted `lose_life`? | Underworld must close through prevention/stalls; legacy drain was encoded as Shield-absorbable damage. Also shared with Government tax-drain. | **Proposed default:** yes — `lose_life` bypasses Shield/Ward; adopt targeted `lose_life`; use it for The Collector, The Big Score, and all "loses life" text; keep `deal_damage` for actual damage. | Before rules text/costing |
| **UW-U5** | **Unresolved** (designer) | Approve **Fallback** semantics (self-destruction trigger only; not sacrifice/exile/return/processing; tokens no abilities) and token unification? | Determines whether Fallback is resilient without enabling loops, and whether Informants/Citizens share a token. | **Proposed default:** destruction-only self-trigger; tokens no Fallback; unify with Government's Citizen or define one neutral 1/1 token; no token processing or `unit_deployed` triggers. | With core token/trigger work |
| **UW-U6** | **Unresolved** (designer) | Choose Case information model: private look vs public reveal; confirm empty/short-deck behavior and "not a draw." | Hidden-info pending decisions add engine/UI/AI/test cost; public reveal is simpler but leaks deck info. | **Proposed default:** private look if resumable private decisions are feasible (fits informant fantasy); public reveal as fallback; empty/short deck safe, no empty-deck loss, take exactly one if any card seen. | Before Case implementation |
| **UW-U7** | **Unresolved** (designer) | Include **Slip** as a paid `would be destroyed` replacement? If so, define "each turn" reset and interaction order. | Needs the minimal replacement hook (core U-CM11); if too costly, cut Slip and ship 4 keywords. | **Proposed default:** include if minimal replacement lands; once per turn per Unit, reset at start of each turn (or controller's turn — choose one and test); destruction only; damage cleared; no trigger if prevented; if deferred, cut Slip and keep `Slip`-like text off cards for now. | Before keyword freeze |
| **UW-U8** | **Unresolved** (designer) | Should "Units are the most numerous card type" be enforced as a **format deckbuilding rule** (e.g., Units strictly > any other type, Standard/Starter) or only a design/content target? | Reset constraint says all decks should have Units most numerous; enforcement affects deckbuilding, pool recipes, and validator. Government/Military spikes also flag this. | **Proposed default:** enforce for starters/presets and content guardrails first (24/40 target); add a hard format rule if generated decks drift; recommended hard rule: Units strictly most numerous in Standard and `solo_starter` (`solo_starter` 8x5 needs ≥3 Unit cards). Decide consistently across all factions. | Before deck validation/format freeze |
| **UW-U9** | **Unresolved** (designer) | How much sacrifice/graveyard/reclaim/exile support belongs in the initial Underworld pool? | Overusing it recreates the old identity; using none loses Fence/Night Market flavor. | **Proposed default:** ≤2–3 support cards total (Fence ETB recover; optional higher-tier sacrifice-payoff; no processed reclaim in starter); no sacrifice/exile keywords; no starter recursion engine. | With pool outline |
| **UW-U10** | **Unresolved** (designer) | Should Underworld get generic Operation-zone hate (Inside Job-style card targeting a set Operation) and/or should all factions have Operation answers? | Legacy pool had no answer to set Operations; Underworld as saboteur is a natural place, but it is a general game-health issue. | **Proposed default:** add generic `opponent_operation` targeting (UW-N13) to core; include one optional Underworld sabotage card if room; do not make Operation hate central to Underworld. | With core targeting rules |
| **UW-U11** | **Unresolved** (designer) | Confirm initial numbers/targets: Leverage cap 6, Extort 1–2, Racket thresholds 2–4, Slip 1–2, removal 2–4 Leverage, 24/40 Units, 9–13 turn target. | These are balance levers, not identity; but they depend on engine implementation and bot. | **Proposed defaults as written** (tunable via simulation); lock after mechanics-aware bot and two-seed testing. | Simulation / M5-style tuning |
| **UW-U12** | **Unresolved** (designer) | FFA scaling: should "each opponent loses N life" on The Collector/Big Score stay each-opponent or become "target opponent"? | 5–6 player FFA can multiply life loss and create outliers; E-19 requires explicit global scope. | **Proposed default:** Collector "each opponent loses 1 life" once per turn is fine; Big Score prefers "target opponent loses 4 life" or test each-opponent across FFA3–FFA6 and tune; no cheap repeatable each-opponent reach. | Before card costs/FFA tests |
| **UW-U13** | **Unresolved** (designer) | Should keywords be shared across all factions with no per-faction quota, and should any non-Underworld Gen-1 cards reference Extort/Fallback/Case/Slip/Racket? | Reset constraint requires genericity; per-faction keyword quotas are legacy (3/faction). | **Proposed default:** no owner/quota; ownerless keyword data; include at least one or two cross-faction references (e.g., a Government clerk with Case 2, a Commerce broker with Extort 1) to prove the shared library works. | Before keyword schema/content freeze |
| **UW-U14** | **Unresolved** (designer) | Should Leader/Doctrine combinations above be the reset baseline, or are different themes wanted? | Design direction check before card-level costing. | **Proposed default:** The Syndic / The Collector / The Whisper and Protection Racket / Night Market / The Underwire; all three Leaders and Doctrines are optional sets of three from which two or three can ship. | Before Leader/Doctrine authoring |
| **UW-U15** | **Proposed** (agent) | Cost-model weights, bot scoring, telemetry, and scenario probes for Leverage and new keywords. | Without these, balance data will be invalid (legacy bot blind to new mechanics). | **Proposed:** derive weights from expanded templates; add keyword probes, Leverage flow/overflow telemetry, token counts, Case picks, Slip prevented destructions, optional-pay decisions; mechanics-aware bot before any balance verdict. | With content compile / simulation |

### 7.1 What the designer needs to decide (short list)

1. **UW-U1 / UW-U2:** accept Leverage + the five ownerless keywords (or the reduced launch set).
2. **UW-U3:** confirm the old self-damage/draw and sacrifice/graveyard package is discarded from core.
3. **UW-U4:** confirm true `lose_life` bypasses Shield/Ward and is the reach mechanism.
4. **UW-U6 / UW-U7:** approve Case private look and Slip replacement scope (or cut/replace them).
5. **UW-U8 / UW-U13:** decide whether Unit density is a format rule and whether keywords are fully ownerless with cross-faction examples.
6. **UW-U11 / UW-U12:** confirm initial numbers/FFA scope before simulation.

---

## 8. Handoff summary (one page)

- **Identity:** Underworld = the unofficial institution of favors, pressure, and quiet collection. Its Units are skirmishers, informants, collectors, and fixers who turn attacks into **Leverage** and cash it in for tempo, bodies, answers, and reach. Not self-damage, not glass cannons, not sacrifice/graveyard recursion, not passive disruption.
- **Core mechanics:** **Leverage** (new public shared player counter 0–6, cap 6, not a resource) + **Informant** neutral 1/1 tokens + attack-declaration value + Case top-deck selection (not draw) + resilience via Fallback/Slip/recovery + Leverage-funded sabotage/removal + true `lose_life` reach.
- **Keywords (generic, ownerless):** **Extort N** (attack -> Leverage), **Fallback N** (destroyed -> Informant tokens), **Case N** (enter -> look at top N, take 1, bottom rest), **Slip N** (first would-be destruction each turn -> may spend N Leverage to prevent), **Racket N** (start of turn, if you have N+ Leverage -> create Informant). Optional reserve: **Coerce N** (attack -> may spend N Leverage to pin).
- **Leaders:** **The Syndic** (token swarm; Informant buffs + Extort; Leverage -> Informant), **The Collector** (first Leverage gain pings; paid Leverage -> damage), **The Whisper** (team +1 power at 2+ Leverage; paid Case 3).
- **Doctrines:** **Protection Racket** (attack -> Leverage; Leverage -> Informant), **Night Market** (process -> Leverage; paid Graveyard recover), **The Underwire** (attacked -> Leverage; pay 1U -> Pin).
- **Deck shape:** 24/40 Units target (22–26 range), 3/5 `tier_1` cards Units in solo starter, no printed capacity ramp; target 9–13 player-turn games with combat + true-life-loss reach; no repeatable draw-2 engine and no deck-out plan.
- **New primitives requested (priority):**
  - **P0:** Leverage library player counter + cap-6 hook; player-counter-as-cost (`spend_counter`); optional paid triggers; per-unit attack trigger (`unit_attacks`).
  - **P1:** self-destruction trigger collection; neutral 1/1 Informant token (unify with Citizen); private top-deck selection ("Case"/dig); minimal `would be destroyed` replacement with optional cost; targeted `lose_life`.
  - **P2:** Leverage threshold conditions/filters; structured counter-removal event; combat-damage-to-player trigger; Operation-zone targeting; optional attacking-token entry.
  - **P3/deferred:** token-created-attacking, Coerce keyword, Fronts/dual-role Units, Bounty marks, Stash zone, Infiltration/control change, Exposed status.
- **Open questions:** Leverage acceptance/cap; keyword approval/launch subset; removal of legacy self-damage; true life loss vs Shield/Ward; Fallback token unification/loops; Case private vs public; Slip inclusion; Unit-density enforcement; sacrifice/graveyard support budget; Operation hate; numbers/pacing targets; FFA scaling; cross-faction keyword references.

*End of Underworld reset spike. Proposed only; no existing repository files were modified.*
