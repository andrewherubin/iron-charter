class_name DeckCandidates
extends RefCounted
## Adversarial/representative deterministic seed-deck candidate generators:
## presets, all-in single-card stacks, tier/curve extremes, archetype recipes,
## uniform samples, and optional Leader x Doctrine variants (deckspace.v1).

const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const DeckMetricsScript = preload("res://src/sim/deck_metrics.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const DeckCommonScript = preload("res://src/sim/deck_common.gd")
const SOURCE_PRIORITY: Array[String] = [
	"preset",
	"all_in",
	"extremes",
	"archetype",
	"sample",
	"leader_doctrine",
	"search",
]


static func _preset_deck_clone(
	content: Dictionary, faction: String, format_id: String, kind: String, synthetic_formats: Dictionary = {}
) -> Dictionary:
	var deck = null
	if kind == "starter":
		deck = ContentDBScript.load_starter_deck(faction)
	else:
		deck = ContentDBScript.load_standard_deck(faction)
	if not (deck is Dictionary):
		return {}
	var clone: Dictionary = (deck as Dictionary).duplicate(true)
	clone["format"] = format_id
	if str(clone.get("primary_faction", "")) != faction:
		return {}
	if not bool(DeckSpaceScript.validate_deck(clone, content, synthetic_formats).get("ok", false)):
		return {}
	return clone


static func _default_leader_doctrine_for_faction(
	content: Dictionary, faction: String, preset_deck: Dictionary
) -> Dictionary:
	if str(preset_deck.get("leader", "")) != "" and str(preset_deck.get("doctrine", "")) != "":
		return {
			"leader": str(preset_deck.get("leader", "")),
			"doctrine": str(preset_deck.get("doctrine", "")),
		}
	var leaders := DeckCommonScript.legal_leader_ids(content, faction)
	var doctrines := DeckCommonScript.legal_doctrine_ids(content, faction)
	if leaders.is_empty() or doctrines.is_empty():
		return {}
	return {"leader": leaders[0], "doctrine": doctrines[0]}


static func _candidate_record(
	deck_def: Dictionary,
	content: Dictionary,
	source: String,
	recipe_id: String,
	extra: Dictionary = {},
	synthetic_formats: Dictionary = {},
	content_hash_value: String = ""
) -> Dictionary:
	var validation := DeckSpaceScript.validate_deck(deck_def, content, synthetic_formats)
	if not bool(validation.get("ok", false)):
		return {}
	var hash := DeckSpaceScript.deck_hash(deck_def, content)
	var feats := DeckSpaceScript.features(deck_def, content)
	var risk := DeckMetricsScript.static_risk(deck_def, content, feats)
	var primary := str(deck_def.get("primary_faction", ""))
	var record := {
		"deck_id": "%s__%s__%s" % [primary, source, hash.substr(0, 8)],
		"deck_hash": hash,
		"primary_faction": primary,
		"format": str(deck_def.get("format", "")),
		"leader": str(deck_def.get("leader", "")),
		"doctrine": str(deck_def.get("doctrine", "")),
		"deck_def": deck_def,
		"source": source,
		"recipe_id": recipe_id,
		"features": feats,
		"static_risks": risk["risks"],
		"static_priority": risk["priority"],
		"content_hash": content_hash_value,
	}
	for key in extra.keys():
		record[key] = extra[key]
	return record


static func _recipe_attempts(recipe: Dictionary, default_attempts: int) -> int:
	return maxi(1, int(recipe.get("max_attempts", default_attempts)))


static func _add_generated_record(state: Dictionary, record: Dictionary) -> bool:
	if record.is_empty():
		return false
	var records: Array = state["records"]
	var seen: Dictionary = state["seen"]
	var h := str(record.get("deck_hash", ""))
	if h == "" or seen.has(h):
		return false
	seen[h] = true
	records.append(record)
	var counts_by_source: Dictionary = state["counts_by_source"]
	var src := str(record.get("source", ""))
	counts_by_source[src] = int(counts_by_source.get(src, 0)) + 1
	return true


static func generate_seed_candidates(
	content: Dictionary, format_def: Dictionary, options: Dictionary = {}
) -> Dictionary:
	## Generate deterministic adversarial/representative seed candidates:
	## presets, all-in single-card stacks, tier/curve extremes, archetype
	## recipes, and uniform samples (plus optional Leader/Doctrine variants).
	var format_id := str(format_def.get("id", ""))
	if format_id == "":
		return {"ok": false, "error": "UNKNOWN_FORMAT", "candidates": []}
	var synthetic_formats: Dictionary = (
		options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {}
	)
	if not synthetic_formats.has(format_id):
		var content_formats = content.get("formats", {})
		if not (content_formats is Dictionary and (content_formats as Dictionary).has(format_id)):
			synthetic_formats = synthetic_formats.duplicate()
			synthetic_formats[format_id] = format_def
	var seed := int(options.get("seed", 0))
	var base_seed := DeckSpaceScript.derive_seed("ic.deckspace.candidate.v1", seed, [format_id])
	var content_hash_value := DeckSpaceScript.content_hash(content)
	var raw_sources = options.get("sources", ["preset", "all_in", "extremes", "archetype", "sample"])
	var sources: Array[String] = []
	if raw_sources is Array:
		for raw in raw_sources:
			var s := str(raw)
			if not sources.has(s):
				sources.append(s)
	var all_factions := DeckSpaceScript.faction_ids(content)
	var factions: Array[String] = []
	var filter_raw = options.get("factions", null)
	if filter_raw is Array:
		for raw_f in filter_raw:
			var fid := str(raw_f)
			if all_factions.has(fid) and not factions.has(fid):
				factions.append(fid)
	else:
		for fid2 in all_factions:
			factions.append(fid2)
	factions.sort()
	var archetypes: Array = options.get("archetypes", DeckMetricsScript.load_archetypes())
	var sample_per_faction := maxi(0, int(options.get("sample_decks_per_faction", 1)))
	var record_state := {"records": [], "seen": {}, "counts_by_source": {}}
	var notes: Array = []
	for faction in factions:
		var faction_space := DeckSpaceScript.prepare_space(content, format_def, faction, "", {})
		if not bool(faction_space.get("ok", false)):
			notes.append("space_error:%s:%s" % [faction, str(faction_space.get("error", ""))])
			continue
		var preset_for_ld: Dictionary = {}
		if sources.has("preset") or true:
			var kinds: Array[String] = []
			if format_id == "solo_starter" or format_id == "solo_starter_reset":
				kinds = ["starter"]
			elif format_id == "standard" or format_id == "standard_reset":
				kinds = ["standard"]
			else:
				kinds = ["standard", "starter"]
			for kind in kinds:
				var deck_clone := _preset_deck_clone(content, faction, format_id, kind, synthetic_formats)
				if deck_clone.is_empty():
					continue
				if preset_for_ld.is_empty() or kind == "standard":
					preset_for_ld = deck_clone
				if sources.has("preset"):
					var rec := _candidate_record(
						deck_clone, content, "preset", "preset:" + kind, {}, synthetic_formats, content_hash_value
					)
					_add_generated_record(record_state, rec)
		if preset_for_ld.is_empty():
			var lds0 := DeckCommonScript.legal_leader_ids(content, faction)
			var dds0 := DeckCommonScript.legal_doctrine_ids(content, faction)
			if not lds0.is_empty() and not dds0.is_empty():
				preset_for_ld = {"leader": lds0[0], "doctrine": dds0[0]}
		var default_ld := _default_leader_doctrine_for_faction(content, faction, preset_for_ld)
		if default_ld.is_empty():
			notes.append("no_leader_doctrine:%s" % faction)
			continue
		var raw_leader = options.get("leader", null)
		var leader := str(default_ld["leader"])
		if raw_leader != null and str(raw_leader) != "":
			leader = str(raw_leader)
		var raw_doctrine = options.get("doctrine", null)
		var doctrine := str(default_ld["doctrine"])
		if raw_doctrine != null and str(raw_doctrine) != "":
			doctrine = str(raw_doctrine)
		var faction_seed := DeckSpaceScript.derive_seed("ic.deckspace.candidate.faction.v1", base_seed, [faction])
		var card_infos: Dictionary = faction_space["card_infos"]
		var card_ids: Array = card_infos.keys()
		card_ids.sort()
		# All-in single-card stacks.
		if sources.has("all_in"):
			for raw_cid in card_ids:
				var cid := str(raw_cid)
				var info: Dictionary = card_infos[cid]
				var max_allowed := mini(int(info.get("max_copies", 0)), int(faction_space.get("size", 40)))
				var found := false
				for k in range(max_allowed, 0, -1):
					var req := {
						"content": content,
						"format_def": format_def,
						"synthetic_formats": synthetic_formats,
						"secondary_faction": "",
						"leader": leader,
						"doctrine": doctrine,
						"recipe": {"fixed_cards": {cid: k}},
						"seed": DeckSpaceScript.derive_seed("ic.deckspace.candidate.allin.v1", faction_seed, [cid, k]),
						"source": "all_in",
						"include_features": false,
					}
					var sample := DeckSpaceScript.sample_deck(format_id, faction, req)
					if not bool(sample.get("ok", false)):
						continue
					var rec2 := _candidate_record(
						sample["deck_def"],
						content,
						"all_in",
						"all_in:%s" % cid,
						{"fixed_card": cid, "fixed_count": k},
						synthetic_formats,
						content_hash_value
					)
					_add_generated_record(record_state, rec2)
					found = true
					break
				if not found:
					notes.append("all_in_infeasible:%s:%s" % [faction, cid])
		# Tier/curve extremes.
		if sources.has("extremes"):
			var extreme_recipes: Array = []
			for raw_tier in faction_space["tier_order"] as Array:
				var tid := str(raw_tier)
				var cap := int((faction_space["tier_limits"] as Dictionary).get(tid, 0))
				(
					extreme_recipes
					. append(
						{
							"id": "cap_%s" % tid,
							"constraints": {"tier_counts": {tid: cap}},
							"max_attempts": 500,
						}
					)
				)
			(
				extreme_recipes
				. append(
					{
						"id": "tier1_only",
						"constraints": {"tier_counts": {"tier_2": 0, "tier_3": 0}},
						"max_attempts": 500,
					}
				)
			)
			(
				extreme_recipes
				. append(
					{
						"id": "low_curve",
						"constraints": {"max_avg_mv": 2.5},
						"max_attempts": 500,
					}
				)
			)
			for raw_recipe in extreme_recipes:
				var er: Dictionary = raw_recipe
				var rid := str(er["id"])
				var constraints: Dictionary = er["constraints"] if er["constraints"] is Dictionary else {}
				var req2 := {
					"content": content,
					"format_def": format_def,
					"synthetic_formats": synthetic_formats,
					"secondary_faction": "",
					"leader": leader,
					"doctrine": doctrine,
					"recipe": constraints,
					"seed": DeckSpaceScript.derive_seed("ic.deckspace.candidate.extreme.v1", faction_seed, [rid]),
					"source": "extremes",
					"max_attempts": _recipe_attempts(er, 500),
					"include_features": false,
				}
				var sample2 := DeckSpaceScript.sample_deck(format_id, faction, req2)
				if not bool(sample2.get("ok", false)):
					notes.append("extreme_skipped:%s:%s:%s" % [faction, rid, str(sample2.get("error", ""))])
					continue
				var rec3 := _candidate_record(
					sample2["deck_def"], content, "extremes", rid, {}, synthetic_formats, content_hash_value
				)
				_add_generated_record(record_state, rec3)
		# Archetype recipes.
		if sources.has("archetype"):
			for raw_arch in archetypes:
				if not (raw_arch is Dictionary):
					continue
				var arch: Dictionary = raw_arch
				var aid := str(arch.get("id", "archetype"))
				var constraints2: Dictionary = (
					arch.get("constraints", {}) if arch.get("constraints", {}) is Dictionary else {}
				)
				if constraints2.is_empty():
					continue
				var req3 := {
					"content": content,
					"format_def": format_def,
					"synthetic_formats": synthetic_formats,
					"secondary_faction": "",
					"leader": leader,
					"doctrine": doctrine,
					"recipe": constraints2,
					"seed": DeckSpaceScript.derive_seed("ic.deckspace.candidate.archetype.v1", faction_seed, [aid]),
					"source": "archetype",
					"max_attempts": _recipe_attempts(arch, 500),
					"include_features": false,
				}
				var sample3 := DeckSpaceScript.sample_deck(format_id, faction, req3)
				if not bool(sample3.get("ok", false)):
					notes.append("archetype_skipped:%s:%s:%s" % [faction, aid, str(sample3.get("error", ""))])
					continue
				var rec4 := _candidate_record(
					sample3["deck_def"], content, "archetype", aid, {}, synthetic_formats, content_hash_value
				)
				_add_generated_record(record_state, rec4)
		# Uniform samples.
		if sources.has("sample"):
			for i in range(sample_per_faction):
				var req4 := {
					"content": content,
					"format_def": format_def,
					"synthetic_formats": synthetic_formats,
					"secondary_faction": "",
					"leader": leader,
					"doctrine": doctrine,
					"recipe": {},
					"seed": DeckSpaceScript.derive_seed("ic.deckspace.candidate.sample.v1", faction_seed, [i]),
					"source": "sample",
					"include_features": false,
				}
				var sample4 := DeckSpaceScript.sample_deck(format_id, faction, req4)
				if not bool(sample4.get("ok", false)):
					notes.append("sample_skipped:%s:%s" % [faction, str(sample4.get("error", ""))])
					continue
				var rec5 := _candidate_record(
					sample4["deck_def"],
					content,
					"sample",
					"uniform_sample",
					{"sample_index": i},
					synthetic_formats,
					content_hash_value
				)
				_add_generated_record(record_state, rec5)
		# Optional Leader x Doctrine variants on the primary preset shell.
		if sources.has("leader_doctrine") and not preset_for_ld.is_empty():
			for raw_pair in DeckCommonScript.legal_leader_doctrine_pairs(content, faction):
				var pair: Dictionary = raw_pair
				var deck_ld := (preset_for_ld as Dictionary).duplicate(true)
				deck_ld["format"] = format_id
				deck_ld["leader"] = str(pair["leader"])
				deck_ld["doctrine"] = str(pair["doctrine"])
				var rec6 := _candidate_record(
					deck_ld,
					content,
					"leader_doctrine",
					"leader_doctrine:%s/%s" % [str(pair["leader"]), str(pair["doctrine"])],
					{},
					synthetic_formats,
					content_hash_value
				)
				_add_generated_record(record_state, rec6)
	# Deterministic ordering: source priority (or source list order) then deck_id.
	var records: Array = record_state["records"]
	var counts_by_source: Dictionary = record_state["counts_by_source"]
	records.sort_custom(
		func(a, b):
			var sa := str((a as Dictionary).get("source", ""))
			var sb := str((b as Dictionary).get("source", ""))
			var pa := SOURCE_PRIORITY.find(sa)
			var pb := SOURCE_PRIORITY.find(sb)
			if pa < 0:
				pa = 999
			if pb < 0:
				pb = 999
			if pa != pb:
				return pa < pb
			return str((a as Dictionary).get("deck_id", "")) < str((b as Dictionary).get("deck_id", ""))
	)
	return {
		"ok": true,
		"error": "",
		"format": format_id,
		"content_hash": content_hash_value,
		"seed": seed,
		"factions": factions,
		"candidates": records,
		"candidate_count": records.size(),
		"counts_by_source": counts_by_source,
		"notes": notes,
	}
