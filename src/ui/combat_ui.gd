class_name CombatUI
extends RefCounted
## UI-only combat builder helpers (no rules). Uses legal actions as source of truth.

const UiPresenter = preload("res://src/ui/ui_presenter.gd")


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


static func render_attack_builder(ui, declare_actions: Array) -> void:
	var targets_by_attacker := attacker_targets(declare_actions)
	var hdr := Label.new()
	hdr.text = "[COMBAT] Declare attackers (select attackers + targets)"
	hdr.add_theme_color_override("font_color", Color(0.98, 0.75, 0.45, 1))
	ui._actions_box.add_child(hdr)

	for key in targets_by_attacker.keys():
		var iid := int(str(key))
		var card: Dictionary = ui._engine.state.card_instances.get(str(iid), {})
		var cname := str(card.get("name", "#" + str(iid)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		ui._actions_box.add_child(row)
		var cb := CheckBox.new()
		cb.text = cname
		cb.button_pressed = ui._attack_selection.has(key)
		cb.toggled.connect(ui._on_attack_toggle.bind(iid))
		row.add_child(cb)
		var targets: Array = targets_by_attacker[key]
		var opt := OptionButton.new()
		for i in range(targets.size()):
			var tseat := int(targets[i])
			opt.add_item("Target P%d" % tseat, tseat)
			var selected_target := int(ui._attack_selection.get(key, targets[0]))
			if tseat == selected_target:
				opt.select(i)
		opt.item_selected.connect(ui._on_attack_target_selected.bind(iid, opt))
		opt.disabled = not ui._attack_selection.has(key)
		row.add_child(opt)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	ui._actions_box.add_child(btn_row)
	var declare_btn := Button.new()
	declare_btn.text = "Declare Attack (%d)" % ui._attack_selection.size()
	declare_btn.disabled = ui._attack_selection.is_empty()
	declare_btn.pressed.connect(ui._submit_declared_attackers)
	btn_row.add_child(declare_btn)
	var clear_btn := Button.new()
	clear_btn.text = "Clear"
	clear_btn.pressed.connect(ui._clear_attack_selection)
	btn_row.add_child(clear_btn)


static func render_block_builder(ui, block_actions: Array) -> void:
	var attackers_by_blocker := blocker_options(block_actions)
	var hdr := Label.new()
	hdr.text = "[COMBAT] Assign blockers (select blocker + attacker to block)"
	hdr.add_theme_color_override("font_color", Color(0.98, 0.75, 0.45, 1))
	ui._actions_box.add_child(hdr)

	for key in attackers_by_blocker.keys():
		var bid := int(str(key))
		var card: Dictionary = ui._engine.state.card_instances.get(str(bid), {})
		var cname := str(card.get("name", "#" + str(bid)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		ui._actions_box.add_child(row)
		var cb := CheckBox.new()
		cb.text = cname
		cb.button_pressed = ui._block_selection.has(key)
		cb.toggled.connect(ui._on_block_toggle.bind(bid))
		row.add_child(cb)
		var attackers: Array = attackers_by_blocker[key]
		var opt := OptionButton.new()
		for i in range(attackers.size()):
			var aid := int(attackers[i])
			var ac: Dictionary = ui._engine.state.card_instances.get(str(aid), {})
			var aname := str(ac.get("name", "#" + str(aid)))
			opt.add_item("Block %s" % aname, aid)
			var selected := int(ui._block_selection.get(key, attackers[0]))
			if aid == selected:
				opt.select(i)
		opt.item_selected.connect(ui._on_block_target_selected.bind(bid, opt))
		opt.disabled = not ui._block_selection.has(key)
		row.add_child(opt)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	ui._actions_box.add_child(btn_row)
	var assign_btn := Button.new()
	assign_btn.text = "Assign Blocks (%d)" % ui._block_selection.size()
	assign_btn.disabled = ui._block_selection.is_empty()
	assign_btn.pressed.connect(ui._submit_declared_blocks)
	btn_row.add_child(assign_btn)
	var clear_btn := Button.new()
	clear_btn.text = "Clear"
	clear_btn.pressed.connect(ui._clear_block_selection)
	btn_row.add_child(clear_btn)
