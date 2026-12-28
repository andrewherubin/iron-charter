extends "res://tests/framework/test_case.gd"
## Architecture boundary for RESET-22: UI presentation surfaces consume PlayerView,
## legal actions, and registry/content data only; rules arithmetic/state stays in core.

const UI_PRESENTATION_FILES: Array[String] = [
	"res://src/ui/counter_badges.gd",
	"res://src/ui/keyword_reminder.gd",
	"res://src/ui/decision_modal.gd",
	"res://src/ui/card_presentation.gd",
	"res://src/ui/card_layout.gd",
	"res://src/ui/card_widget.gd",
	"res://src/ui/card_art_plate.gd",
	"res://src/ui/card_face_renderer.gd",
	"res://src/ui/card_back_renderer.gd",
	"res://src/ui/charter_seal.gd",
	"res://src/ui/board_view.gd",
	"res://src/ui/arena_view.gd",
	"res://src/ui/arena_layout.gd",
	"res://src/ui/arena_feedback.gd",
	"res://src/ui/action_panel.gd",
	"res://src/ui/action_view.gd",
	"res://src/ui/action_context.gd",
	"res://src/ui/choice_modals.gd",
	"res://src/ui/combat_ui.gd",
	"res://src/ui/ui_presenter.gd",
	"res://src/ui/ui_copy.gd",
	"res://src/ui/ui_motion.gd",
]

const NEW_HELPER_FILES: Array[String] = [
	"res://src/ui/counter_badges.gd",
	"res://src/ui/keyword_reminder.gd",
	"res://src/ui/decision_modal.gd",
	"res://src/ui/card_layout.gd",
]

const FORBIDDEN_RULE_COMPUTATION: Array[String] = [
	"DerivedState.",
	"DebtHook.",
	"WardHook.",
	"PlayerCounters.",
	"LifeHook.",
	"StatusHooks.",
	"CounterOps.",
	"CombatModifiers.compute_attack_assignment",
	"DecisionManager.",
	"EffectExecutor.",
	"SelectorResolver.",
	"ExpressionEvaluator.",
	"ZoneMover.",
	"CostManager.",
	"TurnFlow.",
	"Checkpoint.",
	"GameState.",
	"resolution_frames",
]


func _read_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	assert_true(file != null, "should read %s" % path)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


func test_ui_presentation_consumes_projected_data_without_rule_computations() -> void:
	assert_true(UI_PRESENTATION_FILES.size() >= 15)
	for path in UI_PRESENTATION_FILES:
		var text := _read_file(path)
		assert_true(text.contains("extends "), "%s should be a GDScript file" % path)
		for forbidden in FORBIDDEN_RULE_COMPUTATION:
			assert_false(text.contains(forbidden), "%s must not contain rules compute '%s'" % [path, forbidden])


func test_new_reset22_helpers_have_no_core_or_scene_dependencies() -> void:
	for path in NEW_HELPER_FILES:
		var text := _read_file(path)
		assert_true(text.contains("extends RefCounted"), "%s should be a pure RefCounted helper" % path)
		assert_false(text.contains("res://src/core/"), "%s must not import core rules modules" % path)
		assert_false(text.contains("extends Node"), "%s must not depend on scene nodes" % path)
		assert_false(text.contains("extends Control"), "%s must not depend on UI nodes" % path)
		assert_false(text.contains("_engine"), "%s must not touch engine state" % path)


func test_keyword_reminders_read_registry_and_counter_badges_are_projection_helpers() -> void:
	var keyword_text := _read_file("res://src/ui/keyword_reminder.gd")
	assert_true(keyword_text.contains("res://data/content/effect-vocabulary.json"))
	for keyword_id in [
		"muster",
		"assess",
		"warrant",
		"command",
		"vigil",
		"breakthrough",
		"mobilize",
		"assemble",
		"refit",
		"collect",
		"buyout",
		"extort",
		"fallback",
	]:
		assert_true(keyword_text.contains('"%s"' % keyword_id), "keyword registry helper knows %s" % keyword_id)
	var counter_text := _read_file("res://src/ui/counter_badges.gd")
	for counter_id in ["debt", "ward", "command", "leverage"]:
		assert_true(counter_text.contains('"%s"' % counter_id), "counter badges cover %s" % counter_id)
	assert_false(counter_text.contains("Edict"), "no Edict UI presentation at launch (D-11 deferred)")
	assert_false(counter_text.contains('"shield":'), "reset counter badges do not define legacy Shield")
	var combat_text := _read_file("res://src/ui/combat_ui.gd")
	assert_true(combat_text.contains("CombatModifiers.preview_attack"))
	assert_true(combat_text.contains("CombatModifiers.preview_blocked_attack"))
	assert_false(combat_text.contains("CombatModifiers.compute_attack_assignment"))
