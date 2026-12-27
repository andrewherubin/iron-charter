class_name HeuristicBot
extends RefCounted
## Deterministic heuristic bot (M3.4 baseline CPU).
##
## Receives only a PlayerView dictionary (produced by the shared projection layer),
## legal action descriptors, and its seat. Never accesses GameEngine/GameState or
## mutates external state. All tie-breaking is deterministic (no RNG, no clock).

const GameStateScript = preload("res://src/core/state/game_state.gd")

const TARGET_OPS := [
	"deal_damage",
	"destroy_permanent",
	"return_to_hand",
	"modify_stats",
	"deal_damage_to_player",
	"discard_random",
	"add_debt",
	"pin_unit",
]
const DEV_ACTION_TYPES := [
	"process_card",
	"deploy_unit",
	"deploy_leader",
	"deploy_infrastructure",
	"play_directive",
	"set_operation",
	"activate_doctrine",
	"activate_ability",
	"end_phase",
]

const LIFE_WEIGHT := 4
const KILL_WEIGHT := 6
const DEATH_WEIGHT := 6
const DAMAGE_WEIGHT := 1
const LETHAL_BONUS := 10000
const MIN_SCORE := -2147483647
const TOKEN_WEIGHT := 14
const SHIELD_WEIGHT := 7
const SHIELD_LOW_LIFE_WEIGHT := 10
const DEBT_WEIGHT := 7
const PIN_BASE_WEIGHT := 12
const PIN_READY_BONUS := 8
const RECOVER_WEIGHT := 12


static func choose_action(view: Dictionary, legal_actions: Array, seat: int) -> Dictionary:
	var candidates := _actions_for_seat(legal_actions, seat)
	if candidates.is_empty():
		return {}
	var non_concede: Array = []
	for raw in candidates:
		if str((raw as Dictionary).get("type", "")) != "concede":
			non_concede.append(raw)
	if non_concede.is_empty():
		return candidates[0]
	return _choose_non_concede(view, seat, non_concede)


static func _choose_non_concede(view: Dictionary, seat: int, candidates: Array) -> Dictionary:
	var chosen: Dictionary = {}
	var pending := _as_dict(view.get("pending_decision", {}))
	var pending_type := str(pending.get("type", ""))
	if pending_type == "operation_trigger" or pending_type == "ability_trigger":
		chosen = _choose_target_resolution(view, seat, candidates, pending)
	elif pending_type == "trigger_order":
		chosen = candidates[0] if not candidates.is_empty() else {}
	elif pending_type == "combat":
		var step := str(pending.get("step", ""))
		if step == "resolve":
			var resolve_action := _first_of_type(candidates, "resolve_combat")
			chosen = resolve_action if not resolve_action.is_empty() else _fallback_action(candidates)
		elif step == "blocks":
			chosen = _choose_blocks(view, seat, candidates, pending)
		else:
			chosen = _fallback_action(candidates)
	elif _has_type(candidates, "start_match"):
		chosen = _first_of_type(candidates, "start_match")
	else:
		var phase := int(view.get("phase", -1))
		if phase == GameStateScript.Phase.DEVELOPMENT:
			chosen = _choose_development(view, seat, candidates)
		elif phase == GameStateScript.Phase.COMBAT:
			chosen = _choose_combat_declaration(view, seat, candidates)
		else:
			chosen = _fallback_action(candidates)
	return chosen


static func _actions_for_seat(legal_actions: Array, seat: int) -> Array:
	var result: Array = []
	for raw in legal_actions:
		if raw is Dictionary and int((raw as Dictionary).get("actor", -1)) == seat:
			result.append(raw)
	return result


static func _has_type(actions: Array, action_type: String) -> bool:
	for raw in actions:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == action_type:
			return true
	return false


static func _first_of_type(actions: Array, action_type: String) -> Dictionary:
	for raw in actions:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == action_type:
			return raw
	return {}


static func _fallback_action(candidates: Array) -> Dictionary:
	var end_action := _first_of_type(candidates, "end_phase")
	if not end_action.is_empty():
		return end_action
	return candidates[0] if not candidates.is_empty() else {}


