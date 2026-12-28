class_name DeckValidation
extends RefCounted
## Deck construction and pre-match selection validation (GAME_RULES §2 / P-03).


static func validate_deck(deck_def: Dictionary, content: Dictionary, format_def: Dictionary) -> Dictionary:
	var code := ""
	if not (deck_def is Dictionary):
		code = "INVALID_DECK"
	else:
		code = _validate_basic(deck_def, format_def)
	if code == "":
		code = _validate_selection(deck_def, content)
	if code == "":
		code = _validate_cards(deck_def, content, format_def)
	if code != "":
		return {"ok": false, "error": code}
	return {"ok": true, "error": ""}


static func _validate_basic(deck_def: Dictionary, format_def: Dictionary) -> String:
	var format_generation := str(format_def.get("generation", ""))
	var deck_generation := str(deck_def.get("generation", ""))
	if format_generation != "" and deck_generation != format_generation:
		return "GENERATION_MISMATCH"
	var primary := str(deck_def.get("primary_faction", ""))
	if primary == "" or not GameState.FACTION_IDS.has(primary):
		return "INVALID_PRIMARY_FACTION"
	var secondary_raw = deck_def.get("secondary_faction", null)
	var secondary := str(secondary_raw) if secondary_raw != null else ""
	if secondary != "" and (not GameState.FACTION_IDS.has(secondary) or secondary == primary):
		return "INVALID_SECONDARY_FACTION"
	var fmt_deck: Dictionary = format_def.get("deck", {}) if format_def.get("deck", {}) is Dictionary else {}
	if bool(fmt_deck.get("mono_faction", false)) and secondary != "":
		return "ILLEGAL_FACTION"
	return ""


static func _validate_selection(deck_def: Dictionary, content: Dictionary) -> String:
	var primary := str(deck_def.get("primary_faction", ""))
	var leaders_by_id := _by_id(content.get("leaders", []))
	var leader_def = leaders_by_id.get(str(deck_def.get("leader", "")), null)
	if not (leader_def is Dictionary):
		return "UNKNOWN_LEADER"
	if str(leader_def.get("faction", "")) != primary:
		return "LEADER_FACTION_MISMATCH"
	var doctrines_by_id := _by_id(content.get("doctrines", []))
	var doctrine_def = doctrines_by_id.get(str(deck_def.get("doctrine", "")), null)
	if not (doctrine_def is Dictionary):
		return "UNKNOWN_DOCTRINE"
	if str(doctrine_def.get("faction", "")) != primary:
		return "DOCTRINE_FACTION_MISMATCH"
	return ""


