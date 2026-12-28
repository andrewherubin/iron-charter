extends "res://tests/framework/test_case.gd"
## RESET-10 content_hash in snapshot/replay and definition-reference instance creation.

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func test_content_hash_is_deterministic_and_changes_with_content() -> void:
	var first := ContentDBScript.load_content("gen-01")
	var second := ContentDBScript.load_content("gen-01")
	assert_true(first.get("ok", false) and second.get("ok", false))
	var hash_first := str(first.get("content_hash", ""))
	var hash_second := str(second.get("content_hash", ""))
	assert_eq(hash_first.length(), 64)
	assert_eq(hash_first, hash_second, "content_hash must be deterministic")
	var modified: Dictionary = first.duplicate(true)
	for raw_card in modified.get("cards", []):
		if raw_card is Dictionary and str((raw_card as Dictionary).get("id", "")) == "gov_u_tax_assessor":
			(raw_card as Dictionary)["rules_text"] = "Changed rules text."
			break
	var changed_hash := ContentRuntimeScript.content_hash(modified)
	assert_ne(changed_hash, hash_first, "content_hash must change with content")


func test_content_hash_is_in_state_snapshot_and_replay_round_trip() -> void:
	var content := ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var built := (
		MatchSetupScript
		. build_match_config(
			[
				{"name": "P1", "deck_def": ContentDBScript.load_starter_deck("industry")},
				{"name": "P2", "deck_def": ContentDBScript.load_starter_deck("military")},
			],
			content,
			{"match_id": "hash_replay", "seed": 7}
		)
	)
	assert_true(built.get("ok", false), str(built.get("error", "")))
	var config: Dictionary = built["config"]
	var expected_hash := str(content.get("content_hash", ""))
	assert_eq(str(config.get("content_hash", "")), expected_hash)
	var engine = GameEngineScript.create_match(config)
	assert_eq(engine.state.content_hash, expected_hash)
	var start: Dictionary = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(start.get("ok", false))
	var serialized: Dictionary = engine.serialize()
	assert_eq(str(serialized.get("content_hash", "")), expected_hash, "replay header has content_hash")
	assert_eq(str((serialized["state"] as Dictionary).get("content_hash", "")), expected_hash)
	var restored = GameEngineScript.deserialize(serialized)
	assert_eq(restored.state.content_hash, expected_hash)
	assert_eq(restored.state.state_hash(), engine.state.state_hash(), "deserialize preserves state hash")
	# Synthetic configs without content_hash keep the historical golden state hash shape.
	var synthetic := {
		"match_id": "golden",
		"seed": 42,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "plain_unit",
						"name": "Plain",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1,
					}
				],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					{
						"card_id": "plain_unit_2",
						"name": "Plain 2",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1,
					}
				],
			},
		],
	}
	var synthetic_engine = GameEngineScript.create_match(synthetic)
	assert_eq(synthetic_engine.state.content_hash, "")
	assert_false(synthetic_engine.state.to_dict().has("content_hash"))
	assert_eq(str(synthetic_engine.serialize().get("content_hash", "x")), "")


func test_definition_registry_resolves_card_id_references() -> void:
	var content := ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var registry: Dictionary = ContentRuntimeScript.runtime_definition_registry(content)
	assert_true(registry.has("ind_u_line_crew"), "runtime registry keyed by card id")
	var materialized: Dictionary = ContentRuntimeScript.card_def_to_runtime(
		(content["cards_by_id"] as Dictionary)["ind_u_line_crew"], content.get("keywords_by_id", {})
	)
	var config_refs := {
		"match_id": "refs",
		"seed": 3,
		"definition_registry": registry,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": [ContentRuntimeScript.reference_config("ind_u_line_crew")],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": [ContentRuntimeScript.reference_config("mil_u_checkpoint_guard")],
			},
		],
	}
	var config_full := {
		"match_id": "full",
		"seed": 3,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": [materialized]},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					ContentRuntimeScript.card_def_to_runtime(
						(content["cards_by_id"] as Dictionary)["mil_u_checkpoint_guard"],
						content.get("keywords_by_id", {})
					)
				],
			},
		],
	}
	var engine_refs = GameEngineScript.create_match(config_refs)
	var engine_full = GameEngineScript.create_match(config_full)
	var cards_refs: Dictionary = engine_refs.state.card_instances
	var cards_full: Dictionary = engine_full.state.card_instances
	assert_eq(cards_refs.size(), cards_full.size())
	for key in cards_full.keys():
		var ref_card: Dictionary = cards_refs[key]
		var full_card: Dictionary = cards_full[key]
		assert_eq(str(ref_card.get("card_id", "")), str(full_card.get("card_id", "")))
		assert_eq(ref_card.get("abilities", []), full_card.get("abilities", []))
		assert_eq(ref_card.get("effects", []), full_card.get("effects", []))
		assert_eq(str(ref_card.get("kind", "")), str(full_card.get("kind", "")))
		assert_eq(int(ref_card.get("power", 0)), int(full_card.get("power", 0)))
		assert_eq(int(ref_card.get("toughness", 0)), int(full_card.get("toughness", 0)))
