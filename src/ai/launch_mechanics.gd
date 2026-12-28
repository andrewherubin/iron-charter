class_name LaunchMechanics
extends RefCounted
## RESET-18 PlayerView-only deterministic scoring helpers for the launch
## vocabulary: Debt, Ward, Command/Leverage, Exert, Pin, tokens, Assemble,
## Refit, Buyout, and keyword card value. Reads only public view dictionaries.

const DEBT_CAP := 3
const COMMAND_CAP := 5
const LEVERAGE_CAP := 6
const LIFE_WEIGHT := 8
const DEBT_PAID_POINT_VALUE := 6
const DEBT_UNPAID_POINT_VALUE := 12
const DEBT_LETHAL_BONUS := 6000
const WARD_POINT_VALUE := 7
const WARD_EXCESS_VALUE := 2
const CITIZEN_TOKEN_VALUE := 14
const CONSCRIPT_TOKEN_VALUE := 10
const COUNTER_PLUS_VALUE := 7
const PIN_BASE_WEIGHT := 12
const PIN_READY_BONUS := 8

const LAUNCH_KEYWORDS: Array[String] = [
	"muster",
	"assess",
	"warrant",
	"command",
	"vigil",
	"breakthrough",
	"mobilize",
	"assemble",
	"refit",
	"collect",
	"buyout",
	"extort",
	"fallback",
]

const OPPONENT_SCOPES: Array[String] = [
	"any_opponent",
	"defending_player",
	"target_opponent",
	"specific_opponent",
	"attacking_player",
	"each_opponent",
]


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


static func _player_for_seat(view: Dictionary, seat: int) -> Dictionary:
	for raw in _as_array(view.get("players", [])):
		if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) == seat:
			return raw
	var you := _as_dict(view.get("you", {}))
	return you if int(you.get("seat", -1)) == seat else {}


static func _is_opponent(view: Dictionary, seat: int, other_seat: int) -> bool:
	var result := false
	if other_seat != seat and other_seat >= 0:
		var player := _player_for_seat(view, seat)
		var other := _player_for_seat(view, other_seat)
		if not player.is_empty() and not other.is_empty() and int(other.get("status", 0)) == 0:
			var team_a := str(player.get("team", ""))
			result = team_a == "" or team_a != str(other.get("team", ""))
	return result


static func _zone_cards(player: Dictionary, zone_name: String) -> Array:
	return _as_array(_as_dict(_as_dict(player.get("zones", {})).get(zone_name, {})).get("cards", []))


static func _find_card_anywhere(view: Dictionary, instance_id: int) -> Dictionary:
	var result: Dictionary = {}
	if instance_id >= 0:
		for raw in _as_array(view.get("players", [])):
			var found := _find_in_player(_as_dict(raw), instance_id)
			if not found.is_empty():
				result = found
				break
		if result.is_empty():
			result = _find_in_player(_as_dict(view.get("you", {})), instance_id)
	return result


static func _find_in_player(player: Dictionary, instance_id: int) -> Dictionary:
	var result: Dictionary = {}
	for zone_name in ["battlefield", "processing_zone", "graveyard", "exile", "leader_zone", "hand"]:
		for raw in _zone_cards(player, zone_name):
			if raw is Dictionary and int((raw as Dictionary).get("instance_id", -1)) == instance_id:
				result = raw
				break
		if not result.is_empty():
			break
	return result


static func _is_token_card(card: Dictionary) -> bool:
	return bool(card.get("is_token", false)) or str(card.get("card_id", "")).ends_with("_token")


static func _card_value(card: Dictionary) -> int:
	var value := 0
	if not card.is_empty():
		value = maxi(0, int(card.get("power", 0))) * 3 + maxi(0, int(card.get("toughness", 0))) * 2
		var kind := str(card.get("kind", ""))
		if kind == "leader":
			value += 5
		elif kind == "infrastructure":
			value = maxi(value, 6)
		value = maxi(value, 1)
	return value


static func _card_counter(card: Dictionary, counter_id: String = "+1/+1") -> int:
	var result := 0
	var counters = card.get("counters", {})
	if counters is Dictionary:
		result = maxi(0, int((counters as Dictionary).get(counter_id, 0)))
	return result


static func _counter_value(player: Dictionary, counter_id: String) -> int:
	var result := 0
	var counters = player.get("counters", {})
	if counters is Dictionary and (counters as Dictionary).has(counter_id):
		result = maxi(0, int((counters as Dictionary).get(counter_id, 0)))
	elif player.has(counter_id):
		result = maxi(0, int(player.get(counter_id, 0)))
	return result


