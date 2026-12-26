extends Control
## Arena-style playtesting GUI. UI only: rules live in GameEngine + LegalActions + PlayerView.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const RngScript = preload("res://src/core/rng.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiBackdrop = preload("res://src/ui/backdrop.gd")
const UiCombatUI = preload("res://src/ui/combat_ui.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiController = preload("res://src/ui/controller.gd")
const UiSetupScreenScript = preload("res://src/ui/setup_screen.gd")
const UiActionPanelScript = preload("res://src/ui/action_panel.gd")
const UiArenaViewScript = preload("res://src/ui/arena_view.gd")
const UiUpdatePanelScript = preload("res://src/ui/update_panel.gd")

const AI_STEP_DELAY := 0.38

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

var _content_holder: Control
var _arena
var _action_panel
var _setup_screen
var _update_panel
var _setup_button: Button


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
	var match_view := HBoxContainer.new()
	match_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	match_view.add_theme_constant_override("separation", 8)
	_content_holder.add_child(match_view)
	_arena = UiArenaViewScript.new()
	match_view.add_child(_arena)
	_action_panel = UiActionPanelScript.new()
	match_view.add_child(_action_panel)
	_setup_screen = UiSetupScreenScript.new()
	_setup_screen.z_index = 10
	_content_holder.add_child(_setup_screen)
	_arena.card_clicked.connect(_on_card_clicked)
	_arena.doctrine_clicked.connect(_on_doctrine_selected)
	_arena.new_match_requested.connect(_on_new_match_requested)
	_arena.setup_requested.connect(func(): _open_setup())
	_setup_screen.start_requested.connect(_on_setup_start_requested)
	_setup_screen.cancel_requested.connect(_on_setup_cancel_requested)


func _build_top_bar() -> PanelContainer:
	var bar := UiTheme.panel("TopBar")
	bar.custom_minimum_size = Vector2(0, 46)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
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
	_update_panel = UiUpdatePanelScript.new()
	row.add_child(_update_panel)
	_setup_button = UiTheme.button("Match Setup", "SecondaryButton")
	_setup_button.tooltip_text = "Open Match Setup to change factions, Leader, Doctrine, or seed"
	_setup_button.pressed.connect(func(): _open_setup())
	row.add_child(_setup_button)
	return bar


func _init_content() -> void:
	_content = UiSetupView.load_content()
	_content_ok = bool(_content.get("ok", false))
	_setup_screen.configure(_content)
	if not _content_ok:
		_setup_screen.set_error("Failed to load content: %s" % str(_content.get("error", "UNKNOWN")))


func _open_setup(keep_error: bool = false) -> void:
	if _setup_screen == null:
		return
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
	_setup_screen.close_setup()
	_setup_button.disabled = false
	_arena.reset_for_new_match()
	_action_panel.clear_log()
	_action_panel.append_log(
		"New match: %s (You) vs %s (CPU) — seed %d" % [p1_faction.capitalize(), p2_faction.capitalize(), seed_value]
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
	if _action_panel == null:
		return
	var human_legal := _human_legal_actions()
	if _arena != null:
		_arena.update_view(
			_view,
			_view_cards,
			_content,
			_human_seat,
			_selected_instance_id,
			_selected_doctrine_seat,
			human_legal,
			_attack_selection,
			_block_selection
		)
	_action_panel.render_actions(self, human_legal)


func _on_card_clicked(instance_id: int) -> void:
	if _engine == null or _setup_open:
		return
	var raw_card = _view_cards.get(str(instance_id), null)
	if not (raw_card is Dictionary):
		return
	var card: Dictionary = raw_card
	var zone := str(card.get("zone", ""))
	if (
		zone == "hand"
		and not _busy
		and not bool(_view.get("game_over", false))
		and UiActionView.deciding_seat_for_view(_view) == _human_seat
	):
		var direct := UiActionContext.direct_card_action(_human_legal_actions(), _view, _view_cards, instance_id)
		if not direct.is_empty() and UiActionContext.PLAY_CARD_TYPES.has(str(direct.get("type", ""))):
			_submit_action(direct)
			return
	_on_card_selected(instance_id)


func _on_card_selected(instance_id: int) -> void:
	_selected_instance_id = instance_id
	_selected_doctrine_seat = -1
	_render_actions()


func _on_doctrine_selected(seat: int) -> void:
	if _engine == null or _setup_open:
		return
	_selected_instance_id = -1
	_selected_doctrine_seat = seat
	_render_actions()


func _clear_selection() -> void:
	_selected_instance_id = -1
	_selected_doctrine_seat = -1
	_render_actions()


func _on_attack_toggle(pressed: bool, instance_id: int) -> void:
	var key := str(instance_id)
	if pressed:
		if not _attack_selection.has(key):
			var declares := UiCombatUI.legal_declare_attack_actions(_human_legal_actions())
			var target := UiCombatUI.first_target_for_attacker(declares, instance_id)
			if target >= 0:
				_attack_selection[key] = target
	else:
		_attack_selection.erase(key)
	_render_actions()


func _on_attack_target_selected(index: int, instance_id: int, _opt: OptionButton) -> void:
	var key := str(instance_id)
	if _attack_selection.has(key):
		_attack_selection[key] = int(_opt.get_item_id(index))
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
			var blocks := UiCombatUI.legal_assign_block_actions(_human_legal_actions())
			var target := UiCombatUI.first_attacker_for_blocker(blocks, blocker_id)
			if target >= 0:
				_block_selection[key] = target
	else:
		_block_selection.erase(key)
	_render_actions()


func _on_block_target_selected(index: int, blocker_id: int, _opt: OptionButton) -> void:
	var key := str(blocker_id)
	if _block_selection.has(key):
		_block_selection[key] = int(_opt.get_item_id(index))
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
	if _busy or _engine == null or _setup_open or bool(_view.get("game_over", false)):
		return
	if int(action.get("actor", -1)) != _human_seat:
		return
	_submit_action(action)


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
		_action_panel.append_log("Rejected: %s (%s)" % [str(res.get("error", "")), label])
		_refresh_ui()
		return
	_actions_taken += 1
	_attack_selection = {}
	_block_selection = {}
	if int(a.get("actor", -1)) == _human_seat:
		_selected_instance_id = -1
		_selected_doctrine_seat = -1
	_action_panel.append_log("P%d: %s" % [int(a.get("actor", -1)), label])
	_refresh_ui()
	if bool(_view.get("game_over", false)):
		var result := UiPresenter.game_over_short(
			bool(_view.get("is_draw", false)), int(_view.get("winner_seat", -1)), _human_seat
		)
		_action_panel.append_log(str(result.get("text", "GAME OVER")))
	_maybe_take_turn()


func _maybe_take_turn() -> void:
	if _engine == null or bool(_view.get("game_over", false)) or _busy or _setup_open:
		return
	var deciding := UiActionView.deciding_seat_for_view(_view)
	if deciding == _human_seat:
		return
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
		_action_panel.append_log("No AI actions available.")
		_render_actions()
		return
	_submit_action(chosen)
