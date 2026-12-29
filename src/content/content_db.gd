class_name ContentDB
extends RefCounted
## Read-only loader for schema-valid Generation content, formats, and decks.
## Godot's JSON parser is used; Python schema validation remains the CI content gate.

const FORMAT_IDS: Array[String] = ["standard", "solo_starter"]
const LIVE_SCHEMA_VERSION := 2
const LIVE_RULES_VERSION := "0.2-reset"
const LEGACY_SCHEMA_VERSION := 1
const LEGACY_RULES_VERSION := "0.1-legacy"


static func load_content(generation_id: String = "gen-01") -> Dictionary:
	var base := "res://data/generations/%s/" % generation_id
	var generation = _load_json(base + "generation.json")
	var factions = _load_json(base + "factions.json")
	var leaders = _load_json(base + "leaders.json")
	var doctrines = _load_json(base + "doctrines.json")
	var keywords = _load_json(base + "keywords.json")
	var tiers = _load_json(base + "tiers.json")
	var tokens = _load_json(base + "tokens.json")
	var cards_result := load_cards_dir(base + "cards")
	if not bool(cards_result.get("ok", false)):
		return {"ok": false, "error": str(cards_result.get("error", "CONTENT_LOAD_FAILED"))}
	var cards: Array = cards_result.get("cards", [])
	var formats := _load_formats()
	if formats.is_empty():
		return {"ok": false, "error": "CONTENT_LOAD_FAILED"}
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
	var manifest = load_manifest(generation_id)
	var rules_version := LIVE_RULES_VERSION
	if manifest is Dictionary:
		rules_version = str((manifest as Dictionary).get("rules_version", LIVE_RULES_VERSION))
	var content := _build_content_dict(
		generation,
		factions,
		leaders,
		doctrines,
		keywords,
		tiers,
		tokens,
		cards,
		formats,
		{
			"schema_version": int((generation as Dictionary).get("schema_version", LIVE_SCHEMA_VERSION)),
			"rules_version": rules_version,
		}
	)
	if manifest is Dictionary:
		content["manifest"] = manifest
	content["content_hash"] = ContentRuntime.content_hash(content)
	return content


static func load_compiled_v2(generation_id: String = "gen-01") -> Dictionary:
	## Legacy archived v1-to-v2 compiler bundle loader (retained for archive
	## fixtures; the live game now loads schema v2 directly via load_content).
	var base := "res://data/compiled/%s-v2/" % generation_id
	var manifest = _load_json(base + "manifest.json")
	if not (manifest is Dictionary) or int((manifest as Dictionary).get("schema_version", 0)) != 2:
		return {"ok": false, "error": "CONTENT_V2_LOAD_FAILED"}
	var files = (manifest as Dictionary).get("files", {})
	if not (files is Dictionary):
		return {"ok": false, "error": "CONTENT_V2_LOAD_FAILED"}
	var manifest_dict: Dictionary = manifest
	var files_dict: Dictionary = files
	var generation = _load_json(base + str(files_dict.get("generation", "generation.json")))
	var factions = _load_json(base + str(files_dict.get("factions", "factions.json")))
	var tiers = _load_json(base + str(files_dict.get("tiers", "tiers.json")))
	var cards = _load_json(base + str(files_dict.get("cards", "cards.json")))
	var leaders = _load_json(base + str(files_dict.get("leaders", "leaders.json")))
	var doctrines = _load_json(base + str(files_dict.get("doctrines", "doctrines.json")))
	var keywords = _load_json(base + str(files_dict.get("keywords", "keywords.json")))
	var tokens = _load_json(base + str(files_dict.get("tokens", "tokens.json")))
	var formats := _load_formats()
	if formats.is_empty():
		return {"ok": false, "error": "CONTENT_V2_LOAD_FAILED"}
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
		return {"ok": false, "error": "CONTENT_V2_LOAD_FAILED"}
	var content := _build_content_dict(
		generation,
		factions,
		leaders,
		doctrines,
		keywords,
		tiers,
		tokens,
		cards,
		formats,
		{
			"schema_version": int(manifest_dict.get("schema_version", 2)),
			"rules_version": str(manifest_dict.get("rules_version", LEGACY_RULES_VERSION)),
		}
	)
	content["manifest"] = manifest_dict
	var expected_hash := str(manifest_dict.get("content_hash", ""))
	var computed_hash := ContentRuntime.content_hash(content)
	if expected_hash != "" and computed_hash != expected_hash:
		return {"ok": false, "error": "CONTENT_V2_HASH_MISMATCH"}
	content["content_hash"] = expected_hash if expected_hash != "" else computed_hash
	return content


