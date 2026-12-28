class_name DecisionManager
extends RefCounted
## Canonical pending-decision protocol (RESET-15, Lane B).
##
## One active canonical decision in GameState.pending_decisions plus plain-data
## resolution frames. `answer_decision` is the only way to answer canonical
## decisions; validation rejects stale/duplicate/out-of-turn/invalid answers
## before any mutation. Legacy v1 pending_decision flows stay untouched unless
## a content/effect uses the canonical AST or explicit protocol opt-in.

const IMPLEMENTED_DECISION_KINDS := [
	"choose_cards",
	"choose_mode",
	"choose_targets",
	"confirm",
	"pay_cost",
	"order_items",
	"hidden_zone_search",
]

const MAX_LEGAL_RESPONSES := 64
const MAX_COMBO_OPTIONS := 12


static func is_known_kind(kind: String) -> bool:
	return IMPLEMENTED_DECISION_KINDS.has(kind)


static func active(engine) -> Dictionary:
	if engine == null or engine.state == null or engine.state.pending_decisions.is_empty():
		return {}
	var raw = engine.state.pending_decisions[0]
	return raw if raw is Dictionary else {}


static func active_for_state(state: GameState) -> Dictionary:
	if state == null or state.pending_decisions.is_empty():
		return {}
	var raw = state.pending_decisions[0]
	return raw if raw is Dictionary else {}


static func has_pending(engine) -> bool:
	return not active(engine).is_empty()


## Requests a decision: auto-resolves singleton mandatory choices, auto-declines
## optional choices with zero legal options, otherwise opens a pending decision.
static func request(engine, kind: String, seat: int, spec: Dictionary, events: Array) -> Dictionary:
	if not is_known_kind(kind):
		return {"status": "error", "error": "UNKNOWN_DECISION_KIND"}
	var state: GameState = engine.state
	if not state.pending_decisions.is_empty():
		return {"status": "pending", "decision": active_for_state(state), "already_pending": true}
	var optional := bool(spec.get("optional", false))
	var decision := _build_decision(kind, seat, spec)
	var responses := legal_responses_for_state(state, decision)
	var auto_decline := false
	var auto_fail := false
	var auto_resolve := false
	if kind == "pay_cost" and responses.size() <= 1:
		# Unaffordable optional cost: no meaningful pay option -> silent auto-decline.
		auto_decline = true
	elif optional:
		if responses.is_empty():
			auto_decline = true
	elif responses.is_empty():
		auto_fail = true
	elif responses.size() == 1:
		auto_resolve = true
	if auto_decline or auto_fail or auto_resolve:
		var auto_response: Dictionary = {}
		if not responses.is_empty() and (auto_resolve or auto_decline):
			auto_response = responses[0]
		var declined := auto_decline or auto_fail
		(
			engine
			. _append_event(
				events,
				"decision_resolved",
				seat,
				{
					"decision_kind": kind,
					"seat": seat,
					"auto": true,
					"declined": declined,
					"failed": auto_fail,
				}
			)
		)
		return {
			"status": "auto",
			"decision": decision,
			"response": auto_response,
			"declined": declined,
			"failed": auto_fail,
		}
	var decision_id := int(state.next_decision_id)
	state.next_decision_id = decision_id + 1
	decision["decision_id"] = decision_id
	state.pending_decisions = [decision]
	engine._append_event(
		events, "decision_requested", seat, {"decision_id": decision_id, "decision_kind": kind, "seat": seat}
	)
	return {"status": "pending", "decision": decision}


