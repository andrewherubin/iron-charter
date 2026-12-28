class_name AlphaSmoke
extends RefCounted
## Reset alpha initial balance smoke harness (RESET-45/47 screen only).
## Deterministic seeded real-engine matches over the compiled 65-card dev
## bundle and its compiled experimental reset decks (not live content). Uses
## `ContentDB.load_dev_content("gen-01")` + compiled dev preset decks under
## `standard` / `solo_starter` (24 life, 2-turn initiative) with
## the heuristic bot via `BatchRunner` / `MatchSetup` / `DeckValidation`.
## Observations are an initial screen, NOT certification or balance gates.

const ContentDBScript = preload("res://src/content/content_db.gd")
const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const BalanceTelemetryScript = preload("res://src/sim/balance_telemetry.gd")
const BalanceRecordsScript = preload("res://src/sim/balance_records.gd")

const FACTIONS: Array[String] = ["commerce", "government", "industry", "military", "underworld"]
const DEV_DECKS_DIR := "res://data/generations/gen-01/compiled/dev/decks"
const DEFAULT_SEED_BANKS: Array[Dictionary] = [
	{"id": "dev-bank-a", "master_seed": 31001},
	{"id": "dev-bank-b", "master_seed": 42001},
]
const SUITE_SEED_OFFSETS := {"starter": 0, "standard": 500000, "ffa": 800000}
const DEFAULT_SUITES: Array[String] = ["starter", "standard", "ffa"]
const STANDARD_BANKS: Array[String] = ["dev-bank-a"]
const FFA_BANKS: Array[String] = ["dev-bank-a"]
const FFA_PODS: Array[Dictionary] = [
	{"format": "ffa3", "factions": ["government", "military", "industry"]},
	{"format": "ffa3", "factions": ["commerce", "underworld", "government"]},
	{"format": "ffa4", "factions": ["government", "military", "industry", "commerce"]},
	{"format": "ffa4", "factions": ["military", "industry", "commerce", "underworld"]},
	{"format": "ffa5", "factions": ["government", "military", "industry", "commerce", "underworld"]},
]


static func run(options: Dictionary = {}) -> Dictionary:
	var content: Dictionary = ContentDBScript.load_dev_content("gen-01")
	if not bool(content.get("ok", false)):
		return {
			"ok": false,
			"error": "DEV_CONTENT_LOAD_FAILED",
			"errors": [{"error": str(content.get("error", "DEV_CONTENT_LOAD_FAILED"))}],
		}
	var format_overrides: Dictionary = (
		options.get("format_overrides", {}) if options.get("format_overrides", {}) is Dictionary else {}
	)
	if not format_overrides.is_empty():
		var content_formats = content.get("formats", {})
		if content_formats is Dictionary:
			for format_id in ["standard", "solo_starter"]:
				if (
					(content_formats as Dictionary).has(format_id)
					and (content_formats as Dictionary)[format_id] is Dictionary
				):
					for override_key in format_overrides.keys():
						((content_formats as Dictionary)[format_id] as Dictionary)[str(override_key)] = format_overrides[override_key]
	var deck_result := _load_dev_decks()
	if not bool(deck_result.get("ok", false)):
		return {
			"ok": false,
			"error": "DEV_DECKS_LOAD_FAILED",
			"errors": deck_result.get("errors", []) as Array,
		}
	var decks: Dictionary = deck_result.get("decks", {})
	var suites: Array = _normalize_suites(options.get("suites", DEFAULT_SUITES))
	var banks: Array = options.get("seed_banks", DEFAULT_SEED_BANKS)
	var starter_games := maxi(1, int(options.get("starter_games_per_pairing", 4)))
	var standard_games := maxi(1, int(options.get("standard_games_per_pairing", 2)))
	var ffa_games := maxi(1, int(options.get("ffa_games_per_pod", 2)))
	var max_actions := int(options.get("max_actions", 2500))
	var verify_determinism := bool(options.get("verify_determinism", false))
	var max_pairings := maxi(0, int(options.get("max_pairings", 0)))
	var max_pods := maxi(0, int(options.get("max_pods", 0)))
	var bot := str(options.get("bot", "heuristic"))
	var ctx := {
		"content": content,
		"decks": decks,
		"decks_result": deck_result,
		"max_actions": max_actions,
		"bot": bot,
		"format_overrides": format_overrides.duplicate(true),
		"verify_determinism": verify_determinism,
		"max_pairings": max_pairings,
		"max_pods": max_pods,
		"errors": [],
		"games": [],
		"suite_games": {},
		"determinism": {"games_verified": 0, "mismatches": []},
	}
	for suite in suites:
		var suite_id := str(suite)
		var suite_games: Array = []
		ctx["suite_games"][suite_id] = suite_games
		_run_suite(suite_id, suite_games, banks, ctx, starter_games, standard_games, ffa_games)
	var summary := _summarize(ctx, suites, banks, starter_games, standard_games, ffa_games, max_actions, bot)
	return summary


