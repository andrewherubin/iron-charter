class_name TurnFlow
extends RefCounted
## Turn/phase flow helpers for Iron Charter (M2).

const GameStateScript = preload("res://src/core/state/game_state.gd")


static func begin_start_phase(engine, seat: int, events: Array) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	refresh_resources(player)
	collect_debt(engine, seat, events)
	player["turn"]["has_processed"] = false
	player["turn"]["doctrine_activated"] = false
	LimitsLedger.reset_for_turn(engine)
	ready_battlefield_cards(engine, player, events)
	StatEffects.recompute(engine)
	(
		engine
		. _append_event(
			events,
			"start_phase_began",
			seat,
			{"turn_number": engine.state.turn_number, "active_seat": seat},
		)
	)
	engine._trigger_event("turn_started", [seat], {}, events)


static func collect_debt(engine, seat: int, events: Array) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	var debt := DerivedState.get_player_counter(player, "debt")
	if debt <= 0:
		return
	var primary := str(player.get("primary_faction", ""))
	var resources: Dictionary = player.get("resources", {})
	var paid := 0
	# Debt is paid only from primary-faction available resources; generic capacity
	# is deliberately not eligible.
	if resources.has(primary) and resources[primary] is Dictionary:
		var available := int(resources[primary].get("available", 0))
		paid = mini(available, debt)
		resources[primary]["available"] = available - paid
	DerivedState.set_player_counter(player, "debt", 0)
	(
		engine
		. _append_event(
			events,
			"debt_collected",
			seat,
			{"amount": debt, "paid": paid, "unpaid": debt - paid, "faction": primary},
		)
	)


static func refresh_resources(player: Dictionary) -> void:
	var resources: Dictionary = player.get("resources", {})
	# Refresh every pool, including the neutral generic capacity pool (starts at 0
	# capacity and only grows through generic capacity effects).
	for resource_id in GameStateScript.RESOURCE_IDS:
		if not resources.has(resource_id):
			resources[resource_id] = {"capacity": 0, "available": 0}
		resources[resource_id]["available"] = int(resources[resource_id].get("capacity", 0))


static func ready_battlefield_cards(engine, player: Dictionary, events: Array = []) -> void:
	var zones: Dictionary = player.get("zones", {})
	for instance_id in zones.get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(instance_id)), {})
		if card.is_empty():
			continue
		card["ready"] = true
		card["committed"] = false
		card["summoning_sick"] = false
		if DerivedState.has_status(card, DerivedState.STATUS_PINNED):
			DerivedState._clear_pin(engine, card, events, {"reason": "start_s5"})
		else:
			card.erase("pinned")


static func clear_end_of_turn_damage(engine) -> void:
	for key in engine.state.card_instances.keys():
		var card: Dictionary = engine.state.card_instances[key]
		card["damage"] = 0
	var remaining: Array = []
	for e in engine.state.temporary_effects:
		var duration := str((e as Dictionary).get("duration", "")) if e is Dictionary else ""
		if duration != "end_of_turn" and duration != "until_end_of_turn":
			remaining.append(e)
	engine.state.temporary_effects = remaining
	StatEffects.recompute(engine)


static func clear_while_source_temporary_effects(engine, source_instance_id: int) -> void:
	var remaining: Array = []
	for e in engine.state.temporary_effects:
		var same := e is Dictionary and int(e.get("source_instance_id", -1)) == source_instance_id
		var duration := str((e as Dictionary).get("duration", "")) if e is Dictionary else ""
		var is_while := duration == "while_source" or duration == "while_source_on_battlefield"
		if is_while and same:
			continue
		remaining.append(e)
	engine.state.temporary_effects = remaining
	StatEffects.recompute(engine)


static func destroy_or_sacrifice_leader(
	engine, seat: int, instance_id: int, events: Array, reason: String, source: String = "effect"
) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty():
		return
	if reason == "destroyed" and ExileHelper.has_exile_on_death(engine, card):
		ExileHelper.exile_card(engine, seat, instance_id, events, "exile_on_death")
		return
	var card_id := str(card.get("card_id", ""))
	var owner_seat := int(card.get("owner_seat", seat))
	var move_result: Dictionary = (
		ZoneMover
		. move_card(
			engine,
			instance_id,
			"leader_zone",
			{
				"events": events,
				"actor_seat": seat,
				"reason": reason,
				"source": source,
				"to_seat": seat,
				"face_up": true,
			}
		)
	)
	var leader: Dictionary = player.get("leader", {})
	# Legacy compatibility: repeated destroy/sacrifice helper calls on an
	# already-returned Leader still applied tax; ZoneMover handles battlefield exits.
	if (reason == "destroyed" or reason == "sacrificed") and int(move_result.get("leader_tax_gained", 0)) == 0:
		leader["tax_generic"] = int(leader.get("tax_generic", 0)) + 2
	(
		engine
		. _append_event(
			events,
			"leader_left_battlefield",
			seat,
			{
				"instance_id": instance_id,
				"card_id": card_id,
				"reason": reason,
				"new_tax_generic": int(leader.get("tax_generic", 0)),
			},
		)
	)
	if reason == "destroyed":
		(
			engine
			. _queue_trigger_events(
				[
					{
						"trigger": "leader_destroyed",
						"seat": seat,
						"context": {"destroyed_instance_id": instance_id, "reason": reason},
					}
				]
			)
		)
	elif reason == "sacrificed":
		var context := {
			"sacrificed_instance_id": instance_id,
			"card_id": card_id,
			"kind": "leader",
			"source": source,
			"sacrificed_token": false,
			"controller_seat": seat,
			"owner_seat": owner_seat,
		}
		(
			engine
			. _queue_trigger_events(
				[
					{"trigger": "leader_sacrificed", "seat": seat, "context": context.duplicate(true)},
					{"trigger": "permanent_sacrificed", "seat": seat, "context": context.duplicate(true)},
				]
			)
		)


