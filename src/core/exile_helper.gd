class_name ExileHelper
extends RefCounted
## Deterministic Exile zone helpers: exile, blink, exile-on-death, return from exile.
## Exile is a public per-player (owner) zone; tokens cease to exist instead of entering it.

const INVALID_TARGET := "INVALID_TARGET"
const INVALID_EFFECT := "INVALID_EFFECT"


static func default_scope(op: String) -> String:
	if op == "exile":
		return "any_permanent"
	if op == "blink" or op == "exile_on_death":
		return "friendly_permanent"
	if op == "return_from_exile":
		return "own_exile_card"
	return ""


static func owner_seat(card: Dictionary) -> int:
	if card.has("owner_seat"):
		return int(card.get("owner_seat", -1))
	return int(card.get("controller_seat", -1))


static func normalize_status_duration(raw: Variant) -> String:
	var text := str(raw)
	if text == "" or text == "permanent":
		return "permanent"
	if text == "until_end_of_turn" or text == "end_of_turn":
		return "end_of_turn"
	if text == "while_source_on_battlefield" or text == "while_source":
		return "while_source"
	return ""


static func clear_combat_state(card: Dictionary) -> void:
	card["damage"] = 0
	card["committed"] = false
	card["ready"] = false
	card["summoning_sick"] = false
	card.erase("pinned")
	if card.get("statuses", null) is Dictionary:
		(card["statuses"] as Dictionary).clear()
	if card.get("counters", null) is Dictionary:
		(card["counters"] as Dictionary).clear()


static func clear_battlefield_statuses(card: Dictionary) -> void:
	card.erase("exile_on_death")
	if card.get("statuses", null) is Dictionary:
		(card["statuses"] as Dictionary).clear()
	card.erase("pinned")


static func has_exile_on_death(engine, card: Dictionary) -> bool:
	if card.is_empty():
		return false
	if str(card.get("zone", "")) != "battlefield":
		return false
	if bool(card.get("exile_on_death", false)):
		return true
	var iid := int(card.get("instance_id", -1))
	for raw_eff in engine.state.temporary_effects:
		if not (raw_eff is Dictionary):
			continue
		var eff: Dictionary = raw_eff
		if str(eff.get("type", "")) != "exile_on_death":
			continue
		if int(eff.get("target_instance_id", -1)) != iid:
			continue
		var duration := str(eff.get("duration", ""))
		if duration == "while_source" or duration == "while_source_on_battlefield":
			var source_id := int(eff.get("source_instance_id", -1))
			var source_card: Dictionary = engine.state.card_instances.get(str(source_id), {})
			if source_card.is_empty() or str(source_card.get("zone", "")) != "battlefield":
				continue
		return true
	return false


static func _holding_player(engine, zone_name: String, instance_id: int, preferred_seat: int) -> Dictionary:
	var player: Dictionary = engine.state.get_player(preferred_seat)
	if not player.is_empty() and player.get("zones", {}).get(zone_name, []).has(instance_id):
		return player
	for raw_player in engine.state.players:
		if raw_player is Dictionary:
			var candidate: Dictionary = raw_player
			if candidate.get("zones", {}).get(zone_name, []).has(instance_id):
				return candidate
	return {}


static func _leader_left_event(
	engine, owner_player: Dictionary, card: Dictionary, instance_id: int, reason: String, events: Array
) -> void:
	var leader: Dictionary = owner_player.get("leader", {})
	var seat := int(owner_player.get("seat", -1))
	(
		engine
		. _append_event(
			events,
			"leader_left_battlefield",
			seat,
			{
				"instance_id": instance_id,
				"card_id": str(card.get("card_id", "")),
				"reason": reason,
				"new_tax_generic": int(leader.get("tax_generic", 0)),
			},
		)
	)


