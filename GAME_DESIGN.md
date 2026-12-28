# Iron Charter — Game Design

Status: **Canonical design summary.** Normative mechanics live in [`GAME_RULES.md`](GAME_RULES.md) once approved. Original handoff is preserved in [`docs/design-brief.md`](docs/design-brief.md).

---

## 1. Vision

**Iron Charter** is a faction-based fantasy strategy card game about competing organizations trying to gain control of a capital city in a dark industrial world.

Players do not simply assemble collections of fantasy creatures. They build and command an **organization**: choose its strategic doctrine, select its leader, develop productive and institutional capacity, deploy personnel and infrastructure, set plans in motion, and fight for position against rival organizations.

The capital is perpetually contested. No faction owns it canonically across the competitive game. A future roguelike campaign may let an underdog rise to take the capital, but that is a separate mode and never imposes a canonical outcome on competitive play.

### Highest-priority principle

**Gameplay comes first.** Factions and lore exist to make interesting play, not to enforce realistic institutional stereotypes. Every faction is judged on:

1. Distinct feel in play.
2. Recognizable mechanics and strategic decisions.
3. Meaningful strengths and weaknesses.
4. Multiple viable strategies.
5. Competitive parity against all factions.
6. Interesting coalition possibilities.

The Military faction does not need to be the best at every kind of combat; Government is not automatically the best at control; Commerce is not merely card draw and resources. Faction identity comes from **how** an organization creates and converts advantage.

---

## 2. Setting

- **Genre:** dark industrial fantasy. Arcane machinery, ancient magical institutions, magical infrastructure, constructs, dragons, and other mythical creatures coexist with humans, dwarves, elves, goblins, and other species.
- **Magic:** fundamental and varied, as pervasive as in Magic: The Gathering. Every faction interacts with magic in its own way. Magic is not a rare novelty.
- **Species:** species are not factions. Factions are institutional. Species associations and synergies may exist but stay secondary to faction identity.
- **Tone:** political, economic, and military struggle among institutions; not a simple good-vs-evil war.

The working title **Iron Charter** refers to the contested charter of the capital: the institutional prize that competing organizations fight to write, hold, or remake. It is a thematic frame, not a fixed win condition in the baseline rules.

---

## 3. Generations and formats

- Releases are grouped into **Generations** — thematic snapshots of the world with their own card pool and legality.
- Releasing a new Generation never invalidates older cards; older Generations remain playable in their own formats.
- Generations are **not chronological**. A later release may depict an earlier or alternate snapshot.
- A Generation may introduce, remove, split, merge, or transform factions.
- Distinctions:
  - **Faction archetype:** reusable gameplay identity (e.g., Industry).
  - **Faction incarnation:** a specific organization in a specific Generation.
  - **Generation:** card pool and thematic snapshot.
  - **Card:** a playable object in a Generation, optionally tied to an incarnation.
- A recurring archetype keeps recognizable mechanical DNA without requiring the same organization, species, or cards.

**Current scope:** Generation 1 vertical slice only. Future Generations are intentionally not designed yet.

---

## 4. The five First-Generation factions

All factions share the foundational game rules. No faction exclusively owns deploying units, generating resources, drawing cards, interacting with infrastructure, manipulating opponents, attacking, or defending. The identity of each faction is the source of its advantage and the loop it rewards.

### Industry — Productive Capacity

- **Identity:** the productive engine of society: manufacturing, labor organization, engineering, infrastructure, and scaling.
- **Core loop:** invest in capacity, build productive assets, and convert compounding output into battlefield and economic advantage.
- **Strengths:** scaling, efficient deployment, manufacturing, mass production, and aggressive production-driven starts.
- **Weaknesses:** investments take time and can be disrupted; productive capacity may be hard to convert into other forms of advantage; some builds trade flexibility for efficiency.
- **Strategic range:** must support both aggressive and long-term plans.
- **Illustrative Doctrine postures (from handoff):** Mass Production, Industrial Consolidation, Artificer Guilds.

### Military — Organized Force

- **Identity:** organized force as an institution — command, coordination, discipline, force projection, security, military institutions, and specialized forces.
- **Core loop:** create coordinated structures where units and commands support each other more than their raw statistics suggest.
- **Strengths:** coordination, force projection, tactical combat, disciplined formations.
- **Weaknesses:** coordination can be disrupted; over-specialized forces can be outmaneuvered or out-scaled.
- **Design warning:** do not reduce Military to "creatures with bigger stats" or make it automatically the strongest faction in every combat dimension.

