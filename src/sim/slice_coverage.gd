class_name SliceCoverage
extends RefCounted
## RESET-31 matched-play slice coverage + smoke telemetry aggregation helpers.
## Pure event-log analysis; no rules mutations, no balance claims.

const SliceProxyScript = preload("res://src/sim/slice_proxy.gd")
const BalanceRecordsScript = preload("res://src/sim/balance_records.gd")

const MECHANIC_KEYS: Array[String] = [
	"muster",
	"assess",
	"warrant",
	"command",
	"vigil",
	"breakthrough",
	"mobilize",
	"assemble",
	"refit",
	"collect",
	"buyout",
	"extort",
	"fallback",
	"exert",
	"plus_one_plus_one",
	"pin",
	"debt",
	"ward",
	"command_spend_cost",
	"leverage_spend_cost",
	"citizen_token",
	"conscript_token",
	"lose_life",
	"sacrifice",
	"counter_moved",
]
const KEYWORD_MECHANICS: Array[String] = [
	"muster",
	"assess",
	"command",
	"assemble",
	"collect",
	"buyout",
	"extort",
	"fallback",
]


static func new_coverage(content: Dictionary) -> Dictionary:
	var cards: Dictionary = {}
	for raw in content.get("cards", []):
		if raw is Dictionary:
			var card_id := str((raw as Dictionary).get("id", ""))
			if not SliceProxyScript.is_proxy_card_id(card_id):
				cards[card_id] = 0
	var leaders: Dictionary = {}
	for raw2 in content.get("leaders", []):
		if raw2 is Dictionary:
			leaders[str((raw2 as Dictionary).get("id", ""))] = 0
	var doctrines: Dictionary = {}
	for raw3 in content.get("doctrines", []):
		if raw3 is Dictionary:
			doctrines[str((raw3 as Dictionary).get("id", ""))] = 0
	var mechanics: Dictionary = {}
	for key in MECHANIC_KEYS:
		mechanics[key] = 0
	return {
		"cards": cards,
		"leaders": leaders,
		"doctrines": doctrines,
		"mechanics": mechanics,
		"abilities": _all_slice_abilities(content),
		"trigger_counts": {},
		"event_counts": {},
	}


