extends SceneTree

## Headless smoke check for Milestone 1.
##
## Usage:
##   godot --headless --path . --script res://tools/ci_smoke.gd
##
## Verifies that the project loads without autoload singletons, that the core
## deterministic RNG matches fixed reference values, and that the configured main
## scene loads and instantiates without a display.
## Exit codes: 0 = smoke passed; 1 = smoke failed.

const Rng = preload("res://src/core/rng.gd")
const BOOT_SCENE_PATH: String = "res://src/ui/boot.tscn"
const EXPECTED_D6_ROLLS: Array[int] = [1, 2, 3, 1, 1, 1, 5, 5, 1, 3]

var _failures: Array[String] = []


func _initialize() -> void:
	_check_no_autoloads()
	_check_main_scene_setting()
	_check_deterministic_rng()
	_check_boot_scene()

	if _failures.is_empty():
		print("SMOKE PASS: headless bootstrap, deterministic RNG, and boot scene are healthy.")
		quit(0)
		return

	for failure: String in _failures:
		printerr("SMOKE FAIL: %s" % failure)
	quit(1)


func _check_no_autoloads() -> void:
	for property: Dictionary in ProjectSettings.get_property_list():
		var property_name: String = str(property["name"])
		if property_name.begins_with("autoload/"):
			_failures.append("unexpected autoload configured: %s" % property_name)


func _check_main_scene_setting() -> void:
	var configured: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if configured != BOOT_SCENE_PATH:
		_failures.append("main scene is '%s', expected '%s'" % [configured, BOOT_SCENE_PATH])


func _check_deterministic_rng() -> void:
	var rng = Rng.new(42)
	var rolls: Array[int] = []
	for _index: int in EXPECTED_D6_ROLLS.size():
		rolls.append(rng.next_int(1, 6))
	if rolls != EXPECTED_D6_ROLLS:
		_failures.append("RNG d6 reference vector mismatch: %s" % str(rolls))

	var clone = rng.clone()
	var expected_next: int = rng.next_u32()
	var clone_next: int = clone.next_u32()
	if clone_next != expected_next:
		_failures.append("RNG clone diverged: %d != %d" % [clone_next, expected_next])


func _check_boot_scene() -> void:
	if not ResourceLoader.exists(BOOT_SCENE_PATH):
		_failures.append("boot scene not found: %s" % BOOT_SCENE_PATH)
		return
	var packed: PackedScene = load(BOOT_SCENE_PATH) as PackedScene
	if packed == null:
		_failures.append("boot scene could not be loaded: %s" % BOOT_SCENE_PATH)
		return
	var instance: Node = packed.instantiate()
	if instance == null:
		_failures.append("boot scene could not be instantiated")
		return
	if instance.get_script() == null:
		_failures.append("boot scene root has no attached script")
	root.add_child(instance)
	root.remove_child(instance)
	instance.free()
