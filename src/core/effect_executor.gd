class_name EffectExecutor
extends RefCounted
## Minimal closed-vocabulary effect executor for M2.
## Supports only deterministic/no-choice effects for now.


static func apply_effects(
	engine: GameEngine, actor: int, effects: Array, _source: Dictionary, events: Array
) -> Dictionary:
	for effect in effects:
		if not (effect is Dictionary):
			return {"ok": false, "error": "INVALID_EFFECT"}
		var result := apply_effect(engine, actor, effect, _source, events)
		if not result.get("ok", false):
			return result
	return {"ok": true}


static func apply_effect(
	engine: GameEngine, actor: int, effect: Dictionary, _source: Dictionary, events: Array
) -> Dictionary:
	var op := str(effect.get("op", ""))
	match op:
		"draw_cards":
			return _draw_cards(engine, actor, effect, events)
		"gain_life":
			return _gain_life(engine, actor, effect, events)
		"lose_life":
			return _lose_life(engine, actor, effect, events)
		"gain_resource_capacity":
			return _gain_resource_capacity(engine, actor, effect, events)
		_:
			return {"ok": false, "error": "UNSUPPORTED_EFFECT_OP"}


static func _draw_cards(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var count := int(effect.get("count", effect.get("amount", 1)))
	if count < 0:
		return {"ok": false, "error": "INVALID_EFFECT"}
	var player := engine.state.get_player(actor)
	for _i in range(count):
		if player.get("zones", {}).get("deck", []).is_empty():
			engine._eliminate_player(actor, "empty_deck", events)
			return {"ok": true}
		engine._draw_one_card(player)
		(
			events
			. append(
				{
					"seq": engine.state.next_event_seq,
					"type": "card_drawn",
					"actor": actor,
					"payload": {"source": "effect"},
				}
			)
		)
		engine.state.next_event_seq += 1
	return {"ok": true}


static func _gain_life(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var amount := int(effect.get("amount", 0))
	var player := engine.state.get_player(actor)
	player["life"] = int(player.get("life", 0)) + maxi(0, amount)
	engine._append_event(events, "life_gained", actor, {"amount": amount, "life": int(player["life"])})
	return {"ok": true}


static func _lose_life(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var amount := int(effect.get("amount", 0))
	var player := engine.state.get_player(actor)
	var before := int(player.get("life", 0))
	var after: int = maxi(0, before - maxi(0, amount))
	player["life"] = after
	engine._append_event(events, "life_lost", actor, {"amount": amount, "life_before": before, "life_after": after})
	if after <= 0:
		engine._eliminate_player(actor, "life_zero", events)
	return {"ok": true}


static func _gain_resource_capacity(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var amount := int(effect.get("amount", 1))
	var faction_id := str(effect.get("faction", ""))
	var player := engine.state.get_player(actor)
	if faction_id == "":
		faction_id = str(player.get("primary_faction", ""))
	if not player.get("resources", {}).has(faction_id):
		return {"ok": false, "error": "INVALID_EFFECT"}
	player["resources"][faction_id]["capacity"] = (
		int(player["resources"][faction_id].get("capacity", 0)) + maxi(0, amount)
	)
	player["resources"][faction_id]["available"] = (
		int(player["resources"][faction_id].get("available", 0)) + maxi(0, amount)
	)
	engine._append_event(events, "resource_capacity_gained", actor, {"faction": faction_id, "amount": amount})
	return {"ok": true}
