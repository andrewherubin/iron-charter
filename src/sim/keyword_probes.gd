class_name KeywordProbes
extends RefCounted
## Deterministic compile-time expansion probes for the 13 launch keyword
## templates (RESET-16). Loads the compiled dev keyword definitions, expands
## each template through ContentRuntime at boundary params, and verifies the
## canonical AbilitySpec shape (trigger, ops, optional/cost blocks).

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const KEYWORDS_PATH := "res://data/generations/gen-01/compiled/dev/keywords.json"

const EXPECTED_TRIGGERS := {
	"muster": "unit_deployed",
	"assess": "unit_attacks",
	"warrant": "unit_attacks",
	"command": "unit_deployed",
	"vigil": "unit_blocks",
	"breakthrough": "",
	"mobilize": "unit_processed",
	"assemble": "turn_started",
	"refit": "unit_deployed",
	"collect": "unit_attacks",
	"buyout": "unit_deployed",
	"extort": "unit_attacks",
	"fallback": "unit_destroyed",
}

const EXPECTED_OPS := {
	"muster": ["create_token"],
	"assess": ["add_counter"],
	"warrant": ["add_status"],
	"command": ["add_counter"],
	"vigil": ["modify_stats"],
	"breakthrough": ["breakthrough"],
	"mobilize": ["modify_stats"],
	"assemble": ["create_token"],
	"refit": ["move_counter"],
	"collect": ["modify_stats"],
	"buyout": ["add_counter"],
	"extort": ["add_counter"],
	"fallback": ["create_token"],
}

const EXPECTED_AST_NODES := {
	"warrant": ["may"],
	"assemble": ["may"],
	"refit": ["may", "choose"],
	"buyout": ["may"],
}

const EXPECTED_COSTS := {
	"assemble": ["commit"],
	"buyout": ["sacrifice"],
}

const EXPECTED_STATIC := ["breakthrough"]


static func run() -> Dictionary:
	var results: Dictionary = {}
	var errors: Array = []
	var exercised: Array = []
	var keywords: Array = []
	var file := FileAccess.open(KEYWORDS_PATH, FileAccess.READ)
	if file == null:
		var missing := {"ok": false, "error": "KEYWORDS_FILE_MISSING", "results": {}, "keywords_exercised": []}
		return missing
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Array):
		return {"ok": false, "error": "KEYWORDS_PARSE_FAILED", "results": {}, "keywords_exercised": []}
	keywords = parsed
	var by_id: Dictionary = {}
	for raw in keywords:
		if raw is Dictionary:
			by_id[str((raw as Dictionary).get("id", ""))] = raw
	for keyword_id in ScenarioProbeVocab.KEYWORD_PROBE_IDS:
		var keyword_def = by_id.get(keyword_id, null)
		if not (keyword_def is Dictionary):
			var missing_result := {"ok": false, "error": "KEYWORD_DEFINITION_MISSING"}
			results[keyword_id] = missing_result
			errors.append({"keyword": keyword_id, "error": "KEYWORD_DEFINITION_MISSING"})
			continue
		var probe := _probe_keyword(keyword_id, keyword_def)
		results[keyword_id] = probe
		if bool(probe.get("ok", false)):
			exercised.append(keyword_id)
		else:
			errors.append({"keyword": keyword_id, "error": str(probe.get("error", "KEYWORD_PROBE_FAILED"))})
	exercised.sort()
	return {
		"ok": errors.is_empty(),
		"results": results,
		"keywords_exercised": exercised,
		"errors": errors,
	}


