extends "res://tests/framework/test_case.gd"

const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _manifest() -> Dictionary:
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "manifest should load")
	if not (manifest is Dictionary):
		return {}
	assert_eq(str((manifest as Dictionary).get("generation", "")), "gen-01")
	return manifest as Dictionary


func _manifest_entries(manifest: Dictionary, kind: String) -> Array:
	return manifest.get("entries", {}).get(kind, []) as Array


func _deck_entries_for_format(manifest: Dictionary, format_id: String) -> Array:
	var out: Array = []
	for raw_entry in _manifest_entries(manifest, "decks"):
		var entry: Dictionary = raw_entry
		if str(entry.get("format", "")) == format_id:
			out.append(entry)
	return out


func _load_deck_entry(entry: Dictionary) -> Dictionary:
	var loaded = ContentDBScript.load_deck_file("res://%s" % str(entry.get("file", "")))
	if loaded is Dictionary:
		return loaded as Dictionary
	return {}


func _first_deck(manifest: Dictionary, format_id: String) -> Dictionary:
	var entries := _deck_entries_for_format(manifest, format_id)
	if entries.is_empty():
		return {}
	return _load_deck_entry(entries[0] as Dictionary)


func _two_decks_for_format(manifest: Dictionary, format_id: String) -> Array:
	var entries := _deck_entries_for_format(manifest, format_id)
	var mono_entries: Array = []
	for raw_entry in entries:
		if (raw_entry as Dictionary).get("secondary_faction", null) == null:
			mono_entries.append(raw_entry)
	if not mono_entries.is_empty():
		entries = mono_entries
	if entries.is_empty():
		return []
	var first_entry: Dictionary = entries[0]
	var second_entry: Dictionary = first_entry
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if str(entry.get("primary_faction", "")) != str(first_entry.get("primary_faction", "")):
			second_entry = entry
			break
	return [_load_deck_entry(first_entry), _load_deck_entry(second_entry)]


func _expected_start_capacity(content: Dictionary, deck_def: Dictionary) -> int:
	var primary := str(deck_def.get("primary_faction", ""))
	var capacity := 1
	var doctrine_def = content.get("doctrines_by_id", {}).get(str(deck_def.get("doctrine", "")), null)
	if doctrine_def is Dictionary:
		var start_effects: Array = []
		if (doctrine_def as Dictionary).has("abilities"):
			for raw_ability in (doctrine_def as Dictionary).get("abilities", []):
				if raw_ability is Dictionary and str((raw_ability as Dictionary).get("kind", "")) == "static":
					start_effects.append_array((raw_ability as Dictionary).get("effects", []))
		else:
			var persistent: Dictionary = (doctrine_def as Dictionary).get("persistent_effect", {})
			start_effects.append_array(persistent.get("effects", []))
		for raw_effect in start_effects:
			if not (raw_effect is Dictionary):
				continue
			var effect: Dictionary = raw_effect
			if str(effect.get("op", "")) != "gain_resource_capacity":
				continue
			var faction_id := str(effect.get("faction", ""))
			if faction_id == "":
				faction_id = primary
			if faction_id == primary:
				capacity += maxi(0, int(effect.get("amount", 1)))
	return capacity


func test_content_db_loads_generation_and_all_manifest_decks() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	var manifest := _manifest()
	var counts: Dictionary = manifest.get("counts", {})
	assert_eq(str(content["generation"].get("id", "")), "gen-01")
	assert_eq((content["factions"] as Array).size(), int(counts.get("factions", -1)))
	assert_eq((content["leaders"] as Array).size(), int(counts.get("leaders", -1)))
	assert_eq((content["doctrines"] as Array).size(), int(counts.get("doctrines", -1)))
	assert_eq((content["cards"] as Array).size(), int(counts.get("cards", -1)))
	assert_eq((content["cards_by_id"] as Dictionary).size(), (content["cards"] as Array).size())
	assert_eq((content["tiers"] as Array).size(), int(counts.get("tiers", -1)))
	assert_eq((content["tiers_by_id"] as Dictionary).size(), (content["tiers"] as Array).size())
	var format_def: Dictionary = content["format"]
	assert_eq(str(format_def.get("id", "")), "standard", "format key remains Standard")
	var formats: Dictionary = content["formats"]
	assert_eq(formats.size(), int(counts.get("formats", -1)))
	assert_true(formats.has("standard"))
	assert_true(formats.has("solo_starter"))
	var decks := _manifest_entries(manifest, "decks")
	assert_eq(decks.size(), int(counts.get("decks", -1)))
	assert_true(not decks.is_empty(), "manifest should list decks")
	for raw_entry in decks:
		var entry: Dictionary = raw_entry
		var deck_def := _load_deck_entry(entry)
		assert_true(not deck_def.is_empty(), "%s should load" % str(entry.get("id", "")))
		var format_id := str(deck_def.get("format", "standard"))
		assert_eq(format_id, str(entry.get("format", "")), "deck format matches manifest")
		var format_for_deck = formats.get(format_id, null)
		assert_true(format_for_deck is Dictionary, "deck format exists: %s" % format_id)
		if not (format_for_deck is Dictionary):
			continue
		var deck_rules: Dictionary = (format_for_deck as Dictionary).get("deck", {})
		var validation: Dictionary = DeckValidationScript.validate_deck(
			deck_def, content, format_for_deck as Dictionary
		)
		assert_true(
			validation.get("ok", false),
			"%s deck should validate: %s" % [str(entry.get("id", "")), str(validation.get("error", ""))]
		)
		var total := 0
		var max_copies := int(deck_rules.get("max_copies", 0))
		for raw_card_entry in deck_def.get("cards", []):
			var card_entry: Dictionary = raw_card_entry
			var count := int(card_entry.get("count", 0))
			total += count
			assert_true(count >= 1 and count <= max_copies, "%s copy count within format limit" % format_id)
			var card_def = content["cards_by_id"].get(str(card_entry.get("card", "")), null)
			assert_true(card_def is Dictionary, "deck card exists")
		assert_eq(total, int(deck_rules.get("size", 0)), "%s deck size matches format" % format_id)
		var leader_def = content["leaders_by_id"].get(str(deck_def.get("leader", "")), null)
		var doctrine_def = content["doctrines_by_id"].get(str(deck_def.get("doctrine", "")), null)
		assert_true(leader_def is Dictionary, "deck leader exists")
		assert_true(doctrine_def is Dictionary, "deck doctrine exists")
		if leader_def is Dictionary:
			assert_eq(
				str((leader_def as Dictionary).get("faction", "")),
				str(deck_def.get("primary_faction", "")),
				"leader matches primary faction"
			)
		if doctrine_def is Dictionary:
			assert_eq(
				str((doctrine_def as Dictionary).get("faction", "")),
				str(deck_def.get("primary_faction", "")),
				"doctrine matches primary faction"
			)


