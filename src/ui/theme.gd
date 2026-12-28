class_name UiTheme
extends RefCounted
## Black-Plate Charter Table theme (tokens + OFL typography), no rules.
## Palette/typography are sourced from the generated UiTokens (Phase 0).

const UiTokensScript = preload("res://src/ui/ui_tokens.gd")

const BG_DEEP := UiTokensScript.MATERIAL_SOOT
const BG_PANEL := UiTokensScript.MATERIAL_GRAPHITE
const BG_PANEL_LIGHT := Color("#1d2530")
const BG_INSET := Color("#0d1117")
const BORDER := Color("#3a4452")
const BORDER_SOFT := Color("#242c37")
const TEXT := UiTokensScript.SURFACE_INKWELL_TEXT
const TEXT_MUTED := Color("#a7b0bd")
const TEXT_DIM := UiTokensScript.MATERIAL_STEEL
const AMBER := UiTokensScript.MATERIAL_BRASS
const AMBER_BRIGHT := UiTokensScript.MATERIAL_BRASS_LIGHT
const GOLD := UiTokensScript.MATERIAL_BRASS_LIGHT
const EMBER := UiTokensScript.MATERIAL_EMBER
const EMBER_LIGHT := UiTokensScript.MATERIAL_EMBER_LIGHT
const TEAL := UiTokensScript.SEMANTIC_WARD
const GREEN := UiTokensScript.SEMANTIC_READY
const RED := UiTokensScript.SEMANTIC_DANGER
const STEEL := UiTokensScript.MATERIAL_STEEL
const INK := UiTokensScript.SURFACE_INK
const VELLUM := UiTokensScript.MATERIAL_VELLUM
const INKWELL := UiTokensScript.SURFACE_INKWELL
const INKWELL_TEXT := UiTokensScript.SURFACE_INKWELL_TEXT

static var _font_cache: Dictionary = {}
static var _missing_font_warned: Dictionary = {}


static func _load_font(path: String, role: String) -> Font:
	if _font_cache.has(path):
		var cached = _font_cache[path]
		if cached is Font:
			return cached as Font
	var loaded: Font = null
	if ResourceLoader.exists(path):
		var resource = load(path)
		if resource is Font:
			loaded = resource as Font
	if loaded == null:
		if not _missing_font_warned.has(role):
			_missing_font_warned[role] = true
			push_warning("UiTheme: font for role '%s' missing at %s; using fallback." % [role, path])
		loaded = ThemeDB.fallback_font
	_font_cache[path] = loaded
	return loaded


## Typography roles: heading, heading_bold, body, body_semibold, mono,
## mono_semibold, serif, serif_italic. Missing files fall back with one warning.
static func font_role(role: String) -> Font:
	var path := UiTokensScript.FONT_IBM_PLEX_SANS_REGULAR_FILE
	var key := "body"
	match role:
		"heading":
			path = UiTokensScript.FONT_BARLOW_CONDENSED_SEMIBOLD_FILE
			key = role
		"heading_bold":
			path = UiTokensScript.FONT_BARLOW_CONDENSED_BOLD_FILE
			key = role
		"body":
			key = role
		"body_semibold":
			path = UiTokensScript.FONT_IBM_PLEX_SANS_SEMIBOLD_FILE
			key = role
		"mono":
			path = UiTokensScript.FONT_IBM_PLEX_MONO_MEDIUM_FILE
			key = role
		"mono_semibold":
			path = UiTokensScript.FONT_IBM_PLEX_MONO_SEMIBOLD_FILE
			key = role
		"serif":
			path = UiTokensScript.FONT_SOURCE_SERIF_4_SEMIBOLD_FILE
			key = role
		"serif_italic":
			path = UiTokensScript.FONT_SOURCE_SERIF_4_SEMIBOLD_ITALIC_FILE
			key = role
		_:
			pass
	return _load_font(path, key)


