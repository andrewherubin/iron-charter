class_name SliceProxy
extends RefCounted
## TEST/DEV-ONLY RESET-31 vertical-slice proxy fixture.
## Loads the YAML-compiled dev bundle (`data/generations/gen-01/compiled/dev`)
## and injects clearly-labeled, in-memory proxy filler Units so a legal 40-card
## `standard_reset` deck can exercise all 20 RESET-30 slice entries in real
## matches and UI smoke. Proxy content/decks are never written to data/, never
## loaded by the live ContentDB path, and are NOT production content.

const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")

const SLICE_FACTIONS: Array[String] = ["government", "military", "industry", "commerce", "underworld"]
const PROXY_FORMAT_BASE_ID := "standard_reset"
const PROXY_FORMAT_ID := "slice_proxy_reset"
const FILLER_CARD_PREFIX := "slice_proxy_filler_"
const FILLER_TIER_TYPES := {"tier_1": 6, "tier_2": 3}
const DECK_SIZE := 40
const SLICE_COPIES := 8

static var _cached_content: Dictionary = {}


static func content() -> Dictionary:
	if not _cached_content.is_empty():
		return _cached_content.duplicate(true)
	var loaded: Dictionary = ContentDBScript.load_dev_content("gen-01")
	if not bool(loaded.get("ok", false)):
		return loaded
	var content: Dictionary = loaded
	var cards: Array = content.get("cards", [])
	var cards_by_id: Dictionary = content.get("cards_by_id", {})
	for filler in _filler_definitions():
		cards.append(filler)
		cards_by_id[str((filler as Dictionary).get("id", ""))] = filler
	content["cards"] = cards
	content["cards_by_id"] = cards_by_id
	var formats: Dictionary = content.get("formats", {})
	var base_format_raw = formats.get(PROXY_FORMAT_BASE_ID, {})
	if base_format_raw is Dictionary:
		var proxy_format: Dictionary = (base_format_raw as Dictionary).duplicate(true)
		proxy_format["id"] = PROXY_FORMAT_ID
		proxy_format["name"] = "Slice Proxy (RESET-31 dev/test only - not a production format)"
		proxy_format["status"] = "draft"
		proxy_format["tags"] = ["proxy", "fixture", "dev_only", "not_production", "reset", "gen01"]
		var proxy_deck: Dictionary = proxy_format.get("deck", {}) if proxy_format.get("deck", {}) is Dictionary else {}
		proxy_deck["max_copies"] = 8
		proxy_deck["tier_copy_limits"] = {"tier_1": 32, "tier_2": 16, "tier_3": 12}
		proxy_format["deck"] = proxy_deck
		formats[PROXY_FORMAT_ID] = proxy_format
		content["formats"] = formats
	content["content_hash"] = ContentRuntimeScript.content_hash(content)
	content["proxy_fixture"] = {
		"dev_only": true,
		"not_production": true,
		"work_package": "RESET-31",
		"purpose": "in-memory proxy format + filler Units for 40-card slice proxy decks",
		"proxy_format_id": PROXY_FORMAT_ID,
		"filler_prefix": FILLER_CARD_PREFIX,
	}
	_cached_content = content
	return _cached_content.duplicate(true)


static func dev_ui_enabled(args: PackedStringArray = OS.get_cmdline_user_args()) -> bool:
	return args.has("--slice-proxy")


static func is_proxy_card_id(card_id: String) -> bool:
	return card_id.begins_with(FILLER_CARD_PREFIX)


