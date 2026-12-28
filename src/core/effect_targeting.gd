class_name EffectTargeting
extends RefCounted
## Closed-vocabulary target resolution and validation helpers shared by EffectExecutor.

const TARGET_CARD_OPS := [
	"deal_damage",
	"destroy_permanent",
	"sacrifice",
	"return_to_hand",
	"modify_stats",
	"grant_capability",
	"pin_unit",
	"move_from_processing",
	"add_status",
]
const EXILE_CARD_OPS := ["exile", "blink", "exile_on_death", "return_from_exile"]
const TARGET_PLAYER_OPS := ["deal_damage_to_player", "discard_random", "add_debt"]
const COUNTER_OPS := ["add_counter", "remove_counter"]
const PLAYER_SCOPES := [
	"any_player",
	"any_opponent",
	"specific_opponent",
	"teammate",
	"active_player",
	"defending_player",
	"attacking_player",
	"target_player",
	"target_opponent",
	"each_opponent",
]
const UNIT_LIKE_KINDS := ["unit", "leader"]
const SACRIFICABLE_KINDS := ["unit", "leader", "infrastructure"]
const AST_NODE_IDS := ["if", "may", "choose_one", "for_each", "choose"]


static func is_target_card_op(op: String) -> bool:
	return op in TARGET_CARD_OPS or op in EXILE_CARD_OPS


static func _is_player_scope(scope: String) -> bool:
	return PLAYER_SCOPES.has(scope)


static func target_kind_for_effect(effect: Dictionary) -> String:
	var op := str(effect.get("op", ""))
	var result := ""
	if op in TARGET_PLAYER_OPS or op == "lose_life":
		result = "player"
	elif op == "gain_life":
		var gain_target = effect.get("target", null)
		if gain_target is Dictionary and not (gain_target as Dictionary).is_empty():
			result = "player"
	elif op == "add_status":
		result = "card"
	elif op in COUNTER_OPS:
		var counter_id := str(effect.get("counter", ""))
		var meta = DerivedState.COUNTER_META.get(counter_id, null)
		if meta is Dictionary:
			result = str((meta as Dictionary).get("scope", ""))
	elif op == "deal_damage":
		var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
		var scope := str(target_spec.get("scope", "any_unit"))
		result = "player" if _is_player_scope(scope) else "card"
	elif is_target_card_op(op):
		result = "card"
	return result


static func _effect_target_kind(effect: Dictionary) -> String:
	return target_kind_for_effect(effect)


static func _effect_scope(engine: GameEngine, effect: Dictionary) -> String:
	var raw_target_spec = effect.get("target", null)
	if raw_target_spec is Dictionary and (raw_target_spec as Dictionary).has("scope"):
		return str((raw_target_spec as Dictionary).get("scope", ""))
	var op := str(effect.get("op", ""))
	if op in ["add_counter", "remove_counter"]:
		return "self" if target_kind_for_effect(effect) == "player" else "any_unit"
	return default_scope(engine, op)


static func _is_ast_effect(effect: Dictionary) -> bool:
	if effect.has("node"):
		return AST_NODE_IDS.has(str(effect.get("node", "")))
	return AST_NODE_IDS.has(str(effect.get("op", "")))


static func _effect_uses_opponent_chooser(effect: Dictionary) -> bool:
	return SelectorResolver._target_spec_uses_opponent_chooser(effect.get("target", null))


static func _effects_have_ast(effects: Array) -> bool:
	for item in effects:
		if item is Dictionary:
			var effect: Dictionary = item
			if (
				_is_ast_effect(effect)
				or effect.has("target_from")
				or CombatModifiers.has_implicit_event_target(effect)
				or _effect_uses_opponent_chooser(effect)
			):
				return true
	return false


static func effect_requires_target(effect: Dictionary) -> bool:
	var result := false
	if (
		bool(effect.get("each", false))
		or _is_ast_effect(effect)
		or effect.has("target_from")
		or CombatModifiers.has_implicit_event_target(effect)
	):
		result = false
	else:
		var op := str(effect.get("op", ""))
		var raw_target = effect.get("target", {})
		var has_target_spec := raw_target is Dictionary and not (raw_target as Dictionary).is_empty()
		if op == "move_counter":
			result = false
		elif op == "lose_life" or op == "gain_life":
			result = effect.has("target") and has_target_spec
		elif op in COUNTER_OPS:
			result = target_kind_for_effect(effect) != ""
		elif op == "add_status":
			result = true
		else:
			result = is_target_card_op(op) or op in TARGET_PLAYER_OPS
	return result


static func effects_need_target(effects: Array) -> bool:
	if _effects_have_ast(effects):
		return false
	for item in effects:
		if item is Dictionary and effect_requires_target(item):
			return true
	return false


