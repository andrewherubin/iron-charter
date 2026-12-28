class_name CostManager
extends RefCounted
## Cost component validation and atomic payment (RESET-14).
##
## Canonical cost shape (schema v2 / LEX §1.5, §3.9): an array of component
## objects discriminated by `"type"`: resources, commit (= Exert; alias exert),
## sacrifice, discard, exile, lose_life, spend_counter, remove_counter.
## The legacy `{generic, pips}` object is accepted everywhere as shorthand for
## a resources-only cost so v1/legacy content and golden replays are unchanged.
##
## Payment shape: a legacy resource map is accepted for resources-only costs.
## Component costs use a component-keyed dictionary, e.g.
## `{"resources": {"industry": 1}, "commit": 12}`; repeated component types
## consume list values in cost order. A parallel array aligned to the cost
## component list is also accepted. lose_life and spend_counter are automatic.
## Selector components auto-resolve a singleton legal candidate; multiple
## candidates require an explicit selection.
##
## Validation never mutates state. `pay` validates the full plan before
## applying any component, so failed payment leaves state unchanged. No cost
## modifiers/discounts/surcharges/alternate or temporary costs exist at launch.

const IMPLEMENTED_COMPONENT_IDS := [
	"resources",
	"commit",
	"sacrifice",
	"discard",
	"exile",
	"lose_life",
	"spend_counter",
	"remove_counter",
]
const SPENDABLE_PLAYER_COUNTERS: Array[String] = ["command", "leverage"]
const MAX_PAYMENT_VARIANTS := 64
const ERROR_INVALID_COST := "INVALID_COST"
const ERROR_CANNOT_PAY_COST := "CANNOT_PAY_COST"
const ERROR_COST_CHOICE_REQUIRED := "COST_CHOICE_REQUIRED"
const ERROR_INVALID_PAYMENT := "INVALID_PAYMENT"
const ERROR_INSUFFICIENT_RESOURCES := "INSUFFICIENT_RESOURCES"


static func normalize_cost(raw: Variant) -> Dictionary:
	return CostComponents.normalize_cost(raw)


static func cost_is_zero(raw: Variant) -> bool:
	return CostComponents.cost_is_zero(raw)


static func resource_cost(raw: Variant) -> Dictionary:
	return CostComponents.resource_cost(raw)


static func has_non_resource_components(raw: Variant) -> bool:
	return CostComponents.has_non_resource_components(raw)


static func ability_cost_raw(ability: Dictionary) -> Variant:
	return CostComponents.ability_cost_raw(ability)


static func card_cost_raw(card: Dictionary) -> Variant:
	return CostComponents.card_cost_raw(card)


static func runtime_cost_fields(raw: Variant) -> Dictionary:
	return CostComponents.runtime_cost_fields(raw)


static func with_generic_added(raw: Variant, amount: int) -> Variant:
	return CostComponents.with_generic_added(raw, amount)


static func validate_resources(player: Dictionary, cost: Dictionary, payment: Dictionary) -> Dictionary:
	return CostComponents.validate_resources(player, cost, payment)


static func apply_resources(player: Dictionary, payment: Variant) -> void:
	CostComponents.apply_resources(player, payment)


static func resource_payment_for_player(player: Dictionary, cost: Dictionary) -> Dictionary:
	return CostComponents.resource_payment_for_player(player, cost)


static func can_exert_card(card: Dictionary, actor: int, allow_leader: bool = false) -> bool:
	return CostTargets.can_exert_card(card, actor, allow_leader)


static func validate(engine, actor: int, cost_raw: Variant, payment: Variant, options: Dictionary = {}) -> Dictionary:
	var plan := CostTargets.plan_payment(engine, actor, cost_raw, payment, options)
	var result := {"ok": true, "error": ""}
	if not bool(plan.get("ok", false)):
		result = {"ok": false, "error": str(plan.get("error", ERROR_CANNOT_PAY_COST))}
	return result


static func _only_resources(components: Array) -> bool:
	var result := true
	for raw_comp in components:
		if str((raw_comp as Dictionary).get("type", "")) != "resources":
			result = false
			break
	return result


static func _resource_payment_empty(payment: Dictionary) -> bool:
	var empty := true
	for key in payment.keys():
		if int(payment[key]) != 0:
			empty = false
			break
	return empty


