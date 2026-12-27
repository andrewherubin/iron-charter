class_name EffectTargeting
extends RefCounted
## Closed-vocabulary target resolution and validation helpers shared by EffectExecutor.

const TARGET_CARD_OPS := [
	"deal_damage",
	"destroy_permanent",
	"sacrifice",
	"return_to_hand",
	"modify_stats",
	"pin_unit",
	"move_from_processing",
]
const EXILE_CARD_OPS := ["exile", "blink", "exile_on_death", "return_from_exile"]
const TARGET_PLAYER_OPS := ["deal_damage_to_player", "discard_random", "add_debt"]
const UNIT_LIKE_KINDS := ["unit", "leader"]
const SACRIFICABLE_KINDS := ["unit", "leader", "infrastructure"]


static func is_target_card_op(op: String) -> bool:
	return op in TARGET_CARD_OPS or op in EXILE_CARD_OPS


static func effect_requires_target(effect: Dictionary) -> bool:
	if bool(effect.get("each", false)):
		return false
	var op := str(effect.get("op", ""))
	return is_target_card_op(op) or op in TARGET_PLAYER_OPS


static func effects_need_target(effects: Array) -> bool:
	for item in effects:
		if item is Dictionary and effect_requires_target(item):
			return true
	return false


static func default_scope(_engine: GameEngine, op: String) -> String:
	var scope := "any_unit"
	if op == "deal_damage_to_player" or op == "discard_random" or op == "add_debt":
		scope = "any_opponent"
	elif op == "gain_resource_capacity" or op == "spend_resource" or op == "gain_shield":
		scope = "self"
	elif op == "pin_unit":
		scope = "opposing_unit"
	elif op == "move_from_processing":
		scope = "own_processed"
	elif op == "sacrifice":
		scope = "friendly_unit"
	else:
		var exile_scope := ExileHelper.default_scope(op)
		if exile_scope != "":
			scope = exile_scope
	return scope


static func with_source(context: Dictionary, source: Dictionary) -> Dictionary:
	if context.has("source_instance_id"):
		return context
	var copy := context.duplicate(true)
	copy["source_instance_id"] = int(source.get("instance_id", -1))
	return copy


static func normalize_context(_engine: GameEngine, context: Dictionary, source: Dictionary = {}) -> Dictionary:
	if context.has("source_instance_id"):
		return context
	var copy := context.duplicate(true)
	var src_id := int(source.get("instance_id", -1))
	copy["source_instance_id"] = src_id
	return copy


static func team_of(state: GameState, seat: int) -> String:
	var p := state.get_player(seat)
	if p.is_empty():
		return ""
	return str(p.get("team", ""))


static func is_opponent(state: GameState, actor: int, seat: int) -> bool:
	if seat == actor:
		return false
	var a_team := team_of(state, actor)
	var t_team := team_of(state, seat)
	return a_team == "" or t_team == "" or a_team != t_team


static func is_valid_player_target(
	state: GameState, actor: int, seat: int, scope: String, context: Dictionary = {}
) -> bool:
	var matched := false
	if seat >= 0 and seat < state.players.size() and state.is_player_alive(seat):
		var target_team := team_of(state, seat)
		var actor_team := team_of(state, actor)
		match scope:
			"self":
				matched = seat == actor
			"any_player":
				matched = true
			"any_opponent", "specific_opponent":
				matched = is_opponent(state, actor, seat)
			"teammate":
				matched = seat != actor and actor_team != "" and target_team == actor_team
			"active_player":
				matched = seat == state.active_seat
			"defending_player":
				matched = seat == int(context.get("defending_seat", -1))
			_:
				matched = false
	return matched


static func can_target_card(engine: GameEngine, actor: int, card: Dictionary, scope: String) -> bool:
	var state: GameState = engine.state
	var controller := int(card.get("controller_seat", -1))
	var owner := int(card.get("owner_seat", controller))
	var kind := str(card.get("kind", ""))
	var zone := str(card.get("zone", ""))
	var is_unit_like := kind in UNIT_LIKE_KINDS
	var is_infrastructure := kind == "infrastructure"
	var is_opponent := is_opponent(state, actor, controller)
	var is_owner_opponent := is_opponent(state, actor, owner)
	var matched := false
	match scope:
		"self":
			matched = true
		"own_operation":
			matched = zone == "operation_zone" and controller == actor
		"opponent_operation":
			matched = zone == "operation_zone" and is_opponent
		"friendly_unit":
			matched = zone == "battlefield" and controller == actor and is_unit_like
		"friendly_leader":
			matched = zone == "battlefield" and controller == actor and kind == "leader"
		"friendly_permanent":
			matched = zone == "battlefield" and controller == actor and (is_unit_like or is_infrastructure)
		"opposing_unit":
			matched = zone == "battlefield" and is_opponent and is_unit_like
		"any_unit":
			matched = zone == "battlefield" and is_unit_like
		"friendly_infrastructure":
			matched = zone == "battlefield" and controller == actor and is_infrastructure
		"opposing_infrastructure":
			matched = zone == "battlefield" and is_opponent and is_infrastructure
		"any_infrastructure":
			matched = zone == "battlefield" and is_infrastructure
		"any_permanent":
			matched = zone == "battlefield" and (is_unit_like or is_infrastructure)
		"own_processed":
			matched = zone == "processing_zone" and controller == actor
		"opposing_processed":
			matched = zone == "processing_zone" and is_opponent
		"any_processed":
			matched = zone == "processing_zone"
		"own_graveyard_card":
			matched = zone == "graveyard" and owner == actor
		"opponent_graveyard_card":
			matched = zone == "graveyard" and is_owner_opponent
		"any_graveyard_card":
			matched = zone == "graveyard"
		"own_exile_card":
			matched = zone == "exile" and owner == actor
		"opponent_exile_card":
			matched = zone == "exile" and is_owner_opponent
		"any_exile_card":
			matched = zone == "exile"
		_:
			matched = false
	return matched


