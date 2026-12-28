class_name UiCardFaceRenderer
extends RefCounted
## Draws the 5:7 Black-Plate Charter card face (ledger plates, name ribbon, cost rail,
## tier hardware, neutral type band, text well, P/T plaque, status rail) and pile face.
## Presentation only; no rules or hidden-info lookups.

const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiCardLayout = preload("res://src/ui/card_layout.gd")
const UiCardDecor = preload("res://src/ui/card_type_decor.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")
const UiCardArtPlate = preload("res://src/ui/card_art_plate.gd")

const PIP_SHAPES := {
	"government": "hexagon",
	"military": "shield",
	"industry": "gear_hex",
	"commerce": "diamond",
	"underworld": "hollow_coin",
}
const BADGE_PRIORITY := {
	"attacking": 0,
	"blocking": 1,
	"cannot_block": 2,
	"must_attack": 3,
	"cannot_be_blocked": 4,
	"must_be_blocked": 5,
	"pinned": 6,
	"committed": 7,
	"summoning_sick": 8,
	"counter": 9,
	"damage": 10,
	"exile_on_death": 11,
	"processed": 12,
	"exiled": 13,
	"used": 14,
	"ready": 15,
	"passive": 16,
	"token": 17,
}

var canvas: CanvasItem
var rect: Rect2
var card: Dictionary = {}
var card_def: Dictionary = {}
var card_content: Dictionary = {}
var badge_context: Dictionary = {}
var mode_name: String = "battlefield"
var ui_scale: float = 1.0


func _init(
	p_canvas: CanvasItem,
	p_rect: Rect2,
	p_card: Dictionary,
	p_card_def: Dictionary,
	p_card_content: Dictionary,
	p_badge_context: Dictionary,
	p_mode_name: String,
	p_ui_scale: float
) -> void:
	canvas = p_canvas
	rect = p_rect
	card = p_card
	card_def = p_card_def
	card_content = p_card_content
	badge_context = p_badge_context
	mode_name = p_mode_name
	ui_scale = p_ui_scale


func _display_kind() -> String:
	if bool(card.get("is_token", false)):
		return "token"
	var kind := str(card.get("kind", ""))
	if kind == "" and card_def is Dictionary:
		kind = str(card_def.get("type", ""))
	if kind == "unit" and str(card.get("card_id", "")).ends_with("_token"):
		return "token"
	return kind


