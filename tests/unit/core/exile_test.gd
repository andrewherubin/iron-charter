extends "res://tests/unit/core/exile_test_support.gd"
## Deterministic tests for the Exile zone, exile, blink, and exile_on_death.


func test_exile_zone_exists_is_public_serialized_and_replay_deterministic() -> void:
	var engine := _run_exile_script()
	assert_true(GameStateScript.ZONE_NAMES.has("exile"), "exile should be a canonical zone name")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_true(p1["zones"].has("exile"), "players should start with an exile zone")
	assert_true(p2["zones"].has("exile"), "players should start with an exile zone")
	assert_eq(int(p1["zones"]["exile"].size()), 0, "P1 exile should start empty")
	assert_eq(int(p2["zones"]["exile"].size()), 1, "exiled victim should be in owner P2 exile")
	var victim_id := int(p2["zones"]["exile"][0])
	var victim: Dictionary = engine.state.card_instances[str(victim_id)]
	assert_eq(str(victim.get("zone", "")), "exile")
	assert_true(bool(victim.get("face_up", false)), "exiled cards are face up")
	assert_false(p2["zones"]["graveyard"].has(victim_id), "exile must not also be in graveyard")
	assert_false(p2["zones"]["battlefield"].has(victim_id), "exile must leave battlefield")
	# Opponent view exposes exile as a public zone with full card identity.
	var view_p1: Dictionary = engine.get_player_view(0)
	var p2_public: Dictionary = view_p1["players"][1]
	var exile_view: Dictionary = p2_public["zones"]["exile"]
	assert_eq(int(exile_view.get("count", -1)), 1, "opponent sees exile count")
	var shown: Dictionary = (exile_view["cards"] as Array)[0]
	assert_eq(int(shown.get("instance_id", -1)), victim_id, "opponent sees exiled card identity")
	assert_eq(str(shown.get("card_id", "")), "victim_unit", "exile is public face-up info")
	assert_eq(str(shown.get("zone", "")), "exile")
	assert_eq(int(p2_public["zone_counts"].get("exile", -1)), 1, "zone_counts includes exile")
	var own_view: Dictionary = engine.get_player_view(1)
	assert_eq(int(own_view["you"]["zones"]["exile"].get("count", -1)), 1)
	# Serialization round-trips the exile zone and deterministic replay matches.
	var restored = GameEngineScript.deserialize(engine.serialize())
	assert_eq(restored.state.state_hash(), engine.state.state_hash(), "serialized state hash must round trip")
	assert_eq(restored.state.get_player(1)["zones"]["exile"], engine.state.get_player(1)["zones"]["exile"])
	var replay := _run_exile_script()
	assert_eq(replay.state.state_hash(), engine.state.state_hash(), "exile replay hash must be deterministic")
	assert_eq(
		JSON.stringify(GameStateScript.canonicalize(replay.serialize())),
		JSON.stringify(GameStateScript.canonicalize(engine.serialize())),
		"exile replay serialization must match"
	)
	# Elimination clears the exile zone and removes cards from active play.
	var events: Array = []
	engine._eliminate_player(1, "test_elimination", events)
	assert_eq(int(engine.state.get_player(1)["zones"]["exile"].size()), 0, "elimination clears exile")
	assert_eq(str(engine.state.card_instances[str(victim_id)].get("zone", "")), "eliminated")


