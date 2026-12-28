class_name UiActionContext
extends RefCounted
## Pure contextual-action helpers for the Arena sidebar (no rules).

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiActionView = preload("res://src/ui/action_view.gd")

const PLAY_CARD_TYPES: Array[String] = [
	"process_card",
	"deploy_unit",
	"deploy_infrastructure",
	"play_directive",
	"set_operation",
	"activate_ability",
]
const MATCH_KEYS: Array[String] = ["instance_id", "blocker_instance_id", "attacker_instance_id"]
const SOURCE_ACTION_PRIORITY := {
	"deploy_unit": 0,
	"deploy_infrastructure": 1,
	"play_directive": 2,
	"set_operation": 3,
	"deploy_leader": 4,
	"activate_ability": 5,
	"declare_attackers": 6,
	"assign_blockers": 7,
	"resolve_operation": 8,
	"resolve_trigger": 8,
	"process_card": 10,
}


static func primary_actions(legal: Array) -> Array:
	var out: Array = []
	for action in legal:
		if action is Dictionary and UiPresenter.is_primary_action(str((action as Dictionary).get("type", ""))):
			out.append(action)
	return out


static func secondary_actions(legal: Array) -> Array:
	var out: Array = []
	for action in legal:
		if action is Dictionary and not UiPresenter.is_primary_action(str((action as Dictionary).get("type", ""))):
			out.append(action)
	return out


## Friendly, rules-free text for a legal action button (never changes legality).
static func friendly_label(
	action: Dictionary, cards: Dictionary, content: Dictionary = {}, view: Dictionary = {}
) -> String:
	var action_type := str(action.get("type", ""))
	var raw_payload = action.get("payload", {})
	var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
	var actor := int(action.get("actor", -1))
	var label_text := ""
	if action_type == "process_card":
		var resource_faction := str(payload.get("resource_faction", ""))
		var card_title := UiActionView.card_name(cards, int(payload.get("instance_id", -1)))
		if resource_faction != "":
			label_text = "Process %s for %s" % [card_title, resource_faction.capitalize()]
		else:
			label_text = "Process %s" % card_title
	elif action_type == "deploy_unit":
		label_text = ("Deploy %s" % UiActionView.card_name(cards, int(payload.get("instance_id", -1))))
	elif action_type == "deploy_infrastructure":
		label_text = "Build %s" % UiActionView.card_name(cards, int(payload.get("instance_id", -1)))
	elif action_type == "play_directive":
		var directive_name := UiActionView.card_name(cards, int(payload.get("instance_id", -1)))
		label_text = "Play Directive %s%s" % [directive_name, _target_suffix(payload, cards)]
	elif action_type == "set_operation":
		label_text = ("Set Operation %s" % UiActionView.card_name(cards, int(payload.get("instance_id", -1))))
	elif action_type == "deploy_leader":
		var leader_name := _leader_name(view, cards, actor)
		label_text = ("Deploy Leader %s" % leader_name) if leader_name != "" else "Deploy Leader"
	elif action_type == "activate_doctrine":
		var doctrine_name := _doctrine_name(view, content, actor)
		var doctrine_base := ("Activate Doctrine %s" % doctrine_name) if doctrine_name != "" else "Activate Doctrine"
		label_text = doctrine_base + _target_suffix(payload, cards)
	elif action_type == "activate_ability":
		var ability_card := int(payload.get("instance_id", -1))
		var ability_index := int(payload.get("ability_index", -1))
		var ability_name := UiActionView._ability_name(cards, content, ability_card, ability_index)
		label_text = (
			"Activate %s: %s%s"
			% [
				UiActionView.card_name(cards, ability_card),
				ability_name,
				_target_suffix(payload, cards),
			]
		)
	elif action_type == "declare_attackers":
		label_text = _attack_label(payload, cards)
	elif action_type == "assign_blockers":
		label_text = _block_label(payload, cards)
	elif action_type == "resolve_operation":
		label_text = "Resolve Operation" + _target_suffix(payload, cards)
	elif action_type == "decline_operation":
		label_text = "Decline Operation"
	elif action_type == "resolve_trigger":
		label_text = "Resolve Trigger" + _target_suffix(payload, cards)
	elif action_type == "order_triggers":
		var pending_raw = view.get("pending_decision", {})
		var pending_order: Dictionary = pending_raw if pending_raw is Dictionary else {}
		label_text = UiActionView.action_label(action, cards, content, pending_order)
	elif action_type == "skip_blocks":
		label_text = "Skip Blocks"
	elif action_type == "resolve_combat":
		label_text = "Resolve Combat"
	elif action_type == "end_phase":
		label_text = "End Phase"
	elif action_type == "start_match":
		label_text = "Start Match"
	elif action_type == "concede":
		label_text = "Concede Match"
	else:
		var pending_raw = view.get("pending_decision", {})
		var pending: Dictionary = pending_raw if pending_raw is Dictionary else {}
		label_text = UiActionView.action_label(action, cards, content, pending)
	return label_text


