# Original Design Handoff — “Metropolis”

> Source material from the designer, preserved for reference. The project has since been renamed **Iron Charter** in this repository. Design content is unchanged; the original title `METROPOLIS` and project name are retained here for provenance.
>
> Where this brief and later accepted entries in `DECISIONS.md` differ, the accepted decision supersedes the brief. Where the brief marks something as a proposal or leaves it open, it is still a proposal or open question.

---

## METROPOLIS

### Complete Game Design & Engineering Handoff

Project: Metropolis
Engine: Godot 4.x
Primary objective: Build a modular, testable, multiplayer-capable digital collectible card game with a simulation-driven card design and balancing pipeline.

---

## 1. Project Vision

Metropolis is a faction-based fantasy strategy card game centered around competing organizations attempting to gain control of a capital city.

The setting is a dark industrial fantasy world containing sprawling cities, competing institutions, arcane machinery, ancient magic, fantastical species, magical creatures, and powerful political and economic organizations.

The gameplay is inspired broadly by games such as Magic: The Gathering, but the central identity should be different:

Players are managing and commanding organizations, not simply assembling collections of fantasy creatures.

The game should emphasize:

- Strategic development and resource allocation.
- Building and managing an organization.
- Distinct faction gameplay.
- Political and economic competition.
- Tactical combat.
- Coalition-building.
- Long-term strategic planning.
- Meaningful decisions throughout a match.

The capital is perpetually contested. There should not be a definitive canonical faction that owns it across the competitive game.

A possible future roguelike campaign could follow a relatively insignificant faction leader building an organization and eventually taking the capital. This is a separate game mode and must not impose a canonical outcome on competitive play.

### 1.1 Highest-priority design principle

Gameplay comes first.

Factions and lore exist to support gameplay. They are not independent design objectives.

Do not constrain a faction’s mechanics because they seem unrealistic for its real-world institutional counterpart.

For example, the Military faction does not need to be strongest at combat in every possible dimension, nor does Government need to be best at control simply because those associations seem thematically appropriate.

Instead, evaluate every faction according to:

1. Does it feel distinct to play?
2. Does it have recognizable mechanics and strategic decisions?
3. Does it have meaningful strengths and weaknesses?
4. Does it have multiple viable strategies?
5. Can it compete effectively against the other factions?
6. Does it create interesting coalition possibilities?

Competitive parity and mechanical identity are more important than lore consistency.

Do not sacrifice interesting gameplay to maintain fictional plausibility.

---

## 2. Development Philosophy

The project should be developed collaboratively with a coding agent.

The human designer establishes:

- Core gameplay vision.
- High-level mechanics.
- Faction identities.
- Strategic constraints.
- Major gameplay decisions.
- Desired player experience.

The coding agent is responsible for:

- Translating concepts into implementable mechanics.
- Creating individual cards.
- Assigning card costs and numerical values.
- Designing initial card pools.
- Implementing the game engine.
- Building AI opponents.
- Running automated simulations.
- Identifying balance problems.
- Iterating on card designs and balance.
- Creating and maintaining tests.
- Making reasonable technical decisions.

Do not require the human designer to manually design every card or assign every statistic.

The agent should take initiative within the established design boundaries.

When a gameplay decision is genuinely unresolved, the agent should:

1. Identify the decision.
2. Explain why it matters.
3. Present a recommended approach.
4. Document any temporary assumption.
5. Keep the implementation configurable or replaceable where practical.

Do not silently turn proposals into established rules.

---

## 3. World and Setting

### 3.1 Genre

Dark industrial fantasy.

The setting should naturally support:

- Magical industrial infrastructure.
- Arcane engineering.
- Ancient magical institutions.
- Constructs and artificial beings.
- Dragons and other mythical creatures.
- Humans, dwarves, elves, goblins, and other fantasy species.
- Magical resources and commodities.
- Political institutions.
- Commercial empires.
- Military organizations.
- Criminal networks.
- Supernatural warfare.

Magic is a fundamental force of the world, not a rare novelty.

