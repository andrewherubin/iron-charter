class_name ScenarioProbe
extends RefCounted
## Scenario-driven balance probe suite. Exercises every Gen-1 card, Leader,
## Doctrine, ability, effect op, trigger, scope, and duration in deterministic
## synthetic board states and records measurable impact deltas.
## Uses only public legal actions for play/activate flows; triggered abilities
## are fired through the engine trigger system so each trigger can be isolated.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const ScenarioMetricsScript = preload("res://src/sim/scenario_metrics.gd")
const ResetHookProbesScript = preload("res://src/sim/reset_hook_probes.gd")
const LaunchMechanicProbesScript = preload("res://src/sim/launch_mechanic_probes.gd")
const ProbeHelpers = preload("res://src/sim/scenario_probe_helpers.gd")

const PLAYER_SEAT := 0
const OPPONENT_SEAT := 1
const FILLER_CARD_ID := "scenario_filler"


static func run_all(options: Dictionary = {}) -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	if not content.get("ok", false):
		return {
			"ok": false,
			"error": "CONTENT_LOAD_FAILED",
			"errors": [{"error": "CONTENT_LOAD_FAILED"}],
		}
	var cards_out: Dictionary = {}
	var leaders_out: Dictionary = {}
	var doctrines_out: Dictionary = {}
	var abilities_out: Dictionary = {}
	var errors: Array = []
	var event_totals: Dictionary = BalanceMetricsScript.new_counters()
	for raw_card in content.get("cards", []):
		if not (raw_card is Dictionary):
			continue
		var card_def: Dictionary = raw_card
		var result := _probe_card(card_def, content)
		cards_out[str(card_def.get("id", ""))] = result
		_collect_probe(result, abilities_out, event_totals, errors)
	for raw_leader in content.get("leaders", []):
		if not (raw_leader is Dictionary):
			continue
		var leader_def: Dictionary = raw_leader
		var result2 := _probe_leader(leader_def, content)
		leaders_out[str(leader_def.get("id", ""))] = result2
		_collect_probe(result2, abilities_out, event_totals, errors)
	for raw_doctrine in content.get("doctrines", []):
		if not (raw_doctrine is Dictionary):
			continue
		var doctrine_def: Dictionary = raw_doctrine
		var result3 := _probe_doctrine(doctrine_def, content)
		doctrines_out[str(doctrine_def.get("id", ""))] = result3
		_collect_probe(result3, abilities_out, event_totals, errors)
	var decision_probes := run_decision_probes()
	var keyword_probes := run_keyword_probes()
	var hook_probes := ScenarioProbeHooks.run()
	if not bool(hook_probes.get("ok", false)):
		for raw_hook_error in hook_probes.get("errors", []):
			errors.append(raw_hook_error)
	var reset_hook_probes := run_reset_hook_probes()
	if not bool(reset_hook_probes.get("ok", false)):
		for raw_reset_hook_error in reset_hook_probes.get("errors", []):
			errors.append(raw_reset_hook_error)
	var combat_probes := run_combat_extension_probes()
	if not bool(combat_probes.get("ok", false)):
		for raw_error in combat_probes.get("errors", []):
			errors.append(raw_error)
	var launch_probes := run_launch_mechanic_probes()
	if not bool(launch_probes.get("ok", false)):
		for raw_launch_error in launch_probes.get("errors", []):
			errors.append(raw_launch_error)
	var dev_probes := run_dev_content_probes()
	if not bool(dev_probes.get("ok", false)):
		for raw_dev_error in dev_probes.get("errors", []):
			errors.append(raw_dev_error)
	var dev_content: Dictionary = dev_probes.get("content", {})
	var vocab_options: Dictionary = options.duplicate(true)
	var exercised_kinds: Array = []
	for raw_kind in (decision_probes.get("results", {}) as Dictionary).keys():
		var probe_result = (decision_probes.get("results", {}) as Dictionary)[raw_kind]
		if probe_result is Dictionary and bool((probe_result as Dictionary).get("ok", false)):
			exercised_kinds.append(str(raw_kind))
	vocab_options["decision_probes_exercised"] = exercised_kinds
	vocab_options["ast_nodes_exercised"] = decision_probes.get("ast_nodes_exercised", [])
	vocab_options["keyword_probes_exercised"] = keyword_probes.get("keywords_exercised", [])
	vocab_options["launch_keywords_exercised"] = launch_probes.get("keywords_exercised", [])
	vocab_options["launch_ops_exercised"] = launch_probes.get("ops_exercised", [])
	var mechanics := ScenarioProbeVocab.mechanics_summary(content, abilities_out, event_totals, vocab_options)
	mechanics["dev_content"] = LaunchCoverage.content_coverage_summary(
		dev_content, dev_probes.get("abilities", {}), dev_probes
	)
	var launch_coverage := LaunchCoverage.launch_coverage_manifest(vocab_options, mechanics)
	mechanics["launch_coverage"] = launch_coverage
	if not bool(decision_probes.get("ok", false)):
		for raw_error in decision_probes.get("errors", []):
			errors.append(raw_error)
	if not bool(keyword_probes.get("ok", false)):
		for raw_error in keyword_probes.get("errors", []):
			errors.append(raw_error)
	if not bool(launch_coverage.get("all_covered", false)) and errors.is_empty():
		errors.append({"source_id": "launch_coverage", "error": "LAUNCH_COVERAGE_INCOMPLETE"})
	return {
		"ok": errors.is_empty(),
		"error": "" if errors.is_empty() else "SCENARIO_ERRORS",
		"cards": cards_out,
		"leaders": leaders_out,
		"doctrines": doctrines_out,
		"abilities": abilities_out,
		"dev_cards": dev_probes.get("cards", {}),
		"dev_leaders": dev_probes.get("leaders", {}),
		"dev_doctrines": dev_probes.get("doctrines", {}),
		"dev_abilities": dev_probes.get("abilities", {}),
		"decision_probes": decision_probes,
		"keyword_probes": keyword_probes,
		"hook_probes": hook_probes,
		"reset_hook_probes": reset_hook_probes,
		"combat_extension_probes": combat_probes,
		"launch_mechanic_probes": launch_probes,
		"dev_content_probes": dev_probes,
		"mechanics": mechanics,
		"errors": errors,
	}


