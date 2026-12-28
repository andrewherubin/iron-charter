class_name ScenarioProbeVocab
extends RefCounted
## Vocabulary/coverage scanning helpers for ScenarioProbe.

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")

## Canonical launch events covered by the scenario-probe event surface (RESET-13).
## Probe id for each event: scenario_probe:event:<event_id>.
const EVENT_PROBE_IDS = [
	"turn_started",
	"turn_ended",
	"phase_started",
	"phase_ended",
	"unit_deployed",
	"infrastructure_deployed",
	"leader_deployed",
	"permanent_entered_battlefield",
	"token_created",
	"card_played",
	"ability_activated",
	"card_drawn",
	"card_discarded",
	"card_entered_graveyard",
	"card_exiled",
	"unit_processed",
	"processing_left",
	"card_revealed",
	"deck_shuffled",
	"attack_declared",
	"unit_attacks",
	"attacked",
	"unit_blocks",
	"unit_blocked",
	"damage_dealt",
	"life_lost",
	"life_gained",
	"ward_absorbed",
	"ward_expired",
	"counter_added",
	"counter_removed",
	"counter_moved",
	"status_added",
	"status_removed",
	"unit_committed",
	"unit_ready",
	"resource_capacity_gained",
	"resource_spent",
	"debt_added",
	"debt_paid",
	"debt_unpaid",
	"debt_overflow",
	"leverage_overflow",
	"unit_destroyed",
	"permanent_destroyed",
	"leader_destroyed",
	"unit_sacrificed",
	"permanent_sacrificed",
	"leader_sacrificed",
	"operation_triggered",
	"operation_resolved",
	"player_eliminated",
	"game_ended",
]
const TOKEN_PROFILE_IDS: Array[String] = ["citizen_token", "conscript_token"]
const CAPABILITY_FLAG_IDS: Array[String] = [
	"cannot_block",
	"must_attack",
	"cannot_be_blocked",
	"must_be_blocked",
]

