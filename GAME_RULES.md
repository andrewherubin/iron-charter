# Iron Charter — Rules Baseline v0.1

Status: **Accepted baseline (Rules Review 1, 2026-12-25)** — normative for M2 implementation; not yet fully implemented.
P-01 through P-10 are accepted as the M2 baseline (see [`DECISIONS.md`](DECISIONS.md)). P-07 is accepted with an override: Leader redeployment tax is **+2 generic** per destruction/sacrifice (decision text said "2 colorless"; canonical rules vocabulary uses "generic", see §3.3). Designer directives after acceptance: **P-14** (only Unit cards may be processed into resources) and **P-15** (the discard pile is canonically the **Graveyard**; processed Units stay face-up in the **Processing Zone**, displayed as the Processed pile). Any rule change after this point requires a DECISIONS entry, doc update, schema/test updates, and traceability update. Designer feedback on 2026-12-27 requested more distinct underlying faction mechanics; the resulting Gen-1 **core-mechanics extension** (tokens, Shield, Debt, Pin, Graveyard recovery) is implemented and documented in §10.6 as a **Proposed** package awaiting designer confirmation (DECISIONS I-48).

This document is the normative rules description for implemented behavior. During M2 it must be kept in lockstep with the engine and its tests. Rule-to-test coverage is tracked in [`docs/rules-traceability.md`](docs/rules-traceability.md).

---

## 1. Players, teams, and victory

1.1 A match has 2–6 players. Each player is either on a team or in a free-for-all (FFA). Every player has an independent life total, deck, hand, resources, battlefield, Operation Zone, Processing Zone, Graveyard, and Leader Zone. Teammates share none of these by default.

1.2 **Life (Accepted, P-04):** each player starts at **30 life**. Life is tracked per player and is public.

1.3 Damage dealt to a player reduces that player's life. Life may not be below 0. A player at 0 or less life is **eliminated** at the next elimination check.

1.4 **Victory (Established + Accepted timing, P-10):**
- FFA: the last non-eliminated player wins.
- Teams: a team loses when all of its players are eliminated; the opposing team wins.
- If all remaining players or teams are eliminated simultaneously, the match is a draw.

1.5 **Elimination (Established):** when a player is eliminated, all of their battlefield cards and set Operations leave active play, their Leader and Doctrine stop functioning, and their hand, deck, Processing Zone, Graveyard, Exile, and resources are removed from active play. Assets are not transferred to teammates. Eliminated players are skipped in turn order. If the active player is eliminated during their own turn, their turn ends immediately and the next living player in turn order begins a turn. Any pending combat or decision belonging to the ended turn is discarded; the new turn starts cleanly in its Start Phase.

1.6 **Empty deck (Accepted, P-10):** if a player must draw a card and their deck is empty, that player loses the game and is eliminated. This is a loss condition, not damage.

1.7 **Surrender:** unresolved. The prototype has no in-match surrender action; see `DECISIONS.md`.

---

## 2. Decks and pre-match selection

2.1 Each player selects:
- one **primary faction**;
- optionally one **secondary faction** (different from the primary);
- exactly one **Leader**, belonging to the primary faction;
- exactly one **Doctrine**, belonging to the primary faction;
- a legal deck of cards from one Generation/format.

A **mono-faction** organization has no secondary faction. A **coalition** has one primary and one secondary faction. The maximum is two factions.

2.2 **Deck construction (Accepted, P-03; amended by Designer directive P-16, 2026-12-27):**
- Exactly **40 cards**, not counting the Leader or Doctrine.
- At most **4 copies** of any one card by name (`data/formats/standard.json`).
- Every card has a **tier** (`data/generations/gen-01/tiers.json`). All cards in a tier **share one deck copy limit**: `tier_1` 20, `tier_2` 12, `tier_3` 8; the `leader` tier has limit 1 and applies only to the separately selected Leader. Tier totals are summed across the whole 40-card deck, including across both factions in a coalition.
- Every card's printed factions must be a subset of `{primary, secondary}`.
- **Primary-only cards:** at least 20.
- **Secondary-only cards:** at most 12.
- **Dual-faction cards:** at most 8; they must match the coalition's two factions.
- Mono-faction decks may contain only primary-faction cards.
- Leader and Doctrine are primary-faction only and are never part of the 40-card deck.

