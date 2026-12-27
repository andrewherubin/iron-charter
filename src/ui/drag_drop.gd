class_name UiDragDrop
extends RefCounted
## Pure drag-and-drop resolution for the Arena board (no rules).
## Maps a dragged card/Doctrine payload plus a drop target to one of the legal actions
## supplied by the engine. All legality decisions still come from LegalActions.

const PAYLOAD_TYPE := "iron_charter_drag"
const KIND_CARD := "card"
const KIND_DOCTRINE := "doctrine"
const OPPONENT_SIDE := "opponent"
const PLAYER_SIDE := "player"


static func card_payload(
	card: Dictionary, card_def: Dictionary, instance_id: int, seat: int, side: String = PLAYER_SIDE
) -> Dictionary:
	return {
		"type": PAYLOAD_TYPE,
		"kind": KIND_CARD,
		"instance_id": instance_id,
		"card": card.duplicate(true),
		"card_def": card_def.duplicate(true),
		"seat": seat,
		"side": side,
	}


static func doctrine_payload(seat: int, doctrine_def: Dictionary, side: String = PLAYER_SIDE) -> Dictionary:
	return {
		"type": PAYLOAD_TYPE,
		"kind": KIND_DOCTRINE,
		"seat": seat,
		"side": side,
		"doctrine_def": doctrine_def.duplicate(true),
	}


static func is_drag_payload(data: Variant) -> bool:
	return data is Dictionary and str((data as Dictionary).get("type", "")) == PAYLOAD_TYPE


static func payload_kind(data: Variant) -> String:
	if not is_drag_payload(data):
		return ""
	return str((data as Dictionary).get("kind", ""))


static func payload_name(data: Variant) -> String:
	if not is_drag_payload(data):
		return "Card"
	var payload: Dictionary = data
	var name := ""
	if str(payload.get("kind", "")) == KIND_DOCTRINE:
		var def = payload.get("doctrine_def", {})
		if def is Dictionary:
			name = str((def as Dictionary).get("name", "")).strip_edges()
		return name if name != "" else "Doctrine"
	var card = payload.get("card", {})
	if card is Dictionary:
		name = str((card as Dictionary).get("name", "")).strip_edges()
	if name != "":
		return name
	var card_def = payload.get("card_def", {})
	if card_def is Dictionary:
		name = str((card_def as Dictionary).get("name", "")).strip_edges()
	if name != "":
		return name
	return "Card"


static func zone_target(zone_id: String, view: Dictionary, human_seat: int) -> Dictionary:
	var separator := zone_id.find("_")
	var prefix := zone_id.substr(0, separator) if separator > 0 else PLAYER_SIDE
	var rest := zone_id.substr(separator + 1) if separator > 0 else zone_id
	var section := rest
	var resource_faction := ""
	if rest.begins_with("resource:"):
		section = "resource"
		resource_faction = rest.substr(rest.find(":") + 1)
	return {
		"zone": zone_id,
		"side": prefix,
		"seat": _seat_for_side(prefix, view, human_seat),
		"section": section,
		"resource_faction": resource_faction,
		"label": _zone_label(prefix, rest),
	}


static func card_target(instance_id: int, cards: Dictionary, human_seat: int) -> Dictionary:
	var card: Dictionary = {}
	var raw = cards.get(str(instance_id), null)
	if raw is Dictionary:
		card = raw
	var seat := int(card.get("controller_seat", card.get("owner_seat", human_seat)))
	var side := PLAYER_SIDE if seat == human_seat else OPPONENT_SIDE
	return {
		"zone": "card:%d" % instance_id,
		"side": side,
		"seat": seat,
		"section": section_for_card(card),
		"instance_id": instance_id,
		"target_card": card,
		"label": str(card.get("name", "card #%d" % instance_id)),
	}


static func section_for_card(card: Dictionary) -> String:
	var kind := str(card.get("kind", ""))
	var zone := str(card.get("zone", ""))
	if kind == "leader":
		return "units" if zone == "battlefield" else "leader"
	if kind == "infrastructure":
		return "infrastructure"
	if kind == "operation":
		return "operations"
	if kind in ["unit", "token"]:
		return "units"
	return str(card.get("zone", "hand"))


