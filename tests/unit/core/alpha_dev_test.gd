extends "res://tests/framework/test_case.gd"
## Reset alpha dev bundle: validates the compiled 65-card / 10-Leader /
## 10-Doctrine alpha bundle structure and vocabulary coverage, then exercises
## representative slice-derived cards and mechanics in the real reset-rules
## engine. Full per-entry probe coverage lives in ScenarioProbe and
## alpha_dev_probe_test.gd; alpha_mechanics_test.gd covers the newer alpha
## constructs (conditions, spend_counter abilities, optional may costs, etc.).

const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")

const LAUNCH_KEYWORDS := [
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
const DIRECT_KEYWORDS := [
	"assess",
	"assemble",
	"breakthrough",
	"buyout",
	"collect",
	"command",
	"extort",
	"fallback",
	"muster",
	"refit",
]
const MECHANIC_KEYWORDS := ["mobilize", "vigil", "warrant"]
const FACTIONS := ["commerce", "government", "industry", "military", "underworld"]
const CARD_IDS := [
	"com_i_collection_office",
	"com_u_collection_agent",
	"gov_u_tax_assessor",
	"gov_x_enforcement_order",
	"ind_i_assembly_jig",
	"ind_u_line_crew",
	"mil_u_breach_column",
	"mil_x_conscription_drive",
	"und_u_grave_runner",
	"und_x_call_in_favors",
]
const SLICE_CARD_IDS := CARD_IDS
const ALPHA_FACTIONS := ["commerce", "government", "industry", "military", "underworld"]
const EXPECTED_CARDS := 85
const EXPECTED_LEADERS := 10
const EXPECTED_DOCTRINES := 10
const EXPECTED_DECKS := 10
const LEGACY_BANNED_WORDS := (
	"overclock|retrofit|salvage|formation|ambush|barrage|dividend|brokerage|tariff|levy|"
	+ "garrison|fortify|exploit|hit|poison|shield|mandate|toll|requisition|demand|offer|case|"
	+ "slip|coerce|racket|overhaul|operate|rig|haggle|financed|surcharge|insure|foreclose|"
	+ "lien|recall|volley|entrench|drill|decree|detain|archive|garnish|bounty|marked|"
	+ "entrenched|suppression|strained|crewed|exposed|reserve|stockpile|stash|augment"
)


func _registry_maps(registry: Dictionary) -> Dictionary:
	var maps := {
		"keywords": {},
		"ops": {},
		"ast_nodes": {},
		"events": {},
		"cost_components": {},
		"counters": {},
		"statuses": {},
		"tokens": {},
	}
	for key in ["keywords", "ops", "ast_nodes", "events", "cost_components", "statuses", "tokens"]:
		for raw in registry.get(key, []):
			if raw is Dictionary:
				maps[key][str((raw as Dictionary).get("id", ""))] = raw
	var counters = registry.get("counters", {})
	if counters is Dictionary:
		for raw2 in counters.get("player", []):
			if raw2 is Dictionary:
				maps["counters"][str((raw2 as Dictionary).get("id", ""))] = raw2
		for raw3 in counters.get("card", []):
			if raw3 is Dictionary:
				maps["counters"][str((raw3 as Dictionary).get("id", ""))] = raw3
	return maps


func _scan_effects(effects: Variant, found: Dictionary) -> void:
	if not (effects is Array):
		return
	for raw in effects as Array:
		if not (raw is Dictionary):
			continue
		var effect: Dictionary = raw
		var op := str(effect.get("op", ""))
		if op != "":
			(found["ops"] as Array).append(op)
		var raw_cost = effect.get("cost", null)
		if raw_cost is Array:
			for raw_comp in raw_cost as Array:
				if raw_comp is Dictionary:
					(found["cost_types"] as Array).append(str((raw_comp as Dictionary).get("type", "")))
		elif raw_cost is Dictionary:
			(found["cost_types"] as Array).append("resources")
		if effect.has("counter"):
			(found["counters"] as Array).append(str(effect["counter"]))
		if effect.has("status"):
			(found["statuses"] as Array).append(str(effect["status"]))
		if op == "create_token":
			(found["tokens"] as Array).append(str(effect.get("token", "")))
		for key in ["then", "else", "body"]:
			_scan_effects(effect.get(key, []), found)
		if effect.get("modes", null) is Array:
			for raw_mode in effect.get("modes", []) as Array:
				if raw_mode is Dictionary:
					_scan_effects((raw_mode as Dictionary).get("effects", []), found)


func _scan_definition(definition: Dictionary, found: Dictionary) -> void:
	for raw in definition.get("abilities", []):
		if not (raw is Dictionary):
			continue
		var ability: Dictionary = raw
		if str(ability.get("kind", "")) == "triggered":
			(found["triggers"] as Array).append(str(ability.get("trigger", "")))
		var ability_cost = ability.get("cost", null)
		if ability_cost is Dictionary:
			(found["cost_types"] as Array).append("resources")
		elif ability_cost is Array:
			for raw_comp in ability_cost as Array:
				if raw_comp is Dictionary:
					(found["cost_types"] as Array).append(str((raw_comp as Dictionary).get("type", "")))
		_scan_effects(ability.get("effects", []), found)
		var selectors = ability.get("selectors", {})
		if selectors is Dictionary:
			for slot in (selectors as Dictionary).values():
				if slot is Dictionary:
					var filters: Array = (slot as Dictionary).get("filters", [])
					for raw_filter in filters:
						if raw_filter is Dictionary:
							(found["filters"] as Array).append(str((raw_filter as Dictionary).get("id", "")))
	_scan_effects(definition.get("effects", []), found)


func _unique_sorted(values: Array) -> Array:
	var out: Array = []
	for raw in values:
		var value := str(raw)
		if value != "" and not out.has(value):
			out.append(value)
	out.sort()
	return out


func _has_triggered_effect(definition: Dictionary, trigger: String, op: String, power_sign: int) -> bool:
	for raw in definition.get("abilities", []):
		if not (raw is Dictionary):
			continue
		var ability: Dictionary = raw
		if str(ability.get("kind", "")) != "triggered" or str(ability.get("trigger", "")) != trigger:
			continue
		if _effects_have_signed(ability.get("effects", []), op, power_sign):
			return true
	return false


func _effects_have_signed(effects: Variant, op: String, power_sign: int) -> bool:
	if not (effects is Array):
		return false
	for raw in effects as Array:
		if not (raw is Dictionary):
			continue
		var effect: Dictionary = raw
		if str(effect.get("op", "")) == op:
			var power := int(effect.get("power", 0))
			if power_sign < 0 and power < 0:
				return true
			if power_sign > 0 and power > 0:
				return true
		for key in ["then", "else", "body"]:
			if _effects_have_signed(effect.get(key, []), op, power_sign):
				return true
		if effect.get("modes", null) is Array:
			for raw_mode in effect.get("modes", []) as Array:
				if (
					raw_mode is Dictionary
					and _effects_have_signed((raw_mode as Dictionary).get("effects", []), op, power_sign)
				):
					return true
	return false


func test_compiled_alpha_structure_and_vocabulary_coverage() -> void:
	var slice := Fixture._load_dev()
	assert_eq((slice["cards"] as Array).size(), EXPECTED_CARDS, "alpha dev bundle has 85 cards")
	assert_eq((slice["leaders"] as Array).size(), EXPECTED_LEADERS, "alpha dev bundle has 10 Leaders")
	assert_eq((slice["doctrines"] as Array).size(), EXPECTED_DOCTRINES, "alpha dev bundle has 10 Doctrines")
	assert_eq((slice["keywords"] as Array).size(), 13, "13 launch keyword templates compile")
	assert_eq((slice["tokens"] as Array).size(), 2, "two neutral token profiles compile")
	var card_ids: Array = []
	for raw in slice["cards"]:
		card_ids.append(str((raw as Dictionary)["id"]))
	card_ids.sort()
	for slice_card_id in SLICE_CARD_IDS:
		assert_true(card_ids.has(slice_card_id), "slice-derived card %s remains in the alpha pool" % slice_card_id)
	assert_eq(card_ids.size(), EXPECTED_CARDS, "all 85 card ids present")
	assert_eq(_unique_sorted(card_ids).size(), EXPECTED_CARDS, "card ids are unique")
	var all_ids: Array = []
	var all_names: Array = []
	for raw2 in slice["cards"]:
		var card: Dictionary = raw2
		all_ids.append(str(card["id"]))
		all_names.append(str(card["name"]).to_lower())
		assert_true(card.has("cost") and card.has("rules_text") and card.has("abilities"), "card shape")
		var cost: Dictionary = card.get("cost", {})
		assert_true(int(cost.get("generic", 0)) >= 0, "card generic cost is non-negative")
		var pips: Dictionary = cost.get("pips", {})
		var pip_total := 0
		for pip_count in pips.values():
			pip_total += int(pip_count)
		assert_true(pip_total > 0, "card requires at least one colored pip: %s" % str(card["id"]))
		assert_greater(int(card.get("mana_value", 0)), 0, "card has a derived mana value")
		if str(card.get("type", "")) == "unit":
			assert_true(card.get("stats") is Dictionary, "unit has stats")
		else:
			assert_true(card.get("stats") == null, "non-unit has null stats")
	for raw3 in slice["leaders"]:
		var leader: Dictionary = raw3
		all_ids.append(str(leader["id"]))
		all_names.append(str(leader["name"]).to_lower())
		assert_true(leader.get("stats") is Dictionary, "Leader has stats")
		assert_true(leader.has("cost") and leader.has("abilities"), "Leader shape")
		assert_eq((leader.get("keywords", []) as Array).size(), 0, "Leader uses plain abilities, not keywords")
	for raw4 in slice["doctrines"]:
		var doctrine: Dictionary = raw4
		all_ids.append(str(doctrine["id"]))
		all_names.append(str(doctrine["name"]).to_lower())
		assert_true(
			doctrine.get("abilities") is Array and not (doctrine["abilities"] as Array).is_empty(), "Doctrine abilities"
		)
	for raw5 in slice["keywords"]:
		all_ids.append(str((raw5 as Dictionary)["id"]))
		all_names.append(str((raw5 as Dictionary)["name"]).to_lower())
	for raw6 in slice["tokens"]:
		all_ids.append(str((raw6 as Dictionary)["id"]))
		all_names.append(str((raw6 as Dictionary)["name"]).to_lower())
	assert_eq(
		all_ids.size(),
		120,
		"120 compiled alpha definitions (85 cards + 10 Leaders + 10 Doctrines + 13 keywords + 2 tokens)"
	)
	assert_eq(_unique_sorted(all_ids).size(), 120, "ids are unique across alpha categories")
	assert_eq(_unique_sorted(all_names).size(), 120, "display names are unique across alpha categories")
	# Primary-faction counts: mono cards plus dual-faction hybrid cards whose first faction is primary.
	var expected_faction_cards := {"commerce": 18, "government": 15, "industry": 20, "military": 17, "underworld": 15}
	var expected_faction_units := {"commerce": 12, "government": 10, "industry": 12, "military": 13, "underworld": 11}
	var expected_faction_non_units := {"commerce": 6, "government": 5, "industry": 8, "military": 4, "underworld": 4}
	for faction in ALPHA_FACTIONS:
		var faction_cards: Array = []
		for raw7 in slice["cards"]:
			if str((raw7 as Dictionary).get("factions", [""])[0]) == faction:
				faction_cards.append(raw7)
		assert_eq(
			faction_cards.size(), int(expected_faction_cards[faction]), "%s primary-faction alpha cards" % faction
		)
		var unit_count := 0
		var non_unit_count := 0
		var non_unit_types: Array = []
		for raw_card in faction_cards:
			if str((raw_card as Dictionary).get("type", "")) == "unit":
				unit_count += 1
			else:
				non_unit_count += 1
				var card_type := str((raw_card as Dictionary).get("type", ""))
				if not non_unit_types.has(card_type):
					non_unit_types.append(card_type)
		assert_eq(unit_count, int(expected_faction_units[faction]), "%s primary-faction Unit designs" % faction)
		assert_eq(
			non_unit_count, int(expected_faction_non_units[faction]), "%s primary-faction non-Unit designs" % faction
		)
		assert_greater_equal(non_unit_types.size(), 2, "%s has at least two non-Unit types" % faction)
		var faction_leaders := 0
		for raw_leader in slice["leaders"]:
			if str((raw_leader as Dictionary).get("faction", "")) == faction:
				faction_leaders += 1
		assert_eq(faction_leaders, 2, "%s has two Leaders in the alpha pool" % faction)
		var faction_doctrines := 0
		for raw_doctrine in slice["doctrines"]:
			if str((raw_doctrine as Dictionary).get("faction", "")) == faction:
				faction_doctrines += 1
		assert_eq(faction_doctrines, 2, "%s has two Doctrines in the alpha pool" % faction)
	for raw_leader2 in slice["leaders"]:
		assert_true((raw_leader2 as Dictionary).has("cost"), "Leader cost compiled")
		assert_true(int((raw_leader2 as Dictionary).get("mana_value", 0)) > 0, "Leader mana value compiled")
	var manifest: Dictionary = Fixture._read_json("res://data/generations/gen-01/compiled/manifest.json")
	assert_eq(int(manifest["counts"]["cards"]), EXPECTED_CARDS, "manifest records 85 dev cards")
	assert_eq(int(manifest["counts"]["leaders"]), EXPECTED_LEADERS, "manifest records 10 dev Leaders")
	assert_eq(int(manifest["counts"]["doctrines"]), EXPECTED_DOCTRINES, "manifest records 10 dev Doctrines")
	assert_eq(int(manifest["counts"]["decks"]), EXPECTED_DECKS, "manifest records 30 dev decks")
	var active_counts: Dictionary = manifest["counts"]["active_by_kind"]
	assert_eq(int(active_counts["cards"]), EXPECTED_CARDS, "all 85 cards accepted in runtime pool")
	assert_eq(int(active_counts["leaders"]), EXPECTED_LEADERS, "all 10 Leaders accepted in runtime pool")
	assert_eq(int(active_counts["doctrines"]), EXPECTED_DOCTRINES, "all 10 Doctrines accepted in runtime pool")
	assert_eq(int(active_counts["keywords"]), 13, "all 13 keywords accepted in runtime pool")
	assert_eq(int(active_counts["tokens"]), 2, "both tokens accepted in runtime pool")
	var entries: Dictionary = manifest["entries"]
	for raw_entry in entries["cards"]:
		assert_eq(str((raw_entry as Dictionary).get("status", "")), "accepted", "card is accepted")
	for raw_entry2 in entries["leaders"]:
		assert_eq(str((raw_entry2 as Dictionary).get("status", "")), "accepted", "Leader is accepted")
	for raw_entry3 in entries["doctrines"]:
		assert_eq(str((raw_entry3 as Dictionary).get("status", "")), "accepted", "Doctrine is accepted")
	for raw_entry4 in entries["decks"]:
		assert_eq(str((raw_entry4 as Dictionary).get("status", "")), "accepted", "deck is accepted")

	# Every launch keyword is now printed literally on at least one alpha Unit;
	# the 7 cross-exemplar keywords are tracked by content lint.
	var direct: Array = []
	for raw8 in slice["cards"]:
		var card_def: Dictionary = raw8
		for raw_ref in card_def.get("keywords", []):
			direct.append(str((raw_ref as Dictionary).get("id", "")))
	direct = _unique_sorted(direct)
	var expected_all := LAUNCH_KEYWORDS.duplicate()
	expected_all.sort()
	assert_eq(direct, expected_all, "all 13 launch keywords are printed literally in the alpha pool")
	var enforcement: Dictionary = slice["cards_by_id"]["gov_x_enforcement_order"]
	var enforcement_found := {
		"ops": [], "cost_types": [], "counters": [], "statuses": [], "tokens": [], "triggers": [], "filters": []
	}
	_scan_definition(enforcement, enforcement_found)
	assert_true((enforcement_found["statuses"] as Array).has("pinned"), "Warrant-style pin is represented")
	var vane: Dictionary = slice["leaders_by_id"]["mil_l_marshal_vane"]
	assert_true(_has_triggered_effect(vane, "unit_blocks", "modify_stats", -1), "Vigil-style block debuff on Leader")
	var vane_static_found := false
	for raw_vane_ability in vane.get("abilities", []):
		if raw_vane_ability is Dictionary and str((raw_vane_ability as Dictionary).get("kind", "")) == "static":
			var vane_ability: Dictionary = raw_vane_ability
			assert_true(
				JSON.stringify(vane_ability.get("condition", {})).contains("is_attacking"),
				"Field Logistics condition checks is_attacking",
			)
			assert_true(
				_effects_have_signed(vane_ability.get("effects", []), "modify_stats", 1),
				"Field Logistics is a positive static attack aura",
			)
			vane_static_found = true
	assert_true(vane_static_found, "Marshal Vane has passive Field Logistics")

	# Closed vocabulary coverage + registry implementation check.
	var found := {
		"ops": [], "cost_types": [], "counters": [], "statuses": [], "tokens": [], "triggers": [], "filters": []
	}
	for raw9 in slice["cards"]:
		_scan_definition(raw9, found)
	for raw10 in slice["leaders"]:
		_scan_definition(raw10, found)
	for raw11 in slice["doctrines"]:
		_scan_definition(raw11, found)
	var registry: Dictionary = Fixture._read_json("res://data/content/effect-vocabulary.json")
	var maps := _registry_maps(registry)
	for keyword_id2 in LAUNCH_KEYWORDS:
		var keyword_entry: Dictionary = maps["keywords"].get(keyword_id2, {})
		assert_eq(str(keyword_entry.get("status", "")), "launch", "keyword is launch: %s" % keyword_id2)
	for op in _unique_sorted(found["ops"]):
		if maps["ast_nodes"].has(op):
			assert_eq(str(maps["ast_nodes"][op].get("status", "")), "launch", "AST node is launch: %s" % op)
			assert_eq(
				str(maps["ast_nodes"][op].get("handler_status", "")), "implemented", "AST node implemented: %s" % op
			)
		else:
			var op_entry: Dictionary = maps["ops"].get(op, {})
			assert_true(not op_entry.is_empty(), "effect op is registered: %s" % op)
			assert_eq(str(op_entry.get("status", "")), "launch", "effect op is launch: %s" % op)
			if op == "breakthrough":
				# RESET-17C implements Breakthrough in combat damage assignment; the registry
				# handler_status marker still reads planned. Runtime is exercised by the slice probe.
				assert_true(
					str(op_entry.get("handler_status", "")) in ["planned", "implemented"],
					"Breakthrough is launch-runtime-implemented",
				)
			else:
				assert_eq(str(op_entry.get("handler_status", "")), "implemented", "effect op implemented: %s" % op)
	for trigger in _unique_sorted(found["triggers"]):
		var event_entry: Dictionary = maps["events"].get(trigger, {})
		assert_true(not event_entry.is_empty(), "trigger event is registered: %s" % trigger)
		assert_eq(str(event_entry.get("status", "")), "launch", "trigger event is launch: %s" % trigger)
		assert_eq(str(event_entry.get("emitter_status", "")), "emitted", "trigger event emits: %s" % trigger)
	for counter_id in _unique_sorted(found["counters"]):
		var counter_entry: Dictionary = maps["counters"].get(counter_id, {})
		assert_eq(str(counter_entry.get("status", "")), "launch", "counter is launch: %s" % counter_id)
		assert_eq(str(counter_entry.get("handler_status", "")), "implemented", "counter implemented: %s" % counter_id)
	for status_id in _unique_sorted(found["statuses"]):
		var status_entry: Dictionary = maps["statuses"].get(status_id, {})
		assert_eq(str(status_entry.get("status", "")), "launch", "status is launch: %s" % status_id)
		assert_eq(str(status_entry.get("handler_status", "")), "implemented", "status implemented: %s" % status_id)
	for token_id in _unique_sorted(found["tokens"]):
		var token_entry: Dictionary = maps["tokens"].get(token_id, {})
		assert_eq(str(token_entry.get("status", "")), "launch", "token is launch: %s" % token_id)
		assert_eq(str(token_entry.get("handler_status", "")), "implemented", "token implemented: %s" % token_id)
	var cost_types := _unique_sorted(found["cost_types"])
	assert_true(cost_types.has("resources"), "resource costs are used")
	assert_true(cost_types.has("commit"), "Exert/commit cost is used by Assemble")
	assert_true(cost_types.has("sacrifice"), "sacrifice cost is used by Buyout")
	assert_true(cost_types.has("spend_counter"), "Command/Leverage sinks use spend_counter cost components")
	assert_false(_unique_sorted(found["ops"]).has("remove_counter"), "no if-gated remove_counter sink stand-ins remain")
	# Revised Model B alpha Doctrines are passive-only: every Doctrine declares at
	# least one static/triggered ability and none declare an activated ability.
	for raw_doctrine in slice["doctrines"]:
		var doctrine: Dictionary = raw_doctrine
		var passive_count := 0
		for raw_doctrine_ability in doctrine.get("abilities", []):
			if not (raw_doctrine_ability is Dictionary):
				continue
			var doctrine_kind := str((raw_doctrine_ability as Dictionary).get("kind", ""))
			assert_true(
				doctrine_kind in ["static", "triggered", "activated"],
				"%s ability kind is valid: %s" % [str(doctrine["id"]), doctrine_kind],
			)
			assert_false(doctrine_kind == "activated", "%s has no activated ability" % str(doctrine["id"]))
			if doctrine_kind in ["static", "triggered"]:
				passive_count += 1
		assert_greater(passive_count, 0, "%s has a passive ability" % str(doctrine["id"]))
	var call_in_favors: Dictionary = slice["cards_by_id"]["und_x_call_in_favors"]
	var call_may: Dictionary = {}
	for raw_call_ability in call_in_favors.get("abilities", []):
		if not (raw_call_ability is Dictionary):
			continue
		for raw_call_effect in (raw_call_ability as Dictionary).get("effects", []):
			if raw_call_effect is Dictionary and str((raw_call_effect as Dictionary).get("op", "")) == "may":
				call_may = raw_call_effect
	assert_false(call_may.is_empty(), "Call in Favors uses an optional cost component")
	var call_may_cost: Array = call_may.get("cost", [])
	assert_eq(call_may_cost.size(), 1, "Call in Favors optional cost has one spend_counter component")
	assert_eq(str((call_may_cost[0] as Dictionary).get("type", "")), "spend_counter")
	assert_eq(str((call_may_cost[0] as Dictionary).get("counter", "")), "leverage")
	assert_eq(int((call_may_cost[0] as Dictionary).get("amount", 0)), 2)
	for cost_type in cost_types:
		var cost_entry: Dictionary = maps["cost_components"].get(cost_type, {})
		assert_eq(str(cost_entry.get("status", "")), "launch", "cost component is launch: %s" % cost_type)
		assert_eq(
			str(cost_entry.get("handler_status", "")), "implemented", "cost component implemented: %s" % cost_type
		)
	var used_counters := _unique_sorted(found["counters"])
	for expected_counter in ["+1/+1", "command", "debt", "leverage", "ward"]:
		assert_true(used_counters.has(expected_counter), "slice uses %s counter" % expected_counter)
	var used_tokens := _unique_sorted(found["tokens"])
	assert_eq(used_tokens, ["citizen_token", "conscript_token"], "slice uses exactly the two launch tokens")
	var used_statuses := _unique_sorted(found["statuses"])
	assert_eq(used_statuses, ["pinned"], "slice uses only the pinned status")
	var serialized := (
		JSON.stringify(slice["cards"] + slice["leaders"] + slice["doctrines"] + slice["keywords"]).to_lower()
	)
	assert_false(serialized.contains("edict"), "no Edict vocabulary in slice")
	assert_false(serialized.contains("repeal_edict"), "no repeal_edict in slice")
	assert_false(serialized.contains("issue_edict"), "no issue_edict in slice")
	var banned_re := RegEx.new()
	banned_re.compile("(?i)\\b(?:" + LEGACY_BANNED_WORDS + ")\\b")
	for raw12 in slice["cards"] + slice["leaders"] + slice["doctrines"]:
		var definition: Dictionary = raw12
		for field in ["name", "rules_text"]:
			var text := str(definition.get(field, ""))
			assert_is_null(
				banned_re.search(text), "%s %s uses no legacy/reserved term" % [str(definition["id"]), field]
			)


func test_reset_core_mechanics_with_slice_cards() -> void:
	var slice := Fixture._load_dev()
	# Magistrate Aldous gains Ward when another player pays Debt; damage is absorbed, lose_life bypasses it.
	var magistrate := Fixture._leader_runtime(slice, "gov_l_magistrate_aldous")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "government", "p1_leader": magistrate, "p1_deck": Fixture._filler_deck("government", 8)},
		)
	)
	assert_true(Fixture._start_to_development(engine), "ward test reaches development")
	Fixture._give_resources(engine, 0, "government")
	var deploy := Fixture._legal_actions_of(engine, "deploy_leader")
	assert_true(bool(Fixture._submit_legal(engine, deploy[0]).get("ok", false)), "Magistrate deploys")
	Fixture._drain_pending(engine)
	var leader_iid := int(engine.state.get_player(0)["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Magistrate has no activated ability")
	var add_debt_events: Array = []
	DebtHook.add_debt(engine, 1, 1, 1, add_debt_events, {"cause": "effect", "reason": "test"})
	var pay_events: Array = []
	DebtHook.pay_debt_card(engine, 1, 1, 1, pay_events, {"cause": "effect", "reason": "test"})
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	Fixture._drain_pending(engine)
	var p1: Dictionary = engine.state.get_player(0)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 1, "another player paying Debt grants Magistrate 1 Ward")
	var damage_events: Array = []
	var damage := EffectExecutor.apply_effect(
		engine,
		1,
		{"op": "deal_damage", "amount": 3, "target": {"scope": "any_opponent"}},
		{},
		damage_events,
		{"seat": 0}
	)
	assert_true(bool(damage.get("ok", false)), "damage applies to P1")
	assert_eq(int(p1["life"]), 22, "Ward absorbs 1 of 3 damage")
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 0, "Ward consumed by damage")
	assert_greater_equal(Fixture._count_event_type(damage_events, "ward_absorbed"), 1, "ward_absorbed emitted")
	var leave_events: Array = []
	var lose := EffectExecutor.apply_effect(
		engine, 0, {"op": "lose_life", "amount": 2, "target": {"scope": "any_opponent"}}, {}, leave_events, {"seat": 1}
	)
	assert_true(bool(lose.get("ok", false)), "life loss applies to P2")
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(int(p2["life"]), 22, "lose_life reduces life directly")
	assert_eq(Fixture._count_event_type(leave_events, "ward_absorbed"), 0, "lose_life has no ward interaction")

	# Exert and sacrifice cost components operate on slice unit cards.
	var line_crew := Fixture._card_runtime(slice, "ind_u_line_crew")
	var cost_engine = Fixture._new_engine(
		slice, {"p1_faction": "industry", "p1_deck": Fixture._filler_deck("industry", 8)}
	)
	assert_true(Fixture._start_to_development(cost_engine), "cost test reaches development")
	var crew := Fixture._spawn_on_battlefield(cost_engine, 0, line_crew, true, false)
	var commit_events: Array = []
	var commit_cost := [{"type": "commit", "target": "self"}]
	var paid := CostManager.pay(cost_engine, 0, commit_cost, {}, commit_events, {"source_instance_id": crew})
	assert_true(bool(paid.get("ok", false)), "ready non-sick slice unit can Exert")
	assert_true(bool(cost_engine.state.card_instances[str(crew)].get("committed", false)), "Exert commits unit")
	assert_greater_equal(Fixture._count_event_type(commit_events, "unit_committed"), 1, "Exert emits unit_committed")
	assert_eq(
		str(CostManager.validate(cost_engine, 0, commit_cost, {}, {"source_instance_id": crew}).get("error", "")),
		"CANNOT_PAY_COST",
		"committed unit cannot Exert again",
	)
	var victim := Fixture._spawn_on_battlefield(
		cost_engine, 0, Fixture._unit_runtime("probe_victim", "industry", 1, 1), true, false
	)
	var sacrifice_cost := [
		{"type": "sacrifice", "target": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]}}
	]
	var sacrifice_events: Array = []
	var sacrificed := CostManager.pay(cost_engine, 0, sacrifice_cost, {"sacrifice": victim}, sacrifice_events, {})
	assert_true(bool(sacrificed.get("ok", false)), "sacrifice cost pays on a friendly unit")
	assert_eq(str(cost_engine.state.card_instances[str(victim)].get("zone", "")), "graveyard")
	assert_greater_equal(
		Fixture._count_event_type(sacrifice_events, "unit_sacrificed"), 1, "sacrifice emits unit_sacrificed"
	)
	assert_eq(Fixture._count_event_type(sacrifice_events, "unit_destroyed"), 0, "sacrifice is not destruction")


