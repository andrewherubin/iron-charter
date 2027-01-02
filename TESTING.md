# Iron Charter — Testing and Simulation

Status: **Verified for the live Gen-1 reset alpha (cutover 2026-12-28).** Commands in section 3.1 are implemented and run locally and in CI; legacy archive suites are opt-in. **Test-loop speed Phase 0** adds tiered local commands (`--fast`, `--since`, `--step`), `--jobs` parallelism and timings to `tools/ci.py`, `--file`/`--shard`/`--timings`/`--deep` to the Godot runner, parallel split CI jobs with the required `quality-gate` aggregate check, and a scheduled/manual deep workflow that keeps full 7-format balance simulation coverage out of the default PR gate.

---

## 1. Principles

- Tests are part of every feature, not a later phase.
- Core rules tests run headlessly, without rendering, input, animations, or frame timing.
- Tests construct known states directly through engine APIs/fixtures.
- Every rules bug and exploit gets a regression test.
- CI gates are defined in code and documented here; a change is not done because the game launches.
- Determinism is tested, not assumed: same seed + same actions must reproduce event logs and hashes.
- Simulations use the same engine and legal-action interface as human play.

---

## 2. Test layers

| Layer | Location | Scope | Examples |
| --- | --- | --- | --- |
| Unit | `tests/unit/` | One engine/content system at a time | Resource spend/refresh, processing, cost payment, zone moves, stat calculation, PRNG vectors, target legality, deck validation |
| Integration | `tests/integration/` | Systems working together | Full turn sequence, processing → deployment, combat → destruction → triggers, Leader tax, Doctrine effects, Operations, elimination/team loss |
| End-to-end | `tests/e2e/` | Complete matches/processes | Seeded 1v1/2v2/3v3/FFA matches, human-input script flows through UI boundary, multi-peer networking sessions |
| Regression | `tests/regression/` | Previously discovered bugs/exploits | Named tests referencing issue id, minimal setup, expected result; never deleted |
| Architecture | `tests/unit/architecture/` | Boundary enforcement | Core does not import UI/net; content schema checks; no global RNG in core |
| Simulation smoke | `tools/` + sim runner | Batch behavior/performance | 100–500 seeded matches in PR/nightly, invariants and crash-free completion |
| Balance analysis | `tools/sim.py`, reports | Statistical quality | Win rates, matchup matrix, card usage/contribution, game length |

Test file naming: `*_test.gd` under the relevant `tests/` subfolder; test names describe behavior (`processing_dual_faction_card_requires_explicit_choice`), not implementation details.

---

## 3. Commands

### 3.0 Test-loop tiers (Phase 0)

Use the smallest tier that gives confidence, and run the full Tier 2 gate once per coherent branch/PR before pushing (plus CI). The required GitHub check remains **`quality-gate`** and still runs the full default coverage on every PR and `main` push; the selector is advisory for local work only.

| Tier | When | Command(s) | Target (local) |
| --- | --- | --- | --- |
| **0 — fast** | While editing / before each commit | `python tools/ci.py --fast` (working tree changes) · `python tools/ci.py --fast --staged` · `python tools/ci.py --fast --files src/foo.gd,tools/bar.py` · `godot --headless --path . --script res://tests/run_tests.gd -- --file res://tests/unit/ai/heuristic_bot_test.gd` | < 30 s |
| **1 — focused** | Before push / after rebase / small changes | `python tools/ci.py --since origin/main` · `python tools/ci.py --files a.gd,data/generations/gen-01/source/cards/...` · `python tools/ci.py --step content python --jobs 4` | 1–2 min |
| **2 — full gate** | Once per coherent PR before opening/merging (CI runs it every PR/main push) | `python tools/ci.py` (full default gate, parallel by default; `--jobs 1` for sequential streaming) | ~2–4 min on a quiet host; CI target ~2–3 min |
| **3 — deep / nightly / release** | Scheduled nightly, manual deep run, release tags | `python tools/ci.py --step import deep --jobs 1` · `godot --headless --path . --script res://tests/run_tests.gd -- --deep` · `python tools/balance_gate.py --profile release --out-dir reports/balance-release` | Minutes to tens of minutes; never part of PR gate |

Tier 0 `--fast` checks:
- changed `.gd` files with `gdformat --check` and `gdlint` (changed files only);
- changed content/schema/tool paths via the impact mapper: content compile/format/lint/manifest/cost/site checks or visual token/asset checks, targeted Python test module(s), and `py_compile` for changed tools;
- optionally one Godot test file via `--file <res://path-or-substring>` (repeatable) and/or `--godot-filter <text>`; reuses an existing `.godot` import if present, otherwise imports first;
- skips full Python/Godot suites and full-tree format/lint unless the changed path is unknown/global (which forces the full gate). Docs-only changes select no checks.

Tier 1 `--since REF`/`--files` uses the deterministic impact mapper in `tools/test_select.py`: source/data/tool/test paths map to content checks, Python test modules, changed-file format/lint, and Godot test files/directories; unknown, config, framework, workflow, and `tools/ci.py`/`tools/test_select.py` paths force the full Tier 2 gate. The mapper is advisory; CI always runs the full gate.

`tools/ci.py` options:
- `--step <names>` / repeated `--step` (or comma-separated) selects logical steps: `validate`, `compile`, `content_format`, `content_lint`, `mechanic_lab`, `manifest`, `cost`, `site`, `visual_tokens`, `asset_build`, `asset_lint`, `import`, `py_compile`, `python`, `format`, `lint`, `godot`, `smoke`, `deep`; aliases `content` (all content + mechanic-lab + visual/asset checks), `lint-format`, `all`; `--list-steps` prints the registry. Godot test/smoke/deep steps automatically add the `import` dependency (unless `--fast` reuses an existing `.godot` directory).
- `--jobs N` runs independent steps/subprocesses in parallel (default `min(12, max(2, CPU-2))`; use `--jobs 1` for sequential streaming, or lower `--jobs` when sharing the host). Format/lint file lists are chunked deterministically; the Python suite runs per module; Godot processes are serialized through an exclusive `.godot` resource and always run after `--import`. Results print in deterministic plan order; failures skip dependents and exit 1.
- `--timings` prints a per-step timing summary; `--timings-json PATH` writes machine-readable timings (not committed).
- `--shard i/n` (1-based) selects a deterministic shard of sorted files/modules for `python`, `format`, `lint`, and passes `--shard i/n` to the Godot runner for `godot`/`deep`.
- `--godot-filter <text>` passes `--filter` to the Godot runner; `--file`/`--godot-file <path-or-substring>` (repeatable) passes `--file` to select files without loading the rest.
- Default no-argument invocation is still the full default gate (all content checks, Python suite, format/lint, headless Godot import + default suite, smoke check). Content format check (`content_format`) is included in the content group. `deep` is opt-in only.

Coverage preservation: the full 7-format `BalanceSuite.run_all` test now lives in `tests/deep/sim/balance_suite_full_test.gd` and is not discovered by the default runner directories; the default unit suite keeps the 1v1 faction-matrix determinism test, all format/pod planning checks, and a slimmer `BalanceSuite.run_all` contract on the `2v2` + `ffa3` subset. The full test is run by `.github/workflows/deep.yml` (nightly schedule + `workflow_dispatch`) together with the release balance gate; `.github/workflows/balance-gate.yml` remains the release-tag gate. Locally run `--deep` (only `tests/deep` when no `--dir`/`--file` is given; adds `tests/deep` when combined with explicit dirs/files) or `python tools/ci.py --step import deep --jobs 1`.

