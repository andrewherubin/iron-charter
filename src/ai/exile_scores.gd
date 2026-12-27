class_name ExileScores
extends RefCounted
## Deterministic HeuristicBot scoring helpers for exile/blink effects.
## Operates only on the public PlayerView dictionary passed by the caller.

const OPS := ["exile", "blink", "exile_on_death", "return_from_exile"]
const OWN_TARGET_SCOPES := [
	"friendly_unit",
	"friendly_leader",
	"friendly_infrastructure",
	"friendly_permanent",
	"self",
	"own_graveyard_card",
	"own_exile_card",
	"teammate",
]
const BLINK_SCOPES := [
	"friendly_unit",
	"friendly_leader",
	"friendly_infrastructure",
	"friendly_permanent",
	"self",
]
const FRIENDLY_SCOPES := [
	"friendly_unit",
	"friendly_leader",
	"friendly_infrastructure",
	"friendly_permanent",
	"own_graveyard_card",
	"own_exile_card",
]
const ENEMY_SCOPES := [
	"opposing_unit",
	"opposing_infrastructure",
	"opposing_graveyard_card",
	"opponent_exile_card",
]


static func is_op(op: String) -> bool:
	return op in OPS


static func effect_needs_target(effect: Dictionary, target_ops: Array) -> bool:
	if bool(effect.get("each", false)):
		return false
	var op := str(effect.get("op", ""))
	return op in target_ops or is_op(op)


static func potential(op: String, scope: String) -> int:
	if op == "exile":
		return -4 if scope in OWN_TARGET_SCOPES else 20
	if op == "blink":
		return 14 if scope in BLINK_SCOPES else -8
	if op == "exile_on_death":
		return 16 if scope in BLINK_SCOPES else -8
	if op == "return_from_exile":
		return 12 if scope == "own_exile_card" else -8
	return 0


static func score_effect(view: Dictionary, seat: int, effect: Dictionary, target: Dictionary) -> int:
	var op := str(effect.get("op", ""))
	if bool(effect.get("each", false)):
		var spec := _as_dict(effect.get("target", {}))
		var scope := str(spec.get("scope", "any_unit"))
		return score_each(view, seat, op, scope)
	match op:
		"exile":
			return score_exile(view, seat, target)
		"blink":
			return score_blink(view, seat, target)
		"exile_on_death":
			return score_exile_on_death(view, seat, target)
		"return_from_exile":
			return score_return_from_exile(view, seat, target)
	return 0


static func score_exile(view: Dictionary, seat: int, target: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty():
		return 0
	var zone := str(card.get("zone", ""))
	var value := _card_value(card)
	var enemy := _is_opponent(view, seat, int(card.get("controller_seat", -1)))
	if enemy and zone == "graveyard":
		return 8 + value * 2
	if enemy:
		return 20 + value * 5 + (10 if str(card.get("kind", "")) == "leader" else 0)
	if zone == "graveyard":
		return -(4 + value)
	return -(20 + value * 5)


static func score_blink(view: Dictionary, seat: int, target: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return 0
	if _is_opponent(view, seat, int(card.get("controller_seat", -1))):
		return -(20 + _card_value(card) * 5)
	if bool(card.get("is_token", false)):
		return -_card_value(card)
	var score := 10 + _card_value(card) * 2
	if int(card.get("damage", 0)) > 0 or bool(card.get("pinned", false)):
		score += 6
	return score


static func score_exile_on_death(view: Dictionary, seat: int, target: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return 0
	if _is_opponent(view, seat, int(card.get("controller_seat", -1))):
		return -(15 + _card_value(card) * 3)
	if bool(card.get("exile_on_death", false)):
		return 0
	var score := 10 + _card_value(card) * 2
	if str(card.get("kind", "")) == "leader":
		score += 8
	return score


static func score_return_from_exile(view: Dictionary, seat: int, target: Dictionary) -> int:
	var card := _find_card_anywhere(view, int(target.get("instance_id", -1)))
	if card.is_empty() or str(card.get("zone", "")) != "exile":
		return 0
	if int(card.get("owner_seat", -1)) == seat:
		var score := 10 + _card_value(card) * 2
		if str(card.get("kind", "")) == "leader":
			score += 8
		return score
	return -(10 + _card_value(card) * 2)


static func score_each(view: Dictionary, seat: int, op: String, scope: String) -> int:
	var total := 0
	for raw_player in _as_array(view.get("players", [])):
		if not (raw_player is Dictionary):
			continue
		var player: Dictionary = raw_player
		var zones: Array = ["battlefield"]
		if scope in ["any_graveyard_card", "own_graveyard_card", "opposing_graveyard_card"]:
			zones = ["graveyard"]
		elif scope in ["any_exile_card", "own_exile_card", "opponent_exile_card"]:
			zones = ["exile"]
		for zone_name in zones:
			for raw_card in _zone_cards(player, str(zone_name)):
				if not (raw_card is Dictionary):
					continue
				var card: Dictionary = raw_card
				var controller := int(card.get("controller_seat", -1))
				var owner := int(card.get("owner_seat", controller))
				var friendly_side := controller == seat if str(zone_name) == "battlefield" else owner == seat
				if scope in FRIENDLY_SCOPES and not friendly_side:
					continue
				if scope in ENEMY_SCOPES and friendly_side:
					continue
				var effect := {"op": op, "target": {"scope": scope}}
				total += score_effect(view, seat, effect, {"instance_id": int(card.get("instance_id", -1))})
	return total


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


static func _zone_cards(player: Dictionary, zone_name: String) -> Array:
	var zone := _as_dict(_as_dict(player.get("zones", {})).get(zone_name, {}))
	return _as_array(zone.get("cards", []))


static func _player_for_seat(view: Dictionary, seat: int) -> Dictionary:
	for raw in _as_array(view.get("players", [])):
		if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) == seat:
			return raw
	var you := _as_dict(view.get("you", {}))
	return you if int(you.get("seat", -1)) == seat else {}


static func _find_card_anywhere(view: Dictionary, instance_id: int) -> Dictionary:
	if instance_id < 0:
		return {}
	for raw_player in _as_array(view.get("players", [])):
		var player := _as_dict(raw_player)
		for zone_name in ["battlefield", "processing_zone", "graveyard", "exile", "leader_zone", "hand"]:
			for raw_card in _zone_cards(player, zone_name):
				if raw_card is Dictionary and int((raw_card as Dictionary).get("instance_id", -1)) == instance_id:
					return raw_card
	for zone_name in ["battlefield", "processing_zone", "graveyard", "exile", "leader_zone", "hand"]:
		for raw_card in _zone_cards(_as_dict(view.get("you", {})), zone_name):
			if raw_card is Dictionary and int((raw_card as Dictionary).get("instance_id", -1)) == instance_id:
				return raw_card
	return {}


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