static func exile_card(engine, actor: int, instance_id: int, events: Array, reason: String) -> Dictionary:
	var result := {"ok": false, "error": INVALID_TARGET}
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if not card.is_empty():
		var zone := str(card.get("zone", ""))
		if zone == "battlefield" or zone == "graveyard":
			var owner := owner_seat(card)
			var owner_player: Dictionary = engine.state.get_player(owner)
			var holder: Dictionary = {}
			if not owner_player.is_empty():
				holder = _holding_player(engine, zone, instance_id, owner)
			if not holder.is_empty():
				var card_id := str(card.get("card_id", ""))
				var is_token := bool(card.get("is_token", false))
				var is_leader := str(card.get("kind", "")) == "leader" and zone == "battlefield"
				var move_result: Dictionary = (
					ZoneMover
					. move_card(
						engine,
						instance_id,
						"exile",
						{
							"events": events,
							"actor_seat": actor,
							"reason": reason,
							"source": reason,
							"to_seat": owner,
							"face_up": true,
						}
					)
				)
				if bool(move_result.get("ok", false)):
					if is_leader and not is_token:
						_leader_left_event(engine, owner_player, card, instance_id, "exiled", events)
					if not is_token:
						card["face_up"] = true
					StatEffects.recompute(engine)
					(
						engine
						. _append_event(
							events,
							"card_exiled",
							actor,
							{
								"instance_id": instance_id,
								"card_id": card_id,
								"owner_seat": owner,
								"from_zone": zone,
								"reason": reason,
								"token": is_token,
								"to_exile": not is_token,
							},
						)
					)
					result = {"ok": true}
	return result


static func apply_effect_op(
	engine,
	actor: int,
	op: String,
	effect: Dictionary,
	events: Array,
	instance_id: int,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	if op == "exile":
		return _apply_exile_effect(engine, actor, instance_id, events)
	if op == "blink":
		return _apply_blink_effect(engine, actor, instance_id, events)
	if op == "exile_on_death":
		return _apply_exile_on_death_effect(engine, actor, effect, events, instance_id, source, context)
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("zone", "")) != "exile":
		return {"ok": false, "error": INVALID_TARGET}
	var destination := "leader_zone" if str(card.get("kind", "")) == "leader" else "hand"
	return return_from_exile(engine, actor, instance_id, events, destination, "return_from_exile")


static func _apply_exile_effect(engine, actor: int, instance_id: int, events: Array) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var from_zone := str(card.get("zone", ""))
	if from_zone != "battlefield" and from_zone != "graveyard":
		return {"ok": false, "error": INVALID_TARGET}
	var result := exile_card(engine, actor, instance_id, events, "exile")
	if bool(result.get("ok", false)) and from_zone == "battlefield":
		engine._run_checkpoint(events)
	return result


static func _apply_blink_effect(engine, actor: int, instance_id: int, events: Array) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var valid: bool = (
		not card.is_empty()
		and str(card.get("zone", "")) == "battlefield"
		and str(card.get("kind", "")) in ["unit", "leader", "infrastructure"]
	)
	if not valid:
		return {"ok": false, "error": INVALID_TARGET}
	var is_token := bool(card.get("is_token", false))
	var result := exile_card(engine, actor, instance_id, events, "blink")
	if not bool(result.get("ok", false)):
		return result
	if is_token:
		# A blinked token ceases to exist and cannot return from exile.
		engine._run_checkpoint(events)
		return {"ok": true}
	var returned := return_from_exile(engine, actor, instance_id, events, "battlefield", "blink")
	if bool(returned.get("ok", false)):
		engine._run_checkpoint(events)
	return returned


static func _apply_exile_on_death_effect(
	engine, actor: int, effect: Dictionary, events: Array, instance_id: int, source: Dictionary, context: Dictionary
) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if (
		card.is_empty()
		or str(card.get("zone", "")) != "battlefield"
		or str(card.get("kind", "")) not in ["unit", "leader", "infrastructure"]
	):
		return {"ok": false, "error": INVALID_TARGET}
	var source_id := int(source.get("instance_id", context.get("source_instance_id", -1)))
	return grant_exile_on_death(engine, actor, instance_id, effect.get("duration", "permanent"), source_id, events)


