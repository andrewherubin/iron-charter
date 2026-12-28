class_name UiCounterBadges
extends RefCounted
## RESET-22 player counter badges, projections, initiative, and elimination presentation.
## Pure UI helpers over PlayerView-projected public fields (no rules computation).

const UiTheme = preload("res://src/ui/theme.gd")

const COUNTER_ORDER: Array[String] = ["debt", "ward", "command", "leverage"]
const BANKED_COUNTER_IDS: Array[String] = ["command", "leverage"]
const BANKED_RULES_NOTE := (
	"Banked on this player's banner (pooled here); persists across turns and is not a per-turn " + "faction resource."
)
const COUNTER_INFO := {
	"debt":
	{
		"id": "debt",
		"name": "Debt",
		"cap": 2,
		"color": Color(1.0, 0.72, 0.36, 1),
		"rules_text":
		(
			"Debt (cap 2): player counter tracked on your banner. At the start of your turn, auto-pay 1 available "
			+ "primary resource per Debt. Each unpaid Debt causes 1 life loss (lose_life, not damage). "
			+ "All Debt then clears."
		),
	},
	"ward":
	{
		"id": "ward",
		"name": "Ward",
		"cap": -1,
		"color": Color(0.45, 0.86, 0.84, 1),
		"rules_text":
		(
			"Ward: player counter tracked on your banner; absorbs damage to you 1-for-1 before life is lost; "
			+ "expires at start of your next turn. Never prevents lose_life or damage to units."
		),
	},
	"command":
	{
		"id": "command",
		"name": "Command",
		"cap": 5,
		"color": Color(0.94, 0.56, 0.44, 1),
		"rules_text":
		(
			"Command (cap 5): banked Military currency, pooled on your banner. Persists across turns; "
			+ "not a per-turn faction resource. Gain via Command; spend as a cost on Command abilities."
		),
	},
	"leverage":
	{
		"id": "leverage",
		"name": "Leverage",
		"cap": 6,
		"color": Color(0.76, 0.64, 0.98, 1),
		"rules_text":
		(
			"Leverage (cap 6): banked Underworld currency, pooled on your banner. Persists across turns; "
			+ "not a per-turn faction resource. Gain via Extort and effects; spend as a cost on Leverage abilities."
		),
	},
}


static func all_counters() -> Array[String]:
	var out: Array[String] = []
	for counter_id in COUNTER_ORDER:
		out.append(counter_id)
	return out


static func counter_info(counter_id: String) -> Dictionary:
	var raw = COUNTER_INFO.get(counter_id, {})
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {"id": counter_id, "name": counter_id.capitalize(), "cap": -1, "color": UiTheme.TEXT, "rules_text": ""}


static func counter_rules(counter_id: String) -> String:
	return str(counter_info(counter_id).get("rules_text", ""))


static func counter_value(player: Dictionary, counter_id: String) -> int:
	if player.is_empty() or counter_id == "":
		return 0
	var raw_counters = player.get("counters", {})
	if raw_counters is Dictionary and (raw_counters as Dictionary).has(counter_id):
		return maxi(0, int((raw_counters as Dictionary).get(counter_id, 0)))
	return maxi(0, int(player.get(counter_id, 0)))


