extends "res://tests/framework/test_case.gd"
## RESET-16 acceptance tests: 13 launch keyword templates compile to canonical
## schema-v2 AbilitySpecs, expand at boundary params, ContentRuntime consumes
## literal compiled abilities once, and Muster executes through the event
## filter + trigger + create_token primitives available today.

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")

const LAUNCH_KEYWORD_IDS := [
	"muster",
	"assess",
	"warrant",
	"command",
	"vigil",
	"breakthrough",
	"mobilize",
	"assemble",
	"refit",
	"collect",
	"buyout",
	"extort",
	"fallback",
]

const EXPECTED_DESCRIPTIONS := {
	"muster": "When this unit enters from your hand, create N 1/1 Citizen tokens.",
	"assess": "Whenever this unit attacks, the defending player gains N Debt.",
	"warrant": "Whenever this unit attacks, you may pin target opposing unit with power N or less.",
	"command": "When this unit enters from your hand, gain N Command.",
	"vigil": "When this unit blocks, the blocked attacker gets -N power until end of turn.",
	"breakthrough":
	(
		"When this unit is blocked, up to N excess combat damage beyond lethal damage for its blockers "
		+ "is dealt to the defending player."
	),
	"mobilize": "Whenever you process a Unit card, this unit gets +N/+0 until end of turn.",
	"assemble": "At the start of your turn, you may exert this unit. If you do, create N 1/1 Citizen tokens.",
	"refit":
	(
		"When this unit enters from your hand, you may move up to N +1/+1 counters between this unit "
		+ "and one other friendly unit."
	),
	"collect": "Whenever this unit attacks, if the defending player has Debt, this unit gets +N/+0 until end of turn.",
	"buyout":
	(
		"When this unit enters from your hand, you may sacrifice another friendly unit. If you do, "
		+ "put N +1/+1 counters on this unit."
	),
	"extort": "Whenever this unit attacks, gain N Leverage.",
	"fallback": "When this unit is destroyed, create N 1/1 Citizen tokens.",
}


func _read_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	assert_true(file != null, "JSON file should open: " + path)
	if file == null:
		return null
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


func _dev_dir() -> String:
	return "res://data/generations/gen-01/compiled/dev"


func _dev_keywords() -> Array:
	var parsed = _read_json(_dev_dir() + "/keywords.json")
	assert_true(parsed is Array, "dev keywords JSON should be an array")
	return parsed if parsed is Array else []


func _dev_keywords_by_id() -> Dictionary:
	var out: Dictionary = {}
	for raw in _dev_keywords():
		if raw is Dictionary:
			out[str((raw as Dictionary).get("id", ""))] = raw
	return out


func _dev_card(card_id: String) -> Dictionary:
	var cards_dir := _dev_dir() + "/cards"
	var dir := DirAccess.open(cards_dir)
	if dir == null:
		return {}
	for file_name in dir.get_files():
		if not str(file_name).ends_with(".json"):
			continue
		var parsed = _read_json(cards_dir + "/" + str(file_name))
		if parsed is Array:
			for raw in parsed:
				if raw is Dictionary and str((raw as Dictionary).get("id", "")) == card_id:
					return raw
	return {}


func _find_effect(effects: Variant, op: String) -> Dictionary:
	if not (effects is Array):
		return {}
	for raw in effects:
		if not (raw is Dictionary):
			continue
		var effect: Dictionary = raw
		if str(effect.get("op", "")) == op:
			return effect
		for key in ["then", "else", "body"]:
			var nested := _find_effect(effect.get(key, []), op)
			if not nested.is_empty():
				return nested
		if effect.get("modes", null) is Array:
			for raw_mode in effect.get("modes", []):
				if raw_mode is Dictionary:
					var nested_mode := _find_effect((raw_mode as Dictionary).get("effects", []), op)
					if not nested_mode.is_empty():
						return nested_mode
	return {}


func _has_effect_op(effects: Variant, op: String) -> bool:
	return not _find_effect(effects, op).is_empty()


