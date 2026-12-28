class_name ScenarioProbeDoctrine
extends RefCounted
## Generic scenario-probe support for persistent-source triggered abilities.
## Builds canonical-event-shaped probe contexts from the closed event contract
## (no card- or Doctrine-specific branches), seeds public counters/states that
## common conditions reference, and fires the real trigger pipeline so the
## Doctrine virtual source, conditions, selectors, limits, and effects are all
## exercised end to end.

const GameEngineScript = preload("res://src/core/engine.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const ScenarioMetricsScript = preload("res://src/sim/scenario_metrics.gd")
const ProbeHelpers = preload("res://src/sim/scenario_probe_helpers.gd")

const PLAYER_SEAT := 0
const OPPONENT_SEAT := 1


static func find_battlefield_by_card_id(engine, seat: int, card_id: String) -> int:
	for raw_id in engine.state.get_player(seat).get("zones", {}).get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw_id)
	return -1


static func merge_counter_dict(target: Dictionary, source: Dictionary) -> void:
	for key in source.keys():
		if source[key] is int or source[key] is float:
			target[str(key)] = int(target.get(str(key), 0)) + int(source[key])


static func merge_delta_dict(target: Dictionary, source: Dictionary) -> void:
	for key in source.keys():
		if source[key] is int or source[key] is float:
			target[str(key)] = int(target.get(str(key), 0)) + int(source[key])


static func _ability_text(ability: Dictionary) -> String:
	return JSON.stringify(ability).to_lower()


static func _counter_id_for_ability(ability: Dictionary) -> String:
	var text := _ability_text(ability)
	for counter_id in ["+1/+1", "command", "leverage", "debt", "ward"]:
		if text.find(counter_id) != -1:
			return counter_id
	return "command"


static func prepare_probe_state(engine, trigger: String, ability: Dictionary) -> void:
	var text := _ability_text(ability)
	var p0: Dictionary = engine.state.get_player(PLAYER_SEAT)
	var p1: Dictionary = engine.state.get_player(OPPONENT_SEAT)
	if p0.is_empty() or p1.is_empty():
		return
	if trigger == "unit_attacks" and text.find("debt") != -1:
		if DerivedState.get_player_counter(p1, "debt") < 2:
			DerivedState.set_player_counter(p1, "debt", 2)
	if trigger in ["counter_removed", "counter_added"] and text.find("debt") != -1:
		if text.find("player.self.debt") != -1 and DerivedState.get_player_counter(p0, "debt") < 1:
			DerivedState.set_player_counter(p0, "debt", 1)
	if text.find("player.self.command") != -1 and DerivedState.get_player_counter(p0, "command") < 1:
		DerivedState.set_player_counter(p0, "command", 1)
	if text.find("player.self.leverage") != -1 and DerivedState.get_player_counter(p0, "leverage") < 1:
		DerivedState.set_player_counter(p0, "leverage", 1)