Magic should be as prominent and varied as it is in Magic: The Gathering. It can appear through spells, creatures, equipment, artifacts, institutions, infrastructure, and other gameplay elements.

Magic is not exclusive to any faction. Every faction should be able to interact with magic in ways that suit its gameplay identity.

Not every individual is a powerful magic user, but magical capabilities should be commonplace enough to shape the world.

### 3.2 Species

Different species coexist.

Examples include:

- Humans.
- Dwarves.
- Elves.
- Goblins.
- Constructs.
- Dragons.
- Other fantasy species.

Factions are primarily institutional, not racial or species-based.

Each faction may have recognizable species and cultural associations, but species should not dictate faction membership.

Species synergies may exist, but they should generally be secondary to faction identity. Avoid making a faction strategy dependent on assembling a particular species.

---

## 4. Generations and Formats

Card releases are grouped into Generations.

Each Generation represents a distinct thematic snapshot of the world and has its own card pool.

### 4.1 Generation rules

- Generations define card legality and formats.
- Releasing a new Generation does not invalidate older cards.
- Older Generations remain playable in their own formats.
- Each Generation can introduce factions, cards, themes, and mechanics.
- Shared core rules should remain consistent.
- New mechanics should extend the existing game rather than require an entirely separate rules engine.

Generations are not necessarily chronological.

Generation B being released after Generation A does not mean it represents a later point in fictional history. Each is simply another snapshot of the world.

This allows considerable thematic freedom.

### 4.2 Evolving political landscape

Factions may:

- Emerge.
- Disappear.
- Split.
- Merge.
- Fundamentally change.

Do not assume every faction exists in every Generation.

Distinguish between:

- Faction archetype: A reusable gameplay identity.
- Faction incarnation: A particular organization appearing in a particular Generation.
- Generation: A distinct card pool and thematic snapshot.
- Card: An individual playable object belonging to a Generation and, where applicable, a faction incarnation.

A recurring archetype should retain recognizable mechanical DNA without requiring identical organizations, species, or cards.

Do not over-engineer future Generations at this stage. Prioritize a complete and enjoyable first Generation.

---

## 5. First Generation Faction Architecture

The initial conceptual roster contains five factions.

These are broad institutional identities, not finalized organization names or lore.

### 5.1 Industry — Productive Capacity

Industry represents the productive engine of society.

Its identity combines:

- Production.
- Labor organization.
- Manufacturing.
- Engineering.
- Innovation.
- Infrastructure.
- Scaling.

The central gameplay concept is building a productive engine that becomes increasingly powerful as the game progresses.

Potential strengths:

- Developing productive capacity.
- Compounding advantages.
- Efficient deployment.
- Manufacturing assets.
- Mass deployment.
- Aggressive strategies based on production and overwhelming numbers.

Potential limitations:

- Investments can be disrupted.
- Production may require time.
- Productive capacity may be difficult to convert into other kinds of advantage.
- Flexibility may be lower in some strategies.

Industry should support multiple strategic approaches, including aggressive and long-term strategies.

Illustrative Doctrine concepts:

- Mass Production.
- Industrial Consolidation.
- Artificer Guilds.

These are examples, not finalized Doctrines.

### 5.2 Military — Organized Force

Military represents organized force.

Its identity should extend beyond having the largest or strongest individual units.

Potential areas of expression:

- Command and coordination.
- Discipline.
- Force projection.
- Battlefield organization.
- Security.
- Military institutions.
- Specialized forces.

Military should have a distinct gameplay engine. Avoid reducing it to generic powerful creatures or superior combat statistics.

### 5.3 Commerce — Economic Relationships

Commerce represents exchange and economic relationships.

Potential areas of expression:

- Capital.
- Investment.
- Contracts.
- Trade.
- Distribution.
- Resource allocation.
- Negotiation.
- Commercial relationships.
- Financial leverage.

Commerce should not simply be the faction that draws the most cards or generates the most resources.

Its identity should emerge from how it creates, redirects, allocates, and extracts value through economic relationships.

### 5.4 Government — Institutional Authority

Government represents institutional authority.

Potential areas of expression:

- Administration.
- Legitimacy.
- Law.
- Regulation.
- Taxation.
- Bureaucracy.
- Institutional coordination.
- Political influence.
- Public infrastructure.

Government should not be reduced to restrictive control mechanics.

Its identity should emerge from how it creates and exercises authority through institutions.

### 5.5 Underworld — Illicit Networks

Underworld represents illicit networks and unofficial systems of power.

Potential areas of expression:

- Information.
- Deception.
- Infiltration.
- Smuggling.
- Exploitation.
- Sabotage.
- Black markets.
- Informal influence.
- Unconventional access.

Underworld should not simply be the sacrifice, graveyard recursion, or disruption faction.

Its mechanics should create a distinctive gameplay experience based on operating outside formal systems.

### 5.6 Faction parity

All factions must be competitively viable.

Do not assume the faction identities imply fixed power rankings.

Each faction should:

- Have meaningful combat capabilities.
- Have access to shared foundational gameplay systems.
- Support multiple strategic approaches.
- Have recognizable strengths and weaknesses.
- Contribute something valuable to coalitions.
- Have interesting matchups against other factions.

The factions should not be rigidly restricted to particular actions.

For example, Industry can have powerful combat strategies, Commerce can deploy effective military forces, and Underworld can develop substantial infrastructure.

The distinction is how these factions accomplish things and what gameplay incentives they create.

---

## 6. Shared Mechanics and Faction Differentiation

All factions should share the foundational rules of the game.

No faction exclusively owns basic actions such as:

- Deploying units.
- Generating resources.
- Drawing cards.
- Interacting with infrastructure.
- Manipulating opponents.
- Attacking.
- Defending.

Faction identity should come from the source of advantage, gameplay loop, mechanics, and strategic incentives.

For example:

- Industry may create productive capacity.
- Commerce may extract and redirect value.
- Military may coordinate forces.
- Government may exercise institutional authority.
- Underworld may exploit information and unofficial networks.

These are conceptual identities, not exclusive mechanical permissions.

The proposed capability matrix should be treated as a loose design aid, not a numerical balancing formula or a rigid restriction.

Do not artificially restrict a faction to preserve thematic consistency.

---

## 7. Doctrines

The working name for the pre-match strategic selection system is Doctrine.

Each faction has multiple Doctrines.

Before a match, a player selects a Doctrine associated with their primary faction.

A Doctrine represents the strategic philosophy and institutional priorities of the organization.

### 7.1 Mechanical structure

A Doctrine combines:

- A persistent strategic effect.
- An activated ability.

Both should be meaningful.

An activated ability should have meaningful costs, restrictions, or limitations.

A Doctrine should meaningfully influence gameplay rather than provide a trivial numerical bonus.

### 7.2 Strategic variation

Doctrines change how a faction expresses its strengths, but should not fundamentally change what the faction is.

For example, Industry could support:

- Low-cost aggressive mass deployment.
- Long-term productive development.
- Specialized engineering and improvement.

These should feel like different strategies within Industry, not completely different factions.

Doctrines should preserve the faction’s recognizable capabilities and limitations.

### 7.3 Relationship to Leaders

Doctrine and Leader are separate concepts.

- Doctrine represents the strategic approach.
- Leader represents the individual directing the organization.

The Leader must belong to the primary faction.

The exact mechanical implementation of Leaders and Doctrines is delegated to the agent, within these constraints.

---

## 8. Coalition System

Most decks should be coalitions.

Players can construct:

- Mono-faction decks.
- Two-faction coalition decks.

A coalition has:

- One primary faction.
- One secondary faction.

Maximum faction count: two.

### 8.1 Primary and secondary identity

The primary faction establishes the organization’s identity and strategic direction.

The secondary faction provides substantial additional capabilities and changes how the primary faction operates.

Secondary access should not be merely a small splash.

Both factions should contribute meaningful portions of the deck.

However, the primary faction should remain dominant in the overall organizational identity.

The order matters.

Industry + Commerce should play differently from Commerce + Industry.

For example:

- Industry + Commerce: An industrial organization using commercial capital and distribution to expand productive capacity.
- Commerce + Industry: A commercial organization using industrial production as an instrument of investment and market power.

