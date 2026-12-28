class_name UiMotion
extends RefCounted
## Shared UI-only motion primitives and pure engine-event -> feedback planner (no rules).

const UiTheme = preload("res://src/ui/theme.gd")

const SPEED_NORMAL := 1.0
const SPEED_FAST := 2.0
const SPEED_INSTANT := 0.0
const BATCH_CAP_1X := 1.1
const BATCH_CAP_2X := 0.55
const REDUCED_MOTION_SETTING := "visual/motion_reduced"


## Ledger & Lever pacing helpers (pure; no scene/time dependencies).
static func max_batch_duration(speed_multiplier: float) -> float:
	if speed_multiplier <= 0.0:
		return 0.0
	if speed_multiplier >= SPEED_FAST:
		return BATCH_CAP_2X
	return BATCH_CAP_1X


static func paced_duration(duration: float, speed_multiplier: float) -> float:
	if duration <= 0.0 or speed_multiplier <= 0.0:
		return 0.0
	return duration / speed_multiplier


## Optional reduced-motion flag (defaults off; no autoload/settings file yet).
static func reduced_motion() -> bool:
	return bool(ProjectSettings.get_setting(REDUCED_MOTION_SETTING, false))


## Pure planner: turns engine events into lightweight UI feedback descriptors.
## Safe to unit test headlessly; no scene/timing dependencies.
static func plan_feedback(events: Array, _human_seat: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (events is Array):
		return out
	for raw_event in events:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		var etype := str(ev.get("type", ""))
		var actor := int(ev.get("actor", -1))
		var raw_payload = ev.get("payload", {})
		var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
		match etype:
			"unit_deployed", "leader_deployed", "infrastructure_deployed":
				out.append({"kind": "spawn", "instance_id": int(payload.get("instance_id", -1)), "event": etype})
			"operation_set":
				(
					out
					. append(
						{
							"kind": "move",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": actor,
							"target": "operations",
						}
					)
				)
			"directive_played":
				(
					out
					. append(
						{
							"kind": "move",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": actor,
							"target": "graveyard",
						}
					)
				)
			"unit_processed":
				(
					out
					. append(
						{
							"kind": "processed",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": actor,
							"resource_faction": str(payload.get("resource_faction", payload.get("faction", ""))),
						}
					)
				)
			"card_drawn":
				(
					out
					. append(
						{
							"kind": "draw",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": actor,
						}
					)
				)
			"attackers_declared":
				var declarations = payload.get("declarations", [])
				if declarations is Array:
					for raw_decl in declarations:
						if raw_decl is Dictionary:
							var decl: Dictionary = raw_decl
							(
								out
								. append(
									{
										"kind": "attack",
										"instance_id": int(decl.get("instance_id", -1)),
										"target_seat": int(decl.get("target_seat", -1)),
									}
								)
							)
			"blockers_assigned":
				var assignments = payload.get("assignments", [])
				if assignments is Array:
					for raw_assign in assignments:
						if raw_assign is Dictionary:
							var assign: Dictionary = raw_assign
							(
								out
								. append(
									{
										"kind": "block",
										"blocker_id": int(assign.get("blocker_instance_id", -1)),
										"attacker_id": int(assign.get("attacker_instance_id", -1)),
									}
								)
							)
			"damage_dealt":
				var damage_amount := int(payload.get("amount", payload.get("damage", 0)))
				var target_kind := str(payload.get("target_kind", ""))
				if target_kind == "":
					target_kind = (
						"player" if payload.has("target_seat") and not payload.has("target_instance_id") else "card"
					)
				if target_kind == "player":
					var attacker_id := int(payload.get("attacker_instance_id", payload.get("source_instance_id", -1)))
					(
						out
						. append(
							{
								"kind": "damage_player",
								"seat": int(payload.get("target_seat", -1)),
								"attacker_id": attacker_id,
								"amount": damage_amount,
							}
						)
					)
				else:
					var source_id := int(payload.get("source_instance_id", -1))
					var target_id := int(payload.get("target_instance_id", -1))
					if source_id < 0 and payload.get("source", null) is int:
						source_id = int(payload.get("source", -1))
					if target_id < 0 and payload.get("subject", null) is int:
						target_id = int(payload.get("subject", -1))
					(
						out
						. append(
							{
								"kind": "damage_unit",
								"source_id": source_id,
								"target_id": target_id,
								"amount": damage_amount,
							}
						)
					)
			"unit_destroyed", "permanent_destroyed", "operation_destroyed":
				(
					out
					. append(
						{
							"kind": "destroyed",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": actor,
						}
					)
				)
			"unit_sacrificed", "permanent_sacrificed", "leader_sacrificed":
				(
					out
					. append(
						{
							"kind": "sacrificed",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": actor,
							"card_kind": str(payload.get("kind", "")),
							"token": bool(payload.get("token", false)),
						}
					)
				)
			"leader_left_battlefield":
				(
					out
					. append(
						{
							"kind": "leader_left",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": actor,
							"reason": str(payload.get("reason", "")),
						}
					)
				)
			"card_exiled":
				(
					out
					. append(
						{
							"kind": "exile",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": int(payload.get("owner_seat", actor)),
							"from_zone": str(payload.get("from_zone", "")),
							"reason": str(payload.get("reason", "")),
							"token": bool(payload.get("token", false)),
							"to_exile": bool(payload.get("to_exile", true)),
						}
					)
				)
			"card_returned_from_exile":
				(
					out
					. append(
						{
							"kind": "return_from_exile",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": int(payload.get("owner_seat", actor)),
							"to_zone": str(payload.get("to_zone", "")),
							"reason": str(payload.get("reason", "")),
						}
					)
				)
			"exile_on_death_granted":
				(
					out
					. append(
						{
							"kind": "exile_on_death",
							"instance_id": int(payload.get("target_instance_id", payload.get("instance_id", -1))),
							"seat": actor,
							"duration": str(payload.get("duration", "")),
						}
					)
				)
			"card_reclaimed":
				(
					out
					. append(
						{
							"kind": "reclaimed",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": int(payload.get("owner_seat", actor)),
							"target": str(payload.get("destination", "hand")),
							"resource_faction": str(payload.get("resource_faction", "")),
						}
					)
				)
			"processing_left":
				(
					out
					. append(
						{
							"kind": "processing_left",
							"instance_id": int(payload.get("instance_id", -1)),
							"seat": int(payload.get("owner_seat", actor)),
							"resource_faction": str(payload.get("resource_faction", "")),
							"capacity_lost": int(payload.get("capacity_lost", 0)),
						}
					)
				)
			"resource_capacity_lost":
				(
					out
					. append(
						{
							"kind": "resource_capacity_lost",
							"seat": actor,
							"faction": str(payload.get("faction", "")),
							"amount": absi(int(payload.get("amount", 1))),
						}
					)
				)
			"token_removed":
				(
					out
					. append(
						{
							"kind": "token_removed",
							"instance_id": int(payload.get("target_instance_id", payload.get("instance_id", -1))),
							"seat": actor,
						}
					)
				)
			"status_added":
				if str(payload.get("status_id", "")) == "pinned":
					(
						out
						. append(
							{
								"kind": "pinned",
								"instance_id": int(payload.get("target_instance_id", payload.get("instance_id", -1))),
								"seat": actor,
							}
						)
					)
			"shield_gained":
				(
					out
					. append(
						{
							"kind": "shield",
							"seat": actor,
							"amount": absi(int(payload.get("amount", 0))),
							"total": int(payload.get("shield", 0)),
						}
					)
				)
			"debt_added":
				(
					out
					. append(
						{
							"kind": "debt",
							"seat": int(payload.get("target_seat", actor)),
							"amount": absi(int(payload.get("amount", 0))),
							"total": int(payload.get("debt", 0)),
						}
					)
				)
			"counter_added", "counter_removed":
				var counter_change := _banked_counter_change(etype, actor, payload)
				if not counter_change.is_empty():
					out.append(counter_change)
			"doctrine_activated":
				out.append({"kind": "doctrine", "seat": actor})
			"ability_activated":
				(
					out
					. append(
						{
							"kind": "ability",
							"instance_id": int(payload.get("instance_id", -1)),
							"name": str(payload.get("ability_name", "")),
						}
					)
				)
			"life_gained":
				out.append({"kind": "life", "seat": actor, "amount": absi(int(payload.get("amount", 0)))})
			"life_lost":
				out.append({"kind": "life", "seat": actor, "amount": -absi(int(payload.get("amount", 0)))})
			"resource_capacity_gained":
				(
					out
					. append(
						{
							"kind": "resource_capacity",
							"seat": actor,
							"faction": str(payload.get("faction", "")),
							"amount": int(payload.get("amount", 1)),
						}
					)
				)
			"phase_changed":
				out.append({"kind": "phase", "to_phase": int(payload.get("to_phase", -1))})
			_:
				pass
	return out


## Player-level banked currency event -> subtle banner/slot feedback cue.
## Supports canonical payloads (subject_kind/subject, context.counter_id) and
## legacy payloads (target_seat/counter_id); card counters are ignored.
static func _banked_counter_change(event_type: String, actor: int, payload: Dictionary) -> Dictionary:
	var raw_context = payload.get("context", {})
	var context: Dictionary = raw_context if raw_context is Dictionary else {}
	var counter_id := str(payload.get("counter_id", context.get("counter_id", "")))
	if counter_id not in ["command", "leverage"]:
		return {}
	var subject_kind := str(payload.get("subject_kind", ""))
	var target_kind := str(context.get("target_kind", ""))
	if subject_kind == "card" or target_kind == "card" or payload.has("target_instance_id") or payload.has("card_id"):
		return {}
	var amount := absi(int(payload.get("amount", 0)))
	if amount <= 0:
		return {}
	var seat := actor
	if payload.has("target_seat"):
		seat = int(payload.get("target_seat", actor))
	elif subject_kind == "player" or target_kind == "player":
		var raw_subject = payload.get("subject", actor)
		if raw_subject is int or raw_subject is float:
			seat = int(raw_subject)
	elif payload.get("subject", null) is int or payload.get("subject", null) is float:
		seat = int(payload.get("subject"))
	var signed := amount if event_type == "counter_added" else -amount
	var display_name := "Leverage" if counter_id == "leverage" else "Command"
	return {
		"kind": "counter_change",
		"seat": seat,
		"counter_id": counter_id,
		"name": display_name,
		"amount": signed,
		"text": "%+d %s" % [signed, display_name.to_upper()],
		"event": event_type,
	}


static func pop_in(control: Control, from_scale: float = 0.78, duration: float = 0.24) -> void:
	if not _can_animate(control) or reduced_motion():
		return
	control.pivot_offset = _center_pivot(control)
	control.scale = Vector2(from_scale, from_scale)
	control.modulate.a = 0.0
	var tween := control.create_tween()
	tween.set_parallel(true)
	tween.tween_property(control, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "modulate:a", 1.0, duration * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(
		Tween.EASE_OUT
	)


static func pulse(control: Control, strength: float = 0.14, duration: float = 0.3) -> void:
	if not _can_animate(control) or reduced_motion():
		return
	control.pivot_offset = _center_pivot(control)
	var tween := control.create_tween()
	(
		tween
		. tween_property(control, "scale", Vector2.ONE * (1.0 + strength), duration * 0.35)
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_OUT)
	)
	tween.tween_property(control, "scale", Vector2.ONE, duration * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(
		Tween.EASE_IN_OUT
	)


static func flash(control: Control, color: Color, duration: float = 0.3) -> void:
	if not _can_animate(control):
		return
	if reduced_motion():
		return
	var tween := control.create_tween()
	tween.tween_property(control, "self_modulate", color, duration * 0.25)
	tween.tween_property(control, "self_modulate", Color(1, 1, 1, 1), duration * 0.75)


static func shake(control: Control, strength: float = 0.04, duration: float = 0.24) -> void:
	if not _can_animate(control) or reduced_motion():
		return
	control.pivot_offset = _center_pivot(control)
	var base_rotation := control.rotation
	var tween := control.create_tween()
	tween.tween_property(control, "rotation", base_rotation + strength, duration * 0.2).set_trans(Tween.TRANS_SINE)
	tween.tween_property(control, "rotation", base_rotation - strength, duration * 0.25).set_trans(Tween.TRANS_SINE)
	tween.tween_property(control, "rotation", base_rotation + strength * 0.5, duration * 0.2).set_trans(
		Tween.TRANS_SINE
	)
	tween.tween_property(control, "rotation", base_rotation, duration * 0.35).set_trans(Tween.TRANS_SINE)


static func float_text(
	layer: Control,
	global_position: Vector2,
	text: String,
	color: Color,
	font_size: int = 16,
	rise: float = 32.0,
	duration: float = 0.85
) -> void:
	if layer == null or not is_instance_valid(layer) or not layer.is_inside_tree() or text == "":
		return
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.035, 0.95))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(label)
	var min_size := label.get_combined_minimum_size()
	label.size = min_size
	var local := global_position - layer.get_global_rect().position
	label.position = local - Vector2(min_size.x * 0.5, min_size.y + 4.0)
	var target_pos := label.position - Vector2(0.0, rise)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position", target_pos, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, duration * 0.55).set_delay(duration * 0.45)
	tween.chain().tween_callback(label.queue_free)


static func beam(
	layer: Control, from_global: Vector2, to_global: Vector2, color: Color, width: float = 4.0, duration: float = 0.34
) -> void:
	if layer == null or not is_instance_valid(layer) or not layer.is_inside_tree():
		return
	var origin := layer.get_global_rect().position
	var from_local := from_global - origin
	var to_local := to_global - origin
	for pass_index in range(2):
		var line := Line2D.new()
		line.points = PackedVector2Array([from_local, to_local])
		line.antialiased = true
		if pass_index == 0:
			line.width = width * 2.6
			line.default_color = Color(color.r, color.g, color.b, 0.22)
		else:
			line.width = width
			line.default_color = Color(color.r, color.g, color.b, 0.9)
		layer.add_child(line)
		var tween := line.create_tween()
		tween.tween_interval(0.05 * pass_index)
		tween.tween_property(line, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(line.queue_free)


static func _can_animate(control: Control) -> bool:
	return control != null and is_instance_valid(control) and control.is_inside_tree()


static func _center_pivot(control: Control) -> Vector2:
	if control.size.x > 0.0 and control.size.y > 0.0:
		return control.size * 0.5
	return control.custom_minimum_size * 0.5