static func _normalize_suites(raw: Variant) -> Array:
	var out: Array = []
	if raw is String:
		for part in str(raw).split(",", false):
			var value := part.strip_edges()
			if DEFAULT_SUITES.has(value) and not out.has(value):
				out.append(value)
	elif raw is Array:
		for item in raw:
			var value2 := str(item).strip_edges()
			if DEFAULT_SUITES.has(value2) and not out.has(value2):
				out.append(value2)
	if out.is_empty():
		out = DEFAULT_SUITES.duplicate()
	return out


static func _load_dev_decks() -> Dictionary:
	var decks: Dictionary = {}
	var errors: Array = []
	for faction in FACTIONS:
		for kind in ["starter", "standard"]:
			var deck_id := "%s_%s" % [faction, kind]
			var loaded = ContentDBScript.load_deck_file("%s/%s.json" % [DEV_DECKS_DIR, deck_id])
			if not (loaded is Dictionary):
				errors.append({"kind": "deck_load", "deck_id": deck_id, "error": "DECK_LOAD_FAILED"})
				continue
			decks[deck_id] = loaded
	return {"ok": errors.is_empty(), "decks": decks, "errors": errors}


static func _pairings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in FACTIONS:
		for b in FACTIONS:
			if a == b:
				continue
			out.append({"key": "%s_vs_%s" % [a, b], "factions": [a, b], "mirror": false})
	for faction in FACTIONS:
		out.append({"key": "%s_mirror" % faction, "factions": [faction, faction], "mirror": true})
	return out


static func _suite_banks(suite_id: String, banks: Array) -> Array:
	if suite_id == "starter":
		return banks
	var allowed := FFA_BANKS if suite_id == "ffa" else STANDARD_BANKS
	var out: Array = []
	for raw_bank in banks:
		var bank: Dictionary = raw_bank if raw_bank is Dictionary else {}
		if allowed.has(str(bank.get("id", ""))):
			out.append(bank)
	return out