static func panel_style(
	bg: Color, border: Color, radius: int = 4, border_width: int = 1, margin: int = 8
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	style.anti_aliasing = true
	return style


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14
	var body := font_role("body")
	if body != null:
		theme.default_font = body
		theme.set_font("font", "Label", body)
		theme.set_font("font", "RichTextLabel", body)
		theme.set_font("normal_font", "RichTextLabel", body)
		theme.set_font("font", "TooltipLabel", body)
		theme.set_font("font", "LineEdit", body)
		theme.set_font("font", "PopupMenu", body)
		theme.set_font("font", "CheckBox", body)
	var heading := font_role("heading")
	if heading != null:
		theme.set_font("font", "Button", heading)
	_set_panel_styles(theme)
	_set_button_styles(theme)
	_set_input_styles(theme)
	_set_scrollbar_styles(theme)
	theme.set_color("font_color", "Label", TEXT)
	theme.set_font_size("font_size", "Label", 14)
	theme.set_color("default_color", "RichTextLabel", TEXT_MUTED)
	theme.set_font_size("normal_font_size", "RichTextLabel", 13)
	theme.set_stylebox("normal", "RichTextLabel", panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))
	theme.set_stylebox("panel", "TooltipPanel", panel_style(Color(0.031, 0.04, 0.055, 0.98), AMBER, 3, 1, 6))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_font_size("font_size", "TooltipLabel", 12)
	return theme


static func apply(root: Control) -> void:
	root.theme = make_theme()


## Readability helper: choose a light or dark foreground for an arbitrary background.
static func readable_text_on(background: Color) -> Color:
	var luminance := 0.2126 * background.r + 0.7152 * background.g + 0.0722 * background.b
	if luminance > 0.55:
		return INK
	return Color(0.96, 0.96, 0.94, 1)


static func label(text: String, size: int = 14, color: Color = TEXT) -> Label:
	var label_node := Label.new()
	label_node.text = text
	label_node.add_theme_font_size_override("font_size", size)
	label_node.add_theme_color_override("font_color", color)
	return label_node


static func _label_with_role(text: String, size: int, color: Color, role: String) -> Label:
	var label_node := label(text, size, color)
	var font := font_role(role)
	if font != null:
		label_node.add_theme_font_override("font", font)
	return label_node


static func label_heading(text: String, size: int = 12, color: Color = TEXT) -> Label:
	return _label_with_role(text, size, color, "heading")


static func label_serif(text: String, size: int = 18, color: Color = TEXT) -> Label:
	return _label_with_role(text, size, color, "serif")


static func label_mono(text: String, size: int = 12, color: Color = TEXT) -> Label:
	return _label_with_role(text, size, color, "mono_semibold")


static func wrap_label(text: String, size: int = 13, color: Color = TEXT_MUTED) -> Label:
	var label_node := label(text, size, color)
	label_node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label_node


static func button(text: String, variation: String = "SecondaryButton") -> Button:
	var button_node := Button.new()
	button_node.text = text
	button_node.theme_type_variation = variation
	button_node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button_node


static func panel(variation: String = "PanelContainer") -> PanelContainer:
	var panel_node := PanelContainer.new()
	panel_node.theme_type_variation = variation
	return panel_node


static func divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = BORDER_SOFT
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return line


static func apply_faction_toggle(button_node: Button, accent: Color) -> void:
	button_node.add_theme_stylebox_override(
		"normal", _button_style(Color(0.075, 0.09, 0.115, 1), accent.darkened(0.35), 3, 8, 4)
	)
	button_node.add_theme_stylebox_override("hover", _button_style(accent.darkened(0.72), accent, 3, 8, 4))
	button_node.add_theme_stylebox_override("pressed", _button_style(accent, accent.lightened(0.35), 3, 8, 4))
	button_node.add_theme_stylebox_override(
		"hover_pressed", _button_style(accent.lightened(0.12), accent.lightened(0.5), 3, 8, 4)
	)
	button_node.add_theme_stylebox_override("focus", _button_style(Color(0, 0, 0, 0), accent.lightened(0.45), 3, 8, 4))
	button_node.add_theme_color_override("font_color", accent.lightened(0.35))
	button_node.add_theme_color_override("font_hover_color", accent.lightened(0.7))
	button_node.add_theme_color_override("font_pressed_color", INK)
	button_node.add_theme_color_override("font_hover_pressed_color", INK)
	button_node.add_theme_color_override("font_focus_color", accent.lightened(0.5))


static func _button_style(
	bg: Color, border: Color, radius: int = 3, margin_h: int = 12, margin_v: int = 5
) -> StyleBoxFlat:
	var style := panel_style(bg, border, radius, 1, 0)
	style.content_margin_left = margin_h
	style.content_margin_right = margin_h
	style.content_margin_top = margin_v
	style.content_margin_bottom = margin_v
	return style


