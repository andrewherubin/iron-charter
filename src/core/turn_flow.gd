class_name TurnFlow
extends RefCounted
## Turn/phase flow helpers for Iron Charter (M2).

const GameStateScript = preload("res://src/core/state/game_state.gd")
const DEFAULT_OPENING_HAND := 5


static func configure_rules(state, config: Dictionary) -> void:
	state.rules_mode = "reset" if str(config.get("rules_mode", "legacy")) == "reset" else "legacy"
	state.format_rules = {}
	state.initiative_seat = -1
	state.initiative_turns_applied = 0
	if state.rules_mode == "reset":
		state.format_rules = {
			"starting_life": int(config.get("starting_life", 24)),
			"opening_hand": clampi(int(config.get("opening_hand", DEFAULT_OPENING_HAND)), 0, 20),
			"second_player_bonus_capacity_turns":
			clampi(int(config.get("second_player_bonus_capacity_turns", 2)), 0, 2),
			"second_player_first_turn_extra_draw":
			clampi(int(config.get("second_player_first_turn_extra_draw", 0)), 0, 1),
		}


static func configure_initiative_seat(state) -> void:
	if state.rules_mode != "reset":
		return
	var bonus_turns := int(state.format_rules.get("second_player_bonus_capacity_turns", 0))
	var extra_draw := int(state.format_rules.get("second_player_first_turn_extra_draw", 0))
	if bonus_turns > 0 or extra_draw > 0:
		var next_seat: int = state.get_next_living_seat(state.first_player_seat)
		if next_seat >= 0 and next_seat != state.first_player_seat:
			state.initiative_seat = next_seat
	if extra_draw > 0 and state.initiative_seat >= 0:
		var initiative_player: Dictionary = state.get_player(state.initiative_seat)
		if not initiative_player.is_empty():
			initiative_player["turn"]["initiative_extra_draw_pending"] = true


static func begin_start_phase(engine, seat: int, events: Array) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	if engine.state.rules_mode == "reset":
		_begin_start_phase_reset(engine, seat, player, events)
		return
	_begin_start_phase_legacy(engine, seat, player, events)


static func _begin_start_phase_legacy(engine, seat: int, player: Dictionary, events: Array) -> void:
	EventEmitters.emit_phase_started(engine, events, seat, "start", engine.state.turn_number)
	var was_game_over := bool(engine.state.game_over)
	if not was_game_over:
		EventEmitters.emit_turn_started(engine, events, seat, engine.state.turn_number)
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
	if not was_game_over:
		engine._resolve_pending_triggers(events)


## RESET-17A canonical Start Phase pipeline S1-S9 (LEX 3.7; no Edict step D-11):
## S1 phase start -> S2 refresh -> S3 initiative bonus -> S4 per-turn resets ->
## S5 ready/pin clear/summoning sickness ends -> S6 Ward expiry -> S7 Debt
## collection (auto-pay + unpaid lose_life + elimination check) -> S8
## turn_started + start triggers -> S9 Start ends / Draw begins.
static func _begin_start_phase_reset(engine, seat: int, player: Dictionary, events: Array) -> void:
	# S1: Start Phase begins.
	EventEmitters.emit_phase_started(engine, events, seat, "start", engine.state.turn_number)
	# S2: Refresh resources to capacity.
	refresh_resources(player)
	# S3: Second-player initiative bonus (format-configurable).
	apply_initiative_bonus(engine, seat, events)
	# S4: Per-turn resets (limits ledger + once-per-turn allowances).
	player["turn"]["has_processed"] = false
	player["turn"]["doctrine_activated"] = false
	LimitsLedger.reset_for_turn(engine)
	# S5: Ready, clear Pin, summoning sickness ends.
	ready_battlefield_cards(engine, player, events)
	StatEffects.recompute(engine)
	# S6: Ward expiry (all Ward on active player).
	WardHook.expire_at_start(engine, seat, events)
	# S7: Debt collection (auto-pay primary; unpaid lose_life; all Debt clears).
	var debt_result := DebtHook.collect_at_start(engine, seat, events)
	if bool(debt_result.get("eliminated", false)) or not engine.state.is_player_alive(seat):
		if engine.state.game_over:
			return
		advance_to_next_turn(engine, events)
		return
	# Resolve any triggers queued by S6/S7 life loss through a checkpoint before S8.
	if engine.state.can_resolve_pending_triggers():
		engine._resolve_pending_triggers(events)
	if engine.state.game_over or not engine.state.is_player_alive(seat):
		if engine.state.game_over:
			return
		advance_to_next_turn(engine, events)
		return
	# S8: turn_started emitted and start-of-turn triggers resolve (S9 handled when
	# the Start phase ends and Draw begins).
	EventEmitters.emit_turn_started(engine, events, seat, engine.state.turn_number)
	(
		engine
		. _append_event(
			events,
			"start_phase_began",
			seat,
			{"turn_number": engine.state.turn_number, "active_seat": seat},
		)
	)
	engine._resolve_pending_triggers(events)


