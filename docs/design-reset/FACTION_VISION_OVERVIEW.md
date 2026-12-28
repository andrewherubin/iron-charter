# Iron Charter — Reset Faction & Keyword Overview

**Status:** quick-reference summary of the accepted Gen-1 reset direction (2026-12-28). It condenses `grounding-review.md` and `CANONICAL_LEXICON.md`; the lexicon remains authoritative for exact rules and edge cases.

## The game in one breath

Everyone plays the **same game**: 40-card decks with **at least 24 Units**, the same five card types and eight zones, the same processing/capacity economy, the same combat base, and the same shared vocabulary. Factions feel different because they **emphasize different pieces** of that shared game — not because they play separate games.

- **Unit-forward:** Units are your board, your consistent capacity via processing, and your main clock. Every faction has 8–10 Unit designs and at least one proactive low-tier interaction/reach card.
- **Shared counters and states:** Debt, Ward, Command, Leverage, `+1/+1` counters, `pinned`, and two neutral token profiles (Citizen / Conscript).
- **Combat:** attack/block base rules with one shared combat keyword (Breakthrough) and one shared pre-damage block window (Vigil).
- **No Edicts at launch** (deferred by D-11); no attachments, new zones, replacement effects, cost modifiers, temporary resources, private top-deck look, or opponent-seat decisions.

### Core terms in one line each

| Term | What it means on the table |
| --- | --- |
| **Processing** | Once per own turn, process a Unit card from hand into your Processing Zone: gain +1 capacity and +1 available in its faction. Processed cards are public and leave capacity when they leave the zone. |
| **Exert** | Commit a ready, non-summoning-sick friendly Unit as a cost (pinned units may still exert). The unit is committed — it cannot attack or block that turn. |
| **Debt** (cap 3) | At the start of your turn, automatically pay 1 available primary resource per Debt point. Each unpaid point costs 1 life (unpreventable). Debt persists until paid. |
| **Ward** | Absorbs damage to you 1-for-1 (combat or effect). Expires at the start of your next turn. Does **not** stop `lose_life`. |
| **Command** (cap 5) | Military banked counter. Gain it with Command N or card text; spend it on abilities. Not a resource. |
| **Leverage** (cap 6) | Underworld banked counter. Gain it with Extort N or card text; spend it on abilities. Not a resource. |
| **Pinned** | Cannot attack or block; can still use abilities and be targeted. Clears at the victim's next Start or when it leaves play. |
| **+1/+1 counter** | +1 power and +1 toughness; moves with Refit; clears when the card leaves the battlefield. |
| **Citizen token** | 1/1 vanilla neutral Unit token. |
| **Conscript token** | 1/1 neutral Unit token with **Cannot block** and **Must attack** if able. |
| **Starting life** | 24 in reset formats; second player gets +1 temporary primary capacity for their first two turns. |

---

## The 13 keywords at a glance

All keywords are **ownerless** and appear on Unit cards in alpha. Any faction may use any keyword; the "flagship" column shows where it first defines the faction's play, and the cross-example column shows how another faction reuses the same combination.

| Keyword | One-line reminder | Flagship | Shared/reused by |
| --- | --- | --- | --- |
| **Muster N** | When this unit enters from your hand, create N 1/1 Citizen tokens. | Government | Underworld (crew recruiters) |
| **Assess N** | Whenever this unit attacks, the defending player gains N Debt. | Government | Commerce (tax-farmers) |
| **Warrant N** | Whenever this unit attacks, you may pin target opposing unit with power N or less. | Government | — (optional cross) |
| **Command N** | When this unit enters from your hand, gain N Command (cap 5). | Military | — (Command sinks are generic counter costs) |
| **Vigil N** | When this unit blocks, the blocked attacker gets −N power until end of turn. | Military | — (optional cross) |
| **Breakthrough N** | While this unit is blocked, up to N excess combat damage beyond lethal for its blockers is dealt to the defending player. | Military | Industry (siege rigs) |
| **Mobilize N** | Whenever you process a Unit card, this unit gets +N/+0 until end of turn. | Military | Government (public-works crews) |
| **Assemble N** | At the start of your turn, you may exert this unit. If you do, create N 1/1 Citizen tokens. | Industry | — (optional cross) |
| **Refit N** | When this unit enters from your hand, you may move up to N +1/+1 counters between this unit and one other friendly unit. | Industry | Underworld (chop-shop fitters) |
| **Collect N** | Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn. | Commerce | — (optional cross) |
| **Buyout N** | When this unit enters from your hand, you may sacrifice another friendly unit. If you do, put N +1/+1 counters on this unit. | Commerce | Industry (acquisition brokers) |
| **Extort N** | Whenever this unit attacks, gain N Leverage (cap 6). | Underworld | Commerce (protection brokers) |
| **Fallback N** | When this unit is destroyed, create N 1/1 Citizen tokens. | Underworld | — (optional cross) |

