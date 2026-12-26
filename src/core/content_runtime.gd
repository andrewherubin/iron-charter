class_name ContentRuntime
extends RefCounted
## Adapter from schema-valid content definitions to engine runtime configs.
## Keeps the closed ability/effect vocabulary data-driven: static, triggered, and
## activated abilities map into runtime ability dictionaries consumed by GameEngine.


static func card_def_to_runtime(def: Dictionary) -> Dictionary:
	var kind := str(def.get("type", ""))
	var out := {
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"kind": kind,
		"factions": (def.get("factions", []) as Array).duplicate(),
		"cost": _cost(def.get("cost", {})),
		"effects": [],
		"trigger": "",
		"may": false,
		"abilities": [],
	}
	var stats = def.get("stats", null)
	if stats is Dictionary:
		out["power"] = int(stats.get("power", 0))
		out["toughness"] = int(stats.get("toughness", 1))
	var abilities: Array = def.get("abilities", [])
	if kind == "directive":
		out["effects"] = _first_ability_effects(abilities)
	elif kind == "operation":
		var op_ability := _first_triggered_ability(abilities)
		out["trigger"] = str(op_ability.get("trigger", "")) if not op_ability.is_empty() else ""
		out["effects"] = _effects(op_ability.get("effects", [])) if not op_ability.is_empty() else []
	else:
		var runtime_abilities: Array = []
		for ab in abilities:
			if ab is Dictionary:
				runtime_abilities.append(_map_ability(ab))
		out["abilities"] = runtime_abilities
	return out


static func leader_def_to_runtime(def: Dictionary) -> Dictionary:
	var stats: Dictionary = def.get("stats", {}) if def.get("stats", {}) is Dictionary else {}
	var faction := str(def.get("faction", ""))
	var abilities: Array = def.get("abilities", [])
	var runtime_abilities: Array = []
	for ab in abilities:
		if ab is Dictionary:
			runtime_abilities.append(_map_ability(ab))
	return {
		"id": str(def.get("id", "")),
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"kind": "leader",
		"factions": [faction],
		"faction": faction,
		"cost": _cost(def.get("cost", {})),
		"power": int(stats.get("power", 0)),
		"toughness": int(stats.get("toughness", 1)),
		"abilities": runtime_abilities,
		"effects": [],
		"trigger": "",
		"may": false,
	}


static func doctrine_def_to_runtime(def: Dictionary) -> Dictionary:
	var aa: Dictionary = def.get("activated_ability", {}) if def.get("activated_ability", {}) is Dictionary else {}
	var pe: Dictionary = def.get("persistent_effect", {}) if def.get("persistent_effect", {}) is Dictionary else {}
	return {
		"id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"faction": str(def.get("faction", "")),
		"cost": _cost(aa.get("cost", {})),
		"effects": _effects(aa.get("effects", [])),
		"persistent_effects": _effects(pe.get("effects", [])),
		"timing": str(aa.get("timing", "development")),
		"text": str(def.get("rules_text", "")),
	}


static func deck_def_to_runtime_deck_config(deck_def: Dictionary, cards_by_id: Dictionary) -> Array:
	var out: Array = []
	for entry in deck_def.get("cards", []):
		if not (entry is Dictionary):
			continue
		var cid := str(entry.get("card", ""))
		var count := int(entry.get("count", 0))
		var def = cards_by_id.get(cid, null)
		if not (def is Dictionary):
			continue
		for _i in range(count):
			out.append(card_def_to_runtime(def))
	return out


static func _first_ability_effects(abilities: Array) -> Array:
	for ab in abilities:
		if ab is Dictionary:
			return _effects(ab.get("effects", []))
	return []


static func _first_triggered_ability(abilities: Array) -> Dictionary:
	for ab in abilities:
		if ab is Dictionary and str(ab.get("kind", "")) == "triggered":
			return ab
	return {}


static func _map_ability(ab: Dictionary) -> Dictionary:
	var cost: Dictionary = {}
	if ab.get("cost", null) is Dictionary:
		cost = _cost(ab.get("cost", {}))
	var trigger := ""
	if ab.get("trigger", null) != null:
		trigger = str(ab.get("trigger", ""))
	var timing := ""
	if ab.get("timing", null) != null:
		timing = str(ab.get("timing", ""))
	return {
		"kind": str(ab.get("kind", "")),
		"name": str(ab.get("name", "")),
		"trigger": trigger,
		"condition": str(ab.get("condition", "")) if ab.get("condition", null) != null else "",
		"cost": cost,
		"effects": _effects(ab.get("effects", [])),
		"once_per_turn": bool(ab.get("once_per_turn", false)),
		"timing": timing,
	}


static func _cost(raw) -> Dictionary:
	if not (raw is Dictionary):
		return {"generic": 0, "pips": {}}
	var pips: Dictionary = {}
	var raw_pips = raw.get("pips", {})
	if raw_pips is Dictionary:
		for k in raw_pips.keys():
			pips[str(k)] = int(raw_pips[k])
	return {"generic": int(raw.get("generic", 0)), "pips": pips}


static func _effects(raw) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for e in raw:
		if e is Dictionary:
			out.append(e.duplicate(true))
	return out
