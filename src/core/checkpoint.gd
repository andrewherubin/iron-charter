class_name Checkpoint
extends RefCounted
## Resolution checkpoints, destruction helpers, persistent setup, and deterministic RNG steps.


static func run(engine, events: Array) -> void:
	if engine.state.game_over:
		return
	StatEffects.recompute(engine)
	CombatActions.cleanup_lethal(engine, events)
	engine._check_victory(events)
	if engine.state.game_over:
		engine.state.pending_triggers.clear()
		engine.state.deferred_combat = {}
		return
	TriggerSystem.resolve_pending(engine, events)


static func destroy_nonleader(
	engine, player: Dictionary, instance_id: int, events: Array, source: String = "effect"
) -> bool:
	if player.is_empty():
		return false
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return false
	var seat := int(player.get("seat", -1))
	if str(card.get("kind", "")) == "leader":
		engine._destroy_or_sacrifice_leader(seat, instance_id, events, "destroyed")
		return true
	if ExileHelper.has_exile_on_death(engine, card):
		var exile_result := ExileHelper.exile_card(engine, seat, instance_id, events, "exile_on_death")
		return bool(exile_result.get("ok", false))
	var kind := str(card.get("kind", ""))
	var is_token := bool(card.get("is_token", false))
	var card_id := str(card.get("card_id", ""))
	var owner_seat := int(card.get("owner_seat", seat))
	var snapshot: Dictionary = EventContext.card_snapshot(engine, card)
	(
		ZoneMover
		. move_card(
			engine,
			instance_id,
			"graveyard",
			{
				"events": events,
				"actor_seat": seat,
				"reason": source,
				"source": source,
				"face_up": true,
			}
		)
	)
	var event_type := "unit_destroyed" if kind == "unit" else "permanent_destroyed"
	var destroyed_context := {
		"destroyed_instance_id": instance_id,
		"card_id": card_id,
		"kind": kind,
		"source": source,
		"destroyed_token": is_token,
		"controller_seat": seat,
		"owner_seat": owner_seat,
		"snapshot": snapshot,
	}
	var trigger_entries: Array = []
	if kind == "unit":
		trigger_entries.append(
			{"trigger": "unit_destroyed", "seat": seat, "context": destroyed_context.duplicate(true)}
		)
	else:
		trigger_entries.append(
			{"trigger": "permanent_destroyed", "seat": seat, "context": destroyed_context.duplicate(true)}
		)
	(
		EventEmittersState
		. emit_destroyed(
			engine,
			events,
			event_type,
			seat,
			instance_id,
			card_id,
			kind,
			{
				"is_token": is_token,
				"owner_seat": owner_seat,
				"source_reason": source,
				"snapshot": snapshot,
				"trigger_entries": trigger_entries,
			}
		)
	)
	if is_token:
		if engine.state.card_instances.has(str(instance_id)):
			engine.state.card_instances.erase(str(instance_id))
	else:
		notify_card_entered_graveyard(engine, seat, instance_id, "battlefield", source, events)
	return true


static func notify_card_entered_graveyard(
	engine, seat: int, instance_id: int, from_zone: String, source: String, events: Array
) -> void:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("zone", "")) != "graveyard":
		return
	if bool(card.get("is_token", false)):
		return
	var card_id := str(card.get("card_id", ""))
	var card_type := str(card.get("kind", ""))
	var owner := int(card.get("owner_seat", -1))
	var trigger_context := {
		"entered_instance_id": instance_id,
		"card_id": card_id,
		"card_type": card_type,
		"from_zone": from_zone,
		"graveyard_seat": seat,
		"owner_seat": owner,
		"source": source,
		"entered_token": false,
	}
	EventEmittersCombat.emit_card_entered_graveyard(
		engine, events, seat, instance_id, card_id, card_type, from_zone, owner, source, trigger_context
	)