static func _run_suite(
	suite_id: String,
	suite_games: Array,
	banks: Array,
	ctx: Dictionary,
	starter_games: int,
	standard_games: int,
	ffa_games: int
) -> void:
	var suite_banks := _suite_banks(suite_id, banks)
	var suite_offset := int(SUITE_SEED_OFFSETS.get(suite_id, 0))
	var max_pairings := int(ctx.get("max_pairings", 0))
	var max_pods := int(ctx.get("max_pods", 0))
	if suite_id == "ffa":
		for raw_bank in suite_banks:
			var bank: Dictionary = raw_bank
			var bank_id := str(bank.get("id", "bank"))
			var master_seed := int(bank.get("master_seed", 1))
			var pod_count := FFA_PODS.size() if max_pods <= 0 else mini(max_pods, FFA_PODS.size())
			for pod_index in range(pod_count):
				var pod: Dictionary = FFA_PODS[pod_index]
				var factions: Array = pod.get("factions", [])
				for g in range(ffa_games):
					var seed_value := master_seed + suite_offset + pod_index * ffa_games + g
					var first_seat := (pod_index + g) % factions.size()
					var record := _run_game(
						seed_value,
						suite_id,
						bank_id,
						str(pod.get("format", "ffa")),
						"starter",
						factions,
						first_seat,
						ctx
					)
					suite_games.append(record)
		return
	var games_per_pairing := starter_games if suite_id == "starter" else standard_games
	var deck_kind := "starter" if suite_id == "starter" else "standard"
	var pairings := _pairings()
	var pairing_count := pairings.size() if max_pairings <= 0 else mini(max_pairings, pairings.size())
	for raw_bank2 in suite_banks:
		var bank2: Dictionary = raw_bank2
		var bank_id2 := str(bank2.get("id", "bank"))
		var master_seed2 := int(bank2.get("master_seed", 1))
		for pair_index in range(pairing_count):
			var pairing: Dictionary = pairings[pair_index]
			var factions2: Array = pairing.get("factions", [])
			for g2 in range(games_per_pairing):
				var seed_value2 := master_seed2 + suite_offset + pair_index * games_per_pairing + g2
				var first_seat2 := g2 % 2
				var record2 := _run_game(
					seed_value2,
					suite_id,
					bank_id2,
					"1v1",
					deck_kind,
					factions2,
					first_seat2,
					ctx,
					str(pairing.get("key", ""))
				)
				suite_games.append(record2)


static func _run_game(
	seed_value: int,
	suite_id: String,
	bank_id: String,
	format_id: String,
	deck_kind: String,
	factions: Array,
	first_player_seat: int,
	ctx: Dictionary,
	pairing_key: String = ""
) -> Dictionary:
	var content: Dictionary = ctx["content"]
	var decks: Dictionary = ctx["decks"]
	var seat_entries: Array = []
	for idx in range(factions.size()):
		var faction := str(factions[idx])
		var deck_id := "%s_%s" % [faction, deck_kind]
		if not decks.has(deck_id):
			(ctx["errors"] as Array).append(
				{"kind": "setup", "seed": seed_value, "suite": suite_id, "error": "MISSING_DECK:%s" % deck_id}
			)
			return _failure_record(seed_value, suite_id, bank_id, format_id, deck_kind, factions, pairing_key)
		var deck_def: Dictionary = decks[deck_id]
		(
			seat_entries
			. append(
				{
					"name": "P%d" % idx,
					"deck_def": deck_def,
				}
			)
		)
	var options := {
		"bot": str(ctx["bot"]),
		"max_actions": int(ctx["max_actions"]),
		"first_player_seat": first_player_seat,
		"telemetry": true,
		"check_invariants": true,
	}
	var res: Dictionary = BatchRunnerScript.run_match(seed_value, seat_entries, options, content)
	if not bool(res.get("ok", false)):
		(
			(ctx["errors"] as Array)
			. append(
				{
					"kind": "engine",
					"seed": seed_value,
					"suite": suite_id,
					"bank_id": bank_id,
					"format": format_id,
					"error": str(res.get("error", "GAME_FAILED")),
					"detail": res.get("pending", {}),
				}
			)
		)
		return _failure_record(seed_value, suite_id, bank_id, format_id, deck_kind, factions, pairing_key)
	if bool(ctx["verify_determinism"]):
		var repeat: Dictionary = BatchRunnerScript.run_match(seed_value, seat_entries, options, content)
		var det: Dictionary = ctx["determinism"]
		det["games_verified"] = int(det["games_verified"]) + 1
		if (
			str(repeat.get("state_hash", "")) != str(res.get("state_hash", ""))
			or int(repeat.get("turn_number", -1)) != int(res.get("turn_number", -2))
			or int(repeat.get("actions", -1)) != int(res.get("actions", -2))
		):
			(det["mismatches"] as Array).append({"seed": seed_value, "suite": suite_id})
	var telemetry: Dictionary = res.get("telemetry", {}) if res.get("telemetry", {}) is Dictionary else {}
	var roles: Array = res.get("roles", []) if res.get("roles", []) is Array else []
	var game_tel: Dictionary = (
		telemetry.get("game_telemetry", {}) if telemetry.get("game_telemetry", {}) is Dictionary else {}
	)
	var winner_seat := int(res.get("winner_seat", -1))
	var is_draw := bool(res.get("is_draw", false))
	var winner_faction := ""
	if winner_seat >= 0 and winner_seat < factions.size() and not is_draw:
		winner_faction = str(factions[winner_seat])
	var seat_end_reasons = res.get("seat_end_reasons", {})
	var record := {
		"seed": seed_value,
		"suite": suite_id,
		"bank_id": bank_id,
		"format": format_id,
		"deck_kind": deck_kind,
		"pairing": pairing_key,
		"factions": factions.duplicate(),
		"first_player_seat": first_player_seat,
		"ok": true,
		"game_over": bool(res.get("game_over", false)),
		"is_draw": is_draw,
		"winner_seat": winner_seat,
		"winner_faction": winner_faction,
		"end_reason": str(res.get("end_reason", "")),
		"seat_end_reasons": seat_end_reasons if seat_end_reasons is Dictionary else {},
		"deck_out": bool(res.get("deck_out", false)),
		"turn_number": int(res.get("turn_number", 0)),
		"actions": int(res.get("actions", 0)),
		"state_hash": str(res.get("state_hash", "")),
		"telemetry": telemetry,
		"roles": roles,
		"summary_metrics": _game_metrics(game_tel),
	}
	return record


