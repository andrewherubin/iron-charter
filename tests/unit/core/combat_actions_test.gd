extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "combat",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": [],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": [],
			},
		],
	}


func _start() -> GameEngineScript:
	var e = GameEngineScript.create_match(_config())
	e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	return e


func test_unblocked_attack_deals_damage() -> void:
	var engine = _start()
	# Put a ready attacker on battlefield
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [500]
	engine.state.card_instances["500"] = {
		"instance_id": 500,
		"card_id": "a",
		"name": "A",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 3,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	# Advance to COMBAT
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})  # START->DRAW
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})  # DRAW->DEV
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})  # DEV->COMBAT
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)

	var r = (
		engine
		. submit_action(
			{
				"action_id": 5,
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 500, "target_seat": 1}]},
			}
		)
	)
	assert_true(r.get("ok", false), "declare should succeed: %s" % str(r))
	assert_true(
		engine.submit_action({"action_id": 6, "actor": 1, "type": "skip_blocks", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 7, "actor": 0, "type": "resolve_combat", "payload": {}}).get("ok", false)
	)
	assert_eq(int(engine.state.get_player(1)["life"]), 27)


func test_blocked_combat_destroys_blocker_and_attacker_survives() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [500]
	p2["zones"]["battlefield"] = [600]
	engine.state.card_instances["500"] = {
		"instance_id": 500,
		"card_id": "a",
		"name": "A",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 3,
		"toughness": 3,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	engine.state.card_instances["600"] = {
		"instance_id": 600,
		"card_id": "b",
		"name": "B",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	# to COMBAT
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": 5,
					"actor": 0,
					"type": "declare_attackers",
					"payload": {"attackers": [{"instance_id": 500, "target_seat": 1}]}
				}
			)
			. get("ok", false)
		)
	)
	var block_r = (
		engine
		. submit_action(
			{
				"action_id": 6,
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 600, "attacker_instance_id": 500}]},
			}
		)
	)
	assert_true(block_r.get("ok", false), "block should succeed: %s" % str(block_r))
	var res_r = engine.submit_action({"action_id": 7, "actor": 0, "type": "resolve_combat", "payload": {}})
	assert_true(res_r.get("ok", false), "resolve should succeed: %s" % str(res_r))
	# blocker took 3 >= 2 dies, attacker took 1 < 3 lives
	assert_eq(str(engine.state.get_player(1)["zones"]["battlefield"]), "[]", "blocker should be gone")
	assert_eq(str(engine.state.get_player(1)["zones"]["graveyard"]), "[600]", "blocker should be in discard")
	assert_eq(str(engine.state.get_player(0)["zones"]["battlefield"]), "[500]", "attacker should remain")
	assert_eq(int(engine.state.card_instances["500"]["damage"]), 1)
	assert_eq(int(engine.state.get_player(1)["life"]), 30)


func test_no_attackers_allows_end_phase() -> void:
	var engine = _start()
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)
	var r = engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r.get("ok", false), "should be able to end combat with no attackers")
	assert_eq(engine.state.phase, GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	var r2 = engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r2.get("ok", false), "should be able to end post-combat development")
	assert_eq(engine.state.phase, GameStateScript.Phase.END)


func test_leader_destroyed_in_combat_returns_to_leader_zone_with_tax() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [500]
	p2["zones"]["battlefield"] = [700]
	p2["leader"]["instance_id"] = 700
	engine.state.card_instances["500"] = {
		"instance_id": 500,
		"card_id": "a",
		"name": "A",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 3,
		"toughness": 3,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	engine.state.card_instances["700"] = {
		"instance_id": 700,
		"card_id": "mil_leader",
		"name": "ML",
		"kind": "leader",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": 5,
					"actor": 0,
					"type": "declare_attackers",
					"payload": {"attackers": [{"instance_id": 500, "target_seat": 1}]}
				}
			)
			. get("ok", false)
		)
	)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": 6,
					"actor": 1,
					"type": "assign_blockers",
					"payload": {"assignments": [{"blocker_instance_id": 700, "attacker_instance_id": 500}]}
				}
			)
			. get("ok", false)
		)
	)
	assert_true(
		engine.submit_action({"action_id": 7, "actor": 0, "type": "resolve_combat", "payload": {}}).get("ok", false)
	)
	assert_true(engine.state.get_player(1)["zones"]["leader_zone"].has(700))
	assert_false(engine.state.get_player(1)["zones"]["battlefield"].has(700))
	assert_eq(int(engine.state.get_player(1)["leader"]["tax_generic"]), 2)


