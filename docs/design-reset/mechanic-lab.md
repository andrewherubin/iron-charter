# Mechanic Lab Lane & Scorecard (WP0.1 + WP0.2)

**Status:** Implemented lab tooling (**Implementation choice** owned by the coding agent; opt-in/dev-only). Lab content, formats, decks, scorecard thresholds, and telemetry fields are **not** live `gen-01` content or live CI balance gates. Advisory thresholds are **Proposed** defaults sourced from `docs/design-reset/core-mechanics-critique.md` and the `WP0.1`/`WP0.2` sections of `docs/design-reset/engine-capability-catalog.md`; treat them as triage signals only until designer review.

**Snapshot:** `main` at `403760d` (reset alpha cutover; `GAME_RULES.md` v0.2, rules version `0.2-reset`). Live `gen-01` source, compiled bundles, manifest, formats, decks, site, hashes, and tests are unchanged.

---

## 1. Purpose and isolation guarantees

The lab lane gives prototype mechanics (content YAML -> compile -> lint -> probe -> active bot -> lab decks -> deterministic simulation -> scorecard) a home that **never perturbs live playtest content**:

- Lab content lives under `data/lab/` (generation id `lab-01`), not `data/generations/gen-01/`.
- `ContentDB.load_content("gen-01")` / `ContentDB.load_dev_content("gen-01")` never read `data/lab/`. Lab content is loaded only through the explicit `ContentDB.load_lab_content("lab-01")` path used by lab tools/tests.
- Live validation (`tools/validate_content.py`), manifest (`tools/build_manifest.py`), card-cost, site generation, and live lint/compile all target `gen-01` only. `data/generations/gen-01/**` is byte-identical before and after lab changes.
- Lab items use `status: experimental` (or `draft`); lab content is never `accepted`, never part of the live manifest active pool, and never enters live decks/formats.
- Lab IDs are namespaced (`lab_gov_u_notary`, `lab_mil_l_captain`, `lab_gov_d_ledger`, etc.). The lab lint profile allows `lab_*` ids without live faction-prefix/path conventions while still enforcing banned/reserved vocabulary, schema/vocabulary allow-lists, text alignment, complexity, and token/status/counter rules.
- Lab formats/decks are separate files (`data/lab/formats/*.json`, `data/lab/source/decks/*.yaml` -> `data/lab/compiled/dev/decks/*.json`); live `data/formats/` and `data/decks/` are untouched.
- CI runs `python tools/mechanic_lab.py check` (fast compile staleness check + lab lint profile; no Godot); lab simulations/probes remain opt-in commands, not live balance gates.

## 2. Directory layout

```text
data/lab/
  source/
    set.yaml                    # generation lab-01; policy statuses experimental/draft only
    cards/<faction>/lab_*.yaml  # lab prototype cards (same source schema/compiler conventions)
    leaders/lab_*.yaml
    doctrines/lab_*.yaml
    keywords/*.yaml             # shared/template copies for lab-only use (never in live registry)
    tokens/*.yaml               # token profiles needed by lab cards
    decks/lab_*.yaml            # lab deck fixtures (format: lab_skirmish)
  compiled/
    runtime/                    # deterministic compiled lab bundle (experimental statuses)
    dev/                        # deterministic compiled lab dev bundle (loaded by lab harness)
    manifest.json               # lab manifest (source hash, content hash, counts)
    design-index.json           # design metadata incl. design.mechanics tags
  formats/
    lab_skirmish.json           # lab-only small format (20 cards, 20 life, 4-card hand)
src/sim/
  mechanic_lab.gd               # lab probe + bounded seeded sim harness (class MechanicLab)
  mechanic_scorecard.gd         # deterministic scorecard + mechanic-fire telemetry (class MechanicScorecard)
tools/
  mechanic_lab.py               # CLI: compile / lint / check / probe / sim / report
  mechanic_lab.gd               # Godot entrypoint invoked by the CLI
tests/unit/sim/mechanic_lab_test.gd
tools/tests/test_mechanic_lab.py
```

