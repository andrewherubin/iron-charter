class_name LaunchProbeSupport
extends RefCounted
## Shared deterministic helpers for RESET-18 launch keyword/op probes.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")

const KEYWORDS_PATH := "res://data/generations/gen-01/compiled/dev/keywords.json"
const TOKENS_PATH := "res://data/generations/gen-01/compiled/dev/tokens.json"


static func _read_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


static func _load_keywords() -> Dictionary:
	var parsed = _read_json(KEYWORDS_PATH)
	var out: Dictionary = {}
	if parsed is Array:
		for raw in parsed:
			if raw is Dictionary:
				out[str((raw as Dictionary).get("id", ""))] = raw
	return out


static func _load_token_defs() -> Dictionary:
	var parsed = _read_json(TOKENS_PATH)
	if parsed is Array and not (parsed as Array).is_empty():
		return ContentRuntimeScript.token_defs_to_runtime(parsed)
	return {
		"citizen_token":
		{
			"card_id": "citizen_token",
			"name": "Citizen",
			"kind": "unit",
			"factions": [],
			"power": 1,
			"toughness": 1,
			"abilities": [],
			"is_token": true,
		},
		"conscript_token":
		{
			"card_id": "conscript_token",
			"name": "Conscript",
			"kind": "unit",
			"factions": [],
			"power": 1,
			"toughness": 1,
			"abilities": [],
			"is_token": true,
			"capability_flags": ["cannot_block", "must_attack"],
		},
	}


static func _keyword_card_runtime(
	keywords: Dictionary,
	keyword_id: String,
	n: int,
	card_id: String,
	faction: String = "industry",
	power: int = 1,
	toughness: int = 2,
	extra_keywords: Array = []
) -> Dictionary:
	var refs: Array = []
	if keyword_id != "":
		refs.append({"id": keyword_id, "params": {"n": n}})
	for raw_extra in extra_keywords:
		if raw_extra is Dictionary:
			refs.append((raw_extra as Dictionary).duplicate(true))
	var def := {
		"schema_version": 2,
		"id": card_id,
		"name": card_id,
		"type": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": power, "toughness": toughness},
		"keywords": refs,
		"abilities": [],
	}
	return ContentRuntimeScript.card_def_to_runtime(def, keywords)


static func _plain_unit_runtime(card_id: String, faction: String, power: int, toughness: int) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
	}


static func _new_engine(token_defs: Dictionary, extra: Dictionary = {}):
	var deck0: Array = []
	var deck1: Array = []
	for i in range(12):
		deck0.append(_plain_unit_runtime("probe_deck_ind_%d" % i, "industry", 1, 1))
		deck1.append(_plain_unit_runtime("probe_deck_mil_%d" % i, "military", 1, 1))
	var config := {
		"match_id": "launch_mechanic_probe",
		"seed": 4242,
		"first_player_seat": 0,
		"rules_mode": "reset",
		"starting_life": 24,
		"second_player_bonus_capacity_turns": 0,
		"second_player_first_turn_extra_draw": 0,
		"token_defs": token_defs,
		"players":
		[
			{"name": "Probe", "primary_faction": "industry", "deck_config": deck0},
			{"name": "Opponent", "primary_faction": "military", "deck_config": deck1},
		],
	}
	for key in extra.keys():
		config[key] = extra[key]
	var engine = GameEngineScript.create_match(config)
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	return engine


static func _submit(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": action_type,
				"payload": payload,
			}
		)
	)


static func _end_phase(engine, actor: int) -> Dictionary:
	return _submit(engine, actor, "end_phase", {})


static func _to_development(engine) -> bool:
	var r1 := _end_phase(engine, int(engine.state.active_seat))
	var r2 := _end_phase(engine, int(engine.state.active_seat))
	return bool(r1.get("ok", false)) and bool(r2.get("ok", false))


static func _to_combat(engine) -> bool:
	var r1 := _end_phase(engine, int(engine.state.active_seat))
	var r2 := _end_phase(engine, int(engine.state.active_seat))
	var r3 := _end_phase(engine, int(engine.state.active_seat))
	return bool(r1.get("ok", false)) and bool(r2.get("ok", false)) and bool(r3.get("ok", false))


static func _add_hand(engine, seat: int, runtime: Dictionary) -> int:
	var iid: int = engine._create_card_instance(seat, runtime, "hand")
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "hand"
	card["face_up"] = true
	card["ready"] = false
	engine.state.get_player(seat)["zones"]["hand"].append(iid)
	return iid


