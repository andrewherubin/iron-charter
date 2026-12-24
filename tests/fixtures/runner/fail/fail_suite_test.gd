extends "res://tests/framework/test_case.gd"


func test_fixture_failure() -> void:
	assert_eq(1, 2, "intentional failure fixture")


func test_fixture_pass_alongside_failure() -> void:
	assert_true(true)
