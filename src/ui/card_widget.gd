class_name UiCardWidget
extends Control
## Custom-drawn card face for the Arena UI. Reuses the existing project icon for card backs.

signal clicked(instance_id: int)
signal hover_changed(instance_id: int, hovered: bool)
signal dropped_on(instance_id: int, payload: Dictionary)

enum Mode {
	BATTLEFIELD,
	HAND,
	ZOOM,
	MINI,
	COMMAND,
	PILE,
}

const UiTheme = preload("res://src/ui/theme.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiCardDecor = preload("res://src/ui/card_type_decor.gd")
const UiEmblem = preload("res://src/ui/emblem.gd")
const UiDragDropScript = preload("res://src/ui/drag_drop.gd")
const ICON_PATH := "res://assets/icon.png"

var instance_id: int = -1
var card: Dictionary = {}
var card_def: Dictionary = {}
var mode: int = Mode.BATTLEFIELD
var face_down: bool = false
var face_hidden: bool = false
var clickable: bool = true
var selected: bool = false
var playable: bool = false
var drop_enabled: bool = false
var drop_validator: Callable = Callable()
var drag_payload: Dictionary = {}
var ui_scale: float = 1.0
var badge_context: Dictionary = {}
var card_content: Dictionary = {}
var _hovered: bool = false
var _icon: Texture2D = null
var _pressing: bool = false
var _press_position: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _drop_hover_state: String = ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if ResourceLoader.exists(ICON_PATH):
		var loaded = load(ICON_PATH)
		if loaded is Texture2D:
			_icon = loaded
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(queue_redraw)


func configure(
	p_card: Dictionary, p_def: Dictionary, p_instance_id: int, p_mode: int, options: Dictionary = {}
) -> void:
	card = p_card if p_card is Dictionary else {}
	card_def = p_def if p_def is Dictionary else {}
	instance_id = p_instance_id
	mode = p_mode
	face_down = bool(options.get("face_down", false))
	face_hidden = bool(options.get("hidden", false))
	clickable = bool(options.get("clickable", true))
	selected = bool(options.get("selected", false))
	playable = bool(options.get("playable", false))
	drop_enabled = bool(options.get("drop_enabled", false))
	var raw_validator = options.get("drop_validator", Callable())
	drop_validator = raw_validator if raw_validator is Callable else Callable()
	var raw_drag = options.get("drag_payload", {})
	drag_payload = raw_drag if raw_drag is Dictionary else {}
	var raw_context = options.get("badge_context", {})
	badge_context = raw_context if raw_context is Dictionary else {}
	var raw_content = options.get("content", {})
	card_content = raw_content if raw_content is Dictionary else {}
	ui_scale = clampf(float(options.get("scale", 1.0)), 0.6, 2.5)
	_pressing = false
	_dragging = false
	_drop_hover_state = ""
	var base_size := Vector2(74, 98)
	match mode:
		Mode.HAND:
			base_size = Vector2(92, 106)
		Mode.ZOOM:
			base_size = Vector2(330, 462)
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			clickable = false
		Mode.MINI:
			base_size = Vector2(34, 46)
		Mode.COMMAND:
			base_size = Vector2(96, 110)
		Mode.BATTLEFIELD:
			base_size = Vector2(100, 116)
		Mode.PILE:
			base_size = Vector2(40, 48)
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			clickable = false
		_:
			pass
	custom_minimum_size = base_size * ui_scale
	if clickable:
		mouse_default_cursor_shape = (
			Control.CURSOR_DRAG if not drag_payload.is_empty() else Control.CURSOR_POINTING_HAND
		)
	elif mode != Mode.ZOOM:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	tooltip_text = (
		""
		if card.is_empty() or face_hidden or face_down
		else UiCardPresentation.card_tooltip(card, card_def, card_content)
	)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if mode == Mode.ZOOM or face_hidden or face_down:
		return
	if not clickable and not drop_enabled:
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_event.pressed:
			if clickable:
				_pressing = true
				_dragging = false
				_press_position = mouse_event.position
		elif _pressing and not _dragging:
			_pressing = false
			if clickable:
				accept_event()
				clicked.emit(instance_id)
			_dragging = false
		elif _dragging:
			_pressing = false
			_dragging = false
	elif event is InputEventMouseMotion and _pressing and not _dragging and clickable:
		var motion_event: InputEventMouseMotion = event
		if motion_event.position.distance_to(_press_position) >= 6.0 and not drag_payload.is_empty():
			_dragging = true
			_pressing = false
			var preview := _build_drag_preview()
			if preview != null:
				force_drag(drag_payload.duplicate(true), preview)
			accept_event()


func _get_drag_data(_at_position: Vector2) -> Variant:
	if drag_payload.is_empty() or not clickable or mode == Mode.ZOOM or face_hidden or face_down:
		return null
	var preview := _build_drag_preview()
	if preview != null:
		set_drag_preview(preview)
	return drag_payload.duplicate(true)


func _build_drag_preview() -> Control:
	var u := ui_scale
	var wrapper := Control.new()
	wrapper.custom_minimum_size = Vector2(92, 124) * u
	wrapper.size = Vector2(92, 124) * u
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.modulate = Color(1, 1, 1, 0.92)
	var preview_widget = get_script().new()
	(
		preview_widget
		. configure(
			card,
			card_def,
			instance_id,
			Mode.BATTLEFIELD,
			{
				"clickable": false,
				"playable": playable,
				"selected": selected,
				"badge_context": badge_context,
				"scale": u,
			}
		)
	)
	preview_widget.size = Vector2(92, 124) * u
	preview_widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_widget.position = Vector2.ZERO
	wrapper.add_child(preview_widget)
	return wrapper


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not drop_enabled or not UiDragDropScript.is_drag_payload(data):
		_set_drop_hover("")
		return false
	var valid := true
	if drop_validator.is_valid():
		valid = bool(drop_validator.call(instance_id, data))
	_set_drop_hover("valid" if valid else "invalid")
	return true


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not drop_enabled or not UiDragDropScript.is_drag_payload(data):
		return
	_set_drop_hover("")
	dropped_on.emit(instance_id, data as Dictionary)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_pressing = false
		_dragging = false
		_set_drop_hover("")
	elif what == NOTIFICATION_DRAG_BEGIN:
		_pressing = false
		_dragging = true
	elif what == NOTIFICATION_MOUSE_EXIT:
		_set_drop_hover("")


func _set_drop_hover(state: String) -> void:
	if _drop_hover_state == state:
		return
	_drop_hover_state = state
	queue_redraw()


func _on_mouse_entered() -> void:
	if mode == Mode.ZOOM or _hovered:
		return
	_hovered = true
	queue_redraw()
	hover_changed.emit(instance_id, true)


func _on_mouse_exited() -> void:
	if not _hovered:
		return
	_hovered = false
	queue_redraw()
	hover_changed.emit(instance_id, false)


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var rect := _card_rect()
	if rect.size.x < 10.0 or rect.size.y < 14.0:
		return
	if face_hidden or face_down or mode == Mode.MINI:
		_draw_shadow(rect)
		_draw_back(font, rect)
		if selected:
			_draw_outline(rect, UiTheme.GOLD, 2.2)
		if _drop_hover_state != "":
			_draw_drop_outline(rect)
		return
	_draw_shadow(rect)
	if mode == Mode.PILE:
		_draw_pile_face(font, rect)
		return
	_draw_face(font, rect)
	if playable and not selected:
		_draw_playable_glow(rect)
	if selected:
		_draw_outline(rect, UiTheme.GOLD, maxf(2.0, 2.2 * _scale(rect)))
	if _drop_hover_state != "":
		_draw_drop_outline(rect)


func _draw_drop_outline(rect: Rect2) -> void:
	var drop_color := UiTheme.GREEN if _drop_hover_state == "valid" else UiTheme.RED
	var drop_style := UiTheme.panel_style(Color(drop_color.r, drop_color.g, drop_color.b, 0.1), drop_color, 9, 2, 0)
	drop_style.anti_aliasing = true
	draw_style_box(drop_style, rect.grow(4.0))


func _card_rect() -> Rect2:
	var u := ui_scale
	match mode:
		Mode.HAND:
			var card_w := 82.0 * u
			var card_h := 92.0 * u
			var lift := (3.0 if playable else 0.0) * u
			if _hovered:
				lift += 3.0 * u
				card_w += 4.0 * u
				card_h += 2.0 * u
			var bottom := size.y - 2.0 * u
			return Rect2((size.x - card_w) * 0.5, bottom - card_h - lift, card_w, card_h)
		Mode.ZOOM:
			var zoom_pad := 4.0 * u
			return Rect2(zoom_pad, zoom_pad, size.x - zoom_pad * 2.0, size.y - zoom_pad * 2.0)
		Mode.MINI:
			var mini_pad := 2.0 * u
			return Rect2(mini_pad, mini_pad, size.x - mini_pad * 2.0, size.y - mini_pad * 2.0)
		_:
			var board_w := minf(102.0 * u, size.x - 4.0 * u)
			var board_h := minf(122.0 * u, size.y - 4.0 * u)
			if _hovered and clickable:
				board_w = minf(board_w + 4.0 * u, size.x - 2.0 * u)
				board_h = minf(board_h + 5.0 * u, size.y - 2.0 * u)
			var bottom_board := size.y - 1.0 * u
			return Rect2((size.x - board_w) * 0.5, bottom_board - board_h, board_w, board_h)


func _scale(rect: Rect2) -> float:
	return clampf(rect.size.x / 108.0, 0.5, 3.0)


func _draw_shadow(rect: Rect2) -> void:
	var scale := _scale(rect)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.45)
	style.set_corner_radius_all(int(round(8.0 * scale)))
	draw_style_box(style, Rect2(rect.position + Vector2(2.0, 3.5) * scale, rect.size))


