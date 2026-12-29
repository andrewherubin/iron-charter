class_name UiSetupScreen
extends Control
## Streamlined playtest match setup: pick a mode (1v1 for now) and press Play.
## The match is randomized: full preset decks, Leaders, Doctrines, opponent,
## and seed are chosen automatically. No rules computation lives here.

signal start_requested(selection: Dictionary)
signal cancel_requested

const UiTheme = preload("res://src/ui/theme.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")

const DEFAULT_FACTIONS: Array[String] = ["industry", "military"]
const MODE_IDS: Array[String] = ["1v1", "2v2"]

var _content: Dictionary = {}
var _configured: bool = false
var _mode: String = "1v1"
var _error_panel: PanelContainer
var _error_label: Label
var _start_button: Button
var _cancel_button: Button
var _has_match: bool = false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_layout()


func configure(content: Dictionary) -> void:
	_content = content if content is Dictionary else {}
	_configured = true


func open_setup(has_match: bool, keep_error: bool = false) -> void:
	_has_match = has_match
	_cancel_button.visible = has_match
	if not keep_error:
		set_error("")
	visible = true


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
	# Per-seat defaults are kept for the dev --slice-proxy boot path and tests;
	# the live random playtest flow only reads "mode" and ignores seed_text.
	var first_faction := DEFAULT_FACTIONS[0]
	var second_faction := DEFAULT_FACTIONS[1]
	var first_defaults := UiSetupView.starter_defaults(first_faction)
	var second_defaults := UiSetupView.starter_defaults(second_faction)
	return {
		"mode": _mode,
		"p1_faction": first_faction,
		"p1_leader": str(first_defaults.get("leader", "")),
		"p1_doctrine": str(first_defaults.get("doctrine", "")),
		"p2_faction": second_faction,
		"p2_leader": str(second_defaults.get("leader", "")),
		"p2_doctrine": str(second_defaults.get("doctrine", "")),
		"seed_text": "",
	}


func _build_layout() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.022, 0.027, 0.038, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UiTheme.panel("SetupPanel")
	panel.custom_minimum_size = Vector2(540, 0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	var emblem := UiEmblem.new()
	emblem.custom_minimum_size = Vector2(48, 48)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(emblem)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 0)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	title_column.add_child(UiTheme.label_serif("IRON CHARTER", 30, UiTheme.AMBER_BRIGHT))
	title_column.add_child(UiTheme.label("A Game of Contested Power - Gen-1 Playtest", 12, UiTheme.TEXT_MUTED))
	column.add_child(UiTheme.divider())
	column.add_child(UiTheme.label_heading("MODE", 10, UiTheme.AMBER))
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	column.add_child(mode_row)
	var mode_group := ButtonGroup.new()
	for mode_id in MODE_IDS:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = mode_group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 38)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if mode_id == "1v1":
			button.text = "1v1"
			button.button_pressed = true
			button.pressed.connect(_on_mode_pressed.bind(mode_id))
		else:
			button.text = "2v2 (coming soon)"
			button.disabled = true
			button.tooltip_text = "2v2 is not available yet."
		mode_row.add_child(button)
	var hint := UiTheme.wrap_label(
		(
			"Play starts a random 1v1 match against the CPU using full preset decks. "
			+ "Decks, Leaders, Doctrines, the opponent, and the seed are chosen for you."
		),
		11,
		UiTheme.TEXT_MUTED
	)
	column.add_child(hint)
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
	_cancel_button = UiTheme.button("Cancel", "GhostButton")
	_cancel_button.visible = false
	_cancel_button.pressed.connect(_on_cancel_pressed)
	controls.add_child(_cancel_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(spacer)
	_start_button = UiTheme.button("Play", "PrimaryButton")
	_start_button.custom_minimum_size = Vector2(186, 0)
	_start_button.add_theme_font_size_override("font_size", 16)
	_start_button.pressed.connect(_on_start_pressed)
	controls.add_child(_start_button)


func _on_mode_pressed(mode_id: String) -> void:
	_mode = mode_id
	set_error("")


func _on_start_pressed() -> void:
	start_requested.emit(selections())


func _on_cancel_pressed() -> void:
	cancel_requested.emit()
