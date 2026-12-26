class_name UiPresenter
extends RefCounted
## UI-only formatting/grouping helpers (no rules).


static func phase_name(phase: int) -> String:
	var names := {0: "SETUP", 1: "START", 2: "DRAW", 3: "DEVELOPMENT", 4: "COMBAT", 5: "END", 6: "GAME_OVER"}
	return str(names.get(phase, str(phase)))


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
		"activate_doctrine": "doctrine",
		"resolve_operation": "operation",
		"decline_operation": "operation",
		"end_phase": "end",
		"concede": "end",
	}
	return str(m.get(t, "other"))


static func is_primary_action(t: String) -> bool:
	return t in ["start_match", "end_phase", "resolve_combat", "skip_blocks", "resolve_operation", "decline_operation"]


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


static func payment_summary(payment) -> String:
	if not (payment is Dictionary):
		return ""
	var parts: Array[String] = []
	for k in payment.keys():
		var v := int(payment[k])
		if v > 0:
			parts.append("%s%d" % [str(k).substr(0, 3).to_upper(), v])
	return ",".join(parts)


static func card_primary_faction(card: Dictionary) -> String:
	var factions = card.get("factions", [])
	if factions is Array and not factions.is_empty():
		return str(factions[0])
	return ""


static func faction_color(faction_id: String) -> Color:
	var colors := {
		"industry": Color(0.95, 0.62, 0.35, 1),
		"military": Color(0.9, 0.45, 0.45, 1),
		"commerce": Color(0.95, 0.85, 0.45, 1),
		"government": Color(0.55, 0.78, 0.95, 1),
		"underworld": Color(0.72, 0.62, 0.95, 1),
	}
	return colors.get(faction_id, Color(0.85, 0.85, 0.88, 1))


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
