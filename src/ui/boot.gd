extends Control
## Minimal playable GUI (M6.A first pass).
## UI only: all rules go through GameEngine + LegalActions.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const RngScript = preload("res://src/core/rng.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")

var _engine
var _picker
var _human_seat := 0
var _max_actions := 10000
var _actions_taken := 0
var _busy := false

var _status: Label
var _log: RichTextLabel
var _actions_box: VBoxContainer
var _state_box: VBoxContainer
var _detail_label: RichTextLabel
var _p1_option: OptionButton
var _p2_option: OptionButton
var _seed_edit: LineEdit
var _selected_instance_id := -1
var _filter_to_selected := true
var _attack_selection := {}  # instance_id(str) -> target_seat(int)
var _block_selection := {}  # blocker_instance_id(str) -> attacker_instance_id(int)
var _card_defs_by_id := {}
var _factions := ["industry", "military", "commerce", "government", "underworld"]


func _ready() -> void:
	_build_ui()
	_new_match()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.06, 0.075, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	for m in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		root.add_theme_constant_override(m, 16)
	add_child(root)

	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 10)
	root.add_child(main)

	var title := Label.new()
	title.text = "IRON CHARTER  |  First Playable Version"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.93, 0.77, 0.43, 1))
	main.add_child(title)

	_status = Label.new()
	_status.text = "Ready."
	_status.add_theme_color_override("font_color", Color(0.8, 0.82, 0.86, 1))
	main.add_child(_status)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	main.add_child(controls)
	controls.add_child(_mk_label("P1 (You):"))
	_p1_option = _mk_faction_option("industry")
	controls.add_child(_p1_option)
	controls.add_child(_mk_label("P2 (AI):"))
	_p2_option = _mk_faction_option("military")
	controls.add_child(_p2_option)
	controls.add_child(_mk_label("Seed:"))
	_seed_edit = LineEdit.new()
	_seed_edit.text = "1"
	_seed_edit.custom_minimum_size = Vector2(80, 0)
	controls.add_child(_seed_edit)
	var new_btn := Button.new()
	new_btn.text = "New Match"
	new_btn.pressed.connect(_new_match)
	controls.add_child(new_btn)
	var next_btn := Button.new()
	next_btn.text = "Next Seed"
	next_btn.pressed.connect(_next_seed_match)
	controls.add_child(next_btn)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.4
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)

	var state_scroll := ScrollContainer.new()
	state_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	state_scroll.size_flags_stretch_ratio = 1.2
	_state_box = VBoxContainer.new()
	_state_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state_box.add_theme_constant_override("separation", 6)
	state_scroll.add_child(_state_box)
	left.add_child(_mk_panel("Board / Match State", state_scroll))

	_detail_label = RichTextLabel.new()
	_detail_label.bbcode_enabled = false
	_detail_label.fit_content = true
	_detail_label.custom_minimum_size = Vector2(0, 90)
	_detail_label.size_flags_vertical = Control.SIZE_FILL
	_detail_label.add_theme_color_override("default_color", Color(0.82, 0.83, 0.86, 1))
	left.add_child(_mk_panel("Card Detail", _detail_label))

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.0
	mid.add_theme_constant_override("separation", 6)
	body.add_child(_mk_panel("Log", mid))
	_log = RichTextLabel.new()
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_color_override("default_color", Color(0.78, 0.8, 0.84, 1))
	mid.add_child(_log)

	var actions_col := VBoxContainer.new()
	actions_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions_col.add_theme_constant_override("separation", 4)
	var filter_cb := CheckBox.new()
	filter_cb.text = "Filter actions to selected card"
	filter_cb.button_pressed = _filter_to_selected
	filter_cb.toggled.connect(_on_filter_toggled)
	actions_col.add_child(filter_cb)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_actions_box = VBoxContainer.new()
	_actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_actions_box)
	actions_col.add_child(scroll)
	var action_panel := _mk_panel("Legal Actions (You)", actions_col)
	action_panel.size_flags_stretch_ratio = 1.0
	body.add_child(action_panel)


func _mk_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0.75, 0.77, 0.8, 1))
	return l


func _mk_faction_option(default_faction: String) -> OptionButton:
	var ob := OptionButton.new()
	for i in range(_factions.size()):
		ob.add_item(_factions[i].capitalize(), i)
		if _factions[i] == default_faction:
			ob.select(i)
	return ob