static func _enrich(base: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	out["event"] = base.duplicate(true)
	out["event"]["context"] = base.duplicate(true)
	return out


static func trigger_probe_context(
	engine, trigger: String, own_iid: int, other_iid: int, ability: Dictionary
) -> Dictionary:
	var own_card: Dictionary = engine.state.card_instances.get(str(own_iid), {})
	var other_card: Dictionary = engine.state.card_instances.get(str(other_iid), {})
	var own_card_id := str(own_card.get("card_id", "scenario_own_unit"))
	var other_card_id := str(other_card.get("card_id", "scenario_opp_unit"))
	var text := _ability_text(ability)
	var p1: Dictionary = engine.state.get_player(OPPONENT_SEAT)
	var opp_life := int(p1.get("life", 0)) if not p1.is_empty() else 0
	var base: Dictionary = {}
	if (
		trigger
		in [
			"card_played",
			"ability_activated",
			"card_drawn",
			"card_discarded",
			"card_exiled",
			"unit_processed",
			"processing_left",
			"card_revealed",
			"deck_shuffled",
		]
	):
		return _enrich(
			{
				"actor_seat": 0,
				"controller": 0,
				"subject": own_iid,
				"subject_kind": "card",
				"instance_id": own_iid,
				"event_subject_instance_id": own_iid,
				"card_id": own_card_id,
				"card_type": str(own_card.get("kind", "unit")),
				"reason": "probe",
				"amount": 1,
				"processing_left_seat": 0,
			}
		)
	match trigger:
		"attacked":
			base = {
				"actor_seat": 1,
				"attacker_seat": 1,
				"attacking_player": 1,
				"defending_seat": 0,
				"defending_player": 0,
				"target_seat": 0,
				"subject": 0,
				"subject_kind": "player",
				"event_subject_seat": 0,
				"event_subject_kind": "player",
				"amount": 1,
				"controller": 1,
			}
		"attack_declared":
			base = {
				"actor_seat": 0,
				"attacker_seat": 0,
				"attacking_player": 0,
				"subject": 0,
				"subject_kind": "player",
				"amount": 1,
				"controller": 0,
				"declarations": [{"instance_id": own_iid, "target_seat": 1}],
			}
		"unit_attacks":
			base = {
				"actor_seat": 0,
				"attacker_seat": 0,
				"attacking_player": 0,
				"defending_seat": 1,
				"defending_player": 1,
				"target_seat": 1,
				"subject": own_iid,
				"subject_kind": "card",
				"instance_id": own_iid,
				"attacker_instance_id": own_iid,
				"event_subject_instance_id": own_iid,
				"card_id": own_card_id,
				"controller": 0,
				"amount": 1,
			}
		"unit_blocks":
			base = {
				"actor_seat": 0,
				"defender_seat": 0,
				"defending_seat": 0,
				"controller": 0,
				"subject": own_iid,
				"subject_kind": "card",
				"instance_id": own_iid,
				"blocker_instance_id": own_iid,
				"event_subject_instance_id": own_iid,
				"attacker_instance_id": other_iid,
				"attacker": other_iid,
				"card_id": own_card_id,
				"amount": 1,
			}
		"unit_blocked":
			base = {
				"actor_seat": 0,
				"attacker_instance_id": other_iid,
				"instance_id": other_iid,
				"event_subject_instance_id": other_iid,
				"blockers": [own_iid],
				"defending_seat": 0,
				"subject": other_iid,
				"subject_kind": "card",
				"controller": 0,
				"amount": 1,
			}
		"unit_committed", "unit_ready":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"subject": own_iid,
				"subject_kind": "card",
				"instance_id": own_iid,
				"event_subject_instance_id": own_iid,
				"unit": own_iid,
				"card_id": own_card_id,
				"reason": "exert" if text.find("exert") != -1 else "effect",
				"amount": 1,
			}
		"counter_added", "counter_removed":
			var counter_id := _counter_id_for_ability(ability)
			var reason := "probe"
			if trigger == "counter_removed" and text.find("cost") != -1:
				reason = "cost"
			if trigger == "counter_added" and text.find("exert") != -1:
				reason = "exert"
			if counter_id == "+1/+1":
				base = {
					"actor_seat": 0,
					"controller": 0,
					"subject": own_iid,
					"subject_kind": "card",
					"instance_id": own_iid,
					"target_instance_id": own_iid,
					"event_subject_instance_id": own_iid,
					"target_kind": "card",
					"counter_id": counter_id,
					"card_id": own_card_id,
					"reason": reason,
					"amount": 1,
				}
			else:
				base = {
					"actor_seat": 0,
					"controller": 0,
					"seat": 0,
					"target_seat": 0,
					"subject": 0,
					"subject_kind": "player",
					"event_subject_seat": 0,
					"event_subject_kind": "player",
					"target_kind": "player",
					"counter_id": counter_id,
					"reason": reason,
					"amount": 1,
				}
		"debt_added":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"subject": 1,
				"subject_kind": "player",
				"seat": 1,
				"target_seat": 1,
				"event_subject_seat": 1,
				"event_subject_kind": "player",
				"amount": 1,
				"debt_after": 1,
				"cause": "effect",
				"reason": "probe",
			}
		"debt_paid", "debt_unpaid":
			base = {
				"actor_seat": 1,
				"controller": 1,
				"subject": 1,
				"subject_kind": "player",
				"seat": 1,
				"target_seat": 1,
				"event_subject_seat": 1,
				"event_subject_kind": "player",
				"amount": 1,
				"cause": "effect",
				"reason": "probe",
			}
		"token_created":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"subject": null,
				"subject_kind": "none",
				"token_profile": "citizen_token",
				"token": "citizen_token",
				"count": 1,
				"amount": 1,
				"reason": "probe",
			}
		"unit_destroyed", "permanent_destroyed":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"controller_seat": 0,
				"owner_seat": 0,
				"subject": own_iid,
				"subject_kind": "card",
				"destroyed_instance_id": own_iid,
				"instance_id": own_iid,
				"event_subject_instance_id": own_iid,
				"card_id": own_card_id,
				"kind": "unit" if trigger == "unit_destroyed" else "permanent",
				"token": false,
				"destroyed_token": false,
				"reason": "probe",
				"snapshot": EventContext.card_snapshot(engine, own_card) if not own_card.is_empty() else {},
				"amount": 1,
			}
		"unit_sacrificed", "permanent_sacrificed", "leader_destroyed", "leader_sacrificed":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"controller_seat": 0,
				"owner_seat": 0,
				"subject": own_iid,
				"subject_kind": "card",
				"sacrificed_instance_id": own_iid,
				"instance_id": own_iid,
				"event_subject_instance_id": own_iid,
				"card_id": own_card_id,
				"kind": "leader" if trigger.begins_with("leader_") else "unit",
				"token": false,
				"reason": "probe",
				"snapshot": EventContext.card_snapshot(engine, own_card) if not own_card.is_empty() else {},
				"amount": 1,
			}
		"card_entered_graveyard":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"subject": other_iid,
				"subject_kind": "card",
				"entered_instance_id": other_iid,
				"event_subject_instance_id": other_iid,
				"card_id": other_card_id,
				"card_type": str(other_card.get("kind", "unit")),
				"from_zone": "battlefield",
				"to_zone": "graveyard",
				"graveyard_seat": 0,
				"owner_seat": 0,
				"source_reason": "probe",
				"reason": "probe",
				"amount": 1,
			}
		"life_lost", "life_gained":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"subject": 1,
				"subject_kind": "player",
				"seat": 1,
				"target_seat": 1,
				"event_subject_seat": 1,
				"event_subject_kind": "player",
				"amount": 1,
				"cause": "effect",
				"reason": "probe",
			}
		"damage_dealt":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"subject": other_iid,
				"subject_kind": "card",
				"target_instance_id": other_iid,
				"event_subject_instance_id": other_iid,
				"source_instance_id": own_iid,
				"amount": 1,
				"kind": "effect",
				"target_kind": "card",
				"reason": "probe",
			}
		"turn_started", "turn_ended":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"active_seat": 0,
				"subject": 0,
				"subject_kind": "player",
				"turn_number": int(engine.state.turn_number),
				"amount": 0,
			}
		"phase_started", "phase_ended":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"active_seat": 0,
				"phase": "development",
				"subject": 0,
				"subject_kind": "player",
				"amount": 0,
			}
		"unit_deployed", "infrastructure_deployed", "leader_deployed", "permanent_entered_battlefield":
			base = {
				"actor_seat": 0,
				"controller": 0,
				"deployed_seat": 0,
				"subject": own_iid,
				"subject_kind": "card",
				"instance_id": own_iid,
				"entered_instance_id": own_iid,
				"event_subject_instance_id": own_iid,
				"card_id": own_card_id,
				"kind": str(own_card.get("kind", "unit")),
				"reason": "probe",
				"amount": 1,
			}
	if base.is_empty():
		base = {
			"actor_seat": 0,
			"controller": 0,
			"subject": own_iid,
			"subject_kind": "card",
			"instance_id": own_iid,
			"card_id": own_card_id,
			"amount": 1,
			"reason": "probe",
			"opp_life": opp_life,
		}
	return _enrich(base)


