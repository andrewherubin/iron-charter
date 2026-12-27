class_name UiCardPresentation
extends RefCounted
## Pure presentation helpers for custom card widgets (no rules).

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiTheme = preload("res://src/ui/theme.gd")

const FACTION_ORDER: Array[String] = ["industry", "military", "commerce", "government", "underworld"]
const KIND_LABELS := {
	"unit": "UNIT",
	"leader": "LEADER",
	"infrastructure": "INFRASTRUCTURE",
	"directive": "DIRECTIVE",
	"operation": "OPERATION",
	"doctrine": "DOCTRINE",
	"token": "TOKEN",
}
const KIND_COLORS := {
	"unit": Color(0.94, 0.58, 0.38, 1),
	"leader": Color(1.0, 0.68, 0.34, 1),
	"infrastructure": Color(0.45, 0.75, 0.88, 1),
	"directive": Color(0.95, 0.82, 0.42, 1),
	"operation": Color(0.68, 0.56, 0.9, 1),
	"doctrine": Color(0.42, 0.82, 0.72, 1),
	"token": Color(0.66, 0.7, 0.76, 1),
}
const KIND_SUBTITLES := {
	"infrastructure": "STRUCTURE",
	"directive": "ONE-SHOT",
	"operation": "TRAP",
	"doctrine": "PERSISTENT",
}
const KEYWORD_NAMES := {
	"overclock": "Overclock",
	"retrofit": "Retrofit",
	"salvage": "Salvage",
	"formation": "Formation",
	"ambush": "Ambush",
	"barrage": "Barrage",
	"dividend": "Dividend",
	"brokerage": "Brokerage",
	"tariff": "Tariff",
	"levy": "Levy",
	"garrison": "Garrison",
	"fortify": "Fortify",
	"exploit": "Exploit",
	"hit": "Hit",
	"poison": "Poison",
}
const MAX_PIPS_PER_FACTION := 8


static func kind_display(kind: String) -> String:
	if KIND_LABELS.has(kind):
		return str(KIND_LABELS[kind])
	if kind == "":
		return "CARD"
	return kind.to_upper()


static func kind_color(kind: String) -> Color:
	return KIND_COLORS.get(kind, Color(0.72, 0.74, 0.78, 1))


static func kind_subtitle(kind: String) -> String:
	return str(KIND_SUBTITLES.get(kind, ""))


