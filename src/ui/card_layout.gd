class_name UiCardLayout
extends RefCounted
## Pure 5:7 card face geometry in 500x700 design units (no rules/scene deps).
## Approved structure: 8:7 art aperture, name ribbon, type band, text well, P/T plaque.

const DESIGN_SIZE := Vector2(500.0, 700.0)
const CARD_ASPECT := 5.0 / 7.0
const ART_ASPECT := 8.0 / 7.0

const ART_UNITS := Rect2(16.0, 22.0, 468.0, 409.5)
const ART_LEADER_UNITS := Rect2(10.0, 16.0, 480.0, 420.0)
const ART_DOCTRINE_UNITS := Rect2(26.0, 22.0, 448.0, 392.0)
const ART_TOKEN_UNITS := Rect2(20.0, 20.0, 460.0, 402.5)
const NAME_UNITS := Rect2(24.0, 88.0, 452.0, 58.0)
const NAME_LEADER_UNITS := Rect2(20.0, 368.0, 460.0, 58.0)
const TYPE_BAND_UNITS := Rect2(0.0, 431.5, 500.0, 56.0)
const TEXT_WELL_UNIT_UNITS := Rect2(26.0, 496.0, 448.0, 126.0)
const TEXT_WELL_TALL_UNITS := Rect2(26.0, 496.0, 448.0, 168.0)
const PT_PLAQUE_UNITS := Rect2(348.0, 626.0, 126.0, 58.0)
const STATUS_RAIL_UNITS := Rect2(28.0, 632.0, 304.0, 52.0)
const FOOTER_SEAL_UNITS := Rect2(30.0, 640.0, 44.0, 44.0)

const COST_GENERIC_CENTER := Vector2(54.0, 52.0)
const COST_GENERIC_RADIUS := 28.0
const COST_PIP_RADIUS := 22.0
const COST_EDGE := 26.0
const COST_GAP := 8.0
const MAX_COST_PIPS := 8


static func art_units(kind: String) -> Rect2:
	match kind:
		"leader":
			return ART_LEADER_UNITS
		"doctrine":
			return ART_DOCTRINE_UNITS
		"token":
			return ART_TOKEN_UNITS
		_:
			return ART_UNITS


static func name_units(kind: String) -> Rect2:
	if kind == "leader":
		return NAME_LEADER_UNITS
	return NAME_UNITS


static func text_well_units(unit_like: bool) -> Rect2:
	return TEXT_WELL_UNIT_UNITS if unit_like else TEXT_WELL_TALL_UNITS


static func design_zones(kind: String, unit_like: bool) -> Dictionary:
	return {
		"art": art_units(kind),
		"name": name_units(kind),
		"type_band": TYPE_BAND_UNITS,
		"text_well": text_well_units(unit_like),
		"pt": PT_PLAQUE_UNITS,
		"status_rail": STATUS_RAIL_UNITS,
		"footer_seal": FOOTER_SEAL_UNITS,
	}


static func design_scale(face_rect: Rect2) -> float:
	return minf(face_rect.size.x / DESIGN_SIZE.x, face_rect.size.y / DESIGN_SIZE.y)


static func scaled_rect(face_rect: Rect2, units_rect: Rect2) -> Rect2:
	var scale_x := face_rect.size.x / DESIGN_SIZE.x
	var scale_y := face_rect.size.y / DESIGN_SIZE.y
	return Rect2(
		face_rect.position + Vector2(units_rect.position.x * scale_x, units_rect.position.y * scale_y),
		Vector2(units_rect.size.x * scale_x, units_rect.size.y * scale_y)
	)


static func scaled_point(face_rect: Rect2, units_point: Vector2) -> Vector2:
	return (
		face_rect.position
		+ Vector2(units_point.x * face_rect.size.x / DESIGN_SIZE.x, units_point.y * face_rect.size.y / DESIGN_SIZE.y)
	)


static func scaled_radius(face_rect: Rect2, units_radius: float) -> float:
	return units_radius * design_scale(face_rect)


static func zones_for_face(face_rect: Rect2, kind: String, unit_like: bool) -> Dictionary:
	var units := design_zones(kind, unit_like)
	var out := {}
	for key in units.keys():
		out[key] = scaled_rect(face_rect, units[key])
	return out


## Pure cost rail layout in design units. Generic octagon only when generic > 0;
## faction pips follow in order with 8u gap at y=30..74 (center y=52).
static func cost_rail_units(generic: int, pips: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cursor_x := COST_EDGE
	if generic > 0:
		(
			out
			. append(
				{
					"kind": "generic",
					"center": COST_GENERIC_CENTER,
					"radius": COST_GENERIC_RADIUS,
					"text": str(generic),
				}
			)
		)
		cursor_x += COST_GENERIC_RADIUS * 2.0 + COST_GAP
	var shown := mini(pips.size(), MAX_COST_PIPS)
	for i in range(shown):
		var center := Vector2(cursor_x + COST_PIP_RADIUS + float(i) * (COST_PIP_RADIUS * 2.0 + COST_GAP), 52.0)
		(
			out
			. append(
				{
					"kind": "pip",
					"faction": str(pips[i]),
					"center": center,
					"radius": COST_PIP_RADIUS,
				}
			)
		)
	return out


static func rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b, false)


static func is_vellum_kind(kind: String) -> bool:
	return kind in ["directive", "doctrine"]


## Content cards carry tier_1/tier_2/tier_3; fallbacks are safe for synthetic cards.
static func tier_level(card: Dictionary, definition: Dictionary = {}) -> int:
	var raw: Variant = card.get("tier", null)
	if raw == null and definition is Dictionary:
		raw = definition.get("tier", null)
	var level := 1
	if raw is int or raw is float:
		level = int(raw)
	elif raw is String:
		var text := str(raw).strip_edges().to_lower()
		if text.begins_with("tier_"):
			text = text.substr(5)
		if text.is_valid_int():
			level = int(text)
	return clampi(level, 1, 3)


static func tier_label(card: Dictionary, definition: Dictionary = {}) -> String:
	return "TIER %d" % tier_level(card, definition)
