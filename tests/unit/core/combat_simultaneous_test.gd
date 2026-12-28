extends "res://tests/framework/test_case.gd"
## Designer directives 2026-12-28: atomic simultaneous attack/block declarations
## (hidden per-defender block submissions revealed together) and the six-phase
## turn with a Post-Combat Development phase sharing turn allowances.

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _config(player_count: int = 2, extra: Dictionary = {}) -> Dictionary:
	var players: Array = []
	for i in range(player_count):
		(
			players
			. append(
				{
					"name": "P%d" % (i + 1),
					"primary_faction": ["industry", "military", "commerce"][i % 3],
					"deck_config": [],
				}
			)
		)
	var config := {
		"match_id": "combat_phases",
		"seed": 5,
		"first_player_seat": 0,
		"rules_mode": "reset",
		"starting_life": 24,
		"second_player_bonus_capacity_turns": 0,
		"second_player_first_turn_extra_draw": 0,
		"players": players,
	}
	for key in extra.keys():
		config[key] = extra[key]
	return config


func _started(player_count: int = 2, extra: Dictionary = {}) -> GameEngine:
	var engine = GameEngineScript.create_match(_config(player_count, extra))
	var res = engine.submit_action(
		{"action_id": engine.state.next_action_id, "actor": 0, "type": "start_match", "payload": {}}
	)
	assert_true(res.get("ok", false), "start should succeed: %s" % str(res))
	return engine


func _end(engine: GameEngine, actor: int = -1) -> Dictionary:
	var seat := actor if actor >= 0 else int(engine.state.active_seat)
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": seat,
				"type": "end_phase",
				"payload": {},
			}
		)
	)


func _require_ok(result: Dictionary, label: String) -> void:
	assert_true(result.get("ok", false), "%s should succeed: %s" % [label, str(result)])


func _advance(engine: GameEngine, target_phase: int) -> void:
	var guard := 0
	while int(engine.state.phase) < target_phase and guard < 8 and not engine.state.game_over:
		_require_ok(_end(engine), "advance to phase %d" % target_phase)
		guard += 1
	assert_eq(int(engine.state.phase), target_phase, "expected phase %d" % target_phase)


func _unit_def(
	card_id: String, faction: String, power: int = 1, toughness: int = 2, abilities: Array = []
) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": abilities,
	}


func _inject_hand(engine: GameEngine, seat: int, def: Dictionary) -> int:
	var iid := int(engine._create_card_instance(seat, def, "hand"))
	(engine.state.get_player(seat)["zones"]["hand"] as Array).append(iid)
	return iid


func _spawn_unit(engine: GameEngine, seat: int, def: Dictionary, power: int, toughness: int) -> int:
	var runtime := def.duplicate(true)
	runtime["power"] = power
	runtime["toughness"] = toughness
	var iid := int(engine._create_card_instance(seat, runtime, "battlefield"))
	(engine.state.get_player(seat)["zones"]["battlefield"] as Array).append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


func _inject_unit_with_id(
	engine: GameEngine, seat: int, iid: int, power: int, toughness: int, faction: String = "industry"
) -> void:
	var def := _unit_def("u%d" % iid, faction, power, toughness)
	def["instance_id"] = iid
	# Build via engine then rekey deterministically for readable test ids.
	var created := int(engine._create_card_instance(seat, def, "battlefield"))
	var card: Dictionary = engine.state.card_instances[str(created)]
	engine.state.card_instances.erase(str(created))
	card["instance_id"] = iid
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	engine.state.card_instances[str(iid)] = card
	(engine.state.get_player(seat)["zones"]["battlefield"] as Array).append(iid)


