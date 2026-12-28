extends "res://tests/framework/test_case.gd"
## Architecture boundary for RESET-14: CostManager and LimitsLedger are
## headless core modules with no UI/AI/simulation/networking/content/scene
## dependencies.

const NEW_CORE_FILES: Array[String] = [
	"res://src/core/cost_manager.gd",
	"res://src/core/cost_components.gd",
	"res://src/core/cost_targets.gd",
	"res://src/core/limits_ledger.gd",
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


func test_reset14_core_modules_are_headless_and_isolated() -> void:
	for path in NEW_CORE_FILES:
		var text := _read_file(path)
		assert_true(text.contains("extends RefCounted"), "%s should extend RefCounted" % path)
		for forbidden in FORBIDDEN_REFERENCES:
			assert_false(text.contains(forbidden), "%s must not reference %s" % [path, forbidden])


func test_reset14_declares_cost_component_and_limits_contract_surfaces() -> void:
	var cost_text := _read_file("res://src/core/cost_manager.gd")
	for symbol in [
		"static func normalize_cost(",
		"static func validate(",
		"static func pay(",
		"static func enumerate_payments(",
		"static func pay_cost_offer(",
		"static func pay_trigger_cost(",
	]:
		assert_true(cost_text.contains(symbol), "CostManager exposes %s" % symbol)
	for component_id in [
		"resources",
		"commit",
		"sacrifice",
		"discard",
		"exile",
		"lose_life",
		"spend_counter",
		"remove_counter",
	]:
		assert_true(cost_text.contains('"%s"' % component_id), "CostManager handles %s" % component_id)
	var limits_text := _read_file("res://src/core/limits_ledger.gd")
	for symbol in [
		"static func normalize_limits(",
		"static func is_available(",
		"static func mark_used(",
		"static func reset_for_turn(",
		"static func shared_available(",
		"static func mark_shared_used(",
	]:
		assert_true(limits_text.contains(symbol), "LimitsLedger exposes %s" % symbol)
	for scope in ["source", "player", "shared"]:
		assert_true(limits_text.contains('"%s"' % scope), "LimitsLedger supports %s scope" % scope)
