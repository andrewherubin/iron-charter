class_name LaunchEffects
extends RefCounted
## RESET-18 launch-vocabulary effect scoring (player counters, Debt/Ward,
## lose_life/gain_life, tokens, Refit/Pin, player damage). PlayerView-only.

const DEBT_LETHAL_BONUS := LaunchMechanics.DEBT_LETHAL_BONUS


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


static func _resolve_player_seat(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var result := seat
	if target.has("seat"):
		result = int(target.get("seat", -1))
	else:
		var scope := str(_as_dict(effect.get("target", {})).get("scope", ""))
		if scope in LaunchMechanics.OPPONENT_SCOPES:
			result = _best_opponent_seat(view, seat)
		elif scope in ["self", "friendly_unit", "friendly_leader", "teammate"]:
			result = seat
	return result


static func _best_opponent_seat(view: Dictionary, actor_seat: int) -> int:
	var best_seat := -1
	var best_life := 9999
	for raw in _as_array(view.get("players", [])):
		var other := _as_dict(raw)
		var other_seat := int(other.get("seat", -1))
		if LaunchMechanics._is_opponent(view, actor_seat, other_seat):
			var life := maxi(0, int(other.get("life", 0)))
			if best_seat < 0 or life < best_life or (life == best_life and other_seat < best_seat):
				best_seat = other_seat
				best_life = life
	return best_seat


static func _add_counter_player_score(
	view: Dictionary, seat: int, target_seat: int, counter_id: String, amount: int
) -> int:
	var result := 0
	if amount > 0:
		match counter_id:
			"debt":
				result = LaunchMechanics.debt_add_score(view, seat, target_seat, amount)
			"ward":
				result = LaunchMechanics.ward_score(view, seat, target_seat, amount)
			"command", "leverage":
				result = LaunchMechanics.banked_counter_score(view, seat, target_seat, counter_id, amount)
	return result


static func _remove_counter_player_score(
	view: Dictionary, seat: int, target_seat: int, counter_id: String, amount: int
) -> int:
	var result := 0
	if amount > 0:
		match counter_id:
			"debt":
				result = LaunchMechanics.debt_remove_score(view, seat, target_seat, amount)
			"ward":
				result = -LaunchMechanics.ward_score(view, seat, target_seat, amount)
			"command", "leverage":
				var friendly := target_seat == seat or not LaunchMechanics._is_opponent(view, seat, target_seat)
				var value := LaunchMechanics.counter_spend_cost(view, target_seat, counter_id, amount)
				result = -value if friendly else value
	return result


static func score_add_counter(
	view: Dictionary, seat: int, effect: Dictionary, target: Dictionary, source_card: Dictionary = {}
) -> int:
	var counter_id := str(effect.get("counter", ""))
	var amount := maxi(0, int(effect.get("amount", effect.get("count", 1))))
	var score := 0
	if amount > 0:
		if counter_id == "+1/+1":
			score = _score_plus_one_counter(view, seat, effect, target, source_card, amount)
		elif counter_id in ["debt", "ward", "command", "leverage"]:
			var target_seat := _resolve_player_seat(view, seat, effect, target)
			score = _add_counter_player_score(view, seat, target_seat, counter_id, amount)
		else:
			score = amount * 3
	return score


static func _score_plus_one_counter(
	view: Dictionary, seat: int, effect: Dictionary, target: Dictionary, source_card: Dictionary, amount: int
) -> int:
	var score := amount * LaunchMechanics.COUNTER_PLUS_VALUE
	var card := LaunchMechanics._find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty():
		var scope := str(_as_dict(effect.get("target", {})).get("scope", "self"))
		if scope in LaunchMechanics.OPPONENT_SCOPES or scope in ["opposing_unit", "any_unit"]:
			score = -score
		elif not source_card.is_empty():
			card = source_card
	if not card.is_empty():
		var owner := int(card.get("controller_seat", card.get("owner_seat", -1)))
		var enemy := LaunchMechanics._is_opponent(view, seat, owner)
		if LaunchMechanics.keyword_params(card, "breakthrough") > 0:
			score += amount * 2
		if LaunchMechanics.keyword_params(card, "collect") > 0:
			score += amount * 2
		if LaunchMechanics.keyword_params(card, "vigil") > 0:
			score += amount
		if LaunchMechanics._is_token_card(card):
			score = maxi(1, score - 1)
		if enemy:
			score = -score
	return score


static func score_remove_counter(
	view: Dictionary, seat: int, effect: Dictionary, target: Dictionary, source_card: Dictionary = {}
) -> int:
	var counter_id := str(effect.get("counter", ""))
	var amount := maxi(0, int(effect.get("amount", effect.get("count", 1))))
	var score := 0
	if amount > 0:
		if counter_id in ["debt", "ward", "command", "leverage"]:
			var target_seat := _resolve_player_seat(view, seat, effect, target)
			score = _remove_counter_player_score(view, seat, target_seat, counter_id, amount)
		elif counter_id == "+1/+1":
			var card := LaunchMechanics._find_card_anywhere(view, int(target.get("instance_id", -1)))
			if card.is_empty():
				card = source_card
			if card.is_empty():
				score = -amount * 5
			else:
				var owner := int(card.get("controller_seat", card.get("owner_seat", -1)))
				var enemy := LaunchMechanics._is_opponent(view, seat, owner)
				score = amount * 6 if enemy else -amount * 6
		else:
			score = -amount * 2
	return score


static func score_move_counter(
	view: Dictionary, seat: int, effect: Dictionary, _target: Dictionary, source_card: Dictionary = {}
) -> int:
	var amount := maxi(0, int(effect.get("amount", 1)))
	var score := 0
	if amount > 0:
		var own := LaunchMechanics._player_for_seat(view, seat)
		var friendly_units := 0
		var total_counters := 0
		for raw in LaunchMechanics._zone_cards(own, "battlefield"):
			var card := _as_dict(raw)
			if str(card.get("kind", "")) in ["unit", "leader"]:
				friendly_units += 1
				total_counters += LaunchMechanics._card_counter(card)
		if friendly_units >= 2 and total_counters > 0:
			score = mini(amount, total_counters) * 3
		elif not source_card.is_empty() and LaunchMechanics._card_counter(source_card) > 0 and friendly_units >= 2:
			score = mini(amount, LaunchMechanics._card_counter(source_card)) * 3
	return score


static func score_add_status(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var score := 0
	var status_id := str(effect.get("status", effect.get("status_id", "pinned")))
	if status_id == "pinned":
		var card := LaunchMechanics._find_card_anywhere(view, int(target.get("instance_id", -1)))
		if card.is_empty():
			score = 8
		else:
			var kind := str(card.get("kind", ""))
			var pinned := (
				bool(card.get("pinned", false)) or bool(_as_dict(card.get("statuses", {})).get("pinned", false))
			)
			if not pinned and kind in ["unit", "leader"]:
				score = LaunchMechanics.PIN_BASE_WEIGHT + LaunchMechanics._card_value(card)
				if kind == "leader":
					score += 4
				if bool(card.get("ready", false)) and not bool(card.get("committed", false)):
					score += LaunchMechanics.PIN_READY_BONUS
				if bool(card.get("summoning_sick", false)):
					score -= 2
				if not LaunchMechanics._is_opponent(view, seat, int(card.get("controller_seat", -1))):
					score = -score
	return score


static func _damage_life_score(view: Dictionary, actor_seat: int, target_seat: int, amount: int) -> int:
	var score := 0
	if amount > 0 and target_seat >= 0:
		var target := LaunchMechanics._player_for_seat(view, target_seat)
		var life := maxi(0, int(target.get("life", 0)))
		if LaunchMechanics._is_opponent(view, actor_seat, target_seat):
			score = amount * LaunchMechanics.LIFE_WEIGHT + maxi(0, 24 - life)
			if life > 0 and amount >= life:
				score += DEBT_LETHAL_BONUS
		elif life > 0 and amount >= life:
			score = -DEBT_LETHAL_BONUS
		else:
			score = -amount * LaunchMechanics.LIFE_WEIGHT
	return score


static func score_lose_life(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var target_seat := seat
	if target.has("seat"):
		target_seat = int(target.get("seat", -1))
	else:
		var spec := _as_dict(effect.get("target", null))
		if not spec.is_empty():
			var scope := str(spec.get("scope", ""))
			if scope in LaunchMechanics.OPPONENT_SCOPES or scope == "any_player":
				target_seat = _best_opponent_seat(view, seat)
	return _damage_life_score(view, seat, target_seat, amount)


static func score_gain_life(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var score := 0
	if amount > 0:
		var target_seat := seat
		if target.has("seat"):
			target_seat = int(target.get("seat", -1))
		elif effect.get("target", null) is Dictionary:
			var scope := str((effect.get("target", {}) as Dictionary).get("scope", "self"))
			if scope in LaunchMechanics.OPPONENT_SCOPES:
				target_seat = _best_opponent_seat(view, seat)
		var target_player := LaunchMechanics._player_for_seat(view, target_seat)
		var life := maxi(0, int(target_player.get("life", 0)))
		score = amount * (12 if life <= 10 else 8)
		if LaunchMechanics._is_opponent(view, seat, target_seat):
			score = -score
	return score


static func score_damage_player(view: Dictionary, seat: int, amount: int, target_seat: int) -> int:
	var score := 0
	if amount > 0 and target_seat >= 0:
		var target := LaunchMechanics._player_for_seat(view, target_seat)
		if not target.is_empty():
			var info := LaunchMechanics.damage_after_ward(view, target_seat, amount)
			var absorbed := int(info.get("absorbed", 0))
			var life_damage := int(info.get("life_damage", 0))
			var enemy := LaunchMechanics._is_opponent(view, seat, target_seat)
			var life := maxi(0, int(target.get("life", 0)))
			if enemy:
				score = life_damage * LaunchMechanics.LIFE_WEIGHT + absorbed * 5 + maxi(0, 24 - life)
				if bool(info.get("lethal", false)):
					score += DEBT_LETHAL_BONUS
			elif life > 0 and life_damage >= life:
				score = -DEBT_LETHAL_BONUS
			else:
				score = -(life_damage * LaunchMechanics.LIFE_WEIGHT + absorbed * 4)
	return score


static func score_each_effect(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var op := str(effect.get("op", ""))
	var target_spec := _as_dict(effect.get("target", {}))
	var scope := str(target_spec.get("scope", "any_opponent"))
	var amount := maxi(0, int(effect.get("amount", effect.get("count", 0))))
	var total := 0
	for raw in _as_array(view.get("players", [])):
		var other := _as_dict(raw)
		var other_seat := int(other.get("seat", -1))
		if int(other.get("status", 0)) != 0:
			continue
		var opponent := LaunchMechanics._is_opponent(view, seat, other_seat)
		var include := scope == "any_player" or (opponent and scope != "self" and scope != "friendly")
		if scope in ["self", "friendly"]:
			include = other_seat == seat
		if not include:
			continue
		if op == "add_counter":
			total += _add_counter_player_score(view, seat, other_seat, str(effect.get("counter", "")), amount)
		elif op == "remove_counter":
			total += _remove_counter_player_score(view, seat, other_seat, str(effect.get("counter", "")), amount)
		elif op == "lose_life":
			total += _damage_life_score(view, seat, other_seat, amount)
		elif op == "gain_life":
			total += score_gain_life(view, seat, {"amount": amount}, {"seat": other_seat})
		elif op == "deal_damage":
			if opponent or scope == "any_player":
				total += score_damage_player(view, seat, amount, other_seat)
		elif op == "add_status" and str(effect.get("status", "pinned")) == "pinned":
			if opponent:
				for raw_card in LaunchMechanics._zone_cards(other, "battlefield"):
					var card := _as_dict(raw_card)
					var kind := str(card.get("kind", ""))
					if kind in ["unit", "leader"] and not bool(card.get("pinned", false)):
						total += LaunchMechanics.PIN_BASE_WEIGHT + LaunchMechanics.PIN_READY_BONUS
		elif op == "add_debt" and opponent and scope in ["any_opponent", "specific_opponent", "any_player"]:
			total += LaunchMechanics.debt_add_score(view, seat, other_seat, amount)
	return total
