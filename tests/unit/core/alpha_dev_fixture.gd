extends RefCounted
## Shared fixture helpers for the compiled Gen-1 reset alpha dev bundle
## (`data/generations/gen-01/compiled/dev`, 65 cards + 10 Leaders + 10 Doctrines).
## Retains the deterministic reset-rules engine builders used by the curated
## slice-derived behavior tests and the full alpha dev tests.

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")

const DEV_DIR := "res://data/generations/gen-01/compiled/dev"


static func _read_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


static func _load_dev() -> Dictionary:
	var cards: Array = []
	var cards_dir := DEV_DIR + "/cards"
	var dir := DirAccess.open(cards_dir)
	if dir != null:
		for file_name in dir.get_files():
			if not str(file_name).ends_with(".json"):
				continue
			var parsed = _read_json(cards_dir + "/" + str(file_name))
			if parsed is Array:
				cards.append_array(parsed)
	var cards_by_id: Dictionary = {}
	for raw in cards:
		if raw is Dictionary:
			cards_by_id[str((raw as Dictionary).get("id", ""))] = raw
	var leaders: Array = _read_json(DEV_DIR + "/leaders.json")
	var doctrines: Array = _read_json(DEV_DIR + "/doctrines.json")
	var keywords: Array = _read_json(DEV_DIR + "/keywords.json")
	var tokens: Array = _read_json(DEV_DIR + "/tokens.json")
	var leaders_by_id: Dictionary = {}
	for raw2 in leaders:
		if raw2 is Dictionary:
			leaders_by_id[str((raw2 as Dictionary).get("id", ""))] = raw2
	var doctrines_by_id: Dictionary = {}
	for raw3 in doctrines:
		if raw3 is Dictionary:
			doctrines_by_id[str((raw3 as Dictionary).get("id", ""))] = raw3
	var keywords_by_id: Dictionary = {}
	for raw4 in keywords:
		if raw4 is Dictionary:
			keywords_by_id[str((raw4 as Dictionary).get("id", ""))] = raw4
	return {
		"cards": cards,
		"cards_by_id": cards_by_id,
		"leaders": leaders,
		"leaders_by_id": leaders_by_id,
		"doctrines": doctrines,
		"doctrines_by_id": doctrines_by_id,
		"keywords": keywords,
		"keywords_by_id": keywords_by_id,
		"tokens": tokens,
		"token_defs": ContentRuntimeScript.token_defs_to_runtime(tokens),
	}


static func _card_runtime(slice: Dictionary, card_id: String) -> Dictionary:
	return ContentRuntimeScript.card_def_to_runtime(
		(slice["cards_by_id"] as Dictionary)[card_id], slice["keywords_by_id"]
	)


static func _leader_runtime(slice: Dictionary, leader_id: String) -> Dictionary:
	return ContentRuntimeScript.leader_def_to_runtime(
		(slice["leaders_by_id"] as Dictionary)[leader_id], slice["keywords_by_id"]
	)


static func _doctrine_runtime(slice: Dictionary, doctrine_id: String) -> Dictionary:
	return ContentRuntimeScript.doctrine_def_to_runtime((slice["doctrines_by_id"] as Dictionary)[doctrine_id])


static func _unit_runtime(card_id: String, faction: String, power: int = 1, toughness: int = 1) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
		"effects": [],
		"trigger": "",
		"may": false,
	}


static func _filler_deck(faction: String, count: int = 8) -> Array:
	var deck: Array = []
	var filler := _unit_runtime("filler_%s" % faction, faction, 0, 1)
	for _i in range(count):
		deck.append(filler.duplicate(true))
	return deck


static func _runtime_deck(runtime_def: Dictionary, count: int = 8) -> Array:
	var deck: Array = []
	for _i in range(count):
		deck.append(runtime_def.duplicate(true))
	return deck