const KEYWORD_PROBE_IDS = [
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


static func keyword_probe_ids() -> Array:
	return KEYWORD_PROBE_IDS.duplicate()


static func has_keyword_probe(keyword_id: String) -> bool:
	return KEYWORD_PROBE_IDS.has(keyword_id)


static func keyword_probe_summary() -> Dictionary:
	var probes: Array = []
	for keyword_id in KEYWORD_PROBE_IDS:
		probes.append("scenario_probe:keyword:%s" % keyword_id)
	return {
		"source": "scenario_probe",
		"keywords": KEYWORD_PROBE_IDS.duplicate(),
		"probes": probes,
	}


static func event_probe_ids() -> Array:
	return EVENT_PROBE_IDS.duplicate()


static func has_event_probe(event_id: String) -> bool:
	return EVENT_PROBE_IDS.has(event_id)


static func event_probe_summary() -> Dictionary:
	var probes: Array = []
	for event_id in EVENT_PROBE_IDS:
		probes.append("scenario_probe:event:%s" % event_id)
	return {
		"source": "scenario_probe",
		"events": EVENT_PROBE_IDS.duplicate(),
		"probes": probes,
	}


static func token_probe_ids() -> Array:
	var probes: Array = []
	for token_id in TOKEN_PROFILE_IDS:
		probes.append("scenario_probe:token:%s" % token_id)
	return probes


static func capability_flag_probe_ids() -> Array:
	var probes: Array = []
	for flag_id in CAPABILITY_FLAG_IDS:
		probes.append("scenario_probe:capability_flag:%s" % flag_id)
	return probes


static func hook_probe_summary() -> Dictionary:
	var probes: Array = []
	probes.append_array(token_probe_ids())
	probes.append_array(capability_flag_probe_ids())
	for op_id in ["add_counter", "remove_counter", "move_counter"]:
		probes.append("scenario_probe:op:%s" % op_id)
	return {
		"source": "scenario_probe",
		"tokens": TOKEN_PROFILE_IDS.duplicate(),
		"capability_flags": CAPABILITY_FLAG_IDS.duplicate(),
		"ops": ["add_counter", "remove_counter", "move_counter"],
		"probes": probes,
	}


static func event_probe_context(
	engine,
	trigger: String,
	source_id: int,
	source_card: Dictionary,
	other_id: int,
	other_card: Dictionary,
	ability: Dictionary = {}
) -> Dictionary:
	var source_card_id := str(source_card.get("card_id", ""))
	var other_card_id := str(other_card.get("card_id", ""))
	var ability_text := JSON.stringify(ability).to_lower() if not ability.is_empty() else ""
	var result: Dictionary = {}
	if trigger == "card_entered_graveyard":
		result = {
			"entered_instance_id": other_id,
			"card_id": other_card_id,
			"card_type": str(other_card.get("kind", "")),
			"from_zone": "battlefield",
			"graveyard_seat": 0,
			"owner_seat": 0,
			"source": "probe",
			"entered_token": false,
		}
	elif trigger in ["unit_destroyed", "leader_destroyed", "permanent_destroyed"]:
		var destroyed_token := ability_text.find('"field":"token"') != -1 and ability_text.find('"right":true') != -1
		result = {
			"subject": source_id,
			"subject_kind": "card",
			"destroyed_instance_id": source_id,
			"event_subject_instance_id": source_id,
			"event_subject_kind": "card",
			"card_id": source_card_id,
			"kind": str(source_card.get("kind", "")),
			"source": source_id,
			"actor_seat": 0,
			"controller": 0,
			"event_controller_seat": 0,
			"token": destroyed_token,
			"destroyed_token": destroyed_token,
			"snapshot": EventContext.card_snapshot(engine, source_card) if not source_card.is_empty() else {},
		}
	elif trigger in ["unit_sacrificed", "leader_sacrificed", "permanent_sacrificed"]:
		result = {
			"actor_seat": 0,
			"controller": 0,
			"subject": other_id,
			"subject_kind": "card",
			"event_subject_instance_id": other_id,
			"event_subject_kind": "card",
			"sacrificed_instance_id": other_id,
			"card_id": other_card_id,
			"kind": str(other_card.get("kind", "")),
			"source": "probe",
			"token": false,
			"sacrificed_token": false,
		}
	elif trigger in ["turn_started", "turn_ended"]:
		result = {"active_seat": 0, "turn_number": engine.state.turn_number, "actor_seat": 0}
	elif trigger in ["phase_started", "phase_ended"]:
		result = {"phase": "development", "active_seat": 0}
	elif trigger == "unit_attacks":
		result = {
			"subject": source_id,
			"instance_id": source_id,
			"card_id": source_card_id,
			"attacker_instance_id": source_id,
			"target_seat": 1,
			"defending_seat": 1,
			"defending_player": 1,
			"attacker_seat": 0,
		}
	elif trigger in ["attack_declared", "attacked"]:
		result = {
			"subject": source_id,
			"attacker_seat": 0,
			"defending_seat": 1,
			"defending_player": 1,
			"declarations": [{"instance_id": source_id, "target_seat": 1}],
		}
	elif trigger == "unit_blocks":
		result = {
			"subject": source_id,
			"blocker_instance_id": source_id,
			"instance_id": source_id,
			"attacker_instance_id": other_id,
			"attacker": other_id,
			"defender_seat": 0,
			"event_subject_instance_id": source_id,
		}
	elif trigger == "unit_blocked":
		result = {
			"attacker_instance_id": other_id,
			"instance_id": other_id,
			"blockers": [source_id],
			"defending_seat": 0,
		}
	elif trigger == "damage_dealt":
		result = {
			"source_instance_id": source_id,
			"target_instance_id": other_id,
			"target_seat": 1,
			"kind": "effect",
			"target_kind": "card",
			"amount": 1,
		}
	elif (
		trigger
		in [
			"unit_deployed",
			"infrastructure_deployed",
			"leader_deployed",
			"permanent_entered_battlefield",
			"token_created",
			"card_played",
			"ability_activated",
			"card_drawn",
			"card_discarded",
			"card_exiled",
			"unit_processed",
			"processing_left",
		]
	):
		result = {
			"subject": source_id,
			"instance_id": source_id,
			"card_id": source_card_id,
			"card_type": str(source_card.get("kind", "")),
			"deployed_seat": 0,
			"entered_instance_id": source_id,
			"actor_seat": 0,
			"controller": 0,
			"active_seat": 0,
			"token_profile": "citizen_token",
			"token": "citizen_token",
			"count": 1,
			"resource_faction": "industry",
			"faction": "industry",
			"destination": "hand",
			"from_zone": "hand",
			"reason": "probe",
		}
	elif trigger in ["unit_committed", "unit_ready"]:
		result = {
			"instance_id": source_id,
			"subject": source_id,
			"subject_kind": "card",
			"event_subject_instance_id": source_id,
			"event_subject_kind": "card",
			"card_id": source_card_id,
			"unit": source_id,
			"actor_seat": 0,
			"controller": 0,
			"reason": "exert",
		}
	elif trigger in ["counter_added", "counter_removed", "counter_moved"]:
		var counter_id := "+1/+1"
		if ability_text.find("command") != -1:
			counter_id = "command"
		elif ability_text.find("leverage") != -1:
			counter_id = "leverage"
		elif ability_text.find("debt") != -1:
			counter_id = "debt"
		var counter_reason := "probe"
		if trigger == "counter_removed" and ability_text.find('"right":"cost"') != -1:
			counter_reason = "cost"
		if counter_id == "+1/+1":
			var context_card_id := other_id
			var context_card_id_text := other_card_id
			if engine != null:
				for raw_iid in engine.state.get_player(0).get("zones", {}).get("battlefield", []):
					var battlefield_card: Dictionary = engine.state.card_instances.get(str(int(raw_iid)), {})
					if str(battlefield_card.get("kind", "")) in ["unit", "leader"]:
						context_card_id = int(raw_iid)
						context_card_id_text = str(battlefield_card.get("card_id", ""))
						break
			result = {
				"actor_seat": 0,
				"controller": 0,
				"subject": context_card_id,
				"subject_kind": "card",
				"event_subject_instance_id": context_card_id,
				"event_subject_kind": "card",
				"counter_id": counter_id,
				"target_instance_id": context_card_id,
				"card_id": context_card_id_text,
				"from_instance_id": source_id,
				"to_instance_id": context_card_id,
				"amount": 1,
				"reason": counter_reason,
			}
		else:
			result = {
				"actor_seat": 0,
				"controller": 0,
				"seat": 0,
				"target_seat": 0,
				"subject": 0,
				"subject_kind": "player",
				"event_subject_seat": 0,
				"event_subject_kind": "player",
				"counter_id": counter_id,
				"target_instance_id": other_id,
				"from_instance_id": source_id,
				"to_instance_id": other_id,
				"amount": 1,
				"reason": counter_reason,
			}
	elif trigger in ["status_added", "status_removed"]:
		result = {
			"status_id": "pinned",
			"target_instance_id": other_id,
			"card_id": other_card_id,
			"reason": "probe",
		}
	elif trigger in ["life_lost", "life_gained"]:
		result = {"seat": 0, "amount": 1, "cause": "effect"}
	elif trigger in ["resource_capacity_gained", "resource_spent"]:
		result = {
			"faction": "industry",
			"resource": "industry",
			"amount": 1,
			"source": "effect",
			"instance_id": source_id,
		}
	elif trigger in ["debt_added", "debt_paid", "debt_unpaid", "ward_absorbed", "ward_expired"]:
		result = {
			"seat": 1,
			"target_seat": 1,
			"subject": 1,
			"subject_kind": "player",
			"event_subject_seat": 1,
			"event_subject_kind": "player",
			"actor_seat": 0,
			"controller": 1,
			"amount": 1,
			"cause": "effect",
			"source": "probe",
		}
	elif trigger in ["operation_triggered", "operation_resolved"]:
		result = {"instance_id": source_id, "card_id": source_card_id, "trigger": "turn_started"}
	return result


static func ability_effect_ops(ability: Dictionary) -> Array:
	var out: Array = []
	var effects = ability.get("effects", [])
	if effects is Array:
		for raw in effects:
			if raw is Dictionary and str((raw as Dictionary).get("op", "")) != "":
				out.append(str((raw as Dictionary).get("op", "")))
	return out


static func mechanics_summary(
	content: Dictionary, abilities: Dictionary, event_totals: Dictionary, options: Dictionary
) -> Dictionary:
	var ops_defined: Array = []
	var triggers_defined: Array = []
	var scopes_defined: Array = []
	var durations_defined: Array = []
	var timings_defined: Array = []
	var ops_exercised: Array = []
	var triggers_exercised: Array = []
	var scopes_exercised: Array = []
	var durations_exercised: Array = []
	var selector_relations_defined: Array = []
	var selector_relations_exercised: Array = []
	var selector_filters_defined: Array = []
	var selector_filters_exercised: Array = []
	var expression_operators_defined: Array = []
	var expression_operators_exercised: Array = []
	var cost_components_defined: Array = []
	var cost_components_exercised: Array = []
	var keywords_defined: Array = KEYWORD_PROBE_IDS.duplicate()
	var keywords_exercised: Array = []
	for raw_keyword in options.get("keyword_probes_exercised", []):
		_add_unique(keywords_exercised, str(raw_keyword))
	var decision_kinds_defined: Array = DecisionManager.IMPLEMENTED_DECISION_KINDS.duplicate()
	var decision_kinds_exercised: Array = []
	var ast_nodes_defined: Array = AstNodes.IMPLEMENTED_AST_NODE_IDS.duplicate()
	var ast_nodes_exercised: Array = []
	for raw_decision_kind in options.get("decision_probes_exercised", []):
		_add_unique(decision_kinds_exercised, str(raw_decision_kind))
	for raw_ast_node in options.get("ast_nodes_exercised", []):
		_add_unique(ast_nodes_exercised, str(raw_ast_node))
	for raw_ability in abilities.values():
		if not (raw_ability is Dictionary):
			continue
		var ability: Dictionary = raw_ability
		var measured := bool(ability.get("measured", false))
		var trigger := str(ability.get("trigger", ""))
		var timing := str(ability.get("timing", ""))
		if trigger != "":
			_add_unique(triggers_defined, trigger)
			if measured:
				_add_unique(triggers_exercised, trigger)
		if timing != "":
			_add_unique(timings_defined, timing)
		for op in ability.get("effects", []):
			if not (op is String):
				continue
			_add_unique(ops_defined, str(op))
			if measured:
				_add_unique(ops_exercised, str(op))
	for raw in content.get("cards", []):
		if not (raw is Dictionary):
			continue
		var card_abilities: Array = ContentRuntimeScript.definition_abilities(raw, content.get("keywords_by_id", {}))
		_scan_effect_vocab(
			card_abilities, ops_defined, triggers_defined, scopes_defined, durations_defined, timings_defined
		)
		_scan_selector_expression_vocab(
			card_abilities, selector_relations_defined, selector_filters_defined, expression_operators_defined
		)
		_scan_selector_expression_vocab(
			raw.get("abilities", []), selector_relations_defined, selector_filters_defined, expression_operators_defined
		)
		_scan_cost_vocab(raw.get("cost", null), cost_components_defined)
		_scan_ability_costs(card_abilities, cost_components_defined)
		_scan_ability_costs(raw.get("abilities", []), cost_components_defined)
	for raw2 in content.get("leaders", []):
		if raw2 is Dictionary:
			var leader_abilities: Array = ContentRuntimeScript.definition_abilities(
				raw2, content.get("keywords_by_id", {})
			)
			_scan_effect_vocab(
				leader_abilities, ops_defined, triggers_defined, scopes_defined, durations_defined, timings_defined
			)
			_scan_selector_expression_vocab(
				leader_abilities, selector_relations_defined, selector_filters_defined, expression_operators_defined
			)
			_scan_selector_expression_vocab(
				raw2.get("abilities", []),
				selector_relations_defined,
				selector_filters_defined,
				expression_operators_defined
			)
			_scan_cost_vocab(raw2.get("cost", null), cost_components_defined)
			_scan_ability_costs(leader_abilities, cost_components_defined)
			_scan_ability_costs(raw2.get("abilities", []), cost_components_defined)
	for raw3 in content.get("doctrines", []):
		if not (raw3 is Dictionary):
			continue
		var doctrine: Dictionary = raw3
		var activated = doctrine.get("activated_ability", {})
		if activated is Dictionary:
			_scan_ability(activated, ops_defined, triggers_defined, scopes_defined, durations_defined, timings_defined)
			_scan_selector_expression_vocab(
				[activated], selector_relations_defined, selector_filters_defined, expression_operators_defined
			)
			_scan_cost_vocab(activated.get("cost", null), cost_components_defined)
		var persistent = doctrine.get("persistent_effect", {})
		if persistent is Dictionary:
			_scan_effects(persistent.get("effects", []), scopes_defined, durations_defined)
			_scan_selector_expression_vocab(
				[{"effects": persistent.get("effects", [])}],
				selector_relations_defined,
				selector_filters_defined,
				expression_operators_defined
			)
		_scan_selector_expression_vocab(
			doctrine.get("abilities", []),
			selector_relations_defined,
			selector_filters_defined,
			expression_operators_defined
		)
		_scan_ability_costs(doctrine.get("abilities", []), cost_components_defined)
	# Every successfully probed card/leader/doctrine contributes its ops to exercised coverage.
	var measured_abilities := 0
	for ability2 in abilities.values():
		if ability2 is Dictionary and bool((ability2 as Dictionary).get("measured", false)):
			measured_abilities += 1
	# Derive exercised ops/scopes/durations from measured abilities by mapping keys to source definitions.
	for source_key in content.get("cards_by_id", {}).keys():
		var source_def = content.get("cards_by_id", {})[source_key]
		if source_def is Dictionary and _source_measured(str(source_key), "card", abilities):
			var measured_card_abilities: Array = ContentRuntimeScript.definition_abilities(
				source_def, content.get("keywords_by_id", {})
			)
			_add_ability_list_vocab(measured_card_abilities, ops_exercised, scopes_exercised, durations_exercised)
			_scan_selector_expression_vocab(
				measured_card_abilities,
				selector_relations_exercised,
				selector_filters_exercised,
				expression_operators_exercised
			)
			_scan_selector_expression_vocab(
				source_def.get("abilities", []),
				selector_relations_exercised,
				selector_filters_exercised,
				expression_operators_exercised
			)
			_scan_cost_vocab(source_def.get("cost", null), cost_components_exercised)
			_scan_ability_costs(measured_card_abilities, cost_components_exercised)
			_scan_ability_costs(source_def.get("abilities", []), cost_components_exercised)
	for source_key2 in content.get("leaders_by_id", {}).keys():
		var leader_def = content.get("leaders_by_id", {})[source_key2]
		if leader_def is Dictionary and _source_measured(str(source_key2), "leader", abilities):
			var measured_leader_abilities: Array = ContentRuntimeScript.definition_abilities(
				leader_def, content.get("keywords_by_id", {})
			)
			_add_ability_list_vocab(measured_leader_abilities, ops_exercised, scopes_exercised, durations_exercised)
			_scan_selector_expression_vocab(
				measured_leader_abilities,
				selector_relations_exercised,
				selector_filters_exercised,
				expression_operators_exercised
			)
			_scan_selector_expression_vocab(
				leader_def.get("abilities", []),
				selector_relations_exercised,
				selector_filters_exercised,
				expression_operators_exercised
			)
			_scan_cost_vocab(leader_def.get("cost", null), cost_components_exercised)
			_scan_ability_costs(measured_leader_abilities, cost_components_exercised)
			_scan_ability_costs(leader_def.get("abilities", []), cost_components_exercised)
	for source_key3 in content.get("doctrines_by_id", {}).keys():
		var doc_def = content.get("doctrines_by_id", {})[source_key3]
		if doc_def is Dictionary and _source_measured(str(source_key3), "doctrine", abilities):
			var act = doc_def.get("activated_ability", {})
			if act is Dictionary:
				_add_ability_list_vocab([act], ops_exercised, scopes_exercised, durations_exercised)
				_scan_selector_expression_vocab(
					[act], selector_relations_exercised, selector_filters_exercised, expression_operators_exercised
				)
				_scan_cost_vocab(act.get("cost", null), cost_components_exercised)
			var pers = doc_def.get("persistent_effect", {})
			if pers is Dictionary:
				_add_effects_vocab(pers.get("effects", []), ops_exercised, scopes_exercised, durations_exercised)
				_scan_selector_expression_vocab(
					[{"effects": pers.get("effects", [])}],
					selector_relations_exercised,
					selector_filters_exercised,
					expression_operators_exercised
				)
			_scan_selector_expression_vocab(
				doc_def.get("abilities", []),
				selector_relations_exercised,
				selector_filters_exercised,
				expression_operators_exercised
			)
			_scan_ability_costs(doc_def.get("abilities", []), cost_components_exercised)
	ops_defined.sort()
	triggers_defined.sort()
	scopes_defined.sort()
	durations_defined.sort()
	timings_defined.sort()
	ops_exercised.sort()
	triggers_exercised.sort()
	scopes_exercised.sort()
	durations_exercised.sort()
	selector_relations_defined.sort()
	selector_relations_exercised.sort()
	selector_filters_defined.sort()
	selector_filters_exercised.sort()
	expression_operators_defined.sort()
	expression_operators_exercised.sort()
	cost_components_defined.sort()
	cost_components_exercised.sort()
	decision_kinds_defined.sort()
	decision_kinds_exercised.sort()
	ast_nodes_defined.sort()
	ast_nodes_exercised.sort()
	keywords_defined.sort()
	keywords_exercised.sort()
	return {
		"source": "scenario_probe",
		"abilities_total": abilities.size(),
		"abilities_measured": measured_abilities,
		"ops_defined": ops_defined,
		"ops_exercised": ops_exercised,
		"triggers_defined": triggers_defined,
		"triggers_exercised": triggers_exercised,
		"scopes_defined": scopes_defined,
		"scopes_exercised": scopes_exercised,
		"durations_defined": durations_defined,
		"durations_exercised": durations_exercised,
		"timings_defined": timings_defined,
		"selector_relations_defined": selector_relations_defined,
		"selector_relations_exercised": selector_relations_exercised,
		"selector_filters_defined": selector_filters_defined,
		"selector_filters_exercised": selector_filters_exercised,
		"expression_operators_defined": expression_operators_defined,
		"expression_operators_exercised": expression_operators_exercised,
		"cost_components_defined": cost_components_defined,
		"cost_components_exercised": cost_components_exercised,
		"decision_kinds_defined": decision_kinds_defined,
		"decision_kinds_exercised": decision_kinds_exercised,
		"ast_nodes_defined": ast_nodes_defined,
		"ast_nodes_exercised": ast_nodes_exercised,
		"keywords_defined": keywords_defined,
		"keywords_exercised": keywords_exercised,
		"event_totals": event_totals,
		"options": options.duplicate(true),
	}


static func _source_measured(source_id: String, kind: String, abilities: Dictionary) -> bool:
	for raw in abilities.values():
		if raw is Dictionary:
			var a: Dictionary = raw
			if str(a.get("source_id", "")) == source_id and str(a.get("source_kind", "")) == kind:
				if not bool(a.get("measured", false)):
					return false
	return true


static func _scan_effect_vocab(
	abilities_raw, ops: Array, triggers: Array, scopes: Array, durations: Array, timings: Array
) -> void:
	if not (abilities_raw is Array):
		return
	for raw in abilities_raw:
		if raw is Dictionary:
			_scan_ability(raw, ops, triggers, scopes, durations, timings)


static func _scan_ability(
	ability: Dictionary, ops: Array, triggers: Array, scopes: Array, durations: Array, timings: Array
) -> void:
	var kind := str(ability.get("kind", ""))
	if kind == "triggered":
		var tr := str(ability.get("trigger", ""))
		if tr != "":
			_add_unique(triggers, tr)
	if kind == "activated":
		var tm := str(ability.get("timing", ""))
		if tm != "":
			_add_unique(timings, tm)
	_scan_effects(ability.get("effects", []), scopes, durations)
	for op in ability_effect_ops(ability):
		_add_unique(ops, op)


static func _scan_effects(effects_raw, scopes: Array, durations: Array) -> void:
	if not (effects_raw is Array):
		return
	for raw in effects_raw:
		if not (raw is Dictionary):
			continue
		var target = (raw as Dictionary).get("target", null)
		if target is Dictionary:
			var scope := str((target as Dictionary).get("scope", ""))
			if scope != "":
				_add_unique(scopes, scope)
		var duration := str((raw as Dictionary).get("duration", ""))
		if duration != "":
			_add_unique(durations, duration)


static func _add_ability_list_vocab(abilities_raw, ops: Array, scopes: Array, durations: Array) -> void:
	if not (abilities_raw is Array):
		return
	for raw in abilities_raw:
		if raw is Dictionary:
			for op in ability_effect_ops(raw):
				_add_unique(ops, op)
			_add_effects_vocab((raw as Dictionary).get("effects", []), ops, scopes, durations)


static func _add_effects_vocab(effects_raw, ops: Array, scopes: Array, durations: Array) -> void:
	_scan_effects(effects_raw, scopes, durations)
	if not (effects_raw is Array):
		return
	for raw in effects_raw:
		if raw is Dictionary:
			var op := str((raw as Dictionary).get("op", ""))
			if op != "":
				_add_unique(ops, op)


static func _scan_selector_expression_vocab(abilities_raw, relations: Array, filters: Array, operators: Array) -> void:
	if not (abilities_raw is Array):
		return
	for raw_ability in abilities_raw:
		if not (raw_ability is Dictionary):
			continue
		var ability: Dictionary = raw_ability
		var raw_selectors = ability.get("selectors", null)
		if raw_selectors is Dictionary:
			for selector_name in (raw_selectors as Dictionary).keys():
				var raw_selector = (raw_selectors as Dictionary)[selector_name]
				if raw_selector is Dictionary:
					_collect_selector_vocab(raw_selector, relations, filters)
		var raw_condition = ability.get("condition", null)
		if raw_condition is Dictionary:
			_collect_expression_vocab(raw_condition, relations, filters, operators)
		var raw_effects = ability.get("effects", null)
		if raw_effects is Array:
			for raw_effect in raw_effects:
				if not (raw_effect is Dictionary):
					continue
				var effect_dict: Dictionary = raw_effect
				var raw_target = effect_dict.get("target", null)
				if raw_target is Dictionary:
					var target_dict: Dictionary = raw_target
					if target_dict.has("controller") and not target_dict.has("scope"):
						_collect_selector_vocab(target_dict, relations, filters)
					elif target_dict.has("scope"):
						var restrictions: Array = []
						if target_dict.get("restrictions", []) is Array:
							restrictions = target_dict.get("restrictions", [])
						var normalized_selector := SelectorResolver.selector_from_legacy_scope(
							str(target_dict.get("scope", "")), restrictions, target_dict
						)
						_collect_normalized_selector_vocab(normalized_selector, relations, filters)


static func _collect_selector_vocab(raw_selector: Dictionary, relations: Array, filters: Array) -> void:
	var normalized_selector := SelectorResolver.normalize_selector(raw_selector)
	_collect_normalized_selector_vocab(normalized_selector, relations, filters)


static func _collect_normalized_selector_vocab(
	normalized_selector: Dictionary, relations: Array, filters: Array
) -> void:
	_add_unique(relations, str(normalized_selector.get("controller", "")))
	var raw_filters = normalized_selector.get("filters", [])
	if raw_filters is Array:
		for raw_filter in raw_filters:
			if raw_filter is Dictionary:
				_add_unique(filters, str((raw_filter as Dictionary).get("id", "")))


static func _collect_expression_vocab(expr: Variant, relations: Array, filters: Array, operators: Array) -> void:
	if expr is Dictionary:
		var expr_dict: Dictionary = expr
		if expr_dict.has("op"):
			_add_unique(operators, str(expr_dict.get("op", "")))
		if expr_dict.has("selector"):
			var raw_selector = expr_dict.get("selector", null)
			if raw_selector is Dictionary and not (raw_selector as Dictionary).has("slot"):
				_collect_selector_vocab(raw_selector, relations, filters)
		for key in expr_dict.keys():
			var value = expr_dict[key]
			if value is Dictionary or value is Array:
				_collect_expression_vocab(value, relations, filters, operators)
	elif expr is Array:
		for raw_item in expr:
			if raw_item is Dictionary or raw_item is Array:
				_collect_expression_vocab(raw_item, relations, filters, operators)


static func _scan_cost_vocab(raw_cost: Variant, cost_components: Array) -> void:
	if raw_cost == null:
		return
	if raw_cost is Dictionary:
		var dict_cost: Dictionary = raw_cost
		if dict_cost.is_empty():
			return
		if not (
			dict_cost.has("generic") or dict_cost.has("pips") or dict_cost.has("type") or dict_cost.has("component")
		):
			return
	elif not (raw_cost is Array):
		return
	var normalized := CostManager.normalize_cost(raw_cost)
	if not bool(normalized.get("ok", false)):
		return
	for raw_comp in normalized.get("components", []):
		if raw_comp is Dictionary:
			_add_unique(cost_components, str((raw_comp as Dictionary).get("type", "")))


static func _scan_ability_costs(abilities_raw: Variant, cost_components: Array) -> void:
	if not (abilities_raw is Array):
		return
	for raw_ability in abilities_raw:
		if raw_ability is Dictionary:
			_scan_cost_vocab((raw_ability as Dictionary).get("cost", null), cost_components)


static func _add_unique(arr: Array, value: String) -> void:
	if value != "" and not arr.has(value):
		arr.append(value)
