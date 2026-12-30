extends SceneTree
## Run N games between two deck JSON files. Fast, headless, no visuals.
## Usage: see header
const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const ContentDBScript = preload("res://src/data/content_db.gd")


func _initialize() -> void:
	var args := _parse_args()
	var deck_a_path := str(args.get("deck-a", ""))
	var deck_b_path := str(args.get("deck-b", ""))
	var games := int(args.get("games", "10"))
	var start_seed := int(args.get("seed", "1"))
	var max_actions := int(args.get("max-actions", "2000"))
	var bot := str(args.get("bot", "heuristic"))
	if deck_a_path == "" or deck_b_path == "":
		print("ERROR: --deck-a and --deck-b required")
		quit(2)
		return
	var da = _load_json(deck_a_path)
	var db = _load_json(deck_b_path)
	if not (da is Dictionary) or not (db is Dictionary):
		print("ERROR: deck load failed")
		quit(2)
		return
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	if not content.get("ok", false):
		print("ERROR: content load failed")
		quit(2)
		return
	var out := {
		"ok": true,
		"games": 0,
		"a_wins": 0,
		"b_wins": 0,
		"draws": 0,
		"unfinished": 0,
		"total_turns": 0,
		"deck_out_games": 0,
		"errors": []
	}
	for g in range(maxi(0, games)):
		# alternate sides
		var a_first = (g % 2) == 0
		var seats = []
		if a_first:
			seats = [
				{"name": "A", "faction": str(da.get("primary_faction", "industry")), "deck_def": da},
				{"name": "B", "faction": str(db.get("primary_faction", "industry")), "deck_def": db}
			]
		else:
			seats = [
				{"name": "B", "faction": str(db.get("primary_faction", "industry")), "deck_def": db},
				{"name": "A", "faction": str(da.get("primary_faction", "industry")), "deck_def": da}
			]
		var res: Dictionary = BatchRunnerScript.run_match(
			start_seed + g, seats, {"max_actions": max_actions, "bot": bot, "first_player_seat": 0}, content
		)
		out["games"] = int(out["games"]) + 1
		out["total_turns"] = int(out["total_turns"]) + int(res.get("turn_number", 0))
		if not res.get("ok", false) or not bool(res.get("game_over", false)):
			out["unfinished"] = int(out["unfinished"]) + 1
			(out["errors"] as Array).append(str(res.get("error", "UNFINISHED")))
			continue
		if bool(res.get("is_draw", false)):
			out["draws"] = int(out["draws"]) + 1
		else:
			var winner = int(res.get("winner_seat", -1))
			var a_won = (a_first and winner == 0) or ((not a_first) and winner == 1)
			if a_won:
				out["a_wins"] = int(out["a_wins"]) + 1
			else:
				out["b_wins"] = int(out["b_wins"]) + 1
		if bool(res.get("deck_out", false)):
			out["deck_out_games"] = int(out["deck_out_games"]) + 1
	out["ok"] = (out["errors"] as Array).is_empty()
	print(JSON.stringify(out))
	quit(0 if bool(out["ok"]) else 1)


func _load_json(path: String):
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt = f.get_as_text()
	f.close()
	return JSON.parse_string(txt)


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