func _draw_outline(rect: Rect2, color: Color, width: float) -> void:
	var scale := _scale(rect)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = color
	style.set_border_width_all(maxi(2, int(round(width))))
	style.set_corner_radius_all(int(round(9.0 * scale)))
	style.anti_aliasing = true
	draw_style_box(style, rect.grow(2.5))


func _draw_playable_glow(rect: Rect2) -> void:
	var scale := _scale(rect)
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(0, 0, 0, 0)
	glow.border_color = Color(0.42, 0.95, 0.66, 0.42)
	glow.set_border_width_all(maxi(2, int(round(3.0 * scale))))
	glow.set_corner_radius_all(int(round(10.0 * scale)))
	draw_style_box(glow, rect.grow(4.0))
	var edge := StyleBoxFlat.new()
	edge.bg_color = Color(0, 0, 0, 0)
	edge.border_color = Color(0.72, 1.0, 0.86, 0.9)
	edge.set_border_width_all(1)
	edge.set_corner_radius_all(int(round(8.0 * scale)))
	draw_style_box(edge, rect.grow(1.0))


func _draw_face(font: Font, rect: Rect2) -> void:
	var scale := _scale(rect)
	var palette := UiCardPresentation.card_palette(card, card_def)
	var accent: Color = palette["accent"]
	var border_w := maxi(1, int(round(2.2 * scale)))
	var radius := int(round(7.0 * scale))
	var frame := StyleBoxFlat.new()
	frame.bg_color = palette["frame"]
	frame.border_color = accent.darkened(0.15)
	frame.set_border_width_all(border_w)
	frame.set_corner_radius_all(radius)
	frame.anti_aliasing = true
	draw_style_box(frame, rect)
	var inner := rect.grow(-float(border_w) - 0.5)
	var body := StyleBoxFlat.new()
	body.bg_color = palette["body"]
	body.border_color = Color(accent.r, accent.g, accent.b, 0.35)
	body.set_border_width_all(1)
	body.set_corner_radius_all(maxi(radius - 2, 2))
	draw_style_box(body, inner)
	var pad := maxf(2.0, 3.0 * scale)
	var x := inner.position.x + pad
	var y := inner.position.y + pad
	var w := inner.size.x - pad * 2.0
	var h := inner.size.y - pad * 2.0
	var unit_like := UiCardPresentation.is_unit_like(card)
	var is_zoom := mode == Mode.ZOOM
	var gap := maxf(1.5, 2.0 * scale) if not is_zoom else maxf(3.0, 5.0 * scale)
	var name_h := h * (0.085 if is_zoom else 0.125)
	var art_h := h * (0.20 if is_zoom else 0.22)
	var type_h := h * (0.08 if is_zoom else 0.145)
	var name_rect := Rect2(x, y, w, name_h)
	var cost := UiCardPresentation.cost_parts(card.get("cost", {}))
	_draw_name(font, name_rect, scale)
	var cursor_y := name_rect.end.y + gap * 0.5
	var art_rect := Rect2(x, cursor_y, w, art_h)
	_draw_art(art_rect, palette, scale)
	_draw_cost_cluster(font, art_rect, cost, scale, card.has("cost"))
	cursor_y = art_rect.end.y + gap * 0.5
	var type_rect := Rect2(x, cursor_y, w, type_h)
	UiCardDecor.draw_type_ribbon(self, font, type_rect, _card_kind(), scale, ui_scale, is_zoom)
	cursor_y = type_rect.end.y + gap * 0.4
	var bottom_reserved := 0.0
	if unit_like:
		bottom_reserved = maxf(18.0 * scale, h * (0.13 if is_zoom else 0.17)) + gap * 0.5
	var rules_rect := Rect2(x, cursor_y, w, maxf(6.0, y + h - bottom_reserved - cursor_y))
	if is_zoom:
		_draw_rules(font, rules_rect, scale)
	else:
		UiCardDecor.draw_compact_details(self, font, rules_rect, card, card_def, _card_kind(), scale)
	var pt_width := 0.0
	if unit_like:
		pt_width = _draw_pt_badge(font, inner, pad, scale)
	if mode != Mode.COMMAND:
		_draw_status_badges(font, inner, pad, scale, pt_width if unit_like else 0.0)


