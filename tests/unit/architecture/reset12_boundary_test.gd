extends "res://tests/framework/test_case.gd"
## Architecture boundary for RESET-12: ZoneMover and DerivedState are headless
## core modules with no UI/AI/simulation/content dependencies or non-core imports.

const NEW_CORE_FILES: Array[String] = [
	"res://src/core/zone_mover.gd",
	"res://src/core/derived_state.gd",
]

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
	return file.get_as_text()


func test_reset12_core_modules_are_headless_and_isolated() -> void:
	for path in NEW_CORE_FILES:
		var text := _read_file(path)
		assert_true(text.contains("extends RefCounted"), "%s should extend RefCounted" % path)
		for forbidden in FORBIDDEN_REFERENCES:
			assert_false(text.contains(forbidden), "%s must not reference %s" % [path, forbidden])


func test_reset12_declares_shared_move_and_derived_state_contract_surfaces() -> void:
	var zone_text := _read_file("res://src/core/zone_mover.gd")
	assert_true(zone_text.contains("static func move_card("), "ZoneMover exposes one move API")
	assert_true(zone_text.contains("static func on_enter_zone("), "ZoneMover enter hook")
	assert_true(zone_text.contains("static func on_leave_zone("), "ZoneMover leave hook")
	var derived_text := _read_file("res://src/core/derived_state.gd")
	for symbol in [
		"static func add_card_counter(",
		"static func add_player_counter(",
		"static func expire_player_counters(",
		"static func add_status(",
		"static func capabilities(",
		"static func grant_ability(",
		"static func recompute(",
	]:
		assert_true(derived_text.contains(symbol), "DerivedState exposes %s" % symbol)
