extends RefCounted
## Deck-file matrix simulation (all decks in data/decks, including sampled combos).

const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")


static func _merge_options(base: Dictionary, extra: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	for key in extra.keys():
		out[key] = extra[key]
	return out


static func _load_all_decks() -> Array:
	var dir := DirAccess.open("res://data/decks")
	var decks: Array = []
	if dir == null:
		return decks
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.ends_with(".json"):
			var path := "res://data/decks/%s" % name
			var file := FileAccess.open(path, FileAccess.READ)
			if file != null:
				var parsed = JSON.parse_string(file.get_as_text())
				file.close()
				if parsed is Dictionary:
					var d: Dictionary = parsed
					d["__id"] = name.replace(".json", "")
					decks.append(d)
		name = dir.get_next()
	dir.list_dir_end()
	decks.sort_custom(func(a, b): return str(a.get("__id", "")) < str(b.get("__id", "")))
	return decks


static func run_deck_matrix(
	start_seed: int, games_per_pairing: int, options: Dictionary = {}, loaded_content: Dictionary = {}
) -> Dictionary:
	var content: Dictionary = (
		loaded_content if not loaded_content.is_empty() else ContentDBScript.load_content("gen-01")
	)
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "errors": [{"error": "CONTENT_LOAD_FAILED"}]}
	var decks := _load_all_decks()
	var out := {
		"ok": true,
		"error": "",
		"start_seed": start_seed,
		"games_per_pairing": games_per_pairing,
		"decks": [],
		"entries": {},
		"matchups": {},
		"games_completed": 0,
		"games_finished": 0,
		"draws": 0,
		"unfinished": 0,
		"total_turns": 0,
		"total_actions": 0,
		"errors": [],
	}
	for d in decks:
		var did := str((d as Dictionary).get("__id", ""))
		(out["decks"] as Array).append(did)
		out["entries"][did] = {
			"id": did,
			"name": str((d as Dictionary).get("name", did)),
			"primary_faction": str((d as Dictionary).get("primary_faction", "")),
			"secondary_faction": str((d as Dictionary).get("secondary_faction", "")),
			"format": str((d as Dictionary).get("format", "")),
			"games": 0,
			"wins": 0,
			"losses": 0,
			"draws": 0,
		}
	var pair_index := 0
	for i in range(decks.size()):
		for j in range(i, decks.size()):
			var da: Dictionary = decks[i]
			var db: Dictionary = decks[j]
			var id_a := str(da.get("__id", ""))
			var id_b := str(db.get("__id", ""))
			var matchup_key := "%s_vs_%s" % [id_a, id_b]
			out["matchups"][matchup_key] = {"a": id_a, "b": id_b, "games": 0, "a_wins": 0, "b_wins": 0, "draws": 0}
			for g in range(maxi(0, games_per_pairing)):
				# play both sides when different decks to reduce first-player bias
				var configs := [[da, db, id_a, id_b, 0], [db, da, id_b, id_a, 1]]
				if id_a == id_b:
					configs = [[da, db, id_a, id_b, 0]]
				for cfg in configs:
					var seed_value := start_seed + pair_index * games_per_pairing * 2 + g * 2 + int(cfg[4])
					var seats := [
						{
							"name": "A",
							"faction": str((cfg[0] as Dictionary).get("primary_faction", "industry")),
							"deck_def": cfg[0]
						},
						{
							"name": "B",
							"faction": str((cfg[1] as Dictionary).get("primary_faction", "industry")),
							"deck_def": cfg[1]
						},
					]
					var opts := _merge_options(options, {"first_player_seat": 0})
					var res: Dictionary = BatchRunnerScript.run_match(seed_value, seats, opts, content)
					var m: Dictionary = out["matchups"][matchup_key]
					m["games"] = int(m.get("games", 0)) + 1
					out["games_completed"] = int(out["games_completed"]) + 1
					out["total_turns"] = int(out["total_turns"]) + int(res.get("turn_number", 0))
					out["total_actions"] = int(out["total_actions"]) + int(res.get("actions", 0))
					if not res.get("ok", false) or not bool(res.get("game_over", false)):
						out["unfinished"] = int(out["unfinished"]) + 1
						var err_entry := {
							"matchup": matchup_key, "seed": seed_value, "error": str(res.get("error", "UNFINISHED"))
						}
						(out["errors"] as Array).append(err_entry)
						continue
					var ea: Dictionary = out["entries"][str(cfg[2])]
					var eb: Dictionary = out["entries"][str(cfg[3])]
					ea["games"] = int(ea.get("games", 0)) + 1
					eb["games"] = int(eb.get("games", 0)) + 1
					if bool(res.get("is_draw", false)):
						out["draws"] = int(out["draws"]) + 1
						m["draws"] = int(m.get("draws", 0)) + 1
						ea["draws"] = int(ea.get("draws", 0)) + 1
						eb["draws"] = int(eb.get("draws", 0)) + 1
					else:
						out["games_finished"] = int(out["games_finished"]) + 1
						var winner := int(res.get("winner_seat", -1))
						var win_id := str(cfg[2]) if winner == 0 else str(cfg[3])
						var lose_id := str(cfg[3]) if winner == 0 else str(cfg[2])
						(out["entries"][win_id])["wins"] = int((out["entries"][win_id]).get("wins", 0)) + 1
						(out["entries"][lose_id])["losses"] = int((out["entries"][lose_id]).get("losses", 0)) + 1
						if win_id == id_a:
							m["a_wins"] = int(m.get("a_wins", 0)) + 1
						else:
							m["b_wins"] = int(m.get("b_wins", 0)) + 1
			pair_index += 1
	out["ok"] = (out["errors"] as Array).is_empty()
	out["error"] = "" if out["ok"] else "SIMULATION_ERRORS"
	return out
