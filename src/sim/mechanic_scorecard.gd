class_name MechanicScorecard
extends RefCounted
## Deterministic anti-stall / decision-density scorecard and mechanic-fire telemetry (WP0.2).
## Reads only completed-match public telemetry/events (no hidden information) and returns
## serializable dictionaries. Advisory thresholds mirror core-mechanics-critique / roadmap;
## they are never hard live CI gates.

const BalanceRecordsScript = preload("res://src/sim/balance_records.gd")
const EventContextScript = preload("res://src/core/event_context.gd")

const SCORECARD_SCHEMA := "mechanic-scorecard/v1"
const THRESHOLDS := {
	"stalled_turn_share": {"pass_lte": 0.20, "screen_gt": 0.35},
	"turns_mean": {"pass_min": 10.0, "pass_max": 16.0, "screen_gt": 18.0},
	"deck_out_share": {"pass_lte": 0.05},
	"prompt_rate_per_player_turn": {"pass_lte": 1.5, "screen_gt": 3.0},
	"legal_options_max": {"screen_gt": 20},
	"mechanic_fire_rate": {"warn_below": 0.5},
}
const NON_TRIGGERABLE_LAUNCH_EVENTS: Array[String] = [
	"card_revealed",
	"deck_shuffled",
	"debt_overflow",
	"leverage_overflow",
	"operation_resolved",
	"player_eliminated",
	"game_ended",
	"decision_requested",
	"decision_resolved",
]
const UNIT_DESTROYED_EVENTS: Array[String] = [
	"unit_destroyed",
	"permanent_destroyed",
	"leader_destroyed",
	"unit_sacrificed",
	"permanent_sacrificed",
	"leader_sacrificed",
]


static func thresholds() -> Dictionary:
	return THRESHOLDS.duplicate(true)


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


static func _ratio(numerator: float, denominator: float) -> float:
	if denominator <= 0.0:
		return 0.0
	return numerator / denominator