func _event_types(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary:
			out.append(str((raw as Dictionary).get("type", "")))
	return out


func _events_of(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func test_atomic_attack_declaration_rejects_partial_or_later_additions() -> void:
	var engine := _started(2)
	_advance(engine, GameStateScript.Phase.COMBAT)
	_inject_unit_with_id(engine, 0, 900, 2, 2, "industry")
	_inject_unit_with_id(engine, 0, 901, 2, 2, "industry")
	_inject_unit_with_id(engine, 1, 910, 1, 1, "military")
	var before_hash := engine.state.state_hash()
	var bad := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload":
				{
					"attackers":
					[
						{"instance_id": 900, "target_seat": 1},
						{"instance_id": 910, "target_seat": 1},
					]
				},
			}
		)
	)
	assert_false(bad.get("ok", true), "one illegal attacker rejects the whole atomic declaration")
	assert_eq(str(bad.get("error", "")), "INVALID_ATTACKER")
	assert_eq(engine.state.state_hash(), before_hash, "rejected declaration does not partially commit attackers")
	var declared := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload":
				{
					"attackers":
					[
						{"instance_id": 900, "target_seat": 1},
						{"instance_id": 901, "target_seat": 1},
					]
				},
			}
		)
	)
	assert_true(declared.get("ok", false), "complete attacker set succeeds: %s" % str(declared))
	assert_true(bool(engine.state.card_instances["900"]["committed"]), "attacker 900 committed")
	assert_true(bool(engine.state.card_instances["901"]["committed"]), "attacker 901 committed")
	var late_add := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 901, "target_seat": 1}]},
			}
		)
	)
	assert_false(late_add.get("ok", true), "attackers cannot be added or redeclared later")
	assert_eq(str(late_add.get("error", "")), "COMBAT_ALREADY_DECLARED")


func _setup_multi_defender_combat() -> GameEngine:
	var engine := _started(3)
	_advance(engine, GameStateScript.Phase.COMBAT)
	_inject_unit_with_id(engine, 0, 900, 2, 2, "industry")
	_inject_unit_with_id(engine, 0, 901, 2, 2, "industry")
	_inject_unit_with_id(engine, 1, 911, 1, 3, "military")
	_inject_unit_with_id(engine, 2, 912, 1, 3, "commerce")
	var declared := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload":
				{
					"attackers":
					[
						{"instance_id": 900, "target_seat": 1},
						{"instance_id": 901, "target_seat": 2},
					]
				},
			}
		)
	)
	assert_true(declared.get("ok", false), "multi-defender attack declaration succeeds: %s" % str(declared))
	return engine


