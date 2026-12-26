class_name UiArenaView
extends Control
## Arena-style in-match board built from PlayerView snapshots (no rules).

signal card_clicked(instance_id: int)
signal doctrine_clicked(seat: int)
signal new_match_requested
signal setup_requested

const UiTheme = preload("res://src/ui/theme.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")

const FACTION_IDS: Array[String] = ["industry", "military", "commerce", "government", "underworld"]
const ZOOM_SIZE := Vector2(252, 352)
const MAX_MINI_OPS := 4

var _content: Dictionary = {}
var _cards: Dictionary = {}
var _view: Dictionary = {}
var _human_seat: int = 0
var _selected_instance_id: int = -1
var _selected_doctrine_seat: int = -1
var _playable_cards: Dictionary = {}
var _playable_doctrines: Dictionary = {}
var _attack_targets: Dictionary = {}
var _blocking: Dictionary = {}
var _attack_selection: Dictionary = {}
var _block_selection: Dictionary = {}

var _root_box: VBoxContainer
var _opponent: Dictionary = {}
var _player: Dictionary = {}
var _hand_box: HBoxContainer
var _hand_scroll: ScrollContainer
var _turn_label: Label
var _center_status: Label
var _step_nodes: Array[Dictionary] = []
var _zoom_widget: UiCardWidget
var _gameover_layer: Control
var _gameover_title: Label
var _gameover_result: Label
var _gameover_subtitle: Label
var _gameover_dismissed: bool = false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = false
	resized.connect(_place_zoom)
	_build_layout()


func update_view(
	view: Dictionary,
	cards: Dictionary,
	content: Dictionary,
	human_seat: int,
	selected_instance: int,
	selected_doctrine: int,
	legal_actions: Array,
	attack_selection: Dictionary,
	block_selection: Dictionary
) -> void:
	_zoom_widget.visible = false
	_view = view if view is Dictionary else {}
	_cards = cards if cards is Dictionary else {}
	_content = content if content is Dictionary else {}
	_human_seat = human_seat
	_selected_instance_id = selected_instance
	_selected_doctrine_seat = selected_doctrine
	_attack_selection = attack_selection
	_block_selection = block_selection
	var playable := UiActionContext.playable_ids(legal_actions, _view)
	_playable_cards = {}
	for raw_id in playable.get("cards", []):
		_playable_cards[int(raw_id)] = true
	_playable_doctrines = {}
	for raw_seat in playable.get("doctrines", []):
		_playable_doctrines[int(raw_seat)] = true
	var flags := UiActionContext.combat_card_flags(_view, _attack_selection, _block_selection)
	_attack_targets = flags.get("attack_targets", {})
	_blocking = flags.get("blocking", {})
	if _view.is_empty():
		_render_empty()
		return
	var player_seats: Array[int] = []
	var raw_players = _view.get("players", [])
	if raw_players is Array:
		for raw_player in raw_players:
			if raw_player is Dictionary:
				player_seats.append(int((raw_player as Dictionary).get("seat", -1)))
	for seat in player_seats:
		if seat != human_seat:
			_update_seat(_opponent, _view, cards, content, seat, false)
	_update_seat(_player, _view, cards, content, human_seat, true)
	_update_center(_view, cards, human_seat)
	_update_hand(_find_player(_view, human_seat))
	_update_gameover(_view)


func reset_for_new_match() -> void:
	_gameover_dismissed = false
	_gameover_layer.visible = false
	_zoom_widget.visible = false


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 2)
	margin.add_theme_constant_override("margin_right", 2)
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_bottom", 0)
	add_child(margin)
	_root_box = VBoxContainer.new()
	_root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_box.add_theme_constant_override("separation", 3)
	margin.add_child(_root_box)
	_opponent = _build_player_bar("OPPONENT")
	_root_box.add_child(_opponent["panel"])
	_opponent["field"] = _build_field_panel()
	_root_box.add_child(_opponent["field"])
	_root_box.add_child(_build_center_bar())
	_player = _build_player_bar("YOU")
	_player["field"] = _build_field_panel()
	_root_box.add_child(_player["field"])
	_root_box.add_child(_player["panel"])
	_root_box.add_child(_build_hand_panel())
	_build_zoom()
	_build_gameover_layer()


