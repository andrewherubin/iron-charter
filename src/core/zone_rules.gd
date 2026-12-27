class_name ZoneRules
extends RefCounted
## Zone exit rules, including Processing Zone capacity loss and processing_left triggers.


static func processed_faction_for_card(card: Dictionary) -> String:
	var faction := str(card.get("processed_faction", ""))
	if faction != "":
		return faction
	var factions = card.get("factions", [])
	if factions is Array and (factions as Array).size() == 1:
		return str((factions as Array)[0])
	return ""


static func remove_from_zone(
	engine, player: Dictionary, zone_name: String, instance_id: int, events: Array = []
) -> bool:
	var zone: Array = player.get("zones", {}).get(zone_name, [])
	var idx := zone.find(instance_id)
	if idx == -1:
		return false
	var leaving: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	zone.remove_at(idx)
	if zone_name == "processing_zone" and not leaving.is_empty():
		_on_card_left_processing(engine, player, instance_id, leaving, events)
	if zone_name == "battlefield":
		if not leaving.is_empty():
			leaving.erase("pinned")
		engine._clear_while_source_temporary_effects(instance_id)
		var remaining: Array = []
		for eff in engine.state.temporary_effects:
			if eff is Dictionary and int(eff.get("target_instance_id", -1)) == instance_id:
				continue
			remaining.append(eff)
		engine.state.temporary_effects = remaining
		StatEffects.recompute(engine)
	return true


static func _on_card_left_processing(
	engine, player: Dictionary, instance_id: int, card: Dictionary, events: Array
) -> void:
	var processed_faction := processed_faction_for_card(card)
	var lost := _remove_processing_capacity(engine, player, instance_id, processed_faction, card, events)
	card["processed_faction"] = ""
	_queue_processing_left_trigger(engine, player, instance_id, processed_faction, lost)


static func _remove_processing_capacity(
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


static func _queue_processing_left_trigger(
	engine, player: Dictionary, instance_id: int, faction: String, lost: int
) -> void:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var seat := int(player.get("seat", -1))
	(
		engine
		. _queue_trigger_events(
			[
				{
					"trigger": "processing_left",
					"seat": seat,
					"context":
					{
						"instance_id": instance_id,
						"card_id": str(card.get("card_id", "")),
						"owner_seat": seat,
						"resource_faction": faction,
						"capacity_lost": lost,
					},
				}
			]
		)
	)
