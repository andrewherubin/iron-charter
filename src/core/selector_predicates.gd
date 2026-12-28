class_name SelectorPredicates
extends RefCounted
## Closed selector predicate registry and shared card/player value helpers
## (RESET-11, Lane B). SelectorResolver owns resolution; ExpressionEvaluator
## owns boolean expressions. Both call these predicates so rules exist once.
##
## Optional state-field contracts consumed from RESET-12/13/17 (fields are
## absent on legacy cards/players and default to zero/fail-closed):
##   card["counters"]: Dictionary[counter_id -> int] (e.g. {"+1/+1": 2})
##   card["statuses"]: Dictionary[status_id -> bool] (legacy "pinned" bool also read)
##   card["keywords"]: Array of keyword ids / {id: keyword_id}
##   card["entered_turn"] or card["entered_turn_number"]: int turn number
##   player["counters"]: Dictionary[counter_id -> int]
##   player["statuses"]: Dictionary[status_id -> bool]
## Effective power/toughness read card["power"]/card["toughness"] (current
## effective values maintained by StatEffects), falling back to base + counters.

const IMPLEMENTED_FILTER_IDS := [
	"power_lte",
	"power_gte",
	"toughness_lte",
	"toughness_gte",
	"has_counter",
	"player_counter_gte",
	"unit_count_gte",
	"is_token",
	"is_ready",
	"is_committed",
	"is_summoning_sick",
	"is_attacking",
	"is_blocking",
	"has_status",
	"has_keyword",
	"entered_this_turn",
	"faction_any",
	"subtype_any",
	"other",
	"can_block",
	"can_attack",
]
const UNIT_LIKE_KINDS := ["unit", "leader"]


static func team_of(state: GameState, seat: int) -> String:
	var result := ""
	if state != null:
		var player: Dictionary = state.get_player(seat)
		if not player.is_empty():
			result = str(player.get("team", ""))
	return result


static func is_opponent(state: GameState, actor: int, seat: int) -> bool:
	var result := false
	if state != null and seat != actor:
		var actor_team := team_of(state, actor)
		var target_team := team_of(state, seat)
		result = actor_team == "" or target_team == "" or actor_team != target_team
	return result


static func is_teammate(state: GameState, actor: int, seat: int) -> bool:
	var result := false
	if state != null and seat != actor:
		var actor_team := team_of(state, actor)
		var target_team := team_of(state, seat)
		result = actor_team != "" and target_team == actor_team
	return result


static func normalize_filter(raw: Variant) -> Dictionary:
	var result := {"id": "", "params": {}}
	if raw is String:
		result["id"] = str(raw)
	elif raw is Dictionary:
		var source: Dictionary = raw
		var raw_id = source.get("id", source.get("filter", source.get("op", "")))
		var params: Dictionary = {}
		var raw_params = source.get("params", {})
		if raw_params is Dictionary:
			for key in (raw_params as Dictionary).keys():
				params[str(key)] = (raw_params as Dictionary)[key]
		for key in source.keys():
			var key_text := str(key)
			if key_text in ["id", "filter", "op", "params"]:
				continue
			if not params.has(key_text):
				params[key_text] = source[key]
		if source.has("value") and not params.has("n") and not params.has("amount"):
			params["n"] = source["value"]
		result = {"id": str(raw_id), "params": params}
	return result


