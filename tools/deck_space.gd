extends SceneTree
## Headless deck-space CLI (deckspace.v1). Run through tools/deck_space.py or:
##   godot --headless --path . --script res://tools/deck_space.gd -- <command> [options]
##
## Commands:
##   counts   --format standard [--format solo] [--factions a,b] [--out file.json]
##   sample   --format solo --faction industry [--count 3] [--seed 1]
##            [--secondary faction] [--leader id] [--doctrine id]
##            [--recipe JSON|@file] [--out file.json]
##   features --deck file.json [--out file.json]
##   starter  --format solo_starter [--seed 1] [--results results.json]
##            [--evaluate synthetic|simulation] [--max-evaluations 20]
##            [--games-per-opponent 1] [--bot heuristic] [--factions a,b]
##            [--out file.json]
##   audit    --format standard|solo_starter|solo [--seed 20270101]
##            [--evaluator synthetic|simulation] [--budget-evaluations 24]
##            [--restarts 2] [--generations 3] [--offspring-per-generation 2]
##            [--population-size 4] [--sample-decks-per-faction 1]
##            [--factions a,b] [--sources preset,all_in,extremes,archetype,sample]
##            [--games-per-opponent 1] [--bot heuristic] [--max-actions 2000]
##            [--thresholds JSON|@file] [--no-census] [--reproduce-hash hash]
##            [--out file.json]
##   neighbors --deck file.json [--max-transfer 1] [--max-neighbors 500] [--out file.json]
##
## JSON is written to --out (or stdout when omitted). --format solo injects the
## Proposed solo format in memory only (DS-U3 remains unresolved).

