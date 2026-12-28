extends RefCounted
## Canvas drawing helpers for Black-Plate card type bands, neutral keyword chips and
## compact card detail text. No rules; pure presentation helpers.

const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")


## Backward-compatible entry point retained for existing callers.
static func draw_type_ribbon(
	canvas: CanvasItem, font: Font, type_rect: Rect2, kind: String, scale: float, ui_scale: float, is_zoom: bool
) -> void:
	draw_type_band(canvas, font, type_rect, kind, scale, ui_scale, is_zoom)


## Neutral dark type ledge with a hairline rule, brass type glyph and letterspaced
## microcopy (kind left, optional tier/subtitle right on zoom).
static func draw_type_band(
	canvas: CanvasItem,
	font: Font,
	type_rect: Rect2,
	kind: String,
	scale: float,
	ui_scale: float,
	is_zoom: bool,
	right_text: String = ""
) -> void:
	if type_rect.size.x < 8.0 or type_rect.size.y < 5.0:
		return
	var radius := maxi(1, int(round(3.0 * scale)))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.071, 0.094, 0.97)
	style.border_color = Color(0.24, 0.28, 0.34, 0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	canvas.draw_style_box(style, type_rect)
	var hairline_y := type_rect.position.y + 1.0
	canvas.draw_line(
		Vector2(type_rect.position.x + 1.0, hairline_y),
		Vector2(type_rect.end.x - 1.0, hairline_y),
		Color(0.78, 0.6, 0.3, 0.5),
		1.0
	)
	var center_y := type_rect.position.y + type_rect.size.y * 0.5
	var icon_r := clampf(type_rect.size.y * 0.24, 2.2, 8.0 * ui_scale)
	var icon_center := Vector2(type_rect.position.x + maxf(5.0, 9.0 * scale), center_y)
	draw_type_icon(canvas, icon_center, icon_r, kind, UiTokensScript.MATERIAL_BRASS_LIGHT)
	var label_left := icon_center.x + icon_r + maxf(3.0, 5.0 * scale)
	var label := UiCardPresentation.kind_display(kind)
	var subtitle := UiCardPresentation.kind_subtitle(kind)
	if right_text != "":
		subtitle = right_text
	var desired_size := maxi(7, int(round(type_rect.size.y * 0.62)))
	var subtitle_size := maxi(7, int(round(type_rect.size.y * 0.56)))
	if is_zoom:
		desired_size = maxi(10, int(round(13.0 * ui_scale)))
		subtitle_size = maxi(8, int(round(9.5 * ui_scale)))
	var right_pad := maxf(3.0, 6.0 * scale)
	var subtitle_width := 0.0
	if subtitle != "":
		subtitle_width = font.get_string_size(subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, subtitle_size).x
	var reserved := subtitle_width + 6.0 * scale if subtitle_width > 0.0 else 0.0
	var max_label_width := maxf(8.0, type_rect.size.x - (label_left - type_rect.position.x) - right_pad - reserved)
	var font_size := fit_font_size(font, label, desired_size, 7, max_label_width)
	var fitted := truncate(font, label, font_size, max_label_width)
	var label_baseline := center_y - font.get_height(font_size) * 0.5 + font.get_ascent(font_size)
	canvas.draw_string(
		font,
		Vector2(label_left, label_baseline),
		fitted,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		UiTokensScript.MATERIAL_VELLUM
	)
	if subtitle != "":
		var label_width := font.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if label_left + label_width + 5.0 * scale + subtitle_width <= type_rect.end.x - right_pad:
			var sub_x := type_rect.end.x - right_pad - subtitle_width
			var sub_baseline := center_y - font.get_height(subtitle_size) * 0.5 + font.get_ascent(subtitle_size)
			canvas.draw_string(
				font,
				Vector2(sub_x, sub_baseline),
				subtitle,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				subtitle_size,
				Color(0.74, 0.78, 0.84, 0.9)
			)


static func draw_type_icon(canvas: CanvasItem, center: Vector2, radius: float, kind: String, color: Color) -> void:
	if radius <= 0.3:
		return
	match kind:
		"unit":
			(
				canvas
				. draw_colored_polygon(
					PackedVector2Array(
						[
							center + Vector2(0, -radius),
							center + Vector2(radius, 0),
							center + Vector2(0, radius),
							center + Vector2(-radius, 0),
						]
					),
					color
				)
			)
		"leader":
			var star := PackedVector2Array()
			for i in range(10):
				var angle := -PI * 0.5 + float(i) * PI / 5.0
				var r := radius if i % 2 == 0 else radius * 0.45
				star.append(center + Vector2(cos(angle), sin(angle)) * r)
			canvas.draw_colored_polygon(star, color)
		"infrastructure":
			canvas.draw_rect(
				Rect2(center + Vector2(-radius * 0.55, -radius * 0.05), Vector2(radius * 1.1, radius * 0.95)), color
			)
			(
				canvas
				. draw_colored_polygon(
					PackedVector2Array(
						[
							center + Vector2(-radius * 0.82, -radius * 0.06),
							center + Vector2(0, -radius),
							center + Vector2(radius * 0.82, -radius * 0.06),
						]
					),
					color
				)
			)
		"directive":
			(
				canvas
				. draw_colored_polygon(
					PackedVector2Array(
						[
							center + Vector2(radius * 0.15, -radius),
							center + Vector2(-radius * 0.62, radius * 0.08),
							center + Vector2(-radius * 0.05, radius * 0.08),
							center + Vector2(-radius * 0.2, radius),
							center + Vector2(radius * 0.66, -radius * 0.12),
							center + Vector2(radius * 0.08, -radius * 0.12),
						]
					),
					color
				)
			)
		"operation":
			(
				canvas
				. draw_colored_polygon(
					PackedVector2Array(
						[
							center + Vector2(-radius, -radius * 0.72),
							center + Vector2(radius, -radius * 0.72),
							center + Vector2(0, radius),
						]
					),
					color
				)
			)
		"doctrine":
			canvas.draw_rect(
				Rect2(center + Vector2(-radius * 0.75, -radius * 0.7), Vector2(radius * 0.45, radius * 1.4)), color
			)
			canvas.draw_rect(
				Rect2(center + Vector2(radius * 0.3, -radius * 0.7), Vector2(radius * 0.45, radius * 1.4)), color
			)
		_:
			canvas.draw_circle(center, radius, color)


## Compact card text well content: at most two neutral stamped keyword chips in one
## row, or one subtitle/ability line. The well plate itself is drawn by the card widget.
static func draw_compact_details(
	canvas: CanvasItem, font: Font, rect: Rect2, card: Dictionary, card_def: Dictionary, kind: String, _scale: float
) -> void:
	if rect.size.x < 6.0 or rect.size.y < 5.0:
		return
	var vellum_well := kind in ["directive", "doctrine"]
	var ink_color := UiTokensScript.SURFACE_INK if vellum_well else UiTokensScript.SURFACE_INKWELL_TEXT
	var labels: Array[String] = []
	for keyword_label in UiCardPresentation.keyword_labels(card_def if not card_def.is_empty() else card):
		if labels.size() >= 2:
			break
		if not labels.has(keyword_label):
			labels.append(keyword_label)
	for zone_hint in UiCardPresentation.source_zone_hints(card, card_def):
		if labels.size() >= 2:
			break
		if not labels.has(zone_hint):
			labels.append(zone_hint)
	if not labels.is_empty():
		var chip_font_size := maxi(7, int(round(minf(rect.size.y * 0.5, 8.0))))
		var chip_h := minf(rect.size.y, maxf(9.0, font.get_height(chip_font_size) + 2.0))
		var chip_y := rect.position.y + (rect.size.y - chip_h) * 0.5
		var chip_x := rect.position.x
		for raw_label in labels:
			var label_text := str(raw_label).to_upper()
			var text_width := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, chip_font_size).x
			var chip_w := text_width + 6.0
			if chip_x + chip_w > rect.end.x + 0.5:
				var available := rect.end.x - chip_x
				if available < 12.0:
					break
				label_text = truncate(font, label_text, chip_font_size, available - 4.0)
				if label_text == "":
					break
				text_width = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, chip_font_size).x
				chip_w = minf(available, text_width + 6.0)
			var chip_style := StyleBoxFlat.new()
			if vellum_well:
				chip_style.bg_color = Color(0.1, 0.08, 0.055, 0.12)
				chip_style.border_color = Color(0.24, 0.19, 0.12, 0.6)
			else:
				chip_style.bg_color = Color(0.035, 0.043, 0.058, 0.78)
				chip_style.border_color = Color(0.56, 0.48, 0.36, 0.6)
			chip_style.set_border_width_all(1)
			chip_style.set_corner_radius_all(1)
			chip_style.anti_aliasing = true
			var chip_rect := Rect2(chip_x, chip_y, chip_w, chip_h)
			canvas.draw_style_box(chip_style, chip_rect)
			var baseline := chip_y + (chip_h - font.get_height(chip_font_size)) * 0.5 + font.get_ascent(chip_font_size)
			canvas.draw_string(
				font,
				Vector2(chip_x + 3.0, baseline),
				label_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				chip_font_size,
				ink_color
			)
			chip_x += chip_w + 3.0
		return
	var detail := ""
	if kind in ["directive", "operation", "doctrine"]:
		detail = UiCardPresentation.kind_subtitle(kind)
	if detail == "":
		detail = UiCardPresentation.first_ability_name(card, card_def)
	if detail == "":
		detail = UiCardPresentation.kind_subtitle(kind)
	if detail == "":
		return
	var detail_size := maxi(7, int(round(minf(rect.size.y * 0.55, 9.0))))
	var detail_fitted := truncate(font, detail, detail_size, rect.size.x)
	if detail_fitted == "":
		return
	var detail_baseline := (
		rect.position.y + (rect.size.y - font.get_height(detail_size)) * 0.5 + font.get_ascent(detail_size)
	)
	canvas.draw_string(
		font,
		Vector2(rect.position.x, detail_baseline),
		detail_fitted,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		detail_size,
		ink_color
	)


static func fit_font_size(font: Font, text: String, desired_size: int, min_size: int, max_width: float) -> int:
	var size := maxi(desired_size, min_size)
	while size > min_size and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
		size -= 1
	return size


static func truncate(font: Font, text: String, font_size: int, max_width: float) -> String:
	if max_width <= 0.0:
		return ""
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
		return text
	var ellipsis := "..."
	var available := maxf(0.0, max_width - font.get_string_size(ellipsis, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var cut := text
	while cut.length() > 0 and font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > available:
		cut = cut.substr(0, cut.length() - 1)
	return cut.strip_edges(true, false) + ellipsis