static func _best_scored_action(scored: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 0
	var best_key := ""
	for raw in scored:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw
		var action: Dictionary = entry.get("action", {})
		var score := int(entry.get("score", 0))
		var key := JSON.stringify(action)
		if best.is_empty() or score > best_score or (score == best_score and key < best_key):
			best = action
			best_score = score
			best_key = key
	if best.is_empty() and not scored.is_empty() and scored[0] is Dictionary:
		best = _as_dict((scored[0] as Dictionary).get("action", {}))
	return best


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


static func _payload(action: Dictionary) -> Dictionary:
	return _as_dict(action.get("payload", {}))


static func _you(view: Dictionary) -> Dictionary:
	return _as_dict(view.get("you", {}))


static func _zone_cards(_view: Dictionary, player: Dictionary, zone_name: String) -> Array:
	var zone := _as_dict(_as_dict(player.get("zones", {})).get(zone_name, {}))
	return _as_array(zone.get("cards", []))


static func _zone_count(_view: Dictionary, player: Dictionary, zone_name: String) -> int:
	var zones := _as_dict(player.get("zones", {}))
	return int(_as_dict(zones.get(zone_name, {})).get("count", 0))


static func _player_for_seat(view: Dictionary, seat: int) -> Dictionary:
	for raw in _as_array(view.get("players", [])):
		if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) == seat:
			return raw
	var you := _you(view)
	return you if int(you.get("seat", -1)) == seat else {}


static func _player_life(view: Dictionary, seat: int) -> int:
	return int(_player_for_seat(view, seat).get("life", 0))


static func _is_opponent(view: Dictionary, seat: int, other_seat: int) -> bool:
	if other_seat == seat or other_seat < 0:
		return false
	var player := _player_for_seat(view, seat)
	var other := _player_for_seat(view, other_seat)
	if player.is_empty() or other.is_empty() or int(other.get("status", 0)) != 0:
		return false
	var team_a := str(player.get("team", ""))
	return team_a == "" or team_a != str(other.get("team", ""))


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
	return _search_player_zones(_you(view), instance_id)