const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const DeckStartersScript = preload("res://src/sim/deck_starters.gd")
const DeckSearchScript = preload("res://src/sim/deck_search.gd")
const DeckEvaluatorScript = preload("res://src/sim/deck_evaluator.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var parsed := _parse_args(args)
	if not bool(parsed.get("ok", false)):
		print("ERROR: %s" % str(parsed.get("error", "bad arguments")))
		print(_usage())
		quit(2)
		return
	var command := str(parsed["command"])
	var opts: Dictionary = parsed["options"]
	var result: Dictionary = {}
	match command:
		"counts":
			result = _cmd_counts(opts)
		"sample":
			result = _cmd_sample(opts)
		"features":
			result = _cmd_features(opts)
		"starter":
			result = _cmd_starter(opts)
		"audit":
			result = _cmd_audit(opts)
		"neighbors":
			result = _cmd_neighbors(opts)
		_:
			print("ERROR: unknown command '%s'" % command)
			print(_usage())
			quit(2)
			return
	if not bool(result.get("ok", true)):
		print("ERROR: %s" % str(result.get("error", "command failed")))
		_write_json_if_requested(result, opts)
		quit(1)
		return
	_write_json_if_requested(result, opts)
	_print_summary(command, result, opts)
	quit(0)


func _usage() -> String:
	return (
		"Usage: godot --headless --path . --script res://tools/deck_space.gd -- "
		+ "<counts|sample|features|starter|audit|neighbors> [options] "
		+ "(see tools/deck_space.py --help for documented options)"
	)


func _parse_args(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "error": "missing command"}
	var command := str(args[0])
	if command.begins_with("--"):
		return {"ok": false, "error": "missing command before options"}
	var opts: Dictionary = {}
	var i := 1
	while i < args.size():
		var raw := str(args[i])
		if not raw.begins_with("--"):
			return {"ok": false, "error": "unexpected argument '%s'" % raw}
		var key := raw.substr(2)
		if key == "no-census":
			opts["include_census"] = false
			i += 1
			continue
		if key == "synthetic-solo":
			opts["synthetic_solo"] = true
			i += 1
			continue
		if i + 1 < args.size() and not str(args[i + 1]).begins_with("--"):
			var value := str(args[i + 1])
			if key == "format" and opts.has(key):
				var existing = opts[key]
				if existing is Array:
					(existing as Array).append(value)
				else:
					opts[key] = [str(existing), value]
			else:
				opts[key] = value
			i += 2
		else:
			opts[key] = true
			i += 1
	return {"ok": true, "error": "", "command": command, "options": opts}


func _csv(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for raw in value:
			out.append(str(raw))
		return out
	if value == null:
		return out
	for part in str(value).split(",", false):
		var trimmed := part.strip_edges()
		if trimmed != "":
			out.append(trimmed)
	return out


func _json_arg(value: Variant, fallback: Variant) -> Variant:
	if value == null:
		return fallback
	if value is Dictionary or value is Array:
		return value
	var text := str(value)
	if text == "":
		return fallback
	if FileAccess.file_exists(text):
		var file := FileAccess.open(text, FileAccess.READ)
		if file != null:
			var content_text := file.get_as_text()
			file.close()
			var parsed = JSON.parse_string(content_text)
			return parsed if parsed != null else fallback
	var parsed2 = JSON.parse_string(text)
	return parsed2 if parsed2 != null else fallback


func _load_content() -> Dictionary:
	var content := DeckSpaceScript.load_content()
	if not bool(content.get("ok", false)):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED"}
	return content


func _synthetic_formats_for(format_id: String, opts: Dictionary) -> Dictionary:
	if format_id == "solo" or bool(opts.get("synthetic_solo", false)):
		return {"solo": DeckSpaceScript.solo_unlocked_format()}
	return {}


func _write_json_if_requested(result: Dictionary, opts: Dictionary) -> void:
	var out_path := str(opts.get("out", ""))
	if out_path == "":
		print(JSON.stringify(result, "  "))
		return
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if file == null:
		print("ERROR: could not write %s" % out_path)
		return
	file.store_string(JSON.stringify(result, "  "))
	file.close()


func _print_summary(command: String, result: Dictionary, opts: Dictionary) -> void:
	if str(opts.get("out", "")) == "":
		return
	match command:
		"counts":
			print(
				(
					"DECK_SPACE_COUNTS ok=%s formats=%d"
					% [str(result.get("ok", false)), (result.get("formats", {}) as Dictionary).size()]
				)
			)
		"sample":
			print(
				(
					"DECK_SPACE_SAMPLE ok=%s decks=%d"
					% [str(result.get("ok", false)), (result.get("decks", []) as Array).size()]
				)
			)
		"features":
			print(
				(
					"DECK_SPACE_FEATURES ok=%s hash=%s"
					% [str(result.get("ok", false)), str(result.get("deck_hash", "")).substr(0, 12)]
				)
			)
		"starter":
			print(
				(
					"STARTER_SELECT ok=%s candidates=%d recommended=%d"
					% [
						str(result.get("ok", false)),
						(result.get("candidates", []) as Array).size(),
						(result.get("recommended", {}) as Dictionary).size(),
					]
				)
			)
		"audit":
			print(
				(
					"UNFAIR_AUDIT ok=%s status=%s decks=%d flags=%d evaluations=%d"
					% [
						str(result.get("ok", false)),
						str(result.get("status", "")),
						(result.get("decks", []) as Array).size(),
						(result.get("flags", []) as Array).size(),
						int((result.get("search", {}) as Dictionary).get("evaluations_completed", 0)),
					]
				)
			)
		"neighbors":
			print(
				(
					"DECK_SPACE_NEIGHBORS ok=%s neighbors=%d"
					% [str(result.get("ok", false)), (result.get("neighbors", []) as Array).size()]
				)
			)
		_:
			pass


func _cmd_counts(opts: Dictionary) -> Dictionary:
	var content := _load_content()
	if not bool(content.get("ok", false)):
		return content
	var formats: Array = _csv(opts.get("format", opts.get("formats", "standard,solo_starter")))
	if formats.is_empty():
		formats = ["standard", "solo_starter"]
	var out_formats: Dictionary = {}
	for raw_f in formats:
		var format_id := str(raw_f)
		var synth := _synthetic_formats_for(format_id, opts)
		var census_opts: Dictionary = {"synthetic_formats": synth}
		if opts.has("factions"):
			census_opts["factions"] = _csv(opts["factions"])
		var census := DeckSpaceScript.count_census(content, format_id, census_opts)
		out_formats[format_id] = census
		if not bool(census.get("ok", false)):
			return census
	return {
		"ok": true,
		"error": "",
		"schema_version": 1,
		"workflow": "deck_space_counts",
		"tool_version": DeckSpaceScript.TOOL_VERSION,
		"content_hash": DeckSpaceScript.content_hash(content),
		"formats": out_formats,
	}


func _cmd_sample(opts: Dictionary) -> Dictionary:
	var content := _load_content()
	if not bool(content.get("ok", false)):
		return content
	var format_id := str(opts.get("format", ""))
	var faction := str(opts.get("faction", ""))
	if format_id == "" or faction == "":
		return {"ok": false, "error": "sample requires --format and --faction"}
	var recipe_raw = _json_arg(opts.get("recipe", null), {})
	var recipe: Dictionary = recipe_raw if recipe_raw is Dictionary else {}
	var sample_opts: Dictionary = {
		"content": content,
		"synthetic_formats": _synthetic_formats_for(format_id, opts),
		"secondary_faction": str(opts.get("secondary", opts.get("secondary_faction", ""))),
		"seed": int(str(opts.get("seed", "0"))),
		"count": int(str(opts.get("count", "1"))),
		"recipe": recipe,
		"source": str(opts.get("source", "diagnostic")),
	}
	if opts.has("leader"):
		sample_opts["leader"] = str(opts["leader"])
	if opts.has("doctrine"):
		sample_opts["doctrine"] = str(opts["doctrine"])
	var result := DeckSpaceScript.sample_many(format_id, faction, sample_opts)
	if not bool(result.get("ok", false)):
		return result
	result["schema_version"] = 1
	result["workflow"] = "deck_space_sample"
	result["tool_version"] = DeckSpaceScript.TOOL_VERSION
	result["content_hash"] = DeckSpaceScript.content_hash(content)
	result["format"] = format_id
	result["primary_faction"] = faction
	return result


func _cmd_features(opts: Dictionary) -> Dictionary:
	var content := _load_content()
	if not bool(content.get("ok", false)):
		return content
	var deck_raw = _json_arg(opts.get("deck", opts.get("deck-json", null)), null)
	if not (deck_raw is Dictionary):
		return {"ok": false, "error": "features requires --deck <file.json> or --deck-json"}
	var deck_def: Dictionary = deck_raw
	var format_id := str(deck_def.get("format", "standard"))
	var synth := _synthetic_formats_for(format_id, opts)
	var validation := DeckSpaceScript.validate_deck(deck_def, content, synth)
	var feats := DeckSpaceScript.features(deck_def, content)
	return {
		"ok": true,
		"error": "",
		"schema_version": 1,
		"workflow": "deck_space_features",
		"tool_version": DeckSpaceScript.TOOL_VERSION,
		"deck_hash": DeckSpaceScript.deck_hash(deck_def, content),
		"validation": validation,
		"features": feats,
	}


func _cmd_neighbors(opts: Dictionary) -> Dictionary:
	var content := _load_content()
	if not bool(content.get("ok", false)):
		return content
	var deck_raw = _json_arg(opts.get("deck", null), null)
	if not (deck_raw is Dictionary):
		return {"ok": false, "error": "neighbors requires --deck <file.json>"}
	var deck_def: Dictionary = deck_raw
	var format_id := str(deck_def.get("format", "standard"))
	var synth := _synthetic_formats_for(format_id, opts)
	var result := (
		DeckSpaceScript
		. neighbors(
			deck_def,
			content,
			{
				"synthetic_formats": synth,
				"max_transfer": int(str(opts.get("max-transfer", "1"))),
				"max_neighbors": int(str(opts.get("max-neighbors", "500"))),
			}
		)
	)
	if not bool(result.get("ok", false)):
		return result
	var compact: Array = []
	for raw in result.get("neighbors", []):
		var n: Dictionary = raw
		(
			compact
			. append(
				{
					"deck_hash": str(n["deck_hash"]),
					"deck_def": n["deck_def"],
					"move": n["move"],
				}
			)
		)
	return {
		"ok": true,
		"error": "",
		"schema_version": 1,
		"workflow": "deck_space_neighbors",
		"tool_version": DeckSpaceScript.TOOL_VERSION,
		"deck_hash": DeckSpaceScript.deck_hash(deck_def, content),
		"count": compact.size(),
		"truncated": bool(result.get("truncated", false)),
		"neighbors": compact,
	}


func _cmd_starter(opts: Dictionary) -> Dictionary:
	var content := _load_content()
	if not bool(content.get("ok", false)):
		return content
	var format_id := str(opts.get("format", "solo_starter"))
	var synth := _synthetic_formats_for(format_id, opts)
	var candidate_opts: Dictionary = {
		"factions": _csv(opts["factions"]) if opts.has("factions") else null,
		"seed": int(str(opts.get("seed", "20270101"))),
		"synthetic_formats": synth,
	}
	if opts.has("exhaustive-limit"):
		candidate_opts["exhaustive_limit"] = int(str(opts["exhaustive-limit"]))
	var cand_result := DeckStartersScript.starter_candidates(content, format_id, candidate_opts)
	if not bool(cand_result.get("ok", false)):
		return cand_result
	var candidates: Array = cand_result["candidates"]
	var results: Dictionary = {}
	var evaluation_meta: Dictionary = {}
	if opts.has("results"):
		var raw_results = _json_arg(opts["results"], {})
		if raw_results is Dictionary:
			results = raw_results
		else:
			return {"ok": false, "error": "could not parse --results"}
	elif opts.has("evaluate"):
		var mode := str(opts["evaluate"])
		var max_evals := int(str(opts.get("max-evaluations", str(mini(candidates.size(), 20)))))
		var evaluator_callable: Callable
		if mode == "synthetic":
			evaluator_callable = DeckEvaluatorScript.synthetic_evaluator()
		elif mode == "simulation":
			evaluator_callable = DeckEvaluatorScript.simulation_evaluator()
		else:
			return {"ok": false, "error": "UNKNOWN_EVALUATOR_MODE"}
		var eval_opts: Dictionary = {
			"content": content,
			"format_def":
			(
				synth.get(format_id, {})
				if synth.has(format_id)
				else DeckSpaceScript.resolve_format_def(content, format_id, synth)
			),
			"max_evaluations": max_evals,
			"seed": int(str(opts.get("seed", "20270101"))),
			"evaluator_options":
			{
				"bot": str(opts.get("bot", "heuristic")),
				"max_actions": int(str(opts.get("max-actions", "2000"))),
				"games_per_opponent": int(str(opts.get("games-per-opponent", "1"))),
				"telemetry": true,
			},
			"synthetic_formats": synth,
		}
		if opts.has("synthetic-profile"):
			eval_opts["evaluator_options"]["synthetic_profile"] = str(opts["synthetic-profile"])
		var eval_res := DeckStartersScript.evaluate_starter_candidates(candidates, evaluator_callable, eval_opts)
		results = eval_res.get("results", {})
		evaluation_meta = {
			"mode": mode,
			"evaluated": int(eval_res.get("evaluated", 0)),
			"errors": eval_res.get("errors", []),
		}
	var report_opts: Dictionary = {
		"content": content,
		"format": format_id,
		"content_hash": cand_result.get("content_hash", ""),
		"candidate_space": cand_result.get("candidate_space", {}),
		"seeds": {"base": int(str(opts.get("seed", "20270101")))},
		"bots":
		(
			[str(opts.get("bot", "heuristic"))]
			if opts.has("evaluate") and str(opts.get("evaluate")) == "simulation"
			else ([] if opts.has("evaluate") else [])
		),
		"notes":
		[
			"Proposed thresholds/score weights (DS-U1/DS-U5); designer review required before adoption.",
			"Simulation results are bot-policy-relative; use pilot and holdout seed banks.",
		],
	}
	if opts.has("min-games-recommendation"):
		report_opts["min_games_for_recommendation"] = int(str(opts["min-games-recommendation"]))
	var report := DeckStartersScript.build_starter_report(candidates, results, report_opts)
	if not bool(report.get("ok", false)):
		return report
	report["tool_version"] = DeckSpaceScript.TOOL_VERSION
	report["candidate_source"] = "DeckSpace.starter_candidates"
	report["evaluation"] = evaluation_meta
	report["candidate_list"] = candidates
	return report


func _cmd_audit(opts: Dictionary) -> Dictionary:
	var content := _load_content()
	if not bool(content.get("ok", false)):
		return content
	var format_id := str(opts.get("format", ""))
	if format_id == "":
		return {"ok": false, "error": "audit requires --format"}
	var synth := _synthetic_formats_for(format_id, opts)
	var audit_opts: Dictionary = {
		"seed": int(str(opts.get("seed", "20270101"))),
		"synthetic_formats": synth,
		"include_census": bool(opts.get("include_census", true)),
	}
	var format_def := DeckSpaceScript.resolve_format_def(content, format_id, synth)
	if not format_def.is_empty():
		audit_opts["format_def"] = format_def
	if opts.has("factions"):
		audit_opts["factions"] = _csv(opts["factions"])
	if opts.has("sources"):
		audit_opts["sources"] = _csv(opts["sources"])
	if opts.has("evaluator"):
		var mode := str(opts["evaluator"])
		if not mode in ["synthetic", "simulation"]:
			return {"ok": false, "error": "UNKNOWN_EVALUATOR_MODE"}
		audit_opts["evaluator_mode"] = mode
	else:
		audit_opts["evaluator_mode"] = "synthetic"
	for pair in [
		["budget-evaluations", "budget_evaluations"],
		["restarts", "restarts"],
		["generations", "generations"],
		["offspring-per-generation", "offspring_per_generation"],
		["population-size", "population_size"],
		["sample-decks-per-faction", "sample_decks_per_faction"],
	]:
		if opts.has(pair[0]):
			audit_opts[pair[1]] = int(str(opts[pair[0]]))
	if opts.has("thresholds"):
		var th_raw = _json_arg(opts["thresholds"], null)
		if not (th_raw is Dictionary):
			return {"ok": false, "error": "could not parse --thresholds"}
		audit_opts["thresholds"] = th_raw
	var eval_opts: Dictionary = {
		"bot": str(opts.get("bot", "heuristic")),
		"max_actions": int(str(opts.get("max-actions", "2000"))),
		"games_per_opponent": int(str(opts.get("games-per-opponent", "1"))),
		"telemetry": true,
	}
	if opts.has("synthetic-profile"):
		eval_opts["synthetic_profile"] = str(opts["synthetic-profile"])
	audit_opts["evaluator_options"] = eval_opts
	var report := DeckSearchScript.run_audit(content, format_id, audit_opts)
	if not bool(report.get("ok", false)):
		return report
	report["reproduce_filter"] = str(opts.get("reproduce-hash", opts.get("reproduce_hash", "")))
	var hash_filter := str(opts.get("reproduce-hash", opts.get("reproduce_hash", "")))
	if hash_filter != "":
		var kept_decks: Array = []
		for raw_deck in report.get("decks", []):
			if str((raw_deck as Dictionary).get("deck_hash", "")) == hash_filter:
				kept_decks.append(raw_deck)
		var kept_flags: Array = []
		for raw_flag in report.get("flags", []):
			if str((raw_flag as Dictionary).get("deck_hash", "")) == hash_filter:
				kept_flags.append(raw_flag)
		report["decks"] = kept_decks
		report["flags"] = kept_flags
		report["reproduce_hash"] = hash_filter
		if kept_decks.is_empty():
			report["reproduce_found"] = false
			report["ok"] = false
			report["error"] = "REPRODUCE_HASH_NOT_FOUND"
		else:
			report["reproduce_found"] = true
	return report