static func _collect_probe(
	result: Dictionary, abilities_out: Dictionary, event_totals: Dictionary, errors: Array
) -> void:
	for raw_ability in result.get("abilities", []):
		if raw_ability is Dictionary:
			var ability: Dictionary = raw_ability
			var ability_out := {
				"id": str(ability.get("id", "")),
				"source_id": str(ability.get("source_id", "")),
				"source_kind": str(ability.get("source_kind", "")),
				"ability_index": int(ability.get("ability_index", -1)),
				"kind": str(ability.get("kind", "")),
				"trigger": str(ability.get("trigger", "")),
				"timing": str(ability.get("timing", "")),
				"effects": ability.get("effects", []),
				"measured": bool(ability.get("measured", false)),
				"error": str(ability.get("error", "")),
			}
			if ability.has("source_zone"):
				ability_out["source_zone"] = str(ability.get("source_zone", "battlefield"))
			abilities_out[str(ability.get("id", ""))] = ability_out
	var counters = result.get("counters", {})
	if counters is Dictionary:
		for key in BalanceMetricsScript.COUNTER_KEYS:
			event_totals[key] = int(event_totals.get(key, 0)) + int((counters as Dictionary).get(key, 0))
	if not bool(result.get("ok", false)):
		var error_entry := {
			"source_id": str(result.get("source_id", "")),
			"source_kind": str(result.get("source_kind", "")),
			"error": str(result.get("error", "PROBE_FAILED")),
		}
		errors.append(error_entry)


static func _probe_card(card_def: Dictionary, content: Dictionary) -> Dictionary:
	var card_id := str(card_def.get("id", ""))
	var kind := str(card_def.get("type", ""))
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(card_def, content.get("keywords_by_id", {}))
	var engine = _new_probe_engine(runtime, content)
	var target_id := ProbeHelpers._find_hand_card(engine, PLAYER_SEAT, card_id)
	if target_id < 0:
		return _probe_failure(card_id, "card", "CARD_NOT_IN_HAND")
	if _runtime_uses_scope(runtime, "friendly_leader"):
		_deploy_probe_leader(engine)
	_setup_targets(engine)
	var before := ScenarioMetricsScript.snapshot(engine)
	var baseline_events: int = engine.event_log.size()
	var action_type := ProbeHelpers._play_action_type(kind)
	var preferred := ProbeHelpers._preferred_side(card_def)
	var action := ProbeHelpers._find_legal_play(engine, action_type, target_id, preferred)
	if action.is_empty():
		return _probe_failure(card_id, "card", "NO_LEGAL_PLAY_ACTION")
	var play_result := ProbeHelpers._submit(engine, action)
	if not bool(play_result.get("ok", false)):
		return _probe_failure(card_id, "card", "PLAY_REJECTED:%s" % str(play_result.get("error", "")))
	var abilities: Array = []
	var ability_errors: Array = []
	var probe_abilities := ContentRuntimeScript.definition_abilities(card_def, content.get("keywords_by_id", {}))
	for idx in range(probe_abilities.size()):
		var raw_ab = probe_abilities[idx]
		if not (raw_ab is Dictionary):
			continue
		var ab: Dictionary = raw_ab
		var kind_ab := str(ab.get("kind", ""))
		var trigger := str(ab.get("trigger", "")) if ab.get("trigger", null) != null else ""
		var timing := str(ab.get("timing", "")) if ab.get("timing", null) != null else ""
		var source_zone := _ability_source_zone(ab)
		if kind_ab == "activated":
			_seed_probe_cost_counters(engine, ab.get("cost", null))
		ProbeHelpers._prepare_ability_probe_state(engine, target_id, ab)
		var measurement := _exercise_ability(engine, target_id, kind_ab, trigger, timing, preferred, source_zone, ab)
		if kind == "directive":
			# Directive effects resolve as part of the play_directive action.
			measurement = {"measured": true, "error": ""}
		var ability_entry := {
			"id": ProbeHelpers._ability_key(card_id, idx),
			"source_id": card_id,
			"source_kind": "card",
			"ability_index": idx,
			"kind": kind_ab,
			"trigger": trigger,
			"timing": timing,
			"effects": ScenarioProbeVocab.ability_effect_ops(ab),
			"measured": bool(measurement.get("measured", false)),
			"error": str(measurement.get("error", "")),
		}
		if source_zone != "battlefield":
			ability_entry["source_zone"] = source_zone
		abilities.append(ability_entry)
		if not bool(measurement.get("measured", false)) and str(measurement.get("error", "")) != "":
			ability_errors.append(str(measurement.get("error", "")))
	var after := ScenarioMetricsScript.snapshot(engine)
	var probe_events := ProbeHelpers._events_since(engine, baseline_events)
	var summary := ProbeHelpers._summarize_events(probe_events, engine)
	var final_state := ProbeHelpers._find_card_instance(engine, target_id)
	var deltas := ScenarioMetricsScript.delta(before, after)
	return {
		"ok": ability_errors.is_empty(),
		"error": "" if ability_errors.is_empty() else str(ability_errors[0]),
		"source_id": card_id,
		"source_kind": "card",
		"measured": ScenarioMetricsScript.has_probe_signal(deltas, summary.get("counters", {})),
		"name": str(card_def.get("name", card_id)),
		"type": kind,
		"faction": ProbeHelpers._first_faction(card_def),
		"cost": card_def.get("cost", {}),
		"action": action_type,
		"abilities": abilities,
		"state_deltas": deltas,
		"counters": summary.get("counters", {}),
		"ability_events": summary.get("ability_stats_by_seat", {}),
		"trigger_events": summary.get("trigger_counts_by_seat", {}),
		"final_zone": str(final_state.get("zone", "")),
		"final_damage": int(final_state.get("damage", 0)),
	}


