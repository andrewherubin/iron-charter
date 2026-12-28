extends "res://tests/framework/test_case.gd"
## Validates the Gen-1 alpha content set against the engine's supported vocabulary.

const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const RngScript = preload("res://src/core/rng.gd")

const FACTIONS := ["industry", "military", "commerce", "government", "underworld"]
const RESOURCES := ["industry", "military", "commerce", "government", "underworld", "generic"]
const CARD_TYPES := ["unit", "infrastructure", "directive", "operation"]
const ABILITY_KINDS := ["static", "triggered", "activated"]
const TRIGGERS := [
	"turn_started",
	"turn_ended",
	"attacked",
	"attack_declared",
	"unit_deployed",
	"infrastructure_deployed",
	"leader_deployed",
	"leader_destroyed",
	"leader_sacrificed",
	"unit_destroyed",
	"card_entered_graveyard",
	"processing_left",
	"unit_sacrificed",
	"permanent_sacrificed",
]
const SOURCE_ZONES := ["battlefield", "graveyard"]
const CONDITIONS := ["destroyed_nontoken", "another_card", "sacrificed_nontoken"]
const OPS := [
	"deal_damage",
	"deal_damage_to_player",
	"draw_cards",
	"gain_life",
	"lose_life",
	"gain_resource_capacity",
	"spend_resource",
	"modify_stats",
	"destroy_permanent",
	"sacrifice",
	"return_to_hand",
	"discard_random",
	"extra_processing",
	"extra_activation",
	"create_token",
	"gain_shield",
	"add_debt",
	"pin_unit",
	"recover_unit",
	"reclaim_processed",
	"move_from_processing",
	"exile",
	"blink",
	"exile_on_death",
	"return_from_exile",
]
const TARGETED_OPS := [
	"deal_damage",
	"deal_damage_to_player",
	"modify_stats",
	"destroy_permanent",
	"sacrifice",
	"return_to_hand",
	"discard_random",
	"add_debt",
	"pin_unit",
	"move_from_processing",
	"exile",
	"blink",
	"exile_on_death",
	"return_from_exile",
]
const CARD_SCOPES := [
	"self",
	"friendly_unit",
	"friendly_leader",
	"friendly_permanent",
	"opposing_unit",
	"any_unit",
	"friendly_infrastructure",
	"opposing_infrastructure",
	"any_infrastructure",
	"any_permanent",
	"friendly_permanent",
	"own_graveyard_card",
	"opponent_graveyard_card",
	"any_graveyard_card",
	"own_exile_card",
	"opponent_exile_card",
	"any_exile_card",
	"own_operation",
	"opponent_operation",
	"own_processed",
	"opposing_processed",
	"any_processed",
]
const PLAYER_SCOPES := [
	"any_player",
	"any_opponent",
	"specific_opponent",
	"teammate",
	"active_player",
	"defending_player",
]
const SCOPES := [
	"self",
	"friendly_unit",
	"friendly_leader",
	"friendly_permanent",
	"opposing_unit",
	"any_unit",
	"friendly_infrastructure",
	"opposing_infrastructure",
	"any_infrastructure",
	"any_permanent",
	"friendly_permanent",
	"own_graveyard_card",
	"opponent_graveyard_card",
	"any_graveyard_card",
	"own_exile_card",
	"opponent_exile_card",
	"any_exile_card",
	"any_player",
	"any_opponent",
	"specific_opponent",
	"teammate",
	"defending_player",
	"active_player",
	"own_operation",
	"opponent_operation",
	"own_processed",
	"opposing_processed",
	"any_processed",
]
const PROCESSING_DESTINATIONS := ["hand", "graveyard", "battlefield", "deck_top"]
const DURATIONS := ["until_end_of_turn", "while_source_on_battlefield", "permanent"]
const TIMINGS := ["development", "combat", "any"]


func _content() -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	return content


func _manifest() -> Dictionary:
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "generation manifest should load")
	if not (manifest is Dictionary):
		return {}
	assert_eq(str((manifest as Dictionary).get("generation", "")), "gen-01", "manifest generation")
	return manifest as Dictionary


func _manifest_entries(manifest: Dictionary, kind: String) -> Array:
	return manifest.get("entries", {}).get(kind, []) as Array


func _load_manifest_deck(manifest: Dictionary, format_id: String, faction: String) -> Dictionary:
	for raw_entry in _manifest_entries(manifest, "decks"):
		var entry: Dictionary = raw_entry
		if str(entry.get("format", "")) != format_id:
			continue
		if str(entry.get("primary_faction", "")) != faction:
			continue
		var file_path := "res://%s" % str(entry.get("file", ""))
		var loaded = ContentDBScript.load_deck_file(file_path)
		if loaded is Dictionary:
			return loaded as Dictionary
		return {}
	return {}


func _starter_factions(manifest: Dictionary) -> Array:
	var out: Array = []
	for raw_entry in _manifest_entries(manifest, "decks"):
		var entry: Dictionary = raw_entry
		if str(entry.get("format", "")) == "solo_starter":
			var faction := str(entry.get("primary_faction", ""))
			if not out.has(faction):
				out.append(faction)
	return out


func _is_number(value: Variant) -> bool:
	return value is int or value is float