func test_compiled_dev_keywords_have_13_ownerless_templates_with_exact_descriptions() -> void:
	var keywords := _dev_keywords()
	assert_eq(keywords.size(), 13, "13 launch keyword templates compile into dev keywords.json")
	var by_id := _dev_keywords_by_id()
	assert_eq(by_id.size(), 13, "keyword ids are unique")
	var sorted_ids: Array = by_id.keys()
	sorted_ids.sort()
	var expected_sorted: Array = LAUNCH_KEYWORD_IDS.duplicate()
	expected_sorted.sort()
	assert_eq(sorted_ids, expected_sorted, "exactly the 13 launch keywords are present")
	for keyword_id in LAUNCH_KEYWORD_IDS:
		var keyword: Dictionary = by_id[keyword_id]
		assert_eq(str(keyword.get("description", "")), str(EXPECTED_DESCRIPTIONS[keyword_id]), keyword_id)
		assert_false(keyword.has("faction"), "keyword definitions are ownerless: " + keyword_id)
		var params: Dictionary = keyword.get("params", {})
		assert_eq(params.keys(), ["n"], "launch keywords declare only bounded param n: " + keyword_id)
		var n_spec: Dictionary = params["n"]
		assert_eq(str(n_spec.get("type", "")), "bounded_int", keyword_id)
		assert_greater(float(keyword.get("cost_points_per_amount", 0.0)), 0.0, keyword_id)
		var abilities: Array = keyword.get("abilities", [])
		assert_eq(abilities.size(), 1, "each launch keyword compiles to one canonical AbilitySpec: " + keyword_id)
		assert_false((abilities[0] as Dictionary).is_empty(), keyword_id)


