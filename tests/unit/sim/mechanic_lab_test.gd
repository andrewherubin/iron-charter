extends "res://tests/framework/test_case.gd"
## Mechanic lab lane + anti-stall scorecard / mechanic-fire telemetry tests (WP0.1/WP0.2).

const ContentDBScript = preload("res://src/content/content_db.gd")
const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const MechanicLabScript = preload("res://src/sim/mechanic_lab.gd")
const MechanicScorecardScript = preload("res://src/sim/mechanic_scorecard.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")


func test_lab_content_loads_isolated_from_live_content() -> void:
	var lab: Dictionary = ContentDBScript.load_lab_content("lab-01")
	assert_true(bool(lab.get("ok", false)), "lab content loads: %s" % str(lab.get("error", "")))
	assert_eq(str(lab.get("lane", "")), "lab")
	assert_eq(str((lab.get("generation", {}) as Dictionary).get("id", "")), "lab-01")
	assert_eq((lab.get("cards", []) as Array).size(), 10, "10 lab smoke cards")
	assert_eq((lab.get("leaders", []) as Array).size(), 2)
	assert_eq((lab.get("doctrines", []) as Array).size(), 2)
	assert_true((lab.get("formats", {}) as Dictionary).has("lab_skirmish"), "lab format loaded")
	assert_false((lab.get("formats", {}) as Dictionary).has("standard"), "live formats not merged into lab content")
	var mechanics_by_card: Dictionary = lab.get("mechanics_by_card", {})
	assert_true(
		(mechanics_by_card.get("lab_gov_u_notary", []) as Array).has("lab_token_creation"),
		"design.mechanics tags survive compile/load",
	)
	var live: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(bool(live.get("ok", false)), "live content still loads")
	assert_eq((live.get("cards", []) as Array).size(), 75, "live gen-01 pool untouched")
	assert_false((live.get("formats", {}) as Dictionary).has("lab_skirmish"), "lab formats isolated from live")
	for raw_card in live.get("cards", []):
		assert_false(str((raw_card as Dictionary).get("id", "")).begins_with("lab_"), "no lab ids in live pool")
	assert_true(str(lab.get("content_hash", "")) != str(live.get("content_hash", "")), "distinct hashes")
	var bad_lab: Dictionary = ContentDBScript.load_lab_content("gen-01")
	assert_false(bool(bad_lab.get("ok", true)), "lab loader only accepts lab-01")


func test_lab_probe_covers_every_lab_card_leader_doctrine_and_ability() -> void:
	var result: Dictionary = MechanicLabScript.run_probe({})
	assert_true(bool(result.get("ok", false)), "lab probe passes: %s" % str(result.get("errors", [])))
	assert_eq(str(result.get("generation", "")), "lab-01")
	assert_eq(str(result.get("lane", "")), "lab")
	var coverage: Dictionary = result.get("coverage", {})
	assert_true(bool(coverage.get("all_covered", false)), "lab coverage all_covered")
	assert_eq(int(coverage.get("cards_total", 0)), 10)
	assert_eq(int(coverage.get("cards_probed", 0)), 10)
	assert_eq(int(coverage.get("leaders_total", 0)), 2)
	assert_eq(int(coverage.get("leaders_probed", 0)), 2)
	assert_eq(int(coverage.get("doctrines_total", 0)), 2)
	assert_eq(int(coverage.get("doctrines_probed", 0)), 2)
	assert_true(int(coverage.get("abilities_total", 0)) > 0, "lab abilities probed")
	assert_eq(
		int(coverage.get("abilities_measured", 0)),
		int(coverage.get("abilities_total", 0)),
		"every lab ability measured",
	)
	assert_eq((result.get("errors", []) as Array).size(), 0, "no probe errors")