func _build_player_bar(role_text: String) -> Dictionary:
	var panel := UiTheme.panel("BarPanel")
	panel.custom_minimum_size = Vector2(0, 42)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	panel.add_child(row)
	var emblem := UiEmblem.new()
	emblem.custom_minimum_size = Vector2(28, 28)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(emblem)
	var name_column := VBoxContainer.new()
	name_column.add_theme_constant_override("separation", -2)
	name_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_column)
	var role_label := UiTheme.label(role_text, 9, UiTheme.TEXT_DIM)
	name_column.add_child(role_label)
	var name_label := UiTheme.label("Player", 15, UiTheme.TEXT)
	name_label.clip_text = true
	name_label.custom_minimum_size = Vector2(132, 0)
	name_column.add_child(name_label)
	var life_box := HBoxContainer.new()
	life_box.add_theme_constant_override("separation", 4)
	life_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(life_box)
	var life_caption := UiTheme.label("LIFE", 9, UiTheme.TEXT_DIM)
	life_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	life_box.add_child(life_caption)
	var life_label := UiTheme.label("30", 25, UiTheme.TEXT)
	life_label.custom_minimum_size = Vector2(38, 0)
	life_box.add_child(life_label)
	var resources := HBoxContainer.new()
	resources.add_theme_constant_override("separation", 4)
	resources.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(resources)
	var counts_label := UiTheme.label("", 12, UiTheme.TEXT_MUTED)
	counts_label.clip_text = true
	counts_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	counts_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	counts_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(counts_label)
	var status_label := UiTheme.label("", 11, UiTheme.TEXT_DIM)
	status_label.custom_minimum_size = Vector2(78, 0)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(status_label)
	return {
		"panel": panel,
		"row": row,
		"emblem": emblem,
		"role": role_label,
		"name": name_label,
		"life": life_label,
		"resources": resources,
		"counts": counts_label,
		"status": status_label,
	}


func _build_field_panel() -> PanelContainer:
	var panel := UiTheme.panel("FieldPanel")
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return panel


func _build_center_bar() -> PanelContainer:
	var panel := UiTheme.panel("BarPanel")
	panel.custom_minimum_size = Vector2(0, 44)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	_turn_label = UiTheme.label("TURN 1", 15, UiTheme.AMBER_BRIGHT)
	_turn_label.custom_minimum_size = Vector2(82, 0)
	_turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_turn_label)
	var steps_row := HBoxContainer.new()
	steps_row.add_theme_constant_override("separation", 3)
	steps_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(steps_row)
	var step_defs: Array[Dictionary] = UiPresenter.phase_step_states(1)
	for step in step_defs:
		var step_panel := PanelContainer.new()
		step_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var label_node := UiTheme.label(str(step.get("name", "")).to_upper(), 10, UiTheme.TEXT_DIM)
		label_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		step_panel.add_child(label_node)
		steps_row.add_child(step_panel)
		_step_nodes.append({"phase": int(step.get("phase", 0)), "panel": step_panel, "label": label_node})
	_center_status = UiTheme.label("", 12, UiTheme.TEXT_MUTED)
	_center_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_center_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_center_status.clip_text = true
	row.add_child(_center_status)
	return panel


func _build_hand_panel() -> PanelContainer:
	var panel := UiTheme.panel("FieldPanel")
	panel.custom_minimum_size = Vector2(0, 196)
	_hand_scroll = ScrollContainer.new()
	_hand_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_hand_scroll)
	_hand_box = HBoxContainer.new()
	_hand_box.add_theme_constant_override("separation", 0)
	_hand_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_hand_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hand_scroll.add_child(_hand_box)
	return panel


func _build_zoom() -> void:
	_zoom_widget = UiCardWidget.new()
	_zoom_widget.configure({}, {}, -1, UiCardWidget.Mode.ZOOM, {})
	_zoom_widget.size = ZOOM_SIZE
	_zoom_widget.z_index = 60
	_zoom_widget.visible = false
	add_child(_zoom_widget)
	_place_zoom()