func _mk_panel(title: String, content: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.1, 0.13, 1)
	style.border_color = Color(0.25, 0.27, 0.31, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_color_override("font_color", Color(0.93, 0.77, 0.43, 1))
	lbl.add_theme_font_size_override("font_size", 16)
	v.add_child(lbl)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(content)
	return panel


func _next_seed_match() -> void:
	var seed := int(_seed_edit.text) if _seed_edit.text.is_valid_int() else 1
	_seed_edit.text = str(seed + 1)
	_new_match()


func _new_match() -> void:
	var p1: String = str(_factions[_p1_option.get_selected_id()])
	var p2: String = str(_factions[_p2_option.get_selected_id()])
	var seed: int = int(_seed_edit.text) if _seed_edit.text.is_valid_int() else 1
	var deck1 = _load_json("res://data/decks/%s_starter.json" % p1)
	var deck2 = _load_json("res://data/decks/%s_starter.json" % p2)
	var defs = _load_json("res://data/generations/gen-01/cards/cards.json")
	var leaders = _load_json("res://data/generations/gen-01/leaders.json")
	var doctrines = _load_json("res://data/generations/gen-01/doctrines.json")
	if not (deck1 is Dictionary) or not (deck2 is Dictionary) or not (defs is Array):
		_status.text = "Failed to load content."
		return
	var by_id := {}
	for d in defs:
		by_id[str(d.get("id", ""))] = d
	if leaders is Array:
		for d in leaders:
			by_id[str(d.get("id", ""))] = d
	if doctrines is Array:
		for d in doctrines:
			by_id[str(d.get("id", ""))] = d
	_card_defs_by_id = by_id
	var rt1 = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck1, by_id)
	var rt2 = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck2, by_id)
	var config = {
		"match_id": "gui_%d" % seed,
		"seed": seed,
		"players":
		[
			{"name": "You", "primary_faction": p1, "deck_config": rt1},
			{"name": "AI", "primary_faction": p2, "deck_config": rt2},
		],
	}
	_engine = GameEngineScript.create_match(config)
	_picker = RngScript.new(seed ^ 0xA5A5A5A5)
	_actions_taken = 0
	_busy = false
	_selected_instance_id = -1
	_attack_selection = {}
	_block_selection = {}
	_log.clear()
	_log_append("New match: %s vs %s (seed %d)" % [p1, p2, seed])
	_refresh_ui()
	_maybe_take_turn()


func _refresh_ui() -> void:
	_render_state()
	_render_actions()
	_update_status()


func _update_status() -> void:
	if _engine == null:
		_status.text = "No match."
		return
	if _engine.state.game_over:
		var over := UiPresenter.game_over_text(
			_engine.state.is_draw, int(_engine.state.winner_seat), _human_seat, _engine.state.turn_number
		)
		_status.text = str(over.get("text", "Game over"))
		_status.add_theme_color_override("font_color", over.get("color", Color(0.95, 0.85, 0.45, 1)))
		return
	var prompt := UiPresenter.prompt_text(_engine)
	var actor := int(_engine.state.active_seat)
	var is_you := actor == _human_seat
	var turn_owner := "YOUR TURN" if is_you else "AI TURN (P%d)" % actor
	_status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.7, 1) if is_you else Color(0.95, 0.75, 0.55, 1))
	_status.text = (
		"%s | Turn %d | %s | Active P%d | Actions %d%s"
		% [
			turn_owner,
			_engine.state.turn_number,
			UiPresenter.phase_name(int(_engine.state.phase)),
			actor,
			_actions_taken,
			(" | " + prompt) if prompt != "" else "",
		]
	)


func _render_state() -> void:
	for c in _state_box.get_children():
		c.queue_free()
	if _engine == null:
		return
	if _engine.state.game_over:
		var over := UiPresenter.game_over_short(_engine.state.is_draw, int(_engine.state.winner_seat), _human_seat)
		var banner := Label.new()
		banner.text = str(over.get("text", "GAME OVER"))
		banner.add_theme_color_override("font_color", over.get("color", Color(0.95, 0.85, 0.45, 1)))
		banner.add_theme_font_size_override("font_size", 20)
		_state_box.add_child(banner)
	# Show opponent then player for board feel.
	var seats := [_human_seat ^ 1, _human_seat]
	for seat in seats:
		if seat < 0 or seat >= _engine.state.players.size():
			continue
		var p: Dictionary = _engine.state.get_player(seat)
		_render_player_board(p)
	var pending: Dictionary = _engine.state.pending_decision
	if not pending.is_empty():
		_render_pending_summary(pending)
	_update_detail()


