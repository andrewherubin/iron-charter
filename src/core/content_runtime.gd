class_name ContentRuntime
extends RefCounted
## Minimal adapter from schema-valid content definitions to engine runtime card configs.
## Implementation choice (M2/M4 bridge): maps first matching ability to runtime trigger/effects/may.
## Not a full content compiler.


static func card_def_to_runtime(def: Dictionary) -> Dictionary:
	var out := {
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"kind": str(def.get("type", "")),
		"factions": (def.get("factions", []) as Array).duplicate(),
		"cost": _cost(def.get("cost", {})),
		"effects": [],
		"trigger": "",
		"may": false,
	}
	var stats = def.get("stats", null)
	if stats is Dictionary:
		out["power"] = int(stats.get("power", 0))
		out["toughness"] = int(stats.get("toughness", 1))
	var abilities: Array = def.get("abilities", [])
	for ab in abilities:
		if not (ab is Dictionary):
			continue
		var kind := str(ab.get("kind", ""))
		if kind == "triggered":
			out["trigger"] = str(ab.get("trigger", ""))
			out["may"] = false
			out["effects"] = _effects(ab.get("effects", []))
			break
		if kind == "activated" and str(def.get("type", "")) == "directive":
			out["effects"] = _effects(ab.get("effects", []))
			break
		if kind == "activated" and str(def.get("type", "")) == "operation":
			out["effects"] = _effects(ab.get("effects", []))
			break
	# Operations may encode trigger on triggered ability; also support may flag later.
	return out


static func leader_def_to_runtime(def: Dictionary) -> Dictionary:
	var stats: Dictionary = def.get("stats", {})
	return {
		"id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"faction": str(def.get("faction", "")),
		"cost": _cost(def.get("cost", {})),
		"power": int(stats.get("power", 0)),
		"toughness": int(stats.get("toughness", 1)),
		"effects": [],
	}


static func doctrine_def_to_runtime(def: Dictionary) -> Dictionary:
	var aa: Dictionary = def.get("activated_ability", {})
	return {
		"id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"faction": str(def.get("faction", "")),
		"cost": _cost(aa.get("cost", {})),
		"effects": _effects(aa.get("effects", [])),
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