static func _game_metrics(game_tel: Dictionary) -> Dictionary:
	return {
		"actions": int(game_tel.get("actions_taken", 0)),
		"player_turns": int(game_tel.get("player_turns", 0)),
		"prompts": int(game_tel.get("prompts", 0)),
		"decisions": int(game_tel.get("decisions", 0)),
		"units_deployed": int(game_tel.get("units_deployed", 0)),
		"processed_count": int(game_tel.get("processed_count", 0)),
		"combat_damage_to_player": int(game_tel.get("combat_damage_to_player", 0)),
		"effect_damage_to_player": int(game_tel.get("effect_damage_to_player", 0)),
		"life_lost": int(game_tel.get("life_lost", 0)),
		"stalled_turns": int(game_tel.get("stalled_turns", 0)),
		"turns_after_turn4": int(game_tel.get("turns_after_turn4", 0)),
	}


static func _failure_record(
	seed_value: int,
	suite_id: String,
	bank_id: String,
	format_id: String,
	deck_kind: String,
	factions: Array,
	pairing_key: String
) -> Dictionary:
	return {
		"seed": seed_value,
		"suite": suite_id,
		"bank_id": bank_id,
		"format": format_id,
		"deck_kind": deck_kind,
		"pairing": pairing_key,
		"factions": factions.duplicate(),
		"ok": false,
		"game_over": false,
		"error": "GAME_FAILED",
	}


