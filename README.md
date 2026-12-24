# Iron Charter

**A dark-industrial strategy card game about competing organizations fighting to control a capital city.**

> The capital is never canonically owned. Every match is a new contest over who gets to write its charter.

## Status

**Milestone 1 — Project foundation implemented.** The repository now contains the Godot 4.8 project skeleton, a headless GDScript test runner, deterministic RNG service, JSON Schema content draft, validator, schema fixtures, and CI quality gate. Gameplay rules and the match engine begin in Milestone 2, after Rules Review 1.

- Working title: **Iron Charter** (selected by the agent under delegated naming authority; provisional until public branding).
- Engine: **Godot 4.8 stable**, typed GDScript, headless-first rules engine.
- Repository: public, [`andrewherubin/iron-charter`](https://github.com/andrewherubin/iron-charter).
- Replaces the earlier `Metropolis` project without modifying it.
- License: not yet selected (see `DECISIONS.md` U-01). No `LICENSE` file has been added.

## Quick start

Requirements: Godot **4.8 stable**, Python **3.13**, and `git`.

```bash
git clone https://github.com/andrewherubin/iron-charter.git
cd iron-charter
python -m venv .venv
# Windows PowerShell: .\.venv\Scripts\Activate.ps1
# Linux/macOS:       source .venv/bin/activate
python -m pip install -r tools/requirements-dev.txt

# If Godot is not on PATH, point GODOT_BIN at the Godot 4.8 executable:
# PowerShell: $env:GODOT_BIN = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
# bash:       export GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64

python tools/ci.py
```

`python tools/ci.py` is the one-command quality gate: content and schema-fixture validation, Python validator tests, GDScript formatting and lint, headless Godot import, the headless GDScript test suite, and the headless smoke check. Individual commands are listed in [`TESTING.md`](TESTING.md).

## What the game is

Players lead institutions — **Industry, Military, Commerce, Government, and Underworld** — in a world of arcane machinery, ancient magic, and ruthless politics. A deck is an organization, not a collection of creatures. Players choose a **Leader** and a **Doctrine**, build a mono-faction or ordered two-faction coalition, and compete for the capital through resource development, tactical combat, infrastructure, and pre-invested Operations.

The highest design priority is gameplay. Factions and lore support play; they do not constrain it.

## Repository map

| Path | Purpose |
| --- | --- |
| [`project.godot`](project.godot) | Root Godot 4.8 project configuration |
| [`src/core/`](src/core/) | Headless deterministic engine code (`rng.gd` in M1) |
| [`src/ui/`](src/ui/) | Godot scenes and presentation scripts (minimal boot scene in M1) |
| [`data/schemas/`](data/schemas/) | JSON Schema draft 2020-12 definitions for content |
| [`data/generations/gen-01/`](data/generations/gen-01/) | Generation 1 manifest, factions, and empty content sets |
| [`tests/`](tests/) | Headless test runner, framework, tests, and fixtures |
| [`tools/`](tools/) | Content validator, quality-gate runner, smoke check, Python tests, dev requirements |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | CI workflow (`quality-gate`) |
| [`IMPLEMENTATION_PLAN.md`](IMPLEMENTATION_PLAN.md) | Milestones, work packages, estimates, gates, risks, and next steps |
| [`GAME_DESIGN.md`](GAME_DESIGN.md) | Canonical design summary |
| [`GAME_RULES.md`](GAME_RULES.md) | Proposed v0.1 rules baseline (not yet implemented) |
| [`DECISIONS.md`](DECISIONS.md) | Established decisions, proposals, unresolved questions, implementation choices |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | System boundaries, data model, determinism, AI, and networking approach |
| [`TESTING.md`](TESTING.md) | Test strategy, verified commands, quality gates, and simulation methodology |
| [`AGENTS.md`](AGENTS.md) | Rules of engagement for coding agents |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Setup, conventions, and definition of done |
| [`docs/design-brief.md`](docs/design-brief.md) | Original design handoff (source material) |

## Current plan in one line

Build the deterministic headless rules engine and its automated test suite first, prove the loop with a thin playable prototype, then expand to five factions, 20 ordered coalitions, simulation-driven balance, and host-authoritative multiplayer on Godot 4.8.

## Next steps

1. Review and approve the Milestone 1 pull request (required checks plus code-owner approval).
2. Hold **Rules Review 1** on proposals P-01 through P-10 in [`DECISIONS.md`](DECISIONS.md) / [`GAME_RULES.md`](GAME_RULES.md).
3. Begin Milestone 2: deterministic state model, action protocol, event log, and replay format.

## Not in scope for the first vertical slice

Roguelike campaign, narrative progression, extra Generations, monetization, trading, ranked matchmaking, public server infrastructure, and elaborate visual effects.
