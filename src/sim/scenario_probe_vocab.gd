class_name ScenarioProbeVocab
extends RefCounted
## Vocabulary/coverage scanning helpers for ScenarioProbe.

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")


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
		_scan_effect_vocab(
			ContentRuntimeScript.definition_abilities(raw, content.get("keywords_by_id", {})),
			ops_defined,
			triggers_defined,
			scopes_defined,
			durations_defined,
			timings_defined
		)
	for raw2 in content.get("leaders", []):
		if raw2 is Dictionary:
			_scan_effect_vocab(
				ContentRuntimeScript.definition_abilities(raw2, content.get("keywords_by_id", {})),
				ops_defined,
				triggers_defined,
				scopes_defined,
				durations_defined,
				timings_defined
			)
	for raw3 in content.get("doctrines", []):
		if not (raw3 is Dictionary):
			continue
		var doctrine: Dictionary = raw3
		var activated = doctrine.get("activated_ability", {})
		if activated is Dictionary:
			_scan_ability(activated, ops_defined, triggers_defined, scopes_defined, durations_defined, timings_defined)
		var persistent = doctrine.get("persistent_effect", {})
		if persistent is Dictionary:
			_scan_effects(persistent.get("effects", []), scopes_defined, durations_defined)
	# Every successfully probed card/leader/doctrine contributes its ops to exercised coverage.
	var measured_abilities := 0
	for ability2 in abilities.values():
		if ability2 is Dictionary and bool((ability2 as Dictionary).get("measured", false)):
			measured_abilities += 1
	# Derive exercised ops/scopes/durations from measured abilities by mapping keys to source definitions.
	for source_key in content.get("cards_by_id", {}).keys():
		var source_def = content.get("cards_by_id", {})[source_key]
		if source_def is Dictionary and _source_measured(str(source_key), "card", abilities):
			_add_ability_list_vocab(
				ContentRuntimeScript.definition_abilities(source_def, content.get("keywords_by_id", {})),
				ops_exercised,
				scopes_exercised,
				durations_exercised
			)
	for source_key2 in content.get("leaders_by_id", {}).keys():
		var leader_def = content.get("leaders_by_id", {})[source_key2]
		if leader_def is Dictionary and _source_measured(str(source_key2), "leader", abilities):
			_add_ability_list_vocab(
				ContentRuntimeScript.definition_abilities(leader_def, content.get("keywords_by_id", {})),
				ops_exercised,
				scopes_exercised,
				durations_exercised
			)
	for source_key3 in content.get("doctrines_by_id", {}).keys():
		var doc_def = content.get("doctrines_by_id", {})[source_key3]
		if doc_def is Dictionary and _source_measured(str(source_key3), "doctrine", abilities):
			var act = doc_def.get("activated_ability", {})
			if act is Dictionary:
				_add_ability_list_vocab([act], ops_exercised, scopes_exercised, durations_exercised)
			var pers = doc_def.get("persistent_effect", {})
			if pers is Dictionary:
				_add_effects_vocab(pers.get("effects", []), ops_exercised, scopes_exercised, durations_exercised)
	ops_defined.sort()
	triggers_defined.sort()
	scopes_defined.sort()
	durations_defined.sort()
	timings_defined.sort()
	ops_exercised.sort()
	triggers_exercised.sort()
	scopes_exercised.sort()
	durations_exercised.sort()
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


static func _add_unique(arr: Array, value: String) -> void:
	if value != "" and not arr.has(value):
		arr.append(value)
