class_name TriggerSystem
extends RefCounted
## Trigger collection, APNAP ordering, and pending-trigger resolution (M3/M5).
## Cross-player order is APNAP. Within one player's queued triggers, the player
## chooses which trigger resolves next when two or more of their triggers are pending.


static func trigger_event(engine, trigger_name: String, seats: Array, context: Dictionary, events: Array) -> void:
	var canonical_trigger := EventContext.canonical_event_name(trigger_name)
	var entries: Array = []
	var seen: Dictionary = {}
	for raw_seat in seats:
		var seat := int(raw_seat)
		if seen.has(seat) or not engine.state.is_player_alive(seat):
			continue
		seen[seat] = true
		entries.append({"trigger": canonical_trigger, "seat": seat, "context": context})
	queue_events(engine, entries)
	resolve_pending(engine, events)


static func queue_events(engine, entries: Array) -> void:
	if entries.is_empty() or engine.state.game_over:
		return
	var seats: Array = []
	var doctrine_contexts: Dictionary = {}
	var doctrine_triggers: Array = []
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var entry_seat := int(entry.get("seat", -1))
		if entry_seat >= 0 and not seats.has(entry_seat):
			seats.append(entry_seat)
		var entry_trigger := EventContext.canonical_event_name(str(entry.get("trigger", "")))
		if entry_trigger != "" and not doctrine_contexts.has(entry_trigger):
			doctrine_contexts[entry_trigger] = (
				entry.get("context", {}) if entry.get("context", {}) is Dictionary else {}
			)
			doctrine_triggers.append(entry_trigger)
	var living: Array = engine.state.get_living_seats_in_turn_order()
	for raw_living in living:
		var living_seat := int(raw_living)
		if not seats.has(living_seat):
			seats.append(living_seat)
	for seat in apnap_order(engine, seats):
		for entry in entries:
			if not (entry is Dictionary) or int(entry.get("seat", -1)) != seat:
				continue
			var context: Dictionary = entry.get("context", {}) if entry.get("context", {}) is Dictionary else {}
			var canonical_trigger := EventContext.canonical_event_name(str(entry.get("trigger", "")))
			_collect_triggers_for_seat(engine, canonical_trigger, seat, context)
		# Persistent player-attached sources (Doctrines, future passive sources)
		# are evaluated once per alive seat in APNAP order on every triggerable
		# canonical event, independent of whether card/operation sources requested
		# trigger collection for that seat.
		if living.has(seat):
			for raw_trigger in doctrine_triggers:
				var trigger_text := str(raw_trigger)
				var trigger_context: Dictionary = (
					doctrine_contexts.get(trigger_text, {})
					if doctrine_contexts.get(trigger_text, {}) is Dictionary
					else {}
				)
				_collect_doctrine_triggers(engine, seat, trigger_text, trigger_context)


static func sort_pending_by_apnap(engine) -> void:
	## Stable APNAP sort of currently queued triggers (used by the RESET-17C
	## block-trigger window where several block events queue triggers together).
	var pending: Array = engine.state.pending_triggers
	if pending.size() <= 1:
		return
	var seats: Array = []
	for entry in pending:
		if entry is Dictionary:
			seats.append(int((entry as Dictionary).get("seat", -1)))
	var ordered_seats: Array = []
	for seat in apnap_order(engine, seats):
		if not ordered_seats.has(int(seat)):
			ordered_seats.append(int(seat))
	var extra_seats: Array = []
	for raw_seat in seats:
		var seat_value := int(raw_seat)
		if not ordered_seats.has(seat_value) and not extra_seats.has(seat_value):
			extra_seats.append(seat_value)
	extra_seats.sort()
	ordered_seats.append_array(extra_seats)
	var buckets: Dictionary = {}
	for entry in pending:
		if not (entry is Dictionary):
			continue
		var seat_key := int((entry as Dictionary).get("seat", -1))
		if not buckets.has(seat_key):
			buckets[seat_key] = []
		(buckets[seat_key] as Array).append(entry)
	var sorted: Array = []
	for seat_key2 in ordered_seats:
		if buckets.has(int(seat_key2)):
			sorted.append_array(buckets[int(seat_key2)])
	engine.state.pending_triggers = sorted


static func apnap_order(engine, seats: Array) -> Array:
	var unique: Array = []
	for raw in seats:
		var seat := int(raw)
		if not unique.has(seat):
			unique.append(seat)
	var living: Array = engine.state.get_living_seats_in_turn_order()
	var start_idx := living.find(engine.state.active_seat)
	if start_idx < 0:
		start_idx = 0
	var ordered: Array = []
	for i in range(living.size()):
		var seat2 := int(living[(start_idx + i) % living.size()])
		if unique.has(seat2):
			ordered.append(seat2)
	return ordered


