---
name: balance-sim
description: How to run simulations and balance reporting in Iron Charter.
---

# Balance & Simulation

Use when running seeded matches, generating balance reports, or evaluating release health.

## Commands
- Seeded CPU-vs-CPU: `python tools/sim.py --games 20 --seed 1 --p1 industry --p2 military --bot heuristic --max_actions 1600`
- Balance report: `python tools/balance_report.py --profile quick --seed 1 --out-dir reports/balance`
- Release gate: `python tools/balance_gate.py --profile release --out-dir reports/balance-release`
- Headless match: `godot --headless --path . --script res://tools/run_match.gd -- --seed 1 --p1 industry --p2 military --max_actions 5000`
- Scenario probe: `godot --headless --path . --script res://tools/scenario_probe.gd -- --out reports/scenario-probe.json`
- Deck-space: `python tools/deck_space.py counts --format standard,solo_starter`

## Reports
- Written under `reports/` (not committed).
- Balance report covers 1v1, 2v2, 3v3, and 3-6 player FFA.
- Release gate enforces `data/sim/release-requirements.json` bands.
- Provenance metadata (schema_version, content/engine/bot/harness hashes) included.

## Key references
- `TESTING.md` §7 — simulation and balance methodology.
- `docs/BALANCE_FRAMEWORK.md` — proposed balance framework (Proposed, not all implemented).
- `data/sim/release-requirements.json` — release health bands.