func _ability(kind: String, trigger: Variant = null, timing: Variant = null) -> Dictionary:
	return {
		"kind": kind,
		"name": "Ab",
		"trigger": trigger,
		"condition": null,
		"cost": {"generic": 1, "pips": {"industry": 1}} if kind == "activated" else null,
		"effects": [{"op": "gain_life", "amount": 1}],
		"once_per_turn": kind == "activated",
		"timing": timing,
	}


func test_content_runtime_maps_all_ability_kinds() -> void:
	var unit_def := {
		"id": "test_unit",
		"name": "Test Unit",
		"type": "unit",
		"factions": ["industry"],
		"cost": {"generic": 2, "pips": {"industry": 1}},
		"stats": {"power": 2, "toughness": 3},
		"abilities":
		[
			_ability("static"),
			_ability("triggered", "turn_started", null),
			_ability("activated", null, "development"),
		],
	}
	var rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(unit_def)
	assert_eq(rt.get("card_id", ""), "test_unit")
	assert_eq(int(rt.get("power", 0)), 2)
	assert_eq(int(rt.get("toughness", 0)), 3)
	assert_eq((rt.get("abilities", []) as Array).size(), 3)
	assert_eq(rt["abilities"][0].get("kind", ""), "static")
	assert_eq(rt["abilities"][1].get("trigger", ""), "turn_started")
	assert_eq(rt["abilities"][2].get("timing", ""), "development")
	assert_true(bool(rt["abilities"][2].get("once_per_turn", false)))
	assert_eq(int(rt["abilities"][2].get("cost", {}).get("generic", 0)), 1)
	var directive_def := {
		"id": "test_dir",
		"name": "Dir",
		"type": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"abilities": [_ability("activated", null, "development")],
	}
	var dir_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(directive_def)
	assert_eq((dir_rt.get("effects", []) as Array).size(), 1)
	var op_def := {
		"id": "test_op",
		"name": "Op",
		"type": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"abilities": [_ability("triggered", "attacked", null)],
	}
	var op_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(op_def)
	assert_eq(op_rt.get("trigger", ""), "attacked")
	assert_eq((op_rt.get("effects", []) as Array).size(), 1)
	var leader_def := {
		"id": "test_leader",
		"name": "Leader",
		"faction": "industry",
		"cost": {"generic": 1, "pips": {}},
		"stats": {"power": 3, "toughness": 3},
		"abilities": [_ability("static")],
	}
	var leader_rt: Dictionary = ContentRuntimeScript.leader_def_to_runtime(leader_def)
	assert_eq(leader_rt.get("card_id", ""), "test_leader")
	assert_eq(leader_rt.get("kind", ""), "leader")
	assert_eq((leader_rt.get("abilities", []) as Array).size(), 1)
	var doctrine_def := {
		"id": "test_doctrine",
		"name": "Doctrine",
		"faction": "industry",
		"rules_text": "Text",
		"persistent_effect":
		{"description": "Cap", "effects": [{"op": "gain_resource_capacity", "faction": "industry", "amount": 1}]},
		"activated_ability":
		{
			"kind": "activated",
			"name": "Act",
			"cost": {"generic": 0, "pips": {"industry": 1}},
			"effects": [{"op": "draw_cards", "count": 1}],
			"once_per_turn": true,
			"timing": "development",
		},
	}
	var doc_rt: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(doctrine_def)
	assert_eq((doc_rt.get("persistent_effects", []) as Array).size(), 1)
	assert_eq((doc_rt.get("effects", []) as Array).size(), 1)
	assert_eq(int(doc_rt.get("cost", {}).get("pips", {}).get("industry", 0)), 1)