### How the keywords feel in play

- **Muster / Assemble / Fallback — bodies from nothing.** All three make Citizen tokens, but at different moments: on enter (Muster), by spending a unit's start-of-turn readiness (Assemble), or as insurance after destruction (Fallback). They keep boards wide and reward attacking with support.
- **Assess / Collect / Debt — the obligation clock.** Assess attacks put Debt on the defender; Collect attacks cash in when the defender already has Debt. Debt pressure is visible on the table and can be paid down for resources or bleed life.
- **Warrant / Vigil — control the fight.** Warrant turns an attack into a pre-blocker pin; Vigil blunts the blocker's attacker in the pre-damage window. Both create tactical choices without new subsystems.
- **Command / Extort — banked momentum.** Command rewards deploying officers and processing bodies, then spends on tactical bursts; Extort rewards attacking and spends Leverage on tricks, reach, and tempo.
- **Breakthrough / Refit / Buyout / Mobilize — board investment.** Breakthrough converts extra combat power into capped player damage; Refit moves `+1/+1` counters between units; Buyout trades a friendly unit for permanent counters; Mobilize pays off processing with temporary power.
- **Warrant, Assemble, Refit, Buyout and all optional effects follow one rule:** if no legal target/cost/payoff exists, the optional part skips without a prompt; paying is always explicit when it matters.

---

## Faction visions

Each faction has **13 cards + 2 Leaders + 2 Doctrines** in the reset alpha pool (65 cards, 10 Leaders, 10 Doctrines total).

### Government — "Law made real"

**In one line:** Officials tax through attacks, pin offenders, and administer through Ward and Exert.

- **Core loop:** deploy disciplined Units → attack to add Debt (Assess) and pin key blockers (Warrant) → Muster Citizens and protect key turns with Ward → close with modest life loss and removal Directives.
- **Signature keywords:** Muster, Assess, Warrant. **Cross:** Mobilize on a public-works crew.
- **Supporting mechanics:** Debt, Ward, Exert, one-shot law Directives, Reprisal-style “when attacked” card text.
- **Strengths:** flexible midrange; proactive pressure plus defense; Debt makes opponents spend resources or bleed; strong coalition glue.
- **Weaknesses:** board-dependent; no ramp; Edicts are deliberately deferred, so law pressure comes from Units and Directives; Ward expires and must be timed.
- **Coalition value:** offers Debt/attack pressure, Ward, Citizens, and pin control; wants partner reach and unit bodies.

### Military — "Organized force"

**In one line:** Officers bank Command, disciplined blockers hold the line, and breakthrough attacks finish what formations start.

- **Core loop:** deploy officers (Command) and process spare Units (Mobilize) → block efficiently with Vigil and hold Command for tactical bursts → push capped damage through with Breakthrough and Conscript waves.
- **Signature keywords:** Command, Vigil, Breakthrough, Mobilize. **Card text:** Conscript tokens (`cannot_block` + `must_attack`).
- **Supporting mechanics:** Command sinks (≥4 in the pool, ≥2 on non-Leader/Doctrine cards), Exert/attack commitments, Conscription Directives.
- **Strengths:** strong combat math, defensive discipline, reach through Breakthrough, clear “officer + troops” identity.
- **Weaknesses:** no native life gain or card-draw engine; board-dependent; Conscripts cannot block and must attack; Command needs multiple pieces to pay off.
- **Coalition value:** offers organized bodies, combat tricks, and defensive stability; wants partner draw/value or reach.

### Industry — "Productive conversion"

**In one line:** Turn cards into Units, Units into more Units and counters, and Infrastructure into repeatable engines.

