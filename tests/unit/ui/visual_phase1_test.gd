extends "res://tests/framework/test_case.gd"
## Visual Phase 1 slice tests: token/theme/font wiring, 5:7 card geometry,
## neutral Charter Seal + Charter Line wiring, and Ledger & Lever pacing helpers.
## Pure/headless presentation checks only; no core rules computations.

const UiTheme = preload("res://src/ui/theme.gd")
const UiTokensScript = preload("res://src/ui/ui_tokens.gd")
const UiCardLayout = preload("res://src/ui/card_layout.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiCharterSeal = preload("res://src/ui/charter_seal.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiMotion = preload("res://src/ui/ui_motion.gd")
const UiArenaView = preload("res://src/ui/arena_view.gd")


func _approx(a: float, b: float, tolerance: float = 0.002) -> bool:
	return absf(a - b) <= tolerance


func test_theme_wires_palette_tokens_and_ofl_fonts() -> void:
	assert_eq(UiTheme.BG_DEEP, UiTokensScript.MATERIAL_SOOT)
	assert_eq(UiTheme.BG_PANEL, UiTokensScript.MATERIAL_GRAPHITE)
	assert_eq(UiTheme.AMBER, UiTokensScript.MATERIAL_BRASS)
	assert_eq(UiTheme.AMBER_BRIGHT, UiTokensScript.MATERIAL_BRASS_LIGHT)
	assert_eq(UiTheme.EMBER, UiTokensScript.MATERIAL_EMBER)
	assert_eq(UiTheme.TEXT, UiTokensScript.SURFACE_INKWELL_TEXT)
	assert_eq(UiTheme.INK, UiTokensScript.SURFACE_INK)
	assert_eq(UiTheme.GREEN, UiTokensScript.SEMANTIC_READY)
	assert_eq(UiTheme.RED, UiTokensScript.SEMANTIC_DANGER)
	assert_eq(UiTheme.TEAL, UiTokensScript.SEMANTIC_WARD)
	assert_eq(UiTheme.TEXT_DIM, UiTokensScript.MATERIAL_STEEL)
	var roles := {
		"heading": ["Barlow Condensed", UiTokensScript.FONT_BARLOW_CONDENSED_SEMIBOLD_FILE],
		"heading_bold": ["Barlow Condensed", UiTokensScript.FONT_BARLOW_CONDENSED_BOLD_FILE],
		"body": ["IBM Plex Sans", UiTokensScript.FONT_IBM_PLEX_SANS_REGULAR_FILE],
		"body_semibold": ["IBM Plex Sans", UiTokensScript.FONT_IBM_PLEX_SANS_SEMIBOLD_FILE],
		"mono": ["IBM Plex Mono", UiTokensScript.FONT_IBM_PLEX_MONO_MEDIUM_FILE],
		"mono_semibold": ["IBM Plex Mono", UiTokensScript.FONT_IBM_PLEX_MONO_SEMIBOLD_FILE],
		"serif": ["Source Serif 4", UiTokensScript.FONT_SOURCE_SERIF_4_SEMIBOLD_FILE],
		"serif_italic": ["Source Serif 4", UiTokensScript.FONT_SOURCE_SERIF_4_SEMIBOLD_ITALIC_FILE],
	}
	var fonts_present := true
	for role in roles.keys():
		var entry: Array = roles[role]
		if not ResourceLoader.exists(str(entry[1])):
			fonts_present = false
			continue
		var font := UiTheme.font_role(str(role))
		assert_true(font != null, "%s font loads" % str(role))
		assert_true(font.get_font_name().contains(str(entry[0])), "%s font family" % str(role))
	var theme := UiTheme.make_theme()
	assert_eq(theme.default_font_size, 14)
	assert_true(theme.has_stylebox("panel", "DecisionDocket"))
	assert_true(theme.has_stylebox("panel", "GameOverPanel"))
	assert_true(theme.has_stylebox("normal", "PrimaryButton"))
	assert_eq(theme.get_color("font_color", "PrimaryButton"), UiTheme.INK)
	if fonts_present:
		assert_true(theme.default_font.get_font_name().contains("IBM Plex Sans"))
		assert_true(theme.get_font("font", "Button").get_font_name().contains("Barlow Condensed"))
	var heading := UiTheme.label_heading("HAND", 10, UiTheme.TEXT)
	var serif := UiTheme.label_serif("IRON CHARTER", 20, UiTheme.TEXT)
	var mono := UiTheme.label_mono("TURN 3", 16, UiTheme.TEXT)
	if fonts_present:
		assert_true(heading.get_theme_font("font").get_font_name().contains("Barlow Condensed"))
		assert_true(serif.get_theme_font("font").get_font_name().contains("Source Serif 4"))
		assert_true(mono.get_theme_font("font").get_font_name().contains("IBM Plex Mono"))
	heading.free()
	serif.free()
	mono.free()


func test_card_layout_5_7_and_8_7_aperture_zones() -> void:
	assert_eq(UiCardLayout.DESIGN_SIZE, Vector2(500, 700))
	assert_true(_approx(UiCardLayout.CARD_ASPECT, 5.0 / 7.0, 0.00001))
	for kind in ["unit", "infrastructure", "directive", "operation", "leader", "doctrine", "token", ""]:
		var art := UiCardLayout.art_units(kind)
		assert_true(_approx(art.size.x / art.size.y, 8.0 / 7.0, 0.001), "%s art aperture is 8:7" % kind)
		assert_true(art.position.x >= 0.0 and art.position.y >= 0.0, "%s art inside face" % kind)
		assert_true(art.end.x <= 500.0 and art.end.y <= 700.0, "%s art right/bottom inside face" % kind)
	var zones := UiCardLayout.design_zones("unit", true)
	var type_band: Rect2 = zones["type_band"]
	var well: Rect2 = zones["text_well"]
	var pt: Rect2 = zones["pt"]
	var rail: Rect2 = zones["status_rail"]
	assert_true(type_band.end.y <= well.position.y, "type band sits above text well")
	assert_true(well.end.y <= pt.position.y, "text well sits above P/T plaque")
	assert_false(UiCardLayout.rects_overlap(well, pt), "text well and P/T do not overlap")
	assert_false(UiCardLayout.rects_overlap(pt, rail), "status rail avoids P/T plaque")
	var tall_well: Rect2 = zones["footer_seal"]
	assert_true(tall_well.position.y >= 620.0, "footer seal sits in the footer band")
	var non_unit := UiCardLayout.design_zones("directive", false)
	assert_true((non_unit["text_well"] as Rect2).size.y > well.size.y, "non-units use the taller text well")
	var face := Rect2(Vector2(10, 20), Vector2(92, 129))
	var scaled := UiCardLayout.zones_for_face(face, "unit", true)
	var scaled_art: Rect2 = scaled["art"]
	assert_true(_approx(scaled_art.size.x / scaled_art.size.y, 8.0 / 7.0, 0.002))
	assert_true(face.encloses(scaled_art), "scaled art stays inside face rect")
	var scaled_well: Rect2 = scaled["text_well"]
	assert_true(face.encloses(scaled_well), "scaled well stays inside face rect")
	var cost_no_generic := UiCardLayout.cost_rail_units(0, ["industry", "military"])
	assert_eq(cost_no_generic.size(), 2)
	assert_eq(cost_no_generic[0].get("kind", ""), "pip")
	assert_eq(cost_no_generic[0].get("center", Vector2.ZERO), Vector2(48, 52))
	assert_eq(cost_no_generic[1].get("center", Vector2.ZERO), Vector2(100, 52))
	var cost_generic := UiCardLayout.cost_rail_units(2, ["government"])
	assert_eq(cost_generic.size(), 2)
	assert_eq(cost_generic[0].get("kind", ""), "generic")
	assert_eq(cost_generic[0].get("center", Vector2.ZERO), Vector2(54, 52))
	assert_eq(cost_generic[0].get("radius", 0.0), 28.0)
	assert_eq(str(cost_generic[0].get("text", "")), "2")
	assert_eq(cost_generic[1].get("center", Vector2.ZERO), Vector2(112, 52))
	assert_eq(UiCardLayout.cost_rail_units(0, []).size(), 0)
	var many_pips: Array = []
	for i in range(12):
		many_pips.append("industry")
	assert_eq(UiCardLayout.cost_rail_units(0, many_pips).size(), UiCardLayout.MAX_COST_PIPS)
	assert_eq(UiCardLayout.tier_level({"tier": "tier_2"}), 2)
	assert_eq(UiCardLayout.tier_level({}, {"tier": "tier_3"}), 3)
	assert_eq(UiCardLayout.tier_level({}), 1)
	assert_eq(UiCardLayout.tier_level({"tier": "not_a_tier"}), 1)
	assert_true(UiCardLayout.is_vellum_kind("directive"))
	assert_true(UiCardLayout.is_vellum_kind("doctrine"))
	assert_false(UiCardLayout.is_vellum_kind("unit"))


func test_card_widget_mode_sizes_and_rects_are_5_7() -> void:
	var modes := [
		UiCardWidget.Mode.BATTLEFIELD,
		UiCardWidget.Mode.HAND,
		UiCardWidget.Mode.ZOOM,
		UiCardWidget.Mode.MINI,
		UiCardWidget.Mode.COMMAND,
		UiCardWidget.Mode.PILE,
	]
	assert_eq(UiCardWidget.base_size_for_mode(UiCardWidget.Mode.ZOOM), Vector2(400, 560))
	for mode in modes:
		var base := UiCardWidget.base_size_for_mode(mode)
		assert_true(_approx(base.x / base.y, 5.0 / 7.0, 0.01), "%s base size is 5:7" % UiCardWidget.mode_key(mode))
	var card := {
		"instance_id": 42,
		"card_id": "gov_u_tax_assessor",
		"name": "Tax Assessor",
		"kind": "unit",
		"factions": ["government"],
		"cost": {"generic": 1, "pips": {"government": 1}},
		"power": 1,
		"toughness": 2,
		"ready": true,
	}
	var widget := UiCardWidget.new()
	for mode in modes:
		widget.configure(card, {"rules_text": "Muster 2.", "tier": "tier_1"}, 42, mode, {})
		assert_eq(widget.custom_minimum_size, UiCardWidget.base_size_for_mode(mode))
		widget.size = widget.custom_minimum_size
		if mode == UiCardWidget.Mode.ZOOM:
			assert_eq(widget.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		if mode == UiCardWidget.Mode.PILE or mode == UiCardWidget.Mode.MINI:
			assert_eq(widget.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		if mode == UiCardWidget.Mode.ZOOM or mode == UiCardWidget.Mode.PILE or mode == UiCardWidget.Mode.MINI:
			continue
		var rect: Rect2 = widget.call("_card_rect")
		assert_true(
			_approx(rect.size.x / rect.size.y, 5.0 / 7.0, 0.01), "%s draw rect is 5:7" % UiCardWidget.mode_key(mode)
		)
		assert_true(widget.size.x >= rect.size.x and widget.size.y >= rect.size.y)
	widget.configure(card, {}, 42, UiCardWidget.Mode.HAND, {"scale": 1.5})
	assert_eq(widget.custom_minimum_size, UiCardWidget.base_size_for_mode(UiCardWidget.Mode.HAND) * 1.5)
	widget.configure(card, {}, 42, UiCardWidget.Mode.BATTLEFIELD, {"hidden": true})
	assert_eq(widget.tooltip_text, "", "hidden cards never expose tooltip/name")
	widget.configure(card, {}, 42, UiCardWidget.Mode.BATTLEFIELD, {"face_down": true})
	assert_eq(widget.tooltip_text, "", "face-down cards never expose tooltip/name")
	widget.free()


func test_charter_seal_neutral_five_sockets_and_arena_wiring() -> void:
	assert_eq(UiCharterSeal.SOCKET_COUNT, 5)
	var angles := UiCharterSeal.socket_angles()
	assert_eq(angles.size(), 5)
	for i in range(1, angles.size()):
		assert_true(_approx(angles[i] - angles[i - 1], deg_to_rad(UiCharterSeal.SOCKET_SPACING_DEG), 0.0001))
	var points := UiCharterSeal.socket_points(Vector2(100, 100), 40.0)
	assert_eq(points.size(), 5)
	for point in points:
		assert_true(_approx(point.distance_to(Vector2(100, 100)), 40.0, 0.001), "equal-radius sockets")
	assert_ne(points[0], points[1])
	var seal := UiCharterSeal.new()
	seal.configure(4)
	assert_eq(seal.turn_number, 4)
	seal.free()
	var p0 := {
		"seat": 0,
		"name": "You",
		"status": 0,
		"primary_faction": "government",
		"life": 24,
		"counters": {},
		"resources": {"government": {"capacity": 1, "available": 1}},
		"turn": {"has_processed": false, "doctrine_activated": false},
		"zones": {},
	}
	var p1 := p0.duplicate(true)
	p1["seat"] = 1
	p1["name"] = "Opponent"
	p1["primary_faction"] = "military"
	var view := {
		"viewer_seat": 0,
		"active_seat": 0,
		"phase": 5,
		"turn_number": 3,
		"rules_mode": "reset",
		"game_over": false,
		"pending_decision": {},
		"pending_decisions": [],
		"players": [p0, p1],
		"you": p0,
	}
	var arena := UiArenaView.new()
	arena.update_view(view, {}, {}, 0, -1, -1, [], {}, {}, false)
	assert_true(arena._charter_seal != null, "Charter Line has a neutral Charter Seal")
	assert_eq(arena._charter_seal.turn_number, 3)
	assert_eq(arena._step_nodes.size(), 6, "Charter Line shows all six phases")
	assert_eq(arena._turn_label.text, "TURN 3")
	assert_eq(arena._turn_lamp.color, UiPresenter.faction_color("government"))
	assert_eq(arena._play_zone_label.text, "DROP TO PLAY")
	var active_panel: PanelContainer = arena._step_nodes[4]["panel"]
	var active_style := active_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(active_style.bg_color, UiTokensScript.MATERIAL_EMBER, "active phase node is ember-lit")
	var done_panel: PanelContainer = arena._step_nodes[3]["panel"]
	var done_style := done_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_ne(done_style.bg_color, active_style.bg_color, "done phase node is distinct")
	var upcoming_panel: PanelContainer = arena._step_nodes[5]["panel"]
	var upcoming_style := upcoming_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_ne(upcoming_style.bg_color, active_style.bg_color)
	# Active-side lamp follows the active seat's faction, not the center seal.
	var view_p1 := view.duplicate(true)
	view_p1["active_seat"] = 1
	arena.update_view(view_p1, {}, {}, 0, -1, -1, [], {}, {}, false)
	assert_eq(arena._turn_lamp.color, UiPresenter.faction_color("military"))
	arena.free()


func test_motion_pacing_and_reduced_motion_helpers() -> void:
	assert_eq(UiMotion.max_batch_duration(1.0), 1.1)
	assert_eq(UiMotion.max_batch_duration(2.0), 0.55)
	assert_eq(UiMotion.max_batch_duration(4.0), 0.55)
	assert_eq(UiMotion.max_batch_duration(0.0), 0.0)
	assert_eq(UiMotion.paced_duration(0.4, 1.0), 0.4)
	assert_eq(UiMotion.paced_duration(0.4, 2.0), 0.2)
	assert_eq(UiMotion.paced_duration(0.4, 0.0), 0.0)
	assert_eq(UiMotion.paced_duration(0.0, 1.0), 0.0)
	assert_false(UiMotion.reduced_motion(), "reduced motion defaults off")
	var plan := UiMotion.plan_feedback(
		[{"type": "phase_changed", "actor": 0, "payload": {"from_phase": 4, "to_phase": 5}}], 0
	)
	assert_eq(plan.size(), 1)
	assert_eq(str(plan[0].get("kind", "")), "phase")
	assert_eq(int(plan[0].get("to_phase", -1)), 5)
	var widgets := [
		UiTheme.label_heading("H", 10, UiTheme.TEXT),
		UiTheme.label_serif("S", 18, UiTheme.TEXT),
		UiTheme.label_mono("12", 10, UiTheme.TEXT),
	]
	for node in widgets:
		assert_true((node as Control) != null)
		node.free()
	assert_eq(UiCardPresentation.kind_display("unit"), "UNIT")