static func _add_map_value(dest: Dictionary, key: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	var map_key := key if key != "" else "unknown"
	dest[map_key] = int(dest.get(map_key, 0)) + amount


static func _merge_count_maps(dest: Dictionary, source: Variant) -> void:
	if not (source is Dictionary):
		return
	for raw_key in (source as Dictionary).keys():
		_add_map_value(dest, str(raw_key), int((source as Dictionary)[raw_key]))


static func _sorted_int_map(source: Dictionary) -> Dictionary:
	var keys: Array = source.keys()
	keys.sort()
	var out := {}
	for raw_key in keys:
		out[str(raw_key)] = int(source[raw_key])
	return out


static func _sorted_float_map(source: Dictionary) -> Dictionary:
	var keys: Array = source.keys()
	keys.sort()
	var out := {}
	for raw_key in keys:
		var value = source[raw_key]
		if value is Dictionary:
			out[str(raw_key)] = _as_dict(value)
		else:
			out[str(raw_key)] = float(value)
	return out


static func _stats(values: Array) -> Dictionary:
	var stats := BalanceRecordsScript.distribution_stats(values)
	return {
		"count": int(stats.get("count", 0)),
		"mean": float(stats.get("mean", 0.0)),
		"median": float(stats.get("median", 0.0)),
		"p90": float(stats.get("p90", 0.0)),
		"min": float(stats.get("min", 0.0)),
		"max": float(stats.get("max", 0.0)),
		"histogram": _as_dict(stats.get("histogram", {})),
	}


static func _triggerable_event_set() -> Dictionary:
	var out := {}
	for event_name in EventContextScript.LAUNCH_EVENTS:
		if not NON_TRIGGERABLE_LAUNCH_EVENTS.has(str(event_name)):
			out[str(event_name)] = true
	return out


static func from_match_result(result: Dictionary, context: Dictionary = {}) -> Dictionary:
	## Build one deterministic per-game scorecard record from a BatchRunner result
	## (requires telemetry: true; option_telemetry/include_event_log enrich the rest).
	var telemetry := _as_dict(result.get("telemetry", {}))
	var game := _as_dict(telemetry.get("game_telemetry", {}))
	var counters := _as_dict(telemetry.get("counters", {}))
	var events := _as_array(result.get("events", []))
	var roles := _as_array(result.get("roles", []))
	var seat_count := roles.size()
	if seat_count <= 0:
		seat_count = _as_array(result.get("seats", [])).size()
	if seat_count <= 0:
		seat_count = 2
	var turns := int(result.get("turn_number", 0))
	var player_turns := int(game.get("player_turns", turns))
	var actions := int(result.get("actions", int(game.get("actions_taken", 0))))
	var units_deployed := int(game.get("units_deployed", 0))
	var processed := int(game.get("processed_count", 0))
	var prompts := int(game.get("prompts", 0))
	var decisions := int(game.get("decisions", 0))
	var combat_damage := int(game.get("combat_damage_to_player", 0))
	var effect_damage := int(game.get("effect_damage_to_player", 0))
	var life_lost := int(game.get("life_lost", 0))
	var damage_total := combat_damage + effect_damage + life_lost
	var tokens_created := int(game.get("tokens_created", 0))
	var option_raw := _as_dict(result.get("option_telemetry", {}))
	var decision_points := int(option_raw.get("decision_points", 0))
	var legal_total := int(option_raw.get("legal_actions_total", 0))
	var dev_turns := int(option_raw.get("development_turns", 0))
	var dev_ge2 := int(option_raw.get("development_turns_ge2_distinct", 0))
	var dev_options_total := int(option_raw.get("development_options_total", 0))
	var turn5_raw := _as_dict(game.get("units_on_battlefield_at_turn5", {}))
	var turn5_values: Array = []
	for raw_seat_key in turn5_raw.keys():
		var value := int(turn5_raw[raw_seat_key])
		if value >= 0:
			turn5_values.append(value)
	var turn5_mean := 0.0
	if not turn5_values.is_empty():
		var turn5_sum := 0
		for value2 in turn5_values:
			turn5_sum += int(value2)
		turn5_mean = float(turn5_sum) / float(turn5_values.size())
	var block_stats := _analyze_blocks(events)
	var fire := _analyze_mechanic_fire(events, context)
	return {
		"schema": SCORECARD_SCHEMA,
		"ok": bool(result.get("ok", false)),
		"seed": int(result.get("seed", -1)),
		"bot": str(result.get("bot", context.get("bot", ""))),
		"first_player_seat": int(result.get("first_player_seat", 0)),
		"winner_seat": int(result.get("winner_seat", -1)),
		"is_draw": bool(result.get("is_draw", false)),
		"end_reason": str(result.get("end_reason", "")),
		"seat_end_reasons": _as_dict(result.get("seat_end_reasons", {})),
		"deck_out": bool(result.get("deck_out", false)),
		"seats": seat_count,
		"turns": turns,
		"player_turns": player_turns,
		"actions": actions,
		"actions_per_player_turn": _ratio(float(actions), float(player_turns)),
		"units_deployed": units_deployed,
		"units_deployed_per_player_game": _ratio(float(units_deployed), float(seat_count)),
		"processed_count": processed,
		"processed_per_own_turn": _ratio(float(processed), float(player_turns)),
		"prompts": prompts,
		"prompts_per_player_turn": _ratio(float(prompts), float(player_turns)),
		"decisions": decisions,
		"decisions_per_player_turn": _ratio(float(decisions), float(player_turns)),
		"prompts_by_kind": _as_dict(game.get("prompts_by_kind", {})),
		"decisions_by_kind": _as_dict(game.get("decisions_by_kind", {})),
		"turns_after_turn4": int(game.get("turns_after_turn4", 0)),
		"stalled_turns": int(game.get("stalled_turns", 0)),
		"stalled_turn_share": float(game.get("stalled_turn_share", 0.0)),
		"turns_without_attack": int(game.get("turns_without_attack", 0)),
		"turns_without_attack_share": float(game.get("turns_without_attack_share", 0.0)),
		"attacks_declared": int(counters.get("attackers_declared", 0)),
		"attackers_declared": int(counters.get("attacker_count", 0)),
		"blocks_assigned": int(counters.get("blockers_assigned", 0)),
		"combat_damage_to_player": combat_damage,
		"effect_damage_to_player": effect_damage,
		"life_lost": life_lost,
		"player_damage_total": damage_total,
		"combat_damage_share": _ratio(float(combat_damage), float(damage_total)),
		"effect_damage_share": _ratio(float(effect_damage), float(damage_total)),
		"life_loss_share": _ratio(float(life_lost), float(damage_total)),
		"life_lost_by_cause": _as_dict(game.get("life_lost_by_cause", {})),
		"tokens_created": tokens_created,
		"tokens_per_player_game": _ratio(float(tokens_created), float(seat_count)),
		"peak_board_units": int(game.get("peak_board_units", 0)),
		"units_on_battlefield_at_turn5_mean": turn5_mean,
		"board_units_by_turn_start": _as_dict(game.get("board_units_by_turn_start", {})),
		"board_unit_histogram": _as_dict(game.get("board_unit_histogram", {})),
		"first_elimination_round": int(game.get("first_elimination_round", -1)),
		"second_player_bonus_spent": int(game.get("second_player_bonus_spent", 0)),
		"hidden_info_decisions": int(game.get("hidden_info_decisions", 0)),
		"block_stats": block_stats,
		"option_telemetry_present": not option_raw.is_empty(),
		"option_telemetry":
		{
			"decision_points": decision_points,
			"legal_actions_total": legal_total,
			"legal_actions_mean": _ratio(float(legal_total), float(decision_points)),
			"legal_actions_max": int(option_raw.get("legal_actions_max", 0)),
			"legal_actions_histogram": _as_dict(option_raw.get("legal_actions_histogram", {})),
			"by_phase": _as_dict(option_raw.get("by_phase", {})),
			"development_turns": dev_turns,
			"development_turns_ge2_distinct": dev_ge2,
			"development_turns_ge2_share": _ratio(float(dev_ge2), float(dev_turns)),
			"development_options_total": dev_options_total,
			"development_options_mean": _ratio(float(dev_options_total), float(dev_turns)),
			"development_options_max": int(option_raw.get("development_options_max", 0)),
			"development_options_histogram": _as_dict(option_raw.get("development_options_histogram", {})),
			"development_distinct_types_histogram":
			_as_dict(option_raw.get("development_distinct_types_histogram", {})),
		},
		"mechanic_fire": fire,
	}


static func _analyze_blocks(events: Array) -> Dictionary:
	var pairs: Dictionary = {}
	var destroyed: Dictionary = {}
	var leaked: Dictionary = {}
	var leaked_blocks := 0
	var buckets := {
		"blocker_died_attacker_survived": 0,
		"both_died": 0,
		"attacker_died_blocker_survived": 0,
		"neither_died": 0,
	}
	for raw_event in events:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		var etype := str(ev.get("type", ""))
		var payload := _as_dict(ev.get("payload", {}))
		if etype == "attackers_declared":
			pairs.clear()
			destroyed.clear()
			leaked.clear()
		elif etype == "blockers_assigned":
			for raw_assignment in _as_array(payload.get("assignments", [])):
				var assignment := _as_dict(raw_assignment)
				var attacker_id := int(assignment.get("attacker_instance_id", -1))
				var blocker_id := int(assignment.get("blocker_instance_id", -1))
				if attacker_id >= 0 and blocker_id >= 0:
					pairs["%d:%d" % [attacker_id, blocker_id]] = {
						"attacker": attacker_id,
						"blocker": blocker_id,
					}
		elif UNIT_DESTROYED_EVENTS.has(etype):
			var reason := str(payload.get("source_reason", ""))
			if reason == "":
				reason = str(_as_dict(payload.get("context", {})).get("reason", ""))
			if reason == "lethal":
				var destroyed_id := int(payload.get("instance_id", ev.get("subject", -1)))
				if destroyed_id >= 0:
					destroyed[str(destroyed_id)] = true
		elif etype == "damage_dealt":
			if str(payload.get("kind", "")) == "combat":
				var target_kind := str(payload.get("target_kind", ""))
				if target_kind == "player":
					var attacker := int(payload.get("attacker_instance_id", -1))
					if attacker >= 0 and int(payload.get("amount", 0)) > 0:
						leaked[str(attacker)] = true
		elif etype == "combat_resolved":
			var pair_keys: Array = pairs.keys()
			pair_keys.sort()
			for pair_key in pair_keys:
				var pair: Dictionary = pairs[pair_key]
				var attacker_died := destroyed.has(str(int(pair.get("attacker", -1))))
				var blocker_died := destroyed.has(str(int(pair.get("blocker", -1))))
				if leaked.has(str(int(pair.get("attacker", -1)))):
					leaked_blocks += 1
				if blocker_died and attacker_died:
					buckets["both_died"] = int(buckets["both_died"]) + 1
				elif blocker_died:
					buckets["blocker_died_attacker_survived"] = (int(buckets["blocker_died_attacker_survived"]) + 1)
				elif attacker_died:
					buckets["attacker_died_blocker_survived"] = (int(buckets["attacker_died_blocker_survived"]) + 1)
				else:
					buckets["neither_died"] = int(buckets["neither_died"]) + 1
			pairs.clear()
			destroyed.clear()
			leaked.clear()
	var assignments := 0
	for key in buckets.keys():
		assignments += int(buckets[key])
	var chump := int(buckets["blocker_died_attacker_survived"])
	var trades := int(buckets["both_died"])
	var attacker_kills := int(buckets["attacker_died_blocker_survived"])
	var neither := int(buckets["neither_died"])
	return {
		"block_assignments": assignments,
		"chump_blocks": chump,
		"trades": trades,
		"attacker_kills": attacker_kills,
		"blocker_survives_attacker_survives": neither,
		"attacker_leaked_blocks": leaked_blocks,
		"blocked_no_player_damage_blocks": assignments - leaked_blocks,
		"attacker_leaked_share": _ratio(float(leaked_blocks), float(assignments)),
		"chump_block_share": _ratio(float(chump), float(assignments)),
		"blocker_death_share": _ratio(float(chump + trades), float(assignments)),
		"attacker_death_share": _ratio(float(trades + attacker_kills), float(assignments)),
		"buckets": buckets,
	}


static func _analyze_mechanic_fire(events: Array, context: Dictionary) -> Dictionary:
	var out := {
		"activated_by_source": {},
		"triggered_by_source": {},
		"operations_resolved": {},
		"doctrines_activated": {},
		"counter_added": {},
		"counter_removed": {},
		"counter_moved": {},
		"status_added": {},
		"status_removed": {},
		"ops_resolved": {},
		"keywords_fired": {},
		"keywords_played": {},
		"event_counts": {},
		"trigger_events": {},
		"mechanic_fires": {},
	}
	var ability_meta := _as_dict(context.get("ability_meta", {}))
	var mechanics_by_card := _as_dict(context.get("mechanics_by_card", {}))
	var keyword_refs_by_card := _as_dict(context.get("keyword_refs_by_card", {}))
	var triggerable := _triggerable_event_set()
	for raw_event in events:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		var etype := str(ev.get("type", ""))
		var payload := _as_dict(ev.get("payload", {}))
		_add_map_value(out["event_counts"], etype, 1)
		if triggerable.has(etype):
			_add_map_value(out["trigger_events"], etype, 1)
		match etype:
			"ability_activated":
				var activated_card := str(payload.get("card_id", ""))
				var activated_index := int(payload.get("ability_index", 0))
				_add_map_value(out["activated_by_source"], "%s#%d" % [activated_card, activated_index], 1)
				_record_fire(out, mechanics_by_card, ability_meta, activated_card, activated_index)
			"ability_trigger_resolved":
				var triggered_card := str(payload.get("card_id", ""))
				var triggered_index := int(payload.get("ability_index", 0))
				_add_map_value(out["triggered_by_source"], "%s#%d" % [triggered_card, triggered_index], 1)
				_record_fire(out, mechanics_by_card, ability_meta, triggered_card, triggered_index)
			"operation_resolved":
				var operation_card := str(payload.get("card_id", ""))
				_add_map_value(out["operations_resolved"], operation_card, 1)
				_record_fire(out, mechanics_by_card, ability_meta, operation_card, 0)
			"doctrine_activated":
				var doctrine_id := str(payload.get("doctrine_id", ""))
				_add_map_value(out["doctrines_activated"], doctrine_id, 1)
				_record_source_fire(out, mechanics_by_card, doctrine_id)
				var doctrine_meta := _as_dict(ability_meta.get("%s#0" % doctrine_id, {}))
				for op in _as_array(doctrine_meta.get("ops", [])):
					_add_map_value(out["ops_resolved"], str(op), 1)
			"counter_added", "counter_removed", "counter_moved":
				var counter_id := str(payload.get("counter_id", ""))
				if counter_id == "":
					counter_id = str(_as_dict(payload.get("context", {})).get("counter_id", ""))
				var map_key := "counter_added"
				if etype == "counter_removed":
					map_key = "counter_removed"
				elif etype == "counter_moved":
					map_key = "counter_moved"
				_add_map_value(out[map_key], counter_id, maxi(1, int(payload.get("amount", 1))))
			"status_added", "status_removed":
				var status_id := str(payload.get("status_id", ""))
				if status_id == "":
					status_id = str(_as_dict(payload.get("context", {})).get("status_id", ""))
				var status_key := "status_added" if etype == "status_added" else "status_removed"
				_add_map_value(out[status_key], status_id, 1)
			"card_played":
				var played_card := str(payload.get("card_id", ""))
				for raw_keyword in _as_array(keyword_refs_by_card.get(played_card, [])):
					_add_map_value(out["keywords_played"], str(raw_keyword), 1)
				_record_source_fire(out, mechanics_by_card, played_card)
	return out


static func _record_source_fire(out: Dictionary, mechanics_by_card: Dictionary, source_id: String) -> void:
	if source_id == "":
		return
	for raw_tag in _as_array(mechanics_by_card.get(source_id, [])):
		_add_map_value(out["mechanic_fires"], str(raw_tag), 1)


static func _record_fire(
	out: Dictionary, mechanics_by_card: Dictionary, ability_meta: Dictionary, source_id: String, ability_index: int
) -> void:
	var meta_key := "%s#%d" % [source_id, ability_index]
	var meta := _as_dict(ability_meta.get(meta_key, {}))
	if meta.is_empty() and source_id != "":
		meta = _as_dict(ability_meta.get("%s#0" % source_id, {}))
	var keyword_id := str(meta.get("keyword_id", ""))
	if keyword_id != "":
		_add_map_value(out["keywords_fired"], keyword_id, 1)
	for raw_op in _as_array(meta.get("ops", [])):
		_add_map_value(out["ops_resolved"], str(raw_op), 1)
	_record_source_fire(out, mechanics_by_card, source_id)


static func aggregate(records: Array, meta: Dictionary = {}) -> Dictionary:
	## Aggregate per-game scorecard records into one deterministic summary plus advisory flags.
	var games := 0
	var turns_values: Array = []
	var player_turns_values: Array = []
	var actions_values: Array = []
	var total_stalled := 0
	var total_turns_after4 := 0
	var total_without_attack := 0
	var total_player_turns := 0
	var total_prompts := 0
	var total_decisions := 0
	var total_units_deployed := 0
	var total_processed := 0
	var total_tokens := 0
	var total_attacks := 0
	var total_attackers := 0
	var total_blocks := 0
	var total_combat_damage := 0
	var total_effect_damage := 0
	var total_life_lost := 0
	var total_decision_points := 0
	var total_legal_actions := 0
	var peak_legal_actions := 0
	var total_dev_turns := 0
	var total_dev_ge2 := 0
	var total_dev_options := 0
	var peak_dev_options := 0
	var option_games := 0
	var total_seats := 0
	var deck_out_games := 0
	var draw_games := 0
	var end_reasons: Dictionary = {}
	var seat_end_reasons: Dictionary = {}
	var prompts_by_kind: Dictionary = {}
	var decisions_by_kind: Dictionary = {}
	var life_lost_by_cause: Dictionary = {}
	var block_totals := {
		"block_assignments": 0,
		"chump_blocks": 0,
		"trades": 0,
		"attacker_kills": 0,
		"blocker_survives_attacker_survives": 0,
		"attacker_leaked_blocks": 0,
		"blocked_no_player_damage_blocks": 0,
	}
	var block_buckets := {
		"blocker_died_attacker_survived": 0,
		"both_died": 0,
		"attacker_died_blocker_survived": 0,
		"neither_died": 0,
	}
	var peak_board_values: Array = []
	var turn5_values: Array = []
	var first_elimination_values: Array = []
	var board_by_turn: Dictionary = {}
	var legal_options_histogram: Dictionary = {}
	var dev_options_histogram: Dictionary = {}
	var dev_types_histogram: Dictionary = {}
	var fire_merged := {
		"activated_by_source": {},
		"triggered_by_source": {},
		"operations_resolved": {},
		"doctrines_activated": {},
		"counter_added": {},
		"counter_removed": {},
		"counter_moved": {},
		"status_added": {},
		"status_removed": {},
		"ops_resolved": {},
		"keywords_fired": {},
		"keywords_played": {},
		"event_counts": {},
		"trigger_events": {},
		"mechanic_fires": {},
	}
	var tag_fire_totals: Dictionary = {}
	var tag_games_with_fire: Dictionary = {}
	var tag_cards: Dictionary = {}
	var mechanics_by_card := _as_dict(meta.get("mechanics_by_card", {}))
	for raw_source in mechanics_by_card.keys():
		for raw_tag in _as_array(mechanics_by_card[raw_source]):
			var tag := str(raw_tag)
			if not tag_cards.has(tag):
				tag_cards[tag] = []
			(tag_cards[tag] as Array).append(str(raw_source))
	for raw_tag_key in tag_cards.keys():
		(tag_cards[raw_tag_key] as Array).sort()
	for raw_record in records:
		if not (raw_record is Dictionary):
			continue
		var record: Dictionary = raw_record
		if not bool(record.get("ok", false)):
			continue
		games += 1
		turns_values.append(int(record.get("turns", 0)))
		player_turns_values.append(int(record.get("player_turns", 0)))
		actions_values.append(int(record.get("actions", 0)))
		total_seats += maxi(1, int(record.get("seats", 2)))
		total_stalled += int(record.get("stalled_turns", 0))
		total_turns_after4 += int(record.get("turns_after_turn4", 0))
		total_without_attack += int(record.get("turns_without_attack", 0))
		total_player_turns += int(record.get("player_turns", 0))
		total_prompts += int(record.get("prompts", 0))
		total_decisions += int(record.get("decisions", 0))
		total_units_deployed += int(record.get("units_deployed", 0))
		total_processed += int(record.get("processed_count", 0))
		total_tokens += int(record.get("tokens_created", 0))
		total_attacks += int(record.get("attacks_declared", 0))
		total_attackers += int(record.get("attackers_declared", 0))
		total_blocks += int(record.get("blocks_assigned", 0))
		total_combat_damage += int(record.get("combat_damage_to_player", 0))
		total_effect_damage += int(record.get("effect_damage_to_player", 0))
		total_life_lost += int(record.get("life_lost", 0))
		peak_board_values.append(int(record.get("peak_board_units", 0)))
		turn5_values.append(float(record.get("units_on_battlefield_at_turn5_mean", 0.0)))
		var first_elim := int(record.get("first_elimination_round", -1))
		if first_elim >= 0:
			first_elimination_values.append(first_elim)
		if bool(record.get("deck_out", false)):
			deck_out_games += 1
		if bool(record.get("is_draw", false)):
			draw_games += 1
		_add_map_value(end_reasons, str(record.get("end_reason", "")), 1)
		_merge_count_maps(seat_end_reasons, record.get("seat_end_reasons", {}))
		_merge_count_maps(prompts_by_kind, record.get("prompts_by_kind", {}))
		_merge_count_maps(decisions_by_kind, record.get("decisions_by_kind", {}))
		_merge_count_maps(life_lost_by_cause, record.get("life_lost_by_cause", {}))
		var option := _as_dict(record.get("option_telemetry", {}))
		if bool(record.get("option_telemetry_present", false)):
			option_games += 1
			total_decision_points += int(option.get("decision_points", 0))
			total_legal_actions += int(option.get("legal_actions_total", 0))
			peak_legal_actions = maxi(peak_legal_actions, int(option.get("legal_actions_max", 0)))
			total_dev_turns += int(option.get("development_turns", 0))
			total_dev_ge2 += int(option.get("development_turns_ge2_distinct", 0))
			total_dev_options += int(option.get("development_options_total", 0))
			peak_dev_options = maxi(peak_dev_options, int(option.get("development_options_max", 0)))
			_merge_count_maps(legal_options_histogram, option.get("legal_actions_histogram", {}))
			_merge_count_maps(dev_options_histogram, option.get("development_options_histogram", {}))
			_merge_count_maps(dev_types_histogram, option.get("development_distinct_types_histogram", {}))
		var board_turns := _as_dict(record.get("board_units_by_turn_start", {}))
		for raw_turn_key in board_turns.keys():
			var turn_key := str(raw_turn_key)
			if not board_by_turn.has(turn_key):
				board_by_turn[turn_key] = []
			(board_by_turn[turn_key] as Array).append(int(board_turns[raw_turn_key]))
		var blocks := _as_dict(record.get("block_stats", {}))
		for key in block_totals.keys():
			block_totals[key] = int(block_totals.get(key, 0)) + int(blocks.get(key, 0))
		_merge_count_maps(block_buckets, blocks.get("buckets", {}))
		var fire := _as_dict(record.get("mechanic_fire", {}))
		for map_key in fire_merged.keys():
			_merge_count_maps(fire_merged[map_key], fire.get(map_key, {}))
		var record_tag_fires := _as_dict(fire.get("mechanic_fires", {}))
		for raw_tag2 in record_tag_fires.keys():
			var tag2 := str(raw_tag2)
			var count := int(record_tag_fires[raw_tag2])
			tag_fire_totals[tag2] = int(tag_fire_totals.get(tag2, 0)) + count
			if count > 0:
				tag_games_with_fire[tag2] = int(tag_games_with_fire.get(tag2, 0)) + 1
	var turn_stats := _stats(turns_values)
	var player_turn_stats := _stats(player_turns_values)
	var action_stats := _stats(actions_values)
	var metrics := {
		"games": games,
		"turns": turn_stats,
		"player_turns": player_turn_stats,
		"actions": action_stats,
		"turns_mean": float(turn_stats.get("mean", 0.0)),
		"turns_median": float(turn_stats.get("median", 0.0)),
		"turns_p90": float(turn_stats.get("p90", 0.0)),
		"player_turns_mean": float(player_turn_stats.get("mean", 0.0)),
		"player_turns_median": float(player_turn_stats.get("median", 0.0)),
		"player_turns_p90": float(player_turn_stats.get("p90", 0.0)),
		"deck_out_games": deck_out_games,
		"deck_out_share": _ratio(float(deck_out_games), float(games)),
		"draw_games": draw_games,
		"end_reasons": _sorted_int_map(end_reasons),
		"seat_end_reasons": _sorted_int_map(seat_end_reasons),
		"stalled_turns": total_stalled,
		"turns_after_turn4": total_turns_after4,
		"stalled_turn_share": _ratio(float(total_stalled), float(total_turns_after4)),
		"turns_without_attack": total_without_attack,
		"turns_without_attack_share": _ratio(float(total_without_attack), float(total_player_turns)),
		"units_deployed": total_units_deployed,
		"units_deployed_per_player_game": _ratio(float(total_units_deployed), float(total_seats)),
		"processed_count": total_processed,
		"processed_per_own_turn": _ratio(float(total_processed), float(total_player_turns)),
		"prompts": total_prompts,
		"prompts_per_player_turn": _ratio(float(total_prompts), float(total_player_turns)),
		"decisions": total_decisions,
		"decisions_per_player_turn": _ratio(float(total_decisions), float(total_player_turns)),
		"prompts_by_kind": _sorted_int_map(prompts_by_kind),
		"decisions_by_kind": _sorted_int_map(decisions_by_kind),
		"attacks_declared": total_attacks,
		"attackers_declared": total_attackers,
		"attacks_per_game": _ratio(float(total_attacks), float(games)),
		"attackers_per_game": _ratio(float(total_attackers), float(games)),
		"blocks_assigned": total_blocks,
		"blocks_per_game": _ratio(float(total_blocks), float(games)),
		"combat_damage_to_player": total_combat_damage,
		"effect_damage_to_player": total_effect_damage,
		"life_lost": total_life_lost,
		"player_damage_total": total_combat_damage + total_effect_damage + total_life_lost,
		"combat_damage_share":
		_ratio(float(total_combat_damage), float(total_combat_damage + total_effect_damage + total_life_lost)),
		"effect_damage_share":
		_ratio(float(total_effect_damage), float(total_combat_damage + total_effect_damage + total_life_lost)),
		"life_loss_share":
		_ratio(float(total_life_lost), float(total_combat_damage + total_effect_damage + total_life_lost)),
		"life_lost_by_cause": _sorted_int_map(life_lost_by_cause),
		"tokens_created": total_tokens,
		"tokens_per_player_game": _ratio(float(total_tokens), float(total_seats)),
		"peak_board_units_mean": float(_stats(peak_board_values).get("mean", 0.0)),
		"peak_board_units_max": float(_stats(peak_board_values).get("max", 0.0)),
		"units_on_battlefield_at_turn5_mean": float(_stats(turn5_values).get("mean", 0.0)),
		"first_elimination_round_mean": float(_stats(first_elimination_values).get("mean", 0.0)),
		"first_elimination_round_games": first_elimination_values.size(),
		"board_units_by_turn_start_mean": {},
		"blocks":
		{
			"block_assignments": int(block_totals.get("block_assignments", 0)),
			"chump_blocks": int(block_totals.get("chump_blocks", 0)),
			"trades": int(block_totals.get("trades", 0)),
			"attacker_kills": int(block_totals.get("attacker_kills", 0)),
			"blocker_survives_attacker_survives": int(block_totals.get("blocker_survives_attacker_survives", 0)),
			"attacker_leaked_blocks": int(block_totals.get("attacker_leaked_blocks", 0)),
			"blocked_no_player_damage_blocks": int(block_totals.get("blocked_no_player_damage_blocks", 0)),
			"attacker_leaked_share":
			_ratio(
				float(block_totals.get("attacker_leaked_blocks", 0)), float(block_totals.get("block_assignments", 0))
			),
			"chump_block_share":
			_ratio(float(block_totals.get("chump_blocks", 0)), float(block_totals.get("block_assignments", 0))),
			"blocker_death_share":
			_ratio(
				float(int(block_totals.get("chump_blocks", 0)) + int(block_totals.get("trades", 0))),
				float(block_totals.get("block_assignments", 0))
			),
			"attacker_death_share":
			_ratio(
				float(int(block_totals.get("trades", 0)) + int(block_totals.get("attacker_kills", 0))),
				float(block_totals.get("block_assignments", 0))
			),
			"buckets": _sorted_int_map(block_buckets),
		},
		"option_telemetry":
		{
			"present": option_games > 0,
			"games": option_games,
			"decision_points": total_decision_points,
			"legal_actions_total": total_legal_actions,
			"legal_actions_mean": _ratio(float(total_legal_actions), float(total_decision_points)),
			"legal_actions_max": peak_legal_actions,
			"legal_actions_histogram": _sorted_int_map(legal_options_histogram),
			"development_turns": total_dev_turns,
			"development_turns_ge2_distinct": total_dev_ge2,
			"development_turns_ge2_share": _ratio(float(total_dev_ge2), float(total_dev_turns)),
			"development_options_total": total_dev_options,
			"development_options_mean": _ratio(float(total_dev_options), float(total_dev_turns)),
			"development_options_max": peak_dev_options,
			"development_options_histogram": _sorted_int_map(dev_options_histogram),
			"development_distinct_types_histogram": _sorted_int_map(dev_types_histogram),
		},
	}
	var board_means := {}
	var board_turn_keys := board_by_turn.keys()
	board_turn_keys.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			var ia := int(str(a))
			var ib := int(str(b))
			return ia < ib if ia != ib else str(a) < str(b)
	)
	for raw_turn_key2 in board_turn_keys:
		var samples: Array = board_by_turn[raw_turn_key2]
		var total := 0.0
		for raw_sample in samples:
			total += float(raw_sample)
		board_means[str(raw_turn_key2)] = _ratio(total, float(samples.size()))
	metrics["board_units_by_turn_start_mean"] = board_means
	var by_tag := {}
	var all_tag_keys: Dictionary = {}
	for raw_tag3 in tag_cards.keys():
		all_tag_keys[str(raw_tag3)] = true
	for raw_tag4 in tag_fire_totals.keys():
		all_tag_keys[str(raw_tag4)] = true
	var tag_keys: Array = all_tag_keys.keys()
	tag_keys.sort()
	for raw_tag5 in tag_keys:
		var tag5 := str(raw_tag5)
		var fires := int(tag_fire_totals.get(tag5, 0))
		var games_with := int(tag_games_with_fire.get(tag5, 0))
		by_tag[tag5] = {
			"cards": tag_cards.get(tag5, []),
			"fires": fires,
			"fires_per_game": _ratio(float(fires), float(games)),
			"games_with_fire": games_with,
			"fire_rate": _ratio(float(games_with), float(games)),
		}
	var mechanics := {
		"by_tag": by_tag,
		"activated_by_source": _sorted_int_map(fire_merged["activated_by_source"]),
		"triggered_by_source": _sorted_int_map(fire_merged["triggered_by_source"]),
		"operations_resolved": _sorted_int_map(fire_merged["operations_resolved"]),
		"doctrines_activated": _sorted_int_map(fire_merged["doctrines_activated"]),
		"counter_added": _sorted_int_map(fire_merged["counter_added"]),
		"counter_removed": _sorted_int_map(fire_merged["counter_removed"]),
		"counter_moved": _sorted_int_map(fire_merged["counter_moved"]),
		"status_added": _sorted_int_map(fire_merged["status_added"]),
		"status_removed": _sorted_int_map(fire_merged["status_removed"]),
		"ops_resolved": _sorted_int_map(fire_merged["ops_resolved"]),
		"keywords_fired": _sorted_int_map(fire_merged["keywords_fired"]),
		"keywords_played": _sorted_int_map(fire_merged["keywords_played"]),
		"event_counts": _sorted_int_map(fire_merged["event_counts"]),
		"trigger_events": _sorted_int_map(fire_merged["trigger_events"]),
		"mechanic_fires": _sorted_int_map(fire_merged["mechanic_fires"]),
	}
	var advisory := evaluate_flags(metrics, by_tag)
	return {
		"schema": SCORECARD_SCHEMA,
		"meta": _as_dict(meta),
		"games": games,
		"metrics": metrics,
		"mechanics": mechanics,
		"advisory": advisory,
	}