static func _deploy_from_hand(engine, seat: int, runtime: Dictionary) -> Dictionary:
	var iid := _add_hand(engine, seat, runtime)
	var result := _submit(engine, seat, "deploy_unit", {"instance_id": iid, "payment": {}})
	return {"ok": bool(result.get("ok", false)), "instance_id": iid, "result": result}


static func _spawn_battlefield(engine, seat: int, runtime: Dictionary, ready: bool = true, sick: bool = false) -> int:
	var iid: int = engine._create_card_instance(seat, runtime, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	ZoneMover.add_to_zone(engine, player, "battlefield", iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = not ready
	card["summoning_sick"] = sick
	card["damage"] = 0
	StatEffects.recompute(engine)
	return iid


static func _spawn_token(engine, seat: int, token_id: String, count: int = 1) -> Array:
	var before: Array = []
	for raw_id in engine.state.get_player(seat)["zones"]["battlefield"]:
		before.append(int(raw_id))
	var events: Array = []
	EffectExecutor.apply_effect(engine, seat, {"op": "create_token", "token": token_id, "count": count}, {}, events)
	var created: Array = []
	for raw_id2 in engine.state.get_player(seat)["zones"]["battlefield"]:
		var iid := int(raw_id2)
		if not before.has(iid):
			created.append(iid)
	return created


static func _add_deck_cards(engine, seat: int, count: int) -> void:
	var runtime := _plain_unit_runtime("probe_deck_filler", "industry" if seat == 0 else "military", 1, 1)
	for _i in range(count):
		var iid: int = engine._create_card_instance(seat, runtime, "deck")
		engine.state.get_player(seat)["zones"]["deck"].append(iid)


static func _apply_effect(engine, actor: int, effect: Dictionary, target: Dictionary = {}) -> Dictionary:
	var events: Array = []
	var result := EffectExecutor.apply_effect(engine, actor, effect, {}, events, target, {})
	if not engine.state.pending_triggers.is_empty():
		engine._resolve_pending_triggers(events)
	return {"result": result, "events": events}


static func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


static func _payload(event: Dictionary) -> Dictionary:
	var raw = event.get("payload", {})
	return raw if raw is Dictionary else {}


static func _decision_for_pay(engine, prefer_pay: bool, target_id: int = -1) -> Dictionary:
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var result: Dictionary = {}
	for raw in legal:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != "answer_decision":
			continue
		var payload: Dictionary = action.get("payload", {}) if action.get("payload", {}) is Dictionary else {}
		var response: Dictionary = payload.get("response", {}) if payload.get("response", {}) is Dictionary else {}
		if result.is_empty():
			result = action
		var matched := false
		if response.get("pay", null) is bool:
			if bool(response.get("pay", false)) == prefer_pay:
				matched = (not prefer_pay) or target_id < 0 or _response_payment_has(response, target_id)
		elif response.get("accepted", null) is bool:
			matched = bool(response.get("accepted", false)) == prefer_pay
		elif target_id >= 0 and _response_ids_has(response, target_id):
			matched = true
		elif not prefer_pay and response.has("instance_ids") and (response.get("instance_ids", []) as Array).is_empty():
			matched = true
		elif not prefer_pay and response.has("targets") and (response.get("targets", []) as Array).is_empty():
			matched = true
		elif prefer_pay and response.has("instance_ids") and not (response.get("instance_ids", []) as Array).is_empty():
			matched = true
		elif prefer_pay and response.has("targets") and not (response.get("targets", []) as Array).is_empty():
			matched = true
		elif str(response.get("option_id", "")) != "" or response.has("order"):
			matched = true
		if matched:
			result = action
			break
	return result


static func _response_ids_has(response: Dictionary, target_id: int) -> bool:
	for key in ["instance_ids", "targets"]:
		var raw = response.get(key, [])
		if raw is Array:
			for item in raw as Array:
				if item is int or item is float:
					if int(item) == target_id:
						return true
				elif item is Dictionary and int((item as Dictionary).get("instance_id", -999)) == target_id:
					return true
	return false


static func _response_payment_has(response: Dictionary, target_id: int) -> bool:
	var payment = response.get("payment", null)
	if payment is int or payment is float:
		return int(payment) == target_id
	if payment is Dictionary:
		for key in (payment as Dictionary).keys():
			var value = (payment as Dictionary)[key]
			if value is int or value is float:
				if int(value) == target_id:
					return true
			elif value is Array:
				for item in value as Array:
					if (item is int or item is float) and int(item) == target_id:
						return true
			elif value is Dictionary and int((value as Dictionary).get("instance_id", -999)) == target_id:
				return true
	return false


static func _answer_next(engine, prefer_pay: bool = true, target_id: int = -1) -> Dictionary:
	var action := _decision_for_pay(engine, prefer_pay, target_id)
	if action.is_empty():
		return {"ok": false, "error": "NO_LEGAL_ANSWER", "events": []}
	var to_submit: Dictionary = action.duplicate(true)
	to_submit["action_id"] = int(engine.state.next_action_id)
	return engine.submit_action(to_submit)


static func _drain(engine, prefer_pay: bool = true, target_id: int = -1) -> Dictionary:
	var events_all: Array = []
	for _i in range(40):
		if not engine.state.pending_decisions.is_empty():
			var answer := _answer_next(engine, prefer_pay, target_id)
			events_all.append_array(answer.get("events", []))
			if not bool(answer.get("ok", false)):
				return {"ok": false, "error": str(answer.get("error", "ANSWER_FAILED")), "events": events_all}
			continue
		var pending: Dictionary = engine.state.pending_decision
		if not pending.is_empty():
			var pending_type := str(pending.get("type", ""))
			var legal: Array = LegalActionsScript.list_legal_actions(engine)
			var chosen: Dictionary = {}
			for raw in legal:
				if not (raw is Dictionary):
					continue
				var action: Dictionary = raw
				var action_type := str(action.get("type", ""))
				if action_type == "concede":
					continue
				if pending_type == "trigger_order" and action_type == "order_triggers":
					chosen = action
					break
				if pending_type in ["ability_trigger"] and action_type == "resolve_trigger":
					chosen = action
					break
				if pending_type in ["operation_trigger"] and action_type == "resolve_operation":
					chosen = action
					break
				if pending_type == "combat" and action_type in ["resolve_combat", "skip_blocks", "assign_blockers"]:
					chosen = action
					break
			if chosen.is_empty():
				for raw2 in legal:
					if raw2 is Dictionary and str((raw2 as Dictionary).get("type", "")) != "concede":
						chosen = raw2
						break
			if chosen.is_empty():
				return {"ok": false, "error": "NO_PENDING_ACTION", "events": events_all}
			var submit: Dictionary = chosen.duplicate(true)
			submit["action_id"] = int(engine.state.next_action_id)
			var result: Dictionary = engine.submit_action(submit)
			events_all.append_array(result.get("events", []))
			if not bool(result.get("ok", false)):
				return {"ok": false, "error": str(result.get("error", "PENDING_FAILED")), "events": events_all}
			continue
		if not engine.state.pending_triggers.is_empty():
			var trig_events: Array = []
			engine._resolve_pending_triggers(trig_events)
			events_all.append_array(trig_events)
			if engine.state.pending_decisions.is_empty() and engine.state.pending_decision.is_empty():
				if trig_events.is_empty():
					break
				continue
			continue
		break
	return {"ok": true, "error": "", "events": events_all}


static func _pass_to_next_turn(engine, prefer_pay: bool = true) -> Dictionary:
	var previous_turn := int(engine.state.turn_number)
	var events_all: Array = []
	for _i in range(40):
		var drain := _drain(engine, prefer_pay)
		events_all.append_array(drain.get("events", []))
		if not bool(drain.get("ok", false)):
			return {"ok": false, "error": str(drain.get("error", "DRAIN_FAILED")), "events": events_all}
		if int(engine.state.turn_number) > previous_turn:
			return {"ok": true, "error": "", "events": events_all}
		var actor := int(engine.state.active_seat)
		var result := _end_phase(engine, actor)
		events_all.append_array(result.get("events", []))
		if not bool(result.get("ok", false)):
			return {"ok": false, "error": str(result.get("error", "END_PHASE_FAILED")), "events": events_all}
	return {"ok": false, "error": "TURN_ADVANCE_LIMIT", "events": events_all}


static func _pass_round_to_next_own_turn(engine, seat: int, prefer_pay: bool = true) -> Dictionary:
	var start_turn := int(engine.state.turn_number)
	var events_all: Array = []
	for _i in range(4):
		if int(engine.state.active_seat) == seat and int(engine.state.turn_number) > start_turn:
			return {"ok": true, "error": "", "events": events_all}
		var advance := _pass_to_next_turn(engine, prefer_pay)
		events_all.append_array(advance.get("events", []))
		if not bool(advance.get("ok", false)):
			return {"ok": false, "error": str(advance.get("error", "PASS_FAILED")), "events": events_all}
	return {"ok": false, "error": "ROUND_ADVANCE_LIMIT", "events": events_all}


static func _result(ok: bool, details: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": ok}
	for key in details.keys():
		out[key] = details[key]
	return out


static func _fail(errors: Array, probe: String, message: String) -> void:
	errors.append({"probe": probe, "error": message})