static func _summarize(
	ctx: Dictionary,
	suites: Array,
	banks: Array,
	starter_games: int,
	standard_games: int,
	ffa_games: int,
	max_actions: int,
	bot: String
) -> Dictionary:
	var all_games: Array = ctx["games"]
	var suite_games: Dictionary = ctx["suite_games"]
	for suite in suites:
		var list: Array = suite_games.get(str(suite), [])
		for raw in list:
			all_games.append(raw)
	var overall := _aggregate(all_games, "all")
	var suite_summaries: Dictionary = {}
	for suite2 in suites:
		var suite_id := str(suite2)
		var list2: Array = suite_games.get(suite_id, [])
		suite_summaries[suite_id] = _aggregate(list2, suite_id)
	# Combined 1v1 view across starter + standard presets.
	var combined_1v1: Array = []
	for game in all_games:
		if str((game as Dictionary).get("format", "")) == "1v1":
			combined_1v1.append(game)
	var summary_1v1 := _aggregate(combined_1v1, "all_1v1")
	var outcomes := _outcomes(all_games)
	var errors: Array = ctx["errors"]
	var det: Dictionary = ctx["determinism"]
	var ok := (
		errors.is_empty()
		and int(outcomes.get("engine_setup_errors", 0)) == 0
		and int(outcomes.get("unfinished_games", 0)) == 0
		and int(outcomes.get("max_action_games", 0)) == 0
		and (det.get("mismatches", []) as Array).is_empty()
	)
	return {
		"ok": ok,
		"error": "" if ok else "ALPHA_SMOKE_FAILED",
		"classification": "initial alpha screen observations only; small sample; NOT certification or balance gate",
		"harness":
		{
			"dev_bundle": "data/generations/gen-01/compiled/dev",
			"dev_decks": "data/generations/gen-01/compiled/dev/decks",
			"content_hash": str((ctx["content"] as Dictionary).get("content_hash", "")),
			"formats": ["solo_starter", "standard"],
			"rules": "reset (24 starting life, 2-turn second-player bonus capacity)",
			"format_overrides": (ctx.get("format_overrides", {}) as Dictionary).duplicate(true),
			"bot": bot,
			"max_actions": max_actions,
			"starters_games_per_pairing": starter_games,
			"standard_games_per_pairing": standard_games,
			"ffa_games_per_pod": ffa_games,
			"seed_banks": banks,
			"suites": suites,
			"verify_determinism": bool(ctx["verify_determinism"]),
			"seed_formula":
			(
				"seed = bank.master_seed + suite_offset (starter 0, standard 500000, ffa 800000)"
				+ " + pair_or_pod_index * games + game_index; 1v1 first player alternates"
				+ " game_index % 2; FFA first seat = (pod_index + game_index) % player_count"
			),
		},
		"sample":
		{
			"games": all_games.size(),
			"by_suite": _count_by(all_games, "suite"),
			"by_bank": _count_by(all_games, "bank_id"),
			"by_deck_kind": _count_by(all_games, "deck_kind"),
		},
		"outcomes": outcomes,
		"errors": errors,
		"determinism": det,
		"suites": suite_summaries,
		"all_1v1": summary_1v1,
		"overall": overall,
		"games": all_games,
	}


static func _outcomes(games: Array) -> Dictionary:
	var outcomes := {
		"engine_setup_errors": 0,
		"unfinished_games": 0,
		"max_action_games": 0,
		"draws": 0,
		"non_rule_draws": 0,
		"deck_out_games": 0,
		"end_reasons": {},
		"seat_end_reasons": {},
		"eliminations": {"life_zero": 0, "empty_deck": 0, "empty_deck_draw": 0, "concede": 0, "other": 0},
	}
	for raw in games:
		var game: Dictionary = raw
		if not bool(game.get("ok", false)):
			outcomes["engine_setup_errors"] = int(outcomes["engine_setup_errors"]) + 1
			continue
		if not bool(game.get("game_over", false)):
			if str(game.get("end_reason", "")) == "max_actions":
				outcomes["max_action_games"] = int(outcomes["max_action_games"]) + 1
			else:
				outcomes["unfinished_games"] = int(outcomes["unfinished_games"]) + 1
		if bool(game.get("is_draw", false)):
			outcomes["draws"] = int(outcomes["draws"]) + 1
			outcomes["non_rule_draws"] = int(outcomes["non_rule_draws"]) + 1
		if bool(game.get("deck_out", false)):
			outcomes["deck_out_games"] = int(outcomes["deck_out_games"]) + 1
		var end_reason := str(game.get("end_reason", ""))
		if end_reason != "":
			var end_map: Dictionary = outcomes["end_reasons"]
			end_map[end_reason] = int(end_map.get(end_reason, 0)) + 1
		var seat_reasons = game.get("seat_end_reasons", {})
		if seat_reasons is Dictionary:
			for seat_key in (seat_reasons as Dictionary).keys():
				var reason := str((seat_reasons as Dictionary)[seat_key])
				if reason == "":
					continue
				var seat_map: Dictionary = outcomes["seat_end_reasons"]
				seat_map[reason] = int(seat_map.get(reason, 0)) + 1
				var elim: Dictionary = outcomes["eliminations"]
				if elim.has(reason):
					elim[reason] = int(elim[reason]) + 1
				else:
					elim["other"] = int(elim["other"]) + 1
	return outcomes


