class_name WardHook
extends RefCounted
## RESET-17A Ward rule (D-03, LEX 3.2.2): public player counter, no cap,
## absorbs combat/effect damage to its owner 1-for-1 before life loss; never
## absorbs lose_life or damage to cards; expires at Start S6 of the warded
## player's next turn. Legacy Shield remains an isolated legacy-mode fallback;
## if both exist, Ward absorbs first (engine safeguard, E-05).


static func ward_of(player: Dictionary) -> int:
	return DerivedState.get_player_counter(player, PlayerCounters.WARD)


static func gain_ward(engine, seat: int, amount: int, events: Array, options: Dictionary = {}) -> Dictionary:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty() or amount <= 0:
		return {"ok": false, "error": "INVALID_TARGET", "added": 0, "after": ward_of(player)}
	return (
		PlayerCounters
		. add_counter(
			engine,
			player,
			PlayerCounters.WARD,
			amount,
			events,
			{
				"seat": seat,
				"reason": str(options.get("reason", "effect")),
				"source_instance_id": int(options.get("source_instance_id", -1)),
			}
		)
	)


static func absorb_damage(
	engine, actor: int, seat: int, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	var result := {
		"ok": false,
		"ward_absorbed": 0,
		"shield_absorbed": 0,
		"absorbed": 0,
		"remaining": maxi(0, amount),
	}
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty() or amount <= 0:
		return result
	var remaining := amount
	var source_id := int(options.get("source_id", -1))
	var kind := str(options.get("kind", "effect"))
	# Ward absorbs first, then legacy Shield only if present (never in reset state).
	var ward_before := ward_of(player)
	if ward_before > 0 and remaining > 0:
		var ward_absorbed := mini(ward_before, remaining)
		var ward_after := ward_before - ward_absorbed
		EventEmittersHooks.emit_ward_absorbed(
			engine, events, actor, seat, ward_absorbed, ward_after, source_id, {"kind": kind, "resource": "ward"}
		)
		DerivedState.remove_player_counter(
			engine,
			player,
			PlayerCounters.WARD,
			ward_absorbed,
			events,
			{"seat": seat, "reason": "ward_absorbed", "emit_event": true}
		)
		result["ward_absorbed"] = ward_absorbed
		remaining -= ward_absorbed
	var shield_before := DerivedState.get_player_counter(player, PlayerCounters.SHIELD)
	if shield_before > 0 and remaining > 0:
		var shield_absorbed := mini(shield_before, remaining)
		var shield_after := shield_before - shield_absorbed
		DerivedState.set_player_counter(player, PlayerCounters.SHIELD, shield_after)
		(
			EventEmittersHooks
			. emit_ward_absorbed(
				engine,
				events,
				actor,
				seat,
				shield_absorbed,
				ward_of(player),
				source_id,
				{
					"kind": kind,
					"resource": "shield",
					"legacy_shield": true,
					"shield_after": shield_after,
					"shield_absorbed": shield_absorbed,
				}
			)
		)
		result["shield_absorbed"] = shield_absorbed
		remaining -= shield_absorbed
	result["ok"] = true
	result["absorbed"] = int(result["ward_absorbed"]) + int(result["shield_absorbed"])
	result["remaining"] = remaining
	result["ward_after"] = ward_of(player)
	return result


static func expire_at_start(engine, seat: int, events: Array) -> Dictionary:
	var result := {"ok": true, "expired": 0}
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return result
	var ward := ward_of(player)
	if ward <= 0:
		return result
	EventEmittersHooks.emit_ward_expired(engine, events, seat, ward, {"reason": "start_s6"})
	DerivedState.remove_player_counter(
		engine, player, PlayerCounters.WARD, ward, events, {"seat": seat, "reason": "ward_expired", "emit_event": true}
	)
	result["expired"] = ward
	return result
