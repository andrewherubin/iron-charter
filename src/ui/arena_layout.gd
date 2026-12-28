class_name UiArenaLayout
extends RefCounted
## Builds the Charter Table board chrome/sections for UiArenaView (no rules).

const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const UiCounterBadges = preload("res://src/ui/counter_badges.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")
const UiCharterSeal = preload("res://src/ui/charter_seal.gd")
const UiDropZone = preload("res://src/ui/drop_zone.gd")
const UiPileButton = preload("res://src/ui/pile_button.gd")
const ZOOM_SIZE := Vector2(400, 560)
const SECTION_HEIGHT := 140.0
const TIER2_HEIGHT := 42.0
const BAR_HEIGHT := 36.0
const CENTER_BAR_HEIGHT := 42.0
const HAND_PANEL_HEIGHT := 130.0
const PILE_ZONE_ORDER: Array[String] = ["processing_zone", "graveyard", "exile", "deck", "hand"]


## Base logical arena height is 666 (720 minus 4px outer reveal, 42px top rail and
## 4px seam) so the 1280x720 layout lands at exactly 1.0; taller viewports scale
## the board via _ui_scale (engine canvas_items stretch handles physical px).
static func compute_ui_scale(arena) -> float:
	if arena.size.y <= 0.0:
		return 1.0
	return clampf(arena.size.y / 666.0, 0.85, 1.8)


static func zoom_size(arena) -> Vector2:
	return ZOOM_SIZE * arena._ui_scale


static func place_zoom(arena) -> void:
	if arena._zoom_widget == null:
		return
	var z_size: Vector2 = zoom_size(arena)
	if not arena.is_inside_tree():
		arena._zoom_widget.position = Vector2(4, 4)
		arena._zoom_widget.size = z_size
		return
	var mouse: Vector2 = arena.get_local_mouse_position()
	var margin: float = 4.0 * float(arena._ui_scale)
	var x: float = mouse.x + 18.0 * float(arena._ui_scale)
	if x + z_size.x > arena.size.x - margin:
		x = mouse.x - z_size.x - 18.0 * float(arena._ui_scale)
	x = clampf(x, margin, maxf(margin, arena.size.x - z_size.x - margin))
	var y: float = clampf(mouse.y - z_size.y * 0.5, margin, maxf(margin, arena.size.y - z_size.y - margin))
	arena._zoom_widget.position = Vector2(x, y)
	arena._zoom_widget.size = z_size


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
	root_box.add_theme_constant_override("separation", 2)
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
	build_fx_layer(arena)
	build_zoom(arena)
	build_gameover_layer(arena)