func _render_pending_summary(pending: Dictionary) -> void:
	var hdr := Label.new()
	var ptype := str(pending.get("type", ""))
	var step := str(pending.get("step", ""))
	hdr.text = "Pending: %s / %s" % [ptype, step]
	hdr.add_theme_color_override("font_color", Color(0.95, 0.6, 0.45, 1))
	_state_box.add_child(hdr)
	if ptype != "combat":
		var raw := Label.new()
		raw.text = str(pending)
		raw.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		raw.add_theme_color_override("font_color", Color(0.8, 0.75, 0.7, 1))
		_state_box.add_child(raw)
		return
	var decls: Array = pending.get("declarations", [])
	var blockers: Array = pending.get("blockers", [])
	var lines: Array[String] = []
	for d in decls:
		if not (d is Dictionary):
			continue
		var aid := int((d as Dictionary).get("instance_id", -1))
		var target := int((d as Dictionary).get("target_seat", -1))
		var ac: Dictionary = _engine.state.card_instances.get(str(aid), {})
		var aname := str(ac.get("name", "#" + str(aid)))
		var bnames: Array[String] = []
		for b in blockers:
			if not (b is Dictionary):
				continue
			if int((b as Dictionary).get("attacker_instance_id", -1)) != aid:
				continue
			var bid := int((b as Dictionary).get("blocker_instance_id", -1))
			var bc: Dictionary = _engine.state.card_instances.get(str(bid), {})
			bnames.append(str(bc.get("name", "#" + str(bid))))
		var line := "%s -> P%d" % [aname, target]
		if not bnames.is_empty():
			line += " (blocked by %s)" % ", ".join(bnames)
		else:
			line += " (unblocked)"
		lines.append(line)
	var body := Label.new()
	body.text = "Combat:\n" + "\n".join(lines) if not lines.is_empty() else "Combat: (no declarations)"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", Color(0.95, 0.78, 0.62, 1))
	_state_box.add_child(body)


func _render_player_board(p: Dictionary) -> void:
	var seat := int(p.get("seat", -1))
	var zones: Dictionary = p.get("zones", {})
	var hdr := Label.new()
	hdr.text = (
		"P%d %s (%s)  Life:%d"
		% [seat, str(p.get("name", "")), str(p.get("primary_faction", "")), int(p.get("life", 0))]
	)
	var fac_col := UiPresenter.faction_color(str(p.get("primary_faction", "")))
	var hdr_col := fac_col.lightened(0.25) if seat == _human_seat else fac_col.lightened(0.05)
	hdr.add_theme_color_override("font_color", hdr_col)
	_state_box.add_child(hdr)
	var stats := Label.new()
	stats.text = (
		"Res: %s | deck:%d discard:%d ops:%d proc:%d"
		% [
			_resource_summary(p),
			(zones.get("deck", []) as Array).size(),
			(zones.get("discard_pile", []) as Array).size(),
			(zones.get("operation_zone", []) as Array).size(),
			(zones.get("processing_zone", []) as Array).size(),
		]
	)
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_theme_color_override("font_color", Color(0.72, 0.75, 0.8, 1))
	_state_box.add_child(stats)
	_state_box.add_child(_mk_zone_row("Battlefield", zones.get("battlefield", []), true))
	var show_hand := seat == _human_seat
	_state_box.add_child(_mk_zone_row("Hand", zones.get("hand", []), show_hand))
	var sep := HSeparator.new()
	_state_box.add_child(sep)


