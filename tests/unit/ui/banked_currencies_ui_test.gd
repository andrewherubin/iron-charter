extends "res://tests/framework/test_case.gd"
## Banked-currency (Command/Leverage) reset presentation: persistent banner slots,
## tooltips, event feedback cues, and copy distinctions from per-turn resources.

const UiCounterBadges = preload("res://src/ui/counter_badges.gd")
const UiMotion = preload("res://src/ui/ui_motion.gd")
const UiArenaView = preload("res://src/ui/arena_view.gd")
const UiArenaFeedback = preload("res://src/ui/arena_feedback.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const DerivedState = preload("res://src/core/derived_state.gd")


func _player(overrides: Dictionary = {}) -> Dictionary:
	var player := {
		"seat": 0,
		"name": "You",
		"status": 0,
		"primary_faction": "government",
		"life": 24,
		"counters": {},
		"debt_projection": {},
		"resources": {"government": {"capacity": 2, "available": 1}},
		"turn": {"has_processed": false, "doctrine_activated": false},
		"zones":
		{
			"deck": {"count": 0, "cards": []},
			"hand": {"count": 0, "cards": []},
			"battlefield": {"count": 0, "cards": []},
			"processing_zone": {"count": 0, "cards": []},
			"operation_zone": {"count": 0, "cards": []},
			"graveyard": {"count": 0, "cards": []},
			"exile": {"count": 0, "cards": []},
			"leader_zone": {"count": 0, "cards": []},
		},
	}
	for key in overrides.keys():
		player[key] = overrides[key]
	return player


func _reset_view(player_override: Dictionary = {}, rules_mode: String = "reset") -> Dictionary:
	var p0 := _player(player_override)
	var p1 := _player({"seat": 1, "name": "Opponent"})
	return {
		"viewer_seat": 0,
		"active_seat": 0,
		"first_player_seat": 0,
		"phase": 3,
		"turn_number": 3,
		"rules_mode": rules_mode,
		"game_over": false,
		"pending_decision": {},
		"pending_decisions": [],
		"you": p0,
		"players": [p0, p1],
	}


func _collect_labels(node: Node, labels: Array[String], tooltips: Array[String]) -> void:
	for child in node.get_children():
		if child is Label:
			labels.append((child as Label).text)
			tooltips.append((child as Label).tooltip_text)
		_collect_labels(child, labels, tooltips)


func test_banked_badges_are_persistent_even_at_zero_with_full_tooltips() -> void:
	var zero := _player()
	var slots := UiCounterBadges.banked_badges(zero)
	assert_eq(slots.size(), 2, "Command and Leverage slots always exist, even at 0")
	assert_eq(str(slots[0].get("id", "")), "command")
	assert_eq(str(slots[1].get("id", "")), "leverage")
	assert_eq(str(slots[0].get("text", "")), "COMMAND 0/5")
	assert_eq(str(slots[0].get("short_text", "")), "CMD 0/5")
	assert_eq(str(slots[1].get("text", "")), "LEVERAGE 0/6")
	assert_eq(str(slots[1].get("short_text", "")), "LEV 0/6")
	assert_true(bool(slots[0].get("banked", false)) and bool(slots[1].get("banked", false)))
	assert_false(bool(slots[0].get("active", true)), "zero banked slot is not marked active")
	for raw_slot in slots:
		var slot: Dictionary = raw_slot
		var tip := str(slot.get("tooltip", ""))
		assert_true(tip.contains("banked on this player's banner"), "tooltip says where it is banked: %s" % tip)
		assert_true(tip.contains("pooled"), "tooltip says it is pooled")
		assert_true(tip.contains("persists across turns"), "tooltip says it persists")
		assert_true(tip.contains("not a per-turn faction resource"), "tooltip distinguishes from resources")
		assert_true(tip.contains("0/5") or tip.contains("0/6"), "tooltip shows current/cap")
		assert_true(tip.contains("cap 5") or tip.contains("cap 6"), "tooltip shows cap")
	var active := _player({"counters": {"command": 2, "leverage": 4}})
	var active_slots := UiCounterBadges.banked_badges(active)
	assert_eq(str(active_slots[0].get("short_text", "")), "CMD 2/5")
	assert_eq(str(active_slots[1].get("short_text", "")), "LEV 4/6")
	assert_true(bool(active_slots[0].get("active", false)))
	assert_true(bool(active_slots[1].get("active", false)))
	var display_zero := UiCounterBadges.display_badges(zero)
	var display_ids: Array[String] = []
	for raw_badge in display_zero:
		display_ids.append(str((raw_badge as Dictionary).get("id", "")))
	assert_eq(display_ids, ["command", "leverage"], "zero-state display badges are the banked slots")
	assert_true(UiCounterBadges.player_summary(zero).contains("COMMAND 0/5"))
	assert_true(UiCounterBadges.player_summary(zero).contains("LEVERAGE 0/6"))
	var summary_active := UiCounterBadges.player_summary(_player({"counters": {"command": 3, "leverage": 5}}))
	assert_true(summary_active.contains("COMMAND 3/5"))
	assert_true(summary_active.contains("LEVERAGE 5/6"))
	var rules_cmd := UiCounterBadges.counter_rules("command")
	var rules_lev := UiCounterBadges.counter_rules("leverage")
	for rules_text in [rules_cmd, rules_lev]:
		assert_true(rules_text.contains("banked"))
		assert_true(rules_text.contains("pooled"))
		assert_true(rules_text.contains("Persists across turns"))
		assert_true(rules_text.contains("not a per-turn faction resource"))
	var combined_tip := UiCounterBadges.counters_tooltip(zero)
	assert_true(combined_tip.contains("Command: 0/5 (cap 5)"))
	assert_true(combined_tip.contains("Leverage: 0/6 (cap 6)"))
	assert_true(UiCounterBadges.banked_cluster_tooltip(zero).contains("Resource chips are per-turn mana"))


func test_arena_reset_banners_render_banked_counters_only_when_nonzero() -> void:
	var arena := UiArenaView.new()
	arena.update_view(_reset_view(), {}, {}, 0, -1, -1, [], {}, {}, false)
	var side: Dictionary = arena._player
	assert_true((side["reset_counters"] as Control).visible, "reset counter strip visible")
	var cluster = side.get("banked_cluster", null)
	assert_true(cluster is Control, "BANKED cluster is built on the player banner")
	assert_eq(str((cluster as Control).name), "BankedCluster")
	var labels: Array[String] = []
	var tooltips: Array[String] = []
	_collect_labels(side["reset_counters"], labels, tooltips)
	assert_true(labels.has("BANKED"), "BANKED label present")
	assert_false(labels.has("CMD 0/5"), "zero Command slot is not rendered")
	assert_false(labels.has("LEV 0/6"), "zero Leverage slot is not rendered")
	assert_false(labels.has("DEBT 0/2"), "Debt is only shown when active")
	assert_false(labels.has("WARD 0"), "Ward is only shown when active")
	var slots: Dictionary = side.get("counter_slots", {})
	assert_false(slots.has("command"), "zero Command slot control is not mapped")
	assert_false(slots.has("leverage"), "zero Leverage slot control is not mapped")
	# Nonzero state renders banked counters with full tooltips and active counters.
	var active_player := _player(
		{
			"counters": {"debt": 2, "ward": 1, "command": 3, "leverage": 5},
			"debt_projection": {"payment": 2, "life_loss": 0, "life_after": 24, "debt": 2},
		}
	)
	arena.update_view(_reset_view(active_player), {}, {}, 0, -1, -1, [], {}, {}, false)
	var active_labels: Array[String] = []
	var active_tips: Array[String] = []
	_collect_labels(side["reset_counters"], active_labels, active_tips)
	assert_true(active_labels.has("BANKED"))
	assert_true(active_labels.has("CMD 3/5"))
	assert_true(active_labels.has("LEV 5/6"))
	assert_true(active_labels.has("DEBT 2/2"))
	assert_true(active_labels.has("WARD 1"))
	assert_true(active_labels.has("Start: pay 2, no life loss"))
	var active_slots: Dictionary = side.get("counter_slots", {})
	assert_true(
		active_slots.has("command") and active_slots.has("leverage"), "banked slot controls are mapped when active"
	)
	assert_true((active_slots["leverage"] as Control).tooltip_text.contains("Leverage: 5/6 (cap 6)"))
	assert_true((active_slots["command"] as Control).tooltip_text.contains("Command: 3/5 (cap 5)"))
	var counter_labels: Dictionary = side["counter_labels"]
	assert_true((counter_labels["leverage"] as Label).tooltip_text.contains("not a per-turn faction resource"))
	assert_true((counter_labels["command"] as Label).tooltip_text.contains("persists across turns"))
	var combined_tips := "\n".join(active_tips)
	assert_true(combined_tips.contains("banked on this player's banner"))
	assert_true(combined_tips.contains("pooled"))
	assert_true(combined_tips.contains("persists across turns"))
	assert_true(combined_tips.contains("not a per-turn faction resource"))
	var active_width := (side["reset_counters"] as Control).get_combined_minimum_size().x
	assert_true(active_width <= 720.0, "active counter strip fits 1280px banner (got %.1f)" % active_width)
	var height := (side["reset_counters"] as Control).get_combined_minimum_size().y
	assert_true(height <= 36.0, "counter strip fits banner height (got %.1f)" % height)
	# Non-reset/legacy views keep the legacy labels and do not show the reset BANKED cluster.
	arena.update_view(
		_reset_view(_player({"shield": 2, "debt": 1, "counters": {"debt": 1}}), "legacy"),
		{},
		{},
		0,
		-1,
		-1,
		[],
		{},
		{},
		false
	)
	assert_false((side["reset_counters"] as Control).visible, "reset counter strip hidden in legacy view")
	assert_true(side.get("banked_cluster", null) == null, "no BANKED cluster in legacy view")
	assert_true((side["counter_slots"] as Dictionary).is_empty())
	assert_true((side["shield"] as Control).visible and (side["shield"] as Label).text == "SHD 2")
	assert_true((side["debt"] as Control).visible and (side["debt"] as Label).text == "DEBT 1")
	arena.free()


func test_feedback_plan_emits_counter_change_cues_for_leverage_and_command() -> void:
	var events := [
		{
			"type": "counter_added",
			"actor": 0,
			"payload":
			{
				"counter_id": "leverage",
				"target_seat": 0,
				"subject": 0,
				"subject_kind": "player",
				"controller": 0,
				"amount": 1,
				"context": {"counter_id": "leverage", "reason": "extort", "target_kind": "player"},
			},
		},
		{
			"type": "counter_removed",
			"actor": 1,
			"payload":
			{
				"counter_id": "leverage",
				"target_seat": 1,
				"subject": 1,
				"subject_kind": "player",
				"controller": 1,
				"amount": 2,
				"context": {"counter_id": "leverage", "reason": "cost", "target_kind": "player"},
			},
		},
		{
			"type": "counter_added",
			"actor": 0,
			"payload":
			{
				"counter_id": "command",
				"target_seat": 0,
				"subject": 0,
				"subject_kind": "player",
				"controller": 0,
				"amount": 1,
				"context": {"counter_id": "command", "reason": "command", "target_kind": "player"},
			},
		},
		{
			"type": "counter_added",
			"actor": 0,
			"payload":
			{
				"counter_id": "+1/+1",
				"target_instance_id": 77,
				"subject": 77,
				"subject_kind": "card",
				"amount": 1,
				"context": {"counter_id": "+1/+1", "target_kind": "card"},
			},
		},
		{"type": "counter_removed", "actor": 0, "payload": {"counter_id": "ward", "target_seat": 0, "amount": 1}},
	]
	var plan := UiMotion.plan_feedback(events, 0)
	assert_eq(plan.size(), 3, "only banked Command/Leverage player counters produce cues")
	var kinds: Array[String] = []
	var seats: Array[int] = []
	var counter_ids: Array[String] = []
	var amounts: Array[int] = []
	var texts: Array[String] = []
	for raw_spec in plan:
		var spec: Dictionary = raw_spec
		kinds.append(str(spec.get("kind", "")))
		seats.append(int(spec.get("seat", -1)))
		counter_ids.append(str(spec.get("counter_id", "")))
		amounts.append(int(spec.get("amount", 0)))
		texts.append(str(spec.get("text", "")))
	assert_eq(kinds, ["counter_change", "counter_change", "counter_change"])
	assert_eq(seats, [0, 1, 0])
	assert_eq(counter_ids, ["leverage", "leverage", "command"])
	assert_eq(amounts, [1, -2, 1])
	assert_eq(texts, ["+1 LEVERAGE", "-2 LEVERAGE", "+1 COMMAND"])
	assert_eq(str(plan[1].get("event", "")), "counter_removed")
	# Actual engine event payloads (canonical context/subject fields) produce the same cues.
	var engine = (
		GameEngineScript
		. create_match(
			{
				"match_id": "banked_feedback",
				"seed": 5,
				"rules_mode": "reset",
				"starting_life": 24,
				"players":
				[
					{"name": "P1", "primary_faction": "underworld", "deck_config": []},
					{"name": "P2", "primary_faction": "military", "deck_config": []},
				],
			}
		)
	)
	var real_events: Array = []
	DerivedState.add_player_counter(
		engine, engine.state.get_player(0), "leverage", 2, real_events, {"seat": 0, "reason": "extort"}
	)
	DerivedState.remove_player_counter(
		engine, engine.state.get_player(0), "leverage", 1, real_events, {"seat": 0, "reason": "cost"}
	)
	var real_plan := UiMotion.plan_feedback(real_events, 0)
	assert_eq(real_plan.size(), 2)
	assert_eq(str(real_plan[0].get("kind", "")), "counter_change")
	assert_eq(int(real_plan[0].get("seat", -1)), 0)
	assert_eq(str(real_plan[0].get("counter_id", "")), "leverage")
	assert_eq(int(real_plan[0].get("amount", 0)), 2)
	assert_eq(str(real_plan[0].get("text", "")), "+2 LEVERAGE")
	assert_eq(int(real_plan[1].get("amount", 0)), -1)
	assert_eq(str(real_plan[1].get("text", "")), "-1 LEVERAGE")
	# Executing the cues against a headless arena must be safe even when zero-value counters are not rendered.
	var arena := UiArenaView.new()
	arena.update_view(_reset_view(), {}, {}, 0, -1, -1, [], {}, {}, false)
	for raw_spec in plan:
		UiArenaFeedback._execute(arena, raw_spec as Dictionary)
	assert_false(
		arena._player["counter_labels"].has("leverage"), "zero-value leverage counter is not rendered as a banner slot"
	)
	assert_false(
		arena._player["counter_labels"].has("command"), "zero-value command counter is not rendered as a banner slot"
	)
	# When counters are present, cues target their rendered slots.
	var active_player := _player({"counters": {"command": 1, "leverage": 2}})
	arena.update_view(_reset_view(active_player), {}, {}, 0, -1, -1, [], {}, {}, false)
	for raw_spec in plan:
		UiArenaFeedback._execute(arena, raw_spec as Dictionary)
	assert_true(arena._player["counter_labels"].has("leverage"))
	assert_true(arena._player["counter_labels"].has("command"))
	arena.free()


func test_banked_copy_help_and_resource_tooltips_distinguish_per_turn_resources() -> void:
	var combined := ""
	for raw_section in UiCopy.help_sections():
		for raw_line in (raw_section as Dictionary).get("lines", []):
			combined += str(raw_line) + "\n"
	assert_true(combined.contains("BANKED"))
	assert_true(combined.contains("persist across turns"))
	assert_true(combined.contains("not"))
	assert_true(combined.contains("per-turn faction resources"))
	assert_true(
		combined.contains("Resource chips are per-turn mana") or combined.contains("per-turn available/capacity")
	)
	assert_true(combined.contains("Command and Leverage are not resource chips"))
	var industry_tip := UiPresenter.resource_chip_tooltip("industry", 1, 2, true)
	assert_true(industry_tip.contains("per-turn faction resource"))
	assert_true(industry_tip.contains("refreshes at this player's turn start"))
	assert_true(industry_tip.contains("Command and Leverage are banked on the player's banner"))
	var generic_tip := UiPresenter.resource_chip_tooltip("generic", 1, 2, false)
	assert_true(generic_tip.contains("Pays generic costs only"))
	assert_true(generic_tip.contains("cannot pay colored pips"))
	assert_true(generic_tip.contains("Command and Leverage are banked on the player's banner"))
	# Board-level reset counter tooltip and summary expose the banked slots even at zero.
	var board_tip := UiCounterBadges.counters_tooltip(_player())
	assert_true(board_tip.contains("banked on this player's banner"))
	assert_true(board_tip.contains("not a per-turn faction resource"))
	var reset_view := _reset_view()
	var board_summary := UiCounterBadges.player_summary(reset_view["you"] as Dictionary, reset_view)
	assert_true(board_summary.contains("COMMAND 0/5") and board_summary.contains("LEVERAGE 0/6"))
	assert_eq(UiBoardView.resource_summary(_player()), "GOV 1/2")
