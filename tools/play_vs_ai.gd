extends SceneTree
## Interactive play-vs-AI CLI (headless). Uses ContentDB/MatchSetup and the
## heuristic bot (when available) over the same validated action protocol.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const RngScript = preload("res://src/core/rng.gd")
const HEURISTIC_PATH := "res://src/ai/heuristic_bot.gd"


func _initialize() -> void:
	var args := _parse_args()
	var seed_value := int(args.get("seed", "1"))
	var human_seat := int(args.get("human_seat", "0"))
	var p1 := str(args.get("p1", "industry"))
	var p2 := str(args.get("p2", "military"))
	var max_actions := int(args.get("max_actions", "10000"))
	var bot_name := str(args.get("bot", "heuristic"))
	var p1_entry := {"name": "P1", "faction": p1, "deck_def": null}
	var p2_entry := {"name": "P2", "faction": p2, "deck_def": null}
	for prefix in ["p1", "p2"]:
		var leader := str(args.get(prefix + "_leader", ""))
		var doctrine := str(args.get(prefix + "_doctrine", ""))
		if leader != "":
			if prefix == "p1":
				p1_entry["leader"] = leader
			else:
				p2_entry["leader"] = leader
		if doctrine != "":
			if prefix == "p1":
				p1_entry["doctrine"] = doctrine
			else:
				p2_entry["doctrine"] = doctrine
	_run(seed_value, p1_entry, p2_entry, human_seat, max_actions, bot_name)
	quit(0)


func _run(
	seed: int, p1_entry: Dictionary, p2_entry: Dictionary, human_seat: int, max_actions: int, bot_name: String
) -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	if not content.get("ok", false):
		print("Failed to load content: %s" % str(content.get("error", "")))
		return
	var entries: Array = []
	for pair in [[p1_entry, "industry"], [p2_entry, "military"]]:
		var entry: Dictionary = (pair[0] as Dictionary).duplicate(true)
		var faction := str(entry.get("faction", pair[1]))
		if entry.get("deck_def", null) == null:
			entry["deck_def"] = ContentDBScript.load_starter_deck(faction)
		entry.erase("faction")
		entries.append(entry)
	var built: Dictionary = MatchSetupScript.build_match_config(
		entries, content, {"match_id": "cli_%d" % seed, "seed": seed}
	)
	if not built.get("ok", false):
		print("Match setup rejected: %s" % str(built.get("error", "")))
		return
	var engine = GameEngineScript.create_match(built["config"])
	var start := engine.submit_action(
		{"action_id": 1, "actor": engine.state.active_seat, "type": "start_match", "payload": {}}
	)
	if not start.get("ok", false):
		print("Failed to start match: %s" % str(start))
		return
	var picker = RngScript.new(seed ^ 0xA5A5A5A5)
	var actions_taken := 1
	while not engine.state.game_over and actions_taken < max_actions:
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		if legal.is_empty():
			print("No legal actions. Stopping.")
			break
		var actor := _deciding_seat(engine)
		var candidates: Array = _actions_for_seat(legal, actor)
		if candidates.is_empty():
			print("No actions for deciding seat %d. Stopping." % actor)
			break
		if actor == human_seat:
			_print_state(engine)
			_print_actions(engine, candidates)
			print("Choose action index (or 'q'):")
			var line := OS.read_string_from_stdin().strip_edges()
			if line == "q":
				print("Quit.")
				return
			if not line.is_valid_int():
				print("Invalid input.")
				continue
			var idx := int(line)
			if idx < 0 or idx >= candidates.size():
				print("Out of range.")
				continue
			var action = (candidates[idx] as Dictionary).duplicate(true)
			action["action_id"] = engine.state.next_action_id
			var res = engine.submit_action(action)
			if not res.get("ok", false):
				print("Rejected: %s" % str(res.get("error", "")))
				continue
			actions_taken += 1
		else:
			var pick := _choose_bot_action(engine, actor, candidates, picker, bot_name)
			if pick.is_empty():
				print("AI has no action. Stopping.")
				break
			var action2: Dictionary = pick.duplicate(true)
			action2["action_id"] = engine.state.next_action_id
			var res2 = engine.submit_action(action2)
			if not res2.get("ok", false):
				print("AI action rejected: %s" % str(res2.get("error", "")))
				break
			actions_taken += 1
			print("AI played: %s" % _action_summary(engine, action2))
	_print_result(engine, actions_taken)