func _mk_zone_row(label: String, ids: Array, reveal: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var lbl := Label.new()
	lbl.text = label + ":"
	lbl.add_theme_color_override("font_color", Color(0.75, 0.77, 0.8, 1))
	box.add_child(lbl)
	if ids.is_empty():
		var empty := Label.new()
		empty.text = "  (empty)"
		empty.add_theme_color_override("font_color", Color(0.55, 0.57, 0.6, 1))
		box.add_child(empty)
		return box
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	box.add_child(flow)
	for iid in ids:
		if reveal:
			flow.add_child(_mk_card_button(int(iid)))
		else:
			var hidden := Label.new()
			hidden.text = "[Hidden card]"
			hidden.add_theme_color_override("font_color", Color(0.55, 0.57, 0.6, 1))
			flow.add_child(hidden)
	return box


func _mk_card_button(instance_id: int) -> Button:
	var card: Dictionary = _engine.state.card_instances.get(str(instance_id), {})
	var btn := Button.new()
	var cname := str(card.get("name", str(card.get("card_id", "#" + str(instance_id)))))
	var kind := str(card.get("kind", ""))
	var power := str(card.get("power", ""))
	var tough := str(card.get("toughness", ""))
	var stats := ""
	if kind == "unit" or kind == "leader":
		stats = " %s/%s" % [power, tough]
	var markers := ""
	if bool(card.get("summoning_sick", false)):
		markers += " SS"
	if bool(card.get("committed", false)):
		markers += " T"
	if int(card.get("damage", 0)) > 0:
		markers += " dmg:%d" % int(card.get("damage", 0))
	btn.text = "%s\n[%s%s]%s" % [cname, kind, stats, markers]
	btn.custom_minimum_size = Vector2(150, 56)
	btn.tooltip_text = cname
	var fac := UiPresenter.card_primary_faction(card)
	var col := UiPresenter.faction_color(fac)
	btn.add_theme_color_override("font_color", col)
	if instance_id == _selected_instance_id:
		btn.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
		btn.add_theme_constant_override("outline_size", 2)
	btn.pressed.connect(_on_card_selected.bind(instance_id))
	return btn


func _on_filter_toggled(pressed: bool) -> void:
	_filter_to_selected = pressed
	_render_actions()


func _on_card_selected(instance_id: int) -> void:
	_selected_instance_id = instance_id
	_update_detail()
	_render_actions()


func _update_detail() -> void:
	if _detail_label == null:
		return
	if _engine == null or _selected_instance_id < 0:
		_detail_label.text = "Click a card to inspect it."
		return
	var card: Dictionary = _engine.state.card_instances.get(str(_selected_instance_id), {})
	if card.is_empty():
		_detail_label.text = "No card selected."
		return
	var lines: Array[String] = []
	lines.append(str(card.get("name", "")))
	lines.append("Type: %s  Factions: %s" % [str(card.get("kind", "")), str(card.get("factions", []))])
	lines.append("Cost: %s" % UiPresenter.cost_summary(card.get("cost", {})))
	if str(card.get("kind", "")) in ["unit", "leader"]:
		lines.append(
			(
				"P/T: %s/%s  Damage: %d"
				% [str(card.get("power", "")), str(card.get("toughness", "")), int(card.get("damage", 0))]
			)
		)
	(
		lines
		. append(
			(
				"Zone: %s  Ready:%s  Committed:%s  SS:%s"
				% [
					str(card.get("zone", "")),
					str(card.get("ready", false)),
					str(card.get("committed", false)),
					str(card.get("summoning_sick", false)),
				]
			)
		)
	)
	lines.append("ID: %s  Card: %s" % [str(card.get("instance_id", "")), str(card.get("card_id", ""))])
	var defn: Dictionary = _card_defs_by_id.get(str(card.get("card_id", "")), {})
	if not defn.is_empty():
		var rules := str(defn.get("rules_text", ""))
		if rules != "":
			lines.append("Text: %s" % rules)
		var abilities = defn.get("abilities", [])
		if abilities is Array and not abilities.is_empty():
			var names: Array[String] = []
			for ab in abilities:
				if ab is Dictionary:
					var n := str((ab as Dictionary).get("name", ""))
					var k := str((ab as Dictionary).get("kind", ""))
					if n != "":
						names.append("%s (%s)" % [n, k] if k != "" else n)
			if not names.is_empty():
				lines.append("Abilities: %s" % ", ".join(names))
	_detail_label.text = "\n".join(lines)


func _resource_summary(player: Dictionary) -> String:
	var resources: Dictionary = player.get("resources", {})
	var parts: Array[String] = []
	for fid in ["industry", "military", "commerce", "government", "underworld"]:
		if not resources.has(fid):
			continue
		var r: Dictionary = resources[fid]
		var cap := int(r.get("capacity", 0))
		var avail := int(r.get("available", 0))
		if cap > 0 or avail > 0:
			parts.append("%s %d/%d" % [fid.substr(0, 3).to_upper(), avail, cap])
	var turn: Dictionary = player.get("turn", {})
	var flags := ""
	if bool(turn.get("has_processed", false)):
		flags += " processed"
	if bool(turn.get("doctrine_activated", false)):
		flags += " doctrine_used"
	var s := ", ".join(parts) if not parts.is_empty() else "(none)"
	return s + flags


func _zone_summary(ids: Array) -> String:
	if ids.is_empty():
		return "(empty)"
	var parts: Array[String] = []
	for iid in ids:
		var card: Dictionary = _engine.state.card_instances.get(str(int(iid)), {})
		if card.is_empty():
			parts.append("#%s" % str(iid))
		else:
			var nm := str(card.get("name", str(card.get("card_id", "?"))))
			var k := str(card.get("kind", ""))
			parts.append("%s(%s)" % [nm, k])
	return ", ".join(parts)


func _render_actions() -> void:
	for c in _actions_box.get_children():
		c.queue_free()
	if _engine == null:
		return
	if _engine.state.game_over:
		var res := UiPresenter.game_over_short(_engine.state.is_draw, int(_engine.state.winner_seat), _human_seat)
		var over := Label.new()
		over.text = "%s. Start a new match." % str(res.get("text", "Game over"))
		over.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		over.add_theme_color_override("font_color", res.get("color", Color(0.95, 0.85, 0.55, 1)))
		_actions_box.add_child(over)
		return
	var legal: Array = LegalActionsScript.list_legal_actions(_engine)
	var actor: int = int(_engine.state.active_seat)
	if not legal.is_empty():
		actor = int((legal[0] as Dictionary).get("actor", _engine.state.active_seat))
	if actor != _human_seat:
		var info := Label.new()
		info.text = "AI is thinking..."
		info.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75, 1))
		_actions_box.add_child(info)
		return
	var actions_to_show: Array = legal
	var declare_actions := CombatUI.legal_declare_attack_actions(legal)
	if not declare_actions.is_empty():
		CombatUI.render_attack_builder(self, declare_actions)
		var without_declares: Array = []
		for action in legal:
			if str((action as Dictionary).get("type", "")) != "declare_attackers":
				without_declares.append(action)
		actions_to_show = without_declares
	var block_actions := CombatUI.legal_assign_block_actions(actions_to_show)
	if not block_actions.is_empty():
		CombatUI.render_block_builder(self, block_actions)
		var without_blocks: Array = []
		for action in actions_to_show:
			if str((action as Dictionary).get("type", "")) != "assign_blockers":
				without_blocks.append(action)
		actions_to_show = without_blocks
	if _filter_to_selected and _selected_instance_id >= 0:
		var matching: Array = []
		for action in actions_to_show:
			if _action_matches_selected(action as Dictionary):
				matching.append(action)
		if not matching.is_empty():
			actions_to_show = matching
			var note := Label.new()
			note.text = (
				"Showing %d actions for selected card (toggle off for all %d)." % [matching.size(), legal.size()]
			)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note.add_theme_color_override("font_color", Color(0.7, 0.85, 0.9, 1))
			_actions_box.add_child(note)
		else:
			var note2 := Label.new()
			note2.text = "No direct actions for selected card; showing all %d." % actions_to_show.size()
			note2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note2.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8, 1))
			_actions_box.add_child(note2)

	var primary: Array = []
	var rest: Array = []
	for action in actions_to_show:
		var a: Dictionary = action
		if UiPresenter.is_primary_action(str(a.get("type", ""))):
			primary.append(a)
		else:
			rest.append(a)
	var shown := 0
	if not primary.is_empty():
		var ph := Label.new()
		ph.text = "[PRIMARY]"
		ph.add_theme_color_override("font_color", Color(0.98, 0.9, 0.55, 1))
		_actions_box.add_child(ph)
		for item in UiPresenter.grouped_actions(primary):
			shown = _render_action_group(item["actions"] as Array, true, shown)
			if shown < 0:
				return

	var groups := {}
	var order := ["combat", "play", "process", "doctrine", "operation", "start", "end", "other"]
	for k in order:
		groups[k] = []
	for action in rest:
		var a: Dictionary = action
		var cat := UiPresenter.action_category(str(a.get("type", "")))
		if not groups.has(cat):
			groups[cat] = []
		(groups[cat] as Array).append(a)
	for cat in order:
		var arr: Array = groups.get(cat, [])
		if arr.is_empty():
			continue
		var hdr := Label.new()
		hdr.text = "[%s]" % cat.to_upper()
		hdr.add_theme_color_override("font_color", Color(0.93, 0.77, 0.43, 1))
		_actions_box.add_child(hdr)
		for item in UiPresenter.grouped_actions(arr):
			shown = _render_action_group(item["actions"] as Array, false, shown)
			if shown < 0:
				return


