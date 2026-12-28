class_name ContentRuntime
extends RefCounted
## Adapter from schema v1 (legacy) and schema v2 definitions to engine runtime configs.
## Schema v2 uses one uniform AbilitySpec array for every definition (cards, Leaders,
## Doctrines, tokens, keywords) with named selectors instead of positional targets.
## The legacy adapter keeps the live 56-card v1 files working during the migration;
## both paths compile to the same runtime dictionary shape used by GameEngine.

const _COST_SELECTOR_ALIASES: Array[String] = [
	"self",
	"source",
	"friendly_unit",
	"friendly_leader",
	"friendly_permanent",
	"friendly_infrastructure",
	"opposing_unit",
	"opposing_infrastructure",
	"any_unit",
	"any_permanent",
	"own_hand",
	"own_graveyard",
	"own_graveyard_card",
	"opposing_graveyard_card",
	"own_processed",
	"opposing_processed",
]


static func _is_v2(def: Dictionary) -> bool:
	return int(def.get("schema_version", 1)) >= 2


static func expand_keyword_ability(keyword_def: Dictionary, amount: int = 1) -> Dictionary:
	if keyword_def.has("ability_template"):
		var template = keyword_def.get("ability_template", {})
		if not (template is Dictionary):
			return {}
		var expanded = _substitute_amount(template, amount)
		return expanded if expanded is Dictionary else {}
	if keyword_def.has("abilities"):
		var params := _default_keyword_params(keyword_def, amount)
		var expanded_abilities := _expand_v2_keyword_abilities(keyword_def, params)
		return expanded_abilities[0] if not expanded_abilities.is_empty() else {}
	return {}


static func _default_keyword_params(keyword_def: Dictionary, amount: int) -> Dictionary:
	var params: Dictionary = {}
	var declared = keyword_def.get("params", {})
	if declared is Dictionary:
		var declared_dict: Dictionary = declared
		if declared_dict.has("n"):
			params["n"] = amount
		elif not declared_dict.is_empty():
			var first_key := str(declared_dict.keys()[0])
			params[first_key] = amount
		for key in declared_dict.keys():
			var spec = declared_dict[key]
			if spec is Dictionary and spec.has("default") and not params.has(str(key)):
				params[str(key)] = int(spec.get("default", 1))
	if params.is_empty():
		params["n"] = amount
	return params


static func _keyword_ref_params(keyword_def: Dictionary, ref: Dictionary) -> Dictionary:
	var params: Dictionary = {}
	var raw_params = ref.get("params", null)
	if raw_params is Dictionary:
		for key in (raw_params as Dictionary).keys():
			params[str(key)] = int(raw_params[key])
	if params.is_empty() and ref.has("amount"):
		var amount := int(ref.get("amount", 1))
		if keyword_def.get("params", {}) is Dictionary:
			var declared: Dictionary = keyword_def.get("params", {})
			if declared.has("n"):
				params["n"] = amount
			elif not declared.is_empty():
				params[str(declared.keys()[0])] = amount
			else:
				params["n"] = amount
		else:
			params["n"] = amount
	var declared2 = keyword_def.get("params", {})
	if declared2 is Dictionary:
		for key in (declared2 as Dictionary).keys():
			var spec = (declared2 as Dictionary)[key]
			if spec is Dictionary and spec.has("default") and not params.has(str(key)):
				params[str(key)] = int(spec.get("default", 1))
	return params


static func _substitute_amount(value: Variant, amount: int) -> Variant:
	if value is String:
		var text := str(value)
		if text == "{amount}":
			return amount
		return text.replace("{amount}", str(amount))
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(_substitute_amount(item, amount))
		return out
	if value is Dictionary:
		var out_dict: Dictionary = {}
		for key in value.keys():
			out_dict[key] = _substitute_amount(value[key], amount)
		return out_dict
	return value


static func _substitute_params(value: Variant, params: Dictionary) -> Variant:
	if value is String:
		var text := str(value)
		var negative := text.begins_with("-{") and text.ends_with("}")
		var probe := text.substr(1) if negative else text
		if probe.begins_with("{") and probe.ends_with("}") and params.has(probe.substr(1, probe.length() - 2)):
			var number := int(params[probe.substr(1, probe.length() - 2)])
			return -number if negative else number
		var replaced := text
		for key in params.keys():
			replaced = replaced.replace("{" + str(key) + "}", str(int(params[key])))
		return replaced
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(_substitute_params(item, params))
		return out
	if value is Dictionary:
		var out_dict: Dictionary = {}
		for key in value.keys():
			out_dict[key] = _substitute_params(value[key], params)
		return out_dict
	return value


