class_name BalanceMetrics
extends RefCounted
## Extracts balance telemetry from a completed match's public event log.
## Used by BalanceSuite/reporting and balance-focused tests; never feeds rules decisions.

const CARD_FIELDS: Array[String] = [
	"drawn",
	"played",
	"processed",
	"destroyed",
	"sacrificed",
	"discarded",
	"abilities_activated",
	"triggers_resolved",
	"operations_resolved",
	"exiled",
]

const COUNTER_KEYS: Array[String] = [
	"draws",
	"processed",
	"attackers_declared",
	"attacker_count",
	"blockers_assigned",
	"damage_to_players",
	"damage_to_units",
	"units_destroyed",
	"permanents_destroyed",
	"leaders_left_battlefield",
	"units_sacrificed",
	"permanents_sacrificed",
	"leaders_sacrificed",
	"life_gained",
	"life_lost",
	"capacity_gained",
	"capacity_lost",
	"generic_capacity_gained",
	"operations_resolved",
	"operations_consumed",
	"abilities_activated",
	"triggers_resolved",
	"doctrines_activated",
	"eliminations",
	"eliminations_life_zero",
	"eliminations_empty_deck",
	"eliminations_empty_deck_draw",
	"eliminations_concede",
	"eliminations_other",
	"tokens_created",
	"shield_gained",
	"shield_absorbed",
	"debt_added",
	"debt_paid",
	"debt_forgiven",
	"units_pinned",
	"cards_recovered",
	"cards_entered_graveyard",
	"graveyard_triggers_resolved",
	"cards_reclaimed",
	"cards_exiled",
	"cards_blinked",
	"cards_returned_from_exile",
	"tokens_exiled",
	"exile_on_death_granted",
]


static func new_counters() -> Dictionary:
	var counters := {}
	for key in COUNTER_KEYS:
		counters[key] = 0
	return counters


