extends "res://tests/framework/test_case.gd"
## RESET-17B: token profiles, capability flags, +1/+1 counters, counter ops.
## Covers LEX 1.3-1.4, 3.3-3.4, 3.8, 3.12; edge cases E-07, E-09, E-10.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")


func _unit_def(
	card_id: String, faction: String = "industry", power: int = 2, toughness: int = 2, abilities: Array = []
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


func _deck(card: Dictionary, count: int = 8) -> Array:
	var out: Array = []
	for _i in range(count):
		out.append(card.duplicate(true))
	return out


func _token_defs() -> Dictionary:
	var file := FileAccess.open("res://data/generations/gen-01/compiled/dev/tokens.json", FileAccess.READ)
	assert_true(file != null, "compiled dev tokens.json should load")
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(parsed is Array, "compiled dev tokens should be an array")
	return ContentRuntimeScript.token_defs_to_runtime(parsed)


func _engine(token_defs: Dictionary = {}) -> GameEngine:
	var config := {
		"match_id": "reset17b",
		"seed": 4242,
		"first_player_seat": 0,
		"token_defs": token_defs,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": _deck(_unit_def("p1_filler", "industry", 1, 1)),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": _deck(_unit_def("p2_filler", "military", 1, 1)),
			},
		],
	}
	return GameEngineScript.create_match(config)


func _action(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	return engine.submit_action(
		{"action_id": engine.state.next_action_id, "actor": actor, "type": action_type, "payload": payload}
	)


func _start_to_development(engine) -> void:
	assert_true(_action(engine, 0, "start_match").get("ok", false), "start_match succeeds")
	assert_true(_action(engine, 0, "end_phase").get("ok", false), "start->draw")
	assert_true(_action(engine, 0, "end_phase").get("ok", false), "draw->development")
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)


func _start_to_combat(engine) -> void:
	_start_to_development(engine)
	assert_true(_action(engine, 0, "end_phase").get("ok", false), "development->combat")
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)


