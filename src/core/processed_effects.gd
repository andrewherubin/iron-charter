class_name ProcessedEffects
extends RefCounted
## Effect execution for moving cards out of the Processing Zone (reclaim/move).

const MOVE_OPS := ["reclaim_processed", "move_from_processing"]
const PROCESSING_DESTINATIONS := ["hand", "graveyard", "battlefield", "deck_top"]


static func reclaim_processed(engine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var destination := str(effect.get("destination", "hand"))
	if not PROCESSING_DESTINATIONS.has(destination):
		return {"ok": false, "error": "INVALID_EFFECT"}
	var count := int(effect.get("count", 1))
	if count < 0:
		return {"ok": false, "error": "INVALID_EFFECT"}
	if count == 0:
		return {"ok": true}
	var player: Dictionary = engine.state.get_player(actor)
	if player.is_empty():
		return {"ok": true}
	var faction_filter := str(effect.get("faction", ""))
	var zone: Array = player.get("zones", {}).get("processing_zone", [])
	var chosen: Array = []
	for idx in range(zone.size() - 1, -1, -1):
		if chosen.size() >= count:
			break
		var iid := int(zone[idx])
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if card.is_empty():
			continue
		if faction_filter != "" and ZoneRules.processed_faction_for_card(card) != faction_filter:
			continue
		chosen.append(iid)
	for raw_iid in chosen:
		_move_processed_card(engine, player, int(raw_iid), destination, actor, events)
	return {"ok": true}


static func move_processed_card(
	engine, owner_seat: int, instance_id: int, destination: String, actor: int, events: Array
) -> Dictionary:
	if not PROCESSING_DESTINATIONS.has(destination):
		return {"ok": false, "error": "INVALID_EFFECT"}
	var owner: Dictionary = engine.state.get_player(owner_seat)
	if owner.is_empty():
		return {"ok": false, "error": "INVALID_TARGET"}
	if not _move_processed_card(engine, owner, instance_id, destination, actor, events):
		return {"ok": false, "error": "INVALID_TARGET"}
	return {"ok": true}


static func _move_processed_card(
	engine, owner: Dictionary, instance_id: int, destination: String, actor: int, events: Array
) -> bool:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty():
		return false
	var faction := ZoneRules.processed_faction_for_card(card)
	var is_token := bool(card.get("is_token", false))
	if is_token and destination != "battlefield":
		var leave_result := ZoneMover.remove_from_zone(engine, owner, "processing_zone", instance_id, events)
		if not bool(leave_result.get("ok", false)):
			return false
		(
			engine
			. _append_event(
				events,
				"token_removed",
				actor,
				{"target_instance_id": instance_id, "card_id": str(card.get("card_id", ""))},
			)
		)
		if engine.state.card_instances.has(str(instance_id)):
			engine.state.card_instances.erase(str(instance_id))
		return true
	var card_destination := "deck" if destination == "deck_top" else destination
	var options: Dictionary = {
		"events": events,
		"actor_seat": actor,
		"reason": "reclaim_processed",
		"source": "reclaim_processed",
		"to_seat": int(owner.get("seat", -1)),
		"position": "top",
	}
	if destination == "battlefield":
		options["face_up"] = true
		options["ready"] = true
		options["committed"] = false
		options["summoning_sick"] = true
	elif destination == "graveyard":
		options["face_up"] = true
		options["ready"] = false
		options["summoning_sick"] = false
	else:
		options["face_up"] = false
		options["ready"] = false
		options["summoning_sick"] = false
	var move_result: Dictionary = ZoneMover.move_card(engine, instance_id, card_destination, options)
	if not bool(move_result.get("ok", false)):
		return false
	card["processed_faction"] = ""
	(
		engine
		. _append_event(
			events,
			"card_reclaimed",
			actor,
			{
				"instance_id": instance_id,
				"card_id": str(card.get("card_id", "")),
				"owner_seat": int(owner.get("seat", -1)),
				"destination": destination,
				"resource_faction": faction,
			},
		)
	)
	if destination == "battlefield":
		var owner_seat := int(owner.get("seat", -1))
		var card_id_reclaimed := str(card.get("card_id", ""))
		var kind := str(card.get("kind", ""))
		(
			EventContext
			. emit(
				engine,
				events,
				"permanent_entered_battlefield",
				{
					"actor_seat": actor,
					"subject": instance_id,
					"subject_kind": "card",
					"source": null,
					"controller": owner_seat,
					"amount": 1,
					"context":
					{"reason": "return", "card_id": card_id_reclaimed, "kind": kind, "via": "reclaim_processed"},
					"legacy":
					{
						"instance_id": instance_id,
						"card_id": card_id_reclaimed,
						"kind": kind,
						"reason": "return",
						"via": "reclaim_processed",
						"deployed_seat": owner_seat,
					},
					"trigger_context":
					{
						"instance_id": instance_id,
						"card_id": card_id_reclaimed,
						"kind": kind,
						"reason": "return",
						"via": "reclaim_processed",
						"entered_instance_id": instance_id,
						"deployed_seat": owner_seat,
					},
					"trigger_seats": EventContext.alive_seats(engine),
				}
			)
		)
	return true