func _place_zoom() -> void:
	if _zoom_widget == null:
		return
	var y := maxf(6.0, (size.y - ZOOM_SIZE.y) * 0.5)
	_zoom_widget.position = Vector2(8, y)
	_zoom_widget.size = ZOOM_SIZE


func _build_gameover_layer() -> void:
	_gameover_layer = Control.new()
	_gameover_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameover_layer.z_index = 70
	_gameover_layer.visible = false
	add_child(_gameover_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.035, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_gameover_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameover_layer.add_child(center)
	var panel := UiTheme.panel("GameOverPanel")
	panel.custom_minimum_size = Vector2(420, 0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	_gameover_title = UiTheme.label("VICTORY", 34, UiTheme.AMBER_BRIGHT)
	_gameover_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_gameover_title)
	_gameover_result = UiTheme.label("RESULT", 15, UiTheme.TEXT)
	_gameover_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameover_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_gameover_result)
	_gameover_subtitle = UiTheme.label("", 12, UiTheme.TEXT_MUTED)
	_gameover_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_gameover_subtitle)
	column.add_child(UiTheme.divider())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	var new_match_button := UiTheme.button("New Match", "PrimaryButton")
	new_match_button.add_theme_font_size_override("font_size", 15)
	new_match_button.pressed.connect(func(): new_match_requested.emit())
	buttons.add_child(new_match_button)
	var setup_button := UiTheme.button("Match Setup", "SecondaryButton")
	setup_button.pressed.connect(func(): setup_requested.emit())
	buttons.add_child(setup_button)
	var view_board_button := UiTheme.button("View Board", "GhostButton")
	view_board_button.pressed.connect(_on_view_board_pressed)
	buttons.add_child(view_board_button)


func _render_empty() -> void:
	for side in [_opponent, _player]:
		_clear(side["field"])
		side["field"].add_child(UiTheme.label("No match yet.", 13, UiTheme.TEXT_DIM))
		side["name"].text = "—"
		side["life"].text = "—"
		_clear(side["resources"])
		side["counts"].text = ""
		side["status"].text = ""
	_turn_label.text = "TURN —"
	_center_status.text = "Open Match Setup to begin."
	_center_status.tooltip_text = _center_status.text
	_clear(_hand_box)
	_hand_box.add_child(UiTheme.label("No match.", 13, UiTheme.TEXT_DIM))
	_gameover_layer.visible = false
	_zoom_widget.visible = false


func _update_seat(
	nodes: Dictionary, view: Dictionary, cards: Dictionary, content: Dictionary, seat: int, is_human: bool
) -> void:
	var player := _find_player(view, seat)
	if player.is_empty():
		return
	var faction := str(player.get("primary_faction", ""))
	var accent := UiPresenter.faction_color(faction)
	nodes["emblem"].configure(faction, accent)
	var display_name := str(player.get("name", "P%d" % seat))
	if faction != "":
		nodes["name"].text = "%s  ·  %s" % [display_name, faction.capitalize()]
	else:
		nodes["name"].text = display_name
	nodes["name"].add_theme_color_override("font_color", accent.lightened(0.32))
	var life := int(player.get("life", 0))
	nodes["life"].text = str(life)
	nodes["life"].add_theme_color_override("font_color", UiTheme.RED if life <= 5 else UiTheme.TEXT)
	_update_resources(nodes["resources"], player)
	var zones_raw = player.get("zones", {})
	var zones: Dictionary = zones_raw if zones_raw is Dictionary else {}
	var counts := (
		"Deck %d · Hand %d · Discard %d · Ops %d"
		% [
			_zone_count(zones, "deck"),
			_zone_count(zones, "hand"),
			_zone_count(zones, "discard_pile"),
			_zone_count(zones, "operation_zone"),
		]
	)
	var processing := _zone_count(zones, "processing_zone")
	if processing > 0:
		counts += " · Processing %d" % processing
	nodes["counts"].text = counts
	nodes["counts"].tooltip_text = counts
	var active_seat := int(view.get("active_seat", -1))
	var deciding := UiActionView.deciding_seat_for_view(view)
	var raw_pending = view.get("pending_decision", {})
	var has_pending: bool = raw_pending is Dictionary and not (raw_pending as Dictionary).is_empty()
	var status_text := "WAITING"
	var status_color := UiTheme.TEXT_DIM
	if int(player.get("status", 0)) != 0:
		status_text = "ELIMINATED"
		status_color = UiTheme.RED
	elif deciding == seat and has_pending:
		status_text = "DECIDING"
		status_color = UiTheme.AMBER_BRIGHT
	elif active_seat == seat:
		status_text = "YOUR TURN" if is_human else "ACTIVE TURN"
		status_color = UiTheme.TEAL
	nodes["status"].text = status_text
	nodes["status"].add_theme_color_override("font_color", status_color)
	_populate_field(nodes["field"], player, seat, cards, content, is_human)


