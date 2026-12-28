class_name UiArenaView
extends Control
## Arena-style in-match board built from PlayerView snapshots (no rules).
## Each side has dedicated Leader, Doctrine, Resources, Zones, Operations, Units, and
## Infrastructure sections. Cards/Doctrines can be dragged onto valid sections or targets.

signal card_clicked(instance_id: int)
signal doctrine_clicked(seat: int)
signal pile_clicked(zone_name: String, prefix: String)
signal new_match_requested
signal setup_requested
signal action_dropped(action: Dictionary)
signal drop_message(text: String)
signal submit_attacks_requested
signal submit_blocks_requested
signal clear_combat_selection_requested
signal attack_stage_requested(instance_id: int, target_seat: int)
signal block_stage_requested(blocker_id: int, attacker_id: int)
signal decision_reopen_requested

const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiCharterSeal = preload("res://src/ui/charter_seal.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")
const UiDragDrop = preload("res://src/ui/drag_drop.gd")
const UiDropZone = preload("res://src/ui/drop_zone.gd")
const UiArenaLayout = preload("res://src/ui/arena_layout.gd")
const UiArenaPiles = preload("res://src/ui/arena_piles.gd")
const UiArenaFeedback = preload("res://src/ui/arena_feedback.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiCounterBadges = preload("res://src/ui/counter_badges.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")

const RESOURCE_CHIP_IDS: Array[String] = ["industry", "military", "commerce", "government", "underworld", "generic"]
const ZOOM_SIZE := Vector2(400, 560)
const MAX_MINI_OPS := 8
const SECTION_NODE_KEYS: Array[String] = ["leader", "doctrine", "resources", "operations", "units", "infrastructure"]

var _content: Dictionary = {}
var _cards: Dictionary = {}
var _view: Dictionary = {}
var _legal_actions: Array = []
var _human_seat: int = 0
var _selected_instance_id: int = -1
var _selected_doctrine_seat: int = -1
var _playable_cards: Dictionary = {}
var _playable_doctrines: Dictionary = {}
var _attack_targets: Dictionary = {}
var _blocking: Dictionary = {}
var _attack_selection: Dictionary = {}
var _block_selection: Dictionary = {}
var _decision_minimized: bool = false
var _interactive: bool = false
var _drop_feedback: String = ""
var _ui_scale: float = 1.0
var _last_update_args: Array = []
var _resize_queued: bool = false

var _root_box: VBoxContainer
var _opponent: Dictionary = {}
var _player: Dictionary = {}
var _hand_box: HBoxContainer
var _hand_scroll: ScrollContainer
var _hand_count_label: Label
var _turn_label: Label
var _turn_lamp: ColorRect
var _charter_seal: UiCharterSeal
var _initiative_label: Label
var _center_status: Label
var _primary_box: HBoxContainer
var _play_zone: UiDropZone
var _play_zone_label: Label
var _step_nodes: Array[Dictionary] = []
var _fx_layer: Control
var _card_widgets: Dictionary = {}
var _doctrine_widgets: Dictionary = {}
var _prev_widget_centers: Dictionary = {}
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
	resized.connect(_on_resized)
	_build_layout()


func _on_resized() -> void:
	if _resize_queued:
		return
	_resize_queued = true
	call_deferred("_apply_resize")


func _apply_resize() -> void:
	_resize_queued = false
	var new_scale := UiArenaLayout.compute_ui_scale(self)
	if absf(new_scale - _ui_scale) > 0.005:
		_ui_scale = new_scale
		if _last_update_args.size() == 10:
			update_view(
				_last_update_args[0],
				_last_update_args[1],
				_last_update_args[2],
				int(_last_update_args[3]),
				int(_last_update_args[4]),
				int(_last_update_args[5]),
				_last_update_args[6],
				_last_update_args[7],
				_last_update_args[8],
				bool(_last_update_args[9])
			)
			return
	_place_zoom()


func update_view(
	view: Dictionary,
	cards: Dictionary,
	content: Dictionary,
	human_seat: int,
	selected_instance: int,
	selected_doctrine: int,
	legal_actions: Array,
	attack_selection: Dictionary,
	block_selection: Dictionary,
	decision_minimized: bool = false
) -> void:
	UiArenaFeedback.capture_previous(self)
	_zoom_widget.visible = false
	_drop_feedback = ""
	_last_update_args = [
		view,
		cards,
		content,
		human_seat,
		selected_instance,
		selected_doctrine,
		legal_actions,
		attack_selection,
		block_selection,
		decision_minimized,
	]
	_ui_scale = UiArenaLayout.compute_ui_scale(self)
	_view = view if view is Dictionary else {}
	_cards = cards if cards is Dictionary else {}
	_content = content if content is Dictionary else {}
	_human_seat = human_seat
	_legal_actions = legal_actions if legal_actions is Array else []
	_selected_instance_id = selected_instance
	_selected_doctrine_seat = selected_doctrine
	_attack_selection = attack_selection
	_block_selection = block_selection
	_decision_minimized = decision_minimized
	var raw_pending = _view.get("pending_decision", {})
	_interactive = (
		not _view.is_empty()
		and not bool(_view.get("game_over", false))
		and UiActionView.can_seat_act_for_view(_view, _human_seat)
		and not (raw_pending is Dictionary and not (raw_pending as Dictionary).is_empty())
	)
	var playable := UiActionContext.playable_ids(_legal_actions, _view)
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
	var opponent_seat := UiDragDrop.other_seat(_view, _human_seat)
	if opponent_seat >= 0:
		_update_side(_opponent, _view, cards, content, opponent_seat, false)
	_update_side(_player, _view, cards, content, _human_seat, true)
	_update_center(_view, cards, _human_seat)
	_update_hand(_find_player(_view, _human_seat))
	_update_gameover(_view)


func reset_for_new_match() -> void:
	_gameover_dismissed = false
	_gameover_layer.visible = false
	_zoom_widget.visible = false
	_drop_feedback = ""
	UiArenaFeedback.clear(self)
	if _fx_layer != null:
		_clear(_fx_layer)


func play_action_feedback(events: Array) -> void:
	UiArenaFeedback.play(self, events)


func _build_layout() -> void:
	UiArenaLayout.build_root(self)


func _place_zoom() -> void:
	UiArenaLayout.place_zoom(self)


func _render_empty() -> void:
	for side in [_opponent, _player]:
		for node_key in SECTION_NODE_KEYS:
			var section := _section_for(side, node_key)
			_clear(section["content"])
			section["hint"].text = ""
		UiArenaPiles.reset_tiles(self, side)
		side["name"].text = "-"
		side["life"].text = "-"
		side["status"].text = ""
		side["status"].tooltip_text = ""
		UiArenaLayout.reset_side_badges(side)
	_turn_label.text = "TURN -"
	if _turn_lamp != null:
		_turn_lamp.color = UiTokensScript.MATERIAL_STEEL
	if _charter_seal != null:
		_charter_seal.configure(0)
	UiCounterBadges.apply_initiative_label(_initiative_label, {}, 0, {})
	_center_status.text = "Open Match Setup to begin."
	_center_status.tooltip_text = _center_status.text
	if _primary_box != null:
		_clear(_primary_box)
	_clear(_hand_box)
	_hand_box.add_child(UiTheme.label("No match.", 13, UiTheme.TEXT_DIM))
	if _hand_count_label != null:
		_hand_count_label.text = "0 cards"
	_gameover_layer.visible = false
	_zoom_widget.visible = false


func _update_side(
	nodes: Dictionary, view: Dictionary, cards: Dictionary, content: Dictionary, seat: int, is_human: bool
) -> void:
	var player := _find_player(view, seat)
	if player.is_empty():
		return
	var prefix := "player" if is_human else "opponent"
	var faction := str(player.get("primary_faction", ""))
	var accent := UiPresenter.faction_color(faction)
	nodes["emblem"].configure(faction, accent)
	if nodes.has("accent") and nodes["accent"] is ColorRect:
		(nodes["accent"] as ColorRect).color = accent if faction != "" else UiTokensScript.MATERIAL_STEEL
	var display_name := str(player.get("name", "P%d" % seat))
	if faction != "":
		nodes["name"].text = "%s - %s" % [display_name, faction.capitalize()]
	else:
		nodes["name"].text = display_name
	nodes["name"].add_theme_color_override("font_color", accent.lightened(0.32))
	var life := int(player.get("life", 0))
	nodes["life"].text = str(life)
	nodes["life"].add_theme_color_override("font_color", UiTheme.RED if life <= 5 else UiTheme.TEXT)
	UiArenaLayout.update_player_badges(nodes, player, view, _ui_scale)
	var active_seat := int(view.get("active_seat", -1))
	var raw_pending = view.get("pending_decision", {})
	var has_pending: bool = raw_pending is Dictionary and not (raw_pending as Dictionary).is_empty()
	var status_text := "WAITING"
	var status_color := UiTheme.TEXT_DIM
	if int(player.get("status", 0)) != 0:
		status_text = "ELIMINATED"
		status_color = UiTheme.RED
	elif has_pending and UiActionView.can_seat_act_for_view(view, seat):
		status_text = "DECIDING"
		status_color = UiTheme.AMBER_BRIGHT
	elif active_seat == seat:
		status_text = "YOUR TURN" if is_human else "ACTIVE TURN"
		status_color = UiTheme.GREEN.lightened(0.12)
	nodes["status"].text = status_text
	nodes["status"].add_theme_color_override("font_color", status_color)
	var elimination := UiCounterBadges.elimination_summary(player, view)
	nodes["status"].tooltip_text = (
		str(elimination.get("tooltip", ""))
		if bool(elimination.get("eliminated", false))
		else "Player status: %s" % status_text.capitalize()
	)
	var zones_raw = player.get("zones", {})
	var zones: Dictionary = zones_raw if zones_raw is Dictionary else {}
	_update_leader_section(nodes, player, zones, seat, cards, content, is_human)
	_update_doctrine_section(nodes, player, seat, content, is_human)
	_update_resources_section(nodes, player, prefix, is_human)
	UiArenaPiles.update_tiles(self, nodes, zones, is_human, content)
	_update_operations_section(nodes, zones, content, is_human)
	_update_battlefield_sections(nodes, zones, content, is_human)
	_apply_section_text_scale(nodes)


func _apply_section_text_scale(nodes: Dictionary) -> void:
	var title_size := maxi(10, int(round(10.0 * _ui_scale)))
	var hint_size := maxi(8, int(round(8.0 * _ui_scale)))
	for key in SECTION_NODE_KEYS:
		var section := _section_for(nodes, key)
		if section["title"] is Label:
			(section["title"] as Label).add_theme_font_size_override("font_size", title_size)
		if section["hint"] is Label:
			(section["hint"] as Label).add_theme_font_size_override("font_size", hint_size)
	UiArenaPiles.apply_text_scale(self, nodes, _ui_scale)


func _section_for(side: Dictionary, key: String) -> Dictionary:
	var area: Control = side["area"]
	var sections: Dictionary = area.get_meta("sections")
	return sections[key]


func _update_leader_section(
	nodes: Dictionary,
	player: Dictionary,
	zones: Dictionary,
	seat: int,
	cards: Dictionary,
	content: Dictionary,
	is_human: bool
) -> void:
	var section := _section_for(nodes, "leader")
	_clear(section["content"])
	var raw_leader = player.get("leader", {})
	var leader_iid := int((raw_leader as Dictionary).get("instance_id", -1)) if raw_leader is Dictionary else -1
	var leader_card: Dictionary = {}
	if leader_iid >= 0:
		for raw_card in _zone_cards(zones, "leader_zone"):
			if raw_card is Dictionary and int((raw_card as Dictionary).get("instance_id", -1)) == leader_iid:
				leader_card = raw_card
				break
		if leader_card.is_empty() and cards.has(str(leader_iid)):
			var candidate: Dictionary = cards[str(leader_iid)]
			if str(candidate.get("kind", "")) == "leader":
				leader_card = candidate
	if leader_card.is_empty():
		section["hint"].text = "empty"
		section["content"].add_child(UiTheme.label("-", 12, UiTheme.TEXT_DIM))
		return
	var zone := str(leader_card.get("zone", ""))
	if zone == "battlefield":
		section["hint"].text = "deployed in Units" if is_human else "in Units"
		var deployed_label := UiTheme.label_heading("DEPLOYED IN\nUNITS", 10, UiTheme.TEXT_MUTED)
		deployed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		section["content"].add_child(deployed_label)
		return
	section["hint"].text = "drag to deploy" if is_human else "ready"
	var def := _card_def(leader_card, content)
	var widget := _make_card_widget(leader_card, def, UiCardWidget.Mode.COMMAND, seat, is_human)
	section["content"].add_child(widget)


func _update_doctrine_section(
	nodes: Dictionary, player: Dictionary, seat: int, content: Dictionary, is_human: bool
) -> void:
	var section := _section_for(nodes, "doctrine")
	_clear(section["content"])
	var raw_doctrine = player.get("doctrine", {})
	var doctrine_id := str((raw_doctrine as Dictionary).get("id", "")) if raw_doctrine is Dictionary else ""
	var doctrine_def := _def_from_content(content, "doctrines_by_id", doctrine_id)
	var fake_card := UiCardPresentation.doctrine_card(doctrine_def, str(player.get("primary_faction", "")))
	if doctrine_def.is_empty():
		fake_card["name"] = "No Doctrine"
	var used := false
	var raw_turn = player.get("turn", {})
	if raw_turn is Dictionary:
		used = bool((raw_turn as Dictionary).get("doctrine_activated", false))
	var passive := not doctrine_def.is_empty() and not bool(fake_card.get("has_activated_ability", true))
	var widget := UiCardWidget.new()
	var payload: Dictionary = {}
	if is_human and _interactive and not doctrine_def.is_empty() and _playable_doctrines.has(seat):
		payload = UiDragDrop.doctrine_payload(seat, doctrine_def, "player")
	(
		widget
		. configure(
			fake_card,
			doctrine_def,
			-2 - seat,
			UiCardWidget.Mode.COMMAND,
			{
				"selected": _selected_doctrine_seat == seat,
				"playable": _playable_doctrines.has(seat),
				"clickable": not doctrine_def.is_empty(),
				"badge_context": {"used": used, "passive": passive},
				"drag_payload": payload,
				"drop_enabled": true,
				"drop_validator": Callable(self, "_validate_card_drop"),
				"scale": _ui_scale,
				"content": content,
			}
		)
	)
	widget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	widget.clicked.connect(_on_widget_clicked.bind(seat))
	widget.hover_changed.connect(_on_widget_hover.bind(fake_card, doctrine_def, false))
	widget.dropped_on.connect(_on_card_dropped)
	_doctrine_widgets[seat] = widget
	var hint_text := "passive"
	if not passive:
		hint_text = "used" if used else ("drag to activate" if is_human else "ready")
	section["hint"].text = hint_text
	section["content"].add_child(widget)


func _update_resources_section(nodes: Dictionary, player: Dictionary, prefix: String, is_human: bool) -> void:
	var section := _section_for(nodes, "resources")
	var box: BoxContainer = section["content"]
	_clear(box)
	if section.get("panel", null) is Control:
		(section["panel"] as Control).tooltip_text = (
			"Resources — per-turn faction capacity and mana (refreshes at this player's turn start; "
			+ "unspent mana does not carry over). Command and Leverage are banked on the player's banner "
			+ "in the BANKED slots, not here."
		)
	var can_process := is_human and _has_legal_action_type("process_card")
	var raw_turn = player.get("turn", {})
	var has_processed := raw_turn is Dictionary and bool((raw_turn as Dictionary).get("has_processed", false))
	if can_process:
		section["hint"].text = "drop Unit to process"
	elif has_processed:
		section["hint"].text = "processed this turn"
	else:
		section["hint"].text = "avail / cap"
	var raw_resources = player.get("resources", {})
	if not (raw_resources is Dictionary):
		box.add_child(UiTheme.label("No resources", 10, UiTheme.TEXT_DIM))
		return
	var resources: Dictionary = raw_resources
	var added := 0
	for resource_id in RESOURCE_CHIP_IDS:
		var raw = resources.get(resource_id, null)
		if not (raw is Dictionary):
			continue
		var capacity := int((raw as Dictionary).get("capacity", 0))
		var available := int((raw as Dictionary).get("available", 0))
		if capacity <= 0 and available <= 0:
			continue
		var color := UiPresenter.faction_color(resource_id)
		var chip := UiDropZone.new()
		var zone_id := "%s_resource:%s" % [prefix, resource_id]
		chip.configure(zone_id, Callable(self, "_validate_drop_zone"))
		chip.theme_type_variation = "ResourceChip"
		chip.custom_minimum_size = Vector2(128.0 * _ui_scale, 26.0 * _ui_scale)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var chip_border := Color(color.r, color.g, color.b, 0.75) if available > 0 else Color(0.24, 0.28, 0.34, 0.9)
		var chip_bg := Color(0.063, 0.082, 0.11, 0.96) if available > 0 else Color(0.035, 0.044, 0.057, 0.94)
		chip.add_theme_stylebox_override("panel", UiTheme.panel_style(chip_bg, chip_border, 2, 1, 2))
		chip.tooltip_text = UiPresenter.resource_chip_tooltip(resource_id, available, capacity, can_process)
		chip.payload_dropped.connect(_on_zone_dropped)
		var label_color := color.lightened(0.2) if available > 0 else UiTheme.TEXT_DIM
		var label_node := UiTheme.label_mono(
			"%s  %d/%d" % [resource_id.substr(0, 3).to_upper(), available, capacity],
			maxi(10, int(round(10.0 * _ui_scale))),
			label_color
		)
		label_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(label_node)
		box.add_child(chip)
		added += 1
	if added == 0:
		box.add_child(UiTheme.label("No resources", 10, UiTheme.TEXT_DIM))


func _update_operations_section(nodes: Dictionary, zones: Dictionary, content: Dictionary, is_human: bool) -> void:
	var section := _section_for(nodes, "operations")
	var box: HBoxContainer = section["content"]
	_clear(box)
	var operations := _zone_cards(zones, "operation_zone")
	if operations.is_empty():
		section["hint"].text = "none"
		box.add_child(UiTheme.label("No Operations set", 11, UiTheme.TEXT_DIM))
		return
	section["hint"].text = "%d set" % operations.size()
	var shown := 0
	for raw_op in operations:
		if shown >= MAX_MINI_OPS:
			break
		if not (raw_op is Dictionary):
			continue
		var op: Dictionary = raw_op
		var iid := int(op.get("instance_id", -1))
		var known := is_human and iid >= 0
		var synth: Dictionary = op if known else {}
		var def: Dictionary = _card_def(op, content) if known else {}
		var widget := UiCardWidget.new()
		widget.configure(
			synth,
			def,
			iid if known else -100 - shown,
			UiCardWidget.Mode.MINI,
			{"face_down": true, "hidden": not known, "clickable": false, "scale": _ui_scale}
		)
		widget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		widget.hover_changed.connect(_on_widget_hover.bind(synth, def, not known))
		box.add_child(widget)
		shown += 1
	if operations.size() > MAX_MINI_OPS:
		var more := UiTheme.label_mono("+%d" % (operations.size() - MAX_MINI_OPS), 10, UiTheme.TEXT_DIM)
		more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(more)


func _update_battlefield_sections(nodes: Dictionary, zones: Dictionary, content: Dictionary, is_human: bool) -> void:
	var units_sec := _section_for(nodes, "units")
	var infra_sec := _section_for(nodes, "infrastructure")
	var units_box: HBoxContainer = units_sec["content"]
	var infra_box: HBoxContainer = infra_sec["content"]
	_clear(units_box)
	_clear(infra_box)
	var battlefield := _zone_cards(zones, "battlefield")
	var unit_count := 0
	var infra_count := 0
	for raw_card in battlefield:
		if not (raw_card is Dictionary):
			continue
		var card: Dictionary = raw_card
		var kind := str(card.get("kind", ""))
		var def := _card_def(card, content)
		var seat := int(card.get("controller_seat", card.get("owner_seat", 0)))
		var widget := _make_card_widget(card, def, UiCardWidget.Mode.BATTLEFIELD, seat, is_human)
		if kind == "infrastructure":
			infra_box.add_child(widget)
			infra_count += 1
		else:
			units_box.add_child(widget)
			unit_count += 1
	var can_deploy_unit := is_human and _interactive and _has_legal_action_type("deploy_unit")
	var can_deploy_infra := is_human and _interactive and _has_legal_action_type("deploy_infrastructure")
	if unit_count == 0:
		_add_placeholder(units_box, "Drop a Unit here to deploy" if can_deploy_unit else "No units deployed")
	if infra_count == 0:
		_add_placeholder(
			infra_box, "Drop infrastructure here to build" if can_deploy_infra else "No infrastructure built"
		)
	var can_attack := is_human and _interactive and not CombatUI.legal_declare_attack_actions(_legal_actions).is_empty()
	units_sec["hint"].text = (
		"drag to opponent to attack" if can_attack else ("1 unit" if unit_count == 1 else "%d units" % unit_count)
	)
	infra_sec["hint"].text = "1 built" if infra_count == 1 else "%d built" % infra_count


func _add_placeholder(box: BoxContainer, text: String) -> void:
	var label_node := UiTheme.label(text, 11, UiTheme.TEXT_DIM)
	label_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label_node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label_node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(label_node)


func _make_card_widget(card: Dictionary, card_def: Dictionary, mode: int, seat: int, is_human: bool) -> UiCardWidget:
	var iid := int(card.get("instance_id", -1))
	var card_zone := str(card.get("zone", ""))
	var widget := UiCardWidget.new()
	var payload: Dictionary = {}
	if is_human and _interactive and _human_seat == seat and card_zone in ["hand", "battlefield", "leader_zone"]:
		payload = UiDragDrop.card_payload(card, card_def, iid, seat, "player")
	(
		widget
		. configure(
			card,
			card_def,
			iid,
			mode,
			{
				"selected": iid == _selected_instance_id,
				"playable": _playable_cards.has(iid),
				"clickable": true,
				"badge_context": _badge_context(iid),
				"drag_payload": payload,
				"drop_enabled": true,
				"drop_validator": Callable(self, "_validate_card_drop"),
				"scale": _ui_scale,
				"content": _content,
			}
		)
	)
	widget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	widget.clicked.connect(_on_widget_clicked.bind(-1))
	widget.hover_changed.connect(_on_widget_hover.bind(card, card_def, false))
	widget.dropped_on.connect(_on_card_dropped)
	if iid >= 0:
		_card_widgets[str(iid)] = widget
	return widget


func _update_center(view: Dictionary, cards: Dictionary, human_seat: int) -> void:
	var phase := int(view.get("phase", 0))
	var turn_number := int(view.get("turn_number", 0))
	_turn_label.text = "TURN %d" % turn_number
	if _charter_seal != null:
		_charter_seal.configure(turn_number)
	var active_seat := int(view.get("active_seat", -1))
	if _turn_lamp != null:
		var active_player := _find_player(view, active_seat) if active_seat >= 0 else {}
		var active_faction := str(active_player.get("primary_faction", ""))
		_turn_lamp.color = (
			UiPresenter.faction_color(active_faction) if active_faction != "" else UiTokensScript.MATERIAL_STEEL
		)
	UiCounterBadges.apply_initiative_label(_initiative_label, view, human_seat, _content)
	var states := UiPresenter.phase_step_states(phase)
	for step in _step_nodes:
		var state := "upcoming"
		for info in states:
			if int(info.get("phase", 0)) == int(step.get("phase", 0)):
				state = str(info.get("state", "upcoming"))
				break
		var panel: PanelContainer = step["panel"]
		var label_node: Label = step["label"]
		var style := UiTheme.panel_style(Color(0.039, 0.051, 0.071, 0.94), Color(0.2, 0.24, 0.3, 0.95), 2, 1, 0)
		var text_color := UiTheme.TEXT_DIM
		match state:
			"active":
				style = UiTheme.panel_style(UiTokensScript.MATERIAL_EMBER, UiTokensScript.MATERIAL_EMBER_LIGHT, 2, 2, 0)
				text_color = UiTokensScript.SURFACE_INK
			"done":
				style = UiTheme.panel_style(Color(0.047, 0.088, 0.073, 0.94), Color(0.4, 0.73, 0.55, 0.72), 2, 1, 0)
				text_color = Color(0.64, 0.83, 0.73, 0.95)
			_:
				pass
		style.content_margin_left = 6
		style.content_margin_right = 6
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		panel.add_theme_stylebox_override("panel", style)
		label_node.add_theme_color_override("font_color", text_color)
	var status_text := ""
	var status_color := UiTheme.TEXT_MUTED
	if _drop_feedback != "":
		status_text = _drop_feedback
		status_color = UiTokensScript.MATERIAL_EMBER_LIGHT
	elif bool(view.get("game_over", false)):
		status_text = "Match complete"
	elif _interactive:
		if not UiActionContext.auto_end_phase_action(_legal_actions, view, human_seat).is_empty():
			status_text = "No actions available - advancing to the next phase..."
			status_color = UiTokensScript.MATERIAL_EMBER_LIGHT
		else:
			status_text = UiPresenter.phase_hint(phase)
			status_color = UiTokensScript.SEMANTIC_READY.lightened(0.32)
	else:
		var pending: Dictionary = UiActionView.pending_decision_for_view(view)
		if not UiActionView.can_seat_act_for_view(view, human_seat):
			status_text = "Opponent is acting - %s" % UiPresenter.phase_name(phase).capitalize()
		elif not pending.is_empty():
			if _decision_minimized:
				status_text = "Decision pending - open it from the center bar to answer"
				status_color = UiTokensScript.MATERIAL_EMBER_LIGHT
			else:
				status_text = UiPresenter.pending_prompt(pending)
		else:
			status_text = UiPresenter.phase_hint(phase)
	if _drop_feedback == "" and not bool(view.get("game_over", false)):
		var combat_status := CombatUI.combat_status(view, cards, human_seat, _block_selection)
		if not combat_status.is_empty():
			status_text = str(combat_status.get("text", ""))
			status_color = (
				UiTokensScript.MATERIAL_EMBER_LIGHT if bool(combat_status.get("active", false)) else UiTheme.TEXT_MUTED
			)
		else:
			var combat_text := CombatUI.combat_summary(view, cards, human_seat, _attack_selection, _block_selection)
			if combat_text != "":
				status_text = combat_text
				status_color = UiTokensScript.MATERIAL_EMBER_LIGHT if _interactive else UiTheme.TEXT_MUTED
	_center_status.text = _shorten_status(status_text)
	_center_status.tooltip_text = status_text
	_center_status.add_theme_color_override("font_color", status_color)
	_play_zone_label.text = "DROP TO PLAY" if _interactive else "PLAY ZONE"
	_play_zone_label.add_theme_color_override(
		"font_color", UiTokensScript.MATERIAL_EMBER_LIGHT if _interactive else UiTheme.TEXT_MUTED
	)
	_play_zone.modulate = Color(1, 1, 1, 1) if _interactive else Color(0.75, 0.75, 0.75, 0.85)
	_update_primary_controls(view, cards, human_seat)


func _update_primary_controls(view: Dictionary, cards: Dictionary, human_seat: int) -> void:
	if _primary_box == null:
		return
	_clear(_primary_box)
	if view.is_empty() or bool(view.get("game_over", false)):
		return
	if not UiActionView.can_seat_act_for_view(view, human_seat):
		return
	var pending: Dictionary = UiActionView.pending_decision_for_view(view)
	var pending_type := str(pending.get("type", ""))
	var canonical_owner := (
		pending.has("kind") and not pending.has("type") and int(pending.get("seat", -1)) == human_seat
	)
	var trigger_choice := pending_type in ["operation_trigger", "ability_trigger", "trigger_order"]
	if canonical_owner or trigger_choice:
		if _decision_minimized:
			var reopen_button := UiTheme.button("Open Decision", "PrimaryButton")
			reopen_button.add_theme_font_size_override("font_size", 13)
			reopen_button.tooltip_text = "Reopen the pending decision prompt"
			reopen_button.pressed.connect(func(): decision_reopen_requested.emit())
			_primary_box.add_child(reopen_button)
		return
	if not _attack_selection.is_empty():
		var declare_button := UiTheme.button("Confirm Attack (%d)" % _attack_selection.size(), "PrimaryButton")
		declare_button.add_theme_font_size_override("font_size", 13)
		declare_button.pressed.connect(func(): submit_attacks_requested.emit())
		_primary_box.add_child(declare_button)
		var clear_attack := UiTheme.button("Clear", "GhostButton")
		clear_attack.pressed.connect(func(): clear_combat_selection_requested.emit())
		_primary_box.add_child(clear_attack)
		return
	if not _block_selection.is_empty():
		var block_button := UiTheme.button("Confirm Blocks (%d)" % _block_selection.size(), "PrimaryButton")
		block_button.add_theme_font_size_override("font_size", 13)
		block_button.pressed.connect(func(): submit_blocks_requested.emit())
		_primary_box.add_child(block_button)
		var clear_block := UiTheme.button("Clear", "GhostButton")
		clear_block.pressed.connect(func(): clear_combat_selection_requested.emit())
		_primary_box.add_child(clear_block)
		return
	var primary := UiActionContext.primary_actions(_legal_actions)
	var shown := 0
	for raw_action in primary:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		var action_type := str(action.get("type", ""))
		if action_type in ["resolve_operation", "resolve_trigger", "decline_operation", "start_match"]:
			continue
		if shown >= 2:
			break
		var variation := "PrimaryButton" if shown == 0 else "SecondaryButton"
		var label_text := UiActionContext.primary_label(action, cards, _content, pending, int(view.get("phase", 0)))
		var button := UiTheme.button(label_text, variation)
		button.add_theme_font_size_override("font_size", 14 if shown == 0 else 12)
		button.pressed.connect(func(): action_dropped.emit(action))
		_primary_box.add_child(button)
		shown += 1
	if shown == 0:
		var hint := UiTheme.label_heading("", 10, UiTheme.AMBER)
		if CombatUI.legal_declare_attack_actions(_legal_actions).is_empty():
			hint.text = "Drag cards to play"
		else:
			hint.text = "Drag a ready unit onto the opponent's LIFE bar to attack"
		_primary_box.add_child(hint)


func _shorten_status(text: String) -> String:
	if text.length() <= 96:
		return text
	var cutoff := text.substr(0, 93)
	var space_index := cutoff.rfind(" ")
	if space_index > 24:
		cutoff = cutoff.substr(0, space_index)
	return cutoff.strip_edges() + "..."


func _update_hand(player: Dictionary) -> void:
	_clear(_hand_box)
	if _hand_count_label != null:
		_hand_count_label.text = "0 cards"
	if player.is_empty():
		_hand_box.add_child(UiTheme.label("No hand.", 13, UiTheme.TEXT_DIM))
		return
	var zones_raw = player.get("zones", {})
	var zones: Dictionary = zones_raw if zones_raw is Dictionary else {}
	var hand_cards := _zone_cards(zones, "hand")
	if _hand_count_label != null:
		_hand_count_label.text = ("1 card" if hand_cards.size() == 1 else "%d cards" % hand_cards.size())
	if hand_cards.is_empty():
		_hand_box.add_child(UiTheme.label("No cards in hand.", 13, UiTheme.TEXT_DIM))
		return
	for raw_card in hand_cards:
		if not (raw_card is Dictionary):
			continue
		var card: Dictionary = raw_card
		var card_def := _card_def(card, _content)
		var widget := _make_card_widget(card, card_def, UiCardWidget.Mode.HAND, _human_seat, true)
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
	_gameover_title.add_theme_color_override("font_color", over.get("color", UiTheme.AMBER_BRIGHT))
	_gameover_result.text = str(over.get("text", "GAME OVER"))
	_gameover_subtitle.text = "Turn %d" % turn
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


func _on_pile_pressed(zone_name: String, prefix: String) -> void:
	pile_clicked.emit(zone_name, prefix)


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
		{"face_down": hidden, "hidden": hidden, "scale": _ui_scale, "content": _content}
	)
	_place_zoom()
	_zoom_widget.visible = true
	_zoom_widget.queue_redraw()


