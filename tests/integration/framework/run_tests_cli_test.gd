extends "res://tests/framework/test_case.gd"

## End-to-end checks for the headless test entrypoint: real child Godot processes
## verify exit codes, filtering, fixture results, and error reporting.

const PASS_FIXTURE_DIR: String = "res://tests/fixtures/runner/pass"
const FAIL_FIXTURE_DIR: String = "res://tests/fixtures/runner/fail"
const FILTER_FIXTURE_DIR: String = "res://tests/fixtures/runner/filter"
const ERROR_FIXTURE_DIR: String = "res://tests/fixtures/runner/error"


func test_pass_fixture_exits_zero() -> void:
	var result: Dictionary = _run_suite(["--dir", PASS_FIXTURE_DIR])

	assert_eq(result["exit_code"], 0, "pass fixture should exit 0")
	assert_true(
		_output(result).contains("SUMMARY passed=2 failed=0 total=2 files=1"), _output(result)
	)
	assert_false(_output(result).contains("FAIL "), "passing run should not print FAIL lines")


func test_fail_fixture_exits_one_and_explains_failure() -> void:
	var result: Dictionary = _run_suite(["--dir", FAIL_FIXTURE_DIR])
	var output: String = _output(result)

	assert_eq(result["exit_code"], 1, "failing fixture should exit 1")
	assert_true(
		output.contains(
			"FAIL res://tests/fixtures/runner/fail/fail_suite_test.gd::test_fixture_failure"
		)
	)
	assert_true(output.contains("intentional failure fixture"), "missing expected-vs-actual detail")
	assert_true(output.contains("SUMMARY passed=1 failed=1 total=2 files=1"), output)


func test_filter_runs_only_the_matching_test() -> void:
	var result: Dictionary = _run_suite(["--dir", FILTER_FIXTURE_DIR, "--filter", "beta"])
	var output: String = _output(result)

	assert_eq(result["exit_code"], 0)
	assert_true(output.contains("test_beta_case"), output)
	assert_false(output.contains("test_alpha_case"), "filtered-out test should not run")
	assert_true(output.contains("SUMMARY passed=1 failed=0 total=1 files=1"), output)


func test_unknown_argument_exits_two_with_usage() -> void:
	var result: Dictionary = _run_suite(["--not-a-real-option"])
	var output: String = _output(result)

	assert_eq(result["exit_code"], 2, "bad arguments should exit 2")
	assert_true(output.contains("unknown argument: --not-a-real-option"), output)
	assert_true(output.contains("Usage:"), output)


func test_missing_option_value_exits_two() -> void:
	var result: Dictionary = _run_suite(["--dir"])
	var output: String = _output(result)

	assert_eq(result["exit_code"], 2)
	assert_true(output.contains("--dir requires a value"), output)


func test_no_matching_tests_exits_one() -> void:
	var result: Dictionary = _run_suite(
		["--dir", FILTER_FIXTURE_DIR, "--filter", "no_such_test_zzz"]
	)
	var output: String = _output(result)

	assert_eq(result["exit_code"], 1, "an empty selection must not be a green run")
	assert_true(output.contains("No tests matched"), output)
	assert_true(output.contains("SUMMARY passed=0 failed=0 total=0 files=1"), output)


func test_empty_tests_and_engine_errors_fail_the_run() -> void:
	var result: Dictionary = _run_suite(["--dir", ERROR_FIXTURE_DIR])
	var output: String = _output(result)

	assert_eq(result["exit_code"], 1, "empty tests and engine errors must fail the run")
	assert_true(output.contains("test made no assertions"), output)
	assert_true(output.contains("engine error during test"), output)
	assert_true(output.contains("intentional fixture engine error"), output)
	assert_true(output.contains("SUMMARY passed=0 failed=2 total=2 files=1"), output)


func _run_suite(extra_args: Array[String]) -> Dictionary:
	var output: Array = []
	var arguments: PackedStringArray = PackedStringArray(
		[
			"--headless",
			"--path",
			ProjectSettings.globalize_path("res://"),
			"--script",
			"res://tests/run_tests.gd",
			"--",
		]
	)
	for extra: String in extra_args:
		arguments.append(extra)
	var exit_code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	return {"exit_code": exit_code, "output": "\n".join(output)}


func _output(result: Dictionary) -> String:
	return str(result["output"])
