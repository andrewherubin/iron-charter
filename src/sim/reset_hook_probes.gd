class_name ResetHookProbes
extends RefCounted
## Deterministic scenario probes for RESET-17B reset hooks: token profiles,
## capability flags, +1/+1 card counters, player counter ops, move_counter.

const GameEngineScript = preload("res://src/core/engine.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")

const TOKEN_PROFILE_IDS: Array[String] = ["citizen_token", "conscript_token"]
const CAPABILITY_FLAG_IDS: Array[String] = [
	"cannot_block",
	"must_attack",
	"cannot_be_blocked",
	"must_be_blocked",
]


static func _fallback_tokens() -> Array:
	return [
		{
			"id": "citizen_token",
			"name": "Citizen",
			"factions": [],
			"power": 1,
			"toughness": 1,
			"abilities": [],
			"capability_flags": [],
		},
		{
			"id": "conscript_token",
			"name": "Conscript",
			"factions": [],
			"power": 1,
			"toughness": 1,
			"abilities": [],
			"capability_flags": ["cannot_block", "must_attack"],
		},
	]


static func _load_token_defs() -> Dictionary:
	var tokens_raw: Array = []
	var file := FileAccess.open("res://data/generations/gen-01/compiled/dev/tokens.json", FileAccess.READ)
	if file != null:
		var text := file.get_as_text()
		file.close()
		var parsed = JSON.parse_string(text)
		if parsed is Array:
			tokens_raw = parsed
	if tokens_raw.is_empty():
		tokens_raw = _fallback_tokens()
	return ContentRuntimeScript.token_defs_to_runtime(tokens_raw)


static func _unit_runtime(card_id: String, faction: String = "industry") -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"abilities": [],
	}


static func _engine(token_defs: Dictionary):
	var deck: Array = []
	for _i in range(8):
		deck.append(_unit_runtime("probe_filler_%s" % str(deck.size()), "industry"))
	var opp_deck: Array = []
	for _i in range(8):
		opp_deck.append(_unit_runtime("probe_opp_%s" % str(opp_deck.size()), "military"))
	var config := {
		"match_id": "reset_hook_probes",
		"seed": 4242,
		"first_player_seat": 0,
		"token_defs": token_defs,
		"players":
		[
			{"name": "Probe", "primary_faction": "industry", "deck_config": deck},
			{"name": "Opponent", "primary_faction": "military", "deck_config": opp_deck},
		],
	}
	var engine = GameEngineScript.create_match(config)
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	return engine


static func _spawn_unit(engine, seat: int, card_id: String, flags: Array = []) -> int:
	var faction := "industry" if seat == 0 else "military"
	var runtime := _unit_runtime(card_id, faction)
	if not flags.is_empty():
		runtime["capability_flags"] = flags.duplicate()
	var iid: int = engine._create_card_instance(seat, runtime, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	ZoneMover.add_to_zone(engine, player, "battlefield", iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


static func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


static func _payload(event: Dictionary) -> Dictionary:
	var raw = event.get("payload", {})
	return raw if raw is Dictionary else {}


static func _fail(errors: Array, probe: String, message: String) -> void:
	errors.append({"probe": probe, "error": message})


static func run() -> Dictionary:
	var results: Dictionary = {}
	var errors: Array = []
	var token_defs := _load_token_defs()
	results["token_profiles"] = _probe_tokens(token_defs, errors)
	results["capability_flags"] = _probe_flags(token_defs, errors)
	results["counter_ops"] = _probe_counters(token_defs, errors)
	return {"ok": errors.is_empty(), "results": results, "errors": errors}


static func _probe_tokens(token_defs: Dictionary, errors: Array) -> Dictionary:
	var local_errors: Array = []
	var engine = _engine(token_defs)
	var events: Array = []
	var result := EffectExecutor.apply_effect(
		engine, 0, {"op": "create_token", "token": "citizen_token", "count": 2}, {}, events
	)
	var ok := bool(result.get("ok", false))
	var created_ids: Array = []
	if not ok:
		_fail(local_errors, "token_profiles", "citizen create_token failed: %s" % str(result.get("error", "")))
	var p1: Dictionary = engine.state.get_player(0)
	for raw_iid in p1.get("zones", {}).get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_iid)), {})
		if bool(card.get("is_token", false)):
			created_ids.append(int(raw_iid))
	if created_ids.size() != 2:
		_fail(local_errors, "token_profiles", "expected 2 citizen tokens, got %d" % created_ids.size())
	for raw_iid2 in created_ids:
		var token: Dictionary = engine.state.card_instances.get(str(int(raw_iid2)), {})
		if not bool(token.get("ready", false)) or not bool(token.get("summoning_sick", true)):
			_fail(local_errors, "token_profiles", "citizen token must enter ready with summoning sickness")
		if not bool(token.get("is_token", false)):
			_fail(local_errors, "token_profiles", "citizen token missing is_token")
	var token_created := _events_of_type(events, "token_created")
	var etb := _events_of_type(events, "permanent_entered_battlefield")
	if token_created.size() != 1 or int(_payload(token_created[0] as Dictionary).get("amount", 0)) != 2:
		_fail(local_errors, "token_profiles", "expected one token_created batch of 2")
	if etb.size() != 2:
		_fail(local_errors, "token_profiles", "expected two permanent_entered_battlefield events")
	for raw_etb in etb:
		var context: Dictionary = _payload(raw_etb as Dictionary).get("context", {})
		if str(context.get("reason", "")) != "token":
			_fail(local_errors, "token_profiles", "token ETB reason must be token")
	if not _events_of_type(events, "unit_deployed").is_empty():
		_fail(local_errors, "token_profiles", "tokens must never emit unit_deployed")
	# Token leave-play vanish: destroyed token ceases to exist with no graveyard event.
	var leave_events: Array = []
	if not created_ids.is_empty():
		var victim_id := int(created_ids[0])
		EffectExecutor.apply_effect(
			engine,
			0,
			{"op": "destroy_permanent", "target": {"scope": "any_unit"}},
			{},
			leave_events,
			{"instance_id": victim_id}
		)
		if engine.state.card_instances.has(str(victim_id)):
			_fail(local_errors, "token_profiles", "destroyed token must cease to exist")
		if not _events_of_type(leave_events, "card_entered_graveyard").is_empty():
			_fail(local_errors, "token_profiles", "tokens never emit card_entered_graveyard")
	errors.append_array(local_errors)
	return {
		"ok": local_errors.is_empty(),
		"profiles": TOKEN_PROFILE_IDS.duplicate(),
		"created": created_ids,
		"events": {"token_created": token_created.size(), "permanent_entered_battlefield": etb.size()},
	}


