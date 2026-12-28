class_name LimitsLedger
extends RefCounted
## Limits ledger (RESET-14).
##
## Canonical shape: `{per_turn: n, per_game: n, scope: "source"|"player"|"shared"}`
## keyed by (seat, source/ability or shared allowance key). `per_turn` counts
## reset on each global turn (current engine semantics, LEX §3.9); `per_game`
## counts persist for the match. Legacy `once_per_turn: true` is a shim that
## keeps reading/writing the existing `card.abilities_used[ability_index]`
## turn marker so legacy content state/hash stays byte-for-byte unchanged.
## Processing and Doctrine shared once-per-turn allowances remain the existing
## `player.turn.has_processed` / `player.turn.doctrine_activated` flags exposed
## through the shared-key helpers below.
##
## New explicit `limits` entries live in `GameState.limits`, which is omitted
## from serialization while empty so legacy replays keep the historical hash.

const SCOPES: Array[String] = ["source", "player", "shared"]
const SHARED_PROCESSING := "processing"
const SHARED_DOCTRINE_ACTIVATION := "doctrine_activation"
const SHARED_KEY_ALIASES: Dictionary = {
	"process": SHARED_PROCESSING,
	"processing": SHARED_PROCESSING,
	"doctrine": SHARED_DOCTRINE_ACTIVATION,
	"doctrine_activate": SHARED_DOCTRINE_ACTIVATION,
	"doctrine_activation": SHARED_DOCTRINE_ACTIVATION,
}


static func normalize_limits(ability_or_limits: Dictionary) -> Dictionary:
	var per_turn := 0
	var per_game := 0
	var scope := "source"
	var key := ""
	var explicit := false
	var raw = ability_or_limits.get("limits", null)
	if ability_or_limits.has("per_turn") or ability_or_limits.has("per_game") or ability_or_limits.has("scope"):
		raw = ability_or_limits
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		var limits_dict: Dictionary = raw
		explicit = true
		per_turn = maxi(0, _as_int(limits_dict.get("per_turn", 0)))
		per_game = maxi(0, _as_int(limits_dict.get("per_game", 0)))
		var raw_scope := str(limits_dict.get("scope", "source"))
		scope = raw_scope if SCOPES.has(raw_scope) else "source"
		key = str(limits_dict.get("key", ""))
	var once_per_turn := bool(ability_or_limits.get("once_per_turn", false))
	if per_turn <= 0 and once_per_turn:
		per_turn = 1
	var legacy := not explicit and once_per_turn
	return {
		"per_turn": per_turn,
		"per_game": per_game,
		"scope": scope,
		"key": key,
		"explicit": explicit,
		"legacy_once_per_turn": legacy,
	}


static func _as_int(value: Variant) -> int:
	if value is bool:
		return 0
	if value is int or value is float:
		return int(value)
	return 0


static func has_limits(ability_or_limits: Dictionary) -> bool:
	var limits := normalize_limits(ability_or_limits)
	return int(limits.get("per_turn", 0)) > 0 or int(limits.get("per_game", 0)) > 0


static func limit_key(limits: Dictionary, seat: int, source_instance_id: int, ability_index: int) -> String:
	var scope := str(limits.get("scope", "source"))
	var key := str(limits.get("key", ""))
	var suffix := "" if key == "" else ":%s" % key
	match scope:
		"player":
			return "player:s%d%s" % [seat, suffix]
		"shared":
			var shared_key := key if key != "" else "default"
			return "shared:s%d:%s" % [seat, shared_key]
		_:
			return "source:s%d:i%d:a%d%s" % [seat, source_instance_id, ability_index, suffix]


static func _ledger(engine) -> Dictionary:
	if engine == null or engine.state == null:
		return {}
	var raw = engine.state.limits
	if raw is Dictionary:
		return raw
	engine.state.limits = {}
	return engine.state.limits


static func _count_per_turn(engine, key: String) -> int:
	var ledger := _ledger(engine)
	var per_turn = ledger.get("per_turn", {})
	if not (per_turn is Dictionary):
		return 0
	var entry = (per_turn as Dictionary).get(key, null)
	if not (entry is Dictionary):
		return 0
	if int((entry as Dictionary).get("turn", -1)) != int(engine.state.turn_number):
		return 0
	return int((entry as Dictionary).get("count", 0))


static func _count_per_game(engine, key: String) -> int:
	var ledger := _ledger(engine)
	var per_game = ledger.get("per_game", {})
	if not (per_game is Dictionary):
		return 0
	return int((per_game as Dictionary).get(key, 0))


static func count_used(engine, source_instance_id: int, ability_index: int, ability: Dictionary, seat: int = -1) -> int:
	var limits := normalize_limits(ability)
	var owner_seat := seat
	if owner_seat < 0:
		owner_seat = int(ability.get("_seat", 0))
	var key := limit_key(limits, owner_seat, source_instance_id, ability_index)
	return _count_per_turn(engine, key)


static func _legacy_abilities_used_available(engine, source: Dictionary, ability_index: int) -> bool:
	var used = source.get("abilities_used", {})
	if not (used is Dictionary):
		return true
	return int((used as Dictionary).get(str(ability_index), -1)) != int(engine.state.turn_number)


