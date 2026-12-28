class_name UiUpdatePanel
extends HBoxContainer
## Top-bar version and in-game update controls. Process execution stays in the UI layer.

const UiTheme = preload("res://src/ui/theme.gd")
const UiUpdateHelper = preload("res://src/ui/update_helper.gd")

var _version_label: Label
var _status_label: Label
var _check_button: Button
var _update_button: Button
var _root: String = ""
var _version_text: String = ""
var _sha: String = ""
var _busy: bool = false
var _repo_state: String = "unknown"
var _last_status: Dictionary = {}


func _init() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_version_label = UiTheme.label("Version: dev", 12, UiTheme.TEXT_MUTED)
	_version_label.tooltip_text = "Local game version and git commit"
	_version_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_version_label)
	_status_label = UiTheme.label("Update: Not checked", 12, UiTheme.TEXT_MUTED)
	_status_label.clip_text = true
	_status_label.custom_minimum_size = Vector2(168, 0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_status_label)
	_check_button = UiTheme.button("Check for Updates", "SecondaryButton")
	_check_button.add_theme_font_size_override("font_size", 12)
	_check_button.tooltip_text = "Fetch the latest origin branch and compare it with this checkout."
	_check_button.pressed.connect(_on_check_pressed)
	add_child(_check_button)
	_update_button = UiTheme.button("Update Game", "SecondaryButton")
	_update_button.add_theme_font_size_override("font_size", 12)
	_update_button.tooltip_text = "Launch update.cmd / update.ps1 in a new window."
	_update_button.pressed.connect(_on_update_pressed)
	add_child(_update_button)


func _ready() -> void:
	_root = _project_root()
	_read_local_version()
	_set_status(UiUpdateHelper.check_status({}))


func _project_root() -> String:
	return ProjectSettings.globalize_path("res://")


func _read_local_version() -> void:
	_version_text = ""
	var version_path := _root.path_join("VERSION")
	if FileAccess.file_exists(version_path):
		var file := FileAccess.open(version_path, FileAccess.READ)
		if file != null:
			_version_text = file.get_as_text().strip_edges()
			file.close()
	_sha = ""
	_repo_state = _detect_repo_state()
	if _repo_state == "ok":
		var head := _run_git(["-C", _root, "rev-parse", "--short", "HEAD"])
		if bool(head.get("ok", false)):
			_sha = str(head.get("out", ""))
	_version_label.text = UiUpdateHelper.version_line(_version_text, _sha)


func _detect_repo_state() -> String:
	var version := _run_git(["--version"])
	var version_out := str(version.get("out", ""))
	if not bool(version.get("ok", false)) or not version_out.begins_with("git version"):
		return "git_missing"
	var repo := _run_git(["-C", _root, "rev-parse", "--is-inside-work-tree"])
	if not bool(repo.get("ok", false)) or str(repo.get("out", "")).strip_edges() != "true":
		return "not_git"
	return "ok"


func _run_git(args: Array) -> Dictionary:
	var command_args := PackedStringArray()
	for arg in args:
		command_args.append(str(arg))
	var output: Array = []
	var exit_code := OS.execute("git", command_args, output, true, false)
	var text := ""
	if not output.is_empty():
		text = str(output[0]).strip_edges()
	return {"ok": exit_code == 0, "code": exit_code, "out": text}


func _set_busy(value: bool) -> void:
	_busy = value
	_check_button.disabled = value
	_update_button.disabled = value


func _set_status(status: Dictionary) -> void:
	_last_status = status
	var state := str(status.get("state", "idle"))
	var color := UiTheme.TEXT_MUTED
	match state:
		"up_to_date":
			color = UiTheme.GREEN
		"update_available", "launched", "no_updater", "launch_failed":
			color = UiTheme.AMBER_BRIGHT
		"offline", "git_missing":
			color = UiTheme.RED
		"not_git", "unknown":
			color = UiTheme.AMBER
		"checking":
			color = UiTheme.TEAL
		_:
			color = UiTheme.TEXT_MUTED
	var short_text := str(status.get("short", "Not checked"))
	var full_text := str(status.get("text", ""))
	_status_label.text = "Update: %s" % short_text
	_status_label.tooltip_text = full_text
	_status_label.add_theme_color_override("font_color", color)


