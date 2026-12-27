# Iron Charter - M3 Playtest Guide (Alpha)

Status: **M3 playable alpha - live on Windows and in active playtest/polish.** Provisional content/balance; not a release candidate.

## 1. What is ready

- Deterministic headless rules engine with generic static/triggered/activated abilities, Doctrine persistent effects, APNAP trigger queue, automatic Operations, player-chosen resource payment (when multiple allocations are legal), multi-defender blocking, multi-blocker damage ordering, simultaneous combat damage, Leaders (+2 generic redeployment tax), and victory/elimination.
- Seeded Gen-1 alpha content: **50 tiered cards** (10 per faction: 5 Line, 3 Specialist, 2 Elite), **10 Leaders** (2 per faction), **10 Doctrines** (2 per faction), **15 keywords** (three per faction: **Overclock, Retrofit, Salvage; Formation, Ambush, Barrage; Dividend, Brokerage, Tariff; Levy, Garrison, Fortify; Exploit, Hit, Poison**), **4 tiers** with shared copy limits and mana-worth-to-cost ratios (all non-Unit cards are tiered), **2 token definitions**, **5 Proposed `solo_starter` starter decks** (40 cards, `tier_1` only, 8 copies of each of the five faction `tier_1` cards; Underworld uses The Crime Lord provisionally), and **5 Standard faction presets** (4 copies of each of the 10 faction cards). Every card, Leader, and Doctrine cost is derived deterministically from `data/sim/card-cost-model.json` and checked by `tools/card_cost.py --check`; see [`CARD_SYSTEM.md`](CARD_SYSTEM.md).
- New **Proposed core-mechanics package** (implemented, pending designer confirmation): **tokens** (Foundry Worker, Recruit), **Shield** damage prevention, **Debt** resource tax, **Pin** attack/block suppression, and **Graveyard Unit recovery**, with capacity ramp now concentrated in Industry. The player side header shows Shield and Debt totals when nonzero, cards show a PINNED badge, and card details/resource summaries surface the new state; see `GAME_RULES.md` §10.6.
- Arena-style rules-free Godot GUI: dark-industrial theme, full-screen match setup, larger custom-drawn card faces with clear color-coded type ribbons (icon + Unit/Infrastructure/Directive/Operation label + subtitle), keyword chips/ability hints without hovering, cost/stat/status presentation, and hover expansion showing fitted full card text, one cohesive two-tier board mat per side (Tier 1 borderless battlefield: Leader/Doctrine lanes, larger Units/Infrastructure lanes, Operations lane; Tier 2 recessed support rail: faction-colored Resources chips, clickable Graveyard/Processed/Deck/Hand piles showing actual card faces), auto-advance for empty phases, drag-and-drop plus single-action click-to-act / multi-action menus / click-to-inspect info popups (only Unit cards can be processed; processed Units stay face-up in the Processed pile), minimizable decision prompts with Open Decision recovery, damaged units showing remaining toughness, shared event-driven feedback motion (deploys/draws/processing/attacks/blocks/damage/destruction/life/resources/phases), center-bar combat guidance, How to Play help modal with Esc-to-close, match log, concede/quit confirmations, game-over overlay with new-match vs same-seed replay, Quit button, and in-game version / Check for Updates / Update Game controls.
- Balance simulation + scenario suite across **1v1, 2v2, 3v3, and 3-6 player FFA** (`tools/balance_report.py`, `tools/scenario_probe.gd`) and per-format release balance requirements gate (`tools/balance_gate.py`, `balance-gate` workflow).
- Deterministic `HeuristicBot` + `RandomBot` over `PlayerView`/legal actions only.
- Seeded simulation bridge: `python tools/sim.py` / `tools/run_sim.gd` with invariant checks each action.

## 2. How to playtest

### GUI (human vs CPU)