### Commerce — Economic Relationships

- **Identity:** exchange and economic relationships: capital, investment, contracts, trade, distribution, negotiation, and financial leverage.
- **Core loop:** create, redirect, allocate, and extract value through relationships and obligations.
- **Strengths:** flexibility, resource conversion, deal-making, leverage across the board.
- **Weaknesses:** needs partners or commitments to realize value; vulnerable when the opponent refuses favorable exchanges or breaks the value chain.
- **Design warning:** not simply "draws the most cards" or "generates the most resources."

### Government — Institutional Authority

- **Identity:** institutional authority: administration, legitimacy, law, regulation, taxation, bureaucracy, coordination, political influence, and public infrastructure.
- **Core loop:** build institutions that exercise authority and shape the rules of engagement.
- **Strengths:** durable structures, taxation/regulation engines, coordinated public assets, legitimacy payoffs.
- **Weaknesses:** institutions can be slow, expensive, or dependent on conditions staying favorable; vulnerable to irregular attacks on their foundations.
- **Design warning:** not just restrictive control mechanics.

### Underworld — Illicit Networks

- **Identity:** illicit networks and unofficial power: information, deception, infiltration, smuggling, exploitation, sabotage, black markets, informal influence, and unconventional access.
- **Core loop:** operate outside formal systems — exploit hidden information, unofficial routes, and asymmetric pressure.
- **Strengths:** agility, information advantage, targeted disruption, unconventional resource access.
- **Weaknesses:** fragile or conditional assets; less durable in straightforward symmetric fights.
- **Design warning:** not merely sacrifice, graveyard recursion, or generic disruption.

> Detailed faction mechanics, signature systems, Doctrine designs, and card designs are produced during M4 within these boundaries. Anything not in the handoff is a proposal until reviewed.

---

## 5. Doctrines and Leaders

### Doctrines

Before a match, each player selects a **Doctrine** tied to their primary faction. A Doctrine represents the organization's strategic philosophy and combines:

- a **persistent strategic effect**; and
- a meaningful **activated ability** with a real cost, restriction, or limitation.

A Doctrine must change how the faction is played, not merely add a small numerical bonus. Example Industry postures: low-cost mass deployment, long-term productive development, or specialized engineering.

### Leaders

A **Leader** is a separate pre-match selection: the individual directing the organization. The Leader must belong to the primary faction. A deployed Leader participates in the game as a unit-like permanent with abilities. Destroying a Leader does not eliminate its controller; it returns to the Leader Zone and becomes more expensive to redeploy (incremental tax).

Leader and Doctrine are separate choices (the base proposal is that they combine freely within the primary faction; see U-03).

---

## 6. Coalitions

Most decks are **coalitions** of two factions; mono-faction decks are also legal.

- The **primary faction** establishes the organization's identity and strategic direction.
- The **secondary faction** adds substantial capabilities and changes how the primary operates.
- Order matters:
  - *Industry + Commerce:* an industrial organization using commercial capital and distribution to expand productive capacity.
  - *Commerce + Industry:* a commercial organization using industrial production as an instrument of investment and market power.
- **Maximum two factions.** No third-faction splash.
- **Hierarchy:**
  - Leader: primary faction only.
  - Senior leadership: primarily primary faction; dual-faction cards may hold senior roles.
  - Middle management and general personnel: both factions, with substantial secondary representation allowed.
- **Dual-faction cards** represent genuine institutional integration. They create synergies and are valuable to the matching coalition, but are not mandatory for it to function.

### Ordered coalition foundation

| Primary | Secondary | Organizational concept |
| --- | --- | --- |
| Industry | Military | Military-industrial organization |
| Military | Industry | Military-driven industrial development |
| Industry | Commerce | Industrial combine |
| Commerce | Industry | Commercial organization using production |
| Industry | Government | State-directed industrial organization |
| Government | Industry | Government with industrial capacity |
| Industry | Underworld | Shadow industry |
| Underworld | Industry | Criminal industrial syndicate |
| Military | Commerce | Commercially financed military |
| Commerce | Military | Military-backed commercial enterprise |
| Military | Government | State military |
| Government | Military | Government-led security apparatus |
| Military | Underworld | Irregular military network |
| Underworld | Military | Paramilitary syndicate |
| Commerce | Government | State-managed economy |
| Government | Commerce | Chartered commercial institution |
| Commerce | Underworld | Black-market enterprise |
| Underworld | Commerce | Commercial criminal network |
| Government | Underworld | Covert state network |
| Underworld | Government | Captured or corrupted institutions |