func _render_action_group(actions: Array, primary: bool, shown: int) -> int:
	if actions.is_empty():
		return shown
	if shown >= 90:
		var more := Label.new()
		more.text = "... (more actions not shown)"
		_actions_box.add_child(more)
		return -1
	if actions.size() == 1:
		_actions_box.add_child(_make_action_button(actions[0] as Dictionary, primary))
		return shown + 1
	# Grouped target choices: show one header + target buttons.
	var hdr := Button.new()
	hdr.text = "▸ " + _group_label(actions)
	hdr.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.disabled = true
	hdr.add_theme_color_override("font_color_disabled", Color(0.85, 0.86, 0.9, 1))
	_actions_box.add_child(hdr)
	for a in actions:
		if shown >= 90:
			var more2 := Label.new()
			more2.text = "... (more choices not shown)"
			_actions_box.add_child(more2)
			return -1
		var btn := Button.new()
		btn.text = "    " + _target_choice_label(a as Dictionary)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.pressed.connect(_on_action_pressed.bind(a))
		_actions_box.add_child(btn)
		shown += 1
	return shown


func _make_action_button(action: Dictionary, primary: bool) -> Button:
	var btn := Button.new()
	var label := _action_label(action)
	if primary:
		label = "★ " + label
		btn.add_theme_color_override("font_color", Color(0.98, 0.9, 0.55, 1))
	btn.text = label
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.pressed.connect(_on_action_pressed.bind(action))
	return btn


