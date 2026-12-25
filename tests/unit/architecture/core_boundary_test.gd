extends "res://tests/framework/test_case.gd"
## Architecture boundary: src/core must not depend on UI/net/scene/autoload code.

const FORBIDDEN_PATTERNS := [
	"extends Node",
	"extends Control",
	"extends CanvasItem",
	"extends SceneTree",
	'preload("res://src/ui/',
	'preload("res://src/net/',
	'load("res://src/ui/',
	'load("res://src/net/',
	"res://src/ui/",
	"res://src/net/",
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


func test_core_scripts_do_not_reference_ui_or_net_or_scene_tree() -> void:
	var files := _collect_gd_files("res://src/core")
	assert_true(files.size() > 0, "core should contain scripts")
	for file_path in files:
		var file := FileAccess.open(file_path, FileAccess.READ)
		assert_true(file != null, "should read %s" % file_path)
		var text := file.get_as_text()
		for pattern in FORBIDDEN_PATTERNS:
			assert_false(text.contains(pattern), "%s must not contain '%s'" % [file_path, pattern])
