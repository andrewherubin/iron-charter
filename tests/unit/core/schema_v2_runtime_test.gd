extends "res://tests/framework/test_case.gd"
## RESET-10 schema v2 uniform AbilitySpec/selector/typed-keyword-param runtime mapping,
## compiled legacy -> v2 parity, and content_hash/definition-reference support.

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _find_by_id(items: Array, item_id: String) -> Dictionary:
	for raw in items:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == item_id:
			return raw
	return {}


func _load_compiled_json(filename: String) -> Variant:
	var file := FileAccess.open("res://data/compiled/gen-01-v2/" + filename, FileAccess.READ)
	assert_true(file != null, "compiled schema v2 file should open: " + filename)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	return JSON.parse_string(text)


func test_compiled_v2_content_loads_with_matching_content_hash() -> void:
	var legacy := ContentDBScript.load_content("gen-01")
	var v2 := ContentDBScript.load_compiled_v2("gen-01")
	assert_true(legacy.get("ok", false), "legacy content should load")
	assert_true(v2.get("ok", false), "compiled v2 content should load: %s" % str(v2.get("error", "")))
	assert_eq(int(legacy.get("schema_version", 0)), 1)
	assert_eq(int(v2.get("schema_version", 0)), 2)
	assert_eq(str(legacy.get("rules_version", "")), "0.1-legacy")
	assert_eq((v2["cards"] as Array).size(), 56)
	assert_eq((v2["leaders"] as Array).size(), 10)
	assert_eq((v2["doctrines"] as Array).size(), 10)
	assert_eq((v2["keywords"] as Array).size(), 15)
	assert_eq((v2["tokens"] as Array).size(), 2)
	assert_eq(str(v2.get("content_hash", "")).length(), 64)
	assert_eq(
		str(v2.get("content_hash", "")),
		str((v2.get("manifest", {}) as Dictionary).get("content_hash", "")),
		"Godot content_hash must match compiled Python manifest hash"
	)


func test_v2_uniform_abilities_and_named_selectors_map_to_runtime() -> void:
	var v2 := ContentDBScript.load_compiled_v2("gen-01")
	var keywords_by_id: Dictionary = v2.get("keywords_by_id", {})
	var cards: Array = v2.get("cards", [])
	# Directive: one uniform abilities array (no card-type flattening); carrier fields kept.
	var directive_def := _find_by_id(cards, "ind_card_08")
	assert_eq((directive_def.get("abilities", []) as Array).size(), 1)
	assert_false((directive_def.get("abilities", []) as Array)[0].has("target"))
	var directive_rt := ContentRuntimeScript.card_def_to_runtime(directive_def, keywords_by_id)
	assert_eq((directive_rt.get("abilities", []) as Array).size(), 1)
	assert_eq(((directive_rt["effects"] as Array)[0] as Dictionary).get("op", ""), "gain_resource_capacity")
	var hostile_def := _find_by_id(cards, "com_card_08")
	var hostile_ability: Dictionary = (hostile_def.get("abilities", []) as Array)[0]
	assert_false(hostile_ability.has("targets"))
	assert_true((hostile_ability.get("selectors", {}) as Dictionary).has("target"))
	assert_eq(((hostile_ability.get("effects", []) as Array)[0] as Dictionary).get("selector", ""), "target")
	# Operation: uniform abilities array plus engine trigger/effects carrier.
	var operation_def := _find_by_id(cards, "ind_card_04")
	var operation_rt := ContentRuntimeScript.card_def_to_runtime(operation_def, keywords_by_id)
	assert_eq(str(operation_rt.get("trigger", "")), "attacked")
	assert_eq((operation_rt.get("abilities", []) as Array).size(), 1)
	var op_ability: Dictionary = (operation_rt["abilities"] as Array)[0]
	assert_eq(str(op_ability.get("kind", "")), "triggered")
	var op_effects: Array = op_ability.get("effects", [])
	assert_eq(((op_effects[0] as Dictionary).get("target", {}) as Dictionary).get("scope", ""), "opposing_unit")
	assert_true(bool((op_effects[0] as Dictionary).get("each", false)))
	# Named selector with filters maps to legacy target restrictions.
	var static_def := _find_by_id(cards, "ind_card_02")
	var static_rt := ContentRuntimeScript.card_def_to_runtime(static_def, keywords_by_id)
	var static_effects: Array = (static_rt["abilities"] as Array)[0].get("effects", [])
	var static_target: Dictionary = (static_effects[0] as Dictionary).get("target", {})
	assert_eq(str(static_target.get("scope", "")), "friendly_unit")
	assert_eq(static_target.get("restrictions", []), ["other"])
	# Typed keyword params ({id, params:{n}}) expand to runtime abilities.
	var keyword_card_def := _find_by_id(cards, "ind_card_01")
	assert_eq((keyword_card_def.get("keywords", []) as Array)[0].get("params", {}).get("n", 0), 1)
	var keyword_rt := ContentRuntimeScript.card_def_to_runtime(keyword_card_def, keywords_by_id)
	assert_eq((keyword_rt.get("abilities", []) as Array).size(), 1)
	var overclock_rt: Dictionary = (keyword_rt["abilities"] as Array)[0]
	assert_eq(str(overclock_rt.get("name", "")), "Overclock 1")
	var overclock_effects: Array = overclock_rt.get("effects", [])
	assert_eq(int((overclock_effects[0] as Dictionary).get("amount", 0)), 1)
	# Doctrine: uniform abilities array maps static -> persistent_effects, activated -> cost/effects.
	var doctrine_def := _find_by_id(v2.get("doctrines", []), "ind_doctrine_1")
	assert_eq((doctrine_def.get("abilities", []) as Array).size(), 2)
	var doctrine_rt := ContentRuntimeScript.doctrine_def_to_runtime(doctrine_def)
	assert_eq((doctrine_rt.get("persistent_effects", []) as Array).size(), 1)
	assert_eq((doctrine_rt.get("effects", []) as Array).size(), 3)
	assert_eq(str(doctrine_rt.get("timing", "")), "development")
	assert_eq(int(doctrine_rt.get("cost", {}).get("pips", {}).get("industry", 0)), 2)
	assert_eq((doctrine_rt.get("abilities", []) as Array).size(), 2)