func _draw_pile_face(font: Font, rect: Rect2) -> void:
	var palette := UiCardPresentation.card_palette(card, card_def)
	var accent: Color = palette["accent"]
	var frame := StyleBoxFlat.new()
	frame.bg_color = palette["frame"]
	frame.border_color = accent.darkened(0.12)
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(4)
	frame.anti_aliasing = true
	draw_style_box(frame, rect)
	var inner := rect.grow(-1.5)
	var body := StyleBoxFlat.new()
	body.bg_color = palette["body"]
	body.border_color = Color(accent.r, accent.g, accent.b, 0.35)
	body.set_border_width_all(1)
	body.set_corner_radius_all(3)
	draw_style_box(body, inner)
	var pad := 1.5
	var x := inner.position.x + pad
	var y := inner.position.y + pad
	var w := inner.size.x - pad * 2.0
	var h := inner.size.y - pad * 2.0
	var name_h := maxf(8.0, h * 0.22)
	var foot_h := maxf(8.0, h * 0.18)
	var gap := 0.8
	var art_rect := Rect2(x, y + name_h + gap, w, maxf(4.0, h - name_h - foot_h - gap * 2.0))
	_draw_art(art_rect, palette, 0.55)
	var name_band := StyleBoxFlat.new()
	name_band.bg_color = Color(0.03, 0.035, 0.048, 0.92)
	name_band.set_corner_radius_all(2)
	name_band.anti_aliasing = true
	draw_style_box(name_band, Rect2(x, y, w, name_h))
	var cname := UiCardPresentation.display_name(card, card_def)
	var name_size := _fit_font_size(font, cname, 7, 5, w - 2.0)
	var fitted := _truncate(font, cname, name_size, w - 2.0)
	var name_baseline := y + name_h * 0.5 - font.get_height(name_size) * 0.5 + font.get_ascent(name_size)
	draw_string(
		font,
		Vector2(x + 1.0, name_baseline),
		fitted,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		name_size,
		Color(0.96, 0.95, 0.9, 1)
	)
	var foot_y := inner.end.y - pad - foot_h
	if UiCardPresentation.is_unit_like(card):
		var stats := UiCardPresentation.power_toughness(card)
		var pt_text := str(stats["text"])
		var pt_size := 6
		var pt_w := font.get_string_size(pt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt_size).x
		var pt_rect := Rect2(x + w - maxf(pt_w + 3.0, 12.0), foot_y, w, foot_h)
		var pt_style := StyleBoxFlat.new()
		pt_style.bg_color = Color(0.025, 0.032, 0.045, 0.94)
		pt_style.border_color = Color(
			UiCardPresentation.pt_color(card).r,
			UiCardPresentation.pt_color(card).g,
			UiCardPresentation.pt_color(card).b,
			0.65
		)
		pt_style.set_border_width_all(1)
		pt_style.set_corner_radius_all(2)
		draw_style_box(pt_style, pt_rect)
		var pt_baseline := foot_y + foot_h * 0.5 - font.get_height(pt_size) * 0.5 + font.get_ascent(pt_size)
		draw_string(
			font,
			Vector2(pt_rect.position.x + (pt_rect.size.x - pt_w) * 0.5, pt_baseline),
			pt_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			pt_size,
			UiCardPresentation.pt_color(card)
		)
	else:
		var kind_text := UiCardPresentation.kind_display(str(card.get("kind", ""))).substr(0, 6)
		var kind_size := 5
		var kind_fitted := _truncate(font, kind_text, kind_size, w)
		if kind_fitted != "":
			var kind_baseline := foot_y + foot_h * 0.5 - font.get_height(kind_size) * 0.5 + font.get_ascent(kind_size)
			draw_string(
				font,
				Vector2(x, kind_baseline),
				kind_fitted,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				kind_size,
				accent.lightened(0.35)
			)


