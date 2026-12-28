extends RefCounted
## Scenario probe snapshot, delta, and measured-signal helpers.

const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const PLAYER_SEAT := 0
const OPPONENT_SEAT := 1


static func snapshot(engine) -> Dictionary:
	var own: Dictionary = engine.state.get_player(PLAYER_SEAT)
	var opp: Dictionary = engine.state.get_player(OPPONENT_SEAT)
	return {
		"own_life": int(own.get("life", 0)),
		"opp_life": int(opp.get("life", 0)),
		"own_shield": int(own.get("shield", 0)),
		"opp_shield": int(opp.get("shield", 0)),
		"own_ward": DerivedState.get_player_counter(own, "ward"),
		"opp_ward": DerivedState.get_player_counter(opp, "ward"),
		"own_debt": DerivedState.get_player_counter(own, "debt"),
		"opp_debt": DerivedState.get_player_counter(opp, "debt"),
		"own_command": DerivedState.get_player_counter(own, "command"),
		"opp_command": DerivedState.get_player_counter(opp, "command"),
		"own_leverage": DerivedState.get_player_counter(own, "leverage"),
		"opp_leverage": DerivedState.get_player_counter(opp, "leverage"),
		"own_hand": zone_size(own, "hand"),
		"own_deck": zone_size(own, "deck"),
		"opp_hand": zone_size(opp, "hand"),
		"own_capacity": total_capacity(own),
		"opp_capacity": total_capacity(opp),
		"own_generic_capacity": resource_capacity(own, "generic"),
		"opp_generic_capacity": resource_capacity(opp, "generic"),
		"own_processed": zone_size(own, "processing_zone"),
		"own_graveyard": zone_size(own, "graveyard"),
		"opp_graveyard": zone_size(opp, "graveyard"),
		"own_exile": zone_size(own, "exile"),
		"opp_exile": zone_size(opp, "exile"),
		"own_operation_zone": zone_size(own, "operation_zone"),
		"own_units": units_count(engine, own),
		"opp_units": units_count(engine, opp),
		"own_unit_power": units_stat_total(engine, own, "power"),
		"own_unit_toughness": units_stat_total(engine, own, "toughness"),
		"opp_unit_power": units_stat_total(engine, opp, "power"),
		"opp_unit_toughness": units_stat_total(engine, opp, "toughness"),
		"own_permanents": zone_size(own, "battlefield"),
		"opp_permanents": zone_size(opp, "battlefield"),
	}


static func delta(before: Dictionary, after: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in after.keys():
		out["%s_delta" % str(key)] = int(after[key]) - int(before.get(key, 0))
	return out


static func zone_size(player: Dictionary, zone_name: String) -> int:
	var zone = player.get("zones", {}).get(zone_name, [])
	return (zone as Array).size() if zone is Array else 0


static func resource_capacity(player: Dictionary, resource_id: String) -> int:
	var resources = player.get("resources", {})
	if resources is Dictionary:
		var r = (resources as Dictionary).get(resource_id, {})
		if r is Dictionary:
			return int((r as Dictionary).get("capacity", 0))
	return 0


static func total_capacity(player: Dictionary) -> int:
	var total := 0
	var resources = player.get("resources", {})
	if resources is Dictionary:
		for fid in (resources as Dictionary).keys():
			var r = (resources as Dictionary)[fid]
			if r is Dictionary:
				total += int((r as Dictionary).get("capacity", 0))
	return total


static func units_count(engine, player: Dictionary) -> int:
	var count := 0
	for raw_id in player.get("zones", {}).get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("kind", "")) in ["unit", "leader"]:
			count += 1
	return count


static func units_stat_total(engine, player: Dictionary, stat_key: String) -> int:
	var total := 0
	for raw_id in player.get("zones", {}).get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("kind", "")) in ["unit", "leader"]:
			total += int(card.get(stat_key, 0))
	return total


static func has_probe_signal(deltas: Dictionary, counters: Dictionary) -> bool:
	for key in BalanceMetricsScript.COUNTER_KEYS:
		if int(counters.get(key, 0)) > 0:
			return true
	for delta_key in [
		"own_life_delta",
		"opp_life_delta",
		"own_shield_delta",
		"opp_shield_delta",
		"own_ward_delta",
		"opp_ward_delta",
		"own_debt_delta",
		"opp_debt_delta",
		"own_command_delta",
		"opp_command_delta",
		"own_leverage_delta",
		"opp_leverage_delta",
		"own_graveyard_delta",
		"opp_graveyard_delta",
		"own_exile_delta",
		"opp_exile_delta",
		"own_capacity_delta",
		"opp_capacity_delta",
		"own_generic_capacity_delta",
		"opp_generic_capacity_delta",
		"own_processed_delta",
		"own_units_delta",
		"opp_units_delta",
		"own_unit_power_delta",
		"own_unit_toughness_delta",
		"opp_unit_power_delta",
		"opp_unit_toughness_delta",
		"opp_hand_delta",
		"own_hand_delta",
		"own_deck_delta",
		"opp_operation_zone_delta",
		"own_operation_zone_delta",
	]:
		if delta_key in deltas and int(deltas[delta_key]) != 0:
			return true
	return false
