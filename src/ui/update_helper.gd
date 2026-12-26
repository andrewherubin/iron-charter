class_name UiUpdateHelper
extends RefCounted
## Pure updater/version helpers (no process execution, network, or git calls).

const GAME_PAGE_URL := "https://andrewherubin.github.io/iron-charter/"
const DEFAULT_BRANCH := "main"
const LAUNCHED_TEXT := "Updater launched in a new window. Restart the game after it finishes."


static func local_version(version_text: String, sha: String) -> String:
	var version := version_text.strip_edges()
	if version == "":
		version = "dev"
	var short_sha := sha.strip_edges()
	if short_sha == "":
		return version
	return "%s (%s)" % [version, short_sha]


static func version_line(version_text: String, sha: String) -> String:
	return "Version: %s" % local_version(version_text, sha)


static func check_status(info: Dictionary) -> Dictionary:
	var result := {}
	if info.is_empty():
		result = {"state": "idle", "short": "Not checked", "text": "Update status: not checked."}
	elif bool(info.get("checking", false)):
		result = {
			"state": "checking",
			"short": "Checking...",
			"text": "Update status: checking for updates...",
		}
	elif bool(info.get("git_missing", false)):
		result = {
			"state": "git_missing",
			"short": "Git missing",
			"text":
			(
				"Update status: git was not found. Install Git for Windows, or reinstall from the game page to update: %s"
				% GAME_PAGE_URL
			),
		}
	elif not bool(info.get("is_repo", false)):
		result = {
			"state": "not_git",
			"short": "Reinstall to update",
			"text":
			(
				"Update status: this copy is not a git checkout (installed from zip). Reinstall from the game page to update: %s"
				% GAME_PAGE_URL
			),
		}
	elif int(info.get("fetch_code", 0)) != 0:
		result = {
			"state": "offline",
			"short": "Offline",
			"text": "Update status: could not reach origin. Check your internet connection and try again.",
		}
	else:
		var local_sha := str(info.get("local_sha", "")).strip_edges()
		var remote_sha := str(info.get("remote_sha", "")).strip_edges()
		var branch := str(info.get("branch", "")).strip_edges()
		if branch == "":
			branch = DEFAULT_BRANCH
		if local_sha == "" or remote_sha == "":
			result = {
				"state": "unknown",
				"short": "Unknown",
				"text": "Update status: could not determine local/remote version.",
			}
		elif local_sha == remote_sha:
			result = {
				"state": "up_to_date",
				"short": "Up to date",
				"text": "Update status: up to date (%s on %s)." % [local_sha, branch],
			}
		else:
			var counts := _clean_counts(str(info.get("counts", "")))
			var suffix := (" (%s)" % counts) if counts != "" else ""
			result = {
				"state": "update_available",
				"short": "Update available!",
				"text":
				(
					"Update status: update available. Local %s, remote %s on %s%s. Click Update Game."
					% [local_sha, remote_sha, branch, suffix]
				),
			}
	return result


static func updater_command(
	root: String, has_update_cmd: bool, has_update_ps1: bool, has_dev_py: bool, os_name: String = "Windows"
) -> Dictionary:
	var base := _normalize_root(root)
	if os_name == "Windows":
		return _windows_updater_command(base, has_update_cmd, has_update_ps1, has_dev_py)
	var dev_py_path := base.path_join("tools").path_join("dev.py")
	if has_dev_py:
		return _cmd_result("dev_py", "python3", [dev_py_path, "update"])
	if has_update_ps1:
		return _cmd_result("update_ps1", "pwsh", ["-NoProfile", "-File", base.path_join("update.ps1")])
	return {
		"ok": false,
		"kind": "none",
		"error": "NO_UPDATER",
		"executable": "",
		"args": [],
		"text": "No updater script found in %s." % base,
	}


static func _windows_updater_command(
	base: String, has_update_cmd: bool, has_update_ps1: bool, has_dev_py: bool
) -> Dictionary:
	# cmd.exe treats forward slashes as switches after "start /D"; use Windows separators.
	var win_base := base.replace("/", "\\")
	var win_cmd := win_base + "\\update.cmd"
	var win_ps1 := win_base + "\\update.ps1"
	if has_update_cmd:
		return _cmd_result(
			"update_cmd",
			"cmd.exe",
			["/c", "start", "Iron Charter Update", "/D", win_base, win_cmd],
		)
	if has_update_ps1:
		return _cmd_result(
			"update_ps1",
			"cmd.exe",
			[
				"/c",
				"start",
				"Iron Charter Update",
				"/D",
				win_base,
				"powershell.exe",
				"-NoProfile",
				"-ExecutionPolicy",
				"Bypass",
				"-File",
				win_ps1,
			],
		)
	if has_dev_py:
		return _cmd_result("dev_py", "python3", [base.path_join("tools").path_join("dev.py"), "update"])
	return {
		"ok": false,
		"kind": "none",
		"error": "NO_UPDATER",
		"executable": "",
		"args": [],
		"text": "No updater script found in %s." % base,
	}


static func _cmd_result(kind: String, executable: String, args: Array) -> Dictionary:
	return {
		"ok": true,
		"kind": kind,
		"error": "",
		"executable": executable,
		"args": args,
		"text": LAUNCHED_TEXT,
	}


static func _normalize_root(root: String) -> String:
	var base := root.strip_edges()
	while base.length() > 1 and (base.ends_with("/") or base.ends_with("\\")):
		base = base.substr(0, base.length() - 1)
	if base == "":
		return "."
	return base


static func _clean_counts(raw: String) -> String:
	var cleaned := raw.replace("\t", " ").replace("\r", " ").replace("\n", " ").strip_edges()
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	return cleaned
