class_name ContinuousEffects
extends RefCounted
## Unified continuous-effect collector and layered applicator.
##
## Static abilities are gathered from every persistent source (battlefield cards,
## including bounded granted static abilities, and per-seat Doctrine sources) into
## deterministic records, then applied by layer:
##   0. capability grants (static `grant_capability` records + temporary grants)
##   1. stat modifiers (`modify_stats`)
##
## Ability-level and effect-level conditions are evaluated with the shared
## DerivedStaticAura condition path before a record is collected. Target spec
## selectors use the same shared legacy-scope selector bridge as stance/aura
## targeting. Derived flags are written to `continuous_capability_flags`; intrinsic
## and runtime-permanent grants stay on `capability_flags` / `granted_capability_flags`.

const DerivedStaticAura = preload("res://src/core/derived_state_doctrine.gd")
const SOURCE_GROUP_BATTLEFIELD := 0
const SOURCE_GROUP_DOCTRINE := 1
const LAYER_CAPABILITY_GRANTS := 0
const LAYER_STATS := 1


static func apply_static_layers(engine, ids: Array, power_by_id: Dictionary, toughness_by_id: Dictionary) -> void:
	var records: Array = collect_records(engine)
	_apply_capability_grants(engine.state, records, ids)
	_apply_stat_modifiers(engine.state, records, ids, power_by_id, toughness_by_id)


static func collect_records(engine) -> Array:
	var state = engine.state
	var records: Array = []
	if not (state.players is Array):
		return records
	for raw_player in state.players:
		if not (raw_player is Dictionary):
			continue
		var player: Dictionary = raw_player
		var zones: Dictionary = player.get("zones", {}) if player.get("zones", {}) is Dictionary else {}
		var battlefield = zones.get("battlefield", [])
		if not (battlefield is Array):
			continue
		for raw_iid in battlefield as Array:
			var iid := int(raw_iid)
			var source: Dictionary = state.card_instances.get(str(iid), {})
			if source.is_empty():
				continue
			var controller := int(source.get("controller_seat", -1))
			if controller < 0:
				continue
			var base := {
				"source_group": SOURCE_GROUP_BATTLEFIELD,
				"seat": controller,
				"source_instance_id": iid,
				"controller": controller,
				"source": source,
			}
			_collect_ability_records(records, engine, state, base)
	_collect_doctrine_records(records, state)
	records.sort_custom(_record_before)
	return records


static func _collect_doctrine_records(records: Array, state) -> void:
	for raw_seat in range(state.players.size()):
		var seat := int(raw_seat)
		var player: Dictionary = state.players[seat]
		if player.is_empty() or not state.is_player_alive(seat):
			continue
		var raw_doctrine = player.get("doctrine", {})
		if not (raw_doctrine is Dictionary):
			continue
		var doctrine: Dictionary = raw_doctrine
		var raw_config = doctrine.get("config", {})
		if not (raw_config is Dictionary):
			continue
		var config: Dictionary = raw_config
		var source: Dictionary = DerivedStaticAura._doctrine_source(player, doctrine, seat)
		var base := {
			"source_group": SOURCE_GROUP_DOCTRINE,
			"seat": seat,
			"source_instance_id": int(source.get("instance_id", -1)),
			"controller": seat,
			"source": source,
		}
		var static_abilities: Array = []
		var raw_abilities = config.get("abilities", [])
		if raw_abilities is Array:
			for raw_ab in raw_abilities as Array:
				if raw_ab is Dictionary and str((raw_ab as Dictionary).get("kind", "")) == "static":
					static_abilities.append(raw_ab)
		if not static_abilities.is_empty():
			for ability_index in range(static_abilities.size()):
				_append_static_ability_records(records, state, base, static_abilities[ability_index], ability_index)
			continue
		# Legacy flattened configs carry static effects only in persistent_effects.
		var raw_persistent = config.get("persistent_effects", [])
		if raw_persistent is Dictionary:
			raw_persistent = (raw_persistent as Dictionary).get("effects", [])
		if not (raw_persistent is Array):
			continue
		var effects: Array = raw_persistent
		for effect_index in range(effects.size()):
			_append_effect_record(records, state, base, effects[effect_index], 0, effect_index)


static func _collect_ability_records(records: Array, engine, state, base: Dictionary) -> void:
	var source: Dictionary = base.get("source", {}) if base.get("source", {}) is Dictionary else {}
	var abilities: Array = DerivedState._abilities_for(engine, source)
	for ability_index in range(abilities.size()):
		_append_static_ability_records(records, state, base, abilities[ability_index], ability_index)


static func _append_static_ability_records(
	records: Array, state, base: Dictionary, raw_ability: Variant, ability_index: int
) -> void:
	if not (raw_ability is Dictionary):
		return
	var ability: Dictionary = raw_ability
	if str(ability.get("kind", "")) != "static":
		return
	var source: Dictionary = base.get("source", {}) if base.get("source", {}) is Dictionary else {}
	var controller := int(base.get("controller", -1))
	if not DerivedStaticAura.condition_passes(state, controller, source, ability.get("condition", null)):
		return
	var raw_effects = ability.get("effects", [])
	if not (raw_effects is Array):
		return
	var effects: Array = raw_effects
	for effect_index in range(effects.size()):
		_append_effect_record(records, state, base, effects[effect_index], ability_index, effect_index)


