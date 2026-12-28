class_name DeckFeatures
extends RefCounted
## Deterministic deckspace.v1 static feature extraction and recipe feature
## filters. Model points mirror tools/card_cost.py using data/sim/card-cost-model.json
## (no runtime simulation; verified against the Python cost model in tests).

const DeckCommonScript = preload("res://src/sim/deck_common.gd")
const FEATURE_VERSION: String = "deckspace.v1"
const TYPE_IDS: Array[String] = ["unit", "infrastructure", "operation", "directive"]
const PACKAGE_OPS: Dictionary = {
	"has_token_generator": ["create_token"],
	"has_shield_generator": ["gain_shield"],
	"has_debt_source": ["add_debt"],
	"has_pin": ["pin_unit"],
	"has_recover": ["recover_unit"],
	"has_capacity_ramp": ["gain_resource_capacity"],
	"has_draw_engine": ["draw_cards"],
	"has_direct_damage": ["deal_damage", "deal_damage_to_player"],
	"has_discard": ["discard_random", "discard_chosen"],
	"has_stats_aura": ["modify_stats"],
}
const FRIENDLY_SACRIFICE_SCOPES: Array[String] = [
	"self",
	"friendly_unit",
	"friendly_leader",
	"friendly_infrastructure",
	"friendly_permanent",
]

static var _cached_cost_model: Dictionary = {}


static func _load_cost_model() -> Dictionary:
	if _cached_cost_model.is_empty():
		var file := FileAccess.open("res://data/sim/card-cost-model.json", FileAccess.READ)
		if file != null:
			var parsed = JSON.parse_string(file.get_as_text())
			file.close()
			if parsed is Dictionary:
				_cached_cost_model = parsed
	return _cached_cost_model


static func _mana_value(cost_raw) -> int:
	if not (cost_raw is Dictionary):
		return 0
	var cost: Dictionary = cost_raw
	var total := int(cost.get("generic", 0))
	var pips = cost.get("pips", {})
	if pips is Dictionary:
		for key in (pips as Dictionary).keys():
			total += int((pips as Dictionary)[key])
	return total


static func _effect_scope_for_points(effect: Dictionary) -> String:
	var target = effect.get("target", {})
	if target is Dictionary and (target as Dictionary).get("scope", null) != null:
		var explicit := str((target as Dictionary).get("scope", ""))
		if explicit != "":
			return explicit
	var op := str(effect.get("op", ""))
	var scope_by_op := {
		"deal_damage_to_player": "any_opponent",
		"discard_random": "any_opponent",
		"add_debt": "any_opponent",
		"gain_resource_capacity": "self",
		"spend_resource": "self",
		"gain_shield": "self",
		"reclaim_processed": "self",
		"pin_unit": "opposing_unit",
		"move_from_processing": "own_processed",
		"sacrifice": "friendly_unit",
		"exile": "any_permanent",
		"blink": "friendly_permanent",
		"exile_on_death": "friendly_permanent",
		"return_from_exile": "own_exile_card",
	}
	return str(scope_by_op.get(op, "any_unit"))