static func filter_passes(
	state: GameState, actor: int, item: Dictionary, raw_filter: Variant, context: Dictionary = {}
) -> bool:
	var result := false
	if state != null and item is Dictionary:
		var filter_spec := normalize_filter(raw_filter)
		var filter_id := str(filter_spec.get("id", ""))
		var params: Dictionary = filter_spec.get("params", {})
		match filter_id:
			"power_lte":
				result = _filter_stat(state, item, "power", "lte", params)
			"power_gte":
				result = _filter_stat(state, item, "power", "gte", params)
			"toughness_lte":
				result = _filter_stat(state, item, "toughness", "lte", params)
			"toughness_gte":
				result = _filter_stat(state, item, "toughness", "gte", params)
			"has_counter":
				result = _filter_has_counter(state, item, params)
			"player_counter_gte":
				result = _filter_player_counter_gte(state, actor, item, params, context)
			"unit_count_gte":
				result = _filter_unit_count_gte(state, item, params)
			"is_token":
				var card_token = _item_card(state, item)
				result = _item_is_card(item) and not card_token.is_empty() and bool(card_token.get("is_token", false))
			"is_ready":
				var card_ready = _item_card(state, item)
				result = (
					_item_is_card(item)
					and not card_ready.is_empty()
					and bool(card_ready.get("ready", false))
					and not bool(card_ready.get("committed", false))
				)
			"is_committed":
				var card_committed = _item_card(state, item)
				result = (
					_item_is_card(item)
					and not card_committed.is_empty()
					and bool(card_committed.get("committed", false))
				)
			"is_summoning_sick":
				var card_sick = _item_card(state, item)
				result = (
					_item_is_card(item) and not card_sick.is_empty() and bool(card_sick.get("summoning_sick", false))
				)
			"is_attacking":
				var card_attacking = _item_card(state, item)
				result = _item_is_card(item) and not card_attacking.is_empty() and _is_attacking(state, card_attacking)
			"is_blocking":
				var card_blocking = _item_card(state, item)
				result = _item_is_card(item) and not card_blocking.is_empty() and _is_blocking(state, card_blocking)
			"has_status":
				result = _filter_has_status(state, item, params)
			"has_keyword":
				var card_keyword = _item_card(state, item)
				var keyword_id := _string_param(params, ["keyword", "keyword_id", "value"])
				result = (
					keyword_id != ""
					and _item_is_card(item)
					and not card_keyword.is_empty()
					and _card_has_keyword(card_keyword, keyword_id)
				)
			"entered_this_turn":
				var card_entered = _item_card(state, item)
				result = (
					_item_is_card(item)
					and not card_entered.is_empty()
					and _entered_this_turn(state, card_entered, context)
				)
			"faction_any":
				result = _filter_faction_any(state, item, params)
			"subtype_any":
				result = _filter_subtype_any(state, item, params)
			"other":
				var card_other = _item_card(state, item)
				if _item_is_card(item) and not card_other.is_empty():
					var source_id := context_source_instance_id(context)
					result = source_id < 0 or int(card_other.get("instance_id", -1)) != source_id
			"can_block":
				var card_can_block = _item_card(state, item)
				result = (
					_item_is_card(item) and not card_can_block.is_empty() and DerivedState.can_block(card_can_block)
				)
			"can_attack":
				var card_can_attack = _item_card(state, item)
				result = (
					_item_is_card(item) and not card_can_attack.is_empty() and DerivedState.can_attack(card_can_attack)
				)
			"cost_lte":
				result = false
			_:
				result = false
	return result


static func card_kind_matches(card: Dictionary, kind: String) -> bool:
	var card_kind := str(card.get("kind", ""))
	var matched := false
	match kind:
		"card":
			matched = card_kind != ""
		"unit":
			matched = card_kind in UNIT_LIKE_KINDS
		"leader":
			matched = card_kind == "leader"
		"infrastructure":
			matched = card_kind == "infrastructure"
		"directive":
			matched = card_kind == "directive"
		"operation":
			matched = card_kind == "operation"
		"permanent":
			matched = card_kind in ["unit", "leader", "infrastructure"]
	return matched


static func effective_power(card: Dictionary) -> int:
	var result := 0
	if not card.is_empty():
		if card.has("power"):
			result = int(card.get("power", 0))
		else:
			result = int(card.get("base_power", 0)) + card_counter_value(card, "+1/+1")
	return result


