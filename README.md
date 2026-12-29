# Iron Charter

**A dark-industrial strategy card game about competing organizations fighting to control a capital city.**

> The capital is never canonically owned. Every match is a new contest over who gets to write its charter.

## Status

**Milestone 1 complete; M2 core rules engine complete; Gen-1 reset alpha live on Windows (cutover 2026-12-28); M4/M5 balance and expansion next.**

> **Gen-1 reset alpha live (cutover 2026-12-28, RESET-50).** Designer decisions D-01..D-16 are accepted (Edicts deferred by D-11). The live game now uses the reset rules (`GAME_RULES.md` v0.2, rules version `0.2-reset`; Debt v2 cap 2 one-shot cleared at Start S7 and 6-card opening hand in the live reset formats) and the 65-card reset alpha pool compiled from accepted YAML source. See [`docs/design-reset/ROADMAP.md`](docs/design-reset/ROADMAP.md), [`docs/design-reset/CANONICAL_LEXICON.md`](docs/design-reset/CANONICAL_LEXICON.md), [`docs/design-reset/reset-alpha-pool.md`](docs/design-reset/reset-alpha-pool.md), and [`docs/design-reset/reset-alpha-initial-screen.md`](docs/design-reset/reset-alpha-initial-screen.md). Balance is not yet certified (RESET-46/47/51 follow-ups).
 The repository contains the Godot 4.8 project, headless deterministic rules engine, closed-vocabulary ability/trigger/effect runtime with schema-v2 content, the live Gen-1 reset alpha (**65 cards** — 13/faction, 45 Units + 20 non-Units; **10 Leaders**; **10 Doctrines**; **13 ownerless keywords**; **2 token profiles**; **4 tiers**; **2 active reset formats** `standard` and `solo_starter`; **10 legal decks**), deterministic cost model, heuristic/random CPU bots, seeded batch simulation, full-screen Arena GUI, and the GitHub Pages site + Windows installer. **Rules Review 1 baseline:** P-01..P-10 accepted, P-14 (only Units may be processed), P-15 (Graveyard / Processing Zone), P-16 (tiers); accepted reset decisions D-01..D-16 supersede legacy rules for live play. `GAME_RULES.md` v0.2 is normative and `docs/rules-traceability.md` tracks rule-to-test coverage. The legacy 56-card iteration is archived read-only in `archive/gen-01-iteration-1/` and never loaded by default.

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

`python tools/ci.py` is the one-command full quality gate (parallelized safe DAG): schema-v2 content and fixture validation, YAML source compile/format/lint checks, generation manifest check, deterministic card/keyword cost-model check, generated site check, Python validator/cost-model/manifest/content-contract/YAML-compiler tests, GDScript formatting and lint, headless Godot import, default headless GDScript test suite, and the headless smoke check.

Faster local loops (see [`TESTING.md`](TESTING.md) section 3.0 for tiers, targets, and caveats):

```bash
python tools/ci.py --fast                       # Tier 0: changed files only
python tools/ci.py --fast --file res://tests/unit/ai/heuristic_bot_test.gd
python tools/ci.py --since origin/main          # Tier 1: impact-mapped checks
python tools/ci.py --step content python --jobs 4 --timings
python tools/ci.py --list-steps
godot --headless --path . --script res://tests/run_tests.gd -- --file res://tests/unit/ai/heuristic_bot_test.gd --timings
godot --headless --path . --script res://tests/run_tests.gd -- --shard 1/2
# Tier 3 deep suite (full 7-format balance simulation; also runs nightly in CI):
python tools/ci.py --step import deep --jobs 1
```

The full 7-format `BalanceSuite.run_all` test lives in `tests/deep/` and runs in the nightly/manual `Deep tests` workflow and release balance gates, not in the default PR gate; the default PR gate still runs the full content, Python, format/lint, Godot, and smoke suites aggregated under the required `quality-gate` check.

## Website and Windows installer