static func summarize(engine) -> Dictionary:
	var card_stats_by_seat: Dictionary = {}
	var ability_stats_by_seat: Dictionary = {}
	var doctrine_stats_by_seat: Dictionary = {}
	var trigger_counts_by_seat: Dictionary = {}
	var counters: Dictionary = new_counters()
	var counters_by_seat: Dictionary = {}
	for raw_event in engine.event_log:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		var etype := str(ev.get("type", ""))
		var payload: Dictionary = ev.get("payload", {}) if ev.get("payload", {}) is Dictionary else {}
		var actor := int(ev.get("actor", -1))
		match etype:
			"card_drawn":
				_count(counters, counters_by_seat, actor, "draws")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "drawn")
			"unit_deployed", "infrastructure_deployed", "directive_played", "operation_set", "leader_deployed":
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "played")
			"card_processed":
				_count(counters, counters_by_seat, actor, "processed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "processed")
			"unit_destroyed":
				_count(counters, counters_by_seat, actor, "units_destroyed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "destroyed")
			"permanent_destroyed":
				_count(counters, counters_by_seat, actor, "permanents_destroyed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "destroyed")
			"unit_sacrificed":
				_count(counters, counters_by_seat, actor, "units_sacrificed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "sacrificed")
			"permanent_sacrificed":
				_count(counters, counters_by_seat, actor, "permanents_sacrificed")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "sacrificed")
			"leader_left_battlefield":
				var reason := str(payload.get("reason", ""))
				if reason == "destroyed" or reason == "sacrificed":
					_count(counters, counters_by_seat, actor, "leaders_left_battlefield")
					if reason == "sacrificed":
						_count(counters, counters_by_seat, actor, "leaders_sacrificed")
						_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "sacrificed")
					else:
						_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "destroyed")
			"attackers_declared":
				_count(counters, counters_by_seat, actor, "attackers_declared")
				var declarations = payload.get("declarations", [])
				if declarations is Array:
					_count(counters, counters_by_seat, actor, "attacker_count", (declarations as Array).size())
			"blockers_assigned":
				var assignments = payload.get("assignments", [])
				if assignments is Array:
					_count(counters, counters_by_seat, actor, "blockers_assigned", (assignments as Array).size())
			"combat_damage_to_player":
				_count(counters, counters_by_seat, actor, "damage_to_players", int(payload.get("damage", 0)))
			"effect_damage_to_player":
				_count(counters, counters_by_seat, actor, "damage_to_players", int(payload.get("amount", 0)))
			"combat_damage_to_unit", "effect_damage_to_unit":
				_count(
					counters,
					counters_by_seat,
					actor,
					"damage_to_units",
					int(payload.get("damage", payload.get("amount", 0)))
				)
			"life_gained":
				_count(counters, counters_by_seat, actor, "life_gained", int(payload.get("amount", 0)))
			"life_lost":
				_count(counters, counters_by_seat, actor, "life_lost", int(payload.get("amount", 0)))
			"tokens_created":
				_count(counters, counters_by_seat, actor, "tokens_created", int(payload.get("count", 0)))
			"shield_gained":
				_count(counters, counters_by_seat, actor, "shield_gained", int(payload.get("amount", 0)))
			"shield_absorbed":
				# Attribute absorbed damage to the shielded victim, not the source.
				var shielded_seat := int(payload.get("target_seat", actor))
				_count(counters, counters_by_seat, shielded_seat, "shield_absorbed", int(payload.get("amount", 0)))
			"debt_added":
				_count(counters, counters_by_seat, actor, "debt_added", int(payload.get("amount", 0)))
			"debt_collected":
				_count(counters, counters_by_seat, actor, "debt_paid", int(payload.get("paid", 0)))
				_count(counters, counters_by_seat, actor, "debt_forgiven", int(payload.get("unpaid", 0)))
			"unit_pinned":
				_count(counters, counters_by_seat, actor, "units_pinned")
			"card_recovered":
				_count(counters, counters_by_seat, actor, "cards_recovered")
			"card_entered_graveyard":
				_count(counters, counters_by_seat, actor, "cards_entered_graveyard")
			"card_exiled":
				var reason := str(payload.get("reason", ""))
				if bool(payload.get("token", false)):
					_count(counters, counters_by_seat, actor, "tokens_exiled")
				elif reason == "blink":
					_count(counters, counters_by_seat, actor, "cards_blinked")
				else:
					_count(counters, counters_by_seat, actor, "cards_exiled")
					_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "exiled")
			"card_returned_from_exile":
				_count(counters, counters_by_seat, actor, "cards_returned_from_exile")
			"exile_on_death_granted":
				_count(counters, counters_by_seat, actor, "exile_on_death_granted")
			"resource_capacity_gained":
				var gained := int(payload.get("amount", 0))
				_count(counters, counters_by_seat, actor, "capacity_gained", gained)
				if str(payload.get("faction", "")) == "generic":
					_count(counters, counters_by_seat, actor, "generic_capacity_gained", gained)
			"resource_capacity_lost":
				_count(counters, counters_by_seat, actor, "capacity_lost", int(payload.get("amount", 0)))
			"card_discarded_random":
				var discard_seat := int(payload.get("seat", actor))
				_card_add(card_stats_by_seat, discard_seat, str(payload.get("card_id", "")), "discarded")
			"card_reclaimed":
				_count(counters, counters_by_seat, actor, "cards_reclaimed")
			"operation_resolved":
				_count(counters, counters_by_seat, actor, "operations_resolved")
				_count(counters, counters_by_seat, actor, "triggers_resolved")
				_trigger_count(trigger_counts_by_seat, actor, str(payload.get("trigger", "")))
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "triggers_resolved")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "operations_resolved")
			"operation_consumed":
				_count(counters, counters_by_seat, actor, "operations_consumed")
			"ability_activated":
				_count(counters, counters_by_seat, actor, "abilities_activated")
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "abilities_activated")
				_ability_add(ability_stats_by_seat, actor, payload, "activated")
			"ability_trigger_resolved":
				_count(counters, counters_by_seat, actor, "triggers_resolved")
				if str(payload.get("source_zone", "")) == "graveyard":
					_count(counters, counters_by_seat, actor, "graveyard_triggers_resolved")
				_trigger_count(trigger_counts_by_seat, actor, str(payload.get("trigger", "")))
				_card_add(card_stats_by_seat, actor, str(payload.get("card_id", "")), "triggers_resolved")
				_ability_add(ability_stats_by_seat, actor, payload, "triggered")
			"doctrine_activated":
				_count(counters, counters_by_seat, actor, "doctrines_activated")
				var doctrine_id := str(payload.get("doctrine_id", ""))
				if doctrine_id != "" and actor >= 0:
					var seat_docs: Dictionary = _seat_bucket(doctrine_stats_by_seat, actor)
					seat_docs[doctrine_id] = int(seat_docs.get(doctrine_id, 0)) + 1
			"player_eliminated":
				var elim_seat := int(payload.get("seat", actor))
				_count(counters, counters_by_seat, elim_seat, "eliminations")
				var elim_reason := str(payload.get("reason", ""))
				if elim_reason == "life_zero":
					_count(counters, counters_by_seat, elim_seat, "eliminations_life_zero")
				elif elim_reason == "empty_deck":
					_count(counters, counters_by_seat, elim_seat, "eliminations_empty_deck")
				elif elim_reason == "empty_deck_draw":
					_count(counters, counters_by_seat, elim_seat, "eliminations_empty_deck_draw")
				else:
					_count(counters, counters_by_seat, elim_seat, "eliminations_other")
			"player_conceded":
				_count(counters, counters_by_seat, actor, "eliminations")
				_count(counters, counters_by_seat, actor, "eliminations_concede")
			_:
				pass
	return {
		"card_stats_by_seat": card_stats_by_seat,
		"ability_stats_by_seat": ability_stats_by_seat,
		"doctrine_stats_by_seat": doctrine_stats_by_seat,
		"trigger_counts_by_seat": trigger_counts_by_seat,
		"counters": counters,
		"counters_by_seat": counters_by_seat,
	}


