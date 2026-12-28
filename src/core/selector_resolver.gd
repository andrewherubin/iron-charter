class_name SelectorResolver
extends RefCounted
## Shared deterministic selector resolver (RESET-11, Lane B).
##
## The one implementation of controller relations, zones, kinds, selector
## filters/counts, hidden-zone fail-closed behavior, named selector slots,
## multi-target selection, and selection revalidation. Effects, static
## matching, triggers, legal actions, probes, and UI option lists all go
## through this module plus SelectorPredicates for the closed filter registry.
##
## Normalized selector shape (schema v2 / LEX §3.10):
##   {controller, zone, kinds, filters, count, min, optional, all, chooser}
## Legacy target specs (`scope` + `restrictions`) normalize through
## `selector_from_legacy_scope` so old content and schema v2 content share
## exactly one resolution path.

const IMPLEMENTED_RELATION_IDS := [
	"self",
	"friendly",
	"opposing",
	"any",
	"owner",
	"event_subject",
	"defending_player",
	"attacking_player",
	"active_player",
	"target_player",
	"target_opponent",
	"each_opponent",
]
const HIDDEN_OWN_HAND_RELATIONS := ["self", "friendly", "owner"]
const LEGACY_CARD_UNIT_KINDS := ["unit", "leader"]
const LEGACY_CARD_PERMANENT_KINDS := ["unit", "leader", "infrastructure"]


static func team_of(state: GameState, seat: int) -> String:
	return SelectorPredicates.team_of(state, seat)


static func is_opponent(state: GameState, actor: int, seat: int) -> bool:
	return SelectorPredicates.is_opponent(state, actor, seat)


static func _target_spec_uses_opponent_chooser(target_spec: Variant) -> bool:
	return target_spec is Dictionary and str((target_spec as Dictionary).get("chooser", "controller")) == "opponent"


static func _opponent_seats(state: GameState, controller: int) -> Array:
	var seats: Array = []
	if state != null and controller >= 0 and controller < state.players.size():
		for seat in range(state.players.size()):
			if state.is_player_alive(seat) and SelectorPredicates.is_opponent(state, controller, seat):
				seats.append(seat)
	return seats


## Resolves the seat that answers a selector's choice. `chooser: "controller"`
## keeps the ability actor; `chooser: "opponent"` routes to one living opposing
## seat (team-aware, never a teammate): explicit target context first, then the
## unique opposing controller among candidates, then the first living opponent
## in seat order (deterministic 1v1/FFA fallback; falls back to the controller
## only when no living opponent exists).
static func resolve_chooser_seat(
	state: GameState, controller: int, selector: Dictionary, context: Dictionary = {}
) -> int:
	var norm := normalize_selector(selector)
	if str(norm.get("chooser", "controller")) != "opponent" or state == null:
		return controller
	for seat in [
		SelectorPredicates.context_target_opponent_seat(context),
		SelectorPredicates.context_target_seat(context),
		SelectorPredicates.context_defending_seat(context),
		SelectorPredicates.context_attacking_seat(context),
	]:
		if _is_living_opponent(state, controller, int(seat)):
			return int(seat)
	var from_candidates := _single_opponent_from_candidates(state, controller, norm, context)
	if from_candidates >= 0:
		return from_candidates
	var opponents := _opponent_seats(state, controller)
	if not opponents.is_empty():
		return int(opponents[0])
	return controller


static func _is_living_opponent(state: GameState, controller: int, seat: int) -> bool:
	return (
		state != null
		and seat >= 0
		and seat < state.players.size()
		and state.is_player_alive(seat)
		and SelectorPredicates.is_opponent(state, controller, seat)
	)