func _update_resources(box: HBoxContainer, player: Dictionary) -> void:
	_clear(box)
	var raw_resources = player.get("resources", {})
	if not (raw_resources is Dictionary):
		box.add_child(UiTheme.label("No resources", 11, UiTheme.TEXT_DIM))
		return
	var resources: Dictionary = raw_resources
	var added := 0
	for faction in FACTION_IDS:
		var raw = resources.get(faction, null)
		if not (raw is Dictionary):
			continue
		var capacity := int((raw as Dictionary).get("capacity", 0))
		var available := int((raw as Dictionary).get("available", 0))
		if capacity <= 0 and available <= 0:
			continue
		var color := UiPresenter.faction_color(faction)
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override(
			"panel",
			UiTheme.panel_style(Color(color.r, color.g, color.b, 0.14), Color(color.r, color.g, color.b, 0.55), 4, 1, 4)
		)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var label_node := UiTheme.label(
			"%s %d/%d" % [faction.substr(0, 3).to_upper(), available, capacity], 11, color.lightened(0.25)
		)
		chip.add_child(label_node)
		box.add_child(chip)
		added += 1
	if added == 0:
		box.add_child(UiTheme.label("No resources", 11, UiTheme.TEXT_DIM))


func _populate_field(
	field_panel: PanelContainer, player: Dictionary, seat: int, cards: Dictionary, content: Dictionary, _is_human: bool
) -> void:
	_clear(field_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field_panel.add_child(row)
	var zones_raw = player.get("zones", {})
	var zones: Dictionary = zones_raw if zones_raw is Dictionary else {}
	var leader_card := _leader_card_in_zone(player, zones, cards)
	if not leader_card.is_empty():
		row.add_child(
			_make_board_widget(
				leader_card,
				_card_def(leader_card, content),
				int(leader_card.get("instance_id", -1)) == _selected_instance_id
			)
		)
	row.add_child(_make_doctrine_widget(player, seat, content))
	_add_operation_cards(row, zones, content, seat)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 2)
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(cards_row)
	var battlefield := _zone_cards(zones, "battlefield")
	var shown := 0
	for raw_card in battlefield:
		if not (raw_card is Dictionary):
			continue
		var card: Dictionary = raw_card
		var iid := int(card.get("instance_id", -1))
		cards_row.add_child(_make_board_widget(card, _card_def(card, content), iid == _selected_instance_id))
		shown += 1
	if shown == 0:
		var empty_label := UiTheme.label("Battlefield empty", 12, UiTheme.TEXT_DIM)
		empty_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		empty_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cards_row.add_child(empty_label)


func _leader_card_in_zone(player: Dictionary, zones: Dictionary, cards: Dictionary) -> Dictionary:
	var raw_leader = player.get("leader", {})
	var leader_iid := int((raw_leader as Dictionary).get("instance_id", -1)) if raw_leader is Dictionary else -1
	if leader_iid < 0:
		return {}
	for raw_card in _zone_cards(zones, "leader_zone"):
		if raw_card is Dictionary and int((raw_card as Dictionary).get("instance_id", -1)) == leader_iid:
			return raw_card
	if cards.has(str(leader_iid)):
		var card: Dictionary = cards[str(leader_iid)]
		if str(card.get("zone", "")) == "leader_zone":
			return card
	return {}


