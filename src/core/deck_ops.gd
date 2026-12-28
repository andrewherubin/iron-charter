class_name DeckOps
extends RefCounted
## Own-deck look/search/mill primitives (designer-approved reopening 2026-12-28).
##
## Closed launch ops:
## - look_top_select: look at top N of own deck, choose up to K matching cards
##   to hand (private owner decision), put the rest on the bottom preserving
##   top-to-bottom order.
## - search_deck: search own deck for matching cards, choose up to K, reveal
##   selected cards publicly (`card_revealed`), put them into hand, then shuffle
##   the deck deterministically with DeterministicRng (`deck_shuffled`).
## - mill_cards: put top N of own deck into graveyard with public
##   `card_entered_graveyard` events; no prompt.
##
## Hidden-information boundary: selectors/filters here may only target the
## acting player's own deck (controller self/owner, zone deck). Normal selector
## resolution still fails closed for deck lookups; only these explicit ops read
## the owner's deck, and only via owner-private `hidden_zone_search` decisions.

const MAX_TOP_COUNT := 10
const MAX_TAKE_COUNT := 6
const LOOK_TOP_SELECT := "look_top_select"
const SEARCH_DECK := "search_deck"
const MILL_CARDS := "mill_cards"
const PRIVATE_CHOICE_OPS: Array[String] = ["look_top_select", "search_deck"]
const DECK_OPS: Array[String] = ["look_top_select", "search_deck", "mill_cards"]
const DECISION_KIND := "hidden_zone_search"
const BOTTOM_ORDER := "looked_top_to_bottom_preserved"
const SEARCH_FAILURE_SHUFFLES := false
const ALLOWED_SELECTOR_CONTROLLERS: Array[String] = ["self", "owner"]
const ALLOWED_SELECTOR_KINDS: Array[String] = [
	"card",
	"unit",
	"leader",
	"infrastructure",
	"directive",
	"operation",
	"permanent",
]


static func is_deck_op(op: String) -> bool:
	return DECK_OPS.has(op)


static func is_private_choice_op(op: String) -> bool:
	return PRIVATE_CHOICE_OPS.has(op)


static func validate_effect(effect: Dictionary, _context: Dictionary = {}) -> Dictionary:
	var op := str(effect.get("op", ""))
	if not DECK_OPS.has(op):
		return {"ok": false, "error": "INVALID_EFFECT"}
	if effect.has("count") and op == SEARCH_DECK:
		return {"ok": false, "error": "INVALID_EFFECT"}
	if op == MILL_CARDS:
		return _validate_mill_effect(effect)
	return _validate_look_search_effect(effect, op)


static func _validate_mill_effect(effect: Dictionary) -> Dictionary:
	var ok := (
		not effect.has("take")
		and not effect.has("selector")
		and _strict_int_in_range(effect.get("count", 1), 0, MAX_TOP_COUNT)
	)
	return {"ok": ok, "error": "" if ok else "INVALID_EFFECT"}


static func _validate_look_search_effect(effect: Dictionary, op: String) -> Dictionary:
	var ok := _strict_int_in_range(effect.get("take", 1), 0, MAX_TAKE_COUNT)
	if ok and op == LOOK_TOP_SELECT:
		ok = _strict_int_in_range(effect.get("count", 1), 0, MAX_TOP_COUNT)
	var raw_selector = effect.get("selector", null)
	if ok and raw_selector != null:
		if raw_selector is String:
			ok = _is_identifier(str(raw_selector))
		elif raw_selector is Dictionary:
			ok = bool(_validate_inline_selector(raw_selector).get("ok", false))
		else:
			ok = false
	return {"ok": ok, "error": "" if ok else "INVALID_EFFECT"}


static func _strict_int_in_range(raw: Variant, minimum: int, maximum: int) -> bool:
	var parsed: Dictionary = DecisionManager.strict_int(raw)
	if not bool(parsed.get("ok", false)):
		return false
	var value := int(parsed.get("value", 0))
	return value >= minimum and value <= maximum