2.2a **Solo Starter format (Proposed deck-construction exception, 2026-12-27; `data/formats/solo_starter.json`):** a separate `solo_starter` format defines 40-card mono-faction decks containing **only `tier_1` cards**, with **at most 8 copies per card** and a `tier_1` shared cap of 40 (no secondary-faction or dual-faction cards). Standard construction in 2.2 is unchanged and does not allow `solo_starter` decks. The five `data/decks/<faction>_starter.json` presets use this format (8 copies of each of the faction's five `tier_1` cards); the previous 4x10 Standard-legal lists remain as `data/decks/<faction>_standard.json` presets. The Underworld starter currently uses **The Crime Lord** (`und_leader_2`) with Black Market (`und_doctrine_1`) as a Proposed starter exception pending designer sign-off (SD-U4); all other starters use `<faction>_leader_1` and `<faction>_doctrine_1`.

2.3 **Opening hand (Accepted baseline, P-04):** each player draws 5 cards. No mulligan in the first prototype; mulligan policy is unresolved and will be tested later.

2.4 **Turn order (Established seating guidance + Accepted, P-04):** players sit in alternating team order where possible (2v2: A-B-A-B; 3v3: A-B-C-A-B-C); FFA uses seat order. The first player is chosen randomly using the engine RNG in casual play or by configuration. Turn order cannot be changed by the first player's team arrangement.

2.5 **First-turn compensation (Accepted, P-04):** the first player skips drawing a card during their first Draw Phase. All players start with the same resources.

---

## 3. Resources and Processing

3.1 **Factions and resources (Accepted, P-01; generic pool added 2026-12-27 as Proposed, I-55):** there are five faction resource types plus a neutral **generic** resource pool. A player's resources are represented by **capacity** and **available** counts per resource:
- Capacity is the maximum available in that resource.
- Spending moves available resources to spent. Capacity is not reduced by spending.
- Unspent available resources do not carry over; at the Start Phase all resources refresh to capacity.
- Generic resources are a neutral pool with no faction identity; they start at 0 capacity/available and may be increased by `gain_resource_capacity` effects with `faction: "generic"`. Generic capacity can pay only generic cost portions; it can never pay colored pips.

3.2 **Starting resources (Accepted, P-01):** each player begins with capacity 1 in their primary faction, 0 in all other faction resources, and 0 generic capacity, all available.

3.3 **Costs (Accepted, P-01; generic-pool addition Proposed, I-55):** a card or ability cost has:
- a **generic** amount, payable with available generic resources and/or available resources of any faction; and
- **colored pips**, each payable only with an available resource of that faction.

A cost is payable only if enough total resources remain to cover the generic amount after the colored pips are paid, with colored pips paid only from their own factions. (Proposed content-model note, I-56: Gen-1 printed costs use a configurable multi-pip colored schedule, typically 2-3 colored pips on cards with mana value 2+, and future multi-faction costs split pips across factions; payment rules are unchanged.) Generic resources may pay only generic portions. Players choose which resources pay generic costs. An explicit payment must total exactly the generic amount plus all colored pips (no underpay or overpay). In the digital prototype, automatic/default payment satisfies colored pips first, then uses generic resources for the generic portion before faction resources (implementation choice to preserve colored flexibility), and when more than one resource allocation is legal for a generic cost the player is prompted to choose (colored pips remain fixed). All costs are non-negative integers.

3.4 **Processing (Accepted, P-01; amended by designer directive, P-14, 2026-12-26):**
- Once during their Development Phase, the active player may process one **Unit** card from their hand. Effects may allow additional processing.
- Only **Unit** cards can be processed. Infrastructure, Directive, Operation, Leader, and other card types cannot be processed or used to generate resources this way.
- The Unit is moved face-up from hand to that player's **Processing Zone** (displayed as the Processed pile) and is public information. It remains there unless a card effect moves it out.
- A processed mono-faction Unit increases the controller's capacity in its faction by 1.
- A processed dual-faction Unit increases the controller's capacity in **one** of its factions, chosen by the controller when processing. This choice is permanent for that card until it leaves the Processing Zone.
- A processed card is not destroyed or sacrificed. Processing itself does not trigger "destroyed", "sacrificed", "dies", or "leaves the battlefield" abilities. A processed card cannot be processed again or deployed/played from the Processing Zone by ordinary means; only explicit card effects (`reclaim_processed`, `move_from_processing`; §10.6b) can move it out.
- **Leaving the Processing Zone (Proposed, I-51):** when a processed card leaves the Processing Zone by any effect, the owner loses exactly 1 capacity in the resource faction recorded for that card (the chosen faction on a dual-faction card) and available resources in that pool clamp to the new capacity (never below 0); the card's processed-faction marker clears. A `processing_left` trigger event fires for that owner. The moved card goes to the destination named by the effect (hand, graveyard, battlefield, or top of deck) with the state cleanup defined in §10.6b.
- Processing is not spending a resource and does not require the Unit to be playable.

3.5 Capacity has no maximum by default. Resource capacity, Processing Zone contents, and spent/available state are public.

---

## 4. Cards and zones

4.1 **Zones:** Deck, Hand, Battlefield, Processing Zone, Operation Zone, Graveyard, Leader Zone, and Exile (Proposed, I-52; each player has a public face-up Exile zone). A card is in exactly one zone, or has left active play. **Tokens** exist only on the battlefield and cease to exist when they leave it. Token definitions live in `data/generations/gen-01/tokens.json` (Gen-1 alpha: 1/1 Foundry Worker for Industry and 1/1 Recruit for Military). A token created on the battlefield enters ready with summoning sickness, is not a card in any deck or hand, counts as a Unit while on the battlefield, and is removed from the game rather than put into a Graveyard or returned to a hand when it leaves the battlefield. See §10.6.

4.2 **Card types (Accepted, P-02):**
- **Leader** — the organization's leader. Lives in the Leader Zone until deployed; becomes a unit on the battlefield while deployed.
- **Unit** — personnel and creatures. Has Power and Toughness.
- **Infrastructure** — persistent assets and institutions on the battlefield. Has no Power or Toughness unless stated.
- **Directive** - a one-shot effect played during the controller's Development Phase; it resolves, then goes to the Graveyard.
- **Operation** — a pre-invested effect set face-down in the Operation Zone and triggered later.

Doctrines are not cards and never enter a zone.

4.3 **Accepted simplification (P-02):** the handoff's separate "Order" (instant-like) card type is **not** used in the baseline. All proactive one-shot effects are Directives played during the controller's Development Phase; reactive play happens through Operations and triggered abilities. Reintroduce Orders only if playtesting demonstrates a need.

4.4 **Leaving the battlefield:** a unit that is destroyed, sacrificed, or otherwise leaves the battlefield goes to its owner's Graveyard unless the effect says otherwise (for example, Exile or return to hand). A Leader that would be destroyed or sacrificed is placed in the Leader Zone instead and its redeployment tax increases (§7), unless it is exiled instead or an effect says otherwise. Tokens cease to exist whenever they leave the battlefield. Sacrifice is distinct from destruction (§10.6d); exiling is not destruction (§10.6a).

4.5 **Information (Accepted, P-01/P-09; Exile public per I-52):** hands, deck order, and the identity of face-down Operations are hidden. Deck size, hand size, life, Shield, Debt, resources (including generic), battlefield, Processing Zone, Graveyards, Exile zones, and the number of set Operations are public. Face-down Operations are visible as objects to all players; only their controller knows which Operation each is.

4.6 **Card tiers (Designer directive P-16, 2026-12-27; updated 2026-12-27):** every card and Leader carries a tier id from `data/generations/gen-01/tiers.json`; **non-Unit cards (Infrastructure, Directive, Operation) are tiered as well as Units**. Tiers define (1) the shared copy limit across all cards of that tier in a deck and (2) the mana-worth-to-cost ratio used by the deterministic card cost model (`mana value = ceil(points / (points_per_mana * tier.mana_worth_ratio))`). Tier ranks ascend from `tier_1` through `tier_3`; the highest rank is the `leader` tier, which only Leaders may use. Current provisional ratios are `tier_1` 1.0x, `tier_2` 1.2x, `tier_3` 1.4x, and `leader` 1.6x; shared copy limits are 20/12/8/1. The exact tier names, shared caps, and ratios remain provisional content values pending playtest/designer review (`DECISIONS.md` U-13). Tiers are content metadata, not a new in-match card property; the engine rules do not otherwise change based on tier.

---

## 5. Turn structure and timing

5.1 A turn has five phases in order:

1. **Start Phase**
   - All of the active player's resources refresh to capacity.
   - The active player's Debt is collected from their primary faction's available resources (§10.6).
   - Reset the once-per-turn Processing allowance and once-per-turn Doctrine activation allowance.
   - All of the active player's battlefield cards become ready and any Pin on them clears (§10.6).
   - Active player's start-of-turn triggers are queued and resolved.
   - Resolve any other start-of-turn effects.
2. **Draw Phase** — active player draws one card (except the first player's first turn). Then resolve draw-related triggers.
3. **Development Phase** — active player may take any number of Development actions in any order:
   - process one card (if the allowance is unused);
   - deploy a Unit from hand;
   - deploy their Leader from the Leader Zone;
   - play an Infrastructure from hand;
   - play a Directive from hand;
   - set an Operation face-down from hand;
   - activate an ability of a permanent they control or of their Doctrine, subject to timing restrictions;
   - end the phase.
4. **Combat Phase** — see §6. If no attacks are possible or declared, the phase ends.
5. **End Phase** — "at end of turn" triggers resolve; damage is cleared from all surviving units and Leaders; the turn passes to the next living player.

5.2 **Ready/committed (Accepted, P-06):** a unit or Leader enters the battlefield **ready**. Attacking or blocking **commits** it. A committed unit cannot attack or block until it becomes ready. Unless stated otherwise, only one combat phase occurs per turn.

5.3 **Summoning sickness (Accepted, P-06):** a unit or Leader cannot attack and cannot use abilities that require it to commit on the turn it entered the battlefield under its controller's control. It may block normally.

5.4 **No stack; no general priority (Accepted, P-05):** there is no chain of instant-speed responses. The active player takes Development actions one at a time. Each action, effect, and trigger resolves completely before the next action. The only out-of-turn decisions are:
- declaring blockers for attacks targeting that player;
- resolving that player's triggered Operations and abilities in a declared window;
- other decisions explicitly required by an effect.

5.5 **Resolution checkpoint (Accepted, P-05/P-10):** after each effect or combat damage batch:
1. Apply the effect/damage.
2. Destroy units and Leaders with lethal damage or toughness 0 or less (Leaders are replaced per §7).
3. Check elimination and victory. If the match has ended, stop.
4. Queue triggered abilities generated by the events. Resolve the batch in trigger order, running this checkpoint after each trigger.

5.6 **Trigger order (Accepted, P-05):** the active player's triggers resolve first in any order chosen by that player, then triggers of other players in turn order. Each player orders their own triggers. Triggered abilities resolve immediately at the next checkpoint unless they require a later window. In the digital prototype, when a player has two or more pending triggers at the front of the APNAP queue, that player chooses which trigger resolves next; cross-player APNAP order remains fixed, and opponents see only that an ordering decision is pending (not hidden trigger sources).

5.7 **Action legality (Accepted, P-05):** an action is legal only for the player whose turn it is and only in the appropriate phase/window, except for explicitly allowed out-of-turn decisions. Illegal actions are rejected with no state change.

---

## 6. Combat

> **Reset draft delta (D-10 accepted 2026-12-27; RESET-17C implementation; non-normative until reset cutover / RESET-23):** for reset content, combat adds only the narrow `CANONICAL_LEXICON.md` §3.8 extension: a pre-damage block-trigger window after all defenders finish declaring blockers (`unit_blocks`/`unit_blocked` triggers resolved APNAP with existing trigger-order choices; Vigil N applies −N power until end of turn to the blocked attacker; several Vigils stack and damage uses a floor of 0); Breakthrough N on a blocked attacker after lethal-first assignment (`L = sum(lethal)`, `X = max(0, final_power − L)`, `min(N, X)` ordinary damage to the defending player — Ward absorbs it via the canonical player-damage path, never life loss — and `X − min(N, X)` to the last blocker; deterministic, no prompt; cap N per combat per attacker; no effect when unblocked); and `must_attack` forced-attacker legality. Legacy §6.1–§6.6 behavior and the legacy replay hash remain unchanged while legacy content is live; normative v0.2 text merges with cutover.

6.1 **Attackers and targets (Established + Accepted, P-06):**
- During the Combat Phase, the active player declares any subset of their ready, uncommitted, **unpinned** units and deployed Leaders as attackers (§10.6).
- Each attacker independently chooses a target player. The target must be a living opponent: any other living player in FFA; any living player on an opposing team in a team game. Teammates cannot be attacked.
- All attackers are committed when declared. Attackers cannot be withdrawn.
- The defending player is the player targeted by an attacker. If multiple defending players are targeted, each defends against attackers targeting them.

6.2 **When-attacked window:** after attackers are declared, triggered Operations and abilities whose conditions are met ("when attacked", "when this becomes blocked", etc.) are queued and resolved. Removing an attacker from combat prevents its combat damage but does not undo the commitment.

6.3 **Blockers (Accepted, P-06):**
- Each defending player, in turn order, may assign any number of their ready, uncommitted, **unpinned** units (including a deployed Leader) as blockers (§10.6).
- Each blocker blocks exactly one attacker that is targeting its controller.
- Any number of blockers may block the same attacker.
- Assigning a blocker commits it.
- A defending player with no ready units simply assigns none.
- Teammates cannot block for another player unless a card explicitly permits it.

6.4 **Combat damage (Accepted, P-06; simultaneous):**
- All combat damage is calculated and dealt simultaneously.
- An unblocked attacker deals damage equal to its Power to the defending player. Player damage is absorbed by Shield first, then reduces life (§10.3, §10.6).
- For a blocked attacker, its controller orders its blockers. In the digital prototype, **Resolve Combat** opens a blocker-order prompt whenever an attacker has two or more blockers. An explicit blocker order must list every blocker assigned to that attacker exactly once; an invalid order is rejected without resolving combat. If no explicit order is supplied, blocker assignment order is the deterministic fallback. The attacker assigns damage equal to its Power among its blockers in that order: it must assign at least lethal damage (the blocker's Toughness minus damage already marked on it) to a blocker before assigning any damage to the next blocker in order. Excess damage may be assigned to the last blocker but never to the defending player unless the attacker has an ability that says so.
- Each blocker deals damage equal to its Power to the attacker it blocks, regardless of whether that blocker is destroyed by the same damage batch.
- Each unit and Leader deals damage equal to its current Power, to a minimum of 0. A negative Power deals 0 damage. A unit or Leader with Toughness 0 or less is destroyed at the next resolution checkpoint (and if it is an attacker or blocker, it still deals its combat damage in the batch that destroys it).

6.5 **After damage:** mark damage on units and Leaders, then run the resolution checkpoint (§5.5). Destroyed non-Leader units go to their owner's Graveyard; destroyed Leaders go to their owner's Leader Zone and increase their redeployment tax. Then solve elimination. Triggered abilities caused by combat (including "when this destroys...") are queued and resolved after the checkpoint.

6.6 **Damage clearing (Established):** damage marked on surviving units and Leaders remains until the End Phase, when it is cleared. Damage does not persist across turns.

---

## 7. Leaders

7.1 A player has exactly one Leader. It begins the game in its owner's Leader Zone and is not part of the deck.

7.2 **Deploying:** during their Development Phase, a player may deploy their Leader from the Leader Zone by paying its printed cost plus its current redeployment tax. Deploying a Leader uses the normal deployment rules (it enters ready but is subject to summoning sickness).

7.3 **Leader tax (Established + Accepted override, P-07):** the tax starts at 0. Each time the Leader is destroyed or sacrificed, it is placed in the Leader Zone instead of the Graveyard, and the tax increases by **+2 generic** for the rest of the game. The tax adds to the Leader's deployment cost each time it is deployed. (Rules Review 1 override: original proposal was +1 generic; decision text said "2 colorless", canonicalized to "generic" per §3.3.)

7.4 **Combat:** a deployed Leader is a unit for all purposes. It may attack, block, be attacked, and be destroyed, and it can be targeted like a unit unless an effect states otherwise. Destroying a Leader does not eliminate its controller and does not by itself cause life loss.

7.5 **Abilities:** a Leader may have static, triggered, and activated abilities as printed. Its abilities function only while it is on the battlefield unless the card says otherwise.

---

## 8. Doctrines

8.1 A Doctrine is selected before the match and belongs to the player's primary faction. It is not a card, cannot be targeted or destroyed, and remains active while its player is in the game.

8.2 Each Doctrine has:
- a **persistent effect** that applies while its owner is in the game; and
- an **activated ability** usable once per turn during its owner's Development Phase (or as otherwise stated), paying its cost and obeying its restrictions.

Persistent Doctrine effects are evaluated at setup or continuously, depending on their operation (closed vocabulary):
- `gain_resource_capacity` and `gain_life` apply once during match setup.
- `draw_cards` applies once during setup after opening hands are dealt (an extra setup draw); if the deck is empty it stops without causing elimination during setup.
- `modify_stats` with duration `while_source_on_battlefield` in a Doctrine's persistent effect is a continuous aura for the Doctrine's owner: it adds power/toughness to matching friendly units and deployed Leaders while the owner is alive, does not mutate base stats, stacks additively with other effects, and ends if the owner is eliminated. It never applies to an opponent's units.
An effect that resets the once-per-turn Processing allowance (`extra_processing`) or Doctrine activation allowance (`extra_activation`) explicitly permits an additional use that turn; it does not reset other allowances or card-specific `once_per_turn` abilities.

8.3 Doctrines do not share a once-per-turn allowance with other abilities or with Processing unless the Doctrine says so.

8.4 A Doctrine's activated ability is subject to summoning sickness only if the Doctrine says so; Doctrines are not units.

---

## 9. Operations

Operations are the game's trap/pre-invested reaction mechanic.

9.1 **Setting (trap placement):** during their Development Phase, a player may pay an Operation's printed resource cost and set that Operation from hand face-down (upside down) into their Operation Zone. The Operation is not revealed, not played onto the battlefield, and its effect does not resolve when set. Opponents can see that a face-down Operation exists, but not its identity.

9.2 **Automatic trigger (Designer clarification, 2026-12-26):** each set Operation has a machine-readable trigger condition and an effect. The game checks trigger conditions automatically at defined windows (for example, "when you are attacked", "at the start of your turn", "when an opponent deploys a unit"). When the condition is met after the Operation was set, the Operation triggers automatically. The controller does not manually activate it and does not need to intervene for it to trigger.

9.3 **Automatic resolution:** when triggered, the Operation reveals and resolves its effect automatically, then is placed in its owner's Graveyard. If a triggered Operation cannot legally resolve (for example, no legal targets when targets are required), it does not resolve as an effect; the trigger attempt is consumed and the card is moved to the Graveyard per engine rules (implementation must make this explicit). A set Operation removed from the Operation Zone without resolving is placed in the Graveyard unless an effect says otherwise.

9.4 If several Operations/abilities trigger at once, trigger order follows 5.6. A player may not look at another player's face-down Operation.

9.5 Operations are optional card design space and must not be required for basic interaction. A deck with no Operations must remain fully playable.

> **Designer clarification (2026-12-26):** Operations are traps: set face-down by paying cost, trigger automatically from their condition, and resolve automatically without player intervention. This supersedes the earlier P-09 "may/optional resolve" wording; implementation and tests must be updated to match.

---
## 10. Effects, costs, and targets

10.1 **Playing cards:**
- A Unit, Leader, Infrastructure, Directive, or Operation is played by paying its cost and moving it to the appropriate zone/state. It enters ready/face-down as specified.
- If a card or ability has targets, targets are chosen before its cost is paid (or at the moment the engine specifies in its action payload); if no legal targets exist, the action is illegal unless the text says otherwise.
- If a target becomes illegal before resolution, that target is ignored; if all targets are illegal, the effect does nothing. Effects with no targets still resolve.

10.2 **Target scopes (Accepted, E-19/P-05):** every effect declares its scope, relative to the effect's controller at the time it resolves:
- `self`, `friendly_unit`, `friendly_leader`, `opposing_unit`, `any_unit`;
- `friendly_infrastructure`, `opposing_infrastructure`, `any_infrastructure`, `any_permanent`, `friendly_permanent`;
- `own_processed`, `opposing_processed`, `any_processed` (Processing Zone card scopes, I-51);
- `own_graveyard_card`, `opponent_graveyard_card`, `any_graveyard_card`, `own_exile_card`, `opponent_exile_card`, `any_exile_card` (I-52);
- `any_player`, `any_opponent`, `specific_opponent`, `teammate`, `defending_player`, `active_player`;
- `own_operation`, `opponent_operation` (identity restrictions apply; hidden Operations cannot be inspected by an opponent unless the effect explicitly reveals them), `any_card_in_zone` with a named zone.

`Opponent` means a player on another team; in FFA it means any other player. `Teammate` means another player on the controller's team. `Any player` includes the controller. A card that targets every opponent resolves separately for each legal target, in turn order starting with the active player. Global effects must state whether they affect each player or each permanent.

10.3 **Damage to units vs players:** "deal N damage to a unit" marks N damage on that unit; "deal N damage to a player" first removes up to N Shield from that player and reduces their life by any remainder (§10.6). "Lose N life" is not damage and bypasses Shield. Damage to a player is not dealt to their units unless the effect says so.

10.4 **Duration (Accepted baseline):** unless stated otherwise, "until end of turn" effects expire during the End Phase; "while" effects apply as long as their source and conditions hold. Default effect durations are defined by the effect vocabulary, not by individual cards.

10.5 **Keywords:** the baseline rules terms are ready, committed, and summoning sickness. Gen-1 alpha content additionally uses fifteen schema-validated content keywords, three per faction (defined in `data/generations/gen-01/keywords.json` and documented in `docs/CARD_SYSTEM.md`):

- **Overclock N (Industry):** At the start of your turn, gain N generic capacity.
- **Retrofit N (Industry):** Development: Pay 1 Industry: Give a friendly unit +N/+N permanently (once each turn).
- **Salvage N (Industry):** Whenever another friendly unit is destroyed, gain N generic capacity and each opponent loses 1 life.
- **Formation N (Military):** Whenever you attack, friendly units get +N/+N until end of turn.
- **Ambush N (Military):** When you are attacked, deal N damage to each opposing unit.
- **Barrage N (Military):** Whenever you attack, deal N damage to each opposing unit.
- **Dividend N (Commerce):** Whenever you deploy a unit, each opponent loses N life.
- **Brokerage N (Commerce):** Development: Pay 1 Commerce: Draw a card and each opponent gains N Debt (once each turn).
- **Tariff N (Commerce):** At the start of your turn, each opponent loses N life.
- **Levy N (Government):** When you are attacked, each opponent loses N life and you gain 1 Shield.
- **Garrison N (Government):** When you are attacked, friendly units get +N/+N until end of turn.
- **Fortify N (Government):** Whenever you deploy an infrastructure, gain N Shield.
- **Exploit N (Underworld):** Development: Lose N life: Draw that many cards and each opponent loses 1 life (once each turn).
- **Hit N (Underworld):** Whenever you attack, deal N damage to an opposing unit.
- **Poison N (Underworld):** Whenever you attack, each opponent loses N life.

The infrastructure-deployed trigger window (`infrastructure_deployed`) fires for the deploying player after an Infrastructure enters the battlefield under their control; triggered keywords/abilities owned by that player on their battlefield can respond. Retrofit's template uses a fixed 1-Industry activation cost and is used at amount 1 in Gen-1 alpha content. Brokerage adds Debt and Fortify/Levy grant Shield via the Gen-1 core-mechanics extension (§10.6).

Keywords are reusable closed-vocabulary ability templates with a numeric `amount` substituted at runtime; they are not per-card scripts and their values are provisional Gen-1 content tuned against simulations. A new keyword must be added to the rules glossary and to schema-validated keyword data before use in card data. Keywords are currently allowed on units, infrastructure, and Leaders only (not Directives or Operations).

10.5a **Parameter-free trigger conditions (Proposed, I-49/I-53/I-54):** triggered abilities and Operations may declare a schema-validated condition id evaluated against the trigger context. A null/empty condition always passes. Gen-1 defines:
- `destroyed_nontoken`: passes only for `unit_destroyed` when the destroyed card was not a token (used by **Spare Parts** so a dying Foundry Worker cannot retrigger itself).
- `another_card`: passes only when the trigger's subject card (`entered_instance_id` or `destroyed_instance_id`) is not the ability's own source card (used to prevent self-recursion on graveyard-entry triggers).
- `sacrificed_nontoken`: passes only for `unit_sacrificed`/`permanent_sacrificed`/`leader_sacrificed` when the sacrificed card was not a token.
Unknown condition ids fail closed (the trigger does not fire). Conditions cannot read hidden information.

10.5b **Trigger events (Proposed extensions):** in addition to the baseline events (`turn_started`, `turn_ended`, `attacked`, `attack_declared`, `unit_deployed`, `infrastructure_deployed`, `leader_deployed`, `leader_destroyed`, `unit_destroyed`), Gen-1 now supports `card_entered_graveyard` (once whenever a non-token card enters a player's Graveyard, scoped to that Graveyard's owner), `processing_left` (owner's card leaves Processing Zone), `unit_sacrificed`, `permanent_sacrificed`, and `leader_sacrificed` (I-53/I-54). Exact context/eligibility is described in §10.6b-§10.6d.

10.6 **Gen-1 core-mechanics extension (Proposed, pending designer confirmation; implemented in engine, DECISIONS I-48):** to differentiate factions beyond capacity ramp, the closed effect vocabulary adds `create_token`, `gain_shield`, `add_debt`, `pin_unit`, and `recover_unit` (validated by schema/validator and priced in `data/sim/card-cost-model.json`). These are deterministic, public unless noted, and use no new randomness.

- **Tokens:** `create_token` puts one or more token Units defined in `tokens.json` onto the controller's battlefield. Tokens enter ready with summoning sickness, may block, and otherwise behave as Units; when destroyed, returned to hand, or otherwise removed from the battlefield they cease to exist and are not put into a Graveyard or hand. Tokens are not part of decks and are created only by effects.
- **Shield:** each player has a visible Shield total starting at 0. `gain_shield` adds to it. When a player would be dealt damage (combat damage or `deal_damage_to_player`), Shield absorbs up to that much damage 1-for-1 and any remainder reduces life; Shield persists across turns until consumed. `lose_life` is not damage and ignores Shield. Shield is not a permanent and cannot be targeted.
- **Debt:** each player has a visible Debt total starting at 0. `add_debt` adds Debt to the target opponent(s). At the start of that player's next turn, after resources refresh, the player pays Debt from available resources of their primary faction, 1 resource per 1 Debt, up to what is available; the paid amount is removed from available resources and all Debt is then cleared (current implementation choice: any unpaid Debt is forgiven and logged, not carried over).
- **Pinned:** `pin_unit` marks an opposing battlefield Unit or Leader as pinned. A pinned Unit/Leader cannot attack or block. Pinning does not prevent activated abilities, being targeted, or being attacked. A pin clears when its controller's battlefield cards become ready at the start of that player's next turn, and when the card leaves the battlefield.
- **Graveyard recovery:** `recover_unit` moves the topmost Unit card (the most recently added Unit card) from the effect controller's Graveyard to their hand, skipping non-Unit cards; if no Unit is in the Graveyard the effect does nothing. The recovered card returns face-down in hand with ready/committed/summoning-sickness/damage cleared. Tokens never enter the Graveyard and cannot be recovered.

These five mechanics are **Proposed** as durable core rules and are currently tuned as provisional Gen-1 alpha content; exact card assignments, costs, and Debt-unpaid behavior remain open to designer feedback and playtest/simulation tuning.

10.6a **Exile, blink, death prevention, and return (Proposed, I-52):** each player has a public, face-up **Exile** zone (outside all other zones; included in canonical state/replay). `exile` moves a target battlefield permanent or Graveyard card to its owner's Exile; tokens cease to exist instead; hidden face-down Operations cannot be targeted; exiling is never destruction/death and emits no destruction/death triggers, and an exiled Leader does not increase its redeployment tax. Exiled cards cannot be recovered, returned, or revived by ordinary Graveyard/hand effects; only exile-specific effects can move them. `blink` exiles a friendly battlefield permanent and immediately returns that same card to the battlefield face-up, ready with summoning sickness, reset damage/commit/pin/temporary effects while preserving permanent stat modifications and `exile_on_death`; it emits leave/enter/deployment events for trigger purposes (`via: blink`) and blinking a token removes it permanently. `exile_on_death` (duration `permanent`, `until_end_of_turn`, or `while_source_on_battlefield`) marks a permanent so destruction effects/lethal damage exile it instead (no Graveyard, no destruction triggers, no Leader tax; sacrifice and return are unaffected). `return_from_exile` moves an exiled card to its owner's hand (Leader: Leader Zone) with that owner's normal cleanup; it is not a deployment trigger. Exile is public in PlayerView. For `each` effects, schema target specs may declare `optional: true` to allow the effect to resolve with zero matching targets (e.g., `Writ of Exile` returning zero cards from an empty Exile); when omitted, `each` card effects still require at least one legal target before play/resolution.

10.6b **Processed-pile reclaim and movement (Proposed, I-51):** `reclaim_processed` deterministically moves up to `count` cards from the acting player's Processing Zone (topmost/newest first; optional `faction` filter) to `hand` (default), `graveyard`, `battlefield` (enters ready with summoning sickness), or `deck_top`. `move_from_processing` is a targeted version (`own_processed` default, `opposing_processed`, `any_processed`; `each` moves all matching) with the same destinations. Both remove the processed card's granted capacity via §3.4, clear `processed_faction`/damage/commit/pin, and emit `card_reclaimed`; leaving Processing Zone queues `processing_left` for the pile owner. Destination cleanup: hand face-down normal; Graveyard face-up; battlefield normal deploy state; deck top face-down at front of deck. Tokens somehow in Processing Zone vanish on the way out (except battlefield). A card left in Processing Zone stays there indefinitely unless explicitly moved.

10.6c **Graveyard-source triggers and graveyard-entry events (Proposed, I-53):** a triggered ability may declare `source_zone: graveyard` (default battlefield; valid only on triggered abilities of Units/Infrastructure, not Leaders/Operations/Directives/Tokens). Such an ability functions only while its card is in its owner's public Graveyard; it is collected in normal trigger windows after Operations/battlefield abilities in deterministic per-seat order, with APNAP and player-chosen `trigger_order`, and triggers `once_per_turn` when applicable. If the source leaves the Graveyard before resolution, the trigger fizzles. `card_entered_graveyard` fires once whenever a non-token card enters a player's Graveyard (destroyed/played/discarded/resolved/consumed paths), scoped to that Graveyard's owner; it excludes tokens and cards leaving Graveyard, and a card's own graveyard-source ability sees its own entry unless it declares `condition: another_card`.

10.6d **Sacrifice (Proposed, I-54):** `sacrifice` moves a legal permanent from the battlefield without destruction. Scopes include controller-side (`self`, `friendly_unit`, `friendly_leader`, `friendly_infrastructure`, `friendly_permanent`) and forced/opponent-side (`opposing_unit`, `opposing_infrastructure`, `any_unit`, `any_infrastructure`, `any_permanent`), plus `each`. Tokens cease to exist (never enter Graveyard); non-Leader non-tokens go to their owner's Graveyard; a sacrificed Leader goes to its controller's Leader Zone with +2 generic tax. Sacrifice is not destruction: it emits `unit_sacrificed` (units/token units), `permanent_sacrificed` (infrastructure/other non-Leader permanents), and `leader_sacrificed` + `permanent_sacrificed` (Leaders), with context for sacrificed instance/token/controller/owner; the sacrificing/controller player receives those triggers (including forced-sacrifice victims), and destroy-only triggers/effects do not fire. Sacrificed permanents are removed before trigger collection so they cannot trigger themselves. `sacrificed_nontoken` condition filters token sacrifices. True sacrifice-as-resource-cost (target chosen before payment) is deferred; abilities may include `sacrifice` as an effect and legal-action validation ensures targets exist.

10.6e **Generic resource pool (Proposed, I-55):** as in §3.1-§3.3, every player has a neutral generic resource (`capacity`/`available`); added-capacity effects currently used by Gen-1 content (Overclock, Salvage, Foreman Halden, Assembly Line, Rolling Overtime) grant generic capacity instead of faction capacity; processing still grants colored faction capacity. Generic capacity pays only generic cost portions; colored pips still require their faction resource; Debt is paid only from primary-faction available resources. `ResourceIds` include `generic`; deck/faction validation and card cost pips remain restricted to the five real factions.

---

## 11. Information and randomness

11.1 All random choices use the engine's seeded random number generator. No card, bot, or UI may make a random choice outside it.

11.2 Random selection from a hidden zone reveals only what the rules or effect require; the result is logged publicly as needed.

11.3 A player may not target a hidden card by identity unless an effect explicitly permits searching/revealing it.

---

## 12. Open rules questions

P-01..P-10 are accepted as the M2 baseline (Rules Review 1, 2026-12-25). The items below remain genuinely open and must not be treated as final until resolved:

- **U-06 (M3 Core Loop Review):** starting life (30), opening hand (5), no-mulligan baseline, first-player-skips-first-draw compensation, blockers-commit rule, and unlimited blockers — confirm or tune after playtests.
- **U-05 (M2/M3):** Operation trigger window set, timing granularity, and whether auto-trigger or optional is the default per card; baseline is P-09.
- **U-08 (M6):** surrender/forfeit and reconnect timeout policy.
- **U-11 (post-slice):** whether a future Generation needs Order/instant-speed cards or a stack.
- **P-07 tuning:** Leader redeployment tax is +2 generic by baseline; revisit only with playtest/sim evidence.
- **U-13 tuning:** tier names, shared copy caps, and mana-worth ratios are provisional Gen-1 content values; revisit with playtest/sim evidence without changing the tier framework (P-16).

Resolved by Rules Review 1 baseline (no longer open): resource model (P-01), card types/no Order in Gen 1 (P-02), deck construction (P-03), timing/no stack/trigger order (P-05), combat structure/simultaneous damage (P-06), Leader tax direction (P-07 accepted with +2 generic override), Doctrine structure (P-08), Operation baseline (P-09), elimination/empty-deck timing (P-10).
