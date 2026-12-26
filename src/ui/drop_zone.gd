class_name UiDropZone
extends PanelContainer
## Drop target panel/section wrapper for the Arena UI. Draws a validity outline while
## dragging an Iron Charter card/Doctrine over it and emits the drop to the arena.

signal payload_dropped(zone_id: String, payload: Dictionary)

const UiDragDropScript = preload("res://src/ui/drag_drop.gd")
const UiTheme = preload("res://src/ui/theme.gd")

var zone_id: String = ""
var validator: Callable = Callable()
var _hover_state: String = ""


func configure(p_zone_id: String, p_validator: Callable = Callable()) -> void:
	zone_id = p_zone_id
	validator = p_validator
	mouse_filter = Control.MOUSE_FILTER_STOP


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not UiDragDropScript.is_drag_payload(data):
		_set_hover("")
		return false
	var valid := true
	if validator.is_valid():
		valid = bool(validator.call(zone_id, data))
	_set_hover("valid" if valid else "invalid")
	return true


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not UiDragDropScript.is_drag_payload(data):
		return
	_set_hover("")
	payload_dropped.emit(zone_id, data as Dictionary)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_set_hover("")
	elif what == NOTIFICATION_MOUSE_EXIT:
		_set_hover("")


func _set_hover(state: String) -> void:
	if _hover_state == state:
		return
	_hover_state = state
	queue_redraw()


func _draw() -> void:
	if _hover_state == "":
		return
	var color := UiTheme.GREEN if _hover_state == "valid" else UiTheme.RED
	var style := UiTheme.panel_style(Color(color.r, color.g, color.b, 0.08), color, 8, 2, 0)
	style.anti_aliasing = true
	var rect := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	draw_style_box(style, rect)
