extends Control
## Playtesting GUI (M3). UI only: rules live in GameEngine + LegalActions + PlayerView.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const RngScript = preload("res://src/core/rng.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiController = preload("res://src/ui/controller.gd")

var _engine
var _picker
var _content: Dictionary = {}
var _content_ok := false
var _human_seat := 0
var _ai_seat := 1
var _view: Dictionary = {}
var _view_cards: Dictionary = {}
var _match_generation := 0
var _actions_taken := 0
var _busy := false

var _status: Label
var _log: RichTextLabel
var _actions_box: VBoxContainer
var _state_box: VBoxContainer
var _detail_label: RichTextLabel
var _setup_error_label: Label
var _p1_faction_option: OptionButton
var _p2_faction_option: OptionButton
var _p1_leader_option: OptionButton
var _p2_leader_option: OptionButton
var _p1_doctrine_option: OptionButton
var _p2_doctrine_option: OptionButton
var _seed_edit: LineEdit
var _selected_instance_id := -1
var _selected_doctrine_seat := -1
var _filter_to_selected := true
var _attack_selection := {}  # instance_id(str) -> target_seat(int)
var _block_selection := {}  # blocker_instance_id(str) -> attacker_instance_id(int)


func _ready() -> void:
	_build_ui()
	_init_content()
	_refresh_setup_choices()
	_new_match()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.06, 0.075, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	for m in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		root.add_theme_constant_override(m, 12)
	add_child(root)

	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 8)
	root.add_child(main)

	var title := Label.new()
	title.text = "IRON CHARTER  |  M3 Playtest"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.93, 0.77, 0.43, 1))
	main.add_child(title)

	_status = Label.new()
	_status.text = "Ready."
	_status.add_theme_color_override("font_color", Color(0.8, 0.82, 0.86, 1))
	main.add_child(_status)

	var setup_col := VBoxContainer.new()
	setup_col.add_theme_constant_override("separation", 4)
	main.add_child(setup_col)

	var p1_row := HBoxContainer.new()
	p1_row.add_theme_constant_override("separation", 8)
	setup_col.add_child(p1_row)
	p1_row.add_child(_mk_label("P1 (You):"))
	_p1_faction_option = _mk_option(130)
	p1_row.add_child(_p1_faction_option)
	p1_row.add_child(_mk_label("Leader:"))
	_p1_leader_option = _mk_option(160)
	p1_row.add_child(_p1_leader_option)
	p1_row.add_child(_mk_label("Doctrine:"))
	_p1_doctrine_option = _mk_option(160)
	p1_row.add_child(_p1_doctrine_option)

	var p2_row := HBoxContainer.new()
	p2_row.add_theme_constant_override("separation", 8)
	setup_col.add_child(p2_row)
	p2_row.add_child(_mk_label("P2 (CPU):"))
	_p2_faction_option = _mk_option(130)
	p2_row.add_child(_p2_faction_option)
	p2_row.add_child(_mk_label("Leader:"))
	_p2_leader_option = _mk_option(160)
	p2_row.add_child(_p2_leader_option)
	p2_row.add_child(_mk_label("Doctrine:"))
	_p2_doctrine_option = _mk_option(160)
	p2_row.add_child(_p2_doctrine_option)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	setup_col.add_child(controls)
	controls.add_child(_mk_label("Seed:"))
	_seed_edit = LineEdit.new()
	_seed_edit.text = "1"
	_seed_edit.custom_minimum_size = Vector2(90, 0)
	controls.add_child(_seed_edit)
	var new_btn := Button.new()
	new_btn.text = "New Match"
	new_btn.pressed.connect(_new_match)
	controls.add_child(new_btn)
	var next_btn := Button.new()
	next_btn.text = "Next Seed"
	next_btn.pressed.connect(_next_seed_match)
	controls.add_child(next_btn)

	_setup_error_label = Label.new()
	_setup_error_label.text = ""
	_setup_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_setup_error_label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5, 1))
	setup_col.add_child(_setup_error_label)

	_p1_faction_option.item_selected.connect(_on_faction_changed.bind(0))
	_p2_faction_option.item_selected.connect(_on_faction_changed.bind(1))

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.5
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)

	var state_scroll := ScrollContainer.new()
	state_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	state_scroll.size_flags_stretch_ratio = 1.2
	_state_box = VBoxContainer.new()
	_state_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state_box.add_theme_constant_override("separation", 4)
	state_scroll.add_child(_state_box)
	left.add_child(_mk_panel("Board / Match State", state_scroll))

	_detail_label = RichTextLabel.new()
	_detail_label.bbcode_enabled = false
	_detail_label.fit_content = true
	_detail_label.custom_minimum_size = Vector2(0, 120)
	_detail_label.size_flags_vertical = Control.SIZE_FILL
	_detail_label.add_theme_color_override("default_color", Color(0.82, 0.83, 0.86, 1))
	left.add_child(_mk_panel("Card / Leader / Doctrine Detail", _detail_label))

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
	filter_cb.text = "Filter actions to selected item"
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
	body.add_child(_mk_panel("Legal Actions (You)", actions_col))


