# Iron Charter

**A dark-industrial strategy card game about competing organizations fighting to control a capital city.**

> The capital is never canonically owned. Every match is a new contest over who gets to write its charter.

## Status

**Milestone 1 complete; M2 core rules engine complete; M3 playable alpha live on Windows and in active playtest/polish; M4/M5 next.**

> **Gen-1 design reset in progress (2026-12-28).** Designer decisions D-01..D-16 are accepted (all recommended defaults; Edicts deferred by D-11). Phase 0/1 engine and tooling work is merged (schema v2 AbilitySpec, selectors/expressions, ZoneMover/DerivedState, events, costs/limits/Exert, decisions/AST, 13 keyword templates, Debt/Ward/Command/Leverage/Pin/tokens/+1/+1/Refit/Breakthrough/Vigil hooks, reset formats/deck validation/lint, YAML compiler, AI/probes, reset UI, and the 20-entry experimental vertical slice). RESET-31 slice verification passed with 0 errors/leaks; designer slice playtest/sign-off is the gate before reset alpha pool authoring. The legacy 56-card content remains live until the reset cutover; see [`docs/design-reset/FACTION_VISION_OVERVIEW.md`](docs/design-reset/FACTION_VISION_OVERVIEW.md) for the quick faction/keyword overview, [`docs/design-reset/ROADMAP.md`](docs/design-reset/ROADMAP.md), [`docs/design-reset/CANONICAL_LEXICON.md`](docs/design-reset/CANONICAL_LEXICON.md), and [`docs/design-reset/slice-verification.md`](docs/design-reset/slice-verification.md).
 The repository contains the Godot 4.8 project, headless deterministic rules engine, generic ability/trigger/effect runtime, JSON Schema content pipeline with deck validation and match setup, redesigned Gen-1 alpha content (56 tiered cards including 6 showcase cards for new mechanics, 10 Leaders, 10 Doctrines, fifteen keywords across five factions, powerful strategy-defining Leaders/Doctrines, tier-based deckbuilding/cost constraints with intensified colored-pip costs, neutral generic resource capacity, deterministic card costs, five Proposed tier_1-only 40-card `solo_starter` starter decks, and five 4x10 Standard faction presets), plus implemented Exile/Blink, graveyard-trigger, sacrifice, and processed-pile reclaim engine mechanics, deterministic heuristic/random CPU bots, seeded batch simulation runner, full-screen Arena GUI, and a customer-facing GitHub Pages site + Windows bootstrap installer. **Rules Review 1 is accepted (2026-12-25):** P-01..P-10 are the baseline, with a P-07 override (Leader redeployment tax is **+2 generic** per destruction/sacrifice). Designer directives **P-14** (only Unit cards can be processed into resources), **P-15** (discard pile canonically renamed **Graveyard**; processed Units stay face-up in the public **Processing Zone** / Processed pile), and **P-16** (tier-based deck construction and mana-worth-to-cost constraints) are recorded and implemented. `GAME_RULES.md` v0.1 is the normative baseline and `docs/rules-traceability.md` tracks rule-to-test coverage.

