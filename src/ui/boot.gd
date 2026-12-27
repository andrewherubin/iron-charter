extends Control
## Arena-style playtesting GUI. UI only: rules live in GameEngine + LegalActions + PlayerView.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const RngScript = preload("res://src/core/rng.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiBackdrop = preload("res://src/ui/backdrop.gd")
const UiCombatUI = preload("res://src/ui/combat_ui.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiController = preload("res://src/ui/controller.gd")
const UiSetupScreenScript = preload("res://src/ui/setup_screen.gd")
const UiArenaViewScript = preload("res://src/ui/arena_view.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiChoiceModals = preload("res://src/ui/choice_modals.gd")
const UiUpdatePanelScript = preload("res://src/ui/update_panel.gd")

const AI_STEP_DELAY := 0.38
const AUTO_PHASE_DELAY := 0.24
const MAX_LOG_LINES := 400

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
var _selected_instance_id := -1
var _selected_doctrine_seat := -1
var _attack_selection := {}
var _block_selection := {}
var _setup_open := true
var _auto_phase_scheduled := false
var _decision_minimized := false
var _choice: Dictionary = {}

var _content_holder: Control
var _arena
var _setup_screen
var _update_panel
var _setup_button: Button
var _quit_button: Button
var _actions_button: Button
var _log_button: Button
var _help_button: Button
var _modal_layer: Control
var _modal_title: Label
var _modal_close: Button
var _modal_scroll: ScrollContainer
var _modal_body: VBoxContainer
var _modal_kind: String = ""
var _pending_confirm: Callable = Callable()
var _log_lines: Array[String] = []


func _ready() -> void:
	UiTheme.apply(self)
	_build_ui()
	_init_content()
	_setup_open = true
	_setup_screen.open_setup(false)
	_setup_button.disabled = true
	_render_actions()


func _build_ui() -> void:
	var backdrop := UiBackdrop.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 8)
	add_child(margin)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)
	root.add_child(_build_top_bar())
	_content_holder = Control.new()
	_content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_holder.clip_contents = true
	root.add_child(_content_holder)
	_arena = UiArenaViewScript.new()
	_arena.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content_holder.add_child(_arena)
	_setup_screen = UiSetupScreenScript.new()
	_setup_screen.z_index = 10
	_content_holder.add_child(_setup_screen)
	_build_modal_layer()
	_arena.card_clicked.connect(_on_card_clicked)
	_arena.doctrine_clicked.connect(_on_doctrine_clicked)
	_arena.pile_clicked.connect(_on_pile_clicked)
	_arena.new_match_requested.connect(_on_new_match_requested)
	_arena.setup_requested.connect(func(): _open_setup())
	_arena.action_dropped.connect(_on_dropped_action)
	_arena.drop_message.connect(_on_drop_message)
	_arena.submit_attacks_requested.connect(_submit_declared_attackers)
	_arena.submit_blocks_requested.connect(_submit_declared_blocks)
	_arena.clear_combat_selection_requested.connect(_clear_combat_selection)
	_arena.attack_stage_requested.connect(_on_attack_stage_requested)
	_arena.block_stage_requested.connect(_on_block_stage_requested)
	_arena.decision_reopen_requested.connect(_reopen_decision_modal)
	_setup_screen.start_requested.connect(_on_setup_start_requested)
	_setup_screen.cancel_requested.connect(_on_setup_cancel_requested)


