class_name UiDecisionModal
extends RefCounted
## RESET-22 reusable generic decision modal model (UI only; no rules).
## Consumes owner-projected PlayerView pending decisions/legal responses and
## builds answer_decision actions. Opponent markers fail closed to a neutral notice.

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")

const KIND_LABELS := {
	"choose_cards": "Choose Cards",
	"choose_mode": "Choose Mode",
	"choose_targets": "Choose Targets",
	"confirm": "Confirm",
	"pay_cost": "Pay Cost",
	"order_items": "Order Items",
	"hidden_zone_search": "Deck Selection",
}


static func answer_action(decision: Dictionary, response: Dictionary) -> Dictionary:
	return {
		"actor": int(decision.get("seat", -1)),
		"type": "answer_decision",
		"payload":
		{
			"decision_id": int(decision.get("decision_id", 0)),
			"decision_kind": str(decision.get("kind", "")),
			"response": response.duplicate(true),
		},
	}


static func kind_label(kind: String) -> String:
	if KIND_LABELS.has(kind):
		return str(KIND_LABELS[kind])
	if kind == "":
		return "Decision"
	return kind.replace("_", " ").capitalize()


static func is_canonical_decision(decision: Dictionary) -> bool:
	return not decision.is_empty() and decision.has("kind") and not decision.has("type")


static func is_owner_decision(decision: Dictionary, seat: int) -> bool:
	if not is_canonical_decision(decision):
		return false
	return int(decision.get("seat", -1)) == seat


## One button entry per legal response offered by the owner projection.
static func response_entries(decision: Dictionary, cards: Dictionary = {}) -> Array:
	var entries: Array = []
	if not is_canonical_decision(decision):
		return entries
	var kind := str(decision.get("kind", ""))
	var raw_responses = decision.get("legal_responses", [])
	if not (raw_responses is Array):
		return entries
	for raw_response in raw_responses as Array:
		if not (raw_response is Dictionary):
			continue
		var response: Dictionary = raw_response
		(
			entries
			. append(
				{
					"label": UiActionView.response_summary(kind, decision, response, cards),
					"response": response,
					"action": answer_action(decision, response),
				}
			)
		)
	return entries


static func cost_lines(cost: Variant) -> Array[String]:
	return UiPresenter.friendly_cost_components(cost)


static func prompt_text(decision: Dictionary) -> String:
	var prompt_value := str(decision.get("prompt", "")).strip_edges()
	if prompt_value != "":
		return prompt_value
	return kind_label(str(decision.get("kind", "decision")))


static func instructions_for(decision: Dictionary) -> String:
	var kind := str(decision.get("kind", ""))
	var min_count := maxi(0, int(decision.get("min", 0)))
	var max_count := maxi(min_count, int(decision.get("max", min_count)))
	var optional := bool(decision.get("optional", false))
	var text := "Choose a legal response."
	if kind == "choose_cards":
		if max_count <= 1 and min_count <= 1:
			text = (
				"Choose a card from your hand or a public zone, or decline."
				if optional
				else "Choose a card from your hand or a public zone."
			)
		elif optional:
			text = "Choose up to %d cards from your hand or public zones, or decline." % max_count
		else:
			text = "Choose %d–%d cards from your hand or public zones." % [min_count, max_count]
	elif kind == "choose_mode":
		text = "Choose one mode."
	elif kind == "choose_targets":
		if max_count <= 1 and min_count <= 1:
			text = "Choose a target, or decline." if optional else "Choose a target."
		elif optional:
			text = "Choose up to %d targets, or decline." % max_count
		else:
			text = "Choose %d–%d targets." % [min_count, max_count]
	elif kind == "confirm":
		text = "Confirm or decline."
	elif kind == "pay_cost":
		text = "Pay the cost to continue, or decline."
	elif kind == "order_items":
		text = "Choose the order these items resolve in."
	elif kind == "hidden_zone_search":
		var context: Dictionary = decision.get("context", {}) if decision.get("context", {}) is Dictionary else {}
		var mode := str(context.get("mode", ""))
		if mode == "look_top_select":
			text = "Choose up to %d card(s) from the top of your deck to put into your hand, or take none." % max_count
		elif mode == "search_deck":
			text = "Choose up to %d card(s) from your deck to reveal and put into your hand, or take none." % max_count
		else:
			text = "Choose up to %d card(s) from your private deck selection, or take none." % max_count
	return text


## Complete modal view model for the active canonical decision (owner vs opponent-neutral).
static func modal_model(view: Dictionary, seat: int, cards: Dictionary = {}, _content: Dictionary = {}) -> Dictionary:
	var model := {
		"visible": false,
		"pending": false,
		"legacy": false,
		"owner": false,
		"neutral": false,
		"decision_id": 0,
		"kind": "",
		"kind_label": "",
		"title": "",
		"prompt": "",
		"instructions": "",
		"notice": "",
		"options": [],
		"order_options": [],
		"entries": [],
		"cost_lines": [],
		"min": 0,
		"max": 0,
		"optional": false,
	}
	var decision: Dictionary = UiActionView.pending_decision_for_view(view)
	if decision.is_empty():
		return model
	model["pending"] = true
	if not is_canonical_decision(decision):
		model["legacy"] = true
		return model
	var kind := str(decision.get("kind", ""))
	if not is_owner_decision(decision, seat):
		model["visible"] = true
		model["neutral"] = true
		model["decision_id"] = int(decision.get("decision_id", 0))
		model["kind"] = kind
		model["kind_label"] = kind_label(kind)
		model["title"] = "OPPONENT DECIDING"
		model["prompt"] = "Opponent is resolving %s." % kind_label(kind)
		model["notice"] = "Waiting for opponent to answer (decision pending)."
		return model
	var resolved_cards: Dictionary = cards
	if resolved_cards.is_empty():
		resolved_cards = UiBoardView.card_lookup(view)
	var options := _option_lines(decision, resolved_cards)
	var cost := cost_lines(decision.get("cost", {})) if decision.has("cost") else cost_lines([])
	model["visible"] = true
	model["owner"] = true
	model["decision_id"] = int(decision.get("decision_id", 0))
	model["kind"] = kind
	model["kind_label"] = kind_label(kind)
	model["title"] = "DECISION REQUIRED"
	model["prompt"] = prompt_text(decision)
	model["instructions"] = instructions_for(decision)
	model["options"] = options
	model["order_options"] = order_options(decision) if kind == "order_items" else []
	model["entries"] = response_entries(decision, resolved_cards)
	model["cost_lines"] = cost
	model["min"] = int(decision.get("min", 0))
	model["max"] = int(decision.get("max", model["min"]))
	model["optional"] = bool(decision.get("optional", false))
	return model