func _synth_card(id: String, name: String, factions: Array, tier: String = "tier_1") -> Dictionary:
	return {
		"id": id,
		"name": name,
		"type": "unit",
		"factions": factions,
		"tier": tier,
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 1, "toughness": 1},
		"abilities": [],
	}


func _synthetic_content() -> Dictionary:
	var cards := [
		_synth_card("c_prim_a", "Prim A", ["industry"]),
		_synth_card("c_prim_b", "Prim B", ["industry"]),
		_synth_card("c_sec", "Sec", ["military"]),
		_synth_card("c_sec_b", "Sec B", ["military"]),
		_synth_card("c_dual", "Dual", ["industry", "military"], "tier_2"),
		_synth_card("c_dual_b", "Dual B", ["industry", "military"], "tier_2"),
		_synth_card("c_banned", "Banned", ["industry"]),
	]
	var tiers := [
		{"id": "tier_1", "rank": 1, "shared_copy_limit": 20},
		{"id": "tier_2", "rank": 2, "shared_copy_limit": 12},
		{"id": "tier_3", "rank": 3, "shared_copy_limit": 8},
		{"id": "leader", "rank": 4, "shared_copy_limit": 1},
	]
	var leaders := [
		{
			"id": "l_ind",
			"tier": "leader",
			"name": "LInd",
			"faction": "industry",
			"cost": {"generic": 0, "pips": {}},
			"stats": {"power": 1, "toughness": 1},
			"abilities": []
		},
		{
			"id": "l_mil",
			"tier": "leader",
			"name": "LMil",
			"faction": "military",
			"cost": {"generic": 0, "pips": {}},
			"stats": {"power": 1, "toughness": 1},
			"abilities": []
		},
	]
	var doctrines := [
		{
			"id": "d_ind",
			"name": "DInd",
			"faction": "industry",
			"rules_text": "t",
			"persistent_effect": {"description": "d", "effects": [{"op": "gain_life", "amount": 1}]},
			"activated_ability":
			{
				"kind": "activated",
				"name": "a",
				"cost": {"generic": 0, "pips": {}},
				"effects": [{"op": "gain_life", "amount": 1}],
				"timing": "development",
				"once_per_turn": true
			}
		},
		{
			"id": "d_mil",
			"name": "DMil",
			"faction": "military",
			"rules_text": "t",
			"persistent_effect": {"description": "d", "effects": [{"op": "gain_life", "amount": 1}]},
			"activated_ability":
			{
				"kind": "activated",
				"name": "a",
				"cost": {"generic": 0, "pips": {}},
				"effects": [{"op": "gain_life", "amount": 1}],
				"timing": "development",
				"once_per_turn": true
			}
		},
	]
	var format_def := {
		"id": "tiny",
		"generation": "gen-01",
		"deck": {"size": 10, "max_copies": 3, "min_primary_only": 5, "max_secondary_only": 3, "max_dual_faction": 2},
		"banned_cards": ["c_banned"],
	}
	return {
		"cards": cards,
		"leaders": leaders,
		"doctrines": doctrines,
		"cards_by_id":
		{
			"c_prim_a": cards[0],
			"c_prim_b": cards[1],
			"c_sec": cards[2],
			"c_sec_b": cards[3],
			"c_dual": cards[4],
			"c_dual_b": cards[5],
			"c_banned": cards[6],
		},
		"leaders_by_id": {"l_ind": leaders[0], "l_mil": leaders[1]},
		"doctrines_by_id": {"d_ind": doctrines[0], "d_mil": doctrines[1]},
		"tiers": tiers,
		"tiers_by_id": {"tier_1": tiers[0], "tier_2": tiers[1], "tier_3": tiers[2], "leader": tiers[3]},
		"format": format_def,
	}


func _valid_tiny_coalition_deck() -> Dictionary:
	return {
		"generation": "gen-01",
		"primary_faction": "industry",
		"secondary_faction": "military",
		"leader": "l_ind",
		"doctrine": "d_ind",
		"cards":
		[
			{"card": "c_prim_a", "count": 2},
			{"card": "c_prim_b", "count": 3},
			{"card": "c_sec", "count": 3},
			{"card": "c_dual", "count": 2},
		],
	}


