extends "res://tests/framework/test_case.gd"

const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiTheme = preload("res://src/ui/theme.gd")


func test_kind_display_and_display_name_fallbacks() -> void:
	assert_eq(UiCardPresentation.kind_display("unit"), "UNIT")
	assert_eq(UiCardPresentation.kind_display("leader"), "LEADER")
	assert_eq(UiCardPresentation.kind_display("infrastructure"), "INFRASTRUCTURE")
	assert_eq(UiCardPresentation.kind_display("directive"), "DIRECTIVE")
	assert_eq(UiCardPresentation.kind_display("operation"), "OPERATION")
	assert_eq(UiCardPresentation.kind_display("doctrine"), "DOCTRINE")
	assert_eq(UiCardPresentation.kind_display("token"), "TOKEN")
	assert_eq(UiCardPresentation.kind_display(""), "CARD")
	assert_eq(UiCardPresentation.kind_display("artifact"), "ARTIFACT")
	assert_eq(UiCardPresentation.display_name({"name": "Forge Unit"}, {"name": "Def Name"}), "Forge Unit")
	assert_eq(UiCardPresentation.display_name({"name": "  "}, {"name": "Def Name"}), "Def Name")
	assert_eq(UiCardPresentation.display_name({"card_id": "ind_card_01"}, {}), "ind_card_01")
	assert_eq(UiCardPresentation.display_name({"instance_id": 17}, {}), "#17")


func test_rules_text_prefers_definition_then_card_then_ability_names() -> void:
	var def := {
		"rules_text": "Definition rules.",
		"abilities": [{"name": "Ignored Ability"}],
	}
	assert_eq(UiCardPresentation.rules_text({"rules_text": "Card rules.", "abilities": []}, def), "Definition rules.")
	assert_eq(UiCardPresentation.rules_text({"rules_text": "Card rules."}, {"rules_text": ""}), "Card rules.")
	var ability_def := {
		"rules_text": "",
		"abilities": [{"name": "Retaliate"}, {"name": "Field Ready"}, {"name": "Retaliate"}],
	}
	assert_eq(UiCardPresentation.rules_text({}, ability_def), "Retaliate · Field Ready")
	var card_abilities := {"abilities": [{"name": "Mobilize"}, {"name": "Strike"}]}
	assert_eq(UiCardPresentation.rules_text(card_abilities, {}), "Mobilize · Strike")
	assert_eq(UiCardPresentation.rules_text({"kind": "unit"}, {}), "")


func test_type_line_for_cards_leaders_and_doctrines() -> void:
	assert_eq(UiCardPresentation.type_line({"kind": "unit", "factions": ["industry"]}), "UNIT · Industry")
	assert_eq(
		UiCardPresentation.type_line({"kind": "unit", "factions": ["industry", "military"]}),
		"UNIT · Industry / Military"
	)
	assert_eq(
		UiCardPresentation.type_line({"kind": "leader", "factions": []}, {"faction": "military"}), "LEADER · Military"
	)
	assert_eq(UiCardPresentation.type_line({"kind": "directive"}), "DIRECTIVE")
	assert_eq(UiCardPresentation.type_line({"kind": "doctrine", "factions": ["commerce"]}), "DOCTRINE · Commerce")


func test_cost_parts_orders_pips_and_handles_unknown_factions() -> void:
	var parts := UiCardPresentation.cost_parts({"generic": 2, "pips": {"military": 2, "industry": 1, "arcane": 1}})
	assert_eq(int(parts.get("generic", -1)), 2)
	assert_eq(parts.get("pips", []), ["industry", "military", "military", "arcane"])
	assert_eq(UiCardPresentation.cost_parts({"pips": {"industry": 0}}).get("pips", [1]), [])
	assert_eq(int(UiCardPresentation.cost_parts({"pips": {"industry": 1}}).get("generic", -1)), 0)
	assert_eq(int(UiCardPresentation.cost_parts("nope").get("generic", -1)), 0)
	assert_eq(UiCardPresentation.cost_parts(null).get("pips", [1]), [])


