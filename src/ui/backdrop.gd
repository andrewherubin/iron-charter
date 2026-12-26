class_name UiBackdrop
extends Control
## Procedural dark-industrial gradient backdrop (no image assets).


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var width := size.x
	var height := size.y
	if width <= 1.0 or height <= 1.0:
		return
	_draw_gradient(width, height)
	_draw_glows(width, height)
	_draw_grid(width, height)
	_draw_gear_rings(width, height)


func _draw_gradient(width: float, height: float) -> void:
	var bands := 28
	var top := Color(0.026, 0.032, 0.046, 1)
	var bottom := Color(0.058, 0.065, 0.086, 1)
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var band_height := height / float(bands)
		draw_rect(Rect2(0, band_height * float(i), width, band_height + 1.0), top.lerp(bottom, t))


func _draw_glows(width: float, height: float) -> void:
	for i in range(5):
		var radius := width * (0.2 + 0.12 * float(i))
		var alpha := 0.026 - 0.0045 * float(i)
		draw_circle(Vector2(width * 0.52, -height * 0.08), radius, Color(0.95, 0.7, 0.32, alpha))
	draw_circle(Vector2(width * 0.04, height * 0.95), height * 0.55, Color(0.36, 0.78, 0.76, 0.02))


func _draw_grid(width: float, height: float) -> void:
	var step := 56.0
	var line_color := Color(1, 1, 1, 0.018)
	var x := step
	while x < width:
		draw_line(Vector2(x, 0), Vector2(x, height), line_color, 1.0)
		x += step
	var y := step
	while y < height:
		draw_line(Vector2(0, y), Vector2(width, y), line_color, 1.0)
		y += step


func _draw_gear_rings(width: float, height: float) -> void:
	var center := Vector2(width * 0.87, height * 0.9)
	var radius := height * 0.52
	for i in range(3):
		var ring_radius := radius * (1.0 - 0.22 * float(i))
		var alpha := 0.055 - 0.012 * float(i)
		draw_arc(center, ring_radius, 0.0, TAU, 96, Color(0.95, 0.7, 0.32, alpha), 2.0, true)
	var outer := radius * 1.02
	for i in range(40):
		var angle := TAU * float(i) / 40.0
		var dir := Vector2(cos(angle), sin(angle))
		var tooth := 16.0 if i % 3 == 0 else 6.0
		draw_line(center + dir * outer, center + dir * (outer + tooth), Color(0.95, 0.7, 0.32, 0.05), 2.0, true)
	draw_arc(
		Vector2(width * 0.06, height * 0.12), height * 0.42, -0.15, 1.45, 64, Color(0.36, 0.78, 0.76, 0.045), 2.0, true
	)
