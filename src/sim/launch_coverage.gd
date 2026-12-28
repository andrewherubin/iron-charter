class_name LaunchCoverage
extends RefCounted
## RESET-18 scenario-probe coverage manifest and compiled-content coverage
## summary (launch ops/events/keywords + current legacy/dev content).

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const ScenarioProbeVocabScript = preload("res://src/sim/scenario_probe_vocab.gd")

const REGISTRY_PATH := "res://data/content/effect-vocabulary.json"


static func _load_vocabulary_registry() -> Dictionary:
	var file := FileAccess.open(REGISTRY_PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}


static func _launch_ids(registry: Dictionary, table_name: String) -> Array:
	var ids: Array = []
	var raw_table = registry.get(table_name, [])
	if raw_table is Array:
		for raw_entry in raw_table:
			if raw_entry is Dictionary and str((raw_entry as Dictionary).get("status", "")) == "launch":
				ids.append(str((raw_entry as Dictionary).get("id", "")))
	ids.sort()
	return ids


static func content_coverage_summary(
	content: Dictionary, abilities: Dictionary, probe_results: Dictionary = {}
) -> Dictionary:
	var cards_total := _as_array_local(content.get("cards", [])).size()
	var leaders_total := _as_array_local(content.get("leaders", [])).size()
	var doctrines_total := _as_array_local(content.get("doctrines", [])).size()
	var keywords_by_id: Dictionary = _as_dict_local(content.get("keywords_by_id", {}))
	var abilities_total := 0
	var abilities_measured := 0
	var missing_abilities: Array = []
	var ops_defined: Array = []
	var ops_exercised: Array = []
	var keywords_defined: Array = []
	var keywords_exercised: Array = []
	var triggers_defined: Array = []
	var triggers_exercised: Array = []
	var scopes_defined: Array = []
	var scopes_exercised: Array = []
	var definitions: Array = []
	for raw_card in _as_array_local(content.get("cards", [])):
		if raw_card is Dictionary:
			definitions.append({"kind": "card", "id": str((raw_card as Dictionary).get("id", ""))})
	for raw_leader in _as_array_local(content.get("leaders", [])):
		if raw_leader is Dictionary:
			definitions.append({"kind": "leader", "id": str((raw_leader as Dictionary).get("id", ""))})
	for raw_doctrine in _as_array_local(content.get("doctrines", [])):
		if raw_doctrine is Dictionary:
			definitions.append({"kind": "doctrine", "id": str((raw_doctrine as Dictionary).get("id", ""))})
	for raw_def in definitions:
		var def_info: Dictionary = raw_def
		var source_id := str(def_info.get("id", ""))
		var source_kind := str(def_info.get("kind", ""))
		var source_def: Dictionary = {}
		if source_kind == "card":
			source_def = _as_dict_local((content.get("cards_by_id", {}) as Dictionary).get(source_id, {}))
		elif source_kind == "leader":
			source_def = _as_dict_local((content.get("leaders_by_id", {}) as Dictionary).get(source_id, {}))
		else:
			source_def = _as_dict_local((content.get("doctrines_by_id", {}) as Dictionary).get(source_id, {}))
		if source_def.is_empty():
			continue
		var def_abilities: Array = []
		if source_kind == "doctrine":
			var raw_doctrine_abilities = source_def.get("abilities", [])
			if raw_doctrine_abilities is Array and not (raw_doctrine_abilities as Array).is_empty():
				def_abilities = raw_doctrine_abilities
			else:
				var activated = source_def.get("activated_ability", {})
				if activated is Dictionary and not (activated as Dictionary).is_empty():
					def_abilities.append(activated)
				var persistent = source_def.get("persistent_effect", {})
				if persistent is Dictionary:
					for raw_effect in _as_array_local((persistent as Dictionary).get("effects", [])):
						def_abilities.append({"kind": "static", "effects": [raw_effect]})
		else:
			def_abilities = ContentRuntimeScript.definition_abilities(source_def, keywords_by_id)
		var def_measured := 0
		for idx in range(def_abilities.size()):
			abilities_total += 1
			var ability: Dictionary = _as_dict_local(def_abilities[idx])
			var trigger := str(ability.get("trigger", "")) if ability.get("trigger", null) != null else ""
			if trigger != "":
				_add_unique(triggers_defined, trigger)
			for raw_effect in _as_array_local(ability.get("effects", [])):
				var effect := _as_dict_local(raw_effect)
				if str(effect.get("op", "")) != "":
					_add_unique(ops_defined, str(effect.get("op", "")))
				var target = effect.get("target", null)
				if target is Dictionary and str((target as Dictionary).get("scope", "")) != "":
					_add_unique(scopes_defined, str((target as Dictionary).get("scope", "")))
				for raw_nested in _as_array_local(effect.get("then", [])):
					if raw_nested is Dictionary and str((raw_nested as Dictionary).get("op", "")) != "":
						_add_unique(ops_defined, str((raw_nested as Dictionary).get("op", "")))
						var nested_target = (raw_nested as Dictionary).get("target", null)
						if nested_target is Dictionary and str((nested_target as Dictionary).get("scope", "")) != "":
							_add_unique(scopes_defined, str((nested_target as Dictionary).get("scope", "")))
			var ability_key := "%s#%d" % [source_id, idx]
			var recorded: Dictionary = _as_dict_local(abilities.get(ability_key, {}))
			if bool(recorded.get("measured", false)):
				abilities_measured += 1
				def_measured += 1
				if trigger != "":
					_add_unique(triggers_exercised, trigger)
				for raw_effect2 in _as_array_local(ability.get("effects", [])):
					var effect2 := _as_dict_local(raw_effect2)
					if str(effect2.get("op", "")) != "":
						_add_unique(ops_exercised, str(effect2.get("op", "")))
					var target2 = effect2.get("target", null)
					if target2 is Dictionary and str((target2 as Dictionary).get("scope", "")) != "":
						_add_unique(scopes_exercised, str((target2 as Dictionary).get("scope", "")))
					for raw_nested2 in _as_array_local(effect2.get("then", [])):
						if raw_nested2 is Dictionary and str((raw_nested2 as Dictionary).get("op", "")) != "":
							_add_unique(ops_exercised, str((raw_nested2 as Dictionary).get("op", "")))
							var nested_target2 = (raw_nested2 as Dictionary).get("target", null)
							if (
								nested_target2 is Dictionary
								and str((nested_target2 as Dictionary).get("scope", "")) != ""
							):
								_add_unique(scopes_exercised, str((nested_target2 as Dictionary).get("scope", "")))
			else:
				missing_abilities.append(ability_key)
		for raw_keyword in _as_array_local(source_def.get("keywords", [])):
			if raw_keyword is Dictionary:
				var keyword_id := str((raw_keyword as Dictionary).get("id", ""))
				if keyword_id != "":
					_add_unique(keywords_defined, keyword_id)
					if def_measured == def_abilities.size():
						_add_unique(keywords_exercised, keyword_id)
	var cards_probed := 0
	for raw_result in _as_dict_local(probe_results.get("cards", {})).values():
		if raw_result is Dictionary and bool((raw_result as Dictionary).get("ok", false)):
			cards_probed += 1
	var leaders_probed := 0
	for raw_result2 in _as_dict_local(probe_results.get("leaders", {})).values():
		if raw_result2 is Dictionary and bool((raw_result2 as Dictionary).get("ok", false)):
			leaders_probed += 1
	var doctrines_probed := 0
	for raw_result3 in _as_dict_local(probe_results.get("doctrines", {})).values():
		if raw_result3 is Dictionary and bool((raw_result3 as Dictionary).get("ok", false)):
			doctrines_probed += 1
	var missing_ops: Array = []
	for op in ops_defined:
		if not ops_exercised.has(op):
			missing_ops.append(op)
	var missing_keywords: Array = []
	for keyword_id3 in keywords_defined:
		if not keywords_exercised.has(keyword_id3):
			missing_keywords.append(keyword_id3)
	var all_covered := (
		missing_abilities.is_empty()
		and missing_ops.is_empty()
		and missing_keywords.is_empty()
		and cards_probed == cards_total
		and leaders_probed == leaders_total
		and doctrines_probed == doctrines_total
		and abilities_measured == abilities_total
	)
	return {
		"cards_total": cards_total,
		"cards_probed": cards_probed,
		"leaders_total": leaders_total,
		"leaders_probed": leaders_probed,
		"doctrines_total": doctrines_total,
		"doctrines_probed": doctrines_probed,
		"abilities_total": abilities_total,
		"abilities_measured": abilities_measured,
		"missing_abilities": missing_abilities,
		"ops_defined": ops_defined,
		"ops_exercised": ops_exercised,
		"missing_ops": missing_ops,
		"keywords_defined": keywords_defined,
		"keywords_exercised": keywords_exercised,
		"missing_keywords": missing_keywords,
		"triggers_defined": triggers_defined,
		"triggers_exercised": triggers_exercised,
		"scopes_defined": scopes_defined,
		"scopes_exercised": scopes_exercised,
		"all_covered": all_covered,
	}