func _mk_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0.75, 0.77, 0.8, 1))
	return l


func _mk_info_label(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	return l


func _mk_option(width: float) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(width, 0)
	ob.clip_text = true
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


func _init_content() -> void:
	_content = UiSetupView.load_content()
	_content_ok = bool(_content.get("ok", false))
	if not _content_ok:
		_set_setup_error("Failed to load content: %s" % str(_content.get("error", "UNKNOWN")))
		_status.text = "Content failed to load."


func _set_setup_error(text: String) -> void:
	if _setup_error_label != null:
		_setup_error_label.text = text


func _refresh_setup_choices() -> void:
	_populate_faction_option(_p1_faction_option, "industry")
	_populate_faction_option(_p2_faction_option, "military")
	_refresh_side_choices(0)
	_refresh_side_choices(1)


func _populate_faction_option(opt: OptionButton, default_faction: String) -> void:
	opt.clear()
	for i in range(UiSetupView.FACTIONS.size()):
		var faction := UiSetupView.FACTIONS[i]
		opt.add_item(faction.capitalize(), i)
		if faction == default_faction:
			opt.select(i)


func _on_faction_changed(_index: int, side: int) -> void:
	_refresh_side_choices(side)


func _refresh_side_choices(side: int) -> void:
	if not _content_ok:
		return
	var faction := _selected_faction(side)
	var leaders: Array = UiSetupView.definitions_for_faction(_content.get("leaders", []), faction)
	var doctrines: Array = UiSetupView.definitions_for_faction(_content.get("doctrines", []), faction)
	var defaults := UiSetupView.starter_defaults(faction)
	var leader_opt := _p1_leader_option if side == 0 else _p2_leader_option
	var doctrine_opt := _p1_doctrine_option if side == 0 else _p2_doctrine_option
	_populate_choice_option(leader_opt, leaders, str(defaults.get("leader", "")))
	_populate_choice_option(doctrine_opt, doctrines, str(defaults.get("doctrine", "")))


func _populate_choice_option(opt: OptionButton, items: Array, preferred_id: String) -> void:
	opt.clear()
	var labels := UiSetupView.option_labels(items)
	for i in range(labels.size()):
		opt.add_item(labels[i], i)
	var chosen := UiSetupView.default_selection(items, preferred_id)
	for i in range(items.size()):
		if items[i] is Dictionary and str((items[i] as Dictionary).get("id", "")) == chosen:
			opt.select(i)
			return
	if not items.is_empty():
		opt.select(0)


func _selected_faction(side: int) -> String:
	var opt := _p1_faction_option if side == 0 else _p2_faction_option
	var idx := int(opt.get_selected_id())
	if idx < 0 or idx >= UiSetupView.FACTIONS.size():
		return UiSetupView.FACTIONS[0]
	return UiSetupView.FACTIONS[idx]


func _selected_choice_id(opt: OptionButton, items: Array) -> String:
	var idx := opt.selected
	if idx < 0 or idx >= items.size() or not (items[idx] is Dictionary):
		return ""
	return str((items[idx] as Dictionary).get("id", ""))


func _next_seed_match() -> void:
	var seed := int(_seed_edit.text) if _seed_edit.text.is_valid_int() else 1
	_seed_edit.text = str(seed + 1)
	_new_match()


func _new_match() -> void:
	_set_setup_error("")
	if not _content_ok:
		_set_setup_error("Cannot start match: content failed to load.")
		_status.text = "Content failed to load."
		return
	var seed := int(_seed_edit.text) if _seed_edit.text.is_valid_int() else 1
	var p1_faction := _selected_faction(0)
	var p2_faction := _selected_faction(1)
	var leaders: Array = _content.get("leaders", [])
	var doctrines: Array = _content.get("doctrines", [])
	var p1_leaders := UiSetupView.definitions_for_faction(leaders, p1_faction)
	var p1_doctrines := UiSetupView.definitions_for_faction(doctrines, p1_faction)
	var p2_leaders := UiSetupView.definitions_for_faction(leaders, p2_faction)
	var p2_doctrines := UiSetupView.definitions_for_faction(doctrines, p2_faction)
	var p1_leader := _selected_choice_id(_p1_leader_option, p1_leaders)
	var p1_doctrine := _selected_choice_id(_p1_doctrine_option, p1_doctrines)
	var p2_leader := _selected_choice_id(_p2_leader_option, p2_leaders)
	var p2_doctrine := _selected_choice_id(_p2_doctrine_option, p2_doctrines)
	var p1 := UiSetupView.seat_entry_for_selection(_content, "You", p1_faction, p1_leader, p1_doctrine)
	var p2 := UiSetupView.seat_entry_for_selection(_content, "AI", p2_faction, p2_leader, p2_doctrine)
	var built := UiSetupView.build_match_config(p1, p2, _content, seed)
	if not built.get("ok", false):
		_set_setup_error(UiSetupView.error_text(built))
		_refresh_ui()
		return
	_engine = GameEngineScript.create_match(built.get("config", {}))
	_match_generation += 1
	_picker = RngScript.new(seed ^ 0xA5A5A5A5)
	_actions_taken = 0
	_busy = false
	_selected_instance_id = -1
	_selected_doctrine_seat = -1
	_attack_selection = {}
	_block_selection = {}
	_log.clear()
	_log_append("New match: %s vs %s (seed %d)" % [p1_faction, p2_faction, seed])
	_refresh_ui()
	var start_action := {"actor": int(_engine.state.active_seat), "type": "start_match", "payload": {}}
	_submit_action(start_action)


func _refresh_ui() -> void:
	if _engine != null:
		_view = _engine.get_player_view(_human_seat)
		_view_cards = UiBoardView.card_lookup(_view)
	else:
		_view = {}
		_view_cards = {}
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
	var deciding := UiActionView.deciding_seat(_engine.state)
	var is_you := deciding == _human_seat
	var pending_active: bool = not _engine.state.pending_decision.is_empty()
	var turn_owner := ""
	if pending_active:
		turn_owner = "YOUR DECISION" if is_you else "AI DECISION (P%d)" % deciding
	else:
		turn_owner = "YOUR TURN" if is_you else "AI TURN (P%d)" % deciding
	_status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.7, 1) if is_you else Color(0.95, 0.75, 0.55, 1))
	_status.text = (
		"%s | Turn %d | %s | Active P%d | Actions %d%s"
		% [
			turn_owner,
			_engine.state.turn_number,
			UiPresenter.phase_name(int(_engine.state.phase)),
			int(_engine.state.active_seat),
			_actions_taken,
			(" | " + prompt) if prompt != "" else "",
		]
	)


