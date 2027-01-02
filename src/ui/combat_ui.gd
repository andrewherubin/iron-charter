class_name CombatUI
extends RefCounted
## UI-only combat builder helpers (no rules). Uses legal actions as source of truth.

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiCounterBadges = preload("res://src/ui/counter_badges.gd")


static func legal_declare_attack_actions(legal: Array) -> Array:
	var out: Array = []
	for action in legal:
		if action is Dictionary and str((action as Dictionary).get("type", "")) == "declare_attackers":
			out.append(action)
	return out


static func legal_assign_block_actions(legal: Array) -> Array:
	var out: Array = []
	for action in legal:
		if action is Dictionary and str((action as Dictionary).get("type", "")) == "assign_blockers":
			out.append(action)
	return out


## Returns "attack" for declare_attackers, "block" for assign_blockers, else "".
static func combat_action_kind(action: Dictionary) -> String:
	var action_type := str(action.get("type", ""))
	if action_type == "declare_attackers":
		return "attack"
	if action_type == "assign_blockers":
		return "block"
	return ""


## Merges a declare_attackers action into an existing staged attack selection.
static func merge_attack_selection(selection: Dictionary, action: Dictionary) -> Dictionary:
	var out := selection.duplicate(true)
	if str(action.get("type", "")) != "declare_attackers":
		return out
	var raw_payload = action.get("payload", {})
	if not (raw_payload is Dictionary):
		return out
	var attackers = (raw_payload as Dictionary).get("attackers", [])
	if not (attackers is Array):
		return out
	for entry in attackers:
		if not (entry is Dictionary):
			continue
		var iid := int((entry as Dictionary).get("instance_id", -1))
		var target := int((entry as Dictionary).get("target_seat", -1))
		if iid >= 0 and target >= 0:
			out[str(iid)] = target
	return out


## Merges an assign_blockers action into an existing staged block selection.
static func merge_block_selection(selection: Dictionary, action: Dictionary) -> Dictionary:
	var out := selection.duplicate(true)
	if str(action.get("type", "")) != "assign_blockers":
		return out
	var raw_payload = action.get("payload", {})
	if not (raw_payload is Dictionary):
		return out
	var assignments = (raw_payload as Dictionary).get("assignments", [])
	if not (assignments is Array):
		return out
	for entry in assignments:
		if not (entry is Dictionary):
			continue
		var bid := int((entry as Dictionary).get("blocker_instance_id", -1))
		var aid := int((entry as Dictionary).get("attacker_instance_id", -1))
		if bid >= 0 and aid >= 0:
			out[str(bid)] = aid
	return out


static func remove_staged_instance(selection: Dictionary, instance_id: int) -> Dictionary:
	var out := selection.duplicate(true)
	out.erase(str(instance_id))
	return out


## Extracts every attacker -> possible target seats from all declare_attackers
## legal actions, including combined multi-attacker declarations.
static func attacker_targets(declare_actions: Array) -> Dictionary:
	var targets_by_attacker := {}
	for action in declare_actions:
		if not (action is Dictionary):
			continue
		var payload = (action as Dictionary).get("payload", {})
		if not (payload is Dictionary):
			continue
		var attackers = (payload as Dictionary).get("attackers", [])
		if not (attackers is Array):
			continue
		for entry in attackers:
			if not (entry is Dictionary):
				continue
			var iid := int((entry as Dictionary).get("instance_id", -1))
			var target := int((entry as Dictionary).get("target_seat", -1))
			if iid < 0:
				continue
			var key := str(iid)
			if not targets_by_attacker.has(key):
				targets_by_attacker[key] = []
			var arr: Array = targets_by_attacker[key]
			if not arr.has(target):
				arr.append(target)
	return targets_by_attacker