func test_deck_validation_boundaries() -> void:
	var content := _synthetic_content()
	var format_def: Dictionary = content["format"]
	var ok: Dictionary = DeckValidationScript.validate_deck(_valid_tiny_coalition_deck(), content, format_def)
	assert_true(ok.get("ok", false), "valid tiny coalition deck should pass: %s" % str(ok))
	var wrong_size: Dictionary = _valid_tiny_coalition_deck()
	wrong_size["cards"] = [{"card": "c_prim_a", "count": 3}]
	assert_eq(DeckValidationScript.validate_deck(wrong_size, content, format_def).get("error", ""), "WRONG_DECK_SIZE")
	var too_many_copies: Dictionary = _valid_tiny_coalition_deck()
	too_many_copies["cards"] = [
		{"card": "c_prim_a", "count": 3},
		{"card": "c_prim_b", "count": 2},
		{"card": "c_sec", "count": 3},
		{"card": "c_dual", "count": 2},
		{"card": "c_prim_a", "count": 1},
	]
	assert_eq(
		DeckValidationScript.validate_deck(too_many_copies, content, format_def).get("error", ""),
		"TOO_MANY_COPIES",
	)
	var illegal_faction: Dictionary = _valid_tiny_coalition_deck()
	illegal_faction["secondary_faction"] = "commerce"
	assert_eq(
		DeckValidationScript.validate_deck(illegal_faction, content, format_def).get("error", ""),
		"ILLEGAL_FACTION",
	)
	var primary_min: Dictionary = _valid_tiny_coalition_deck()
	primary_min["cards"] = [
		{"card": "c_prim_a", "count": 2},
		{"card": "c_prim_b", "count": 2},
		{"card": "c_sec", "count": 3},
		{"card": "c_dual", "count": 2},
		{"card": "c_dual_b", "count": 1},
	]
	assert_eq(
		DeckValidationScript.validate_deck(primary_min, content, format_def).get("error", ""),
		"PRIMARY_ONLY_MIN",
	)
	var secondary_max: Dictionary = _valid_tiny_coalition_deck()
	secondary_max["cards"] = [
		{"card": "c_prim_a", "count": 2},
		{"card": "c_prim_b", "count": 3},
		{"card": "c_sec", "count": 3},
		{"card": "c_sec_b", "count": 1},
		{"card": "c_dual", "count": 1},
	]
	assert_eq(
		DeckValidationScript.validate_deck(secondary_max, content, format_def).get("error", ""),
		"SECONDARY_ONLY_MAX",
	)
	var dual_max: Dictionary = _valid_tiny_coalition_deck()
	dual_max["cards"] = [
		{"card": "c_prim_a", "count": 2},
		{"card": "c_prim_b", "count": 3},
		{"card": "c_sec", "count": 2},
		{"card": "c_dual", "count": 2},
		{"card": "c_dual_b", "count": 1},
	]
	assert_eq(
		DeckValidationScript.validate_deck(dual_max, content, format_def).get("error", ""),
		"DUAL_FACTION_MAX",
	)
	# Banned card entry.
	var banned: Dictionary = _valid_tiny_coalition_deck()
	banned["cards"] = [
		{"card": "c_banned", "count": 2},
		{"card": "c_prim_b", "count": 3},
		{"card": "c_sec", "count": 3},
		{"card": "c_dual", "count": 2},
	]
	assert_eq(DeckValidationScript.validate_deck(banned, content, format_def).get("error", ""), "BANNED_CARD")
	var bad_leader: Dictionary = _valid_tiny_coalition_deck()
	bad_leader["leader"] = "l_mil"
	assert_eq(
		DeckValidationScript.validate_deck(bad_leader, content, format_def).get("error", ""),
		"LEADER_FACTION_MISMATCH",
	)
	var bad_doctrine: Dictionary = _valid_tiny_coalition_deck()
	bad_doctrine["doctrine"] = "d_mil"
	assert_eq(
		DeckValidationScript.validate_deck(bad_doctrine, content, format_def).get("error", ""),
		"DOCTRINE_FACTION_MISMATCH",
	)


func _synthetic_coalition_format(base_format: Dictionary) -> Dictionary:
	var fmt: Dictionary = base_format.duplicate(true)
	var rules: Dictionary = fmt.get("deck", {})
	rules["mono_faction"] = false
	rules["min_primary_only"] = 20
	rules["max_secondary_only"] = 12
	rules["max_dual_faction"] = 8
	rules["coalition"] = {
		"min_secondary_dual_units": 8,
		"secondary_only_non_unit_max_pips": 1,
		"secondary_pip_cap_relax_units": 10,
	}
	return fmt


func _first_id_for_faction(items_by_id: Dictionary, faction: String) -> String:
	for raw_item in items_by_id.values():
		if raw_item is Dictionary and str((raw_item as Dictionary).get("faction", "")) == faction:
			return str((raw_item as Dictionary).get("id", ""))
	return ""


func _pick_cards_for_entries(cards: Array, count: int, preferred_tier: String) -> Array:
	var picked: Array = []
	var seen_ids := {}
	for card in cards:
		if picked.size() >= count:
			break
		var card_def: Dictionary = card
		if str(card_def.get("tier", "")) != preferred_tier:
			continue
		var card_id := str(card_def.get("id", ""))
		if seen_ids.has(card_id):
			continue
		seen_ids[card_id] = true
		picked.append(card_def)
	for card in cards:
		if picked.size() >= count:
			break
		var card_def: Dictionary = card
		var card_id := str(card_def.get("id", ""))
		if seen_ids.has(card_id):
			continue
		seen_ids[card_id] = true
		picked.append(card_def)
	return picked


