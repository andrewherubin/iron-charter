class_name ZoneMover
extends RefCounted
## Unified zone movement API and enter/leave hooks (RESET-12).
## Handles processing capacity +/-1, token vanishes, Leader tax is owned by the
## caller (destroy/sacrifice only), damage/status/counter cleanup, and returns a
## deterministic reason/event payload for callers to emit legacy/canonical events.

const INVALID_TARGET := "INVALID_TARGET"
const INVALID_EFFECT := "INVALID_EFFECT"


static func processed_faction_for_card(card: Dictionary) -> String:
	var faction := str(card.get("processed_faction", ""))
	if faction != "":
		return faction
	var factions = card.get("factions", [])
	if factions is Array and (factions as Array).size() == 1:
		return str((factions as Array)[0])
	return ""


static func find_card_holder(engine, instance_id: int) -> Dictionary:
	for raw_player in engine.state.players:
		if not (raw_player is Dictionary):
			continue
		var player: Dictionary = raw_player
		var zones: Dictionary = player.get("zones", {})
		for zone_name in GameState.ZONE_NAMES:
			var zone = zones.get(zone_name, [])
			if zone is Array and (zone as Array).has(instance_id):
				return {"player": player, "zone": zone_name}
	return {}


## One move API for all zone transitions. Options:
## events (Array), reason (String), actor_seat (int), source (variant),
## to_seat (int), position ("top"/"bottom" for deck), face_up (bool),
## ready/committed/summoning_sick (battlefield entry), processed_faction
## (processing entry), emit_capacity_event (bool).
static func move_card(engine, instance_id: int, destination: String, options: Dictionary = {}) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or destination == "" or not GameState.ZONE_NAMES.has(destination):
		return {"ok": false, "error": INVALID_EFFECT}
	var events: Array = []
	var raw_events = options.get("events", [])
	if raw_events is Array:
		events = raw_events
	var holder := find_card_holder(engine, instance_id)
	var holder_player: Dictionary = {}
	var raw_holder_player = holder.get("player", null)
	if raw_holder_player is Dictionary:
		holder_player = raw_holder_player
	var from_zone := str(holder.get("zone", str(card.get("zone", ""))))
	if holder_player.is_empty() or from_zone == "":
		return {"ok": false, "error": INVALID_TARGET}
	if destination == from_zone:
		return {"ok": false, "error": INVALID_EFFECT}
	var reason := str(options.get("reason", "move"))
	var actor := int(options.get("actor_seat", int(card.get("controller_seat", int(holder_player.get("seat", -1))))))
	var source_value = options.get("source", "")
	var is_token := bool(card.get("is_token", false))
	var card_id := str(card.get("card_id", ""))
	var leave_result := remove_from_zone(engine, holder_player, from_zone, instance_id, events, reason, destination)
	if not bool(leave_result.get("ok", false)):
		return {"ok": false, "error": INVALID_TARGET}
	var leader_tax_gained := int(leave_result.get("leader_tax_gained", 0))
	var vanished: bool = (
		bool(leave_result.get("vanished", false)) or not bool(engine.state.card_instances.has(str(instance_id)))
	)
	if is_token and destination != "battlefield":
		if engine.state.card_instances.has(str(instance_id)):
			engine.state.card_instances.erase(str(instance_id))
		vanished = true
	var removed_statuses: Array = leave_result.get("removed_statuses", [])
	var removed_counters: Dictionary = leave_result.get("removed_counters", {})
	var capacity_lost := int(leave_result.get("capacity_lost", 0))
	var capacity_gained := 0
	var leader_tax_gained_value := leader_tax_gained
	if not vanished:
		var destination_seat := int(options.get("to_seat", options.get("seat", int(holder_player.get("seat", -1)))))
		var destination_player: Dictionary = engine.state.get_player(destination_seat)
		if destination_player.is_empty():
			destination_player = holder_player
		var enter_result := add_to_zone(engine, destination_player, destination, instance_id, options, events)
		if not bool(enter_result.get("ok", true)):
			return {"ok": false, "error": str(enter_result.get("error", INVALID_EFFECT))}
		capacity_gained = int(enter_result.get("capacity_gained", 0))
		apply_zone_entry_fields(card, destination, options)
	var payload := {
		"instance_id": instance_id,
		"card_id": card_id,
		"from_zone": from_zone,
		"to_zone": destination,
		"reason": reason,
		"actor_seat": actor,
		"source": source_value,
		"token": is_token,
		"vanished": vanished,
		"removed_statuses": removed_statuses.duplicate(true),
		"removed_counters": removed_counters.duplicate(true),
		"capacity_lost": capacity_lost,
		"capacity_gained": capacity_gained,
		"leader_tax_gained": leader_tax_gained_value,
	}
	var extra_payload = options.get("payload", null)
	if extra_payload is Dictionary:
		for key in (extra_payload as Dictionary).keys():
			payload[key] = (extra_payload as Dictionary)[key]
	return {
		"ok": true,
		"instance_id": instance_id,
		"card_id": card_id,
		"from_zone": from_zone,
		"to_zone": destination,
		"reason": reason,
		"vanished": vanished,
		"removed_statuses": removed_statuses,
		"removed_counters": removed_counters,
		"capacity_lost": capacity_lost,
		"capacity_gained": capacity_gained,
		"leader_tax_gained": leader_tax_gained_value,
		"payload": payload,
	}