These are organizational distinctions, not fixed mechanical specifications.

### 8.2 Leadership hierarchy

The coalition should preserve primary-faction dominance, particularly at senior organizational levels.

Established constraints:

- Leader: Primary faction only.
- Senior leadership: Primarily primary faction, with some possible senior secondary roles.
- Middle management: Both factions.
- General personnel: Both factions, potentially with substantial secondary representation.

Dual-faction cards may occupy more senior positions than ordinary secondary-faction cards.

Leaders should remain primary-faction only unless explicitly approved otherwise.

### 8.3 Dual-faction cards

Dual-faction cards represent genuine institutional integration.

They may:

- Combine both faction identities.
- Be especially valuable to the corresponding coalition.
- Occupy more senior organizational roles.
- Create strategic synergies.

They should not be mandatory for a coalition to function.

### 8.4 Coalition design requirement

Every faction should have something valuable to offer every other faction.

Every faction should also gain something meaningful from every other faction.

Avoid a simple hierarchy in which certain factions are always superior or certain pairings are inherently undesirable.

Coalitions should produce interesting strategic combinations without erasing the primary faction’s identity.

### 8.5 Ordered coalition foundation

The following pairings are the thematic foundation for initial design.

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

These descriptions are conceptual starting points. The agent should translate them into distinct gameplay identities rather than simply implement the descriptions literally.

---

## 9. Core Card and Organization Concepts

The game should feel like commanding a political organization.

Units are important, but the game should not become a generic creature battler with industrial artwork.

The card system should support the organization’s different layers of operation.

Working terminology includes:

- Leader.
- Doctrine.
- Personnel or Unit.
- Infrastructure.
- Operations.
- Directives.
- Processing.

These are working names and may be improved.

Potential mappings:

- Creatures → Personnel / Units.
- Artifacts → Infrastructure.
- Instant-like effects → Orders.
- Sorcery-like effects → Directives.
- Enchantments → Institutions / Infrastructure.
- Trap-like effects → Operations.

Do not treat this mapping as finalized.

### 9.1 Operations

An Operations-like system has been discussed.

The basic concept is that players invest resources in advance and the effect triggers later.

This is preferred over relying excessively on instant-speed interaction.

Exact visibility, triggering, and resolution rules remain open.

### 9.2 Card design and balancing

The agent should generate individual cards and their numerical values.

Card balance must consider:

- Intrinsic card value.
- Cost.
- Statistics.
- Abilities.
- Conditional effects.
- Synergies.
- Faction context.
- Coalition context.
- Format context.

For example, an inexpensive unit with strong statistics may require a different cost if it also generates card advantage.

Do not assign values solely by intuition.

Build a balancing and simulation pipeline that can evaluate cards in context.

The agent should be able to:

- Generate card definitions.
- Validate them.
- Run automated games.
- Collect statistics.
- Identify overperforming and underperforming cards.
- Evaluate faction and coalition win rates.
- Iterate on card costs and effects.
- Preserve regression tests for previously discovered problems.

---

## 10. Resource and Processing System

A Processing mechanic has been discussed as a foundational resource concept.

The working concept is that players can process a creature from their hand to generate a persistent resource.

Processing is distinct from deploying or destroying a unit.

Working principles:

- A processed card enters a Processing Zone.
- Processing generates a persistent resource.
- The processed card is no longer available for deployment.
- Processing is not destruction.
- Processing should not automatically trigger death effects.
- Destroyed or sacrificed units go to the discard area instead.

The proposed resource model is faction-colored.

A processed creature generates a resource associated with its faction.

For multicolor creatures, the precise color-selection behavior remains unresolved.

The following details are not yet finalized:

- Exact number of processing actions per turn.
- Whether processing is always limited to one card.
- Resource exhaustion and refresh behavior.
- Multicolor resource selection.
- Starting resource state.
- Cost representation.
- Generic versus faction-specific costs.

The agent should propose a complete, coherent implementation and document its assumptions.

Do not let the resource system become unnecessarily complicated.

