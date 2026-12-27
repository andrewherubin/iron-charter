extends RefCounted
## Sacrifice (and shared destroy/sacrifice removal) scoring for HeuristicBot.
## Kept in a helper file so heuristic_bot.gd stays within the lint file-size limit.


static func score_destroy_or_sacrifice(view: Dictionary, seat: int, op: String, target: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty():
		return 0
	var value := _card_value(card)
	var kind := str(card.get("kind", ""))
	var enemy := _is_opponent(view, seat, int(card.get("controller_seat", -1)))
	if op == "destroy_permanent":
		var destroy_score := 20 + value * 5 + (10 if kind == "leader" else 0)
		return destroy_score if enemy else -destroy_score
	if enemy:
		if bool(card.get("is_token", false)):
			return 8 + value * 2
		return 16 + value * 5 + (10 if kind == "leader" else 0)
	return -(value + (2 if bool(card.get("is_token", false)) else 6))


static func score_each_sacrifice(view: Dictionary, seat: int, effect: Dictionary) -> int:
	var target_spec = effect.get("target", {})
	var scope := (
		str((target_spec as Dictionary).get("scope", "friendly_unit")) if target_spec is Dictionary else "friendly_unit"
	)
	var total := 0
	for raw_player in _as_array(view.get("players", [])):
		if not (raw_player is Dictionary):
			continue
		var zones = (raw_player as Dictionary).get("zones", {})
		if not (zones is Dictionary):
			continue
		var battlefield = (zones as Dictionary).get("battlefield", {})
		if not (battlefield is Dictionary):
			continue
		for raw_card in _as_array((battlefield as Dictionary).get("cards", [])):
			if raw_card is Dictionary and _matches(view, seat, raw_card, scope):
				total += score_destroy_or_sacrifice(
					view, seat, "sacrifice", {"instance_id": int((raw_card as Dictionary).get("instance_id", -1))}
				)
	return total


static func _matches(view: Dictionary, seat: int, card: Dictionary, scope: String) -> bool:
	var controller := int(card.get("controller_seat", -1))
	var kind := str(card.get("kind", ""))
	var unit_like := kind in ["unit", "leader"]
	var infra := kind == "infrastructure"
	var friendly := controller == seat
	var enemy := _is_opponent(view, seat, controller)
	var friendly_scopes := {
		"friendly_unit": unit_like,
		"friendly_leader": kind == "leader",
		"friendly_infrastructure": infra,
		"friendly_permanent": unit_like or infra,
	}
	if friendly and friendly_scopes.has(scope):
		return bool(friendly_scopes[scope])
	var enemy_scopes := {"opposing_unit": unit_like, "opposing_infrastructure": infra}
	if enemy and enemy_scopes.has(scope):
		return bool(enemy_scopes[scope])
	if scope == "any_unit":
		return unit_like
	if scope == "any_infrastructure":
		return infra
	return scope == "any_permanent" and (unit_like or infra)


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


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


static func _is_opponent(view: Dictionary, seat: int, other_seat: int) -> bool:
	if other_seat == seat or other_seat < 0:
		return false
	var player := _player_for_seat(view, seat)
	var other := _player_for_seat(view, other_seat)
	if player.is_empty() or other.is_empty() or int(other.get("status", 0)) != 0:
		return false
	var team_a := str(player.get("team", ""))
	return team_a == "" or team_a != str(other.get("team", ""))


static func _player_for_seat(view: Dictionary, seat: int) -> Dictionary:
	for raw in _as_array(view.get("players", [])):
		if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) == seat:
			return raw
	var you = view.get("you", {})
	return you if you is Dictionary and int((you as Dictionary).get("seat", -1)) == seat else {}


static func _find_card_anywhere(view: Dictionary, instance_id: int) -> Dictionary:
	if instance_id < 0:
		return {}
	for raw in _as_array(view.get("players", [])):
		if raw is Dictionary:
			var found := _find_in_player(raw, instance_id)
			if not found.is_empty():
				return found
	var you = view.get("you", {})
	return _find_in_player(you, instance_id) if you is Dictionary else {}


static func _find_in_player(player: Dictionary, instance_id: int) -> Dictionary:
	var zones = player.get("zones", {})
	if not (zones is Dictionary):
		return {}
	for zone_name in ["battlefield", "graveyard", "hand", "operation_zone", "processing_zone", "leader_zone"]:
		var zone = zones.get(zone_name, {})
		if not (zone is Dictionary):
			continue
		for raw in _as_array((zone as Dictionary).get("cards", [])):
			if raw is Dictionary and int((raw as Dictionary).get("instance_id", -1)) == instance_id:
				return raw
	return {}