func _draw_cost_cluster(font: Font, art_rect: Rect2, cost: Dictionary, scale: float, show_badge: bool) -> void:
	if not show_badge:
		return
	var generic := int(cost.get("generic", 0))
	var pips_raw = cost.get("pips", [])
	var pips: Array = pips_raw if pips_raw is Array else []
	var badge_radius := maxf(5.5, 7.2 * scale)
	var pip_radius := badge_radius * 0.72
	var pip_step := pip_radius * 2.0 + 1.5
	var display_pips := mini(pips.size(), 6)
	var badge_center := Vector2(
		art_rect.end.x - badge_radius - 2.0 * scale, art_rect.position.y + badge_radius + 2.0 * scale
	)
	for i in range(display_pips):
		var faction := str(pips[i])
		var pip_center := Vector2(
			badge_center.x - badge_radius - pip_radius - 1.5 - float(i) * pip_step, badge_center.y
		)
		_draw_pip(pip_center, pip_radius, UiPresenter.faction_color(faction), scale)
	_draw_cost_badge(font, badge_center, badge_radius, str(generic), scale)


func _draw_cost_badge(font: Font, center: Vector2, radius: float, text: String, scale: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.085, 0.105, 1)
	style.border_color = UiTheme.AMBER
	style.set_border_width_all(maxi(1, int(round(1.4 * scale))))
	style.set_corner_radius_all(int(round(radius)) + 1)
	style.anti_aliasing = true
	draw_style_box(style, Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0))
	var font_size := maxi(7, int(round(10.0 * scale)))
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := center.y - font.get_height(font_size) * 0.5 + font.get_ascent(font_size)
	draw_string(
		font,
		Vector2(center.x - text_width * 0.5, baseline),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		UiTheme.AMBER_BRIGHT
	)


