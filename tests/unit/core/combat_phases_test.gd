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


func test_phase_sequence_has_six_phases_with_post_combat_development() -> void:
	var engine := _started(2)
	var seen_phases: Array = [engine.state.phase]
	var events: Array = []
	for _i in range(6):
		var res := _end(engine)
		_require_eq_ok(res, "end phase %d" % _i)
		events.append_array(res.get("events", []))
		seen_phases.append(int(engine.state.phase))
	assert_eq(
		seen_phases,
		[
			GameStateScript.Phase.START,
			GameStateScript.Phase.DRAW,
			GameStateScript.Phase.DEVELOPMENT,
			GameStateScript.Phase.COMBAT,
			GameStateScript.Phase.POST_COMBAT_DEVELOPMENT,
			GameStateScript.Phase.END,
			GameStateScript.Phase.START,
		],
		"turn must pass through Post-Combat Development before End"
	)
	assert_eq(int(engine.state.active_seat), 1, "turn advanced to P2")
	assert_eq(int(engine.state.turn_number), 2)
	var phase_started := _events_of(events, "phase_started")
	var post_started := false
	var post_ended := false
	for raw in phase_started:
		var payload: Dictionary = (raw as Dictionary).get("payload", {})
		if str(payload.get("phase", "")) == "post_combat_development":
			post_started = true
	for raw2 in _events_of(events, "phase_ended"):
		var payload2: Dictionary = (raw2 as Dictionary).get("payload", {})
		if str(payload2.get("phase", "")) == "post_combat_development":
			post_ended = true
	assert_true(post_started, "phase_started emits canonical post_combat_development id")
	assert_true(post_ended, "phase_ended emits canonical post_combat_development id")


func _require_eq_ok(result: Dictionary, label: String) -> void:
	assert_true(result.get("ok", false), "%s should succeed: %s" % [label, str(result)])


func test_skipping_combat_still_enters_post_combat_development() -> void:
	var engine := _started(2)
	_advance(engine, GameStateScript.Phase.COMBAT)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.COMBAT)
	_require_ok(_end(engine), "end combat with no attackers")
	assert_eq(
		int(engine.state.phase),
		GameStateScript.Phase.POST_COMBAT_DEVELOPMENT,
		"empty combat must go to Post-Combat Development, not End"
	)
	_require_ok(_end(engine), "end post-combat development")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.END)
	_require_ok(_end(engine), "end turn")
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.START)