static func _is_identifier(value: String) -> bool:
	if value == "":
		return false
	for index in range(value.length()):
		var code := value.unicode_at(index)
		var is_alpha := (code >= 97 and code <= 122) or (code >= 65 and code <= 90)
		var is_digit := code >= 48 and code <= 57
		if index == 0 and not is_alpha:
			return false
		if not is_alpha and not is_digit and code != 95:
			return false
	return true


static func _validate_inline_selector(raw_selector: Dictionary) -> Dictionary:
	var ok := (
		ALLOWED_SELECTOR_CONTROLLERS.has(str(raw_selector.get("controller", "self")))
		and str(raw_selector.get("zone", "deck")) == "deck"
	)
	var raw_kinds = raw_selector.get("kinds", [])
	if ok:
		ok = raw_kinds is Array
		if ok:
			for raw_kind in raw_kinds as Array:
				if not ALLOWED_SELECTOR_KINDS.has(str(raw_kind)):
					ok = false
					break
	var raw_filters = raw_selector.get("filters", [])
	if ok:
		ok = raw_filters is Array
		if ok:
			for raw_filter in raw_filters as Array:
				var normalized := SelectorPredicates.normalize_filter(raw_filter)
				if not SelectorPredicates.IMPLEMENTED_FILTER_IDS.has(str(normalized.get("id", ""))):
					ok = false
					break
	return {"ok": ok, "error": "" if ok else "INVALID_EFFECT"}


static func resolve_filter_selector(effect: Dictionary, context: Dictionary = {}) -> Dictionary:
	var raw_selector = effect.get("selector", null)
	if raw_selector == null:
		return {
			"ok": true,
			"selector": {"controller": "self", "zone": "deck", "kinds": ["card"], "filters": []},
		}
	var candidate: Variant = raw_selector
	if raw_selector is String:
		var map_value = context.get("ability_selectors", context.get("selectors", null))
		if map_value is Dictionary and (map_value as Dictionary).has(str(raw_selector)):
			candidate = (map_value as Dictionary)[str(raw_selector)]
		else:
			return {"ok": false, "selector": {}}
	if not (candidate is Dictionary):
		return {"ok": false, "selector": {}}
	var inline_check := _validate_inline_selector(candidate)
	if not bool(inline_check.get("ok", false)):
		return {"ok": false, "selector": {}}
	var selector_source: Dictionary = candidate
	var kinds: Array = []
	var raw_kinds = selector_source.get("kinds", [])
	if raw_kinds is Array and not (raw_kinds as Array).is_empty():
		for raw_kind in raw_kinds as Array:
			kinds.append(str(raw_kind))
	else:
		kinds = ["card"]
	var normalized := (
		SelectorResolver
		. normalize_selector(
			{
				"controller": str(selector_source.get("controller", "self")),
				"zone": "deck",
				"kinds": kinds,
				"filters": selector_source.get("filters", []),
			}
		)
	)
	return {
		"ok": true,
		"selector":
		{
			"controller": str(normalized.get("controller", "self")),
			"zone": "deck",
			"kinds": (normalized.get("kinds", ["card"]) as Array).duplicate(),
			"filters": (normalized.get("filters", []) as Array).duplicate(true),
		},
	}


static func matches_filter(
	state: GameState, actor: int, card: Dictionary, selector: Dictionary, context: Dictionary = {}
) -> bool:
	var matched := false
	if state != null and not card.is_empty() and not selector.is_empty():
		var owner := int(card.get("owner_seat", actor))
		if owner == actor:
			var kinds: Array = selector.get("kinds", ["card"])
			var item := {"kind": "card", "instance_id": int(card.get("instance_id", -1)), "card": card}
			matched = SelectorResolver._card_kinds_match(card, kinds)
			if matched:
				var raw_filters = selector.get("filters", [])
				if raw_filters is Array:
					for raw_filter in raw_filters as Array:
						if not SelectorPredicates.filter_passes(state, actor, item, raw_filter, context):
							matched = false
							break
	return matched