Current counts after merging Phase 0 (visual + mechanic-lab + test-loop speed), Doctrine framework v2, capability/decision expansion, the simultaneous attack/block + Post-Combat Development directive, the boot-flow smoke fix, the continuous-effect/grant_capability layer, Visual Phase 1, opponent-chooser routing, Debt v2 + opening hand 6, the 2026-12-28 Leader/Doctrine baseline, the own-deck card-flow primitives + `hidden_zone_search`, and the 2026-12-28 card-pool/structural balance pass: default Godot suite **125 files / 776 tests** (card-pool pass adds `tests/unit/core/alpha_card_pass_test.gd` 11 tests plus `tests/unit/sim/alpha_smoke_test.gd` FFA-loss/first-player/format-override coverage; Leader/Doctrine baseline adds `tests/unit/core/leader_doctrine_baseline_test.gd` 10 focused tests; Debt v2/opening hand adds `tests/unit/core/opening_hand_config_test.gd` and updates curated suites; own-deck card-flow adds `tests/unit/core/deck_selection_primitives_test.gd` 10 tests and `tests/unit/ui/deck_selection_ui_test.gd` 3 tests; prior contributions recorded in merged PRs); deep suite **1 file / 1 test** (`tests/deep/sim/balance_suite_full_test.gd::test_balance_suite_run_all_covers_factions_leaders_and_doctrines`); Python suite **34 modules / 386 tests** (adds `tools/tests/test_deck_selection_primitives.py` 9 registry/schema/compiler/lint/cost tests; Debt v2/opening-hand and Leader/Doctrine validation coverage; vocabulary-drift suite covers registry 0.15.0 own-deck ops + `hidden_zone_search` and `grant_capability`).

### 3.1 Available now (verified in M1)

Run from the repository root with the virtual environment active. Set `GODOT_BIN` when Godot 4.8 is not on `PATH` (see `CONTRIBUTING.md`).