func _spawn_battlefield(engine, seat: int, config: Dictionary, ready: bool = true, sick: bool = false) -> int:
	var iid: int = engine._create_card_instance(seat, config, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	ZoneMover.add_to_zone(engine, player, "battlefield", iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = sick
	card["damage"] = 0
	return iid


func _spawn_token(engine, seat: int, token_id: String, sick: bool = false) -> int:
	var iid := TokenHelperScript.create_token(engine, seat, token_id)
	assert_true(iid > 0, "token %s should be created" % token_id)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["summoning_sick"] = sick
	card["ready"] = true
	card["committed"] = false
	return iid


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _payload(event: Dictionary) -> Dictionary:
	var raw = event.get("payload", {})
	return raw if raw is Dictionary else {}


func test_compiled_reset_token_profiles_are_neutral_and_flagged() -> void:
	var defs := _token_defs()
	assert_true(defs.has("citizen_token"), "compiled dev tokens include citizen_token")
	assert_true(defs.has("conscript_token"), "compiled dev tokens include conscript_token")
	var citizen: Dictionary = defs.get("citizen_token", {})
	var conscript: Dictionary = defs.get("conscript_token", {})
	assert_eq(str(citizen.get("card_id", "")), "citizen_token")
	assert_eq(str(conscript.get("card_id", "")), "conscript_token")
	assert_eq(int(citizen.get("power", 0)), 1)
	assert_eq(int(citizen.get("toughness", 0)), 1)
	assert_eq(int(conscript.get("power", 0)), 1)
	assert_eq(int(conscript.get("toughness", 0)), 1)
	assert_eq(citizen.get("factions", []), [], "Citizen token is neutral")
	assert_eq(conscript.get("factions", []), [], "Conscript token is neutral")
	assert_eq(citizen.get("capability_flags", []), [])
	assert_eq(conscript.get("capability_flags", []), ["cannot_block", "must_attack"])
	assert_true(bool(citizen.get("is_token", false)))
	assert_true(bool(conscript.get("is_token", false)))


func test_token_creation_events_entry_state_and_no_unit_deployed_trigger() -> void:
	var token_defs := _token_defs()
	var engine := _engine(token_defs)
	_start_to_development(engine)
	var watcher_abilities := [
		{
			"kind": "triggered",
			"name": "Deploy Watcher",
			"trigger": "unit_deployed",
			"effects": [{"op": "gain_life", "amount": 1}],
		}
	]
	_spawn_battlefield(engine, 0, _unit_def("watcher", "industry", 2, 2, watcher_abilities))
	var p1: Dictionary = engine.state.get_player(0)
	var life_before := int(p1.get("life", 0))
	var events: Array = []
	var result := EffectExecutor.apply_effect(
		engine, 0, {"op": "create_token", "token": "citizen_token", "count": 2}, {}, events
	)
	assert_true(result.get("ok", false), "create_token should succeed: %s" % str(result))
	var created: Array = []
	for raw_iid in p1.get("zones", {}).get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_iid)), {})
		if str(card.get("card_id", "")) == "citizen_token":
			created.append(int(raw_iid))
			assert_true(bool(card.get("is_token", false)), "token marked is_token")
			assert_true(bool(card.get("ready", false)), "token enters ready")
			assert_true(bool(card.get("summoning_sick", false)), "token enters summoning sick")
			assert_eq(str(card.get("kind", "")), "unit")
			assert_eq(card.get("factions", []), [])
			assert_eq(card.get("capability_flags", []), [])
	assert_eq(created.size(), 2, "two Citizen tokens created")
	var created_events := _events_of_type(events, "token_created")
	assert_eq(created_events.size(), 1, "one token_created batch event")
	var created_payload := _payload(created_events[0] as Dictionary)
	assert_eq(int(created_payload.get("amount", -1)), 2)
	assert_eq(str(created_payload.get("context", {}).get("token_profile", "")), "citizen_token")
	assert_eq(int(created_payload.get("context", {}).get("count", -1)), 2)
	assert_eq(int(created_payload.get("context", {}).get("controller", -1)), 0)
	var etb_events := _events_of_type(events, "permanent_entered_battlefield")
	assert_eq(etb_events.size(), 2, "permanent_entered_battlefield once per token")
	for raw_etb in etb_events:
		var etb_payload := _payload(raw_etb as Dictionary)
		assert_eq(str(etb_payload.get("context", {}).get("reason", "")), "token")
	assert_true(_events_of_type(events, "unit_deployed").is_empty(), "tokens never emit unit_deployed")
	engine._resolve_pending_triggers(events)
	assert_eq(int(p1.get("life", 0)), life_before, "unit_deployed watcher does not trigger for tokens")
	# Conscript profile applies flags as card intrinsics, not statuses.
	var conscript_events: Array = []
	assert_true(
		(
			EffectExecutor
			. apply_effect(
				engine, 0, {"op": "create_token", "token": "conscript_token", "count": 1}, {}, conscript_events
			)
			. get("ok", false)
		)
	)
	var conscript_id := -1
	for raw_iid2 in p1.get("zones", {}).get("battlefield", []):
		var card2: Dictionary = engine.state.card_instances.get(str(int(raw_iid2)), {})
		if str(card2.get("card_id", "")) == "conscript_token":
			conscript_id = int(raw_iid2)
			break
	assert_true(conscript_id > 0, "Conscript token created")
	var conscript: Dictionary = engine.state.card_instances[str(conscript_id)]
	assert_eq(conscript.get("capability_flags", []), ["cannot_block", "must_attack"])
	assert_true(DerivedState.get_statuses(conscript).is_empty(), "flags are not statuses")
	var caps := DerivedState.capabilities(conscript, 0)
	assert_true(bool(caps.get("cannot_block", false)))
	assert_false(bool(caps.get("can_block", true)))
	assert_true(bool(caps.get("must_attack", false)))
	assert_false(bool(caps.get("can_attack", true)), "fresh Conscript is summoning sick")
	conscript["summoning_sick"] = false
	assert_true(bool(DerivedState.capabilities(conscript, 0).get("can_attack", false)))
	assert_true(CombatActions.forced_attacker_ids(engine.state, 0).has(conscript_id), "eligible Conscript is forced")


