class_name UiBoardView
extends RefCounted
## UI-only board/pending/detail rendering from PlayerView snapshots (no rules).

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiCounterBadges = preload("res://src/ui/counter_badges.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiKeywordReminder = preload("res://src/ui/keyword_reminder.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")

const VISIBLE_CARD_ZONES: Array[String] = [
	"battlefield",
	"leader_zone",
	"processing_zone",
	"graveyard",
	"exile",
	"hand",
	"operation_zone",
]


static func card_lookup(view: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if view.is_empty():
		return out
	var players_raw = view.get("players", [])
	var players: Array = players_raw if players_raw is Array else []
	if players.is_empty() and view.get("you", null) is Dictionary:
		players = [view["you"]]
	for player_raw in players:
		if not (player_raw is Dictionary):
			continue
		var zones_raw = (player_raw as Dictionary).get("zones", {})
		if not (zones_raw is Dictionary):
			continue
		var zones: Dictionary = zones_raw
		for zone_name in VISIBLE_CARD_ZONES:
			var zone_raw = zones.get(zone_name, {})
			if not (zone_raw is Dictionary):
				continue
			var cards_raw = (zone_raw as Dictionary).get("cards", [])
			if not (cards_raw is Array):
				continue
			for card_raw in cards_raw:
				if not (card_raw is Dictionary):
					continue
				var card: Dictionary = card_raw
				if bool(card.get("face_down", false)) or not bool(card.get("known", true)):
					continue
				if card.has("instance_id"):
					out[str(int(card.get("instance_id", -1)))] = card
	return out


static func resource_summary(player: Dictionary, reset_mode: bool = false) -> String:
	var res_raw = player.get("resources", {})
	var resources: Dictionary = res_raw if res_raw is Dictionary else {}
	var parts: Array[String] = []
	for fid in ["industry", "military", "commerce", "government", "underworld", "generic"]:
		if not resources.has(fid) or not (resources[fid] is Dictionary):
			continue
		var r: Dictionary = resources[fid]
		var cap := int(r.get("capacity", 0))
		var avail := int(r.get("available", 0))
		if cap > 0 or avail > 0:
			parts.append("%s %d/%d" % [fid.substr(0, 3).to_upper(), avail, cap])
	var shield := int(player.get("shield", 0))
	if shield > 0 and not reset_mode:
		parts.append("Shield %d" % shield)
	var debt := UiCounterBadges.counter_value(player, "debt")
	if debt > 0:
		parts.append("Debt %d" % debt)
	var ward := UiCounterBadges.counter_value(player, "ward")
	if ward > 0:
		parts.append("Ward %d" % ward)
	var command := UiCounterBadges.counter_value(player, "command")
	if command > 0:
		parts.append("Command %d" % command)
	var leverage := UiCounterBadges.counter_value(player, "leverage")
	if leverage > 0:
		parts.append("Leverage %d" % leverage)
	var turn_raw = player.get("turn", {})
	var turn: Dictionary = turn_raw if turn_raw is Dictionary else {}
	var flags: Array[String] = []
	if bool(turn.get("has_processed", false)):
		flags.append("processed")
	if bool(turn.get("doctrine_activated", false)):
		flags.append("doctrine used")
	if bool(turn.get("initiative_bonus", false)) or int(turn.get("initiative_bonus", 0)) > 0:
		flags.append("initiative +1")
	var summary := ", ".join(parts) if not parts.is_empty() else "(none)"
	if not flags.is_empty():
		summary += " [" + ", ".join(flags) + "]"
	return summary


static func card_status_markers(card: Dictionary) -> String:
	var markers: Array[String] = []
	if bool(card.get("ready", false)):
		markers.append("ready")
	if bool(card.get("committed", false)):
		markers.append("committed")
	if bool(card.get("summoning_sick", false)):
		markers.append("SS")
	if UiCardPresentation._is_pinned(card):
		markers.append("pinned")
	if bool(card.get("exile_on_death", false)):
		markers.append("exile on death")
	if bool(card.get("is_token", false)):
		markers.append("token")
	for raw_counter in UiCardPresentation.card_counters(card):
		var counter: Dictionary = raw_counter
		markers.append("%sx%d" % [str(counter.get("id", "")), int(counter.get("amount", 0))])
	for raw_flag in UiCardPresentation._capability_flags(card):
		markers.append(str(raw_flag))
	var dmg := int(card.get("damage", 0))
	if dmg > 0:
		markers.append("dmg:%d" % dmg)
	return " ".join(markers)


static func card_button_text(card: Dictionary) -> String:
	var fallback_name := "#%d" % int(card.get("instance_id", -1))
	var cname := str(card.get("name", card.get("card_id", fallback_name)))
	var kind := str(card.get("kind", ""))
	var head := "[%s]" % kind
	if kind in ["unit", "leader"]:
		head += " %s/%s" % [str(card.get("power", "0")), str(card.get("toughness", "0"))]
	var markers := card_status_markers(card)
	if markers != "":
		head += " | " + markers
	return "%s\n%s" % [cname, head]


static func ability_text(ab: Dictionary) -> String:
	var name := _optional_text(ab, "name")
	var kind := _optional_text(ab, "kind")
	var meta: Array[String] = []
	if kind != "":
		meta.append(kind.capitalize())
	var timing := _optional_text(ab, "timing")
	if timing != "":
		meta.append(timing.capitalize())
	var trigger := _optional_text(ab, "trigger")
	if trigger != "":
		meta.append("when %s" % _friendly_trigger(trigger))
	if _optional_text(ab, "source_zone") == "graveyard":
		meta.append("while in Graveyard")
	var raw_condition = ab.get("condition", null)
	var condition := ""
	if raw_condition is Dictionary:
		condition = "its condition is met"
	elif raw_condition is String:
		condition = _friendly_condition(str(raw_condition))
	if condition != "":
		meta.append("if %s" % condition)
	var cost_text := UiPresenter.friendly_cost(ab.get("cost", null))
	if cost_text != "":
		meta.append("cost: %s" % cost_text)
	if bool(ab.get("once_per_turn", false)):
		meta.append("once per turn")
	var label := name if name != "" else "Ability"
	if meta.is_empty():
		return label
	return "%s (%s)" % [label, ", ".join(meta)]


static func _optional_text(source: Dictionary, key: String) -> String:
	var raw = source.get(key, null)
	if raw == null:
		return ""
	return str(raw).strip_edges()


static func friendly_trigger(trigger: String) -> String:
	return _friendly_trigger(trigger)


static func _friendly_trigger(trigger: String) -> String:
	var labels := {
		"turn_started": "turn starts",
		"turn_ended": "turn ends",
		"attacked": "attacked",
		"attack_declared": "attack declared",
		"unit_deployed": "a unit is deployed",
		"infrastructure_deployed": "an Infrastructure is deployed",
		"leader_deployed": "a Leader is deployed",
		"leader_destroyed": "a Leader is destroyed",
		"leader_sacrificed": "a Leader is sacrificed",
		"unit_destroyed": "a unit is destroyed",
		"card_entered_graveyard": "a card enters a Graveyard",
		"processing_left": "a card leaves the Processing Zone",
		"unit_sacrificed": "a unit is sacrificed",
		"permanent_sacrificed": "a permanent is sacrificed",
		"unit_attacks": "this unit attacks",
		"unit_blocks": "this unit blocks",
		"unit_blocked": "this unit becomes blocked",
		"unit_processed": "a Unit card is processed",
		"unit_committed": "a unit becomes committed",
		"unit_ready": "a unit becomes ready",
		"permanent_entered_battlefield": "a permanent enters the battlefield",
		"token_created": "a token is created",
		"counter_added": "a counter is added",
		"counter_removed": "a counter is removed",
		"counter_moved": "a counter is moved",
		"status_added": "a status is added",
		"status_removed": "a status is removed",
		"debt_added": "Debt is gained",
		"debt_paid": "Debt is paid",
		"debt_unpaid": "Debt goes unpaid",
		"ward_absorbed": "Ward absorbs damage",
		"ward_expired": "Ward expires",
	}
	return str(labels.get(trigger, trigger.replace("_", " ")))


static func _friendly_condition(condition: String) -> String:
	var labels := {
		"another_card": "another card",
		"destroyed_nontoken": "the card is not a token",
		"sacrificed_nontoken": "the card is not a token",
	}
	if labels.has(condition):
		return str(labels[condition])
	return condition.replace("_", " ")


static func pending_lines(pending: Dictionary, view: Dictionary, human_seat: int) -> Array[String]:
	var lines: Array[String] = []
	if pending.is_empty():
		return lines
	var ptype := str(pending.get("type", ""))
	var cards := card_lookup(view)
	if ptype == "" and pending.has("kind"):
		var decision_seat := int(pending.get("seat", -1))
		var decision_kind := str(pending.get("kind", "decision"))
		var decision_label := UiPresenter.decision_kind_label(decision_kind)
		if decision_seat == human_seat:
			lines.append("Decision: %s" % decision_label)
			var prompt_value := str(pending.get("prompt", ""))
			if prompt_value != "":
				lines.append(prompt_value)
			var cost_lines := UiPresenter.friendly_cost_components(pending.get("cost", {}))
			if not cost_lines.is_empty():
				lines.append("Cost: " + " + ".join(cost_lines))
			var raw_options = pending.get("options", [])
			if raw_options is Array:
				for raw_option in raw_options as Array:
					if raw_option is Dictionary:
						var option_dict: Dictionary = raw_option
						var option_label := str(option_dict.get("label", ""))
						if option_label == "":
							option_label = str(option_dict.get("name", option_dict.get("option_id", "")))
						if option_label != "":
							lines.append("• %s" % option_label)
			if bool(pending.get("optional", false)):
				lines.append("Optional: you may decline this choice.")
		else:
			# Non-owner projection is only {decision_id, kind, seat}: stay neutral.
			lines.append("Opponent decision: %s" % decision_label)
			lines.append("Waiting for opponent (decision pending).")
		return lines
	if ptype == "combat":
		_combat_lines(pending, cards, lines)
	elif ptype == "operation_trigger":
		var seat := int(pending.get("seat", -1))
		var oid := int(pending.get("instance_id", -1))
		var source := "Hidden operation"
		if cards.has(str(oid)):
			source = UiActionView.card_name(cards, oid)
		var decision_text := "You decide" if seat == human_seat else "AI decides"
		lines.append(
			(
				"Triggered Operation: %s (%s) - %s"
				% [source, _friendly_trigger(str(pending.get("trigger", ""))), decision_text]
			)
		)
	elif ptype == "ability_trigger":
		var seat2 := int(pending.get("seat", -1))
		var sid := int(pending.get("source_instance_id", -1))
		var idx := int(pending.get("ability_index", -1))
		var source2 := UiActionView.card_name(cards, sid) if cards.has(str(sid)) else "Hidden source"
		var ab_name := _ability_name_from_card(cards, sid, idx)
		var decision_text2 := "You decide" if seat2 == human_seat else "AI decides"
		lines.append(
			(
				"Triggered Ability: %s / %s (%s) - %s"
				% [source2, ab_name, _friendly_trigger(str(pending.get("trigger", ""))), decision_text2]
			)
		)
	elif ptype == "trigger_order":
		var seat3 := int(pending.get("seat", -1))
		var raw_triggers = pending.get("triggers", [])
		var triggers: Array = raw_triggers if raw_triggers is Array else []
		if seat3 == human_seat and not triggers.is_empty():
			lines.append("Order your triggers: choose which one resolves next")
			for raw in triggers:
				if not (raw is Dictionary):
					continue
				var t: Dictionary = raw
				var t_source := int(t.get("source_instance_id", -1))
				var t_trigger := _friendly_trigger(str(t.get("trigger", "")))
				if str(t.get("source_kind", "")) == "operation":
					lines.append("Triggered Operation: %s (%s)" % [UiActionView.card_name(cards, t_source), t_trigger])
				else:
					var t_ability := _ability_name_from_card(cards, t_source, int(t.get("ability_index", -1)))
					lines.append(
						(
							"Triggered Ability: %s / %s (%s)"
							% [UiActionView.card_name(cards, t_source), t_ability, t_trigger]
						)
					)
		else:
			var count := triggers.size() if not triggers.is_empty() else int(pending.get("count", 0))
			var decision_text3 := "You decide" if seat3 == human_seat else "AI decides"
			lines.append("Trigger order pending: %d trigger(s) - %s" % [count, decision_text3])
	else:
		lines.append("Pending: %s %s" % [ptype, str(pending.get("step", ""))])
	return lines


## Builds the data for the pile inspection modal (graveyard/processed/deck/hand).
static func pile_report(
	view: Dictionary, content: Dictionary, seat: int, zone_name: String, human_seat: int
) -> Dictionary:
	var title := UiCopy.pile_title(zone_name)
	var result := {
		"title": "%s %s" % ["YOUR" if seat == human_seat else "OPPONENT", title],
		"subtitle": UiCopy.pile_description(zone_name),
		"entries": [],
		"cards": [],
		"note": "",
	}
	var player := _find_player(view, seat) if not view.is_empty() else {}
	var raw_zones = player.get("zones", {})
	var zones: Dictionary = raw_zones if raw_zones is Dictionary else {}
	var count := _zone_count(zones, zone_name)
	var card_word := "card" if count == 1 else "cards"
	if view.is_empty():
		result["note"] = "No match."
	elif player.is_empty():
		result["note"] = "Player not found."
	elif zone_name == "deck":
		result["note"] = "Deck order is hidden. %d %s remaining." % [count, card_word]
	elif zone_name == "hand":
		if seat == human_seat:
			result["note"] = ("Your hand is shown at the bottom of the board (%d %s)." % [count, card_word])
		else:
			result["note"] = "Opponent's hand is hidden (%d %s)." % [count, card_word]
	elif zone_name not in ["graveyard", "processing_zone", "exile"]:
		result["note"] = "No cards to show."
	else:
		var cards := _zone_cards(zones, zone_name)
		if cards.is_empty():
			result["note"] = "Empty."
		else:
			var history := cards.duplicate()
			history.reverse()
			var lookup := card_lookup(view)
			var entries: Array = []
			var card_ids: Array = []
			for raw_card in history:
				if not (raw_card is Dictionary):
					continue
				var iid := int((raw_card as Dictionary).get("instance_id", -1))
				if iid < 0:
					continue
				card_ids.append(iid)
				entries.append(detail_text(view, lookup, content, iid, -1))
			result["entries"] = entries
			result["cards"] = card_ids
			result["note"] = "Newest first. %d %s." % [count, card_word]
	return result


static func detail_text(
	view: Dictionary, cards: Dictionary, content: Dictionary, selected_instance_id: int, selected_doctrine_seat: int
) -> String:
	if view.is_empty():
		return "No match."
	if selected_doctrine_seat >= 0:
		return _doctrine_detail(view, content, selected_doctrine_seat)
	if selected_instance_id < 0:
		return "Click a card, Leader, or Doctrine to inspect it."
	var card_raw = cards.get(str(selected_instance_id), null)
	if not (card_raw is Dictionary):
		return "Card is hidden or unavailable."
	return _card_detail(card_raw as Dictionary, content)


static func render_board(ui, view: Dictionary, human_seat: int, content: Dictionary) -> void:
	var box: VBoxContainer = ui._state_box
	for child in box.get_children():
		child.queue_free()
	if view.is_empty():
		box.add_child(_mk_label("No match.", Color(0.7, 0.72, 0.75, 1), 14))
		return
	if bool(view.get("game_over", false)):
		var over := UiPresenter.game_over_short(
			bool(view.get("is_draw", false)), int(view.get("winner_seat", -1)), human_seat
		)
		var banner := _mk_label(str(over.get("text", "GAME OVER")), over.get("color", Color(0.95, 0.85, 0.45, 1)), 20)
		box.add_child(banner)
	var cards := card_lookup(view)
	var order: Array[int] = []
	var players_raw = view.get("players", [])
	if players_raw is Array:
		for player_raw in players_raw:
			if player_raw is Dictionary:
				var seat_val := int((player_raw as Dictionary).get("seat", -1))
				if seat_val != human_seat:
					order.append(seat_val)
	order.append(human_seat)
	for seat in order:
		var p := _find_player(view, seat)
		if p.is_empty():
			continue
		_render_player(ui, box, p, cards, content, human_seat, view)
	var pending_raw = view.get("pending_decision", {})
	if pending_raw is Dictionary and not (pending_raw as Dictionary).is_empty():
		_render_pending(box, pending_raw, view, human_seat)


static func _find_player(view: Dictionary, seat: int) -> Dictionary:
	var players_raw = view.get("players", [])
	if players_raw is Array:
		for player_raw in players_raw:
			if player_raw is Dictionary and int((player_raw as Dictionary).get("seat", -1)) == seat:
				return player_raw
	var you_raw = view.get("you", null)
	if you_raw is Dictionary and int((you_raw as Dictionary).get("seat", -1)) == seat:
		return you_raw
	return {}


static func _render_player(
	ui, box: VBoxContainer, p: Dictionary, cards: Dictionary, content: Dictionary, human_seat: int, view: Dictionary
) -> void:
	var seat := int(p.get("seat", -1))
	var zones_raw = p.get("zones", {})
	var zones: Dictionary = zones_raw if zones_raw is Dictionary else {}
	var faction := str(p.get("primary_faction", ""))
	var fac_col := UiPresenter.faction_color(faction)
	var hdr_col := fac_col.lightened(0.25) if seat == human_seat else fac_col.lightened(0.05)
	var is_reset := str(view.get("rules_mode", "")) == "reset"
	var status_txt := " [ELIMINATED]" if int(p.get("status", 0)) != 0 else ""
	var hdr := _mk_label(
		"P%d %s (%s)  Life:%d%s" % [seat, str(p.get("name", "")), faction, int(p.get("life", 0)), status_txt],
		hdr_col,
		16
	)
	box.add_child(hdr)
	if is_reset:
		var counter_text := UiCounterBadges.player_summary(p, view)
		if counter_text != "No counters":
			var counters_label := _mk_label("Counters: %s" % counter_text, Color(0.95, 0.82, 0.55, 1), 12)
			counters_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			counters_label.tooltip_text = str(UiCounterBadges.debt_projection(p).get("tooltip", ""))
			box.add_child(counters_label)
		var elimination := UiCounterBadges.elimination_summary(p, view)
		if bool(elimination.get("eliminated", false)):
			var cleanup_label := _mk_label(str(elimination.get("text", "ELIMINATED")), UiTheme.RED, 12)
			cleanup_label.tooltip_text = str(elimination.get("tooltip", ""))
			box.add_child(cleanup_label)
	var stats := _mk_label(
		(
			"Res: %s | Deck %d | Graveyard %d | Exile %d | Ops %d | Processing %d | Hand %d"
			% [
				resource_summary(p, is_reset),
				_zone_count(zones, "deck"),
				_zone_count(zones, "graveyard"),
				_zone_count(zones, "exile"),
				_zone_count(zones, "operation_zone"),
				_zone_count(zones, "processing_zone"),
				_zone_count(zones, "hand"),
			]
		),
		Color(0.72, 0.75, 0.8, 1),
		13
	)
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(stats)
	_add_leader_button(ui, box, p, cards, content, hdr_col)
	_add_doctrine_button(ui, box, p, content, seat, hdr_col)
	var battlefield := _zone_cards(zones, "battlefield")
	_add_zone_row(ui, box, "Battlefield", battlefield)
	if seat == human_seat:
		_add_zone_row(ui, box, "Hand", _zone_cards(zones, "hand"))
	else:
		box.add_child(_mk_label("Hand: %d hidden card(s)" % _zone_count(zones, "hand"), Color(0.6, 0.62, 0.66, 1), 13))
	if seat == human_seat:
		var own_ops := _zone_cards(zones, "operation_zone")
		var face_up_ops := 0
		for op_raw in own_ops:
			if op_raw is Dictionary and bool((op_raw as Dictionary).get("face_up", false)):
				face_up_ops += 1
		_add_zone_row(ui, box, "Operation Zone (face-up %d)" % face_up_ops, own_ops)
	else:
		var hidden_ops := _zone_count(zones, "operation_zone")
		box.add_child(_mk_label("Operation Zone: %d hidden (face-down)" % hidden_ops, Color(0.6, 0.62, 0.66, 1), 13))
	_add_zone_row(ui, box, "Processing", _zone_cards(zones, "processing_zone"))
	_add_zone_row(ui, box, "Graveyard", _zone_cards(zones, "graveyard"))
	_add_zone_row(ui, box, "Exile", _zone_cards(zones, "exile"))
	box.add_child(HSeparator.new())


static func _add_leader_button(
	ui, box: VBoxContainer, p: Dictionary, cards: Dictionary, content: Dictionary, hdr_col: Color
) -> void:
	var leader_raw = p.get("leader", {})
	var leader: Dictionary = leader_raw if leader_raw is Dictionary else {}
	var leader_iid := int(leader.get("instance_id", -1))
	var leader_card_raw = cards.get(str(leader_iid), null)
	if leader_iid < 0 or not (leader_card_raw is Dictionary):
		box.add_child(_mk_label("Leader: (none)", Color(0.6, 0.62, 0.66, 1), 13))
		return
	var lc: Dictionary = leader_card_raw
	var ldef := _def_from_map(content, "leaders_by_id", str(lc.get("card_id", "")))
	var lname := str(lc.get("name", ldef.get("name", "Leader")))
	var lrules := str(ldef.get("rules_text", ""))
	var ltext := "Leader: %s" % lname
	if lrules != "":
		ltext += " - " + lrules
	var lbtn := Button.new()
	lbtn.text = ltext
	lbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbtn.tooltip_text = "Inspect Leader %s" % lname
	lbtn.add_theme_color_override("font_color", hdr_col)
	lbtn.pressed.connect(ui._on_card_selected.bind(leader_iid))
	box.add_child(lbtn)


static func _add_doctrine_button(
	ui, box: VBoxContainer, p: Dictionary, content: Dictionary, seat: int, hdr_col: Color
) -> void:
	var doc_raw = p.get("doctrine", {})
	var doc_id := str((doc_raw as Dictionary).get("id", "")) if doc_raw is Dictionary else ""
	if doc_id == "":
		box.add_child(_mk_label("Doctrine: (none)", Color(0.6, 0.62, 0.66, 1), 13))
		return
	var ddef := _def_from_map(content, "doctrines_by_id", doc_id)
	var dname := str(ddef.get("name", doc_id))
	var drules := str(ddef.get("rules_text", ""))
	var dtext := "Doctrine: %s" % dname
	if drules != "":
		dtext += " - " + drules
	var dbtn := Button.new()
	dbtn.text = dtext
	dbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	dbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dbtn.tooltip_text = "Inspect Doctrine %s" % dname
	dbtn.add_theme_color_override("font_color", hdr_col)
	dbtn.pressed.connect(ui._on_doctrine_selected.bind(seat))
	box.add_child(dbtn)


static func _add_zone_row(ui, parent: VBoxContainer, label: String, cards_list: Array) -> void:
	var zone_box := VBoxContainer.new()
	zone_box.add_theme_constant_override("separation", 2)
	zone_box.add_child(_mk_label(label + ":", Color(0.75, 0.77, 0.8, 1), 13))
	if cards_list.is_empty():
		zone_box.add_child(_mk_label("  (empty)", Color(0.55, 0.57, 0.6, 1), 12))
		parent.add_child(zone_box)
		return
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	zone_box.add_child(flow)
	for card_raw in cards_list:
		if not (card_raw is Dictionary):
			continue
		var card: Dictionary = card_raw
		if bool(card.get("face_down", false)):
			flow.add_child(_mk_label("[Hidden operation]", Color(0.55, 0.57, 0.6, 1), 12))
		else:
			flow.add_child(_mk_card_button(ui, card))
	parent.add_child(zone_box)


static func _mk_card_button(ui, card: Dictionary) -> Button:
	var iid := int(card.get("instance_id", -1))
	var btn := Button.new()
	btn.text = card_button_text(card)
	btn.custom_minimum_size = Vector2(160, 56)
	btn.tooltip_text = str(card.get("name", ""))
	var fac := UiPresenter.card_primary_faction(card)
	btn.add_theme_color_override("font_color", UiPresenter.faction_color(fac))
	if iid >= 0 and iid == int(ui._selected_instance_id):
		btn.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
		btn.add_theme_constant_override("outline_size", 2)
	btn.pressed.connect(ui._on_card_selected.bind(iid))
	return btn


static func _render_pending(box: VBoxContainer, pending: Dictionary, view: Dictionary, human_seat: int) -> void:
	var header_title := str(pending.get("type", ""))
	if header_title == "":
		header_title = str(pending.get("kind", "decision"))
	var header := _mk_label(
		"Pending: %s / %s" % [header_title, str(pending.get("step", ""))], Color(0.95, 0.6, 0.45, 1), 15
	)
	box.add_child(header)
	var lines := pending_lines(pending, view, human_seat)
	var body := _mk_label(
		"\n".join(lines) if not lines.is_empty() else "(no pending details)", Color(0.95, 0.78, 0.62, 1), 13
	)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body)


static func _mk_label(text: String, color: Color, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", size)
	return label


static func _zone_raw(zones: Dictionary, zone_name: String) -> Dictionary:
	var raw = zones.get(zone_name, {})
	return raw if raw is Dictionary else {}


static func _zone_count(zones: Dictionary, zone_name: String) -> int:
	var zone := _zone_raw(zones, zone_name)
	if zone.has("count"):
		return int(zone.get("count", 0))
	var cards_raw = zone.get("cards", [])
	return (cards_raw as Array).size() if cards_raw is Array else 0


static func _zone_cards(zones: Dictionary, zone_name: String) -> Array:
	var zone := _zone_raw(zones, zone_name)
	var cards_raw = zone.get("cards", [])
	return cards_raw if cards_raw is Array else []


static func _card_detail(card: Dictionary, content: Dictionary) -> String:
	var kind := str(card.get("kind", ""))
	var def := _content_def(content, card)
	var lines: Array[String] = []
	var cname := str(card.get("name", def.get("name", "(unnamed)")))
	lines.append(cname)
	var type_parts: Array[String] = []
	var kind_text := kind
	if bool(card.get("is_token", false)):
		kind_text = "token"
	if kind_text == "" and def is Dictionary:
		kind_text = str(def.get("type", ""))
	if kind_text != "":
		type_parts.append(kind_text.capitalize())
	var faction_names := _faction_names(card, def)
	if not faction_names.is_empty():
		type_parts.append(" / ".join(faction_names))
	if not type_parts.is_empty():
		lines.append(" · ".join(type_parts))
	var cost_text := UiPresenter.friendly_cost(card.get("cost", def.get("cost", {})))
	if cost_text != "":
		lines.append("Cost: %s" % cost_text)
	if kind in ["unit", "leader", "token"]:
		var raw_stats = def.get("stats", {}) if def is Dictionary else {}
		var stats: Dictionary = raw_stats if raw_stats is Dictionary else {}
		var power := int(round(float(card.get("power", stats.get("power", 0)))))
		var toughness := int(round(float(card.get("toughness", stats.get("toughness", 0)))))
		var damage := maxi(0, int(card.get("damage", 0)))
		var remaining := maxi(0, toughness - damage)
		lines.append("P/T: %d/%d" % [power, remaining])
		if damage > 0:
			lines.append("Damage: %d (toughness %d/%d)" % [damage, remaining, toughness])
	var status := _card_status_line(card)
	if status != "":
		lines.append("Status: %s" % status)
	var profile := UiCardPresentation.token_profile(card, content)
	if not profile.is_empty():
		lines.append("Token profile: %s — %s" % [str(profile.get("name", "")), str(profile.get("short_rule", ""))])
		var flag_labels: Array = profile.get("flag_labels", [])
		if not flag_labels.is_empty():
			lines.append("Flags: %s" % ", ".join(flag_labels))
	var counter_texts: Array[String] = []
	for raw_counter in UiCardPresentation.card_counters(card):
		var counter: Dictionary = raw_counter
		counter_texts.append(str(counter.get("text", "")))
	if not counter_texts.is_empty():
		lines.append("Counters: %s" % ", ".join(counter_texts))
	var reminder_lines: Array[String] = []
	for raw_line in UiKeywordReminder.reminder_lines(def, content):
		if not reminder_lines.has(str(raw_line)):
			reminder_lines.append(str(raw_line))
	for raw_line2 in UiKeywordReminder.reminder_lines(card, content):
		if not reminder_lines.has(str(raw_line2)):
			reminder_lines.append(str(raw_line2))
	if not reminder_lines.is_empty():
		lines.append("Keywords:")
		for raw_reminder in reminder_lines:
			lines.append("  • " + raw_reminder)
	var rules := UiCardPresentation.rules_text(card, def, content)
	if rules != "":
		lines.append(rules)
	var flavor := str(def.get("flavor_text", "")).strip_edges()
	if flavor != "":
		lines.append("“%s”" % flavor)
	var def_abilities = def.get("abilities", [])
	var abilities: Variant = def_abilities
	if not (abilities is Array) or (abilities as Array).is_empty():
		abilities = card.get("abilities", [])
	if _has_graveyard_source_abilities(abilities):
		lines.append("While in Graveyard: this card's Graveyard abilities are active.")
	if abilities is Array and not (abilities as Array).is_empty():
		lines.append("Abilities:")
		for ab_raw in abilities:
			if ab_raw is Dictionary:
				lines.append("  • " + ability_text(ab_raw as Dictionary))
	return "\n".join(lines)


static func _has_graveyard_source_abilities(abilities: Variant) -> bool:
	if not (abilities is Array):
		return false
	for ab_raw in abilities:
		if ab_raw is Dictionary and str((ab_raw as Dictionary).get("source_zone", "")).strip_edges() == "graveyard":
			return true
	return false


static func has_graveyard_source_abilities(card: Dictionary, def: Dictionary = {}) -> bool:
	if def is Dictionary and _has_graveyard_source_abilities(def.get("abilities", [])):
		return true
	return _has_graveyard_source_abilities(card.get("abilities", []))


static func _faction_names(card: Dictionary, def: Dictionary) -> Array[String]:
	var names: Array[String] = []
	var raw_factions = card.get("factions", [])
	if raw_factions is Array:
		for raw_faction in raw_factions:
			var faction_name := str(raw_faction).strip_edges()
			if faction_name != "":
				names.append(faction_name.capitalize())
	if names.is_empty() and def is Dictionary:
		var def_factions = def.get("factions", [])
		if def_factions is Array:
			for raw_faction in def_factions:
				var faction_name := str(raw_faction).strip_edges()
				if faction_name != "":
					names.append(faction_name.capitalize())
		if names.is_empty():
			var single := str(def.get("faction", "")).strip_edges()
			if single != "":
				names.append(single.capitalize())
	return names


static func _card_status_line(card: Dictionary) -> String:
	var parts: Array[String] = []
	var zone := str(card.get("zone", ""))
	match zone:
		"hand":
			parts.append("In hand")
		"battlefield":
			parts.append("Deployed")
		"leader_zone":
			parts.append("Leader Zone")
		"operation_zone":
			parts.append("Face-up" if bool(card.get("face_up", false)) else "Set face-down")
		"processing_zone":
			var processed_faction := str(card.get("processed_faction", ""))
			parts.append(
				("Processed for %s" % processed_faction.capitalize()) if processed_faction != "" else "Processed"
			)
		"graveyard":
			parts.append("Graveyard")
		"exile":
			parts.append("Exiled")
		"deck":
			parts.append("In deck")
	if bool(card.get("is_token", false)):
		parts.append("Token (ceases to exist when it leaves the battlefield)")
	if bool(card.get("exile_on_death", false)):
		parts.append("Exile on death (destroyed: exile instead)")
	if bool(card.get("committed", false)):
		parts.append("Committed")
	elif bool(card.get("ready", false)):
		parts.append("Ready")
	if bool(card.get("summoning_sick", false)):
		parts.append("Summoning sick")
	if UiCardPresentation._is_pinned(card):
		parts.append(
			"Pinned (cannot attack or block; can still be targeted and use abilities; clears at your next Start)"
		)
	var counter_texts: Array[String] = []
	for raw_counter in UiCardPresentation.card_counters(card):
		counter_texts.append(str((raw_counter as Dictionary).get("text", "")))
	if not counter_texts.is_empty():
		parts.append("Counters: %s" % ", ".join(counter_texts))
	var flag_labels: Array[String] = []
	for raw_flag in UiCardPresentation._capability_flags(card):
		var flag := str(raw_flag)
		if flag == "cannot_block":
			flag_labels.append("Cannot block")
		elif flag == "must_attack":
			flag_labels.append("Must attack if able")
		else:
			flag_labels.append(flag.replace("_", " ").capitalize())
	if not flag_labels.is_empty():
		parts.append("Flags: %s" % ", ".join(flag_labels))
	return ", ".join(parts)


static func _doctrine_detail(view: Dictionary, content: Dictionary, seat: int) -> String:
	var player := _find_player(view, seat)
	var doc_raw = player.get("doctrine", {})
	var doc_id := str((doc_raw as Dictionary).get("id", "")) if doc_raw is Dictionary else ""
	if doc_id == "":
		return "No Doctrine selected."
	var def := _def_from_map(content, "doctrines_by_id", doc_id)
	if def.is_empty():
		return "Doctrine: %s" % doc_id
	var lines: Array[String] = []
	lines.append(str(def.get("name", doc_id)))
	var faction := str(def.get("faction", ""))
	lines.append("Doctrine · %s" % faction.capitalize() if faction != "" else "Doctrine")
	var rules := str(def.get("rules_text", "")).strip_edges()
	if rules != "":
		lines.append(rules)
	var raw_abilities = def.get("abilities", null)
	if raw_abilities is Array and not (raw_abilities as Array).is_empty():
		for ab_raw in raw_abilities as Array:
			if not (ab_raw is Dictionary):
				continue
			var ab: Dictionary = ab_raw
			if str(ab.get("kind", "")) == "activated":
				lines.append("Activate: " + ability_text(ab))
			else:
				lines.append("Passive: " + ability_text(ab))
	else:
		var pe_raw = def.get("persistent_effect", {})
		if pe_raw is Dictionary:
			var desc := str((pe_raw as Dictionary).get("description", "")).strip_edges()
			if desc != "":
				lines.append("Passive: " + desc)
		var aa_raw = def.get("activated_ability", {})
		if aa_raw is Dictionary and not (aa_raw as Dictionary).is_empty():
			lines.append("Activate: " + ability_text(aa_raw as Dictionary))
	var flavor := str(def.get("flavor_text", "")).strip_edges()
	if flavor != "":
		lines.append("“%s”" % flavor)
	return "\n".join(lines)


static func _def_from_map(content: Dictionary, map_key: String, id: String) -> Dictionary:
	var map_raw = content.get(map_key, {})
	if not (map_raw is Dictionary) or id == "":
		return {}
	var found = (map_raw as Dictionary).get(id, null)
	return found if found is Dictionary else {}


static func _content_def(content: Dictionary, card: Dictionary) -> Dictionary:
	var card_id := str(card.get("card_id", ""))
	if str(card.get("kind", "")) == "leader":
		var leader_def := _def_from_map(content, "leaders_by_id", card_id)
		if not leader_def.is_empty():
			return leader_def
	return _def_from_map(content, "cards_by_id", card_id)


static func _ability_name_from_card(cards: Dictionary, instance_id: int, ability_index: int) -> String:
	var raw = cards.get(str(instance_id), {})
	if raw is Dictionary:
		var abilities = (raw as Dictionary).get("abilities", [])
		if abilities is Array and ability_index >= 0 and ability_index < abilities.size():
			var ab = abilities[ability_index]
			if ab is Dictionary and str((ab as Dictionary).get("name", "")) != "":
				return str((ab as Dictionary).get("name", ""))
	return "ability #%d" % ability_index


static func _combat_lines(pending: Dictionary, cards: Dictionary, lines: Array[String]) -> void:
	var step := str(pending.get("step", ""))
	var attacker_seat := int(pending.get("attacker_seat", -1))
	lines.append("Combat step: %s (attacker P%d)" % [step, attacker_seat])
	var decls = pending.get("declarations", [])
	var blockers = pending.get("blockers", [])
	if decls is Array:
		for d_raw in decls:
			if not (d_raw is Dictionary):
				continue
			var d: Dictionary = d_raw
			var aid := int(d.get("instance_id", -1))
			var target := int(d.get("target_seat", -1))
			var bnames: Array[String] = []
			if blockers is Array:
				for b_raw in blockers:
					if not (b_raw is Dictionary):
						continue
					var b: Dictionary = b_raw
					if int(b.get("attacker_instance_id", -1)) == aid:
						bnames.append(UiActionView.card_name(cards, int(b.get("blocker_instance_id", -1))))
			var line := "%s -> P%d" % [UiActionView.card_name(cards, aid), target]
			if bnames.is_empty():
				line += " (unblocked)"
			else:
				line += " (blocked by %s)" % ", ".join(bnames)
			lines.append(line)
	var pd = pending.get("pending_defenders", [])
	if pd is Array and not pd.is_empty():
		var seats: Array[String] = []
		for s in pd:
			seats.append("P%d" % int(s))
		lines.append("Defenders to act: " + ", ".join(seats))
