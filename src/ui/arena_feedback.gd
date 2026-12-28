class_name UiArenaFeedback
extends RefCounted
## Executes shared UI feedback (beams, pulses, floating text) from engine events.
## Pure presentation only: never reads or changes game rules/state.

const UiMotion = preload("res://src/ui/ui_motion.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiCounterBadges = preload("res://src/ui/counter_badges.gd")


static func capture_previous(arena) -> void:
	arena._prev_widget_centers = {}
	for key in arena._card_widgets.keys():
		var widget = arena._card_widgets[key]
		if widget is Control and is_instance_valid(widget) and (widget as Control).is_inside_tree():
			arena._prev_widget_centers[str(key)] = (widget as Control).get_global_rect().get_center()
	arena._card_widgets = {}
	arena._doctrine_widgets = {}


static func clear(arena) -> void:
	arena._card_widgets = {}
	arena._doctrine_widgets = {}
	arena._prev_widget_centers = {}


static func play(arena, events: Array) -> void:
	if arena == null or not is_instance_valid(arena) or not arena.is_inside_tree():
		return
	var plan := UiMotion.plan_feedback(events, int(arena._human_seat))
	if plan.is_empty():
		return
	await arena.get_tree().process_frame
	if arena == null or not is_instance_valid(arena) or not arena.is_inside_tree():
		return
	for raw_spec in plan:
		if raw_spec is Dictionary:
			_execute(arena, raw_spec as Dictionary)


static func _execute(arena, spec: Dictionary) -> void:
	match str(spec.get("kind", "")):
		"spawn":
			_play_spawn(arena, spec)
		"move":
			_play_move(arena, spec)
		"processed":
			_play_processed(arena, spec)
		"draw":
			_play_draw(arena, spec)
		"attack":
			_play_attack(arena, spec)
		"block":
			_play_block(arena, spec)
		"damage_unit":
			_play_damage_unit(arena, spec)
		"damage_player":
			_play_damage_player(arena, spec)
		"destroyed":
			_play_destroyed(arena, spec)
		"sacrificed":
			_play_sacrificed(arena, spec)
		"leader_left":
			_play_leader_left(arena, spec)
		"exile":
			_play_exile(arena, spec)
		"return_from_exile":
			_play_return_from_exile(arena, spec)
		"exile_on_death":
			_play_exile_on_death(arena, spec)
		"reclaimed":
			_play_reclaimed(arena, spec)
		"processing_left":
			_play_processing_left(arena, spec)
		"resource_capacity_lost":
			_play_resource_capacity_lost(arena, spec)
		"token_removed":
			_play_token_removed(arena, spec)
		"pinned":
			_play_pinned(arena, spec)
		"shield":
			_play_shield(arena, spec)
		"debt":
			_play_debt(arena, spec)
		"counter_change":
			_play_counter_change(arena, spec)
		"doctrine":
			var doctrine_widget = arena._doctrine_widgets.get(int(spec.get("seat", -1)), null)
			if doctrine_widget is Control:
				UiMotion.pulse(doctrine_widget as Control, 0.12, 0.3)
				UiMotion.flash(doctrine_widget as Control, Color(1, 0.9, 0.65, 1), 0.3)
		"ability":
			var ability_widget = _widget_for(arena, int(spec.get("instance_id", -1)))
			if ability_widget != null:
				UiMotion.pulse(ability_widget as Control, 0.14, 0.3)
				UiMotion.flash(ability_widget as Control, Color(1, 0.86, 0.55, 1), 0.32)
				var ability_name := str(spec.get("name", ""))
				if ability_name != "":
					_float(
						arena,
						(ability_widget as Control).get_global_rect().get_center(),
						ability_name,
						UiTheme.AMBER_BRIGHT,
						13,
						26.0,
						0.85
					)
		"life":
			_play_life(arena, spec)
		"resource_capacity":
			_play_resource_capacity(arena, spec)
		"phase":
			_play_phase(arena, spec)
		_:
			pass


static func _play_spawn(arena, spec: Dictionary) -> void:
	var iid := int(spec.get("instance_id", -1))
	var widget := _widget_for(arena, iid)
	if widget == null:
		return
	UiMotion.pop_in(widget as Control, 0.72, 0.26)
	var prev = arena._prev_widget_centers.get(str(iid), null)
	if prev is Vector2:
		_beam(
			arena, prev as Vector2, (widget as Control).get_global_rect().get_center(), UiTheme.AMBER_BRIGHT, 3.0, 0.34
		)


static func _play_move(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var iid := int(spec.get("instance_id", -1))
	var target := _section_panel(arena, seat, str(spec.get("target", "graveyard")))
	if target == null:
		return
	UiMotion.pulse(target, 0.08, 0.28)
	UiMotion.flash(target, Color(1, 0.88, 0.6, 0.9), 0.3)
	var from := _center_or_zero(arena, iid)
	if from != Vector2.ZERO:
		_beam(arena, from, target.get_global_rect().get_center(), UiTheme.AMBER, 3.0, 0.32)


static func _play_processed(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var iid := int(spec.get("instance_id", -1))
	var faction := str(spec.get("resource_faction", ""))
	var target := _section_panel(arena, seat, "processed")
	var resources := _section_panel(arena, seat, "resources")
	if target != null:
		UiMotion.pulse(target, 0.08, 0.3)
		UiMotion.flash(target, Color(1, 0.86, 0.55, 1), 0.35)
		var from := _center_or_zero(arena, iid)
		if from != Vector2.ZERO:
			_beam(arena, from, target.get_global_rect().get_center(), UiTheme.AMBER, 3.0, 0.34)
	if resources != null and faction != "":
		_float(
			arena,
			resources.get_global_rect().get_center(),
			"+1 %s" % faction.capitalize(),
			UiTheme.GREEN,
			15,
			26.0,
			0.95
		)


static func _play_draw(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var iid := int(spec.get("instance_id", -1))
	var widget := _widget_for(arena, iid)
	var deck := _section_panel(arena, seat, "deck")
	var hand := _section_panel(arena, seat, "hand")
	var to_center := Vector2.ZERO
	if widget != null:
		UiMotion.pop_in(widget as Control, 0.86, 0.22)
		to_center = (widget as Control).get_global_rect().get_center()
	elif hand != null:
		UiMotion.pulse(hand, 0.06, 0.24)
		to_center = hand.get_global_rect().get_center()
	if deck != null and to_center != Vector2.ZERO:
		_beam(arena, deck.get_global_rect().get_center(), to_center, Color(0.55, 0.78, 0.95, 1), 2.5, 0.3)


static func _play_attack(arena, spec: Dictionary) -> void:
	var target_seat := int(spec.get("target_seat", -1))
	var iid := int(spec.get("instance_id", -1))
	var widget := _widget_for(arena, iid)
	if widget != null:
		UiMotion.pulse(widget as Control, 0.16, 0.3)
		UiMotion.flash(widget as Control, Color(1, 0.9, 0.65, 1), 0.3)
	var from := _center_or_zero(arena, iid)
	var life := _life_label(arena, target_seat)
	if life != null and from != Vector2.ZERO:
		var to := life.get_global_rect().get_center()
		_beam(arena, from, to, UiTheme.AMBER_BRIGHT, 4.0, 0.4)
		_float(arena, (from + to) * 0.5, "ATTACK", UiTheme.AMBER_BRIGHT, 13, 20.0, 0.7)
	var bar = _bar_for_seat(arena, target_seat)
	if bar is Control:
		UiMotion.pulse(bar as Control, 0.02, 0.28)


static func _play_block(arena, spec: Dictionary) -> void:
	var blocker_id := int(spec.get("blocker_id", -1))
	var attacker_id := int(spec.get("attacker_id", -1))
	var blocker_widget := _widget_for(arena, blocker_id)
	var attacker_widget := _widget_for(arena, attacker_id)
	if blocker_widget != null:
		UiMotion.pulse(blocker_widget as Control, 0.14, 0.3)
		UiMotion.flash(blocker_widget as Control, Color(0.65, 0.95, 0.92, 1), 0.3)
	if attacker_widget != null:
		UiMotion.pulse(attacker_widget as Control, 0.1, 0.3)
		UiMotion.flash(attacker_widget as Control, Color(0.75, 0.95, 0.95, 0.95), 0.3)
	var from := _center_or_zero(arena, blocker_id)
	var to := _center_or_zero(arena, attacker_id)
	if from != Vector2.ZERO and to != Vector2.ZERO:
		_beam(arena, from, to, UiTheme.TEAL, 3.5, 0.36)
		_float(arena, (from + to) * 0.5, "BLOCK", UiTheme.TEAL, 13, 20.0, 0.7)


static func _play_damage_unit(arena, spec: Dictionary) -> void:
	var target_id := int(spec.get("target_id", -1))
	var source_id := int(spec.get("source_id", -1))
	var amount := int(spec.get("amount", 0))
	var target_widget := _widget_for(arena, target_id)
	if target_widget != null:
		UiMotion.shake(target_widget as Control, 0.045, 0.26)
		UiMotion.flash(target_widget as Control, Color(1, 0.58, 0.54, 1), 0.34)
	var target_center := _center_or_zero(arena, target_id)
	var source_center := _center_or_zero(arena, source_id)
	if source_center != Vector2.ZERO and target_center != Vector2.ZERO:
		_beam(arena, source_center, target_center, Color(1, 0.55, 0.5, 1), 3.5, 0.3)
	if amount > 0 and target_center != Vector2.ZERO:
		_float(arena, target_center, "-%d" % amount, Color(1, 0.48, 0.44, 1), 20, 36.0, 0.95)


static func _play_damage_player(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var amount := int(spec.get("amount", 0))
	var life := _life_label(arena, seat)
	if life == null:
		return
	var center := life.get_global_rect().get_center()
	UiMotion.flash(life, Color(1, 0.58, 0.54, 1), 0.34)
	UiMotion.shake(life, 0.06, 0.3)
	var bar = _bar_for_seat(arena, seat)
	if bar is Control:
		UiMotion.pulse(bar as Control, 0.02, 0.28)
	var attacker_center := _center_or_zero(arena, int(spec.get("attacker_id", -1)))
	if attacker_center != Vector2.ZERO:
		_beam(arena, attacker_center, center, Color(1, 0.55, 0.5, 1), 4.0, 0.36)
	if amount > 0:
		_float(arena, center + Vector2(0, 12), "-%d" % amount, Color(1, 0.48, 0.44, 1), 20, 32.0, 0.95)


static func _play_destroyed(arena, spec: Dictionary) -> void:
	var iid := int(spec.get("instance_id", -1))
	var center := _center_or_zero(arena, iid)
	if center == Vector2.ZERO:
		var tile := _section_panel(arena, int(spec.get("seat", -1)), "graveyard")
		if tile != null:
			center = tile.get_global_rect().get_center()
	if center != Vector2.ZERO:
		_float(arena, center + Vector2(0, 24), "DESTROYED", Color(1, 0.58, 0.52, 1), 12, 14.0, 0.95)
	var grave := _section_panel(arena, int(spec.get("seat", -1)), "graveyard")
	if grave != null:
		UiMotion.flash(grave, Color(1, 0.72, 0.65, 0.85), 0.3)


static func _play_sacrificed(arena, spec: Dictionary) -> void:
	var iid := int(spec.get("instance_id", -1))
	var center := _center_or_zero(arena, iid)
	if center == Vector2.ZERO:
		var grave := _section_panel(arena, int(spec.get("seat", -1)), "graveyard")
		if grave != null:
			center = grave.get_global_rect().get_center()
	if center != Vector2.ZERO:
		_float(arena, center + Vector2(0, 24), "SACRIFICED", Color(0.82, 0.62, 0.98, 1), 12, 14.0, 0.95)
	if not bool(spec.get("token", false)):
		var grave_tile := _section_panel(arena, int(spec.get("seat", -1)), "graveyard")
		if grave_tile != null:
			UiMotion.flash(grave_tile, Color(0.82, 0.62, 0.98, 0.85), 0.3)


static func _play_leader_left(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var reason := str(spec.get("reason", ""))
	var text := "LEADER RETURNED"
	var tint := UiTheme.AMBER_BRIGHT
	if reason == "sacrificed":
		text = "LEADER SACRIFICED"
		tint = Color(0.82, 0.62, 0.98, 1)
	elif reason == "exiled":
		text = "LEADER EXILED"
		tint = Color(0.78, 0.62, 0.98, 1)
	var center := _center_or_zero(arena, int(spec.get("instance_id", -1)))
	if center != Vector2.ZERO:
		_float(arena, center, text, tint, 13, 26.0, 0.95)
	var leader_panel := _section_panel(arena, seat, "leader")
	if leader_panel != null:
		UiMotion.pulse(leader_panel, 0.08, 0.3)
		UiMotion.flash(leader_panel, Color(1, 0.86, 0.55, 1), 0.32)


static func _play_exile(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var iid := int(spec.get("instance_id", -1))
	var is_token := bool(spec.get("token", false))
	var to_exile := bool(spec.get("to_exile", not is_token))
	var center := _center_or_zero(arena, iid)
	var target := _section_panel(arena, seat, "exile")
	if target != null:
		UiMotion.pulse(target, 0.08, 0.3)
		UiMotion.flash(target, Color(0.82, 0.62, 0.98, 0.95), 0.34)
		if center != Vector2.ZERO and to_exile:
			_beam(arena, center, target.get_global_rect().get_center(), Color(0.78, 0.58, 0.95, 1), 3.0, 0.34)
	if center != Vector2.ZERO:
		var text := "EXILED" if to_exile else "REMOVED"
		_float(arena, center + Vector2(0, 24), text, Color(0.82, 0.68, 1, 1), 12, 16.0, 0.95)


static func _play_return_from_exile(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var iid := int(spec.get("instance_id", -1))
	var to_zone := str(spec.get("to_zone", ""))
	var target_key := "hand"
	if to_zone == "leader_zone":
		target_key = "leader"
	elif to_zone == "battlefield":
		target_key = "units"
	var target := _section_panel(arena, seat, target_key)
	if target != null:
		UiMotion.pulse(target, 0.08, 0.3)
		UiMotion.flash(target, Color(0.82, 0.68, 1, 0.95), 0.34)
	var center := _center_or_zero(arena, iid)
	if target != null and center != Vector2.ZERO:
		_beam(arena, center, target.get_global_rect().get_center(), Color(0.82, 0.68, 1, 1), 2.8, 0.32)
	if target != null:
		_float(arena, target.get_global_rect().get_center(), "RETURNED", Color(0.82, 0.68, 1, 1), 12, 18.0, 0.9)


static func _play_exile_on_death(arena, spec: Dictionary) -> void:
	var center := _center_or_zero(arena, int(spec.get("instance_id", -1)))
	var widget := _widget_for(arena, int(spec.get("instance_id", -1)))
	if widget != null:
		UiMotion.pulse(widget, 0.12, 0.3)
		UiMotion.flash(widget, Color(0.82, 0.62, 0.98, 1), 0.34)
	if center != Vector2.ZERO:
		_float(arena, center, "EXILE ON DEATH", Color(0.82, 0.68, 1, 1), 11, 22.0, 0.9)


static func _play_reclaimed(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var iid := int(spec.get("instance_id", -1))
	var destination := str(spec.get("target", "hand"))
	var target_key := "hand"
	if destination == "graveyard":
		target_key = "graveyard"
	elif destination == "battlefield":
		target_key = "units"
	elif destination == "deck_top":
		target_key = "deck"
	var target := _section_panel(arena, seat, target_key)
	if target != null:
		UiMotion.pulse(target, 0.07, 0.28)
		UiMotion.flash(target, Color(1, 0.88, 0.6, 0.9), 0.3)
		var from := _center_or_zero(arena, iid)
		if from != Vector2.ZERO:
			_beam(arena, from, target.get_global_rect().get_center(), UiTheme.AMBER, 2.8, 0.3)
		_float(arena, target.get_global_rect().get_center(), "RECLAIMED", UiTheme.AMBER_BRIGHT, 12, 18.0, 0.9)


static func _play_processing_left(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var processed := _section_panel(arena, seat, "processed")
	if processed != null:
		UiMotion.pulse(processed, 0.08, 0.28)
		UiMotion.flash(processed, Color(1, 0.78, 0.45, 0.9), 0.3)


static func _play_resource_capacity_lost(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var faction := str(spec.get("faction", ""))
	var amount := int(spec.get("amount", 1))
	var resources := _section_panel(arena, seat, "resources")
	if resources == null or amount <= 0:
		return
	UiMotion.pulse(resources, 0.06, 0.28)
	UiMotion.flash(resources, Color(1, 0.58, 0.52, 0.9), 0.32)
	var label := "-%d" % amount
	if faction != "":
		label += " %s" % faction.capitalize()
	_float(arena, resources.get_global_rect().get_center(), label, Color(1, 0.55, 0.5, 1), 15, 26.0, 0.9)


static func _play_token_removed(arena, spec: Dictionary) -> void:
	var center := _center_or_zero(arena, int(spec.get("instance_id", -1)))
	if center != Vector2.ZERO:
		_float(arena, center + Vector2(0, 24), "REMOVED", Color(0.8, 0.82, 0.88, 1), 12, 16.0, 0.9)


static func _play_pinned(arena, spec: Dictionary) -> void:
	var iid := int(spec.get("instance_id", -1))
	var widget := _widget_for(arena, iid)
	if widget != null:
		UiMotion.pulse(widget, 0.12, 0.3)
		UiMotion.flash(widget, Color(0.85, 0.55, 0.85, 1), 0.34)
	var center := _center_or_zero(arena, iid)
	if center != Vector2.ZERO:
		_float(arena, center, "PINNED", Color(0.85, 0.55, 0.85, 1), 12, 20.0, 0.9)


static func _play_shield(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var amount := int(spec.get("amount", 0))
	var bar = _bar_for_seat(arena, seat)
	if bar is Control:
		UiMotion.pulse(bar as Control, 0.03, 0.28)
	var side := _side_for_seat(arena, seat)
	var counter_labels = side.get("counter_labels", {})
	var shield_label = null
	if counter_labels is Dictionary:
		shield_label = (counter_labels as Dictionary).get("shield", counter_labels.get("ward", null))
	if shield_label == null:
		shield_label = side.get("shield", null)
	if shield_label == null:
		shield_label = side.get("debt", null)
	var anchor: Control = null
	if shield_label is Control and (shield_label as Control).visible:
		anchor = shield_label as Control
	elif bar is Control:
		anchor = bar as Control
	if anchor == null:
		return
	UiMotion.flash(anchor, Color(0.65, 0.95, 0.92, 1), 0.32)
	if amount > 0:
		_float(
			arena,
			anchor.get_global_rect().get_center(),
			"+%d SHIELD" % amount,
			UiTokensScript.SEMANTIC_WARD,
			14,
			24.0,
			0.9
		)


static func _play_debt(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var amount := int(spec.get("amount", 0))
	var bar = _bar_for_seat(arena, seat)
	if bar is Control:
		UiMotion.pulse(bar as Control, 0.03, 0.28)
	var side := _side_for_seat(arena, seat)
	var counter_labels = side.get("counter_labels", {})
	var debt_label = null
	if counter_labels is Dictionary:
		debt_label = (counter_labels as Dictionary).get("debt", null)
	if not (debt_label is Control):
		debt_label = side.get("debt", null)
	var anchor: Control = null
	if debt_label is Control and (debt_label as Control).visible:
		anchor = debt_label as Control
	elif bar is Control:
		anchor = bar as Control
	if anchor == null:
		return
	UiMotion.flash(anchor, Color(1, 0.82, 0.46, 1), 0.32)
	if amount > 0:
		_float(arena, anchor.get_global_rect().get_center(), "+%d DEBT" % amount, UiTheme.AMBER_BRIGHT, 14, 24.0, 0.9)


static func _play_counter_change(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var counter_id := str(spec.get("counter_id", ""))
	var amount := int(spec.get("amount", 0))
	var side := _side_for_seat(arena, seat)
	var bar = side.get("bar", null)
	if bar is Control:
		UiMotion.pulse(bar as Control, 0.02, 0.26)
	var anchor: Control = null
	var counter_labels = side.get("counter_labels", {})
	if counter_labels is Dictionary:
		var raw_label = (counter_labels as Dictionary).get(counter_id, null)
		if raw_label is Control and (raw_label as Control).visible:
			anchor = raw_label as Control
	if anchor == null:
		var counter_slots = side.get("counter_slots", {})
		if counter_slots is Dictionary:
			var raw_slot = (counter_slots as Dictionary).get(counter_id, null)
			if raw_slot is Control and (raw_slot as Control).visible:
				anchor = raw_slot as Control
	if anchor == null and bar is Control:
		anchor = bar as Control
	if anchor == null:
		return
	var info := UiCounterBadges.counter_info(counter_id)
	var raw_color = info.get("color", UiTheme.AMBER_BRIGHT)
	var color: Color = raw_color if raw_color is Color else UiTheme.AMBER_BRIGHT
	UiMotion.pulse(anchor, 0.1, 0.3)
	UiMotion.flash(anchor, color.lightened(0.25), 0.32)
	if amount != 0:
		var text := str(spec.get("text", ""))
		if text == "":
			text = "%+d %s" % [amount, str(info.get("name", counter_id)).to_upper()]
		_float(arena, anchor.get_global_rect().get_center(), text, color, 14, 24.0, 0.9)


static func _play_life(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var amount := int(spec.get("amount", 0))
	var life := _life_label(arena, seat)
	if life == null:
		return
	var positive := amount >= 0
	var tint := Color(0.65, 1.0, 0.72, 1) if positive else Color(1.0, 0.55, 0.52, 1)
	UiMotion.flash(life, tint, 0.32)
	if not positive:
		UiMotion.shake(life, 0.05, 0.28)
	_float(arena, life.get_global_rect().get_center() + Vector2(0, 10), "%+d" % amount, tint, 18, 30.0, 0.9)


static func _play_resource_capacity(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var faction := str(spec.get("faction", ""))
	var amount := int(spec.get("amount", 1))
	var resources := _section_panel(arena, seat, "resources")
	if resources == null:
		return
	UiMotion.pulse(resources, 0.06, 0.28)
	UiMotion.flash(resources, Color(0.7, 1.0, 0.78, 0.9), 0.32)
	var label := "+%d" % amount
	if faction != "":
		label += " %s" % faction.capitalize()
	_float(arena, resources.get_global_rect().get_center(), label, UiTheme.GREEN, 15, 26.0, 0.9)


static func _play_phase(arena, spec: Dictionary) -> void:
	var to_phase := int(spec.get("to_phase", -1))
	var seal = arena.get("_charter_seal")
	if seal is Control:
		UiMotion.pulse(seal as Control, 0.06, 0.22)
	for raw_node in arena._step_nodes:
		if not (raw_node is Dictionary):
			continue
		var node: Dictionary = raw_node
		if int(node.get("phase", -1)) != to_phase:
			continue
		var panel = node.get("panel", null)
		if panel is Control:
			UiMotion.pulse(panel as Control, 0.08, 0.24)
			UiMotion.flash(panel as Control, Color(1, 0.9, 0.7, 1), 0.24)
		return


static func _float(
	arena,
	global_position: Vector2,
	text: String,
	color: Color,
	font_size: int = 16,
	rise: float = 32.0,
	duration: float = 0.85
) -> void:
	UiMotion.float_text(arena._fx_layer, global_position, text, color, font_size, rise, duration)


static func _beam(
	arena, from_global: Vector2, to_global: Vector2, color: Color, width: float = 4.0, duration: float = 0.34
) -> void:
	UiMotion.beam(arena._fx_layer, from_global, to_global, color, width, duration)


static func _widget_for(arena, iid: int) -> Control:
	if iid < 0:
		return null
	var raw = arena._card_widgets.get(str(iid), null)
	if raw is Control and is_instance_valid(raw):
		return raw as Control
	return null


static func _center_or_zero(arena, iid: int) -> Vector2:
	if iid < 0:
		return Vector2.ZERO
	var widget = _widget_for(arena, iid)
	if widget != null and (widget as Control).is_inside_tree():
		return (widget as Control).get_global_rect().get_center()
	var prev = arena._prev_widget_centers.get(str(iid), null)
	if prev is Vector2:
		return prev as Vector2
	return Vector2.ZERO


static func _side_for_seat(arena, seat: int) -> Dictionary:
	if seat == int(arena._human_seat):
		return arena._player
	return arena._opponent


static func _life_label(arena, seat: int) -> Control:
	var side := _side_for_seat(arena, seat)
	var raw = side.get("life", null)
	return raw as Control if raw is Control else null


static func _bar_for_seat(arena, seat: int):
	var side := _side_for_seat(arena, seat)
	return side.get("bar", null)


static func _section_panel(arena, seat: int, key: String) -> Control:
	var side := _side_for_seat(arena, seat)
	var raw_area = side.get("area", null)
	if not (raw_area is Control):
		return null
	var sections = (raw_area as Control).get_meta("sections", {})
	if not (sections is Dictionary):
		return null
	var raw_entry = (sections as Dictionary).get(key, null)
	if raw_entry is Dictionary:
		var raw_panel = (raw_entry as Dictionary).get("panel", null)
		if raw_panel is Control:
			return raw_panel as Control
	return null