static func _probe_flags(token_defs: Dictionary, errors: Array) -> Dictionary:
	var local_errors: Array = []
	var engine = _engine(token_defs)
	var events: Array = []
	var result := EffectExecutor.apply_effect(
		engine, 0, {"op": "create_token", "token": "conscript_token", "count": 1}, {}, events
	)
	if not bool(result.get("ok", false)):
		_fail(local_errors, "capability_flags", "conscript create_token failed: %s" % str(result.get("error", "")))
		errors.append_array(local_errors)
		return {"ok": false, "flags": CAPABILITY_FLAG_IDS.duplicate()}
	var conscript_id := -1
	for raw_iid in engine.state.get_player(0).get("zones", {}).get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_iid)), {})
		if str(card.get("card_id", "")) == "conscript_token":
			conscript_id = int(raw_iid)
			break
	if conscript_id < 0:
		_fail(local_errors, "capability_flags", "conscript token was not created")
		errors.append_array(local_errors)
		return {"ok": false, "flags": CAPABILITY_FLAG_IDS.duplicate()}
	var conscript: Dictionary = engine.state.card_instances[str(conscript_id)]
	var caps := DerivedState.capabilities(conscript, 0)
	if not bool(caps.get("cannot_block", false)) or bool(caps.get("can_block", true)):
		_fail(local_errors, "capability_flags", "conscript must have cannot_block")
	if not bool(caps.get("must_attack", false)):
		_fail(local_errors, "capability_flags", "conscript must have must_attack")
	if bool(conscript.get("summoning_sick", false)):
		conscript["summoning_sick"] = false
	var forced := CombatActions.forced_attacker_ids(engine.state, 0)
	if not forced.has(conscript_id):
		_fail(local_errors, "capability_flags", "eligible conscript must be a forced attacker")
	# Non-token card intrinsic flags: cannot_be_blocked + must_be_blocked conflict
	# resolves to cannot_be_blocked (evasion precedence).
	var flagged := _spawn_unit(engine, 0, "probe_flagged_unit", ["cannot_be_blocked", "must_be_blocked"])
	var flagged_caps := DerivedState.capabilities(engine.state.card_instances[str(flagged)], 0)
	if not bool(flagged_caps.get("cannot_be_blocked", false)):
		_fail(local_errors, "capability_flags", "unit card intrinsic cannot_be_blocked flag not detected")
	if not bool(flagged_caps.get("must_be_blocked", false)):
		_fail(local_errors, "capability_flags", "unit card intrinsic must_be_blocked flag not detected")
	if bool(flagged_caps.get("must_be_blocked_effective", true)):
		_fail(local_errors, "capability_flags", "cannot_be_blocked must take precedence over must_be_blocked")
	var plateau := _spawn_unit(engine, 0, "probe_must_block_unit", ["must_be_blocked"])
	var plateau_caps := DerivedState.capabilities(engine.state.card_instances[str(plateau)], 0)
	if not bool(plateau_caps.get("must_be_blocked_effective", false)):
		_fail(local_errors, "capability_flags", "unit card intrinsic must_be_blocked not effective")
	errors.append_array(local_errors)
	return {
		"ok": local_errors.is_empty(),
		"flags": CAPABILITY_FLAG_IDS.duplicate(),
		"conscript_id": conscript_id,
		"flagged_unit_id": flagged,
		"must_be_blocked_unit_id": plateau,
		"forced_attackers": forced,
	}