## Extracts every blocker -> possible attacker instance ids from all
## assign_blockers legal actions, including multi-assignment payloads.
static func blocker_options(block_actions: Array) -> Dictionary:
	var attackers_by_blocker := {}
	for action in block_actions:
		if not (action is Dictionary):
			continue
		var payload = (action as Dictionary).get("payload", {})
		if not (payload is Dictionary):
			continue
		var assignments = (payload as Dictionary).get("assignments", [])
		if not (assignments is Array):
			continue
		for entry in assignments:
			if not (entry is Dictionary):
				continue
			var bid := int((entry as Dictionary).get("blocker_instance_id", -1))
			var aid := int((entry as Dictionary).get("attacker_instance_id", -1))
			if bid < 0:
				continue
			var key := str(bid)
			if not attackers_by_blocker.has(key):
				attackers_by_blocker[key] = []
			var arr: Array = attackers_by_blocker[key]
			if not arr.has(aid):
				arr.append(aid)
	return attackers_by_blocker


static func first_target_for_attacker(declare_actions: Array, instance_id: int) -> int:
	var targets: Dictionary = attacker_targets(declare_actions)
	var arr: Array = targets.get(str(instance_id), [])
	if arr.is_empty():
		return -1
	return int(arr[0])


static func first_attacker_for_blocker(block_actions: Array, blocker_id: int) -> int:
	var attackers: Dictionary = blocker_options(block_actions)
	var arr: Array = attackers.get(str(blocker_id), [])
	if arr.is_empty():
		return -1
	return int(arr[0])


static func attack_summary(selection: Dictionary, cards: Dictionary) -> String:
	if selection.is_empty():
		return ""
	var keys: Array = selection.keys()
	keys.sort_custom(func(a, b): return int(str(a)) < int(str(b)))
	var parts: Array[String] = []
	for key in keys:
		var iid := int(str(key))
		var card_name := _card_name(cards, iid)
		parts.append("%s → P%d" % [card_name, int(selection[key])])
	return "Attackers: " + ", ".join(parts)


static func block_summary(selection: Dictionary, cards: Dictionary) -> String:
	if selection.is_empty():
		return ""
	var keys: Array = selection.keys()
	keys.sort_custom(func(a, b): return int(str(a)) < int(str(b)))
	var parts: Array[String] = []
	for key in keys:
		var blocker_id := int(str(key))
		parts.append("%s blocks %s" % [_card_name(cards, blocker_id), _card_name(cards, int(selection[key]))])
	return "Blocks: " + ", ".join(parts)


static func combat_summary(
	view: Dictionary, cards: Dictionary, human_seat: int, attack_selection: Dictionary, block_selection: Dictionary
) -> String:
	var raw_pending = view.get("pending_decision", {}) if view is Dictionary else {}
	if raw_pending is Dictionary and str((raw_pending as Dictionary).get("type", "")) == "combat":
		var lines := UiBoardView.pending_lines(raw_pending as Dictionary, view, human_seat)
		for preview_line in _combat_preview_lines(raw_pending as Dictionary, cards, {}, view):
			if not lines.has(preview_line):
				lines.append(preview_line)
		if not lines.is_empty():
			return " · ".join(lines)
	if not attack_selection.is_empty():
		return "Staged — " + attack_summary(attack_selection, cards)
	if not block_selection.is_empty():
		return "Staged — " + block_summary(block_selection, cards)
	return ""


