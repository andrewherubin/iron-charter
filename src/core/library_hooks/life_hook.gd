class_name LifeHook
extends RefCounted
## RESET-17A life-loss hook: direct life loss is never damage and bypasses Ward.
## Applies the life floor at 0 (E-24), emits canonical life_lost, and triggers
## elimination immediately (callers may also batch elimination at checkpoints).

const CAUSES: Array[String] = ["debt", "effect", "cost"]


static func normalize_cause(raw_cause: String) -> String:
	if CAUSES.has(raw_cause):
		return raw_cause
	return "effect"


static func lose_life(
	engine, actor: int, seat: int, amount: int, cause: String, events: Array, source_id: int = -1
) -> Dictionary:
	var result := {
		"ok": false,
		"life_before": 0,
		"life_after": 0,
		"amount": 0,
		"cause": "",
		"eliminated": false,
	}
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty() or amount <= 0:
		return result
	var clean_cause := normalize_cause(cause)
	var before := int(player.get("life", 0))
	var after: int = maxi(0, before - amount)
	player["life"] = after
	EventEmittersCombat.emit_life_lost(engine, events, actor, amount, clean_cause, before, after, source_id, seat)
	result = {
		"ok": true,
		"life_before": before,
		"life_after": after,
		"amount": amount,
		"cause": clean_cause,
		"eliminated": after <= 0,
	}
	if after <= 0 and engine.state.is_player_alive(seat):
		engine._eliminate_player(seat, "life_zero", events)
	return result


static func gain_life(engine, seat: int, amount: int, events: Array, source_id: int = -1) -> Dictionary:
	var result := {"ok": false, "life_before": 0, "life_after": 0}
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty() or amount <= 0:
		return result
	var before := int(player.get("life", 0))
	var after := before + amount
	player["life"] = after
	EventEmittersCombat.emit_life_gained(engine, events, seat, amount, after, source_id)
	result = {"ok": true, "life_before": before, "life_after": after}
	return result