func draw_face() -> void:
	if rect.size.x < 8.0 or rect.size.y < 12.0:
		return
	var name_font := UiTheme.font_role("heading")
	if name_font == null:
		return
	var serif_font := UiTheme.font_role("serif")
	if serif_font == null:
		serif_font = name_font
	var pt_font := UiTheme.font_role("mono_semibold")
	if pt_font == null:
		pt_font = name_font
	var body_font := UiTheme.font_role("body")
	if body_font == null:
		body_font = name_font
	var italic_font := UiTheme.font_role("serif_italic")
	if italic_font == null:
		italic_font = serif_font
	var s := UiCardLayout.design_scale(rect)
	var kind := _display_kind()
	var is_zoom := mode_name == "zoom"
	var palette := UiCardPresentation.card_palette(card, card_def)
	var accent: Color = palette["accent"]
	var unit_like := UiCardPresentation.is_unit_like(card) or kind == "token"
	var frame_w := maxi(1, int(round(3.0 * maxf(s, 0.35))))
	var frame := StyleBoxFlat.new()
	frame.bg_color = palette["frame"]
	frame.border_color = accent.darkened(0.2)
	frame.set_border_width_all(frame_w)
	_radius_style(frame, _radius(rect))
	canvas.draw_style_box(frame, rect)
	var inner := rect.grow(-float(frame_w))
	var body := StyleBoxFlat.new()
	body.bg_color = Color(palette["frame"]).darkened(0.25)
	body.border_color = Color(0.3, 0.34, 0.4, 0.45)
	body.set_border_width_all(1)
	_radius_style(body, maxi(1, _radius(rect) - 1))
	canvas.draw_style_box(body, inner)
	_draw_kind_hardware(inner, kind, accent, s)
	var zones := UiCardLayout.zones_for_face(rect, kind, unit_like)
	var art_rect: Rect2 = zones["art"]
	UiCardArtPlate.draw_art(canvas, art_rect, palette, card, card_content, kind, s)
	UiCardArtPlate.draw_state_overlays(canvas, art_rect, card, badge_context, kind, s, name_font)
	_draw_cost_rail(pt_font)
	_draw_tier_hardware(kind, s)
	var name_rect: Rect2 = zones["name"]
	var name_font_use := serif_font if kind in ["leader", "doctrine"] else name_font
	_draw_name(name_font_use, name_rect, accent, s, is_zoom, kind)
	var type_rect: Rect2 = zones["type_band"]
	var right_text := UiCardLayout.tier_label(card, card_def) if is_zoom else ""
	UiCardDecor.draw_type_band(canvas, name_font, type_rect, kind, s, ui_scale, is_zoom, right_text)
	var well_rect: Rect2 = zones["text_well"]
	var vellum := UiCardLayout.is_vellum_kind(kind)
	_draw_text_well(well_rect, palette, kind, vellum, s)
	var pad := maxf(2.0, 5.0 * s)
	var content_rect := well_rect.grow(-pad)
	if content_rect.size.x > 4.0 and content_rect.size.y > 4.0:
		if is_zoom:
			_draw_zoom_text(body_font, italic_font, content_rect, vellum)
		else:
			UiCardDecor.draw_compact_details(canvas, name_font, content_rect, card, card_def, kind, s)
	if unit_like:
		var pt_rect: Rect2 = zones["pt"]
		_draw_pt_plaque(pt_font, pt_rect, s, is_zoom)
	var status_rect: Rect2 = zones["status_rail"]
	var footer_rect: Rect2 = zones["footer_seal"]
	_draw_status_or_footer(name_font, status_rect, footer_rect, palette, s, kind, is_zoom)


func _radius(source_rect: Rect2) -> int:
	var scale := clampf(source_rect.size.x / 108.0, 0.25, 3.6)
	return maxi(2, int(round(7.0 * minf(scale, 1.5))))


func _radius_style(style: StyleBoxFlat, radius: int) -> void:
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true


func _draw_kind_hardware(inner: Rect2, kind: String, accent: Color, s: float) -> void:
	var line_w := maxf(1.0, 2.0 * s)
	if kind == "unit":
		var r := maxf(1.0, 2.2 * s)
		var inset := 4.0 * maxf(s * 2.0, 0.5)
		for corner in [
			inner.position + Vector2(inset, inset),
			Vector2(inner.end.x - inset, inner.position.y + inset),
			Vector2(inner.position.x + inset, inner.end.y - inset),
			inner.end - Vector2(inset, inset),
		]:
			canvas.draw_circle(corner, r, Color(accent.r, accent.g, accent.b, 0.55))
	elif kind == "infrastructure":
		var bar_h := maxf(1.0, 2.0 * s)
		canvas.draw_line(
			Vector2(inner.position.x + 2.0, inner.end.y - bar_h),
			Vector2(inner.end.x - 2.0, inner.end.y - bar_h),
			Color(accent.r, accent.g, accent.b, 0.45),
			bar_h,
			true
		)
	elif kind == "directive":
		var cut := maxf(4.0, inner.size.x * 0.08)
		(
			canvas
			. draw_colored_polygon(
				PackedVector2Array(
					[
						Vector2(inner.end.x - cut, inner.position.y),
						Vector2(inner.end.x, inner.position.y),
						Vector2(inner.end.x, inner.position.y + cut),
					]
				),
				Color(0.035, 0.043, 0.058, 0.98)
			)
		)
		canvas.draw_line(
			Vector2(inner.end.x - cut, inner.position.y),
			Vector2(inner.end.x, inner.position.y + cut),
			UiTokensScript.MATERIAL_BRASS,
			line_w,
			true
		)
	elif kind == "operation":
		var clasp_h := maxf(2.0, 6.0 * s)
		for side_x in [inner.position.x + 1.0, inner.end.x - 2.0]:
			canvas.draw_line(
				Vector2(side_x, inner.position.y + inner.size.y * 0.34),
				Vector2(side_x, inner.position.y + inner.size.y * 0.34 + clasp_h),
				UiTokensScript.MATERIAL_BRASS,
				maxf(1.0, 1.8 * s),
				true
			)


