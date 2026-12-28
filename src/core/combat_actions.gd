class_name CombatActions
extends RefCounted
## Combat action helpers for M2/M3 (declarations, multi-defender blocking, simultaneous damage).


static func validate_declare_attackers(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var result := {"ok": true}
	var state := engine.state
	if state.game_over:
		result = engine._err(engine.ERROR_CODES.GAME_OVER)
	elif state.phase == GameState.Phase.SETUP:
		result = engine._err(engine.ERROR_CODES.MATCH_NOT_STARTED)
	elif actor != state.active_seat:
		result = engine._err(engine.ERROR_CODES.NOT_ACTIVE_PLAYER)
	elif state.phase != GameState.Phase.COMBAT:
		result = engine._err(engine.ERROR_CODES.WRONG_PHASE)
	elif not state.pending_decision.is_empty() or not state.deferred_combat.is_empty():
		result = engine._err(engine.ERROR_CODES.COMBAT_ALREADY_DECLARED)
	else:
		var payload: Dictionary = action.get("payload", {})
		var attackers: Array = payload.get("attackers", [])
		var forced := forced_attacker_ids(state, actor)
		if attackers.is_empty():
			if not forced.is_empty():
				result = engine._err(engine.ERROR_CODES.MUST_ATTACK_REQUIRED)
			else:
				result = engine._err(engine.ERROR_CODES.INVALID_ACTION)
		else:
			var seen: Dictionary = {}
			for entry in attackers:
				if not (entry is Dictionary):
					result = engine._err(engine.ERROR_CODES.INVALID_ACTION)
					break
				var iid := int(entry.get("instance_id", -1))
				var target := int(entry.get("target_seat", -1))
				var card: Dictionary = state.card_instances.get(str(iid), {})
				if iid < 0 or seen.has(str(iid)):
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				seen[str(iid)] = true
				if card.is_empty() or int(card.get("controller_seat", -1)) != actor:
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if str(card.get("zone", "")) != "battlefield":
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if str(card.get("kind", "")) not in ["unit", "leader"]:
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if not DerivedState.can_attack(card, actor):
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if not _is_valid_attack_target(state, actor, target):
					result = engine._err(engine.ERROR_CODES.INVALID_TARGET)
					break
			if result.get("ok", false):
				for forced_id in forced:
					if not seen.has(str(int(forced_id))):
						result = engine._err(engine.ERROR_CODES.MUST_ATTACK_REQUIRED)
						break
	return result


static func _is_valid_attack_target(state: GameState, actor: int, target: int) -> bool:
	if target < 0 or target >= state.players.size() or target == actor:
		return false
	if not state.is_player_alive(target):
		return false
	var attacker_player := state.get_player(actor)
	var target_player := state.get_player(target)
	var attacker_team := str(attacker_player.get("team", ""))
	var target_team := str(target_player.get("team", ""))
	if attacker_team != "" and target_team != "" and attacker_team == target_team:
		return false
	return true


static func legal_attack_targets(state: GameState, actor: int) -> Array:
	var targets: Array = []
	if state == null or not state.is_player_alive(actor):
		return targets
	for seat in range(state.players.size()):
		if _is_valid_attack_target(state, actor, seat):
			targets.append(seat)
	return targets


static func forced_attacker_ids(state: GameState, actor: int) -> Array:
	var forced: Array = []
	if state == null or not state.is_player_alive(actor):
		return forced
	if legal_attack_targets(state, actor).is_empty():
		return forced
	var player: Dictionary = state.get_player(actor)
	for raw_iid in player.get("zones", {}).get("battlefield", []):
		var iid := int(raw_iid)
		var card: Dictionary = state.card_instances.get(str(iid), {})
		if card.is_empty():
			continue
		if not CapabilityRules.must_attack(card):
			continue
		if DerivedState.can_attack(card, actor):
			forced.append(iid)
	forced.sort()
	return forced


static func has_forced_attackers(state: GameState, actor: int) -> bool:
	return not forced_attacker_ids(state, actor).is_empty()


static func apply_declare_attackers(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var payload: Dictionary = action.get("payload", {})
	var declarations: Array = []
	for entry in payload.get("attackers", []):
		var iid := int(entry.get("instance_id", -1))
		var target := int(entry.get("target_seat", -1))
		var card: Dictionary = engine.state.card_instances[str(iid)]
		ZoneMover.commit_card(engine, card, events, {"reason": "attack", "actor_seat": actor, "source": iid})
		declarations.append({"instance_id": iid, "target_seat": target})
	var defenders: Array = []
	for d in declarations:
		var target_seat := int(d.get("target_seat", -1))
		if not defenders.has(target_seat):
			defenders.append(target_seat)
	var ordered_defenders: Array = engine._apnap_order(defenders)
	engine.state.deferred_combat = {
		"type": "combat",
		"step": "blocks",
		"attacker_seat": actor,
		"declarations": declarations,
		"blockers": [],
		"pending_defenders": ordered_defenders,
		"block_submissions": {},
	}
	engine.state.step = GameState.Step.COMBAT_DECLARE_ATTACKERS
	# Conditional static auras/grants keyed on is_attacking (for example Marshal
	# Vane's Field Logistics) must apply as soon as attackers are declared.
	StatEffects.recompute(engine)
	var canonical_declarations: Variant = GameState.canonicalize(declarations)
	engine._append_event(events, "attackers_declared", actor, {"declarations": canonical_declarations})
	EventEmittersCombat.emit_attack_declared(engine, events, actor, declarations)
	var emitted_attackers: Array = []
	for d_att in declarations:
		var attacker_id := int(d_att.get("instance_id", -1))
		if emitted_attackers.has(attacker_id):
			continue
		emitted_attackers.append(attacker_id)
		var target_id := int(d_att.get("target_seat", -1))
		var attacker_card: Dictionary = engine.state.card_instances.get(str(attacker_id), {})
		var attacker_card_id := str(attacker_card.get("card_id", ""))
		EventEmittersCombat.emit_unit_attacks(
			engine, events, actor, attacker_id, attacker_card_id, target_id, declarations
		)
	var emitted_defenders: Array = []
	for d2 in declarations:
		var target_seat2 := int(d2.get("target_seat", -1))
		if emitted_defenders.has(target_seat2):
			continue
		emitted_defenders.append(target_seat2)
		EventEmittersCombat.emit_attacked(engine, events, actor, target_seat2, declarations)
	engine._resolve_pending_triggers(events)


static func validate_assign_blockers(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var result := {"ok": true}
	var pending: Dictionary = engine.state.pending_decision
	var state := engine.state
	if state.game_over:
		result = engine._err(engine.ERROR_CODES.GAME_OVER)
	elif (
		state.phase != GameState.Phase.COMBAT
		or str(pending.get("type", "")) != "combat"
		or str(pending.get("step", "")) != "blocks"
	):
		result = engine._err(engine.ERROR_CODES.NOT_IN_COMBAT)
	else:
		var assignments: Array = action.get("payload", {}).get("assignments", [])
		var seen_blockers: Dictionary = {}
		for a in assignments:
			if not (a is Dictionary):
				result = engine._err(engine.ERROR_CODES.INVALID_ACTION)
				break
			var blocker_id := int(a.get("blocker_instance_id", -1))
			var attacker_id := int(a.get("attacker_instance_id", -1))
			var blocker: Dictionary = state.card_instances.get(str(blocker_id), {})
			if blocker_id < 0 or seen_blockers.has(str(blocker_id)) or blocker.is_empty():
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			seen_blockers[str(blocker_id)] = true
			if int(blocker.get("controller_seat", -1)) != actor:
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			if str(blocker.get("zone", "")) != "battlefield":
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			if str(blocker.get("kind", "")) not in ["unit", "leader"]:
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			if not DerivedState.can_block(blocker, actor):
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			var declaration := _find_declaration(pending, attacker_id)
			if declaration.is_empty():
				result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
				break
			if int(declaration.get("target_seat", -1)) != actor:
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			var attacker_card: Dictionary = state.card_instances.get(str(attacker_id), {})
			if CapabilityRules.cannot_be_blocked(attacker_card):
				result = engine._err(engine.ERROR_CODES.UNBLOCKABLE_ATTACKER)
				break
		if result.get("ok", false):
			result = _validate_defender_may_submit(engine, pending, actor)
			if result.get("ok", false) and not assignments_satisfy_must_be_blocked(state, actor, pending, assignments):
				result = engine._err(engine.ERROR_CODES.MUST_BE_BLOCKED_REQUIRED)
	return result


static func _validate_defender_may_submit(engine: GameEngine, pending: Dictionary, actor: int) -> Dictionary:
	var pending_defenders: Array = pending.get("pending_defenders", [])
	for raw_defender in pending_defenders:
		if int(raw_defender) == actor:
			return {"ok": true}
	var submissions = pending.get("block_submissions", {})
	if submissions is Dictionary and (submissions as Dictionary).has(str(actor)):
		return engine._err(engine.ERROR_CODES.BLOCKS_ALREADY_SUBMITTED)
	return engine._err(engine.ERROR_CODES.NOT_DEFENDING_PLAYER)


static func legal_blocker_ids_for_defender(state: GameState, defender: int) -> Array:
	var blockers: Array = []
	if state == null or defender < 0 or defender >= state.players.size():
		return blockers
	var player: Dictionary = state.get_player(defender)
	for raw_iid in player.get("zones", {}).get("battlefield", []):
		var blocker_id := int(raw_iid)
		var blocker: Dictionary = state.card_instances.get(str(blocker_id), {})
		if DerivedState.can_block(blocker, defender):
			blockers.append(blocker_id)
	return blockers


## must_be_blocked demand for one defender, deterministic and bounded:
## declarations are considered in declaration order; each must_be_blocked
## attacker (excluding cannot_be_blocked attackers, which take precedence)
## demands one blocker while legal blockers remain. When fewer legal blockers
## than demanding attackers exist, the earliest-declared attackers are required
## to be blocked (all legal blockers must be used).
static func must_be_blocked_attacker_ids(state: GameState, defender: int, pending: Dictionary) -> Array:
	var required: Array = []
	if state == null or pending.is_empty() or defender < 0:
		return required
	var available := legal_blocker_ids_for_defender(state, defender).size()
	if available <= 0:
		return required
	for raw_decl in pending.get("declarations", []):
		if required.size() >= available:
			break
		if not (raw_decl is Dictionary):
			continue
		var decl: Dictionary = raw_decl
		if int(decl.get("target_seat", -1)) != defender:
			continue
		var attacker_id := int(decl.get("instance_id", -1))
		var attacker: Dictionary = state.card_instances.get(str(attacker_id), {})
		if attacker.is_empty():
			continue
		if not CapabilityRules.must_be_blocked(attacker):
			continue
		required.append(attacker_id)
	return required


static func assignments_satisfy_must_be_blocked(
	state: GameState, defender: int, pending: Dictionary, assignments: Array
) -> bool:
	var required := must_be_blocked_attacker_ids(state, defender, pending)
	if required.is_empty():
		return true
	var covered: Dictionary = {}
	for raw_assignment in assignments:
		if raw_assignment is Dictionary:
			var attacker_id := int((raw_assignment as Dictionary).get("attacker_instance_id", -1))
			if required.has(attacker_id):
				covered[attacker_id] = true
	for raw_required in required:
		if not covered.has(int(raw_required)):
			return false
	return true


static func defender_requires_block(state: GameState, defender: int, pending: Dictionary) -> bool:
	return not must_be_blocked_attacker_ids(state, defender, pending).is_empty()


static func pending_has_block_requirement(state: GameState, pending: Dictionary) -> bool:
	var defenders: Array = pending.get("pending_defenders", [])
	for raw_defender in defenders:
		if defender_requires_block(state, int(raw_defender), pending):
			return true
	return false


static func _find_declaration(pending: Dictionary, attacker_id: int) -> Dictionary:
	for entry in pending.get("declarations", []):
		if int(entry.get("instance_id", -1)) == attacker_id:
			return entry
	return {}


static func _record_block_submission(pending: Dictionary, actor: int, assignments: Array, skipped: bool) -> void:
	var raw_submissions = pending.get("block_submissions", {})
	var submissions: Dictionary = raw_submissions if raw_submissions is Dictionary else {}
	submissions[str(actor)] = {"assignments": assignments.duplicate(true), "skipped": skipped}
	pending["block_submissions"] = submissions
	var remaining: Array = []
	for raw_defender in pending.get("pending_defenders", []):
		if int(raw_defender) != actor:
			remaining.append(int(raw_defender))
	pending["pending_defenders"] = remaining


static func apply_assign_blockers(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	var normalized: Array = []
	for raw_assignment in action.get("payload", {}).get("assignments", []):
		if raw_assignment is Dictionary:
			(
				normalized
				. append(
					{
						"blocker_instance_id": int((raw_assignment as Dictionary).get("blocker_instance_id", -1)),
						"attacker_instance_id": int((raw_assignment as Dictionary).get("attacker_instance_id", -1)),
					}
				)
			)
	_record_block_submission(pending, actor, normalized, false)
	engine._append_event(events, "blocks_submitted", actor, {})
	if (pending.get("pending_defenders", []) as Array).is_empty():
		_finalize_block_submissions(engine, pending, events)
	else:
		engine.state.step = GameState.Step.COMBAT_DECLARE_BLOCKERS


## Applies every defender's hidden block submission atomically once all
## defenders have submitted: commits blockers, reveals blockers_assigned /
## blocks_skipped batches in APNAP order, emits unit_blocks/unit_blocked, and
## opens the pre-damage block-trigger window.
static func _finalize_block_submissions(engine: GameEngine, pending: Dictionary, events: Array) -> void:
	var raw_submissions = pending.get("block_submissions", {})
	var submissions: Dictionary = raw_submissions if raw_submissions is Dictionary else {}
	var target_seats: Array = []
	for raw_decl in pending.get("declarations", []):
		if raw_decl is Dictionary:
			var target_seat := int((raw_decl as Dictionary).get("target_seat", -1))
			if target_seat >= 0 and not target_seats.has(target_seat):
				target_seats.append(target_seat)
	var ordered_defenders: Array = engine._apnap_order(target_seats)
	var blockers: Array = []
	for raw_defender in ordered_defenders:
		var defender := int(raw_defender)
		if not engine.state.is_player_alive(defender):
			continue
		var raw_submission = submissions.get(str(defender), {})
		var submission: Dictionary = raw_submission if raw_submission is Dictionary else {}
		var raw_assignments = submission.get("assignments", [])
		var assignments: Array = raw_assignments if raw_assignments is Array else []
		var skipped := bool(submission.get("skipped", true)) if not submission.is_empty() else true
		var revealed: Array = []
		for raw_assignment in assignments:
			if not (raw_assignment is Dictionary):
				continue
			var blocker_id := int((raw_assignment as Dictionary).get("blocker_instance_id", -1))
			var attacker_id := int((raw_assignment as Dictionary).get("attacker_instance_id", -1))
			var blocker: Dictionary = engine.state.card_instances.get(str(blocker_id), {})
			if blocker.is_empty() or str(blocker.get("zone", "")) != "battlefield":
				continue
			if int(blocker.get("controller_seat", -1)) != defender:
				continue
			ZoneMover.commit_card(
				engine, blocker, events, {"reason": "block", "actor_seat": defender, "source": blocker_id}
			)
			var record := {
				"blocker_instance_id": blocker_id,
				"attacker_instance_id": attacker_id,
				"defender_seat": defender,
			}
			blockers.append(record)
			revealed.append(record)
		if not revealed.is_empty():
			engine._append_event(
				events, "blockers_assigned", defender, {"assignments": GameState.canonicalize(revealed)}
			)
		elif skipped:
			engine._append_event(events, "blocks_skipped", defender, {"skipped_all": false})
	pending["blockers"] = blockers
	pending["block_submissions"] = {}
	pending["pending_defenders"] = []
	pending["step"] = "resolve"
	engine.state.step = GameState.Step.COMBAT_DAMAGE
	_emit_block_events(engine, pending, events)
	_open_block_trigger_window(engine, events)


static func _open_block_trigger_window(engine: GameEngine, events: Array) -> void:
	## RESET-17C / LEX 3.8(3): after all defenders declared blockers and before
	## combat damage, resolve unit_blocks/unit_blocked triggers APNAP. Combat is
	## parked in deferred_combat so trigger-order/target decisions can open; the
	## combat resolve step returns automatically when the window closes.
	_synthesize_vigil_keyword_triggers(engine, engine.state.pending_decision)
	if engine.state.pending_triggers.is_empty():
		return
	TriggerSystem.sort_pending_by_apnap(engine)
	var combat_state: Dictionary = engine.state.pending_decision.duplicate(true)
	engine.state.pending_decision = {}
	engine.state.deferred_combat = combat_state
	engine._resolve_pending_triggers(events)


static func _synthesize_vigil_keyword_triggers(engine: GameEngine, pending: Dictionary) -> void:
	## Raw combat-config convenience: a blocker with Vigil keyword metadata but no
	## explicit unit_blocks triggered ability still gets a normal Vigil trigger in
	## the block window (with source/attacker fizzle semantics). If an explicit
	## unit_blocks ability exists (RESET-16 template), it is used instead.
	var raw_blockers = pending.get("blockers", [])
	if not (raw_blockers is Array):
		return
	for raw_record in raw_blockers as Array:
		if not (raw_record is Dictionary):
			continue
		var record: Dictionary = raw_record
		var blocker_id := int(record.get("blocker_instance_id", -1))
		var attacker_id := int(record.get("attacker_instance_id", -1))
		var defender_seat := int(record.get("defender_seat", -1))
		var blocker: Dictionary = engine.state.card_instances.get(str(blocker_id), {})
		if blocker.is_empty() or str(blocker.get("zone", "")) != "battlefield":
			continue
		if int(blocker.get("controller_seat", -1)) != defender_seat:
			continue
		var vigil_n := CombatModifiers.vigil_amount(blocker)
		if vigil_n <= 0 or _has_unit_blocks_trigger(blocker):
			continue
		(
			engine
			. state
			. pending_triggers
			. append(
				{
					"seat": defender_seat,
					"source_kind": "ability",
					"source_instance_id": blocker_id,
					"ability_index": -1,
					"trigger": "unit_blocks",
					"effects":
					[
						{
							"op": "modify_stats",
							"power": -vigil_n,
							"toughness": 0,
							"duration": "until_end_of_turn",
							"target_from": "event_attacker",
						}
					],
					"context":
					{
						"blocker_instance_id": blocker_id,
						"instance_id": blocker_id,
						"attacker_instance_id": attacker_id,
						"attacker": attacker_id,
						"defender_seat": defender_seat,
					},
					"synthetic_vigil": true,
				}
			)
		)


static func _has_unit_blocks_trigger(card: Dictionary) -> bool:
	var abilities = card.get("abilities", [])
	if not (abilities is Array):
		return false
	for raw_ability in abilities as Array:
		if not (raw_ability is Dictionary):
			continue
		var ability: Dictionary = raw_ability
		if str(ability.get("kind", "")) != "triggered":
			continue
		if EventContext.canonical_event_name(str(ability.get("trigger", ""))) == "unit_blocks":
			return true
	return false


static func _emit_block_events(engine: GameEngine, pending: Dictionary, events: Array) -> void:
	var blockers: Array = pending.get("blockers", [])
	var declarations: Array = pending.get("declarations", [])
	var attackers_with_blockers: Dictionary = {}
	for raw_record in blockers:
		if not (raw_record is Dictionary):
			continue
		var record: Dictionary = raw_record
		var blocker_id := int(record.get("blocker_instance_id", -1))
		var attacker_id := int(record.get("attacker_instance_id", -1))
		var defender_seat := int(record.get("defender_seat", -1))
		var blocker_card: Dictionary = engine.state.card_instances.get(str(blocker_id), {})
		var attacker_card: Dictionary = engine.state.card_instances.get(str(attacker_id), {})
		var blocker_card_id := str(blocker_card.get("card_id", ""))
		var attacker_card_id := str(attacker_card.get("card_id", ""))
		EventEmittersCombat.emit_unit_blocks(
			engine, events, defender_seat, blocker_id, attacker_id, blocker_card_id, attacker_card_id
		)
		if not attackers_with_blockers.has(attacker_id):
			attackers_with_blockers[attacker_id] = []
		(attackers_with_blockers[attacker_id] as Array).append(blocker_id)
	for raw_decl in declarations:
		if not (raw_decl is Dictionary):
			continue
		var attacker_id2 := int((raw_decl as Dictionary).get("instance_id", -1))
		if not attackers_with_blockers.has(attacker_id2):
			continue
		var linked: Array = attackers_with_blockers[attacker_id2]
		var defender_target := int((raw_decl as Dictionary).get("target_seat", -1))
		var attacker_card2: Dictionary = engine.state.card_instances.get(str(attacker_id2), {})
		var attacker_controller := int(attacker_card2.get("controller_seat", -1))
		var attacker_card_id2 := str(attacker_card2.get("card_id", ""))
		EventEmittersCombat.emit_unit_blocked(
			engine, events, attacker_controller, attacker_id2, attacker_card_id2, defender_target, linked
		)


static func validate_skip_blocks(engine: GameEngine, actor: int) -> Dictionary:
	var pending: Dictionary = engine.state.pending_decision
	if engine.state.game_over:
		return engine._err(engine.ERROR_CODES.GAME_OVER)
	if (
		engine.state.phase != GameState.Phase.COMBAT
		or str(pending.get("type", "")) != "combat"
		or str(pending.get("step", "")) != "blocks"
	):
		return engine._err(engine.ERROR_CODES.NOT_IN_COMBAT)
	var result := _validate_defender_may_submit(engine, pending, actor)
	if not result.get("ok", false):
		return result
	if defender_requires_block(engine.state, actor, pending):
		return engine._err(engine.ERROR_CODES.MUST_BE_BLOCKED_REQUIRED)
	return result


static func _is_defender_for_pending(pending: Dictionary, actor: int) -> bool:
	for entry in pending.get("declarations", []):
		if int(entry.get("target_seat", -1)) == actor:
			return true
	return false


static func apply_skip_blocks(engine: GameEngine, actor: int, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	_record_block_submission(pending, actor, [], true)
	engine._append_event(events, "blocks_submitted", actor, {})
	if (pending.get("pending_defenders", []) as Array).is_empty():
		_finalize_block_submissions(engine, pending, events)
	else:
		engine.state.step = GameState.Step.COMBAT_DECLARE_BLOCKERS


static func validate_resolve_combat(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var result := {"ok": true}
	var pending: Dictionary = engine.state.pending_decision
	if engine.state.game_over:
		result = engine._err(engine.ERROR_CODES.GAME_OVER)
	elif str(pending.get("type", "")) != "combat":
		result = engine._err(engine.ERROR_CODES.NOT_IN_COMBAT)
	elif str(pending.get("step", "")) != "resolve":
		result = engine._err(engine.ERROR_CODES.BLOCKS_NOT_RESOLVED)
	elif actor != int(pending.get("attacker_seat", -1)):
		result = engine._err(engine.ERROR_CODES.NOT_ACTIVE_PLAYER)
	else:
		result = _validate_attacker_orders(engine, action)
	return result


static func _validate_attacker_orders(engine: GameEngine, action: Dictionary) -> Dictionary:
	var raw_payload = action.get("payload", {})
	if not (raw_payload is Dictionary):
		return engine._err(engine.ERROR_CODES.INVALID_ATTACKER_ORDER)
	var payload: Dictionary = raw_payload
	if not payload.has("attacker_orders"):
		return {"ok": true}
	var raw_orders = payload.get("attacker_orders", {})
	if not (raw_orders is Dictionary):
		return engine._err(engine.ERROR_CODES.INVALID_ATTACKER_ORDER)
	var pending: Dictionary = engine.state.pending_decision
	var declarations = pending.get("declarations", [])
	var blockers = pending.get("blockers", [])
	var declared_ids: Array = []
	if declarations is Array:
		for raw_decl in declarations:
			if raw_decl is Dictionary:
				declared_ids.append(int((raw_decl as Dictionary).get("instance_id", -1)))
	var orders: Dictionary = raw_orders
	for raw_key in orders.keys():
		if not _attacker_order_valid(declared_ids, blockers, raw_key, orders[raw_key]):
			return engine._err(engine.ERROR_CODES.INVALID_ATTACKER_ORDER)
	return {"ok": true}


static func _attacker_order_valid(declared_ids: Array, blockers: Variant, raw_key: Variant, raw_order: Variant) -> bool:
	var key_text := str(raw_key)
	if not key_text.is_valid_int():
		return false
	var attacker_id := int(key_text)
	var assigned := _blockers_for_attacker(blockers, attacker_id)
	if not declared_ids.has(attacker_id) or assigned.is_empty() or not (raw_order is Array):
		return false
	var order: Array = raw_order
	var seen: Array = []
	var valid := order.size() == assigned.size()
	for raw_bid in order:
		if not valid:
			break
		if raw_bid is String or raw_bid is bool or raw_bid is Dictionary or raw_bid is Array:
			valid = false
		elif raw_bid is float and float(raw_bid) != floor(float(raw_bid)):
			valid = false
		else:
			var bid := int(raw_bid)
			if not assigned.has(bid) or seen.has(bid):
				valid = false
			else:
				seen.append(bid)
	return valid


static func apply_resolve_combat(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	var declarations: Array = pending.get("declarations", [])
	var blockers: Array = pending.get("blockers", [])
	StatEffects.recompute(engine)
	var player_damage: Array = []  # [{target_seat, damage}]
	for entry in declarations:
		var iid := int(entry.get("instance_id", -1))
		var target := int(entry.get("target_seat", -1))
		var attacker: Dictionary = engine.state.card_instances.get(str(iid), {})
		if attacker.is_empty() or str(attacker.get("zone", "")) != "battlefield":
			continue
		var power := maxi(0, int(attacker.get("power", 0)))
		var assigned := _blockers_for_attacker(blockers, iid)
		if assigned.is_empty() or CapabilityRules.cannot_be_blocked(attacker):
			_record_unblocked_damage(engine, actor, iid, target, power, player_damage, events)
		else:
			var blocked_result := _resolve_blocked(engine, actor, iid, attacker, assigned, action, events)
			var breakthrough_damage := int(blocked_result.get("player_damage", 0))
			if breakthrough_damage > 0 and _is_valid_attack_target(engine.state, actor, target):
				(
					player_damage
					. append(
						{
							"target_seat": target,
							"damage": breakthrough_damage,
							"attacker_instance_id": iid,
							"source": "breakthrough",
						}
					)
				)
	# Apply unblocked damage to players simultaneously (after all damage assigned).
	var eliminated: Array = []
	for item in player_damage:
		var target_seat := int(item.get("target_seat", -1))
		if target_seat < 0 or target_seat >= engine.state.players.size():
			continue
		var damage_amount := int(item.get("damage", 0))
		var attacker_instance_id := int(item.get("attacker_instance_id", -1))
		var applied := EffectExecutor.apply_damage_to_player(
			engine, actor, target_seat, damage_amount, events, {"kind": "combat", "source_id": attacker_instance_id}
		)
		var after := int(applied.get("life_after", 0))
		(
			EventEmittersCombat
			. emit_damage_to_player(
				engine,
				events,
				actor,
				target_seat,
				{
					"amount": damage_amount,
					"kind": "combat",
					"source_id": attacker_instance_id,
					"attacker_instance_id": attacker_instance_id,
					"absorbed": int(applied.get("absorbed", 0)),
					"ward_absorbed": int(applied.get("ward_absorbed", 0)),
					"shield_absorbed": int(applied.get("shield_absorbed", 0)),
					"life_before": int(applied.get("life_before", 0)),
					"life_after": after,
					"remaining": int(applied.get("damage", 0)),
				}
			)
		)
		if after <= 0 and not eliminated.has(target_seat):
			eliminated.append(target_seat)
	StatEffects.recompute(engine)
	cleanup_lethal(engine, events)
	engine.state.pending_decision = {}
	engine.state.step = GameState.Step.NONE
	# Clear attacking-only static modifiers after combat ends.
	StatEffects.recompute(engine)
	engine._append_event(events, "combat_resolved", actor, {})
	for seat in eliminated:
		if engine.state.is_player_alive(int(seat)):
			engine._eliminate_player(int(seat), "life_zero", events)
	engine._check_victory(events)
	if not engine.state.game_over:
		engine._resolve_pending_triggers(events)


static func _record_unblocked_damage(
	engine: GameEngine, _actor: int, attacker_id: int, target: int, power: int, player_damage: Array, _events: Array
) -> void:
	if not _is_valid_attack_target(engine.state, _actor, target):
		return
	for item in player_damage:
		if int(item.get("target_seat", -1)) == target:
			item["damage"] = int(item.get("damage", 0)) + power
			return
	player_damage.append({"target_seat": target, "damage": power, "attacker_instance_id": attacker_id})


static func _blockers_for_attacker(blockers: Array, attacker_id: int) -> Array:
	var result: Array = []
	for b in blockers:
		if int(b.get("attacker_instance_id", -1)) == attacker_id:
			result.append(int(b.get("blocker_instance_id", -1)))
	return result


static func _resolve_blocked(
	engine: GameEngine,
	actor: int,
	attacker_id: int,
	attacker: Dictionary,
	blocker_ids: Array,
	action: Dictionary,
	events: Array
) -> Dictionary:
	# Final effective power after block-window Vigil/modifiers and counters (LEX 3.8).
	var attacker_power := maxi(0, int(attacker.get("power", 0)))
	var order: Array = blocker_ids.duplicate()
	var provided: Dictionary = action.get("payload", {}).get("attacker_orders", {})
	if provided.has(str(attacker_id)):
		order = []
		for bid in provided[str(attacker_id)]:
			order.append(int(bid))
	# Each blocker deals damage to attacker simultaneously.
	for bid in blocker_ids:
		var blocker: Dictionary = engine.state.card_instances.get(str(int(bid)), {})
		if blocker.is_empty() or str(blocker.get("zone", "")) != "battlefield":
			continue
		var bpower := maxi(0, int(blocker.get("power", 0)))
		attacker["damage"] = int(attacker.get("damage", 0)) + bpower
		var blocker_seat := int(blocker.get("controller_seat", actor))
		_emit_damage_to_card(
			engine, events, blocker_seat, int(bid), attacker_id, bpower, "combat", "blocker_to_attacker"
		)
	# Attacker assigns damage to blockers in declared order (lethal-first, excess to last).
	if order.is_empty():
		order = blocker_ids.duplicate()
	var valid_order: Array = []
	for bid in order:
		if not blocker_ids.has(int(bid)):
			continue
		var b: Dictionary = engine.state.card_instances.get(str(int(bid)), {})
		if b.is_empty() or str(b.get("zone", "")) != "battlefield":
			continue
		valid_order.append(int(bid))
	var blocker_entries: Array = []
	for bid2 in valid_order:
		var blocker2: Dictionary = engine.state.card_instances.get(str(int(bid2)), {})
		var lethal: int = maxi(0, int(blocker2.get("toughness", 0)) - int(blocker2.get("damage", 0)))
		blocker_entries.append({"instance_id": int(bid2), "lethal": lethal})
	var assignment := CombatModifiers.compute_attack_assignment(
		attacker_power, CombatModifiers.breakthrough_amount(attacker), blocker_entries
	)
	var assigned_blockers: Array = assignment.get("blockers", [])
	for raw_assignment in assigned_blockers:
		var assigned_entry: Dictionary = raw_assignment
		var assign := int(assigned_entry.get("assigned", 0))
		if assign <= 0:
			continue
		var bid3 := int(assigned_entry.get("instance_id", -1))
		var blocker3: Dictionary = engine.state.card_instances.get(str(bid3), {})
		if blocker3.is_empty() or str(blocker3.get("zone", "")) != "battlefield":
			continue
		blocker3["damage"] = int(blocker3.get("damage", 0)) + assign
		_emit_damage_to_card(engine, events, actor, attacker_id, bid3, assign, "combat", "attacker_to_blocker")
	return {"player_damage": int(assignment.get("player_damage", 0))}


static func _emit_damage_to_card(
	engine: GameEngine,
	events: Array,
	actor_seat: int,
	source_id: int,
	target_id: int,
	amount: int,
	kind: String,
	cause: String
) -> void:
	var source_card: Dictionary = engine.state.card_instances.get(str(source_id), {})
	var controller := int(source_card.get("controller_seat", actor_seat))
	EventEmittersCombat.emit_damage_to_card(
		engine, events, actor_seat, controller, source_id, target_id, amount, kind, cause
	)


static func cleanup_lethal(engine: GameEngine, events: Array) -> void:
	# Recompute after each destruction pass so removal of static stat auras can make
	# other permanents lethal at the same checkpoint (rules 5.5/6.4).
	var changed := true
	var guard := 0
	while changed and guard < 20:
		changed = false
		guard += 1
		StatEffects.recompute(engine)
		for player in engine.state.players:
			var battlefield: Array = player.get("zones", {}).get("battlefield", []).duplicate()
			for raw_iid in battlefield:
				var iid := int(raw_iid)
				var card: Dictionary = engine.state.card_instances.get(str(iid), {})
				if card.is_empty() or str(card.get("zone", "")) != "battlefield":
					continue
				if str(card.get("kind", "")) not in ["unit", "leader"]:
					continue
				var toughness := int(card.get("toughness", 0))
				var damage := int(card.get("damage", 0))
				if damage >= toughness:
					changed = true
					if str(card.get("kind", "")) == "leader":
						engine._destroy_or_sacrifice_leader(
							int(player.get("seat", -1)), iid, events, "destroyed", "lethal"
						)
					else:
						engine._destroy_nonleader(player, iid, events, "lethal")