func _build_top_bar() -> PanelContainer:
	var bar := UiTheme.panel("TopBar")
	bar.custom_minimum_size = Vector2(0, 46)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)
	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(30, 30)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if ResourceLoader.exists("res://assets/icon.png"):
		var texture = load("res://assets/icon.png")
		if texture is Texture2D:
			icon_rect.texture = texture
	row.add_child(icon_rect)
	var brand_column := VBoxContainer.new()
	brand_column.add_theme_constant_override("separation", -3)
	brand_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(brand_column)
	brand_column.add_child(UiTheme.label("IRON CHARTER", 18, UiTheme.AMBER_BRIGHT))
	brand_column.add_child(UiTheme.label("ARENA PLAYTEST", 9, UiTheme.TEXT_DIM))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_actions_button = UiTheme.button("Actions", "GhostButton")
	_actions_button.tooltip_text = "Open the full legal-action list (fallback for click/drag options)"
	_actions_button.pressed.connect(_open_actions_modal)
	row.add_child(_actions_button)
	_log_button = UiTheme.button("Log", "GhostButton")
	_log_button.tooltip_text = "Open the match log"
	_log_button.pressed.connect(_open_log_modal)
	row.add_child(_log_button)
	_help_button = UiTheme.button("Help", "GhostButton")
	_help_button.tooltip_text = "Open the How to Play guide (Esc closes dialogs)"
	_help_button.pressed.connect(_open_help_modal)
	row.add_child(_help_button)
	_update_panel = UiUpdatePanelScript.new()
	row.add_child(_update_panel)
	_setup_button = UiTheme.button("Match Setup", "SecondaryButton")
	_setup_button.tooltip_text = "Open Match Setup to change factions, Leader, Doctrine, or seed"
	_setup_button.pressed.connect(func(): _open_setup())
	row.add_child(_setup_button)
	_quit_button = UiTheme.button("Quit", "GhostButton")
	_quit_button.tooltip_text = "Quit Iron Charter"
	_quit_button.pressed.connect(_on_quit_pressed)
	row.add_child(_quit_button)
	return bar


func _on_quit_pressed() -> void:
	if _engine == null or bool(_view.get("game_over", false)):
		get_tree().quit()
		return
	var prompt := UiCopy.confirm_prompt("quit")
	_open_confirm_modal(
		str(prompt.get("title", "QUIT IRON CHARTER")),
		str(prompt.get("message", "")),
		str(prompt.get("confirm_label", "Quit Game")),
		bool(prompt.get("danger", true)),
		func(): get_tree().quit()
	)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _modal_layer != null and _modal_layer.visible:
		if _modal_kind == "decision":
			_minimize_decision_modal()
		else:
			_on_modal_close_pressed()
		get_viewport().set_input_as_handled()
		return
	if _setup_open and _engine != null:
		_on_setup_cancel_requested()
		get_viewport().set_input_as_handled()


func _build_modal_layer() -> void:
	_modal_layer = Control.new()
	_modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_layer.z_index = 80
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_layer.visible = false
	add_child(_modal_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.03, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_layer.add_child(center)
	var panel := UiTheme.panel("GameOverPanel")
	panel.custom_minimum_size = Vector2(580, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)
	_modal_title = UiTheme.label("ACTIONS", 18, UiTheme.AMBER_BRIGHT)
	_modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_modal_title)
	_modal_close = UiTheme.button("Close", "GhostButton")
	_modal_close.pressed.connect(_on_modal_close_pressed)
	header.add_child(_modal_close)
	column.add_child(UiTheme.divider())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(548, 300)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	column.add_child(scroll)
	_modal_scroll = scroll
	_modal_body = VBoxContainer.new()
	_modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_body.add_theme_constant_override("separation", 5)
	scroll.add_child(_modal_body)


func _init_content() -> void:
	_content = UiSetupView.load_content()
	_content_ok = bool(_content.get("ok", false))
	_setup_screen.configure(_content)
	if not _content_ok:
		_setup_screen.set_error("Failed to load content: %s" % str(_content.get("error", "UNKNOWN")))


func _open_setup(keep_error: bool = false) -> void:
	if _setup_screen == null:
		return
	_close_modal()
	_setup_open = true
	_setup_button.disabled = true
	_setup_screen.open_setup(_engine != null, keep_error)


func _on_setup_cancel_requested() -> void:
	if _engine == null:
		return
	_setup_open = false
	_setup_screen.close_setup()
	_setup_button.disabled = false
	_refresh_ui()
	_maybe_take_turn()


func _on_setup_start_requested(selection: Dictionary) -> void:
	_start_match_from_selection(selection)


func _on_new_match_requested() -> void:
	if not _start_match_from_selection(_setup_screen.selections()):
		_open_setup(true)


