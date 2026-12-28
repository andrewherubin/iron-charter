class_name DeckCountingConstrained
extends RefCounted
## Constrained exact deck-space DP, enumeration, and sampling for reset formats
## with min_type_counts/max_type_counts/coalition rules. Used by DeckCounting
## and DeckSampler; legacy formats keep the original DeckCounting path.

const DeckCommonScript = preload("res://src/sim/deck_common.gd")
const CATEGORY_IDS: Array[String] = ["primary", "secondary", "dual"]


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


static func _int_dict(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if value is Dictionary:
		for key in (value as Dictionary).keys():
			out[str(key)] = int((value as Dictionary)[key])
	return out


static func _secondary_pips(card_def: Dictionary, secondary: String) -> int:
	var cost = card_def.get("cost", {})
	if not (cost is Dictionary):
		return 0
	var pips = (cost as Dictionary).get("pips", {})
	if not (pips is Dictionary):
		return 0
	return int((pips as Dictionary).get(secondary, 0))


static func _encode_values(values: Array) -> int:
	var key := 0
	for raw in values:
		key = (key << 6) | (int(raw) & 0x3F)
	return key


static func _decode_values(key: int, count: int) -> Array:
	var out: Array = []
	out.resize(count)
	var remaining := key
	for i in range(count - 1, -1, -1):
		out[i] = remaining & 0x3F
		remaining = remaining >> 6
	return out


static func prepare_space(
	content_obj: Dictionary, fmt: Dictionary, primary: String, secondary: String, constraints: Dictionary
) -> Dictionary:
	var fmt_deck: Dictionary = fmt.get("deck", {}) if fmt.get("deck", {}) is Dictionary else {}
	var format_id := str(fmt.get("id", ""))
	var size := int(fmt_deck.get("size", 40))
	var max_copies := int(fmt_deck.get("max_copies", 3))
	var min_primary_only := int(fmt_deck.get("min_primary_only", 20))
	var max_secondary_only := int(fmt_deck.get("max_secondary_only", 12))
	var max_dual := int(fmt_deck.get("max_dual_faction", 8))
	var min_type_counts := _int_dict(fmt_deck.get("min_type_counts", {}))
	var max_type_counts := _int_dict(fmt_deck.get("max_type_counts", {}))
	var coalition: Dictionary = fmt_deck.get("coalition", {}) if fmt_deck.get("coalition", {}) is Dictionary else {}
	var coalition_pip_cap := int(coalition.get("secondary_only_non_unit_max_pips", 1))
	var coalition_min_units := int(coalition.get("min_secondary_dual_units", 0))
	var coalition_relax := int(coalition.get("secondary_pip_cap_relax_units", 0))
	var coalition_active := secondary != "" and not coalition.is_empty()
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
			var high_pip := false
			if coalition_active and category == "secondary" and card_type != "unit":
				high_pip = _secondary_pips(card, secondary) > coalition_pip_cap
			var info := {
				"id": card_id,
				"name": str(card.get("name", card_id)),
				"tier": tier_id,
				"category": category,
				"type": card_type,
				"high_pip": high_pip,
				"mana_value": int(card.get("mana_value", 0)),
				"max_copies": maxi(0, limit),
				"def": card,
			}
			card_infos[card_id] = info
			if not excluded_cards.has(card_id):
				variable_infos[card_id] = info
	var fixed_totals := {
		"total": 0,
		"primary": 0,
		"secondary": 0,
		"dual": 0,
		"tier": {},
		"type": {},
		"coalition_units": 0,
		"coalition_high_pip": 0,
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
		var fixed_tier: Dictionary = fixed_totals["tier"]
		var fixed_tier_id := str(info_fixed.get("tier", ""))
		fixed_tier[fixed_tier_id] = int(fixed_tier.get(fixed_tier_id, 0)) + count
		var fixed_type := str(info_fixed.get("type", ""))
		var fixed_type_map: Dictionary = fixed_totals["type"]
		fixed_type_map[fixed_type] = int(fixed_type_map.get(fixed_type, 0)) + count
		if cat == "secondary" or cat == "dual":
			if fixed_type == "unit":
				fixed_totals["coalition_units"] = int(fixed_totals["coalition_units"]) + count
			elif cat == "secondary" and bool(info_fixed.get("high_pip", false)):
				fixed_totals["coalition_high_pip"] = 1
		variable_infos.erase(cid)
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
	for tid3 in tier_limits.keys():
		var fixed_tier_count := int((fixed_totals["tier"] as Dictionary).get(tid3, 0))
		if fixed_tier_count > int(tier_limits[tid3]):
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
	max_secondary_rem = maxi(0, max_secondary_rem)
	max_dual_rem = maxi(0, max_dual_rem)
	# Build extra state dimensions for type constraints and coalition rules.
	var extra_names: Array = []
	var extra_roles: Array = []
	var extra_types: Array = []
	var extra_caps: Array = []
	var extra_modes: Array = []
	var type_dim_types: Array[String] = []
	var fixed_type_map: Dictionary = fixed_totals["type"]
	var max_var_by_type: Dictionary = {}
	for vid in variable_infos.keys():
		var vinfo: Dictionary = variable_infos[vid]
		var vtype := str(vinfo.get("type", ""))
		max_var_by_type[vtype] = int(max_var_by_type.get(vtype, 0)) + int(vinfo.get("max_copies", 0))
	for raw_type_key in ["unit", "infrastructure", "directive", "operation"]:
		var ctype := str(raw_type_key)
		if not min_type_counts.has(ctype) and not max_type_counts.has(ctype):
			continue
		var fixed_t := int(fixed_type_map.get(ctype, 0))
		var min_t := int(min_type_counts.get(ctype, 0))
		var min_rem := maxi(0, min_t - fixed_t)
		var has_max := max_type_counts.has(ctype)
		var max_rem := int(max_type_counts.get(ctype, 0)) - fixed_t if has_max else -1
		if has_max and max_rem < 0:
			infeasible = true
			max_rem = 0
		if has_max and min_rem > max_rem:
			infeasible = true
		if has_max or min_rem > 0:
			extra_names.append("type:" + ctype)
			extra_roles.append("type:" + ctype)
			extra_types.append(ctype)
			type_dim_types.append(ctype)
			if has_max:
				extra_caps.append(maxi(0, max_rem))
				extra_modes.append("prune")
			else:
				extra_caps.append(min_rem)
				extra_modes.append("clamp")
		if min_t > 0:
			if fixed_t + int(max_var_by_type.get(ctype, 0)) < min_t:
				infeasible = true
	if coalition_active:
		var threshold_cap := maxi(coalition_min_units, coalition_relax)
		if threshold_cap > 0:
			var fixed_cu := int(fixed_totals["coalition_units"])
			extra_names.append("coalition_units")
			extra_roles.append("coalition_units")
			extra_types.append("")
			extra_caps.append(maxi(0, threshold_cap - fixed_cu))
			extra_modes.append("clamp")
			var max_supply_coal := fixed_cu
			for vid2 in variable_infos.keys():
				var cinfo: Dictionary = variable_infos[vid2]
				var ccat := str(cinfo.get("category", ""))
				if (ccat == "secondary" or ccat == "dual") and str(cinfo.get("type", "")) == "unit":
					max_supply_coal += int(cinfo.get("max_copies", 0))
			if max_supply_coal < coalition_min_units:
				infeasible = true
		if coalition_relax > 0:
			extra_names.append("coalition_high_pip")
			extra_roles.append("coalition_high_pip")
			extra_types.append("")
			extra_caps.append(1)
			extra_modes.append("clamp")
	var extra_count := extra_names.size()
	var state_dims: Array = ["total", "primary", "secondary"]
	for extra_name in extra_names:
		state_dims.append(str(extra_name))
	var constraints_signature := (
		JSON
		. stringify(
			{
				"min_type_counts": min_type_counts,
				"max_type_counts": max_type_counts,
				"coalition": coalition if coalition_active else {},
			},
			"",
			true
		)
	)
	# Build groups split by category and card type / high-pip flag.
	var groups: Array = []
	var tier_group_map: Dictionary = {}
	var tier_options: Array = []
	var dp_layers: Array = []
	var fixed_states: Dictionary = {}
	var total_count := 0
	if not infeasible:
		for tid4 in tier_order:
			var tier_map: Dictionary = {}
			for cat2 in CATEGORY_IDS:
				var sub_ids: Dictionary = {}
				var card_ids_sorted: Array = variable_infos.keys()
				card_ids_sorted.sort()
				for raw_cid2 in card_ids_sorted:
					var cid2 := str(raw_cid2)
					var info2: Dictionary = variable_infos[cid2]
					if str(info2.get("tier", "")) != tid4 or str(info2.get("category", "")) != cat2:
						continue
					var sub_key := (
						"%s|%d" % [str(info2.get("type", "")), 1 if bool(info2.get("high_pip", false)) else 0]
					)
					if not sub_ids.has(sub_key):
						sub_ids[sub_key] = []
					(sub_ids[sub_key] as Array).append(cid2)
				var group_indices: Array = []
				var sub_keys: Array = sub_ids.keys()
				sub_keys.sort()
				var group_max := max_copies
				if tier_max.has(tid4):
					group_max = int(tier_max[tid4])
				for raw_sub_key in sub_keys:
					var sub_key2 := str(raw_sub_key)
					var ids: Array = sub_ids[sub_key2]
					ids.sort()
					var parts := sub_key2.split("|")
					var idx := groups.size()
					var group := {
						"tier": tid4,
						"category": cat2,
						"card_type": str(parts[0]),
						"high_pip": int(parts[1]) == 1,
						"card_ids": ids,
						"n": ids.size(),
						"max_copies": group_max,
						"ways": [],
					}
					groups.append(group)
					group_indices.append(idx)
				tier_map[cat2] = group_indices
			tier_group_map[tid4] = tier_map
		var dp: Dictionary = {_encode_values([0, 0, 0] + _zero_array(extra_count)): 1}
		dp_layers.append(dp)
		for tid5 in tier_order:
			var tier_limit := int(tier_limits.get(tid5, 0))
			var fixed_tier2 := int((fixed_totals["tier"] as Dictionary).get(tid5, 0))
			var remaining_cap := tier_limit - fixed_tier2
			if remaining_cap < 0:
				infeasible = true
				remaining_cap = 0
			var exact_quota := -1
			if tier_quotas.has(tid5):
				exact_quota = int(tier_quotas[tid5]) - fixed_tier2
				if exact_quota < 0 or exact_quota > remaining_cap:
					infeasible = true
					exact_quota = 0
				remaining_cap = mini(remaining_cap, exact_quota)
			var tier_max_total := exact_quota if exact_quota >= 0 else remaining_cap
			tier_max_total = mini(tier_max_total, size_rem)
			var tier_map2: Dictionary = tier_group_map[tid5]
			var category_allocs: Dictionary = {}
			for cat3 in CATEGORY_IDS:
				var group_indices2: Array = tier_map2.get(cat3, [])
				var allocations: Array = [{"count": 0, "extras": _zero_array(extra_count), "weight": 1, "targets": []}]
				for raw_gidx in group_indices2:
					var gidx := int(raw_gidx)
					var group2: Dictionary = groups[gidx]
					var n_cards := int(group2["n"])
					var m_cards := int(group2["max_copies"])
					var max_sum := mini(tier_max_total, n_cards * m_cards)
					if max_sum < 0:
						max_sum = 0
					var table := _ways_table(n_cards, m_cards, max_sum)
					(group2 as Dictionary)["ways"] = table
					var next_allocs: Array = []
					for raw_alloc in allocations:
						var alloc: Dictionary = raw_alloc
						var alloc_count := int(alloc["count"])
						var max_k := mini(max_sum, tier_max_total - alloc_count)
						for k in range(max_k + 1):
							var w := _ways_lookup(table, n_cards, k)
							if w == 0:
								continue
							var new_extras: Array = (alloc["extras"] as Array).duplicate()
							_apply_group_extras(
								new_extras, group2, k, extra_roles, extra_types, extra_caps, extra_modes
							)
							var new_targets: Array = (alloc["targets"] as Array).duplicate()
							if k > 0:
								new_targets.append({"g": gidx, "k": k})
							(
								next_allocs
								. append(
									{
										"count": alloc_count + k,
										"extras": new_extras,
										"weight": int(alloc["weight"]) * w,
										"targets": new_targets,
									}
								)
							)
					allocations = next_allocs
				allocations.sort_custom(func(a, b): return int(a["count"]) < int(b["count"]))
				category_allocs[cat3] = allocations
			var options: Array = []
			for raw_p in category_allocs["primary"]:
				var p_alloc: Dictionary = raw_p
				for raw_s in category_allocs["secondary"]:
					var s_alloc: Dictionary = raw_s
					if int(p_alloc["count"]) + int(s_alloc["count"]) > tier_max_total:
						break
					for raw_d in category_allocs["dual"]:
						var d_alloc: Dictionary = raw_d
						var total_alloc := int(p_alloc["count"]) + int(s_alloc["count"]) + int(d_alloc["count"])
						if total_alloc > tier_max_total:
							break
						if exact_quota >= 0 and total_alloc != exact_quota:
							continue
						var extras := _zero_array(extra_count)
						for ei in range(extra_count):
							extras[ei] = (
								int((p_alloc["extras"] as Array)[ei])
								+ int((s_alloc["extras"] as Array)[ei])
								+ int((d_alloc["extras"] as Array)[ei])
							)
						var targets: Array = []
						targets.append_array(p_alloc["targets"] as Array)
						targets.append_array(s_alloc["targets"] as Array)
						targets.append_array(d_alloc["targets"] as Array)
						(
							options
							. append(
								{
									"p": int(p_alloc["count"]),
									"s": int(s_alloc["count"]),
									"d": int(d_alloc["count"]),
									"t": total_alloc,
									"weight": int(p_alloc["weight"]) * int(s_alloc["weight"]) * int(d_alloc["weight"]),
									"extras": extras,
									"group_targets": targets,
								}
							)
						)
			tier_options.append(options)
			var new_dp: Dictionary = {}
			if not infeasible:
				for state_key in dp.keys():
					var state_vals := _decode_values(int(state_key), state_dims.size())
					var base_weight := int(dp[state_key])
					for raw_opt in options:
						var opt: Dictionary = raw_opt
						var nt := int(state_vals[0]) + int(opt["t"])
						if nt > size_rem:
							continue
						var np := int(state_vals[1]) + int(opt["p"])
						var ns := int(state_vals[2]) + int(opt["s"])
						if ns > max_secondary_rem:
							continue
						var nd := int(state_vals[0]) - int(state_vals[1]) - int(state_vals[2]) + int(opt["d"])
						if nd > max_dual_rem:
							continue
						var new_vals: Array = [nt, np, ns]
						var skip := false
						for ei2 in range(extra_count):
							var val := int(state_vals[3 + ei2]) + int((opt["extras"] as Array)[ei2])
							var cap := int(extra_caps[ei2])
							if str(extra_modes[ei2]) == "prune":
								if val > cap:
									skip = true
									break
							elif val > cap:
								val = cap
							new_vals.append(val)
						if skip:
							continue
						var nkey := _encode_values(new_vals)
						new_dp[nkey] = int(new_dp.get(nkey, 0)) + base_weight * int(opt["weight"])
			dp = new_dp
			dp_layers.append(dp)
		if not infeasible:
			for key2 in dp.keys():
				var dec := _decode_values(int(key2), state_dims.size())
				var tot2 := int(dec[0])
				var prim2 := int(dec[1])
				var sec2 := int(dec[2])
				var dual2 := tot2 - prim2 - sec2
				if tot2 != size_rem or prim2 < min_primary_rem or sec2 > max_secondary_rem or dual2 > max_dual_rem:
					continue
				if secondary == "" and (sec2 != 0 or dual2 != 0):
					continue
				var valid := true
				for raw_dim_type in type_dim_types:
					var dim_type := str(raw_dim_type)
					var dim_name := "type:" + dim_type
					var dim_idx := extra_names.find(dim_name)
					if dim_idx < 0:
						continue
					var var_count := int(dec[3 + dim_idx])
					var fixed_t2 := int(fixed_type_map.get(dim_type, 0))
					var total_t := fixed_t2 + var_count
					var min_t2 := int(min_type_counts.get(dim_type, 0))
					if min_t2 > 0 and total_t < min_t2:
						valid = false
						break
					if max_type_counts.has(dim_type):
						if total_t > int(max_type_counts[dim_type]):
							valid = false
							break
				if not valid:
					continue
				if coalition_active:
					var fixed_cu2 := int(fixed_totals["coalition_units"])
					var cu_idx := extra_names.find("coalition_units")
					var cu_state := int(dec[3 + cu_idx]) if cu_idx >= 0 else 0
					var cu_total := fixed_cu2 + cu_state
					if coalition_min_units > 0 and cu_total < coalition_min_units:
						continue
					var hp_idx := extra_names.find("coalition_high_pip")
					var hp_state := int(dec[3 + hp_idx]) if hp_idx >= 0 else 0
					var high_pip_present := int(fixed_totals["coalition_high_pip"]) > 0 or hp_state > 0
					if coalition_relax > 0 and high_pip_present and cu_total < coalition_relax:
						continue
				fixed_states[key2] = int(dp[key2])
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
		"final_states": fixed_states,
		"state_mode": "constrained",
		"state_dims": state_dims,
		"extra_names": extra_names,
		"extra_roles": extra_roles,
		"extra_types": extra_types,
		"extra_caps": extra_caps,
		"extra_modes": extra_modes,
		"type_dim_types": type_dim_types,
		"min_type_counts": min_type_counts,
		"max_type_counts": max_type_counts,
		"coalition": coalition,
		"coalition_active": coalition_active,
		"coalition_min_units": coalition_min_units,
		"coalition_pip_cap": coalition_pip_cap,
		"coalition_relax": coalition_relax,
		"constraints_signature": constraints_signature,
	}
	prepared["space_signature"] = (
		JSON
		. stringify(
			{
				"base": _constrained_signature(prepared),
				"constraints": constraints_signature,
				"extra_caps": extra_caps,
				"extra_modes": extra_modes,
			},
			"",
			true
		)
		. sha256_text()
	)
	return prepared


static func _zero_array(count: int) -> Array:
	var out: Array = []
	out.resize(count)
	out.fill(0)
	return out


static func _apply_group_extras(
	extras: Array, group: Dictionary, k: int, roles: Array, types: Array, caps: Array, modes: Array
) -> void:
	if k <= 0:
		return
	for i in range(extras.size()):
		var role := str(roles[i])
		var add := 0
		if role.begins_with("type:"):
			if str(group.get("card_type", "")) == str(types[i]):
				add = k
		elif role == "coalition_units":
			var cat := str(group.get("category", ""))
			if (cat == "secondary" or cat == "dual") and str(group.get("card_type", "")) == "unit":
				add = k
		elif role == "coalition_high_pip":
			if bool(group.get("high_pip", false)):
				add = 1
		if add <= 0:
			continue
		var value := int(extras[i]) + add
		if str(modes[i]) == "clamp" and value > int(caps[i]):
			value = int(caps[i])
		extras[i] = value


static func _ways_lookup(table: Array, cards: int, target: int) -> int:
	if cards < 0 or cards >= table.size():
		return 0 if target != 0 or cards != 0 else 1
	var row: Array = table[cards]
	if target < 0 or target >= row.size():
		return 0
	return int(row[target])


static func _constrained_signature(prepared: Dictionary) -> String:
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


static func enumerate(space: Dictionary, limit: int) -> Dictionary:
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
	for raw_entry in entries:
		if out.size() >= capped:
			break
		_enum_tier_rec_constrained(space, tier_count - 1, int((raw_entry as Dictionary)["key"]), chosen, out, capped)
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


static func _enum_tier_rec_constrained(
	space: Dictionary, tier_idx: int, state_key: int, chosen: Array, out: Array, limit: int
) -> void:
	if out.size() >= limit:
		return
	if tier_idx < 0:
		if state_key == 0:
			_process_enum_sequence_constrained(space, chosen, out, limit)
		return
	var dims: int = (space["state_dims"] as Array).size()
	var decoded := _decode_values(state_key, dims)
	var options: Array = (space["tier_options"] as Array)[tier_idx]
	var prev_layer: Dictionary = (space["dp_layers"] as Array)[tier_idx]
	for raw_opt in options:
		var opt: Dictionary = raw_opt
		var pt := int(decoded[0]) - int(opt["t"])
		var pp := int(decoded[1]) - int(opt["p"])
		var ps := int(decoded[2]) - int(opt["s"])
		if pt < 0 or pp < 0 or ps < 0:
			continue
		var prev_vals: Array = [pt, pp, ps]
		var skip := false
		var extras: Array = opt["extras"] if opt["extras"] is Array else []
		for ei in range(dims - 3):
			var val := int(decoded[3 + ei]) - int(extras[ei] if ei < extras.size() else 0)
			if val < 0:
				skip = true
				break
			prev_vals.append(val)
		if skip:
			continue
		var pkey := _encode_values(prev_vals)
		if not prev_layer.has(pkey):
			continue
		chosen[tier_idx] = opt
		_enum_tier_rec_constrained(space, tier_idx - 1, pkey, chosen, out, limit)
		if out.size() >= limit:
			return


static func _process_enum_sequence_constrained(space: Dictionary, chosen: Array, out: Array, limit: int) -> void:
	var groups: Array = space["groups"]
	var group_lists: Array = []
	for ti in range((space["tier_order"] as Array).size()):
		var opt: Dictionary = chosen[ti]
		for raw_target in opt.get("group_targets", []):
			var entry: Dictionary = raw_target
			var gidx := int(entry["g"])
			var target := int(entry["k"])
			if target <= 0:
				continue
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


static func _pick_weighted_index(weights: Array, rng) -> int:
	if weights.is_empty():
		return -1
	var total := 0
	for raw in weights:
		total += maxi(0, int(raw))
	if total <= 0:
		return -1
	var target := int(floor(rng.next_float() * float(total)))
	if target >= total:
		target = total - 1
	var running := 0
	for i in range(weights.size()):
		running += maxi(0, int(weights[i]))
		if target < running:
			return i
	return weights.size() - 1


static func sample_counts(space: Dictionary, rng) -> Dictionary:
	var final_entries: Array = []
	for key in (space["final_states"] as Dictionary).keys():
		final_entries.append({"key": int(key), "weight": int((space["final_states"] as Dictionary)[key])})
	final_entries.sort_custom(func(a, b): return int(a["key"]) < int(b["key"]))
	var weights: Array = []
	for raw_entry in final_entries:
		weights.append(int((raw_entry as Dictionary)["weight"]))
	var pick := _pick_weighted_index(weights, rng)
	if pick < 0:
		return {}
	var state_key := int((final_entries[pick] as Dictionary)["key"])
	var dims: int = (space["state_dims"] as Array).size()
	var tier_count := (space["tier_order"] as Array).size()
	var allocs: Array = []
	allocs.resize(tier_count)
	for tier_idx in range(tier_count - 1, -1, -1):
		var decoded := _decode_values(state_key, dims)
		var options: Array = (space["tier_options"] as Array)[tier_idx]
		var prev_layer: Dictionary = (space["dp_layers"] as Array)[tier_idx]
		var option_candidates: Array = []
		var option_weights: Array = []
		for raw_opt in options:
			var opt: Dictionary = raw_opt
			var pt := int(decoded[0]) - int(opt["t"])
			var pp := int(decoded[1]) - int(opt["p"])
			var ps := int(decoded[2]) - int(opt["s"])
			if pt < 0 or pp < 0 or ps < 0:
				continue
			var prev_vals: Array = [pt, pp, ps]
			var skip := false
			var extras: Array = opt.get("extras", [])
			for ei in range(dims - 3):
				var val := int(decoded[3 + ei]) - int(extras[ei] if ei < extras.size() else 0)
				if val < 0:
					skip = true
					break
				prev_vals.append(val)
			if skip:
				continue
			var pkey := _encode_values(prev_vals)
			if not prev_layer.has(pkey):
				continue
			var w := int(prev_layer[pkey]) * int(opt["weight"])
			if w <= 0:
				continue
			option_candidates.append({"opt": opt, "prev": pkey})
			option_weights.append(w)
		var opt_pick := _pick_weighted_index(option_weights, rng)
		if opt_pick < 0:
			return {}
		var chosen_entry: Dictionary = option_candidates[opt_pick]
		allocs[tier_idx] = chosen_entry["opt"]
		state_key = int(chosen_entry["prev"])
	var counts: Dictionary = {}
	var fixed_counts: Dictionary = space["fixed_counts"]
	for cid in fixed_counts.keys():
		var fc := int(fixed_counts[cid])
		if fc > 0:
			counts[str(cid)] = fc
	var groups: Array = space["groups"]
	for ti in range(tier_count):
		var opt2: Dictionary = allocs[ti]
		for raw_target in opt2.get("group_targets", []):
			var entry2: Dictionary = raw_target
			var group: Dictionary = groups[int(entry2["g"])]
			var card_ids: Array = group["card_ids"]
			var m := int(group["max_copies"])
			var table: Array = group["ways"]
			var n_cards := card_ids.size()
			var remaining_sum := int(entry2["k"])
			for j in range(n_cards):
				var rem_cards := n_cards - j - 1
				var low := maxi(0, remaining_sum - rem_cards * m)
				var high := mini(m, remaining_sum)
				var choices: Array = []
				var choice_weights: Array = []
				for c in range(low, high + 1):
					var w2 := _ways_lookup(table, rem_cards, remaining_sum - c)
					if w2 <= 0:
						continue
					choices.append(c)
					choice_weights.append(w2)
				var c_pick := _pick_weighted_index(choice_weights, rng)
				if c_pick < 0:
					return {}
				var c_val := int(choices[c_pick])
				if c_val > 0:
					counts[str(card_ids[j])] = c_val
				remaining_sum -= c_val
			if remaining_sum != 0:
				return {}
	return _sorted_counts_dict(counts)