func test_lab_simulation_is_deterministic_and_emits_scorecard() -> void:
	var options := {"games": 2, "seed": 23, "verify_determinism": true, "max_actions": 1500}
	var first: Dictionary = MechanicLabScript.run_sim(options)
	assert_true(bool(first.get("ok", false)), "lab sim passes: %s" % str(first.get("errors", [])))
	assert_eq(str(first.get("generation", "")), "lab-01")
	var det: Dictionary = first.get("determinism", {})
	assert_eq(int(det.get("games_verified", 0)), 2)
	assert_eq((det.get("mismatches", []) as Array).size(), 0, "replayed lab games match state hashes")
	assert_eq((first.get("games", []) as Array).size(), 2)
	var second: Dictionary = MechanicLabScript.run_sim(options)
	assert_true(bool(second.get("ok", false)))
	assert_eq(JSON.stringify(first), JSON.stringify(second), "same lab seed/config yields identical JSON")
	var scorecard: Dictionary = first.get("scorecard", {})
	assert_eq(str(scorecard.get("schema", "")), "mechanic-scorecard/v1")
	assert_eq(int(scorecard.get("games", 0)), 2)
	var metrics: Dictionary = scorecard.get("metrics", {})
	var turns: Dictionary = metrics.get("turns", {})
	for key in ["mean", "median", "p90"]:
		assert_true(turns.has(key), "turns metric includes %s" % key)
	assert_true((metrics.get("player_turns", {}) as Dictionary).has("mean"), "player-turn stats")
	for key in [
		"deck_out_share",
		"end_reasons",
		"stalled_turn_share",
		"turns_without_attack_share",
		"units_deployed_per_player_game",
		"processed_per_own_turn",
		"attacks_per_game",
		"blocks_per_game",
		"combat_damage_share",
		"effect_damage_share",
		"life_loss_share",
		"tokens_per_player_game",
		"peak_board_units_mean",
		"first_elimination_round_mean",
		"prompts_per_player_turn",
		"decisions_per_player_turn",
	]:
		assert_true(metrics.has(key), "scorecard metric %s present" % key)
	var blocks: Dictionary = metrics.get("blocks", {})
	for key2 in ["block_assignments", "chump_blocks", "chump_block_share", "buckets"]:
		assert_true(blocks.has(key2), "block outcome metric %s present" % key2)
	var option: Dictionary = metrics.get("option_telemetry", {})
	assert_true(bool(option.get("present", false)), "legal-option telemetry collected")
	assert_true(int(option.get("decision_points", 0)) > 0)
	assert_true(int(option.get("development_turns", 0)) > 0)
	assert_true(int(option.get("legal_actions_max", 0)) > 0)
	assert_true(option.has("development_turns_ge2_share"), "decision-density share present")
	var mechanics: Dictionary = scorecard.get("mechanics", {})
	var by_tag: Dictionary = mechanics.get("by_tag", {})
	assert_true(by_tag.has("lab_token_engine"), "mechanic tag telemetry aggregated")
	assert_true(int((by_tag.get("lab_token_engine", {}) as Dictionary).get("fires", 0)) > 0)
	for key3 in ["triggered_by_source", "activated_by_source", "keywords_fired", "ops_resolved", "counter_added"]:
		assert_true(mechanics.has(key3), "mechanic-fire telemetry %s present" % key3)
	var advisory: Dictionary = scorecard.get("advisory", {})
	assert_true(str(advisory.get("status", "")) in ["pass", "warn", "screen"])
	assert_true((advisory.get("checks", []) as Array).size() > 0, "advisory checks reported")
	assert_true(str(advisory.get("disclaimer", "")) != "", "advisory disclaimer present")