## Combat damage preview for every declared attacker (effective power, lethal per blocker,
## Breakthrough excess to the defending player, Vigil/modifier notes, and projected Ward
## absorption). Shared damage arithmetic lives in CombatModifiers; Ward values come from
## PlayerView projections only.
static func combat_preview(
	pending: Dictionary, cards: Dictionary, attacker_orders: Dictionary = {}, view: Dictionary = {}
) -> Dictionary:
	var out := {}
	if str(pending.get("type", "")) != "combat":
		return out
	var raw_declarations = pending.get("declarations", [])
	if not (raw_declarations is Array):
		return out
	for raw_decl in raw_declarations as Array:
		if not (raw_decl is Dictionary):
			continue
		var decl: Dictionary = raw_decl
		var attacker_id := int(decl.get("instance_id", -1))
		if attacker_id < 0 or out.has(str(attacker_id)):
			continue
		var attacker_card: Dictionary = cards.get(str(attacker_id), {})
		var blocker_ids: Array = []
		var raw_blockers = pending.get("blockers", [])
		if raw_blockers is Array:
			for raw_block in raw_blockers as Array:
				if (
					raw_block is Dictionary
					and int((raw_block as Dictionary).get("attacker_instance_id", -1)) == attacker_id
				):
					var bid := int((raw_block as Dictionary).get("blocker_instance_id", -1))
					if bid >= 0:
						blocker_ids.append(bid)
		var blocker_cards: Array = []
		var blocker_vigil := 0
		var blocker_vigil_events: Array = []
		for bid2 in blocker_ids:
			if not cards.has(str(int(bid2))):
				continue
			var raw_blocker_card = cards[str(int(bid2))]
			if not (raw_blocker_card is Dictionary):
				continue
			var blocker_card: Dictionary = raw_blocker_card
			blocker_cards.append(blocker_card)
			var vigil := CombatModifiers.vigil_amount(blocker_card)
			if vigil > 0:
				blocker_vigil += vigil
				blocker_vigil_events.append({"instance_id": int(bid2), "amount": vigil})
		var raw_order = attacker_orders.get(str(attacker_id), [])
		var order: Array = raw_order if raw_order is Array else []
		var preview: Dictionary
		if blocker_cards.is_empty():
			preview = CombatModifiers.preview_attack(
				int(attacker_card.get("power", 0)), CombatModifiers.breakthrough_amount(attacker_card), []
			)
		else:
			preview = CombatModifiers.preview_blocked_attack(attacker_card, blocker_cards, order)
		preview["attacker_id"] = attacker_id
		preview["attacker_name"] = _card_name(cards, attacker_id)
		preview["target_seat"] = int(decl.get("target_seat", -1))
		preview["blocker_ids"] = blocker_ids.duplicate()
		preview["base_power"] = int(attacker_card.get("base_power", int(attacker_card.get("power", 0))))
		preview["power_modified"] = int(preview.get("attacker_power", 0)) != int(preview["base_power"])
		preview["attacker_cannot_be_blocked"] = CapabilityRules.cannot_be_blocked(attacker_card)
		preview["attacker_must_be_blocked"] = CapabilityRules.must_be_blocked(attacker_card)
		preview["blocker_vigil"] = blocker_vigil
		preview["blocker_vigil_events"] = blocker_vigil_events
		var target_seat := int(preview.get("target_seat", -1))
		var target_ward := UiCounterBadges.seat_counter(view, target_seat, "ward") if not view.is_empty() else 0
		var player_damage := maxi(0, int(preview.get("player_damage", 0)))
		var ward_absorbed := mini(player_damage, target_ward) if target_ward > 0 else 0
		preview["target_ward"] = target_ward
		preview["ward_absorbed"] = ward_absorbed
		preview["life_damage"] = player_damage - ward_absorbed
		out[str(attacker_id)] = preview
	return out


