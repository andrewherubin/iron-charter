# Iron Charter — Implementation Plan

Status: **Milestone 1 foundation complete** (2026-12-24); **Milestone 2 core rules engine complete**; **Gen-1 reset alpha live on Windows (cutover 2026-12-28)**; **balance confirmation and M4/M5 expansion next.** Designer directives **P-14** (only Unit cards can be processed), **P-15** (Graveyard / Processing Zone), and **P-16** (tier-based deckbuilding/cost constraints) are implemented; accepted reset decisions D-01..D-16 supersede legacy rules for live play (`GAME_RULES.md` v0.2, `rules_version: 0.2-reset`).
Owner: Andrew Herubin (designer) + coding agent
Target engine: Godot 4.8 stable, typed GDScript
Repository: `andrewherubin/iron-charter` (public)

### Current snapshot (2026-12-28)

- **Live Gen-1 reset alpha content (cutover 2026-12-28):** **75 cards** (13 mono/faction = 45 Units + 20 non-Units, plus 10 dual-faction hybrid cards, one per unordered pair), **10 Leaders**, **10 Doctrines**, **13 ownerless keywords**, **2 token definitions** (`citizen_token`, `conscript_token`), **4 tiers**, **2 active reset formats** (`standard`, `solo_starter`), and **30 legal 40-card decks** (5 Solo Starters 3U+1I+1X ×8 + 25 Standard presets: 5 mono + 20 ordered coalition). Live rules use 24 life, 6-card opening hand in live reset formats (provisional default; format `opening_hand` flows config → engine), 2-turn second-player initiative, Debt cap 2 with one-shot clear after Start S7 collection, ≥24/40 Units, tier ceilings 24/16/12, coalition floors/pip cap, Debt/Ward/Command/Leverage, Pin, `+1/+1` counters, tokens/flags, Breakthrough/Vigil, and the closed schema-v2 pipeline (YAML source → compiled runtime/dev). The accepted 2026-12-28 Leader/Doctrine baseline (shared faction core decks with sideboard Leader/Doctrine tweaks; passive/triggered default except Master of Works Exert and Broker Vex Spend-2-Leverage; 10 passive Doctrines with Vested Interests replacing Creditors' Docket; 116 compiled abilities after the 2026-12-28 card-pool/structural balance pass, which reworked 32 existing cards in place, restored a 4th non-Leader Military Command sink, wired own-deck look/search/mill into six cards, and updated all 10 preset decks) is live. A unified deterministic balance framework and deck-space utility (`tools/deck_space.py`) remain implemented; **reset alpha balance is not certified** (RESET-46/47/51 follow-ups; initial screen observations in `docs/design-reset/reset-alpha-initial-screen.md`).
- Deterministic headless engine with all zones, resources/processing, combat, triggers/effects, unified continuous static effects + grantable capability flags, victory/elimination, state hash and replay; default GDScript suite (776 tests across 125 test files; plus 1 deep nightly balance test) plus Python content/validator/cost/manifest/compile suites, formatting/lint, import, and smoke gates. Full local gate: `python tools/ci.py`.
- Full-screen Arena UI: two-tier board mats, click/drag play, hover card zoom, Graveyard/Processed/Deck/Hand piles with actual card faces, reset counter badges/initiative, generic decision modal, minimizable decisions, remaining-toughness display, shared event-driven feedback motion, help/log/updater.
- Customer-facing GitHub Pages site and bootstrap Windows installer (`site/`), with card list regenerated from the live 65-card reset alpha and in-game updates.
- Planned next: **RESET-46 cost calibration** (the former three Doctrine activation overrides were removed by the passive-only Doctrine v2 revision), **RESET-47/51 balance confirmation and tuning** across two confirm banks (including final number tuning after the 2026-12-28 card-pool pass), designer balance review; then **M4 coalition/deck-building and launch-size content expansion** (100-120 mono cards + optional dual cycle, all 20 ordered pairings), M5 balance sweeps, M6/M7 multiplayer and release candidate. **Edicts remain deferred (D-11)**.

- **Gen-1 design reset status:** **cutover complete 2026-12-28 (RESET-50).** Live game is the reset alpha: accepted YAML source + compiled schema-v2 runtime/manifest (`schema_version: 2`, `rules_version: 0.2-reset`, active pool 65/10/10/13/2, formats 2, decks 10), live formats/decks/site/docs updated, legacy 56-card content untouched in `archive/gen-01-iteration-1/`, legacy compiler/fixtures/tests moved to archive fixture paths and removed from default live CI (`tools/legacy_v2_compiler.py` fixture-only). **Accepted 2026-12-28 Leader/Doctrine baseline** (`docs/design-reset/faction-identities-and-leaders-doctrines.md`) is live: shared faction core decks with sideboard Leader/Doctrine tweaks, 10 Leaders passive/triggered except Master of Works Exert and Broker Vex Spend-2-Leverage, all 10 Doctrines passive-only (Vested Interests replaced Creditors' Docket), 116 compiled abilities after the 2026-12-28 card-pool pass; Debt v2 cap 2/clear-at-S7 and opening hand 6 are live from merged main and unchanged by this baseline; the card-pool pass restored a 4th non-Leader Military Command sink (Killing Ground) so Command meets D-04 ≥4. `GAME_RULES.md` v0.2 is normative; legacy v0.1 archived. Balance remains uncertified; see `docs/design-reset/ROADMAP.md`, `docs/design-reset/reset-alpha-pool.md`, and `docs/design-reset/reset-alpha-initial-screen.md`.

---

## 1. Mission

Ship a complete, enjoyable, testable vertical slice of **Iron Charter**: a deterministic, multiplayer-capable digital collectible card game in which competing organizations fight for a contested capital, backed by a simulation-driven card design and balancing pipeline.

Success at the end of this plan means:

1. A human can play a complete match against a CPU and against other humans.
2. All five factions and all 20 ordered coalitions are playable and recognizably distinct.
3. The rules engine runs headlessly, is deterministic for a given seed and action sequence, and is covered by automated tests.
4. Balance changes are driven by reproducible simulation reports, not intuition alone.
5. Multiplayer is host-authoritative, hides private information, and works over Tailscale or LAN.
6. Documentation matches the implementation.

---

## 2. Fixed constraints

These come from the design handoff and are not reopened by this plan:

- **Gameplay first.** Faction mechanics are not restricted to match real-world institutional stereotypes.
- **Organization, not creature battling.** Cards represent Leaders, personnel, infrastructure, directives, and operations.
- **Five factions:** Industry, Military, Commerce, Government, Underworld. All must be competitively viable and have multiple viable strategies.
- **Coalitions:** mono-faction or ordered two-faction. Leader and Doctrine are primary-faction only. Primary identity stays dominant.
- **Generations:** card releases are thematic snapshots with separate legality; no canonical chronology and no canonical owner of the capital.
- **Rules engine independence:** no UI, scene-tree, or presentation dependencies in core rules.
- **One rules implementation for humans and AI.** AI uses the same validated action interface and receives no hidden information.
- **Host-authoritative networking.** Clients submit intents, not state changes.
- **Testing from day one**, with CI gates and headless execution.
- **No premature scope:** no campaign, monetization, extra Generations, or server infrastructure in the slice.

Where the handoff leaves rules open, the agent recommends a concrete default in [`DECISIONS.md`](DECISIONS.md) and [`GAME_RULES.md`](GAME_RULES.md). Proposals stay labeled as proposals until the designer accepts them or playtesting resolves them.

---

## 3. Delivery strategy

Seven milestones follow the handoff. The sequencing below is deliberately vertical: prove the whole pipeline on a small slice before multiplying content.

```
Stage 0  Plan + repo
   ↓
M1  Foundation          project, test harness, schemas, CI, headless smoke
   ↓
M2  Core rules engine   deterministic state machine, resources, combat, effects
   ↓
M3  Playable prototype  tiny card set, minimal UI, first CPU, human-vs-CPU match
   ↓
M4  Factions/coalitions five factions, doctrines, 20 ordered pairings, content tooling
   ↓
M5  AI + balancing      bot tiers, simulation runner, reports, balance passes
   ↓
M6  Multiplayer         host-authoritative sessions, hidden-info projection, Tailscale
   ↓
M7  Vertical slice      deckbuilder, match configuration, polish, docs, release candidate
```

### Sequencing rules

- **Rules before engine.** M2 begins with a rules baseline review; code follows the reviewed document.
- **Tiny slice before full card pool.** M3 uses roughly 24–36 cards and two factions' worth of mechanics. Do not author 150 cards against an unproven engine.
- **Engine and content evolve together, but schema changes are versioned.** Content is added through the validator, never patched around.
- **Simulation harness exists before balance work.** A minimal seeded runner belongs to M2; heavier reporting arrives in M5.
- **Networking design starts in M2, implementation starts after M4.** The action/event/replay protocol must be network-friendly from the first line of engine code, but ENet sessions wait until the rules and content are stable.
- **Each milestone ends with a demo, a report, and a docs sync.** A milestone is not complete because it compiles.

### Effort estimates

Estimates are in **agent sessions** (one focused block of agent work, including tests and docs) for one coding agent, assuming timely designer answers at gates. They are planning ranges, not calendar promises.

| Stage | Estimate (sessions) | Cumulative |
| --- | ---: | ---: |
| Stage 0 — Plan + repo | 0.5 | 0.5 |
| M1 — Foundation | 1–2 | 1.5–2.5 |
| M2 — Core rules engine | 4–6 | 5.5–8.5 |
| M3 — Playable prototype | 3–5 | 8.5–13.5 |
| M4 — Factions and coalitions | 4–6 | 12.5–19.5 |
| M5 — AI and balancing | 3–5 | 15.5–24.5 |
| M6 — Multiplayer | 4–6 | 19.5–30.5 |
| M7 — Complete vertical slice | 3–4 | 22.5–34.5 |

M5 is iterative; its estimate covers the tooling plus the first two balance passes. Ongoing balance work continues alongside M6–M7 and after release.

---

## 4. Repository and architecture at a glance

Full details are in [`ARCHITECTURE.md`](ARCHITECTURE.md). The planned root layout:

```text
iron-charter/
├── project.godot              # Godot project (root-level so headless commands are short)
├── src/
│   ├── core/                  # Pure, deterministic rules engine (RefCounted only)
│   ├── content/               # Schema-backed definitions, loader, compiler, effect registry
│   ├── ai/                    # Bot policies using the legal-action interface
│   ├── sim/                   # Headless match runner, batch orchestration, reports
│   ├── net/                   # Host authority, lobby, action transport, state projection
│   └── ui/                    # Godot scenes and presentation-only scripts
├── data/
│   ├── schemas/               # JSON Schemas for content and config
│   ├── generations/gen-01/    # Manifest, factions, leaders, doctrines, tokens, cards/
│   └── decks/                 # Preset and test decks (formats live in data/formats/)
├── tests/
│   ├── unit/ integration/ e2e/ regression/ fixtures/
│   └── run_tests.gd           # Headless runner; non-zero exit on failure
├── tools/                     # Validation, CI orchestration, sim reporting
├── docs/                      # Design brief, generated reports (ignored), references
└── .github/workflows/         # CI gates
```

Core engineering rules:

- `src/core/` never imports `src/ui/`, `src/net/`, or scene nodes.
- State mutation happens only through validated engine commands. Presentation and networking read state and events.
- Randomness comes only from an engine-owned seeded RNG.
- Card data is JSON validated against JSON Schema; effects use a closed, composable vocabulary, not per-card code.
- All content, rule, and balance changes ship with tests and synchronized docs.

---

## 5. Milestones

### Stage 0 - Plan and repository bootstrap (complete)

**Deliverables**

- New public repository `andrewherubin/iron-charter`; old `Metropolis` repository untouched.
- Working title **Iron Charter** and naming rationale.
- Design brief preserved in `docs/design-brief.md`.
- Canonical design summary, proposed rules baseline, architecture, test strategy, decision register, agent and contributor guides.
- This implementation plan.

**Exit gate**

- Designer has reviewed the plan and knows which rules defaults are proposals.
- No game code has been written yet.

---

### M1 — Project foundation

**Goal:** A clean, checked, empty stage.

**Work packages**

| ID | Work | Output |
| --- | --- | --- |
| M1.1 | Godot 4.8 project skeleton, root layout, `.gitignore`, project settings, typed GDScript conventions | `project.godot`, folders |
| M1.2 | Minimal headless test runner (`tests/run_tests.gd`) with filters, clear failures, non-zero exit | Test harness + self-tests |
| M1.3 | Content schema v0 draft (card, leader, doctrine, faction, generation, format) and a validator CLI | `data/schemas/`, `tools/validate_content.py` |
| M1.4 | CI workflow: schema validation, lint/format check (`gdlint`/`gdformat` via gdtoolkit), headless tests, smoke import | `.github/workflows/ci.yml` |
| M1.5 | A trivial headless smoke check exercising engine autoload-free bootstrap and deterministic RNG stub | `tools/ci_smoke.gd` |
| M1.6 | First pass of `TESTING.md`, `CONTRIBUTING.md` commands verified locally; Godot version pinned in CI | docs + CI |

**Acceptance criteria**

- `godot --headless --path . --script res://tests/run_tests.gd` runs without a display and exits non-zero on failure.
- `python tools/validate_content.py` validates all current data and rejects broken fixtures.
- CI is green on `main` and on pull requests.
- A new contributor can go from clone to green tests using only `README.md` / `TESTING.md`.
- No gameplay rules are implemented yet.

**Tests added:** runner self-tests (pass/fail/exit code/filtering, empty-test and engine-error rejection), deterministic RNG reference-vector tests, schema pass/fail fixtures, Python validator tests, and headless smoke check.

**Designer input needed:** none blocking. Repository is public by designer decision; confirm title branding and license (U-01) before any release.

**Status (2026-12-24):** Complete on `main`; verified locally with `python tools/ci.py` and by the `quality-gate` CI check.

---

### M2 — Core rules engine

**Goal:** A complete match can be simulated entirely through code with no UI.

**Entry gate — Rules Review 1:** **Satisfied (2026-12-25).** P-01..P-10 accepted as M2 baseline; P-07 overridden to **+2 generic** Leader redeployment tax (decision text said "2 colorless"; canonicalized to "generic" per GAME_RULES §3.3). U-02 closed. See `DECISIONS.md` and `GAME_RULES.md` v0.1 (Accepted baseline). *(Historical M2 gate; after the 2026-12-28 reset cutover, live rules are `GAME_RULES.md` v0.2 / `rules_version: 0.2-reset` and v0.1 is archived at `docs/design-reset/GAME_RULES_v0.1.md`.)*

**Skeleton disposition:** commit `65e1c86` added provisional M2 skeleton files (`src/core/state/*`, `action/*`, `resources/*`). They are not acceptance-tested M2 implementation. Reuse only after bringing each module under validated action protocol, no caller-side mutation, deterministic serialization/hash/replay, stable error codes, and rule tests per `docs/rules-traceability.md`.

**Work packages**

| ID | Work | Notes |
| --- | --- | --- |
| M2.1 | Finalize rules baseline v0.1 and a rules-to-tests traceability list | Every rule section maps to at least one test |
| M2.2 | State model: players, teams, seats, turn order, zones, cards, card instances, resources, life, statuses | Immutable-ish snapshots; deep clone for simulation/tests |
| M2.3 | Action protocol and validation: `Action{id, actor, type, payload}` → engine validates → events + state transitions | Single entry point used by humans, AI, network |
| M2.4 | Deterministic services: seeded RNG, shuffle, event log, state hash, replay format | Same seed + actions ⇒ identical event log hash |
| M2.5 | Resources and Processing: colored capacities, refresh, spend, process from hand, dual-faction choice | No destruction/death triggers |
| M2.6 | Turn/phase state machine: Start, Draw, Development, Combat, Post-Combat Development, End (six phases per 2026-12-28 directive); first-turn rule; commit/ready | No general priority/stack; explicit decision windows only |
| M2.7 | Card play and effect runtime: deploy unit/leader, infrastructure, directive, set operation, activated abilities, static effects, triggered effects | Closed effect vocabulary; machine-readable target scopes |
| M2.8 | Combat: declare attackers and per-attacker targets, blockers, damage assignment order, simultaneous damage, destruction, leader replacement to Leader Zone, tax | Multiplayer target rules included from the start |
| M2.9 | Doctrine engine: persistent effect + once-per-turn activated ability | Selected pre-match, not a card |
| M2.10 | Operations: set face-down, trigger windows, optional resolution, hidden identity | Owner decisions only; redaction hooks included |
| M2.11 | Victory, defeat, elimination, team loss, draw-from-empty handling, turn skipping | FFA and team modes |
| M2.12 | Legal-action generator and state invariants; seeded random fuzz harness | Every generated action is legal; invariants hold after every step |
| M2.13 | Rules test suites + golden replays | Unit, integration, end-to-end headless matches, regression seeds |

**Acceptance criteria**

- Headless matches complete for 1v1, 2v2, 3v3, and 3–6 player FFA using test-only cards.
- Every state change goes through the action protocol; illegal actions are rejected without mutating state.
- Same initial state + seed + action sequence produces identical event log and state hash.
- State invariants (zone counts, life, resource bounds, uniqueness, no card in two zones, etc.) are checked in tests.
- Legal-action generation is complete enough for random bots to finish matches.
- No file in `src/core/` references UI, input, networking transport, or scene nodes.
- A minimal seeded simulation runner can execute N games and emit a compact result summary.
- `GAME_RULES.md` and `DECISIONS.md` reflect exactly what is implemented.

**Tests added:** resources/processing; each card type; effect targeting; turn sequencing; combat permutations; leader redeployment tax; operations; doctrines; elimination in all modes; hidden-info redaction primitives; determinism/replay; seeded fuzz (at least 1,000 games in the fast suite; more in nightly).

**Key risks:** timing rules creeping into a stack; effect vocabulary becoming a scripting language; combat corner cases in FFA. Mitigations are in §8.

---

### M3 — Playable prototype

**Goal:** A human can play a complete match against a CPU through a deliberately plain interface.

**Work packages**

| ID | Work | Output |
| --- | --- | --- |
| M3.1 | Content compiler/loader from JSON → runtime definitions, with cross-reference validation | First real cards load through schema |
| M3.2 | Minimal Gen 1 "alpha" set: ~24–36 cards covering Industry and Military plus neutral scaffolding, 2 Leaders, 2 Doctrines, a few dual-faction cards | `data/generations/gen-01/` alpha |
| M3.3 | Opening setup: decks, opening hands, first-player rule, preset match config | Setup service + fixtures |
| M3.4 | Baseline CPU: legal-action policy (greedy development + simple combat), no hidden information | `src/ai/` first policy |
| M3.5 | Text-first match UI: hand, battlefield, resources, life, log, legal action selection, combat blocking, results | `src/ui/` match scene |
| M3.6 | Headless and UI-level end-to-end tests (UI tests exercise the scene boundary, not rules logic) | e.g., 20 seeded CPU-vs-CPU + 5 scripted human-input flows |
| M3.7 | First internal playtest: pace, clarity, interesting decisions, obvious degeneracy | Playtest notes + prioritized fixes |

**Acceptance criteria**

- A human can select a preset deck and play a full match to victory or defeat against a CPU.
- All core interactions are available: processing, deploying, playing directives/infrastructure, setting operations, attacking, blocking, targeting, activating doctrines/abilities.
- CPU actions are validated by the same engine API as human actions.
- UI contains no rules decisions; deleting `src/ui/` leaves all engine tests passing.
- A scripted test player can finish 1,000 seeded CPU-vs-CPU matches without crashes or invariant failures.

**Exit gate — Core Loop Review:** designer plays several matches and answers: Is the resource/processing choice interesting? Is combat legible? Is there a reason to attack? Does the game end in a reasonable number of turns? Findings feed M4 before content scaling.

---

### M4 — Factions and coalitions

**Goal:** The real game's strategic space exists: five factions, multiple Doctrines, ordered coalitions, and a complete first-Generation card pool for the vertical slice.

**Work packages**

| ID | Work | Output |
| --- | --- | --- |
| M4.1 | Faction mechanical identities translated into 2–3 signature mechanics each, expressed through the existing effect vocabulary | Faction design one-pagers |
| M4.2 | 3 Doctrines per faction (persistent effect + activated ability), each with a distinct strategic posture | 15 Doctrines |
| M4.3 | 2 Leaders per faction, primary-only, with distinct build-around incentives | 10 Leaders |
| M4.4 | Gen 1 card pool, target **150 cards including Leaders**; roughly 20 mono-faction cards per faction, 10 dual-faction "integration" cards, and a 20-card cycle of ordered coalition cards (one per ordered pairing) | Full alpha set |
| M4.5 | Ordered coalition identity: every ordered pairing gets at least one signature incentive; test A+B versus B+A | Pairing matrix and decks |
| M4.6 | Deck validation: 40 cards, copy limits, primary/secondary/dual limits, Leader/Doctrine eligibility, mono and coalition rules | Validator + tests |
| M4.7 | Pre-match flow: faction → primary/secondary → Leader → Doctrine → deck; preset coalition decks for all 20 orderings | Setup service + minimal UI |
| M4.8 | Content linting: schema, localized names, text-to-effect consistency checks, missing art placeholders (no final art required) | Tooling |
| M4.9 | Baseline simulation sweep across all ordered pairings and mono factions using the M3 CPU | First meta report |

> **Content proposal for review:** ordered-pair "coalition cards" carry an explicit primary/secondary pair (e.g., Industry-primary/Military-secondary differs from Military-primary/Industry-secondary). They are not required in a deck but give each ordered pairing a unique payoff. Final counts and card-by-card design are delegated to the agent within these boundaries.

**Acceptance criteria**

- Each faction has a recognizable loop, real weaknesses, and at least two viable strategic postures across its three Doctrines.
- Every ordered coalition is legal, has access to meaningful cards from both halves, and plays differently when the order is reversed.
- No faction needs a specific partner to function; mono-faction decks are playable.
- Dual-faction cards are optional, not mandatory.
- All 150 cards validate and are exercised by at least one automated test or simulation; no placeholder effects.
- Design docs describe each faction's identity, strengths, weaknesses, and intended strategies.

**Designer input needed:** faction/Docotine concept review at start of M4; content sign-off at the end. Agent drafts all card names, costs, stats, and effects.

---

### M5 — AI and balancing

**Goal:** Balance becomes an empirical, reproducible process.

**Work packages**

| ID | Work | Output |
| --- | --- | --- |
| M5.1 | Bot policy interface and tiering: `RandomLegal` (sanity baseline), `Heuristic` (curve, processing choices, combat trades, lethal), `Heuristic+` (one-ply lookahead / matchup-aware heuristics) | `src/ai/` |
| M5.2 | Bot self-play fairness: same policy pool for all factions; no hidden info; deterministic per seed | Leak tests + policy docs |
| M5.3 | Batch simulation CLI: config file → seeded match schedules → JSONL results; parallel workers; resume; budget caps | `src/sim/` + `tools/` |
| M5.4 | Report generator: faction/coalition win rates with confidence intervals, matchup matrix, first-player advantage, game length, card inclusion and win contribution, resource curves, processing rates, unusual-state counters | HTML/Markdown/CSV reports |
| M5.5 | Deck sampling: preset/preconstructed decks for every ordering plus generated decks within legality limits | Reproducible schedules |
| M5.6 | Balance loop: identify outliers, change cards/doctrines, re-run same seeds, compare against baseline; preserve regressions | Changelog + reports |
| M5.7 | Guardrails (proposed, calibrated during M5): faction win rates 45–55% in comparable pods; no matchup worse than 35–65%; first-player advantage 48–55%; no single card dominating its eligible decks | Documented targets |

**Acceptance criteria**

- `python tools/sim.py --config <file>` produces reproducible results from seed; reruns hash-match.
- A standard batch (e.g., 2,000–5,000 games) completes unattended and outputs a report.
- Every card appears in at least one report; outliers have an owner, a hypothesis, and an action.
- At least two balance passes are completed with before/after evidence.
- AI strength is validated in a round-robin: stronger bots beat weaker bots consistently, and no bot sees hidden data.
- Known degenerate strategies or unwinnable states found in sims have regression tests.

**Designer input needed:** approve provisional balance targets and any change that alters established faction identity rather than numbers.

---

### M6 — Multiplayer

**Goal:** Real people can play complete matches hosted by one participant, including over Tailscale.

**Entry gate:** core action protocol, content schema, and match setup are stable enough to freeze a protocol version.

**Work packages**

| ID | Work | Output |
| --- | --- | --- |
| M6.1 | Session/lobby model: host, seats, teams, faction/leader/doctrine/deck selection, CPU fill, ready state | `src/net/` + minimal lobby UI |
| M6.2 | Host-authoritative action flow: action IDs, validation, ordering, rejection/error responses, idempotency, timeouts | Protocol spec |
| M6.3 | Per-client state projection: redact hands, deck order, unrevealed Operations; public events only for shared zones | Redaction layer + leak tests |
| M6.4 | ENet transport with configurable bind address/port (default documented), LAN/direct-IP/Tailscale setup | Transport adapter |
| M6.5 | Reconnection and disconnect handling: seat ownership, resume token, state resync, grace period, explicit policy for disconnect timeouts | Recovery flow |
| M6.6 | Tailscale runbook: install, IP discovery, host command, client command, firewall/port troubleshooting | `docs/MULTIPLAYER.md` |
| M6.7 | Multi-process automated tests: 2–3 headless peers over localhost; invalid actions, simultaneous requests, hidden-info probes, reconnection, 2v2/3v3/FFA, mixed CPU | Test suite |
| M6.8 | Manual checklist: at least one complete remote match over Tailscale with a second human; capture logs and timings | Sign-off report |

**Acceptance criteria**

- Two or more humans complete a full match over Tailscale with the host validating every action.
- No client ever receives hidden card identities it should not know; verified by payload-level tests, not UI inspection.
- Clients cannot advance state by sending malformed, stale, out-of-turn, or duplicate actions.
- Disconnect/reconnect works within the documented grace period, or the seat can be explicitly conceded/closed.
- Mixed human/CPU matches and all team configurations work.
- Multiplayer rules logic exists only in the host engine; networking contains no duplicate rules code.

**Designer input needed:** decide surrender/forfeit semantics and disconnect-timeout policy (recommended defaults in `DECISIONS.md`).

---

### M7 — Complete vertical slice

**Goal:** A coherent, presentable first-Generation game that a new player can install and play.

**Work packages**

| ID | Work | Output |
| --- | --- | --- |
| M7.1 | Functional deckbuilder: browse pool, filter by faction/type/cost, add/remove, legality live feedback, save/load local decks; use preset decks for M4–M6 | Deckbuilder UI |
| M7.2 | Full pre-match configuration: mode (1v1, 2v2, 3v3, FFA), seats, humans/CPU, team assignment, decks, Leader/Doctrine | Setup flow |
| M7.3 | Match UX refinement: readable board states up to six players, targeting clarity, combat previews, action log, phase/status indicators, results screen | UI polish without engine changes |
| M7.4 | Content completeness: names, rules text, placeholder art or clean text cards, generated card data docs; no unfinished card effects | Gen 1 content freeze |
| M7.5 | Export build and smoke run on Windows; document build/run steps | Export config + instructions |
| M7.6 | Full regression, e2e, simulation, and multiplayer checklists; performance sanity (turn latency, memory, load time) | Release report |
| M7.7 | Documentation sync and retrospective; update roadmap for post-slice work | Updated docs |

**Acceptance criteria**

- All M1–M6 acceptance criteria still pass.
- A new player can: launch the game, choose mode, select Leader/Doctrine, build or pick a legal deck, play a match with CPU and/or humans, and see a result — without developer tools.
- Documentation is accurate and CI is green.
- Known issues are triaged; no open P0/P1 defects.
- A tagged release candidate and a written post-slice roadmap exist.

---

## 6. Cross-cutting workstreams

### 6.1 Content pipeline

1. Author JSON under `data/generations/gen-01/`.
2. Validate against schema and cross-references (faction, leader, doctrine, effect IDs, target scopes).
3. Load into typed definitions; unknown keys, unknown effects, or ambiguous text fail validation.
4. Tests cover each effect at the rules layer; simulation sweeps confirm usage and outcomes.
5. Changes are versioned with a changelog entry when they affect balance.

### 6.2 Documentation

`GAME_RULES.md` is the normative description of implemented behavior. `DECISIONS.md` is the audit trail. Every milestone updates both. A rule cannot exist only in code or only in a card's flavor text.

### 6.3 Quality gates

| Gate | When | Requirements |
| --- | --- | --- |
| G0 — Commit/PR | every change | Schema validation, format/lint, unit + integration tests, headless smoke |
| G1 — Merge to main | every PR | G0 + determinism replay + invariant fuzz (fast budget) |
| G2 — Milestone | end of milestone | Full test suite, seeded simulation smoke, docs sync, milestone acceptance checklist |
| G3 — Release candidate | M7 | All suites + multiplayer matrix + full simulation report + manual playtest sign-off |

Details and commands are in [`TESTING.md`](TESTING.md).

---

## 7. Immediate backlog (next 12 work items)

1. ~~**Rules Review 1**~~: completed 2026-12-25 (P-01..P-10 accepted; P-07 tax override +2 generic; U-02 closed). *(M2 entry satisfied)*
2. **M2.1 — Baseline lock:** `GAME_RULES.md` v0.1 accepted + `docs/rules-traceability.md` created (Phase 0 complete).
3. **M2.2-M2.3 — State/action backbone:** deterministic `GameState` (zones/cards/resources/turn), validated action protocol, stable error codes, event log, canonical serialization/hash, replay, PlayerView redaction primitive.
4. **M2.4-M2.5 — RNG/resources/processing:** engine RNG integration, replay format, resource refresh/spend/costs, Processing (once/turn, dual-faction choice, public face-up).
5. **M2.6-M2.8 — Turn/effects/combat:** Start/Draw/Dev/Combat/End machine, closed effect/target registry, combat (declare/block/damage/checkpoint).
6. **M2.9-M2.13 — Rules completion:** Doctrines, Operations, Leaders (+2 generic redeploy tax), victory/elimination, legal-action generator, fuzz, golden replays.

*(Optional: create a GitHub project board with M1/M2 work packages.)*

---

## 8. Risks and mitigations

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| Timing/priority rules creep toward a full stack system | Medium | High | No instant-speed baseline; only explicit decision windows; Operations carry triggers; revisit only with playtest evidence |
| Effect vocabulary grows into a scripting language | Medium | High | Closed list of parameterized effects; complex cards require design review; escape hatch is a named, tested handler, not arbitrary code |
| Balance sims measure bot quality, not card power | High | Medium | Multiple bot tiers, mirrored pods, confidence intervals, card-level analysis in context, manual review of outlier decks |
| Content volume outpaces engine stability | Medium | Medium | Alpha set only in M3; schema freeze gate before M4; 150-card target |
| Core engine becomes coupled to Godot scenes/UI | Medium | High | `RefCounted`-only core, architecture test forbidding UI/net imports, all tests instantiate engine without scene tree |
| Hidden information leaks over the network | Medium | High | Server-side projection layer, never send full state; payload-level leak tests; Operations identity redacted separately |
| Six-player board UI becomes unreadable | High | Medium | Text-first prototype, playable CPU/headless before UI; compact layouts; filter/zoom affordances later; no positioning systems |
| Tailscale/manual network testing is flaky or delayed | Medium | Medium | Localhost multi-process test suite is primary; Tailscale is a manual/optional integration checklist; transport configurable |
| AI accidentally receives hidden info | Low | High | Bot receives a `PlayerView` produced by the same redaction layer used for clients; leak tests; code review |
| Windows dev vs Linux CI drift | Medium | Low | Python orchestrator, LF normalization, pinned Godot, path-agnostic scripts, Windows smoke run at milestones |
| Scope expands into campaign/extra Generations | Medium | Medium | Explicit non-goals; post-slice backlog; M7 content freeze |
| Designer bottleneck at gates | Medium | Medium | Proposals have recommended defaults; gates are time-boxed; implementation continues on non-blocked items |

---

## 9. What is deliberately not planned yet

- Exact card-by-card designs beyond the M4 content boundaries (agent drafts during M4).
- Final art, sound, animation, localization, and branding.
- Public distribution, store pages, licensing, and monetization.
- Roguelike campaign and narrative systems.
- Extra Generations and rotating formats.
- Ranked matchmaking and dedicated server infrastructure.
- Mobile/controller support.

These are intentionally deferred until the vertical slice proves the core game.

---

## 10. Milestone report template

At the close of every milestone, the agent reports:

- **Implemented:** what exists now.
- **Decisions made:** new entries in `DECISIONS.md`, classified.
- **Assumptions used:** temporary defaults and their expiry.
- **Tests added:** names/counts and what they protect.
- **Test results:** pass/fail with exact commands.
- **Incomplete / deferred:** remaining work with reason.
- **Designer input required:** decisions that block the next milestone.
- **Demo:** exact command or steps to see the milestone result.
