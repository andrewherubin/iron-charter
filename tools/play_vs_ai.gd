extends SceneTree
## Minimal interactive play-vs-AI CLI (headless). Human picks action index; AI plays random legal.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const RngScript = preload("res://src/core/rng.gd")


func _initialize() -> void:
	var args := _parse_args()
	var seed := int(args.get("seed", "1"))
	var human_seat := int(args.get("human_seat", "0"))
	var p1 := str(args.get("p1", "industry"))
	var p2 := str(args.get("p2", "military"))
	var max_actions := int(args.get("max_actions", "10000"))
	_run(seed, p1, p2, human_seat, max_actions)
	quit(0)


func _run(seed: int, p1_faction: String, p2_faction: String, human_seat: int, max_actions: int) -> void:
	var deck1 = _load_json("res://data/decks/%s_starter.json" % p1_faction)
	var deck2 = _load_json("res://data/decks/%s_starter.json" % p2_faction)
	var defs = _load_json("res://data/generations/gen-01/cards/cards.json")
	if not (deck1 is Dictionary) or not (deck2 is Dictionary) or not (defs is Array):
		print("Failed to load content.")
		return
	var by_id := {}
	for d in defs:
		by_id[str(d.get("id", ""))] = d
	var rt1 = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck1, by_id)
	var rt2 = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck2, by_id)
	var config = {
		"match_id": "cli_%d" % seed,
		"seed": seed,
		"players":
		[
			{"name": "P1", "primary_faction": p1_faction, "deck_config": rt1},
			{"name": "P2", "primary_faction": p2_faction, "deck_config": rt2},
		]
	}
	var engine = GameEngineScript.create_match(config)
	var picker = RngScript.new(seed ^ 0xA5A5A5A5)
	var actions := 0
	while not engine.state.game_over and actions < max_actions:
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		if legal.is_empty():
			print("No legal actions. Stopping.")
			break
		var actor := int((legal[0] as Dictionary).get("actor", engine.state.active_seat))
		if actor == human_seat:
			_print_state(engine)
			_print_actions(engine, legal)
			print("Choose action index (or 'q'):")
			var line := OS.read_string_from_stdin().strip_edges()
			if line == "q":
				print("Quit.")
				return
			if not line.is_valid_int():
				print("Invalid input.")
				continue
			var idx := int(line)
			if idx < 0 or idx >= legal.size():
				print("Out of range.")
				continue
			var action = (legal[idx] as Dictionary).duplicate(true)
			action["action_id"] = engine.state.next_action_id
			var res = engine.submit_action(action)
			if not res.get("ok", false):
				print("Rejected: %s" % str(res.get("error", "")))
				continue
			actions += 1
		else:
			# AI: avoid concede unless only option
			var filtered: Array = []
			for a in legal:
				if str((a as Dictionary).get("type", "")) != "concede":
					filtered.append(a)
			if not filtered.is_empty():
				legal = filtered
			var idx := 0
			if legal.size() > 1:
				idx = picker.next_int(0, legal.size() - 1)
			var action = (legal[idx] as Dictionary).duplicate(true)
			action["action_id"] = engine.state.next_action_id
			var res = engine.submit_action(action)
			if not res.get("ok", false):
				print("AI action rejected: %s" % str(res.get("error", "")))
				break
			actions += 1
			print("AI played: %s" % _action_summary(engine, action))
	_print_result(engine, actions)


func _print_state(engine) -> void:
	print("")
	print(
		(
			"=== Turn %d | Phase %s | Active %d ==="
			% [engine.state.turn_number, str(engine.state.phase), engine.state.active_seat]
		)
	)
	for p in engine.state.players:
		var seat := int(p.get("seat", -1))
		var zones: Dictionary = p.get("zones", {})
		print(
			(
				"P%d %s life=%d hand=%d bf=%d deck=%d discard=%d ops=%d proc=%d"
				% [
					seat,
					str(p.get("name", "")),
					int(p.get("life", 0)),
					(zones.get("hand", []) as Array).size(),
					(zones.get("battlefield", []) as Array).size(),
					(zones.get("deck", []) as Array).size(),
					(zones.get("discard_pile", []) as Array).size(),
					(zones.get("operation_zone", []) as Array).size(),
					(zones.get("processing_zone", []) as Array).size(),
				]
			)
		)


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
		return "%s %s" % [t, cname]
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
				engine.state.turn_number
			]
		)
	)


func _load_json(path: String) -> Variant:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text = f.get_as_text()
	f.close()
	return JSON.parse_string(text)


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
