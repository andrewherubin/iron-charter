extends SceneTree
## Headless batch simulation CLI: tools/sim.py invokes this script.
## Usage: godot --headless --path . --script res://tools/run_sim.gd --
##   --games 20 --seed 1 --p1 industry --p2 military --bot random

const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")


func _initialize() -> void:
	var args := _parse_args()
	var games := int(args.get("games", "10"))
	var seed_value := int(args.get("seed", "1"))
	var p1 := str(args.get("p1", "industry"))
	var p2 := str(args.get("p2", "military"))
	var bot := str(args.get("bot", "random"))
	var max_actions := int(args.get("max_actions", "800"))
	var seat_entries := [{"faction": p1, "name": "P1"}, {"faction": p2, "name": "P2"}]
	var options := {
		"bot": bot, "max_actions": max_actions, "include_records": bool(args.get("records", "false") == "true")
	}
	var summary: Dictionary = BatchRunnerScript.run_batch(seed_value, games, seat_entries, options)
	print(JSON.stringify(summary))
	quit(0 if bool(summary.get("ok", false)) else 1)


func _parse_args() -> Dictionary:
	var out := {}
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var a := str(args[i])
		if a.begins_with("--") and i + 1 < args.size():
			out[a.substr(2)] = str(args[i + 1])
			i += 2
		else:
			i += 1
	return out