func _start_match_from_selection(selection: Dictionary) -> bool:
	if not _content_ok:
		_setup_screen.set_error("Cannot start match: content failed to load.")
		return false
	var parsed := UiSetupView.parse_seed(str(selection.get("seed_text", "")))
	if not bool(parsed.get("ok", false)):
		_setup_screen.set_error(str(parsed.get("error", "Invalid seed.")))
		return false
	var seed_value := int(parsed.get("seed", 1))
	var p1_faction := str(selection.get("p1_faction", ""))
	var p2_faction := str(selection.get("p2_faction", ""))
	var p1 := UiSetupView.seat_entry_for_selection(
		_content, "You", p1_faction, str(selection.get("p1_leader", "")), str(selection.get("p1_doctrine", ""))
	)
	var p2 := UiSetupView.seat_entry_for_selection(
		_content, "AI", p2_faction, str(selection.get("p2_leader", "")), str(selection.get("p2_doctrine", ""))
	)
	var built := UiSetupView.build_match_config(p1, p2, _content, seed_value)
	if not bool(built.get("ok", false)):
		_setup_screen.set_error(UiSetupView.error_text(built))
		return false
	_setup_screen.set_error("")
	_engine = GameEngineScript.create_match(built.get("config", {}))
	_match_generation += 1
	_picker = RngScript.new(seed_value ^ 0xA5A5A5A5)
	_actions_taken = 0
	_busy = false
	_selected_instance_id = -1
	_selected_doctrine_seat = -1
	_attack_selection = {}
	_block_selection = {}
	_setup_open = false
	_decision_minimized = false
	_setup_screen.close_setup()
	_setup_button.disabled = false
	_close_modal()
	_arena.reset_for_new_match()
	_log_lines.clear()
	_append_log(
		"New match: %s (You) vs %s (CPU) - seed %d" % [p1_faction.capitalize(), p2_faction.capitalize(), seed_value]
	)
	_refresh_ui()
	var start_action := {"actor": int(_engine.state.active_seat), "type": "start_match", "payload": {}}
	_submit_action(start_action)
	return true


func _refresh_ui() -> void:
	if _engine != null:
		_view = _engine.get_player_view(_human_seat)
		_view_cards = UiBoardView.card_lookup(_view)
	else:
		_view = {}
		_view_cards = {}
	_render_actions()


func _pending() -> Dictionary:
	var raw = _view.get("pending_decision", {})
	return raw if raw is Dictionary else {}


func _human_legal_actions() -> Array:
	if _engine == null:
		return []
	return UiActionView.actions_for_actor(LegalActionsScript.list_legal_actions(_engine), _human_seat)


func _render_actions() -> void:
	if _arena == null:
		return
	var human_legal := _human_legal_actions()
	_arena.update_view(
		_view,
		_view_cards,
		_content,
		_human_seat,
		_selected_instance_id,
		_selected_doctrine_seat,
		human_legal,
		_attack_selection,
		_block_selection,
		_decision_minimized
	)
	_sync_decision_modal(human_legal)
	_schedule_auto_phase()


func _can_auto_phase() -> bool:
	if _engine == null or _busy or _setup_open:
		return false
	if _view.is_empty() or bool(_view.get("game_over", false)):
		return false
	if _modal_layer != null and _modal_layer.visible:
		return false
	return not (UiActionContext.auto_end_phase_action(_human_legal_actions(), _view, _human_seat).is_empty())


func _schedule_auto_phase() -> void:
	if _auto_phase_scheduled or not _can_auto_phase():
		return
	_auto_phase_scheduled = true
	var generation := _match_generation
	var actions_before := _actions_taken
	await get_tree().create_timer(AUTO_PHASE_DELAY).timeout
	_auto_phase_scheduled = false
	if generation != _match_generation or actions_before != _actions_taken or not _can_auto_phase():
		return
	var current := UiActionContext.auto_end_phase_action(_human_legal_actions(), _view, _human_seat)
	if not current.is_empty():
		_submit_action(current)


func _append_log(text: String) -> void:
	if text == "":
		return
	_log_lines.append(text)
	if _log_lines.size() > MAX_LOG_LINES:
		_log_lines.pop_front()
	if _modal_kind == "log":
		_populate_log_modal()