static func _probe_leader(leader_def: Dictionary, content: Dictionary) -> Dictionary:
	var leader_id := str(leader_def.get("id", ""))
	var faction := str(leader_def.get("faction", "industry"))
	var runtime := ContentRuntimeScript.leader_def_to_runtime(leader_def, content.get("keywords_by_id", {}))
	var placeholder := _filler_definition(faction)
	var engine = _new_probe_engine(
		ContentRuntimeScript.card_def_to_runtime(placeholder),
		content,
		{"leader_config": runtime, "primary_faction": faction}
	)
	_setup_targets(engine)
	var leader_iid := int(engine.state.get_player(PLAYER_SEAT).get("leader", {}).get("instance_id", -1))
	var before := ScenarioMetricsScript.snapshot(engine)
	var baseline_events: int = engine.event_log.size()
	var preferred := ProbeHelpers._preferred_side(leader_def)
	var deploy := ProbeHelpers._find_legal_play(engine, "deploy_leader", -1, preferred)
	if deploy.is_empty():
		return _probe_failure(leader_id, "leader", "NO_LEGAL_DEPLOY")
	var deploy_result := ProbeHelpers._submit(engine, deploy)
	if not bool(deploy_result.get("ok", false)):
		return _probe_failure(leader_id, "leader", "DEPLOY_REJECTED:%s" % str(deploy_result.get("error", "")))
	var abilities: Array = []
	var ability_errors: Array = []
	var probe_abilities := ContentRuntimeScript.definition_abilities(leader_def, content.get("keywords_by_id", {}))
	for idx in range(probe_abilities.size()):
		var raw_ab = probe_abilities[idx]
		if not (raw_ab is Dictionary):
			continue
		var ab: Dictionary = raw_ab
		var kind_ab := str(ab.get("kind", ""))
		var trigger := str(ab.get("trigger", "")) if ab.get("trigger", null) != null else ""
		var timing := str(ab.get("timing", "")) if ab.get("timing", null) != null else ""
		var source_zone := _ability_source_zone(ab)
		if kind_ab == "activated":
			_seed_probe_cost_counters(engine, ab.get("cost", null))
		ProbeHelpers._prepare_ability_probe_state(engine, leader_iid, ab)
		var measurement := _exercise_ability(engine, leader_iid, kind_ab, trigger, timing, preferred, source_zone, ab)
		var leader_ability_entry := {
			"id": ProbeHelpers._ability_key(leader_id, idx),
			"source_id": leader_id,
			"source_kind": "leader",
			"ability_index": idx,
			"kind": kind_ab,
			"trigger": trigger,
			"timing": timing,
			"effects": ScenarioProbeVocab.ability_effect_ops(ab),
			"measured": bool(measurement.get("measured", false)),
			"error": str(measurement.get("error", "")),
		}
		if source_zone != "battlefield":
			leader_ability_entry["source_zone"] = source_zone
		abilities.append(leader_ability_entry)
		if not bool(measurement.get("measured", false)) and str(measurement.get("error", "")) != "":
			ability_errors.append(str(measurement.get("error", "")))
	var after := ScenarioMetricsScript.snapshot(engine)
	var summary := ProbeHelpers._summarize_events(ProbeHelpers._events_since(engine, baseline_events), engine)
	var deltas := ScenarioMetricsScript.delta(before, after)
	return {
		"ok": ability_errors.is_empty(),
		"error": "" if ability_errors.is_empty() else str(ability_errors[0]),
		"source_id": leader_id,
		"source_kind": "leader",
		"measured": ScenarioMetricsScript.has_probe_signal(deltas, summary.get("counters", {})),
		"name": str(leader_def.get("name", leader_id)),
		"faction": faction,
		"cost": leader_def.get("cost", {}),
		"action": "deploy_leader",
		"abilities": abilities,
		"state_deltas": deltas,
		"counters": summary.get("counters", {}),
		"ability_events": summary.get("ability_stats_by_seat", {}),
		"trigger_events": summary.get("trigger_counts_by_seat", {}),
	}


