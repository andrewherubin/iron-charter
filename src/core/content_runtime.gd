class_name ContentRuntime
extends RefCounted
## Adapter from schema-valid content definitions to engine runtime configs.
## Keeps the closed ability/effect vocabulary data-driven: static, triggered, and
## activated abilities map into runtime ability dictionaries consumed by GameEngine.


static func expand_keyword_ability(keyword_def: Dictionary, amount: int) -> Dictionary:
	var template = keyword_def.get("ability_template", {})
	if not (template is Dictionary):
		return {}
	var expanded = _substitute_amount(template, amount)
	return expanded if expanded is Dictionary else {}


static func _substitute_amount(value: Variant, amount: int) -> Variant:
	if value is String:
		var text := str(value)
		if text == "{amount}":
			return amount
		return text.replace("{amount}", str(amount))
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(_substitute_amount(item, amount))
		return out
	if value is Dictionary:
		var out_dict: Dictionary = {}
		for key in value.keys():
			out_dict[key] = _substitute_amount(value[key], amount)
		return out_dict
	return value


static func _keyword_raw_abilities(def: Dictionary, keywords_by_id: Dictionary) -> Array:
	var out: Array = []
	var refs = def.get("keywords", [])
	if not (refs is Array):
		return out
	for ref in refs:
		if not (ref is Dictionary):
			continue
		var ref_dict: Dictionary = ref
		var keyword_id := str(ref_dict.get("id", ""))
		var keyword_def = keywords_by_id.get(keyword_id, null)
		if not (keyword_def is Dictionary):
			continue
		var amount := int(ref_dict.get("amount", 1))
		if amount < 1:
			amount = 1
		var expanded := expand_keyword_ability(keyword_def, amount)
		if not expanded.is_empty():
			out.append(expanded)
	return out


static func definition_abilities(def: Dictionary, keywords_by_id: Dictionary = {}) -> Array:
	var out: Array = _keyword_raw_abilities(def, keywords_by_id)
	var abilities = def.get("abilities", [])
	if abilities is Array:
		for ability in abilities:
			if ability is Dictionary:
				out.append(ability)
	return out


static func _keyword_abilities(def: Dictionary, keywords_by_id: Dictionary) -> Array:
	var out: Array = []
	for raw_ability in _keyword_raw_abilities(def, keywords_by_id):
		out.append(_map_ability(raw_ability))
	return out


static func card_def_to_runtime(def: Dictionary, keywords_by_id: Dictionary = {}) -> Dictionary:
	var kind := str(def.get("type", ""))
	var out := {
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"kind": kind,
		"factions": (def.get("factions", []) as Array).duplicate(),
		"cost": _cost(def.get("cost", {})),
		"effects": [],
		"trigger": "",
		"condition": "",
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
		out["condition"] = (str(op_ability.get("condition", "")) if op_ability.get("condition", null) != null else "")
		out["effects"] = _effects(op_ability.get("effects", [])) if not op_ability.is_empty() else []
	else:
		var runtime_abilities := _keyword_abilities(def, keywords_by_id)
		for ab in abilities:
			if ab is Dictionary:
				runtime_abilities.append(_map_ability(ab))
		out["abilities"] = runtime_abilities
	return out


static func leader_def_to_runtime(def: Dictionary, keywords_by_id: Dictionary = {}) -> Dictionary:
	var stats: Dictionary = def.get("stats", {}) if def.get("stats", {}) is Dictionary else {}
	var faction := str(def.get("faction", ""))
	var abilities: Array = def.get("abilities", [])
	var runtime_abilities := _keyword_abilities(def, keywords_by_id)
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


static func token_def_to_runtime(def: Dictionary) -> Dictionary:
	var factions: Array = []
	for faction in def.get("factions", []):
		factions.append(str(faction))
	var abilities: Array = []
	for ab in def.get("abilities", []):
		if ab is Dictionary:
			abilities.append(_map_ability(ab))
	return {
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", def.get("id", ""))),
		"kind": "unit",
		"factions": factions,
		"cost": {"generic": 0, "pips": {}},
		"power": int(def.get("power", 0)),
		"toughness": int(def.get("toughness", 1)),
		"abilities": abilities,
		"effects": [],
		"trigger": "",
		"may": false,
		"is_token": true,
	}


static func token_defs_to_runtime(tokens_raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (tokens_raw is Array):
		return out
	for raw in tokens_raw:
		if raw is Dictionary:
			var def: Dictionary = raw
			var token_id := str(def.get("id", ""))
			if token_id != "":
				out[token_id] = token_def_to_runtime(def)
	return out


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


static func deck_def_to_runtime_deck_config(
	deck_def: Dictionary, cards_by_id: Dictionary, keywords_by_id: Dictionary = {}
) -> Array:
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
			out.append(card_def_to_runtime(def, keywords_by_id))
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
	var mapped := {
		"kind": str(ab.get("kind", "")),
		"name": str(ab.get("name", "")),
		"trigger": trigger,
		"condition": str(ab.get("condition", "")) if ab.get("condition", null) != null else "",
		"cost": cost,
		"effects": _effects(ab.get("effects", [])),
		"once_per_turn": bool(ab.get("once_per_turn", false)),
		"timing": timing,
	}
	# Default battlefield source abilities omit the key so existing runtime state
	# (and golden replay hashes) stays byte-for-byte unchanged.
	var raw_source_zone = ab.get("source_zone", null)
	if raw_source_zone != null:
		var source_zone := str(raw_source_zone)
		if source_zone != "" and source_zone != "battlefield":
			mapped["source_zone"] = source_zone
	return mapped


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
