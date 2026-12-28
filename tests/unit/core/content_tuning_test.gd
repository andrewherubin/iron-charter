extends "res://tests/framework/test_case.gd"
## Manifest-driven content contracts and curated content invariants.
## Legacy per-card tuning-value assertions were replaced per D-13(b) / RESET-07;
## behavioral and rules coverage live in the dedicated engine/mechanics tests.

const ContentDBScript = preload("res://src/content/content_db.gd")

const CONTENT_KINDS := ["cards", "leaders", "doctrines", "keywords", "tokens"]
const ALL_ENTRY_KINDS := [
	"cards",
	"leaders",
	"doctrines",
	"keywords",
	"tokens",
	"tiers",
	"factions",
	"formats",
	"decks",
]
const CARD_TYPES := ["unit", "infrastructure", "directive", "operation"]
const CONTENT_STATUSES := ["draft", "experimental", "accepted", "archived"]
const FORMAT_STATUSES := ["draft", "active", "retired"]


func _content() -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	return content


func _manifest() -> Dictionary:
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "generation manifest should load")
	if not (manifest is Dictionary):
		return {}
	return manifest as Dictionary


func _manifest_entries(manifest: Dictionary, kind: String) -> Array:
	return manifest.get("entries", {}).get(kind, []) as Array


func _manifest_entry_by_id(manifest: Dictionary, kind: String) -> Dictionary:
	var out := {}
	for raw_entry in _manifest_entries(manifest, kind):
		var entry: Dictionary = raw_entry
		out[str(entry.get("id", ""))] = entry
	return out


func test_manifest_counts_entries_and_content_match() -> void:
	var content := _content()
	var manifest := _manifest()
	var counts: Dictionary = manifest.get("counts", {})
	assert_eq((content["cards"] as Array).size(), int(counts.get("cards", -1)), "manifest card count")
	assert_eq((content["leaders"] as Array).size(), int(counts.get("leaders", -1)), "manifest leader count")
	assert_eq((content["doctrines"] as Array).size(), int(counts.get("doctrines", -1)), "manifest doctrine count")
	assert_eq((content["keywords"] as Array).size(), int(counts.get("keywords", -1)), "manifest keyword count")
	assert_eq((content["tokens"] as Array).size(), int(counts.get("tokens", -1)), "manifest token count")
	assert_eq((content["tiers"] as Array).size(), int(counts.get("tiers", -1)), "manifest tier count")
	assert_eq((content["factions"] as Array).size(), int(counts.get("factions", -1)), "manifest faction count")
	assert_eq((content["formats"] as Dictionary).size(), int(counts.get("formats", -1)), "manifest format count")
	for kind in ALL_ENTRY_KINDS:
		var entries := _manifest_entries(manifest, kind)
		if counts.has(kind):
			assert_eq(entries.size(), int(counts.get(kind, -1)), "counts.%s matches entries" % kind)
	var card_entries := _manifest_entry_by_id(manifest, "cards")
	for raw_card in content["cards"]:
		var card: Dictionary = raw_card
		var card_id := str(card.get("id", ""))
		assert_true(card_entries.has(card_id), "card %s listed in manifest" % card_id)
		if card_entries.has(card_id):
			var entry: Dictionary = card_entries[card_id]
			assert_eq(str(entry.get("name", "")), str(card.get("name", "")), "card name matches manifest")
			assert_eq(str(entry.get("type", "")), str(card.get("type", "")), "card type matches manifest")
			assert_eq(str(entry.get("tier", "")), str(card.get("tier", "")), "card tier matches manifest")
			assert_eq(entry.get("factions", []), card.get("factions", []), "card factions match manifest")
	var leader_entries := _manifest_entry_by_id(manifest, "leaders")
	for raw_leader in content["leaders"]:
		var leader: Dictionary = raw_leader
		var leader_id := str(leader.get("id", ""))
		assert_true(leader_entries.has(leader_id), "leader %s listed in manifest" % leader_id)
		if leader_entries.has(leader_id):
			var leader_entry: Dictionary = leader_entries[leader_id]
			assert_eq(str(leader_entry.get("name", "")), str(leader.get("name", "")), "leader name matches")
			assert_eq(
				leader_entry.get("factions", []), [str(leader.get("faction", ""))], "leader faction matches manifest"
			)
			assert_eq(str(leader_entry.get("tier", "")), str(leader.get("tier", "")), "leader tier matches")
	var doctrine_entries := _manifest_entry_by_id(manifest, "doctrines")
	for raw_doctrine in content["doctrines"]:
		var doctrine: Dictionary = raw_doctrine
		var doctrine_id := str(doctrine.get("id", ""))
		assert_true(doctrine_entries.has(doctrine_id), "doctrine %s listed in manifest" % doctrine_id)
		if doctrine_entries.has(doctrine_id):
			var doctrine_entry: Dictionary = doctrine_entries[doctrine_id]
			assert_eq(str(doctrine_entry.get("name", "")), str(doctrine.get("name", "")), "doctrine name matches")
			assert_eq(
				doctrine_entry.get("factions", []),
				[str(doctrine.get("faction", ""))],
				"doctrine faction matches manifest"
			)
	var keyword_entries := _manifest_entry_by_id(manifest, "keywords")
	for raw_keyword in content["keywords"]:
		var keyword: Dictionary = raw_keyword
		var keyword_id := str(keyword.get("id", ""))
		assert_true(keyword_entries.has(keyword_id), "keyword %s listed in manifest" % keyword_id)
		if keyword_entries.has(keyword_id):
			assert_eq(
				str((keyword_entries[keyword_id] as Dictionary).get("name", "")),
				str(keyword.get("name", "")),
				"keyword name matches manifest"
			)
	var token_entries := _manifest_entry_by_id(manifest, "tokens")
	for raw_token in content["tokens"]:
		var token: Dictionary = raw_token
		var token_id := str(token.get("id", ""))
		assert_true(token_entries.has(token_id), "token %s listed in manifest" % token_id)
		if token_entries.has(token_id):
			assert_eq(
				str((token_entries[token_id] as Dictionary).get("name", "")),
				str(token.get("name", "")),
				"token name matches manifest"
			)