static func _probe_doctrine(doctrine_def: Dictionary, content: Dictionary) -> Dictionary:
	var doctrine_id := str(doctrine_def.get("id", ""))
	var faction := str(doctrine_def.get("faction", "industry"))
	var runtime := ContentRuntimeScript.doctrine_def_to_runtime(doctrine_def)
	var placeholder := _filler_definition(faction)
	var engine = _new_probe_engine(
		ContentRuntimeScript.card_def_to_runtime(placeholder),
		content,
		{"doctrine_id": doctrine_id, "doctrine_config": runtime, "primary_faction": faction},
		false
	)
	var player: Dictionary = engine.state.get_player(PLAYER_SEAT)
	var start_bonus := {
		"life": int(player.get("life", 0)) - GameEngineScript.STARTING_LIFE,
		"capacity": int(player.get("resources", {}).get(faction, {}).get("capacity", 0)) - 1,
		"shield": int(player.get("shield", 0)),
		"hand": int(player.get("zones", {}).get("hand", []).size()) - 5,
		"units": ScenarioMetricsScript.units_count(engine, player),
	}
	_bump_resources(engine)
	if _runtime_uses_scope(runtime, "friendly_leader"):
		_deploy_probe_leader(engine)
	_setup_targets(engine)
	var before := ScenarioMetricsScript.snapshot(engine)
	var baseline_events: int = engine.event_log.size()
	var abilities: Array = []
	var ability_errors: Array = []
	var v2_abilities = doctrine_def.get("abilities", [])
	if v2_abilities is Array and not (v2_abilities as Array).is_empty():
		for idx in range((v2_abilities as Array).size()):
			if not (v2_abilities[idx] is Dictionary):
				continue
			var raw_ab: Dictionary = v2_abilities[idx]
			var kind_ab := str(raw_ab.get("kind", ""))
			var measured_ab := false
			var error_ab := ""
			if kind_ab == "static":
				measured_ab = true
			elif kind_ab == "activated":
				_seed_probe_cost_counters(engine, raw_ab.get("cost", null))
				var action_ab := ProbeHelpers._find_legal(
					engine, "activate_doctrine", {}, ProbeHelpers._preferred_side(doctrine_def)
				)
				if action_ab.is_empty():
					error_ab = "NO_LEGAL_ACTIVATE_DOCTRINE"
				else:
					var submitted_ab := ProbeHelpers._submit(engine, action_ab)
					if bool(submitted_ab.get("ok", false)):
						ProbeHelpers._drain_probe_pending(engine)
						measured_ab = true
					else:
						error_ab = "ACTIVATE_REJECTED:%s" % str(submitted_ab.get("error", ""))
			else:
				error_ab = "UNSUPPORTED_DOCTRINE_ABILITY_KIND"
			(
				abilities
				. append(
					{
						"id": ProbeHelpers._ability_key(doctrine_id, idx),
						"source_id": doctrine_id,
						"source_kind": "doctrine",
						"ability_index": idx,
						"kind": kind_ab,
						"trigger": str(raw_ab.get("trigger", "")) if raw_ab.get("trigger", null) != null else "",
						"timing": str(raw_ab.get("timing", "development")),
						"effects": ScenarioProbeVocab.ability_effect_ops(raw_ab),
						"measured": measured_ab,
						"error": error_ab,
					}
				)
			)
			if not measured_ab:
				ability_errors.append(error_ab)
	else:
		var activated = doctrine_def.get("activated_ability", {})
		if activated is Dictionary and not (activated as Dictionary).is_empty():
			var ab: Dictionary = activated
			_seed_probe_cost_counters(engine, ab.get("cost", null))
			var action := ProbeHelpers._find_legal(
				engine, "activate_doctrine", {}, ProbeHelpers._preferred_side(doctrine_def)
			)
			var measured := false
			var error := ""
			if action.is_empty():
				error = "NO_LEGAL_ACTIVATE_DOCTRINE"
			else:
				var submitted := ProbeHelpers._submit(engine, action)
				if bool(submitted.get("ok", false)):
					measured = true
				else:
					error = "ACTIVATE_REJECTED:%s" % str(submitted.get("error", ""))
			(
				abilities
				. append(
					{
						"id": ProbeHelpers._ability_key(doctrine_id, 0),
						"source_id": doctrine_id,
						"source_kind": "doctrine",
						"ability_index": 0,
						"kind": "activated",
						"trigger": "",
						"timing": str(ab.get("timing", "development")),
						"effects": ScenarioProbeVocab.ability_effect_ops(ab),
						"measured": measured,
						"error": error,
					}
				)
			)
			if not measured:
				ability_errors.append(error)
	var after := ScenarioMetricsScript.snapshot(engine)
	var summary := ProbeHelpers._summarize_events(ProbeHelpers._events_since(engine, baseline_events), engine)
	var deltas := ScenarioMetricsScript.delta(before, after)
	return {
		"ok": ability_errors.is_empty(),
		"error": "" if ability_errors.is_empty() else str(ability_errors[0]),
		"source_id": doctrine_id,
		"source_kind": "doctrine",
		"measured": ScenarioMetricsScript.has_probe_signal(deltas, summary.get("counters", {})),
		"name": str(doctrine_def.get("name", doctrine_id)),
		"faction": faction,
		"start_bonus": start_bonus,
		"action": "activate_doctrine",
		"abilities": abilities,
		"state_deltas": deltas,
		"counters": summary.get("counters", {}),
		"ability_events": summary.get("ability_stats_by_seat", {}),
		"trigger_events": summary.get("trigger_counts_by_seat", {}),
	}