```bash
# Content validation (current data)
python tools/validate_content.py

# Includes expected-failure schema fixtures
python tools/validate_content.py --fixtures

# YAML source compiler (RESET-19): compile / stale-output + text-drift check /
# single-card compile / canonical formatting. Also in tools/ci.py.
python tools/content_compile.py compile
python tools/content_compile.py --check
python tools/content_compile.py compile --card gov_u_tax_assessor
python tools/content_compile.py format
python tools/content_compile.py format --check

# Shared content lint rules (RESET-19; extended by RESET-20). Also in tools/ci.py.
python tools/content_lint.py
python tools/content_lint.py --card gov_u_tax_assessor

# YAML source scaffolder (stable semantic IDs, draft status, design metadata)
python tools/card_new.py --faction government --type unit --name "Tax Assessor"

# Mechanic lab lane (WP0.1/WP0.2; isolated under data/lab/, never touches gen-01).
# Fast gate (also in tools/ci.py): lab compile --check + lab lint profile.
python tools/mechanic_lab.py check
python tools/mechanic_lab.py compile --check
python tools/mechanic_lab.py lint
# Deterministic lab probes / bounded seeded simulations / scorecard summary (opt-in, dev-only)
python tools/mechanic_lab.py probe --out reports/lab/probe.json
python tools/mechanic_lab.py sim --games 12 --seed 20261228 --verify-determinism --out reports/lab/sim.json
python tools/mechanic_lab.py report --in reports/lab/sim.json
python tools/mechanic_lab.py sim --games 12 --seed 20261228 \
  --bot-options optional_pay=always,attack_policy=always_attack,block_policy=always_block \
  --out reports/lab/sim_ablate.json
# Lab tests
python -m unittest tools.tests.test_mechanic_lab -v
godot --headless --path . --script res://tests/run_tests.gd -- --filter mechanic_lab
# Direct lab compiler/lint equivalents (optional)
python tools/content_compile.py --generation lab-01 compile
python tools/content_lint.py --generation lab-01 --lab


# Deterministic card/keyword cost-model check (also in tools/ci.py)
python tools/card_cost.py --check
python tools/card_cost.py --explain ind_card_01
python tools/card_cost.py --suggest 2.5

# Regenerate/check the static GitHub Pages card list from content data
python tools/build_site_cards.py
python tools/build_site_cards.py --check

# Regenerate/check the deterministic generation manifest contract artifact
python tools/build_manifest.py
python tools/build_manifest.py --check

# Visual foundations (Phase 0; see docs/visual-spikes/VISUAL_PIPELINE.md). All three
# --check/lint commands are also in tools/ci.py before Godot import.
python tools/build_visual_tokens.py
python tools/build_visual_tokens.py --check
python tools/asset_build.py
python tools/asset_build.py --check
python tools/asset_lint.py --check --stats
python tools/fetch_fonts.py --check
python tools/asset_new.py --kind card_art --id gov_u_tax_assessor --status planned --dry-run
python -m unittest tools.tests.test_visual_tokens tools.tests.test_visual_fonts tools.tests.test_asset_new tools.tests.test_asset_build tools.tests.test_asset_lint -v

# Visual checks are fast standalone steps (no Godot/rendering/network/Pillow):
#   visual_tokens -> build_visual_tokens.py --check       (~0.25-0.45 s)
#   asset_build   -> asset_build.py --check               (~0.7-0.9 s)
#   asset_lint    -> asset_lint.py --check --stats        (~0.9-1.2 s)
# Total ~2.0-2.5 s with no image assets (target <= 5 s); stats report
# "0 image file(s) header-checked" when no raster derivatives exist.
# Impact mapping for tiered/incremental runs (tools/test_select.py + ci.py --fast/--since/--step):
#   palette/typography JSON, generated tokens, build_visual_tokens.py -> visual_tokens + test_visual_tokens
#   data/visual/**, data/schemas/visual/**, tools/asset_*.py, visual_common.py -> asset_build + asset_lint + test_asset_*
#   assets/**, site/assets/**, fonts, fetch_fonts.py -> asset_build + asset_lint + test_visual_fonts
#   docs-only changes -> no visual runtime command; unknown/ci/config paths -> full Tier 2 gate
# Default visual Python tests use tiny synthetic temp fixtures and synthetic 30-byte headers;
# they copy no repo assets/fonts, decode no pixels, do no network, no wall-clock assertions,
# and do not scan the full repository. Font bundle tests use stat/hash only and skip safely
# if fonts are absent (fetch_fonts.py --check is offline; fetch_fonts.py download is manual).
# Opt-in / deep / nightly / manual (never default CI): Pillow/libwebp derivative rendering,
# real-image decode/quality checks, contact sheets with thumbnails, readability/blur tests,
# UI screenshots/visual regression, font metrics screenshots, standee rendering/perf smoke.

# Legacy v1->v2 compiler (fixture-only after reset cutover; NOT a live CI gate)
python tools/legacy_v2_compiler.py --root tests/fixtures/archive/gen-01-iteration-1 --check

# Closed-vocabulary registry summary and drift audit (RESET-04/06/13/17A/16/17B)
python tools/vocabulary_registry.py
python tools/tests/test_vocabulary_drift.py

# Python validator/cost-model/manifest/content-contract/YAML-compiler tests (stdlib unittest)
python -m unittest discover -s tools/tests -v

# Focused RESET-19 suites (compiler determinism/status/staleness, lint rules, scaffolder)
python -m unittest tools.tests.test_content_compile tools.tests.test_content_lint tools.tests.test_card_new -v

# Focused reset-suite examples (Python: registry drift, keyword templates, compiler/lint/format validation, events, RESET-17B token/counter schema/registry)
python -m unittest tools.tests.test_vocabulary_drift tools.tests.test_keyword_templates tools.tests.test_content_compile tools.tests.test_content_lint tools.tests.test_validate_content tools.tests.test_event_aliases tools.tests.test_reset17b_tokens_counters -v

# Focused reset-suite examples (Godot runner filters: hooks/start pipeline, tokens/flags/counters, combat extension,
# costs/limits, decisions/AST, keyword templates, reset deck validation/deck-space, canonical events, ZoneMover/derived state)
godot --headless --path . --script res://tests/run_tests.gd -- --filter player_hooks
godot --headless --path . --script res://tests/run_tests.gd -- --filter reset17b
godot --headless --path . --script res://tests/run_tests.gd -- --filter combat_extension
godot --headless --path . --script res://tests/run_tests.gd -- --filter cost_manager
godot --headless --path . --script res://tests/run_tests.gd -- --filter decision_protocol
godot --headless --path . --script res://tests/run_tests.gd -- --filter keyword_templates
godot --headless --path . --script res://tests/run_tests.gd -- --filter deck_validation
godot --headless --path . --script res://tests/run_tests.gd -- --filter deck_space_reset
godot --headless --path . --script res://tests/run_tests.gd -- --filter event_context
godot --headless --path . --script res://tests/run_tests.gd -- --filter zone_mover
godot --headless --path . --script res://tests/run_tests.gd -- --filter reset

# Formatting / lint (gdtoolkit 4.8.0; configs in .gdformatrc and .gdlintrc)
gdformat --check src tests tools
gdlint src tests tools

# Headless import and Godot test suite
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd

# The `--import` step must be run at least once before running Godot tests or smoke checks.
# In fresh worktrees or after switching branches, always run `--import` first to populate
# the `.godot` cache with the global class registry. The `tools/ci.py` gate handles this
# automatically, but manual runs require explicit import.

# Filtered run (case-insensitive substring of test path + method; still loads all default scripts)
godot --headless --path . --script res://tests/run_tests.gd -- --filter rng

# Fast single-file run: exact res:// path or path substring; skips all other scripts
godot --headless --path . --script res://tests/run_tests.gd -- --file res://tests/unit/ai/heuristic_bot_test.gd
godot --headless --path . --script res://tests/run_tests.gd -- --file heuristic_bot_test
godot --headless --path . --script res://tests/run_tests.gd -- --dir res://tests/unit/ai --filter heuristic

# Deterministic shard (1-based over sorted files) and per-test/file timings
godot --headless --path . --script res://tests/run_tests.gd -- --shard 1/2
godot --headless --path . --script res://tests/run_tests.gd -- --file res://tests/unit/ai/heuristic_bot_test.gd --timings

# Deep suite (full 7-format BalanceSuite.run_all; also run by .github/workflows/deep.yml nightly)
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd -- --deep
# or via the gate runner:
python tools/ci.py --step import deep --jobs 1

# Run one fixture directory (used by the runner self-tests)
godot --headless --path . --script res://tests/run_tests.gd -- --dir res://tests/fixtures/runner/pass

# Headless smoke check (no autoloads, RNG vectors, boot scene instantiation,
# Match Setup -> Start Match -> opening hands (live reset: 6 cards / 34-card deck) -> first Development hand cards)
# Run `godot --headless --path . --import` first if `.godot` cache is missing.
godot --headless --path . --script res://tools/ci_smoke.gd

# One-command local quality gate (full default gate; parallel safe DAG, all checks included)
python tools/ci.py

# Tiers and focused/local options (see section 3.0)
python tools/ci.py --fast
python tools/ci.py --fast --files src/ai/heuristic_bot.gd,tools/card_new.py --file res://tests/unit/ai/heuristic_bot_test.gd
python tools/ci.py --since origin/main
python tools/ci.py --files src/core/engine.gd,data/generations/gen-01/source/cards/government/gov_u_tax_assessor.yaml
python tools/ci.py --step content python --jobs 4 --timings
python tools/ci.py --step import godot smoke --jobs 1
python tools/ci.py --step format lint --jobs 8 --timings --timings-json "$TEMP/ic-timings.json"
python tools/ci.py --list-steps
python tools/ci.py --jobs 1   # sequential streaming, same full gate coverage

# RESET-31 slice verification (historical report docs/design-reset/slice-verification.md;
# the dev bundle now contains the full 65-card alpha pool + 10 compiled dev decks)
python tools/tests/test_vocabulary_drift.py
godot --headless --path . --script res://tools/scenario_probe.gd -- --out reports/scenario-probe.json
godot --headless --path . --script res://tools/slice_smoke.gd -- --hidden-stride 5 --out reports/slice/smoke.json
godot --headless --path . --script res://tests/run_tests.gd -- --filter slice

# RESET-45/47 reset alpha dev bundle, decks, curated tests, and smoke harness
python tools/content_compile.py --check
python tools/content_lint.py --pool-shape
python -m unittest tools.tests.test_reset45_alpha_decks -v
godot --headless --path . --script res://tests/run_tests.gd -- --filter alpha
godot --headless --path . --script res://tests/run_tests.gd -- --filter alpha_dev
godot --headless --path . --script res://tests/run_tests.gd -- --filter alpha_mechanics
godot --headless --path . --script res://tests/run_tests.gd -- --filter reset_alpha_decks
# Full initial screen harness (dev/test only; NOT in CI; exact screen commands in report):
godot --headless --path . --script res://tools/alpha_smoke.gd -- --out reports/alpha/initial_screen.json
# Dev-only format lever screen (in-memory override; does NOT change live formats):
godot --headless --path . --script res://tools/alpha_smoke.gd -- --suites starter --banks dev-bank-a --starter-games 4 --starting-life 20 --out reports/alpha/life20.json
# Dev/test-only alpha UI preview (needs a display): opens Match Setup with compiled dev bundle + dev decks
godot --path . -- --slice-proxy   # alias: --dev-alpha
```

`tools/ci.py` requires Godot 4.8 (`GODOT_BIN`, or `godot`/`godot4` on `PATH`) and resolves `gdformat`/`gdlint` from the running Python environment first, then `PATH`. Python tooling in `tools/requirements-dev.txt` pins `gdtoolkit`, `jsonschema`, and `PyYAML` (the YAML source compiler/lint/scaffolder dependency). Local tooling works on Windows PowerShell and in Linux CI. CI uses Python 3.13 and pinned Godot 4.8 stable with a verified Linux archive checksum.