func test_manifest_version_and_hash_fields() -> void:
	var manifest := _manifest()
	assert_eq(int(manifest.get("manifest_version", 0)), 1, "manifest layout version")
	assert_eq(int(manifest.get("schema_version", 0)), 2, "content schema version")
	assert_eq(str(manifest.get("rules_version", "")), "0.2-reset", "rules version is recorded")
	var content_hash := str(manifest.get("content_hash", ""))
	var fingerprint := str(manifest.get("content_fingerprint", ""))
	assert_true(content_hash.begins_with("sha256:"), "content_hash is a sha256 value")
	assert_true(fingerprint.begins_with("sha256:"), "content_fingerprint is a sha256 value")
	assert_eq(content_hash.length(), 71, "content_hash is sha256:<64 hex>")
	assert_eq(fingerprint.length(), 71, "content_fingerprint is sha256:<64 hex>")
	var active_set: Dictionary = manifest.get("active_set", {})
	assert_eq(str(active_set.get("generation", "")), str(manifest.get("generation", "")), "active set generation")
	var active_statuses: Array = active_set.get("active_statuses", [])
	assert_true(active_statuses.has("accepted"), "active set includes accepted status")


func test_manifest_active_pool_and_statuses_are_consistent() -> void:
	var manifest := _manifest()
	var active_pool: Dictionary = manifest.get("active_pool", {})
	var counts: Dictionary = manifest.get("counts", {})
	var status_counts := {}
	for kind in ALL_ENTRY_KINDS:
		for raw_entry in _manifest_entries(manifest, kind):
			var entry: Dictionary = raw_entry
			var status := str(entry.get("status", ""))
			assert_true(status != "", "%s entry has status" % kind)
			if kind == "formats":
				assert_true(FORMAT_STATUSES.has(status), "format status is valid")
			else:
				assert_true(CONTENT_STATUSES.has(status), "%s status is valid" % kind)
			status_counts[status] = int(status_counts.get(status, 0)) + 1
	for kind in CONTENT_KINDS:
		var expected_ids: Array = []
		for raw_entry in _manifest_entries(manifest, kind):
			var entry: Dictionary = raw_entry
			if str(entry.get("status", "")) == "accepted":
				expected_ids.append(str(entry.get("id", "")))
		expected_ids.sort()
		assert_eq(active_pool.get(kind, []), expected_ids, "active_pool.%s matches accepted entries" % kind)
		assert_eq(
			int((counts.get("active_by_kind", {}) as Dictionary).get(kind, -1)),
			expected_ids.size(),
			"active_by_kind.%s matches" % kind
		)
	var manifest_status_counts: Dictionary = counts.get("entries_by_status", {})
	for status in status_counts.keys():
		assert_eq(
			int(manifest_status_counts.get(status, -1)),
			int(status_counts[status]),
			"status count matches for %s" % status
		)
	assert_eq(manifest_status_counts.size(), status_counts.size(), "no unexpected status keys")


