class_name LaunchMechanicProbes
extends RefCounted
## RESET-18 deterministic scenario probes for the launch vocabulary: runtime
## execution of all 13 keyword templates + edge cases, launch op coverage, and
## token/Exert/Debt/Ward/Pin mechanics edges.

const S := preload("res://src/sim/launch_probe_support.gd")
const LaunchKeywordProbesAScript = preload("res://src/sim/launch_keyword_probes_a.gd")
const LaunchKeywordProbesBScript = preload("res://src/sim/launch_keyword_probes_b.gd")
const LaunchOpProbesScript = preload("res://src/sim/launch_op_probes.gd")

const LAUNCH_OP_IDS: Array[String] = LaunchOpProbesScript.LAUNCH_OP_IDS


static func run() -> Dictionary:
	var results: Dictionary = {}
	var errors: Array = []
	var keywords: Dictionary = S._load_keywords()
	var token_defs: Dictionary = S._load_token_defs()
	var exercised_ops: Array = []
	var exercised_keywords: Array = []
	for keyword_id in ScenarioProbeVocab.KEYWORD_PROBE_IDS:
		var probe_result: Dictionary = {}
		if LaunchKeywordProbesAScript.has_keyword(keyword_id):
			probe_result = LaunchKeywordProbesAScript.probe(keyword_id, keywords, token_defs)
		elif LaunchKeywordProbesBScript.has_keyword(keyword_id):
			probe_result = LaunchKeywordProbesBScript.probe(keyword_id, keywords, token_defs)
		else:
			probe_result = S._result(false, {"error": "MISSING_PROBE"})
		results["keyword_%s" % keyword_id] = probe_result
		if bool(probe_result.get("ok", false)):
			exercised_keywords.append(keyword_id)
			for raw_op in probe_result.get("ops", []):
				if not exercised_ops.has(str(raw_op)):
					exercised_ops.append(str(raw_op))
		else:
			S._fail(errors, "keyword_%s" % keyword_id, str(probe_result.get("error", "MISMATCH")))
	var ops_probe: Dictionary = LaunchOpProbesScript._probe_launch_ops(token_defs)
	results["launch_ops"] = ops_probe
	if bool(ops_probe.get("ok", false)):
		for raw_op2 in ops_probe.get("ops", []):
			if not exercised_ops.has(str(raw_op2)):
				exercised_ops.append(str(raw_op2))
	else:
		S._fail(errors, "launch_ops", str(ops_probe.get("error", "MISMATCH")))
	var edges_probe: Dictionary = LaunchOpProbesScript._probe_mechanics_edges(keywords, token_defs)
	results["mechanics_edges"] = edges_probe
	if not bool(edges_probe.get("ok", false)):
		S._fail(errors, "mechanics_edges", str(edges_probe.get("error", "MISMATCH")))
	exercised_keywords.sort()
	exercised_ops.sort()
	return {
		"ok": errors.is_empty(),
		"results": results,
		"keywords_exercised": exercised_keywords,
		"ops_exercised": exercised_ops,
		"errors": errors,
	}