func _draw_name(font: Font, name_rect: Rect2, accent: Color, s: float, is_zoom: bool, kind: String) -> void:
	if name_rect.size.x < 6.0 or name_rect.size.y < 5.0:
		return
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.031, 0.043, 0.063, 0.9)
	var border_color := (
		Color(accent.r, accent.g, accent.b, 0.55) if kind in ["leader", "doctrine"] else Color(0.78, 0.6, 0.3, 0.45)
	)
	style.border_color = border_color
	style.set_border_width_all(1)
	_radius_style(style, maxi(1, int(round(3.0 * s))))
	canvas.draw_style_box(style, name_rect)
	var max_width := maxf(6.0, name_rect.size.x - maxf(4.0, 10.0 * s))
	var name_text := UiCardPresentation.display_name(card, card_def)
	var desired_size := 9
	var min_size := 7
	if is_zoom:
		desired_size = maxi(24, int(round(UiTokensScript.FONT_SIZE_CARD_NAME_ZOOM_MAX * ui_scale)))
		min_size = maxi(20, int(round(UiTokensScript.FONT_SIZE_CARD_NAME_AUTO_SHRINK_FLOOR * ui_scale)))
	elif mode_name == "hand" or mode_name == "command":
		desired_size = 8
	else:
		desired_size = 9
	var font_size := _fit_font_size(font, name_text, desired_size, min_size, max_width)
	var fitted := _truncate(font, name_text, font_size, max_width)
	var baseline := (
		name_rect.position.y + (name_rect.size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	)
	canvas.draw_string(
		font,
		Vector2(name_rect.position.x + maxf(2.0, 5.0 * s), baseline),
		fitted,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		UiTokensScript.MATERIAL_VELLUM
	)


func _draw_cost_rail(font: Font) -> void:
	if not card.has("cost"):
		return
	var cost := UiCardPresentation.cost_parts(card.get("cost", {}))
	var generic := int(cost.get("generic", 0))
	var pips: Array = cost.get("pips", [])
	if generic <= 0 and pips.is_empty():
		return
	var items := UiCardLayout.cost_rail_units(generic, pips)
	for raw_item in items:
		var item: Dictionary = raw_item
		var center := UiCardLayout.scaled_point(rect, item.get("center", Vector2.ZERO))
		var radius := UiCardLayout.scaled_radius(rect, float(item.get("radius", 22.0)))
		if str(item.get("kind", "")) == "generic":
			_draw_generic_cost_badge(font, center, maxf(3.0, radius), str(item.get("text", "")))
		else:
			_draw_faction_pip(center, maxf(2.5, radius), str(item.get("faction", "")))


func _draw_generic_cost_badge(font: Font, center: Vector2, radius: float, text: String) -> void:
	var points := PackedVector2Array()
	for i in range(8):
		var angle := TAU * float(i) / 8.0 + PI / 8.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	canvas.draw_colored_polygon(points, Color(0.059, 0.071, 0.094, 0.98))
	points.append(points[0])
	canvas.draw_polyline(points, UiTokensScript.MATERIAL_BRASS, maxf(1.0, radius * 0.18), true)
	var font_size := maxi(7, int(round(radius * 1.05)))
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := center.y - font.get_height(font_size) * 0.5 + font.get_ascent(font_size)
	canvas.draw_string(
		font,
		Vector2(center.x - text_width * 0.5, baseline),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		UiTokensScript.MATERIAL_BRASS_LIGHT
	)


func _faction_pip_fill(faction: String) -> Color:
	if UiTokensScript.FACTION_COLOR_TABLE.has(faction):
		return UiTokensScript.faction_color(faction, "ui")
	return UiTokensScript.MATERIAL_STEEL


func _draw_faction_pip(center: Vector2, radius: float, faction: String) -> void:
	var accent := _faction_pip_fill(faction)
	var shape := str(PIP_SHAPES.get(faction, "circle"))
	var border_w := maxf(1.0, radius * 0.2)
	match shape:
		"hexagon":
			var pts := PackedVector2Array()
			for i in range(6):
				var angle := TAU * float(i) / 6.0 + PI / 6.0
				pts.append(center + Vector2(cos(angle), sin(angle)) * radius)
			_fill_and_outline_polygon(pts, accent.darkened(0.25), accent.lightened(0.25), border_w)
		"shield":
			var pts := PackedVector2Array(
				[
					center + Vector2(-radius * 0.85, -radius * 0.8),
					center + Vector2(radius * 0.85, -radius * 0.8),
					center + Vector2(radius * 0.75, radius * 0.25),
					center + Vector2(0, radius),
					center + Vector2(-radius * 0.75, radius * 0.25),
				]
			)
			_fill_and_outline_polygon(pts, accent.darkened(0.25), accent.lightened(0.25), border_w)
		"gear_hex":
			var pts := PackedVector2Array()
			for i in range(6):
				var angle := TAU * float(i) / 6.0 + PI / 6.0
				pts.append(center + Vector2(cos(angle), sin(angle)) * radius)
			_fill_and_outline_polygon(pts, accent.darkened(0.25), accent.lightened(0.25), border_w)
			for i in range(6):
				var angle := TAU * float(i) / 6.0
				var dir := Vector2(cos(angle), sin(angle))
				canvas.draw_line(
					center + dir * radius * 0.35,
					center + dir * radius * 0.85,
					accent.darkened(0.45),
					maxf(1.0, border_w * 0.6),
					true
				)
		"diamond":
			var pts := PackedVector2Array(
				[
					center + Vector2(0, -radius),
					center + Vector2(radius * 0.78, 0),
					center + Vector2(0, radius),
					center + Vector2(-radius * 0.78, 0),
				]
			)
			_fill_and_outline_polygon(pts, accent.darkened(0.25), accent.lightened(0.25), border_w)
		"hollow_coin":
			canvas.draw_circle(center, radius, accent.darkened(0.35))
			canvas.draw_arc(center, radius * 0.92, 0.0, TAU, 20, accent.lightened(0.2), border_w, true)
			canvas.draw_circle(center, radius * 0.34, Color(0.04, 0.05, 0.07, 0.95))
			canvas.draw_arc(
				center, radius * 0.34, 0.0, TAU, 12, accent.lightened(0.35), maxf(1.0, border_w * 0.6), true
			)
		_:
			canvas.draw_circle(center, radius, accent)
			canvas.draw_arc(center, radius, 0.0, TAU, 16, accent.lightened(0.3), border_w, true)


func _fill_and_outline_polygon(points: PackedVector2Array, fill: Color, border: Color, border_w: float) -> void:
	canvas.draw_colored_polygon(points, fill)
	var outline := PackedVector2Array(points)
	outline.append(points[0])
	canvas.draw_polyline(outline, border, border_w, true)


func _draw_tier_hardware(kind: String, s: float) -> void:
	if kind == "token":
		return
	var anchor := UiCardLayout.scaled_point(rect, Vector2(446.0, 41.0))
	var brass := UiTokensScript.MATERIAL_BRASS_LIGHT
	var steel := UiTokensScript.MATERIAL_STEEL
	if kind == "leader":
		var crest_r := maxf(2.4, 16.0 * s)
		var pts := PackedVector2Array()
		for i in range(10):
			var angle := -PI * 0.5 + float(i) * PI / 5.0
			var r := crest_r if i % 2 == 0 else crest_r * 0.48
			pts.append(anchor + Vector2(cos(angle), sin(angle)) * r)
		canvas.draw_colored_polygon(pts, brass)
		canvas.draw_circle(anchor, maxf(1.0, crest_r * 0.3), UiTokensScript.MATERIAL_GRAPHITE)
		return
	var tier := UiCardLayout.tier_level(card, card_def)
	var r := maxf(2.2, 12.0 * s)
	for i in range(tier):
		var center := anchor - Vector2(float(i) * r * 2.3, 0.0)
		var pts := PackedVector2Array(
			[
				center + Vector2(0, -r),
				center + Vector2(r * 0.72, 0),
				center + Vector2(0, r),
				center + Vector2(-r * 0.72, 0),
			]
		)
		canvas.draw_colored_polygon(pts, brass if i == 0 else steel)
		var outline := PackedVector2Array(pts)
		outline.append(pts[0])
		canvas.draw_polyline(outline, Color(0.05, 0.06, 0.08, 0.8), maxf(1.0, r * 0.25), true)
	if tier >= 3:
		var line_y := anchor.y + r * 1.7
		var line_x0 := anchor.x - r * 0.9
		var line_x1 := anchor.x + r * 0.9
		canvas.draw_line(Vector2(line_x0, line_y), Vector2(line_x1, line_y), brass, maxf(1.0, r * 0.22), true)
		canvas.draw_line(
			Vector2(line_x0, line_y + maxf(1.0, r * 0.5)),
			Vector2(line_x1, line_y + maxf(1.0, r * 0.5)),
			Color(brass.r, brass.g, brass.b, 0.65),
			maxf(1.0, r * 0.18),
			true
		)
	elif tier == 2:
		var clasp_y := anchor.y + r * 1.6
		canvas.draw_line(
			Vector2(anchor.x - r * 0.8, clasp_y),
			Vector2(anchor.x + r * 0.8, clasp_y),
			Color(brass.r, brass.g, brass.b, 0.7),
			maxf(1.0, r * 0.22),
			true
		)


func _draw_text_well(well_rect: Rect2, palette: Dictionary, kind: String, vellum: bool, s: float) -> void:
	var accent: Color = palette["accent"]
	var deep: Color = palette["body"]
	var style := StyleBoxFlat.new()
	if vellum:
		style.bg_color = Color(0.914, 0.871, 0.776, 0.98)
		style.border_color = Color(0.2, 0.16, 0.1, 0.7)
	else:
		var base := UiTokensScript.SURFACE_INKWELL
		var tint := (
			deep if kind in ["unit", "leader", "infrastructure", "operation"] else UiTokensScript.MATERIAL_GRAPHITE
		)
		style.bg_color = Color(
			lerpf(base.r, tint.r, 0.24), lerpf(base.g, tint.g, 0.24), lerpf(base.b, tint.b, 0.24), 0.93
		)
		style.border_color = Color(accent.r, accent.g, accent.b, 0.34)
	style.set_border_width_all(1)
	_radius_style(style, maxi(1, int(round(3.0 * s))))
	canvas.draw_style_box(style, well_rect)


func _draw_zoom_text(body_font: Font, italic_font: Font, content_rect: Rect2, vellum: bool) -> void:
	var rules := UiCardPresentation.rules_text(card, card_def, card_content)
	var flavor := ""
	if card_def is Dictionary:
		flavor = str(card_def.get("flavor_text", "")).strip_edges()
	if rules == "" and flavor == "":
		return
	var ink_color := UiTokensScript.SURFACE_INK if vellum else UiTokensScript.SURFACE_INKWELL_TEXT
	var flavor_color := Color(0.27, 0.23, 0.17, 0.9) if vellum else Color(0.76, 0.76, 0.72, 0.86)
	var avail_w := maxf(4.0, content_rect.size.x)
	var avail_h := maxf(4.0, content_rect.size.y)
	var flavor_size := maxi(8, int(round(UiTokensScript.FONT_SIZE_FLAVOUR_ZOOM * ui_scale)))
	if rules != "":
		var desired := maxi(12, int(round(UiTokensScript.FONT_SIZE_RULES_REMINDER_ZOOM * ui_scale)))
		var minimum := maxi(7, int(round(UiTokensScript.MIN_RULES_PX * ui_scale)))
		var rules_size := _fit_rules_font_size(body_font, rules, avail_w, avail_h, desired, minimum)
		var measured := body_font.get_multiline_string_size(rules, HORIZONTAL_ALIGNMENT_LEFT, avail_w, rules_size)
		var line_h := body_font.get_height(rules_size)
		var max_lines := maxi(1, int(floor(avail_h / maxf(1.0, line_h))))
		canvas.draw_multiline_string(
			body_font,
			Vector2(content_rect.position.x, content_rect.position.y + body_font.get_ascent(rules_size)),
			rules,
			HORIZONTAL_ALIGNMENT_LEFT,
			avail_w,
			rules_size,
			max_lines,
			ink_color
		)
		if flavor != "":
			var remaining := avail_h - measured.y - line_h * 0.2
			var flavor_line_h := italic_font.get_height(flavor_size)
			if remaining >= flavor_line_h * 1.9:
				var flavor_top := content_rect.position.y + measured.y + line_h * 0.2
				var flavor_lines := maxi(1, int(floor(remaining / maxf(1.0, flavor_line_h))))
				canvas.draw_multiline_string(
					italic_font,
					Vector2(content_rect.position.x, flavor_top + italic_font.get_ascent(flavor_size)),
					flavor,
					HORIZONTAL_ALIGNMENT_LEFT,
					avail_w,
					flavor_size,
					flavor_lines,
					flavor_color
				)
		return
	if flavor != "":
		var line_h := italic_font.get_height(flavor_size)
		var max_lines := maxi(1, int(floor(avail_h / maxf(1.0, line_h))))
		canvas.draw_multiline_string(
			italic_font,
			Vector2(content_rect.position.x, content_rect.position.y + italic_font.get_ascent(flavor_size)),
			flavor,
			HORIZONTAL_ALIGNMENT_LEFT,
			avail_w,
			flavor_size,
			max_lines,
			flavor_color
		)


func _draw_pt_plaque(font: Font, pt_rect: Rect2, s: float, is_zoom: bool) -> void:
	if pt_rect.size.x < 4.0 or pt_rect.size.y < 3.0:
		return
	var stats := UiCardPresentation.power_toughness(card)
	var pt_text := str(stats["text"])
	var pt_color := UiCardPresentation.pt_color(card)
	var damaged := bool(stats.get("damaged", false))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.055, 0.05, 0.96) if damaged else Color(0.115, 0.14, 0.18, 0.97)
	style.border_color = pt_color if damaged else Color(0.78, 0.6, 0.3, 0.75)
	style.set_border_width_all(maxi(1, int(round(2.0 * maxf(s, 0.35)))))
	_radius_style(style, maxi(1, int(round(3.0 * s))))
	canvas.draw_style_box(style, pt_rect)
	var desired := 10
	if is_zoom:
		desired = maxi(7, int(round(30.0 * ui_scale)))
	elif mode_name == "hand" or mode_name == "command":
		desired = 9
	var font_size := _fit_font_size(font, pt_text, desired, 7, pt_rect.size.x - 2.0)
	var text_width := font.get_string_size(pt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := (
		pt_rect.position.y + (pt_rect.size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	)
	canvas.draw_string(
		font,
		Vector2(pt_rect.position.x + (pt_rect.size.x - text_width) * 0.5, baseline),
		pt_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		pt_color
	)


func _badge_sort_key(badge: Dictionary) -> int:
	var kind := str(badge.get("kind", ""))
	return int(BADGE_PRIORITY.get(kind, 30))


func _draw_status_or_footer(
	font: Font, status_rect: Rect2, footer_rect: Rect2, palette: Dictionary, s: float, kind: String, is_zoom: bool
) -> void:
	var badges := UiCardPresentation.status_badges(card, badge_context)
	if badges.is_empty():
		_draw_footer_seal(font, footer_rect, palette, s, kind)
		return
	var sorted_badges: Array = badges.duplicate()
	sorted_badges.sort_custom(func(a, b): return _badge_sort_key(a) < _badge_sort_key(b))
	var max_x := status_rect.end.x
	var chip_font_size := (
		maxi(9, int(round(11.0 * ui_scale))) if is_zoom else maxi(7, int(round(7.0 * maxf(s / 0.18, 1.0))))
	)
	var text_h := font.get_height(chip_font_size)
	var chip_h := minf(status_rect.size.y, maxf(text_h + 2.0, status_rect.size.y * 0.56))
	var chip_y := status_rect.position.y + (status_rect.size.y - chip_h) * 0.5
	var chip_x := status_rect.position.x
	var max_chips := 4 if is_zoom else 3
	var shown := 0
	var total := sorted_badges.size()
	for raw_badge in sorted_badges:
		var badge: Dictionary = raw_badge
		if shown >= max_chips:
			break
		var text := _compact_badge_text(str(badge.get("text", "")))
		if text == "":
			continue
		var badge_color: Color = badge.get("color", UiTheme.TEXT)
		var fitted := _truncate(font, text, chip_font_size, maxf(8.0, max_x - chip_x - 6.0))
		if fitted == "":
			break
		var text_width := font.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, chip_font_size).x
		var chip_w := text_width + maxf(5.0, 4.0 * maxf(s / 0.18, 1.0))
		if chip_x + chip_w > max_x and shown > 0:
			break
		chip_w = minf(chip_w, max_x - chip_x)
		var chip_style := StyleBoxFlat.new()
		chip_style.bg_color = Color(0.031, 0.043, 0.063, 0.92)
		chip_style.border_color = Color(badge_color.r, badge_color.g, badge_color.b, 0.78)
		chip_style.set_border_width_all(1)
		_radius_style(chip_style, maxi(1, int(round(2.0 * maxf(s / 0.18, 0.5)))))
		canvas.draw_style_box(chip_style, Rect2(chip_x, chip_y, chip_w, chip_h))
		var baseline := chip_y + (chip_h - text_h) * 0.5 + font.get_ascent(chip_font_size)
		canvas.draw_string(
			font,
			Vector2(chip_x + maxf(2.0, 2.5 * maxf(s / 0.18, 1.0)), baseline),
			fitted,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			chip_font_size,
			badge_color
		)
		chip_x += chip_w + maxf(2.0, 2.0 * maxf(s / 0.18, 1.0))
		shown += 1
		if not is_zoom and shown >= 2:
			break
	if shown < total and shown < max_chips:
		var more_text := "+%d" % (total - shown)
		var more_w := font.get_string_size(more_text, HORIZONTAL_ALIGNMENT_LEFT, -1, chip_font_size).x + 5.0
		if chip_x + more_w <= max_x:
			canvas.draw_string(
				font,
				Vector2(chip_x + 2.0, chip_y + (chip_h - text_h) * 0.5 + font.get_ascent(chip_font_size)),
				more_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				chip_font_size,
				UiTheme.TEXT_MUTED
			)


func _draw_footer_seal(font: Font, seal_rect: Rect2, palette: Dictionary, s: float, kind: String) -> void:
	if seal_rect.size.x < 2.0:
		return
	var accent: Color = palette["accent"]
	var center := seal_rect.get_center()
	var radius := minf(seal_rect.size.x, seal_rect.size.y) * 0.5
	if radius <= 0.8:
		return
	var disc := StyleBoxFlat.new()
	disc.bg_color = Color(palette["frame"]).darkened(0.05)
	disc.border_color = Color(accent.r, accent.g, accent.b, 0.65)
	disc.set_border_width_all(1)
	_radius_style(disc, maxi(1, int(round(4.0 * s))))
	canvas.draw_style_box(disc, seal_rect)
	if kind == "token":
		var profile := UiCardPresentation.token_profile(card, card_content)
		var glyph := str(profile.get("glyph", "T"))
		var font_size := maxi(7, int(round(radius * 1.25)))
		var text_width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := center.y - font.get_height(font_size) * 0.5 + font.get_ascent(font_size)
		canvas.draw_string(
			font,
			Vector2(center.x - text_width * 0.5, baseline),
			glyph,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			accent.lightened(0.25)
		)
		return
	UiEmblem.draw_emblem(canvas, center, radius * 0.62, str(palette.get("faction", "")), accent.lightened(0.2))


func _compact_badge_text(text: String) -> String:
	if mode_name == "zoom":
		return text
	if text.begins_with("ATTACKING P"):
		return "ATK P%s" % text.substr(10)
	var compact_map := {
		"SUMMONING SICK": "SICK",
		"BLOCKING": "BLOCK",
		"CANNOT BLOCK": "NO BLOCK",
		"MUST ATTACK": "MUST ATK",
		"CANNOT BE BLOCKED": "UNBLOCKABLE",
		"MUST BE BLOCKED": "MUST BLOCK",
		"EXILE ON DEATH": "EXILE*",
		"PROCESSED": "PROCESS",
	}
	return str(compact_map.get(text, text))


func draw_pile_face() -> void:
	if rect.size.x < 8.0 or rect.size.y < 12.0:
		return
	var name_font := UiTheme.font_role("heading")
	var pt_font := UiTheme.font_role("mono_semibold")
	if name_font == null:
		return
	if pt_font == null:
		pt_font = name_font
	var s := UiCardLayout.design_scale(rect)
	var kind := _display_kind()
	var palette := UiCardPresentation.card_palette(card, card_def)
	var accent: Color = palette["accent"]
	var frame := StyleBoxFlat.new()
	frame.bg_color = palette["frame"]
	frame.border_color = accent.darkened(0.15)
	frame.set_border_width_all(1)
	_radius_style(frame, maxi(1, int(round(4.0 * s))))
	canvas.draw_style_box(frame, rect)
	var inner := rect.grow(-1.5)
	var art_rect := Rect2(inner.position.x + 1.0, inner.position.y + 1.0, inner.size.x - 2.0, inner.size.y * 0.56)
	UiCardArtPlate.draw_art(canvas, art_rect, palette, card, card_content, kind, s)
	var text_top := art_rect.end.y + 1.0
	canvas.draw_line(
		Vector2(inner.position.x + 1.0, text_top), Vector2(inner.end.x - 1.0, text_top), Color(0.78, 0.6, 0.3, 0.5), 1.0
	)
	var name_text := UiCardPresentation.display_name(card, card_def)
	var max_width := maxf(4.0, inner.size.x - 4.0)
	var name_fitted := _truncate(name_font, name_text, 7, max_width)
	var name_baseline := text_top + 2.0 + name_font.get_ascent(7)
	canvas.draw_string(
		name_font,
		Vector2(inner.position.x + 2.0, name_baseline),
		name_fitted,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		7,
		UiTokensScript.MATERIAL_VELLUM
	)
	var foot_y := name_baseline + 1.0
	if UiCardPresentation.is_unit_like(card) or kind == "token":
		var stats := UiCardPresentation.power_toughness(card)
		var pt_text := str(stats["text"])
		var pt_width := pt_font.get_string_size(pt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
		canvas.draw_string(
			pt_font,
			Vector2(inner.end.x - 2.0 - pt_width, foot_y + pt_font.get_ascent(7)),
			pt_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			7,
			UiCardPresentation.pt_color(card)
		)
	else:
		var kind_text := UiCardPresentation.kind_display(kind).substr(0, 5)
		canvas.draw_string(
			name_font,
			Vector2(inner.position.x + 2.0, foot_y + name_font.get_ascent(7)),
			kind_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			7,
			accent.lightened(0.28)
		)


static func _fit_rules_font_size(
	font: Font, text: String, max_width: float, max_height: float, desired: int, minimum: int
) -> int:
	var candidate := maxi(desired, minimum)
	while candidate > minimum:
		var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, max_width, candidate)
		if measured.y <= max_height:
			return candidate
		candidate -= 1
	return minimum


static func _fit_font_size(font: Font, text: String, desired_size: int, min_size: int, max_width: float) -> int:
	var font_size := desired_size
	while font_size > min_size:
		if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
			break
		font_size -= 1
	return font_size


static func _truncate(font: Font, text: String, font_size: int, max_width: float) -> String:
	if max_width <= 0.0:
		return ""
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
		return text
	var result := text
	while result.length() > 0:
		result = result.substr(0, result.length() - 1)
		if font.get_string_size(result + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
			return result + "..."
	return ""
