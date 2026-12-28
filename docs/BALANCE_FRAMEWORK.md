# Iron Charter — Deterministic Balance Framework

Status: **Proposed framework** synthesized from the five balance spike reports
(`docs/balance-spikes/*.md`) and the first-slice foundation implementation.
This document adds no game rules and changes no content. Thresholds, statistical
decision rules, profile names, and workflow policies below stay **Proposed**
until the designer accepts them; open questions are marked **Unresolved** with
local IDs where they have not yet been assigned a `DECISIONS.md` ID.

Baseline snapshot: worktree `ic_framework`, branch `feat/balance-framework`,
based on `d213039` (2026-12-27), which already contains the I-48 core mechanics,
I-49 Spare Parts condition fix, I-50 `solo_starter` format/starter split,
expanded `HeuristicBot` mechanics scoring, and the exile/sacrifice/processed/
generic-capacity mechanics added after the early spike snapshots.

Source reports (left intact; this document supersedes their frameworks only by
reconciling them here):

| Report | Snapshot | Primary contribution |
| --- | --- | --- |
| `metrics-and-framework.md` | `f6d064a` | Statistics, seed banks, gate modes, profiles, report schema v2, paired tuning, CI placement |
| `economy-and-ramp.md` | `f6d064a` | Action economy, ramp attribution, pacing/deck-out bands, cost-model audit |
| `starters-and-deckbuilding.md` | `f6d064a` | Starter recipes, ladder/coalition structure, starter scoring/selection, structural invariants |
| `bot-and-mechanics.md` | `f6d064a` | Bot policy tiers/coverage, hidden-info audit, mechanics probes, outlier/cost-model loops |
| `deck-space-and-sampling.md` | `dde4cc4` | Deck-space counts/representation, constrained generator, Workflow A starter selection, Workflow B unfair-deck audit |

---

**Implementation status note (2026-12-27):** a first slice is implemented and
tested: `tools/balance_stats.py`, `tools/balance_diff.py`, report v2
metadata/provenance, per-game JSONL, end-reason/deck-out and distribution
telemetry, renderer/gate extensions, and the deck-space utility
`src/sim/deck_space.gd` (`DeckSpace`/`DeckStarters`/`DeckSearch`/`DeckEvaluator`)
with CLI `tools/deck_space.py` and configs `data/sim/deck-space-requirements.json`
/ `data/sim/deck-archetypes.json`. The current Gen-1 pool is 56 cards (6
showcase cards exercising new mechanics; `DECISIONS.md` I-51..I-56) and starter
presets use I-50 `solo_starter`/standard formats. The first bounded baseline
certification/audit of this cut (starter candidates, static census, unfair/
degenerate audit screens, utility bug fixes, and Proposed next steps) is
recorded in `docs/balance-spikes/certification-baseline.md` (branch
`feat/balance-certification-runs`; content hash `336b7e98...`). A fresh
read-only balance check on the post-I-56/I-60 cut (`c7fc82d`) — general
balance report, starter re-certification, Standard/solo audits, and current
utility/telemetry observations — is recorded in
`docs/balance-spikes/balance-check-current.md`. Everything else
below remains **Proposed**; the `solo` format is synthetic in-memory only
(DS-U3), and gate/profile/bot-tier/seed-bank roadmap items remain deferred
(U-18).

**Reset telemetry extension (RESET-05, implementation choice, 2026-12-27):**
simulation telemetry now also records `reset-telemetry/v1` fields per game/seat
(viewed as additive keys alongside existing metrics; no gates/thresholds added):
`actions_taken` (total and per player-turn), `prompts`/`decisions` by kind,
`triggers_fired`, `units_deployed`, `cards_played_by_type`, `processed_count`,
combat vs effect damage to players plus `life_lost` by cause, stalled turns
(no attackers after turn 4) and `turns_without_attack`, units on battlefield at
start of each player's own turn 5, board-unit histogram by turn start, peak
board units, first elimination round, `second_player_bonus_spent` placeholder
(0 until the mechanic exists), and `hidden_info_decisions` (0 until such
decisions exist). Readers (`tools/balance_stats.py`,
`tools/balance_report_*.py`) default missing fields safely for older reports and
game records. These remain diagnostics; thresholds in §3/§4/§5 stay
**Proposed** until designer acceptance and bot-coverage prerequisites.

## 0. Classification conventions

Labels follow `DECISIONS.md` and `AGENTS.md`:

| Label | Meaning in this document |
| --- | --- |
| **Established / Accepted** | Fixed by the handoff, accepted rules, or designer directives: deterministic engine/seed replay (E-23, I-14), validated action protocol shared by humans/bots/sim (E-20), release balance gate requirement (I-27), no parallel rules (E-20 / `AGENTS.md`), tests required for new rules (E-25), `GAME_RULES.md` v0.1 baseline, P-14/P-15/P-16 decisions, I-39/I-41/I-42 format/balance infrastructure. |
| **Proposed** | Concrete recommendation from the spikes or from this synthesis. Safe to implement behind data/config where practical, but stays Proposed until accepted. All new thresholds, profiles, schema fields, decision rules, and workflow policies are Proposed unless explicitly called Accepted. |
| **Unresolved** | Open designer decision. Listed in §7; none of the Proposed numbers here is a final designer mandate. |
| **Implementation choice / observation** | A fact about a snapshot/tool or an internal technical decision owned by the coding agent; reversible and does not need designer sign-off. |

Established facts that bound the framework:

- **One rules implementation.** `src/core/` owns all game rules; bots receive only
  `PlayerView` + legal actions; all state changes use the validated action
  protocol. The balance harness schedules matches, records public events, and
  evaluates statistics; it never reimplements rules.
- **Determinism is not statistical certainty.** Same seed + content + bot always
  reproduces the same match and state hash. A balance verdict is a claim about
  the population of seeds/decks/opponents/bots, so fixed seed banks are treated as
  samples from a superpopulation of shuffles/tie-breaks and must be replicated on
  independent banks before acceptance.
- **Results are analysis artifacts, not balance verdicts.** Reports and flags
  prompt investigation; only the gate's configured hard checks can block release.
- **Only Gen 1 is in scope.** Team/FFA formats are in scope; campaigns, extra
  Generations, monetization, matchmaking, and a shipped stronger AI are non-goals.

---

## 1. Goals, scope, and what the framework applies to

The framework answers two different questions:

1. **Balance health / acceptance:** "Is the current content/format/deck set
   healthy enough, and are any legal decks or configurations unfair/degenerate?"
2. **Causal change detection:** "Did this content, mechanics, bot, or deck change
   improve or hurt the target metric, and does the effect generalize beyond the
   seeds used to choose it?"

It also enforces measurement validity: a balance conclusion is not admissible if
the bot cannot exercise the relevant mechanics, the telemetry cannot see the
outcome (e.g., deck-out), or the statistical rule is known to false-fail healthy
content.

Scope table:

| Surface | What the framework covers | Primary gates/diagnostics |
| --- | --- | --- |
| **Content / mechanics** | Cards, Leaders, Doctrines, keywords, effect ops, rules mechanics, cost model coherence, scenario coverage | Content validation, cost check, scenario probe, mechanics telemetry, outlier/cost-model reports |
| **Formats** | `1v1`, `2v2`, `3v3`, `ffa3`–`ffa6` via `BalanceFormats`/`BalanceSuite` | Faction/team/seat win bands, matchup matrix, first-player/mirror, length distribution, deck-out, roster bands |
| **Bots / AI** | `HeuristicBot` (default balance policy), `RandomBot` (smoke/sensitivity), future policy variants | Op-coverage contract, determinism/replay, hidden-info isolation, policy sensitivity |
| **Starters** | Current `solo_starter` presets and future starter candidates (Workflow A) | Structural invariants, starter round-robin, scorecard/selection, re-derivation on content change |
| **Solo / progression** | Future progression nodes/auto-decks (data-driven; no ladder code in this slice) | Per-node win share with CI, escalation trend, unlock uptake, legality/determinism |
| **Coalitions** | Future ordered coalition presets (no dual-faction cards exist in current pool) | Ordered preset completeness/legality, cross win rate, order reversal, secondary play, fairness audit |
| **Deck space** | Exhaustive small spaces and sampled/ searched large spaces (Workflow B) | Legality/generator properties, field/matchup/pacing/degeneracy flags, holdout confirmation, regression fixtures |

Non-goals: automatic nerfs/bans, tuning content directly from one bot or one
seed bank, deriving power rankings from the cost model, exhaustive enumeration
of huge spaces, or replacing human playtests for fun/legibility.

---

## 2. Source reconciliation (what changed since the spikes, and contradictions)

The five spikes were run on two older snapshots and under parallel-agent CPU
contention. Their empirical numbers are historical snapshots, not current
balance claims. Reconciliation decisions:

