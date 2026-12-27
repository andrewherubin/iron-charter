extends RefCounted
## Canvas drawing helpers for card type ribbons and compact card detail text.

const UiTheme = preload("res://src/ui/theme.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")


static func draw_type_ribbon(
	canvas: CanvasItem, font: Font, type_rect: Rect2, kind: String, scale: float, ui_scale: float, is_zoom: bool
) -> void:
	var type_color := UiCardPresentation.kind_color(kind)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(type_color.r, type_color.g, type_color.b, 0.95)
	style.border_color = type_color.lightened(0.3)
	style.set_border_width_all(maxi(1, int(round(1.0 * scale))))
	style.set_corner_radius_all(maxi(2, int(round(3.0 * scale))))
	style.anti_aliasing = true
	canvas.draw_style_box(style, type_rect)
	var center_y := type_rect.position.y + type_rect.size.y * 0.5
	var icon_r := clampf(type_rect.size.y * 0.27, 3.0, 9.0 * ui_scale)
	var icon_center := Vector2(type_rect.position.x + maxf(4.0, 5.0 * scale), center_y)
	draw_type_icon(canvas, icon_center, icon_r, kind, UiTheme.INK)
	var label_left := icon_center.x + icon_r + maxf(3.0, 4.0 * scale)
	var label := UiCardPresentation.kind_display(kind)
	var subtitle := UiCardPresentation.kind_subtitle(kind)
	var desired_size := maxi(7, int(round(9.0 * scale)))
	var subtitle_size := maxi(6, int(round(7.0 * scale)))
	if is_zoom:
		desired_size = maxi(9, int(round(13.0 * ui_scale)))
		subtitle_size = maxi(8, int(round(10.0 * ui_scale)))
	var right_pad := maxf(3.0, 4.0 * scale)
	var subtitle_width := 0.0
	if subtitle != "":
		subtitle_width = font.get_string_size(subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, subtitle_size).x
	var reserved := subtitle_width + 5.0 * scale if subtitle_width > 0.0 else 0.0
	var max_label_width := maxf(8.0, type_rect.size.x - (label_left - type_rect.position.x) - right_pad - reserved)
	var font_size := fit_font_size(font, label, desired_size, maxf(6, desired_size - 4), max_label_width)
	var fitted := truncate(font, label, font_size, max_label_width)
	var label_baseline := center_y - font.get_height(font_size) * 0.5 + font.get_ascent(font_size)
	canvas.draw_string(
		font, Vector2(label_left, label_baseline), fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UiTheme.INK
	)
	if subtitle != "" and type_rect.size.x > 72.0 * ui_scale:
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
				Color(0.07, 0.065, 0.055, 0.84)
			)


static func draw_type_icon(canvas: CanvasItem, center: Vector2, radius: float, kind: String, color: Color) -> void:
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


static func draw_compact_details(
	canvas: CanvasItem, font: Font, rect: Rect2, card: Dictionary, card_def: Dictionary, kind: String, scale: float
) -> void:
	if rect.size.y < 8.0:
		return
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.03, 0.042, 0.55)
	style.border_color = Color(1, 1, 1, 0.05)
	style.set_border_width_all(1)
	style.set_corner_radius_all(maxi(2, int(round(3.0 * scale))))
	canvas.draw_style_box(style, rect)
	var pad_x := maxf(2.5, 3.0 * scale)
	var pad_y := maxf(1.5, 2.0 * scale)
	var labels: Array[String] = []
	for keyword_label in UiCardPresentation.keyword_labels(card_def if not card_def.is_empty() else card):
		labels.append(keyword_label)
	for zone_hint in UiCardPresentation.source_zone_hints(card, card_def):
		if not labels.has(zone_hint):
			labels.append(zone_hint)
	if not labels.is_empty():
		var font_size := maxi(6, int(round(7.4 * scale)))
		var chip_h := minf(rect.size.y - pad_y * 2.0, font.get_height(font_size) + maxf(2.0, 2.0 * scale))
		var chip_x := rect.position.x + pad_x
		var chip_y := rect.position.y + pad_y
		var color := UiCardPresentation.kind_color(kind)
		for raw_label in labels:
			var label_text := str(raw_label)
			var text_width := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var chip_w := text_width + maxf(5.0, 5.0 * scale)
			if chip_x + chip_w > rect.end.x - pad_x and chip_x > rect.position.x + pad_x:
				chip_x = rect.position.x + pad_x
				chip_y += chip_h + maxf(1.0, 1.5 * scale)
			if chip_y + chip_h > rect.end.y - pad_y + 0.5:
				break
			var chip_style := StyleBoxFlat.new()
			chip_style.bg_color = Color(color.r, color.g, color.b, 0.16)
			chip_style.border_color = Color(color.r, color.g, color.b, 0.72)
			chip_style.set_border_width_all(1)
			chip_style.set_corner_radius_all(maxi(2, int(round(3.0 * scale))))
			canvas.draw_style_box(chip_style, Rect2(chip_x, chip_y, chip_w, chip_h))
			var baseline := chip_y + (chip_h - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
			canvas.draw_string(
				font,
				Vector2(chip_x + chip_w * 0.5 - text_width * 0.5, baseline),
				label_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				font_size,
				color.lightened(0.35)
			)
			chip_x += chip_w + maxf(2.0, 2.0 * scale)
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
	var detail_size := maxi(6, int(round(7.6 * scale)))
	var detail_fitted := truncate(font, detail, detail_size, rect.size.x - pad_x * 2.0)
	if detail_fitted == "":
		return
	var detail_baseline := rect.position.y + pad_y + font.get_ascent(detail_size)
	canvas.draw_string(
		font,
		Vector2(rect.position.x + pad_x, detail_baseline),
		detail_fitted,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		detail_size,
		Color(0.72, 0.78, 0.84, 0.92)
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
