class_name CapabilityRules
extends RefCounted
## Registry-driven capability flag engine (closed vocabulary).
##
## A capability flag is declared data in data/content/effect-vocabulary.json
## (`capability_flags`) and mirrored by the definitions below. Each definition
## contributes declarative action modifiers:
##   {"action": "<action_id>", "mode": "deny"}    -> action forbidden
##   {"action": "<action_id>", "mode": "require"} -> action mandatory if able
## Evaluation is generic: callers ask `action_denied(card, action)` /
## `action_required(card, action)` instead of checking flag ids directly, and
## deny always takes precedence over require for the same action.
##
## Current launch consumers:
##   cannot_block      -> deny "block"       (cannot be declared blocker)
##   must_attack       -> require "attack"   (forced attacker)
##   cannot_be_blocked -> deny "be_blocked"  (evasion; also overrides must_be_blocked)
##   must_be_blocked   -> require "be_blocked" (forced block / vanguard)
##
## Adding a new capability later:
##   1. add a `capability_flags` entry in data/content/effect-vocabulary.json
##      (status launch, handler_status implemented, probe, description);
##   2. add its id to the closed schema enums (source/schema-v2 card/leader/token)
##      and to the drift test fixture lists;
##   3. add a row to DEFINITIONS below with label/badge/tooltip/color and
##      declarative modifiers (or a dedicated helper if it is not an action
##      permission, e.g., protection/damage replacement/ability grant hooks);
##   4. consume it through CapabilityRules/DerivedState from combat validation,
##      legal actions, AI scoring, UI badges/preview, and probes.
## Flags are evaluated from intrinsic card/Leader/token `capability_flags`
## (array or dictionary), runtime-permanent `granted_capability_flags`, and the
## derived `continuous_capability_flags` field recomputed by ContinuousEffects
## from static `grant_capability` records and temporary grant effects.

const DEFINITIONS := {
	"cannot_block":
	{
		"label": "Cannot block",
		"badge": "CANNOT BLOCK",
		"tooltip": "Cannot block. This unit cannot be declared as a blocker.",
		"color": [1.0, 0.55, 0.42, 1.0],
		"modifiers": [{"action": "block", "mode": "deny"}],
	},
	"must_attack":
	{
		"label": "Must attack",
		"badge": "MUST ATTACK",
		"tooltip": "Must attack if able in each of its controller's Combat Phases.",
		"color": [1.0, 0.72, 0.36, 1.0],
		"modifiers": [{"action": "attack", "mode": "require"}],
	},
	"cannot_be_blocked":
	{
		"label": "Cannot be blocked",
		"badge": "CANNOT BE BLOCKED",
		"tooltip": "Cannot be blocked. No blocker can be assigned to this attacker.",
		"color": [0.45, 0.82, 0.95, 1.0],
		"modifiers": [{"action": "be_blocked", "mode": "deny"}],
	},
	"must_be_blocked":
	{
		"label": "Must be blocked",
		"badge": "MUST BE BLOCKED",
		"tooltip": "Must be blocked if able: the defending player must assign a legal blocker to this attacker.",
		"color": [1.0, 0.52, 0.42, 1.0],
		"modifiers": [{"action": "be_blocked", "mode": "require"}],
	},
	"haste":
	{
		"label": "Haste",
		"badge": "HASTE",
		"tooltip": "Can attack and exert the turn it enters play (ignores summoning sickness).",
		"color": [0.95, 0.85, 0.35, 1.0],
		"modifiers": [{"action": "attack_with_summoning_sickness", "mode": "allow"}, {"action": "exert_with_summoning_sickness", "mode": "allow"}],
	},
	"vigilance":
	{
		"label": "Vigilance",
		"badge": "VIGILANCE",
		"tooltip": "Can block even if it has attacked this turn (ignores committed state).",
		"color": [0.45, 0.92, 0.65, 1.0],
		"modifiers": [{"action": "block_while_committed", "mode": "allow"}],
	},
}
const FLAG_IDS: Array[String] = ["cannot_block", "must_attack", "cannot_be_blocked", "must_be_blocked", "haste", "vigilance"]


static func flag_ids() -> Array:
	return FLAG_IDS.duplicate()


static func is_known(flag_id: String) -> bool:
	return DEFINITIONS.has(flag_id)


static func definition(flag_id: String) -> Dictionary:
	var raw = DEFINITIONS.get(flag_id, null)
	return raw if raw is Dictionary else {}


static func _collect_flag_list(source: Variant, out: Array) -> void:
	if source is Array:
		for raw_flag in source as Array:
			var flag := str(raw_flag)
			if flag != "" and not out.has(flag):
				out.append(flag)
	elif source is Dictionary:
		for key in (source as Dictionary).keys():
			if bool((source as Dictionary)[key]):
				var flag_id := str(key)
				if flag_id != "" and not out.has(flag_id):
					out.append(flag_id)


static func flags(card: Dictionary) -> Array:
	var out: Array = []
	if card.is_empty():
		return out
	_collect_flag_list(card.get("capability_flags", null), out)
	_collect_flag_list(card.get("granted_capability_flags", null), out)
	_collect_flag_list(card.get("continuous_capability_flags", null), out)
	return out


static func has_flag(card: Dictionary, flag_id: String) -> bool:
	if card.is_empty() or flag_id == "":
		return false
	return flags(card).has(flag_id)


static func _action_modifiers(card: Dictionary, action_id: String, mode: String) -> bool:
	for raw_flag in flags(card):
		var def := definition(str(raw_flag))
		var modifiers = def.get("modifiers", [])
		if not (modifiers is Array):
			continue
		for raw_modifier in modifiers as Array:
			if not (raw_modifier is Dictionary):
				continue
			var modifier: Dictionary = raw_modifier
			if str(modifier.get("action", "")) == action_id and str(modifier.get("mode", "")) == mode:
				return true
	return false


static func action_denied(card: Dictionary, action_id: String) -> bool:
	return _action_modifiers(card, action_id, "deny")


static func action_required(card: Dictionary, action_id: String) -> bool:
	if action_denied(card, action_id):
		return false
	return _action_modifiers(card, action_id, "require")


static func can_block(card: Dictionary) -> bool:
	return not action_denied(card, "block")


static func can_be_blocked(card: Dictionary) -> bool:
	return not action_denied(card, "be_blocked")


static func must_attack(card: Dictionary) -> bool:
	return action_required(card, "attack")


static func must_be_blocked(card: Dictionary) -> bool:
	return action_required(card, "be_blocked")


static func cannot_be_blocked(card: Dictionary) -> bool:
	return action_denied(card, "be_blocked")