static func _probe_counters(token_defs: Dictionary, errors: Array) -> Dictionary:
	var local_errors: Array = []
	var engine = _engine(token_defs)
	var unit_a := _spawn_unit(engine, 0, "probe_unit_a")
	var unit_b := _spawn_unit(engine, 0, "probe_unit_b")
	var events: Array = []
	var add_result := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "+1/+1", "amount": 2, "target": {"scope": "friendly_unit"}},
		{},
		events,
		{"instance_id": unit_a}
	)
	if not bool(add_result.get("ok", false)):
		_fail(local_errors, "counter_ops", "add_counter card failed: %s" % str(add_result.get("error", "")))
	var card_a: Dictionary = engine.state.card_instances[str(unit_a)]
	if DerivedState.get_card_counter(card_a, "+1/+1") != 2:
		_fail(local_errors, "counter_ops", "expected 2 +1/+1 counters on card")
	if int(card_a.get("power", 0)) != 4 or int(card_a.get("toughness", 0)) != 4:
		_fail(local_errors, "counter_ops", "expected derived 4/4 stats after counters")
	if _events_of_type(events, "counter_added").size() != 1:
		_fail(local_errors, "counter_ops", "expected one counter_added event")
	events.clear()
	var move_result := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "move_counter", "counter": "+1/+1", "amount": 1},
		{},
		events,
		{"source_instance_id": unit_a, "destination_instance_id": unit_b}
	)
	if not bool(move_result.get("ok", false)):
		_fail(local_errors, "counter_ops", "move_counter failed: %s" % str(move_result.get("error", "")))
	var card_b: Dictionary = engine.state.card_instances[str(unit_b)]
	if DerivedState.get_card_counter(card_a, "+1/+1") != 1 or DerivedState.get_card_counter(card_b, "+1/+1") != 1:
		_fail(local_errors, "counter_ops", "move_counter must move one counter")
	if _events_of_type(events, "counter_moved").size() != 1:
		_fail(local_errors, "counter_ops", "move_counter must emit counter_moved")
	if (
		not _events_of_type(events, "counter_added").is_empty()
		or not _events_of_type(events, "counter_removed").is_empty()
	):
		_fail(local_errors, "counter_ops", "move_counter must never emit added/removed")
	if int(card_a.get("power", 0)) != 3 or int(card_b.get("power", 0)) != 3:
		_fail(local_errors, "counter_ops", "move_counter must recompute effective stats")
	events.clear()
	var remove_result := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "remove_counter", "counter": "+1/+1", "amount": 1, "target": {"scope": "friendly_unit"}},
		{},
		events,
		{"instance_id": unit_b}
	)
	if not bool(remove_result.get("ok", false)):
		_fail(local_errors, "counter_ops", "remove_counter card failed: %s" % str(remove_result.get("error", "")))
	if DerivedState.get_card_counter(card_b, "+1/+1") != 0 or int(card_b.get("power", 0)) != 2:
		_fail(local_errors, "counter_ops", "remove_counter must clear counter and restore base stats")
	if _events_of_type(events, "counter_removed").size() != 1:
		_fail(local_errors, "counter_ops", "expected one counter_removed event")
	events.clear()
	var player_add := EffectExecutor.apply_effect(
		engine, 0, {"op": "add_counter", "counter": "command", "amount": 2, "target": {"scope": "self"}}, {}, events, {}
	)
	if not bool(player_add.get("ok", false)):
		_fail(local_errors, "counter_ops", "add_counter player failed: %s" % str(player_add.get("error", "")))
	if DerivedState.get_player_counter(engine.state.get_player(0), "command") != 2:
		_fail(local_errors, "counter_ops", "player command counter was not added")
	events.clear()
	var player_remove := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "remove_counter", "counter": "command", "amount": 1, "target": {"scope": "self"}},
		{},
		events,
		{}
	)
	if not bool(player_remove.get("ok", false)):
		_fail(local_errors, "counter_ops", "remove_counter player failed: %s" % str(player_remove.get("error", "")))
	if DerivedState.get_player_counter(engine.state.get_player(0), "command") != 1:
		_fail(local_errors, "counter_ops", "player command counter was not removed")
	errors.append_array(local_errors)
	return {"ok": local_errors.is_empty(), "ops": ["add_counter", "remove_counter", "move_counter"]}
