class_name CounterOps
extends RefCounted
## Counter effect operations for RESET-17B: add_counter, remove_counter,
## move_counter. Card and player counters route through DerivedState's generic
## counter maps; +1/+1 card counters feed DerivedState's derived P/T layers.
## move_counter emits counter_moved only (never counter_added/counter_removed)
## and never creates net counters.

const ERROR_INVALID_COUNTER := "INVALID_COUNTER"
const ERROR_INVALID_EFFECT := "INVALID_EFFECT"
const ERROR_INVALID_TARGET := "INVALID_TARGET"

const LAUNCH_CARD_COUNTERS: Array[String] = ["+1/+1"]
const LAUNCH_PLAYER_COUNTERS: Array[String] = ["debt", "ward", "command", "leverage"]
const CARD_COUNTER_KINDS: Array[String] = ["unit", "leader"]


static func is_launch_counter(counter_id: String) -> bool:
	return counter_id in LAUNCH_CARD_COUNTERS or counter_id in LAUNCH_PLAYER_COUNTERS


static func counter_scope(counter_id: String) -> String:
	if not is_launch_counter(counter_id):
		return ""
	var meta = DerivedState.COUNTER_META.get(counter_id, {})
	if meta is Dictionary:
		return str((meta as Dictionary).get("scope", ""))
	return ""


static func _amount(effect: Dictionary) -> Dictionary:
	var raw = effect.get("amount", effect.get("count", 1))
	if not (raw is int or raw is float):
		return {"ok": false, "error": ERROR_INVALID_EFFECT}
	var as_float := float(raw)
	var amount := int(raw)
	if float(amount) != as_float or amount < 0:
		return {"ok": false, "error": ERROR_INVALID_EFFECT}
	return {"ok": true, "amount": amount, "error": ""}


static func _reason(effect: Dictionary, context: Dictionary) -> String:
	var reason := str(effect.get("reason", context.get("reason", "effect")))
	return reason if reason != "" else "effect"


static func _source_id(source: Variant, context: Dictionary) -> int:
	if source is Dictionary and (source as Dictionary).has("instance_id"):
		return int((source as Dictionary).get("instance_id", -1))
	return int(context.get("source_instance_id", -1))


static func _target_spec(effect: Dictionary) -> Dictionary:
	var raw = effect.get("target", {})
	return raw if raw is Dictionary else {}