static func _exercise_ability(
	engine,
	card_instance_id: int,
	kind: String,
	trigger: String,
	timing: String,
	preferred_side: String = "",
	source_zone: String = "battlefield",
	_ability_def: Dictionary = {}
) -> Dictionary:
	var outcome := {"measured": false, "error": "UNKNOWN_ABILITY_KIND"}
	if kind == "static":
		outcome = {"measured": true, "error": ""}
	elif kind == "activated":
		outcome = _exercise_activated(engine, card_instance_id, timing, preferred_side)
	elif kind == "triggered":
		outcome = _exercise_triggered(engine, card_instance_id, trigger, source_zone)
	return outcome


static func _ability_source_zone(ability: Dictionary) -> String:
	var raw = ability.get("source_zone", null)
	if raw == null:
		return "battlefield"
	var zone := str(raw)
	return "battlefield" if zone == "" else zone


static func _exercise_activated(engine, card_instance_id: int, _timing: String, preferred_side: String) -> Dictionary:
	var action := ProbeHelpers._find_legal(
		engine, "activate_ability", {"instance_id": card_instance_id}, preferred_side
	)
	if action.is_empty():
		_setup_targets(engine)
		action = ProbeHelpers._find_legal(engine, "activate_ability", {"instance_id": card_instance_id}, preferred_side)
	if action.is_empty():
		return {"measured": false, "error": "NO_LEGAL_ACTIVATE_ABILITY"}
	var result := ProbeHelpers._submit(engine, action)
	if not bool(result.get("ok", false)):
		return {"measured": false, "error": "ACTIVATE_REJECTED:%s" % str(result.get("error", ""))}
	ProbeHelpers._drain_pending(engine)
	return {"measured": true, "error": ""}


static func _exercise_triggered(
	engine, card_instance_id: int, trigger: String, source_zone: String = "battlefield"
) -> Dictionary:
	if trigger == "":
		return {"measured": false, "error": "MISSING_TRIGGER_NAME"}
	var source_id := card_instance_id
	if source_zone == "graveyard":
		source_id = _spawn_probe_graveyard_copy(engine, card_instance_id)
		if source_id < 0:
			return {"measured": false, "error": "NO_GRAVEYARD_SOURCE"}
	_prepare_trigger_probe_state(engine, trigger)
	var events: Array = []
	var baseline: int = engine.event_log.size()
	var context := _trigger_probe_context(engine, trigger, source_id)
	engine._trigger_event(trigger, [PLAYER_SEAT], context, events)
	ProbeHelpers._drain_pending(engine)
	var probe_events: Array = ProbeHelpers._events_since(engine, baseline)
	for raw_event in probe_events:
		if raw_event is Dictionary:
			var event_type := str((raw_event as Dictionary).get("type", ""))
			if event_type in ["ability_trigger_resolved", "operation_resolved"]:
				return {"measured": true, "error": ""}
	return {"measured": false, "error": "TRIGGER_DID_NOT_RESOLVE"}


static func _prepare_trigger_probe_state(engine, trigger: String) -> void:
	# Attack probes model an indebted defender so Debt-conditioned triggers can resolve.
	if trigger in ["unit_attacks", "attack_declared", "attacked"]:
		var defender: Dictionary = engine.state.get_player(OPPONENT_SEAT)
		if not defender.is_empty() and DerivedState.get_player_counter(defender, "debt") < 1:
			DerivedState.set_player_counter(defender, "debt", 1)


static func _spawn_probe_graveyard_copy(engine, source_instance_id: int) -> int:
	var source: Dictionary = engine.state.card_instances.get(str(source_instance_id), {})
	if source.is_empty():
		return -1
	var copy_id: int = engine._create_card_instance(PLAYER_SEAT, source.duplicate(true), "graveyard")
	var card: Dictionary = engine.state.card_instances[str(copy_id)]
	card["face_up"] = true
	card["ready"] = false
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	engine.state.get_player(PLAYER_SEAT)["zones"]["graveyard"].append(copy_id)
	return copy_id


