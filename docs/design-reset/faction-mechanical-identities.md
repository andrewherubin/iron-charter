# Faction Mechanical Identities — Gen-1 Reset Alpha

**Status:** Proposed (M4.1 design review pending); living document, sync at every milestone.

Each faction has a distinct loop of play, real weaknesses, and meaningful coalition value. Signatures are expressed through the **closed effect vocabulary** (no per-card code); they are machine-readable target scopes and trigger conditions.

---

## Industry

**Core loop:** Process creatures to generate resource capacity, then deploy large, tough units that benefit from processing synergies. Weakness: slow start; vulnerable to early aggression before processing engine is online.

**Signature mechanics (2–3):**

1. **`extra_processing`** (I-51) — When a unit is processed, add +1 capacity to the player's primary resource (beyond the standard processing gain). *Persistent static effect; eligible on any `card_processed` event.*

2. **`capacity_gained_from_processing`** (I-55) — Friendly units in the Processing Zone grant +1 capacity to the player's primary resource per turn. *Continuous aura; scope = controller.*

3. **`each` global effect** on operations: "Each of your processed units deals 1 damage to a target player when an operation is resolved." *Triggers once per operation resolution per processed unit.*

**Key weakness:** Processing consumes the unit — it leaves the battlefield and cannot be deployed again until retrieved. Countered by effects that destroy processed units or prevent processing.

**Coalition value:** Provides reliable capacity ramp for coalitions that need resources to play high-cost cards. Pairs well with factions that have expensive Leaders or high-impact doctrines.

**Sample signature cards (cost/tier placeholders):**

| Card | Cost | Tier | Effect |
|---|---|---|---|
| `ind_i_processing_plant` | 2 | tier_1 | **When processed:** Gain 2 capacity. *extra_processing* |
| `ind_u_arsenal` | 4 | tier_2 | **At the start of your turn:** If you have 3+ processed units, draw a card. *each* on operation resolve |
| `ind_leader_guildmaster_orla_vey` | 5 | leader | **Once per turn:** When you process a unit, add 1 capacity. *persistent* |

---

## Military

**Core loop:** Deploy units with high power/toughness, declare aggressive attacks, use blocking and combat tricks to survive. Weakness: limited resource diversity; overcommitting to units can leave operations undefended.

**Signature mechanics (2–3):**

1. **`must_be_blocked`** (P-16 variant) — Units with this keyword must be assigned a blocker if possible during combat declaration. *Target scope: defending player's units.*

2. **`damage_taken_combat` → `life_lost_self`** conversion: "Damage dealt to this unit by combat assigns that much life loss to its controller at the end of the combat phase." *Triggered effect; controller-centric.*

3. **`each` global effect** on attack: "Each of your attacking units that deals combat damage to a player creates a 1/1 Citizen token." *Triggered effect per attacker.*

**Key weakness:** No built-in resource generation; must kill opponents quickly before board stalls. Countered by effects that prevent combat damage or grant invulnerability.

**Coalition value:** Provides durable front-line presence for coalitions that want to pressure multiple fronts. Pairs well with Commerce for resource-heavy doctrines.

**Sample signature cards:**

| Card | Cost | Tier | Effect |
|---|---|---|---|
| `mil_i_veteran_soldier` | 3 | tier_1 | **Must be blocked.** *must_be_blocked* |
| `mil_u_command_post` | 4 | tier_2 | **At the end of combat:** Target player loses 2 life. *damage → life_lost_self* |
| `mil_leader_kessler` | 5 | leader | **While you have 3+ units:** Your attacking units have +1 power. *aura* |

---

## Commerce

**Core loop:** Play directives and operations to generate mana/value, deploy economy-focused units, and out-resource opponents. Weakness: units are typically fragile; heavy reliance on directives can be slow against fast aggro.

**Signature mechanics (2–3):**

1. **`spend_resource`** (I-19) — Pay 1 resource of any type to draw a card. *Cost payment effect.*

2. **`each` global effect** on directive play: "Each time you play a directive, add 1 mana to your primary resource." *Triggers on `play_directive` action.*

3. **`extra_activation`** (I-52) — Once per turn, activate an additional ability on a unit or leader. *Bounded activated ability extension.*

**Key weakness:** Directives are vulnerable to counterplay (e.g., destroy directives, suppress abilities). Aggro decks can race before the economy engine reaches critical mass.

**Coalition value:** Generates extra resources and card advantage for coalitions that need to splash colors or play high-cost cards from both factions. Pairs well with Military for combined aggression+economy.

**Sample signature cards:**

| Card | Cost | Tier | Effect |
|---|---|---|---|
| `com_i_broker` | 2 | tier_1 | **Cost:** Spend 1 resource → draw a card. *spend_resource* |
| `com_u_exchange` | 3 | tier_2 | **At the start of your turn:** If you have 5+ total mana spent this turn, create a 1/1 Citizen token. *each* on turn start |
| `com_leader_sable` | 5 | leader | **Once per turn:** Activate an extra ability on a unit. *extra_activation* |

---

## Government

**Core loop:** Set face-down operations, trigger reveal windows, use political leverage and control effects to dictate the pace of the game. Weakness: operations are face-down and slower to resolve; control effects can be bypassed by aggressive unit deploy.

**Signature mechanics (2–3):**

1. **`extra_processing`** (I-51, shared keyword) — When a unit is processed, add +1 capacity. *(Government uses this differently: processing a non-token unit creates a face-down operation instead of sending it to the Processing Zone.)*

