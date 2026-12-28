extends SceneTree
## Runs the scenario-driven coverage/balance probe and writes JSON results.
## Usage: godot --headless --path . --script res://tools/scenario_probe.gd -- --out <file.json>

const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")


func _initialize() -> void:
	var out_path := ""
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if str(args[i]) == "--out" and i + 1 < args.size():
			out_path = str(args[i + 1])
			i += 2
		else:
			i += 1
	if out_path == "":
		print("ERROR: --out <file.json> is required")
		quit(2)
		return
	var result: Dictionary = ScenarioProbeScript.run_all({})
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if file == null:
		print("ERROR: could not write %s" % out_path)
		quit(1)
		return
	file.store_string(JSON.stringify(result))
	file.close()
	var mechanics: Dictionary = result.get("mechanics", {})
	var coverage: Dictionary = mechanics.get("launch_coverage", {})
	print(
		(
			(
				"SCENARIO_PROBE ok=%s cards=%d leaders=%d doctrines=%d abilities=%d/%d ops=%d/%d "
				+ "dev_cards=%d dev_leaders=%d dev_doctrines=%d dev_abilities=%d/%d launch_covered=%s errors=%d"
			)
			% [
				str(result.get("ok", false)),
				(result.get("cards", {}) as Dictionary).size(),
				(result.get("leaders", {}) as Dictionary).size(),
				(result.get("doctrines", {}) as Dictionary).size(),
				int(mechanics.get("abilities_measured", 0)),
				int(mechanics.get("abilities_total", 0)),
				(mechanics.get("ops_exercised", []) as Array).size(),
				(mechanics.get("ops_defined", []) as Array).size(),
				(result.get("dev_cards", {}) as Dictionary).size(),
				(result.get("dev_leaders", {}) as Dictionary).size(),
				(result.get("dev_doctrines", {}) as Dictionary).size(),
				int((mechanics.get("dev_content", {}) as Dictionary).get("abilities_measured", 0)),
				int((mechanics.get("dev_content", {}) as Dictionary).get("abilities_total", 0)),
				str(coverage.get("all_covered", false)),
				(result.get("errors", []) as Array).size(),
			]
		)
	)
	quit(0 if bool(result.get("ok", false)) else 1)