static func _single_opponent_from_candidates(
	state: GameState, controller: int, norm: Dictionary, context: Dictionary
) -> int:
	var unique := -1
	if _is_player_selector(norm):
		for raw_seat in legal_players(state, controller, norm, context):
			var seat := int(raw_seat)
			if not _is_living_opponent(state, controller, seat):
				continue
			if unique >= 0 and unique != seat:
				return -1
			unique = seat
		return unique
	for raw_id in legal_cards(state, controller, norm, context):
		var card: Dictionary = state.card_instances.get(str(int(raw_id)), {})
		var card_controller := int(card.get("controller_seat", -1))
		if not _is_living_opponent(state, controller, card_controller):
			continue
		if unique >= 0 and unique != card_controller:
			return -1
		unique = card_controller
	return unique


static func normalize_selector(selector: Dictionary) -> Dictionary:
	var controller := str(selector.get("controller", "friendly"))
	var kinds := _normalize_kinds(selector.get("kinds", []))
	var is_player := kinds.has("player")
	var zone := str(selector.get("zone", ""))
	if is_player:
		zone = "player"
	elif zone == "":
		zone = "any" if controller == "self" else "battlefield"
	if kinds.is_empty():
		kinds = ["card"]
	var filters: Array = []
	var raw_filters = selector.get("filters", [])
	if raw_filters is Array:
		for raw_filter in raw_filters:
			var normalized_filter := SelectorPredicates.normalize_filter(raw_filter)
			if not str(normalized_filter.get("id", "")).is_empty():
				filters.append(normalized_filter)
	var optional := bool(selector.get("optional", false))
	var count := maxi(0, int(selector.get("count", 1)))
	var raw_min = selector.get("min", null)
	var min_count := 0 if optional else 1
	if raw_min != null:
		min_count = maxi(0, int(raw_min))
	var all_flag := bool(selector.get("all", false))
	if controller == "each_opponent":
		all_flag = true
	return {
		"controller": controller,
		"zone": zone,
		"kinds": kinds,
		"filters": filters,
		"count": count,
		"min": min_count,
		"optional": optional,
		"all": all_flag,
		"chooser": str(selector.get("chooser", "controller")),
	}


static func selector_from_legacy_scope(
	scope: String, restrictions: Array = [], target_spec: Dictionary = {}, for_players: bool = false
) -> Dictionary:
	var base: Dictionary
	if for_players:
		base = _legacy_player_scope_base(scope)
	else:
		base = _legacy_card_scope_base(scope)
	base["filters"] = _legacy_filters_to_list(restrictions)
	_apply_legacy_counts(base, target_spec)
	return normalize_selector(base)


static func selector_from_target_spec(
	target_spec: Dictionary, default_scope: String = "any_unit", for_players: bool = false
) -> Dictionary:
	var result: Dictionary
	if target_spec.has("controller") and not target_spec.has("scope"):
		result = normalize_selector(target_spec)
	else:
		var scope := str(target_spec.get("scope", default_scope))
		var restrictions: Array = []
		if target_spec.get("restrictions", []) is Array:
			restrictions = target_spec.get("restrictions", [])
		result = selector_from_legacy_scope(scope, restrictions, target_spec, for_players)
	return result


static func selector_requests_hidden_zone(selector: Dictionary) -> bool:
	var norm := normalize_selector(selector)
	var result := false
	if not _is_player_selector(norm):
		var zone := str(norm.get("zone", ""))
		if zone == "deck":
			result = true
		elif zone == "hand":
			result = not HIDDEN_OWN_HAND_RELATIONS.has(str(norm.get("controller", "")))
	return result


static func is_hidden_card_for_actor(state: GameState, actor: int, card: Dictionary) -> bool:
	var result := true
	if state != null and not card.is_empty():
		var zone := str(card.get("zone", ""))
		var controller := int(card.get("controller_seat", card.get("owner_seat", -1)))
		var owner := int(card.get("owner_seat", controller))
		result = false
		if zone == "deck":
			result = true
		elif zone == "hand":
			result = controller != actor or owner != actor
		elif zone == "operation_zone":
			result = controller != actor and not bool(card.get("face_up", false))
	return result


