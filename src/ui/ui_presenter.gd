class_name UiPresenter
extends RefCounted
## UI-only formatting/grouping helpers (no rules).

const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const ACTION_CATEGORY_ORDER: Array[String] = [
	"combat",
	"play",
	"ability",
	"process",
	"doctrine",
	"operation",
	"trigger",
	"start",
	"end",
	"other",
]

const PHASE_STEPS: Array[Dictionary] = [
	{"phase": 1, "name": "Start"},
	{"phase": 2, "name": "Draw"},
	{"phase": 3, "name": "Development"},
	{"phase": 4, "name": "Combat"},
	{"phase": 5, "name": "Post-Combat"},
	{"phase": 6, "name": "End"},
]
const PHASE_GAME_OVER := 7


static func phase_step_states(phase: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for step in PHASE_STEPS:
		var step_phase := int(step.get("phase", 0))
		var state := "upcoming"
		if phase == PHASE_GAME_OVER:
			state = "done"
		elif phase == step_phase:
			state = "active"
		elif phase > step_phase:
			state = "done"
		out.append({"phase": step_phase, "name": str(step.get("name", "")), "state": state})
	return out


static func phase_hint(phase: int) -> String:
	if phase == 4:
		return "Drag a ready unit onto the opponent's LIFE bar to attack, or onto attackers to block"
	if phase == 5:
		return "Post-Combat Development: deploy, process, or activate abilities before ending the turn"
	return "Drag cards to sections, or click a card to act or inspect"


static func category_title(category: String) -> String:
	var titles := {
		"combat": "Combat",
		"play": "Play Cards",
		"ability": "Abilities",
		"process": "Process",
		"doctrine": "Doctrine",
		"operation": "Operations",
		"trigger": "Triggers",
		"start": "Match",
		"end": "Turn",
		"other": "Other",
	}
	return str(titles.get(category, category.capitalize()))


static func phase_name(phase: int) -> String:
	var names := {
		0: "SETUP",
		1: "START",
		2: "DRAW",
		3: "DEVELOPMENT",
		4: "COMBAT",
		5: "POST-COMBAT DEVELOPMENT",
		6: "END",
		7: "GAME_OVER",
	}
	return str(names.get(phase, str(phase)))


static func prompt_text(engine) -> String:
	if engine == null:
		return ""
	var raw_decisions = engine.state.pending_decisions
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		var raw_first = (raw_decisions as Array)[0]
		if raw_first is Dictionary:
			return pending_prompt(raw_first)
	var pending: Dictionary = engine.state.pending_decision
	if not pending.is_empty():
		return pending_prompt(pending)
	var phase := int(engine.state.phase)
	if phase == 0:
		return "Prompt: start match"
	if phase == 4:
		return "Prompt: combat"
	return ""


static func pending_prompt(pending: Dictionary) -> String:
	if not pending.has("type") and pending.has("kind"):
		var prompt_text_value := str(pending.get("prompt", ""))
		if prompt_text_value != "":
			return "Prompt: %s" % prompt_text_value
		return "Prompt: %s" % str(pending.get("kind", "decision")).replace("_", " ")
	var t := str(pending.get("type", ""))
	var step := str(pending.get("step", ""))
	var key := "%s:%s" % [t, step]
	var prompts := {
		"combat:declare_attackers": "Prompt: declare attackers",
		"combat:blocks": "Prompt: assign blockers or skip",
		"combat:resolve": "Prompt: resolve combat",
		"combat:damage": "Prompt: resolve combat",
		"operation_trigger:": "Prompt: resolve triggered operation",
		"ability_trigger:": "Prompt: resolve triggered ability",
		"trigger_order:": "Prompt: order your triggers",
	}
	return str(prompts.get(key, "Prompt: %s %s" % [t, step]))


static func action_category(t: String) -> String:
	var m := {
		"start_match": "start",
		"declare_attackers": "combat",
		"assign_blockers": "combat",
		"skip_blocks": "combat",
		"resolve_combat": "combat",
		"process_card": "process",
		"deploy_unit": "play",
		"deploy_leader": "play",
		"deploy_infrastructure": "play",
		"play_directive": "play",
		"set_operation": "play",
		"activate_ability": "ability",
		"activate_doctrine": "doctrine",
		"resolve_operation": "operation",
		"decline_operation": "operation",
		"resolve_trigger": "trigger",
		"order_triggers": "trigger",
		"answer_decision": "other",
		"end_phase": "end",
		"concede": "end",
	}
	return str(m.get(t, "other"))


static func is_primary_action(t: String) -> bool:
	return (
		t
		in [
			"start_match",
			"end_phase",
			"resolve_combat",
			"skip_blocks",
			"resolve_operation",
			"decline_operation",
			"resolve_trigger",
			"order_triggers",
		]
	)


static func cost_summary(cost) -> String:
	if not (cost is Dictionary):
		return ""
	var g := int(cost.get("generic", 0))
	var pips: Dictionary = cost.get("pips", {})
	var parts: Array[String] = []
	if g > 0:
		parts.append("G%d" % g)
	for k in pips.keys():
		parts.append("%s%d" % [str(k).substr(0, 3).to_upper(), int(pips[k])])
	return ",".join(parts)


## Player-facing cost text, e.g. "2 generic + 1 Industry".
static func friendly_cost(cost) -> String:
	if not (cost is Dictionary):
		return ""
	var cost_dict: Dictionary = cost
	var parts: Array[String] = []
	var generic := int(cost_dict.get("generic", 0))
	if generic > 0:
		parts.append("%d generic" % generic)
	var raw_pips = cost_dict.get("pips", {})
	if raw_pips is Dictionary:
		var pips: Dictionary = raw_pips
		var keys: Array = pips.keys()
		keys.sort()
		for key in keys:
			var count := int(pips[key])
			if count > 0:
				parts.append("%d %s" % [count, str(key).capitalize()])
	return " + ".join(parts)


## Component-aware cost lines for pay_cost modals and action details.
## Supports resource costs, component arrays, and launch cost components
## (commit/Exert, sacrifice, discard, exile, lose_life, spend_counter, remove_counter).
static func friendly_cost_components(cost: Variant) -> Array[String]:
	var out: Array[String] = []
	_append_cost_component(out, cost)
	return out


static func decision_kind_label(kind: String) -> String:
	var labels := {
		"choose_cards": "Choose Cards",
		"choose_mode": "Choose Mode",
		"choose_targets": "Choose Targets",
		"confirm": "Confirm",
		"pay_cost": "Pay Cost",
		"order_items": "Order Items",
		"hidden_zone_search": "Deck Selection",
	}
	return str(labels.get(kind, kind.replace("_", " ").capitalize() if kind != "" else "Decision"))


static func _append_cost_component(out: Array[String], component: Variant) -> void:
	if component == null:
		return
	if component is Array:
		for raw_part in component as Array:
			_append_cost_component(out, raw_part)
		return
	if not (component is Dictionary):
		var text := str(component).strip_edges()
		if text != "":
			out.append(text)
		return
	var cost: Dictionary = component
	if cost.has("resources"):
		_append_cost_component(out, cost.get("resources", {}))
	if cost.has("generic") or cost.has("pips"):
		var resources_text := friendly_cost(cost)
		if resources_text != "":
			out.append(resources_text)
		return
	var component_id := str(cost.get("type", cost.get("id", "")))
	match component_id:
		"resources":
			_append_cost_component(out, cost.get("resources", cost.get("cost", {})))
		"commit", "exert":
			out.append(_exert_component_text(cost))
		"sacrifice":
			out.append(_sacrifice_component_text(cost))
		"discard":
			var discard_n := maxi(1, int(cost.get("amount", cost.get("count", 1))))
			out.append("Discard %d card%s" % [discard_n, "" if discard_n == 1 else "s"])
		"exile":
			var exile_n := maxi(1, int(cost.get("amount", cost.get("count", 1))))
			out.append("Exile %d card%s" % [exile_n, "" if exile_n == 1 else "s"])
		"lose_life":
			var life_n := maxi(1, int(cost.get("amount", 1)))
			out.append("Lose %d life" % life_n)
		"spend_counter":
			var spend_id := str(cost.get("counter", cost.get("counter_id", "")))
			var spend_n := maxi(1, int(cost.get("amount", 1)))
			out.append("Spend %d %s" % [spend_n, spend_id.capitalize()])
		"remove_counter":
			var remove_id := str(cost.get("counter", cost.get("counter_id", "+1/+1")))
			var remove_n := maxi(1, int(cost.get("amount", 1)))
			out.append("Remove %d %s counter%s" % [remove_n, remove_id, "" if remove_n == 1 else "s"])
		_:
			if component_id != "":
				out.append(component_id.capitalize())


static func _exert_component_text(cost: Dictionary) -> String:
	var target_raw = cost.get("target", cost.get("selector", ""))
	var target := str(target_raw) if target_raw is String else ""
	if target in ["self_unit", "self", "this_unit", "source_unit"]:
		return "Exert this unit"
	if target in ["friendly_unit", "other_unit"]:
		return "Exert a ready friendly unit"
	return "Exert a ready, non-sick friendly unit"


static func _sacrifice_component_text(cost: Dictionary) -> String:
	var target_raw = cost.get("target", cost.get("selector", ""))
	var target := str(target_raw) if target_raw is String else ""
	if target in ["other_unit", "another_unit", "other_friendly_unit"]:
		return "Sacrifice another friendly unit"
	if target in ["self_unit", "self", "this_unit"]:
		return "Sacrifice this unit"
	return "Sacrifice a friendly unit"


static func payment_summary(payment) -> String:
	if not (payment is Dictionary):
		return ""
	var parts: Array[String] = []
	for k in payment.keys():
		var raw = payment[k]
		if not (raw is int or raw is float):
			continue
		var v := int(raw)
		if v > 0:
			parts.append("%s%d" % [str(k).substr(0, 3).to_upper(), v])
	return ",".join(parts)


static func card_primary_faction(card: Dictionary) -> String:
	var factions = card.get("factions", [])
	if factions is Array and not factions.is_empty():
		return str(factions[0])
	return ""


static func faction_color(faction_id: String) -> Color:
	# UI signal accents from the accepted palette (UiTokens); generic stays neutral.
	var colors := {
		"industry": UiTokensScript.FACTION_INDUSTRY_UI,
		"military": UiTokensScript.FACTION_MILITARY_UI,
		"commerce": UiTokensScript.FACTION_COMMERCE_UI,
		"government": UiTokensScript.FACTION_GOVERNMENT_UI,
		"underworld": UiTokensScript.FACTION_UNDERWORLD_UI,
		# Neutral warm gray/amber for the generic resource pool (not a faction).
		"generic": Color(0.78, 0.74, 0.64, 1),
	}
	return colors.get(faction_id, Color(0.85, 0.85, 0.88, 1))


## Tooltip for a resource chip; generic capacity cannot pay colored pips or host processing.
static func resource_chip_tooltip(resource_id: String, available: int, capacity: int, can_process: bool) -> String:
	var usage := (
		"%s: %d available of %d capacity (per-turn faction resource; refreshes at this player's turn start)."
		% [resource_id.capitalize(), available, capacity]
	)
	if resource_id == "generic":
		return (
			usage
			+ " Pays generic costs only; it cannot pay colored pips. "
			+ "Command and Leverage are banked on the player's banner, not in resource chips."
		)
	var tip := usage + " Pays generic costs and %s pips." % resource_id.capitalize()
	if can_process:
		tip += " Drop a Unit card here to process it for %s." % resource_id.capitalize()
	tip += " Command and Leverage are banked on the player's banner, not in resource chips."
	return tip


static func action_group_key(action: Dictionary) -> String:
	var t := str(action.get("type", ""))
	var payload: Dictionary = (action.get("payload", {}) as Dictionary).duplicate(true)
	payload.erase("targets")
	if t == "declare_attackers":
		var attackers = payload.get("attackers", [])
		if attackers is Array:
			var norm := []
			for a in attackers:
				if a is Dictionary:
					var na = (a as Dictionary).duplicate(true)
					na.erase("target_seat")
					norm.append(na)
				else:
					norm.append(a)
			payload["attackers"] = norm
	if t == "assign_blockers":
		var assignments = payload.get("assignments", [])
		if assignments is Array:
			var norm2 := []
			for a in assignments:
				if a is Dictionary:
					var na2 = (a as Dictionary).duplicate(true)
					na2.erase("attacker_instance_id")
					norm2.append(na2)
				else:
					norm2.append(a)
			payload["assignments"] = norm2
	return JSON.stringify({"t": t, "p": payload})


static func grouped_actions(actions: Array) -> Array:
	var groups: Array = []
	var index_by_key := {}
	for action in actions:
		var a: Dictionary = action
		var key := action_group_key(a)
		if index_by_key.has(key):
			var idx := int(index_by_key[key])
			(groups[idx]["actions"] as Array).append(a)
		else:
			index_by_key[key] = groups.size()
			groups.append({"key": key, "actions": [a]})
	return groups


static func game_over_text(is_draw: bool, winner_seat: int, human_seat: int, turn: int) -> Dictionary:
	if is_draw:
		return {"text": "GAME OVER: DRAW (turn %d)" % turn, "color": Color(0.95, 0.85, 0.45, 1)}
	if winner_seat == human_seat:
		return {"text": "GAME OVER: YOU WIN (turn %d)" % turn, "color": Color(0.55, 0.95, 0.65, 1)}
	if winner_seat >= 0:
		return {
			"text": "GAME OVER: YOU LOSE (winner P%d, turn %d)" % [winner_seat, turn],
			"color": Color(0.95, 0.55, 0.55, 1)
		}
	return {"text": "GAME OVER: WINNER TEAM (turn %d)" % turn, "color": Color(0.95, 0.85, 0.45, 1)}


static func game_over_short(is_draw: bool, winner_seat: int, human_seat: int) -> Dictionary:
	if is_draw:
		return {"text": "RESULT: DRAW", "color": Color(0.95, 0.85, 0.45, 1)}
	if winner_seat == human_seat:
		return {"text": "RESULT: YOU WIN", "color": Color(0.55, 0.95, 0.65, 1)}
	if winner_seat >= 0:
		return {"text": "RESULT: YOU LOSE (P%d wins)" % winner_seat, "color": Color(0.95, 0.55, 0.55, 1)}
	return {"text": "RESULT: WINNER TEAM", "color": Color(0.95, 0.85, 0.45, 1)}
