class_name ResourceSystem
extends RefCounted
"""
Resource management system for Iron Charter (P-01).
Provisional M2 skeleton: not acceptance-tested. Do not treat as complete.
"""

var factions: Array = []


func _init(p_factions: Array = []) -> void:
	factions = p_factions


func get_faction_resources(_player_id: int) -> Array:
	var resources: Array = []
	for _faction_id in factions:
		resources.append({"capacity": 1, "available": 1})
	return resources


func refresh_all_resources() -> void:
	# TODO(M2): set available = capacity for all players.
	pass


func can_pay_generic_amount(_player_id: int, amount: int) -> bool:
	var resources: Array = get_faction_resources(_player_id)
	var total_available: int = 0
	for resource in resources:
		total_available += int(resource.get("available", 0))
	return total_available >= amount


func can_pay_pips(_player_id: int, pips: Dictionary) -> bool:
	for faction_id in pips:
		var required_amount: int = int(pips[faction_id])
		if required_amount > 0:
			# TODO(M2): check player's available resources for faction_id.
			pass
	return true


func process_card(faction_ids: Array, _choosing_player_id: int) -> void:
	if faction_ids.size() == 1:
		# TODO(M2): increase capacity for that faction.
		pass
	elif faction_ids.size() == 2:
		# TODO(M2): player chooses one faction when processing.
		pass
