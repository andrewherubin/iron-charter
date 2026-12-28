extends "res://tests/framework/test_case.gd"

const UiUpdateHelper = preload("res://src/ui/update_helper.gd")


func test_local_version_and_version_line_formatting() -> void:
	assert_eq(UiUpdateHelper.local_version("", ""), "dev")
	assert_eq(UiUpdateHelper.local_version("   ", "   "), "dev")
	assert_eq(UiUpdateHelper.local_version("1.2.0", ""), "1.2.0")
	assert_eq(UiUpdateHelper.local_version("1.2.0", "abc1234"), "1.2.0 (abc1234)")
	assert_eq(UiUpdateHelper.local_version(" dev\n", " def5678 "), "dev (def5678)")
	assert_eq(UiUpdateHelper.version_line("1.2.0", "abc1234"), "Version: 1.2.0 (abc1234)")
	assert_eq(UiUpdateHelper.version_line("", ""), "Version: dev")


func test_check_status_idle_checking_and_repo_errors() -> void:
	var idle := UiUpdateHelper.check_status({})
	assert_eq(str(idle.get("state", "")), "idle")
	assert_eq(str(idle.get("short", "")), "Not checked")
	assert_true(str(idle.get("text", "")).contains("not checked"))
	var checking := UiUpdateHelper.check_status({"checking": true})
	assert_eq(str(checking.get("state", "")), "checking")
	assert_eq(str(checking.get("short", "")), "Checking...")
	assert_true(str(checking.get("text", "")).contains("checking"))
	var git_missing := UiUpdateHelper.check_status({"git_missing": true})
	assert_eq(str(git_missing.get("state", "")), "git_missing")
	assert_eq(str(git_missing.get("short", "")), "Git missing")
	assert_true(str(git_missing.get("text", "")).contains("git was not found"))
	assert_true(str(git_missing.get("text", "")).contains(UiUpdateHelper.GAME_PAGE_URL))
	var not_git := UiUpdateHelper.check_status({"is_repo": false})
	assert_eq(str(not_git.get("state", "")), "not_git")
	assert_eq(str(not_git.get("short", "")), "Reinstall to update")
	assert_true(str(not_git.get("text", "")).contains("not a git checkout"))
	assert_true(str(not_git.get("text", "")).contains("zip"))
	assert_true(str(not_git.get("text", "")).contains(UiUpdateHelper.GAME_PAGE_URL))
	var offline := UiUpdateHelper.check_status({"is_repo": true, "fetch_code": 1})
	assert_eq(str(offline.get("state", "")), "offline")
	assert_eq(str(offline.get("short", "")), "Offline")
	assert_true(str(offline.get("text", "")).contains("could not reach origin"))
	var unknown_local := UiUpdateHelper.check_status(
		{"is_repo": true, "fetch_code": 0, "local_sha": "", "release_tag": "v0.1.0", "release_sha": "abc1234"}
	)
	assert_eq(str(unknown_local.get("state", "")), "unknown")
	var unknown_release := UiUpdateHelper.check_status(
		{"is_repo": true, "fetch_code": 0, "local_sha": "abc1234", "release_tag": "v0.1.0", "release_sha": ""}
	)
	assert_eq(str(unknown_release.get("state", "")), "unknown")


func test_check_status_up_to_date_and_update_available() -> void:
	var up_to_date := (
		UiUpdateHelper
		. check_status(
			{
				"is_repo": true,
				"fetch_code": 0,
				"local_sha": "abc1234",
				"release_tag": "v0.1.0",
				"release_sha": "abc1234",
			}
		)
	)
	assert_eq(str(up_to_date.get("state", "")), "up_to_date")
	assert_eq(str(up_to_date.get("short", "")), "Up to date")
	var up_to_date_text := str(up_to_date.get("text", ""))
	assert_true(up_to_date_text.contains("abc1234"))
	assert_true(up_to_date_text.contains("release v0.1.0"))
	var available := (
		UiUpdateHelper
		. check_status(
			{
				"is_repo": true,
				"fetch_code": 0,
				"local_sha": "aaaa111",
				"release_tag": "v0.2.0",
				"release_sha": "bbbb222",
			}
		)
	)
	assert_eq(str(available.get("state", "")), "update_available")
	assert_eq(str(available.get("short", "")), "Update available!")
	var available_text := str(available.get("text", ""))
	assert_true(available_text.contains("Local aaaa111"))
	assert_true(available_text.contains("latest release v0.2.0"))
	assert_true(available_text.contains("bbbb222"))
	assert_true(available_text.contains("Click Update Game."))


func test_check_status_no_release() -> void:
	var missing_flag := UiUpdateHelper.check_status(
		{"is_repo": true, "fetch_code": 0, "local_sha": "abc1234", "release_tag_missing": true}
	)
	assert_eq(str(missing_flag.get("state", "")), "no_release")
	assert_eq(str(missing_flag.get("short", "")), "No release")
	assert_true(str(missing_flag.get("text", "")).contains("no release tags found"))
	var empty_tag := UiUpdateHelper.check_status(
		{"is_repo": true, "fetch_code": 0, "local_sha": "abc1234", "release_tag": "", "release_sha": ""}
	)
	assert_eq(str(empty_tag.get("state", "")), "no_release")