static func _effect_points(effect: Dictionary, model: Dictionary) -> float:
	var op := str(effect.get("op", ""))
	var weights: Dictionary = model.get("effect_points", {})
	var points := 0.0
	if op == "deal_damage":
		points = float(effect.get("amount", 0)) * float(weights.get("deal_damage_per_point", 0.0))
	elif op == "deal_damage_to_player":
		points = (float(effect.get("amount", 0)) * float(weights.get("deal_damage_to_player_per_point", 0.0)))
	elif op == "draw_cards":
		points = float(effect.get("count", 1)) * float(weights.get("draw_cards_per_card", 0.0))
	elif op == "gain_life":
		points = float(effect.get("amount", 0)) * float(weights.get("gain_life_per_point", 0.0))
	elif op == "lose_life":
		points = float(effect.get("amount", 0)) * float(weights.get("lose_life_per_point", 0.0))
	elif op == "gain_resource_capacity":
		var weight := float(weights.get("gain_resource_capacity_per_point", 0.0))
		if str(effect.get("faction", "")) == "generic":
			weight *= float(model.get("generic_capacity_multiplier", 1.0))
		points = float(effect.get("amount", 0)) * weight
	elif op == "spend_resource":
		points = float(effect.get("amount", 0)) * float(weights.get("spend_resource_per_point", 0.0))
	elif op == "modify_stats":
		var raw: int = absi(int(effect.get("power", 0))) + absi(int(effect.get("toughness", 0)))
		var duration := str(effect.get("duration", "until_end_of_turn"))
		var duration_mult: Dictionary = model.get("duration_multipliers", {})
		var multiplier := float(duration_mult.get(duration, 1.0))
		points = raw * float(weights.get("modify_stats_per_point", 0.0)) * multiplier
	elif op == "create_token":
		points = float(effect.get("count", 1)) * float(weights.get("create_token", 0.0))
	elif op == "gain_shield":
		points = float(effect.get("amount", 0)) * float(weights.get("gain_shield", 0.0))
	elif op == "add_debt":
		points = float(effect.get("amount", 0)) * float(weights.get("add_debt", 0.0))
	elif op == "recover_unit":
		points = float(effect.get("count", 1)) * float(weights.get("recover_unit", 0.0))
	elif op == "reclaim_processed":
		var dest_mult: Dictionary = model.get("destination_multipliers", {})
		var dest = str(effect.get("destination", "hand"))
		points = (
			float(effect.get("count", 1))
			* float(weights.get("reclaim_processed", 0.0))
			* float(dest_mult.get(dest, 1.0))
		)
	elif op == "move_from_processing":
		var dest_mult2: Dictionary = model.get("destination_multipliers", {})
		var dest2 = str(effect.get("destination", "hand"))
		points = float(weights.get("move_from_processing", 0.0)) * float(dest_mult2.get(dest2, 1.0))
	elif op == "sacrifice":
		var base := float(effect.get("count", 1)) * float(weights.get("sacrifice", 0.0))
		points = -base if FRIENDLY_SACRIFICE_SCOPES.has(_effect_scope_for_points(effect)) else base
	elif op == "exile_on_death":
		var duration2 := str(effect.get("duration", "permanent"))
		var duration_mult2: Dictionary = model.get("duration_multipliers", {})
		points = float(weights.get("exile_on_death", 0.0)) * float(duration_mult2.get(duration2, 1.0))
	elif weights.has(op):
		points = float(weights[op])
	var scope := _effect_scope_for_points(effect)
	var scope_mult: Dictionary = model.get("scope_multipliers", {})
	points *= float(scope_mult.get(scope, 1.0))
	if bool(effect.get("each", false)):
		points *= float(model.get("each_multiplier", 1.0))
	return points


static func _effects_points(effects: Array, model: Dictionary) -> float:
	var total := 0.0
	for raw in effects:
		if raw is Dictionary:
			total += _effect_points(raw as Dictionary, model)
	return total


static func _ability_points(ability: Dictionary, model: Dictionary) -> float:
	var effects_raw = ability.get("effects", [])
	var effects: Array = effects_raw if effects_raw is Array else []
	var points := _effects_points(effects, model)
	var kind := str(ability.get("kind", ""))
	if kind == "static":
		var cfg: Dictionary = model.get("static_ability", {})
		return points * float(cfg.get("multiplier", 1.0))
	if kind == "triggered":
		var trigger := str(ability.get("trigger", ""))
		var zone_raw = ability.get("source_zone", "battlefield")
		var zone := "battlefield" if zone_raw == null or str(zone_raw) == "" else str(zone_raw)
		var zone_mults: Dictionary = model.get("source_zone_multipliers", {})
		var zone_mult := float(zone_mults.get(zone, 1.0))
		var trig_mults: Dictionary = model.get("trigger_multipliers", {})
		return points * float(trig_mults.get(trigger, 1.0)) * zone_mult
	if kind == "activated":
		var cfg2: Dictionary = model.get("activated_ability", {})
		var value := points * float(cfg2.get("multiplier", 1.0))
		if bool(ability.get("once_per_turn", false)):
			value *= float(cfg2.get("once_per_turn_multiplier", 1.0))
		value -= _mana_value(ability.get("cost", {})) * float(cfg2.get("ability_cost_credit_per_mana", 0.0))
		return maxf(float(cfg2.get("minimum_points", 0.0)), value)
	return 0.0


static func _keyword_template_gains_generic_capacity(keyword_def: Dictionary) -> bool:
	var template = keyword_def.get("ability_template", {})
	if not (template is Dictionary):
		return false
	var effects = (template as Dictionary).get("effects", [])
	if not (effects is Array):
		return false
	for raw in effects:
		if raw is Dictionary:
			var effect: Dictionary = raw
			if str(effect.get("op", "")) == "gain_resource_capacity" and str(effect.get("faction", "")) == "generic":
				return true
	return false