---

## 11. Combat and Victory

### 11.1 Established decisions

- Defeat is based on life.
- Leaders are deployable.
- Leader redeployment uses an incremental tax.
- Unit damage clears rather than persisting indefinitely.
- In multiplayer, each attacking unit can independently select an opposing player.

### 11.2 Combat proposals

The following have been discussed but should not be treated as completely finalized:

- Leaders can be attacked and may participate in combat.
- Destroyed Leaders return to a Leader Zone.
- Redeploying a destroyed Leader increases its deployment cost.
- Destroying a Leader does not automatically defeat its controller.
- Attacking units become committed or exhausted.
- Newly deployed units may be unable to attack immediately.
- Blockers are selected by the defending player.
- Multiple units may potentially block one attacker.
- One unit should not block multiple attackers.
- Combat damage may resolve simultaneously.
- Surviving unit damage clears at the end of the turn.

The agent should produce a complete proposed combat ruleset and identify meaningful gameplay decisions for review.

Do not introduce complicated positioning systems or lanes without a compelling gameplay reason.

### 11.3 Victory

FFA: Last surviving player wins.

Team games: A team loses when all its players have been eliminated.

Each player has an independent life total.

Do not use a shared team life pool by default.

Exact starting life, damage rules, and defeat timing should be finalized in the prototype.

---

## 12. Turn Structure

The proposed turn structure is:

1. Start Phase.
2. Draw Phase.
3. Development Phase.
4. Combat Phase.
5. End Phase.

**Start Phase**

- Resolve start-of-turn effects.
- Ready committed units.
- Refresh resources.
- Resolve relevant Operations.

**Draw Phase**

- Draw a card.
- Resolve applicable triggers.

**Development Phase**

- Process cards.
- Deploy units and Leaders.
- Play Infrastructure and Directives.
- Activate abilities.
- Set Operations.

**Combat Phase**

- Declare attackers.
- Choose defending players.
- Resolve applicable defensive Operations.
- Declare blockers.
- Resolve combat abilities.
- Resolve damage and destruction.

**End Phase**

- Resolve end-of-turn effects.
- Clear damage from surviving units.
- Pass the turn.

This is a proposed sequence, not a complete timing specification.

The agent should formalize priority, action windows, triggers, and resolution ordering.

Avoid creating unnecessary complexity in timing rules.

---

## 13. Multiplayer Requirements

The game must support:

- 1v1.
- 2v2.
- 3v3.
- Free-for-all.
- Up to six players.
- Any mixture of human and CPU players.

Each player independently owns:

- Leader.
- Doctrine.
- Deck.
- Hand.
- Resources.
- Battlefield.
- Operations.
- Discard pile.
- Life total.
- Defeat state.

Team identity is separate from player identity.

Teammates do not share resources, hands, or battlefields by default.

Players on the same team may use different factions.

### 13.1 Turn order

Turns are sequential.

Suggested alternating seating:

- 2v2: A-B-A-B.
- 3v3: A-B-C-A-B-C.
- FFA: Every player acts for themselves.

Eliminated players are skipped.

### 13.2 Attacking and defending

- Team games prohibit attacks against teammates.
- In FFA, any other living player can be targeted.
- Each attacking unit independently chooses its target.
- The targeted player normally assigns blockers.
- Teammates do not block for each other unless a card explicitly permits it.

The precise blocker assignment and damage rules must be formalized.

### 13.3 Elimination

When a player is eliminated:

- Their battlefield cards leave active play.
- Their Operations are removed.
- Their Leader and Doctrine cease functioning.
- Their resources become inaccessible.
- Their hand, deck, and discard are removed from active play.
- Their assets are not automatically transferred to teammates.

Surrender behavior remains open.

### 13.4 Card targeting

Every card effect must explicitly define its target scope.

Examples:

- Any opponent.
- A specific opponent.
- Any player.
- A teammate.
- Any unit.
- An opposing unit.
- A player’s infrastructure.

Global effects must be balanced with player count and game mode in mind.

Card definitions should make targeting scope machine-readable.

---

## 14. CPU Players and Simulation

