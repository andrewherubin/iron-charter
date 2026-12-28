extends "res://tests/framework/test_case.gd"
## Deterministic tests for balance simulation telemetry and aggregation.

const ContentDBScript = preload("res://src/content/content_db.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const BalanceFormatsScript = preload("res://src/sim/balance_formats.gd")
const BalanceSuiteScript = preload("res://src/sim/balance_suite.gd")


func _manifest_counts() -> Dictionary:
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "manifest should load")
	if not (manifest is Dictionary):
		return {}
	return (manifest as Dictionary).get("counts", {}) as Dictionary


func test_balance_formats_cover_all_team_compositions_and_parse_options() -> void:
	assert_eq(
		BalanceFormatsScript.requested_formats({}).get("formats", []),
		["1v1", "2v2", "3v3", "ffa3", "ffa4", "ffa5", "ffa6"]
	)
	assert_eq(BalanceFormatsScript.requested_formats({"formats": "3v3,2v2"}).get("formats", []), ["3v3", "2v2"])
	assert_false(BalanceFormatsScript.requested_formats({"formats": "1v1,ffa"}).get("ok", true))
	var bad: Dictionary = BalanceSuiteScript.run_all({"formats": ["ffa"]})
	assert_false(bad.get("ok", true))
	assert_eq(str(bad.get("error", "")), "INVALID_FORMAT")
	for format_id in ["2v2", "3v3"]:
		var team_size := 2 if format_id == "2v2" else 3
		var pods := BalanceFormatsScript.format_pods(format_id)
		assert_eq(pods.size(), 10, "%s should schedule all 10 team compositions" % format_id)
		var keys_a := {}
		var keys_b := {}
		for raw_pod in pods:
			var pod: Dictionary = raw_pod
			var team_a: Array = pod.get("team_a", [])
			var team_b: Array = pod.get("team_b", [])
			assert_eq(team_a.size(), team_size)
			assert_eq(team_b.size(), team_size)
			var unique_a := {}
			for faction in team_a:
				unique_a[faction] = true
			var unique_b := {}
			for faction in team_b:
				unique_b[faction] = true
			assert_eq(unique_a.size(), team_size, "team A must not duplicate a faction")
			assert_eq(unique_b.size(), team_size, "team B must not duplicate a faction")
			keys_a[str(pod.get("team_a_key", ""))] = true
			keys_b[str(pod.get("team_b_key", ""))] = true
			if format_id == "2v2":
				for faction in team_a:
					assert_false(team_b.has(faction), "2v2 pods use disjoint faction pairs")
		assert_eq(keys_a.size(), 10, "%s team A should cover all compositions" % format_id)
		assert_eq(keys_b.size(), 10, "%s team B should cover all compositions" % format_id)
		var names_a := keys_a.keys()
		names_a.sort()
		var names_b := keys_b.keys()
		names_b.sort()
		assert_eq(names_a, names_b, "each composition should appear once per side")
		var seats := BalanceFormatsScript.pod_seats(format_id, pods[0])
		assert_eq(seats.size(), team_size * 2)
		for i in range(seats.size()):
			assert_eq(str((seats[i] as Dictionary).get("team", "")), "A" if i % 2 == 0 else "B")
	for format_id in ["ffa3", "ffa4", "ffa5", "ffa6"]:
		var players := int(format_id.substr(3))
		var pods := BalanceFormatsScript.format_pods(format_id)
		var expected_pods := 10 if format_id == "ffa3" else 5
		assert_eq(pods.size(), expected_pods, "%s pod count" % format_id)
		var appearances := {}
		var compositions := {}
		for raw_pod in pods:
			var pod: Dictionary = raw_pod
			var factions: Array = pod.get("factions", [])
			assert_eq(factions.size(), players)
			var unique := {}
			for faction in factions:
				unique[faction] = true
				appearances[faction] = int(appearances.get(faction, 0)) + 1
			if format_id == "ffa6":
				assert_eq(unique.size(), 5, "ffa6 uses all five factions plus one duplicate")
			else:
				assert_eq(unique.size(), players, "%s pod factions should be unique" % format_id)
			var names := []
			for faction in factions:
				names.append(str(faction))
			names.sort()
			compositions["+".join(names)] = true
			var seats := BalanceFormatsScript.pod_seats(format_id, pod)
			assert_eq(seats.size(), players)
			for raw_seat in seats:
				assert_false((raw_seat as Dictionary).has("team"), "FFA seats are not on teams")
		if format_id in ["ffa3", "ffa4"]:
			assert_eq(compositions.size(), expected_pods, "%s covers every faction subset" % format_id)
		elif format_id == "ffa5":
			assert_eq(compositions.size(), 1, "ffa5 rotates all five factions through seats")
			var firsts := {}
			for raw_pod2 in pods:
				firsts[str(((raw_pod2 as Dictionary).get("factions", []) as Array)[0])] = true
			assert_eq(firsts.size(), 5, "ffa5 rotates each faction through the first seat")
		for faction in BalanceFormatsScript.FACTIONS:
			assert_eq(
				int(appearances.get(faction, 0)),
				expected_pods * players / 5,
				"%s should balance faction appearances" % format_id
			)


