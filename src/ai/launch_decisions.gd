class_name LaunchDecisions
extends RefCounted
## RESET-18 deterministic default answers and scoring for launch decisions
## (choose_cards, choose_mode, choose_targets, confirm, pay_cost, order_items)
## and launch cost components (Exert/commit, sacrifice, discard, exile,
## lose_life, spend_counter, remove_counter). PlayerView-only.

const DEBT_LETHAL_BONUS := LaunchMechanics.DEBT_LETHAL_BONUS


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


static func _cheapest_commit_target(view: Dictionary, seat: int, source_id: int) -> Array:
	var own := LaunchMechanics._player_for_seat(view, seat)
	var best := -1
	var best_cost := 9999
	for raw in LaunchMechanics._zone_cards(own, "battlefield"):
		var card := _as_dict(raw)
		var iid := int(card.get("instance_id", -1))
		if iid == source_id or str(card.get("kind", "")) != "unit":
			continue
		if not bool(card.get("ready", false)) or bool(card.get("committed", false)):
			continue
		if bool(card.get("summoning_sick", false)):
			continue
		var cost := LaunchMechanics.exert_opportunity_cost(view, seat, iid)
		if cost < best_cost:
			best_cost = cost
			best = iid
	return [] if best < 0 else [best]


static func _cheapest_sacrifice_target(view: Dictionary, seat: int, source_id: int) -> Array:
	var own := LaunchMechanics._player_for_seat(view, seat)
	var best := -1
	var best_cost := DEBT_LETHAL_BONUS
	for raw in LaunchMechanics._zone_cards(own, "battlefield"):
		var card := _as_dict(raw)
		var iid := int(card.get("instance_id", -1))
		if iid == source_id or str(card.get("kind", "")) not in ["unit", "leader", "infrastructure"]:
			continue
		var cost := LaunchMechanics.sacrifice_candidate_cost(view, seat, card, source_id)
		if cost < best_cost:
			best_cost = cost
			best = iid
	return [] if best < 0 else [best]


static func _cheapest_hand_target(view: Dictionary, seat: int) -> Array:
	var own := LaunchMechanics._player_for_seat(view, seat)
	var best := -1
	var best_cost := DEBT_LETHAL_BONUS
	for raw in LaunchMechanics._zone_cards(own, "hand"):
		var card := _as_dict(raw)
		var iid := int(card.get("instance_id", -1))
		var cost := LaunchMechanics.card_keep_value(view, seat, card)
		if cost < best_cost:
			best_cost = cost
			best = iid
	return [] if best < 0 else [best]


