class_name BalanceMetrics
extends RefCounted
## Extracts balance telemetry from a completed match's public event log.
## Used by BalanceSuite/reporting and balance-focused tests; never feeds rules decisions.

const TelemetryTrackerScript = preload("res://src/sim/telemetry_tracker.gd")

const CARD_FIELDS: Array[String] = [
	"drawn",
	"played",
	"processed",
	"destroyed",
	"sacrificed",
	"discarded",
	"abilities_activated",
	"triggers_resolved",
	"operations_resolved",
	"exiled",
]

const CARD_PLAY_TYPES: Array[String] = ["unit", "infrastructure", "directive", "operation", "leader"]

const COUNTER_KEYS: Array[String] = [
	"draws",
	"processed",
	"attackers_declared",
	"attacker_count",
	"blockers_assigned",
	"damage_to_players",
	"damage_to_units",
	"units_destroyed",
	"permanents_destroyed",
	"leaders_left_battlefield",
	"units_sacrificed",
	"permanents_sacrificed",
	"leaders_sacrificed",
	"life_gained",
	"life_lost",
	"capacity_gained",
	"capacity_lost",
	"generic_capacity_gained",
	"operations_resolved",
	"operations_consumed",
	"abilities_activated",
	"triggers_resolved",
	"doctrines_activated",
	"eliminations",
	"eliminations_life_zero",
	"eliminations_empty_deck",
	"eliminations_empty_deck_draw",
	"eliminations_concede",
	"eliminations_other",
	"tokens_created",
	"shield_gained",
	"shield_absorbed",
	"ward_absorbed",
	"ward_expired",
	"debt_added",
	"debt_paid",
	"debt_forgiven",
	"debt_unpaid",
	"debt_overflow",
	"leverage_overflow",
	"units_pinned",
	"cards_recovered",
	"cards_entered_graveyard",
	"graveyard_triggers_resolved",
	"cards_reclaimed",
	"cards_exiled",
	"cards_blinked",
	"cards_returned_from_exile",
	"tokens_exiled",
	"exile_on_death_granted",
]


static func new_counters() -> Dictionary:
	var counters := {}
	for key in COUNTER_KEYS:
		counters[key] = 0
	return counters