Initial lab fixtures deliberately use only existing launch vocabulary (Muster, Assess, Warrant, Vigil, Breakthrough, Mobilize, activated abilities, token creation, Debt/Ward, Directives) so the lane itself is proven before new primitives are prototyped. `design.mechanics` (new optional `design` field in `data/schemas/source/common.schema.json`) carries mechanic tags such as `lab_debt_tax`; the compiler copies it into `design-index.json` and `ContentDB.load_lab_content` exposes `mechanics_by_card` for scorecard correlation. All definition ids (cards, leaders, doctrines, decks, formats) are lab-namespaced; shared launch keyword/token ids (`muster`, `citizen_token`, etc.) are copied into the isolated lab bundle only.

## 3. CLI workflow

Use the repository venv Python and set `GODOT_BIN` when Godot 4.8 is not on `PATH` (see `CONTRIBUTING.md`).

```bash
# Compile lab YAML -> data/lab/compiled/** (deterministic; commits with the branch)
python tools/mechanic_lab.py compile
python tools/mechanic_lab.py compile --check     # fails on stale/edited compiled output

# Lab lint profile + lab format/deck schema & semantics checks
python tools/mechanic_lab.py lint

# Fast gate used in tools/ci.py (compile --check + lint; no Godot)
python tools/mechanic_lab.py check

# Deterministic lab probes: every lab card/Leader/Doctrine/ability exercised once
python tools/mechanic_lab.py probe --out reports/lab/probe.json

# Bounded seeded lab simulation + scorecard JSON (reports/ is gitignored; do not commit outputs)
python tools/mechanic_lab.py sim --games 12 --seed 20261228 --out reports/lab/sim.json
python tools/mechanic_lab.py sim --games 18 --seed 7 --verify-determinism --out reports/lab/sim.json

# Human-readable scorecard summary from a fresh sim or an existing JSON
python tools/mechanic_lab.py report --in reports/lab/sim.json
python tools/mechanic_lab.py report --games 12 --seed 20261228

# Ablation policy variants (same seeds; deterministic)
python tools/mechanic_lab.py sim --games 12 --seed 20261228 \
  --bot-options optional_pay=always,attack_policy=always_attack,block_policy=always_block \
  --out reports/lab/sim_ablate.json
```

Direct compiler/lint invocations also work because the compiler maps `lab-*` generation ids to `data/lab/`:

```bash
python tools/content_compile.py --generation lab-01 compile
python tools/content_compile.py --generation lab-01 format          # canonicalize lab YAML
python tools/content_compile.py --generation lab-01 format --check
python tools/content_lint.py --generation lab-01 --lab
```

`sim` and `report` write JSON only when `--out` is given (otherwise the JSON is temporary); both always print a human-readable summary. Output is deterministic for the same command/seed/content: repeated runs are byte-identical (no timestamps or wall-clock fields in the JSON).

## 4. Adding, prototyping, promoting, and archiving lab content

1. **Add a prototype item** under `data/lab/source/` using the same YAML source shapes and schemas as `gen-01/source/`:
   - `status: experimental` (or `draft`), `set: lab`, `id: lab_...` for cards/leaders/doctrines/decks.
   - Add `design.mechanics: [lab_<mechanic_id>]` tags to every definition whose fire/activity should be correlated by the scorecard. Tags are free-form snake_case ids; keep them stable across iterations so runs are comparable.
   - Cards/Leaders reference keywords defined in the lab bundle; copy a launch keyword template (status `experimental`) or add a lab-only keyword template with an id such as `lab_my_keyword`. Lab-only keyword ids do not enter the live registry; anything using unknown ops/events/statuses/counters or reserved/banned names still fails lab lint or schema validation until a registry/schema entry exists.
   - Tokens used by lab cards must exist in `data/lab/source/tokens/` (launch token ids can be copied as-is; lab-only token ids must be `lab_*_token`).
