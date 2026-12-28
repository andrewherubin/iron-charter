class_name UiCardBackRenderer
extends RefCounted
## Shared neutral Black-Plate Charter card back (soot plate, brass keylines,
## neutral five-socket Charter Seal medallion, SET latch tag on minis).

const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiCharterSeal = preload("res://src/ui/charter_seal.gd")


static func draw(canvas: CanvasItem, rect: Rect2, mode_name: String, ui_scale: float) -> void:
	var scale := clampf(rect.size.x / 108.0, 0.25, 3.6)
	var name_font := UiTheme.font_role("heading")
	var serif_font := UiTheme.font_role("serif")
	if name_font == null:
		name_font = ThemeDB.fallback_font
	if name_font == null:
		return
	if serif_font == null:
		serif_font = name_font
	var border_w := maxi(1, int(round(2.4 * maxf(scale, 0.5))))
	var radius := maxi(2, int(round(7.0 * minf(scale, 1.5))))
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.059, 0.075, 0.098, 1)
	frame.border_color = Color(0.55, 0.43, 0.24, 0.9)
	frame.set_border_width_all(border_w)
	frame.set_corner_radius_all(radius)
	frame.anti_aliasing = true
	canvas.draw_style_box(frame, rect)
	var inner_gap := maxf(2.0, 4.0 * maxf(scale, 0.5))
	var inner := rect.grow(-float(border_w) - inner_gap)
	if inner.size.x <= 2.0 or inner.size.y <= 2.0:
		return
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0.039, 0.051, 0.069, 1)
	inner_style.border_color = Color(0.78, 0.6, 0.3, 0.4)
	inner_style.set_border_width_all(1)
	inner_style.set_corner_radius_all(maxi(1, radius - 2))
	inner_style.anti_aliasing = true
	canvas.draw_style_box(inner_style, inner)
	var engrave := Color(0.78, 0.6, 0.3, 0.14)
	for i in range(3):
		var offset := (3.0 + 4.0 * float(i)) * maxf(scale, 0.5)
		canvas.draw_line(
			inner.position + Vector2(offset, 6.0 * maxf(scale, 0.5)),
			inner.position + Vector2(6.0 * maxf(scale, 0.5), offset),
			engrave,
			maxf(1.0, 1.0 * maxf(scale, 0.5))
		)
		canvas.draw_line(
			inner.end - Vector2(offset, 6.0 * maxf(scale, 0.5)),
			inner.end - Vector2(6.0 * maxf(scale, 0.5), offset),
			engrave,
			maxf(1.0, 1.0 * maxf(scale, 0.5))
		)
	var seal_radius := minf(inner.size.x, inner.size.y) * 0.28
	var seal_center := Vector2(inner.position.x + inner.size.x * 0.5, inner.position.y + inner.size.y * 0.43)
	UiCharterSeal.draw_charter_seal(canvas, seal_center, seal_radius, 0, Color(1, 1, 1, 0.92))
	if mode_name == "mini":
		_draw_set_latch(canvas, name_font, inner)
		return
	var title_size := clampi(int(round(rect.size.y * 0.062)), 7, maxi(7, int(round(28.0 * ui_scale))))
	var title_text := "IRON CHARTER"
	var title_width := serif_font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var title_y := inner.position.y + inner.size.y * 0.72
	if title_width <= inner.size.x - 4.0:
		canvas.draw_string(
			serif_font,
			Vector2(inner.position.x + (inner.size.x - title_width) * 0.5, title_y),
			title_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			title_size,
			UiTokensScript.MATERIAL_BRASS_LIGHT
		)
	var sub_size := maxi(7, int(round(rect.size.y * 0.036)))
	var sub_text := "CHARTER PLATE"
	var sub_width := name_font.get_string_size(sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size).x
	if sub_width <= inner.size.x - 4.0:
		canvas.draw_string(
			name_font,
			Vector2(inner.position.x + (inner.size.x - sub_width) * 0.5, title_y + sub_size + 2.0),
			sub_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			sub_size,
			Color(0.62, 0.66, 0.72, 0.9)
		)


static func _draw_set_latch(canvas: CanvasItem, font: Font, inner: Rect2) -> void:
	var latch_size := 7
	var latch_text := "SET"
	var latch_w := font.get_string_size(latch_text, HORIZONTAL_ALIGNMENT_LEFT, -1, latch_size).x + 4.0
	var latch_rect := Rect2(
		inner.position.x + (inner.size.x - latch_w) * 0.5,
		inner.end.y - maxf(10.0, inner.size.y * 0.26),
		latch_w,
		maxf(9.0, font.get_height(latch_size) + 2.0)
	)
	var latch := StyleBoxFlat.new()
	latch.bg_color = Color(0.059, 0.071, 0.094, 0.95)
	latch.border_color = Color(0.78, 0.6, 0.3, 0.65)
	latch.set_border_width_all(1)
	latch.set_corner_radius_all(1)
	latch.anti_aliasing = true
	canvas.draw_style_box(latch, latch_rect)
	canvas.draw_string(
		font,
		Vector2(
			latch_rect.position.x + 2.0,
			(
				latch_rect.position.y
				+ (latch_rect.size.y - font.get_height(latch_size)) * 0.5
				+ font.get_ascent(latch_size)
			)
		),
		latch_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		latch_size,
		UiTokensScript.MATERIAL_BRASS_LIGHT
	)
