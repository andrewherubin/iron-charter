class_name UiCharterSeal
extends Control
## Neutral five-socket Charter Seal medallion (ratchet ring + three towers + five
## equal unlit sockets). Never carries a faction colour; only the active-side lamp
## next to it in the Charter Line does.

const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiTheme = preload("res://src/ui/theme.gd")

const SOCKET_COUNT := 5
const SOCKET_SPACING_DEG := 28.0
const DEFAULT_SIZE := Vector2(36, 36)

var turn_number: int = 0


func _init() -> void:
	custom_minimum_size = DEFAULT_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)


func configure(p_turn_number: int) -> void:
	turn_number = maxi(0, p_turn_number)
	queue_redraw()


func _draw() -> void:
	var radius: float = minf(size.x, size.y) * 0.46
	if radius <= 1.0:
		return
	draw_charter_seal(self, size * 0.5, radius, turn_number)


static func socket_angles(count: int = SOCKET_COUNT) -> Array[float]:
	var out: Array[float] = []
	if count <= 0:
		return out
	var center_angle := PI * 0.5
	for i in range(count):
		var offset := (float(i) - float(count - 1) * 0.5) * deg_to_rad(SOCKET_SPACING_DEG)
		out.append(center_angle + offset)
	return out


static func socket_points(center: Vector2, radius: float, count: int = SOCKET_COUNT) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for angle in socket_angles(count):
		out.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return out


static func draw_charter_seal(
	canvas: CanvasItem, center: Vector2, radius: float, turn: int = 0, tint: Color = Color.WHITE
) -> void:
	if canvas == null or radius <= 1.0:
		return
	var brass := _tint(UiTokensScript.MATERIAL_BRASS, tint)
	var brass_light := _tint(UiTokensScript.MATERIAL_BRASS_LIGHT, tint)
	var steel := _tint(UiTokensScript.MATERIAL_STEEL, tint)
	var iron := _tint(UiTokensScript.MATERIAL_IRON, tint)
	var soot := _tint(Color(0.043, 0.051, 0.067, 0.96), tint)
	var line_w := maxf(1.0, radius * 0.07)
	# Outer ratchet ring and disc.
	canvas.draw_circle(center, radius, soot)
	canvas.draw_arc(center, radius * 0.9, 0.0, TAU, 40, brass, line_w, true)
	var teeth := 24
	for i in range(teeth):
		var angle := TAU * float(i) / float(teeth)
		var dir := Vector2(cos(angle), sin(angle))
		canvas.draw_line(center + dir * radius * 0.92, center + dir * radius * 1.02, brass, line_w, true)
	canvas.draw_arc(center, radius * 0.72, 0.0, TAU, 32, _alpha(steel, 0.55), maxf(1.0, line_w * 0.7), true)
	# Three neutral tower silhouettes (centre taller).
	var base_y := center.y + radius * 0.1
	var tower_color := _alpha(iron.lightened(0.16), 0.95)
	var center_w := radius * 0.18
	var center_h := radius * 0.56
	canvas.draw_rect(Rect2(center.x - center_w * 0.5, base_y - center_h, center_w, center_h), tower_color)
	var side_w := radius * 0.13
	var side_h := radius * 0.36
	for side: float in [-1.0, 1.0]:
		var side_x: float = center.x + side * radius * 0.26 - side_w * 0.5
		canvas.draw_rect(Rect2(side_x, base_y - side_h, side_w, side_h), tower_color)
	canvas.draw_line(
		Vector2(center.x - radius * 0.42, base_y),
		Vector2(center.x + radius * 0.42, base_y),
		_alpha(brass, 0.7),
		maxf(1.0, line_w * 0.7),
		true
	)
	# Five equal unlit sockets on the lower arc (hollow steel rings, never faction-coloured).
	for point in socket_points(center, radius * 0.46):
		var socket_r := radius * 0.085
		canvas.draw_circle(point, socket_r, soot)
		canvas.draw_arc(point, socket_r, 0.0, TAU, 12, steel, maxf(1.0, line_w * 0.55), true)
	# Turn number.
	if turn > 0:
		var font := UiTheme.font_role("mono_semibold")
		if font != null:
			var label_text := str(turn)
			var font_size := maxi(7, int(round(radius * 0.52)))
			var text_width := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var baseline := center.y + radius * 0.15 - font.get_height(font_size) * 0.5 + font.get_ascent(font_size)
			canvas.draw_string(
				font,
				Vector2(center.x - text_width * 0.5, baseline),
				label_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				font_size,
				brass_light
			)


static func _tint(color: Color, tint: Color) -> Color:
	return Color(color.r * tint.r, color.g * tint.g, color.b * tint.b, color.a * tint.a)


static func _alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)