static func load_dev_content(generation_id: String = "gen-01") -> Dictionary:
	## Load the YAML-compiled dev bundle (`compiled/dev`) used by RESET-30 slice
	## content, probes, and dev/test-only harnesses. After cutover the dev bundle
	## matches the accepted live reset alpha pool; the separate path remains for
	## dev/test isolation and `--slice-proxy` previews.
	var base := "res://data/generations/%s/compiled/dev/" % generation_id
	var generation = _load_json(base + "generation.json")
	var factions = _load_json(base + "factions.json")
	var leaders = _load_json(base + "leaders.json")
	var doctrines = _load_json(base + "doctrines.json")
	var keywords = _load_json(base + "keywords.json")
	var tiers = _load_json(base + "tiers.json")
	var tokens = _load_json(base + "tokens.json")
	var cards_result := load_cards_dir(base + "cards")
	if not bool(cards_result.get("ok", false)):
		return {"ok": false, "error": str(cards_result.get("error", "CONTENT_DEV_LOAD_FAILED"))}
	var cards: Array = cards_result.get("cards", [])
	var formats := _load_formats()
	if formats.is_empty():
		return {"ok": false, "error": "CONTENT_DEV_LOAD_FAILED"}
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
		return {"ok": false, "error": "CONTENT_DEV_LOAD_FAILED"}
	var content := _build_content_dict(
		generation,
		factions,
		leaders,
		doctrines,
		keywords,
		tiers,
		tokens,
		cards,
		formats,
		{"schema_version": 2, "rules_version": "0.2-reset"}
	)
	content["content_hash"] = ContentRuntime.content_hash(content)
	return content


static func load_lab_content(generation_id: String = "lab-01") -> Dictionary:
	## Opt-in loader for the isolated mechanic lab lane (`data/lab/`).
	## Never used by live content boot; lab bundles are compiled from
	## `data/lab/source/` and carry generation id `lab-01`, their own formats,
	## and optional `design.mechanics` tags for scorecard telemetry.
	if generation_id != "lab-01":
		return {"ok": false, "error": "UNKNOWN_LAB_GENERATION"}
	var base := "res://data/lab/compiled/dev/"
	var generation = _load_json(base + "generation.json")
	var factions = _load_json(base + "factions.json")
	var leaders = _load_json(base + "leaders.json")
	var doctrines = _load_json(base + "doctrines.json")
	var keywords = _load_json(base + "keywords.json")
	var tiers = _load_json(base + "tiers.json")
	var tokens = _load_json(base + "tokens.json")
	var cards_result := load_cards_dir(base + "cards")
	if not bool(cards_result.get("ok", false)):
		return {"ok": false, "error": str(cards_result.get("error", "CONTENT_LAB_LOAD_FAILED"))}
	var cards: Array = cards_result.get("cards", [])
	var formats := _load_lab_formats()
	if formats.is_empty():
		return {"ok": false, "error": "CONTENT_LAB_FORMATS_MISSING"}
	var format = formats.get("lab_skirmish", formats.get("standard", {}))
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
		return {"ok": false, "error": "CONTENT_LAB_LOAD_FAILED"}
	var content := _build_content_dict(
		generation,
		factions,
		leaders,
		doctrines,
		keywords,
		tiers,
		tokens,
		cards,
		formats,
		{"schema_version": 2, "rules_version": "0.2-reset"}
	)
	content["lane"] = "lab"
	content["mechanics_by_card"] = _load_lab_mechanics()
	content["content_hash"] = ContentRuntime.content_hash(content)
	return content


static func _load_lab_formats() -> Dictionary:
	var formats: Dictionary = {}
	var dir := DirAccess.open("res://data/lab/formats")
	if dir == null:
		return formats
	var names: Array[String] = []
	for file_name in dir.get_files():
		if file_name.ends_with(".json"):
			names.append(file_name)
	names.sort()
	for file_name in names:
		var format_id := file_name.get_basename()
		var loaded = _load_json("res://data/lab/formats/%s" % file_name)
		if not (loaded is Dictionary) or str((loaded as Dictionary).get("id", "")) != format_id:
			return {}
		formats[format_id] = loaded
	return formats


static func _load_lab_mechanics() -> Dictionary:
	## Map definition id -> mechanic tags from the lab design index (`design.mechanics`).
	var out: Dictionary = {}
	var index = _load_json("res://data/lab/compiled/design-index.json")
	if not (index is Dictionary):
		return out
	var entries = (index as Dictionary).get("entries", {})
	if not (entries is Dictionary):
		return out
	var keys: Array = (entries as Dictionary).keys()
	keys.sort()
	for raw_key in keys:
		var entry = (entries as Dictionary)[raw_key]
		if not (entry is Dictionary):
			continue
		var design = (entry as Dictionary).get("design", {})
		if not (design is Dictionary):
			continue
		var raw_mechanics = (design as Dictionary).get("mechanics", [])
		if not (raw_mechanics is Array):
			continue
		var tags: Array = []
		for raw_tag in raw_mechanics:
			var tag := str(raw_tag)
			if tag != "" and not tags.has(tag):
				tags.append(tag)
		if not tags.is_empty():
			out[str((entry as Dictionary).get("id", raw_key))] = tags
	return out