## Label for a prominent primary button (phase-aware End Turn / End Phase, prompts, combat).
static func primary_label(
	action: Dictionary, cards: Dictionary, content: Dictionary, pending: Dictionary, phase: int
) -> String:
	var action_type := str(action.get("type", ""))
	var raw_payload = action.get("payload", {})
	var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
	var view_stub := {"pending_decision": pending}
	var label_text := ""
	if action_type == "end_phase":
		label_text = _end_phase_label(phase)
	elif action_type == "start_match":
		label_text = "Start Match"
	elif action_type == "resolve_combat":
		label_text = "Resolve Combat"
	elif action_type == "skip_blocks":
		label_text = "Skip Blocks"
	elif action_type == "resolve_operation":
		label_text = "Resolve Operation" + _target_suffix(payload, cards)
	elif action_type == "decline_operation":
		label_text = "Decline Operation"
	elif action_type == "resolve_trigger":
		label_text = "Resolve Trigger" + _target_suffix(payload, cards)
	elif action_type == "order_triggers":
		label_text = UiActionView.action_label(action, cards, content, pending)
	else:
		label_text = friendly_label(action, cards, content, view_stub)
	return label_text


static func action_signature(action: Dictionary) -> String:
	return JSON.stringify(action)


static func signature_set(actions: Array) -> Dictionary:
	var out := {}
	for action in actions:
		if action is Dictionary:
			out[action_signature(action as Dictionary)] = true
	return out


## Returns the legal end_phase action to submit automatically when the human has
## no other meaningful action left (ignoring concede and pending decisions).
## Empty dictionary means do not auto-advance.
static func auto_end_phase_action(legal: Array, view: Dictionary, human_seat: int) -> Dictionary:
	if view.is_empty() or bool(view.get("game_over", false)):
		return {}
	var raw_decisions = view.get("pending_decisions", [])
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		return {}
	var raw_pending = view.get("pending_decision", {})
	if raw_pending is Dictionary and not (raw_pending as Dictionary).is_empty():
		return {}
	if UiActionView.deciding_seat_for_view(view) != human_seat:
		return {}
	var end_action := {}
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		var action_type := str(a.get("type", ""))
		if action_type == "concede":
			continue
		if action_type == "end_phase":
			if int(a.get("actor", -1)) == human_seat:
				end_action = a
			continue
		return {}
	return end_action