func _validate_cost(errors: Array, where: String, cost_obj: Variant, factions: Array) -> void:
	if not (cost_obj is Dictionary):
		errors.append("%s: cost must be an object" % where)
		return
	var cost_dict: Dictionary = cost_obj
	if not _is_number(cost_dict.get("generic", null)) or int(cost_dict.get("generic", -1)) < 0:
		errors.append("%s: invalid generic cost" % where)
	var pips = cost_dict.get("pips", {})
	if not (pips is Dictionary):
		errors.append("%s: pips must be an object" % where)
		return
	for key in pips.keys():
		if not FACTIONS.has(str(key)):
			errors.append("%s: unknown pip faction '%s'" % [where, str(key)])
		if not factions.has(str(key)):
			errors.append("%s: pip faction '%s' not on definition" % [where, str(key)])
		if not _is_number(pips[key]) or int(pips[key]) < 0:
			errors.append("%s: invalid pip count for '%s'" % [where, str(key)])


func _validate_effect(errors: Array, where: String, effect: Dictionary) -> void:
	var op := str(effect.get("op", ""))
	if not OPS.has(op):
		errors.append("%s: unsupported op '%s'" % [where, op])
		return
	var each := bool(effect.get("each", false))
	if each and not TARGETED_OPS.has(op):
		errors.append("%s: each is only valid on targeted ops" % where)
	var target = effect.get("target", null)
	var scope := ""
	if target is Dictionary:
		scope = str((target as Dictionary).get("scope", ""))
	if TARGETED_OPS.has(op):
		if not (target is Dictionary) or not SCOPES.has(scope):
			errors.append("%s: %s requires a supported target scope" % [where, op])
	if op in ["deal_damage", "deal_damage_to_player", "gain_life", "lose_life"]:
		if int(effect.get("amount", 0)) <= 0:
			errors.append("%s: %s needs a positive amount" % [where, op])
	elif op == "draw_cards":
		if int(effect.get("count", 0)) <= 0:
			errors.append("%s: draw_cards needs a positive count" % where)
	elif op in ["gain_resource_capacity", "spend_resource"]:
		if int(effect.get("amount", 0)) <= 0:
			errors.append("%s: %s needs a positive amount" % [where, op])
		if not RESOURCES.has(str(effect.get("faction", ""))):
			errors.append("%s: %s needs a valid resource" % [where, op])
	elif op in ["gain_shield", "add_debt"]:
		if int(effect.get("amount", 0)) <= 0:
			errors.append("%s: %s needs a positive amount" % [where, op])
	elif op == "create_token":
		if str(effect.get("token", "")) == "":
			errors.append("%s: create_token needs a token id" % where)
		if int(effect.get("count", 1)) <= 0:
			errors.append("%s: create_token needs a positive count" % where)
	elif op == "recover_unit":
		if int(effect.get("count", 1)) <= 0:
			errors.append("%s: recover_unit needs a positive count" % where)
	elif op == "reclaim_processed":
		if int(effect.get("count", 1)) <= 0:
			errors.append("%s: reclaim_processed needs a positive count" % where)
		if not PROCESSING_DESTINATIONS.has(str(effect.get("destination", "hand"))):
			errors.append("%s: reclaim_processed needs a supported destination" % where)
	elif op == "move_from_processing":
		if not PROCESSING_DESTINATIONS.has(str(effect.get("destination", "hand"))):
			errors.append("%s: move_from_processing needs a supported destination" % where)
	elif op == "modify_stats":
		var power := int(effect.get("power", 0))
		var toughness := int(effect.get("toughness", 0))
		if power == 0 and toughness == 0:
			errors.append("%s: modify_stats must change stats" % where)
		if not DURATIONS.has(str(effect.get("duration", ""))):
			errors.append("%s: modify_stats needs a supported duration" % where)
		if not CARD_SCOPES.has(scope):
			errors.append("%s: modify_stats needs a card scope" % where)
	elif op == "deal_damage_to_player" or op == "discard_random" or op == "add_debt":
		if not PLAYER_SCOPES.has(scope):
			errors.append("%s: %s needs a player scope" % [where, op])
	elif (
		op == "deal_damage"
		or op == "destroy_permanent"
		or op == "return_to_hand"
		or op == "pin_unit"
		or op == "move_from_processing"
	):
		if not CARD_SCOPES.has(scope):
			errors.append("%s: %s needs a card scope" % [where, op])
	elif op == "sacrifice":
		if not CARD_SCOPES.has(scope) or scope in ["own_operation", "opponent_operation"]:
			errors.append("%s: sacrifice needs a permanent target scope" % where)
	elif op in ["exile", "blink", "exile_on_death", "return_from_exile"]:
		if not CARD_SCOPES.has(scope):
			errors.append("%s: %s needs a card scope" % [where, op])
		if op == "exile_on_death":
			var duration := str(effect.get("duration", "permanent"))
			if not DURATIONS.has(duration):
				errors.append("%s: exile_on_death needs a supported duration" % where)