func test_keyword_template_expansion_substitutes_boundary_params() -> void:
	var by_id := _dev_keywords_by_id()
	var expected_max := {
		"muster": 2,
		"assess": 2,
		"warrant": 3,
		"command": 2,
		"vigil": 2,
		"breakthrough": 2,
		"mobilize": 2,
		"assemble": 2,
		"refit": 2,
		"collect": 3,
		"buyout": 2,
		"extort": 2,
		"fallback": 2,
	}
	for keyword_id in LAUNCH_KEYWORD_IDS:
		var keyword: Dictionary = by_id[keyword_id]
		var max_n := int(expected_max[keyword_id])
		for n in [1, max_n]:
			var expanded: Array = ContentRuntimeScript.expand_v2_keyword_template(keyword, {"n": n})
			assert_eq(expanded.size(), 1, "%s expands to one ability" % keyword_id)
			var ability: Dictionary = expanded[0]
			assert_false(
				JSON.stringify(ability).find("{n}") >= 0, "%s n=%d has no unsubstituted placeholders" % [keyword_id, n]
			)
		var default_expansion: Array = ContentRuntimeScript.expand_v2_keyword_template(keyword, {})
		assert_eq(default_expansion.size(), 1, "%s default param expands" % keyword_id)
		assert_eq(
			JSON.stringify(default_expansion),
			JSON.stringify(ContentRuntimeScript.expand_v2_keyword_template(keyword, {"n": 1})),
			"%s default n=1" % keyword_id
		)
	# Spot-check boundary values and canonical shape.
	var muster2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["muster"], {"n": 2})[0]
	assert_eq(str(muster2.get("trigger", "")), "unit_deployed")
	assert_eq(str(muster2.get("name", "")), "Muster 2")
	assert_eq(_find_effect(muster2.get("effects", []), "create_token").get("count", -1), 2)
	assert_eq(str(muster2.get("event_filter", {}).get("op", "")), "eq")
	var assess2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["assess"], {"n": 2})[0]
	var assess_counter := _find_effect(assess2.get("effects", []), "add_counter")
	assert_eq(str(assess_counter.get("counter", "")), "debt")
	assert_eq(assess_counter.get("amount", -1), 2)
	assert_eq(
		str((assess2.get("selectors", {}) as Dictionary).get("defending_player", {}).get("controller", "")),
		"defending_player"
	)
	var warrant3: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["warrant"], {"n": 3})[0]
	assert_true(_has_effect_op(warrant3.get("effects", []), "may"), "warrant uses may")
	var warrant_pin := _find_effect(warrant3.get("effects", []), "add_status")
	assert_eq(str(warrant_pin.get("status", "")), "pinned")
	var warrant_target: Dictionary = (warrant3.get("selectors", {}) as Dictionary).get("target", {})
	var filter: Dictionary = (warrant_target.get("filters", []) as Array)[0]
	assert_eq(str(filter.get("id", "")), "power_lte")
	assert_eq((filter.get("params", {}) as Dictionary).get("n", -1), 3)
	var vigil2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["vigil"], {"n": 2})[0]
	var vigil_effect := _find_effect(vigil2.get("effects", []), "modify_stats")
	assert_eq(vigil_effect.get("power", 0), -2, "signed placeholder -{n} becomes integer -N")
	assert_eq(str((vigil2.get("selectors", {}) as Dictionary).get("attacker", {}).get("event_binding", "")), "attacker")
	var breakthrough2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["breakthrough"], {"n": 2})[0]
	assert_eq(str(breakthrough2.get("kind", "")), "static")
	assert_eq(_find_effect(breakthrough2.get("effects", []), "breakthrough").get("amount", -1), 2)
	var assemble2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["assemble"], {"n": 2})[0]
	var assemble_may := _find_effect(assemble2.get("effects", []), "may")
	var assemble_cost: Array = assemble_may.get("cost", [])
	assert_eq(str((assemble_cost[0] as Dictionary).get("type", "")), "commit")
	assert_eq(str((assemble_cost[0] as Dictionary).get("target", "")), "self_unit")
	assert_eq(_find_effect(assemble2.get("effects", []), "create_token").get("count", -1), 2)
	var refit2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["refit"], {"n": 2})[0]
	var move := _find_effect(refit2.get("effects", []), "move_counter")
	assert_eq(str(move.get("counter", "")), "+1/+1")
	assert_eq(move.get("amount", -1), 2)
	assert_true(bool(move.get("up_to", false)))
	var collect2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["collect"], {"n": 2})[0]
	var condition: Dictionary = collect2.get("condition", {})
	assert_eq(str(condition.get("op", "")), "gte")
	assert_eq(str(condition.get("left", {}).get("path", "")), "player.defending_player.debt")
	assert_eq(condition.get("right", -1), 1)
	var buyout2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["buyout"], {"n": 2})[0]
	var buyout_may := _find_effect(buyout2.get("effects", []), "may")
	var buyout_cost: Array = buyout_may.get("cost", [])
	assert_eq(str((buyout_cost[0] as Dictionary).get("type", "")), "sacrifice")
	assert_eq(_find_effect(buyout2.get("effects", []), "add_counter").get("amount", -1), 2)
	var extort2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["extort"], {"n": 2})[0]
	var extort_counter := _find_effect(extort2.get("effects", []), "add_counter")
	assert_eq(str(extort_counter.get("counter", "")), "leverage")
	assert_eq(extort_counter.get("amount", -1), 2)
	var fallback2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["fallback"], {"n": 2})[0]
	assert_eq(str(fallback2.get("trigger", "")), "unit_destroyed")
	assert_true(bool(fallback2.get("resolve_after_leave", false)))
	assert_eq(_find_effect(fallback2.get("effects", []), "create_token").get("count", -1), 2)


