class_name MatchSetup
extends RefCounted
## Builds validated engine match configs from content definitions and decklists.


static func resolve_format_def(
	deck_def: Dictionary, content: Dictionary, fallback_format_def: Dictionary
) -> Dictionary:
	var format_id := str(deck_def.get("format", ""))
	if format_id == "":
		return fallback_format_def
	var formats = content.get("formats", {})
	if formats is Dictionary and (formats as Dictionary).has(format_id):
		var format_def = (formats as Dictionary)[format_id]
		if format_def is Dictionary:
			return format_def
	if str(fallback_format_def.get("id", "")) == format_id:
		return fallback_format_def
	return {}


static func is_reset_format(format_def: Dictionary) -> bool:
	if format_def.is_empty():
		return false
	var tags = format_def.get("tags", [])
	if tags is Array and (tags as Array).has("reset"):
		return true
	var format_id := str(format_def.get("id", ""))
	return format_id.ends_with("_reset")


## RESET-17A/17A format config consumption: starting_life and second-player
## initiative fields from reset formats (legacy formats keep their legacy rules).
static func format_match_rules(format_def: Dictionary) -> Dictionary:
	var starting_life := int(format_def.get("starting_life", 30))
	if is_reset_format(format_def):
		return {
			"rules_mode": "reset",
			"starting_life": int(format_def.get("starting_life", 24)),
			"opening_hand": clampi(int(format_def.get("opening_hand", 6)), 0, 20),
			"second_player_bonus_capacity_turns":
			clampi(int(format_def.get("second_player_bonus_capacity_turns", 2)), 0, 2),
			"second_player_first_turn_extra_draw":
			clampi(int(format_def.get("second_player_first_turn_extra_draw", 0)), 0, 1),
		}
	var legacy_rules := {"starting_life": starting_life}
	if format_def.has("opening_hand"):
		legacy_rules["opening_hand"] = clampi(int(format_def.get("opening_hand", 5)), 0, 20)
	return legacy_rules


static func build_player(entry: Dictionary, content: Dictionary, format_def: Dictionary, seat: int = 0) -> Dictionary:
	var raw_deck = entry.get("deck_def", null)
	if not (raw_deck is Dictionary):
		return {"ok": false, "error": "MISSING_DECK", "seat": seat}
	var deck_def: Dictionary = (raw_deck as Dictionary).duplicate(true)
	if entry.has("leader") and entry.get("leader") != null:
		deck_def["leader"] = str(entry.get("leader"))
	if entry.has("doctrine") and entry.get("doctrine") != null:
		deck_def["doctrine"] = str(entry.get("doctrine"))
	if entry.has("secondary_faction"):
		var sec = entry.get("secondary_faction")
		deck_def["secondary_faction"] = null if sec == null or str(sec) == "" else str(sec)
	var resolved_format := resolve_format_def(deck_def, content, format_def)
	if resolved_format.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT", "seat": seat}
	var validation := DeckValidation.validate_deck(deck_def, content, resolved_format)
	if not validation.get("ok", false):
		return {"ok": false, "error": str(validation.get("error", "INVALID_DECK")), "seat": seat}
	var cards_by_id: Dictionary = content.get("cards_by_id", {})
	var leaders_by_id: Dictionary = content.get("leaders_by_id", {})
	var doctrines_by_id: Dictionary = content.get("doctrines_by_id", {})
	var keywords_by_id: Dictionary = content.get("keywords_by_id", {})
	var leader_def: Dictionary = leaders_by_id.get(str(deck_def.get("leader", "")), {})
	var doctrine_def: Dictionary = doctrines_by_id.get(str(deck_def.get("doctrine", "")), {})
	var player := {
		"name": str(entry.get("name", "Player %d" % (seat + 1))),
		"team": str(entry.get("team", "")),
		"primary_faction": str(deck_def.get("primary_faction", "")),
		"secondary_faction": deck_def.get("secondary_faction", null),
		"life": int(resolved_format.get("starting_life", 30)),
		"deck_config": ContentRuntime.deck_def_to_runtime_deck_config(deck_def, cards_by_id, keywords_by_id),
		"leader_config": ContentRuntime.leader_def_to_runtime(leader_def, keywords_by_id),
		"doctrine_id": str(deck_def.get("doctrine", "")),
		"doctrine_config": ContentRuntime.doctrine_def_to_runtime(doctrine_def),
	}
	return {"ok": true, "error": "", "player": player, "deck_def": deck_def, "format_def": resolved_format}


static func build_match_config(entries: Array, content: Dictionary, options: Dictionary = {}) -> Dictionary:
	if entries.size() < 2 or entries.size() > 6:
		return {"ok": false, "error": "INVALID_PLAYER_COUNT"}
	var format_def: Dictionary = content.get("format", {}) if content.get("format", {}) is Dictionary else {}
	var players: Array = []
	var match_format: Dictionary = format_def
	for i in range(entries.size()):
		if not (entries[i] is Dictionary):
			return {"ok": false, "error": "INVALID_SEAT_ENTRY", "seat": i}
		var built := build_player(entries[i], content, format_def, i)
		if not built.get("ok", false):
			return built
		if i == 0 and built.get("format_def", null) is Dictionary:
			match_format = built.get("format_def", {})
		players.append(built.get("player", {}))
	var config := {
		"match_id": str(options.get("match_id", "match")),
		"seed": int(options.get("seed", 0)),
		"players": players,
		"token_defs": ContentRuntime.token_defs_to_runtime(content.get("tokens", [])),
		"content_hash": str(content.get("content_hash", "")),
	}
	for key in format_match_rules(match_format).keys():
		config[str(key)] = format_match_rules(match_format)[key]
	if options.has("first_player_seat"):
		config["first_player_seat"] = int(options.get("first_player_seat"))
	if bool(options.get("random_first_player", false)):
		config["random_first_player"] = true
	var config_validation: Dictionary = MatchConfig.validate(config)
	if not config_validation.get("ok", false):
		return {"ok": false, "error": str(config_validation.get("error", "INVALID_CONFIG"))}
	return {"ok": true, "error": "", "config": config}