func test_post_combat_development_actions_and_shared_once_per_turn_limits() -> void:
	var ability_card := _unit_def(
		"post_combat_ability_unit",
		"industry",
		1,
		2,
		[
			{
				"kind": "activated",
				"name": "First",
				"cost": {"generic": 0, "pips": {}},
				"effects": [{"op": "gain_life", "amount": 1}],
				"once_per_turn": true,
				"timing": "development",
			},
			{
				"kind": "activated",
				"name": "Second",
				"cost": {"generic": 0, "pips": {}},
				"effects": [{"op": "gain_life", "amount": 1}],
				"once_per_turn": true,
				"timing": "development",
			},
		],
	)
	var filler_deck: Array = []
	for i in range(10):
		filler_deck.append(_unit_def("filler_%d" % i, "industry", 1, 1))
	var engine := _started(
		2,
		{
			"players":
			[
				{
					"name": "P1",
					"primary_faction": "industry",
					"doctrine_id": "doc_post",
					"doctrine_config":
					{
						"id": "doc_post",
						"cost": {"generic": 0, "pips": {}},
						"effects": [{"op": "gain_life", "amount": 1}],
					},
					"deck_config": filler_deck.duplicate(true),
				},
				{"name": "P2", "primary_faction": "military", "deck_config": filler_deck.duplicate(true)},
			],
		}
	)
	_advance(engine, GameStateScript.Phase.DEVELOPMENT)
	var ability_iid := _spawn_unit(engine, 0, ability_card, 1, 2)
	var ability_unit: Dictionary = engine.state.card_instances[str(ability_iid)]
	var process_card_def := _unit_def("hand_process", "industry", 1, 1)
	var process_id := _inject_hand(engine, 0, process_card_def)
	var deploy_id := _inject_hand(engine, 0, _unit_def("hand_deploy", "industry", 1, 1))
	var directive_id := _inject_hand(
		engine,
		0,
		{
			"card_id": "hand_directive",
			"name": "hand_directive",
			"kind": "directive",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}},
			"effects": [{"op": "gain_life", "amount": 1}],
		},
	)
	var operation_id := _inject_hand(
		engine,
		0,
		{
			"card_id": "hand_operation",
			"name": "hand_operation",
			"kind": "operation",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}},
			"trigger": "turn_started",
			"effects": [{"op": "gain_life", "amount": 1}],
		},
	)
	# Pre-combat Development: process once, activate Doctrine once, activate ability 0 once.
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "process_card",
					"payload": {"instance_id": process_id, "resource_faction": "industry"},
				}
			)
		),
		"pre-combat process",
	)
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "activate_doctrine",
					"payload": {"payment": {}},
				}
			)
		),
		"pre-combat doctrine",
	)
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "activate_ability",
					"payload": {"instance_id": ability_iid, "ability_index": 0, "payment": {}},
				}
			)
		),
		"pre-combat ability 0",
	)
	var life_before := int(engine.state.get_player(0)["life"])
	_require_ok(_end(engine), "development to combat")
	_require_ok(_end(engine), "combat to post-combat development")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	# Shared once-per-turn limits reject re-use in Post-Combat Development.
	var lifecycle_hash := engine.state.state_hash()
	var reprocess := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": deploy_id, "resource_faction": "industry"},
			}
		)
	)
	assert_false(reprocess.get("ok", true), "processing allowance is shared across both Development phases")
	assert_eq(str(reprocess.get("error", "")), "PROCESS_ALREADY_USED")
	var redoctrine := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_false(redoctrine.get("ok", true), "Doctrine allowance is shared across both Development phases")
	assert_eq(str(redoctrine.get("error", "")), "DOCTRINE_ALREADY_USED")
	var reactivate := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_ability",
				"payload": {"instance_id": ability_iid, "ability_index": 0, "payment": {}},
			}
		)
	)
	assert_false(
		reactivate.get("ok", true), "activated ability once-per-turn limit carries into Post-Combat Development"
	)
	assert_eq(str(reactivate.get("error", "")), "ABILITY_ALREADY_USED")
	assert_eq(engine.state.state_hash(), lifecycle_hash, "rejections in Post-Combat Development do not mutate state")
	var legal_types: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and int((raw as Dictionary).get("actor", -1)) == 0:
			legal_types.append(str((raw as Dictionary).get("type", "")))
	assert_true(legal_types.has("deploy_unit"), "Post-Combat Development offers deploy_unit")
	assert_true(legal_types.has("play_directive"), "Post-Combat Development offers play_directive")
	assert_true(legal_types.has("set_operation"), "Post-Combat Development offers set_operation")
	assert_true(legal_types.has("activate_ability"), "Post-Combat Development offers unused development abilities")
	assert_false(legal_types.has("process_card"), "used shared processing allowance removes legal process actions")
	# Post-Combat Development permits normal Development actions: deploy, Directive, Operation, fresh ability.
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": deploy_id, "payment": {}},
				}
			)
		),
		"post-combat deploy",
	)
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "play_directive",
					"payload": {"instance_id": directive_id, "payment": {}},
				}
			)
		),
		"post-combat directive",
	)
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "set_operation",
					"payload": {"instance_id": operation_id, "payment": {}},
				}
			)
		),
		"post-combat set operation",
	)
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "activate_ability",
					"payload": {"instance_id": ability_iid, "ability_index": 1, "payment": {}},
				}
			)
		),
		"post-combat unused ability 1",
	)
	assert_eq(
		int(engine.state.get_player(0)["life"]), life_before + 2, "post-combat directive and fresh ability gained life"
	)
	assert_true(bool(ability_unit.get("abilities_used", {}).size() >= 1), "ability use marker recorded")
	# A fresh turn resets shared limits (new turn, Start S4).
	_require_ok(_end(engine), "post-combat to end")
	_require_ok(_end(engine), "end P1 turn")
	_require_ok(_end(engine, 1), "P2 START to DRAW")
	_require_ok(_end(engine, 1), "P2 DRAW to DEV")
	_require_ok(_end(engine, 1), "P2 DEV to COMBAT")
	_require_ok(_end(engine, 1), "P2 COMBAT to POST")
	_require_ok(_end(engine, 1), "P2 POST to END")
	_require_ok(_end(engine, 1), "P2 END to P1 START")
	_advance(engine, GameStateScript.Phase.DEVELOPMENT)
	var process_second := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": deploy_id, "resource_faction": "industry"},
			}
		)
	)
	# deploy_id left hand in post-combat, so processing it is invalid for hand reason; inject a fresh unit.
	var fresh_id := _inject_hand(engine, 0, _unit_def("hand_process_2", "industry", 1, 1))
	assert_false(process_second.get("ok", true), "deployed card is no longer in hand")
	var fresh_process := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": fresh_id, "resource_faction": "industry"},
			}
		)
	)
	assert_true(fresh_process.get("ok", false), "processing allowance resets on the next turn: %s" % str(fresh_process))