static func legal_cards(
	state: GameState, actor: int, selector: Dictionary, context: Dictionary = {}, viewer: int = -1
) -> Array:
	var out: Array = []
	var norm := normalize_selector(selector)
	var hidden_blocked := selector_requests_hidden_zone(norm)
	if viewer >= 0 and viewer != actor:
		# A non-controller chooser may only see cards visible to that viewer
		# (own hand/public zones); deck/hidden cards are filtered per card below.
		hidden_blocked = str(norm.get("zone", "")) == "deck"
	if state != null and not _is_player_selector(norm) and not hidden_blocked:
		for iid in _sorted_card_ids(state):
			var card: Dictionary = state.card_instances.get(str(iid), {})
			if not card.is_empty() and _card_matches_normalized(state, actor, card, norm, context, viewer):
				out.append(iid)
	return out


static func legal_players(state: GameState, actor: int, selector: Dictionary, context: Dictionary = {}) -> Array:
	var out: Array = []
	var norm := normalize_selector(selector)
	if state != null and _is_player_selector(norm):
		for seat in range(state.players.size()):
			if _player_matches_normalized(state, actor, seat, norm, context):
				out.append(seat)
	return out


static func legal_items(
	state: GameState, actor: int, selector: Dictionary, context: Dictionary = {}, viewer: int = -1
) -> Array:
	var norm := normalize_selector(selector)
	var out: Array = []
	if _is_player_selector(norm):
		for seat in legal_players(state, actor, norm, context):
			out.append({"kind": "player", "seat": int(seat)})
	else:
		for iid in legal_cards(state, actor, norm, context, viewer):
			out.append({"kind": "card", "instance_id": int(iid)})
	return out


static func is_legal_card(
	state: GameState, actor: int, iid: int, selector: Dictionary, context: Dictionary = {}, viewer: int = -1
) -> bool:
	var norm := normalize_selector(selector)
	var result := false
	var hidden_blocked := selector_requests_hidden_zone(norm)
	if viewer >= 0 and viewer != actor:
		hidden_blocked = str(norm.get("zone", "")) == "deck"
	if state != null and not _is_player_selector(norm) and not hidden_blocked:
		var card: Dictionary = state.card_instances.get(str(iid), {})
		if not card.is_empty():
			result = _card_matches_normalized(state, actor, card, norm, context, viewer)
	return result


static func is_legal_player(
	state: GameState, actor: int, seat: int, selector: Dictionary, context: Dictionary = {}
) -> bool:
	var norm := normalize_selector(selector)
	var result := false
	if state != null and _is_player_selector(norm):
		result = _player_matches_normalized(state, actor, seat, norm, context)
	return result


static func matches_card_selector(
	state: GameState, actor: int, card: Dictionary, selector: Dictionary, context: Dictionary = {}
) -> bool:
	var norm := normalize_selector(selector)
	var result := false
	if state != null and not card.is_empty() and not _is_player_selector(norm):
		result = _card_matches_normalized(state, actor, card, norm, context)
	return result


static func count_result(state: GameState, actor: int, selector: Dictionary, context: Dictionary = {}) -> Dictionary:
	var result := {"ok": false, "count": 0, "error": "INVALID_SELECTOR"}
	if state != null:
		var norm := normalize_selector(selector)
		if selector_requests_hidden_zone(norm) or _selector_may_read_hidden_operations(state, actor, norm):
			result = {"ok": false, "count": 0, "error": "HIDDEN_ZONE"}
		elif _is_player_selector(norm):
			result = {"ok": true, "count": legal_players(state, actor, norm, context).size(), "error": ""}
		else:
			result = {"ok": true, "count": legal_cards(state, actor, norm, context).size(), "error": ""}
	return result


static func count_matching(state: GameState, actor: int, selector: Dictionary, context: Dictionary = {}) -> int:
	var result := count_result(state, actor, selector, context)
	return int(result.get("count", 0)) if bool(result.get("ok", false)) else 0


