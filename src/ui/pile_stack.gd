class_name UiPileStack
extends Control
## Compact stacked-card visual for graveyard/processed/deck/hand pile tiles (UI only).

const UiTokensScript = preload("res://src/ui/ui_tokens.gd")

var count: int = 0
var face_up: bool = true
var accent: Color = Color(0.55, 0.62, 0.72, 1)


func _init() -> void:
	custom_minimum_size = Vector2(32, 38)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false


func configure(p_count: int, p_face_up: bool, p_accent: Color) -> void:
	count = maxi(0, p_count)
	face_up = p_face_up
	accent = p_accent
	queue_redraw()


func _draw() -> void:
	if size.x <= 2.0 or size.y <= 2.0:
		return
	var card_w := minf(22.0, size.x - 9.0)
	var card_h := minf(30.0, size.y - 4.0)
	var base_x := size.x - card_w - 1.0
	var base_y := (size.y - card_h) * 0.5
	var layers := clampi(count, 0, 3)
	if layers == 0:
		var empty := StyleBoxFlat.new()
		empty.bg_color = Color(0.031, 0.039, 0.051, 0.6)
		empty.border_color = Color(0.24, 0.28, 0.34, 0.78)
		empty.set_border_width_all(1)
		empty.set_corner_radius_all(2)
		empty.anti_aliasing = true
		draw_style_box(empty, Rect2(base_x, base_y, card_w, card_h))
		return
	for i in range(layers):
		var depth := float(layers - 1 - i)
		var rect := Rect2(base_x - depth * 2.8, base_y - depth * 1.2, card_w, card_h)
		var is_top := i == layers - 1
		_draw_card(rect, is_top)


func _draw_card(rect: Rect2, is_top: bool) -> void:
	var style := StyleBoxFlat.new()
	var border := accent
	if not is_top:
		style.bg_color = Color(0.035, 0.043, 0.057, 0.96)
		border = accent.darkened(0.5)
		border.a = 0.55
	elif face_up:
		style.bg_color = UiTokensScript.MATERIAL_GRAPHITE
		border.a = 0.9
	else:
		style.bg_color = Color(0.047, 0.059, 0.078, 1)
		border.a = 0.62
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.anti_aliasing = true
	draw_style_box(style, rect)
	if not is_top:
		return
	if face_up:
		var band := StyleBoxFlat.new()
		band.bg_color = Color(accent.r, accent.g, accent.b, 0.85)
		band.set_corner_radius_all(1)
		band.anti_aliasing = true
		draw_style_box(band, Rect2(rect.position.x + 2.0, rect.position.y + 2.0, rect.size.x - 4.0, 3.0))
		var seal_center := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.56)
		draw_arc(
			seal_center,
			minf(rect.size.x, rect.size.y) * 0.17,
			0.0,
			TAU,
			12,
			Color(accent.r, accent.g, accent.b, 0.8),
			1.0,
			true
		)
		draw_circle(seal_center, minf(rect.size.x, rect.size.y) * 0.05, Color(accent.r, accent.g, accent.b, 0.7))
		draw_line(
			Vector2(rect.position.x + 3.0, rect.end.y - 3.0),
			Vector2(rect.end.x - 3.0, rect.end.y - 3.0),
			Color(accent.r, accent.g, accent.b, 0.45),
			1.0
		)
	else:
		var inset := rect.grow(-3.0)
		draw_arc(
			inset.get_center(),
			minf(inset.size.x, inset.size.y) * 0.28,
			0.0,
			TAU,
			10,
			Color(accent.r, accent.g, accent.b, 0.32),
			1.0,
			true
		)
		draw_line(
			Vector2(inset.position.x, inset.position.y),
			Vector2(inset.end.x, inset.end.y),
			Color(accent.r, accent.g, accent.b, 0.22),
			1.0
		)
		draw_line(
			Vector2(inset.end.x, inset.position.y),
			Vector2(inset.position.x, inset.end.y),
			Color(accent.r, accent.g, accent.b, 0.22),
			1.0
		)