2. **Compile:** `python tools/mechanic_lab.py compile` (or `content_compile.py --generation lab-01 compile`). Commit deterministic `data/lab/compiled/**` changes with the source change; `compile --check` enforces staleness. `format` canonicalizes YAML.
3. **Lint:** `python tools/mechanic_lab.py lint` runs the lab profile (`ContentLinter(..., profile="lab")`): pool-shape/count/kinds/tier/keyword-cross-exemplar targets are exempted (a few prototypes do not have to satisfy `gen-01`'s 65-70 card, 13-14/faction, tier-share, cross-exemplar targets), while banned/reserved vocabulary, unknown/legacy/reserved ops/events/conditions, status/counter/token allow-lists, text-to-op/cost alignment, complexity caps, duplicate names, and lab format/deck schema & semantics remain enforced. Passing `--pool-shape` explicitly re-enables pool-shape checks.
4. **Probe:** `python tools/mechanic_lab.py probe` runs `ScenarioProbe` machinery against the lab dev bundle (`MechanicLab.run_probe`), exercises every lab card, Leader, Doctrine, and ability (including keyword-expanded abilities), and reports `coverage.all_covered`. A missing ability probe is a failure. New engine primitives that add new effect ops/trigger events/decision kinds may need probe support in `src/sim/scenario_probe*.gd` (the same requirement as live content).
5. **Simulate + score:** `python tools/mechanic_lab.py sim ...` loads the lab content and lab decks only, runs the requested number of seeded games through `BatchRunner`/`MatchSetup`/`DeckValidation` (the same validated action protocol as human/network play), and emits per-game records + an aggregated scorecard. Default scheduling cycles ordered lab deck pairings (mirrors and cross-pairings), alternates `first_player_seat = game_index % 2`, and uses `seed = seed_base + game_index`; both are recorded in `meta.schedule`.
6. **Evaluate:** review the human summary and JSON (`scorecard.metrics`, `scorecard.mechanics`, `scorecard.advisory`). Use ablation runs with the same `--seed`/`--games` to check decision sensitivity. Tiny samples and a single heuristic bot are directional only; run human micro-playtests before accepting a mechanic.
7. **Promote:** only after designer selection (Phase 3) copy/re-author the accepted YAML into `data/generations/gen-01/source/` (or next generation) following live conventions (`status: accepted`, live faction-prefixed ids, live keywords/tokens/registry entries, pool targets, probes, tests). Lab entries stay in `data/lab/` as regression fixtures unless explicitly archived (`status: archived` in lab source, then recompile).
8. **Archive/retire:** set lab source `status: archived` (compiler records it in `archived_ids` and excludes it from pools) or remove the prototype and recompile; keep the compiled bundle in sync with `compile --check`.

### Dropping in new engine primitives from in-flight branches

When a primitive branch lands (e.g., Doctrine passive/triggered abilities, capability flags/evasion/must-block, continuous static effects, data-defined counters/statuses, dynamic values/cost modifiers), add lab prototypes only after the engine/schema/registry/lint/probe support is on the branch base:

- New capabilities/ops/events must exist in the relevant schema (`data/schemas/source/*`, `data/schemas/schema-v2/*`), the closed vocabulary registry, the compiler/normalizer/renderer, lint allow-lists, and scenario probe support. Lab lint intentionally uses the same closed-vocabulary rules as live content, so it will reject a lab card whose primitive is not implemented in those surfaces (this is the drift guard, not a bug).
- New lab-only keywords/templates stay out of `data/content/effect-vocabulary.json` unless/until the designer approves them for `launch` vocabulary (D-EC12: `lab` registry status first, `launch` only at Phase 3/4). Until a registry status exists for new primitives, code them as ordinary abilities (`static`/`triggered`/`activated` with existing ability kinds) rather than new keyword defs.
- Add `design.mechanics` tags and (optionally) lab-only tokens/keywords; run `compile`, `lint`, `probe`, `sim`, and ablation variants. Do not edit `gen-01` or live hashes while prototyping.

## 5. Scorecard metrics

Per-game records are computed by `MechanicScorecard.from_match_result` from `BatchRunner.run_match` output (`telemetry: true`, `option_telemetry: true`, `include_event_log: true`); aggregates are computed by `MechanicScorecard.aggregate`. Existing `BalanceMetrics`/`TelemetryTracker` definitions are reused for board/turn/prompt metrics; additive scorecard fields fill the gaps without changing existing telemetry behavior.

### 5.1 Pacing and outcomes

| Metric | Definition |
| --- | --- |
| `turns` (`mean`/`median`/`p90`/`min`/`max`) | Final `turn_number` per game (player-turns in 1v1; matches the initial-screen turn convention). |
| `player_turns` | Sum of `seat_telemetry[*].turns_taken` from `BalanceMetrics`. |
| `deck_out_share` / `deck_out_games` | Games with an `empty_deck`/`empty_deck_draw` elimination. |
| `end_reasons`, `seat_end_reasons` | Counts of match/seat end reasons. |
| `draw_games` | Draw games. |
| `first_elimination_round_mean` / `_games` | Mean of `first_elimination_round` (from `TelemetryTracker`) across games with an elimination. |
| `board_units_by_turn_start_mean`, `peak_board_units_mean/max`, `units_on_battlefield_at_turn5_mean` | From `TelemetryTracker` board snapshots. |

### 5.2 Anti-stall and passivity

| Metric | Definition |
| --- | --- |
| `stalled_turn_share` | `stalled_turns / turns_after_turn4` pooled across games. **Stalled turn** = a player-turn after turn 4 with zero attackers declared (existing `BalanceMetrics`/`TelemetryTracker` definition; unchanged). |
| `turns_without_attack_share` | `turns_without_attack / player_turns` pooled. |
| `turns_after_turn4`, `stalled_turns`, `turns_without_attack` | Raw counts backing the shares. |

### 5.3 Economy, combat, and interaction

| Metric | Definition |
| --- | --- |
| `units_deployed_per_player_game` | Total `units_deployed / (games × seats)`; `processed_per_own_turn = processed_count / player_turns`. |
| `attacks_declared`, `attacker_count`, `attacks_per_game`, `attackers_per_game` | From `BalanceMetrics` counters (`attackers_declared`, `attacker_count`) and game count. |
| `blocks_assigned`, `blocks_per_game` | From `BalanceMetrics` counter (`blockers_assigned`). |
| `blocks` analysis | Per block assignment observed in public events between `blockers_assigned` and `combat_resolved`: `buckets` classify `blocker_died_attacker_survived` (**chump block**), `both_died` (trade), `attacker_died_blocker_survived` (attacker kill), `neither_died`. `chump_block_share = chump_blocks / block_assignments`; `blocker_death_share`, `attacker_death_share` pool the relevant buckets; `attacker_leaked_blocks` counts blocked attackers that still dealt combat damage to the defending player (e.g., Breakthrough), and `blocked_no_player_damage_blocks` is the remainder. "Died" means a destruction event in that combat window with `source_reason == "lethal"`; effect kills during the block window are not counted. |
| `combat_damage_to_player`, `effect_damage_to_player`, `life_lost`, `player_damage_total` | From `BalanceMetrics`; `*_share` = source / total opponent life lost (combat + effect + life loss). |
| `life_lost_by_cause` | Source attribution from `TelemetryTracker`. |
| `tokens_created`, `tokens_per_player_game` | Total tokens created / `(games × seats)`. |

### 5.4 Decisions, prompts, and legal options

| Metric | Definition |
| --- | --- |
| `prompts_per_player_turn`, `decisions_per_player_turn`, `prompts_by_kind`, `decisions_by_kind` | Existing `BalanceMetrics` prompt/decision telemetry (prompts emitted by `decision_requested` and pending/combat windows; decisions from accepted `answer_decision`/combat actions). |
| `legal_actions_mean/max`, `legal_actions_histogram` | At every bot decision point, count legal actions for the acting seat (excluding `concede`); aggregate total/mean/max. Captured only when `option_telemetry: true` is passed to `BatchRunner.run_match` (no rule effect; default behavior unchanged). Combat declaration combo actions can dominate the peak, so this is a scale guardrail rather than an average decision count. |
| `development_turns`, `development_turns_ge2_distinct`, `development_turns_ge2_share` | Per own Development-phase turn (active seat, no pending canonical decision), take the maximum number of **distinct legal Development action types** (excluding `end_phase` and `concede`) across decision points in that turn; share of turns with ≥2 distinct actions (the critique's "process vs deploy vs play vs activate" decision-density signal). |
| `development_options_mean/max`, `development_options_histogram` | Per own Development-phase turn, maximum legal-action count (including `end_phase`) across decision points. |

### 5.5 Mechanic-fire telemetry

Extracted from the public event log (`MechanicScorecard._analyze_mechanic_fire`) and aggregated across games:

- `activated_by_source`: `"definition_id#ability_index" -> count` from `ability_activated`.
- `triggered_by_source`: `"definition_id#ability_index" -> count` from `ability_trigger_resolved`.
- `operations_resolved`: `card_id -> count` from `operation_resolved`.
- `doctrines_activated`: `doctrine_id -> count` from `doctrine_activated`.
- `keywords_fired`: `keyword_id -> count` for fired abilities whose compiled ability metadata carries `keyword_id` (keyword-expanded abilities).
- `keywords_played`: `keyword_id -> count` when a card/Leader with that keyword reference is played (`card_played`).
- `ops_resolved`: `op -> count` for each effect op contained in an ability/operation/doctrine that fired (from compiled ability metadata; AST node op names such as `may` are included as authored).
- `counter_added`, `counter_removed`, `counter_moved`: `counter_id -> total amount` from counter events (Debt, Ward, Command, Leverage, `+1/+1`, etc.).
- `status_added`, `status_removed`: `status_id -> count` (e.g., `pinned`).
- `event_counts`: all event types counted; `trigger_events`: counts restricted to the 46 triggerable launch events (excluding log/telemetry events).
- `by_tag`: per `design.mechanics` tag aggregated across games: `cards` (definition ids carrying the tag), `fires` (tag activity events: card played + activated/triggered ability + operation resolved + doctrine activated attributed to tagged definitions), `fires_per_game`, `games_with_fire`, `fire_rate` (`games_with_fire / games`). Tags with `fires == 0` flag a dead/unseen mechanic; `fire_rate < 0.5` warns low exposure.

Telemetry is extracted from public events and compiled content metadata only; no hidden zones, deck orders, opponent hand identities, or full state are used. The lab harness passes only `PlayerView` + legal actions to bots (same path as live `BatchRunner`).

## 6. Advisory thresholds

`MechanicScorecard.evaluate_flags` returns `advisory.status` (`pass` < `warn` < `screen`) and a `checks` list. These are **Proposed advisory defaults** from `core-mechanics-critique.md` / `engine-capability-catalog.md` §5.3; they are printed and stored in JSON but never fail CI or block live content.

| Check | Pass | Warn | Screen | Source / note |
| --- | --- | --- | --- | --- |
| `stalled_turn_share` | ≤ 0.20 | > 0.20 | > 0.35 | Critique/roadmap target ≤20%, review >35% (after turn 4). |
| `turns_mean` | 10.0–16.0 | >16 or <10 | >18 | Roadmap standard target 12–14; review >18 (mean 10 lower bound is a soft lab floor for tiny 20-card fixtures; treat as advisory). |
| `deck_out_share` | ≤ 0.05 | — | > 0.05 | Critique hard screen >5% deck-outs. |
| `prompt_rate_per_player_turn` | ≤ 1.5 | > 1.5 | > 3.0 | Prompt budget target ≤1.5/turn, review >3.0 (E-16). |
| `legal_options_max` | ≤ 20 | > 20 | — | Roadmap option-explosion guardrail >20 candidates/decision. |
| `mechanic_fire:<tag>` | fire_rate ≥ 0.5 | fire_rate < 0.5 | fires == 0 | Roadmap: zero fire in most games = dead mechanic; flag zero-fire and low-exposure tags. |

`advisory.status` is the worst individual check status. Hard failures (rule errors, loops, nondeterminism, hidden-info leaks, probe failures, schema/lint failures) are reported separately as non-zero command exits and `ok=false`; they are never hidden inside advisory flags.

## 7. Ablation policy switches

`batch_runner` accepts an optional `bot_options` dictionary; `mechanic_lab.py` exposes it with `--bot-options key=value,...`. `HeuristicBot`, `MechanicsScoring`/`LaunchDecisions`, and `HeuristicCombat` accept the options and **default to the exact existing live bot behavior** when options are omitted or set to `default`.

Supported switches:

| Option | Values | Effect |
| --- | --- | --- |
| `optional_pay` | `default`, `always`, `never` | On canonical `pay_cost` decisions, `always` prefers paying (still respecting legal payment options), `never` prefers declining; default keeps the existing net-benefit heuristic. |
| `attack_policy` | `default`, `always_attack`, `never_attack` | In Combat declaration, `never_attack` holds with `end_phase` whenever legal (forced `must_attack` attackers can still require an attack); `always_attack` chooses the best declared-attacker action ignoring the hold option. |
| `block_policy` | `default`, `always_block`, `never_block` | In the blocks window, `never_block` skips blocking whenever legal; `always_block` takes the best `assign_blockers` action over `skip_blocks`; default keeps existing block-utility scoring. |

Notes and limits:

- Only these canonical decision/action paths are ablated. Automatic triggers, mandatory effects, target selection, and non-`pay_cost` decisions follow their existing heuristics. Legacy pending-decision paths (operation/ability trigger target prompts) are unchanged.
- Options are validated by convention; unknown values behave like `default`. Ablation is intended for lab comparison runs with identical seeds/decks; e.g., compare `optional_pay=always` vs `never`, `attack_policy=always_attack` vs `never_attack`, or `block_policy=always_block` vs `never_block` to see whether the mechanic's decision changes pacing/outcomes.
- If a lab mechanic's most important choice is not captured by these switches, add a new switch in the bot/decision module (default preserved) plus a deterministic test, and document it here.

## 8. Limitations and follow-ups

- **Tiny-n, single bot:** default lab sims are 10–20 games with the deterministic heuristic bot; they are triage for structural pathologies (loops, rule errors, stalls, option explosion, dead mechanics), not balance certification or fun evidence. Use `--games`, `--seed`, `--verify-determinism`, and ablation runs as directional checks, then human playtest.
- **Approximations in event-derived metrics:** chump/trade classification relies on public destruction events with `source_reason == "lethal"` within the combat window; effect kills during block triggers and destruction without that marker are not counted as combat deaths. `stalled_turn_share` intentionally matches existing `BalanceMetrics` (no-attack after turn 4), not a stricter "no board change" definition; both raw counts and additional option metrics are exposed so a stricter metric can be added later without breaking existing telemetry.
- **Lab fixture tuning:** `lab_skirmish` is a small 20-card/20-life fixture format to keep smoke sims fast; its pacing numbers are not comparable to live 40-card Standard and should not be used as balance evidence for live decks.
- **Future primitives:** new static/triggered/passive mechanics, new counters/statuses, or new decision kinds require their engine/schema/registry/compiler/lint/probe surfaces to land before lab prototypes can compile and probe. The lab lane is intentionally wired to the same closed vocabulary/compiler so drift is caught early; extend `docs/design-reset/mechanic-lab.md` and tests alongside those primitives.
- **Probes:** lab probes reuse `ScenarioProbe` synthetic state machinery; a new event/op/decision not covered by `_trigger_probe_context`/probe setup will show up as a lab probe error and needs the corresponding probe support.
- **Ablation comparison summaries:** `sim --bot-options` runs are recorded in JSON and printed; a dedicated side-by-side diff renderer (comparing baseline vs ablated JSON) is a follow-up, not required for WP0.1/0.2. The raw scorecard JSON already carries `harness.bot_options` and identical seeds/schedule for comparison.

## 9. Verification

- Fast Python/CI check (no Godot): `python tools/mechanic_lab.py check` (compile --check + lab lint profile + lab format/deck schema & semantics). Also in `tools/ci.py`.
- Godot tests: `tests/unit/sim/mechanic_lab_test.gd` covers lab isolation from live content, probe coverage, deterministic sim/scorecard JSON, synthetic block/mechanic-fire extraction, advisory thresholds, optional-pay ablation, combat ablation pacing, and opt-in `BatchRunner` option/event telemetry.
- Python tests: `tools/tests/test_mechanic_lab.py` covers lab compile staleness, lab lint profile (pool-shape exemption and banned vocab rejection), lab CLI check in a temp repo, and report rendering.
- Live gen-01 compile/lint/validate/manifest/site/card-cost and all existing tests remain unchanged and green in the full `python tools/ci.py` gate.
