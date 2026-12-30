extends SceneTree

## Headless smoke check for Milestone 1 and the live boot flow.
##
## Usage:
##   godot --headless --path . --script res://tools/ci_smoke.gd
##
## Verifies that the project loads without autoload singletons, that the core
## deterministic RNG matches fixed reference values, and that the configured main
## scene loads, opens Match Setup, starts a real reset-alpha match from the UI,
## deals both opening hands, and reaches the first Development phase with cards
## rendered in hand.
## Exit codes: 0 = smoke passed; 1 = smoke failed.

const Rng = preload("res://src/core/rng.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const BOOT_SCENE_PATH: String = "res://src/ui/boot.tscn"
const EXPECTED_D6_ROLLS: Array[int] = [1, 2, 3, 1, 1, 1, 5, 5, 1, 3]
const BOOT_START_TIMEOUT_SECONDS := 3.0

var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_no_autoloads()
	_check_main_scene_setting()
	_check_deterministic_rng()
	_check_core_combat_scripts_compiled()
	await _check_boot_scene_flow()

	if _failures.is_empty():
		print("SMOKE PASS: headless bootstrap, deterministic RNG, and live boot flow are healthy.")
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


func _check_core_combat_scripts_compiled() -> void:
	# The combat resolve path depends on EffectExecutor + CombatActions compiling.
	# A stale .godot/global_script_class_cache.cfg (missing new global classes) can
	# silently break this after merges until `godot --headless --path . --import` refreshes it.
	for check in [
		["res://src/core/effect_executor.gd", "apply_damage_to_player"],
		["res://src/core/combat_actions.gd", "apply_resolve_combat"],
	]:
		var path := str(check[0])
		var method_name := str(check[1])
		var script = load(path)
		if not (script is Script):
			_failures.append(
				"%s failed to load (run `godot --headless --path . --import` to refresh the class cache)" % path
			)
			continue
		var found := false
		for method_info in (script as Script).get_script_method_list():
			if str(method_info.get("name", "")) == method_name:
				found = true
				break
		if not found:
			_failures.append(
				(
					"%s is missing %s (run `godot --headless --path . --import` to refresh the class cache)"
					% [path, method_name]
				)
			)


func _check_boot_scene_flow() -> void:
	var instance: Node = _instantiate_boot_scene()
	if instance == null:
		return
	root.add_child(instance)
	_check_boot_setup_stage(instance)
	if _check_boot_start_stage(instance):
		await _check_boot_development_stage(instance)
	await _free_boot(instance)


func _instantiate_boot_scene() -> Node:
	if not ResourceLoader.exists(BOOT_SCENE_PATH):
		_failures.append("boot scene not found: %s" % BOOT_SCENE_PATH)
		return null
	var packed: PackedScene = load(BOOT_SCENE_PATH) as PackedScene
	if packed == null:
		_failures.append("boot scene could not be loaded: %s" % BOOT_SCENE_PATH)
		return null
	var instance: Node = packed.instantiate()
	if instance == null:
		_failures.append("boot scene could not be instantiated")
		return null
	if instance.get_script() == null:
		_failures.append("boot scene root has no attached script")
		instance.free()
		return null
	return instance


func _check_boot_setup_stage(instance: Node) -> void:
	if not bool(instance.get("_content_ok")):
		_failures.append("boot could not load live reset-alpha content")
	var setup = instance.get("_setup_screen")
	if setup == null:
		_failures.append("boot did not build the Match Setup screen")
		return
	if not bool(instance.get("_setup_open")) or not bool(setup.get("visible")):
		_failures.append("boot must open Match Setup instead of showing an empty board")
	if instance.get("_engine") != null:
		_failures.append("boot must wait for Start Match before creating a match")


func _check_boot_start_stage(instance: Node) -> bool:
	var setup = instance.get("_setup_screen")
	var start_button: Button = null
	if setup != null:
		start_button = setup.get("_start_button") as Button
	if start_button == null:
		_failures.append("Match Setup has no Start Match button")
		return false
	start_button.pressed.emit()

	var engine = instance.get("_engine")
	if engine == null:
		_failures.append("Start Match did not create a match")
		return false
	if setup != null and (bool(instance.get("_setup_open")) or bool(setup.get("visible"))):
		_failures.append("Match Setup stayed open after Start Match")
	if int(engine.state.turn_number) != 1:
		_failures.append("new match did not begin on turn 1 (got %d)" % int(engine.state.turn_number))
	for seat: int in [0, 1]:
		var player: Dictionary = engine.state.get_player(seat)
		var zones: Dictionary = player.get("zones", {})
		var hand_count: int = (zones.get("hand", []) as Array).size()
		var deck_count: int = (zones.get("deck", []) as Array).size()
		if hand_count != 7:
			_failures.append("seat %d opening hand has %d cards, expected 7" % [seat, hand_count])
		if deck_count != 33:
			_failures.append("seat %d deck has %d cards after opening hand, expected 33" % [seat, deck_count])
	return true


func _check_boot_development_stage(instance: Node) -> void:
	var engine = instance.get("_engine")
	var waited: float = 0.0
	while waited < BOOT_START_TIMEOUT_SECONDS and int(engine.state.phase) != int(GameStateScript.Phase.DEVELOPMENT):
		await create_timer(0.05).timeout
		waited += 0.05
	if int(engine.state.phase) != int(GameStateScript.Phase.DEVELOPMENT):
		_failures.append(
			"match did not reach Development after Start/Draw auto-phases (phase %d)" % int(engine.state.phase)
		)
	if int(engine.state.active_seat) != 0:
		_failures.append("human seat 0 should be active in first Development (got %d)" % int(engine.state.active_seat))

	var view: Dictionary = instance.get("_view")
	var you: Dictionary = view.get("you", {})
	var you_hand: Dictionary = (you.get("zones", {}) as Dictionary).get("hand", {})
	var hand_cards: Array = you_hand.get("cards", [])
	if hand_cards.size() != 7:
		_failures.append("human PlayerView hand has %d cards, expected 7" % hand_cards.size())

	var arena = instance.get("_arena")
	var hand_box = arena.get("_hand_box") if arena != null else null
	if not (hand_box is HBoxContainer):
		_failures.append("arena hand container is missing")
	else:
		var rendered_hand_widgets: int = 0
		for child: Node in (hand_box as HBoxContainer).get_children():
			if not child.is_queued_for_deletion() and child is Control:
				rendered_hand_widgets += 1
		if rendered_hand_widgets != 7:
			_failures.append("arena rendered %d hand cards, expected 7" % rendered_hand_widgets)

	var log_lines = instance.get("_log_lines")
	if log_lines is Array:
		var has_new_match_log := false
		for raw_line in log_lines as Array:
			if str(raw_line).begins_with("New "):
				has_new_match_log = true
				break
		if not has_new_match_log:
			_failures.append("boot log is missing the New match entry")


func _free_boot(instance: Node) -> void:
	if instance == null or not is_instance_valid(instance):
		return
	instance.queue_free()
	await process_frame
