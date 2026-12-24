extends "res://tests/framework/test_case.gd"


func test_fixture_pass_one() -> void:
	assert_eq(1 + 1, 2)


func test_fixture_pass_two() -> void:
	assert_true(true)
