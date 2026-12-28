extends RefCounted

## Minimal headless test runner. Discovers `*_test.gd` files under the configured
## directories (or explicit `files` selectors), runs every `test_*` method on a
## fresh instance, and reports failures. It has no scene-tree, rendering, or
## addon dependency.

const DEFAULT_TEST_DIRS: Array[String] = [
	"res://tests/unit",
	"res://tests/integration",
	"res://tests/regression",
	"res://tests/e2e",
]
const DEEP_TEST_DIRS: Array[String] = ["res://tests/deep"]
const TestErrorLogger = preload("res://tests/framework/test_error_logger.gd")

var _test_dirs: Array[String] = []
var _filter: String = ""
var _selected_files: Array[String] = []
var _shard_index: int = 0
var _shard_count: int = 0
var _timings_enabled: bool = false
var _timing_entries: Array[Dictionary] = []
var _invalid_shard_error: String = ""
var _passed: int = 0
var _failed: int = 0
var _test_files: int = 0
var _error: String = ""
var _logger = null


## `test_dirs` overrides discovery roots. When `options.files` is provided the
## runner resolves those explicit paths/substrings first and only discovers
## directories when needed (substring selectors or explicit `test_dirs`).
## Options: `files: Array`, `shard_index: int`, `shard_count: int`, `timings: bool`.
func _init(test_dirs: Array[String] = [], filter: String = "", options: Dictionary = {}) -> void:
	_filter = filter
	var raw_files = options.get("files", [])
	if raw_files is Array:
		for entry in raw_files:
			var selector: String = str(entry)
			if not selector.is_empty():
				_selected_files.append(selector)
	_test_dirs = test_dirs.duplicate()
	if _test_dirs.is_empty() and _selected_files.is_empty():
		_test_dirs = DEFAULT_TEST_DIRS.duplicate()
	_shard_index = int(options.get("shard_index", 0))
	_shard_count = int(options.get("shard_count", 0))
	if _shard_count > 0 and (_shard_index < 1 or _shard_index > _shard_count):
		_invalid_shard_error = "invalid shard %d/%d" % [_shard_index, _shard_count]
	_timings_enabled = bool(options.get("timings", false))


## Parse a `--shard i/n` argument (1-based index).
static func parse_shard(spec: String) -> Dictionary:
	var parts: PackedStringArray = spec.split("/", true)
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {
			"ok": false,
			"error": "--shard expects <index>/<count> (1-based), got: %s" % spec,
			"index": 0,
			"count": 0,
		}
	var shard_index: int = int(parts[0])
	var shard_count: int = int(parts[1])
	if shard_count < 1 or shard_index < 1 or shard_index > shard_count:
		return {
			"ok": false,
			"error": "--shard expects 1 <= index <= count, got: %s" % spec,
			"index": 0,
			"count": 0,
		}
	return {"ok": true, "error": "", "index": shard_index, "count": shard_count}


## Run all matching tests. Returns a summary dictionary and prints a machine-readable
## summary line. `error` is empty on a clean run.
func run() -> Dictionary:
	_passed = 0
	_failed = 0
	_test_files = 0
	_error = ""
	_timing_entries.clear()

	if not _invalid_shard_error.is_empty():
		_error = _invalid_shard_error
		print("ERROR: %s" % _error)
		print("SUMMARY passed=0 failed=0 total=0 files=0")
		return {
			"passed": 0,
			"failed": 0,
			"total": 0,
			"test_files": 0,
			"error": _error,
		}

	_logger = TestErrorLogger.new()
	OS.add_logger(_logger)
	var resolved: Dictionary = _resolve_test_files()
	if str(resolved["error"]).is_empty():
		var files: Array[String] = resolved["files"]
		if _shard_count > 1:
			files = _shard_files(files)
		for file_path: String in files:
			_run_file(file_path)
	else:
		_error = str(resolved["error"])
	OS.remove_logger(_logger)
	_logger = null

	if _passed == 0 and _failed == 0 and _error.is_empty():
		_error = "No tests matched (dirs=%s, filter=%s)" % [str(_test_dirs), _filter]

	var summary: Dictionary = {
		"passed": _passed,
		"failed": _failed,
		"total": _passed + _failed,
		"test_files": _test_files,
		"error": _error,
	}
	if _timings_enabled:
		summary["timings"] = _timing_entries.duplicate(true)
	if not _error.is_empty():
		print("ERROR: %s" % _error)
	print(
		(
			"SUMMARY passed=%d failed=%d total=%d files=%d"
			% [summary["passed"], summary["failed"], summary["total"], summary["test_files"]]
		)
	)
	return summary


## Recorded timing entries (empty unless options.timings was true).
func get_timings() -> Array[Dictionary]:
	return _timing_entries.duplicate(true)