static func _append_effect_record(
	records: Array, state, base: Dictionary, raw_effect: Variant, ability_index: int, effect_index: int
) -> void:
	if not (raw_effect is Dictionary):
		return
	var effect: Dictionary = raw_effect
	var op := str(effect.get("op", ""))
	var layer := _layer_for_op(op)
	if layer < 0:
		return
	var source: Dictionary = base.get("source", {}) if base.get("source", {}) is Dictionary else {}
	var controller := int(base.get("controller", -1))
	if not DerivedStaticAura.condition_passes(state, controller, source, effect.get("condition", null)):
		return
	var record: Dictionary = base.duplicate()
	record["layer"] = layer
	record["op"] = op
	record["ability_index"] = ability_index
	record["effect_index"] = effect_index
	record["effect"] = effect
	records.append(record)


static func _layer_for_op(op: String) -> int:
	if op == "grant_capability":
		return LAYER_CAPABILITY_GRANTS
	if op == "modify_stats":
		return LAYER_STATS
	return -1


static func _record_before(a: Dictionary, b: Dictionary) -> bool:
	for key in ["layer", "source_group", "seat", "source_instance_id", "ability_index", "effect_index"]:
		var left := int(a.get(key, 0))
		var right := int(b.get(key, 0))
		if left != right:
			return left < right
	return false


static func _card_on_battlefield(state, card: Dictionary) -> bool:
	if str(card.get("zone", "")) != "battlefield":
		return false
	var controller := int(card.get("controller_seat", -1))
	if controller < 0 or controller >= state.players.size():
		return false
	var player: Dictionary = state.players[controller]
	var battlefield = player.get("zones", {}).get("battlefield", [])
	if not (battlefield is Array):
		return false
	return (battlefield as Array).has(int(card.get("instance_id", -1)))


static func _record_matches_card(state, record: Dictionary, target: Dictionary) -> bool:
	if not _card_on_battlefield(state, target):
		return false
	var raw_effect = record.get("effect", {})
	if not (raw_effect is Dictionary):
		return false
	var effect: Dictionary = raw_effect
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var default_scope := "friendly_unit" if int(record.get("source_group", 0)) == SOURCE_GROUP_DOCTRINE else "self"
	var scope := str(target_spec.get("scope", default_scope))
	var restrictions: Array = (
		target_spec.get("restrictions", []) if target_spec.get("restrictions", []) is Array else []
	)
	var source: Dictionary = record.get("source", {}) if record.get("source", {}) is Dictionary else {}
	return DerivedStaticAura.scope_matches_static(
		state, int(record.get("controller", -1)), source, target, scope, restrictions
	)


static func _apply_stat_modifiers(
	state, records: Array, ids: Array, power_by_id: Dictionary, toughness_by_id: Dictionary
) -> void:
	for record in records:
		if not (record is Dictionary) or int((record as Dictionary).get("layer", -1)) != LAYER_STATS:
			continue
		var rec: Dictionary = record
		var effect: Dictionary = rec.get("effect", {}) if rec.get("effect", {}) is Dictionary else {}
		var power := int(effect.get("power", 0))
		var toughness := int(effect.get("toughness", 0))
		for raw_tid in ids:
			var tid := int(raw_tid)
			var target: Dictionary = state.card_instances.get(str(tid), {})
			if target.is_empty() or not _record_matches_card(state, rec, target):
				continue
			power_by_id[tid] = int(power_by_id.get(tid, 0)) + power
			toughness_by_id[tid] = int(toughness_by_id.get(tid, 0)) + toughness


static func _apply_capability_grants(state, records: Array, ids: Array) -> void:
	var flags_by_id: Dictionary = {}
	for record in records:
		if not (record is Dictionary) or int((record as Dictionary).get("layer", -1)) != LAYER_CAPABILITY_GRANTS:
			continue
		var rec: Dictionary = record
		var effect: Dictionary = rec.get("effect", {}) if rec.get("effect", {}) is Dictionary else {}
		var capability := str(effect.get("capability", ""))
		if not CapabilityRules.is_known(capability):
			continue
		for raw_tid in ids:
			var tid := int(raw_tid)
			var target: Dictionary = state.card_instances.get(str(tid), {})
			if target.is_empty() or not _record_matches_card(state, rec, target):
				continue
			_add_flag(flags_by_id, tid, capability)
	for raw_temporary in state.temporary_effects:
		if not (raw_temporary is Dictionary):
			continue
		var temporary: Dictionary = raw_temporary
		if str(temporary.get("type", "")) != "grant_capability":
			continue
		var capability := str(temporary.get("capability", ""))
		if not CapabilityRules.is_known(capability):
			continue
		var tid := int(temporary.get("target_instance_id", -1))
		var target: Dictionary = state.card_instances.get(str(tid), {})
		if target.is_empty() or not _card_on_battlefield(state, target):
			continue
		_add_flag(flags_by_id, tid, capability)
	for raw_tid2 in ids:
		var tid2 := int(raw_tid2)
		var card: Dictionary = state.card_instances.get(str(tid2), {})
		if card.is_empty():
			continue
		var flags: Array = flags_by_id.get(tid2, [])
		if flags.is_empty():
			if card.has("continuous_capability_flags"):
				card.erase("continuous_capability_flags")
		else:
			flags.sort()
			card["continuous_capability_flags"] = flags


static func _add_flag(flags_by_id: Dictionary, tid: int, capability: String) -> void:
	var flags: Array = flags_by_id.get(tid, [])
	if not flags.has(capability):
		flags.append(capability)
	flags_by_id[tid] = flags
