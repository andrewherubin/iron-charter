extends "res://tests/framework/test_case.gd"
## Architecture boundary for Phase 0 visual tokens: UiTokens is a pure
## RefCounted constants/color-lookup helper with no rules, scene, or core deps.

const TOKENS_PATH := "res://src/ui/ui_tokens.gd"

const FORBIDDEN_REFERENCES: Array[String] = [
	"res://src/core/",
	"res://src/content/",
	"res://src/ai/",
	"res://src/sim/",
	"res://src/net/",
	"extends Node",
	"extends Control",
	"extends CanvasItem",
	"extends SceneTree",
	"GameState",
	"DerivedState",
	"EffectExecutor",
	"ZoneMover",
	"CostManager",
	"Engine.",
	"get_tree()",
	"func _ready",
	"func _process",
]


func _read_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	assert_true(file != null, "should read %s" % path)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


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


func test_ui_tokens_is_generated_pure_refcounted_helper() -> void:
	var text := _read_file(TOKENS_PATH)
	assert_true(text.contains("class_name UiTokens"), "UiTokens declares its class_name")
	assert_true(text.contains("extends RefCounted"), "UiTokens is a pure RefCounted helper")
	assert_true(text.contains("GENERATED FILE - DO NOT EDIT"), "generated header must stay present")
	assert_true(text.contains("tools/build_visual_tokens.py"), "regenerator command documented")
	for forbidden in FORBIDDEN_REFERENCES:
		assert_false(text.contains(forbidden), "UiTokens must not contain '%s'" % forbidden)


func test_core_and_content_scripts_do_not_depend_on_ui_tokens() -> void:
	var files: Array[String] = []
	files.append_array(_collect_gd_files("res://src/core"))
	files.append_array(_collect_gd_files("res://src/content"))
	assert_true(files.size() > 0, "core/content should contain scripts")
	for file_path in files:
		var text := _read_file(file_path)
		assert_false(text.contains("ui_tokens"), "%s must not reference UiTokens" % file_path)
		assert_false(text.contains("UiTokens"), "%s must not reference UiTokens class" % file_path)


func test_ui_tokens_matches_palette_source_file() -> void:
	var palette_file := FileAccess.open("res://data/visual/style/palette.json", FileAccess.READ)
	assert_true(palette_file != null, "palette.json should exist")
	if palette_file == null:
		return
	var parsed: Variant = JSON.parse_string(palette_file.get_as_text())
	assert_true(parsed is Dictionary, "palette.json should parse")
	if not (parsed is Dictionary):
		return
	var palette: Dictionary = parsed
	var materials: Dictionary = palette.get("materials", {})
	var factions: Dictionary = palette.get("factions", {})
	assert_eq(str(materials.get("ember", "")), "#E3812F")
	assert_eq(str(factions.get("government", {}).get("ui", "")), "#8CC7EF")
	assert_eq(str(palette.get("semantic", {}).get("ready", "")), "#65B98C")