static func _combat_preview_lines(
	pending: Dictionary, cards: Dictionary, attacker_orders: Dictionary = {}, view: Dictionary = {}
) -> Array[String]:
	var lines: Array[String] = []
	var previews := combat_preview(pending, cards, attacker_orders, view)
	var keys: Array = previews.keys()
	keys.sort_custom(func(a, b): return int(str(a)) < int(str(b)))
	for key in keys:
		var preview: Dictionary = previews[key]
		var attacker_id := int(preview.get("attacker_id", -1))
		var attacker_card: Dictionary = cards.get(str(attacker_id), {})
		if (
			not attacker_card.has("power")
			and not attacker_card.has("toughness")
			and CombatModifiers.breakthrough_amount(attacker_card) == 0
		):
			continue
		var attacker_name := str(preview.get("attacker_name", _card_name(cards, attacker_id)))
		var target_seat := int(preview.get("target_seat", -1))
		var power_suffix := _preview_power_suffix(preview)
		var flag_suffix := _preview_flag_suffix(preview)
		if not bool(preview.get("blocked", false)):
			var line_unblocked := (
				"%s %d power%s%s → P%d"
				% [
					attacker_name,
					int(preview.get("player_damage", 0)),
					power_suffix,
					flag_suffix,
					target_seat,
				]
			)
			lines.append(line_unblocked + _preview_ward_suffix(preview, target_seat))
			continue
		var parts: Array[String] = []
		for raw_assignment in preview.get("blockers", []):
			if not (raw_assignment is Dictionary):
				continue
			var assignment: Dictionary = raw_assignment
			var blocker_id := int(assignment.get("instance_id", -1))
			parts.append(
				(
					"%s takes %d (lethal %d)"
					% [
						_card_name(cards, blocker_id),
						int(assignment.get("assigned", 0)),
						int(assignment.get("lethal", 0))
					]
				)
			)
		var line := (
			"%s %d power%s%s: %s"
			% [
				attacker_name,
				int(preview.get("attacker_power", 0)),
				power_suffix,
				flag_suffix,
				", ".join(parts),
			]
		)
		var player_damage := int(preview.get("player_damage", 0))
		if int(preview.get("breakthrough", 0)) > 0 and player_damage > 0:
			line = (
				line
				+ (
					" · Breakthrough %d → P%d takes %d"
					% [int(preview.get("breakthrough", 0)), target_seat, player_damage]
				)
			)
		elif player_damage > 0:
			line += " → P%d takes %d" % [target_seat, player_damage]
		line += _preview_ward_suffix(preview, target_seat)
		if int(preview.get("blocker_vigil", 0)) > 0:
			line += " · Vigil -%d when blocking" % int(preview.get("blocker_vigil", 0))
		lines.append(line)
	return lines


static func _required_block_names(pending: Dictionary, cards: Dictionary, defender: int) -> Array[String]:
	var names: Array[String] = []
	var raw_declarations = pending.get("declarations", [])
	if not (raw_declarations is Array):
		return names
	for raw_decl in raw_declarations as Array:
		if not (raw_decl is Dictionary):
			continue
		var decl: Dictionary = raw_decl
		if int(decl.get("target_seat", -1)) != defender:
			continue
		var attacker_id := int(decl.get("instance_id", -1))
		var attacker_card: Dictionary = cards.get(str(attacker_id), {})
		if CapabilityRules.must_be_blocked(attacker_card):
			names.append(_card_name(cards, attacker_id))
	return names


static func _preview_flag_suffix(preview: Dictionary) -> String:
	var suffix := ""
	if bool(preview.get("attacker_cannot_be_blocked", false)):
		suffix += " (cannot be blocked)"
	elif bool(preview.get("attacker_must_be_blocked", false)):
		suffix += " (must be blocked if able)"
	return suffix


static func _preview_power_suffix(preview: Dictionary) -> String:
	if not bool(preview.get("power_modified", false)):
		return ""
	var base_power := int(preview.get("base_power", 0))
	var effective := int(preview.get("attacker_power", 0))
	return " (base %d, modifiers %+d)" % [base_power, effective - base_power]


static func _preview_ward_suffix(preview: Dictionary, target_seat: int) -> String:
	var absorbed := int(preview.get("ward_absorbed", 0))
	if absorbed <= 0:
		return ""
	var life_damage := int(preview.get("life_damage", 0))
	if life_damage <= 0:
		return " · Ward absorbs %d (no life loss)" % absorbed
	return " · Ward absorbs %d, P%d loses %d life" % [absorbed, target_seat, life_damage]