static func _collect_triggers_for_seat(engine, trigger_name: String, seat: int, context: Dictionary) -> void:
	if engine.state.game_over or not engine.state.is_player_alive(seat):
		return
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	var ctx: Dictionary = context.duplicate(true)
	var op_ids: Array = player.get("zones", {}).get("operation_zone", []).duplicate()
	for raw_id in op_ids:
		var iid := int(raw_id)
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if card.is_empty():
			continue
		if EventContext.canonical_event_name(str(card.get("trigger", ""))) != trigger_name:
			continue
		if not _condition_passes(card.get("condition", null), trigger_name, ctx, iid, engine, seat):
			continue
		(
			engine
			. state
			. pending_triggers
			. append(
				{
					"seat": seat,
					"source_kind": "operation",
					"source_instance_id": iid,
					"ability_index": -1,
					"trigger": trigger_name,
					"effects": _copy_effects(card.get("effects", [])),
					"context": ctx.duplicate(true),
				}
			)
		)
	var battlefield: Array = player.get("zones", {}).get("battlefield", []).duplicate()
	for raw_id in battlefield:
		var iid2 := int(raw_id)
		var src: Dictionary = engine.state.card_instances.get(str(iid2), {})
		if src.is_empty() or int(src.get("controller_seat", -1)) != seat:
			continue
		_collect_ability_triggers(engine, seat, src, trigger_name, ctx, "battlefield")
	var graveyard: Array = player.get("zones", {}).get("graveyard", []).duplicate()
	for raw_id3 in graveyard:
		var iid3 := int(raw_id3)
		var src_g: Dictionary = engine.state.card_instances.get(str(iid3), {})
		if src_g.is_empty() or str(src_g.get("zone", "")) != "graveyard":
			continue
		if bool(src_g.get("is_token", false)):
			continue
		# Graveyard sources belong to the player whose graveyard holds them; in
		# normal play this is also the card's owner (GAME_RULES 4.4).
		if int(src_g.get("owner_seat", -1)) != seat:
			continue
		var snapshot = ctx.get("snapshot", null)
		if (
			snapshot is Dictionary
			and trigger_name in ["unit_destroyed", "permanent_destroyed", "leader_destroyed"]
			and int((snapshot as Dictionary).get("instance_id", -2)) == iid3
		):
			_collect_snapshot_ability_triggers(engine, seat, snapshot, src_g, trigger_name, ctx, iid3)
			continue
		_collect_ability_triggers(engine, seat, src_g, trigger_name, ctx, "graveyard")


static func _collect_ability_triggers(
	engine, seat: int, source: Dictionary, trigger_name: String, ctx: Dictionary, source_zone: String
) -> void:
	var iid := int(source.get("instance_id", -1))
	var abilities = source.get("abilities", [])
	if not (abilities is Array):
		return
	for idx in range((abilities as Array).size()):
		var ab = (abilities as Array)[idx]
		if not (ab is Dictionary) or str(ab.get("kind", "")) != "triggered":
			continue
		if _ability_source_zone(ab) != source_zone:
			continue
		if EventContext.canonical_event_name(str(ab.get("trigger", ""))) != trigger_name:
			continue
		if not _ability_trigger_passes(engine, ab, trigger_name, ctx, iid, seat):
			continue
		var explicit_limit := false
		if LimitsLedger.has_limits(ab):
			if not LimitsLedger.is_available(engine, seat, source, idx, ab):
				continue
			var limits := LimitsLedger.normalize_limits(ab)
			if bool(limits.get("legacy_once_per_turn", false)):
				LimitsLedger.mark_used(engine, seat, source, idx, ab)
			else:
				explicit_limit = true
		var entry_context: Dictionary = ctx.duplicate(true)
		var ability_selectors = ab.get("selectors", {})
		if ability_selectors is Dictionary and not (ability_selectors as Dictionary).is_empty():
			entry_context["ability_selectors"] = (ability_selectors as Dictionary).duplicate(true)
			if not entry_context.has("selectors"):
				entry_context["selectors"] = (ability_selectors as Dictionary).duplicate(true)
		if explicit_limit:
			entry_context["trigger_limit_meta"] = {"seat": seat, "source_instance_id": iid, "ability_index": idx}
		var entry := {
			"seat": seat,
			"source_kind": "ability",
			"source_instance_id": iid,
			"ability_index": idx,
			"trigger": trigger_name,
			"effects": _copy_effects(ab.get("effects", [])),
			"context": entry_context,
		}
		if ab.get("selectors", null) is Dictionary and not (ab.get("selectors", {}) as Dictionary).is_empty():
			entry["ability_selectors"] = (ab.get("selectors", {}) as Dictionary).duplicate(true)
		if source_zone != "battlefield":
			entry["source_zone"] = source_zone
		engine.state.pending_triggers.append(entry)


