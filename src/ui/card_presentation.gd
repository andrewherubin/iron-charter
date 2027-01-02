class_name UiCardPresentation
extends RefCounted
## Pure presentation helpers for custom card widgets (no rules).

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiKeywordReminder = preload("res://src/ui/keyword_reminder.gd")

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
	"muster": "Muster",
	"assess": "Assess",
	"warrant": "Warrant",
	"command": "Command",
	"trample": "Trample",
	"vigilance": "Vigilance",
	"haste": "Haste",
	"mobilize": "Mobilize",
	"assemble": "Assemble",
	"collect": "Collect",
	"buyout": "Buyout",
	"extort": "Extort",
	"fallback": "Fallback",
}
const MAX_PIPS_PER_FACTION := 8
const TOKEN_PROFILES := {
	"citizen_token":
	{
		"name": "Citizen",
		"glyph": "C",
		"accent": Color(0.78, 0.74, 0.64, 1),
		"flags": [],
		"short_rule": "1/1 vanilla Citizen token.",
		"rules_text":
		(
			"Citizen token — 1/1 vanilla neutral Unit token. Enters ready with summoning sickness; "
			+ "tokens never trigger enter-from-hand effects."
		),
	},
	"conscript_token":
	{
		"name": "Conscript",
		"glyph": "K",
		"accent": Color(0.95, 0.55, 0.38, 1),
		"flags": ["cannot_block", "must_attack"],
		"short_rule": "Cannot block. Must attack if able.",
		"rules_text": "Conscript token — 1/1 neutral Unit token. Cannot block. Must attack if able.",
	},
}
const FLAG_LABELS := {
	"cannot_block": "Cannot block",
	"must_attack": "Must attack",
	"cannot_be_blocked": "Cannot be blocked",
	"must_be_blocked": "Must be blocked",
	"haste": "Haste",
	"vigilance": "Vigilance",
}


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
		var display := str(
			KEYWORD_NAMES.get(keyword_id, UiKeywordReminder.definition(keyword_id).get("name", keyword_id.capitalize()))
		)
		var amount := int((raw_ref as Dictionary).get("amount", 1))
		var raw_params = (raw_ref as Dictionary).get("params", null)
		if raw_params is Dictionary and (raw_params as Dictionary).has("n"):
			amount = int((raw_params as Dictionary).get("n", amount))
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


static func rules_text(card: Dictionary, def: Dictionary = {}, content: Dictionary = {}) -> String:
	var def_rules := str(def.get("rules_text", "")).strip_edges() if def is Dictionary else ""
	if def_rules != "":
		return def_rules
	var card_rules := str(card.get("rules_text", "")).strip_edges()
	if card_rules != "":
		return card_rules
	var reminder_lines := _keyword_reminder_lines(card, def, content)
	if not reminder_lines.is_empty():
		return "\n".join(reminder_lines)
	var profile := token_profile(card, content)
	if not profile.is_empty() and bool(profile.get("launch_token", false)):
		return str(profile.get("short_rule", ""))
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


static func _faction_shade(faction: String, shade: String, fallback: Color) -> Color:
	if not UiTokensScript.FACTION_COLOR_TABLE.has(faction):
		return fallback
	return UiTokensScript.faction_color(faction, shade)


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
	var profile := token_profile(card, {})
	if not profile.is_empty() and bool(profile.get("launch_token", false)):
		var raw_accent = profile.get("accent", accent)
		if raw_accent is Color:
			accent = raw_accent
	var deep := _faction_shade(faction, "deep", UiTokensScript.SURFACE_INKWELL)
	var mid := _faction_shade(faction, "mid", UiTokensScript.MATERIAL_IRON)
	var arcane := _faction_shade(faction, "arcane", UiTokensScript.MATERIAL_BRASS_LIGHT)
	return {
		"faction": faction,
		"accent": accent,
		"frame": UiTokensScript.MATERIAL_GRAPHITE,
		"frame_border": accent.darkened(0.25),
		"body": deep,
		"body_light": deep.lerp(mid, 0.55),
		"deep": deep,
		"mid": mid,
		"arcane": arcane,
		"glow": Color(accent.r, accent.g, accent.b, 0.35),
	}


static func _doctrine_has_activated_ability(source: Dictionary) -> bool:
	if source.is_empty():
		return false
	var raw_abilities = source.get("abilities", null)
	if raw_abilities is Array and not (raw_abilities as Array).is_empty():
		for raw_ability in raw_abilities as Array:
			if raw_ability is Dictionary and str((raw_ability as Dictionary).get("kind", "")) == "activated":
				return true
		return false
	if source.has("has_activated_ability"):
		return bool(source.get("has_activated_ability", false))
	var raw_activated = source.get("activated_ability", null)
	if raw_activated is Dictionary and not (raw_activated as Dictionary).is_empty():
		return true
	# Legacy/synthetic Doctrine definitions without structured abilities retain
	# the historical activated default.
	return source.has("activated_ability") or source.has("effects") or not source.has("kind")