func test_legacy_v1_and_compiled_v2_definitions_compile_identically() -> void:
	var legacy := ContentDBScript.load_content("gen-01")
	var v2 := ContentDBScript.load_compiled_v2("gen-01")
	assert_true(legacy.get("ok", false) and v2.get("ok", false))
	var legacy_kw: Dictionary = legacy.get("keywords_by_id", {})
	var v2_kw: Dictionary = v2.get("keywords_by_id", {})
	for legacy_card in legacy.get("cards", []):
		var card_id := str((legacy_card as Dictionary).get("id", ""))
		var v2_card := _find_by_id(v2.get("cards", []), card_id)
		assert_eq(
			ContentRuntimeScript.card_def_to_runtime(legacy_card, legacy_kw),
			ContentRuntimeScript.card_def_to_runtime(v2_card, v2_kw),
			"card runtime parity: " + card_id
		)
	for legacy_leader in legacy.get("leaders", []):
		var leader_id := str((legacy_leader as Dictionary).get("id", ""))
		var v2_leader := _find_by_id(v2.get("leaders", []), leader_id)
		assert_eq(
			ContentRuntimeScript.leader_def_to_runtime(legacy_leader, legacy_kw),
			ContentRuntimeScript.leader_def_to_runtime(v2_leader, v2_kw),
			"leader runtime parity: " + leader_id
		)
	for legacy_doctrine in legacy.get("doctrines", []):
		var doctrine_id := str((legacy_doctrine as Dictionary).get("id", ""))
		var v2_doctrine := _find_by_id(v2.get("doctrines", []), doctrine_id)
		assert_eq(
			ContentRuntimeScript.doctrine_def_to_runtime(legacy_doctrine),
			ContentRuntimeScript.doctrine_def_to_runtime(v2_doctrine),
			"doctrine runtime parity: " + doctrine_id
		)
	for legacy_token in legacy.get("tokens", []):
		var token_id := str((legacy_token as Dictionary).get("id", ""))
		var v2_token := _find_by_id(v2.get("tokens", []), token_id)
		assert_eq(
			ContentRuntimeScript.token_def_to_runtime(legacy_token),
			ContentRuntimeScript.token_def_to_runtime(v2_token),
			"token runtime parity: " + token_id
		)
	# definition_abilities parity (scenario probe surface).
	for legacy_card2 in legacy.get("cards", []):
		var card_id2 := str((legacy_card2 as Dictionary).get("id", ""))
		var v2_card2 := _find_by_id(v2.get("cards", []), card_id2)
		assert_eq(
			ContentRuntimeScript.definition_abilities(legacy_card2, legacy_kw),
			ContentRuntimeScript.definition_abilities(v2_card2, v2_kw),
			"definition_abilities parity: " + card_id2
		)


