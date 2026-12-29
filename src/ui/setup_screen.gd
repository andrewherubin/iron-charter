class_name UiSetupScreen
extends Control
## Full-screen Match Setup overlay: factions, Leaders, Doctrines, seed, validation (no rules).

signal start_requested(selection: Dictionary)
signal cancel_requested

const UiTheme = preload("res://src/ui/theme.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")

const DEFAULT_FACTIONS: Array[String] = ["industry", "military"]
const ROLE_TITLES: Array[String] = ["YOU  ·  PLAYER 1", "CPU OPPONENT  ·  PLAYER 2"]

var _content: Dictionary = {}
var _configured: bool = false
var _sides: Array[Dictionary] = []
var _starter_cache: Dictionary = {}
var _faction_defs: Dictionary = {}
var _seed_edit: LineEdit
var _error_panel: PanelContainer
var _error_label: Label
var _start_button: Button
var _cancel_button: Button
var _has_match: bool = false
var _mode: String = "1v1"


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_layout()


func configure(content: Dictionary) -> void:
	_content = content if content is Dictionary else {}
	_faction_defs = {}
	var raw_factions = _content.get("factions", [])
	if raw_factions is Array:
		for raw in raw_factions:
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) != "":
				_faction_defs[str((raw as Dictionary).get("id", ""))] = raw
	_starter_cache = {}
	for side_index in range(_sides.size()):
		var side := _sides[side_index]
		var buttons: Dictionary = side["faction_buttons"]
		var box: HBoxContainer = buttons["box"]
		for key in buttons.keys():
			if key == "box":
				continue
			(buttons[key] as Node).queue_free()
		buttons.clear()
		buttons["box"] = box
		var group := ButtonGroup.new()
		for faction in UiSetupView.FACTIONS:
			var button := Button.new()
			button.toggle_mode = true
			button.button_group = group
			var faction_name := faction.capitalize()
			var def := _faction_def(faction)
			if not def.is_empty():
				faction_name = str(def.get("name", faction_name))
			button.text = faction_name
			button.clip_text = true
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.custom_minimum_size = Vector2(0, 30)
			button.add_theme_font_size_override("font_size", 12)
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			button.tooltip_text = str(def.get("description", faction_name))
			UiTheme.apply_faction_toggle(button, UiPresenter.faction_color(faction))
			button.pressed.connect(_on_faction_pressed.bind(side_index, faction))
			box.add_child(button)
			buttons[faction] = button
		_apply_faction(side_index, DEFAULT_FACTIONS[side_index], true)
	_configured = true


func open_setup(has_match: bool, keep_error: bool = false) -> void:
	_has_match = has_match
	_cancel_button.visible = has_match
	if not keep_error:
		set_error("")
	visible = true
	if is_inside_tree():
		_seed_edit.call_deferred("grab_focus")


func close_setup() -> void:
	visible = false


func is_open() -> bool:
	return visible


func set_error(text: String) -> void:
	if text.strip_edges() == "":
		_error_panel.visible = false
		_error_label.text = ""
		return
	_error_label.text = text
	_error_panel.visible = true


func selections() -> Dictionary:
	var first := _side_selection(0)
	var second := _side_selection(1)
	return {
		"p1_faction": str(first.get("faction", "")),
		"p1_leader": str(first.get("leader", "")),
		"p1_doctrine": str(first.get("doctrine", "")),
		"p2_faction": str(second.get("faction", "")),
		"p2_leader": str(second.get("leader", "")),
		"p2_doctrine": str(second.get("doctrine", "")),
		"seed_text": _seed_edit.text,
		"mode": _mode,
	}


func _side_selection(side_index: int) -> Dictionary:
	var side := _sides[side_index]
	var leaders: Array = side["leaders"]
	var doctrines: Array = side["doctrines"]
	return {
		"faction": str(side["faction"]),
		"leader": _selected_id(side["leader_option"], leaders),
		"doctrine": _selected_id(side["doctrine_option"], doctrines),
	}


func _selected_id(option: OptionButton, items: Array) -> String:
	var index := option.selected
	if index < 0 or index >= items.size() or not (items[index] is Dictionary):
		return ""
	return str((items[index] as Dictionary).get("id", ""))


func _build_layout() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.022, 0.027, 0.038, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	root.add_child(_build_header())
	var seats_row := HBoxContainer.new()
	seats_row.add_theme_constant_override("separation", 14)
	seats_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(seats_row)
	_sides.clear()
	for side_index in range(2):
		var side := _build_seat_panel(side_index)
		seats_row.add_child(side["panel"])
		_sides.append(side)
	root.add_child(_build_bottom_bar())