static func _resolve_card_target(
	engine, actor: int, effect: Dictionary, target: Dictionary, source: Variant, context: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", target.get("target_instance_id", -1)))
	if iid < 0:
		if target.has("card"):
			var raw_card = target.get("card")
			if raw_card is Dictionary and (raw_card as Dictionary).has("instance_id"):
				iid = int((raw_card as Dictionary).get("instance_id", -1))
	for key in ["instance_id", "target_instance_id"]:
		if iid < 0 and effect.has(key):
			iid = int(effect.get(key, -1))
	if iid < 0:
		iid = _selector_fallback_target(engine, actor, effect, context, source, false)
	if iid < 0:
		return {"ok": false, "error": ERROR_INVALID_TARGET}
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return {"ok": false, "error": ERROR_INVALID_TARGET}
	if str(card.get("kind", "")) not in CARD_COUNTER_KINDS:
		return {"ok": false, "error": ERROR_INVALID_TARGET}
	var target_spec := _target_spec(effect)
	var scope := str(target_spec.get("scope", "any_unit"))
	var restrictions: Array = []
	if target_spec.get("restrictions", []) is Array:
		restrictions = target_spec.get("restrictions", [])
	var ctx: Dictionary = context.duplicate(true)
	if int(ctx.get("source_instance_id", -1)) < 0:
		var resolved_source_id := _source_id(source, context)
		if resolved_source_id < 0 and scope == "self":
			resolved_source_id = iid
		ctx["source_instance_id"] = resolved_source_id
	if not EffectTargeting.is_valid_card_target(engine, actor, iid, scope, restrictions, ctx):
		return {"ok": false, "error": ERROR_INVALID_TARGET}
	return {"ok": true, "error": "", "instance_id": iid, "card": card}


static func _resolve_player_target(
	engine, actor: int, effect: Dictionary, target: Dictionary, source: Variant, context: Dictionary
) -> Dictionary:
	var seat := int(target.get("seat", target.get("target_seat", -1)))
	if seat < 0:
		for key in ["seat", "target_seat"]:
			if seat < 0 and effect.has(key):
				seat = int(effect.get(key, -1))
	var target_spec := _target_spec(effect)
	var scope := str(target_spec.get("scope", "self"))
	if seat < 0:
		seat = _selector_fallback_target(engine, actor, effect, context, source, true)
	if seat < 0 and scope == "self":
		seat = actor
	if seat < 0:
		return {"ok": false, "error": ERROR_INVALID_TARGET}
	var ctx: Dictionary = context.duplicate(true)
	if not ctx.has("source_instance_id"):
		ctx["source_instance_id"] = _source_id(source, context)
	if not EffectTargeting.is_valid_player_target(engine.state, actor, seat, scope, ctx):
		return {"ok": false, "error": ERROR_INVALID_TARGET}
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return {"ok": false, "error": ERROR_INVALID_TARGET}
	return {"ok": true, "error": "", "seat": seat, "player": player}


static func validate_effect(
	engine, actor: int, effect: Dictionary, target: Dictionary = {}, context: Dictionary = {}, source: Variant = {}
) -> Dictionary:
	var op := str(effect.get("op", ""))
	var counter_id := str(effect.get("counter", ""))
	var result := {"ok": false, "error": ERROR_INVALID_COUNTER}
	if counter_id != "" and is_launch_counter(counter_id):
		var parsed := _amount(effect)
		if not bool(parsed.get("ok", false)):
			result = {"ok": false, "error": str(parsed.get("error", ERROR_INVALID_EFFECT))}
		elif op in ["add_counter", "remove_counter"]:
			var scope := counter_scope(counter_id)
			if scope == "card":
				var resolved_card := _resolve_card_target(engine, actor, effect, target, source, context)
				result = {
					"ok": bool(resolved_card.get("ok", false)),
					"error": str(resolved_card.get("error", "")),
				}
			elif scope == "player":
				var resolved_player := _resolve_player_target(engine, actor, effect, target, source, context)
				result = {
					"ok": bool(resolved_player.get("ok", false)),
					"error": str(resolved_player.get("error", "")),
				}
		elif op == "move_counter":
			if counter_scope(counter_id) != "card":
				result = {"ok": false, "error": ERROR_INVALID_EFFECT}
			else:
				var pair := _resolve_pair(engine, actor, effect, target, context, source)
				result = {"ok": bool(pair.get("ok", false)), "error": str(pair.get("error", ""))}
	return result


static func add_counter(
	engine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary = {},
	source: Variant = {},
	context: Dictionary = {}
) -> Dictionary:
	var counter_id := str(effect.get("counter", ""))
	var scope := counter_scope(counter_id)
	var result := {"ok": false, "error": ERROR_INVALID_COUNTER, "counter_id": counter_id}
	if scope != "":
		var parsed := _amount(effect)
		if not bool(parsed.get("ok", false)):
			result = {"ok": false, "error": str(parsed.get("error", ERROR_INVALID_EFFECT)), "counter_id": counter_id}
		else:
			var amount := int(parsed.get("amount", 0))
			if scope == "card":
				var resolved := _resolve_card_target(engine, actor, effect, target, source, context)
				if not bool(resolved.get("ok", false)):
					result = {"ok": false, "error": ERROR_INVALID_TARGET, "counter_id": counter_id}
				elif amount <= 0:
					var before := DerivedState.get_card_counter(resolved.get("card", {}), counter_id)
					result = {
						"ok": true,
						"error": "",
						"counter_id": counter_id,
						"added": 0,
						"before": before,
						"after": before,
					}
				else:
					var card: Dictionary = resolved.get("card", {})
					result = (
						DerivedState
						. add_card_counter(
							engine,
							card,
							counter_id,
							amount,
							events,
							{
								"reason": _reason(effect, context),
								"actor_seat": actor,
								"source_instance_id": _source_id(source, context),
							}
						)
					)
					StatEffects.recompute(engine)
					result["ok"] = true
					result["error"] = ""
			elif scope == "player":
				var resolved_player := _resolve_player_target(engine, actor, effect, target, source, context)
				if not bool(resolved_player.get("ok", false)):
					result = {"ok": false, "error": ERROR_INVALID_TARGET, "counter_id": counter_id}
				elif amount <= 0:
					result = {"ok": true, "error": "", "counter_id": counter_id, "added": 0}
				else:
					var seat := int(resolved_player.get("seat", actor))
					var player: Dictionary = resolved_player.get("player", {})
					var options := {
						"seat": seat,
						"actor_seat": actor,
						"reason": _reason(effect, context),
						"cause": str(effect.get("cause", context.get("cause", "effect"))),
						"source_instance_id": _source_id(source, context),
					}
					if counter_id == PlayerCounters.DEBT:
						result = DebtHook.add_debt(engine, actor, seat, amount, events, options)
					else:
						result = PlayerCounters.add_counter(engine, player, counter_id, amount, events, options)
					if bool(result.get("ok", false)):
						result["error"] = ""
	return result


static func remove_counter(
	engine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary = {},
	source: Variant = {},
	context: Dictionary = {}
) -> Dictionary:
	var counter_id := str(effect.get("counter", ""))
	var scope := counter_scope(counter_id)
	var result := {"ok": false, "error": ERROR_INVALID_COUNTER, "counter_id": counter_id}
	if scope != "":
		var parsed := _amount(effect)
		if not bool(parsed.get("ok", false)):
			result = {"ok": false, "error": str(parsed.get("error", ERROR_INVALID_EFFECT)), "counter_id": counter_id}
		else:
			var amount := int(parsed.get("amount", 0))
			if scope == "card":
				var resolved := _resolve_card_target(engine, actor, effect, target, source, context)
				if not bool(resolved.get("ok", false)):
					result = {"ok": false, "error": ERROR_INVALID_TARGET, "counter_id": counter_id}
				elif amount <= 0:
					result = {"ok": true, "error": "", "counter_id": counter_id, "removed": 0}
				else:
					var card: Dictionary = resolved.get("card", {})
					result = (
						DerivedState
						. remove_card_counter(
							engine,
							card,
							counter_id,
							amount,
							events,
							{
								"reason": _reason(effect, context),
								"actor_seat": actor,
								"source_instance_id": _source_id(source, context),
							}
						)
					)
					if int(result.get("removed", 0)) > 0:
						StatEffects.recompute(engine)
					result["ok"] = true
					result["error"] = ""
			elif scope == "player":
				var resolved_player := _resolve_player_target(engine, actor, effect, target, source, context)
				if not bool(resolved_player.get("ok", false)):
					result = {"ok": false, "error": ERROR_INVALID_TARGET, "counter_id": counter_id}
				elif amount <= 0:
					result = {"ok": true, "error": "", "counter_id": counter_id, "removed": 0}
				else:
					var seat := int(resolved_player.get("seat", actor))
					var player: Dictionary = resolved_player.get("player", {})
					var options := {
						"seat": seat,
						"actor_seat": actor,
						"reason": _reason(effect, context),
						"cause": str(effect.get("cause", context.get("cause", "effect"))),
						"source_instance_id": _source_id(source, context),
					}
					if counter_id == PlayerCounters.DEBT:
						result = DebtHook.pay_debt_card(engine, actor, seat, amount, events, options)
					else:
						result = PlayerCounters.remove_counter(engine, player, counter_id, amount, events, options)
					if bool(result.get("ok", false)):
						result["error"] = ""
	return result


static func move_counter(
	engine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary = {},
	source: Variant = {},
	context: Dictionary = {}
) -> Dictionary:
	var counter_id := str(effect.get("counter", ""))
	if counter_scope(counter_id) != "card":
		return {"ok": false, "error": ERROR_INVALID_COUNTER, "counter_id": counter_id}
	var parsed := _amount(effect)
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "error": str(parsed.get("error", ERROR_INVALID_EFFECT)), "counter_id": counter_id}
	var amount := int(parsed.get("amount", 0))
	var pair := _resolve_pair(engine, actor, effect, target, context, source)
	if not bool(pair.get("ok", false)):
		return {"ok": false, "error": str(pair.get("error", ERROR_INVALID_TARGET)), "counter_id": counter_id}
	if amount <= 0:
		return {"ok": true, "error": "", "counter_id": counter_id, "moved": 0}
	var from_iid := int(pair.get("source_instance_id", -1))
	var to_iid := int(pair.get("destination_instance_id", -1))
	var from_card: Dictionary = engine.state.card_instances.get(str(from_iid), {})
	var to_card: Dictionary = engine.state.card_instances.get(str(to_iid), {})
	if from_card.is_empty() or to_card.is_empty():
		return {"ok": false, "error": ERROR_INVALID_TARGET, "counter_id": counter_id}
	if str(effect.get("direction", "")) == "either":
		# Refit-style either-direction pair: move from whichever pair member holds counters.
		var from_before := DerivedState.get_card_counter(from_card, counter_id)
		var to_before := DerivedState.get_card_counter(to_card, counter_id)
		if from_before <= 0 and to_before > 0:
			var swap_id := from_iid
			from_iid = to_iid
			to_iid = swap_id
			var swap_card := from_card
			from_card = to_card
			to_card = swap_card
	var result := (
		DerivedState
		. _move_card_counter(
			engine,
			from_card,
			to_card,
			counter_id,
			amount,
			events,
			{
				"reason": _reason(effect, context),
				"actor_seat": actor,
				"source_instance_id": _source_id(source, context),
			}
		)
	)
	if int(result.get("removed", 0)) > 0:
		StatEffects.recompute(engine)
	result["ok"] = true
	result["error"] = ""
	result["source_instance_id"] = from_iid
	result["destination_instance_id"] = to_iid
	result["moved"] = int(result.get("removed", 0))
	return result