static func _collect_snapshot_ability_triggers(
	engine,
	seat: int,
	snapshot: Dictionary,
	_source: Dictionary,
	trigger_name: String,
	ctx: Dictionary,
	source_instance_id: int
) -> void:
	var abilities = snapshot.get("abilities", [])
	if not (abilities is Array):
		return
	for idx in range((abilities as Array).size()):
		var ab = (abilities as Array)[idx]
		if not (ab is Dictionary) or str(ab.get("kind", "")) != "triggered":
			continue
		if _ability_source_zone(ab) not in ["battlefield", "graveyard"]:
			continue
		if EventContext.canonical_event_name(str(ab.get("trigger", ""))) != trigger_name:
			continue
		if not _ability_trigger_passes(engine, ab, trigger_name, ctx, source_instance_id, seat):
			continue
		var entry_context: Dictionary = ctx.duplicate(true)
		var ability_selectors = ab.get("selectors", {})
		if ability_selectors is Dictionary and not (ability_selectors as Dictionary).is_empty():
			entry_context["ability_selectors"] = (ability_selectors as Dictionary).duplicate(true)
			if not entry_context.has("selectors"):
				entry_context["selectors"] = (ability_selectors as Dictionary).duplicate(true)
		var entry := {
			"seat": seat,
			"source_kind": "ability",
			"source_instance_id": source_instance_id,
			"ability_index": idx,
			"trigger": trigger_name,
			"effects": _copy_effects(ab.get("effects", [])),
			"context": entry_context,
			"source_zone": "graveyard",
			"snapshot_source": true,
		}
		if ab.get("selectors", null) is Dictionary and not (ab.get("selectors", {}) as Dictionary).is_empty():
			entry["ability_selectors"] = (ab.get("selectors", {}) as Dictionary).duplicate(true)
		engine.state.pending_triggers.append(entry)


static func doctrine_source_instance_id(seat: int) -> int:
	return -2 - seat


static func _doctrine_config_for_seat(engine, seat: int) -> Dictionary:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return {}
	var raw_doctrine = player.get("doctrine", {})
	if not (raw_doctrine is Dictionary):
		return {}
	var raw_config = (raw_doctrine as Dictionary).get("config", {})
	return raw_config if raw_config is Dictionary else {}


static func doctrine_source_for_seat(engine, seat: int) -> Dictionary:
	var player: Dictionary = engine.state.get_player(seat)
	var config := _doctrine_config_for_seat(engine, seat)
	var raw_doctrine = player.get("doctrine", {}) if not player.is_empty() else {}
	var doc_id := ""
	if raw_doctrine is Dictionary:
		doc_id = str((raw_doctrine as Dictionary).get("id", ""))
	if doc_id == "":
		doc_id = str(config.get("id", ""))
	var faction := str(config.get("faction", ""))
	if faction == "" and not player.is_empty():
		faction = str(player.get("primary_faction", ""))
	var factions: Array = [] if faction == "" else [faction]
	var raw_abilities = config.get("abilities", [])
	return {
		"instance_id": doctrine_source_instance_id(seat),
		"card_id": doc_id,
		"name": str(config.get("name", doc_id)),
		"kind": "doctrine",
		"factions": factions,
		"controller_seat": seat,
		"owner_seat": seat,
		"zone": "doctrine",
		"power": 0,
		"toughness": 0,
		"abilities": (raw_abilities as Array).duplicate(true) if raw_abilities is Array else [],
	}


static func _doctrine_limit_ability(ability: Dictionary) -> Dictionary:
	var effective: Dictionary = ability.duplicate(true)
	var raw_limits = effective.get("limits", null)
	var has_explicit := raw_limits is Dictionary and not (raw_limits as Dictionary).is_empty()
	if not has_explicit and bool(effective.get("once_per_turn", false)):
		# Doctrine triggered once-per-turn uses the shared limits ledger rather
		# than per-card `abilities_used` markers (there is no card instance).
		effective["limits"] = {"per_turn": 1}
	return effective