static func expand_v2_keyword_template(keyword_def: Dictionary, params: Dictionary = {}) -> Array:
	## Compiler-style expansion of a schema-v2 keyword template into literal AbilitySpecs.
	var out: Array = []
	var effective := params.duplicate(true)
	var declared = keyword_def.get("params", {})
	if declared is Dictionary:
		for key in (declared as Dictionary).keys():
			var spec = (declared as Dictionary)[key]
			if not effective.has(str(key)) and spec is Dictionary and spec.has("default"):
				effective[str(key)] = int(spec.get("default", 1))
	var raw_abilities = keyword_def.get("abilities", [])
	if not (raw_abilities is Array):
		return out
	for raw_ability in raw_abilities:
		if not (raw_ability is Dictionary):
			continue
		var substituted = _substitute_params(raw_ability, effective)
		if substituted is Dictionary:
			out.append((substituted as Dictionary).duplicate(true))
	return out


static func _expand_v2_keyword_abilities(keyword_def: Dictionary, params: Dictionary) -> Array:
	var out: Array = []
	for substituted in expand_v2_keyword_template(keyword_def, params):
		if substituted is Dictionary:
			out.append(_v2_ability_to_legacy_raw(substituted))
	return out


static func _keyword_raw_abilities(def: Dictionary, keywords_by_id: Dictionary) -> Array:
	var out: Array = []
	if str(def.get("keyword_expansion", "")) == "literal":
		return out
	var refs = def.get("keywords", [])
	if not (refs is Array):
		return out
	for ref in refs:
		if not (ref is Dictionary):
			continue
		var ref_dict: Dictionary = ref
		var keyword_id := str(ref_dict.get("id", ""))
		var keyword_def = keywords_by_id.get(keyword_id, null)
		if not (keyword_def is Dictionary):
			continue
		if keyword_def.has("ability_template"):
			var amount := int(ref_dict.get("amount", 1))
			if amount < 1:
				amount = 1
			var expanded := expand_keyword_ability(keyword_def, amount)
			if not expanded.is_empty():
				out.append(expanded)
		elif keyword_def.has("abilities"):
			var params := _keyword_ref_params(keyword_def, ref_dict)
			out.append_array(_expand_v2_keyword_abilities(keyword_def, params))
	return out


static func definition_abilities(def: Dictionary, keywords_by_id: Dictionary = {}) -> Array:
	var out: Array = _keyword_raw_abilities(def, keywords_by_id)
	var abilities = def.get("abilities", [])
	if abilities is Array:
		for ability in abilities:
			if not (ability is Dictionary):
				continue
			if _is_v2(def):
				out.append(_v2_ability_to_legacy_raw(ability))
			else:
				out.append(ability)
	return out


static func _keyword_abilities(def: Dictionary, keywords_by_id: Dictionary) -> Array:
	var out: Array = []
	for raw_ability in _keyword_raw_abilities(def, keywords_by_id):
		if raw_ability is Dictionary:
			out.append(_map_ability(raw_ability))
	return out


static func _explicit_abilities_runtime(def: Dictionary) -> Array:
	var out: Array = []
	var abilities = def.get("abilities", [])
	if not (abilities is Array):
		return out
	for ab in abilities:
		if not (ab is Dictionary):
			continue
		if _is_v2(def):
			out.append(_map_ability(_v2_ability_to_legacy_raw(ab)))
		else:
			out.append(_map_ability(ab))
	return out