static func prepare_choice(
	engine: GameEngine, seat: int, effect: Dictionary, source: Dictionary, events: Array, context: Dictionary = {}
) -> Dictionary:
	var validation := validate_effect(effect, context)
	if not bool(validation.get("ok", false)):
		return {"status": "error", "error": str(validation.get("error", "INVALID_EFFECT"))}
	var op := str(effect.get("op", ""))
	var selector_result := resolve_filter_selector(effect, context)
	if not bool(selector_result.get("ok", false)):
		return {"status": "error", "error": "INVALID_EFFECT"}
	var selector: Dictionary = selector_result.get("selector", {})
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return {"status": "error", "error": "INVALID_TARGET"}
	var deck: Array = player.get("zones", {}).get("deck", [])
	if op == LOOK_TOP_SELECT:
		return _prepare_look_top_select(engine, seat, effect, selector, source, events, context, deck)
	if op == SEARCH_DECK:
		return _prepare_search_deck(engine, seat, effect, selector, source, events, context, deck)
	return {"status": "error", "error": "INVALID_EFFECT"}


static func _apply_choice_selected(
	engine: GameEngine, seat: int, mode: String, looked_ids: Array, selected_ids: Array, events: Array
) -> Dictionary:
	var result: Dictionary
	if mode == LOOK_TOP_SELECT:
		result = apply_look_resolution(engine, seat, looked_ids, selected_ids, events)
	else:
		result = apply_search_resolution(engine, seat, selected_ids, events)
	if bool(result.get("ok", false)):
		return {"status": "auto", "selected": _sorted_unique_ids(selected_ids)}
	return {"status": "error", "error": str(result.get("error", "INVALID_EFFECT"))}


static func _finish_auto_choice(
	engine: GameEngine, seat: int, mode: String, looked_ids: Array, selected_ids: Array, events: Array
) -> Dictionary:
	var result := _apply_choice_selected(engine, seat, mode, looked_ids, selected_ids, events)
	if str(result.get("status", "")) == "auto":
		_log_auto(engine, events, seat)
	return result


static func _request_deck_choice(
	engine: GameEngine,
	seat: int,
	effect: Dictionary,
	source: Dictionary,
	events: Array,
	context: Dictionary,
	mode: String,
	matching_ids: Array,
	take: int,
	looked_ids: Array
) -> Dictionary:
	var prompt := str(effect.get("prompt", ""))
	if prompt == "":
		if mode == LOOK_TOP_SELECT:
			prompt = (
				"Look at the top %d card(s) of your deck and choose up to %d matching card(s) to put into your hand"
				% [int(effect.get("count", 1)), take]
			)
		else:
			prompt = "Search your deck and choose up to %d card(s) to reveal and put into your hand" % take
	var decision_context := {
		"objective": str(effect.get("purpose", "")),
		"mode": mode,
		"take": mini(take, matching_ids.size()),
		"source_instance_id": int(source.get("instance_id", context.get("source_instance_id", -1))),
	}
	if mode == LOOK_TOP_SELECT:
		decision_context["look_count"] = int(effect.get("count", 1))
	var spec := {
		"prompt": prompt,
		"options": _build_options(engine, matching_ids),
		"min": 1,
		"max": mini(take, matching_ids.size()),
		"optional": true,
		"context": decision_context,
		"source": source.duplicate(true) if not source.is_empty() else {},
	}
	var decision_result: Dictionary = DecisionManager.request(engine, DECISION_KIND, seat, spec, events)
	var status := str(decision_result.get("status", ""))
	if status == "pending":
		var pending_decision: Dictionary = decision_result.get("decision", {})
		return {
			"status": "pending",
			"awaiting":
			{
				"kind": "deck_choice",
				"decision_id": int(pending_decision.get("decision_id", 0)),
				"mode": mode,
				"looked_ids": looked_ids.duplicate(),
			},
		}
	if status == "auto":
		var response: Dictionary = (
			decision_result.get("response", {}) if decision_result.get("response", {}) is Dictionary else {}
		)
		return _apply_choice_selected(engine, seat, mode, looked_ids, _response_instance_ids(response), events)
	return {"status": "error", "error": str(decision_result.get("error", "INVALID_EFFECT"))}