func test_scorecard_synthetic_blocks_and_mechanic_fire_extraction() -> void:
	var result := {
		"ok": true,
		"seed": 99,
		"turn_number": 4,
		"actions": 10,
		"is_draw": false,
		"winner_seat": 0,
		"end_reason": "life_zero",
		"seat_end_reasons": {"1": "life_zero"},
		"deck_out": false,
		"seats": [{"primary_faction": "government"}, {"primary_faction": "military"}],
		"telemetry":
		{
			"game_telemetry":
			{
				"player_turns": 4,
				"actions_taken": 10,
				"prompts": 2,
				"decisions": 1,
				"units_deployed": 2,
				"processed_count": 1,
				"combat_damage_to_player": 3,
				"effect_damage_to_player": 0,
				"life_lost": 1,
				"tokens_created": 2,
				"turns_after_turn4": 2,
				"stalled_turns": 1,
				"turns_without_attack": 1,
				"stalled_turn_share": 0.5,
				"turns_without_attack_share": 0.25,
				"prompts_by_kind": {"pay_cost": 1, "combat": 1},
				"decisions_by_kind": {"pay_cost": 1},
				"life_lost_by_cause": {"debt": 1},
				"peak_board_units": 4,
				"units_on_battlefield_at_turn5": {"0": 2},
				"first_elimination_round": 2,
				"board_units_by_turn_start": {"1": 0, "2": 2},
				"hidden_info_decisions": 0,
				"second_player_bonus_spent": 2,
			},
			"counters":
			{
				"attackers_declared": 1,
				"attacker_count": 3,
				"blockers_assigned": 3,
			},
		},
		"events":
		[
			{"type": "card_played", "payload": {"card_id": "lab_gov_u_notary"}},
			{
				"type": "ability_trigger_resolved",
				"payload": {"card_id": "lab_gov_u_assessor", "ability_index": 0, "trigger": "unit_attacks"},
			},
			{
				"type": "ability_activated",
				"payload": {"card_id": "lab_gov_i_ledger_office", "ability_index": 0},
			},
			{"type": "doctrine_activated", "payload": {"doctrine_id": "lab_gov_d_ledger"}},
			{"type": "operation_resolved", "payload": {"card_id": "lab_op_fixture", "trigger": "attacked"}},
			{"type": "counter_added", "payload": {"counter_id": "debt", "amount": 2}},
			{"type": "counter_removed", "payload": {"counter_id": "ward", "amount": 1}},
			{"type": "counter_moved", "payload": {"counter_id": "+1/+1", "amount": 1}},
			{"type": "status_added", "payload": {"status_id": "pinned"}},
			{"type": "attackers_declared", "payload": {"declarations": []}},
			{
				"type": "blockers_assigned",
				"payload":
				{
					"assignments":
					[
						{"blocker_instance_id": 20, "attacker_instance_id": 10},
						{"blocker_instance_id": 21, "attacker_instance_id": 11},
						{"blocker_instance_id": 22, "attacker_instance_id": 12},
					]
				},
			},
			{
				"type": "damage_dealt",
				"payload":
				{
					"kind": "combat",
					"target_kind": "player",
					"attacker_instance_id": 10,
					"amount": 2,
					"target_seat": 1,
				},
			},
			{"type": "unit_destroyed", "payload": {"instance_id": 20, "source_reason": "lethal"}},
			{"type": "unit_destroyed", "payload": {"instance_id": 21, "source_reason": "lethal"}},
			{"type": "unit_destroyed", "payload": {"instance_id": 11, "source_reason": "lethal"}},
			{"type": "unit_destroyed", "payload": {"instance_id": 12, "source_reason": "lethal"}},
			{"type": "combat_resolved", "payload": {}},
		],
	}
	var context := {
		"mechanics_by_card":
		{
			"lab_gov_u_notary": ["lab_token_creation"],
			"lab_gov_u_assessor": ["lab_debt_tax"],
			"lab_gov_i_ledger_office": ["lab_debt_tax"],
			"lab_gov_d_ledger": ["lab_token_engine"],
		},
		"keyword_refs_by_card": {"lab_gov_u_notary": ["muster"]},
		"ability_meta":
		{
			"lab_gov_u_assessor#0": {"keyword_id": "assess", "ops": ["add_counter"]},
			"lab_gov_i_ledger_office#0": {"ops": ["add_counter"]},
			"lab_gov_d_ledger#0": {"ops": ["modify_stats"]},
			"lab_op_fixture#0": {"ops": ["create_token"]},
		},
	}
	var record: Dictionary = MechanicScorecardScript.from_match_result(result, context)
	assert_true(bool(record.get("ok", false)))
	assert_eq(int(record.get("turns", 0)), 4)
	assert_eq(int(record.get("player_turns", 0)), 4)
	assert_eq(float(record.get("stalled_turn_share", 0.0)), 0.5)
	assert_eq(int(record.get("blocks_assigned", 0)), 3)
	assert_eq(float(record.get("combat_damage_share", 0.0)), 0.75, "3 combat / (3 combat + 1 life loss)")
	assert_eq(float(record.get("life_loss_share", 0.0)), 0.25)
	var blocks: Dictionary = record.get("block_stats", {})
	assert_eq(int(blocks.get("block_assignments", 0)), 3)
	assert_eq(int(blocks.get("chump_blocks", 0)), 1, "blocker died, attacker survived")
	assert_eq(int(blocks.get("trades", 0)), 1, "both died")
	assert_eq(int(blocks.get("attacker_kills", 0)), 1, "attacker died, blocker survived")
	assert_eq(int(blocks.get("attacker_leaked_blocks", 0)), 1, "blocked attacker dealt player damage")
	assert_eq(int(blocks.get("blocked_no_player_damage_blocks", 0)), 2)
	assert_eq((blocks.get("buckets", {}) as Dictionary).get("neither_died", -1), 0)
	var fire: Dictionary = record.get("mechanic_fire", {})
	assert_eq(int((fire.get("activated_by_source", {}) as Dictionary).get("lab_gov_i_ledger_office#0", 0)), 1)
	assert_eq(int((fire.get("triggered_by_source", {}) as Dictionary).get("lab_gov_u_assessor#0", 0)), 1)
	assert_eq(int((fire.get("doctrines_activated", {}) as Dictionary).get("lab_gov_d_ledger", 0)), 1)
	assert_eq(int((fire.get("operations_resolved", {}) as Dictionary).get("lab_op_fixture", 0)), 1)
	assert_eq(int((fire.get("counter_added", {}) as Dictionary).get("debt", 0)), 2)
	assert_eq(int((fire.get("counter_removed", {}) as Dictionary).get("ward", 0)), 1)
	assert_eq(int((fire.get("counter_moved", {}) as Dictionary).get("+1/+1", 0)), 1)
	assert_eq(int((fire.get("status_added", {}) as Dictionary).get("pinned", 0)), 1)
	assert_eq(int((fire.get("ops_resolved", {}) as Dictionary).get("add_counter", 0)), 2)
	assert_eq(int((fire.get("ops_resolved", {}) as Dictionary).get("create_token", 0)), 1)
	assert_eq(int((fire.get("ops_resolved", {}) as Dictionary).get("modify_stats", 0)), 1)
	assert_eq(int((fire.get("keywords_fired", {}) as Dictionary).get("assess", 0)), 1)
	assert_eq(int((fire.get("keywords_played", {}) as Dictionary).get("muster", 0)), 1)
	var tag_fires: Dictionary = fire.get("mechanic_fires", {})
	assert_eq(int(tag_fires.get("lab_token_creation", 0)), 1)
	assert_eq(int(tag_fires.get("lab_debt_tax", 0)), 2)
	assert_eq(int(tag_fires.get("lab_token_engine", 0)), 1)
	var event_counts: Dictionary = fire.get("event_counts", {})
	assert_eq(int(event_counts.get("combat_resolved", 0)), 1)
	assert_eq(int((fire.get("trigger_events", {}) as Dictionary).get("card_played", 0)), 1)