func test_compiled_keyword_cards_carry_expanded_abilities_and_reminder_text_snapshots() -> void:
	var keywords_by_id := _dev_keywords_by_id()
	var assessor := _dev_card("gov_u_tax_assessor")
	assert_false(assessor.is_empty(), "compiled dev sample card should exist")
	assert_eq(str(assessor.get("keyword_expansion", "")), "literal")
	assert_eq(
		str(assessor.get("rules_text", "")),
		(
			"Muster 2 (When this unit enters from your hand, create 2 1/1 Citizen tokens.)\n"
			+ "Assess 1 (Whenever this unit attacks, the defending player gains 1 Debt.)"
		)
	)
	var abilities: Array = assessor.get("abilities", [])
	assert_eq(abilities.size(), 2, "each keyword expands at compile time into a literal ability")
	assert_eq(str((abilities[0] as Dictionary).get("keyword_id", "")), "muster")
	assert_eq(str((abilities[0] as Dictionary).get("name", "")), "Muster 2")
	assert_eq(str((abilities[1] as Dictionary).get("keyword_id", "")), "assess")
	assert_eq(str((abilities[1] as Dictionary).get("name", "")), "Assess 1")
	# ContentRuntime consumes literal compiled abilities once (no runtime keyword interpreter duplication).
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(assessor, keywords_by_id)
	var runtime_abilities: Array = runtime.get("abilities", [])
	assert_eq(runtime_abilities.size(), 2, "no duplicate expansion for literal compiled cards")
	assert_eq(str((runtime_abilities[0] as Dictionary).get("name", "")), "Muster 2")
	assert_eq(str((runtime_abilities[0] as Dictionary).get("event_filter", {}).get("op", "")), "eq")
	var runtime_effects: Array = (runtime_abilities[0] as Dictionary).get("effects", [])
	assert_eq(str((runtime_effects[0] as Dictionary).get("op", "")), "create_token")
	assert_eq(int((runtime_effects[0] as Dictionary).get("count", 0)), 2)
	assert_eq(ContentRuntimeScript.definition_abilities(assessor, keywords_by_id).size(), 2)
	var grave_runner := _dev_card("und_u_grave_runner")
	assert_false(grave_runner.is_empty())
	assert_eq(
		str(grave_runner.get("rules_text", "")),
		(
			"Extort 1 (Whenever this unit attacks, gain 1 Leverage.)\n"
			+ "Fallback 1 (When this unit is destroyed, create 1 1/1 Citizen tokens.)"
		)
	)
	# Legacy compiled v2 keyword refs (no literal expansion marker) still expand at runtime.
	var legacy_v2_keywords: Variant = _read_json(
		"res://tests/fixtures/archive/gen-01-iteration-1/data/compiled/gen-01-v2/keywords.json"
	)
	var legacy_by_id: Dictionary = {}
	for raw in legacy_v2_keywords:
		if raw is Dictionary:
			legacy_by_id[str((raw as Dictionary).get("id", ""))] = raw
	var legacy_card := {
		"schema_version": 2,
		"id": "legacy_keyword_card",
		"type": "unit",
		"factions": ["industry"],
		"stats": {"power": 1, "toughness": 1},
		"abilities": [],
		"keywords": [{"id": "overclock", "params": {"n": 2}}],
	}
	var legacy_runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(legacy_card, legacy_by_id)
	assert_eq((legacy_runtime.get("abilities", []) as Array).size(), 1, "legacy v2 keyword refs still expand")


func _muster_runtime_unit(card_id: String, keyword_ability: Dictionary, keywords_by_id: Dictionary) -> Dictionary:
	var literal_def := {
		"schema_version": 2,
		"id": card_id,
		"name": card_id.capitalize(),
		"type": "unit",
		"factions": ["government"],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 1, "toughness": 2},
		"rules_text": "Muster 2",
		"abilities": [keyword_ability.duplicate(true)],
		"keywords": [{"id": "muster", "params": {"n": 2}}],
		"keyword_expansion": "literal",
	}
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(literal_def, keywords_by_id)
	runtime["card_id"] = card_id
	runtime["abilities"][0]["keyword_id"] = "muster"
	return runtime