func test_multi_defender_block_submissions_stay_hidden_until_all_complete_and_reveal_atomically() -> void:
	var engine := _setup_multi_defender_combat()
	var pending: Dictionary = engine.state.pending_decision
	assert_eq(str(pending.get("step", "")), "blocks")
	assert_eq(str(pending.get("pending_defenders", [])), "[1, 2]")
	assert_eq((pending.get("block_submissions", {}) as Dictionary).size(), 0)
	var p2_submit_hash := ""
	var p2_blk := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
			}
		)
	)
	assert_true(p2_blk.get("ok", false), "P2 block submission accepted: %s" % str(p2_blk))
	p2_submit_hash = engine.state.state_hash()
	pending = engine.state.pending_decision
	assert_eq(str(pending.get("step", "")), "blocks", "combat waits for P3 submission")
	assert_eq(str(pending.get("pending_defenders", [])), "[2]")
	assert_eq(str(pending.get("blockers", [])), "[]", "blockers are not applied before all defenders submit")
	assert_false(
		bool(engine.state.card_instances["911"].get("committed", false)), "blocker not committed before reveal"
	)
	assert_true(bool(engine.state.card_instances["911"].get("ready", false)))
	var p2_events: Array = p2_blk.get("events", [])
	assert_true(_events_of(p2_events, "blockers_assigned").is_empty(), "no blockers_assigned before reveal")
	assert_true(_events_of(p2_events, "unit_blocks").is_empty(), "no block triggers before reveal")
	assert_eq(_events_of(p2_events, "blocks_submitted").size(), 1, "neutral blocks_submitted event logged")
	assert_false(JSON.stringify(p2_events).contains("911"), "pre-reveal event payload hides blocker assignment")
	# PlayerView hides pending submissions from every other seat; each seat sees only its own.
	var p2_view: Dictionary = engine.get_player_view(1)
	var p3_view: Dictionary = engine.get_player_view(2)
	var p1_view: Dictionary = engine.get_player_view(0)
	assert_true((p2_view["pending_decision"]["block_submissions"] as Dictionary).has("1"), "P2 sees own submission")
	assert_true(
		(p3_view["pending_decision"]["block_submissions"] as Dictionary).is_empty(), "P3 cannot see P2's submission"
	)
	assert_true(
		(p1_view["pending_decision"]["block_submissions"] as Dictionary).is_empty(),
		"attacker cannot see P2's submission"
	)
	assert_true((p3_view["pending_decision"]["blockers"] as Array).is_empty(), "pending blockers hidden")
	# Duplicate/stale/out-of-turn submissions are rejected without mutation.
	var dup := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
			}
		)
	)
	assert_false(dup.get("ok", true), "duplicate submission rejected")
	assert_eq(str(dup.get("error", "")), "BLOCKS_ALREADY_SUBMITTED")
	var attacker_skip := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "skip_blocks", "payload": {}}
	)
	assert_false(attacker_skip.get("ok", true), "attacker cannot skip for defenders")
	assert_eq(str(attacker_skip.get("error", "")), "NOT_DEFENDING_PLAYER")
	assert_eq(engine.state.state_hash(), p2_submit_hash, "rejected submissions do not mutate state")
	# P3 submits; now all submissions apply/reveal atomically in APNAP defender order.
	var p3_blk := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 2,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 912, "attacker_instance_id": 901}]},
			}
		)
	)
	assert_true(p3_blk.get("ok", false), "P3 block submission accepted: %s" % str(p3_blk))
	pending = engine.state.pending_decision
	assert_eq(str(pending.get("step", "")), "resolve")
	assert_eq((pending.get("block_submissions", {}) as Dictionary).size(), 0)
	var blockers: Array = pending.get("blockers", [])
	assert_eq(blockers.size(), 2)
	assert_eq(int(blockers[0].get("blocker_instance_id", -1)), 911)
	assert_eq(int(blockers[0].get("defender_seat", -1)), 1)
	assert_eq(int(blockers[1].get("blocker_instance_id", -1)), 912)
	assert_eq(int(blockers[1].get("defender_seat", -1)), 2)
	assert_true(bool(engine.state.card_instances["911"].get("committed", false)), "P2 blocker committed at reveal")
	assert_true(bool(engine.state.card_instances["912"].get("committed", false)), "P3 blocker committed at reveal")
	var reveal_events: Array = p3_blk.get("events", [])
	var assigned := _events_of(reveal_events, "blockers_assigned")
	assert_eq(assigned.size(), 2, "one revealed blockers_assigned batch per defender")
	assert_eq(int((assigned[0] as Dictionary).get("actor", -1)), 1, "APNAP reveal order P2 first")
	assert_eq(int((assigned[1] as Dictionary).get("actor", -1)), 2, "APNAP reveal order P3 second")
	assert_eq(_events_of(reveal_events, "unit_blocks").size(), 2, "unit_blocks emitted for both blockers")
	assert_eq(_events_of(reveal_events, "unit_blocked").size(), 2, "unit_blocked emitted for both blocked attackers")
	for seat in range(3):
		var view: Dictionary = engine.get_player_view(seat)
		assert_true(
			(view["pending_decision"]["block_submissions"] as Dictionary).is_empty(), "submissions cleared after reveal"
		)
		assert_eq((view["pending_decision"]["blockers"] as Array).size(), 2, "revealed blockers are public")
	var stale := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
			}
		)
	)
	assert_false(stale.get("ok", true), "stale block submission rejected after reveal")
	assert_eq(str(stale.get("error", "")), "NOT_IN_COMBAT")
	var resolved := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}}
	)
	assert_true(resolved.get("ok", false), "combat resolves after reveal: %s" % str(resolved))
	assert_eq(int(engine.state.get_player(1)["life"]), 24, "blocked attacker dealt no damage to P2")
	assert_eq(int(engine.state.get_player(2)["life"]), 24, "blocked attacker dealt no damage to P3")
	assert_eq(int(engine.state.card_instances["911"]["damage"]), 2)
	assert_eq(int(engine.state.card_instances["912"]["damage"]), 2)


func test_multi_defender_reveal_order_is_independent_of_submission_order() -> void:
	var engine_a := _setup_multi_defender_combat()
	_require_ok(
		(
			engine_a
			. submit_action(
				{
					"action_id": int(engine_a.state.next_action_id),
					"actor": 2,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 912, "attacker_instance_id": 901}]},
				}
			)
		),
		"P3 first submission",
	)
	_require_ok(
		(
			engine_a
			. submit_action(
				{
					"action_id": int(engine_a.state.next_action_id),
					"actor": 1,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
				}
			)
		),
		"P2 second submission",
	)
	var engine_b := _setup_multi_defender_combat()
	_require_ok(
		(
			engine_b
			. submit_action(
				{
					"action_id": int(engine_b.state.next_action_id),
					"actor": 1,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
				}
			)
		),
		"P2 first submission",
	)
	_require_ok(
		(
			engine_b
			. submit_action(
				{
					"action_id": int(engine_b.state.next_action_id),
					"actor": 2,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 912, "attacker_instance_id": 901}]},
				}
			)
		),
		"P3 second submission",
	)
	assert_eq(
		engine_a.state.state_hash(),
		engine_b.state.state_hash(),
		"final block state is identical regardless of defender submission order"
	)
	assert_eq(
		str(engine_a.state.pending_decision.get("blockers", [])),
		str(engine_b.state.pending_decision.get("blockers", []))
	)