static func zone_id_for_card_section(target: Dictionary) -> String:
	var section := str(target.get("section", ""))
	if section not in ["leader", "doctrine", "resources", "operations", "units", "infrastructure"]:
		return ""
	var side := str(target.get("side", PLAYER_SIDE))
	return "%s_%s" % [side, section]


static func resolve_drop(
	legal: Array, view: Dictionary, cards: Dictionary, _content: Dictionary, payload: Variant, target: Dictionary
) -> Dictionary:
	if not is_drag_payload(payload):
		return _rejected("Only cards and Doctrines can be dragged.")
	if target.is_empty():
		return _rejected("Drop cards on a highlighted section or target.")
	var data: Dictionary = payload
	var viewer_seat := int(view.get("viewer_seat", 0)) if view is Dictionary else 0
	var source_seat := int(data.get("seat", viewer_seat))
	var action: Dictionary = {}
	if str(data.get("kind", "")) == KIND_DOCTRINE:
		action = _resolve_doctrine_action(legal, cards, data, target, source_seat)
	else:
		action = _resolve_card_action(legal, cards, data, target, source_seat)
	if action.is_empty():
		return _rejected(_failure_message(data, target))
	return _accepted(action)


static func _resolve_doctrine_action(
	legal: Array, cards: Dictionary, payload: Dictionary, target: Dictionary, seat: int
) -> Dictionary:
	var candidates: Array = []
	for action in legal:
		if (
			action is Dictionary
			and str((action as Dictionary).get("type", "")) == "activate_doctrine"
			and int((action as Dictionary).get("actor", -1)) == seat
		):
			candidates.append(action)
	if candidates.is_empty():
		return {}
	var section := str(target.get("section", ""))
	var same_side := str(target.get("side", "")) == str(payload.get("side", PLAYER_SIDE))
	if section == "play":
		return _pick_auto_action(candidates)
	if same_side and section == "doctrine":
		var targetless := _find_targetless_action(candidates)
		if not targetless.is_empty():
			return targetless
	return _find_targeted_action(candidates, target, cards)


static func _resolve_card_action(
	legal: Array, cards: Dictionary, payload: Dictionary, target: Dictionary, source_seat: int
) -> Dictionary:
	var card = payload.get("card", {})
	var card_dict: Dictionary = card if card is Dictionary else {}
	var iid := int(payload.get("instance_id", -1))
	var zone := str(card_dict.get("zone", ""))
	var kind := str(card_dict.get("kind", ""))
	var section := str(target.get("section", ""))
	var same_side := str(target.get("side", "")) == str(payload.get("side", PLAYER_SIDE))
	var ability := _find_ability_action(legal, iid, target, cards, source_seat)
	if not ability.is_empty():
		return ability
	if zone == "battlefield":
		return _battlefield_drop_action(legal, iid, target, source_seat, same_side)
	if zone == "leader_zone" or (kind == "leader" and zone != "battlefield"):
		if same_side and section in ["leader", "play", "units", "infrastructure", "player"]:
			return _find_leader_deploy_action(legal, source_seat)
		return {}
	if zone != "hand":
		return {}
	return _hand_drop_action(legal, cards, iid, kind, section, target, source_seat, same_side)


static func _battlefield_drop_action(
	legal: Array, iid: int, target: Dictionary, source_seat: int, same_side: bool
) -> Dictionary:
	var target_iid := int(target.get("instance_id", -1))
	var target_seat := int(target.get("seat", -1))
	if target_iid >= 0 and not same_side:
		var block := _find_block_action(legal, iid, target_iid, source_seat)
		if not block.is_empty():
			return block
	if not same_side and target_seat >= 0 and target_seat != source_seat:
		var attack := _find_attack_action(legal, iid, target_seat, source_seat)
		if not attack.is_empty():
			return attack
	if str(target.get("section", "")) == "play":
		return _find_ability_action_any(legal, iid, source_seat)
	return {}