static func summarize(engine) -> Dictionary:
	var card_stats_by_seat: Dictionary = {}
	var ability_stats_by_seat: Dictionary = {}
	var doctrine_stats_by_seat: Dictionary = {}
	var trigger_counts_by_seat: Dictionary = {}
	var counters: Dictionary = new_counters()
	var counters_by_seat: Dictionary = {}
	var seat_telemetry: Dictionary = {}
	var actions_by_type: Dictionary = {}
	var prompts_by_kind: Dictionary = {}
	var decisions_by_kind: Dictionary = {}
	var first_elimination_round := -1

	var events: Array = engine.event_log if engine.event_log is Array else []
	var state = TelemetryTrackerScript._engine_state(engine)
	var player_count := TelemetryTrackerScript._infer_player_count(state, events)
	var created_token_ids := TelemetryTrackerScript._created_token_ids(events)
	var card_kinds := TelemetryTrackerScript._card_kinds(state)
	var board: Dictionary = TelemetryTrackerScript._initial_board(state, created_token_ids)
	var board_peak := {"total": 0, "by_seat": {}}
	TelemetryTrackerScript._update_board_peak(board, board_peak)

	var current_turn := 0
	var current_seat := -1
	var current_has_attack := false
	var own_turn_counts := {}
	var board_units_by_turn_start := {}
	var board_unit_histogram := {}

	for raw_event in events:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		var etype := str(ev.get("type", ""))
		var payload: Dictionary = ev.get("payload", {}) if ev.get("payload", {}) is Dictionary else {}
		var actor := int(ev.get("actor", -1))
		var event_turn := int(ev.get("turn_number", current_turn))
		if (
			etype
			in [
				"trigger_order_pending",
				"operation_trigger_pending",
				"ability_trigger_pending",
				"blocks_window_opened",
				"decision_requested",
				"pending_decision",
			]
		):
			var prompt_kind := TelemetryTrackerScript._pending_decision_kind(etype, payload)
			var prompt_seat := TelemetryTrackerScript._ensure_seat_telemetry(seat_telemetry, actor)
			prompt_seat["prompts"] = int(prompt_seat.get("prompts", 0)) + 1
			TelemetryTrackerScript._seat_map_inc_raw(prompt_seat, "prompts_by_kind", prompt_kind, 1)
			prompts_by_kind[prompt_kind] = int(prompts_by_kind.get(prompt_kind, 0)) + 1
			if TelemetryTrackerScript._is_hidden_info_payload(payload):
				prompt_seat["hidden_info_decisions"] = int(prompt_seat.get("hidden_info_decisions", 0)) + 1
			continue
		match etype:
			"card_drawn":
				_count(counters, counters_by_seat, actor, "draws")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "drawn")
			"unit_deployed":
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "played")
				var unit_via := str(payload.get("via", ""))
				if unit_via == "":
					TelemetryTrackerScript._seat_inc(seat_telemetry, actor, "units_deployed")
				var deployed_iid := TelemetryTrackerScript._payload_instance_id(payload, "instance_id")
				if deployed_iid != "":
					TelemetryTrackerScript._board_add_tracked(board, actor, deployed_iid)
					TelemetryTrackerScript._update_board_peak(board, board_peak)
			"infrastructure_deployed":
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "played")
			"directive_played":
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "played")
			"operation_set":
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "played")
			"leader_deployed":
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "played")
			"card_played":
				var played_type := str(payload.get("card_type", payload.get("kind", "")))
				if played_type == "":
					played_type = "unknown"
				TelemetryTrackerScript._seat_map_inc(seat_telemetry, actor, "cards_played_by_type", played_type)
			"unit_processed":
				_count(counters, counters_by_seat, actor, "processed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "processed")
				TelemetryTrackerScript._seat_inc(seat_telemetry, actor, "processed_count")
			"unit_destroyed":
				_count(counters, counters_by_seat, actor, "units_destroyed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "destroyed")
				TelemetryTrackerScript._board_remove(
					board,
					int(payload.get("controller_seat", actor)),
					TelemetryTrackerScript._payload_instance_id(payload, "instance_id"),
					str(payload.get("card_id", "")),
					bool(payload.get("token", false))
				)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"permanent_destroyed":
				_count(counters, counters_by_seat, actor, "permanents_destroyed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "destroyed")
				TelemetryTrackerScript._board_remove(
					board,
					int(payload.get("controller_seat", actor)),
					TelemetryTrackerScript._payload_instance_id(payload, "instance_id"),
					str(payload.get("card_id", "")),
					bool(payload.get("token", false))
				)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"unit_sacrificed":
				_count(counters, counters_by_seat, actor, "units_sacrificed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "sacrificed")
				TelemetryTrackerScript._board_remove(
					board,
					int(payload.get("controller_seat", actor)),
					TelemetryTrackerScript._payload_instance_id(payload, "instance_id"),
					str(payload.get("card_id", "")),
					bool(payload.get("token", false))
				)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"permanent_sacrificed":
				_count(counters, counters_by_seat, actor, "permanents_sacrificed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "sacrificed")
				TelemetryTrackerScript._board_remove(
					board,
					int(payload.get("controller_seat", actor)),
					TelemetryTrackerScript._payload_instance_id(payload, "instance_id"),
					str(payload.get("card_id", "")),
					bool(payload.get("token", false))
				)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"leader_left_battlefield":
				var reason := str(payload.get("reason", ""))
				if reason == "destroyed" or reason == "sacrificed":
					_count(counters, counters_by_seat, actor, "leaders_left_battlefield")
					if reason == "sacrificed":
						_count(counters, counters_by_seat, actor, "leaders_sacrificed")
						_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "sacrificed")
					else:
						_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "destroyed")
				TelemetryTrackerScript._board_remove(
					board,
					actor,
					TelemetryTrackerScript._payload_instance_id(payload, "instance_id"),
					str(payload.get("card_id", "")),
					false
				)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"token_removed":
				TelemetryTrackerScript._board_remove(
					board,
					-1,
					TelemetryTrackerScript._payload_instance_id(payload, "target_instance_id"),
					str(payload.get("card_id", "")),
					true
				)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"card_exiled":
				var exile_reason := str(payload.get("reason", ""))
				if bool(payload.get("token", false)):
					_count(counters, counters_by_seat, actor, "tokens_exiled")
				elif exile_reason == "blink":
					_count(counters, counters_by_seat, actor, "cards_blinked")
				else:
					_count(counters, counters_by_seat, actor, "cards_exiled")
					_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "exiled")
				if str(payload.get("from_zone", "")) == "battlefield":
					TelemetryTrackerScript._board_remove(
						board,
						int(payload.get("owner_seat", actor)),
						TelemetryTrackerScript._payload_instance_id(payload, "instance_id"),
						str(payload.get("card_id", "")),
						bool(payload.get("token", false))
					)
					TelemetryTrackerScript._update_board_peak(board, board_peak)
			"card_returned_from_exile":
				_count(counters, counters_by_seat, actor, "cards_returned_from_exile")
				var return_iid := TelemetryTrackerScript._payload_instance_id(payload, "instance_id")
				if str(payload.get("to_zone", "")) == "battlefield":
					var return_seat := int(payload.get("owner_seat", actor))
					var return_kind := str(card_kinds.get(return_iid, "unit"))
					if return_kind == "unit" and return_iid != "":
						TelemetryTrackerScript._board_add_tracked(board, return_seat, return_iid)
				elif return_iid != "":
					TelemetryTrackerScript._board_remove(
						board, int(payload.get("owner_seat", actor)), return_iid, "", false
					)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"card_reclaimed":
				_count(counters, counters_by_seat, actor, "cards_reclaimed")
				if str(payload.get("destination", "")) == "battlefield":
					var reclaimed_iid := TelemetryTrackerScript._payload_instance_id(payload, "instance_id")
					var reclaimed_kind := str(card_kinds.get(reclaimed_iid, "unit"))
					if reclaimed_iid != "" and reclaimed_kind == "unit":
						TelemetryTrackerScript._board_add_tracked(
							board, int(payload.get("owner_seat", actor)), reclaimed_iid
						)
						TelemetryTrackerScript._update_board_peak(board, board_peak)
			"permanent_returned_to_hand":
				TelemetryTrackerScript._board_remove(
					board,
					-1,
					TelemetryTrackerScript._payload_instance_id(payload, "target_instance_id"),
					str(payload.get("card_id", "")),
					false
				)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"exile_on_death_granted":
				_count(counters, counters_by_seat, actor, "exile_on_death_granted")
			"attackers_declared":
				_count(counters, counters_by_seat, actor, "attackers_declared")
				var declarations = payload.get("declarations", [])
				if declarations is Array:
					var declared_count := (declarations as Array).size()
					_count(counters, counters_by_seat, actor, "attacker_count", declared_count)
					if declared_count > 0:
						current_has_attack = true
			"blockers_assigned":
				var assignments = payload.get("assignments", [])
				if assignments is Array:
					_count(counters, counters_by_seat, actor, "blockers_assigned", (assignments as Array).size())
			"damage_dealt":
				var damage_amount := int(payload.get("amount", payload.get("damage", 0)))
				var damage_kind := str(payload.get("kind", "effect"))
				var target_kind := str(payload.get("target_kind", ""))
				if target_kind == "":
					target_kind = (
						"player" if payload.has("target_seat") and not payload.has("target_instance_id") else "card"
					)
				if target_kind == "player":
					_count(counters, counters_by_seat, actor, "damage_to_players", damage_amount)
					if damage_kind == "combat":
						TelemetryTrackerScript._seat_inc(
							seat_telemetry, actor, "combat_damage_to_player", damage_amount
						)
					else:
						TelemetryTrackerScript._seat_inc(
							seat_telemetry, actor, "effect_damage_to_player", damage_amount
						)
				else:
					_count(counters, counters_by_seat, actor, "damage_to_units", damage_amount)
			"life_gained":
				_count(counters, counters_by_seat, actor, "life_gained", int(payload.get("amount", 0)))
			"life_lost":
				var lost_amount := int(payload.get("amount", 0))
				_count(counters, counters_by_seat, actor, "life_lost", lost_amount)
				var lost_seat := int(payload.get("seat", actor))
				var lost_cause := str(payload.get("cause", ""))
				if lost_cause == "":
					lost_cause = "effect"
				TelemetryTrackerScript._seat_inc(seat_telemetry, lost_seat, "life_lost", lost_amount)
				TelemetryTrackerScript._seat_map_inc(
					seat_telemetry, lost_seat, "life_lost_by_cause", lost_cause, lost_amount
				)
			"token_created":
				var token_count := int(payload.get("count", 0))
				_count(counters, counters_by_seat, actor, "tokens_created", token_count)
				TelemetryTrackerScript._seat_inc(seat_telemetry, actor, "tokens_created", token_count)
				var token_ids = payload.get("instance_ids", [])
				if token_ids is Array:
					for raw_token_id in token_ids:
						TelemetryTrackerScript._board_add_tracked(board, actor, str(int(raw_token_id)))
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"shield_gained":
				_count(counters, counters_by_seat, actor, "shield_gained", int(payload.get("amount", 0)))
			"shield_absorbed":
				# Attribute absorbed damage to the shielded victim, not the source.
				var shielded_seat := int(payload.get("target_seat", actor))
				_count(counters, counters_by_seat, shielded_seat, "shield_absorbed", int(payload.get("amount", 0)))
			"ward_absorbed":
				var ward_seat := int(payload.get("target_seat", payload.get("seat", actor)))
				var ward_amount := int(payload.get("amount", 0))
				_count(counters, counters_by_seat, ward_seat, "ward_absorbed", ward_amount)
				if str(payload.get("resource", "")) == "shield":
					_count(counters, counters_by_seat, ward_seat, "shield_absorbed", ward_amount)
			"ward_expired":
				var expired_seat := int(payload.get("seat", payload.get("target_seat", actor)))
				_count(counters, counters_by_seat, expired_seat, "ward_expired", int(payload.get("amount", 0)))
			"debt_added":
				var debt_target := int(payload.get("target_seat", payload.get("seat", actor)))
				_count(counters, counters_by_seat, debt_target, "debt_added", int(payload.get("amount", 0)))
			"debt_paid":
				var paid_seat := int(payload.get("target_seat", payload.get("seat", actor)))
				_count(
					counters,
					counters_by_seat,
					paid_seat,
					"debt_paid",
					int(payload.get("paid", payload.get("amount", 0)))
				)
			"debt_unpaid":
				var unpaid_seat := int(payload.get("target_seat", payload.get("seat", actor)))
				var unpaid_amount := int(payload.get("unpaid", payload.get("amount", 0)))
				if (
					str(payload.get("reason", "")) == "legacy_forgiven"
					or str(payload.get("cause", "")) == "legacy_forgiven"
				):
					_count(counters, counters_by_seat, unpaid_seat, "debt_forgiven", unpaid_amount)
				else:
					_count(counters, counters_by_seat, unpaid_seat, "debt_unpaid", unpaid_amount)
			"debt_overflow":
				var debt_overflow_seat := int(payload.get("seat", payload.get("target_seat", actor)))
				_count(counters, counters_by_seat, debt_overflow_seat, "debt_overflow", int(payload.get("amount", 0)))
			"leverage_overflow":
				var leverage_overflow_seat := int(payload.get("seat", payload.get("target_seat", actor)))
				_count(
					counters,
					counters_by_seat,
					leverage_overflow_seat,
					"leverage_overflow",
					int(payload.get("amount", 0))
				)
			"debt_collected":
				_count(counters, counters_by_seat, actor, "debt_paid", int(payload.get("paid", 0)))
				_count(counters, counters_by_seat, actor, "debt_forgiven", int(payload.get("unpaid", 0)))
			"status_added":
				if str(payload.get("status_id", "")) == "pinned":
					_count(counters, counters_by_seat, actor, "units_pinned")
			"card_recovered":
				_count(counters, counters_by_seat, actor, "cards_recovered")
			"card_entered_graveyard":
				_count(counters, counters_by_seat, actor, "cards_entered_graveyard")
			"resource_capacity_gained":
				var gained := int(payload.get("amount", 0))
				_count(counters, counters_by_seat, actor, "capacity_gained", gained)
				if str(payload.get("faction", "")) == "generic":
					_count(counters, counters_by_seat, actor, "generic_capacity_gained", gained)
				if str(payload.get("source_kind", payload.get("source", ""))) == "initiative":
					TelemetryTrackerScript._seat_inc(seat_telemetry, actor, "second_player_bonus_spent", gained)
			"resource_capacity_lost":
				_count(counters, counters_by_seat, actor, "capacity_lost", int(payload.get("amount", 0)))
			"card_discarded":
				var discard_seat := int(payload.get("seat", actor))
				_card_add(card_stats_by_seat, discard_seat, str(payload.get("card_id", "")), "discarded")
			"operation_resolved":
				_count(counters, counters_by_seat, actor, "operations_resolved")
				_count(counters, counters_by_seat, actor, "triggers_resolved")
				TelemetryTrackerScript._seat_inc(seat_telemetry, actor, "triggers_fired")
				_trigger_count(trigger_counts_by_seat, actor, str(payload.get("trigger", "")))
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "triggers_resolved")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "operations_resolved")
			"operation_consumed":
				_count(counters, counters_by_seat, actor, "operations_consumed")
			"ability_activated":
				_count(counters, counters_by_seat, actor, "abilities_activated")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "abilities_activated")
				_ability_add(ability_stats_by_seat, actor, payload, "activated")
			"ability_trigger_resolved":
				_count(counters, counters_by_seat, actor, "triggers_resolved")
				TelemetryTrackerScript._seat_inc(seat_telemetry, actor, "triggers_fired")
				if str(payload.get("source_zone", "")) == "graveyard":
					_count(counters, counters_by_seat, actor, "graveyard_triggers_resolved")
				_trigger_count(trigger_counts_by_seat, actor, str(payload.get("trigger", "")))
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "triggers_resolved")
				_ability_add(ability_stats_by_seat, actor, payload, "triggered")
			"doctrine_activated":
				_count(counters, counters_by_seat, actor, "doctrines_activated")
				var doctrine_id := str(payload.get("doctrine_id", ""))
				if doctrine_id != "" and actor >= 0:
					var seat_docs: Dictionary = _seat_bucket(doctrine_stats_by_seat, actor)
					seat_docs[doctrine_id] = int(seat_docs.get(doctrine_id, 0)) + 1
			"player_eliminated":
				var elim_seat := int(payload.get("seat", actor))
				_count(counters, counters_by_seat, elim_seat, "eliminations")
				var elim_reason := str(payload.get("reason", ""))
				if elim_reason == "life_zero":
					_count(counters, counters_by_seat, elim_seat, "eliminations_life_zero")
				elif elim_reason == "empty_deck":
					_count(counters, counters_by_seat, elim_seat, "eliminations_empty_deck")
				elif elim_reason == "empty_deck_draw":
					_count(counters, counters_by_seat, elim_seat, "eliminations_empty_deck_draw")
				else:
					_count(counters, counters_by_seat, elim_seat, "eliminations_other")
				if first_elimination_round < 0:
					first_elimination_round = TelemetryTrackerScript._round_for_turn(event_turn, player_count)
				TelemetryTrackerScript._board_clear_seat(board, elim_seat)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"player_conceded":
				_count(counters, counters_by_seat, actor, "eliminations")
				_count(counters, counters_by_seat, actor, "eliminations_concede")
			"action_accepted":
				var accepted_type := str(payload.get("type", ""))
				if accepted_type != "":
					var action_seat := TelemetryTrackerScript._ensure_seat_telemetry(seat_telemetry, actor)
					action_seat["actions_taken"] = int(action_seat.get("actions_taken", 0)) + 1
					actions_by_type[accepted_type] = int(actions_by_type.get(accepted_type, 0)) + 1
					var decision_kind := TelemetryTrackerScript._decision_kind_for_action(accepted_type, payload)
					if decision_kind != "":
						action_seat["decisions"] = int(action_seat.get("decisions", 0)) + 1
						decisions_by_kind[decision_kind] = int(decisions_by_kind.get(decision_kind, 0)) + 1
						if TelemetryTrackerScript._is_hidden_info_payload(payload):
							action_seat["hidden_info_decisions"] = int(action_seat.get("hidden_info_decisions", 0)) + 1
			"start_phase_began":
				TelemetryTrackerScript._finalize_active_turn(
					seat_telemetry, current_seat, current_turn, current_has_attack
				)
				var next_turn := int(payload.get("turn_number", event_turn))
				var next_seat := int(payload.get("active_seat", actor))
				current_turn = next_turn
				current_seat = next_seat
				current_has_attack = false
				var active_seat_tel := TelemetryTrackerScript._ensure_seat_telemetry(seat_telemetry, next_seat)
				active_seat_tel["turns_taken"] = int(active_seat_tel.get("turns_taken", 0)) + 1
				if current_turn > 4:
					active_seat_tel["turns_after_turn4"] = int(active_seat_tel.get("turns_after_turn4", 0)) + 1
				own_turn_counts[str(next_seat)] = int(own_turn_counts.get(str(next_seat), 0)) + 1
				var total_units := TelemetryTrackerScript._board_total(board)
				board_units_by_turn_start[str(current_turn)] = total_units
				board_unit_histogram[str(total_units)] = int(board_unit_histogram.get(str(total_units), 0)) + 1
				if int(own_turn_counts[str(next_seat)]) == 5:
					active_seat_tel["units_on_battlefield_at_turn5"] = TelemetryTrackerScript._board_seat_count(
						board, next_seat
					)
				TelemetryTrackerScript._update_board_peak(board, board_peak)
			"second_player_bonus_spent":
				var bonus_seat := int(payload.get("seat", actor))
				var bonus_amount := int(payload.get("amount", 1))
				TelemetryTrackerScript._seat_inc(seat_telemetry, bonus_seat, "second_player_bonus_spent", bonus_amount)
			_:
				pass
	TelemetryTrackerScript._finalize_active_turn(seat_telemetry, current_seat, current_turn, current_has_attack)
	TelemetryTrackerScript._assign_peak_board(seat_telemetry, board_peak, player_count)
	seat_telemetry = TelemetryTrackerScript._normalize_seat_telemetry(seat_telemetry)
	var game_telemetry := TelemetryTrackerScript._build_game_telemetry(
		seat_telemetry,
		actions_by_type,
		prompts_by_kind,
		decisions_by_kind,
		first_elimination_round,
		board_units_by_turn_start,
		board_unit_histogram,
		int(board_peak.get("total", 0))
	)
	return {
		"card_stats_by_seat": card_stats_by_seat,
		"ability_stats_by_seat": ability_stats_by_seat,
		"doctrine_stats_by_seat": doctrine_stats_by_seat,
		"trigger_counts_by_seat": trigger_counts_by_seat,
		"counters": counters,
		"counters_by_seat": counters_by_seat,
		"seat_telemetry": seat_telemetry,
		"game_telemetry": game_telemetry,
	}