static func validate_selection(
	state: GameState, actor: int, selector: Dictionary, selection: Variant, context: Dictionary = {}
) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_SELECTOR", "ids": [], "items": []}
	if state != null:
		var norm := normalize_selector(selector)
		if selector_requests_hidden_zone(norm):
			result = {"ok": false, "error": "HIDDEN_ZONE", "ids": [], "items": []}
		else:
			var is_player := _is_player_selector(norm)
			var option_ids: Array = (
				legal_players(state, actor, norm, context) if is_player else legal_cards(state, actor, norm, context)
			)
			var max_count := _max_count(norm, option_ids)
			var min_count := maxi(0, int(norm.get("min", 0)))
			var checked := _validate_selection_ids(selection, option_ids, min_count, max_count, is_player)
			if bool(checked.get("ok", false)):
				var ids: Array = checked.get("ids", [])
				var items: Array = []
				for raw_id in ids:
					items.append(_item_for_id(int(raw_id), is_player))
				result = {"ok": true, "error": "", "ids": ids, "items": items}
			else:
				result = {
					"ok": false,
					"error": str(checked.get("error", "INVALID_SELECTION")),
					"ids": [],
					"items": [],
				}
	return result


static func resolve_slot(
	state: GameState, actor: int, selector: Dictionary, context: Dictionary = {}, selection: Variant = null
) -> Dictionary:
	var norm := normalize_selector(selector)
	var is_player := _is_player_selector(norm)
	var result := {
		"ok": true,
		"error": "",
		"hidden_blocked": false,
		"needs_selection": false,
		"resolved": false,
		"is_player": is_player,
		"selector": norm,
		"options": [],
		"option_ids": [],
		"selection": [],
		"selected_ids": [],
		"count": 0,
	}
	if state == null:
		result["ok"] = false
		result["error"] = "INVALID_SELECTOR"
	elif selector_requests_hidden_zone(norm):
		result["ok"] = false
		result["error"] = "HIDDEN_ZONE"
		result["hidden_blocked"] = true
	else:
		var option_ids: Array = (
			legal_players(state, actor, norm, context) if is_player else legal_cards(state, actor, norm, context)
		)
		var options: Array = []
		for raw_id in option_ids:
			options.append(_item_for_id(int(raw_id), is_player))
		result["options"] = options
		result["option_ids"] = option_ids
		var max_count := _max_count(norm, option_ids)
		var min_count := maxi(0, int(norm.get("min", 0)))
		_apply_slot_choice(result, option_ids, max_count, min_count, is_player, selection)
	return result


static func resolve_named_selectors(
	state: GameState, actor: int, selectors: Dictionary, context: Dictionary = {}, selections: Dictionary = {}
) -> Dictionary:
	var slots_out: Dictionary = {}
	var errors: Array = []
	var ok := true
	var names: Array = []
	for raw_name in selectors.keys():
		names.append(str(raw_name))
	names.sort()
	for slot_name in names:
		var raw_selector = selectors.get(slot_name, null)
		if not (raw_selector is Dictionary):
			ok = false
			errors.append({"slot": slot_name, "error": "INVALID_SELECTOR"})
			continue
		var chosen: Variant = null
		if selections.has(slot_name):
			chosen = selections[slot_name]
		var slot_result := resolve_slot(state, actor, raw_selector, context, chosen)
		slots_out[slot_name] = slot_result
		if not bool(slot_result.get("ok", false)):
			ok = false
			errors.append({"slot": slot_name, "error": str(slot_result.get("error", "INVALID_SELECTOR"))})
	return {"ok": ok, "slots": slots_out, "errors": errors}


static func resolve_ability_selectors(
	state: GameState, actor: int, ability: Dictionary, context: Dictionary = {}, selections: Dictionary = {}
) -> Dictionary:
	var raw_selectors = ability.get("selectors", {})
	var result := {"ok": false, "slots": {}, "errors": [{"slot": "", "error": "INVALID_SELECTOR"}]}
	if raw_selectors is Dictionary:
		result = resolve_named_selectors(state, actor, raw_selectors, context, selections)
	return result


