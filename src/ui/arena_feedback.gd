class_name UiArenaFeedback
extends RefCounted
## Executes shared UI feedback (beams, pulses, floating text) from engine events.
## Pure presentation only: never reads or changes game rules/state.

const UiMotion = preload("res://src/ui/ui_motion.gd")
const UiTheme = preload("res://src/ui/theme.gd")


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
		"leader_left":
			_play_leader_left(arena, spec)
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


static func _play_leader_left(arena, spec: Dictionary) -> void:
	var seat := int(spec.get("seat", -1))
	var center := _center_or_zero(arena, int(spec.get("instance_id", -1)))
	if center != Vector2.ZERO:
		_float(arena, center, "LEADER RETURNED", UiTheme.AMBER_BRIGHT, 13, 26.0, 0.95)
	var leader_panel := _section_panel(arena, seat, "leader")
	if leader_panel != null:
		UiMotion.pulse(leader_panel, 0.08, 0.3)
		UiMotion.flash(leader_panel, Color(1, 0.86, 0.55, 1), 0.32)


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
	for raw_node in arena._step_nodes:
		if not (raw_node is Dictionary):
			continue
		var node: Dictionary = raw_node
		if int(node.get("phase", -1)) != to_phase:
			continue
		var panel = node.get("panel", null)
		if panel is Control:
			UiMotion.pulse(panel as Control, 0.1, 0.26)
			UiMotion.flash(panel as Control, Color(1, 0.86, 0.55, 1), 0.28)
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