func _make_board_widget(card: Dictionary, card_def: Dictionary, is_selected: bool) -> UiCardWidget:
	var iid := int(card.get("instance_id", -1))
	var widget := UiCardWidget.new()
	var context := _badge_context(iid)
	(
		widget
		. configure(
			card,
			card_def,
			iid,
			UiCardWidget.Mode.BATTLEFIELD,
			{
				"selected": is_selected,
				"playable": _playable_cards.has(iid),
				"clickable": true,
				"badge_context": context,
			}
		)
	)
	widget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	widget.clicked.connect(_on_widget_clicked.bind(-1))
	widget.hover_changed.connect(_on_widget_hover.bind(card, card_def, false))
	return widget


func _make_doctrine_widget(player: Dictionary, seat: int, content: Dictionary) -> UiCardWidget:
	var raw_doctrine = player.get("doctrine", {})
	var doctrine_id := str((raw_doctrine as Dictionary).get("id", "")) if raw_doctrine is Dictionary else ""
	var doctrine_def := _def_from_content(content, "doctrines_by_id", doctrine_id)
	var faction := str(player.get("primary_faction", ""))
	var fake_card := UiCardPresentation.doctrine_card(doctrine_def, faction)
	if doctrine_def.is_empty():
		fake_card["name"] = "No Doctrine"
	var used := false
	var raw_turn = player.get("turn", {})
	if raw_turn is Dictionary:
		used = bool((raw_turn as Dictionary).get("doctrine_activated", false))
	var widget := UiCardWidget.new()
	(
		widget
		. configure(
			fake_card,
			doctrine_def,
			-2 - seat,
			UiCardWidget.Mode.BATTLEFIELD,
			{
				"selected": _selected_doctrine_seat == seat,
				"playable": _playable_doctrines.has(seat),
				"clickable": not doctrine_def.is_empty(),
				"badge_context": {"used": used},
			}
		)
	)
	widget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	widget.clicked.connect(_on_widget_clicked.bind(seat))
	widget.hover_changed.connect(_on_widget_hover.bind(fake_card, doctrine_def, false))
	return widget


func _add_operation_cards(row: HBoxContainer, zones: Dictionary, content: Dictionary, seat: int) -> void:
	var operations := _zone_cards(zones, "operation_zone")
	if operations.is_empty():
		return
	var is_own := seat == _human_seat
	var shown := 0
	for raw_op in operations:
		if shown >= MAX_MINI_OPS:
			break
		if not (raw_op is Dictionary):
			continue
		var op: Dictionary = raw_op
		var iid := int(op.get("instance_id", -1))
		var known := is_own and iid >= 0
		var synth: Dictionary = op if known else {}
		var def: Dictionary = _card_def(op, content) if known else {}
		var widget := UiCardWidget.new()
		var hidden: bool = not known
		widget.configure(
			synth,
			def,
			iid if known else -100 - shown,
			UiCardWidget.Mode.MINI,
			{"face_down": true, "hidden": hidden, "clickable": false}
		)
		widget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		widget.hover_changed.connect(_on_widget_hover.bind(synth, def, hidden))
		row.add_child(widget)
		shown += 1
	if operations.size() > MAX_MINI_OPS:
		var more := UiTheme.label("+%d" % (operations.size() - MAX_MINI_OPS), 11, UiTheme.TEXT_DIM)
		more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(more)