static func sacrifice_permanent(
	engine, player: Dictionary, instance_id: int, events: Array, source: String = "effect"
) -> bool:
	if player.is_empty():
		return false
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return false
	var seat := int(player.get("seat", -1))
	if str(card.get("kind", "")) == "leader":
		engine._destroy_or_sacrifice_leader(seat, instance_id, events, "sacrificed", source)
		return true
	var kind := str(card.get("kind", ""))
	var is_token := bool(card.get("is_token", false))
	var card_id := str(card.get("card_id", ""))
	var owner_seat := int(card.get("owner_seat", seat))
	var snapshot: Dictionary = EventContext.card_snapshot(engine, card)
	(
		ZoneMover
		. move_card(
			engine,
			instance_id,
			"graveyard",
			{
				"events": events,
				"actor_seat": seat,
				"reason": "sacrificed",
				"source": source,
				"face_up": true,
			}
		)
	)
	var event_type := "unit_sacrificed" if kind == "unit" else "permanent_sacrificed"
	var context := {
		"sacrificed_instance_id": instance_id,
		"card_id": card_id,
		"kind": kind,
		"source": source,
		"sacrificed_token": is_token,
		"controller_seat": seat,
		"owner_seat": owner_seat,
		"snapshot": snapshot,
	}
	var trigger_entries: Array = []
	if kind == "unit":
		trigger_entries.append({"trigger": "unit_sacrificed", "seat": seat, "context": context.duplicate(true)})
	trigger_entries.append({"trigger": "permanent_sacrificed", "seat": seat, "context": context.duplicate(true)})
	(
		EventEmittersState
		. emit_sacrificed(
			engine,
			events,
			event_type,
			seat,
			instance_id,
			card_id,
			kind,
			{
				"is_token": is_token,
				"owner_seat": owner_seat,
				"source_reason": source,
				"snapshot": snapshot,
				"trigger_entries": trigger_entries,
			}
		)
	)
	if is_token:
		if engine.state.card_instances.has(str(instance_id)):
			engine.state.card_instances.erase(str(instance_id))
	else:
		notify_card_entered_graveyard(engine, seat, instance_id, "battlefield", source, events)
	return true


static func apply_persistent_doctrine_effects(engine) -> void:
	for player in engine.state.players:
		if player.is_empty():
			continue
		var config: Dictionary = player.get("doctrine", {}).get("config", {})
		var raw: Variant = config.get("persistent_effects", [])
		if raw is Dictionary:
			raw = (raw as Dictionary).get("effects", [])
		if not (raw is Array):
			continue
		for item in raw:
			if not (item is Dictionary):
				continue
			var effect: Dictionary = item
			var op := str(effect.get("op", ""))
			if op == "gain_resource_capacity":
				var amount := maxi(0, int(effect.get("amount", 1)))
				var faction_id := str(effect.get("faction", ""))
				if faction_id == "":
					faction_id = str(player.get("primary_faction", ""))
				if player.get("resources", {}).has(faction_id):
					player["resources"][faction_id]["capacity"] = (
						int(player["resources"][faction_id].get("capacity", 0)) + amount
					)
					player["resources"][faction_id]["available"] = (
						int(player["resources"][faction_id].get("available", 0)) + amount
					)
			elif op == "gain_life":
				player["life"] = int(player.get("life", 0)) + maxi(0, int(effect.get("amount", 0)))
			elif op == "draw_cards":
				# One-time setup draw: draw what remains, no empty-deck elimination during setup.
				var draw_count := maxi(0, int(effect.get("count", effect.get("amount", 1))))
				for _i in range(draw_count):
					if player.get("zones", {}).get("deck", []).is_empty():
						break
					engine._draw_one_card(player)
			elif op == "gain_shield":
				DerivedState.set_player_counter(
					player,
					"shield",
					DerivedState.get_player_counter(player, "shield") + maxi(0, int(effect.get("amount", 0)))
				)
			elif op == "create_token":
				var token_id := str(effect.get("token", ""))
				var token_count := maxi(0, int(effect.get("count", 1)))
				for _i in range(token_count):
					engine.create_token_instance(int(player.get("seat", -1)), token_id)
			# modify_stats persistent effects are continuous auras applied by StatEffects.recompute.


static func next_random_int(engine, min_value: int, max_value: int) -> int:
	var rng := DeterministicRng.new(0)
	if not rng.set_state(engine.state.rng_state):
		rng.reseed(int(engine.state.seed))
	var value := rng.next_int(min_value, max_value)
	engine.state.rng_state = rng.get_state()
	return value