func test_balance_metrics_summarize_counts_public_events() -> void:
	var fake_engine := {
		"event_log":
		[
			{"type": "card_drawn", "actor": 0, "payload": {"card_id": "ind_card_11", "instance_id": 5}},
			{"type": "unit_deployed", "actor": 0, "payload": {"card_id": "ind_card_01"}},
			{"type": "unit_processed", "actor": 0, "payload": {"card_id": "ind_card_01"}},
			{"type": "card_played", "actor": 0, "payload": {"card_type": "unit"}},
			{
				"type": "attackers_declared",
				"actor": 0,
				"payload": {"declarations": [{"instance_id": 1, "target_seat": 1}]},
			},
			{
				"type": "blockers_assigned",
				"actor": 1,
				"payload": {"assignments": [{"blocker_instance_id": 2, "attacker_instance_id": 1}]},
			},
			{
				"type": "damage_dealt",
				"actor": 0,
				"payload": {"amount": 3, "kind": "combat", "target_kind": "player", "target_seat": 1},
			},
			{"type": "damage_dealt", "actor": 0, "payload": {"amount": 2, "kind": "combat", "target_kind": "card"}},
			{"type": "life_gained", "actor": 0, "payload": {"amount": 2}},
			{"type": "life_lost", "actor": 1, "payload": {"amount": 1}},
			{"type": "resource_capacity_gained", "actor": 0, "payload": {"amount": 1}},
			{
				"type": "resource_capacity_gained",
				"actor": 0,
				"payload": {"faction": "generic", "amount": 2},
			},
			{"type": "ability_activated", "actor": 0, "payload": {"card_id": "ind_card_03", "ability_index": 0}},
			{
				"type": "ability_trigger_resolved",
				"actor": 0,
				"payload": {"card_id": "ind_card_07", "ability_index": 0, "trigger": "turn_started"},
			},
			{"type": "operation_resolved", "actor": 1, "payload": {"card_id": "ind_card_14", "trigger": "attacked"}},
			{"type": "doctrine_activated", "actor": 0, "payload": {"doctrine_id": "ind_doctrine_1"}},
			{"type": "unit_destroyed", "actor": 1, "payload": {"card_id": "mil_card_01"}},
			{
				"type": "leader_left_battlefield",
				"actor": 0,
				"payload": {"card_id": "ind_leader_1", "reason": "destroyed"}
			},
			{
				"type": "leader_left_battlefield",
				"actor": 0,
				"payload": {"card_id": "ind_leader_1", "reason": "undeployed"}
			},
			{"type": "shield_absorbed", "actor": 0, "payload": {"target_seat": 1, "amount": 4}},
			{
				"type": "debt_collected",
				"actor": 1,
				"payload": {"amount": 3, "paid": 1, "unpaid": 2, "faction": "military"}
			},
			{"type": "card_discarded", "actor": 0, "payload": {"seat": 1, "card_id": "mil_card_01"}},
			{"type": "player_eliminated", "actor": 1, "payload": {"seat": 1, "reason": "empty_deck_draw"}},
			{"type": "player_conceded", "actor": 0, "payload": {"seat": 0}},
		],
		"state": {"players": []},
	}
	var summary: Dictionary = BalanceMetricsScript.summarize(fake_engine)
	var counters: Dictionary = summary["counters"]
	assert_eq(int(counters.get("draws", 0)), 1)
	assert_eq(int(counters.get("processed", 0)), 1)
	assert_eq(int(counters.get("attackers_declared", 0)), 1)
	assert_eq(int(counters.get("attacker_count", 0)), 1)
	assert_eq(int(counters.get("blockers_assigned", 0)), 1)
	assert_eq(int(counters.get("damage_to_players", 0)), 3)
	assert_eq(int(counters.get("damage_to_units", 0)), 2)
	assert_eq(int(counters.get("life_gained", 0)), 2)
	assert_eq(int(counters.get("life_lost", 0)), 1)
	assert_eq(int(counters.get("capacity_gained", 0)), 3)
	assert_eq(int(counters.get("generic_capacity_gained", 0)), 2)
	assert_eq(int(counters.get("abilities_activated", 0)), 1)
	assert_eq(int(counters.get("triggers_resolved", 0)), 2)
	assert_eq(int(counters.get("operations_resolved", 0)), 1)
	assert_eq(int(counters.get("doctrines_activated", 0)), 1)
	assert_eq(int(counters.get("units_destroyed", 0)), 1)
	assert_eq(int(counters.get("leaders_left_battlefield", 0)), 1)
	var card_stats: Dictionary = summary["card_stats_by_seat"]["0"]
	assert_eq(int(card_stats["ind_card_03"]["abilities_activated"]), 1)
	assert_eq(int(card_stats["ind_card_07"]["triggers_resolved"]), 1)
	assert_eq(int(summary["card_stats_by_seat"]["1"]["ind_card_14"]["operations_resolved"]), 1)
	assert_eq(int(summary["doctrine_stats_by_seat"]["0"]["ind_doctrine_1"]), 1)
	assert_eq(int(summary["trigger_counts_by_seat"]["0"]["turn_started"]), 1)
	assert_eq(int(summary["trigger_counts_by_seat"]["1"]["attacked"]), 1)
	assert_eq(int(summary["ability_stats_by_seat"]["0"]["ind_card_03#0"]["activations"]), 1)
	assert_eq(int(summary["ability_stats_by_seat"]["0"]["ind_card_07#0"]["triggers_resolved"]), 1)
	assert_eq(int(summary["counters_by_seat"]["0"]["draws"]), 1)
	assert_true(summary.has("counters_by_seat"))
	assert_eq(int(counters.get("shield_absorbed", 0)), 4)
	assert_eq(int(summary["counters_by_seat"]["1"]["shield_absorbed"]), 4)
	assert_eq(int(counters.get("debt_paid", 0)), 1)
	assert_eq(int(counters.get("debt_forgiven", 0)), 2)
	assert_eq(int(summary["counters_by_seat"]["1"]["debt_paid"]), 1)
	assert_eq(int(summary["counters_by_seat"]["1"]["debt_forgiven"]), 2)
	assert_eq(int(summary["card_stats_by_seat"]["1"]["mil_card_01"]["discarded"]), 1)
	assert_eq(int(counters.get("eliminations", 0)), 2)
	assert_eq(int(counters.get("eliminations_empty_deck_draw", 0)), 1)
	assert_eq(int(counters.get("eliminations_concede", 0)), 1)
	assert_eq(int(summary["counters_by_seat"]["1"]["eliminations_empty_deck_draw"]), 1)
	assert_eq(int(summary["counters_by_seat"]["0"]["eliminations_concede"]), 1)