static func _primary_capacity(player: Dictionary) -> int:
	var primary := str(player.get("primary_faction", ""))
	var resources := _as_dict(player.get("resources", {}))
	var cap := 0
	if primary != "" and resources.get(primary, null) is Dictionary:
		cap = maxi(0, int((resources[primary] as Dictionary).get("capacity", 0)))
	if cap <= 0:
		cap = 1
	var proj := _as_dict(player.get("debt_projection", {}))
	var debt := _counter_value(player, "debt")
	if int(proj.get("payment", 0)) > mini(debt, cap):
		cap += 1
	return cap


static func ward_for_seat(view: Dictionary, seat: int) -> int:
	return _counter_value(_player_for_seat(view, seat), "ward")


static func _incoming_power_against(view: Dictionary, target_seat: int) -> int:
	var total := 0
	for raw in _as_array(view.get("players", [])):
		var other := _as_dict(raw)
		var other_seat := int(other.get("seat", -1))
		if _is_opponent(view, target_seat, other_seat):
			for raw_card in _zone_cards(other, "battlefield"):
				var card := _as_dict(raw_card)
				if str(card.get("kind", "")) in ["unit", "leader"]:
					total += maxi(0, int(card.get("power", 0)))
	return total


static func effective_life_pool(view: Dictionary, seat: int) -> int:
	var player := _player_for_seat(view, seat)
	return maxi(0, int(player.get("life", 0))) + ward_for_seat(view, seat)


static func damage_after_ward(view: Dictionary, target_seat: int, amount: int) -> Dictionary:
	var player := _player_for_seat(view, target_seat)
	var life := maxi(0, int(player.get("life", 0)))
	var ward := _counter_value(player, "ward")
	var damage := maxi(0, amount)
	var absorbed := mini(damage, ward)
	var life_damage := damage - absorbed
	return {
		"absorbed": absorbed,
		"life_damage": life_damage,
		"lethal": damage > 0 and life > 0 and life_damage >= life,
		"life_after": maxi(0, life - life_damage),
	}


static func debt_add_score(view: Dictionary, actor_seat: int, target_seat: int, amount: int) -> int:
	var score := 0
	var target := _player_for_seat(view, target_seat)
	if amount > 0 and not target.is_empty() and int(target.get("status", 0)) == 0:
		var current := _counter_value(target, "debt")
		var gain := mini(amount, maxi(0, DEBT_CAP - current))
		if gain > 0:
			var cap := _primary_capacity(target)
			var old_paid := mini(current, cap)
			var new_total := current + gain
			var new_paid := mini(new_total, cap)
			var old_unpaid := maxi(0, current - old_paid)
			var new_unpaid := maxi(0, new_total - new_paid)
			var life := maxi(0, int(target.get("life", 0)))
			score = (new_paid - old_paid) * DEBT_PAID_POINT_VALUE
			score += (new_unpaid - old_unpaid) * DEBT_UNPAID_POINT_VALUE
			if life > 0 and new_unpaid >= life:
				score += DEBT_LETHAL_BONUS if old_unpaid < life else DEBT_LETHAL_BONUS / 4
			var friendly := target_seat == actor_seat or not _is_opponent(view, actor_seat, target_seat)
			if friendly:
				score = -score
	return score


static func debt_remove_score(view: Dictionary, actor_seat: int, target_seat: int, amount: int) -> int:
	var score := 0
	var target := _player_for_seat(view, target_seat)
	if amount > 0 and not target.is_empty():
		var current := _counter_value(target, "debt")
		var removed := mini(amount, current)
		if removed > 0:
			var cap := _primary_capacity(target)
			var old_unpaid := maxi(0, current - cap)
			var new_unpaid := maxi(0, current - removed - cap)
			var unpaid_removed := old_unpaid - new_unpaid
			var paid_removed := removed - unpaid_removed
			var life := maxi(0, int(target.get("life", 0)))
			score = unpaid_removed * DEBT_UNPAID_POINT_VALUE + paid_removed * DEBT_PAID_POINT_VALUE
			if life > 0 and old_unpaid >= life and new_unpaid < life:
				score += DEBT_LETHAL_BONUS
			var friendly := target_seat == actor_seat or not _is_opponent(view, actor_seat, target_seat)
			if not friendly:
				score = -score
	return score


