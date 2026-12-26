class_name UiSetupView
extends RefCounted
## Match setup helpers for the GUI (no rules). Builds validated configs via content/MatchSetup.

const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")

const FACTIONS: Array[String] = ["industry", "military", "commerce", "government", "underworld"]


static func load_content() -> Dictionary:
	return ContentDBScript.load_content("gen-01")


static func definitions_for_faction(items: Array, faction_id: String) -> Array:
	var out: Array = []
	for item in items:
		if item is Dictionary and str((item as Dictionary).get("faction", "")) == faction_id:
			out.append(item)
	return out


static func option_labels(items: Array) -> Array[String]:
	var labels: Array[String] = []
	for item in items:
		if item is Dictionary:
			var d: Dictionary = item
			labels.append(str(d.get("name", d.get("id", ""))))
	return labels


static func default_selection(options: Array, preferred_id: String) -> String:
	if preferred_id != "":
		for item in options:
			if item is Dictionary and str((item as Dictionary).get("id", "")) == preferred_id:
				return preferred_id
	if not options.is_empty() and options[0] is Dictionary:
		return str((options[0] as Dictionary).get("id", ""))
	return ""


static func starter_preferred_id(starter_deck: Variant, key: String) -> String:
	if starter_deck is Dictionary:
		return str((starter_deck as Dictionary).get(key, ""))
	return ""


static func make_seat_entry(
	display_name: String, starter_deck: Variant, faction_id: String, leader_id: String, doctrine_id: String
) -> Dictionary:
	if not (starter_deck is Dictionary):
		return {"ok": false, "error": "STARTER_DECK_MISSING"}
	var deck_def: Dictionary = (starter_deck as Dictionary).duplicate(true)
	var entry := {
		"name": display_name,
		"deck_def": deck_def,
		"leader": leader_id,
		"doctrine": doctrine_id,
		"primary_faction": faction_id,
	}
	return {"ok": true, "error": "", "entry": entry}


static func starter_defaults(faction_id: String) -> Dictionary:
	var deck: Variant = ContentDBScript.load_starter_deck(faction_id)
	return {
		"leader": starter_preferred_id(deck, "leader"),
		"doctrine": starter_preferred_id(deck, "doctrine"),
	}


static func seat_entry_for_selection(
	_content: Dictionary, display_name: String, faction_id: String, leader_id: String, doctrine_id: String
) -> Dictionary:
	var starter_deck: Variant = ContentDBScript.load_starter_deck(faction_id)
	return make_seat_entry(display_name, starter_deck, faction_id, leader_id, doctrine_id)


static func build_match_config(
	p1_result: Dictionary, p2_result: Dictionary, content: Dictionary, seed: int
) -> Dictionary:
	if not bool(content.get("ok", false)):
		return {"ok": false, "error": str(content.get("error", "CONTENT_LOAD_FAILED")), "config": {}}
	if not bool(p1_result.get("ok", false)):
		return {"ok": false, "error": str(p1_result.get("error", "INVALID_SEAT")), "seat": 0, "config": {}}
	if not bool(p2_result.get("ok", false)):
		return {"ok": false, "error": str(p2_result.get("error", "INVALID_SEAT")), "seat": 1, "config": {}}
	var entries: Array = [p1_result.get("entry", {}), p2_result.get("entry", {})]
	var options := {"match_id": "gui_%d" % seed, "seed": seed}
	var built: Dictionary = MatchSetupScript.build_match_config(entries, content, options)
	if not built.get("ok", false):
		var failure := {"ok": false, "error": str(built.get("error", "INVALID_CONFIG")), "config": {}}
		if built.has("seat"):
			failure["seat"] = int(built.get("seat", -1))
		return failure
	return {"ok": true, "error": "", "config": built.get("config", {})}


static func error_text(result: Dictionary) -> String:
	var err := str(result.get("error", "UNKNOWN"))
	if result.has("seat") and int(result.get("seat", -1)) >= 0:
		return "Match setup rejected (P%d): %s" % [int(result.get("seat", -1)) + 1, err]
	return "Match setup rejected: %s" % err