static func _choice_lists(engine, actor: int, components: Array, context: Dictionary) -> Array:
	var choice_lists: Array = []
	for raw_comp in components:
		var comp: Dictionary = raw_comp
		var comp_type := str(comp.get("type", ""))
		if comp_type == "resources" or comp_type in ["lose_life", "spend_counter"]:
			continue
		var candidates_result := CostTargets.component_candidates(engine, actor, comp, context)
		if bool(candidates_result.get("ok", false)):
			var candidates: Array = candidates_result.get("ids", [])
			if candidates.is_empty():
				return []
			choice_lists.append({"type": comp_type, "ids": candidates})
		else:
			return []
	return choice_lists


static func _build_payment_variants(
	choice_lists: Array, index: int, selected: Array, variants: Array, resource_payment: Dictionary, has_resources: bool
) -> void:
	if variants.size() >= MAX_PAYMENT_VARIANTS:
		return
	if index >= choice_lists.size():
		var payment: Dictionary = {}
		if has_resources and not _resource_payment_empty(resource_payment):
			payment["resources"] = resource_payment.duplicate(true)
		var counts: Dictionary = {}
		for entry in selected:
			var comp_type := str((entry as Dictionary).get("type", ""))
			counts[comp_type] = int(counts.get(comp_type, 0)) + 1
		for entry2 in selected:
			var comp_type2 := str((entry2 as Dictionary).get("type", ""))
			var iid := int((entry2 as Dictionary).get("instance_id", -1))
			if int(counts.get(comp_type2, 0)) > 1:
				if not payment.has(comp_type2):
					payment[comp_type2] = []
				(payment[comp_type2] as Array).append(iid)
			else:
				payment[comp_type2] = iid
		variants.append(payment)
		return
	var choice: Dictionary = choice_lists[index]
	for raw_id in choice.get("ids", []):
		selected.append({"type": str(choice.get("type", "")), "instance_id": int(raw_id)})
		_build_payment_variants(choice_lists, index + 1, selected, variants, resource_payment, has_resources)
		selected.pop_back()
		if variants.size() >= MAX_PAYMENT_VARIANTS:
			return


static func _resource_default(engine, actor: int, components: Array) -> Dictionary:
	var result := {"ok": true, "resources": {}, "has_resources": false}
	var player: Dictionary = engine.state.get_player(actor)
	if player.is_empty():
		result = {"ok": false, "resources": {}, "has_resources": false}
	else:
		for raw_comp in components:
			var comp: Dictionary = raw_comp
			if str(comp.get("type", "")) != "resources":
				continue
			result["has_resources"] = true
			var resource_payment := CostComponents.resource_payment_for_player(player, comp)
			if resource_payment.is_empty() and not CostComponents.cost_is_zero(comp):
				result = {"ok": false, "resources": {}, "has_resources": true}
				break
			result["resources"] = resource_payment
	return result


static func enumerate_payments(engine, actor: int, cost_raw: Variant, options: Dictionary = {}) -> Array:
	var valid: Array = []
	var norm := CostComponents.normalize_cost(cost_raw)
	if bool(norm.get("ok", false)):
		var components: Array = norm.get("components", [])
		var default_info := _resource_default(engine, actor, components)
		if bool(default_info.get("ok", false)):
			var has_resources := bool(default_info.get("has_resources", false))
			var resource_payment: Dictionary = default_info.get("resources", {})
			var context := CostTargets.context_from(options)
			var choice_lists := _choice_lists(engine, actor, components, context)
			var variants: Array = []
			if choice_lists.is_empty():
				var payment: Dictionary = {}
				if has_resources and not _resource_payment_empty(resource_payment):
					if _only_resources(components):
						payment = resource_payment
					else:
						payment = {"resources": resource_payment}
				variants.append(payment)
			else:
				_build_payment_variants(choice_lists, 0, [], variants, resource_payment, has_resources)
			for raw_payment in variants:
				if bool(validate(engine, actor, cost_raw, raw_payment, options).get("ok", false)):
					valid.append(raw_payment)
				if valid.size() >= MAX_PAYMENT_VARIANTS:
					break
	return valid


static func _apply_component(
	engine, actor: int, comp: Dictionary, choice: int, resource_payment: Dictionary, player: Dictionary, events: Array
) -> Dictionary:
	var comp_type := str(comp.get("type", ""))
	var result := {"ok": true, "error": ""}
	match comp_type:
		"resources":
			CostComponents.apply_resources(player, resource_payment)
		"commit":
			result = _apply_commit(engine, actor, choice, events)
		"sacrifice":
			result = _apply_sacrifice(engine, choice, events)
		"discard":
			result = _apply_discard(engine, actor, choice, events)
		"exile":
			result = _pay_exile(engine, actor, choice, events)
		"lose_life":
			_apply_lose_life(engine, actor, int(comp.get("amount", 0)), player, events)
		"spend_counter":
			result = PlayerCounters.spend_counter(
				engine, actor, player, str(comp.get("counter", "")), int(comp.get("amount", 0)), events
			)
		"remove_counter":
			result = _apply_remove_counter(engine, actor, comp, choice, events)
		_:
			result = CostComponents.err(ERROR_INVALID_COST)
	return result


