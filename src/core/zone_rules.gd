class_name ZoneRules
extends RefCounted
## Zone exit rules, including Processing Zone capacity loss and processing_left triggers.
## All movement hooks now live in ZoneMover (RESET-12); this module keeps the
## legacy ZoneRules API used by existing callers and tests.


static func processed_faction_for_card(card: Dictionary) -> String:
	return ZoneMover.processed_faction_for_card(card)


static func remove_from_zone(
	engine, player: Dictionary, zone_name: String, instance_id: int, events: Array = []
) -> bool:
	var result := ZoneMover.remove_from_zone(engine, player, zone_name, instance_id, events)
	return bool(result.get("ok", false))


static func _on_card_left_processing(
	engine, player: Dictionary, instance_id: int, card: Dictionary, events: Array
) -> void:
	var processed_faction := processed_faction_for_card(card)
	var lost := ZoneMover.remove_processing_capacity(engine, player, instance_id, processed_faction, card, events)
	card["processed_faction"] = ""
	ZoneMover.queue_processing_left_trigger(engine, player, instance_id, processed_faction, lost)


static func _remove_processing_capacity(
	engine, player: Dictionary, instance_id: int, faction: String, card: Dictionary, events: Array
) -> int:
	return ZoneMover.remove_processing_capacity(engine, player, instance_id, faction, card, events)


static func _queue_processing_left_trigger(
	engine, player: Dictionary, instance_id: int, faction: String, lost: int
) -> void:
	ZoneMover.queue_processing_left_trigger(engine, player, instance_id, faction, lost)
