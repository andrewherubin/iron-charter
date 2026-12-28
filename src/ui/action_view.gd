class_name UiActionView
extends RefCounted
## UI-only action filtering, labels, grouping, and target summaries (no rules).

const UiPresenter = preload("res://src/ui/ui_presenter.gd")

const CARD_KEYS_FOR_MATCH: Array[String] = [
	"instance_id",
	"blocker_instance_id",
	"attacker_instance_id",
]


static func actions_for_actor(legal: Array, seat: int) -> Array:
	var out: Array = []
	for action in legal:
		if action is Dictionary and int((action as Dictionary).get("actor", -1)) == seat:
			out.append(action)
	return out


static func without_type(actions: Array, action_type: String) -> Array:
	var out: Array = []
	for action in actions:
		if action is Dictionary and str((action as Dictionary).get("type", "")) != action_type:
			out.append(action)
	return out


## Seat that must act now: pending decision seat for triggers/abilities, current
## defender during blocks, attacker during combat resolution, else active seat.
static func deciding_seat(state) -> int:
	if state == null:
		return -1
	var raw_decisions = state.pending_decisions
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		var raw_first = (raw_decisions as Array)[0]
		if raw_first is Dictionary:
			return int((raw_first as Dictionary).get("seat", int(state.active_seat)))
	var pending: Dictionary = state.pending_decision if state.pending_decision is Dictionary else {}
	return deciding_seat_for_pending(pending, int(state.active_seat))


static func deciding_seats_for_pending(pending: Dictionary, active_seat: int) -> Array[int]:
	var seats: Array[int] = []
	if pending.is_empty():
		seats.append(active_seat)
		return seats
	if pending.has("kind") and not pending.has("type"):
		seats.append(int(pending.get("seat", active_seat)))
		return seats
	var ptype := str(pending.get("type", ""))
	if ptype in ["operation_trigger", "ability_trigger", "trigger_order"]:
		seats.append(int(pending.get("seat", active_seat)))
		return seats
	if ptype == "combat":
		var defenders = pending.get("pending_defenders", [])
		if str(pending.get("step", "")) == "blocks" and defenders is Array and not (defenders as Array).is_empty():
			for raw_defender in defenders as Array:
				seats.append(int(raw_defender))
			return seats
		seats.append(int(pending.get("attacker_seat", active_seat)))
		return seats
	seats.append(active_seat)
	return seats


static func deciding_seat_for_pending(pending: Dictionary, active_seat: int) -> int:
	var seats := deciding_seats_for_pending(pending, active_seat)
	return seats[0] if not seats.is_empty() else active_seat


static func can_seat_act_for_pending(pending: Dictionary, seat: int, active_seat: int) -> bool:
	return deciding_seats_for_pending(pending, active_seat).has(seat)


static func can_seat_act_for_view(view: Dictionary, seat: int) -> bool:
	if view.is_empty():
		return false
	var raw_decisions = view.get("pending_decisions", [])
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		var raw_first = (raw_decisions as Array)[0]
		if raw_first is Dictionary:
			return int((raw_first as Dictionary).get("seat", -1)) == seat
	var raw_pending = view.get("pending_decision", {})
	var pending: Dictionary = raw_pending if raw_pending is Dictionary else {}
	return can_seat_act_for_pending(pending, seat, int(view.get("active_seat", -1)))


static func pending_decision_for_view(view: Dictionary) -> Dictionary:
	if view.is_empty():
		return {}
	var raw_decisions = view.get("pending_decisions", [])
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		var raw_first = (raw_decisions as Array)[0]
		if raw_first is Dictionary:
			return raw_first
	var raw_pending = view.get("pending_decision", {})
	return raw_pending if raw_pending is Dictionary else {}


static func deciding_seat_for_view(view: Dictionary) -> int:
	if view.is_empty():
		return -1
	var raw_decisions = view.get("pending_decisions", [])
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		var raw_first = (raw_decisions as Array)[0]
		if raw_first is Dictionary:
			return int((raw_first as Dictionary).get("seat", int(view.get("active_seat", -1))))
	var raw_pending = view.get("pending_decision", {})
	var pending: Dictionary = raw_pending if raw_pending is Dictionary else {}
	return deciding_seat_for_pending(pending, int(view.get("active_seat", -1)))


static func card_name(cards: Dictionary, instance_id: int) -> String:
	var card: Dictionary = _card(cards, instance_id)
	var card_label := str(card.get("name", ""))
	return card_label if card_label != "" else "#%d" % instance_id