func test_scorecard_advisory_flags_pass_warn_and_screen_thresholds() -> void:
	var bad_metrics := {
		"games": 4,
		"turns_mean": 19.0,
		"deck_out_share": 0.1,
		"stalled_turn_share": 0.5,
		"turns_after_turn4": 8,
		"prompts_per_player_turn": 4.0,
		"option_telemetry": {"present": true, "legal_actions_max": 25},
	}
	var bad_adv: Dictionary = MechanicScorecardScript.evaluate_flags(
		bad_metrics, {"dead_tag": {"fires": 0, "games_with_fire": 0, "fire_rate": 0.0}}
	)
	assert_eq(str(bad_adv.get("status", "")), "screen")
	var by_id := {}
	for raw_check in bad_adv.get("checks", []):
		by_id[str((raw_check as Dictionary).get("id", ""))] = str((raw_check as Dictionary).get("status", ""))
	assert_eq(str(by_id.get("stalled_turn_share", "")), "screen")
	assert_eq(str(by_id.get("turns_mean", "")), "screen")
	assert_eq(str(by_id.get("deck_out_share", "")), "screen")
	assert_eq(str(by_id.get("prompt_rate_per_player_turn", "")), "screen")
	assert_eq(str(by_id.get("legal_options_max", "")), "warn")
	assert_eq(str(by_id.get("mechanic_fire:dead_tag", "")), "screen")
	var good_metrics := {
		"games": 4,
		"turns_mean": 13.0,
		"deck_out_share": 0.0,
		"stalled_turn_share": 0.1,
		"turns_after_turn4": 8,
		"prompts_per_player_turn": 1.0,
		"option_telemetry": {"present": true, "legal_actions_max": 5},
	}
	var good_adv: Dictionary = MechanicScorecardScript.evaluate_flags(
		good_metrics, {"live_tag": {"fires": 5, "games_with_fire": 4, "fire_rate": 1.0}}
	)
	assert_eq(str(good_adv.get("status", "")), "pass")