static func _new_engine(slice: Dictionary, options: Dictionary = {}) -> GameEngineScript:
	var p1_faction := str(options.get("p1_faction", "government"))
	var p2_faction := str(options.get("p2_faction", "military"))
	var p1_deck: Array = []
	if options.has("p1_deck"):
		p1_deck = (options["p1_deck"] as Array).duplicate(true)
	else:
		p1_deck = _filler_deck(p1_faction, 8)
	var p2_deck: Array = []
	if options.has("p2_deck"):
		p2_deck = (options["p2_deck"] as Array).duplicate(true)
	else:
		p2_deck = _filler_deck(p2_faction, 8)
	var p1: Dictionary = {
		"name": "P1",
		"primary_faction": p1_faction,
		"deck_config": p1_deck,
	}
	var p2: Dictionary = {
		"name": "P2",
		"primary_faction": p2_faction,
		"deck_config": p2_deck,
	}
	if options.has("p1_leader"):
		p1["leader_config"] = (options["p1_leader"] as Dictionary).duplicate(true)
	if options.has("p1_doctrine"):
		p1["doctrine_id"] = str(options.get("p1_doctrine_id", "slice_doctrine"))
		p1["doctrine_config"] = (options["p1_doctrine"] as Dictionary).duplicate(true)
	var config := {
		"match_id": "alpha_dev_probe",
		"seed": 20261230,
		"first_player_seat": int(options.get("first_player_seat", 0)),
		"rules_mode": "reset",
		"starting_life": 24,
		"second_player_bonus_capacity_turns": 0,
		"second_player_first_turn_extra_draw": 0,
		"token_defs": slice["token_defs"],
		"players": [p1, p2],
	}
	return GameEngineScript.create_match(config)


static func _act(engine: GameEngineScript, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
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


static func _submit_legal(engine: GameEngineScript, action: Dictionary) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": int(action.get("actor", engine.state.active_seat)),
				"type": str(action.get("type", "")),
				"payload": action.get("payload", {}),
			}
		)
	)


static func _start_to_development(engine: GameEngineScript) -> bool:
	if not bool(_act(engine, engine.state.first_player_seat, "start_match").get("ok", false)):
		return false
	var seat := int(engine.state.first_player_seat)
	for _i in range(2):
		if not bool(_act(engine, seat, "end_phase").get("ok", false)):
			return false
	return engine.state.phase == GameState.Phase.DEVELOPMENT


static func _advance_to_combat(engine: GameEngineScript) -> bool:
	for _i in range(4):
		if engine.state.phase == GameState.Phase.COMBAT:
			return true
		var seat := int(engine.state.active_seat)
		if not bool(_act(engine, seat, "end_phase").get("ok", false)):
			return false
	return engine.state.phase == GameState.Phase.COMBAT


static func _give_resources(engine: GameEngineScript, seat: int, faction: String, amount: int = 20) -> void:
	var resources: Dictionary = engine.state.get_player(seat).get("resources", {})
	for key in [faction, "generic"]:
		if not resources.has(key):
			resources[key] = {"capacity": 0, "available": 0}
		var pool: Dictionary = resources[key]
		pool["capacity"] = maxi(int(pool.get("capacity", 0)), amount)
		pool["available"] = maxi(int(pool.get("available", 0)), amount)


static func _give_card_to_hand(engine: GameEngineScript, seat: int, runtime_def: Dictionary) -> int:
	var iid: int = engine._create_card_instance(seat, runtime_def, "hand")
	(engine.state.get_player(seat)["zones"]["hand"] as Array).append(iid)
	return iid


static func _spawn_on_battlefield(
	engine: GameEngineScript, seat: int, runtime_def: Dictionary, ready: bool = true, sick: bool = false
) -> int:
	var iid: int = engine._create_card_instance(seat, runtime_def, "battlefield")
	(engine.state.get_player(seat)["zones"]["battlefield"] as Array).append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = sick
	card["damage"] = 0
	StatEffects.recompute(engine)
	return iid


static func _force_ready(engine: GameEngineScript, instance_id: int) -> void:
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false