static func build_fx_layer(arena) -> void:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = 50
	arena.add_child(layer)
	arena._fx_layer = layer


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
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	var accent_bar := ColorRect.new()
	accent_bar.color = UiTokensScript.MATERIAL_STEEL
	accent_bar.custom_minimum_size = Vector2(3, 0)
	accent_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(accent_bar)
	var emblem := UiEmblem.new()
	emblem.custom_minimum_size = Vector2(24, 24)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(emblem)
	var name_column := VBoxContainer.new()
	name_column.add_theme_constant_override("separation", -4)
	name_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_column)
	var role_label := UiTheme.label_heading(role_text, 10, UiTheme.TEXT_DIM)
	name_column.add_child(role_label)
	var name_label := UiTheme.label_heading("Player", 14, UiTheme.TEXT)
	name_label.clip_text = true
	name_label.custom_minimum_size = Vector2(160, 0)
	name_column.add_child(name_label)
	var life_box := HBoxContainer.new()
	life_box.add_theme_constant_override("separation", 4)
	life_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(life_box)
	var life_caption := UiTheme.label_heading("LIFE", 10, UiTheme.TEXT_DIM)
	life_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	life_box.add_child(life_caption)
	var life_label := UiTheme.label_mono("30", 22, UiTheme.TEXT)
	life_label.custom_minimum_size = Vector2(36, 0)
	life_box.add_child(life_label)
	var reset_counters := HBoxContainer.new()
	reset_counters.name = "ResetCounters"
	reset_counters.add_theme_constant_override("separation", 4)
	reset_counters.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset_counters.visible = false
	row.add_child(reset_counters)
	var shield_label := UiTheme.label_mono("", 10, UiTheme.TEAL)
	shield_label.custom_minimum_size = Vector2(52, 0)
	shield_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shield_label.visible = false
	shield_label.tooltip_text = "Shield absorbs the next damage dealt to this player."
	row.add_child(shield_label)
	var debt_label := UiTheme.label_mono("", 10, UiTheme.AMBER_BRIGHT)
	debt_label.custom_minimum_size = Vector2(56, 0)
	debt_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	debt_label.visible = false
	debt_label.tooltip_text = "Debt is paid from available primary resources at your next turn start, then clears."
	row.add_child(debt_label)
	var drop_hint := UiTheme.label(
		"Your life total - drop self-targeted cards here" if is_human else "Drop attacks or targeted cards here",
		10,
		UiTheme.TEXT_DIM
	)
	drop_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drop_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drop_hint.clip_text = true
	row.add_child(drop_hint)
	var status_label := UiTheme.label_heading("", 10, UiTheme.TEXT_DIM)
	status_label.custom_minimum_size = Vector2(98, 0)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(status_label)
	return {
		"bar": panel,
		"accent": accent_bar,
		"emblem": emblem,
		"role": role_label,
		"name": name_label,
		"life": life_label,
		"reset_counters": reset_counters,
		"counter_labels": {},
		"counter_slots": {},
		"banked_cluster": null,
		"shield": shield_label,
		"debt": debt_label,
		"status": status_label,
	}


static func update_player_badges(nodes: Dictionary, player: Dictionary, view: Dictionary, ui_scale: float) -> void:
	var is_reset := str(view.get("rules_mode", "")) == "reset"
	if nodes.has("reset_counters") and nodes["reset_counters"] is Control:
		var reset_box := nodes["reset_counters"] as Control
		_clear_children(reset_box)
		reset_box.visible = is_reset
	var counter_labels := {}
	var counter_slots := {}
	nodes["banked_cluster"] = null
	if is_reset:
		if nodes.has("shield"):
			(nodes["shield"] as Label).text = ""
			(nodes["shield"] as Control).visible = false
		if nodes.has("debt"):
			(nodes["debt"] as Label).text = ""
			(nodes["debt"] as Control).visible = false
		var box: Control = nodes["reset_counters"] as Control
		var strip_parts := _build_reset_counter_strip(
			player, view, UiCounterBadges.display_badges(player, view), ui_scale, counter_labels, counter_slots
		)
		var strip: Control = strip_parts.get("strip", null)
		if strip != null:
			box.add_child(strip)
			nodes["banked_cluster"] = strip_parts.get("banked_cluster", null)
	else:
		if nodes.has("shield"):
			var shield := int(player.get("shield", 0))
			(nodes["shield"] as Label).text = "SHD %d" % shield if shield > 0 else ""
			(nodes["shield"] as Label).visible = shield > 0
			counter_labels["shield"] = nodes["shield"]
		if nodes.has("debt"):
			var debt := int(player.get("debt", 0))
			(nodes["debt"] as Label).text = "DEBT %d" % debt if debt > 0 else ""
			(nodes["debt"] as Label).visible = debt > 0
			counter_labels["debt"] = nodes["debt"]
	nodes["counter_labels"] = counter_labels
	nodes["counter_slots"] = counter_slots