static func _collect_doctrine_triggers(engine, seat: int, trigger_name: String, context: Dictionary) -> void:
	if engine.state.game_over or trigger_name == "" or not engine.state.is_player_alive(seat):
		return
	var config := _doctrine_config_for_seat(engine, seat)
	if config.is_empty():
		return
	var raw_abilities = config.get("abilities", [])
	if not (raw_abilities is Array) or (raw_abilities as Array).is_empty():
		return
	var source := doctrine_source_for_seat(engine, seat)
	var iid := int(source.get("instance_id", doctrine_source_instance_id(seat)))
	for idx in range((raw_abilities as Array).size()):
		var raw_ab = (raw_abilities as Array)[idx]
		if not (raw_ab is Dictionary) or str((raw_ab as Dictionary).get("kind", "")) != "triggered":
			continue
		var ab: Dictionary = raw_ab
		if EventContext.canonical_event_name(str(ab.get("trigger", ""))) != trigger_name:
			continue
		var ctx: Dictionary = context.duplicate(true)
		if not ctx.has("source"):
			ctx["source"] = source
		if not ctx.has("source_instance_id"):
			ctx["source_instance_id"] = iid
		if not _ability_trigger_passes(engine, ab, trigger_name, ctx, iid, seat):
			continue
		# Doctrine/persistent-source limits are marked at trigger collection time
		# so nested events emitted while resolving (tokens, counters, destruction)
		# cannot recursively queue the same limited trigger.
		var limit_ability := _doctrine_limit_ability(ab)
		if LimitsLedger.has_limits(limit_ability):
			if not LimitsLedger.is_available(engine, seat, source, idx, limit_ability):
				continue
			if not LimitsLedger.mark_used(engine, seat, source, idx, limit_ability):
				continue
		var entry_context: Dictionary = ctx.duplicate(true)
		var ability_selectors = ab.get("selectors", {})
		if ability_selectors is Dictionary and not (ability_selectors as Dictionary).is_empty():
			entry_context["ability_selectors"] = (ability_selectors as Dictionary).duplicate(true)
			if not entry_context.has("selectors"):
				entry_context["selectors"] = (ability_selectors as Dictionary).duplicate(true)
		var entry := {
			"seat": seat,
			"source_kind": "doctrine",
			"source_instance_id": iid,
			"ability_index": idx,
			"trigger": trigger_name,
			"effects": _copy_effects(ab.get("effects", [])),
			"context": entry_context,
		}
		if ability_selectors is Dictionary and not (ability_selectors as Dictionary).is_empty():
			entry["ability_selectors"] = (ability_selectors as Dictionary).duplicate(true)
		engine.state.pending_triggers.append(entry)


static func _entry_source_card(engine, entry: Dictionary) -> Dictionary:
	if str(entry.get("source_kind", "")) == "doctrine":
		return doctrine_source_for_seat(engine, int(entry.get("seat", -1)))
	var iid := int(entry.get("source_instance_id", -1))
	return engine.state.card_instances.get(str(iid), {})


static func _ability_source_zone(ability: Dictionary) -> String:
	var raw = ability.get("source_zone", null)
	if raw == null:
		return "battlefield"
	var zone := str(raw)
	return "battlefield" if zone == "" else zone


static func _ability_trigger_passes(
	engine, ability: Dictionary, trigger_name: String, context: Dictionary, source_instance_id: int, seat: int
) -> bool:
	# LEX 4 event_filter (subject == source / actor_seat == controller / active_seat == controller)
	# is evaluated as an expression in addition to the optional resolution condition.
	var event_filter = ability.get("event_filter", null)
	if event_filter != null:
		if not _condition_passes(event_filter, trigger_name, context, source_instance_id, engine, seat):
			return false
	return _condition_passes(ability.get("condition", null), trigger_name, context, source_instance_id, engine, seat)


static func _condition_passes(
	condition: Variant,
	trigger_name: String,
	context: Dictionary,
	source_instance_id: int = -1,
	engine = null,
	seat: int = 0
) -> bool:
	if condition == null:
		return true
	if condition is String and str(condition) == "":
		return true
	if engine != null:
		var condition_context := context.duplicate(true)
		condition_context["trigger_name"] = trigger_name
		condition_context["trigger"] = trigger_name
		condition_context["source_instance_id"] = source_instance_id
		return ExpressionEvaluator.evaluate_condition(engine.state, seat, condition, condition_context)
	if condition is String:
		return ExpressionEvaluator.evaluate_legacy_condition(str(condition), trigger_name, context, source_instance_id)
	return ExpressionEvaluator.evaluate_condition(null, seat, condition, context)


static func _copy_effects(raw: Variant) -> Array:
	if raw is Array:
		return (raw as Array).duplicate(true)
	return []


static func resolve_pending(engine, events: Array) -> void:
	if engine._resolving_triggers:
		return
	if engine.state.game_over:
		engine.state.pending_triggers.clear()
		engine.state.deferred_combat = {}
		return
	engine._resolving_triggers = true
	while (
		not engine.state.game_over
		and not engine.state.pending_triggers.is_empty()
		and engine.state.pending_decision.is_empty()
		and engine.state.pending_decisions.is_empty()
	):
		if _offer_trigger_order(engine, events):
			break
		var entry: Dictionary = engine.state.pending_triggers.pop_front()
		_process_entry(engine, entry, events)
	engine._resolving_triggers = false
	promote_deferred_combat(engine, events)