- Game page: [andrewherubin.github.io/iron-charter](https://andrewherubin.github.io/iron-charter/)
- Direct Windows bootstrap installer: [IronCharter-Setup.exe](https://andrewherubin.github.io/iron-charter/IronCharter-Setup.exe)

The setup exe downloads the latest repository source, installs Godot 4.8 stable into `.tools/godot` if Godot is not already configured, checks that Godot responds to `--version`, and creates a desktop shortcut that starts the GUI Godot executable directly with `--path` (fullscreen by default; no persistent PowerShell/console session). It does not install Python or run the test suite; Python 3.13+ tooling is only for development (`python tools/ci.py`). `install.cmd` runs the same installer; `update.cmd` updates the checkout to the latest published release tag (`v*`) with git and downloads Godot only if it is missing. `tools/build_installer.ps1` rebuilds the tracked installer exe with the game icon. See [`docs/RELEASING.md`](docs/RELEASING.md) for the release/tag process.

## Play the first version

The live playable alpha is available as a Godot GUI and as headless CLI tools. It uses the deterministic rules engine, validated Gen-01 reset alpha content, ten legal reset decks, and a deterministic heuristic CPU opponent.

### GUI (Godot)

Open the project in Godot 4.8 and run the main scene (`src/ui/boot.tscn`), or run:

```powershell
& $env:GODOT_BIN --path .
```

The GUI opens on a styled match setup screen where you pick each side's faction, Leader, and Doctrine, set the seed, and start a match. In-match play uses an Arena-style dark-industrial board with no persistent sidebar and one cohesive mat per side: a borderless Tier 1 battlefield (Leader/Doctrine, Units/Infrastructure, Operations) and a recessed Tier 2 support rail (faction-colored Resources chips plus clickable Graveyard, Processed, Deck, and Hand card piles, with actual card faces shown in the Graveyard and Processed piles), above a labeled compact hand strip. Board and hand cards show color-coded type ribbons, icons, keyword chips, and ability hints; hovering zooms the card to fitted rules text. Deployed Leaders appear in Units; only Unit cards can be processed into resources; processed Units stay visible in the Processed pile; destroyed/spent cards go to the Graveyard. Play via drag-and-drop or click a card/Doctrine: outside combat a single legal action runs immediately, multiple choices open a friendly action menu, and no-legal-action cards open details (with contextual note). Center-bar buttons and status guidance handle turn/combat prompts (blocking and resolving instructions); combat choices always stage via drag, click, or action menu and wait for **Confirm Attack** / **Confirm Blocks** (click a staged unit again to unstage; Clear resets staging; Skip Blocks passes). Pending decisions open a generic modal (choose cards/mode/targets, confirm, pay cost, order items) and can be minimized (or Esc) to inspect the board and reopened from the center bar. A shared feedback motion layer animates deploys/draws/processing/attacks/blocks/damage/destruction/life/resource/phase changes; damaged units display remaining toughness with a red-tinted P/T badge. Top-bar Actions/Log/Help open fallback lists, the match log, and How to Play with reset rules copy; Esc closes dialogs and Concede/Quit confirm first. Game over offers New Match (opens setup) or Replay Same Seed. The CPU plays through the same validated action protocol using `HeuristicBot` over its `PlayerView`.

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

Balance requirements for releases live in `data/sim/release-requirements.json` and are enforced by the `balance-gate` workflow (see `TESTING.md` section 7.5). Reset alpha balance remains uncertified; the initial screen observations and follow-ups are tracked with RESET-46/47/51.

Available starter factions: `industry`, `military`, `commerce`, `government`, `underworld` (see `data/decks/`). Each faction has 13 live cards (9 Units + 4 non-Units), 2 Leaders, 2 Doctrines, and 2 legal 40-card presets: a **Solo Starter** (`solo_starter`: 3 Units + 1 Infrastructure + 1 Directive/Operation, 8 copies each = 24U/8I/8X, `tier_1` only) and a **Standard** preset (`standard`: max 4 copies, all 13 cards, 27 Units, tier ceilings 24/16/12). Live formats use **24 starting life** and a **2-turn second-player initiative** (+1 temporary primary capacity/available; first player skips first draw). The 13 ownerless keywords are Muster, Assess, Warrant, Command, Vigil, Breakthrough, Mobilize, Assemble, Refit, Collect, Buyout, Extort, Fallback; public counters are Debt, Ward, Command, Leverage. Content lives under `data/generations/gen-01/` (accepted YAML source `source/**` + compiled schema-v2 runtime files with manifest `rules_version: 0.2-reset`) and costs derive deterministically from `data/sim/card-cost-model.json` (see [`docs/CARD_SYSTEM.md`](docs/CARD_SYSTEM.md)). The accepted 2026-12-28 Leader/Doctrine baseline is recorded in [`docs/design-reset/faction-identities-and-leaders-doctrines.md`](docs/design-reset/faction-identities-and-leaders-doctrines.md).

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
| [`data/generations/gen-01/`](data/generations/gen-01/) | Generation 1 reset alpha content: accepted YAML source (`source/`) compiled to schema-v2 `compiled/runtime` + `compiled/dev`; 65 cards (45 Unit/9 Infrastructure/9 Directive/2 Operation), 10 Leaders, 10 Doctrines, 13 keywords, 2 tokens, 4 tiers, 2 active reset formats, 10 legal decks; legacy 56-card snapshot archived in `archive/gen-01-iteration-1/` |
| [`tests/`](tests/) | Headless test runner, framework, default unit/sim/UI/architecture suites (776 default tests + 1 deep nightly balance simulation test across 125 default test files), legacy opt-in archive tests/fixtures (`tests/archive/`, `tests/fixtures/archive/`) |
| [`tools/`](tools/) | Content validator, quality-gate runner, installer builder, simulation/balance scripts, smoke check, Python tests |
| [`site/`](site/) | Customer-facing GitHub Pages site, generated full card list (`cards.html`), gameplay screenshot, icon, and Windows bootstrap installer |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | CI workflow (`quality-gate`) and `pages.yml` deployment |
| [`IMPLEMENTATION_PLAN.md`](IMPLEMENTATION_PLAN.md) | Milestones, work packages, estimates, gates, risks, and next steps |
| [`GAME_DESIGN.md`](GAME_DESIGN.md) | Canonical design summary |
| [`GAME_RULES.md`](GAME_RULES.md) | **v0.2 normative live reset rules** (`rules_version: 0.2-reset`); legacy v0.1 archived at `docs/design-reset/GAME_RULES_v0.1.md` |
| [`DECISIONS.md`](DECISIONS.md) | Established decisions, proposals, unresolved questions, implementation choices |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | System boundaries, data model, determinism, AI, and networking approach |
| [`TESTING.md`](TESTING.md) | Test strategy, verified commands, quality gates, and simulation methodology |
| [`AGENTS.md`](AGENTS.md) | Rules of engagement for coding agents |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Setup, conventions, and definition of done |
| [`docs/design-brief.md`](docs/design-brief.md) | Original design handoff (source material) |
| [`docs/CARD_SYSTEM.md`](docs/CARD_SYSTEM.md) | Gen-1 reset alpha card system: pool shape, live formats/deck rules, YAML to schema-v2 pipeline, 13 keyword templates, deterministic cost model |
| [`docs/design-reset/`](docs/design-reset/) | Gen-1 design reset decisions/lexicon/roadmap, reset alpha pool reference, initial balance screen, and archived legacy v0.1 rules |
| [`docs/playtest-guide.md`](docs/playtest-guide.md) | Alpha playtest guide: setup, controls, known limitations, and provisional observations |
| [`docs/BALANCE_FRAMEWORK.md`](docs/BALANCE_FRAMEWORK.md) | **Proposed:** unified deterministic balance framework synthesized from five spike reports, plus implemented balance stats/diff/telemetry foundation and deck-space sampling utility (`tools/deck_space.py`) |
| [`docs/singleplayer-progression-design.md`](docs/singleplayer-progression-design.md) | **Proposed, not implemented:** single-player starter-deck progression, unlocks, and coalition starter-deck design package |
| [`docs/starter-deck-balance-analysis.md`](docs/starter-deck-balance-analysis.md) | **Proposed:** starter-deck balance analysis, simulations, and tier_1-only starter package recommendation |
| [`docs/balance-spikes/`](docs/balance-spikes/) | Five balance-framework spike reports (metrics/statistics, economy/ramp, starters/deckbuilding, bot validity/mechanics, deck-space sampling) |
| [`docs/balance-spikes/certification-baseline.md`](docs/balance-spikes/certification-baseline.md) | Baseline deck-space certification/audit runs (starter candidate selection + unfair/degenerate deck audits) with findings and caveats |

## Current plan in one line

Build the deterministic headless rules engine and its automated test suite first, prove the loop with a thin playable prototype, then expand to five factions, 20 ordered coalitions, simulation-driven balance, and host-authoritative multiplayer on Godot 4.8.

## Next steps

1. **Reset alpha confirmation (RESET-46/47/51):** calibrate the cost model (the former three Doctrine activation overrides were removed by the passive-only Doctrine v2 revision), run confirmation balance banks, and have the designer review reset-alpha balance; the 2026-12-28 initial screen is small-sample observations only (Military underperformance, Industry/Government strength, starter deck-out/stall risk), not certification.
2. **M4 — Factions and coalitions:** review alpha content names/numbers, add dual-faction/ordered-coalition cards and preset decks, complete the 150-card Gen-1 target, and validate the 20 ordered pairings.
3. **M5 — AI and balancing:** multiple bot tiers, reproducible simulation reports, balance passes from playtest + simulation evidence, and guardrail calibration.
4. **M6/M7:** host-authoritative multiplayer over Tailscale/LAN, full setup/deckbuilder UX, content freeze, and release candidate.

## Not in scope for the first vertical slice

Roguelike campaign, narrative progression, extra Generations, monetization, trading, ranked matchmaking, public server infrastructure, and cinematic cutscenes.
