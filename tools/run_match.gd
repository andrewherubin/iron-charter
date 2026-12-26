extends SceneTree
## Headless seeded match runner entrypoint.

const MatchRunnerScript = preload("res://src/sim/match_runner.gd")


func _initialize() -> void:
	var args := _parse_args()
	var result := MatchRunnerScript.run_match(
		int(args.get("seed", "1")),
		str(args.get("p1", "industry")),
		str(args.get("p2", "military")),
		int(args.get("max_actions", "5000")),
		str(args.get("bot", "random"))
	)
	print(JSON.stringify(result))
	quit(0 if bool(result.get("ok", false)) else 1)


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
