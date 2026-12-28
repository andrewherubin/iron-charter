class_name UiCardArtPlate
extends RefCounted
## Procedural Black-Plate Charter art aperture and state overlays (no image assets, no rules).

const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")


static func draw_art(
	canvas: CanvasItem,
	art_rect: Rect2,
	palette: Dictionary,
	card: Dictionary,
	card_content: Dictionary,
	kind: String,
	s: float
) -> void:
	if art_rect.size.x <= 1.0 or art_rect.size.y <= 1.0:
		return
	var accent: Color = palette["accent"]
	var profile := UiCardPresentation.token_profile(card, card_content)
	if kind == "token" or (not profile.is_empty() and bool(profile.get("launch_token", false))):
		_draw_token_visual(canvas, art_rect, palette, profile)
		_draw_art_scrim(canvas, art_rect)
		_draw_art_keyline(canvas, art_rect, accent, s)
		return
	var deep: Color = palette["body"]
	var mid: Color = palette["body_light"]
	var arcane: Color = palette["arcane"]
	var base := StyleBoxFlat.new()
	base.bg_color = Color(deep.r, deep.g, deep.b, 1.0).lerp(UiTokensScript.MATERIAL_SOOT, 0.18)
	base.border_color = Color(accent.r, accent.g, accent.b, 0.35)
	base.set_border_width_all(1)
	_radius_style(base, maxi(1, int(round(3.0 * s))))
	canvas.draw_style_box(base, art_rect)
	var horizon := art_rect.position.y + art_rect.size.y * 0.62
	canvas.draw_rect(
		Rect2(
			art_rect.position.x + 1.0, art_rect.position.y + 1.0, art_rect.size.x - 2.0, horizon - art_rect.position.y
		),
		Color(mid.r, mid.g, mid.b, 0.92)
	)
	canvas.draw_rect(
		Rect2(art_rect.position.x + 1.0, horizon, art_rect.size.x - 2.0, art_rect.end.y - horizon - 1.0),
		Color(deep.r * 0.55, deep.g * 0.55, deep.b * 0.55, 1.0)
	)
	var line_color := Color(0.914, 0.871, 0.776, 0.07)
	for i in range(7):
		var y := art_rect.position.y + art_rect.size.y * (0.1 + 0.12 * float(i))
		canvas.draw_line(
			Vector2(art_rect.position.x + 2.0, y),
			Vector2(art_rect.end.x - 2.0, y),
			line_color,
			maxf(1.0, art_rect.size.y * 0.006),
			true
		)
	# Deterministic institutional skyline / plant blocks.
	var blocks := [
		[0.06, 0.12, 0.2],
		[0.17, 0.1, 0.33],
		[0.27, 0.13, 0.17],
		[0.4, 0.08, 0.26],
		[0.49, 0.15, 0.38],
		[0.64, 0.1, 0.22],
		[0.75, 0.14, 0.3],
		[0.88, 0.09, 0.18],
	]
	var skyline_color := Color(0.035, 0.043, 0.058, 0.72)
	for raw_block in blocks:
		var block: Array = raw_block
		var bx := art_rect.position.x + art_rect.size.x * float(block[0])
		var bw := art_rect.size.x * float(block[1])
		var bh := art_rect.size.y * float(block[2])
		canvas.draw_rect(Rect2(bx, horizon - bh, bw, bh), skyline_color)
	# One arcane plate tied to a drawn source (lamp ring + conduit) per picture.
	if s > 0.09:
		var lamp_center := Vector2(
			art_rect.position.x + art_rect.size.x * 0.73, art_rect.position.y + art_rect.size.y * 0.25
		)
		var lamp_r := art_rect.size.x * 0.1
		canvas.draw_arc(
			lamp_center,
			lamp_r,
			0.0,
			TAU,
			20,
			Color(arcane.r, arcane.g, arcane.b, 0.7),
			maxf(1.0, art_rect.size.x * 0.012),
			true
		)
		canvas.draw_circle(lamp_center, maxf(1.0, lamp_r * 0.24), Color(arcane.r, arcane.g, arcane.b, 0.85))
		canvas.draw_line(
			lamp_center + Vector2(0, lamp_r),
			Vector2(lamp_center.x, horizon),
			Color(arcane.r, arcane.g, arcane.b, 0.38),
			maxf(1.0, art_rect.size.x * 0.009),
			true
		)
	var emblem_center := Vector2(
		art_rect.position.x + art_rect.size.x * 0.5, art_rect.position.y + art_rect.size.y * 0.47
	)
	var emblem_radius := minf(art_rect.size.x, art_rect.size.y) * 0.24
	UiEmblem.draw_emblem(
		canvas,
		emblem_center,
		emblem_radius,
		str(palette.get("faction", "")),
		Color(accent.r, accent.g, accent.b, 0.92).lightened(0.15)
	)
	_draw_art_scrim(canvas, art_rect)
	_draw_art_keyline(canvas, art_rect, accent, s)