static func is_available(engine, seat: int, source: Dictionary, ability_index: int, ability: Dictionary) -> bool:
	var result := false
	if engine != null and engine.state != null:
		if not has_limits(ability):
			result = true
		else:
			var limits := normalize_limits(ability)
			if bool(limits.get("legacy_once_per_turn", false)):
				result = _legacy_abilities_used_available(engine, source, ability_index)
			else:
				result = true
				var scope := str(limits.get("scope", "source"))
				var key := str(limits.get("key", ""))
				var canonical := str(SHARED_KEY_ALIASES.get(key, key))
				if (
					scope == "shared"
					and key != ""
					and canonical in [SHARED_PROCESSING, SHARED_DOCTRINE_ACTIVATION]
					and int(limits.get("per_turn", 0)) > 0
					and not shared_available(engine, seat, canonical)
				):
					result = false
				if result:
					var ledger_key := limit_key(limits, seat, int(source.get("instance_id", -1)), ability_index)
					if (
						int(limits.get("per_turn", 0)) > 0
						and _count_per_turn(engine, ledger_key) >= int(limits.get("per_turn", 0))
					):
						result = false
					if (
						int(limits.get("per_game", 0)) > 0
						and _count_per_game(engine, ledger_key) >= int(limits.get("per_game", 0))
					):
						result = false
	return result


static func mark_used(engine, seat: int, source: Dictionary, ability_index: int, ability: Dictionary) -> bool:
	if not is_available(engine, seat, source, ability_index, ability):
		return false
	var limits := normalize_limits(ability)
	if bool(limits.get("legacy_once_per_turn", false)):
		var used = source.get("abilities_used", {})
		var updated: Dictionary = (used as Dictionary).duplicate() if used is Dictionary else {}
		updated[str(ability_index)] = int(engine.state.turn_number)
		source["abilities_used"] = updated
		return true
	var scope := str(limits.get("scope", "source"))
	var key := str(limits.get("key", ""))
	if scope == "shared" and key != "":
		var canonical := str(SHARED_KEY_ALIASES.get(key, key))
		if canonical in [SHARED_PROCESSING, SHARED_DOCTRINE_ACTIVATION] and int(limits.get("per_turn", 0)) > 0:
			mark_shared_used(engine, seat, canonical)
	var ledger_key := limit_key(limits, seat, int(source.get("instance_id", -1)), ability_index)
	var ledger := _ledger(engine)
	if int(limits.get("per_turn", 0)) > 0:
		var per_turn = ledger.get("per_turn", {})
		if not (per_turn is Dictionary):
			per_turn = {}
		var count := _count_per_turn(engine, ledger_key) + 1
		(per_turn as Dictionary)[ledger_key] = {"turn": int(engine.state.turn_number), "count": count}
		ledger["per_turn"] = per_turn
	if int(limits.get("per_game", 0)) > 0:
		var per_game = ledger.get("per_game", {})
		if not (per_game is Dictionary):
			per_game = {}
		(per_game as Dictionary)[ledger_key] = _count_per_game(engine, ledger_key) + 1
		ledger["per_game"] = per_game
	return true


## Clears per-turn ledger counts at the start of a new global turn (Start S4).
## Legacy shim markers live in `abilities_used` and compare turn numbers, so
## they need no reset. Empty ledger stays empty for legacy parity.
static func reset_for_turn(engine) -> void:
	if engine == null or engine.state == null:
		return
	var ledger = engine.state.limits
	if not (ledger is Dictionary) or (ledger as Dictionary).is_empty():
		return
	if (ledger as Dictionary).has("per_turn"):
		(ledger as Dictionary).erase("per_turn")
	if (ledger as Dictionary).is_empty():
		engine.state.limits = {}


# ---------------------------------------------------------------------------
# Shared once-per-turn allowances (processing, Doctrine activation)
# ---------------------------------------------------------------------------


static func _canonical_shared_key(key: String) -> String:
	return str(SHARED_KEY_ALIASES.get(key, key))


static func shared_available(engine, seat: int, key: String) -> bool:
	var result := false
	if engine != null and engine.state != null:
		var player: Dictionary = engine.state.get_player(seat)
		if not player.is_empty():
			var turn: Dictionary = player.get("turn", {})
			var canonical := _canonical_shared_key(key)
			if canonical == SHARED_PROCESSING:
				result = not bool(turn.get("has_processed", false))
			elif canonical == SHARED_DOCTRINE_ACTIVATION:
				result = not bool(turn.get("doctrine_activated", false))
			else:
				result = true
				var ledger := _ledger(engine)
				var per_turn = ledger.get("per_turn", {})
				if per_turn is Dictionary:
					var ledger_key := "shared:s%d:%s" % [seat, canonical]
					var entry = (per_turn as Dictionary).get(ledger_key, null)
					if (
						entry is Dictionary
						and int((entry as Dictionary).get("turn", -1)) == int(engine.state.turn_number)
					):
						result = false
	return result


static func mark_shared_used(engine, seat: int, key: String) -> bool:
	if not shared_available(engine, seat, key):
		return false
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return false
	var canonical := _canonical_shared_key(key)
	match canonical:
		SHARED_PROCESSING:
			player["turn"]["has_processed"] = true
			return true
		SHARED_DOCTRINE_ACTIVATION:
			player["turn"]["doctrine_activated"] = true
			return true
	var ledger := _ledger(engine)
	var per_turn = ledger.get("per_turn", {})
	if not (per_turn is Dictionary):
		per_turn = {}
	var ledger_key := "shared:s%d:%s" % [seat, canonical]
	(per_turn as Dictionary)[ledger_key] = {"turn": int(engine.state.turn_number), "count": 1}
	ledger["per_turn"] = per_turn
	return true