## Neutral opponent-pending notice for non-owner viewers; empty when the viewer owns it or none pending.
static func opponent_notice(view: Dictionary, seat: int) -> Dictionary:
	var decision: Dictionary = UiActionView.pending_decision_for_view(view)
	if decision.is_empty() or not is_canonical_decision(decision):
		return {}
	if is_owner_decision(decision, seat):
		return {}
	var kind := str(decision.get("kind", ""))
	return {
		"pending": true,
		"neutral": true,
		"decision_id": int(decision.get("decision_id", 0)),
		"kind": kind,
		"kind_label": kind_label(kind),
		"title": "OPPONENT DECIDING",
		"text": "Opponent is resolving %s. Waiting for their response..." % kind_label(kind),
	}


static func order_options(decision: Dictionary) -> Array:
	var out: Array = []
	var raw_options = decision.get("options", [])
	if not (raw_options is Array):
		return out
	var options: Array = raw_options
	for i in range(options.size()):
		var raw_option = options[i]
		var label := ""
		var option_id := ""
		if raw_option is Dictionary:
			var option: Dictionary = raw_option
			label = str(option.get("label", "")).strip_edges()
			option_id = str(option.get("option_id", ""))
			if label == "" and option_id == "" and option.has("item_index"):
				option_id = str(int(option.get("item_index", i)))
		elif raw_option is String:
			label = str(raw_option)
		if option_id == "":
			option_id = str(i)
		if label == "":
			label = "%s %d" % [kind_label("order_items"), i + 1]
		out.append({"index": i, "option_id": option_id, "label": label})
	return out


static func reorder_indices(order: Array, index: int, delta: int) -> Array:
	var out: Array = order.duplicate()
	var target := index + delta
	if index < 0 or target < 0 or index >= out.size() or target >= out.size():
		return out
	var moved = out[index]
	out[index] = out[target]
	out[target] = moved
	return out


static func _option_lines(decision: Dictionary, cards: Dictionary) -> Array:
	var out: Array = []
	var kind := str(decision.get("kind", ""))
	var raw_options = decision.get("options", [])
	if not (raw_options is Array):
		return out
	var options: Array = raw_options
	for i in range(options.size()):
		var raw_option = options[i]
		if not (raw_option is Dictionary):
			if raw_option is String:
				out.append({"index": i, "label": str(raw_option), "zone_label": ""})
			continue
		var option: Dictionary = raw_option
		var label := str(option.get("label", "")).strip_edges()
		var zone_label := ""
		if label == "":
			if kind == "choose_cards" or kind == "hidden_zone_search":
				label = _card_option_label(option, cards)
				zone_label = _zone_label(str(option.get("zone", "")))
			elif kind == "choose_targets":
				label = UiActionView.targets_summary([option.get("target", {})], cards)
			elif kind == "choose_mode":
				label = str(option.get("option_id", "Mode %d" % i))
			elif kind == "order_items":
				label = str(option.get("option_id", "Item %d" % (i + 1)))
			else:
				label = str(option.get("option_id", "Option %d" % (i + 1)))
		if zone_label == "" and option.has("zone"):
			zone_label = _zone_label(str(option.get("zone", "")))
		if label == "":
			label = "Option %d" % (i + 1)
		(
			out
			. append(
				{
					"index": i,
					"option_id": str(option.get("option_id", "")),
					"instance_id": int(option.get("instance_id", -1)),
					"zone": str(option.get("zone", "")),
					"zone_label": zone_label,
					"label": label,
				}
			)
		)
	return out


static func _card_option_label(option: Dictionary, cards: Dictionary) -> String:
	var label := str(option.get("name", option.get("card_id", ""))).strip_edges()
	if label != "":
		return label
	var iid := int(option.get("instance_id", -1))
	var raw_card = cards.get(str(iid), null)
	if raw_card is Dictionary and str((raw_card as Dictionary).get("name", "")) != "":
		return str((raw_card as Dictionary).get("name", ""))
	if iid >= 0:
		return "#%d" % iid
	return "Card"


static func _zone_label(zone: String) -> String:
	var labels := {
		"hand": "hand",
		"battlefield": "battlefield",
		"graveyard": "graveyard",
		"exile": "exile",
		"processing_zone": "processing zone",
		"operation_zone": "operations",
		"deck": "deck",
		"leader_zone": "leader zone",
	}
	var label := str(labels.get(zone, zone.replace("_", " ") if zone != "" else ""))
	return label