func _resolve_test_files() -> Dictionary:
	var files: Array[String] = []
	if _selected_files.is_empty():
		return {"files": _discover_test_files(), "error": ""}

	var discovered: Array[String] = []
	var discovery_ready: bool = false
	for raw_selector: String in _selected_files:
		var selector: String = raw_selector.replace("\\", "/")
		var direct_path: String = _existing_test_path(selector)
		if not direct_path.is_empty():
			if not files.has(direct_path):
				files.append(direct_path)
			continue
		if not discovery_ready:
			for root: String in _discovery_dirs():
				_collect_test_files(root, discovered)
			discovered.sort()
			discovery_ready = true
		var needle: String = selector.to_lower()
		var matched: bool = false
		for candidate: String in discovered:
			if candidate.to_lower().contains(needle):
				if not files.has(candidate):
					files.append(candidate)
				matched = true
		if not matched:
			return {
				"files": [],
				"error": "No test files matched --file selector: %s" % selector,
			}
	if not _test_dirs.is_empty():
		var dir_files: Array[String] = []
		for root: String in _test_dirs:
			_collect_test_files(root, dir_files)
		for candidate: String in dir_files:
			if not files.has(candidate):
				files.append(candidate)
	files.sort()
	return {"files": files, "error": ""}


func _discovery_dirs() -> Array[String]:
	if not _test_dirs.is_empty():
		return _test_dirs
	return DEFAULT_TEST_DIRS


func _existing_test_path(selector: String) -> String:
	var candidates: Array[String] = []
	if selector.begins_with("res://"):
		candidates.append(selector)
	else:
		candidates.append("res://" + selector.trim_prefix("./"))
		candidates.append("res://" + selector.trim_prefix("/"))
	for candidate: String in candidates:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


func _shard_files(files: Array[String]) -> Array[String]:
	var selected: Array[String] = []
	for index in range(files.size()):
		if index % _shard_count == _shard_index - 1:
			selected.append(files[index])
	return selected


func _discover_test_files() -> Array[String]:
	var files: Array[String] = []
	for root: String in _test_dirs:
		_collect_test_files(root, files)
	files.sort()
	return files


func _collect_test_files(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with("."):
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect_test_files(full_path, out)
			elif entry.ends_with("_test.gd"):
				out.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _run_file(path: String) -> void:
	var file_started_usec: int = Time.get_ticks_usec()
	var executed_tests: int = 0
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		_failed += 1
		print("FAIL %s" % path)
		print("    could not load test script (parse error or missing dependency)")
		_record_file_timing(path, file_started_usec, executed_tests)
		return

	var probe: Object = script.new()
	if probe == null or not probe.has_method("get_failures") or not probe.has_method("set_current_test"):
		_failed += 1
		print("FAIL %s" % path)
		print("    test script must extend res://tests/framework/test_case.gd")
		_record_file_timing(path, file_started_usec, executed_tests)
		return

	_test_files += 1
	var method_names: Array[String] = []
	for method: Dictionary in probe.get_method_list():
		var method_name: String = str(method["name"])
		if method_name.begins_with("test_") and not method_names.has(method_name):
			method_names.append(method_name)
	method_names.sort()

	for method_name: String in method_names:
		var display_name: String = "%s::%s" % [path, method_name]
		if not _filter.is_empty() and not display_name.to_lower().contains(_filter.to_lower()):
			continue
		var test_started_usec: int = Time.get_ticks_usec()
		_run_test(script, display_name, method_name)
		executed_tests += 1
		if _timings_enabled:
			var test_seconds: float = float(Time.get_ticks_usec() - test_started_usec) / 1000000.0
			(
				_timing_entries
				. append(
					{
						"kind": "test",
						"path": path,
						"name": method_name,
						"seconds": test_seconds,
					}
				)
			)
			print("TIMING test %s::%s %.4f" % [path, method_name, test_seconds])
	_record_file_timing(path, file_started_usec, executed_tests)


func _record_file_timing(path: String, started_usec: int, executed_tests: int) -> void:
	if not _timings_enabled:
		return
	var file_seconds: float = float(Time.get_ticks_usec() - started_usec) / 1000000.0
	(
		_timing_entries
		. append(
			{
				"kind": "file",
				"path": path,
				"tests": executed_tests,
				"seconds": file_seconds,
			}
		)
	)
	print("TIMING file %s %.4f tests=%d" % [path, file_seconds, executed_tests])


func _run_test(script: GDScript, display_name: String, method_name: String) -> void:
	# Fresh instance per test isolates state between test methods.
	var instance: Object = script.new()
	instance.call("set_current_test", display_name)
	_logger.reset()
	if instance.has_method("before_each"):
		instance.call("before_each")
	instance.call(method_name)
	if instance.has_method("after_each"):
		instance.call("after_each")

	var failures: Array = instance.call("get_failures") as Array
	var engine_errors: Array[String] = _logger.get_errors()
	for engine_error: String in engine_errors:
		failures.append("%s: engine error during test: %s" % [display_name, engine_error])
	if failures.is_empty() and int(instance.call("get_assertion_count")) == 0:
		failures.append("%s: test made no assertions (empty test or aborted by a runtime error)" % display_name)
	if failures.is_empty():
		_passed += 1
		print("PASS %s" % display_name)
	else:
		_failed += 1
		print("FAIL %s" % display_name)
		for failure: Variant in failures:
			print("    %s" % str(failure))