static func card_def_to_runtime(def: Dictionary, keywords_by_id: Dictionary = {}) -> Dictionary:
	var kind := str(def.get("type", ""))
	var cost_fields := _cost_fields(def.get("cost", {}))
	var out := {
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"kind": kind,
		"factions": (def.get("factions", []) as Array).duplicate(),
		"cost": cost_fields.get("cost", _cost({})),
		"effects": [],
		"trigger": "",
		"condition": "",
		"may": false,
		"abilities": [],
	}
	if cost_fields.has("cost_components"):
		out["cost_components"] = (cost_fields.get("cost_components", []) as Array).duplicate(true)
	var normalized_keywords := CombatModifiers.normalize_keyword_refs(def.get("keywords", []))
	if not normalized_keywords.is_empty():
		out["keywords"] = normalized_keywords
	var capability_flags := _runtime_capability_flags(def.get("capability_flags", null))
	if not capability_flags.is_empty():
		out["capability_flags"] = capability_flags
	var stats = def.get("stats", null)
	if stats is Dictionary:
		out["power"] = int(stats.get("power", 0))
		out["toughness"] = int(stats.get("toughness", 1))
	var runtime_abilities := _keyword_abilities(def, keywords_by_id)
	var explicit_runtime := _explicit_abilities_runtime(def)
	runtime_abilities.append_array(explicit_runtime)
	out["abilities"] = runtime_abilities
	if kind == "directive":
		if not explicit_runtime.is_empty():
			var first_ability: Dictionary = explicit_runtime[0]
			out["effects"] = (first_ability.get("effects", []) as Array).duplicate(true)
	elif kind == "operation":
		for ability in explicit_runtime:
			if ability is Dictionary and str(ability.get("kind", "")) == "triggered":
				out["trigger"] = str(ability.get("trigger", ""))
				out["condition"] = str(ability.get("condition", ""))
				out["effects"] = (ability.get("effects", []) as Array).duplicate(true)
				break
	return out


static func leader_def_to_runtime(def: Dictionary, keywords_by_id: Dictionary = {}) -> Dictionary:
	var stats: Dictionary = def.get("stats", {}) if def.get("stats", {}) is Dictionary else {}
	var faction := str(def.get("faction", ""))
	var runtime_abilities := _keyword_abilities(def, keywords_by_id)
	runtime_abilities.append_array(_explicit_abilities_runtime(def))
	var cost_fields := _cost_fields(def.get("cost", {}))
	var out := {
		"id": str(def.get("id", "")),
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"kind": "leader",
		"factions": [faction],
		"faction": faction,
		"cost": cost_fields.get("cost", _cost({})),
		"power": int(stats.get("power", 0)),
		"toughness": int(stats.get("toughness", 1)),
		"abilities": runtime_abilities,
		"effects": [],
		"trigger": "",
		"may": false,
	}
	var capability_flags := _runtime_capability_flags(def.get("capability_flags", null))
	if not capability_flags.is_empty():
		out["capability_flags"] = capability_flags
	if cost_fields.has("cost_components"):
		out["cost_components"] = (cost_fields.get("cost_components", []) as Array).duplicate(true)
	return out


static func _runtime_capability_flags(raw_flags: Variant) -> Array:
	var flags: Array = []
	if raw_flags is Array:
		for raw_flag in raw_flags as Array:
			var flag := str(raw_flag)
			if flag != "" and not flags.has(flag):
				flags.append(flag)
	flags.sort()
	return flags


static func token_def_to_runtime(def: Dictionary) -> Dictionary:
	var factions: Array = []
	for faction in def.get("factions", []):
		factions.append(str(faction))
	var abilities: Array = []
	if _is_v2(def):
		abilities = _explicit_abilities_runtime(def)
	else:
		for ab in def.get("abilities", []):
			if ab is Dictionary:
				abilities.append(_map_ability(ab))
	var runtime := {
		"card_id": str(def.get("id", "")),
		"name": str(def.get("name", def.get("id", ""))),
		"kind": "unit",
		"factions": factions,
		"cost": {"generic": 0, "pips": {}},
		"power": int(def.get("power", 0)),
		"toughness": int(def.get("toughness", 1)),
		"abilities": abilities,
		"effects": [],
		"trigger": "",
		"may": false,
		"is_token": true,
	}
	var flags := _runtime_capability_flags(def.get("capability_flags", null))
	if not flags.is_empty():
		runtime["capability_flags"] = flags
	return runtime