static func _extract_instance_id(raw: Variant) -> int:
	if raw is int or raw is float:
		return int(raw)
	if raw is Dictionary:
		var raw_dict: Dictionary = raw
		for key in ["instance_id", "target_instance_id", "card_instance_id"]:
			if raw_dict.has(key):
				return int(raw_dict.get(key, -1))
	if raw is String and str(raw).is_valid_int():
		return int(str(raw))
	return -1


static func _selector_fallback_target(
	engine, actor: int, effect: Dictionary, context: Dictionary, source: Variant, want_player: bool
) -> int:
	var raw_ref = effect.get("selector", null)
	if raw_ref == null:
		return -1
	var resolved := _extract_instance_id(raw_ref)
	if resolved >= 0 and not want_player:
		return resolved
	if resolved >= 0 and want_player:
		return resolved
	var selector: Dictionary = {}
	var raw_normalized: Variant = raw_ref
	if raw_ref is String:
		var ref_text := str(raw_ref)
		var ability_selectors = context.get("ability_selectors", context.get("selectors", {}))
		if ability_selectors is Dictionary and (ability_selectors as Dictionary).has(ref_text):
			raw_normalized = (ability_selectors as Dictionary)[ref_text]
		elif ref_text in ["self", "source"]:
			return actor if want_player else _source_id(source, context)
		else:
			var base := SelectorResolver.selector_from_legacy_scope(ref_text, [], {}, want_player)
			selector = base
	if selector.is_empty() and raw_normalized is Dictionary:
		var raw_dict: Dictionary = raw_normalized
		if raw_dict.has("scope") and not raw_dict.has("controller"):
			selector = SelectorResolver.selector_from_target_spec(
				raw_dict, "self" if want_player else "any_unit", want_player
			)
		elif raw_dict.has("controller"):
			selector = SelectorResolver.normalize_selector(raw_dict)
	if selector.is_empty():
		return -1
	var ctx: Dictionary = context.duplicate(true)
	if not ctx.has("source_instance_id"):
		ctx["source_instance_id"] = _source_id(source, context)
	var ids: Array = (
		SelectorResolver.legal_players(engine.state, actor, selector, ctx)
		if want_player
		else SelectorResolver.legal_cards(engine.state, actor, selector, ctx)
	)
	ids.sort()
	return int(ids[0]) if not ids.is_empty() else -1