## Actions where the clicked card is the source (play/process/activate/attack/block),
## excluding actions that merely target that card. Used for click-to-act popups.
## Ordered with the common play actions first and processing choices last.
static func source_actions_for_card(legal: Array, view: Dictionary, cards: Dictionary, instance_id: int) -> Array:
	if instance_id < 0:
		return []
	var out: Array = []
	var card: Dictionary = cards.get(str(instance_id), {}) if cards is Dictionary else {}
	var is_leader_card := str(card.get("kind", "")) == "leader" or str(card.get("zone", "")) == "leader_zone"
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		var action_type := str(a.get("type", ""))
		var raw_payload = a.get("payload", {})
		var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
		if action_type == "deploy_leader" and is_leader_card:
			var leader_iid := _leader_instance_id(view, int(a.get("actor", -1)))
			if leader_iid == instance_id or leader_iid < 0:
				out.append(a)
			continue
		if action_type in PLAY_CARD_TYPES and int(payload.get("instance_id", -999999)) == instance_id:
			out.append(a)
			continue
		if action_type in ["resolve_operation", "resolve_trigger"]:
			if (
				int(payload.get("instance_id", -999999)) == instance_id
				or int(payload.get("operation_instance_id", -999999)) == instance_id
			):
				out.append(a)
			continue
		if action_type == "declare_attackers":
			var attackers = payload.get("attackers", [])
			if attackers is Array and (attackers as Array).size() == 1 and (attackers as Array)[0] is Dictionary:
				var entry: Dictionary = (attackers as Array)[0]
				if int(entry.get("instance_id", -1)) == instance_id:
					out.append(a)
			continue
		if action_type == "assign_blockers":
			var assignments = payload.get("assignments", [])
			if assignments is Array and (assignments as Array).size() == 1 and (assignments as Array)[0] is Dictionary:
				var assignment: Dictionary = (assignments as Array)[0]
				if int(assignment.get("blocker_instance_id", -1)) == instance_id:
					out.append(a)
			continue
	if out.size() <= 1:
		return out
	var ordered: Array = []
	for priority in range(11):
		for raw_action in out:
			if (
				raw_action is Dictionary
				and _source_priority(str((raw_action as Dictionary).get("type", ""))) == priority
			):
				ordered.append(raw_action)
	return ordered


## Returns the only legal source action for a card when unambiguous, else {}.
static func direct_source_action(legal: Array, view: Dictionary, cards: Dictionary, instance_id: int) -> Dictionary:
	var actions := source_actions_for_card(legal, view, cards, instance_id)
	if actions.size() != 1:
		return {}
	var only = actions[0]
	return only if only is Dictionary else {}


static func _source_priority(action_type: String) -> int:
	return int(SOURCE_ACTION_PRIORITY.get(action_type, 9))


static func actions_for_card(legal: Array, view: Dictionary, cards: Dictionary, instance_id: int) -> Array:
	var out: Array = []
	if instance_id < 0:
		return out
	var card: Dictionary = cards.get(str(instance_id), {}) if cards is Dictionary else {}
	var is_leader_card := str(card.get("kind", "")) == "leader" or str(card.get("zone", "")) == "leader_zone"
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		var action_type := str(a.get("type", ""))
		var raw_payload = a.get("payload", {})
		var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
		if action_type == "deploy_leader" and is_leader_card:
			var leader_iid := _leader_instance_id(view, int(a.get("actor", -1)))
			if leader_iid == instance_id or leader_iid < 0:
				out.append(a)
			continue
		if PLAY_CARD_TYPES.has(action_type) or action_type in ["resolve_operation", "resolve_trigger"]:
			if int(payload.get("instance_id", -999999)) == instance_id:
				out.append(a)
				continue
			if int(payload.get("operation_instance_id", -999999)) == instance_id:
				out.append(a)
				continue
		if _payload_references(payload, instance_id):
			out.append(a)
	return out


static func actions_for_doctrine(legal: Array, seat: int) -> Array:
	var out: Array = []
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		if str(a.get("type", "")) == "activate_doctrine" and int(a.get("actor", -1)) == seat:
			out.append(a)
	return out


## Legal actions whose chosen target includes this card (works for any zone,
## including Graveyard/Exile/Processed cards selected through pile modals).
static func actions_targeting_card(legal: Array, instance_id: int) -> Array:
	var out: Array = []
	if instance_id < 0:
		return out
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		var raw_payload = a.get("payload", {})
		if not (raw_payload is Dictionary):
			continue
		var targets = (raw_payload as Dictionary).get("targets", [])
		if not (targets is Array):
			continue
		for entry in targets:
			if (
				entry is Dictionary
				and (entry as Dictionary).has("instance_id")
				and int((entry as Dictionary).get("instance_id", -999999)) == instance_id
			):
				out.append(a)
				break
	return out