func _update_center(view: Dictionary, cards: Dictionary, human_seat: int) -> void:
	var phase := int(view.get("phase", 0))
	_turn_label.text = "TURN %d" % int(view.get("turn_number", 0))
	var states := UiPresenter.phase_step_states(phase)
	for step in _step_nodes:
		var state := "upcoming"
		for info in states:
			if int(info.get("phase", 0)) == int(step.get("phase", 0)):
				state = str(info.get("state", "upcoming"))
				break
		var panel: PanelContainer = step["panel"]
		var label_node: Label = step["label"]
		var style := UiTheme.panel_style(Color(0.055, 0.063, 0.08, 0.9), Color(0.16, 0.18, 0.22, 1), 4, 1, 0)
		var text_color := UiTheme.TEXT_DIM
		match state:
			"active":
				style = UiTheme.panel_style(Color(0.9, 0.64, 0.26, 0.95), UiTheme.AMBER_BRIGHT, 4, 1, 0)
				text_color = UiTheme.INK
			"done":
				style = UiTheme.panel_style(Color(0.1, 0.13, 0.15, 0.9), Color(0.3, 0.55, 0.48, 0.6), 4, 1, 0)
				text_color = Color(0.6, 0.78, 0.72, 0.9)
			_:
				pass
		style.content_margin_left = 7
		style.content_margin_right = 7
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		panel.add_theme_stylebox_override("panel", style)
		label_node.add_theme_color_override("font_color", text_color)
	var deciding := UiActionView.deciding_seat_for_view(view)
	var raw_pending = view.get("pending_decision", {})
	var pending: Dictionary = raw_pending if raw_pending is Dictionary else {}
	var status_text := ""
	var status_color := UiTheme.TEXT_MUTED
	if bool(view.get("game_over", false)):
		status_text = "Match complete"
	elif not pending.is_empty():
		status_text = UiPresenter.pending_prompt(pending)
		status_color = UiTheme.AMBER_BRIGHT if deciding == human_seat else UiTheme.TEXT_MUTED
	else:
		status_text = "Your move — %s" % UiPresenter.phase_name(phase).capitalize()
		if deciding != human_seat:
			status_text = "Opponent is acting — %s" % UiPresenter.phase_name(phase).capitalize()
		else:
			status_color = Color(0.75, 0.92, 0.82, 1)
	var combat_text := CombatUI.combat_summary(view, cards, human_seat, _attack_selection, _block_selection)
	if combat_text != "" and not bool(view.get("game_over", false)):
		status_text = combat_text
		status_color = UiTheme.AMBER_BRIGHT if deciding == human_seat else UiTheme.TEXT_MUTED
	_center_status.text = _shorten_status(status_text)
	_center_status.tooltip_text = status_text
	_center_status.add_theme_color_override("font_color", status_color)


func _shorten_status(text: String) -> String:
	if text.length() <= 78:
		return text
	var cutoff := text.substr(0, 75)
	var space_index := cutoff.rfind(" ")
	if space_index > 30:
		cutoff = cutoff.substr(0, space_index)
	return cutoff.strip_edges() + "..."


func _update_hand(player: Dictionary) -> void:
	_clear(_hand_box)
	if player.is_empty():
		_hand_box.add_child(UiTheme.label("No hand.", 13, UiTheme.TEXT_DIM))
		return
	var zones_raw = player.get("zones", {})
	var zones: Dictionary = zones_raw if zones_raw is Dictionary else {}
	var hand_cards := _zone_cards(zones, "hand")
	if hand_cards.is_empty():
		_hand_box.add_child(UiTheme.label("No cards in hand.", 13, UiTheme.TEXT_DIM))
		return
	for raw_card in hand_cards:
		if not (raw_card is Dictionary):
			continue
		var card: Dictionary = raw_card
		var iid := int(card.get("instance_id", -1))
		var card_def := _card_def(card, _content)
		var widget := UiCardWidget.new()
		(
			widget
			. configure(
				card,
				card_def,
				iid,
				UiCardWidget.Mode.HAND,
				{
					"selected": iid == _selected_instance_id,
					"playable": _playable_cards.has(iid),
					"clickable": true,
				}
			)
		)
		widget.clicked.connect(_on_widget_clicked.bind(-1))
		widget.hover_changed.connect(_on_widget_hover.bind(card, card_def, false))
		_hand_box.add_child(widget)