static func _build_decision(kind: String, seat: int, spec: Dictionary) -> Dictionary:
	var raw_options = spec.get("options", [])
	var options: Array = []
	if raw_options is Array:
		options = (raw_options as Array).duplicate(true)
	elif raw_options is Dictionary:
		options = [(raw_options as Dictionary).duplicate(true)]
	var min_count := int(spec.get("min", 0))
	var max_count := int(spec.get("max", min_count))
	if max_count < min_count:
		max_count = min_count
	var raw_context = spec.get("context", {})
	var context := (raw_context as Dictionary).duplicate(true) if raw_context is Dictionary else {}
	var raw_source = spec.get("source", {})
	var source := (raw_source as Dictionary).duplicate(true) if raw_source is Dictionary else {}
	var decision := {
		"decision_id": 0,
		"kind": kind,
		"seat": seat,
		"prompt": str(spec.get("prompt", "")),
		"options": options,
		"min": min_count,
		"max": max_count,
		"optional": bool(spec.get("optional", false)),
		"public": bool(spec.get("public", false)),
		"context": context,
		"source": source,
	}
	if kind == "pay_cost":
		var raw_cost = spec.get("cost", {})
		if raw_cost is Dictionary or raw_cost is Array:
			decision["cost"] = (raw_cost as Variant).duplicate(true)
		else:
			decision["cost"] = {}
		if spec.get("cost_offer", null) is Dictionary:
			decision["cost_offer"] = (spec.get("cost_offer", {}) as Dictionary).duplicate(true)
		if spec.get("payment_options", null) is Array:
			decision["payment_options"] = (spec.get("payment_options", []) as Array).duplicate(true)
	if spec.has("objective"):
		decision["objective"] = str(spec.get("objective", ""))
	return decision


static func strict_int(value: Variant) -> Dictionary:
	if value is bool:
		return {"ok": false, "value": 0}
	if value is int:
		return {"ok": true, "value": int(value)}
	if value is float:
		if float(int(value)) == float(value):
			return {"ok": true, "value": int(value)}
		return {"ok": false, "value": 0}
	return {"ok": false, "value": 0}


static func legal_responses_for_state(state: GameState, decision: Dictionary) -> Array:
	var kind := str(decision.get("kind", ""))
	var seat := int(decision.get("seat", -1))
	var responses: Array = []
	if kind == "confirm":
		responses = [{"accepted": true}, {"accepted": false}]
	elif kind == "pay_cost":
		var raw_offer = decision.get("cost_offer", null)
		var raw_payment_options = decision.get("payment_options", null)
		var payable := false
		if raw_offer is Dictionary:
			payable = bool((raw_offer as Dictionary).get("payable", false))
		elif raw_payment_options is Array:
			payable = not (raw_payment_options as Array).is_empty()
		else:
			payable = cost_affordable(state, seat, decision.get("cost", {}))
		if payable:
			if raw_payment_options is Array and not (raw_payment_options as Array).is_empty():
				for raw_payment in raw_payment_options as Array:
					if raw_payment is Dictionary:
						responses.append({"pay": true, "payment": (raw_payment as Dictionary).duplicate(true)})
					else:
						responses.append({"pay": true, "payment": raw_payment})
			else:
				responses.append({"pay": true})
		responses.append({"pay": false})
	else:
		var raw_options = decision.get("options", [])
		var options: Array = raw_options if raw_options is Array else []
		if kind == "choose_mode":
			for i in range(options.size()):
				if options[i] is Dictionary:
					var option: Dictionary = options[i]
					var option_id := str(option.get("option_id", "mode_%d" % i))
					responses.append({"option_id": option_id})
					if responses.size() >= MAX_LEGAL_RESPONSES:
						break
		elif kind == "order_items":
			responses = _order_responses(options)
		elif kind == "choose_cards" or kind == "hidden_zone_search":
			var min_count := int(decision.get("min", 1))
			var max_count := int(decision.get("max", min_count))
			var optional := bool(decision.get("optional", false))
			var ids: Array = []
			for option in options:
				if option is Dictionary:
					var id_result := strict_int((option as Dictionary).get("instance_id", null))
					if id_result.get("ok", false):
						ids.append(int(id_result.get("value", 0)))
			responses = _selection_responses(ids, min_count, max_count, optional, "instance_ids")
		elif kind == "choose_targets":
			var min_t := int(decision.get("min", 1))
			var max_t := int(decision.get("max", min_t))
			var optional_t := bool(decision.get("optional", false))
			var targets: Array = []
			for option2 in options:
				if option2 is Dictionary:
					var raw_target = (option2 as Dictionary).get("target", null)
					if raw_target is Dictionary:
						targets.append((raw_target as Dictionary).duplicate(true))
			responses = _selection_responses(targets, min_t, max_t, optional_t, "targets")
	return responses