static func _set_panel_styles(theme: Theme) -> void:
	theme.set_stylebox("panel", "Panel", panel_style(BG_PANEL, BORDER, 4, 1, 8))
	theme.set_stylebox("panel", "PanelContainer", panel_style(BG_PANEL, BORDER, 4, 1, 8))
	var top_bar := panel_style(Color(0.043, 0.052, 0.068, 0.98), Color(0.61, 0.47, 0.24, 0.55), 2, 1, 4)
	top_bar.content_margin_left = 8
	top_bar.content_margin_right = 8
	top_bar.content_margin_top = 3
	top_bar.content_margin_bottom = 3
	top_bar.border_width_top = 0
	top_bar.border_width_left = 0
	top_bar.border_width_right = 0
	var bar_panel := panel_style(Color(0.063, 0.082, 0.11, 0.98), Color(0.28, 0.33, 0.4, 0.95), 3, 1, 4)
	bar_panel.content_margin_left = 6
	bar_panel.content_margin_right = 6
	bar_panel.content_margin_top = 4
	bar_panel.content_margin_bottom = 4
	var side_bar := panel_style(Color(0.059, 0.075, 0.098, 0.98), Color(0.25, 0.3, 0.37, 0.95), 2, 1, 4)
	side_bar.content_margin_left = 4
	side_bar.content_margin_right = 6
	side_bar.content_margin_top = 3
	side_bar.content_margin_bottom = 3
	var field_panel := panel_style(Color(0.043, 0.053, 0.07, 0.96), Color(0.45, 0.35, 0.2, 0.55), 2, 1, 4)
	field_panel.content_margin_left = 6
	field_panel.content_margin_right = 6
	field_panel.content_margin_top = 4
	field_panel.content_margin_bottom = 4
	var board_mat := panel_style(Color(0.051, 0.065, 0.086, 0.94), Color(0.2, 0.235, 0.285, 0.95), 3, 1, 4)
	var support_strip := panel_style(Color(0.035, 0.044, 0.057, 0.9), Color(0.16, 0.19, 0.235, 0.85), 2, 1, 3)
	var section_lane := panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 2, 0, 2)
	var section_panel := panel_style(Color(0.055, 0.068, 0.088, 0.92), Color(0.18, 0.21, 0.255, 1), 2, 1, 2)
	var resource_chip := panel_style(Color(0.055, 0.068, 0.088, 0.95), Color(0.26, 0.3, 0.36, 1), 2, 1, 3)
	var prompt_panel := panel_style(Color(0.13, 0.09, 0.04, 0.96), EMBER, 3, 1, 6)
	var game_over := panel_style(Color(0.042, 0.05, 0.066, 0.985), AMBER, 4, 2, 16)
	game_over.border_width_top = 1
	game_over.border_color = AMBER
	var docket := panel_style(Color(0.055, 0.066, 0.086, 0.985), Color(0.7, 0.55, 0.3, 0.9), 4, 2, 12)
	var variations := {
		"CardPanel": panel_style(BG_PANEL_LIGHT, BORDER, 4, 1, 8),
		"InsetPanel": panel_style(BG_INSET, BORDER_SOFT, 3, 1, 7),
		"TopBar": top_bar,
		"BarPanel": bar_panel,
		"SideBarPanel": side_bar,
		"FieldPanel": field_panel,
		"BoardMat": board_mat,
		"SupportStrip": support_strip,
		"SectionLane": section_lane,
		"SectionPanel": section_panel,
		"ResourceChip": resource_chip,
		"ActionPanel": panel_style(Color(0.05, 0.063, 0.084, 0.98), BORDER, 3, 1, 7),
		"PromptPanel": prompt_panel,
		"SetupPanel": panel_style(Color(0.038, 0.047, 0.063, 0.988), Color(0.24, 0.28, 0.34, 1), 4, 1, 12),
		"SeatPanel": panel_style(Color(0.059, 0.072, 0.094, 0.985), Color(0.32, 0.37, 0.44, 1), 4, 1, 10),
		"GameOverPanel": game_over,
		"DecisionDocket": docket,
	}
	for key in variations.keys():
		var variation_name := str(key)
		theme.set_type_variation(variation_name, &"PanelContainer")
		theme.set_stylebox("panel", variation_name, variations[key])