func _on_card_clicked(instance_id: int) -> void:
	if _engine == null or _setup_open:
		return
	var raw_card = _view_cards.get(str(instance_id), null)
	if not (raw_card is Dictionary):
		return
	var actions: Array = []
	var can_act := (
		not _busy
		and not bool(_view.get("game_over", false))
		and UiActionView.deciding_seat_for_view(_view) == _human_seat
	)
	if can_act and _remove_staged_combat_card(instance_id):
		return
	if can_act:
		actions = UiActionContext.source_actions_for_card(_human_legal_actions(), _view, _view_cards, instance_id)
	if actions.size() == 1:
		_submit_human_action(actions[0])
		return
	_selected_instance_id = instance_id
	_selected_doctrine_seat = -1
	if actions.is_empty():
		_open_card_info_modal(instance_id)
		return
	_open_card_actions_menu(instance_id, actions)


func _on_doctrine_clicked(seat: int) -> void:
	if _engine == null or _setup_open:
		return
	var actions: Array = []
	var can_act := (
		not _busy
		and not bool(_view.get("game_over", false))
		and UiActionView.deciding_seat_for_view(_view) == _human_seat
	)
	if can_act:
		actions = UiActionContext.actions_for_doctrine(_human_legal_actions(), seat)
	if actions.size() == 1:
		_submit_human_action(actions[0])
		return
	_selected_instance_id = -1
	_selected_doctrine_seat = seat
	if actions.is_empty():
		_open_doctrine_info_modal(seat)
		return
	_open_doctrine_actions_menu(seat, actions)


func _on_pile_clicked(zone_name: String, prefix: String) -> void:
	if _engine == null or _setup_open:
		return
	var seat := _human_seat if prefix == "player" else _ai_seat
	_open_pile_modal(seat, zone_name)


func _open_card_actions_menu(instance_id: int, actions: Array) -> void:
	var card: Dictionary = _view_cards.get(str(instance_id), {})
	var title := "CARD ACTIONS - %s" % str(card.get("name", "#%d" % instance_id))
	_open_modal("card_menu", title, true)
	_modal_body.add_child(
		UiTheme.wrap_label(
			UiBoardView.detail_text(_view, _view_cards, _content, instance_id, -1), 11, UiTheme.TEXT_MUTED
		)
	)
	_modal_body.add_child(UiTheme.divider())
	_add_action_buttons(actions, _view)


func _open_card_info_modal(instance_id: int) -> void:
	UiChoiceModals.open_card_info(self, instance_id)


func _open_doctrine_actions_menu(seat: int, actions: Array) -> void:
	var def := _doctrine_def(seat)
	var doctrine_id := str(def.get("id", ""))
	_open_modal("doctrine_menu", "DOCTRINE ACTIONS - %s" % str(def.get("name", doctrine_id)), true)
	_modal_body.add_child(
		UiTheme.wrap_label(UiBoardView.detail_text(_view, _view_cards, _content, -1, seat), 11, UiTheme.TEXT_MUTED)
	)
	_modal_body.add_child(UiTheme.divider())
	_add_action_buttons(actions, _view)


func _open_doctrine_info_modal(seat: int) -> void:
	var def := _doctrine_def(seat)
	var doctrine_id := str(def.get("id", ""))
	_open_modal("info", "DOCTRINE - %s" % str(def.get("name", doctrine_id if doctrine_id != "" else "None")), true)
	_modal_body.add_child(
		UiTheme.wrap_label(UiBoardView.detail_text(_view, _view_cards, _content, -1, seat), 12, UiTheme.TEXT)
	)
	_modal_body.add_child(UiTheme.divider())
	_modal_body.add_child(UiTheme.wrap_label(UiCopy.inspect_note(_view, _human_seat), 11, UiTheme.TEXT_DIM))


func _doctrine_def(seat: int) -> Dictionary:
	var player := _find_player(_view, seat)
	var raw_doctrine = player.get("doctrine", {})
	var doctrine_id := str((raw_doctrine as Dictionary).get("id", "")) if raw_doctrine is Dictionary else ""
	if doctrine_id == "":
		return {}
	var raw_map = _content.get("doctrines_by_id", {})
	if raw_map is Dictionary:
		var raw_def = (raw_map as Dictionary).get(doctrine_id, null)
		if raw_def is Dictionary:
			return raw_def
	return {"id": doctrine_id}


