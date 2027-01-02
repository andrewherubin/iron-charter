# Iron Charter — Agent Instructions

**Iron Charter** is a dark-industrial strategy card game about competing organizations contesting a capital.

## Purpose & stage
M1 complete; M2 core rules engine in progress (reset alpha live 2026-12-28, 65-card pool, `rules_version: 0.2-reset`). Next: M4 factions/coalitions, M5 AI/balance, M6/M7 multiplayer/release. See `IMPLEMENTATION_PLAN.md`.

## Stack
- Engine: Godot 4.8 stable, typed GDScript (headless-first).
- Tooling: Python 3.13, gdformat/gdlint (gdtoolkit 4.8.0), jsonschema, PyYAML.
- Content: YAML source → schema-v2 JSON via `tools/content_compile.py`.

## Key paths
- `src/core/` — headless rules engine (no UI/scene deps)
- `src/ui/` — Godot Arena UI
- `data/generations/gen-01/` — live content (YAML source + compiled runtime)
- `data/schemas/` — JSON Schema draft 2020-12
- `tests/` — headless suites (unit/integration/regression/e2e/deep)
- `tools/` — validators, CI runner, sim/balance scripts
- `docs/` — design, rules, decisions, testing

## Commands
- Full gate: `python tools/ci.py`
- Fast: `python tools/ci.py --fast`
- Python tests: `python -m unittest discover -s tools/tests -v`
- Godot tests: `godot --headless --path . --import` then `godot --headless --path . --script res://tests/run_tests.gd`
- Smoke: `godot --headless --path . --import` then `godot --headless --path . --script res://tools/ci_smoke.gd`

## Rules (non-negotiable)
- Never push to `main`; branch → PR → merge when `quality-gate` green.
- `src/core/` must stay headless, deterministic, no scene/autoload deps.
- All state changes via validated action protocol.
- AI sees only `PlayerView`/legal actions, never full state.
- All randomness uses engine PRNG seeded from match seed.
- Content validated by schemas; effects use closed vocabulary.
- Host authoritative in multiplayer; clients submit intents only.
- Update `GAME_RULES.md`, `DECISIONS.md`, schemas, tests on behavior change.
- Never weaken assertions or lower quality gates.
- No application code changes without tests.

## Design authority
- Designer owns vision, core mechanics, faction identities, major gameplay decisions.
- Agent owns implementation, card design/numbers, AI, simulations, balance, tests.
- Never present Proposed/Unresolved as Established (see `DECISIONS.md`).
- When unresolved: identify, explain, recommend, document assumption, keep configurable.

## On-demand skills
- `test-patterns` — test commands, layout, adding tests.
- `content-pipeline` — content authoring, compilation, validation.
- `balance-sim` — simulation and balance reporting.
- `git-coordination` — branch/PR/merge workflow.

## Useful references
- `README.md`, `IMPLEMENTATION_PLAN.md`, `GAME_RULES.md` (v0.2 normative), `DECISIONS.md`, `ARCHITECTURE.md`, `TESTING.md`, `CONTRIBUTING.md`