static func ability_keyword_map(content: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for group in ["cards", "leaders", "doctrines"]:
		for raw in content.get(group, []):
			if not (raw is Dictionary):
				continue
			var item: Dictionary = raw
			var item_id := str(item.get("id", ""))
			var abilities = item.get("abilities", [])
			if not (abilities is Array):
				continue
			for idx in range((abilities as Array).size()):
				var raw_ability = (abilities as Array)[idx]
				if raw_ability is Dictionary:
					var keyword_id := str((raw_ability as Dictionary).get("keyword_id", ""))
					if keyword_id != "":
						out["%s#%d" % [item_id, idx]] = keyword_id
	return out


static func analyze_events(engine, ability_keywords: Dictionary, coverage: Dictionary) -> void:
	var cards: Dictionary = coverage["cards"]
	var leaders: Dictionary = coverage["leaders"]
	var doctrines: Dictionary = coverage["doctrines"]
	var mechanics: Dictionary = coverage["mechanics"]
	var abilities: Dictionary = coverage["abilities"]
	var trigger_counts: Dictionary = coverage["trigger_counts"]
	var event_counts: Dictionary = coverage["event_counts"]
	var blocked_attackers: Dictionary = {}
	for raw_event in engine.event_log:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		var etype := str(ev.get("type", ""))
		var payload: Dictionary = ev.get("payload", {}) if ev.get("payload", {}) is Dictionary else {}
		var ctx: Dictionary = payload.get("context", {}) if payload.get("context", {}) is Dictionary else {}
		event_counts[etype] = int(event_counts.get(etype, 0)) + 1
		var card_id := str(payload.get("card_id", ctx.get("card_id", "")))
		match etype:
			"unit_deployed", "infrastructure_deployed", "directive_played":
				if cards.has(card_id):
					cards[card_id] = int(cards[card_id]) + 1
			"leader_deployed":
				if leaders.has(card_id):
					leaders[card_id] = int(leaders[card_id]) + 1
			"doctrine_activated":
				var doctrine_id := str(payload.get("doctrine_id", ""))
				if doctrines.has(doctrine_id):
					doctrines[doctrine_id] = int(doctrines[doctrine_id]) + 1
			"ability_trigger_resolved":
				_analyze_trigger(payload, card_id, ability_keywords, abilities, trigger_counts, mechanics)
			"ability_activated":
				var activated_key := "%s#%d" % [card_id, int(payload.get("ability_index", -1))]
				if abilities.has(activated_key):
					var activated_ability: Dictionary = abilities[activated_key]
					activated_ability["observed"] = true
					activated_ability["count"] = int(activated_ability.get("count", 0)) + 1
			"token_created":
				var profile := str(payload.get("token_profile", payload.get("token", ctx.get("token_profile", ""))))
				if profile == "citizen_token":
					mechanics["citizen_token"] = int(mechanics["citizen_token"]) + 1
				elif profile == "conscript_token":
					mechanics["conscript_token"] = int(mechanics["conscript_token"]) + 1
			"counter_added", "counter_removed":
				_analyze_counter(etype, payload, ctx, mechanics)
			"counter_moved":
				mechanics["counter_moved"] = int(mechanics["counter_moved"]) + 1
				mechanics["refit"] = int(mechanics["refit"]) + 1
			"unit_committed":
				var commit_reason := str(ctx.get("reason", payload.get("reason", "")))
				if commit_reason == "exert":
					mechanics["exert"] = int(mechanics["exert"]) + 1
			"status_added":
				var status_id := str(ctx.get("status_id", payload.get("status_id", "")))
				if status_id == "pinned":
					mechanics["pin"] = int(mechanics["pin"]) + 1
					mechanics["warrant"] = int(mechanics["warrant"]) + 1
			"unit_sacrificed":
				mechanics["sacrifice"] = int(mechanics["sacrifice"]) + 1
			"debt_added":
				mechanics["debt"] = int(mechanics["debt"]) + 1
			"ward_absorbed":
				mechanics["ward"] = int(mechanics["ward"]) + 1
			"life_lost":
				var cause := str(ctx.get("cause", payload.get("cause", "")))
				if cause == "effect":
					mechanics["lose_life"] = int(mechanics["lose_life"]) + 1
			"attack_declared":
				blocked_attackers.clear()
			"blockers_assigned":
				var assignments = payload.get("assignments", [])
				if assignments is Array:
					for raw_assignment in assignments as Array:
						if raw_assignment is Dictionary:
							var attacker_id := int((raw_assignment as Dictionary).get("attacker_instance_id", -1))
							blocked_attackers[str(attacker_id)] = true
			"damage_dealt":
				var kind := str(ctx.get("kind", payload.get("kind", "")))
				var target_kind := str(ctx.get("target_kind", payload.get("target_kind", "")))
				var damage_attacker := int(ctx.get("attacker_instance_id", payload.get("attacker_instance_id", -1)))
				if kind == "combat" and target_kind == "player" and blocked_attackers.has(str(damage_attacker)):
					mechanics["breakthrough"] = int(mechanics["breakthrough"]) + 1
			"combat_resolved":
				blocked_attackers.clear()
	var entries_observed := 0
	var entries_total := 0
	for dict in [cards, leaders, doctrines]:
		for key in (dict as Dictionary).keys():
			entries_total += 1
			if int((dict as Dictionary)[key]) > 0:
				entries_observed += 1
	coverage["all_entries_observed"] = entries_observed == entries_total and entries_total == 20
	var mechanics_observed := 0
	for key2 in MECHANIC_KEYS:
		if int(mechanics[key2]) > 0:
			mechanics_observed += 1
	coverage["all_mechanics_observed"] = mechanics_observed == MECHANIC_KEYS.size()


static func finalize(coverage: Dictionary) -> Dictionary:
	var card_list: Array = []
	var card_obs := 0
	for card_id in (coverage["cards"] as Dictionary).keys():
		var count := int((coverage["cards"] as Dictionary)[card_id])
		if count > 0:
			card_obs += 1
		card_list.append({"id": str(card_id), "kind": "card", "observed": count > 0, "count": count})
	var leader_list: Array = []
	var leader_obs := 0
	for leader_id in (coverage["leaders"] as Dictionary).keys():
		var count2 := int((coverage["leaders"] as Dictionary)[leader_id])
		if count2 > 0:
			leader_obs += 1
		leader_list.append({"id": str(leader_id), "kind": "leader", "observed": count2 > 0, "count": count2})
	var doctrine_list: Array = []
	var doctrine_obs := 0
	for doctrine_id in (coverage["doctrines"] as Dictionary).keys():
		var count3 := int((coverage["doctrines"] as Dictionary)[doctrine_id])
		if count3 > 0:
			doctrine_obs += 1
		doctrine_list.append({"id": str(doctrine_id), "kind": "doctrine", "observed": count3 > 0, "count": count3})
	var mechanics_list: Array = []
	var mechanic_obs := 0
	for key in MECHANIC_KEYS:
		var count4 := int((coverage["mechanics"] as Dictionary).get(key, 0))
		if count4 > 0:
			mechanic_obs += 1
		mechanics_list.append({"id": key, "observed": count4 > 0, "count": count4})
	var abilities_list: Array = []
	var ability_obs := 0
	for key2 in (coverage["abilities"] as Dictionary).keys():
		var ability: Dictionary = (coverage["abilities"] as Dictionary)[key2]
		if bool(ability.get("observed", false)):
			ability_obs += 1
		abilities_list.append(
			{"id": str(key2), "observed": bool(ability.get("observed", false)), "count": int(ability.get("count", 0))}
		)
	var entries_total := card_list.size() + leader_list.size() + doctrine_list.size()
	var entries_observed := card_obs + leader_obs + doctrine_obs
	return {
		"entries_total": entries_total,
		"entries_observed": entries_observed,
		"all_entries_observed": entries_observed == entries_total and entries_total == 20,
		"cards": card_list,
		"leaders": leader_list,
		"doctrines": doctrine_list,
		"mechanics_total": MECHANIC_KEYS.size(),
		"mechanics_observed": mechanic_obs,
		"all_mechanics_observed": mechanic_obs == MECHANIC_KEYS.size(),
		"mechanics": mechanics_list,
		"abilities_total": abilities_list.size(),
		"abilities_observed": ability_obs,
		"abilities": abilities_list,
		"trigger_counts": coverage.get("trigger_counts", {}),
		"event_counts": coverage.get("event_counts", {}),
	}


static func aggregate_counters(games: Array) -> Dictionary:
	var counters: Dictionary = {}
	for raw in games:
		var game_counters = (raw as Dictionary).get("counters", {})
		if game_counters is Dictionary:
			for key in (game_counters as Dictionary).keys():
				counters[str(key)] = int(counters.get(str(key), 0)) + int((game_counters as Dictionary)[key])
	return counters


static func telemetry_summary(
	telemetry: Dictionary, turn_counts: Array, action_counts: Array, counters: Dictionary
) -> Dictionary:
	var turns := int(telemetry.get("player_turns", 0))
	var actions := int(telemetry.get("actions_taken", 0))
	return {
		"games": int(telemetry.get("games", 0)),
		"player_turns": turns,
		"actions_taken": actions,
		"actions_per_player_turn": float(telemetry.get("actions_per_player_turn", 0.0)),
		"prompts": int(telemetry.get("prompts", 0)),
		"prompts_by_kind": telemetry.get("prompts_by_kind", {}),
		"decisions": int(telemetry.get("decisions", 0)),
		"decisions_by_kind": telemetry.get("decisions_by_kind", {}),
		"triggers_fired": int(telemetry.get("triggers_fired", 0)),
		"units_deployed": int(telemetry.get("units_deployed", 0)),
		"processed_count": int(telemetry.get("processed_count", 0)),
		"processing_rate_per_own_turn": float(telemetry.get("processing_rate_per_own_turn", 0.0)),
		"combat_damage_to_player": int(telemetry.get("combat_damage_to_player", 0)),
		"effect_damage_to_player": int(telemetry.get("effect_damage_to_player", 0)),
		"life_lost": int(telemetry.get("life_lost", 0)),
		"player_damage_total": int(telemetry.get("player_damage_total", 0)),
		"combat_damage_share": float(telemetry.get("combat_damage_share", 0.0)),
		"effect_damage_share": float(telemetry.get("effect_damage_share", 0.0)),
		"life_loss_share": float(telemetry.get("life_loss_share", 0.0)),
		"tokens_created": int(telemetry.get("tokens_created", 0)),
		"stalled_turns": int(telemetry.get("stalled_turns", 0)),
		"stalled_turn_share": float(telemetry.get("stalled_turn_share", 0.0)),
		"turns_without_attack": int(telemetry.get("turns_without_attack", 0)),
		"turns_without_attack_share": float(telemetry.get("turns_without_attack_share", 0.0)),
		"turn_count_stats": BalanceRecordsScript.distribution_stats(turn_counts),
		"action_count_stats": BalanceRecordsScript.distribution_stats(action_counts),
		"peak_board_units_mean": float(telemetry.get("peak_board_units", 0.0)),
		"units_on_battlefield_at_turn5_mean": float(telemetry.get("units_on_battlefield_at_turn5", 0.0)),
		"first_elimination_round_mean": float(telemetry.get("first_elimination_round", 0.0)),
		"first_elimination_round_games": int(telemetry.get("first_elimination_round_games", 0)),
		"second_player_bonus_spent": int(telemetry.get("second_player_bonus_spent", 0)),
		"board_units_by_turn_start": telemetry.get("board_units_by_turn_start", {}),
		"board_unit_histogram": telemetry.get("board_unit_histogram", {}),
		"counters": counters,
		"actions_per_player_turn_stats": telemetry.get("actions_per_player_turn_stats", {}),
		"prompts_stats": telemetry.get("prompt_stats", {}),
		"decisions_stats": telemetry.get("decision_stats", {}),
		"by_seat": telemetry.get("by_seat", {}),
		"by_faction": telemetry.get("by_faction", {}),
	}


static func _analyze_trigger(
	payload: Dictionary,
	card_id: String,
	ability_keywords: Dictionary,
	abilities: Dictionary,
	trigger_counts: Dictionary,
	mechanics: Dictionary
) -> void:
	var ability_key := "%s#%d" % [card_id, int(payload.get("ability_index", -1))]
	var trigger := str(payload.get("trigger", ""))
	trigger_counts[trigger] = int(trigger_counts.get(trigger, 0)) + 1
	if abilities.has(ability_key):
		var ability: Dictionary = abilities[ability_key]
		ability["observed"] = true
		ability["count"] = int(ability.get("count", 0)) + 1
	var keyword_id := str(ability_keywords.get(ability_key, ""))
	if KEYWORD_MECHANICS.has(keyword_id):
		mechanics[keyword_id] = int(mechanics[keyword_id]) + 1
	if card_id == "mil_l_marshal_vane" and trigger == "unit_blocks":
		mechanics["vigil"] = int(mechanics["vigil"]) + 1
	if card_id == "mil_l_marshal_vane" and trigger == "unit_processed":
		mechanics["mobilize"] = int(mechanics["mobilize"]) + 1


static func _analyze_counter(etype: String, payload: Dictionary, ctx: Dictionary, mechanics: Dictionary) -> void:
	var counter_id := str(ctx.get("counter_id", payload.get("counter_id", "")))
	var target_kind := str(ctx.get("target_kind", payload.get("target_kind", "")))
	var reason := str(ctx.get("reason", payload.get("reason", "")))
	if target_kind == "card" and counter_id == "+1/+1" and etype == "counter_added":
		mechanics["plus_one_plus_one"] = int(mechanics["plus_one_plus_one"]) + 1
	if counter_id == "ward":
		mechanics["ward"] = int(mechanics["ward"]) + 1
	if counter_id == "debt" and etype == "counter_added":
		mechanics["debt"] = int(mechanics["debt"]) + 1
	if etype == "counter_removed" and reason == "cost" and counter_id == "command":
		mechanics["command_spend_cost"] = int(mechanics["command_spend_cost"]) + 1
	if etype == "counter_removed" and reason == "cost" and counter_id == "leverage":
		mechanics["leverage_spend_cost"] = int(mechanics["leverage_spend_cost"]) + 1


static func _all_slice_abilities(content: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for group in ["cards", "leaders", "doctrines"]:
		for raw in content.get(group, []):
			if not (raw is Dictionary):
				continue
			var item: Dictionary = raw
			var item_id := str(item.get("id", ""))
			if SliceProxyScript.is_proxy_card_id(item_id):
				continue
			var raw_abilities = item.get("abilities", [])
			if not (raw_abilities is Array):
				continue
			for idx in range((raw_abilities as Array).size()):
				var raw_ability = (raw_abilities as Array)[idx]
				var ability: Dictionary = raw_ability if raw_ability is Dictionary else {}
				out["%s#%d" % [item_id, idx]] = {
					"observed": false,
					"count": 0,
					"keyword_id": str(ability.get("keyword_id", "")),
					"trigger": str(ability.get("trigger", "")),
					"kind": str(ability.get("kind", "")),
				}
	return out