static func _prepare_look_top_select(
	engine: GameEngine,
	seat: int,
	effect: Dictionary,
	selector: Dictionary,
	source: Dictionary,
	events: Array,
	context: Dictionary,
	deck: Array
) -> Dictionary:
	var count := int(effect.get("count", 1))
	var take := int(effect.get("take", 1))
	if count <= 0 or deck.is_empty():
		_log_auto(engine, events, seat)
		return {"status": "auto", "selected": []}
	var actual_count: int = mini(count, deck.size())
	var looked_ids: Array = []
	for i in range(actual_count):
		looked_ids.append(int(deck[i]))
	var matching_ids: Array = []
	for raw_id in looked_ids:
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if matches_filter(engine.state, seat, card, selector, context):
			matching_ids.append(int(raw_id))
	if matching_ids.is_empty() or take <= 0 or matching_ids.size() <= take:
		var selected: Array = matching_ids.duplicate() if take > 0 else []
		return _finish_auto_choice(engine, seat, LOOK_TOP_SELECT, looked_ids, selected, events)
	return _request_deck_choice(
		engine, seat, effect, source, events, context, LOOK_TOP_SELECT, matching_ids, take, looked_ids
	)


static func _prepare_search_deck(
	engine: GameEngine,
	seat: int,
	effect: Dictionary,
	selector: Dictionary,
	source: Dictionary,
	events: Array,
	context: Dictionary,
	deck: Array
) -> Dictionary:
	var take := int(effect.get("take", 1))
	if take <= 0 or deck.is_empty():
		_log_auto(engine, events, seat)
		return {"status": "auto", "selected": []}
	var matching_ids: Array = []
	for raw_id in deck:
		var card_id_int := int(raw_id)
		var card: Dictionary = engine.state.card_instances.get(str(card_id_int), {})
		if matches_filter(engine.state, seat, card, selector, context):
			matching_ids.append(card_id_int)
	matching_ids.sort()
	if matching_ids.is_empty():
		_log_auto(engine, events, seat)
		return {"status": "auto", "selected": []}
	if matching_ids.size() <= take:
		return _finish_auto_choice(engine, seat, SEARCH_DECK, [], matching_ids.duplicate(), events)
	return _request_deck_choice(engine, seat, effect, source, events, context, SEARCH_DECK, matching_ids, take, [])


static func complete_choice(
	engine: GameEngine,
	frame: Dictionary,
	awaiting: Dictionary,
	response: Dictionary,
	events: Array,
	declined: bool,
	failed: bool
) -> Dictionary:
	var seat := int(frame.get("seat", -1))
	var selected_ids: Array = []
	if not declined and not failed:
		selected_ids = _response_instance_ids(response)
	var mode := str(awaiting.get("mode", ""))
	if mode == LOOK_TOP_SELECT:
		var raw_looked = awaiting.get("looked_ids", [])
		var looked_ids: Array = []
		if raw_looked is Array:
			for item in raw_looked as Array:
				looked_ids.append(int(item))
		return apply_look_resolution(engine, seat, looked_ids, selected_ids, events)
	if mode == SEARCH_DECK:
		return apply_search_resolution(engine, seat, selected_ids, events)
	return {"ok": false, "error": "INVALID_EFFECT"}


static func _response_instance_ids(response: Dictionary) -> Array:
	var out: Array = []
	var raw_ids = response.get("instance_ids", [])
	if raw_ids is Array:
		for raw_id in raw_ids as Array:
			var parsed: Dictionary = DecisionManager.strict_int(raw_id)
			if bool(parsed.get("ok", false)):
				out.append(int(parsed.get("value", 0)))
	return out


static func _sorted_unique_ids(ids: Array) -> Array:
	var out: Array = []
	for raw_id in ids:
		var value := int(raw_id)
		if not out.has(value):
			out.append(value)
	out.sort()
	return out


