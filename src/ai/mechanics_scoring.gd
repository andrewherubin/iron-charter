class_name MechanicsScoring
extends RefCounted
## PlayerView-only deterministic heuristic scoring for core mechanics
## (Shield, Debt, Pin, recovery, and processed-pile reclaim/movement).

const GameStateScript = preload("res://src/core/state/game_state.gd")

const SHIELD_WEIGHT := 7
const SHIELD_LOW_LIFE_WEIGHT := 10
const DEBT_WEIGHT := 7
const PIN_BASE_WEIGHT := 12
const PIN_READY_BONUS := 8
const RECOVER_WEIGHT := 12


static func breakthrough_amount(card: Dictionary) -> int:
	return CombatModifiers.breakthrough_amount(card)


static func vigil_amount(card: Dictionary) -> int:
	return CombatModifiers.vigil_amount(card)


static func _ordered_blocker_cards(blocker_cards: Array, order: Array = []) -> Array:
	var by_id: Dictionary = {}
	var original_ids: Array = []
	for raw_card in blocker_cards:
		if not (raw_card is Dictionary):
			continue
		var card: Dictionary = raw_card
		var bid := int(card.get("instance_id", -1))
		by_id[bid] = card
		original_ids.append(bid)
	var ordered: Array = []
	if not order.is_empty():
		for raw_id in order:
			var oid := int(raw_id)
			if by_id.has(oid) and not ordered.has(oid):
				ordered.append(by_id[oid])
	for bid2 in original_ids:
		if by_id.has(bid2) and not ordered.has(by_id[bid2]):
			ordered.append(by_id[bid2])
	return ordered


## Blocked combat preview shared by AI combat scoring: applies Vigil power reduction from
## the blocking units, lethal-first assignment, and Breakthrough capped excess.
static func blocked_attack_preview(attacker: Dictionary, blocker_cards: Array, order: Array = []) -> Dictionary:
	var ordered := _ordered_blocker_cards(blocker_cards, order)
	var vigil_reduction := 0
	var entries: Array = []
	for raw_blocker in ordered:
		var blocker: Dictionary = raw_blocker
		vigil_reduction += CombatModifiers.vigil_amount(blocker)
		var lethal := maxi(0, int(blocker.get("toughness", 0)) - int(blocker.get("damage", 0)))
		entries.append({"instance_id": int(blocker.get("instance_id", -1)), "lethal": lethal})
	var base_power := maxi(0, int(attacker.get("power", 0)))
	var effective_power := maxi(0, base_power - vigil_reduction)
	var preview := CombatModifiers.preview_attack(
		effective_power, CombatModifiers.breakthrough_amount(attacker), entries
	)
	preview["base_power"] = base_power
	preview["vigil_reduction"] = vigil_reduction
	preview["effective_power"] = effective_power
	return preview


static func breakthrough_player_damage(attacker: Dictionary, blocker_cards: Array, order: Array = []) -> int:
	return int(blocked_attack_preview(attacker, blocker_cards, order).get("player_damage", 0))


static func attack_block_outcome(
	attacker: Dictionary, attacker_remaining: int, blocker: Dictionary, effective_power: int = -1
) -> int:
	var bp := maxi(0, int(blocker.get("power", 0)))
	var attacker_power := maxi(0, int(attacker.get("power", 0)))
	if effective_power >= 0:
		attacker_power = effective_power
	var av := _card_value(attacker)
	var bv := _card_value(blocker)
	var attacker_dies := bp >= attacker_remaining
	var blocker_dies := attacker_power >= maxi(0, int(blocker.get("toughness", 0)) - int(blocker.get("damage", 0)))
	if attacker_dies:
		# An attacker that destroys a blocker of equal or greater value is an
		# acceptable trade (initiating the exchange adds a tiny tempo bonus) so
		# boards of even bodies trade instead of stalling until deck-out.
		return bv * 5 - av * 5 + 10 if blocker_dies else -(av * 10)
	return bv * 4 - bp * 2 if blocker_dies else -bp * 2 + attacker_power