func test_muster_keyword_runtime_self_trigger_creates_tokens_once() -> void:
	var keywords_by_id := _dev_keywords_by_id()
	var muster_ability: Dictionary = (
		ContentRuntimeScript.expand_v2_keyword_template(keywords_by_id["muster"], {"n": 2})[0]
	)
	muster_ability.erase("keyword_id")
	var muster_runtime := _muster_runtime_unit("muster_unit", muster_ability, keywords_by_id)
	var plain_unit := {
		"card_id": "plain_unit",
		"name": "Plain Unit",
		"kind": "unit",
		"factions": ["government"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"effects": [],
		"abilities": [],
	}
	var token_defs: Dictionary = ContentRuntimeScript.token_defs_to_runtime(
		[{"id": "citizen_token", "name": "Citizen", "factions": [], "power": 1, "toughness": 1, "abilities": []}]
	)
	var deck: Array = [
		muster_runtime.duplicate(true),
		muster_runtime.duplicate(true),
		plain_unit.duplicate(true),
		plain_unit.duplicate(true),
	]
	var config := {
		"match_id": "keyword_muster",
		"seed": 7,
		"first_player_seat": 0,
		"token_defs": token_defs,
		"players":
		[
			{"name": "P1", "primary_faction": "government", "deck_config": deck},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					plain_unit.duplicate(true),
					plain_unit.duplicate(true),
					plain_unit.duplicate(true),
					plain_unit.duplicate(true)
				],
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)
	# Find the Muster unit in hand (opening hand draws from 4-card deck).
	var p1: Dictionary = engine.state.get_player(0)
	var hand: Array = p1["zones"]["hand"]
	assert_eq(hand.size(), 4, "entire 4-card deck is in opening hand")
	var muster_iid := -1
	for raw_iid in hand:
		var card: Dictionary = engine.state.card_instances[str(int(raw_iid))]
		if str(card.get("card_id", "")) == "muster_unit":
			muster_iid = int(raw_iid)
			break
	assert_true(muster_iid > 0, "Muster unit should be in hand")
	var before_battlefield: int = (engine.state.get_player(0)["zones"]["battlefield"] as Array).size()
	var result: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_unit",
				"payload": {"instance_id": muster_iid, "payment": {}},
			}
		)
	)
	assert_true(result.get("ok", false), "Muster unit deploy should succeed: %s" % str(result))
	var p1_after: Dictionary = engine.state.get_player(0)
	var battlefield: Array = p1_after["zones"]["battlefield"]
	assert_eq(battlefield.size(), before_battlefield + 3, "Muster unit plus 2 Citizen tokens enter")
	var tokens: Array = []
	for raw_iid in battlefield:
		var card: Dictionary = engine.state.card_instances[str(int(raw_iid))]
		if bool(card.get("is_token", false)):
			tokens.append(card)
	assert_eq(tokens.size(), 2, "Muster 2 creates exactly two Citizen tokens")
	for token in tokens:
		assert_eq(str((token as Dictionary).get("card_id", "")), "citizen_token")
		assert_true(bool((token as Dictionary).get("summoning_sick", false)), "tokens enter summoning sick")
	# Deploying a plain unit must not trigger the already-deployed Muster unit (event_filter subject == source).
	var plain_iid := -1
	for raw_iid in engine.state.get_player(0)["zones"]["hand"]:
		var card2: Dictionary = engine.state.card_instances[str(int(raw_iid))]
		if str(card2.get("card_id", "")) == "plain_unit":
			plain_iid = int(raw_iid)
			break
	var plain_result: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_unit",
				"payload": {"instance_id": plain_iid, "payment": {}},
			}
		)
	)
	assert_true(plain_result.get("ok", false), "plain unit deploy should succeed: %s" % str(plain_result))
	var token_count_after := 0
	for raw_iid in engine.state.get_player(0)["zones"]["battlefield"]:
		var card3: Dictionary = engine.state.card_instances[str(int(raw_iid))]
		if bool(card3.get("is_token", false)):
			token_count_after += 1
	assert_eq(token_count_after, 2, "another unit deploying does not retrigger Muster (self event_filter)")