func test_tokens_are_not_processable_and_vanish_on_every_leave() -> void:
	var token_defs := _token_defs()
	var engine := _engine(token_defs)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var token_id := _spawn_token(engine, 0, "citizen_token", true)
	var token_card: Dictionary = engine.state.card_instances[str(token_id)]
	# Processing rejects token cards even if injected into hand for the legality test.
	p1["zones"]["battlefield"].erase(token_id)
	p1["zones"]["hand"].append(token_id)
	token_card["zone"] = "hand"
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	for raw_action in legal:
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "process_card":
			assert_ne(
				int(((raw_action as Dictionary).get("payload", {}) as Dictionary).get("instance_id", -1)),
				token_id,
				"tokens must not be offered as process targets"
			)
	var rejected := _action(engine, 0, "process_card", {"instance_id": token_id, "resource_faction": "industry"})
	assert_false(rejected.get("ok", true))
	assert_eq(str(rejected.get("error", "")), "CARD_NOT_PROCESSABLE")
	# Restore token on battlefield for leave-play checks.
	p1["zones"]["hand"].erase(token_id)
	p1["zones"]["battlefield"].append(token_id)
	token_card["zone"] = "battlefield"
	# Destroy: ceases to exist, emits unit_destroyed with token marker, no graveyard entry.
	var destroy_events: Array = []
	assert_true(
		(
			EffectExecutor
			. apply_effect(
				engine,
				0,
				{"op": "destroy_permanent", "target": {"scope": "any_unit"}},
				{},
				destroy_events,
				{"instance_id": token_id}
			)
			. get("ok", false)
		)
	)
	assert_false(engine.state.card_instances.has(str(token_id)), "destroyed token ceases to exist")
	assert_false(p1["zones"]["graveyard"].has(token_id), "token never enters graveyard")
	assert_true(_events_of_type(destroy_events, "card_entered_graveyard").is_empty())
	var destroyed := _events_of_type(destroy_events, "unit_destroyed")
	assert_eq(destroyed.size(), 1)
	assert_true(bool(_payload(destroyed[0] as Dictionary).get("context", {}).get("token", false)))
	# Sacrifice: emits unit_sacrificed, vanishes, no graveyard event.
	var sacrifice_token := _spawn_token(engine, 0, "citizen_token", true)
	var sacrifice_events: Array = []
	assert_true(
		(
			EffectExecutor
			. apply_effect(
				engine,
				0,
				{"op": "sacrifice", "target": {"scope": "friendly_unit"}},
				{},
				sacrifice_events,
				{"instance_id": sacrifice_token}
			)
			. get("ok", false)
		)
	)
	assert_false(engine.state.card_instances.has(str(sacrifice_token)))
	assert_false(p1["zones"]["graveyard"].has(sacrifice_token))
	assert_eq(_events_of_type(sacrifice_events, "unit_sacrificed").size(), 1)
	assert_true(
		bool(
			_payload(_events_of_type(sacrifice_events, "unit_sacrificed")[0] as Dictionary).get("context", {}).get(
				"token", false
			)
		)
	)
	assert_true(_events_of_type(sacrifice_events, "card_entered_graveyard").is_empty())
	# Return to hand: token vanishes, never enters hand.
	var bounce_token := _spawn_token(engine, 0, "citizen_token", true)
	var bounce_events: Array = []
	assert_true(
		(
			EffectExecutor
			. apply_effect(
				engine,
				0,
				{"op": "return_to_hand", "target": {"scope": "any_unit"}},
				{},
				bounce_events,
				{"instance_id": bounce_token}
			)
			. get("ok", false)
		)
	)
	assert_false(engine.state.card_instances.has(str(bounce_token)))
	assert_false(p1["zones"]["hand"].has(bounce_token))
	assert_true(_events_of_type(bounce_events, "card_entered_graveyard").is_empty())
	assert_true(_events_of_type(bounce_events, "permanent_returned_to_hand").is_empty())
	# Exile: launch token vanishes without card_exiled or graveyard entry.
	var exile_token := _spawn_token(engine, 0, "citizen_token", true)
	var exile_events: Array = []
	assert_true(
		(
			EffectExecutor
			. apply_effect(
				engine,
				0,
				{"op": "exile", "target": {"scope": "any_permanent"}},
				{},
				exile_events,
				{"instance_id": exile_token}
			)
			. get("ok", false)
		)
	)
	assert_false(engine.state.card_instances.has(str(exile_token)))
	assert_false(p1["zones"]["exile"].has(exile_token))
	assert_false(p1["zones"]["graveyard"].has(exile_token))
	assert_true(_events_of_type(exile_events, "card_exiled").is_empty())
	assert_true(_events_of_type(exile_events, "card_entered_graveyard").is_empty())


