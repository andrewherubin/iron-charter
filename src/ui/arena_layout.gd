class_name UiArenaLayout
extends RefCounted
## Builds the Arena board chrome/sections for UiArenaView (no rules).

const UiTheme = preload("res://src/ui/theme.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")
const UiDropZone = preload("res://src/ui/drop_zone.gd")
const ZOOM_SIZE := Vector2(300, 420)
const SECTION_HEIGHT := 184.0
const BAR_HEIGHT := 34.0


static func build_root(arena) -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 2)
	margin.add_theme_constant_override("margin_right", 2)
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_bottom", 0)
	arena.add_child(margin)
	var root_box := VBoxContainer.new()
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_theme_constant_override("separation", 3)
	margin.add_child(root_box)
	arena._root_box = root_box
	arena._opponent = build_side(arena, "OPPONENT", 1, false)
	root_box.add_child(arena._opponent["bar"])
	root_box.add_child(arena._opponent["area"])
	root_box.add_child(build_center_bar(arena))
	arena._player = build_side(arena, "YOU", 0, true)
	root_box.add_child(arena._player["area"])
	root_box.add_child(arena._player["bar"])
	root_box.add_child(build_hand_panel(arena))
	build_zoom(arena)
	build_gameover_layer(arena)


static func build_side(arena, role_text: String, _seat: int, is_human: bool) -> Dictionary:
	var prefix := "player" if is_human else "opponent"
	var nodes := build_player_bar(arena, role_text, prefix, is_human)
	nodes["area"] = build_side_area(arena, prefix)
	return nodes


static func build_player_bar(arena, role_text: String, prefix: String, is_human: bool) -> Dictionary:
	var panel := UiDropZone.new()
	panel.configure("%s_player" % prefix, Callable(arena, "_validate_drop_zone"))
	panel.theme_type_variation = "SideBarPanel"
	panel.custom_minimum_size = Vector2(0, BAR_HEIGHT)
	panel.payload_dropped.connect(arena._on_zone_dropped)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var emblem := UiEmblem.new()
	emblem.custom_minimum_size = Vector2(22, 22)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(emblem)
	var name_column := VBoxContainer.new()
	name_column.add_theme_constant_override("separation", -3)
	name_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_column)
	var role_label := UiTheme.label(role_text, 8, UiTheme.TEXT_DIM)
	name_column.add_child(role_label)
	var name_label := UiTheme.label("Player", 14, UiTheme.TEXT)
	name_label.clip_text = true
	name_label.custom_minimum_size = Vector2(160, 0)
	name_column.add_child(name_label)
	var life_box := HBoxContainer.new()
	life_box.add_theme_constant_override("separation", 4)
	life_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(life_box)
	var life_caption := UiTheme.label("LIFE", 8, UiTheme.TEXT_DIM)
	life_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	life_box.add_child(life_caption)
	var life_label := UiTheme.label("30", 20, UiTheme.TEXT)
	life_label.custom_minimum_size = Vector2(34, 0)
	life_box.add_child(life_label)
	var drop_hint := UiTheme.label(
		"Your life total - drop self-targeted cards here" if is_human else "Drop attacks or targeted cards here",
		9,
		UiTheme.TEXT_DIM
	)
	drop_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drop_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drop_hint.clip_text = true
	row.add_child(drop_hint)
	var status_label := UiTheme.label("", 10, UiTheme.TEXT_DIM)
	status_label.custom_minimum_size = Vector2(98, 0)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(status_label)
	return {
		"bar": panel,
		"emblem": emblem,
		"role": role_label,
		"name": name_label,
		"life": life_label,
		"status": status_label,
	}