static func status_badges(card: Dictionary, context: Dictionary = {}) -> Array[Dictionary]:
	var badges: Array[Dictionary] = []
	var kind := str(card.get("kind", ""))
	if kind == "doctrine":
		var passive := bool(context.get("passive", false))
		if not context.has("passive"):
			if card.has("has_activated_ability"):
				passive = not bool(card.get("has_activated_ability", true))
			elif card.get("abilities", null) is Array and not (card.get("abilities", []) as Array).is_empty():
				passive = not _doctrine_has_activated_ability(card)
		if passive:
			badges.append({"text": "PASSIVE", "color": Color(0.42, 0.82, 0.72, 1), "kind": "passive"})
			return badges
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
	if _is_pinned(card):
		(
			badges
			. append(
				{
					"text": "PINNED",
					"color": Color(0.85, 0.55, 0.85, 1),
					"kind": "pinned",
					"tooltip":
					(
						"Pinned: cannot attack or block; can still be targeted and use abilities; "
						+ "clears at your next Start."
					),
				}
			)
		)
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
	for raw_flag in _capability_flags(card):
		var flag := str(raw_flag)
		var flag_def := CapabilityRules.definition(flag)
		var label := str(flag_def.get("badge", flag.replace("_", " ").to_upper()))
		var tooltip := str(flag_def.get("tooltip", ""))
		var raw_color = flag_def.get("color", null)
		var badge_color: Color = UiTheme.AMBER
		if raw_color is Array and (raw_color as Array).size() >= 3:
			badge_color = Color(
				float((raw_color as Array)[0]),
				float((raw_color as Array)[1]),
				float((raw_color as Array)[2]),
				float((raw_color as Array)[3]) if (raw_color as Array).size() > 3 else 1.0
			)
		var badge := {"text": label, "color": badge_color, "kind": flag}
		if tooltip != "":
			badge["tooltip"] = tooltip
		badges.append(badge)
	for raw_counter in card_counters(card):
		var counter: Dictionary = raw_counter
		(
			badges
			. append(
				{
					"text": str(counter.get("text", "")),
					"color": str(counter.get("id", "")) == "+1/+1" and UiTheme.GREEN or UiTheme.AMBER,
					"kind": "counter",
					"counter_id": str(counter.get("id", "")),
					"amount": int(counter.get("amount", 0)),
					"tooltip": str(counter.get("tooltip", "")),
				}
			)
		)
	var damage := int(card.get("damage", 0))
	if damage > 0:
		badges.append({"text": "DMG %d" % damage, "color": UiTheme.RED, "kind": "damage"})
	var attack_target := int(context.get("attack_target", -1))
	if attack_target >= 0:
		badges.append({"text": "ATTACKING P%d" % attack_target, "color": UiTheme.AMBER_BRIGHT, "kind": "attacking"})
	if bool(context.get("blocking", false)):
		badges.append({"text": "BLOCKING", "color": UiTheme.TEAL, "kind": "blocking"})
	return badges


