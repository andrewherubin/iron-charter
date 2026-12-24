extends "res://tests/framework/test_case.gd"


func test_empty_test_without_assertions_is_rejected() -> void:
	pass


func test_engine_error_is_recorded_as_failure() -> void:
	push_error("intentional fixture engine error")
	assert_true(true)