## Legacy Debt collection (legacy 56 content only): forgiving, uncapped, clears
## all Debt after paying from primary available resources. Emits canonical
## debt_paid/debt_unpaid events (no legacy debt_collected alias emission).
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
	var unpaid := debt - paid
	var info := {"paid": paid, "unpaid": unpaid, "faction": primary, "total_debt": debt}
	if paid > 0:
		EventEmittersHooks.emit_debt_paid(engine, events, seat, seat, paid, "start_s7", info)
	if unpaid > 0:
		EventEmittersHooks.emit_debt_unpaid(engine, events, seat, seat, unpaid, "legacy_forgiven", info)


static func apply_initiative_bonus(engine, seat: int, events: Array) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty() or engine.state.rules_mode != "reset":
		return
	var bonus_turns := int(engine.state.format_rules.get("second_player_bonus_capacity_turns", 0))
	if bonus_turns <= 0:
		return
	if seat != int(engine.state.initiative_seat):
		return
	if int(engine.state.initiative_turns_applied) >= bonus_turns:
		return
	# Defensive cleanup: never stack a stale temporary bonus from a prior turn.
	if (player.get("turn", {}) as Dictionary).has("initiative_bonus"):
		remove_initiative_bonus(engine, seat, events)
	var primary := str(player.get("primary_faction", ""))
	var resources: Dictionary = player.get("resources", {})
	if not resources.has(primary) or not (resources[primary] is Dictionary):
		return
	(resources[primary] as Dictionary)["capacity"] = int((resources[primary] as Dictionary).get("capacity", 0)) + 1
	(resources[primary] as Dictionary)["available"] = (int((resources[primary] as Dictionary).get("available", 0)) + 1)
	player["turn"]["initiative_bonus"] = 1
	engine.state.initiative_turns_applied = int(engine.state.initiative_turns_applied) + 1
	EventEmittersCombat.emit_resource_capacity_gained(engine, events, seat, primary, 1, -1, "initiative")


static func remove_initiative_bonus(engine, seat: int, _events: Array = []) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	var turn: Dictionary = player.get("turn", {})
	if not turn.has("initiative_bonus"):
		return
	var amount := int(turn.get("initiative_bonus", 0))
	turn.erase("initiative_bonus")
	if amount <= 0:
		return
	var primary := str(player.get("primary_faction", ""))
	var resources: Dictionary = player.get("resources", {})
	if not resources.has(primary) or not (resources[primary] is Dictionary):
		return
	var pool: Dictionary = resources[primary]
	var capacity_after: int = maxi(0, int(pool.get("capacity", 0)) - amount)
	pool["capacity"] = capacity_after
	pool["available"] = clampi(int(pool.get("available", 0)) - amount, 0, capacity_after)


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
	var seat := int(player.get("seat", -1))
	for instance_id in zones.get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(instance_id)), {})
		if card.is_empty():
			continue
		ZoneMover.ready_card(engine, card, events, {"reason": "start_s5", "actor_seat": seat})
		card["summoning_sick"] = false
	StatusHooks.clear_start_phase_pins(engine, player, events)


static func clear_until_end_of_turn_effects(engine) -> void:
	var remaining: Array = []
	for e in engine.state.temporary_effects:
		var duration := str((e as Dictionary).get("duration", "")) if e is Dictionary else ""
		if duration != "end_of_turn" and duration != "until_end_of_turn":
			remaining.append(e)
	engine.state.temporary_effects = remaining