YAML source tools compile the live reset alpha source (`data/generations/gen-01/source/`) into committed schema-v2 output under `data/generations/gen-01/compiled/` (`runtime/` accepted-only live mirror, `dev/` accepted+experimental, `manifest.json`, `design-index.json`) and check staleness/text drift with `content_compile.py --check`. The live `data/generations/gen-01/*.json` and `data/decks/*.json` are the accepted runtime output; legacy 56-card content/fixtures are archived under `archive/gen-01-iteration-1/` and `tests/fixtures/archive/gen-01-iteration-1/`. See `docs/CARD_SYSTEM.md` section 3.

**Gen-1 reset validation, cutover, and test docs (live after 2026-12-28 RESET-50):** normative rules are `GAME_RULES.md` v0.2 (`rules_version: 0.2-reset`); rule-to-test map is `docs/rules-traceability.md` (including the live reset section); vocabulary/template/contract sources are `docs/design-reset/CANONICAL_LEXICON.md`, `docs/design-reset/vocabulary-registry.md` (registry 0.15.0 + `tools/tests/test_vocabulary_drift.py`, 0 drift / 0 quarantined), `docs/CARD_SYSTEM.md`, and the `docs/design-reset/RESET-*.md` notes. **Live reset alpha:** 65 cards / 10 Leaders / 10 Doctrines / 13 keywords / 2 tokens / 4 tiers / 2 active formats (`standard`, `solo_starter`) / 10 legal decks in `data/generations/gen-01/` and `data/decks/`, mirrored by `compiled/runtime` and `compiled/dev`; ScenarioProbe covers 65/65 live cards, 10/10 Leaders, 10/10 Doctrines, 116/116 abilities, `launch_coverage.all_covered=true`; Doctrine Model B/10 passive Doctrines + accepted 2026-12-28 Leader/Doctrine baseline: `tests/unit/core/doctrine_passive_test.gd`, `tests/unit/core/conditional_static_test.gd`, `tests/unit/core/leader_doctrine_baseline_test.gd`; `tests/unit/core/live_reset_cutover_test.gd` verifies normal boot loads the reset pool, manifest (`schema_version: 2`, `rules_version: 0.2-reset`), 2 live formats, all 10 decks legal, and starts a reset match. Reset hook/combat tests: `tests/unit/core/player_hooks_test.gd` (RESET-17A + 2026-12-28 Debt v2 cap 2/clear-at-S7 and `opening_hand` config flow), `tests/unit/core/live_reset_cutover_test.gd` (live 6-card hand / 34-card deck, skip-first-draw, second-player initiative), `tests/unit/core/alpha_mechanics_test.gd` (2+ Debt thresholds), `tools/ci_smoke.gd` (6 hand / 34 deck / 6 rendered hand widgets), `tests/unit/core/reset17b_tokens_counters_test.gd` + `tests/unit/architecture/reset17b_boundary_test.gd` + `tools/tests/test_reset17b_tokens_counters.py` (RESET-17B), `tests/unit/core/combat_extension_test.gd` + `tests/unit/ui/combat_extension_ui_test.gd` + `tests/unit/ai/combat_extension_ai_test.gd` + `tests/unit/sim/combat_extension_probe_test.gd` (RESET-17C). Capability/decision expansion: `tests/unit/core/combat_capability_flags_test.gd`, `tests/unit/core/decision_dense_runtime_test.gd`, `tools/tests/test_combat_and_decision_expansion.py`. Continuous static-effect layer + `grant_capability`: `tests/unit/core/continuous_effects_test.gd`, `tools/tests/test_continuous_effects.py`, `tests/unit/ai/launch_mechanics_ai_test.gd` (grant scoring), `tests/unit/sim/scenario_probe_test.gd` (20 launch ops). Own-deck card-flow primitives + `hidden_zone_search` (registry 0.15.0, designer-approved own-deck reopening): `tests/unit/core/deck_selection_primitives_test.gd`, `tests/unit/ui/deck_selection_ui_test.gd`, `tools/tests/test_deck_selection_primitives.py`; used by six live alpha cards since the 2026-12-28 card-pool pass (`tests/unit/core/alpha_card_pass_test.gd`) and golden replay hash unchanged. Card-pool/structural balance pass (2026-12-28): 32 cards reworked in place, 4 non-Leader Military Command sinks, 10 preset decks updated, `tests/unit/core/alpha_card_pass_test.gd`, `alpha_dev_probe_test.gd` (116/116), updated alpha/mechanics/baseline/UI and Python content tests; balance remains untuned pending RESET-46/47/51. Reset formats/decks/deck-space: `data/formats/standard.json` + `solo_starter.json`, `data/decks/`, `tests/unit/core/deck_validation_test.gd`, `tests/unit/sim/deck_space_reset_test.gd`, `tests/unit/core/reset_alpha_decks_test.gd`, `tools/tests/test_reset45_alpha_decks.py`, `tests/fixtures/decks/reset_fixtures.json`. Legacy 56-card content is archived under `archive/gen-01-iteration-1/`; legacy compiler/content fixtures live under `tests/fixtures/archive/gen-01-iteration-1/` and legacy-only GDScript tests under `tests/archive/gen-01-iteration-1/` (opt-in, not default live CI). Balance remains uncertified: RESET-46 cost calibration, RESET-47/51 balance confirmation/tuning, and designer balance review are follow-ups; initial-screen observations are in `docs/design-reset/reset-alpha-initial-screen.md`. `tools/ci.py` / `quality-gate` is the authoritative full gate; run the suites above for current pass/fail counts rather than relying on stale numbers in docs.

### 3.2 Available (M2/M3 simulation bridge)

```bash
# Seeded CPU-vs-CPU batch summary (validated content + starter decks)
python tools/sim.py --games 20 --seed 1 --p1 industry --p2 military --bot random --max_actions 1200

# Direct Godot runner (JSON summary)
godot --headless --path . --script res://tools/run_sim.gd -- --games 20 --seed 1 --p1 industry --p2 military --bot heuristic --max_actions 1200
```

Balance reporting now emits provenance metadata (`schema_version`, content/engine/bot/harness hashes) and per-game records (`games.jsonl` or `--games-out PATH`; use `--skip-games-jsonl` to disable), end-reason/deck-out and turn/action distribution telemetry. Analysis helpers:

```bash
# Statistical helpers (stdlib only) + tests
python tools/balance_stats.py --help
python tools/balance_diff.py --before reports/old/balance-report.json --after reports/new/balance-report.json
python -m unittest discover -s tools/tests -v
```

`tools/balance_diff.py` compares reports with CI-aware deltas, flags metadata mismatches, supports paired JSONL McNemar deltas and `--fail-on-regression`; see `docs/BALANCE_FRAMEWORK.md` for the Proposed profiles, seed-bank, gate-mode, deck-space, and bot-validation roadmap.

Deck-space utility (`src/sim/deck_space.gd` + `DeckStarters`/`DeckSearch`/`DeckEvaluator`, CLI `tools/deck_space.py`; Proposed thresholds/archetypes in `data/sim/deck-space-requirements.json` and `data/sim/deck-archetypes.json`):

