class_name UiSetupView
extends RefCounted
## Match setup helpers for the GUI (no rules). Builds validated configs via content/MatchSetup.

const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const RngScript = preload("res://src/core/rng.gd")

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


static func parse_seed(text: String) -> Dictionary:
	var cleaned := text.strip_edges()
	if cleaned == "":
		return {"ok": false, "seed": 1, "error": "Enter a seed (whole number 0-2147483647)."}
	if not cleaned.is_valid_int():
		return {"ok": false, "seed": 1, "error": "Seed must be a whole number (0-2147483647)."}
	var value := int(cleaned)
	if value < 0 or value > 2147483647:
		return {"ok": false, "seed": 1, "error": "Seed must be between 0 and 2147483647."}
	return {"ok": true, "seed": value, "error": ""}


static func leader_preview(leader_def: Dictionary) -> String:
	if leader_def.is_empty():
		return ""
	var header_parts: Array[String] = []
	var stats = leader_def.get("stats", {})
	if stats is Dictionary and not (stats as Dictionary).is_empty():
		(
			header_parts
			. append(
				(
					"P/T %d/%d"
					% [
						int(round(float((stats as Dictionary).get("power", 0)))),
						int(round(float((stats as Dictionary).get("toughness", 0)))),
					]
				)
			)
		)
	var cost := UiPresenter.friendly_cost(leader_def.get("cost", {}))
	if cost != "":
		header_parts.append("Cost: %s" % cost)
	var lines: Array[String] = []
	if not header_parts.is_empty():
		lines.append(" · ".join(header_parts))
	var rules := str(leader_def.get("rules_text", "")).strip_edges()
	if rules != "":
		lines.append(rules)
	else:
		var names: Array[String] = []
		var abilities = leader_def.get("abilities", [])
		if abilities is Array:
			for ability in abilities:
				if ability is Dictionary and str((ability as Dictionary).get("name", "")) != "":
					names.append(str((ability as Dictionary).get("name", "")))
		if not names.is_empty():
			lines.append(" · ".join(names))
	var flavor := str(leader_def.get("flavor_text", "")).strip_edges()
	if flavor != "":
		lines.append("“%s”" % flavor)
	return "\n".join(lines)


static func doctrine_preview(doctrine_def: Dictionary) -> String:
	if doctrine_def.is_empty():
		return ""
	var lines: Array[String] = []
	var rules := str(doctrine_def.get("rules_text", "")).strip_edges()
	if rules != "":
		lines.append(rules)
	var raw_abilities = doctrine_def.get("abilities", null)
	if raw_abilities is Array and not (raw_abilities as Array).is_empty():
		for raw_ability in raw_abilities as Array:
			if not (raw_ability is Dictionary):
				continue
			var ability: Dictionary = raw_ability
			var ability_name := str(ability.get("name", "")).strip_edges()
			if ability_name == "":
				continue
			if str(ability.get("kind", "")) == "activated":
				lines.append("Activate: %s" % ability_name)
			else:
				lines.append("Passive: %s" % ability_name)
	else:
		var passive = doctrine_def.get("persistent_effect", {})
		if passive is Dictionary:
			var description := str((passive as Dictionary).get("description", "")).strip_edges()
			if description != "":
				lines.append("Passive: %s" % description)
		var activated = doctrine_def.get("activated_ability", {})
		if activated is Dictionary:
			var ability_name2 := str((activated as Dictionary).get("name", "")).strip_edges()
			if ability_name2 != "":
				lines.append("Activate: %s" % ability_name2)
	var flavor := str(doctrine_def.get("flavor_text", "")).strip_edges()
	if flavor != "":
		lines.append("“%s”" % flavor)
	return "\n".join(lines)


static func build_random_match_config(mode: String, content: Dictionary, rng_seed: int) -> Dictionary:
	if not bool(content.get("ok", false)):
		return {"ok": false, "error": str(content.get("error", "CONTENT_LOAD_FAILED")), "config": {}}
	var rng := RngScript.new(rng_seed)
	var deck_ids: Array[String] = ContentDBScript.list_deck_ids()
	var full_deck_ids: Array[String] = []
	for did in deck_ids:
		if did.ends_with("_starter"):
			continue
		full_deck_ids.append(did)
	if full_deck_ids.is_empty():
		return {"ok": false, "error": "NO_FULL_DECKS", "config": {}}
	var seat_count := 2
	if mode == "2v2":
		seat_count = 4
	var entries: Array = []
	for i in range(seat_count):
		var deck_id: String = full_deck_ids[rng.next_int(0, full_deck_ids.size() - 1)]
		var deck: Variant = ContentDBScript.load_deck_file("res://data/decks/%s.json" % deck_id)
		if not (deck is Dictionary):
			return {"ok": false, "error": "DECK_LOAD_FAILED", "config": {}}
		var deck_def: Dictionary = (deck as Dictionary).duplicate(true)
		var primary := str(deck_def.get("primary_faction", ""))
		var leaders: Array = []
		var doctrines: Array = []
		var raw_leaders = content.get("leaders", [])
		var raw_doctrines = content.get("doctrines", [])
		if raw_leaders is Array:
			for l in raw_leaders:
				if l is Dictionary and str((l as Dictionary).get("faction", "")) == primary:
					leaders.append(l)
		if raw_doctrines is Array:
			for d in raw_doctrines:
				if d is Dictionary and str((d as Dictionary).get("faction", "")) == primary:
					doctrines.append(d)
		var leader_id := ""
		var doctrine_id := ""
		if not leaders.is_empty():
			leader_id = str((leaders[rng.next_int(0, leaders.size() - 1)] as Dictionary).get("id", ""))
		if not doctrines.is_empty():
			doctrine_id = str((doctrines[rng.next_int(0, doctrines.size() - 1)] as Dictionary).get("id", ""))
		var team := ""
		if mode == "2v2":
			if i < 2:
				team = "A"
			else:
				team = "B"
		var entry := {
			"name": "Player %d" % (i + 1),
			"deck_def": deck_def,
			"leader": leader_id,
			"doctrine": doctrine_id,
			"primary_faction": primary,
			"team": team,
		}
		entries.append(entry)
	var options := {"match_id": "playtest_%d" % rng_seed, "seed": rng_seed}
	if mode == "2v2":
		options["random_first_player"] = true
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