static func _normalize_kinds(raw_kinds: Variant) -> Array:
	var kinds: Array = []
	if raw_kinds is Array:
		for raw_kind in raw_kinds:
			var kind := str(raw_kind)
			if kind != "" and not kinds.has(kind):
				kinds.append(kind)
	return kinds


static func _is_player_selector(selector: Dictionary) -> bool:
	var kinds = selector.get("kinds", [])
	var result := kinds is Array and (kinds as Array).has("player")
	if not result:
		result = str(selector.get("zone", "")) == "player"
	return result


static func _selector_zone_matches(card: Dictionary, zone: String) -> bool:
	return zone == "" or zone == "any" or str(card.get("zone", "")) == zone


static func _card_kinds_match(card: Dictionary, kinds: Array) -> bool:
	var matched := kinds.is_empty()
	if not matched:
		for raw_kind in kinds:
			var kind := str(raw_kind)
			if kind != "player" and SelectorPredicates.card_kind_matches(card, kind):
				matched = true
				break
	return matched


static func _card_matches_normalized(
	state: GameState, actor: int, card: Dictionary, norm: Dictionary, context: Dictionary, viewer: int = -1
) -> bool:
	var matched := false
	var zone := str(norm.get("zone", ""))
	if _selector_zone_matches(card, zone):
		var kinds: Array = norm.get("kinds", [])
		var controller := str(norm.get("controller", ""))
		var visibility_seat := actor if viewer < 0 else viewer
		if is_hidden_card_for_actor(state, visibility_seat, card):
			matched = _hidden_card_matches_opaque(state, actor, card, norm, context)
		elif _card_kinds_match(card, kinds) and _relation_matches_card(state, actor, card, controller, context):
			matched = true
			var item := _card_item(card)
			var filters: Array = norm.get("filters", [])
			for raw_filter in filters:
				if not SelectorPredicates.filter_passes(state, actor, item, raw_filter, context):
					matched = false
					break
	return matched


static func _hidden_card_matches_opaque(
	state: GameState, actor: int, card: Dictionary, norm: Dictionary, context: Dictionary
) -> bool:
	var result := false
	if str(card.get("zone", "")) == "operation_zone":
		var filters: Array = norm.get("filters", [])
		if filters.is_empty() and _hidden_operation_kinds_match(norm.get("kinds", [])):
			result = _relation_matches_card(state, actor, card, str(norm.get("controller", "")), context)
	return result


static func _hidden_operation_kinds_match(kinds: Array) -> bool:
	var result := kinds.is_empty()
	if not result:
		for raw_kind in kinds:
			var kind := str(raw_kind)
			if kind == "card" or kind == "operation":
				result = true
				break
	return result


static func _selector_may_read_hidden_operations(state: GameState, actor: int, norm: Dictionary) -> bool:
	var result := false
	var zone := str(norm.get("zone", ""))
	var controller := str(norm.get("controller", ""))
	if (
		not _is_player_selector(norm)
		and (zone == "operation_zone" or zone == "any")
		and not HIDDEN_OWN_HAND_RELATIONS.has(controller)
	):
		for iid in _sorted_card_ids(state):
			var card: Dictionary = state.card_instances.get(str(iid), {})
			if (
				not card.is_empty()
				and str(card.get("zone", "")) == "operation_zone"
				and int(card.get("controller_seat", -1)) != actor
				and not bool(card.get("face_up", false))
			):
				result = true
				break
	return result


static func _player_matches_normalized(
	state: GameState, actor: int, seat: int, norm: Dictionary, context: Dictionary
) -> bool:
	var matched := false
	if seat >= 0 and seat < state.players.size() and state.is_player_alive(seat):
		var controller := str(norm.get("controller", ""))
		if _relation_matches_player(state, actor, seat, controller, context):
			matched = true
			var item := {"kind": "player", "seat": seat}
			var filters: Array = norm.get("filters", [])
			for raw_filter in filters:
				if not SelectorPredicates.filter_passes(state, actor, item, raw_filter, context):
					matched = false
					break
	return matched


