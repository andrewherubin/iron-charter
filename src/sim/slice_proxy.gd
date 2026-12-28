class_name SliceProxy
extends RefCounted
## TEST/DEV-ONLY access to the compiled Gen-1 reset alpha dev bundle
## (`data/generations/gen-01/compiled/dev`: 65 cards, 10 Leaders, 10 Doctrines,
## 13 keyword templates, 2 tokens, 10 experimental decks) and its compiled
## experimental preset decks. Never loaded by the live ContentDB path, never
## written to `data/formats`, `data/decks`, or the site. The historical
## `--slice-proxy` flag is retained as a dev preview alias for `--dev-alpha`.

const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")

const SLICE_FACTIONS: Array[String] = ["government", "military", "industry", "commerce", "underworld"]
const DEV_DIR := "res://data/generations/gen-01/compiled/dev"
const DEV_DECKS_DIR := DEV_DIR + "/decks"
const DEV_FORMAT_ID := "standard_reset"
const FILLER_CARD_PREFIX := "slice_proxy_filler_"

static var _cached_content: Dictionary = {}


static func content() -> Dictionary:
	if not _cached_content.is_empty():
		return _cached_content.duplicate(true)
	var loaded: Dictionary = ContentDBScript.load_dev_content("gen-01")
	if not bool(loaded.get("ok", false)):
		return loaded
	var content: Dictionary = loaded
	content["proxy_fixture"] = {
		"dev_only": true,
		"not_production": true,
		"work_package": "RESET-45",
		"bundle": "data/generations/gen-01/compiled/dev",
		"note": "Compiled alpha dev bundle with real experimental preset decks; no fillers or in-memory cards.",
	}
	_cached_content = content
	return _cached_content.duplicate(true)


static func dev_ui_enabled(args: PackedStringArray = OS.get_cmdline_user_args()) -> bool:
	return args.has("--slice-proxy") or args.has("--dev-alpha")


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


static func deck_def(faction: String, _content: Dictionary = {}) -> Dictionary:
	if not SLICE_FACTIONS.has(faction):
		return {}
	var loaded = ContentDBScript.load_deck_file("%s/%s_standard.json" % [DEV_DECKS_DIR, faction])
	if not (loaded is Dictionary):
		return {}
	return (loaded as Dictionary).duplicate(true)


static func seat_entry(
	faction: String, name: String, leader_id: String = "", doctrine_id: String = "", content: Dictionary = {}
) -> Dictionary:
	var resolved: Dictionary = content if not content.is_empty() else content()
	var deck := deck_def(faction, resolved)
	if deck.is_empty():
		return {"ok": false, "error": "RESET_DEV_DECK_FAILED", "entry": {}}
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
		return {"ok": false, "error": "RESET_DEV_CONTENT_FAILED"}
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
			return {"ok": false, "error": str(made.get("error", "RESET_DEV_DECK_FAILED")), "seat": idx}
		entries.append(made.get("entry", {}))
	var options := {"match_id": "reset_dev_%d" % seed, "seed": seed}
	if first_player_seat >= 0:
		options["first_player_seat"] = first_player_seat
	return MatchSetupScript.build_match_config(entries, resolved, options)