static func return_from_exile(
	engine, actor: int, instance_id: int, events: Array, destination: String, reason: String
) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("zone", "")) != "exile":
		return {"ok": false, "error": INVALID_TARGET}
	if destination not in ["battlefield", "hand", "leader_zone"]:
		return {"ok": false, "error": INVALID_EFFECT}
	var owner := owner_seat(card)
	var owner_player: Dictionary = engine.state.get_player(owner)
	if owner_player.is_empty():
		return {"ok": false, "error": INVALID_TARGET}
	var holder := _holding_player(engine, "exile", instance_id, owner)
	if holder.is_empty():
		return {"ok": false, "error": INVALID_TARGET}
	var card_id := str(card.get("card_id", ""))
	var move_options: Dictionary = {
		"events": events,
		"actor_seat": actor,
		"reason": reason,
		"source": reason,
		"to_seat": owner,
	}
	if destination == "battlefield":
		move_options["face_up"] = true
		move_options["ready"] = true
		move_options["committed"] = false
		move_options["summoning_sick"] = true
	else:
		move_options["face_up"] = destination == "leader_zone"
	var move_result: Dictionary = ZoneMover.move_card(engine, instance_id, destination, move_options)
	if not bool(move_result.get("ok", false)):
		return {"ok": false, "error": INVALID_TARGET}
	if destination == "battlefield":
		(
			engine
			. _append_event(
				events,
				"card_returned_from_exile",
				actor,
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"owner_seat": owner,
					"to_zone": "battlefield",
					"reason": reason,
				},
			)
		)
		emit_enter_battlefield(engine, owner, card, events, reason)
	elif destination == "hand":
		clear_combat_state(card)
		clear_battlefield_statuses(card)
		(
			engine
			. _append_event(
				events,
				"card_returned_from_exile",
				actor,
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"owner_seat": owner,
					"to_zone": "hand",
					"reason": reason,
				},
			)
		)
	else:
		clear_combat_state(card)
		clear_battlefield_statuses(card)
		if str(card.get("kind", "")) == "leader":
			var leader: Dictionary = owner_player.get("leader", {})
			leader["instance_id"] = instance_id
			owner_player["leader"] = leader
		(
			engine
			. _append_event(
				events,
				"card_returned_from_exile",
				actor,
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"owner_seat": owner,
					"to_zone": "leader_zone",
					"reason": reason,
				},
			)
		)
	StatEffects.recompute(engine)
	return {"ok": true}


static func emit_enter_battlefield(engine, seat: int, card: Dictionary, events: Array, via: String) -> void:
	var iid := int(card.get("instance_id", -1))
	var card_id := str(card.get("card_id", ""))
	var kind := str(card.get("kind", ""))
	var context := {"instance_id": iid, "card_id": card_id, "deployed_seat": seat, "via": via}
	if kind == "unit":
		(
			engine
			. _append_event(
				events,
				"unit_deployed",
				seat,
				{"instance_id": iid, "card_id": card_id, "payment": {}, "via": via},
			)
		)
		engine._trigger_event("unit_deployed", [seat], context, events)
	elif kind == "infrastructure":
		(
			engine
			. _append_event(
				events,
				"infrastructure_deployed",
				seat,
				{"instance_id": iid, "card_id": card_id, "payment": {}, "via": via},
			)
		)
		engine._trigger_event("infrastructure_deployed", [seat], context, events)
	elif kind == "leader":
		var player: Dictionary = engine.state.get_player(seat)
		var tax := 0
		if not player.is_empty():
			tax = int(player.get("leader", {}).get("tax_generic", 0))
		(
			engine
			. _append_event(
				events,
				"leader_deployed",
				seat,
				{
					"instance_id": iid,
					"card_id": card_id,
					"payment": {},
					"via": via,
					"tax_generic": tax,
				},
			)
		)
		engine._trigger_event("leader_deployed", [seat], context, events)


static func grant_exile_on_death(
	engine, actor: int, instance_id: int, raw_duration: Variant, source_id: int, events: Array
) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return {"ok": false, "error": INVALID_TARGET}
	var duration := normalize_status_duration(raw_duration)
	if duration == "":
		return {"ok": false, "error": INVALID_EFFECT}
	if duration == "permanent":
		card["exile_on_death"] = true
	else:
		var exists := false
		for raw_eff in engine.state.temporary_effects:
			if not (raw_eff is Dictionary):
				continue
			var eff: Dictionary = raw_eff
			if (
				str(eff.get("type", "")) == "exile_on_death"
				and int(eff.get("target_instance_id", -1)) == instance_id
				and int(eff.get("source_instance_id", -1)) == source_id
				and str(eff.get("duration", "")) == duration
			):
				exists = true
				break
		if not exists:
			(
				engine
				. state
				. temporary_effects
				. append(
					{
						"type": "exile_on_death",
						"source_instance_id": source_id,
						"target_instance_id": instance_id,
						"duration": duration,
						"op": "exile_on_death",
					}
				)
			)
	(
		engine
		. _append_event(
			events,
			"exile_on_death_granted",
			actor,
			{
				"target_instance_id": instance_id,
				"card_id": str(card.get("card_id", "")),
				"duration": duration,
				"source_instance_id": source_id,
			},
		)
	)
	return {"ok": true}