func test_cost_parts_and_cost_text_handle_multi_pip_and_multicolor_costs() -> void:
	var multi := UiCardPresentation.cost_parts({"generic": 1, "pips": {"industry": 2}})
	assert_eq(int(multi.get("generic", -1)), 1)
	assert_eq(multi.get("pips", []), ["industry", "industry"])
	assert_eq(UiPresenter.friendly_cost({"generic": 1, "pips": {"industry": 2}}), "1 generic + 2 Industry")
	assert_eq(UiPresenter.friendly_cost({"generic": 0, "pips": {"industry": 2}}), "2 Industry")
	assert_eq(UiPresenter.cost_summary({"generic": 1, "pips": {"industry": 2}}), "G1,IND2")
	var dual := UiCardPresentation.cost_parts({"generic": 0, "pips": {"industry": 1, "commerce": 1}})
	assert_eq(dual.get("pips", []), ["industry", "commerce"])
	assert_eq(
		UiPresenter.friendly_cost({"generic": 1, "pips": {"industry": 1, "commerce": 2}}),
		"1 generic + 2 Commerce + 1 Industry"
	)
	assert_eq(UiCardPresentation.cost_parts({"pips": {"industry": 8}}).get("pips", []).size(), 8)
	assert_eq(UiCardPresentation.cost_parts({"pips": {"industry": 99}}).get("pips", []).size(), 8)


func test_unit_like_and_power_toughness_colors() -> void:
	assert_true(UiCardPresentation.is_unit_like({"kind": "unit"}))
	assert_true(UiCardPresentation.is_unit_like({"kind": "leader"}))
	assert_true(UiCardPresentation.is_unit_like({"kind": "token"}))
	assert_false(UiCardPresentation.is_unit_like({"kind": "infrastructure"}))
	assert_false(UiCardPresentation.is_unit_like({"kind": "directive"}))
	assert_false(UiCardPresentation.is_unit_like({"kind": "operation"}))
	var fresh := {
		"kind": "unit",
		"power": 2,
		"toughness": 2,
		"base_power": 2,
		"base_toughness": 2,
		"damage": 0,
	}
	var stats := UiCardPresentation.power_toughness(fresh)
	assert_eq(str(stats.get("text", "")), "2/2")
	assert_false(bool(stats.get("damaged", true)))
	assert_false(bool(stats.get("lethal", true)))
	assert_eq(UiCardPresentation.pt_color(fresh), UiTheme.TEXT)
	var damaged := fresh.duplicate(true)
	damaged["damage"] = 1
	var damaged_stats := UiCardPresentation.power_toughness(damaged)
	assert_true(bool(damaged_stats.get("damaged", false)))
	assert_false(bool(damaged_stats.get("lethal", true)))
	assert_eq(str(damaged_stats.get("text", "")), "2/1", "damage should reduce displayed toughness")
	assert_eq(int(damaged_stats.get("remaining_toughness", 0)), 1)
	assert_eq(str(damaged_stats.get("printed_text", "")), "2/2")
	assert_eq(UiCardPresentation.pt_color(damaged), Color(1.0, 0.62, 0.4, 1))
	var lethal := fresh.duplicate(true)
	lethal["damage"] = 2
	assert_true(bool(UiCardPresentation.power_toughness(lethal).get("lethal", false)))
	assert_eq(str(UiCardPresentation.power_toughness(lethal).get("text", "")), "2/0")
	assert_eq(UiCardPresentation.pt_color(lethal), Color(1.0, 0.35, 0.32, 1))
	var buffed := fresh.duplicate(true)
	buffed["power"] = 3
	buffed["toughness"] = 3
	assert_eq(UiCardPresentation.pt_color(buffed), UiTheme.GREEN)
	var debuffed := fresh.duplicate(true)
	debuffed["base_power"] = 3
	debuffed["base_toughness"] = 3
	assert_eq(UiCardPresentation.pt_color(debuffed), UiTheme.AMBER)
	assert_eq(UiCardPresentation.pt_color({"kind": "directive"}), UiTheme.TEXT)
	var zero_toughness := {"kind": "unit", "power": 0, "toughness": 0, "damage": 0}
	assert_false(bool(UiCardPresentation.power_toughness(zero_toughness).get("lethal", true)))