static func _count_by(games: Array, key: String) -> Dictionary:
	var counts: Dictionary = {}
	for raw in games:
		var value := str((raw as Dictionary).get(key, ""))
		counts[value] = int(counts.get(value, 0)) + 1
	return counts


static func _aggregate(games: Array, label: String) -> Dictionary:
	var turns: Array = []
	var actions: Array = []
	var telemetry_wrapper := {"telemetry": BalanceTelemetryScript._new_telemetry_output()}
	var first_seat_wins := 0
	var second_seat_wins := 0
	var draws := 0
	var ffa_decided := 0
	var ffa_first_seat_wins := 0
	var faction_stats: Dictionary = {}
	for faction in FACTIONS:
		faction_stats[faction] = {
			"games": 0, "wins": 0, "losses": 0, "draws": 0, "first_seat_games": 0, "first_seat_wins": 0
		}
	var matchup_stats: Dictionary = {}
	var ffa_seat_wins: Dictionary = {}
	for raw in games:
		var game: Dictionary = raw
		if not bool(game.get("ok", false)):
			continue
		var turns_value := int(game.get("turn_number", 0))
		var actions_value := int(game.get("actions", 0))
		turns.append(turns_value)
		actions.append(actions_value)
		if game.get("telemetry", {}) is Dictionary and not (game.get("telemetry", {}) as Dictionary).is_empty():
			BalanceTelemetryScript._accumulate_telemetry(
				telemetry_wrapper, {"telemetry": game.get("telemetry", {}), "roles": game.get("roles", [])}
			)
		var factions: Array = game.get("factions", [])
		var format_id := str(game.get("format", "1v1"))
		var is_draw := bool(game.get("is_draw", false))
		var winner_seat := int(game.get("winner_seat", -1))
		var first_seat := int(game.get("first_player_seat", 0))
		var pairing := str(game.get("pairing", ""))
		if is_draw:
			draws += 1
		if format_id == "1v1" and factions.size() == 2:
			if is_draw:
				pass
			elif winner_seat == first_seat:
				first_seat_wins += 1
			elif winner_seat == 1 - first_seat:
				second_seat_wins += 1
			if not matchup_stats.has(pairing):
				matchup_stats[pairing] = {
					"pairing": pairing,
					"factions": factions.duplicate(),
					"games": 0,
					"seat0_wins": 0,
					"seat1_wins": 0,
					"draws": 0,
					"turns_total": 0,
					"mirror": str(factions[0]) == str(factions[1]),
				}
			var matchup: Dictionary = matchup_stats[pairing]
			matchup["games"] = int(matchup["games"]) + 1
			matchup["turns_total"] = int(matchup["turns_total"]) + turns_value
			if is_draw:
				matchup["draws"] = int(matchup["draws"]) + 1
			elif winner_seat == 0:
				matchup["seat0_wins"] = int(matchup["seat0_wins"]) + 1
			elif winner_seat == 1:
				matchup["seat1_wins"] = int(matchup["seat1_wins"]) + 1
			for seat in range(2):
				var faction := str(factions[seat])
				var stats: Dictionary = faction_stats[faction]
				stats["games"] = int(stats["games"]) + 1
				if seat == first_seat:
					stats["first_seat_games"] = int(stats["first_seat_games"]) + 1
				if is_draw:
					stats["draws"] = int(stats["draws"]) + 1
				elif winner_seat == seat:
					stats["wins"] = int(stats["wins"]) + 1
					if seat == first_seat:
						stats["first_seat_wins"] = int(stats["first_seat_wins"]) + 1
				else:
					stats["losses"] = int(stats["losses"]) + 1
		else:
			if not is_draw and winner_seat >= 0:
				ffa_decided += 1
				var key := str(winner_seat)
				ffa_seat_wins[key] = int(ffa_seat_wins.get(key, 0)) + 1
				if winner_seat == first_seat:
					ffa_first_seat_wins += 1
			for seat2 in range(factions.size()):
				var faction2 := str(factions[seat2])
				var stats2: Dictionary = faction_stats[faction2]
				stats2["games"] = int(stats2["games"]) + 1
				if seat2 == first_seat:
					stats2["first_seat_games"] = int(stats2["first_seat_games"]) + 1
				if is_draw:
					stats2["draws"] = int(stats2["draws"]) + 1
				elif winner_seat == seat2:
					stats2["wins"] = int(stats2["wins"]) + 1
					if seat2 == first_seat:
						stats2["first_seat_wins"] = int(stats2["first_seat_wins"]) + 1
				else:
					stats2["losses"] = int(stats2["losses"]) + 1
	BalanceTelemetryScript._finalize_telemetry(telemetry_wrapper)
	var telemetry: Dictionary = telemetry_wrapper.get("telemetry", {})
	var total_1v1 := first_seat_wins + second_seat_wins
	var faction_rates: Dictionary = {}
	for faction3 in FACTIONS:
		var stats3: Dictionary = faction_stats[faction3]
		var decided := int(stats3["wins"]) + int(stats3["losses"])
		faction_rates[faction3] = {
			"games": int(stats3["games"]),
			"wins": int(stats3["wins"]),
			"losses": int(stats3["losses"]),
			"draws": int(stats3["draws"]),
			"win_rate": float(stats3["wins"]) / float(decided) if decided > 0 else 0.0,
			"first_seat_games": int(stats3["first_seat_games"]),
			"first_seat_win_rate":
			(
				float(stats3["first_seat_wins"]) / float(stats3["first_seat_games"])
				if int(stats3["first_seat_games"]) > 0
				else 0.0
			),
		}
	var matchups_out: Array = []
	for raw_matchup in matchup_stats.values():
		var m: Dictionary = raw_matchup
		var m_games := int(m["games"])
		m["seat0_win_rate"] = float(m["seat0_wins"]) / float(m_games) if m_games > 0 else 0.0
		m["turns_mean"] = float(m["turns_total"]) / float(m_games) if m_games > 0 else 0.0
		matchups_out.append(m)
	matchups_out.sort_custom(func(a, b): return str((a as Dictionary)["pairing"]) < str((b as Dictionary)["pairing"]))
	var cross_matchups: Array = []
	for raw_m in matchups_out:
		if not bool((raw_m as Dictionary).get("mirror", false)):
			cross_matchups.append(raw_m)
	var matchup_extremes := _matchup_extremes(cross_matchups)
	return {
		"label": label,
		"games": turns.size(),
		"turns": _compact_distribution(BalanceRecordsScript.distribution_stats(turns)),
		"actions": _compact_distribution(BalanceRecordsScript.distribution_stats(actions)),
		"first_player":
		{
			"first_seat_wins": first_seat_wins,
			"second_seat_wins": second_seat_wins,
			"decided": total_1v1,
			"first_player_win_rate": float(first_seat_wins) / float(total_1v1) if total_1v1 > 0 else 0.0,
			"draws": draws,
			"ffa_decided_games": ffa_decided,
			"ffa_first_seat_wins": ffa_first_seat_wins,
			"ffa_first_seat_win_rate": float(ffa_first_seat_wins) / float(ffa_decided) if ffa_decided > 0 else 0.0,
			"ffa_wins_by_seat": ffa_seat_wins,
		},
		"faction_win_rates": faction_rates,
		"matchup_extremes": matchup_extremes,
		"matchups": matchups_out,
		"telemetry": _telemetry_summary(telemetry),
	}