func _validate_ability(errors: Array, where: String, ability: Dictionary, owner_kind: String) -> void:
	var kind := str(ability.get("kind", ""))
	if not ABILITY_KINDS.has(kind):
		errors.append("%s: unsupported ability kind '%s'" % [where, kind])
	var condition = ability.get("condition", null)
	if condition != null and str(condition) != "" and not CONDITIONS.has(str(condition)):
		errors.append("%s: unsupported condition '%s'" % [where, str(condition)])
	var source_zone = ability.get("source_zone", null)
	if source_zone != null:
		if not SOURCE_ZONES.has(str(source_zone)):
			errors.append("%s: unsupported source_zone '%s'" % [where, str(source_zone)])
		elif str(source_zone) == "graveyard":
			if kind != "triggered":
				errors.append("%s: graveyard source_zone requires a triggered ability" % where)
			if owner_kind in ["leader", "token", "directive", "operation"]:
				errors.append("%s: %s cannot use graveyard source_zone" % [where, owner_kind])
	var effects: Array = ability.get("effects", [])
	if effects.is_empty():
		errors.append("%s: ability has no effects" % where)
	var targeted_count := 0
	for raw_effect in effects:
		if not (raw_effect is Dictionary):
			errors.append("%s: effect must be an object" % where)
			continue
		var effect: Dictionary = raw_effect
		_validate_effect(errors, where, effect)
		if TARGETED_OPS.has(str(effect.get("op", ""))) and not bool(effect.get("each", false)):
			targeted_count += 1
	if targeted_count > 1:
		errors.append("%s: more than one targeted effect is unsupported" % where)
	if kind == "static":
		if (
			ability.get("trigger", null) != null
			or ability.get("cost", null) != null
			or ability.get("timing", null) != null
		):
			errors.append("%s: static ability may not have trigger, cost, or timing" % where)
		for raw_static in effects:
			if raw_static is Dictionary and str((raw_static as Dictionary).get("op", "")) != "modify_stats":
				errors.append("%s: static abilities only support modify_stats" % where)
	elif kind == "triggered":
		if not TRIGGERS.has(str(ability.get("trigger", ""))):
			errors.append("%s: unsupported trigger '%s'" % [where, str(ability.get("trigger", ""))])
		if ability.get("cost", null) != null or ability.get("timing", null) != null:
			errors.append("%s: triggered ability may not have cost or timing" % where)
	elif kind == "activated":
		if not TIMINGS.has(str(ability.get("timing", ""))):
			errors.append("%s: unsupported timing '%s'" % [where, str(ability.get("timing", ""))])
		var cost_obj = ability.get("cost", null)
		if owner_kind == "directive":
			if cost_obj != null:
				errors.append("%s: directive ability cost must be null" % where)
		elif not (cost_obj is Dictionary):
			errors.append("%s: activated ability requires a cost object" % where)
		else:
			_validate_cost(errors, where, cost_obj, FACTIONS)


func _validate_card(errors: Array, card_def: Dictionary) -> void:
	var card_id := str(card_def.get("id", "?"))
	var ctype := str(card_def.get("type", ""))
	var factions: Array = card_def.get("factions", [])
	if not CARD_TYPES.has(ctype):
		errors.append("%s: unsupported card type '%s'" % [card_id, ctype])
	if factions.is_empty() or factions.size() > 2:
		errors.append("%s: factions must contain one or two entries" % card_id)
	_validate_cost(errors, card_id, card_def.get("cost", null), factions)
	var abilities: Array = card_def.get("abilities", [])
	var keywords: Array = card_def.get("keywords", [])
	if not keywords.is_empty() and ctype in ["directive", "operation"]:
		errors.append("%s: keywords are only supported on units, infrastructure, and leaders" % card_id)
	var rules_text := str(card_def.get("rules_text", ""))
	if ctype == "unit":
		var stats = card_def.get("stats", null)
		if not (stats is Dictionary):
			errors.append("%s: unit requires stats" % card_id)
		elif int(stats.get("power", -1)) < 0 or int(stats.get("toughness", 0)) < 1:
			errors.append("%s: unit stats out of range" % card_id)
		if abilities.size() > 8:
			errors.append("%s: too many abilities" % card_id)
		if not abilities.is_empty() and rules_text.is_empty():
			errors.append("%s: unit with abilities needs rules text" % card_id)
		for ability in abilities:
			if ability is Dictionary:
				_validate_ability(errors, card_id, ability, "unit")
	elif ctype in ["infrastructure", "directive", "operation"]:
		if card_def.get("stats", null) != null:
			errors.append("%s: %s must have null stats" % [card_id, ctype])
		if rules_text.is_empty():
			errors.append("%s: %s requires rules text" % [card_id, ctype])
		if ctype == "directive":
			if abilities.size() != 1:
				errors.append("%s: directive must have exactly one ability" % card_id)
			for ability in abilities:
				if ability is Dictionary:
					if str(ability.get("kind", "")) != "activated" or str(ability.get("timing", "")) != "development":
						errors.append("%s: directive ability must be activated/development" % card_id)
					_validate_ability(errors, card_id, ability, "directive")
		elif ctype == "operation":
			if abilities.size() != 1:
				errors.append("%s: operation must have exactly one ability" % card_id)
			for ability in abilities:
				if ability is Dictionary:
					if str(ability.get("kind", "")) != "triggered":
						errors.append("%s: operation ability must be triggered" % card_id)
					_validate_ability(errors, card_id, ability, "operation")
		else:
			if abilities.is_empty() and keywords.is_empty():
				errors.append("%s: infrastructure requires at least one ability or keyword" % card_id)
			for ability in abilities:
				if ability is Dictionary:
					_validate_ability(errors, card_id, ability, "infrastructure")