static func _probe_doctrine_ability(
	doctrine_def: Dictionary,
	content: Dictionary,
	runtime: Dictionary,
	doctrine_id: String,
	faction: String,
	idx: int,
	raw_ab: Dictionary,
	legacy_timing: String = ""
) -> Dictionary:
	var kind_ab := str(raw_ab.get("kind", "activated"))
	var trigger_ab := str(raw_ab.get("trigger", "")) if raw_ab.get("trigger", null) != null else ""
	var timing_ab := str(raw_ab.get("timing", "development")) if raw_ab.get("timing", null) != null else legacy_timing
	var engine = ScenarioProbe._new_doctrine_probe_engine(doctrine_id, faction, runtime, content)
	var player: Dictionary = engine.state.get_player(PLAYER_SEAT)
	var start_bonus := {
		"life": int(player.get("life", 0)) - GameEngineScript.STARTING_LIFE,
		"capacity": int(player.get("resources", {}).get(faction, {}).get("capacity", 0)) - 1,
		"shield": int(player.get("shield", 0)),
		"hand": int(player.get("zones", {}).get("hand", []).size()) - 5,
		"units": ScenarioMetricsScript.units_count(engine, player),
	}
	var before := ScenarioMetricsScript.snapshot(engine)
	var baseline_events: int = engine.event_log.size()
	var measured_ab := false
	var error_ab := ""
	if kind_ab == "static":
		# Static abilities apply continuously (optionally under a condition); the
		# probe validates the runtime config and records a measured passive.
		measured_ab = true
	elif kind_ab == "activated":
		ScenarioProbe._seed_probe_cost_counters(engine, raw_ab.get("cost", null))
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
	elif kind_ab == "triggered":
		var own_iid: int = find_battlefield_by_card_id(engine, PLAYER_SEAT, "scenario_own_unit")
		var other_iid: int = find_battlefield_by_card_id(engine, OPPONENT_SEAT, "scenario_opp_unit")
		if trigger_ab == "":
			error_ab = "MISSING_TRIGGER_NAME"
		elif own_iid < 0 or other_iid < 0:
			error_ab = "NO_PROBE_CARD"
		else:
			prepare_probe_state(engine, trigger_ab, raw_ab)
			# Probe isolation: clear per-turn limits so a once-per-turn Doctrine
			# trigger exercised after setup is not consumed by setup events.
			engine.state.limits = {}
			var context: Dictionary = trigger_probe_context(engine, trigger_ab, own_iid, other_iid, raw_ab)
			var trigger_events: Array = []
			var events_baseline: int = engine.event_log.size()
			TriggerSystem.trigger_event(engine, trigger_ab, [PLAYER_SEAT], context, trigger_events)
			ProbeHelpers._drain_probe_pending(engine)
			for raw_event in ProbeHelpers._events_since(engine, events_baseline):
				if (
					raw_event is Dictionary
					and str((raw_event as Dictionary).get("type", "")) == "ability_trigger_resolved"
				):
					var ev_payload = (raw_event as Dictionary).get("payload", {})
					if ev_payload is Dictionary:
						var payload_dict: Dictionary = ev_payload
						if (
							str(payload_dict.get("source_kind", "")) == "doctrine"
							and str(payload_dict.get("card_id", "")) == doctrine_id
						):
							measured_ab = true
							break
			if not measured_ab:
				error_ab = "TRIGGER_DID_NOT_RESOLVE"
	else:
		error_ab = "UNSUPPORTED_DOCTRINE_ABILITY_KIND"
	var after := ScenarioMetricsScript.snapshot(engine)
	var summary := ProbeHelpers._summarize_events(ProbeHelpers._events_since(engine, baseline_events), engine)
	var deltas := ScenarioMetricsScript.delta(before, after)
	var ability_entry := {
		"id": ProbeHelpers._ability_key(doctrine_id, idx),
		"source_id": doctrine_id,
		"source_kind": "doctrine",
		"ability_index": idx,
		"kind": kind_ab,
		"trigger": trigger_ab,
		"timing": timing_ab,
		"effects": ScenarioProbeVocab.ability_effect_ops(raw_ab),
		"measured": measured_ab,
		"error": error_ab,
	}
	return {
		"entry": ability_entry,
		"start_bonus": start_bonus,
		"deltas": deltas,
		"counters": summary.get("counters", {}),
		"ability_events": summary.get("ability_stats_by_seat", {}),
		"trigger_events": summary.get("trigger_counts_by_seat", {}),
		"measured": measured_ab or ScenarioMetricsScript.has_probe_signal(deltas, summary.get("counters", {})),
	}