func _draw_pip(center: Vector2, radius: float, color: Color, scale: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = color.darkened(0.45)
	style.set_border_width_all(maxi(1, int(round(1.1 * scale))))
	style.set_corner_radius_all(int(round(radius)) + 1)
	style.anti_aliasing = true
	draw_style_box(style, Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0))
	draw_circle(center - Vector2(radius, radius) * 0.28, maxf(0.8, radius * 0.28), Color(1, 1, 1, 0.35))


func _draw_name(font: Font, name_rect: Rect2, scale: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.035, 0.048, 0.88)
	style.border_color = Color(1, 1, 1, 0.06)
	style.set_border_width_all(1)
	style.set_corner_radius_all(maxi(2, int(round(3.0 * scale))))
	draw_style_box(style, name_rect)
	var max_width := maxf(8.0, name_rect.size.x - 8.0 * scale)
	var name := UiCardPresentation.display_name(card, card_def)
	var desired_size := maxi(8, int(round(11.5 * scale)))
	if mode == Mode.ZOOM:
		desired_size = maxi(12, int(round(18.0 * ui_scale)))
	var font_size := _fit_font_size(font, name, desired_size, maxf(7, desired_size - 4), max_width)
	var fitted := _truncate(font, name, font_size, max_width)
	var baseline := (
		name_rect.position.y + (name_rect.size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	)
	draw_string(
		font,
		Vector2(name_rect.position.x + 4.0 * scale, baseline),
		fitted,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color(0.96, 0.95, 0.9, 1)
	)


func _draw_art(art_rect: Rect2, palette: Dictionary, scale: float) -> void:
	var accent: Color = palette["accent"]
	var style := StyleBoxFlat.new()
	style.bg_color = palette["body_light"]
	style.border_color = Color(accent.r, accent.g, accent.b, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(maxi(2, int(round(3.0 * scale))))
	draw_style_box(style, art_rect)
	var shade_rect := Rect2(
		art_rect.position.x + 1.0,
		art_rect.position.y + art_rect.size.y * 0.52,
		art_rect.size.x - 2.0,
		art_rect.size.y * 0.48 - 1.0
	)
	var shade := StyleBoxFlat.new()
	var body_color: Color = palette["body"]
	shade.bg_color = Color(body_color.r, body_color.g, body_color.b, 0.72)
	shade.set_corner_radius_all(maxi(1, int(round(2.0 * scale))))
	draw_style_box(shade, shade_rect)
	var emblem_radius := minf(art_rect.size.x, art_rect.size.y) * 0.31
	var profile := UiCardPresentation.token_profile(card, card_content)
	if not profile.is_empty() and bool(profile.get("launch_token", false)):
		_draw_token_visual(art_rect, accent, profile, scale)
		return
	UiEmblem.draw_emblem(self, art_rect.get_center(), emblem_radius, str(palette["faction"]), accent.lightened(0.22))


func _draw_token_visual(art_rect: Rect2, accent: Color, profile: Dictionary, scale: float) -> void:
	var center := art_rect.get_center()
	var radius := minf(art_rect.size.x, art_rect.size.y) * 0.27
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(accent.r, accent.g, accent.b, 0.2)
	ring.border_color = accent.lightened(0.25)
	ring.set_border_width_all(maxi(1, int(round(1.6 * scale))))
	ring.set_corner_radius_all(int(round(radius)))
	ring.anti_aliasing = true
	draw_style_box(ring, Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0))
	if bool(profile.get("launch_token", false)) and str(profile.get("id", "")) == "conscript_token":
		var flag_pen := StyleBoxFlat.new()
		flag_pen.bg_color = Color(0.06, 0.05, 0.05, 0.85)
		flag_pen.border_color = Color(1.0, 0.72, 0.36, 0.9)
		flag_pen.set_border_width_all(1)
		flag_pen.set_corner_radius_all(2)
		draw_style_box(
			flag_pen, Rect2(center + Vector2(-radius * 0.9, radius * 0.55), Vector2(radius * 1.8, radius * 0.55))
		)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var glyph := str(profile.get("glyph", "T"))
		var size := maxi(8, int(round(radius * 0.95)))
		var text_width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var baseline := center.y - font.get_height(size) * 0.5 + font.get_ascent(size)
		draw_string(
			font,
			Vector2(center.x - text_width * 0.5, baseline),
			glyph,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			size,
			accent.lightened(0.35)
		)


func _card_kind() -> String:
	var kind := str(card.get("kind", ""))
	if kind == "" and card_def is Dictionary:
		kind = str(card_def.get("type", ""))
	return kind


func _draw_rules(font: Font, rules_rect: Rect2, scale: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.03, 0.042, 0.55)
	style.border_color = Color(1, 1, 1, 0.05)
	style.set_border_width_all(1)
	style.set_corner_radius_all(maxi(2, int(round(3.0 * scale))))
	draw_style_box(style, rules_rect)
	var rules := UiCardPresentation.rules_text(card, card_def, card_content)
	var flavor := ""
	if rules == "" and card_def is Dictionary and mode == Mode.ZOOM:
		flavor = str(card_def.get("flavor_text", "")).strip_edges()
	if rules == "" and flavor == "":
		return
	if rules_rect.size.y < 16.0:
		return
	var text_color := Color(0.88, 0.9, 0.93, 0.95)
	if rules == "":
		rules = flavor
		text_color = Color(0.68, 0.7, 0.75, 0.78)
	var rules_pad := maxf(2.5, 4.0 * scale)
	var available_width := maxf(1.0, rules_rect.size.x - rules_pad * 2.0)
	var available_height := maxf(1.0, rules_rect.size.y - rules_pad * 2.0)
	var font_size := maxi(7, int(round(8.4 * scale)))
	var minimum_size := maxi(6, int(round(6.5 * scale)))
	if mode == Mode.ZOOM:
		# Zoom cards are much wider than board cards, so scale the rules copy gently
		# and shrink it further for long keyword/ability texts instead of clipping.
		font_size = maxi(8, int(round(11.0 * ui_scale)))
		minimum_size = maxi(7, int(round(7.5 * ui_scale)))
	font_size = fit_rules_font_size(font, rules, available_width, available_height, font_size, minimum_size)
	var line_height := font.get_height(font_size)
	var max_lines := maxi(1, int(floor(available_height / maxf(1.0, line_height))))
	var text_pos := Vector2(
		rules_rect.position.x + rules_pad, rules_rect.position.y + rules_pad + font.get_ascent(font_size)
	)
	draw_multiline_string(
		font, text_pos, rules, HORIZONTAL_ALIGNMENT_LEFT, available_width, font_size, max_lines, text_color
	)


static func fit_rules_font_size(
	font: Font, text: String, max_width: float, max_height: float, desired: int, minimum: int
) -> int:
	var candidate := maxi(desired, minimum)
	while candidate > minimum:
		var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, max_width, candidate)
		if measured.y <= max_height:
			return candidate
		candidate -= 1
	return minimum