func test_card_palette_uses_primary_or_definition_faction() -> void:
	var palette := UiCardPresentation.card_palette({"kind": "unit", "factions": ["military"]})
	assert_eq(str(palette.get("faction", "")), "military")
	assert_eq(palette.get("accent", Color.BLACK), UiPresenter.faction_color("military"))
	var from_def := UiCardPresentation.card_palette({"kind": "leader"}, {"faction": "commerce"})
	assert_eq(str(from_def.get("faction", "")), "commerce")
	assert_eq(from_def.get("accent", Color.BLACK), UiPresenter.faction_color("commerce"))
	var unknown := UiCardPresentation.card_palette({"kind": "unit", "factions": ["unknown"]})
	assert_eq(unknown.get("accent", Color.BLACK), UiPresenter.faction_color("unknown"))
	assert_true(unknown.has("frame"))
	assert_true(unknown.has("body"))


func test_status_badges_cover_ready_committed_sick_damage_combat() -> void:
	assert_eq(UiCardPresentation.status_badges({"kind": "unit"}), [])
	var ready := UiCardPresentation.status_badges({"kind": "unit", "ready": true})
	assert_eq(ready.size(), 1)
	assert_eq(str(ready[0].get("text", "")), "READY")
	assert_eq(str(ready[0].get("kind", "")), "ready")
	var committed := UiCardPresentation.status_badges({"kind": "unit", "ready": true, "committed": true})
	assert_eq(committed.size(), 1)
	assert_eq(str(committed[0].get("text", "")), "COMMITTED")
	var combined := UiCardPresentation.status_badges(
		{"kind": "unit", "committed": true, "summoning_sick": true, "damage": 2}, {"attack_target": 1, "blocking": true}
	)
	var kinds: Array = []
	for badge in combined:
		kinds.append(str(badge.get("kind", "")))
	assert_eq(kinds, ["committed", "summoning_sick", "damage", "attacking", "blocking"])
	assert_eq(str(combined[1].get("text", "")), "SUMMONING SICK")
	assert_eq(str(combined[2].get("text", "")), "DMG 2")
	assert_eq(str(combined[3].get("text", "")), "ATTACKING P1")
	assert_eq(str(combined[4].get("text", "")), "BLOCKING")
	var pinned := UiCardPresentation.status_badges({"kind": "unit", "ready": true, "pinned": true})
	assert_eq(pinned.size(), 2)
	assert_eq(str(pinned[1].get("text", "")), "PINNED")
	assert_eq(str(pinned[1].get("kind", "")), "pinned")
	var doctrine_ready := UiCardPresentation.status_badges({"kind": "doctrine"})
	assert_eq(str(doctrine_ready[0].get("text", "")), "READY")
	var doctrine_used := UiCardPresentation.status_badges({"kind": "doctrine"}, {"used": true})
	assert_eq(str(doctrine_used[0].get("text", "")), "USED")
	var passive_doctrine := {
		"kind": "doctrine",
		"abilities": [{"kind": "triggered", "name": "Passive Ping", "trigger": "turn_started"}],
	}
	var passive_badges := UiCardPresentation.status_badges(passive_doctrine)
	assert_eq(passive_badges.size(), 1)
	assert_eq(str(passive_badges[0].get("text", "")), "PASSIVE")
	assert_eq(str(passive_badges[0].get("kind", "")), "passive")
	var active_doctrine := {
		"kind": "doctrine",
		"abilities":
		[
			{"kind": "triggered", "name": "Passive Ping", "trigger": "turn_started"},
			{"kind": "activated", "name": "Active", "timing": "development"},
		],
	}
	assert_eq(str(UiCardPresentation.status_badges(active_doctrine)[0].get("text", "")), "READY")
	assert_eq(
		str(UiCardPresentation.status_badges(active_doctrine, {"used": true})[0].get("text", "")),
		"USED",
	)


