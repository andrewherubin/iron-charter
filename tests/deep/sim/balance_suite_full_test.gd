extends "res://tests/framework/test_case.gd"
## Deep/nightly balance-simulation contract: full 7-format BalanceSuite.run_all.
## Excluded from the default PR test dirs; run with --deep (or --dir res://tests/deep).

const ContentDBScript = preload("res://src/content/content_db.gd")
const BalanceSuiteScript = preload("res://src/sim/balance_suite.gd")


func _manifest_counts() -> Dictionary:
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "manifest should load")
	if not (manifest is Dictionary):
		return {}
	return (manifest as Dictionary).get("counts", {}) as Dictionary


func test_balance_suite_run_all_covers_factions_leaders_and_doctrines() -> void:
	var opts := {
		"seed": 3,
		"bot": "random",
		"games_per_pairing": 1,
		"games_per_leader": 1,
		"games_per_doctrine": 1,
		"max_actions": 1500,
	}
	var result: Dictionary = BalanceSuiteScript.run_all(opts)
	assert_true(result.get("ok", false), "suite should run: %s" % str(result.get("errors", [])))
	var manifest_counts := _manifest_counts()
	var expected_cards := int(manifest_counts.get("cards", -1))
	var expected_factions := int(manifest_counts.get("factions", -1))
	var expected_leaders := int(manifest_counts.get("leaders", -1))
	var expected_doctrines := int(manifest_counts.get("doctrines", -1))
	var other_factions := maxi(0, expected_factions - 1)
	var fm: Dictionary = result["faction_matrix"]
	assert_eq(int(fm.get("games_completed", 0)), 25)
	assert_eq(int(fm.get("errors", []).size()), 0)
	var lm: Dictionary = result["leader_matrix"]
	assert_eq(int(lm.get("games_completed", 0)), expected_leaders * other_factions)
	assert_eq(int(lm.get("errors", []).size()), 0)
	assert_eq(int(lm["entries"].size()), expected_leaders, "all leaders measured")
	for leader in lm["entries"].values():
		assert_eq(int(leader["games"]), other_factions, "each leader should play every cross-faction matchup")
	var dm: Dictionary = result["doctrine_matrix"]
	assert_eq(int(dm.get("games_completed", 0)), expected_doctrines * other_factions)
	assert_eq(int(dm.get("errors", []).size()), 0)
	assert_eq(int(dm["entries"].size()), expected_doctrines, "all doctrines measured")
	for doctrine in dm["entries"].values():
		assert_eq(int(doctrine["games"]), other_factions, "each doctrine should play every cross-faction matchup")
	var formats_out: Dictionary = result.get("formats", {})
	assert_eq(formats_out.keys().size(), 7, "run_all should cover 1v1, 2v2, 3v3, and ffa3-6 by default")
	for format_id in ["2v2", "3v3"]:
		var section: Dictionary = formats_out.get(format_id, {})
		assert_true(section.get("ok", false), "%s section should succeed" % format_id)
		assert_eq((section.get("errors", []) as Array).size(), 0)
		var tfm: Dictionary = section.get("faction_matrix", {})
		var players := 4 if format_id == "2v2" else 6
		assert_eq(str(tfm.get("format", "")), format_id)
		assert_eq(int(tfm.get("player_count", 0)), players)
		assert_eq(int(tfm.get("games_requested", 0)), 10)
		assert_eq(int(tfm.get("games_completed", 0)), 10)
		assert_eq((tfm.get("teams", {}) as Dictionary).size(), 10)
		var team_games := 0
		for team in (tfm.get("teams", {}) as Dictionary).values():
			team_games += int((team as Dictionary).get("games", 0))
		assert_eq(team_games, 20, "each team composition should play twice per pod game")
		var faction_games := 0
		for faction_entry in (tfm.get("factions", {}) as Dictionary).values():
			faction_games += int((faction_entry as Dictionary).get("games", 0))
		assert_eq(faction_games, 10 * players, "faction seat appearances should match seats")
		var leader_games := 0
		for leader_entry in (tfm.get("leaders", {}) as Dictionary).values():
			var games := int((leader_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Leaders should be rotated across team seats" % format_id)
			leader_games += games
		assert_eq(leader_games, int(tfm.get("games_completed", 0)) * players, "every seat has a Leader attribution")
		var doctrine_games := 0
		for doctrine_entry in (tfm.get("doctrines", {}) as Dictionary).values():
			var games := int((doctrine_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Doctrines should be rotated across team seats" % format_id)
			doctrine_games += games
		assert_eq(doctrine_games, int(tfm.get("games_completed", 0)) * players, "every seat has a Doctrine attribution")
		assert_eq(int((tfm.get("first_player", {}) as Dictionary).get("games", 0)), 10)
		assert_eq((tfm.get("cards", {}) as Dictionary).size(), expected_cards)
		assert_true(int(tfm.get("total_turns", 0)) > 0)
	for format_id in ["ffa3", "ffa4", "ffa5", "ffa6"]:
		var section: Dictionary = formats_out.get(format_id, {})
		assert_true(section.get("ok", false), "%s section should succeed" % format_id)
		assert_eq((section.get("errors", []) as Array).size(), 0)
		var tfm: Dictionary = section.get("faction_matrix", {})
		var players := int(format_id.substr(3))
		var expected_games := 10 if format_id == "ffa3" else 5
		assert_eq(str(tfm.get("format", "")), format_id)
		assert_eq(int(tfm.get("player_count", 0)), players)
		assert_eq(int(tfm.get("games_requested", 0)), expected_games)
		assert_eq(int(tfm.get("games_completed", 0)), expected_games)
		assert_eq((tfm.get("teams", {}) as Dictionary).size(), 0, "FFA has no team compositions")
		var faction_games := 0
		for faction_entry in (tfm.get("factions", {}) as Dictionary).values():
			faction_games += int((faction_entry as Dictionary).get("games", 0))
		assert_eq(faction_games, expected_games * players)
		var leader_games := 0
		for leader_entry in (tfm.get("leaders", {}) as Dictionary).values():
			var games := int((leader_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Leaders should be rotated across seats" % format_id)
			leader_games += games
		assert_eq(leader_games, expected_games * players)
		var doctrine_games := 0
		for doctrine_entry in (tfm.get("doctrines", {}) as Dictionary).values():
			var games := int((doctrine_entry as Dictionary).get("games", 0))
			assert_true(games > 0, "%s Doctrines should be rotated across seats" % format_id)
			doctrine_games += games
		assert_eq(doctrine_games, expected_games * players)
		assert_eq(int((tfm.get("first_player", {}) as Dictionary).get("games", 0)), expected_games)
		assert_eq((tfm.get("cards", {}) as Dictionary).size(), expected_cards)
		assert_true(int(tfm.get("total_turns", 0)) > 0)
