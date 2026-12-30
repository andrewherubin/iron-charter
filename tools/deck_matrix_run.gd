extends SceneTree
## Run a batch of deck-vs-deck matchup jobs. Headless, no visuals.
## Jobs JSON: [{"deck_a":"res://...","deck_b":"res://...","games":2,"seed":1,"id":"a_vs_b"}, ...]
## Usage: see header
const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")


func _initialize() -> void:
	var args := _parse_args()
	var jobs_path := str(args.get("jobs", ""))
	var out_path := str(args.get("out", ""))
	var max_actions := int(args.get("max-actions", "2000"))
	var bot := str(args.get("bot", "heuristic"))
	if jobs_path == "" or out_path == "":
		print("ERROR: --jobs and --out required")
		quit(2)
		return
	var jobs_raw = _load_json(jobs_path)
	if not (jobs_raw is Array):
		print("ERROR: jobs must be array")
		quit(2)
		return
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	if not content.get("ok", false):
		print("ERROR: content load failed")
		quit(2)
		return
	var results: Array = []
	for job in jobs_raw:
		if not (job is Dictionary):
			continue
		var da = _load_json(str(job.get("deck_a", "")))
		var db = _load_json(str(job.get("deck_b", "")))
		var games := int(job.get("games", 1))
		var seed := int(job.get("seed", 1))
		var jid := str(job.get("id", ""))
		var row := {
			"id": jid,
			"deck_a": str(job.get("deck_a", "")),
			"deck_b": str(job.get("deck_b", "")),
			"games": 0,
			"a_wins": 0,
			"b_wins": 0,
			"draws": 0,
			"unfinished": 0,
			"total_turns": 0,
			"deck_out_games": 0,
			"errors": []
		}
		if not (da is Dictionary) or not (db is Dictionary):
			row["errors"] = ["DECK_LOAD_FAILED"]
			results.append(row)
			continue
		for g in range(maxi(0, games)):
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
				seed + g, seats, {"max_actions": max_actions, "bot": bot, "first_player_seat": 0}, content
			)
			row["games"] = int(row["games"]) + 1
			row["total_turns"] = int(row["total_turns"]) + int(res.get("turn_number", 0))
			if not res.get("ok", false) or not bool(res.get("game_over", false)):
				row["unfinished"] = int(row["unfinished"]) + 1
				(row["errors"] as Array).append(str(res.get("error", "UNFINISHED")))
				continue
			if bool(res.get("is_draw", false)):
				row["draws"] = int(row["draws"]) + 1
			else:
				var winner = int(res.get("winner_seat", -1))
				var a_won = (a_first and winner == 0) or ((not a_first) and winner == 1)
				if a_won:
					row["a_wins"] = int(row["a_wins"]) + 1
				else:
					row["b_wins"] = int(row["b_wins"]) + 1
			if bool(res.get("deck_out", false)):
				row["deck_out_games"] = int(row["deck_out_games"]) + 1
		row["ok"] = (row["errors"] as Array).is_empty()
		results.append(row)
	var f = FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		print("ERROR: cannot write out")
		quit(1)
		return
	f.store_string(JSON.stringify({"ok": true, "results": results}))
	f.close()
	print("DECK_MATRIX_DONE jobs=%d" % results.size())
	quit(0)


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