## Builds the reset counter strip: a persistent BANKED cluster with Command and
## Leverage slots (always shown, even at 0), plus active Debt/Ward/projection/status badges.
static func _build_reset_counter_strip(
	player: Dictionary,
	view: Dictionary,
	badges: Array[Dictionary],
	ui_scale: float,
	counter_labels: Dictionary,
	counter_slots: Dictionary
) -> Dictionary:
	var strip := PanelContainer.new()
	strip.name = "ResetCounterStrip"
	strip.mouse_filter = Control.MOUSE_FILTER_PASS
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strip.tooltip_text = UiCounterBadges.counters_tooltip(player, view)
	var strip_style := UiTheme.panel_style(Color(0.035, 0.044, 0.057, 0.94), Color(0.24, 0.28, 0.34, 0.85), 3, 1, 0)
	strip_style.content_margin_left = 5
	strip_style.content_margin_right = 5
	strip_style.content_margin_top = 2
	strip_style.content_margin_bottom = 2
	strip.add_theme_stylebox_override("panel", strip_style)
	var row := HBoxContainer.new()
	row.name = "CounterRow"
	row.add_theme_constant_override("separation", maxi(3, int(round(4.0 * ui_scale))))
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strip.add_child(row)
	var banked_cluster := HBoxContainer.new()
	banked_cluster.name = "BankedCluster"
	banked_cluster.add_theme_constant_override("separation", maxi(2, int(round(3.0 * ui_scale))))
	banked_cluster.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	banked_cluster.mouse_filter = Control.MOUSE_FILTER_PASS
	banked_cluster.tooltip_text = UiCounterBadges.banked_cluster_tooltip(player, view)
	row.add_child(banked_cluster)
	var banked_heading := UiTheme.label_heading("BANKED", maxi(8, int(round(8.5 * ui_scale))), UiTheme.AMBER)
	banked_heading.name = "BankedHeading"
	banked_heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	banked_heading.mouse_filter = Control.MOUSE_FILTER_PASS
	banked_heading.tooltip_text = banked_cluster.tooltip_text
	banked_cluster.add_child(banked_heading)
	var badge_font_size := maxi(8, int(round(9.5 * ui_scale)))
	var active_badges: Array[Dictionary] = []
	for raw_badge in badges:
		if not (raw_badge is Dictionary):
			continue
		var badge: Dictionary = raw_badge
		if not bool(badge.get("banked", false)):
			active_badges.append(badge)
			continue
		var counter_id := str(badge.get("id", ""))
		var active := int(badge.get("value", 0)) > 0
		var raw_color = badge.get("color", UiTheme.TEXT)
		var accent: Color = raw_color if raw_color is Color else UiTheme.TEXT
		var slot := PanelContainer.new()
		slot.name = "BankedSlot_%s" % counter_id
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.tooltip_text = str(badge.get("tooltip", ""))
		var slot_bg := Color(0.055, 0.07, 0.09, 0.92)
		var slot_border := Color(accent.r, accent.g, accent.b, 0.42)
		if active:
			slot_bg = Color(0.03 + accent.r * 0.16, 0.04 + accent.g * 0.16, 0.05 + accent.b * 0.16, 0.98)
			slot_border = Color(accent.r, accent.g, accent.b, 0.88)
		var slot_style := UiTheme.panel_style(slot_bg, slot_border, 3, 1, 0)
		slot_style.content_margin_left = 4
		slot_style.content_margin_right = 4
		slot_style.content_margin_top = 1
		slot_style.content_margin_bottom = 1
		slot.add_theme_stylebox_override("panel", slot_style)
		var label_badge := badge.duplicate(true)
		if not active:
			label_badge["color"] = accent.lerp(UiTheme.TEXT_DIM, 0.45)
		var label_node := UiCounterBadges.badge_label(label_badge, badge_font_size)
		label_node.name = "Counter_%s" % counter_id
		slot.add_child(label_node)
		banked_cluster.add_child(slot)
		counter_slots[counter_id] = slot
		counter_labels[counter_id] = label_node
	if not active_badges.is_empty():
		var sep := ColorRect.new()
		sep.name = "CounterSeparator"
		sep.color = Color(0.24, 0.28, 0.34, 0.8)
		sep.custom_minimum_size = Vector2(1, 0)
		sep.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sep)
		var active_box := HBoxContainer.new()
		active_box.name = "ActiveCounters"
		active_box.add_theme_constant_override("separation", maxi(3, int(round(4.0 * ui_scale))))
		active_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(active_box)
		for raw_badge in active_badges:
			var badge: Dictionary = raw_badge
			var badge_node := UiCounterBadges.badge_label(badge, badge_font_size)
			badge_node.name = "Counter_%s" % str(badge.get("id", "badge"))
			active_box.add_child(badge_node)
			if str(badge.get("kind", "")) == "counter":
				counter_labels[str(badge.get("id", ""))] = badge_node
	return {"strip": strip, "banked_cluster": banked_cluster, "row": row}


