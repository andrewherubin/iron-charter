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
	var cards: Array = content.get("cards", [])
	assert_eq(cards.size(), 56, "all 56 split cards should load")
	assert_eq((content.get("cards_by_id", {}) as Dictionary).size(), 56)
	var expected_prefix_counts := {
		"com": 11,
		"gov": 12,
		"ind": 11,
		"mil": 11,
		"und": 11,
	}
	var counts := {}
	for raw_card in cards:
		var card: Dictionary = raw_card
		var card_id := str(card.get("id", ""))
		var prefix := card_id.substr(0, 3)
		counts[prefix] = int(counts.get(prefix, 0)) + 1
	assert_eq(counts, expected_prefix_counts, "per-faction files should preserve every card")
	assert_eq(str((cards[0] as Dictionary).get("id", "")), "com_card_01")
	assert_eq(str((cards[cards.size() - 1] as Dictionary).get("id", "")), "und_card_11")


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