static func ward_score(view: Dictionary, actor_seat: int, target_seat: int, amount: int) -> int:
	var score := 0
	var target := _player_for_seat(view, target_seat)
	if amount > 0 and not target.is_empty():
		var current := _counter_value(target, "ward")
		var life := maxi(0, int(target.get("life", 0)))
		var incoming := _incoming_power_against(view, target_seat)
		var useful_cap := maxi(1, life + incoming)
		var useful := maxi(0, mini(amount, useful_cap - current))
		var excess := maxi(0, amount - useful)
		var per_point := WARD_POINT_VALUE
		if life <= 10:
			per_point = 10
		elif life <= 16:
			per_point = 8
		if incoming >= life and current < incoming - life:
			per_point += 2
		score = useful * per_point + excess * WARD_EXCESS_VALUE
		var friendly := target_seat == actor_seat or not _is_opponent(view, actor_seat, target_seat)
		if not friendly:
			score = -score
	return score


static func _counter_cap(counter_id: String) -> int:
	var result := 0
	if counter_id == "command":
		result = COMMAND_CAP
	elif counter_id == "leverage":
		result = LEVERAGE_CAP
	return result


static func _counter_base_value(counter_id: String) -> int:
	var result := 4
	if counter_id == "command":
		result = 5
	elif counter_id == "leverage":
		result = 6
	return result


static func sink_threshold(view: Dictionary, seat: int, counter_id: String) -> Dictionary:
	var player := _player_for_seat(view, seat)
	var min_cost := 99
	var sinks := 0
	for zone_name in ["hand", "battlefield", "leader_zone"]:
		for raw_card in _zone_cards(player, zone_name):
			var card := _as_dict(raw_card)
			for raw_ability in _as_array(card.get("abilities", [])):
				if raw_ability is Dictionary:
					var raw_cost = _ability_cost_components(_as_dict(raw_ability))
					var found := _spend_counter_amount(raw_cost, counter_id)
					if found > 0:
						sinks += 1
						min_cost = mini(min_cost, found)
	var doctrine := _as_dict(player.get("doctrine", {}))
	for raw_effect in _as_array(doctrine.get("effects", [])):
		if raw_effect is Dictionary:
			var found2 := _spend_counter_amount((raw_effect as Dictionary).get("cost", null), counter_id)
			if found2 > 0:
				sinks += 1
				min_cost = mini(min_cost, found2)
	return {"sinks": sinks, "min_cost": 0 if sinks == 0 else min_cost}


static func _spend_counter_amount(cost: Variant, counter_id: String) -> int:
	var result := 0
	for raw_comp in _normalize_components(cost):
		var comp := _as_dict(raw_comp)
		if str(comp.get("type", "")) == "spend_counter" and str(comp.get("counter", "")) == counter_id:
			result = maxi(0, int(comp.get("amount", 0)))
			break
	return result


static func banked_counter_score(
	view: Dictionary, actor_seat: int, target_seat: int, counter_id: String, amount: int
) -> int:
	var score := 0
	var cap := _counter_cap(counter_id)
	var target := _player_for_seat(view, target_seat)
	if cap > 0 and amount > 0 and not target.is_empty():
		var current := _counter_value(target, counter_id)
		var gained := mini(amount, maxi(0, cap - current))
		if gained > 0:
			var base := _counter_base_value(counter_id)
			var info := sink_threshold(view, target_seat, counter_id)
			var per_point := base if int(info.get("sinks", 0)) > 0 else maxi(2, base - 2)
			score = gained * per_point
			var threshold := int(info.get("min_cost", 0))
			if threshold > 0 and current < threshold and current + gained >= threshold:
				score += 5
			var friendly := target_seat == actor_seat or not _is_opponent(view, actor_seat, target_seat)
			if not friendly:
				score = -score
	return score


static func counter_spend_cost(view: Dictionary, seat: int, counter_id: String, amount: int) -> int:
	var penalty := 0
	if amount > 0:
		var player := _player_for_seat(view, seat)
		var current := _counter_value(player, counter_id)
		var base := _counter_base_value(counter_id)
		penalty = amount * base
		var info := sink_threshold(view, seat, counter_id)
		var threshold := int(info.get("min_cost", 0))
		if threshold > 0 and current >= threshold and current - amount < threshold:
			penalty += 5
		if amount > current:
			penalty += DEBT_LETHAL_BONUS / 2
	return penalty