static func probe_doctrine(doctrine_def: Dictionary, content: Dictionary) -> Dictionary:
	var doctrine_id := str(doctrine_def.get("id", ""))
	var faction := str(doctrine_def.get("faction", "industry"))
	var runtime := ContentRuntimeScript.doctrine_def_to_runtime(doctrine_def)
	var abilities: Array = []
	var ability_errors: Array = []
	var combined_counters: Dictionary = BalanceMetricsScript.new_counters()
	var combined_deltas: Dictionary = {}
	var combined_ability_events: Dictionary = {}
	var combined_trigger_events: Dictionary = {}
	var combined_measured := false
	var start_bonus: Dictionary = {}
	var v2_abilities = doctrine_def.get("abilities", [])
	var probes: Array = []
	if v2_abilities is Array and not (v2_abilities as Array).is_empty():
		for idx in range((v2_abilities as Array).size()):
			var raw_ability = (v2_abilities as Array)[idx]
			if not (raw_ability is Dictionary):
				continue
			(
				probes
				. append(
					{
						"idx": idx,
						"ability": raw_ability,
						"legacy_timing": "",
					}
				)
			)
	else:
		var activated = doctrine_def.get("activated_ability", {})
		if activated is Dictionary and not (activated as Dictionary).is_empty():
			probes.append({"idx": 0, "ability": activated, "legacy_timing": "development"})
	for raw_probe in probes:
		var probe_spec: Dictionary = raw_probe
		var outcome := _probe_doctrine_ability(
			doctrine_def,
			content,
			runtime,
			doctrine_id,
			faction,
			int(probe_spec.get("idx", 0)),
			probe_spec.get("ability", {}) as Dictionary,
			str(probe_spec.get("legacy_timing", ""))
		)
		if start_bonus.is_empty():
			start_bonus = outcome.get("start_bonus", {})
		var ability_entry: Dictionary = outcome.get("entry", {})
		abilities.append(ability_entry)
		if not bool(ability_entry.get("measured", false)):
			ability_errors.append(str(ability_entry.get("error", "")))
		combined_measured = combined_measured or bool(outcome.get("measured", false))
		merge_counter_dict(combined_counters, outcome.get("counters", {}))
		merge_delta_dict(combined_deltas, outcome.get("deltas", {}))
		merge_counter_dict(combined_ability_events, outcome.get("ability_events", {}))
		merge_counter_dict(combined_trigger_events, outcome.get("trigger_events", {}))
	return {
		"ok": ability_errors.is_empty(),
		"error": "" if ability_errors.is_empty() else str(ability_errors[0]),
		"source_id": doctrine_id,
		"source_kind": "doctrine",
		"measured": combined_measured or ScenarioMetricsScript.has_probe_signal(combined_deltas, combined_counters),
		"name": str(doctrine_def.get("name", doctrine_id)),
		"faction": faction,
		"start_bonus": start_bonus,
		"action": "activate_doctrine",
		"abilities": abilities,
		"state_deltas": combined_deltas,
		"counters": combined_counters,
		"ability_events": combined_ability_events,
		"trigger_events": combined_trigger_events,
	}