func test_end_phase_clears_damage() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [700]
	engine.state.card_instances["700"] = {
		"instance_id": 700,
		"card_id": "dmg",
		"name": "Damaged",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 5,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 3,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	# START -> DRAW -> DEV -> COMBAT -> POST-COMBAT DEVELOPMENT -> END
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var post = engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(post.get("ok", false), "should enter Post-Combat Development: %s" % str(post))
	assert_eq(engine.state.phase, GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	assert_eq(
		int(engine.state.card_instances["700"].get("damage", -1)), 3, "damage persists in Post-Combat Development"
	)
	var r = engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r.get("ok", false), "should enter END: %s" % str(r))
	assert_eq(engine.state.phase, GameStateScript.Phase.END)
	var card = engine.state.card_instances["700"]
	assert_eq(int(card.get("damage", -1)), 0)


func test_unblocked_attack_can_eliminate_and_win() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [800]
	engine.state.card_instances["800"] = {
		"instance_id": 800,
		"card_id": "a",
		"name": "Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	engine.state.get_player(1)["life"] = 1
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var dec = {
		"action_id": 5,
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 800, "target_seat": 1}]},
	}
	assert_true(engine.submit_action(dec).get("ok", false))
	assert_true(
		engine.submit_action({"action_id": 6, "actor": 1, "type": "skip_blocks", "payload": {}}).get("ok", false)
	)
	var res = engine.submit_action({"action_id": 7, "actor": 0, "type": "resolve_combat", "payload": {}})
	assert_true(res.get("ok", false), "resolve should work: %s" % str(res))
	var p2 = engine.state.get_player(1)
	assert_eq(int(p2["status"]), 1)
	assert_true(engine.state.game_over)
	assert_eq(engine.state.winner_seat, 0)


func test_removed_attacker_does_not_deal_damage_but_was_committed() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [800]
	engine.state.card_instances["800"] = {
		"instance_id": 800,
		"card_id": "a",
		"name": "Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	var target_life_before = int(engine.state.get_player(1)["life"])
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var dec = {
		"action_id": 5,
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 800, "target_seat": 1}]},
	}
	assert_true(engine.submit_action(dec).get("ok", false))
	# Simulate attacker removal before combat resolution (e.g. trigger/effect window in full rules).
	var attacker = engine.state.card_instances["800"]
	assert_true(bool(attacker.get("committed", false)))
	attacker["zone"] = "graveyard"
	engine.state.get_player(0)["zones"]["battlefield"].erase(800)
	engine.state.get_player(0)["zones"]["graveyard"].append(800)
	assert_true(
		engine.submit_action({"action_id": 6, "actor": 1, "type": "skip_blocks", "payload": {}}).get("ok", false)
	)
	var res = engine.submit_action({"action_id": 7, "actor": 0, "type": "resolve_combat", "payload": {}})
	assert_true(res.get("ok", false), "resolve should work: %s" % str(res))
	# Damage prevented because attacker was removed.
	assert_eq(int(engine.state.get_player(1)["life"]), target_life_before)
	# Commitment happened at declaration (rule 6.2): still marked committed.
	assert_true(bool(attacker.get("committed", false)))