static func _validate_cards(deck_def: Dictionary, content: Dictionary, format_def: Dictionary) -> String:
	var fmt_deck: Dictionary = format_def.get("deck", {}) if format_def.get("deck", {}) is Dictionary else {}
	var max_copies := int(fmt_deck.get("max_copies", 3))
	var tier_max_copies = fmt_deck.get("tier_max_copies", {})
	var tier_copy_limits = fmt_deck.get("tier_copy_limits", {})
	var allowed_tiers = fmt_deck.get("allowed_tiers", null)
	var banned: Array = format_def.get("banned_cards", [])
	var primary := str(deck_def.get("primary_faction", ""))
	var secondary_raw = deck_def.get("secondary_faction", null)
	var secondary := str(secondary_raw) if secondary_raw != null else ""
	var cards_by_id := _by_id(content.get("cards", []))
	var tiers_raw = content.get("tiers_by_id", {})
	if not (tiers_raw is Dictionary) or (tiers_raw as Dictionary).is_empty():
		tiers_raw = _by_id(content.get("tiers", []))
	var tiers_by_id: Dictionary = tiers_raw if tiers_raw is Dictionary else {}
	var entries: Array = deck_def.get("cards", [])
	var total := 0
	var copies_by_name: Dictionary = {}
	var copies_by_tier: Dictionary = {}
	var type_counts: Dictionary = {}
	var primary_only := 0
	var secondary_only := 0
	var dual_count := 0
	var secondary_dual_units := 0
	var has_secondary_pip_violation := false
	var coalition: Dictionary = fmt_deck.get("coalition", {}) if fmt_deck.get("coalition", {}) is Dictionary else {}
	var coalition_pip_cap := int(coalition.get("secondary_only_non_unit_max_pips", 1))
	var code := ""
	if not (entries is Array):
		code = "INVALID_DECK"
	for entry in entries:
		if code != "":
			break
		if not (entry is Dictionary):
			code = "INVALID_DECK_ENTRY"
			continue
		var cid := str(entry.get("card", ""))
		var count := int(entry.get("count", 0))
		if count <= 0:
			code = "INVALID_CARD_COUNT"
			continue
		var card_def = cards_by_id.get(cid, null)
		if not (card_def is Dictionary):
			code = "UNKNOWN_CARD"
			continue
		if banned.has(cid):
			code = "BANNED_CARD"
			continue
		var tier_id := str(card_def.get("tier", ""))
		var tier_def = tiers_by_id.get(tier_id, null)
		var card_max_copies := max_copies
		var tier_valid := (tier_def is Dictionary) and tier_id != "leader"
		if tier_valid and tier_max_copies is Dictionary and (tier_max_copies as Dictionary).has(tier_id):
			card_max_copies = int((tier_max_copies as Dictionary)[tier_id])
		var card_name := str(card_def.get("name", cid))
		copies_by_name[card_name] = int(copies_by_name.get(card_name, 0)) + count
		if int(copies_by_name[card_name]) > card_max_copies:
			code = "TOO_MANY_COPIES"
			continue
		if not tier_valid:
			code = "ILLEGAL_CARD_TIER"
			continue
		if allowed_tiers is Array and not (allowed_tiers as Array).has(tier_id):
			code = "CARD_TIER_NOT_ALLOWED"
			continue
		var tier_limit := int((tier_def as Dictionary).get("shared_copy_limit", 0))
		if tier_copy_limits is Dictionary and (tier_copy_limits as Dictionary).has(tier_id):
			tier_limit = int((tier_copy_limits as Dictionary)[tier_id])
		copies_by_tier[tier_id] = int(copies_by_tier.get(tier_id, 0)) + count
		if int(copies_by_tier[tier_id]) > tier_limit:
			code = "TIER_COPY_LIMIT"
			continue
		var factions: Array = card_def.get("factions", [])
		if factions.size() < 1 or factions.size() > 2:
			code = "ILLEGAL_FACTION"
			continue
		var card_type := str(card_def.get("type", ""))
		var category := "primary"
		if secondary == "":
			if factions.size() != 1 or str(factions[0]) != primary:
				code = "ILLEGAL_FACTION"
				continue
			primary_only += count
		elif factions.size() == 1:
			if str(factions[0]) == primary:
				primary_only += count
			elif str(factions[0]) == secondary:
				secondary_only += count
				category = "secondary"
			else:
				code = "ILLEGAL_FACTION"
				continue
		elif factions.has(primary) and factions.has(secondary):
			dual_count += count
			category = "dual"
		else:
			code = "ILLEGAL_FACTION"
			continue
		type_counts[card_type] = int(type_counts.get(card_type, 0)) + count
		if card_type == "unit" and (category == "secondary" or category == "dual"):
			secondary_dual_units += count
		if secondary != "" and category == "secondary" and card_type != "unit":
			if _secondary_pip_count(card_def, secondary) > coalition_pip_cap:
				has_secondary_pip_violation = true
		total += count
	if code == "":
		if total != int(fmt_deck.get("size", 40)):
			code = "WRONG_DECK_SIZE"
		elif primary_only < int(fmt_deck.get("min_primary_only", 20)):
			code = "PRIMARY_ONLY_MIN"
		elif secondary_only > int(fmt_deck.get("max_secondary_only", 12)):
			code = "SECONDARY_ONLY_MAX"
		elif dual_count > int(fmt_deck.get("max_dual_faction", 8)):
			code = "DUAL_FACTION_MAX"
		else:
			code = _validate_type_counts(type_counts, fmt_deck)
	if code == "" and secondary != "" and not coalition.is_empty():
		var min_sec_units := int(coalition.get("min_secondary_dual_units", 0))
		if secondary_dual_units < min_sec_units:
			code = "COALITION_SECONDARY_UNITS_MIN"
		else:
			var relax_units := int(coalition.get("secondary_pip_cap_relax_units", 10))
			if has_secondary_pip_violation and secondary_dual_units < relax_units:
				code = "COALITION_SECONDARY_PIP"
	return code


static func _secondary_pip_count(card_def: Dictionary, secondary: String) -> int:
	var cost = card_def.get("cost", {})
	if not (cost is Dictionary):
		return 0
	var pips = (cost as Dictionary).get("pips", {})
	if not (pips is Dictionary):
		return 0
	return int((pips as Dictionary).get(secondary, 0))


static func _validate_type_counts(type_counts: Dictionary, fmt_deck: Dictionary) -> String:
	var min_types = fmt_deck.get("min_type_counts", {})
	if min_types is Dictionary and (min_types as Dictionary).size() > 0:
		var min_raw = int((min_types as Dictionary).get("unit", 0))
		if min_raw > 0 and int(type_counts.get("unit", 0)) < min_raw:
			return "UNIT_MAJORITY_MIN"
		for raw_type in (min_types as Dictionary).keys():
			var card_type := str(raw_type)
			if card_type == "unit":
				continue
			if int(type_counts.get(card_type, 0)) < int((min_types as Dictionary)[raw_type]):
				return "TYPE_COUNT_MIN"
	var max_types = fmt_deck.get("max_type_counts", {})
	if max_types is Dictionary:
		var sorted_max: Array = (max_types as Dictionary).keys()
		sorted_max.sort()
		for raw_type2 in sorted_max:
			var card_type2 := str(raw_type2)
			if int(type_counts.get(card_type2, 0)) > int((max_types as Dictionary)[raw_type2]):
				return "TYPE_COUNT_MAX"
	return ""


static func _by_id(items) -> Dictionary:
	var out: Dictionary = {}
	if items is Array:
		for item in items:
			if item is Dictionary:
				out[str(item.get("id", ""))] = item
	return out