### Coalition design requirements

- Every faction has something valuable to offer every other faction.
- Every faction gains something meaningful from every other faction.
- No pair is inherently undesirable and no faction is always the superior partner.
- Coalitions produce interesting combinations without erasing the primary faction's identity.
- Both halves contribute meaningful portions of the deck while the primary remains dominant.

**Proposed implementation (P-11):** a 20-card "coalition cycle" — one ordered dual-faction card per primary/secondary pairing — plus a smaller set of shared duals. The cycle gives each ordered pairing a signature payoff; shared duals support both orderings.

---

## 7. Card layers

The card system represents different layers of an organization. Working type names:

| Type | Role |
| --- | --- |
| **Leader** | The individual directing the organization; starts in the Leader Zone, deployable, carries abilities. |
| **Unit** | Personnel, creatures, constructs, and forces. Power and toughness. |
| **Infrastructure** | Persistent facilities, institutions, equipment, and assets. |
| **Directive** | One-shot proactive effect played during your Development Phase. |
| **Operation** | A trap: pay cost to set face-down (upside down) in your Operation Zone. It triggers and resolves automatically when its condition is met, with no player intervention. |

Doctrines sit outside the deck and are always active.

**Baseline simplification (P-02):** no separate instant-like "Order" type. Reactive play comes from Operations and triggered abilities. This keeps timing simple and makes pre-investment the main way to act on the opponent's turn.

### Design texture

- Every card belongs to a Generation and has factions among the five.
- Card effects use machine-readable targeting scopes and a controlled effect vocabulary.
- Cards should create recognizable organizational stories: a factory line, a command staff, a trade contract, a tax office, a smuggling route — but mechanics come first.
- Species are flavor and occasional secondary synergy, never a faction requirement.

---

## 8. Resources, Processing, combat, and victory

The complete proposed ruleset is in [`GAME_RULES.md`](GAME_RULES.md). Its pillars:

- **Processing:** once per turn, convert a card from hand into persistent faction-colored resource capacity. The card is set aside face-up, not destroyed, and never deployable. This is the central hand-as-resource decision: every card is also potential infrastructure.
- **Life and victory:** each player has independent life (proposed 30). FFA: last surviving player wins. Teams: a team loses when all its players are eliminated. Destroying a Leader is not an automatic win.
- **Combat:** units and Leaders can attack; all attackers and their targets are declared together atomically; each attacker targets an opposing living player; attacking and blocking commit units; all defending players submit their complete blocker sets simultaneously with pending submissions hidden until every defender has submitted, then the block set is applied and revealed together; multiple blockers may block one attacker; damage is simultaneous and clears at end of turn. No lanes or positioning grid.
- **Turn structure:** Start → Draw → Development → Combat → Post-Combat Development → End (two Development Phases sharing turn allowances). Active-player actions with explicit out-of-turn windows for simultaneous blocking and Operations; no general stack.

---

## 9. Modes and players

- 1v1, 2v2, 3v3, and free-for-all; 2–6 players.
- Any mixture of human and CPU players.
- Each player independently owns Leader, Doctrine, deck, hand, resources, battlefield, Operations, discard, life, and defeat state.
- Team identity is separate from player identity; teammates do not share resources, hands, or battlefields by default, and may use different factions.
- Sequential turns; eliminated players are skipped.
- Teammates cannot attack each other. The targeted player normally assigns blockers. Teammates do not block for each other unless a card explicitly permits it.

Full details are in [`GAME_RULES.md`](GAME_RULES.md) §1 and §6.

---

## 10. CPU, simulation, and balance

- CPU players are first-class participants using the same legal-action API as humans, with no hidden information and no separate rules path.
- The engine runs headlessly for automated card testing, matchup simulation, AI testing, regression testing, and balance analysis.
- The balance pipeline evaluates cards in context: win-rate contribution, inclusion, synergies, matchup impact, and format. Costs and numbers are iterated from simulation evidence, not intuition alone.
- Performance targets are defined in [`TESTING.md`](TESTING.md); target guardrails are Proposed P-12.

---

## 11. Product principles

- A complete, playable vertical slice is worth more than an elaborate but incomplete interface.
- Functional clarity in the interface comes before visual polish.
- Modular, testable, data-driven systems; avoid premature optimization for hypothetical features.
- Keep the first Generation focused. Future Generations, campaigns, and meta systems are built on the foundation later, not before it works.