static func _cost_penalty_from_components(
	view: Dictionary, seat: int, cost_raw: Variant, payment: Variant, source_card: Dictionary, context: Dictionary
) -> int:
	var components := LaunchMechanics._normalize_components(cost_raw)
	var penalty := 0
	var source_id := int(context.get("source_instance_id", source_card.get("instance_id", -1)))
	if source_id < 0 and not source_card.is_empty():
		source_id = int(source_card.get("instance_id", -1))
	var own := LaunchMechanics._player_for_seat(view, seat)
	for raw_comp in components:
		var comp := _as_dict(raw_comp)
		var comp_type := str(comp.get("type", ""))
		match comp_type:
			"resources":
				var total := maxi(0, int(comp.get("generic", 0)))
				var pips := _as_dict(comp.get("pips", {}))
				for key in pips.keys():
					total += maxi(0, int(pips[key]))
				penalty += total
			"commit":
				var ids := LaunchMechanics._payment_instance_ids(
					LaunchMechanics._payment_value_for_type(payment, "commit")
				)
				if ids.is_empty():
					var target_ref = comp.get("target", "self")
					if target_ref is String and str(target_ref) in ["self", "source", "self_unit"]:
						if source_id >= 0:
							ids.append(source_id)
					if ids.is_empty() and source_id >= 0:
						ids.append(source_id)
					if ids.is_empty():
						ids = _cheapest_commit_target(view, seat, source_id)
				for raw_id in ids:
					penalty += LaunchMechanics.exert_opportunity_cost(view, seat, int(raw_id))
			"sacrifice":
				var ids2 := LaunchMechanics._payment_instance_ids(
					LaunchMechanics._payment_value_for_type(payment, "sacrifice")
				)
				if ids2.is_empty():
					ids2 = _cheapest_sacrifice_target(view, seat, source_id)
				var cheapest := DEBT_LETHAL_BONUS / 2
				for raw_id2 in ids2:
					var card := LaunchMechanics._find_card_anywhere(view, int(raw_id2))
					cheapest = mini(cheapest, LaunchMechanics.sacrifice_candidate_cost(view, seat, card, source_id))
				penalty += cheapest if not ids2.is_empty() else 8
			"discard":
				var ids3 := LaunchMechanics._payment_instance_ids(
					LaunchMechanics._payment_value_for_type(payment, "discard")
				)
				if ids3.is_empty():
					ids3 = _cheapest_hand_target(view, seat)
				var cheapest3 := 8
				for raw_id3 in ids3:
					var card3 := LaunchMechanics._find_card_anywhere(view, int(raw_id3))
					if not card3.is_empty():
						cheapest3 = mini(cheapest3, LaunchMechanics.card_keep_value(view, seat, card3))
				penalty += cheapest3
			"exile":
				var ids4 := LaunchMechanics._payment_instance_ids(
					LaunchMechanics._payment_value_for_type(payment, "exile")
				)
				var cheapest4 := 8
				for raw_id4 in ids4:
					var card4 := LaunchMechanics._find_card_anywhere(view, int(raw_id4))
					if not card4.is_empty():
						cheapest4 = mini(cheapest4, LaunchMechanics._card_value(card4) + 2)
				penalty += cheapest4
			"lose_life":
				var amount := maxi(0, int(comp.get("amount", 0)))
				var life := maxi(0, int(own.get("life", 0)))
				if life > 0 and amount >= life:
					penalty += DEBT_LETHAL_BONUS
				elif life <= amount + 4:
					penalty += amount * 14 + 20
				else:
					penalty += amount * LaunchMechanics.LIFE_WEIGHT
			"spend_counter":
				penalty += LaunchMechanics.counter_spend_cost(
					view, seat, str(comp.get("counter", "")), int(comp.get("amount", 0))
				)
			"remove_counter":
				penalty += maxi(0, int(comp.get("amount", 0))) * LaunchMechanics.COUNTER_PLUS_VALUE
	return penalty


static func may_cost_penalty(
	view: Dictionary, seat: int, cost: Variant, source_card: Dictionary = {}, context: Dictionary = {}
) -> int:
	return _cost_penalty_from_components(view, seat, cost, {}, source_card, context)


static func cost_raw_penalty(
	view: Dictionary,
	seat: int,
	cost_raw: Variant,
	payment: Variant = {},
	source_card: Dictionary = {},
	context: Dictionary = {}
) -> int:
	return _cost_penalty_from_components(view, seat, cost_raw, payment, source_card, context)


static func ability_cost_penalty(
	view: Dictionary, seat: int, card: Dictionary, ability: Dictionary, payment: Variant = {}
) -> int:
	var context := {"source_instance_id": int(card.get("instance_id", -1))}
	return _cost_penalty_from_components(
		view, seat, LaunchMechanics._ability_cost_components(ability), payment, card, context
	)


static func _prompt_match_int(text: String, pattern: String) -> int:
	var result := 0
	var match_result := RegEx.create_from_string(pattern).search(text)
	if match_result != null:
		result = int(match_result.get_string(1))
	return result


static func prompt_benefit_score(prompt: String, _source_card: Dictionary = {}) -> int:
	var text := prompt.to_lower()
	var benefit := 0
	var matched := false
	var patterns := [
		["create (\\d+) 1/1 citizen", LaunchMechanics.CITIZEN_TOKEN_VALUE],
		["create (\\d+) 1/1 conscript", LaunchMechanics.CONSCRIPT_TOKEN_VALUE],
		["put (\\d+) \\+1/\\+1 counter", LaunchMechanics.COUNTER_PLUS_VALUE],
		["move up to (\\d+) \\+1/\\+1 counter", 2],
		["gain (\\d+) life", 8],
		["deal (\\d+) damage", 8],
		["draw (\\d+) card", 8],
		["gain (\\d+) command", 5],
		["gain (\\d+) leverage", 6],
	]
	for raw in patterns:
		var entry: Array = raw
		var count := _prompt_match_int(text, str(entry[0]))
		if count > 0:
			benefit += count * int(entry[1])
			matched = true
	if text.find("pin") >= 0:
		benefit += 10
		matched = true
	if text.find("sacrifice") >= 0 and not matched:
		benefit += 2
	if not matched:
		benefit = 10
	if text.find("lose") >= 0 and text.find("life") >= 0 and benefit > 0:
		benefit -= 4
	return benefit