static func _relation_matches_card(
	state: GameState, actor: int, card: Dictionary, relation: String, context: Dictionary
) -> bool:
	var iid := int(card.get("instance_id", -1))
	var controller := int(card.get("controller_seat", card.get("owner_seat", -1)))
	var owner := int(card.get("owner_seat", controller))
	var result := false
	match relation:
		"self":
			var source_id := SelectorPredicates.context_source_instance_id(context)
			result = source_id >= 0 and iid == source_id
		"friendly":
			result = controller == actor
		"opposing":
			result = SelectorPredicates.is_opponent(state, actor, controller)
		"any":
			result = true
		"owner":
			result = owner == actor
		"event_subject":
			result = SelectorPredicates.event_subject_instance_id(context) == iid
		"defending_player":
			var defending := SelectorPredicates.context_defending_seat(context)
			result = defending >= 0 and controller == defending
		"attacking_player":
			var attacking := SelectorPredicates.context_attacking_seat(context)
			result = attacking >= 0 and controller == attacking
		"active_player":
			result = controller == state.active_seat
		"target_player":
			var target := SelectorPredicates.context_target_seat(context)
			result = target >= 0 and controller == target
		"target_opponent":
			var explicit := SelectorPredicates.context_target_opponent_seat(context)
			if explicit >= 0:
				result = controller == explicit
			else:
				result = SelectorPredicates.is_opponent(state, actor, controller)
		"each_opponent":
			result = SelectorPredicates.is_opponent(state, actor, controller)
		"teammate":
			result = SelectorPredicates.is_teammate(state, actor, controller)
	return result


static func _relation_matches_player(
	state: GameState, actor: int, seat: int, relation: String, context: Dictionary
) -> bool:
	var result := false
	match relation:
		"self":
			result = seat == actor
		"friendly":
			result = seat == actor or SelectorPredicates.is_teammate(state, actor, seat)
		"opposing":
			result = SelectorPredicates.is_opponent(state, actor, seat)
		"any":
			result = true
		"owner":
			result = seat == actor
		"event_subject":
			result = SelectorPredicates.event_subject_seat(context) == seat
		"defending_player":
			var defending := SelectorPredicates.context_defending_seat(context)
			result = defending >= 0 and seat == defending
		"attacking_player":
			var attacking := SelectorPredicates.context_attacking_seat(context)
			result = attacking >= 0 and seat == attacking
		"active_player":
			result = seat == state.active_seat
		"target_player":
			var target := SelectorPredicates.context_target_seat(context)
			result = target >= 0 and seat == target
		"target_opponent":
			var explicit := SelectorPredicates.context_target_opponent_seat(context)
			if explicit >= 0:
				result = seat == explicit
			else:
				result = SelectorPredicates.is_opponent(state, actor, seat)
		"each_opponent":
			result = SelectorPredicates.is_opponent(state, actor, seat)
		"teammate":
			result = SelectorPredicates.is_teammate(state, actor, seat)
	return result