static func _selection_responses(
	items: Array, min_count: int, max_count: int, optional: bool, response_key: String
) -> Array:
	var n := items.size()
	var responses: Array = []
	if optional and n > 0:
		# Declining an optional selection is represented by an empty selection.
		responses.append({response_key: []})
	if n == 0:
		return responses
	var lower := maxi(0, min_count)
	var upper := mini(n, maxi(lower, max_count))
	if upper < lower:
		if optional:
			return responses
		return []
	if n > MAX_COMBO_OPTIONS and upper > 1:
		# Bounded enumeration: still provide deterministic single picks plus the
		# first full-size prefix; validation accepts any legal answer.
		for i in range(n):
			if responses.size() >= MAX_LEGAL_RESPONSES:
				break
			responses.append({response_key: [items[i]]})
		return responses
	var chosen: Array = []
	_append_combinations(items, lower, upper, 0, chosen, responses, response_key)
	return responses


static func _append_combinations(
	items: Array, lower: int, upper: int, start: int, chosen: Array, responses: Array, response_key: String
) -> void:
	if responses.size() >= MAX_LEGAL_RESPONSES:
		return
	var target_size := chosen.size()
	if target_size >= lower:
		responses.append({response_key: chosen.duplicate(true)})
	if target_size >= upper:
		return
	for i in range(start, items.size()):
		if responses.size() >= MAX_LEGAL_RESPONSES:
			return
		chosen.append(items[i])
		_append_combinations(items, lower, upper, i + 1, chosen, responses, response_key)
		chosen.pop_back()


static func _order_responses(options: Array) -> Array:
	var n := options.size()
	var responses: Array = []
	if n <= 0:
		return responses
	if n <= 3:
		var indices: Array = []
		for i in range(n):
			indices.append(i)
		return permutations(indices)
	# Bounded deterministic responses for larger sets; validator accepts any permutation.
	var identity: Array = []
	for i in range(n):
		identity.append(i)
	responses.append({"order": identity.duplicate()})
	var reversed: Array = identity.duplicate()
	reversed.reverse()
	if reversed != identity:
		responses.append({"order": reversed})
	for shift in range(1, mini(n, 6)):
		var rotated: Array = []
		for i in range(n):
			rotated.append((i + shift) % n)
		responses.append({"order": rotated})
		if responses.size() >= MAX_LEGAL_RESPONSES:
			break
	return responses


static func permutations(indices: Array) -> Array:
	var out: Array = []
	_permute(indices, 0, out)
	return out


static func _permute(indices: Array, start: int, out: Array) -> void:
	if out.size() >= MAX_LEGAL_RESPONSES:
		return
	if start >= indices.size():
		out.append({"order": indices.duplicate()})
		return
	for i in range(start, indices.size()):
		var swapped: Array = indices.duplicate()
		var tmp = swapped[start]
		swapped[start] = swapped[i]
		swapped[i] = tmp
		_permute(swapped, start + 1, out)


static func validate_response(state: GameState, decision: Dictionary, response: Variant) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
	if response is Dictionary:
		var response_dict: Dictionary = response
		var kind := str(decision.get("kind", ""))
		if kind == "confirm":
			if response_dict.get("accepted", null) is bool:
				result = {"ok": true}
		elif kind == "pay_cost":
			if response_dict.get("pay", null) is bool:
				if not bool(response_dict.get("pay", false)):
					result = {"ok": true}
				else:
					var raw_offer = decision.get("cost_offer", null)
					var raw_payment_options = decision.get("payment_options", null)
					var option_pool: Array = []
					if raw_offer is Dictionary and (raw_offer as Dictionary).get("payments", null) is Array:
						option_pool = ((raw_offer as Dictionary).get("payments", []) as Array)
					elif raw_payment_options is Array:
						option_pool = (raw_payment_options as Array)
					var has_optional_pool := raw_offer is Dictionary or raw_payment_options is Array
					if has_optional_pool:
						var payable := false
						if raw_offer is Dictionary:
							payable = bool((raw_offer as Dictionary).get("payable", false))
						else:
							payable = not option_pool.is_empty()
						if payable:
							if response_dict.has("payment_index"):
								var parsed := strict_int(response_dict.get("payment_index", null))
								if bool(parsed.get("ok", false)):
									var index := int(parsed.get("value", -1))
									if index >= 0 and index < option_pool.size():
										result = {"ok": true}
							elif response_dict.has("payment"):
								for raw_option in option_pool:
									if (
										JSON.stringify(GameState.canonicalize(raw_option))
										== JSON.stringify(GameState.canonicalize(response_dict.get("payment")))
									):
										result = {"ok": true}
										break
							else:
								result = {"ok": true}
					elif cost_affordable(state, int(decision.get("seat", -1)), decision.get("cost", {})):
						result = {"ok": true}
		elif kind == "choose_mode":
			result = _validate_choose_mode(decision, response_dict)
		elif kind == "order_items":
			if bool(ordered_indices(decision, response_dict).get("ok", false)):
				result = {"ok": true}
		elif kind == "choose_cards" or kind == "hidden_zone_search":
			result = _validate_choose_cards(decision, response_dict)
		elif kind == "choose_targets":
			result = _validate_choose_targets(decision, response_dict)
	return result