static func targets_summary(targets: Variant, cards: Dictionary) -> String:
	if not (targets is Array):
		return str(targets)
	var parts: Array[String] = []
	for target in targets:
		if not (target is Dictionary):
			parts.append(str(target))
			continue
		var td: Dictionary = target
		if td.is_empty():
			continue
		if td.has("seat"):
			parts.append("P%d" % int(td.get("seat", -1)))
		elif td.has("instance_id"):
			parts.append(card_name(cards, int(td.get("instance_id", -1))))
		else:
			parts.append(str(td))
	return ", ".join(parts)


static func action_label(
	action: Dictionary, cards: Dictionary, content: Dictionary, pending: Dictionary = {}
) -> String:
	var t := str(action.get("type", ""))
	var raw_payload = action.get("payload", {})
	var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
	var label := _base_label(t, payload, cards, content, pending)
	var extras: Array[String] = []
	if payload.has("targets"):
		var summary := targets_summary(payload.get("targets", []), cards)
		if summary != "":
			extras.append("targets: " + summary)
	if payload.has("payment"):
		var ps := UiPresenter.payment_summary(payload.get("payment", {}))
		if ps != "":
			extras.append("pay:" + ps)
	if not extras.is_empty():
		label += " " + " ".join(extras)
	return label


static func target_choice_label(
	action: Dictionary, cards: Dictionary, content: Dictionary, pending: Dictionary = {}
) -> String:
	var t := str(action.get("type", ""))
	var raw_payload = action.get("payload", {})
	var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
	if t == "declare_attackers":
		var attackers = payload.get("attackers", [])
		if attackers is Array and not attackers.is_empty() and attackers[0] is Dictionary:
			var target_seat := int((attackers[0] as Dictionary).get("target_seat", -1))
			return "Target P%d" % target_seat
	if t == "assign_blockers":
		var assignments = payload.get("assignments", [])
		if assignments is Array and not assignments.is_empty() and assignments[0] is Dictionary:
			var aid := int((assignments[0] as Dictionary).get("attacker_instance_id", -1))
			return "Block %s" % card_name(cards, aid)
	if payload.has("targets"):
		var summary := targets_summary(payload.get("targets", []), cards)
		if summary == "":
			return "Confirm"
		return "Target: " + summary
	return action_label(action, cards, content, pending)


static func group_label(actions: Array, cards: Dictionary, content: Dictionary, pending: Dictionary = {}) -> String:
	if actions.is_empty():
		return ""
	var first: Dictionary = actions[0] if actions[0] is Dictionary else {}
	var t := str(first.get("type", ""))
	var raw_payload = first.get("payload", {})
	var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
	var label := _base_label(t, payload, cards, content, pending)
	if payload.has("payment"):
		var ps := UiPresenter.payment_summary(payload.get("payment", {}))
		if ps != "":
			label += " pay:" + ps
	var needs_choice := payload.has("targets")
	if not needs_choice:
		for action in actions:
			if not (action is Dictionary):
				continue
			var raw_other = (action as Dictionary).get("payload", {})
			if raw_other is Dictionary and (raw_other as Dictionary).has("targets"):
				needs_choice = true
				break
	if (
		t
		in [
			"play_directive",
			"resolve_operation",
			"resolve_trigger",
			"activate_doctrine",
			"activate_ability",
			"declare_attackers",
			"assign_blockers",
		]
	):
		needs_choice = true
	if needs_choice:
		return "%s (choose target)" % label
	return label


static func action_matches_selected(
	action: Dictionary, selected_instance_id: int, selected_doctrine_seat: int = -1
) -> bool:
	if selected_doctrine_seat >= 0:
		return (
			str(action.get("type", "")) == "activate_doctrine"
			and int(action.get("actor", -1)) == selected_doctrine_seat
		)
	var raw_payload = action.get("payload", {})
	if not (raw_payload is Dictionary):
		return false
	var payload: Dictionary = raw_payload
	if int(payload.get("instance_id", -999999)) == selected_instance_id:
		return true
	if int(payload.get("operation_instance_id", -999999)) == selected_instance_id:
		return true
	for list_key in ["targets", "attackers", "assignments"]:
		var items = payload.get(list_key, null)
		if not (items is Array):
			continue
		for item in items:
			if item is Dictionary and _matches_instance_id(item as Dictionary, selected_instance_id):
				return true
	return false


static func _matches_instance_id(entry: Dictionary, selected_instance_id: int) -> bool:
	for key in CARD_KEYS_FOR_MATCH:
		if entry.has(key) and int(entry.get(key, -999999)) == selected_instance_id:
			return true
	return false