## Blocked attackers in declaration order with their blockers in assignment order.
static func blocked_attackers(pending: Dictionary, cards: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if str(pending.get("type", "")) != "combat":
		return out
	var raw_declarations = pending.get("declarations", [])
	var raw_blockers = pending.get("blockers", [])
	if not (raw_declarations is Array):
		return out
	for raw_decl in raw_declarations:
		if not (raw_decl is Dictionary):
			continue
		var decl: Dictionary = raw_decl
		var attacker_id := int(decl.get("instance_id", -1))
		if attacker_id < 0:
			continue
		var blocker_ids: Array[int] = []
		if raw_blockers is Array:
			for raw_block in raw_blockers:
				if (
					raw_block is Dictionary
					and int((raw_block as Dictionary).get("attacker_instance_id", -1)) == attacker_id
				):
					var blocker_id := int((raw_block as Dictionary).get("blocker_instance_id", -1))
					if blocker_id >= 0:
						blocker_ids.append(blocker_id)
		if blocker_ids.is_empty():
			continue
		(
			out
			. append(
				{
					"attacker_id": attacker_id,
					"attacker_name": _card_name(cards, attacker_id),
					"blocker_ids": blocker_ids,
				}
			)
		)
	return out


static func blocker_order_required(pending: Dictionary) -> bool:
	for entry in blocked_attackers(pending):
		if (entry.get("blocker_ids", []) as Array).size() > 1:
			return true
	return false


static func default_attacker_orders(pending: Dictionary) -> Dictionary:
	var orders := {}
	for entry in blocked_attackers(pending):
		var ids: Array = entry.get("blocker_ids", [])
		if ids.size() > 1:
			orders[str(int(entry.get("attacker_id", -1)))] = ids.duplicate()
	return orders


static func resolve_combat_action(actor: int, attacker_orders: Dictionary = {}) -> Dictionary:
	var payload := {}
	if not attacker_orders.is_empty():
		payload["attacker_orders"] = attacker_orders
	return {"actor": actor, "type": "resolve_combat", "payload": payload}


## Concise center-bar instruction for pending combat steps, or {} when no
## combat decision is active. Rotates between human and opponent turns.
static func combat_status(
	view: Dictionary, cards: Dictionary, human_seat: int, block_selection: Dictionary
) -> Dictionary:
	var result := {}
	if view.is_empty() or bool(view.get("game_over", false)):
		return result
	var raw_pending = view.get("pending_decision", {})
	if not (raw_pending is Dictionary) or (raw_pending as Dictionary).is_empty():
		return result
	var pending: Dictionary = raw_pending
	var step := str(pending.get("step", ""))
	if str(pending.get("type", "")) != "combat" or step not in ["blocks", "resolve", "damage"]:
		return result
	var attacker_seat := int(pending.get("attacker_seat", -1))
	if step == "blocks":
		var defender_seats: Array[int] = []
		var defenders = pending.get("pending_defenders", [])
		if defenders is Array:
			for raw_defender in defenders as Array:
				_seat_list_append(defender_seats, int(raw_defender))
		if defender_seats.has(human_seat):
			var required_names := _required_block_names(pending, cards, human_seat)
			if not required_names.is_empty():
				result = {
					"text": "Must block %s if able - stage blockers, then Confirm Blocks" % ", ".join(required_names),
					"active": true,
				}
			elif block_selection.is_empty():
				result = {
					"text":
					(
						"Drag or click a ready unit to stage a block, then Confirm Blocks - or click Skip Blocks"
						+ " (all defenders' blocks are revealed together)"
					),
					"active": true,
				}
			else:
				result = {
					"text":
					"Staged - %s - click Confirm Blocks to submit your blocks" % block_summary(block_selection, cards),
					"active": true,
				}
		else:
			var waiting := "Opponent is choosing blockers..."
			if defender_seats.size() > 1:
				var labels: Array[String] = []
				for defender_seat in defender_seats:
					labels.append("P%d" % defender_seat)
				waiting += " (simultaneous: %s)" % ", ".join(labels)
			result = {"text": waiting, "active": false}
		return result
	if attacker_seat == human_seat:
		var preview_lines := _combat_preview_lines(pending, cards, {}, view)
		var preview_suffix := "" if preview_lines.is_empty() else " · " + " · ".join(preview_lines)
		if blocker_order_required(pending):
			result = {
				"text": "Combat is ready - click Resolve Combat to order blockers and apply damage" + preview_suffix,
				"active": true,
			}
		else:
			result = {"text": "Combat is ready - click Resolve Combat to apply damage" + preview_suffix, "active": true}
		result["previews"] = combat_preview(pending, cards, {}, view)
	else:
		result = {"text": "Waiting for combat to resolve...", "active": false}
	return result


static func _seat_list_append(seats: Array[int], seat: int) -> void:
	if seat >= 0 and not seats.has(seat):
		seats.append(seat)


static func _render_attack_builder(ui, declare_actions: Array, parent: Node = null) -> void:
	var box := _container(ui, parent)
	var targets_by_attacker := attacker_targets(declare_actions)
	box.add_child(_section_header("DECLARE ATTACKERS", "Select ready units and targets, then confirm."))
	var cards: Dictionary = _ui_cards(ui)
	if not ui._attack_selection.is_empty():
		var summary := UiTheme.wrap_label(attack_summary(ui._attack_selection, cards), 12, UiTheme.AMBER_BRIGHT)
		box.add_child(summary)
	var keys: Array = targets_by_attacker.keys()
	keys.sort_custom(func(a, b): return int(str(a)) < int(str(b)))
	for key in keys:
		var iid := int(str(key))
		var card: Dictionary = cards.get(str(iid), {})
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override(
			"panel", UiTheme.panel_style(Color(0.07, 0.08, 0.1, 0.85), Color(0.18, 0.2, 0.25, 1), 5, 1, 4)
		)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row_panel.add_child(row)
		box.add_child(row_panel)
		var cb := CheckBox.new()
		cb.text = _attacker_text(card, iid)
		cb.clip_text = true
		cb.add_theme_font_size_override("font_size", 12)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.button_pressed = ui._attack_selection.has(key)
		cb.tooltip_text = "Select %s as an attacker" % _card_name(cards, iid)
		var faction := UiPresenter.card_primary_faction(card)
		if faction != "":
			cb.add_theme_color_override("font_color", UiPresenter.faction_color(faction).lightened(0.5))
		cb.toggled.connect(ui._on_attack_toggle.bind(iid))
		row.add_child(cb)
		var targets: Array = targets_by_attacker[key]
		var opt := OptionButton.new()
		var selected_target := int(ui._attack_selection.get(key, int(targets[0]) if not targets.is_empty() else -1))
		for i in range(targets.size()):
			var target_seat := int(targets[i])
			opt.add_item("→ P%d %s" % [target_seat, _seat_name(ui, target_seat)], target_seat)
			if target_seat == selected_target:
				opt.select(i)
		opt.disabled = not ui._attack_selection.has(key)
		opt.custom_minimum_size = Vector2(118, 0)
		opt.add_theme_font_size_override("font_size", 12)
		opt.item_selected.connect(ui._on_attack_target_selected.bind(iid, opt))
		row.add_child(opt)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	var declare_button := UiTheme.button("Confirm Attack (%d)" % ui._attack_selection.size(), "PrimaryButton")
	declare_button.add_theme_font_size_override("font_size", 14)
	declare_button.disabled = ui._attack_selection.is_empty()
	declare_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	declare_button.pressed.connect(ui._submit_declared_attackers)
	buttons.add_child(declare_button)
	var clear_button := UiTheme.button("Clear", "GhostButton")
	clear_button.pressed.connect(ui._clear_attack_selection)
	buttons.add_child(clear_button)


static func render_block_builder(ui, block_actions: Array, parent: Node = null) -> void:
	var box := _container(ui, parent)
	var attackers_by_blocker := blocker_options(block_actions)
	box.add_child(
		_section_header(
			"ASSIGN BLOCKERS",
			(
				"Stage blockers and targets, then click Confirm Blocks to submit. "
				+ "All defenders submit simultaneously and reveal together."
			)
		)
	)
	var cards: Dictionary = _ui_cards(ui)
	if not ui._block_selection.is_empty():
		var summary := UiTheme.wrap_label(block_summary(ui._block_selection, cards), 12, UiTheme.AMBER_BRIGHT)
		box.add_child(summary)
	var keys: Array = attackers_by_blocker.keys()
	keys.sort_custom(func(a, b): return int(str(a)) < int(str(b)))
	for key in keys:
		var bid := int(str(key))
		var card: Dictionary = cards.get(str(bid), {})
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override(
			"panel", UiTheme.panel_style(Color(0.07, 0.08, 0.1, 0.85), Color(0.18, 0.2, 0.25, 1), 5, 1, 4)
		)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row_panel.add_child(row)
		box.add_child(row_panel)
		var cb := CheckBox.new()
		cb.text = _attacker_text(card, bid)
		cb.clip_text = true
		cb.add_theme_font_size_override("font_size", 12)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.button_pressed = ui._block_selection.has(key)
		cb.tooltip_text = "Select %s as a blocker" % _card_name(cards, bid)
		var faction := UiPresenter.card_primary_faction(card)
		if faction != "":
			cb.add_theme_color_override("font_color", UiPresenter.faction_color(faction).lightened(0.5))
		cb.toggled.connect(ui._on_block_toggle.bind(bid))
		row.add_child(cb)
		var attackers: Array = attackers_by_blocker[key]
		var opt := OptionButton.new()
		var selected_attacker := int(
			ui._block_selection.get(key, int(attackers[0]) if not attackers.is_empty() else -1)
		)
		for i in range(attackers.size()):
			var attacker_id := int(attackers[i])
			opt.add_item("Block %s" % _card_name(cards, attacker_id), attacker_id)
			if attacker_id == selected_attacker:
				opt.select(i)
		opt.disabled = not ui._block_selection.has(key)
		opt.custom_minimum_size = Vector2(132, 0)
		opt.add_theme_font_size_override("font_size", 12)
		opt.item_selected.connect(ui._on_block_target_selected.bind(bid, opt))
		row.add_child(opt)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	var assign_button := UiTheme.button("Confirm Blocks (%d)" % ui._block_selection.size(), "PrimaryButton")
	assign_button.add_theme_font_size_override("font_size", 14)
	assign_button.disabled = ui._block_selection.is_empty()
	assign_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	assign_button.pressed.connect(ui._submit_declared_blocks)
	buttons.add_child(assign_button)
	var clear_button := UiTheme.button("Clear", "GhostButton")
	clear_button.pressed.connect(ui._clear_block_selection)
	buttons.add_child(clear_button)


static func _container(ui, parent: Node) -> Node:
	if parent != null:
		return parent
	return ui._actions_box


static func _ui_cards(ui) -> Dictionary:
	var raw = ui.get("_view_cards")
	if raw is Dictionary and not raw.is_empty():
		return raw
	if ui._engine == null:
		return {}
	var engine_state = ui._engine.state
	var out := {}
	for key in engine_state.card_instances.keys():
		out[str(key)] = engine_state.card_instances[key]
	return out


static func _card_name(cards: Dictionary, instance_id: int) -> String:
	var raw = cards.get(str(instance_id), null)
	if raw is Dictionary and str((raw as Dictionary).get("name", "")) != "":
		return str((raw as Dictionary).get("name", ""))
	return "#%d" % instance_id


static func _attacker_text(card: Dictionary, instance_id: int) -> String:
	var card_name := str(card.get("name", "#%d" % instance_id))
	if card.has("power") or card.has("toughness"):
		return "%s %d/%d" % [card_name, int(card.get("power", 0)), int(card.get("toughness", 0))]
	return card_name


static func _seat_name(ui, seat: int) -> String:
	var raw_view = ui.get("_view")
	if raw_view is Dictionary:
		var players = (raw_view as Dictionary).get("players", [])
		if players is Array:
			for raw in players:
				if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) == seat:
					var display := str((raw as Dictionary).get("name", ""))
					if display != "":
						return display
	return "Player"


static func _section_header(title: String, hint: String) -> VBoxContainer:
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 1)
	header.add_child(UiTheme.label(title, 13, UiTheme.AMBER_BRIGHT))
	header.add_child(UiTheme.wrap_label(hint, 11, UiTheme.TEXT_DIM))
	return header
