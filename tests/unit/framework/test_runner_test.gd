extends "res://tests/framework/test_case.gd"

const TestRunner = preload("res://tests/framework/test_runner.gd")
const PASS_FIXTURE_DIR: String = "res://tests/fixtures/runner/pass"
const FAIL_FIXTURE_DIR: String = "res://tests/fixtures/runner/fail"
const FILTER_FIXTURE_DIR: String = "res://tests/fixtures/runner/filter"


func test_pass_fixture_suite_reports_success() -> void:
	var summary: Dictionary = TestRunner.new([PASS_FIXTURE_DIR]).run()

	assert_eq(summary["passed"], 2)
	assert_eq(summary["failed"], 0)
	assert_eq(summary["total"], 2)
	assert_eq(summary["test_files"], 1)
	assert_eq(summary["error"], "")


func test_fail_fixture_suite_reports_failures_with_passing_tests() -> void:
	var summary: Dictionary = TestRunner.new([FAIL_FIXTURE_DIR]).run()

	assert_eq(summary["passed"], 1)
	assert_eq(summary["failed"], 1)
	assert_eq(summary["total"], 2)
	assert_eq(summary["test_files"], 1)
	assert_eq(summary["error"], "")


func test_filter_selects_matching_tests_only() -> void:
	var summary: Dictionary = TestRunner.new([FILTER_FIXTURE_DIR], "beta").run()

	assert_eq(summary["passed"], 1)
	assert_eq(summary["failed"], 0)
	assert_eq(summary["total"], 1)
	assert_eq(summary["test_files"], 1)
	assert_eq(summary["error"], "")


func test_filter_is_case_insensitive_path_substring() -> void:
	var summary: Dictionary = (
		TestRunner.new([FILTER_FIXTURE_DIR], "FILTER_SUITE_TEST.GD::TEST_ALPHA").run()
	)

	assert_eq(summary["passed"], 1)
	assert_eq(summary["failed"], 0)
	assert_eq(summary["total"], 1)
	assert_eq(summary["error"], "")


func test_no_matching_tests_is_reported_as_error() -> void:
	var summary: Dictionary = TestRunner.new([FILTER_FIXTURE_DIR], "no_such_test_zzz").run()

	assert_eq(summary["passed"], 0)
	assert_eq(summary["failed"], 0)
	assert_eq(summary["total"], 0)
	assert_true(str(summary["error"]).contains("No tests matched"), "missing no-match error")


func test_multiple_directories_are_discovered_and_sorted() -> void:
	var summary: Dictionary = TestRunner.new([FAIL_FIXTURE_DIR, PASS_FIXTURE_DIR]).run()

	assert_eq(summary["passed"], 3)
	assert_eq(summary["failed"], 1)
	assert_eq(summary["total"], 4)
	assert_eq(summary["test_files"], 2)
	assert_eq(summary["error"], "")
