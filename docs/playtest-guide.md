# Iron Charter — M3 Playtest Guide (Alpha)

Status: **M3 playable alpha — ready for Core Loop Review (designer playtest).** Provisional content/balance; not a release candidate.

## 1. What is ready

- Deterministic headless rules engine with generic static/triggered/activated abilities, Doctrine persistent effects, APNAP trigger queue, automatic Operations, multi-defender blocking, simultaneous combat damage, Leaders (+2 generic redeployment tax), and victory/elimination.
- Seeded Gen-1 alpha content: **75 cards** (15 per faction), **10 Leaders** (2 per faction), **15 Doctrines** (3 per faction), and **5 legal 40-card mono starter decks**.
- Rules-free Godot GUI with content-driven setup (faction, Leader, Doctrine, seed), PlayerView-based board, card/ability detail panel, targeting/pending-decision prompts, combat attack/block builders, and automatic heuristic CPU turns.
- Deterministic `HeuristicBot` + `RandomBot` over `PlayerView`/legal actions only.
- Seeded simulation bridge: `python tools/sim.py` / `tools/run_sim.gd` with invariant checks each action.

## 2. How to playtest

### GUI (human vs CPU)

Install with the Windows bootstrap from [the game page](https://andrewherubin.github.io/iron-charter/) (`IronCharter-Setup.exe`), then run the desktop shortcut or `launch.cmd`. Or run directly from a checkout:

```powershell
$env:GODOT_BIN = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
& $env:GODOT_BIN --path .
```

`install.cmd` downloads Godot 4.8 stable into `.tools/godot` automatically when Godot is not already configured and creates a desktop shortcut. Python is not needed to play; `update.cmd` just pulls the latest code with git and refreshes Godot if missing. Python 3.13+ is optional and only used for developer tooling (`tools/ci.py`, `tools/sim.py`).

1. Pick P1 (you) and P2 (AI) factions, Leaders, and Doctrines; set a seed; click **New Match**.
2. Click cards to inspect their rules text/abilities; use the **Legal Actions** panel for processing, deployment, Directives, infrastructure, setting Operations, Doctrine/ability activation, ending phases, and combat.
3. In Combat, select attackers + targets in the attack builder (multi-attacker supported); as defender, choose blockers or skip; pending triggered abilities/Operations prompt for target selection.
4. The CPU plays through the same validated action protocol using the heuristic bot.

### Headless human vs CPU

```powershell
& $env:GODOT_BIN --headless --path . --script res://tools/play_vs_ai.gd -- --seed 1 --p1 industry --p2 military --human_seat 0 --bot heuristic
```

Optional overrides: `--p1_leader <id> --p1_doctrine <id> --p2_leader <id> --p2_doctrine <id>`.

### CPU vs CPU simulation

```powershell
python tools/sim.py --games 20 --seed 1 --p1 industry --p2 military --bot heuristic --max_actions 1600
```

## 3. Faction snapshots (alpha)

| Faction | Alpha mechanical focus |
| --- | --- |
| Industry | capacity ramp, wide-unit anthems, salvage/attrition, permanent upgrades |
| Military | formation stat auras, attack-triggered pressure, defensive Operations, hard unit removal |
| Commerce | repeatable draw/capacity engines, life-for-cards leverage, bounce/hostile takeover, contract Operations |
| Government | life-gain institutions, regulation debuffs, sweep/upkeep engines, broad removal |
| Underworld | fragile aggression, discard/bounce disruption, self-damage draw, extra processing, sabotage |

Leaders and Doctrines are listed from the in-game dropdowns (content files under `data/generations/gen-01/`).

## 4. Known limitations / provisional items (not final decisions)

- Alpha content is provisional (agent-authored names/numbers) and uses only the implemented closed vocabulary. No dual-faction or ordered-coalition cards/decks yet; all starter decks are mono-faction.
- GUI playtest client is 1v1 human vs CPU. Team/FFA setup UI and multiplayer sessions remain M6/M7.
- Trigger windows implemented: `turn_started`, `turn_ended`, `attacked`, `attack_declared`, `unit_deployed`, `leader_deployed`, `leader_destroyed`, `unit_destroyed`. No conditions/filters yet; triggers are controller-centric.
- Within-player simultaneous triggers resolve in deterministic scan order (no player ordering chooser yet); APNAP ordering across players is implemented.
- Multi-blocker attacker ordering uses explicit `attacker_orders` when supplied, otherwise blocker assignment order; no blocker-order chooser in the GUI yet.
- Operations trigger automatically and resolve automatically (designer clarification 2026-12-26); no may/decline.
- No tokens, search-deck, mulligan, or card activated-ability cost discounts yet.
- Unresolved designer questions (see `DECISIONS.md`): U-06 (life/opening/mulligan/block-commit/first-player compensation), U-05 (Operation complexity), U-03/U-04 (Leader/Doctrine combination and M4 content targets), U-01 (name/license).

## 5. Initial automated observations (provisional, small samples)

Not balance conclusions — recorded to focus the Core Loop Review and later M5 sweeps:

- 1000 seeded `heuristic` matches (industry P1 vs military P2, seed 5000): **1000/1000 completed**, 0 invariant/action errors, average ~14.9 turns / 146 actions; P1 (industry/first player) won 928, P2 won 72.
- 100 seeded `heuristic` matches across all 20 ordered faction pairings (5 games each): 100/100 completed, average 19.6 turns; faction wins Commerce 22, Industry 31, Military 15, Government 16, Underworld 16 (small samples).
- 40-game heuristic checks: industry beat government 35/40 and military 32/40 regardless of seat; mirror matches (industry/industry 28/12, military/military 27/13 for seat 0) show a strong first-player/attacking advantage under the current bot and alpha content.

Implications for review: check whether the Industry/Commerce value engines and Government/Military payoffs feel fair in human play, and whether the first-player skip-first-draw compensation (U-06) is sufficient. Balance tuning is planned for M5 after designer playtest notes.

## 6. Verification commands

```powershell
python tools/validate_content.py --fixtures
python -m unittest discover -s tools/tests -v
python tools/ci.py
```

Full gate currently covers content/schema, Python validator tests, gdformat/gdlint, headless import, unit/integration tests (engine rules, content pipeline/alpha content, AI bots, UI helpers, simulation batch), and headless smoke.