func test_deck_validation_enforces_shared_tier_copy_limits() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var live_format: Dictionary = content["formats"]["standard"]
	assert_true(
		bool((live_format.get("deck", {}) as Dictionary).get("mono_faction", false)),
		"live standard format is mono-faction"
	)
	var format_def: Dictionary = _synthetic_coalition_format(live_format)
	var factions: Array = []
	for raw_faction in content["factions"]:
		factions.append(str((raw_faction as Dictionary).get("id", "")))
	assert_greater_equal(factions.size(), 2, "shared tier test needs two factions")
	var primary := str(factions[0])
	var secondary := str(factions[1])
	var rules: Dictionary = format_def.get("deck", {})
	var deck_size := int(rules.get("size", 40))
	var max_copies := int(rules.get("max_copies", 4))
	var min_primary := int(rules.get("min_primary_only", 0))
	var max_secondary := int(rules.get("max_secondary_only", 0))
	var tier_copy_limits: Dictionary = rules.get("tier_copy_limits", {})
	var target_tier := ""
	var target_limit := deck_size + 1
	for raw_tier in content["tiers"]:
		var tier_def: Dictionary = raw_tier
		var tier_id := str(tier_def.get("id", ""))
		if tier_id == "leader":
			continue
		var limit := int(tier_def.get("shared_copy_limit", deck_size))
		if tier_copy_limits.has(tier_id):
			limit = int(tier_copy_limits[tier_id])
		if limit < target_limit:
			target_limit = limit
			target_tier = tier_id
	assert_true(target_tier != "", "pool must define a non-leader tier")
	assert_greater(max_copies, 0, "format needs a positive max copy limit")
	var entries_needed := int(deck_size / max_copies)
	assert_greater(entries_needed, 0, "format needs a positive deck size")
	var secondary_entries := mini(int(ceil(float(max_secondary) / float(max_copies))), entries_needed)
	var primary_entries := entries_needed - secondary_entries
	if primary_entries * max_copies < min_primary:
		primary_entries = int(ceil(float(min_primary) / float(max_copies)))
		secondary_entries = entries_needed - primary_entries
	assert_greater_equal(primary_entries, 1, "deck needs primary entries")
	assert_greater_equal(secondary_entries, 1, "shared tier test needs coalition entries")
	var primary_cards: Array = []
	var secondary_cards: Array = []
	for raw_card in content["cards"]:
		var card: Dictionary = raw_card
		var card_factions: Array = card.get("factions", [])
		if card_factions == [primary]:
			primary_cards.append(card)
		elif card_factions == [secondary]:
			secondary_cards.append(card)
	var chosen_primary := _pick_cards_for_entries(primary_cards, primary_entries, target_tier)
	var chosen_secondary := _pick_cards_for_entries(secondary_cards, secondary_entries, target_tier)
	assert_eq(chosen_primary.size(), primary_entries, "enough primary cards to build the over-limit deck")
	assert_eq(chosen_secondary.size(), secondary_entries, "enough secondary cards for the over-limit deck")
	var target_copies := 0
	var over_limit_entries: Array = []
	for card in chosen_primary + chosen_secondary:
		var card_def: Dictionary = card
		over_limit_entries.append({"card": str(card_def.get("id", "")), "count": max_copies})
		if str(card_def.get("tier", "")) == target_tier:
			target_copies += max_copies
	assert_true(
		target_copies > target_limit,
		"selected cards must exceed shared limit %d for %s (got %d)" % [target_limit, target_tier, target_copies]
	)
	var primary_leader := _first_id_for_faction(content["leaders_by_id"], primary)
	var primary_doctrine := _first_id_for_faction(content["doctrines_by_id"], primary)
	assert_true(primary_leader != "" and primary_doctrine != "", "primary faction needs a leader and doctrine")
	var over_limit := {
		"generation": "gen-01",
		"primary_faction": primary,
		"secondary_faction": secondary,
		"leader": primary_leader,
		"doctrine": primary_doctrine,
		"cards": over_limit_entries,
	}
	var result: Dictionary = DeckValidationScript.validate_deck(over_limit, content, format_def)
	assert_false(result.get("ok", true), "exceeding a shared tier copy limit must fail")
	assert_eq(str(result.get("error", "")), "TIER_COPY_LIMIT")
	# A legal deck within every shared tier cap passes, including with a coalition seat declared.
	var manifest := _manifest()
	var legal_source := {}
	for raw_entry in _deck_entries_for_format(manifest, "standard"):
		var entry: Dictionary = raw_entry
		if str(entry.get("primary_faction", "")) == primary:
			legal_source = _load_deck_entry(entry)
			break
	if legal_source.is_empty():
		legal_source = _first_deck(manifest, "standard")
	assert_true(not legal_source.is_empty(), "standard preset deck should load")
	var legal_result: Dictionary = DeckValidationScript.validate_deck(legal_source, content, live_format)
	assert_true(legal_result.get("ok", false), "legal preset deck should pass: %s" % str(legal_result))
	# Live reset presets are mono-faction. Declaring an unsupported coalition seat
	# is rejected by the live format, while the synthetic coalition format still
	# enforces the legacy secondary/dual-unit floor.
	if legal_source.get("secondary_faction", null) == null:
		var illegal_coalition: Dictionary = (legal_source as Dictionary).duplicate(true)
		var legal_primary := str(illegal_coalition.get("primary_faction", primary))
		illegal_coalition["secondary_faction"] = secondary if legal_primary != secondary else primary
		var live_coalition_result: Dictionary = DeckValidationScript.validate_deck(
			illegal_coalition, content, live_format
		)
		assert_eq(
			str(live_coalition_result.get("error", "")),
			"ILLEGAL_FACTION",
			"live mono-faction standard rejects a declared coalition seat"
		)
		var coalition_result: Dictionary = DeckValidationScript.validate_deck(illegal_coalition, content, format_def)
		assert_eq(str(coalition_result.get("error", "")), "COALITION_SECONDARY_UNITS_MIN")
	# A non-leader card using the leader tier is rejected before deckplay.
	var broken: Dictionary = content.duplicate(true)
	var broken_card_id := ""
	for raw_card_entry in legal_source.get("cards", []):
		broken_card_id = str((raw_card_entry as Dictionary).get("card", ""))
		if broken_card_id != "":
			break
	assert_true(broken_card_id != "", "legal deck should contain a card")
	for raw_card in broken["cards"]:
		if str((raw_card as Dictionary).get("id", "")) == broken_card_id:
			(raw_card as Dictionary)["tier"] = "leader"
			break
	var illegal_tier: Dictionary = DeckValidationScript.validate_deck(legal_source, broken, live_format)
	assert_eq(str(illegal_tier.get("error", "")), "ILLEGAL_CARD_TIER")