func _validate_leader(errors: Array, leader_def: Dictionary) -> void:
	var leader_id := str(leader_def.get("id", "?"))
	var faction := str(leader_def.get("faction", ""))
	if not FACTIONS.has(faction):
		errors.append("%s: invalid leader faction" % leader_id)
	_validate_cost(errors, leader_id, leader_def.get("cost", null), [faction])
	var stats = leader_def.get("stats", null)
	if not (stats is Dictionary) or int(stats.get("power", -1)) < 0 or int(stats.get("toughness", 0)) < 1:
		errors.append("%s: leader requires valid stats" % leader_id)
	var abilities: Array = leader_def.get("abilities", [])
	var keywords: Array = leader_def.get("keywords", [])
	if abilities.is_empty() and keywords.is_empty():
		errors.append("%s: leader needs at least one ability or keyword" % leader_id)
	for ability in abilities:
		if ability is Dictionary:
			_validate_ability(errors, leader_id, ability, "leader")


func _validate_doctrine(errors: Array, doctrine_def: Dictionary) -> void:
	var doctrine_id := str(doctrine_def.get("id", "?"))
	var faction := str(doctrine_def.get("faction", ""))
	if not FACTIONS.has(faction):
		errors.append("%s: invalid doctrine faction" % doctrine_id)
	if str(doctrine_def.get("rules_text", "")).is_empty():
		errors.append("%s: doctrine requires rules text" % doctrine_id)
	var persistent: Dictionary = doctrine_def.get("persistent_effect", {})
	var persistent_effects: Array = persistent.get("effects", [])
	if persistent_effects.is_empty():
		errors.append("%s: doctrine requires persistent effects" % doctrine_id)
	for raw_effect in persistent_effects:
		if not (raw_effect is Dictionary):
			errors.append("%s: persistent effect must be an object" % doctrine_id)
			continue
		var effect: Dictionary = raw_effect
		var op := str(effect.get("op", ""))
		if op == "gain_resource_capacity":
			if int(effect.get("amount", 0)) <= 0 or not RESOURCES.has(str(effect.get("faction", ""))):
				errors.append("%s: invalid persistent capacity effect" % doctrine_id)
		elif op == "gain_life":
			if int(effect.get("amount", 0)) <= 0:
				errors.append("%s: invalid persistent life effect" % doctrine_id)
		elif op == "draw_cards":
			_validate_effect(errors, doctrine_id, effect)
		elif op == "gain_shield":
			if int(effect.get("amount", 0)) <= 0:
				errors.append("%s: invalid persistent shield effect" % doctrine_id)
		elif op == "create_token":
			_validate_effect(errors, doctrine_id, effect)
		elif op == "modify_stats":
			_validate_effect(errors, doctrine_id, effect)
			var target_raw = effect.get("target", {})
			var target_scope := ""
			if target_raw is Dictionary:
				target_scope = str((target_raw as Dictionary).get("scope", ""))
			if target_scope not in ["friendly_unit", "friendly_leader"]:
				errors.append("%s: persistent modify_stats must target friendly units/leaders" % doctrine_id)
			if str(effect.get("duration", "")) != "while_source_on_battlefield":
				errors.append("%s: persistent modify_stats needs while_source_on_battlefield duration" % doctrine_id)
		else:
			errors.append("%s: unsupported persistent op '%s'" % [doctrine_id, op])
	var activated: Dictionary = doctrine_def.get("activated_ability", {})
	if str(activated.get("kind", "")) != "activated" or str(activated.get("timing", "")) != "development":
		errors.append("%s: doctrine activated ability must be activated/development" % doctrine_id)
	if not bool(activated.get("once_per_turn", false)):
		errors.append("%s: doctrine activated ability must be once_per_turn" % doctrine_id)
	_validate_ability(errors, doctrine_id, activated, "doctrine")


func _vocabulary_errors(content: Dictionary) -> Array:
	var errors: Array = []
	for card_def in content.get("cards", []):
		if card_def is Dictionary:
			_validate_card(errors, card_def)
	for leader_def in content.get("leaders", []):
		if leader_def is Dictionary:
			_validate_leader(errors, leader_def)
	for doctrine_def in content.get("doctrines", []):
		if doctrine_def is Dictionary:
			_validate_doctrine(errors, doctrine_def)
	for keyword_def in content.get("keywords", []):
		if keyword_def is Dictionary:
			var template = _resolve_amount(keyword_def.get("ability_template", {}), 1)
			if template is Dictionary:
				var template_dict: Dictionary = template
				_validate_ability(errors, "keyword %s" % str(keyword_def.get("id", "?")), template_dict, "keyword")
			else:
				errors.append("keyword %s: missing ability template" % str(keyword_def.get("id", "?")))
	return errors


func _resolve_amount(value: Variant, amount: int) -> Variant:
	if value is String:
		var text := str(value)
		if text == "{amount}":
			return amount
		return text.replace("{amount}", str(amount))
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(_resolve_amount(item, amount))
		return out
	if value is Dictionary:
		var out_dict: Dictionary = {}
		for key in (value as Dictionary).keys():
			out_dict[key] = _resolve_amount((value as Dictionary)[key], amount)
		return out_dict
	return value


