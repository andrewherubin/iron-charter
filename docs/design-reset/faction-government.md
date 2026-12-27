# Design Reset Spike — Government (Institutional Authority)

Status: **Design spike / non-normative proposal — full faction reset.** Written for the Gen-1 card-set reset (branch base `84c1c0a`). This file creates one new report only; it does not change rules, schemas, content, or engine code. Everything here is **Proposed** unless labeled **Established**, **Implementation choice**, or **Unresolved**. This spike is **not bound by prior Government faction-design decisions** (I-45, I-47, I-60, I-61 card/keyword/Leader/Doctrine/archetype choices; the legacy Levy/Garrison/Fortify and Shield-tax reactive identity; legacy balance tuning). Only the high-level established framework and the lore/fantasy from `docs/design-brief.md` and related design docs are kept (§0.1). The current 56-card Gen-1 set and the existing engine vocabulary are historical reference and a source of lessons — **not a ceiling**. The designer explicitly invited new mechanics, primitives, statuses, zones, costs, actions, triggers, and keywords; §2.5 lists every new primitive/rule Government needs with priority and rationale, and §3 builds keywords as generic combinations of those mechanics.

Designer constraints actively applied in this spike:
- Game should be **more unit-forward** and **up the pacing a little**.
- **Units must be the most numerous card type** in every deck (consistent capacity via processing).
- **Keywords are combinations of core mechanics, never faction-exclusive**: any faction may reference any keyword; Government is only the initial flagship user of the keywords below.
- **Prior faction-design decisions are discarded, not grandfathered** (see §0.1); this is a genuine reset, not a tune of the legacy Government.
- Keep only the high-level established Gen-1 framework: five factions in the dark-industrial setting; Leader + Doctrine primary-faction only; mono-faction or ordered two-faction coalitions (max two factions); no canonical owner of the capital; dark-industrial institutional fantasy not bound to real-world stereotypes; deterministic headless engine; closed composable vocabulary; Operations as pre-invested traps; Directives as one-shots; tiers/format deckbuilding; data-driven content.

Classification labels used in this document (per `DECISIONS.md`):

| Label | Meaning |
| --- | --- |
| **Established** | Fixed by the designer's handoff / accepted decisions or the reset brief. |
| **Implementation choice** | Technical/agent decision; revisitable. |
| **Proposed** | Concrete default recommendation awaiting designer approval or playtest/simulation evidence. |
| **Unresolved** | Meaningful question that still needs a designer decision. |

---

## 0. Executive summary

Government's reset identity is **"authority that collects"**: the faction of offices, edicts, public works, and enforcement arms whose **officials (Units) turn attacks into taxes, taxes into law, and law into a closing clock**. It is explicitly *not* the reactive Shield/control faction of the legacy set.

Six moves define the spike:

1. **Taxation is the clock and it is unit-borne.** Government Units attack (or issue Edicts) to put **Debt** on opponents. Debt becomes a real clock via a proposed global rule: **unpaid Debt costs 1 life per unpaid point** instead of being forgiven; tax drain uses `lose_life` (bypasses prevention) rather than Shield-absorbable damage.
2. **Law is a public, unit-linked state (new mechanic: Edicts).** Government officials and offices **issue Edicts** — persistent public obligations attached to a player (e.g., **Tax Lien**: comply by paying 1, or defy and lose 2 life + gain 1 Debt). An Edict ends if its issuing permanent leaves play or is **repealed** by paying its repeal cost. This makes "institutional authority" a tangible, contestable board mechanic instead of a passive debuff.
3. **Defense is temporary and converts to offense (new mechanic: Ward).** Government stops stacking permanent player Shield. It uses **Ward** (damage prevention that expires at the start of your next turn) plus attack-punishing counter-punches that add Debt and buff/tax units. This structurally removes the legacy Shield stall and 29–32-turn Government mirror.
4. **Units are the currency (new cost/action: Exert; new counter: Mandate).** Government can **Exert** a ready Unit (commit it as a cost) to collect taxes or gain **Mandate** — a banked, public influence counter spent on tokens, pins, Edicts, and buffs. Units are now both attackers and administrators; no free non-unit value engines.
5. **Units are the engine, not a garnish.** Government's board is cheap Assessors, Bailiffs, Clerks, Magistrates, and Citizen tokens; Infrastructure and Directives are multipliers and policy one-shots. Target deck density is **≥60% Units (26/40 Standard, 24/40 starter)**, not the legacy 40%.
6. **Keywords are a shared generic library.** Five parameterized keywords built from core-mechanic combinations (**Assess N**, **Warrant N**, **Reprisal N**, **Muster N**, **Requisition N**, with **Collect N** as an alternate/swap) carry no faction ownership; Government is their first flagship user.

New primitives requested (full table with priority in §2.5): **Ward** (P1), **Debt enforcement + payment events** (P1), **per-unit attack attribution** (P1), **Citizen token data** (P1), **Exert cost/action** (P1), **Edict status + Edict start-step/choice/repeal** (P1), **Mandate counter + cost** (P2), **Demand (comply-or-penalty) choice** (P2), **`power <= N` target filter** (P2), **opponent-turn-start trigger** (P2), **`debt_paid`/`debt_unpaid`/`edict_*`/`unit_exerted` trigger events** (P2), **attack-muster token option** (P3), **token/tag filters & Debt conditions** (P3), **Detain/temporary exile** (P3), **token promotion** (P3), **Doctrine persistent triggers** (P3).

### 0.1 Reset freedom: what is kept and what is deliberately discarded

This spike takes the designer's reset clarification literally: prior Government design choices are **not grandfathered**. The direction below is a genuine re-design of how Government plays, not a rebalance of the legacy set.

**Kept (high-level established framework + lore only):**
- Five factions in the dark-industrial Gen-1 setting; no canonical owner of the capital; Government is Institutional Authority (administration, legitimacy, law, regulation, taxation, coordination, public infrastructure, political influence) per `GAME_DESIGN.md` §4 and `docs/design-brief.md` §5.4.
- Leader + Doctrine primary-faction only; mono-faction or ordered two-faction coalitions (max two factions); dual-faction cards optional; primary identity dominant.
- Closed, composable, data-driven, deterministic mechanics; no per-card scripts; deterministic seeded RNG; Operations as pre-invested traps; Directives as one-shots; tiers/format deckbuilding; headless tests/simulation.
- Reset goals: more unit-forward, slightly faster pacing, Units the most numerous card type, keywords as generic non-exclusive combinations of core mechanics.
- Lore/fantasy material in `docs/design-brief.md` and other design docs (institutions, law, taxation, public works, legitimacy, dark-industrial magic).

**Deliberately discarded (prior Government designs — not carried forward):**
- The **legacy keyword identity**: **Levy**, **Garrison**, and **Fortify** as Government's three keywords, including "when attacked gain Shield/unit buffs" and "when you deploy an Infrastructure gain Shield" templates. None of the legacy keyword names or templates are retained. (The new counter-punch keyword is **Reprisal N**, a different combination: attacked + Debt + Ward; legacy Levy is explicitly retired, not renamed in place.)
- The **Shield-tax defensive identity**: persistent player Shield accumulation, Shield as Government's main defense/payoff, "Fortify into Shield" loops, and the "reactive defense + non-combat drain" game plan that produced 29–32-turn mirrors and deck-outs.
- Legacy **Leaders** (High Magistrate, Chancellor of Works) and legacy **Doctrines** (Civic Administration, Civil Defense) and their Shield/aura/tax-aura designs; all are replaced by the reset concepts in §5.
- Legacy **Directives/Operations/Infrastructure** designs (Regulatory Writ, State of Emergency, Writ of Exile, Continuity Bunker, Curfew, Audit, Public Works, Tax Office, High Bailiff, Tax Collector, Clerk of Edicts, Magistrate, etc. as a package) — they are historical reference only; §5's card concepts are new and may reuse a name only where explicitly noted as illustrative.
- Legacy **three-keywords-per-faction ownership** and the "each faction gets 3 exclusive-feeling keywords" structure. Keywords are now a shared generic library with no faction owner and no quota.
- Legacy **faction archetype pillars** ("reactive tax/Shield control", "slow clock", "weak when ignored", "top-heavy Infrastructure") as constraints. The reset replaces them with a proactive, unit-driven **law-and-collection tempo** identity (§1–§2).
- Legacy **numerical/tuning decisions** from I-44/I-45/I-47/I-60/I-61 (keywords, costs, tiers, starters, win rates, bot assumptions); none are treated as binding targets.