func test_deck_validation_solo_starter_rules() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var manifest := _manifest()
	var formats: Dictionary = content["formats"]
	var solo: Dictionary = formats["solo_starter"]
	var standard: Dictionary = formats["standard"]
	var solo_entries := _deck_entries_for_format(manifest, "solo_starter")
	var standard_entries := _deck_entries_for_format(manifest, "standard")
	assert_true(not solo_entries.is_empty(), "manifest should list a solo_starter deck")
	assert_true(not standard_entries.is_empty(), "manifest should list a standard deck")
	if solo_entries.is_empty() or standard_entries.is_empty():
		return
	var starter := _load_deck_entry(solo_entries[0] as Dictionary)
	var standard_entry: Dictionary = standard_entries[0]
	for raw_entry in standard_entries:
		if (raw_entry as Dictionary).get("secondary_faction", null) == null:
			standard_entry = raw_entry
			break
	var standard_deck := _load_deck_entry(standard_entry)
	assert_true(not starter.is_empty(), "starter deck should load")
	assert_true(not standard_deck.is_empty(), "standard deck should load")
	if starter.is_empty() or standard_deck.is_empty():
		return
	assert_true(DeckValidationScript.validate_deck(starter, content, solo).get("ok", false))
	assert_true(DeckValidationScript.validate_deck(standard_deck, content, standard).get("ok", false))
	# Standard keeps its accepted 40-card / max 4 contract.
	assert_eq(int(standard.get("deck", {}).get("size", 0)), 40)
	assert_eq(int(standard.get("deck", {}).get("max_copies", 0)), 4)
	var starter_under_standard: Dictionary = DeckValidationScript.validate_deck(starter, content, standard)
	var starter_exceeds_standard := false
	for raw_entry in starter.get("cards", []):
		if int((raw_entry as Dictionary).get("count", 0)) > int(standard["deck"]["max_copies"]):
			starter_exceeds_standard = true
	if starter_exceeds_standard:
		assert_eq(str(starter_under_standard.get("error", "")), "TOO_MANY_COPIES")
	# Standard presets are rejected by solo_starter when they use a disallowed tier.
	var solo_allowed: Array = solo.get("deck", {}).get("allowed_tiers", [])
	var standard_has_disallowed_tier := false
	for raw_entry in standard_deck.get("cards", []):
		var card_def = content["cards_by_id"].get(str((raw_entry as Dictionary).get("card", "")), null)
		if card_def is Dictionary:
			if not solo_allowed.has(str((card_def as Dictionary).get("tier", ""))):
				standard_has_disallowed_tier = true
	if standard_has_disallowed_tier:
		var standard_under_solo: Dictionary = DeckValidationScript.validate_deck(standard_deck, content, solo)
		assert_eq(str(standard_under_solo.get("error", "")), "CARD_TIER_NOT_ALLOWED")
	# A disallowed-tier card in an otherwise allowed deck is rejected by solo_starter.
	var starter_primary := str(starter.get("primary_faction", ""))
	var disallowed_card_id := ""
	for raw_card in content["cards"]:
		var card_def: Dictionary = raw_card
		var card_factions: Array = card_def.get("factions", [])
		if card_factions == [starter_primary] and not solo_allowed.has(str(card_def.get("tier", ""))):
			disallowed_card_id = str(card_def.get("id", ""))
			break
	assert_true(disallowed_card_id != "", "pool needs a card outside solo_starter tiers")
	var tier2_deck: Dictionary = starter.duplicate(true)
	var tier2_cards: Array = tier2_deck.get("cards", [])
	if not tier2_cards.is_empty() and disallowed_card_id != "":
		(tier2_cards[0] as Dictionary)["card"] = disallowed_card_id
		var tier2_result: Dictionary = DeckValidationScript.validate_deck(tier2_deck, content, solo)
		assert_eq(str(tier2_result.get("error", "")), "CARD_TIER_NOT_ALLOWED")
	# More than the solo_starter per-card copy limit is rejected.
	var solo_max_copies := int(solo.get("deck", {}).get("max_copies", 0))
	var too_many: Dictionary = starter.duplicate(true)
	var too_many_cards: Array = too_many.get("cards", [])
	assert_greater_equal(too_many_cards.size(), 2, "starter deck needs two entries for copy-cap test")
	if too_many_cards.size() >= 2 and solo_max_copies > 0 and solo_max_copies < 10:
		(too_many_cards[0] as Dictionary)["count"] = solo_max_copies + 1
		(too_many_cards[1] as Dictionary)["count"] = maxi(1, int((too_many_cards[1] as Dictionary)["count"]) - 1)
		var too_many_result: Dictionary = DeckValidationScript.validate_deck(too_many, content, solo)
		assert_eq(str(too_many_result.get("error", "")), "TOO_MANY_COPIES")
	# solo_starter is mono-faction only.
	var other_faction := ""
	for raw_faction in content["factions"]:
		var faction_id := str((raw_faction as Dictionary).get("id", ""))
		if faction_id != starter_primary:
			other_faction = faction_id
			break
	assert_true(other_faction != "", "need another faction for coalition rejection")
	var coalition: Dictionary = starter.duplicate(true)
	coalition["secondary_faction"] = other_faction
	assert_eq(
		str(DeckValidationScript.validate_deck(coalition, content, solo).get("error", "")),
		"ILLEGAL_FACTION",
	)
	# Format tier-copy and per-tier max-copy overrides are honored.
	var first_card_id := str((starter["cards"][0] as Dictionary).get("card", ""))
	var first_tier_id := str((content["cards_by_id"][first_card_id] as Dictionary).get("tier", ""))
	var tight_solo: Dictionary = solo.duplicate(true)
	tight_solo["deck"]["tier_copy_limits"] = {first_tier_id: int(int(solo["deck"]["size"]) / 2)}
	assert_eq(
		str(DeckValidationScript.validate_deck(starter, content, tight_solo).get("error", "")),
		"TIER_COPY_LIMIT",
	)
	var capped_solo: Dictionary = solo.duplicate(true)
	var first_count := int((starter["cards"][0] as Dictionary).get("count", 1))
	capped_solo["deck"]["tier_max_copies"] = {first_tier_id: maxi(1, first_count - 1)}
	assert_eq(
		str(DeckValidationScript.validate_deck(starter, content, capped_solo).get("error", "")),
		"TOO_MANY_COPIES",
	)
	# Wrong size still fails under solo_starter.
	assert_greater(len(starter.get("cards", [])), 1, "starter deck needs at least two entries")
	var short_starter: Dictionary = starter.duplicate(true)
	var short_cards: Array = short_starter.get("cards", [])
	short_starter["cards"] = short_cards.slice(0, short_cards.size() - 1)
	assert_eq(
		str(DeckValidationScript.validate_deck(short_starter, content, solo).get("error", "")),
		"WRONG_DECK_SIZE",
	)