static func _keyword_points(ref: Dictionary, keywords_by_id: Dictionary, model: Dictionary) -> float:
	var keyword_id := str(ref.get("id", ""))
	if not keywords_by_id.has(keyword_id):
		return 0.0
	var keyword_def = keywords_by_id[keyword_id]
	if not (keyword_def is Dictionary):
		return 0.0
	var amount := int(ref.get("amount", 1))
	if amount < 1:
		amount = 1
	var points := float((keyword_def as Dictionary).get("cost_points_per_amount", 0.0)) * amount
	if _keyword_template_gains_generic_capacity(keyword_def as Dictionary):
		points *= float(model.get("generic_capacity_multiplier", 1.0))
	return points


static func _card_model_points(
	card_def: Dictionary, model: Dictionary, keywords_by_id: Dictionary, tiers_by_id: Dictionary
) -> Dictionary:
	var points := float(model.get("card_base_points", 0.0))
	var stats_points := 0.0
	var stats = card_def.get("stats", null)
	if stats is Dictionary:
		var weights: Dictionary = model.get("unit_stat_weights", {})
		stats_points = (
			float((stats as Dictionary).get("power", 0)) * float(weights.get("power", 0.0))
			+ float((stats as Dictionary).get("toughness", 0)) * float(weights.get("toughness", 0.0))
		)
	points += stats_points
	var keyword_total := 0.0
	var raw_keywords = card_def.get("keywords", [])
	if raw_keywords is Array:
		for raw_kw in raw_keywords:
			if raw_kw is Dictionary:
				keyword_total += _keyword_points(raw_kw as Dictionary, keywords_by_id, model)
	points += keyword_total
	var ability_total := 0.0
	var raw_abilities = card_def.get("abilities", [])
	if raw_abilities is Array:
		for raw_ab in raw_abilities:
			if raw_ab is Dictionary:
				ability_total += _ability_points(raw_ab as Dictionary, model)
	points += ability_total
	var tier_id := str(card_def.get("tier", ""))
	var tier_ratio := 1.0
	if tiers_by_id.has(tier_id) and tiers_by_id[tier_id] is Dictionary:
		tier_ratio = float((tiers_by_id[tier_id] as Dictionary).get("mana_worth_ratio", 1.0))
	return {
		"total": points,
		"tier_ratio": tier_ratio,
		"base": float(model.get("card_base_points", 0.0)),
		"stats": stats_points,
		"keywords": keyword_total,
		"abilities": ability_total,
	}


static func _collect_ops_recursive(value: Variant, ops: Dictionary) -> void:
	if value is Dictionary:
		var d: Dictionary = value
		if d.get("op", null) is String:
			var op := str(d.get("op", ""))
			if op != "":
				ops[op] = int(ops.get(op, 0)) + 1
		for key in d.keys():
			_collect_ops_recursive(d[key], ops)
	elif value is Array:
		for item in value as Array:
			_collect_ops_recursive(item, ops)


static func _collect_ability_info(
	ability: Dictionary, ops: Dictionary, triggers: Dictionary, kinds: Dictionary
) -> void:
	_collect_ops_recursive(ability.get("effects", []), ops)
	var trigger_raw = ability.get("trigger", null)
	if trigger_raw != null and str(trigger_raw) != "":
		var trig := str(trigger_raw)
		triggers[trig] = int(triggers.get(trig, 0)) + 1
	var kind := str(ability.get("kind", ""))
	if kind != "":
		kinds[kind] = int(kinds.get(kind, 0)) + 1


static func _add_weighted_dict(target: Dictionary, source: Dictionary, copies: int) -> void:
	if copies <= 0:
		return
	for key in source.keys():
		target[str(key)] = int(target.get(str(key), 0)) + int(source[key]) * copies


static func _expand_keyword_ability(keyword_def: Dictionary, amount: int) -> Dictionary:
	## Same {amount} substitution as ContentRuntime.expand_keyword_ability.
	var template = keyword_def.get("ability_template", {})
	if not (template is Dictionary):
		return {}
	return _substitute_amount(template as Dictionary, amount)


