class_name StatEffects
extends RefCounted
## Continuous stat calculation compatibility wrapper (M2/M3 legacy API).
## Effective power/toughness live in DerivedState: base stats + card counters +
## layered temporary effects, static abilities, and Doctrine auras.


static func ensure_base_stats(engine) -> void:
	DerivedState._ensure_base_stats(engine)


static func recompute(engine) -> void:
	DerivedState.recompute(engine)


static func scope_matches_static(
	state, controller: int, source: Dictionary, target: Dictionary, scope: String, restrictions: Array = []
) -> bool:
	return DerivedState.scope_matches_static(state, controller, source, target, scope, restrictions)
