class_name MechanicLab
extends RefCounted
## Mechanic lab lane harness (WP0.1 + WP0.2): loads only the isolated
## `data/lab/` bundle (`ContentDB.load_lab_content`), runs deterministic lab
## probes and bounded seeded lab simulations, and returns scorecard JSON.
## Never reads or mutates live gen-01 content, formats, or decks.

const ContentDBScript = preload("res://src/content/content_db.gd")
const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const MechanicScorecardScript = preload("res://src/sim/mechanic_scorecard.gd")
const LaunchCoverageScript = preload("res://src/sim/launch_coverage.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")
const LAB_GENERATION_ID := "lab-01"
const LAB_DECKS_DIR := "res://data/lab/compiled/dev/decks"


static func run_probe(_options: Dictionary = {}) -> Dictionary:
	var content: Dictionary = ContentDBScript.load_lab_content(LAB_GENERATION_ID)
	if not bool(content.get("ok", false)):
		return {
			"ok": false,
			"error": str(content.get("error", "LAB_CONTENT_LOAD_FAILED")),
			"errors": [{"error": str(content.get("error", "LAB_CONTENT_LOAD_FAILED"))}],
		}
	var cards_out: Dictionary = {}
	var leaders_out: Dictionary = {}
	var doctrines_out: Dictionary = {}
	var abilities_out: Dictionary = {}
	var errors: Array = []
	var event_totals: Dictionary = BalanceMetricsScript.new_counters()
	for raw_card in content.get("cards", []):
		if not (raw_card is Dictionary):
			continue
		var card_def: Dictionary = raw_card
		var card_id := str(card_def.get("id", ""))
		var result: Dictionary = ScenarioProbeScript._probe_card(card_def, content)
		cards_out[card_id] = result
		ScenarioProbeScript._collect_probe(result, abilities_out, event_totals, errors)
	for raw_leader in content.get("leaders", []):
		if not (raw_leader is Dictionary):
			continue
		var leader_def: Dictionary = raw_leader
		var leader_id := str(leader_def.get("id", ""))
		var result2: Dictionary = ScenarioProbeScript._probe_leader(leader_def, content)
		leaders_out[leader_id] = result2
		ScenarioProbeScript._collect_probe(result2, abilities_out, event_totals, errors)
	for raw_doctrine in content.get("doctrines", []):
		if not (raw_doctrine is Dictionary):
			continue
		var doctrine_def: Dictionary = raw_doctrine
		var doctrine_id := str(doctrine_def.get("id", ""))
		var result3: Dictionary = ScenarioProbeScript._probe_doctrine(doctrine_def, content)
		doctrines_out[doctrine_id] = result3
		ScenarioProbeScript._collect_probe(result3, abilities_out, event_totals, errors)
	var coverage: Dictionary = LaunchCoverageScript.content_coverage_summary(
		content, abilities_out, {"cards": cards_out, "leaders": leaders_out, "doctrines": doctrines_out}
	)
	var ok := errors.is_empty() and bool(coverage.get("all_covered", false))
	return {
		"ok": ok,
		"error": "" if ok else "LAB_PROBE_FAILED",
		"generation": str((content.get("generation", {}) as Dictionary).get("id", LAB_GENERATION_ID)),
		"lane": "lab",
		"content_hash": str(content.get("content_hash", "")),
		"cards": cards_out,
		"leaders": leaders_out,
		"doctrines": doctrines_out,
		"abilities": abilities_out,
		"coverage": coverage,
		"event_totals": event_totals,
		"errors": errors,
	}