static func _hand_drop_action(
	legal: Array,
	cards: Dictionary,
	iid: int,
	kind: String,
	section: String,
	target: Dictionary,
	source_seat: int,
	same_side: bool
) -> Dictionary:
	var action: Dictionary = {}
	if section == "play":
		action = _first_play_action(legal, iid, source_seat, kind)
	elif same_side and section == "units" and kind == "unit":
		action = _find_card_action(legal, "deploy_unit", iid, source_seat)
	elif same_side and section == "infrastructure" and kind == "infrastructure":
		action = _find_card_action(legal, "deploy_infrastructure", iid, source_seat)
	elif same_side and section == "operations" and kind == "operation":
		action = _find_card_action(legal, "set_operation", iid, source_seat)
	elif same_side and section in ["resources", "resource"]:
		action = _find_process_action(legal, iid, source_seat, str(target.get("resource_faction", "")))
	if action.is_empty() and kind == "directive":
		action = _find_target_action(legal, "play_directive", iid, source_seat, target, cards)
	return action


static func _accepted(action: Dictionary) -> Dictionary:
	return {"ok": true, "action": action, "message": ""}


static func _rejected(message: String) -> Dictionary:
	return {"ok": false, "action": {}, "message": message}


static func _actions_of_type_for_card(legal: Array, action_type: String, instance_id: int, seat: int) -> Array:
	var out: Array = []
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		if str(a.get("type", "")) != action_type:
			continue
		if seat >= 0 and int(a.get("actor", -1)) != seat:
			continue
		var raw_payload = a.get("payload", {})
		if not (raw_payload is Dictionary):
			continue
		if int((raw_payload as Dictionary).get("instance_id", -999999)) == instance_id:
			out.append(a)
	return out


static func _find_card_action(legal: Array, action_type: String, instance_id: int, seat: int) -> Dictionary:
	var actions := _actions_of_type_for_card(legal, action_type, instance_id, seat)
	return actions[0] if not actions.is_empty() else {}


static func _find_process_action(legal: Array, instance_id: int, seat: int, resource_faction: String) -> Dictionary:
	var actions := _actions_of_type_for_card(legal, "process_card", instance_id, seat)
	if actions.is_empty():
		return {}
	if resource_faction == "":
		return actions[0]
	for action in actions:
		var payload = (action as Dictionary).get("payload", {})
		if payload is Dictionary and str((payload as Dictionary).get("resource_faction", "")) == resource_faction:
			return action
	return {}


static func _find_leader_deploy_action(legal: Array, seat: int) -> Dictionary:
	for action in legal:
		if (
			action is Dictionary
			and str((action as Dictionary).get("type", "")) == "deploy_leader"
			and int((action as Dictionary).get("actor", -1)) == seat
		):
			return action
	return {}


static func _find_attack_action(legal: Array, instance_id: int, target_seat: int, seat: int) -> Dictionary:
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		if str(a.get("type", "")) != "declare_attackers" or int(a.get("actor", -1)) != seat:
			continue
		var raw_payload = a.get("payload", {})
		if not (raw_payload is Dictionary):
			continue
		var attackers = (raw_payload as Dictionary).get("attackers", [])
		if not (attackers is Array) or (attackers as Array).size() != 1:
			continue
		var entry = (attackers as Array)[0]
		if not (entry is Dictionary):
			continue
		if (
			int((entry as Dictionary).get("instance_id", -1)) == instance_id
			and int((entry as Dictionary).get("target_seat", -1)) == target_seat
		):
			return a
	return {}


static func _find_block_action(legal: Array, blocker_id: int, attacker_id: int, seat: int) -> Dictionary:
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		if str(a.get("type", "")) != "assign_blockers" or int(a.get("actor", -1)) != seat:
			continue
		var raw_payload = a.get("payload", {})
		if not (raw_payload is Dictionary):
			continue
		var assignments = (raw_payload as Dictionary).get("assignments", [])
		if not (assignments is Array) or (assignments as Array).size() != 1:
			continue
		var entry = (assignments as Array)[0]
		if not (entry is Dictionary):
			continue
		if (
			int((entry as Dictionary).get("blocker_instance_id", -1)) == blocker_id
			and int((entry as Dictionary).get("attacker_instance_id", -1)) == attacker_id
		):
			return a
	return {}


static func _find_ability_action(
	legal: Array, instance_id: int, target: Dictionary, cards: Dictionary, seat: int
) -> Dictionary:
	var candidates := _actions_of_type_for_card(legal, "activate_ability", instance_id, seat)
	if candidates.is_empty():
		return {}
	if str(target.get("section", "")) == "play":
		return _pick_auto_action(candidates)
	return _find_targeted_action(candidates, target, cards)