func test_exile_effect_moves_battlefield_permanents_without_death_events() -> void:
	var engine := _two_player_engine(_deck_of(_directive_exile()), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var watcher := _spawn_permanent(engine, 0, "watcher", "unit", 1, 1, _destroy_trigger_abilities())
	var victim := _spawn_permanent(engine, 1, "victim_unit", "unit", 2, 2)
	var enemy_infra := _spawn_permanent(engine, 1, "victim_infra", "infrastructure", 0, 0)
	engine.state.card_instances[str(victim)]["damage"] = 1
	engine.state.card_instances[str(victim)]["committed"] = true
	engine.state.card_instances[str(victim)]["ready"] = false
	engine.state.card_instances[str(victim)]["pinned"] = true
	var baseline: int = engine.event_log.size()
	var play := _play_directive(engine, 0, "dir_exile", [{"instance_id": victim}])
	var events: Array = play.get("events", [])
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_true(p2["zones"]["exile"].has(victim), "victim unit should be in owner exile")
	assert_false(p2["zones"]["battlefield"].has(victim), "victim leaves battlefield")
	assert_false(p2["zones"]["graveyard"].has(victim), "exile is not destruction or graveyard")
	assert_false(p1["zones"]["exile"].has(victim), "cards go to their owner's exile zone")
	var victim_card: Dictionary = engine.state.card_instances[str(victim)]
	assert_eq(str(victim_card.get("zone", "")), "exile")
	assert_eq(int(victim_card.get("damage", -1)), 0, "exile clears damage")
	assert_false(bool(victim_card.get("committed", true)), "exile clears committed")
	assert_false(bool(victim_card.get("ready", true)), "exile clears ready")
	assert_false(victim_card.has("pinned"), "exile clears pinned")
	assert_true(_events_of_type(events, "unit_destroyed").is_empty(), "exile is not destruction")
	assert_true(_events_of_type(events, "permanent_destroyed").is_empty(), "no destruction event")
	assert_true(_events_of_type(events, "ability_trigger_resolved").is_empty(), "no death trigger resolves")
	assert_eq(int(p1.get("shield", -1)), 0, "destroy watcher must not trigger from exile")
	var exiled_event := _event_of_type(events, "card_exiled")
	var payload: Dictionary = exiled_event.get("payload", {})
	assert_eq(str(payload.get("reason", "")), "exile")
	assert_eq(str(payload.get("from_zone", "")), "battlefield")
	assert_eq(str(payload.get("card_id", "")), "victim_unit")
	assert_eq(int(payload.get("owner_seat", -1)), 1)
	assert_false(bool(payload.get("token", true)))
	assert_true(bool(payload.get("to_exile", false)))
	# Exile also works on infrastructure without destruction events.
	var infra_result := _apply_effect(
		engine,
		0,
		{"op": "exile", "target": {"scope": "any_permanent"}},
		{"instance_id": enemy_infra},
		{"instance_id": watcher}
	)
	assert_true(infra_result.get("ok", false), "exiling infrastructure should succeed")
	assert_true(p2["zones"]["exile"].has(enemy_infra), "infrastructure goes to owner exile")
	var inf_events: Array = infra_result.get("events", [])
	assert_true(_events_of_type(inf_events, "permanent_destroyed").is_empty(), "no permanent_destroyed")
	assert_eq(str(engine.state.card_instances[str(enemy_infra)].get("zone", "")), "exile")
	assert_true(_events_of_type(engine.event_log.slice(baseline), "unit_destroyed").is_empty())


func test_exile_effect_moves_graveyard_cards_and_blocks_recovery_and_return() -> void:
	var exile_grave := _directive_exile("dir_exile_grave", "own_graveyard_card")
	var recover_dir := _directive_card("dir_recover", "underworld", [{"op": "recover_unit", "count": 1}])
	var deck: Array = [
		exile_grave.duplicate(true),
		exile_grave.duplicate(true),
		exile_grave.duplicate(true),
		exile_grave.duplicate(true),
		recover_dir.duplicate(true),
		recover_dir.duplicate(true),
		recover_dir.duplicate(true),
		recover_dir.duplicate(true),
	]
	var engine := _two_player_engine(deck, _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var older_unit := _spawn_graveyard_card(engine, 0, "older_dead_unit", "unit")
	var top_dead_unit := _spawn_graveyard_card(engine, 0, "top_dead_unit", "unit")
	var enemy_dead := _spawn_graveyard_card(engine, 1, "enemy_dead_unit", "unit")
	_play_directive(engine, 0, "dir_exile_grave", [{"instance_id": top_dead_unit}])
	assert_true(p1["zones"]["exile"].has(top_dead_unit), "graveyard card moves to owner exile")
	assert_false(p1["zones"]["graveyard"].has(top_dead_unit), "exiled card leaves graveyard")
	assert_eq(str(engine.state.card_instances[str(top_dead_unit)].get("zone", "")), "exile")
	var baseline: int = engine.event_log.size()
	var hand_before: int = (p1["zones"]["hand"] as Array).size()
	_play_directive(engine, 0, "dir_recover")
	var events := _events_since(engine, baseline)
	var recovered_events := _events_of_type(events, "card_recovered")
	assert_eq(recovered_events.size(), 1, "recover_unit recovers only the remaining graveyard card")
	assert_eq(
		int((recovered_events[0] as Dictionary).get("payload", {}).get("instance_id", -1)),
		older_unit,
		"exiled unit is invisible to graveyard recovery"
	)
	assert_true(p1["zones"]["hand"].has(older_unit), "older graveyard unit returns to hand")
	assert_eq((p1["zones"]["hand"] as Array).size(), hand_before, "directive left hand, unit entered hand")
	assert_false(p1["zones"]["hand"].has(top_dead_unit), "exiled card cannot be recovered")
	assert_true(p1["zones"]["exile"].has(top_dead_unit), "exiled card stays in exile")
	# Normal return effects cannot target or retrieve an exiled card.
	var return_result := _apply_effect(
		engine, 0, {"op": "return_to_hand", "target": {"scope": "any_unit"}}, {"instance_id": top_dead_unit}
	)
	assert_false(bool(return_result.get("ok", false)), "return_to_hand must reject exiled target")
	assert_eq(str(return_result.get("error", "")), "INVALID_TARGET")
	assert_true(p1["zones"]["exile"].has(top_dead_unit), "exiled target stayed in exile")
	# Exiling from an opponent's graveyard uses the owner's exile zone.
	var opp_result := _apply_effect(
		engine, 0, {"op": "exile", "target": {"scope": "opponent_graveyard_card"}}, {"instance_id": enemy_dead}
	)
	assert_true(opp_result.get("ok", false), "exiling opponent graveyard card should succeed")
	assert_true(p2["zones"]["exile"].has(enemy_dead), "card goes to its owner's exile zone")
	assert_false(p2["zones"]["graveyard"].has(enemy_dead))
	assert_false(p1["zones"]["exile"].has(enemy_dead))


func test_exile_token_ceases_to_exist_instead_of_entering_exile() -> void:
	var engine := _two_player_engine(_deck_of(_directive_exile()), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var token_id := TokenHelperScript.create_token(engine, 1, "test_worker_token")
	assert_true(token_id > 0, "token should be created")
	var play := _play_directive(engine, 0, "dir_exile", [{"instance_id": token_id}])
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_false(p2["zones"]["battlefield"].has(token_id), "token leaves battlefield")
	assert_false(p2["zones"]["exile"].has(token_id), "token must not enter exile")
	assert_false(p2["zones"]["graveyard"].has(token_id), "token must not enter graveyard")
	assert_false(p1["zones"]["exile"].has(token_id), "token must not enter opponent exile")
	assert_false(engine.state.card_instances.has(str(token_id)), "token instance ceases to exist")
	var events: Array = play.get("events", [])
	assert_true(_events_of_type(events, "unit_destroyed").is_empty(), "token exile is not destruction")
	var exiled_event := _event_of_type(events, "card_exiled")
	var payload: Dictionary = exiled_event.get("payload", {})
	assert_true(bool(payload.get("token", false)), "event marks token")
	assert_false(bool(payload.get("to_exile", true)), "event marks no exile entry")
	assert_eq(str(payload.get("card_id", "")), "test_worker_token")


func test_blink_resets_state_preserves_permanent_buffs_and_triggers_deploy() -> void:
	var engine := _two_player_engine(_deck_of(_directive_blink()), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var unit := _spawn_permanent(engine, 0, "blink_unit", "unit", 2, 2, _deploy_unit_trigger_abilities())
	var perm_buff := _apply_effect(
		engine,
		0,
		{
			"op": "modify_stats",
			"target": {"scope": "friendly_unit"},
			"power": 1,
			"toughness": 1,
			"duration": "permanent",
		},
		{"instance_id": unit}
	)
	assert_true(perm_buff.get("ok", false), "permanent buff applies")
	var temp_buff := _apply_effect(
		engine,
		0,
		{
			"op": "modify_stats",
			"target": {"scope": "friendly_unit"},
			"power": 2,
			"toughness": 2,
			"duration": "until_end_of_turn",
		},
		{"instance_id": unit}
	)
	assert_true(temp_buff.get("ok", false), "temporary buff applies")
	var card: Dictionary = engine.state.card_instances[str(unit)]
	assert_eq(int(card.get("power", 0)), 5, "base 2 + permanent 1 + temporary 2")
	assert_eq(int(card.get("toughness", 0)), 5)
	card["damage"] = 1
	card["committed"] = true
	card["ready"] = false
	card["summoning_sick"] = true
	card["pinned"] = true
	var baseline: int = engine.event_log.size()
	var play := _play_directive(engine, 0, "dir_blink", [{"instance_id": unit}])
	var events := _events_since(engine, baseline)
	var p1_after: Dictionary = engine.state.get_player(0)
	assert_true(p1_after["zones"]["battlefield"].has(unit), "blinked unit returns to battlefield")
	assert_false(p1_after["zones"]["exile"].has(unit), "blinked unit leaves exile")
	assert_false(p1_after["zones"]["graveyard"].has(unit), "blink is not destruction")
	assert_eq(str(card.get("zone", "")), "battlefield")
	assert_true(bool(card.get("ready", false)), "blinked permanent returns ready")
	assert_false(bool(card.get("committed", true)), "committed clears")
	assert_true(bool(card.get("summoning_sick", false)), "blinked permanent has summoning sickness")
	assert_eq(int(card.get("damage", -1)), 0, "damage clears")
	assert_false(card.has("pinned"), "pinned clears")
	assert_eq(int(card.get("base_power", 0)), 3, "permanent stat modification preserved in base stats")
	assert_eq(int(card.get("base_toughness", 0)), 3)
	assert_eq(int(card.get("power", 0)), 3, "temporary buff cleared; permanent buff kept")
	assert_eq(int(card.get("toughness", 0)), 3)
	assert_eq((engine.state.temporary_effects as Array).size(), 0, "temporary effects cleared on blink")
	assert_eq(int(p1_after.get("shield", -1)), 2, "unit_deployed trigger fires once on blink return")
	assert_true(_events_of_type(events, "unit_destroyed").is_empty(), "blink does not emit destruction")
	var exiled_index := _event_index(events, "card_exiled", "reason", "blink")
	var returned_index := _event_index(events, "card_returned_from_exile", "to_zone", "battlefield")
	var deployed_index := _event_index(events, "unit_deployed", "via", "blink")
	assert_true(exiled_index >= 0, "blink emits card_exiled")
	assert_true(returned_index > exiled_index, "card returns after being exiled")
	assert_true(deployed_index > returned_index, "deploy event follows the return")
	var deployed_payload: Dictionary = _event_of_type(events, "unit_deployed").get("payload", {})
	assert_eq(str(deployed_payload.get("via", "")), "blink")
	var returned_payload: Dictionary = _event_of_type(events, "card_returned_from_exile").get("payload", {})
	assert_eq(str(returned_payload.get("reason", "")), "blink")
	assert_true(_events_of_type(events, "ability_trigger_resolved").size() == 1, "deploy trigger resolved once")
	assert_true(bool(play.get("ok", false)))


func test_blink_infrastructure_leader_and_token_interactions() -> void:
	var engine := _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")),
		_deck_of(_unit_card("mil_filler", "military")),
		{"leader_config": _leader_config("industry")}
	)
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var infra_abilities := [
		{
			"kind": "triggered",
			"trigger": "infrastructure_deployed",
			"effects": [{"op": "gain_shield", "amount": 1}],
		}
	]
	var infra := _spawn_permanent(engine, 0, "blink_infra", "infrastructure", 0, 0, infra_abilities)
	var baseline_infra: int = engine.event_log.size()
	var infra_result := _apply_effect(
		engine, 0, {"op": "blink", "target": {"scope": "friendly_permanent"}}, {"instance_id": infra}
	)
	assert_true(infra_result.get("ok", false), "blinking infrastructure should succeed")
	var infra_events: Array = infra_result.get("events", [])
	assert_true(engine.state.get_player(0)["zones"]["battlefield"].has(infra))
	assert_eq(int(engine.state.get_player(0).get("shield", 0)), 1, "infrastructure_deployed trigger fires")
	assert_true(_event_index(infra_events, "infrastructure_deployed", "via", "blink") >= 0)
	assert_eq(str(engine.state.card_instances[str(infra)].get("zone", "")), "battlefield")
	assert_true(_events_since(engine, baseline_infra).size() > 0)
	# Leader blink does not collect tax or return to Leader Zone.
	var leader_id := int(engine.state.get_player(0)["leader"]["instance_id"])
	_require_ok(engine, 0, "deploy_leader", {"payment": {}})
	assert_true(engine.state.get_player(0)["zones"]["battlefield"].has(leader_id))
	var baseline_leader: int = engine.event_log.size()
	var leader_result := _apply_effect(
		engine, 0, {"op": "blink", "target": {"scope": "friendly_leader"}}, {"instance_id": leader_id}
	)
	assert_true(leader_result.get("ok", false), "blinking Leader should succeed")
	var leader_events := _events_since(engine, baseline_leader)
	var p1: Dictionary = engine.state.get_player(0)
	assert_true(p1["zones"]["battlefield"].has(leader_id), "Leader returns to battlefield")
	assert_false(p1["zones"]["leader_zone"].has(leader_id), "Leader blink does not use Leader Zone")
	assert_eq(int(p1["leader"].get("tax_generic", -1)), 0, "Leader blink does not add tax")
	var left := _event_of_type(leader_events, "leader_left_battlefield")
	assert_eq(str(left.get("payload", {}).get("reason", "")), "exiled")
	assert_true(_events_of_type(leader_events, "leader_destroyed").is_empty())
	assert_true(_event_index(leader_events, "leader_deployed", "via", "blink") >= 0)
	assert_true(bool(engine.state.card_instances[str(leader_id)].get("summoning_sick", false)))
	# Blinking a token removes it permanently; tokens cannot return from exile.
	var token_id := TokenHelperScript.create_token(engine, 0, "test_worker_token")
	var baseline_token: int = engine.event_log.size()
	var token_result := _apply_effect(
		engine, 0, {"op": "blink", "target": {"scope": "friendly_permanent"}}, {"instance_id": token_id}
	)
	assert_true(token_result.get("ok", false), "blink token resolves as exile-and-vanish")
	var token_events := _events_since(engine, baseline_token)
	assert_false(engine.state.card_instances.has(str(token_id)), "token instance erased")
	assert_false(p1["zones"]["battlefield"].has(token_id))
	assert_false(p1["zones"]["exile"].has(token_id), "token never enters exile")
	assert_true(_events_of_type(token_events, "card_returned_from_exile").is_empty())
	assert_true(_events_of_type(token_events, "unit_deployed").is_empty())
	var token_exiled := _event_of_type(token_events, "card_exiled")
	assert_true(bool(token_exiled.get("payload", {}).get("token", false)))


func test_exile_on_death_replaces_destruction_and_prevents_death_triggers() -> void:
	var deck: Array = [
		_directive_ward().duplicate(true),
		_directive_ward().duplicate(true),
		_directive_ward().duplicate(true),
		_directive_ward().duplicate(true),
		(
			_directive_card(
				"dir_destroy", "military", [{"op": "destroy_permanent", "target": {"scope": "any_permanent"}}]
			)
			. duplicate(true)
		),
		(
			_directive_card(
				"dir_destroy", "military", [{"op": "destroy_permanent", "target": {"scope": "any_permanent"}}]
			)
			. duplicate(true)
		),
		(
			_directive_card(
				"dir_destroy", "military", [{"op": "destroy_permanent", "target": {"scope": "any_permanent"}}]
			)
			. duplicate(true)
		),
		(
			_directive_card(
				"dir_destroy", "military", [{"op": "destroy_permanent", "target": {"scope": "any_permanent"}}]
			)
			. duplicate(true)
		),
	]
	var engine := _two_player_engine(deck, _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var p1: Dictionary = engine.state.get_player(0)
	var watcher := _spawn_permanent(engine, 0, "death_watcher", "unit", 1, 1, _destroy_trigger_abilities())
	var warded := _spawn_permanent(engine, 0, "warded_unit", "unit", 2, 2)
	var ward_play := _play_directive(engine, 0, "dir_ward", [{"instance_id": warded}])
	var ward_events: Array = ward_play.get("events", [])
	assert_eq(_events_of_type(ward_events, "exile_on_death_granted").size(), 1, "ward grant event emitted")
	var warded_card: Dictionary = engine.state.card_instances[str(warded)]
	assert_true(bool(warded_card.get("exile_on_death", false)), "permanent ward status stored on card")
	var baseline_destroy: int = engine.event_log.size()
	_play_directive(engine, 0, "dir_destroy", [{"instance_id": warded}])
	var destroy_events := _events_since(engine, baseline_destroy)
	assert_true(p1["zones"]["exile"].has(warded), "warded unit is exiled instead of destroyed")
	assert_false(p1["zones"]["battlefield"].has(warded))
	assert_false(p1["zones"]["graveyard"].has(warded), "warded unit never enters graveyard")
	assert_true(_events_of_type(destroy_events, "unit_destroyed").is_empty(), "no unit_destroyed event")
	assert_true(_events_of_type(destroy_events, "permanent_destroyed").is_empty(), "no permanent_destroyed event")
	assert_true(_events_of_type(destroy_events, "ability_trigger_resolved").is_empty(), "no death triggers resolve")
	assert_eq(int(p1.get("shield", -1)), 0, "watcher must not trigger when destruction is replaced")
	var exiled := _event_of_type(destroy_events, "card_exiled")
	var exiled_payload: Dictionary = exiled.get("payload", {})
	assert_eq(str(exiled_payload.get("reason", "")), "exile_on_death")
	assert_eq(str(exiled_payload.get("from_zone", "")), "battlefield")
	var warded_after: Dictionary = engine.state.card_instances[str(warded)]
	assert_eq(str(warded_after.get("zone", "")), "exile")
	assert_true(bool(warded_after.get("face_up", false)))
	# Lethal damage cleanup also replaces destruction with exile.
	var lethal_warded := _spawn_permanent(engine, 0, "lethal_warded", "unit", 1, 1)
	var ward2 := _apply_effect(
		engine,
		0,
		{"op": "exile_on_death", "target": {"scope": "friendly_unit"}},
		{"instance_id": lethal_warded},
		{"instance_id": watcher}
	)
	assert_true(ward2.get("ok", false), "second ward applies")
	engine.state.card_instances[str(lethal_warded)]["damage"] = 1
	var baseline_lethal: int = engine.event_log.size()
	var checkpoint_events: Array = []
	engine._run_checkpoint(checkpoint_events)
	var lethal_events := checkpoint_events
	assert_true(p1["zones"]["exile"].has(lethal_warded), "lethal unit is exiled instead of dying")
	assert_false(p1["zones"]["graveyard"].has(lethal_warded))
	assert_true(_events_of_type(lethal_events, "unit_destroyed").is_empty(), "no unit_destroyed on lethal exile")
	assert_eq(int(p1.get("shield", -1)), 0, "death watcher does not trigger")
	assert_true(_event_of_type(lethal_events, "card_exiled").get("payload", {}).get("reason", "") == "exile_on_death")
	assert_true(baseline_lethal >= 0)


func test_exile_on_death_duration_expiry_and_tokens() -> void:
	var engine := _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var p1: Dictionary = engine.state.get_player(0)
	var unit := _spawn_permanent(engine, 0, "temporary_ward", "unit", 2, 2)
	var grant := _apply_effect(
		engine,
		0,
		{"op": "exile_on_death", "target": {"scope": "friendly_unit"}, "duration": "until_end_of_turn"},
		{"instance_id": unit}
	)
	assert_true(grant.get("ok", false), "temporary ward applies")
	assert_true(engine.state.temporary_effects.size() == 1, "temporary ward stored in temporary effects")
	assert_false(bool(engine.state.card_instances[str(unit)].get("exile_on_death", false)))
	engine._clear_end_of_turn_damage()
	assert_eq(engine.state.temporary_effects.size(), 0, "temporary ward expires at end of turn")
	var events: Array = []
	var destroy_result := EffectExecutorScript.apply_effect(
		engine, 0, {"op": "destroy_permanent", "target": {"scope": "friendly_unit"}}, {}, events, {"instance_id": unit}
	)
	assert_true(destroy_result.get("ok", false), "destroy resolves after ward expires")
	assert_true(p1["zones"]["graveyard"].has(unit), "unit dies normally after ward expires")
	assert_false(p1["zones"]["exile"].has(unit))
	assert_eq(_events_of_type(events, "unit_destroyed").size(), 1)
	# while_source_on_battlefield ward ends when its source leaves the battlefield.
	var source := _spawn_permanent(engine, 0, "ward_source", "unit", 1, 1)
	var target := _spawn_permanent(engine, 0, "ward_target", "unit", 2, 2)
	var while_grant := _apply_effect(
		engine,
		0,
		{
			"op": "exile_on_death",
			"target": {"scope": "friendly_unit"},
			"duration": "while_source_on_battlefield",
		},
		{"instance_id": target},
		{"instance_id": source}
	)
	assert_true(while_grant.get("ok", false), "while-source ward applies")
	var destroy_source_events: Array = []
	EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "friendly_unit"}},
		{},
		destroy_source_events,
		{"instance_id": source}
	)
	assert_true(p1["zones"]["graveyard"].has(source), "ward source destroyed")
	var target_events: Array = []
	EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "friendly_unit"}},
		{},
		target_events,
		{"instance_id": target}
	)
	assert_true(p1["zones"]["graveyard"].has(target), "ward ended when source left battlefield")
	assert_false(p1["zones"]["exile"].has(target))
	# A warded token is exiled (ceases to exist), never graveyard or exile.
	var token_id := TokenHelperScript.create_token(engine, 0, "test_worker_token")
	var token_grant := _apply_effect(
		engine, 0, {"op": "exile_on_death", "target": {"scope": "friendly_unit"}}, {"instance_id": token_id}
	)
	assert_true(token_grant.get("ok", false), "token can be warded")
	var token_events: Array = []
	EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "friendly_unit"}},
		{},
		token_events,
		{"instance_id": token_id}
	)
	assert_false(engine.state.card_instances.has(str(token_id)), "warded token ceases to exist")
	assert_false(p1["zones"]["exile"].has(token_id))
	assert_false(p1["zones"]["graveyard"].has(token_id))
	assert_true(_events_of_type(token_events, "unit_destroyed").is_empty())
	var token_exiled := _event_of_type(token_events, "card_exiled")
	assert_eq(str(token_exiled.get("payload", {}).get("reason", "")), "exile_on_death")
	assert_true(bool(token_exiled.get("payload", {}).get("token", false)))
