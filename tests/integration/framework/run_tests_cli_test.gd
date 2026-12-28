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
	assert_true(_output(result).contains("SUMMARY passed=2 failed=0 total=2 files=1"), _output(result))
	assert_false(_output(result).contains("FAIL "), "passing run should not print FAIL lines")


func test_fail_fixture_exits_one_and_explains_failure() -> void:
	var result: Dictionary = _run_suite(["--dir", FAIL_FIXTURE_DIR])
	var output: String = _output(result)

	assert_eq(result["exit_code"], 1, "failing fixture should exit 1")
	assert_true(output.contains("FAIL res://tests/fixtures/runner/fail/fail_suite_test.gd::test_fixture_failure"))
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
	var result: Dictionary = _run_suite(["--dir", FILTER_FIXTURE_DIR, "--filter", "no_such_test_zzz"])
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


func test_file_option_runs_only_selected_file() -> void:
	var pass_file: String = PASS_FIXTURE_DIR + "/pass_suite_test.gd"
	var result: Dictionary = _run_suite(["--file", pass_file])
	var output: String = _output(result)

	assert_eq(result["exit_code"], 0, output)
	assert_true(output.contains("PASS %s::" % pass_file), output)
	assert_false(output.contains("fail_suite_test.gd::"), "unselected files should not load")
	assert_true(output.contains("SUMMARY passed=2 failed=0 total=2 files=1"), output)


func test_file_substring_option_and_missing_selector() -> void:
	var matched: Dictionary = _run_suite(["--dir", FILTER_FIXTURE_DIR, "--file", "filter_suite"])
	assert_eq(matched["exit_code"], 0, _output(matched))
	assert_true(_output(matched).contains("SUMMARY passed=2 failed=0 total=2 files=1"), _output(matched))
	var missing: Dictionary = _run_suite(["--file", "res://tests/fixtures/runner/pass/no_such_test.gd"])
	assert_eq(missing["exit_code"], 1)
	assert_true(_output(missing).contains("No test files matched"), _output(missing))


func test_shard_option_selects_deterministic_subset() -> void:
	var shard_two: Dictionary = _run_suite(["--dir", FAIL_FIXTURE_DIR, "--dir", PASS_FIXTURE_DIR, "--shard", "2/2"])
	var shard_two_output: String = _output(shard_two)

	assert_eq(shard_two["exit_code"], 0, shard_two_output)
	assert_true(shard_two_output.contains("pass_suite_test.gd::"), shard_two_output)
	assert_false(shard_two_output.contains("fail_suite_test.gd::"), shard_two_output)
	assert_true(shard_two_output.contains("SUMMARY passed=2 failed=0 total=2 files=1"), shard_two_output)
	var invalid: Dictionary = _run_suite(["--shard", "2/1"])
	assert_eq(invalid["exit_code"], 2)
	assert_true(_output(invalid).contains("--shard expects"), _output(invalid))
	var missing: Dictionary = _run_suite(["--shard"])
	assert_eq(missing["exit_code"], 2)
	assert_true(_output(missing).contains("--shard requires a value"), _output(missing))


func test_timings_option_prints_timing_lines() -> void:
	var result: Dictionary = _run_suite(["--dir", PASS_FIXTURE_DIR, "--timings"])
	var output: String = _output(result)

	assert_eq(result["exit_code"], 0, output)
	assert_true(output.contains("TIMING test %s/" % PASS_FIXTURE_DIR), output)
	assert_true(output.contains("TIMING file %s/" % PASS_FIXTURE_DIR), output)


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