func test_multi_blocker_lethal_assignment_destroys_all_involved() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [910]
	p2["zones"]["battlefield"] = [920, 921]
	engine.state.card_instances["910"] = {
		"instance_id": 910,
		"card_id": "a",
		"name": "Big Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 4,
		"toughness": 4,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	for bid in [920, 921]:
		engine.state.card_instances[str(bid)] = {
			"instance_id": bid,
			"card_id": "b%s" % str(bid),
			"name": "Blocker%s" % str(bid),
			"kind": "unit",
			"factions": ["military"],
			"cost": {"generic": 0, "pips": {}},
			"power": 2,
			"toughness": 2,
			"owner_seat": 1,
			"controller_seat": 1,
			"zone": "battlefield",
			"face_up": true,
			"ready": true,
			"committed": false,
			"summoning_sick": false,
			"damage": 0,
			"processed_faction": "",
			"effects": [],
			"trigger": "",
			"may": false,
		}
	# To COMBAT
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var dec = {
		"action_id": 5,
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 910, "target_seat": 1}]}
	}
	assert_true(engine.submit_action(dec).get("ok", false))
	# Both blockers block attacker 910 (P2 is actor for block action in this engine? check)
	var blk = {
		"action_id": 6,
		"actor": 0,
		"type": "assign_blockers",
		"payload":
		{
			"assignments":
			[
				{"blocker_instance_id": 920, "attacker_instance_id": 910},
				{"blocker_instance_id": 921, "attacker_instance_id": 910}
			]
		},
	}
	var blk_res = engine.submit_action(blk)
	if not blk_res.get("ok", false):
		# Try actor 1 (defender assigns blockers)
		blk["actor"] = 1
		blk_res = engine.submit_action(blk)
	assert_true(blk_res.get("ok", false), "block should work: %s" % str(blk_res))
	var res = engine.submit_action({"action_id": 7, "actor": 0, "type": "resolve_combat", "payload": {}})
	assert_true(res.get("ok", false), "resolve should work: %s" % str(res))
	# All should be destroyed (attacker took 4, each blocker took 2 lethal).
	assert_false(p1["zones"]["battlefield"].has(910))
	assert_false(p2["zones"]["battlefield"].has(920))
	assert_false(p2["zones"]["battlefield"].has(921))


func test_summoning_sick_unit_cannot_attack_but_can_block() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [930, 932]
	p2["zones"]["battlefield"] = [931]
	engine.state.card_instances["930"] = {
		"instance_id": 930,
		"card_id": "a",
		"name": "Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	engine.state.card_instances["931"] = {
		"instance_id": 931,
		"card_id": "b",
		"name": "Sick Blocker",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 3,
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": true,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	engine.state.card_instances["932"] = {
		"instance_id": 932,
		"card_id": "c",
		"name": "Sick Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": true,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	# Move to COMBAT.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))

	# Summoning-sick attacker should be illegal.
	var bad = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 932, "target_seat": 1}]},
			}
		)
	)
	assert_false(bad.get("ok", true), "summoning-sick unit must not attack")

	# Legal attack with ready attacker.
	var atk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 930, "target_seat": 1}]},
			}
		)
	)
	assert_true(atk.get("ok", false), "ready attacker should attack: %s" % str(atk))

	# Summoning-sick defender can block.
	var blk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 931, "attacker_instance_id": 930}]},
			}
		)
	)
	assert_true(blk.get("ok", false), "summoning-sick unit should be able to block: %s" % str(blk))
	var res = engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}}
	)
	assert_true(res.get("ok", false), "combat should resolve: %s" % str(res))
	# Attacker (2 power) into 3-toughness blocker: attacker lives, blocker takes 2.
	assert_true(p1["zones"]["battlefield"].has(930))
	assert_true(p2["zones"]["battlefield"].has(931))
	assert_eq(int(engine.state.card_instances["931"].get("damage", 0)), 2)


func test_committed_unit_cannot_block() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [940]
	p2["zones"]["battlefield"] = [941]
	engine.state.card_instances["940"] = {
		"instance_id": 940,
		"card_id": "a",
		"name": "Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	engine.state.card_instances["941"] = {
		"instance_id": 941,
		"card_id": "b",
		"name": "Committed Blocker",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 3,
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "battlefield",
		"face_up": true,
		"ready": false,
		"committed": true,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}

	# Move to COMBAT.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))

	var atk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 940, "target_seat": 1}]},
			}
		)
	)
	assert_true(atk.get("ok", false), "attack should be declared: %s" % str(atk))

	var blk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 941, "attacker_instance_id": 940}]},
			}
		)
	)
	assert_false(blk.get("ok", true), "committed unit must not block")


