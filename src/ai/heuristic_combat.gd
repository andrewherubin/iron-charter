class_name HeuristicCombat
extends RefCounted
## Combat declaration, block assignment, and blocked/unblocked damage utility
## scoring for HeuristicBot (PlayerView-only, deterministic).

const SacrificeScoring = preload("res://src/ai/heuristic_sacrifice.gd")

const LIFE_WEIGHT := 4
const KILL_WEIGHT := 6
const DEATH_WEIGHT := 6
const DAMAGE_WEIGHT := 1
const LETHAL_BONUS := 10000
const MIN_SCORE := -2147483647


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


static func _payload(action: Dictionary) -> Dictionary:
	return _as_dict(action.get("payload", {}))


static func _zone_cards(_view: Dictionary, player: Dictionary, zone_name: String) -> Array:
	var zone := _as_dict(_as_dict(player.get("zones", {})).get(zone_name, {}))
	return _as_array(zone.get("cards", []))


static func _player_for_seat(view: Dictionary, seat: int) -> Dictionary:
	for raw in _as_array(view.get("players", [])):
		if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) == seat:
			return raw
	var you := _as_dict(view.get("you", {}))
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


static func _own_battlefield_map(view: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw in _zone_cards(view, _as_dict(view.get("you", {})), "battlefield"):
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
	var target_seat := int(target_player.get("seat", -1))
	var effective_pool := LaunchMechanics.effective_life_pool(view, target_seat)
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
		if CapabilityRules.cannot_be_blocked(attacker) or blockers.is_empty():
			total += no_block_score
			dealt_damage += power
			continue
		var lethal_threat := dealt_damage + power >= effective_pool and power > 0
		var forced_block := CapabilityRules.must_be_blocked(attacker)
		var best_index := -1
		var best_outcome := MIN_SCORE
		var best_through := 0
		for i in range(blockers.size()):
			var blocker: Dictionary = blockers[i]
			if used.has(int(blocker.get("instance_id", -1))):
				continue
			var preview := MechanicsScoring.blocked_attack_preview(attacker, [blocker])
			var through := int(preview.get("player_damage", 0))
			var outcome := (
				MechanicsScoring.attack_block_outcome(
					attacker, remaining, blocker, int(preview.get("effective_power", power))
				)
				+ through * 10
			)
			if best_index < 0 or outcome < best_outcome:
				best_outcome = outcome
				best_index = i
				best_through = through
		if best_index >= 0 and (forced_block or lethal_threat or best_outcome < no_block_score):
			used[int((blockers[best_index] as Dictionary).get("instance_id", -1))] = true
			total += best_outcome
			dealt_damage += best_through
		else:
			total += no_block_score
			dealt_damage += power
	total += LETHAL_BONUS if dealt_damage >= effective_pool and target_life > 0 else 0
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
		if bool(card.get("pinned", false)) or bool(_as_dict(card.get("statuses", {})).get("pinned", false)):
			continue
		if not CapabilityRules.can_block(card):
			continue
		if _remaining_toughness(card) > 0:
			result.append(card)
	return result


# --- Combat pending decisions (blocking / resolving) ---


static func _choose_blocks(
	view: Dictionary, seat: int, candidates: Array, pending: Dictionary, bot_options: Dictionary = {}
) -> Dictionary:
	var defenders := _as_array(pending.get("pending_defenders", []))
	var pending_submission := false
	for raw_defender in defenders:
		if int(raw_defender) == seat:
			pending_submission = true
			break
	var skip_action := _first_of_type(candidates, "skip_blocks")
	if not pending_submission or not _has_type(candidates, "assign_blockers"):
		return skip_action if not skip_action.is_empty() else _fallback_action(candidates)
	var block_policy := str(bot_options.get("block_policy", "default"))
	if block_policy == "never_block" and not skip_action.is_empty():
		return skip_action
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
	if block_policy == "always_block" and not best_assignment.is_empty():
		return best_assignment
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
	var defender_has_blocker := not _blocker_pool(view, _player_for_seat(view, seat)).is_empty()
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
		if CapabilityRules.cannot_be_blocked(attacker):
			unblocked_damage += attacker_power
		elif blocker_ids.is_empty():
			unblocked_damage += attacker_power
			if CapabilityRules.must_be_blocked(attacker) and defender_has_blocker:
				utility -= LETHAL_BONUS
		else:
			var blocker_cards: Array = []
			for raw_bid in blocker_ids:
				if own_map.has(int(raw_bid)):
					blocker_cards.append(own_map[int(raw_bid)])
			var preview := MechanicsScoring.blocked_attack_preview(attacker, blocker_cards)
			unblocked_damage += int(preview.get("player_damage", 0))
			var effective_power := maxi(0, int(preview.get("effective_power", attacker_power)))
			utility += _resolve_block_utility(attacker, effective_power, blocker_ids, own_map)
	var life := _player_life(view, seat)
	var ward := LaunchMechanics.ward_for_seat(view, seat)
	var lethal := LETHAL_BONUS if unblocked_damage > 0 and unblocked_damage >= life + ward else 0
	var absorbed := mini(unblocked_damage, ward)
	var life_damage := maxi(0, unblocked_damage - absorbed)
	utility -= life_damage * LIFE_WEIGHT + absorbed * 4 + lethal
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
