class_name EffectHookOps
extends RefCounted
## RESET-17A effect op handlers moved out of EffectExecutor: player/card counter ops,
## status ops, player-target life loss/gain, and Debt add handling.


static func validate_player_target_effect(
	engine: GameEngine,
	actor: int,
	scope: String,
	context: Dictionary,
	target: Dictionary,
	is_each: bool,
	has_explicit_target: bool,
	effect: Dictionary
) -> Dictionary:
	var result := {"ok": true}
	if is_each:
		if not EffectTargeting.has_any_player_target(engine.state, actor, scope, context):
			return {"ok": false, "error": "INVALID_TARGET"}
	elif has_explicit_target or EffectTargeting.effect_requires_target(effect):
		var seat := int(target.get("seat", -1))
		if not EffectTargeting.is_valid_player_target(engine.state, actor, seat, scope, context):
			return {"ok": false, "error": "INVALID_TARGET"}
	return result


static func validate_card_target_effect(
	engine: GameEngine,
	actor: int,
	op: String,
	scope: String,
	restrictions: Array,
	context: Dictionary,
	target: Dictionary,
	is_each: bool,
	has_explicit_target: bool,
	effect: Dictionary
) -> Dictionary:
	var result := {"ok": true}
	var is_sacrifice := op == "sacrifice"
	if is_each:
		# `optional` each-effects declare that zero matching targets is a valid
		# resolution (for example returning each own exiled card when Exile is empty).
		var optional_each := bool(
			(
				(effect.get("target", {}) as Dictionary).get("optional", false)
				if effect.get("target", {}) is Dictionary
				else false
			)
		)
		if (
			not optional_each
			and not EffectTargeting.has_any_card_target(engine, actor, scope, restrictions, context, is_sacrifice)
		):
			return {"ok": false, "error": "INVALID_TARGET"}
	elif has_explicit_target or EffectTargeting.effect_requires_target(effect):
		var iid := int(target.get("instance_id", -1))
		if not EffectTargeting.is_valid_card_target(engine, actor, iid, scope, restrictions, context, is_sacrifice):
			return {"ok": false, "error": "INVALID_TARGET"}
	return result


static func resolve_player_target(
	engine: GameEngine, actor: int, effect: Dictionary, target: Dictionary, context: Dictionary
) -> int:
	var op := str(effect.get("op", ""))
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var has_spec := not target_spec.is_empty()
	var is_each := bool(effect.get("each", false))
	if not has_spec and not is_each:
		if op in ["lose_life", "gain_life"] or op in EffectTargeting.COUNTER_OPS:
			return actor
	var scope := str(target_spec.get("scope", EffectTargeting.default_scope(engine, op)))
	var seat := int(target.get("seat", -1))
	if seat < 0 and scope == "self":
		seat = actor
	if seat < 0:
		return -1
	if not EffectTargeting.is_valid_player_target(engine.state, actor, seat, scope, context):
		return -1
	return seat


static func resolve_card_target(
	engine: GameEngine, actor: int, effect: Dictionary, target: Dictionary, source: Dictionary, context: Dictionary
) -> int:
	var op := str(effect.get("op", ""))
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var has_spec := not target_spec.is_empty()
	var is_each := bool(effect.get("each", false))
	var scope := str(target_spec.get("scope", EffectTargeting.default_scope(engine, op)))
	var restrictions: Array = target_spec.get("restrictions", [])
	var iid := int(target.get("instance_id", -1))
	if iid < 0 and scope == "self":
		iid = int(source.get("instance_id", -1)) if source is Dictionary else -1
	if iid < 0:
		return -1
	if has_spec or is_each or scope == "self":
		var ctx := EffectTargeting.with_source(context, source)
		if not EffectTargeting.is_valid_card_target(engine, actor, iid, scope, restrictions, ctx):
			return -1
	return iid


static func add_counter_effect(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	context: Dictionary,
	source = null
) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	var counter_id := str(effect.get("counter", ""))
	var amount := int(effect.get("amount", 0))
	if counter_id != "" and DerivedState.COUNTER_META.has(counter_id):
		if amount <= 0:
			result = {"ok": true}
		else:
			var target_kind := EffectTargeting.target_kind_for_effect(effect)
			var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
			var reason := str(effect.get("reason", "effect"))
			var cause := str(effect.get("cause", "effect"))
			if target_kind == "player":
				var seat := resolve_player_target(engine, actor, effect, target, context)
				var player: Dictionary = engine.state.get_player(seat) if seat >= 0 else {}
				if seat < 0 or player.is_empty():
					result = {"ok": false, "error": "INVALID_TARGET"}
				elif counter_id == PlayerCounters.DEBT:
					result = DebtHook.add_debt(
						engine,
						actor,
						seat,
						amount,
						events,
						{"cause": cause, "reason": reason, "source_instance_id": source_id}
					)
				else:
					result = (
						PlayerCounters
						. add_counter(
							engine,
							player,
							counter_id,
							amount,
							events,
							{
								"seat": seat,
								"actor_seat": actor,
								"reason": reason,
								"cause": cause,
								"source_instance_id": source_id,
							}
						)
					)
			elif target_kind == "card":
				var iid := resolve_card_target(engine, actor, effect, target, source, context)
				var card: Dictionary = engine.state.card_instances.get(str(iid), {}) if iid >= 0 else {}
				if iid < 0 or card.is_empty():
					result = {"ok": false, "error": "INVALID_TARGET"}
				else:
					result = DerivedState.add_card_counter(
						engine,
						card,
						counter_id,
						amount,
						events,
						{"actor_seat": actor, "reason": reason, "source_instance_id": source_id}
					)
	return result