func test_content_ids_and_display_names_are_unique() -> void:
	var content := _content()
	var manifest := _manifest()
	var seen_ids := {}
	for kind in ALL_ENTRY_KINDS:
		for raw_entry in _manifest_entries(manifest, kind):
			var entry: Dictionary = raw_entry
			var entry_id := str(entry.get("id", ""))
			assert_false(seen_ids.has(entry_id), "id '%s' must be globally unique" % entry_id)
			seen_ids[entry_id] = kind
	var seen_names := {}
	for kind in CONTENT_KINDS:
		var content_items: Array = content.get(kind, [])
		for raw_item in content_items:
			var item: Dictionary = raw_item
			var display_name := str(item.get("name", ""))
			assert_false(display_name.is_empty(), "%s '%s' has a display name" % [kind, item.get("id", "")])
			assert_false(seen_names.has(display_name), "display name '%s' must be unique across content" % display_name)
			seen_names[display_name] = kind


func test_tier_graph_and_reference_integrity() -> void:
	var content := _content()
	var faction_ids := {}
	for raw_faction in content["factions"]:
		faction_ids[str((raw_faction as Dictionary).get("id", ""))] = true
	var tier_ids := {}
	var top_rank := -1
	var top_tier := ""
	for raw_tier in content["tiers"]:
		var tier: Dictionary = raw_tier
		var tier_id := str(tier.get("id", ""))
		tier_ids[tier_id] = true
		var rank := int(tier.get("rank", 0))
		if rank > top_rank:
			top_rank = rank
			top_tier = tier_id
	assert_true(tier_ids.has("leader"), "leader tier exists")
	assert_eq(top_tier, "leader", "leader tier has the highest rank")
	var keyword_ids := {}
	for raw_keyword in content["keywords"]:
		keyword_ids[str((raw_keyword as Dictionary).get("id", ""))] = true
	var token_ids := {}
	for raw_token in content["tokens"]:
		token_ids[str((raw_token as Dictionary).get("id", ""))] = true
		var token: Dictionary = raw_token
		assert_true(int(token.get("power", -1)) >= 0, "token power is non-negative")
		assert_true(int(token.get("toughness", 0)) >= 1, "token toughness is positive")
		for faction in token.get("factions", []):
			assert_true(faction_ids.has(str(faction)), "token faction exists")
	for raw_card in content["cards"]:
		var card: Dictionary = raw_card
		var card_id := str(card.get("id", ""))
		var card_type := str(card.get("type", ""))
		assert_true(CARD_TYPES.has(card_type), "%s has a supported type" % card_id)
		var factions: Array = card.get("factions", [])
		assert_true(not factions.is_empty() and factions.size() <= 2, "%s has one or two factions" % card_id)
		for faction in factions:
			assert_true(faction_ids.has(str(faction)), "%s faction exists" % card_id)
		var card_tier := str(card.get("tier", ""))
		assert_true(tier_ids.has(card_tier), "%s tier exists" % card_id)
		assert_ne(card_tier, "leader", "%s is not a leader-tier card" % card_id)
		for raw_keyword_ref in card.get("keywords", []):
			var keyword_ref: Dictionary = raw_keyword_ref
			assert_true(keyword_ids.has(str(keyword_ref.get("id", ""))), "%s keyword reference exists" % card_id)
		if card_type == "unit":
			var stats = card.get("stats", null)
			assert_true(stats is Dictionary, "%s unit has stats" % card_id)
			if stats is Dictionary:
				assert_true(int((stats as Dictionary).get("power", -1)) >= 0, "%s power valid" % card_id)
				assert_true(int((stats as Dictionary).get("toughness", 0)) >= 1, "%s toughness valid" % card_id)
		else:
			assert_is_null(card.get("stats", null), "%s non-unit has null stats" % card_id)
			assert_false(str(card.get("rules_text", "")).is_empty(), "%s has rules text" % card_id)
	for raw_leader in content["leaders"]:
		var leader: Dictionary = raw_leader
		var leader_id := str(leader.get("id", ""))
		assert_true(faction_ids.has(str(leader.get("faction", ""))), "%s faction exists" % leader_id)
		assert_eq(str(leader.get("tier", "")), "leader", "%s uses leader tier" % leader_id)
		var leader_stats = leader.get("stats", null)
		assert_true(leader_stats is Dictionary, "%s has stats" % leader_id)
		assert_true(
			(
				not (leader.get("abilities", []) as Array).is_empty()
				or not (leader.get("keywords", []) as Array).is_empty()
			),
			"%s has at least one ability or keyword" % leader_id
		)
	for raw_doctrine in content["doctrines"]:
		var doctrine: Dictionary = raw_doctrine
		var doctrine_id := str(doctrine.get("id", ""))
		assert_true(faction_ids.has(str(doctrine.get("faction", ""))), "%s faction exists" % doctrine_id)
		assert_false(str(doctrine.get("rules_text", "")).is_empty(), "%s has rules text" % doctrine_id)
		var doctrine_abilities: Array = doctrine.get("abilities", [])
		assert_true(not doctrine_abilities.is_empty(), "%s has abilities" % doctrine_id)
		var passive_count := 0
		var activated_count := 0
		for raw_doctrine_ability in doctrine_abilities:
			if not (raw_doctrine_ability is Dictionary):
				continue
			var doctrine_ability: Dictionary = raw_doctrine_ability
			var ability_kind := str(doctrine_ability.get("kind", ""))
			assert_true(
				ability_kind in ["static", "triggered", "activated"],
				"%s ability kind is valid" % doctrine_id,
			)
			if ability_kind in ["static", "triggered"]:
				passive_count += 1
			elif ability_kind == "activated":
				activated_count += 1
				assert_eq(
					str(doctrine_ability.get("timing", "")),
					"development",
					"%s activated timing" % doctrine_id,
				)
				var bounded := bool(doctrine_ability.get("once_per_turn", false))
				var limits = doctrine_ability.get("limits", {})
				if limits is Dictionary:
					for limit_key in ["per_turn", "per_game"]:
						var limit_value = (limits as Dictionary).get(limit_key, null)
						if limit_value is int and int(limit_value) > 0:
							bounded = true
				assert_true(bounded, "%s activated is bounded" % doctrine_id)
				assert_true(
					doctrine_ability.get("cost", null) is Dictionary or doctrine_ability.get("cost", null) is Array,
					"%s activated has a cost" % doctrine_id,
				)
				assert_true(
					not (doctrine_ability.get("effects", []) as Array).is_empty(),
					"%s has activated effects" % doctrine_id,
				)
		assert_greater(passive_count, 0, "%s has at least one passive ability" % doctrine_id)
		assert_true(activated_count <= 1, "%s has at most one activated ability" % doctrine_id)
	for raw_keyword in content["keywords"]:
		var keyword: Dictionary = raw_keyword
		var keyword_id := str(keyword.get("id", ""))
		assert_false(str(keyword.get("name", "")).is_empty(), "%s has a name" % keyword_id)
		assert_false(str(keyword.get("description", "")).is_empty(), "%s has a description" % keyword_id)
		assert_true(
			keyword.get("abilities", null) is Array and not (keyword.get("abilities", []) as Array).is_empty(),
			"%s has abilities" % keyword_id,
		)
		assert_true(keyword.get("params", null) is Dictionary, "%s has typed params" % keyword_id)
		assert_true(float(keyword.get("cost_points_per_amount", -1.0)) >= 0.0, "%s cost weight valid" % keyword_id)