static func remove_from_zone(
	engine,
	player: Dictionary,
	zone_name: String,
	instance_id: int,
	events: Array = [],
	reason: String = "",
	destination: String = ""
) -> Dictionary:
	var zone: Array = player.get("zones", {}).get(zone_name, [])
	var idx := zone.find(instance_id)
	if idx == -1:
		return {"ok": false, "error": INVALID_TARGET}
	zone.remove_at(idx)
	var result := on_leave_zone(engine, player, zone_name, instance_id, events, reason, destination)
	result["ok"] = true
	return result


static func add_to_zone(
	engine, player: Dictionary, zone_name: String, instance_id: int, options: Dictionary = {}, events: Array = []
) -> Dictionary:
	if player.is_empty() or not GameState.ZONE_NAMES.has(zone_name):
		return {"ok": false, "error": INVALID_TARGET}
	var zones: Dictionary = player.get("zones", {})
	if not zones.has(zone_name):
		zones[zone_name] = []
	var zone: Array = zones[zone_name]
	if zone_name == "deck" and str(options.get("position", "top")) == "top":
		zone.insert(0, instance_id)
	else:
		zone.append(instance_id)
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if not card.is_empty():
		card["zone"] = zone_name
	var result := on_enter_zone(engine, player, zone_name, instance_id, card, options, events)
	result["ok"] = true
	return result


static func apply_zone_entry_fields(card: Dictionary, destination: String, options: Dictionary) -> void:
	if card.is_empty():
		return
	match destination:
		"battlefield":
			card["face_up"] = bool(options.get("face_up", true))
			card["ready"] = bool(options.get("ready", true))
			card["committed"] = bool(options.get("committed", false))
			card["summoning_sick"] = bool(options.get("summoning_sick", true))
			card["damage"] = 0
		"graveyard", "exile":
			card["face_up"] = bool(options.get("face_up", true))
			card["ready"] = false
			card["committed"] = false
			card["summoning_sick"] = false
			card["damage"] = 0
		"leader_zone":
			card["face_up"] = bool(options.get("face_up", true))
			card["ready"] = false
			card["committed"] = false
			card["summoning_sick"] = false
			card["damage"] = 0
		"processing_zone":
			card["face_up"] = bool(options.get("face_up", true))
			card["ready"] = false
			card["committed"] = false
			card["summoning_sick"] = false
			card["damage"] = 0
		"operation_zone":
			card["face_up"] = bool(options.get("face_up", false))
			card["ready"] = bool(options.get("ready", false))
			card["committed"] = false
			card["summoning_sick"] = false
			card["damage"] = 0
		_:
			card["face_up"] = bool(options.get("face_up", false))
			card["ready"] = false
			card["committed"] = false
			card["summoning_sick"] = false
			card["damage"] = 0


