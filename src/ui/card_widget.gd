class_name UiCardWidget
extends Control
## Interactive 5:7 Black-Plate Charter card widget. Interaction/hit/drag state only;
## face/back drawing lives in UiCardFaceRenderer/UiCardArtPlate/UiCardBackRenderer.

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
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiCardLayout = preload("res://src/ui/card_layout.gd")
const UiCardFaceRenderer = preload("res://src/ui/card_face_renderer.gd")
const UiCardBackRenderer = preload("res://src/ui/card_back_renderer.gd")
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


static func base_size_for_mode(p_mode: int) -> Vector2:
	var result := Vector2(92, 129)
	if p_mode == Mode.HAND or p_mode == Mode.COMMAND:
		result = Vector2(86, 120)
	elif p_mode == Mode.ZOOM:
		result = Vector2(400, 560)
	elif p_mode == Mode.MINI:
		result = Vector2(36, 50)
	elif p_mode == Mode.PILE:
		result = Vector2(40, 56)
	return result


static func mode_key(p_mode: int) -> String:
	var key := "battlefield"
	match p_mode:
		Mode.HAND:
			key = "hand"
		Mode.ZOOM:
			key = "zoom"
		Mode.MINI:
			key = "mini"
		Mode.COMMAND:
			key = "command"
		Mode.PILE:
			key = "pile"
		_:
			key = "battlefield"
	return key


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
	custom_minimum_size = base_size_for_mode(mode) * ui_scale
	if mode == Mode.ZOOM:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		clickable = false
	elif mode == Mode.PILE:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		clickable = false
	elif clickable:
		mouse_default_cursor_shape = (
			Control.CURSOR_DRAG if not drag_payload.is_empty() else Control.CURSOR_POINTING_HAND
		)
	else:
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
	var preview_size := base_size_for_mode(Mode.BATTLEFIELD) * u
	var wrapper := Control.new()
	wrapper.custom_minimum_size = preview_size
	wrapper.size = preview_size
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
	preview_widget.size = preview_size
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
	if mode == Mode.ZOOM or mode == Mode.PILE or _hovered:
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
	var rect := _card_rect()
	if rect.size.x < 10.0 or rect.size.y < 14.0:
		return
	var scale := _scale(rect)
	if face_hidden or face_down or mode == Mode.MINI:
		_draw_shadow(rect, scale)
		UiCardBackRenderer.draw(self, rect, mode_key(mode), ui_scale)
		if selected:
			_draw_outline(rect, UiTokensScript.MATERIAL_BRASS_LIGHT, 2.2)
		if _drop_hover_state != "":
			_draw_drop_outline(rect, scale)
		return
	_draw_shadow(rect, scale)
	if mode == Mode.PILE:
		var renderer := UiCardFaceRenderer.new(
			self, rect, card, card_def, card_content, badge_context, mode_key(mode), ui_scale
		)
		renderer.draw_pile_face()
		return
	var face_renderer := UiCardFaceRenderer.new(
		self, rect, card, card_def, card_content, badge_context, mode_key(mode), ui_scale
	)
	face_renderer.draw_face()
	if playable and not selected:
		_draw_playable_rim(rect, scale)
	if selected:
		_draw_outline(rect, UiTokensScript.MATERIAL_EMBER_LIGHT, maxf(2.0, 2.2 * scale))
	if _drop_hover_state != "":
		_draw_drop_outline(rect, scale)


func _draw_drop_outline(rect: Rect2, scale: float) -> void:
	var drop_color := UiTheme.GREEN if _drop_hover_state == "valid" else UiTheme.RED
	var drop_style := UiTheme.panel_style(Color(drop_color.r, drop_color.g, drop_color.b, 0.1), drop_color, 4, 2, 0)
	drop_style.set_corner_radius_all(_radius(scale))
	drop_style.anti_aliasing = true
	draw_style_box(drop_style, rect.grow(maxf(2.0, 4.0 * scale)))


func _card_rect() -> Rect2:
	var u := ui_scale
	var pad := 1.0 * u
	if mode == Mode.ZOOM:
		pad = 2.0 * u
	var avail_w := maxf(0.0, size.x - pad * 2.0)
	var avail_h := maxf(0.0, size.y - pad * 2.0)
	if mode == Mode.ZOOM:
		var z_w := minf(avail_w, avail_h * UiCardLayout.CARD_ASPECT)
		var z_h := z_w / UiCardLayout.CARD_ASPECT
		return Rect2((size.x - z_w) * 0.5, (size.y - z_h) * 0.5, z_w, z_h)
	if mode == Mode.HAND:
		var w := minf(avail_w, avail_h * UiCardLayout.CARD_ASPECT)
		var h := w / UiCardLayout.CARD_ASPECT
		var lift := (4.0 if _hovered else 0.0) * u
		return Rect2((size.x - w) * 0.5, size.y - pad - h - lift, w, h)
	if mode == Mode.MINI or mode == Mode.PILE:
		var s_w := minf(avail_w, avail_h * UiCardLayout.CARD_ASPECT)
		var s_h := s_w / UiCardLayout.CARD_ASPECT
		return Rect2((size.x - s_w) * 0.5, (size.y - s_h) * 0.5, s_w, s_h)
	var card_w := minf(avail_w, avail_h * UiCardLayout.CARD_ASPECT)
	var card_h := card_w / UiCardLayout.CARD_ASPECT
	var hover_lift := (2.0 if _hovered and clickable else 0.0) * u
	return Rect2((size.x - card_w) * 0.5, size.y - pad - card_h - hover_lift, card_w, card_h)


func _scale(rect: Rect2) -> float:
	return clampf(rect.size.x / 108.0, 0.25, 3.6)


func _radius(scale: float) -> int:
	return maxi(2, int(round(7.0 * minf(scale, 1.5))))


func _draw_shadow(rect: Rect2, scale: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.42)
	style.set_corner_radius_all(_radius(scale))
	style.anti_aliasing = true
	draw_style_box(style, Rect2(rect.position + Vector2(1.5, 2.5) * maxf(scale, 0.5), rect.size))


func _draw_outline(rect: Rect2, color: Color, width: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = color
	style.set_border_width_all(maxi(2, int(round(width))))
	style.set_corner_radius_all(_radius(_scale(rect)))
	style.anti_aliasing = true
	draw_style_box(style, rect.grow(1.5))


func _draw_playable_rim(rect: Rect2, scale: float) -> void:
	var rim := StyleBoxFlat.new()
	rim.bg_color = Color(0, 0, 0, 0)
	rim.border_color = Color(0.4, 0.73, 0.55, 0.85)
	rim.set_border_width_all(maxi(2, int(round(2.2 * maxf(scale, 0.5)))))
	rim.set_corner_radius_all(_radius(scale) + 1)
	rim.anti_aliasing = true
	draw_style_box(rim, rect.grow(2.0))
	var marker_center := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y - 1.0)
	var marker_r := maxf(2.2, 3.5 * maxf(scale, 0.5))
	draw_colored_polygon(
		PackedVector2Array(
			[
				marker_center + Vector2(0, -marker_r),
				marker_center + Vector2(marker_r, 0),
				marker_center + Vector2(0, marker_r),
				marker_center + Vector2(-marker_r, 0),
			]
		),
		UiTokensScript.SEMANTIC_READY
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