static func clear_end_of_turn_damage(engine) -> void:
	for key in engine.state.card_instances.keys():
		var card: Dictionary = engine.state.card_instances[key]
		card["damage"] = 0
	clear_until_end_of_turn_effects(engine)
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
	var snapshot: Dictionary = EventContext.card_snapshot(engine, card)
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
		EventEmittersState.emit_leader_destroyed(
			engine, events, seat, instance_id, card_id, owner_seat, reason, source, snapshot
		)
	elif reason == "sacrificed":
		EventEmittersState.emit_leader_sacrificed(
			engine, events, seat, instance_id, card_id, owner_seat, reason, source, snapshot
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
	if not draw_card_for_turn(engine, player, events):
		return
	if engine.state.rules_mode == "reset" and bool(turn.get("initiative_extra_draw_pending", false)):
		turn.erase("initiative_extra_draw_pending")
		draw_card_for_turn(engine, player, events, "initiative")


static func draw_card_for_turn(engine, player: Dictionary, events: Array, source_kind: String = "turn_draw") -> bool:
	var result: Dictionary = engine._draw_one_card(player)
	if not result.get("ok", false):
		var pseat := int(player.get("seat", -1))
		engine._eliminate_player(pseat, "empty_deck_draw", events)
		if not engine.state.game_over and pseat == engine.state.active_seat:
			advance_to_next_turn(engine, events)
		return false
	var instance_id := int(result.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var seat := int(player.get("seat", -1))
	EventEmitters.emit_card_drawn(engine, events, seat, instance_id, str(card.get("card_id", "")), source_kind)
	return true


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
		emit_game_ended(engine, events, -1, true, "no_living_players")
		return
	engine.state.active_seat = next_seat
	engine.state.priority_seat = next_seat
	engine.state.turn_number += 1
	engine.state.phase = GameStateScript.Phase.START
	var player: Dictionary = engine.state.get_player(next_seat)
	if not player.is_empty():
		var previous_turn: Dictionary = player.get("turn", {})
		var extra_draw_pending := bool(previous_turn.get("initiative_extra_draw_pending", false))
		player["turn"] = {
			"has_processed": false,
			"doctrine_activated": false,
			"skips_next_draw": bool(previous_turn.get("skips_next_draw", false)),
		}
		if extra_draw_pending:
			player["turn"]["initiative_extra_draw_pending"] = true
	begin_start_phase(engine, next_seat, events)


static func emit_game_ended(engine, events: Array, winner_seat: int, is_draw: bool, reason: String) -> Dictionary:
	return EventEmittersState.emit_game_ended(
		engine, events, int(engine.state.active_seat), winner_seat, is_draw, reason
	)


static func check_victory(engine, events: Array) -> void:
	if engine.state.game_over:
		return
	var living: Array = engine.state.get_living_seats_in_turn_order()
	if living.is_empty():
		engine.state.game_over = true
		engine.state.phase = GameStateScript.Phase.GAME_OVER
		engine.state.is_draw = true
		engine.state.winner_seat = -1
		engine._append_event(events, "game_drawn", -1, {"reason": "no_living_players"})
		emit_game_ended(engine, events, -1, true, "no_living_players")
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
			emit_game_ended(engine, events, living[0], false, "last_player_standing")
		return
	if teams_alive.size() == 1:
		engine.state.game_over = true
		engine.state.phase = GameStateScript.Phase.GAME_OVER
		engine.state.winner_seat = -1
		engine.state.is_draw = false
		engine._append_event(events, "game_won", -1, {"winner_team": teams_alive[0]})
		emit_game_ended(engine, events, -1, false, "last_team_standing")
	elif teams_alive.is_empty():
		engine.state.game_over = true
		engine.state.phase = GameStateScript.Phase.GAME_OVER
		engine.state.winner_seat = -1
		engine.state.is_draw = true
		engine._append_event(events, "game_drawn", -1, {"reason": "no_living_players"})
		emit_game_ended(engine, events, -1, true, "no_living_players")