static func _validate_choose_mode(decision: Dictionary, response: Dictionary) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
	var raw_options = decision.get("options", [])
	var options: Array = raw_options if raw_options is Array else []
	if response.has("option_id"):
		if response["option_id"] is String:
			var option_id := str(response["option_id"])
			for raw in options:
				if raw is Dictionary and str((raw as Dictionary).get("option_id", "")) == option_id:
					result = {"ok": true}
					break
	elif response.has("mode"):
		var mode_result := strict_int(response["mode"])
		if bool(mode_result.get("ok", false)):
			var mode_value := int(mode_result.get("value", -1))
			for raw2 in options:
				if raw2 is Dictionary and int((raw2 as Dictionary).get("mode", -1)) == mode_value:
					result = {"ok": true}
					break
	return result


static func _validate_choose_cards(decision: Dictionary, response: Dictionary) -> Dictionary:
	var raw_selected = response.get("instance_ids", null)
	if not (raw_selected is Array):
		return {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
	var selected_ids: Array = []
	for item in raw_selected as Array:
		var parsed := strict_int(item)
		if not bool(parsed.get("ok", false)):
			return {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
		selected_ids.append(int(parsed.get("value", 0)))
	var option_ids: Array = []
	for raw in decision.get("options", []):
		if raw is Dictionary:
			var parsed_option := strict_int((raw as Dictionary).get("instance_id", null))
			if bool(parsed_option.get("ok", false)):
				option_ids.append(int(parsed_option.get("value", 0)))
	if not _selection_valid(selected_ids, option_ids, decision):
		return {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
	return {"ok": true}


static func _validate_choose_targets(decision: Dictionary, response: Dictionary) -> Dictionary:
	var raw_targets = response.get("targets", null)
	if not (raw_targets is Array):
		return {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
	var option_targets: Array = []
	for raw in decision.get("options", []):
		if raw is Dictionary and (raw as Dictionary).get("target", null) is Dictionary:
			option_targets.append((raw as Dictionary)["target"])
	var matched: Array = []
	for raw_target in raw_targets as Array:
		if not (raw_target is Dictionary):
			return {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
		var canonical := JSON.stringify(GameState.canonicalize(raw_target))
		var found := -1
		for idx in range(option_targets.size()):
			if JSON.stringify(GameState.canonicalize(option_targets[idx])) == canonical:
				found = idx
				break
		if found < 0:
			return {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
		matched.append(found)
	if not _selection_valid(matched, _range_indices(option_targets.size()), decision):
		return {"ok": false, "error": "INVALID_DECISION_RESPONSE"}
	return {"ok": true}


static func _range_indices(size: int) -> Array:
	var out: Array = []
	for i in range(size):
		out.append(i)
	return out


static func _selection_valid(selected: Array, option_pool: Array, decision: Dictionary) -> bool:
	var min_count := int(decision.get("min", 1))
	var max_count := int(decision.get("max", min_count))
	var optional := bool(decision.get("optional", false))
	var size := selected.size()
	if optional and size == 0:
		return true
	if size < min_count or size > max_count:
		return false
	var seen: Dictionary = {}
	for item in selected:
		var key := JSON.stringify(GameState.canonicalize(item))
		if seen.has(key):
			return false
		seen[key] = true
		var found := false
		for pool_item in option_pool:
			if JSON.stringify(GameState.canonicalize(pool_item)) == key:
				found = true
				break
		if not found:
			return false
	return true


static func ordered_indices(decision: Dictionary, response: Dictionary) -> Dictionary:
	var raw_order = response.get("order", null)
	if not (raw_order is Array):
		return {"ok": false, "indices": []}
	var options = decision.get("options", [])
	if not (options is Array):
		return {"ok": false, "indices": []}
	var n := (options as Array).size()
	if (raw_order as Array).size() != n:
		return {"ok": false, "indices": []}
	var indices: Array = []
	var seen: Dictionary = {}
	for entry in raw_order as Array:
		var idx := -1
		if entry is String:
			for i in range(n):
				if options[i] is Dictionary and str((options[i] as Dictionary).get("option_id", "")) == str(entry):
					idx = i
					break
		else:
			var parsed := strict_int(entry)
			if bool(parsed.get("ok", false)):
				idx = int(parsed.get("value", -1))
		if idx < 0 or idx >= n or seen.has(idx):
			return {"ok": false, "indices": []}
		seen[idx] = true
		indices.append(idx)
	if indices.size() != n:
		return {"ok": false, "indices": []}
	return {"ok": true, "indices": indices}


static func validate_answer(engine, actor: int, action: Dictionary) -> Dictionary:
	var result: Dictionary = engine._err(engine.ERROR_CODES.INVALID_DECISION_RESPONSE)
	var payload = action.get("payload", null)
	if payload is Dictionary:
		var payload_dict: Dictionary = payload
		var id_result := strict_int(payload_dict.get("decision_id", null))
		if bool(id_result.get("ok", false)) and int(id_result.get("value", 0)) > 0:
			var decision_id := int(id_result.get("value", 0))
			var state: GameState = engine.state
			var decision := active_for_state(state)
			var response = payload_dict.get("response", null)
			if state.answered_decision_ids.has(decision_id):
				result = engine._err(engine.ERROR_CODES.DECISION_ALREADY_ANSWERED)
			elif decision.is_empty():
				result = engine._err(engine.ERROR_CODES.NO_PENDING_DECISION)
			elif actor != int(decision.get("seat", -1)):
				result = engine._err(engine.ERROR_CODES.NOT_DECISION_CONTROLLER)
			elif decision_id != int(decision.get("decision_id", -1)):
				result = engine._err(engine.ERROR_CODES.DECISION_STALE)
			elif not (response is Dictionary):
				result = engine._err(engine.ERROR_CODES.INVALID_DECISION_RESPONSE)
			elif bool(validate_response(state, decision, response).get("ok", false)):
				result = {"ok": true}
	return result


static func apply_answer(engine, actor: int, action: Dictionary, events: Array) -> void:
	var state: GameState = engine.state
	var decision := active_for_state(state)
	if decision.is_empty():
		return
	var payload: Dictionary = action.get("payload", {})
	var response: Dictionary = payload.get("response", {})
	state.answered_decision_ids.append(int(decision.get("decision_id", 0)))
	state.pending_decisions = []
	(
		engine
		. _append_event(
			events,
			"decision_resolved",
			actor,
			{
				"decision_id": int(decision.get("decision_id", 0)),
				"decision_kind": str(decision.get("kind", "")),
				"seat": actor,
				"auto": false,
			}
		)
	)
	AstNodes.resume_after_answer(engine, decision, response.duplicate(true), events)


static func normalize_resource_cost(cost: Variant) -> Dictionary:
	var result := {"ok": true, "generic": 0, "pips": {}}
	if cost == null:
		pass
	elif not (cost is Dictionary):
		result["ok"] = false
	elif not (cost as Dictionary).is_empty():
		var cost_dict: Dictionary = cost
		var source: Dictionary = cost_dict
		var source_ok := true
		if cost_dict.has("resources"):
			for key in cost_dict.keys():
				if str(key) != "resources":
					source_ok = false
			if source_ok and not (cost_dict["resources"] is Dictionary):
				source_ok = false
			elif source_ok:
				source = cost_dict["resources"]
		for key2 in source.keys():
			if str(key2) not in ["generic", "pips"]:
				source_ok = false
		if not source_ok:
			result["ok"] = false
		else:
			var generic_result := strict_int(source.get("generic", 0))
			var raw_pips = source.get("pips", {})
			if not bool(generic_result.get("ok", false)) or int(generic_result.get("value", 0)) < 0:
				result["ok"] = false
			elif not (raw_pips is Dictionary):
				result["ok"] = false
			else:
				var pips: Dictionary = {}
				var pips_ok := true
				for faction_id in (raw_pips as Dictionary).keys():
					var amount_result := strict_int((raw_pips as Dictionary)[faction_id])
					if not bool(amount_result.get("ok", false)):
						pips_ok = false
						break
					var amount := int(amount_result.get("value", 0))
					if amount < 0:
						pips_ok = false
						break
					if amount > 0:
						pips[str(faction_id)] = amount
				if pips_ok:
					result["generic"] = int(generic_result.get("value", 0))
					result["pips"] = pips
				else:
					result["ok"] = false
	return result


static func payment_for_cost(state: GameState, seat: int, cost: Variant) -> Dictionary:
	var normalized := normalize_resource_cost(cost)
	if not bool(normalized.get("ok", false)):
		return {"ok": false, "payment": {}}
	var player := state.get_player(seat)
	if player.is_empty():
		return {"ok": false, "payment": {}}
	var resources = player.get("resources", {})
	if not (resources is Dictionary):
		return {"ok": false, "payment": {}}
	var available: Dictionary = {}
	for resource_id in GameState.RESOURCE_IDS:
		var raw_resource = (resources as Dictionary).get(resource_id, {})
		available[resource_id] = (
			int((raw_resource as Dictionary).get("available", 0)) if raw_resource is Dictionary else 0
		)
	var payment: Dictionary = {}
	var pips: Dictionary = normalized.get("pips", {})
	for faction_id in pips.keys():
		var req := int(pips[faction_id])
		if int(available.get(str(faction_id), 0)) < req:
			return {"ok": false, "payment": {}}
		payment[str(faction_id)] = req
		available[str(faction_id)] = int(available[str(faction_id)]) - req
	var remaining_generic := int(normalized.get("generic", 0))
	if remaining_generic > 0:
		var generic_id := GameState.GENERIC_RESOURCE
		var generic_take: int = mini(remaining_generic, int(available.get(generic_id, 0)))
		if generic_take > 0:
			payment[generic_id] = int(payment.get(generic_id, 0)) + generic_take
			available[generic_id] = int(available[generic_id]) - generic_take
			remaining_generic -= generic_take
	for faction_id2 in GameState.FACTION_IDS:
		if remaining_generic <= 0:
			break
		var take: int = mini(remaining_generic, int(available.get(faction_id2, 0)))
		if take > 0:
			payment[faction_id2] = int(payment.get(faction_id2, 0)) + take
			available[faction_id2] = int(available[faction_id2]) - take
			remaining_generic -= take
	if remaining_generic > 0:
		return {"ok": false, "payment": {}}
	return {"ok": true, "payment": payment}


static func cost_affordable(state: GameState, seat: int, cost: Variant) -> bool:
	return bool(payment_for_cost(state, seat, cost).get("ok", false))


## Chooses a plain-data payment from a `pay_cost` offer. Default is the first
## deterministic offer; callers may select another via `payment_index` or a
## canonical `payment` payload.
static func select_offer_payment(offer: Dictionary, response: Dictionary) -> Dictionary:
	var raw_payments = offer.get("payments", [])
	var payments: Array = raw_payments if raw_payments is Array else []
	if response.has("payment_index"):
		var parsed := strict_int(response.get("payment_index", null))
		if bool(parsed.get("ok", false)):
			var index := int(parsed.get("value", -1))
			if index >= 0 and index < payments.size():
				return {"ok": true, "payment": payments[index], "index": index}
		return {"ok": false, "payment": {}, "index": -1}
	if response.has("payment"):
		var wanted := JSON.stringify(GameState.canonicalize(response.get("payment", null)))
		for i in range(payments.size()):
			if JSON.stringify(GameState.canonicalize(payments[i])) == wanted:
				return {"ok": true, "payment": payments[i], "index": i}
		return {"ok": false, "payment": {}, "index": -1}
	if payments.is_empty():
		return {"ok": false, "payment": {}, "index": -1}
	return {"ok": true, "payment": payments[0], "index": 0}