static func _legacy_card_scope_base(scope: String) -> Dictionary:
	var result: Dictionary
	match scope:
		"self":
			result = {"controller": "self", "zone": "any", "kinds": ["card"]}
		"friendly_unit":
			result = {"controller": "friendly", "zone": "battlefield", "kinds": LEGACY_CARD_UNIT_KINDS.duplicate()}
		"friendly_leader":
			result = {"controller": "friendly", "zone": "battlefield", "kinds": ["leader"]}
		"friendly_permanent":
			result = {"controller": "friendly", "zone": "battlefield", "kinds": LEGACY_CARD_PERMANENT_KINDS.duplicate()}
		"opposing_unit":
			result = {"controller": "opposing", "zone": "battlefield", "kinds": LEGACY_CARD_UNIT_KINDS.duplicate()}
		"any_unit":
			result = {"controller": "any", "zone": "battlefield", "kinds": LEGACY_CARD_UNIT_KINDS.duplicate()}
		"friendly_infrastructure":
			result = {"controller": "friendly", "zone": "battlefield", "kinds": ["infrastructure"]}
		"opposing_infrastructure":
			result = {"controller": "opposing", "zone": "battlefield", "kinds": ["infrastructure"]}
		"any_infrastructure":
			result = {"controller": "any", "zone": "battlefield", "kinds": ["infrastructure"]}
		"any_permanent":
			result = {"controller": "any", "zone": "battlefield", "kinds": LEGACY_CARD_PERMANENT_KINDS.duplicate()}
		"own_processed":
			result = {"controller": "friendly", "zone": "processing_zone", "kinds": ["card"]}
		"opposing_processed":
			result = {"controller": "opposing", "zone": "processing_zone", "kinds": ["card"]}
		"any_processed":
			result = {"controller": "any", "zone": "processing_zone", "kinds": ["card"]}
		"own_graveyard_card":
			result = {"controller": "friendly", "zone": "graveyard", "kinds": ["card"]}
		"opponent_graveyard_card":
			result = {"controller": "opposing", "zone": "graveyard", "kinds": ["card"]}
		"any_graveyard_card":
			result = {"controller": "any", "zone": "graveyard", "kinds": ["card"]}
		"own_exile_card":
			result = {"controller": "friendly", "zone": "exile", "kinds": ["card"]}
		"opponent_exile_card":
			result = {"controller": "opposing", "zone": "exile", "kinds": ["card"]}
		"any_exile_card":
			result = {"controller": "any", "zone": "exile", "kinds": ["card"]}
		"own_operation":
			result = {"controller": "friendly", "zone": "operation_zone", "kinds": ["card"]}
		"opponent_operation":
			result = {"controller": "opposing", "zone": "operation_zone", "kinds": ["card"]}
		"any_operation":
			result = {"controller": "any", "zone": "operation_zone", "kinds": ["card"]}
		_:
			result = {"controller": scope, "zone": "battlefield", "kinds": ["card"]}
	return result


static func _legacy_player_scope_base(scope: String) -> Dictionary:
	var relation := scope
	match scope:
		"any_player":
			relation = "any"
		"any_opponent", "specific_opponent":
			relation = "opposing"
		"teammate":
			relation = "teammate"
		"active_player", "defending_player", "target_player", "target_opponent", "attacking_player":
			relation = scope
		"each_opponent":
			relation = "each_opponent"
		"friendly", "opposing", "any", "owner", "event_subject", "self":
			relation = scope
	return {"controller": relation, "zone": "player", "kinds": ["player"]}


static func _legacy_filters_to_list(restrictions: Array) -> Array:
	var filters: Array = []
	for raw_restriction in restrictions:
		if raw_restriction is String:
			if str(raw_restriction) != "":
				filters.append(SelectorPredicates.normalize_filter(str(raw_restriction)))
		elif raw_restriction is Dictionary:
			var normalized := SelectorPredicates.normalize_filter(raw_restriction)
			if not str(normalized.get("id", "")).is_empty():
				filters.append(normalized)
	return filters


static func _apply_legacy_counts(selector: Dictionary, target_spec: Dictionary) -> void:
	if target_spec.has("optional"):
		selector["optional"] = bool(target_spec.get("optional", false))
	if target_spec.has("min"):
		selector["min"] = int(target_spec.get("min", 0))
	if target_spec.has("count"):
		selector["count"] = int(target_spec.get("count", 1))
	elif target_spec.has("max"):
		selector["count"] = int(target_spec.get("max", 1))
	if target_spec.has("all"):
		selector["all"] = bool(target_spec.get("all", false))
	if target_spec.has("chooser"):
		selector["chooser"] = str(target_spec.get("chooser", "controller"))


static func _sorted_card_ids(state: GameState) -> Array:
	var ids: Array = []
	for raw_key in state.card_instances.keys():
		ids.append(int(str(raw_key)))
	ids.sort()
	return ids


static func _card_item(card: Dictionary) -> Dictionary:
	return {"kind": "card", "instance_id": int(card.get("instance_id", -1)), "card": card}


