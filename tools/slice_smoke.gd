extends SceneTree
## RESET-31 vertical-slice deterministic smoke harness CLI (dev/test only).
## Usage:
##   godot --headless --path . --script res://tools/slice_smoke.gd -- --out reports/slice/smoke.json
## Optional: --formats 1v1,ffa3,ffa4,ffa5,ffa6 --games-per-pod 1 --max-actions 2500 --no-replay

const SliceSmokeScript = preload("res://src/sim/slice_smoke.gd")


func _initialize() -> void:
	var args := _parse_args()
	var options := {}
	if args.has("formats"):
		var formats: Array = []
		for part in str(args.get("formats", "")).split(",", false):
			var cleaned := part.strip_edges()
			if cleaned != "":
				formats.append(cleaned)
		options["formats"] = formats
	if args.has("games-per-pod"):
		options["games_per_pod"] = int(str(args.get("games-per-pod", "1")))
	if args.has("max-actions"):
		options["max_actions"] = int(str(args.get("max-actions", "2500")))
	if args.has("max-pods-per-format"):
		options["max_pods_per_format"] = int(str(args.get("max-pods-per-format", "0")))
	if args.has("hidden-stride"):
		options["hidden_info_stride"] = int(str(args.get("hidden-stride", "1")))
	if args.has("serialize-stride"):
		options["serialize_stride"] = int(str(args.get("serialize-stride", "20")))
	if args.has("no-replay"):
		options["replay"] = false
	if args.has("no-drills"):
		options["drills"] = false
	var result: Dictionary = SliceSmokeScript.run(options)
	var out_path := str(args.get("out", ""))
	if out_path != "":
		var file := FileAccess.open(out_path, FileAccess.WRITE)
		if file == null:
			print("ERROR: could not write %s" % out_path)
			quit(1)
			return
		file.store_string(JSON.stringify(result))
		file.close()
	var outcomes: Dictionary = result.get("outcomes", {})
	var coverage: Dictionary = result.get("coverage", {})
	var hidden: Dictionary = result.get("hidden_info", {})
	var determinism: Dictionary = result.get("determinism", {})
	print(
		(
			(
				"SLICE_SMOKE ok=%s games=%d errors=%d unfinished=%d max_actions=%d draws=%d "
				+ "deck_out=%d entries=%d/%d mechanics=%d/%d replay_games=%d serialization=%d "
				+ "replay_mismatches=%d serialization_mismatches=%d hidden_leaks=%d"
			)
			% [
				str(result.get("ok", false)),
				int(result.get("games_completed", 0)),
				(result.get("errors", []) as Array).size(),
				int(outcomes.get("unfinished_games", 0)),
				int(outcomes.get("max_action_games", 0)),
				int(outcomes.get("draws", 0)),
				int(outcomes.get("deck_out_games", 0)),
				int(coverage.get("entries_observed", 0)),
				int(coverage.get("entries_total", 0)),
				int(coverage.get("mechanics_observed", 0)),
				int(coverage.get("mechanics_total", 0)),
				int(determinism.get("games_replayed", 0)),
				int(determinism.get("serialization_round_trips", 0)),
				(determinism.get("replay_mismatches", []) as Array).size(),
				(determinism.get("serialization_mismatches", []) as Array).size(),
				(hidden.get("leaks", []) as Array).size(),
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
		if a == "--no-replay":
			out["no-replay"] = "true"
			i += 1
		elif a == "--no-drills":
			out["no-drills"] = "true"
			i += 1
		elif a.begins_with("--") and i + 1 < args.size():
			out[a.substr(2)] = str(args[i + 1])
			i += 2
		else:
			i += 1
	return out
