extends RefCounted
## Test-only cache for ScenarioProbe.run_all({}) so multiple test files share one
## deterministic probe run per Godot process. Returned dictionaries are deep copies
## so a test cannot mutate the cached result.

const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")

static var _default_result: Dictionary = {}
static var _default_computed: bool = false


static func run_all_default() -> Dictionary:
	if not _default_computed:
		_default_result = ScenarioProbeScript.run_all({})
		_default_computed = true
	return _default_result.duplicate(true)