static func build_side_area(arena, prefix: String) -> HBoxContainer:
	var area := HBoxContainer.new()
	area.add_theme_constant_override("separation", 4)
	area.custom_minimum_size = Vector2(0, SECTION_HEIGHT)
	area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var nodes := {}
	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 3)
	left_col.custom_minimum_size = Vector2(116, 0)
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.add_child(left_col)
	var leader := make_section(arena, "%s_leader" % prefix, "LEADER", "drop to deploy", 116.0, false, true)
	var doctrine := make_section(arena, "%s_doctrine" % prefix, "DOCTRINE", "drop to activate", 116.0, false, true)
	(leader["content"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(doctrine["content"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.add_child(leader["panel"])
	left_col.add_child(doctrine["panel"])
	var mid_col := VBoxContainer.new()
	mid_col.add_theme_constant_override("separation", 3)
	mid_col.custom_minimum_size = Vector2(172, 0)
	mid_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.add_child(mid_col)
	var resources := make_section(
		arena, "%s_resources" % prefix, "RESOURCES", "drop unit to process", 172.0, false, true
	)
	resources["panel"].custom_minimum_size = Vector2(172, 54)
	resources["panel"].size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	(resources["content"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	mid_col.add_child(resources["panel"])
	var operations := make_section(arena, "%s_operations" % prefix, "OPERATIONS", "drop to set", 172.0, true, true)
	(operations["content"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	mid_col.add_child(operations["panel"])
	var field_col := VBoxContainer.new()
	field_col.add_theme_constant_override("separation", 3)
	field_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.add_child(field_col)
	var units := make_section(arena, "%s_units" % prefix, "UNITS", "drop unit / drag to attack", 0.0, true, true)
	field_col.add_child(units["panel"])
	var infra := make_section(arena, "%s_infrastructure" % prefix, "INFRASTRUCTURE", "drop to build", 0.0, true, true)
	field_col.add_child(infra["panel"])
	var piles := make_section(arena, "%s_piles" % prefix, "ZONES", "", 146.0, false, false)
	area.add_child(piles["panel"])
	nodes["leader"] = leader
	nodes["doctrine"] = doctrine
	nodes["resources"] = resources
	nodes["piles"] = piles
	nodes["operations"] = operations
	nodes["units"] = units
	nodes["infrastructure"] = infra
	area.set_meta("sections", nodes)
	return area


static func make_section(
	arena, zone_id: String, title: String, hint: String, min_width: float, scrollable: bool, horizontal: bool
) -> Dictionary:
	var panel := UiDropZone.new()
	panel.configure(zone_id, Callable(arena, "_validate_drop_zone"))
	panel.theme_type_variation = "SectionPanel"
	panel.size_flags_horizontal = Control.SIZE_FILL if min_width > 0.0 else Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(min_width, 0)
	panel.payload_dropped.connect(arena._on_zone_dropped)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 1)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(vbox)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 3)
	vbox.add_child(head)
	var title_label := UiTheme.label(title, 8, UiTheme.AMBER_BRIGHT)
	head.add_child(title_label)
	var hint_label := UiTheme.label(hint, 7, UiTheme.TEXT_DIM)
	hint_label.clip_text = true
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(hint_label)
	var content: Control = null
	if scrollable:
		var scroll := ScrollContainer.new()
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		vbox.add_child(scroll)
		var inner: BoxContainer = HBoxContainer.new() if horizontal else VBoxContainer.new()
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inner.add_theme_constant_override("separation", 2)
		scroll.add_child(inner)
		content = inner
	elif horizontal:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(row)
		content = row
	else:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 1)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(column)
		content = column
	return {"panel": panel, "content": content, "title": title_label, "hint": hint_label}


static func build_center_bar(arena) -> PanelContainer:
	var panel := UiTheme.panel("BarPanel")
	panel.custom_minimum_size = Vector2(0, 40)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var turn_label := UiTheme.label("TURN 1", 14, UiTheme.AMBER_BRIGHT)
	turn_label.custom_minimum_size = Vector2(76, 0)
	turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(turn_label)
	arena._turn_label = turn_label
	var steps_row := HBoxContainer.new()
	steps_row.add_theme_constant_override("separation", 3)
	steps_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(steps_row)
	var step_defs: Array[Dictionary] = UiPresenter.phase_step_states(1)
	var step_nodes: Array[Dictionary] = []
	for step in step_defs:
		var step_panel := PanelContainer.new()
		step_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var label_node := UiTheme.label(str(step.get("name", "")).to_upper(), 9, UiTheme.TEXT_DIM)
		label_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		step_panel.add_child(label_node)
		steps_row.add_child(step_panel)
		step_nodes.append({"phase": int(step.get("phase", 0)), "panel": step_panel, "label": label_node})
	arena._step_nodes = step_nodes
	var center_status := UiTheme.label("", 11, UiTheme.TEXT_MUTED)
	center_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	center_status.clip_text = true
	row.add_child(center_status)
	arena._center_status = center_status
	var primary_box := HBoxContainer.new()
	primary_box.add_theme_constant_override("separation", 4)
	primary_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(primary_box)
	arena._primary_box = primary_box
	var play_zone := UiDropZone.new()
	play_zone.configure("player_play", Callable(arena, "_validate_drop_zone"))
	play_zone.custom_minimum_size = Vector2(138, 28)
	play_zone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	play_zone.tooltip_text = (
		"Drop any card or Doctrine here to play/activate it " + "(auto-picks the first legal target if needed)"
	)
	play_zone.add_theme_stylebox_override(
		"panel", UiTheme.panel_style(Color(0.16, 0.11, 0.04, 0.95), UiTheme.AMBER, 5, 1, 3)
	)
	play_zone.payload_dropped.connect(arena._on_zone_dropped)
	var play_label := UiTheme.label("DROP TO PLAY", 10, UiTheme.AMBER_BRIGHT)
	play_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	play_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	play_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_zone.add_child(play_label)
	row.add_child(play_zone)
	arena._play_zone = play_zone
	arena._play_zone_label = play_label
	return panel


static func build_hand_panel(arena) -> PanelContainer:
	var panel := UiTheme.panel("FieldPanel")
	panel.custom_minimum_size = Vector2(0, 98)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var tag_column := VBoxContainer.new()
	tag_column.add_theme_constant_override("separation", -2)
	tag_column.alignment = BoxContainer.ALIGNMENT_CENTER
	tag_column.custom_minimum_size = Vector2(64, 0)
	row.add_child(tag_column)
	var tag_title := UiTheme.label("HAND", 10, UiTheme.AMBER)
	tag_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_column.add_child(tag_title)
	var tag_count := UiTheme.label("0 cards", 9, UiTheme.TEXT_DIM)
	tag_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_column.add_child(tag_count)
	arena._hand_count_label = tag_count
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	var hand_box := HBoxContainer.new()
	hand_box.add_theme_constant_override("separation", 0)
	hand_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scroll.add_child(hand_box)
	arena._hand_scroll = scroll
	arena._hand_box = hand_box
	return panel


static func build_zoom(arena) -> void:
	var zoom := UiCardWidget.new()
	zoom.configure({}, {}, -1, UiCardWidget.Mode.ZOOM, {})
	zoom.size = ZOOM_SIZE
	zoom.z_index = 60
	zoom.visible = false
	arena.add_child(zoom)
	arena._zoom_widget = zoom
	arena._place_zoom()


static func build_gameover_layer(arena) -> void:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.z_index = 70
	layer.visible = false
	arena.add_child(layer)
	arena._gameover_layer = layer
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.035, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var panel := UiTheme.panel("GameOverPanel")
	panel.custom_minimum_size = Vector2(420, 0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := UiTheme.label("VICTORY", 34, UiTheme.AMBER_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	arena._gameover_title = title
	var result := UiTheme.label("RESULT", 15, UiTheme.TEXT)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(result)
	arena._gameover_result = result
	var subtitle := UiTheme.label("", 12, UiTheme.TEXT_MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	arena._gameover_subtitle = subtitle
	column.add_child(UiTheme.divider())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	var new_setup_button := UiTheme.button("New Match...", "PrimaryButton")
	new_setup_button.add_theme_font_size_override("font_size", 15)
	new_setup_button.tooltip_text = "Open Match Setup to choose factions, Leaders, Doctrines, or a new seed"
	new_setup_button.pressed.connect(func(): arena.setup_requested.emit())
	buttons.add_child(new_setup_button)
	var replay_button := UiTheme.button("Replay Same Seed", "SecondaryButton")
	replay_button.tooltip_text = "Start again with the same factions, Leader, Doctrine, and seed"
	replay_button.pressed.connect(func(): arena.new_match_requested.emit())
	buttons.add_child(replay_button)
	var view_board_button := UiTheme.button("View Board", "GhostButton")
	view_board_button.pressed.connect(arena._on_view_board_pressed)
	buttons.add_child(view_board_button)