func test_doctrine_card_and_summary_line() -> void:
	var synthetic := UiCardPresentation.doctrine_card(
		{"id": "ind_doctrine_1", "name": "Assembly Line", "rules_text": "Draw a card.", "faction": "industry"}
	)
	assert_eq(int(synthetic.get("instance_id", 0)), -1)
	assert_eq(str(synthetic.get("kind", "")), "doctrine")
	assert_eq(str(synthetic.get("name", "")), "Assembly Line")
	assert_eq(synthetic.get("factions", []), ["industry"])
	assert_eq(str(synthetic.get("rules_text", "")), "Draw a card.")
	assert_eq(str(synthetic.get("zone", "")), "doctrine")
	var passive_def := {
		"id": "gov_d_test",
		"name": "Test Policy",
		"faction": "government",
		"rules_text": "Passive.",
		"abilities": [{"kind": "triggered", "name": "Ping", "trigger": "turn_started"}],
	}
	var passive_card := UiCardPresentation.doctrine_card(passive_def)
	assert_eq(bool(passive_card.get("has_activated_ability", true)), false)
	assert_eq((passive_card.get("abilities", []) as Array).size(), 1)
	var explicit := UiCardPresentation.doctrine_card({}, "military")
	assert_eq(explicit.get("factions", []), ["military"])
	assert_eq(str(UiCardPresentation.summary_line({"kind": "directive"})), "DIRECTIVE")
	var unit_summary := (
		UiCardPresentation
		. summary_line(
			{
				"kind": "unit",
				"name": "Forge Unit",
				"factions": ["industry"],
				"power": 2,
				"toughness": 2,
				"cost": {"generic": 1, "pips": {"industry": 1}},
			}
		)
	)
	assert_true(unit_summary.contains("UNIT · Industry"))
	assert_true(unit_summary.contains("P/T 2/2"))
	assert_true(unit_summary.contains("Cost G1,IND1"))


func test_card_type_colors_subtitles_and_keyword_labels() -> void:
	var colors := {}
	for kind in ["unit", "leader", "infrastructure", "directive", "operation", "doctrine"]:
		var color := UiCardPresentation.kind_color(kind)
		colors[color.to_html()] = kind
	assert_eq(colors.size(), 6, "each card type should have a distinct ribbon color")
	assert_eq(UiCardPresentation.kind_subtitle("directive"), "ONE-SHOT")
	assert_eq(UiCardPresentation.kind_subtitle("operation"), "TRAP")
	assert_eq(UiCardPresentation.kind_subtitle("infrastructure"), "STRUCTURE")
	assert_eq(UiCardPresentation.kind_subtitle("doctrine"), "PERSISTENT")
	assert_eq(UiCardPresentation.kind_subtitle("unit"), "")
	var labels := (
		UiCardPresentation
		. keyword_labels(
			{
				"keywords":
				[
					{"id": "muster", "params": {"n": 1}},
					{"id": "assess", "params": {"n": 2}},
					{"id": "custom", "amount": 1},
				]
			}
		)
	)
	assert_eq(labels, ["Muster 1", "Assess 2", "Custom 1"])
	assert_eq(UiCardPresentation.keyword_labels({}), [])
	assert_eq(UiCardPresentation.keyword_labels({"keywords": "not-an-array"}), [])
	assert_eq(UiCardPresentation.first_ability_name({}, {"abilities": [{"name": "Vanguard Lead"}]}), "Vanguard Lead")
	assert_eq(UiCardPresentation.first_ability_name({"abilities": [{"name": "Sentry Guns"}]}, {}), "Sentry Guns")
	assert_eq(UiCardPresentation.first_ability_name({}, {}), "")