static func apply_look_resolution(
	engine: GameEngine, seat: int, looked_ids: Array, selected_ids: Array, _events: Array
) -> Dictionary:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return {"ok": false, "error": "INVALID_TARGET"}
	var zones: Dictionary = player.get("zones", {})
	var deck: Array = zones.get("deck", [])
	var valid_looked: Array = []
	for raw_id in looked_ids:
		var iid := int(raw_id)
		if deck.has(iid) and not valid_looked.has(iid):
			valid_looked.append(iid)
	var selected: Array = []
	var canonical_selected := _sorted_unique_ids(selected_ids)
	for raw_selected in canonical_selected:
		var selected_id := int(raw_selected)
		if valid_looked.has(selected_id):
			selected.append(selected_id)
	var selected_set: Dictionary = {}
	for selected_id2 in selected:
		selected_set[str(selected_id2)] = true
	for selected_id3 in selected:
		var move_result: Dictionary = (
			ZoneMover
			. move_card(
				engine,
				int(selected_id3),
				"hand",
				{
					"events": _events,
					"actor_seat": seat,
					"reason": LOOK_TOP_SELECT,
					"source": LOOK_TOP_SELECT,
					"to_seat": seat,
					"face_up": false,
				}
			)
		)
		if not bool(move_result.get("ok", false)):
			return {"ok": false, "error": str(move_result.get("error", "INVALID_EFFECT"))}
	var rest: Array = []
	for looked_id in valid_looked:
		if not selected_set.has(str(looked_id)) and player["zones"]["deck"].has(looked_id):
			rest.append(looked_id)
	var remaining: Array = []
	for raw_deck_id in player["zones"]["deck"] as Array:
		var deck_id := int(raw_deck_id)
		if not rest.has(deck_id):
			remaining.append(deck_id)
	for rest_id in rest:
		remaining.append(rest_id)
	player["zones"]["deck"] = remaining
	return {"ok": true, "selected": selected, "bottomed": rest}


static func apply_search_resolution(engine: GameEngine, seat: int, selected_ids: Array, events: Array) -> Dictionary:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return {"ok": false, "error": "INVALID_TARGET"}
	var deck: Array = player.get("zones", {}).get("deck", [])
	var valid_selected: Array = []
	var canonical_selected := _sorted_unique_ids(selected_ids)
	for raw_selected in canonical_selected:
		var selected_id := int(raw_selected)
		if deck.has(selected_id):
			valid_selected.append(selected_id)
	if not valid_selected.is_empty():
		EventContext.emit_card_revealed(engine, events, seat, valid_selected, SEARCH_DECK, null)
	for selected_id2 in valid_selected:
		var move_result: Dictionary = (
			ZoneMover
			. move_card(
				engine,
				int(selected_id2),
				"hand",
				{
					"events": events,
					"actor_seat": seat,
					"reason": SEARCH_DECK,
					"source": SEARCH_DECK,
					"to_seat": seat,
					"face_up": false,
				}
			)
		)
		if not bool(move_result.get("ok", false)):
			return {"ok": false, "error": str(move_result.get("error", "INVALID_EFFECT"))}
	_shuffle_deck(engine, seat, events, SEARCH_DECK)
	return {"ok": true, "selected": valid_selected}


static func _shuffle_deck(engine: GameEngine, seat: int, events: Array, reason: String) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	var deck: Array = player.get("zones", {}).get("deck", [])
	var rng := DeterministicRng.new(0)
	if not rng.set_state(engine.state.rng_state):
		rng.reseed(int(engine.state.seed))
	rng.shuffle(deck)
	player["zones"]["deck"] = deck
	engine.state.rng_state = rng.get_state()
	EventContext.emit_deck_shuffled(engine, events, seat, seat, reason, null)


static func apply_mill_cards(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, _source: Dictionary = {}
) -> Dictionary:
	var validation := validate_effect(effect)
	if not bool(validation.get("ok", false)):
		return {"ok": false, "error": str(validation.get("error", "INVALID_EFFECT"))}
	var count := int(effect.get("count", 1))
	if count <= 0:
		return {"ok": true, "milled": 0}
	var player: Dictionary = engine.state.get_player(actor)
	if player.is_empty():
		return {"ok": false, "error": "INVALID_TARGET"}
	var milled := 0
	for _i in range(count):
		var deck: Array = player.get("zones", {}).get("deck", [])
		if deck.is_empty():
			break
		var iid := int(deck[0])
		var move_result: Dictionary = (
			ZoneMover
			. move_card(
				engine,
				iid,
				"graveyard",
				{
					"events": events,
					"actor_seat": actor,
					"reason": MILL_CARDS,
					"source": MILL_CARDS,
					"to_seat": actor,
					"face_up": true,
				}
			)
		)
		if not bool(move_result.get("ok", false)):
			return {"ok": false, "error": str(move_result.get("error", "INVALID_EFFECT"))}
		Checkpoint.notify_card_entered_graveyard(engine, actor, iid, "deck", MILL_CARDS, events)
		milled += 1
	return {"ok": true, "milled": milled}