static func _trigger_probe_context(engine, trigger: String, source_id: int) -> Dictionary:
	if (
		trigger
		in [
			"turn_started",
			"turn_ended",
			"phase_started",
			"phase_ended",
			"unit_deployed",
			"infrastructure_deployed",
			"leader_deployed",
			"permanent_entered_battlefield",
			"token_created",
			"card_played",
			"ability_activated",
			"card_drawn",
			"card_discarded",
			"card_entered_graveyard",
			"card_exiled",
			"unit_processed",
			"processing_left",
			"attack_declared",
			"unit_attacks",
			"attacked",
			"unit_blocks",
			"unit_blocked",
			"damage_dealt",
			"life_lost",
			"life_gained",
			"ward_absorbed",
			"ward_expired",
			"counter_added",
			"counter_removed",
			"counter_moved",
			"status_added",
			"status_removed",
			"unit_committed",
			"unit_ready",
			"resource_capacity_gained",
			"resource_spent",
			"debt_added",
			"debt_paid",
			"debt_unpaid",
			"unit_destroyed",
			"permanent_destroyed",
			"leader_destroyed",
			"unit_sacrificed",
			"permanent_sacrificed",
			"leader_sacrificed",
			"operation_triggered",
			"operation_resolved",
		]
	):
		var source_card: Dictionary = engine.state.card_instances.get(str(source_id), {})
		var other_id := _other_probe_instance_id(engine, source_id)
		var other_card: Dictionary = engine.state.card_instances.get(str(other_id), {})
		return ScenarioProbeVocab.event_probe_context(engine, trigger, source_id, source_card, other_id, other_card)
	return {}


static func _other_probe_instance_id(engine, source_id: int) -> int:
	var ids: Array = []
	for key in engine.state.card_instances.keys():
		ids.append(int(str(key)))
	ids.sort()
	for raw_id in ids:
		var iid := int(raw_id)
		if iid == source_id:
			continue
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if not card.is_empty() and not bool(card.get("is_token", false)):
			return iid
	return -1


static func _new_probe_engine(
	probe_card: Dictionary, content: Dictionary, player_options: Dictionary = {}, bump_resources: bool = true
):
	var primary_faction := str(player_options.get("primary_faction", "industry"))
	var deck: Array = []
	for _i in range(12):
		deck.append(probe_card.duplicate(true))
	var opp_faction := "military" if primary_faction != "military" else "industry"
	var opp_card := ContentRuntimeScript.card_def_to_runtime(_filler_definition(opp_faction))
	var opp_deck: Array = []
	for _i in range(10):
		opp_deck.append(opp_card.duplicate(true))
	var p0 := {
		"name": "Probe",
		"primary_faction": primary_faction,
		"deck_config": deck,
	}
	if player_options.has("leader_config"):
		p0["leader_config"] = (player_options["leader_config"] as Dictionary).duplicate(true)
	if player_options.has("doctrine_id"):
		p0["doctrine_id"] = str(player_options["doctrine_id"])
	if player_options.has("doctrine_config"):
		p0["doctrine_config"] = (player_options["doctrine_config"] as Dictionary).duplicate(true)
	var p1 := {"name": "Opponent", "primary_faction": opp_faction, "deck_config": opp_deck}
	var config := {
		"match_id": "scenario_probe",
		"seed": 4242,
		"first_player_seat": 0,
		"players": [p0, p1],
		"token_defs": ContentRuntimeScript.token_defs_to_runtime(content.get("tokens", [])),
	}
	var engine = GameEngineScript.create_match(config)
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	if bump_resources:
		_bump_resources(engine)
	return engine


static func _bump_resources(engine) -> void:
	for seat in [PLAYER_SEAT, OPPONENT_SEAT]:
		var player: Dictionary = engine.state.get_player(seat)
		for resource_id in engine.state.RESOURCE_IDS:
			player["resources"][resource_id] = {"capacity": 20, "available": 20}


static func _seed_probe_cost_counters(engine, cost: Variant) -> void:
	# Probe setup: component costs such as spend_counter require the player
	# counter to be affordable before the legal action is enumerated.
	if engine == null or engine.state == null:
		return
	var components: Array = []
	if cost is Array:
		components = cost
	elif cost is Dictionary:
		var raw_components = (cost as Dictionary).get("cost_components", null)
		if raw_components is Array:
			components = raw_components
		elif (cost as Dictionary).has("type"):
			components = [cost]
	if components.is_empty():
		return
	var player: Dictionary = engine.state.get_player(PLAYER_SEAT)
	if player.is_empty():
		return
	for raw_component in components:
		if not (raw_component is Dictionary):
			continue
		var component: Dictionary = raw_component
		if str(component.get("type", "")) != "spend_counter":
			continue
		var counter := str(component.get("counter", ""))
		var amount := int(component.get("amount", 0))
		if counter in ["command", "leverage"] and amount > 0:
			var current := DerivedState.get_player_counter(player, counter)
			if current < amount:
				DerivedState.add_player_counter(
					engine, player, counter, amount - current, [], {"seat": PLAYER_SEAT, "reason": "probe_setup"}
				)


static func _filler_definition(faction: String) -> Dictionary:
	return {
		"id": FILLER_CARD_ID,
		"name": "Scenario Filler",
		"type": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 1, "toughness": 2},
		"rules_text": "",
		"abilities": [],
	}


