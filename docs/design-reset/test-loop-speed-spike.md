# Test-loop speed spike — profiling, root causes, and speedup plan

**Status:** Spike report (analysis + proposal). No repository files other than this report were changed. Recommendations are **Proposed**, not Established.
**Date:** 2026-12-28
**Measured revisions:** pre-cutover `main` `46bb52a`, post-cutover `main` `403760d` (PR #188 merged during the spike; the live reset alpha cutover is now on `main`).
**Primary question (designer):** can we speed up the test loop by parallelizing, scoping tests more narrowly, running the full gate less often, and removing duplicate test scenarios?

---

## 0. TL;DR

The loop is slow because of **two single hotspots** plus a **sequential, monolithic gate**:

1. **One GDScript test is 70% of the Godot suite.** `tests/unit/sim/balance_suite_test.gd::test_balance_suite_run_all_covers_factions_leaders_and_doctrines` takes **338.4 s** (clean single-test re-run: 338.4 s including ~12 s script loading) because it runs `BalanceSuite.run_all` over **all 7 formats / 150 seeded matches** with the random bot. The other 625 GDScript tests take ~**140 s** total (of which ~12 s is loading all 104 scripts). Moving/slimming that one test drops the local Godot suite from **456–490 s to ~115–150 s**.
2. **Python content tests recompile the full 65-card pool over and over.** The Python suite takes **398.7 s** (259 tests, all passing), and **82.5% of it is three modules** (`test_content_lint` 156.9 s, `test_content_compile` 133.5 s, `test_card_new` 38.4 s). Rule tests copy the whole source tree and run full `compile_source`/`lint_source` (≈2.0 s each) dozens of times, even though most tests only exercise one card/rule. Small synthetic fixtures + one cached repository snapshot should bring Python to ~50–80 s (and ~25–35 s wall when sharded).
3. **Format and lint cost 123 s locally** (`gdformat --check` 59.2 s, `gdlint` 63.8 s over 264 files), because gdtoolkit is invoked once sequentially over the whole tree. Sharding by file cuts each to ~15–20 s; running both in parallel with tests hides them completely.
4. **`tools/ci.py` is strictly sequential**: 12 steps, no scoping, no parallelism, no per-step timings. Sum of measured post-cutover steps on this loaded Windows host ≈ **1,000 s (~17 min)**; `TESTING.md` now warns ~20–30 min locally (cutover run verified at 26 min), and the CI job timeout was raised 15 → 45 minutes. The 10-minute agent shell timeout is shorter than one full local gate.
5. **GitHub Actions is one sequential `quality-gate` job.** 30 completed CI runs: median **247 s**, mean 255 s, main-push max **438 s** (post-cutover: gate 414 s), docs-only PRs still run the full gate (247–412 s). The repo is public, so runner minutes are free; wall time is the only cost. Splitting into parallel jobs with a final aggregate `quality-gate` check cuts wall time to roughly **2–3 min** (estimate; Linux per-step split is not visible today because everything is one step).
6. **Filtered Godot runs are unexpectedly slow.** `run_tests.gd -- --filter <single test file>` still `load()`s **all 104 test scripts** before applying the filter: 12–16 s per filtered invocation, even for a 0.4 s test. Narrow `--dir` runs are fast (3 AI test files = 4.0 s; 2 framework files = 0.45 s; 2-line fixture = 0.34 s). A `--file`/`--shard` runner option is needed for a real Tier 0/1 inner loop.
7. **Duplicate work is real and quantifiable:** `content_compile.py --check` loads/compiles the YAML source twice (compile + `lint_source(text_only=True)` recompiles); the CLI gate runs repository-level checks that the Python suite then re-runs in full; `ScenarioProbe.run_all({})` runs 4 times per Godot suite (~8–10 s); rule tests repeat full-pool compiles inside both compilers and linters.
8. **Multi-agent contention is a first-order slowdown.** During measurement other sessions ran 3–5 concurrent Godot processes and several full Python suites on the same host (CPU load reached ~46%); the same full gate measured 455 s vs 490 s on two runs, and a CLI `content_compile --check` read 11.8 s cold/loaded vs 5.1–5.8 s warm. Several agents running full gates in parallel worktrees makes every gate slower.

**Recommended shape:** four tiers — **Tier 0 instant (changed files, <30 s)**, **Tier 1 focused (impact-mapped, 1–2 min)**, **Tier 2 full `quality-gate` (once per branch before push/PR/merge, target ≤4 min, stretch ≤2.5 min)**, **Tier 3 deep/nightly/release** (full 7-format balance simulation, archive legacy suite, deep fuzz/alpha screen, release balance gate). Keep the required GitHub check named **`quality-gate`** as the aggregate of parallel jobs; never weaken its coverage — move nothing out of the required gate without a nightly/deep home and designer agreement.

---

## 1. Method, environment, and caveats

| Item | Value |
| --- | --- |
| Repo / branch | `C:\Users\Andrew\iron-charter`, `main`; pre-cutover runs on `46bb52a`, post-cutover runs on `403760d` |
| Python | 3.13.9 (`C:\Users\Andrew\AppData\Local\Programs\Python\Python313\python.exe`) |
| Godot | 4.8.stable.official.6b1d9928d (`...\Temp\opencode\godot48\Godot_v4.8-stable_win64_console.exe`, `GODOT_BIN`) |
| Dev tooling | gdtoolkit 4.8.0 (`gdformat`, `gdlint`) |
| Host | Windows, 12 logical CPUs, PowerShell 7; shared with other agent sessions running Godot and Python concurrently |
| CI data | `gh run list/view` for workflow `CI` (single job `quality-gate`), 30 completed runs |
| Instrumentation | All scripts/logs written under `%TEMP%\opencode\ic_profile\` (outside the repo). No tracked repo file was changed. |

**Caveats that affect the numbers (but not the conclusions):**

- **Shared host.** Other sessions ran heavy Godot/Python suites during most measurements (observed 3–5 concurrent `Godot_v4.8-stable_win64` processes and up to 4 Python processes; `LoadPercentage` ~46% at one sample). Loaded figures are therefore upper bounds. Re-running the single balance test later on an idle machine gave 338.4 s, matching its 338.1 s in-suite time, so that hotspot is not an artifact of load.
- **Cutover merged mid-spike.** PR #188 merged at 09:27:59 local while an early instrumented Python run was in progress (producing 9 spurious failures in the last modules as files switched under it). All baseline numbers quoted below were re-measured on `403760d`. An earlier clean pre-cutover full Python run on `46bb52a` took 371.95 s (exit 0).
- **Local stale `.gd.uid` files.** The local `main` working-tree run of the full Godot suite failed 1 of 626 tests: `retired_stubs_test.gd::test_retired_stub_scripts_and_uid_files_do_not_exist` flags ignored, untracked `src/**/*.gd.uid` leftovers (e.g. `src/core/action/action_protocol.gd.uid`) from before cutover. CI (fresh checkout) is green (run `52326062732`, success). This is local hygiene, not a regression, and irrelevant to timings; clean stale `*.gd.uid` in a fresh worktree if it bothers you.
- **Linux CI per-step timing is not visible.** `.github/workflows/ci.yml` runs `python tools/ci.py` as one step, so GitHub only reports the total ("Run quality gate" 269–414 s). Local step splits are Windows; Linux per-job estimates are labelled as estimates.
- **Instrumented Python timing** runs each test module in one interpreter with stdout/stderr suppressed and a timing `TestResult`; it reproduces the same 259 tests as `unittest discover`. The plain `unittest discover -v` run pre-cutover was 371.95 s vs instrumented 389.69 s (normal run-to-run variance on a loaded host).
- **Instrumented Godot timing** used a temporary external Godot script (outside the repo) that replicates `tests/framework/test_runner.gd` and records per-file/per-test `Time.get_ticks_usec()`; the stock runner measured 455.67 s wall vs 489.74 s for the instrumented run.

---

## 2. Current loop inventory and measurements

### 2.1 `tools/ci.py` — post-cutover `main` `403760d` (12 sequential steps)

Measured with the exact command per step (same working tree, warm caches unless noted):

| # | Step | Command | Measured (local Windows, loaded) | Notes |
| --- | --- | --- | --- | --- |
| 1 | Validate content and schema fixtures | `python tools/validate_content.py --fixtures` | **2.54 s** (in-process 1.0 s) | 65 cards, 2 formats, 10 decks, 24 valid + 41 invalid fixtures |
| 2 | Check YAML source compilation | `python tools/content_compile.py --check` | **5.07–5.82 s** warm (11.80 s first/loaded); in-process 3.77–3.94 s | Loads/compiles the YAML source **twice** (see §3a) |
| 3 | Lint YAML source content | `python tools/content_lint.py` | **3.05–3.27 s** (in-process 1.90–2.24 s) | Loads the source bundle again |
| 4 | Check generation manifest | `python tools/build_manifest.py --check` | **0.23 s** | |
| 5 | Validate card and keyword costs | `python tools/card_cost.py --check` | **0.24 s** | 65 cards, 10 Leaders, 10 Doctrines |
| 6 | Check GitHub Pages card list | `python tools/build_site_cards.py --check` | **0.19 s** | |
| 7 | Import Godot project headlessly | `godot --headless --path . --import` | **10.64 s** | Writes `.godot/` |
| 8 | Run Python validator tests | `python -m unittest discover -s tools/tests -v` | **398.71 s** instrumented (371.95 s pre-cutover plain run) | 22 modules, 259 tests, all pass; see §2.3 |
| 9 | Check GDScript formatting | `gdformat --check src tests tools` | **59.23 s** | 264 `.gd` files; includes `tests/archive` |
| 10 | Lint GDScript | `gdlint src tests tools` | **63.84 s** | 264 `.gd` files |
| 11 | Run headless GDScript tests | `godot --headless --path . --script res://tests/run_tests.gd` | **455.67 s** wall (instrumented 489.74 s) | 104 files, 626 tests; see §2.4 |
| 12 | Run headless smoke check | `godot --headless --path . --script res://tools/ci_smoke.gd` | **3.81 s** | |
| | **Total sequential** | | **≈ 1,004 s (~16.7 min)** from sums; `TESTING.md` warns 20–30 min on loaded hosts (verified 26 min) | Steps run one after another; first failure aborts |

Pre-cutover (`46bb52a`) step comparison where relevant: `validate --fixtures` 1.82 s, `content_compile --check` 5.89 s, `content_lint` 2.88 s, `legacy_v2_compiler --check` 0.23 s (step removed at cutover), `build_manifest --check` 0.20 s, `card_cost --check` 0.16 s, `build_site_cards --check` 0.20 s, `gdformat --check` 51.42 s (261 files), `gdlint` 51.55 s, Python suite 371.95 s.

### 2.2 GitHub Actions

`.github/workflows/ci.yml` (current):

- Triggers: `push` to `main`, `pull_request` to `main`, `workflow_dispatch`.
- One job `quality-gate` on `ubuntu-latest`, `timeout-minutes: 45` (was 15 before cutover), steps: checkout → setup-python 3.13 (pip cache) → `pip install -r tools/requirements-dev.txt` → cache Godot 4.8 binary → download+verify SHA-512 if cache miss → configure `GODOT_BIN` → `python tools/ci.py`.
- `concurrency: group: ci-${{ github.workflow }}-${{ github.ref }}, cancel-in-progress: true` — stale runs on the same PR ref are cancelled; main runs are not cancelled by PR runs.
- No branch `push` trigger besides `main`, so a PR push produces one run (not a duplicate branch-push + PR pair). This is already efficient; do not add `push: branches: ['**']` without removing the PR trigger.
- `.github/workflows/balance-gate.yml`: only `release: published`, `v*` tags, and manual dispatch — correctly not in the PR loop. `.github/workflows/pages.yml`: deploys `site/` on `main` pushes only.

Measured CI runs (`gh run list --workflow CI`):

| Run | Event / branch | Result | Queue→done | Notes |
| --- | --- | --- | --- | --- |
| 52326062732 | push `main` (cutover merge) | success | **438 s** | Run quality gate **414 s**; setup steps ~24 s |
| 52325141008 | PR #188 `reset/cutover` | success | **288 s** | Run quality gate **270 s** |
| 52319398527 | push `main` (#187 merge) | success | 318 s | gate 269 s; setup total 24 s (setup-python 6, pip 4, Godot cache 7, rest ~7) |
| 52318142386 | PR #187 `docs/visual-spikes` (docs only) | success | 412 s | full gate on docs-only PR |
| 52305433164 | push `main` (#186 merge) | success | 310 s | gate 275 s |
| 52304160845 | PR #186 `reset/alpha-build` | success | 438 s | |
| 52291316766 / 52286071374 | docs-only PRs | success | 247 s / 254 s | full gate on docs-only PRs |
| 30 completed runs | | | min 18 s (failed early), **median 247 s**, mean 255 s, max 438 s | PR-only range 166–438 s (excluding failed-early 18 s); main pushes 189–438 s |

Setup/caching observations: Godot binary cache works (cache step 3–7 s, download skipped); pip cache works (install 2–4 s); there is no `.godot` import cache (probably unnecessary — import is 10.6 s locally, likely less on Linux). Every PR merge causes two full gate runs (PR + post-merge main push); that is intended branch-protection/main-green policy, not waste.

### 2.3 Python suite (`tools/tests`, 22 modules, 259 tests, 398.71 s total on `403760d`)

All 259 tests passed. Per-module timings (sorted):

| Module | Tests | Time (s) | Share |
| --- | ---: | ---: | ---: |
| `test_content_lint` | 21 | **156.89** | 39.3% |
| `test_content_compile` | 17 | **133.45** | 33.5% |
| `test_card_new` | 8 | **38.42** | 9.6% |
| `test_validate_content` | 45 | **30.33** | 7.6% |
| `test_keyword_templates` | 10 | **23.72** | 6.0% |
| `test_reset17b_tokens_counters` | 4 | 5.50 | 1.4% |
| `test_processed_reclaim` | 10 | 2.05 | 0.5% |
| `test_card_cost` | 14 | 1.47 | 0.4% |
| `test_vocabulary_drift` | 19 | 1.41 | 0.4% |
| `test_content_contracts` | 7 | 1.29 | 0.3% |
| `test_color_constraints` | 13 | 1.14 | 0.3% |
| `test_legacy_v2_compiler` | 6 | 1.01 | 0.3% |
| `test_build_manifest` | 6 | 0.69 | 0.2% |
| `test_balance_gate` | 18 | 0.50 | 0.1% |
| `test_reset45_alpha_decks` | 5 | 0.40 | 0.1% |
| 7 other modules (`balance_diff`, `site_cards`, `balance_stats`, `content_io`, `deck_space`, `reset18_launch_coverage`, `event_aliases`) | 59 | 0.43 total | 0.1% |
| **Total** | **259** | **398.71** | |

Top 5 modules = **382.8 s (96.0%)**; the other 17 modules (158 tests) = **15.9 s (4.0%)**. Top slowest individual tests (s):

| Test | Time |
| --- | ---: |
| `test_content_compile.CompileBehaviorTests.test_check_detects_stale_edited_and_unexpected_output` | 27.93 |
| `test_content_lint.ContentLintRuleTests.test_banned_reserved_and_cut_vocabulary_terms` | 25.78 |
| `test_content_compile.CompileBehaviorTests.test_activated_component_cost_invalid_fixtures_rejected` | 22.26 |
| `test_content_compile.CompileBehaviorTests.test_determinism_idempotence_and_format_round_trip` | 17.53 |
| `test_content_lint.ContentLintRuleTests.test_names_ids_paths_and_card_types` | 15.47 |
| `test_content_lint.ContentLintRuleTests.test_component_cost_authoring_lint_bounds_and_text_alignment` | 14.93 |
| `test_card_new.CardNewTests.test_scaffold_all_kinds_and_card_types_compile_and_lint` | 13.62 |
| `test_content_compile.CompileBehaviorTests.test_compile_cli_defaults_to_compile_and_accepts_global_options` | 11.78 |
| `test_content_compile.CompileBehaviorTests.test_compile_errors_have_stable_codes` | 11.60 |
| `test_content_lint.ContentLintRuleTests.test_keyword_placement_and_param_bounds` | 9.95 |
| `test_content_lint.ContentLintRuleTests.test_card_and_ability_complexity_budget` | 9.77 |
| `test_content_compile.CompileBehaviorTests.test_single_card_compile_outputs_canonical_json` | 8.24 |
| `test_content_compile.CompileBehaviorTests.test_text_drift_is_detected_by_check_and_lint` | 8.01 |
| `test_content_lint.ContentLintRepositoryTests.test_repository_source_is_lint_clean_and_deterministic` | 7.84 |
| `test_keyword_templates.KeywordPipelineTests.test_parameter_validation_rejects_out_of_range_unknown_and_non_integer` | 7.50 |
| `test_card_new.CardNewTests.test_scaffold_card_compiles_and_lints_with_design_metadata` | 7.38 |

(Appendix A lists the slowest 30; the other 229 tests are each below 4.6 s.)

**Expensive patterns in `tools/tests/**`:**

- **Full-pool temp copies + full compiles per test.** `test_content_compile.copy_minimal_repo()` copies `data/schemas`, `data/content/effect-vocabulary.json`, `data/sim/card-cost-model.json`, and the whole `data/generations/gen-01/source` tree (65 cards, 10 leaders, 10 doctrines, 13 keywords, 2 tokens, 10 decks; ~0.20 s per copy), then each rule test compiles/lints the full pool (~1.9–2.0 s per compile/lint). Used by:
  - `test_content_compile.CompileBehaviorTests` (12 tests, all inherit `TempRepoCase.setUp` → `copy_minimal_repo`; several compile 2–6 times each).
  - `test_content_lint.ContentLintRuleTests` (19 tests, all inherit `LintFixtures.setUp` → `copy_minimal_repo`; each test calls `lint_source`/`main` once or repeatedly; the module contains **58** static `lint_source`/`content_lint.main` references and totals 157 s).
  - `test_keyword_templates.KeywordPipelineTests` (~7 tests, `setUp` copies and each test calls `compile()`).
  - `test_card_new.CardNewTests` (all 8 tests, `setUp` copies; `scaffold` re-reads every YAML file in `_existing_index`, then tests run full `content_lint.lint_source` + `content_compile.main(...compile)`, each recompiling the full 65-card pool).
- **Repeated repository-level checks.** Several tests re-run the same full-repository operations as the CLI gate:
  - `test_content_lint.ContentLintRepositoryTests.test_repository_source_is_lint_clean_and_deterministic`: `lint_source(REPO_ROOT)` **twice** + `content_lint.main(["--root", REPO_ROOT])` + `main([... "--all-statuses"])` = 4 full compiles/lints (7.84 s).
  - `test_content_lint.test_repository_source_auto_checks_complete_pool_and_cli_flag_works`: another full `ContentLinter(REPO_ROOT).run()`.
  - `test_content_compile.RepositorySourceTests.test_repository_source_compiles_and_compiled_output_is_current`: `compile_source(REPO_ROOT)` + `check_compiled_outputs` + `content_compile.main(["--check"])` (which compiles twice internally) + card loader = ~4 compiles (5.48 s).
  - `test_content_compile.test_repository_sample_cards_validate_schema_v2_and_cost_model`: `ContentValidator(REPO_ROOT)` + `compile_source(REPO_ROOT)` again.
  - `test_keyword_templates.test_compiled_keywords_and_sample_cards_validate_schema_v2`: `ContentValidator(REPO_ROOT)` + `compile_source(REPO_ROOT)` again.
  - `test_build_manifest`, `test_card_cost`, `test_site_cards`: call the same `--check` entry points as CLI steps 4–6 on `REPO_ROOT`.
  - `test_content_lint.test_lint_checks_compiled_outputs_when_present`: `compile_source` + `write_compiled_outputs` + two more `lint_source` calls (6.61 s).
- **Validator re-construction.** `test_validate_content` instantiates `ContentValidator(temp_root)` ~35–40 times (each init parses/compiles all v1+v2 JSON schemas, ~0.35 s) and copies `data/schemas` + `data/generations` (and often `formats`/`decks`) into a new temp dir per rejection test, then runs `validate_all()` (~0.4 s). Module total 30.3 s / 45 tests.
- **No subprocess spawning in Python tests** (only 1 static reference, in `test_deck_space`; all tool entry points are called in-process). The cost is repeated full compilation/validation and filesystem copies, amplified by Windows I/O.
- **Low-hanging duplicate inside `content_compile.py --check`:** `main()` calls `compile_source()` and then `content_lint.lint_source(root, generation, text_only=True)`, which constructs `ContentLinter` and calls `load_source_bundle()` **again** (microbenchmark: `load_source_bundle` 1.89–2.45 s, `compile_source` 1.98–2.03 s, `lint_source` 1.97–2.09 s, `content_compile.main --check` 3.77–3.94 s in-process vs a single compile ≈1.9 s). Every `--check` call in tests pays this too.

**Content API microbenchmark (in-process, warm, `403760d`):**

| Operation | Time |
| --- | ---: |
| `copy_minimal_repo(temp)` | 0.20 s (0.20–0.25) |
| `content_compile.load_source_bundle(REPO_ROOT)` | 1.89 s (1.89–2.45) |
| `content_compile.compile_source(REPO_ROOT)` | 1.98 s (1.98–2.03) |
| `content_lint.lint_source(REPO_ROOT)` | 1.97 s (1.97–2.09) |
| `content_lint.lint_source(REPO_ROOT, text_only=True)` | 1.82 s |
| `validate_content.ContentValidator(REPO_ROOT)` init | 0.33 s (0.33–0.38) |
| `ContentValidator.validate_all()` / `include_fixtures=True` | 0.38 s / 0.43–0.52 s |
| `vocabulary_registry.scan_engine` (all 132 `src/*.gd`) | 0.17 s; other scanners ≈0.00–0.01 s |
| `build_manifest.build_manifest(REPO_ROOT)` | 0.05–0.06 s |
| `card_cost --check` / `build_site_cards --check` (in-process) | 0.03–0.05 s / 0.02 s |
| `content_compile.main(["--check"])` (in-process) | 3.77–3.94 s (two bundle loads) |
| `content_lint.main([])` (in-process) | 1.90–2.24 s |
| `validate_content.main(["--fixtures"])` (in-process) | 1.00 s |

CLI invocations add roughly 1–1.5 s of interpreter start + imports on top of the in-process numbers (e.g. `validate_content --fixtures` CLI 2.54 s vs 1.00 s in-process; `content_lint` CLI 3.1–3.3 s vs 1.9–2.2 s). `compile_source` at ~2 s × ~160 compile-equivalents explains the 329 s spent in the three hottest modules.

### 2.4 Godot suite (`tests/run_tests.gd`, 104 files, 626 tests on `403760d`)

Instrumented per-file totals: **load 12.08 s + run 477.13 s = 489.74 s wall** (stock runner 455.67 s wall, 625 passed / 1 failed local stale-uid check). Stock `--import` 10.64 s, `ci_smoke.gd` 3.81 s.

By directory:

| Directory | Files | Tests | Run (s) | Script load (s) |
| --- | ---: | ---: | ---: | ---: |
| `tests/unit/sim` | 9 | 32 | **447.80** | 1.40 |
| `tests/unit/core` | 64 | 423 | 23.30 | 5.60 |
| `tests/integration/framework` | 1 | 7 | 2.40 | 0.00 |
| `tests/unit/architecture` | 8 | 15 | 1.50 | 0.10 |
| `tests/unit/ui` | 17 | 106 | 1.10 | 2.50 |
| `tests/unit/ai` | 3 | 33 | 1.00 | 2.40 |
| `tests/unit/framework` | 2 | 10 | 0.10 | 0.00 |
| **Total** | **104** | **626** | **477.13** | **12.08** |

Top files by total run time:

| File | Run (s) | Load (s) | Tests | Slowest test (s) |
| --- | ---: | ---: | ---: | --- |
| `tests/unit/sim/balance_suite_test.gd` | **375.5** | 0.1 | 5 | **`test_balance_suite_run_all_covers_factions_leaders_and_doctrines` 338.1** (other 4 tests: 37.4) |
| `tests/unit/sim/batch_runner_test.gd` | 20.1 | 0.0 | 5 | `test_batch_runner_batch_summary_is_reproducible` 7.3 |
| `tests/unit/sim/alpha_smoke_test.gd` | 18.7 | 0.3 | 3 | `test_bounded_alpha_smoke_starter_pairing_and_determinism` 12.9 |
| `tests/unit/core/fuzz_random_legal_test.gd` | 12.9 | 0.0 | 1 | `test_random_legal_action_fuzz_1000_games` 12.9 |
| `tests/unit/sim/deck_search_test.gd` | 11.2 | 0.5 | 7 | `test_search_driver_bounded_deterministic_and_flags_dominant_deck` 3.8 |
| `tests/unit/sim/deck_space_reset_test.gd` | 9.0 | 0.1 | 4 | `test_coalition_constraints_in_space_and_features` 6.5 |
| `tests/unit/sim/slice_smoke_test.gd` | 7.2 | 0.2 | 1 | `test_bounded_slice_smoke_harness_and_drills` 7.2 |
| `tests/unit/sim/scenario_probe_test.gd` | 5.1 | 0.1 | 5 | `test_scenario_probe_covers_compiled_dev_content_and_launch_coverage_manifest` 2.5 |
| `tests/integration/framework/run_tests_cli_test.gd` | 2.4 (in-process) | 0.0 | 7 | `test_filter_runs_only_the_matching_test` 0.4 (spawns 7 child Godot processes; standalone process wall 15.95 s because of load-all) |
| `tests/unit/core/alpha_dev_probe_test.gd` | 2.4 | 0.8 | 2 | `test_alpha_dev_scenario_probe_covers_all_85_entries_and_118_abilities` 2.3 |
| `tests/unit/core/scenario_probe_mechanics_test.gd` | 2.1 | 0.0 | 1 | `test_scenario_probe_records_new_core_mechanics` 2.1 |
| `tests/unit/ai/heuristic_bot_test.gd` | 1.0 | 0.1 | 20 | 0.7 |
| `tests/unit/sim/match_runner_test.gd` | 0.9 | 0.0 | 1 | 0.9 |
| `tests/unit/architecture/seeded_randomness_test.gd` | 0.7 | 0.0 | 1 | 0.7 |
| 90 more files | **7.8 combined** (load 9.7) | | 563 | all ≤0.5 s |

Distribution: **11 files >1 s run time total 466.7 s; the other 93 files (585 tests) total 10.4 s.** The single `balance_suite_test` test is **70.9%** of total run time; the top 10 tests are **82.9%**. Excluding `balance_suite_test.gd` entirely: 103 files, 621 tests, **run 101.6 s + load 12.0 s ≈ 114 s**. Excluding only the one 338 s test: run ≈139 s + load ≈151 s.

Why the one test is huge (`tests/unit/sim/balance_suite_test.gd` line ~470): it calls `BalanceSuite.run_all({"seed": 3, "bot": "random", "games_per_pairing": 1, "games_per_leader": 1, "games_per_doctrine": 1, "max_actions": 1500})` with **all 7 default formats** (`src/sim/balance_suite.gd` `FORMATS = ["1v1","2v2","3v3","ffa3","ffa4","ffa5","ffa6"]`). With `games_per_pairing=1` that is 25 (1v1) + 40 (leader matrix) + 40 (doctrine matrix) + 10 (2v2) + 10 (3v3) + 10 (ffa3) + 5 (ffa4) + 5 (ffa5) + 5 (ffa6) = **150 simulated matches** (avg ~2.2 s/game, random bot, up to 1500 actions). `run_all` accepts a `formats` option via `BalanceFormats.requested_formats(options)`; the test asks for the full default set. The release `balance-gate.yml` already exists as the deep, tag/release simulation gate.

Process/filter overhead (measured individually on the same host):

| Command | Wall |
| --- | ---: |
| `godot --version` | 0.12 s |
| `godot --headless --path . --import` | 10.64 s |
| `godot ... --script res://tools/ci_smoke.gd` | 3.81 s |
| runner `--dir res://tests/fixtures/runner/pass` (1 file, 2 trivial tests) | 0.34 s |
| runner `--dir res://tests/unit/framework` (2 files, 10 tests) | 0.45 s |
| runner `--dir res://tests/unit/ai` (3 files, 33 tests) | 4.04 s |
| runner `--filter res://tests/unit/ai/heuristic_bot_test.gd::` (20 tests; **loads all 104 files**) | **12.03 s** |
| first per-file profiling loop (each filtered single file ran 13–16 s) | 12.85–16.45 s |

Root cause: `tests/framework/test_runner.gd::run()` discovers all files and calls `_run_file(path)` for each; `_run_file()` does `load(path)` and `script.new()` to enumerate `test_*` methods, and **only then** checks `_filter` inside the method loop (lines 39–41, 91–118). So `--filter` narrows methods, not script loading. `--dir` narrows discovery (used above) and is currently the only fast scoping mechanism.

Duplicate ScenarioProbe runs: `ScenarioProbeScript.run_all({})` is called in 4 places on current `main`: `tests/unit/core/alpha_dev_probe_test.gd:878`, `tests/unit/core/scenario_probe_mechanics_test.gd:8`, and twice in `tests/unit/sim/scenario_probe_test.gd:14,112`. Measured combined cost of those files ≈9.6 s (~2.1–2.5 s per `run_all`, since each re-probes all 65 cards/10 Leaders/10 Doctrines/118 abilities).

Other notes:
- `tests/archive/gen-01-iteration-1/` has 7 files / 47 test functions; not in `DEFAULT_TEST_DIRS` (default dirs are `tests/unit`, `tests/integration`, `tests/regression`, `tests/e2e`; `regression`/`e2e` directories do not currently exist). Archived tests are still scanned by `gdformat`/`gdlint` because `GDSCRIPT_PATHS = ("src","tests","tools")`.
- `tests/integration/framework/run_tests_cli_test.gd` spawns 7 child Godot processes via `OS.execute`; standalone its process wall is 15.95 s (12 s script load + 7 tiny child runs), in-process body time 2.4 s. Fine in the full suite; avoid calling it from every focused run unnecessarily.
- The full suite ran in 455.67 s (stock) and 489.74 s (instrumented) on the shared host; `TESTING.md` now records a verified 26-minute full gate on a loaded host.

---

## 3. Root-cause analysis

### (a) Redundant / duplicated checks and recompilation

- **Within the gate:** `content_compile.py --check` compiles the YAML source (`compile_source` → `load_source_bundle`) and then calls `content_lint.lint_source(text_only=True)` which loads and compiles the same source **again** (measured 5.1–5.8 s warm CLI vs ~2.0 s for one compile). Then step 3 `content_lint.py` loads/compiles a third time. Net: 3 full source compiles per gate where 1 should suffice; bundle reuse inside `ContentLinter`/`lint_source` would save ~2 s per `--check` call and ~2 s in the lint step.
- **CLI gate vs Python tests:** steps 1–6 validate/compile/lint/check manifest/cost/site on the repository, and the Python suite re-runs the same repository-level operations inside tests (`test_validate_content` `validate_all(include_fixtures=True)` duplicates step 1; `test_content_lint` repository tests duplicate step 3 four times; `test_content_compile` repository tests duplicate step 2; `test_build_manifest`/`test_card_cost`/`test_site_cards` duplicate steps 4–6). Some tests add genuine determinism/contract assertions, so they should not simply be deleted — but they should share one compiled/validated snapshot per test session rather than recompiling per test.
- **Rule tests use the whole 65-card pool as a unit-test fixture.** `copy_minimal_repo` plus full `compile_source`/`lint_source` is executed by ~19 lint rule tests, 12 compiler tests, ~7 keyword pipeline tests and 8 scaffolder tests. At ~2 s per compile/lint + ~0.2 s copy, this is the dominant Python cost (96% of Python time in 5 modules).
- **`ScenarioProbe.run_all({})` runs 4 times in one Godot process** (twice in `scenario_probe_test.gd`), ~8–10 s total for identical input.
- **Scenario probe CLI not in `ci.py`** (good — it would duplicate those 4 runs), but `tools/ci_smoke.gd` and `tests/unit/core/live_reset_cutover_test.gd` both boot content/engine (cheap; 3.81 s + 0.3 s).
- **`tests/archive`** is formatted/linted in the required gate although its tests are opt-in only (3 files, small).

### (b) Slow test implementation

- **Single test `balance_suite_test...run_all` = 338.4 s (70.9% of Godot run time).** It is an integration/balance simulation inside the unit suite (150 matches, 7 formats, random bot up to 1500 actions), duplicating the purpose of `balance-gate.yml` (release profile) and `tools/balance_report.py`. This is the single biggest test-loop win available.
- **`--filter` loads every test script (~12 s) before filtering**, so focused Godot testing currently costs 12–16 s per invocation regardless of the test's own duration. A single test file's body is typically 0.1–1 s (93 files ≤1 s total 10.4 s; 585 tests). This blocks a fast inner loop and makes agents/CI re-run whole directories or the whole suite.
- **Python rule tests build and compile the full pool per test** (see above), and repeated `ContentValidator` construction re-parses all JSON schemas (~0.35 s × ~40), plus temp tree copies (`shutil.copytree`) on Windows.
- **Sequential gdtoolkit pass** over 264 files: 59–64 s each, single process, ~0.22 s/file + ~1 s startup; the two tools are independent and embarrassingly parallel.
- **Other sim tests** total ~100 s (batch_runner 20.1, alpha_smoke 18.7, fuzz 12.9, deck_search 11.2, deck_space_reset 9.0, slice_smoke 7.2, probes ~9.6); individually reasonable but they add up and should be shardable/deep-able.
- **Runner self-tests spawn 7 child Godot processes** (`run_tests_cli_test.gd`) to verify exit codes/filters; acceptable in the full suite (2.4 s body in-process) but a hidden cost in focused runs; with `--file` a developer will not need them.

### (c) Sequential orchestration / no parallelism

- `tools/ci.py` iterates `for name, command in steps: subprocess.run(...)` strictly sequentially and aborts at first failure. There is no `--jobs`, `--step`, `--fast`, `--since`, `--files`, `--shard`, or timing report.
- On this host: Python 399 s, Godot 456–490 s, format+lint 123 s, content checks ~6–18 s, import+smoke ~14.5 s. Nothing overlaps; sum ≈ 17 min (up to 26 min loaded). The dependency graph is almost entirely parallelizable: content checks, format, lint, Python tests and Godot import are mutually independent; Godot tests only require `--import` first; smoke is independent after import.
- CI runs everything in **one job/one step**, so GitHub cannot parallelize and wall time is the sum of all steps (269–414 s).

### (d) Over-broad default scope on every edit

- The only documented one-command workflow is the full gate. There is no impact mapping (changed file → relevant test files/modules/tools), no changed-files formatting/lint check, no focused Godot runner path (`--file`), and no documented tier policy. Agents/designers either run the full 17–26 min gate for a one-file edit or guess a narrow command; the safest guess is full.
- `TESTING.md` §3.1 lists useful focused commands (`unittest tools.tests.test_...`, `--filter ...`) but they are examples, not a tiered workflow; `--filter` remains slow due to load-all.

### (e) Repeated full gates + multi-agent contention

- The recent workflow shows many gates per day (30 completed CI runs; two full gate runs per merged PR: PR + post-merge main push — that part is policy).
- Locally, multiple agents share one working copy/machine. During this spike we observed 3–5 concurrent Godot processes and several full Python suites from other sessions. Loaded timings drifted: `content_compile --check` 11.8 s cold/loaded vs 5.1–5.8 s warm; Godot full 455.7 vs 489.7 s; `TESTING.md` itself documents 20–30 min gate times (verified 26 min) vs ~7–10 min cited earlier. A full gate takes longer than the 10-minute shell timeout, so agent tool calls get backgrounded/timed out and may be retried.
- No heavy-run coordination exists between worktrees/agents.

### (f) GitHub Actions efficiency

- One sequential job; setup overhead ~21–24 s per run is fine, but every check runs serially inside it. Cache of Godot binary and pip works (cache restore 3–7 s, install 2–4 s); no `.godot` cache needed at current import cost.
- Post-cutover main push gate jumped to **414 s** (438 s queue→done) from the earlier ~269–275 s; job timeout was raised 15 → 45 min. Even the cutover PR itself passed in 270 s, showing variance/latency headroom is thin.
- Docs-only PRs run the full code gate (247 s, 254 s, 412 s observed). No workflow-level path skip exists (and required checks cannot simply be path-filtered without staying pending).
- No duplicate branch-push + PR runs (push trigger is `main` only). `concurrency` cancels stale PR runs (good).
- `balance-gate.yml` is correctly isolated to releases/tags/dispatch; `pages.yml` is main-only.

---

## 4. Recommended target workflow

### 4.1 Tiers

| Tier | Name | When | What runs | Target wall (local Windows, loaded) |
| --- | --- | --- | --- | --- |
| **0** | Instant | While editing / before each commit | Changed `.gd`: `gdformat --check <files>` + `gdlint <files>`. Changed YAML source: `content_compile.py format --check`, `content_compile.py compile --card <id>`/`--check`, `content_lint.py --card <id>` (or `content_lint.py`). Changed test file: `run_tests.gd -- --file <path>` (new runner flag; `--dir <area>` until it exists). Changed Python tool: `py_compile` + `python -m unittest tools.tests.test_<module>` once refactored (or affected test id). | **<30 s** (typically 2–10 s) |
| **1** | Focused | Before commit / mid-task / after rebase of small change | `python tools/ci.py --since origin/main` (impact-mapped Python modules, Godot files/dirs, content checks; parallel). Add smoke/targeted UI tests when UI/boot touched. | **1–2 min** (Phase 1 target; Phase 0 ~2–3 min) |
| **2** | Full `quality-gate` | Once per coherent branch/PR after final rebase, before push/merge; CI on every PR/main | Unchanged full coverage: content checks + Python tests + gdformat + gdlint + Godot import + full Godot suite (slimmed balance test per decision) + smoke; parallelized locally and split into parallel CI jobs aggregated under the required `quality-gate` check. | **≤4 min** (goal; Phase 0) → **1.5–2.5 min** stretch after Phase 1; CI queue→green **≤5 min**, target 2–3 min |
| **3** | Deep / nightly / release | Scheduled nightly, manual dispatch, release tags | Full 7-format `BalanceSuite.run_all` simulation test; archive legacy suite (`--dir res://tests/archive/gen-01-iteration-1`, once status confirmed); deeper fuzz; full alpha screen (`tools/alpha_smoke.gd`); `balance_gate.py --profile release` (already tag/release); optional cross-platform smoke (Windows). | Minutes to tens of minutes; non-blocking for PRs; failures triaged next working session |

Rules of thumb:
- Tier 0 after every meaningful edit; Tier 1 before each commit; **exactly one** Tier 2 full gate per coherent branch/PR before pushing/merging (and only for commits that can affect code/content; skip re-running locally for docs-only or whitespace-only follow-ups once CI is known green — let CI verify).
- Never weaken Tier 2's required coverage to hit a time target. Move expensive simulation coverage to Tier 3 only with an explicit, documented decision (see §6).
- Once pushed, watch `gh pr checks --watch` / `gh run watch <id>` instead of repeating a local full gate; fix and push (CI reruns automatically). Use local full gate only when you need to reproduce a CI failure or validate before push.

### 4.2 Narrow scoped testing — impact mapper

Create a small stdlib-only, deterministic `tools/test_select.py` (also callable from `tools/ci.py --since/--files`) with an explicit, unit-tested rule table. Inputs: changed paths (`git diff --name-only <base>...HEAD` + `git diff --name-only` + untracked via `git status --porcelain`); output: sorted selection of content checks, Python modules/tests, Godot files/dirs, `docs_only` flag, `full` flag.

Conservative mapping (start here; refine with real data):

| Changed paths | Tier 0 | Tier 1 additions |
| --- | --- | --- |
| `docs/**/*.md`, root `*.md` (and no code/data/tools/tests/workflows) | none (optional markdown link check) | `docs_only=true`; locally no code tests; CI full unless docs-only fast path accepted |
| `src/core/**` | gdformat/gdlint changed files; Godot test file(s) referencing changed script | all `tests/unit/core` (~64 files, ~23 s run) + `tests/unit/architecture` (~1.5 s) + scenario probe tests if effect ops/triggers/registry touched; Godot smoke if boot/config touched |
| `src/ai/**` | gdformat/gdlint; affected AI test | `tests/unit/ai` (3 files, 1.0 s) + sim smoke (`slice_smoke_test`/`alpha_smoke_test` subset) |
| `src/sim/**` | gdformat/gdlint; affected sim test | `tests/unit/sim` (minus any nightly-only heavy tests) + Python `test_balance_*`/`test_deck_space` when outputs/tools touched |
| `src/ui/**`, `scenes/**` | gdformat/gdlint; affected UI test | `tests/unit/ui` (17 files, 1.1 s) + `slice_presentation_smoke_test` + smoke |
| `data/generations/gen-01/source/**` | `content_compile.py format --check`; `compile --card <id>` / `--check`; `content_lint.py --card <id>` | `content_compile --check`, `content_lint`, `validate_content --fixtures`, `build_manifest --check`, `card_cost --check`, `build_site_cards --check`; Python `test_content_compile`, `test_content_lint`, `test_keyword_templates`, `test_validate_content`, `test_color_constraints`, `test_card_cost`, `test_build_manifest`, `test_site_cards`, `test_reset45_alpha_decks`, `test_reset17b_tokens_counters`, `test_processed_reclaim`; Godot content/core tests (`tests/unit/core` content tests + `tests/unit/sim/scenario_probe_test.gd`, `alpha_dev_probe_test.gd`, `scenario_probe_mechanics_test.gd`) |
| `data/generations/gen-01/compiled/**`, live `data/generations/gen-01/*.json`, `data/decks/**`, `data/formats/**` | content checks as above | validate/manifest/cost/site + `tests/unit/core` content/deck tests + `tests/unit/sim` probe/deck tests |
| `data/schemas/**`, `data/content/effect-vocabulary.json`, `data/sim/card-cost-model.json` | `validate_content --fixtures` | all content Python modules + `test_vocabulary_drift`, `test_content_contracts`; Godot content/architecture/probe tests |
| `tools/*.py` | `python -m py_compile <file>`; targeted `python -m unittest tools.tests.test_<module>` if cheap | static mapping of tool → Python test modules (e.g. `content_compile.py` → `test_content_compile`, `test_content_lint`, `test_card_new`, `test_keyword_templates`, `test_validate_content`, `test_color_constraints`) + affected content checks; Godot tests if tool output consumed |
| `tools/tests/test_x.py` | — | `python -m unittest tools.tests.test_x -v` |
| `tests/unit/<area>/<file>_test.gd` | `run_tests.gd -- --file res://tests/unit/<area>/<file>_test.gd` | same file (or `--dir` area if test shares changed fixture) |
| `tests/framework/**`, `tests/run_tests.gd`, `tools/ci.py`, `.github/workflows/**`, `project.godot` | — | **force full Tier 2** |
| `site/**`, `site/cards.html` | `build_site_cards.py --check` | + `test_site_cards` |
| `tests/archive/**`, `archive/**` | none in PR loop | opt-in archive suite only (Tier 3) |
| unknown path | — | **force full Tier 2** |

Selection caveats: Godot tests preload engine scripts explicitly (`const X = preload("res://src/...")`, 370 preload lines across test files), so path-level dependency edges can be computed from `preload("res://src/...")` references plus area rules; when a changed script has no matched test or a shared fixture changed, fall back to the area (`tests/unit/<area>`) or full Godot suite. The selector never skips the required PR gate — it only chooses what a developer/agent runs locally before pushing. Add `tools/tests/test_test_select.py` with fixture path lists covering every rule and the "unknown → full" fallback, and include it in the Python suite.

### 4.3 Parallelization design (local `tools/ci.py`)

Add a small step registry and DAG to `tools/ci.py` while keeping the no-argument invocation equal to today's full gate (all 12 steps, same commands, exit 0 only if all pass):

```text
python tools/ci.py                              # full Tier 2 gate (CI parity), parallel by default
python tools/ci.py --fast [--staged|--since REF] # Tier 0 changed-files checks (<30 s)
python tools/ci.py --since origin/main          # Tier 1 impact-mapped selection
python tools/ci.py --files a.gd,data/...        # explicit selection
python tools/ci.py --step content python        # run selected steps only; --step all default; --list-steps
python tools/ci.py --step import godot smoke    # CI Godot job
python tools/ci.py --jobs 4                     # parallel workers (default: min(4, cpu//2))
python tools/ci.py --shard 1/3 --step godot     # deterministic shard for CI matrix / local
python tools/ci.py --timings-json PATH          # per-step durations (temp/ignored artifact)
```

Execution DAG inside a full local run:

- **Stage A (all parallel, read-only on repo):**
  - content checks group: steps 1–6 (can also be collapsed into one Python process to share imports/bundle; see §4.5);
  - Python test shards (N workers over modules or test IDs; deterministic grouping);
  - `gdformat --check` shards and `gdlint` shards (split file list into K contiguous deterministic chunks; both tools run concurrently);
  - Godot `--import` (writes only `.godot/`, safe alongside Python tools).
- **Stage B (after import succeeds):**
  - Godot test shards (`run_tests.gd --shard i/n`) + `ci_smoke.gd` (read-only test processes; if same-`.godot` concurrency proves flaky, run shards in per-shard project copies).
- Print a timing summary table at the end (`step, shard, exit, seconds`) and replay captured stdout/stderr only for failed steps/short summaries.

Safety rules:
- Do not run mutating commands (`content_compile.py compile`, `--import`) concurrently with a process that might read the files they write. The gate only runs `--check` variants, so content steps are read-only. `--import` must complete before any Godot test/smoke process starts.
- Avoid two Godot processes writing `.godot/` simultaneously (e.g., never two `--import`s). After import, headless test runs are read-only in our observation, but verify `git status --ignored`/mtime before enabling same-project sharding; safe fallback is a temp copy of the project (~9 MB of source/data/tests/tools + `.godot`, cheap) per shard, or sequential shards if a host is small.
- Parallel workers should default conservatively on shared machines (`--jobs 2` for Godot/Python mix; document that CI has dedicated runners). On 12 logical CPUs, 4 workers is fine when only one agent runs; coordinate via the heavy-run lock (§4.6).
- Python sharding: start by partitioning whole modules with a static weight hint (measured table in this report; update from `--timings-json`). Before refactor, the best possible module shard wall is max(157 s, 133 s, rest) ≈ 160 s; after refactor each module is ~5–25 s and module sharding is enough. If finer sharding is needed, assign test IDs (the heavy modules' top tests/classes are separate) to workers; `run_tests_cli_test`/determinism tests unaffected.
- Godot sharding: add `--shard i/n` (1-based, deterministic index over sorted discovered file list; better, bin-pack with a committed timing weights file so the 11 heavy files are spread) to `tests/run_tests.gd` + `test_runner.gd`. Each shard prints `SUMMARY`; orchestrator requires every shard exit 0 and non-empty selection (runner already errors on zero tests matched).
- Runner `--file <res://path>` (repeatable): skip discovery and load only named files; filtered single-file runs drop from 12–16 s to ~0.5–2 s (engine boot ~0.3 s + one script load ~0.1–0.5 s + body). Also add `--exclude`/`--dir`-based scoping if useful.
- `--fast` collection: use `git status --porcelain`/`git diff` to pick changed files; for `.gd`, call `gdformat/gdlint` once with the file list (both in parallel); for YAML source, run format/compile/lint checks; for changed Python tool, run targeted unittest if its module is fast or just `py_compile`; skip everything unrelated. Print explicitly what was deferred to Tier 2.

### 4.4 GitHub Actions split + aggregate `quality-gate`

Preserve the required check context name `quality-gate` on every PR. Do **not** put a workflow-level `paths:` filter on `ci.yml` (a skipped workflow leaves a required check pending). Instead split into independent jobs and make a tiny aggregate job named `quality-gate` depend on them:

```yaml
name: CI
on:
  push: { branches: [main] }
  pull_request: { branches: [main] }
  workflow_dispatch:
permissions:
  contents: read
concurrency:
  group: ci-${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

jobs:
  changes:                      # optional Phase 2 (docs-only fast path); omit to keep full gate always
    runs-on: ubuntu-latest
    outputs:
      docs_only: ${{ steps.filter.outputs.docs_only }}
    steps:
      - uses: actions/checkout@v7.0.1
      - id: filter
        uses: dorny/paths-filter@v3
        with:
          predicate-quantifier: 'every'   # true only if EVERY changed file matches the allowlist
          filters: |
            docs_only:
              - 'docs/**/*.md'
              - '*.md'

  content:
    needs: changes
    if: always() && needs.changes.outputs.docs_only != 'true'
    runs-on: ubuntu-latest
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@v7.0.1
      - uses: actions/setup-python@v7.1.0
        with: { python-version: "3.13", cache: pip, cache-dependency-path: tools/requirements-dev.txt }
      - run: python -m pip install --disable-pip-version-check -r tools/requirements-dev.txt
      - run: python tools/ci.py --step content --timings-json "$RUNNER_TEMP/content-timings.json"

  python:
    needs: changes
    if: always() && needs.changes.outputs.docs_only != 'true'
    runs-on: ubuntu-latest
    timeout-minutes: 25
    strategy:
      fail-fast: false
      matrix: { shard: [1, 2] }     # optional; drop matrix until Python modules are shardable (~<30 s each)
    steps:
      - uses: actions/checkout@v7.0.1
      - uses: actions/setup-python@v7.1.0
        with: { python-version: "3.13", cache: pip, cache-dependency-path: tools/requirements-dev.txt }
      - run: python -m pip install --disable-pip-version-check -r tools/requirements-dev.txt
      - run: python tools/ci.py --step python --shard ${{ matrix.shard }}/2

  lint-format:
    needs: changes
    if: always() && needs.changes.outputs.docs_only != 'true'
    runs-on: ubuntu-latest
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@v7.0.1
      - uses: actions/setup-python@v7.1.0
        with: { python-version: "3.13", cache: pip, cache-dependency-path: tools/requirements-dev.txt }
      - run: python -m pip install --disable-pip-version-check -r tools/requirements-dev.txt
      - run: python tools/ci.py --step format lint --jobs 4

  godot:
    needs: changes
    if: always() && needs.changes.outputs.docs_only != 'true'
    runs-on: ubuntu-latest
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@v7.0.1
      - uses: actions/setup-python@v7.1.0
        with: { python-version: "3.13", cache: pip, cache-dependency-path: tools/requirements-dev.txt }
      - run: python -m pip install --disable-pip-version-check -r tools/requirements-dev.txt
      # Existing Godot 4.8 cache step (same path/key as current ci.yml: ~/.cache/iron-charter/
      # Godot_v4.8-stable_linux.x86_64, key = godot-4.8-stable-linux-x86_64-<full SHA-512 from ci.yml>)
      # plus the existing download+verify-if-cache-miss step.
      - run: |
          chmod +x "$HOME/.cache/iron-charter/Godot_v4.8-stable_linux.x86_64"
          echo "GODOT_BIN=$HOME/.cache/iron-charter/Godot_v4.8-stable_linux.x86_64" >> "$GITHUB_ENV"
      - run: python tools/ci.py --step import godot smoke --jobs 2

  quality-gate:
    name: quality-gate
    needs: [changes, content, python, lint-format, godot]
    if: always()
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - name: Require all gate jobs to succeed
        env:
          NEEDS: ${{ toJSON(needs) }}
        run: |
          python - <<'PY'
          import json, os, sys
          needs = json.loads(os.environ["NEEDS"])
          # The `changes` job only exists if the optional docs-only fast path is enabled.
          if "changes" in needs and needs["changes"]["result"] != "success":
              print("changes job failed:", needs["changes"]["result"]); sys.exit(1)
          docs_only = "changes" in needs and needs["changes"].get("outputs", {}).get("docs_only") == "true"
          bad = []
          for name, data in needs.items():
              if name == "changes":
                  continue
              if data["result"] == "success":
                  continue
              if docs_only and data["result"] == "skipped":
                  continue
              bad.append((name, data["result"]))
          if bad:
              print("Quality gate failed:", bad); sys.exit(1)
          print("Quality gate passed:", {k: v["result"] for k, v in needs.items()})
          PY
```

Notes:
- If the optional `changes`/docs-only job is not adopted, remove it and the `if:` conditions; every job always runs and `quality-gate` requires all four to be `success`. Simpler Phase 0 version: 4 jobs + aggregate only.
- `needs.<job>.outputs` is available on the `quality-gate` job via `toJSON(needs)` (the `changes` job output is included under `needs.changes.outputs`), so the aggregate needs no extra inputs.
- Keep the aggregate job's displayed `name: quality-gate` (same as today's required check context). Do not use `continue-on-error`. GitHub counts a skipped dependent job as not-successful, so the aggregate must run with `if: always()` and explicitly fail for every non-success except the deliberate docs-only skips.
- **Caching:** pip cache and Godot binary cache already work; don't cache `.godot` initially (import is 10.6 s loaded Windows; likely smaller on Linux). If Godot import shows up >10 s in the `godot` job, add `actions/cache` keyed on `hashFiles('project.godot', 'data/**', 'src/**', 'tests/**')` after measuring.
- **Cost:** repository is public → standard GitHub-hosted runners have no billing minute cost; parallel jobs use more concurrent slots (limit 20 on free plans) and each pays ~20–24 s setup. For a private repo this would multiply runner-minutes (e.g., 4 jobs × ~2.5 min = 10 runner-min vs 1 × ~4.5 min), still cheap for the wall-time win.
- **Expected wall time (estimate):** before refactor, `godot` job (with balance test still in) and `python` job dominate; after trimming the balance test and Python refactor, `godot` ~1.5–2 min pre-trim / ~45–75 s post-trim; `python` ~2–3 min unsharded pre-refactor / ~45–90 s post-refactor (or ~30–50 s with 2 shards); `lint-format` ~30–60 s Linux with parallel shards; `content` ~10–15 s; setup ~20 s; aggregate ~5 s. **Queue→green target: ~2–3 min** (from median 247 s, max 438 s).
- **Docs-only fast path (optional):** with the `changes` job and a conservative allowlist (`docs/**/*.md`, root `*.md` only, nothing under `data/`, `src/`, `tools/`, `tests/`, `.github/`, `site/`), docs-only PRs skip code jobs (→ ~30 s) and `quality-gate` passes via the explicit skipped-job rule. This is a gate-policy change → needs designer sign-off (§6).
- **Keep one run per PR commit:** do not add `push` for all branches. `cancel-in-progress: true` stays for PR refs; optionally avoid cancelling main runs (`cancel-in-progress: ${{ github.ref != 'refs/heads/main' }}`) if rapid merges matter.

### 4.5 Dedupe / hotspot consolidation targets

| # | Target | Evidence / current cost | Proposed change | Expected saving | Effort / risk |
| --- | --- | --- | --- | --- | --- |
| D1 | `balance_suite_test...run_all` in PR suite | 338.4 s = 70.9% of Godot run time; 150 matches, 7 formats | In PR test run a slim contract subset (e.g., `formats: ["2v2","ffa3"]`, 20 matches, ~20–30 s estimate) or verify `run_all` structure with `games_per_pairing: 0` + one small format; keep a separate full 7-format `run_all` test in the nightly/deep workflow and release `balance-gate`. Keep all-format pod planning asserted in `test_balance_formats_cover_all_team_compositions_and_parse_options` (already fast). | **−300 to −338 s local Godot; Godot suite 456–490 s → ~115–150 s** | S / low–medium (coverage moved, not lost; nightly required) |
| D2 | Python rule tests compile the whole pool per test | `test_content_lint` 156.9 s / 21 tests, `test_content_compile` 133.5 s / 17, `test_card_new` 38.4 s / 8, `test_keyword_templates` 23.7 s / 10; compile/lint ≈2 s each; `copy_minimal_repo` 0.2 s | Add a tiny synthetic source fixture (e.g., 1–5 cards, 1–2 keywords, minimal tokens/leader/doctrine as needed, already partly present via `sample_unit`/`write_pool_cards`); rule tests use that (compiles in ~0.05–0.2 s). Keep a small set of repository snapshot tests using the real 65-card pool once per session (module/class `setUpClass` cached `bundle`, `lint_result`, `validate_all` result). | **Python suite 398.7 s → ~50–80 s sequential; with sharding ~25–35 s wall** | M–L / medium (must preserve assertions; keep repo-level pool-shape/65-card tests) |
| D3 | `content_compile --check` double bundle load | Step 5.1–5.8 s vs ~2.0 s compile; every test call pays 2 loads | Allow `ContentLinter(..., bundle=bundle)` / `lint_source(..., bundle=bundle)`; pass the already-compiled `bundle` from `content_compile.main --check`. Optionally add `content_check` combined runner (single bundle for compile check + full lint + cost/manifest/site). | Step **≈5.5 s → ~3 s**; ~2 s per `--check` call across tests; content group ~12 s → ~6–8 s | S / low |
| D4 | Repository checks duplicated between CLI and Python tests | CLI steps 1–6 ≈ 6–18 s; repository tests in `test_content_lint`/`test_content_compile`/`test_validate_content`/`test_build_manifest`/`test_card_cost`/`test_site_cards` ≈ 25–35 s | Share a session-scoped cached repository bundle/validation (`setUpClass` or helper) so deterministic/contract tests run once against one snapshot; keep all distinct assertions (determinism = run twice on cached inputs; drift tests use temp copies). Do not delete repository-level contract assertions. | **~25–35 s** Python saving; reduces duplicate compile calls by ~20–30 | M / low–medium |
| D5 | Temp-copy-per-test & validator rebuild in `test_validate_content` | 30.3 s / 45 tests; ~40 `ContentValidator` inits × 0.33 s + ~30 tree copies | Build temp repo once per class or copy only mutated files; reuse validator when root unchanged (ContentValidator caches schemas per process keyed by schema dir). | ~15–20 s | S–M / low |
| D6 | `ScenarioProbe.run_all` repeated 4× | ~8–10 s in Godot suite (~2.1–2.5 s each) | Cache result in a test helper/static for identical `{}` options within one Godot process, or merge assertions in `scenario_probe_test.gd` (currently calls twice) and share; probe stays deterministic/read-only. | **~6–7 s** | S / low |
| D7 | `gdformat`/`gdlint` sequential whole tree | 59.2 s + 63.8 s = 123 s / 264 files | Split file list into K deterministic chunks and run both tools concurrently (`--jobs`); skip `tests/archive/**` in default gate if archive suite is nightly-only (verify policy). | **123 s sequential → ~16–25 s wall** | S / low |
| D8 | Filtered Godot runs load all 104 scripts | 12–16 s per filtered invocation vs 0.3–4 s narrow `--dir` | Add `--file` (repeatable) and `--shard i/n` to runner; only load selected files. Add `--timings` per-file output. | Single-file test **12–16 s → ~0.5–2 s**; enables Tier 0/1 and Godot sharding | S / low |
| D9 | Slow secondary sim tests (if Godot job still >target after D1) | batch_runner 20.1 s, alpha_smoke 18.7 s, fuzz 12.9 s, deck_search 11.2 s, deck_space_reset 9.0 s, slice_smoke 7.2 s | Keep bounded variants in PR; move full fuzz 1000 games / deep deck search / full alpha screen to nightly or shard `tests/unit/sim` across 2 runners; verify they still complete quickly on Linux CI. | 20–60 s local, optional | S–M / low–medium |
| D10 | `tests/archive` in format/lint pass | 7 files / 47 tests; opt-in only | Exclude `tests/archive/**` from default gdformat/gdlint (run in nightly/archive job) or keep (small). | tiny (~1–2 s) | S / low |

### 4.6 Developer / agent workflow rules

1. **Use `tools/ci.py --fast` (Tier 0)** while editing and before each commit; keep it under 30 s. Format/lint only changed `.gd`; scope YAML checks to changed content; use `--file`/`--dir` for the one affected Godot test file.
2. **Use `--since origin/main` (Tier 1)** before pushing a branch. Parallel workers handle affected Python modules, Godot files/dirs and content checks; target 1–2 min.
3. **One full local Tier 2 gate per coherent branch/PR**, after final rebase, before opening/merging the PR. Do not re-run the full gate for every WIP commit, docs-only edits, or after a CI-only failure fix if you can verify the failing step narrowly (run that step + impacted tests, then push and let CI run the full aggregate).
4. **Prefer remote CI as the authoritative full gate** once a PR exists: push, watch `gh pr checks --watch` (or `gh run watch`), and fix failures with targeted local runs. Avoid duplicating a 3-minute local full gate with an immediate 4–7-minute remote run unless you need local reproductions.
5. **Batch coherent changes / merges**: each merged PR costs two CI gate runs (PR + main push). Bundling related docs/test/content commits reduces queue wait; docs-only PRs can wait for the optional docs-only fast path.
6. **Multi-agent / worktree etiquette (important):** only one full Tier 2 gate (and ideally only one heavy Godot suite/balance run) per physical machine at a time. Use a simple lock file (e.g., `%TEMP%\iron-charter-heavy.lock` created atomically by `tools/ci.py` for full runs, or a shared queue/designated integrator agent) and run Tier 0/1 in parallel freely. Avoid running full gates simultaneously in multiple worktrees; they only compete for CPU/disk and inflate each other's runtime (observed 3–5 concurrent Godot processes and load-induced 2× swings). Keep `--jobs` conservative when another heavy job is running.
7. **Never bypass** the required `quality-gate` check or delete/weaken tests to make a local run pass. Do not add silent skips; if any test tier/skip mechanism is ever introduced, skipped tests must be reported separately and not counted as passed (`TESTING.md` §4 already says this).
8. **Pre-commit hook (optional):** a tracked `.githooks/pre-commit` (installed via `git config core.hooksPath .githooks`) calling `python tools/ci.py --fast --staged`; keep bypassable with `--no-verify` for emergencies, since CI remains authoritative.

### 4.7 Expected combined timeline (estimates, loaded Windows host)

| State | Content checks | Format + lint | Python tests | Godot import + suite + smoke | Full gate wall |
| --- | ---: | ---: | ---: | ---: | ---: |
| Today (sequential) | ~6–18 s | 123 s | 399 s | 10.6 + 456–490 + 3.8 s | **~17 min** (20–30 min loaded per `TESTING.md`) |
| Phase 0 (D1 + D7/D8 + parallel `ci.py` + module sharding without Python refactor) | parallel, hidden | ~16–25 s each, hidden | module shards → ~160 s wall (bound by `test_content_lint`) | import 10.6 s + ~115–150 s suite + 3.8 s | **~2.8–3.5 min** (Python-shard-bound) |
| Phase 0 + D3/D4 partial | hidden | hidden | ~130–150 s | ~130–165 s | **~2.5–3 min** |
| Phase 1 (D1–D8 + Python refactor/sharding + Godot sharding) | ~6–8 s | ~16–25 s | ~25–35 s wall | ~60–90 s with 2–3 shards | **~1.5–2 min** |
| CI (parallel jobs, pre-refactor, D1) | job ~10–15 s + setup | ~30–45 s + setup | job 2–3 min pre-refactor; ~45–90 s post | job ~1.5–2 min pre-trim; ~45–75 s post | **queue→green target ≤3 min** (today median 247 s, max 438 s) |

Speedup summary vs today: local full gate **~17 min → ~2–3 min** (≈6–8×), Python suite **399 s → ~30–60 s** (≈7–12×), Godot suite **456–490 s → ~60–150 s** (≈4–7×), filtered single Godot file **12–16 s → <2 s**, format+lint wall **123 s → ~20 s**, CI queue→done **median 247 s → ~2–3 min** (modest wall gain but much less variance and headroom).

---

## 5. Implementation roadmap

### Phase 0 — quick wins (target: ~1–2 days, mostly S)

| WP | Change | Files | Effort | Risk | Payoff |
| --- | --- | --- | --- | --- | --- |
| P0.1 | **Slim/move the full-format `BalanceSuite.run_all` test.** PR test uses a reduced format subset (e.g., `"formats": ["2v2","ffa3"]`, verify game/team/FFA assertions) + add fast contract assertions for `BalanceFormats.requested_formats({})` covering all 7 formats; keep the full 7-format run as a dedicated test (tagged/manifest or separate script) run nightly/release. | `tests/unit/sim/balance_suite_test.gd`; new `tests/deep/` or explicit `--dir` script; `.github/workflows/nightly.yml` | S | Low–Med | Godot −300–338 s local; biggest single win |
| P0.2 | **Runner scoping + sharding + timings.** Add `--file <res://...>` (repeatable), `--shard i/n`, `--timings` to `tests/run_tests.gd` / `tests/framework/test_runner.gd`; skip loading unselected files; update runner CLI tests for new args/usage/exit 2. | `tests/run_tests.gd`, `tests/framework/test_runner.gd`, `tests/integration/framework/run_tests_cli_test.gd` | S–M | Low | Filtered single file 12–16 s → ~0.5–2 s; enables Tier 0/1 + sharding |
| P0.3 | **Refactor `tools/ci.py` into a step registry + parallel DAG.** Add `--step`, `--list-steps`, `--fast`, `--since`, `--files`, `--jobs`, `--shard`, `--timings-json`; keep no-arg output semantics (all steps, exit 1 on any failure); parallelize content/lint/format/Python/import, then Godot shards/smoke; per-step timing summary. | `tools/ci.py` (new helper functions; no new deps) | M | Low–Med | Full gate sum → max; enables tiers |
| P0.4 | **Parallel gdformat/gdlint shards.** Chunk `src tests tools` file list deterministically; run both tools concurrently with `--jobs`; optionally exclude `tests/archive/**`. | `tools/ci.py` (or small helper) | S | Low | 123 s → ~16–25 s wall |
| P0.5 | **CI split jobs + aggregate `quality-gate`.** `content`, `python`, `lint-format`, `godot`, aggregate `quality-gate`; keep required check name; keep caches; no workflow-level paths filter. | `.github/workflows/ci.yml` | S–M | Low | CI queue→green ~2–3 min; removes 45-min-timeout risk |
| P0.6 | **Bundle reuse in `content_compile --check`.** Add optional `bundle` to `ContentLinter`/`lint_source`; pass compiled bundle in `content_compile.main --check`; add test that `--check` compiles once (or assert no extra load). | `tools/content_lint.py`, `tools/content_compile.py`, tests | S | Low | Step 5.5 s → ~3 s; every `--check` call saves ~2 s |
| P0.7 | **Python module/class sharding in `tools/ci.py --jobs`.** Weighted groups launching `python -m unittest tools.tests.test_x` (and, to beat the 157 s bound without waiting for P1.1, split `test_content_lint` by class: `ContentLintRepositoryTests` vs `ContentLintRuleTests`, and `test_content_compile` into `RepositorySourceTests` vs `CompileBehaviorTests`); capture and replay output on failure; deterministic ordering. | `tools/ci.py` | S–M | Low–Med | Python wall 399 s → ~160 s by module, ~70–90 s with class split, before P1.1 |
| P0.8 | **Docs: tier workflow + timings + commands.** Update `TESTING.md` §3/§9 and `AGENTS.md` working style with tiers, required-check policy, multi-agent heavy-run rule. | `TESTING.md`, `AGENTS.md`, maybe `docs/design-reset/...` | S | Low | Adoption; prevents repeat full gates |
| P0.9 | **ScenarioProbe test cache.** Cache `run_all({})` in a small test helper (or merge the two `scenario_probe_test.gd` calls). | `tests/unit/core/alpha_dev_probe_test.gd`, `tests/unit/core/scenario_probe_mechanics_test.gd`, `tests/unit/sim/scenario_probe_test.gd`, new helper | S | Low | ~6–7 s |

### Phase 1 — hotspot test refactor (target: ~2–4 days, M/L)

| WP | Change | Files | Effort | Risk | Payoff |
| --- | --- | --- | --- | --- | --- |
| P1.1 | **Small synthetic repo fixture for content rule tests.** Add `minimal_repo()`/`tiny_source_tree()` helper (or shrink `copy_minimal_repo` for non-pool tests) with only needed cards/keywords/tokens for rule scenarios; keep full-pool repository tests separate. Migrate `ContentLintRuleTests`, `CompileBehaviorTests`, `CardNewTests`, `KeywordPipelineTests`. | `tools/tests/test_content_compile.py`, `test_content_lint.py`, `test_card_new.py`, `test_keyword_templates.py`, new shared helper module | L | Medium | Python 399 s → ~60–90 s (biggest Python win) |
| P1.2 | **Repository snapshot session fixture.** One `setUpClass`/module-level cached compile + lint + validate snapshot on `REPO_ROOT` shared by repository-level tests; keep determinism by calling twice on cached inputs/temp copies only for drift tests. | `tools/tests/test_content_lint.py`, `test_content_compile.py`, `test_validate_content.py`, `test_build_manifest.py`, `test_card_cost.py`, `test_site_cards.py`, `test_keyword_templates.py` | M | Medium | ~25–35 s; removes duplicate reprocessing |
| P1.3 | **`test_validate_content` hygiene.** Reuse temp repo per class; cache schema validators per schema root (class-level) or reduce copies. | `tools/tests/test_validate_content.py`, optionally `tools/validate_content.py` | M | Low | ~15–20 s |
| P1.4 | **Godot sim test scoping/sharding weights.** After P0.1, check Godot suite wall (~115–150 s local); if CI/Godot job > target, move full fuzz/deep deck search/alpha screen variants to nightly or shard `sim` (11 heavy files) using runner shard + timing weights (commit a small `tests/test_timings.json` or compute round-robin). Keep bounded smoke tests in PR. | `tests/unit/sim/*`, `tests/unit/core/fuzz_random_legal_test.gd`, `tools/ci.py` weights | M | Low–Med | Godot wall ~60–90 s with shards; <90 s PR suite |
| P1.5 | **Local heavy-run coordination.** Add temp-dir lock in `tools/ci.py` for Tier 2 (`--no-lock` escape hatch), document multi-agent etiquette; maybe `--jobs` auto-caps when lock/busy detected. | `tools/ci.py`, docs | S | Low | Stabilizes local timings; stops contention |
| P1.6 | **Godot same-project shard safety test + fallback copies.** Verify concurrent read-only shards against one `.godot`; if unsafe, implement temp project copy per shard (or `git worktree` copy) in `ci.py`; CI matrix uses isolated checkouts anyway. | `tools/ci.py` | S–M | Med | Enables safe local sharding |

### Phase 2 — workflow/deep gates (target: ~1–2 days, S/M)

| WP | Change | Files | Effort | Risk | Payoff |
| --- | --- | --- | --- | --- | --- |
| P2.1 | **Nightly/deep workflow.** `schedule` (e.g., daily 06:00 UTC) + `workflow_dispatch` + optionally release tags: full 7-format `BalanceSuite.run_all` test, archive legacy suite (`--dir res://tests/archive/gen-01-iteration-1`), full fuzz/alpha screen if moved, `balance_gate.py --profile release` link, artifact upload. Does not replace required PR gate. | `.github/workflows/nightly.yml` | S–M | Low | Restores deep coverage without PR cost; catches balance/sim drift |
| P2.2 | **Docs-only fast path in CI (optional).** Add `changes` job (strict allowlist) + aggregate skipped-job rule; unit-test/verify aggregate logic with simulated `needs` results; document in `TESTING.md`. | `.github/workflows/ci.yml`, `TESTING.md` | S–M | Medium (gate policy) | Docs-only PRs 247–412 s → ~30 s; removes wasted full gates |
| P2.3 | **Collapse content CLI steps into one process (optional).** `tools/ci.py --step content` loads one YAML bundle and runs compile check + full lint + validate + manifest/cost/site in-process, preserving CLI exit semantics; keep standalone CLIs for humans. | `tools/ci.py` or new `tools/content_check.py`, tests | M | Low–Med | Content group ~12–18 s → ~6–8 s; fewer interpreter startups |
| P2.4 | **Python test-ID sharding / CI matrix tuning.** After P1.1, module sharding suffices; measure Linux job times from first split run and enable 2-shard matrix only if `python` job is the critical path. Tune `--jobs` defaults from real timing runs. | `.github/workflows/ci.yml`, `tools/ci.py` | S | Low | CI ~2–2.5 min floor |
| P2.5 | **Quality/timing telemetry.** `--timings-json` artifacts in CI (non-blocking warning if full gate exceeds e.g. 5 min; never fail on timing), periodic refresh of weight/timing table; document baseline in `TESTING.md` / this report updated. | `tools/ci.py`, workflows, docs | S | Low | Prevents regression back to slow loops |

Sequencing notes: P0.1, P0.2, P0.4, P0.5 are independent and can land in separate PRs immediately; P0.3 depends on P0.2 only for `--shard` plumbing inside Godot step; P0.6 small and independent; P1.1/P1.2 should land together to avoid double churn in the same test files; P2.1 should land before or together with P0.1 so full 7-format coverage has a scheduled home; P2.2 is optional and designer-gated.

---

## 6. Open decisions and risks (with recommended defaults)

| # | Decision / risk | Why it matters | Recommendation / default |
| --- | --- | --- | --- |
| 1 | **Move full 7-format `BalanceSuite.run_all` out of the required PR gate** | 338 s = 70.9% of Godot suite; release `balance-gate.yml` and nightly can own the heavy run, but PR gate loses a broad random-bot simulation smoke unless replaced | **Approve** slim PR contract test (2v2 + FFA3 subset) + mandatory nightly full 7-format test; release tag keeps `balance_gate --profile release`. Flag as designer-visible decision. If not approved, keep it but shard it into its own optional non-blocking job / nightly only with designer OK. |
| 2 | **Python content-test fixture refactor** | Large diff across 5 test modules; must not lose full-pool/pool-shape/compiled-output coverage | **Approve** small synthetic fixtures for rule tests plus one cached full-pool snapshot per session; keep explicit repository tests asserting 65 cards/flag counts, compiled-output currentness, manifest determinism, and CLI exit codes. Reviewer should verify test names/assertion counts before/after; no tests deleted. |
| 3 | **Required check shape (`quality-gate`)** | Branch protection requires a check named `quality-gate`; workflow-level path filters or renamed jobs break it | Keep single required check `quality-gate` implemented as aggregate job (`if: always()`, checks all `needs` = success). Do not rename; do not use `continue-on-error`; no workflow-level `paths:`. Test aggregate behavior with a deliberately failing dummy/dry-run before merge. |
| 4 | **Docs-only CI fast path** | Saves 4–7 min on docs PRs (several observed), but skipped code jobs could hide a misclassified change | **Default: defer (Phase 2) and keep full gate on all PRs** until designer agrees. If adopted, allowlist only `docs/**/*.md` and root `*.md`; any other file → full gate; aggregate accepts `skipped` only when `docs_only == true`; run mandatory docs link check in docs job. |
| 5 | **Nightly/deep cadence and ownership** | Moved simulations (full balance suite, archive, full fuzz/alpha screen) must actually run and be triaged | Nightly at a fixed UTC time + `workflow_dispatch` + release tags; upload reports/artifacts; failures triaged next working session; add note in `TESTING.md` §9. Confirm archive suite is expected green on current fixtures before making it blocking. |
| 6 | **Archive/legacy tests** | 7 files/47 tests archived, opt-in; `gdformat`/`gdlint` still scan them; `.gd.uid` test shows stale local artifacts can fail locally | Keep `tests/archive/gen-01-iteration-1` out of default pytest/unittest/Godot runs (already true via `DEFAULT_TEST_DIRS`); exclude `tests/archive/**` from default `gdformat`/`gdlint` or keep (small) and include in nightly; do not delete regression tests permanently—archive suite remains runnable by explicit `--dir`. |
| 7 | **Sharding pitfalls** | Determinism of assignment; per-shard setup (Godot boot ~0.3 s, package imports ~1 s); same-project `.godot` races; empty shard handling; failure attribution; total CPU not reduced | Add `--shard i/n` over sorted files; require every shard exit 0 and non-empty selection; aggregate fails if any shard fails; start with module-level Python sharding and simple round-robin Godot sharding; add balance via committed timing weights only after measurements; validate same-project Godot concurrency or use temp copies; never silently treat a skipped/failed shard as pass. |
| 8 | **Cache invalidation** | Stale Godot/pip/content caches could hide regressions or break builds | Keep pinned Godot binary cache keyed by SHA-512 + pip cache keyed on `tools/requirements-dev.txt`; do not cache generated compiled content; don't add `.godot` cache until measured need; any in-process content cache must be session-scoped and keyed by root/source hash, never persisted across runs. |
| 9 | **Concurrency/cancellation in CI** | `cancel-in-progress: true` per ref cancels stale PR runs (desired) but rapid back-to-back main merges could cancel an in-progress main verification | Keep cancel for PRs; consider `cancel-in-progress: ${{ github.ref != 'refs/heads/main' }}` (or accept rare skipped main verification and rely on next merge/PR); document. |
| 10 | **Not hiding regressions / gate trust** | Speedups (slimmed tests, docs-only skips, sharding) can mask failures; agents under time pressure may skip checks | Required PR gate still runs full content checks + full Python suite + full Godot suite (minus only designer-approved moved simulation) + format/lint + smoke on every PR; nightly deep workflow + release balance gate; never lower assertion counts; every bug keeps a default-suite regression test; aggregate requires all jobs; timing targets are warnings, never pass criteria. |
| 11 | **Shared-host flakiness / real-time assumptions** | Timings varied 20–400% with load; tests are headless/deterministic but child-process CLI tests and heavy sims can slow under contention; Windows temp copies are slower than Linux | Treat local numbers as loaded-host upper bounds; measure Linux CI after split for targets; keep `--jobs` conservative; add heavy-run lock; don't add wall-clock assertions to tests; CI timeouts 15–30 min per split job (current 45 min single job was raised due to load); never fail tests on timing. |
| 12 | **Windows vs Linux divergence** | Local Windows full gate ~17–26 min vs Linux CI gate 270–438 s; developers may over-optimize for one platform | Design tiers/parallelism generically; validate split CI job timings on Linux before locking target SLOs; keep cross-platform smoke (Windows) optional in Tier 3 if desired. |

---

## Appendix A — Python suite detail (`403760d`, instrumented, 398.71 s, 259 tests, 0 failures)

Top 30 individual tests by time (s); remaining 229 tests are below these and total ~remaining of 398.71 s:

| # | Test | Time |
| ---: | --- | ---: |
| 1 | `test_content_compile.CompileBehaviorTests.test_check_detects_stale_edited_and_unexpected_output` | 27.93 |
| 2 | `test_content_lint.ContentLintRuleTests.test_banned_reserved_and_cut_vocabulary_terms` | 25.78 |
| 3 | `test_content_compile.CompileBehaviorTests.test_activated_component_cost_invalid_fixtures_rejected` | 22.26 |
| 4 | `test_content_compile.CompileBehaviorTests.test_determinism_idempotence_and_format_round_trip` | 17.53 |
| 5 | `test_content_lint.ContentLintRuleTests.test_names_ids_paths_and_card_types` | 15.47 |
| 6 | `test_content_lint.ContentLintRuleTests.test_component_cost_authoring_lint_bounds_and_text_alignment` | 14.93 |
| 7 | `test_card_new.CardNewTests.test_scaffold_all_kinds_and_card_types_compile_and_lint` | 13.62 |
| 8 | `test_content_compile.CompileBehaviorTests.test_compile_cli_defaults_to_compile_and_accepts_global_options` | 11.78 |
| 9 | `test_content_compile.CompileBehaviorTests.test_compile_errors_have_stable_codes` | 11.60 |
| 10 | `test_content_lint.ContentLintRuleTests.test_keyword_placement_and_param_bounds` | 9.95 |
| 11 | `test_content_lint.ContentLintRuleTests.test_card_and_ability_complexity_budget` | 9.77 |
| 12 | `test_content_compile.CompileBehaviorTests.test_single_card_compile_outputs_canonical_json` | 8.24 |
| 13 | `test_content_compile.CompileBehaviorTests.test_text_drift_is_detected_by_check_and_lint` | 8.01 |
| 14 | `test_content_lint.ContentLintRepositoryTests.test_repository_source_is_lint_clean_and_deterministic` | 7.84 |
| 15 | `test_content_lint.ContentLintRuleTests.test_keyword_count_caps_pair_approval_and_faction_cap` | 7.54 |
| 16 | `test_keyword_templates.KeywordPipelineTests.test_parameter_validation_rejects_out_of_range_unknown_and_non_integer` | 7.50 |
| 17 | `test_card_new.CardNewTests.test_scaffold_card_compiles_and_lints_with_design_metadata` | 7.38 |
| 18 | `test_content_lint.ContentLintRuleTests.test_lint_checks_compiled_outputs_when_present` | 6.61 |
| 19 | `test_content_lint.ContentLintRuleTests.test_token_counter_status_allow_lists` | 6.56 |
| 20 | `test_content_lint.ContentLintRuleTests.test_banned_legacy_and_reserved_keywords_and_vocabulary` | 6.50 |
| 21 | `test_content_lint.ContentLintRuleTests.test_life_loss_and_damage_op_alignment` | 6.30 |
| 22 | `test_content_lint.ContentLintRuleTests.test_cli_card_filter_and_failure_exit_codes` | 6.24 |
| 23 | `test_content_lint.ContentLintRuleTests.test_keyword_text_and_cost_phrase_mismatch_codes` | 6.17 |
| 24 | `test_card_new.CardNewTests.test_dual_faction_scaffold_uses_dual_id_and_folder` | 6.17 |
| 25 | `test_content_compile.RepositorySourceTests.test_repository_source_compiles_and_compiled_output_is_current` | 5.48 |
| 26 | `test_content_compile.CompileBehaviorTests.test_activated_component_cost_authoring_and_text_generation` | 5.44 |
| 27 | `test_reset17b_tokens_counters.Reset17BDataTests.test_compiler_accepts_counter_ops_and_token_flags` | 5.09 |
| 28 | `test_card_new.CardNewTests.test_duplicate_ids_and_names_are_rejected` | 4.90 |
| 29 | `test_content_lint.ContentLintRuleTests.test_text_only_mode_skips_structural_rules_but_keeps_text_drift` | 4.80 |
| 30 | `test_content_lint.ContentLintRuleTests.test_each_opponent_on_per_attack_trigger_rejected` | 4.58 |

Full module timings are in §2.3. Note test counts changed by cutover slightly (`test_validate_content` 45 tests vs 44 pre-cutover; 259 total vs 258 pre-cutover).

## Appendix B — Godot per-file detail (`403760d`, single-process instrumented runner, 626 tests, 489.74 s wall)

Rows with >0.4 s run time (all other 84 files are ≤0.4 s each; 93 files ≤1 s total 10.36 s):

| File | Tests | Load (s) | Run (s) | Slowest test (s) |
| --- | ---: | ---: | ---: | --- |
| `unit/sim/balance_suite_test.gd` | 5 | 0.1 | 375.5 | 338.1 |
| `unit/sim/batch_runner_test.gd` | 5 | 0.0 | 20.1 | 7.3 |
| `unit/sim/alpha_smoke_test.gd` | 3 | 0.3 | 18.7 | 12.9 |
| `unit/core/fuzz_random_legal_test.gd` | 1 | 0.0 | 12.9 | 12.9 |
| `unit/sim/deck_search_test.gd` | 7 | 0.5 | 11.2 | 3.8 |
| `unit/sim/deck_space_reset_test.gd` | 4 | 0.1 | 9.0 | 6.5 |
| `unit/sim/slice_smoke_test.gd` | 1 | 0.2 | 7.2 | 7.2 |
| `unit/sim/scenario_probe_test.gd` | 5 | 0.1 | 5.1 | 2.5 |
| `integration/framework/run_tests_cli_test.gd` | 7 | 0.0 | 2.4 | 0.4 |
| `unit/core/alpha_dev_probe_test.gd` | 2 | 0.8 | 2.4 | 2.3 |
| `unit/core/scenario_probe_mechanics_test.gd` | 1 | 0.0 | 2.1 | 2.1 |
| `unit/ai/heuristic_bot_test.gd` | 20 | 0.1 | 1.0 | 0.7 |
| `unit/sim/match_runner_test.gd` | 1 | 0.0 | 0.9 | 0.9 |
| `unit/architecture/seeded_randomness_test.gd` | 1 | 0.0 | 0.7 | 0.7 |
| `unit/ui/setup_view_test.gd` | 6 | 0.1 | 0.4 | 0.1 |
| `unit/core/content_hash_replay_test.gd` | 3 | 0.1 | 0.4 | 0.2 |
| `unit/core/content_pipeline_test.gd` | 8 | 0.1 | 0.4 | 0.1 |
| `unit/architecture/retired_stubs_test.gd` | 2 | 0.0 | 0.4 | 0.4 |
| 86 other files | 544 | 9.5 | 6.2 | ≤0.35 each |

Aggregates: load 12.08 s + run 477.13 s; 11 files >1 s total 466.7 s; 93 files ≤1 s total 10.4 s; excluding `balance_suite_test.gd` (whole file) run = 101.6 s; top test = 338.1 s = 70.9% of run; top 10 tests = 395.4 s = 82.9%; clean standalone re-run of the balance test = 338.43 s (loads all 104 scripts ~12 s + test ~326 s).

Per-directory totals: `unit/sim` 447.8 s run; `unit/core` 23.3 s; `integration/framework` 2.4 s; `unit/architecture` 1.5 s; `unit/ui` 1.1 s; `unit/ai` 1.0 s; `unit/framework` 0.1 s.

Runner/process baseline measurements: `--import` 10.64 s; `ci_smoke.gd` 3.81 s; `runner --dir tests/fixtures/runner/pass` 0.34 s; `--dir tests/unit/framework` 0.45 s; `--dir tests/unit/ai` 4.04 s; `--filter res://tests/unit/ai/heuristic_bot_test.gd::` 12.03 s (loads all 104 scripts).

## Appendix C — reproduction commands (read-only / temp outputs only)

```powershell
# Toolchain
$env:GODOT_BIN = '<path>\Godot_v4.8-stable_win64_console.exe'   # Godot 4.8
python --version                                                # 3.13.9

# Individual Python gate steps (timed with Measure-Command / Stopwatch)
python tools/validate_content.py --fixtures
python tools/content_compile.py --check
python tools/content_lint.py
python tools/build_manifest.py --check
python tools/card_cost.py --check
python tools/build_site_cards.py --check
gdformat --check src tests tools
gdlint src tests tools
python -m unittest discover -s tools/tests -v

# Godot steps
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tools/ci_smoke.gd
# Fast scoping today:
godot --headless --path . --script res://tests/run_tests.gd -- --dir res://tests/unit/ai
# Slow filter today (loads all scripts):
godot --headless --path . --script res://tests/run_tests.gd -- --filter res://tests/unit/ai/heuristic_bot_test.gd::
# Single balance hotspot:
godot --headless --path . --script res://tests/run_tests.gd -- --filter balance_suite_test.gd::test_balance_suite_run_all_covers_factions_leaders_and_doctrines

# CI run data
gh run list --workflow CI --limit 30 --json databaseId,headBranch,event,status,conclusion,createdAt,updatedAt
gh run view <run-id> --json jobs
```

Profiling helpers used (temporary, outside the repo, under `%TEMP%\opencode\ic_profile\`): `profile_unittest.py` (per-module/per-test timing), `microbench.py` (in-process API timing), `profile_runner.gd` (single-process per-file Godot timing), `profile_godot.ps1` (step/per-process timing). The raw CSVs/logs are ephemeral and not committed.

## Appendix D — Post-cutover changes affecting this report

- `tools/ci.py`: 12 steps now (legacy_v2_compiler `--check` removed); 626 GDScript tests over 104 active files; 259 Python tests over 22 modules; 65 live cards / 10 Leaders / 10 Doctrines / 13 keywords / 2 tokens / 4 tiers / 2 formats / 10 decks; 7 legacy test files (47 tests) archived under `tests/archive/gen-01-iteration-1/` and excluded from default discovery; `gdformat`/`gdlint` scan 264 `.gd` files.
- `.github/workflows/ci.yml`: `timeout-minutes` raised 15 → 45; still one sequential `quality-gate` job running `python tools/ci.py`.
- `TESTING.md` §9.1: now states "allow ~20-30 minutes locally depending on host load; the verified cutover run took ~26 minutes on a loaded host: Python suites ~6.6 minutes, plus compile/format/lint/import, the 626-test GDScript suite, and smoke check" and job timeout 45 minutes.
- The full 7-format balance simulation test and the other sim/probe tests in `tests/unit/sim` are the post-cutover shape of the Godot suite; this report's data is from that state.