```bash
# Exact legal deck-space census / deterministic sampling / features
python tools/deck_space.py counts --format standard,solo_starter,solo --out reports/deckspace/counts.json
python tools/deck_space.py sample --format solo --faction industry --count 3 --seed 7
python tools/deck_space.py features --deck data/decks/industry_standard.json

# Starter candidate selection (exhaustive or sampled; opt-in bounded simulation evaluation)
python tools/deck_space.py starter --format solo_starter --evaluate simulation --max-evaluations 20 --games-per-opponent 1 --out reports/starter.json

# Unfair/degenerate deck audit (bounded deterministic search; simulation opt-in; reproducible by hash)
python tools/deck_space.py audit --format standard --evaluator synthetic --budget-evaluations 4 --out reports/audit.json
python tools/deck_space.py audit --format solo --evaluator simulation --budget-evaluations 2 --games-per-opponent 1 --out reports/audit-sim.json
```

The Proposed `solo` format is injected in memory only (DS-U3 unresolved); rules validation always goes through `DeckValidation`/`MatchSetup`; unavailable ops/scopes/thresholds remain Proposed in `DECISIONS.md`/`docs/BALANCE_FRAMEWORK.md`.

`BatchRunner` (`src/sim/batch_runner.gd`) runs seeded matches through the same validated action protocol and checks invariants each action. `--bot heuristic` uses `src/ai/heuristic_bot.gd` when present (falls back to random-legal for smoke).

Balance and scenario suite (available; M3/M5 bridge):

```bash
# Complete seeded balance report (JSON + Markdown): 1v1/2v2/3v3/FFA factions,
# teams, pods, matchups, first-seat/player, Leaders, Doctrines, cards, mechanics, scenario probe
python tools/balance_report.py --profile quick --seed 1 --out-dir reports/balance

# Scenario-driven coverage/impact probe alone (every card, Leader, Doctrine, ability, op,
# trigger, scope, duration)
godot --headless --path . --script res://tools/scenario_probe.gd -- --out reports/scenario-probe.json

# Release balance requirements (runs release profile and enforces configured bands)
python tools/balance_gate.py --profile release --out-dir reports/balance-release

# Re-evaluate an existing report against the requirements without re-simulating
python tools/balance_gate.py --report reports/balance/balance-report.json --out-dir reports/balance-gate
```

`BalanceMetrics` (`src/sim/balance_metrics.gd`) extracts telemetry from public match events (including eliminated-seat Leader attribution via card instances); `BalanceFormats` (`src/sim/balance_formats.gd`) schedules balanced 1v1, 2v2, 3v3, ffa3, ffa4, ffa5, and ffa6 pods; `BalanceSuite` (`src/sim/balance_suite.gd`) aggregates per-format faction/team-composition/Leader/Doctrine/card/mechanic metrics with alternating first-player assignment, mirrored seat order in 1v1, all 10 team compositions per side in 2v2/3v3, balanced FFA subset/seat pods in ffa3-ffa6, and rotated Leaders/Doctrines in multi-seat pods; `ScenarioProbe` (`src/sim/scenario_probe.gd`) exercises every content item in deterministic synthetic states and records measured state deltas. `tools/balance_report.py` defaults to all seven formats (`--formats 1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6` to choose) and renders per-format Markdown sections; `tools/balance_report_render.py` holds rendering/flags. Reports are written under `reports/` (not committed). Unit tests cover telemetry, format pod coverage, deterministic suite reproducibility, seeded coverage, and every scenario probe; `tools/tests/test_balance_gate.py` covers per-format release requirements and rendering.

### 3.3 Planned (not yet available)

```bash
# Planned M5: multi-process/parallel simulation schedules, CSV/HTML export, snapshot baselines
python tools/sim.py --config data/sim/standard-smoke.json --jobs 4 --out reports/sim/smoke
```

---

## 4. Test runner contract

- `tests/run_tests.gd` runs via `--headless --script`; no display required.
- Exit codes: `0` only when every selected test passes; `1` for test failures, no matching tests, engine errors captured during a test, or unloadable test scripts; `2` for invalid runner arguments (unknown option, missing value, invalid `--shard i/n`).
- Output lists each test (`PASS`/`FAIL`), failure details (expected vs actual where applicable), and a machine-readable summary: `SUMMARY passed=N failed=M total=T files=F`. `--timings` additionally prints `TIMING test <path>::<method> <seconds>` and `TIMING file <path> <seconds> tests=N` lines and includes a `timings` array in the runner summary.
- Test files are `*_test.gd` discovered recursively under `tests/unit/`, `tests/integration/`, `tests/regression/`, and `tests/e2e/`. `tests/deep/` is opt-in only (`--deep` or `--dir res://tests/deep`) and is not part of the default PR gate. Each test method starts with `test_` and runs on a fresh instance extending `res://tests/framework/test_case.gd`.
- A test must make at least one assertion. Zero-assertion tests fail. Engine errors emitted during a test fail that test, so a test cannot pass after aborting partway through.
- `--filter <text>` matches a case-insensitive substring of the full test name (`res://...gd::test_method`).
- `--dir <res://path>` replaces the default discovery directories and may be repeated.
- `--file <path-or-substring>` (repeatable; `--files` accepts a comma-separated list) selects explicit test files or path substrings. Exact existing `res://` paths skip directory discovery and only those scripts are loaded; substring selectors scan the configured/default dirs for matching paths. A selector that matches nothing fails the run with `No test files matched`.
- `--shard i/n` (1-based, `1 <= i <= n`) deterministically restricts the sorted selected file list to indices where `index % n == i - 1`. Empty shards are not silently treated as passing; combine with the runner's no-tests error handling. `tools/ci.py` passes `--shard` through for Godot steps.
- `--deep` selects `tests/deep/` only when no `--dir`/`--file` is given; with explicit dirs/files it adds `tests/deep/`.
- `tools/ci.py --step import deep` runs the dedicated deep suite after headless import. Nightly/manual workflow `.github/workflows/deep.yml` runs it plus the release balance gate.
- Runner framework tests cover file selection, substring matching, sharding, timing records, and argument validation in `tests/unit/framework/test_runner_test.gd` and `tests/integration/framework/run_tests_cli_test.gd`.
- ScenarioProbe default results are cached per Godot process by the test-only helper `tests/framework/probe_cache.gd` (`run_all({})` returns isolated deep copies); this removes duplicate probe runs across `scenario_probe_test.gd`, `alpha_dev_probe_test.gd`, and `scenario_probe_mechanics_test.gd` without changing production probe behavior.
- Fixtures/builders produce deterministic states; tests may set seeds explicitly.
- No rules test depends on scene nodes, input events, rendering, or real time.
- The runner has no skip feature: every selected test runs. Do not add silent skips; if skip support is introduced later, skipped tests must be reported separately and never counted as passed. Tests moved to `tests/deep` still run nightly/on demand and in release balance gates, not silently skipped.

### Test helpers to build early

- `fixture.gd`: cards, units, Leaders, Doctrines, decks, zones, resources.
- `match_driver.gd`: apply scripted actions, assert events, run bot matches.
- `state_assertions.gd`: invariants, zone membership, life, resources.
- `replay_assertions.gd`: canonical hash/event log equality.

---

## 5. Required coverage by milestone