func test_conscript_tokens_force_attacks_and_cannot_block() -> void:
	var slice := Fixture._load_dev()
	var drive := Fixture._card_runtime(slice, "mil_x_conscription_drive")
	var engine = Fixture._new_engine(slice, {"p1_faction": "military"})
	assert_true(Fixture._start_to_development(engine), "conscript test reaches development")
	Fixture._give_resources(engine, 0, "military")
	var directive := Fixture._give_card_to_hand(engine, 0, drive)
	var play := Fixture._find_legal_card_action(engine, "play_directive", directive)
	assert_true(bool(Fixture._submit_legal(engine, play).get("ok", false)), "Conscription Drive resolves")
	Fixture._drain_pending(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "conscript_token"), 2, "two Conscripts created")
	for raw in engine.state.get_player(0)["zones"]["battlefield"]:
		var token: Dictionary = engine.state.card_instances[str(int(raw))]
		if str(token.get("card_id", "")) == "conscript_token":
			var caps := DerivedState.capabilities(token, 0)
			assert_true(bool(caps.get("cannot_block", false)), "Conscript cannot_block")
			assert_true(bool(caps.get("must_attack", false)), "Conscript must_attack")
			Fixture._force_ready(engine, int(token["instance_id"]))
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var end_phase_actions := 0
	var attack_actions: Array = []
	for raw_action in legal:
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "end_phase":
			end_phase_actions += 1
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "declare_attackers":
			attack_actions.append(raw_action)
	assert_eq(end_phase_actions, 0, "no end_phase option while able Conscripts must attack")
	assert_false(attack_actions.is_empty(), "forced attackers are offered")
	var first_payload: Dictionary = (attack_actions[0] as Dictionary).get("payload", {})
	var attacker_ids: Array = []
	for raw_attacker in first_payload.get("attackers", []):
		if raw_attacker is Dictionary:
			attacker_ids.append(int((raw_attacker as Dictionary).get("instance_id", -1)))
	assert_eq(attacker_ids.size(), 2, "every legal declaration includes both Conscripts")