func test_balance_metrics_reset_telemetry_counts_and_defaults() -> void:
	var events: Array = [
		{"type": "start_phase_began", "actor": 0, "turn_number": 1, "payload": {"turn_number": 1, "active_seat": 0}},
		{"type": "action_accepted", "actor": 0, "payload": {"type": "start_match"}},
		{"type": "action_accepted", "actor": 0, "payload": {"type": "deploy_unit"}},
		{"type": "unit_deployed", "actor": 0, "payload": {"instance_id": 100, "card_id": "ind_card_01"}},
		{
			"type": "token_created",
			"actor": 0,
			"payload": {"token": "ind_worker_token", "count": 1, "instance_ids": [101]},
		},
		{"type": "card_played", "actor": 0, "payload": {"card_type": "unit"}},
		{"type": "unit_processed", "actor": 0, "payload": {"card_id": "ind_card_02"}},
		{
			"type": "damage_dealt",
			"actor": 0,
			"payload": {"amount": 3, "kind": "combat", "target_kind": "player", "target_seat": 1},
		},
		{
			"type": "damage_dealt",
			"actor": 0,
			"payload": {"amount": 2, "kind": "effect", "target_kind": "player", "target_seat": 1},
		},
		{"type": "life_lost", "actor": 1, "payload": {"amount": 1, "cause": "effect"}},
		{
			"type": "ability_trigger_resolved",
			"actor": 0,
			"payload": {"card_id": "ind_card_07", "ability_index": 0, "trigger": "turn_started"},
		},
		{
			"type": "ability_trigger_pending",
			"actor": 0,
			"payload": {"source_instance_id": 7, "ability_index": 0},
		},
		{"type": "action_accepted", "actor": 0, "payload": {"type": "resolve_trigger"}},
		{"type": "trigger_order_pending", "actor": 1, "payload": {"count": 2}},
		{"type": "action_accepted", "actor": 1, "payload": {"type": "order_triggers"}},
		{"type": "blocks_window_opened", "actor": 0, "payload": {}},
		{"type": "action_accepted", "actor": 0, "payload": {"type": "skip_blocks"}},
		{"type": "start_phase_began", "actor": 1, "turn_number": 2, "payload": {"turn_number": 2, "active_seat": 1}},
		{
			"type": "attackers_declared",
			"actor": 1,
			"payload": {"declarations": [{"instance_id": 5, "target_seat": 0}]},
		},
		{"type": "start_phase_began", "actor": 0, "turn_number": 3, "payload": {"turn_number": 3, "active_seat": 0}},
		{"type": "unit_destroyed", "actor": 0, "payload": {"instance_id": 100, "card_id": "ind_card_01"}},
		{"type": "start_phase_began", "actor": 1, "turn_number": 4, "payload": {"turn_number": 4, "active_seat": 1}},
		{
			"type": "attackers_declared",
			"actor": 1,
			"payload": {"declarations": [{"instance_id": 6, "target_seat": 0}]},
		},
		{"type": "start_phase_began", "actor": 0, "turn_number": 5, "payload": {"turn_number": 5, "active_seat": 0}},
		{"type": "start_phase_began", "actor": 1, "turn_number": 6, "payload": {"turn_number": 6, "active_seat": 1}},
		{"type": "start_phase_began", "actor": 0, "turn_number": 7, "payload": {"turn_number": 7, "active_seat": 0}},
		{"type": "start_phase_began", "actor": 1, "turn_number": 8, "payload": {"turn_number": 8, "active_seat": 1}},
		{"type": "start_phase_began", "actor": 0, "turn_number": 9, "payload": {"turn_number": 9, "active_seat": 0}},
		{"type": "start_phase_began", "actor": 1, "turn_number": 10, "payload": {"turn_number": 10, "active_seat": 1}},
		{
			"type": "player_eliminated",
			"actor": 1,
			"turn_number": 10,
			"payload": {"seat": 1, "reason": "life_zero"},
		},
	]
	var fake_engine := {
		"event_log": events,
		"state": {"players": [{"seat": 0}, {"seat": 1}], "card_instances": {"100": {"kind": "unit"}}},
	}
	var summary: Dictionary = BalanceMetricsScript.summarize(fake_engine)
	var game: Dictionary = summary["game_telemetry"]
	assert_eq(int(game.get("actions_taken", 0)), 5)
	assert_eq(int(game.get("player_turns", 0)), 10)
	assert_in_delta(float(game.get("actions_per_player_turn", 0.0)), 0.5, 0.0001)
	assert_eq(
		game.get("actions_by_type", {}) as Dictionary,
		{
			"deploy_unit": 1,
			"order_triggers": 1,
			"resolve_trigger": 1,
			"skip_blocks": 1,
			"start_match": 1,
		}
	)
	assert_eq(int(game.get("prompts", 0)), 3)
	assert_eq(int(game.get("decisions", 0)), 3)
	assert_eq(int((game.get("prompts_by_kind", {}) as Dictionary).get("ability_trigger", 0)), 1)
	assert_eq(int((game.get("prompts_by_kind", {}) as Dictionary).get("combat", 0)), 1)
	assert_eq(int((game.get("decisions_by_kind", {}) as Dictionary).get("trigger_order", 0)), 1)
	assert_eq(int(game.get("hidden_info_decisions", -1)), 0)
	assert_eq(int(game.get("triggers_fired", 0)), 1)
	assert_eq(int(game.get("units_deployed", 0)), 1)
	assert_eq(int((game.get("cards_played_by_type", {}) as Dictionary).get("unit", 0)), 1)
	assert_eq(int(game.get("processed_count", 0)), 1)
	assert_eq(int(game.get("combat_damage_to_player", 0)), 3)
	assert_eq(int(game.get("effect_damage_to_player", 0)), 2)
	assert_eq(int(game.get("life_lost", 0)), 1)
	assert_eq(int((game.get("life_lost_by_cause", {}) as Dictionary).get("effect", 0)), 1)
	assert_eq(int(game.get("tokens_created", 0)), 1)
	assert_eq(int(game.get("turns_without_attack", 0)), 8)
	assert_eq(int(game.get("stalled_turns", 0)), 6)
	assert_eq(int(game.get("turns_after_turn4", 0)), 6)
	assert_in_delta(float(game.get("stalled_turn_share", 0.0)), 1.0, 0.0001)
	assert_eq(int((game.get("units_on_battlefield_at_turn5", {}) as Dictionary).get("0", -9)), 1)
	assert_eq(int((game.get("units_on_battlefield_at_turn5", {}) as Dictionary).get("1", -9)), 0)
	assert_eq(int((game.get("board_units_by_turn_start", {}) as Dictionary).get("1", -1)), 0)
	assert_eq(int((game.get("board_units_by_turn_start", {}) as Dictionary).get("2", -1)), 2)
	assert_eq(int((game.get("board_units_by_turn_start", {}) as Dictionary).get("4", -1)), 1)
	assert_eq(int((game.get("board_unit_histogram", {}) as Dictionary).get("0", 0)), 1)
	assert_eq(int((game.get("board_unit_histogram", {}) as Dictionary).get("1", 0)), 7)
	assert_eq(int((game.get("board_unit_histogram", {}) as Dictionary).get("2", 0)), 2)
	assert_eq(int(game.get("peak_board_units", 0)), 2)
	assert_eq(int(game.get("first_elimination_round", -1)), 5)
	assert_eq(int(game.get("second_player_bonus_spent", -1)), 0)
	var seats: Dictionary = summary["seat_telemetry"]
	assert_eq(int((seats["0"] as Dictionary).get("actions_taken", 0)), 4)
	assert_eq(int((seats["1"] as Dictionary).get("actions_taken", 0)), 1)
	assert_eq(int((seats["0"] as Dictionary).get("turns_taken", 0)), 5)
	assert_eq(int((seats["0"] as Dictionary).get("peak_board_units", 0)), 2)
	assert_eq(int((seats["1"] as Dictionary).get("units_on_battlefield_at_turn5", -1)), 0)
	assert_eq(int((seats["1"] as Dictionary).get("life_lost", 0)), 1)
	var empty_summary: Dictionary = BalanceMetricsScript.summarize(
		{"event_log": [], "state": {"players": [], "card_instances": {}}}
	)
	var empty_game: Dictionary = empty_summary["game_telemetry"]
	assert_eq(int(empty_game.get("actions_taken", 0)), 0)
	assert_eq(int(empty_game.get("hidden_info_decisions", 0)), 0)
	assert_eq(int(empty_game.get("second_player_bonus_spent", 0)), 0)
	assert_eq(int(empty_game.get("first_elimination_round", -1)), -1)
	assert_true(empty_game.get("board_units_by_turn_start", {}) is Dictionary)


