extends Control
## Minimal playable GUI (M6.A first pass).
## UI only: all rules go through GameEngine + LegalActions.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const RngScript = preload("res://src/core/rng.gd")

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
var _p1_option: OptionButton
var _p2_option: OptionButton
var _seed_edit: LineEdit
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

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main.add_child(body)

	_state_box = VBoxContainer.new()
	_state_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state_box.size_flags_stretch_ratio = 1.1
	_state_box.add_theme_constant_override("separation", 6)
	body.add_child(_mk_panel("Match State", _state_box))

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.2
	mid.add_theme_constant_override("separation", 6)
	body.add_child(_mk_panel("Log", mid))
	_log = RichTextLabel.new()
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_color_override("default_color", Color(0.78, 0.8, 0.84, 1))
	mid.add_child(_log)

	_actions_box = VBoxContainer.new()
	_actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions_box.size_flags_stretch_ratio = 1.0
	_actions_box.add_theme_constant_override("separation", 4)
	var action_panel := _mk_panel("Legal Actions (You)", _actions_box)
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


func _new_match() -> void:
	var p1: String = str(_factions[_p1_option.get_selected_id()])
	var p2: String = str(_factions[_p2_option.get_selected_id()])
	var seed: int = int(_seed_edit.text) if _seed_edit.text.is_valid_int() else 1
	var deck1 = _load_json("res://data/decks/%s_starter.json" % p1)
	var deck2 = _load_json("res://data/decks/%s_starter.json" % p2)
	var defs = _load_json("res://data/generations/gen-01/cards/cards.json")
	if not (deck1 is Dictionary) or not (deck2 is Dictionary) or not (defs is Array):
		_status.text = "Failed to load content."
		return
	var by_id := {}
	for d in defs:
		by_id[str(d.get("id", ""))] = d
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
		var winner = str(_engine.state.winner_seat)
		if _engine.state.is_draw:
			_status.text = "Game over: DRAW (turn %d)" % _engine.state.turn_number
		else:
			_status.text = "Game over: winner seat %s (turn %d)" % [winner, _engine.state.turn_number]
	else:
		_status.text = (
			"Turn %d | Phase %s | Active seat %d | Actions %d"
			% [
				_engine.state.turn_number,
				_phase_name(int(_engine.state.phase)),
				_engine.state.active_seat,
				_actions_taken
			]
		)


func _render_state() -> void:
	for c in _state_box.get_children():
		c.queue_free()
	if _engine == null:
		return
	for p in _engine.state.players:
		var seat := int(p.get("seat", -1))
		var zones: Dictionary = p.get("zones", {})
		var hdr := Label.new()
		hdr.text = (
			"P%d %s (%s)  Life:%d"
			% [seat, str(p.get("name", "")), str(p.get("primary_faction", "")), int(p.get("life", 0))]
		)
		hdr.add_theme_color_override("font_color", Color(0.9, 0.9, 0.92, 1))
		_state_box.add_child(hdr)
		var stats := Label.new()
		stats.text = (
			"  hand:%d  battlefield:%d  deck:%d  discard:%d  ops:%d  proc:%d"
			% [
				(zones.get("hand", []) as Array).size(),
				(zones.get("battlefield", []) as Array).size(),
				(zones.get("deck", []) as Array).size(),
				(zones.get("discard_pile", []) as Array).size(),
				(zones.get("operation_zone", []) as Array).size(),
				(zones.get("processing_zone", []) as Array).size(),
			]
		)
		stats.add_theme_color_override("font_color", Color(0.72, 0.75, 0.8, 1))
		_state_box.add_child(stats)
		var bf := Label.new()
		bf.text = "  BF: " + _zone_summary(zones.get("battlefield", []))
		bf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bf.add_theme_color_override("font_color", Color(0.68, 0.78, 0.72, 1))
		_state_box.add_child(bf)
		var hand := Label.new()
		if seat == _human_seat:
			hand.text = "  Hand: " + _zone_summary(zones.get("hand", []))
		else:
			hand.text = "  Hand: (hidden)"
		hand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hand.add_theme_color_override("font_color", Color(0.72, 0.74, 0.82, 1))
		_state_box.add_child(hand)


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
	if _engine == null or _engine.state.game_over:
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
	# group by type for usability; show all buttons
	var shown := 0
	for action in legal:
		if shown >= 60:
			var more := Label.new()
			more.text = "... (%d more actions)" % (legal.size() - shown)
			_actions_box.add_child(more)
			break
		var a: Dictionary = action
		var btn := Button.new()
		btn.text = _action_label(a)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_on_action_pressed.bind(a))
		_actions_box.add_child(btn)
		shown += 1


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
	_log_append("P%d: %s" % [int(a.get("actor", -1)), _action_label(a)])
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
		parts.append(cname)
	if payload.has("resource_faction"):
		parts.append("->%s" % str(payload.get("resource_faction", "")))
	if payload.has("targets"):
		parts.append("targets=%s" % str(payload.get("targets", [])))
	if payload.has("operation_instance_id"):
		parts.append("op#%s" % str(payload.get("operation_instance_id", "")))
	return " ".join(parts)


func _phase_name(phase: int) -> String:
	var names := {0: "SETUP", 1: "START", 2: "DRAW", 3: "DEVELOPMENT", 4: "COMBAT", 5: "END", 6: "GAME_OVER"}
	return str(names.get(phase, str(phase)))


func _log_append(text: String) -> void:
	_log.append_text(text + "\n")


func _load_json(path: String) -> Variant:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text = f.get_as_text()
	f.close()
	return JSON.parse_string(text)