static func token_defs_to_runtime(tokens_raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (tokens_raw is Array):
		return out
	for raw in tokens_raw:
		if raw is Dictionary:
			var def: Dictionary = raw
			var token_id := str(def.get("id", ""))
			if token_id != "":
				out[token_id] = token_def_to_runtime(def)
	return out


static func doctrine_def_to_runtime(def: Dictionary) -> Dictionary:
	## Preserve every Doctrine ability kind (static, triggered, optional activated).
	## Flattened `effects`/`cost`/`timing`/`cost_components`/`limits` remain for the
	## legacy activated-ability action path and compatibility, but are only populated
	## when an activated ability exists. Passive-only Doctrines carry `effects: []`,
	## `cost: {}`, and `has_activated_ability: false`.
	var abilities_mapped: Array = []
	if _is_v2(def):
		for ab in def.get("abilities", []):
			if ab is Dictionary:
				abilities_mapped.append(_map_ability(_v2_ability_to_legacy_raw(ab)))
	else:
		var pe: Dictionary = def.get("persistent_effect", {}) if def.get("persistent_effect", {}) is Dictionary else {}
		if not (pe.get("effects", []) as Array).is_empty():
			var static_raw := {
				"kind": "static",
				"name": "Persistent Effect",
				"effects": pe.get("effects", []),
			}
			if pe.get("condition", null) != null:
				static_raw["condition"] = pe.get("condition")
			abilities_mapped.append(_map_ability(static_raw))
		var aa: Dictionary = def.get("activated_ability", {}) if def.get("activated_ability", {}) is Dictionary else {}
		if not aa.is_empty():
			abilities_mapped.append(_map_ability(aa))
	var persistent: Array = []
	var static_abilities: Array = []
	var activated: Dictionary = {}
	var activated_index := -1
	for idx in range(abilities_mapped.size()):
		var ab = abilities_mapped[idx]
		if not (ab is Dictionary):
			continue
		var kind := str((ab as Dictionary).get("kind", ""))
		if kind == "static":
			persistent.append_array(((ab as Dictionary).get("effects", []) as Array).duplicate(true))
			static_abilities.append((ab as Dictionary).duplicate(true))
		elif kind == "activated" and activated.is_empty():
			activated = ab
			activated_index = idx
	var cost: Dictionary = _cost({})
	var effects: Array = []
	var timing := ""
	if not activated.is_empty():
		if activated.get("cost", null) is Dictionary:
			cost = activated.get("cost", _cost({}))
		effects = (activated.get("effects", []) as Array).duplicate(true)
		timing = str(activated.get("timing", ""))
		if timing == "":
			timing = "development"
	var out := {
		"id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"faction": str(def.get("faction", "")),
		"cost": cost,
		"effects": effects,
		"persistent_effects": persistent,
		"static_abilities": static_abilities,
		"timing": timing,
		"text": str(def.get("rules_text", "")),
		"abilities": abilities_mapped,
		"has_activated_ability": not activated.is_empty(),
	}
	if activated_index >= 0:
		out["activated_ability_index"] = activated_index
	if not activated.is_empty() and activated.has("cost_components"):
		out["cost_components"] = (activated.get("cost_components", []) as Array).duplicate(true)
	if not activated.is_empty() and activated.has("limits"):
		out["limits"] = (activated.get("limits", {}) as Dictionary).duplicate(true)
	return out


static func doctrine_config_has_activated_ability(config: Variant) -> bool:
	## Single shared rule for whether a runtime Doctrine config exposes an
	## activated ability. Explicit metadata wins; legacy flattened configs fall
	## back to non-empty effects/cost/components/limits.
	if not (config is Dictionary):
		return false
	var cfg: Dictionary = config
	if cfg.has("has_activated_ability"):
		return bool(cfg.get("has_activated_ability", false))
	if not (cfg.get("effects", []) as Array).is_empty():
		return true
	if not (cfg.get("cost_components", []) as Array).is_empty():
		return true
	var raw_limits = cfg.get("limits", null)
	if raw_limits is Dictionary and not (raw_limits as Dictionary).is_empty():
		return true
	var has_cost := false
	var raw_cost = cfg.get("cost", null)
	if raw_cost is Dictionary and not (raw_cost as Dictionary).is_empty():
		var generic := int((raw_cost as Dictionary).get("generic", 0))
		has_cost = generic > 0
		var pips = (raw_cost as Dictionary).get("pips", {})
		if pips is Dictionary:
			for key in (pips as Dictionary).keys():
				if int((pips as Dictionary)[key]) > 0:
					has_cost = true
	return has_cost


static func deck_def_to_runtime_deck_config(
	deck_def: Dictionary, cards_by_id: Dictionary, keywords_by_id: Dictionary = {}
) -> Array:
	var out: Array = []
	for entry in deck_def.get("cards", []):
		if not (entry is Dictionary):
			continue
		var cid := str(entry.get("card", ""))
		var count := int(entry.get("count", 0))
		var def = cards_by_id.get(cid, null)
		if not (def is Dictionary):
			continue
		for _i in range(count):
			out.append(card_def_to_runtime(def, keywords_by_id))
	return out


static func runtime_definition_registry(content: Dictionary, keywords_by_id: Dictionary = {}) -> Dictionary:
	## Immutable runtime definitions keyed by card/leader/token id so engine configs
	## can carry definition references ({card_id}) instead of repeated definitions.
	var effective_keywords: Dictionary = keywords_by_id
	if effective_keywords.is_empty() and content.get("keywords_by_id", null) is Dictionary:
		effective_keywords = content.get("keywords_by_id", {})
	var out: Dictionary = {}
	for raw in content.get("cards", []):
		if raw is Dictionary:
			var card: Dictionary = raw
			var card_id := str(card.get("id", ""))
			if card_id != "":
				out[card_id] = card_def_to_runtime(card, effective_keywords)
	for raw_leader in content.get("leaders", []):
		if raw_leader is Dictionary:
			var leader: Dictionary = raw_leader
			var leader_id := str(leader.get("id", ""))
			if leader_id != "":
				out[leader_id] = leader_def_to_runtime(leader, effective_keywords)
	for raw_token in content.get("tokens", []):
		if raw_token is Dictionary:
			var token: Dictionary = raw_token
			var token_id := str(token.get("id", ""))
			if token_id != "":
				out[token_id] = token_def_to_runtime(token)
	return out


static func reference_config(card_id: String) -> Dictionary:
	return {"card_id": card_id}


static func content_hash(content: Dictionary) -> String:
	## Deterministic content hash over canonical content definitions + schema/rules
	## version. Mirrors tools/legacy_v2_compiler.py content_hash for compiled schema v2.
	var payload := {
		"schema_version": int(content.get("schema_version", 1)),
		"rules_version": str(content.get("rules_version", "0.1-legacy")),
		"generation": content.get("generation", {}),
		"factions": content.get("factions", []),
		"tiers": content.get("tiers", []),
		"cards": content.get("cards", []),
		"leaders": content.get("leaders", []),
		"doctrines": content.get("doctrines", []),
		"keywords": content.get("keywords", []),
		"tokens": content.get("tokens", []),
	}
	var canonical := JSON.stringify(GameState.canonicalize(payload), "", true)
	return canonical.sha256_text()


static func _selector_filters_to_restrictions(raw_filters: Variant) -> Array:
	var out: Array = []
	if not (raw_filters is Array):
		return out
	for item in raw_filters:
		if item is String:
			if str(item) != "":
				out.append(str(item))
		elif item is Dictionary:
			var filter: Dictionary = item
			var filter_id := str(filter.get("id", ""))
			if filter_id == "":
				continue
			if filter.size() <= 1:
				out.append(filter_id)
			else:
				out.append(filter.duplicate(true))
	return out


static func _filters_include_id(filters: Array, filter_id: String) -> bool:
	for raw_filter in filters:
		if raw_filter is String and str(raw_filter) == filter_id:
			return true
		if raw_filter is Dictionary and str((raw_filter as Dictionary).get("id", "")) == filter_id:
			return true
	return false


static func _selector_to_scope(selector: Dictionary) -> String:
	var controller := str(selector.get("controller", ""))
	var zone := str(selector.get("zone", ""))
	var kinds: Array = []
	var raw_kinds = selector.get("kinds", [])
	if raw_kinds is Array:
		for kind in raw_kinds:
			kinds.append(str(kind))
	var filters := _selector_filters_to_restrictions(selector.get("filters", []))
	var scope := "any_unit"
	if controller == "self":
		scope = "self"
	elif kinds.has("player"):
		scope = "any_player"
		if controller == "friendly":
			scope = "teammate" if _filters_include_id(filters, "teammate") else "any_player"
		elif controller in ["opposing", "target_opponent", "each_opponent"]:
			scope = "any_opponent"
		elif (
			controller
			in [
				"target_player",
				"defending_player",
				"attacking_player",
				"active_player",
				"event_subject",
				"owner",
			]
		):
			scope = controller
	elif zone == "processing_zone":
		scope = "own_processed" if controller == "friendly" else "any_processed"
		if controller == "opposing":
			scope = "opposing_processed"
	elif zone == "graveyard":
		scope = "own_graveyard_card" if controller == "friendly" else "any_graveyard_card"
		if controller == "opposing":
			scope = "opponent_graveyard_card"
	elif zone == "exile":
		scope = "own_exile_card" if controller == "friendly" else "any_exile_card"
		if controller == "opposing":
			scope = "opponent_exile_card"
	elif zone == "operation_zone":
		scope = "own_operation" if controller == "friendly" else "any_operation"
		if controller == "opposing":
			scope = "opponent_operation"
	elif (
		(
			controller
			in [
				"event_subject",
				"defending_player",
				"attacking_player",
				"active_player",
				"target_player",
				"target_opponent",
				"each_opponent",
				"owner",
			]
		)
		and not selector.has("event_binding")
	):
		# Relation-scoped card selectors resolve through the shared selector
		# relation table instead of collapsing to an unrestricted any_* scope.
		# Explicit event_binding selectors (Vigil attacker binding) keep the
		# broad scope validated against the resolved event-bound target.
		scope = controller
	else:
		var kind_suffix := "unit"
		if kinds.has("permanent"):
			kind_suffix = "permanent"
		elif kinds.has("infrastructure"):
			kind_suffix = "infrastructure"
		elif kinds.has("leader"):
			kind_suffix = "leader"
		var prefix := "any"
		if controller == "friendly":
			prefix = "friendly"
		elif controller == "opposing":
			prefix = "opposing"
		scope = prefix + "_" + kind_suffix
	return scope


static func _v2_effect_to_legacy(effect: Dictionary, selectors: Dictionary) -> Dictionary:
	var node_id := str(effect.get("node", effect.get("op", "")))
	if AstNodes.IMPLEMENTED_AST_NODE_IDS.has(node_id):
		return _v2_ast_effect_to_legacy(effect, selectors)
	var out: Dictionary = {}
	for key in effect.keys():
		if str(key) == "selector":
			continue
		var value = effect[key]
		if (
			str(effect.get("op", "")) == "move_counter"
			and str(key) in ["source", "destination"]
			and value is String
			and selectors.has(str(value))
			and selectors.get(str(value), null) is Dictionary
		):
			out[key] = (selectors[str(value)] as Dictionary).duplicate(true)
		elif value is Dictionary or value is Array:
			out[key] = (value as Variant).duplicate(true)
		else:
			out[key] = value
	var op_name := str(effect.get("op", ""))
	if op_name in ["look_top_select", "search_deck"]:
		var deck_selector = effect.get("selector", null)
		if deck_selector is String and selectors.has(str(deck_selector)):
			var named_deck_selector = selectors.get(str(deck_selector), null)
			if named_deck_selector is Dictionary:
				out["selector"] = (named_deck_selector as Dictionary).duplicate(true)
		elif deck_selector is Dictionary:
			out["selector"] = (deck_selector as Dictionary).duplicate(true)
		return out
	var selector_name := str(effect.get("selector", ""))
	if selector_name != "":
		var raw_selector = selectors.get(selector_name, {})
		if raw_selector is Dictionary:
			var selector: Dictionary = raw_selector
			var optional := bool(selector.get("optional", false))
			var all_flag := bool(selector.get("all", false)) or str(selector.get("controller", "")) == "each_opponent"
			if all_flag:
				out["each"] = true
			var default_min: float = 0.0 if optional else 1.0
			var target_spec: Dictionary = {
				"scope": _selector_to_scope(selector),
				"min": selector.get("min", default_min),
				"max": selector.get("count", 1.0),
				"optional": optional,
				"restrictions": _selector_filters_to_restrictions(selector.get("filters", [])),
			}
			# RESET-17C combat binding: selector {"event_binding": "attacker"} targets the
			# trigger event's blocked attacker (Vigil template) without a player prompt.
			if selector.has("event_binding"):
				target_spec["event_binding"] = str(selector.get("event_binding", ""))
			if selector.has("chooser"):
				target_spec["chooser"] = str(selector.get("chooser", "controller"))
			out["target"] = target_spec
	return out


static func _v2_cost_to_legacy(raw_cost: Variant, selectors: Dictionary) -> Variant:
	if raw_cost is Array:
		var mapped: Array = []
		for raw_comp in raw_cost as Array:
			if raw_comp is Dictionary:
				var comp: Dictionary = (raw_comp as Dictionary).duplicate(true)
				for ref_key in ["target", "selector"]:
					if comp.has(ref_key):
						var ref_val = comp[ref_key]
						if (
							ref_val is String
							and selectors.has(str(ref_val))
							and selectors.get(str(ref_val), null) is Dictionary
						):
							comp[ref_key] = (selectors[str(ref_val)] as Dictionary).duplicate(true)
				mapped.append(comp)
			else:
				mapped.append(raw_comp)
		return mapped
	if raw_cost is Dictionary:
		return (raw_cost as Dictionary).duplicate(true)
	return raw_cost


static func _v2_ast_effect_to_legacy(effect: Dictionary, selectors: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in effect.keys():
		var value = effect[key]
		if key == "selector":
			if value is String and selectors.has(str(value)) and selectors.get(str(value), null) is Dictionary:
				out["selector"] = (selectors[str(value)] as Dictionary).duplicate(true)
			elif value is Dictionary:
				out["selector"] = (value as Dictionary).duplicate(true)
			else:
				out["selector"] = value
		elif key == "cost":
			out["cost"] = _v2_cost_to_legacy(value, selectors)
		elif key in ["then", "else", "body", "effects"] and value is Array:
			var mapped: Array = []
			for raw_item in value as Array:
				if raw_item is Dictionary:
					mapped.append(_v2_effect_to_legacy(raw_item, selectors))
				else:
					mapped.append(raw_item)
			out[key] = mapped
		elif key == "modes" and value is Array:
			var mapped_modes: Array = []
			for raw_mode in value as Array:
				if raw_mode is Dictionary:
					var mode_dict: Dictionary = (raw_mode as Dictionary).duplicate(true)
					if mode_dict.get("effects", null) is Array:
						var mode_effects: Array = []
						for raw_mode_effect in mode_dict.get("effects", []) as Array:
							if raw_mode_effect is Dictionary:
								mode_effects.append(_v2_effect_to_legacy(raw_mode_effect, selectors))
							else:
								mode_effects.append(raw_mode_effect)
						mode_dict["effects"] = mode_effects
					mapped_modes.append(mode_dict)
				elif raw_mode is Array:
					var mode_list: Array = []
					for raw_mode_effect2 in raw_mode as Array:
						if raw_mode_effect2 is Dictionary:
							mode_list.append(_v2_effect_to_legacy(raw_mode_effect2, selectors))
						else:
							mode_list.append(raw_mode_effect2)
					mapped_modes.append(mode_list)
				else:
					mapped_modes.append(raw_mode)
			out[key] = mapped_modes
		elif value is Dictionary or value is Array:
			out[key] = (value as Variant).duplicate(true)
		else:
			out[key] = value
	return out


static func _cost_uses_named_selector(cost: Variant) -> bool:
	var components: Array = []
	if cost is Array:
		components = cost
	elif cost is Dictionary and ((cost as Dictionary).has("type") or (cost as Dictionary).has("component")):
		components = [cost]
	for raw_comp in components:
		if not (raw_comp is Dictionary):
			continue
		var comp: Dictionary = raw_comp
		for key in ["target", "selector"]:
			var ref = comp.get(key, null)
			if ref is String and str(ref) != "" and not _COST_SELECTOR_ALIASES.has(str(ref)):
				return true
	return false


static func _effects_use_named_cost_selector(effects: Variant) -> bool:
	if not (effects is Array):
		return false
	for raw_effect in effects as Array:
		if not (raw_effect is Dictionary):
			continue
		var effect: Dictionary = raw_effect
		if _cost_uses_named_selector(effect.get("cost", null)):
			return true
		for key in ["then", "else", "body", "effects"]:
			if _effects_use_named_cost_selector(effect.get(key, [])):
				return true
		var raw_modes = effect.get("modes", null)
		if raw_modes is Array:
			for raw_mode in raw_modes as Array:
				if raw_mode is Array:
					if _effects_use_named_cost_selector(raw_mode):
						return true
				elif raw_mode is Dictionary:
					if _effects_use_named_cost_selector((raw_mode as Dictionary).get("effects", [])):
						return true
	return false


static func _v2_ability_to_legacy_raw(ab: Dictionary) -> Dictionary:
	var selectors: Dictionary = {}
	if ab.get("selectors", null) is Dictionary:
		selectors = ab.get("selectors", {})
	var effects: Array = []
	var raw_effects = ab.get("effects", [])
	if raw_effects is Array:
		for raw_effect in raw_effects:
			if raw_effect is Dictionary:
				effects.append(_v2_effect_to_legacy(raw_effect, selectors))
	var raw_condition = ab.get("condition", null)
	var mapped_condition: Variant = null
	if raw_condition is Dictionary:
		mapped_condition = (raw_condition as Dictionary).duplicate(true)
	elif raw_condition != null:
		mapped_condition = str(raw_condition)
	var out := {
		"kind": str(ab.get("kind", "")),
		"name": str(ab.get("name", "")),
		"trigger": ab.get("trigger", null),
		"condition": mapped_condition,
		"cost": ab.get("cost", null),
		"effects": effects,
		"once_per_turn": bool(ab.get("once_per_turn", false)),
		"timing": ab.get("timing", null),
	}
	if ab.get("event_filter", null) is Dictionary:
		out["event_filter"] = (ab.get("event_filter", {}) as Dictionary).duplicate(true)
	if bool(ab.get("resolve_after_leave", false)):
		out["resolve_after_leave"] = true
	if (
		not selectors.is_empty()
		and (
			ab.has("keyword_id")
			or _cost_uses_named_selector(ab.get("cost", null))
			or _effects_use_named_cost_selector(ab.get("effects", []))
		)
	):
		out["selectors"] = selectors.duplicate(true)
	if ab.has("keyword_id"):
		out["keyword_id"] = str(ab.get("keyword_id", ""))
	if ab.get("limits", null) is Dictionary and not (ab.get("limits", {}) as Dictionary).is_empty():
		out["limits"] = (ab.get("limits", {}) as Dictionary).duplicate(true)
	var raw_source_zone = ab.get("source_zone", null)
	if raw_source_zone != null:
		var source_zone := str(raw_source_zone)
		if source_zone != "" and source_zone != "battlefield":
			out["source_zone"] = source_zone
	return out


static func _map_ability(ab: Dictionary) -> Dictionary:
	var cost: Dictionary = {}
	var cost_components: Array = []
	var raw_cost = ab.get("cost", null)
	if raw_cost is Dictionary or raw_cost is Array:
		var cost_fields := _cost_fields(raw_cost)
		cost = cost_fields.get("cost", {})
		if cost_fields.has("cost_components"):
			cost_components = (cost_fields.get("cost_components", []) as Array).duplicate(true)
	var trigger := ""
	if ab.get("trigger", null) != null:
		trigger = str(ab.get("trigger", ""))
	var timing := ""
	if ab.get("timing", null) != null:
		timing = str(ab.get("timing", ""))
	var mapped_condition: Variant = ""
	if ab.get("condition", null) is Dictionary:
		mapped_condition = (ab.get("condition", {}) as Dictionary).duplicate(true)
	elif ab.get("condition", null) != null:
		mapped_condition = str(ab.get("condition", ""))
	var mapped := {
		"kind": str(ab.get("kind", "")),
		"name": str(ab.get("name", "")),
		"trigger": trigger,
		"condition": mapped_condition,
		"cost": cost,
		"effects": _effects(ab.get("effects", [])),
		"once_per_turn": bool(ab.get("once_per_turn", false)),
		"timing": timing,
	}
	if ab.get("event_filter", null) is Dictionary:
		mapped["event_filter"] = (ab.get("event_filter", {}) as Dictionary).duplicate(true)
	if bool(ab.get("resolve_after_leave", false)):
		mapped["resolve_after_leave"] = true
	if ab.has("keyword_id"):
		mapped["keyword_id"] = str(ab.get("keyword_id", ""))
	if (
		ab.get("selectors", null) is Dictionary
		and not (ab.get("selectors", {}) as Dictionary).is_empty()
		and (
			ab.has("keyword_id")
			or _cost_uses_named_selector(ab.get("cost", null))
			or _effects_use_named_cost_selector(ab.get("effects", []))
		)
	):
		mapped["selectors"] = (ab.get("selectors", {}) as Dictionary).duplicate(true)
	if not cost_components.is_empty():
		mapped["cost_components"] = cost_components
	# Default battlefield source abilities omit the key so existing runtime state
	# (and golden replay hashes) stays byte-for-byte unchanged.
	var raw_source_zone = ab.get("source_zone", null)
	if raw_source_zone != null:
		var source_zone := str(raw_source_zone)
		if source_zone != "" and source_zone != "battlefield":
			mapped["source_zone"] = source_zone
	if ab.get("limits", null) is Dictionary and not (ab.get("limits", {}) as Dictionary).is_empty():
		mapped["limits"] = (ab.get("limits", {}) as Dictionary).duplicate(true)
	return mapped


static func _cost_fields(raw) -> Dictionary:
	if raw is Dictionary:
		return {"cost": _cost(raw)}
	if raw is Array:
		return CostManager.runtime_cost_fields(raw)
	return {"cost": _cost({})}


static func _cost(raw) -> Dictionary:
	if not (raw is Dictionary):
		return {"generic": 0, "pips": {}}
	var pips: Dictionary = {}
	var raw_pips = raw.get("pips", {})
	if raw_pips is Dictionary:
		for k in raw_pips.keys():
			pips[str(k)] = int(raw_pips[k])
	return {"generic": int(raw.get("generic", 0)), "pips": pips}


static func _effects(raw) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for e in raw:
		if e is Dictionary:
			out.append(e.duplicate(true))
	return out