static func is_valid_card_target(
	engine: GameEngine,
	actor: int,
	iid: int,
	scope: String,
	restrictions: Array,
	context: Dictionary,
	sacrifice_only: bool = false
) -> bool:
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	if card.is_empty():
		return false
	var source_id := int(context.get("source_instance_id", -1))
	var bad := scope == "self" and iid != source_id
	bad = bad or (restrictions.has("other") and iid == source_id)
	bad = bad or (sacrifice_only and str(card.get("zone", "")) != "battlefield")
	bad = bad or (sacrifice_only and str(card.get("kind", "")) not in SACRIFICABLE_KINDS)
	return not bad and can_target_card(engine, actor, card, scope)


static func get_legal_player_targets(state: GameState, actor: int, scope: String, context: Dictionary = {}) -> Array:
	var out: Array = []
	for seat in range(state.players.size()):
		if is_valid_player_target(state, actor, seat, scope, context):
			out.append(seat)
	return out


static func get_legal_card_targets(
	engine: GameEngine,
	actor: int,
	scope: String,
	restrictions: Array = [],
	context: Dictionary = {},
	sacrifice_only: bool = false
) -> Array:
	var ids: Array = []
	for key in engine.state.card_instances.keys():
		ids.append(int(str(key)))
	ids.sort()
	var out: Array = []
	for iid in ids:
		if is_valid_card_target(engine, actor, iid, scope, restrictions, context, sacrifice_only):
			out.append(iid)
	return out


static func has_any_player_target(state: GameState, actor: int, scope: String, context: Dictionary) -> bool:
	for seat in range(state.players.size()):
		if is_valid_player_target(state, actor, seat, scope, context):
			return true
	return false


static func has_any_card_target(
	engine: GameEngine,
	actor: int,
	scope: String,
	restrictions: Array,
	context: Dictionary,
	sacrifice_only: bool = false
) -> bool:
	return not get_legal_card_targets(engine, actor, scope, restrictions, context, sacrifice_only).is_empty()


static func target_options_for_effects(
	engine: GameEngine, actor: int, effects: Array, source: Dictionary = {}, context: Dictionary = {}
) -> Array:
	var target_indices: Array[int] = []
	for i in range(effects.size()):
		var item = effects[i]
		if item is Dictionary and effect_requires_target(item):
			target_indices.append(i)
	if target_indices.is_empty():
		return [[]]
	if target_indices.size() > 1:
		return []
	var idx := target_indices[0]
	var effect: Dictionary = effects[idx]
	var op := str(effect.get("op", ""))
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", default_scope(engine, op)))
	var restrictions: Array = target_spec.get("restrictions", [])
	var ctx := normalize_context(engine, context, source)
	var candidates: Array = []
	if op in TARGET_PLAYER_OPS:
		for seat in get_legal_player_targets(engine.state, actor, scope, ctx):
			candidates.append({"seat": int(seat)})
	elif is_target_card_op(op):
		for tid in get_legal_card_targets(engine, actor, scope, restrictions, ctx, op == "sacrifice"):
			candidates.append({"instance_id": int(tid)})
	else:
		return []
	var options: Array = []
	for c in candidates:
		var arr: Array = []
		for i in range(effects.size()):
			arr.append(c if i == idx else {})
		options.append(arr)
	return options


static func has_any_legal_target(
	engine: GameEngine, actor: int, effects: Array, source: Dictionary = {}, context: Dictionary = {}
) -> bool:
	var ctx := normalize_context(engine, context, source)
	for item in effects:
		if not (item is Dictionary):
			continue
		if not effect_requires_target(item):
			continue
		var effect: Dictionary = item
		var op := str(effect.get("op", ""))
		var raw_target = effect.get("target", {})
		var target_spec: Dictionary = raw_target if raw_target is Dictionary else {}
		var scope := str(target_spec.get("scope", default_scope(engine, op)))
		var restrictions: Array = target_spec.get("restrictions", [])
		if op in TARGET_PLAYER_OPS:
			if has_any_player_target(engine.state, actor, scope, ctx):
				return true
		elif is_target_card_op(op):
			if has_any_card_target(engine, actor, scope, restrictions, ctx, op == "sacrifice"):
				return true
	return false