func test_add_remove_and_move_counters_derive_stats_and_cleanup_on_zone_change() -> void:
	var engine := _engine(_token_defs())
	_start_to_development(engine)
	var unit_id := _spawn_battlefield(engine, 0, _unit_def("counter_unit", "industry", 2, 2), true, false)
	var token_id := _spawn_token(engine, 0, "citizen_token", true)
	var unit: Dictionary = engine.state.card_instances[str(unit_id)]
	var token: Dictionary = engine.state.card_instances[str(token_id)]
	var events: Array = []
	var added := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "+1/+1", "amount": 2, "target": {"scope": "friendly_unit"}},
		{},
		events,
		{"instance_id": unit_id}
	)
	assert_true(added.get("ok", false), "add_counter succeeds: %s" % str(added))
	assert_eq(DerivedState.get_card_counter(unit, "+1/+1"), 2)
	assert_eq(int(unit.get("power", 0)), 4, "derived power = base + counters")
	assert_eq(int(unit.get("toughness", 0)), 4, "derived toughness = base + counters")
	assert_eq(int(unit.get("base_power", 0)), 2, "base power is never mutated")
	assert_eq(int(unit.get("base_toughness", 0)), 2, "base toughness is never mutated")
	assert_eq(_events_of_type(events, "counter_added").size(), 1)
	var added_payload := _payload(_events_of_type(events, "counter_added")[0] as Dictionary)
	assert_eq(str(added_payload.get("context", {}).get("counter_id", "")), "+1/+1")
	assert_eq(int(added_payload.get("amount", 0)), 2)
	# Move two from the unit to a token: counter_moved only, no add/remove.
	events.clear()
	var moved := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "move_counter", "counter": "+1/+1", "amount": 2},
		{},
		events,
		{"source_instance_id": unit_id, "destination_instance_id": token_id}
	)
	assert_true(moved.get("ok", false), "move_counter succeeds: %s" % str(moved))
	assert_eq(DerivedState.get_card_counter(unit, "+1/+1"), 0)
	assert_eq(DerivedState.get_card_counter(token, "+1/+1"), 2)
	assert_eq(int(unit.get("power", 0)), 2)
	assert_eq(int(token.get("power", 0)), 3, "token base 1 + two +1/+1 counters")
	assert_eq(int(token.get("toughness", 0)), 3)
	assert_eq(_events_of_type(events, "counter_moved").size(), 1)
	assert_true(_events_of_type(events, "counter_added").is_empty(), "move never emits counter_added")
	assert_true(_events_of_type(events, "counter_removed").is_empty(), "move never emits counter_removed")
	var moved_event := _events_of_type(events, "counter_moved")[0] as Dictionary
	var moved_payload := _payload(moved_event)
	assert_eq(int(moved_payload.get("amount", 0)), 2)
	assert_eq(int(moved_payload.get("subject", -1)), token_id)
	var moved_context: Dictionary = moved_payload.get("context", {})
	assert_eq(str(moved_context.get("counter_id", "")), "+1/+1")
	assert_eq(int(moved_context.get("from_instance_id", -1)), unit_id)
	assert_eq(int(moved_context.get("to_instance_id", -1)), token_id)
	# Move up to N: request larger than source moves all available, no net creation.
	events.clear()
	var capped_move := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "move_counter", "counter": "+1/+1", "amount": 5},
		{},
		events,
		{"source_instance_id": token_id, "destination_instance_id": unit_id}
	)
	assert_true(capped_move.get("ok", false), "capped move succeeds: %s" % str(capped_move))
	assert_eq(int(capped_move.get("moved", -1)), 2, "moves only existing counters")
	assert_eq(DerivedState.get_card_counter(token, "+1/+1"), 0)
	assert_eq(DerivedState.get_card_counter(unit, "+1/+1"), 2)
	assert_eq(_events_of_type(events, "counter_moved").size(), 1)
	assert_eq(int((_events_of_type(events, "counter_moved")[0] as Dictionary).get("payload", {}).get("amount", -1)), 2)
	# Move from zero-counter source: no-op, no event, destination unchanged.
	events.clear()
	var zero_move := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "move_counter", "counter": "+1/+1", "amount": 1},
		{},
		events,
		{"source_instance_id": token_id, "destination_instance_id": unit_id}
	)
	assert_true(zero_move.get("ok", false), "zero move succeeds: %s" % str(zero_move))
	assert_true(_events_of_type(events, "counter_moved").is_empty(), "zero move emits no event")
	assert_eq(DerivedState.get_card_counter(unit, "+1/+1"), 2)
	# Clear the zero-counter token so the destination selector resolves unambiguously.
	ZoneMover.move_card(engine, token_id, "graveyard", {"events": [], "actor_seat": 0, "reason": "cleanup"})
	# Selector-based move_counter resolves friendly source/destination (v2 runtime shape).
	var other_id := _spawn_battlefield(engine, 0, _unit_def("selector_target", "industry", 1, 1), true, false)
	var selector_effect := {
		"op": "move_counter",
		"counter": "+1/+1",
		"amount": 1,
		"source": {"scope": "friendly_unit", "restrictions": [{"id": "has_counter", "counter": "+1/+1"}]},
		"destination": {"scope": "friendly_unit", "restrictions": [{"id": "other"}]},
	}
	events.clear()
	var selector_move := EffectExecutor.apply_effect(
		engine, 0, selector_effect, unit, events, {}, {"source_instance_id": unit_id}
	)
	assert_true(selector_move.get("ok", false), "selector move_counter succeeds: %s" % str(selector_move))
	assert_eq(DerivedState.get_card_counter(unit, "+1/+1"), 1)
	var other_card: Dictionary = engine.state.card_instances[str(other_id)]
	assert_eq(DerivedState.get_card_counter(other_card, "+1/+1"), 1)
	# Invalid move targets are rejected without mutation or events.
	events.clear()
	var hash_before := engine.state.state_hash()
	var invalid_move := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "move_counter", "counter": "+1/+1", "amount": 1},
		{},
		events,
		{"source_instance_id": unit_id, "destination_instance_id": unit_id}
	)
	assert_false(invalid_move.get("ok", true), "same source/destination rejected")
	var enemy_id := _spawn_battlefield(engine, 1, _unit_def("enemy_unit", "military", 2, 2), true, false)
	var enemy_move := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "move_counter", "counter": "+1/+1", "amount": 1},
		{},
		events,
		{"source_instance_id": unit_id, "destination_instance_id": enemy_id}
	)
	assert_false(enemy_move.get("ok", true), "cannot move counters to an opposing unit")
	assert_true(_events_of_type(events, "counter_moved").is_empty())
	# Remove card counter: emits counter_removed and restores base stats.
	events.clear()
	var removed := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "remove_counter", "counter": "+1/+1", "amount": 1, "target": {"scope": "friendly_unit"}},
		{},
		events,
		{"instance_id": unit_id}
	)
	assert_true(removed.get("ok", false), "remove_counter succeeds: %s" % str(removed))
	assert_eq(DerivedState.get_card_counter(unit, "+1/+1"), 0)
	assert_eq(int(unit.get("power", 0)), 2)
	assert_eq(_events_of_type(events, "counter_removed").size(), 1)
	# Zone change clears counters and emits counter_removed; token vanishes with its counters.
	var clear_token := _spawn_token(engine, 0, "citizen_token", true)
	var clear_token_card: Dictionary = engine.state.card_instances[str(clear_token)]
	EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "+1/+1", "amount": 2, "target": {"scope": "friendly_unit"}},
		{},
		[],
		{"instance_id": clear_token}
	)
	assert_eq(DerivedState.get_card_counter(clear_token_card, "+1/+1"), 2)
	var token_leave_events: Array = []
	ZoneMover.move_card(
		engine,
		clear_token,
		"graveyard",
		{"events": token_leave_events, "actor_seat": 0, "reason": "destroy", "source": "test"}
	)
	assert_false(engine.state.card_instances.has(str(clear_token)), "token with counters vanishes")
	assert_eq(_events_of_type(token_leave_events, "counter_removed").size(), 1)
	# State hash only changes when an op actually mutates state.
	assert_true(engine.state.state_hash() != hash_before, "state mutated by counter ops")


