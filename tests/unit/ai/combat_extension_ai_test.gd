extends "res://tests/framework/test_case.gd"
## RESET-17C AI combat math: Breakthrough lethal search and Vigil preview scoring.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")
const MechanicsScoringScript = preload("res://src/ai/mechanics_scoring.gd")


func _config() -> Dictionary:
	return {
		"match_id": "ai_combat_ext",
		"seed": 7,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": []},
			{"name": "P2", "primary_faction": "military", "deck_config": []},
		],
	}


func _start():
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	return engine


func _to_combat(engine) -> void:
	for _i in range(3):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)


func _inject_unit(engine, seat: int, iid: int, power: int, toughness: int, options: Dictionary = {}) -> void:
	engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
	var card := {
		"instance_id": iid,
		"card_id": "ai_unit_%d" % iid,
		"name": "AI Unit %d" % iid,
		"kind": "unit",
		"factions": ["industry" if seat == 0 else "military"],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"base_power": power,
		"base_toughness": toughness,
		"abilities": [],
		"abilities_used": {},
		"effects": [],
		"trigger": "",
		"may": false,
		"owner_seat": seat,
		"controller_seat": seat,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"counters": {},
		"statuses": {},
	}
	for key in options.keys():
		var value = options[key]
		if value is Dictionary or value is Array:
			card[key] = value.duplicate(true)
		else:
			card[key] = value
	engine.state.card_instances[str(iid)] = card


func _vigil_ability(n: int) -> Dictionary:
	return {
		"kind": "triggered",
		"name": "Vigil %d" % n,
		"trigger": "unit_blocks",
		"condition":
		{
			"op": "eq",
			"left": {"op": "ref", "path": "event.subject"},
			"right": {"op": "ref", "path": "source.instance_id"},
		},
		"effects":
		[
			{
				"op": "modify_stats",
				"power": -n,
				"toughness": 0,
				"duration": "until_end_of_turn",
				"target_from": "event_attacker",
			}
		],
		"once_per_turn": false,
		"timing": null,
	}


func test_mechanics_scoring_breakthrough_and_vigil_preview() -> void:
	var attacker := {
		"instance_id": 1,
		"power": 6,
		"toughness": 6,
		"keywords": [{"id": "breakthrough", "params": {"n": 2}}],
	}
	var blocker := {"instance_id": 2, "power": 1, "toughness": 3, "damage": 0, "abilities": [_vigil_ability(2)]}
	var preview: Dictionary = MechanicsScoringScript.blocked_attack_preview(attacker, [blocker])
	assert_eq(int(preview.get("vigil_reduction", -1)), 2)
	assert_eq(int(preview.get("effective_power", -1)), 4)
	assert_eq(int(preview.get("total_lethal", -1)), 3)
	assert_eq(int(preview.get("excess", -1)), 1)
	assert_eq(int(preview.get("player_damage", -1)), 1)
	assert_eq(int(preview.get("total_assigned", -1)), 4)
	assert_eq(
		MechanicsScoringScript.breakthrough_player_damage(attacker, [blocker]),
		1,
		"helper matches preview player damage"
	)
	var keyword_blocker := {
		"instance_id": 3, "power": 1, "toughness": 3, "damage": 0, "keywords": [{"id": "vigil", "params": {"n": 2}}]
	}
	var keyword_preview: Dictionary = MechanicsScoringScript.blocked_attack_preview(attacker, [keyword_blocker])
	assert_eq(int(keyword_preview.get("vigil_reduction", -1)), 2, "Vigil keyword metadata also previewed")


func test_heuristic_bot_attacks_for_breakthrough_lethal_through_blocker() -> void:
	var engine = _start()
	_inject_unit(engine, 0, 800, 4, 1, {"keywords": [{"id": "breakthrough", "params": {"n": 2}}]})
	_inject_unit(engine, 1, 801, 2, 2)
	engine.state.get_player(1)["life"] = 2
	_to_combat(engine)
	var view: Dictionary = engine.get_player_view(0)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var chosen: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
	assert_eq(str(chosen.get("type", "")), "declare_attackers", "bot should attack for Breakthrough lethal")
	var attackers: Array = (chosen.get("payload", {}) as Dictionary).get("attackers", [])
	assert_true(attackers.size() >= 1)
	var includes_attacker := false
	for entry in attackers:
		if entry is Dictionary and int((entry as Dictionary).get("instance_id", -1)) == 800:
			includes_attacker = true
			assert_eq(int((entry as Dictionary).get("target_seat", -1)), 1)
	assert_true(includes_attacker, "attacker used for Breakthrough lethal")


func test_heuristic_bot_without_breakthrough_avoids_suicidal_blocked_attack() -> void:
	var engine = _start()
	_inject_unit(engine, 0, 810, 4, 1)
	_inject_unit(engine, 1, 811, 2, 2)
	engine.state.get_player(1)["life"] = 2
	_to_combat(engine)
	var view: Dictionary = engine.get_player_view(0)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var chosen: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
	assert_eq(str(chosen.get("type", "")), "end_phase", "no Breakthrough means blocker prevents lethal")


func test_ai_valuations_respect_cannot_be_blocked_and_must_be_blocked() -> void:
	# Unblockable attacker: lethal search ignores blockers and bot attacks for lethal.
	var engine = _start()
	_inject_unit(engine, 0, 820, 3, 2, {"capability_flags": ["cannot_be_blocked"]})
	_inject_unit(engine, 1, 821, 2, 2)
	engine.state.get_player(1)["life"] = 3
	_to_combat(engine)
	var view: Dictionary = engine.get_player_view(0)
	var declare_action := {
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 820, "target_seat": 1}]},
	}
	assert_true(
		MechanicsScoringScript.action_deals_lethal(view, 0, declare_action),
		"unblockable attacker cannot be chump-blocked for lethal search",
	)
	# Declare with the unblockable attacker rather than skipping against a blocker.
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var chosen: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
	assert_eq(str(chosen.get("type", "")), "declare_attackers", "bot attacks with unblockable attacker")
	var chosen_attackers: Array = (chosen.get("payload", {}) as Dictionary).get("attackers", [])
	assert_true(chosen_attackers.size() >= 1)
	assert_eq(int((chosen_attackers[0] as Dictionary).get("instance_id", -1)), 820)
	# Defender must block the must_be_blocked attacker: bot chooses assign_blockers, not skip.
	var engine2 = _start()
	_inject_unit(engine2, 0, 830, 2, 2, {"capability_flags": ["must_be_blocked"]})
	_inject_unit(engine2, 1, 831, 1, 2)
	_to_combat(engine2)
	assert_true(
		(
			engine2
			. submit_action(
				{
					"action_id": int(engine2.state.next_action_id),
					"actor": 0,
					"type": "declare_attackers",
					"payload": {"attackers": [{"instance_id": 830, "target_seat": 1}]},
				}
			)
			. get("ok", false)
		)
	)
	var defender_view: Dictionary = engine2.get_player_view(1)
	var defender_legal: Array = LegalActionsScript.list_legal_actions(engine2)
	var defender_action: Dictionary = HeuristicBotScript.choose_action(defender_view, defender_legal, 1)
	assert_eq(
		str(defender_action.get("type", "")),
		"assign_blockers",
		"defender bot must assign a blocker to a must_be_blocked attacker",
	)
