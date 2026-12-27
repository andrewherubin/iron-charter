class_name DeckSpace
extends RefCounted
## Deterministic deck-space utility facade (Proposed "deckspace.v1" prototype).
## Delegates counting/enumeration to DeckCounting, sampling to DeckSampler,
## static features to DeckFeatures, shared canonical hashing/validation to
## DeckCommon, and starter workflows to DeckStarters. Neighbor/mutation helpers
## live here because they combine eligibility, validation, and hashing.
##
## Rules are never reimplemented: every emitted deck is validated through
## DeckValidation/MatchSetup, and format/tier parameters come from content.
## Counting is exact for counts fitting signed 64-bit integers (all current
## Gen-1 spaces do). The Proposed `solo` unlocked format is not in data/formats
## (DS-U3); use solo_unlocked_format() and inject it in memory.
##
## Public facade API (all static):
##   load_content(), solo_unlocked_format(), resolve_format_def(), faction_ids()
##   content_hash(), derive_seed(), canonical_cards(), canonical_deck()
##   deck_hash(), deck_signature(), validate_deck()
##   DeckCountingScript.prepare_space(), count_vectors(), enumerate_vectors(), count_census()
##   sample_deck(), sample_many(), features(), neighbors(), mutate()
## Starter workflows live in DeckStarters (starter_candidates, scoring/report,
## evaluate_starter_candidates). See tools/deck_space.py --help for the CLI.

const DeckCommonScript = preload("res://src/sim/deck_common.gd")
const DeckCountingScript = preload("res://src/sim/deck_counting.gd")
const DeckFeaturesScript = preload("res://src/sim/deck_features.gd")
const DeckSamplerScript = preload("res://src/sim/deck_sampler.gd")
const RngScript = preload("res://src/core/rng.gd")
const FEATURE_VERSION: String = "deckspace.v1"
const TOOL_VERSION: String = "deckspace.v1"


static func load_content(generation_id: String = "gen-01") -> Dictionary:
	return DeckCommonScript.load_content(generation_id)


static func solo_unlocked_format() -> Dictionary:
	return DeckCommonScript.solo_unlocked_format()


static func resolve_format_def(
	content: Dictionary, format_id: String, synthetic_formats: Dictionary = {}
) -> Dictionary:
	return DeckCommonScript.resolve_format_def(content, format_id, synthetic_formats)


static func faction_ids(content: Dictionary) -> Array[String]:
	return DeckCommonScript.faction_ids(content)


static func content_hash(content: Dictionary) -> String:
	return DeckCommonScript.content_hash(content)


static func derive_seed(domain: String, base_seed: int, extra: Array = []) -> int:
	return DeckCommonScript.derive_seed(domain, base_seed, extra)


static func canonical_cards(deck_def: Dictionary) -> Array:
	return DeckCommonScript.canonical_cards(deck_def)


static func canonical_deck(deck_def: Dictionary) -> Dictionary:
	return DeckCommonScript.canonical_deck(deck_def)


static func deck_hash(deck_def: Dictionary, content: Dictionary = {}) -> String:
	return DeckCommonScript.deck_hash(deck_def, content)


static func deck_signature(deck_def: Dictionary) -> String:
	return DeckCommonScript.deck_signature(deck_def)


static func validate_deck(deck_def: Dictionary, content: Dictionary, synthetic_formats: Dictionary = {}) -> Dictionary:
	return DeckCommonScript.validate_deck(deck_def, content, synthetic_formats)


static func prepare_space(
	content: Dictionary, format_def: Dictionary, primary: String, secondary: String = "", constraints: Dictionary = {}
) -> Dictionary:
	return DeckCountingScript.prepare_space(content, format_def, primary, secondary, constraints)


static func count_vectors(
	content: Dictionary, format_def: Dictionary, primary: String, secondary: String = "", constraints: Dictionary = {}
) -> Dictionary:
	return DeckCountingScript.count_vectors(content, format_def, primary, secondary, constraints)


