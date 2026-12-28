extends SceneTree
## RESET-45/47 reset alpha initial smoke/screen harness CLI (dev/test only).
## Usage:
##   godot --headless --path . --script res://tools/alpha_smoke.gd -- --out reports/alpha/initial_screen.json
## Options:
##   --suites starter,standard,ffa  --banks dev-bank-a,dev-bank-b
##   --starter-games 4 --standard-games 2 --ffa-games 2 --max-actions 2500
##   --verify-determinism  --no-games (omit per-game records from JSON)
##   --starting-life N --opening-hand N --initiative-turns N (dev-only format overrides for tuning screens)

const AlphaSmokeScript = preload("res://src/sim/alpha_smoke.gd")


func _initialize() -> void:
	var args := _parse_args()
	var options := {}
	if args.has("suites"):
		var suites: Array = []
		for part in str(args.get("suites", "")).split(",", false):
			var cleaned := part.strip_edges()
			if cleaned != "":
				suites.append(cleaned)
		options["suites"] = suites
	if args.has("banks"):
		var wanted: Array = []
		for part2 in str(args.get("banks", "")).split(",", false):
			var bank_id := part2.strip_edges()
			if bank_id != "":
				wanted.append(bank_id)
		var banks: Array = []
		for raw_bank in AlphaSmokeScript.DEFAULT_SEED_BANKS:
			var bank: Dictionary = raw_bank
			if wanted.has(str(bank.get("id", ""))):
				banks.append(bank)
		if not banks.is_empty():
			options["seed_banks"] = banks
	if args.has("starter-games"):
		options["starter_games_per_pairing"] = int(str(args.get("starter-games", "4")))
	if args.has("standard-games"):
		options["standard_games_per_pairing"] = int(str(args.get("standard-games", "2")))
	if args.has("ffa-games"):
		options["ffa_games_per_pod"] = int(str(args.get("ffa-games", "2")))
	if args.has("max-actions"):
		options["max_actions"] = int(str(args.get("max-actions", "2500")))
	if args.has("max-pairings"):
		options["max_pairings"] = int(str(args.get("max-pairings", "0")))
	if args.has("max-pods"):
		options["max_pods"] = int(str(args.get("max-pods", "0")))
	if args.has("verify-determinism"):
		options["verify_determinism"] = true
	var format_overrides := {}
	if args.has("starting-life"):
		format_overrides["starting_life"] = int(str(args.get("starting-life", "24")))
	if args.has("opening-hand"):
		format_overrides["opening_hand"] = int(str(args.get("opening-hand", "6")))
	if args.has("initiative-turns"):
		format_overrides["second_player_bonus_capacity_turns"] = int(str(args.get("initiative-turns", "2")))
	if not format_overrides.is_empty():
		options["format_overrides"] = format_overrides
	var result: Dictionary = AlphaSmokeScript.run(options)
	if args.has("no-games"):
		result.erase("games")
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
	var sample: Dictionary = result.get("sample", {})
	var determinism: Dictionary = result.get("determinism", {})
	print(
		(
			(
				"ALPHA_SMOKE ok=%s games=%d errors=%d setup_errors=%d unfinished=%d max_actions=%d "
				+ "draws=%d deck_out=%d verified=%d mismatches=%d"
			)
			% [
				str(result.get("ok", false)),
				int(sample.get("games", 0)),
				(result.get("errors", []) as Array).size(),
				int(outcomes.get("engine_setup_errors", 0)),
				int(outcomes.get("unfinished_games", 0)),
				int(outcomes.get("max_action_games", 0)),
				int(outcomes.get("draws", 0)),
				int(outcomes.get("deck_out_games", 0)),
				int(determinism.get("games_verified", 0)),
				(determinism.get("mismatches", []) as Array).size(),
			]
		)
	)
	var suites: Dictionary = result.get("suites", {})
	for suite_id in suites.keys():
		var suite: Dictionary = suites[suite_id]
		var turns: Dictionary = suite.get("turns", {})
		var fp: Dictionary = suite.get("first_player", {})
		var first_seat_rate := float(fp.get("first_player_win_rate", 0.0))
		if int(fp.get("decided", 0)) == 0 and int(fp.get("ffa_decided_games", 0)) > 0:
			first_seat_rate = float(fp.get("ffa_first_seat_win_rate", 0.0))
		var tel: Dictionary = suite.get("telemetry", {})
		print(
			(
				(
					"  suite=%s games=%d turns(mean=%.2f median=%.1f p90=%.1f max=%.0f) "
					+ "first_seat_win_rate=%.3f actions/turn=%.2f processed/turn=%.2f units/player-game=%.2f "
					+ "stalled=%.3f"
				)
				% [
					str(suite_id),
					int(suite.get("games", 0)),
					float(turns.get("mean", 0.0)),
					float(turns.get("median", 0.0)),
					float(turns.get("p90", 0.0)),
					float(turns.get("max", 0.0)),
					first_seat_rate,
					float(tel.get("actions_per_player_turn", 0.0)),
					float(tel.get("processing_rate_per_own_turn", 0.0)),
					float(tel.get("units_deployed_per_player_game", 0.0)),
					float(tel.get("stalled_turn_share", 0.0)),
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
		if a in ["--verify-determinism", "--no-games"]:
			out[a.substr(2)] = "true"
			i += 1
		elif a.begins_with("--") and i + 1 < args.size():
			out[a.substr(2)] = str(args[i + 1])
			i += 2
		else:
			i += 1
	return out