## Map of str(instance_id) -> legal actions targeting that card instance.
static func targetable_cards(legal: Array) -> Dictionary:
	var out: Dictionary = {}
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		var raw_payload = a.get("payload", {})
		if not (raw_payload is Dictionary):
			continue
		var targets = (raw_payload as Dictionary).get("targets", [])
		if not (targets is Array):
			continue
		for entry in targets:
			if not (entry is Dictionary) or not (entry as Dictionary).has("instance_id"):
				continue
			var iid := int((entry as Dictionary).get("instance_id", -1))
			if iid < 0:
				continue
			var key := str(iid)
			if not out.has(key):
				out[key] = []
			var actions: Array = out[key]
			if not actions.has(a):
				actions.append(a)
	return out


static func targetable_card_ids(legal: Array) -> Array[int]:
	var ids: Array[int] = []
	for key in targetable_cards(legal).keys():
		ids.append(int(str(key)))
	ids.sort()
	return ids


## Returns the only legal action targeting a card when unambiguous, else {}.
static func direct_target_action(legal: Array, instance_id: int) -> Dictionary:
	var actions := actions_targeting_card(legal, instance_id)
	if actions.size() != 1:
		return {}
	var only = actions[0]
	return only if only is Dictionary else {}


static func actions_for_selection(
	legal: Array, view: Dictionary, cards: Dictionary, instance_id: int, doctrine_seat: int
) -> Array:
	if doctrine_seat >= 0:
		return actions_for_doctrine(legal, doctrine_seat)
	if instance_id < 0:
		return []
	return actions_for_card(legal, view, cards, instance_id)


## Returns the only legal action for a card when it is unambiguous, else {}.
static func direct_card_action(legal: Array, view: Dictionary, cards: Dictionary, instance_id: int) -> Dictionary:
	if instance_id < 0:
		return {}
	var matches := actions_for_card(legal, view, cards, instance_id)
	if matches.size() != 1:
		return {}
	var only = matches[0]
	if only is Dictionary:
		return only as Dictionary
	return {}


## Instance ids that have at least one legal card action now, plus playable doctrine seats.
static func playable_ids(legal: Array, view: Dictionary) -> Dictionary:
	var card_ids: Array[int] = []
	var seats: Array[int] = []
	var seen_cards := {}
	var seen_seats := {}
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		var action_type := str(a.get("type", ""))
		var raw_payload = a.get("payload", {})
		var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
		if action_type in PLAY_CARD_TYPES:
			var iid := int(payload.get("instance_id", -1))
			if iid >= 0 and not seen_cards.has(iid):
				seen_cards[iid] = true
				card_ids.append(iid)
		elif action_type == "deploy_leader":
			var leader_iid := _leader_instance_id(view, int(a.get("actor", -1)))
			if leader_iid >= 0 and not seen_cards.has(leader_iid):
				seen_cards[leader_iid] = true
				card_ids.append(leader_iid)
		elif action_type == "activate_doctrine":
			var seat := int(a.get("actor", -1))
			if seat >= 0 and not seen_seats.has(seat):
				seen_seats[seat] = true
				seats.append(seat)
	return {"cards": card_ids, "doctrines": seats}


## Attacking / blocking markers from staged selections plus current pending combat.
static func combat_card_flags(
	view: Dictionary, attack_selection: Dictionary, block_selection: Dictionary
) -> Dictionary:
	var attack_targets := {}
	var blocking := {}
	for key in attack_selection.keys():
		attack_targets[str(key)] = int(attack_selection[key])
	for key in block_selection.keys():
		blocking[str(key)] = true
	var raw_pending = view.get("pending_decision", {}) if view is Dictionary else {}
	if raw_pending is Dictionary and str((raw_pending as Dictionary).get("type", "")) == "combat":
		var pending: Dictionary = raw_pending
		var declarations = pending.get("declarations", [])
		if declarations is Array:
			for entry in declarations:
				if entry is Dictionary:
					var iid := int((entry as Dictionary).get("instance_id", -1))
					if iid >= 0:
						attack_targets[str(iid)] = int((entry as Dictionary).get("target_seat", -1))
		var blockers = pending.get("blockers", [])
		if blockers is Array:
			for entry in blockers:
				if entry is Dictionary:
					var blocker_id := int((entry as Dictionary).get("blocker_instance_id", -1))
					if blocker_id >= 0:
						blocking[str(blocker_id)] = true
	return {"attack_targets": attack_targets, "blocking": blocking}