static func run_sim(options: Dictionary = {}) -> Dictionary:
	var content: Dictionary = ContentDBScript.load_lab_content(LAB_GENERATION_ID)
	if not bool(content.get("ok", false)):
		return {
			"ok": false,
			"error": str(content.get("error", "LAB_CONTENT_LOAD_FAILED")),
			"errors": [{"error": str(content.get("error", "LAB_CONTENT_LOAD_FAILED"))}],
		}
	var deck_result := _load_lab_decks(options)
	if not bool(deck_result.get("ok", false)):
		return {
			"ok": false,
			"error": str(deck_result.get("error", "LAB_DECKS_LOAD_FAILED")),
			"errors": deck_result.get("errors", []),
		}
	var decks: Dictionary = deck_result.get("decks", {})
	var deck_ids: Array = deck_result.get("deck_ids", [])
	var games := maxi(1, int(options.get("games", 12)))
	var seed_base := int(options.get("seed", 20261228))
	var bot := str(options.get("bot", "heuristic"))
	var max_actions := int(options.get("max_actions", 2500))
	var verify_determinism := bool(options.get("verify_determinism", false))
	var bot_options: Dictionary = options.get("bot_options", {}) if options.get("bot_options", {}) is Dictionary else {}
	var pairings := _ordered_pairings(deck_ids)
	if pairings.is_empty():
		return {"ok": false, "error": "LAB_NO_PAIRINGS", "errors": [{"error": "LAB_NO_PAIRINGS"}]}
	var context := _build_context(content)
	var errors: Array = []
	var game_records: Array = []
	var score_records: Array = []
	var determinism := {"games_verified": 0, "mismatches": []}
	for game_index in range(games):
		var pairing: Dictionary = pairings[game_index % pairings.size()]
		var deck_a_id := str(pairing.get("a", ""))
		var deck_b_id := str(pairing.get("b", ""))
		var deck_a: Dictionary = decks.get(deck_a_id, {})
		var deck_b: Dictionary = decks.get(deck_b_id, {})
		var seed_value := seed_base + game_index
		var first_player_seat := game_index % 2
		var seat_entries: Array = [
			{
				"name": "P0",
				"faction": str(deck_a.get("primary_faction", "")),
				"deck_def": deck_a,
			},
			{
				"name": "P1",
				"faction": str(deck_b.get("primary_faction", "")),
				"deck_def": deck_b,
			},
		]
		var match_options := {
			"bot": bot,
			"max_actions": max_actions,
			"first_player_seat": first_player_seat,
			"telemetry": true,
			"check_invariants": true,
			"option_telemetry": true,
			"include_event_log": true,
			"bot_options": bot_options,
		}
		var res: Dictionary = BatchRunnerScript.run_match(seed_value, seat_entries, match_options, content)
		if not bool(res.get("ok", false)):
			(
				errors
				. append(
					{
						"seed": seed_value,
						"pairing": "%s_vs_%s" % [deck_a_id, deck_b_id],
						"error": str(res.get("error", "GAME_FAILED")),
						"detail": res.get("pending", {}),
					}
				)
			)
			continue
		if verify_determinism:
			var repeat: Dictionary = BatchRunnerScript.run_match(seed_value, seat_entries, match_options, content)
			determinism["games_verified"] = int(determinism["games_verified"]) + 1
			if (
				str(repeat.get("state_hash", "")) != str(res.get("state_hash", ""))
				or int(repeat.get("actions", -1)) != int(res.get("actions", -2))
				or int(repeat.get("turn_number", -1)) != int(res.get("turn_number", -2))
			):
				(determinism["mismatches"] as Array).append(
					{"seed": seed_value, "pairing": "%s_vs_%s" % [deck_a_id, deck_b_id]}
				)
		var score_record: Dictionary = MechanicScorecardScript.from_match_result(res, context)
		score_records.append(score_record)
		var compact := {
			"seed": seed_value,
			"pairing": "%s_vs_%s" % [deck_a_id, deck_b_id],
			"decks": [deck_a_id, deck_b_id],
			"first_player_seat": first_player_seat,
			"winner_seat": int(res.get("winner_seat", -1)),
			"is_draw": bool(res.get("is_draw", false)),
			"end_reason": str(res.get("end_reason", "")),
			"deck_out": bool(res.get("deck_out", false)),
			"turn_number": int(res.get("turn_number", 0)),
			"actions": int(res.get("actions", 0)),
			"state_hash": str(res.get("state_hash", "")),
			"scorecard": score_record,
		}
		game_records.append(compact)
	var meta := {
		"generation": LAB_GENERATION_ID,
		"lane": "lab",
		"content_hash": str(content.get("content_hash", "")),
		"bot": bot,
		"bot_options": bot_options,
		"seed_base": seed_base,
		"games_requested": games,
		"games_completed": game_records.size(),
		"decks": deck_ids.duplicate(),
		"pairings": pairings,
		"schedule":
		(
			"pairing = ordered_pairings[game_index % pairing_count]; "
			+ "seed = seed_base + game_index; first_player_seat = game_index % 2; "
			+ "mirrors/cross pairings cycle deterministically"
		),
		"verify_determinism": verify_determinism,
		"mechanics_by_card": context.get("mechanics_by_card", {}),
	}
	var scorecard: Dictionary = MechanicScorecardScript.aggregate(score_records, meta)
	var ok := (
		errors.is_empty() and (determinism.get("mismatches", []) as Array).is_empty() and game_records.size() == games
	)
	return {
		"ok": ok,
		"error": "" if ok else "LAB_SIM_FAILED",
		"schema": MechanicScorecardScript.SCORECARD_SCHEMA,
		"generation": LAB_GENERATION_ID,
		"lane": "lab",
		"content_hash": str(content.get("content_hash", "")),
		"harness":
		{
			"lab_bundle": "data/lab/compiled/dev",
			"lab_formats": "data/lab/formats",
			"max_actions": max_actions,
			"bot": bot,
			"bot_options": bot_options,
			"games": games,
			"seed_base": seed_base,
		},
		"determinism": determinism,
		"errors": errors,
		"games": game_records,
		"scorecard": scorecard,
	}