static func _find_in_hand(engine: GameEngineScript, seat: int, card_id: String) -> int:
	for raw in engine.state.get_player(seat)["zones"]["hand"]:
		var card: Dictionary = engine.state.card_instances.get(str(int(raw)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw)
	return -1


static func _find_battlefield_card(engine: GameEngineScript, seat: int, card_id: String) -> int:
	for raw in engine.state.get_player(seat)["zones"]["battlefield"]:
		var card: Dictionary = engine.state.card_instances.get(str(int(raw)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw)
	return -1


static func _count_battlefield_cards(engine: GameEngineScript, seat: int, card_id: String) -> int:
	var total := 0
	for raw in engine.state.get_player(seat)["zones"]["battlefield"]:
		var card: Dictionary = engine.state.card_instances.get(str(int(raw)), {})
		if str(card.get("card_id", "")) == card_id:
			total += 1
	return total


static func _legal_actions_of(engine: GameEngineScript, action_type: String, actor: int = -1) -> Array:
	var out: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == action_type:
			if actor < 0 or int((raw as Dictionary).get("actor", -1)) == actor:
				out.append(raw)
	return out


static func _find_legal_card_action(engine: GameEngineScript, action_type: String, instance_id: int) -> Dictionary:
	for raw in _legal_actions_of(engine, action_type):
		var payload: Dictionary = (raw as Dictionary).get("payload", {})
		if int(payload.get("instance_id", -1)) == instance_id:
			return raw
	return {}


static func _find_legal_ability(engine: GameEngineScript, instance_id: int) -> Dictionary:
	for raw in _legal_actions_of(engine, "activate_ability"):
		var payload: Dictionary = (raw as Dictionary).get("payload", {})
		if int(payload.get("instance_id", -1)) == instance_id:
			return raw
	return {}


static func _find_legal_doctrine(engine: GameEngineScript) -> Dictionary:
	var actions := _legal_actions_of(engine, "activate_doctrine")
	return actions[0] if not actions.is_empty() else {}


static func _drain_pending(engine: GameEngineScript, preferred: Dictionary = {}) -> Array:
	var log: Array = []
	for _step in range(24):
		if not engine.state.pending_decisions.is_empty():
			var decision: Dictionary = engine.state.pending_decisions[0]
			var kind := str(decision.get("kind", ""))
			var chosen: Dictionary = {}
			var answers := _legal_actions_of(engine, "answer_decision")
			if answers.is_empty():
				log.append("no_answer_action:" + kind)
				break
			var desired_ids: Array = preferred.get("choose_cards", [])
			for raw in answers:
				var response: Dictionary = ((raw as Dictionary).get("payload", {}) as Dictionary).get("response", {})
				var matched := false
				if kind == "confirm":
					matched = response.get("accepted", null) == bool(preferred.get("confirm", true))
				elif kind == "pay_cost":
					matched = response.get("pay", null) == bool(preferred.get("pay", true))
				elif kind == "choose_cards" or kind == "hidden_zone_search":
					var ids: Array = response.get("instance_ids", [])
					if desired_ids.is_empty():
						matched = ids is Array and not (ids as Array).is_empty()
					else:
						matched = ids is Array and ids == desired_ids
				elif kind == "choose_targets":
					var targets: Array = response.get("targets", [])
					matched = targets is Array and not (targets as Array).is_empty()
				elif kind == "choose_mode" or kind == "order_items":
					matched = true
				if matched:
					chosen = raw
					break
			if chosen.is_empty():
				chosen = answers[0]
			var result := _submit_legal(engine, chosen)
			log.append("decision:" + kind)
			if not bool(result.get("ok", false)):
				log.append("decision_error:" + str(result.get("error", "")))
				break
		elif not engine.state.pending_decision.is_empty():
			var ptype := str(engine.state.pending_decision.get("type", ""))
			if ptype == "ability_trigger":
				var resolve_actions := _legal_actions_of(engine, "resolve_trigger")
				if resolve_actions.is_empty():
					log.append("no_resolve_trigger")
					break
				var result2 := _submit_legal(engine, resolve_actions[0])
				log.append("trigger_resolved")
				if not bool(result2.get("ok", false)):
					log.append("trigger_error:" + str(result2.get("error", "")))
					break
			elif ptype == "operation_trigger":
				var op_actions := _legal_actions_of(engine, "resolve_operation")
				if op_actions.is_empty():
					op_actions = _legal_actions_of(engine, "resolve_trigger")
				if op_actions.is_empty():
					log.append("no_resolve_operation")
					break
				var op_result := _submit_legal(engine, op_actions[0])
				log.append("operation_resolved")
				if not bool(op_result.get("ok", false)):
					log.append("operation_error:" + str(op_result.get("error", "")))
					break
			elif ptype == "trigger_order":
				var order_actions := _legal_actions_of(engine, "order_triggers")
				if order_actions.is_empty():
					log.append("no_order_triggers")
					break
				var result3 := _submit_legal(engine, order_actions[0])
				log.append("trigger_order")
				if not bool(result3.get("ok", false)):
					log.append("order_error:" + str(result3.get("error", "")))
					break
			else:
				break
		else:
			break
	return log


static func _event_types_from(engine: GameEngineScript, start_index: int) -> Array:
	var out: Array = []
	for raw in engine.event_log.slice(start_index):
		if raw is Dictionary:
			out.append(str((raw as Dictionary).get("type", "")))
	return out


static func _count_event_type(events: Array, event_type: String) -> int:
	var total := 0
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			total += 1
	return total