func _on_block_toggle(pressed: bool, blocker_id: int) -> void:
	var key := str(blocker_id)
	if pressed:
		if not _block_selection.has(key):
			var legal: Array = LegalActionsScript.list_legal_actions(_engine)
			var target := -1
			for action in legal:
				var a: Dictionary = action
				if str(a.get("type", "")) != "assign_blockers":
					continue
				var assignments = a.get("payload", {}).get("assignments", [])
				if assignments is Array and not assignments.is_empty() and (assignments[0] is Dictionary):
					var e: Dictionary = assignments[0]
					if int(e.get("blocker_instance_id", -1)) == blocker_id:
						target = int(e.get("attacker_instance_id", -1))
						break
			if target >= 0:
				_block_selection[key] = target
	else:
		_block_selection.erase(key)
	_render_actions()


func _on_block_target_selected(index: int, blocker_id: int, opt: OptionButton) -> void:
	var key := str(blocker_id)
	if _block_selection.has(key):
		_block_selection[key] = int(opt.get_item_id(index))
		_render_actions()


func _submit_declared_blocks() -> void:
	if _engine == null or _block_selection.is_empty():
		return
	var assignments: Array = []
	for key in _block_selection.keys():
		assignments.append({"blocker_instance_id": int(str(key)), "attacker_instance_id": int(_block_selection[key])})
	var action := {
		"actor": _human_seat,
		"type": "assign_blockers",
		"payload": {"assignments": assignments},
	}
	_submit_action(action)


func _clear_block_selection() -> void:
	_block_selection = {}
	_render_actions()


func _on_attack_toggle(pressed: bool, instance_id: int) -> void:
	var key := str(instance_id)
	if pressed:
		if not _attack_selection.has(key):
			# pick first legal target from current legal actions
			var legal: Array = LegalActionsScript.list_legal_actions(_engine)
			var target := -1
			for action in legal:
				var a: Dictionary = action
				if str(a.get("type", "")) != "declare_attackers":
					continue
				var attackers = a.get("payload", {}).get("attackers", [])
				if attackers is Array and not attackers.is_empty() and (attackers[0] is Dictionary):
					var e: Dictionary = attackers[0]
					if int(e.get("instance_id", -1)) == instance_id:
						target = int(e.get("target_seat", -1))
						break
			if target >= 0:
				_attack_selection[key] = target
	else:
		_attack_selection.erase(key)
	_render_actions()


