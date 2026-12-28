# RESET-17A — Library Hooks Pack A: Player Counters, Debt, Ward, Pin, lose_life, Start Pipeline

**Status:** Implementation record for accepted reset scope (D-02 Debt, D-03 Ward / `lose_life`, D-04 Command/Leverage, D-08 starting life/initiative; `CANONICAL_LEXICON.md` §1.2–1.3, §3.2.1–3.2.4, §3.3, §3.5, §3.7, §3.12; edge cases E-01..E-05, E-22, E-23).
**Modules (new):** `src/core/library_hooks/player_counters.gd`, `debt_hook.gd`, `ward_hook.gd`, `status_hooks.gd`, `life_hook.gd`; `src/sim/scenario_probe_hooks.gd` (deterministic hook probes).
**Integrated:** `src/core/turn_flow.gd` (Start S1–S9 / End E3 / legacy isolation), `effect_executor.gd` (damage path, `lose_life` player selector, `add_counter`/`remove_counter`/`add_status`, player-target `deal_damage`), `effect_targeting.gd` (player selector/validation/targets), `event_emitters_hooks.gd` (Debt/Ward/overflow emitters), `event_emitters_state.gd` / `event_emitters_combat.gd` (canonical debt/overflow/life/damage events), `checkpoint.gd` (unchanged damage/cleanup path), `cost_manager.gd` (`spend_counter` → `PlayerCounters`, `lose_life` cost → `LifeHook`, Exert emits canonical `unit_committed`), `combat_actions.gd` (combat damage → Ward absorption), `elimination.gd` (E-23 cleanup), `state/game_state.gd` (reset rules fields), `state/player_view.gd` (public counters + Debt projection), `match_config.gd` / `src/content/match_setup.gd` (format config consumption), `src/sim/balance_metrics.gd` (canonical hook telemetry), `src/sim/scenario_metrics.gd`, `src/sim/scenario_probe.gd`.
**Registry / schema / tooling:** `data/content/effect-vocabulary.json` 0.7.0 (Debt/Ward events `emitted`; player counters, `pinned`, `add_counter`, `remove_counter`, `add_status` `implemented`; zero quarantined gaps), `data/schemas/{common,schema-v2/common,source/common}.schema.json` (`add_counter`, `remove_counter`, `add_status`, effect `counter`/`status`/`cause`), `data/sim/card-cost-model.json` (`add_counter_per_point`, `remove_counter_per_point`, `add_status`), `tools/card_cost.py`, `tools/content_compile.py` (effect ordering/render), `tools/tests/test_vocabulary_drift.py` (quarantine burned down).
**Legacy isolation:** `GameState.rules_mode` defaults to `"legacy"` and is omitted from serialization while legacy. Legacy 56-card matches keep the legacy Start pipeline, forgiving uncapped Debt, and persistent Shield (isolated legacy flag path); golden replay hash stays `58ddd8f15b048859b4be98e08e9d08493606868850ec82af12d472ec455efabf` (verified `tests/unit/core/golden_replay_test.gd`). Legacy Debt/Shield no longer emit alias event names (`debt_collected`, `shield_absorbed`); legacy collection emits canonical `debt_paid`/`debt_unpaid` and legacy Shield absorption emits canonical `ward_absorbed` with legacy payload fields, while legacy rules are unchanged. Reset mode is enabled by reset formats (`standard_reset`, `solo_starter_reset`; tags include `reset`) or explicit match config `rules_mode: "reset"`.

## Player counters and currencies

`player.counters` (RESET-12 map) is the canonical public counter state; `debt`/`shield` keep legacy scalar aliases. `PlayerCounters` wraps `DerivedState` add/remove/spend with launch caps and overflow logging:

| Counter | Cap | Behavior in reset mode | Events |
| --- | ---: | --- | --- |
| `debt` | 3 | persists until paid; excess ignored, never life loss; self-Debt allowed when directed at self | `counter_added` + `debt_added`; overflow `debt_overflow` |
| `ward` | none | player-only; accumulates; absorbs combat/effect damage 1:1 pre-life; expires active player's S6 | `counter_added` on gain; `ward_absorbed`/`ward_expired` (+ generic counter events) |
| `command` | 5 | persists; spendable via `spend_counter` cost atomically (no partial/substitution) | `counter_added` (overflow field); `counter_removed{reason:"cost"}` |
| `leverage` | 6 | persists; spendable via `spend_counter` cost; cap overflow logged | `counter_added`; overflow `leverage_overflow`; `counter_removed{reason:"cost"}` |

- `add_counter`, `remove_counter`, and `add_status` are implemented in `EffectExecutor` (player and card counter maps; only launch status `pinned` accepted). `add_counter`/`remove_counter` resolve player vs card target from the counter metadata scope; `lose_life` (and `gain_life`) support an optional player selector while targetless legacy use remains controller-only.
- Cost integration: `spend_counter` goes through `PlayerCounters.spend_counter`; `lose_life` cost goes through `LifeHook.lose_life` with `cause:"cost"`; Exert commit emits canonical `unit_committed{reason:"exert"}`.

## Debt rule (D-02, LEX §3.2.1)

- **Add:** `DebtHook.add_debt`/`PlayerCounters` caps at 3, logs `debt_overflow` for the ignored excess (event payload has requested/overflow/counter_after), emits `debt_added` once per resolution for the amount actually added (with payer seat, cause).
- **Start S7 collection:** `DebtHook.collect_at_start` auto-pays `min(Debt, primary available)` with no prompt, no underpay, no generic/secondary resources; emits at most one `debt_paid` (amount paid) and one `debt_unpaid` (amount unpaid) per payer per S7 (both on partial payment). Each unpaid point applies 1 `lose_life` via `LifeHook` and emits one `life_lost{cause:"debt"}`; Debt persists with only the paid amount removed.
- **Elimination:** life loss in S7 triggers elimination immediately; if the active player is eliminated, the turn ends before S8 start triggers and `advance_to_next_turn` moves to the next living seat (or ends the game). Elimination cleanup removes Debt/Ward/Command/Leverage and resources.
- **Card-driven payment:** `remove_counter` for `debt` (or `DebtHook.pay_debt_card`) reduces Debt up to the requested amount and emits `debt_paid` with `cause:"effect"` (no life loss).
- **FFA scope:** default card/keyword selectors are defending/target player; `each` is only used when explicitly authored; no per-attack `each opponent`.

## Ward rule (D-03, LEX §3.2.2, E-04/E-05)

- Player-level only; damage to units/Leaders never consults Ward.
- `EffectExecutor.apply_damage_to_player` routes all combat and effect player damage through `WardHook.absorb_damage`: Ward absorbs 1-for-1 before life loss and emits `ward_absorbed` (before `damage_dealt`, which also carries `ward_absorbed`). `lose_life` (Debt/effect/cost) uses `LifeHook` and never touches Ward.
- Multiple gains accumulate; no cap. Expiry at **Start S6 of the warded player's next turn** emits `ward_expired` before S7 Debt and S8 `turn_started`; Ward gained during an opponent's turn covers that round then expires at the warded player's next S6.
- Legacy Shield stays behind the legacy flag path; `WardHook.absorb_damage` checks Ward first and then legacy Shield only if present (engine safeguard E-05; never in reset state). Reset mode rejects legacy `gain_shield` (`LEGACY_OP_IN_RESET`).

## Pin / status cleanup

- `add_status` (status `pinned`) pins an opposing unit/Leader via `StatusHooks`/`DerivedState`; re-pinning does not stack or emit another `status_added`; pinned cards cannot attack/block but can be targeted and use abilities.
- Start S5 clears Pin with `status_removed{reason:"start_s5"}`; leaving the battlefield clears it via `ZoneMover` (`status_removed{reason:"left_battlefield"}`).