func test_post_combat_development_allows_processing_when_unused_in_pre_combat() -> void:
	var engine := _started(2)
	var process_id := _inject_hand(engine, 0, _unit_def("late_process", "industry", 1, 1))
	_advance(engine, GameStateScript.Phase.COMBAT)
	_require_ok(_end(engine), "end combat")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	var res := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": process_id, "resource_faction": "industry"},
			}
		)
	)
	assert_true(res.get("ok", false), "processing is legal in Post-Combat Development if unused: %s" % str(res))
	assert_eq(int(engine.state.get_player(0)["resources"]["industry"]["capacity"]), 2)
	var again := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload":
				{
					"instance_id": _inject_hand(engine, 0, _unit_def("late_process_2", "industry", 1, 1)),
					"resource_faction": "industry"
				},
			}
		)
	)
	assert_eq(str(again.get("error", "")), "PROCESS_ALREADY_USED")


func test_until_end_modifiers_and_combat_damage_persist_into_post_combat_development_then_expire_at_end() -> void:
	var engine := _started(2)
	_advance(engine, GameStateScript.Phase.DEVELOPMENT)
	_inject_unit_with_id(engine, 0, 900, 2, 2, "industry")
	_inject_unit_with_id(engine, 1, 901, 1, 3, "military")
	var effect_events: Array = []
	var applied := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{
				"op": "modify_stats",
				"target": {"scope": "friendly_unit"},
				"power": 2,
				"toughness": 1,
				"duration": "until_end_of_turn",
			},
			{},
			effect_events,
			{"instance_id": 900},
		)
	)
	assert_true(applied.get("ok", false), "temporary modifier applies")
	assert_eq(int(engine.state.card_instances["900"]["power"]), 4)
	assert_eq(int(engine.state.card_instances["900"]["toughness"]), 3)
	_require_ok(_end(engine), "development to combat")
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "declare_attackers",
					"payload": {"attackers": [{"instance_id": 900, "target_seat": 1}]},
				}
			)
		),
		"declare attacker",
	)
	_require_ok(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 1,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 901, "attacker_instance_id": 900}]},
				}
			)
		),
		"assign blocker",
	)
	_require_ok(
		engine.submit_action(
			{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}}
		),
		"resolve combat",
	)
	assert_eq(int(engine.state.card_instances["900"]["damage"]), 1, "attacker took combat damage")
	_require_ok(_end(engine), "combat to post-combat development")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	assert_eq(
		int(engine.state.card_instances["900"]["damage"]), 1, "combat damage persists during Post-Combat Development"
	)
	assert_eq(
		int(engine.state.card_instances["900"]["power"]), 4, "temporary power persists during Post-Combat Development"
	)
	assert_eq(int(engine.state.card_instances["900"]["toughness"]), 3)
	_require_ok(_end(engine), "post-combat development to end")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.END)
	assert_eq(int(engine.state.card_instances["900"]["damage"]), 0, "End clears damage")
	assert_eq(int(engine.state.card_instances["900"]["power"]), 2, "End clears until-end power modifier")
	assert_eq(int(engine.state.card_instances["900"]["toughness"]), 2)
