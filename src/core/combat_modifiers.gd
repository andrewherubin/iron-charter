class_name CombatModifiers
extends RefCounted
## Combat extension rules for reset scope (RESET-17C, D-10, CANONICAL_LEXICON 3.8/4.5/4.6):
## - Breakthrough N static combat ability (blocked attacker only, deterministic capped excess).
## - Vigil N keyword metadata / block-trigger helper values for preview and AI math.
## - Deterministic damage-assignment arithmetic shared by resolution, UI preview, and AI.
## - Event-attacker implicit targeting support for Vigil block triggers.
## All arithmetic is pure and deterministic; no UI/network/AI dependencies.

const BREAKTHROUGH_KEYWORD := "breakthrough"
const TRAMPLE_KEYWORD := "trample"
const VIGIL_KEYWORD := "vigil"
const VIGILANCE_KEYWORD := "vigilance"
const HASTE_KEYWORD := "haste"
const IMPLEMENTED_STATIC_OPS := ["breakthrough"]
const IMPLICIT_EVENT_TARGETS: Array[String] = [
	"event_attacker",
	"event.attacker",
	"attacker",
	"blocked_attacker",
	"event_blocked_attacker",
]


static func normalize_keyword_refs(raw: Variant) -> Array:
	## Canonicalize legacy v1 {id, amount} and schema v2 {id, params:{n}} keyword refs so
	## legacy/v2 runtime configs and card instances compare identically.
	var out: Array = []
	if not (raw is Array):
		return out
	for raw_entry in raw as Array:
		if raw_entry is String:
			var text := str(raw_entry)
			if text != "":
				out.append({"id": text, "params": {}})
			continue
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry
		var keyword_id := str(entry.get("id", entry.get("keyword", "")))
		if keyword_id == "":
			continue
		var params: Dictionary = {}
		var raw_params = entry.get("params", null)
		if raw_params is Dictionary:
			for key in (raw_params as Dictionary).keys():
				params[str(key)] = int((raw_params as Dictionary)[key])
		elif entry.has("amount"):
			params["n"] = int(entry.get("amount", 1))
		out.append({"id": keyword_id, "params": params})
	return out


static func apply_card_combat_fields(card: Dictionary, config: Dictionary) -> void:
	## Copy normalized keyword refs and raw combat-extension config onto a card instance.
	var normalized_keywords := normalize_keyword_refs(config.get("keywords", []))
	if not normalized_keywords.is_empty():
		card["keywords"] = normalized_keywords
	for combat_key in ["combat_keywords", "combat", "breakthrough", "vigil"]:
		if config.has(combat_key):
			var raw_combat = config.get(combat_key)
			if raw_combat is Dictionary or raw_combat is Array:
				card[combat_key] = raw_combat.duplicate(true)
			elif raw_combat is int or raw_combat is float:
				card[combat_key] = int(raw_combat)


static func _amount_from_mapping(values: Dictionary) -> int:
	var raw_params = values.get("params", null)
	if raw_params is Dictionary:
		var params: Dictionary = raw_params
		if params.has("n"):
			return maxi(0, int(params.get("n", 1)))
		if params.has("amount"):
			return maxi(0, int(params.get("amount", 1)))
	for key in ["n", "amount", "value"]:
		if values.has(key):
			return maxi(0, int(values.get(key, 1)))
	return -1


static func _amount_from_keyword_entry(entry: Variant, keyword_id: String) -> int:
	if entry is String:
		return 1 if str(entry) == keyword_id else 0
	if not (entry is Dictionary):
		return 0
	var dict: Dictionary = entry
	var entry_id := str(dict.get("id", dict.get("keyword", dict.get("keyword_id", ""))))
	if entry_id != keyword_id:
		return 0
	var explicit := _amount_from_mapping(dict)
	return explicit if explicit >= 0 else 1