Install with the Windows bootstrap from [the game page](https://andrewherubin.github.io/iron-charter/) (`IronCharter-Setup.exe`), then run the desktop shortcut or `launch.cmd`. Or run directly from a checkout:

```powershell
$env:GODOT_BIN = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
& $env:GODOT_BIN --path .
```

`install.cmd` downloads Godot 4.8 stable into `.tools/godot` automatically when Godot is not already configured and creates a direct-to-Godot desktop shortcut (no persistent PowerShell/console window). The game launches fullscreen by default. Python is not needed to play; `update.cmd` just pulls the latest code with git and refreshes Godot if missing. Python 3.13+ is optional and only used for developer tooling (`tools/ci.py`, `tools/sim.py`). In the GUI, the top-bar **Check for Updates** button compares your local commit with origin, and **Update Game** launches `update.cmd` / `update.ps1` in a new console window; restart the game when it finishes.

1. On the full-screen setup panel, pick You/AI factions, Leaders, and Doctrines (rules text previews update with each choice), set a seed, and click **Start Match**. **Match Setup** in the top bar reopens it during a match.
2. Each side is one cohesive board mat split into two tiers. **Tier 1** holds the battlefield sections: **Leader** and **Doctrine** lanes (side-by-side left), **Units** and **Infrastructure** lanes (drop cards here to deploy/build; a deployed Leader moves from the Leader section into Units), and **Operations** (drop an Operation to set it). **Tier 2** is the recessed support rail: **Resources** (faction-colored chips show available/capacity and dim when spent out; drop a hand Unit card here to process it, or on a specific resource chip for colored processing) plus clickable **Graveyard**, **Processed**, **Deck**, and **Hand** piles. Graveyard and Processed tiles show the actual top card face(s) in a fanned stack; clicking a pile opens its card list with real card previews beside full details. Destroyed/discarded/spent cards go face-up to the Graveyard, and processed Unit cards stay face-up in the Processed pile so future effects can reference them. The hand is a compact labeled strip at the bottom showing the card count.
3. **Drag and drop** or **click**:
   - Drag a hand card onto a valid section, target card, player bar, or the **DROP TO PLAY** zone; invalid drops show a message in the center bar/log.
   - Click a card or Doctrine to act: outside combat, if only one legal action is available it runs immediately; if several are available a popup lists every play, process color, activated ability, leader deployment, or target choice for that source (primary play actions first); if none are available the card details open with a contextual note. In combat, attack/block choices from clicks or menus always stage first and wait for **Confirm Attack** / **Confirm Blocks**. Clicking an already staged attacker or blocker removes it from staging. Cards with a legal action now get a green glow. If a generic cost could legally be paid with more than one resource type, a **CHOOSE PAYMENT** prompt opens before submission so you can allocate which resources cover the generic amount (required colored pips stay fixed; Confirm submits through engine validation).
   - Hover any card to expand it near the cursor with the full card text; the compact cards on the board omit long rules text until hovered.
   - Use the center-bar primary button for **End Turn / End Phase**, **Skip Blocks**, **Resolve Combat**, etc. Pending triggered Operation/ability choices open a decision popup that can be **minimized** (button or Esc) so you can inspect the board, piles, cards, log, or help while it stays pending; the center bar then shows a **Decision pending** note and **Open Decision** button to bring it back. When you have two or more simultaneous triggers from your own cards, the order prompt asks which trigger resolves next. When you have no action available other than ending the phase, the status line shows an auto-advance notice and the UI advances phases after a short pause.
   - Only **Unit** cards can be processed into resources; dragging another card type onto Resources shows why it is rejected. Processed Units remain visibly stored in the Processed pile instead of vanishing.
   - During combat the center bar guides the current step: drag or click a ready unit onto the opponent's **LIFE** bar (or pick an attack action from its popup) to stage attackers - repeat for multiple attackers - then click **Confirm Attack**. While defending, drag or click a ready unit onto an attacking enemy to stage blocks, then click **Confirm Blocks** (or **Clear** / **Skip Blocks**; click a staged unit again to unstage it). Combat actions never submit on click or drag alone. When the defender is done, the attacker clicks **Resolve Combat** to apply damage. If any attacker is blocked by two or more units, Resolve Combat opens an **ORDER BLOCKERS** prompt so you can reorder which blocker takes damage first (assignment order is the default). Shared event feedback animates deployments, draws, processing, attacks, blocks, damage numbers, destruction, life/resource changes, and phase changes; damaged units show their remaining toughness (a 2/3 unit with 1 damage reads 2/1) with a red-tinted P/T badge.
   - Top-bar **Actions** opens the full fallback list of every legal action; **Log** opens the match log; **Help** opens the How to Play guide. Neither is a persistent sidebar. **Concede Match** and **Quit** during a live match ask for confirmation. Press **Esc** to close an open dialog or cancel Match Setup.
4. The CPU plays through the same validated action protocol using the heuristic bot with a short pacing delay. On game over, **New Match...** opens Match Setup to pick new choices/seed, while **Replay Same Seed** repeats the exact same deterministic match. Top-bar **Check for Updates** compares with origin; **Update Game** launches `update.cmd` in a new window (restart after it finishes).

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

| Faction | Keywords | Alpha mechanical focus | Signature Directives | Weakness |
| --- | --- | --- | --- | --- |
| Industry | **Overclock, Retrofit, Salvage** | capacity ramp, permanent stat upgrades, extra processing, Foundry Worker tokens, wide/tall board compounding | Rolling Overtime (capacity + Foundry Worker + extra processing), Mass Production (team permanent buff + chosen extra + draw) | slower setup, less disruption |
| Military | **Formation, Ambush, Barrage** | attack-triggered team power/toughness, attack AoE fire support, defensive counter-damage, Recruit tokens, Pinning key units | Tactical Strike (Pin + draw), Coordinated Push (team buff + AoE + draw) | runs out of cards/reach in long games |
| Commerce | **Dividend, Brokerage, Tariff** | deploy/upkeep life drain, paid card+Debt engine, Debt resource tax, bounce, any-permanent removal | Hostile Takeover (bounce + draw + Debt), Leveraged Buyout (any-permanent removal + draw 2 + Debt) | lower raw defense, needs a board |
| Government | **Levy, Garrison, Fortify** | attack taxes + Shield, defensive buffs, infrastructure Shield, discard, removal | Regulatory Writ (any-permanent removal + drain + Shield), State of Emergency (discard/drain + Shield + extra Doctrine activation) | slower proactive clock |
| Underworld | **Exploit, Hit, Poison** | life-for-cards draw, attack-unit pings, attack drain, discard/bounce disruption, Graveyard Unit recovery | Shakedown (mass discard + drain + draw), Extortion (heavy drain + draw with life loss) | fragile units and life total |

Leaders and Doctrines are listed from the in-game dropdowns (content files under `data/generations/gen-01/`). The complete card, Leader, Doctrine, keyword, and starter-deck list is also published on the GitHub Pages site at `cards.html` (generated by `tools/build_site_cards.py`).

## 4. Known limitations / provisional items (not final decisions)

- Alpha content is provisional (agent-authored names/cost weights, tuned via simulation data) and uses only the implemented closed vocabulary. No dual-faction or ordered-coalition cards/decks yet; all starter decks are mono-faction.
- Gen-1 keywords (fifteen: `overclock`, `retrofit`, `salvage`, `formation`, `ambush`, `barrage`, `dividend`, `brokerage`, `tariff`, `levy`, `garrison`, `fortify`, `exploit`, `hit`, `poison`) are schema-validated closed-vocabulary templates in `data/generations/gen-01/keywords.json`; cards/Leaders reference them and `ContentRuntime` expands the `{amount}` placeholder at runtime. Keywords are allowed on units, infrastructure, and Leaders only. New keywords require a rules-glossary entry plus schema-validated definition data; per-card scripting is not supported.
- All cards (including Infrastructure, Directive, and Operation cards) and Leaders are tiered. Current provisional ratios in `data/generations/gen-01/tiers.json` are 1.0/1.2/1.4/1.6 with shared copy limits 20/12/8/1 (`DECISIONS.md` U-13). Standard uses 40 cards, max 4 copies per card, and shared per-tier copy caps; Standard presets use 4 copies of each of the 10 faction cards. The Proposed `solo_starter` format allows only `tier_1` cards in 40 cards with max 8 copies/card and a tier_1 cap of 40; its starter decks use 8 copies of each of the five faction `tier_1` cards and are not Standard-legal.
- Card/Leader mana values and costs plus activated and Doctrine ability costs come from `data/sim/card-cost-model.json`; changing weights and running `python tools/card_cost.py --apply --check` rewrites costs deterministically. Authored rules text is manual, so update it when costs change. Cost weights are a first balance-pass calibration and remain provisional.
- GUI playtest client is 1v1 human vs CPU. Team/FFA setup UI and multiplayer sessions remain M6/M7.
- Balance simulation and release gate cover **1v1, 2v2, 3v3, and 3-6 player FFA** (team pods cover all 10 two-faction teams in 2v2 and all 10 three-faction teams in 3v3; FFA pods cover all three-faction subsets in ffa3, all four-faction subsets in ffa4, rotated seats in ffa5, and all-faction pods with one duplicate in ffa6; faction Leaders/Doctrines rotate across multi-seat pods; FFA metrics use uniform 1/player-count fair-share baselines).
- Trigger windows implemented: `turn_started`, `turn_ended`, `attacked`, `attack_declared`, `unit_deployed`, `infrastructure_deployed`, `leader_deployed`, `leader_destroyed`, `unit_destroyed`. No conditions/filters yet; triggers are controller-centric. `infrastructure_deployed` fires for the deploying player after their infrastructure enters the battlefield.
- Doctrine persistent effects support setup capacity/life, setup Shield (Civic Administration), setup tokens (Combined Arms Command), one-time setup draws (Open Ledger, Black Market), and continuous `modify_stats` friendly-unit auras (Assembly Line, Fire Superiority, Assassin's Guild, Civil Defense). `extra_processing`/`extra_activation` reset their once-per-turn flags where explicitly printed.
- Within-player simultaneous triggers prompt the controlling player to choose which trigger resolves next (`trigger_order` -> `order_triggers`); APNAP ordering across players is preserved.
- Multi-blocker attacker ordering prompts the attacking player in the GUI when an attacker has two or more blockers; explicit `attacker_orders` must list every assigned blocker exactly once (invalid orders are rejected with `INVALID_ATTACKER_ORDER` without mutating state). Headless callers/bots that omit orders fall back to blocker assignment order.
- Payment choices: the GUI prompts when multiple resource types could pay a generic cost; explicit payments must match the exact total cost (no overpay/underpay) and colored pips must be paid from their faction.
- Operations trigger automatically and resolve automatically (designer clarification 2026-12-26); no may/decline.
- No search-deck, mulligan, or card activated-ability cost discounts yet. The new core-mechanics package (tokens, Shield, Debt, Pin, Graveyard recovery) is **Proposed** pending designer confirmation; card assignments and costs remain provisional alpha tuning.
- Unresolved designer questions (see `DECISIONS.md`): U-06 (life/opening/mulligan/block-commit/first-player compensation), U-05 (Operation complexity), U-03/U-04 (Leader/Doctrine combination and M4 content targets), U-13 (final tier names/caps/ratios), U-01 (name/license).

## 5. Initial automated observations (provisional, historical prototype samples)

Not balance conclusions - recorded to focus the Core Loop Review and later M5 sweeps. Older samples below predate later balance/content iteration; run `tools/balance_report.py` or the `balance-gate` workflow for current measurements.

- **2026-12-27 core-mechanics quick snapshot** (seed `20261227`, heuristic, `--profile quick`, 150 matches across seven formats after I-48): 1v1 averaged **14.6 turns**; scenario probe measured 50 cards / 10 Leaders / 10 Doctrines / **91 abilities** and 17 effect ops with 0 errors. In the 25-game 1v1 faction matrix: Commerce 9-1, Industry 7-3, Military 5-5, Government 3-7, Underworld 1-9; first player 15/25. Capacity gain occurred only in Industry (12.8/game), while Shield, Debt, token, and Pin telemetry appeared in simulated matches. Small samples and first-pass tuning make these directional only; Underworld/Government tuning and full release balance certification remain open.
- **2026-12-27 faction deep-dive quick snapshot** (seed `20261227`, heuristic, `--profile quick`, 150 matches across seven formats after I-47): 1v1 averaged **11.5 turns** (105 total 1v1 matches: 25 faction-matrix, 40 leader-matrix, 40 doctrine-matrix); scenario probe measured 50 cards / 10 Leaders / 10 Doctrines / **91 abilities** and 12 effect ops with 0 errors. In the 25-game 1v1 faction matrix, Commerce 8-2, Government 8-2, Industry 4-6, Military 4-6, Underworld 1-9; first player 17/25. Small samples and first-pass content tuning make these directional only; the full release balance gate has not been certified for this redesigned pool.
- **2026-12-27 tiered 50-card pre-deep-dive quick snapshot** (seed `20261227`, heuristic, `--profile quick`, 150 matches): 1v1 averaged **13.9 turns**; 50 cards / 10 Leaders / 10 Doctrines / 74 abilities measured with 0 errors; faction matrix Commerce 7-3, Military 8-2, Government 4-6, Industry 4-6, Underworld 2-8. Historical, before I-47.
- **2026-12-27 earlier 75-card tuning snapshot** (seed `20261226`, heuristic, 50-game 1v1 faction sample, 2 games per ordered pairing; historical): average **15.6 turns**; faction win rates Commerce 55%, Government 50%, Industry 45%, Military 45%, Underworld 55%; first-player rate 58% (29/50). This predates the tiered 50-card / 10-keyword redesign (I-45).
- 1000 seeded `heuristic` matches (industry P1 vs military P2, seed 5000): **1000/1000 completed**, 0 invariant/action errors, average ~14.9 turns / 146 actions; P1 (industry/first player) won 928, P2 won 72.
- 100 seeded `heuristic` matches across all 20 ordered faction pairings (5 games each): 100/100 completed, average 19.6 turns; faction wins Commerce 22, Industry 31, Military 15, Government 16, Underworld 16 (small samples).
- 40-game heuristic checks: industry beat government 35/40 and military 32/40 regardless of seat; mirror matches (industry/industry 28/12, military/military 27/13 for seat 0) show a strong first-player/attacking advantage under the current bot and alpha content.

Implications for review: check whether the Industry/Commerce value engines and Government/Military payoffs feel fair in human play, and whether the first-player skip-first-draw compensation (U-06) is sufficient. Balance tuning is planned for M5 after designer playtest notes.

## 6. Verification commands

```powershell
python tools/validate_content.py --fixtures
python tools/card_cost.py --check
python tools/build_site_cards.py --check
python -m unittest discover -s tools/tests -v
python tools/ci.py
```

Full gate currently covers content/schema, deterministic card/keyword cost checks, Python validator/cost-model tests, gdformat/gdlint, headless import, unit/integration tests (engine rules, content pipeline/alpha content, keyword runtime expansion, AI bots, UI helpers, balance telemetry/suite, scenario probes for every card/ability/op/trigger/scope/duration, thresholds evaluator, simulation batch), and headless smoke.