## Active public counter badges for a PlayerView-projected player. Legacy Shield is
## never surfaced in reset presentation (Ward replaces it).
static func player_badges(player: Dictionary, _view: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player.is_empty():
		return out
	var debt_proj := debt_projection(player)
	for counter_id in COUNTER_ORDER:
		var value := counter_value(player, counter_id)
		if value <= 0:
			continue
		out.append(_counter_badge(counter_id, value, debt_proj))
	return out


## Persistent banked-currency slots for the player's own banner. Unlike active
## counters these are always emitted (even at 0) so players can see where Command
## and Leverage are pooled.
static func banked_badges(player: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player.is_empty():
		return out
	for counter_id in BANKED_COUNTER_IDS:
		out.append(_counter_badge(counter_id, counter_value(player, counter_id), debt_projection(player)))
	return out


static func _counter_badge(counter_id: String, value: int, debt_proj: Dictionary = {}) -> Dictionary:
	var info := counter_info(counter_id)
	var cap := int(info.get("cap", -1))
	var text := _badge_text(counter_id, value, cap)
	var short_text := _short_badge_text(counter_id, value, cap)
	var rules_text := str(info.get("rules_text", ""))
	var tooltip := _counter_tooltip(counter_id, value, cap, rules_text, debt_proj)
	var lethal := false
	if counter_id == "debt":
		lethal = bool(debt_proj.get("lethal", false))
	return {
		"id": counter_id,
		"counter_id": counter_id,
		"kind": "counter",
		"scope": "player",
		"name": str(info.get("name", counter_id.capitalize())),
		"value": value,
		"cap": cap,
		"text": text,
		"short_text": short_text,
		"label": text,
		"color": info.get("color", UiTheme.TEXT),
		"tooltip": tooltip,
		"rules_text": rules_text,
		"banked": counter_id in BANKED_COUNTER_IDS,
		"active": value > 0 or not (counter_id in BANKED_COUNTER_IDS),
		"lethal": lethal,
	}


static func _counter_tooltip(
	counter_id: String, value: int, cap: int, rules_text: String, debt_proj: Dictionary = {}
) -> String:
	var info := counter_info(counter_id)
	var display_name := str(info.get("name", counter_id.capitalize()))
	if counter_id in BANKED_COUNTER_IDS:
		return (
			"%s: %d/%d (cap %d) — banked on this player's banner.\n%s\n%s"
			% [display_name, value, cap, cap, BANKED_RULES_NOTE, rules_text]
		)
	var line := "%s: %d" % [display_name, value]
	if cap > 0:
		line += "/%d (cap %d)" % [cap, cap]
	var tip := line + " — player counter shown on this player's banner.\n" + rules_text
	if counter_id == "debt" and not debt_proj.is_empty():
		var projection_summary := str(debt_proj.get("summary", ""))
		if projection_summary != "":
			tip += "\n" + projection_summary
	return tip


## Combined tooltip for a player's counter strip / board counter line.
static func counters_tooltip(player: Dictionary, _view: Dictionary = {}) -> String:
	if player.is_empty():
		return ""
	var tips: Array[String] = []
	var debt_proj := debt_projection(player)
	for counter_id in COUNTER_ORDER:
		var value := counter_value(player, counter_id)
		if value <= 0 and not (counter_id in BANKED_COUNTER_IDS):
			continue
		var info := counter_info(counter_id)
		var cap := int(info.get("cap", -1))
		tips.append(_counter_tooltip(counter_id, value, cap, str(info.get("rules_text", "")), debt_proj))
	return "\n\n".join(tips)


static func banked_cluster_tooltip(player: Dictionary, view: Dictionary = {}) -> String:
	return (
		"BANKED — currencies stored on this player's banner.\n"
		+ BANKED_RULES_NOTE
		+ "\nResource chips are per-turn mana; Command (cap 5) and Leverage (cap 6) are not resources.\n\n"
		+ counters_tooltip(player, view)
	)


## Projected start-of-turn Debt payment/life loss read straight from PlayerView.debt_projection.
static func debt_projection(player: Dictionary) -> Dictionary:
	var out := {
		"available": false,
		"debt": counter_value(player, "debt"),
		"payment": 0,
		"life_loss": 0,
		"life": int(player.get("life", 0)) if player is Dictionary else 0,
		"life_after": int(player.get("life", 0)) if player is Dictionary else 0,
		"lethal": false,
		"severity": "none",
		"summary": "",
		"tooltip": "",
	}
	if player.is_empty():
		return out
	var debt := int(out.get("debt", 0))
	var life := int(player.get("life", 0))
	var raw_projection = player.get("debt_projection", {})
	if not (raw_projection is Dictionary) or (raw_projection as Dictionary).is_empty():
		out["summary"] = "No Debt." if debt <= 0 else "Debt projection unavailable."
		out["tooltip"] = str(counter_rules("debt"))
		return out
	var projection: Dictionary = raw_projection
	var payment := maxi(0, int(projection.get("payment", 0)))
	var life_loss := maxi(0, int(projection.get("life_loss", 0)))
	var life_after := int(projection.get("life_after", life))
	var lethal := debt > 0 and life_loss > 0 and life_after <= 0
	var severity := "none"
	if lethal:
		severity = "lethal"
	elif debt > 0 and life_loss > 0:
		severity = "warning"
	elif debt > 0:
		severity = "paid"
	var summary := "No Debt."
	if debt > 0:
		summary = (
			"Next start: projected payment %d, projected life loss %d (life after %d)."
			% [
				payment,
				life_loss,
				life_after,
			]
		)
		if lethal:
			summary = "LETHAL — " + summary
	out["available"] = true
	out["debt"] = debt
	out["payment"] = payment
	out["life_loss"] = life_loss
	out["life"] = life
	out["life_after"] = life_after
	out["lethal"] = lethal
	out["severity"] = severity
	out["summary"] = summary
	var tip := str(counter_rules("debt"))
	if debt > 0:
		tip += "\n" + summary
	out["tooltip"] = tip
	return out


## Compact preview badge for the projected next-start Debt payment / life loss.
static func debt_preview_badge(player: Dictionary) -> Dictionary:
	var projection := debt_projection(player)
	var debt := int(projection.get("debt", 0))
	if debt <= 0:
		return {}
	var payment := int(projection.get("payment", 0))
	var life_loss := int(projection.get("life_loss", 0))
	var lethal := bool(projection.get("lethal", false))
	var text := "Start: pay %d, -%d life" % [payment, life_loss]
	if life_loss <= 0:
		text = "Start: pay %d, no life loss" % payment
	if lethal:
		text = "LETHAL: -%d life" % life_loss
	var color := UiTheme.AMBER_BRIGHT
	if lethal:
		color = UiTheme.RED
	elif life_loss > 0:
		color = Color(1.0, 0.62, 0.34, 1)
	return {
		"id": "debt_projection",
		"counter_id": "debt",
		"kind": "projection",
		"scope": "player",
		"name": "Debt projection",
		"value": debt,
		"payment": payment,
		"life_loss": life_loss,
		"life_after": int(projection.get("life_after", 0)),
		"lethal": lethal,
		"severity": str(projection.get("severity", "none")),
		"text": text,
		"short_text": text,
		"label": text,
		"color": color,
		"tooltip": str(projection.get("tooltip", "")),
		"rules_text": str(counter_rules("debt")),
		"active": true,
	}


## All badges to render for a player: active player counters, persistent banked
## slots, Debt projection, and elimination status.
static func display_badges(player: Dictionary, view: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player.is_empty():
		return out
	var debt_proj := debt_projection(player)
	for counter_id in COUNTER_ORDER:
		if counter_id in BANKED_COUNTER_IDS:
			continue
		var value := counter_value(player, counter_id)
		if value <= 0:
			continue
		out.append(_counter_badge(counter_id, value, debt_proj))
	for raw_banked in banked_badges(player):
		if raw_banked is Dictionary:
			out.append(raw_banked as Dictionary)
	var preview := debt_preview_badge(player)
	if not preview.is_empty():
		out.append(preview)
	var elimination := elimination_summary(player, view)
	var badge: Dictionary = elimination.get("badge", {})
	if bool(elimination.get("eliminated", false)) and not badge.is_empty():
		out.append(badge)
	return out


static func player_summary(player: Dictionary, _view: Dictionary = {}) -> String:
	if player.is_empty():
		return "No counters"
	var parts: Array[String] = []
	for counter_id in COUNTER_ORDER:
		var value := counter_value(player, counter_id)
		if value <= 0 and not (counter_id in BANKED_COUNTER_IDS):
			continue
		var info := counter_info(counter_id)
		parts.append(_badge_text(counter_id, value, int(info.get("cap", -1))))
	var summary := ", ".join(parts)
	var projection := debt_projection(player)
	if int(projection.get("debt", 0)) > 0:
		summary += " · " + str(projection.get("summary", ""))
	return summary if summary != "" else "No counters"


static func seat_counter(view: Dictionary, seat: int, counter_id: String) -> int:
	var player := _player_for_seat(view, seat)
	return counter_value(player, counter_id)


## Second-player initiative indicator from projected view fields + format config.
static func initiative_indicator(view: Dictionary, human_seat: int = 0, format_config: Dictionary = {}) -> Dictionary:
	var out := {
		"visible": false,
		"active": false,
		"seat": -1,
		"bonus_turns": 0,
		"extra_draw": 0,
		"text": "",
		"short_text": "",
		"label": "",
		"tooltip": "",
	}
	if view.is_empty() or str(view.get("rules_mode", "")) != "reset":
		return out
	var cfg: Dictionary = format_config if format_config is Dictionary else {}
	var raw_view_rules = view.get("format_rules", {})
	var view_rules: Dictionary = raw_view_rules if raw_view_rules is Dictionary else {}
	var bonus_turns := _config_int(cfg, view_rules, "second_player_bonus_capacity_turns", 2)
	var extra_draw := _config_int(cfg, view_rules, "second_player_first_turn_extra_draw", 0)
	var initiative_seat := int(view.get("initiative_seat", -1))
	if initiative_seat < 0:
		initiative_seat = _designated_initiative_seat(view)
	var active_seat := int(view.get("active_seat", -1))
	var active_bonus := false
	for raw_player in _players(view):
		if not (raw_player is Dictionary):
			continue
		var player: Dictionary = raw_player
		if int(player.get("seat", -1)) != active_seat:
			continue
		var raw_turn = player.get("turn", {})
		if raw_turn is Dictionary and int((raw_turn as Dictionary).get("initiative_bonus", 0)) > 0:
			active_bonus = true
		break
	var visible := bonus_turns > 0 or extra_draw > 0
	out["visible"] = visible
	out["active"] = active_bonus
	out["seat"] = initiative_seat
	out["bonus_turns"] = bonus_turns
	out["extra_draw"] = extra_draw
	if not visible:
		out["text"] = "Initiative: none configured"
		out["short_text"] = "INITIATIVE: off"
		out["label"] = str(out["text"])
		out["tooltip"] = "Second-player initiative is not enabled for this format (config 0)."
		return out
	var seat_label := "P%d" % initiative_seat if initiative_seat >= 0 else "second player"
	var text := "Initiative: %s +1 primary for the first %d turn(s)" % [seat_label, bonus_turns]
	var short_text := "INITIATIVE +1"
	if bonus_turns <= 0 and extra_draw > 0:
		text = "Initiative: %s draws 1 extra card on their first turn" % seat_label
		short_text = "INITIATIVE DRAW"
	if active_bonus:
		if active_seat == human_seat:
			text = "Initiative: your +1 temporary primary bonus is active"
		else:
			text = "Initiative: %s +1 temporary primary bonus active" % seat_label
		short_text = "INITIATIVE +1"
	var parts: Array[String] = []
	parts.append(
		(
			"Second-player initiative (format config): the second player gets +1 temporary capacity and +1 "
			+ (
				"available in their primary faction at Start S3 for the first %d turn(s); removed at End E3."
				% bonus_turns
			)
		)
	)
	if extra_draw > 0:
		parts.append("Format also grants the initiative seat one extra first-turn draw.")
	if active_bonus:
		parts.append("The +1 temporary primary bonus is active on this turn.")
	if initiative_seat >= 0:
		parts.append("Initiative seat: P%d." % initiative_seat)
	out["text"] = text
	out["short_text"] = short_text
	out["label"] = text
	out["tooltip"] = "\n".join(parts)
	return out


## Elimination/cleanup status display for a projected player.
static func elimination_summary(player: Dictionary, _view: Dictionary = {}) -> Dictionary:
	var eliminated := false
	if not player.is_empty():
		eliminated = int(player.get("status", 0)) != 0
	if not eliminated:
		return {"eliminated": false, "badge": {}, "text": "", "tooltip": "", "cleanup": false}
	var tooltip := (
		"Player eliminated. Cleanup: battlefield cards and tokens, zones, resources, public counters "
		+ "(Debt/Ward/Command/Leverage), statuses, and seat-owned pending decisions are cleared; "
		+ "eliminated seats are skipped in turn order."
	)
	return {
		"eliminated": true,
		"cleanup": true,
		"text": "ELIMINATED · CLEANED UP",
		"tooltip": tooltip,
		"badge":
		{
			"id": "elimination",
			"kind": "status",
			"scope": "player",
			"name": "Eliminated",
			"text": "ELIMINATED",
			"short_text": "ELIMINATED",
			"label": "ELIMINATED",
			"color": UiTheme.RED,
			"tooltip": tooltip,
			"active": true,
			"lethal": false,
		},
	}


static func format_config_from_content(content: Dictionary) -> Dictionary:
	if content.is_empty():
		return {}
	var raw_formats = content.get("formats", {})
	if raw_formats is Dictionary:
		var formats: Dictionary = raw_formats
		for format_id in ["standard", "solo_starter", "standard_reset", "solo_starter_reset"]:
			var raw_format = formats.get(format_id, null)
			if raw_format is Dictionary:
				var format_def: Dictionary = raw_format
				var tags = format_def.get("tags", [])
				var is_reset = (
					str(format_def.get("id", "")).ends_with("_reset")
					or (tags is Array and (tags as Array).has("reset"))
				)
				if is_reset:
					return format_def.duplicate(true)
	var raw_format = content.get("format", null)
	if raw_format is Dictionary:
		var format_def2: Dictionary = raw_format
		var tags2 = format_def2.get("tags", [])
		if (
			str(format_def2.get("rules_mode", "")) == "reset"
			or str(format_def2.get("id", "")).ends_with("_reset")
			or (tags2 is Array and (tags2 as Array).has("reset"))
		):
			return format_def2.duplicate(true)
	return {}


## Builds a readable badge Label node (dark-theme friendly, tooltip attached).
static func badge_label(badge: Dictionary, font_size: int = 10) -> Label:
	var label_node := Label.new()
	label_node.text = str(badge.get("short_text", badge.get("text", "")))
	label_node.add_theme_font_size_override("font_size", maxi(8, font_size))
	var mono := UiTheme.font_role("mono_semibold")
	if mono != null:
		label_node.add_theme_font_override("font", mono)
	var color = badge.get("color", UiTheme.TEXT)
	label_node.add_theme_color_override("font_color", color if color is Color else UiTheme.TEXT)
	label_node.tooltip_text = str(badge.get("tooltip", ""))
	label_node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label_node.mouse_filter = Control.MOUSE_FILTER_PASS
	return label_node


## Updates an arena center-bar label from the projected initiative indicator.
static func apply_initiative_label(
	label_node: Label, view: Dictionary, human_seat: int, content: Dictionary = {}
) -> void:
	if label_node == null:
		return
	var config := format_config_from_content(content)
	var initiative := initiative_indicator(view, human_seat, config)
	var show_initiative := bool(initiative.get("visible", false))
	label_node.visible = show_initiative
	label_node.text = str(initiative.get("short_text", "")) if show_initiative else ""
	label_node.tooltip_text = str(initiative.get("tooltip", ""))
	label_node.add_theme_color_override(
		"font_color", UiTheme.AMBER_BRIGHT if bool(initiative.get("active", false)) else UiTheme.TEAL
	)


static func _badge_text(counter_id: String, value: int, cap: int) -> String:
	match counter_id:
		"debt":
			return "DEBT %d/%d" % [value, cap]
		"ward":
			return "WARD %d" % value
		"command":
			return "COMMAND %d/%d" % [value, cap]
		"leverage":
			return "LEVERAGE %d/%d" % [value, cap]
	return "%s %d" % [counter_id.to_upper(), value]


static func _short_badge_text(counter_id: String, value: int, cap: int) -> String:
	match counter_id:
		"debt":
			return "DEBT %d/%d" % [value, cap]
		"ward":
			return "WARD %d" % value
		"command":
			return "CMD %d/%d" % [value, cap]
		"leverage":
			return "LEV %d/%d" % [value, cap]
	return _badge_text(counter_id, value, cap)


static func _player_for_seat(view: Dictionary, seat: int) -> Dictionary:
	if view.is_empty():
		return {}
	for raw_player in _players(view):
		if raw_player is Dictionary and int((raw_player as Dictionary).get("seat", -1)) == seat:
			return raw_player as Dictionary
	var raw_you = view.get("you", null)
	if raw_you is Dictionary and int((raw_you as Dictionary).get("seat", -1)) == seat:
		return raw_you as Dictionary
	return {}


static func _players(view: Dictionary) -> Array:
	var raw = view.get("players", [])
	if raw is Array:
		return raw as Array
	var raw_you = view.get("you", null)
	if raw_you is Dictionary:
		return [raw_you]
	return []


static func _config_int(config: Dictionary, view_rules: Dictionary, key: String, fallback: int) -> int:
	if config.has(key) and (config[key] is int or config[key] is float):
		return maxi(0, int(config[key]))
	if view_rules.has(key) and (view_rules[key] is int or view_rules[key] is float):
		return maxi(0, int(view_rules[key]))
	return fallback


static func _designated_initiative_seat(view: Dictionary) -> int:
	var first_seat := int(view.get("first_player_seat", -1))
	if first_seat < 0:
		first_seat = 0
	var seats: Array[int] = []
	for raw_player in _players(view):
		if not (raw_player is Dictionary):
			continue
		var player: Dictionary = raw_player
		if int(player.get("status", 0)) != 0:
			continue
		var seat := int(player.get("seat", -1))
		if seat >= 0 and not seats.has(seat):
			seats.append(seat)
	seats.sort()
	if seats.size() <= 1:
		return -1
	for seat in seats:
		if seat > first_seat:
			return seat
	return int(seats[0])
