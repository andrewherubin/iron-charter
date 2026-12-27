extends "res://tests/framework/test_case.gd"
## Architecture guard: retired provisional stubs must stay deleted and unreferenced.

const SELF_PATH := "res://tests/unit/architecture/retired_stubs_test.gd"

const RETIRED_PATHS := [
	"res://src/core/action/action_protocol.gd",
	"res://src/core/resources/combat_system.gd",
	"res://src/core/resources/doctrine_system.gd",
	"res://src/core/resources/leader_system.gd",
	"res://src/core/resources/operation_system.gd",
	"res://src/core/resources/resources_system.gd",
]

const FORBIDDEN_TOKENS := [
	"action_protocol",
	"combat_system",
	"doctrine_system",
	"leader_system",
	"operation_system",
	"resources_system",
	"ResourceSystem",
	"CombatSystem",
	"DoctrineSystem",
	"LeaderSystem",
	"OperationSystem",
]


func _collect_gd_files(path: String) -> Array[String]:
	var results: Array[String] = []
	var dir := DirAccess.open(path)
	if dir == null:
		return results
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := path.path_join(name)
		if dir.current_is_dir():
			if name != "." and name != "..":
				results.append_array(_collect_gd_files(full))
		elif name.ends_with(".gd"):
			results.append(full)
		name = dir.get_next()
	dir.list_dir_end()
	results.sort()
	return results


func test_retired_stub_scripts_and_uid_files_do_not_exist() -> void:
	for path in RETIRED_PATHS:
		assert_false(FileAccess.file_exists(path), "retired stub must not exist: %s" % path)
		assert_false(ResourceLoader.exists(path), "retired stub must not load: %s" % path)
		assert_false(FileAccess.file_exists(path + ".uid"), "orphaned uid must not exist: %s.uid" % path)


func test_no_script_references_retired_stubs() -> void:
	var files: Array[String] = []
	files.append_array(_collect_gd_files("res://src"))
	files.append_array(_collect_gd_files("res://tests"))
	files.append_array(_collect_gd_files("res://tools"))
	assert_true(files.size() > 0, "repository should contain GDScript files")
	for file_path in files:
		if file_path == SELF_PATH:
			continue
		var file := FileAccess.open(file_path, FileAccess.READ)
		assert_true(file != null, "should read %s" % file_path)
		var text := file.get_as_text()
		for token in FORBIDDEN_TOKENS:
			assert_false(text.contains(token), "%s must not reference retired stub token '%s'" % [file_path, token])
