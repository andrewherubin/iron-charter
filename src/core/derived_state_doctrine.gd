extends RefCounted
## Shared static-aura condition evaluation, target predicate, and Doctrine source projection.
## Kept separate from DerivedState to stay within source-size lint limits and
## to make conditional static evaluation reusable for any persistent source.


static func condition_passes(state, controller: int, source: Dictionary, condition: Variant) -> bool:
	if condition == null:
		return true
	if condition is String and str(condition) == "":
		return true
	var context := {
		"source_instance_id": int(source.get("instance_id", -1)),
		"source": source,
	}
	return ExpressionEvaluator.evaluate_condition(state, controller, condition, context)


static func _doctrine_source(player: Dictionary, raw_doctrine: Dictionary, seat: int) -> Dictionary:
	return {
		"instance_id": -2 - seat,
		"controller_seat": seat,
		"owner_seat": seat,
		"kind": "doctrine",
		"zone": "doctrine",
		"card_id": str(raw_doctrine.get("id", "")),
		"factions": [str(player.get("primary_faction", ""))],
		"power": 0,
		"toughness": 0,
	}


static func scope_matches_static(
	state, controller: int, source: Dictionary, target: Dictionary, scope: String, restrictions: Array = []
) -> bool:
	var selector := SelectorResolver.selector_from_legacy_scope(scope, restrictions, {})
	var context := {"source_instance_id": int(source.get("instance_id", -2))}
	return SelectorResolver.matches_card_selector(state, controller, target, selector, context)
