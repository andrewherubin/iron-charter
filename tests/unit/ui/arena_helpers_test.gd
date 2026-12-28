extends "res://tests/framework/test_case.gd"

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiPileStack = preload("res://src/ui/pile_stack.gd")
const UiMotion = preload("res://src/ui/ui_motion.gd")
const UiArenaView = preload("res://src/ui/arena_view.gd")
const UiChoiceModals = preload("res://src/ui/choice_modals.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func test_phase_step_states_mark_done_active_and_upcoming() -> void:
	var states := UiPresenter.phase_step_states(3)
	assert_eq(states.size(), 6)
	var names: Array = []
	var step_states: Array = []
	for step in states:
		names.append(str(step.get("name", "")))
		step_states.append(str(step.get("state", "")))
	assert_eq(names, ["Start", "Draw", "Development", "Combat", "Post-Combat", "End"])
	assert_eq(step_states, ["done", "done", "active", "upcoming", "upcoming", "upcoming"])
	var setup_states := UiPresenter.phase_step_states(0)
	for step in setup_states:
		assert_eq(str(step.get("state", "")), "upcoming")
	var game_over_states := UiPresenter.phase_step_states(7)
	for step in game_over_states:
		assert_eq(str(step.get("state", "")), "done")
	var start_states := UiPresenter.phase_step_states(1)
	assert_eq(str(start_states[0].get("state", "")), "active")
	assert_eq(str(start_states[1].get("state", "")), "upcoming")
	var post_combat_states := UiPresenter.phase_step_states(5)
	assert_eq(str(post_combat_states[4].get("state", "")), "active")
	assert_eq(str(post_combat_states[3].get("state", "")), "done")
	assert_eq(str(post_combat_states[5].get("state", "")), "upcoming")
	assert_eq(UiPresenter.phase_name(5), "POST-COMBAT DEVELOPMENT")
	assert_eq(UiPresenter.phase_name(6), "END")
	assert_true(UiPresenter.phase_hint(5).contains("Post-Combat Development"))


func test_category_titles_cover_all_action_categories() -> void:
	assert_eq(UiPresenter.category_title("combat"), "Combat")
	assert_eq(UiPresenter.category_title("play"), "Play Cards")
	assert_eq(UiPresenter.category_title("ability"), "Abilities")
	assert_eq(UiPresenter.category_title("process"), "Process")
	assert_eq(UiPresenter.category_title("doctrine"), "Doctrine")
	assert_eq(UiPresenter.category_title("operation"), "Operations")
	assert_eq(UiPresenter.category_title("trigger"), "Triggers")
	assert_eq(UiPresenter.category_title("start"), "Match")
	assert_eq(UiPresenter.category_title("end"), "Turn")
	assert_eq(UiPresenter.category_title("other"), "Other")
	assert_eq(UiPresenter.category_title("mystery"), "Mystery")


func test_combat_summaries_for_staged_and_pending_combat() -> void:
	var cards := {
		"1": {"instance_id": 1, "name": "Forge Unit"},
		"2": {"instance_id": 2, "name": "Guard"},
		"20": {"instance_id": 20, "name": "Enemy Unit"},
	}
	assert_eq(CombatUI.attack_summary({}, cards), "")
	assert_eq(CombatUI.attack_summary({"2": 1, "1": 1}, cards), "Attackers: Forge Unit → P1, Guard → P1")
	assert_eq(CombatUI.block_summary({}, cards), "")
	assert_eq(CombatUI.block_summary({"20": 1}, cards), "Blocks: Enemy Unit blocks Forge Unit")
	var view := {
		"active_seat": 1,
		"pending_decision":
		{
			"type": "combat",
			"step": "blocks",
			"attacker_seat": 1,
			"declarations": [{"instance_id": 20, "target_seat": 0}],
			"blockers": [],
			"pending_defenders": [0],
		},
		"players":
		[
			{"seat": 0, "name": "You", "zones": {"battlefield": {"cards": []}}},
			{
				"seat": 1,
				"name": "AI",
				"zones":
				{
					"battlefield":
					{
						"cards":
						[
							{
								"instance_id": 20,
								"name": "Enemy Unit",
								"kind": "unit",
								"factions": ["military"],
								"zone": "battlefield",
							},
						]
					}
				},
			},
		],
	}
	var pending_text := CombatUI.combat_summary(view, cards, 0, {}, {})
	assert_true(pending_text.contains("Combat step: blocks"))
	assert_true(pending_text.contains("Enemy Unit -> P0"))
	assert_true(pending_text.contains("unblocked"))
	assert_true(pending_text.contains("Defenders to act: P0"))
	var empty_view := {"pending_decision": {}}
	assert_eq(CombatUI.combat_summary(empty_view, cards, 0, {}, {}), "")
	assert_eq(CombatUI.combat_summary(empty_view, cards, 0, {"1": 1}, {}), "Staged — Attackers: Forge Unit → P1")
	assert_eq(CombatUI.combat_summary(empty_view, cards, 0, {}, {"2": 1}), "Staged — Blocks: Guard blocks Forge Unit")


func test_parse_seed_validation_errors() -> void:
	assert_eq(UiSetupView.parse_seed("1"), {"ok": true, "seed": 1, "error": ""})
	assert_eq(UiSetupView.parse_seed("  42 "), {"ok": true, "seed": 42, "error": ""})
	assert_eq(UiSetupView.parse_seed("0"), {"ok": true, "seed": 0, "error": ""})
	assert_eq(UiSetupView.parse_seed("2147483647"), {"ok": true, "seed": 2147483647, "error": ""})
	var empty := UiSetupView.parse_seed("  ")
	assert_false(bool(empty.get("ok", true)))
	assert_true(str(empty.get("error", "")).contains("Enter a seed"))
	var alpha := UiSetupView.parse_seed("12abc")
	assert_false(bool(alpha.get("ok", true)))
	assert_true(str(alpha.get("error", "")).contains("whole number"))
	var negative := UiSetupView.parse_seed("-5")
	assert_false(bool(negative.get("ok", true)))
	assert_true(str(negative.get("error", "")).contains("between 0 and 2147483647"))
	var too_big := UiSetupView.parse_seed("2147483648")
	assert_false(bool(too_big.get("ok", true)))
	assert_true(str(too_big.get("error", "")).contains("between 0 and 2147483647"))


func test_leader_and_doctrine_previews_include_stats_rules_and_flavor() -> void:
	assert_eq(UiSetupView.leader_preview({}), "")
	assert_eq(UiSetupView.doctrine_preview({}), "")
	var leader := {
		"stats": {"power": 2, "toughness": 3},
		"cost": {"generic": 2, "pips": {"industry": 1}},
		"rules_text": "Other friendly units get +1 power.",
		"flavor_text": "The line moves.",
		"abilities": [{"name": "Oversee"}],
	}
	var leader_text := UiSetupView.leader_preview(leader)
	assert_true(leader_text.contains("P/T 2/3"))
	assert_true(leader_text.contains("Cost: 2 generic + 1 Industry"))
	assert_true(leader_text.contains("Other friendly units get +1 power."))
	assert_true(leader_text.contains("The line moves."))
	var float_stats_leader := {
		"stats": {"power": 2.0, "toughness": 3.0},
		"cost": {"generic": 2.0, "pips": {"industry": 1.0}},
		"rules_text": "Float stats.",
	}
	var float_text := UiSetupView.leader_preview(float_stats_leader)
	assert_true(float_text.contains("P/T 2/3"), "JSON floats must render as whole stats: %s" % float_text)
	assert_false(float_text.contains("2.0/3.0"))
	assert_true(float_text.contains("Cost: 2 generic + 1 Industry"))
	var ability_only := UiSetupView.leader_preview({"rules_text": "", "abilities": [{"name": "Oversee"}]})
	assert_eq(ability_only, "Oversee")
	assert_eq(UiSetupView.leader_preview({"rules_text": "Bare"}), "Bare")
	var doctrine := {
		"rules_text": "Start with 1 additional Industry capacity.",
		"persistent_effect": {"description": "Gain 1 Industry capacity."},
		"activated_ability": {"name": "Run the Line"},
		"flavor_text": "Output is a habit.",
	}
	var doctrine_text := UiSetupView.doctrine_preview(doctrine)
	assert_true(doctrine_text.contains("Start with 1 additional Industry capacity."))
	assert_true(doctrine_text.contains("Passive: Gain 1 Industry capacity."))
	assert_true(doctrine_text.contains("Activate: Run the Line"))
	assert_true(doctrine_text.contains("Output is a habit."))
	var rules_only := UiSetupView.doctrine_preview(
		{"rules_text": "Draw.", "persistent_effect": {}, "activated_ability": {}}
	)
	assert_eq(rules_only, "Draw.")
	var v2_passive := (
		UiSetupView
		. doctrine_preview(
			{
				"rules_text": "Passive policy.",
				"abilities":
				[
					{"kind": "triggered", "name": "Passive Trigger", "trigger": "turn_started"},
					{"kind": "activated", "name": "Optional Active", "timing": "development"},
				],
			}
		)
	)
	assert_true(v2_passive.contains("Passive policy."))
	assert_true(v2_passive.contains("Passive: Passive Trigger"))
	assert_true(v2_passive.contains("Activate: Optional Active"))
	var v2_passive_only := (
		UiSetupView
		. doctrine_preview(
			{
				"rules_text": "Only passive.",
				"abilities": [{"kind": "static", "name": "Always On"}],
			}
		)
	)
	assert_true(v2_passive_only.contains("Passive: Always On"))
	assert_false(v2_passive_only.contains("Activate:"))


func test_deciding_seat_helpers_for_pending_and_view() -> void:
	assert_eq(UiActionView.deciding_seat_for_pending({}, 2), 2)
	assert_eq(UiActionView.deciding_seat_for_pending({"type": "operation_trigger", "seat": 0}, 1), 0)
	assert_eq(UiActionView.deciding_seat_for_pending({"type": "ability_trigger", "seat": 1}, 0), 1)
	assert_eq(
		UiActionView.deciding_seat_for_pending(
			{"type": "combat", "step": "blocks", "attacker_seat": 0, "pending_defenders": [1]}, 0
		),
		1
	)
	assert_eq(
		UiActionView.deciding_seat_for_pending(
			{"type": "combat", "step": "resolve", "attacker_seat": 0, "pending_defenders": []}, 1
		),
		0
	)
	assert_eq(UiActionView.deciding_seat_for_view({}), -1)
	assert_eq(UiActionView.deciding_seat_for_view({"active_seat": 1, "pending_decision": {}}), 1)
	assert_eq(
		UiActionView.deciding_seat_for_view(
			{"active_seat": 1, "pending_decision": {"type": "operation_trigger", "seat": 0}}
		),
		0
	)


func test_blocker_order_and_payment_allocation_helpers() -> void:
	var pending := {
		"type": "combat",
		"step": "resolve",
		"attacker_seat": 0,
		"declarations":
		[
			{"instance_id": 11, "target_seat": 1},
			{"instance_id": 12, "target_seat": 1},
		],
		"blockers":
		[
			{"blocker_instance_id": 21, "attacker_instance_id": 11},
			{"blocker_instance_id": 22, "attacker_instance_id": 11},
			{"blocker_instance_id": 23, "attacker_instance_id": 12},
		],
		"pending_defenders": [],
	}
	var cards := {
		"11": {"name": "Raider"},
		"12": {"name": "Guard"},
		"21": {"name": "Blocker A"},
		"22": {"name": "Blocker B"},
		"23": {"name": "Blocker C"},
	}
	var blocked := CombatUI.blocked_attackers(pending, cards)
	assert_eq(blocked.size(), 2)
	assert_eq(blocked[0].get("attacker_name", ""), "Raider")
	assert_eq(blocked[0].get("blocker_ids", []), [21, 22])
	assert_eq(blocked[1].get("blocker_ids", []), [23])
	assert_true(CombatUI.blocker_order_required(pending))
	assert_eq(CombatUI.default_attacker_orders(pending), {"11": [21, 22]})
	assert_eq(
		CombatUI.resolve_combat_action(0, {"11": [22, 21]}),
		{"actor": 0, "type": "resolve_combat", "payload": {"attacker_orders": {"11": [22, 21]}}}
	)
	assert_eq(CombatUI.resolve_combat_action(0), {"actor": 0, "type": "resolve_combat", "payload": {}})
	var view := {"game_over": false, "pending_decision": pending}
	var status := CombatUI.combat_status(view, cards, 0, {})
	assert_true(str(status.get("text", "")).contains("order blockers"))
	var single_block := pending.duplicate(true)
	single_block["blockers"] = [{"blocker_instance_id": 21, "attacker_instance_id": 11}]
	assert_false(CombatUI.blocker_order_required(single_block))
	assert_eq(UiCopy.friendly_payment({"industry": 2}), "2 Industry")
	assert_eq(UiCopy.friendly_payment({"industry": 1, "military": 1}), "1 Industry + 1 Military")
	assert_eq(UiCopy.friendly_payment({"industry": 1, "generic": 1}), "1 Industry + 1 Generic")
	assert_eq(UiCopy.friendly_payment({}), "Free")
	assert_eq(UiPresenter.faction_color("generic"), Color(0.78, 0.74, 0.64, 1), "generic has a neutral chip color")
	var plan := {"generic": 2, "spare": {"industry": 1, "military": 2}}
	assert_eq(UiChoiceModals.extra_total({"industry": 1}), 1)
	assert_eq(UiChoiceModals.extra_total({}), 0)
	assert_eq(UiChoiceModals.adjusted_extra(plan, {"industry": 1}, "military", 1), {"industry": 1, "military": 1})
	assert_eq(
		UiChoiceModals.adjusted_extra(plan, {"industry": 1}, "industry", 1),
		{"industry": 1},
		"allocation clamps at spare resource count"
	)
	assert_eq(
		UiChoiceModals.adjusted_extra(plan, {"military": 2}, "military", 1),
		{"military": 2},
		"allocation clamps at generic total"
	)
	assert_eq(UiChoiceModals.adjusted_extra(plan, {"industry": 1}, "industry", -1), {})
	assert_eq(UiChoiceModals.adjusted_extra(plan, {}, "military", -1), {})
	assert_eq(UiChoiceModals.current_payment({"industry": 1}, {"military": 1}), {"industry": 1, "military": 1})
	assert_eq(UiChoiceModals.current_payment({"industry": 1}, {"industry": 1}), {"industry": 2})


func test_choice_router_detects_blocker_order_and_payment_prompts() -> void:
	var pending := {
		"type": "combat",
		"step": "resolve",
		"attacker_seat": 0,
		"declarations": [{"instance_id": 11, "target_seat": 1}, {"instance_id": 12, "target_seat": 1}],
		"blockers":
		[
			{"blocker_instance_id": 21, "attacker_instance_id": 11},
			{"blocker_instance_id": 22, "attacker_instance_id": 11},
		],
		"pending_defenders": [],
	}
	var plain_resolve := CombatUI.resolve_combat_action(0)
	assert_eq(UiChoiceModals.choice_kind(null, 0, plain_resolve, pending), "combat_order")
	assert_eq(
		UiChoiceModals.choice_kind(null, 0, CombatUI.resolve_combat_action(0, {"11": [22, 21]}), pending),
		"",
		"explicit attacker order needs no prompt"
	)
	var blocks_step := pending.duplicate(true)
	blocks_step["step"] = "blocks"
	assert_eq(UiChoiceModals.choice_kind(null, 0, plain_resolve, blocks_step), "")
	var single_block := pending.duplicate(true)
	single_block["blockers"] = [{"blocker_instance_id": 21, "attacker_instance_id": 11}]
	assert_eq(UiChoiceModals.choice_kind(null, 0, plain_resolve, single_block), "")
	assert_eq(UiChoiceModals.choice_kind(null, 0, {"type": "end_phase", "payload": {}}, pending), "")
	var engine = _payment_engine()
	var deploy := {}
	for raw_action in LegalActionsScript.list_legal_actions(engine):
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "deploy_unit":
			deploy = raw_action
			break
	assert_false(deploy.is_empty(), "setup should offer a deploy_unit action")
	assert_eq(UiChoiceModals.choice_kind(engine, 0, deploy, {}), "payment")
	assert_eq(UiChoiceModals.choice_kind(engine, 0, {"type": "end_phase", "payload": {}}, {}), "")
	engine.state.get_player(0)["resources"]["military"] = {"capacity": 1, "available": 0}
	assert_eq(UiChoiceModals.choice_kind(engine, 0, deploy, {}), "", "only one legal generic payer needs no prompt")


func _payment_engine():
	var deck: Array = []
	var filler: Array = []
	for i in range(5):
		(
			deck
			. append(
				{
					"card_id": "route_unit_%d" % i,
					"name": "Route Unit %d" % i,
					"kind": "unit",
					"factions": ["industry"],
					"cost": {"generic": 1, "pips": {"industry": 1}},
				}
			)
		)
		(
			filler
			. append(
				{
					"card_id": "route_filler_%d" % i,
					"name": "Route Filler %d" % i,
					"kind": "unit",
					"factions": ["military"],
					"cost": {"generic": 0, "pips": {}},
				}
			)
		)
	var config := {
		"match_id": "choice_route",
		"seed": 3,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": deck},
			{"name": "P2", "primary_faction": "military", "deck_config": filler},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1: Dictionary = engine.state.get_player(0)
	p1["resources"]["industry"] = {"capacity": 2, "available": 2}
	p1["resources"]["military"] = {"capacity": 1, "available": 1}
	return engine


func test_ui_motion_plan_feedback_from_engine_events() -> void:
	var events := [
		{"type": "unit_deployed", "actor": 0, "payload": {"instance_id": 12}},
		{
			"type": "attackers_declared",
			"actor": 0,
			"payload": {"declarations": [{"instance_id": 12, "target_seat": 1}]},
		},
		{
			"type": "blockers_assigned",
			"actor": 1,
			"payload": {"assignments": [{"blocker_instance_id": 22, "attacker_instance_id": 12}]},
		},
		{
			"type": "damage_dealt",
			"actor": 0,
			"payload":
			{
				"source_instance_id": 12,
				"target_instance_id": 22,
				"amount": 3,
				"kind": "combat",
				"target_kind": "card",
			},
		},
		{
			"type": "damage_dealt",
			"actor": 0,
			"payload":
			{
				"attacker_instance_id": 12,
				"target_seat": 1,
				"amount": 2,
				"kind": "combat",
				"target_kind": "player",
				"life_before": 30,
			},
		},
		{"type": "unit_destroyed", "actor": 1, "payload": {"instance_id": 22}},
		{"type": "unit_processed", "actor": 0, "payload": {"instance_id": 11, "resource_faction": "industry"}},
		{"type": "directive_played", "actor": 0, "payload": {"instance_id": 13}},
		{"type": "operation_set", "actor": 0, "payload": {"instance_id": 14}},
		{"type": "card_drawn", "actor": 0, "payload": {"instance_id": 15}},
		{"type": "doctrine_activated", "actor": 0, "payload": {}},
		{"type": "ability_activated", "actor": 0, "payload": {"instance_id": 12, "ability_name": "Refine"}},
		{"type": "life_gained", "actor": 0, "payload": {"amount": 2}},
		{"type": "life_lost", "actor": 1, "payload": {"amount": 1}},
		{"type": "resource_capacity_gained", "actor": 0, "payload": {"faction": "industry", "amount": 1}},
		{"type": "phase_changed", "actor": 0, "payload": {"from_phase": 3, "to_phase": 4}},
		{"type": "unrelated_event", "actor": 0, "payload": {}},
	]
	var plan := UiMotion.plan_feedback(events, 0)
	assert_eq(plan.size(), 16)
	var kinds: Array = []
	for item in plan:
		kinds.append(str((item as Dictionary).get("kind", "")))
	assert_eq(kinds[0], "spawn")
	assert_eq(kinds[1], "attack")
	assert_eq(kinds[2], "block")
	assert_eq(kinds[3], "damage_unit")
	assert_eq(kinds[4], "damage_player")
	assert_eq(kinds[5], "destroyed")
	assert_eq(kinds[6], "processed")
	assert_eq(kinds[7], "move")
	assert_eq(kinds[8], "move")
	assert_eq(kinds[9], "draw")
	assert_eq(kinds[10], "doctrine")
	assert_eq(kinds[11], "ability")
	assert_eq(kinds[12], "life")
	assert_eq(kinds[13], "life")
	assert_eq(kinds[14], "resource_capacity")
	assert_eq(kinds[15], "phase")
	assert_eq(int(plan[0].get("instance_id", -1)), 12)
	assert_eq(int(plan[1].get("target_seat", -1)), 1)
	assert_eq(int(plan[2].get("blocker_id", -1)), 22)
	assert_eq(int(plan[3].get("amount", 0)), 3)
	assert_eq(int(plan[4].get("seat", -1)), 1)
	assert_eq(str(plan[7].get("target", "")), "graveyard")
	assert_eq(str(plan[8].get("target", "")), "operations")
	assert_eq(str(plan[11].get("name", "")), "Refine")
	assert_eq(int(plan[12].get("amount", 0)), 2)
	assert_eq(int(plan[13].get("amount", 0)), -1)
	assert_eq(int(plan[15].get("to_phase", -1)), 4)
	# Primitive guards must be safe on null/out-of-tree controls (headless tests).
	UiMotion.pop_in(null)
	UiMotion.pulse(null)
	UiMotion.flash(null, Color.RED)
	UiMotion.shake(null)
	UiMotion.float_text(null, Vector2.ZERO, "x", Color.RED)
	UiMotion.beam(null, Vector2.ZERO, Vector2.ONE, Color.RED)
	var detached := Control.new()
	UiMotion.pulse(detached)
	UiMotion.beam(detached, Vector2.ZERO, Vector2.ONE, Color.RED)
	detached.free()


func _arena_resource_view() -> Dictionary:
	var p0 := {
		"seat": 0,
		"name": "You",
		"status": 0,
		"primary_faction": "industry",
		"secondary_faction": "",
		"life": 30,
		"shield": 0,
		"debt": 0,
		"resources":
		{
			"industry": {"capacity": 2, "available": 1},
			"generic": {"capacity": 2, "available": 1},
		},
		"turn": {"has_processed": false, "doctrine_activated": false},
		"leader": {"instance_id": -1},
		"doctrine": {"id": ""},
		"zones":
		{
			"deck": {"count": 0, "cards": []},
			"hand": {"count": 0, "cards": []},
			"battlefield": {"count": 0, "cards": []},
			"processing_zone": {"count": 0, "cards": []},
			"operation_zone": {"count": 0, "cards": []},
			"graveyard": {"count": 0, "cards": []},
			"leader_zone": {"count": 0, "cards": []},
		},
	}
	var p1 := p0.duplicate(true)
	p1["seat"] = 1
	p1["name"] = "AI"
	p1["primary_faction"] = "military"
	p1["resources"] = {"military": {"capacity": 1, "available": 1}}
	return {
		"viewer_seat": 0,
		"active_seat": 0,
		"phase": 3,
		"turn_number": 1,
		"game_over": false,
		"pending_decision": {},
		"players": [p0, p1],
		"you": p0,
	}


func test_arena_resources_rail_shows_generic_chip_with_neutral_tooltip() -> void:
	var arena := UiArenaView.new()
	arena.update_view(_arena_resource_view(), {}, {}, 0, -1, -1, [], {}, {}, false)
	var section: Dictionary = arena._section_for(arena._player, "resources")
	var labels: Array[String] = []
	var tooltips: Array[String] = []
	for child in (section["content"] as BoxContainer).get_children():
		if child is Control:
			tooltips.append(str((child as Control).tooltip_text))
		for grandchild in child.get_children():
			if grandchild is Label:
				labels.append((grandchild as Label).text)
	assert_true(labels.has("IND  1/2"), "colored chip uses available/capacity")
	assert_true(labels.has("GEN  1/2"), "generic chip uses GEN available/capacity")
	var generic_tooltip := ""
	for tip in tooltips:
		if tip.begins_with("Generic:"):
			generic_tooltip = tip
	assert_true(generic_tooltip.contains("Pays generic costs only"), "generic tooltip explains its restriction")
	assert_true(generic_tooltip.contains("cannot pay colored pips"), "generic tooltip mentions colored pips")
	assert_false(generic_tooltip.contains("process"), "generic chip does not offer processing")
	var industry_tooltip := ""
	for tip in tooltips:
		if tip.begins_with("Industry:"):
			industry_tooltip = tip
	assert_true(industry_tooltip.contains("Pays generic costs and Industry pips"))
	arena.free()


func test_arena_minimized_decision_shows_reopen_button_and_prompt() -> void:
	var arena = UiArenaView.new()
	var view := {
		"active_seat": 0,
		"phase": 3,
		"turn_number": 1,
		"game_over": false,
		"players": [],
		"pending_decision":
		{
			"type": "operation_trigger",
			"seat": 0,
			"instance_id": 5,
			"trigger": "attacked",
		},
	}
	var legal := [{"actor": 0, "type": "resolve_operation", "payload": {"targets": []}}]
	arena.update_view(view, {}, {}, 0, -1, -1, legal, {}, {}, true)
	assert_true(arena._center_status.text.contains("Decision pending"))
	assert_eq(arena._primary_box.get_child_count(), 1)
	var reopen = arena._primary_box.get_child(0)
	assert_true(reopen is Button)
	assert_eq((reopen as Button).text, "Open Decision")
	var reopened := [false]
	arena.decision_reopen_requested.connect(func(): reopened[0] = true)
	(reopen as Button).pressed.emit()
	assert_true(reopened[0], "Open Decision button should emit reopen signal")
	arena.update_view(view, {}, {}, 0, -1, -1, legal, {}, {}, false)
	assert_eq(arena._primary_box.get_child_count(), 0, "open decision modal should not show reopen button")
	arena.free()


func test_arena_center_bar_stages_blocks_until_confirm_pressed() -> void:
	var arena = UiArenaView.new()
	var cards := {
		"1": {"instance_id": 1, "name": "Guard"},
		"2": {"instance_id": 2, "name": "Shield"},
		"20": {"instance_id": 20, "name": "Raider"},
	}
	var view := {
		"active_seat": 1,
		"phase": 4,
		"turn_number": 2,
		"game_over": false,
		"players": [],
		"pending_decision":
		{
			"type": "combat",
			"step": "blocks",
			"attacker_seat": 1,
			"pending_defenders": [0],
			"declarations": [{"instance_id": 20, "target_seat": 0}],
			"blockers": [],
		},
	}
	var legal := [
		{"actor": 0, "type": "skip_blocks", "payload": {}},
		{
			"actor": 0,
			"type": "assign_blockers",
			"payload": {"assignments": [{"blocker_instance_id": 1, "attacker_instance_id": 20}]},
		},
		{
			"actor": 0,
			"type": "assign_blockers",
			"payload": {"assignments": [{"blocker_instance_id": 2, "attacker_instance_id": 20}]},
		},
	]
	var selection := {"1": 20, "2": 20}
	arena.update_view(view, cards, {}, 0, -1, -1, legal, {}, selection, false)
	assert_eq(arena._primary_box.get_child_count(), 2)
	var confirm = arena._primary_box.get_child(0)
	assert_true(confirm is Button)
	assert_eq((confirm as Button).text, "Confirm Blocks (2)")
	var clear = arena._primary_box.get_child(1)
	assert_true(clear is Button)
	assert_eq((clear as Button).text, "Clear")
	var submitted := [false]
	var cleared := [false]
	arena.submit_blocks_requested.connect(func(): submitted[0] = true)
	arena.clear_combat_selection_requested.connect(func(): cleared[0] = true)
	# No engine submission happens on staging: only the explicit Confirm button emits.
	assert_false(submitted[0])
	(clear as Button).pressed.emit()
	assert_true(cleared[0])
	assert_false(submitted[0])
	(confirm as Button).pressed.emit()
	assert_true(submitted[0])
	arena.free()


func test_arena_center_bar_confirms_attacks_before_submit() -> void:
	var arena = UiArenaView.new()
	var cards := {
		"1": {"instance_id": 1, "name": "Forge Unit"},
		"2": {"instance_id": 2, "name": "Guard"},
	}
	var view := {"active_seat": 0, "phase": 4, "turn_number": 1, "game_over": false, "players": []}
	var legal := [
		{
			"actor": 0,
			"type": "declare_attackers",
			"payload": {"attackers": [{"instance_id": 1, "target_seat": 1}]},
		},
		{
			"actor": 0,
			"type": "declare_attackers",
			"payload": {"attackers": [{"instance_id": 2, "target_seat": 1}]},
		},
	]
	arena.update_view(view, cards, {}, 0, -1, -1, legal, {"1": 1}, {}, false)
	assert_eq(arena._primary_box.get_child_count(), 2)
	var confirm = arena._primary_box.get_child(0)
	assert_true(confirm is Button)
	assert_eq((confirm as Button).text, "Confirm Attack (1)")
	var submitted := [false]
	arena.submit_attacks_requested.connect(func(): submitted[0] = true)
	assert_false(submitted[0])
	(confirm as Button).pressed.emit()
	assert_true(submitted[0])
	arena.free()


func test_combat_status_prompts_cover_blocks_and_resolve() -> void:
	var cards := {
		"1": {"instance_id": 1, "name": "Guard"},
		"2": {"instance_id": 2, "name": "Raider"},
	}
	var blocks_view := {
		"game_over": false,
		"pending_decision":
		{
			"type": "combat",
			"step": "blocks",
			"attacker_seat": 1,
			"pending_defenders": [0],
		},
	}
	var defend_prompt := CombatUI.combat_status(blocks_view, cards, 0, {})
	assert_true(bool(defend_prompt.get("active", false)))
	assert_true(str(defend_prompt.get("text", "")).contains("Drag or click a ready unit"))
	assert_true(str(defend_prompt.get("text", "")).contains("Confirm Blocks"))
	assert_true(str(defend_prompt.get("text", "")).contains("Skip Blocks"))
	var staged_block := CombatUI.combat_status(blocks_view, cards, 0, {"1": 2})
	assert_true(bool(staged_block.get("active", false)))
	assert_true(str(staged_block.get("text", "")).contains("Guard blocks Raider"))
	assert_true(str(staged_block.get("text", "")).contains("Confirm Blocks"))
	var attacker_wait := CombatUI.combat_status(blocks_view, cards, 1, {})
	assert_false(bool(attacker_wait.get("active", true)))
	assert_true(str(attacker_wait.get("text", "")).contains("Opponent is choosing blockers"))
	var resolve_view := {
		"game_over": false,
		"pending_decision":
		{
			"type": "combat",
			"step": "resolve",
			"attacker_seat": 0,
			"pending_defenders": [],
		},
	}
	var resolve_prompt := CombatUI.combat_status(resolve_view, cards, 0, {})
	assert_true(bool(resolve_prompt.get("active", false)))
	assert_true(str(resolve_prompt.get("text", "")).contains("Resolve Combat"))
	var waiting_resolve := CombatUI.combat_status(resolve_view, cards, 1, {})
	assert_false(bool(waiting_resolve.get("active", true)))
	assert_true(str(waiting_resolve.get("text", "")).contains("Waiting for combat"))
	assert_true(CombatUI.combat_status({"game_over": false, "pending_decision": {}}, cards, 0, {}).is_empty())
	assert_true(
		CombatUI.combat_status({"game_over": true, "pending_decision": {"type": "combat"}}, cards, 0, {}).is_empty()
	)


func test_ui_presenter_friendly_cost_confirm_and_help_helpers() -> void:
	assert_eq(UiPresenter.friendly_cost({}), "")
	assert_eq(
		UiPresenter.friendly_cost({"generic": 2, "pips": {"industry": 1, "military": 2}}),
		"2 generic + 1 Industry + 2 Military"
	)
	assert_eq(UiPresenter.friendly_cost({"generic": 0, "pips": {"commerce": 1}}), "1 Commerce")
	assert_true(UiCopy.confirm_prompt("").is_empty())
	assert_true(UiCopy.confirm_prompt("open_actions").is_empty())
	var concede := UiCopy.confirm_prompt("concede")
	assert_eq(str(concede.get("title", "")), "CONCEDE MATCH")
	assert_true(str(concede.get("message", "")).contains("ends immediately"))
	assert_true(bool(concede.get("danger", false)))
	var quit := UiCopy.confirm_prompt("quit")
	assert_eq(str(quit.get("title", "")), "QUIT IRON CHARTER")
	assert_true(str(quit.get("message", "")).contains("lost"))
	assert_true(
		UiCopy.modal_body_min_height("confirm") >= 120.0, "confirmation modal must keep room for its action buttons"
	)
	assert_eq(UiCopy.modal_body_min_height("help"), 300.0)
	assert_eq(UiCopy.modal_body_min_height("pile"), 210.0)
	var sections := UiCopy.help_sections()
	assert_true(sections.size() >= 5)
	var combined := ""
	for raw_section in sections:
		var section: Dictionary = raw_section
		assert_true(str(section.get("title", "")) != "")
		for raw_line in section.get("lines", []):
			combined += str(raw_line) + "\n"
	assert_true(combined.contains("Drag cards"))
	assert_true(combined.contains("Click a card or Doctrine to act"))
	assert_true(combined.contains("single available action"))
	assert_true(combined.contains("Only Unit cards"))
	assert_true(combined.contains("GEN"))
	assert_true(combined.contains("generic capacity"))
	assert_true(combined.contains("LIFE bar"))
	assert_true(combined.contains("Esc"))
	assert_true(combined.contains("ask for confirmation"))
	assert_eq(UiCopy.modal_body_min_height("info"), 210.0)
	assert_eq(UiCopy.inspect_note({}, 0), "")
	assert_eq(UiCopy.inspect_note({"game_over": true, "active_seat": 0}, 0), "Match complete.")
	assert_true(
		UiCopy.inspect_note({"game_over": false, "active_seat": 0, "pending_decision": {"type": "combat"}}, 0).contains(
			"decision prompt"
		)
	)
	assert_eq(
		UiCopy.inspect_note({"game_over": false, "active_seat": 1, "pending_decision": {}}, 0), "Wait for your turn."
	)
	assert_true(
		UiCopy.inspect_note({"game_over": false, "active_seat": 0, "pending_decision": {}}, 0).contains(
			"No legal actions"
		)
	)


func test_pile_stack_and_presenter_pile_helpers() -> void:
	assert_eq(UiCopy.pile_title("graveyard"), "GRAVEYARD")
	assert_eq(UiCopy.pile_title("processing_zone"), "PROCESSED")
	assert_eq(UiCopy.pile_title("deck"), "DECK")
	assert_eq(UiCopy.pile_title("hand"), "HAND")
	assert_true(UiCopy.pile_description("graveyard").contains("Destroyed"))
	assert_true(UiCopy.pile_description("processing_zone").contains("Face-up Unit"))
	assert_true(UiCopy.pile_description("deck").contains("hidden"))
	var stack := UiPileStack.new()
	assert_eq(stack.custom_minimum_size, Vector2(32, 38))
	stack.configure(3, true, UiTheme.AMBER)
	assert_eq(stack.count, 3)
	assert_true(stack.face_up)
	assert_eq(stack.accent, UiTheme.AMBER)
	stack.configure(-2, false, UiTheme.TEAL)
	assert_eq(stack.count, 0)
	assert_false(stack.face_up)
	assert_eq(stack.accent, UiTheme.TEAL)
	stack.free()


func test_theme_constructs_variations_and_widgets_configure() -> void:
	var theme := UiTheme.make_theme()
	assert_true(theme != null)
	assert_eq(theme.default_font_size, 14)
	assert_true(theme.has_stylebox("normal", "PrimaryButton"))
	assert_true(theme.get_stylebox("normal", "PrimaryButton") is StyleBoxFlat)
	assert_eq(theme.get_color("font_color", "PrimaryButton"), UiTheme.INK)
	assert_true(theme.has_stylebox("panel", "ActionPanel"))
	assert_true(theme.has_stylebox("panel", "SeatPanel"))
	assert_true(theme.has_stylebox("panel", "GameOverPanel"))
	assert_true(theme.has_stylebox("normal", "OptionButton"))
	assert_true(theme.has_stylebox("normal", "LineEdit"))
	assert_true(theme.has_color("font_color", "Label"))
	var label_node := UiTheme.label("Hello", 18, UiTheme.AMBER)
	assert_eq(label_node.text, "Hello")
	assert_true(label_node.has_theme_font_size_override("font_size"))
	assert_true(label_node.has_theme_color_override("font_color"))
	label_node.free()
	var wrapped := UiTheme.wrap_label("Wrapped", 12, UiTheme.TEXT_MUTED)
	assert_eq(wrapped.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	wrapped.free()
	var button := UiTheme.button("End Turn", "PrimaryButton")
	assert_eq(button.text, "End Turn")
	assert_eq(str(button.theme_type_variation), "PrimaryButton")
	button.free()
	var panel := UiTheme.panel("BarPanel")
	assert_eq(str(panel.theme_type_variation), "BarPanel")
	panel.free()
	var divider := UiTheme.divider()
	assert_eq(divider.color, UiTheme.BORDER_SOFT)
	assert_eq(divider.custom_minimum_size, Vector2(0, 1))
	divider.free()
	var widget := UiCardWidget.new()
	(
		widget
		. configure(
			{
				"instance_id": 7,
				"name": "Test Unit",
				"kind": "unit",
				"factions": ["industry"],
				"cost": {"generic": 1, "pips": {"industry": 1}},
				"power": 2,
				"toughness": 2,
				"damage": 0,
			},
			{"rules_text": "Test rules."},
			7,
			UiCardWidget.Mode.HAND,
			{"selected": true, "playable": true}
		)
	)
	assert_eq(widget.instance_id, 7)
	assert_eq(widget.custom_minimum_size, Vector2(86, 120), "hand cards use the 5:7 face")
	assert_true(widget.selected)
	assert_true(widget.playable)
	widget.configure({}, {}, -1, UiCardWidget.Mode.COMMAND, {"drag_payload": {"x": 1}})
	assert_eq(widget.custom_minimum_size, Vector2(86, 120), "command dock cards use the 5:7 face")
	assert_eq(widget.drag_payload.get("x", 0), 1)
	widget.configure({}, {}, -1, UiCardWidget.Mode.PILE, {"scale": 1.0})
	assert_eq(widget.custom_minimum_size, Vector2(40, 56), "pile previews use the 5:7 face")
	assert_eq(widget.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_false(widget.clickable)
	widget.configure({}, {}, -1, UiCardWidget.Mode.ZOOM, {"hidden": true, "scale": 1.5})
	assert_eq(widget.custom_minimum_size, Vector2(600, 840), "400x560 zoom at 1.5 ui scale")
	assert_eq(widget.ui_scale, 1.5)
	assert_true(widget.face_hidden)
	assert_eq(widget.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	# Hover rules text uses a compact zoom font and shrinks long effects to fit.
	var font: Font = ThemeDB.fallback_font
	var long_rules := (
		"Overclock 1 (At the start of your turn, gain 1 Industry capacity.)\n"
		+ "Retrofit 1 (Development: Pay 1 Industry: Give a friendly unit +1/+1 permanently (once each turn).)\n"
		+ "Whenever you attack, each opponent loses 1 life."
	)
	var zoom_size := UiCardWidget.fit_rules_font_size(font, long_rules, 270.0, 126.0, 11, 8)
	assert_true(zoom_size <= 11, "zoom rules copy should not exceed the compact 11px hover size")
	assert_true(zoom_size >= 8, "zoom rules copy should stay readable")
	var measured: Vector2 = font.get_multiline_string_size(long_rules, HORIZONTAL_ALIGNMENT_LEFT, 270.0, zoom_size)
	assert_true(measured.y <= 126.0, "fitted hover rules text should fit inside the rules box")
	var tiny := UiCardWidget.fit_rules_font_size(
		font, long_rules + "\n" + long_rules + "\n" + long_rules, 270.0, 40.0, 11, 8
	)
	assert_eq(tiny, 8, "very long hover rules clamp at the readable minimum without clipping layout math")
	widget.free()