## `lose_life` vs damage

- `LifeHook.lose_life` applies direct life loss with life floor 0, emits canonical `life_lost{seat, amount, cause}` (causes `debt`, `effect`, `cost`; reserved `edict` never emitted — D-11), and triggers the immediate elimination checkpoint. It bypasses Ward and legacy Shield.
- Effect ops: `lose_life` supports a player selector (`target.any_opponent`, `self`, etc.) and `each`; targetless legacy `lose_life` remains controller-only. `deal_damage`/`deal_damage_to_player` deal damage (Ward-absorbed), never life loss. `life_gained` continues through the canonical emitter.

## Start Phase pipeline S1–S9 (reset mode, LEX §3.7)

| Step | Reset behavior |
| --- | --- |
| S1 | `phase_started{phase:"start"}` |
| S2 | Refresh resources (`available = capacity`) |
| S3 | Second-player initiative bonus when active seat is designated initiative seat and fewer than `second_player_bonus_capacity_turns` bonuses applied: +1 temporary primary capacity & +1 available, emits `resource_capacity_gained{source:"initiative"}`; recorded on `player.turn.initiative_bonus` |
| S4 | Reset `has_processed`/`doctrine_activated` and `LimitsLedger.reset_for_turn` |
| S5 | Ready battlefield cards (committed→ready emits `unit_ready`), end summoning sickness, clear Pin (`status_removed`) |
| S6 | Ward expiry (`ward_expired`) |
| S7 | Debt auto-pay/unpaid `lose_life`; elimination check; turn ends if active eliminated |
| S8 | `turn_started` emitted + start-of-turn triggers resolved APNAP/player order; `start_phase_began` log for telemetry |
| S9 | Start ends / Draw begins (existing phase transition; first player still skips first draw; optional `second_player_first_turn_extra_draw` grants one extra draw to the initiative seat's first Draw) |

End Phase reset ordering: E2 until-end modifiers expire, E3 initiative temporary bonus removed from capacity/available, E4 damage clears, E5 `turn_ended` emitted/resolved. No Edict step exists (D-11 deferred).

## Format config (D-08) and MatchSetup

- Format fields consumed by `MatchSetup.format_match_rules`: `starting_life` (reset default 24; legacy `standard`/`solo_starter` stay 30), `second_player_bonus_capacity_turns` (0/1/2, reset default 2), `second_player_first_turn_extra_draw` (0/1, reset default 0). Reset format detection: `tags` contains `"reset"` or id ends `_reset`.
- `MatchSetup.build_player` sets per-player `life` from the resolved format; `build_match_config` injects `rules_mode:"reset"`, `starting_life`, and initiative fields for reset formats (legacy formats inject only `starting_life` and keep legacy rules). `MatchConfig.validate` rejects invalid rules mode, non-positive `starting_life`, bonus turns outside 0..2, and extra draw outside 0..1.
- Engine config defaults when `rules_mode:"reset"`: `starting_life` 24, bonus turns 2, extra draw 0. Legacy configs ignore reset-only fields and retain 30 life / no initiative.

## Elimination cleanup (E-23)

`Elimination.eliminate_player` clears zones/resources, player counters and statuses (Debt/Ward/Command/Leverage/Shield), turn initiative markers, and seat-owned pending decisions/resolution frames; pending combat involving the eliminated seat is discarded; victory/draw check runs; next living seat starts cleanly (eliminated seats skipped).

## Telemetry, projections, probes

- `PlayerView` projects public `counters` plus `ward`/`debt`/`command`/`leverage` scalars for every player and a `debt_projection` (`payment`, `life_loss`, `life_after`, `debt`) from public state; no seed leaks.
- `BalanceMetrics` counts canonical `ward_absorbed`, `ward_expired`, `debt_paid`, `debt_unpaid`, `debt_overflow`, `leverage_overflow` (plus legacy synthetic `shield_absorbed`/`debt_collected` readers and `debt_forgiven` for legacy forgiven amounts) and credits initiative `resource_capacity_gained{source_kind:"initiative"}` to `second_player_bonus_spent`; `life_lost_by_cause` includes `debt`.
- `ScenarioProbeHooks.run()` exercises debt/ward/command/leverage, Ward absorb/bypass, Pin, S3 initiative, S6 expiry, S7 collection and emits all canonical hook events; `ScenarioProbe.run_all()` fails if the hook probe fails.
- `ScenarioProbeVocab` event probes cover all launch events including Debt/Ward/overflow events.

## Tests

- `tests/unit/core/player_hooks_test.gd` (17 tests): Debt auto-pay/no prompt/persistence/eligibility (E-02), cap overflow/self-Debt/stacking/card payment (E-03), Debt lethal at S7 + turn end + cleanup (E-01/E-23), FFA elimination cleanup & pending decision discard, Ward absorb (effect + combat)/stacks/lose_life bypass/unit damage exclusion/expiry S6/order before Debt & start triggers/legacy Shield guard & reset isolation (E-04/E-05), Pin S5/leave/no-stack, Start S1–S9 order/S4 resets/S5 ready-pin-sickness, initiative 2-turn bonus & E3 removal, starting life/initiative 0/extra draw/legacy isolation, format config consumption + MatchSetup build + MatchConfig validation, counter caps/overflow/spend/ops, PlayerView public counters + Debt projection, telemetry canonical events + hook probe, reset serialization round-trip/clone/legacy omission.
- `tests/unit/core/core_mechanics_test.gd` / `generic_capacity_test.gd`: legacy fixtures updated to canonical event names while preserving legacy 30-life/forgiving-Debt/Shield rules.
- `tests/unit/core/golden_replay_test.gd`: legacy hash unchanged.
- `tests/unit/sim/scenario_probe_test.gd`: runs hook probes through `ScenarioProbe.run_all`.
- `tools/tests/test_vocabulary_drift.py`: 0 drift, 0 quarantined gaps; all launch events emitted; add/remove counter, add_status, pinned, player counters implemented.

## Assumptions / implementation choices / follow-ups

- **Rules gating:** reset rules are explicit (`rules_mode:"reset"`, or reset formats from RESET-20); legacy formats and synthetic configs keep legacy behavior until cutover. This is an implementation choice preserving the accepted "legacy v0.1 remains normative until cutover" gate.
- **Debt/Ward generic counter events:** reset Debt/Ward changes emit both the dedicated lifecycle event (`debt_added`/`debt_paid`/`debt_unpaid`/`ward_absorbed`/`ward_expired`) and applicable generic `counter_added`/`counter_removed` where DerivedState updates the counter map; Debt S7 reductions suppress generic `counter_removed` to keep lifecycle events as the single debt-collection event pair per payer. Both dedicated and generic events are public/log-only unless triggerable as registered.
- **Debt projection:** `PlayerView.debt_projection` assumes S2 refresh to primary capacity (plus a pending initiative bonus if eligible and not currently applied); it is a public advisory field for bots/UI (RESET-18/22 consume it).
- **Extra first-turn draw:** `second_player_first_turn_extra_draw` is implemented as one additional draw for the designated initiative seat's first Draw Phase when configured 1 (default 0); escalation tuning remains RESET-47.
- **Reserved/out of scope:** Edicts step/events/actions (D-11 deferred), card effects/keyword templates (RESET-16), token profiles/intrinsic flags/+1/+1/move_counter (RESET-17B), Breakthrough/Vigil combat extension (RESET-17C), UI counter badges (RESET-22), AI scoring (RESET-18).
- **Follow-ups:** RESET-18 AI values/probes for Debt/Ward/Command/Leverage; RESET-22 counter badges/preview; RESET-23 normative GAME_RULES v0.2 text; RESET-17B `move_counter` and card counter ops coverage (add_counter/remove_counter for cards already work via `DerivedState`).