func test_committed_unit_cannot_attack() -> void:
	var engine = _start()
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [950]
	engine.state.card_instances["950"] = {
		"instance_id": 950,
		"card_id": "a",
		"name": "Committed Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": true,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}

	# Move to COMBAT.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))

	var atk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 950, "target_seat": 1}]},
			}
		)
	)
	assert_false(atk.get("ok", true), "committed unit must not attack")


func test_illegal_attack_declaration_does_not_mutate_state() -> void:
	# Rule 5.5: illegal action must be rejected without partial state mutation.
	var engine = _start()
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [960]
	engine.state.card_instances["960"] = {
		"instance_id": 960,
		"card_id": "a",
		"name": "Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}

	# Move to COMBAT.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))

	var before = engine.state.to_canonical_dict().duplicate(true)
	var hash_before = engine.state.state_hash()
	var next_before = int(engine.state.next_action_id)

	var bad = (
		engine
		. submit_action(
			{
				"action_id": next_before,
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 999999, "target_seat": 1}]},
			}
		)
	)
	assert_false(bad.get("ok", true), "invalid attacker should be rejected")
	assert_eq(engine.state.to_canonical_dict(), before, "state must not mutate on illegal action")
	assert_eq(engine.state.state_hash(), hash_before, "hash must not change on illegal action")
	assert_eq(int(engine.state.next_action_id), next_before, "action id must not advance on illegal action")
	assert_false(bool(engine.state.card_instances["960"].get("committed", true)))
	assert_true(bool(engine.state.card_instances["960"].get("ready", false)))


func test_combat_elimination_of_one_opponent_does_not_end_ffa_game() -> void:
	# Rule 1.5/7.2: eliminating one opponent in multiplayer FFA continues game.
	var config = {
		"match_id": "ffa_combat",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{"card_id": "i1", "name": "I1", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i2", "name": "I2", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i3", "name": "I3", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i4", "name": "I4", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i5", "name": "I5", "kind": "unit", "factions": ["industry"]},
				],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					{"card_id": "m1", "name": "M1", "kind": "unit", "factions": ["military"]},
					{"card_id": "m2", "name": "M2", "kind": "unit", "factions": ["military"]},
					{"card_id": "m3", "name": "M3", "kind": "unit", "factions": ["military"]},
					{"card_id": "m4", "name": "M4", "kind": "unit", "factions": ["military"]},
					{"card_id": "m5", "name": "M5", "kind": "unit", "factions": ["military"]},
				],
			},
			{
				"name": "P3",
				"primary_faction": "commerce",
				"deck_config":
				[
					{"card_id": "c1", "name": "C1", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c2", "name": "C2", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c3", "name": "C3", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c4", "name": "C4", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c5", "name": "C5", "kind": "unit", "factions": ["commerce"]},
				],
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p2["life"] = 1
	p1["zones"]["battlefield"] = [970]
	engine.state.card_instances["970"] = {
		"instance_id": 970,
		"card_id": "a",
		"name": "Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}

	# Move to COMBAT.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var atk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 970, "target_seat": 1}]},
			}
		)
	)
	assert_true(atk.get("ok", false), "attack should be declared: %s" % str(atk))
	# No blockers: skip and resolve.
	var skip = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "skip_blocks",
				"payload": {},
			}
		)
	)
	assert_true(skip.get("ok", false), "skip blocks should work: %s" % str(skip))
	var res = (
		engine
		. submit_action(
			{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}},
		)
	)
	assert_true(res.get("ok", false), "resolve should work: %s" % str(res))

	# End combat -> Post-Combat Development -> End -> next living player's turn.
	for _step in range(3):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)

	p2 = engine.state.get_player(1)
	assert_eq(int(p2.get("status", 0)), 1)  # ELIMINATED
	assert_false(engine.state.game_over, "game should continue with P3 alive")
	assert_eq(int(engine.state.active_seat), 2, "turn should advance to P3")