static func _find_ability_action_any(legal: Array, instance_id: int, seat: int) -> Dictionary:
	var candidates := _actions_of_type_for_card(legal, "activate_ability", instance_id, seat)
	if candidates.is_empty():
		return {}
	return _pick_auto_action(candidates)


static func _find_target_action(
	legal: Array, action_type: String, instance_id: int, seat: int, target: Dictionary, cards: Dictionary
) -> Dictionary:
	var candidates := _actions_of_type_for_card(legal, action_type, instance_id, seat)
	if candidates.is_empty():
		return {}
	return _find_targeted_action(candidates, target, cards)


static func _find_targeted_action(candidates: Array, target: Dictionary, cards: Dictionary) -> Dictionary:
	for action in candidates:
		if not (action is Dictionary):
			continue
		var raw_payload = (action as Dictionary).get("payload", {})
		if not (raw_payload is Dictionary):
			continue
		var targets = (raw_payload as Dictionary).get("targets", [])
		if not (targets is Array) or (targets as Array).is_empty():
			continue
		var all_match := true
		for entry in targets:
			if entry is Dictionary and (entry as Dictionary).is_empty():
				continue
			if not (entry is Dictionary) or not _entry_matches_target(entry as Dictionary, target, cards):
				all_match = false
				break
		if all_match:
			return action
	return {}


static func _find_targetless_action(candidates: Array) -> Dictionary:
	for action in candidates:
		if not (action is Dictionary):
			continue
		var raw_payload = (action as Dictionary).get("payload", {})
		if not (raw_payload is Dictionary):
			continue
		var targets = (raw_payload as Dictionary).get("targets", [])
		if not (targets is Array) or (targets as Array).is_empty():
			return action
	return {}


static func _pick_auto_action(candidates: Array) -> Dictionary:
	if candidates.is_empty():
		return {}
	for action in candidates:
		if not (action is Dictionary):
			continue
		var raw_payload = (action as Dictionary).get("payload", {})
		if not (raw_payload is Dictionary):
			continue
		var targets = (raw_payload as Dictionary).get("targets", [])
		if not (targets is Array) or (targets as Array).is_empty():
			return action
	return candidates[0] if candidates[0] is Dictionary else {}


static func _first_play_action(legal: Array, instance_id: int, seat: int, kind: String) -> Dictionary:
	var order: Array[String] = ["play_directive", "deploy_unit", "deploy_infrastructure", "set_operation"]
	if kind == "unit":
		order = ["deploy_unit", "process_card"]
	elif kind == "infrastructure":
		order = ["deploy_infrastructure", "process_card"]
	elif kind == "operation":
		order = ["set_operation", "process_card"]
	for action_type in order:
		var found := _find_card_action(legal, action_type, instance_id, seat)
		if not found.is_empty():
			return found
	return _find_process_action(legal, instance_id, seat, "")


static func _entry_matches_target(entry: Dictionary, target: Dictionary, cards: Dictionary) -> bool:
	if entry.has("seat"):
		return _seat_matches_target(int(entry.get("seat", -1)), target)
	if entry.has("instance_id"):
		var entry_iid := int(entry.get("instance_id", -1))
		var target_iid := int(target.get("instance_id", -1))
		if target_iid >= 0:
			return entry_iid == target_iid
		var card: Dictionary = cards.get(str(entry_iid), {}) if cards is Dictionary else {}
		if card.is_empty():
			return false
		return _card_matches_section(card, target)
	return false


static func _seat_matches_target(entry_seat: int, target: Dictionary) -> bool:
	var target_seat := int(target.get("seat", -1))
	if target_seat < 0 or entry_seat != target_seat:
		return false
	var section := str(target.get("section", ""))
	# Seat targets may be dropped on the player header or any section on that side.
	return (
		section
		in [
			"player",
			"play",
			"units",
			"infrastructure",
			"leader",
			"doctrine",
			"resources",
			"resource",
			"operations",
			"graveyard",
			"exile",
			"processing_zone",
		]
	)