## Projected card counters (e.g. +1/+1) from PlayerView/DerivedState fields.
static func card_counters(card: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw_counters = card.get("counters", null)
	if not (raw_counters is Dictionary):
		return out
	var counters: Dictionary = raw_counters
	var keys: Array = counters.keys()
	keys.sort()
	for raw_key in keys:
		var counter_id := str(raw_key)
		var amount := int(counters[raw_key])
		if amount <= 0:
			continue
		var tooltip := "Counter on this card; removed when it leaves the battlefield."
		if counter_id == "+1/+1":
			tooltip = (
				"Each +1/+1 counter gives +1 power and +1 toughness; counters are removed when the card "
				+ "leaves the battlefield."
			)
		(
			out
			. append(
				{
					"id": counter_id,
					"amount": amount,
					"text": "%s x%d" % [counter_id, amount],
					"label": "%s x%d" % [counter_id, amount],
					"tooltip": tooltip,
				}
			)
		)
	return out


## Token profile visuals/flags from projected card fields or content token definitions.
static func token_profile(card: Dictionary, content: Dictionary = {}) -> Dictionary:
	if card.is_empty():
		return {}
	var card_id := str(card.get("card_id", ""))
	var is_token := bool(card.get("is_token", false)) or str(card.get("kind", "")) == "token"
	if not is_token and not card_id.ends_with("_token"):
		return {}
	var raw_def = null
	if content is Dictionary:
		var tokens_by_id = content.get("tokens_by_id", {})
		if tokens_by_id is Dictionary and card_id != "":
			raw_def = (tokens_by_id as Dictionary).get(card_id, null)
	var def: Dictionary = raw_def if raw_def is Dictionary else {}
	var launch := TOKEN_PROFILES.has(card_id)
	var static_profile: Dictionary = TOKEN_PROFILES.get(card_id, {})
	var name := str(card.get("name", def.get("name", static_profile.get("name", card_id))))
	if name == "":
		name = "Token"
	var glyph := str(static_profile.get("glyph", name.substr(0, 1).to_upper() if name != "" else "T"))
	var accent := _token_accent(card, static_profile, launch)
	var raw_flags: Variant = null
	if card.has("capability_flags") and card.get("capability_flags") is Array:
		raw_flags = card.get("capability_flags")
	elif def.has("capability_flags") and def.get("capability_flags") is Array:
		raw_flags = def.get("capability_flags")
	elif static_profile.has("flags"):
		raw_flags = static_profile.get("flags")
	var flags: Array[String] = []
	var flag_labels: Array[String] = []
	var flag_badges: Array[String] = []
	if raw_flags is Array:
		for raw_flag in raw_flags as Array:
			var flag := str(raw_flag)
			if flag == "":
				continue
			flags.append(flag)
			var flag_def := CapabilityRules.definition(flag)
			flag_labels.append(str(FLAG_LABELS.get(flag, flag_def.get("label", flag.replace("_", " ").capitalize()))))
			flag_badges.append(str(flag_def.get("badge", flag.replace("_", " ").to_upper())))
	var rules := str(def.get("rules_text", card.get("rules_text", static_profile.get("rules_text", "")))).strip_edges()
	if rules == "" and static_profile.has("rules_text"):
		rules = str(static_profile.get("rules_text", ""))
	var short_rule := str(static_profile.get("short_rule", ""))
	if short_rule == "":
		short_rule = rules if rules != "" else "Token permanent (ceases to exist when it leaves the battlefield)."
	var tooltip := "%s token — %s" % [name, short_rule]
	for flag in flags:
		var flag_def := CapabilityRules.definition(flag)
		if not flag_def.is_empty():
			tooltip += " " + str(flag_def.get("tooltip", ""))
	if not launch:
		tooltip = "%s token. %s" % [name, short_rule]
	return {
		"is_token": true,
		"known": true,
		"launch_token": launch,
		"id": card_id,
		"name": name,
		"display_name": name,
		"glyph": glyph,
		"accent": accent if accent is Color else Color(0.66, 0.7, 0.76, 1),
		"flags": flags,
		"flag_labels": flag_labels,
		"flag_badges": flag_badges,
		"rules_text": rules,
		"short_rule": short_rule,
		"tooltip": tooltip,
	}


## Readable hover/detail tooltip combining token, flag, counter, and keyword reminder text.
static func card_tooltip(card: Dictionary, def: Dictionary = {}, content: Dictionary = {}) -> String:
	var lines: Array[String] = []
	var name := display_name(card, def)
	if name != "":
		lines.append(name)
	var type_text := type_line(card, def)
	if type_text != "":
		lines.append(type_text)
	if is_unit_like(card):
		lines.append("P/T %s" % str(power_toughness(card).get("text", "")))
	var profile := token_profile(card, content)
	if not profile.is_empty():
		lines.append(str(profile.get("tooltip", "")))
		for raw_flag in profile.get("flag_labels", []):
			lines.append("Flag: %s" % str(raw_flag))
	for raw_counter in card_counters(card):
		lines.append("Counter: %s" % str((raw_counter as Dictionary).get("text", "")))
	if _is_pinned(card):
		lines.append(
			"Pinned: cannot attack or block; can still be targeted and use abilities; " + "clears at your next Start."
		)
	var reminder_lines := _keyword_reminder_lines(card, def, content)
	for raw_line in reminder_lines:
		lines.append(str(raw_line))
	var rules := rules_text(card, def, content)
	if rules != "" and not reminder_lines.has(rules):
		lines.append(rules)
	return "\n".join(lines)


static func _token_accent(card: Dictionary, static_profile: Dictionary, launch: bool) -> Color:
	if static_profile.has("accent"):
		var raw_accent = static_profile.get("accent")
		if raw_accent is Color:
			return raw_accent
	var factions = card.get("factions", [])
	if factions is Array and not (factions as Array).is_empty():
		return UiPresenter.faction_color(str((factions as Array)[0]))
	if launch:
		return Color(0.78, 0.74, 0.64, 1)
	return Color(0.66, 0.7, 0.76, 1)


static func _is_pinned(card: Dictionary) -> bool:
	if bool(card.get("pinned", false)):
		return true
	var raw_statuses = card.get("statuses", null)
	if raw_statuses is Dictionary:
		return bool((raw_statuses as Dictionary).get("pinned", false))
	return false


static func _capability_flags(card: Dictionary) -> Array:
	return CapabilityRules.flags(card)


static func _keyword_reminder_lines(card: Dictionary, def: Dictionary, content: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	for source in [def, card]:
		if not (source is Dictionary):
			continue
		for raw_entry in UiKeywordReminder.reminders_for(source as Dictionary, content):
			var entry: Dictionary = raw_entry
			var key := "%s:%d" % [str(entry.get("id", "")), int(entry.get("amount", 1))]
			if seen.has(key):
				continue
			seen[key] = true
			var line := str(entry.get("line", ""))
			if line != "":
				out.append(line)
	return out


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
		"abilities": (def.get("abilities", []) as Array).duplicate(true) if def.get("abilities", []) is Array else [],
		"has_activated_ability": _doctrine_has_activated_ability(def),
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