func test_skip_submission_reveals_with_other_defender_blocks_and_invalid_block_leaves_submission_intact() -> void:
	var engine := _setup_multi_defender_combat()
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 1,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
				}
			)
		),
		"P2 submission",
	)
	var hash_before_bad := engine.state.state_hash()
	var missing_payload_action := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 2,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 912, "attacker_instance_id": 900}]},
			}
		)
	)
	assert_false(missing_payload_action.get("ok", true), "P3 cannot block attacker targeting P2")
	assert_eq(str(missing_payload_action.get("error", "")), "INVALID_BLOCKER")
	assert_eq(engine.state.state_hash(), hash_before_bad, "invalid submission leaves pending state intact")
	assert_eq(
		str(engine.state.pending_decision.get("pending_defenders", [])),
		"[2]",
		"P2 submitted state remains pending after P3 invalid attempt"
	)
	var skip := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 2, "type": "skip_blocks", "payload": {}}
	)
	assert_true(skip.get("ok", false), "P3 skip closes block declaration: %s" % str(skip))
	var events: Array = skip.get("events", [])
	var assigned := _events_of(events, "blockers_assigned")
	var skipped := _events_of(events, "blocks_skipped")
	assert_eq(assigned.size(), 1)
	assert_eq(int((assigned[0] as Dictionary).get("actor", -1)), 1)
	assert_eq(skipped.size(), 1)
	assert_eq(int((skipped[0] as Dictionary).get("actor", -1)), 2)
	var blockers: Array = engine.state.pending_decision.get("blockers", [])
	assert_eq(blockers.size(), 1, "only P2's blocker is in combat")
	assert_true(bool(engine.state.card_instances["911"].get("committed", false)))
	assert_false(bool(engine.state.card_instances["912"].get("committed", false)), "skipping defender stays ready")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var legal_types: Array = []
	for raw in legal:
		if raw is Dictionary and str((raw as Dictionary).get("actor", "")) == "0":
			legal_types.append(str((raw as Dictionary).get("type", "")))
	assert_true(legal_types.has("resolve_combat"), "attacker can resolve combat after complete reveal")


func test_legal_actions_offer_each_pending_defenders_own_blockers_and_skip_simultaneously() -> void:
	var engine := _setup_multi_defender_combat()
	var skip_actors: Array = []
	var assign_by_actor: Dictionary = {}
	for raw in LegalActionsScript.list_legal_actions(engine):
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		var action_type := str(action.get("type", ""))
		var actor := int(action.get("actor", -1))
		if action_type == "skip_blocks":
			skip_actors.append(actor)
		elif action_type == "assign_blockers":
			var assignments: Array = (action.get("payload", {}) as Dictionary).get("assignments", [])
			if not assign_by_actor.has(actor):
				assign_by_actor[actor] = []
			for entry in assignments:
				if entry is Dictionary:
					var bid := int((entry as Dictionary).get("blocker_instance_id", -1))
					var aid := int((entry as Dictionary).get("attacker_instance_id", -1))
					(assign_by_actor[actor] as Array).append([bid, aid])
	assert_eq(skip_actors, [1, 2], "skip_blocks is offered to each pending defender, never the attacker")
	assert_true(assign_by_actor.has(1) and assign_by_actor.has(2), "block options offered for both defenders")
	for pair in assign_by_actor.get(1, []):
		assert_true(pair in [[911, 900]], "P2 may only block attacker targeting P2 with P2 blocker")
	for pair2 in assign_by_actor.get(2, []):
		assert_true(pair2 in [[912, 901]], "P3 may only block attacker targeting P3 with P3 blocker")
	assert_false(assign_by_actor.has(0), "attacker gets no blocker assignment actions")