func test_add_and_remove_player_counters_through_generic_ops() -> void:
	var engine := _engine(_token_defs())
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var events: Array = []
	var add_cmd := EffectExecutor.apply_effect(
		engine, 0, {"op": "add_counter", "counter": "command", "amount": 7, "target": {"scope": "self"}}, {}, events, {}
	)
	assert_true(add_cmd.get("ok", false), "add player counter succeeds: %s" % str(add_cmd))
	assert_eq(DerivedState.get_player_counter(p1, "command"), 5, "Command cap 5")
	assert_eq(int(add_cmd.get("overflow", -1)), 2)
	assert_eq(_events_of_type(events, "counter_added").size(), 1)
	events.clear()
	var remove_cmd := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "remove_counter", "counter": "command", "amount": 2, "target": {"scope": "self"}},
		{},
		events,
		{}
	)
	assert_true(remove_cmd.get("ok", false))
	assert_eq(DerivedState.get_player_counter(p1, "command"), 3)
	assert_eq(_events_of_type(events, "counter_removed").size(), 1)
	events.clear()
	var add_leverage := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "leverage", "amount": 4, "target": {"scope": "self"}},
		{},
		events,
		{}
	)
	assert_true(add_leverage.get("ok", false))
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 4)
	events.clear()
	var add_debt := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "debt", "amount": 2, "target": {"scope": "any_opponent"}},
		{},
		events,
		{"seat": 1}
	)
	assert_true(add_debt.get("ok", false))
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 2)
	events.clear()
	var remove_ward := EffectExecutor.apply_effect(
		engine, 0, {"op": "add_counter", "counter": "ward", "amount": 2, "target": {"scope": "self"}}, {}, events, {}
	)
	assert_true(remove_ward.get("ok", false))
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 2)
	var rejected_counter := EffectExecutor.apply_effect(
		engine, 0, {"op": "add_counter", "counter": "mandate", "amount": 1, "target": {"scope": "self"}}, {}, [], {}
	)
	assert_false(rejected_counter.get("ok", true), "reserved/unknown counter rejected")
	assert_eq(str(rejected_counter.get("error", "")), "INVALID_COUNTER")
	# Card counter op rejects a player target and vice versa.
	var wrong_kind := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "+1/+1", "amount": 1, "target": {"scope": "any_player"}},
		{},
		[],
		{"seat": 0}
	)
	assert_false(wrong_kind.get("ok", true), "card counter requires a battlefield unit target")


