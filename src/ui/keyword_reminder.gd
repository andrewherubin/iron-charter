class_name UiKeywordReminder
extends RefCounted
## RESET-22 keyword reminder/tooltip text helper (no rules).
## Consumes the closed launch keyword registry (data/content/effect-vocabulary.json)
## and compiled keyword definitions from content; never computes engine effects.

const REGISTRY_PATH := "res://data/content/effect-vocabulary.json"
const LAUNCH_KEYWORD_IDS: Array[String] = [
	"muster",
	"assess",
	"warrant",
	"command",
	"vigil",
	"breakthrough",
	"mobilize",
	"assemble",
	"refit",
	"collect",
	"buyout",
	"extort",
	"fallback",
]
const FALLBACK_NAMES := {
	"muster": "Muster",
	"assess": "Assess",
	"warrant": "Warrant",
	"command": "Command",
	"vigil": "Vigil",
	"breakthrough": "Breakthrough",
	"mobilize": "Mobilize",
	"assemble": "Assemble",
	"refit": "Refit",
	"collect": "Collect",
	"buyout": "Buyout",
	"extort": "Extort",
	"fallback": "Fallback",
}
const FALLBACK_REMINDERS := {
	"muster": "When this unit enters from your hand, create {n} 1/1 Citizen tokens.",
	"assess": "Whenever this unit attacks, the defending player gains {n} Debt.",
	"warrant": "Whenever this unit attacks, you may pin target opposing unit with power {n} or less.",
	"command": "When this unit enters from your hand, gain {n} Command.",
	"vigil": "When this unit blocks, the blocked attacker gets -{n} power until end of turn.",
	"breakthrough":
	(
		"When this unit is blocked, up to {n} excess combat damage beyond lethal damage for its blockers is dealt "
		+ "to the defending player."
	),
	"mobilize": "Whenever you process a Unit card, this unit gets +{n}/+0 until end of turn.",
	"assemble": "At the start of your turn, you may exert this unit. If you do, create {n} 1/1 Citizen tokens.",
	"refit":
	(
		"When this unit enters from your hand, you may move up to {n} +1/+1 counters between this unit and one "
		+ "other friendly unit."
	),
	"collect":
	"Whenever this unit attacks, if the defending player has Debt, this unit gets +{n}/+0 until end of turn.",
	"buyout":
	(
		"When this unit enters from your hand, you may sacrifice another friendly unit. If you do, put {n} +1/+1 "
		+ "counters on this unit."
	),
	"extort": "Whenever this unit attacks, gain {n} Leverage.",
	"fallback": "When this unit is destroyed, create {n} 1/1 Citizen tokens.",
}

static var _registry_cache: Dictionary = {}
static var _registry_loaded: bool = false


static func launch_ids() -> Array[String]:
	var out: Array[String] = []
	for keyword_id in LAUNCH_KEYWORD_IDS:
		out.append(keyword_id)
	return out


## Launch keyword definitions from the closed registry, with canonical fallback.
static func load_registry_definitions() -> Dictionary:
	if _registry_loaded:
		return _registry_cache.duplicate(true)
	_registry_loaded = true
	var loaded := _fallback_definitions()
	var parsed: Variant = _read_registry_json()
	if parsed is Dictionary:
		var raw_keywords = (parsed as Dictionary).get("keywords", [])
		if raw_keywords is Array:
			for raw_entry in raw_keywords as Array:
				if not (raw_entry is Dictionary):
					continue
				var entry: Dictionary = raw_entry
				var keyword_id := str(entry.get("id", ""))
				if keyword_id == "" or not FALLBACK_REMINDERS.has(keyword_id):
					continue
				var display := str(entry.get("display_name", entry.get("name", ""))).strip_edges()
				var reminder := _normalize_reminder(str(entry.get("reminder", entry.get("description", ""))))
				var fallback: Dictionary = loaded.get(keyword_id, {})
				if display == "":
					display = str(fallback.get("name", keyword_id.capitalize()))
				if reminder == "":
					reminder = str(fallback.get("reminder", ""))
				var def: Dictionary = fallback.duplicate(true)
				def["name"] = display
				def["reminder"] = reminder
				def["source"] = "registry"
				loaded[keyword_id] = def
	_registry_cache = loaded
	return _registry_cache.duplicate(true)