static func empty_card_stats() -> Dictionary:
	var entry := {"id": ""}
	for field in CARD_FIELDS:
		entry[field] = 0
	return entry


static func empty_ability_stats(card_id: String, ability_index: int) -> Dictionary:
	return {
		"card_id": card_id,
		"ability_index": ability_index,
		"activations": 0,
		"triggers_resolved": 0,
	}


static func _count(counters: Dictionary, counters_by_seat: Dictionary, seat: int, key: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	counters[key] = int(counters.get(key, 0)) + amount
	if seat < 0:
		return
	var seat_key := str(seat)
	if not counters_by_seat.has(seat_key):
		counters_by_seat[seat_key] = new_counters()
	var sc: Dictionary = counters_by_seat[seat_key]
	sc[key] = int(sc.get(key, 0)) + amount


static func _seat_bucket(by_seat: Dictionary, seat: int) -> Dictionary:
	var seat_key := str(seat)
	if not by_seat.has(seat_key):
		by_seat[seat_key] = {}
	return by_seat[seat_key]


static func _card_add(card_stats_by_seat: Dictionary, seat: int, card_id: String, field: String) -> void:
	if card_id == "" or seat < 0:
		return
	var seat_cards: Dictionary = _seat_bucket(card_stats_by_seat, seat)
	if not seat_cards.has(card_id):
		var entry := empty_card_stats()
		entry["id"] = card_id
		seat_cards[card_id] = entry
	var card_entry: Dictionary = seat_cards[card_id]
	card_entry[field] = int(card_entry.get(field, 0)) + 1


static func _ability_add(ability_stats_by_seat: Dictionary, seat: int, payload: Dictionary, kind: String) -> void:
	if seat < 0:
		return
	var card_id := str(payload.get("card_id", ""))
	var ability_index := int(payload.get("ability_index", -1))
	if card_id == "" and ability_index < 0:
		return
	var seat_abilities: Dictionary = _seat_bucket(ability_stats_by_seat, seat)
	var key := "%s#%d" % [card_id, ability_index]
	if not seat_abilities.has(key):
		seat_abilities[key] = empty_ability_stats(card_id, ability_index)
	var entry: Dictionary = seat_abilities[key]
	if kind == "activated":
		entry["activations"] = int(entry.get("activations", 0)) + 1
	else:
		entry["triggers_resolved"] = int(entry.get("triggers_resolved", 0)) + 1


static func _trigger_count(trigger_counts_by_seat: Dictionary, seat: int, trigger: String) -> void:
	if trigger == "" or seat < 0:
		return
	var seat_triggers: Dictionary = _seat_bucket(trigger_counts_by_seat, seat)
	seat_triggers[trigger] = int(seat_triggers.get(trigger, 0)) + 1


static func player_roles(engine) -> Array:
	var roles: Array = []
	for raw_player in engine.state.players:
		if not (raw_player is Dictionary):
			continue
		var player: Dictionary = raw_player
		var seat := int(player.get("seat", -1))
		var leader_id := int(player.get("leader", {}).get("instance_id", -1))
		var leader_card: Dictionary = engine.state.card_instances.get(str(leader_id), {})
		if leader_card.is_empty():
			# Elimination clears zones/leader.instance_id; recover the owner's leader
			# card so post-match telemetry still attributes eliminated seats.
			for raw_card in engine.state.card_instances.values():
				if (
					raw_card is Dictionary
					and str((raw_card as Dictionary).get("kind", "")) == "leader"
					and int((raw_card as Dictionary).get("owner_seat", -1)) == seat
				):
					leader_card = raw_card
					break
		(
			roles
			. append(
				{
					"seat": seat,
					"team": str(player.get("team", "")),
					"name": str(player.get("name", "")),
					"faction": str(player.get("primary_faction", "")),
					"secondary_faction": str(player.get("secondary_faction", "")),
					"leader": str(leader_card.get("card_id", "")),
					"doctrine": str(player.get("doctrine", {}).get("id", "")),
				}
			)
		)
	return roles
