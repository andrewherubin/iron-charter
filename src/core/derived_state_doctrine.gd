extends RefCounted
## Shared static-aura condition evaluation and the Doctrine static layer.
## Kept separate from DerivedState to stay within source-size lint limits and
## to make conditional static evaluation reusable for any persistent source.


static func condition_passes(state, controller: int, source: Dictionary, condition: Variant) -> bool:
	if condition == null:
		return true
	if condition is String and str(condition) == "":
		return true
	var context := {
		"source_instance_id": int(source.get("instance_id", -1)),
		"source": source,
	}
	return ExpressionEvaluator.evaluate_condition(state, controller, condition, context)


static func apply_doctrine_auras(state, ids: Array, power_by_id: Dictionary, toughness_by_id: Dictionary) -> void:
	for raw_seat in range(state.players.size()):
		var seat := int(raw_seat)
		var player: Dictionary = state.players[seat]
		if player.is_empty() or not state.is_player_alive(seat):
			continue
		var raw_doctrine = player.get("doctrine", {})
		if not (raw_doctrine is Dictionary):
			continue
		var raw_config = (raw_doctrine as Dictionary).get("config", {})
		if not (raw_config is Dictionary):
			continue
		var source := _doctrine_source(player, raw_doctrine, seat)
		var static_abilities: Array = []
		var config_abilities = (raw_config as Dictionary).get("abilities", [])
		if config_abilities is Array:
			for raw_ab in config_abilities as Array:
				if raw_ab is Dictionary and str((raw_ab as Dictionary).get("kind", "")) == "static":
					static_abilities.append(raw_ab)
		if not static_abilities.is_empty():
			_apply_static_abilities(state, seat, source, static_abilities, ids, power_by_id, toughness_by_id)
		else:
			# Legacy flattened configs use persistent_effects without an abilities array.
			var raw_persistent = (raw_config as Dictionary).get("persistent_effects", [])
			if raw_persistent is Dictionary:
				raw_persistent = (raw_persistent as Dictionary).get("effects", [])
			if not (raw_persistent is Array):
				continue
			for raw_eff in raw_persistent:
				if not (raw_eff is Dictionary) or str((raw_eff as Dictionary).get("op", "")) != "modify_stats":
					continue
				_apply_doctrine_stat_effect(
					state, seat, source, raw_eff as Dictionary, ids, power_by_id, toughness_by_id
				)


static func _doctrine_source(player: Dictionary, raw_doctrine: Dictionary, seat: int) -> Dictionary:
	return {
		"instance_id": -2 - seat,
		"controller_seat": seat,
		"owner_seat": seat,
		"kind": "doctrine",
		"zone": "doctrine",
		"card_id": str(raw_doctrine.get("id", "")),
		"factions": [str(player.get("primary_faction", ""))],
		"power": 0,
		"toughness": 0,
	}


static func _apply_static_abilities(
	state,
	seat: int,
	source: Dictionary,
	static_abilities: Array,
	ids: Array,
	power_by_id: Dictionary,
	toughness_by_id: Dictionary
) -> void:
	for raw_ab in static_abilities:
		var static_ab: Dictionary = raw_ab
		if not condition_passes(state, seat, source, static_ab.get("condition", null)):
			continue
		for raw_eff in static_ab.get("effects", []):
			if not (raw_eff is Dictionary) or str((raw_eff as Dictionary).get("op", "")) != "modify_stats":
				continue
			var eff: Dictionary = raw_eff
			if not condition_passes(state, seat, source, eff.get("condition", null)):
				continue
			_apply_doctrine_stat_effect(state, seat, source, eff, ids, power_by_id, toughness_by_id)


static func _apply_doctrine_stat_effect(
	state,
	seat: int,
	source: Dictionary,
	effect: Dictionary,
	ids: Array,
	power_by_id: Dictionary,
	toughness_by_id: Dictionary
) -> void:
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "friendly_unit"))
	if scope not in ["friendly_unit", "friendly_leader"]:
		return
	var restrictions: Array = target_spec.get("restrictions", [])
	for tid in ids:
		var target: Dictionary = state.card_instances[str(tid)]
		if str(target.get("zone", "")) != "battlefield":
			continue
		if not scope_matches_static(state, seat, source, target, scope, restrictions):
			continue
		power_by_id[tid] = int(power_by_id[tid]) + int(effect.get("power", 0))
		toughness_by_id[tid] = int(toughness_by_id[tid]) + int(effect.get("toughness", 0))


static func scope_matches_static(
	state, controller: int, source: Dictionary, target: Dictionary, scope: String, restrictions: Array = []
) -> bool:
	var selector := SelectorResolver.selector_from_legacy_scope(scope, restrictions, {})
	var context := {"source_instance_id": int(source.get("instance_id", -2))}
	return SelectorResolver.matches_card_selector(state, controller, target, selector, context)