func test_pending_defender_concession_removes_them_and_finalizes_when_last() -> void:
	# P2 submits first, then P3 (the last pending defender) concedes: P3's stale
	# pending slot and empty submission are removed and P2's submission reveals.
	var engine := _setup_multi_defender_combat()
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 1,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
				}
			)
		),
		"P2 block submission",
	)
	var concede_after := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 2, "type": "concede", "payload": {}}
	)
	_require_ok(concede_after, "P3 concession during pending blocks")
	var pending: Dictionary = engine.state.pending_decision
	assert_eq(str(pending.get("step", "")), "resolve", "last pending defender leaving finalizes blocks")
	assert_eq((pending.get("pending_defenders", []) as Array).size(), 0)
	assert_eq((pending.get("block_submissions", {}) as Dictionary).size(), 0)
	var blockers: Array = pending.get("blockers", [])
	assert_eq(blockers.size(), 1, "P2's pending block is revealed when P3 leaves")
	assert_eq(int((blockers[0] as Dictionary).get("blocker_instance_id", -1)), 911)
	assert_true(bool(engine.state.card_instances["911"].get("committed", false)))
	assert_eq(int(engine.state.get_player(2)["status"]), GameStateScript.PlayerStatus.ELIMINATED)
	assert_false(engine.state.game_over, "3-player FFA continues after one concession")
	# Reverse order: P3 concedes first, then P2's submission finalizes normally.
	var engine_b := _setup_multi_defender_combat()
	_require_ok(
		engine_b.submit_action(
			{"action_id": int(engine_b.state.next_action_id), "actor": 2, "type": "concede", "payload": {}}
		),
		"P3 early concession",
	)
	assert_eq(str(engine_b.state.pending_decision.get("step", "")), "blocks")
	assert_eq(str(engine_b.state.pending_decision.get("pending_defenders", [])), "[1]")
	_require_ok(
		(
			engine_b
			. submit_action(
				{
					"action_id": int(engine_b.state.next_action_id),
					"actor": 1,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
				}
			)
		),
		"remaining defender submission",
	)
	assert_eq(str(engine_b.state.pending_decision.get("step", "")), "resolve")
	assert_eq((engine_b.state.pending_decision.get("blockers", []) as Array).size(), 1)