static func _breakthrough_effect_amount(ability: Dictionary) -> int:
	var raw_static_effects = ability.get("effects", [])
	if not (raw_static_effects is Array):
		return 0
	for raw_effect in raw_static_effects as Array:
		if not (raw_effect is Dictionary):
			continue
		var effect: Dictionary = raw_effect
		if str(effect.get("op", "")) != "breakthrough":
			continue
		var raw_amount = effect.get("amount", 1)
		if (raw_amount is int or raw_amount is float) and not (raw_amount is bool):
			return maxi(0, int(raw_amount))
		if raw_amount is String and str(raw_amount).is_valid_int():
			return maxi(0, int(str(raw_amount)))
		return 1
	return 0


static func _amount_from_ability(ability: Variant, keyword_id: String) -> int:
	var resolved := -1
	if ability is Dictionary:
		var ab: Dictionary = ability
		if keyword_id == BREAKTHROUGH_KEYWORD:
			var op_amount := _breakthrough_effect_amount(ab)
			if op_amount > 0:
				resolved = op_amount
		if resolved < 0:
			var marker := str(ab.get("keyword", ab.get("keyword_id", "")))
			var id_match := marker == keyword_id or str(ab.get("id", "")) == keyword_id
			var ability_name := str(ab.get("name", ""))
			var name_match := false
			if not id_match and ability_name != "":
				var lower_name := ability_name.to_lower()
				name_match = lower_name == keyword_id or lower_name.begins_with(keyword_id + " ")
			if id_match or name_match:
				var explicit := _amount_from_mapping(ab)
				if explicit >= 0:
					resolved = explicit
				elif name_match:
					# Parse a trailing integer from a template name such as "Vigil 2".
					var lower_name2 := ability_name.to_lower()
					var remainder := lower_name2.substr(keyword_id.length()).strip_edges()
					resolved = maxi(0, int(remainder)) if remainder.is_valid_int() else 1
				else:
					resolved = 1
	return maxi(0, resolved)


static func keyword_amount(card: Dictionary, keyword_id: String) -> int:
	if card.is_empty() or keyword_id == "":
		return 0
	var best := 0
	for key in ["keywords", "keyword_refs"]:
		var raw = card.get(key, null)
		if raw is Array:
			for entry in raw as Array:
				best = maxi(best, _amount_from_keyword_entry(entry, keyword_id))
	var direct = card.get(keyword_id, null)
	if direct is Dictionary:
		best = maxi(best, _amount_from_keyword_entry(direct, keyword_id))
	elif (direct is int or direct is float) and not (direct is bool):
		best = maxi(best, maxi(0, int(direct)))
	for container_key in ["combat_keywords", "combat"]:
		var raw_container = card.get(container_key, null)
		if raw_container is Dictionary:
			var container: Dictionary = raw_container
			if container.has(keyword_id):
				var value = container.get(keyword_id, null)
				if value is Dictionary:
					best = maxi(best, _amount_from_keyword_entry(value, keyword_id))
				elif (value is int or value is float) and not (value is bool):
					best = maxi(best, maxi(0, int(value)))
		elif raw_container is Array:
			for entry in raw_container as Array:
				best = maxi(best, _amount_from_keyword_entry(entry, keyword_id))
	var raw_abilities = card.get("abilities", [])
	if raw_abilities is Array:
		for ability in raw_abilities as Array:
			best = maxi(best, _amount_from_ability(ability, keyword_id))
	return best


static func breakthrough_amount(card: Dictionary) -> int:
	return keyword_amount(card, BREAKTHROUGH_KEYWORD)


static func vigil_amount(card: Dictionary) -> int:
	var amount := keyword_amount(card, VIGIL_KEYWORD)
	if amount > 0:
		return amount
	# Fallback for raw Vigil templates: triggered unit_blocks modify_stats with negative power.
	var raw_abilities = card.get("abilities", [])
	if not (raw_abilities is Array):
		return 0
	for ability in raw_abilities as Array:
		if not (ability is Dictionary):
			continue
		var ab: Dictionary = ability
		if str(ab.get("kind", "")) != "triggered":
			continue
		if EventContext.canonical_event_name(str(ab.get("trigger", ""))) != "unit_blocks":
			continue
		var raw_effects = ab.get("effects", [])
		if not (raw_effects is Array):
			continue
		for raw_effect in raw_effects as Array:
			if not (raw_effect is Dictionary):
				continue
			var effect: Dictionary = raw_effect
			if str(effect.get("op", "")) != "modify_stats":
				continue
			var power := int(effect.get("power", 0))
			if power < 0:
				amount += absi(power)
	return amount


