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
	var vocab_options: Dictionary = options.duplicate(true)
	var exercised_kinds: Array = []
	for raw_kind in (decision_probes.get("results", {}) as Dictionary).keys():
		var probe_result = (decision_probes.get("results", {}) as Dictionary)[raw_kind]
		if probe_result is Dictionary and bool((probe_result as Dictionary).get("ok", false)):
			exercised_kinds.append(str(raw_kind))
	vocab_options["decision_probes_exercised"] = exercised_kinds
	vocab_options["ast_nodes_exercised"] = decision_probes.get("ast_nodes_exercised", [])
	vocab_options["keyword_probes_exercised"] = keyword_probes.get("keywords_exercised", [])
	var mechanics := ScenarioProbeVocab.mechanics_summary(content, abilities_out, event_totals, vocab_options)
	if not bool(decision_probes.get("ok", false)):
		for raw_error in decision_probes.get("errors", []):
			errors.append(raw_error)
	if not bool(keyword_probes.get("ok", false)):
		for raw_error in keyword_probes.get("errors", []):
			errors.append(raw_error)
	return {
		"ok": errors.is_empty(),
		"error": "" if errors.is_empty() else "SCENARIO_ERRORS",
		"cards": cards_out,
		"leaders": leaders_out,
		"doctrines": doctrines_out,
		"abilities": abilities_out,
		"decision_probes": decision_probes,
		"keyword_probes": keyword_probes,
		"hook_probes": hook_probes,
		"reset_hook_probes": reset_hook_probes,
		"combat_extension_probes": combat_probes,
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
	var target_id := _find_hand_card(engine, PLAYER_SEAT, card_id)
	if target_id < 0:
		return _probe_failure(card_id, "card", "CARD_NOT_IN_HAND")
	if _runtime_uses_scope(runtime, "friendly_leader"):
		_deploy_probe_leader(engine)
	_setup_targets(engine)
	var before := ScenarioMetricsScript.snapshot(engine)
	var baseline_events: int = engine.event_log.size()
	var action_type := _play_action_type(kind)
	var preferred := _preferred_side(card_def)
	var action := _find_legal_play(engine, action_type, target_id, preferred)
	if action.is_empty():
		return _probe_failure(card_id, "card", "NO_LEGAL_PLAY_ACTION")
	var play_result := _submit(engine, action)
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
		var measurement := _exercise_ability(engine, target_id, kind_ab, trigger, timing, preferred, source_zone)
		if kind == "directive":
			# Directive effects resolve as part of the play_directive action.
			measurement = {"measured": true, "error": ""}
		var ability_entry := {
			"id": _ability_key(card_id, idx),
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
	var probe_events := _events_since(engine, baseline_events)
	var summary := _summarize_events(probe_events, engine)
	var final_state := _find_card_instance(engine, target_id)
	var deltas := ScenarioMetricsScript.delta(before, after)
	return {
		"ok": ability_errors.is_empty(),
		"error": "" if ability_errors.is_empty() else str(ability_errors[0]),
		"source_id": card_id,
		"source_kind": "card",
		"measured": ScenarioMetricsScript.has_probe_signal(deltas, summary.get("counters", {})),
		"name": str(card_def.get("name", card_id)),
		"type": kind,
		"faction": _first_faction(card_def),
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
	var preferred := _preferred_side(leader_def)
	var deploy := _find_legal_play(engine, "deploy_leader", -1, preferred)
	if deploy.is_empty():
		return _probe_failure(leader_id, "leader", "NO_LEGAL_DEPLOY")
	var deploy_result := _submit(engine, deploy)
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
		var measurement := _exercise_ability(engine, leader_iid, kind_ab, trigger, timing, preferred, source_zone)
		var leader_ability_entry := {
			"id": _ability_key(leader_id, idx),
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
	var summary := _summarize_events(_events_since(engine, baseline_events), engine)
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
	var activated = doctrine_def.get("activated_ability", {})
	if activated is Dictionary and not (activated as Dictionary).is_empty():
		var ab: Dictionary = activated
		var action := _find_legal(engine, "activate_doctrine", {}, _preferred_side(doctrine_def))
		var measured := false
		var error := ""
		if action.is_empty():
			error = "NO_LEGAL_ACTIVATE_DOCTRINE"
		else:
			var submitted := _submit(engine, action)
			if bool(submitted.get("ok", false)):
				measured = true
			else:
				error = "ACTIVATE_REJECTED:%s" % str(submitted.get("error", ""))
		(
			abilities
			. append(
				{
					"id": _ability_key(doctrine_id, 0),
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
	var summary := _summarize_events(_events_since(engine, baseline_events), engine)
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
	source_zone: String = "battlefield"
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
	var action := _find_legal(engine, "activate_ability", {"instance_id": card_instance_id}, preferred_side)
	if action.is_empty():
		_setup_targets(engine)
		action = _find_legal(engine, "activate_ability", {"instance_id": card_instance_id}, preferred_side)
	if action.is_empty():
		return {"measured": false, "error": "NO_LEGAL_ACTIVATE_ABILITY"}
	var result := _submit(engine, action)
	if not bool(result.get("ok", false)):
		return {"measured": false, "error": "ACTIVATE_REJECTED:%s" % str(result.get("error", ""))}
	_drain_pending(engine)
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
	var events: Array = []
	var baseline: int = engine.event_log.size()
	var context := _trigger_probe_context(engine, trigger, source_id)
	engine._trigger_event(trigger, [PLAYER_SEAT], context, events)
	_drain_pending(engine)
	var probe_events: Array = _events_since(engine, baseline)
	for raw_event in probe_events:
		if raw_event is Dictionary:
			var event_type := str((raw_event as Dictionary).get("type", ""))
			if event_type in ["ability_trigger_resolved", "operation_resolved"]:
				return {"measured": true, "error": ""}
	return {"measured": false, "error": "TRIGGER_DID_NOT_RESOLVE"}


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


static func _play_action_type(kind: String) -> String:
	match kind:
		"unit":
			return "deploy_unit"
		"infrastructure":
			return "deploy_infrastructure"
		"directive":
			return "play_directive"
		"operation":
			return "set_operation"
		_:
			return ""


static func _find_hand_card(engine, seat: int, card_id: String) -> int:
	for raw_id in engine.state.get_player(seat).get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw_id)
	return -1


static func _find_card_instance(engine, instance_id: int) -> Dictionary:
	return engine.state.card_instances.get(str(instance_id), {})


static func _find_legal_play(engine, action_type: String, instance_id: int, preferred_side: String = "") -> Dictionary:
	var required := {}
	if instance_id >= 0:
		required["instance_id"] = instance_id
	return _find_legal(engine, action_type, required, preferred_side)


static func _find_legal(engine, action_type: String, required: Dictionary, preferred_side: String = "") -> Dictionary:
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var best: Dictionary = {}
	var best_score := -999999
	for raw_action in legal:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		if str(action.get("type", "")) != action_type:
			continue
		if int(action.get("actor", -1)) != PLAYER_SEAT:
			continue
		if not _payload_matches(action, required):
			continue
		if preferred_side == "":
			return action
		var score := _target_preference_score(engine, action, preferred_side)
		if best.is_empty() or score > best_score:
			best = action
			best_score = score
	return best


static func _preferred_side(def: Dictionary) -> String:
	var effects_list: Array = []
	var abilities_raw = def.get("abilities", [])
	if abilities_raw is Array:
		for raw_ab in abilities_raw:
			if raw_ab is Dictionary:
				var fx = (raw_ab as Dictionary).get("effects", [])
				if fx is Array:
					effects_list.append_array(fx)
	var activated = def.get("activated_ability", null)
	if activated is Dictionary:
		var act_fx = (activated as Dictionary).get("effects", [])
		if act_fx is Array:
			effects_list.append_array(act_fx)
	var persistent = def.get("persistent_effect", null)
	if persistent is Dictionary:
		var per_fx = (persistent as Dictionary).get("effects", [])
		if per_fx is Array:
			effects_list.append_array(per_fx)
	for raw_fx in effects_list:
		if not (raw_fx is Dictionary):
			continue
		var target = (raw_fx as Dictionary).get("target", null)
		if not (target is Dictionary):
			continue
		var scope := str((target as Dictionary).get("scope", ""))
		if (
			scope
			in [
				"opposing_unit",
				"opposing_infrastructure",
				"any_opponent",
				"any_permanent",
				"opposing_graveyard_card",
				"opponent_exile_card",
				"any_graveyard_card",
				"any_exile_card",
			]
		):
			return "opposing"
		if (
			scope
			in [
				"friendly_unit",
				"friendly_infrastructure",
				"friendly_leader",
				"friendly_permanent",
				"own_processed",
				"own_graveyard_card",
				"own_exile_card",
			]
		):
			return "friendly"
		if scope in ["opposing_processed"]:
			return "opposing"
		if scope in ["any_unit", "any_infrastructure", "any_processed"]:
			return "opposing"
	return ""


static func _target_preference_score(engine, action: Dictionary, preferred_side: String) -> int:
	var payload = action.get("payload", {})
	if not (payload is Dictionary):
		return 0
	var targets = (payload as Dictionary).get("targets", [])
	if not (targets is Array):
		return 0
	var score := 0
	for raw_target in targets:
		if not (raw_target is Dictionary):
			continue
		var target: Dictionary = raw_target
		var side := ""
		if target.has("seat"):
			side = "friendly" if int(target.get("seat", -1)) == PLAYER_SEAT else "opposing"
		elif target.has("instance_id"):
			var card: Dictionary = engine.state.card_instances.get(str(int(target.get("instance_id", -1))), {})
			var owner_seat := int(card.get("controller_seat", -1))
			side = "friendly" if owner_seat == PLAYER_SEAT else "opposing"
		if side == preferred_side:
			score += 1
		elif side != "":
			score -= 1
	return score


static func _payload_matches(action: Dictionary, required: Dictionary) -> bool:
	if required.is_empty():
		return true
	var payload = action.get("payload", {})
	if not (payload is Dictionary):
		return false
	for key in required.keys():
		if key == "timing":
			continue
		if int((payload as Dictionary).get(str(key), -999999)) != int(required[key]):
			return false
	return true


static func _submit(engine, action: Dictionary) -> Dictionary:
	var a: Dictionary = action.duplicate(true)
	a["action_id"] = engine.state.next_action_id
	return engine.submit_action(a)


static func _drain_pending(engine) -> void:
	for _i in range(24):
		var pending = engine.state.pending_decision
		var has_triggers: bool = not engine.state.pending_triggers.is_empty()
		if pending.is_empty() and not has_triggers:
			return
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		var chosen := _pick_pending_action(legal)
		if chosen.is_empty():
			return
		var result := _submit(engine, chosen)
		if not bool(result.get("ok", false)):
			return


static func _pick_pending_action(legal: Array) -> Dictionary:
	var preferred_order: Array[String] = [
		"resolve_trigger",
		"resolve_operation",
		"declare_attackers",
		"assign_blockers",
		"skip_blocks",
		"resolve_combat",
		"end_phase",
	]
	for action_type in preferred_order:
		for raw_action in legal:
			if (
				raw_action is Dictionary
				and str((raw_action as Dictionary).get("type", "")) == action_type
				and str((raw_action as Dictionary).get("type", "")) != "concede"
			):
				return raw_action
	for raw_action2 in legal:
		if raw_action2 is Dictionary and str((raw_action2 as Dictionary).get("type", "")) != "concede":
			return raw_action2
	return {}


static func _events_since(engine, baseline_size: int) -> Array:
	if baseline_size >= engine.event_log.size():
		return []
	return engine.event_log.slice(baseline_size)


static func _summarize_events(events: Array, engine) -> Dictionary:
	var fake := {"event_log": events, "state": engine.state}
	return BalanceMetricsScript.summarize(fake)


static func _ability_key(source_id: String, ability_index: int) -> String:
	return "%s#%d" % [source_id, ability_index]


static func _first_faction(def: Dictionary) -> String:
	var factions = def.get("factions", [])
	if factions is Array and not (factions as Array).is_empty():
		return str((factions as Array)[0])
	return str(def.get("faction", ""))


static func run_decision_probes() -> Dictionary:
	return DecisionProbes.run()


static func run_keyword_probes() -> Dictionary:
	return KeywordProbes.run()


static func run_reset_hook_probes() -> Dictionary:
	return ResetHookProbesScript.run()


static func run_combat_extension_probes() -> Dictionary:
	return CombatExtensionProbes.run()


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