func _on_attack_target_selected(index: int, instance_id: int, opt: OptionButton) -> void:
	var key := str(instance_id)
	if _attack_selection.has(key):
		_attack_selection[key] = int(opt.get_item_id(index))
		_render_actions()


func _submit_declared_attackers() -> void:
	if _engine == null or _attack_selection.is_empty():
		return
	var attackers: Array = []
	for key in _attack_selection.keys():
		attackers.append({"instance_id": int(str(key)), "target_seat": int(_attack_selection[key])})
	var action := {
		"actor": _engine.state.active_seat,
		"type": "declare_attackers",
		"payload": {"attackers": attackers},
	}
	_submit_action(action)


func _clear_attack_selection() -> void:
	_attack_selection = {}
	_render_actions()


func _group_label(actions: Array) -> String:
	if actions.is_empty():
		return ""
	var first: Dictionary = actions[0]
	var t := str(first.get("type", ""))
	var payload: Dictionary = first.get("payload", {})
	var parts := [t]
	if payload.has("instance_id"):
		var iid := int(payload.get("instance_id", -1))
		var card: Dictionary = _engine.state.card_instances.get(str(iid), {})
		var cname := str(card.get("name", str(card.get("card_id", "#" + str(iid)))))
		var cost := UiPresenter.cost_summary(card.get("cost", {}))
		parts.append("%s [%s]" % [cname, cost] if cost != "" else cname)
	if payload.has("operation_instance_id"):
		var oid := int(payload.get("operation_instance_id", -1))
		var oc: Dictionary = _engine.state.card_instances.get(str(oid), {})
		parts.append("op:" + str(oc.get("name", str(oid))))
	if payload.has("payment"):
		var ps := UiPresenter.payment_summary(payload.get("payment", {}))
		if ps != "":
			parts.append("pay:" + ps)
	if t == "declare_attackers":
		var attackers = payload.get("attackers", [])
		if attackers is Array and not attackers.is_empty() and (attackers[0] is Dictionary):
			var aid := int((attackers[0] as Dictionary).get("instance_id", -1))
			var ac: Dictionary = _engine.state.card_instances.get(str(aid), {})
			parts = [t, str(ac.get("name", "attacker"))]
		return "%s (choose target)" % " ".join(parts)
	if t == "assign_blockers":
		var assignments = payload.get("assignments", [])
		if assignments is Array and not assignments.is_empty() and (assignments[0] is Dictionary):
			var bid := int((assignments[0] as Dictionary).get("blocker_instance_id", -1))
			var bc: Dictionary = _engine.state.card_instances.get(str(bid), {})
			parts = [t, str(bc.get("name", "blocker"))]
		return "%s (choose attacker)" % " ".join(parts)
	if payload.has("targets") or t in ["play_directive", "resolve_operation", "activate_doctrine"]:
		return "%s (choose target)" % " ".join(parts)
	return " ".join(parts)


func _target_choice_label(action: Dictionary) -> String:
	var t := str(action.get("type", ""))
	var payload: Dictionary = action.get("payload", {})
	if t == "declare_attackers":
		var attackers = payload.get("attackers", [])
		if attackers is Array and not attackers.is_empty() and (attackers[0] is Dictionary):
			var target_seat := int((attackers[0] as Dictionary).get("target_seat", -1))
			return "Target P%d" % target_seat
	if t == "assign_blockers":
		var assignments = payload.get("assignments", [])
		if assignments is Array and not assignments.is_empty() and (assignments[0] is Dictionary):
			var aid := int((assignments[0] as Dictionary).get("attacker_instance_id", -1))
			var ac: Dictionary = _engine.state.card_instances.get(str(aid), {})
			return "Block %s" % str(ac.get("name", "#" + str(aid)))
	if payload.has("targets"):
		return "Target: " + _targets_summary(payload.get("targets", []))
	return _action_label(action)


func _action_matches_selected(action: Dictionary) -> bool:
	var payload: Dictionary = action.get("payload", {})
	if int(payload.get("instance_id", -999999)) == _selected_instance_id:
		return true
	if int(payload.get("operation_instance_id", -999999)) == _selected_instance_id:
		return true
	var targets = payload.get("targets", null)
	if targets is Array:
		for t in targets:
			if t is Dictionary and int(t.get("instance_id", -999999)) == _selected_instance_id:
				return true
			if t is Dictionary and int(t.get("seat", -999999)) == _selected_instance_id:
				return false
	var attackers = payload.get("attackers", null)
	if attackers is Array:
		for a in attackers:
			if a is Dictionary and int(a.get("instance_id", -999999)) == _selected_instance_id:
				return true
	return false