func test_match_setup_builds_valid_engine_match() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var manifest := _manifest()
	var decks := _two_decks_for_format(manifest, "solo_starter")
	assert_greater_equal(decks.size(), 2, "manifest should list starter decks")
	if decks.size() < 2:
		return
	var deck1: Dictionary = decks[0]
	var deck2: Dictionary = decks[1]
	assert_true(not deck1.is_empty() and not deck2.is_empty(), "starter decks should load")
	var built: Dictionary = (
		MatchSetupScript
		. build_match_config(
			[
				{"name": "P1", "deck_def": deck1},
				{"name": "P2", "deck_def": deck2},
			],
			content,
			{"match_id": "setup_test", "seed": 5}
		)
	)
	assert_true(built.get("ok", false), "match config should build: %s" % str(built.get("error", "")))
	if not built.get("ok", false):
		return
	var engine = GameEngineScript.create_match(built["config"])
	assert_false(engine.state.game_over)
	var start = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(start.get("ok", false), "match should start: %s" % str(start))
	var p1 = engine.state.get_player(0)
	var primary := str(deck1.get("primary_faction", ""))
	var expected_capacity := _expected_start_capacity(content, deck1)
	assert_eq(
		int(p1["resources"][primary]["capacity"]),
		expected_capacity,
		"start capacity equals baseline 1 plus doctrine persistent capacity effects"
	)
	assert_eq(p1["zones"]["leader_zone"].size(), 1)
	var leader: Dictionary = engine.state.card_instances[str(int(p1["leader"]["instance_id"]))]
	assert_eq(str(leader.get("kind", "")), "leader")
	assert_true((leader.get("abilities", []) as Array).size() >= 1, "leader abilities compiled")


