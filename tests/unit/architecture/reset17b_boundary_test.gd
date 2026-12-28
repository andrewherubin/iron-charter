extends "res://tests/framework/test_case.gd"
## Architecture boundary for RESET-17B: CounterOps is a headless core module
## with no UI/AI/simulation/networking/content dependencies.

const NEW_CORE_FILES: Array[String] = ["res://src/core/counter_ops.gd"]

const FORBIDDEN_REFERENCES: Array[String] = [
	"res://src/ui/",
	"res://src/ai/",
	"res://src/net/",
	"res://src/sim/",
	"res://src/content/",
	"extends Node",
	"extends Control",
	"extends SceneTree",
]


func _read_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	assert_true(file != null, "should read %s" % path)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


func test_reset17b_counter_ops_is_headless_and_exposes_contract() -> void:
	for path in NEW_CORE_FILES:
		var text := _read_file(path)
		assert_true(text.contains("extends RefCounted"), "%s should extend RefCounted" % path)
		for forbidden in FORBIDDEN_REFERENCES:
			assert_false(text.contains(forbidden), "%s must not reference %s" % [path, forbidden])
		for symbol in [
			"static func validate_effect(",
			"static func add_counter(",
			"static func remove_counter(",
			"static func move_counter(",
		]:
			assert_true(text.contains(symbol), "%s exposes %s" % [path, symbol])