static func _compact_distribution(stats: Dictionary) -> Dictionary:
	return {
		"count": int(stats.get("count", 0)),
		"mean": float(stats.get("mean", 0.0)),
		"median": float(stats.get("median", 0.0)),
		"p90": float(stats.get("p90", 0.0)),
		"min": float(stats.get("min", 0.0)),
		"max": float(stats.get("max", 0.0)),
		"histogram": stats.get("histogram", {}),
	}


static func _matchup_extremes(cross_matchups: Array) -> Dictionary:
	var sorted_by_abs: Array = cross_matchups.duplicate()
	sorted_by_abs.sort_custom(
		func(a, b):
			var da := absf(float((a as Dictionary).get("seat0_win_rate", 0.5)) - 0.5)
			var db := absf(float((b as Dictionary).get("seat0_win_rate", 0.5)) - 0.5)
			if da == db:
				return str((a as Dictionary).get("pairing", "")) < str((b as Dictionary).get("pairing", ""))
			return da > db
	)
	var extremes: Array = []
	for raw in sorted_by_abs.slice(0, mini(6, sorted_by_abs.size())):
		var m: Dictionary = raw
		(
			extremes
			. append(
				{
					"pairing": str(m.get("pairing", "")),
					"factions": m.get("factions", []),
					"games": int(m.get("games", 0)),
					"seat0_wins": int(m.get("seat0_wins", 0)),
					"seat1_wins": int(m.get("seat1_wins", 0)),
					"draws": int(m.get("draws", 0)),
					"seat0_win_rate": float(m.get("seat0_win_rate", 0.0)),
					"turns_mean": float(m.get("turns_mean", 0.0)),
				}
			)
		)
	return {"most_skewed_cross_pairs": extremes}