func test_balance_suite_faction_matrix_is_deterministic_and_alternates_first_player() -> void:
	var opts := {"bot": "random", "max_actions": 1500, "telemetry": true, "record_games": true}
	var a: Dictionary = BalanceSuiteScript.run_faction_matrix(11, 1, opts)
	var b: Dictionary = BalanceSuiteScript.run_faction_matrix(11, 1, opts)
	assert_true(a.get("ok", false), "faction matrix should complete: %s" % str(a.get("errors", [])))
	assert_eq(JSON.stringify(a), JSON.stringify(b), "seeded faction matrix must be reproducible")
	assert_eq(int(a.get("games_completed", 0)), 25)
	assert_eq(int(a["factions"].size()), 5)
	for faction in BalanceSuiteScript.FACTIONS:
		assert_eq(int(a["factions"][faction]["games"]), 10, "each faction should play 5*2 games")
	assert_eq(int(a["first_player"]["games"]), 25)
	assert_eq(
		(
			int(a["first_player"]["first_player_wins"])
			+ int(a["first_player"]["second_player_wins"])
			+ int(a["first_player"]["draws"])
		),
		int(a["first_player"]["games"]),
		"first-player totals must sum to games"
	)
	var manifest_counts := _manifest_counts()
	var expected_cards := int(manifest_counts.get("cards", -1))
	assert_eq(int(a["cards"].size()), expected_cards, "every content card should be represented in card stats")
	var coverage: Dictionary = a.get("coverage", {})
	assert_true(coverage.has("cards_total"), "coverage summary should exist")
	assert_eq(int(coverage.get("cards_total", 0)), expected_cards)
	assert_true(int(coverage.get("cards_drawn", 0)) > 0, "cards should be drawn in simulation")
	assert_true(int(a["mechanics"]["counters"]["draws"]) > 0, "mechanic counters should be aggregated")
	assert_true(a["mechanics"]["by_faction"]["industry"].has("counters"))
	var end_reasons: Dictionary = a.get("end_reasons", {})
	var end_total := 0
	for key in end_reasons.keys():
		end_total += int(end_reasons[key])
	assert_eq(end_total, 25, "every completed game must have an end reason")
	assert_true(a.has("turn_stats") and int(a["turn_stats"].get("count", 0)) == 25)
	assert_true(a.has("action_stats") and int(a["action_stats"].get("count", 0)) == 25)
	assert_true(int(a["turn_stats"].get("p90", 0)) >= int(a["turn_stats"].get("median", 0)))
	assert_true(a.has("deck_out_games"))
	var telemetry: Dictionary = a.get("telemetry", {})
	assert_true(not telemetry.is_empty(), "reset telemetry aggregate should be present")
	assert_eq(int(telemetry.get("games", 0)), 25)
	assert_true(int(telemetry.get("actions_taken", 0)) > 0, "actions should be recorded")
	assert_true(int(telemetry.get("player_turns", 0)) > 0, "player turns should be recorded")
	assert_true(float(telemetry.get("actions_per_player_turn", 0.0)) > 0.0)
	assert_true(telemetry.get("prompts_by_kind", {}) is Dictionary)
	assert_true(telemetry.get("decisions_by_kind", {}) is Dictionary)
	assert_true((telemetry.get("cards_played_by_type", {}) as Dictionary).has("unit"))
	assert_true(telemetry.get("by_seat", {}) is Dictionary)
	assert_true((telemetry.get("by_seat", {}) as Dictionary).has("0"))
	var seat_zero: Dictionary = (telemetry.get("by_seat", {}) as Dictionary)["0"]
	assert_eq(int(seat_zero.get("games", 0)), 25)
	assert_true(seat_zero.has("actions_per_player_turn"))
	assert_true(seat_zero.has("units_deployed_per_player_game"))
	assert_true(seat_zero.has("processed_per_own_turn"))
	assert_true(telemetry.get("board_units_by_turn_start", {}) is Dictionary)
	assert_true(telemetry.get("board_unit_histogram", {}) is Dictionary)
	assert_true(telemetry.get("units_on_battlefield_at_turn5_stats", {}) is Dictionary)
	assert_true(telemetry.get("first_elimination_round_stats", {}) is Dictionary)
	assert_true(telemetry.get("actions_per_player_turn_stats", {}) is Dictionary)
	assert_eq(int(telemetry.get("hidden_info_decisions", -1)), 0)
	assert_eq(
		int(telemetry.get("second_player_bonus_spent", -1)),
		50,
		"reset second-player initiative spends +1 capacity on each of two turns in all 25 games"
	)
	assert_true(telemetry.get("life_lost_by_cause", {}) is Dictionary)
	var records: Array = a.get("game_records", [])
	assert_eq(records.size(), 25, "record_games should emit one compact record per game")
	var first_record: Dictionary = records[0]
	for field in [
		"seed",
		"format",
		"matrix",
		"pod_id",
		"first_player_seat",
		"seats",
		"end_reason",
		"turns",
		"state_hash",
		"actions_taken",
		"actions_per_player_turn",
		"player_turns",
		"prompts_by_kind",
		"decisions_by_kind",
		"hidden_info_decisions",
		"triggers_fired",
		"units_deployed_by_seat",
		"cards_played_by_type",
		"processed_count_by_seat",
		"combat_damage_to_player",
		"effect_damage_to_player",
		"life_lost_by_cause",
		"tokens_created",
		"stalled_turns",
		"board_units_by_turn_start",
		"units_on_battlefield_at_turn5",
		"peak_board_units",
		"first_elimination_round",
		"second_player_bonus_spent",
		"seat_telemetry",
	]:
		assert_true(first_record.has(field), "game record missing %s" % field)
	assert_eq((first_record.get("seats", []) as Array).size(), 2)
	assert_true(int(first_record.get("actions_taken", 0)) >= 1)
	assert_true(first_record.get("seat_telemetry", {}) is Dictionary)
	assert_eq(int(first_record.get("hidden_info_decisions", -1)), 0)
	assert_eq(int(first_record.get("second_player_bonus_spent", -1)), 2, "first reset game spends both bonus turns")
	var card_with_draws: Dictionary = {}
	for card in a["cards"].values():
		if int(card.get("games_drawn", 0)) > 0:
			card_with_draws = card
			break
	assert_true(not card_with_draws.is_empty(), "intent-to-treat card drawn-game stats should be present")
	var drawn_games := int(card_with_draws.get("games_drawn", 0))
	var played_games := int(card_with_draws.get("games_played", 0))
	var deck_games := int(card_with_draws.get("games_in_deck", 0))
	assert_greater(drawn_games, 0, "sampled card should be drawn in some games")
	assert_greater(played_games, 0, "sampled card should be played in some games")
	assert_true(drawn_games <= deck_games, "drawn games cannot exceed games in deck")
	assert_true(played_games <= deck_games, "played games cannot exceed games in deck")