func test_simultaneous_must_be_blocked_coverage_hidden_until_all_submissions() -> void:
	var engine := _started(3)
	_advance(engine, GameStateScript.Phase.COMBAT)
	_inject_unit_with_id(engine, 0, 900, 2, 2, "industry")
	_inject_unit_with_id(engine, 0, 901, 2, 2, "industry")
	_inject_unit_with_id(engine, 0, 902, 2, 2, "industry")
	_inject_unit_with_id(engine, 1, 911, 1, 3, "military")
	_inject_unit_with_id(engine, 2, 912, 1, 3, "commerce")
	engine.state.card_instances["900"]["capability_flags"] = ["must_be_blocked"]
	engine.state.card_instances["901"]["capability_flags"] = ["must_be_blocked"]
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "declare_attackers",
					"payload":
					{
						"attackers":
						[
							{"instance_id": 900, "target_seat": 1},
							{"instance_id": 901, "target_seat": 2},
							{"instance_id": 902, "target_seat": 1},
						]
					},
				}
			)
		),
		"multi-defender capability attack declaration",
	)
	assert_eq(str(engine.state.pending_decision.get("pending_defenders", [])), "[1, 2]")
	var hash_before_rejects := engine.state.state_hash()
	var p2_skip := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 1, "type": "skip_blocks", "payload": {}}
	)
	assert_false(p2_skip.get("ok", true), "P2 cannot skip while its must_be_blocked attacker is coverable")
	assert_eq(str(p2_skip.get("error", "")), "MUST_BE_BLOCKED_REQUIRED")
	var attacker_skip := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "skip_blocks", "payload": {}}
	)
	assert_false(attacker_skip.get("ok", true), "attacker-side skip-all is not part of simultaneous declarations")
	assert_eq(str(attacker_skip.get("error", "")), "NOT_DEFENDING_PLAYER")
	assert_eq(engine.state.state_hash(), hash_before_rejects, "rejected skips do not mutate state")
	# Legal actions omit skip for both required defenders and only offer covering blocks.
	var skip_actors: Array = []
	var p2_actions: Array = []
	var p3_actions: Array = []
	for raw_action in LegalActionsScript.list_legal_actions(engine):
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		if str(action.get("type", "")) == "skip_blocks":
			skip_actors.append(int(action.get("actor", -1)))
		elif str(action.get("type", "")) == "assign_blockers":
			if int(action.get("actor", -1)) == 1:
				p2_actions.append(action)
			elif int(action.get("actor", -1)) == 2:
				p3_actions.append(action)
	assert_true(skip_actors.is_empty(), "no defender may skip while its own must_be_blocked attacker is coverable")
	assert_false(p2_actions.is_empty(), "P2 receives legal covering block assignments")
	assert_false(p3_actions.is_empty(), "P3 receives legal covering block assignments")
	for raw_p2 in p2_actions:
		var p2_assign: Array = ((raw_p2 as Dictionary).get("payload", {}) as Dictionary).get("assignments", [])
		var covers_900 := false
		for raw_a in p2_assign:
			if raw_a is Dictionary and int((raw_a as Dictionary).get("attacker_instance_id", -1)) == 900:
				covers_900 = true
		assert_true(covers_900, "every P2 legal assignment covers required attacker 900")
	for raw_p3 in p3_actions:
		var p3_assign: Array = ((raw_p3 as Dictionary).get("payload", {}) as Dictionary).get("assignments", [])
		var covers_901 := false
		for raw_b in p3_assign:
			if raw_b is Dictionary and int((raw_b as Dictionary).get("attacker_instance_id", -1)) == 901:
				covers_901 = true
		assert_true(covers_901, "every P3 legal assignment covers required attacker 901")
	# Assigning only to the non-required attacker leaves the required attacker uncovered.
	var uncovered := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 902}]},
			}
		)
	)
	assert_false(uncovered.get("ok", true), "P2 must cover required attacker 900")
	assert_eq(str(uncovered.get("error", "")), "MUST_BE_BLOCKED_REQUIRED")
	assert_eq(engine.state.state_hash(), hash_before_rejects, "uncovered submission leaves state unchanged")
	# P2's valid covering submission stays hidden from every other seat, including P3.
	var p2_valid := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 900}]},
			}
		)
	)
	_require_ok(p2_valid, "P2 covering block submission")
	assert_eq(str(engine.state.pending_decision.get("pending_defenders", [])), "[2]")
	var p2_view: Dictionary = engine.get_player_view(1)
	var p3_view: Dictionary = engine.get_player_view(2)
	var p1_view: Dictionary = engine.get_player_view(0)
	assert_true((p2_view["pending_decision"]["block_submissions"] as Dictionary).has("1"))
	assert_true(
		(p3_view["pending_decision"]["block_submissions"] as Dictionary).is_empty(), "P3 cannot see P2's hidden block"
	)
	assert_true(
		(p1_view["pending_decision"]["block_submissions"] as Dictionary).is_empty(), "P1 cannot see P2's hidden block"
	)
	assert_false(bool(engine.state.card_instances["911"].get("committed", false)), "P2 blocker commits only at reveal")
	var p3_skip := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 2, "type": "skip_blocks", "payload": {}}
	)
	assert_false(p3_skip.get("ok", true), "P3 cannot skip while its must_be_blocked attacker is coverable")
	assert_eq(str(p3_skip.get("error", "")), "MUST_BE_BLOCKED_REQUIRED")
	var p3_valid := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 2,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 912, "attacker_instance_id": 901}]},
			}
		)
	)
	_require_ok(p3_valid, "P3 covering block submission")
	var pending: Dictionary = engine.state.pending_decision
	assert_eq(str(pending.get("step", "")), "resolve")
	assert_eq((pending.get("blockers", []) as Array).size(), 2)
	assert_true(bool(engine.state.card_instances["911"].get("committed", false)))
	assert_true(bool(engine.state.card_instances["912"].get("committed", false)))
	var reveal_events: Array = p3_valid.get("events", [])
	var assigned := _events_of(reveal_events, "blockers_assigned")
	assert_eq(assigned.size(), 2, "both defenders revealed together")
	assert_eq(int((assigned[0] as Dictionary).get("actor", -1)), 1, "APNAP reveal P2 first")
	assert_eq(int((assigned[1] as Dictionary).get("actor", -1)), 2, "APNAP reveal P3 second")
	for seat in range(3):
		var view: Dictionary = engine.get_player_view(seat)
		assert_true((view["pending_decision"]["block_submissions"] as Dictionary).is_empty())
	assert_eq(_events_of(reveal_events, "unit_blocks").size(), 2)