func _add_action_buttons(actions: Array, view_for_labels: Dictionary) -> void:
	var shown := 0
	for raw_action in actions:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		var label_text := UiActionContext.friendly_label(action, _view_cards, _content, view_for_labels)
		var variation := "ActionButton"
		if str(action.get("type", "")) == "concede":
			variation = "DangerButton"
		elif shown == 0:
			variation = "PrimaryButton"
		var button := UiTheme.button(label_text, variation)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(_on_modal_action_pressed.bind(action))
		_modal_body.add_child(button)
		shown += 1
	if shown == 0:
		_modal_body.add_child(UiTheme.wrap_label("No legal actions right now.", 12, UiTheme.TEXT_DIM))


func _sync_decision_modal(human_legal: Array) -> void:
	var required := false
	if _engine != null and not _setup_open and not bool(_view.get("game_over", false)):
		var pending := _pending()
		var pending_type := str(pending.get("type", ""))
		if (
			pending_type in ["operation_trigger", "ability_trigger", "trigger_order"]
			and UiActionView.deciding_seat_for_view(_view) == _human_seat
		):
			var choices: Array = []
			for action in human_legal:
				if (
					action is Dictionary
					and (
						str((action as Dictionary).get("type", ""))
						in [
							"resolve_operation",
							"resolve_trigger",
							"decline_operation",
							"order_triggers",
						]
					)
				):
					choices.append(action)
			if not choices.is_empty():
				required = true
				if not _decision_minimized:
					_show_decision_modal(pending, choices)
	if not required:
		_decision_minimized = false
		if _modal_kind == "decision":
			_close_modal()


func _show_decision_modal(pending: Dictionary, choices: Array) -> void:
	_open_modal("decision", "DECISION REQUIRED", true)
	_modal_close.text = "Minimize"
	var prompt := UiPresenter.pending_prompt(pending).replace("Prompt: ", "").capitalize()
	_modal_body.add_child(UiTheme.wrap_label(prompt, 15, UiTheme.AMBER_BRIGHT))
	var lines := UiBoardView.pending_lines(pending, _view, _human_seat)
	if not lines.is_empty():
		_modal_body.add_child(UiTheme.wrap_label("\n".join(lines), 12, Color(0.95, 0.88, 0.76, 1)))
	_modal_body.add_child(
		UiTheme.wrap_label(
			"You can minimize this prompt (or press Esc) to inspect the board; it stays pending until you answer.",
			10,
			UiTheme.TEXT_DIM
		)
	)
	_modal_body.add_child(UiTheme.divider())
	_add_action_buttons(choices, _view)


func _minimize_decision_modal() -> void:
	if _modal_kind != "decision":
		return
	_decision_minimized = true
	_close_modal()
	_render_actions()


func _reopen_decision_modal() -> void:
	if _engine == null or _setup_open or bool(_view.get("game_over", false)):
		return
	_decision_minimized = false
	_refresh_ui()


func _open_actions_modal() -> void:
	var legal := _human_legal_actions()
	_open_modal("actions", "ALL LEGAL ACTIONS", true)
	if legal.is_empty():
		_modal_body.add_child(UiTheme.wrap_label("No legal actions right now.", 12, UiTheme.TEXT_DIM))
		return
	_modal_body.add_child(
		UiTheme.wrap_label(
			(
				"Fallback list of every action the engine reports as legal for you. "
				+ "Most turns work by dragging or clicking cards, or with the center-bar prompt button."
			),
			11,
			UiTheme.TEXT_DIM
		)
	)
	var groups := {}
	for category in UiPresenter.ACTION_CATEGORY_ORDER:
		groups[category] = []
	for raw_action in legal:
		if raw_action is Dictionary:
			var category := UiPresenter.action_category(str((raw_action as Dictionary).get("type", "")))
			if not groups.has(category):
				groups[category] = []
			(groups[category] as Array).append(raw_action)
	for category in UiPresenter.ACTION_CATEGORY_ORDER:
		var items: Array = groups.get(category, [])
		if items.is_empty():
			continue
		_modal_body.add_child(UiTheme.label(UiPresenter.category_title(category).to_upper(), 11, UiTheme.AMBER))
		_add_action_buttons(items, _view)


