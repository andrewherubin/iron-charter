class_name UiArenaPiles
extends RefCounted
## UI-only rendering helpers for the Arena graveyard/exile/processed/deck/hand pile tiles.

const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const UiPileStack = preload("res://src/ui/pile_stack.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")

const NODE_ZONES := {
	"graveyard": "graveyard",
	"exile": "exile",
	"processed": "processing_zone",
	"deck": "deck",
	"hand": "hand",
}
const FACE_UP_PILE_ZONES: Array[String] = ["graveyard", "exile", "processing_zone"]


static func update_tiles(arena, nodes: Dictionary, zones: Dictionary, is_human: bool, content: Dictionary) -> void:
	var ui_scale: float = arena._ui_scale
	for node_key in NODE_ZONES.keys():
		var key := str(node_key)
		var zone_name := str(NODE_ZONES[key])
		var tile: Dictionary = arena._section_for(nodes, key)
		var count := _zone_count(zones, zone_name)
		var cards := _zone_cards(zones, zone_name)
		var count_text := "Empty" if count <= 0 else ("1 card" if count == 1 else "%d cards" % count)
		var top_text := ""
		var top_name := ""
		var face_up := false
		var accent := _zone_accent(zone_name)
		if zone_name in FACE_UP_PILE_ZONES:
			top_name = top_card_label(cards) if count > 0 else ""
			face_up = count > 0
		elif zone_name == "deck":
			top_text = "Order hidden" if count > 0 else ""
		elif zone_name == "hand":
			face_up = is_human
			top_text = ("Shown below" if is_human else "Hidden") if count > 0 else ""
		(tile["title"] as Label).text = UiCopy.pile_short_title(zone_name)
		(tile["title"] as Label).add_theme_color_override("font_color", accent.lightened(0.18))
		(tile["count"] as Label).text = count_text
		(tile["count"] as Label).add_theme_color_override("font_color", UiTheme.TEXT if count > 0 else UiTheme.TEXT_DIM)
		(tile["top"] as Label).text = top_text
		if zone_name in FACE_UP_PILE_ZONES:
			_build_card_preview(tile, cards, accent, ui_scale, content)
		else:
			_build_back_preview(tile, count, face_up, accent, ui_scale)
		var tooltip := "%s - %s %s." % [UiCopy.pile_title(zone_name), UiCopy.pile_description(zone_name), count_text]
		if top_name != "":
			tooltip += " Top card: %s." % top_name
		tooltip += " Click to inspect."
		(tile["panel"] as Control).tooltip_text = tooltip


static func reset_tiles(arena, side: Dictionary) -> void:
	var ui_scale: float = arena._ui_scale
	for node_key in NODE_ZONES.keys():
		var tile: Dictionary = arena._section_for(side, str(node_key))
		var zone_name := str(NODE_ZONES[str(node_key)])
		(tile["count"] as Label).text = "0"
		(tile["count"] as Label).add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		(tile["top"] as Label).text = ""
		_build_empty_preview(tile, _zone_accent(zone_name), ui_scale)


static func apply_text_scale(arena, nodes: Dictionary, ui_scale: float) -> void:
	for node_key in NODE_ZONES.keys():
		var tile: Dictionary = arena._section_for(nodes, str(node_key))
		(tile["title"] as Label).add_theme_font_size_override("font_size", maxi(8, int(round(9.0 * ui_scale))))
		(tile["count"] as Label).add_theme_font_size_override("font_size", maxi(9, int(round(10.0 * ui_scale))))
		(tile["top"] as Label).add_theme_font_size_override("font_size", maxi(7, int(round(8.0 * ui_scale))))
		(tile["panel"] as Control).custom_minimum_size = Vector2(0, maxf(42.0, 42.0 * ui_scale))
		(tile["preview"] as Control).custom_minimum_size = Vector2(30.0, 42.0) * ui_scale


static func top_card_label(cards: Array) -> String:
	if cards.is_empty():
		return ""
	var raw = cards[cards.size() - 1]
	if not (raw is Dictionary):
		return ""
	var card: Dictionary = raw
	return str(card.get("name", card.get("card_id", "")))


