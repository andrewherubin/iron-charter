class_name UiEmblem
extends Control
## Procedural faction/brand emblem control drawn with CanvasItem primitives.

const UiTheme = preload("res://src/ui/theme.gd")

var faction: String = ""
var emblem_color: Color = UiTheme.AMBER


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func configure(faction_id: String, color: Color) -> void:
	faction = faction_id
	emblem_color = color
	queue_redraw()


func _draw() -> void:
	var radius: float = minf(size.x, size.y) * 0.42
	if radius <= 0.5:
		return
	draw_emblem(self, size * 0.5, radius, faction, emblem_color)


static func draw_emblem(canvas: CanvasItem, center: Vector2, radius: float, faction_id: String, color: Color) -> void:
	if radius <= 0.5:
		return
	match faction_id:
		"industry":
			_draw_gear(canvas, center, radius, color)
		"military":
			_draw_shield(canvas, center, radius, color)
		"commerce":
			_draw_diamond(canvas, center, radius, color)
		"government":
			_draw_temple(canvas, center, radius, color)
		"underworld":
			_draw_eye(canvas, center, radius, color)
		_:
			_draw_hex(canvas, center, radius, color)


static func _draw_gear(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_arc(center, radius * 0.7, 0.0, TAU, 28, color, radius * 0.2, true)
	for i in range(8):
		var angle := TAU * float(i) / 8.0
		var dir := Vector2(cos(angle), sin(angle))
		canvas.draw_line(center + dir * radius * 0.72, center + dir * radius * 1.05, color, radius * 0.2, true)
	canvas.draw_circle(center, radius * 0.2, color)


static func _draw_shield(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var shield := PackedVector2Array(
		[
			center + Vector2(-radius * 0.72, -radius * 0.78),
			center + Vector2(radius * 0.72, -radius * 0.78),
			center + Vector2(radius * 0.66, radius * 0.18),
			center + Vector2(0, radius * 0.92),
			center + Vector2(-radius * 0.66, radius * 0.18),
		]
	)
	var fill := PackedVector2Array(shield)
	canvas.draw_colored_polygon(fill, Color(color.r, color.g, color.b, 0.18))
	var outline := PackedVector2Array(shield)
	outline.append(shield[0])
	canvas.draw_polyline(outline, color, maxf(1.5, radius * 0.12), true)
	(
		canvas
		. draw_polyline(
			PackedVector2Array(
				[
					center + Vector2(-radius * 0.42, -radius * 0.16),
					center + Vector2(0, radius * 0.24),
					center + Vector2(radius * 0.42, -radius * 0.16),
				]
			),
			color,
			maxf(1.5, radius * 0.12),
			true
		)
	)


static func _draw_diamond(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var outer := PackedVector2Array(
		[
			center + Vector2(0, -radius),
			center + Vector2(radius * 0.72, 0),
			center + Vector2(0, radius),
			center + Vector2(-radius * 0.72, 0),
		]
	)
	var outline := PackedVector2Array(outer)
	outline.append(outer[0])
	canvas.draw_polyline(outline, color, maxf(1.5, radius * 0.13), true)
	var inner := PackedVector2Array(
		[
			center + Vector2(0, -radius * 0.42),
			center + Vector2(radius * 0.3, 0),
			center + Vector2(0, radius * 0.42),
			center + Vector2(-radius * 0.3, 0),
		]
	)
	canvas.draw_colored_polygon(inner, color)
	canvas.draw_circle(center + Vector2(radius * 0.82, -radius * 0.78), radius * 0.12, color)


static func _draw_temple(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var pediment := PackedVector2Array(
		[
			center + Vector2(-radius * 0.92, -radius * 0.3),
			center + Vector2(0, -radius * 0.86),
			center + Vector2(radius * 0.92, -radius * 0.3),
		]
	)
	canvas.draw_colored_polygon(pediment, color)
	for i in range(3):
		var cx := -radius * 0.48 + radius * 0.48 * float(i)
		canvas.draw_rect(
			Rect2(center + Vector2(cx - radius * 0.1, -radius * 0.2), Vector2(radius * 0.2, radius * 0.68)), color
		)
	canvas.draw_rect(
		Rect2(center + Vector2(-radius * 0.86, radius * 0.55), Vector2(radius * 1.72, radius * 0.2)), color
	)


static func _draw_eye(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var shape := PackedVector2Array(
		[
			center + Vector2(-radius * 0.95, 0),
			center + Vector2(-radius * 0.5, -radius * 0.5),
			center + Vector2(0, -radius * 0.62),
			center + Vector2(radius * 0.5, -radius * 0.5),
			center + Vector2(radius * 0.95, 0),
			center + Vector2(radius * 0.5, radius * 0.5),
			center + Vector2(0, radius * 0.62),
			center + Vector2(-radius * 0.5, radius * 0.5),
			center + Vector2(-radius * 0.95, 0),
		]
	)
	canvas.draw_polyline(shape, color, maxf(1.5, radius * 0.13), true)
	canvas.draw_circle(center, radius * 0.26, color)
	canvas.draw_arc(center, radius * 0.5, PI * 1.1, PI * 1.9, 12, color, maxf(1.2, radius * 0.1), true)


static func _draw_hex(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var points: Array = []
	for i in range(6):
		var angle := TAU * float(i) / 6.0 + PI / 6.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	points.append(points[0])
	canvas.draw_polyline(PackedVector2Array(points), color, maxf(1.5, radius * 0.13), true)
	canvas.draw_circle(center, radius * 0.22, color)
