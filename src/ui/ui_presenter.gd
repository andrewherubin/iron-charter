class_name UiPresenter
extends RefCounted
## UI-only formatting/grouping helpers (no rules).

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
	{"phase": 5, "name": "End"},
]


static func phase_step_states(phase: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for step in PHASE_STEPS:
		var step_phase := int(step.get("phase", 0))
		var state := "upcoming"
		if phase == 6:
			state = "done"
		elif phase == step_phase:
			state = "active"
		elif phase > step_phase:
			state = "done"
		out.append({"phase": step_phase, "name": str(step.get("name", "")), "state": state})
	return out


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
	var names := {0: "SETUP", 1: "START", 2: "DRAW", 3: "DEVELOPMENT", 4: "COMBAT", 5: "END", 6: "GAME_OVER"}
	return str(names.get(phase, str(phase)))


static func prompt_text(engine) -> String:
	if engine == null:
		return ""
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


## Returns confirmation modal copy for destructive UI actions, or {} when no
## confirmation is needed. Pure UI helper so the flow is unit-testable.
static func confirm_prompt(kind: String) -> Dictionary:
	if kind == "concede":
		return {
			"title": "CONCEDE MATCH",
			"message": "Concede this match? The game ends immediately and your opponent wins.",
			"confirm_label": "Concede Match",
			"danger": true,
		}
	if kind == "quit":
		return {
			"title": "QUIT IRON CHARTER",
			"message": "Quit the game? The current match will be lost.",
			"confirm_label": "Quit Game",
			"danger": true,
		}
	return {}


## Minimum scroll height for modal bodies. Confirmation dialogs must keep enough
## height for their message and action buttons to remain visible.
static func modal_body_min_height(kind: String) -> float:
	return 132.0 if kind == "confirm" else 300.0


## Concise in-game help content shown by the top-bar Help modal.
static func help_sections() -> Array[Dictionary]:
	return [
		{
			"title": "GOAL",
			"lines":
			[
				"Reduce your opponent from 30 life to 0. Each turn moves through Start, Draw, Development, Combat, and End.",
			],
		},
		{
			"title": "PLAYING CARDS",
			"lines":
			[
				(
					"Drag cards from your hand to the matching section: Units, Infrastructure, "
					+ "Operations, or Leader to deploy your Leader."
				),
				"Click any card or Doctrine to open a popup of every action it can take right now.",
				"Drop any card or Doctrine on DROP TO PLAY to let the game pick the first legal action.",
				(
					"Only Unit cards can be processed into resources: drop a Unit on Resources, "
					+ "or on a colored resource chip to choose its faction."
				),
			],
		},
		{
			"title": "READING THE BOARD",
			"lines":
			[
				"Resource chips show available/capacity (for example IND 2/2). A dim chip has no resources left this turn.",
				"Cards glow green when they have a legal action now. Hover any card to expand its full rules text.",
				"A deployed Leader moves from the Leader section into Units. Ready units show a READY badge.",
			],
		},
		{
			"title": "COMBAT",
			"lines":
			[
				(
					"In Combat, drag a ready unit onto the opponent's LIFE bar to stage an attack, "
					+ "then click Declare Attack. Click Clear to reset staging."
				),
				(
					"When blocking, drag a ready unit onto an attacking enemy to stage a block, "
					+ "then click Assign Blocks, or click Skip Blocks."
				),
			],
		},
		{
			"title": "PHASES & SAFETY",
			"lines":
			[
				"When you have no action other than ending the phase, the game advances automatically after a short pause.",
				(
					"Click the center-bar button to end a phase early or resolve a prompt. "
					+ "Pending triggers open a required decision dialog."
				),
				(
					"Press Esc to close an open dialog or cancel Match Setup. "
					+ "Concede Match and quitting a live match ask for confirmation."
				),
			],
		},
	]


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