static func slice_entry_ids(content: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	var resolved: Dictionary = content if not content.is_empty() else content()
	for key in ["cards", "leaders", "doctrines"]:
		for raw in resolved.get(key, []):
			if raw is Dictionary:
				var entry_id := str((raw as Dictionary).get("id", ""))
				if not is_proxy_card_id(entry_id):
					out.append(entry_id)
	out.sort()
	return out


static func deck_def(faction: String, content: Dictionary = {}) -> Dictionary:
	var resolved: Dictionary = content if not content.is_empty() else content()
	var meta := _deck_meta(resolved, faction)
	if meta.is_empty():
		return {}
	var format_def: Dictionary = meta["format_def"]
	var fmt_deck: Dictionary = format_def.get("deck", {}) if format_def.get("deck", {}) is Dictionary else {}
	var ceilings: Dictionary = (
		fmt_deck.get("tier_copy_limits", {}) if fmt_deck.get("tier_copy_limits", {}) is Dictionary else {}
	)
	var unit_card: Dictionary = meta["unit_card"]
	var non_unit_card: Dictionary = meta["non_unit_card"]
	var deck_cards: Array = [
		{"card": str(unit_card.get("id", "")), "count": SLICE_COPIES},
		{"card": str(non_unit_card.get("id", "")), "count": SLICE_COPIES},
	]
	var tier_used := {"tier_1": 0, "tier_2": 0}
	var unit_tier := str(unit_card.get("tier", ""))
	var non_unit_tier := str(non_unit_card.get("tier", ""))
	if not tier_used.has(unit_tier) or not tier_used.has(non_unit_tier):
		return {}
	tier_used[unit_tier] = int(tier_used[unit_tier]) + SLICE_COPIES
	tier_used[non_unit_tier] = int(tier_used[non_unit_tier]) + SLICE_COPIES
	var remaining := DECK_SIZE - SLICE_COPIES * 2
	var tier_1_room := maxi(0, int(ceilings.get("tier_1", 24)) - int(tier_used["tier_1"]))
	var tier_2_room := maxi(0, int(ceilings.get("tier_2", 16)) - int(tier_used["tier_2"]))
	var fill_tier_1 := mini(tier_1_room, remaining)
	var fill_tier_2 := remaining - fill_tier_1
	if fill_tier_2 > tier_2_room or fill_tier_1 < 0 or fill_tier_2 < 0:
		return {}
	var filler_ids: Array[String] = []
	for pair in [["tier_1", fill_tier_1], ["tier_2", fill_tier_2]]:
		var tier_id := str((pair as Array)[0])
		var total := int((pair as Array)[1])
		var type_count := int(ceil(float(total) / 4.0))
		if type_count > 0 and not _ensure_filler_types(resolved, faction, tier_id, type_count):
			return {}
		var left := total
		for idx in range(type_count):
			var copies := mini(4, left)
			if copies <= 0:
				break
			var filler_id := _filler_id(faction, tier_id, idx)
			deck_cards.append({"card": filler_id, "count": copies})
			filler_ids.append(filler_id)
			left -= copies
		if left != 0:
			return {}
	return {
		"schema_version": 1,
		"name": "RESET-31 Slice Proxy Deck - %s (dev/test only)" % faction.capitalize(),
		"generation": "gen-01",
		"format": PROXY_FORMAT_ID,
		"primary_faction": faction,
		"secondary_faction": null,
		"leader": str(meta["leader_id"]),
		"doctrine": str(meta["doctrine_id"]),
		"cards": deck_cards,
		"tags": ["fixture", "slice_proxy", "dev_only", "not_production", "reset"],
		"proxy_fixture":
		{
			"dev_only": true,
			"not_production": true,
			"work_package": "RESET-31",
			"filler_cards": filler_ids,
		},
	}


static func seat_entry(
	faction: String, name: String, leader_id: String = "", doctrine_id: String = "", content: Dictionary = {}
) -> Dictionary:
	var resolved: Dictionary = content if not content.is_empty() else content()
	var deck := deck_def(faction, resolved)
	if deck.is_empty():
		return {"ok": false, "error": "SLICE_PROXY_DECK_FAILED", "entry": {}}
	if leader_id != "":
		deck["leader"] = leader_id
	if doctrine_id != "":
		deck["doctrine"] = doctrine_id
	return {"ok": true, "error": "", "entry": {"name": name, "deck_def": deck}}


static func build_match_config(
	seat_specs: Array, seed: int, first_player_seat: int = -1, content: Dictionary = {}
) -> Dictionary:
	var resolved: Dictionary = content if not content.is_empty() else content()
	if not bool(resolved.get("ok", false)):
		return {"ok": false, "error": "SLICE_PROXY_CONTENT_FAILED"}
	if seat_specs.size() < 2 or seat_specs.size() > 6:
		return {"ok": false, "error": "INVALID_PLAYER_COUNT"}
	var entries: Array = []
	for idx in range(seat_specs.size()):
		var spec: Dictionary = seat_specs[idx] if seat_specs[idx] is Dictionary else {"faction": str(seat_specs[idx])}
		var made := seat_entry(
			str(spec.get("faction", "")),
			str(spec.get("name", "P%d" % idx)),
			str(spec.get("leader", "")),
			str(spec.get("doctrine", "")),
			resolved,
		)
		if not bool(made.get("ok", false)):
			return {"ok": false, "error": str(made.get("error", "SLICE_PROXY_DECK_FAILED")), "seat": idx}
		entries.append(made.get("entry", {}))
	var options := {"match_id": "slice_proxy_%d" % seed, "seed": seed}
	if first_player_seat >= 0:
		options["first_player_seat"] = first_player_seat
	return MatchSetupScript.build_match_config(entries, resolved, options)


static func _deck_meta(resolved: Dictionary, faction: String) -> Dictionary:
	if not bool(resolved.get("ok", false)) or not SLICE_FACTIONS.has(faction):
		return {}
	var formats: Dictionary = resolved.get("formats", {})
	var format_def_raw = formats.get(PROXY_FORMAT_ID, {})
	if not (format_def_raw is Dictionary):
		return {}
	var slice_cards := _slice_cards_for_faction(resolved, faction)
	if slice_cards.size() != 2:
		return {}
	var unit_card: Dictionary = {}
	var non_unit_card: Dictionary = {}
	for raw in slice_cards:
		var card: Dictionary = raw
		if str(card.get("type", "")) == "unit":
			unit_card = card
		else:
			non_unit_card = card
	var leader_id := _single_faction_id(resolved.get("leaders", []), faction)
	var doctrine_id := _single_faction_id(resolved.get("doctrines", []), faction)
	if unit_card.is_empty() or non_unit_card.is_empty() or leader_id == "" or doctrine_id == "":
		return {}
	return {
		"format_def": format_def_raw,
		"unit_card": unit_card,
		"non_unit_card": non_unit_card,
		"leader_id": leader_id,
		"doctrine_id": doctrine_id,
	}


static func _slice_cards_for_faction(content: Dictionary, faction: String) -> Array:
	var out: Array = []
	for raw in content.get("cards", []):
		if not (raw is Dictionary):
			continue
		var card: Dictionary = raw
		var factions: Array = card.get("factions", [])
		var is_proxy := is_proxy_card_id(str(card.get("id", "")))
		if factions.size() == 1 and str(factions[0]) == faction and not is_proxy:
			out.append(card)
	return out


static func _single_faction_id(items: Variant, faction: String) -> String:
	if not (items is Array):
		return ""
	for raw in items as Array:
		if raw is Dictionary and str((raw as Dictionary).get("faction", "")) == faction:
			return str((raw as Dictionary).get("id", ""))
	return ""


static func _filler_id(faction: String, tier_id: String, index: int) -> String:
	var tier_suffix := "t1" if tier_id == "tier_1" else "t2"
	var letter := "abcdefghijklmnopqrstuvwxyz".substr(index, 1)
	return "%s%s_%s_%s" % [FILLER_CARD_PREFIX, faction, tier_suffix, letter]


static func _ensure_filler_types(content: Dictionary, faction: String, tier_id: String, count: int) -> bool:
	var maximum := int(FILLER_TIER_TYPES.get(tier_id, 0))
	if count < 1 or count > maximum:
		return false
	var cards_by_id: Dictionary = content.get("cards_by_id", {})
	for idx in range(count):
		if not cards_by_id.has(_filler_id(faction, tier_id, idx)):
			return false
	return true


static func _filler_definitions() -> Array:
	var out: Array = []
	for faction in SLICE_FACTIONS:
		for pair in [["tier_1", "t1", 6], ["tier_2", "t2", 3]]:
			var tier_id := str((pair as Array)[0])
			var tier_suffix := str((pair as Array)[1])
			var count := int((pair as Array)[2])
			for idx in range(count):
				var letter := "abcdefghijklmnopqrstuvwxyz".substr(idx, 1)
				var filler_id := "%s%s_%s_%s" % [FILLER_CARD_PREFIX, faction, tier_suffix, letter]
				(
					out
					. append(
						{
							"schema_version": 2,
							"id": filler_id,
							"name":
							(
								"Proxy Filler %s %s %s (RESET-31 dev/test only)"
								% [faction.capitalize(), tier_suffix.to_upper(), letter.to_upper()]
							),
							"generation": "gen-01",
							"set": "proxy_fixture",
							"status": "experimental",
							"factions": [faction],
							"tier": tier_id,
							"type": "unit",
							"cost": {"generic": 1, "pips": {}},
							"stats": {"power": 1, "toughness": 2},
							"rules_text": "RESET-31 test/dev proxy filler Unit. Not production content.",
							"abilities": [],
							"keywords": [],
							"design":
							{
								"intent": "In-memory proxy filler only; never authored or compiled into content.",
								"source_decision": "reset-r31-slice-proxy",
							},
						}
					)
				)
	return out