static func _card_matches_section(card: Dictionary, target: Dictionary) -> bool:
	var target_seat := int(target.get("seat", -1))
	var card_seat := int(card.get("controller_seat", card.get("owner_seat", -1)))
	var section := str(target.get("section", ""))
	var card_zone := str(card.get("zone", ""))
	var card_kind := str(card.get("kind", ""))
	var matched := false
	if target_seat < 0 or card_seat == target_seat:
		match section:
			"units":
				matched = card_zone == "battlefield" and card_kind in ["unit", "leader"]
			"infrastructure":
				matched = card_zone == "battlefield" and card_kind == "infrastructure"
			"leader":
				matched = card_kind == "leader" and card_zone != "battlefield"
			"operations":
				matched = card_zone == "operation_zone" and card_kind == "operation"
			"graveyard":
				matched = card_zone == "graveyard"
			"exile":
				matched = card_zone == "exile"
			"processing_zone":
				matched = card_zone == "processing_zone"
			_:
				matched = false
	return matched


static func _failure_message(payload: Dictionary, target: Dictionary) -> String:
	var name := payload_name(payload)
	var view_name := str(target.get("label", "that target"))
	var message := "Cannot drop %s on %s." % [name, view_name]
	if str(payload.get("kind", "")) == KIND_DOCTRINE:
		message = "Cannot activate %s on %s. Drop it on a valid target or the Play zone." % [name, view_name]
		return message
	var card = payload.get("card", {})
	var card_dict: Dictionary = card if card is Dictionary else {}
	var zone := str(card_dict.get("zone", ""))
	var kind := str(card_dict.get("kind", ""))
	var target_section := str(target.get("section", ""))
	if zone == "hand" and target_section in ["resources", "resource"]:
		if kind != "unit":
			return "Only Unit cards can be turned into resources (processed)."
		return "Cannot process %s right now (only Units can be processed, once per turn)." % name
	if zone == "hand":
		if kind == "unit":
			message = "Drop %s on your Units section (or the Play zone)." % name
		elif kind == "infrastructure":
			message = "Drop %s on your Infrastructure section (or the Play zone)." % name
		elif kind == "operation":
			message = "Drop %s on your Operations section (or the Play zone)." % name
		elif kind == "directive":
			message = "Drop %s on a highlighted target or the Play zone." % name
	elif zone == "leader_zone":
		message = "Drop %s on your Leader section or the Play zone to deploy it." % name
	elif zone == "battlefield":
		message = "Cannot use %s on %s right now. Drag onto a valid target or into the Play zone." % [name, view_name]
	return message


static func _seat_for_side(prefix: String, view: Dictionary, human_seat: int) -> int:
	if prefix == PLAYER_SIDE:
		return human_seat
	var other := _other_seat(view, human_seat)
	return other if other >= 0 else 1


static func other_seat(view: Dictionary, human_seat: int) -> int:
	return _other_seat(view, human_seat)


static func _other_seat(view: Dictionary, human_seat: int) -> int:
	var raw_players = view.get("players", []) if view is Dictionary else []
	if raw_players is Array:
		for raw in raw_players:
			if raw is Dictionary and int((raw as Dictionary).get("seat", -1)) != human_seat:
				return int((raw as Dictionary).get("seat", -1))
	var viewer := int(view.get("viewer_seat", -1)) if view is Dictionary else -1
	if viewer >= 0 and viewer != human_seat:
		return viewer
	return 1


static func _zone_label(prefix: String, rest: String) -> String:
	var owner_text := "Your " if prefix == PLAYER_SIDE else "Opponent "
	var labels := {
		"player": owner_text.trim_suffix(" ") + " life/player",
		"leader": owner_text + "Leader section",
		"doctrine": owner_text + "Doctrine section",
		"resources": owner_text + "Resources",
		"piles": owner_text + "Zones",
		"graveyard": owner_text + "Graveyard",
		"exile": owner_text + "Exile",
		"processing_zone": owner_text + "Processed",
		"operations": owner_text + "Operations",
		"units": owner_text + "Units",
		"infrastructure": owner_text + "Infrastructure",
		"play": "Play zone",
	}
	if rest.begins_with("resource:"):
		return owner_text + rest.substr(rest.find(":") + 1).capitalize() + " resource"
	return str(labels.get(rest, owner_text + rest.capitalize()))