static func effective_toughness(card: Dictionary) -> int:
	var result := 0
	if not card.is_empty():
		if card.has("toughness"):
			result = int(card.get("toughness", 0))
		else:
			result = int(card.get("base_toughness", 0)) + card_counter_value(card, "+1/+1")
	return result


static func card_counter_value(card: Dictionary, counter_id: String) -> int:
	var result := 0
	if not card.is_empty() and counter_id != "":
		var raw_counters = card.get("counters", null)
		if raw_counters is Dictionary and (raw_counters as Dictionary).has(counter_id):
			result = int((raw_counters as Dictionary).get(counter_id, 0))
		elif counter_id == "+1/+1" and card.has("plus_one_counters"):
			result = int(card.get("plus_one_counters", 0))
		elif card.has(counter_id):
			result = int(card.get(counter_id, 0))
	return result


static func player_counter_value(player: Dictionary, counter_id: String) -> int:
	var result := 0
	if not player.is_empty() and counter_id != "":
		var raw_counters = player.get("counters", null)
		if raw_counters is Dictionary and (raw_counters as Dictionary).has(counter_id):
			result = int((raw_counters as Dictionary).get(counter_id, 0))
		elif player.has(counter_id):
			var raw = player.get(counter_id, 0)
			if raw is int or raw is float:
				result = int(raw)
		elif counter_id in ["debt", "ward", "command", "leverage", "shield"]:
			result = int(player.get(counter_id, 0))
	return result


static func resolve_player_ref_seats(
	state: GameState, actor: int, ref: String, context: Dictionary = {}, item: Dictionary = {}
) -> Array:
	var seats: Array = []
	if state != null and ref != "":
		var raw_refs = context.get("player_refs", null)
		if raw_refs is Dictionary and (raw_refs as Dictionary).has(ref):
			seats = _seats_from_value(state, (raw_refs as Dictionary)[ref])
		else:
			seats = _resolve_player_ref_unmapped(state, actor, ref, context, item)
	return seats


static func context_source_instance_id(context: Dictionary) -> int:
	var result := -1
	if context.has("source_instance_id"):
		var raw = context.get("source_instance_id", -1)
		if raw is int or raw is float:
			result = int(raw)
	elif context.has("source"):
		var source = context.get("source")
		if source is Dictionary and (source as Dictionary).has("instance_id"):
			result = int((source as Dictionary).get("instance_id", -1))
		elif source is int or source is float:
			result = int(source)
	return result


static func event_subject_instance_id(context: Dictionary) -> int:
	var result := -1
	if context.has("event_subject_kind") and str(context.get("event_subject_kind", "")) == "player":
		return result
	for key in ["event_subject_instance_id", "event_subject"]:
		if result < 0 and context.has(key):
			var raw = context.get(key)
			if raw is Dictionary and (raw as Dictionary).has("instance_id"):
				result = int((raw as Dictionary).get("instance_id", -1))
			elif raw is int or raw is float:
				result = int(raw)
	var event = context.get("event", null)
	if result < 0 and event is Dictionary:
		var event_dict: Dictionary = event
		if event_dict.has("subject"):
			var subject = event_dict.get("subject")
			if subject is Dictionary and (subject as Dictionary).has("instance_id"):
				result = int((subject as Dictionary).get("instance_id", -1))
			elif (subject is int or subject is float) and str(event_dict.get("subject_kind", "")) != "player":
				result = int(subject)
	for key in ["subject", "entered_instance_id", "destroyed_instance_id", "sacrificed_instance_id"]:
		if result < 0 and context.has(key):
			var raw_subject = context.get(key)
			if raw_subject is Dictionary and (raw_subject as Dictionary).has("instance_id"):
				result = int((raw_subject as Dictionary).get("instance_id", -1))
			elif raw_subject is int or raw_subject is float:
				result = int(raw_subject)
	return result