static func has_implicit_event_target(effect: Dictionary) -> bool:
	var result := (
		IMPLICIT_EVENT_TARGETS.has(str(effect.get("target_from", "")))
		or IMPLICIT_EVENT_TARGETS.has(str(effect.get("event_binding", "")))
	)
	var raw_target = effect.get("target", null)
	if not result and raw_target is String:
		result = IMPLICIT_EVENT_TARGETS.has(str(raw_target))
	elif not result and raw_target is Dictionary:
		var target: Dictionary = raw_target
		result = (
			IMPLICIT_EVENT_TARGETS.has(str(target.get("scope", "")))
			or IMPLICIT_EVENT_TARGETS.has(str(target.get("path", "")))
			or IMPLICIT_EVENT_TARGETS.has(str(target.get("event_binding", "")))
		)
	return result


static func event_attacker_id(context: Dictionary) -> int:
	for key in ["attacker_instance_id", "attacker"]:
		var resolved := _instance_id_from_value(context.get(key, null))
		if resolved >= 0:
			return resolved
	var raw_event = context.get("event", null)
	if raw_event is Dictionary:
		var event_dict: Dictionary = raw_event
		for key in ["attacker_instance_id", "attacker"]:
			var from_event := _instance_id_from_value(event_dict.get(key, null))
			if from_event >= 0:
				return from_event
		var raw_ctx = event_dict.get("context", null)
		if raw_ctx is Dictionary:
			var event_ctx: Dictionary = raw_ctx
			for key in ["attacker_instance_id", "attacker"]:
				var from_ctx := _instance_id_from_value(event_ctx.get(key, null))
				if from_ctx >= 0:
					return from_ctx
		if str(event_dict.get("type", "")) == "unit_blocked" and str(event_dict.get("subject_kind", "")) == "card":
			var subject_id := _instance_id_from_value(event_dict.get("subject", null))
			if subject_id >= 0:
				return subject_id
	return -1


static func _instance_id_from_value(value: Variant) -> int:
	if (value is int or value is float) and not (value is bool):
		return int(value)
	if value is Dictionary:
		var dict: Dictionary = value
		if dict.has("instance_id"):
			return int(dict.get("instance_id", -1))
	return -1


static func attacker_is_attacking(state: GameState, attacker_id: int) -> bool:
	if state == null or attacker_id < 0:
		return false
	var card: Dictionary = state.card_instances.get(str(attacker_id), {})
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return false
	if str(card.get("kind", "")) not in ["unit", "leader"]:
		return false
	for raw_container in [state.pending_decision, state.deferred_combat]:
		if not (raw_container is Dictionary):
			continue
		var container: Dictionary = raw_container
		var raw_declarations = container.get("declarations", null)
		if not (raw_declarations is Array):
			continue
		for raw_declaration in raw_declarations as Array:
			if (
				raw_declaration is Dictionary
				and int((raw_declaration as Dictionary).get("instance_id", -1)) == attacker_id
			):
				return true
	return bool(card.get("attacking", false)) or bool(card.get("is_attacking", false))