static func _set_button_styles(theme: Theme) -> void:
	_apply_button_styles(
		theme,
		"Button",
		{
			"normal": _button_style(Color(0.09, 0.108, 0.137, 1), BORDER, 3, 10, 5),
			"hover": _button_style(Color(0.125, 0.148, 0.185, 1), AMBER, 3, 10, 5),
			"pressed": _button_style(Color(0.063, 0.078, 0.1, 1), EMBER, 3, 10, 5),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 3, 10, 5),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 3, 10, 5),
			"font": TEXT,
			"font_hover": AMBER_BRIGHT,
			"font_pressed": EMBER_LIGHT,
			"font_disabled": TEXT_DIM,
			"font_size": 14,
		}
	)
	_apply_button_styles(
		theme,
		"PrimaryButton",
		{
			"normal": _button_style(EMBER, EMBER_LIGHT, 3, 12, 5),
			"hover": _button_style(EMBER_LIGHT, Color(1, 0.85, 0.62, 1), 3, 12, 5),
			"pressed": _button_style(Color(0.72, 0.39, 0.13, 1), EMBER_LIGHT, 3, 12, 5),
			"disabled": _button_style(Color(0.1, 0.098, 0.086, 1), Color(0.22, 0.2, 0.16, 1), 3, 12, 5),
			"focus": _button_style(Color(0, 0, 0, 0), EMBER_LIGHT, 3, 12, 5),
			"font": INK,
			"font_hover": INK,
			"font_pressed": INK,
			"font_focus": INK,
			"font_disabled": Color(0.45, 0.42, 0.36, 1),
			"font_size": 15,
		}
	)
	_apply_button_styles(
		theme,
		"SecondaryButton",
		{
			"normal": _button_style(Color(0.098, 0.118, 0.148, 1), Color(0.32, 0.37, 0.44, 1), 3, 10, 4),
			"hover": _button_style(Color(0.13, 0.155, 0.192, 1), AMBER, 3, 10, 4),
			"pressed": _button_style(Color(0.07, 0.086, 0.11, 1), AMBER_BRIGHT, 3, 10, 4),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 3, 10, 4),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 3, 10, 4),
			"font": TEXT,
			"font_hover": AMBER_BRIGHT,
			"font_pressed": AMBER,
			"font_disabled": TEXT_DIM,
			"font_size": 14,
		}
	)
	_apply_button_styles(
		theme,
		"GhostButton",
		{
			"normal": _button_style(Color(0, 0, 0, 0), Color(0.22, 0.26, 0.32, 0.85), 2, 8, 4),
			"hover": _button_style(Color(0.09, 0.108, 0.14, 0.9), AMBER, 2, 8, 4),
			"pressed": _button_style(Color(0.055, 0.07, 0.09, 0.9), EMBER, 2, 8, 4),
			"disabled": _button_style(Color(0, 0, 0, 0), BORDER_SOFT, 2, 8, 4),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 2, 8, 4),
			"font": TEXT_MUTED,
			"font_hover": TEXT,
			"font_pressed": EMBER_LIGHT,
			"font_disabled": TEXT_DIM,
			"font_size": 13,
		}
	)
	_apply_button_styles(
		theme,
		"PileButton",
		{
			"normal": _button_style(Color(0.049, 0.059, 0.078, 0.9), Color(0.17, 0.2, 0.25, 0.95), 2, 4, 1),
			"hover": _button_style(Color(0.085, 0.1, 0.13, 0.95), Color(0.62, 0.48, 0.25, 0.95), 2, 4, 1),
			"pressed": _button_style(Color(0.04, 0.05, 0.066, 0.95), AMBER, 2, 4, 1),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 2, 4, 1),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 2, 4, 1),
			"font": TEXT,
			"font_hover": TEXT,
			"font_pressed": AMBER_BRIGHT,
			"font_disabled": TEXT_DIM,
			"font_size": 10,
		}
	)
	_apply_button_styles(
		theme,
		"ActionButton",
		{
			"normal": _button_style(Color(0.075, 0.09, 0.115, 1), Color(0.22, 0.26, 0.32, 1), 3, 10, 4),
			"hover": _button_style(Color(0.115, 0.135, 0.17, 1), AMBER, 3, 10, 4),
			"pressed": _button_style(Color(0.063, 0.078, 0.1, 1), AMBER_BRIGHT, 3, 10, 4),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 3, 10, 4),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 3, 10, 4),
			"font": TEXT,
			"font_hover": AMBER_BRIGHT,
			"font_pressed": AMBER,
			"font_disabled": TEXT_DIM,
			"font_size": 13,
		}
	)
	_apply_button_styles(
		theme,
		"DangerButton",
		{
			"normal": _button_style(Color(0.16, 0.06, 0.062, 1), Color(0.58, 0.25, 0.24, 1), 3, 10, 4),
			"hover": _button_style(Color(0.24, 0.09, 0.085, 1), RED, 3, 10, 4),
			"pressed": _button_style(Color(0.12, 0.045, 0.045, 1), RED, 3, 10, 4),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 3, 10, 4),
			"focus": _button_style(Color(0, 0, 0, 0), RED, 3, 10, 4),
			"font": Color(0.95, 0.67, 0.64, 1),
			"font_hover": Color(1, 0.84, 0.82, 1),
			"font_pressed": Color(1, 0.9, 0.88, 1),
			"font_disabled": TEXT_DIM,
			"font_size": 13,
		}
	)
	for variation_name in [
		"PrimaryButton", "SecondaryButton", "GhostButton", "PileButton", "ActionButton", "DangerButton"
	]:
		theme.set_type_variation(variation_name, &"Button")
	_apply_button_styles(
		theme,
		"OptionButton",
		{
			"normal": _button_style(Color(0.075, 0.09, 0.115, 1), Color(0.28, 0.33, 0.4, 1), 3, 9, 4),
			"hover": _button_style(Color(0.11, 0.13, 0.165, 1), AMBER, 3, 9, 4),
			"pressed": _button_style(Color(0.063, 0.078, 0.1, 1), AMBER_BRIGHT, 3, 9, 4),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 3, 9, 4),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 3, 9, 4),
			"font": TEXT,
			"font_hover": AMBER_BRIGHT,
			"font_pressed": AMBER,
			"font_disabled": TEXT_DIM,
			"font_size": 13,
		}
	)
	theme.set_stylebox("panel", "PopupMenu", panel_style(Color(0.047, 0.058, 0.078, 0.99), BORDER, 3, 1, 4))
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", AMBER_BRIGHT)
	theme.set_font_size("font_size", "PopupMenu", 13)