static func _own_battlefield_map(view: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw in _zone_cards(view, _you(view), "battlefield"):
		if raw is Dictionary and (raw as Dictionary).has("instance_id"):
			result[int((raw as Dictionary).get("instance_id", -1))] = raw
	return result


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


static func _remaining_toughness(card: Dictionary) -> int:
	return int(card.get("toughness", 0)) - int(card.get("damage", 0))


# --- Pending trigger / operation target resolution ---


static func _choose_target_resolution(
	view: Dictionary, seat: int, candidates: Array, pending: Dictionary
) -> Dictionary:
	var effects: Array = []
	if str(pending.get("type", "")) == "ability_trigger":
		effects = _as_array(pending.get("effects", []))
		if effects.is_empty():
			var source := _find_card_anywhere(view, int(pending.get("source_instance_id", -1)))
			var abilities := _as_array(source.get("abilities", []))
			var ability_index := int(pending.get("ability_index", -1))
			if ability_index >= 0 and ability_index < abilities.size():
				effects = _as_array(_as_dict(abilities[ability_index]).get("effects", []))
	else:
		effects = _as_array(_find_card_anywhere(view, int(pending.get("instance_id", -1))).get("effects", []))
	var best: Dictionary = {}
	var best_score := MIN_SCORE
	var best_key := ""
	for raw in candidates:
		var action: Dictionary = raw
		var targets := _as_array(_payload(action).get("targets", []))
		var score := _score_generic_targets(view, seat, targets)
		if not effects.is_empty():
			score = _score_effects_on_targets(view, seat, effects, targets)
		var key := JSON.stringify(action)
		if best.is_empty() or score > best_score or (score == best_score and key < best_key):
			best = action
			best_score = score
			best_key = key
	return best


static func _score_generic_targets(view: Dictionary, seat: int, targets: Array) -> int:
	var total := 0
	for raw in targets:
		if not (raw is Dictionary):
			continue
		var target: Dictionary = raw
		if target.has("seat"):
			var target_seat := int(target.get("seat", -1))
			var seat_value := 100 - mini(90, _player_life(view, target_seat))
			total += seat_value if _is_opponent(view, seat, target_seat) else -50
		elif target.has("instance_id"):
			var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
			if card.is_empty():
				continue
			var enemy := _is_opponent(view, seat, int(card.get("controller_seat", -1)))
			var value := _card_value(card)
			total += (50 + value) if enemy else -(30 + value)
	return total


static func _effect_needs_target(effect: Dictionary) -> bool:
	return ExileScores.effect_needs_target(effect, TARGET_OPS)


static func _score_effects_on_targets(view: Dictionary, seat: int, effects: Array, targets: Array) -> int:
	var total := 0
	for i in range(effects.size()):
		if not (effects[i] is Dictionary):
			continue
		var effect: Dictionary = effects[i]
		var target: Dictionary = {}
		if _effect_needs_target(effect):
			if i >= targets.size() or not (targets[i] is Dictionary) or (targets[i] as Dictionary).is_empty():
				return -LETHAL_BONUS
			target = targets[i]
		total += _score_effect(view, seat, effect, target)
	return total


static func _score_effect(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var op := str(effect.get("op", ""))
	if ExileScores.is_op(op):
		return ExileScores.score_effect(view, seat, effect, target)
	if bool(effect.get("each", false)) and op in TARGET_OPS:
		return _score_each_effect(view, seat, effect)
	var score := 0
	match op:
		"draw_cards":
			score = _score_draw(view, effect)
		"gain_life":
			score = _score_gain_life(view, seat, effect)
		"lose_life":
			score = -(maxi(0, int(effect.get("amount", 0))) * 8)
		"gain_resource_capacity":
			score = maxi(0, int(effect.get("amount", 1))) * 15
		"spend_resource":
			score = -(maxi(0, int(effect.get("amount", 1))) * 8)
		"extra_processing", "extra_activation":
			score = 12
		"deal_damage_to_player":
			score = _score_damage_player(view, seat, effect, target)
		"discard_random":
			score = _score_discard_random(view, seat, target)
		"deal_damage":
			score = _score_damage_unit(view, seat, effect, target)
		"destroy_permanent":
			score = _score_destroy_permanent(view, seat, target)
		"return_to_hand":
			score = _score_return_to_hand(view, seat, target)
		"modify_stats":
			score = _score_modify_stats(view, seat, effect, target)
		"create_token":
			score = _score_create_token(effect)
		"gain_shield":
			score = _score_gain_shield(view, seat, effect)
		"add_debt":
			score = _score_add_debt(view, seat, effect, target)
		"pin_unit":
			score = _pin_card_score(view, seat, _find_card_anywhere(view, int(target.get("instance_id", -1))))
		"recover_unit":
			score = _score_recover_unit(view, seat, effect)
	return score


static func _score_draw(view: Dictionary, effect: Dictionary) -> int:
	var count := maxi(0, int(effect.get("count", effect.get("amount", 1))))
	var deck_count := _zone_count(view, _you(view), "deck")
	if count <= 0 or deck_count < count:
		return 0 if count <= 0 else -LETHAL_BONUS
	return -15 if deck_count == count else count * 8


static func _score_gain_life(view: Dictionary, seat: int, effect: Dictionary) -> int:
	return maxi(0, int(effect.get("amount", 0))) * (12 if _player_life(view, seat) <= 10 else 8)


static func _score_damage_player(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var target_seat := int(target.get("seat", -1))
	if amount <= 0 or target_seat < 0:
		return 0
	if _is_opponent(view, seat, target_seat):
		var target_life := _player_life(view, target_seat)
		return amount * 8 + maxi(0, 30 - target_life) + (6000 if target_life <= amount else 0)
	return -LETHAL_BONUS if target_seat == seat and _player_life(view, seat) <= amount else -amount * 8


static func _score_discard_random(view: Dictionary, seat: int, target: Dictionary) -> int:
	var target_seat := int(target.get("seat", -1))
	if target_seat < 0:
		return 0
	if not _is_opponent(view, seat, target_seat):
		return -20
	return 12 + _zone_count(view, _player_for_seat(view, target_seat), "hand") * 5


static func _score_damage_unit(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	var remaining := _remaining_toughness(card)
	if card.is_empty() or amount <= 0 or remaining <= 0:
		return 0
	var value := mini(amount, remaining) * 2 + _card_value(card) * (5 if amount >= remaining else 1)
	return value if _is_opponent(view, seat, int(card.get("controller_seat", -1))) else -value


static func _score_destroy_permanent(view: Dictionary, seat: int, target: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty():
		return 0
	var value := 20 + _card_value(card) * 5 + (10 if str(card.get("kind", "")) == "leader" else 0)
	return value if _is_opponent(view, seat, int(card.get("controller_seat", -1))) else -value


static func _score_return_to_hand(view: Dictionary, seat: int, target: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty():
		return 0
	var value := _card_value(card)
	if _is_opponent(view, seat, int(card.get("controller_seat", -1))):
		return 10 + value * 4
	return -value * 2 + mini(int(card.get("damage", 0)), value)


static func _score_modify_stats(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var delta := int(effect.get("power", 0)) + int(effect.get("toughness", 0))
	if delta == 0:
		return 0
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty():
		return delta * 5
	var enemy := _is_opponent(view, seat, int(card.get("controller_seat", -1)))
	var magnitude := absi(delta) * 10 + _card_value(card) * 2
	return magnitude if (delta < 0 if enemy else delta > 0) else -magnitude


static func _score_create_token(effect: Dictionary) -> int:
	return maxi(0, int(effect.get("count", 1))) * TOKEN_WEIGHT


static func _score_gain_shield(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var player := _player_for_seat(view, seat)
	var life := maxi(0, int(player.get("life", 0)))
	var per_point := SHIELD_LOW_LIFE_WEIGHT if life <= 10 else (SHIELD_WEIGHT + 1 if life <= 20 else SHIELD_WEIGHT)
	if maxi(0, int(player.get("shield", 0))) >= maxi(1, life):
		per_point = maxi(2, per_point - 3)
	return amount * per_point


static func _score_add_debt(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var target_seat := int(target.get("seat", -1))
	if amount <= 0 or target_seat < 0:
		return 0
	if _is_opponent(view, seat, target_seat):
		return _debt_value(view, target_seat, amount)
	return -amount * DEBT_WEIGHT


static func _debt_value(view: Dictionary, target_seat: int, amount: int) -> int:
	var player := _player_for_seat(view, target_seat)
	if amount <= 0 or player.is_empty():
		return 0
	var primary := str(player.get("primary_faction", ""))
	var resources := _as_dict(player.get("resources", {}))
	if primary == "" or not resources.has(primary):
		return amount * DEBT_WEIGHT
	var capacity := maxi(0, int(_as_dict(resources[primary]).get("capacity", 0)))
	var payable := mini(amount, maxi(0, capacity - maxi(0, int(player.get("debt", 0)))))
	# Debt beyond next-turn primary capacity still has minor future value.
	return payable * DEBT_WEIGHT + (amount - payable)


static func _pin_card_score(view: Dictionary, seat: int, card: Dictionary) -> int:
	var kind := str(card.get("kind", ""))
	if card.is_empty() or bool(card.get("pinned", false)) or (kind != "unit" and kind != "leader"):
		return 0
	var value := PIN_BASE_WEIGHT + _card_value(card) + (4 if kind == "leader" else 0)
	if bool(card.get("ready", false)) and not bool(card.get("committed", false)):
		value += PIN_READY_BONUS
	return value if _is_opponent(view, seat, int(card.get("controller_seat", -1))) else -value


static func _score_recover_unit(view: Dictionary, seat: int, effect: Dictionary) -> int:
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


static func _score_each_effect(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var op := str(effect.get("op", ""))
	var target_spec := _as_dict(effect.get("target", {}))
	var scope := str(target_spec.get("scope", "any_unit"))
	var amount := maxi(0, int(effect.get("amount", 0)))
	var score := 0
	if op == "modify_stats":
		score = _score_each_stats(view, seat, effect, scope)
	elif op == "add_debt":
		score = _score_each_debt(view, seat, str(target_spec.get("scope", "any_opponent")), amount)
	elif op == "pin_unit":
		score = _score_each_pin(view, seat, str(target_spec.get("scope", "opposing_unit")))
	elif amount > 0 and op == "deal_damage_to_player":
		score = _score_each_player_damage(view, seat, scope, amount)
	elif amount > 0 and op == "deal_damage":
		score = _score_each_unit_damage(view, seat, scope, amount)
	return score


static func _score_each_debt(view: Dictionary, seat: int, scope: String, amount: int) -> int:
	var score := 0
	var hits_opponents := scope in ["any_opponent", "specific_opponent", "any_player"]
	for raw in _as_array(view.get("players", [])):
		if not (raw is Dictionary):
			continue
		var other := int((raw as Dictionary).get("seat", -1))
		if int((raw as Dictionary).get("status", 0)) != 0:
			continue
		if other == seat and scope == "any_player":
			score -= amount * DEBT_WEIGHT
		elif _is_opponent(view, seat, other) and hits_opponents:
			score += _debt_value(view, other, amount)
	return score


static func _score_each_pin(view: Dictionary, seat: int, scope: String) -> int:
	var score := 0
	for card in _matching_battlefield(view, seat, scope):
		score += _pin_card_score(view, seat, card)
	return score


static func _matching_battlefield(view: Dictionary, seat: int, scope: String) -> Array:
	var result: Array = []
	for raw_player in _as_array(view.get("players", [])):
		if not (raw_player is Dictionary):
			continue
		for raw_card in _zone_cards(view, raw_player, "battlefield"):
			if not (raw_card is Dictionary):
				continue
			var card: Dictionary = raw_card
			var controller := int(card.get("controller_seat", -1))
			var enemy := _is_opponent(view, seat, controller)
			var matched := scope in ["any_unit", "any_permanent"]
			matched = (
				matched or (scope == "opposing_unit" and enemy) or (scope == "friendly_unit" and controller == seat)
			)
			if matched:
				result.append(card)
	return result


static func _score_each_stats(view: Dictionary, seat: int, effect: Dictionary, scope: String) -> int:
	var delta := int(effect.get("power", 0)) + int(effect.get("toughness", 0))
	if delta == 0:
		return 0
	var score := 0
	for card in _matching_battlefield(view, seat, scope):
		var kind := str(card.get("kind", ""))
		if kind != "unit" and kind != "leader":
			continue
		var enemy := _is_opponent(view, seat, int(card.get("controller_seat", -1)))
		var good := delta < 0 if enemy else delta > 0
		var magnitude := absi(delta) * 10 + _card_value(card)
		score += magnitude if good else -magnitude
	return score


static func _score_each_player_damage(view: Dictionary, seat: int, scope: String, amount: int) -> int:
	var score := 0
	var hitting_opponents := scope in ["any_opponent", "specific_opponent", "any_player", "any_unit"]
	for raw in _as_array(view.get("players", [])):
		if not (raw is Dictionary):
			continue
		var other := int((raw as Dictionary).get("seat", -1))
		if int((raw as Dictionary).get("status", 0)) != 0:
			continue
		if other == seat and scope == "any_player":
			score -= amount * 8
		elif _is_opponent(view, seat, other) and hitting_opponents:
			score += amount * 8 + (3000 if int((raw as Dictionary).get("life", 0)) <= amount else 0)
	return score


static func _score_each_unit_damage(view: Dictionary, seat: int, scope: String, amount: int) -> int:
	var score := 0
	for card in _matching_battlefield(view, seat, scope):
		var remaining := _remaining_toughness(card)
		if remaining <= 0:
			continue
		var value := mini(amount, remaining) * 2 + (_card_value(card) * 5 if amount >= remaining else 0)
		var enemy := _is_opponent(view, seat, int(card.get("controller_seat", -1)))
		score += value if enemy else -value
	return score


# --- Development ---


static func _choose_development(view: Dictionary, seat: int, candidates: Array) -> Dictionary:
	var scored: Array = []
	for raw in candidates:
		var action: Dictionary = raw
		if str(action.get("type", "")) in DEV_ACTION_TYPES:
			scored.append({"action": action, "score": _score_development_action(view, seat, action)})
	return _best_scored_action(scored) if not scored.is_empty() else _fallback_action(candidates)


static func _score_development_action(view: Dictionary, seat: int, action: Dictionary) -> int:
	var action_type := str(action.get("type", ""))
	var score := -100
	if action_type == "process_card":
		score = _score_process_action(view, seat, action)
	elif action_type == "deploy_unit":
		score = _score_deploy_unit(view, action)
	elif action_type == "deploy_leader":
		score = _score_deploy_leader(view, action)
	elif action_type == "deploy_infrastructure":
		score = _score_deploy_infrastructure(view, seat, action)
	elif action_type == "play_directive":
		score = _score_play_directive(view, seat, action)
	elif action_type == "set_operation":
		score = _score_set_operation(view, seat, action)
	elif action_type == "activate_doctrine":
		score = _score_activate_doctrine(view, seat, action)
	elif action_type == "activate_ability":
		score = _score_activate_ability(view, seat, action)
	elif action_type == "end_phase":
		score = 0
	return score


static func _score_process_action(view: Dictionary, _seat: int, action: Dictionary) -> int:
	var payload := _payload(action)
	var instance_id := int(payload.get("instance_id", -1))
	var faction := str(payload.get("resource_faction", ""))
	var you := _you(view)
	var hand := _zone_cards(view, you, "hand")
	var card := _find_card_in_list(hand, instance_id)
	var keep_value := 8
	if not card.is_empty():
		var kind := str(card.get("kind", ""))
		keep_value = _card_value(card) if kind in ["unit", "leader"] else (10 if kind == "infrastructure" else 12)
	var score := 36 + mini(hand.size(), 6) * 3 - keep_value
	if hand.size() <= 1:
		score = -5 if _zone_count(view, you, "deck") <= 0 else 6
	return score + _process_faction_bonus(view, hand, instance_id, faction)


static func _process_faction_bonus(view: Dictionary, hand: Array, excluded_id: int, faction: String) -> int:
	var you := _you(view)
	var bonus := 0
	if faction == str(you.get("primary_faction", "")):
		bonus = 2
	elif faction == str(you.get("secondary_faction", "")):
		bonus = 1
	var demand := 0
	for raw in hand:
		if raw is Dictionary and int((raw as Dictionary).get("instance_id", -1)) != excluded_id:
			var pips := _as_dict(_as_dict((raw as Dictionary).get("cost", {})).get("pips", {}))
			if int(pips.get(faction, 0)) > 0:
				demand += 1
	return bonus + (3 + mini(demand, 2) if demand > 0 else 0)


static func _score_deploy_unit(view: Dictionary, action: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(_payload(action).get("instance_id", -1)))
	return 20 + _card_value(card) * 4 if not card.is_empty() else -10


static func _score_deploy_leader(view: Dictionary, _action: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(_as_dict(_you(view).get("leader", {})).get("instance_id", -1)))
	return 30 + _card_value(card) * 4 if not card.is_empty() else 20


static func _score_deploy_infrastructure(view: Dictionary, seat: int, action: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(_payload(action).get("instance_id", -1)))
	if card.is_empty():
		return -10
	var score := 12
	for raw_ab in _as_array(card.get("abilities", [])):
		for raw_eff in _as_array(_as_dict(raw_ab).get("effects", [])):
			var effect := _as_dict(raw_eff)
			var op := str(effect.get("op", ""))
			if op == "gain_resource_capacity":
				var amount := maxi(0, int(effect.get("amount", 0)))
				score += amount * 25 + 8 if amount > 0 else 0
			elif op in ["deal_damage", "deal_damage_to_player", "destroy_permanent", "draw_cards"]:
				score += 8
			elif op in ["create_token", "gain_shield", "add_debt", "pin_unit", "recover_unit"] or ExileScores.is_op(op):
				var is_targeted := _effect_needs_target(effect)
				var effect_score := (
					_score_targeted_effect_potential(effect) if is_targeted else _score_effect(view, seat, effect, {})
				)
				score += effect_score + (8 if op in ["gain_shield", "recover_unit"] else 0) if effect_score > 0 else 0
	return score


static func _score_play_directive(view: Dictionary, seat: int, action: Dictionary) -> int:
	var payload := _payload(action)
	var card := _find_card_anywhere(view, int(payload.get("instance_id", -1)))
	if card.is_empty():
		return -10
	var effects := _as_array(card.get("effects", []))
	var targets := _as_array(payload.get("targets", []))
	var effect_score := _score_effects_on_targets(view, seat, effects, targets)
	return effect_score - 10 if effect_score <= 0 else 10 + effect_score * 2


static func _score_set_operation(view: Dictionary, seat: int, action: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(_payload(action).get("instance_id", -1)))
	var trigger := str(card.get("trigger", ""))
	if card.is_empty() or trigger == "":
		return -10
	var potential := _score_operation_potential(view, seat, card)
	if potential <= 0:
		return -10
	return 22 + mini(potential, 80) + (4 if trigger == "attacked" else 0)


static func _score_operation_potential(view: Dictionary, seat: int, card: Dictionary) -> int:
	var total := 0
	for raw in _as_array(card.get("effects", [])):
		if raw is Dictionary:
			var effect: Dictionary = raw
			if _effect_needs_target(effect):
				total += _score_targeted_effect_potential(effect)
			else:
				total += _score_effect(view, seat, effect, {})
	return total


static func _score_targeted_effect_potential(effect: Dictionary) -> int:
	var op := str(effect.get("op", ""))
	var scope := str(_as_dict(effect.get("target", {})).get("scope", ""))
	if op in ["deal_damage_to_player", "discard_random", "deal_damage", "destroy_permanent"]:
		return 22
	if op == "return_to_hand":
		return -8 if scope == "friendly_unit" else 22
	if op == "modify_stats":
		return 12 if scope in ["friendly_unit", "self"] else 22
	if op == "add_debt":
		return -8 if scope in ["self", "teammate"] else 14
	if op == "pin_unit":
		return -8 if scope in ["friendly_unit", "friendly_leader", "self"] else 22
	return ExileScores.potential(op, scope)


static func _score_activate_doctrine(view: Dictionary, seat: int, action: Dictionary) -> int:
	if _zone_count(view, _you(view), "deck") <= 0:
		return -20
	var payload := _payload(action)
	var effects := _as_array(_as_dict(_you(view).get("doctrine", {})).get("effects", []))
	var targets := _as_array(payload.get("targets", []))
	var effect_score := 0
	if not effects.is_empty():
		effect_score = _score_effects_on_targets(view, seat, effects, targets)
		if effect_score <= 0:
			return effect_score - 10
	return 5 + effect_score * 2 - _payment_total(_as_dict(payload.get("payment", {}))) * 2


static func _score_activate_ability(view: Dictionary, seat: int, action: Dictionary) -> int:
	var payload := _payload(action)
	var card := _search_player_zones(_you(view), int(payload.get("instance_id", -1)))
	var abilities := _as_array(card.get("abilities", []))
	var ability_index := int(payload.get("ability_index", -1))
	if ability_index < 0 or ability_index >= abilities.size():
		return -10
	var ability := _as_dict(abilities[ability_index])
	var ability_cost := _as_dict(ability.get("cost", {}))
	var free_activation := (
		maxi(0, int(ability_cost.get("generic", 0))) + _payment_total(_as_dict(ability_cost.get("pips", {})))
	)
	if ability.is_empty() or (not bool(ability.get("once_per_turn", false)) and free_activation <= 0):
		return -10
	var effects := _as_array(ability.get("effects", []))
	var targets := _as_array(payload.get("targets", []))
	var effect_score := _score_effects_on_targets(view, seat, effects, targets)
	if effect_score <= 0:
		return effect_score - 10
	return 5 + effect_score * 2 - _payment_total(_as_dict(payload.get("payment", {}))) * 2


static func _payment_total(payment: Dictionary) -> int:
	var total := 0
	for key in payment.keys():
		total += maxi(0, int(payment[key]))
	return total


# --- Combat declarations ---


static func _choose_combat_declaration(view: Dictionary, seat: int, candidates: Array) -> Dictionary:
	var scored: Array = []
	for raw in candidates:
		var action: Dictionary = raw
		var action_type := str(action.get("type", ""))
		var score := -1
		if action_type == "end_phase":
			score = 0
		elif action_type == "declare_attackers":
			score = _score_declare_attackers(view, seat, action)
		elif action_type == "activate_ability":
			score = _score_activate_ability(view, seat, action)
		if action_type == "end_phase" or score > 0:
			scored.append({"action": action, "score": score})
	return _best_scored_action(scored) if not scored.is_empty() else _fallback_action(candidates)


static func _score_declare_attackers(view: Dictionary, seat: int, action: Dictionary) -> int:
	var attackers := _as_array(_payload(action).get("attackers", []))
	if attackers.is_empty():
		return -1000
	var own_map := _own_battlefield_map(view)
	var groups: Dictionary = {}
	for raw in attackers:
		if raw is Dictionary:
			var target_seat := int((raw as Dictionary).get("target_seat", -1))
			if not groups.has(target_seat):
				groups[target_seat] = []
			(groups[target_seat] as Array).append(raw)
	var total := 0
	var target_seats: Array = groups.keys()
	target_seats.sort()
	for raw_seat in target_seats:
		var target_seat := int(raw_seat)
		if _is_opponent(view, seat, target_seat):
			total += _score_attack_group(view, own_map, groups[target_seat], _player_for_seat(view, target_seat))
	return total


static func _score_attack_group(
	view: Dictionary, own_map: Dictionary, group_raw: Variant, target_player: Dictionary
) -> int:
	var target_life := maxi(0, int(target_player.get("life", 0)))
	var blockers := _blocker_pool(view, target_player)
	var ordered := _sort_attackers(_as_array(group_raw), own_map)
	var used: Dictionary = {}
	var total := 0
	var dealt_damage := 0
	for raw in ordered:
		var entry: Dictionary = raw
		var attacker := _as_dict(own_map.get(int(entry.get("instance_id", -1)), {}))
		var power := maxi(0, int(attacker.get("power", 0)))
		var remaining := _remaining_toughness(attacker)
		if attacker.is_empty() or remaining <= 0:
			continue
		var no_block_score := power * 10
		var lethal_threat := dealt_damage + power >= target_life and power > 0
		var best_index := -1
		var best_outcome := MIN_SCORE
		for i in range(blockers.size()):
			var blocker: Dictionary = blockers[i]
			if used.has(int(blocker.get("instance_id", -1))):
				continue
			var outcome := _attack_block_outcome(attacker, remaining, blocker)
			if best_index < 0 or outcome < best_outcome:
				best_outcome = outcome
				best_index = i
		if best_index >= 0 and (lethal_threat or best_outcome < no_block_score):
			used[int((blockers[best_index] as Dictionary).get("instance_id", -1))] = true
			total += best_outcome
		else:
			total += no_block_score
			dealt_damage += power
	total += LETHAL_BONUS if dealt_damage >= target_life and target_life > 0 else 0
	total += (maxi(0, 30 - target_life) * dealt_damage) / 20 if dealt_damage > 0 else 0
	return total


static func _sort_attackers(group: Array, own_map: Dictionary) -> Array:
	var ordered: Array = []
	for raw in group:
		if raw is Dictionary:
			ordered.append(raw)
	ordered.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			var a_id := int(_as_dict(a).get("instance_id", -1))
			var b_id := int(_as_dict(b).get("instance_id", -1))
			var a_power := maxi(0, int(_as_dict(own_map.get(a_id, {})).get("power", 0)))
			var b_power := maxi(0, int(_as_dict(own_map.get(b_id, {})).get("power", 0)))
			return a_power < b_power if a_power != b_power else a_id > b_id
	)
	return ordered


static func _blocker_pool(view: Dictionary, target_player: Dictionary) -> Array:
	var result: Array = []
	for raw in _zone_cards(view, target_player, "battlefield"):
		var card := _as_dict(raw)
		var kind := str(card.get("kind", ""))
		if kind not in ["unit", "leader"] or not bool(card.get("ready", false)) or bool(card.get("committed", false)):
			continue
		if _remaining_toughness(card) > 0:
			result.append(card)
	return result


static func _attack_block_outcome(attacker: Dictionary, attacker_remaining: int, blocker: Dictionary) -> int:
	var bp := maxi(0, int(blocker.get("power", 0)))
	var attacker_power := maxi(0, int(attacker.get("power", 0)))
	var av := _card_value(attacker)
	var bv := _card_value(blocker)
	var attacker_dies := bp >= attacker_remaining
	var blocker_dies := attacker_power >= _remaining_toughness(blocker)
	if attacker_dies:
		return bv * 4 - av * 5 if blocker_dies else -(av * 10)
	return bv * 4 - bp * 2 if blocker_dies else -bp * 2 + attacker_power


# --- Combat pending decisions (blocking / resolving) ---


static func _choose_blocks(view: Dictionary, seat: int, candidates: Array, pending: Dictionary) -> Dictionary:
	var defenders := _as_array(pending.get("pending_defenders", []))
	var current_defender := int(defenders[0]) if not defenders.is_empty() else int(pending.get("attacker_seat", -1))
	var skip_action := _first_of_type(candidates, "skip_blocks")
	if seat != current_defender or not _has_type(candidates, "assign_blockers"):
		return skip_action if not skip_action.is_empty() else _fallback_action(candidates)
	var declarations := _as_array(pending.get("declarations", []))
	var skip_utility := _block_utility(view, seat, [], declarations)
	var best_assignment: Dictionary = {}
	var best_utility := MIN_SCORE
	var best_key := ""
	for raw in candidates:
		var action: Dictionary = raw
		if str(action.get("type", "")) != "assign_blockers":
			continue
		var assignments := _as_array(_payload(action).get("assignments", []))
		var utility := _block_utility(view, seat, assignments, declarations)
		var key := JSON.stringify(action)
		if best_assignment.is_empty() or utility > best_utility or (utility == best_utility and key < best_key):
			best_assignment = action
			best_utility = utility
			best_key = key
	if not skip_action.is_empty() and (best_assignment.is_empty() or skip_utility >= best_utility):
		return skip_action
	return best_assignment if not best_assignment.is_empty() else _fallback_action(candidates)


static func _block_utility(view: Dictionary, seat: int, assignments: Array, declarations: Array) -> int:
	var own_map := _own_battlefield_map(view)
	var attacker_map: Dictionary = {}
	for raw_player in _as_array(view.get("players", [])):
		for raw_card in _zone_cards(view, _as_dict(raw_player), "battlefield"):
			if raw_card is Dictionary and (raw_card as Dictionary).has("instance_id"):
				attacker_map[int((raw_card as Dictionary).get("instance_id", -1))] = raw_card
	var assigned_map: Dictionary = {}
	for raw_assignment in assignments:
		var assignment := _as_dict(raw_assignment)
		var attacker_id := int(assignment.get("attacker_instance_id", -1))
		if not assigned_map.has(attacker_id):
			assigned_map[attacker_id] = []
		(assigned_map[attacker_id] as Array).append(int(assignment.get("blocker_instance_id", -1)))
	var utility := 0
	var unblocked_damage := 0
	for raw_decl in declarations:
		var declaration := _as_dict(raw_decl)
		if int(declaration.get("target_seat", -1)) != seat:
			continue
		var attacker_id2 := int(declaration.get("instance_id", -1))
		var attacker := _as_dict(attacker_map.get(attacker_id2, {}))
		if attacker.is_empty():
			continue
		var attacker_power := maxi(0, int(attacker.get("power", 0)))
		var blocker_ids := _as_array(assigned_map.get(attacker_id2, []))
		if blocker_ids.is_empty():
			unblocked_damage += attacker_power
		else:
			utility += _resolve_block_utility(attacker, attacker_power, blocker_ids, own_map)
	var life := _player_life(view, seat)
	var lethal := LETHAL_BONUS if unblocked_damage > 0 and unblocked_damage >= life else 0
	utility -= unblocked_damage * LIFE_WEIGHT + lethal
	return utility


static func _resolve_block_utility(
	attacker: Dictionary, attacker_power: int, blocker_ids: Array, own_map: Dictionary
) -> int:
	var attacker_remaining := maxi(0, _remaining_toughness(attacker))
	var remaining_damage := attacker_power
	var total_blocker_power := 0
	var utility := 0
	for i in range(blocker_ids.size()):
		var blocker := _as_dict(own_map.get(int(blocker_ids[i]), {}))
		if blocker.is_empty():
			continue
		var blocker_power := maxi(0, int(blocker.get("power", 0)))
		total_blocker_power += blocker_power
		var lethal_needed := maxi(0, _remaining_toughness(blocker))
		var assigned := remaining_damage if i == blocker_ids.size() - 1 else mini(remaining_damage, lethal_needed)
		remaining_damage = maxi(0, remaining_damage - assigned)
		utility -= (_card_value(blocker) * DEATH_WEIGHT if assigned >= lethal_needed else assigned * DAMAGE_WEIGHT)
	if total_blocker_power >= attacker_remaining and attacker_remaining > 0:
		utility += _card_value(attacker) * KILL_WEIGHT
	else:
		utility += mini(total_blocker_power, attacker_remaining) * DAMAGE_WEIGHT
	return utility