static func _offer_trigger_order(engine, events: Array) -> bool:
	var pending: Array = engine.state.pending_triggers
	if pending.is_empty() or not (pending[0] is Dictionary):
		return false
	var front: Dictionary = pending[0]
	if bool(front.get("ordered", false)):
		# Player already chose this trigger to resolve next.
		return false
	var front_seat := int(front.get("seat", -1))
	var candidates: Array = []
	for i in range(pending.size()):
		var raw = pending[i]
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw
		if int(entry.get("seat", -1)) != front_seat or bool(entry.get("ordered", false)):
			continue
		(
			candidates
			. append(
				{
					"index": i,
					"source_kind": str(entry.get("source_kind", "")),
					"source_instance_id": int(entry.get("source_instance_id", -1)),
					"ability_index": int(entry.get("ability_index", -1)),
					"trigger": str(entry.get("trigger", "")),
				}
			)
		)
	if candidates.size() <= 1:
		return false
	if str(engine.state.decision_protocol) == "canonical":
		return _offer_canonical_trigger_order(engine, front_seat, candidates, events)
	engine.state.pending_decision = {
		"type": "trigger_order",
		"seat": front_seat,
		"triggers": candidates,
	}
	engine._append_event(events, "trigger_order_pending", front_seat, {"count": candidates.size()})
	return true


static func _offer_canonical_trigger_order(engine, seat: int, candidates: Array, events: Array) -> bool:
	var options: Array = []
	for raw_candidate in candidates:
		if not (raw_candidate is Dictionary):
			continue
		var candidate: Dictionary = raw_candidate
		var index := int(candidate.get("index", -1))
		(
			options
			. append(
				{
					"option_id": "trigger_%d" % index,
					"label": "Trigger: %s" % str(candidate.get("trigger", "trigger")),
				}
			)
		)
	var frame := ResolutionFrame.trigger_order_frame(seat, candidates)
	engine.state.resolution_frames.append(frame)
	var spec := {
		"prompt": "Order your triggers",
		"options": options,
		"min": options.size(),
		"max": options.size(),
		"optional": false,
		"context": {"source_kind": "trigger_order"},
	}
	var result: Dictionary = DecisionManager.request(engine, "order_items", seat, spec, events)
	if str(result.get("status", "")) == "pending":
		var pending_decision: Dictionary = result.get("decision", {})
		frame["awaiting"] = {
			"kind": "trigger_order",
			"decision_id": int(pending_decision.get("decision_id", 0)),
		}
		engine._append_event(events, "trigger_order_pending", seat, {"count": candidates.size()})
		return true
	if str(result.get("status", "")) == "auto":
		engine.state.resolution_frames.pop_back()
		apply_canonical_order_answer(engine, frame, result.get("decision", {}), result.get("response", {}), events)
		return false
	engine.state.resolution_frames.pop_back()
	return false


static func apply_canonical_order_answer(
	engine, frame: Dictionary, decision: Dictionary, response: Dictionary, events: Array
) -> void:
	var order_result: Dictionary = DecisionManager.ordered_indices(decision, response)
	if not bool(order_result.get("ok", false)):
		return
	var candidates = frame.get("candidates", [])
	if not (candidates is Array):
		return
	var chosen_indices: Array = []
	for raw_option_index in order_result.get("indices", []):
		var option_index := int(raw_option_index)
		if option_index < 0 or option_index >= (candidates as Array).size():
			continue
		var candidate = (candidates as Array)[option_index]
		if candidate is Dictionary:
			chosen_indices.append(int((candidate as Dictionary).get("index", -1)))
	var original: Array = engine.state.pending_triggers
	var chosen_set: Dictionary = {}
	var ordered_entries: Array = []
	for raw_index in chosen_indices:
		var entry_index := int(raw_index)
		if entry_index < 0 or entry_index >= original.size() or chosen_set.has(entry_index):
			continue
		chosen_set[entry_index] = true
		if original[entry_index] is Dictionary:
			var entry: Dictionary = (original[entry_index] as Dictionary).duplicate(true)
			entry["ordered"] = true
			ordered_entries.append(entry)
	var remaining: Array = []
	for i in range(original.size()):
		if not chosen_set.has(i):
			remaining.append(original[i])
	engine.state.pending_triggers = []
	engine.state.pending_triggers.append_array(ordered_entries)
	engine.state.pending_triggers.append_array(remaining)
	(
		engine
		. _append_event(
			events,
			"trigger_order_chosen",
			int(frame.get("seat", -1)),
			{
				"trigger_index": int(chosen_indices[0]) if not chosen_indices.is_empty() else -1,
				"order": chosen_indices,
			},
		)
	)
	engine._resolve_pending_triggers(events)