static func _apply_button_styles(theme: Theme, type_name: String, styles: Dictionary) -> void:
	for state_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		theme.set_stylebox(state_name, type_name, styles[state_name])
	theme.set_color("font_color", type_name, styles["font"])
	theme.set_color("font_hover_color", type_name, styles["font_hover"])
	theme.set_color("font_pressed_color", type_name, styles["font_pressed"])
	theme.set_color("font_hover_pressed_color", type_name, styles.get("font_pressed", styles["font"]))
	theme.set_color("font_focus_color", type_name, styles.get("font_focus", styles["font"]))
	theme.set_color("font_disabled_color", type_name, styles["font_disabled"])
	theme.set_font_size("font_size", type_name, int(styles["font_size"]))
	var heading := font_role("heading")
	if heading != null:
		theme.set_font("font", type_name, heading)


static func _set_input_styles(theme: Theme) -> void:
	theme.set_color("font_color", "CheckBox", TEXT)
	theme.set_color("font_hover_color", "CheckBox", AMBER_BRIGHT)
	theme.set_color("font_pressed_color", "CheckBox", AMBER)
	theme.set_color("font_disabled_color", "CheckBox", TEXT_DIM)
	theme.set_font_size("font_size", "CheckBox", 13)
	theme.set_stylebox("normal", "LineEdit", _button_style(BG_INSET, BORDER, 3, 9, 4))
	theme.set_stylebox("focus", "LineEdit", _button_style(BG_INSET, AMBER, 3, 9, 4))
	theme.set_stylebox("read_only", "LineEdit", _button_style(BG_INSET, BORDER_SOFT, 3, 9, 4))
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	theme.set_color("caret_color", "LineEdit", AMBER)
	theme.set_color("selection_color", "LineEdit", Color(0.78, 0.6, 0.3, 0.35))
	theme.set_font_size("font_size", "LineEdit", 15)


static func _set_scrollbar_styles(theme: Theme) -> void:
	var track := panel_style(Color(0.043, 0.052, 0.068, 0.85), Color(0, 0, 0, 0), 2, 0, 3)
	var grabber := panel_style(Color(0.24, 0.28, 0.34, 1), Color(0, 0, 0, 0), 2, 0, 3)
	var grabber_hover := panel_style(Color(0.38, 0.42, 0.49, 1), Color(0, 0, 0, 0), 2, 0, 3)
	var grabber_pressed := panel_style(AMBER, Color(0, 0, 0, 0), 2, 0, 3)
	for type_name in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", type_name, track)
		theme.set_stylebox("scroll_focus", type_name, track)
		theme.set_stylebox("grabber", type_name, grabber)
		theme.set_stylebox("grabber_highlight", type_name, grabber_hover)
		theme.set_stylebox("grabber_pressed", type_name, grabber_pressed)