static func keyword_labels(definition: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not (definition is Dictionary):
		return out
	var raw_keywords = (definition as Dictionary).get("keywords", [])
	if not (raw_keywords is Array):
		return out
	for raw_ref in raw_keywords:
		if not (raw_ref is Dictionary):
			continue
		var keyword_id := str((raw_ref as Dictionary).get("id", ""))
		if keyword_id == "":
			continue
		var display := str(KEYWORD_NAMES.get(keyword_id, keyword_id.capitalize()))
		var amount := int((raw_ref as Dictionary).get("amount", 1))
		out.append("%s %d" % [display, amount])
	return out


## Compact hints for special ability source zones (e.g., graveyard triggers).
static func source_zone_hints(card: Dictionary, definition: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	for source in [definition, card]:
		if not (source is Dictionary):
			continue
		var abilities = (source as Dictionary).get("abilities", [])
		if not (abilities is Array):
			continue
		for raw_ability in abilities:
			if not (raw_ability is Dictionary):
				continue
			if str((raw_ability as Dictionary).get("source_zone", "")) == "graveyard":
				if not out.has("Graveyard"):
					out.append("Graveyard")
	return out


static func first_ability_name(card: Dictionary, definition: Dictionary = {}) -> String:
	for source in [definition, card]:
		if not (source is Dictionary):
			continue
		var abilities = (source as Dictionary).get("abilities", [])
		if not (abilities is Array):
			continue
		for raw_ability in abilities:
			if not (raw_ability is Dictionary):
				continue
			var ability_name := str((raw_ability as Dictionary).get("name", "")).strip_edges()
			if ability_name != "":
				return ability_name
	return ""


static func display_name(card: Dictionary, def: Dictionary = {}) -> String:
	var card_name := str(card.get("name", "")).strip_edges()
	if card_name != "":
		return card_name
	var def_name := str(def.get("name", "")).strip_edges() if def is Dictionary else ""
	if def_name != "":
		return def_name
	var card_id := str(card.get("card_id", "")).strip_edges()
	if card_id != "":
		return card_id
	return "#%d" % int(card.get("instance_id", -1))


static func rules_text(card: Dictionary, def: Dictionary = {}) -> String:
	var def_rules := str(def.get("rules_text", "")).strip_edges() if def is Dictionary else ""
	if def_rules != "":
		return def_rules
	var card_rules := str(card.get("rules_text", "")).strip_edges()
	if card_rules != "":
		return card_rules
	var names: Array[String] = []
	for source in [def, card]:
		if not (source is Dictionary):
			continue
		var abilities = (source as Dictionary).get("abilities", [])
		if not (abilities is Array):
			continue
		for ability_raw in abilities:
			if not (ability_raw is Dictionary):
				continue
			var ability_name := str((ability_raw as Dictionary).get("name", "")).strip_edges()
			if ability_name != "" and not names.has(ability_name):
				names.append(ability_name)
		if not names.is_empty():
			break
	return " · ".join(names)


static func type_line(card: Dictionary, def: Dictionary = {}) -> String:
	var kind := str(card.get("kind", ""))
	if bool(card.get("is_token", false)):
		kind = "token"
	if kind == "" and def is Dictionary:
		kind = str(def.get("type", ""))
	var kind_text := kind_display(kind)
	var factions := _factions(card)
	if factions.is_empty() and def is Dictionary:
		factions = _factions(def)
		if factions.is_empty():
			var single := str(def.get("faction", ""))
			if single != "":
				factions = [single]
	if factions.is_empty():
		return kind_text
	var names: Array[String] = []
	for faction in factions:
		names.append(str(faction).capitalize())
	return "%s · %s" % [kind_text, " / ".join(names)]


static func cost_parts(cost) -> Dictionary:
	var out := {"generic": 0, "pips": []}
	if not (cost is Dictionary):
		return out
	var cost_dict: Dictionary = cost
	out["generic"] = maxi(0, int(cost_dict.get("generic", 0)))
	var pips: Array = []
	var raw_pips = cost_dict.get("pips", {})
	if raw_pips is Dictionary:
		var pip_dict: Dictionary = raw_pips
		for faction in FACTION_ORDER:
			var count := clampi(int(pip_dict.get(faction, 0)), 0, MAX_PIPS_PER_FACTION)
			for _i in range(count):
				pips.append(faction)
		var keys: Array = pip_dict.keys()
		keys.sort()
		for key in keys:
			if FACTION_ORDER.has(str(key)):
				continue
			var other_count := clampi(int(pip_dict[key]), 0, MAX_PIPS_PER_FACTION)
			for _i in range(other_count):
				pips.append(str(key))
	out["pips"] = pips
	return out


static func is_unit_like(card: Dictionary) -> bool:
	var kind := str(card.get("kind", ""))
	return kind in ["unit", "leader", "token"]


static func power_toughness(card: Dictionary) -> Dictionary:
	var power := int(card.get("power", 0))
	var toughness := int(card.get("toughness", 0))
	var damage := maxi(0, int(card.get("damage", 0)))
	var remaining := maxi(0, toughness - damage)
	return {
		"power": power,
		"toughness": toughness,
		"remaining_toughness": remaining,
		"damage": damage,
		"text": "%d/%d" % [power, remaining],
		"printed_text": "%d/%d" % [power, toughness],
		"damaged": damage > 0,
		"lethal": toughness > 0 and damage >= toughness,
		"toughness_left": remaining,
	}


static func pt_color(card: Dictionary) -> Color:
	if not is_unit_like(card):
		return UiTheme.TEXT
	var stats := power_toughness(card)
	if bool(stats["lethal"]):
		return Color(1.0, 0.35, 0.32, 1)
	if bool(stats["damaged"]):
		return Color(1.0, 0.62, 0.4, 1)
	var base_power := int(card.get("base_power", stats["power"]))
	var base_toughness := int(card.get("base_toughness", stats["toughness"]))
	if int(stats["power"]) > base_power or int(stats["toughness"]) > base_toughness:
		return UiTheme.GREEN
	if int(stats["power"]) < base_power or int(stats["toughness"]) < base_toughness:
		return UiTheme.AMBER
	return UiTheme.TEXT


static func card_palette(card: Dictionary, def: Dictionary = {}) -> Dictionary:
	var factions := _factions(card)
	if factions.is_empty() and def is Dictionary:
		factions = _factions(def)
		if factions.is_empty():
			var single := str(def.get("faction", ""))
			if single != "":
				factions = [single]
	var faction := str(factions[0]) if not factions.is_empty() else ""
	var accent := UiPresenter.faction_color(faction)
	return {
		"faction": faction,
		"accent": accent,
		"frame": Color(0.075, 0.083, 0.105, 1),
		"frame_border": accent.darkened(0.2),
		"body": accent.darkened(0.84),
		"body_light": accent.darkened(0.64),
		"glow": Color(accent.r, accent.g, accent.b, 0.35),
	}


static func status_badges(card: Dictionary, context: Dictionary = {}) -> Array[Dictionary]:
	var badges: Array[Dictionary] = []
	var kind := str(card.get("kind", ""))
	if kind == "doctrine":
		var used := bool(context.get("used", card.get("activated", false)))
		if used:
			badges.append({"text": "USED", "color": UiTheme.TEXT_MUTED, "kind": "used"})
		else:
			badges.append({"text": "READY", "color": UiTheme.GREEN, "kind": "ready"})
		return badges
	if bool(card.get("committed", false)):
		badges.append({"text": "COMMITTED", "color": Color(0.88, 0.74, 0.55, 1), "kind": "committed"})
	elif bool(card.get("ready", false)):
		badges.append({"text": "READY", "color": UiTheme.GREEN, "kind": "ready"})
	if bool(card.get("summoning_sick", false)):
		badges.append({"text": "SUMMONING SICK", "color": Color(0.55, 0.75, 0.95, 1), "kind": "summoning_sick"})
	if bool(card.get("pinned", false)):
		badges.append({"text": "PINNED", "color": Color(0.85, 0.55, 0.85, 1), "kind": "pinned"})
	if bool(card.get("exile_on_death", false)):
		badges.append({"text": "EXILE ON DEATH", "color": Color(0.78, 0.62, 0.98, 1), "kind": "exile_on_death"})
	var zone := str(card.get("zone", ""))
	if zone == "processing_zone":
		var processed_faction := str(card.get("processed_faction", ""))
		var processed_text := "PROCESSED"
		if processed_faction != "":
			processed_text = "PROCESSED: %s" % processed_faction.capitalize()
		badges.append({"text": processed_text, "color": UiTheme.AMBER, "kind": "processed"})
	elif zone == "exile":
		badges.append({"text": "EXILED", "color": Color(0.78, 0.62, 0.98, 1), "kind": "exiled"})
	if bool(card.get("is_token", false)) or kind == "token":
		badges.append({"text": "TOKEN", "color": Color(0.72, 0.76, 0.82, 1), "kind": "token"})
	var damage := int(card.get("damage", 0))
	if damage > 0:
		badges.append({"text": "DMG %d" % damage, "color": UiTheme.RED, "kind": "damage"})
	var attack_target := int(context.get("attack_target", -1))
	if attack_target >= 0:
		badges.append({"text": "ATTACKING P%d" % attack_target, "color": UiTheme.AMBER_BRIGHT, "kind": "attacking"})
	if bool(context.get("blocking", false)):
		badges.append({"text": "BLOCKING", "color": UiTheme.TEAL, "kind": "blocking"})
	return badges


static func doctrine_card(def: Dictionary, faction: String = "") -> Dictionary:
	var faction_id := faction
	if faction_id == "":
		faction_id = str(def.get("faction", ""))
	var factions: Array = []
	if faction_id != "":
		factions.append(faction_id)
	return {
		"instance_id": -1,
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", "Doctrine")),
		"kind": "doctrine",
		"factions": factions,
		"rules_text": str(def.get("rules_text", "")),
		"face_up": true,
		"zone": "doctrine",
	}


static func summary_line(card: Dictionary, def: Dictionary = {}) -> String:
	var parts: Array[String] = [type_line(card, def)]
	if is_unit_like(card):
		parts.append("P/T %s" % str(power_toughness(card)["text"]))
	var cost_summary := UiPresenter.cost_summary(card.get("cost", {}))
	if cost_summary != "":
		parts.append("Cost %s" % cost_summary)
	return " · ".join(parts)


static func _factions(source: Dictionary) -> Array:
	var raw = source.get("factions", [])
	if raw is Array:
		var out: Array = []
		for entry in raw:
			var fid := str(entry)
			if fid != "":
				out.append(fid)
		return out
	if raw is String and str(raw) != "":
		return [str(raw)]
	return []