## Merged launch definitions, applying compiled/content keyword definitions when present.
static func definitions(content: Dictionary = {}) -> Dictionary:
	var out := load_registry_definitions()
	_apply_content_definitions(out, content)
	return out


static func definition(keyword_id: String, content: Dictionary = {}) -> Dictionary:
	var all_defs := definitions(content)
	var raw = all_defs.get(keyword_id, null)
	if raw is Dictionary:
		return raw
	return {
		"id": keyword_id,
		"name": keyword_id.capitalize(),
		"reminder": "",
		"rules_text": "",
		"source": "unknown",
	}


static func reminder_text(keyword_id: String, amount: int = 1, content: Dictionary = {}) -> String:
	var def := definition(keyword_id, content)
	var template := str(def.get("reminder", ""))
	if template == "":
		return ""
	return _substitute_n(template, maxi(1, amount))


static func keyword_line(keyword_id: String, amount: int = 1, content: Dictionary = {}) -> String:
	var def := definition(keyword_id, content)
	var reminder := reminder_text(keyword_id, amount, content)
	if reminder == "":
		return ""
	return "%s %d — %s" % [str(def.get("name", keyword_id.capitalize())), maxi(1, amount), reminder]


static func tooltip(keyword_id: String, amount: int = 1, content: Dictionary = {}) -> String:
	var def := definition(keyword_id, content)
	var reminder := reminder_text(keyword_id, amount, content)
	if reminder == "":
		return str(def.get("name", keyword_id.capitalize()))
	return "%s %d\n%s" % [str(def.get("name", keyword_id.capitalize())), maxi(1, amount), reminder]