static func _apply_commit(engine, actor: int, instance_id: int, events: Array) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var result := CostComponents.err(ERROR_CANNOT_PAY_COST)
	if not card.is_empty():
		var committed := ZoneMover.commit_card(
			engine, card, events, {"reason": "exert", "actor_seat": actor, "source": instance_id}
		)
		if bool(committed.get("ok", false)):
			result = {"ok": true, "error": ""}
	return result


static func _apply_sacrifice(engine, instance_id: int, events: Array) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var result := CostComponents.err(ERROR_CANNOT_PAY_COST)
	if not card.is_empty():
		var holder: Dictionary = engine.state.get_player(int(card.get("controller_seat", -1)))
		if not holder.is_empty() and Checkpoint.sacrifice_permanent(engine, holder, instance_id, events, "cost"):
			result = {"ok": true, "error": ""}
	return result


static func _apply_discard(engine, actor: int, instance_id: int, events: Array) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var result := CostComponents.err(ERROR_CANNOT_PAY_COST)
	if not card.is_empty():
		var moved: Dictionary = (
			ZoneMover
			. move_card(
				engine,
				instance_id,
				"graveyard",
				{
					"events": events,
					"actor_seat": actor,
					"reason": "cost",
					"source": "cost",
					"to_seat": actor,
					"face_up": true,
				}
			)
		)
		if bool(moved.get("ok", false)):
			(
				engine
				. _append_event(
					events,
					"card_discarded",
					actor,
					{
						"instance_id": instance_id,
						"card_id": str(card.get("card_id", "")),
						"reason": "cost",
					},
				)
			)
			Checkpoint.notify_card_entered_graveyard(engine, actor, instance_id, "hand", "cost", events)
			result = {"ok": true, "error": ""}
	return result


static func _apply_lose_life(engine, actor: int, loss: int, player: Dictionary, events: Array) -> void:
	if loss <= 0 or player.is_empty():
		return
	var seat := int(player.get("seat", actor))
	LifeHook.lose_life(engine, actor, seat, loss, "cost", events)


static func _apply_remove_counter(engine, actor: int, comp: Dictionary, instance_id: int, events: Array) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var result := CostComponents.err(ERROR_CANNOT_PAY_COST)
	if not card.is_empty():
		(
			DerivedState
			. remove_card_counter(
				engine,
				card,
				str(comp.get("counter", "")),
				int(comp.get("amount", 0)),
				events,
				{"reason": "cost", "actor_seat": actor},
			)
		)
		result = {"ok": true, "error": ""}
	return result


static func _pay_exile(engine, actor: int, instance_id: int, events: Array) -> Dictionary:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var result := CostComponents.err(ERROR_CANNOT_PAY_COST)
	if not card.is_empty():
		var zone := str(card.get("zone", ""))
		if zone == "battlefield" or zone == "graveyard":
			var exiled := ExileHelper.exile_card(engine, actor, instance_id, events, "cost")
			if bool(exiled.get("ok", false)):
				result = {"ok": true, "error": ""}
		else:
			var owner := int(card.get("owner_seat", actor))
			var card_id := str(card.get("card_id", ""))
			var is_token := bool(card.get("is_token", false))
			var moved: Dictionary = (
				ZoneMover
				. move_card(
					engine,
					instance_id,
					"exile",
					{
						"events": events,
						"actor_seat": actor,
						"reason": "cost",
						"source": "cost",
						"to_seat": owner,
						"face_up": true,
					}
				)
			)
			if bool(moved.get("ok", false)):
				(
					engine
					. _append_event(
						events,
						"card_exiled",
						actor,
						{
							"instance_id": instance_id,
							"card_id": card_id,
							"owner_seat": owner,
							"from_zone": zone,
							"reason": "cost",
							"token": is_token,
							"to_exile": not is_token,
						},
					)
				)
				result = {"ok": true, "error": ""}
	return result


