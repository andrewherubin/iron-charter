class_name UiBackdrop
extends Control
## Procedural Black-Plate Charter Table backdrop: gaslit war-room slab, ruled
## blueprint seams, one cold arcane fill and a neutral five-socket seal watermark.
## No image assets; mouse-transparent; no per-frame processing.

const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiCharterSeal = preload("res://src/ui/charter_seal.gd")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)


func _draw() -> void:
	var width := size.x
	var height := size.y
	if width <= 1.0 or height <= 1.0:
		return
	_draw_table_gradient(width, height)
	_draw_lamp_and_arcane(width, height)
	_draw_ruled_seams(width, height)
	_draw_table_edge(width, height)
	_draw_seal_watermark(width, height)


func _draw_table_gradient(width: float, height: float) -> void:
	var bands := 26
	var top := UiTokensScript.SURFACE_SCRIM.darkened(0.04)
	var bottom := UiTokensScript.MATERIAL_GRAPHITE.lightened(0.04)
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var band_height := height / float(bands)
		draw_rect(Rect2(0, band_height * float(i), width, band_height + 1.0), top.lerp(bottom, t))


func _draw_lamp_and_arcane(width: float, height: float) -> void:
	var brass := UiTokensScript.MATERIAL_BRASS
	for i in range(5):
		var radius := width * (0.16 + 0.11 * float(i))
		var alpha := 0.032 - 0.0055 * float(i)
		draw_circle(Vector2(width * 0.5, -height * 0.12), radius, Color(brass.r, brass.g, brass.b, alpha))
	# One cold arcane fill, tied to the lower-left lamp line (never neon).
	var arcane := UiTokensScript.FACTION_INDUSTRY_ARCANE
	draw_circle(Vector2(width * 0.04, height * 0.96), height * 0.52, Color(arcane.r, arcane.g, arcane.b, 0.022))
	draw_circle(Vector2(width * 0.96, height * 0.88), height * 0.34, Color(arcane.r, arcane.g, arcane.b, 0.012))
	# Warm lamplight pool at the table centre.
	var vellum := UiTokensScript.MATERIAL_VELLUM
	draw_circle(Vector2(width * 0.5, height * 0.52), width * 0.34, Color(vellum.r, vellum.g, vellum.b, 0.014))


func _draw_ruled_seams(width: float, height: float) -> void:
	var step := 48.0
	var line_color := Color(0.914, 0.871, 0.776, 0.018)
	var major_color := Color(0.784, 0.604, 0.302, 0.045)
	var index := 0
	var x := step
	while x < width:
		var color := major_color if index % 4 == 0 else line_color
		draw_line(Vector2(x, 0), Vector2(x, height), color, 1.0)
		x += step
		index += 1
	index = 0
	var y := step
	while y < height:
		var color_y := major_color if index % 4 == 0 else line_color
		draw_line(Vector2(0, y), Vector2(width, y), color_y, 1.0)
		y += step
		index += 1


func _draw_table_edge(width: float, height: float) -> void:
	var brass := UiTokensScript.MATERIAL_BRASS
	var edge := Color(brass.r, brass.g, brass.b, 0.16)
	draw_rect(Rect2(0, 0, width, 4), Color(0.02, 0.025, 0.035, 0.85))
	draw_rect(Rect2(0, height - 4, width, 4), Color(0.02, 0.025, 0.035, 0.85))
	draw_line(Vector2(0, 4.0), Vector2(width, 4.0), edge, 1.0)
	draw_line(Vector2(0, height - 4.0), Vector2(width, height - 4.0), edge, 1.0)
	# Small corner rivets on the outer frame reveal.
	var rivet := Color(brass.r, brass.g, brass.b, 0.22)
	for corner in [Vector2(8, 8), Vector2(width - 8, 8), Vector2(8, height - 8), Vector2(width - 8, height - 8)]:
		draw_circle(corner, 1.6, rivet)


func _draw_seal_watermark(width: float, height: float) -> void:
	var radius := minf(height * 0.24, width * 0.12)
	if radius < 8.0:
		return
	UiCharterSeal.draw_charter_seal(self, Vector2(width * 0.9, height * 0.88), radius, 0, Color(1.0, 1.0, 1.0, 0.1))