static func remove_counter_effect(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	context: Dictionary,
	source = null
) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	var counter_id := str(effect.get("counter", ""))
	var amount := int(effect.get("amount", 0))
	if counter_id != "" and DerivedState.COUNTER_META.has(counter_id):
		if amount <= 0:
			result = {"ok": true}
		else:
			var target_kind := EffectTargeting.target_kind_for_effect(effect)
			var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
			var reason := str(effect.get("reason", "effect"))
			var cause := str(effect.get("cause", "effect"))
			if target_kind == "player":
				var seat := resolve_player_target(engine, actor, effect, target, context)
				var player: Dictionary = engine.state.get_player(seat) if seat >= 0 else {}
				if seat < 0 or player.is_empty():
					result = {"ok": false, "error": "INVALID_TARGET"}
				elif counter_id == PlayerCounters.DEBT:
					result = DebtHook.pay_debt_card(
						engine, actor, seat, amount, events, {"cause": cause, "reason": reason}
					)
				else:
					result = (
						PlayerCounters
						. remove_counter(
							engine,
							player,
							counter_id,
							amount,
							events,
							{
								"seat": seat,
								"actor_seat": actor,
								"reason": reason,
								"cause": cause,
								"source_instance_id": source_id,
							}
						)
					)
			elif target_kind == "card":
				var iid := resolve_card_target(engine, actor, effect, target, source, context)
				var card: Dictionary = engine.state.card_instances.get(str(iid), {}) if iid >= 0 else {}
				if iid < 0 or card.is_empty():
					result = {"ok": false, "error": "INVALID_TARGET"}
				else:
					result = DerivedState.remove_card_counter(
						engine, card, counter_id, amount, events, {"actor_seat": actor, "reason": reason}
					)
	return result


static func add_status_effect(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var status_id := str(effect.get("status", effect.get("status_id", "pinned")))
	if status_id != DerivedState.STATUS_PINNED:
		return {"ok": false, "error": "INVALID_STATUS"}
	var iid := resolve_card_target(engine, actor, effect, target, source, context)
	if iid < 0:
		return {"ok": false, "error": "INVALID_TARGET"}
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	if str(card.get("zone", "")) != "battlefield" or str(card.get("kind", "")) not in EffectTargeting.UNIT_LIKE_KINDS:
		return {"ok": false, "error": "INVALID_TARGET"}
	var reason := str(effect.get("reason", "effect"))
	return (
		StatusHooks
		. pin_card(
			engine,
			card,
			events,
			{
				"reason": reason,
				"actor_seat": actor,
				"source_instance_id": int(source.get("instance_id", -1)) if source is Dictionary else -1,
			}
		)
	)


static func gain_life_effect(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary = {},
	context: Dictionary = {},
	source = null
) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	if amount <= 0:
		return {"ok": true}
	var target_kind := EffectTargeting.target_kind_for_effect(effect)
	var seat := actor
	if target_kind == "player":
		seat = resolve_player_target(engine, actor, effect, target, context)
		if seat < 0:
			return {"ok": false, "error": "INVALID_TARGET"}
	var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
	return LifeHook.gain_life(engine, seat, amount, events, source_id)


static func lose_life_effect(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary = {},
	context: Dictionary = {},
	source = null
) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	if amount <= 0:
		return {"ok": true}
	var target_kind := EffectTargeting.target_kind_for_effect(effect)
	var seat := actor
	if target_kind == "player":
		seat = resolve_player_target(engine, actor, effect, target, context)
		if seat < 0:
			return {"ok": false, "error": "INVALID_TARGET"}
	else:
		var spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
		if not spec.is_empty():
			seat = resolve_player_target(engine, actor, effect, target, context)
			if seat < 0:
				return {"ok": false, "error": "INVALID_TARGET"}
	var cause := str(effect.get("cause", "effect"))
	if cause == "":
		cause = "effect"
	var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
	var loss := LifeHook.lose_life(engine, actor, seat, amount, cause, events, source_id)
	return {"ok": true, "life_after": int(loss.get("life_after", 0))}


static func add_debt_effect(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	context: Dictionary,
	source = null
) -> Dictionary:
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	if target_spec.is_empty():
		target_spec = {"scope": "any_opponent"}
	var scope := str(target_spec.get("scope", "any_opponent"))
	var seat := int(target.get("seat", -1))
	if not EffectTargeting.is_valid_player_target(engine.state, actor, seat, scope, context):
		return {"ok": false, "error": "INVALID_TARGET"}
	var amount := maxi(0, int(effect.get("amount", 0)))
	if amount <= 0:
		return {"ok": true}
	var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
	if engine.state.rules_mode == "reset":
		return DebtHook.add_debt(
			engine,
			actor,
			seat,
			amount,
			events,
			{"cause": "effect", "reason": "effect", "source_instance_id": source_id}
		)
	var target_player := engine.state.get_player(seat)
	# Legacy Debt remains uncapped/forgiven in legacy mode (legacy 56 content only).
	DerivedState.add_player_counter(
		engine, target_player, "debt", amount, events, {"cap": -1, "emit_event": false, "reason": "legacy_debt"}
	)
	var debt_after := DerivedState.get_player_counter(target_player, "debt")
	EventEmittersState.emit_debt_added(
		engine, events, actor, seat, amount, debt_after, source_id, "effect", "legacy_debt"
	)
	return {"ok": true}