func _render_state() -> void:
	UiBoardView.render_board(self, _view, _human_seat, _content)
	_update_detail()


func _update_detail() -> void:
	if _detail_label == null:
		return
	_detail_label.text = UiBoardView.detail_text(
		_view, _view_cards, _content, _selected_instance_id, _selected_doctrine_seat
	)


func _pending_decision() -> Dictionary:
	var raw = _view.get("pending_decision", {})
	return raw if raw is Dictionary else {}


func _on_filter_toggled(pressed: bool) -> void:
	_filter_to_selected = pressed
	_render_actions()


func _on_card_selected(instance_id: int) -> void:
	_selected_instance_id = instance_id
	_selected_doctrine_seat = -1
	_render_state()
	_render_actions()


func _on_doctrine_selected(seat: int) -> void:
	_selected_instance_id = -1
	_selected_doctrine_seat = seat
	_render_state()
	_render_actions()


func _human_legal_actions() -> Array:
	if _engine == null:
		return []
	return UiActionView.actions_for_actor(LegalActionsScript.list_legal_actions(_engine), _human_seat)


func _render_actions() -> void:
	for c in _actions_box.get_children():
		c.queue_free()
	if _engine == null:
		return
	if _engine.state.game_over:
		var res := UiPresenter.game_over_short(_engine.state.is_draw, int(_engine.state.winner_seat), _human_seat)
		var over := Button.new()
		over.text = "%s. Start a new match." % str(res.get("text", "Game over"))
		over.disabled = true
		over.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_actions_box.add_child(over)
		return
	var deciding := UiActionView.deciding_seat(_engine.state)
	if deciding != _human_seat:
		_actions_box.add_child(_mk_info_label("AI is thinking...", Color(0.75, 0.75, 0.75, 1)))
		return
	var legal: Array = LegalActionsScript.list_legal_actions(_engine)
	var human_legal: Array = UiActionView.actions_for_actor(legal, _human_seat)
	if human_legal.is_empty():
		_actions_box.add_child(_mk_info_label("No legal actions right now.", Color(0.75, 0.75, 0.75, 1)))
		return
	var actions_to_show: Array = human_legal
	var declare_actions := CombatUI.legal_declare_attack_actions(actions_to_show)
	if not declare_actions.is_empty():
		CombatUI.render_attack_builder(self, declare_actions)
		actions_to_show = UiActionView.without_type(actions_to_show, "declare_attackers")
	var block_actions := CombatUI.legal_assign_block_actions(actions_to_show)
	if not block_actions.is_empty():
		CombatUI.render_block_builder(self, block_actions)
		actions_to_show = UiActionView.without_type(actions_to_show, "assign_blockers")
	var has_selection := _selected_instance_id >= 0 or _selected_doctrine_seat >= 0
	if _filter_to_selected and has_selection and _pending_decision().is_empty():
		var matching: Array = []
		for action in actions_to_show:
			if (
				action is Dictionary
				and UiActionView.action_matches_selected(
					action as Dictionary, _selected_instance_id, _selected_doctrine_seat
				)
			):
				matching.append(action)
		if not matching.is_empty():
			actions_to_show = matching
			_actions_box.add_child(
				_mk_info_label(
					(
						"Showing %d actions for selected item (toggle off for all %d)."
						% [matching.size(), human_legal.size()]
					),
					Color(0.7, 0.85, 0.9, 1)
				)
			)
		else:
			_actions_box.add_child(
				_mk_info_label(
					"No direct actions for selected item; showing all %d." % actions_to_show.size(),
					Color(0.7, 0.75, 0.8, 1)
				)
			)
	_render_action_lists(actions_to_show)