func _deciding_seat(engine) -> int:
	var pending: Dictionary = engine.state.pending_decision
	if pending.is_empty():
		return int(engine.state.active_seat)
	var ptype := str(pending.get("type", ""))
	if ptype == "operation_trigger" or ptype == "ability_trigger":
		return int(pending.get("seat", engine.state.active_seat))
	if ptype == "combat":
		if str(pending.get("step", "")) == "blocks":
			var defenders: Array = pending.get("pending_defenders", [])
			if not defenders.is_empty():
				return int(defenders[0])
		return int(pending.get("attacker_seat", engine.state.active_seat))
	return int(engine.state.active_seat)


func _actions_for_seat(legal: Array, seat: int) -> Array:
	var non_concede: Array = []
	var all: Array = []
	for action in legal:
		if not (action is Dictionary) or int(action.get("actor", -1)) != seat:
			continue
		all.append(action)
		if str(action.get("type", "")) != "concede":
			non_concede.append(action)
	return non_concede if not non_concede.is_empty() else all


func _choose_bot_action(engine, seat: int, candidates: Array, picker, bot_name: String) -> Dictionary:
	if bot_name == "heuristic" and ResourceLoader.exists(HEURISTIC_PATH):
		var bot = load(HEURISTIC_PATH)
		if bot != null:
			var picked = bot.choose_action(engine.get_player_view(seat), candidates, seat)
			if picked is Dictionary and not (picked as Dictionary).is_empty():
				return picked
	var idx := 0
	if candidates.size() > 1:
		idx = picker.next_int(0, candidates.size() - 1)
	return candidates[idx]


func _print_state(engine) -> void:
	print("")
	print(
		(
			"=== Turn %d | Phase %s | Active P%d ==="
			% [engine.state.turn_number, str(engine.state.phase), int(engine.state.active_seat)]
		)
	)
	for p in engine.state.players:
		var seat := int(p.get("seat", -1))
		var zones: Dictionary = p.get("zones", {})
		print(
			(
				"P%d %s life=%d res=%s hand=%d bf=%d deck=%d discard=%d ops=%d proc=%d"
				% [
					seat,
					str(p.get("name", "")),
					int(p.get("life", 0)),
					_res_summary(p),
					(zones.get("hand", []) as Array).size(),
					(zones.get("battlefield", []) as Array).size(),
					(zones.get("deck", []) as Array).size(),
					(zones.get("discard_pile", []) as Array).size(),
					(zones.get("operation_zone", []) as Array).size(),
					(zones.get("processing_zone", []) as Array).size(),
				]
			)
		)


func _res_summary(player: Dictionary) -> String:
	var parts: Array[String] = []
	var res: Dictionary = player.get("resources", {})
	for fid in ["industry", "military", "commerce", "government", "underworld"]:
		var r: Dictionary = res.get(fid, {})
		if int(r.get("capacity", 0)) > 0:
			parts.append(
				"%s %d/%d" % [fid.substr(0, 3).to_upper(), int(r.get("available", 0)), int(r.get("capacity", 0))]
			)
	return ",".join(parts)


func _print_actions(engine, legal: Array) -> void:
	for i in range(legal.size()):
		var a: Dictionary = legal[i]
		print("[%d] %s" % [i, _action_summary(engine, a)])


func _action_summary(engine, action: Dictionary) -> String:
	var t := str(action.get("type", ""))
	var payload: Dictionary = action.get("payload", {})
	if payload.has("instance_id"):
		var iid := int(payload.get("instance_id", -1))
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		var cname := str(card.get("name", "#" + str(iid)))
		var extra := ""
		if payload.has("targets"):
			extra += " targets=%s" % str(payload.get("targets", []))
		return "%s %s%s" % [t, cname, extra]
	return "%s %s" % [t, str(payload)]


func _print_result(engine, actions: int) -> void:
	print("")
	print("=== RESULT ===")
	print(
		(
			"actions=%d game_over=%s draw=%s winner_seat=%s turn=%d"
			% [
				actions,
				str(engine.state.game_over),
				str(engine.state.is_draw),
				str(engine.state.winner_seat),
				engine.state.turn_number,
			]
		)
	)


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