func _on_action_pressed(action: Dictionary) -> void:
	if _busy or _engine == null or _engine.state.game_over:
		return
	var actor := int(action.get("actor", -1))
	if actor != _human_seat:
		return
	_submit_action(action)


func _submit_action(action: Dictionary) -> void:
	var a = action.duplicate(true)
	a["action_id"] = _engine.state.next_action_id
	var res = _engine.submit_action(a)
	if not res.get("ok", false):
		_log_append("Rejected: %s (%s)" % [str(res.get("error", "")), _action_label(a)])
		_refresh_ui()
		return
	_actions_taken += 1
	_attack_selection = {}
	_block_selection = {}
	_log_append("P%d: %s" % [int(a.get("actor", -1)), _action_label(a)])
	if _engine.state.game_over:
		var result := UiPresenter.game_over_short(_engine.state.is_draw, int(_engine.state.winner_seat), _human_seat)
		_log_append(str(result.get("text", "GAME OVER")))
	_refresh_ui()
	_maybe_take_turn()


func _maybe_take_turn() -> void:
	if _engine == null or _engine.state.game_over or _busy:
		return
	var legal: Array = LegalActionsScript.list_legal_actions(_engine)
	if legal.is_empty():
		_log_append("No legal actions.")
		_refresh_ui()
		return
	var actor: int = int((legal[0] as Dictionary).get("actor", _engine.state.active_seat))
	if actor == _human_seat:
		return
	_busy = true
	await get_tree().create_timer(0.15).timeout
	_busy = false
	if _engine == null or _engine.state.game_over:
		return
	# AI pick
	legal = LegalActionsScript.list_legal_actions(_engine)
	if legal.is_empty():
		return
	var filtered: Array = []
	for a in legal:
		if str((a as Dictionary).get("type", "")) != "concede":
			filtered.append(a)
	if not filtered.is_empty():
		legal = filtered
	var idx := 0
	if legal.size() > 1:
		idx = _picker.next_int(0, legal.size() - 1)
	_submit_action(legal[idx])


func _action_label(action: Dictionary) -> String:
	var t := str(action.get("type", ""))
	var payload: Dictionary = action.get("payload", {})
	var parts := [t]
	if payload.has("instance_id"):
		var iid := int(payload.get("instance_id", -1))
		var card: Dictionary = _engine.state.card_instances.get(str(iid), {})
		var cname := str(card.get("name", str(card.get("card_id", "#" + str(iid)))))
		var cost := UiPresenter.cost_summary(card.get("cost", {}))
		if cost != "":
			parts.append("%s [%s]" % [cname, cost])
		else:
			parts.append(cname)
	if payload.has("resource_faction"):
		parts.append("->%s" % str(payload.get("resource_faction", "")))
	if payload.has("operation_instance_id"):
		var oid := int(payload.get("operation_instance_id", -1))
		var oc: Dictionary = _engine.state.card_instances.get(str(oid), {})
		parts.append("op:" + str(oc.get("name", str(oid))))
	if payload.has("targets"):
		parts.append("targets=" + _targets_summary(payload.get("targets", [])))
	if payload.has("attackers"):
		parts.append("atk=" + str(payload.get("attackers", [])))
	if payload.has("payment"):
		var ps := UiPresenter.payment_summary(payload.get("payment", {}))
		if ps != "":
			parts.append("pay:" + ps)
	return " ".join(parts)


func _targets_summary(targets) -> String:
	if not (targets is Array):
		return str(targets)
	var parts: Array[String] = []
	for t in targets:
		if not (t is Dictionary):
			parts.append(str(t))
			continue
		if t.has("seat"):
			parts.append("P%d" % int(t.get("seat", -1)))
		elif t.has("instance_id"):
			var iid := int(t.get("instance_id", -1))
			var card: Dictionary = _engine.state.card_instances.get(str(iid), {})
			parts.append(str(card.get("name", "#" + str(iid))))
		else:
			parts.append(str(t))
	return "[" + ", ".join(parts) + "]"


func _log_append(text: String) -> void:
	_log.append_text(text + "\n")


func _load_json(path: String) -> Variant:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text = f.get_as_text()
	f.close()
	return JSON.parse_string(text)