CPU players are first-class game participants.

They must use the same legal-action interface and rules engine as human players.

Do not implement separate rules for the AI.

Initial AI can use heuristics and progressively more sophisticated strategies.

Difficulty levels may be implemented later.

AI must not access hidden information unavailable to a human player.

### 14.1 Simulation architecture

The game engine must support headless simulation.

The engine should be runnable without loading the graphical interface.

This enables:

- Automated card testing.
- Faction matchup simulations.
- Coalition matchup simulations.
- Balance evaluations.
- AI testing.
- Regression testing.
- Large batches of games.

Separate the simulation engine from presentation and networking.

---

## 15. Technical Architecture — Godot

Use Godot 4.x as the engine.

The agent should choose an appropriate stable release and document it.

Prefer typed GDScript unless a specific technical requirement justifies another language.

The architecture should be modular, testable, and data-driven.

### 15.1 Recommended system boundaries

Separate the following responsibilities:

1. Core Rules Engine
   - Game state.
   - Turn sequencing.
   - Legal actions.
   - Resolution.
   - Combat.
   - Victory and defeat.
2. Card System
   - Card definitions.
   - Card effects.
   - Costs.
   - Keywords.
   - Faction associations.
   - Validation.
3. Faction and Doctrine System
   - Faction definitions.
   - Faction incarnations.
   - Doctrine definitions.
   - Coalition eligibility.
   - Faction-specific effects.
4. Deckbuilding
   - Deck validation.
   - Format legality.
   - Faction restrictions.
   - Card limits.
   - Leader and Doctrine selection.
5. AI
   - Legal action evaluation.
   - Decision-making.
   - Difficulty levels.
   - Simulation support.
6. Networking
   - Host-authoritative sessions.
   - Action validation.
   - State synchronization.
   - Reconnection and session handling.
7. Presentation
   - Menus.
   - Deckbuilder.
   - Match interface.
   - Animations.
   - Game logs.
   - Visual feedback.
8. Testing and Simulation
   - Automated rules tests.
   - Integration tests.
   - Match simulations.
   - Balance reports.

The rules engine must not depend on UI nodes.

### 15.2 Data-driven content

Cards, factions, Doctrines, and Generations should be defined as data rather than hardcoded throughout gameplay logic.

Use a structured and validated content format appropriate for Godot.

The agent should design a consistent schema for:

- Card identity.
- Card type.
- Faction affiliation.
- Costs.
- Statistics.
- Abilities.
- Targeting.
- Timing.
- Restrictions.
- Generation.
- Rarity or collection metadata, if needed.

Card effects should use a controlled, composable effect system rather than arbitrary hardcoded behavior for every individual card.

Avoid creating a general-purpose scripting language unless necessary.

### 15.3 Determinism

Where practical, the rules engine should be deterministic given:

- Initial game state.
- Player actions.
- Random seed.

Randomness must be controlled and reproducible.

This is essential for debugging, automated tests, and balance simulations.

### 15.4 User interface

The initial interface should prioritize functionality and clarity over elaborate visual polish.

A complete playable vertical slice is more valuable than a sophisticated but incomplete interface.

The interface should eventually support:

- Deck selection.
- Leader selection.
- Doctrine selection.
- Match configuration.
- Multiplayer lobbies.
- Hand and battlefield display.
- Resource display.
- Legal action selection.
- Combat interaction.
- Game logs.
- Match results.

---

## 16. Multiplayer Networking and Tailscale

Use a host-authoritative architecture.

The host owns the canonical game state and validates all submitted actions.

Clients submit intended actions, not arbitrary state modifications.

The host resolves actions and communicates the resulting authorized state to clients.

### 16.1 Networking principles

- Game rules must remain independent of networking.
- Networking must not introduce a second implementation of game logic.
- Clients must not be trusted to determine legal outcomes.
- Hidden information must not be sent to unauthorized clients.
- The game should support both local testing and remote multiplayer.
- Multiplayer should work without requiring paid dedicated servers.

### 16.2 Tailscale

Use Tailscale as the private connectivity mechanism for remote sessions.