static func on_enter_zone(
	engine,
	player: Dictionary,
	zone_name: String,
	instance_id: int,
	card: Dictionary,
	options: Dictionary = {},
	events: Array = []
) -> Dictionary:
	var result := {"capacity_gained": 0}
	if card.is_empty():
		return result
	if zone_name == "processing_zone":
		var faction := str(options.get("processed_faction", card.get("processed_faction", "")))
		if faction != "":
			card["processed_faction"] = faction
			var resources = player.get("resources", {})
			if resources is Dictionary and (resources as Dictionary).has(faction):
				var res = (resources as Dictionary)[faction]
				if res is Dictionary:
					(res as Dictionary)["capacity"] = int((res as Dictionary).get("capacity", 0)) + 1
					(res as Dictionary)["available"] = int((res as Dictionary).get("available", 0)) + 1
					result["capacity_gained"] = 1
					if bool(options.get("emit_capacity_event", false)):
						var seat := int(player.get("seat", -1))
						(
							EventContext
							. emit(
								engine,
								events,
								"resource_capacity_gained",
								{
									"actor_seat": seat,
									"subject": seat,
									"subject_kind": "player",
									"source": null,
									"controller": seat,
									"amount": 1,
									"context":
									{
										"resource": faction,
										"faction": faction,
										"source_kind": "process",
										"instance_id": instance_id,
										"card_id": str(card.get("card_id", "")),
									},
									"legacy":
									{
										"faction": faction,
										"resource_faction": faction,
										"amount": 1,
										"instance_id": instance_id,
										"card_id": str(card.get("card_id", "")),
										"source_kind": "process",
									},
									"trigger_seats": EventContext.alive_seats(engine),
								}
							)
						)
	if zone_name == "battlefield":
		DerivedState._ensure_card_maps(card)
		StatEffects.recompute(engine)
	return result


static func on_leave_zone(
	engine,
	player: Dictionary,
	zone_name: String,
	instance_id: int,
	events: Array = [],
	reason: String = "",
	destination: String = ""
) -> Dictionary:
	var result := {
		"removed_statuses": [],
		"removed_counters": {},
		"capacity_lost": 0,
		"processing_faction": "",
		"leader_tax_gained": 0,
		"vanished": false,
	}
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty():
		return result
	# Counters and named statuses never cross a zone boundary. Cleanup runs on
	# every exit; empty maps produce no events.
	var status_reason := "left_battlefield" if zone_name == "battlefield" else "left_%s" % zone_name
	result["removed_statuses"] = DerivedState._clear_statuses(
		engine, card, events, {"reason": status_reason, "target_kind": "card"}
	)
	result["removed_counters"] = DerivedState._clear_card_counters(engine, card, events, status_reason)
	card.erase("pinned")
	card.erase("granted_abilities")
	card.erase("granted_capability_flags")
	card.erase("continuous_capability_flags")
	if zone_name == "processing_zone":
		var processed_faction := processed_faction_for_card(card)
		var lost := remove_processing_capacity(engine, player, instance_id, processed_faction, card, events)
		card["processed_faction"] = ""
		queue_processing_left_trigger(engine, player, instance_id, processed_faction, lost, destination, events)
		result["capacity_lost"] = lost
		result["processing_faction"] = processed_faction
	if zone_name == "battlefield":
		# Leader redeployment tax (+2 generic) applies only to destroy/sacrifice.
		if str(card.get("kind", "")) == "leader" and reason in ["destroyed", "sacrificed"]:
			var leader: Dictionary = player.get("leader", {})
			leader["tax_generic"] = int(leader.get("tax_generic", 0)) + 2
			player["leader"] = leader
			result["leader_tax_gained"] = 2
		card.erase("exile_on_death")
		card["damage"] = 0
		card["committed"] = false
		card["ready"] = false
		card["summoning_sick"] = false
		engine._clear_while_source_temporary_effects(instance_id)
		var remaining: Array = []
		for eff in engine.state.temporary_effects:
			if eff is Dictionary and int((eff as Dictionary).get("target_instance_id", -1)) == instance_id:
				continue
			remaining.append(eff)
		engine.state.temporary_effects = remaining
		StatEffects.recompute(engine)
	return result