static func compute_attack_assignment(power: int, breakthrough_n: int, blockers: Array) -> Dictionary:
	## Deterministic blocked-attacker damage assignment (LEX 3.8(4)-(5), E-11):
	## lethal-first in blocker order; X = max(0, power - L); if X > 0 and blocked,
	## min(N, X) goes to the defending player and X - min(N, X) to the last blocker.
	## Total assigned to blockers + player equals max(0, power) when blockers exist.
	var final_power := maxi(0, power)
	var cap := maxi(0, breakthrough_n)
	var entries: Array = []
	var total_lethal := 0
	for raw_blocker in blockers:
		var entry: Dictionary = raw_blocker if raw_blocker is Dictionary else {}
		var lethal := maxi(0, int(entry.get("lethal", 0)))
		entries.append({"instance_id": int(entry.get("instance_id", -1)), "lethal": lethal})
		total_lethal += lethal
	var remaining := final_power
	var assignments: Array = []
	for entry in entries:
		var assigned := mini(remaining, int(entry.get("lethal", 0)))
		(
			assignments
			. append(
				{
					"instance_id": int(entry.get("instance_id", -1)),
					"lethal": int(entry.get("lethal", 0)),
					"assigned": assigned,
				}
			)
		)
		remaining -= assigned
	var excess := remaining
	var player_damage := 0
	var excess_to_last := 0
	if not entries.is_empty() and excess > 0:
		if cap > 0:
			player_damage = mini(cap, excess)
			excess_to_last = excess - player_damage
		else:
			excess_to_last = excess
		if excess_to_last > 0:
			var last_index := assignments.size() - 1
			var last_assignment: Dictionary = assignments[last_index]
			last_assignment["assigned"] = int(last_assignment.get("assigned", 0)) + excess_to_last
	var blocker_damage_total := 0
	for assignment in assignments:
		blocker_damage_total += int((assignment as Dictionary).get("assigned", 0))
	return {
		"attacker_power": final_power,
		"breakthrough": cap,
		"blocker_count": entries.size(),
		"blockers": assignments,
		"total_lethal": total_lethal,
		"excess": excess,
		"player_damage": player_damage,
		"excess_to_last_blocker": excess_to_last,
		"blocker_damage_total": blocker_damage_total,
		"total_assigned": blocker_damage_total + player_damage,
	}


static func preview_attack(attacker_power: int, breakthrough_n: int, blockers: Array) -> Dictionary:
	## Full attack preview including the unblocked case (unblocked deals full power; Breakthrough does nothing extra).
	var power := maxi(0, attacker_power)
	var cap := maxi(0, breakthrough_n)
	if blockers.is_empty():
		return {
			"attacker_power": power,
			"breakthrough": cap,
			"blocked": false,
			"blockers": [],
			"total_lethal": 0,
			"excess": power,
			"player_damage": power,
			"excess_to_last_blocker": 0,
			"blocker_damage_total": 0,
			"total_assigned": power,
		}
	var result := compute_attack_assignment(power, cap, blockers)
	result["blocked"] = true
	return result


static func preview_blocked_attack(attacker: Dictionary, blocker_cards: Array, order_ids: Array = []) -> Dictionary:
	var power := maxi(0, int(attacker.get("power", 0)))
	var cap := breakthrough_amount(attacker)
	var by_id: Dictionary = {}
	var original_ids: Array = []
	for raw_blocker in blocker_cards:
		if not (raw_blocker is Dictionary):
			continue
		var blocker: Dictionary = raw_blocker
		var bid := int(blocker.get("instance_id", -1))
		by_id[bid] = blocker
		original_ids.append(bid)
	var ordered_ids: Array = []
	if not order_ids.is_empty():
		for raw_id in order_ids:
			var oid := int(raw_id)
			if by_id.has(oid) and not ordered_ids.has(oid):
				ordered_ids.append(oid)
	for bid2 in original_ids:
		if not ordered_ids.has(bid2):
			ordered_ids.append(bid2)
	var entries: Array = []
	for bid3 in ordered_ids:
		var blocker2: Dictionary = by_id[bid3]
		var lethal := maxi(0, int(blocker2.get("toughness", 0)) - int(blocker2.get("damage", 0)))
		entries.append({"instance_id": bid3, "lethal": lethal, "power": maxi(0, int(blocker2.get("power", 0)))})
	var result := preview_attack(power, cap, entries)
	return result
