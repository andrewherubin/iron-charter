# Rules-to-Tests Traceability

Status: **Phase 0 baseline** (2026-12-25). Tracks `GAME_RULES.md` v0.1 (Accepted baseline, Rules Review 1).

Purpose: every normative rules area has an owner test location before M2 is considered complete. "Planned (M2)" means the rule is accepted but not yet implemented/tested. "Covered" means an automated test exists.

Update rule: when a rule changes, update `GAME_RULES.md`, `DECISIONS.md`, this table, and the mapped tests in the same change.

## Traceability

| Rule section | Rule summary (accepted baseline) | Test file(s) / test id(s) | Status |
| --- | --- | --- | --- |
| §1.1 | Match has 2-6 players; FFA or teams; each player has independent zones/components; teammates share nothing by default | `tests/unit/core/state_setup_test.gd` (planned) | Planned (M2) |
| §1.2 | Starting life 30 per player, public (P-04) | `tests/unit/core/resources_processing_test.gd` (setup) | Partially covered (setup default) |
| §1.3 | Damage reduces life; life >= 0; elimination at next elimination check | `tests/unit/core/elimination_test.gd` (planned) | Planned (M2) |
| §1.4 | Victory: FFA last survivor; team loses when all eliminated; simultaneous total elimination = draw (P-10) | `tests/integration/core/victory_modes_test.gd` (planned) | Planned (M2) |
| §1.5 | Elimination removes battlefield/Operations/Leader/Doctrine functions/resources/hand/deck/Processing/discard from active play; no transfer; skip turn order; active-player elimination ends turn immediately | `tests/integration/core/elimination_test.gd` (planned) | Planned (M2) |
| §1.6 | Empty deck draw causes loss/elimination (not damage) (P-10) | `tests/unit/core/resources_processing_test.gd` (path present), `tests/unit/core/engine_test.gd` | Partially covered (engine draw path; full elimination scenarios pending) |
| §2.1 | Pre-match selection: primary faction, optional secondary (different), 1 primary Leader, 1 primary Doctrine, legal deck; mono or ordered coalition; max 2 factions | `tests/unit/content/deck_validation_test.gd` (planned) | Planned (M2/M4) |
| §2.2 | Deck construction: 40 cards, max 3 copies, primary-only >= 20, secondary-only <= 12, dual-faction <= 8, mono primary-only, Leader/Doctrine outside deck (P-03) | `tests/unit/content/deck_validation_test.gd` (planned) | Planned (M2/M4) |
| §2.3 | Opening hand 5 cards; no mulligan in first prototype (P-04) | `tests/unit/core/resources_processing_test.gd::test_setup_draws_five_and_shuffles_deterministically` | Partially covered |
| §2.4 | Alternating team seating; random/configured first player; turn order not changed by seating (P-04) | `tests/unit/core/setup_test.gd` (planned) | Planned (M2) |
| §2.5 | First player skips first Draw Phase; all start with same resources (P-04) | `tests/unit/core/resources_processing_test.gd::test_first_player_skips_first_draw_then_draws_normally` | Partially covered |
| §3.1 | Per-faction resource capacity/available; refresh at Start; no carry-over; spending moves available to spent (P-01) | `tests/unit/core/resources_processing_test.gd` (capacity/refresh on process/start path) | Partially covered (refresh+capacity; spend pending) |
| §3.2 | Starting resources: capacity 1 primary, 0 others, all available (P-01) | `tests/unit/core/engine_test.gd::test_create_match_initializes_deterministic_state` | Covered (setup baseline) |
| §3.3 | Costs = generic + colored pips; generic payable by any faction; player chooses generic payment; non-negative ints (P-01) | `tests/unit/core/resources_test.gd` (planned) | Planned (M2) |
| §3.4 | Processing once/turn during Development; face-up to Processing Zone (public); mono gives +1 capacity of its faction; dual gives +1 capacity of one chosen faction (permanent choice); not destroyed/sacrificed; no death/leave-battlefield triggers; not playable (P-01) | `tests/unit/core/resources_processing_test.gd::test_process_card_moves_to_processing_and_increases_capacity` | Partially covered (mono/once-per-turn/face-up/capacity; dual-choice + no-trigger cases pending) |
| §3.5 | No default max capacity; capacity/processing contents/spent-available are public (P-01) | `tests/unit/core/resources_test.gd` (planned) | Planned (M2) |
| §4.1 | Zones: Deck, Hand, Battlefield, Processing Zone, Operation Zone, Discard, Leader Zone; card in exactly one zone or left active play; tokens exist only on battlefield | `tests/unit/core/engine_test.gd` (state/view backbone); `tests/unit/core/state_invariants_test.gd` (planned) | Partially covered (zone model/backbone; invariants pending) |
| §4.2 | Card types: Leader, Unit, Infrastructure, Directive, Operation (P-02) | `tests/unit/content/definitions_test.gd` (planned) | Planned (M2/M3) |
| §4.3 | No instant-speed Order type in baseline (P-02) | `tests/unit/content/definitions_test.gd` (planned) | Planned (M2) |
| §4.4 | Leaving battlefield: non-Leader to discard unless effect says otherwise; Leader to Leader Zone and redeploy tax increases (§7) | `tests/unit/core/leaders_test.gd` (planned) | Planned (M2) |
| §4.5 | Hidden info: hands, deck order, face-down Operation identity hidden; public counts/sizes/zones as specified (P-01/P-09) | `tests/unit/core/engine_test.gd::test_player_view_hides_opponent_private_zones` | Partially covered (redaction primitive; full rules integration pending) |
| §5.1 | Turn phases in order: Start, Draw, Development, Combat, End; Start resets/refreshes/queues; Draw skips first player's first turn; Development actions listed; End clears damage | `tests/unit/core/turn_machine_test.gd` (planned) | Planned (M2) |
| §5.2 | Ready/committed: enters ready; attacking or blocking commits; committed cannot attack/block until ready (P-06) | `tests/unit/core/combat_test.gd` (planned) | Planned (M2) |
| §5.3 | Summoning sickness: cannot attack or use commit abilities on entry turn; may block (P-06) | `tests/unit/core/combat_test.gd` (planned) | Planned (M2) |
| §5.4 | No stack/general priority; active player takes one Development action at a time; out-of-turn decisions only in declared windows (P-05) | `tests/unit/core/engine_test.gd` (turn/active-player validation backbone) | Partially covered (protocol backbone; full decision windows pending) |
| §5.5 | Resolution checkpoint: apply effect/damage -> destroy lethal/toughness<=0 (Leaders replaced) -> elimination/victory check -> queue/resolve triggers | `tests/integration/core/checkpoint_test.gd` (planned) | Planned (M2) |
| §5.6 | Trigger order: active player's triggers first (controller chooses), then others in turn order; each orders own (P-05) | `tests/integration/core/triggers_test.gd` (planned) | Planned (M2) |
| §5.7 | Action legality: only active player in appropriate phase/window except explicit out-of-turn decisions; illegal actions rejected with no state change (P-05) | `tests/unit/core/engine_test.gd::test_invalid_action_is_rejected_without_mutating_state`, `test_duplicate_action_id_is_rejected` | Partially covered (protocol backbone) |
| §6.1 | Declare attackers: ready, not summoning-sick units/deployed Leaders; each attacker targets one living opponent (no teammates); commit on declare; cannot withdraw (P-06) | `tests/unit/core/combat_test.gd` (planned) | Planned (M2) |
| §6.2 | When-attacked window after attackers declared; triggered Operations/abilities queued; removing attacker prevents damage but not commitment | `tests/integration/core/combat_triggers_test.gd` (planned) | Planned (M2) |
| §6.3 | Blockers: defending player assigns ready uncommitted units/Leaders; each blocks exactly one attacker targeting them; many may block same attacker; blocker commits; teammates cannot block unless card says (P-06) | `tests/unit/core/combat_test.gd` (planned) | Planned (M2) |
| §6.4 | Simultaneous combat damage; unblocked deals to defending player; blocked attacker assigns lethal-before-next in declared blocker order; excess to last blocker only; blockers deal power back simultaneously; 0 toughness dies at checkpoint but deals in batch (P-06) | `tests/unit/core/combat_damage_test.gd` (planned) | Planned (M2) |
| §6.5 | After damage: mark damage, run checkpoint, Leaders to Leader Zone with tax increase, elimination check, queue combat triggers | `tests/integration/core/combat_resolution_test.gd` (planned) | Planned (M2) |
| §6.6 | Damage clears at End Phase; does not persist across turns | `tests/unit/core/turn_machine_test.gd` (planned) | Planned (M2) |
| §7.1 | Exactly one Leader; starts in Leader Zone; not in deck | `tests/unit/core/leaders_test.gd` (planned) | Planned (M2) |
| §7.2 | Deploy Leader during Development by paying printed cost + current redeployment tax; enters ready but summoning sick | `tests/unit/core/leaders_test.gd` (planned) | Planned (M2) |
| §7.3 | Leader tax starts at 0; each destruction or sacrifice moves Leader to Leader Zone and increases tax by **+2 generic** for rest of game (P-07 override) | `tests/unit/core/leaders_test.gd` (planned) | Planned (M2) |
| §7.4 | Deployed Leader is a unit for all purposes; destroying Leader does not eliminate controller or cause life loss by itself | `tests/unit/core/leaders_test.gd` (planned) | Planned (M2) |
| §7.5 | Leader abilities function only while on battlefield unless card says otherwise | `tests/unit/core/leaders_test.gd` (planned) | Planned (M2) |
| §8.1 | Doctrine selected pre-match, primary faction only; not a card; cannot be targeted/destroyed; active while player in game | `tests/unit/core/doctrines_test.gd` (planned) | Planned (M2) |
| §8.2 | Doctrine has persistent effect + activated ability once per turn during owner's Development (or as stated), paying costs/restrictions | `tests/unit/core/doctrines_test.gd` (planned) | Planned (M2) |
| §8.3 | Doctrine activated ability does not share once-per-turn allowance with Processing/other abilities unless stated | `tests/unit/core/doctrines_test.gd` (planned) | Planned (M2) |
| §8.4 | Doctrine not subject to summoning sickness unless stated | `tests/unit/core/doctrines_test.gd` (planned) | Planned (M2) |
| §9.1 | Set Operation face-down in own Development by paying cost; identity hidden; setting is not resolving | `tests/unit/core/operations_test.gd` (planned) | Planned (M2) |
| §9.2 | Operation has machine-readable trigger condition/effect; triggers in defined windows; optional "may" or automatic per text (P-09) | `tests/integration/core/operations_test.gd` (planned) | Planned (M2) |
| §9.3 | Resolving Operation applies effect then discards; removed without resolving goes to discard unless stated; does not enter battlefield | `tests/unit/core/operations_test.gd` (planned) | Planned (M2) |
| §9.4 | Trigger order follows §5.6; no peeking at opponent face-down Operation | `tests/unit/core/player_view_test.gd` (planned) | Planned (M2) |
| §9.5 | Operations optional; deck with no Operations must be fully playable | `tests/integration/core/no_operations_deck_test.gd` (planned) | Planned (M2/M3) |
| §10.1 | Playing cards: pay cost, move to zone/state; targets chosen as specified; no legal targets => illegal unless text says otherwise; illegal target on resolution ignored; all illegal => no effect; no-target effects resolve | `tests/unit/core/action_protocol_test.gd` (planned) | Planned (M2) |
| §10.2 | Machine-readable target scopes; opponent/teammate/any-player semantics; global effects state per-player vs per-permanent (E-19) | `tests/unit/core/targeting_test.gd` (planned) | Planned (M2) |
| §10.3 | Damage to unit marks damage; damage to player reduces life; player damage not dealt to units unless stated | `tests/unit/core/combat_damage_test.gd` (planned) | Planned (M2) |
| §10.4 | Duration defaults: until end of turn expires in End Phase; while-source applies while source/condition holds (Accepted baseline) | `tests/unit/core/effects_duration_test.gd` (planned) | Planned (M2) |
| §10.5 | No keywords beyond defined rules terms; new keywords require rules glossary before content use | `tests/unit/content/keyword_validation_test.gd` (planned) | Planned (M2/M4) |
| §11.1 | All random choices use engine seeded RNG; no card/bot/UI randomness outside it | `tests/unit/core/rng_test.gd`; architecture/import tests (planned) | Partially covered (RNG vectors covered) |
| §11.2 | Random selection from hidden zone reveals only what rules/effect require; logged publicly as needed | `tests/unit/core/random_selection_test.gd` (planned) | Planned (M2) |
| §11.3 | No targeting hidden card by identity unless effect explicitly permits search/reveal | `tests/unit/core/targeting_test.gd` (planned) | Planned (M2) |
| Determinism (E-23, I-14) | Same seed + actions => identical event log/state hash; replay in fresh process matches | `tests/unit/core/rng_test.gd`; `tests/unit/core/engine_test.gd::test_replay_same_actions_produces_identical_hash_and_events`, `test_create_match_initializes_deterministic_state` | Partially covered (RNG + action replay/hash backbone) |
| Hidden-info projection (E-20, E-24, I-10) | PlayerView/AI/network see only allowed info; no opponent hand/deck/face-down Operation identities | `tests/unit/core/engine_test.gd::test_player_view_hides_opponent_private_zones`; net payload tests planned M6 | Partially covered (projection primitive) |
| Architecture boundary (E-21, I-06) | `src/core` has no UI/net/scene/autoload dependencies; one rules implementation | `tests/unit/architecture/core_boundary_test.gd` | Covered (static boundary scan) |

## Notes

- Test file names are planned targets; M2 may split/rename files but must keep equivalent coverage.
- "Covered" requires a deterministic automated test that fails on regression.
- Fuzz/invariant coverage (M2.E) supplements this table but does not replace rule-specific tests.