func test_must_attack_forced_attacker_matrix() -> void:
	# 1. Eligible Conscript is forced; missing it rejects the declaration and end phase.
	var engine := _engine(_token_defs())
	_start_to_combat(engine)
	var normal := _spawn_battlefield(engine, 0, _unit_def("normal_attacker", "industry", 2, 2), true, false)
	var conscript := _spawn_token(engine, 0, "conscript_token", false)
	assert_eq(CombatActions.forced_attacker_ids(engine.state, 0), [conscript])
	var end_rejected := _action(engine, 0, "end_phase")
	assert_false(end_rejected.get("ok", true), "cannot skip combat while an eligible forced attacker exists")
	assert_eq(str(end_rejected.get("error", "")), "MUST_ATTACK_REQUIRED")
	var missing_rejected := _action(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": normal, "target_seat": 1}]}
	)
	assert_false(missing_rejected.get("ok", true))
	assert_eq(str(missing_rejected.get("error", "")), "MUST_ATTACK_REQUIRED")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var end_listed := false
	for raw_action in legal:
		if str((raw_action as Dictionary).get("type", "")) == "end_phase":
			end_listed = true
		if str((raw_action as Dictionary).get("type", "")) == "declare_attackers":
			var entries: Array = ((raw_action as Dictionary).get("payload", {}) as Dictionary).get("attackers", [])
			var has_forced := false
			for raw_entry in entries:
				if int((raw_entry as Dictionary).get("instance_id", -1)) == conscript:
					has_forced = true
			assert_true(has_forced, "every legal declaration includes the forced attacker")
	assert_false(end_listed, "end_phase is not legal while forced attackers exist")
	var accepted := _action(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": conscript, "target_seat": 1}]}
	)
	assert_true(accepted.get("ok", false), "declaration with forced attacker succeeds: %s" % str(accepted))
	# 2. Summoning-sick Conscript is not forced; end phase and attacks without it are legal.
	engine = _engine(_token_defs())
	_start_to_combat(engine)
	normal = _spawn_battlefield(engine, 0, _unit_def("normal_attacker", "industry", 2, 2), true, false)
	conscript = _spawn_token(engine, 0, "conscript_token", true)
	assert_true(CombatActions.forced_attacker_ids(engine.state, 0).is_empty(), "sick Conscript is not forced")
	assert_true(
		_action(engine, 0, "declare_attackers", {"attackers": [{"instance_id": normal, "target_seat": 1}]}).get(
			"ok", false
		)
	)
	engine = _engine(_token_defs())
	_start_to_combat(engine)
	_spawn_token(engine, 0, "conscript_token", true)
	assert_true(_action(engine, 0, "end_phase").get("ok", false), "combat may end with only sick Conscript")
	# 3. Pinned Conscript is not forced; optional attacks without it are legal.
	engine = _engine(_token_defs())
	_start_to_combat(engine)
	normal = _spawn_battlefield(engine, 0, _unit_def("normal_attacker", "industry", 2, 2), true, false)
	conscript = _spawn_token(engine, 0, "conscript_token", false)
	DerivedState._pin_card(engine, engine.state.card_instances[str(conscript)], [], {"source_instance_id": -1})
	assert_true(CombatActions.forced_attacker_ids(engine.state, 0).is_empty(), "pinned Conscript is not forced")
	assert_true(
		_action(engine, 0, "declare_attackers", {"attackers": [{"instance_id": normal, "target_seat": 1}]}).get(
			"ok", false
		)
	)
	engine = _engine(_token_defs())
	_start_to_combat(engine)
	conscript = _spawn_token(engine, 0, "conscript_token", false)
	DerivedState._pin_card(engine, engine.state.card_instances[str(conscript)], [], {"source_instance_id": -1})
	assert_true(_action(engine, 0, "end_phase").get("ok", false), "combat may end with pinned Conscript")
	# 4. Committed Conscript is not forced.
	engine = _engine(_token_defs())
	_start_to_combat(engine)
	conscript = _spawn_token(engine, 0, "conscript_token", false)
	var conscript_card: Dictionary = engine.state.card_instances[str(conscript)]
	conscript_card["ready"] = false
	conscript_card["committed"] = true
	assert_true(CombatActions.forced_attacker_ids(engine.state, 0).is_empty(), "committed Conscript is not forced")
	assert_true(_action(engine, 0, "end_phase").get("ok", false), "combat may end with committed Conscript")
	# 5. No legal opponent/defending player means no forced attack.
	engine = _engine(_token_defs())
	_start_to_combat(engine)
	_spawn_token(engine, 0, "conscript_token", false)
	engine.state.players[1]["status"] = GameStateScript.PlayerStatus.ELIMINATED
	assert_true(CombatActions.legal_attack_targets(engine.state, 0).is_empty())
	assert_true(
		CombatActions.forced_attacker_ids(engine.state, 0).is_empty(), "no legal defender means no forced attack"
	)
	assert_true(_action(engine, 0, "end_phase").get("ok", false), "combat ends when no legal attack target exists")
	# 6. Multiple forced attackers must all be declared.
	engine = _engine(_token_defs())
	_start_to_combat(engine)
	var conscript_a := _spawn_token(engine, 0, "conscript_token", false)
	var conscript_b := _spawn_token(engine, 0, "conscript_token", false)
	var sorted_forced := [conscript_a, conscript_b]
	sorted_forced.sort()
	assert_eq(CombatActions.forced_attacker_ids(engine.state, 0), sorted_forced)
	var only_one := _action(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": conscript_a, "target_seat": 1}]}
	)
	assert_false(only_one.get("ok", true))
	assert_eq(str(only_one.get("error", "")), "MUST_ATTACK_REQUIRED")
	legal = LegalActionsScript.list_legal_actions(engine)
	var declare_count := 0
	for raw_action2 in legal:
		if str((raw_action2 as Dictionary).get("type", "")) != "declare_attackers":
			continue
		declare_count += 1
		var entries2: Array = ((raw_action2 as Dictionary).get("payload", {}) as Dictionary).get("attackers", [])
		var ids: Array = []
		for raw_entry2 in entries2:
			ids.append(int((raw_entry2 as Dictionary).get("instance_id", -1)))
		assert_true(ids.has(conscript_a) and ids.has(conscript_b), "both forced attackers in every option")
	assert_greater(declare_count, 0, "legal actions include forced declaration")
	var both_ok := _action(
		engine,
		0,
		"declare_attackers",
		{
			"attackers":
			[
				{"instance_id": conscript_a, "target_seat": 1},
				{"instance_id": conscript_b, "target_seat": 1},
			]
		}
	)
	assert_true(both_ok.get("ok", false), "declaring both forced attackers succeeds: %s" % str(both_ok))