static func _resolve_pair(
	engine, actor: int, effect: Dictionary, target: Dictionary, context: Dictionary, source: Variant
) -> Dictionary:
	var from_iid := -1
	var to_iid := -1
	for key in ["source_instance_id", "from_instance_id"]:
		if target.has(key):
			from_iid = int(target.get(key, -1))
			break
	if from_iid < 0 and target.has("source"):
		from_iid = _extract_instance_id(target.get("source"))
	if from_iid < 0 and target.has("from"):
		from_iid = _extract_instance_id(target.get("from"))
	for key in ["destination_instance_id", "to_instance_id"]:
		if target.has(key):
			to_iid = int(target.get(key, -1))
			break
	if to_iid < 0 and target.has("destination"):
		to_iid = _extract_instance_id(target.get("destination"))
	if to_iid < 0 and target.has("to"):
		to_iid = _extract_instance_id(target.get("to"))
	if (from_iid < 0 or to_iid < 0) and target.get("instance_ids", null) is Array:
		var ids: Array = target.get("instance_ids", [])
		if ids.size() >= 2:
			if from_iid < 0:
				from_iid = int(ids[0])
			if to_iid < 0:
				to_iid = int(ids[1])
	if from_iid < 0:
		for key in ["source_instance_id", "from_instance_id"]:
			if effect.has(key):
				from_iid = int(effect.get(key, -1))
				break
	if to_iid < 0:
		for key in ["destination_instance_id", "to_instance_id"]:
			if effect.has(key):
				to_iid = int(effect.get(key, -1))
				break
	if from_iid < 0:
		from_iid = _resolve_selector_ref_iid(engine, actor, effect.get("source", null), context, source, true)
	if to_iid < 0:
		to_iid = _resolve_selector_ref_iid(
			engine, actor, effect.get("destination", null), context, source, false, from_iid
		)
	if from_iid < 0 or to_iid < 0 or from_iid == to_iid:
		return {"ok": false, "error": ERROR_INVALID_TARGET}
	var validation := _validate_pair_cards(engine, actor, from_iid, to_iid)
	if not bool(validation.get("ok", false)):
		return validation
	return {"ok": true, "error": "", "source_instance_id": from_iid, "destination_instance_id": to_iid}