**Directions considered and rejected during this reset (to show the range of the new design space):**
- **Reactive Shield/tax control (legacy):** rejected — structurally stalls, contradicts unit-forward and pacing goals.
- **Regulation/stax control (pay-to-attack, can't-play Edicts):** rejected — restricts opponents' actions, slows games, and reduces to restrictive control the design brief warns against.
- **Pure tax burn (unit-less Debt/drain engine):** rejected — not unit-forward, and would erase combat as Government's main damage source.
- **Graveyard/archive bureaucracy engine:** rejected as the faction core (reserved for Underworld/coalition space); retained only as one optional niche card in archetype C.
- **Chosen direction:** **"Law made real"** — a midrange tempo-tax organization whose **Units issue Edicts, Exert for Mandate, serve Warrants, and Assess Debt**, with **bounded Ward** defense and **Citizen** musters. It keeps Government's dark-industrial institutional fantasy but gives it a new mechanical spine and a proactive combat clock.

---

## 1. Fantasy and identity

### 1.1 Institutional fantasy

**Government is the organization that makes the city's rules real.** It is the ministry, court, tax roll, registry, public-works bureau, and constabulary of the capital — not a metaphor for any modern state. In the dark-industrial setting its authority is *material and arcane at once*: brass seals that compel, ledgers that write themselves, charter-halls powered by bound elementals, census-barges drifting over soot, bailiffs in boiler-plate with warrant-pikes, gargoyle auditors perched on courthouse eaves, clockwork heralds, goblin tax-assessors, dwarven public-works engineers, elven magistrates, human clerks, and constructs that carry sealed writs.

**Tone:** soot-stained majesty. The machinery of law is vast, patient, and hungry, and it is also made of people who can be removed, bribed, or ignored. Government is neither benevolent nor villainous: it is the claim that the city can be governed at all, enforced by ink, iron, and tax rolls.

**Why not "real-world institutional stereotype":** Government's mechanics do not mirror any real government's policies. It is a fantasy organization that wins by putting **officials on the battlefield**, **serving warrants**, **issuing edicts**, **assessing taxes**, and **mustering citizens** — an aggressive, unit-forward bureaucratic war machine. It is not a passive control/stax faction.

**No canonical capital ownership:** Government contends for the charter of the capital like every other faction. Its cards speak of *writing, enforcing, contesting, or revising* the charter — never owning it outright.

### 1.2 Identity, goals, motifs, roles

| Element | Government identity |
| --- | --- |
| **Core desire** | Make the city's authority real: every official deployed is a claim on the capital, every Edict issued is law, every tax assessed is recognition of that claim. |
| **Core loop** | Deploy cheap officials → attack to **Assess** (Debt) and serve **Warrants** (Pin blockers) → issue **Edicts** / **Exert** clerks for **Mandate** → cash in Mandate and tax payoffs → close with unit combat and tax drain. |
| **Primary engine** | **Units** (officials, bailiffs, clerks, magistrates, engineers, wardens) plus Citizen tokens and Edicts issued by those Units/offices. |
| **Support layers** | 1–2 Infrastructure engines (tax office / charter hall), Directives as policy one-shots, a small number of counter-punch Operations, Leader and Doctrine as strategy engines. |
| **Visual motifs** | Wax seals and brass stamps, ledgers, audit marks, writs, iron gates, stockades, census banners, gas-arc courtrooms, chimneys over ministries, tax barges, charter-stones, clock-tower hearts. |
| **Species flavor (secondary)** | Meritocratic multi-species civil service: humans (clerks, magistrates, assessors), dwarves (public works, wardens), elves (jurists, record-keepers), goblins (tax collectors, inspectors, bailiffs), constructs (heralds, bailiff-automata, clerk-engines), gargoyles (courthouse guardians). Species is flavor and occasional card flavor, never a deck requirement. |
| **Role in the table** | The **midrange tempo-tax** organization: pressures life and resources simultaneously through combat, Debt, and Edicts, punishes being attacked, and closes with officials rather than with burn or an impregnable wall. |

### 1.3 Strengths and weaknesses

**Strengths**
- **Dual-axis pressure:** attacks deal combat damage and generate Debt; Edicts force a comply-or-defy choice every opponent turn; opponents must pay resources (slowing development) or lose life/board.
- **Proactive control carried by Units:** Warrant pins key blockers so Government's officials attack past them; Edicts are enforced by surviving officials/offices; removal Directives are one-shots, not the plan.
- **Resilient wide/tall mix:** cheap officials and Muster tokens go wide; Magistrates, tax offices, Mandate sinks, and Leaders go tall; both scale with unit count.
- **Strong anti-aggro counter-punch:** Reprisal and attacked-trigger Debt make attacking into Government costly *without* creating a permanent prevention wall.
- **Flexible Doctrines/Leaders:** tax-aggression, civic muster, or chancery regulation are all viable; coalition partners can shift which axis is primary.
- **Coalition glue:** every faction can use Debt, Pin, tokens, Ward, Exert, Mandate, and Edict hooks; every faction can benefit from Government's tax/control package.

**Weaknesses**
- **Board-dependent:** removal and board wipes repeal issuer-linked Edicts and turn off the tax engine. Clocks start when officials survive, not from hand.
- **No ramp or capacity trick:** Government is the slowest "ramp" faction by design (no capacity gain, no extra processing); it relies on standard processing and a deep Unit count to hit capacity.
- **Pip-hungry and Exert-constrained:** Government cards lean on colored Government pips; Exert and Mandate abilities compete with attacking, so the faction must choose between board presence and administration each turn.
- **Must attack to close:** Government has limited unit-less reach; if it cannot attack (pinned/traded/stalled), its clock slows to Edicts and tax payoffs, which are deliberately modest.
- **Conditional durability:** Ward expires; Debt can be paid; Edicts can be defied and (at a cost) repealed; tax officials are fragile.
- **Self-anti-sync risk:** Its defensive tools (Reprisal, Ward) do not kill; if the set over-invests in defense it reverts to the legacy stall. Defense must always be cheaper than offense and point at a clock.
- **Vulnerable to irregular attacks:** Underworld's cheap removal, `lose_life` reach that bypasses Ward, and disruption; Military's superior combat formations; Industry's scaling; Commerce's ability to pay taxes and out-value.

### 1.4 Coalition offer and gain

Government must offer something valuable to every faction and gain something meaningful from every partner (Established coalition requirement). Detailed coalition concepts are in §5.5.

| Partner | Government offers (when Gov is primary or secondary) | Government gains from partner |
| --- | --- | --- |
| **Industry** | Tax/Debt clock, Edicts, Warrant pins to clear blockers, Ward survival, removal Directives, Citizen bodies to crew/trade | Capacity ramp, efficient wide/tall units, production tokens, extra processing → Government's tax engine gets funded and closes faster |
| **Military** | Taxation to fund war, Pins that remove key blockers, Edicts/conditional Ward defense, Citizen chaff to protect formations | Force projection, attack payoffs that convert Government's wide/cheap units into real damage, counter-punch discipline |
| **Commerce** | Enforcement (removal/pin), Edicts/tax collection layered on Commerce's Debt engine, durable bodies protecting fragile value engines | Card draw, resource conversion, Debt/life-value payoffs, ability to pay costs and leverage obligations |
| **Underworld** | Legitimacy/cover (durable tax offices, Edicts, Citizens, Ward), Warrant/removal to open lanes, established tax clock | Cheap tempo/disruption, evasion, `lose_life` reach that bypasses prevention, Operations and graveyard/archive tricks |

---

## 2. Desired core mechanics

### 2.1 Capability thesis: what Government must be *able* to do

Legacy Government had three structural failures (not tuning failures), visible in the balance spikes:
- **Persistent player Shield accumulates** (Civic Administration + Fortify/Levy/Public Works) while damage drains are absorbed by Shield, producing **29–31-turn mirrors with 19–25% deck-outs** and no way to break parity (`docs/balance-spikes/economy-and-ramp.md` §3.3/§4 D; `bot-and-mechanics.md` Shield probe).
- **Reactive-only kit:** most effects triggered "when attacked" or "when you deploy an Infrastructure"; when ignored, Government had no clock. Its board was nearly empty (0.40–0.96 units at turn 5; 1.2–3.6 combat damage per game) and its processing rate was the worst (0.60–0.66/turn) because its starter was 40% Units / 40% Operations.
- **Win condition mismatch:** Shield delayed losses but did not win; non-combat drain was small, Shield-absorbable, and concentrated in the same reactive triggers.

The reset must give Government **six capabilities** (structural, not numerical):

| Capability | Structural mechanism | Why it fixes the legacy failure |
| --- | --- | --- |
| **C1. Proactive clock from turn 2–3** | Units with **Assess** (attack → Debt), **Edicts** issued by officials/offices, and Exert-based **Requisition** (Mandate + Debt) | Clock exists even when the opponent refuses to attack Government |
| **C2. Bounded, unit-linked defense** | **Ward** (expires at start of your next turn) + counter-punch Reprisal; **no persistent Shield generation** | Removes stacking prevention; mirrors cannot accumulate a wall; forces combat resolution |
| **C3. Tax/law converts to board progress** | Warrant pins blockers; **Mandate** spent on tokens/buffs/pins; Edict defy penalties create Citizens/Mandate; Directives make Debt/tokens; tax payoffs draw cards / `lose_life` | Taxes are not just a resource tax — they open lanes and end games while adding units |
| **C4. Units are the engine** | 60%+ Unit decks; cheap officials carry keyword abilities and issue Edicts; **Exert** makes Units the cost currency; Infrastructure ≤4–5 cards | High Unit density fixes processing consistency and makes combat the main damage source |
| **C5. Counter-punch without passivity** | Reprisal only on a small set of Units/Leader; attacked triggers always pair Debt/Ward with unit buffs or damage | Government can punish an attack without being unplayable when ignored |
| **C6. Law is contestable** | Edicts are public, capped, linked to issuers (kill/trade the issuer to repeal), and have a **Repeal** action with a real cost | Opponents have decisions and counterplay every turn; no unanswerable lock |

### 2.2 Structural decision rules (Proposed)

1. **No persistent Shield on Government cards.** Government never prints `gain_shield`; it prints **Ward** (temporary) instead. Shield remains a core mechanic for one-shot/other-faction effects.
2. **Tax drain is not damage.** Government's tax/life-loss effects use `lose_life` (bypasses Ward/Shield); direct damage (`deal_damage_to_player`) is rare and reserved for actual combat-like burns. This stops prevention from blanking Government's clock. (Global content rule + lint.)
3. **Every defensive card must point at a clock.** A Government card that prevents damage or punishes an attack must also add Debt, issue an Edict, create a Unit/token, gain Mandate, or deal damage/`lose_life`. Pure defense is not printed.
4. **Debt is a real obligation.** At Start Phase, pay 1 primary-faction available resource per Debt; **each unpaid Debt causes 1 life loss** (then all Debt clears). No forgiveness. Government gets `debt_paid`/`debt_unpaid` trigger hooks.
5. **Edicts are public, issuer-linked, and capped.** At most one Edict of each name per subject, at most 3 Edicts per player; an Edict ends when its issuing permanent leaves the battlefield or when its subject pays its **Repeal** cost as a Development action. Issuer-less Edicts (from a Directive) last until repealed.
6. **Attack triggers are the primary trigger class.** Government's keyword triggers fire on *its own attacks* (`unit_attacks`) or on opponent attacks in a counter-punch form (`attacked`); Edicts and tax rolls fire at opponent turn start. Operations are optional (0–2 per pool), never required for interaction.
7. **Ward is one turn long, never rolled over.** Ward expires at the start of the warded player's next turn (or when a warded unit leaves play). No carry-over, no Shield-like bank.
8. **Exert is a real cost paid with Units.** Exerting commits a ready, uncommitted, unpinned friendly Unit; it cannot attack or block this turn and does not trigger attack/block abilities. Exert is available to any card, not just Government.
9. **Mandate is a public, generic influence counter.** It starts at 0, persists until spent, is gained/spent only when a card says so, and is never a faction resource; any faction may print "gain Mandate" / "pay Mandate" effects.

### 2.3 Build-around scorecard

| Primitive / layer | Government stance | Role in the faction |
| --- | --- | --- |
| **Units & combat** | **Core** | All clock, taxes, pins, tokens, Edicts, and most damage come from Units attacking/blocking/exerting. |
| **Processing** | **Core (standard)** | Process spare cheap officials for capacity; no extra processing or capacity ramp. Unit density makes 0.8–1.0 processing/turn consistent. |
| **Debt** | **Core** | Primary tax marker and clock; needs unpaid-Debt penalty + `debt_paid`/`debt_unpaid` hooks. |
| **Edicts (new)** | **Core** | Public obligations issued by officials/offices; comply-or-defy each opponent turn; issuer-linked; repealable. The "law made real" layer. |
| **Mandate (new)** | **Core (support)** | Banked influence from attacking/exerting/Edict defiance; spent on tokens, pins, Edicts, buffs. Gives slow turns banked value. |
| **Exert (new)** | **Core (cost)** | Commit a Unit as a cost for Development abilities (Requisition, taxes, tokens). Creates attack-vs-administer tension. |
| **Pin** | **Core (secondary)** | Warrant / Directives open attack lanes proactively; limited to power thresholds, temporary. |
| **Tokens** | **Core (support)** | Neutral 1/1 **Citizen** tokens via Muster, Edicts, Directives, Leader/Doctrine; count as Units, boost unit-forward density, fuel attack swarms. |
| **Ward (new)** | **Core (defense)** | Temporary prevention for player/unit; replaces persistent Shield; expires each cycle. |
| **Shield** | **Avoid on Government cards** | Existing core pool; not generated by Government. (Global retention/cap decided in core spike.) |
| **Directives** | **Core (policy)** | 1–2 per archetype: Raise the Surtax (Debt + token), Notice of Assessment (Edict + Mandate), Writ of Exile (exile + Debt), Census (draw/token). |
| **Infrastructure** | **Support** | 2–3 per faction pool: Tax Office / Charter Hall / maybe Archive. Force multipliers, not the engine. |
| **Operations** | **Optional support** | 1–2 traps per pool, counter-punch (Curfew: attacked → attacker gains Debt, attackers −1/−0); never required. |
| **Exile** | **Niche support** | One Directive (Writ of Exile: exile target opposing unit, its controller gains Debt) and optionally **Detain** (temporary exile-return) later; not a core loop. |
| **Blink** | **Do not use** | No reset Government loop needs blink; leave for coalition/other factions. |
| **Graveyard triggers** | **Do not use** | Government is not the graveyard faction; Underworld owns that space. |
| **Sacrifice** | **Do not use** | Not Government identity; avoid synergy creep with Underworld. |
| **Processed reclaim** | **Niche support (archetype C)** | "Archive Clerk" style unit reclaims a processed official (capacity paid) to re-deploy; reinforces processing-as-unit-reservoir without becoming a second engine. |
| **Continuous effects** | **Support** | Friendly-unit auras ("friendly units get +1/+0", "Citizen tokens get +1/+1"), Tax Office tax-roll triggers, Edict effects. |
| **Demand / comply-or-penalty (new)** | **Support** | Edicts and "pay or suffer" cards give opponents real decisions; deterministic pending-choice model. |
| **Replacement effects** | **Avoid** | No "damage can't be dealt" / prevention replacement; Ward handles prevention. |
| **Costs** | **Colored-pip heavy + Exert/Mandate** | Government cards use 2–3 Government pips at low MV; generic portions small; additional costs include Exert self/unit and Pay Mandate. No cost reduction mechanics beyond Debt. |

### 2.4 Mechanics Government builds around (and why)

- **Attack-triggered Debt (`Assess`)**: the cleanest way to make taxes unit-forward. It uses per-unit attack attribution + `add_debt`; it is proactive, scales with the number of attackers, and forces the opponent to answer the board (or pay). It also gives the opponent clear counterplay (remove attackers / block).
- **Edicts (public obligations)**: Government's unique *institutional* layer. A Unit or office issues an Edict on an opponent; each turn the subject either complies (pays) or defies (suffers the penalty); the Edict stays until its issuer dies or the subject pays to repeal it. This is **law as a board object** — unit-forward (kill the issuer to repeal), interactive every turn, and generic (any faction can issue Edicts like Blockade, Sanction, or Draft). It replaces passive "opponents can't do X" stax with a recurring, contestable decision.
- **Exert + Mandate (units as administrators)**: Exert lets a Unit pay a cost by committing instead of attacking; Mandate banks the value of that administration. Government's clerks can either attack (Assess/Warrant) or stay back to exert for taxes/Mandate/tokens — a real unit-level decision each turn. Mandate gives Government a non-Shield payoff to spend on more Units (Citizens), Pins, or Edicts.
- **Temporary defense (`Ward` + counter-punch `Reprisal`)**: defense that is real for one combat cycle, then gone. Combined with Reprisal's counter-punch Debt, attacking Government is a real decision with a real cost, not a stall.
- **Tokens (`Muster` / Citizen)**: the most unit-forward possible resource: they attack, block, carry auras, and are created by officials. They keep unit density high even when hand units are processed.
- **Destroy nothing; Pin instead (`Warrant`)**: Government's board control is carried by its Units and produces combat rather than replacing it. Pin already exists (temporary, stops attack/block, clears at controller's next Start Phase); a power threshold keeps it from locking big threats.
- **Policy one-shots (Directives)**: taxes/enforcement as one-shot tempo plays, so Government can impact the board without waiting for the opponent to act.

