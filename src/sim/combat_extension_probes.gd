class_name CombatExtensionProbes
extends RefCounted
## RESET-17C combat-extension scenario probes (Breakthrough arithmetic, Vigil block window,
## must_attack forced attackers). Headless and deterministic.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


static func _probe_engine():
	var config := {
		"match_id": "combat_extension_probe",
		"seed": 1,
		"players":
		[
			{"name": "Probe P1", "primary_faction": "industry", "deck_config": []},
			{"name": "Probe P2", "primary_faction": "military", "deck_config": []},
		],
	}
	var engine = GameEngineScript.create_match(config)
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	for _i in range(3):
		engine.submit_action(
			{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
		)
	return engine


static func _probe_unit(
	engine,
	seat: int,
	iid: int,
	power: int,
	toughness: int,
	abilities: Array = [],
	keywords: Array = [],
	flags: Array = []
) -> void:
	engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
	var card := {
		"instance_id": iid,
		"card_id": "probe_unit_%d" % iid,
		"name": "Probe Unit %d" % iid,
		"kind": "unit",
		"factions": ["industry" if seat == 0 else "military"],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"base_power": power,
		"base_toughness": toughness,
		"abilities": abilities.duplicate(true),
		"abilities_used": {},
		"effects": [],
		"trigger": "",
		"may": false,
		"owner_seat": seat,
		"controller_seat": seat,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"counters": {},
		"statuses": {},
	}
	if not keywords.is_empty():
		card["keywords"] = CombatModifiers.normalize_keyword_refs(keywords)
	if not flags.is_empty():
		card["capability_flags"] = flags.duplicate()
	engine.state.card_instances[str(iid)] = card


static func _vigil_probe_ability() -> Dictionary:
	return {
		"kind": "triggered",
		"name": "Vigil 2",
		"trigger": "unit_blocks",
		"condition":
		{
			"op": "eq",
			"left": {"op": "ref", "path": "event.subject"},
			"right": {"op": "ref", "path": "source.instance_id"},
		},
		"effects":
		[
			{
				"op": "modify_stats",
				"power": -2,
				"toughness": 0,
				"duration": "until_end_of_turn",
				"target_from": "event_attacker",
			}
		],
		"once_per_turn": false,
		"timing": null,
	}


static func run() -> Dictionary:
	var probes: Dictionary = {}
	var errors: Array = []
	# Pure Breakthrough arithmetic probe: multi-blocker lethal-first, cap, marked damage.
	var arithmetic := CombatModifiers.compute_attack_assignment(
		8, 2, [{"instance_id": 1, "lethal": 2}, {"instance_id": 2, "lethal": 3}]
	)
	var arithmetic_ok: bool = (
		int(arithmetic.get("player_damage", 0)) == 2
		and int(arithmetic.get("excess_to_last_blocker", 0)) == 1
		and int(arithmetic.get("total_assigned", 0)) == 8
	)
	probes["breakthrough_arithmetic"] = {
		"ok": arithmetic_ok, "player_damage": arithmetic.get("player_damage", 0), "assignment": arithmetic
	}
	if not arithmetic_ok:
		errors.append({"source_id": "combat_probe:breakthrough_arithmetic", "error": "MISMATCH"})
	var marked := CombatModifiers.compute_attack_assignment(5, 2, [{"instance_id": 1, "lethal": 2}])
	var marked_ok := int(marked.get("player_damage", 0)) == 2 and int(marked.get("total_assigned", 0)) == 5
	probes["breakthrough_marked_lethal"] = {"ok": marked_ok, "player_damage": marked.get("player_damage", 0)}
	if not marked_ok:
		errors.append({"source_id": "combat_probe:breakthrough_marked_lethal", "error": "MISMATCH"})
	# Block-trigger window probe: Vigil -2 resolves before damage.
	var engine = _probe_engine()
	_probe_unit(engine, 0, 900, 3, 4)
	_probe_unit(engine, 1, 901, 1, 3, [_vigil_probe_ability()])
	var attack_ok: bool = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 900, "target_seat": 1}]},
			}
		)
		. get("ok", false)
	)
	var block_ok: bool = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 901, "attacker_instance_id": 900}]},
			}
		)
		. get("ok", false)
	)
	var power_after_window := int(engine.state.card_instances["900"].get("power", 0))
	var resolve_ok: bool = (
		engine
		. submit_action(
			{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}}
		)
		. get("ok", false)
	)
	var blocker_damage := int(engine.state.card_instances["901"].get("damage", -1))
	var attacker_damage := int(engine.state.card_instances["900"].get("damage", -1))
	var defender_life := int(engine.state.get_player(1).get("life", -1))
	var window_ok: bool = (
		attack_ok
		and block_ok
		and resolve_ok
		and power_after_window == 1
		and blocker_damage == 1
		and attacker_damage == 1
		and defender_life == 30
	)
	probes["block_window_vigil"] = {
		"ok": window_ok,
		"power_after_window": power_after_window,
		"blocker_damage": blocker_damage,
		"attacker_damage": attacker_damage,
		"defender_life": defender_life,
	}
	if not window_ok:
		errors.append({"source_id": "combat_probe:block_window_vigil", "error": "MISMATCH"})
	# must_attack probe: forced attacker offered; no end_phase attack-skip path.
	var engine2 = _probe_engine()
	_probe_unit(engine2, 0, 910, 1, 1, [], [], ["must_attack"])
	var legal: Array = LegalActionsScript.list_legal_actions(engine2)
	var offered_forced := false
	var offered_end_phase := false
	for raw_action in legal:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		if str(action.get("type", "")) == "end_phase":
			offered_end_phase = true
		if str(action.get("type", "")) == "declare_attackers":
			for entry in (action.get("payload", {}) as Dictionary).get("attackers", []):
				if entry is Dictionary and int((entry as Dictionary).get("instance_id", -1)) == 910:
					offered_forced = true
	var forced_ok := offered_forced and not offered_end_phase
	probes["must_attack_forced"] = {"ok": forced_ok, "offered": offered_forced, "end_phase_offered": offered_end_phase}
	if not forced_ok:
		errors.append({"source_id": "combat_probe:must_attack_forced", "error": "MISMATCH"})
	return {"ok": errors.is_empty(), "probes": probes, "errors": errors}