static func enumerate_vectors(
	content: Dictionary,
	format_def: Dictionary,
	primary: String,
	secondary: String = "",
	constraints: Dictionary = {},
	limit: int = DeckCountingScript.DEFAULT_ENUMERATE_LIMIT
) -> Dictionary:
	return DeckCountingScript.enumerate_vectors(content, format_def, primary, secondary, constraints, limit)


static func count_census(content: Dictionary, format_id: String, options: Dictionary = {}) -> Dictionary:
	return DeckCountingScript.count_census(content, format_id, options)


static func sample_deck(format_id: String, primary: String, options: Dictionary = {}) -> Dictionary:
	return DeckSamplerScript.sample_deck(format_id, primary, options)


static func sample_many(format_id: String, primary: String, options: Dictionary = {}) -> Dictionary:
	return DeckSamplerScript.sample_many(format_id, primary, options)


static func features(deck_def: Dictionary, content: Dictionary) -> Dictionary:
	return DeckFeaturesScript.features(deck_def, content)


static func neighbors(deck_def: Dictionary, content: Dictionary, options: Dictionary = {}) -> Dictionary:
	## Enumerate legal single-move neighbors: transfer 1..max_transfer copies
	## between eligible cards and/or swap Leader/Doctrine. Every neighbor is
	## validated through DeckValidation/MatchSetup.
	var format_def := DeckCommonScript._resolve_for_deck(deck_def, content, options.get("synthetic_formats", {}))
	if format_def.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT", "neighbors": []}
	var validation := DeckCommonScript._validate_deck_rules(deck_def, content, options.get("synthetic_formats", {}))
	if not bool(validation.get("ok", false)):
		return {"ok": false, "error": str(validation.get("error", "INVALID_DECK")), "neighbors": []}
	var primary := str(deck_def.get("primary_faction", ""))
	var secondary_raw = deck_def.get("secondary_faction", null)
	var secondary := "" if secondary_raw == null else str(secondary_raw)
	var base_space := DeckCountingScript.prepare_space(content, format_def, primary, secondary, {})
	if not bool(base_space.get("ok", false)):
		return {"ok": false, "error": str(base_space.get("error", "INVALID_SPACE")), "neighbors": []}
	var card_infos: Dictionary = base_space["card_infos"]
	var current_counts: Dictionary = {}
	for raw in canonical_cards(deck_def):
		current_counts[str((raw as Dictionary)["card"])] = int((raw as Dictionary)["count"])
	var max_transfer := maxi(1, int(options.get("max_transfer", 1)))
	var max_neighbors := maxi(1, int(options.get("max_neighbors", 500)))
	var include_ld := bool(options.get("include_leader_doctrine", true))
	var synthetic_formats: Dictionary = (
		options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {}
	)
	var out: Array = []
	var seen: Dictionary = {}
	var truncated := false
	var source_ids: Array = current_counts.keys()
	source_ids.sort()
	var target_ids: Array = card_infos.keys()
	target_ids.sort()
	for raw_src in source_ids:
		var src := str(raw_src)
		var src_count := int(current_counts[src])
		if src_count <= 0:
			continue
		for raw_dst in target_ids:
			var dst := str(raw_dst)
			if dst == src:
				continue
			var dst_count := int(current_counts.get(dst, 0))
			var dst_max := int((card_infos[dst] as Dictionary).get("max_copies", 0))
			var max_k := mini(max_transfer, mini(src_count, dst_max - dst_count))
			for k in range(1, max_k + 1):
				if out.size() >= max_neighbors:
					truncated = true
					break
				var cand := _deck_with_counts(deck_def, current_counts, src, src_count - k, dst, dst_count + k)
				if _try_add_neighbor(
					out,
					seen,
					cand,
					content,
					synthetic_formats,
					{
						"kind": "transfer",
						"from": src,
						"to": dst,
						"count": k,
					}
				):
					pass
			if truncated:
				break
		if truncated:
			break
	if include_ld and not truncated:
		var leader := str(deck_def.get("leader", ""))
		for raw_l in DeckCommonScript.legal_leader_ids(content, primary):
			if out.size() >= max_neighbors:
				truncated = true
				break
			var lid := str(raw_l)
			if lid == leader:
				continue
			var cand_l := deck_def.duplicate(true)
			cand_l["leader"] = lid
			_try_add_neighbor(out, seen, cand_l, content, synthetic_formats, {"kind": "swap_leader", "to": lid})
		if not truncated:
			var doctrine := str(deck_def.get("doctrine", ""))
			for raw_d in DeckCommonScript.legal_doctrine_ids(content, primary):
				if out.size() >= max_neighbors:
					truncated = true
					break
				var did := str(raw_d)
				if did == doctrine:
					continue
				var cand_d := deck_def.duplicate(true)
				cand_d["doctrine"] = did
				_try_add_neighbor(out, seen, cand_d, content, synthetic_formats, {"kind": "swap_doctrine", "to": did})
	out.sort_custom(func(a, b): return str((a as Dictionary)["deck_hash"]) < str((b as Dictionary)["deck_hash"]))
	return {"ok": true, "error": "", "neighbors": out, "count": out.size(), "truncated": truncated}


