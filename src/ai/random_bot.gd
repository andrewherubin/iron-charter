class_name RandomBot
extends RefCounted
## Uniform random legal-action bot for sanity baselines (M5.1).
##
## Receives only a PlayerView dictionary, legal action descriptors, its seat, and
## an engine DeterministicRng. Never uses global randomness and never concedes.
## Returns {} when the seat has no non-concede legal action.

const RngScript = preload("res://src/core/rng.gd")


static func choose_action(_view: Dictionary, legal_actions: Array, seat: int, rng: RngScript) -> Dictionary:
	var candidates: Array = []
	for raw in legal_actions:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if int(action.get("actor", -1)) != seat:
			continue
		if str(action.get("type", "")) == "concede":
			continue
		candidates.append(action)
	if candidates.is_empty():
		return {}
	var index := 0
	if candidates.size() > 1:
		index = rng.next_int(0, candidates.size() - 1)
	return candidates[index]
