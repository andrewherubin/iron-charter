extends "res://tests/framework/test_case.gd"
## RESET-31 slice verification: headless UI smoke over the compiled dev slice
## (SliceProxy fixture) plus reset presentation with real engine states:
## counter badges, Citizen/Conscript tokens/flags, +1/+1 counters, pinned,
## keyword reminders, all six decision modal kinds + cost components, combat
## preview (Vigil/Breakthrough/Ward), initiative/elimination, dev-only boot
## wiring, and hidden-info fail-closed checks. UI only renders PlayerView/registry.

const SliceProxyScript = preload("res://src/sim/slice_proxy.gd")
const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")
const DevBootContentScript = preload("res://src/ui/dev_boot_content.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const DerivedStateScript = preload("res://src/core/derived_state.gd")
const UiCounterBadges = preload("res://src/ui/counter_badges.gd")
const UiKeywordReminder = preload("res://src/ui/keyword_reminder.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiDecisionModal = preload("res://src/ui/decision_modal.gd")
const UiChoiceModals = preload("res://src/ui/choice_modals.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiSetupScreen = preload("res://src/ui/setup_screen.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")
const UiCombatUI = preload("res://src/ui/combat_ui.gd")
const UiArenaView = preload("res://src/ui/arena_view.gd")


func _collect_labels(node: Node, labels: Array[String], tooltips: Array[String]) -> void:
	for child in node.get_children():
		if child is Label:
			labels.append((child as Label).text)
			tooltips.append((child as Label).tooltip_text)
		_collect_labels(child, labels, tooltips)


func _label_visible(labels: Array[String], needle: String) -> bool:
	for label in labels:
		if label.contains(needle):
			return true
	return false


func _find_card_by_card_id(view: Dictionary, card_id: String) -> Dictionary:
	var cards: Dictionary = UiBoardView.card_lookup(view)
	for key in cards.keys():
		var card: Dictionary = cards[key]
		if str(card.get("card_id", "")) == card_id:
			return card
	return {}


func test_slice_proxy_format_boot_wiring_and_live_isolation() -> void:
	var slice_content: Dictionary = SliceProxyScript.content()
	assert_true(bool(slice_content.get("ok", false)), "slice proxy content loads")
	assert_true(slice_content.has("proxy_fixture"), "proxy fixture is labeled in-memory only")
	assert_eq((slice_content.get("cards", []) as Array).size(), 65, "65 alpha dev cards")
	assert_eq((slice_content.get("leaders", []) as Array).size(), 10, "10 alpha dev Leaders")
	assert_eq((slice_content.get("doctrines", []) as Array).size(), 10, "10 alpha dev Doctrines")
	assert_eq(SliceProxyScript.slice_entry_ids(slice_content).size(), 85, "85 alpha dev entries")
	var proxy_format: Dictionary = (slice_content.get("formats", {}) as Dictionary).get("standard", {})
	assert_true(bool(proxy_format.get("tags", []).has("reset")), "dev format keeps reset rules")
	assert_false(FileAccess.file_exists("res://data/formats/slice_proxy_reset.json"), "no production proxy format")
	assert_false(FileAccess.file_exists("res://data/decks/slice_proxy_government.json"), "no production proxy deck")
	var deck_count := 0
	for faction in SliceProxyScript.SLICE_FACTIONS:
		var deck := SliceProxyScript.deck_def(faction, slice_content)
		assert_false(deck.is_empty(), "%s dev deck builds" % faction)
		assert_eq(str(deck.get("format", "")), "standard")
		var total := 0
		for raw_entry in deck.get("cards", []):
			total += int((raw_entry as Dictionary).get("count", 0))
		assert_eq(total, 40, "%s dev deck has 40 cards" % faction)
		var validation: Dictionary = DeckValidationScript.validate_deck(deck, slice_content, proxy_format)
		assert_true(bool(validation.get("ok", false)), "%s dev deck validates: %s" % [faction, str(validation)])
		deck_count += 1
	assert_eq(deck_count, 5, "all five factions have legal compiled dev decks")
	# Dev/test boot flag wiring resolves slice content; default loads the live reset alpha pool.
	assert_true(DevBootContentScript.slice_proxy_requested(PackedStringArray(["--slice-proxy"])))
	assert_false(DevBootContentScript.slice_proxy_requested(PackedStringArray([])))
	var boot_slice: Dictionary = DevBootContentScript.content_for_args(PackedStringArray(["--slice-proxy"]))
	assert_true(bool(boot_slice.get("ok", false)))
	assert_true(boot_slice.has("proxy_fixture"), "boot slice mode loads compiled dev proxy content")
	var boot_live: Dictionary = DevBootContentScript.content_for_args(PackedStringArray([]))
	assert_true(bool(boot_live.get("ok", false)))
	assert_eq((boot_live.get("cards", []) as Array).size(), 65, "default boot content is the live 65-card reset alpha")
	assert_eq(str(boot_live.get("rules_version", "")), "0.2-reset", "default boot uses reset rules version")
	assert_false(boot_live.has("proxy_fixture"), "default boot content has no proxy fixture")
	var p1 := DevBootContentScript.seat_entry_for_selection(
		true, slice_content, "You", "government", "gov_l_magistrate_aldous", "gov_d_civic_ledger"
	)
	var p2 := DevBootContentScript.seat_entry_for_selection(
		true, slice_content, "AI", "military", "mil_l_marshal_vane", "mil_d_field_discipline"
	)
	assert_true(bool(p1.get("ok", false)) and bool(p2.get("ok", false)), "boot slice seat entries build")
	var built: Dictionary = UiSetupView.build_match_config(p1, p2, slice_content, 7)
	assert_true(bool(built.get("ok", false)), "boot slice match config builds: %s" % str(built))
	var config: Dictionary = built["config"]
	assert_eq(str(config.get("rules_mode", "")), "reset", "slice boot match uses reset rules")
	assert_eq(int(config.get("starting_life", 0)), 24, "slice boot match starts at 24 life")
	var engine = GameEngineScript.create_match(config)
	assert_true(
		bool(engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	)
	var view: Dictionary = engine.get_player_view(0)
	assert_eq(str(view.get("rules_mode", "")), "reset")
	assert_eq(int((view["players"][0] as Dictionary).get("life", 0)), 24)
	# Setup screen configures from slice content with slice leaders/doctrines.
	var screen := UiSetupScreen.new()
	screen.configure(slice_content)
	var selection: Dictionary = screen.selections()
	assert_eq(str(selection.get("p1_faction", "")), "industry")
	assert_true(str(selection.get("p1_leader", "")) in ["ind_l_director_maren_holt", "ind_l_foreman_kessler"])
	assert_true(str(selection.get("p1_doctrine", "")) in ["ind_d_artificer_guilds", "ind_d_output_quota"])
	assert_true(str(selection.get("p2_leader", "")) in ["mil_l_intendant_harrow", "mil_l_marshal_vane"])
	screen.free()


func test_slice_engine_state_presents_counters_tokens_counters_pinned_and_reminders() -> void:
	var slice: Dictionary = Fixture._load_dev()
	var slice_content: Dictionary = SliceProxyScript.content()
	# Government real engine state: Muster Citizens, Ward, pinned enemy, Enforcement Order.
	var gov = (
		Fixture
		. _new_engine(
			slice,
			{
				"p1_faction": "government",
				"p2_faction": "military",
				"p1_leader": Fixture._leader_runtime(slice, "gov_l_magistrate_aldous"),
			}
		)
	)
	assert_true(Fixture._start_to_development(gov))
	Fixture._give_resources(gov, 0, "government")
	var assessor_iid := Fixture._give_card_to_hand(gov, 0, Fixture._card_runtime(slice, "gov_u_tax_assessor"))
	assert_true(
		bool(
			Fixture._submit_legal(gov, Fixture._find_legal_card_action(gov, "deploy_unit", assessor_iid)).get(
				"ok", false
			)
		)
	)
	Fixture._drain_pending(gov)
	assert_eq(Fixture._count_battlefield_cards(gov, 0, "citizen_token"), 2, "Muster 2 created Citizens")
	var leader_actions := Fixture._legal_actions_of(gov, "deploy_leader")
	assert_true(not leader_actions.is_empty(), "slice Leader deployable")
	assert_true(bool(Fixture._submit_legal(gov, leader_actions[0]).get("ok", false)))
	Fixture._drain_pending(gov)
	var gov_leader_iid := int(gov.state.get_player(0).get("leader", {}).get("instance_id", -1))
	var leader_ability := Fixture._find_legal_ability(gov, gov_leader_iid)
	assert_true(not leader_ability.is_empty(), "Magistrate Ward ability legal")
	assert_true(bool(Fixture._submit_legal(gov, leader_ability).get("ok", false)))
	Fixture._drain_pending(gov)
	var enemy := Fixture._spawn_on_battlefield(
		gov, 1, Fixture._unit_runtime("slice_ui_enemy", "military", 2, 2), true, false
	)
	var enforcement_iid := Fixture._give_card_to_hand(gov, 0, Fixture._card_runtime(slice, "gov_x_enforcement_order"))
	assert_true(
		bool(
			Fixture._submit_legal(gov, Fixture._find_legal_card_action(gov, "play_directive", enforcement_iid)).get(
				"ok", false
			)
		)
	)
	Fixture._drain_pending(gov)
	assert_true(DerivedState.has_status(gov.state.card_instances[str(enemy)], DerivedState.STATUS_PINNED))
	var p0: Dictionary = gov.state.get_player(0)
	var p1: Dictionary = gov.state.get_player(1)
	DerivedStateScript.add_player_counter(gov, p0, "command", 1, [], {"seat": 0, "reason": "ui_smoke"})
	DerivedStateScript.add_player_counter(gov, p0, "leverage", 2, [], {"seat": 0, "reason": "ui_smoke"})
	DerivedStateScript.add_player_counter(gov, p0, "debt", 1, [], {"seat": 0, "reason": "ui_smoke"})
	DerivedStateScript.add_player_counter(gov, p1, "debt", 2, [], {"seat": 1, "reason": "ui_smoke"})
	var view: Dictionary = gov.get_player_view(0)
	var cards: Dictionary = UiBoardView.card_lookup(view)
	var citizen := _find_card_by_card_id(view, "citizen_token")
	assert_false(citizen.is_empty(), "Citizen token visible in slice PlayerView")
	var citizen_widget := UiCardWidget.new()
	citizen_widget.configure(
		citizen, {}, int(citizen.get("instance_id", 0)), UiCardWidget.Mode.BATTLEFIELD, {"content": slice_content}
	)
	assert_true(citizen_widget.tooltip_text.contains("Citizen"), "Citizen tooltip shown")
	citizen_widget.free()
	var pinned_card: Dictionary = cards.get(str(enemy), {})
	assert_false(pinned_card.is_empty(), "pinned enemy visible")
	assert_true(
		UiCardPresentation.status_badges(pinned_card).any(
			func(b): return str((b as Dictionary).get("kind", "")) == "pinned"
		),
		"pinned badge present"
	)
	assert_true(UiBoardView.detail_text(view, cards, slice_content, enemy, -1).contains("Pinned"), "pinned detail text")
	var keyword_card: Dictionary = slice_content["cards_by_id"]["gov_u_tax_assessor"]
	var keyword_widget := UiCardWidget.new()
	keyword_widget.configure(keyword_card, keyword_card, 100, UiCardWidget.Mode.ZOOM, {"content": slice_content})
	assert_true(keyword_widget.tooltip_text.contains("Muster 2"), "Muster reminder in tooltip")
	assert_true(keyword_widget.tooltip_text.contains("Assess 1"), "Assess reminder in tooltip")
	keyword_widget.free()
	# Arena reset presentation: all four public counters, rules tooltips, no Shield.
	var arena := UiArenaView.new()
	arena.update_view(view, cards, slice_content, 0, -1, -1, [], {}, {}, false)
	var labels: Array[String] = []
	var tooltips: Array[String] = []
	_collect_labels(arena._player["reset_counters"], labels, tooltips)
	var opponent_labels: Array[String] = []
	var opponent_tooltips: Array[String] = []
	_collect_labels(arena._opponent["reset_counters"], opponent_labels, opponent_tooltips)
	var combined_labels: Array[String] = []
	combined_labels.append_array(labels)
	combined_labels.append_array(opponent_labels)
	assert_true(_label_visible(combined_labels, "DEBT 1/2"), "Debt badge rendered")
	assert_true(_label_visible(combined_labels, "DEBT 2/2"), "opponent Debt badge rendered")
	assert_true(_label_visible(labels, "WARD 2"), "Ward badge rendered")
	assert_true(_label_visible(labels, "CMD 1/5"), "Command badge rendered")
	assert_true(_label_visible(labels, "LEV 2/6"), "Leverage badge rendered")
	assert_false((arena._player["shield"] as Control).visible, "legacy Shield hidden in reset presentation")
	var all_tips := "\n".join(tooltips) + "\n" + "\n".join(opponent_tooltips)
	assert_true(all_tips.contains("absorbs damage"), "Ward tooltip")
	assert_true(all_tips.contains("expires at start of your next turn"), "Ward expiry tooltip")
	assert_true(all_tips.contains("Debt (cap 2)"), "Debt tooltip")
	arena.free()
	# Military real engine state: Conscription Drive creates flagged Conscript tokens.
	var mil = Fixture._new_engine(slice, {"p1_faction": "military", "p2_faction": "government"})
	assert_true(Fixture._start_to_development(mil))
	Fixture._give_resources(mil, 0, "military")
	var drive_iid := Fixture._give_card_to_hand(mil, 0, Fixture._card_runtime(slice, "mil_x_conscription_drive"))
	assert_true(
		bool(
			Fixture._submit_legal(mil, Fixture._find_legal_card_action(mil, "play_directive", drive_iid)).get(
				"ok", false
			)
		)
	)
	Fixture._drain_pending(mil)
	var mil_view: Dictionary = mil.get_player_view(0)
	var conscript := _find_card_by_card_id(mil_view, "conscript_token")
	assert_false(conscript.is_empty(), "Conscript token visible")
	var conscript_profile := UiCardPresentation.token_profile(conscript, slice_content)
	assert_true(bool(conscript_profile.get("launch_token", false)))
	assert_eq(conscript_profile.get("flags", []), ["cannot_block", "must_attack"])
	var conscript_widget := UiCardWidget.new()
	conscript_widget.configure(
		conscript, {}, int(conscript.get("instance_id", 0)), UiCardWidget.Mode.ZOOM, {"content": slice_content}
	)
	assert_true(conscript_widget.tooltip_text.contains("Cannot block"), "Conscript cannot block tooltip")
	assert_true(conscript_widget.tooltip_text.contains("Must attack if able"), "Conscript must attack tooltip")
	conscript_widget.free()
	# Industry real engine state: Foreman +1/+1 counter presentation.
	var ind = (
		Fixture
		. _new_engine(
			slice,
			{
				"p1_faction": "industry",
				"p2_faction": "military",
				"p1_leader": Fixture._leader_runtime(slice, "ind_l_foreman_kessler"),
			}
		)
	)
	assert_true(Fixture._start_to_development(ind))
	Fixture._give_resources(ind, 0, "industry")
	var ind_leader_actions := Fixture._legal_actions_of(ind, "deploy_leader")
	assert_true(bool(Fixture._submit_legal(ind, ind_leader_actions[0]).get("ok", false)))
	Fixture._drain_pending(ind)
	var ind_leader_iid := int(ind.state.get_player(0).get("leader", {}).get("instance_id", -1))
	var worker := Fixture._spawn_on_battlefield(
		ind, 0, Fixture._unit_runtime("slice_ui_worker", "industry", 1, 1), true, false
	)
	var invest: Dictionary = {}
	for raw_ability_action in Fixture._legal_actions_of(ind, "activate_ability"):
		var ability_action: Dictionary = raw_ability_action
		var ability_payload: Dictionary = ability_action.get("payload", {})
		if int(ability_payload.get("instance_id", -1)) != ind_leader_iid:
			continue
		for raw_target in ability_payload.get("targets", []):
			if raw_target is Dictionary and int((raw_target as Dictionary).get("instance_id", -1)) == worker:
				invest = ability_action
	if invest.is_empty():
		invest = Fixture._find_legal_ability(ind, ind_leader_iid)
	assert_true(not invest.is_empty(), "Foreman counter ability legal")
	assert_true(bool(Fixture._submit_legal(ind, invest).get("ok", false)))
	Fixture._drain_pending(ind)
	var ind_view: Dictionary = ind.get_player_view(0)
	var ind_cards: Dictionary = UiBoardView.card_lookup(ind_view)
	var worker_card: Dictionary = ind_cards.get(str(worker), {})
	assert_true(
		UiCardPresentation.status_badges(worker_card).any(
			func(b): return str((b as Dictionary).get("kind", "")) == "counter"
		),
		"+1/+1 counter badge present"
	)
	assert_true(
		UiBoardView.detail_text(ind_view, ind_cards, slice_content, worker, -1).contains("+1/+1 x1"),
		"+1/+1 counter detail"
	)
	# Keyword reminders for all 13 launch keywords and every slice literal keyword card.
	var defs := UiKeywordReminder.load_registry_definitions()
	for keyword_id in UiKeywordReminder.launch_ids():
		assert_true(defs.has(keyword_id), "keyword reminder definition %s" % keyword_id)
		assert_false(
			UiKeywordReminder.reminder_text(keyword_id, 1, slice_content).is_empty(), "reminder text %s" % keyword_id
		)
	assert_eq(UiKeywordReminder.all_launch_lines(slice_content).size(), 13, "all 13 launch reminders")
	for card_id in [
		"gov_u_tax_assessor",
		"mil_u_breach_column",
		"ind_u_line_crew",
		"com_u_collection_agent",
		"und_u_grave_runner",
	]:
		var card_def: Dictionary = slice_content["cards_by_id"][card_id]
		assert_eq(UiCardPresentation.keyword_labels(card_def).size(), 2, "%s has two keyword labels" % card_id)
		var tooltip := UiCardPresentation.card_tooltip(card_def, card_def, slice_content)
		for raw_ref in card_def.get("keywords", []):
			var kid := str((raw_ref as Dictionary).get("id", ""))
			assert_true(
				tooltip.contains(UiKeywordReminder.definition(kid, slice_content).get("name", "")),
				"%s reminder in tooltip" % kid
			)
	for plain_id in [
		"gov_x_enforcement_order",
		"gov_l_magistrate_aldous",
		"mil_l_marshal_vane",
		"mil_x_conscription_drive",
		"ind_l_foreman_kessler",
		"com_l_sera_quill",
		"und_l_broker_vex",
		"gov_d_civic_ledger",
		"mil_d_field_discipline",
		"und_d_street_network",
	]:
		var plain_def: Dictionary = slice_content["cards_by_id"].get(
			plain_id, slice_content["leaders_by_id"].get(plain_id, slice_content["doctrines_by_id"].get(plain_id, {}))
		)
		assert_false(plain_def.is_empty(), "slice plain entry %s exists" % plain_id)
		assert_false(str(plain_def.get("rules_text", "")).is_empty(), "plain entry renders rules text %s" % plain_id)


func test_slice_decision_modals_cost_components_and_hidden_info_fail_closed() -> void:
	var slice_content: Dictionary = SliceProxyScript.content()
	var all_components := (
		UiPresenter
		. friendly_cost_components(
			[
				{"type": "resources", "generic": 1, "pips": {"military": 2}},
				{"type": "commit", "target": "self_unit"},
				{"type": "sacrifice", "target": "other_unit"},
				{"type": "discard", "amount": 1},
				{"type": "exile", "amount": 1},
				{"type": "lose_life", "amount": 1},
				{"type": "spend_counter", "counter": "leverage", "amount": 2},
				{"type": "remove_counter", "counter": "+1/+1", "amount": 2},
			]
		)
	)
	assert_eq(all_components.size(), 8, "all 8 cost components have UI labels")
	var decisions := [
		{
			"decision_id": 1,
			"kind": "choose_cards",
			"seat": 0,
			"prompt": "Choose a slice card",
			"options":
			[
				{"instance_id": 11, "name": "Tax Assessor", "label": "Tax Assessor", "zone": "hand"},
				{"instance_id": 12, "name": "Line Crew", "label": "Line Crew", "zone": "battlefield"},
			],
			"min": 1,
			"max": 1,
			"optional": false,
			"legal_responses": [{"instance_ids": [11]}, {"instance_ids": [12]}],
		},
		{
			"decision_id": 2,
			"kind": "choose_mode",
			"seat": 0,
			"prompt": "Choose a mode",
			"options":
			[{"option_id": "mode_0", "label": "Create Citizen"}, {"option_id": "mode_1", "label": "Gain Leverage"}],
			"legal_responses": [{"option_id": "mode_0"}, {"option_id": "mode_1"}],
		},
		{
			"decision_id": 3,
			"kind": "choose_targets",
			"seat": 0,
			"prompt": "Pin target opposing unit",
			"options":
			[
				{"option_id": "target_0", "target": {"instance_id": 21}, "label": "Breach Column"},
				{"option_id": "target_1", "target": {"seat": 1}, "label": "Opponent"},
			],
			"min": 1,
			"max": 1,
			"legal_responses": [{"targets": [{"instance_id": 21}]}, {"targets": [{"seat": 1}]}],
		},
		{
			"decision_id": 4,
			"kind": "confirm",
			"seat": 0,
			"prompt": "Move up to 1 +1/+1 counters between this unit and another friendly unit?",
			"options": [{"option_id": "yes", "label": "Yes"}, {"option_id": "no", "label": "No"}],
			"legal_responses": [{"accepted": true}, {"accepted": false}],
		},
		{
			"decision_id": 5,
			"kind": "pay_cost",
			"seat": 0,
			"prompt": "Exert this unit to create 1 1/1 Citizen tokens?",
			"cost":
			[
				{"type": "resources", "generic": 1, "pips": {"military": 2}},
				{"type": "commit", "target": "self_unit"},
				{"type": "sacrifice", "target": "other_unit"},
				{"type": "discard", "amount": 1},
				{"type": "exile", "amount": 1},
				{"type": "lose_life", "amount": 1},
				{"type": "spend_counter", "counter": "leverage", "amount": 2},
				{"type": "remove_counter", "counter": "+1/+1", "amount": 2},
			],
			"options": [{"option_id": "pay", "label": "Pay cost"}, {"option_id": "decline", "label": "Decline"}],
			"legal_responses": [{"pay": true}, {"pay": false}],
		},
		{
			"decision_id": 6,
			"kind": "order_items",
			"seat": 0,
			"prompt": "Order your triggers",
			"options":
			[
				{"option_id": "trigger_0", "item_index": 0, "label": "Muster 2"},
				{"option_id": "trigger_1", "item_index": 1, "label": "Assess 1"},
			],
			"legal_responses": [{"order": [0, 1]}, {"order": [1, 0]}],
		},
	]
	for raw_decision in decisions:
		var decision: Dictionary = raw_decision
		var view := {
			"viewer_seat": 0,
			"active_seat": 0,
			"phase": 3,
			"turn_number": 2,
			"rules_mode": "reset",
			"pending_decision": {},
			"pending_decisions": [decision],
			"you": {"seat": 0, "name": "You", "life": 24, "zones": {"hand": {"count": 0, "cards": []}}},
			"players":
			[
				{"seat": 0, "name": "You", "life": 24},
				{"seat": 1, "name": "Opponent", "life": 24},
			],
			"game_over": false,
		}
		var model := UiDecisionModal.modal_model(view, 0, {}, slice_content)
		assert_true(
			bool(model.get("visible", false)) and bool(model.get("owner", false)),
			"%s modal owner visible" % str(decision.get("kind", ""))
		)
		assert_eq(
			(model.get("entries", []) as Array).size(),
			(decision.get("legal_responses", []) as Array).size(),
			"%s entries" % str(decision.get("kind", ""))
		)
	var pay_model := (
		UiDecisionModal
		. modal_model(
			{
				"viewer_seat": 0,
				"active_seat": 0,
				"phase": 3,
				"turn_number": 2,
				"rules_mode": "reset",
				"pending_decision": {},
				"pending_decisions": [decisions[4]],
				"you": {"seat": 0, "name": "You", "life": 24, "zones": {"hand": {"count": 0, "cards": []}}},
				"players": [{"seat": 0, "name": "You", "life": 24}, {"seat": 1, "name": "Opponent", "life": 24}],
				"game_over": false,
			},
			0,
			{},
			slice_content
		)
	)
	assert_eq((pay_model.get("cost_lines", []) as Array).size(), 8, "pay_cost modal renders all cost components")
	assert_true(
		str(((pay_model.get("entries", []) as Array)[0] as Dictionary).get("label", "")).contains("Pay"),
		"pay entry label"
	)
	# Real engine Assemble pay_cost decision + opponent hidden-info fail-closed.
	var slice: Dictionary = Fixture._load_dev()
	var crew_engine = Fixture._new_engine(slice, {"p1_faction": "industry", "p2_faction": "military"})
	assert_true(Fixture._start_to_development(crew_engine))
	var crew_iid := Fixture._give_card_to_hand(crew_engine, 0, Fixture._card_runtime(slice, "ind_u_line_crew"))
	Fixture._give_resources(crew_engine, 0, "industry")
	assert_true(
		bool(
			(
				Fixture
				. _submit_legal(crew_engine, Fixture._find_legal_card_action(crew_engine, "deploy_unit", crew_iid))
				. get("ok", false)
			)
		)
	)
	Fixture._drain_pending(crew_engine)
	Fixture._force_ready(crew_engine, crew_iid)
	var trigger_events: Array = []
	TriggerSystem.trigger_event(crew_engine, "turn_started", [0], {"active_seat": 0}, trigger_events)
	var owner_view: Dictionary = crew_engine.get_player_view(0)
	var opponent_view: Dictionary = crew_engine.get_player_view(1)
	var owner_model := UiDecisionModal.modal_model(owner_view, 0, {}, slice_content)
	assert_eq(str(owner_model.get("kind", "")), "pay_cost", "real Assemble decision modal kind")
	var owner_cost_lines: Array = owner_model.get("cost_lines", []) as Array
	assert_eq(owner_cost_lines.size(), 1, "real Assemble modal has one cost line")
	assert_true(str(owner_cost_lines[0]).contains("Exert"), "real Assemble modal shows Exert cost")
	var opponent_model := UiDecisionModal.modal_model(opponent_view, 1, {}, slice_content)
	assert_true(bool(opponent_model.get("neutral", false)), "opponent modal is neutral")
	assert_false(bool(opponent_model.get("owner", true)))
	assert_false(str(opponent_model.get("prompt", "")).contains("Exert"), "opponent modal hides prompt/cost")
	assert_true((opponent_model.get("entries", []) as Array).is_empty(), "opponent modal offers no responses")
	var owner_decision: Dictionary = (owner_view.get("pending_decisions", []) as Array)[0] as Dictionary
	var opponent_lines := "\n".join(UiBoardView.pending_lines(owner_decision, opponent_view, 1))
	assert_true(opponent_lines.contains("Waiting for opponent"), "opponent pending lines neutral")
	assert_false(opponent_lines.contains("Exert"), "opponent pending lines hide cost")
	assert_true(
		UiChoiceModals.decision_response_entries(opponent_view, 1).is_empty(), "non-owner gets no response entries"
	)
	assert_false(
		str(UiDecisionModal.opponent_notice(opponent_view, 1).get("text", "")).contains("Exert"), "neutral notice safe"
	)


func test_slice_combat_preview_initiative_and_elimination_displays() -> void:
	var slice_content: Dictionary = SliceProxyScript.content()
	var keywords_by_id: Dictionary = slice_content.get("keywords_by_id", {})
	var attacker_def: Dictionary = slice_content["cards_by_id"]["mil_u_breach_column"]
	var blocker_def: Dictionary = slice_content["leaders_by_id"]["mil_l_marshal_vane"]
	var attacker := ContentRuntimeScript.card_def_to_runtime(attacker_def, keywords_by_id)
	var blocker := ContentRuntimeScript.leader_def_to_runtime(blocker_def, keywords_by_id)
	attacker["instance_id"] = 900
	attacker["zone"] = "battlefield"
	attacker["power"] = 6
	attacker["base_power"] = 3
	attacker["toughness"] = 2
	blocker["instance_id"] = 901
	blocker["zone"] = "battlefield"
	blocker["power"] = 3
	blocker["base_power"] = 3
	blocker["toughness"] = 3
	var pending := {
		"type": "combat",
		"step": "resolve",
		"attacker_seat": 0,
		"declarations": [{"instance_id": 900, "target_seat": 1}],
		"blockers": [{"blocker_instance_id": 901, "attacker_instance_id": 900, "defender_seat": 1}],
		"pending_defenders": [],
	}
	var cards := {"900": attacker, "901": blocker}
	var view := {
		"viewer_seat": 0,
		"active_seat": 0,
		"rules_mode": "reset",
		"pending_decision": pending,
		"players":
		[
			{"seat": 0, "name": "You", "life": 24, "counters": {"ward": 0}, "ward": 0},
			{"seat": 1, "name": "Opponent", "life": 24, "counters": {"ward": 1}, "ward": 1},
		],
		"you": {"seat": 0, "name": "You", "life": 24},
		"game_over": false,
	}
	var previews := UiCombatUI.combat_preview(pending, cards, {}, view)
	var preview: Dictionary = previews["900"]
	assert_eq(int(preview.get("attacker_power", -1)), 6)
	assert_eq(int(preview.get("breakthrough", -1)), 1, "Breakthrough 1 from slice card")
	assert_eq(int(preview.get("blocker_vigil", -1)), 1, "Vigil -1 from Marshal Vane block trigger")
	assert_eq(int(preview.get("player_damage", -1)), 1, "Breakthrough capped excess to player")
	assert_eq(int(preview.get("ward_absorbed", -1)), 1, "Ward absorbs breakthrough damage")
	assert_eq(int(preview.get("life_damage", -1)), 0, "Ward fully absorbs 1")
	var lines := UiCombatUI._combat_preview_lines(pending, cards, {}, view)
	assert_true("\n".join(lines).contains("Breakthrough 1"), "preview line shows Breakthrough")
	assert_true("\n".join(lines).contains("Vigil -1"), "preview line shows Vigil")
	assert_true("\n".join(lines).contains("Ward absorbs 1"), "preview line shows Ward absorption")
	# Initiative from a real slice proxy match: second seat gets +1 temporary capacity at S3.
	var built: Dictionary = (
		SliceProxyScript
		. build_match_config(
			[
				{"faction": "government", "name": "P0"},
				{"faction": "military", "name": "P1"},
			],
			777,
			0,
			slice_content
		)
	)
	assert_true(bool(built.get("ok", false)), "proxy match config for initiative")
	var engine = GameEngineScript.create_match(built["config"])
	assert_true(
		bool(engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	)
	var steps := 0
	while steps < 20 and not (int(engine.state.active_seat) == 1 and int(engine.state.phase) == GameState.Phase.START):
		var result: Dictionary = engine.submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": int(engine.state.active_seat),
				"type": "end_phase",
				"payload": {}
			}
		)
		if not bool(result.get("ok", false)):
			break
		steps += 1
	assert_eq(int(engine.state.active_seat), 1, "reached P1 turn in slice proxy match")
	var p1_view: Dictionary = engine.get_player_view(1)
	var indicator := UiCounterBadges.initiative_indicator(p1_view, 1, slice_content["formats"]["standard"])
	assert_true(bool(indicator.get("visible", false)), "initiative indicator visible in reset view")
	assert_true(bool(indicator.get("active", false)), "initiative bonus active on P1 turn")
	assert_true(str(indicator.get("text", "")).contains("your +1 temporary primary bonus"), "initiative active text")
	assert_true(str(indicator.get("tooltip", "")).contains("temporary capacity"), "initiative tooltip")
	# Elimination display derived from a projected slice-style player view.
	var eliminated_player := {
		"seat": 1,
		"name": "Opponent",
		"status": 1,
		"life": 0,
		"counters": {},
		"zones": {},
		"turn": {},
	}
	var cleanup := UiCounterBadges.elimination_summary(eliminated_player)
	assert_true(bool(cleanup.get("eliminated", false)) and bool(cleanup.get("cleanup", false)))
	assert_true(str(cleanup.get("text", "")).contains("ELIMINATED"))
	assert_true(str(cleanup.get("tooltip", "")).contains("pending decisions"))
	var elim_badges := UiCounterBadges.display_badges(eliminated_player)
	assert_true(elim_badges.any(func(b): return str((b as Dictionary).get("id", "")) == "elimination"))
