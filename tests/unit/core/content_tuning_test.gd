extends "res://tests/framework/test_case.gd"
## Deterministic assertions for the showcase/outlier balance tuning pass.

const ContentDBScript = preload("res://src/content/content_db.gd")


func _content() -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	return content


func _card(content: Dictionary, card_id: String) -> Dictionary:
	var card: Dictionary = content.get("cards_by_id", {}).get(card_id, {})
	assert_false(card.is_empty(), "%s should exist in content" % card_id)
	return card


func _effects(content: Dictionary, card_id: String, ability_index: int = 0) -> Array:
	var card := _card(content, card_id)
	var ability: Dictionary = (card.get("abilities", []) as Array)[ability_index]
	return ability.get("effects", [])


func _has_op(effects: Array, op: String) -> bool:
	for raw in effects:
		if raw is Dictionary and str((raw as Dictionary).get("op", "")) == op:
			return true
	return false


func _stats(content: Dictionary, card_id: String) -> Dictionary:
	var card := _card(content, card_id)
	var stats: Dictionary = card.get("stats", {}) if card.get("stats", null) is Dictionary else {}
	return stats


func test_military_starter_tuning_values() -> void:
	var content := _content()
	var counter_effects := _effects(content, "mil_card_05")
	assert_eq(str((counter_effects[0] as Dictionary).get("op", "")), "create_token")
	assert_eq(int((counter_effects[0] as Dictionary).get("count", 0)), 1, "Counterattack creates one Recruit token")
	assert_eq(str((counter_effects[1] as Dictionary).get("op", "")), "deal_damage_to_player")
	assert_eq(
		int((counter_effects[1] as Dictionary).get("amount", 0)), 1, "Counterattack drains 1 life from each opponent"
	)
	var counter_def := _card(content, "mil_card_05")
	assert_true(str(counter_def.get("rules_text", "")).contains("create a 1/1 Recruit token"))
	assert_true(str(counter_def.get("rules_text", "")).contains("Each opponent loses 1 life"))
	assert_eq(int(_stats(content, "mil_card_01").get("power", 0)), 1, "Vanguard Scout power 1")
	assert_eq(int(_stats(content, "mil_card_01").get("toughness", 0)), 1, "Vanguard Scout toughness 1")
	assert_eq(int(_stats(content, "mil_card_02").get("power", 0)), 1, "Formation Drummer power 1")
	assert_eq(int(_stats(content, "mil_card_02").get("toughness", 0)), 1, "Formation Drummer toughness 1")
	var vance: Dictionary = content.get("leaders_by_id", {}).get("mil_leader_1", {})
	assert_eq((vance.get("abilities", []) as Array).size(), 1, "Marshal Vance keeps only the activated ability")
	assert_false(str(vance.get("rules_text", "")).contains("Other friendly units"), "Vance team aura removed")
	var command: Dictionary = content.get("doctrines_by_id", {}).get("mil_doctrine_1", {})
	var command_effects: Array = (command.get("activated_ability", {}) as Dictionary).get("effects", [])
	var buff: Dictionary = command_effects[0]
	assert_eq(str(buff.get("op", "")), "modify_stats")
	assert_eq(int(buff.get("power", 0)), 1, "Combined Arms grants +1 power")
	assert_eq(int(buff.get("toughness", 0)), 0, "Combined Arms grants no toughness")
	var persistent_effects: Array = (command.get("persistent_effect", {}) as Dictionary).get("effects", [])
	assert_eq(str((persistent_effects[0] as Dictionary).get("op", "")), "create_token")