static func event_subject_seat(context: Dictionary) -> int:
	var result := -1
	if context.has("event_subject_seat"):
		result = int(context.get("event_subject_seat", -1))
	var event = context.get("event", null)
	if result < 0 and event is Dictionary:
		var event_dict: Dictionary = event
		if event_dict.has("subject_seat"):
			result = int(event_dict.get("subject_seat", -1))
		elif str(event_dict.get("subject_kind", "")) == "player" and event_dict.has("subject"):
			var subject = event_dict.get("subject")
			if subject is int or subject is float:
				result = int(subject)
	if result < 0 and context.has("event_subject_kind") and str(context.get("event_subject_kind", "")) == "player":
		var raw_subject = context.get("event_subject", null)
		if raw_subject is int or raw_subject is float:
			result = int(raw_subject)
		elif raw_subject is Dictionary and (raw_subject as Dictionary).has("seat"):
			result = int((raw_subject as Dictionary).get("seat", -1))
	return result


static func context_defending_seat(context: Dictionary) -> int:
	var result := -1
	for key in ["defending_seat", "defending_player", "defender_seat"]:
		if result < 0 and context.has(key):
			result = _seat_from_value(context.get(key))
	var event = context.get("event", null)
	if result < 0 and event is Dictionary:
		var event_dict: Dictionary = event
		for key in ["defending_seat", "defending_player"]:
			if result < 0 and event_dict.has(key):
				result = _seat_from_value(event_dict.get(key))
		var event_context = event_dict.get("context", null)
		if result < 0 and event_context is Dictionary and (event_context as Dictionary).has("defending_seat"):
			result = int((event_context as Dictionary).get("defending_seat", -1))
	return result


static func context_attacking_seat(context: Dictionary) -> int:
	var result := -1
	for key in ["attacking_seat", "attacker_seat", "attacking_player"]:
		if result < 0 and context.has(key):
			result = _seat_from_value(context.get(key))
	var event = context.get("event", null)
	if result < 0 and event is Dictionary:
		var event_dict: Dictionary = event
		for key in ["attacking_seat", "attacker_seat"]:
			if result < 0 and event_dict.has(key):
				result = _seat_from_value(event_dict.get(key))
		var event_context = event_dict.get("context", null)
		if result < 0 and event_context is Dictionary and (event_context as Dictionary).has("attacker_seat"):
			result = int((event_context as Dictionary).get("attacker_seat", -1))
	return result


static func context_target_seat(context: Dictionary) -> int:
	var result := -1
	for key in ["target_seat", "target_player", "target_seat_id"]:
		if result < 0 and context.has(key):
			result = _seat_from_value(context.get(key))
	if result < 0 and context.get("target", null) is Dictionary:
		var target: Dictionary = context.get("target", {})
		if target.has("seat"):
			result = int(target.get("seat", -1))
	return result


static func context_target_opponent_seat(context: Dictionary) -> int:
	var result := -1
	for key in ["target_opponent_seat", "target_opponent"]:
		if result < 0 and context.has(key):
			result = _seat_from_value(context.get(key))
	return result


static func _filter_stat(state: GameState, item: Dictionary, stat: String, op: String, params: Dictionary) -> bool:
	var n = _int_param(params, ["n", "value", "amount"])
	var result := false
	if n != null and _item_is_card(item):
		var card := _item_card(state, item)
		if not card.is_empty():
			var value := effective_power(card) if stat == "power" else effective_toughness(card)
			result = value <= int(n) if op == "lte" else value >= int(n)
	return result


static func _filter_has_counter(state: GameState, item: Dictionary, params: Dictionary) -> bool:
	var counter_id := _string_param(params, ["counter", "counter_id"])
	var n = _int_param(params, ["n", "value", "amount"])
	var required := 1 if n == null else int(n)
	var result := false
	if counter_id != "":
		if _item_is_card(item):
			var card := _item_card(state, item)
			result = not card.is_empty() and card_counter_value(card, counter_id) >= required
		elif str(item.get("kind", "")) == "player":
			var player: Dictionary = state.get_player(int(item.get("seat", -1)))
			result = not player.is_empty() and player_counter_value(player, counter_id) >= required
	return result