static func _draw_art_scrim(canvas: CanvasItem, art_rect: Rect2) -> void:
	var art_h := art_rect.size.y
	for i in range(4):
		var t := float(i) / 4.0
		var band_h := art_h * 0.1
		var y := art_rect.position.y + band_h * float(i)
		canvas.draw_rect(
			Rect2(art_rect.position.x + 1.0, y, art_rect.size.x - 2.0, band_h + 1.0),
			Color(0.031, 0.043, 0.063, 0.58 * (1.0 - t * 0.72))
		)
	canvas.draw_rect(
		Rect2(art_rect.position.x + 1.0, art_rect.end.y - art_h * 0.08, art_rect.size.x - 2.0, art_h * 0.08),
		Color(0.031, 0.043, 0.063, 0.4)
	)


static func _draw_art_keyline(canvas: CanvasItem, art_rect: Rect2, accent: Color, s: float) -> void:
	var keyline := StyleBoxFlat.new()
	keyline.bg_color = Color(0, 0, 0, 0)
	keyline.border_color = Color(accent.r, accent.g, accent.b, 0.4)
	keyline.set_border_width_all(1)
	_radius_style(keyline, maxi(1, int(round(2.0 * s))))
	canvas.draw_style_box(keyline, art_rect.grow(-0.5))


static func _draw_token_visual(canvas: CanvasItem, art_rect: Rect2, palette: Dictionary, profile: Dictionary) -> void:
	var accent: Color = palette["accent"]
	var center := art_rect.get_center()
	var min_dim := minf(art_rect.size.x, art_rect.size.y)
	var is_conscript := str(profile.get("id", "")) == "conscript_token"
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.047, 0.055, 0.07, 1)
	_radius_style(bg, maxi(1, int(round(art_rect.size.x * 0.02))))
	canvas.draw_style_box(bg, art_rect)
	var glyph := str(profile.get("glyph", "T"))
	var glyph_font := UiTheme.font_role("heading_bold")
	if glyph_font == null:
		glyph_font = UiTheme.font_role("heading")
	if is_conscript:
		var plate_w := min_dim * 0.78
		var plate_h := min_dim * 0.42
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color(0.24, 0.27, 0.31, 0.98)
		plate.border_color = UiTokensScript.FACTION_MILITARY_SIGNAL_VERMILION
		plate.set_border_width_all(maxi(1, int(round(art_rect.size.x * 0.014))))
		_radius_style(plate, maxi(1, int(round(art_rect.size.x * 0.03))))
		canvas.draw_style_box(plate, Rect2(center - Vector2(plate_w, plate_h) * 0.5, Vector2(plate_w, plate_h)))
		var cap_h := plate_h * 0.24
		canvas.draw_rect(
			Rect2(center.x - plate_w * 0.5, center.y - plate_h * 0.5, plate_w, cap_h),
			UiTokensScript.FACTION_MILITARY_SIGNAL_VERMILION
		)
		var chevron_color := UiTokensScript.MATERIAL_VELLUM
		for i in range(2):
			var y := center.y + plate_h * (0.04 + 0.22 * float(i))
			var half := plate_w * 0.2
			(
				canvas
				. draw_polyline(
					PackedVector2Array(
						[
							Vector2(center.x - half, y + half * 0.4),
							Vector2(center.x, y - half * 0.2),
							Vector2(center.x + half, y + half * 0.4),
						]
					),
					Color(chevron_color.r, chevron_color.g, chevron_color.b, 0.75),
					maxf(1.0, art_rect.size.x * 0.012),
					true
				)
			)
		if glyph_font != null:
			var font_size := maxi(7, int(round(min_dim * 0.24)))
			var text_width := glyph_font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var baseline := (
				center.y - glyph_font.get_height(font_size) * 0.5 + glyph_font.get_ascent(font_size) - plate_h * 0.08
			)
			canvas.draw_string(
				glyph_font,
				Vector2(center.x - text_width * 0.5, baseline),
				glyph,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				font_size,
				UiTokensScript.MATERIAL_SOOT
			)
	else:
		var disc_r := min_dim * 0.32
		canvas.draw_circle(center, disc_r, UiTokensScript.MATERIAL_VELLUM)
		canvas.draw_arc(
			center,
			disc_r,
			0.0,
			TAU,
			28,
			Color(accent.r, accent.g, accent.b, 0.9),
			maxf(1.0, art_rect.size.x * 0.014),
			true
		)
		canvas.draw_arc(
			center, disc_r * 0.78, 0.0, TAU, 24, Color(0.1, 0.085, 0.06, 0.45), maxf(1.0, art_rect.size.x * 0.008), true
		)
		if glyph_font != null:
			var font_size := maxi(7, int(round(min_dim * 0.34)))
			var text_width := glyph_font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var baseline := center.y - glyph_font.get_height(font_size) * 0.5 + glyph_font.get_ascent(font_size)
			canvas.draw_string(
				glyph_font,
				Vector2(center.x - text_width * 0.5, baseline),
				glyph,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				font_size,
				UiTokensScript.SURFACE_INK
			)


