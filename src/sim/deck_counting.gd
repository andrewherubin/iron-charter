class_name DeckCounting
extends RefCounted
## Exact deck-space counting DP, bounded enumeration, and static census
## (deckspace.v1). Counts fit in signed 64-bit integers for current Gen-1 pools.
## Use DeckSpace facade methods or call directly.

const DeckCommonScript = preload("res://src/sim/deck_common.gd")
const FEATURE_VERSION: String = "deckspace.v1"
const DEFAULT_ENUMERATE_LIMIT: int = 50000
const CATEGORY_IDS: Array[String] = ["primary", "secondary", "dual"]
const CATEGORY_OPTION_KEY: Dictionary = {"primary": "p", "secondary": "s", "dual": "d"}
const ConstrainedScript = preload("res://src/sim/deck_counting_constrained.gd")


static func _base_constraints_from_recipe(recipe: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in ["fixed_cards", "tier_counts", "excluded_types", "excluded_cards"]:
		if recipe.has(key):
			var value = recipe[key]
			if value is Dictionary:
				out[key] = (value as Dictionary).duplicate(true)
			elif value is Array:
				out[key] = (value as Array).duplicate()
	return out


static func _card_is_eligible_category(card_def: Dictionary, primary: String, secondary: String) -> String:
	var out := ""
	var raw_factions = card_def.get("factions", [])
	if raw_factions is Array:
		var factions: Array = raw_factions
		if factions.size() >= 1 and factions.size() <= 2:
			var first := str(factions[0])
			if secondary == "":
				if factions.size() == 1 and first == primary:
					out = "primary"
			elif factions.size() == 1:
				if first == primary:
					out = "primary"
				elif first == secondary:
					out = "secondary"
			elif (
				factions.size() == 2
				and (str(factions[0]) == primary or str(factions[1]) == primary)
				and (str(factions[0]) == secondary or str(factions[1]) == secondary)
			):
				out = "dual"
	return out


static func _tier_order(content: Dictionary, fmt_deck: Dictionary) -> Array[String]:
	var tiers_by := DeckCommonScript._tiers_by_id(content)
	var ranked: Array = []
	for tier_id in tiers_by.keys():
		if str(tier_id) == "leader":
			continue
		var tier_def = tiers_by[tier_id]
		if not (tier_def is Dictionary):
			continue
		ranked.append({"id": str(tier_id), "rank": int((tier_def as Dictionary).get("rank", 0))})
	ranked.sort_custom(
		func(a, b):
			if int(a["rank"]) != int(b["rank"]):
				return int(a["rank"]) < int(b["rank"])
			return str(a["id"]) < str(b["id"])
	)
	var allowed_raw = fmt_deck.get("allowed_tiers", null)
	var out: Array[String] = []
	for raw in ranked:
		var tid := str(raw["id"])
		if allowed_raw is Array and not (allowed_raw as Array).has(tid):
			continue
		out.append(tid)
	return out


static func _ways_table(n: int, m: int, max_sum: int) -> Array:
	var table: Array = []
	for _c in range(n + 1):
		var row: Array = []
		row.resize(max_sum + 1)
		row.fill(0)
		table.append(row)
	if max_sum >= 0:
		(table[0] as Array)[0] = 1
	for c in range(1, n + 1):
		var prev: Array = table[c - 1]
		var cur: Array = table[c]
		for s in range(max_sum + 1):
			var total := 0
			var top := mini(m, s)
			for k in range(top + 1):
				total += int(prev[s - k])
			cur[s] = total
	return table


static func _encode_state(total: int, primary: int, secondary: int) -> int:
	return (total << 16) | (primary << 8) | secondary


static func _decode_state(key: int) -> Array:
	return [(key >> 16) & 0xFFFF, (key >> 8) & 0xFF, key & 0xFF]


static func _space_basic_error(
	content: Dictionary, format_def: Dictionary, primary: String, secondary: String
) -> String:
	if not (content is Dictionary) or not (format_def is Dictionary):
		return "INVALID_INPUT"
	var factions := DeckCommonScript.faction_ids(content)
	if not factions.has(primary):
		return "INVALID_PRIMARY_FACTION"
	if secondary != "" and (not factions.has(secondary) or secondary == primary):
		return "INVALID_SECONDARY_FACTION"
	var fmt_deck: Dictionary = format_def.get("deck", {}) if format_def.get("deck", {}) is Dictionary else {}
	if bool(fmt_deck.get("mono_faction", false)) and secondary != "":
		return "ILLEGAL_FACTION"
	return ""


static func _int_dict(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if value is Dictionary:
		for key in (value as Dictionary).keys():
			out[str(key)] = int((value as Dictionary)[key])
	return out


static func _has_constraint_fields(fmt_deck: Dictionary) -> bool:
	for key in ["min_type_counts", "max_type_counts", "coalition"]:
		var value = fmt_deck.get(key, null)
		if value is Dictionary and not (value as Dictionary).is_empty():
			return true
	return false


static func prepare_space(
	content: Dictionary, format_def: Dictionary, primary: String, secondary: String = "", constraints: Dictionary = {}
) -> Dictionary:
	## Build the exact DP structures for a format/faction space plus optional
	## base constraints: fixed_cards, tier_counts, excluded_types, excluded_cards.
	## Returns {ok, error, feasible, count, ...}.
	var basic_error := _space_basic_error(content, format_def, primary, secondary)
	if basic_error != "":
		return {"ok": false, "error": basic_error, "feasible": false, "count": 0}
	var content_obj: Dictionary = content
	var fmt: Dictionary = format_def
	var fmt_deck: Dictionary = fmt.get("deck", {}) if fmt.get("deck", {}) is Dictionary else {}
	if _has_constraint_fields(fmt_deck):
		return ConstrainedScript.prepare_space(content_obj, fmt, primary, secondary, constraints)
	var format_id := str(fmt.get("id", ""))
	var size := int(fmt_deck.get("size", 40))
	var max_copies := int(fmt_deck.get("max_copies", 3))
	var min_primary_only := int(fmt_deck.get("min_primary_only", 20))
	var max_secondary_only := int(fmt_deck.get("max_secondary_only", 12))
	var max_dual := int(fmt_deck.get("max_dual_faction", 8))
	var tier_max_raw = fmt_deck.get("tier_max_copies", {})
	var tier_limits_raw = fmt_deck.get("tier_copy_limits", {})
	var tier_max: Dictionary = tier_max_raw if tier_max_raw is Dictionary else {}
	var tier_limits_override: Dictionary = tier_limits_raw if tier_limits_raw is Dictionary else {}
	var banned: Array = []
	var banned_raw = fmt.get("banned_cards", [])
	if banned_raw is Array:
		banned = banned_raw
	var tiers_by := DeckCommonScript._tiers_by_id(content_obj)
	var tier_order := _tier_order(content_obj, fmt_deck)
	var tier_limits: Dictionary = {}
	for tid in tier_order:
		var tdef = tiers_by.get(tid, {})
		var limit := int((tdef as Dictionary).get("shared_copy_limit", 0)) if tdef is Dictionary else 0
		if tier_limits_override.has(tid):
			limit = int(tier_limits_override[tid])
		tier_limits[tid] = limit
	var excluded_types := {}
	var excluded_types_raw = constraints.get("excluded_types", [])
	if excluded_types_raw is Array:
		for raw_type in excluded_types_raw:
			excluded_types[str(raw_type)] = true
	var excluded_cards := {}
	var excluded_cards_raw = constraints.get("excluded_cards", [])
	if excluded_cards_raw is Array:
		for raw_id in excluded_cards_raw:
			excluded_cards[str(raw_id)] = true
	var fixed_raw = constraints.get("fixed_cards", {})
	var fixed_counts: Dictionary = {}
	if fixed_raw is Dictionary:
		for raw_id in fixed_raw.keys():
			fixed_counts[str(raw_id)] = int(fixed_raw[raw_id])
	# Eligible cards before fixed/excluded removal.
	var card_infos: Dictionary = {}
	var variable_infos: Dictionary = {}
	var cards_raw = content_obj.get("cards", [])
	if cards_raw is Array:
		for raw_card in cards_raw:
			if not (raw_card is Dictionary):
				continue
			var card: Dictionary = raw_card
			var card_id := str(card.get("id", ""))
			if card_id == "" or banned.has(card_id):
				continue
			var tier_id := str(card.get("tier", ""))
			if not tier_order.has(tier_id):
				continue
			var tier_def = tiers_by.get(tier_id, null)
			if not (tier_def is Dictionary):
				continue
			var category := _card_is_eligible_category(card, primary, secondary)
			if category == "":
				continue
			var card_type := str(card.get("type", ""))
			if excluded_types.has(card_type):
				continue
			var limit := max_copies
			if tier_max.has(tier_id):
				limit = int(tier_max[tier_id])
			var info := {
				"id": card_id,
				"name": str(card.get("name", card_id)),
				"tier": tier_id,
				"category": category,
				"type": card_type,
				"mana_value": int(card.get("mana_value", 0)),
				"max_copies": maxi(0, limit),
				"def": card,
			}
			card_infos[card_id] = info
			if not excluded_cards.has(card_id):
				variable_infos[card_id] = info
	# Apply fixed card counts.
	var fixed_totals := {
		"total": 0,
		"primary": 0,
		"secondary": 0,
		"dual": 0,
		"tier": {},
	}
	var infeasible := false
	for raw_id in fixed_counts.keys():
		var cid := str(raw_id)
		var count := int(fixed_counts[raw_id])
		if count < 0:
			return {"ok": false, "error": "INVALID_FIXED_CARD_COUNT", "feasible": false, "count": 0}
		if count == 0:
			variable_infos.erase(cid)
			continue
		if not card_infos.has(cid):
			return {"ok": false, "error": "FIXED_CARD_INELIGIBLE", "feasible": false, "count": 0}
		var info_fixed: Dictionary = card_infos[cid]
		if count > int(info_fixed.get("max_copies", 0)):
			infeasible = true
			continue
		fixed_totals["total"] = int(fixed_totals["total"]) + count
		var cat := str(info_fixed.get("category", ""))
		fixed_totals[cat] = int(fixed_totals.get(cat, 0)) + count
		var tier_id := str(info_fixed.get("tier", ""))
		var tier_fixed: Dictionary = fixed_totals["tier"]
		tier_fixed[tier_id] = int(tier_fixed.get(tier_id, 0)) + count
		variable_infos.erase(cid)
	# Apply tier quotas (partial exact tier totals allowed).
	var tier_quota_raw = constraints.get("tier_counts", {})
	var tier_quotas: Dictionary = {}
	if tier_quota_raw is Dictionary:
		for raw_tier in tier_quota_raw.keys():
			var tid2 := str(raw_tier)
			var q := int(tier_quota_raw[raw_tier])
			if q < 0:
				infeasible = true
				continue
			if not tier_limits.has(tid2):
				if q > 0:
					infeasible = true
				continue
			tier_quotas[tid2] = q
	# Fixed tier caps check.
	for tid3 in tier_limits.keys():
		var fixed_tier := int((fixed_totals["tier"] as Dictionary).get(tid3, 0))
		if fixed_tier > int(tier_limits[tid3]):
			infeasible = true
	var fixed_total := int(fixed_totals["total"])
	var size_rem := size - fixed_total
	if size_rem < 0:
		infeasible = true
	var fixed_primary := int(fixed_totals["primary"])
	var fixed_secondary := int(fixed_totals["secondary"])
	var fixed_dual := int(fixed_totals["dual"])
	var min_primary_rem := maxi(0, min_primary_only - fixed_primary)
	var max_secondary_rem := max_secondary_only - fixed_secondary
	var max_dual_rem := max_dual - fixed_dual
	if max_secondary_rem < 0 or max_dual_rem < 0:
		infeasible = true
	if secondary == "":
		# Mono: no secondary/dual categories exist; every card is primary.
		max_secondary_rem = maxi(0, max_secondary_rem)
		max_dual_rem = maxi(0, max_dual_rem)
	else:
		max_secondary_rem = maxi(0, max_secondary_rem)
		max_dual_rem = maxi(0, max_dual_rem)
	# Group variable cards by tier/category.
	var groups: Array = []
	var tier_group_map: Dictionary = {}
	for tid4 in tier_order:
		var tier_map: Dictionary = {}
		for cat2 in CATEGORY_IDS:
			var ids: Array = []
			var group_max := max_copies
			if tier_max.has(tid4):
				group_max = int(tier_max[tid4])
			for cid2 in variable_infos.keys():
				var info2: Dictionary = variable_infos[cid2]
				if str(info2.get("tier", "")) == tid4 and str(info2.get("category", "")) == cat2:
					ids.append(str(cid2))
			ids.sort()
			if ids.is_empty():
				tier_map[cat2] = -1
				continue
			var idx := groups.size()
			var group := {
				"tier": tid4,
				"category": cat2,
				"card_ids": ids,
				"n": ids.size(),
				"max_copies": group_max,
				"ways": [],
			}
			groups.append(group)
			tier_map[cat2] = idx
		tier_group_map[tid4] = tier_map
	# Build per-tier options and DP layers.
	var tier_options: Array = []
	var dp_layers: Array = []
	var dp: Dictionary = {_encode_state(0, 0, 0): 1}
	dp_layers.append(dp)
	var category_bounds := {
		"primary": size_rem,
		"secondary": mini(size_rem, max_secondary_rem),
		"dual": mini(size_rem, max_dual_rem),
	}
	for tid5 in tier_order:
		var tier_limit := int(tier_limits.get(tid5, 0))
		var fixed_tier := int((fixed_totals["tier"] as Dictionary).get(tid5, 0))
		var remaining_cap := tier_limit - fixed_tier
		if remaining_cap < 0:
			infeasible = true
			remaining_cap = 0
		var exact_quota := -1
		if tier_quotas.has(tid5):
			exact_quota = int(tier_quotas[tid5]) - fixed_tier
			if exact_quota < 0 or exact_quota > remaining_cap:
				infeasible = true
				exact_quota = 0
			remaining_cap = mini(remaining_cap, exact_quota)
		var tier_max_total := exact_quota if exact_quota >= 0 else remaining_cap
		tier_max_total = mini(tier_max_total, size_rem)
		var tier_map2: Dictionary = tier_group_map[tid5]
		var group_tables: Dictionary = {}
		var group_max_sums: Dictionary = {}
		for cat3 in CATEGORY_IDS:
			var gidx := int(tier_map2.get(cat3, -1))
			if gidx < 0:
				group_tables[cat3] = _ways_table(0, 0, 0)
				group_max_sums[cat3] = 0
				continue
			var group2: Dictionary = groups[gidx]
			var n_cards := int(group2["n"])
			var m_cards := int(group2["max_copies"])
			var max_sum := mini(tier_max_total, n_cards * m_cards)
			var table := _ways_table(n_cards, m_cards, max_sum)
			(group2 as Dictionary)["ways"] = table
			group_tables[cat3] = table
			group_max_sums[cat3] = max_sum
		var p_cap := mini(mini(int(group_max_sums["primary"]), tier_max_total), int(category_bounds["primary"]))
		var s_cap := mini(mini(int(group_max_sums["secondary"]), tier_max_total), int(category_bounds["secondary"]))
		var d_cap := mini(mini(int(group_max_sums["dual"]), tier_max_total), int(category_bounds["dual"]))
		var options: Array = []
		for p in range(p_cap + 1):
			var wp := _ways_lookup(
				group_tables["primary"],
				(
					int((groups[int(tier_map2["primary"])] as Dictionary).get("n", 0))
					if int(tier_map2["primary"]) >= 0
					else 0
				),
				p
			)
			if wp == 0:
				continue
			for s in range(s_cap + 1):
				if p + s > tier_max_total:
					break
				var ws := _ways_lookup(
					group_tables["secondary"],
					(
						int((groups[int(tier_map2["secondary"])] as Dictionary).get("n", 0))
						if int(tier_map2["secondary"]) >= 0
						else 0
					),
					s
				)
				if ws == 0:
					continue
				for d in range(d_cap + 1):
					var total_alloc := p + s + d
					if total_alloc > tier_max_total:
						break
					if exact_quota >= 0 and total_alloc != exact_quota:
						continue
					var wd := _ways_lookup(
						group_tables["dual"],
						(
							int((groups[int(tier_map2["dual"])] as Dictionary).get("n", 0))
							if int(tier_map2["dual"]) >= 0
							else 0
						),
						d
					)
					if wd == 0:
						continue
					(
						options
						. append(
							{
								"p": p,
								"s": s,
								"d": d,
								"t": total_alloc,
								"weight": wp * ws * wd,
							}
						)
					)
		tier_options.append(options)
		# Advance DP.
		var new_dp: Dictionary = {}
		if not infeasible:
			for state_key in dp.keys():
				var decoded := _decode_state(int(state_key))
				var tot := int(decoded[0])
				var prim := int(decoded[1])
				var sec := int(decoded[2])
				var dual := tot - prim - sec
				var base_weight := int(dp[state_key])
				for raw_opt in options:
					var opt: Dictionary = raw_opt
					var nt := tot + int(opt["t"])
					if nt > size_rem:
						continue
					var np := prim + int(opt["p"])
					var ns := sec + int(opt["s"])
					var nd := dual + int(opt["d"])
					if ns > max_secondary_rem or nd > max_dual_rem:
						continue
					var nkey := _encode_state(nt, np, ns)
					new_dp[nkey] = int(new_dp.get(nkey, 0)) + base_weight * int(opt["weight"])
		dp = new_dp
		dp_layers.append(dp)
	# Final states and count.
	var final_states: Dictionary = {}
	var total_count := 0
	if not infeasible:
		for key2 in dp.keys():
			var dec := _decode_state(int(key2))
			var tot2 := int(dec[0])
			var prim2 := int(dec[1])
			var sec2 := int(dec[2])
			var dual2 := tot2 - prim2 - sec2
			if tot2 != size_rem or prim2 < min_primary_rem or sec2 > max_secondary_rem or dual2 > max_dual_rem:
				continue
			if secondary == "" and (sec2 != 0 or dual2 != 0):
				continue
			final_states[key2] = int(dp[key2])
			total_count += int(dp[key2])
	var prepared := {
		"ok": true,
		"error": "",
		"feasible": (not infeasible) and total_count > 0,
		"infeasible": infeasible,
		"count": total_count if not infeasible else 0,
		"format_id": format_id,
		"format_def": fmt,
		"primary": primary,
		"secondary": secondary,
		"size": size,
		"max_copies": max_copies,
		"min_primary_only": min_primary_only,
		"max_secondary_only": max_secondary_only,
		"max_dual": max_dual,
		"tier_order": tier_order,
		"tier_limits": tier_limits,
		"tier_max": tier_max,
		"card_infos": card_infos,
		"variable_infos": variable_infos,
		"fixed_counts": fixed_counts,
		"fixed_totals": fixed_totals,
		"size_rem": size_rem,
		"min_primary_rem": min_primary_rem,
		"max_secondary_rem": max_secondary_rem,
		"max_dual_rem": max_dual_rem,
		"groups": groups,
		"tier_group_map": tier_group_map,
		"tier_options": tier_options,
		"dp_layers": dp_layers,
		"final_states": final_states,
	}
	prepared["space_signature"] = _space_signature(prepared)
	return prepared


static func _ways_lookup(table: Array, cards: int, target: int) -> int:
	if cards < 0 or cards >= table.size():
		return 0 if target != 0 or cards != 0 else 1
	var row: Array = table[cards]
	if target < 0 or target >= row.size():
		return 0
	return int(row[target])


static func _space_signature(prepared: Dictionary) -> String:
	var groups_sig: Array = []
	for raw in prepared.get("groups", []):
		var g: Dictionary = raw
		groups_sig.append("%s/%s/%d/%d" % [str(g["tier"]), str(g["category"]), int(g["n"]), int(g["max_copies"])])
	var payload := {
		"format": str(prepared.get("format_id", "")),
		"size": int(prepared.get("size", 0)),
		"min_primary": int(prepared.get("min_primary_only", 0)),
		"max_secondary": int(prepared.get("max_secondary_only", 0)),
		"max_dual": int(prepared.get("max_dual", 0)),
		"tier_order": prepared.get("tier_order", []),
		"tier_limits": prepared.get("tier_limits", {}),
		"fixed_totals": prepared.get("fixed_totals", {}),
		"groups": groups_sig,
	}
	return JSON.stringify(payload, "", true).sha256_text()


static func count_prepared(space: Dictionary) -> Dictionary:
	if not bool(space.get("ok", false)):
		return {"ok": false, "error": str(space.get("error", "INVALID_SPACE")), "count": 0}
	return {
		"ok": true,
		"error": "",
		"count": int(space.get("count", 0)),
		"feasible": bool(space.get("feasible", false)),
		"space_signature": str(space.get("space_signature", "")),
	}


static func count_vectors(
	content: Dictionary, format_def: Dictionary, primary: String, secondary: String = "", constraints: Dictionary = {}
) -> Dictionary:
	var space := prepare_space(content, format_def, primary, secondary, constraints)
	return count_prepared(space)


static func enumerate_vectors(
	content: Dictionary,
	format_def: Dictionary,
	primary: String,
	secondary: String = "",
	constraints: Dictionary = {},
	limit: int = DEFAULT_ENUMERATE_LIMIT
) -> Dictionary:
	var space := prepare_space(content, format_def, primary, secondary, constraints)
	if not bool(space.get("ok", false)):
		return {
			"ok": false,
			"error": str(space.get("error", "INVALID_SPACE")),
			"count": 0,
			"vectors": [],
			"truncated": false,
		}
	var count := int(space.get("count", 0))
	if count == 0:
		return {"ok": true, "error": "", "count": 0, "vectors": [], "truncated": false}
	var out: Array = []
	var capped := maxi(0, int(limit))
	var tier_count := (space["tier_order"] as Array).size()
	var chosen: Array = []
	chosen.resize(tier_count)
	var entries: Array = []
	for key in (space["final_states"] as Dictionary).keys():
		entries.append({"key": int(key), "weight": int((space["final_states"] as Dictionary)[key])})
	entries.sort_custom(func(a, b): return int(a["key"]) < int(b["key"]))
	if str(space.get("state_mode", "")) == "constrained":
		return ConstrainedScript.enumerate(space, limit)
	for raw_entry in entries:
		if out.size() >= capped:
			break
		_enum_tier_rec(space, tier_count - 1, int((raw_entry as Dictionary)["key"]), chosen, out, capped)
	var vectors: Array = []
	for raw_counts in out:
		vectors.append(_sorted_counts_dict(raw_counts))
	return {
		"ok": true,
		"error": "",
		"count": count,
		"vectors": vectors,
		"truncated": vectors.size() < count,
	}


static func _enum_tier_rec(
	space: Dictionary, tier_idx: int, state_key: int, chosen: Array, out: Array, limit: int
) -> void:
	if out.size() >= limit:
		return
	if tier_idx < 0:
		if state_key == 0:
			_process_enum_sequence(space, chosen, out, limit)
		return
	var decoded := _decode_state(state_key)
	var st := int(decoded[0])
	var sp := int(decoded[1])
	var ss := int(decoded[2])
	var options: Array = (space["tier_options"] as Array)[tier_idx]
	var prev_layer: Dictionary = (space["dp_layers"] as Array)[tier_idx]
	for raw_opt in options:
		var opt: Dictionary = raw_opt
		var pt := st - int(opt["t"])
		var pp := sp - int(opt["p"])
		var ps := ss - int(opt["s"])
		if pt < 0 or pp < 0 or ps < 0:
			continue
		var pkey := _encode_state(pt, pp, ps)
		if not prev_layer.has(pkey):
			continue
		chosen[tier_idx] = {"p": int(opt["p"]), "s": int(opt["s"]), "d": int(opt["d"])}
		_enum_tier_rec(space, tier_idx - 1, pkey, chosen, out, limit)
		if out.size() >= limit:
			return


static func _process_enum_sequence(space: Dictionary, chosen: Array, out: Array, limit: int) -> void:
	var tier_order: Array = space["tier_order"]
	var group_map: Dictionary = space["tier_group_map"]
	var groups: Array = space["groups"]
	var group_lists: Array = []
	for ti in range(tier_order.size()):
		var tid := str(tier_order[ti])
		var talloc: Dictionary = chosen[ti]
		for cat in CATEGORY_IDS:
			var target := int(talloc.get(str(CATEGORY_OPTION_KEY.get(cat, "p")), 0))
			if target <= 0:
				continue
			var gidx := int((group_map[tid] as Dictionary).get(cat, -1))
			if gidx < 0:
				return
			var group: Dictionary = groups[gidx]
			var gv := _enumerate_group(group["card_ids"], target, int(group["max_copies"]))
			if gv.is_empty():
				return
			group_lists.append({"card_ids": group["card_ids"], "vectors": gv})
	var base: Dictionary = {}
	var fixed_counts: Dictionary = space["fixed_counts"]
	for cid in fixed_counts.keys():
		var fc := int(fixed_counts[cid])
		if fc > 0:
			base[str(cid)] = fc
	_expand_group_product(group_lists, 0, base, out, limit)


static func _expand_group_product(group_lists: Array, index: int, current: Dictionary, out: Array, limit: int) -> void:
	if out.size() >= limit:
		return
	if index >= group_lists.size():
		out.append(current.duplicate())
		return
	var entry: Dictionary = group_lists[index]
	var card_ids: Array = entry["card_ids"]
	var vectors: Array = entry["vectors"]
	for raw_vec in vectors:
		if out.size() >= limit:
			return
		var gv: Array = raw_vec
		var next: Dictionary = current.duplicate()
		for i in range(card_ids.size()):
			var c := int(gv[i])
			if c > 0:
				next[str(card_ids[i])] = c
		_expand_group_product(group_lists, index + 1, next, out, limit)


static func _enumerate_group(card_ids: Array, target: int, max_copy: int) -> Array:
	var out: Array = []
	var n := card_ids.size()
	if n == 0:
		if target == 0:
			out.append([])
		return out
	var table := _ways_table(n, max_copy, target)
	if _ways_lookup(table, n, target) == 0:
		return out
	_enum_group_rec(n, 0, target, max_copy, table, [], out)
	return out


static func _enum_group_rec(
	n: int, index: int, remaining: int, max_copy: int, table: Array, prefix: Array, out: Array
) -> void:
	if index == n - 1:
		if remaining >= 0 and remaining <= max_copy:
			var last: Array = prefix.duplicate()
			last.append(remaining)
			out.append(last)
		return
	var remaining_cards := n - index - 1
	var low := maxi(0, remaining - remaining_cards * max_copy)
	var high := mini(max_copy, remaining)
	for c in range(low, high + 1):
		var rest := remaining - c
		if _ways_lookup(table, remaining_cards, rest) == 0:
			continue
		prefix.append(c)
		_enum_group_rec(n, index + 1, rest, max_copy, table, prefix, out)
		prefix.pop_back()


static func _sorted_counts_dict(raw_counts: Dictionary) -> Dictionary:
	var keys: Array = raw_counts.keys()
	keys.sort()
	var out: Dictionary = {}
	for key in keys:
		if int(raw_counts[key]) > 0:
			out[str(key)] = int(raw_counts[key])
	return out


static func _base_profile_key(
	content: Dictionary, format_def: Dictionary, primary: String, secondary: String
) -> String:
	## Lightweight profile key for census DP caching (base constraints only).
	var fmt_deck: Dictionary = format_def.get("deck", {}) if format_def.get("deck", {}) is Dictionary else {}
	var tier_order := _tier_order(content, fmt_deck)
	var tiers_by := DeckCommonScript._tiers_by_id(content)
	var tier_limits: Dictionary = {}
	var tier_max: Dictionary = {}
	var raw_limits = fmt_deck.get("tier_copy_limits", {})
	var raw_max = fmt_deck.get("tier_max_copies", {})
	for tid in tier_order:
		var tdef = tiers_by.get(tid, {})
		var limit := int((tdef as Dictionary).get("shared_copy_limit", 0)) if tdef is Dictionary else 0
		if raw_limits is Dictionary and (raw_limits as Dictionary).has(tid):
			limit = int((raw_limits as Dictionary)[tid])
		tier_limits[tid] = limit
		var cmax := int(fmt_deck.get("max_copies", 3))
		if raw_max is Dictionary and (raw_max as Dictionary).has(tid):
			cmax = int((raw_max as Dictionary)[tid])
		tier_max[tid] = cmax
	var banned: Array = []
	var banned_raw = format_def.get("banned_cards", [])
	if banned_raw is Array:
		banned = banned_raw
	var counts: Dictionary = {}
	for tid2 in tier_order:
		counts[tid2] = {
			"primary": 0,
			"secondary": 0,
			"dual": 0,
			"types": {"primary": {}, "secondary": {}, "dual": {}},
		}
	var cards_raw = content.get("cards", [])
	if cards_raw is Array:
		for raw_card in cards_raw:
			if not (raw_card is Dictionary):
				continue
			var card: Dictionary = raw_card
			if banned.has(str(card.get("id", ""))):
				continue
			var tier_id := str(card.get("tier", ""))
			if not tier_order.has(tier_id):
				continue
			if not tiers_by.has(tier_id) or not (tiers_by[tier_id] is Dictionary):
				continue
			var category := _card_is_eligible_category(card, primary, secondary)
			if category == "":
				continue
			counts[tier_id][category] = int(counts[tier_id][category]) + 1
			var type_counts: Dictionary = counts[tier_id]["types"][category]
			var card_type := str(card.get("type", ""))
			type_counts[card_type] = int(type_counts.get(card_type, 0)) + 1
	var payload := {
		"size": int(fmt_deck.get("size", 40)),
		"max_copies": int(fmt_deck.get("max_copies", 3)),
		"min_primary": int(fmt_deck.get("min_primary_only", 20)),
		"max_secondary": int(fmt_deck.get("max_secondary_only", 12)),
		"max_dual": int(fmt_deck.get("max_dual_faction", 8)),
		"tier_order": tier_order,
		"tier_limits": tier_limits,
		"tier_max": tier_max,
		"counts": counts,
		"min_type_counts": _int_dict(fmt_deck.get("min_type_counts", {})),
		"max_type_counts": _int_dict(fmt_deck.get("max_type_counts", {})),
		"coalition": fmt_deck.get("coalition", {}),
	}
	return JSON.stringify(payload, "", true)


static func count_census(content: Dictionary, format_id: String, options: Dictionary = {}) -> Dictionary:
	## Exact census over mono spaces and (if allowed) ordered coalitions.
	## Options: synthetic_formats, factions (array filter), include_coalitions.
	var synthetic_formats: Dictionary = (
		options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {}
	)
	var format_def := DeckCommonScript._format_for_reading(content, format_id, synthetic_formats)
	if format_def.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT", "format": format_id}
	var fmt_deck: Dictionary = format_def.get("deck", {}) if format_def.get("deck", {}) is Dictionary else {}
	var mono_only := bool(fmt_deck.get("mono_faction", false))
	var all_factions := DeckCommonScript.faction_ids(content)
	var chosen: Array[String] = []
	var filter_raw = options.get("factions", null)
	if filter_raw is Array:
		for raw_f in filter_raw:
			var fid := str(raw_f)
			if all_factions.has(fid) and not chosen.has(fid):
				chosen.append(fid)
	else:
		for fid2 in all_factions:
			chosen.append(fid2)
	if chosen.is_empty():
		return {
			"ok": false,
			"error": "NO_FACTIONS",
			"format": format_id,
		}
	var ld_pairs: Dictionary = {}
	for fid3 in all_factions:
		ld_pairs[fid3] = (
			DeckCommonScript.legal_leader_ids(content, fid3).size()
			* DeckCommonScript.legal_doctrine_ids(content, fid3).size()
		)
	var cache: Dictionary = {}
	var mono: Dictionary = {}
	var mono_vectors := 0
	var mono_configs := 0
	for fid4 in chosen:
		var key := _base_profile_key(content, format_def, fid4, "")
		var count := 0
		if cache.has(key):
			count = int(cache[key])
		else:
			var space := prepare_space(content, format_def, fid4, "")
			if not bool(space.get("ok", false)):
				return {"ok": false, "error": str(space.get("error", "INVALID_SPACE")), "format": format_id}
			count = int(space.get("count", 0))
			cache[key] = count
		var pair_count := int(ld_pairs.get(fid4, 0))
		var configs := count * pair_count
		mono[fid4] = {
			"card_vectors": count,
			"leader_doctrine_pairs": pair_count,
			"configurations": configs,
		}
		mono_vectors += count
		mono_configs += configs
	var coalitions: Dictionary = {}
	var coalition_pairs := 0
	var coalition_vectors := 0
	var coalition_configs := 0
	var include_coalitions := bool(options.get("include_coalitions", true))
	if not mono_only and include_coalitions:
		for primary in chosen:
			for secondary in chosen:
				if secondary == primary:
					continue
				var key2 := "coalition|" + _base_profile_key(content, format_def, primary, secondary)
				var count2 := 0
				if cache.has(key2):
					count2 = int(cache[key2])
				else:
					var space2 := prepare_space(content, format_def, primary, secondary)
					if not bool(space2.get("ok", false)):
						return {
							"ok": false,
							"error": str(space2.get("error", "INVALID_SPACE")),
							"format": format_id,
						}
					count2 = int(space2.get("count", 0))
					cache[key2] = count2
				var pair_count2 := int(ld_pairs.get(primary, 0))
				var configs2 := count2 * pair_count2
				var pair_key := "%s->%s" % [primary, secondary]
				coalitions[pair_key] = {
					"primary_faction": primary,
					"secondary_faction": secondary,
					"card_vectors": count2,
					"leader_doctrine_pairs": pair_count2,
					"configurations": configs2,
				}
				coalition_pairs += 1
				coalition_vectors += count2
				coalition_configs += configs2
	return {
		"ok": true,
		"error": "",
		"format": format_id,
		"content_hash": DeckCommonScript.content_hash(content),
		"feature_version": FEATURE_VERSION,
		"mono_faction_only": mono_only,
		"factions": chosen,
		"leader_doctrine_pairs_per_faction": ld_pairs,
		"mono": mono,
		"coalitions": coalitions,
		"totals":
		{
			"mono_card_vectors": mono_vectors,
			"mono_configurations": mono_configs,
			"coalition_pairs": coalition_pairs,
			"coalition_card_vectors": coalition_vectors,
			"coalition_configurations": coalition_configs,
			"total_card_vectors": mono_vectors + coalition_vectors,
			"total_configurations": mono_configs + coalition_configs,
		},
		"dp_profile_cache_entries": cache.size(),
	}