static func _setup_targets(engine) -> void:
	var own_unit := _filler_definition("industry")
	own_unit["id"] = "scenario_own_unit"
	own_unit["stats"] = {"power": 1, "toughness": 1}
	own_unit["factions"] = [str(engine.state.get_player(PLAYER_SEAT).get("primary_faction", "industry"))]
	_spawn_battlefield(engine, PLAYER_SEAT, ContentRuntimeScript.card_def_to_runtime(own_unit), true)
	var opp_unit := _filler_definition("military")
	opp_unit["id"] = "scenario_opp_unit"
	opp_unit["stats"] = {"power": 2, "toughness": 2}
	_spawn_battlefield(engine, OPPONENT_SEAT, ContentRuntimeScript.card_def_to_runtime(opp_unit), false)
	var opp_infra := {
		"id": "scenario_opp_infra",
		"name": "Scenario Rival Office",
		"type": "infrastructure",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"rules_text": "",
		"abilities": [],
	}
	_spawn_battlefield(engine, OPPONENT_SEAT, ContentRuntimeScript.card_def_to_runtime(opp_infra), false)
	var own_infra := {
		"id": "scenario_own_infra",
		"name": "Scenario Home Office",
		"type": "infrastructure",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"rules_text": "",
		"abilities": [],
	}
	_spawn_battlefield(engine, PLAYER_SEAT, ContentRuntimeScript.card_def_to_runtime(own_infra), false)
	# Seed one friendly Unit in the Graveyard so recovery effects have a deterministic target.
	var grave_unit := _filler_definition(own_faction_of_player(engine))
	grave_unit["id"] = "scenario_grave_unit"
	grave_unit["stats"] = {"power": 1, "toughness": 1}
	var grave_id: int = engine._create_card_instance(
		PLAYER_SEAT, ContentRuntimeScript.card_def_to_runtime(grave_unit), "graveyard"
	)
	var grave_card: Dictionary = engine.state.card_instances[str(grave_id)]
	grave_card["zone"] = "graveyard"
	grave_card["face_up"] = true
	grave_card["ready"] = false
	engine.state.get_player(PLAYER_SEAT)["zones"]["graveyard"].append(grave_id)
	# Seed graveyard and exile targets for exile/recovery/return probes.
	_spawn_zone_card(engine, OPPONENT_SEAT, "scenario_opp_grave_unit", "graveyard")
	_spawn_zone_card(engine, PLAYER_SEAT, "scenario_exiled_unit", "exile")
	_spawn_zone_card(engine, OPPONENT_SEAT, "scenario_opp_exiled_unit", "exile")
	# Keep extra cards in both decks so multi-card draw/process scenarios do not deck out.
	var own_faction := str(engine.state.get_player(PLAYER_SEAT).get("primary_faction", "industry"))
	var pad := _filler_definition(own_faction)
	for seat in [PLAYER_SEAT, OPPONENT_SEAT]:
		for _i in range(4):
			var iid: int = engine._create_card_instance(seat, ContentRuntimeScript.card_def_to_runtime(pad), "deck")
			engine.state.get_player(seat)["zones"]["deck"].append(iid)
	# Seed public processed cards for both seats so reclaim/move effects have targets.
	_spawn_processed(engine, PLAYER_SEAT, "scenario_own_processed")
	_spawn_processed(engine, OPPONENT_SEAT, "scenario_opp_processed")


