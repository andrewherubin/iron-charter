# Iron Charter

**A dark-industrial strategy card game about competing organizations fighting to control a capital city.**

> The capital is never canonically owned. Every match is a new contest over who gets to write its charter.

## Status

**Stage 0 — Planning.** No game code exists yet. The repository currently holds the implementation plan, the canonical design summary, the proposed rules baseline, and the decision register.

- Working title: **Iron Charter** (selected by the agent under delegated naming authority; provisional until public branding).
- Engine: **Godot 4.8 stable**, typed GDScript, headless-first rules engine.
- Repository: private, `andrewherubin/iron-charter`.
- Replaces the earlier `Metropolis` project without modifying it.

## What the game is

Players lead institutions — **Industry, Military, Commerce, Government, and Underworld** — in a world of arcane machinery, ancient magic, and ruthless politics. A deck is an organization, not a collection of creatures. Players choose a **Leader** and a **Doctrine**, build a mono-faction or ordered two-faction coalition, and compete for the capital through resource development, tactical combat, infrastructure, and pre-invested Operations.

The highest design priority is gameplay. Factions and lore support play; they do not constrain it.

## Repository map

| Path | Purpose |
| --- | --- |
| [`IMPLEMENTATION_PLAN.md`](IMPLEMENTATION_PLAN.md) | Milestones, work packages, estimates, gates, risks, and next steps |
| [`GAME_DESIGN.md`](GAME_DESIGN.md) | Canonical design summary |
| [`GAME_RULES.md`](GAME_RULES.md) | Proposed v0.1 rules baseline (not yet implemented) |
| [`DECISIONS.md`](DECISIONS.md) | Established decisions, proposals, unresolved questions, implementation choices |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | System boundaries, data model, determinism, AI, and networking approach |
| [`TESTING.md`](TESTING.md) | Test strategy, quality gates, and simulation methodology |
| [`AGENTS.md`](AGENTS.md) | Rules of engagement for coding agents |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Conventions and definition of done |
| [`docs/design-brief.md`](docs/design-brief.md) | Original design handoff (source material) |

## Current plan in one line

Build the deterministic headless rules engine and its automated test suite first, prove the loop with a thin playable prototype, then expand to five factions, 20 ordered coalitions, simulation-driven balance, and host-authoritative multiplayer on Godot 4.8.

## Next steps

1. Review [`IMPLEMENTATION_PLAN.md`](IMPLEMENTATION_PLAN.md) and the proposed rules defaults in [`DECISIONS.md`](DECISIONS.md).
2. Start Milestone 1 (project foundation, test harness, content schema, CI).
3. Hold the Rules Review gate before implementing Milestone 2 gameplay.

## Not in scope for the first vertical slice

Roguelike campaign, narrative progression, extra Generations, monetization, trading, ranked matchmaking, public server infrastructure, and elaborate visual effects.