## True when any single declared-attacker combination deals lethal to its target,
## counting Breakthrough damage that gets through blockers (used by AI lethal search).
static func action_deals_lethal(
	view: Dictionary, seat: int, action: Dictionary, blocker_cards_by_seat: Dictionary = {}
) -> bool:
	if str(action.get("type", "")) != "declare_attackers":
		return false
	var payload := _as_dict(action.get("payload", {}))
	var attackers := _as_array(payload.get("attackers", []))
	var own_map: Dictionary = {}
	for raw in _as_array(view.get("players", [])):
		var player := _as_dict(raw)
		if int(player.get("seat", -1)) == seat:
			for card_raw in _zone_cards(view, player, "battlefield"):
				if card_raw is Dictionary:
					own_map[int((card_raw as Dictionary).get("instance_id", -1))] = card_raw
	var damage_by_target: Dictionary = {}
	for raw_entry in attackers:
		var entry := _as_dict(raw_entry)
		var attacker := _as_dict(own_map.get(int(entry.get("instance_id", -1)), {}))
		var target_seat := int(entry.get("target_seat", -1))
		if attacker.is_empty() or target_seat < 0:
			continue
		var blockers: Array = []
		if blocker_cards_by_seat.has(target_seat):
			blockers = _as_array(blocker_cards_by_seat[target_seat])
		var cards_for_attacker: Array = []
		if not blockers.is_empty() and not CapabilityRules.cannot_be_blocked(attacker):
			cards_for_attacker = blockers.duplicate(true)
		else:
			cards_for_attacker = []
		var preview := blocked_attack_preview(attacker, cards_for_attacker)
		damage_by_target[target_seat] = (
			int(damage_by_target.get(target_seat, 0)) + int(preview.get("player_damage", 0))
		)
	for raw_target in damage_by_target.keys():
		var target_seat2 := int(raw_target)
		var damage_info := LaunchMechanics.damage_after_ward(view, target_seat2, int(damage_by_target[raw_target]))
		if target_seat2 != seat and bool(damage_info.get("lethal", false)):
			return true
	return false