### 2.5 New primitives, actions, and rules support requested (clear list with priority)

The existing engine vocabulary is reference only; the items below are proposed new capabilities Government needs. Priority: **P1** = required for the core Government loop; **P2** = required for a proposed keyword/archetype or key payoff; **P3** = optional / defer.

#### A. New statuses / mechanics

| ID | Primitive | Priority | Definition / behavior | Why Government needs it |
| --- | --- | --- | --- | --- |
| **NP-1** | **Ward** (status + `gain_ward`) | **P1** | Temporary damage prevention on a player or friendly Unit. "You gain N Ward" / "target friendly Unit gains N Ward." Absorbs the next N damage (combat or effect) before life/toughness is reduced; **unused Ward expires at the start of the warded player's next turn** (a Unit's Ward also ends if it leaves the battlefield). Ward is separate from Shield, does not convert to Shield, and `lose_life` bypasses it. Public UI counter with "expires next turn" hint. | Replaces persistent Shield as Government's defense; structurally kills the Shield-stall loop; generic reusable mechanic any faction can reference. |
| **NP-2** | **Debt enforcement + payment events** | **P1** | Rule change to Debt collection: at Start Phase after refresh, pay 1 primary-faction available resource per Debt, up to available (unchanged); **each unpaid Debt causes its owner to lose 1 life** (bypasses Ward/Shield), then all Debt clears. Emit `debt_paid` (payer, amount) and `debt_unpaid` (payer, amount) trigger events. No forgiving. | Makes Debt a real clock instead of a 1–2 mana speed bump and enables "whenever an opponent pays Debt" payoffs. Must be decided globally because Commerce also uses Debt. |
| **NP-3** | **Edict** (player-attached public obligation) | **P1** | A named, public status attached to a player ("subject"), stored in that player's Edict row. Each Edict definition has **Comply** (cost the subject may pay) and **Defy** (penalty if they do not), plus a **Repeal** cost. At the start of the subject's turn (new **Edict step** in Start Phase), for each Edict the subject chooses Comply or Defy; the Edict remains. An Edict issued by a permanent **ends immediately if that issuer leaves the battlefield**; an Edict issued by a Directive/Operation persists until repealed. **Repeal:** during their Development Phase, a player may take the `repeal_edict` action to remove one Edict on themselves by paying its repeal cost. Caps: at most one Edict of each name per subject; at most 3 Edicts per player. New trigger events `edict_created`, `edict_complied`, `edict_defied`, `edict_repealed`. | Government's signature "law made real" layer: recurring, public, contestable, unit-linked (kill/counter the issuer, or pay repeal). Generic system any faction can use for Blockade/Sanction/Draft-style effects. |
| **NP-4** | **Mandate** (generic per-player counter + cost) | **P2** | Public per-player counter starting at 0; persists until spent (no refresh/decay by default). New ops `gain_mandate` / `spend_mandate` (or cost component `mandate`). Effects may say "Gain N Mandate" / "Pay N Mandate: ...". Mandate is not a faction resource and cannot pay normal resource costs unless a card says so. | Banked payoff for unit activity (attacks, Exert, Edict defiance); lets Government convert a wide board into tokens/pins/buffs/Edicts; gives slow turns value and a non-Shield sink. Generic: any faction can gain/spend it. |
| **NP-5** | **Exert** (new additional cost / action) | **P1** | "Exert [this unit / a friendly unit]" = commit a ready, uncommitted, unpinned friendly Unit as part of paying a cost; the Unit becomes committed, cannot attack or block until it readies next Start Phase, and exerting does not trigger attack/block abilities. Summoning sickness does not prevent exerting (it is not attacking). Used in Development and ability costs (`exert` field in cost/activation payload; UI picks the Unit; AI scores it). Emit `unit_exerted` trigger event. | Makes Units the action currency: Government can trade an attack for taxes/Mandate/tokens. Creates unit-level decisions, keeps play unit-forward, and is generic for any faction. |
| **NP-6** | **Demand (comply-or-penalty choice)** | **P2** | A closed-vocabulary choice primitive for non-Edict cards: "Target opponent chooses: pay N [resource/cost] or suffer [effect]." Opens a deterministic pending decision (`demand_choice`) at resolution (APNAP; bots pick deterministically by a documented heuristic). | Supports Edict-like one-shot taxes, counter-punch Operations ("unless they pay 1…"), and generic "pay or suffer" design without adding per-card scripts. |

#### B. New trigger events and attribution