It should not be treated as the game server or authority layer.

The host and clients should be able to communicate through their private Tailscale network addresses.

Keep networking configurable so LAN or direct-IP connectivity can also be supported.

Godot’s multiplayer networking facilities, including ENet where appropriate, should be evaluated.

Document the required port, connection process, and troubleshooting instructions.

### 16.3 Multiplayer testing

Test:

- Local multiplayer.
- LAN multiplayer.
- Tailscale multiplayer.
- Disconnections.
- Reconnection behavior.
- Invalid actions.
- Simultaneous client requests.
- Hidden-information boundaries.
- Player elimination.
- Mixed human and CPU sessions.
- All supported team configurations.

---

## 17. Testing and Quality Requirements

Testing is a foundational project requirement.

Do not defer automated testing until the game is complete.

### 17.1 Test categories

**Unit tests** — Test individual systems:

- Resource handling.
- Card effects.
- Costs.
- Zone movement.
- Turn transitions.
- Combat calculations.
- Leader redeployment.
- Deck validation.
- Victory conditions.

**Integration tests** — Test systems together:

- Full turn resolution.
- Processing and deployment.
- Combat and destruction.
- Doctrine effects.
- Coalition card eligibility.
- Player elimination.
- Multiplayer game progression.

**End-to-end tests** — Test actual complete matches:

- 1v1.
- 2v2.
- 3v3.
- FFA.
- Human versus CPU.
- Mixed human and CPU teams.

**Regression tests** — Every discovered rules bug or gameplay exploit should have a test that prevents its return.

**Simulation tests** — Run large numbers of automated games to evaluate:

- Faction win rates.
- Coalition win rates.
- Matchup performance.
- Average game length.
- Card usage.
- Card win-rate contribution.
- Resource progression.
- Strategy diversity.
- Frequency of unusual game states.

### 17.2 Automated quality gates

Set up CI to run:

- Project validation.
- Static checks.
- Formatting or linting.
- Automated tests.
- Data/schema validation.
- Headless engine tests.

A change should not be considered complete simply because the project launches.

### 17.3 Testability

The rules engine should be easy to instantiate and manipulate in tests.

Tests should be able to construct known game states without navigating the UI.

Avoid tests that depend on animations, frame timing, or graphical presentation when testing core rules.

---

## 18. Project Documentation

Create and maintain these documents:

| File | Purpose |
| --- | --- |
| README.md | Overview, installation, setup, running the game |
| AGENTS.md | Instructions and constraints for coding agents |
| ARCHITECTURE.md | System boundaries and technical architecture |
| GAME_DESIGN.md | Vision, factions, generations, and high-level systems |
| GAME_RULES.md | Precise implemented gameplay rules |
| IMPLEMENTATION_PLAN.md | Milestones, dependencies, acceptance criteria |
| TESTING.md | Test strategy and commands |
| DECISIONS.md | Established decisions, proposals, and unresolved questions |
| CONTRIBUTING.md | Development conventions and quality standards |

The documentation must remain synchronized with the implementation.

When an implementation decision changes the actual rules, update the relevant documents and tests.

### 18.1 Decision classification

Use these classifications consistently:

- **Established:** Explicitly agreed upon by the designer.
- **Proposed:** A reasonable design suggestion that has not been approved.
- **Unresolved:** A meaningful question that still needs a decision.
- **Implementation choice:** A technical decision the agent is authorized to make independently.

Do not misrepresent proposals as established decisions.

---

## 19. Implementation Roadmap

Develop the project incrementally.

### Milestone 1 — Project Foundation

Deliver:

- Godot project.
- Repository structure.
- Documentation.
- Agent instructions.
- Testing framework.
- CI pipeline.
- Basic data validation.
- Headless execution capability.

Acceptance criteria:

- Project opens and runs.
- CI executes successfully.
- Automated tests run without graphical interaction.
- Documentation explains how to develop and test the project.

### Milestone 2 — Core Rules Engine

Implement:

- Players.
- Game state.
- Zones.
- Cards.
- Resource system.
- Turn phases.
- Legal actions.
- Card deployment.
- Basic effects.
- Combat.
- Victory and elimination.

