class_name StatusHooks
extends RefCounted
## RESET-17A Pin/status cleanup hooks (LEX 3.3): pinned is the only launch
## status; clears at the controller's next Start S5 and whenever the card
## leaves the battlefield. Delegates to RESET-12 DerivedState helpers so
## status_added/status_removed events stay canonical.

const STATUS_PINNED := "pinned"


static func pin_card(engine, card: Dictionary, events: Array, options: Dictionary = {}) -> Dictionary:
	var opts := options.duplicate(true)
	opts["target_kind"] = "card"
	if str(opts.get("reason", "")) == "":
		opts["reason"] = "pin"
	return DerivedState.add_status(engine, card, DerivedState.STATUS_PINNED, events, opts)


static func clear_pin(engine, card: Dictionary, events: Array, options: Dictionary = {}) -> Dictionary:
	var opts := options.duplicate(true)
	opts["target_kind"] = "card"
	if str(opts.get("reason", "")) == "":
		opts["reason"] = "pin_cleared"
	return DerivedState.remove_status(engine, card, DerivedState.STATUS_PINNED, events, opts)


static func has_pin(card: Dictionary) -> bool:
	return DerivedState.has_status(card, DerivedState.STATUS_PINNED)


static func clear_start_phase_pins(engine, player: Dictionary, events: Array = []) -> Array:
	var cleared: Array = []
	var zones: Dictionary = player.get("zones", {})
	var seat := int(player.get("seat", -1))
	for instance_id in zones.get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(instance_id)), {})
		if card.is_empty():
			continue
		if not has_pin(card):
			card.erase("pinned")
			continue
		var result := clear_pin(engine, card, events, {"reason": "start_s5", "actor_seat": seat, "target_kind": "card"})
		if bool(result.get("removed", false)):
			cleared.append(int(instance_id))
	return cleared


static func clear_all_statuses_on_leave(
	engine, card: Dictionary, events: Array, reason: String = "left_battlefield"
) -> Array:
	if card.is_empty():
		return []
	return DerivedState._clear_statuses(engine, card, events, {"reason": reason, "target_kind": "card"})