func test_forced_attackers_survive_legal_action_caps_and_ai_combo() -> void:
	# Large optional board exceeds MAX_COMBAT_COMBOS; fallback presets still include forced attackers.
	var engine := _engine(_token_defs())
	_start_to_combat(engine)
	for i in range(10):
		_spawn_battlefield(engine, 0, _unit_def("optional_%d" % i, "industry", 2, 2), true, false)
	var conscript := _spawn_token(engine, 0, "conscript_token", false)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var declarations: Array = []
	for raw_action in legal:
		var action: Dictionary = raw_action
		if str(action.get("type", "")) == "end_phase":
			assert_true(false, "end_phase must not be offered while forced attackers exist")
		if str(action.get("type", "")) == "declare_attackers":
			declarations.append(action)
	assert_greater(declarations.size(), 0, "forced attacker is still offered despite combo cap")
	for raw_decl in declarations:
		var entries: Array = ((raw_decl as Dictionary).get("payload", {}) as Dictionary).get("attackers", [])
		var found := false
		for raw_entry in entries:
			if int((raw_entry as Dictionary).get("instance_id", -1)) == conscript:
				found = true
		assert_true(found, "fallback declaration includes forced attacker")
	# AI: Conscript facing a lethal blocker still must choose an attack containing it.
	engine = _engine(_token_defs())
	_start_to_combat(engine)
	conscript = _spawn_token(engine, 0, "conscript_token", false)
	_spawn_battlefield(engine, 1, _unit_def("big_blocker", "military", 5, 5), true, false)
	legal = LegalActionsScript.list_legal_actions(engine)
	var view: Dictionary = engine.get_player_view(0)
	var chosen: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
	assert_eq(str(chosen.get("type", "")), "declare_attackers", "AI chooses forced attack")
	var chosen_attackers: Array = (chosen.get("payload", {}) as Dictionary).get("attackers", [])
	var has_conscript := false
	for raw_chosen in chosen_attackers:
		if int((raw_chosen as Dictionary).get("instance_id", -1)) == conscript:
			has_conscript = true
	assert_true(has_conscript, "AI declaration includes the forced Conscript")