func test_commerce_outlier_tuning_values() -> void:
	var content := _content()
	assert_eq(int(_stats(content, "com_card_06").get("power", 0)), 2)
	assert_eq(int(_stats(content, "com_card_06").get("toughness", 0)), 2)
	assert_eq(int(_stats(content, "com_card_09").get("power", 0)), 3)
	assert_eq(int(_stats(content, "com_card_09").get("toughness", 0)), 3)
	var commission_keywords: Array = _card(content, "com_card_09").get("keywords", []) as Array
	assert_eq(str((commission_keywords[0] as Dictionary).get("id", "")), "brokerage")
	assert_eq(int((commission_keywords[0] as Dictionary).get("amount", 0)), 2)
	assert_false(_has_op(_effects(content, "com_card_08"), "draw_cards"), "Hostile Takeover no longer draws a card")
	var hostile_effects := _effects(content, "com_card_08")
	assert_eq(str((hostile_effects[0] as Dictionary).get("op", "")), "deal_damage")
	assert_eq(int((hostile_effects[0] as Dictionary).get("amount", 0)), 2, "Hostile Takeover deals 2 damage")
	assert_eq(
		str(((hostile_effects[0] as Dictionary).get("target", {}) as Dictionary).get("scope", "")),
		"opposing_unit",
		"Hostile Takeover targets an opposing unit"
	)
	assert_eq(str((hostile_effects[1] as Dictionary).get("op", "")), "add_debt")
	assert_eq(int((hostile_effects[1] as Dictionary).get("amount", 0)), 1)
	var buyout_effects := _effects(content, "com_card_10")
	assert_eq(str((buyout_effects[0] as Dictionary).get("op", "")), "deal_damage")
	assert_eq(int((buyout_effects[0] as Dictionary).get("amount", 0)), 2, "Leveraged Buyout deals 2 damage")
	assert_eq(
		str(((buyout_effects[0] as Dictionary).get("target", {}) as Dictionary).get("scope", "")),
		"opposing_unit",
		"Leveraged Buyout targets an opposing unit only"
	)
	assert_eq(str((buyout_effects[1] as Dictionary).get("op", "")), "add_debt")
	assert_eq(int((buyout_effects[1] as Dictionary).get("amount", 0)), 2, "Leveraged Buyout adds 2 Debt")
	assert_false(_has_op(buyout_effects, "draw_cards"), "Leveraged Buyout no longer draws a card")
	assert_false(_has_op(buyout_effects, "destroy_permanent"), "Leveraged Buyout no longer destroys")
	var ledger: Dictionary = content.get("doctrines_by_id", {}).get("com_doctrine_1", {})
	var ledger_effects: Array = (ledger.get("activated_ability", {}) as Dictionary).get("effects", [])
	assert_false(_has_op(ledger_effects, "extra_activation"), "Open Ledger no longer resets its once-per-turn flag")
	assert_false(_has_op(ledger_effects, "add_debt"), "Open Ledger activation no longer adds Debt")
	assert_true(str(ledger.get("rules_text", "")).contains("Pay 2 Commerce:"))
	assert_false(str(ledger.get("rules_text", "")).contains("additional time"))
	var venture: Dictionary = content.get("doctrines_by_id", {}).get("com_doctrine_2", {})
	var venture_persistent: Array = (venture.get("persistent_effect", {}) as Dictionary).get("effects", [])
	assert_eq(int((venture_persistent[0] as Dictionary).get("amount", 0)), 2, "Venture Capital starts with 2 life")
	var venture_effects: Array = (venture.get("activated_ability", {}) as Dictionary).get("effects", [])
	assert_false(_has_op(venture_effects, "return_to_hand"), "Venture Capital no longer bounces units")
	assert_true(_has_op(venture_effects, "deal_damage_to_player"))
	assert_eq(int((venture_effects[0] as Dictionary).get("amount", 0)), 2, "Hostile Acquisition drains 2 life")
	assert_eq(int((venture_effects[1] as Dictionary).get("amount", 0)), 1, "Hostile Acquisition adds 1 Debt")
	assert_true(str(venture.get("rules_text", "")).contains("Pay 2 Commerce:"))


func test_showcase_and_underworld_leader_tuning_values() -> void:
	var content := _content()
	var withdraw_effects := _effects(content, "mil_card_11")
	assert_true(_has_op(withdraw_effects, "draw_cards"), "Withdraw and Fire draws a card")
	assert_true(_has_op(withdraw_effects, "create_token"), "Withdraw and Fire creates a Recruit token")
	var writ_effects := _effects(content, "gov_card_11")
	var exile_effect: Dictionary = writ_effects[0]
	assert_eq(str(exile_effect.get("op", "")), "exile")
	assert_eq(
		str((exile_effect.get("target", {}) as Dictionary).get("scope", "")),
		"opposing_unit",
		"Writ of Exile targets an opposing unit only"
	)
	var return_effect: Dictionary = writ_effects[1]
	assert_eq(str(return_effect.get("op", "")), "return_from_exile")
	assert_true(
		bool((return_effect.get("target", {}) as Dictionary).get("optional", false)),
		"Writ of Exile optional each-return"
	)
	assert_true(_has_op(writ_effects, "gain_shield"), "Writ of Exile grants 1 Shield")
	var spymaster: Dictionary = content.get("leaders_by_id", {}).get("und_leader_1", {})
	assert_eq(int((spymaster.get("stats", {}) as Dictionary).get("power", 0)), 3)
	assert_eq(int((spymaster.get("stats", {}) as Dictionary).get("toughness", 0)), 4)


