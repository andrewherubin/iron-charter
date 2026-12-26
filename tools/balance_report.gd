extends SceneTree
## Runs the seeded balance simulation suite, scenario probes, and writes a JSON report.
## Usage: godot --headless --path . --script res://tools/balance_report.gd --
##   --out <file.json> [--seed 1] [--games-per-pairing 3] [--games-per-leader 1]
##   [--games-per-doctrine 1] [--max-actions 2000] [--bot heuristic] [--no-scenario]

const BalanceSuiteScript = preload("res://src/sim/balance_suite.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")


func _initialize() -> void:
	var args := _parse_args()
	var out_path := str(args.get("out", ""))
	if out_path == "":
		print("ERROR: --out <file.json> is required")
		quit(2)
		return
	var options := {
		"seed": int(args.get("seed", "1")),
		"games_per_pairing": int(args.get("games-per-pairing", "3")),
		"games_per_leader": int(args.get("games-per-leader", "1")),
		"games_per_doctrine": int(args.get("games-per-doctrine", "1")),
		"max_actions": int(args.get("max-actions", "2000")),
		"bot": str(args.get("bot", "heuristic")),
	}
	var result: Dictionary = BalanceSuiteScript.run_all(options)
	if not bool(args.get("skip-scenario", false)):
		var scenario: Dictionary = ScenarioProbeScript.run_all({})
		result["scenario_probe"] = scenario
		if not bool(scenario.get("ok", false)):
			result["ok"] = false
			var errs: Array = result.get("errors", [])
			for err in scenario.get("errors", []):
				errs.append({"scenario": err})
			result["errors"] = errs
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if file == null:
		print("ERROR: could not write %s" % out_path)
		quit(1)
		return
	file.store_string(JSON.stringify(result))
	file.close()
	var fm: Dictionary = result.get("faction_matrix", {})
	var lm: Dictionary = result.get("leader_matrix", {})
	var dm: Dictionary = result.get("doctrine_matrix", {})
	var scenario_data: Dictionary = result.get("scenario_probe", {})
	var scenario_mechanics: Dictionary = scenario_data.get("mechanics", {})
	print(
		(
			"BALANCE_SUITE ok=%s faction_games=%d leader_games=%d doctrine_games=%d scenario=%s errors=%d"
			% [
				str(result.get("ok", false)),
				int(fm.get("games_completed", 0)),
				int(lm.get("games_completed", 0)),
				int(dm.get("games_completed", 0)),
				"off" if scenario_data.is_empty() else str(scenario_data.get("ok", false)),
				(result.get("errors", []) as Array).size(),
			]
		)
	)
	if not scenario_data.is_empty():
		print(
			(
				"SCENARIO ok=%s abilities=%d/%d ops=%d/%d"
				% [
					str(scenario_data.get("ok", false)),
					int(scenario_mechanics.get("abilities_measured", 0)),
					int(scenario_mechanics.get("abilities_total", 0)),
					(scenario_mechanics.get("ops_exercised", []) as Array).size(),
					(scenario_mechanics.get("ops_defined", []) as Array).size(),
				]
			)
		)
	quit(0 if bool(result.get("ok", false)) else 1)


func _parse_args() -> Dictionary:
	var out := {}
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var a := str(args[i])
		if a == "--no-scenario":
			out["skip-scenario"] = true
			i += 1
		elif a.begins_with("--") and i + 1 < args.size():
			out[a.substr(2)] = str(args[i + 1])
			i += 2
		else:
			i += 1
	return out