static func _load_formats() -> Dictionary:
	var formats: Dictionary = {}
	for format_id in _format_ids():
		var loaded_format = load_format(format_id)
		if not (loaded_format is Dictionary) or str((loaded_format as Dictionary).get("id", "")) != format_id:
			return {}
		formats[format_id] = loaded_format
	return formats


static func _build_content_dict(
	generation: Variant,
	factions: Variant,
	leaders: Variant,
	doctrines: Variant,
	keywords: Variant,
	tiers: Variant,
	tokens: Variant,
	cards: Variant,
	formats: Dictionary,
	metadata: Dictionary,
) -> Dictionary:
	return {
		"ok": true,
		"error": "",
		"schema_version": int(metadata.get("schema_version", LEGACY_SCHEMA_VERSION)),
		"rules_version": str(metadata.get("rules_version", LEGACY_RULES_VERSION)),
		"generation": generation,
		"factions": factions,
		"leaders": leaders,
		"doctrines": doctrines,
		"keywords": keywords,
		"tiers": tiers,
		"tokens": tokens,
		"cards": cards,
		"format": formats.get("standard", {}),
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


static func load_manifest(generation_id: String = "gen-01") -> Variant:
	## Load the derived generation manifest contract artifact (RESET-07).
	return _load_json("res://data/generations/%s/manifest.json" % generation_id)


static func load_format(format_id: String) -> Variant:
	return _load_json("res://data/formats/%s.json" % format_id)


static func load_starter_deck(faction_id: String) -> Variant:
	return _load_json("res://data/decks/%s_starter.json" % faction_id)


static func load_standard_deck(faction_id: String) -> Variant:
	return _load_json("res://data/decks/%s_standard.json" % faction_id)

static func load_coalition_deck(primary: String, secondary: String) -> Variant:
	var abbr := {"industry": "ind", "military": "mil", "commerce": "com", "government": "gov", "underworld": "und"}
	var p := str(abbr.get(primary, primary.substr(0, 3)))
	var s := str(abbr.get(secondary, secondary.substr(0, 3)))
	return _load_json("res://data/decks/%s_%s_coalition.json" % [p, s])

static func load_coalition_deck(primary: String, secondary: String) -> Variant:
	var abbr := {"industry": "ind", "military": "mil", "commerce": "com", "government": "gov", "underworld": "und"}
	var p := str(abbr.get(primary, primary.substr(0, 3)))
	var s := str(abbr.get(secondary, secondary.substr(0, 3)))
	return _load_json("res://data/decks/%s_%s_coalition.json" % [p, s])


static func load_deck_file(deck_path: String) -> Variant:
	return _load_json(deck_path)

static func list_deck_ids() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open("res://data/decks")
	if dir == null:
		return out
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			out.append(file_name.replace(".json", ""))
		file_name = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


static func load_cards_dir(cards_dir: String) -> Dictionary:
	## Load every cards/*.json file in sorted filename order.
	## Fails fast with path/id context for missing directories, invalid JSON,
	## malformed card entries, and duplicate card ids.
	var dir := DirAccess.open(cards_dir)
	if dir == null:
		return _card_load_failure("CONTENT_CARDS_DIR_MISSING: %s" % cards_dir)
	var file_names: Array[String] = []
	for file_name in dir.get_files():
		if file_name.ends_with(".json"):
			file_names.append(file_name)
	file_names.sort()
	if file_names.is_empty():
		return _card_load_failure("CONTENT_CARDS_MISSING: no *.json card files in %s" % cards_dir)
	var cards: Array = []
	var seen_ids: Dictionary = {}
	for file_name in file_names:
		var error := _append_cards_from_file(cards_dir.path_join(file_name), seen_ids, cards)
		if not error.is_empty():
			return _card_load_failure(error)
	return {"ok": true, "error": "", "cards": cards}


static func _card_load_failure(message: String) -> Dictionary:
	return {"ok": false, "error": message, "cards": []}


static func _append_cards_from_file(path: String, seen_ids: Dictionary, cards: Array) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "CONTENT_CARD_READ_FAILED: %s" % path
	var text := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return (
			"CONTENT_CARD_JSON_INVALID: %s (line %d: %s)" % [path, parser.get_error_line(), parser.get_error_message()]
		)
	var parsed = parser.data
	if not (parsed is Array):
		return "CONTENT_CARD_FILE_NOT_ARRAY: %s" % path
	var entries: Array = parsed
	var error := ""
	for index in entries.size():
		var raw: Variant = entries[index]
		if not (raw is Dictionary):
			error = "CONTENT_CARD_NOT_OBJECT: %s[%d]" % [path, index]
			break
		var card: Dictionary = raw
		var card_id := str(card.get("id", ""))
		if card_id.is_empty():
			error = "CONTENT_CARD_MISSING_ID: %s[%d]" % [path, index]
			break
		if seen_ids.has(card_id):
			error = (
				"CONTENT_CARD_DUPLICATE_ID: '%s' in %s already defined in %s" % [card_id, path, str(seen_ids[card_id])]
			)
			break
		seen_ids[card_id] = path
		cards.append(card)
	return error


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