2. **`operation_set`** face-down mechanics: "Set an operation face-down for 2 resource. At the start of your next turn, reveal it and execute its effect." *Persistent triggered ability with hidden state.*

3. **`each` global effect** on doctrine activation: "Each of your face-down operations deals 1 damage to a target player when a doctrine is activated." *Cross-trigger between operations and doctrines.*

**Key weakness:** Face-down operations are slower and can be disrupted by effects that remove face-down cards. Control decks must protect their operation setup.

**Coalition value:** Provides control and political leverage for coalitions that want to limit opponents' options and dictate game tempo. Pairs well with Underworld for hybrid control+deathstyles.

**Sample signature cards:**

| Card | Cost | Tier | Effect |
|---|---|---|---|
| `gov_i_legislature` | 3 | tier_1 | **Cost:** Set an operation face-down for 2 resource. *operation_set* |
| `gov_u_bureaucracy` | 4 | tier_2 | **At the start of your turn:** Reveal a face-down operation. *persistent* |
| `gov_leader_harrow` | 5 | leader | **Once per turn:** Target player discards a card. *control effect* |

---

## Underworld

**Core loop:** Deploy units with "death trigger" or "when destroyed" effects, use exile mechanics to recycle resources, and apply pressure through debt and pin effects. Weakness: units are generally weak individually; heavy reliance on graveyard/exile can be hate-drafted.

**Signature mechanics (2–3):**

1. **`exile` / `return_from_exile`** (I-52) — When a unit is destroyed, exile it. Pay 1 resource: return an exiled card to the battlefield under your control. *Activated ability with exile zone.*

2. **`debt_added`** — Deployed units give the controller 1 debt at the start of their turn. *Persistent static effect.*

3. **`each` global effect** on unit destruction: "When a unit is destroyed, target player gains 1 debt." *Cross-player debt spread on death.*

**Key weakness:** Individually weak units; relying on graveyard recursion means cards can be exiled (removed from game) by certain effects. Deck-building must balance death triggers with resilient threats.

**Coalition value:** Provides inevitability through recursion and debt pressure for coalitions that want to grind down opponents over a long game. Pairs well with Government for control+recursion hybrids.

**Sample signature cards:**

| Card | Cost | Tier | Effect |
|---|---|---|---|
| `und_i_corpse_trawler` | 2 | tier_1 | **When destroyed:** Exile it. *exile on destroy* |
| `und_u_necropolis` | 4 | tier_2 | **Pay 1 resource:** Return an exiled unit to the battlefield. *return_from_exile* |
| `und_leader_the_crime_lord` | 5 | leader | **At the start of your turn:** Each opponent gains 1 debt. *debt_added* |

---

## Coalition Identity — Ordered Pairings

Each ordered pair (A-primary, B-secondary) gets a unique strategic incentive. These are **optional** cards, not mandatory, but should give each pairing a distinct feel.

| Ordered Pair | Primary Faction | Secondary Faction | Signature Incentive |
|---|---|---|---|
| Industry / Military | ind | mil | Process + combat: processed units get +1 power during combat. |
| Military / Industry | mil | ind | Combat + processing: units that deal combat damage are processed. |
| Industry / Commerce | ind | com | Processing + spend: processed units generate resources for `spend_card` effects. |
| Commerce / Industry | com | ind | Spend + processing: `spend_resource` effects trigger processing. |
| Military / Commerce | mil | com | Combat + directives: attacking units grant resource when directives are played. |
| Commerce / Military | com | mil | Directives + combat: playing directives gives units +1 power this turn. |
| ... (15 more ordered pairings) | | | |

**Design note:** The ordered pairing incentives should be **card-optional** — they provide a "payoff" when both factions are represented in a deck, but decks function fine mono-faction. The incentive mechanics use the existing effect vocabulary (e.g., `each` globals, static auras, triggered abilities with target scopes).

---

**Next steps (M4 planning):**

1. **M4.1 — Faction mechanical identities:** Finalize the above signatures, map each to specific effect IDs in the vocabulary registry, and write tests for each mechanic.

2. **M4.2 — 15 Doctrines (3 per faction):** Design each Doctrine as a persistent effect + optional activated ability, using the passive-first Model B (E-07/P-08 amendment). Draft card text and validate against schema.

3. **M4.3 — 2 Leaders per faction:** Finalize Leader cards with distinct build-around incentives, ensuring passive/triggered defaults and the two activated exceptions (Master of Works Exert, Broker Vex Spend-2-Leverage).

4. **M4.4 — 150-card Gen-1 pool:** Author cards that implement the signature mechanics across all five factions, respecting tier caps, copy limits, and the 20 ordered coalition card cycle.

5. **M4.5 — Ordered coalition test matrix:** Run simulation pods for all 20 ordered pairings (A+B vs B+A) and verify meaningful differences in play patterns and win conditions.

6. **M4.6 — Deck validation:** Ensure 40-card deck limits, copy limits, primary/secondary/dual faction limits, and Leader/Doctrine eligibility all work correctly with the new mechanics.

7. **M4.7 — Pre-match flow:** Implement faction → primary/secondary → Leader → Doctrine → deck selection UI flow, with preset coalition decks for all 20 orderings.

8. **M4.8 — Content linting:** Schema validation, localized names, text-to-effect consistency, and missing-art-placeholders checks.

---
*This document is under active design. All signatures, costs, and card texts are provisional and subject to playtest data. Update at every milestone gate.*