func test_content_counts_and_faction_coverage() -> void:
	var content := _content()
	var manifest := _manifest()
	var counts: Dictionary = manifest.get("counts", {})
	assert_eq((content["leaders"] as Array).size(), int(counts.get("leaders", -1)), "leader count matches manifest")
	assert_eq(
		(content["doctrines"] as Array).size(), int(counts.get("doctrines", -1)), "doctrine count matches manifest"
	)
	assert_eq((content["cards"] as Array).size(), int(counts.get("cards", -1)), "card count matches manifest")
	assert_eq((content["tokens"] as Array).size(), int(counts.get("tokens", -1)), "token count matches manifest")
	assert_eq((content["keywords"] as Array).size(), int(counts.get("keywords", -1)), "keyword count matches manifest")
	assert_eq((content["factions"] as Array).size(), int(counts.get("factions", -1)), "factions match manifest")
	var tiers: Array = content.get("tiers", [])
	assert_eq(tiers.size(), int(counts.get("tiers", -1)), "tier count matches manifest")
	var tier_ids: Array = []
	var top_rank := 0
	var top_tier := ""
	for raw_tier in tiers:
		var tier_def: Dictionary = raw_tier
		tier_ids.append(str(tier_def.get("id", "")))
		var rank := int(tier_def.get("rank", 0))
		if rank > top_rank:
			top_rank = rank
			top_tier = str(tier_def.get("id", ""))
	assert_eq(top_tier, "leader", "highest tier must be the leader tier")
	assert_true(tier_ids.has("leader"), "leader tier must be defined")
	for raw_card_def in content["cards"]:
		var card_def: Dictionary = raw_card_def
		var card_tier := str(card_def.get("tier", ""))
		assert_true(tier_ids.has(card_tier), "card tier must reference tiers.json")
		assert_ne(card_tier, "leader", "only Leaders may use the leader tier")
	for raw_leader_def in content["leaders"]:
		assert_eq(str((raw_leader_def as Dictionary).get("tier", "")), "leader")
	var leaders_by_faction: Dictionary = counts.get("leaders_by_faction", {})
	var doctrines_by_faction: Dictionary = counts.get("doctrines_by_faction", {})
	var cards_by_faction: Dictionary = counts.get("cards_by_faction", {})
	for raw_faction in content["factions"]:
		var faction := str((raw_faction as Dictionary).get("id", ""))
		var leader_count := 0
		var doctrine_count := 0
		var card_count := 0
		for raw_leader in content["leaders"]:
			if str((raw_leader as Dictionary).get("faction", "")) == faction:
				leader_count += 1
		for raw_doctrine in content["doctrines"]:
			if str((raw_doctrine as Dictionary).get("faction", "")) == faction:
				doctrine_count += 1
		for raw_card in content["cards"]:
			var factions: Array = (raw_card as Dictionary).get("factions", [])
			if factions.has(faction):
				card_count += 1
		assert_eq(leader_count, int(leaders_by_faction.get(faction, -1)), "%s leaders match manifest" % faction)
		assert_eq(doctrine_count, int(doctrines_by_faction.get(faction, -1)), "%s doctrines match manifest" % faction)
		assert_eq(card_count, int(cards_by_faction.get(faction, -1)), "%s cards match manifest" % faction)
		assert_true(leader_count >= 1, "%s should define at least one leader" % faction)
		assert_true(doctrine_count >= 1, "%s should define at least one doctrine" % faction)
		assert_true(card_count >= 1, "%s should define at least one card" % faction)
	var manifest_card_ids := {}
	for raw_entry in _manifest_entries(manifest, "cards"):
		manifest_card_ids[str((raw_entry as Dictionary).get("id", ""))] = true
	for raw_card in content["cards"]:
		assert_true(manifest_card_ids.has(str((raw_card as Dictionary).get("id", ""))), "card listed in manifest")
	var manifest_keyword_ids := {}
	for raw_entry in _manifest_entries(manifest, "keywords"):
		manifest_keyword_ids[str((raw_entry as Dictionary).get("id", ""))] = true
	for raw_keyword in content["keywords"]:
		assert_true(
			manifest_keyword_ids.has(str((raw_keyword as Dictionary).get("id", ""))), "keyword listed in manifest"
		)


func test_all_definitions_use_supported_vocabulary() -> void:
	var content := _content()
	var errors := _vocabulary_errors(content)
	var detail := " | ".join(errors.slice(0, 8))
	assert_true(errors.is_empty(), "unsupported vocabulary found (%d): %s" % [errors.size(), detail])