static func _substitute_amount(value: Variant, amount: int) -> Variant:
	if value is String:
		var text := str(value)
		if text == "{amount}":
			return amount
		return text.replace("{amount}", str(amount))
	if value is Array:
		var out_arr: Array = []
		for item in value as Array:
			out_arr.append(_substitute_amount(item, amount))
		return out_arr
	if value is Dictionary:
		var out_dict: Dictionary = {}
		for key in (value as Dictionary).keys():
			out_dict[str(key)] = _substitute_amount((value as Dictionary)[key], amount)
		return out_dict
	return value


static func _definition_mechanics(
	def: Dictionary,
	keywords_by_id: Dictionary,
	copies: int,
	ops_out: Dictionary,
	triggers_out: Dictionary,
	kinds_out: Dictionary,
	keywords_count_out: Dictionary,
	keywords_amount_out: Dictionary
) -> void:
	if copies <= 0:
		return
	var keywords_raw = def.get("keywords", [])
	if keywords_raw is Array:
		for raw_kw in keywords_raw as Array:
			if not (raw_kw is Dictionary):
				continue
			var ref: Dictionary = raw_kw
			var kw_id := str(ref.get("id", ""))
			var amount := int(ref.get("amount", 1))
			if amount < 1:
				amount = 1
			if kw_id != "":
				keywords_count_out[kw_id] = int(keywords_count_out.get(kw_id, 0)) + copies
				keywords_amount_out[kw_id] = int(keywords_amount_out.get(kw_id, 0)) + amount * copies
			if keywords_by_id.has(kw_id) and keywords_by_id[kw_id] is Dictionary:
				var expanded := _expand_keyword_ability(keywords_by_id[kw_id] as Dictionary, amount)
				if not expanded.is_empty():
					var local_ops: Dictionary = {}
					var local_triggers: Dictionary = {}
					var local_kinds: Dictionary = {}
					_collect_ability_info(expanded, local_ops, local_triggers, local_kinds)
					_add_weighted_dict(ops_out, local_ops, copies)
					_add_weighted_dict(triggers_out, local_triggers, copies)
					_add_weighted_dict(kinds_out, local_kinds, copies)
	var abilities_raw = def.get("abilities", [])
	if abilities_raw is Array:
		for raw_ab in abilities_raw as Array:
			if not (raw_ab is Dictionary):
				continue
			var local_ops2: Dictionary = {}
			var local_triggers2: Dictionary = {}
			var local_kinds2: Dictionary = {}
			_collect_ability_info(raw_ab as Dictionary, local_ops2, local_triggers2, local_kinds2)
			_add_weighted_dict(ops_out, local_ops2, copies)
			_add_weighted_dict(triggers_out, local_triggers2, copies)
			_add_weighted_dict(kinds_out, local_kinds2, copies)


