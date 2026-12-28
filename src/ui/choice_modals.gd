class_name UiChoiceModals
extends RefCounted
## Payment-choice, blocker-order, and card-info dialogs (UI only; legality comes from core).

const UiTheme = preload("res://src/ui/theme.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiCombatUI = preload("res://src/ui/combat_ui.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiDecisionModal = preload("res://src/ui/decision_modal.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


## Returns "combat_order", "payment", or "" for an action that can be submitted as-is.
static func choice_kind(engine: GameEngine, actor: int, action: Dictionary, pending: Dictionary) -> String:
	if (
		str(action.get("type", "")) == "resolve_combat"
		and str(pending.get("type", "")) == "combat"
		and str(pending.get("step", "")) == "resolve"
	):
		var raw_payload = action.get("payload", {})
		var has_orders := raw_payload is Dictionary and (raw_payload as Dictionary).has("attacker_orders")
		if not has_orders and UiCombatUI.blocker_order_required(pending):
			return "combat_order"
	if engine != null:
		var plan: Dictionary = LegalActionsScript.payment_plan(engine, actor, action)
		if bool(plan.get("needs_choice", false)):
			return "payment"
	return ""


## Returns true when the action opened a follow-up choice dialog instead of submitting.
static func route_human_action(host, action: Dictionary) -> bool:
	var kind := choice_kind(host._engine, int(host._human_seat), action, host._pending())
	if kind == "combat_order":
		open_combat_order(host)
		return true
	if kind == "payment":
		var plan: Dictionary = LegalActionsScript.payment_plan(host._engine, int(host._human_seat), action)
		open_payment(host, action, plan)
		return true
	return false


## ---- Generic canonical decision modal (RESET-15) ------------------------


static func answer_action(decision: Dictionary, response: Dictionary) -> Dictionary:
	return UiDecisionModal.answer_action(decision, response)


## Builds modal entries from the owner-projected legal responses (the core
## validates major rules; UI only labels and submits answer_decision).
static func decision_response_entries(view: Dictionary, seat: int, cards: Dictionary = {}) -> Array:
	var decision: Dictionary = UiActionView.pending_decision_for_view(view)
	if decision.is_empty() or int(decision.get("seat", -1)) != seat:
		return []
	if not decision.has("kind") or decision.has("type"):
		return []
	var resolved_cards: Dictionary = cards
	if resolved_cards.is_empty():
		resolved_cards = UiBoardView.card_lookup(view)
	return UiDecisionModal.response_entries(decision, resolved_cards)


static func decision_prompt(decision: Dictionary) -> String:
	return UiDecisionModal.prompt_text(decision)


static func open_generic_decision(host) -> bool:
	var view: Dictionary = host._view if host._view is Dictionary else {}
	var seat := int(host._human_seat)
	var decision: Dictionary = UiActionView.pending_decision_for_view(view)
	if not UiDecisionModal.is_owner_decision(decision, seat):
		return false
	var cards: Dictionary = host._view_cards if host._view_cards is Dictionary else {}
	if cards.is_empty():
		cards = UiBoardView.card_lookup(view)
	var content := _host_content(host)
	var model := UiDecisionModal.modal_model(view, seat, cards, content)
	if not bool(model.get("visible", false)) or not bool(model.get("owner", false)):
		return false
	var order_options: Array = model.get("order_options", [])
	var order_state: Array = []
	for i in range(order_options.size()):
		order_state.append(i)
	_render_generic_decision(host, model, cards, content, order_state, decision)
	return true


static func _render_generic_decision(
	host, model: Dictionary, cards: Dictionary, content: Dictionary, order_state: Array, decision: Dictionary
) -> void:
	host._open_modal("decision", str(model.get("title", "DECISION REQUIRED")), true)
	host._modal_close.text = "Minimize"
	host._modal_body.add_child(UiTheme.wrap_label(str(model.get("prompt", "")), 15, UiTheme.AMBER_BRIGHT))
	var instructions := str(model.get("instructions", ""))
	if instructions != "":
		host._modal_body.add_child(UiTheme.wrap_label(instructions, 12, UiTheme.TEXT_MUTED))
	var cost_lines: Array = model.get("cost_lines", [])
	if not cost_lines.is_empty():
		host._modal_body.add_child(UiTheme.wrap_label("Cost: " + " + ".join(cost_lines), 12, UiTheme.AMBER_BRIGHT))
	var kind := str(model.get("kind", ""))
	var raw_options: Array = model.get("options", [])
	if kind == "order_items" and order_state.size() >= 2:
		_render_order_controls(host, model, cards, content, order_state, decision)
		return
	if not raw_options.is_empty():
		var option_lines: Array[String] = []
		for raw_option in raw_options:
			if not (raw_option is Dictionary):
				continue
			var option: Dictionary = raw_option
			var option_label := str(option.get("label", ""))
			if option_label == "":
				continue
			var zone_label := str(option.get("zone_label", ""))
			if zone_label != "":
				option_label += " (%s)" % zone_label
			option_lines.append("• %s" % option_label)
		if not option_lines.is_empty():
			host._modal_body.add_child(UiTheme.wrap_label("\n".join(option_lines), 12, UiTheme.TEXT_MUTED))
	host._modal_body.add_child(
		UiTheme.wrap_label(
			"You can minimize this prompt (or press Esc) to inspect the board; it stays pending until you answer.",
			10,
			UiTheme.TEXT_DIM
		)
	)
	host._modal_body.add_child(UiTheme.divider())
	var entries: Array = model.get("entries", [])
	if entries.is_empty():
		host._modal_body.add_child(UiTheme.wrap_label("No legal responses right now.", 12, UiTheme.TEXT_DIM))
		return
	var shown := 0
	for raw_entry in entries:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry
		var action: Dictionary = entry.get("action", {})
		var variation := "PrimaryButton" if shown == 0 else "ActionButton"
		var button := UiTheme.button(str(entry.get("label", "Respond")), variation)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(host._on_modal_action_pressed.bind(action))
		host._modal_body.add_child(button)
		shown += 1


static func _render_order_controls(
	host, model: Dictionary, cards: Dictionary, content: Dictionary, order_state: Array, decision: Dictionary
) -> void:
	var order_options: Array = model.get("order_options", [])
	host._modal_body.add_child(UiTheme.wrap_label("Use Up/Down to reorder, then Confirm Order.", 11, UiTheme.TEXT_DIM))
	host._modal_body.add_child(UiTheme.divider())
	for pos in range(order_state.size()):
		var option_index := int(order_state[pos])
		var option: Dictionary = (
			order_options[option_index] if option_index >= 0 and option_index < order_options.size() else {}
		)
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override(
			"panel", UiTheme.panel_style(Color(0.07, 0.08, 0.1, 0.85), Color(0.18, 0.2, 0.25, 1), 5, 1, 4)
		)
		host._modal_body.add_child(row_panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row_panel.add_child(row)
		var pos_label := UiTheme.label("#%d" % (pos + 1), 12, UiTheme.TEXT_DIM)
		pos_label.custom_minimum_size = Vector2(28, 0)
		row.add_child(pos_label)
		var name_label := UiTheme.label(str(option.get("label", "Item %d" % (option_index + 1))), 13, UiTheme.TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(name_label)
		var up := UiTheme.button("Up", "GhostButton")
		up.tooltip_text = "Resolve this item earlier"
		up.disabled = pos == 0
		up.pressed.connect(_on_decision_order_move.bind(host, model, cards, content, order_state, pos, -1, decision))
		row.add_child(up)
		var down := UiTheme.button("Down", "GhostButton")
		down.tooltip_text = "Resolve this item later"
		down.disabled = pos == order_state.size() - 1
		down.pressed.connect(_on_decision_order_move.bind(host, model, cards, content, order_state, pos, 1, decision))
		row.add_child(down)
	host._modal_body.add_child(UiTheme.divider())
	var confirm := UiTheme.button("Confirm Order", "PrimaryButton")
	confirm.add_theme_font_size_override("font_size", 14)
	confirm.pressed.connect(_on_decision_order_confirm.bind(host, order_state, decision))
	host._modal_body.add_child(confirm)


static func _host_content(host) -> Dictionary:
	var raw = host.get("_content")
	return raw if raw is Dictionary else {}


static func _on_decision_order_move(
	host,
	model: Dictionary,
	cards: Dictionary,
	content: Dictionary,
	order_state: Array,
	index: int,
	delta: int,
	decision: Dictionary
) -> void:
	var next_state := UiDecisionModal.reorder_indices(order_state, index, delta)
	_render_generic_decision(host, model, cards, content, next_state, decision)


static func _on_decision_order_confirm(host, order_state: Array, decision: Dictionary) -> void:
	var response := {"order": order_state.duplicate()}
	var action := UiDecisionModal.answer_action(decision, response)
	host._on_modal_action_pressed(action)


## ---- Blocker order -------------------------------------------------------


static func open_combat_order(host) -> void:
	var pending: Dictionary = host._pending()
	if not UiCombatUI.blocker_order_required(pending):
		return
	host._choice = {"combat_state": UiCombatUI.default_attacker_orders(pending)}
	render_combat_order(host)


static func render_combat_order(host) -> void:
	var pending: Dictionary = host._pending()
	if str(pending.get("type", "")) != "combat" or not UiCombatUI.blocker_order_required(pending):
		host._close_modal()
		return
	var state: Dictionary = host._choice.get("combat_state", {})
	host._open_modal("combat_order", "ORDER BLOCKERS", true)
	host._modal_close.text = "Cancel"
	var body: VBoxContainer = host._modal_body
	body.add_child(
		UiTheme.wrap_label(
			(
				"Assign damage in order. Each attacker must deal lethal damage to earlier blockers "
				+ "before moving to the next; excess carries to the last blocker."
			),
			12,
			UiTheme.TEXT
		)
	)
	body.add_child(UiTheme.divider())
	for raw_entry in UiCombatUI.blocked_attackers(pending, host._view_cards):
		var entry: Dictionary = raw_entry
		var attacker_id := int(entry.get("attacker_id", -1))
		var default_ids: Array = entry.get("blocker_ids", [])
		if default_ids.size() < 2:
			continue
		var key := str(attacker_id)
		var order_ids: Array = state.get(key, default_ids)
		if order_ids.size() != default_ids.size():
			order_ids = default_ids.duplicate()
			state[key] = order_ids
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		head.add_child(UiTheme.label("ATTACKER", 9, UiTheme.TEXT_DIM))
		head.add_child(UiTheme.label(str(entry.get("attacker_name", "#%d" % attacker_id)), 13, UiTheme.AMBER_BRIGHT))
		body.add_child(head)
		for i in range(order_ids.size()):
			var bid := int(order_ids[i])
			var row_panel := PanelContainer.new()
			row_panel.add_theme_stylebox_override(
				"panel", UiTheme.panel_style(Color(0.07, 0.08, 0.1, 0.85), Color(0.18, 0.2, 0.25, 1), 5, 1, 4)
			)
			body.add_child(row_panel)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			row_panel.add_child(row)
			var pos := UiTheme.label("#%d" % (i + 1), 12, UiTheme.TEXT_DIM)
			pos.custom_minimum_size = Vector2(28, 0)
			row.add_child(pos)
			var name_label := UiTheme.label(UiActionView.card_name(host._view_cards, bid), 13, UiTheme.TEXT)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_label)
			var up := UiTheme.button("Up", "GhostButton")
			up.tooltip_text = "Move this blocker earlier"
			up.disabled = i == 0
			up.pressed.connect(func(): move_combat_order(host, attacker_id, i, -1))
			row.add_child(up)
			var down := UiTheme.button("Down", "GhostButton")
			down.tooltip_text = "Move this blocker later"
			down.disabled = i == order_ids.size() - 1
			down.pressed.connect(func(): move_combat_order(host, attacker_id, i, 1))
			row.add_child(down)
		body.add_child(UiTheme.divider())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(buttons)
	var cancel := UiTheme.button("Cancel", "GhostButton")
	cancel.pressed.connect(func(): host._on_modal_close_pressed())
	buttons.add_child(cancel)
	var resolve := UiTheme.button("Resolve Combat", "PrimaryButton")
	resolve.add_theme_font_size_override("font_size", 14)
	resolve.pressed.connect(func(): confirm_combat_order(host))
	buttons.add_child(resolve)


static func move_combat_order(host, attacker_id: int, index: int, delta: int) -> void:
	var state: Dictionary = host._choice.get("combat_state", {})
	var key := str(attacker_id)
	var order_ids: Array = state.get(key, [])
	var target := index + delta
	if index < 0 or target < 0 or target >= order_ids.size():
		return
	var moved = order_ids[index]
	order_ids[index] = order_ids[target]
	order_ids[target] = moved
	state[key] = order_ids
	host._choice["combat_state"] = state
	render_combat_order(host)


static func confirm_combat_order(host) -> void:
	var pending: Dictionary = host._pending()
	if str(pending.get("type", "")) != "combat" or str(pending.get("step", "")) != "resolve":
		host._close_modal()
		return
	var state: Dictionary = host._choice.get("combat_state", {})
	var orders := {}
	for raw_entry in UiCombatUI.blocked_attackers(pending, host._view_cards):
		var entry: Dictionary = raw_entry
		var attacker_id := int(entry.get("attacker_id", -1))
		var default_ids: Array = entry.get("blocker_ids", [])
		if default_ids.size() > 1:
			var order_ids: Array = state.get(str(attacker_id), default_ids)
			orders[str(attacker_id)] = order_ids.duplicate()
	host._close_modal()
	host._submit_action(UiCombatUI.resolve_combat_action(int(host._human_seat), orders))


## ---- Payment choice ------------------------------------------------------


static func extra_total(extra: Dictionary) -> int:
	var total := 0
	for key in extra.keys():
		total += maxi(0, int(extra[key]))
	return total


static func current_payment(required: Dictionary, extra: Dictionary) -> Dictionary:
	var payment := {}
	for key in required.keys():
		var req := int(required[key])
		if req > 0:
			payment[str(key)] = req
	for key in extra.keys():
		var amount := int(extra[key])
		if amount > 0:
			payment[str(key)] = int(payment.get(str(key), 0)) + amount
	return payment


## Pure allocation step: returns a new extra-allocation map clamped to spare resources.
static func adjusted_extra(plan: Dictionary, extra: Dictionary, faction_id: String, delta: int) -> Dictionary:
	var next: Dictionary = extra.duplicate(true)
	var generic := int(plan.get("generic", 0))
	if delta > 0:
		if extra_total(next) >= generic:
			return next
		var current := int(next.get(faction_id, 0))
		var raw_spare = plan.get("spare", {})
		var spare := int((raw_spare as Dictionary).get(faction_id, 0)) if raw_spare is Dictionary else 0
		if current >= spare:
			return next
		next[faction_id] = current + 1
	elif delta < 0:
		var current2 := int(next.get(faction_id, 0))
		if current2 <= 0:
			return next
		if current2 == 1:
			next.erase(faction_id)
		else:
			next[faction_id] = current2 - 1
	return next


static func open_payment(host, action: Dictionary, plan: Dictionary) -> void:
	var required := {}
	var raw_required = plan.get("required", {})
	if raw_required is Dictionary:
		for key in (raw_required as Dictionary).keys():
			var amount := int((raw_required as Dictionary)[key])
			if amount > 0:
				required[str(key)] = amount
	var extra := {}
	var raw_default = plan.get("default", {})
	if raw_default is Dictionary:
		for key in (raw_default as Dictionary).keys():
			var remainder := int((raw_default as Dictionary)[key]) - int(required.get(str(key), 0))
			if remainder > 0:
				extra[str(key)] = remainder
	host._choice = {
		"payment_action": action.duplicate(true),
		"payment_plan": plan.duplicate(true),
		"payment_required": required,
		"payment_extra": extra,
	}
	render_payment(host)


static func on_payment_adjust(host, faction_id: String, delta: int) -> void:
	if not (host._choice.get("payment_action", null) is Dictionary):
		return
	var plan: Dictionary = host._choice.get("payment_plan", {})
	var extra: Dictionary = host._choice.get("payment_extra", {})
	host._choice["payment_extra"] = adjusted_extra(plan, extra, faction_id, delta)
	render_payment(host)


static func render_payment(host) -> void:
	if host._engine == null:
		host._close_modal()
		return
	var action: Dictionary = host._choice.get("payment_action", {})
	if action.is_empty():
		host._close_modal()
		return
	var plan: Dictionary = host._choice.get("payment_plan", {})
	var required: Dictionary = host._choice.get("payment_required", {})
	var extra: Dictionary = host._choice.get("payment_extra", {})
	host._open_modal("payment", "CHOOSE PAYMENT", true)
	host._modal_close.text = "Cancel"
	var body: VBoxContainer = host._modal_body
	var action_label := UiActionContext.friendly_label(action, host._view_cards, host._content, host._view)
	body.add_child(UiTheme.wrap_label(action_label, 14, UiTheme.AMBER_BRIGHT))
	var raw_cost = plan.get("cost", {})
	var cost_text := UiPresenter.friendly_cost(raw_cost)
	if cost_text != "":
		body.add_child(UiTheme.wrap_label("Cost: %s" % cost_text, 12, UiTheme.TEXT_MUTED))
	body.add_child(
		UiTheme.wrap_label(
			(
				"Choose how to pay the generic cost. Colored pips are required; "
				+ "generic capacity (GEN) pays only generic costs."
			),
			11,
			UiTheme.TEXT_DIM
		)
	)
	body.add_child(UiTheme.divider())
	var raw_available = plan.get("available", {})
	var available: Dictionary = raw_available if raw_available is Dictionary else {}
	var raw_spare = plan.get("spare", {})
	var spare: Dictionary = raw_spare if raw_spare is Dictionary else {}
	var generic := int(plan.get("generic", 0))
	var raw_factions = plan.get("resources", plan.get("factions", []))
	var factions: Array = raw_factions if raw_factions is Array else []
	for raw_faction in factions:
		var faction_id := str(raw_faction)
		var avail := int(available.get(faction_id, 0))
		var req := int(required.get(faction_id, 0))
		if avail <= 0 and req <= 0:
			continue
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override(
			"panel", UiTheme.panel_style(Color(0.065, 0.072, 0.09, 0.9), Color(0.17, 0.19, 0.24, 0.9), 5, 1, 4)
		)
		body.add_child(row_panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row_panel.add_child(row)
		var color := UiPresenter.faction_color(faction_id)
		var name_label := UiTheme.label(faction_id.capitalize(), 12, color.lightened(0.25))
		name_label.custom_minimum_size = Vector2(86, 0)
		row.add_child(name_label)
		var info_text := "Avail %d" % avail
		if req > 0:
			info_text += " · %d pip%s" % [req, "" if req == 1 else "s"]
		var paying := req + int(extra.get(faction_id, 0))
		if paying > 0:
			info_text += " · Pay %d" % paying
		var info_label := UiTheme.label(info_text, 11, UiTheme.TEXT_MUTED)
		info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_label)
		var minus := UiTheme.button("-", "ActionButton")
		minus.tooltip_text = "Pay one less %s" % faction_id.capitalize()
		minus.disabled = int(extra.get(faction_id, 0)) <= 0
		minus.pressed.connect(func(): on_payment_adjust(host, faction_id, -1))
		row.add_child(minus)
		var plus := UiTheme.button("+", "ActionButton")
		plus.tooltip_text = "Pay one more %s" % faction_id.capitalize()
		plus.disabled = (
			generic <= 0
			or int(extra.get(faction_id, 0)) >= int(spare.get(faction_id, 0))
			or extra_total(extra) >= generic
		)
		plus.pressed.connect(func(): on_payment_adjust(host, faction_id, 1))
		row.add_child(plus)
	var assigned := extra_total(extra)
	var remaining := maxi(0, generic - assigned)
	var summary_text := "No generic cost."
	if generic > 0:
		summary_text = "Generic cost assigned: %d / %d" % [assigned, generic]
		if remaining > 0:
			summary_text += " (%d left)" % remaining
	body.add_child(UiTheme.label(summary_text, 12, UiTheme.GREEN if assigned == generic else UiTheme.AMBER_BRIGHT))
	var payment := current_payment(required, extra)
	var valid := LegalActionsScript.payment_is_valid(host._engine, int(host._human_seat), action, payment)
	if assigned == generic and not valid:
		body.add_child(UiTheme.wrap_label("This allocation is not a legal payment for this action.", 11, UiTheme.RED))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(buttons)
	var cancel := UiTheme.button("Cancel", "GhostButton")
	cancel.pressed.connect(func(): host._on_modal_close_pressed())
	buttons.add_child(cancel)
	var confirm := UiTheme.button("Confirm Payment", "PrimaryButton")
	confirm.add_theme_font_size_override("font_size", 14)
	confirm.disabled = not valid
	confirm.pressed.connect(func(): confirm_payment(host))
	buttons.add_child(confirm)


static func confirm_payment(host) -> void:
	var action: Dictionary = host._choice.get("payment_action", {})
	if action.is_empty():
		return
	var payment := current_payment(host._choice.get("payment_required", {}), host._choice.get("payment_extra", {}))
	if not LegalActionsScript.payment_is_valid(host._engine, int(host._human_seat), action, payment):
		return
	var final_action: Dictionary = action.duplicate(true)
	var raw_payload = final_action.get("payload", {})
	if not (raw_payload is Dictionary):
		raw_payload = {}
		final_action["payload"] = raw_payload
	(raw_payload as Dictionary)["payment"] = payment
	host._close_modal()
	host._submit_action(final_action)


## ---- Card info -----------------------------------------------------------


static func open_card_info(host, instance_id: int) -> void:
	var card: Dictionary = host._view_cards.get(str(instance_id), {})
	var title := "CARD - %s" % str(card.get("name", "#%d" % instance_id))
	host._open_modal("info", title, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host._modal_body.add_child(row)
	var preview := UiCardWidget.new()
	var content := _host_content(host)
	preview.configure(
		card, host._card_def_for(card), -1, UiCardWidget.Mode.HAND, {"clickable": false, "content": content}
	)
	preview.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	preview.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(preview)
	var text_column := VBoxContainer.new()
	text_column.add_theme_constant_override("separation", 8)
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(text_column)
	text_column.add_child(
		UiTheme.wrap_label(
			UiBoardView.detail_text(host._view, host._view_cards, host._content, instance_id, -1), 12, UiTheme.TEXT
		)
	)
	text_column.add_child(
		UiTheme.wrap_label(UiCopy.inspect_note(host._view, int(host._human_seat)), 11, UiTheme.TEXT_DIM)
	)


## ---- Pile inspection / target selection ----------------------------------


static func open_pile_modal(host, seat: int, zone_name: String, legal_provider: Callable = Callable()) -> void:
	var report := UiBoardView.pile_report(host._view, host._content, seat, zone_name, int(host._human_seat))
	host._open_modal("pile", str(report.get("title", "PILE")), true)
	var subtitle := str(report.get("subtitle", ""))
	if subtitle != "":
		host._modal_body.add_child(UiTheme.wrap_label(subtitle, 11, UiTheme.TEXT_DIM))
	var raw_entries = report.get("entries", [])
	var entries: Array = raw_entries if raw_entries is Array else []
	var note := str(report.get("note", ""))
	if note != "":
		host._modal_body.add_child(
			UiTheme.label(note, 11, UiTheme.AMBER_BRIGHT if entries.is_empty() else UiTheme.TEXT_DIM)
		)
	if entries.is_empty():
		return
	var can_act := (
		not bool(host._busy)
		and host._engine != null
		and not bool(host._view.get("game_over", false))
		and UiActionView.deciding_seat_for_view(host._view) == int(host._human_seat)
		and legal_provider.is_valid()
	)
	var legal: Array = legal_provider.call() if can_act else []
	var targetable: Dictionary = UiActionContext.targetable_cards(legal) if can_act else {}
	host._modal_body.add_child(UiTheme.divider())
	var raw_card_ids = report.get("cards", [])
	var card_ids: Array = raw_card_ids if raw_card_ids is Array else []
	var lookup := UiBoardView.card_lookup(host._view)
	var any_targetable := false
	for i in range(entries.size()):
		if i > 0:
			host._modal_body.add_child(UiTheme.divider())
		var card_id := int(card_ids[i]) if i < card_ids.size() else -1
		var raw_actions = targetable.get(str(card_id), [])
		var target_actions: Array = raw_actions if raw_actions is Array else []
		var acted := _pile_row(host, lookup, card_id, str(entries[i]), target_actions)
		any_targetable = any_targetable or acted
	if any_targetable:
		host._modal_body.add_child(UiTheme.divider())
		host._modal_body.add_child(
			UiTheme.wrap_label("Select Target on a card to use a legal action that targets it.", 11, UiTheme.AMBER)
		)


static func _pile_row(host, lookup: Dictionary, card_id: int, detail: String, target_actions: Array) -> bool:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host._modal_body.add_child(row)
	var raw_card = lookup.get(str(card_id), null) if card_id >= 0 else null
	if raw_card is Dictionary:
		var card: Dictionary = raw_card
		var preview := UiCardWidget.new()
		var content := _host_content(host)
		preview.configure(
			card,
			host._card_def_for(card),
			-1,
			UiCardWidget.Mode.HAND,
			{"clickable": false, "scale": 0.9, "content": content}
		)
		preview.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		preview.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		row.add_child(preview)
	var detail_label := UiTheme.wrap_label(detail, 12, UiTheme.TEXT)
	detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(detail_label)
	if target_actions.is_empty():
		return false
	var select_button := UiTheme.button("Select Target", "PrimaryButton")
	select_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var labels: Array[String] = []
	for raw_action in target_actions:
		if raw_action is Dictionary:
			labels.append(
				UiActionContext.friendly_label(raw_action as Dictionary, host._view_cards, host._content, host._view)
			)
	select_button.tooltip_text = "\n".join(labels)
	select_button.pressed.connect(_on_pile_target_pressed.bind(host, card_id, target_actions))
	row.add_child(select_button)
	return true


static func _on_pile_target_pressed(host, instance_id: int, actions: Array) -> void:
	if actions.size() == 1 and actions[0] is Dictionary:
		host._close_modal()
		host._submit_human_action(actions[0] as Dictionary)
		return
	open_target_actions_menu(host, instance_id, actions)


static func open_target_actions_menu(host, instance_id: int, actions: Array) -> void:
	var card: Dictionary = host._view_cards.get(str(instance_id), {})
	var title := "CHOOSE TARGET - %s" % str(card.get("name", "#%d" % instance_id))
	host._open_modal("card_menu", title, true)
	host._modal_body.add_child(
		UiTheme.wrap_label(
			UiBoardView.detail_text(host._view, host._view_cards, host._content, instance_id, -1),
			11,
			UiTheme.TEXT_MUTED
		)
	)
	host._modal_body.add_child(UiTheme.divider())
	var shown := 0
	for raw_action in actions:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		var variation := "PrimaryButton" if shown == 0 else "ActionButton"
		var button := UiTheme.button(
			UiActionContext.friendly_label(action, host._view_cards, host._content, host._view), variation
		)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(host._on_modal_action_pressed.bind(action))
		host._modal_body.add_child(button)
		shown += 1
	if shown == 0:
		host._modal_body.add_child(UiTheme.wrap_label("No legal actions right now.", 12, UiTheme.TEXT_DIM))