static func _probe_keyword(keyword_id: String, keyword_def: Dictionary) -> Dictionary:
	var params = keyword_def.get("params", {})
	if not (params is Dictionary) or not (params as Dictionary).has("n"):
		return {"ok": false, "error": "MISSING_PARAM_N"}
	var n_spec: Dictionary = (params as Dictionary)["n"]
	var min_n := int(n_spec.get("min", 1))
	var max_n := int(n_spec.get("max", 1))
	var default_n := int(n_spec.get("default", min_n))
	if min_n < 1 or max_n < min_n or default_n < min_n or default_n > max_n:
		return {"ok": false, "error": "PARAM_BOUNDS_INVALID"}
	var values: Array = [default_n]
	for candidate in [min_n, max_n]:
		if not values.has(candidate):
			values.append(candidate)
	var expected_trigger := str(EXPECTED_TRIGGERS.get(keyword_id, ""))
	var error := ""
	for raw_n in values:
		error = _probe_boundary(keyword_id, keyword_def, int(raw_n), default_n, expected_trigger)
		if error != "":
			return {"ok": false, "error": error, "n": int(raw_n)}
	return {
		"ok": true,
		"error": "",
		"trigger": expected_trigger,
		"params_checked": values,
		"static": EXPECTED_STATIC.has(keyword_id),
	}


static func _probe_boundary(
	keyword_id: String, keyword_def: Dictionary, n_value: int, default_n: int, expected_trigger: String
) -> String:
	var expected_ops: Array = EXPECTED_OPS.get(keyword_id, [])
	var expected_nodes: Array = EXPECTED_AST_NODES.get(keyword_id, [])
	var expected_costs: Array = EXPECTED_COSTS.get(keyword_id, [])
	var is_static := EXPECTED_STATIC.has(keyword_id)
	var error := ""
	var expanded: Array = ContentRuntimeScript.expand_v2_keyword_template(keyword_def, {"n": n_value})
	if expanded.is_empty():
		error = "EMPTY_EXPANSION"
	else:
		var ability: Dictionary = expanded[0]
		if JSON.stringify(ability).find("{n}") >= 0:
			error = "UNSUBSTITUTED_PLACEHOLDER"
		elif str(ability.get("kind", "")) != ("static" if is_static else "triggered"):
			error = "KIND_MISMATCH"
		elif str(ability.get("trigger", "")) != expected_trigger:
			error = "TRIGGER_MISMATCH"
		else:
			var ops: Array = []
			var nodes: Array = []
			var costs: Array = []
			_collect_effect_shape(ability.get("effects", []), ops, nodes, costs)
			for op in expected_ops:
				if not ops.has(op):
					error = "OP_MISSING:%s" % str(op)
			for node in expected_nodes:
				if error == "" and not nodes.has(node):
					error = "AST_NODE_MISSING:%s" % str(node)
			for component in expected_costs:
				if error == "" and not costs.has(component):
					error = "COST_MISSING:%s" % str(component)
			if error == "" and n_value != default_n:
				var default_expanded: Array = ContentRuntimeScript.expand_v2_keyword_template(
					keyword_def, {"n": default_n}
				)
				if JSON.stringify(expanded) == JSON.stringify(default_expanded):
					error = "PARAM_NOT_SUBSTITUTED"
	return error


static func _collect_effect_shape(effects: Variant, ops: Array, nodes: Array, costs: Array) -> void:
	if not (effects is Array):
		return
	for raw in effects:
		if not (raw is Dictionary):
			continue
		var effect: Dictionary = raw
		var op := str(effect.get("op", ""))
		if op in ["if", "may", "choose_one", "for_each", "choose"]:
			if not nodes.has(op):
				nodes.append(op)
		elif op != "" and not ops.has(op):
			ops.append(op)
		var raw_cost = effect.get("cost", null)
		if raw_cost is Array:
			for raw_component in raw_cost:
				if raw_component is Dictionary:
					var ctype := str((raw_component as Dictionary).get("type", ""))
					if ctype != "" and not costs.has(ctype):
						costs.append(ctype)
		for key in ["then", "else", "body"]:
			_collect_effect_shape(effect.get(key, []), ops, nodes, costs)
		if effect.get("modes", null) is Array:
			for raw_mode in effect.get("modes", []):
				if raw_mode is Dictionary:
					_collect_effect_shape((raw_mode as Dictionary).get("effects", []), ops, nodes, costs)
				elif raw_mode is Array:
					_collect_effect_shape(raw_mode, ops, nodes, costs)