static func validate_trigger_order(engine, actor: int, action: Dictionary) -> Dictionary:
	var pending: Dictionary = engine.state.pending_decision
	if str(pending.get("type", "")) != "trigger_order":
		return engine._err(engine.ERROR_CODES.NO_PENDING_TRIGGER_ORDER)
	if int(pending.get("seat", -1)) != actor:
		return engine._err(engine.ERROR_CODES.NOT_DECISION_CONTROLLER)
	if not _trigger_order_index_valid(engine, pending, action):
		return engine._err(engine.ERROR_CODES.INVALID_TRIGGER_ORDER)
	return {"ok": true}


static func _trigger_order_index_valid(engine, pending: Dictionary, action: Dictionary) -> bool:
	var raw_payload = action.get("payload", {})
	var valid := raw_payload is Dictionary
	var index := -1
	if valid:
		var raw_index = (raw_payload as Dictionary).get("trigger_index", null)
		valid = (raw_index is int or raw_index is float) and not (raw_index is bool)
		if valid and raw_index is float and float(raw_index) != floor(float(raw_index)):
			valid = false
		if valid:
			index = int(raw_index)
	if valid:
		valid = false
		for raw_trigger in pending.get("triggers", []):
			if raw_trigger is Dictionary and int((raw_trigger as Dictionary).get("index", -1)) == index:
				valid = true
				break
	if valid:
		valid = index >= 0 and index < engine.state.pending_triggers.size()
	if valid:
		var raw_entry = engine.state.pending_triggers[index]
		valid = (
			raw_entry is Dictionary and int((raw_entry as Dictionary).get("seat", -1)) == int(pending.get("seat", -1))
		)
	return valid


static func apply_trigger_order(engine, actor: int, action: Dictionary, events: Array) -> void:
	var index := int((action.get("payload", {}) as Dictionary).get("trigger_index", -1))
	engine.state.pending_decision = {}
	if index >= 0 and index < engine.state.pending_triggers.size():
		var raw_chosen = engine.state.pending_triggers[index]
		if raw_chosen is Dictionary:
			var chosen: Dictionary = (raw_chosen as Dictionary).duplicate(true)
			chosen["ordered"] = true
			engine.state.pending_triggers.remove_at(index)
			engine.state.pending_triggers.push_front(chosen)
	engine._append_event(events, "trigger_order_chosen", actor, {"trigger_index": index})
	# Clear the decision before resolving so the next trigger choice or target prompt can open.
	engine._resolve_pending_triggers(events)


static func _source_is_valid(engine, entry: Dictionary, source_card: Dictionary) -> bool:
	var seat := int(entry.get("seat", -1))
	var source_kind := str(entry.get("source_kind", ""))
	var iid := int(entry.get("source_instance_id", -1))
	if source_kind == "doctrine":
		# Virtual player-attached source: active while its owner is alive and has
		# a configured Doctrine (elimination clears the config).
		return (
			engine.state.is_player_alive(seat)
			and not _doctrine_config_for_seat(engine, seat).is_empty()
			and not source_card.is_empty()
		)
	var valid: bool = not source_card.is_empty() and engine.state.is_player_alive(seat)
	if valid:
		if source_kind == "operation":
			valid = str(source_card.get("zone", "")) == "operation_zone"
		elif source_kind == "ability":
			var source_zone := str(entry.get("source_zone", "battlefield"))
			if source_zone == "battlefield":
				valid = (
					str(source_card.get("zone", "")) == "battlefield"
					and int(source_card.get("controller_seat", -1)) == seat
				)
			elif source_zone == "graveyard":
				valid = _source_in_graveyard(engine, seat, iid, source_card)
			else:
				valid = false
		else:
			valid = false
	return valid


static func _source_in_graveyard(engine, seat: int, iid: int, source_card: Dictionary) -> bool:
	if source_card.is_empty() or str(source_card.get("zone", "")) != "graveyard":
		return false
	if bool(source_card.get("is_token", false)):
		return false
	if int(source_card.get("owner_seat", -1)) != seat:
		return false
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return false
	return player.get("zones", {}).get("graveyard", []).has(iid)


