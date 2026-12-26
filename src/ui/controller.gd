class_name UiController
extends RefCounted
## UI-side turn/actor routing and CPU action selection (no rules).

const AI_BOT_PATH := "res://src/ai/heuristic_bot.gd"


static func ai_candidate_actions(legal: Array, ai_seat: int) -> Array:
	var mine: Array = []
	var non_concede: Array = []
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		if int(a.get("actor", -1)) != ai_seat:
			continue
		mine.append(a)
		if str(a.get("type", "")) != "concede":
			non_concede.append(a)
	return non_concede if not non_concede.is_empty() else mine


static func fallback_choice(candidates: Array, picker) -> Dictionary:
	if candidates.is_empty():
		return {}
	var idx := 0
	if candidates.size() > 1 and picker != null:
		idx = picker.next_int(0, candidates.size() - 1)
	var chosen = candidates[idx]
	if chosen is Dictionary:
		return chosen
	return {}


static func bot_available() -> bool:
	return ResourceLoader.exists(AI_BOT_PATH)


static func choose_ai_action(view: Dictionary, legal: Array, ai_seat: int, picker) -> Dictionary:
	var chosen: Dictionary = {}
	if bot_available():
		var bot = load(AI_BOT_PATH)
		if bot != null:
			var picked = bot.choose_action(view, legal, ai_seat)
			if picked is Dictionary and not (picked as Dictionary).is_empty():
				var candidate: Dictionary = picked
				if int(candidate.get("actor", ai_seat)) == ai_seat and str(candidate.get("type", "")) != "":
					chosen = candidate
	if chosen.is_empty():
		chosen = fallback_choice(legal, picker)
	return chosen
