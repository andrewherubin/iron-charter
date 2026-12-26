# Iron Charter — Decision Register

Status: living document, synchronized at every milestone.

## Classification

Use these labels consistently. Do not present a proposal as established.

| Label | Meaning |
| --- | --- |
| **Established** | Explicitly agreed by the designer or fixed by the design handoff. |
| **Implementation choice** | Technical decision the coding agent is authorized to make. Can be revisited by the agent with a documented reason. |
| **Proposed** | Concrete default recommended by the agent, awaiting designer approval or playtest evidence. Safe to implement behind a flag/tunable where practical, but must remain labeled Proposed until accepted. |
| **Unresolved** | A meaningful question that still needs a decision; blocking scope is noted. |

---

## 1. Naming

**Iron Charter** was selected by the agent on 2026-12-24 under the designer's instruction to rename the project from *Metropolis*.

- *Iron* signals the dark-industrial fantasy setting.
- *Charter* signals organizations, institutions, authority, and the prize they contest.
- It favors no faction and implies no canonical owner of the capital.
- Working subtitle: **A Game of Contested Power**.
- Alternatives considered and rejected: *Interregnum* (crowded title, obscure), *Writ & Ruin* (evocative but less clear about industry and organizations), *The Vacant Seat* (generic), *Charterfall* (existing uses).

Classification: **Implementation choice** for repo/title bootstrap, provisional until the designer confirms public branding (U-01).

---

## 2. Established decisions (from the design handoff)

| ID | Decision |
| --- | --- |
| E-01 | Gameplay comes first. Factions and lore support gameplay and do not constrain mechanics for realism. |
| E-02 | Setting: dark industrial fantasy with prominent, varied magic and coexisting species. Factions are institutional, not racial. |
| E-03 | Generations group card releases and define legality. Old cards stay playable in their own formats; Generations are not chronological. |
| E-04 | Distinguish faction archetype, faction incarnation, Generation, and card. Do not build future Generations now. |
| E-05 | First Generation contains five factions: Industry, Military, Commerce, Government, Underworld. |
| E-06 | All factions must be competitively viable, share foundational rules, have multiple viable strategies, meaningful weaknesses, and coalition value. No faction exclusively owns basic actions. |
| E-07 | Each faction has multiple Doctrines. A Doctrine combines a persistent strategic effect and a meaningful activated ability with costs/restrictions. Doctrines belong to the primary faction. |
| E-08 | Doctrine and Leader are separate concepts; the Leader belongs to the primary faction. |
| E-09 | Decks may be mono-faction or ordered two-faction coalitions. Maximum two factions. Order matters. Primary identity remains dominant. Leader is primary-only; senior roles are primarily primary; dual-faction cards represent integration and are optional. |
| E-10 | Every faction must offer something valuable to every other and gain something from every other. The 20 ordered pairings listed in the handoff are the thematic foundation. |
| E-11 | Card layers represent organizational operations (Leader, Doctrine, personnel, infrastructure, directives, operations). Working names may be improved. |
| E-12 | Operations (pre-invested trap effects that trigger later) are preferred over excessive instant-speed interaction. Designer clarified 2026-12-26: set face-down by paying cost; trigger and resolve automatically when condition is met; no player intervention. |
| E-13 | Processing: process a creature from hand to generate a persistent resource; the card enters a Processing Zone, is no longer deployable, and is not destroyed (no death triggers). Resources are faction-colored. Several details were left open. |
| E-14 | Defeat is based on life. Leaders are deployable; redeploying a destroyed Leader uses an incremental tax. Unit damage clears rather than persisting indefinitely. In multiplayer, each attacking unit independently selects an opposing player. |
| E-15 | Victory: FFA last survivor wins; a team loses when all its players are eliminated. Each player has independent life. Details finalized in prototype. |
| E-16 | Multiplayer must support 1v1, 2v2, 3v3, FFA, up to six players, and any mix of humans/CPU. Each player independently owns all game components. Team identity is separate from player identity. |
| E-17 | Turns are sequential; alternating seating is suggested (A-B-A-B; A-B-C-A-B-C); eliminated players are skipped. Teammates cannot attack each other. In FFA any other living player can be targeted. The targeted player assigns blockers. Teammates do not block for each other unless a card permits it. |
| E-18 | Elimination removes a player's battlefield cards, Operations, Leader/Doctrine functions, resources, hand, deck, and discard from active play. Assets are not transferred. Surrender behavior is open. |
| E-19 | Every card effect declares machine-readable target scope; global effects are balanced with player count. |
| E-20 | CPU players use the same legal-action interface and rules engine as humans, with no separate rules and no hidden information. Headless simulation is required. |
| E-21 | Godot 4.x, typed GDScript preferred. Separate core rules, cards, factions/doctrines, deckbuilding, AI, networking, presentation, and testing. Core rules must not depend on UI nodes. |
| E-22 | Data-driven cards/factions/Doctrines/Generations with a consistent schema and a controlled, composable effect system. Avoid a general-purpose scripting language unless necessary. |
| E-23 | Determinism where practical: initial state + actions + seed must reproduce outcomes. |
| E-24 | Host-authoritative networking: host validates and resolves actions; clients submit intents. No second rules implementation, no trusted clients, no hidden-information leaks. Tailscale is connectivity only, not the authority layer. LAN/direct IP must remain configurable. |
| E-25 | Testing is foundational: unit, integration, end-to-end, regression, and simulation tests; CI quality gates; testability without UI. |
| E-26 | Documentation set must stay synchronized with implementation. |
| E-27 | Non-goals for the first slice: roguelike campaign, elaborate narrative, extra full Generations, monetization, trading, ranked matchmaking, public server infrastructure, elaborate lore databases, unnecessary visual effects, complex systems without demonstrated need. |