static func evaluate_flags(metrics: Dictionary, by_tag: Dictionary = {}) -> Dictionary:
	## Advisory pass/warn/screen flags (never hard CI gates). Thresholds are Proposed
	## defaults from the core-mechanics critique / engine-capability catalog roadmap.
	var checks: Array = []
	var worst := "pass"
	var stalled := float(metrics.get("stalled_turn_share", 0.0))
	var turns_after4 := int(metrics.get("turns_after_turn4", 0))
	var stalled_status := "pass"
	if turns_after4 > 0 and stalled > float(THRESHOLDS["stalled_turn_share"]["screen_gt"]):
		stalled_status = "screen"
	elif turns_after4 > 0 and stalled > float(THRESHOLDS["stalled_turn_share"]["pass_lte"]):
		stalled_status = "warn"
	(
		checks
		. append(
			{
				"id": "stalled_turn_share",
				"status": stalled_status,
				"value": stalled,
				"pass_lte": 0.20,
				"screen_gt": 0.35,
				"note":
				"Share of turns after turn 4 with no attackers declared (aligns with BalanceMetrics). Target <=20%; review >35%.",
			}
		)
	)
	worst = _worse(worst, stalled_status)
	var turns_mean := float(metrics.get("turns_mean", 0.0))
	var turn_thresholds: Dictionary = THRESHOLDS["turns_mean"]
	var turns_status := "pass"
	if int(metrics.get("games", 0)) > 0:
		if turns_mean > float(turn_thresholds["screen_gt"]):
			turns_status = "screen"
		elif turns_mean > float(turn_thresholds["pass_max"]) or turns_mean < float(turn_thresholds["pass_min"]):
			turns_status = "warn"
	(
		checks
		. append(
			{
				"id": "turns_mean",
				"status": turns_status,
				"value": turns_mean,
				"pass_range": [10.0, 16.0],
				"screen_gt": 18.0,
				"note": "Mean player-turns per game. Target 12-14; review >18; tiny lab samples are directional only.",
			}
		)
	)
	worst = _worse(worst, turns_status)
	var deck_out_share := float(metrics.get("deck_out_share", 0.0))
	var deck_out_status := "pass"
	if int(metrics.get("games", 0)) > 0 and deck_out_share > float(THRESHOLDS["deck_out_share"]["pass_lte"]):
		deck_out_status = "screen"
	(
		checks
		. append(
			{
				"id": "deck_out_share",
				"status": deck_out_status,
				"value": deck_out_share,
				"screen_gt": 0.05,
				"note": "Share of games with a deck-out elimination; >5% is a hard screen in the critique.",
			}
		)
	)
	worst = _worse(worst, deck_out_status)
	var prompt_rate := float(metrics.get("prompts_per_player_turn", 0.0))
	var prompt_status := "pass"
	if prompt_rate > float(THRESHOLDS["prompt_rate_per_player_turn"]["screen_gt"]):
		prompt_status = "screen"
	elif prompt_rate > float(THRESHOLDS["prompt_rate_per_player_turn"]["pass_lte"]):
		prompt_status = "warn"
	(
		checks
		. append(
			{
				"id": "prompt_rate_per_player_turn",
				"status": prompt_status,
				"value": prompt_rate,
				"pass_lte": 1.5,
				"screen_gt": 3.0,
				"note": "Prompts per player-turn. Target <=1.5; review >3.0 (E-16).",
			}
		)
	)
	worst = _worse(worst, prompt_status)
	var option := _as_dict(metrics.get("option_telemetry", {}))
	var option_present := bool(option.get("present", false))
	var legal_max := int(option.get("legal_actions_max", 0))
	var option_status := "pass"
	if option_present and legal_max > int(THRESHOLDS["legal_options_max"]["screen_gt"]):
		option_status = "warn"
	(
		checks
		. append(
			{
				"id": "legal_options_max",
				"status": option_status,
				"value": legal_max,
				"present": option_present,
				"screen_gt": 20,
				"note":
				"Peak legal actions for the acting seat at a decision point; option explosion screen >20/decision.",
			}
		)
	)
	worst = _worse(worst, option_status)
	var tag_keys: Array = by_tag.keys()
	tag_keys.sort()
	for raw_tag in tag_keys:
		var tag := str(raw_tag)
		var tag_entry := _as_dict(by_tag[raw_tag])
		var fire_rate := float(tag_entry.get("fire_rate", 0.0))
		var fires := int(tag_entry.get("fires", 0))
		var games_with := int(tag_entry.get("games_with_fire", 0))
		var tag_status := "pass"
		if int(metrics.get("games", 0)) > 0 and fires <= 0:
			tag_status = "screen"
		elif int(metrics.get("games", 0)) > 0 and fire_rate < float(THRESHOLDS["mechanic_fire_rate"]["warn_below"]):
			tag_status = "warn"
		(
			checks
			. append(
				{
					"id": "mechanic_fire:%s" % tag,
					"status": tag_status,
					"value": fire_rate,
					"fires": fires,
					"games_with_fire": games_with,
					"note":
					(
						"Mechanic tag fired in %d/%d games (zero-fire = dead/wrong deck; <50%% = low exposure)."
						% [games_with, int(metrics.get("games", 0))]
					),
				}
			)
		)
		worst = _worse(worst, tag_status)
	return {
		"status": worst,
		"checks": checks,
		"thresholds": THRESHOLDS.duplicate(true),
		"disclaimer": "Advisory lab signals only (tiny-n, single bot); not live CI gates and not balance proof.",
	}


static func _worse(current: String, candidate: String) -> String:
	var rank := {"pass": 0, "warn": 1, "screen": 2}
	if int(rank.get(candidate, 0)) > int(rank.get(current, 0)):
		return candidate
	return current