func _render_action_lists(actions_to_show: Array) -> void:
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
		_actions_box.add_child(_mk_info_label("[PRIMARY]", Color(0.98, 0.9, 0.55, 1)))
		for item in UiPresenter.grouped_actions(primary):
			shown = _render_action_group(item["actions"] as Array, true, shown)
			if shown < 0:
				return
	var groups := {}
	for cat in UiPresenter.ACTION_CATEGORY_ORDER:
		groups[cat] = []
	for action in rest:
		var a2: Dictionary = action
		var cat := UiPresenter.action_category(str(a2.get("type", "")))
		if not groups.has(cat):
			groups[cat] = []
		(groups[cat] as Array).append(a2)
	for cat in UiPresenter.ACTION_CATEGORY_ORDER:
		var arr: Array = groups.get(cat, [])
		if arr.is_empty():
			continue
		_actions_box.add_child(_mk_info_label("[%s]" % cat.to_upper(), Color(0.93, 0.77, 0.43, 1)))
		for item in UiPresenter.grouped_actions(arr):
			shown = _render_action_group(item["actions"] as Array, false, shown)
			if shown < 0:
				return


func _render_action_group(actions: Array, primary: bool, shown: int) -> int:
	if actions.is_empty():
		return shown
	if shown >= 90:
		_actions_box.add_child(_mk_info_label("... (more actions not shown)", Color(0.75, 0.75, 0.75, 1)))
		return -1
	if actions.size() == 1:
		_actions_box.add_child(_make_action_button(actions[0] as Dictionary, primary))
		return shown + 1
	var hdr := Button.new()
	hdr.text = "▸ " + UiActionView.group_label(actions, _view_cards, _content, _pending_decision())
	hdr.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.disabled = true
	hdr.add_theme_color_override("font_color_disabled", Color(0.85, 0.86, 0.9, 1))
	_actions_box.add_child(hdr)
	for a in actions:
		if shown >= 90:
			_actions_box.add_child(_mk_info_label("... (more choices not shown)", Color(0.75, 0.75, 0.75, 1)))
			return -1
		var btn := Button.new()
		btn.text = (
			"    " + UiActionView.target_choice_label(a as Dictionary, _view_cards, _content, _pending_decision())
		)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.pressed.connect(_on_action_pressed.bind(a))
		_actions_box.add_child(btn)
		shown += 1
	return shown