func test_cannot_block_and_must_attack_flags_are_not_removable_statuses() -> void:
	var token_defs := _token_defs()
	var engine := _engine(token_defs)
	_start_to_development(engine)
	var attacker := _spawn_battlefield(engine, 0, _unit_def("attacker", "industry", 2, 2), true, false)
	var blocker := _spawn_battlefield(engine, 1, _unit_def("normal_blocker", "military", 1, 1), true, false)
	var conscript := _spawn_token(engine, 1, "conscript_token", true)
	assert_true(_action(engine, 0, "end_phase").get("ok", false), "development->combat")
	assert_true(
		_action(engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}).get(
			"ok", false
		)
	)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var conscript_offered := false
	var blocker_offered := false
	for raw_action in legal:
		if str((raw_action as Dictionary).get("type", "")) != "assign_blockers":
			continue
		for raw_assignment in ((raw_action as Dictionary).get("payload", {}) as Dictionary).get("assignments", []):
			var blocker_id := int((raw_assignment as Dictionary).get("blocker_instance_id", -1))
			if blocker_id == conscript:
				conscript_offered = true
			if blocker_id == blocker:
				blocker_offered = true
	assert_false(conscript_offered, "cannot_block Conscript excluded from legal blockers")
	assert_true(blocker_offered, "normal unit remains a legal blocker")
	var rejected := _action(
		engine,
		1,
		"assign_blockers",
		{"assignments": [{"blocker_instance_id": conscript, "attacker_instance_id": attacker}]}
	)
	assert_false(rejected.get("ok", true))
	assert_eq(str(rejected.get("error", "")), "INVALID_BLOCKER")
	var conscript_card: Dictionary = engine.state.card_instances[str(conscript)]
	DerivedState._pin_card(engine, conscript_card, [], {"source_instance_id": -1})
	DerivedState._clear_pin(engine, conscript_card, [], {"reason": "test"})
	assert_eq(conscript_card.get("capability_flags", []), ["cannot_block", "must_attack"])
	assert_true(DerivedState.get_statuses(conscript_card).is_empty(), "clearing statuses never removes flags")
	assert_false(bool(DerivedState.capabilities(conscript_card, 1).get("can_block", true)))
