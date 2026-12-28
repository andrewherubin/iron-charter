class_name DebtHook
extends RefCounted
## Debt rule (D-02, LEX 3.2.1; Debt v2 accepted 2026-12-28):
## cap 2; Start S7 auto-pays 1 available primary resource per Debt (no prompt,
## no underpay, generic/secondary never eligible); each unpaid point causes 1
## life loss via lose_life; all Debt then clears (one-shot obligation);
## self-Debt allowed.

const CAP := 2
const PENALTY_PER_POINT := 1
const PERSIST := false


static func debt_of(player: Dictionary) -> int:
	return DerivedState.get_player_counter(player, PlayerCounters.DEBT)


static func add_debt(engine, actor: int, seat: int, amount: int, events: Array, options: Dictionary = {}) -> Dictionary:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty() or not engine.state.is_player_alive(seat) or amount <= 0:
		return {"ok": false, "error": "INVALID_TARGET", "added": 0, "overflow": 0, "after": 0}
	var cause := str(options.get("cause", "effect"))
	var reason := str(options.get("reason", cause))
	var result := (
		PlayerCounters
		. add_counter(
			engine,
			player,
			PlayerCounters.DEBT,
			amount,
			events,
			{
				"cap": CAP,
				"seat": seat,
				"actor_seat": actor,
				"reason": reason,
				"cause": cause,
				"source_instance_id": int(options.get("source_instance_id", -1)),
				"emit_debt_added": false,
			}
		)
	)
	var added := int(result.get("added", 0))
	var after := int(result.get("after", debt_of(player)))
	var overflow := int(result.get("overflow", 0))
	if added > 0:
		EventEmittersState.emit_debt_added(
			engine, events, actor, seat, added, after, int(options.get("source_instance_id", -1)), cause, reason
		)
	result["counter_id"] = PlayerCounters.DEBT
	result["overflow"] = overflow
	result["after"] = after
	return result


static func pay_debt_card(
	engine, actor: int, seat: int, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty() or amount <= 0:
		return {"ok": false, "error": "INVALID_TARGET", "paid": 0, "after": debt_of(player)}
	var before := debt_of(player)
	var requested := mini(before, amount)
	if requested <= 0:
		return {"ok": true, "paid": 0, "after": before}
	var result := (
		PlayerCounters
		. remove_counter(
			engine,
			player,
			PlayerCounters.DEBT,
			requested,
			events,
			{
				"seat": seat,
				"actor_seat": actor,
				"reason": str(options.get("reason", "effect")),
				"cause": str(options.get("cause", "effect")),
				"emit_debt_paid": false,
			}
		)
	)
	var paid := int(result.get("removed", 0))
	if paid > 0:
		(
			EventEmittersHooks
			. emit_debt_paid(
				engine,
				events,
				actor,
				seat,
				paid,
				str(options.get("cause", "effect")),
				{
					"total_debt": before,
					"remaining_debt": int(result.get("after", before - paid)),
					"reason": str(options.get("reason", "effect")),
				}
			)
		)
	result["paid"] = paid
	return result


static func collect_at_start(engine, seat: int, events: Array) -> Dictionary:
	var result := {
		"ok": true,
		"debt_before": 0,
		"paid": 0,
		"unpaid": 0,
		"remaining": 0,
		"life_lost": 0,
		"eliminated": false,
	}
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty() or not engine.state.is_player_alive(seat):
		return result
	var debt := debt_of(player)
	result["debt_before"] = debt
	if debt <= 0:
		return result
	var primary := str(player.get("primary_faction", ""))
	var resources: Dictionary = player.get("resources", {})
	var available := 0
	if resources.has(primary) and resources[primary] is Dictionary:
		available = maxi(0, int((resources[primary] as Dictionary).get("available", 0)))
	# Only primary-faction available resources pay Debt; generic/secondary never pay.
	var paid := mini(available, debt)
	var unpaid := debt - paid
	if paid > 0:
		resources[primary]["available"] = available - paid
	# Debt v2 is a one-shot obligation: S7 clears ALL Debt, paid and unpaid.
	DerivedState.set_player_counter(player, PlayerCounters.DEBT, 0)
	StatEffects.recompute(engine)
	var info := {
		"total_debt": debt,
		"paid": paid,
		"unpaid": unpaid,
		"remaining_debt": 0,
		"faction": primary,
		"source_kind": "start_s7",
	}
	if paid > 0:
		EventEmittersHooks.emit_debt_paid(engine, events, seat, seat, paid, "start_s7", info)
	if unpaid > 0:
		EventEmittersHooks.emit_debt_unpaid(engine, events, seat, seat, unpaid, "debt", info)
		var loss := LifeHook.lose_life(engine, seat, seat, unpaid * PENALTY_PER_POINT, "debt", events, -1)
		result["life_lost"] = int(loss.get("amount", 0))
		result["eliminated"] = bool(loss.get("eliminated", false))
	result["paid"] = paid
	result["unpaid"] = unpaid
	result["remaining"] = 0
	return result


## Projected S7 auto-payment and life loss from public state for PlayerView/bots.
## Debt clears after collection, so projected post-S7 Debt is always 0.
static func project_next_collection(state: GameState, seat: int) -> Dictionary:
	var result := {"payment": 0, "life_loss": 0, "life_after": 0, "debt": 0, "debt_after": 0}
	var player: Dictionary = state.get_player(seat)
	if player.is_empty():
		return result
	var debt := debt_of(player)
	result["debt"] = debt
	var life := int(player.get("life", 0))
	var primary := str(player.get("primary_faction", ""))
	var resources: Dictionary = player.get("resources", {})
	var projected_available := 0
	if resources.has(primary) and resources[primary] is Dictionary:
		projected_available = maxi(0, int((resources[primary] as Dictionary).get("capacity", 0)))
	if state.rules_mode == "reset":
		var bonus_turns := int(state.format_rules.get("second_player_bonus_capacity_turns", 0))
		if (
			bonus_turns > 0
			and seat == int(state.initiative_seat)
			and int(state.initiative_turns_applied) < bonus_turns
			and not (player.get("turn", {}) as Dictionary).has("initiative_bonus")
		):
			projected_available += 1
	var payment := mini(debt, projected_available)
	var unpaid := debt - payment
	result["payment"] = payment
	result["life_loss"] = unpaid * PENALTY_PER_POINT
	result["life_after"] = maxi(0, life - unpaid * PENALTY_PER_POINT)
	return result
