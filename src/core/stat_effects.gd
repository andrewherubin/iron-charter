class_name StatEffects
extends RefCounted
## Continuous stat calculation for M2/M3 content.
## Effective power/toughness are recomputed from base stats, temporary modify_stats
## effects, and active static abilities ("while on battlefield" semantics).


static func ensure_base_stats(engine) -> void:
	for key in engine.state.card_instances.keys():
		var card: Dictionary = engine.state.card_instances[key]
		if not card.has("base_power"):
			card["base_power"] = int(card.get("power", 0))
		if not card.has("base_toughness"):
			card["base_toughness"] = int(card.get("toughness", 0))


static func recompute(engine) -> void:
	ensure_base_stats(engine)
	var state = engine.state
	var ids: Array[int] = []
	for key in state.card_instances.keys():
		ids.append(int(str(key)))
	ids.sort()
	var power_by_id: Dictionary = {}
	var toughness_by_id: Dictionary = {}
	for iid in ids:
		var card: Dictionary = state.card_instances[str(iid)]
		power_by_id[iid] = int(card.get("base_power", 0))
		toughness_by_id[iid] = int(card.get("base_toughness", 0))
	# Temporary modify_stats effects.
	for eff in state.temporary_effects:
		if not (eff is Dictionary) or str(eff.get("type", "")) != "modify_stats":
			continue
		var tid := int(eff.get("target_instance_id", -1))
		if not power_by_id.has(tid):
			continue
		power_by_id[tid] = int(power_by_id[tid]) + int(eff.get("power", 0))
		toughness_by_id[tid] = int(toughness_by_id[tid]) + int(eff.get("toughness", 0))
	# Static abilities of cards currently on the battlefield.
	for player in state.players:
		for raw_iid in player.get("zones", {}).get("battlefield", []):
			var src: Dictionary = state.card_instances.get(str(int(raw_iid)), {})
			if src.is_empty():
				continue
			var abilities: Array = src.get("abilities", [])
			for ab in abilities:
				if not (ab is Dictionary) or str(ab.get("kind", "")) != "static":
					continue
				for eff in ab.get("effects", []):
					if not (eff is Dictionary) or str(eff.get("op", "")) != "modify_stats":
						continue
					var target_spec: Dictionary = eff.get("target", {}) if eff.get("target", {}) is Dictionary else {}
					var scope := str(target_spec.get("scope", "self"))
					var restrictions: Array = target_spec.get("restrictions", [])
					var controller := int(src.get("controller_seat", -1))
					for tid in ids:
						var target: Dictionary = state.card_instances[str(tid)]
						if str(target.get("zone", "")) != "battlefield":
							continue
						if not scope_matches_static(state, controller, src, target, scope, restrictions):
							continue
						power_by_id[tid] = int(power_by_id[tid]) + int(eff.get("power", 0))
						toughness_by_id[tid] = int(toughness_by_id[tid]) + int(eff.get("toughness", 0))
	# Persistent Doctrine stat auras (for example, "friendly units get +1 power").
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
		var raw_persistent = (raw_config as Dictionary).get("persistent_effects", [])
		if raw_persistent is Dictionary:
			raw_persistent = (raw_persistent as Dictionary).get("effects", [])
		if not (raw_persistent is Array):
			continue
		var source := {"instance_id": -2 - seat, "controller_seat": seat}
		for raw_eff in raw_persistent:
			if not (raw_eff is Dictionary) or str((raw_eff as Dictionary).get("op", "")) != "modify_stats":
				continue
			var eff: Dictionary = raw_eff
			var target_spec: Dictionary = eff.get("target", {}) if eff.get("target", {}) is Dictionary else {}
			var scope := str(target_spec.get("scope", "friendly_unit"))
			if scope not in ["friendly_unit", "friendly_leader"]:
				continue
			var restrictions: Array = target_spec.get("restrictions", [])
			for tid in ids:
				var target: Dictionary = state.card_instances[str(tid)]
				if str(target.get("zone", "")) != "battlefield":
					continue
				if not scope_matches_static(state, seat, source, target, scope, restrictions):
					continue
				power_by_id[tid] = int(power_by_id[tid]) + int(eff.get("power", 0))
				toughness_by_id[tid] = int(toughness_by_id[tid]) + int(eff.get("toughness", 0))
	for iid in ids:
		var card: Dictionary = state.card_instances[str(iid)]
		card["power"] = int(power_by_id[iid])
		card["toughness"] = int(toughness_by_id[iid])


static func scope_matches_static(
	state, controller: int, source: Dictionary, target: Dictionary, scope: String, restrictions: Array = []
) -> bool:
	var target_controller := int(target.get("controller_seat", -1))
	var kind := str(target.get("kind", ""))
	var is_unit_like := kind == "unit" or kind == "leader"
	var is_infrastructure := kind == "infrastructure"
	var actor_team := str(state.get_player(controller).get("team", ""))
	var target_team := str(state.get_player(target_controller).get("team", ""))
	var is_opponent := (
		target_controller != controller and (actor_team == "" or target_team == "" or actor_team != target_team)
	)
	var matched := false
	match scope:
		"self":
			matched = int(target.get("instance_id", -1)) == int(source.get("instance_id", -2))
		"friendly_unit":
			matched = target_controller == controller and is_unit_like
		"friendly_leader":
			matched = target_controller == controller and kind == "leader"
		"opposing_unit":
			matched = is_opponent and is_unit_like
		"any_unit":
			matched = is_unit_like
		"friendly_infrastructure":
			matched = target_controller == controller and is_infrastructure
		"opposing_infrastructure":
			matched = is_opponent and is_infrastructure
		"any_infrastructure":
			matched = is_infrastructure
		"any_permanent":
			matched = is_unit_like or is_infrastructure
		"friendly_permanent":
			matched = target_controller == controller and (is_unit_like or is_infrastructure)
		_:
			matched = false
	if not matched:
		return false
	if restrictions.has("other") and int(target.get("instance_id", -1)) == int(source.get("instance_id", -2)):
		return false
	return true