| Tension / contradiction | Resolution in this framework | Status |
| --- | --- | --- |
| **Snapshots differ** (`f6d064a` vs `dde4cc4` vs current `d213039`) | All numeric results in spike reports are historical evidence labeled by snapshot/hashes. Current tree already includes the I-49 condition fix, I-50 formats/decks, expanded bot scoring, and additional mechanics. Re-baseline after landing measurement changes; never compare numbers across changed content/engine/bot hashes as if they were one time series. | Proposed implementation policy; report provenance hashes now recorded |
| **Bot blind spot** (early spikes: 5 ops unscored; later deck-space spike: updated bot) | Current `src/ai/heuristic_bot.gd` has scoring for `create_token`, `gain_shield`, `add_debt`, `pin_unit`, `recover_unit` plus sacrifice/processed/exile helpers/tests. This is an implementation fact at `d213039`; it is not a guarantee of complete op coverage, calibration, or second-policy robustness. Closed-vocabulary bot coverage remains required. | Implementation observation at `d213039`; bot coverage contract Proposed |
| **Bands conflict**: P-12 tight targets (45–55 faction, 35–65 matchup, 48–55 first-player) vs release bands (40–60, 30–70, 45–55) vs economy/starter/ deck-space thresholds | Keep two explicit layers: **Investigation targets** = P-12 tight values (diagnostic, never auto-fail at small n), and **Release hard bands** = wide calibrated bands (currently configured release values; recommended calibration in §3.3 is Proposed). Economy/deck-space thresholds are diagnostics or separate audit rules, not replacements for outcome gates. | Proposed; current `release-requirements.json` unchanged |
| **Sample-size conflict**: release is 580 games (6 per ordered 1v1 pairing, 2 per roster) while power analysis says ±5 pts needs ~385–400/faction and distinguishing 50% vs 60% needs ~393/arm | Adopt **screen-then-confirm**: keep the release screen budget pragmatic, make a single-bank outside-band point a screen trigger, and require an independent confirmation bank/sample (or pooled CI exclusion) before blocking. Deeper `certify` runs are reserved for milestones/releases where budget allows. | Proposed; U-B2 |
| **Gate fail risk**: point-estimate gates at current release n false-fail healthy content (e.g., 1v1 faction 40–60 at n=48 fails ~19% per faction / ~61% family-wise; 1v1 Leader/Doctrine 30–70 at n=8 fails ~97%; matchup 30–70 at n=12 fails ~79%) | Do not treat current uncalibrated point bands as statistically sound hard checks. Gate v2 adds `severity`, `statistical_mode` (`point`, `ci_exclusion`, `two_bank_same_side`), `inconclusive`, and confirmation runs. Until accepted, current gate stays backward compatible and reports CI alongside results. | Proposed; current gate behavior unchanged in this slice |
| **Scene coverage source**: scenario probe derives defined ops/triggers/scopes from current content, but removing the last card using an op would shrink the "defined" set | Compare against the **closed schema/engine vocabulary** (operations, triggers, scopes, durations) in addition to content probes; report unused-but-defined vocabulary as diagnostics and require content probes measured 100%. | Proposed; current content-derived probe unchanged |
| **Bot tiers**: bot spike proposed frozen `heuristic_v1` + rewritten `heuristic_v2_mechanics`; current tree already expanded the committed bot | Version policies by ID + source hash: `random_legal@1` (smoke/fuzz only), frozen baseline policy (for continuity/sensitivity), current `heuristic` (default, versioned), future alt parameter or stronger policy. Reports record policy ID/version/hash. Re-baseline after any bot change. | Policy versioning now partly implemented in report metadata; multi-bot release sensitivity Proposed |
| **Starter recommendations**: starter spike proposes 40-card 8×5 `solo_starter`, Crime Lord exception, T-1/Leverage changes; deck-space spike requires starter selection via shared generator/evaluator (Workflow A), not hand-picked lists | Current repository has I-50 `solo_starter` 8×5 presets with Underworld `und_leader_2` as a provisional exception; this is input state, not a certified balanced starter package. Starter decks are derived/validated via the shared `DeckSpace` workflow before being declared balanced; structural invariants S1–S10 and scorecard/weights remain Proposed/Unresolved. | I-50 implementation provisional; selection workflow Proposed; SD/DS/ER decisions Unresolved |
| **Deck-space fairness thresholds vs release bands**: release uses 40–60 faction / 30–70 matchup; deck audit proposes field WR >65/<35 hard on holdout | Deck-space audit is a separate, stricter, holdout-confirmed certification ("UNFAIR_FLAG" for dominant/broken decks; 30–70 matchup/hard pacing). It is not a second release faction band; a strong deck inside 55–60% is `STRONG`/monitor, not unfair. | Proposed; DS-U1/U2 |
| **Economy/pacing metrics vs outcome gates**: economy spike proposes O/E/D/C metrics (ramp excess, utilization, processing, Shield/Debt budgets) with bands | These are diagnostic guardrails that explain *why* an outcome flag fired; they never replace outcome gates (O1/O2 etc.) and some (E1 ramp, D1 Shield mirror) are specifically flagged as prerequisites/early warning analysis. Calibrate on two banks after bot fixes. | Proposed diagnostics |
| **Card win-rate interpretation**: raw "win % when played" is post-treatment and confounded with faction strength; early gates used it at n≥8–12 | Report intent-to-treat diagnostics (`games_drawn`, play rate, win when drawn, delta vs same-faction baseline); low sample/never-played is **insufficient evidence**, not balanced; bot play-rate review. Keep old card gates only as broad sanity checks at adequate n and mark them Proposed for widening/investigation. | ITT fields implemented in this slice; gate recalibration Proposed |
| **Seed policy**: current linear seeds overlap between `--seed 1` and `--seed 2`; format offsets depend on `--formats` order | Keep current linear derivation for this slice for backward compatibility, but record bank/master seed/per-game seeds and mark derivation `linear/v1`. Replace with order-independent hashed `BalanceSeeds.seed_for(...)` in Phase 1 once seeds are allowed to change (baseline impact recorded). | Current metadata implemented; hashed derivation Proposed/Next Phase |
| **Artifact determinism vs timestamps/durations** | Main report remains byte-reproducible for same content/seed/bot/options: no wall-clock timestamps or durations inside the canonical report. Put run timing in CI logs/sidecar if needed. | Implementation choice now; recommended |

---

## 3. Measurement model

### 3.1 Seeds, seed banks, and holdout discipline

**Established:** deterministic engine PRNG (`src/core/rng.gd`, xoshiro128** with
SplitMix32 seeding) and deterministic bot policies. **Proposed:**

- Seed banks are named replicates derived from a master seed; each bank has a
  role:
  - `smoke`: tiny fixed bank for completion/coverage/replay only.
  - `dev-a`, `dev-b`, `dev-c`: tuning/iteration/nightly; paired A/B uses the same
    bank/seeds; a generalization claim needs ≥2 independent dev banks.
  - `confirm-a`, `confirm-b`: release acceptance/confirmation only; **never tune
    on a confirm bank**. If a confirm bank is inspected and used to choose a
    fix, it is burned for that candidate and a fresh bank ID must be logged.
  - `holdout`: separate bank for starter/deck-space confirmation, committed or
    generated by hash before search/selection.
- **Derivation (Next Phase):** replace linear offsets with a portable pure
  function `BalanceSeeds.seed_for(master_seed, bank_id, format_id, pod_id,
  game_index)` (32-bit masked FNV-1a/SplitMix32 or equivalent with fixed unit
  vectors/golden lists). Properties: format-order-independent, subset runs
  reproduce the same fmt slice of a full run, banks are disjoint, adjacent master
  seeds diverge, deterministic across Windows/Linux.
- **Current slice behavior:** seeds remain `start_seed + format_index*1_000_000
  + pod_index*g + g` (legacy `linear/v1`); reports record `seed_bank.id`,
  `master_seed`, `derivation`, and per-game `seed` in JSONL so paired diffs are
  possible now. This known limitation (format-order dependence, overlap between
  adjacent seeds) is documented and must not be presented as independent-bank
  replication.
- **Holdout discipline:** any exploratory scan over many candidates (decks,
  cards, Leaders, thresholds) uses dev/pilot seeds; flagged candidates must
  replicate direction/band on a disjoint holdout/confirm bank. Record the exact
  seed list and schedule hash in artifacts.
- **Seed reuse rule:** report pooled estimate plus per-bank estimates; accept a
  claim only if direction/CI criterion replicates across banks. Never infer
  improvement from a single 1v1 matchup or single bank; treat effects smaller
  than ~3–5 points as within seed noise unless paired evidence on a sufficiently
  large bank demonstrates otherwise.

### 3.2 Profiles

Profiles are named parameter sets + seed-bank selection + seed provenance. The
existing `tools/balance_report.py` profiles (`quick`, `standard`, `full`) stay
valid; the framework adds/defines the following Proposed tiers:

| Tier / profile | Trigger | Formats & sample | Seed bank | Scenario / replay | Target wall time | Blocking behavior | Artifacts |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `smoke` | Every PR (`quality-gate` or small separate job) | 1v1 only, 1 game per ordered pairing (25 games) | Fixed smoke seeds | Scenario on; replay 1–2 fixed seeds (fresh process or in-process) | ≤2 min (measured 25-game 1v1 + scenario ≈32 s under contention) | **Hard:** completion, 0 errors, invariants, scenario coverage, replay hash equality, report schema validity; **no balance pass/fail** | JSON + JSONL + MD |
| `pr` | PRs touching `src/core/`, `src/ai/`, `src/sim/`, `data/generations/`, `data/decks/`, `data/sim/` (path-filtered) | 1v1 faction `g=2` (50 games) + Leader/Doctrine `g=1` (80) = 130 games (or 50-game minimal) | Dev bank A | Scenario on | ≤5 min | **Hard:** integrity/coverage/replay/bot-op-coverage; balance diagnostics non-blocking (artifact + comment) | JSON + JSONL + MD |
| `nightly` | Nightly schedule + manual | All 7 formats: 1v1 faction `g=6` + Leader/Doctrine `g=2`; 2v2/3v3/ffa3 `g=6`; ffa4–6 `g=6` = 580 games/bank × 2 dev banks (1,160) | `dev-a`, `dev-b` independent | Scenario on; replay 2 seeds | ≤30–45 min sharded | **Hard:** integrity/coverage/replay/bot coverage + regression vs baseline for hard checks; band diagnostics alerted, not auto-blocking except confirmed regressions | Full JSON/JSONL/MD + trend diff |
| `release` (gate) | Release published / `v*` tags / manual | All 7 formats. **Option B (recommended):** 580-game screen on `confirm-a`; any hard-band screen failure triggers pre-specified confirmation on `confirm-b` or targeted larger sample. **Option A:** two banks with n≥100–150/faction etc. (heavier) | `confirm-a` (+ `confirm-b` on failure); never used for tuning | Scenario on; replay; bot coverage | Screen ≤30 min; confirmation ≤30–60 min sharded | **Hard:** invariants/coverage/replay/sample sufficiency + confirmed hard bands; **manual review:** inconclusive/insufficient/flagged; exceptions recorded in `DECISIONS.md` | Gate JSON/MD, report, diff vs prior baseline |
| `certify` (optional deeper) | Milestone/release candidate (async) | All formats, 2–3 banks, ≥2,000 games total; bot-pool sensitivity (heuristic + alternative) on 1v1 + one team format | confirm + holdout | Scenario on | hours / sharded | Deep hard bands + review; M5/M7 certification and major redesigns | Full artifacts + baseline snapshot |

Exact per-format counts for the current `release` profile are unchanged from
`data/sim/release-requirements.json`: 1v1 faction 150, Leaders 80, Doctrines 80,
2v2 60, 3v3 60, ffa3 60, ffa4/5/6 30 each = **580 games**, plus scenario probe.
Quick profile = 150 games; standard = 440; full = 1,160. Runtime measurements
from spikes were contention-inflated; on a quiet machine the release screen is
expected substantially faster, but sharding/confirmation remains planned because
the 30-minute workflow timeout has little headroom and deeper certification will
need much more compute.

### 3.3 Report schema v2 and telemetry

The canonical report is JSON with a per-game JSONL sidecar. **Implemented in
this first slice** (backward compatible with existing aggregate keys):

Top-level metadata (deterministic; no timestamp in canonical report):

```json
{
  "schema_version": 2,
  "tool_version": "balance-report/2",
  "profile": "quick",
  "seed": 1,
  "bot": "heuristic",
  "bot_policy": {"id": "heuristic", "version": "heuristic/v2", "hash": "sha256:..."},
  "seed_bank": {"id": "default", "master_seed": 1, "derivation": "linear/v1"},
  "content_hash": "sha256:...",
  "engine_hash": "sha256:...",
  "harness_hash": "sha256:...",
  "options": {"games_per_pairing": 1, "games_per_leader": 1, "games_per_doctrine": 1,
              "max_actions": 2000, "formats": ["1v1"], "bank_id": "default", "record_games": true},
  "games_file": "games.jsonl",
  "games_count": 150
}
```