static func _filter_player_counter_gte(
	state: GameState, actor: int, item: Dictionary, params: Dictionary, context: Dictionary
) -> bool:
	var player_ref := _string_param(params, ["player", "player_ref", "ref", "scope"])
	var counter_id := _string_param(params, ["counter", "counter_id"])
	var n = _int_param(params, ["n", "value", "amount"])
	var result := false
	if player_ref != "" and counter_id != "" and n != null:
		var seats := resolve_player_ref_seats(state, actor, player_ref, context, item)
		if not seats.is_empty():
			result = true
			for raw_seat in seats:
				var player: Dictionary = state.get_player(int(raw_seat))
				if player.is_empty() or player_counter_value(player, counter_id) < int(n):
					result = false
					break
	return result


static func _filter_unit_count_gte(state: GameState, item: Dictionary, params: Dictionary) -> bool:
	var n = _int_param(params, ["n", "value", "amount"])
	var seat := -1
	if _item_is_card(item):
		var card := _item_card(state, item)
		if not card.is_empty():
			seat = int(card.get("controller_seat", -1))
	elif str(item.get("kind", "")) == "player":
		seat = int(item.get("seat", -1))
	return n != null and seat >= 0 and _unit_count_for_seat(state, seat) >= int(n)


static func _filter_has_status(state: GameState, item: Dictionary, params: Dictionary) -> bool:
	var status_id := _string_param(params, ["status", "status_id", "value"])
	var result := false
	if status_id != "":
		if _item_is_card(item):
			var card := _item_card(state, item)
			result = not card.is_empty() and _card_has_status(card, status_id)
		elif str(item.get("kind", "")) == "player":
			var player: Dictionary = state.get_player(int(item.get("seat", -1)))
			result = not player.is_empty() and _player_has_status(player, status_id)
	return result


static func _filter_faction_any(state: GameState, item: Dictionary, params: Dictionary) -> bool:
	var result := false
	var wanted := _string_list_param(params, ["factions", "faction", "values"])
	if _item_is_card(item) and not wanted.is_empty():
		var card := _item_card(state, item)
		if not card.is_empty():
			var card_factions := _card_factions(card)
			for faction_id in wanted:
				if card_factions.has(faction_id):
					result = true
					break
	return result


static func _filter_subtype_any(state: GameState, item: Dictionary, params: Dictionary) -> bool:
	var result := false
	var wanted := _string_list_param(params, ["subtypes", "subtype", "traits", "values"])
	if _item_is_card(item) and not wanted.is_empty():
		var card := _item_card(state, item)
		if not card.is_empty():
			var card_subtypes := _card_subtypes(card)
			for subtype_id in wanted:
				if card_subtypes.has(subtype_id):
					result = true
					break
	return result


static func _resolve_player_ref_unmapped(
	state: GameState, actor: int, ref: String, context: Dictionary, item: Dictionary
) -> Array:
	var seats: Array = []
	var card := _item_card(state, item)
	match ref:
		"self", "actor", "ability_controller":
			seats = [actor]
		"controller":
			if _item_is_card(item) and not card.is_empty():
				seats = [int(card.get("controller_seat", actor))]
			elif str(item.get("kind", "")) == "player":
				seats = [int(item.get("seat", actor))]
			else:
				seats = [actor]
		"owner":
			if _item_is_card(item) and not card.is_empty():
				seats = [int(card.get("owner_seat", actor))]
			elif str(item.get("kind", "")) == "player":
				seats = [int(item.get("seat", actor))]
			else:
				seats = [actor]
		"active_player":
			seats = [state.active_seat]
		"defending_player":
			var defending := context_defending_seat(context)
			if defending >= 0:
				seats = [defending]
		"attacking_player":
			var attacking := context_attacking_seat(context)
			if attacking >= 0:
				seats = [attacking]
		"target_player":
			var target := context_target_seat(context)
			if target >= 0:
				seats = [target]
		"target_opponent":
			var explicit := context_target_opponent_seat(context)
			if explicit >= 0:
				seats = [explicit]
			else:
				seats = _opponent_seats(state, actor)
		"each_opponent":
			seats = _opponent_seats(state, actor)
	if seats.is_empty() and context.has(ref):
		seats = _seats_from_value(state, context[ref])
	return seats


