class_name ContentDB
extends RefCounted
## Read-only loader for schema-valid Generation content and starter decks.
## Godot's JSON parser is used; Python schema validation remains the CI content gate.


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
	var format = _load_json("res://data/formats/standard.json")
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
		"cards_by_id": _by_id(cards),
		"leaders_by_id": _by_id(leaders),
		"doctrines_by_id": _by_id(doctrines),
		"keywords_by_id": _by_id(keywords),
		"tiers_by_id": _by_id(tiers),
		"tokens_by_id": _by_id(tokens),
	}


static func load_starter_deck(faction_id: String) -> Variant:
	return _load_json("res://data/decks/%s_starter.json" % faction_id)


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