func _on_zone_dropped(zone_id: String, payload: Dictionary) -> void:
	_dispatch_drop(payload, UiDragDrop.zone_target(zone_id, _view, _human_seat))


func _on_card_dropped(instance_id: int, payload: Dictionary) -> void:
	var target := UiDragDrop.card_target(instance_id, _cards, _human_seat)
	var result := UiDragDrop.resolve_drop(_legal_actions, _view, _cards, _content, payload, target)
	if not bool(result.get("ok", false)):
		var fallback_zone := UiDragDrop.zone_id_for_card_section(target)
		if fallback_zone != "":
			var fallback_target := UiDragDrop.zone_target(fallback_zone, _view, _human_seat)
			var fallback_result := UiDragDrop.resolve_drop(
				_legal_actions, _view, _cards, _content, payload, fallback_target
			)
			if bool(fallback_result.get("ok", false)):
				target = fallback_target
				result = fallback_result
	_dispatch_resolved_drop(result)


func _dispatch_drop(payload: Dictionary, target: Dictionary) -> void:
	var result := UiDragDrop.resolve_drop(_legal_actions, _view, _cards, _content, payload, target)
	_dispatch_resolved_drop(result)


func _dispatch_resolved_drop(result: Dictionary) -> void:
	if bool(result.get("ok", false)):
		_drop_feedback = ""
		_zoom_widget.visible = false
		var action: Dictionary = result.get("action", {})
		var action_type := str(action.get("type", ""))
		var raw_payload = action.get("payload", {})
		var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
		if action_type == "declare_attackers":
			var attackers = payload.get("attackers", [])
			if attackers is Array and (attackers as Array).size() == 1 and (attackers as Array)[0] is Dictionary:
				var entry: Dictionary = (attackers as Array)[0]
				attack_stage_requested.emit(int(entry.get("instance_id", -1)), int(entry.get("target_seat", -1)))
				return
		elif action_type == "assign_blockers":
			var assignments = payload.get("assignments", [])
			if assignments is Array and (assignments as Array).size() == 1 and (assignments as Array)[0] is Dictionary:
				var assign: Dictionary = (assignments as Array)[0]
				block_stage_requested.emit(
					int(assign.get("blocker_instance_id", -1)), int(assign.get("attacker_instance_id", -1))
				)
				return
		action_dropped.emit(action)
		return
	var message := str(result.get("message", "That card cannot be dropped there."))
	_drop_feedback = message
	_update_center(_view, _cards, _human_seat)
	drop_message.emit(message)


func _validate_drop_zone(zone_id: String, data: Variant) -> bool:
	var target := UiDragDrop.zone_target(zone_id, _view, _human_seat)
	var result := UiDragDrop.resolve_drop(_legal_actions, _view, _cards, _content, data, target)
	return bool(result.get("ok", false))


func _validate_card_drop(instance_id: int, data: Variant) -> bool:
	var target := UiDragDrop.card_target(instance_id, _cards, _human_seat)
	var result := UiDragDrop.resolve_drop(_legal_actions, _view, _cards, _content, data, target)
	if bool(result.get("ok", false)):
		return true
	var fallback_zone := UiDragDrop.zone_id_for_card_section(target)
	if fallback_zone == "":
		return false
	var fallback := UiDragDrop.resolve_drop(
		_legal_actions, _view, _cards, _content, data, UiDragDrop.zone_target(fallback_zone, _view, _human_seat)
	)
	return bool(fallback.get("ok", false))


func _has_legal_action_type(action_type: String) -> bool:
	for raw_action in _legal_actions:
		if (
			raw_action is Dictionary
			and str((raw_action as Dictionary).get("type", "")) == action_type
			and int((raw_action as Dictionary).get("actor", -1)) == _human_seat
		):
			return true
	return false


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
