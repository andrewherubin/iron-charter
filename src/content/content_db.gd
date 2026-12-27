class_name ContentDB
extends RefCounted
## Read-only loader for schema-valid Generation content, formats, and decks.
## Godot's JSON parser is used; Python schema validation remains the CI content gate.

const FORMAT_IDS: Array[String] = ["standard", "solo_starter"]


static func load_content(generation_id: String = "gen-01") -> Dictionary:
	var base := "res://data/generations/%s/" % generation_id
	var generation = _load_json(base + "generation.json")
	var factions = _load_json(base + "factions.json")
	var leaders = _load_json(base + "leaders.json")
	var doctrines = _load_json(base + "doctrines.json")
	var keywords = _load_json(base + "keywords.json")
	var tiers = _load_json(base + "tiers.json")
	var tokens = _load_json(base + "tokens.json")
	var cards = _load_json(base + "cards/cards.json")
	var formats: Dictionary = {}
	for format_id in _format_ids():
		var loaded_format = load_format(format_id)
		if not (loaded_format is Dictionary) or str((loaded_format as Dictionary).get("id", "")) != format_id:
			return {"ok": false, "error": "CONTENT_LOAD_FAILED"}
		formats[format_id] = loaded_format
	var format = formats.get("standard", {})
	if (
		not (generation is Dictionary)
		or not (factions is Array)
		or not (leaders is Array)
		or not (doctrines is Array)
		or not (keywords is Array)
		or not (tiers is Array)
		or not (tokens is Array)
		or not (cards is Array)
		or not (format is Dictionary)
	):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED"}
	return {
		"ok": true,
		"error": "",
		"generation": generation,
		"factions": factions,
		"leaders": leaders,
		"doctrines": doctrines,
		"keywords": keywords,
		"tiers": tiers,
		"tokens": tokens,
		"cards": cards,
		"format": format,
		"formats": formats,
		"cards_by_id": _by_id(cards),
		"leaders_by_id": _by_id(leaders),
		"doctrines_by_id": _by_id(doctrines),
		"keywords_by_id": _by_id(keywords),
		"tiers_by_id": _by_id(tiers),
		"tokens_by_id": _by_id(tokens),
	}


static func _format_ids() -> Array[String]:
	var ids: Array[String] = []
	for format_id in FORMAT_IDS:
		ids.append(format_id)
	var dir := DirAccess.open("res://data/formats")
	if dir != null:
		for file_name in dir.get_files():
			if not file_name.ends_with(".json"):
				continue
			var format_id := file_name.get_basename()
			if not ids.has(format_id):
				ids.append(format_id)
	ids.sort()
	return ids


static func load_format(format_id: String) -> Variant:
	return _load_json("res://data/formats/%s.json" % format_id)


static func load_starter_deck(faction_id: String) -> Variant:
	return _load_json("res://data/decks/%s_starter.json" % faction_id)


static func load_standard_deck(faction_id: String) -> Variant:
	return _load_json("res://data/decks/%s_standard.json" % faction_id)


static func load_deck_file(deck_path: String) -> Variant:
	return _load_json(deck_path)


static func _load_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	return JSON.parse_string(text)


static func _by_id(items: Array) -> Dictionary:
	var out: Dictionary = {}
	for item in items:
		if item is Dictionary:
			out[str(item.get("id", ""))] = item
	return out