func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(46, 46)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if ResourceLoader.exists("res://assets/icon.png"):
		var texture = load("res://assets/icon.png")
		if texture is Texture2D:
			icon_rect.texture = texture
	header.add_child(icon_rect)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 0)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	title_column.add_child(UiTheme.label_serif("MATCH SETUP", 26, UiTheme.AMBER_BRIGHT))
	(
		title_column
		. add_child(
			(
				UiTheme
				. label(
					"Choose factions, Leaders, and Doctrines. Generation 1  ·  1v1 vs CPU  ·  same seed + choices = same match.",
					12,
					UiTheme.TEXT_MUTED
				)
			)
		)
	)
	return header


func _build_seat_panel(side_index: int) -> Dictionary:
	var panel := UiTheme.panel("SeatPanel")
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)
	var emblem := UiEmblem.new()
	emblem.custom_minimum_size = Vector2(40, 40)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(emblem)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", -2)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	title_column.add_child(UiTheme.label_heading(ROLE_TITLES[side_index], 10, UiTheme.TEXT_DIM))
	var faction_label := UiTheme.label_serif("", 21, UiTheme.AMBER_BRIGHT)
	title_column.add_child(faction_label)
	var desc_label := UiTheme.wrap_label("", 11, UiTheme.TEXT_MUTED)
	desc_label.custom_minimum_size = Vector2(0, 30)
	column.add_child(desc_label)
	column.add_child(UiTheme.label_heading("FACTION", 10, UiTheme.AMBER))
	var faction_buttons := HBoxContainer.new()
	faction_buttons.add_theme_constant_override("separation", 5)
	column.add_child(faction_buttons)
	column.add_child(UiTheme.divider())
	column.add_child(UiTheme.label_heading("LEADER", 10, UiTheme.AMBER))
	var leader_option := OptionButton.new()
	leader_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leader_option.clip_text = true
	leader_option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	column.add_child(leader_option)
	var leader_preview := _build_preview(column)
	column.add_child(UiTheme.label_heading("DOCTRINE", 10, UiTheme.AMBER))
	var doctrine_option := OptionButton.new()
	doctrine_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	doctrine_option.clip_text = true
	doctrine_option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	column.add_child(doctrine_option)
	var doctrine_preview := _build_preview(column)
	var side := {
		"panel": panel,
		"emblem": emblem,
		"faction_label": faction_label,
		"desc_label": desc_label,
		"faction_buttons": {"box": faction_buttons},
		"faction": DEFAULT_FACTIONS[side_index],
		"leader_option": leader_option,
		"leader_preview": leader_preview,
		"leader_ids": [],
		"leaders": [],
		"doctrine_option": doctrine_option,
		"doctrine_preview": doctrine_preview,
		"doctrine_ids": [],
		"doctrines": [],
	}
	leader_option.item_selected.connect(_on_choice_selected.bind(side_index, "leader"))
	doctrine_option.item_selected.connect(_on_choice_selected.bind(side_index, "doctrine"))
	return side


func _build_preview(column: VBoxContainer) -> Label:
	var preview_panel := PanelContainer.new()
	preview_panel.theme_type_variation = "InsetPanel"
	preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_panel.custom_minimum_size = Vector2(0, 62)
	column.add_child(preview_panel)
	var preview := UiTheme.wrap_label("", 11, Color(0.84, 0.87, 0.9, 1))
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_panel.add_child(preview)
	return preview


func _build_bottom_bar() -> Control:
	var panel := UiTheme.panel("BarPanel")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	_error_panel = PanelContainer.new()
	_error_panel.visible = false
	_error_panel.add_theme_stylebox_override(
		"panel", UiTheme.panel_style(Color(0.16, 0.06, 0.062, 0.96), UiTheme.RED, 3, 1, 6)
	)
	_error_label = UiTheme.wrap_label("", 12, Color(1, 0.78, 0.74, 1))
	_error_panel.add_child(_error_label)
	column.add_child(_error_panel)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	column.add_child(controls)
	var seed_caption := UiTheme.label_heading("SEED", 11, UiTheme.AMBER)
	seed_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	controls.add_child(seed_caption)
	_seed_edit = LineEdit.new()
	_seed_edit.text = "1"
	_seed_edit.custom_minimum_size = Vector2(132, 0)
	_seed_edit.max_length = 12
	_seed_edit.tooltip_text = "Whole number 0-2147483647"
	controls.add_child(_seed_edit)
	var hint := UiTheme.wrap_label("Whole number 0-2147483647. Same seed + choices = same match.", 10, UiTheme.TEXT_DIM)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	controls.add_child(hint)
	_cancel_button = UiTheme.button("Cancel", "GhostButton")
	_cancel_button.visible = false
	_cancel_button.pressed.connect(_on_cancel_pressed)
	controls.add_child(_cancel_button)
	_start_button = UiTheme.button("Start Match", "PrimaryButton")
	_start_button.custom_minimum_size = Vector2(186, 0)
	_start_button.add_theme_font_size_override("font_size", 16)
	_start_button.pressed.connect(_on_start_pressed)
	controls.add_child(_start_button)
	return panel


