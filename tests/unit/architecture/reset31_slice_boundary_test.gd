extends "res://tests/framework/test_case.gd"
## RESET-31 architecture/isolation: the slice proxy fixture stays dev/test-only,
## never enters live formats/decks/site/core, and the dev boot switch adds no
## UI rules computations (RESET-22 UI boundary test covers the reset surfaces).

const SliceProxyScript = preload("res://src/sim/slice_proxy.gd")


func _read_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	assert_true(file != null, "should read %s" % path)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


func _dir_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for name in dir.get_files():
		if str(name).ends_with(".json"):
			out.append(str(name))
	out.sort()
	return out


func test_proxy_fixture_never_written_to_live_formats_decks_or_site() -> void:
	for name in _dir_files("res://data/formats"):
		var text := _read_file("res://data/formats/" + name)
		assert_false(text.contains("slice_proxy"), "live format %s has no proxy fixture" % name)
		assert_false(text.contains("slice_proxy_filler_"), "live format %s has no proxy fillers" % name)
	for name2 in _dir_files("res://data/decks"):
		assert_false(name2.contains("slice_proxy"), "live deck %s is not a proxy deck" % name2)
		var deck_text := _read_file("res://data/decks/" + name2)
		assert_false(deck_text.contains("slice_proxy_filler_"), "live deck %s has no proxy fillers" % name2)
	for faction in SliceProxyScript.SLICE_FACTIONS:
		var dev_cards_text := _read_file("res://data/generations/gen-01/compiled/dev/cards/%s.json" % faction)
		assert_false(dev_cards_text.contains("slice_proxy_filler_"), "compiled dev cards contain no proxy fillers")
	var source_dir := DirAccess.open("res://data/generations/gen-01/source/cards")
	assert_true(source_dir != null)
	if source_dir != null:
		for faction in SliceProxyScript.SLICE_FACTIONS:
			var faction_dir := DirAccess.open("res://data/generations/gen-01/source/cards/%s" % faction)
			if faction_dir == null:
				continue
			for file_name in faction_dir.get_files():
				assert_false(str(file_name).contains("slice_proxy"), "source cards contain no proxy fixture files")
	var site_text := _read_file("res://site/cards.html")
	assert_true(site_text.contains("gov_u_tax_assessor"), "live reset site lists the live 65-card pool")
	assert_false(site_text.contains("slice_proxy"), "live site has no proxy fixture")
	var manifest := _read_file("res://data/generations/gen-01/manifest.json")
	assert_false(manifest.contains("slice_proxy_filler_"), "live legacy manifest has no proxy fillers")
	var compiled_manifest := _read_file("res://data/generations/gen-01/compiled/manifest.json")
	assert_false(compiled_manifest.contains("slice_proxy_filler_"), "compiled dev manifest has no proxy fillers")
	var content: Dictionary = SliceProxyScript.content()
	assert_true(bool(content.get("proxy_fixture", {}).get("dev_only", false)))
	assert_true(bool(content.get("proxy_fixture", {}).get("not_production", false)))


func test_core_does_not_reference_slice_fixture_or_harness() -> void:
	var dir := DirAccess.open("res://src/core")
	assert_true(dir != null)
	for path in _collect_gd_files("res://src/core"):
		var text := _read_file(path)
		for forbidden in ["slice_proxy", "slice_smoke", "slice_drills", "SliceProxy", "SliceSmoke", "SliceDrills"]:
			assert_false(text.contains(forbidden), "%s must not reference %s" % [path, forbidden])


func test_dev_boot_switch_is_ui_only_and_default_boot_loads_live_reset_content() -> void:
	var boot_text := _read_file("res://src/ui/boot.gd")
	assert_true(boot_text.contains("UiDevBootContentScript.content_for_args"), "boot uses dev content helper")
	assert_true(boot_text.contains("UiDevBootContentScript.seat_entry_for_selection"), "boot uses dev seat helper")
	var helper_text := _read_file("res://src/ui/dev_boot_content.gd")
	for forbidden in [
		"DerivedState.",
		"DebtHook.",
		"WardHook.",
		"PlayerCounters.",
		"LifeHook.",
		"StatusHooks.",
		"CounterOps.",
		"DecisionManager.",
		"EffectExecutor.",
		"SelectorResolver.",
		"ExpressionEvaluator.",
		"ZoneMover.",
		"CostManager.",
		"TurnFlow.",
		"Checkpoint.",
		"GameState.",
	]:
		assert_false(helper_text.contains(forbidden), "dev boot helper must not compute rules: %s" % forbidden)
	var helper = load("res://src/ui/dev_boot_content.gd")
	var slice_content: Dictionary = helper.content_for_args(PackedStringArray(["--slice-proxy"]))
	assert_eq(int((slice_content.get("cards", []) as Array).size()), 65, "dev flag loads the 65-card alpha dev bundle")
	assert_eq(int((slice_content.get("leaders", []) as Array).size()), 10, "dev flag loads 10 alpha Leaders")
	assert_eq(int((slice_content.get("doctrines", []) as Array).size()), 10, "dev flag loads 10 alpha Doctrines")
	var live_content: Dictionary = helper.content_for_args(PackedStringArray([]))
	assert_eq(int((live_content.get("cards", []) as Array).size()), 65, "default boot loads live reset 65 cards")
	assert_eq(int((live_content.get("leaders", []) as Array).size()), 10, "default boot loads 10 Leaders")
	assert_eq(int((live_content.get("doctrines", []) as Array).size()), 10, "default boot loads 10 Doctrines")
	assert_eq(str(live_content.get("rules_version", "")), "0.2-reset", "default boot uses 0.2-reset")
	assert_false(live_content.has("proxy_fixture"))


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