static func _validate_pair_cards(engine, actor: int, from_iid: int, to_iid: int) -> Dictionary:
	for iid in [from_iid, to_iid]:
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if card.is_empty() or str(card.get("zone", "")) != "battlefield":
			return {"ok": false, "error": ERROR_INVALID_TARGET}
		if str(card.get("kind", "")) not in CARD_COUNTER_KINDS:
			return {"ok": false, "error": ERROR_INVALID_TARGET}
		if int(card.get("controller_seat", -1)) != actor:
			return {"ok": false, "error": ERROR_INVALID_TARGET}
	return {"ok": true}


static func _resolve_selector_ref_iid(
	engine, actor: int, raw_ref: Variant, context: Dictionary, source: Variant, is_source: bool, exclude_iid: int = -1
) -> int:
	var resolved := _extract_instance_id(raw_ref)
	var selector: Dictionary = {}
	var raw_normalized: Variant = raw_ref
	if resolved < 0 and raw_ref != null:
		if raw_ref is String:
			var ref_text := str(raw_ref)
			var ability_selectors = context.get("ability_selectors", context.get("selectors", {}))
			if ability_selectors is Dictionary and (ability_selectors as Dictionary).has(ref_text):
				raw_normalized = (ability_selectors as Dictionary)[ref_text]
			elif ref_text in ["self", "source"]:
				resolved = _source_id(source, context)
			elif ref_text in ["friendly_unit", "friendly_leader", "any_unit"]:
				selector = SelectorResolver.selector_from_legacy_scope(ref_text, [], {})
		if resolved < 0 and selector.is_empty() and raw_normalized is Dictionary:
			var raw_dict: Dictionary = raw_normalized
			if raw_dict.has("scope") and not raw_dict.has("controller"):
				selector = SelectorResolver.selector_from_target_spec(raw_dict)
			elif raw_dict.has("controller"):
				selector = SelectorResolver.normalize_selector(raw_dict)
	if resolved < 0 and not selector.is_empty():
		var ctx: Dictionary = context.duplicate(true)
		if not ctx.has("source_instance_id"):
			ctx["source_instance_id"] = _source_id(source, context)
		var ids: Array = SelectorResolver.legal_cards(engine.state, actor, selector, ctx)
		var candidates: Array = []
		for raw_id in ids:
			var iid := int(raw_id)
			if iid == exclude_iid:
				continue
			var card: Dictionary = engine.state.card_instances.get(str(iid), {})
			if card.is_empty() or str(card.get("zone", "")) != "battlefield":
				continue
			if str(card.get("kind", "")) not in CARD_COUNTER_KINDS:
				continue
			if int(card.get("controller_seat", -1)) != actor:
				continue
			candidates.append(iid)
		candidates.sort()
		if not candidates.is_empty():
			resolved = int(candidates[0])
			if is_source:
				for iid2 in candidates:
					var card2: Dictionary = engine.state.card_instances.get(str(int(iid2)), {})
					if DerivedState.get_card_counter(card2, "+1/+1") > 0:
						resolved = int(iid2)
						break
	return resolved