static func _opponent_seats(state: GameState, actor: int) -> Array:
	var seats: Array = []
	for seat in range(state.players.size()):
		if state.is_player_alive(seat) and is_opponent(state, actor, seat):
			seats.append(seat)
	return seats


static func _item_is_card(item: Dictionary) -> bool:
	return str(item.get("kind", "")) == "card"


static func _item_card(state: GameState, item: Dictionary) -> Dictionary:
	var card: Dictionary = {}
	if state != null and _item_is_card(item):
		var cached = item.get("card", null)
		if cached is Dictionary and not (cached as Dictionary).is_empty():
			card = cached
		else:
			var iid := int(item.get("instance_id", -1))
			if iid >= 0:
				card = state.card_instances.get(str(iid), {})
	return card


static func _seat_from_value(value: Variant) -> int:
	var result := -1
	if value is int or value is float:
		result = int(value)
	elif value is Dictionary and (value as Dictionary).has("seat"):
		result = int((value as Dictionary).get("seat", -1))
	return result


static func _seats_from_value(state: GameState, value: Variant) -> Array:
	var out: Array = []
	if value is int or value is float:
		var seat := int(value)
		if not state.get_player(seat).is_empty():
			out.append(seat)
	elif value is Array:
		for raw in value:
			var raw_seat := _seat_from_value(raw)
			if raw_seat >= 0 and not out.has(raw_seat) and not state.get_player(raw_seat).is_empty():
				out.append(raw_seat)
	elif value is Dictionary and (value as Dictionary).has("seat"):
		var dict_seat := int((value as Dictionary).get("seat", -1))
		if dict_seat >= 0 and not state.get_player(dict_seat).is_empty():
			out.append(dict_seat)
	return out


static func _int_param(params: Dictionary, names: Array) -> Variant:
	var result: Variant = null
	for raw_name in names:
		if result != null:
			break
		var key := str(raw_name)
		if params.has(key):
			var value = params[key]
			if (value is int or value is float) and not (value is bool):
				result = int(value)
			elif value is String and str(value).is_valid_int():
				result = int(str(value))
	return result


static func _string_param(params: Dictionary, names: Array) -> String:
	var result := ""
	for raw_name in names:
		if result != "":
			break
		var key := str(raw_name)
		if params.has(key):
			var value = params[key]
			if value is String or value is StringName:
				result = str(value)
			elif (value is int or value is float) and not (value is bool):
				result = str(value)
	return result


static func _string_list_param(params: Dictionary, names: Array) -> Array:
	var out: Array = []
	for raw_name in names:
		if not out.is_empty():
			break
		var key := str(raw_name)
		if params.has(key):
			var value = params[key]
			if value is Array:
				for raw_item in value:
					if raw_item is String or raw_item is StringName:
						out.append(str(raw_item))
			elif value is String or value is StringName:
				out = [str(value)]
	return out


static func _card_factions(card: Dictionary) -> Array:
	var out: Array = []
	var raw_factions = card.get("factions", [])
	if raw_factions is Array:
		for raw_faction in raw_factions:
			out.append(str(raw_faction))
	var single_faction := str(card.get("faction", ""))
	if single_faction != "" and not out.has(single_faction):
		out.append(single_faction)
	return out


static func _card_subtypes(card: Dictionary) -> Array:
	var out: Array = []
	for field in ["subtypes", "traits"]:
		var raw = card.get(field, [])
		if raw is Array:
			for raw_item in raw:
				var text := str(raw_item)
				if text != "" and not out.has(text):
					out.append(text)
	return out