func _open_help_modal() -> void:
	_open_modal("help", "HOW TO PLAY", true)
	for raw_section in UiCopy.help_sections():
		if not (raw_section is Dictionary):
			continue
		var section: Dictionary = raw_section
		if _modal_body.get_child_count() > 0:
			_modal_body.add_child(UiTheme.divider())
		_modal_body.add_child(UiTheme.label(str(section.get("title", "")), 12, UiTheme.AMBER))
		for raw_line in section.get("lines", []):
			_modal_body.add_child(UiTheme.wrap_label("• %s" % str(raw_line), 12, UiTheme.TEXT_MUTED))


func _open_pile_modal(seat: int, zone_name: String) -> void:
	var report := UiBoardView.pile_report(_view, _content, seat, zone_name, _human_seat)
	_open_modal("pile", str(report.get("title", "PILE")), true)
	var subtitle := str(report.get("subtitle", ""))
	if subtitle != "":
		_modal_body.add_child(UiTheme.wrap_label(subtitle, 11, UiTheme.TEXT_DIM))
	var raw_entries = report.get("entries", [])
	var entries: Array = raw_entries if raw_entries is Array else []
	var note := str(report.get("note", ""))
	if note != "":
		_modal_body.add_child(UiTheme.label(note, 11, UiTheme.AMBER_BRIGHT if entries.is_empty() else UiTheme.TEXT_DIM))
	if not entries.is_empty():
		_modal_body.add_child(UiTheme.divider())
		var raw_card_ids = report.get("cards", [])
		var card_ids: Array = raw_card_ids if raw_card_ids is Array else []
		var lookup := UiBoardView.card_lookup(_view)
		for i in range(entries.size()):
			if i > 0:
				_modal_body.add_child(UiTheme.divider())
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_modal_body.add_child(row)
			var raw_card = lookup.get(str(int(card_ids[i])), null) if i < card_ids.size() else null
			if raw_card is Dictionary:
				var card: Dictionary = raw_card
				var preview := UiCardWidget.new()
				preview.configure(
					card, _card_def_for(card), -1, UiCardWidget.Mode.HAND, {"clickable": false, "scale": 0.9}
				)
				preview.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				preview.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				row.add_child(preview)
			var detail_label := UiTheme.wrap_label(str(entries[i]), 12, UiTheme.TEXT)
			detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			detail_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(detail_label)


func _card_def_for(card: Dictionary) -> Dictionary:
	var card_id := str(card.get("card_id", ""))
	if card_id == "":
		return {}
	var map_key := "leaders_by_id" if str(card.get("kind", "")) == "leader" else "cards_by_id"
	var raw_map = _content.get(map_key, {})
	if raw_map is Dictionary:
		var raw_def = (raw_map as Dictionary).get(card_id, null)
		if raw_def is Dictionary:
			return raw_def
	return {}


func _open_log_modal() -> void:
	_open_modal("log", "MATCH LOG", true)
	_populate_log_modal()


func _populate_log_modal() -> void:
	if _modal_kind != "log" or _modal_body == null:
		return
	_clear_children(_modal_body)
	var text_area := RichTextLabel.new()
	text_area.bbcode_enabled = false
	text_area.custom_minimum_size = Vector2(540, 280)
	text_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_area.add_theme_font_size_override("normal_font_size", 12)
	text_area.add_theme_color_override("default_color", UiTheme.TEXT)
	text_area.text = "\n".join(_log_lines) if not _log_lines.is_empty() else "(no log entries yet)"
	_modal_body.add_child(text_area)


func _open_modal(kind: String, title: String, closable: bool) -> void:
	_modal_kind = kind
	_modal_title.text = title
	_modal_close.text = "Close"
	_modal_close.visible = closable
	_clear_children(_modal_body)
	if _modal_scroll != null:
		_modal_scroll.custom_minimum_size = Vector2(548, UiCopy.modal_body_min_height(kind))
	_modal_layer.visible = true