static func reset_side_badges(side: Dictionary) -> void:
	if side.get("reset_counters", null) is Control:
		_clear_children(side["reset_counters"])
		(side["reset_counters"] as Control).visible = false
	side["counter_labels"] = {}
	side["counter_slots"] = {}
	side["banked_cluster"] = null
	if side.get("shield", null) is Control:
		(side["shield"] as Label).text = ""
		(side["shield"] as Control).visible = false
	if side.get("debt", null) is Control:
		(side["debt"] as Label).text = ""
		(side["debt"] as Control).visible = false


static func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func build_side_area(arena, prefix: String) -> PanelContainer:
	var mat := UiTheme.panel("BoardMat")
	mat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mat.custom_minimum_size = Vector2(0, SECTION_HEIGHT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	mat.add_child(column)
	var nodes := {}

	# Tier 1: battlefield. Leader/Doctrine anchor, Units + Infrastructure in the center,
	# Operations on the right. Sections have ruled headers and spacing instead of boxed frames.
	var tier1 := HBoxContainer.new()
	tier1.add_theme_constant_override("separation", 6)
	tier1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tier1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(tier1)

	var support := HBoxContainer.new()
	support.add_theme_constant_override("separation", 2)
	support.custom_minimum_size = Vector2(198, 0)
	support.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tier1.add_child(support)
	var leader := make_section(arena, "%s_leader" % prefix, "LEADER", "drag to deploy", 96.0, false, true, false)
	var doctrine := make_section(
		arena, "%s_doctrine" % prefix, "DOCTRINE", "drag to activate", 96.0, false, true, false
	)
	(leader["content"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(doctrine["content"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	support.add_child(leader["panel"])
	support.add_child(doctrine["panel"])
	tier1.add_child(_make_vdivider())

	var units := make_section(arena, "%s_units" % prefix, "UNITS", "drop unit / drag to attack", 0.0, true, true)
	units["panel"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	units["panel"].size_flags_stretch_ratio = 1.45
	tier1.add_child(units["panel"])
	tier1.add_child(_make_vdivider())
	var infra := make_section(arena, "%s_infrastructure" % prefix, "INFRASTRUCTURE", "drop to build", 0.0, true, true)
	infra["panel"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infra["panel"].size_flags_stretch_ratio = 1.0
	infra["panel"].custom_minimum_size = Vector2(140, 0)
	tier1.add_child(infra["panel"])
	tier1.add_child(_make_vdivider())
	var operations := make_section(arena, "%s_operations" % prefix, "OPERATIONS", "drop to set", 154.0, true, true)
	(operations["content"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	tier1.add_child(operations["panel"])

	# Tier 2: recessed support rail. Resource gauges sit beside the Processed spindle,
	# then graveyard, exile, deck archive and hand plate.
	var strip := UiTheme.panel("SupportStrip")
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.size_flags_vertical = Control.SIZE_SHRINK_END
	column.add_child(strip)
	var tier2 := HBoxContainer.new()
	tier2.add_theme_constant_override("separation", 6)
	tier2.custom_minimum_size = Vector2(0, TIER2_HEIGHT)
	strip.add_child(tier2)
	var resources := make_section(arena, "%s_resources" % prefix, "RESOURCES", "drop Unit to process", 0.0, false, true)
	resources["panel"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resources["panel"].size_flags_stretch_ratio = 1.0
	resources["panel"].size_flags_vertical = Control.SIZE_EXPAND_FILL
	(resources["content"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_BEGIN
	tier2.add_child(resources["panel"])
	tier2.add_child(_make_vdivider())
	var piles := HBoxContainer.new()
	piles.add_theme_constant_override("separation", 3)
	piles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	piles.size_flags_stretch_ratio = 1.15
	piles.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tier2.add_child(piles)
	for zone_name in PILE_ZONE_ORDER:
		var pile := build_pile_tile(arena, prefix, zone_name)
		piles.add_child(pile["panel"])
		nodes[_pile_node_key(zone_name)] = pile

	nodes["leader"] = leader
	nodes["doctrine"] = doctrine
	nodes["resources"] = resources
	nodes["operations"] = operations
	nodes["units"] = units
	nodes["infrastructure"] = infra
	mat.set_meta("sections", nodes)
	return mat


static func build_pile_tile(arena, prefix: String, zone_name: String) -> Dictionary:
	var button := UiPileButton.new()
	button.configure("%s_%s" % [prefix, zone_name], Callable(arena, "_validate_drop_zone"))
	button.payload_dropped.connect(arena._on_zone_dropped)
	button.theme_type_variation = "PileButton"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0, TIER2_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.tooltip_text = (
		"%s - %s Click to inspect; drop a targeting card here to choose a card in this pile."
		% [UiCopy.pile_title(zone_name), UiCopy.pile_description(zone_name)]
	)
	button.pressed.connect(Callable(arena, "_on_pile_pressed").bind(zone_name, prefix))
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 3
	row.offset_right = -3
	row.offset_top = 1
	row.offset_bottom = -1
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	var preview := Control.new()
	preview.custom_minimum_size = Vector2(30, 42)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.clip_contents = true
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(preview)
	var labels := VBoxContainer.new()
	labels.add_theme_constant_override("separation", -4)
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(labels)
	var title := UiTheme.label_heading(UiCopy.pile_short_title(zone_name), 9, UiTheme.AMBER)
	title.clip_text = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(title)
	var count := UiTheme.label_mono("0", 10, UiTheme.TEXT_MUTED)
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(count)
	var top := UiTheme.label("", 8, UiTheme.TEXT_DIM)
	top.clip_text = true
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(top)
	return {
		"panel": button,
		"preview": preview,
		"title": title,
		"count": count,
		"top": top,
		"zone_name": zone_name,
	}


static func _pile_node_key(zone_name: String) -> String:
	match zone_name:
		"processing_zone":
			return "processed"
		"graveyard":
			return "graveyard"
		"exile":
			return "exile"
		"deck":
			return "deck"
		"hand":
			return "hand"
	return zone_name


static func _make_vdivider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(0.22, 0.26, 0.32, 0.7)
	line.custom_minimum_size = Vector2(1, 0)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func make_section(
	arena,
	zone_id: String,
	title: String,
	hint: String,
	min_width: float,
	scrollable: bool,
	horizontal: bool,
	show_hint: bool = true
) -> Dictionary:
	var panel := UiDropZone.new()
	panel.configure(zone_id, Callable(arena, "_validate_drop_zone"))
	panel.theme_type_variation = "SectionLane"
	panel.size_flags_horizontal = Control.SIZE_FILL if min_width > 0.0 else Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(min_width, 0)
	panel.tooltip_text = "%s - %s" % [title.capitalize(), hint]
	panel.payload_dropped.connect(arena._on_zone_dropped)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 1)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(vbox)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 3)
	vbox.add_child(head)
	var accent := ColorRect.new()
	accent.color = Color(0.78, 0.6, 0.3, 0.8)
	accent.custom_minimum_size = Vector2(2, 0)
	accent.size_flags_vertical = Control.SIZE_EXPAND_FILL
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(accent)
	var title_label := UiTheme.label_heading(title, 10, UiTheme.AMBER_BRIGHT)
	head.add_child(title_label)
	var hint_label := UiTheme.label(hint, 8, UiTheme.TEXT_DIM)
	hint_label.clip_text = true
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.visible = show_hint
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
	panel.custom_minimum_size = Vector2(0, CENTER_BAR_HEIGHT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	var turn_lamp := ColorRect.new()
	turn_lamp.color = UiTokensScript.MATERIAL_STEEL
	turn_lamp.custom_minimum_size = Vector2(4, 18)
	turn_lamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	turn_lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(turn_lamp)
	arena._turn_lamp = turn_lamp
	var turn_label := UiTheme.label_mono("TURN 1", 16, UiTheme.AMBER_BRIGHT)
	turn_label.custom_minimum_size = Vector2(76, 0)
	turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(turn_label)
	arena._turn_label = turn_label
	var initiative_label := UiTheme.label_mono("", 10, UiTheme.TEAL)
	initiative_label.visible = false
	initiative_label.clip_text = true
	initiative_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	initiative_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(initiative_label)
	arena._initiative_label = initiative_label
	var steps_row := HBoxContainer.new()
	steps_row.add_theme_constant_override("separation", 3)
	steps_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(steps_row)
	var step_defs: Array[Dictionary] = UiPresenter.phase_step_states(1)
	var step_nodes: Array[Dictionary] = []
	for step in step_defs:
		var step_panel := PanelContainer.new()
		step_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var label_node := UiTheme.label_heading(str(step.get("name", "")).to_upper(), 10, UiTheme.TEXT_DIM)
		label_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		step_panel.add_child(label_node)
		steps_row.add_child(step_panel)
		step_nodes.append({"phase": int(step.get("phase", 0)), "panel": step_panel, "label": label_node})
	arena._step_nodes = step_nodes
	var seal := UiCharterSeal.new()
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(seal)
	arena._charter_seal = seal
	var center_status := UiTheme.label("", 12, UiTheme.TEXT_MUTED)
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
	play_zone.custom_minimum_size = Vector2(132, 26)
	play_zone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	play_zone.tooltip_text = (
		"Drop any card or Doctrine here to play/activate it " + "(auto-picks the first legal target if needed)"
	)
	play_zone.add_theme_stylebox_override(
		"panel", UiTheme.panel_style(Color(0.1, 0.075, 0.045, 0.95), UiTheme.EMBER, 2, 1, 2)
	)
	play_zone.payload_dropped.connect(arena._on_zone_dropped)
	var play_label := UiTheme.label_heading("DROP TO PLAY", 10, UiTheme.AMBER_BRIGHT)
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
	panel.custom_minimum_size = Vector2(0, HAND_PANEL_HEIGHT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var tag_column := VBoxContainer.new()
	tag_column.add_theme_constant_override("separation", -2)
	tag_column.alignment = BoxContainer.ALIGNMENT_CENTER
	tag_column.custom_minimum_size = Vector2(64, 0)
	row.add_child(tag_column)
	var tag_title := UiTheme.label_heading("HAND", 10, UiTheme.AMBER)
	tag_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_column.add_child(tag_title)
	var tag_count := UiTheme.label_mono("0 cards", 10, UiTheme.TEXT_DIM)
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
	hand_box.add_theme_constant_override("separation", 4)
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
	dim.color = Color(0.016, 0.022, 0.032, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var panel := UiTheme.panel("GameOverPanel")
	panel.custom_minimum_size = Vector2(460, 0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var folio_tag := UiTheme.label_heading("MATCH RECORD FOLIO", 10, UiTheme.TEXT_DIM)
	folio_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(folio_tag)
	var title := UiTheme.label_serif("VICTORY", 34, UiTheme.AMBER_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	arena._gameover_title = title
	var result := UiTheme.label("RESULT", 15, UiTheme.TEXT)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(result)
	arena._gameover_result = result
	var subtitle := UiTheme.label_mono("", 12, UiTheme.TEXT_MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	arena._gameover_subtitle = subtitle
	var folio_note := UiTheme.label_serif("The charter remains contested.", 13, UiTheme.TEXT_MUTED)
	folio_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(folio_note)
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
