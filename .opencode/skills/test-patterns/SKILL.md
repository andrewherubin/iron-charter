---
name: test-patterns
description: How to run and extend tests in Iron Charter.
---

# Test Patterns

Use when verifying changes or adding tests.

## Commands
- Full gate: `python tools/ci.py` (all content checks, Python tests, format/lint, Godot import + suite, smoke).
- Fast (changed files): `python tools/ci.py --fast`
- Focused by impact: `python tools/ci.py --since origin/main`
- Python tests: `python -m unittest discover -s tools/tests -v`
- Godot tests: `godot --headless --path . --script res://tests/run_tests.gd`
- Filtered Godot: `godot --headless --path . --script res://tests/run_tests.gd -- --filter <text>`
- Single file: `godot --headless --path . --script res://tests/run_tests.gd -- --file res://tests/unit/.../<name>_test.gd`
- Smoke: `godot --headless --path . --script res://tools/ci_smoke.gd`
- Deep suite: `python tools/ci.py --step import deep --jobs 1`

## Layout
- `tests/unit/` — one engine/content system at a time.
- `tests/integration/` — systems working together.
- `tests/regression/` — previously discovered bugs/exploits (never deleted).
- `tests/e2e/` — complete matches/processes.
- `tests/deep/` — opt-in nightly balance simulation (not default).
- `tests/unit/architecture/` — boundary enforcement.
- `tools/tests/` — Python validator/contract/compiler tests.

## Adding/extending tests
- Test files: `*_test.gd` under the relevant `tests/` subfolder.
- Test methods start with `test_` and run on a fresh instance extending `res://tests/framework/test_case.gd`.
- A test must make at least one assertion; zero-assertion tests fail.
- No rules test depends on scene nodes, input events, rendering, or real time.
- Regression tests never deleted; name tests after behavior, not implementation details.
- Run the narrowest relevant test first, then broaden to the full gate.

## Runner contract
- Exit code 0 only when every selected test passes; 1 for failures/no matches/errors; 2 for invalid args.
- `--filter <text>` matches case-insensitive substring of full test name (`res://...gd::test_method`).
- `--shard i/n` deterministically restricts sorted file list.
- `--deep` selects `tests/deep/` only when no `--dir`/`--file` given.
- No skip feature: every selected test runs.

## Key references
- `TESTING.md` — full test strategy, tiers, simulation methodology.
- `CONTRIBUTING.md` — definition of done, conventions.