static func _telemetry_summary(telemetry: Dictionary) -> Dictionary:
	var player_turns := int(telemetry.get("player_turns", 0))
	var seat_games := 0
	var by_faction: Dictionary = telemetry.get("by_faction", {})
	for key in by_faction.keys():
		seat_games += int((by_faction[key] as Dictionary).get("games", 0))
	var units_deployed := int(telemetry.get("units_deployed", 0))
	var processed := int(telemetry.get("processed_count", 0))
	return {
		"player_turns": player_turns,
		"actions_taken": int(telemetry.get("actions_taken", 0)),
		"actions_per_player_turn": float(telemetry.get("actions_per_player_turn", 0.0)),
		"prompts": int(telemetry.get("prompts", 0)),
		"prompt_rate_per_player_turn": float(telemetry.get("prompt_rate_per_player_turn", 0.0)),
		"decisions": int(telemetry.get("decisions", 0)),
		"decision_rate_per_player_turn": float(telemetry.get("decision_rate_per_player_turn", 0.0)),
		"prompts_by_kind": telemetry.get("prompts_by_kind", {}),
		"decisions_by_kind": telemetry.get("decisions_by_kind", {}),
		"triggers_fired": int(telemetry.get("triggers_fired", 0)),
		"units_deployed": units_deployed,
		"units_deployed_per_player_game": float(units_deployed) / float(seat_games) if seat_games > 0 else 0.0,
		"processed_count": processed,
		"processing_rate_per_own_turn": float(processed) / float(player_turns) if player_turns > 0 else 0.0,
		"tokens_created": int(telemetry.get("tokens_created", 0)),
		"combat_damage_to_player": int(telemetry.get("combat_damage_to_player", 0)),
		"effect_damage_to_player": int(telemetry.get("effect_damage_to_player", 0)),
		"life_lost": int(telemetry.get("life_lost", 0)),
		"player_damage_total": int(telemetry.get("player_damage_total", 0)),
		"combat_damage_share": float(telemetry.get("combat_damage_share", 0.0)),
		"effect_damage_share": float(telemetry.get("effect_damage_share", 0.0)),
		"life_loss_share": float(telemetry.get("life_loss_share", 0.0)),
		"stalled_turns": int(telemetry.get("stalled_turns", 0)),
		"stalled_turn_share": float(telemetry.get("stalled_turn_share", 0.0)),
		"turns_without_attack_share": float(telemetry.get("turns_without_attack_share", 0.0)),
		"second_player_bonus_spent": int(telemetry.get("second_player_bonus_spent", 0)),
		"board_units_at_turn5_mean": float(telemetry.get("units_on_battlefield_at_turn5_mean", 0.0)),
		"peak_board_units_mean": float(telemetry.get("peak_board_units_mean", 0.0)),
		"first_elimination_round_mean": float(telemetry.get("first_elimination_round_mean", 0.0)),
		"by_faction": by_faction,
		"by_seat": telemetry.get("by_seat", {}),
	}