static func _deck_with_counts(
	deck_def: Dictionary, current_counts: Dictionary, src: String, src_after: int, dst: String, dst_after: int
) -> Dictionary:
	var counts: Dictionary = current_counts.duplicate()
	if src_after <= 0:
		counts.erase(src)
	else:
		counts[src] = src_after
	if dst_after > 0:
		counts[dst] = dst_after
	var cards_arr: Array = []
	var ids: Array = counts.keys()
	ids.sort()
	for cid in ids:
		cards_arr.append({"card": str(cid), "count": int(counts[cid])})
	var cand := {
		"name": str(deck_def.get("name", "")),
		"generation": str(deck_def.get("generation", "")),
		"format": str(deck_def.get("format", "")),
		"primary_faction": str(deck_def.get("primary_faction", "")),
		"secondary_faction": deck_def.get("secondary_faction", null),
		"leader": str(deck_def.get("leader", "")),
		"doctrine": str(deck_def.get("doctrine", "")),
		"cards": cards_arr,
	}
	return cand


static func _try_add_neighbor(
	out: Array, seen: Dictionary, cand: Dictionary, content: Dictionary, synthetic_formats: Dictionary, move: Dictionary
) -> bool:
	var validation := DeckCommonScript._validate_deck_rules(cand, content, synthetic_formats)
	if not bool(validation.get("ok", false)):
		return false
	var hash := deck_hash(cand, content)
	if seen.has(hash):
		return false
	seen[hash] = true
	out.append({"deck_def": cand, "deck_hash": hash, "move": move})
	return true


static func mutate(
	deck_def: Dictionary, content: Dictionary, rng_or_seed: Variant = 0, options: Dictionary = {}
) -> Dictionary:
	## Pick one deterministic legal neighbor using an RNG object or integer seed.
	var rng
	if typeof(rng_or_seed) == TYPE_INT:
		rng = RngScript.new(int(rng_or_seed))
	else:
		rng = rng_or_seed
	var opts := options.duplicate()
	if not opts.has("include_leader_doctrine"):
		opts["include_leader_doctrine"] = false
	var made := neighbors(deck_def, content, opts)
	if not bool(made.get("ok", false)):
		return made
	var list: Array = made.get("neighbors", [])
	if list.is_empty():
		return {"ok": false, "error": "NO_LEGAL_NEIGHBORS", "neighbors_count": 0}
	var pick: int = rng.next_int(0, list.size() - 1)
	var chosen: Dictionary = list[pick]
	return {
		"ok": true,
		"error": "",
		"deck_def": chosen["deck_def"],
		"deck_hash": chosen["deck_hash"],
		"move": chosen["move"],
		"neighbors_count": list.size(),
		"truncated": bool(made.get("truncated", false)),
	}