func test_balance_suite_run_all_covers_factions_leaders_and_doctrines() -> void:
	var opts := {
		"seed": 3,
		"bot": "random",
		"games_per_pairing": 1,
		"games_per_leader": 1,
		"games_per_doctrine": 1,
		"max_actions": 1500,
	}
	var result: Dictionary = BalanceSuiteScript.run_all(opts)
	assert_true(result.get("ok", false), "suite should run: %s" % str(result.get("errors", [])))
	var manifest_counts := _manifest_counts()
	var expected_cards := int(manifest_counts.get("cards", -1))
	var expected_factions := int(manifest_counts.get("factions", -1))
	var expected_leaders := int(manifest_counts.get("leaders", -1))
	var expected_doctrines := int(manifest_counts.get("doctrines", -1))
	var other_factions := maxi(0, expected_factions - 1)
	var fm: Dictionary = result["faction_matrix"]
	assert_eq(int(fm.get("games_completed", 0)), 25)
	assert_eq(int(fm.get("errors", []).size()), 0)
	var lm: Dictionary = result["leader_matrix"]
	assert_eq(int(lm.get("games_completed", 0)), expected_leaders * other_factions)
	assert_eq(int(lm.get("errors", []).size()), 0)
	assert_eq(int(lm["entries"].size()), expected_leaders, "all leaders measured")
	for leader in lm["entries"].values():
		assert_eq(int(leader["games"]), other_factions, "each leader should play every cross-faction matchup")
	var dm: Dictionary = result["doctrine_matrix"]
	assert_eq(int(dm.get("games_completed", 0)), expected_doctrines * other_factions)
	assert_eq(int(dm.get("errors", []).size()), 0)
	assert_eq(int(dm["entries"].size()), expected_doctrines, "all doctrines measured")
	for doctrine in dm["entries"].values():
		assert_eq(int(doctrine["games"]), other_factions, "each doctrine should play every cross-faction matchup")
	var formats_out: Dictionary = result.get("formats", {})
	assert_eq(formats_out.keys().size(), 7, "run_all should cover 1v1, 2v2, 3v3, and ffa3-6 by default")
	for format_id in ["2v2", "3v3"]:
		var section: Dictionary = formats_out.get(format_id, {})
		assert_true(section.get("ok", false), "%s section should succeed" % format_id)
		assert_eq((section.get("errors", []) as Array).size(), 0)
		var tfm: Dictionary = section.get("faction_matrix", {})
		var players := 4 if format_id == "2v2" else 6
		assert_eq(str(tfm.get("format", "")), format_id)
		assert_eq(int(tfm.get("player_count", 0)), players)
		assert_eq(int(tfm.get("games_requested", 0)), 10)
		assert_eq(int(tfm.get("games_completed", 0)), 10)
		assert_eq((tfm.get("teams", {}) as Dictionary).size(), 10)
		var team_games := 0
		for team in (tfm.get("teams", {}) as Dictionary).values():
			team_games += int((team as Dictionary).get("games", 0))
		assert_eq(team_games, 20, "each team composition should play twice per pod game")
		var faction_games := 0
		for faction_entry in (tfm.get("factions", {}) as Dictionary).values():
			faction_games += int((faction_entry as Dictionary).get("games", 0))
		assert_eq(faction_games, 10 * players, "faction seat appearances should match seats")
		var leader_games := 0
		for leader_entry in (tfm.get("leaders", {}) as Dictionary).values():
			var games := int((leader_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Leaders should be rotated across team seats" % format_id)
			leader_games += games
		assert_eq(leader_games, int(tfm.get("games_completed", 0)) * players, "every seat has a Leader attribution")
		var doctrine_games := 0
		for doctrine_entry in (tfm.get("doctrines", {}) as Dictionary).values():
			var games := int((doctrine_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Doctrines should be rotated across team seats" % format_id)
			doctrine_games += games
		assert_eq(doctrine_games, int(tfm.get("games_completed", 0)) * players, "every seat has a Doctrine attribution")
		assert_eq(int((tfm.get("first_player", {}) as Dictionary).get("games", 0)), 10)
		assert_eq((tfm.get("cards", {}) as Dictionary).size(), expected_cards)
		assert_true(int(tfm.get("total_turns", 0)) > 0)
	for format_id in ["ffa3", "ffa4", "ffa5", "ffa6"]:
		var section: Dictionary = formats_out.get(format_id, {})
		assert_true(section.get("ok", false), "%s section should succeed" % format_id)
		assert_eq((section.get("errors", []) as Array).size(), 0)
		var tfm: Dictionary = section.get("faction_matrix", {})
		var players := int(format_id.substr(3))
		var expected_games := 10 if format_id == "ffa3" else 5
		assert_eq(str(tfm.get("format", "")), format_id)
		assert_eq(int(tfm.get("player_count", 0)), players)
		assert_eq(int(tfm.get("games_requested", 0)), expected_games)
		assert_eq(int(tfm.get("games_completed", 0)), expected_games)
		assert_eq((tfm.get("teams", {}) as Dictionary).size(), 0, "FFA has no team compositions")
		var faction_games := 0
		for faction_entry in (tfm.get("factions", {}) as Dictionary).values():
			faction_games += int((faction_entry as Dictionary).get("games", 0))
		assert_eq(faction_games, expected_games * players)
		var leader_games := 0
		for leader_entry in (tfm.get("leaders", {}) as Dictionary).values():
			var games := int((leader_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Leaders should be rotated across seats" % format_id)
			leader_games += games
		assert_eq(leader_games, expected_games * players)
		var doctrine_games := 0
		for doctrine_entry in (tfm.get("doctrines", {}) as Dictionary).values():
			var games := int((doctrine_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Doctrines should be rotated across seats" % format_id)
			doctrine_games += games
		assert_eq(doctrine_games, expected_games * players)
		assert_eq(int((tfm.get("first_player", {}) as Dictionary).get("games", 0)), expected_games)
		assert_eq((tfm.get("cards", {}) as Dictionary).size(), expected_cards)
		assert_true(int(tfm.get("total_turns", 0)) > 0)