- Working title: **Iron Charter** (selected by the agent under delegated naming authority; provisional until public branding).
- Engine: **Godot 4.8 stable**, typed GDScript, headless-first rules engine.
- Repository: public, [`andrewherubin/iron-charter`](https://github.com/andrewherubin/iron-charter).
- Replaces the earlier `Metropolis` project without modifying it.
- License: not yet selected (see `DECISIONS.md` U-01). No `LICENSE` file has been added.

## Quick start

**To play on Windows**, download [IronCharter-Setup.exe](https://andrewherubin.github.io/iron-charter/IronCharter-Setup.exe) from the game page; it downloads the source and Godot 4.8 stable, and creates a desktop shortcut that launches the game directly in fullscreen (no PowerShell/console window left open). No Python is needed to play.

**For development**, requirements are Godot **4.8 stable**, Python **3.13**, and `git`.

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

`python tools/ci.py` is the one-command quality gate: content and schema-fixture validation, deterministic card/keyword cost-model validation, Python validator/cost-model tests, GDScript formatting and lint, headless Godot import, the headless GDScript test suite, and the headless smoke check. Individual commands are listed in [`TESTING.md`](TESTING.md).

## Website and Windows installer

- Game page: [andrewherubin.github.io/iron-charter](https://andrewherubin.github.io/iron-charter/)
- Direct Windows bootstrap installer: [IronCharter-Setup.exe](https://andrewherubin.github.io/iron-charter/IronCharter-Setup.exe)

The setup exe downloads the latest repository source, installs Godot 4.8 stable into `.tools/godot` if Godot is not already configured, checks that Godot responds to `--version`, and creates a desktop shortcut that starts the GUI Godot executable directly with `--path` (fullscreen by default; no persistent PowerShell/console session). It does not install Python or run the test suite; Python 3.13+ tooling is only for development (`python tools/ci.py`). `install.cmd` runs the same installer; `update.cmd` pulls the latest code with git and downloads Godot only if it is missing. `tools/build_installer.ps1` rebuilds the tracked installer exe with the game icon.

## Play the first version

The first playable alpha is available as a Godot GUI and as headless CLI tools. It uses the deterministic rules engine, validated Gen-01 alpha content, starter decks, and a deterministic heuristic CPU opponent.

### GUI (Godot)

Open the project in Godot 4.8 and run the main scene (`src/ui/boot.tscn`), or run:

```powershell
& $env:GODOT_BIN --path .
```

The GUI opens on a styled match setup screen where you pick each side's faction, Leader, and Doctrine, set the seed, and start a match. In-match play uses an Arena-style dark-industrial board with no persistent sidebar and one cohesive mat per side: a borderless Tier 1 battlefield (Leader/Doctrine, Units/Infrastructure, Operations) and a recessed Tier 2 support rail (faction-colored Resources chips plus clickable Graveyard, Processed, Deck, and Hand card piles, with actual card faces shown in the Graveyard and Processed piles), above a labeled compact hand strip. Board and hand cards are large enough to read comfortably and show a bright color-coded type ribbon with a type icon, uppercase type name, and subtitle (Unit, Infrastructure, Directive, Operation, Leader, Doctrine), plus keyword chips or ability hints, so card types are clear without hovering. Hovering expands the card to a larger zoom face with compact fitted rules text. Deployed Leaders appear in Units, empty phases auto-advance with a status notice, only Unit cards can be processed into resources, and processed Units stay visible in the Processed pile; destroyed and spent cards go to the Graveyard. Play via drag-and-drop (onto sections, targets, or the Play zone) or click a card/Doctrine to act: outside combat staging a single legal action runs immediately, multiple choices open a friendly action menu with primary play actions first, and cards with no legal action open their details (with an actual card preview and contextual note). Hover expands the card to show full rules text, green glow marks playable cards, and pile tiles open inspectable card lists with actual card previews. Center-bar buttons and status guidance handle turn/combat prompts (blocking and resolving instructions); trigger decision prompts can be minimized (or Esc) to inspect the board and reopened from the center bar while staying pending. Combat choices always stage via drag, click, or action menu and wait for **Confirm Attack** / **Confirm Blocks** (clicking a staged unit again unstages it; Clear resets staging; Skip Blocks passes), pending triggers open a decision dialog, and a shared event-feedback motion layer animates deploys/draws/processing/attacks/blocks/damage/destruction/life/resource/phase changes; damaged units display remaining toughness (2/1 instead of 2/2 after 1 damage) with a red-tinted P/T badge. Top-bar Actions/Log/Help open fallback lists, the match log, and How to Play, Esc closes dialogs, and Concede/Quit confirm first. Game over offers New Match (opens setup) or Replay Same Seed. The CPU plays through the same validated action protocol using `HeuristicBot` over its `PlayerView`.

### Headless CLI

```powershell
# AI vs AI full match summary
$env:GODOT_BIN = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
& $env:GODOT_BIN --headless --path . --script res://tools/run_match.gd -- --seed 1 --p1 industry --p2 military --max_actions 5000

# Human vs AI (interactive terminal; pick a legal action index)
& $env:GODOT_BIN --headless --path . --script res://tools/play_vs_ai.gd -- --seed 1 --p1 industry --p2 military --human_seat 0

# Seeded CPU-vs-CPU batch summary (heuristic or random bots)
python tools/sim.py --games 20 --seed 1 --p1 industry --p2 military --bot heuristic --max_actions 1600

# Full balance report (JSON + Markdown) for 1v1, 2v2, 3v3, and 3-6 player FFA
python tools/balance_report.py --profile quick --seed 1 --out-dir reports/balance
# Limit formats if needed with --formats 1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6

# Release balance requirements gate (run before every release)
python tools/balance_gate.py --profile release --out-dir reports/balance-release
```

Balance requirements for releases live in `data/sim/release-requirements.json` and are enforced by the `balance-gate` workflow (see `TESTING.md` §7.5).

Available starter factions: `industry`, `military`, `commerce`, `government`, `underworld` (see `data/decks/`). Each faction has 10 mono-faction cards: its Proposed `solo_starter` deck contains 8 copies of each of the five `tier_1` cards (40 cards total; Underworld provisionally uses The Crime Lord), while its `*_standard.json` preset keeps the 4x10 Standard list. Each faction also has 2 Leaders, 2 Doctrines, and 2 token definitions in the alpha set (`data/generations/gen-01/`), built around fifteen keywords (three per faction: Overclock/Retrofit/Salvage, Formation/Ambush/Barrage, Dividend/Brokerage/Tariff, Levy/Garrison/Fortify, Exploit/Hit/Poison), four tiers with shared copy limits and mana-worth ratios (`tiers.json`, all non-Unit cards tiered), and deterministic costs from `data/sim/card-cost-model.json` (see [`docs/CARD_SYSTEM.md`](docs/CARD_SYSTEM.md)). A **Proposed** core-mechanics extension adds tokens, Shield, Debt, Pin, and Graveyard recovery (`GAME_RULES.md` §10.6, `DECISIONS.md` I-48).

## What the game is

Players lead institutions — **Industry, Military, Commerce, Government, and Underworld** — in a world of arcane machinery, ancient magic, and ruthless politics. A deck is an organization, not a collection of creatures. Players choose a **Leader** and a **Doctrine**, build a mono-faction or ordered two-faction coalition, and compete for the capital through resource development, tactical combat, infrastructure, and pre-invested Operations.

The highest design priority is gameplay. Factions and lore support play; they do not constrain it.

## Repository map

| Path | Purpose |
| --- | --- |
| [`project.godot`](project.godot) | Root Godot 4.8 project configuration |
| [`src/core/`](src/core/) | Headless deterministic rules engine (zones, resources/processing, combat, effects/triggers, state/hash/replay) |
| [`src/ui/`](src/ui/) | Godot Arena UI: match setup, board mats, card widgets, piles, feedback motion, modals/help, updater |
| [`data/schemas/`](data/schemas/) | JSON Schema draft 2020-12 definitions for content |
| [`data/generations/gen-01/`](data/generations/gen-01/) | Generation 1 alpha content: 56 tiered cards (including 6 showcase cards), 10 Leaders, 10 Doctrines, 15 keywords, 2 tokens, 4 tiers; starter/Standard deck presets live in `data/decks/` |
| [`tests/`](tests/) | Headless test runner, framework, 655 tests across 106 files, and fixtures |
| [`tools/`](tools/) | Content validator, quality-gate runner, installer builder, simulation/balance scripts, smoke check, Python tests |
| [`site/`](site/) | Customer-facing GitHub Pages site, generated full card list (`cards.html`), gameplay screenshot, icon, and Windows bootstrap installer |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | CI workflow (`quality-gate`) and `pages.yml` deployment |
| [`IMPLEMENTATION_PLAN.md`](IMPLEMENTATION_PLAN.md) | Milestones, work packages, estimates, gates, risks, and next steps |
| [`GAME_DESIGN.md`](GAME_DESIGN.md) | Canonical design summary |
| [`GAME_RULES.md`](GAME_RULES.md) | Accepted v0.1 rules baseline (Rules Review 1) + P-14/P-15/P-16 directives; implemented by the engine |
| [`DECISIONS.md`](DECISIONS.md) | Established decisions, proposals, unresolved questions, implementation choices |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | System boundaries, data model, determinism, AI, and networking approach |
| [`TESTING.md`](TESTING.md) | Test strategy, verified commands, quality gates, and simulation methodology |
| [`AGENTS.md`](AGENTS.md) | Rules of engagement for coding agents |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Setup, conventions, and definition of done |
| [`docs/design-brief.md`](docs/design-brief.md) | Original design handoff (source material) |
| [`docs/CARD_SYSTEM.md`](docs/CARD_SYSTEM.md) | Gen-1 tiered alpha card system: faction pillars, fifteen keyword templates, tiers/deck limits, Directives, and deterministic cost model |
| [`docs/playtest-guide.md`](docs/playtest-guide.md) | Alpha playtest guide: setup, controls, known limitations, and provisional observations |
| [`docs/BALANCE_FRAMEWORK.md`](docs/BALANCE_FRAMEWORK.md) | **Proposed:** unified deterministic balance framework synthesized from five spike reports, plus implemented balance stats/diff/telemetry foundation and deck-space sampling utility (`tools/deck_space.py`) |
| [`docs/singleplayer-progression-design.md`](docs/singleplayer-progression-design.md) | **Proposed, not implemented:** single-player starter-deck progression, unlocks, and coalition starter-deck design package |
| [`docs/starter-deck-balance-analysis.md`](docs/starter-deck-balance-analysis.md) | **Proposed:** starter-deck balance analysis, simulations, and tier_1-only starter package recommendation |
| [`docs/balance-spikes/`](docs/balance-spikes/) | Five balance-framework spike reports (metrics/statistics, economy/ramp, starters/deckbuilding, bot validity/mechanics, deck-space sampling) |
| [`docs/balance-spikes/certification-baseline.md`](docs/balance-spikes/certification-baseline.md) | Baseline deck-space certification/audit runs (starter candidate selection + unfair/degenerate deck audits) with findings and caveats |

## Current plan in one line

Build the deterministic headless rules engine and its automated test suite first, prove the loop with a thin playable prototype, then expand to five factions, 20 ordered coalitions, simulation-driven balance, and host-authoritative multiplayer on Godot 4.8.

## Next steps

1. **Core Loop Review (M3 exit):** play the GUI alpha (human vs heuristic CPU) and record pacing, clarity, faction feel, processing/combat interest, and first-player fairness (`docs/playtest-guide.md`, U-06/U-05).
2. **M4 — Factions and coalitions:** review alpha content names/numbers, add dual-faction/ordered-coalition cards and preset decks, complete the 150-card Gen-1 target, and validate the 20 ordered pairings.
3. **M5 — AI and balancing:** multiple bot tiers, reproducible simulation reports, balance passes from playtest + simulation evidence, and guardrail calibration.
4. **M6/M7:** host-authoritative multiplayer over Tailscale/LAN, full setup/deckbuilder UX, content freeze, and release candidate.

## Not in scope for the first vertical slice

Roguelike campaign, narrative progression, extra Generations, monetization, trading, ranked matchmaking, public server infrastructure, and cinematic cutscenes.
