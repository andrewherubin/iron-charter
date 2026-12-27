extends "res://tests/framework/test_case.gd"
## Deterministic tests for balance simulation telemetry and aggregation.

const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const BalanceFormatsScript = preload("res://src/sim/balance_formats.gd")
const BalanceSuiteScript = preload("res://src/sim/balance_suite.gd")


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
			{"type": "card_processed", "actor": 0, "payload": {"card_id": "ind_card_01"}},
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
			{"type": "combat_damage_to_player", "actor": 0, "payload": {"damage": 3}},
			{"type": "combat_damage_to_unit", "actor": 0, "payload": {"damage": 2}},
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
			{"type": "card_discarded_random", "actor": 0, "payload": {"seat": 1, "card_id": "mil_card_01"}},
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
	assert_eq(int(a["cards"].size()), 56, "every content card should be represented in card stats")
	var coverage: Dictionary = a.get("coverage", {})
	assert_true(coverage.has("cards_total"), "coverage summary should exist")
	assert_eq(int(coverage.get("cards_total", 0)), 56)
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
	var records: Array = a.get("game_records", [])
	assert_eq(records.size(), 25, "record_games should emit one compact record per game")
	var first_record: Dictionary = records[0]
	for field in [
		"seed", "format", "matrix", "pod_id", "first_player_seat", "seats", "end_reason", "turns", "state_hash"
	]:
		assert_true(first_record.has(field), "game record missing %s" % field)
	assert_eq((first_record.get("seats", []) as Array).size(), 2)
	var card_with_draws: Dictionary = {}
	for card in a["cards"].values():
		if int(card.get("games_drawn", 0)) > 0:
			card_with_draws = card
			break
	assert_true(not card_with_draws.is_empty(), "intent-to-treat card drawn-game stats should be present")
	assert_true(int(card_with_draws.get("games_drawn", 0)) >= int(card_with_draws.get("games_played", 0)))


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
	var fm: Dictionary = result["faction_matrix"]
	assert_eq(int(fm.get("games_completed", 0)), 25)
	assert_eq(int(fm.get("errors", []).size()), 0)
	var lm: Dictionary = result["leader_matrix"]
	assert_eq(int(lm.get("games_completed", 0)), 40)
	assert_eq(int(lm.get("errors", []).size()), 0)
	assert_eq(int(lm["entries"].size()), 10, "all leaders measured")
	for leader in lm["entries"].values():
		assert_eq(int(leader["games"]), 4, "each leader should play 4 cross-faction games")
	var dm: Dictionary = result["doctrine_matrix"]
	assert_eq(int(dm.get("games_completed", 0)), 40)
	assert_eq(int(dm.get("errors", []).size()), 0)
	assert_eq(int(dm["entries"].size()), 10, "all doctrines measured")
	for doctrine in dm["entries"].values():
		assert_eq(int(doctrine["games"]), 4, "each doctrine should play 4 cross-faction games")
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
		assert_eq(leader_games, 10 * players, "every seat has a Leader attribution")
		var doctrine_games := 0
		for doctrine_entry in (tfm.get("doctrines", {}) as Dictionary).values():
			var games := int((doctrine_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Doctrines should be rotated across team seats" % format_id)
			doctrine_games += games
		assert_eq(doctrine_games, 10 * players, "every seat has a Doctrine attribution")
		assert_eq(int((tfm.get("first_player", {}) as Dictionary).get("games", 0)), 10)
		assert_eq((tfm.get("cards", {}) as Dictionary).size(), 56)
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
		assert_eq((tfm.get("cards", {}) as Dictionary).size(), 56)
		assert_true(int(tfm.get("total_turns", 0)) > 0)
