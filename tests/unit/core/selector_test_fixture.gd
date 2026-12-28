extends RefCounted
## Shared fixture helpers for RESET-11 selector/expression tests.

const GameEngineScript = preload("res://src/core/engine.gd")


static func new_engine(seat_count: int = 2, with_teams: bool = false) -> GameEngineScript:
	var factions := ["industry", "military", "commerce", "government"]
	var players: Array = []
	for seat in range(seat_count):
		var player := {
			"name": "P%d" % (seat + 1),
			"primary_faction": str(factions[seat % factions.size()]),
			"deck_config": [],
		}
		if with_teams:
			player["team"] = "red" if seat % 2 == 0 else "blue"
		players.append(player)
	var engine = GameEngineScript.create_match({"match_id": "selector_test", "seed": 1, "players": players})
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	return engine


static func add_card(engine: GameEngineScript, seat: int, iid: int, zone: String, props: Dictionary = {}) -> Dictionary:
	var state = engine.state
	var kind := str(props.get("kind", "unit"))
	var power := int(props.get("power", 1))
	var toughness := int(props.get("toughness", 1))
	var default_face_up := not zone in ["deck", "hand", "operation_zone"]
	var card := {
		"instance_id": iid,
		"card_id": str(props.get("card_id", "card_%d" % iid)),
		"name": str(props.get("name", "Card %d" % iid)),
		"kind": kind,
		"factions": (props.get("factions", ["industry"]) as Array).duplicate(),
		"cost": {"generic": int(props.get("cost", 0)), "pips": {}},
		"power": power,
		"base_power": int(props.get("base_power", power)),
		"toughness": toughness,
		"base_toughness": int(props.get("base_toughness", toughness)),
		"abilities": (props.get("abilities", []) as Array).duplicate(true),
		"abilities_used": {},
		"effects": [],
		"trigger": "",
		"may": false,
		"owner_seat": int(props.get("owner_seat", seat)),
		"controller_seat": int(props.get("controller_seat", seat)),
		"zone": zone,
		"face_up": bool(props.get("face_up", default_face_up)),
		"ready": bool(props.get("ready", zone == "battlefield")),
		"committed": bool(props.get("committed", false)),
		"summoning_sick": bool(props.get("summoning_sick", false)),
		"damage": 0,
		"processed_faction": "",
	}
	var skip_fields := [
		"kind",
		"factions",
		"cost",
		"power",
		"base_power",
		"toughness",
		"base_toughness",
		"abilities",
		"owner_seat",
		"controller_seat",
		"face_up",
		"ready",
		"committed",
		"summoning_sick",
	]
	for raw_key in props.keys():
		var key := str(raw_key)
		if key in skip_fields:
			continue
		var value = props[raw_key]
		if value is Dictionary or value is Array:
			card[key] = (value as Variant).duplicate(true)
		else:
			card[key] = value
	state.card_instances[str(iid)] = card
	var zones: Dictionary = state.players[seat]["zones"]
	if not (zones[zone] as Array).has(iid):
		(zones[zone] as Array).append(iid)
	return card


static func card_item(card: Dictionary) -> Dictionary:
	return {"kind": "card", "instance_id": int(card.get("instance_id", -1)), "card": card}


static func with_source(context: Dictionary, source_id: int) -> Dictionary:
	var copy := context.duplicate(true)
	copy["source_instance_id"] = source_id
	return copy