func _faction_def(faction: String) -> Dictionary:
	var raw = _faction_defs.get(faction, null)
	return raw if raw is Dictionary else {}


func _starter_for(faction: String) -> Dictionary:
	if _starter_cache.has(faction):
		return _starter_cache[faction]
	var defaults := UiSetupView.starter_defaults(faction)
	_starter_cache[faction] = defaults
	return defaults


func _on_faction_pressed(side_index: int, faction: String) -> void:
	if not _configured:
		return
	_apply_faction(side_index, faction, true)
	set_error("")


func _apply_faction(side_index: int, faction: String, reset_choices: bool) -> void:
	var side := _sides[side_index]
	side["faction"] = faction
	var buttons: Dictionary = side["faction_buttons"]
	for key in buttons.keys():
		if key == "box":
			continue
		var button: Button = buttons[key]
		button.set_pressed_no_signal(str(key) == faction)
	var accent := UiPresenter.faction_color(faction)
	var def := _faction_def(faction)
	var display_name := str(def.get("name", faction.capitalize()))
	side["faction_label"].text = display_name
	side["faction_label"].add_theme_color_override("font_color", accent.lightened(0.25))
	side["desc_label"].text = str(def.get("description", ""))
	side["emblem"].configure(faction, accent)
	(side["panel"] as PanelContainer).add_theme_stylebox_override(
		"panel", UiTheme.panel_style(Color(0.055, 0.068, 0.088, 0.985), accent.darkened(0.1), 4, 2, 10)
	)
	_refresh_choices(side_index, "leader", reset_choices)
	_refresh_choices(side_index, "doctrine", reset_choices)


func _refresh_choices(side_index: int, kind: String, reset: bool) -> void:
	var side := _sides[side_index]
	var faction := str(side["faction"])
	var content_key := "leaders" if kind == "leader" else "doctrines"
	var items: Array = UiSetupView.definitions_for_faction(_content.get(content_key, []), faction)
	var ids: Array = []
	for item in items:
		ids.append(str((item as Dictionary).get("id", "")))
	var option: OptionButton = side["leader_option"] if kind == "leader" else side["doctrine_option"]
	var previous_ids: Array = side["leader_ids"] if kind == "leader" else side["doctrine_ids"]
	var previous_id := ""
	if option.selected >= 0 and option.selected < previous_ids.size():
		previous_id = str(previous_ids[option.selected])
	side[content_key] = items
	if kind == "leader":
		side["leader_ids"] = ids
	else:
		side["doctrine_ids"] = ids
	var labels := UiSetupView.option_labels(items)
	option.clear()
	for i in range(labels.size()):
		option.add_item(labels[i], i)
	if items.is_empty():
		_update_preview(side_index, kind, -1)
		return
	var chosen_idx := 0
	if not reset and previous_id != "" and ids.has(previous_id):
		chosen_idx = ids.find(previous_id)
	else:
		var defaults := _starter_for(faction)
		var preferred := str(defaults.get(kind, ""))
		var chosen_id := UiSetupView.default_selection(items, preferred)
		var found := ids.find(chosen_id)
		if found >= 0:
			chosen_idx = found
	option.select(chosen_idx)
	_update_preview(side_index, kind, chosen_idx)


func _on_choice_selected(index: int, side_index: int, kind: String) -> void:
	if side_index < 0 or side_index >= _sides.size():
		return
	_update_preview(side_index, kind, index)
	set_error("")


func _update_preview(side_index: int, kind: String, index: int) -> void:
	var side := _sides[side_index]
	var items: Array = side["leaders"] if kind == "leader" else side["doctrines"]
	var preview: Label = side["leader_preview"] if kind == "leader" else side["doctrine_preview"]
	if index < 0 or index >= items.size() or not (items[index] is Dictionary):
		preview.text = "No options available for this faction."
		return
	var def: Dictionary = items[index]
	if kind == "leader":
		preview.text = UiSetupView.leader_preview(def)
	else:
		preview.text = UiSetupView.doctrine_preview(def)


func _on_start_pressed() -> void:
	start_requested.emit(selections())


func _on_cancel_pressed() -> void:
	cancel_requested.emit()