func test_match_setup_errors_and_random_first_player() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var manifest := _manifest()
	var decks := _two_decks_for_format(manifest, "solo_starter")
	assert_greater_equal(decks.size(), 2, "manifest should list two starter factions")
	if decks.size() < 2:
		return
	var deck1: Dictionary = decks[0]
	var deck2: Dictionary = decks[1]
	var broken: Dictionary = deck2.duplicate(true)
	broken["leader"] = str(deck1.get("leader", ""))
	var bad: Dictionary = MatchSetupScript.build_match_config([{"deck_def": deck1}, {"deck_def": broken}], content)
	assert_false(bad.get("ok", true))
	assert_eq(str(bad.get("error", "")), "LEADER_FACTION_MISMATCH")
	assert_eq(int(bad.get("seat", -1)), 1)
	var a: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "A", "deck_def": deck1}, {"name": "B", "deck_def": deck2}],
		content,
		{"seed": 42, "random_first_player": true}
	)
	var b: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "A", "deck_def": deck1}, {"name": "B", "deck_def": deck2}],
		content,
		{"seed": 42, "random_first_player": true}
	)
	assert_true(a.get("ok", false) and b.get("ok", false))
	if not (a.get("ok", false) and b.get("ok", false)):
		return
	var ea = GameEngineScript.create_match(a["config"])
	var eb = GameEngineScript.create_match(b["config"])
	assert_true(int(ea.state.first_player_seat) in [0, 1])
	assert_eq(int(ea.state.first_player_seat), int(eb.state.first_player_seat), "random first seat deterministic")


func test_match_setup_uses_deck_declared_format() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var manifest := _manifest()
	var starter_decks := _two_decks_for_format(manifest, "solo_starter")
	var standard_decks := _two_decks_for_format(manifest, "standard")
	assert_greater_equal(starter_decks.size(), 2, "manifest should list two starter decks")
	assert_greater_equal(standard_decks.size(), 2, "manifest should list two standard decks")
	if starter_decks.size() < 2 or standard_decks.size() < 2:
		return
	var starter_a: Dictionary = starter_decks[0]
	var starter_b: Dictionary = starter_decks[1]
	var standard_a: Dictionary = standard_decks[0]
	var standard_b: Dictionary = standard_decks[1]
	assert_true(not starter_a.is_empty() and not standard_a.is_empty(), "decks should load")
	var starter_match: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": starter_a}, {"deck_def": starter_b}], content, {"seed": 3}
	)
	assert_true(
		starter_match.get("ok", false),
		"declared solo_starter starters should build: %s" % str(starter_match.get("error", ""))
	)
	var standard_match: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": standard_a}, {"deck_def": standard_b}], content, {"seed": 3}
	)
	assert_true(
		standard_match.get("ok", false),
		"declared standard presets should build: %s" % str(standard_match.get("error", ""))
	)
	var unknown_format: Dictionary = starter_a.duplicate(true)
	unknown_format["format"] = "unknown_format"
	var unknown_result: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": unknown_format}, {"deck_def": starter_b}], content
	)
	assert_false(unknown_result.get("ok", true))
	assert_eq(str(unknown_result.get("error", "")), "UNKNOWN_FORMAT")
	assert_eq(int(unknown_result.get("seat", -1)), 0)
	# A Standard deck misdeclared as solo_starter is rejected by its declared format.
	var solo_format: Dictionary = content["formats"]["solo_starter"]
	var solo_allowed: Array = solo_format.get("deck", {}).get("allowed_tiers", [])
	var standard_primary := str(standard_a.get("primary_faction", ""))
	var disallowed_card_id := ""
	for raw_card in content["cards"]:
		var card_def: Dictionary = raw_card
		if (card_def.get("factions", []) as Array) == [standard_primary]:
			if not solo_allowed.has(str(card_def.get("tier", ""))):
				disallowed_card_id = str(card_def.get("id", ""))
				break
	assert_true(disallowed_card_id != "", "pool needs a card outside solo_starter tiers")
	var has_disallowed_tier := false
	for raw_entry in standard_a.get("cards", []):
		var card_def = content["cards_by_id"].get(str((raw_entry as Dictionary).get("card", "")), null)
		if card_def is Dictionary and not solo_allowed.has(str((card_def as Dictionary).get("tier", ""))):
			has_disallowed_tier = true
	var misdeclared: Dictionary = standard_a.duplicate(true)
	misdeclared["format"] = "solo_starter"
	if not has_disallowed_tier and disallowed_card_id != "":
		var misdeclared_cards: Array = misdeclared.get("cards", [])
		if not misdeclared_cards.is_empty():
			(misdeclared_cards[0] as Dictionary)["card"] = disallowed_card_id
			(misdeclared_cards[0] as Dictionary)["count"] = mini(
				int((misdeclared_cards[0] as Dictionary).get("count", 1)), int(solo_format["deck"]["max_copies"])
			)
	var misdeclared_result: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": misdeclared}, {"deck_def": starter_b}], content
	)
	assert_false(misdeclared_result.get("ok", true))
	assert_eq(str(misdeclared_result.get("error", "")), "CARD_TIER_NOT_ALLOWED")
	assert_eq(int(misdeclared_result.get("seat", -1)), 0)
	# Legacy decks without a format field still validate against content["format"].
	var legacy_a: Dictionary = standard_a.duplicate(true)
	var legacy_b: Dictionary = standard_b.duplicate(true)
	legacy_a.erase("format")
	legacy_b.erase("format")
	var legacy_result: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": legacy_a}, {"deck_def": legacy_b}], content, {"seed": 3}
	)
	assert_true(
		legacy_result.get("ok", false),
		"legacy deck without format should fall back to standard: %s" % str(legacy_result.get("error", ""))
	)
