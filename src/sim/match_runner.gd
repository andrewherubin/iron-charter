class_name MatchRunner
extends RefCounted
## Headless random-legal match runner for smoke/playtesting (M2/M4).

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const RngScript = preload("res://src/core/rng.gd")


static func run_match(seed: int, p1_faction: String, p2_faction: String, max_actions: int = 5000) -> Dictionary:
	var deck1 = _load_json("res://data/decks/%s_starter.json" % p1_faction)
	var deck2 = _load_json("res://data/decks/%s_starter.json" % p2_faction)
	var defs = _load_json("res://data/generations/gen-01/cards/cards.json")
	if not (deck1 is Dictionary) or not (deck2 is Dictionary) or not (defs is Array):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED"}
	var by_id := {}
	for d in defs:
		by_id[str(d.get("id", ""))] = d
	var rt1 = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck1, by_id)
	var rt2 = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck2, by_id)
	var config = {
		"match_id": "playtest_%d" % seed,
		"seed": seed,
		"players":
		[
			{"name": "P1", "primary_faction": p1_faction, "deck_config": rt1},
			{"name": "P2", "primary_faction": p2_faction, "deck_config": rt2},
		],
	}
	var engine = GameEngineScript.create_match(config)
	var picker = RngScript.new(seed ^ 0x9E3779B9)
	var actions := 0
	var guard := 0
	while not engine.state.game_over and actions < max_actions and guard < max_actions * 4:
		guard += 1
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		if legal.is_empty():
			break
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
			return {"ok": false, "error": str(res.get("error", "")), "actions": actions, "action": action}
		actions += 1
	return {
		"ok": true,
		"seed": seed,
		"p1": p1_faction,
		"p2": p2_faction,
		"actions": actions,
		"game_over": engine.state.game_over,
		"is_draw": engine.state.is_draw,
		"winner_seat": engine.state.winner_seat,
		"turn_number": engine.state.turn_number,
		"state_hash": engine.state.state_hash(),
	}


static func _load_json(path: String) -> Variant:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text = f.get_as_text()
	f.close()
	return JSON.parse_string(text)