func test_updater_command_windows_preference_order() -> void:
	var root := "C:/Games/Iron Charter"
	var cmd := UiUpdateHelper.updater_command(root, true, true, true, "Windows")
	assert_true(bool(cmd.get("ok", false)))
	assert_eq(str(cmd.get("kind", "")), "update_cmd")
	assert_eq(str(cmd.get("executable", "")), "cmd.exe")
	var cmd_args: Array = cmd.get("args", [])
	assert_eq(str(cmd_args[0]), "/c")
	assert_eq(str(cmd_args[1]), "start")
	assert_eq(str(cmd_args[2]), "Iron Charter Update")
	assert_eq(str(cmd_args[3]), "/D")
	assert_eq(str(cmd_args[4]), "C:\\Games\\Iron Charter")
	assert_true(str(cmd_args[5]).contains("\\"))
	assert_true(str(cmd_args[5]).ends_with("update.cmd"))
	assert_eq(str(cmd.get("text", "")), UiUpdateHelper.LAUNCHED_TEXT)
	var ps1 := UiUpdateHelper.updater_command(root, false, true, true, "Windows")
	assert_true(bool(ps1.get("ok", false)))
	assert_eq(str(ps1.get("kind", "")), "update_ps1")
	assert_eq(str(ps1.get("executable", "")), "cmd.exe")
	var ps1_args: Array = ps1.get("args", [])
	assert_true(ps1_args.has("powershell.exe"))
	assert_true(ps1_args.has("-NoProfile"))
	assert_true(ps1_args.has("-ExecutionPolicy"))
	assert_true(ps1_args.has("Bypass"))
	assert_true(ps1_args.has("-File"))
	assert_true(str(ps1_args[ps1_args.size() - 1]).ends_with("update.ps1"))
	var dev_py := UiUpdateHelper.updater_command(root, false, false, true, "Windows")
	assert_true(bool(dev_py.get("ok", false)))
	assert_eq(str(dev_py.get("kind", "")), "dev_py")
	assert_eq(str(dev_py.get("executable", "")), "python3")
	var dev_args: Array = dev_py.get("args", [])
	assert_eq(str(dev_args[0]), root.path_join("tools").path_join("dev.py"))
	assert_eq(str(dev_args[1]), "update")
	var none := UiUpdateHelper.updater_command(root, false, false, false, "Windows")
	assert_false(bool(none.get("ok", true)))
	assert_eq(str(none.get("kind", "")), "none")
	assert_eq(str(none.get("error", "")), "NO_UPDATER")
	assert_true(str(none.get("text", "")).contains(root))
	assert_eq((none.get("args", [1]) as Array).size(), 0)


func test_updater_command_root_normalization_and_non_windows() -> void:
	var forward := UiUpdateHelper.updater_command("C:/Games/Iron Charter/", true, false, false, "Windows")
	var forward_args: Array = forward.get("args", [])
	assert_eq(str(forward_args[4]), "C:\\Games\\Iron Charter")
	assert_true(str(forward_args[5]).contains("\\"))
	assert_true(str(forward_args[5]).ends_with("update.cmd"))
	var backslash_root := "C:\\Games\\Iron Charter\\"
	var backslash := UiUpdateHelper.updater_command(backslash_root, true, false, false, "Windows")
	var backslash_args: Array = backslash.get("args", [])
	assert_eq(str(backslash_args[4]), "C:\\Games\\Iron Charter")
	assert_true(str(backslash_args[5]).ends_with("update.cmd"))
	var empty_root := UiUpdateHelper.updater_command("", false, true, false, "Windows")
	var empty_args: Array = empty_root.get("args", [])
	assert_eq(str(empty_args[4]), ".")
	assert_true(str(empty_args[empty_args.size() - 1]).ends_with("update.ps1"))
	var linux_dev := UiUpdateHelper.updater_command("/opt/iron", true, true, true, "Linux")
	assert_eq(str(linux_dev.get("kind", "")), "dev_py")
	assert_eq(str(linux_dev.get("executable", "")), "python3")
	var linux_dev_args: Array = linux_dev.get("args", [])
	assert_eq(str(linux_dev_args[0]), "/opt/iron/tools/dev.py")
	var linux_ps1 := UiUpdateHelper.updater_command("/opt/iron", true, true, false, "Linux")
	assert_eq(str(linux_ps1.get("kind", "")), "update_ps1")
	assert_eq(str(linux_ps1.get("executable", "")), "pwsh")
	var linux_ps1_args: Array = linux_ps1.get("args", [])
	assert_eq(str(linux_ps1_args[0]), "-NoProfile")
	assert_eq(str(linux_ps1_args[1]), "-File")
	assert_true(str(linux_ps1_args[2]).ends_with("update.ps1"))
