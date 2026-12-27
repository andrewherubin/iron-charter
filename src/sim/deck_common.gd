class_name DeckCommon
extends RefCounted
## Shared content/format helpers, canonical deck hashing, seed derivation, and
## authoritative DeckValidation/MatchSetup wrappers for the deckspace.v1 modules.
## No rules are reimplemented here: validate_deck resolves the format from
## content (singletons also resolved via MatchSetup.build_player).

const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")


static func load_content(generation_id: String = "gen-01") -> Dictionary:
	return ContentDBScript.load_content(generation_id)


static func solo_unlocked_format() -> Dictionary:
	## Proposed `solo` unlocked format (docs/singleplayer-progression-design.md).
	## Not written to data/formats while DS-U3 is unresolved; inject in memory.
	return {
		"schema_version": 1,
		"id": "solo",
		"name": "Solo (Proposed)",
		"generation": "gen-01",
		"status": "proposed",
		"deck":
		{
			"size": 40,
			"max_copies": 4,
			"tier_max_copies": {"tier_1": 8, "tier_2": 4, "tier_3": 4},
			"tier_copy_limits": {"tier_1": 40, "tier_2": 12, "tier_3": 8},
			"mono_faction": true,
			"allowed_tiers": ["tier_1", "tier_2", "tier_3"],
			"min_primary_only": 40,
			"max_secondary_only": 0,
			"max_dual_faction": 0,
		},
		"starting_life": 30,
		"opening_hand": 5,
		"mulligan": "none",
		"first_player_skips_first_draw": true,
		"banned_cards": [],
		"tags": ["solo", "proposed", "gen01"],
	}


static func resolve_format_def(
	content: Dictionary, format_id: String, synthetic_formats: Dictionary = {}
) -> Dictionary:
	return _format_for_reading(content, format_id, synthetic_formats)


static func _format_for_reading(
	content: Dictionary, format_id: String, synthetic_formats: Dictionary = {}
) -> Dictionary:
	if synthetic_formats is Dictionary and synthetic_formats.has(format_id):
		var synthetic = synthetic_formats[format_id]
		if synthetic is Dictionary:
			return synthetic
	var formats = content.get("formats", {})
	if formats is Dictionary and (formats as Dictionary).has(format_id):
		var found = (formats as Dictionary)[format_id]
		if found is Dictionary:
			return found
	if format_id == "standard":
		var fallback = content.get("format", {})
		if fallback is Dictionary and str((fallback as Dictionary).get("id", "")) == "standard":
			return fallback
	return {}


static func _content_with_formats(
	content: Dictionary, format_defs: Array = [], synthetic_formats: Dictionary = {}
) -> Dictionary:
	var formats: Dictionary = {}
	var raw_formats = content.get("formats", {})
	if raw_formats is Dictionary:
		formats = (raw_formats as Dictionary).duplicate()
	if synthetic_formats is Dictionary:
		for key in synthetic_formats.keys():
			if synthetic_formats[key] is Dictionary:
				formats[str(key)] = synthetic_formats[key]
	for raw_format in format_defs:
		if raw_format is Dictionary:
			var fid := str((raw_format as Dictionary).get("id", ""))
			if fid != "":
				formats[fid] = raw_format
	var out := content.duplicate()
	out["formats"] = formats
	return out