static func _zone_accent(zone_name: String) -> Color:
	match zone_name:
		"graveyard":
			return UiTokensScript.MATERIAL_STEEL
		"exile":
			return UiTokensScript.FACTION_UNDERWORLD_ARCANE
		"processing_zone":
			return UiTokensScript.MATERIAL_BRASS_LIGHT
		"deck":
			return UiTokensScript.FACTION_GOVERNMENT_LIGHT
		"hand":
			return UiTokensScript.SEMANTIC_WARD
	return UiTheme.TEXT_MUTED


static func _build_card_preview(
	tile: Dictionary, cards: Array, accent: Color, ui_scale: float, content: Dictionary
) -> void:
	var preview: Control = tile["preview"]
	_clear_preview(preview)
	if cards.is_empty():
		_add_stack(preview, 0, true, accent, ui_scale)
		return
	var start := maxi(0, cards.size() - 2)
	var shown: Array = []
	for i in range(start, cards.size()):
		if cards[i] is Dictionary:
			shown.append(cards[i])
	if shown.is_empty():
		_add_stack(preview, 0, true, accent, ui_scale)
		return
	var card_scale := ui_scale * 0.75
	for i in range(shown.size()):
		var card: Dictionary = shown[i]
		var widget := UiCardWidget.new()
		widget.configure(
			card, _card_def(card, content), -1, UiCardWidget.Mode.PILE, {"clickable": false, "scale": card_scale}
		)
		widget.position = Vector2((0.5 + float(i) * 4.0) * ui_scale, 0.0)
		widget.size = widget.custom_minimum_size
		widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.add_child(widget)


static func _build_back_preview(tile: Dictionary, count: int, face_up: bool, accent: Color, ui_scale: float) -> void:
	var preview: Control = tile["preview"]
	_clear_preview(preview)
	_add_stack(preview, count, face_up, accent, ui_scale)


static func _build_empty_preview(tile: Dictionary, accent: Color, ui_scale: float) -> void:
	var preview: Control = tile["preview"]
	_clear_preview(preview)
	_add_stack(preview, 0, true, accent, ui_scale)


static func _add_stack(preview: Control, count: int, face_up: bool, accent: Color, ui_scale: float) -> void:
	var stack := UiPileStack.new()
	stack.configure(count, face_up, accent)
	stack.position = Vector2(1.0 * ui_scale, 3.0 * ui_scale)
	stack.size = Vector2(28.0 * ui_scale, 36.0 * ui_scale)
	preview.add_child(stack)


static func _clear_preview(preview: Control) -> void:
	for child in preview.get_children():
		preview.remove_child(child)
		child.queue_free()


static func _card_def(card: Dictionary, content: Dictionary) -> Dictionary:
	var card_id := str(card.get("card_id", ""))
	if card_id == "":
		return {}
	var map_key := "leaders_by_id" if str(card.get("kind", "")) == "leader" else "cards_by_id"
	var raw_map = content.get(map_key, {})
	if raw_map is Dictionary:
		var raw_def = (raw_map as Dictionary).get(card_id, null)
		if raw_def is Dictionary:
			return raw_def
	return {}


static func _zone_cards(zones: Dictionary, zone_name: String) -> Array:
	var raw_zone = zones.get(zone_name, {})
	if raw_zone is Dictionary:
		var raw_cards = (raw_zone as Dictionary).get("cards", [])
		return raw_cards if raw_cards is Array else []
	if raw_zone is Array:
		return raw_zone
	return []


static func _zone_count(zones: Dictionary, zone_name: String) -> int:
	var raw_zone = zones.get(zone_name, {})
	if raw_zone is Dictionary:
		if (raw_zone as Dictionary).has("count"):
			return int((raw_zone as Dictionary).get("count", 0))
		var cards := _zone_cards(zones, zone_name)
		return cards.size()
	if raw_zone is Array:
		return (raw_zone as Array).size()
	return 0