- `content_hash` covers generation content, formats, decks, and cost-model data;
  `engine_hash` covers `src/core/**/*.gd`; `bot_policy.hash` covers
  `src/ai/**/*.gd`; `harness_hash` covers simulation/report/stat tools. Changing
  any of these makes reports non-comparable for "same instrument" claims.
- `run_godot_report` / `balance_report.py` writes `games.jsonl` by default
  (`--skip-games-jsonl` to disable; `--games-out PATH` to choose path) and
  `--bank-id` labels the seed bank. `--write-baseline PATH` emits a compact
  baseline snapshot via `tools/balance_diff.py`.

Per-format aggregates keep existing keys and add **implemented** fields:

- Matrix top level: `end_reasons` (counts by `life_zero`, `empty_deck_draw`,
  `empty_deck`, `concede`, `draw`, `max_actions`, `unfinished`, `other`),
  `seat_end_reasons` (counts by elimination reason), `deck_out_games`,
  `turn_stats` / `action_stats` (`count`, `mean`, `median`, `p90` nearest-rank,
  `max`, `min`, `stdev` population, `histogram` string keys), and `game_records`
  when `record_games` is requested (written to JSONL and removed from canonical
  JSON).
- Faction/team/roster/first-player/card stats as before, with card
  intent-to-treat fields: `games_drawn`, `wins_when_drawn`, `losses_when_drawn`,
  `draws_when_drawn` alongside `drawn`, `played`, `processed`, `destroyed`,
  `discarded`, `exiled`, `games_played`, `wins/losses/draws_when_played`, and
  `games_in_deck`/`wins_when_in_deck`/`in_starter_deck`.
- Mechanics counters include prior counters plus `shield_absorbed`, `debt_paid`,
  `debt_forgiven`, `eliminations_life_zero`, `eliminations_empty_deck`,
  `eliminations_empty_deck_draw`, `eliminations_concede`, `eliminations_other`,
  and `discarded` card events. `by_faction.games` denominator is now counted from
  seat roles (every seat-game), not only seats with non-zero telemetry events.
- Roster matrices also emit `end_reasons`/`turn_stats`/`action_stats`/deck-out
  aggregates and optional game records.

Per-game JSONL record fields (implemented for faction and roster matrices):
`seed`, `format`, `matrix` (`faction_matrix`/`leader_matrix`/`doctrine_matrix`),
`entry_id`, `opponent`, `pod_id`, `matchup`, `pod_index`, `game_index`,
`first_player_seat`, `seats` (`seat`, `faction`, `team`, `leader`, `doctrine`),
`ok`, `error`, `winner_seat`, `winner_team`, `winning_seats`, `is_draw`,
`end_reason`, `seat_end_reasons`, `deck_out`, `turns`, `actions`, `state_hash`,
`bot`. (Per-seat telemetry/card events are not embedded per game in this slice;
add optional telemetry records if paired card analysis needs them.)

Intent-to-treat card interpretation (Proposed policy):

- `win% when played` is post-treatment (playing a card is a decision correlated
  with board/mana/winnable position). Never treat it as causal card power.
