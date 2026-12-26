extends "res://tests/framework/test_case.gd"
## Rule 11.1 static audit: src/core must use only the engine seeded RNG
## (DeterministicRng) and must not call global RNG, time, or unseeded RNG APIs.

const FORBIDDEN_GLOBAL_CALLS := [
	"randi(",
	"randf(",
	"randf_range(",
	"randi_range(",
	"randfn(",
	"randomize(",
	"RandomNumberGenerator.new(",
	"Time.",
	"OS.get_ticks",
	"OS.get_unix_time",
	"OS.get_system_time",
]


func _collect_gd_files(path: String) -> Array[String]:
	var results: Array[String] = []
	var dir := DirAccess.open(path)
	if dir == null:
		return results
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := path.path_join(name)
		if dir.current_is_dir():
			if name != "." and name != "..":
				results.append_array(_collect_gd_files(full))
		elif name.ends_with(".gd"):
			results.append(full)
		name = dir.get_next()
	dir.list_dir_end()
	results.sort()
	return results


func _strip_comment(line: String) -> String:
	var hash_index := line.find("#")
	if hash_index >= 0:
		return line.substr(0, hash_index)
	return line


func _has_global_call(code: String, needle: String) -> bool:
	# A match preceded by '.' is a method call on an object (e.g. rng.randi_range),
	# not a GDScript global function call.
	var search_from := 0
	while true:
		var idx := code.find(needle, search_from)
		if idx < 0:
			return false
		if idx == 0 or code[idx - 1] != ".":
			return true
		search_from = idx + needle.length()
	return false


func test_core_scripts_do_not_use_global_rng_or_time() -> void:
	var files := _collect_gd_files("res://src/core")
	assert_true(files.size() > 0, "core should contain scripts")
	for file_path in files:
		var file := FileAccess.open(file_path, FileAccess.READ)
		assert_true(file != null, "should read %s" % file_path)
		var lines := file.get_as_text().split("\n")
		for i in range(lines.size()):
			var code := _strip_comment(lines[i])
			for needle in FORBIDDEN_GLOBAL_CALLS:
				assert_false(
					_has_global_call(code, needle),
					"%s:%d must not call global RNG/time API '%s'" % [file_path, i + 1, needle]
				)
			# Array.shuffle() is unseeded global randomness; only DeterministicRng.shuffle() is allowed.
			if code.contains(".shuffle(") and not code.contains("rng.shuffle("):
				assert_false(true, "%s:%d must not call unseeded Array.shuffle()" % [file_path, i + 1])