func _close_modal() -> void:
	if _modal_layer == null:
		return
	_modal_layer.visible = false
	_modal_kind = ""
	_pending_confirm = Callable()
	_choice = {}
	_clear_children(_modal_body)


func _on_modal_close_pressed() -> void:
	if _modal_kind == "decision":
		_minimize_decision_modal()
		return
	_close_modal()
	_schedule_auto_phase()


func _open_confirm_modal(
	title_text: String, message: String, confirm_label: String, danger: bool, on_confirm: Callable
) -> void:
	_pending_confirm = on_confirm
	_open_modal("confirm", title_text, true)
	_modal_body.add_child(UiTheme.wrap_label(message, 13, UiTheme.TEXT))
	_modal_body.add_child(UiTheme.divider())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	_modal_body.add_child(buttons)
	var cancel_button := UiTheme.button("Cancel", "GhostButton")
	cancel_button.pressed.connect(_on_modal_close_pressed)
	buttons.add_child(cancel_button)
	var accept_button := UiTheme.button(confirm_label, "DangerButton" if danger else "PrimaryButton")
	accept_button.add_theme_font_size_override("font_size", 14)
	accept_button.pressed.connect(_on_confirm_accept_pressed)
	buttons.add_child(accept_button)


func _on_confirm_accept_pressed() -> void:
	var callback := _pending_confirm
	_close_modal()
	if callback.is_valid():
		callback.call()


func _on_modal_action_pressed(action: Dictionary) -> void:
	if str(action.get("type", "")) == "concede":
		var prompt := UiCopy.confirm_prompt("concede")
		_open_confirm_modal(
			str(prompt.get("title", "CONCEDE MATCH")),
			str(prompt.get("message", "")),
			str(prompt.get("confirm_label", "Concede Match")),
			bool(prompt.get("danger", true)),
			func(): _execute_modal_action(action, false)
		)
		return
	_execute_modal_action(action, _modal_kind == "decision")


func _execute_modal_action(action: Dictionary, was_decision: bool) -> void:
	_close_modal()
	_decision_minimized = false
	if _busy or _engine == null or _setup_open or bool(_view.get("game_over", false)):
		return
	if int(action.get("actor", -1)) != _human_seat:
		return
	if was_decision:
		_append_log("Decision: %s" % _action_log_label(action))
	_submit_human_action(action)


func _on_dropped_action(action: Dictionary) -> void:
	if _busy or _engine == null or _setup_open or bool(_view.get("game_over", false)):
		return
	if action.is_empty() or int(action.get("actor", -1)) != _human_seat:
		return
	_submit_human_action(action)


func _submit_human_action(action: Dictionary) -> void:
	if _engine == null or bool(_view.get("game_over", false)):
		return
	if _stage_combat_action(action):
		return
	if UiChoiceModals.route_human_action(self, action):
		return
	_submit_action(action)


## Combat choices from clicks, drags, and menus always stage first; only the
## center-bar Confirm Attack / Confirm Blocks buttons submit them.
func _stage_combat_action(action: Dictionary) -> bool:
	var kind := UiCombatUI.combat_action_kind(action)
	if kind == "attack":
		_attack_selection = UiCombatUI.merge_attack_selection(_attack_selection, action)
		_selected_instance_id = -1
		_selected_doctrine_seat = -1
		_render_actions()
		return true
	if kind == "block":
		_block_selection = UiCombatUI.merge_block_selection(_block_selection, action)
		_selected_instance_id = -1
		_selected_doctrine_seat = -1
		_render_actions()
		return true
	return false


func _remove_staged_combat_card(instance_id: int) -> bool:
	var key := str(instance_id)
	var attack_staged := _attack_selection.has(key)
	var block_staged := _block_selection.has(key)
	if not attack_staged and not block_staged:
		return false
	_attack_selection = UiCombatUI.remove_staged_instance(_attack_selection, instance_id)
	_block_selection = UiCombatUI.remove_staged_instance(_block_selection, instance_id)
	_render_actions()
	return true


func _on_drop_message(text: String) -> void:
	if text != "":
		_append_log("Drop: " + text)