func _draw_pt_badge(font: Font, inner: Rect2, pad: float, scale: float) -> float:
	var stats := UiCardPresentation.power_toughness(card)
	var pt_text := str(stats["text"])
	var pt_size := maxi(8, int(round(11.0 * scale)))
	var text_width := font.get_string_size(pt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt_size).x
	var pt_w := maxf(text_width + 9.0 * scale, 24.0 * scale)
	var pt_h := maxf(font.get_height(pt_size) + 3.0 * scale, 16.0 * scale)
	var pt_rect := Rect2(
		inner.position.x + inner.size.x - pad - pt_w, inner.position.y + inner.size.y - pad - pt_h, pt_w, pt_h
	)
	var pt_color := UiCardPresentation.pt_color(card)
	var pt_style := StyleBoxFlat.new()
	pt_style.bg_color = (
		Color(0.2, 0.055, 0.05, 0.96) if bool(stats.get("damaged", false)) else Color(0.03, 0.04, 0.055, 0.94)
	)
	if bool(stats["damaged"]):
		pt_style.border_color = pt_color
	else:
		pt_style.border_color = Color(pt_color.r, pt_color.g, pt_color.b, 0.6)
	pt_style.set_border_width_all(maxi(1, int(round(1.2 * scale))))
	pt_style.set_corner_radius_all(maxi(2, int(round(4.0 * scale))))
	pt_style.anti_aliasing = true
	draw_style_box(pt_style, pt_rect)
	var baseline := pt_rect.position.y + (pt_rect.size.y - font.get_height(pt_size)) * 0.5 + font.get_ascent(pt_size)
	draw_string(
		font,
		Vector2(pt_rect.position.x + (pt_rect.size.x - text_width) * 0.5, baseline),
		pt_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		pt_size,
		pt_color
	)
	return pt_w