static func keyword_params(card: Dictionary, keyword_id: String) -> int:
	var best := 0
	for raw_ref in _as_array(card.get("keywords", [])):
		if raw_ref is Dictionary:
			var ref := _as_dict(raw_ref)
			if str(ref.get("id", "")) == keyword_id:
				var params := _as_dict(ref.get("params", {}))
				best = maxi(best, int(params.get("n", ref.get("amount", 1))))
		elif raw_ref is String and str(raw_ref) == keyword_id:
			best = maxi(best, 1)
	for raw_ability in _as_array(card.get("abilities", [])):
		if raw_ability is Dictionary:
			var ability := _as_dict(raw_ability)
			if str(ability.get("keyword_id", "")) == keyword_id:
				var lower := str(ability.get("name", "")).to_lower()
				var suffix := lower.substr(keyword_id.length()).strip_edges()
				best = maxi(best, int(suffix) if suffix.is_valid_int() else 1)
	return best


static func card_keyword_value(_view: Dictionary, _seat: int, card: Dictionary, entering_from_hand: bool = true) -> int:
	var value := 0
	if not card.is_empty():
		for keyword_id in LAUNCH_KEYWORDS:
			var n := keyword_params(card, keyword_id)
			if n <= 0 or (not entering_from_hand and keyword_id in ["muster", "command", "refit", "buyout"]):
				continue
			match keyword_id:
				"muster":
					value += n * 10
				"assess":
					value += n * 7
				"warrant":
					value += 6 + n * 3
				"command":
					value += n * 5
				"vigil":
					value += n * 7
				"breakthrough":
					value += n * 6 + 3
				"mobilize":
					value += n * 4
				"assemble":
					value += n * 7
				"refit":
					value += n * 4
				"collect":
					value += n * 5
				"buyout":
					value += n * 4
				"extort":
					value += n * 5
				"fallback":
					value += n * 6
	return value


static func process_bonus(view: Dictionary, seat: int) -> int:
	var player := _player_for_seat(view, seat)
	var total := 0
	for raw_card in _zone_cards(player, "battlefield"):
		var card := _as_dict(raw_card)
		if str(card.get("kind", "")) in ["unit", "leader"]:
			total += keyword_params(card, "mobilize") * 5
	return total


static func exert_opportunity_cost(view: Dictionary, seat: int, instance_id: int) -> int:
	var card := _find_card_anywhere(view, instance_id)
	var attack_value := 0
	var block_value := 0
	var ability_bonus := 2
	if card.is_empty():
		ability_bonus = 8
	else:
		var power := maxi(0, int(card.get("power", 0)))
		var toughness := maxi(0, int(card.get("toughness", 0)))
		var breakthrough := keyword_params(card, "breakthrough")
		attack_value = power * 5 + breakthrough * 4
		if CombatModifiers.breakthrough_amount(card) > 0 and breakthrough <= 0:
			attack_value += 4
		var flags := _as_array(card.get("capability_flags", []))
		if not flags.has("cannot_block"):
			block_value = int(toughness * 1.5)
		if not _as_array(card.get("abilities", [])).is_empty():
			ability_bonus += 2
		var own := _player_for_seat(view, seat)
		if _incoming_power_against(view, seat) >= maxi(1, int(own.get("life", 0))):
			block_value += toughness
	return maxi(1, attack_value + block_value + ability_bonus)


static func card_keep_value(view: Dictionary, seat: int, card: Dictionary) -> int:
	var value := 4
	if not card.is_empty():
		value = _card_value(card) + card_keyword_value(view, seat, card, true)
		if _is_token_card(card):
			value = maxi(1, value - 6)
	return value


static func sacrifice_candidate_cost(_view: Dictionary, _seat: int, card: Dictionary, source_id: int = -1) -> int:
	var cost := DEBT_LETHAL_BONUS / 2
	if not card.is_empty() and int(card.get("instance_id", -1)) != source_id:
		if _is_token_card(card):
			cost = 4
		else:
			cost = _card_value(card) + (2 if not _as_array(card.get("abilities", [])).is_empty() else 0)
			if str(card.get("kind", "")) == "leader":
				cost += 8
			if not bool(card.get("ready", false)) or bool(card.get("committed", false)):
				cost -= 1
			if bool(card.get("summoning_sick", false)):
				cost -= 1
			cost = maxi(1, cost)
	return cost