func _on_attack_stage_requested(instance_id: int, target_seat: int) -> void:
	if _busy or _engine == null or _setup_open or bool(_view.get("game_over", false)):
		return
	if instance_id < 0 or target_seat < 0:
		return
	_attack_selection[str(instance_id)] = target_seat
	_render_actions()


func _on_block_stage_requested(blocker_id: int, attacker_id: int) -> void:
	if _busy or _engine == null or _setup_open or bool(_view.get("game_over", false)):
		return
	if blocker_id < 0 or attacker_id < 0:
		return
	_block_selection[str(blocker_id)] = attacker_id
	_render_actions()


func _clear_combat_selection() -> void:
	_attack_selection = {}
	_block_selection = {}
	_render_actions()


func _submit_declared_attackers() -> void:
	if _engine == null or _attack_selection.is_empty():
		return
	var attackers: Array = []
	var keys: Array = _attack_selection.keys()
	keys.sort_custom(func(a, b): return int(str(a)) < int(str(b)))
	for key in keys:
		attackers.append({"instance_id": int(str(key)), "target_seat": int(_attack_selection[key])})
	_submit_action({"actor": _human_seat, "type": "declare_attackers", "payload": {"attackers": attackers}})


func _submit_declared_blocks() -> void:
	if _engine == null or _block_selection.is_empty():
		return
	var assignments: Array = []
	var keys: Array = _block_selection.keys()
	keys.sort_custom(func(a, b): return int(str(a)) < int(str(b)))
	for key in keys:
		assignments.append({"blocker_instance_id": int(str(key)), "attacker_instance_id": int(_block_selection[key])})
	_submit_action({"actor": _human_seat, "type": "assign_blockers", "payload": {"assignments": assignments}})


func _action_log_label(action: Dictionary) -> String:
	var action_type := str(action.get("type", ""))
	if action_type == "start_match":
		return "Start match"
	if action_type == "end_phase":
		return UiActionContext.primary_label(action, _view_cards, _content, _pending(), int(_view.get("phase", 0)))
	return UiActionContext.friendly_label(action, _view_cards, _content, _view)


func _submit_action(action: Dictionary) -> void:
	if _engine == null:
		return
	var a: Dictionary = action.duplicate(true)
	a["action_id"] = _engine.state.next_action_id
	var label := _action_log_label(a)
	var res: Dictionary = _engine.submit_action(a)
	if not bool(res.get("ok", false)):
		_append_log("Rejected: %s (%s)" % [str(res.get("error", "")), label])
		_refresh_ui()
		return
	_actions_taken += 1
	_attack_selection = {}
	_block_selection = {}
	if int(a.get("actor", -1)) == _human_seat:
		_selected_instance_id = -1
		_selected_doctrine_seat = -1
	_append_log("P%d: %s" % [int(a.get("actor", -1)), label])
	var raw_events = res.get("events", [])
	_refresh_ui()
	if raw_events is Array:
		_arena.play_action_feedback(raw_events)
	if bool(_view.get("game_over", false)):
		var result := UiPresenter.game_over_short(
			bool(_view.get("is_draw", false)), int(_view.get("winner_seat", -1)), _human_seat
		)
		_append_log(str(result.get("text", "GAME OVER")))
	_maybe_take_turn()


func _maybe_take_turn() -> void:
	if _engine == null or bool(_view.get("game_over", false)) or _busy or _setup_open:
		return
	var deciding := UiActionView.deciding_seat_for_view(_view)
	if deciding == _human_seat:
		return
	if _modal_kind in ["actions", "card_menu", "doctrine_menu"]:
		_close_modal()
	_busy = true
	var generation := _match_generation
	_render_actions()
	await get_tree().create_timer(AI_STEP_DELAY).timeout
	if generation != _match_generation or _engine == null:
		return
	if _setup_open or bool(_view.get("game_over", false)):
		_busy = false
		_render_actions()
		return
	_busy = false
	deciding = UiActionView.deciding_seat_for_view(_view)
	if deciding == _human_seat:
		_render_actions()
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
		_append_log("No AI actions available.")
		_render_actions()
		return
	_submit_action(chosen)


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


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
