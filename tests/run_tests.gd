extends SceneTree

## Headless test entrypoint.
##
## Usage:
##   godot --headless --path . --script res://tests/run_tests.gd
##   godot --headless --path . --script res://tests/run_tests.gd -- --filter rng
##   godot --headless --path . --script res://tests/run_tests.gd -- --dir res://tests/fixtures/runner/pass
##   godot --headless --path . --script res://tests/run_tests.gd -- --file res://tests/unit/ai/heuristic_bot_test.gd
##   godot --headless --path . --script res://tests/run_tests.gd -- --shard 1/2
##   godot --headless --path . --script res://tests/run_tests.gd -- --timings
##   godot --headless --path . --script res://tests/run_tests.gd -- --deep
##
## `--file` accepts an explicit res:// path or a case-insensitive path substring and may be repeated.
## `--shard i/n` is 1-based over the sorted selected file list.
## `--deep` selects tests/deep only when no --dir/--file is given; otherwise it adds tests/deep.
##
## Exit codes: 0 = all tests passed; 1 = test failure or runner error; 2 = bad arguments.

const TestRunner = preload("res://tests/framework/test_runner.gd")
const USAGE: String = (
	"Usage: -- [--filter <text>] [--dir <res://path>]... [--file <path-or-substring>]... "
	+ "[--shard <i/n>] [--timings] [--deep]"
)


func _initialize() -> void:
	var parsed: Dictionary = _parse_args(OS.get_cmdline_user_args())
	if not bool(parsed["ok"]):
		print("ERROR: %s" % parsed["error"])
		print(USAGE)
		quit(2)
		return

	var dirs: Array[String] = []
	for raw_dir in parsed["dirs"]:
		dirs.append(str(raw_dir))
	var files: Array[String] = []
	for raw_file in parsed["files"]:
		files.append(str(raw_file))
	if bool(parsed["deep"]):
		if dirs.is_empty() and files.is_empty():
			dirs = TestRunner.DEEP_TEST_DIRS.duplicate()
		elif not dirs.has("res://tests/deep"):
			dirs.append("res://tests/deep")
	var options: Dictionary = {
		"files": files,
		"shard_index": int(parsed["shard_index"]),
		"shard_count": int(parsed["shard_count"]),
		"timings": bool(parsed["timings"]),
	}
	var runner: RefCounted = TestRunner.new(dirs, str(parsed["filter"]), options)
	var summary: Dictionary = runner.run()
	var failed: bool = int(summary["failed"]) > 0 or not str(summary["error"]).is_empty()
	quit(1 if failed else 0)


func _parse_args(args: PackedStringArray) -> Dictionary:
	var dirs: Array[String] = []
	var files: Array[String] = []
	var filter: String = ""
	var shard_index: int = 0
	var shard_count: int = 0
	var timings: bool = false
	var deep: bool = false
	var error_message: String = ""
	var index: int = 0
	while index < args.size() and error_message.is_empty():
		var arg: String = args[index]
		if arg == "--filter":
			if index + 1 >= args.size():
				error_message = "--filter requires a value"
				break
			index += 1
			filter = args[index]
		elif arg == "--dir":
			if index + 1 >= args.size():
				error_message = "--dir requires a value"
				break
			index += 1
			dirs.append(args[index])
		elif arg == "--file" or arg == "--files":
			if index + 1 >= args.size():
				error_message = "%s requires a value" % arg
				break
			index += 1
			if arg == "--files":
				for part in args[index].split(",", false):
					files.append(part)
			else:
				files.append(args[index])
		elif arg == "--shard":
			if index + 1 >= args.size():
				error_message = "--shard requires a value"
				break
			index += 1
			var parsed_shard: Dictionary = TestRunner.parse_shard(args[index])
			if not bool(parsed_shard["ok"]):
				error_message = str(parsed_shard["error"])
				break
			shard_index = int(parsed_shard["index"])
			shard_count = int(parsed_shard["count"])
		elif arg == "--timings":
			timings = true
		elif arg == "--deep":
			deep = true
		else:
			error_message = "unknown argument: %s" % arg
			break
		index += 1
	if not error_message.is_empty():
		return _parse_error(error_message, dirs, files, filter)
	return {
		"ok": true,
		"error": "",
		"dirs": dirs,
		"files": files,
		"filter": filter,
		"shard_index": shard_index,
		"shard_count": shard_count,
		"timings": timings,
		"deep": deep,
	}


func _parse_error(message: String, dirs: Array[String], files: Array[String], filter: String) -> Dictionary:
	return {
		"ok": false,
		"error": message,
		"dirs": dirs,
		"files": files,
		"filter": filter,
		"shard_index": 0,
		"shard_count": 0,
		"timings": false,
		"deep": false,
	}