func test_definitions_convert_through_content_runtime() -> void:
	var content := _content()
	var errors: Array = []
	for card_def in content["cards"]:
		var rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(card_def, content.get("keywords_by_id", {}))
		var card_id := str(card_def.get("id", ""))
		var ctype := str(card_def.get("type", ""))
		if str(rt.get("card_id", "")) != card_id or str(rt.get("kind", "")) != ctype:
			errors.append("%s: runtime identity mismatch" % card_id)
		if ctype == "directive":
			if (rt.get("effects", []) as Array).is_empty():
				errors.append("%s: directive compiled without effects" % card_id)
		elif ctype == "operation":
			if not TRIGGERS.has(str(rt.get("trigger", ""))):
				errors.append("%s: operation trigger did not compile" % card_id)
			if (rt.get("effects", []) as Array).is_empty():
				errors.append("%s: operation compiled without effects" % card_id)
		else:
			var expected_count: int = (card_def.get("abilities", []) as Array).size()
			expected_count += (card_def.get("keywords", []) as Array).size()
			if (rt.get("abilities", []) as Array).size() != expected_count:
				errors.append("%s: ability count mismatch after compile" % card_id)
		if ctype == "unit":
			var stats: Dictionary = card_def.get("stats", {})
			if int(rt.get("power", -1)) != int(stats.get("power", -2)):
				errors.append("%s: power mismatch after compile" % card_id)
			if int(rt.get("toughness", -1)) != int(stats.get("toughness", -2)):
				errors.append("%s: toughness mismatch after compile" % card_id)
	for leader_def in content["leaders"]:
		var leader_rt: Dictionary = ContentRuntimeScript.leader_def_to_runtime(
			leader_def, content.get("keywords_by_id", {})
		)
		var leader_id := str(leader_def.get("id", ""))
		if str(leader_rt.get("kind", "")) != "leader" or str(leader_rt.get("card_id", "")) != leader_id:
			errors.append("%s: leader runtime identity mismatch" % leader_id)
		var leader_expected: int = (leader_def.get("abilities", []) as Array).size()
		leader_expected += (leader_def.get("keywords", []) as Array).size()
		if (leader_rt.get("abilities", []) as Array).size() != leader_expected:
			errors.append("%s: leader abilities did not compile" % leader_id)
	for doctrine_def in content["doctrines"]:
		var doctrine_rt: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(doctrine_def)
		var doctrine_id := str(doctrine_def.get("id", ""))
		if (doctrine_rt.get("persistent_effects", []) as Array).is_empty():
			errors.append("%s: persistent effects did not compile" % doctrine_id)
		if (doctrine_rt.get("effects", []) as Array).is_empty():
			errors.append("%s: activated effects did not compile" % doctrine_id)
		if not (doctrine_rt.get("cost", null) is Dictionary):
			errors.append("%s: doctrine cost did not compile" % doctrine_id)
	var detail := " | ".join(errors.slice(0, 8))
	assert_true(errors.is_empty(), "content runtime conversion problems (%d): %s" % [errors.size(), detail])


func test_no_placeholder_or_noop_abilities() -> void:
	var content := _content()
	var errors: Array = []
	var defs: Array = []
	defs.append_array(content["cards"])
	defs.append_array(content["leaders"])
	for raw_def in defs:
		var def: Dictionary = raw_def
		var def_id := str(def.get("id", "?"))
		if str(def.get("rules_text", "")) == "A proven leader on the field.":
			errors.append("%s: placeholder rules text" % def_id)
		for raw_ability in def.get("abilities", []):
			if not (raw_ability is Dictionary):
				continue
			var ability: Dictionary = raw_ability
			if str(ability.get("name", "")) == "Charter Mark" or str(ability.get("name", "")) == "Field Ready":
				errors.append("%s: placeholder ability name" % def_id)
			for raw_effect in ability.get("effects", []):
				if not (raw_effect is Dictionary):
					continue
				var effect: Dictionary = raw_effect
				var op := str(effect.get("op", ""))
				if op in ["deal_damage", "deal_damage_to_player", "gain_life", "lose_life", "gain_resource_capacity"]:
					if int(effect.get("amount", 0)) <= 0:
						errors.append("%s: no-op %s amount" % [def_id, op])
				if op == "draw_cards" and int(effect.get("count", 0)) <= 0:
					errors.append("%s: no-op draw_cards count" % def_id)
				if op == "modify_stats" and int(effect.get("power", 0)) == 0 and int(effect.get("toughness", 0)) == 0:
					errors.append("%s: no-op modify_stats" % def_id)
				if str(ability.get("kind", "")) == "static" and op != "modify_stats":
					errors.append("%s: non-functional static op '%s'" % [def_id, op])
		if str(def.get("type", "")) == "unit" and (def.get("abilities", []) as Array).is_empty():
			if int((def.get("stats", {}) as Dictionary).get("power", 0)) <= 0:
				errors.append("%s: ability-less unit has no power" % def_id)
	var detail := " | ".join(errors.slice(0, 8))
	assert_true(errors.is_empty(), "placeholder/no-op abilities found (%d): %s" % [errors.size(), detail])


func _load_deck_entry(entry: Dictionary) -> Dictionary:
	var file_path := "res://%s" % str(entry.get("file", ""))
	var loaded = ContentDBScript.load_deck_file(file_path)
	if loaded is Dictionary:
		return loaded as Dictionary
	return {}


