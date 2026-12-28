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
	var summary: Dictionary = TestRunner.new([FILTER_FIXTURE_DIR], "FILTER_SUITE_TEST.GD::TEST_ALPHA").run()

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


func test_explicit_file_selection_runs_only_the_named_file() -> void:
	var pass_file: String = PASS_FIXTURE_DIR + "/pass_suite_test.gd"
	var summary: Dictionary = TestRunner.new([], "", {"files": [pass_file]}).run()

	assert_eq(summary["passed"], 2)
	assert_eq(summary["failed"], 0)
	assert_eq(summary["total"], 2)
	assert_eq(summary["test_files"], 1, "only the explicit file should load")
	assert_eq(summary["error"], "")


func test_file_substring_matches_paths_within_explicit_dirs() -> void:
	var summary: Dictionary = TestRunner.new([FILTER_FIXTURE_DIR], "", {"files": ["filter_suite"]}).run()

	assert_eq(summary["passed"], 2)
	assert_eq(summary["failed"], 0)
	assert_eq(summary["test_files"], 1)
	assert_eq(summary["error"], "")


func test_unmatched_file_selector_reports_error() -> void:
	var summary: Dictionary = TestRunner.new([], "", {"files": ["res://tests/does_not_exist_test.gd"]}).run()

	assert_eq(summary["passed"], 0)
	assert_eq(summary["failed"], 0)
	assert_true(str(summary["error"]).contains("No test files matched"), str(summary["error"]))


func test_shard_splits_sorted_files_deterministically() -> void:
	var shard_one: Dictionary = (
		TestRunner.new([FAIL_FIXTURE_DIR, PASS_FIXTURE_DIR], "", {"shard_index": 1, "shard_count": 2}).run()
	)
	var shard_two: Dictionary = (
		TestRunner.new([FAIL_FIXTURE_DIR, PASS_FIXTURE_DIR], "", {"shard_index": 2, "shard_count": 2}).run()
	)

	assert_eq(shard_one["test_files"], 1)
	assert_eq(shard_one["passed"], 1)
	assert_eq(shard_one["failed"], 1)
	assert_eq(shard_two["test_files"], 1)
	assert_eq(shard_two["passed"], 2)
	assert_eq(shard_two["failed"], 0)
	assert_eq(shard_two["error"], "")
	var pass_only: Dictionary = TestRunner.new([PASS_FIXTURE_DIR], "", {"shard_index": 1, "shard_count": 1}).run()
	assert_eq(pass_only["passed"], 2)
	assert_eq(pass_only["error"], "")


func test_parse_shard_validates_arguments() -> void:
	var valid: Dictionary = TestRunner.parse_shard("2/3")
	assert_true(valid["ok"])
	assert_eq(valid["index"], 2)
	assert_eq(valid["count"], 3)
	for bad_spec in ["", "1", "0/2", "3/2", "1/0", "a/b", "1/2/3"]:
		var parsed: Dictionary = TestRunner.parse_shard(bad_spec)
		assert_false(parsed["ok"], "shard spec should be rejected: %s" % bad_spec)
		assert_true(str(parsed["error"]).contains("--shard"), str(parsed["error"]))
	var invalid_runner: Dictionary = TestRunner.new([PASS_FIXTURE_DIR], "", {"shard_index": 2, "shard_count": 1}).run()
	assert_true(str(invalid_runner["error"]).contains("invalid shard"), str(invalid_runner["error"]))


func test_timings_option_records_file_and_test_entries() -> void:
	var runner = TestRunner.new([PASS_FIXTURE_DIR], "", {"timings": true})
	var summary: Dictionary = runner.run()
	var entries: Array = summary.get("timings", [])

	assert_eq(summary["passed"], 2)
	assert_true(entries.size() >= 3, "expected 2 test timings + 1 file timing")
	var test_entries := 0
	var file_entries := 0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		assert_true(entry.has("seconds"))
		assert_true(float(entry["seconds"]) >= 0.0)
		if str(entry.get("kind", "")) == "test":
			test_entries += 1
		elif str(entry.get("kind", "")) == "file":
			file_entries += 1
	assert_eq(test_entries, 2)
	assert_eq(file_entries, 1)
	assert_eq(runner.get_timings().size(), entries.size())


func test_deep_suite_is_not_in_default_discovery_dirs() -> void:
	assert_false(TestRunner.DEFAULT_TEST_DIRS.has("res://tests/deep"))
	assert_true(TestRunner.DEEP_TEST_DIRS.has("res://tests/deep"))