static func _build_options(engine: GameEngine, instance_ids: Array) -> Array:
	var options: Array = []
	for raw_id in instance_ids:
		var iid := int(raw_id)
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		var card_name := str(card.get("name", ""))
		if card_name == "":
			card_name = str(card.get("card_id", ""))
		if card_name == "":
			card_name = "#%d" % iid
		(
			options
			. append(
				{
					"option_id": "card_%d" % iid,
					"instance_id": iid,
					"card_id": str(card.get("card_id", "")),
					"name": str(card.get("name", "")),
					"label": card_name,
					"zone": "deck",
					"kind": str(card.get("kind", "")),
					"owner_seat": int(card.get("owner_seat", -1)),
					"controller_seat": int(card.get("controller_seat", -1)),
				}
			)
		)
	return options


static func _log_auto(engine: GameEngine, events: Array, seat: int) -> void:
	if engine != null and engine.has_method("_append_event"):
		(
			engine
			. _append_event(
				events,
				"decision_resolved",
				seat,
				{
					"decision_kind": DECISION_KIND,
					"seat": seat,
					"auto": true,
					"declined": false,
					"failed": false,
				}
			)
		)


static func apply_effect(
	engine: GameEngine,
	actor: int,
	op: String,
	effect: Dictionary,
	source: Dictionary,
	events: Array,
	target: Dictionary = {},
	context: Dictionary = {}
) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	if op == MILL_CARDS:
		result = apply_mill_cards(engine, actor, effect, events, source)
	elif is_private_choice_op(op):
		result = execute_single_effect(engine, actor, effect, source, events, target, context)
	return result


static func apply_card_flow_or_draw(
	engine: GameEngine,
	actor: int,
	op: String,
	effect: Dictionary,
	source: Dictionary,
	events: Array,
	target: Dictionary = {},
	context: Dictionary = {}
) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	if op == "draw_cards":
		result = EffectExecutor._draw_cards(engine, actor, effect, events, source)
	else:
		result = apply_effect(engine, actor, op, effect, source, events, target, context)
	return result


static func execute_single_effect(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	source: Dictionary,
	events: Array,
	target: Dictionary = {},
	context: Dictionary = {}
) -> Dictionary:
	var state: GameState = engine.state
	var base_depth := state.resolution_frames.size()
	var ctx: Dictionary = context.duplicate(true)
	if not ctx.has("source_instance_id"):
		var sid := int(source.get("instance_id", -1))
		if sid >= 0:
			ctx["source_instance_id"] = sid
	var frame := ResolutionFrame.effect_list_frame(actor, [effect], source, ctx, [target])
	state.resolution_frames.append(frame)
	var run_result: Dictionary = AstNodes._run_until_settled(engine, events, base_depth)
	if not bool(run_result.get("ok", true)) and state.resolution_frames.size() > base_depth:
		state.resolution_frames.resize(base_depth)
	return run_result


static func process_choice_frame(
	engine, frame: Dictionary, effect: Dictionary, events: Array, ctx: Dictionary
) -> Dictionary:
	var seat := int(frame.get("seat", -1))
	var raw_source = frame.get("source", {})
	var source: Dictionary = raw_source if raw_source is Dictionary else {}
	var prepared := prepare_choice(engine, seat, effect, source, events, ctx)
	var status := str(prepared.get("status", ""))
	var result := {"ok": true}
	if status == "error":
		result = {"ok": false, "error": str(prepared.get("error", "INVALID_EFFECT"))}
	elif status == "pending":
		frame["awaiting"] = (prepared.get("awaiting", {}) as Dictionary).duplicate(true)
	else:
		AstNodesSupport.mark_trigger_limit_if_any(engine, ctx)
		frame["index"] = int(frame.get("index", 0)) + 1
	return result