func test_legacy_v1_and_compiled_v2_matches_play_identically() -> void:
	var legacy := ContentDBScript.load_content("gen-01")
	var v2 := ContentDBScript.load_compiled_v2("gen-01")
	assert_true(legacy.get("ok", false) and v2.get("ok", false))
	var deck_industry_legacy: Dictionary = ContentDBScript.load_starter_deck("industry")
	var deck_military_legacy: Dictionary = ContentDBScript.load_starter_deck("military")
	var built_legacy := MatchSetupScript.build_match_config(
		[{"name": "P1", "deck_def": deck_industry_legacy}, {"name": "P2", "deck_def": deck_military_legacy}],
		legacy,
		{"match_id": "v2_parity", "seed": 4242}
	)
	var built_v2 := MatchSetupScript.build_match_config(
		[{"name": "P1", "deck_def": deck_industry_legacy}, {"name": "P2", "deck_def": deck_military_legacy}],
		v2,
		{"match_id": "v2_parity", "seed": 4242}
	)
	assert_true(built_legacy.get("ok", false), str(built_legacy.get("error", "")))
	assert_true(built_v2.get("ok", false), str(built_v2.get("error", "")))
	var config_legacy: Dictionary = (built_legacy["config"] as Dictionary).duplicate(true)
	var config_v2: Dictionary = (built_v2["config"] as Dictionary).duplicate(true)
	assert_true(str(config_legacy.get("content_hash", "")).length() == 64, "legacy match carries content_hash")
	assert_true(str(config_v2.get("content_hash", "")).length() == 64, "v2 match carries content_hash")
	# Strip content_hash so the behavioral state hash is compared without metadata.
	config_legacy.erase("content_hash")
	config_v2.erase("content_hash")
	var engine_legacy = GameEngineScript.create_match(config_legacy)
	var engine_v2 = GameEngineScript.create_match(config_v2)
	var rng_legacy := RandomNumberGenerator.new()
	var rng_v2 := RandomNumberGenerator.new()
	rng_legacy.seed = 99
	rng_v2.seed = 99
	for step in range(36):
		if engine_legacy.state.game_over or engine_v2.state.game_over:
			break
		var action_legacy := LegalActionsScript.pick_valid_action(engine_legacy, rng_legacy)
		var action_v2 := LegalActionsScript.pick_valid_action(engine_v2, rng_v2)
		assert_eq(action_legacy, action_v2, "legal action parity at step %d" % step)
		if action_legacy.is_empty():
			break
		var action_a: Dictionary = (action_legacy as Dictionary).duplicate(true)
		var action_b: Dictionary = (action_v2 as Dictionary).duplicate(true)
		action_a["action_id"] = engine_legacy.state.next_action_id
		action_b["action_id"] = engine_v2.state.next_action_id
		var result_a: Dictionary = engine_legacy.submit_action(action_a)
		var result_b: Dictionary = engine_v2.submit_action(action_b)
		assert_true(result_a.get("ok", false), "legacy action failed: %s" % str(result_a))
		assert_true(result_b.get("ok", false), "v2 action failed: %s" % str(result_b))
		assert_eq(engine_legacy.state.state_hash(), engine_v2.state.state_hash(), "state hash parity at step %d" % step)
		assert_eq(engine_legacy.event_log, engine_v2.event_log, "event log parity at step %d" % step)
	assert_eq(engine_legacy.state.state_hash(), engine_v2.state.state_hash())
	assert_eq(engine_legacy.event_log, engine_v2.event_log)