static func faction_ids(content: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var generation = content.get("generation", {})
	if generation is Dictionary:
		var manifest = (generation as Dictionary).get("factions", [])
		if manifest is Array:
			for raw in manifest:
				var fid := str(raw)
				if fid != "" and not out.has(fid):
					out.append(fid)
	if out.is_empty():
		var factions = content.get("factions", [])
		if factions is Array:
			for raw_faction in factions:
				if raw_faction is Dictionary:
					var fid2 := str((raw_faction as Dictionary).get("id", ""))
					if fid2 != "" and not out.has(fid2):
						out.append(fid2)
	if out.is_empty():
		for fid3 in ["industry", "military", "commerce", "government", "underworld"]:
			out.append(str(fid3))
	return out


static func _by_id(items) -> Dictionary:
	var out: Dictionary = {}
	if items is Array:
		for item in items:
			if item is Dictionary:
				out[str((item as Dictionary).get("id", ""))] = item
	return out


static func _tiers_by_id(content: Dictionary) -> Dictionary:
	var raw = content.get("tiers_by_id", {})
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw
	return _by_id(content.get("tiers", []))


static func _keywords_by_id(content: Dictionary) -> Dictionary:
	var raw = content.get("keywords_by_id", {})
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw
	return _by_id(content.get("keywords", []))


static func _cards_by_id(content: Dictionary) -> Dictionary:
	var raw = content.get("cards_by_id", {})
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw
	return _by_id(content.get("cards", []))


static func content_hash(content: Dictionary) -> String:
	## Stable SHA-256 over the rule/content data used by deck space (excluding
	## display-only flavor text would be nice, but canonical whole definitions
	## are safer and deterministic).
	var payload := {
		"generation": content.get("generation", {}),
		"factions": content.get("factions", []),
		"leaders": content.get("leaders", []),
		"doctrines": content.get("doctrines", []),
		"keywords": content.get("keywords", []),
		"tiers": content.get("tiers", []),
		"tokens": content.get("tokens", []),
		"cards": content.get("cards", []),
		"formats": content.get("formats", {}),
	}
	return JSON.stringify(payload, "", true).sha256_text()


static func derive_seed(domain: String, base_seed: int, extra: Array = []) -> int:
	## Cross-language deterministic 31-bit seed derivation:
	## sha256("ic.deckspace.seed.v1|" + domain + "|" + base_seed + "|" + extra...)[:8].
	var parts: Array[String] = ["ic.deckspace.seed.v1", domain, str(base_seed)]
	for item in extra:
		parts.append(str(item))
	var digest := "|".join(parts).sha256_text()
	return digest.substr(0, 8).hex_to_int() & 0x7FFFFFFF


static func canonical_cards(deck_def: Dictionary) -> Array:
	var counts: Dictionary = {}
	var entries = deck_def.get("cards", [])
	if entries is Array:
		for raw in entries:
			if raw is Dictionary:
				var cid := str((raw as Dictionary).get("card", ""))
				var count := int((raw as Dictionary).get("count", 0))
				if cid != "" and count > 0:
					counts[cid] = int(counts.get(cid, 0)) + count
	var ids: Array = counts.keys()
	ids.sort()
	var out: Array = []
	for cid2 in ids:
		out.append({"card": str(cid2), "count": int(counts[str(cid2)])})
	return out


static func canonical_deck(deck_def: Dictionary) -> Dictionary:
	return {
		"generation": str(deck_def.get("generation", "")),
		"format": str(deck_def.get("format", "")),
		"primary_faction": str(deck_def.get("primary_faction", "")),
		"secondary_faction":
		(
			null
			if deck_def.get("secondary_faction", null) == null or str(deck_def.get("secondary_faction", "")) == ""
			else str(deck_def.get("secondary_faction", ""))
		),
		"leader": str(deck_def.get("leader", "")),
		"doctrine": str(deck_def.get("doctrine", "")),
		"cards": canonical_cards(deck_def),
	}


static func deck_hash(deck_def: Dictionary, content: Dictionary = {}) -> String:
	## SHA-256 over canonical fields: generation, format, factions, Leader,
	## Doctrine, sorted card counts, and (when content is given) content hash so
	## identical lists deduplicate across generators but content changes re-key.
	var canonical := canonical_deck(deck_def)
	if not content.is_empty():
		canonical["content_hash"] = content_hash(content)
	return JSON.stringify(canonical, "", true).sha256_text()


static func deck_signature(deck_def: Dictionary) -> String:
	var canonical := canonical_deck(deck_def)
	var parts: Array[String] = []
	parts.append(str(canonical.get("format", "")))
	parts.append(str(canonical.get("primary_faction", "")))
	parts.append(str(canonical.get("secondary_faction", "")))
	parts.append(str(canonical.get("leader", "")))
	parts.append(str(canonical.get("doctrine", "")))
	for raw in canonical.get("cards", []):
		parts.append("%s:%d" % [str(raw["card"]), int(raw["count"])])
	return "|".join(parts)


static func validate_deck(deck_def: Dictionary, content: Dictionary, synthetic_formats: Dictionary = {}) -> Dictionary:
	var resolved := _resolve_for_deck(deck_def, content, synthetic_formats)
	if resolved.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT"}
	var built: Dictionary = MatchSetupScript.build_player({"deck_def": deck_def, "name": "deck"}, content, resolved, 0)
	if not built.get("ok", false):
		return {"ok": false, "error": str(built.get("error", "INVALID_DECK"))}
	return {"ok": true, "error": ""}


static func _validate_deck_rules(
	deck_def: Dictionary, content: Dictionary, synthetic_formats: Dictionary = {}
) -> Dictionary:
	## Fast authoritative validation through DeckValidation (same rules as the
	## runtime path used by validate_deck/MatchSetup).
	var resolved := _resolve_for_deck(deck_def, content, synthetic_formats)
	if resolved.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT"}
	return DeckValidationScript.validate_deck(deck_def, content, resolved)


static func _resolve_for_deck(
	deck_def: Dictionary, content: Dictionary, synthetic_formats: Dictionary = {}
) -> Dictionary:
	var format_id := str(deck_def.get("format", ""))
	if format_id == "":
		format_id = "standard"
	return _format_for_reading(content, format_id, synthetic_formats)


static func _legal_ids_by_faction(content: Dictionary, key: String, faction: String) -> Array[String]:
	var out: Array[String] = []
	var items = content.get(key, [])
	if items is Array:
		for raw in items:
			if raw is Dictionary and str((raw as Dictionary).get("faction", "")) == faction:
				var id := str((raw as Dictionary).get("id", ""))
				if id != "" and not out.has(id):
					out.append(id)
	out.sort()
	return out


static func legal_leader_ids(content: Dictionary, faction: String) -> Array[String]:
	return _legal_ids_by_faction(content, "leaders", faction)


static func legal_doctrine_ids(content: Dictionary, faction: String) -> Array[String]:
	return _legal_ids_by_faction(content, "doctrines", faction)


static func legal_leader_doctrine_pairs(content: Dictionary, faction: String) -> Array:
	var out: Array = []
	for leader in legal_leader_ids(content, faction):
		for doctrine in legal_doctrine_ids(content, faction):
			out.append({"leader": leader, "doctrine": doctrine})
	return out


static func wilson_interval(wins: int, n: int, z: float = 1.96) -> Array:
	if n <= 0:
		return [0.0, 1.0]
	var p := float(wins) / float(n)
	var z2 := z * z
	var denom := 1.0 + z2 / float(n)
	var center := (p + z2 / (2.0 * float(n))) / denom
	var half := z * sqrt((p * (1.0 - p) + z2 / (4.0 * float(n))) / float(n)) / denom
	return [maxf(0.0, center - half), minf(1.0, center + half)]