### Repository governance (designer-directed, 2026-12-24)

- The GitHub repository `andrewherubin/iron-charter` is **public** and owned solely by the designer's `andrewherubin` account. The agent commits and pushes directly on the designer's behalf; no external collaborator, second reviewer, or code-owner approval gate is required unless the designer requests one.
- `main` is protected against deletion and force-pushes. The `quality-gate` CI workflow runs on pushes to `main` and on pull requests, and must pass; run `python tools/ci.py` locally before pushing.
- Pull requests are optional for larger/riskier changes. When used, all configured checks must pass before merge.
- Public visibility is settled; title branding and license remain open in U-01. No `LICENSE` file is added without designer confirmation.

---

## 3. Implementation choices (agent-authorized)

| ID | Choice | Rationale / revisit condition |
| --- | --- | --- |
| I-01 | Working title **Iron Charter**. | See §1. Revisit only if designer rejects before public branding. |
| I-02 | Engine: **Godot 4.8 stable**, typed GDScript only unless profiling justifies otherwise. | Stable version available locally; matches handoff preference. |
| I-03 | Public repository `andrewherubin/iron-charter`; old `Metropolis` repository is untouched; the agent pushes directly on the owner's behalf; `main` is protected against deletion and force-pushes, with `quality-gate` CI kept green. | Designer-directed repository governance; public visibility and direct agent push authorized 2026-12-24. |
| I-04 | Root-level Godot project (`project.godot` at repo root) with `src/`, `data/`, `tests/`, `tools/`, `docs/`. | Short headless commands, clear library boundaries. |
| I-05 | Content stored as JSON validated by JSON Schema; runtime loads into typed GDScript definitions; effects use a closed registry of parameterized effect handlers. | Diffable, tool-friendly, language-neutral for Python sim/report tooling; avoids per-card code. |
| I-06 | Core engine uses `RefCounted` classes only; no `Node`, scene tree, autoload, input, transport, or UI imports. | Headless tests and deterministic simulation. |
| I-07 | In-repo headless GDScript test runner (`tests/run_tests.gd`), non-zero exit on failure, optional filters. | Zero addon dependency; full control over exit codes and CI. Can swap to GUT if maintenance cost grows. |
| I-08 | Tooling in Python 3.13 (`tools/`), orchestrated for local and CI use; Godot pinned to 4.8 stable in CI. | Content validation, report aggregation, environment-agnostic commands. |
| I-09 | Actions are serializable commands `{action_id, actor, type, payload}`; the engine returns `{events, error?}` and mutates state only after validation. State snapshots and event logs support replay/hash checks. | One interface for tests, AI, UI, simulation, and networking. |
| I-10 | Hidden-information control is a projection layer over a full state snapshot; the same `PlayerView` redaction serves AI and network clients. | One audited boundary instead of scattered checks. |
| I-11 | Networking transport is ENet over UDP (Godot multiplayer facilities) behind a transport adapter; default port documented when implemented. | Standard, free, works over LAN/Tailscale. |
| I-12 | Simulation results are JSONL per game plus aggregated JSON/Markdown/CSV reports; schedules are seed-derived and reproducible. | Deterministic analysis and CI-smokeable. |
| I-13 | Each milestone closes with a report, docs sync, and a tagged commit; PRs use the gates in `TESTING.md`. | Traceability and review. |
| I-14 | Deterministic RNG (`src/core/rng.gd`): xoshiro128** with SplitMix32 seeding, masked 32-bit arithmetic, rejection sampling for bounded integers, Fisher-Yates shuffle, serializable 4-word state, fixed reference-vector tests. | Portable deterministic PRNG without relying on engine/global RNG or 64-bit overflow. Revisit only if statistical or performance evidence requires it. |
| I-15 | Content schema draft v0 uses JSON Schema draft 2020-12 (`data/schemas/`), generation content under `data/generations/gen-01/`, formats under `data/formats/`, decks under `data/decks/`; Python validator `tools/validate_content.py` with pass/fail fixtures. | Language-neutral, diffable content; schema draft is intentionally revisable until alpha freeze in M3. |
| I-16 | In-repo headless GDScript runner prints `SUMMARY passed= failed= total= files=`, captures engine errors during tests, fails zero-assertion tests, and returns exit codes 0/1/2; Python tests use stdlib `unittest`. | Zero addon dependency for Godot; prevents empty/aborted tests from passing; stdlib tests avoid extra Python dependencies. |
| I-17 | Single local/CI quality gate `python tools/ci.py`: validator + fixtures, Python tests, gdformat, gdlint, headless import, headless Godot tests, smoke; GitHub Actions job `quality-gate` on Python 3.13 with pinned Godot 4.8 stable (SHA-512 verified Linux archive). | One reproducible command locally and in CI; stable check name for CI status reporting. |
| I-18 | Card/Leader runtime ability model: schema `static`/`triggered`/`activated` abilities are preserved on runtime instances. Static abilities currently support continuous `modify_stats` auras (recomputed from base stats + temporary effects + active sources). Triggered abilities fire for events `turn_started`, `turn_ended`, `attacked`, `attack_declared`, `unit_deployed`, `leader_deployed`, `leader_destroyed`, `unit_destroyed` using controller-centric eligibility (e.g., `unit_deployed` triggers only that deploying player's abilities). Activated abilities use the `activate_ability` action with development/combat/any timing, explicit cost payment, and per-card `abilities_used` turn tracking for `once_per_turn`. | Extends accepted ability structure (P-08, §7.5) to a data-driven closed model; expand registered trigger events only with content compiler tests. |
| I-19 | Trigger queue and ordering: triggers are collected into state.pending_triggers and resolved APNAP (active player first, then turn order). Within one player's triggers, deterministic scan order is used (operation zone order, then battlefield deployment order and ability order) until a per-player ordering UI is added. Targeted automatic triggers either prompt `operation_trigger`/`ability_trigger` pending decisions or consume/fizzle with no legal targets. Combat blocks window is deferred (`deferred_combat`) until attacked/attack triggers finish. | Implements §5.6/6.2/9.3 ordering; scan-order fallback is a documented M3 limitation because no ordering-choice UI exists yet. |
| I-20 | Effect/target vocabulary extensions: `modify_stats` (until_end_of_turn/while_source_on_battlefield/permanent), `spend_resource`, `discard_random` (seeded DeterministicRng step persisted in rng_state), `extra_processing`, `extra_activation`, `each` global effects for target ops, and operation-zone targeting (`own_operation`/`opponent_operation`, destruction moves face-up to discard without resolving). Full §10.2 scope set is implemented relative to effect controller; `defending_player` uses trigger context when available. | Extends closed effect registry without per-card code; schema/compiler validation remains authoritative. |
| I-21 | Combat resolution batch: all attack damage is computed against pre-batch state, unblocked player damage is applied together, then a single checkpoint destroys permanents with `damage >= toughness` (covering toughness <= 0) and runs triggers/victory. Multiple defending players choose blockers sequentially in APNAP/turn order via `pending_defenders`. Multi-blocker order uses explicit `attacker_orders` when supplied, otherwise deterministic blocker assignment order. | Implements P-06/§6.3–6.5; explicit blocker-order choice UI/actions remains a follow-up. |
| I-22 | Content pipeline split: `ContentRuntime` maps schema definitions (cards, Leaders, Doctrines, abilities) into engine configs; `ContentDB` (`src/content/`) loads generation JSON and starter decks read-only; `DeckValidation` enforces P-03/format deck rules; `MatchSetup` builds validated engine match configs and supports `random_first_player` via the seeded setup RNG. | Implements M3 content loader/deck validation/pre-match defaults; schema remains draft v0 and semantic content validation is exercised by tests. |
| I-23 | CPU bot interface: `HeuristicBot.choose_action(view, legal_actions, seat)` deterministic value-based policy (development/processing/combat/blocking/trigger targets) and `RandomBot` using caller-supplied `DeterministicRng`; both filter seat-valid actions, avoid concede, and receive only `PlayerView` + legal actions. GUI and batch runner use `HeuristicBot` when available. | Implements M3 baseline CPU behavior (P-13 provisional); no hidden info and same validated action protocol as humans. |
| I-24 | Playtest GUI: content-driven setup (faction/Leader/Doctrine from ContentDB + MatchSetup), view-based board/detail rendering, legal-action routing per pending decision seat, combined multi-attacker/blocker builders, and trigger/ability action support. UI modules stay rules-free and split to keep files under lint limits. | Implements M3 playable client; single human vs CPU (1v1) focus for Core Loop Review; multiplayer UX is later M6/M7. |
| I-25 | Alpha Gen-1 playtest content: 75 cards (15/faction mono), 10 Leaders (2/faction), 15 Doctrines (3/faction), five legal 40-card mono starter decks, using the implemented closed effect/trigger vocabulary; 150-card M4 target, dual-faction/coalition cards, and full balancing remain pending designer review/playtest data. | Provisional alpha set authored under delegated card-design authority; names/numbers to be reviewed at Core Loop Review / M4. |
| I-26 | Balance instrumentation/suite: public match events include card/ability ids; `BalanceMetrics` extracts per-seat cards, abilities, doctrines, triggers, and counters; `BalanceSuite` runs seeded faction/Leader/Doctrine matrices with alternating first player and mirrored seat order and aggregates cards/mechanics/coverage; `ScenarioProbe` exercises every card/Leader/Doctrine/ability/op/trigger/scope/duration in deterministic synthetic scenarios with measurable deltas; `tools/balance_report.py` writes JSON/Markdown reports. | Implements simulation-based balance analysis and scenario coverage measurement for M3/M5; no rules logic added; reports are analysis artifacts, not balance verdicts. |
| I-27 | Release balance requirements: `data/sim/release-requirements.json` defines broad release health bands and sample minimums; `tools/balance_gate.py` evaluates report + scenario probe and exits non-zero on failure; `.github/workflows/balance-gate.yml` runs `balance-gate` on release publication and `v*` tags; release profile uses heuristic bot, seed 20261226, 6 games per ordered faction pairing, 2 per Leader/Doctrine. Designer directive: every release requires balance requirements without demanding perfect balance. | Enforces release balance criteria while keeping PR `quality-gate` focused on deterministic correctness; failing requirements block release until fixed or explicitly re-baselined. |
| I-28 | Arena-style playtest UI: dark-industrial theme/backdrop/emblems, full-screen match setup with rules previews, custom-drawn cards (frame, cost/pips, rules, P/T, status badges, hover zoom, playable/selected states), opponent/player board rows, phase bar, hand, contextual action panel with expandable full legal-action fallback, combat builders, and game-over overlay. `UiArenaView` renders only `PlayerView`/legal actions; old `UiBoardView` helpers remain for compatibility. | Makes the playtest client comfortable for Core Loop Review while preserving rules-free UI boundaries and complete access to every legal action. |
| I-29 | In-game updater: top-bar `UiUpdatePanel` shows local version (VERSION file or `dev` plus short git SHA), `Check for Updates` runs `git fetch --prune origin` and compares local/remote branch (fallback `origin/main`), and `Update Game` launches `update.cmd`/`update.ps1` in a new console window with restart guidance; non-git/zip installs get reinstall guidance. Pure logic in `UiUpdateHelper` is unit-tested without running git/network. | Mirrors the Janus updater UX, works with the lean `update.cmd`/`update.ps1` flow, and handles missing git/offline/zip installs cleanly. |
| I-30 | Board layout and input redesign (designer feedback): removed the persistent Actions sidebar so the board uses full width; each side has dedicated two-row/column sections for Leader, Doctrine, Resources, Operations, Units, Infrastructure, and Zones, with a compact hand strip at the bottom. Input supports drag-and-drop (validated against engine legal actions via `UiDragDrop`, green/red drop outlines, staged multi-attacker/blocker combat), click-to-act popups listing every source action (play/process colors/activate abilities/attack/block), hover card expansion near the cursor showing full text (compact cards omit long rules until hovered), center-bar primary/combat buttons, required pending-decision dialog, and top-bar Actions/Log modal fallbacks. | Addresses navigation/crowding feedback while keeping rules-free UI, complete legal-action coverage, and deterministic click/drag paths tested at the pure-helper and engine-integration level. |
| I-31 | Launch/update/fullscreen/scaling fixes: `project.godot` defaults to fullscreen (`window/size/mode=3`); desktop shortcut and `launch.cmd`/`launch.ps1` start the GUI Godot executable directly/async so no persistent PowerShell or console session remains open; `UiUpdateHelper` converts Windows paths to backslashes for `cmd.exe start /D` (forward-slash roots caused "Invalid switch /Users" and broke Update Game); card widgets/hover zoom/resources/piles scale with view height (`UiArenaView._ui_scale`) alongside engine `canvas_items` stretch so UI and hover cards scale with resolution. | Fixes designer-reported broken updater, lingering PowerShell window, windowed default, and non-scaling UI. |
| I-32 | UI flow refinements (designer feedback): deployed Leaders render in and drag to the Units section (only Leaders still in the Leader Zone stay in the Leader section); the UI auto-submits the legal `end_phase` action after a short delay whenever the human deciding seat has no legal action other than `end_phase`/`concede` and no pending decision, modal, or game-over state; the Resources section is compact, with colored chips sized for drop targeting; a top-bar Quit button exits the game. | Removes forced clicks through empty phases and matches the board visual expectation that a deployed Leader is a unit. |
| I-33 | UX polish pass after a live-render review: player-facing card/Doctrine detail text replaces debug fields (IDs, raw flags, internal effect ops) with friendly type, faction, cost, stats, status, rules, flavor, and ability summaries; Help modal and Esc-to-close/cancel added; Concede Match and mid-match Quit require confirmation; board copy is side-aware and action-aware (opponent hints, empty placeholders, attack hint, life-bar copy, auto-advance status, resource available/capacity legend, dim zero-resource chips); hand strip is labeled with card count; playable glow uses green instead of amber; game-over offers "New Match..." (opens setup) vs "Replay Same Seed"; setup preview shows whole P/T values and friendly costs; zone rows have explanatory tooltips. | Reduces confusion for first-time players and prevents accidental destructive clicks without changing rules or engine legality. |

---

## 4. Proposals (status)

P-01..P-10 were accepted at **Rules Review 1 (2026-12-25)** as the M2 baseline, with a P-07 tax override (see below). P-11..P-13 remain proposed. Implemented rules must remain easy to change where playtest evidence warrants it.

| ID | Proposal | Status | Review by | Reference |
| --- | --- | --- | --- | --- |
| P-01 | Resources: per-faction capacity/available; start with 1 primary; refresh at Start; no carry-over; costs are generic + colored pips; Processing once per turn; processed cards face-up and public; dual-faction processed card adds 1 capacity of one chosen faction. | **Accepted** (Rules Review 1, 2026-12-25) | M3 playtest (tuning only) | `GAME_RULES.md` §3 |
| P-02 | Card types: Leader, Unit, Infrastructure, Directive, Operation. No separate instant-like "Order" type in the baseline. | **Accepted** (Rules Review 1, 2026-12-25) | Post-slice (U-11) | §4.2–4.3 |
| P-03 | Deck construction: 40 cards, max 3 copies, primary-only ≥ 20, secondary-only ≤ 12, dual-faction ≤ 8, 1 primary Leader and 1 primary Doctrine outside the deck. | **Accepted** (Rules Review 1, 2026-12-25) | M3/M4 (U-06) | §2 |
| P-04 | Defaults: 30 life, 5-card opening hand, no mulligan in first prototype, first player skips their first draw. | **Accepted** baseline (Rules Review 1, 2026-12-25) | M3 Core Loop Review (U-06) | §1–2 |
| P-05 | Timing: no stack or general priority passes; active player takes Development actions; out-of-turn decisions only in declared windows; trigger batch order is active player then turn order. | **Accepted** (Rules Review 1, 2026-12-25) | M3 playtest | §5 |
| P-06 | Combat: attacking and blocking both commit; summoning sickness prevents attacking and commit abilities but not blocking; unlimited blockers per attacker, each blocker blocks one attacker; attacker orders blockers and assigns lethal-first damage; all combat damage simultaneous; damage clears at End. | **Accepted** (Rules Review 1, 2026-12-25) | M3 Core Loop Review (U-06) | §6 |
| P-07 | Leader redeployment: any destruction or sacrifice sends the Leader to the Leader Zone and adds **+2 generic** tax for the rest of the game (override: original proposal said +1 generic; decision text said "2 colorless", canonicalized to "generic" per §3.3); deployed Leaders are units in combat; destroying one is not an automatic loss. | **Accepted with override** (Rules Review 1, 2026-12-25) | M3 playtest (tuning only) | §7 |
| P-08 | Doctrine: persistent effect always on + one activated ability per turn during own Development; Leader and Doctrine chosen independently from the same primary faction. | **Accepted** (Rules Review 1, 2026-12-25) | Start of M4 (U-03) | §8; U-03 |
| P-09 | Operations (traps): pay cost to set face-down in own Development; trigger automatically when condition is met in defined windows; resolve automatically with no player intervention; go to discard after resolving/trigger attempt; no peeking. | **Accepted** baseline (Rules Review 1, 2026-12-25); **Designer clarification 2026-12-26**: automatic trigger+resolve, no manual intervention (supersedes earlier \"may/optional\" wording). | M2/M3 implementation follow-up | §9 |
| P-10 | Elimination: checked after each resolution checkpoint; empty-deck draw causes elimination; simultaneous total elimination is a draw. | **Accepted** (Rules Review 1, 2026-12-25) | M3 playtest | §1 |
| P-11 | Gen 1 vertical-slice content targets: 150 cards including 10 Leaders; 15 Doctrines (3/faction); 20-card ordered-coalition cycle (one per ordered pairing) plus approximately 10 shared dual-faction cards; about 20 mono cards per faction. | **Proposed** | Start of M4 | `IMPLEMENTATION_PLAN.md` M4 |
| P-12 | Balance guardrails: comparable-pod faction win rates 45-55%; no matchup worse than 35-65%; first-player win rate 48-55%; flag cards dominating eligible decks. Final thresholds calibrated in M5. | **Proposed** | Start of M5 | `TESTING.md` §7 |
| P-13 | Alpha AI default: one heuristic policy with no hidden information, plus RandomLegal baseline. Additional tiers/difficulty UI are after the vertical slice. | **Proposed** | M5 | `IMPLEMENTATION_PLAN.md` M5 |
| P-14 | Processing restriction: only **Unit** cards may be processed from hand into resources; Infrastructure, Directive, Operation, Leader, and other card types cannot be processed. (Designer directive intended to make play more unit/creature-heavy.) | **Accepted** (Designer directive, 2026-12-26) | Playtest/balance review | `GAME_RULES.md` §3.4 |

---

## 5. Unresolved questions

| ID | Question | Why it matters | Recommendation / temporary assumption | Needed by |
| --- | --- | --- | --- | --- |
| U-01 | Confirm public title/brand and license. | Public release/branding/legal. | Repository is public by designer decision (2026-12-24). Title remains provisional; no `LICENSE` file or third-party assets until designer confirms. | Before public release or accepting external contributions |
| U-02 | Rules Review 1: accept/reject/defer P-01 through P-10. | Blocks normative rules and engine implementation. | **Resolved 2026-12-25.** P-01..P-10 accepted as M2 baseline; P-07 overridden to +2 generic Leader redeployment tax (decision text said "2 colorless"; canonicalized to "generic"). `GAME_RULES.md` v0.1 is the accepted baseline. | Closed (M2 entry) |
| U-03 | Are Leader and Doctrine freely combinable, or are some pairings linked/restricted? | Affects pre-match choices, content volume, and balance matrix. | Fully independent within primary faction for Gen 1; test in M4. | Start of M4 |
| U-04 | Approve or adjust content targets in P-11 and the ordered-coalition card approach. | Sets M4 scope and card design workload. | Accept P-11 as written; adjust after first simulation sweep. | Start of M4 |
| U-05 | How complex should Operations be (trigger windows, face-down information)? | Interactivity, UI, hidden-info handling, and timing complexity. | Implement P-09 baseline with a small set of trigger windows; trigger/resolve are automatic per designer clarification 2026-12-26. Test in M3 before scaling. | M2/M3 |
| U-06 | Final opening/life/mulligan/deck limits and whether blockers should commit. | Fun, pacing, first-player advantage. | Use P-03/P-04/P-06 defaults through M3; decide at Core Loop Review with playtest notes. | M3 exit |
| U-07 | Balance targets and what counts as "viable." | Defines when M5 and M7 are done. | Adopt P-12 provisionally, calibrate after baseline data. | Start of M5 |
| U-08 | Surrender/forfeit semantics and disconnect/reconnect timeout policy in multiplayer. | Multiplayer fairness and UX. | Forfeit = concede immediately; disconnect gives a documented grace period (e.g., 3 minutes) then auto-forfeit; reconnect via seat token before that. Final values in M6. | M6 |
| U-09 | How many AI difficulty levels and which are exposed in the vertical slice. | UI scope and testing. | One default heuristic CPU + RandomLegal for tests in the slice; no difficulty picker. | M5/M7 |
| U-10 | Art direction, final names, content boundaries, and how much lore text ships. | Presentation scope and time. | Text-first UI with placeholder art; agent drafts names/lore; designer reviews at content freeze. | M7 |
| U-11 | Will a future Generation need Order/instant-speed cards or a stack? | Rules extensibility. | Defer; Operations cover reactive play in Gen 1. | Post-slice |
| U-12 | Is rarity/collection metadata required for the slice? | Schema and UI scope. | Omit from runtime; optional metadata field may exist but is unused. | M4 |

---

## 6. Change log

| Date | Change |
| --- | --- |
| 2026-12-24 | Initial register created. Name Iron Charter selected. Rules baseline v0.1 proposed. Repository made public; PR approval and required-check governance recorded. M1 RNG, schema draft, test-runner, validator, and CI choices recorded (I-14–I-17). U-01 narrowed to title branding and license. |
| 2026-12-24 | Designer clarified that the repo is solely in `andrewherubin`'s account and directed the agent to push directly on their behalf. Removed the external collaborator/code-owner review gate, retained deletion/force-push protection on `main`, and kept the local and CI `quality-gate` checks. |
| 2026-12-25 | Rules Review 1 approved: accept P-01 through P-10 as written; adopt **+2 generic** as the default Leader redeployment tax (overriding P-07's +1 generic). Terminology: decision text said "2 colorless"; canonical rules vocabulary uses "generic" (see GAME_RULES §3.3). |
| 2026-12-25 | Phase 0 baseline lock: DECISIONS/GAME_RULES reconciled, U-02 closed, rules-to-tests traceability added, status docs updated. M2 skeleton (`65e1c86`) marked provisional/non-authoritative until it passes validated-action, determinism, and rule-test requirements. |
| 2026-12-26 | M3 engine extensions recorded (I-18–I-21): generic static/triggered/activated abilities, APNAP trigger queue with deterministic within-player scan order, effect vocabulary/target-scope expansion with `each` globals, doctrine persistent setup effects, multi-defender blocking order, simultaneous combat damage batching and toughness<=0 destruction. |
| 2026-12-26 | M3 playtest readiness recorded (I-22-I-25): content pipeline/deck validation/match setup, seeded batch simulation CLI, deterministic heuristic/random CPU bots over PlayerView, upgraded rules-free playtest GUI, and provisional 75-card/10-Leader/15-Doctrine Gen-1 alpha content with five legal starter decks. |
| 2026-12-26 | Balance simulation/scenario suite and release gate recorded (I-26-I-27): event telemetry, seeded faction/Leader/Doctrine matrices, scenario probes covering every content item/ability/op/trigger/scope/duration, JSON/Markdown reports, and broad release balance requirements enforced by `balance-gate` on releases and tags per designer directive. |
| 2026-12-26 | Arena-style playtest UI and in-game updater recorded (I-28-I-29): custom-drawn card/battlefield/hand presentation, full-screen match setup, contextual action panel with full legal-action fallback, combat builders, game-over overlay, top-bar version/check/update controls launching `update.cmd`/`update.ps1`. Existing rules-free boundaries and UI helper tests preserved. |
| 2026-12-26 | UI navigation redesign recorded (I-30) from designer feedback: removed persistent Actions sidebar; separated board sections into dedicated boxes; added drag-and-drop zones/targets, click-to-act popups, combat drag staging, compact hand, hover full-card expansion, and top-bar Actions/Log modals. |
| 2026-12-26 | Launch/update/fullscreen/scaling fixes recorded (I-31): fixed in-game updater Windows command paths, direct GUI launcher/fullscreen default with no lingering PowerShell session, and view-height-based scaling for cards/hover zoom/UI text. |
| 2026-12-26 | Designer rule change P-14 accepted: only Unit cards may be processed into resources (engine error `CARD_NOT_PROCESSABLE`, legal-action filtering, UI drag/drop/messages/tests/docs updated). Also recorded UI flow pass (I-32): deployed Leaders move from the Leader section into the Units section; phases auto-advance from the UI when the human has no meaningful action other than end-phase (ignoring concede/pending); Resources section compacted; Quit button added to top bar. |
| 2026-12-26 | UX polish pass (I-33): friendly card/Doctrine detail text, Help modal, Esc support, concede/quit confirmations, side-aware hints/placeholders, resource available/capacity legend and dim zero-resource chips, labeled hand strip, green playable glow, clearer game-over new-match vs replay flow, and setup preview numeric/cost formatting fixes. |
