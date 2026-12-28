extends SceneTree
## Mechanic lab Godot entrypoint (dev/test only).
## Usage (invoked by tools/mechanic_lab.py):
##   godot --headless --path . --script res://tools/mechanic_lab.gd -- --command probe --out <json>
##   godot --headless --path . --script res://tools/mechanic_lab.gd -- --command sim --games 12 --seed 7 --out <json>

const MechanicLabScript = preload("res://src/sim/mechanic_lab.gd")


func _initialize() -> void:
	var args := _parse_args()
	var command := str(args.get("command", "probe"))
	var out_path := str(args.get("out", ""))
	var result: Dictionary
	if command == "probe":
		result = MechanicLabScript.run_probe({})
	elif command == "sim":
		var options := {
			"games": int(str(args.get("games", "12"))),
			"seed": int(str(args.get("seed", "20261228"))),
			"bot": str(args.get("bot", "heuristic")),
			"max_actions": int(str(args.get("max-actions", "2500"))),
			"decks": str(args.get("decks", "")),
			"verify_determinism": args.has("verify-determinism"),
			"bot_options": _parse_bot_options(str(args.get("bot-options", ""))),
		}
		result = MechanicLabScript.run_sim(options)
	else:
		print("ERROR: unknown mechanic lab command '%s'" % command)
		quit(2)
		return
	if out_path != "":
		var file := FileAccess.open(out_path, FileAccess.WRITE)
		if file == null:
			print("ERROR: could not write %s" % out_path)
			quit(1)
			return
		file.store_string(JSON.stringify(result))
		file.close()
	else:
		print(JSON.stringify(result))
	if command == "probe":
		var coverage: Dictionary = result.get("coverage", {}) if result.get("coverage", {}) is Dictionary else {}
		print(
			(
				"MECHANIC_LAB_PROBE ok=%s cards=%d/%d leaders=%d/%d doctrines=%d/%d abilities=%d/%d errors=%d"
				% [
					str(result.get("ok", false)),
					int(coverage.get("cards_probed", 0)),
					int(coverage.get("cards_total", 0)),
					int(coverage.get("leaders_probed", 0)),
					int(coverage.get("leaders_total", 0)),
					int(coverage.get("doctrines_probed", 0)),
					int(coverage.get("doctrines_total", 0)),
					int(coverage.get("abilities_measured", 0)),
					int(coverage.get("abilities_total", 0)),
					(result.get("errors", []) as Array).size(),
				]
			)
		)
	else:
		var scorecard: Dictionary = result.get("scorecard", {}) if result.get("scorecard", {}) is Dictionary else {}
		var advisory: Dictionary = scorecard.get("advisory", {}) if scorecard.get("advisory", {}) is Dictionary else {}
		print(
			(
				"MECHANIC_LAB_SIM ok=%s games=%d advisory=%s content_hash=%s"
				% [
					str(result.get("ok", false)),
					(result.get("games", []) as Array).size(),
					str(advisory.get("status", "")),
					str(result.get("content_hash", "")),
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
		if a in ["--verify-determinism"]:
			out[a.substr(2)] = "true"
			i += 1
		elif a.begins_with("--") and i + 1 < args.size():
			out[a.substr(2)] = str(args[i + 1])
			i += 2
		else:
			i += 1
	return out


func _parse_bot_options(raw: String) -> Dictionary:
	var out := {}
	for part in raw.split(",", false):
		var text := part.strip_edges()
		if text == "":
			continue
		var split_at := text.find("=")
		if split_at <= 0:
			continue
		var key := text.substr(0, split_at).strip_edges()
		var value := text.substr(split_at + 1).strip_edges()
		if key != "" and value != "":
			out[key] = value
	return out