static func _base_label(
	t: String, payload: Dictionary, cards: Dictionary, content: Dictionary, pending: Dictionary
) -> String:
	var label_text := ""
	if t == "activate_ability":
		var iid := int(payload.get("instance_id", -1))
		var idx := int(payload.get("ability_index", -1))
		var ab_name := _ability_name(cards, content, iid, idx)
		label_text = "activate_ability %s / %s (#%d)" % [card_name(cards, iid), ab_name, idx]
	elif t == "resolve_trigger":
		label_text = _trigger_label(cards, content, pending)
	elif t == "order_triggers":
		label_text = _order_trigger_label(payload, cards, content, pending)
	elif t == "resolve_operation":
		var op_id := int(pending.get("instance_id", -1))
		label_text = ("resolve_operation" if op_id < 0 else "resolve_operation %s" % card_name(cards, op_id))
	elif t == "answer_decision":
		var kind := str(payload.get("decision_kind", pending.get("kind", "decision")))
		var response = payload.get("response", {})
		var response_dict: Dictionary = response if response is Dictionary else {}
		label_text = "Answer %s: %s" % [kind, response_summary(kind, pending, response_dict, cards)]
	elif t in ["decline_operation", "concede"]:
		label_text = t
	else:
		label_text = _default_action_label(t, payload, cards)
	return label_text


static func response_summary(kind: String, decision: Dictionary, response: Dictionary, cards: Dictionary) -> String:
	var raw_options = decision.get("options", [])
	var options: Array = raw_options if raw_options is Array else []
	var summary := JSON.stringify(response)
	if kind == "confirm":
		summary = "Yes" if bool(response.get("accepted", false)) else "No"
	elif kind == "pay_cost":
		if not bool(response.get("pay", false)):
			return "Decline"
		var cost_parts := UiPresenter.friendly_cost_components(decision.get("cost", {}))
		summary = "Pay" if cost_parts.is_empty() else "Pay — " + " + ".join(cost_parts)
	elif kind == "choose_cards" or kind == "hidden_zone_search":
		summary = _choose_cards_summary(response, options, cards)
	elif kind == "choose_targets":
		summary = targets_summary(response.get("targets", []), cards)
	elif kind == "choose_mode":
		summary = _choose_mode_summary(response, options)
	elif kind == "order_items":
		summary = _order_items_summary(response, options)
	return summary


static func _choose_cards_summary(response: Dictionary, options: Array, cards: Dictionary) -> String:
	var parts: Array[String] = []
	var raw_ids = response.get("instance_ids", [])
	if raw_ids is Array:
		for raw_id in raw_ids as Array:
			var iid := int(raw_id)
			var label := ""
			for raw_option in options:
				if raw_option is Dictionary and int((raw_option as Dictionary).get("instance_id", -2)) == iid:
					label = str((raw_option as Dictionary).get("label", ""))
					break
			if label == "":
				label = card_name(cards, iid)
			parts.append(label)
	return "Decline" if parts.is_empty() else ", ".join(parts)


static func _choose_mode_summary(response: Dictionary, options: Array) -> String:
	if response.has("option_id"):
		var option_id := str(response.get("option_id", ""))
		for raw_option in options:
			if raw_option is Dictionary and str((raw_option as Dictionary).get("option_id", "")) == option_id:
				return str((raw_option as Dictionary).get("label", option_id))
		return option_id
	if response.has("mode"):
		var mode_value := int(response.get("mode", -1))
		for raw_option2 in options:
			if raw_option2 is Dictionary and int((raw_option2 as Dictionary).get("mode", -99)) == mode_value:
				return str((raw_option2 as Dictionary).get("label", str(mode_value)))
		return str(mode_value)
	return "Mode"


static func _order_items_summary(response: Dictionary, options: Array) -> String:
	var order_parts: Array[String] = []
	var raw_order = response.get("order", [])
	if raw_order is Array:
		for raw_entry in raw_order as Array:
			var label := ""
			if raw_entry is String:
				label = str(raw_entry)
				for raw_option in options:
					if raw_option is Dictionary and str((raw_option as Dictionary).get("option_id", "")) == label:
						label = str((raw_option as Dictionary).get("label", label))
						break
			else:
				var idx := int(raw_entry)
				if idx >= 0 and idx < options.size() and options[idx] is Dictionary:
					label = str((options[idx] as Dictionary).get("label", "#%d" % idx))
				else:
					label = "#%d" % idx
			order_parts.append(label)
	return " > ".join(order_parts)


