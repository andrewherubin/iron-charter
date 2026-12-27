class_name UiArenaPiles
extends RefCounted
## UI-only rendering helpers for the Arena graveyard/processed/deck/hand pile tiles.

const UiTheme = preload("res://src/ui/theme.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const UiPileStack = preload("res://src/ui/pile_stack.gd")

const NODE_ZONES := {
	"graveyard": "graveyard",
	"processed": "processing_zone",
	"deck": "deck",
	"hand": "hand",
}


static func update_tiles(arena, nodes: Dictionary, zones: Dictionary, is_human: bool) -> void:
	for node_key in NODE_ZONES.keys():
		var key := str(node_key)
		var zone_name := str(NODE_ZONES[key])
		var tile: Dictionary = arena._section_for(nodes, key)
		var count := _zone_count(zones, zone_name)
		var cards := _zone_cards(zones, zone_name)
		var count_text := "Empty" if count <= 0 else ("1 card" if count == 1 else "%d cards" % count)
		var top_text := ""
		var face_up := false
		var accent := Color(0.65, 0.68, 0.75, 1)
		match zone_name:
			"graveyard":
				face_up = count > 0
				top_text = top_card_label(cards) if count > 0 else ""
				accent = Color(0.66, 0.7, 0.78, 1)
			"processing_zone":
				face_up = count > 0
				top_text = top_card_label(cards) if count > 0 else ""
				accent = UiTheme.AMBER
			"deck":
				top_text = "Order hidden" if count > 0 else ""
				accent = Color(0.45, 0.62, 0.85, 1)
			"hand":
				face_up = is_human
				top_text = ("Shown below" if is_human else "Hidden") if count > 0 else ""
				accent = UiTheme.TEAL
		(tile["title"] as Label).text = UiCopy.pile_title(zone_name)
		(tile["title"] as Label).add_theme_color_override("font_color", accent.lightened(0.18))
		(tile["count"] as Label).text = count_text
		(tile["count"] as Label).add_theme_color_override("font_color", UiTheme.TEXT if count > 0 else UiTheme.TEXT_DIM)
		(tile["top"] as Label).text = top_text
		(tile["stack"] as UiPileStack).configure(count, face_up, accent)
		var button := tile["panel"] as Control
		button.tooltip_text = (
			"%s - %s %s. Click to inspect."
			% [UiCopy.pile_title(zone_name), UiCopy.pile_description(zone_name), count_text]
		)


static func reset_tiles(arena, side: Dictionary) -> void:
	for node_key in NODE_ZONES.keys():
		var tile: Dictionary = arena._section_for(side, str(node_key))
		(tile["count"] as Label).text = "0"
		(tile["count"] as Label).add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		(tile["top"] as Label).text = ""
		(tile["stack"] as UiPileStack).configure(0, true, UiTheme.TEXT_DIM)


static func apply_text_scale(arena, nodes: Dictionary, ui_scale: float) -> void:
	for node_key in NODE_ZONES.keys():
		var tile: Dictionary = arena._section_for(nodes, str(node_key))
		(tile["title"] as Label).add_theme_font_size_override("font_size", maxi(8, int(round(8.0 * ui_scale))))
		(tile["count"] as Label).add_theme_font_size_override("font_size", maxi(10, int(round(10.0 * ui_scale))))
		(tile["top"] as Label).add_theme_font_size_override("font_size", maxi(7, int(round(8.0 * ui_scale))))
		(tile["panel"] as Control).custom_minimum_size = Vector2(0, maxf(48.0, 48.0 * ui_scale))


static func top_card_label(cards: Array) -> String:
	if cards.is_empty():
		return ""
	var raw = cards[cards.size() - 1]
	if not (raw is Dictionary):
		return ""
	var card: Dictionary = raw
	return str(card.get("name", card.get("card_id", "")))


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