| ID | Primitive | Priority | Definition / behavior | Why Government needs it |
| --- | --- | --- | --- | --- |
| **NP-7** | **`unit_attacks` / self-attacker attribution** | **P1** | An ability triggers only when **its own source Unit** is declared as an attacker (new trigger event `unit_attacks`, or `attack_declared` + `source_is_attacker` condition, with the attacker's instance id in context). | Assess and Warrant are attached to individual Units, not team-wide "when you attack" triggers. |
| **NP-8** | **`debt_paid` / `debt_unpaid` triggers** | **P2** | Events emitted during Debt collection with payer seat and amount; fired once per payer per Start Phase. | Collect keyword, Chief Assessor, Chartered Collector, and tax-payoff payoffs. |
| **NP-9** | **Opponent-turn-start tax trigger** (`opponent_turn_started` / `any_turn_started`) | **P2** | Ability fires at the start of each opponent's turn (active player as taxed subject); or once per turn cycle on the first opponent's turn. | Tax-roll Infrastructure/Units ("At the start of each opponent's turn, that player gains 1 Debt") and delayed Edict-like traps. |
| **NP-10** | **`edict_created` / `edict_complied` / `edict_defied` / `edict_repealed`** | **P2** | Events emitted by the Edict subsystem, with subject, issuer, and Edict name. | Payoffs and Edict-synergy cards ("Whenever an opponent defies an Edict, gain 1 Mandate"). |
| **NP-11** | **`unit_exerted`** | **P3** | Event emitted when a Unit is exerted as a cost. | Optional "whenever you exert" payoffs / telemetry. |
| **NP-12** | **Source-attributed combat damage / block events** (`unit_deals_combat_damage`, `unit_blocks`) | **P3** | Optional per-unit events for future payoffs. | Only if card concepts require "whenever this unit deals combat damage" or "blocks"; not needed for the core kit. |

#### C. Target filters, conditions, tokens, and actions

| ID | Primitive | Priority | Definition / behavior | Why Government needs it |
| --- | --- | --- | --- | --- |
| **NP-13** | **Parameterized target filter `power <= N`** | **P2** | `target_spec` supports a numeric stat filter resolved at target selection (e.g., `max_power: N`); `pin_unit` / other effects can use it. (Current restrictions are parameter-free ids; only `other` is registered.) | Warrant N needs a power threshold; also useful for "pin target opposing unit with power N or less" and "destroy target with power N or less." |
| **NP-14** | **Neutral `Citizen` token data** | **P1 (data)** | Shared 1/1 Unit token `citizen_token` with no abilities and no faction tag, usable by any faction/keyword. | Muster, Edicts, Directives, and Leaders create Citizens; keeps Muster generic. |
| **NP-15** | **Token/tag filters and Debt conditions** (`token`, `official` tag restriction, `defender_has_debt`, `subject_has_edict`) | **P3** | Target/aura filters for token-only buffs and simple conditions for Debt/Edict payoffs. | For "Citizen tokens get +1/+1", "if defending player has Debt", etc.; can be simplified initially. |
| **NP-16** | **Attack-muster token option** (`create_token` with `attacking: true`) | **P3** | Token created during an attack enters committed/attacking; does not trigger attack events unless stated. | Optional attack-muster ("…create a 1/1 Citizen token tapped and attacking") if playtests want even more swarm pressure; not required for the core kit. |
| **NP-17** | **Detain (temporary exile with scheduled return)** | **P3** | Exile a unit until the start of its controller's next turn (or until end of turn), with normal leave/enter handling; no Leader tax. | Optional law-enforcement removal that doesn't permanently remove; can be a Directive rather than a keyword. |
| **NP-18** | **Token promotion / deputize** | **P3** | Convert a friendly Citizen token into a larger defined token/official (e.g., "Promote a Citizen token: it becomes a 2/2 Bailiff with Warrant 1"). | Optional unit-forward upgrade for the Civic Works archetype; not needed for the first pass. |
| **NP-19** | **Repeal action (`repeal_edict`) + Edict choice pending decision** | **P1 (with NP-3)** | New Development action to remove an Edict by paying its repeal cost; new Start Phase pending decision for Comply/Defy (per Edict, deterministic order). | Required to operate the Edict subsystem in the validated action protocol. |
| **NP-20** | **Doctrine persistent triggered abilities** | **P3** | Allow a Doctrine's persistent effect to include triggered abilities (e.g., "Whenever an opponent pays Debt, draw a card"). | Not required for the three Doctrines in §5.2 (they use supported setup/aura persistent effects + activated ability); only if later Doctrines want passive triggers. |

#### D. Rules/tooling support (not content primitives)

| ID | Rule / support | Priority | Why |
| --- | --- | --- | --- |
| **NP-R1** | Start Phase ordering: Refresh → Debt collection (with unpaid life loss) → **Edict step (comply/defy each Edict in order)** → reset allowances/ready/pin clear → start triggers → (Ward expires at start of controller's turn). | **P1** | Deterministic sequencing for Ward expiry, Debt, Edicts, and existing triggers. |
| **NP-R2** | Content lint / rule: tax and drain text uses `lose_life` (bypasses Ward/Shield); damage text uses `deal_damage_to_player` (absorbed). | **P1** | Legacy Shield blanked drains because damage op was used; must not repeat. |
| **NP-R3** | Unit-density format rule: Units must be the strictly most numerous card type and ≥60% of the deck (≥24/40) in Standard and Solo Starter. | **P1 (designer confirm)** | Implements the reset brief; forces pool design and processing consistency. |
| **NP-R4** | Debt payment is automatic from refreshed primary-faction available resources (no optional underpay); unpaid remainder triggers life loss. | **P1** | Closes choice/edge cases and makes `debt_paid`/`debt_unpaid` deterministic. |
| **NP-R5** | Cost-model weights for `gain_ward`, `gain_mandate`/`spend_mandate`, `exert` cost, Edict issue/comply/defy/repeal, `debt_paid`/`unit_attacks` triggers; bot valuation of Ward, Debt/unpaid life, Pin, Mandate, Exert, Edicts; scenario probe cases for each keyword/Edict/Mandate/Exert; telemetry counters (Ward gained/absorbed/expired, Debt paid/unpaid life lost, Edict complied/defied/repealed, Mandate gained/spent, exertions, pin-lock turns, unit density, processing rate). | **P1 (implementation)** | Balance and bot evidence are invalid without pricing/valuation; legacy bot was Shield/Debt/Pin/token-blind. |

**Note on whether Edicts need a new card type or zone:** No. Edicts are player-attached statuses created by Units/Infrastructure/Directives/Leaders/Doctrines; they render in a public Edict row per player (a status display, not a card zone). Keeping the five established card types preserves the framework while still giving Government its signature "law" layer.

### 2.6 Explicit solutions to legacy problems

| Legacy problem | Structural solution in this spike |
| --- | --- |
| Persistent Shield accumulates; Shield absorbs drains; mirrors stall 29–32 turns and deck out | No persistent Shield on Government cards. **Ward** expires at start of your next turn (one-cycle defense). Tax drain uses `lose_life` (bypasses prevention). Mirrors must resolve through combat + Debt + Edicts + bounded Ward. |
| Reactive-only gameplay ("when attacked" / "when infra deployed"); weak when ignored | Clock is **proactive**: Assess triggers on Government's own attacks; Edicts force a choice every opponent turn; Requisition/Exert gains Mandate; Directives act immediately. Only 1–2 optional counter-punch cards remain reactive. |
| No proactive clock; low damage; board nearly empty | 60%+ Unit decks; cheap 1–3 cost officials; Magistrate/Charter auras; Warrant opens lanes; Debt unpaid life loss + Edicts + Mandate sinks provide a second, non-combat clock. |
| Worst processing rate (0.60–0.66/turn) | Unit density (≥24–26 of 40); draw/reclaim via Collect/Census/Archive; spare cheap Units are the processing currency. Target ≥0.8–1.0 processing/turn. |
| Control reduced to "restrictive" | Control is carried by attacking Units (Warrant pins), by Edicts that give the opponent a comply-or-defy choice, and by Debt that forces pay-or-lose-life. No stax/lock effects, no "can't play" rules. |

---

## 3. Keywords as generic combinations

**Design rule (Established by reset brief):** keywords are named, parameterized **combinations of core mechanics** (including the new mechanics requested in §2.5). They live in a **shared, generation-level keyword library with no faction owner**. Any card from any faction may reference any keyword. Government is the initial flagship user of the five below, not their owner. The legacy "3 keywords per faction" ownership is deliberately retired; keyword data should use generic tags (e.g., `["keyword","gen01"]`), not faction tags.

All five primary templates use the standard `{amount}` parameter and are priced by the deterministic cost model. Trigger events and mechanics in **bold** are new requests from §2.5.

### K-1. Assess N

> **Assess N** *(Whenever this unit attacks, each opponent gains N Debt.)*

| Field | Detail |
| --- | --- |
| **Mechanic combination** | **`unit_attacks` self-attacker attribution (NP-7)** + **Debt** (`add_debt` to each opponent) |
| **Template sketch** | Triggered, `unit_attacks`, self-source; effect `add_debt` amount `{amount}`, scope `each opponent` |
| **Parameter range** | N = 1–3 |
| **Government carriers** | Tax Assessor (tier 1), Revenue Assessor (tier 2), High Bailiff-style tier 3 |
| **Generic use** | Any faction can print an attacker that taxes the opponent; Military attackers, Industry foremen, Commerce collectors, Underworld extortionists all fit |
| **Pacing/risk** | Proactive clock that scales with number of attackers; no immediate damage, so opponent gets a turn to pay (or lose life if Debt > primary capacity). Watch FFA: "each opponent" multiplies; test 5–6p and consider "defending player" variant (GOV-Q10). |

### K-2. Warrant N

> **Warrant N** *(Whenever this unit attacks, you may pin target opposing unit with power N or less.)*

| Field | Detail |
| --- | --- |
| **Mechanic combination** | **`unit_attacks` attribution (NP-7)** + **Pin** (`pin_unit`) + **parameterized filter `power <= N` (NP-13)** |
| **Template sketch** | Triggered, `unit_attacks`; effect `pin_unit`, target `opposing_unit` optional (max 1), filter `power <= {amount}` |
| **Parameter range** | N = 1–3 |
| **Government carriers** | Bailiff (tier 1), Warrant Officer/Magistrate (tier 2), Chief Bailiff (tier 3) |
| **Generic use** | Any faction can have an attacker that temporarily restrains a blocker/attacker; reads naturally as tactical restraint |
| **Pacing/risk** | Opens attack lanes and lowers board stalls (pin reaches through blockers). **Pin-lock risk:** repeated pinning of the same key unit each turn; mitigate with power threshold, optional (`you may`), attacking requirement (pin ends if attacker dies). Track pin-lock turns (GOV-Q8). |

### K-3. Reprisal N

> **Reprisal N** *(When you are attacked, the attacking player gains N Debt and you gain N Ward.)*

| Field | Detail |
| --- | --- |
| **Mechanic combination** | Defensive **`attacked` trigger** + **Debt** (`add_debt` to attacking player) + **Ward (NP-1)** |
| **Template sketch** | Triggered, `attacked`; effects `add_debt` amount `{amount}` target `active_player`/attacking player, and `gain_ward` amount `{amount}` (source controller) |
| **Parameter range** | N = 1–2 |
| **Government carriers** | Reprisal Warden / Tax Collector variant (tier 1–2), High Bailiff (tier 3) |
| **Generic use** | Any faction can use a defensive tax+ward keyword; not tied to Shield or Government |
| **Pacing/risk** | Replaces legacy Levy (persistent Shield → stall). Ward expires at start of your next turn, so it protects the current combat only; attacker's Debt makes attacking cost future resources/life. "Attacking player" means tax triggers once per attacking player, not per attacker; test swarm attacks. |

### K-4. Muster N

> **Muster N** *(When this unit enters the battlefield, create N 1/1 Citizen tokens.)*

| Field | Detail |
| --- | --- |
| **Mechanic combination** | **Enter-the-battlefield trigger** (`unit_deployed`, self) + **token creation** (`create_token`, **neutral Citizen token NP-14**) |
| **Template sketch** | Triggered, `unit_deployed` (self, once); effect `create_token` count `{amount}`, token `citizen_token` |
| **Parameter range** | N = 1–2 |
| **Government carriers** | Enrollment Clerk (tier 1), Census Taker (tier 2), Civic Engineer (tier 2/3) |
| **Generic use** | Any faction can create Citizens on deploy; tokens are neutral and reusable |
| **Pacing/risk** | Unit-forward board expansion; fuels attack swarms and auras. Token floods can slow combat if too many blockers; keep tokens 1/1 vanilla and do not print mass token anthems too cheaply. Existing `destroyed_nontoken` anti-loop precedent applies to any token payoffs. |

### K-5. Requisition N

> **Requisition N** *(Development: Exert this unit: Gain N Mandate. Each opponent gains 1 Debt. Once each turn.)*

| Field | Detail |
| --- | --- |
| **Mechanic combination** | **Exert (NP-5, new additional cost)** + **Mandate (NP-4, new counter)** + **Debt** (`add_debt` to each opponent) + activated Development timing / once-per-turn |
| **Template sketch** | Activated, timing `development`, `once_per_turn: true`, cost = exert self (no resource cost); effects `gain_mandate` amount `{amount}` + `add_debt` 1 each opponent |
| **Parameter range** | N = 1–2 (N=2 on higher-cost/lower-stat officials) |
| **Government carriers** | Requisition Clerk (tier 1), Surtax Clerk / Tax Assessor variant (tier 2), Civic Steward (tier 3) |
| **Generic use** | Any faction can have a Unit that exerts for influence and taxes; "exert for a resource/counter" is a generic unit-economy pattern |
| **Pacing/risk** | Creates a real choice each turn: attack with the Unit or exert it for Mandate + Debt. Because it costs an attacker, it adds clock without adding free damage; Mandate must have defined sinks (tokens/pins/Edicts/buffs). Watch loops with untap/ready-extra effects (none planned, but future extra-ready effects must not let one Unit exert twice in a turn without paying). |

### Alternate/swap keyword: Collect N

> **Collect N** *(Whenever an opponent pays one or more Debt, you gain N Ward and draw a card. Once each turn.)*

| Field | Detail |
| --- | --- |
| **Mechanic combination** | **`debt_paid` trigger (NP-8)** + **Ward (NP-1)** + card draw + once-per-turn limit |
| **Template sketch** | Triggered, `debt_paid` (opponent payer, once per payment event); effects `gain_ward` `{amount}` + `draw_cards` 1; `once_per_turn: true` |
| **Use** | Use if the designer wants a Debt-payment engine keyword; swap it in for Requisition or keep it as a single card's text if the fifth keyword slot is tight. |
| **Pacing/risk** | Converts tax payments into card flow so Government doesn't run out of units; cap "once each turn" prevents FFA multi-opponent draw bursts. |

**Keyword set summary:** Government's initial flagship kit uses **Assess, Warrant, Reprisal, Muster, Requisition**; **Collect** is the recommended alternate/substitute if Debt-payment payoff needs a dedicated engine keyword. All are generic combinations; list them in `keywords.json` with generic tags and no faction ownership. Stretch keyword candidates if later needed (not part of the initial five): **Decree N** (enter/attack + issue a named Edict — requires embedding an Edict definition in the keyword, so prefer card text over keyword), **Detain N** (attack/enter + temporary exile), **Archive N** (enter + reclaim processed Unit). Keep the initial library to five or fewer.

---

## 4. Deck and unit-forward / pacing fit

### 4.1 Deck composition and unit density

| Format | Target skeleton | Units | Notes |
| --- | --- | --- | --- |
| **Standard 40** | 26 Units / 4 Infrastructure / 6 Directives / 4 Operations | **26/40 = 65%** | Units strictly most numerous. A legal tier split example: tier_1 20 (14 U + 4 D + 2 O), tier_2 12 (6 U + 2 I + 2 D + 2 O), tier_3 8 (6 U + 2 I). |
| **Standard alternate (low-Operation)** | 28 Units / 4 Infrastructure / 6 Directives / 2 Operations | **28/40 = 70%** | For players who dislike traps; still comfortably unit-majority. |
| **Solo Starter 40** (tier_1 only, 8×5 cards) | 3 Unit cards + 1 Infrastructure + 1 Directive | **24/40 = 60%** | e.g., Tax Assessor (Assess 1), Bailiff (Warrant 2), Requisition Clerk (Requisition 1) or Enrollment Clerk (Muster 1), Treasury Office (Infrastructure), Raise the Surtax (Directive). Avoids relying on Operations. |

**Proposed format rule (designer confirmation, GOV-Q6):** in Standard and Solo Starter, **Units must be the strictly most numerous card type and at least 60% of the deck (≥24 of 40)**. This encodes the reset brief and forces every faction's pool to supply enough Units. Government's mono pool should be at least **12 Units / 3 Infrastructure / 3 Directives / 2 Operations** (20 cards) so a 26–28 Unit deck is buildable with max-4 copies.

### 4.2 Curve, unit roles, and processing

- **Curve (Standard):** low, aggressive-to-mid: ~10–12 one-to-two-cost Units, ~8–10 three-cost Units, ~6–8 four-to-five-cost Units (including top-end "Department" officials). Cheap officials carry Assess/Warrant/Muster/Requisition; expensive ones carry auras, Edict issuance, Mandate sinks, or tax payoffs.
- **Unit roles:** (1) **Enforcers** (Assess/Warrant attackers, 1–3 cost); (2) **Clerks** (Muster/Requisition/Exert engines); (3) **Magistrates** (team auras, pump, payoffs); (4) **Wardens/Engineers** (defense/Edict/Infrastructure synergy); (5) **Department heads** (Leader-like units at 4–5 cost).
- **Processing role:** Government processes **spare cheap officials** (a second copy of a 1–2 cost attacker is usually worth more as +1 capacity than as a marginal body). With 26 Units in 40 cards and at least ~4–6 cards drawn per turn-cycle (natural draw + Collect/Census), the hand should contain 1+ spare Unit most turns. Target **processing rate ≥0.8–1.0 per own turn** (legacy 0.60–0.66), with no extra-processing cards needed.
- **No ramp package:** Government has no `gain_resource_capacity` (generic or colored) and no `extra_processing`; capacity comes from standard processing only. Its edge is tempo/tax/law, not mana.
- **Card flow without becoming Commerce:** modest draw from Collect (once/turn), Census-style Directives, and Archive reclaim; not repeatable draw engines on every card. Target 1–2 dedicated draw/tax-payoff cards per pool.
- **Exert vs attack tension:** every Unit with an Exert ability (Requisition, tax clerks) creates a per-turn choice; deck should not have so many Exert abilities that attacking becomes rare. Keep Exert abilities on ~1/3 of Units and on non-attack-critical bodies; attackers with Assess/Warrant should usually not also be the best Exert users (unless the card is designed around the choice).

### 4.3 Win conditions and clock

1. **Enforcement close (default):** 2–4 officials attack from turn 2–3 onward; Assess adds 2–5 Debt per combat, Warrant removes the best blocker, Edicts tax each turn, and combat damage + unpaid Debt life loss + counter-punch Reprisal finish by turns 8–12.
2. **Tax-roll inevitability (control-midrange):** Tax Office / Chartered Collector / Edict issuers accumulate Debt and Edict pressure each cycle while Government blocks/trades with Ward and pins key threats; Mandate buys tokens/pins; `lose_life` tax payoffs close around turns 10–14.
3. **Civic Muster (go-wide):** Muster units + Doctrine tokens + Citizen anthems + Mandate sinks attack with 3+ units; Reprisal punishes counterattacks; a "tax per attacker"/"if you attacked with 3+" payoff converts the swarm into Debt/life loss.

**Interaction balance:** ~6–8 non-Unit interaction cards (Warrant pins via Units and Edicts count as interaction; 2–3 removal Directives, 1–2 attacked Operations). At least half of the interaction must be **proactive** (played on Government's turn, issued via Edicts, or carried by attacking Units). Operations never required.

### 4.4 Pacing targets and guardrails (Proposed; measured post-implementation)

| Metric | Legacy Government symptom | Reset target |
| --- | --- | --- |
| 1v1 game length (Government games) | 14–16 turns overall; Government mirrors 29.5–31.4 turns | Mean **10–14 turns** (slightly faster than legacy baseline); Government mirror **≤16 turns**, no outlier tail |
| Deck-outs (all Government games / mirrors) | Mirrors 19–25% | **<2%** overall, **0%** mirrors; hard flag if >5% |
| Units on battlefield at start of own turn 5 | 0.40–0.96 | **≥2.0** |
| Combat damage share of Government damage dealt | ~7–20% (most damage was non-combat) | **≥50%**; non-combat `lose_life` is secondary |
| Processing rate | 0.60–0.66/turn | **≥0.8/turn** |
| Ward absorbed / expired unused | n/a (Shield absorbed 25–30% of incoming, persisted) | Track Ward gained/absorbed/expired; unused expiry is healthy; investigate if prevention carried across turns rises |
| Debt paid vs unpaid life loss | Debt ~0–2/game, ~100% paid, 0 foregone | Meaningful Debt pressure (≥2 Debt/game average applied), nontrivial unpaid-life-loss in a minority of games; no infinite stall |
| Edicts | n/a | Track issued/complied/defied/repealed; aim for most Edicts to see at least one comply-or-defy and be repealed/ended within 1–2 turns; flag if an Edict sits unresolved >3 turns |
| Mandate | n/a | Track gained/spent; flag hoarding (unspent >8) as a sign sinks are too weak |
| Pin-lock | n/a | Track consecutive turns a single opposing Unit stays pinned; flag if ≥3 under one attacker |

**Bot/tooling requirements (Implementation choice, important for valid evidence):** legacy Government data was distorted because the bot ignored Shield, Debt, Pin, tokens, etc. Before balance conclusions are drawn, the heuristic bot must value: Ward (like life for lethal/damage math), Debt and unpaid-Debt life loss, Edicts (comply/defy/repeal choices scored by cost vs penalty), Mandate and its sinks, Exert opportunity cost (attacking vs exerting), Pin targets by threat, and token count. Telemetry should record everything in the table above plus `unit_attacks`/Assess triggers and unit-density/processing stats per game.

---

## 5. Leaders, Doctrines, and archetype shells

All names, costs, stat lines, and numbers below are **Proposed** placeholders for the reset; they illustrate mechanics and strategy space, not final content. Costs assume the existing deterministic cost model/tier framework and must be regenerated through the equivalent of `tools/card_cost.py` once new primitives are priced. Leader redeployment tax remains **+2 generic** (P-07, Accepted). Leader and Doctrine are primary-faction only and freely combinable within Government (U-03 baseline assumption).

### 5.1 Leader concepts (choose 3 for the reset pool; 2–3 expected)

#### L-1. The Chief Assessor — *Enforcement / tax-aggro*
- **Unit:** Leader, cost ~4 (e.g., 1 generic + 3 Government), 3/3 or 2/4.
- **Rules sketch (Proposed):**
  - "Whenever you attack, the defending player gains 2 Debt."
  - "Whenever an opponent pays one or more Debt, that player loses 1 life and you draw a card (once each turn)."
- **Why it defines a strategy:** Turns every attack into taxes and every tax payment into damage + card flow. Encourages attacking with multiple Units and protecting the Leader as a tax engine.
- **Engine needs:** `debt_paid` trigger (NP-8); otherwise existing attack trigger + Debt.
- **Weakness:** fragile body; if removed, tax acceleration stops.

#### L-2. The Master of Works — *Civic muster / public works*
- **Unit:** Leader, cost ~4–5 (e.g., 2 generic + 3 Government), 2/4.
- **Rules sketch (Proposed):**
  - "When you deploy this Leader, create two 1/1 Citizen tokens."
  - "Friendly unit tokens get +1/+1."
  - "Pay 2 Mandate: Create a 1/1 Citizen token."
- **Why it defines a strategy:** Go-wide tokens + civic anthems + a Mandate sink that makes every attack/exertion become more bodies; wants Muster units, token Directives, and the Civic Muster Charter Doctrine.
- **Engine needs:** token-restricted aura/filter (NP-15), Mandate (NP-4).
- **Weakness:** vulnerable to mass damage/ping; tokens are 1/1 before anthem; needs critical mass of Units.

#### L-3. The Keeper of the Rolls — *Chancery / regulation control*
- **Unit:** Leader, cost ~4 (e.g., 1 generic + 3 Government), 2/4.
- **Rules sketch (Proposed):**
  - "Whenever an opponent pays one or more Debt, draw a card and gain 1 Mandate (once each turn)."
  - "Development: Pay 2 Mandate: Pin target opposing unit with power 3 or less (once each turn)."
- **Why it defines a strategy:** Card flow + repeatable proactive Pin funded by tax collection; slower, control-midrange, closes with a few large officials/Department units or Edict inevitability.
- **Engine needs:** `debt_paid` trigger (NP-8), Mandate (NP-4), `power <= N` filter (NP-13).
- **Weakness:** low pressure; if the opponent ignores Debt and races, the Leader relies on Reprisal/Ward and can be outrun.

### 5.2 Doctrine concepts (choose 3; each has persistent effect + once-per-turn Development activation)

#### D-1. Revenue Mandate — *Tax enforcement*
- **Persistent effect (Proposed):** "Friendly units get +1/+0."
- **Activated (Development, once/turn, ~1 generic + 2 Government):** "Issue a **Tax Lien** Edict on each opponent." (**Tax Lien:** Comply — pay 1 primary-faction resource; Defy — lose 2 life and gain 1 Debt; Repeal — pay 2 generic during your Development Phase.)
- **Strategy:** Aggressive tax: the attack aura makes every cheap Assessor/Bailiff a credible threat while the activation places a recurring comply-or-defy obligation that drains life/resources or forces repeal spending.
- **Why distinct:** The only Government Doctrine that pumps power and issues Edicts every turn; pairs with Chief Assessor and the Enforcement archetype.

#### D-2. Civic Muster Charter — *Civic muster*
- **Persistent effect (Proposed):** "Friendly units get +0/+1."
- **Activated (Development, once/turn, ~2 Government):** "Create two 1/1 Citizen tokens."
- **Strategy:** Go wide and survive: +0/+1 makes Citizens and cheap officials trade up/block profitably; the activation adds two units every turn (unit-forward). Pairs with Master of Works and Muster cards.
- **Why distinct:** Token/board engine; no direct tax. Wins by attack swarm + taxation from attack triggers.

#### D-3. Chancery of Records — *Regulation and card flow*
- **Persistent effect (Proposed):** "At setup, draw 1 card and create a 1/1 Citizen token."
- **Activated (Development, once/turn, ~1 generic + 2 Government):** "Pin target opposing unit with power 3 or less. Gain 2 Mandate."
- **Strategy:** Tempo/control engine: card advantage + a Citizen to attack/process/exert; repeatable pin + Mandate fuels Pay-Mandate sinks and opens lanes. Pairs with Keeper of the Rolls and the Chancery archetype.
- **Why distinct:** Card-flow + regulation; slower, rewards protecting the engine and using Archive/Collect.

*(If the core spike wants Doctrines with persistent triggered abilities — NP-20 — D-1 could instead say "Whenever an opponent pays Debt, that player loses 1 life"; the current design keeps triggers on Units/Leaders.)*

### 5.3 Archetype shells and illustrative card concepts

**Archetype A — Enforcement (Tax Raiders).** Fastest Government shell. Units with Assess, Warrant, and Requisition attack early or exert for Mandate; Directives raise levies and issue Tax Liens; Operations are optional counter-punch traps. Leader: Chief Assessor; Doctrine: Revenue Mandate. Target win turns: 8–12. Weakness: removal-heavy opponents, big blockers above Warrant thresholds.

**Archetype B — Civic Works (Muster).** Go-wide token/official swarm. Muster Units, token Directives, Citizen anthems, and Mandate sinks create a board; +power/toughness auras and "attack with 3+" payoffs convert width into Debt and damage. Leader: Master of Works; Doctrine: Civic Muster Charter. Target win turns: 10–14. Weakness: mass damage/ping, evasive tall threats.

**Archetype C — Chancery (Regulation & Records).** Slower midrange-control using Warrants, Edicts (Tax Lien / Census Writ), tax-roll Infrastructure/Units, Collect/Archive for card flow and re-deploying processed officials, and a top-end of Department officials. Leader: Keeper of the Rolls; Doctrine: Chancery of Records. Target win turns: 11–15. Weakness: must not fall into pure defense; punishes slow opponents but can be run over by fast aggro if Ward/Reprisal timing is off.

**Illustrative card concepts (Proposed; not final content):**

| Concept | Type / tier (sketch) | Cost (sketch) | Rules sketch | Mechanics |
| --- | --- | --- | --- | --- |
| **Tax Assessor** | Unit / tier_1 | 1g + 1G, 2/1 | "Assess 1" | K-1; early attacker/taxer; process spare copies |
| **Bailiff** | Unit / tier_1 | 1g + 1G, 2/2 | "Warrant 2" | K-2; opens lanes vs 2-power blockers |
| **Roster Clerk / Requisition Clerk** | Unit / tier_1 | 1G, 1/2 | "Requisition 1" | K-5; Exert for Mandate + tax |
| **Enrollment Clerk** | Unit / tier_1 | 1G, 1/1 | "Muster 1" | K-4; creates 1/1 Citizen on entry; body for processing or chump |
| **Treasury Office** | Infrastructure / tier_2 | 2G | "At the start of each opponent's turn, that player gains 1 Debt and you gain 1 Mandate." | NP-9 tax roll; proactive clock + Mandate; protect with Ward/Reprisal |
| **Raise the Surtax** | Directive / tier_1–2 | 1G | "Each opponent gains 2 Debt. You create a 1/1 Citizen token." | Debt + token; proactive policy one-shot |
| **Notice of Assessment** | Directive / tier_2 | 1g + 1G | "Issue a Tax Lien Edict on target opponent. Gain 1 Mandate." | Edict + Mandate; one-shot law |
| **Magistrate** | Unit / tier_2 | 2g + 2G, 2/3 | "Whenever you attack, attacking friendly units get +1/+0 until end of turn." | Team pump; converts wide board into combat clock |
| **Civic Engineer** | Unit / tier_2 | 2G, 2/2 | "Whenever you deploy an Infrastructure, create a 1/1 Citizen token." | Infrastructure support; unit-forward token generator |
| **Chartered Collector** | Unit / tier_2 | 2g + 1G, 2/2 | "Collect 1" (alternate keyword) or "Whenever an opponent pays Debt, gain 1 Mandate and draw a card (once each turn)." | Tax-payment engine |
| **Writ of Exile** | Directive / tier_3 | 2G | "Exile target opposing unit. Its controller gains 2 Debt." | Exile removal with tax; bypasses destruction/graveyard; one-of answer |
| **Census** | Directive / tier_2 | 1g + 1G | "Draw 2 cards. You may create a 1/1 Citizen token." | Card flow + unit; feeds processing |
| **Curfew** | Operation / tier_1–2 | 1G | "When you are attacked, the attacking player gains 2 Debt and attacking units get -1/-0 until end of turn." | Optional counter-punch trap; no Shield |
| **Archive Clerk** | Unit / tier_2 | 1g + 2G, 1/2 | "When this unit enters, you may reclaim a processed Unit card you control to your hand." | Processed reclaim; supports processing-as-reservoir archetype C |
| **Charter Hall** | Infrastructure / tier_3 | 3G | "Friendly unit tokens get +1/+1." | Token anthem; pairs with Muster/Doctrine |

*(Costs above are rough sketches; all must be priced through the cost model and tiers. Illustrative cards are deliberately mono-faction and exclude dual-faction cards, which belong to the coalition layer. Edict definitions: **Tax Lien** — Comply: pay 1 primary-faction resource; Defy: lose 2 life and gain 1 Debt; Repeal: 2 generic. **Census Writ** — Comply: pay 1 generic; Defy: the issuer creates a 1/1 Citizen token and gains 1 Mandate; Repeal: 2 generic.)*

### 5.4 Leader / Doctrine combinations

All 9 Leader × Doctrine pairs are legal by default (Proposed baseline), but they fall into three named shells:
- **Enforcement tempo:** Chief Assessor or Keeper + Revenue Mandate (fastest taxes + Edicts).
- **Civic swarm:** Master of Works + Civic Muster Charter (widest board + Mandate Citizen sink).
- **Chancery grind:** Keeper + Chancery of Records or Chief Assessor + Chancery (card-flow control + Mandate pins).

### 5.5 Coalition value and dual-faction concepts

Ordered coalitions (Established framework: primary/secondary, max two factions, Leader/Doctrine primary-only, dual-faction cards optional integration, primary identity stays dominant).

| Partner | Government as **primary** | Government as **secondary** | Dual-faction concept (Proposed) |
| --- | --- | --- | --- |
| **Industry** | *State-directed industry:* Gov tax clock + Edicts + Industry capacity/tokens; public works fund factories. Gov gains ramp/efficient bodies; Industry gains tax/removal/pins. | *State-directed industrial organization:* Industry's productive board gets Gov taxes, Edicts, pins, and Ward to close games; Gov supplies the clock to convert production into victory. | **Ministry of Works** (Gov+Ind Infrastructure/Unit: Edict/public-works or token payoff on Infrastructure/attack) |
| **Military** | *Government-led security apparatus:* Gov taxes/pins/Edicts, Military formations finish; Gov gains combat reach/team power; Military gains funding and blocker removal. | *State military:* Military attacks backed by Government tax revenue, Warrant pin access, Edicts, and Reprisal counter-punch; Gov gives durability and resource pressure. | **Warrant Squad** (Gov+Mil Unit: Assess/Warrant + attack pump or formation-like synergy) |
| **Commerce** | *Chartered commercial institution:* Gov enforces/collects, Commerce turns obligations into value and card flow; Gov gains draw/leverage; Commerce gains durable protection and enforcement. | *State-managed economy:* Commerce Debt/trade engines plus Government's Collect payoffs, Edicts, and removal; Gov makes Commerce's Debt stick and adds a tax clock. | **Chartered Treasury** (Gov+Com Unit/Infrastructure: Tax Lien + Debt/draw payoff) |
| **Underworld** | *Covert state network:* Gov provides official cover, Edicts, taxes, and wardens; Underworld adds cheap disruption, `lose_life` reach, Operations. Gov gains tempo/evasion answers; Underworld gains durability and a clock. | *Captured or corrupted institutions:* Underworld uses Gov offices/tokens/tax rolls; Gov supplies tax pressure and protection against removal; Underworld converts Debt and pinned units into leverage. | **Black Ledger** (Gov+Und Unit: Assess/Collect + Underworld disruption/drain) |

**Coalition design note:** Government's generic keywords and primitives (Assess, Warrant, Reprisal, Muster, Requisition, Ward, Mandate, Exert, Edicts) are intentionally usable by other factions, so coalition payoffs can be built from shared mechanics rather than faction-locked text.

---

## 6. Weaknesses, counterplay, risks, complexity budget

### 6.1 Counterplay by opponent and by matchup

- **Remove the tax collectors / issuers:** Government's clock lives on fragile officials; killing an issuer repeals its Edicts. Cheap removal or combat trades against Assessors/Bailiffs slow the clock sharply; the tax-roll Infrastructure and Mandate sinks are the resilient backup, and they are deliberately less efficient.
- **Comply, defy, or repeal Edicts:** Each Edict is a per-turn decision. Paying comply costs taxes tempo, defying pays life/Debt or grants Citizens/Mandate, and paying the repeal cost removes the obligation (but costs development tempo). This is intended counterplay.
- **Pay the Debt:** Debt is payable from primary-faction resources; an opponent with open capacity can pay 3–4 Debt and deny minor life loss, trading tempo for survival. Decks that hoard primary capacity or avoid spending early blunt Debt; decks that tap out pay life.
- **Go over the top:** Large blockers above Warrant thresholds and high-toughness threats are hard for Government to pin/remove efficiently; it must spend Directives or team-buffs to trade.
- **Don't attack into Reprisal:** Opponents can hold back and race elsewhere; Reprisal only triggers when attacked. This is why Government's proactive Assess/Edict/Requisition clock must be the main plan.
- **Stall Exert choices:** forcing Government to use Units as blockers or pinning its clerks reduces Mandate/Requisition output.
- **Matchup notes:**
  - **vs Industry:** Industry out-ramps and out-scales; Government must tax early, issue Edicts, and pin/remove key production units; Industry's wide tokens trade with Citizens.
  - **vs Military:** Military's combat buffs and counter-punch beat small officials; Government's Reprisal/Ward, Warrants, and Edicts are key; monitor matchup band.
  - **vs Commerce:** Commerce can pay Debt easily and out-draw; Government must use removal/pins on Commerce's value units and make Debt/Edicts exceed available resources; conversely Government's Collect punishes Commerce's Debt plans.
  - **vs Underworld:** Underworld's `lose_life` reach and cheap removal bypass Ward and snipe officials; Government's removal/exile Directives, Edicts, and wide tokens help stabilize; avoid making Underworld the only Ward/Shield-counter (tax uses `lose_life` for everyone).

### 6.2 Loops, exploits, and guardrails

| Risk | Why it could happen | Guardrail (Proposed) |
| --- | --- | --- |
| **Pin-lock** | Multiple Warrant attackers repeatedly pin the same key Unit; old pin clears at controller's next Start Phase, but reapplying each turn keeps it neutralized | Warrant is power-threshold and optional (`you may`); attacker must survive and attack; track consecutive pin turns; if oppressive, add "until end of turn" pin variant or once-per-turn-per-target restriction |
| **Edict stacking / lock** | Issuing multiple Tax Liens/Census Writs or re-issuing the same name to refresh | At most one Edict of each name per subject; at most 3 Edicts per player; issuer-linked (killing issuer repeals); repeal cost always available |
| **Edict + token snowball (Census Writ)** | Opponent defies Census Writ to avoid paying 1, creating 1/1 Citizen + 1 Mandate each turn | Defy penalty is modest and gives the opponent a choice; cap one Census Writ per player; test defying vs complying rates |
| **Mandate hoarding / burst** | Slow Government banks Mandate for many turns, then converts to a huge token/pin/damage turn | Mandate amounts small (1–2 per trigger); sinks priced in multiples (2–4); monitor unspent Mandate; consider cap (e.g., 10) only if needed |
| **Exert + extra-ready loops** | Future effects that ready Units could let one Unit exert repeatedly for repeated Requisition/Mandate | `once_per_turn` on Requisition abilities; track exerted/used per turn; no zero-cost ready-all effects in Government |
| **Debt payment draw loop** | Collect + multiple small Debt payments (FFA, multi-opponent) triggers multiple draws | `once_per_turn` on Collect; cap Debt triggers per turn cycle; test FFA 5–6p |
| **Assess FFA multiplication** | "Each opponent gains N Debt" × 5 opponents × 3 attackers can spike | Test 5–6p; if needed switch Assess template to "the defending player gains N Debt" (GOV-Q10) |
| **Token/blink/recur loops** | Muster on enter + future blink/return effects could generate repeated tokens; sacrifice synergies with Underworld | Cost the enter trigger properly; no zero-cost blink in Government; use existing `once_per_turn`/`another_card`-style limiters; tokens vanish on leave |
| **Unpaid-Debt burst kills** | Debt exceeding capacity converts to life loss; stacked Assess + tax payoffs could produce large unavoidable life loss | Debt applied gradually (after attacks); per-card Debt amounts 1–2; opponent can block/remove attackers; cap single-turn Debt gain only if simulation shows non-interactive kills |
| **Ward stacking resets** | Two Levies + Ward card in one cycle can absorb a lot in a single turn | Ward caps naturally at one turn; tune amounts (N=1–2); monitor average prevented per turn |
| **Opponent ignores Government** | If taxes are too weak, opponents race and ignore the board | Ensure Assess Debt + unpaid penalty + Edicts create real clock; benchmark goldfish damage/clock targets |
| **Opponent never attacks** | Reprisal/counter-punch Operations never trigger | Core clock must be Assess/Requisition/Edicts/attacks; attacked cards are supplementary |

### 6.3 Complexity budget

- **New mechanics/primitives:** 5 substantive new mechanics (**Ward**, **Edict**, **Mandate**, **Exert**, **Demand**) + a shared neutral token (**Citizen**) + new events/filters (`unit_attacks`, `debt_paid`/`debt_unpaid`, `opponent_turn_started`, `edict_*`, `unit_exerted`, `power <= N`, token/tag filters). Deferrables: Detain, token promotion, attack-muster, Doctrine persistent triggers.
- **New zones/card types:** none. Edicts are public player-attached statuses displayed in a per-player Edict row; Mandate is a per-player counter; Ward is a counter like Shield. No new card type beyond the established five + Leader/Doctrine.
- **Keywords:** 5 generic templates, all parameterized by one `amount`; no card-level scripting.
- **Per-turn decision load:** moderate by design — deploy/process choices, attack declaration, Warrant pin target, optional Exert for Requisition, one Doctrine activation, Edict comply/defy at opponent's Start (automatic pending choice, deterministic order); repealing Edicts is an optional Development action. Keep Edict definitions to 2–3 in the initial pool and Mandate sinks to a few cards.
- **UI/AI needs:** Ward counter with expiry badge; Mandate counter; Edict row with Comply/Defy/Repeal costs and issuer link; Debt with unpaid-life-loss preview at Start Phase; Pin badge (exists); pending decisions for Edict choices, Demand, Repeal, Exert cost payment; trigger feed. Scenario probe/cost model/bot updates (see §4.4). All new state is public; no hidden-information changes; deterministic seeded RNG unaffected (no new random effects).
- **Complexity risk:** Edict + Mandate + Exert + Ward + Debt is a lot of new state at once. **Phasing recommendation (Proposed):** land primitives in this order — P1 first (Ward, Debt enforcement, unit_attacks, Citizen, Exert, Edicts, repeal/choice); then P2 (Mandate, Demand, filters, events); test with Government-only cards first, then open keywords/mechanics to other factions.

### 6.4 Anti-patterns to avoid

- **Do not** print persistent player Shield or "gain Shield" on Government cards; do not make "when attacked gain Shield" the core.
- **Do not** make Government's plan sit-and-wait: every defensive piece must point at a clock (Debt, Edict, token, Mandate, damage).
- **Do not** turn Edicts into stax: no "opponents can't attack/cast/play" Edicts; Edicts always offer Comply or Defy and a Repeal route.
- **Do not** make Edicts unlinked/unremovable; keep issuer linkage visible so killing the official is meaningful counterplay.
- **Do not** over-rely on Operations or on "if opponent does X" reactive triggers; Operations stay optional.
- **Do not** let Government become a burn/drain faction: non-combat life loss must be modest and gated on Debt/tax/Edicts; combat should deal most damage.
- **Do not** over-print Exert abilities on the same Units that want to attack; preserve the attack-vs-administer tension.
- **Do not** make Government the only faction with access to its keywords/mechanics — the library is generic, and tax/pin/ward/exert/edict combinations should be available to any faction by card design.
- **Do not** use real-world political stereotypes or modern policy allegory; keep dark-industrial institutional fantasy (brass seals, boiler-plate bailiffs, gargoyle auditors) and never imply canonical ownership of the capital.

---

## 7. Open questions and dependencies

### 7.1 Open questions register

| ID | Classification | Question | Why it matters | Recommendation / temporary assumption |
| --- | --- | --- | --- | --- |
| **GOV-Q1** | **Unresolved** (designer) | Should unpaid Debt cause 1 life loss per unpaid point at Start Phase (after paying what it can), replacing forgiveness? Should Debt still be paid only from primary-faction resources? | Debt is a shared core primitive (Commerce uses it); without a consequence it is only a minor tempo tax and cannot anchor Government's clock. | Recommend yes: pay from primary available up to Debt, then lose 1 life per unpaid Debt, clear all Debt, emit `debt_paid`/`debt_unpaid`. |
| **GOV-Q2** | **Proposed** (designer) | Adopt **Ward** as a new temporary prevention primitive (expires at start of your next turn) instead of changing global Shield? Or change Shield itself to decay/cap? | Need a structural fix for Shield-stall; two prevention mechanics may be one too many. | Recommend Ward for Government and any temporary-defense effects; keep Shield for burst effects, consider a global Shield cap (e.g., 10) or start-of-turn decay only if playtests show other factions also stall. If the designer prefers one mechanic, make Shield expire at start of your next turn (affects other faction designs). |
| **GOV-Q3** | **Proposed** (designer) | Make keywords generic with no faction ownership and no fixed "3 per faction"? | Reset brief requires generic, non-exclusive keywords; legacy keyword data tagged them per faction. | Recommend shared generation keyword library with generic tags; Government's initial flagship use = Assess/Warrant/Reprisal/Muster/Requisition (+Collect alternate); any faction may reference any keyword. |
| **GOV-Q4** | **Proposed** | Adopt the **Edict** subsystem (player-attached public obligations, comply/defy each opponent turn, issuer-linked, repealable) as a new generic mechanic? Confirm caps (1 per name, max 3 per player) and Start-phase ordering. | Edicts are the biggest new system and Government's identity layer; they add state, UI, and per-turn choices, and must be generic (any faction can issue them). | Recommend yes as a P1 generic mechanic with the caps and ordering in §2.2/§2.5; limit initial pool to 2–3 Edict definitions (Tax Lien, Census Writ) to control complexity. |
| **GOV-Q5** | **Proposed** | Adopt **Mandate** (public per-player counter, gain/spend ops, new cost component) and **Exert** (commit a ready Unit as a cost) as generic mechanics? | They make Units the administration currency and give Government non-Shield payoffs; they add a counter, cost type, and per-turn attack-vs-exert decisions. | Recommend yes (Mandate P2, Exert P1); keep amounts small, sinks priced 2–4, and `once_per_turn` on Exert-for-value abilities. |
| **GOV-Q6** | **Unresolved** (designer) | Should "Units must be the strictly most numerous card type and ≥60% of the deck" be a **format deckbuilding rule** (Standard + Solo Starter) or only a content design guideline? | Reset constraint says all decks should have Units as most numerous; enforcement affects deckbuilding and pool requirements. | Recommend format rule: Units strictly most numerous and ≥24 of 40 in Standard and Solo Starter; solo_starter 8×5 must include ≥3 Unit cards. |
| **GOV-Q7** | **Unresolved** (designer) | How much hard removal / non-combat drain should Government get in the reset core? | Too much removal recreates restrictive control and slows pacing; too little makes big threats unanswerable. | Recommend 1–2 removal Directives per pool (e.g., Writ of Exile: exile + 2 Debt; one damage/pin Directive) and modest `lose_life` gated on Debt/tax/Edicts (≤2–3 per card); no unit-less burn plan. |
| **GOV-Q8** | **Proposed** | Warrant pin-lock guardrails: power threshold + optional + pin-duration variant if telemetry shows multi-turn locks? | Repeated pinning can frustrate and create non-games. | Recommend power threshold (≤N), optional "you may", track consecutive pinned turns; if ≥3 turns common, add "until end of turn" pin variant or once-per-turn-per-target restriction. |
| **GOV-Q9** | **Proposed** | Adopt Government pacing/success metrics in §4.4 (turns, mirror length, deck-outs, units on board, combat damage share, processing rate, pin-lock, Ward expiry, Edict compliance/repeal, Mandate hoarding)? | Without explicit metrics the stall failure can recur. | Recommend adopt as investigation targets; implement telemetry before locking bands; require Ward/Debt/Edict/Mandate/Exert-aware bot first. |
| **GOV-Q10** | **Proposed** | FFA scaling for "each opponent gains N Debt" (Assess) and Reprisal "attacking player" wording: keep each-opponent or switch to defending player? | FFA 5–6p can multiply taxes; "attacking player" avoids per-attacker spikes. | Recommend Assess = "each opponent gains N Debt" for 1v1 simplicity; test FFA and switch template to "the defending player gains N Debt" if 5–6p over-taxes. Reprisal = "the attacking player gains N Debt and you gain N Ward" (once per attacking player). |
| **GOV-Q11** | **Proposed** | Finalize fifth keyword: **Requisition N** (Exert + Mandate + Debt) vs **Collect N** (Debt payment + Ward + draw)? Or allow 4 keywords only? | Keyword count and complexity budget; Requisition showcases Exert/Mandate, Collect is a Debt-payment engine. | Recommend the five primary set (Assess, Warrant, Reprisal, Muster, Requisition) with Collect as an alternate/substitute if playtests want a Debt-payment keyword; do not exceed five initial keywords. |
| **GOV-Q12** | **Proposed** | Should the initial Government pool include niche processed-reclaim ("Archive Clerk") or exile ("Writ of Exile") support? | Processed reclaim and exile exist in engine and can reinforce unit/processing identity, but add complexity. | Recommend keep Writ of Exile (1 Directive) and Archive Clerk (1 tier-2 Unit in archetype C); no blink, no graveyard triggers, no sacrifice in Government. |
| **GOV-Q13** | **Implementation choice** | Cost-model weights for new keywords/primitives (`gain_ward`, `gain_mandate`/`spend_mandate`, `exert`, Edict issue/comply/defy/repeal, `debt_paid`, `unit_attacks` trigger); bot valuation; scenario probe coverage. | Balance data is invalid without pricing/valuation. | Price Ward cheaper than Shield (expires); price Exert as a real cost discount; price Edicts as recurring/choice effects; add scenarios for each keyword/Edict/Mandate/Exert/Ward expiry; extend bot scoring to Ward/Debt/Edicts/Mandate/Exert/Pin/tokens. |
| **GOV-Q14** | **Proposed** | Mandate cap or decay? Should Mandate persist indefinitely or cap at some number (e.g., 10) / reset at certain events? | Unbounded banking can create burst turns or irrelevant stockpiles. | Recommend no decay initially; test with telemetry; add cap (e.g., 10) only if hoarding/bursts distort pacing. |
| **GOV-Q15** | **Proposed** | Edict persistence & repeal details: are Directive-issued Edicts permanent until repealed, and is issuer-linked repeal the default? | Affects board complexity and counterplay. | Recommend permanent-until-repealed for Directive-issued Edicts; issuer-linked (ends when issuer leaves play) for permanent-issued Edicts; repeal cost always available in the subject's Development Phase. |

### 7.2 Dependencies on the core-mechanics spike and other faction spikes

- **Core primitives owner (P1 first):** NP-1 Ward, NP-2 Debt enforcement + events, NP-3 Edict subsystem (+ NP-19 repeal/choice actions), NP-5 Exert, NP-7 `unit_attacks`, NP-13 `power <= N` filter (P2), NP-14 Citizen token. If any is declined, fallbacks:
  - **No Ward** → allow Shield only if global Shield is changed to expire/cap; otherwise Government loses player prevention and relies on Reprisal-style Debt + unit buffs + Edicts.
  - **No Edicts** → fold law effects into Debt/Operations/triggered abilities (weaker identity; Government becomes "Debt + Pin + tokens"); keep Edicts as the recommended flagship new system.
  - **No Mandate** → Requisition becomes "Exert this unit: each opponent gains 1 Debt and you create a 1/1 Citizen token" (no banked resource).
  - **No Exert** → Requisition becomes a Development activated ability with a resource cost; loses attack-vs-administer tension.
  - **No `power <= N` filter** → Warrant becomes "pin target opposing unit" without threshold (stronger; price accordingly) or "pin target attacking/blocking unit" variant.
  - **No `unit_attacks`** → team-wide "whenever you attack" triggers (legacy style), which scale with swarms and lose per-unit flavor; prefer NP-7.
  - **No `opponent_turn_started`** → use Operations with start-of-turn conditions or attach tax rolls to attack triggers; prefer NP-9.
- **Commerce spike:** shares Debt; GOV-Q1 (unpaid penalty) must be agreed together. Commerce may reference Assess/Collect/Reprisal/Edicts/Mandate/Exert too.
- **Military/Industry/Underworld/Commerce spikes:** all keywords and new mechanics are generic; any faction may use them. Coordinate Ward (NP-1) with any faction planning defensive Shield, and coordinate Edicts/Mandate/Exert if other factions want them (e.g., Underworld "Protection Racket" Edict, Commerce "Tariff" Edict, Military "Draft" Edict, Industry "Work Quota" Edict are all natural generic fits).
- **Schema/validator/cost-model:** add keyword templates (`assess`, `warrant`, `levy`, `muster`, `requisition`, optional `collect`), new statuses/ops (`gain_ward`, `gain_mandate`/`spend_mandate`, `exert` cost, Edict ops/choices/repeal), trigger events (`unit_attacks`, `debt_paid`, `debt_unpaid`, `opponent_turn_started`, `edict_created`/`complied`/`defied`/`repealed`, `unit_exerted`), target filter (`power <= N`), token `citizen_token`; validator lint for `lose_life` vs damage and (if enforced) Government-initial kit limits (no `gain_shield`/`blink`/`sacrifice`/graveyard-source triggers; Implementation choice).
- **Scenario probe / AI:** add deterministic scenarios for every keyword + Ward expiry + unpaid Debt + each Edict comply/defy/repeal + Mandate gain/spend + Exert cost + Collect once-per-turn; extend bot damage/lethal math to treat Ward as prevention and Debt/Edicts as future life/resource loss. Legacy bot was Shield/Debt/Pin/token-blind; do not evaluate this design with an unpatched bot.

### 7.3 What the designer needs to decide

1. **GOV-Q1 (Debt unpaid penalty)** — global rule, affects Commerce too.
2. **GOV-Q2 (Ward vs global Shield change)** — one prevention mechanic or two.
3. **GOV-Q4 / Q5 (Edict, Mandate, Exert, Demand as new generic mechanics)** — approve the new system footprint and phasing (P1 first).
4. **GOV-Q6 (unit-density as format rule)** — codify ≥60% Units / strictly most numerous.
5. **GOV-Q3 / Q11 (generic keyword library governance and fifth keyword)** — confirm no faction-owned keywords/no quota; Requisition vs Collect.
6. **GOV-Q7 (removal/drain limits)** — how control-ish vs aggro Government should be.
7. **GOV-Q12 (niche support scope)** — whether exile/processed reclaim appear in the initial Government pool.
8. Confirm concept directions for 3 Leaders and 3 Doctrines (§5.1–§5.2) before card-level costing.

---

## Appendix A — Legacy-to-reset mapping (historical reference only)

| Legacy Government element (current 56-card set) | Reset disposition | Reason |
| --- | --- | --- |
| **Levy** (attacked → each opponent loses N life + gain 1 Shield, using damage op) | Replaced by **Reprisal N** = attacked → attacking player gains N Debt + you gain N Ward | Removed persistent Shield and reactive-only/non-interactive drain; defense becomes bounded and adds a real clock |
| **Garrison** (attacked → friendly units +N/+N until end of turn) | Not retained as a Government keyword; if used, a generic defensive keyword or single card text | Purely reactive; Government needs fewer "when attacked" payoffs, not more |
| **Fortify** (infrastructure deployed → gain N Shield) | Removed; Shield generation retired for Government; Infrastructure rewards become tax/token/Edict/unit-payoff triggers | Infrastructure-only Shield accumulation caused stalls; Infrastructure should be a force multiplier, not a Shield battery |
| **Civic Administration** (start with Shield; activation Shield + draw + drain) | Replaced by **Revenue Mandate / Civic Muster Charter / Chancery of Records** concepts | Doctrine must push a strategy/clock, not a Shield engine |
| **High Magistrate / Chancellor of Works** | Replaced by **Chief Assessor / Master of Works / Keeper of the Rolls** concepts | Leaders should be strategy engines tied to attack/tax/Edicts/tokens/pins/Mandate |
| Persistent Shield defense package (Public Works, Tax Office, High Bailiff, Levy) | **Ward** + Assess/Warrant/Reprisal/Muster/Requisition + Edicts + tax Directives | Structural stall fix |
| 40%-Unit starter (16 Units / 16 Ops / 8 Infra) & 40%-Unit Standard (16 Units / 8 Infra / 8 Ops / 8 Dir) | **≥60% Units** (24/40 starter, 26–28/40 Standard) | Fixes worst processing rate and unit-forward mandate |
| `deal_damage_to_player` used for all "loses life" drain | Tax/life-loss uses `lose_life`; damage ops reserved for actual damage | Shield/Ward must not blank the tax clock |
| Exile showcase (`Writ of Exile`, `Continuity Bunker`) | Optional niche: keep a Writ of Exile-style Directive; drop Bunker from core | Exile is useful removal/identity but not core loop |
| Legacy evidence cited | `docs/balance-spikes/economy-and-ramp.md` §3.3/§4 D/F, `docs/balance-spikes/bot-and-mechanics.md` Shield probe, `docs/balance-spikes/metrics-and-framework.md` §3, `docs/CARD_SYSTEM.md` §1 | Historical diagnostics only; numbers were bot-limited and content-provisional |

## Appendix B — Evidence notes (legacy, directional only)

- Legacy Government starter (40 cards): 16 Units, 8 Infrastructure, 16 Operations = 40% Units; Standard preset: 16 Units, 8 Infrastructure, 8 Operations, 8 Directives = 40% Units. This is the direct cause of the worst processing rate (0.60–0.66/turn) and near-empty boards (0.40–0.96 units at start of turn 5).
- Legacy Government mirrors: 29.5–31.4 player-turns with 19–25% deck-outs across tier_1 configs; caused by both sides starting/stacking persistent Shield plus reactive-only Levy/Garrison/Curfew and no clock (`economy-and-ramp.md` §3.3 D, §4 D).
- Legacy damage profile: non-combat damage ~15.9–16.3 per game vs combat damage 1.2–3.6 per game; Shield absorbed ~25–30% of attempted incoming damage and persisted across turns (`bot-and-mechanics.md`).
- Legacy Debt: victims paid ~100% of Debt, almost no unpaid instances, no payoff/carryover, effectively a 1–2 mana one-turn speed bump (`economy-and-ramp.md` §4 F).
- Caveat: legacy bot was Shield-, Debt-, Pin-, and token-blind (fixed later in part); use these numbers to motivate structural changes, not as final balance predictions. Re-run with a mechanics-aware bot after implementation.

---

*End of spike. This report is a proposal for designer review; no existing repository files were modified.*
