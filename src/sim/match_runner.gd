class_name MatchRunner
extends RefCounted
## Headless seeded match runner facade over BatchRunner (M2/M3 compatibility).

const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")


static func run_match(
	seed: int, p1_faction: String, p2_faction: String, max_actions: int = 5000, bot: String = "random"
) -> Dictionary:
	var seats := [
		{"faction": p1_faction, "name": "P1"},
		{"faction": p2_faction, "name": "P2"},
	]
	var result: Dictionary = BatchRunnerScript.run_match(seed, seats, {"bot": bot, "max_actions": max_actions})
	if result.has("ok"):
		result["p1"] = p1_faction
		result["p2"] = p2_faction
	return result