static func empty_card_stats() -> Dictionary:
	var entry := {"id": ""}
	for field in CARD_FIELDS:
		entry[field] = 0
	return entry


static func empty_ability_stats(card_id: String, ability_index: int) -> Dictionary:
	return {
		"card_id": card_id,
		"ability_index": ability_index,
		"activations": 0,
		"triggers_resolved": 0,
	}


static func _count(counters: Dictionary, counters_by_seat: Dictionary, seat: int, key: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	counters[key] = int(counters.get(key, 0)) + amount
	if seat < 0:
		return
	var seat_key := str(seat)
	if not counters_by_seat.has(seat_key):
		counters_by_seat[seat_key] = new_counters()
	var sc: Dictionary = counters_by_seat[seat_key]
	sc[key] = int(sc.get(key, 0)) + amount


static func _seat_bucket(by_seat: Dictionary, seat: int) -> Dictionary:
	var seat_key := str(seat)
	if not by_seat.has(seat_key):
		by_seat[seat_key] = {}
	return by_seat[seat_key]


static func _card_add(card_stats_by_seat: Dictionary, seat: int, card_id: String, field: String) -> void:
	if card_id == "" or seat < 0:
		return
	var seat_cards: Dictionary = _seat_bucket(card_stats_by_seat, seat)
	if not seat_cards.has(card_id):
		var entry := empty_card_stats()
		entry["id"] = card_id
		seat_cards[card_id] = entry
	var card_entry: Dictionary = seat_cards[card_id]
	card_entry[field] = int(card_entry.get(field, 0)) + 1


static func _ability_add(ability_stats_by_seat: Dictionary, seat: int, payload: Dictionary, kind: String) -> void:
	if seat < 0:
		return
	var card_id := str(payload.get("card_id", ""))
	var ability_index := int(payload.get("ability_index", -1))
	if card_id == "" and ability_index < 0:
		return
	var seat_abilities: Dictionary = _seat_bucket(ability_stats_by_seat, seat)
	var key := "%s#%d" % [card_id, ability_index]
	if not seat_abilities.has(key):
		seat_abilities[key] = empty_ability_stats(card_id, ability_index)
	var entry: Dictionary = seat_abilities[key]
	if kind == "activated":
		entry["activations"] = int(entry.get("activations", 0)) + 1
	else:
		entry["triggers_resolved"] = int(entry.get("triggers_resolved", 0)) + 1


static func _trigger_count(trigger_counts_by_seat: Dictionary, seat: int, trigger: String) -> void:
	if trigger == "" or seat < 0:
		return
	var seat_triggers: Dictionary = _seat_bucket(trigger_counts_by_seat, seat)
	seat_triggers[trigger] = int(seat_triggers.get(trigger, 0)) + 1


static func player_roles(engine) -> Array:
	var roles: Array = []
	for raw_player in engine.state.players:
		if not (raw_player is Dictionary):
			continue
		var player: Dictionary = raw_player
		var seat := int(player.get("seat", -1))
		var leader_id := int(player.get("leader", {}).get("instance_id", -1))
		var leader_card: Dictionary = engine.state.card_instances.get(str(leader_id), {})
		if leader_card.is_empty():
			# Elimination clears zones/leader.instance_id; recover the owner's leader
			# card so post-match telemetry still attributes eliminated seats.
			for raw_card in engine.state.card_instances.values():
				if (
					raw_card is Dictionary
					and str((raw_card as Dictionary).get("kind", "")) == "leader"
					and int((raw_card as Dictionary).get("owner_seat", -1)) == seat
				):
					leader_card = raw_card
					break
		(
			roles
			. append(
				{
					"seat": seat,
					"team": str(player.get("team", "")),
					"name": str(player.get("name", "")),
					"faction": str(player.get("primary_faction", "")),
					"secondary_faction": str(player.get("secondary_faction", "")),
					"leader": str(leader_card.get("card_id", "")),
					"doctrine": str(player.get("doctrine", {}).get("id", "")),
				}
			)
		)
	return roles