static func _load_lab_decks(options: Dictionary) -> Dictionary:
	var wanted: Array = []
	if options.get("decks", []) is Array:
		for raw_id in options.get("decks", []):
			var id_text := str(raw_id).strip_edges()
			if id_text != "":
				wanted.append(id_text)
	elif options.get("decks", "") is String and str(options.get("decks", "")) != "":
		for part in str(options.get("decks", "")).split(",", false):
			var id_text2 := part.strip_edges()
			if id_text2 != "":
				wanted.append(id_text2)
	var dir := DirAccess.open(LAB_DECKS_DIR)
	if dir == null:
		return {"ok": false, "error": "LAB_DECKS_MISSING", "errors": [{"error": "LAB_DECKS_MISSING"}]}
	var file_names: Array[String] = []
	for file_name in dir.get_files():
		if file_name.ends_with(".json"):
			file_names.append(file_name)
	file_names.sort()
	var decks: Dictionary = {}
	var deck_ids: Array = []
	var errors: Array = []
	for file_name2 in file_names:
		var deck_id := file_name2.get_basename()
		if not wanted.is_empty() and not wanted.has(deck_id):
			continue
		var loaded = ContentDBScript.load_deck_file("%s/%s" % [LAB_DECKS_DIR, file_name2])
		if not (loaded is Dictionary):
			errors.append({"error": "DECK_LOAD_FAILED", "deck": deck_id})
			continue
		decks[deck_id] = loaded
		deck_ids.append(deck_id)
	if not errors.is_empty():
		return {"ok": false, "error": "LAB_DECK_LOAD_FAILED", "errors": errors}
	if decks.is_empty():
		return {
			"ok": false,
			"error": "LAB_DECK_NOT_FOUND",
			"errors": [{"error": "LAB_DECK_NOT_FOUND", "wanted": wanted}],
		}
	return {"ok": true, "decks": decks, "deck_ids": deck_ids, "errors": []}


static func _ordered_pairings(deck_ids: Array) -> Array:
	var out: Array = []
	for raw_a in deck_ids:
		for raw_b in deck_ids:
			out.append({"a": str(raw_a), "b": str(raw_b), "pairing": "%s_vs_%s" % [raw_a, raw_b]})
	return out


static func _build_context(content: Dictionary) -> Dictionary:
	var keyword_refs_by_card: Dictionary = {}
	var ability_meta: Dictionary = {}
	for kind_key in ["cards", "leaders", "doctrines"]:
		for raw_def in content.get(kind_key, []):
			if not (raw_def is Dictionary):
				continue
			var definition: Dictionary = raw_def
			var definition_id := str(definition.get("id", ""))
			var keyword_ids: Array = []
			var raw_keywords = definition.get("keywords", [])
			if raw_keywords is Array:
				for raw_ref in raw_keywords:
					if raw_ref is Dictionary:
						var keyword_id := str((raw_ref as Dictionary).get("id", ""))
						if keyword_id != "" and not keyword_ids.has(keyword_id):
							keyword_ids.append(keyword_id)
			if not keyword_ids.is_empty():
				keyword_refs_by_card[definition_id] = keyword_ids
			var raw_abilities = definition.get("abilities", [])
			var abilities: Array = raw_abilities if raw_abilities is Array else []
			for ability_index in range(abilities.size()):
				if not (abilities[ability_index] is Dictionary):
					continue
				var ability: Dictionary = abilities[ability_index]
				ability_meta["%s#%d" % [definition_id, ability_index]] = {
					"source_id": definition_id,
					"ability_index": ability_index,
					"kind": str(ability.get("kind", "")),
					"trigger": str(ability.get("trigger", "")),
					"keyword_id": str(ability.get("keyword_id", "")),
					"ops": _collect_ops(ability.get("effects", [])),
				}
	return {
		"mechanics_by_card": content.get("mechanics_by_card", {}),
		"keyword_refs_by_card": keyword_refs_by_card,
		"ability_meta": ability_meta,
		"triggerable_events": MechanicScorecardScript._triggerable_event_set(),
	}


static func _collect_ops(value: Variant) -> Array:
	var out: Array = []
	_collect_ops_into(value, out)
	return out


static func _collect_ops_into(value: Variant, out: Array) -> void:
	if value is Dictionary:
		var dict_value: Dictionary = value
		var op := str(dict_value.get("op", ""))
		if op != "" and not out.has(op):
			out.append(op)
		for key in dict_value.keys():
			if str(key) in ["selectors", "event_filter", "condition"]:
				continue
			_collect_ops_into(dict_value[key], out)
	elif value is Array:
		for item in value:
			_collect_ops_into(item, out)
