extends "res://tests/framework/test_case.gd"
## Deterministic multi-file card loading and duplicate-id rejection for ContentDB.

const ContentDBScript = preload("res://src/content/content_db.gd")
const TEMP_DIR := "user://content_db_loader_test"


func _cleanup_temp_dir() -> void:
	var abs_path := ProjectSettings.globalize_path(TEMP_DIR)
	if DirAccess.dir_exists_absolute(abs_path):
		var dir := DirAccess.open(TEMP_DIR)
		if dir != null:
			for file_name in dir.get_files():
				DirAccess.remove_absolute(abs_path.path_join(file_name))
		DirAccess.remove_absolute(abs_path)


func _write_json(file_name: String, value: Variant) -> void:
	var abs_path := ProjectSettings.globalize_path(TEMP_DIR)
	DirAccess.make_dir_recursive_absolute(abs_path)
	var file := FileAccess.open(TEMP_DIR.path_join(file_name), FileAccess.WRITE)
	assert_true(file != null, "temp card file should open for writing")
	if file == null:
		return
	file.store_string(JSON.stringify(value))
	file.close()


func _card(card_id: String) -> Dictionary:
	return {"schema_version": 1, "id": card_id, "name": card_id}


func test_load_content_reads_all_split_card_files() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "manifest should load")
	if not (manifest is Dictionary):
		return
	var counts: Dictionary = (manifest as Dictionary).get("counts", {})
	var cards: Array = content.get("cards", [])
	assert_eq(cards.size(), int(counts.get("cards", -1)), "all manifest cards should load")
	assert_eq((content.get("cards_by_id", {}) as Dictionary).size(), cards.size())
	var expected_by_faction := {}
	for key in (counts.get("cards_by_faction", {}) as Dictionary).keys():
		expected_by_faction[str(key)] = int((counts.get("cards_by_faction", {}) as Dictionary)[key])
	var cards_by_faction := {}
	for raw_faction in (manifest as Dictionary).get("entries", {}).get("factions", []):
		cards_by_faction[str((raw_faction as Dictionary).get("id", ""))] = 0
	for raw_card in cards:
		var card: Dictionary = raw_card
		for faction in card.get("factions", []):
			cards_by_faction[str(faction)] = int(cards_by_faction.get(str(faction), 0)) + 1
	assert_eq(cards_by_faction, expected_by_faction, "per-faction files should preserve every card")
	var manifest_ids := {}
	for raw_entry in (manifest as Dictionary).get("entries", {}).get("cards", []):
		manifest_ids[str((raw_entry as Dictionary).get("id", ""))] = true
	for raw_card in cards:
		assert_true(manifest_ids.has(str((raw_card as Dictionary).get("id", ""))), "loaded card is in manifest")
	assert_eq(manifest_ids.size(), cards.size())


func test_load_cards_dir_uses_sorted_filenames_and_file_order() -> void:
	_cleanup_temp_dir()
	_write_json("zeta.json", [_card("z_file_first"), _card("z_file_second")])
	_write_json("alpha.json", [_card("a_file_first")])
	var result: Dictionary = ContentDBScript.load_cards_dir(TEMP_DIR)
	assert_true(result.get("ok", false), str(result))
	var ids: Array[String] = []
	for raw_card in result.get("cards", []):
		ids.append(str((raw_card as Dictionary).get("id", "")))
	assert_eq(ids, ["a_file_first", "z_file_first", "z_file_second"])
	_cleanup_temp_dir()


func test_load_cards_dir_rejects_duplicate_ids_with_path_context() -> void:
	_cleanup_temp_dir()
	_write_json("alpha.json", [_card("dup_card")])
	_write_json("beta.json", [_card("dup_card")])
	var result: Dictionary = ContentDBScript.load_cards_dir(TEMP_DIR)
	assert_false(result.get("ok", true), "duplicate card ids should fail")
	var error := str(result.get("error", ""))
	assert_true(error.contains("CONTENT_CARD_DUPLICATE_ID"), error)
	assert_true(error.contains("dup_card"), error)
	assert_true(error.contains("alpha.json"), error)
	assert_true(error.contains("beta.json"), error)
	_cleanup_temp_dir()


func test_load_cards_dir_reports_missing_directory_with_path() -> void:
	var missing := "res://data/generations/missing/cards"
	var result: Dictionary = ContentDBScript.load_cards_dir(missing)
	assert_false(result.get("ok", true))
	var error := str(result.get("error", ""))
	assert_true(error.contains("CONTENT_CARDS_DIR_MISSING"), error)
	assert_true(error.contains(missing), error)


func test_load_cards_dir_rejects_invalid_json_with_path() -> void:
	_cleanup_temp_dir()
	var abs_path := ProjectSettings.globalize_path(TEMP_DIR)
	DirAccess.make_dir_recursive_absolute(abs_path)
	var file := FileAccess.open(TEMP_DIR.path_join("broken.json"), FileAccess.WRITE)
	assert_true(file != null)
	if file != null:
		file.store_string("[{")
		file.close()
	var result: Dictionary = ContentDBScript.load_cards_dir(TEMP_DIR)
	assert_false(result.get("ok", true))
	var error := str(result.get("error", ""))
	assert_true(error.contains("CONTENT_CARD_JSON_INVALID"), error)
	assert_true(error.contains("broken.json"), error)
	_cleanup_temp_dir()