- Report `games_drawn`, `play_rate = games_played / games_drawn`, `win% when
  drawn`, `win% when played`, and a within-faction baseline delta (compare to the
  same faction/format's controller win rate; compute in analysis or renderer).
  Cards with zero/low sample or never played are **insufficient evidence**, not
  "balanced". Flag cards with high draw count and near-zero play rate for bot
  review (Proposed threshold: starter-deck card with <2% play rate and ≥50 draws
  in a bank).
- Card/Leader attribution for eliminated seats uses `BalanceMetrics.player_roles`
  (Leader recovered from `card_instances`; Doctrine preserved by
  `Elimination.eliminate_player`); report player-count/seat denominators.

Next-schema fields (Proposed, not yet implemented): JSON schema file
`data/schemas/balance-report.schema.json` + fixture validation; `analysis.flags`
structured array with severity/statistical mode; `seed_bank` derivation hash;
per-shard metadata; sidecar checksum for scenario probe; per-game telemetry
toggle; `generated_at`/duration kept outside canonical deterministic JSON.

### 3.4 Statistics, sampling, and multiple comparisons

Shared library `tools/balance_stats.py` (implemented, pure stdlib,
analysis-only) provides:

- `wilson_interval(wins, n, z=1.96)` / `normal_approx_interval` /
  `wilson_half_width` (Wilson default matches historical reports; z=1.96);
- `sample_size_for_margin(margin, p=0.5)` (e.g., ±5 pts → 385 games; ±10 pts →
  97), `sample_size_one_proportion(baseline, alternative, alpha, power)` (normal
  planning approximation; documented), `binomial_power(n, p0, p1, alpha)`
  (exact two-sided power), `sample_size_two_proportions(p1, p2)`,
  `sample_size_mcnemar(delta, discordance)`;
- paired/independent comparisons: `mcnemar_exact(b, c)`,
  `paired_table_from_outcomes`, `paired_binary_summary`,
  `difference_ci(wins_a, n_a, wins_b, n_b)`; `two_bank_decision`,
  `band_status` (`point` / `ci_exclusion`), `band_side`;
- multiple comparisons: `benjamini_hochberg(p_values, alpha)`,
  `standardized_effect(estimate, target, se)`;
- distribution summaries: `summarize_distribution(values)` (mean, median,
  nearest-rank p90, max, stdev, histogram; matches GDScript).

Guidance:

- Report decided `n` and Wilson 95% CI for every binary proportion (win/share/
  elimination/deck-out). Approximate half-widths at p=0.50: ±18.2 pts at n=25,
  ±13.4 at n=50, ±9.6 at n=100, ±6.9 at n=200, ±4.9 at n=400, ±3.1 at n=1000.
  ±5 pts precision needs ~385 games; distinguishing 50% vs 60% (80% power,
  two-sided α=.05) needs ~393/arm normal planning (~388 in library formula) or
  exact binomial check ≈199 one-sample (exact power is not strictly monotonic
  in n because of discreteness).
- Every deterministic match is one sample; games sharing decks/factions/opponents
  are correlated, so per-entity Wilson CIs are optimistic as a joint picture. Use
  them as interval lower bounds on uncertainty; cluster/bootstrap by seed/deck/
  opponent when JSONL is available (Proposed next step). Never present a point
  estimate without `n` and CI.
- Minimum-n discipline for investigation flags (Proposed): faction ≥40 decided
  (1v1) / ≥24 (FFA), matchup ≥24/pair, Leader/Doctrine ≥16/entry/format (or
  pooled rotation), card ≥25 decided when-played and ≥25 drawn; below this a
  result is `inconclusive` with CI still shown.
- Multiple comparisons: pre-register the small set of primary checks (gate
  candidates); exploratory scans (all cards/Leaders/economy metrics) are ranked
  diagnostics using standardized effect `(estimate − target)/SE` with
  Benjamini–Hochberg FDR or |z| ≥ 3 and minimum n. An investigation prompt needs
  either a 95% CI excluding the target band or replication in the same direction
  on ≥2 independent seed banks. Never present raw provisional flags as pass/fail.
- Paired same-seed A/B: same seed bank and exact seeds for baseline/candidate;
  paired binary delta = `(c − b)/n` with variance `((b+c)/n − delta²)/n`, exact
  McNemar p, 95% CI on delta; paired bootstrap/permutation for turn/length means.
  Discordant counts determine power (b=c=1% of games yields large variance
  reduction; saturated matchups may flip zero seeds → report "no detectable
  effect on this bank", not "no effect"). Example from spike: b=1, c=6, n=35 →
  delta +14.3 pts, SE 7.2 pts, exact McNemar p=0.125 — not conclusive at n=35,
  though variance ratio vs unpaired was 2.73×; ~75–155 pairs needed depending on
  discordance for a 10–15 pt effect.
- Confirm a paired result on a disjoint holdout/confirm bank or a fresh paired
  bank before accepting; record pre-registered direction/metric and expected
  side effects in PR/changelog.
- Skew/long tails: game length/action metrics are not normal; report mean,
  median, p90, max, stdev, histogram (implemented) and per-matchup/mirror splits;
  for paired length changes prefer bootstrap/permutation CI over normal-only.
- Paired comparison tooling for reports: `tools/balance_diff.py --games-before
  ... --games-after ...` pairs per-game JSONL by `(format, matrix, seed)` and
  emits per-entity paired 2×2/McNemar summaries for seat/faction/team plus
  paired turn delta (implemented in this slice). Use exact McNemar and report
  discordant `b`/`c`.

### 3.5 Baseline snapshots, diffing, and change classification

**Implemented:**

- `tools/balance_diff.py` compares two report JSONs:
  - metadata comparability (content/engine/bot/harness hashes; seed-bank note);
    mismatched hashes mark the diff non-comparable rather than silently treating
    a content/bot change as a regression;
  - CI-aware per-metric deltas for 1v1 faction non-mirror rates, matchups,
    non-1v1 faction seat rates, team compositions, first-player/mirror rates,
    average/p90 game length, deck-out rates, Leaders/Doctrines, and optional
    cards; independent difference CIs use `balance_stats.difference_ci`;
  - optional paired JSONL comparison (`--games-before`, `--games-after`) with
    per-entity McNemar `b`/`c`, delta CI, p-value, and paired turn delta;
  - optional `--fail-on-regression` conservative findings (deck-out increase
    with CI excluding zero; 1v1 faction/matchup leaving its band with CI
    excluding zero) for CLI gating;
  - `--snapshot REPORT --out PATH` writes a compact reviewable baseline
    (`kind: "balance-baseline"`) with metadata and extracted metrics (no
    per-game bloat, no timestamps).
- `balance_report.py --write-baseline PATH` writes the same snapshot from a fresh
  report.

**Proposed baseline policy:** commit compact baseline summaries under e.g.
`data/sim/baselines/gen01-<label>.json` (reviewed in normal PRs); keep full
reports/JSONL in CI artifacts/gitignored `reports/`. Any content/engine/bot/
harness hash change invalidates old comparisons and requires a new baseline with
rationale in `DECISIONS.md`/balance changelog. A baseline update is a reviewed
act, not a side effect of running a report. Trend tables may be generated in CI
artifacts; if committed, annotate each point with baseline ID/content/bot hash
and never read across redesigns as one continuous scale.

---

## 4. Gate model

### 4.1 Hard vs investigation vs inconclusive

- **Hard (blocking):** deterministic invariants/errors, completion, replay/
  determinism, closed-vocabulary/content coverage, bot op coverage, sample
  sufficiency, and calibrated outcome/pacing/deck-out bands confirmed by the
  configured statistical mode.
- **Investigation (non-blocking diagnostic):** P-12 tight targets, small-n
  roster/card outliers, mechanic/economy telemetry, play-rate anomalies,
  matchup cycle/spread diagnostics. Ranked with CIs/standardized effects; never
  auto-fail at small n.
- **Inconclusive:** sample below requirement `min_games`, missing required bank,
  or a screen that has not yet been confirmed. **Inconclusive is not pass**:
  release cannot pass without topping up/re-running or an explicit disposition.

Every result should report `status` (`pass`/`fail`/`inconclusive`/`warn`),
`severity` (`hard`/`investigation`), `statistical_mode`, and the exact per-bank
counts (`wins`, `decided`, `n`, CI) so the disposition is auditable.

### 4.2 Screen-then-confirm decision rules (Proposed)

- A single-bank point outside a band is a **screen trigger**, not an auto-fail.
- Fail hard only when (a) the same direction occurs on a second independent bank
  or pre-specified confirmation run (`two_bank_same_side`), or (b) a pre-agreed
  CI-exclusion rule is met on pooled/adequate sample (e.g., pooled 95% Wilson CI
  entirely outside the band with both banks agreeing).
- If bank A is outside and bank B is inside (or disagrees opposite), mark
  **investigate** (`warn`/manual review), not hard fail.
- If any required bank is below `min_games`, the requirement is **inconclusive**.
- `two_bank_decision` and `band_status` in `tools/balance_stats.py` implement
  these decision helpers; gate integration of modes remains Phase 2 (current
  `balance_gate.py` stays point-mode v1 to avoid changing today's release
  behavior without designer sign-off).

Statistical caution (from spike analysis): current 580-game release point bands
are not calibrated hard tests. Examples at current n/bank: 1v1 faction 40–60 at
n=48 fails ~19% per faction / ~61% family-wise at truth 50%; 1v1 Leader/Doctrine
30–70 at n=8 fails ~71% per entry / ~97% across 10; 1v1 matchup 30–70 at n=12
fails ~15% per pair / ~79% family-wise. Two-bank same-side confirmation reduces
false-fail at the cost of needing a confirmation run; CI exclusion is rigorous
but needs much larger n (~700+ games to distinguish 60% vs 65%). These trade-
offs are **Unresolved** (U-B1/U-B2).

### 4.3 Proposed gate requirement kinds and hard-check set

**Implemented in this slice (available to configs; not yet added to
`release-requirements.json`):**

- `deck_out_rate`: max fraction of games with any empty-deck elimination in a
  format (above 5% Proposed hard; >2% cross investigation; mirrors reported
  separately). Details include CI and game count. Reads `deck_out_games` or
  falls back to `end_reasons`.
- `game_length_distribution`: checks `turn_stats` p90/max (unit turns or rounds)
  with min sample; mean band remains `avg_turns`.
- Existing rate requirements now include `ci95` and CI fields in details for
  auditability; renderer/JSON share `balance_stats.wilson_interval` and the
  matchup provisional-flag denominator bug (games incl. draws vs decided) is
  fixed.

**Proposed requirement kinds (Next Phase, not implemented):**

- `determinism_replay` (hard): rerun fixed seeds and require identical state
  hash/event summary.
- `bot_coverage` (hard): closed-vocabulary op/target/trigger coverage manifest
  from bot tests/report.
- closed-vocabulary `scenario_coverage`: compare exercised ops/triggers/scopes/
  durations against schema/engine enums, not only content-derived lists.
- `unplayed_card_rate` / `card_play_rate` diagnostics for starter-deck cards.
- `deck_space_audit` (deferred until deck-space workflow exists; hard: run to
  pinned budget/coverage, zero confirmed unfair/degenerate decks unless waived).
- `statistical_mode`: `point`, `ci_exclusion`, `two_bank_same_side`; `severity`;
  `min_banks`; `alpha`; `confirmation_required`; config schema version 2.

Proposed calibrated hard defaults (designer approval required):

| Metric (format) | Proposed hard band | Required sample/decision | Investigation target |
| --- | --- | --- | --- |
| 1v1 faction non-mirror | 40–60% | Confirmed (two-bank same-side or adequate-n CI); n≥150/faction single-bank point or screen n=48/bank + confirm | 45–55% (P-12) |
| 1v1 unordered matchup | 30–70% | Confirmed; screen n=12 + targeted confirm / n≥40–48 per pair | 35–65%; cycle/spread diagnostics |
| 2v2/3v3 team composition | 30–70% | Confirmed; n≥40/team hard / n=12 screen + confirm | 35–65% |
| 2v2/3v3 faction seat | 40–60% | Confirmed; n≥150/faction or two-bank | 45–55% |
| 1v1 first player | 40–60% | n≥150 point or confirm | 48–55% P-12 |
| Team first player | 40–60% | n≥120–150 decided | 48–55% |
| FFA faction seat | 1/N ±18 pts | n≥30–40/seat; floor at 0 for small shares | fair share |
| FFA first seat | 1/N ±15 pts | n≥30–60 | fair share |
| Leader/Doctrine | **20–80%** hard at n≥24/bank ×2 banks | Confirmed; 30–70% diagnostic | 30–70% at adequate n |
| Card when played | **15–85%** hard confirmed at n≥30, or investigation only | ITT fields mandatory; all cards reported with sample status | 25–75% at adequate n; bot play-rate review |
| Game length | mean bands: 1v1 8–16 turns; others 4–12 rounds | n≥40; p90/max caps calibrated from baseline (Proposed diagnostic first: p90 ≤22 turns 1v1) | 8–14 target; p90 median diagnostics |
| Deck-out | >5% hard per format/bank; >2% cross investigation | n≥40 | mirrors reported separately |
| Mechanics/bot/cost model | bot op coverage 100%, scenario closed vocab 100% hard; cost-model invariants hard content check | tests/static | economy O/E/D/C metrics diagnostic |

**Gate artifact/exit-code proposal (Proposed; current CLI kept compatible):**
gate JSON adds `status` (`pass`/`pass_with_review`/`fail`/`error`), `mode`,
per-requirement `status`/`severity`, `failed_required`, `inconclusive`,
`warnings`; exit **0** = all required hard checks pass (warnings/investigations
may exist; `--strict` could fail on warnings), **1** = required hard failure or
run error, **2** = invalid arguments/config. `ok` stays true only when no
required failures. Renderer separates Hard / Investigation / Inconclusive and
shows next confirmation command.

### 4.4 CI placement, runtime budgets, and sharding

Current workflows:

- `.github/workflows/ci.yml` (`quality-gate`, 15-min timeout): runs
  `python tools/ci.py` = content validation (`--fixtures`), cost check, site
  card check, Python `unittest` (now covers `balance_stats`/`balance_diff` and
  existing gate/report tests), gdformat, gdlint, headless import, Godot test
  suite, smoke. This is where new pure/Python tests and headless report
  telemetry tests run today.
- `.github/workflows/balance-gate.yml` (`balance-gate`, 30-min timeout): runs
  release profile (`tools/balance_gate.py --profile release`) on published
  releases, `v*` tags, or manual dispatch; uploads `reports/balance-release`
  artifact. No PR balance simulation and no nightly job yet. Spike observed a
  release attempt exceeding 34 min wall under heavy parallel load (~1,242 CPU
  seconds); quiet single-process runtime is expected lower but the timeout still
  has little headroom. Do not raise sample sizes without sharding/confirmation.

Proposed CI evolution (not applied in this slice; requires workflow/designer
approval per AGENTS/CI policy):

1. Keep quality-gate fast; it automatically gains new Python tests. Add static
   report/gate schema + fixture tests there (Phase 1).
2. Add path-filtered PR balance smoke (`smoke`/`pr`, non-blocking on balance
   diagnostics; hard only on completion/coverage/replay/bot coverage) — separate
   job or `balance-pr.yml`.
3. Add nightly workflow (`balance-nightly.yml`) running two dev banks, uploading
   JSON/JSONL/MD and baseline diff; alerts on new hard failure, replay mismatch,
   deck-out >2%, throughput/length shifts, or baseline regression.
4. Update release workflow to `release` screen + confirmation bank, shard by
   format/bank with deterministic merge (subset/shards must equal single-run
   output bytes for the same seeds), longer/async timeout if needed, retain
   artifacts. Sharding/merge mechanics are an implementation choice; determinism
   is mandatory.
5. Record baseline snapshots only under an approved commit policy (U-B8); never
   commit generated reports/caches.

Runtime budgets (Proposed): smoke ≤2–5 min; PR ≤5 min; nightly ≤30–45 min
sharded; release screen ≤30 min, confirmation ≤30–60 min sharded; certify hours.
Tool versions (Python 3.13, Godot 4.8, hashes) are recorded in provenance so
artifact/interpreter drift is visible (report hashes cover content/engine/bot/
harness, not the Python interpreter).

---

## 5. Deck-space, starter, solo, and coalition workflows

### 5.1 Shared representation and constrained generator

All deck-space workflows use one headless, deterministic `DeckSpace` utility
(Proposed `src/sim/deck_space.gd`, not yet implemented) layered on
`ContentDB`/`DeckValidation`/`MatchSetup`/`BatchRunner`/`BalanceMetrics` with no
duplicated legality rules.

Canonical deck record (Proposed):

```json
{
  "deck_id": "industry__arch_aggro__001",
  "deck_hash": "sha256(canonical_json)",
  "source": "preset|random|stratified|cover|archetype|surrogate|coordinate|evolution|starter_candidate",
  "format": "standard|solo_starter|solo",
  "primary_faction": "industry",
  "secondary_faction": null,
  "leader": "ind_leader_1",
  "doctrine": "ind_doctrine_1",
  "cards": [{"card": "ind_card_01", "count": 4}],
  "feature_version": "deckspace.v1"
}
```

Feature vector (~48 dims Proposed): tier counts/shares/cap-saturation; type
counts/shares; curve (MV histogram, mean, cheap/mid/top shares, optional
hypergeometric opening/draw consistency); model points/efficiency/stat totals;
keyword counts; closed-vocabulary op/ability-kind/trigger counts; concentration
(distinct cards, max copies, Herfindahl, singletons); package flags (token,
Shield, Debt, Pin, recover, ramp, draw, removal, discard, buff aura);
Leader/Doctrine one-hot/features. Deduplicate by deck hash over sorted counts +
Leader/Doctrine + format + content hash.

Generator contract (Proposed): `count_vectors(format_id, faction, constraints)`
(exact DP), `enumerate_vectors` under threshold (e.g., ≤5,000 fast audit / ≤500
PR), `sample_vector` (uniform or recipe-constrained sequential conditional
sampling from DP), `validate` (delegates to authoritative `DeckValidation`; never
emits invalid decks; property test 10k samples), `features`, `neighbors` (legal
single-move mutations validated through `DeckValidation`). Deterministic seeds
from documented domain hash/SplitMix64/FNV-1a or engine RNG; same inputs → byte-
identical deck list/schedule hash. Every generated deck must pass
`DeckValidation`/`MatchSetup`; Python may do reference/structural checks, never
gameplay legality for simulation.

Current measured spaces (historical snapshot `dde4cc4`, structural facts; content
may have changed at `d213039`—recompute before relying on counts):

- `solo_starter` current recipe (I-50) and mono Standard have unique card vectors
  per faction (8×5 tier_1 vs 4×10 = 20 mono configs with L×D); exhaustively
  auditable.
- Standard ordered coalitions (primary+secondary, no dual cards) ≈1.516B card
  vectors/pair, ≈30.3B total, ≈121.3B configs with L×D.
- Proposed `solo` unlocked format (not in repo) ≈3.67M vectors/faction; future
  P-11 pools explode further; dual cards multiply coalition space ~7–9× per
  dual card.

Sampling/design ladder (Proposed):

1. Exhaustive enumeration when legal configurations ≤ threshold (current mono/
   starter: exhaustive always).
2. Stratified sampling by tier split/type mix/keywords; report per-stratum
   coverage.
3. Pairwise/covering-array over 3–4 level feature bins (IPOG/greedy set cover)
   plus explicit boundary recipes (max copies of one card, all-min-tier, max
   tier_3, zero units, all operations/directives, all-in card shells).
4. Curated archetype recipes declared as feature constraints in data (e.g.,
   aggro/control/tier2 midrange/keyword package/no-unit) plus optional named
   templates.
5. Surrogate-extreme candidates via bounded knapsack/DP (max points, max one
   card, max keyword/op density, min/max curve, max consistency).

Coverage report fields (Proposed): legality pass rate, per-stratum counts vs
legal weights, feature-bin coverage matrix, pairwise coverage %, card inclusion
(every card in ≥1 evaluated deck), Leader/Doctrine coverage, sample entropy.

### 5.2 Workflow A — starter derivation and selection

Purpose: starters are balanced, identity-expressive, representative of faction
strategy, and re-derived from content+recipe+evidence rather than hand-edited.

- **Candidate generation:** enumerate/sample legal card vectors for the recipe
  × Leader/Doctrine pairs; enforce symmetric structural recipe across factions
  unless a designer-visible `starter_exception` (e.g., Underworld Crime Lord,
  I-50 provisional) is recorded; validate every candidate with `DeckValidation`;
  dedupe by hash.
- **Scoring:** starter round-robin (all candidates/reference starters; both seat
  orders, balanced first-player, paired seeds) plus broader reference gauntlet
  (optional Standard/champion decks). Scorecard: faction win balance (target
  45–55, hard 40–60), matchup spread/floor (35–65 target / 30–70 hard), first
  player/mirror; pacing/deck-out (8–16 turns, ≤5% deck-out, zero errors/stalls);
  identity expression (signature keyword/mechanic present and used in
  telemetry); robustness (pilot→holdout same decision, cross-bot/panel
  sensitivity); transform/retention (feature/package overlap starter→unlocked,
  transform distance reported; human retention requires playtest data).
- **Selection:** deterministic explicit objective (e.g., minimax deviation from
  50% or sum squared deviation with worst-bank robustness; tie-break by
  canonical hash); coordinate descent/best-response over the joint 4^5 set where
  needed; report frontier/trade-offs rather than silently picking when tied or
  none passes; require designer review of scorecard trade-offs.
- **Persistence/re-derivation:** generated deck files + selection report record
  recipe hash/content hash/generator version/seed/counts/scores/CIs/selected
  hashes/gates; checked-in presets must equal generator output (S9); any change
  to cards/Leaders/Doctrines/keywords/tiers/cost model/format/recipe/ bot
  invalidates selection and requires rerun (at least affected pairings/nodes
  paired + two-bank confirm for acceptance).
- **Current state:** `solo_starter` format and 8×5 starter decks exist (I-50,
  Proposed pending designer sign-off; Underworld uses `und_leader_2` as
  provisional exception). Starter balance is **not certified**; starter spike's
  T-1/Leverage/Crime Lord directions are exploratory hypotheses pending bot
  update and two-bank selection. No starter selection code exists yet. Relevant
  Unresolved: SD-U1..U12, DS-U4..U6, ER-U5/U9, U-15.

Structural invariants S1–S10 (Proposed static gates; see starter spike §3.1):
starter recipe symmetry (S1), starter defaults/exception legality (S2), format
expressiveness/Standard unchanged (S3), tier-cap quota arithmetic (S4), auto-deck
legality/determinism (S5), coalition preset completeness/legality (S6), unlock
graph integrity (S7), content coverage/cost-model invariants (S8), generated
preset reproducibility (S9), tier_1 answer/coverage diagnostics (S10). S1–S10 are
Proposed checks to add to validator/tests; not all exist in this slice.

### 5.3 Workflow B — unfair/degenerate deck detection

Purpose: search the legal deck space for decks that are broken/unfair/degenerate
even when they are not presets, produce reproducible evidence, and turn
confirmed findings into release blockers/regression tests.

Threat taxonomy (Proposed; observable signals): hard rule/engine degeneracy
(errors, invariant violations, max_actions/unfinished, loops, action explosion);
stall/non-clock (long games, deck-out, zero progress); statistical dominance;
matchup polarization; non-interactive/solitaire; deck-out/card-engine abuse;
format/legality exploit (accepted but violates recipe intent); economic/meta
health/diversity collapse; pre-match exploit (should be prevented by
`DeckValidation`).

Proposed fairness thresholds (viewer/audit; calibration DS-U1, M5):

| Criterion | Screen/investigation | Hard confirmation (holdout/two-bank) |
| --- | --- | --- |
| Dominant deck vs field/reference gauntlet | field WR >60% or <40% at n≥40; WATCH >55% or upper CI >60% | lower 95% CI >60% or point >65% (or <35/<40 dud) on two banks; n≥50 cross games/bank or pooled n≥200 CI excluding 60% |
| Polarizing matchup | any matchup outside 35–65% at n≥24 | <30% or >70% confirmed (n≥40 decided/pair, two-bank/CI) |
| First-player dependence | first-player WR outside 45–55% at n≥40 | mirror first >65/<35 confirmed, or as-first >65% at n≥100 |
| Non-games/stalls | deck-out >2% cross or >5% mirrors; avg outside 8–14 target | deck-out >5% any games, avg outside 8–16, mirror avg >20 turns/mirror deck-out >5%, unfinished/max-action |
| Rules/legality/invariants | any mismatch | hard tooling failure: invalid deck/replay/error/invariant — fix before audit counts |
| Loop/degenerate patterns | report diagnostics (actions/game, token/stack counts, zero interaction) | promote only with evidence; engine error/loop hard fail immediately |
| Non-interactive/solitaire | flag candidate | >50% wins non-interactive while field WR >55% after review |
| Diversity/meta | effective archetypes, card coverage | equilibrium share watch >25%, flag >30% or top archetype >50% |

Labels: `PASS`, `STRONG` (inside bands, monitor), `WATCH`, `UNFAIR_FLAG`
(dominance), `POLARIZING_FLAG` (matchup floor), `DEGENERATE_FLAG`
(loop/stall/non-interaction/deck-out). **Strong optimal deck** (best legal
choice inside accepted bands, counterable) is not unfair; only confirmed flags
trigger designer review/ban/nerf, no automatic hotfix. Any confirmed unfair deck
is a release blocker unless waived in `DECISIONS.md`, and enters a permanent
regression suite with canonical deck hash + exact list + seeds.

Search workflow (Proposed): static census (`DeckSpace` counts/exhaustive flag);
exhaustive audit for small spaces (current mono Standard/solo_starter 20 configs
each; all-in shell templates per card; covering/stratified samples + surrogate
for large spaces); seeded pilot paired against field/champion gauntlet; focused
round-robin/evolutionary/coordinate search with co-evolving opponent panel,
novelty/restarts, deterministic RNG/traces; holdout confirmation; reproducible
report (`unfair-deck-report.json`) with deck hash/def, stage, seed, scores/CIs,
matchups, flags, reasons, budget/coverage and exact reproduce command. Certification
semantics: exhaustive spaces exact; sampled spaces certified as "no flag found
within budget B and coverage C; residual risk documented", never proof all decks
fair. False-positive mitigations: holdout seeds committed before search, CI
thresholds + replication, BH-FDR across tested decks, multi-bot, blind
confirmatory run, designer review. False-negative mitigations: multiple restarts,
all-in single-card shells, cover+uniform breadth, exhaustive small spaces,
periodic content-hash reruns, stronger future bots, playtests.

Architecture/plan (Proposed): `src/sim/deck_space.gd`, `deck_catalog.gd`,
`deck_evaluator.gd`, `deck_meta.gd`, `deck_search.gd`, `starter_selector.gd`;
Python `tools/deck_space.py`, `tools/starter_select.py`, `tools/deck_audit.py`,
report rendering; data `data/sim/seed-banks.json`, `deck-archetypes.json`,
`deck-space-requirements.json`, `starter-config.json`; tests in
`tests/unit/sim/deck_space_test.gd`, `deck_meta_test.gd`,
`tests/integration/sim/deck_evaluator_test.gd`, Python tests. Phases: (1) static
counts/DP/sampling/features/hash + Python static census; (2) evaluator/paired
scheduler/meta + starter selection prototype; (3) unfair-deck audit + flag
classifier + gate hook; (4) expansion readiness (dual cards, coalitions, teams/
FFA, multi-bot) after M4/designer decisions.

### 5.4 Solo ladder and coalition matrix (future, plug-in contract)

- **Solo ladder:** data-driven from progression nodes: simulate node preset vs
  player auto-deck for each faction track/step (seeded, same default
  Leader/Doctrine rules, declared bot tier); report per-node player win share
  with CI, escalation trend, unlock uptake/card play rate, legality/determinism.
  Proposed gates: no node <20% or >90% (brick/degenerate) hard; 35–65% sanity
  target reported; escalation trend step 1–2 shouldn't be easier than step 4–5
  without explanation; exact target first-clear rate is Unresolved (SP-Q/U-14).
  Do not reuse competitive faction-parity bands as solo pass/fail. Requires
  designer acceptance of progression data/format (not in repo; only design doc).
- **Coalition matrix:** when M4 dual/coalition content exists, add 20 ordered
  coalition presets (A primary + B secondary) to a round-robin/subset matrix:
  ordered completeness/legality (20/20 hard), cross WR 30–70 confirmed (probe),
  order reversal difference with CI (flag |diff| ≥20 pts or telemetry identical),
  secondary-card use (flag zero secondary plays in sample), first-player/length/
  deck-out reused, plus card/mechanic telemetry for dual cards. Build presets
  via deterministic greedy builder validated by `DeckValidation`, not hand edits.
  Current status: no dual cards; 20 annual base coalition presets were a spike
  simulation only (Proposed direction), not checked-in data; do not start before
  designer decisions/M4 ordering.

### 5.5 Integration contract (no parallel rules)

- `BalanceFormats`/`BalanceSuite` gain a format/deck-source registry (format_id,
  player_count, pod generator, seat construction, deck_source/entrants, roster
  rotation) while `DeckValidation`/`MatchSetup` remain authoritative for legality
  and `BatchRunner`/`BalanceMetrics` remain the only simulation/telemetry path.
- Report schema/seed derivation/diff/gate baseline shared across starter, solo,
  coalition, deck-space artifacts; generated artifacts not committed except
  approved compact baselines/derived deck files.
- Simulation legality property tests, deterministic schedules, seed-bank roles,
  and all-pod coverage tests apply equally to these suites.

---

## 6. Bot and evaluation validity

### 6.1 Bot policy tiers (Proposed)

| Policy ID (versioned) | Implementation | Purpose | Used for balance verdicts? | Gate/use |
| --- | --- | --- | --- | --- |
| `random_legal@1` | `RandomBot` (caller `DeterministicRng`) | Fuzz/invariant/determinism smoke; floor/sanity; cross-bot sanity | Never as sole evidence | Per-PR smoke/all formats; sanity heuristic ≥90% vs random on paired 1v1 (Proposed threshold) |
| frozen baseline policy (e.g., `heuristic_v1@d213039`) | Frozen copy/reference of current bot at baseline snapshot | Historical continuity; quantify policy bias/drift | Only as member of cross-bot set, never alone | Optional sensitivity; reports record hash |
| current default (`heuristic`, versioned) | Current `HeuristicBot` (already extended at `d213039` with mechanics scoring plus sacrifice/processed/exile helpers) | Default balance policy for simulation, gates, reports | Primary | Must pass bot coverage/decision tests; report ID/version/hash |
| alt parameter variants (`heuristic_alt_*`) | Same policy with declared weight/priority variants | Policy-sensitivity envelope; detect weight-dependent conclusions | Validation/sensitivity, not primary gate | Nightly/certify on 2 banks for candidate changes |
| offline oracle/search (optional, offline only) | Deterministic cloned-state 1–2 ply/beam using full state | Exploit/bug finder and upper-bound sanity only; never shipped AI and never used to justify hidden-info balance claims | No (triage) | Targeted rule/exploit probes; explicitly labeled |

Policy rules: all seats in a balance match use the same policy during self-play
(mixed-policy is harness sanity, labeled separately); every report records
policy ID/version/hash (implemented `bot_policy`), content/engine hashes, seeds,
max_actions; **never tune content from one bot and one seed bank** — require
direction agreement across ≥2 policies and ≥2 banks or label result bot-specific
and fix bot/measurement first. `P-13` (one heuristic + random for alpha;
additional difficulty tiers later) is respected: these are evaluation policies,
not shipped difficulty levels.

### 6.2 Closed-vocabulary coverage and bot behavior contract

**Hard prerequisite before trusting mechanics/card/faction balance:**

1. Iterate the closed schema/engine effect-op vocabulary; every op must have an
   explicit bot scoring branch or documented "intentionally neutral" decision
   plus unit test; adding an op to engine/schema without updating bot tests must
   fail CI. Same for `TARGET_CARD_OPS`/`TARGET_PLAYER_OPS` and `each` variants
   (`deal_damage`, `deal_damage_to_player`, `modify_stats`, `discard_random`,
   `add_debt`, etc.).
2. Trigger/ability value: at minimum card value/deploy/keep/process/attack
   heuristics must account for visible ability text effects for static,
   triggered, and activated abilities using ops/triggers from content data (no
   hardcoded content IDs); each trigger type maps to a frequency/value policy
   or documented ignore. Token valuation derives from runtime/token table, not
   card IDs.
3. Mechanics-aware behaviors required in tests (from bot spike §4.2): tokens
   (set token-only Operations; value bodies/setup tokens), Shield (damage/lethal/
   block math includes shield; shield persistence/cost), Debt (value target
   primary capacity/paid vs forgiven; never self-Debt positive), Pin (value by
   target/ready/attack timing; pinned units excluded from blocker pool; clears at
   victim Start Phase), recovery (only own graveyard units; don't overvalue),
   self-damage (never self-eliminate unless opponent eliminated first; tests at
   low life), discard each (value opponent hand count), combat triggers (account
   for visible attacked/attack_declared effects), processing/curve (keep utility
   units; prefer legal curve over processing fodder; process only surplus/low
   value unless ramp/deck value exceeds), deterministic canonical tie-break
   comparator (document action priority not raw lexicographic digits).
4. Hidden-information isolation tests: construct two states with identical public
   view but different opponent hidden hand/deck; bot decision must be identical.
   Audit `PlayerView` for leaks found in spike (seed exposed to every seat;
   attacker saw defender face-down `operation_trigger` instance_id/trigger/
   context). Fix/verify before network reuse and add redaction regression tests
   per pending type/seat. Current status: RESET-03 removed `seed` from
   `PlayerView` and redacts non-owner `operation_trigger`/`ability_trigger`
   pending decisions; regression suite lives in
   `tests/unit/core/player_view_hidden_info_test.gd`; network-payload audit
   remains pending M6.
5. Determinism/fuzz: same view/legal → identical action; deterministic full-seed
   replay hash identical across fresh process; random bot honors caller RNG;
   ban unseeded randomness/time in core/ai/sim via existing tests/static grep;
   fuzz random legal actions and randomized bot views for legality/no mutation on
   reject/invariants after every action.
6. Bot version provenance: reports include `bot_policy.id/version/hash`; after
   any bot change re-baseline and never compare tuned-new-bot vs old-bot as a
   content effect.

Current tree at `d213039`: `HeuristicBot` includes scoring for the five I-48 ops
plus sacrifice/processed/exile/generic capacity modules and targeted tests for
those mechanics. That is helpful implementation progress, but the framework does
not treat any snapshot as certified until the closed-vocabulary coverage test and
listed probes exist and pass; weights remain uncalibrated. Bot spike's early
measured bias (e.g., never setting Spare Parts/Counterattack; Shield-blind;
self-lethal activation) is historical motivation; re-run baseline after bot
coverage is verified.

### 6.3 Invariants, replay, and hidden-info checks

- Extend `BatchRunner._invariants_hold` and tests to cover all currently
  implemented mechanics: life ≥0, shield ≥0, debt ≥0, 0 ≤ available ≤ capacity,
  capacity ≥0, unique zones/card ownership/zone matches, tokens never in
  deck/hand/graveyard/processing/operation/leader_zone and `is_token` only on
  battlefield, pinned only on battlefield unit/leader, operation zone only
  operations, leader zone only leaders, pending decisions valid/controller alive,
  no stale pending sources, monotonic state/next ids/event seq, elimination
  cleanup, team/FFA victory rules. Any invariant failure/crash/unmatched replay
  is P1 bug + permanent regression.
- Replay checks: same seed + action list reproduces canonical event log/state
  hash; fresh-process double-run for fixed seeds per policy/format; PR smoke
  includes 1–2 replay checks; release includes replay requirement.
- Fresh-process determinism is tested through `balance_suite_test`
  JSON equality; report JSONL/JSON should be byte-reproducible for same inputs
  (no timestamps in canonical report).

### 6.4 Cost-model calibration and outlier loop

Cost model (`tools/card_cost.py`, `data/sim/card-cost-model.json`) is a
deterministic pricing-consistency tool, not a win-probability oracle. Known
issues from spikes (historical snapshot; verify current content): `_effect_scope`
fallback maps self-benefit ops to `any_unit` 1.1x while `gain_shield` maps to
`self` 0.8x; keyword `cost_points_per_amount` diverges from template effect
points across keywords (e.g., Fortify/Overclock/Formation high multiples,
Brokerage/Exploit low); Doctrine persistent effects unpriced/activation points
clamped; `ceil` MV cliffs produce large negative gaps; static/activated/`each`
weights flat and board/player-count blind; model totals can be inverted vs
simulated strength. Do not use raw model efficiency to rank cards or infer
balance.

Calibration loop (Proposed): propose weight/scope/keyword-template changes →
update deterministic cost model (`card_cost.py --apply`/`--check`; never
hand-edit costs; remember `--apply` writes generic = MV−1 + 1 faction pip and
rules text cost words must be updated manually) → content validator + scenario
probe → bot coverage tests (must precede trusting play telemetry) → paired quick
simulation across bot ensemble and two seed banks → outlier report; accept only
if cost-model coherence/outlier count improves without breaking hard bands/
faction identity; record decision/evidence. Fix obvious scope/default drift and
keyword-template divergence first; add explicit per-keyword multiplier or derive
from templates, Doctrine persistent budget line, and weight/rounding review.

Outlier reporting (`tools/balance_outliers.py`, Proposed) consumes reports +
cost model + content + scenario probe and emits Markdown/JSON:
- Cards: cost/MV/points/efficiency, drawn/played/processed/discarded, controller
  WR raw + CI + within-faction residual, play rate, never-played flag, cost-vs-
  empirical residual; flags `never_played`, `skewed_wr`, `undercosted/efficient+
  overperforming`, `overcosted/inefficient+unplayed`, `high mechanic impact`.
- Leaders/Doctrines: WR CI (n≥40), activation/mirror counts, setup bonus,
  matchup splits, within-faction/faction baseline flags.
- Mechanics: per-faction per-game counters, usage vs win correlation, utilization/
  waste/failure counters, dead/dominant mechanic flags.
- Cost model: scope/default-scope violations, keyword/template ratios, unpriced
  Doctrine persistent effects, rounding cliffs/gaps >1.5 points, MV cliffs.
Mandatory triage loop before content change: detect CI-aware across bots/seeds →
replay anomalous seeds and inspect bot decisions/events → verify rules probes
and card breakdown → classify `{rules bug/exploit, bot artifact, cost-model
weight, content power, structural/matchup, variance}` → smallest reversible fix
→ paired re-run across bots/seeds + regression test → document. Also keep
scenario probe as **coverage/regression harness**, not magnitude/power ranking.

### 6.5 Mechanics acceptance criteria and evaluation metrics

For I-48 mechanics (still **Proposed pending designer confirmation**) and later
mechanics additions, acceptance criteria are Proposed and calibrated at M5; see
bot spike §4.6 for full table. Core expectations:

| Mechanic | Acceptance criteria (Proposed) | Required telemetry |
| --- | --- | --- |
| Tokens | Viable faction/leader in band; no infinite loop/board explosion; tokens never graveyard/hand; blocking/formation interactions understood; Spare Parts condition fix regression stays | tokens_created by source/setup, tokens_destroyed, tokens_blocking/damage, max battlefield tokens, token flag in unit_destroyed |
| Shield | Shield decks don't stall (mirror mean ≤16–20 turns, deck-out ≤5%); doesn't nullify archetypes; designer decides persistence/cap/decay and "loses life" wording vs damage | shield_gained by source, shield_absorbed (now aggregated), damage_to_life vs shield, final shield, absorbed share |
| Debt | Measurable victim resource cost (paid/added target, win shift when paid ≥2); bot values it; designer decides unpaid forgiveness/primary-only | debt_added, debt_paid, debt_forgiven (now aggregated from debt_collected), source, capacity at collection |
| Pin | Meaningful use/target value/follow-up; clears at victim Start Phase; rules clarity on next attack; bot excludes pinned blockers | units_pinned, target kind/value, attacks/blocks prevented, pin cleared events |
| Graveyard recovery | Succeeds when units present; recovered cards replayed at non-trivial rate; no loop/deck-out abuse | recover_attempts, cards_recovered, recover_noops_empty_graveyard, recovered_cards_played, source |
| Self-damage/life cost | No bot self-eliminations from life-cost actions; life totals/source tracked | life_lost by source/card, self_eliminations, bot tests |
| Operations | Set/resolved/failed/consumed tracked; one-shot consumption documented; no never-played operation cards after bot fix | operations set/resolved/trigger_failed/consumed by card; set/played; exhausted vs failed |
| Combat/triggers | Attack decisions include visible attacked/attack_declared effects; shield-aware lethal/block; formation/ambush telemetry | existing attack/block/damage counters + trigger resolutions by type/source, lethal/trade audit, lengths |

Broader macro/economy/pacing metric definitions and Proposed bands (from
economy spike; diagnostics unless promoted after calibration): O1 faction
non-mirror WR, O2 unordered matchup WR, O3 cross first-player WR, O4 mirror
first-player WR, O5 game length mean/quantiles/mirror split, O6 deck-out rate
(≤2% target, >5% hard flag), O7 elimination mix/integrity (life-zero ≥95%,
0 draws/errors); E1 capacity curve/RampExcess (`R_t = cap_t − t`; non-ramp R_t
in [−1,1] for t=3..6; ramp faction R4 0–1.5, R5 1.0–2.0; investigation R5>2.5,
hard R4>3/R5>4; slow tail per-game R5>8); E2 ramp source mix (non-ramp zero
non-process gain; ramp process ≥50% of growth); E3 mana utilization U =
spent/(spent+unspent end) (0.70–0.92; watch <0.60 or >0.95; zero-spend turns
≤10%, ≥4 unspent turns ≤10% target); E4 processing rate (0.55–0.90/own turn;
non-ramp <0.55 missed processing); E5 card flow/draw (last-turn deck ≥8 target,
watch <6); E6 board/damage clock (units/power at t3/t5/t8; damage/own turn
~2.0–4.5; board stall/clog flags); D1 Shield budget (absorbed ≤35% attempted
target, >50% flag; Gov mirror mean ≤20 player-turns/deck-outs ≤1/16; current
observed mirror 28–31 turns/21.9% deck-outs is a hard pacing target); D2 Debt
budget (payment rate ≥80%; meaningful volume ≥1.5/game in Debt matchups, mana
tax ≥4%; paid/forgiven currently tiny 0.29–0.95/game in tier_1); D3 token budget
(no loop; ≤6/game avg target, >8 flag; board units t5 ≤6); D4 removal/
Operation answerability (every set Operation class has ≥1 legal answer, tier_1
has permanent removal; current snapshot has zero answers to set Operations in
50-card pool); C1 cost-model coherence (mean abs gap ≤1.0, keyword ratio ≤1.5x
with documented multiplier, no unscored fallback ops, no clamped Doctrine
points); C2 bot/coverage prerequisite (100% ops scored/exercised; currently
must be verified, not assumed). Note O/E/D/C values are **diagnostics**; outcome
gates (O1/O2 etc.) decide release. Volatility/ramp attribution needs per-turn
telemetry (not yet implemented; Next Phase). FFA/team metrics use per-seat
shares/rounds and fair-share baselines, not 1v1 calibration.

---

## 7. Roadmap, files/modules, tests, and open decisions

### 7.1 First slice — implemented now (for reference)

| Area | Implemented files/behavior | Tests |
| --- | --- | --- |
| Shared statistics | `tools/balance_stats.py`: Wilson/normal intervals, sample-size/power, exact binomial power, McNemar/paired summary/table/difference CI, BH-FDR, standardized effect, band/two-bank decisions, distribution summary | `tools/tests/test_balance_stats.py` (19 tests) |
| Report diff/baseline | `tools/balance_diff.py`: metadata comparability, CI-aware deltas across formats/factions/matchups/teams/first-player/length/deck-out/rosters/cards, paired JSONL McNemar/turn deltas, compact baseline snapshot, optional regression exit | `tools/tests/test_balance_diff.py` |
| Telemetry/report schema | `src/sim/balance_metrics.gd`: card `discarded`; `shield_absorbed`, `debt_paid`/`debt_forgiven`, elimination reason counters; victim attribution for shield/discard. `src/sim/batch_runner.gd`: `end_reason`, `seat_end_reasons`, `deck_out`, `deck_out_seats`; max_actions/unfinished/error labels. `src/sim/balance_records.gd`: JSONL record construction, end/ length distribution stats. `src/sim/balance_suite.gd`: schema v2 metadata, seed bank/options, end reasons/deck-out/turn+action stats, ITT drawn games, by-faction seat denominators, game records, roster aggregates | `tests/unit/sim/balance_suite_test.gd`, `tests/unit/sim/batch_runner_test.gd` |
| Report/CLI | `tools/balance_report.gd`: `--games-out`, `--bank-id`, records collection; `tools/balance_report.py`: provenance hashes, `bot_policy`, schema version, `games.jsonl` default, `--games-out`, `--skip-games-jsonl`, `--bank-id`, `--write-baseline`, metadata persisted in JSON/MD | `tools/tests/test_balance_gate.py` additions (`BalanceReportFoundationTests`) |
| Renderer | `balance_report_render.py`: shared stats, fixed matchup decided denominator, provenance/end-reason/turn-distribution lines, ITT card columns, play rate/win-when-drawn | same |
| Gate | `balance_gate.py`: shared Wilson CI in rate details; new optional kinds `deck_out_rate`, `game_length_distribution`; turn_stats in `avg_turns` details; existing release config/gates unchanged | `tools/tests/test_balance_gate.py` additions |

Explicitly untouched in this slice: `docs/balance-spikes/*`, `data/generations/
gen-01/**`, `data/decks/**`, `data/formats/**`, `data/sim/release-requirements.
json`, rules/engine/content behavior, CI workflows. Site generation unchanged
(therefore no site check update expected).

### 7.2 Next phases (Proposed; not started)

| Phase | Scope | Files/modules/config/tests/workflows | Dependencies/gate |
| --- | --- | --- | --- |
| **Phase 1 — Measurement completion & seeds** | Hashed `BalanceSeeds.seed_for` + golden tests; bank registry `data/sim/seed-banks.json` (smoke/dev-a/b/c/confirm-a/b/holdout); order-independent format/subset seeds; report schema JSON + fixture tests; verify/fix remaining telemetry gaps (setup persistent effects, shield/debt source counters if needed, per-game optional telemetry, game record stats); update TESTING.md docs | `src/sim/balance_seeds.gd` (+ test vectors); `BalanceSuite` seed calls; `data/sim/seed-banks.json`; `data/schemas/balance-report.schema.json` + tests; `tools/balance_stats.py`/`balance_diff.py` extensions (bootstrap/cluster when JSONL available); `tools/balance_report.py` profile flags (`--profile smoke/pr/nightly/release/certify`), shard args/merge; docs `TESTING.md` | Designer OK to change seed derivation/baseline impact (or keep legacy optional); quality-gate |
| **Phase 2 — Gate v2 & CI profiles** | Requirement `severity`/`statistical_mode` (`point`/`ci_exclusion`/`two_bank_same_side`), `min_banks`, `confirmation_required`, `inconclusive`, confirmation runner; closed-vocabulary scenario coverage; bot op coverage hard test; `unplayed_card_rate`/`card_play_rate` diagnostics; config schema version 2; separated Hard/Investigation/Inconclusive render; exit statuses; PR path-filtered smoke + nightly workflow + release confirmation/sharding | `tools/balance_gate.py`, `balance_report_render.py`, `data/sim/release-requirements.json` v2 (Proposed), `src/sim/scenario_probe_vocab.gd`/`ScenarioProbe` closed vocab compare, `tests/unit/ai/heuristic_bot_test.gd` + bot coverage test, `src/ai` coverage glue, `.github/workflows/` (ci path filter or new `balance-pr.yml`, `balance-nightly.yml`, `balance-gate.yml`), docs `TESTING.md` §3.2/§7/§9, `DECISIONS.md` notes | Designer decisions U-B1/U-B2/U-B3/U-B4/U-B5/U-B6; CI budget approval |
| **Phase 3 — Bot & mechanics validity** | Bot policy tiers/versioning (`heuristic_v1` frozen baseline ref, `heuristic_alt` variants), hidden-info redaction audit/fixes (`PlayerView` seed/operation_trigger pending) + regression suite, invariant/fuzz extensions, `tools/balance_outliers.py` (cards/Leaders/mechanics/cost-model diagnostics), cost-model scope/keyword/Doctrine pricing calibration loop, mechanics acceptance tests/telemetry, re-baseline on 2 banks, bot-policy sensitivity envelope | `src/ai/*.gd` (scoring/coverage/alt params), `src/core/state/player_view.gd` if redaction fixes needed, `src/sim/balance_metrics.gd`/`balance_suite.gd` telemetry, `tools/balance_outliers.py`, `tools/card_cost.py`/`data/sim/card-cost-model.json`, tests (`heuristic_bot_test`, player_view hidden-info, invariants/fuzz, mechanic regressions), docs/cost notes, `data/sim/baselines/` first snapshot | U-B4, designer mechanics confirmations (I-48 open questions: Shield persistence/lose-life wording, Debt forgiveness/primary-only, Pin timing, token block/triggers, Operations one-shot), U-13 cost policy; re-baseline baseline commit policy U-B8 |
| **Phase 4 — Deck-space static foundation + starter selection** | `DeckSpace` exact count DP/enum/stratified/cover/sample/features/hash/neighbors; `DeckCatalog`/deck data; `DeckEvaluator` paired scheduler over arbitrary deck entrants; `DeckMeta` payoff/CIs/meta-share/diversity; Python `tools/deck_space.py` counts/sample/features; static census for Standard/`solo_starter` (+ `solo` only if DS-U3 accepted); legality property tests; Workflow A starter selection prototype on current 20 configs (pilot/holdout), scorecard/report/re-derivation; `data/sim/deck-archetypes.json`/`starter-config.json` | `src/sim/deck_space.gd`, `deck_catalog.gd`, `deck_evaluator.gd`, `deck_meta.gd`, `starter_selector.gd`; `tools/deck_space.py`, `tools/starter_select.py`; data configs (schema-validated); tests `deck_space_test.gd`, `deck_meta_test.gd`, evaluator integration, Python static counts; BalanceSuite/Formats deck-source registry. | Designer decisions DS-U3/DS-U4/DS-U5/DS-U6, SD/ER starter decisions, M4 timing; quality-gate static, nightly/manual starter selection |
| **Phase 5 — Unfair-deck audit + solo/coalition suites** | `DeckSearch` (extremes/all-in shells/cover/coordinate/evolution, meta game), `tools/deck_audit.py` flag classifier/holdout confirmation/reproduce command/regression fixtures, `deck-space-requirements.json`; explicit solo ladder and coalition preset matrices/data once progression/M4 content exists; `starter_balance.py`/`solo_balance.py`/`coalition_balance.py` unified seed/schema/gate/report; release `deck_space_audit` requirement; update docs | `src/sim/deck_search.gd`; `tools/deck_audit.py`, `tools/starter_balance.py`, `tools/solo_balance.py`, `tools/coalition_balance.py`; `data/sim/deck-space-requirements.json`; tests/regression fixtures; BalanceSuite/Formats deck catalogs; CI release hook | DS-U1/U2/U7/U8/U9, SP-Q/U-14, M4 content Progression data; release gate/manual review |

Ordering note: Phase 1/2 report/seed/gate foundations are independent of
designer balance thresholds and safe to implement incrementally once threshold
choices are accepted; Phase 3 bot validity should precede content tuning; Phase
4/5 deck-space and solo/coalition depend on designer acceptance of `solo`
format, progression data, and M4 content ordering (do not start dependent work
early).

### 7.3 Open designer decisions (`Unresolved`)

Existing local IDs from the spikes remain authoritative in their reports; this
framework groups them and adds new local IDs (`BF-U*`) for first-slice
integration choices. None is silently resolved here.

| ID group | Decision needed | Why it matters / default temporary assumption |
| --- | --- | --- |
| **U-B1 (P-12/U-07), ER-U1/ER-U2, SD/DS thresholds** | Final investigation targets and hard release bands: keep/tighten/widen? Adopt recommended calibrated hard defaults (e.g., first-player 40–60, Leader/Doctrine 20–80 at n≥24/bank, card 15–85 confirmed; deck-out >5% hard)? | Determines false-fail/false-pass trade-off and tuning direction. Temp assumption: keep current `release-requirements.json` bands unchanged; new defaults Proposed for Phase 2 acceptance. |
| **U-B2** | Release blocking policy: Option B (580-game screen + confirm on failure) vs Option A (two-bank statistical certification) vs current single-bank point gates; acceptable false-fail; is explicit `inconclusive`/manual-review state allowed; who signs off re-baselines/exceptions? | Biggest gate semantics decision. Temp assumption: current gate stays as-is; new modes/confirmation implemented behind config in Phase 2, Option B recommended. |
| **U-B3 / DS-U8** | CI runtime budgets and approval for PR path-filtered smoke, nightly schedules, sharding/confirmation; threshold for exhaustive vs sampled deck audits | Affects CI minutes/workflow architecture and sample sizes. Temp assumption: no workflow changes in this slice; document proposed profiles/budgets. |
| **U-B4 / DS-U7 / P-13** | Bot authority/tiers: is closed-vocabulary bot coverage + hidden-info tests mandatory for release? Is a second policy required at release or nightly/certify only? Freeze/reference baseline policy? | Single-bot conclusions may be artifacts; affects bot changes/re-baseline cost. Temp assumption: current expanded `HeuristicBot` is primary; coverage contract Proposed hard; multi-bot sensitivity nightly/certify. |
| **U-B5 / ER-U4 / D1–D3** | Deck-out/Shield/Debt/token/pacing thresholds and whether economy metrics (ramp excess, utilization, Debt payment, Shield absorption) are diagnostics or release-blocking; Shield persistence/cap/lose-life semantics; Debt unpaid forgiveness; Pin timing; token triggers/one-shot Operations | Core mechanics remain Proposed (I-48); tuning and telemetry criteria depend on designer rulings. Temp assumption: keep current mechanics behavior; collect telemetry/diagnostics; do not auto-fail on economy metrics until calibrated on two banks post-bot-fix. |
| **U-B6** | Leader/Doctrine/card measurement budget: spend extra release games on roster/card matrices or keep them diagnostic/screen-only? | Improves B6 coverage but increases runtime. Temp assumption: keep current release sample; mark small-n checks diagnostic in Phase 2. |
| **U-B7 / SD-U1..U12 / DS-U1..U6 / ER-U3..U10 / SP-Q** | Starter/solo/coalition/dual-card/deck-space policies: starter recipe/exception (SD-U1/U4, ER-U5/U9), starter scorecard weights/identity/retention (DS-U5/U6), auto-deck progression and solo targets (SD-U5..U10, U-14), coalition preset count/order/dual content (P-11/U-04), deck-space fairness thresholds/strong-vs-unfair policy (DS-U1/U2), `solo` format acceptance (DS-U3), operation targeting/removal/answerability (ER-U6), cost/tier policy (U-13/ER-U8/U10), first-player compensation (ER-U2) | Blocks Phase 4/5 and content tuning; many already logged in `DECISIONS.md` (U-13/U-14/U-15/U-07). Temp assumption: current I-50 decks/format stay provisional; no starter/card/coalition content changes in this slice; framework supplies measurement/selection, designer decides policy/identity. |
| **U-B8 / U-B9 / BF-U1** | Baseline commit policy: commit compact summaries under `data/sim/baselines/` vs artifacts only; who approves baseline updates; how intentional balance exceptions/waivers are recorded in gate artifacts vs config re-baseline commits | Needed for diff/trend workflow. Temp assumption: baseline tooling writes requested path; nothing committed now; no waivers auto-applied. |
| **BF-U2** | Adopt report schema v2 / provenance hashes and new `--games-out` default behavior as canonical? | Implementation changes in this slice are backward compatible and tested; if designer wants a different schema naming/artifact policy, adjust before committing baseline files/CI. Temp assumption: v2 fields additive; existing readers ignore new keys. |
| **BF-U3** | Adopt `tools/balance_stats.py`/`balance_diff.py` as canonical shared modules and later gate modes (including two-bank decision helpers); whether to update `TESTING.md`/`DECISIONS.md` and CI workflow in a follow-up PR | Keeps docs/CI in sync with implementation; no rules impact. Temp assumption: these modules are analysis-only foundation; docs integration in follow-up per this framework. |

### 7.4 Suggested docs/CI integration steps (follow-up, not done in this slice)

1. Add a `DECISIONS.md` implementation entry recording the first-slice
   telemetry/report schema/stats/diff foundation (suggested I-51) and Proposed
   framework acceptance status; keep designer decisions U-* unresolved.
2. Update `TESTING.md` §3.2/§7 with new commands:
   `python tools/balance_report.py --profile quick --bank-id dev-a --out-dir reports/balance`
   (writes `games.jsonl` + provenance metadata), `python tools/balance_diff.py
   --before ... --after ... --games-before ... --games-after ... --out-dir ...`,
   `python tools/balance_diff.py --snapshot ... --out ...`, and note new gate
   kinds/profile proposals as available/planned.
3. Add `data/schemas/balance-report.schema.json` + fixtures and wire schema
   validation into Python tests/CI in Phase 1 (report JSON and gate JSON/JSONL).
4. Keep `quality-gate` fast; it already runs the new unittest files via
   `unittest discover`. Add path-filtered PR smoke and nightly workflow only
   after designer approval of U-B3/U-B2; ensure release workflow uploads
   `games.jsonl` + report + gate artifacts (already uploads whole out-dir once
   report writer emits games.jsonl).
5. Add baseline snapshots folder/readme only after U-B8 policy; never commit
   generated reports/caches; README in `data/sim/baselines/` describing generation
   command, hash invalidation, and approval rule.
6. Close documentation gaps in `docs/playtest-guide.md`/`TESTING.md` where old
   commands/flag thresholds diverge from shared stats/gate config; point to this
   framework and `docs/balance-spikes/*` as historical evidence rather than
   current verdicts.

---

## 8. Quick reference: commands and artifacts

```bash
# Full local quality gate (content validation, cost/site checks, Python tests,
# gdformat/gdlint, headless import/tests, smoke)
python tools/ci.py

# Balance report with provenance metadata + per-game JSONL + optional baseline
python tools/balance_report.py --profile quick --bank-id dev-a \
  --out-dir reports/balance --write-baseline data/sim/baselines/gen01-quick.json

# Re-evaluate an existing report against release requirements
python tools/balance_gate.py --report reports/balance/balance-report.json --out-dir reports/balance-gate

# Compare reports (CI-aware deltas) and optional paired per-game JSONL
python tools/balance_diff.py --before reports/base/balance-report.json \
  --after reports/cand/balance-report.json --out-dir reports/diff
python tools/balance_diff.py --before reports/base/balance-report.json \
  --after reports/cand/balance-report.json \
  --games-before reports/base/games.jsonl --games-after reports/cand/games.jsonl \
  --out-dir reports/diff

# Compact baseline snapshot
python tools/balance_diff.py --snapshot reports/balance/balance-report.json --out reports/baseline.json
```

Artifacts:

- `balance-report.json` — canonical deterministic aggregate report (schema v2
  metadata + telemetry).
- `games.jsonl` — one compact per-game record per scheduled faction/roster game.
- `scenario-probe.json` — copied scenario probe sidecar (content/vocabulary
  coverage; still content-derived list before closed-vocabulary Phase 2).
- `balance-report.md` — human-readable report with provenance, distributions,
  end reasons/deck-out, ITT card table, provisional flags.
- `balance-gate.json` / `balance-gate.md` — gate results with CI details and new
  requirement-kind support; existing release requirements/config unchanged in
  this slice.
- `balance-diff.json` / `balance-diff.md` — comparability/metadata, metric
  deltas with CIs, paired JSONL summaries, optional regression findings.
- `balance-baseline` JSON — compact metadata + metrics snapshot for reviewed
  baselines (not generated into the repo by default).

This document remains **Proposed**. Update it together with `DECISIONS.md`,
`TESTING.md`, gate config/schema, and tests whenever thresholds, statistical
modes, telemetry fields, seed derivation, or workflow policies are accepted or
changed.