static func _fail_no_target(engine, entry: Dictionary, source_card: Dictionary, events: Array) -> void:
	var seat := int(entry.get("seat", -1))
	var source_kind := str(entry.get("source_kind", ""))
	var iid := int(entry.get("source_instance_id", -1))
	var trigger := str(entry.get("trigger", ""))
	if source_kind == "operation":
		var player: Dictionary = engine.state.get_player(seat)
		engine._remove_from_zone(player, "operation_zone", iid, events)
		engine._add_to_zone(player, "graveyard", iid)
		source_card["face_up"] = true
		source_card["ready"] = false
		source_card["committed"] = false
		engine._append_event(events, "operation_trigger_failed", seat, {"instance_id": iid, "error": "NO_LEGAL_TARGET"})
		engine._append_event(events, "operation_consumed", seat, {"instance_id": iid, "trigger": trigger})
		Checkpoint.notify_card_entered_graveyard(engine, seat, iid, "operation_zone", "operation_consumed", events)
	else:
		var fail_payload := {
			"source_instance_id": iid,
			"ability_index": int(entry.get("ability_index", -1)),
			"error": "NO_LEGAL_TARGET",
		}
		var source_zone := str(entry.get("source_zone", "battlefield"))
		if source_zone != "battlefield":
			fail_payload["source_zone"] = source_zone
		engine._append_event(events, "ability_trigger_failed", seat, fail_payload)


static func _set_pending(engine, entry: Dictionary, effects: Array, context: Dictionary, events: Array) -> void:
	var seat := int(entry.get("seat", -1))
	var source_kind := str(entry.get("source_kind", ""))
	var iid := int(entry.get("source_instance_id", -1))
	var trigger := str(entry.get("trigger", ""))
	if source_kind == "operation":
		engine.state.pending_decision = {
			"type": "operation_trigger",
			"seat": seat,
			"instance_id": iid,
			"trigger": trigger,
			"may": false,
			"context": context.duplicate(true),
		}
		engine._append_event(
			events, "operation_trigger_pending", seat, {"instance_id": iid, "trigger": trigger, "may": false}
		)
	else:
		var decision := {
			"type": "ability_trigger",
			"seat": seat,
			"source_instance_id": iid,
			"ability_index": int(entry.get("ability_index", -1)),
			"trigger": trigger,
			"effects": effects.duplicate(true),
			"context": context.duplicate(true),
		}
		if source_kind == "doctrine":
			decision["source_kind"] = "doctrine"
		var source_zone := str(entry.get("source_zone", "battlefield"))
		if source_zone != "battlefield":
			decision["source_zone"] = source_zone
		engine.state.pending_decision = decision
		(
			engine
			. _append_event(
				events,
				"ability_trigger_pending",
				seat,
				{
					"source_instance_id": iid,
					"ability_index": int(entry.get("ability_index", -1)),
					"trigger": trigger,
				},
			)
		)


static func _process_entry(engine, entry: Dictionary, events: Array) -> void:
	var seat := int(entry.get("seat", -1))
	var iid := int(entry.get("source_instance_id", -1))
	var effects: Array = entry.get("effects", [])
	var context: Dictionary = entry.get("context", {}) if entry.get("context", {}) is Dictionary else {}
	var source_card: Dictionary = _entry_source_card(engine, entry)
	if not _source_is_valid(engine, entry, source_card):
		return
	if str(entry.get("source_kind", "")) == "operation":
		EventEmittersState.emit_operation_triggered(
			engine, events, seat, iid, str(source_card.get("card_id", "")), str(entry.get("trigger", ""))
		)
	if EffectExecutor.effects_need_target(effects):
		var options := EffectExecutor.target_options_for_effects(engine, seat, effects, source_card, context)
		if options.is_empty():
			_fail_no_target(engine, entry, source_card, events)
		else:
			_set_pending(engine, entry, effects, context, events)
	else:
		resolve_entry(engine, entry, [], events)


static func _source_valid_for_resolution(engine, entry: Dictionary, source_card: Dictionary) -> bool:
	var seat := int(entry.get("seat", -1))
	var source_kind := str(entry.get("source_kind", ""))
	var iid := int(entry.get("source_instance_id", -1))
	if source_kind == "doctrine":
		return _source_is_valid(engine, entry, source_card)
	if source_card.is_empty() or not engine.state.is_player_alive(seat):
		return false
	var source_zone := str(entry.get("source_zone", "battlefield"))
	if source_kind == "operation":
		return str(source_card.get("zone", "")) == "operation_zone"
	if source_kind != "ability":
		return false
	var valid := false
	if source_zone == "battlefield":
		valid = (
			str(source_card.get("zone", "")) == "battlefield" and int(source_card.get("controller_seat", -1)) == seat
		)
	elif source_zone == "graveyard":
		valid = _source_in_graveyard(engine, seat, iid, source_card)
	return valid