func _deck_shape_errors(
	content: Dictionary, deck_def: Dictionary, format_def: Dictionary, faction: String, errors: Array, label: String
) -> void:
	var leader_id := str(deck_def.get("leader", ""))
	var doctrine_id := str(deck_def.get("doctrine", ""))
	var leader_def = content["leaders_by_id"].get(leader_id, null)
	var doctrine_def = content["doctrines_by_id"].get(doctrine_id, null)
	if not (leader_def is Dictionary) or str(leader_def.get("faction", "")) != faction:
		errors.append("%s: leader reference invalid" % label)
	if not (doctrine_def is Dictionary) or str(doctrine_def.get("faction", "")) != faction:
		errors.append("%s: doctrine reference invalid" % label)
	var rules: Dictionary = format_def.get("deck", {})
	var size := int(rules.get("size", 40))
	var default_max := int(rules.get("max_copies", 3))
	var tier_max: Dictionary = rules.get("tier_max_copies", {})
	var allowed_tiers = rules.get("allowed_tiers", null)
	var total := 0
	for raw_entry in deck_def.get("cards", []):
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry
		var card_id := str(entry.get("card", ""))
		var count := int(entry.get("count", 0))
		total += count
		var card_def = content["cards_by_id"].get(card_id, null)
		if not (card_def is Dictionary):
			errors.append("%s: unknown card '%s'" % [label, card_id])
			continue
		var factions: Array = (card_def as Dictionary).get("factions", [])
		if not factions.has(faction):
			errors.append("%s: card '%s' does not belong to %s" % [label, card_id, faction])
		var tier_id := str((card_def as Dictionary).get("tier", ""))
		if allowed_tiers is Array and not (allowed_tiers as Array).has(tier_id):
			errors.append("%s: card '%s' tier '%s' is not allowed" % [label, card_id, tier_id])
		var card_max := default_max
		if tier_max is Dictionary and tier_max.has(tier_id):
			card_max = int(tier_max[tier_id])
		if count > card_max:
			errors.append("%s: card '%s' has %d copies (max %d)" % [label, card_id, count, card_max])
	if total != size:
		errors.append("%s: deck has %d cards, expected %d" % [label, total, size])


func _starter_deck_errors(content: Dictionary, manifest: Dictionary, faction: String) -> Array:
	var errors: Array = []
	var entry: Dictionary = {}
	for raw_entry in _manifest_entries(manifest, "decks"):
		var candidate: Dictionary = raw_entry
		if str(candidate.get("format", "")) == "solo_starter" and str(candidate.get("primary_faction", "")) == faction:
			entry = candidate
			break
	if entry.is_empty():
		errors.append("%s: no solo_starter deck listed in manifest" % faction)
		return errors
	var deck_def := _load_deck_entry(entry)
	if deck_def.is_empty():
		errors.append("%s: starter deck failed to load" % faction)
		return errors
	var solo_format: Dictionary = content.get("formats", {}).get("solo_starter", {})
	if solo_format.is_empty():
		errors.append("%s: solo_starter format missing" % faction)
		return errors
	var validation: Dictionary = DeckValidationScript.validate_deck(deck_def, content, solo_format)
	if not validation.get("ok", false):
		errors.append("%s: deck validation failed: %s" % [faction, str(validation.get("error", ""))])
	if str(deck_def.get("format", "")) != "solo_starter":
		errors.append("%s: starter deck must declare solo_starter format" % faction)
	if str(deck_def.get("primary_faction", "")) != faction:
		errors.append("%s: primary faction mismatch" % faction)
	var solo_rules: Dictionary = solo_format.get("deck", {})
	if bool(solo_rules.get("mono_faction", false)) and deck_def.get("secondary_faction", null) != null:
		errors.append("%s: starter deck must be mono-faction" % faction)
	_deck_shape_errors(content, deck_def, solo_format, faction, errors, faction)
	return errors


func test_starter_decks_validate_and_match_manifest() -> void:
	var content := _content()
	var manifest := _manifest()
	var errors: Array = []
	var starter_factions := _starter_factions(manifest)
	assert_true(not starter_factions.is_empty(), "manifest should list at least one solo_starter deck")
	for raw_faction in content["factions"]:
		var faction := str((raw_faction as Dictionary).get("id", ""))
		if not starter_factions.has(faction):
			errors.append("%s: no solo_starter deck listed in manifest" % faction)
	for faction in starter_factions:
		errors.append_array(_starter_deck_errors(content, manifest, str(faction)))
	var detail := " | ".join(errors.slice(0, 8))
	assert_true(errors.is_empty(), "starter deck problems (%d): %s" % [errors.size(), detail])


func test_standard_preset_decks_validate_under_standard() -> void:
	var content := _content()
	var manifest := _manifest()
	var formats: Dictionary = content.get("formats", {})
	var standard_format: Dictionary = formats.get("standard", {})
	var solo_format: Dictionary = formats.get("solo_starter", {})
	var errors: Array = []
	var standard_entries: Array = []
	for raw_entry in _manifest_entries(manifest, "decks"):
		var entry: Dictionary = raw_entry
		if str(entry.get("format", "")) == "standard":
			standard_entries.append(entry)
	if standard_entries.is_empty():
		errors.append("manifest lists no standard preset decks")
	for raw_entry in standard_entries:
		var entry: Dictionary = raw_entry
		var faction := str(entry.get("primary_faction", ""))
		var deck_def := _load_deck_entry(entry)
		if deck_def.is_empty():
			errors.append("%s: standard preset failed to load" % faction)
			continue
		if str(deck_def.get("format", "")) != "standard":
			errors.append("%s: standard preset must declare standard format" % faction)
		var validation: Dictionary = DeckValidationScript.validate_deck(deck_def, content, standard_format)
		if not validation.get("ok", false):
			errors.append("%s: standard preset failed validation: %s" % [faction, str(validation.get("error", ""))])
		_deck_shape_errors(content, deck_def, standard_format, faction, errors, "%s standard" % faction)
		var solo_rules: Dictionary = solo_format.get("deck", {})
		var allowed_tiers = solo_rules.get("allowed_tiers", null)
		var has_disallowed_tier := false
		for raw_card_entry in deck_def.get("cards", []):
			if not (raw_card_entry is Dictionary):
				continue
			var card_def = content["cards_by_id"].get(str((raw_card_entry as Dictionary).get("card", "")), null)
			if card_def is Dictionary and allowed_tiers is Array:
				if not (allowed_tiers as Array).has(str((card_def as Dictionary).get("tier", ""))):
					has_disallowed_tier = true
		if has_disallowed_tier:
			var solo_validation: Dictionary = DeckValidationScript.validate_deck(deck_def, content, solo_format)
			if str(solo_validation.get("error", "")) != "CARD_TIER_NOT_ALLOWED":
				errors.append(
					(
						"%s: standard preset must be rejected by solo_starter, got %s"
						% [faction, str(solo_validation.get("error", ""))]
					)
				)
	var detail := " | ".join(errors.slice(0, 8))
	assert_true(errors.is_empty(), "standard preset problems (%d): %s" % [errors.size(), detail])