static func _source_card_from_decision(view: Dictionary, decision: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var context := _as_dict(decision.get("context", {}))
	var source_id := int(context.get("source_instance_id", -1))
	if source_id < 0:
		source_id = int(_as_dict(decision.get("source", {})).get("instance_id", -1))
	if source_id >= 0:
		result = LaunchMechanics._find_card_anywhere(view, source_id)
	return result


static func pay_cost_net_score(view: Dictionary, seat: int, decision: Dictionary, response: Dictionary) -> int:
	var source_card := _source_card_from_decision(view, decision)
	var benefit := prompt_benefit_score(str(decision.get("prompt", "")), source_card)
	var cost_raw = decision.get("cost", {})
	var context := _as_dict(decision.get("context", {}))
	var penalty := 0
	var payment_options := _as_array(decision.get("payment_options", []))
	if not payment_options.is_empty() and not response.has("payment"):
		penalty = DEBT_LETHAL_BONUS
		for raw_option in payment_options:
			var p := _cost_penalty_from_components(view, seat, cost_raw, raw_option, source_card, context)
			penalty = mini(penalty, p)
	else:
		penalty = _cost_penalty_from_components(view, seat, cost_raw, response.get("payment", {}), source_card, context)
	return benefit - penalty


static func _confirm_should_decline(view: Dictionary, seat: int, decision: Dictionary) -> bool:
	var result := false
	var prompt := str(decision.get("prompt", "")).to_lower()
	if prompt.find("move up to") >= 0 and prompt.find("+1/+1") >= 0:
		var context := _as_dict(decision.get("context", {}))
		var source_id := int(context.get("source_instance_id", -1))
		if source_id < 0:
			source_id = int(_as_dict(decision.get("source", {})).get("instance_id", -1))
		var own := LaunchMechanics._player_for_seat(view, seat)
		var any_counters := false
		for raw in LaunchMechanics._zone_cards(own, "battlefield"):
			if LaunchMechanics._card_counter(_as_dict(raw)) > 0:
				any_counters = true
				break
		if not any_counters:
			result = true
		elif source_id >= 0:
			var others := 0
			for raw2 in LaunchMechanics._zone_cards(own, "battlefield"):
				var card := _as_dict(raw2)
				if str(card.get("kind", "")) in ["unit", "leader"] and int(card.get("instance_id", -1)) != source_id:
					others += 1
			result = others <= 0
	return result


static func decision_prefers_low(decision: Dictionary) -> bool:
	var result := false
	if str(decision.get("kind", "")) == "choose_cards":
		var objective := str(decision.get("objective", ""))
		if objective == "":
			objective = str(_as_dict(decision.get("context", {})).get("objective", ""))
		result = objective in ["discard", "worst", "lowest", "sacrifice"]
	return result


static func _option_card_value(view: Dictionary, seat: int, option: Dictionary, decision: Dictionary) -> int:
	var instance_id := int(option.get("instance_id", _as_dict(option.get("target", {})).get("instance_id", -1)))
	var card := LaunchMechanics._find_card_anywhere(view, instance_id)
	var objective := str(decision.get("objective", ""))
	if objective == "":
		objective = str(_as_dict(decision.get("context", {})).get("objective", ""))
	var result := 4
	if objective == "refit":
		var context := _as_dict(decision.get("context", {}))
		var source_id := int(context.get("source_instance_id", -1))
		if source_id < 0:
			source_id = int(_as_dict(decision.get("source", {})).get("instance_id", -1))
		result = LaunchMechanics.refit_choice_score(view, seat, source_id, card, str(decision.get("prompt", "")))
	elif card.is_empty():
		var kind := str(option.get("kind", ""))
		if kind == "unit":
			result = 8
		elif kind == "infrastructure":
			result = 7
		elif kind == "leader":
			result = 12
	elif objective in ["discard", "worst", "lowest", "sacrifice"]:
		result = LaunchMechanics.card_keep_value(view, seat, card)
	else:
		var owner := int(card.get("controller_seat", card.get("owner_seat", -1)))
		result = LaunchMechanics.card_keep_value(view, seat, card)
		if owner >= 0 and LaunchMechanics._is_opponent(view, seat, owner):
			if objective not in ["friendly", "ally", "buff", "self"]:
				result = -result
	return result


static func _target_score_launch(view: Dictionary, seat: int, target: Dictionary, decision: Dictionary) -> int:
	var context := _as_dict(decision.get("context", {}))
	var objective := str(decision.get("objective", ""))
	if objective == "":
		objective = str(context.get("objective", ""))
	var effect_op := str(context.get("effect_op", ""))
	var counter_id := str(context.get("counter", ""))
	var status_id := str(context.get("status", ""))
	var target_scope := str(context.get("target_scope", ""))
	var result := 0
	if target.has("seat"):
		result = _player_target_score(view, seat, int(target.get("seat", -1)), effect_op, counter_id, objective)
	elif target.has("instance_id"):
		var card := LaunchMechanics._find_card_anywhere(view, int(target.get("instance_id", -1)))
		if not card.is_empty():
			var owner := int(card.get("controller_seat", card.get("owner_seat", -1)))
			var enemy := LaunchMechanics._is_opponent(view, seat, owner)
			var value := LaunchMechanics._card_value(card)
			if effect_op == "add_status" and status_id == "pinned":
				var kind := str(card.get("kind", ""))
				var pinned := (
					bool(card.get("pinned", false)) or bool(_as_dict(card.get("statuses", {})).get("pinned", false))
				)
				if pinned or kind not in ["unit", "leader"]:
					result = 0
				else:
					result = LaunchMechanics.PIN_BASE_WEIGHT + value + (4 if kind == "leader" else 0)
					if bool(card.get("ready", false)) and not bool(card.get("committed", false)):
						result += LaunchMechanics.PIN_READY_BONUS
					if not enemy:
						result = -result
			elif effect_op == "add_counter" and counter_id == "+1/+1":
				result = LaunchMechanics.COUNTER_PLUS_VALUE * 2 + value
				if not enemy:
					result = -result
			elif effect_op == "modify_stats":
				var delta := int(context.get("power", 0)) + int(context.get("toughness", 0))
				var magnitude := (absi(delta) * 10 + value * 2) if delta != 0 else value
				var good := delta < 0 if enemy else delta > 0
				result = magnitude if good else -magnitude
			elif (
				effect_op in ["destroy_permanent", "deal_damage", "sacrifice", "return_to_hand", "exile", "add_status"]
			):
				result = (50 + value) if enemy else -(30 + value)
			elif objective in ["friendly", "ally", "buff", "self"] or target_scope in ["self", "friendly_unit"]:
				result = value if not enemy else -value
			elif objective in ["discard", "worst", "lowest", "sacrifice"]:
				result = -value
			else:
				result = (50 + value) if enemy else -(30 + value)
	return result


static func _player_target_score(
	view: Dictionary, seat: int, target_seat: int, effect_op: String, counter_id: String, objective: String
) -> int:
	var result := 0
	match effect_op:
		"add_counter":
			result = LaunchEffects._add_counter_player_score(view, seat, target_seat, counter_id, 1)
		"remove_counter":
			result = LaunchEffects._remove_counter_player_score(view, seat, target_seat, counter_id, 1)
		"lose_life":
			result = LaunchEffects._damage_life_score(view, seat, target_seat, 1)
		"gain_life":
			result = LaunchEffects.score_gain_life(view, seat, {"amount": 1}, {"seat": target_seat})
		"deal_damage":
			result = LaunchEffects.score_damage_player(view, seat, 1, target_seat)
		"discard_random":
			result = 12 if LaunchMechanics._is_opponent(view, seat, target_seat) else -20
	if result == 0 or effect_op == "":
		if objective in ["friendly", "ally", "self"]:
			result = (
				1000
				if target_seat == seat
				else (200 if not LaunchMechanics._is_opponent(view, seat, target_seat) else -500)
			)
		else:
			var player := LaunchMechanics._player_for_seat(view, target_seat)
			var life := maxi(0, int(player.get("life", 0)))
			if LaunchMechanics._is_opponent(view, seat, target_seat):
				result = 100 - mini(90, life) + LaunchMechanics.ward_for_seat(view, target_seat) * 2
			else:
				result = -80
	return result


static func _find_option_by_instance(options: Array, instance_id: int) -> Dictionary:
	var result: Dictionary = {}
	for raw in options:
		if raw is Dictionary and int((raw as Dictionary).get("instance_id", -1)) == instance_id:
			result = raw
			break
	return result


static func deck_effect_score(view: Dictionary, effect: Dictionary) -> int:
	var op := str(effect.get("op", ""))
	var own := _as_dict(view.get("you", {}))
	var zones := _as_dict(own.get("zones", {}))
	var deck_count := int(_as_dict(zones.get("deck", {})).get("count", 0))
	var result := 0
	if deck_count > 0:
		if op == "look_top_select":
			var look_count := maxi(0, int(effect.get("count", 1)))
			var take_count := maxi(0, int(effect.get("take", 1)))
			if look_count > 0 and take_count > 0:
				var actual_look: int = mini(look_count, deck_count)
				var actual_take: int = mini(take_count, actual_look)
				result = actual_take * 8 + mini(actual_look, 4) * 2
		elif op == "search_deck":
			var take_count2 := maxi(0, int(effect.get("take", 1)))
			if take_count2 > 0:
				result = 8 + mini(take_count2, mini(2, deck_count)) * 8
		elif op == "mill_cards":
			var mill_count := maxi(0, int(effect.get("count", 1)))
			if mill_count > 0:
				result = -5000 if deck_count <= mill_count else -mill_count * 3
	return result


## Generic deterministic value for an owner-private deck option. Only option
## metadata from the owner-projected decision is read (never full state/deck).
static func deck_option_value(option: Dictionary) -> int:
	var kind := str(option.get("kind", ""))
	match kind:
		"unit":
			return 8
		"infrastructure":
			return 7
		"leader":
			return 12
		"directive":
			return 5
		"operation":
			return 5
	return 4


static func decision_response_score(
	view: Dictionary, seat: int, decision: Dictionary, response: Dictionary, bot_options: Dictionary = {}
) -> int:
	var kind := str(decision.get("kind", ""))
	var options := _as_array(decision.get("options", []))
	var result := 0
	if kind == "choose_cards":
		for raw_id in _as_array(response.get("instance_ids", [])):
			var option := _find_option_by_instance(options, int(raw_id))
			if option.is_empty():
				option = {"instance_id": int(raw_id)}
			result += _option_card_value(view, seat, option, decision)
	elif kind == "hidden_zone_search":
		for raw_id2 in _as_array(response.get("instance_ids", [])):
			var deck_option := _find_option_by_instance(options, int(raw_id2))
			if not deck_option.is_empty():
				result += deck_option_value(deck_option)
	elif kind == "choose_mode":
		var option_id := str(response.get("option_id", ""))
		result = -int(response.get("mode", 0))
		for i in range(options.size()):
			if options[i] is Dictionary and str((options[i] as Dictionary).get("option_id", "")) == option_id:
				result = options.size() - i
				break
	elif kind == "choose_targets":
		for raw_target in _as_array(response.get("targets", [])):
			if raw_target is Dictionary:
				result += _target_score_launch(view, seat, raw_target, decision)
	elif kind == "confirm":
		result = 0 if not bool(response.get("accepted", false)) else -5
		if bool(response.get("accepted", false)) and not _confirm_should_decline(view, seat, decision):
			result = 20
	elif kind == "pay_cost":
		var pay_policy := str(bot_options.get("optional_pay", "default"))
		var paying := bool(response.get("pay", false))
		if pay_policy == "always":
			result = pay_cost_net_score(view, seat, decision, response) if paying else -100000
		elif pay_policy == "never":
			result = -100000 if paying else 0
		elif paying:
			result = pay_cost_net_score(view, seat, decision, response)
	elif kind == "order_items":
		var order := _as_array(response.get("order", []))
		for i in range(order.size()):
			if (order[i] is int or order[i] is float) and int(order[i]) == i:
				result += 10
			elif i < options.size() and options[i] is Dictionary:
				if str((options[i] as Dictionary).get("option_id", "")) == str(order[i]):
					result += 10
	return result