static func _card_has_status(card: Dictionary, status_id: String) -> bool:
	var result := false
	var raw_statuses = card.get("statuses", null)
	if raw_statuses is Dictionary and bool((raw_statuses as Dictionary).get(status_id, false)):
		result = true
	elif status_id == "pinned" and bool(card.get("pinned", false)):
		result = true
	return result


static func _player_has_status(player: Dictionary, status_id: String) -> bool:
	var result := false
	var raw_statuses = player.get("statuses", null)
	if raw_statuses is Dictionary and bool((raw_statuses as Dictionary).get(status_id, false)):
		result = true
	return result


static func _card_has_keyword(card: Dictionary, keyword_id: String) -> bool:
	var result := false
	var raw_keywords = card.get("keywords", [])
	if raw_keywords is Array:
		for raw_entry in raw_keywords:
			if raw_entry is String and str(raw_entry) == keyword_id:
				result = true
			elif raw_entry is Dictionary:
				var entry: Dictionary = raw_entry
				if str(entry.get("id", entry.get("keyword", ""))) == keyword_id:
					result = true
	var raw_abilities = card.get("abilities", [])
	if not result and raw_abilities is Array:
		for raw_ability in raw_abilities:
			if raw_ability is Dictionary:
				var ability: Dictionary = raw_ability
				if str(ability.get("keyword", ability.get("keyword_id", ""))) == keyword_id:
					result = true
	return result


static func _entered_this_turn(state: GameState, card: Dictionary, context: Dictionary) -> bool:
	var result := false
	var iid := int(card.get("instance_id", -1))
	var override_ids = context.get("entered_this_turn_ids", null)
	if override_ids is Array and (override_ids as Array).has(iid):
		result = true
	elif card.has("entered_turn"):
		result = int(card.get("entered_turn", -2)) == state.turn_number
	elif card.has("entered_turn_number"):
		result = int(card.get("entered_turn_number", -2)) == state.turn_number
	return result


static func _unit_count_for_seat(state: GameState, seat: int) -> int:
	var count := 0
	var player: Dictionary = state.get_player(seat)
	if not player.is_empty():
		for raw_iid in player.get("zones", {}).get("battlefield", []):
			var card: Dictionary = state.card_instances.get(str(int(raw_iid)), {})
			if (
				not card.is_empty()
				and str(card.get("zone", "")) == "battlefield"
				and int(card.get("controller_seat", -1)) == seat
				and str(card.get("kind", "")) in UNIT_LIKE_KINDS
			):
				count += 1
	return count


static func _is_attacking(state: GameState, card: Dictionary) -> bool:
	var result := bool(card.get("attacking", false)) or bool(card.get("is_attacking", false))
	var iid := int(card.get("instance_id", -1))
	if not result and iid >= 0:
		for raw_container in [state.deferred_combat, state.pending_decision]:
			if result or not (raw_container is Dictionary):
				continue
			var declarations = (raw_container as Dictionary).get("declarations", [])
			if declarations is Array:
				for raw_entry in declarations:
					if raw_entry is Dictionary and int((raw_entry as Dictionary).get("instance_id", -1)) == iid:
						result = true
						break
	return result


static func _is_blocking(state: GameState, card: Dictionary) -> bool:
	var result := bool(card.get("blocking", false)) or bool(card.get("is_blocking", false))
	var iid := int(card.get("instance_id", -1))
	if not result and iid >= 0:
		for raw_container in [state.deferred_combat, state.pending_decision]:
			if result or not (raw_container is Dictionary):
				continue
			var blockers = (raw_container as Dictionary).get("blockers", [])
			if blockers is Array:
				for raw_entry in blockers:
					if raw_entry is Dictionary and int((raw_entry as Dictionary).get("blocker_instance_id", -1)) == iid:
						result = true
						break
	return result