func _run_engine_match(
	content: Dictionary, manifest: Dictionary, faction_a: String, faction_b: String, seed: int, max_actions: int
) -> Dictionary:
	var deck_a: Dictionary = _load_manifest_deck(manifest, "solo_starter", faction_a)
	var deck_b: Dictionary = _load_manifest_deck(manifest, "solo_starter", faction_b)
	if deck_a.is_empty() or deck_b.is_empty():
		return {
			"ok": false,
			"error": "missing solo_starter deck in manifest for %s or %s" % [faction_a, faction_b],
			"actions": 0,
			"hash": "",
		}
	var built: Dictionary = (
		MatchSetupScript
		. build_match_config(
			[
				{"name": "Alpha", "deck_def": deck_a},
				{"name": "Beta", "deck_def": deck_b},
			],
			content,
			{"match_id": "alpha_%s_vs_%s_%d" % [faction_a, faction_b, seed], "seed": seed}
		)
	)
	if not built.get("ok", false):
		return {"ok": false, "error": "build failed: %s" % str(built.get("error", "")), "actions": 0, "hash": ""}
	var engine = GameEngineScript.create_match(built["config"])
	var picker = RngScript.new(seed ^ 0x9E3779B9)
	var actions := 0
	var guard := 0
	var error_text := ""
	while not engine.state.game_over and actions < max_actions and guard < max_actions * 4:
		guard += 1
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		var filtered: Array = []
		for action in legal:
			if str((action as Dictionary).get("type", "")) != "concede":
				filtered.append(action)
		if filtered.is_empty():
			break
		var idx := 0
		if filtered.size() > 1:
			idx = picker.next_int(0, filtered.size() - 1)
		var chosen: Dictionary = (filtered[idx] as Dictionary).duplicate(true)
		chosen["action_id"] = engine.state.next_action_id
		var result: Dictionary = engine.submit_action(chosen)
		if not result.get("ok", false):
			error_text = "%s on %s" % [str(result.get("error", "")), JSON.stringify(chosen)]
			break
		actions += 1
	return {
		"ok": error_text == "",
		"error": error_text,
		"actions": actions,
		"game_over": engine.state.game_over,
		"hash": engine.state.state_hash(),
	}


func test_starter_deck_match_via_match_setup_is_deterministic() -> void:
	var content := _content()
	var manifest := _manifest()
	var starter_factions := _starter_factions(manifest)
	assert_greater_equal(starter_factions.size(), 2, "deterministic match needs two starter decks")
	var faction_a := str(starter_factions[0])
	var faction_b := str(starter_factions[1])
	var first: Dictionary = _run_engine_match(content, manifest, faction_a, faction_b, 11, 500)
	var second: Dictionary = _run_engine_match(content, manifest, faction_a, faction_b, 11, 500)
	assert_true(first.get("ok", false), "first deterministic match failed: %s" % str(first.get("error", "")))
	assert_true(second.get("ok", false), "second deterministic match failed: %s" % str(second.get("error", "")))
	assert_true(int(first.get("actions", 0)) > 10, "match should make meaningful progress")
	assert_eq(str(first.get("hash", "")), str(second.get("hash", "")), "same seed must produce identical state hash")
	assert_eq(int(first.get("actions", 0)), int(second.get("actions", 0)), "same seed must take identical actions")


func test_every_starter_deck_plays_in_engine() -> void:
	var content := _content()
	var manifest := _manifest()
	var starter_factions := _starter_factions(manifest)
	assert_true(not starter_factions.is_empty(), "manifest should list starter decks")
	var pairings: Array = []
	for index in starter_factions.size():
		var next_index := (index + 1) % starter_factions.size()
		pairings.append([str(starter_factions[index]), str(starter_factions[next_index])])
	var errors: Array = []
	for pairing in pairings:
		var result: Dictionary = _run_engine_match(content, manifest, str(pairing[0]), str(pairing[1]), 23, 180)
		if not result.get("ok", false):
			errors.append("%s vs %s: %s" % [pairing[0], pairing[1], str(result.get("error", ""))])
		elif int(result.get("actions", 0)) < 5:
			errors.append(
				"%s vs %s: match stalled after %d actions" % [pairing[0], pairing[1], int(result.get("actions", 0))]
			)
	var detail := " | ".join(errors.slice(0, 4))
	assert_true(errors.is_empty(), "starter deck engine matches failed: %s" % detail)