static func features(deck_def: Dictionary, content: Dictionary) -> Dictionary:
	## Deterministic static feature vector (deckspace.v1) for a deck definition.
	if not (deck_def is Dictionary) or not (content is Dictionary):
		return {"feature_version": FEATURE_VERSION}
	var format_id := str(deck_def.get("format", ""))
	var primary := str(deck_def.get("primary_faction", ""))
	var secondary_raw = deck_def.get("secondary_faction", null)
	var secondary := "" if secondary_raw == null else str(secondary_raw)
	var leader_id := str(deck_def.get("leader", ""))
	var doctrine_id := str(deck_def.get("doctrine", ""))
	var cards_by_id := DeckCommonScript._cards_by_id(content)
	var keywords_by_id := DeckCommonScript._keywords_by_id(content)
	var tiers_by_id := DeckCommonScript._tiers_by_id(content)
	var model := _load_cost_model()
	var card_counts := DeckCommonScript.canonical_cards(deck_def)
	var counts_by_id: Dictionary = {}
	for raw_entry in card_counts:
		counts_by_id[str((raw_entry as Dictionary)["card"])] = int((raw_entry as Dictionary)["count"])
	var tier_counts: Dictionary = {}
	for tid in tiers_by_id.keys():
		if str(tid) != "leader":
			tier_counts[str(tid)] = 0
	var type_counts: Dictionary = {}
	for type_id in TYPE_IDS:
		type_counts[str(type_id)] = 0
	var mv_counts := {"0": 0, "1": 0, "2": 0, "3": 0, "4": 0, "5+": 0}
	var total_cards := 0
	var mv_total := 0
	var model_points_total := 0.0
	var unit_power_total := 0
	var unit_toughness_total := 0
	var above_curve_count := 0
	var keyword_counts: Dictionary = {}
	var keyword_amounts: Dictionary = {}
	var card_ops: Dictionary = {}
	var triggers: Dictionary = {}
	var ability_kinds: Dictionary = {}
	var primary_only := 0
	var secondary_only := 0
	var dual_count := 0
	var secondary_dual_units := 0
	var secondary_only_non_unit_cards := 0
	var keyword_present_by_card: Dictionary = {}
	for card_id in counts_by_id.keys():
		var cid := str(card_id)
		var count := int(counts_by_id[cid])
		if count <= 0 or not cards_by_id.has(cid):
			continue
		var card: Dictionary = cards_by_id[cid]
		var card_tier := str(card.get("tier", ""))
		tier_counts[card_tier] = int(tier_counts.get(card_tier, 0)) + count
		var card_type := str(card.get("type", ""))
		type_counts[card_type] = int(type_counts.get(card_type, 0)) + count
		var mv := int(card.get("mana_value", 0))
		mv_total += mv * count
		var bucket := str(mv) if mv >= 0 and mv <= 4 else "5+"
		if not mv_counts.has(bucket):
			mv_counts[bucket] = 0
		mv_counts[bucket] = int(mv_counts[bucket]) + count
		total_cards += count
		var breakdown := _card_model_points(card, model, keywords_by_id, tiers_by_id)
		var points := float(breakdown.get("total", 0.0))
		model_points_total += points * count
		var curve_threshold := (
			float(model.get("points_per_mana", 0.0)) * float(breakdown.get("tier_ratio", 1.0)) * float(mv)
		)
		if points - curve_threshold > 0.0:
			above_curve_count += count
		var stats = card.get("stats", null)
		if stats is Dictionary:
			unit_power_total += int((stats as Dictionary).get("power", 0)) * count
			unit_toughness_total += int((stats as Dictionary).get("toughness", 0)) * count
		var card_kw_counts: Dictionary = {}
		var card_kw_amounts: Dictionary = {}
		_definition_mechanics(
			card, keywords_by_id, count, card_ops, triggers, ability_kinds, card_kw_counts, card_kw_amounts
		)
		_add_weighted_dict(keyword_counts, card_kw_counts, 1)
		_add_weighted_dict(keyword_amounts, card_kw_amounts, 1)
		for kw_id in card_kw_counts.keys():
			keyword_present_by_card[str(kw_id)] = true
		var raw_factions = card.get("factions", [])
		if raw_factions is Array:
			var factions: Array = raw_factions
			if secondary == "":
				primary_only += count
			elif factions.size() == 1:
				if str(factions[0]) == primary:
					primary_only += count
				elif str(factions[0]) == secondary:
					secondary_only += count
					if card_type == "unit":
						secondary_dual_units += count
					else:
						secondary_only_non_unit_cards += count
			elif factions.size() == 2:
				dual_count += count
				if card_type == "unit":
					secondary_dual_units += count
	# Leader and Doctrine mechanics.
	var leaders_by_id := DeckCommonScript._by_id(content.get("leaders", []))
	var doctrines_by_id := DeckCommonScript._by_id(content.get("doctrines", []))
	var leader_ops: Dictionary = {}
	var leader_triggers: Dictionary = {}
	var leader_kinds: Dictionary = {}
	var leader_keyword_counts: Dictionary = {}
	var leader_keyword_amounts: Dictionary = {}
	if leaders_by_id.has(leader_id) and leaders_by_id[leader_id] is Dictionary:
		_definition_mechanics(
			leaders_by_id[leader_id] as Dictionary,
			keywords_by_id,
			1,
			leader_ops,
			leader_triggers,
			leader_kinds,
			leader_keyword_counts,
			leader_keyword_amounts
		)
	var doctrine_ops: Dictionary = {}
	if doctrines_by_id.has(doctrine_id) and doctrines_by_id[doctrine_id] is Dictionary:
		var doctrine: Dictionary = doctrines_by_id[doctrine_id]
		var persistent = doctrine.get("persistent_effect", {})
		if persistent is Dictionary:
			_collect_ops_recursive((persistent as Dictionary).get("effects", []), doctrine_ops)
		var activated = doctrine.get("activated_ability", {})
		if activated is Dictionary:
			_collect_ops_recursive((activated as Dictionary).get("effects", []), doctrine_ops)
	var op_counts: Dictionary = {}
	_add_weighted_dict(op_counts, card_ops, 1)
	_add_weighted_dict(op_counts, leader_ops, 1)
	_add_weighted_dict(op_counts, doctrine_ops, 1)
	var packages: Dictionary = {}
	for raw_pkg in PACKAGE_OPS.keys():
		var pkg := str(raw_pkg)
		var found := false
		var ops_needed: Array = PACKAGE_OPS[raw_pkg]
		for raw_op in ops_needed:
			if int(op_counts.get(str(raw_op), 0)) > 0:
				found = true
				break
		packages[pkg] = found
	var herfindahl := 0.0
	var max_copies_single := 0
	var singleton_cards := 0
	for cid2 in counts_by_id.keys():
		var c2 := int(counts_by_id[cid2])
		if c2 <= 0:
			continue
		if total_cards > 0:
			var share := float(c2) / float(total_cards)
			herfindahl += share * share
		if c2 > max_copies_single:
			max_copies_single = c2
		if c2 == 1:
			singleton_cards += 1
	var size_denom := float(maxi(1, total_cards))
	var cheap := int(mv_counts.get("0", 0)) + int(mv_counts.get("1", 0))
	var mid := int(mv_counts.get("2", 0)) + int(mv_counts.get("3", 0))
	var top := int(mv_counts.get("4", 0)) + int(mv_counts.get("5+", 0))
	var tier_shares: Dictionary = {}
	for tid2 in tier_counts.keys():
		tier_shares[str(tid2)] = float(int(tier_counts[tid2])) / size_denom
	var type_shares: Dictionary = {}
	for type_id2 in type_counts.keys():
		type_shares[str(type_id2)] = float(int(type_counts[type_id2])) / size_denom
	var sorted_card_counts: Dictionary = {}
	var sorted_ids: Array = counts_by_id.keys()
	sorted_ids.sort()
	for cid3 in sorted_ids:
		if int(counts_by_id[cid3]) > 0:
			sorted_card_counts[str(cid3)] = int(counts_by_id[cid3])
	return {
		"feature_version": FEATURE_VERSION,
		"format": format_id,
		"primary_faction": primary,
		"secondary_faction": null if secondary == "" else secondary,
		"leader": leader_id,
		"doctrine": doctrine_id,
		"cards": sorted_card_counts,
		"size": total_cards,
		"distinct_cards": sorted_card_counts.size(),
		"tier_counts": tier_counts,
		"tier_shares": tier_shares,
		"type_counts": type_counts,
		"type_shares": type_shares,
		"mv_counts": mv_counts,
		"mv_total": mv_total,
		"mv_mean": float(mv_total) / size_denom,
		"mv_cheap_share": float(cheap) / size_denom,
		"mv_mid_share": float(mid) / size_denom,
		"mv_top_share": float(top) / size_denom,
		"model_points_total": model_points_total,
		"model_points_avg": model_points_total / size_denom,
		"unit_power_total": unit_power_total,
		"unit_toughness_total": unit_toughness_total,
		"unit_stat_total": unit_power_total + unit_toughness_total,
		"above_curve_count": above_curve_count,
		"keyword_counts": keyword_counts,
		"keyword_amounts": keyword_amounts,
		"card_op_counts": card_ops,
		"leader_op_counts": leader_ops,
		"doctrine_op_counts": doctrine_ops,
		"op_counts": op_counts,
		"trigger_counts": triggers,
		"leader_trigger_counts": leader_triggers,
		"ability_kind_counts": ability_kinds,
		"leader_ability_kind_counts": leader_kinds,
		"leader_keyword_counts": leader_keyword_counts,
		"leader_keyword_amounts": leader_keyword_amounts,
		"packages": packages,
		"primary_only": primary_only,
		"secondary_only": secondary_only,
		"dual_count": dual_count,
		"secondary_dual_units": secondary_dual_units,
		"secondary_only_non_unit_cards": secondary_only_non_unit_cards,
		"max_copies_single_card": max_copies_single,
		"singleton_cards": singleton_cards,
		"herfindahl": herfindahl,
	}