func _draw_status_badges(font: Font, inner: Rect2, pad: float, scale: float, pt_width: float) -> void:
	var badges := UiCardPresentation.status_badges(card, badge_context)
	if badges.is_empty():
		return
	var font_size := maxi(6, int(round(6.6 * scale)))
	var text_height := font.get_height(font_size)
	var chip_h := text_height + maxf(1.5, 2.4 * scale)
	var max_width := inner.size.x - pad * 2.0 - (pt_width + 3.0 * scale if pt_width > 0.0 else 0.0)
	var chip_y := inner.position.y + inner.size.y - pad - chip_h
	for badge in badges:
		var badge_text := _compact_badge_text(str(badge.get("text", "")))
		var badge_color: Color = badge.get("color", UiTheme.TEXT)
		var fitted := _truncate(font, badge_text, font_size, maxf(8.0, max_width - 6.0 * scale))
		if fitted == "":
			continue
		var text_width := font.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var chip_w := mini(text_width + 6.0 * scale, max_width)
		var chip_rect := Rect2(inner.position.x + pad, chip_y, chip_w, chip_h)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.025, 0.03, 0.04, 0.9)
		style.border_color = Color(badge_color.r, badge_color.g, badge_color.b, 0.75)
		style.set_border_width_all(1)
		style.set_corner_radius_all(maxi(2, int(round(3.0 * scale))))
		draw_style_box(style, chip_rect)
		var baseline := chip_rect.position.y + (chip_rect.size.y - text_height) * 0.5 + font.get_ascent(font_size)
		draw_string(
			font,
			Vector2(chip_rect.position.x + 3.0 * scale, baseline),
			fitted,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			badge_color
		)
		chip_y -= chip_h + maxf(1.0, 1.6 * scale)
		if chip_y < inner.position.y + pad:
			break


