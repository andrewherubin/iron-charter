class_name EventEmittersCombat
extends RefCounted
## Canonical combat, damage, life, resource, exile, graveyard, and ability emitters (RESET-13).


static func _seats(engine) -> Array:
	return EventContext.alive_seats(engine)


static func emit_attack_declared(engine, events: Array, actor: int, declarations: Array) -> void:
	var canonical_declarations: Variant = GameState.canonicalize(declarations)
	(
		EventContext
		. emit(
			engine,
			events,
			"attack_declared",
			{
				"actor_seat": actor,
				"subject": actor,
				"subject_kind": "player",
				"source": null,
				"controller": actor,
				"amount": declarations.size(),
				"context": {"attacker_seat": actor, "declarations": declarations},
				"legacy": {"attacker_seat": actor, "declarations": canonical_declarations},
				"trigger_context": {"attacker_seat": actor, "declarations": declarations.duplicate(true)},
				"trigger_seats": [actor],
			}
		)
	)


static func emit_unit_attacks(
	engine, events: Array, actor: int, attacker_id: int, attacker_card_id: String, target_id: int, declarations: Array
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_attacks",
			{
				"actor_seat": actor,
				"subject": attacker_id,
				"subject_kind": "card",
				"source": attacker_id,
				"controller": actor,
				"amount": 1,
				"context":
				{
					"defending_player": target_id,
					"target_seat": target_id,
					"attacker_seat": actor,
					"card_id": attacker_card_id,
				},
				"legacy":
				{
					"instance_id": attacker_id,
					"card_id": attacker_card_id,
					"attacker_instance_id": attacker_id,
					"target_seat": target_id,
					"defending_seat": target_id,
					"attacker_seat": actor,
				},
				"trigger_context":
				{
					"instance_id": attacker_id,
					"card_id": attacker_card_id,
					"attacker_instance_id": attacker_id,
					"target_seat": target_id,
					"defending_seat": target_id,
					"defending_player": target_id,
					"attacker_seat": actor,
					"declarations": declarations.duplicate(true),
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_attacked(engine, events: Array, actor: int, target_seat: int, declarations: Array) -> void:
	var canonical_declarations: Variant = GameState.canonicalize(declarations)
	(
		EventContext
		. emit(
			engine,
			events,
			"attacked",
			{
				"actor_seat": actor,
				"subject": target_seat,
				"subject_kind": "player",
				"source": null,
				"controller": actor,
				"amount": declarations.size(),
				"context":
				{
					"attacker_seat": actor,
					"defending_seat": target_seat,
					"attacking_player": actor,
					"defending_player": target_seat,
				},
				"legacy":
				{
					"attacker_seat": actor,
					"defending_seat": target_seat,
					"declarations": canonical_declarations,
				},
				"trigger_context":
				{
					"attacker_seat": actor,
					"defending_seat": target_seat,
					"defending_player": target_seat,
					"declarations": declarations.duplicate(true),
				},
				"trigger_seats": [target_seat],
			}
		)
	)


static func emit_unit_blocks(
	engine,
	events: Array,
	defender_seat: int,
	blocker_id: int,
	attacker_id: int,
	blocker_card_id: String,
	attacker_card_id: String
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_blocks",
			{
				"actor_seat": defender_seat,
				"subject": blocker_id,
				"subject_kind": "card",
				"source": blocker_id,
				"controller": defender_seat,
				"amount": 1,
				"context":
				{
					"attacker": attacker_id,
					"attacker_instance_id": attacker_id,
					"blocker_instance_id": blocker_id,
					"defender_seat": defender_seat,
					"card_id": blocker_card_id,
				},
				"legacy":
				{
					"blocker_instance_id": blocker_id,
					"instance_id": blocker_id,
					"card_id": blocker_card_id,
					"attacker_instance_id": attacker_id,
					"attacker_card_id": attacker_card_id,
					"defender_seat": defender_seat,
				},
				"trigger_context":
				{
					"blocker_instance_id": blocker_id,
					"instance_id": blocker_id,
					"attacker_instance_id": attacker_id,
					"attacker": attacker_id,
					"defender_seat": defender_seat,
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_unit_blocked(
	engine,
	events: Array,
	attacker_controller: int,
	attacker_id: int,
	attacker_card_id: String,
	defender_target: int,
	linked: Array
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_blocked",
			{
				"actor_seat": attacker_controller,
				"subject": attacker_id,
				"subject_kind": "card",
				"source": null,
				"controller": attacker_controller,
				"amount": linked.size(),
				"context":
				{
					"attacker_instance_id": attacker_id,
					"blockers": linked.duplicate(),
					"defending_seat": defender_target,
					"card_id": attacker_card_id,
				},
				"legacy":
				{
					"instance_id": attacker_id,
					"attacker_instance_id": attacker_id,
					"card_id": attacker_card_id,
					"blockers": GameState.canonicalize(linked),
					"defending_seat": defender_target,
				},
				"trigger_context":
				{
					"attacker_instance_id": attacker_id,
					"blockers": linked.duplicate(),
					"defending_seat": defender_target,
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_damage_to_player(engine, events: Array, actor: int, target_seat: int, info: Dictionary) -> void:
	var amount := int(info.get("amount", 0))
	var kind := str(info.get("kind", "effect"))
	var source_id := int(info.get("source_id", -1))
	var attacker_instance_id := int(info.get("attacker_instance_id", -1))
	var absorbed := int(info.get("absorbed", 0))
	var ward_absorbed := int(info.get("ward_absorbed", 0))
	var shield_absorbed := int(info.get("shield_absorbed", absorbed))
	var life_before := int(info.get("life_before", 0))
	var life_after := int(info.get("life_after", 0))
	var remaining := int(info.get("remaining", amount))
	(
		EventContext
		. emit(
			engine,
			events,
			"damage_dealt",
			{
				"actor_seat": actor,
				"subject": target_seat,
				"subject_kind": "player",
				"source": source_id if source_id >= 0 else null,
				"controller": actor,
				"amount": amount,
				"context":
				{
					"kind": kind,
					"target_kind": "player",
					"attacker_instance_id": attacker_instance_id,
					"target_seat": target_seat,
					"absorbed": absorbed,
					"ward_absorbed": ward_absorbed,
					"shield_absorbed": shield_absorbed,
					"life_before": life_before,
					"life_after": life_after,
				},
				"legacy":
				{
					"attacker_instance_id": attacker_instance_id,
					"target_seat": target_seat,
					"damage": amount,
					"amount": amount,
					"life_before": life_before,
					"life_after": life_after,
					"shield_absorbed": shield_absorbed,
					"ward_absorbed": ward_absorbed,
					"damage_dealt": remaining,
					"kind": kind,
					"target_kind": "player",
				},
				"trigger_context":
				{
					"attacker_instance_id": attacker_instance_id,
					"target_seat": target_seat,
					"seat": target_seat,
					"source_instance_id": source_id,
					"kind": kind,
					"target_kind": "player",
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_damage_to_card(
	engine,
	events: Array,
	actor_seat: int,
	controller: int,
	source_id: int,
	target_id: int,
	amount: int,
	kind: String,
	cause: String = "",
	global_flag: bool = false
) -> void:
	var source_card: Dictionary = engine.state.card_instances.get(str(source_id), {})
	var target_card: Dictionary = engine.state.card_instances.get(str(target_id), {})
	var ctx := {
		"kind": kind,
		"target_kind": "card",
		"source_instance_id": source_id,
		"target_instance_id": target_id,
	}
	if cause != "":
		ctx["cause"] = cause
	if global_flag:
		ctx["global"] = true
	var legacy := {
		"source_instance_id": source_id,
		"target_instance_id": target_id,
		"damage": amount,
		"amount": amount,
		"kind": kind,
		"target_kind": "card",
		"card_id": str(target_card.get("card_id", "")),
		"source_card_id": str(source_card.get("card_id", "")),
	}
	if cause != "":
		legacy["cause"] = cause
	if global_flag:
		legacy["global"] = true
	(
		EventContext
		. emit(
			engine,
			events,
			"damage_dealt",
			{
				"actor_seat": actor_seat,
				"subject": target_id,
				"subject_kind": "card",
				"source": source_id if source_id >= 0 else null,
				"controller": controller,
				"amount": amount,
				"context": ctx,
				"legacy": legacy,
				"trigger_context": ctx.duplicate(true),
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_life_gained(
	engine, events: Array, actor: int, amount: int, life_after: int, source_id: int = -1
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"life_gained",
			{
				"actor_seat": actor,
				"subject": actor,
				"subject_kind": "player",
				"source": source_id if source_id >= 0 else null,
				"controller": actor,
				"amount": amount,
				"context": {"cause": "effect", "seat": actor},
				"legacy": {"amount": amount, "life": life_after, "seat": actor},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_life_lost(
	engine,
	events: Array,
	actor: int,
	amount: int,
	cause: String,
	life_before: int,
	life_after: int,
	source_id: int = -1,
	subject_seat: int = -1
) -> void:
	var seat := subject_seat if subject_seat >= 0 else actor
	(
		EventContext
		. emit(
			engine,
			events,
			"life_lost",
			{
				"actor_seat": actor,
				"subject": seat,
				"subject_kind": "player",
				"source": source_id if source_id >= 0 else null,
				"controller": actor,
				"amount": amount,
				"context": {"cause": cause, "seat": seat, "source_instance_id": source_id},
				"legacy":
				{
					"amount": amount,
					"life_before": life_before,
					"life_after": life_after,
					"cause": cause,
					"seat": seat,
				},
				"trigger_context": {"seat": seat, "cause": cause, "amount": amount},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_resource_capacity_gained(
	engine,
	events: Array,
	seat: int,
	faction_id: String,
	amount: int,
	source_id: int = -1,
	source_kind: String = "effect",
	instance_id: int = -1,
	card_id: String = ""
) -> void:
	var legacy := {"faction": faction_id, "amount": amount, "source_kind": source_kind, "source": source_kind}
	var ctx := {"resource": faction_id, "faction": faction_id, "source_kind": source_kind, "source": source_kind}
	if instance_id >= 0:
		legacy["resource_faction"] = faction_id
		legacy["instance_id"] = instance_id
		legacy["card_id"] = card_id
		ctx["instance_id"] = instance_id
		ctx["card_id"] = card_id
	(
		EventContext
		. emit(
			engine,
			events,
			"resource_capacity_gained",
			{
				"actor_seat": seat,
				"subject": seat,
				"subject_kind": "player",
				"source": source_id if source_id >= 0 else null,
				"controller": seat,
				"amount": amount,
				"context": ctx,
				"legacy": legacy,
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_resource_spent(
	engine, events: Array, seat: int, faction_id: String, spent: int, available_after: int, source_id: int = -1
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"resource_spent",
			{
				"actor_seat": seat,
				"subject": seat,
				"subject_kind": "player",
				"source": source_id if source_id >= 0 else null,
				"controller": seat,
				"amount": spent,
				"context": {"resource": faction_id, "faction": faction_id, "source_kind": "effect"},
				"legacy":
				{
					"faction": faction_id,
					"amount": spent,
					"available_after": available_after,
					"source_kind": "effect",
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_card_exiled(
	engine,
	events: Array,
	actor: int,
	owner: int,
	instance_id: int,
	card_id: String,
	from_zone: String,
	reason: String,
	is_token: bool
) -> void:
	var ctx := {
		"instance_id": instance_id,
		"card_id": card_id,
		"owner_seat": owner,
		"from_zone": from_zone,
		"reason": reason,
		"token": is_token,
	}
	(
		EventContext
		. emit(
			engine,
			events,
			"card_exiled",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": owner,
				"amount": 1,
				"context":
				{
					"reason": reason,
					"card_id": card_id,
					"owner_seat": owner,
					"from_zone": from_zone,
					"token": is_token,
					"to_exile": not is_token
				},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"owner_seat": owner,
					"from_zone": from_zone,
					"reason": reason,
					"token": is_token,
					"to_exile": not is_token
				},
				"trigger_context": ctx,
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_card_entered_graveyard(
	engine,
	events: Array,
	seat: int,
	instance_id: int,
	card_id: String,
	card_type: String,
	from_zone: String,
	owner: int,
	source_reason: String,
	trigger_context: Dictionary
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"card_entered_graveyard",
			{
				"actor_seat": seat,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": owner,
				"amount": 1,
				"context":
				{
					"reason": source_reason,
					"card_id": card_id,
					"card_type": card_type,
					"from_zone": from_zone,
					"to_zone": "graveyard",
					"graveyard_seat": seat,
					"owner_seat": owner,
				},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"card_type": card_type,
					"from_zone": from_zone,
					"to_zone": "graveyard",
					"graveyard_seat": seat,
					"owner_seat": owner,
					"source_reason": source_reason,
				},
				"trigger_entries": [{"trigger": "card_entered_graveyard", "seat": seat, "context": trigger_context}],
			}
		)
	)


static func emit_ability_activated(
	engine,
	events: Array,
	actor: int,
	instance_id: int,
	card_id: String,
	ability_index: int,
	ability_name: String,
	payment: Dictionary
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"ability_activated",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": instance_id,
				"controller": actor,
				"amount": 1,
				"context": {"card_id": card_id, "ability_index": ability_index, "ability_name": ability_name},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"ability_index": ability_index,
					"ability_name": ability_name,
					"payment": GameState.canonicalize(payment),
				},
				"trigger_context": {"instance_id": instance_id, "card_id": card_id, "ability_index": ability_index},
				"trigger_seats": _seats(engine),
			}
		)
	)