- **Core loop:** deploy cheap crews → process spare Units for capacity → use Assemble/Exert and Infrastructure engines to widen, grow tall with `+1/+1` counters and Refit, and convert surplus into breakthroughs.
- **Signature keywords:** Assemble, Refit. **Cross:** Breakthrough on a siege frame, Buyout on an acquisition broker.
- **Supporting mechanics:** `+1/+1` counters, Exert/commit labor, active Infrastructure, token production, **no artificial capacity ramp**.
- **Strengths:** widest board potential, strong long-game engines, visible upgrades and synergy; excellent with coalition partners that provide interaction.
- **Weaknesses:** board-dependent; limited native disruption; tall Units are vulnerable to pin/removal; Assemble competes with attacking/blocking for a unit's ready turn.
- **Coalition value:** offers bodies, counters, Infrastructure engines, and reach; wants removal, defensive tools, or Debt pressure.

### Commerce — "Exchange and obligation"

**In one line:** Every deal is a hook: attack to impose Debt, cash in with Collect, and buy out the future.

- **Core loop:** deploy commercial Units → attack to stack Debt (Assess cross / card text), trigger Collect bonuses, and buy out smaller crews with Buyout → use Debt-gated Foreclosure effects and life-loss reach to close.
- **Signature keywords:** Collect, Buyout. **Cross:** Assess on tax-farmers, Extort on protection brokers.
- **Supporting mechanics:** Debt cap/auto-pay, Foreclosure-style Debt-threshold removal card text, optional payoffs, unit quality over raw stats.
- **Strengths:** Debt creates a visible clock; Collect and Buyout reward attacking and board building; strong midrange pressure.
- **Weaknesses:** low raw defense; no life gain or Shield; needs Units and Debt set up; can run out of steam if the opponent pays Debt efficiently.
- **Coalition value:** offers Debt pressure, payoffs, and versatile trading Units; wants defensive bodies, tokens, or reach.

### Underworld — "Favors and leverage"

**In one line:** Attack to build Leverage, spend it on tricks and reach, and make every destroyed crew leave something behind.

- **Core loop:** attack with Extort Units → bank Leverage → spend it on pins, removal, tokens, and unpreventable `lose_life` reach → use Fallback to keep board presence after trades.
- **Signature keywords:** Extort, Fallback. **Cross:** Muster on street recruiters, Refit on chop-shop fitters.
- **Supporting mechanics:** Leverage sinks (≥4 in pool, ≥2 non-Leader/Doctrine), true `lose_life` reach, pin/removal via Leverage, bounded Racket-style token text at most 1–2 cards.
- **Strengths:** resilient against trades, flexible spendable resource, direct life-loss reach that ignores Ward, strong at converting attacks into value.
- **Weaknesses:** bodies are fragile if Leverage is not managed; no life gain; Leverage caps and must be spent before the board stalls; self-damage draw/sacrifice engines are deliberately gone.
- **Coalition value:** offers removal, reach, token resilience, and tricks; wants bigger bodies, defense, or Debt pressure.

---

## Deckbuilding and formats at a glance

- **Reset alpha pool:** 65 cards (13/faction) + 2 Leaders + 2 Doctrines per faction; ~50% `tier_1`, ~30% `tier_2`, ~20% `tier_3`; every faction has 9 Units + 4 non-Units across at least two non-Unit types.
- **Reset Standard:** 40 cards, max 4 copies per card, **Units ≥24/40**, tier ceilings 24/16/12, mono or ordered two-faction coalitions (≥8 secondary/dual Units; ≤1 secondary pip on secondary-only non-Units). Starting life 24.
- **Reset Solo Starter:** 40 cards, mono, `tier_1` only, 8 copies max; starter recipe = **3 Unit designs × 8 + 1 Infrastructure × 8 + 1 Directive/Operation × 8** = 24U/8I/8X.
- **Core rule of thumb:** every deck is a Unit deck first. Non-Units amplify and answer, but Units process for capacity, contest the board, and carry the keywords.

For exact rules, keyword edge cases, and decision history see [`CANONICAL_LEXICON.md`](CANONICAL_LEXICON.md), [`GAME_RULES_RESET_DELTA.md`](GAME_RULES_RESET_DELTA.md), and [`grounding-review.md`](grounding-review.md).