| Milestone | Minimum test requirement |
| --- | --- |
| M1 | Runner self-tests (pass, fail, exit codes, filtering), schema validator pass/fail fixtures, RNG stub reference vector, headless smoke |
| M2 | Every rules section in `GAME_RULES.md` mapped to tests; deterministic replay; invariant fuzz; full-match completion in 1v1, 2v2/3v3, FFA; illegal-action rejection |
| M3 | Alpha content validates; every alpha card has at least one rules/effect test; 1,000 seeded CPU-vs-CPU matches complete; UI smoke doesn't contain rules logic |
| M4 | Every Leader, Doctrine, and card effect exercised by at least one test; deck validator matrix; all 20 ordered pairings legal; mono factions legal; content lint |
| M5 | Bot hidden-info leak tests; simulation reproducibility; balance report snapshots; regression tests for degenerate strategies |
| M6 | Multi-process peers: full match, invalid/stale/duplicate actions, simultaneous requests, payload hidden-info probes, reconnect, elimination, mixed CPU, all modes |
| M7 | Full suite + multiplayer matrix + simulation report + export smoke + manual playtest checklist |

---

## 6. Fuzzing, invariants, and determinism

### Invariant fuzzer

A seeded driver chooses random legal actions (weighted toward progress: development, attacks, end phase) for N actions/games and checks after every action:

- each card instance is in exactly one zone (or left play/token state) and belongs to the correct owner;
- zone counts and deck/hand sizes remain consistent;
- life is an integer, never goes below 0, defeated flags match elimination state;
- resource available is between 0 and capacity; capacity is non-negative; spent resources total matches payments;
- committed units cannot attack; summoning-sick units cannot attack; only ready units block;
- no attacker targets a teammate; no eliminated player has pending decisions;
- pending decision belongs to a living seat and matches phase/step;
- game ends within a bounded turn/action cap, or is reported as a stall with replay data.

### Determinism checks

- Replaying the same seed + action list produces identical canonical event-log bytes and state hash.
- Re-simulation in a fresh process produces the same result (guards against static state/autoload leakage).
- PRNG unit tests use fixed reference vectors.
- Cross-platform check: CI (Linux) and local Windows smoke run share replay fixtures.

### Fuzz budgets

- **Every PR:** 100–200 short seeded games / 1,000 actions quick mode (fast budget; tune so the gate stays under a few minutes).
- **Nightly / milestone:** 2,000+ seeded games, deeper action budgets, all modes.
- Any crash, invariant violation, or unmatched replay is a P1 bug and a permanent regression test.

---

## 7. Simulation and balance methodology

### 7.1 Match scheduling

- A schedule fixes mode, seat count/teams, bot policies per seat, deck/Leader/Doctrine assignments, and a seed range. The same config always yields the same games.
- Use mirrored pods: for every 1v1 matchup, play both seat orders (A vs B and B vs A), and balance first-player assignments across seeds.
- Format pods (1v1, 2v2, 3v3, ffa3-ffa6): 1v1 plays all 25 ordered faction pairings; 2v2 plays all 10 two-faction teams once per side against disjoint team pairs; 3v3 plays all 10 three-faction teams once per side; ffa3 plays all 10 three-faction subsets, ffa4 all five four-faction subsets, ffa5 five seat rotations of all five factions, and ffa6 five all-faction pods each duplicating one faction once (equal faction seat appearances). Multi-seat pods rotate faction Leaders/Doctrines across seats; 1v1 alternates first seat 0/1 while FFA rotates the first seat across all seats by game/pod.
- Deck sampling: start with validated preset decks for every ordered pairing and mono faction; add generated legal decks only after the baseline is stable. Never compare factions using decks of obviously different quality without reporting it.
- Bot pool: run a policy against itself for fair comparisons; use stronger bots for final conclusions and weaker bots as a sanity check. Report the policy used for every result.

### 7.2 Metrics

Per batch:

- win rate by faction, coalition order, Leader, Doctrine, and seat/team;
- pairwise matchup matrix with confidence intervals (Wilson or bootstrap as appropriate);
- first-player win rate;
- game length (turns, phases, wall-clock only for operations);
- card metrics: games drawn/seen, played, processed, discarded; win rate when drawn/played; contribution relative to eligible deck baseline; high-synergy outliers;
- resource curve: capacity by turn/faction, unspent resources, processing choices;
- combat metrics: attacks declared, unblocked damage, blocks, units destroyed, Leader deployments/deaths/tax;
- degenerate-state counters: stalls, infinite loops prevented, no-legal-action states, long turns, empty-deck outcomes, turn-count outliers.

Card win-rate context matters: a card in a strong archetype can look strong. Reports show card metrics conditioned on deck/coalition and compared with similar-cost peers; the agent interprets before changing numbers.

### 7.3 Proposed balance guardrails

Calibrated in M5 before being enforced (P-12). Initial targets for comparable pods with the default bot:

- faction win rates **45-55%** (95% CI should overlap the band for healthy factions);
- no ordered coalition, team composition, or 1v1 matchup worse than **35-65%** in large batches;
- first-player win rate **48-55%** in 1v1 and **40-60%** band checks for team formats at release sample sizes;
- typical game length roughly **8-14 turns** in 1v1; team formats are evaluated in full rounds (turns divided by player count) to keep pacing comparable across 4/6-seat matches;
- flag any card with extreme win contribution or play/win-rate skew for human review; thresholds depend on sample size.

These guardrails flag investigation; they are not automatic hotfix triggers without checking sample size, deck quality, and bot quirks.

### 7.4 Balance iteration protocol

1. Reproduce the flagged result from stored config/seeds.
2. Inspect replays and metrics; classify: card power, matchup rock-paper-scissors, bot artifact, deck construction, or rules bug.
3. Make the smallest change that addresses the cause (cost, stats, effect, deck constraint, or bot heuristic if it is a bot artifact).
4. Re-run the same baseline seeds plus a fresh set; compare before/after reports.
5. Add/update tests for changed behavior and regression tests for discovered exploits.
6. Record decision and evidence in `DECISIONS.md`/balance changelog.

Never tune solely against a single bot or a single seed sample. If a change alters established faction identity rather than numbers, request designer input.

### 7.5 Release balance requirements

Every release candidate must pass the balance gate, enforced by `.github/workflows/balance-gate.yml` on published releases and `v*` tags (and runnable locally with `python tools/balance_gate.py`). The gate runs the seeded release profile plus scenario probe for **1v1, 2v2, 3v3, and 3-6 player FFA (ffa3-ffa6)** and evaluates `data/sim/release-requirements.json`:

- simulation integrity: all scheduled 1v1, 2v2, 3v3, and ffa3-ffa6 matches complete with no engine/setup errors or unfinished games, and scenario probes pass;
- content coverage: every card (65), Leader (10), Doctrine (10), ability (116), effect op, trigger, target scope, and duration is exercised and measured by scenario probes;
- minimum sample: release profile completes at least 200 matches total, including at least 40 matches in each of 2v2 and 3v3 and at least 20 in each FFA size;
- 1v1 release health bands (broader than the provisional P-12 investigation targets): faction non-mirror win rate 40-60%; no cross-faction matchup outside 30-70%; first-player win rate 45-55% overall and 40-60% in mirrors; average game length 8-16 turns; every Leader and Doctrine win rate 30-70%; no starter-deck card with sufficient played sample outside 25-75% controller win rate, with at least 10 eligible cards;
- 2v2/3v3 release health bands: each faction seat win rate 40-60%; every two- or three-faction team composition win rate 30-70% with at least 6 decided games; first-player team win rate 40-60%; average game length 4-12 full rounds; every faction Leader and Doctrine (rotated across team seats in the format matrix) win rate 30-70% with sufficient sample; and the same starter-deck card win-rate band with at least 10 eligible cards;
- FFA release health bands (uniform fair-share baselines, because each seat/player wins with expected rate 1/player count): every faction seat win rate within 18 percentage points of 1/N; first-seat win rate within 15 points of 1/N; every rotated Leader and Doctrine within 25 points of 1/N (minimum sample 6); at least 8 eligible starter-deck cards with 8+ played games and no card outside 22 points of 1/N; average game length 4-12 full rounds.

The release profile is configured in `data/sim/release-requirements.json` (currently formats `1v1,2v2,3v3,ffa3,ffa4,ffa5,ffa6`, 6 games per ordered 1v1 pairing or pod, 2 per 1v1 Leader/Doctrine, seed 20261226, heuristic bot). These are broad health requirements, not perfect-balance demands: a failing requirement blocks release until the issue is investigated and fixed, or the requirement is explicitly re-baselined with evidence recorded in `DECISIONS.md`. The report's tighter `45-55%` / `48-55%` flags remain investigation prompts for M5 calibration under P-12. Exit code 0 means every required check passed; non-zero lists failed requirements and writes `balance-gate.json`/`balance-gate.md` artifacts.

---

## 8. Multiplayer tests (M6)

- **Local multi-process:** spawn a headless host and 2–3 headless clients over loopback; drive scripted intents; assert final states and events.
- **Modes:** 1v1, 2v2, 3v3, 3–6 FFA; mixed human-input scripts, CPU seats, all team compositions.
- **Authority:** out-of-turn actions, wrong-seat decisions, malformed payloads, duplicate `action_id`, stale actions after state change, modified cost/target values; all rejected with no state change.
- **Simultaneous requests:** two clients submit conflicting legal actions for the same decision; exactly one succeeds; other sees a stable rejection and recovers.
- **Hidden information:** inspect every serialized message/state sent to each client; assert no opponent hand identities, deck order, or face-down Operation identities. Test after events (draw, discard, reveal, elimination) that redaction stays correct.
- **Disconnect/reconnect:** drop client during Development, during blocking, and during opponent's turn; reconnect within grace window; verify seat token, snapshot, and resumed play. After grace expiry verify forfeit/closure policy (U-08).
- **Elimination:** active player eliminated mid-turn; all teammates eliminated; FFA player eliminated during own attack; disconnected eliminated player; turn skip.
- **Tailscale manual checklist:** documented in `docs/MULTIPLAYER.md`; complete at least one real remote match and record outcome/logs.

---

## 9. CI quality gates

### 9.1 Current workflow (split parallel jobs + aggregate `quality-gate`)

`.github/workflows/ci.yml` triggers on pushes to `main`, pull requests targeting `main`, and manual dispatch (no workflow-level `paths:` filter; docs-only fast path is deferred). It runs four independent jobs in parallel and a small aggregate job named **`quality-gate`**:

- **`content`** — checks out repo, sets up Python 3.13 with pip cache, installs `tools/requirements-dev.txt`, runs `python tools/ci.py --step content --jobs 4`: content validator + fixtures, YAML source compile check, canonical YAML source format check, YAML source lint, isolated mechanic-lab check, generation manifest check, card/keyword cost check, GitHub Pages card-list check, visual-token check, visual asset manifest check, and visual asset/budget lint.
- **`python`** — Python 3.13 + pip cache + requirements, runs `python tools/ci.py --step python --jobs 4`: per-module sharded unittest suite (validator/cost-model/manifest/content-contract/YAML-compiler/vocabulary-drift/keyword-template/reset-lint/token-counter-schema/CI/impact-mapper suites).
- **`lint-format`** — Python 3.13 + pip cache + requirements, runs `python tools/ci.py --step format lint --jobs 4`: deterministic file chunks of `gdformat --check` and `gdlint` over `src`, `tests`, `tools` (including `tests/deep`).
- **`godot`** - Python 3.13 (no pip tooling needed), restores the pinned Godot 4.8 stable binary cache (SHA-512 verified download on cache miss), runs `python tools/ci.py --step import godot smoke --jobs 1`: headless `--import` must complete before the default GDScript suite (`res://tests/run_tests.gd`, 776 default tests across 125 files; excludes `tests/deep`) and `tools/ci_smoke.gd`.
- **`quality-gate`** — `needs: [content, python, lint-format, godot]`, `if: always()`, checks every needed job result is `success` via `toJSON(needs)`; fails if any job failed/cancelled/skipped. It is the only required check context name; do not rename it, add `continue-on-error`, or add a workflow-level path filter. Timeouts are 45 minutes per job (5 for aggregate); concurrency cancels stale PR runs.

The local no-argument python tools/ci.py still runs the full default gate (now parallel by default through a safe DAG; --jobs 1 restores sequential streaming and its full coverage). The gate's ordered step list and names are authoritative in 	ools/ci.py; the default gate checks content validation/fixtures (alidate), YAML compilation (compile), canonical YAML format (content_format), YAML source lint (content_lint), the isolated mechanic lab lane (mechanic_lab), generation manifest (manifest), card/keyword costs (cost), site card list (site), visual tokens (isual_tokens), visual asset manifest (sset_build), asset/provenance/budget lint (sset_lint), headless Godot import (import), Python tests (python), chunked gdformat --check (ormat) + gdlint (lint), default headless GDScript tests (godot), and smoke (smoke). The content alias includes the visual foundation steps, so the CI content job runs all content + asset checks.