static func remove_processing_capacity(
	engine, player: Dictionary, instance_id: int, faction: String, card: Dictionary, events: Array
) -> int:
	if faction == "":
		return 0
	var resources = player.get("resources", {})
	if not (resources is Dictionary) or not (resources as Dictionary).has(faction):
		return 0
	var raw_res = (resources as Dictionary)[faction]
	if not (raw_res is Dictionary):
		return 0
	var res: Dictionary = raw_res
	var capacity_before := int(res.get("capacity", 0))
	var available_before := int(res.get("available", 0))
	var capacity_after: int = maxi(0, capacity_before - 1)
	var lost: int = capacity_before - capacity_after
	var available_after: int = clampi(available_before - lost, 0, capacity_after)
	res["capacity"] = capacity_after
	res["available"] = available_after
	var seat := int(player.get("seat", -1))
	(
		engine
		. _append_event(
			events,
			"resource_capacity_lost",
			seat,
			{
				"faction": faction,
				"amount": lost,
				"capacity_before": capacity_before,
				"capacity_after": capacity_after,
				"available_before": available_before,
				"available_after": available_after,
				"instance_id": instance_id,
				"card_id": str(card.get("card_id", "")),
				"source": "left_processing_zone",
			}
		)
	)
	return lost


static func queue_processing_left_trigger(
	engine,
	player: Dictionary,
	instance_id: int,
	faction: String,
	lost: int,
	destination: String = "",
	events: Array = []
) -> void:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var seat := int(player.get("seat", -1))
	var card_id := str(card.get("card_id", ""))
	EventEmitters.emit_processing_left(engine, events, seat, instance_id, card_id, faction, lost, destination)


## Transition a card to committed/not-ready and emit unit_committed{reason}.
## reason is attack, block, exert, or effect (LEX 3.3/3.12).
static func commit_card(engine, card: Dictionary, events: Array, options: Dictionary = {}) -> Dictionary:
	var result := {"ok": true, "changed": false, "committed": false}
	if card.is_empty():
		result["ok"] = false
		result["error"] = "INVALID_TARGET"
		return result
	if bool(card.get("committed", false)):
		result["committed"] = true
		return result
	card["committed"] = true
	card["ready"] = false
	result["changed"] = true
	result["committed"] = true
	var iid := int(card.get("instance_id", -1))
	var controller := int(card.get("controller_seat", -1))
	EventEmittersState.emit_unit_committed(
		engine,
		events,
		int(options.get("actor_seat", controller)),
		iid,
		str(card.get("card_id", "")),
		controller,
		str(options.get("reason", "effect")),
		options.get("source", iid)
	)
	return result


## Transition a card to ready. Emits unit_ready only when it was committed.
static func ready_card(engine, card: Dictionary, events: Array, options: Dictionary = {}) -> Dictionary:
	var result := {"ok": true, "changed": false, "was_committed": false, "ready": true}
	if card.is_empty():
		result["ok"] = false
		result["error"] = "INVALID_TARGET"
		return result
	var was_committed := bool(card.get("committed", false))
	result["was_committed"] = was_committed
	card["ready"] = true
	card["committed"] = false
	result["changed"] = was_committed
	if not was_committed:
		return result
	var iid := int(card.get("instance_id", -1))
	var controller := int(card.get("controller_seat", -1))
	EventEmittersState.emit_unit_ready(
		engine,
		events,
		int(options.get("actor_seat", controller)),
		iid,
		str(card.get("card_id", "")),
		controller,
		str(options.get("reason", "ready")),
		options.get("source", iid)
	)
	return result