func _update_gameover(view: Dictionary) -> void:
	if not bool(view.get("game_over", false)):
		_gameover_layer.visible = false
		_gameover_dismissed = false
		return
	if _gameover_dismissed:
		_gameover_layer.visible = false
		return
	var is_draw := bool(view.get("is_draw", false))
	var winner := int(view.get("winner_seat", -1))
	var turn := int(view.get("turn_number", 0))
	var over := UiPresenter.game_over_text(is_draw, winner, _human_seat, turn)
	var title_text := "VICTORY"
	if is_draw:
		title_text = "DRAW"
	elif winner != _human_seat:
		title_text = "DEFEAT"
	_gameover_title.text = title_text
	_gameover_title.add_theme_color_override("font_color", over.get("color", UiTheme.AMBER))
	_gameover_result.text = str(over.get("text", "GAME OVER"))
	_gameover_subtitle.text = "Turn %d  ·  Seed %d" % [turn, int(view.get("seed", 0))]
	_gameover_layer.visible = true


func _on_view_board_pressed() -> void:
	_gameover_dismissed = true
	_gameover_layer.visible = false


func _badge_context(instance_id: int) -> Dictionary:
	var context := {}
	var key := str(instance_id)
	if _attack_targets.has(key):
		context["attack_target"] = int(_attack_targets[key])
	if _blocking.has(key):
		context["blocking"] = true
	return context


func _on_widget_clicked(instance_id: int, doctrine_seat: int) -> void:
	if doctrine_seat >= 0:
		doctrine_clicked.emit(doctrine_seat)
	elif instance_id >= 0:
		card_clicked.emit(instance_id)


func _on_widget_hover(_instance_id: int, hovered: bool, card: Dictionary, card_def: Dictionary, hidden: bool) -> void:
	if not hovered:
		_zoom_widget.visible = false
		return
	_show_zoom(card, card_def, hidden)


func _show_zoom(card: Dictionary, card_def: Dictionary, hidden: bool) -> void:
	_zoom_widget.configure(
		card if not hidden else {},
		card_def if not hidden else {},
		-1,
		UiCardWidget.Mode.ZOOM,
		{"face_down": hidden, "hidden": hidden}
	)
	_place_zoom()
	_zoom_widget.visible = true
	_zoom_widget.queue_redraw()


func _find_player(view: Dictionary, seat: int) -> Dictionary:
	var raw_players = view.get("players", [])
	if raw_players is Array:
		for raw in raw_players:
			if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) == seat:
				return raw
	var raw_you = view.get("you", null)
	if raw_you is Dictionary and int((raw_you as Dictionary).get("seat", -1)) == seat:
		return raw_you
	return {}


func _zone_cards(zones: Dictionary, zone_name: String) -> Array:
	var raw_zone = zones.get(zone_name, {})
	if raw_zone is Dictionary:
		var raw_cards = (raw_zone as Dictionary).get("cards", [])
		return raw_cards if raw_cards is Array else []
	if raw_zone is Array:
		return raw_zone
	return []


func _zone_count(zones: Dictionary, zone_name: String) -> int:
	var raw_zone = zones.get(zone_name, {})
	if raw_zone is Dictionary:
		if (raw_zone as Dictionary).has("count"):
			return int((raw_zone as Dictionary).get("count", 0))
		var raw_cards = (raw_zone as Dictionary).get("cards", [])
		return (raw_cards as Array).size() if raw_cards is Array else 0
	if raw_zone is Array:
		return (raw_zone as Array).size()
	return 0


func _def_from_content(content: Dictionary, map_key: String, id: String) -> Dictionary:
	if id == "":
		return {}
	var raw_map = content.get(map_key, {})
	if raw_map is Dictionary:
		var raw_def = (raw_map as Dictionary).get(id, null)
		if raw_def is Dictionary:
			return raw_def
	return {}


func _card_def(card: Dictionary, content: Dictionary) -> Dictionary:
	var card_id := str(card.get("card_id", ""))
	if card_id == "":
		return {}
	if str(card.get("kind", "")) == "leader":
		return _def_from_content(content, "leaders_by_id", card_id)
	if str(card.get("kind", "")) == "doctrine":
		return _def_from_content(content, "doctrines_by_id", card_id)
	return _def_from_content(content, "cards_by_id", card_id)


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