static func resolve_entry(engine, entry: Dictionary, targets: Array, events: Array) -> bool:
	var seat := int(entry.get("seat", -1))
	var source_kind := str(entry.get("source_kind", ""))
	var iid := int(entry.get("source_instance_id", -1))
	var trigger := str(entry.get("trigger", ""))
	var effects: Array = entry.get("effects", [])
	var context: Dictionary = entry.get("context", {}) if entry.get("context", {}) is Dictionary else {}
	var source_card: Dictionary = _entry_source_card(engine, entry)
	if not _source_valid_for_resolution(engine, entry, source_card):
		return false
	var source_zone := str(entry.get("source_zone", "battlefield"))
	if not effects.is_empty():
		var effect_context: Dictionary = context.duplicate(true)
		var raw_ability_selectors = entry.get("ability_selectors", null)
		if raw_ability_selectors is Dictionary:
			effect_context["ability_selectors"] = (raw_ability_selectors as Dictionary).duplicate(true)
		var result := EffectExecutor.apply_effects(engine, seat, effects, source_card, events, targets, effect_context)
		if bool(result.get("ok", false)) and not AstNodes.needs_interpreter(effects):
			AstNodesSupport.mark_trigger_limit_if_any(engine, effect_context)
		if not result.get("ok", false):
			if source_kind == "operation":
				(
					engine
					. _append_event(
						events,
						"operation_trigger_failed",
						seat,
						{"instance_id": iid, "error": str(result.get("error", ""))},
					)
				)
			else:
				(
					engine
					. _append_event(
						events,
						"ability_trigger_failed",
						seat,
						{
							"source_instance_id": iid,
							"ability_index": int(entry.get("ability_index", -1)),
							"error": str(result.get("error", "")),
						},
					)
				)
	if source_kind == "operation":
		if str(source_card.get("zone", "")) == "operation_zone":
			var player: Dictionary = engine.state.get_player(seat)
			engine._remove_from_zone(player, "operation_zone", iid, events)
			engine._add_to_zone(player, "graveyard", iid)
			source_card["face_up"] = true
			source_card["ready"] = false
			source_card["committed"] = false
			EventEmittersState.emit_operation_resolved(
				engine, events, seat, iid, str(source_card.get("card_id", "")), trigger
			)
			Checkpoint.notify_card_entered_graveyard(engine, seat, iid, "operation_zone", "operation_resolved", events)
	else:
		var resolved_payload := {
			"source_instance_id": iid,
			"card_id": str(source_card.get("card_id", "")),
			"ability_index": int(entry.get("ability_index", -1)),
			"trigger": trigger,
		}
		if source_kind == "doctrine":
			resolved_payload["source_kind"] = "doctrine"
			resolved_payload["doctrine_id"] = str(source_card.get("card_id", ""))
		if source_zone != "battlefield":
			resolved_payload["source_zone"] = source_zone
		engine._append_event(events, "ability_trigger_resolved", seat, resolved_payload)
	return true


static func promote_deferred_combat(engine, events: Array) -> void:
	if engine.state.game_over:
		engine.state.deferred_combat = {}
		return
	if engine.state.deferred_combat.is_empty():
		return
	if (
		not engine.state.pending_decision.is_empty()
		or not engine.state.pending_decisions.is_empty()
		or not engine.state.pending_triggers.is_empty()
	):
		return
	if engine.state.phase != GameState.Phase.COMBAT:
		engine.state.deferred_combat = {}
		return
	var resume_step := str((engine.state.deferred_combat as Dictionary).get("step", "blocks"))
	engine.state.pending_decision = engine.state.deferred_combat
	engine.state.deferred_combat = {}
	if resume_step == "resolve" or resume_step == "damage":
		engine.state.step = GameState.Step.COMBAT_DAMAGE
		return
	# Attack triggers can resolve before blocks open; defenders eliminated in
	# that window no longer submit blocks. If none remain, go straight to resolve.
	var raw_defenders = engine.state.pending_decision.get("pending_defenders", [])
	var living_defenders: Array = []
	if raw_defenders is Array:
		for raw_defender in raw_defenders:
			if engine.state.is_player_alive(int(raw_defender)):
				living_defenders.append(int(raw_defender))
	engine.state.pending_decision["pending_defenders"] = living_defenders
	if living_defenders.is_empty():
		engine.state.pending_decision["step"] = "resolve"
		engine.state.step = GameState.Step.COMBAT_DAMAGE
		return
	engine.state.step = GameState.Step.COMBAT_DECLARE_BLOCKERS
	(
		engine
		. _append_event(
			events,
			"blocks_window_opened",
			int(engine.state.pending_decision.get("attacker_seat", engine.state.active_seat)),
			{},
		)
	)