func _make_action_button(action: Dictionary, primary: bool) -> Button:
	var btn := Button.new()
	var label := UiActionView.action_label(action, _view_cards, _content, _pending_decision())
	if primary:
		label = "★ " + label
		btn.add_theme_color_override("font_color", Color(0.98, 0.9, 0.55, 1))
	btn.text = label
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.pressed.connect(_on_action_pressed.bind(action))
	return btn


func _on_attack_toggle(pressed: bool, instance_id: int) -> void:
	var key := str(instance_id)
	if pressed:
		if not _attack_selection.has(key):
			var declares := CombatUI.legal_declare_attack_actions(_human_legal_actions())
			var target := CombatUI.first_target_for_attacker(declares, instance_id)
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
	var keys: Array = _attack_selection.keys()
	keys.sort()
	for key in keys:
		attackers.append({"instance_id": int(str(key)), "target_seat": int(_attack_selection[key])})
	_submit_action({"actor": _human_seat, "type": "declare_attackers", "payload": {"attackers": attackers}})


func _clear_attack_selection() -> void:
	_attack_selection = {}
	_render_actions()


func _on_block_toggle(pressed: bool, blocker_id: int) -> void:
	var key := str(blocker_id)
	if pressed:
		if not _block_selection.has(key):
			var blocks := CombatUI.legal_assign_block_actions(_human_legal_actions())
			var target := CombatUI.first_attacker_for_blocker(blocks, blocker_id)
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
	var keys: Array = _block_selection.keys()
	keys.sort()
	for key in keys:
		assignments.append({"blocker_instance_id": int(str(key)), "attacker_instance_id": int(_block_selection[key])})
	_submit_action({"actor": _human_seat, "type": "assign_blockers", "payload": {"assignments": assignments}})


func _clear_block_selection() -> void:
	_block_selection = {}
	_render_actions()


func _on_action_pressed(action: Dictionary) -> void:
	if _busy or _engine == null or _engine.state.game_over:
		return
	if int(action.get("actor", -1)) != _human_seat:
		return
	_submit_action(action)


func _submit_action(action: Dictionary) -> void:
	if _engine == null:
		return
	var a: Dictionary = action.duplicate(true)
	a["action_id"] = _engine.state.next_action_id
	var label := UiActionView.action_label(a, _view_cards, _content, _pending_decision())
	var res: Dictionary = _engine.submit_action(a)
	if not res.get("ok", false):
		_log_append("Rejected: %s (%s)" % [str(res.get("error", "")), label])
		_refresh_ui()
		return
	_actions_taken += 1
	_attack_selection = {}
	_block_selection = {}
	_log_append("P%d: %s" % [int(a.get("actor", -1)), label])
	if _engine.state.game_over:
		var result := UiPresenter.game_over_short(_engine.state.is_draw, int(_engine.state.winner_seat), _human_seat)
		_log_append(str(result.get("text", "GAME OVER")))
	_refresh_ui()
	_maybe_take_turn()


func _maybe_take_turn() -> void:
	if _engine == null or _engine.state.game_over or _busy:
		return
	var deciding := UiActionView.deciding_seat(_engine.state)
	if deciding == _human_seat:
		return
	_busy = true
	var generation := _match_generation
	await get_tree().create_timer(0.15).timeout
	if generation != _match_generation or _engine == null or _engine.state.game_over:
		return
	_busy = false
	deciding = UiActionView.deciding_seat(_engine.state)
	if deciding == _human_seat:
		_refresh_ui()
		return
	var legal: Array = LegalActionsScript.list_legal_actions(_engine)
	var candidates := UiController.ai_candidate_actions(legal, _ai_seat)
	var chosen: Dictionary = {}
	if not candidates.is_empty():
		var ai_view: Dictionary = _engine.get_player_view(_ai_seat)
		chosen = UiController.choose_ai_action(ai_view, candidates, _ai_seat, _picker)
	if not chosen.is_empty():
		var probe: Dictionary = chosen.duplicate(true)
		probe["action_id"] = _engine.state.next_action_id
		if not _engine.validate_action(probe).get("ok", false):
			chosen = UiController.fallback_choice(candidates, _picker)
	if chosen.is_empty():
		_log_append("No AI actions available.")
		_refresh_ui()
		return
	_submit_action(chosen)


func _log_append(text: String) -> void:
	_log.append_text(text + "\n")