static func pay(
	engine, actor: int, cost_raw: Variant, payment: Variant, events: Array, options: Dictionary = {}
) -> Dictionary:
	var plan := CostTargets.plan_payment(engine, actor, cost_raw, payment, options)
	var result := {"ok": false, "error": str(plan.get("error", ERROR_CANNOT_PAY_COST))}
	if bool(plan.get("ok", false)):
		var player: Dictionary = engine.state.get_player(actor)
		var components: Array = plan.get("components", [])
		var choices: Array = plan.get("choices", [])
		var resource_payment: Dictionary = plan.get("resources", {})
		var applied_ok := true
		for index in range(components.size()):
			var applied := _apply_component(
				engine,
				actor,
				components[index],
				int(choices[index]),
				resource_payment,
				player,
				events,
			)
			if not bool(applied.get("ok", false)):
				result = applied
				applied_ok = false
				break
		if applied_ok:
			result = {"ok": true, "error": ""}
	return result


static func can_pay(engine, actor: int, cost_raw: Variant, options: Dictionary = {}) -> bool:
	return not enumerate_payments(engine, actor, cost_raw, options).is_empty()


# ---------------------------------------------------------------------------
# Optional triggered cost interface (RESET-15 pay_cost decision wiring)
# ---------------------------------------------------------------------------


## Builds a read-only optional-cost offer for an AST `may` cost (legacy resource
## dict or component-list array). Costs already inlined by ContentRuntime may
## carry selector dictionaries; named selector strings are resolved through the
## source ability selectors supplied in the frame context.
static func may_cost_offer(
	engine, seat: int, source: Dictionary, cost: Variant, context: Dictionary = {}
) -> Dictionary:
	var source_id := int(context.get("source_instance_id", source.get("instance_id", -1)))
	var ability: Dictionary = {"cost": cost}
	var raw_selectors = context.get("ability_selectors", context.get("selectors", {}))
	if raw_selectors is Dictionary and not (raw_selectors as Dictionary).is_empty():
		ability["selectors"] = (raw_selectors as Dictionary).duplicate(true)
	var options: Dictionary = context.duplicate(true)
	if not options.has("ability_selectors") and options.get("selectors", null) is Dictionary:
		options["ability_selectors"] = (options.get("selectors", {}) as Dictionary).duplicate(true)
	return pay_cost_offer(engine, seat, source_id, ability, options)


## Returns a plain-data offer for an optional triggered ability cost. RESET-15
## embeds this in a `pay_cost` pending decision; no decision protocol is
## duplicated here. An unpayable optional trigger auto-declines (`payable`
## false). This is read-only and never consumes a limit.
static func pay_cost_offer(
	engine, seat: int, source_instance_id: int, ability: Dictionary, options: Dictionary = {}
) -> Dictionary:
	var cost_raw: Variant = CostComponents.ability_cost_raw(ability)
	var norm := CostComponents.normalize_cost(cost_raw)
	var result := {
		"ok": false,
		"error": str(norm.get("error", ERROR_INVALID_COST)),
		"payable": false,
		"payments": [],
		"cost": [],
	}
	if bool(norm.get("ok", false)):
		var context := _trigger_context(source_instance_id, ability, options)
		var payments := enumerate_payments(engine, seat, cost_raw, context)
		result = {
			"ok": true,
			"error": "" if not payments.is_empty() else ERROR_CANNOT_PAY_COST,
			"payable": not payments.is_empty(),
			"payments": payments,
			"cost": norm.get("components", []),
		}
	return result


## Pays a previously offered optional triggered cost atomically. RESET-15 calls
## this when the controller accepts the `pay_cost` decision; on success the
## caller should then call LimitsLedger.mark_used (only paid triggers consume a
## limit). Declining does not call this function and consumes nothing.
static func pay_trigger_cost(
	engine,
	seat: int,
	source_instance_id: int,
	ability: Dictionary,
	payment: Variant,
	events: Array,
	options: Dictionary = {}
) -> Dictionary:
	var context := _trigger_context(source_instance_id, ability, options)
	return pay(engine, seat, CostComponents.ability_cost_raw(ability), payment, events, context)


static func _trigger_context(source_instance_id: int, ability: Dictionary, options: Dictionary) -> Dictionary:
	var context := CostTargets.context_from(options)
	context["source_instance_id"] = source_instance_id
	var ability_selectors = ability.get("selectors", {})
	if not context.has("ability_selectors") or (context.get("ability_selectors", {}) as Dictionary).is_empty():
		context["ability_selectors"] = (
			(ability_selectors as Dictionary).duplicate(true) if ability_selectors is Dictionary else {}
		)
	return context