static func _trigger_label(cards: Dictionary, content: Dictionary, pending: Dictionary) -> String:
	var source_id := int(pending.get("source_instance_id", -1))
	var ability_index := int(pending.get("ability_index", -1))
	if source_id < 0 and ability_index < 0:
		return "resolve_trigger"
	var src := "trigger" if source_id < 0 else card_name(cards, source_id)
	if ability_index < 0:
		return "resolve_trigger %s" % src
	var ab_name := _ability_name(cards, content, source_id, ability_index)
	return "resolve_trigger %s / %s (#%d)" % [src, ab_name, ability_index]


static func _order_trigger_label(
	payload: Dictionary, cards: Dictionary, content: Dictionary, pending: Dictionary
) -> String:
	var index := int(payload.get("trigger_index", -1))
	var info: Dictionary = {}
	for raw in pending.get("triggers", []):
		if raw is Dictionary and int((raw as Dictionary).get("index", -1)) == index:
			info = raw
			break
	if info.is_empty():
		return "order_triggers #%d" % index
	var trigger_raw := str(info.get("trigger", ""))
	var trigger_text := trigger_raw.replace("_", " ")
	var source_id := int(info.get("source_instance_id", -1))
	if str(info.get("source_kind", "")) == "operation":
		return "Resolve next: Operation %s (%s)" % [card_name(cards, source_id), trigger_text]
	var ab_name := _ability_name(cards, content, source_id, int(info.get("ability_index", -1)))
	return "Resolve next: %s - %s (%s)" % [card_name(cards, source_id), ab_name, trigger_text]


static func _default_action_label(t: String, payload: Dictionary, cards: Dictionary) -> String:
	var parts: Array[String] = [t]
	if payload.has("instance_id"):
		var iid := int(payload.get("instance_id", -1))
		var c := _card(cards, iid)
		var cost := UiPresenter.cost_summary(c.get("cost", {}))
		var cname := card_name(cards, iid)
		parts.append("%s [%s]" % [cname, cost] if cost != "" else cname)
	if payload.has("resource_faction"):
		parts.append("->%s" % str(payload.get("resource_faction", "")))
	if payload.has("operation_instance_id"):
		var oid := int(payload.get("operation_instance_id", -1))
		parts.append("op:" + card_name(cards, oid))
	if payload.has("attackers"):
		parts.append("attackers=" + _attackers_summary(payload.get("attackers", []), cards))
	return " ".join(parts)


static func _attackers_summary(attackers: Variant, cards: Dictionary) -> String:
	if not (attackers is Array):
		return str(attackers)
	var parts: Array[String] = []
	for entry in attackers:
		if entry is Dictionary:
			var e: Dictionary = entry
			var iid := int(e.get("instance_id", -1))
			parts.append("%s->P%d" % [card_name(cards, iid), int(e.get("target_seat", -1))])
		else:
			parts.append(str(entry))
	return "[" + ", ".join(parts) + "]"


static func _ability_name(cards: Dictionary, content: Dictionary, instance_id: int, ability_index: int) -> String:
	var card := _card(cards, instance_id)
	var abilities = card.get("abilities", [])
	if abilities is Array and ability_index >= 0 and ability_index < abilities.size():
		var ab = abilities[ability_index]
		if ab is Dictionary:
			var n := str((ab as Dictionary).get("name", ""))
			if n != "":
				return n
	var def := _content_def(content, card, str(card.get("card_id", "")))
	var def_abilities = def.get("abilities", []) if def is Dictionary else []
	if def_abilities is Array and ability_index >= 0 and ability_index < def_abilities.size():
		var def_ab = def_abilities[ability_index]
		if def_ab is Dictionary:
			var n2 := str((def_ab as Dictionary).get("name", ""))
			if n2 != "":
				return n2
	return "ability #%d" % ability_index


static func _card(cards: Dictionary, instance_id: int) -> Dictionary:
	var raw = cards.get(str(instance_id), {})
	return raw if raw is Dictionary else {}


static func _content_def(content: Dictionary, card: Dictionary, card_id: String) -> Dictionary:
	if str(card.get("kind", "")) == "leader":
		var leaders = content.get("leaders_by_id", {})
		if leaders is Dictionary and (leaders as Dictionary).has(card_id):
			var leader_def = (leaders as Dictionary)[card_id]
			return leader_def if leader_def is Dictionary else {}
	var cards_by_id = content.get("cards_by_id", {})
	if cards_by_id is Dictionary and (cards_by_id as Dictionary).has(card_id):
		var card_def = (cards_by_id as Dictionary)[card_id]
		return card_def if card_def is Dictionary else {}
	return {}