The agent should propose and document complete rules where the specification remains incomplete.

Acceptance criteria:

- A complete game can be simulated through code.
- Core rules are covered by tests.
- Game state is deterministic given a seed and action sequence.
- No UI is required to run a match.

### Milestone 3 — Playable Prototype

Implement:

- Basic card definitions.
- Basic deck construction.
- Basic match interface.
- Functional turn progression.
- Card deployment.
- Combat.
- Match results.

Acceptance criteria:

- A human can play a complete match against a CPU.
- The rules engine and UI remain separate.
- All core interactions have tests.

### Milestone 4 — Factions and Coalitions

Implement:

- Five initial factions.
- Initial Doctrines.
- Mono-faction decks.
- Ordered two-faction coalitions.
- Dual-faction cards.
- Deck validation.

The agent should create the initial card pool.

Do not wait for the designer to provide individual card definitions.

Acceptance criteria:

- Every faction has a recognizable gameplay identity.
- Multiple Doctrines are available for each faction.
- Every ordered coalition pairing is playable.
- No faction is mechanically dependent on another faction to function.
- Automated simulations can evaluate faction and coalition matchups.

### Milestone 5 — AI and Balancing

Implement:

- Functional CPU opponents.
- Automated match generation.
- Simulation reports.
- Card and faction statistics.
- Balance iteration.

Acceptance criteria:

- The agent can run large batches of matches.
- Results are reproducible.
- Major balance issues are identified.
- Card changes can be evaluated against previous results.

### Milestone 6 — Multiplayer

Implement:

- Host-authoritative networking.
- Player sessions.
- Lobby and seat assignment.
- Team configuration.
- Human and CPU participants.
- Tailscale connectivity.
- Reconnection handling.

Acceptance criteria:

- Two or more players can complete a match over Tailscale.
- The host validates all game actions.
- Hidden information is protected.
- Multiplayer behavior is covered by automated tests.

### Milestone 7 — Complete Vertical Slice

Deliver:

- Complete match interface.
- Deckbuilding.
- Leader and Doctrine selection.
- Match configuration.
- Complete first Generation prototype.
- Human and CPU matches.
- Multiplayer.
- Documentation.
- Regression and balance reports.

The vertical slice should represent the actual intended game, not just a generic demonstration.

---

## 20. Initial Scope and Non-Goals

Prioritize a complete first playable version.

Do not prematurely implement:

- A full roguelike campaign.
- Elaborate narrative progression.
- Multiple fully developed Generations.
- Collection monetization.
- Trading.
- Ranked matchmaking infrastructure.
- Large-scale public server infrastructure.
- Elaborate lore databases.
- Unnecessary visual effects.
- Complex systems without a demonstrated gameplay need.

The competitive game and its foundational architecture come first.

The project should be extensible enough to support future Generations and game modes without building those systems prematurely.

---

## 21. Instructions for the Coding Agent

Begin by reviewing this document and translating it into the project documentation described above.

Do not immediately generate hundreds of cards or build a polished interface.

First:

1. Establish the Godot project and repository structure.
2. Write the agent instructions.
3. Define the architecture.
4. Define the data schemas.
5. Establish automated testing and CI.
6. Identify unresolved gameplay decisions.
7. Propose a complete initial rules specification.
8. Implement the core rules engine.
9. Validate the engine through automated tests.
10. Build a playable prototype.

You are authorized to make reasonable technical decisions independently.

You are also expected to make recommendations on incomplete gameplay rules. However, do not silently redefine established design principles.

Keep implementation modular and avoid overengineering.

Do not optimize prematurely for hypothetical future features.

Prioritize a working, testable game over extensive planning documents that never lead to a playable build.

At each milestone, report:

- What was implemented.
- What decisions were made.
- What assumptions were used.
- What tests were added.
- What tests pass or fail.
- What remains incomplete.
- What decisions require designer input.

The ultimate goal is a fun, distinctive, competitively viable strategy card game with a reliable technical foundation—not merely a technically impressive card-game engine.