static func gain_shield(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var player := _player_for_seat(view, seat)
	var life := maxi(0, int(player.get("life", 0)))
	var per_point := SHIELD_LOW_LIFE_WEIGHT if life <= 10 else (SHIELD_WEIGHT + 1 if life <= 20 else SHIELD_WEIGHT)
	if maxi(0, int(player.get("shield", 0))) >= maxi(1, life):
		per_point = maxi(2, per_point - 3)
	return amount * per_point


static func add_debt(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var target_seat := int(target.get("seat", -1))
	if amount <= 0 or target_seat < 0:
		return 0
	if _is_opponent(view, seat, target_seat):
		return debt_value(view, target_seat, amount)
	return -amount * DEBT_WEIGHT


static func debt_value(view: Dictionary, target_seat: int, amount: int) -> int:
	var player := _player_for_seat(view, target_seat)
	if amount <= 0 or player.is_empty():
		return 0
	var primary := str(player.get("primary_faction", ""))
	var resources := _as_dict(player.get("resources", {}))
	if primary == "" or not resources.has(primary):
		return amount * DEBT_WEIGHT
	var capacity := maxi(0, int(_as_dict(resources[primary]).get("capacity", 0)))
	var payable := mini(amount, maxi(0, capacity - maxi(0, int(player.get("debt", 0)))))
	# Debt beyond next-turn primary capacity is unpaid and still costs life at S7.
	return payable * DEBT_WEIGHT + (amount - payable)


static func pin_card_score(view: Dictionary, seat: int, card: Dictionary) -> int:
	var kind := str(card.get("kind", ""))
	if card.is_empty() or bool(card.get("pinned", false)) or (kind != "unit" and kind != "leader"):
		return 0
	var value := PIN_BASE_WEIGHT + _card_value(card) + (4 if kind == "leader" else 0)
	if bool(card.get("ready", false)) and not bool(card.get("committed", false)):
		value += PIN_READY_BONUS
	return value if _is_opponent(view, seat, int(card.get("controller_seat", -1))) else -value


static func recover_unit(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var count := maxi(0, int(effect.get("count", 1)))
	if count <= 0:
		return 0
	var recoverable := 0
	for raw in _zone_cards(view, _player_for_seat(view, seat), "graveyard"):
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "unit":
			recoverable += 1
		if recoverable >= count:
			break
	return recoverable * RECOVER_WEIGHT


static func reclaim_processed(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var count := maxi(0, int(effect.get("count", 1)))
	if count <= 0:
		return 0
	var destination := str(effect.get("destination", "hand"))
	var faction_filter := str(effect.get("faction", ""))
	var cards := _zone_cards(view, _player_for_seat(view, seat), "processing_zone")
	var score := 0
	var taken := 0
	for idx in range(cards.size() - 1, -1, -1):
		if taken >= count:
			break
		var card := _as_dict(cards[idx])
		if card.is_empty():
			continue
		if faction_filter != "" and str(card.get("processed_faction", "")) != faction_filter:
			continue
		score += _processing_card_destination_score(view, seat, card, destination)
		taken += 1
	return score


static func move_from_processing(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty() or str(card.get("zone", "")) != "processing_zone":
		return 0
	return _processing_card_destination_score(view, seat, card, str(effect.get("destination", "hand")))


static func each_move_from_processing(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var target_spec := _as_dict(effect.get("target", {}))
	var scope := str(target_spec.get("scope", "own_processed"))
	var destination := str(effect.get("destination", "hand"))
	var score := 0
	for raw_player in _as_array(view.get("players", [])):
		if not (raw_player is Dictionary):
			continue
		var player: Dictionary = raw_player
		var player_seat := int(player.get("seat", -1))
		if scope == "own_processed" and player_seat != seat:
			continue
		if scope == "opposing_processed" and not _is_opponent(view, seat, player_seat):
			continue
		for raw_card in _zone_cards(view, player, "processing_zone"):
			var card := _as_dict(raw_card)
			if not card.is_empty():
				score += _processing_card_destination_score(view, seat, card, destination)
	return score


static func decision_prefers_low(decision: Dictionary) -> bool:
	return LaunchDecisions.decision_prefers_low(decision)


static func choose_decision_action(
	view: Dictionary, seat: int, candidates: Array, decision: Dictionary, options: Dictionary = {}
) -> Dictionary:
	var decision_id := int(decision.get("decision_id", 0))
	var prefer_low := decision_prefers_low(decision)
	var best: Dictionary = {}
	var best_score := 0
	var best_key := ""
	for raw in candidates:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != "answer_decision":
			continue
		var payload := _as_dict(action.get("payload", {}))
		if int(payload.get("decision_id", -1)) != decision_id:
			continue
		var response := _as_dict(payload.get("response", {}))
		var score := LaunchDecisions.decision_response_score(view, seat, decision, response, options)
		var key := JSON.stringify(action)
		var better := best.is_empty()
		if not better and prefer_low:
			better = score < best_score or (score == best_score and key < best_key)
		elif not better:
			better = score > best_score or (score == best_score and key < best_key)
		if better:
			best = action
			best_score = score
			best_key = key
	if best.is_empty() and not candidates.is_empty() and candidates[0] is Dictionary:
		best = candidates[0]
	return best


static func decision_option_value(view: Dictionary, seat: int, option: Dictionary, decision: Dictionary) -> int:
	var value := 0
	if option.has("target") and option.get("target", null) is Dictionary:
		value = _target_score(view, seat, option.get("target", {}), decision)
	elif option.has("instance_id"):
		var iid := int(option.get("instance_id", -1))
		var card := _find_card_anywhere(view, iid)
		if not card.is_empty():
			value = _decision_card_value(card)
		else:
			value = _kind_fallback_value(str(option.get("kind", "")))
	return value


static func _kind_fallback_value(kind: String) -> int:
	var value := 4
	match kind:
		"unit":
			value = 8
		"infrastructure":
			value = 7
		"leader":
			value = 12
		"directive", "operation":
			value = 5
	return value


static func _decision_card_value(card: Dictionary) -> int:
	var value := maxi(0, int(card.get("power", 0))) * 3 + maxi(0, int(card.get("toughness", 0))) * 2
	var kind := str(card.get("kind", ""))
	if kind == "leader":
		value += 6
	elif kind == "infrastructure":
		value = maxi(value, 7)
	elif kind in ["directive", "operation"]:
		value += 4
	return maxi(value, 2)


static func _target_score(view: Dictionary, seat: int, target: Dictionary, decision: Dictionary) -> int:
	var score := 0
	var objective := str(decision.get("objective", ""))
	if objective == "":
		objective = str(_as_dict(decision.get("context", {})).get("objective", ""))
	if target.has("seat"):
		var target_seat := int(target.get("seat", -1))
		var is_enemy := _is_opponent(view, seat, target_seat)
		if objective in ["friendly", "ally", "self"]:
			score = 1000 if target_seat == seat else (200 if not is_enemy else -500)
		else:
			var player := _player_for_seat(view, target_seat)
			var life := maxi(0, int(player.get("life", 0)))
			score = (100 - mini(90, life)) if is_enemy else -80
	elif target.has("instance_id"):
		var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
		if not card.is_empty():
			var owner := int(card.get("controller_seat", card.get("owner_seat", -1)))
			var card_value := _decision_card_value(card)
			var enemy := _is_opponent(view, seat, owner)
			if objective in ["friendly", "ally", "buff", "self"]:
				score = card_value if not enemy else -card_value
			else:
				score = (50 + card_value) if enemy else -(30 + card_value)
	return score


static func decision_response_score(view: Dictionary, seat: int, decision: Dictionary, response: Dictionary) -> int:
	var kind := str(decision.get("kind", ""))
	var options := _as_array(decision.get("options", []))
	var score := 0
	if kind == "choose_cards":
		var ids := _as_array(response.get("instance_ids", []))
		for iid in ids:
			var option := _find_option_by_instance(options, int(iid))
			if option.is_empty():
				option = {"instance_id": int(iid)}
			score += decision_option_value(view, seat, option, decision)
	elif kind == "hidden_zone_search":
		for raw_id in _as_array(response.get("instance_ids", [])):
			var deck_option := _find_option_by_instance(options, int(raw_id))
			if not deck_option.is_empty():
				score += LaunchDecisions.deck_option_value(deck_option)
	elif kind == "choose_mode":
		var option_id := str(response.get("option_id", ""))
		var matched_index := -1
		for i in range(options.size()):
			if options[i] is Dictionary and str((options[i] as Dictionary).get("option_id", "")) == option_id:
				matched_index = i
				break
		if matched_index >= 0:
			score = options.size() - matched_index
		else:
			score = -int(response.get("mode", 0))
	elif kind == "choose_targets":
		for raw_target in _as_array(response.get("targets", [])):
			if raw_target is Dictionary:
				score += _target_score(view, seat, raw_target, decision)
	elif kind == "confirm":
		score = 20 if bool(response.get("accepted", false)) else 0
	elif kind == "pay_cost":
		score = 20 if bool(response.get("pay", false)) else 0
	elif kind == "order_items":
		var order := _as_array(response.get("order", []))
		for i in range(order.size()):
			if order[i] is int or order[i] is float:
				if int(order[i]) == i:
					score += 10
			elif i < options.size() and options[i] is Dictionary:
				if str((options[i] as Dictionary).get("option_id", "")) == str(order[i]):
					score += 10
	return score


static func _find_option_by_instance(options: Array, instance_id: int) -> Dictionary:
	var found: Dictionary = {}
	for raw in options:
		if raw is Dictionary and int((raw as Dictionary).get("instance_id", -1)) == instance_id:
			found = raw
			break
	return found


static func _processing_card_destination_score(
	view: Dictionary, seat: int, card: Dictionary, destination: String
) -> int:
	if card.is_empty():
		return 0
	var owner := int(card.get("controller_seat", -1))
	var enemy := _is_opponent(view, seat, owner)
	var value := _card_value(card)
	var score := 0
	if enemy:
		match destination:
			"graveyard":
				score = 12 + value
			"deck_top":
				score = 8 + value / 2
			"hand":
				score = 6
			"battlefield":
				score = -(12 + value * 2)
	else:
		match destination:
			"hand":
				score = 8 + value * 2
			"battlefield":
				score = 12 + value * 3
			"graveyard":
				score = -value
			"deck_top":
				score = 2
	return score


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


static func _zone_cards(_view: Dictionary, player: Dictionary, zone_name: String) -> Array:
	var zone := _as_dict(_as_dict(player.get("zones", {})).get(zone_name, {}))
	return _as_array(zone.get("cards", []))


static func _is_opponent(view: Dictionary, seat: int, other_seat: int) -> bool:
	if other_seat == seat or other_seat < 0:
		return false
	var player := _player_for_seat(view, seat)
	var other := _player_for_seat(view, other_seat)
	if player.is_empty() or other.is_empty() or int(other.get("status", 0)) != 0:
		return false
	var team_a := str(player.get("team", ""))
	return team_a == "" or team_a != str(other.get("team", ""))


static func _card_value(card: Dictionary) -> int:
	if card.is_empty():
		return 0
	var value := maxi(0, int(card.get("power", 0))) * 3 + maxi(0, int(card.get("toughness", 0))) * 2
	var kind := str(card.get("kind", ""))
	if kind == "leader":
		value += 5
	elif kind == "infrastructure":
		value = maxi(value, 6)
	return maxi(value, 1)


static func _find_card_in_list(cards: Array, instance_id: int) -> Dictionary:
	for raw in cards:
		if raw is Dictionary and int((raw as Dictionary).get("instance_id", -1)) == instance_id:
			return raw
	return {}


static func _search_player_zones(player: Dictionary, instance_id: int) -> Dictionary:
	if player.is_empty() or instance_id < 0:
		return {}
	for zone_name in GameStateScript.ZONE_NAMES:
		var found := _find_card_in_list(_zone_cards({}, player, zone_name), instance_id)
		if not found.is_empty():
			return found
	return {}


static func _find_card_anywhere(view: Dictionary, instance_id: int) -> Dictionary:
	if instance_id < 0:
		return {}
	for raw in _as_array(view.get("players", [])):
		var found := _search_player_zones(_as_dict(raw), instance_id)
		if not found.is_empty():
			return found
	return _search_player_zones(_as_dict(view.get("you", {})), instance_id)