## Extracts normalized keyword references from cards/definitions (legacy amount or reset params.n).
static func keyword_refs(source: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (source is Dictionary):
		return out
	var refs: Array[Dictionary] = []
	for key in ["keywords", "keyword_refs"]:
		var raw = (source as Dictionary).get(key, null)
		if raw is Array:
			refs.append_array(_refs_from_array(raw as Array))
	if not refs.is_empty():
		return refs
	var raw_abilities = (source as Dictionary).get("abilities", [])
	if raw_abilities is Array:
		for raw_ability in raw_abilities as Array:
			if not (raw_ability is Dictionary):
				continue
			var ability: Dictionary = raw_ability
			var keyword_id := str(ability.get("keyword_id", ability.get("keyword", "")))
			if keyword_id == "" or not FALLBACK_REMINDERS.has(keyword_id):
				continue
			var amount := 1
			var parsed := _amount_from_mapping(ability)
			if parsed > 0:
				amount = parsed
			var exists := false
			for existing in refs:
				if str(existing.get("id", "")) == keyword_id:
					if amount > int(existing.get("amount", 1)):
						existing["amount"] = amount
					exists = true
					break
			if not exists:
				refs.append({"id": keyword_id, "amount": amount})
	return refs


static func reminders_for(source: Dictionary, content: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_ref in keyword_refs(source):
		var ref: Dictionary = raw_ref
		var keyword_id := str(ref.get("id", ""))
		var amount := maxi(1, int(ref.get("amount", 1)))
		var def := definition(keyword_id, content)
		var reminder := reminder_text(keyword_id, amount, content)
		if reminder == "":
			continue
		(
			out
			. append(
				{
					"id": keyword_id,
					"name": str(def.get("name", keyword_id.capitalize())),
					"amount": amount,
					"label": "%s %d" % [str(def.get("name", keyword_id.capitalize())), amount],
					"reminder": reminder,
					"line": "%s %d — %s" % [str(def.get("name", keyword_id.capitalize())), amount, reminder],
					"tooltip": "%s %d\n%s" % [str(def.get("name", keyword_id.capitalize())), amount, reminder],
				}
			)
		)
	return out


static func reminder_lines(source: Dictionary, content: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	for entry in reminders_for(source, content):
		var line := str((entry as Dictionary).get("line", ""))
		if line != "":
			out.append(line)
	return out


static func all_launch_lines(content: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	for keyword_id in LAUNCH_KEYWORD_IDS:
		var line := keyword_line(keyword_id, 1, content)
		if line != "":
			out.append(line)
	return out


static func _fallback_definitions() -> Dictionary:
	var out: Dictionary = {}
	for keyword_id in LAUNCH_KEYWORD_IDS:
		var display := str(FALLBACK_NAMES.get(keyword_id, keyword_id.capitalize()))
		var reminder := str(FALLBACK_REMINDERS.get(keyword_id, ""))
		out[keyword_id] = {
			"id": keyword_id,
			"name": display,
			"reminder": reminder,
			"rules_text": _substitute_n(reminder, 1),
			"source": "fallback",
		}
	return out


static func _read_registry_json() -> Variant:
	var file := FileAccess.open(REGISTRY_PATH, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	return JSON.parse_string(text)


static func _apply_content_definitions(out: Dictionary, content: Dictionary) -> void:
	if content.is_empty():
		return
	var entries: Array = []
	var raw_list = content.get("keywords", [])
	if raw_list is Array:
		entries.append_array(raw_list as Array)
	var raw_map = content.get("keywords_by_id", {})
	if raw_map is Dictionary:
		for key in (raw_map as Dictionary).keys():
			var value = (raw_map as Dictionary)[key]
			if value is Dictionary:
				entries.append(value)
	for raw_entry in entries:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry
		var keyword_id := str(entry.get("id", ""))
		if keyword_id == "" or not out.has(keyword_id):
			continue
		var current: Dictionary = out[keyword_id]
		var display := str(entry.get("name", entry.get("display_name", ""))).strip_edges()
		if display != "":
			current["name"] = display
		var raw_reminder := str(entry.get("reminder", entry.get("description", entry.get("rules_text", ""))))
		var normalized := _normalize_reminder(raw_reminder)
		if normalized != "":
			current["reminder"] = normalized
		current["source"] = "content"
		out[keyword_id] = current


static func _normalize_reminder(text: String) -> String:
	var cleaned := text.strip_edges()
	if cleaned == "":
		return ""
	if cleaned.contains("{n}"):
		return cleaned
	var regex := RegEx.new()
	if regex.compile("\\bN\\b") == OK:
		return regex.sub(cleaned, "{n}", true)
	if cleaned.contains(" N "):
		return cleaned.replace(" N ", " {n} ")
	return cleaned


static func _substitute_n(template: String, amount: int) -> String:
	return template.replace("{n}", str(amount))


static func _refs_from_array(entries: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_entry in entries:
		if raw_entry is String:
			var text_id := str(raw_entry)
			if text_id != "":
				_append_ref(out, text_id, 1)
		elif raw_entry is Dictionary:
			var entry: Dictionary = raw_entry
			var keyword_id := str(entry.get("id", entry.get("keyword", entry.get("keyword_id", ""))))
			if keyword_id == "":
				continue
			var amount := _amount_from_mapping(entry)
			_append_ref(out, keyword_id, maxi(1, amount))
	return out


static func _append_ref(out: Array[Dictionary], keyword_id: String, amount: int) -> void:
	for existing in out:
		if str(existing.get("id", "")) == keyword_id:
			if amount > int(existing.get("amount", 1)):
				existing["amount"] = amount
			return
	out.append({"id": keyword_id, "amount": amount})


static func _amount_from_mapping(entry: Dictionary) -> int:
	var raw_params = entry.get("params", null)
	if raw_params is Dictionary:
		var params: Dictionary = raw_params
		for key in ["n", "amount", "value"]:
			if params.has(key) and (params[key] is int or params[key] is float):
				return maxi(0, int(params[key]))
	for key2 in ["n", "amount", "value"]:
		if entry.has(key2) and (entry[key2] is int or entry[key2] is float):
			return maxi(0, int(entry[key2]))
	return 1