Mechanic lab lane (merged from mechanic-lab Phase 0):
- mechanic_lab step runs python tools/mechanic_lab.py check (isolated data/lab/ compile staleness + lab lint profile + lab format/deck schema & semantics; no live side effects). It is part of the default full gate and content alias; lab sims/scorecards stay opt-in/dev-only.
- Mechanic lab lane / scorecard details (WP0.1/WP0.2: layout, CLI, metric definitions, advisory thresholds, ablation policy switches, promotion workflow) are in [docs/design-reset/mechanic-lab.md](docs/design-reset/mechanic-lab.md). Lab content under data/lab/ is opt-in/dev-only, never loaded by live content boot, and does not alter live gen-01 source, compiled bundles, manifest, site, formats, decks, hashes, or tests; lab simulations/scorecards are advisory and not CI balance gates.
- impact mapping: data/lab/** + 	ools/mechanic_lab.py -> mechanic_lab + 	est_mechanic_lab (+ 	ests/unit/sim/mechanic_lab_test.gd for data/lab/** / 	ools/mechanic_lab.gd); tool edits are also py_compiled.

Visual foundations (merged from visual Phase 0):
- fast standalone steps under the same gate (isual_tokens -> python tools/build_visual_tokens.py --check, sset_build -> python tools/asset_build.py --check, sset_lint -> python tools/asset_lint.py --check --stats), ~2-2.5 s total with no image assets, no Godot/rendering/network/Pillow; default Python tests use tiny synthetic fixtures, while rendered/real-image/perf checks are opt-in/deep/nightly/manual only (see docs/visual-spikes/VISUAL_PIPELINE.md section 11).
- impact mapping: palette/typography JSON + generated tokens + 	ools/build_visual_tokens.py -> isual_tokens + 	est_visual_tokens; data/visual/** + data/schemas/visual/** + 	ools/asset_*.py + 	ools/visual_common.py -> sset_build + sset_lint + asset tests; ssets/** + site/assets/** (other than generated 	okens.css) + 	ools/fetch_fonts.py -> sset_build + sset_lint + 	est_visual_fonts; src/ui/ui_tokens.gd -> isual_tokens + UI tests; 	ools/tests/visual_test_support.py -> visual tests.
- CI Python suites include visual-token/font/asset-pipeline suites (	est_visual_tokens, 	est_visual_fonts, 	est_asset_new, 	est_asset_build, 	est_asset_lint); Godot suite includes 	ests/unit/ui/ui_tokens_test.gd and 	ests/unit/architecture/visual_tokens_boundary_test.gd.

Content tooling optimizations (coverage preserved):
- content_compile --check reuses its compiled SourceBundle for the text-only lint pass instead of loading/compiling the YAML source twice; ContentLinter/lint_source accept an optional cached bundle.
- YAML strict loading uses libyaml's CSafeLoader when available (same strict alias/duplicate-key checks).
- alidate_content.ContentValidator caches compiled schema validators by schema content hash across temp copies; content_compile schema/validator caches are content-keyed (not path-keyed).
- Compiler/linter/scaffolder rule tests use a tiny fixture (	ools/tests/content_fixtures.py: minimal set + launch keywords/tokens + two cards) while dedicated full-pool/repository tests keep asserting the 65-card live pool, compiled-output currentness, and determinism (	ools/tests/repo_snapshot.py caches the read-only repo compile bundle/lint snapshot per test process).
Reset validation/format suites and traceability are documented in section 3.1 ("Gen-1 reset validation, cutover, and test docs") and `docs/rules-traceability.md` (reset section is the live map). All launch hooks and the RESET-50 cutover (2026-12-28) are live and tested; the legacy compiler is fixture-only and `legacy_v2_compiler.py --check` is no longer a live CI step. Remaining follow-ups are RESET-46 cost calibration, RESET-47/51 balance confirmation/tuning, and designer balance review (not rule gaps).

CI check context name: `quality-gate`. Keep this check green on `main` after every direct push and on every pull request. Remote workflow syntax/behavior is verified when the PR runs in GitHub Actions.

### 9.2 Planned gates

| Gate | Trigger | Checks | Target time |
| --- | --- | --- | --- |
| G0 - Fast | every push/PR | content validator + expected-failure fixtures; gdformat --check; gdlint; headless unit/integration/regression tests; headless smoke; architecture tests once added in M2 | < 5 min |
| G1 - Main | merge to main | G0 + determinism/replay checks + fuzz quick + e2e-fast | < 15 min |
| G2 - Milestone | milestone PR/tag | Full test suite incl. multi-process net if M6+; seeded simulation smoke (hundreds/thousands of games); docs link/command check; acceptance checklist | hours/async acceptable |
| G3 - Release candidate | release tag | G2 + full multiplayer matrix + standard-2000 simulation report + export smoke + manual playtest sign-off | manual + async |

CI setup notes:

- `.github/workflows/ci.yml` downloads/caches Godot **4.8 stable** (SHA-512 pinned) and uses Python 3.13; installs pinned `gdtoolkit` and `jsonschema` from `tools/requirements-dev.txt`.
- Coverage instrumentation is not a day-one requirement. Once the test suite is substantial (M2+), add line/branch coverage measurement for `src/core/` and `src/content/` if the tooling is reliable; set ratchets rather than arbitrary high thresholds. High-risk rules (resources, combat, elimination, hidden-info projection) must be directly asserted regardless of coverage numbers.
- CI failures are actionable: the failing command and test name appear in the summary.

### 9.3 Deep / nightly workflow (Tier 3)

`.github/workflows/deep.yml` runs on a nightly `schedule` (`0 6 * * *` UTC) and `workflow_dispatch` (no PR trigger; does not replace the required PR `quality-gate`). It runs two parallel jobs:

- **`deep-suite`** — restores the verified Godot 4.8 cache, runs `python tools/ci.py --step import deep --jobs 1 --timings --timings-json "$RUNNER_TEMP/deep-timings.json"`, executing `tests/deep/sim/balance_suite_full_test.gd` (full 7-format `BalanceSuite.run_all` over 1v1/2v2/3v3/ffa3-ffa6 with faction/Leader/Doctrine matrices; 150 seeded matches) and uploading timings.
- **`release-balance-gate`** — runs `python tools/balance_gate.py --profile release --out-dir reports/balance-release` and uploads reports.

`.github/workflows/balance-gate.yml` remains the release/tag/manual release balance gate. Deep failures are triaged next working session; they never weaken the required PR gate. Local deep commands: `python tools/ci.py --step import deep --jobs 1` or `godot --headless --path . --script res://tests/run_tests.gd -- --deep` after `--import`; release gate: `python tools/balance_gate.py --profile release --out-dir reports/balance-release`.

Deep/archive suite coverage preserved: `tests/deep/sim/balance_suite_full_test.gd` keeps the original assertions (`test_balance_suite_run_all_covers_factions_leaders_and_doctrines`) verbatim; default `tests/unit/sim/balance_suite_test.gd` keeps all smaller format/matrix tests plus `test_balance_suite_run_all_contract_on_2v2_and_ffa3_subset`. Legacy archive tests remain opt-in under `tests/archive/gen-01-iteration-1` (not default discovery; still formatted/linted), and can be run with `--dir res://tests/archive/gen-01-iteration-1`.

Not yet in the PR workflow (arrive with later milestones): docs-only CI fast path, architecture import tests beyond current core-boundary suites, extra cross-platform smoke, and docs link checks.


---

## 10. Regression and bug policy

- Every rules bug or exploit gets a minimal regression test in `tests/regression/` with a comment/issue reference; it stays forever.
- Replays attached to bug reports are added as fixtures where possible.
- Flaky tests are P1: fix or explicitly quarantine with an owner and link; never silently retry a rules test.
- Test-only cards belong in `tests/fixtures/` or a clearly marked test card set, never in the Gen 1 release set.
- Do not weaken assertions or lower gates to make a change pass; fix the cause or record an explicit, designer-visible exception in `DECISIONS.md`.

---

## 11. Manual testing and playtests

Automated tests cannot answer whether the game is fun. Milestone gates include short designer playtests:

- **M3 Core Loop Review:** resource/processing interest, combat legibility, attack incentives, pacing.
- **M4 faction reviews:** does each faction feel distinct? Does the ordered coalition matter? Are weaknesses real but not crippling?
- **M6 multiplayer session:** Tailscale connection, hidden info from a player's perspective, reconnection UX, turn clarity up to six players.
- **M7 new-player check:** can someone with only `README.md` launch, build a legal deck, and finish a match?

Playtest notes are summarized in milestone reports with concrete follow-up items; unresolved items go to `DECISIONS.md`.