func _on_check_pressed() -> void:
	if _busy:
		return
	_set_busy(true)
	_set_status(UiUpdateHelper.check_status({"checking": true}))
	if is_inside_tree():
		await get_tree().process_frame
	if _root == "":
		_root = _project_root()
	_repo_state = _detect_repo_state()
	var info := {
		"is_repo": _repo_state == "ok",
		"git_missing": _repo_state == "git_missing",
	}
	if _repo_state == "ok":
		var fetch_result := _run_git(["-C", _root, "fetch", "--prune", "origin"])
		var fetched := bool(fetch_result.get("ok", false))
		info["fetch_code"] = 0 if fetched else 1
		if fetched:
			_collect_remote_status(info)
	_set_status(UiUpdateHelper.check_status(info))
	if is_inside_tree():
		_set_busy(false)
	else:
		_busy = false


func _collect_remote_status(info: Dictionary) -> void:
	var branch_result := _run_git(["-C", _root, "rev-parse", "--abbrev-ref", "HEAD"])
	var branch := ""
	if bool(branch_result.get("ok", false)):
		branch = str(branch_result.get("out", "")).strip_edges()
	if branch == "":
		branch = UiUpdateHelper.DEFAULT_BRANCH
	var local_result := _run_git(["-C", _root, "rev-parse", "--short", "HEAD"])
	var local_sha := ""
	if bool(local_result.get("ok", false)):
		local_sha = str(local_result.get("out", "")).strip_edges()
	var remote_ref := "origin/%s" % branch
	var remote_result := _run_git(["-C", _root, "rev-parse", "--short", remote_ref])
	if not bool(remote_result.get("ok", false)) or str(remote_result.get("out", "")) == "":
		remote_ref = "origin/main"
		branch = UiUpdateHelper.DEFAULT_BRANCH
		remote_result = _run_git(["-C", _root, "rev-parse", "--short", remote_ref])
	var remote_sha := ""
	if bool(remote_result.get("ok", false)):
		remote_sha = str(remote_result.get("out", "")).strip_edges()
	info["local_sha"] = local_sha
	info["remote_sha"] = remote_sha
	info["branch"] = branch
	if local_sha != "" and remote_sha != "" and local_sha != remote_sha:
		var counts_result := _run_git(["-C", _root, "rev-list", "--left-right", "--count", "HEAD...%s" % remote_ref])
		if bool(counts_result.get("ok", false)):
			info["counts"] = str(counts_result.get("out", ""))


func _on_update_pressed() -> void:
	if _busy:
		return
	if _root == "":
		_root = _project_root()
	_repo_state = _detect_repo_state()
	if _repo_state == "git_missing":
		_set_status(UiUpdateHelper.check_status({"git_missing": true}))
		return
	if _repo_state == "not_git":
		_set_status(UiUpdateHelper.check_status({"is_repo": false}))
		return
	var has_update_cmd := FileAccess.file_exists(_root.path_join("update.cmd"))
	var has_update_ps1 := FileAccess.file_exists(_root.path_join("update.ps1"))
	var has_dev_py := FileAccess.file_exists(_root.path_join("tools").path_join("dev.py"))
	var command := UiUpdateHelper.updater_command(_root, has_update_cmd, has_update_ps1, has_dev_py, OS.get_name())
	if not bool(command.get("ok", false)):
		_set_status({"state": "no_updater", "short": "No updater", "text": str(command.get("text", "No updater."))})
		return
	var args := PackedStringArray()
	var raw_args = command.get("args", [])
	if raw_args is Array:
		for arg in raw_args:
			args.append(str(arg))
	var pid := OS.create_process(str(command.get("executable", "")), args, true)
	if pid <= 0:
		_set_status(
			{
				"state": "launch_failed",
				"short": "Launch failed",
				"text": "Update status: could not launch the updater process.",
			}
		)
		return
	_set_status(
		{
			"state": "launched",
			"short": "Updater launched",
			"text": "Update status: %s" % str(command.get("text", UiUpdateHelper.LAUNCHED_TEXT)),
		}
	)