static func launch_coverage_manifest(options: Dictionary, mechanics: Dictionary) -> Dictionary:
	var registry := _load_vocabulary_registry()
	var ops_exercised: Array = _as_array_local(options.get("launch_ops_exercised", []))
	var template_exercised: Array = _as_array_local(options.get("keyword_probes_exercised", []))
	var runtime_exercised: Array = _as_array_local(options.get("launch_keywords_exercised", []))
	var decision_kinds_exercised: Array = _as_array_local(options.get("decision_probes_exercised", []))
	var launch_ops: Array = []
	var launch_events: Array = []
	var launch_keywords: Array = []
	var missing: Array = []
	for raw_op in _launch_ids(registry, "ops"):
		var op_id := str(raw_op)
		var covered := ops_exercised.has(op_id)
		launch_ops.append({"id": op_id, "covered": covered})
		if not covered:
			missing.append("op:%s" % op_id)
	var events_table = registry.get("events", [])
	var event_ids_by_id: Dictionary = {}
	if events_table is Array:
		for raw_event in events_table:
			if raw_event is Dictionary:
				event_ids_by_id[str((raw_event as Dictionary).get("id", ""))] = raw_event
	for raw_event_id in _launch_ids(registry, "events"):
		var event_id := str(raw_event_id)
		var entry: Dictionary = _as_dict_local(event_ids_by_id.get(event_id, {}))
		var probe := str(entry.get("probe", ""))
		var covered2 := false
		if probe.begins_with("scenario_probe:event:"):
			covered2 = ScenarioProbeVocabScript.EVENT_PROBE_IDS.has(event_id)
		elif probe == "scenario_probe:decision":
			var decision_ids: Array = []
			var decision_table = registry.get("decision_kinds", [])
			if decision_table is Array:
				for raw_decision in decision_table as Array:
					if (
						raw_decision is Dictionary
						and str((raw_decision as Dictionary).get("status", "")) == "launch"
						and str((raw_decision as Dictionary).get("id", "")) != ""
					):
						decision_ids.append(str((raw_decision as Dictionary).get("id", "")))
			covered2 = true
			for decision_id in decision_ids:
				if not decision_kinds_exercised.has(decision_id):
					covered2 = false
					break
		launch_events.append({"id": event_id, "covered": covered2, "probe": probe})
		if not covered2:
			missing.append("event:%s" % event_id)
	for raw_keyword in _launch_ids(registry, "keywords"):
		var keyword_id := str(raw_keyword)
		var template_covered := template_exercised.has(keyword_id)
		var runtime_covered := runtime_exercised.has(keyword_id)
		(
			launch_keywords
			. append(
				{
					"id": keyword_id,
					"template_covered": template_covered,
					"runtime_covered": runtime_covered,
					"covered": template_covered and runtime_covered,
				}
			)
		)
		if not template_covered:
			missing.append("keyword_template:%s" % keyword_id)
		if not runtime_covered:
			missing.append("keyword_runtime:%s" % keyword_id)
	var dev_summary: Dictionary = _as_dict_local(mechanics.get("dev_content", {}))
	if not bool(dev_summary.get("all_covered", false)):
		for raw_missing in _as_array_local(dev_summary.get("missing_abilities", [])):
			missing.append("dev_ability:%s" % str(raw_missing))
		for raw_missing2 in _as_array_local(dev_summary.get("missing_ops", [])):
			missing.append("dev_op:%s" % str(raw_missing2))
		for raw_missing3 in _as_array_local(dev_summary.get("missing_keywords", [])):
			missing.append("dev_keyword:%s" % str(raw_missing3))
		if not bool(dev_summary.get("all_covered", false)) and missing.is_empty():
			missing.append("dev_content")
	var content_missing: Array = []
	for op_defined in _as_array_local(mechanics.get("ops_defined", [])):
		if not _as_array_local(mechanics.get("ops_exercised", [])).has(op_defined):
			content_missing.append("content_op:%s" % str(op_defined))
	for keyword_defined in _as_array_local(mechanics.get("keywords_defined", [])):
		if not _as_array_local(mechanics.get("keywords_exercised", [])).has(keyword_defined):
			content_missing.append("content_keyword:%s" % str(keyword_defined))
	for trigger_defined in _as_array_local(mechanics.get("triggers_defined", [])):
		if not _as_array_local(mechanics.get("triggers_exercised", [])).has(trigger_defined):
			content_missing.append("content_trigger:%s" % str(trigger_defined))
	for scope_defined in _as_array_local(mechanics.get("scopes_defined", [])):
		if not _as_array_local(mechanics.get("scopes_exercised", [])).has(scope_defined):
			content_missing.append("content_scope:%s" % str(scope_defined))
	for raw_cm in content_missing:
		missing.append(str(raw_cm))
	var all_covered := missing.is_empty() and bool(dev_summary.get("all_covered", false))
	return {
		"source": "scenario_probe",
		"launch_ops": launch_ops,
		"launch_events": launch_events,
		"launch_keywords": launch_keywords,
		"dev_content": dev_summary,
		"content_coverage":
		{
			"abilities_total": int(mechanics.get("abilities_total", 0)),
			"abilities_measured": int(mechanics.get("abilities_measured", 0)),
			"missing": content_missing,
		},
		"missing": missing,
		"all_covered": all_covered,
	}


static func _as_dict_local(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array_local(value: Variant) -> Array:
	return value if value is Array else []


static func _add_unique(arr: Array, value: String) -> void:
	if value != "" and not arr.has(value):
		arr.append(value)