static func _spawn_processed(engine, seat: int, card_id: String) -> int:
	var player: Dictionary = engine.state.get_player(seat)
	var faction := str(player.get("primary_faction", "industry"))
	var def := _filler_definition(faction)
	def["id"] = card_id
	var iid: int = engine._create_card_instance(seat, ContentRuntimeScript.card_def_to_runtime(def), "processing_zone")
	player["zones"]["processing_zone"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "processing_zone"
	card["face_up"] = true
	card["ready"] = false
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	card["processed_faction"] = faction
	var resources: Dictionary = player.get("resources", {})
	if resources.has(faction):
		resources[faction]["capacity"] = int(resources[faction].get("capacity", 0)) + 1
		resources[faction]["available"] = int(resources[faction].get("available", 0)) + 1
	return iid


static func own_faction_of_player(engine) -> String:
	return str(engine.state.get_player(PLAYER_SEAT).get("primary_faction", "industry"))


static func _runtime_uses_scope(value: Variant, scope: String) -> bool:
	if value is Dictionary:
		var target = (value as Dictionary).get("target", null)
		if target is Dictionary and str((target as Dictionary).get("scope", "")) == scope:
			return true
		for key in (value as Dictionary).keys():
			if _runtime_uses_scope((value as Dictionary)[key], scope):
				return true
	elif value is Array:
		for item in value:
			if _runtime_uses_scope(item, scope):
				return true
	return false


static func _deploy_probe_leader(engine) -> void:
	var player: Dictionary = engine.state.get_player(PLAYER_SEAT)
	var leader_id := int(player.get("leader", {}).get("instance_id", -1))
	if leader_id < 0 or not player.get("zones", {}).get("leader_zone", []).has(leader_id):
		return
	var card: Dictionary = engine.state.card_instances.get(str(leader_id), {})
	if card.is_empty():
		return
	engine._remove_from_zone(player, "leader_zone", leader_id)
	engine._add_to_zone(player, "battlefield", leader_id)
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	if int(card.get("toughness", 0)) < 1:
		card["power"] = 2
		card["toughness"] = 2
		card["base_power"] = 2
		card["base_toughness"] = 2


static func _spawn_zone_card(engine, seat: int, card_id: String, zone_name: String) -> int:
	var faction := str(engine.state.get_player(seat).get("primary_faction", "industry"))
	var def := _filler_definition(faction)
	def["id"] = card_id
	def["stats"] = {"power": 1, "toughness": 1}
	var iid: int = engine._create_card_instance(seat, ContentRuntimeScript.card_def_to_runtime(def), zone_name)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = zone_name
	card["face_up"] = true
	card["ready"] = false
	engine.state.get_player(seat)["zones"][zone_name].append(iid)
	return iid


static func _spawn_battlefield(engine, seat: int, runtime: Dictionary, ready: bool) -> int:
	var iid: int = engine._create_card_instance(seat, runtime, "battlefield")
	engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


static func run_decision_probes() -> Dictionary:
	return DecisionProbes.run()


static func run_keyword_probes() -> Dictionary:
	return KeywordProbes.run()


static func run_reset_hook_probes() -> Dictionary:
	return ResetHookProbesScript.run()


static func run_combat_extension_probes() -> Dictionary:
	return CombatExtensionProbes.run()


static func run_launch_mechanic_probes() -> Dictionary:
	return LaunchMechanicProbesScript.run()


static func _load_compiled_dev_content() -> Dictionary:
	var base := "res://data/generations/gen-01/compiled/dev/"
	var generation = _read_json_file(base + "generation.json")
	var factions = _read_json_file(base + "factions.json")
	var leaders = _read_json_file(base + "leaders.json")
	var doctrines = _read_json_file(base + "doctrines.json")
	var keywords = _read_json_file(base + "keywords.json")
	var tiers = _read_json_file(base + "tiers.json")
	var tokens = _read_json_file(base + "tokens.json")
	var cards_result := ContentDBScript.load_cards_dir(base + "cards")
	if not bool(cards_result.get("ok", false)):
		return {"ok": false, "error": str(cards_result.get("error", "DEV_CONTENT_LOAD_FAILED"))}
	if not (generation is Dictionary) or not (factions is Array) or not (leaders is Array):
		return {"ok": false, "error": "DEV_CONTENT_LOAD_FAILED"}
	if not (doctrines is Array) or not (keywords is Array) or not (tiers is Array) or not (tokens is Array):
		return {"ok": false, "error": "DEV_CONTENT_LOAD_FAILED"}
	var cards: Array = cards_result.get("cards", [])
	return {
		"ok": true,
		"error": "",
		"schema_version": 2,
		"rules_version": "0.2-reset",
		"generation": generation,
		"factions": factions,
		"leaders": leaders,
		"doctrines": doctrines,
		"keywords": keywords,
		"tiers": tiers,
		"tokens": tokens,
		"cards": cards,
		"cards_by_id": _by_id_list(cards),
		"leaders_by_id": _by_id_list(leaders),
		"doctrines_by_id": _by_id_list(doctrines),
		"keywords_by_id": _by_id_list(keywords),
		"tokens_by_id": _by_id_list(tokens),
	}


static func _read_json_file(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


static func _by_id_list(items: Array) -> Dictionary:
	var out: Dictionary = {}
	for raw in items:
		if raw is Dictionary:
			out[str((raw as Dictionary).get("id", ""))] = raw
	return out


static func run_dev_content_probes() -> Dictionary:
	var content := _load_compiled_dev_content()
	if not bool(content.get("ok", false)):
		return {
			"ok": false,
			"error": str(content.get("error", "DEV_CONTENT_LOAD_FAILED")),
			"errors": [{"error": str(content.get("error", "DEV_CONTENT_LOAD_FAILED"))}],
			"cards": {},
			"leaders": {},
			"doctrines": {},
			"abilities": {},
		}
	var cards_out: Dictionary = {}
	var leaders_out: Dictionary = {}
	var doctrines_out: Dictionary = {}
	var abilities_out: Dictionary = {}
	var errors: Array = []
	var event_totals: Dictionary = BalanceMetricsScript.new_counters()
	for raw_card in content.get("cards", []):
		if raw_card is Dictionary:
			var card_def: Dictionary = raw_card
			var result := _probe_card(card_def, content)
			cards_out[str(card_def.get("id", ""))] = result
			_collect_probe(result, abilities_out, event_totals, errors)
	for raw_leader in content.get("leaders", []):
		if raw_leader is Dictionary:
			var leader_def: Dictionary = raw_leader
			var result2 := _probe_leader(leader_def, content)
			leaders_out[str(leader_def.get("id", ""))] = result2
			_collect_probe(result2, abilities_out, event_totals, errors)
	for raw_doctrine in content.get("doctrines", []):
		if raw_doctrine is Dictionary:
			var doctrine_def: Dictionary = raw_doctrine
			var result3 := _probe_doctrine(doctrine_def, content)
			doctrines_out[str(doctrine_def.get("id", ""))] = result3
			_collect_probe(result3, abilities_out, event_totals, errors)
	return {
		"ok": errors.is_empty(),
		"error": "" if errors.is_empty() else "DEV_SCENARIO_ERRORS",
		"content": content,
		"cards": cards_out,
		"leaders": leaders_out,
		"doctrines": doctrines_out,
		"abilities": abilities_out,
		"errors": errors,
	}


static func _probe_failure(source_id: String, source_kind: String, error: String) -> Dictionary:
	var result := {
		"ok": false,
		"error": error,
		"source_id": source_id,
		"source_kind": source_kind,
		"abilities": [],
		"state_deltas": {},
		"counters": BalanceMetricsScript.new_counters(),
	}
	return result