static func _payload_references(payload: Dictionary, instance_id: int) -> bool:
	for list_key in ["targets", "attackers", "assignments"]:
		var items = payload.get(list_key, null)
		if not (items is Array):
			continue
		for item in items:
			if item is Dictionary and _entry_matches(item as Dictionary, instance_id):
				return true
	return false


static func _entry_matches(entry: Dictionary, instance_id: int) -> bool:
	for key in MATCH_KEYS:
		if entry.has(key) and int(entry.get(key, -999999)) == instance_id:
			return true
	return false


static func _player_for_seat(view: Dictionary, seat: int) -> Dictionary:
	var raw_players = view.get("players", []) if view is Dictionary else []
	if raw_players is Array:
		for raw in raw_players:
			if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) == seat:
				return raw
	var raw_you = view.get("you", null) if view is Dictionary else null
	if raw_you is Dictionary and int((raw_you as Dictionary).get("seat", -1)) == seat:
		return raw_you
	return {}


static func _leader_instance_id(view: Dictionary, seat: int) -> int:
	var player := _player_for_seat(view, seat)
	var raw_leader = player.get("leader", {})
	if raw_leader is Dictionary:
		return int((raw_leader as Dictionary).get("instance_id", -1))
	return -1


static func _leader_name(view: Dictionary, cards: Dictionary, seat: int) -> String:
	var leader_iid := _leader_instance_id(view, seat)
	if leader_iid >= 0 and cards.has(str(leader_iid)):
		return UiActionView.card_name(cards, leader_iid)
	return ""


static func _doctrine_name(view: Dictionary, content: Dictionary, seat: int) -> String:
	var player := _player_for_seat(view, seat)
	var raw_doctrine = player.get("doctrine", {})
	var doctrine_id := str((raw_doctrine as Dictionary).get("id", "")) if raw_doctrine is Dictionary else ""
	if doctrine_id == "":
		return ""
	var map_raw = content.get("doctrines_by_id", {})
	if map_raw is Dictionary:
		var def_raw = (map_raw as Dictionary).get(doctrine_id, null)
		if def_raw is Dictionary:
			var display := str((def_raw as Dictionary).get("name", ""))
			if display != "":
				return display
	return doctrine_id


static func _target_suffix(payload: Dictionary, cards: Dictionary) -> String:
	if not payload.has("targets"):
		return ""
	var targets = payload.get("targets", [])
	if not (targets is Array) or (targets as Array).is_empty():
		return ""
	var summary := UiActionView.targets_summary(targets, cards)
	if summary == "":
		return ""
	return " → " + summary


static func _attack_label(payload: Dictionary, cards: Dictionary) -> String:
	var attackers = payload.get("attackers", [])
	if not (attackers is Array) or (attackers as Array).is_empty():
		return "Declare Attackers"
	var parts: Array[String] = []
	for entry in attackers:
		if entry is Dictionary:
			var iid := int((entry as Dictionary).get("instance_id", -1))
			parts.append(
				"%s → P%d" % [UiActionView.card_name(cards, iid), int((entry as Dictionary).get("target_seat", -1))]
			)
	return "Attack with " + ", ".join(parts)


static func _block_label(payload: Dictionary, cards: Dictionary) -> String:
	var assignments = payload.get("assignments", [])
	if not (assignments is Array) or (assignments as Array).is_empty():
		return "Assign Blockers"
	var parts: Array[String] = []
	for entry in assignments:
		if entry is Dictionary:
			var bid := int((entry as Dictionary).get("blocker_instance_id", -1))
			var aid := int((entry as Dictionary).get("attacker_instance_id", -1))
			parts.append("%s blocks %s" % [UiActionView.card_name(cards, bid), UiActionView.card_name(cards, aid)])
	return "Block with " + ", ".join(parts)


static func _end_phase_label(phase: int) -> String:
	var labels := {
		1: "End Start Phase",
		2: "End Draw Phase",
		3: "End Development",
		4: "End Combat",
		5: "End Post-Combat Development",
		6: "End Turn",
	}
	return str(labels.get(phase, "End Phase"))