static func begin_draw_phase(engine, seat: int, events: Array) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	var turn: Dictionary = player.get("turn", {})
	if bool(turn.get("skips_next_draw", false)):
		turn["skips_next_draw"] = false
		(
			engine
			. _append_event(
				events,
				"draw_skipped",
				seat,
				{"turn_number": engine.state.turn_number, "reason": "first_player_first_turn"},
			)
		)
		return
	draw_card_for_turn(engine, player, events)


static func draw_card_for_turn(engine, player: Dictionary, events: Array) -> void:
	var result: Dictionary = engine._draw_one_card(player)
	if not result.get("ok", false):
		var pseat := int(player.get("seat", -1))
		engine._eliminate_player(pseat, "empty_deck_draw", events)
		if not engine.state.game_over and pseat == engine.state.active_seat:
			advance_to_next_turn(engine, events)
		return
	var instance_id := int(result.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	(
		engine
		. _append_event(
			events,
			"card_drawn",
			int(player.get("seat", -1)),
			{"instance_id": instance_id, "card_id": str(card.get("card_id", ""))},
		)
	)


static func advance_to_next_turn(engine, events: Array) -> void:
	var previous_seat: int = int(engine.state.active_seat)
	var next_seat: int = int(engine.state.get_next_living_seat(previous_seat))
	# A new turn never inherits a pending decision or deferred combat from the
	# previous active seat (e.g. that seat was eliminated during its attack).
	engine.state.pending_decision = {}
	engine.state.pending_decisions = []
	engine.state.resolution_frames = []
	engine.state.deferred_combat = {}
	engine.state.step = GameStateScript.Step.NONE
	if next_seat == -1:
		engine.state.game_over = true
		engine.state.is_draw = true
		engine.state.phase = GameStateScript.Phase.GAME_OVER
		engine._append_event(events, "game_drawn", previous_seat, {"reason": "no_living_players"})
		return
	engine.state.active_seat = next_seat
	engine.state.priority_seat = next_seat
	engine.state.turn_number += 1
	engine.state.phase = GameStateScript.Phase.START
	var player: Dictionary = engine.state.get_player(next_seat)
	if not player.is_empty():
		player["turn"] = {
			"has_processed": false,
			"doctrine_activated": false,
			"skips_next_draw": bool(player.get("turn", {}).get("skips_next_draw", false)),
		}
	(
		engine
		. _append_event(
			events,
			"turn_started",
			next_seat,
			{"turn_number": engine.state.turn_number, "active_seat": next_seat},
		)
	)
	begin_start_phase(engine, next_seat, events)


static func check_victory(engine, events: Array) -> void:
	var living: Array = engine.state.get_living_seats_in_turn_order()
	if living.is_empty():
		engine.state.game_over = true
		engine.state.phase = GameStateScript.Phase.GAME_OVER
		engine.state.is_draw = true
		engine.state.winner_seat = -1
		engine._append_event(events, "game_drawn", -1, {"reason": "no_living_players"})
		return
	var teams_alive: Array[String] = []
	for seat in living:
		var p: Dictionary = engine.state.get_player(seat)
		var team := str(p.get("team", ""))
		if team != "" and not teams_alive.has(team):
			teams_alive.append(team)
	var is_team_game := false
	for p2 in engine.state.players:
		var p: Dictionary = p2
		if str(p.get("team", "")) != "":
			is_team_game = true
			break
	if not is_team_game:
		if living.size() == 1:
			engine.state.game_over = true
			engine.state.phase = GameStateScript.Phase.GAME_OVER
			engine.state.winner_seat = living[0]
			engine.state.is_draw = false
			engine._append_event(events, "game_won", living[0], {"winner_seat": living[0]})
		return
	if teams_alive.size() == 1:
		engine.state.game_over = true
		engine.state.phase = GameStateScript.Phase.GAME_OVER
		engine.state.winner_seat = -1
		engine.state.is_draw = false
		engine._append_event(events, "game_won", -1, {"winner_team": teams_alive[0]})
	elif teams_alive.is_empty():
		engine.state.game_over = true
		engine.state.phase = GameStateScript.Phase.GAME_OVER
		engine.state.is_draw = true
		engine.state.winner_seat = -1
		engine._append_event(events, "game_drawn", -1, {"reason": "no_living_players"})