static func draw_state_overlays(
	canvas: CanvasItem,
	art_rect: Rect2,
	card: Dictionary,
	badge_context: Dictionary,
	display_kind: String,
	s: float,
	font: Font
) -> void:
	if bool(card.get("committed", false)):
		canvas.draw_rect(
			Rect2(art_rect.position.x + 1.0, art_rect.position.y + 1.0, art_rect.size.x - 2.0, art_rect.size.y - 2.0),
			Color(0.3, 0.32, 0.36, 0.3)
		)
		canvas.draw_rect(
			Rect2(art_rect.position.x + 1.0, art_rect.position.y + 1.0, maxf(2.0, 12.0 * s), art_rect.size.y - 2.0),
			Color(0.55, 0.57, 0.6, 0.8)
		)
	if bool(card.get("summoning_sick", false)):
		canvas.draw_rect(
			Rect2(art_rect.position.x + 1.0, art_rect.position.y + 1.0, art_rect.size.x - 2.0, art_rect.size.y - 2.0),
			Color(0.42, 0.62, 0.82, 0.12)
		)
	if bool(card.get("pinned", false)):
		var pin_color := UiTokensScript.SEMANTIC_PIN
		for i in range(3):
			var t := 0.25 + 0.25 * float(i)
			canvas.draw_line(
				Vector2(
					art_rect.position.x + art_rect.size.x * (t - 0.16), art_rect.position.y + art_rect.size.y * 0.2
				),
				Vector2(
					art_rect.position.x + art_rect.size.x * (t + 0.16), art_rect.position.y + art_rect.size.y * 0.8
				),
				Color(pin_color.r, pin_color.g, pin_color.b, 0.62),
				maxf(1.0, art_rect.size.x * 0.018),
				true
			)
	var damage := int(card.get("damage", 0))
	if damage > 0:
		canvas.draw_line(
			Vector2(art_rect.position.x + art_rect.size.x * 0.62, art_rect.position.y + art_rect.size.y * 0.18),
			Vector2(art_rect.position.x + art_rect.size.x * 0.86, art_rect.position.y + art_rect.size.y * 0.62),
			Color(0.95, 0.3, 0.27, 0.82),
			maxf(1.5, art_rect.size.x * 0.028),
			true
		)
	var used := bool(card.get("activated", false))
	if badge_context is Dictionary and bool(badge_context.get("used", false)):
		used = true
	if used and display_kind == "doctrine":
		canvas.draw_rect(
			Rect2(art_rect.position.x + 1.0, art_rect.position.y + 1.0, art_rect.size.x - 2.0, art_rect.size.y - 2.0),
			Color(0.03, 0.04, 0.05, 0.42)
		)
		var stamp_size := maxi(7, int(round(minf(art_rect.size.x, art_rect.size.y) * 0.22)))
		var stamp_text := "USED"
		var stamp_width := font.get_string_size(stamp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, stamp_size).x
		var stamp_center := art_rect.get_center()
		canvas.draw_set_transform(stamp_center, -0.2, Vector2.ONE)
		canvas.draw_string(
			font,
			Vector2(-stamp_width * 0.5, font.get_ascent(stamp_size) * 0.5),
			stamp_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			stamp_size,
			Color(0.92, 0.85, 0.68, 0.9)
		)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var attack_target := int(badge_context.get("attack_target", -1)) if badge_context is Dictionary else -1
	if attack_target >= 0:
		var tab_h := maxf(2.0, art_rect.size.y * 0.1)
		var tab_w := maxf(3.0, art_rect.size.x * 0.14)
		var tab_top := art_rect.position.y + 1.0
		var tab_center := art_rect.position.x + art_rect.size.x * 0.5
		(
			canvas
			. draw_colored_polygon(
				PackedVector2Array(
					[
						Vector2(tab_center - tab_w * 0.5, tab_top),
						Vector2(tab_center + tab_w * 0.5, tab_top),
						Vector2(tab_center, tab_top + tab_h),
					]
				),
				UiTokensScript.FACTION_MILITARY_SIGNAL_VERMILION
			)
		)
	elif badge_context is Dictionary and bool(badge_context.get("blocking", false)):
		var guard_color := UiTokensScript.SEMANTIC_WARD
		var sh_w := maxf(3.0, art_rect.size.x * 0.14)
		var sh_h := maxf(3.0, art_rect.size.y * 0.1)
		var sh_center := Vector2(art_rect.position.x + art_rect.size.x * 0.5, art_rect.position.y + 1.0)
		(
			canvas
			. draw_colored_polygon(
				PackedVector2Array(
					[
						sh_center + Vector2(-sh_w * 0.5, 0),
						sh_center + Vector2(sh_w * 0.5, 0),
						sh_center + Vector2(sh_w * 0.4, sh_h * 0.7),
						sh_center + Vector2(0, sh_h),
						sh_center + Vector2(-sh_w * 0.4, sh_h * 0.7),
					]
				),
				guard_color
			)
		)


static func _radius_style(style: StyleBoxFlat, radius: int) -> void:
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