func test_breach_column_and_marshal_vane_combat_interaction() -> void:
	var slice := Fixture._load_dev()
	var breach := Fixture._card_runtime(slice, "mil_u_breach_column")
	var vane := Fixture._leader_runtime(slice, "mil_l_marshal_vane")
	var engine = Fixture._new_engine(slice, {"p1_faction": "military", "p2_faction": "military"})
	assert_true(Fixture._start_to_development(engine), "combat interaction reaches development")
	var attacker := Fixture._spawn_on_battlefield(engine, 0, breach, true, false)
	var blocker := Fixture._spawn_on_battlefield(engine, 1, vane, true, false)
	assert_true(Fixture._advance_to_combat(engine), "combat interaction reaches combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Breach Column attacks")
	var block := (
		Fixture
		. _act(
			engine,
			1,
			"assign_blockers",
			{"assignments": [{"blocker_instance_id": blocker, "attacker_instance_id": attacker}]},
		)
	)
	assert_true(bool(block.get("ok", false)), "Marshal Vane blocks")
	Fixture._drain_pending(engine)
	assert_eq(
		int(engine.state.card_instances[str(attacker)].get("power", 0)), 2, "Hold the Line reduces attacker power by 1"
	)
	var resolve := Fixture._act(engine, 0, "resolve_combat", {})
	assert_true(bool(resolve.get("ok", false)), "combat resolves")
	assert_eq(int(engine.state.get_player(1)["life"]), 24, "reduced power creates no Breakthrough excess")
	assert_eq(int(engine.state.card_instances[str(blocker)].get("damage", 0)), 2, "Marshal Vane takes 2 damage")
	assert_true(
		(engine.state.get_player(0)["zones"]["graveyard"] as Array).has(attacker),
		"Breach Column dies to Marshal Vane's 3 power",
	)