static func _item_for_id(raw_id: int, is_player: bool) -> Dictionary:
	if is_player:
		return {"kind": "player", "seat": raw_id}
	return {"kind": "card", "instance_id": raw_id}


static func _max_count(norm: Dictionary, option_ids: Array) -> int:
	var all_flag := bool(norm.get("all", false))
	return option_ids.size() if all_flag else maxi(0, int(norm.get("count", 1)))


static func _apply_slot_choice(
	result: Dictionary, option_ids: Array, max_count: int, min_count: int, is_player: bool, selection: Variant
) -> void:
	var handled := false
	if selection != null:
		handled = true
		var checked := _validate_selection_ids(selection, option_ids, min_count, max_count, is_player)
		if bool(checked.get("ok", false)):
			_assign_slot_ids(result, checked.get("ids", []), is_player)
		else:
			result["ok"] = false
			result["error"] = str(checked.get("error", "INVALID_SELECTION"))
	elif bool(result.get("selector", {}).get("all", false)):
		handled = true
		if option_ids.size() >= min_count:
			_assign_slot_ids(result, option_ids, is_player)
		else:
			result["ok"] = false
			result["error"] = "NO_LEGAL_TARGET"
	if handled:
		return
	if option_ids.is_empty():
		if min_count <= 0:
			result["resolved"] = true
		else:
			result["ok"] = false
			result["error"] = "NO_LEGAL_TARGET"
	elif option_ids.size() == 1 and min_count <= 1 and max_count >= 1:
		_assign_slot_ids(result, option_ids, is_player)
	elif min_count == 0 and max_count == 0:
		result["resolved"] = true
	else:
		result["needs_selection"] = true


static func _assign_slot_ids(result: Dictionary, ids: Array, is_player: bool) -> void:
	var selection: Array = []
	for raw_id in ids:
		selection.append(_item_for_id(int(raw_id), is_player))
	result["ok"] = true
	result["error"] = ""
	result["resolved"] = true
	result["needs_selection"] = false
	result["selection"] = selection
	result["selected_ids"] = ids.duplicate()
	result["count"] = ids.size()


static func _validate_selection_ids(
	selection: Variant, option_ids: Array, min_count: int, max_count: int, is_player: bool
) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_SELECTION", "ids": []}
	if selection is Array:
		var raw_selection: Array = selection
		if raw_selection.size() >= min_count and raw_selection.size() <= max_count:
			var option_set: Dictionary = {}
			for raw_option in option_ids:
				option_set[int(raw_option)] = true
			var chosen: Array = []
			var seen: Dictionary = {}
			var valid := true
			for raw_entry in raw_selection:
				var parsed = _selection_id(raw_entry, is_player)
				if parsed == null:
					valid = false
					break
				var chosen_id := int(parsed)
				if seen.has(chosen_id) or not option_set.has(chosen_id):
					valid = false
					break
				seen[chosen_id] = true
				chosen.append(chosen_id)
			if valid:
				var canonical: Array = []
				for raw_option in option_ids:
					var option_id := int(raw_option)
					if seen.has(option_id):
						canonical.append(option_id)
				result = {"ok": true, "error": "", "ids": canonical}
	return result


static func _selection_id(entry: Variant, is_player: bool) -> Variant:
	var result: Variant = null
	if (entry is int or entry is float) and not (entry is bool):
		result = int(entry)
	elif entry is Dictionary:
		var dict_entry: Dictionary = entry
		if is_player and dict_entry.has("seat"):
			result = int(dict_entry.get("seat", -1))
		elif dict_entry.has("instance_id"):
			result = int(dict_entry.get("instance_id", -1))
		elif is_player and dict_entry.has("player"):
			var raw_player = dict_entry.get("player")
			if raw_player is Dictionary and (raw_player as Dictionary).has("seat"):
				result = int((raw_player as Dictionary).get("seat", -1))
			elif (raw_player is int or raw_player is float) and not (raw_player is bool):
				result = int(raw_player)
	return result
