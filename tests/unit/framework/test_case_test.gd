extends "res://tests/framework/test_case.gd"

const TEST_CASE_PATH: String = "res://tests/framework/test_case.gd"


func test_passing_assertions_record_no_failures() -> void:
	assert_true(true)
	assert_false(false)
	assert_eq(2 + 2, 4)
	assert_ne(1, 2)
	assert_greater(3, 2)
	assert_greater_equal(3, 3)
	assert_less(2, 3)
	assert_less_equal(3, 3)
	assert_is_null(null)
	assert_is_not_null("value")
	assert_has({"a": 1, "b": 2}, "a")
	assert_has([1, 2, 3], 2)
	assert_does_not_have({"a": 1}, "b")
	assert_in_delta(1.05, 1.0, 0.1)
	assert_eq(get_failures(), [])


func test_failing_assertions_record_messages() -> void:
	# Use a separate subject so intentional failures do not fail this test.
	var subject: Variant = load(TEST_CASE_PATH).new()
	subject.set_current_test("probe")
	subject.assert_eq(1, 2, "numbers differ")
	subject.assert_true(false)
	subject.assert_false(true)
	subject.assert_ne("same", "same")
	subject.assert_greater(1, 2)
	subject.assert_greater_equal(1, 2)
	subject.assert_less(2, 1)
	subject.assert_less_equal(2, 1)
	subject.assert_is_null(42)
	subject.assert_is_not_null(null)
	subject.assert_has([1, 2], 3)
	subject.assert_does_not_have({"a": 1}, "a")
	subject.assert_in_delta(1.5, 1.0, 0.1)
	subject.fail("explicit")

	var failures: Array = subject.get_failures()
	assert_eq(failures.size(), 14)
	assert_true(_any_contains(failures, "numbers differ"))
	assert_true(_any_contains(failures, "expected 2, got 1"))
	assert_true(_any_contains(failures, "explicit"))
	assert_true(_any_contains(failures, "expected a non-null value"))


func test_string_values_are_quoted_in_failure_details() -> void:
	var subject: Variant = load(TEST_CASE_PATH).new()
	subject.set_current_test("probe")
	subject.assert_eq("actual", "expected")

	var failures: Array = subject.get_failures()
	assert_eq(failures.size(), 1)
	assert_true(str(failures[0]).contains('"expected"'))
	assert_true(str(failures[0]).contains('"actual"'))


func test_test_name_prefixes_failures() -> void:
	var subject: Variant = load(TEST_CASE_PATH).new()
	subject.set_current_test("res://sample_test.gd::test_example")
	subject.fail("broken")

	var failures: Array = subject.get_failures()
	assert_eq(failures.size(), 1)
	assert_true(str(failures[0]).begins_with("res://sample_test.gd::test_example: broken"))


func _any_contains(values: Array, needle: String) -> bool:
	for value: Variant in values:
		if str(value).contains(needle):
			return true
	return false