static func default_scope(_engine: GameEngine, op: String) -> String:
	var scope := "any_unit"
	if op == "deal_damage_to_player" or op == "discard_random" or op == "add_debt" or op == "lose_life":
		scope = "any_opponent"
	elif op == "add_counter" or op == "remove_counter":
		scope = "self"
	elif op == "add_status":
		scope = "opposing_unit"
	elif op == "grant_capability":
		scope = "self"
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
	return SelectorResolver.team_of(state, seat)


static func is_opponent(state: GameState, actor: int, seat: int) -> bool:
	return SelectorResolver.is_opponent(state, actor, seat)


static func selector_for_scope(
	scope: String, restrictions: Array = [], target_spec: Dictionary = {}, for_players: bool = false
) -> Dictionary:
	return SelectorResolver.selector_from_legacy_scope(scope, restrictions, target_spec, for_players)


static func is_valid_player_target(
	state: GameState, actor: int, seat: int, scope: String, context: Dictionary = {}
) -> bool:
	var selector := SelectorResolver.selector_from_legacy_scope(scope, [], {}, true)
	return SelectorResolver.is_legal_player(state, actor, seat, selector, context)


static func can_target_card(engine: GameEngine, actor: int, card: Dictionary, scope: String) -> bool:
	var selector := SelectorResolver.selector_from_legacy_scope(scope, [], {})
	var context := {}
	if scope == "self":
		context["source_instance_id"] = int(card.get("instance_id", -1))
	return SelectorResolver.matches_card_selector(engine.state, actor, card, selector, context)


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
	if sacrifice_only:
		if str(card.get("zone", "")) != "battlefield":
			return false
		if str(card.get("kind", "")) not in SACRIFICABLE_KINDS:
			return false
	var selector := SelectorResolver.selector_from_legacy_scope(scope, restrictions, {})
	return SelectorResolver.is_legal_card(engine.state, actor, iid, selector, context)


static func get_legal_player_targets(state: GameState, actor: int, scope: String, context: Dictionary = {}) -> Array:
	var selector := SelectorResolver.selector_from_legacy_scope(scope, [], {}, true)
	return SelectorResolver.legal_players(state, actor, selector, context)


static func get_legal_card_targets(
	engine: GameEngine,
	actor: int,
	scope: String,
	restrictions: Array = [],
	context: Dictionary = {},
	sacrifice_only: bool = false
) -> Array:
	var selector := SelectorResolver.selector_from_legacy_scope(scope, restrictions, {})
	var ids: Array = SelectorResolver.legal_cards(engine.state, actor, selector, context)
	if not sacrifice_only:
		return ids
	var filtered: Array = []
	for raw_id in ids:
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if (
			not card.is_empty()
			and str(card.get("zone", "")) == "battlefield"
			and str(card.get("kind", "")) in SACRIFICABLE_KINDS
		):
			filtered.append(int(raw_id))
	return filtered


static func has_any_player_target(state: GameState, actor: int, scope: String, context: Dictionary) -> bool:
	return not get_legal_player_targets(state, actor, scope, context).is_empty()


static func has_any_card_target(
	engine: GameEngine,
	actor: int,
	scope: String,
	restrictions: Array,
	context: Dictionary,
	sacrifice_only: bool = false
) -> bool:
	return not get_legal_card_targets(engine, actor, scope, restrictions, context, sacrifice_only).is_empty()


static func resolve_named_selectors(
	engine: GameEngine, actor: int, selectors: Dictionary, context: Dictionary = {}, selections: Dictionary = {}
) -> Dictionary:
	return SelectorResolver.resolve_named_selectors(engine.state, actor, selectors, context, selections)


static func target_options_for_effects(
	engine: GameEngine, actor: int, effects: Array, source: Dictionary = {}, context: Dictionary = {}
) -> Array:
	if _effects_have_ast(effects):
		return [[]]
	return _compute_target_options(engine, actor, effects, source, context)


## Candidate targets for one atomic effect resolved at resolution time (used
## by AST target decisions, including chooser-routed targets).
static func _target_options_for_atomic_effect(
	engine: GameEngine, actor: int, effect: Dictionary, source: Dictionary = {}, context: Dictionary = {}
) -> Array:
	if effect.has("target_from") or CombatModifiers.has_implicit_event_target(effect):
		return [[]]
	return _compute_target_options(engine, actor, [effect], source, context)


static func _compute_target_options(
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
	var kind := target_kind_for_effect(effect)
	if kind == "player":
		for seat in get_legal_player_targets(engine.state, actor, scope, ctx):
			candidates.append({"seat": int(seat)})
	elif kind == "card":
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
	if _effects_have_ast(effects):
		return AstNodes.validate_effects_shape(effects).get("ok", false)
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
		var kind := target_kind_for_effect(effect)
		if kind == "player":
			if has_any_player_target(engine.state, actor, scope, ctx):
				return true
		elif kind == "card":
			if has_any_card_target(engine, actor, scope, restrictions, ctx, op == "sacrifice"):
				return true
	return false