func _compact_badge_text(text: String) -> String:
	var compact := text
	if mode == Mode.ZOOM:
		return compact
	var compact_map := {
		"SUMMONING SICK": "SICK",
		"ATTACKING P1": "ATK P1",
		"BLOCKING": "BLOCK",
		"CANNOT BLOCK": "NO BLOCK",
		"MUST ATTACK": "MUST ATK",
	}
	compact = str(compact_map.get(text, text))
	return compact


func _draw_back(font: Font, rect: Rect2) -> void:
	var scale := _scale(rect)
	var border_w := maxi(2, int(round(2.6 * scale)))
	var radius := int(round(7.0 * scale))
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.06, 0.068, 0.09, 1)
	frame.border_color = Color(0.36, 0.4, 0.48, 1)
	frame.set_border_width_all(border_w)
	frame.set_corner_radius_all(radius)
	frame.anti_aliasing = true
	draw_style_box(frame, rect)
	var inner := rect.grow(-float(border_w) - maxf(1.5, 2.5 * scale))
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0.04, 0.047, 0.064, 1)
	inner_style.border_color = Color(0.95, 0.7, 0.32, 0.5)
	inner_style.set_border_width_all(1)
	inner_style.set_corner_radius_all(maxi(radius - 3, 2))
	draw_style_box(inner_style, inner)
	for i in range(3):
		var offset := (4.0 + 6.0 * float(i)) * scale
		draw_line(
			inner.position + Vector2(offset, 14.0 * scale),
			inner.position + Vector2(14.0 * scale, offset),
			Color(0.95, 0.7, 0.32, 0.16),
			maxf(1.0, 1.2 * scale)
		)
	var icon_size := minf(inner.size.x * 0.64, inner.size.y * 0.52)
	var icon_center := Vector2(inner.position.x + inner.size.x * 0.5, inner.position.y + inner.size.y * 0.42)
	var icon_rect := Rect2(icon_center - Vector2(icon_size, icon_size) * 0.5, Vector2(icon_size, icon_size))
	if _icon != null:
		draw_texture_rect(_icon, icon_rect, false, Color(0.92, 0.95, 1.0, 0.86))
	else:
		UiEmblem.draw_emblem(self, icon_center, icon_size * 0.36, "industry", Color(0.95, 0.7, 0.32, 0.85))
	if mode == Mode.MINI:
		var mini_size := maxi(6, int(round(7.0 * scale)))
		_draw_centered(
			font,
			"SET",
			inner.position.x,
			inner.position.y + inner.size.y * 0.86,
			inner.size.x,
			mini_size,
			Color(0.86, 0.76, 0.55, 0.9)
		)
		return
	var title_size := maxi(7, int(round(8.2 * scale)))
	_draw_centered(
		font,
		"IRON CHARTER",
		inner.position.x,
		inner.position.y + inner.size.y * 0.76,
		inner.size.x,
		title_size,
		Color(0.86, 0.76, 0.55, 0.9)
	)
	var sub_size := maxi(6, int(round(6.6 * scale)))
	_draw_centered(
		font,
		"OPERATION",
		inner.position.x,
		inner.position.y + inner.size.y * 0.86,
		inner.size.x,
		sub_size,
		Color(0.62, 0.66, 0.74, 0.85)
	)


func _draw_centered(
	font: Font, text: String, origin_x: float, baseline_y: float, width: float, size: int, color: Color
) -> void:
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(
		font,
		Vector2(origin_x + (width - text_width) * 0.5, baseline_y),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		size,
		color
	)


func _fit_font_size(font: Font, text: String, desired_size: int, min_size: int, max_width: float) -> int:
	var font_size := desired_size
	while font_size > min_size:
		if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
			break
		font_size -= 1
	return font_size


func _truncate(font: Font, text: String, font_size: int, max_width: float) -> String:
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
