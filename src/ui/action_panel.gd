class_name UiActionPanel
extends PanelContainer
## Right-side contextual action panel + match log for the Arena UI (no rules).

const UiTheme = preload("res://src/ui/theme.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiDecisionModal = preload("res://src/ui/decision_modal.gd")
const UiCounterBadges = preload("res://src/ui/counter_badges.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")

var _host = null
var _show_all_actions: bool = false
var _header_title: Label
var _header_sub: Label
var _prompt_panel: PanelContainer
var _prompt_title: Label
var _prompt_body: Label
var _primary_box: VBoxContainer
var _scroll: ScrollContainer
var _list_box: VBoxContainer
var _log_label: RichTextLabel


func _init() -> void:
	theme_type_variation = "ActionPanel"
	custom_minimum_size = Vector2(336, 0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_FILL
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	root.add_child(header)
	_header_title = UiTheme.label("ACTIONS", 14, UiTheme.AMBER_BRIGHT)
	header.add_child(_header_title)
	_header_sub = UiTheme.label("", 11, UiTheme.TEXT_MUTED)
	_header_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_header_sub.clip_text = true
	header.add_child(_header_sub)
	_prompt_panel = PanelContainer.new()
	_prompt_panel.visible = false
	root.add_child(_prompt_panel)
	var prompt_column := VBoxContainer.new()
	prompt_column.add_theme_constant_override("separation", 2)
	_prompt_panel.add_child(prompt_column)
	_prompt_title = UiTheme.label("", 12, UiTheme.AMBER_BRIGHT)
	prompt_column.add_child(_prompt_title)
	_prompt_body = UiTheme.wrap_label("", 12, Color(0.95, 0.88, 0.76, 1))
	prompt_column.add_child(_prompt_body)
	_primary_box = VBoxContainer.new()
	_primary_box.add_theme_constant_override("separation", 4)
	root.add_child(_primary_box)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root.add_child(_scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list_box)
	root.add_child(UiTheme.divider())
	var log_header := HBoxContainer.new()
	log_header.add_child(UiTheme.label("MATCH LOG", 10, UiTheme.TEXT_DIM))
	root.add_child(log_header)
	_log_label = RichTextLabel.new()
	_log_label.bbcode_enabled = false
	_log_label.scroll_following = true
	_log_label.custom_minimum_size = Vector2(0, 108)
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_label.add_theme_font_size_override("normal_font_size", 11)
	_log_label.add_theme_color_override("default_color", UiTheme.TEXT_MUTED)
	root.add_child(_log_label)


func render_actions(host, legal: Array) -> void:
	if host == null:
		return
	_host = host
	_clear(_primary_box)
	_clear(_list_box)
	_prompt_panel.visible = false
	var view: Dictionary = host._view
	var cards: Dictionary = host._view_cards
	var content: Dictionary = host._content
	var human_seat: int = host._human_seat
	_header_sub.text = ""
	_header_sub.tooltip_text = ""
	if view.is_empty():
		_primary_box.visible = false
		_list_box.add_child(UiTheme.wrap_label("Open Match Setup to start a match.", 12, UiTheme.TEXT_MUTED))
		return
	_primary_box.visible = true
	var phase := int(view.get("phase", 0))
	var turn_text := "Turn %d · %s" % [int(view.get("turn_number", 0)), UiPresenter.phase_name(phase).capitalize()]
	_header_sub.text = turn_text
	_header_sub.tooltip_text = turn_text
	var pending: Dictionary = UiActionView.pending_decision_for_view(view)
	var deciding := UiActionView.deciding_seat_for_view(view)
	if UiActionView.can_seat_act_for_view(view, human_seat):
		deciding = human_seat
	if bool(view.get("game_over", false)):
		_set_prompt(
			"MATCH COMPLETE", "The match has ended. Start a new match from the result panel or Match Setup.", false
		)
		return
	if deciding != human_seat:
		var waiting_text := "Waiting for opponent..."
		if not pending.is_empty():
			var notice := UiDecisionModal.opponent_notice(view, human_seat)
			if not notice.is_empty():
				waiting_text = str(notice.get("text", waiting_text))
			else:
				waiting_text = "Opponent decision: %s" % UiPresenter.pending_prompt(pending).replace("Prompt: ", "")
			var lines := UiBoardView.pending_lines(pending, view, human_seat)
			_set_prompt("OPPONENT DECIDING", "\n".join(lines) if not lines.is_empty() else waiting_text, false)
		else:
			waiting_text = "Opponent is taking a turn..."
		var waiting_label := UiTheme.wrap_label(waiting_text, 13, UiTheme.AMBER)
		waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_primary_box.add_child(waiting_label)
		return
	if not pending.is_empty():
		var lines2 := UiBoardView.pending_lines(pending, view, human_seat)
		var prompt_title := UiPresenter.pending_prompt(pending).replace("Prompt: ", "").to_upper()
		if pending.has("kind") and not pending.has("type"):
			prompt_title = UiDecisionModal.kind_label(str(pending.get("kind", ""))).to_upper()
		_set_prompt(prompt_title, "\n".join(lines2) if not lines2.is_empty() else "Choose a response.", true)
		if pending.has("kind") and not pending.has("type"):
			var model := UiDecisionModal.modal_model(view, human_seat, cards, content)
			_prompt_body.tooltip_text = str(model.get("instructions", ""))
		var initiative := UiCounterBadges.initiative_indicator(view, human_seat)
		if bool(initiative.get("visible", false)):
			_header_sub.tooltip_text = "%s\n%s" % [turn_text, str(initiative.get("text", ""))]
	var primary := UiActionContext.primary_actions(legal)
	var declare_actions := CombatUI.legal_declare_attack_actions(legal)
	var block_actions := CombatUI.legal_assign_block_actions(legal)
	_render_primary(primary, cards, content, pending, phase)
	var primary_keys := UiActionContext.signature_set(primary)
	var selected_actions := UiActionContext.actions_for_selection(
		legal, view, cards, host._selected_instance_id, host._selected_doctrine_seat
	)
	var selected_keys := UiActionContext.signature_set(selected_actions)
	if host._selected_instance_id >= 0 or host._selected_doctrine_seat >= 0:
		_render_selected(host, view, cards, content, selected_actions, primary_keys)
	if not block_actions.is_empty():
		CombatUI.render_block_builder(host, block_actions, _list_box)
	elif not declare_actions.is_empty():
		CombatUI._render_attack_builder(host, declare_actions, _list_box)
	var remaining: Array = []
	for raw_action in UiActionContext.secondary_actions(legal):
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		var action_type := str(action.get("type", ""))
		if action_type == "declare_attackers" and not declare_actions.is_empty():
			continue
		if action_type == "assign_blockers" and not block_actions.is_empty():
			continue
		var signature := UiActionContext.action_signature(action)
		if primary_keys.has(signature) or selected_keys.has(signature):
			continue
		remaining.append(action)
	_render_category_groups(remaining, cards, content, view)
	_render_footer(legal, cards, content, pending)


func append_log(text: String) -> void:
	if _log_label != null:
		_log_label.append_text(text + "\n")


func clear_log() -> void:
	if _log_label != null:
		_log_label.clear()


func _render_primary(primary: Array, cards: Dictionary, content: Dictionary, pending: Dictionary, phase: int) -> void:
	if primary.is_empty():
		return
	if primary.size() == 1 and primary[0] is Dictionary:
		var only: Dictionary = primary[0]
		var button := UiTheme.button(
			UiActionContext.primary_label(only, cards, content, pending, phase), "PrimaryButton"
		)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(_on_action_pressed.bind(only))
		_primary_box.add_child(button)
		return
	var seen := {}
	var shown := 0
	for raw_action in primary:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		var signature := UiActionContext.action_signature(action)
		if seen.has(signature):
			continue
		seen[signature] = true
		var variation := "PrimaryButton" if shown == 0 else "SecondaryButton"
		var button := UiTheme.button(UiActionContext.primary_label(action, cards, content, pending, phase), variation)
		if variation == "PrimaryButton":
			button.add_theme_font_size_override("font_size", 15)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(_on_action_pressed.bind(action))
		_primary_box.add_child(button)
		shown += 1


func _render_selected(
	host, view: Dictionary, cards: Dictionary, content: Dictionary, selected_actions: Array, primary_keys: Dictionary
) -> void:
	if host == null:
		return
	var title := "SELECTED CARD"
	var display := ""
	var detail := ""
	var accent := UiTheme.AMBER
	if host._selected_doctrine_seat >= 0:
		title = "SELECTED DOCTRINE"
		var player := _find_player(view, host._selected_doctrine_seat)
		var raw_doctrine = player.get("doctrine", {})
		var doctrine_id := str((raw_doctrine as Dictionary).get("id", "")) if raw_doctrine is Dictionary else ""
		var doctrine_def := _def_from_content(content, "doctrines_by_id", doctrine_id)
		display = str(doctrine_def.get("name", doctrine_id)) if not doctrine_def.is_empty() else "None"
		accent = UiPresenter.faction_color(str(player.get("primary_faction", "")))
		detail = UiBoardView.detail_text(view, cards, content, -1, host._selected_doctrine_seat)
	else:
		var iid: int = host._selected_instance_id
		var raw_card = cards.get(str(iid), null)
		var card: Dictionary = raw_card if raw_card is Dictionary else {}
		display = str(card.get("name", "#%d" % iid)) if not card.is_empty() else "#%d" % iid
		accent = UiPresenter.faction_color(UiPresenter.card_primary_faction(card))
		detail = UiBoardView.detail_text(view, cards, content, iid, -1)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	var title_label := UiTheme.label("%s: %s" % [title, display], 12, accent.lightened(0.25))
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.clip_text = true
	title_label.tooltip_text = "%s: %s" % [title, display]
	header.add_child(title_label)
	var clear_button := UiTheme.button("Clear", "GhostButton")
	clear_button.pressed.connect(_on_clear_selection_pressed)
	header.add_child(clear_button)
	_list_box.add_child(header)
	var detail_panel := PanelContainer.new()
	detail_panel.add_theme_stylebox_override(
		"panel", UiTheme.panel_style(Color(0.045, 0.052, 0.066, 0.85), Color(0.16, 0.18, 0.22, 1), 5, 1, 6)
	)
	detail_panel.add_child(UiTheme.wrap_label(detail, 11, Color(0.82, 0.85, 0.88, 1)))
	_list_box.add_child(detail_panel)
	var shown := 0
	for raw_action in selected_actions:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		var action_type := str(action.get("type", ""))
		if action_type in ["declare_attackers", "assign_blockers"]:
			continue
		var signature := UiActionContext.action_signature(action)
		if primary_keys.has(signature):
			continue
		_add_action_button(
			_list_box, UiActionContext.friendly_label(action, cards, content, view), action, "ActionButton", true
		)
		shown += 1
	if shown == 0:
		var empty := UiTheme.wrap_label("No legal actions for this selection right now.", 11, UiTheme.TEXT_DIM)
		_list_box.add_child(empty)
	_list_box.add_child(UiTheme.divider())


func _render_category_groups(actions: Array, cards: Dictionary, content: Dictionary, view: Dictionary) -> void:
	if actions.is_empty():
		return
	var groups := {}
	for category in UiPresenter.ACTION_CATEGORY_ORDER:
		groups[category] = []
	for raw_action in actions:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		var category := UiPresenter.action_category(str(action.get("type", "")))
		if not groups.has(category):
			groups[category] = []
		(groups[category] as Array).append(action)
	for category in UiPresenter.ACTION_CATEGORY_ORDER:
		var items: Array = groups.get(category, [])
		if items.is_empty():
			continue
		_list_box.add_child(_section_label(UiPresenter.category_title(category).to_upper()))
		for group in UiPresenter.grouped_actions(items):
			var group_actions: Array = group.get("actions", [])
			if group_actions.is_empty():
				continue
			if group_actions.size() == 1 and group_actions[0] is Dictionary:
				var single: Dictionary = group_actions[0]
				var variation := "DangerButton" if str(single.get("type", "")) == "concede" else "ActionButton"
				_add_action_button(
					_list_box, UiActionContext.friendly_label(single, cards, content, view), single, variation, true
				)
				continue
			var first: Dictionary = group_actions[0]
			var group_header := UiTheme.wrap_label(
				_choice_group_title(first, cards, content, view), 12, UiTheme.TEXT_MUTED
			)
			_list_box.add_child(group_header)
			for raw_choice in group_actions:
				if not (raw_choice is Dictionary):
					continue
				var choice: Dictionary = raw_choice
				var choice_label := UiActionContext.friendly_label(choice, cards, content, view)
				var payload_raw = choice.get("payload", {})
				if payload_raw is Dictionary and (payload_raw as Dictionary).has("targets"):
					var summary := UiActionView.targets_summary((payload_raw as Dictionary).get("targets", []), cards)
					if summary != "":
						choice_label = "Target: %s" % summary
				_add_action_button(_list_box, choice_label, choice, "ActionButton", true)


func _render_footer(legal: Array, cards: Dictionary, content: Dictionary, pending: Dictionary) -> void:
	_list_box.add_child(UiTheme.divider())
	var toggle := UiTheme.button(
		("▾ " if _show_all_actions else "▸ ") + "All Legal Actions (%d)" % legal.size(), "GhostButton"
	)
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.pressed.connect(_on_toggle_all_pressed)
	_list_box.add_child(toggle)
	if not _show_all_actions:
		return
	var all_hint := (
		"Every action the engine reports as legal for you, grouped by category. "
		+ "Use this fallback if a contextual control is missing."
	)
	_list_box.add_child(UiTheme.wrap_label(all_hint, 10, UiTheme.TEXT_DIM))
	var groups := {}
	for category in UiPresenter.ACTION_CATEGORY_ORDER:
		groups[category] = []
	for raw_action in legal:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		var category := UiPresenter.action_category(str(action.get("type", "")))
		if not groups.has(category):
			groups[category] = []
		(groups[category] as Array).append(action)
	for category in UiPresenter.ACTION_CATEGORY_ORDER:
		var items: Array = groups.get(category, [])
		if items.is_empty():
			continue
		_list_box.add_child(_section_label("ALL · %s" % UiPresenter.category_title(category).to_upper()))
		for group in UiPresenter.grouped_actions(items):
			var group_actions: Array = group.get("actions", [])
			if group_actions.is_empty():
				continue
			if group_actions.size() == 1 and group_actions[0] is Dictionary:
				var single: Dictionary = group_actions[0]
				_add_action_button(
					_list_box, UiActionView.action_label(single, cards, content, pending), single, "ActionButton", true
				)
				continue
			_list_box.add_child(
				UiTheme.wrap_label(
					"▸ " + UiActionView.group_label(group_actions, cards, content, pending), 11, UiTheme.TEXT_DIM
				)
			)
			for raw_choice in group_actions:
				if not (raw_choice is Dictionary):
					continue
				var choice: Dictionary = raw_choice
				_add_action_button(
					_list_box,
					"    " + UiActionView.target_choice_label(choice, cards, content, pending),
					choice,
					"ActionButton",
					true
				)


func _add_action_button(
	parent: Node, text: String, action: Dictionary, variation: String, left_aligned: bool
) -> Button:
	var button := UiTheme.button(text, variation)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if left_aligned:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(_on_action_pressed.bind(action))
	parent.add_child(button)
	return button


func _choice_group_title(first: Dictionary, cards: Dictionary, content: Dictionary, view: Dictionary) -> String:
	var label_text := UiActionContext.friendly_label(first, cards, content, view)
	var arrow_index := label_text.rfind(" → ")
	if arrow_index >= 0:
		label_text = label_text.substr(0, arrow_index)
	return "%s (choose target)" % label_text


func _section_label(text: String) -> Label:
	var label_node := UiTheme.label(text, 11, UiTheme.AMBER)
	label_node.add_theme_constant_override("line_spacing", 2)
	return label_node


func _set_prompt(title: String, body: String, is_human: bool) -> void:
	_prompt_panel.visible = true
	_prompt_title.text = title
	_prompt_body.text = body
	var border := UiTheme.AMBER if is_human else Color(0.35, 0.4, 0.48, 1)
	var background := Color(0.16, 0.11, 0.045, 0.95) if is_human else Color(0.075, 0.085, 0.105, 0.95)
	_prompt_panel.add_theme_stylebox_override("panel", UiTheme.panel_style(background, border, 6, 1, 8))
	_prompt_title.add_theme_color_override("font_color", UiTheme.AMBER_BRIGHT if is_human else UiTheme.TEXT_MUTED)


func _on_action_pressed(action: Dictionary) -> void:
	if _host != null:
		_host._on_action_pressed(action)


func _on_clear_selection_pressed() -> void:
	if _host != null:
		_host._clear_selection()


func _on_toggle_all_pressed() -> void:
	_show_all_actions = not _show_all_actions
	if _host != null:
		_host._render_actions()


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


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


func _def_from_content(content: Dictionary, map_key: String, id: String) -> Dictionary:
	if id == "":
		return {}
	var raw_map = content.get(map_key, {})
	if raw_map is Dictionary:
		var raw_def = (raw_map as Dictionary).get(id, null)
		if raw_def is Dictionary:
			return raw_def
	return {}