func test_rebalance_pass_tuning_values() -> void:
	var content := _content()
	# Military: Counterattack converts AoE damage to drain; Combined Arms grants power only;
	# Forward Command Post keeps Formation 1 so military mirrors do not stall.
	var counter_effects := _effects(content, "mil_card_05")
	assert_true(_has_op(counter_effects, "create_token"))
	assert_true(_has_op(counter_effects, "deal_damage_to_player"))
	assert_false(_has_op(counter_effects, "deal_damage"))
	var command: Dictionary = content.get("doctrines_by_id", {}).get("mil_doctrine_1", {})
	var command_effects: Array = (command.get("activated_ability", {}) as Dictionary).get("effects", [])
	assert_eq(int((command_effects[0] as Dictionary).get("power", 0)), 1)
	assert_eq(int((command_effects[0] as Dictionary).get("toughness", 0)), 0)
	assert_true(str(command.get("rules_text", "")).contains("+1 power"))
	var post_keywords: Array = _card(content, "mil_card_03").get("keywords", []) as Array
	assert_eq(str((post_keywords[0] as Dictionary).get("id", "")), "formation")
	assert_eq(int((post_keywords[0] as Dictionary).get("amount", 0)), 1)
	# Commerce: Fine Print buff, Investment Fund loses Brokerage, cheap removal is damage-based,
	# and Open Ledger's Audit the Books adds 1 drain.
	var fine_print := _effects(content, "com_card_04")
	assert_eq(str((fine_print[1] as Dictionary).get("op", "")), "deal_damage_to_player")
	assert_eq(int((fine_print[1] as Dictionary).get("amount", 0)), 3)
	assert_eq(str((fine_print[2] as Dictionary).get("op", "")), "gain_life")
	assert_eq(int((fine_print[2] as Dictionary).get("amount", 0)), 2)
	var investment_keywords: Array = _card(content, "com_card_07").get("keywords", []) as Array
	assert_eq(investment_keywords.size(), 1)
	assert_eq(str((investment_keywords[0] as Dictionary).get("id", "")), "tariff")
	assert_false(str(_card(content, "com_card_07").get("rules_text", "")).contains("Brokerage"))
	var mill_keywords: Array = _card(content, "com_card_03").get("keywords", []) as Array
	assert_eq(str((mill_keywords[0] as Dictionary).get("id", "")), "brokerage")
	assert_eq(int((mill_keywords[0] as Dictionary).get("amount", 0)), 1)
	var ledger: Dictionary = content.get("doctrines_by_id", {}).get("com_doctrine_1", {})
	var ledger_effects: Array = (ledger.get("activated_ability", {}) as Dictionary).get("effects", [])
	assert_eq(str((ledger_effects[1] as Dictionary).get("op", "")), "deal_damage_to_player")
	assert_eq(int((ledger_effects[1] as Dictionary).get("amount", 0)), 1)
	var ledger_cost: Dictionary = (ledger.get("activated_ability", {}) as Dictionary).get("cost", {})
	assert_eq(int(ledger_cost.get("generic", -1)), 0)
	assert_eq(int((ledger_cost.get("pips", {}) as Dictionary).get("commerce", 0)), 2)
	var hostile := _effects(content, "com_card_08")
	assert_eq(str((hostile[0] as Dictionary).get("op", "")), "deal_damage")
	assert_eq(int((hostile[0] as Dictionary).get("amount", 0)), 2)
	assert_eq(str((hostile[1] as Dictionary).get("op", "")), "add_debt")
	assert_eq(int((_card(content, "com_card_08").get("cost", {}) as Dictionary).get("generic", -1)), 0)
	var buyout := _effects(content, "com_card_10")
	assert_eq(str((buyout[0] as Dictionary).get("op", "")), "deal_damage")
	assert_eq(int((buyout[0] as Dictionary).get("amount", 0)), 2)
	assert_eq(str((buyout[1] as Dictionary).get("op", "")), "add_debt")
	assert_eq(int((buyout[1] as Dictionary).get("amount", 0)), 2)
	# Government: Civic Administration starts at 2 Shield and its 3-mana activation keeps 1 Shield,
	# draws a card, and drains 3.
	var civic: Dictionary = content.get("doctrines_by_id", {}).get("gov_doctrine_1", {})
	var civic_persistent: Array = (civic.get("persistent_effect", {}) as Dictionary).get("effects", [])
	assert_eq(str((civic_persistent[0] as Dictionary).get("op", "")), "gain_shield")
	assert_eq(int((civic_persistent[0] as Dictionary).get("amount", 0)), 2, "Civic Administration starts with 2 Shield")
	var civic_activation: Dictionary = civic.get("activated_ability", {})
	var civic_cost: Dictionary = civic_activation.get("cost", {})
	assert_eq(int(civic_cost.get("generic", -1)), 1, "Civic Administration activation needs 1 generic")
	assert_eq(
		int((civic_cost.get("pips", {}) as Dictionary).get("government", 0)),
		2,
		"Civic Administration activation needs 2 Government"
	)
	var civic_effects: Array = civic_activation.get("effects", [])
	assert_eq(str((civic_effects[0] as Dictionary).get("op", "")), "gain_shield")
	assert_eq(int((civic_effects[0] as Dictionary).get("amount", 0)), 1)
	assert_eq(str((civic_effects[1] as Dictionary).get("op", "")), "draw_cards")
	assert_eq(str((civic_effects[2] as Dictionary).get("op", "")), "deal_damage_to_player")
	assert_eq(int((civic_effects[2] as Dictionary).get("amount", 0)), 3)
	assert_true(str(civic.get("rules_text", "")).contains("Start with 2 Shield"))
	assert_true(str(civic.get("rules_text", "")).contains("Pay 1 generic and 2 Government"))
	# Industry: Mass Production's chosen-unit bonus is +1/+1 instead of +2/+2.
	var mass_production: Dictionary = _card(content, "ind_card_10")
	var mass_effects := _effects(content, "ind_card_10")
	var chosen_buff: Dictionary = mass_effects[1]
	assert_eq(str(chosen_buff.get("op", "")), "modify_stats")
	assert_eq(int(chosen_buff.get("power", 0)), 1, "Mass Production chosen bonus +1 power")
	assert_eq(int(chosen_buff.get("toughness", 0)), 1, "Mass Production chosen bonus +1 toughness")
	assert_true(str(mass_production.get("rules_text", "")).contains("additional +1/+1"))
	# Underworld: Spymaster drains instead of self-damage; Black Market costs 1 life;
	# Crime Lord keeps 3/3 stats.
	var spymaster: Dictionary = content.get("leaders_by_id", {}).get("und_leader_1", {})
	var whisper: Dictionary = (spymaster.get("abilities", []) as Array)[0]
	var whisper_effects: Array = whisper.get("effects", [])
	assert_eq(str((whisper_effects[0] as Dictionary).get("op", "")), "draw_cards")
	assert_eq(str((whisper_effects[1] as Dictionary).get("op", "")), "deal_damage_to_player")
	assert_eq(int((whisper_effects[1] as Dictionary).get("amount", 0)), 1)
	assert_false(_has_op(whisper_effects, "lose_life"))
	assert_true(str(spymaster.get("rules_text", "")).contains("each opponent loses 1 life"))
	var black_market: Dictionary = content.get("doctrines_by_id", {}).get("und_doctrine_1", {})
	var black_market_effects: Array = (
		(black_market.get("activated_ability", {}) as Dictionary).get("effects", []) as Array
	)
	var lose_effect: Dictionary = black_market_effects[2]
	assert_eq(str(lose_effect.get("op", "")), "lose_life")
	assert_eq(int(lose_effect.get("amount", 0)), 1, "Black Market loses 1 life")
	assert_true(str(black_market.get("rules_text", "")).contains("then lose 1 life"))
	var crime_lord: Dictionary = content.get("leaders_by_id", {}).get("und_leader_2", {})
	assert_eq(int((crime_lord.get("stats", {}) as Dictionary).get("power", 0)), 3)
	assert_eq(int((crime_lord.get("stats", {}) as Dictionary).get("toughness", 0)), 3, "Crime Lord is 3/3")