static func _recipe_has_feature_filters(recipe: Dictionary) -> bool:
	for key in [
		"type_min",
		"type_max",
		"type_counts",
		"keyword_min",
		"keyword_max",
		"min_avg_mv",
		"max_avg_mv",
		"min_model_points",
		"max_model_points",
		"min_distinct_cards",
		"max_distinct_cards",
		"max_copies_single_card",
		"cheap_share_min",
		"cheap_share_max",
		"mid_share_min",
		"mid_share_max",
		"top_share_min",
		"top_share_max",
		"package_required",
		"package_forbidden",
	]:
		if recipe.has(key):
			return true
	return false


static func recipe_matches(feats: Dictionary, recipe: Dictionary) -> bool:
	## Evaluate feature-filter keys against a feature dictionary. Base DP keys
	## (fixed_cards/tier_counts/excluded_*) and metadata keys are ignored here.
	if not (recipe is Dictionary):
		return true
	var matches := true
	var type_counts: Dictionary = feats.get("type_counts", {}) if feats.get("type_counts", {}) is Dictionary else {}
	var keyword_counts: Dictionary = (
		feats.get("keyword_counts", {}) if feats.get("keyword_counts", {}) is Dictionary else {}
	)
	if recipe.has("type_min"):
		var req = recipe["type_min"]
		if req is Dictionary:
			for raw_type in (req as Dictionary).keys():
				if int(type_counts.get(str(raw_type), 0)) < int((req as Dictionary)[raw_type]):
					matches = false
	if recipe.has("type_max"):
		var lim = recipe["type_max"]
		if lim is Dictionary:
			for raw_type2 in (lim as Dictionary).keys():
				if int(type_counts.get(str(raw_type2), 0)) > int((lim as Dictionary)[raw_type2]):
					matches = false
	if recipe.has("type_counts"):
		var exact = recipe["type_counts"]
		if exact is Dictionary:
			for raw_type3 in (exact as Dictionary).keys():
				if int(type_counts.get(str(raw_type3), 0)) != int((exact as Dictionary)[raw_type3]):
					matches = false
	if recipe.has("keyword_min"):
		var kreq = recipe["keyword_min"]
		if kreq is Dictionary:
			for raw_kw in (kreq as Dictionary).keys():
				if int(keyword_counts.get(str(raw_kw), 0)) < int((kreq as Dictionary)[raw_kw]):
					matches = false
	if recipe.has("keyword_max"):
		var klim = recipe["keyword_max"]
		if klim is Dictionary:
			for raw_kw2 in (klim as Dictionary).keys():
				if int(keyword_counts.get(str(raw_kw2), 0)) > int((klim as Dictionary)[raw_kw2]):
					matches = false
	if recipe.has("min_avg_mv") and float(feats.get("mv_mean", 0.0)) < float(recipe["min_avg_mv"]):
		matches = false
	if recipe.has("max_avg_mv") and float(feats.get("mv_mean", 0.0)) > float(recipe["max_avg_mv"]):
		matches = false
	if (
		recipe.has("min_model_points")
		and float(feats.get("model_points_total", 0.0)) < float(recipe["min_model_points"])
	):
		matches = false
	if (
		recipe.has("max_model_points")
		and float(feats.get("model_points_total", 0.0)) > float(recipe["max_model_points"])
	):
		matches = false
	if recipe.has("min_distinct_cards") and int(feats.get("distinct_cards", 0)) < int(recipe["min_distinct_cards"]):
		matches = false
	if recipe.has("max_distinct_cards") and int(feats.get("distinct_cards", 0)) > int(recipe["max_distinct_cards"]):
		matches = false
	if (
		recipe.has("max_copies_single_card")
		and int(feats.get("max_copies_single_card", 0)) > int(recipe["max_copies_single_card"])
	):
		matches = false
	for key in ["cheap_share", "mid_share", "top_share"]:
		if recipe.has(key + "_min") and float(feats.get("mv_" + key, 0.0)) < float(recipe[key + "_min"]):
			matches = false
		if recipe.has(key + "_max") and float(feats.get("mv_" + key, 0.0)) > float(recipe[key + "_max"]):
			matches = false
	var packages: Dictionary = feats.get("packages", {}) if feats.get("packages", {}) is Dictionary else {}
	if recipe.has("package_required"):
		var preq = recipe["package_required"]
		if preq is Array:
			for raw_pkg in preq:
				if not bool(packages.get(str(raw_pkg), false)):
					matches = false
	if recipe.has("package_forbidden"):
		var pforb = recipe["package_forbidden"]
		if pforb is Array:
			for raw_pkg2 in pforb:
				if bool(packages.get(str(raw_pkg2), false)):
					matches = false
	return matches
