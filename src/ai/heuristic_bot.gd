class_name HeuristicBot
extends RefCounted
## Deterministic heuristic bot (M3.4 baseline CPU).
##
## Receives only a PlayerView dictionary (produced by the shared projection layer),
## legal action descriptors, and its seat. Never accesses GameEngine/GameState or
## mutates external state. All tie-breaking is deterministic (no RNG, no clock).

const GameStateScript = preload("res://src/core/state/game_state.gd")
const SacrificeScoring = preload("res://src/ai/heuristic_sacrifice.gd")
const CombatScoring = preload("res://src/ai/heuristic_combat.gd")

const TARGET_OPS := [
	"deal_damage",
	"destroy_permanent",
	"sacrifice",
	"return_to_hand",
	"modify_stats",
	"deal_damage_to_player",
	"discard_random",
	"add_debt",
	"pin_unit",
	"move_from_processing",
	"add_counter",
	"remove_counter",
	"add_status",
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
## Lab-only ablation policy switches. Default values preserve the live bot exactly.
const ABLATION_OPTIONS := {
	"optional_pay": ["default", "always", "never"],
	"attack_policy": ["default", "always_attack", "never_attack"],
	"block_policy": ["default", "always_block", "never_block"],
}


static func choose_action(view: Dictionary, legal_actions: Array, seat: int, options: Dictionary = {}) -> Dictionary:
	var candidates := _actions_for_seat(legal_actions, seat)
	if candidates.is_empty():
		return {}
	var non_concede: Array = []
	for raw in candidates:
		if str((raw as Dictionary).get("type", "")) != "concede":
			non_concede.append(raw)
	if non_concede.is_empty():
		return candidates[0]
	return _choose_non_concede(view, seat, non_concede, options)


static func _choose_non_concede(view: Dictionary, seat: int, candidates: Array, options: Dictionary = {}) -> Dictionary:
	var chosen: Dictionary = {}
	var pending_decisions := _as_array(view.get("pending_decisions", []))
	if not pending_decisions.is_empty() and pending_decisions[0] is Dictionary:
		var canonical_pending: Dictionary = pending_decisions[0]
		if int(canonical_pending.get("seat", -1)) == seat:
			return MechanicsScoring.choose_decision_action(view, seat, candidates, canonical_pending, options)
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
			chosen = CombatScoring._choose_blocks(view, seat, candidates, pending, options)
		else:
			chosen = _fallback_action(candidates)
	elif _has_type(candidates, "start_match"):
		chosen = _first_of_type(candidates, "start_match")
	else:
		var phase := int(view.get("phase", -1))
		if GameStateScript._is_development_phase(phase):
			chosen = _choose_development(view, seat, candidates)
		elif phase == GameStateScript.Phase.COMBAT:
			chosen = _choose_combat_declaration(view, seat, candidates, options)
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
	var best_score := MIN_SCORE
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


static func _score_effects_on_targets(
	view: Dictionary, seat: int, effects: Array, targets: Array, source_card: Dictionary = {}
) -> int:
	var total := 0
	for i in range(effects.size()):
		if not (effects[i] is Dictionary):
			continue
		var effect: Dictionary = effects[i]
		var target: Dictionary = {}
		if _effect_needs_target(effect) and not _effect_uses_runtime_target(effect):
			if i < targets.size() and targets[i] is Dictionary and not (targets[i] as Dictionary).is_empty():
				target = targets[i]
			elif not targets.is_empty():
				return -LETHAL_BONUS
		elif _effect_needs_target(effect) and i < targets.size() and targets[i] is Dictionary:
			target = targets[i]
		total += _score_effect(view, seat, effect, target, source_card)
	return total


static func _effect_uses_runtime_target(effect: Dictionary) -> bool:
	return (
		AstNodes.is_ast_node(effect)
		or str(effect.get("target_from", "")) != ""
		or str(effect.get("op", "")) == "move_counter"
	)


static func _score_ast_node(view: Dictionary, seat: int, node: Dictionary, source_card: Dictionary) -> int:
	var node_id := AstNodes.node_id(node)
	var result := 0
	if node_id == "if":
		var value_then := _score_effects_on_targets(view, seat, _as_array(node.get("then", [])), [], source_card)
		var value_else := _score_effects_on_targets(view, seat, _as_array(node.get("else", [])), [], source_card)
		var cond = node.get("condition", null)
		result = (value_then if bool(cond) else value_else) if cond is bool else maxi(value_then, value_else)
	elif node_id == "may":
		var then_list := _as_array(node.get("then", node.get("effects", [])))
		var benefit := _score_effects_on_targets(view, seat, then_list, [], source_card)
		var penalty := LaunchDecisions.may_cost_penalty(view, seat, node.get("cost", null), source_card)
		result = maxi(0, benefit - penalty)
	elif node_id == "choose_one":
		for raw_mode in _as_array(node.get("modes", [])):
			var mode_effects: Array = []
			if raw_mode is Dictionary:
				mode_effects = _as_array((raw_mode as Dictionary).get("effects", []))
			elif raw_mode is Array:
				mode_effects = raw_mode
			result = maxi(result, _score_effects_on_targets(view, seat, mode_effects, [], source_card))
	elif node_id == "for_each":
		var count := _ast_selector_count(view, seat, node.get("selector", null))
		var body := _as_array(node.get("body", node.get("effects", [])))
		result = _score_effects_on_targets(view, seat, body, [], source_card) * maxi(0, count)
	return result


static func _ast_selector_count(view: Dictionary, seat: int, raw_selector: Variant) -> int:
	var selector: Dictionary = {}
	if raw_selector is String:
		return 4 if str(raw_selector) in ["allies", "friendly", "opposing"] else 2
	if raw_selector is Dictionary:
		selector = raw_selector
	if selector.is_empty():
		return 2
	var controller := str(selector.get("controller", "friendly"))
	var kinds := _as_array(selector.get("kinds", []))
	var count := 0
	for raw_player in _as_array(view.get("players", [])):
		var other := _as_dict(raw_player)
		var other_seat := int(other.get("seat", -1))
		var friendly := other_seat == seat or not _is_opponent(view, seat, other_seat)
		if controller in ["opposing", "target_opponent"] and friendly:
			continue
		if controller == "friendly" and not friendly:
			continue
		if controller == "self" and other_seat != seat:
			continue
		for raw_card in _zone_cards(view, other, "battlefield"):
			var card := _as_dict(raw_card)
			var kind := str(card.get("kind", ""))
			if kinds.is_empty() or kinds.has(kind) or (kinds.has("permanent") and kind in ["unit", "infrastructure"]):
				count += 1
	return count


static func _score_effect(
	view: Dictionary, seat: int, effect: Dictionary, target: Dictionary, source_card: Dictionary = {}
) -> int:
	var op := str(effect.get("op", ""))
	if AstNodes.is_ast_node(effect):
		return _score_ast_node(view, seat, effect, source_card)
	if ExileScores.is_op(op):
		return ExileScores.score_effect(view, seat, effect, target)
	if (
		bool(effect.get("each", false))
		and (
			op in TARGET_OPS
			or op in ["lose_life", "gain_life", "add_counter", "remove_counter", "add_status", "deal_damage"]
		)
	):
		return _score_each_effect(view, seat, effect)
	var score := 0
	match op:
		"draw_cards":
			score = _score_draw(view, effect)
		"gain_life":
			score = LaunchEffects.score_gain_life(view, seat, effect, target)
		"lose_life":
			score = LaunchEffects.score_lose_life(view, seat, effect, target)
		"gain_resource_capacity":
			var cap_value := 12 if str(effect.get("faction", "")) == "generic" else 15
			score = maxi(0, int(effect.get("amount", 1))) * cap_value
		"spend_resource":
			score = -(maxi(0, int(effect.get("amount", 1))) * 8)
		"extra_processing", "extra_activation":
			score = 12
		"deal_damage_to_player":
			score = _score_damage_player(view, seat, effect, target)
		"discard_random":
			score = _score_discard_random(view, seat, target)
		"deal_damage":
			if target.has("seat"):
				score = LaunchEffects.score_damage_player(
					view, seat, maxi(0, int(effect.get("amount", 0))), int(target.get("seat", -1))
				)
			else:
				score = _score_damage_unit(view, seat, effect, target)
		"destroy_permanent", "sacrifice":
			score = SacrificeScoring.score_destroy_or_sacrifice(view, seat, op, target)
		"return_to_hand":
			score = _score_return_to_hand(view, seat, target)
		"modify_stats":
			score = _score_modify_stats(view, seat, effect, target)
		"create_token":
			score = LaunchMechanics.token_creation_score(view, seat, effect)
		"gain_shield":
			score = MechanicsScoring.gain_shield(view, seat, effect)
		"add_debt":
			score = MechanicsScoring.add_debt(view, seat, effect, target)
		"pin_unit":
			score = MechanicsScoring.pin_card_score(
				view, seat, _find_card_anywhere(view, int(target.get("instance_id", -1)))
			)
		"recover_unit":
			score = MechanicsScoring.recover_unit(view, seat, effect)
		"reclaim_processed":
			score = MechanicsScoring.reclaim_processed(view, seat, effect)
		"move_from_processing":
			score = MechanicsScoring.move_from_processing(view, seat, effect, target)
		"add_counter":
			score = LaunchEffects.score_add_counter(view, seat, effect, target, source_card)
		"remove_counter":
			score = LaunchEffects.score_remove_counter(view, seat, effect, target, source_card)
		"move_counter":
			score = LaunchEffects.score_move_counter(view, seat, effect, target, source_card)
		"add_status":
			score = LaunchEffects.score_add_status(view, seat, effect, target)
		"grant_capability":
			score = _score_grant_capability(view, seat, effect, target, source_card)
		"look_top_select", "search_deck", "mill_cards":
			score = LaunchDecisions.deck_effect_score(view, effect)
	return score


static func _score_grant_capability(
	view: Dictionary, seat: int, effect: Dictionary, target: Dictionary, source_card: Dictionary = {}
) -> int:
	var capability := str(effect.get("capability", ""))
	if capability == "":
		return 0
	var value := 4
	match capability:
		"cannot_be_blocked":
			value = 10
		"must_be_blocked":
			value = 6
		"cannot_block":
			value = -7
		"must_attack":
			value = 2
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty() and not source_card.is_empty():
		var scope := str(_as_dict(effect.get("target", {})).get("scope", "self"))
		if scope in ["self", "friendly_unit", "friendly_leader", "friendly_permanent"]:
			card = source_card
	if card.is_empty():
		return value
	var enemy := _is_opponent(view, seat, int(card.get("controller_seat", -1)))
	return -value if enemy else value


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
	return LaunchEffects.score_damage_player(view, seat, amount, target_seat)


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


static func _score_create_token(view: Dictionary, seat: int, effect: Dictionary) -> int:
	return LaunchMechanics.token_creation_score(view, seat, effect)


static func _score_each_effect(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var op := str(effect.get("op", ""))
	var target_spec := _as_dict(effect.get("target", {}))
	var scope := str(target_spec.get("scope", "any_unit"))
	var amount := maxi(0, int(effect.get("amount", 0)))
	var score := 0
	if op in ["add_counter", "remove_counter", "add_status", "lose_life", "gain_life"]:
		return LaunchEffects.score_each_effect(view, seat, effect)
	if op == "modify_stats":
		score = _score_each_stats(view, seat, effect, scope)
	elif op == "add_debt":
		score = _score_each_debt(view, seat, str(target_spec.get("scope", "any_opponent")), amount)
	elif op == "pin_unit":
		score = _score_each_pin(view, seat, str(target_spec.get("scope", "opposing_unit")))
	elif op == "move_from_processing":
		score = MechanicsScoring.each_move_from_processing(view, seat, effect)
	elif op == "sacrifice":
		score = SacrificeScoring.score_each_sacrifice(view, seat, effect)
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
			score += MechanicsScoring.debt_value(view, other, amount)
	return score


static func _score_each_pin(view: Dictionary, seat: int, scope: String) -> int:
	var score := 0
	for card in _matching_battlefield(view, seat, scope):
		score += MechanicsScoring.pin_card_score(view, seat, card)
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
			score += LaunchEffects.score_damage_player(view, seat, amount, other)
		elif _is_opponent(view, seat, other) and hitting_opponents:
			score += LaunchEffects.score_damage_player(view, seat, amount, other)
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
		score = _score_deploy_unit(view, seat, action)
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


static func _score_process_action(view: Dictionary, seat: int, action: Dictionary) -> int:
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
	return score + _process_faction_bonus(view, hand, instance_id, faction) + LaunchMechanics.process_bonus(view, seat)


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


static func _score_deploy_unit(view: Dictionary, seat: int, action: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(_payload(action).get("instance_id", -1)))
	if card.is_empty():
		return -10
	return 20 + _card_value(card) * 4 + LaunchMechanics.card_keyword_value(view, seat, card, true)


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
			elif (
				(
					op
					in [
						"create_token",
						"gain_shield",
						"add_debt",
						"pin_unit",
						"recover_unit",
						"reclaim_processed",
						"move_from_processing",
						"add_counter",
						"remove_counter",
						"add_status",
						"lose_life",
						"move_counter",
						"look_top_select",
						"search_deck",
						"mill_cards",
					]
				)
				or ExileScores.is_op(op)
				or AstNodes.is_ast_node(effect)
			):
				var is_targeted := _effect_needs_target(effect) and not _effect_uses_runtime_target(effect)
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
	var effect_score := _score_effects_on_targets(view, seat, effects, targets, card)
	if effect_score <= 0:
		return effect_score - 10
	var cost_penalty := LaunchDecisions.cost_raw_penalty(
		view, seat, card.get("cost_components", card.get("cost", {})), payload.get("payment", {}), card, {}
	)
	return 10 + effect_score * 2 - cost_penalty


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
			if _effect_needs_target(effect) and not _effect_uses_runtime_target(effect):
				total += _score_targeted_effect_potential(effect)
			else:
				total += _score_effect(view, seat, effect, {}, card)
	return total


static func _score_targeted_effect_potential(effect: Dictionary) -> int:
	var op := str(effect.get("op", ""))
	var scope := str(_as_dict(effect.get("target", {})).get("scope", ""))
	var score := 0
	if op in ["deal_damage_to_player", "discard_random", "deal_damage", "destroy_permanent"]:
		score = 22
	elif op == "return_to_hand":
		score = -8 if scope == "friendly_unit" else 22
	elif op == "modify_stats":
		score = 12 if scope in ["friendly_unit", "self"] else 22
	elif op == "add_debt":
		score = -8 if scope in ["self", "teammate"] else 14
	elif op in ["add_counter", "remove_counter"]:
		var counter_id := str(effect.get("counter", ""))
		var own_bad := ["friendly_unit", "friendly_leader", "self", "friendly_permanent"]
		if counter_id in ["command", "leverage"]:
			score = 18 if scope in ["self", "friendly_unit"] else 12
		elif counter_id in ["debt", "ward"]:
			score = 16 if scope not in ["self", "friendly"] else 12
		elif op == "add_counter":
			score = 18 if scope in own_bad or scope == "" else 10
		else:
			score = 16 if scope in ["opposing_unit", "any_unit", "any_permanent"] else -8
	elif op in ["add_status", "pin_unit"]:
		score = -8 if scope in ["friendly_unit", "friendly_leader", "self"] else 22
	elif op in ["lose_life", "damage_player"]:
		score = 16 if scope in ["any_opponent", "each_opponent", "defending_player", "specific_opponent"] else -8
	elif op == "sacrifice":
		var bad_scopes := ["friendly_unit", "friendly_leader", "self", "friendly_permanent", "friendly_infrastructure"]
		score = -8 if scope in bad_scopes else 22
	elif op == "move_from_processing":
		var destination := str(effect.get("destination", "hand"))
		if scope in ["own_processed", "self"]:
			score = 26 if destination == "battlefield" else (18 if destination == "hand" else -4)
		elif scope == "opposing_processed":
			score = -12 if destination == "battlefield" else 20
		else:
			score = 16 if destination != "battlefield" else -4
	elif ExileScores.is_op(op):
		score = ExileScores.potential(op, scope)
	return score


static func _score_activate_doctrine(view: Dictionary, seat: int, action: Dictionary) -> int:
	if _zone_count(view, _you(view), "deck") <= 0:
		return -20
	var payload := _payload(action)
	var doctrine := _as_dict(_you(view).get("doctrine", {}))
	if not bool(doctrine.get("has_activated_ability", true)):
		return -100
	var effects := _as_array(doctrine.get("effects", []))
	var targets := _as_array(payload.get("targets", []))
	var effect_score := 0
	if not effects.is_empty():
		effect_score = _score_effects_on_targets(view, seat, effects, targets, {})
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
	var component_cost := _as_array(ability.get("cost_components", []))
	var has_component_cost := (
		not component_cost.is_empty()
		and not (component_cost.size() == 1 and str(_as_dict(component_cost[0]).get("type", "")) == "resources")
	)
	if (
		ability.is_empty()
		or (
			not bool(ability.get("once_per_turn", false))
			and int(_as_dict(ability.get("limits", {})).get("per_game", 0)) <= 0
			and free_activation <= 0
			and not has_component_cost
		)
	):
		return -10
	var effects := _as_array(ability.get("effects", []))
	var targets := _as_array(payload.get("targets", []))
	var effect_score := _score_effects_on_targets(view, seat, effects, targets, card)
	if effect_score <= 0:
		return effect_score - 10
	var penalty := _payment_total(_as_dict(payload.get("payment", {}))) * 2
	penalty += LaunchDecisions.ability_cost_penalty(view, seat, card, ability, payload.get("payment", {}))
	return 5 + effect_score * 2 - penalty


static func _payment_total(payment: Dictionary) -> int:
	var total := 0
	var resource_ids := ["commerce", "government", "industry", "military", "underworld", "generic"]
	for key in payment.keys():
		var raw = payment[key]
		if raw is Dictionary:
			total += _payment_total(raw)
		elif (raw is int or raw is float) and resource_ids.has(str(key)):
			total += maxi(0, int(raw))
	return total


# --- Combat declarations ---


static func _choose_combat_declaration(
	view: Dictionary, seat: int, candidates: Array, options: Dictionary = {}
) -> Dictionary:
	var policy := str(options.get("attack_policy", "default"))
	if policy == "never_attack":
		var hold_action := _first_of_type(candidates, "end_phase")
		if not hold_action.is_empty():
			return hold_action
	var attack_scored: Array = []
	if policy == "always_attack":
		for raw_attack in candidates:
			if raw_attack is Dictionary and str((raw_attack as Dictionary).get("type", "")) == "declare_attackers":
				var attack_action: Dictionary = raw_attack
				(
					attack_scored
					. append(
						{
							"action": attack_action,
							"score": CombatScoring._score_declare_attackers(view, seat, attack_action),
						}
					)
				)
		if not attack_scored.is_empty():
			return _best_scored_action(attack_scored)
	var scored: Array = []
	var forced_attack_required := not _has_type(candidates, "end_phase")
	for raw in candidates:
		var action: Dictionary = raw
		var action_type := str(action.get("type", ""))
		var score := -1
		if action_type == "end_phase":
			score = 0
		elif action_type == "declare_attackers":
			score = CombatScoring._score_declare_attackers(view, seat, action)
		elif action_type == "activate_ability":
			score = _score_activate_ability(view, seat, action)
		if action_type == "end_phase" or score > 0 or (forced_attack_required and action_type == "declare_attackers"):
			scored.append({"action": action, "score": score})
	return _best_scored_action(scored) if not scored.is_empty() else _fallback_action(candidates)