static func token_creation_score(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var count := maxi(0, int(effect.get("count", 1)))
	var per_token := 0
	if count > 0:
		var token_id := str(effect.get("token", "citizen_token"))
		per_token = CITIZEN_TOKEN_VALUE
		var own := _player_for_seat(view, seat)
		var own_units := 0
		for raw in _zone_cards(own, "battlefield"):
			if str(_as_dict(raw).get("kind", "")) in ["unit", "leader"]:
				own_units += 1
		if own_units <= 1 or maxi(0, int(own.get("life", 0))) <= 10:
			per_token += 2
		if token_id == "conscript_token" or token_id.find("conscript") >= 0:
			per_token = CONSCRIPT_TOKEN_VALUE
			var blockers := 0
			var lowest := 99
			for raw_player in _as_array(view.get("players", [])):
				var other := _as_dict(raw_player)
				var other_seat := int(other.get("seat", -1))
				if not _is_opponent(view, seat, other_seat):
					continue
				lowest = mini(lowest, maxi(0, int(other.get("life", 0))))
				for raw_card in _zone_cards(other, "battlefield"):
					var card := _as_dict(raw_card)
					if str(card.get("kind", "")) not in ["unit", "leader"]:
						continue
					var pinned := (
						bool(card.get("pinned", false)) or bool(_as_dict(card.get("statuses", {})).get("pinned", false))
					)
					var flags := _as_array(card.get("capability_flags", []))
					if bool(card.get("ready", false)) and not bool(card.get("committed", false)):
						if not pinned and not flags.has("cannot_block"):
							blockers += 1
			if blockers > 0:
				per_token = maxi(4, per_token - 3)
			elif lowest <= 3:
				per_token += 3
	return count * per_token


static func refit_choice_score(
	view: Dictionary, _seat: int, source_id: int, option_card: Dictionary, prompt: String = ""
) -> int:
	var score := 0
	if not option_card.is_empty():
		var source_card := _find_card_anywhere(view, source_id)
		var source_counters := _card_counter(source_card)
		var option_counters := _card_counter(option_card)
		if source_counters > 0 or option_counters > 0:
			var max_n := 1
			var match_result := RegEx.create_from_string("up to (\\d+)").search(prompt)
			if match_result != null:
				max_n = maxi(1, int(match_result.get_string(1)))
			var moved := mini(max_n, option_counters if source_counters <= 0 else source_counters)
			if moved > 0:
				score = moved * 4
				if keyword_params(source_card, "breakthrough") > 0 or keyword_params(source_card, "collect") > 0:
					score += moved
				if _is_token_card(option_card):
					score += 2
				if bool(option_card.get("summoning_sick", false)):
					score += 1
	return score


static func _ability_cost_components(ability: Dictionary) -> Variant:
	var raw_components = ability.get("cost_components", null)
	if raw_components is Array and not (raw_components as Array).is_empty():
		return raw_components
	return ability.get("cost", {})


static func _normalize_components(cost: Variant) -> Array:
	var result: Array = []
	if cost is Array:
		result = cost
	elif cost is Dictionary:
		var cost_dict: Dictionary = cost
		if not cost_dict.is_empty():
			if cost_dict.has("type") or cost_dict.has("component"):
				var normalized: Dictionary = cost_dict.duplicate(true)
				var comp_type := str(normalized.get("type", normalized.get("component", "")))
				if comp_type == "exert":
					normalized["type"] = "commit"
				elif comp_type == "scrap":
					normalized["type"] = "sacrifice"
				result = [normalized]
			else:
				var generic := int(cost_dict.get("generic", 0))
				var pips := _as_dict(cost_dict.get("pips", {}))
				var pip_total := 0
				for key in pips.keys():
					pip_total += maxi(0, int(pips[key]))
				if generic + pip_total > 0:
					result = [{"type": "resources", "generic": generic, "pips": pips}]
	return result


static func _payment_value_for_type(payment: Variant, comp_type: String) -> Variant:
	var result: Variant = null
	if payment is Dictionary:
		var pay_dict: Dictionary = payment
		if pay_dict.has(comp_type):
			result = pay_dict[comp_type]
		elif comp_type == "resources" and not pay_dict.has("resources"):
			result = pay_dict
	elif payment is Array:
		for item in payment as Array:
			if item is Dictionary and (item as Dictionary).has(comp_type):
				result = (item as Dictionary)[comp_type]
				break
	return result


static func _payment_instance_ids(raw_value: Variant) -> Array:
	var ids: Array = []
	if raw_value is int or raw_value is float:
		ids.append(int(raw_value))
	elif raw_value is String and str(raw_value).is_valid_int():
		ids.append(int(str(raw_value)))
	elif raw_value is Dictionary:
		var raw_dict: Dictionary = raw_value
		for key in ["instance_id", "target_instance_id", "card_instance_id"]:
			if raw_dict.has(key) and (raw_dict[key] is int or raw_dict[key] is float):
				ids.append(int(raw_dict[key]))
				break
	elif raw_value is Array:
		for item in raw_value as Array:
			ids.append_array(_payment_instance_ids(item))
	return ids