func test_optional_pay_ablation_policy_changes_decision_response() -> void:
	var decision := {
		"decision_id": 3,
		"kind": "pay_cost",
		"seat": 0,
		"prompt": "Pay 2 Military to have friendly units get +1/+1 until end of turn?",
		"options": [],
		"cost": [{"type": "resources", "generic": 0, "pips": {"military": 2}}],
		"context": {},
	}
	var view := {
		"pending_decisions": [decision],
		"pending_decision": {},
		"phase": 3,
		"players": [{"seat": 0, "life": 20, "primary_faction": "military"}],
		"you": {"seat": 0, "life": 20, "primary_faction": "military"},
	}
	var pay_action := {
		"type": "answer_decision",
		"actor": 0,
		"payload": {"decision_id": 3, "response": {"pay": true, "payment": {}}},
	}
	var decline_action := {
		"type": "answer_decision",
		"actor": 0,
		"payload": {"decision_id": 3, "response": {"pay": false}},
	}
	var candidates := [pay_action, decline_action]
	var always_pick: Dictionary = HeuristicBotScript.choose_action(view, candidates, 0, {"optional_pay": "always"})
	var never_pick: Dictionary = HeuristicBotScript.choose_action(view, candidates, 0, {"optional_pay": "never"})
	var default_a: Dictionary = HeuristicBotScript.choose_action(view, candidates, 0)
	var default_b: Dictionary = HeuristicBotScript.choose_action(view, candidates, 0, {})
	assert_true(bool((always_pick.get("payload", {}) as Dictionary).get("response", {}).get("pay", false)))
	assert_false(bool((never_pick.get("payload", {}) as Dictionary).get("response", {}).get("pay", true)))
	assert_eq(JSON.stringify(default_a), JSON.stringify(default_b), "default policy unchanged/deterministic")


func test_combat_ablation_policies_change_lab_sim_pacing_deterministically() -> void:
	var base_options := {"games": 2, "seed": 11, "max_actions": 1500}
	var default_result: Dictionary = MechanicLabScript.run_sim(base_options)
	var never_attack_options := base_options.duplicate(true)
	never_attack_options["bot_options"] = {"attack_policy": "never_attack", "block_policy": "never_block"}
	var ablated: Dictionary = MechanicLabScript.run_sim(never_attack_options)
	var ablated_repeat: Dictionary = MechanicLabScript.run_sim(never_attack_options)
	assert_true(bool(default_result.get("ok", false)), "default lab sim passes")
	assert_true(bool(ablated.get("ok", false)), "ablated lab sim passes")
	assert_eq(JSON.stringify(ablated), JSON.stringify(ablated_repeat), "ablation run is deterministic")
	var default_metrics: Dictionary = (default_result.get("scorecard", {}) as Dictionary).get("metrics", {})
	var ablated_metrics: Dictionary = (ablated.get("scorecard", {}) as Dictionary).get("metrics", {})
	assert_true(
		float(ablated_metrics.get("stalled_turn_share", 0.0)) > float(default_metrics.get("stalled_turn_share", 0.0)),
		"never_attack ablation increases stalled-turn share on the same seeds",
	)
	assert_eq(
		int((ablated_metrics.get("blocks", {}) as Dictionary).get("block_assignments", -1)),
		0,
		"never_block ablation eliminates block assignments",
	)


func test_batch_runner_option_telemetry_and_event_log_are_opt_in() -> void:
	var content: Dictionary = ContentDBScript.load_lab_content("lab-01")
	var deck: Dictionary = ContentDBScript.load_deck_file("res://data/lab/compiled/dev/decks/lab_gov_skirmish.json")
	assert_true(not deck.is_empty(), "lab deck fixture loads")
	var seats := [
		{"name": "P0", "faction": "government", "deck_def": deck},
		{"name": "P1", "faction": "government", "deck_def": deck},
	]
	var plain: Dictionary = BatchRunnerScript.run_match(
		5, seats, {"bot": "heuristic", "max_actions": 1500, "telemetry": true}, content
	)
	assert_true(bool(plain.get("ok", false)), "plain lab match runs: %s" % str(plain.get("error", "")))
	assert_false(plain.has("option_telemetry"), "option telemetry is opt-in")
	assert_false(plain.has("events"), "event log capture is opt-in")
	var instrumented: Dictionary = (
		BatchRunnerScript
		. run_match(
			5,
			seats,
			{
				"bot": "heuristic",
				"max_actions": 1500,
				"telemetry": true,
				"option_telemetry": true,
				"include_event_log": true,
			},
			content
		)
	)
	assert_true(bool(instrumented.get("ok", false)))
	assert_true(
		str(instrumented.get("state_hash", "")) == str(plain.get("state_hash", "")),
		"option instrumentation does not change match outcome hash",
	)
	var opt: Dictionary = instrumented.get("option_telemetry", {})
	assert_true(int(opt.get("decision_points", 0)) > 0)
	assert_true(int(opt.get("development_turns", 0)) > 0)
	assert_true(int(opt.get("legal_actions_max", 0)) > 0)
	assert_true((instrumented.get("events", []) as Array).size() > 0, "event log returned when requested")
