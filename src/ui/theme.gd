class_name UiTheme
extends RefCounted
## Dark-industrial visual theme for the Iron Charter Arena UI (no rules).

const BG_DEEP := Color(0.03, 0.035, 0.047, 1)
const BG_PANEL := Color(0.07, 0.078, 0.098, 1)
const BG_PANEL_LIGHT := Color(0.105, 0.115, 0.14, 1)
const BG_INSET := Color(0.045, 0.052, 0.066, 1)
const BORDER := Color(0.24, 0.27, 0.32, 1)
const BORDER_SOFT := Color(0.16, 0.18, 0.22, 1)
const TEXT := Color(0.88, 0.9, 0.93, 1)
const TEXT_MUTED := Color(0.62, 0.66, 0.72, 1)
const TEXT_DIM := Color(0.43, 0.47, 0.53, 1)
const AMBER := Color(0.95, 0.7, 0.32, 1)
const AMBER_BRIGHT := Color(1, 0.82, 0.46, 1)
const GOLD := Color(1, 0.8, 0.28, 1)
const TEAL := Color(0.36, 0.78, 0.76, 1)
const GREEN := Color(0.5, 0.92, 0.62, 1)
const RED := Color(0.95, 0.45, 0.42, 1)
const STEEL := Color(0.55, 0.62, 0.72, 1)
const INK := Color(0.07, 0.065, 0.055, 1)


static func panel_style(
	bg: Color, border: Color, radius: int = 8, border_width: int = 1, margin: int = 8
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
	_set_panel_styles(theme)
	_set_button_styles(theme)
	_set_input_styles(theme)
	_set_scrollbar_styles(theme)
	theme.set_color("font_color", "Label", TEXT)
	theme.set_font_size("font_size", "Label", 14)
	theme.set_color("default_color", "RichTextLabel", TEXT_MUTED)
	theme.set_font_size("normal_font_size", "RichTextLabel", 13)
	theme.set_stylebox("normal", "RichTextLabel", panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))
	theme.set_stylebox("panel", "TooltipPanel", panel_style(Color(0.04, 0.045, 0.06, 0.98), AMBER, 4, 1, 6))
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
		"normal", _button_style(Color(0.075, 0.085, 0.105, 1), accent.darkened(0.45), 6, 8, 8)
	)
	button_node.add_theme_stylebox_override("hover", _button_style(accent.darkened(0.72), accent, 6, 8, 8))
	button_node.add_theme_stylebox_override("pressed", _button_style(accent, accent.lightened(0.35), 6, 8, 8))
	button_node.add_theme_stylebox_override(
		"hover_pressed", _button_style(accent.lightened(0.12), accent.lightened(0.5), 6, 8, 8)
	)
	button_node.add_theme_stylebox_override("focus", _button_style(Color(0, 0, 0, 0), accent.lightened(0.45), 6, 8, 8))
	button_node.add_theme_color_override("font_color", accent.lightened(0.35))
	button_node.add_theme_color_override("font_hover_color", accent.lightened(0.7))
	button_node.add_theme_color_override("font_pressed_color", INK)
	button_node.add_theme_color_override("font_hover_pressed_color", INK)
	button_node.add_theme_color_override("font_focus_color", accent.lightened(0.5))


static func _button_style(
	bg: Color, border: Color, radius: int = 6, margin_h: int = 12, margin_v: int = 7
) -> StyleBoxFlat:
	var style := panel_style(bg, border, radius, 1, 0)
	style.content_margin_left = margin_h
	style.content_margin_right = margin_h
	style.content_margin_top = margin_v
	style.content_margin_bottom = margin_v
	return style


static func _set_panel_styles(theme: Theme) -> void:
	theme.set_stylebox("panel", "Panel", panel_style(BG_PANEL, BORDER, 8, 1, 10))
	theme.set_stylebox("panel", "PanelContainer", panel_style(BG_PANEL, BORDER, 8, 1, 8))
	var variations := {
		"CardPanel": panel_style(BG_PANEL_LIGHT, BORDER, 8, 1, 10),
		"InsetPanel": panel_style(BG_INSET, BORDER_SOFT, 6, 1, 8),
		"TopBar": panel_style(Color(0.052, 0.058, 0.074, 0.98), BORDER, 8, 1, 6),
		"BarPanel": panel_style(Color(0.065, 0.073, 0.092, 0.96), BORDER_SOFT, 8, 1, 6),
		"SideBarPanel": panel_style(Color(0.058, 0.066, 0.084, 0.96), BORDER_SOFT, 8, 1, 4),
		"FieldPanel": panel_style(Color(0.052, 0.06, 0.078, 0.92), Color(0.15, 0.18, 0.23, 1), 8, 1, 4),
		"BoardMat": panel_style(Color(0.048, 0.055, 0.072, 0.72), Color(0.14, 0.17, 0.22, 0.9), 8, 1, 5),
		"SupportStrip": panel_style(Color(0.032, 0.038, 0.05, 0.78), Color(0.11, 0.13, 0.17, 0.65), 6, 1, 4),
		"SectionLane": panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 0, 2),
		"SectionPanel": panel_style(Color(0.045, 0.052, 0.068, 0.9), Color(0.14, 0.16, 0.2, 1), 6, 1, 3),
		"ResourceChip": panel_style(Color(0.06, 0.07, 0.09, 0.95), Color(0.22, 0.25, 0.3, 1), 4, 1, 3),
		"ActionPanel": panel_style(Color(0.06, 0.068, 0.086, 0.98), BORDER, 8, 1, 8),
		"PromptPanel": panel_style(Color(0.16, 0.11, 0.045, 0.95), AMBER, 6, 1, 8),
		"SetupPanel": panel_style(Color(0.04, 0.046, 0.06, 0.985), Color(0.2, 0.23, 0.28, 1), 12, 1, 14),
		"SeatPanel": panel_style(Color(0.062, 0.07, 0.09, 0.98), Color(0.3, 0.34, 0.4, 1), 10, 2, 12),
		"GameOverPanel": panel_style(Color(0.055, 0.06, 0.078, 0.985), AMBER, 12, 2, 18),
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
			"normal": _button_style(Color(0.105, 0.115, 0.14, 1), BORDER, 6, 12, 7),
			"hover": _button_style(Color(0.14, 0.155, 0.185, 1), Color(0.55, 0.46, 0.3, 1), 6, 12, 7),
			"pressed": _button_style(Color(0.07, 0.077, 0.095, 1), AMBER, 6, 12, 7),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 6, 12, 7),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 6, 12, 7),
			"font": TEXT,
			"font_hover": Color(1, 0.9, 0.72, 1),
			"font_pressed": AMBER_BRIGHT,
			"font_disabled": TEXT_DIM,
			"font_size": 14,
		}
	)
	_apply_button_styles(
		theme,
		"PrimaryButton",
		{
			"normal": _button_style(Color(0.88, 0.62, 0.24, 1), Color(0.98, 0.8, 0.42, 1), 7, 14, 10),
			"hover": _button_style(Color(0.98, 0.74, 0.34, 1), Color(1, 0.9, 0.62, 1), 7, 14, 10),
			"pressed": _button_style(Color(0.72, 0.48, 0.16, 1), Color(0.98, 0.8, 0.42, 1), 7, 14, 10),
			"disabled": _button_style(Color(0.11, 0.105, 0.09, 1), Color(0.2, 0.19, 0.16, 1), 7, 14, 10),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER_BRIGHT, 7, 14, 10),
			"font": INK,
			"font_hover": INK,
			"font_pressed": INK,
			"font_focus": INK,
			"font_disabled": Color(0.45, 0.42, 0.36, 1),
			"font_size": 17,
		}
	)
	_apply_button_styles(
		theme,
		"SecondaryButton",
		{
			"normal": _button_style(Color(0.115, 0.128, 0.155, 1), Color(0.3, 0.34, 0.4, 1), 6, 12, 6),
			"hover": _button_style(Color(0.155, 0.17, 0.205, 1), AMBER, 6, 12, 6),
			"pressed": _button_style(Color(0.085, 0.095, 0.115, 1), AMBER_BRIGHT, 6, 12, 6),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 6, 12, 6),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 6, 12, 6),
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
			"normal": _button_style(Color(0, 0, 0, 0), Color(0.2, 0.23, 0.28, 0.8), 5, 10, 5),
			"hover": _button_style(Color(0.11, 0.12, 0.15, 0.9), Color(0.45, 0.4, 0.3, 1), 5, 10, 5),
			"pressed": _button_style(Color(0.07, 0.078, 0.095, 0.9), AMBER, 5, 10, 5),
			"disabled": _button_style(Color(0, 0, 0, 0), BORDER_SOFT, 5, 10, 5),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 5, 10, 5),
			"font": TEXT_MUTED,
			"font_hover": TEXT,
			"font_pressed": AMBER_BRIGHT,
			"font_disabled": TEXT_DIM,
			"font_size": 13,
		}
	)
	_apply_button_styles(
		theme,
		"PileButton",
		{
			"normal": _button_style(Color(0.055, 0.063, 0.082, 0.86), Color(0.15, 0.18, 0.23, 0.9), 5, 4, 2),
			"hover": _button_style(Color(0.085, 0.096, 0.122, 0.95), Color(0.75, 0.57, 0.28, 0.9), 5, 4, 2),
			"pressed": _button_style(Color(0.045, 0.052, 0.068, 0.95), AMBER, 5, 4, 2),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 5, 4, 2),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 5, 4, 2),
			"font": TEXT,
			"font_hover": TEXT,
			"font_pressed": AMBER_BRIGHT,
			"font_disabled": TEXT_DIM,
			"font_size": 11,
		}
	)
	_apply_button_styles(
		theme,
		"ActionButton",
		{
			"normal": _button_style(Color(0.085, 0.095, 0.115, 1), Color(0.2, 0.23, 0.28, 1), 5, 10, 5),
			"hover": _button_style(Color(0.13, 0.145, 0.175, 1), AMBER, 5, 10, 5),
			"pressed": _button_style(Color(0.07, 0.078, 0.095, 1), AMBER_BRIGHT, 5, 10, 5),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 5, 10, 5),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 5, 10, 5),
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
			"normal": _button_style(Color(0.16, 0.055, 0.06, 1), Color(0.55, 0.22, 0.22, 1), 6, 12, 6),
			"hover": _button_style(Color(0.24, 0.08, 0.085, 1), RED, 6, 12, 6),
			"pressed": _button_style(Color(0.12, 0.04, 0.045, 1), RED, 6, 12, 6),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 6, 12, 6),
			"focus": _button_style(Color(0, 0, 0, 0), RED, 6, 12, 6),
			"font": Color(0.95, 0.65, 0.62, 1),
			"font_hover": Color(1, 0.82, 0.8, 1),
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
			"normal": _button_style(Color(0.085, 0.095, 0.115, 1), Color(0.26, 0.29, 0.35, 1), 6, 10, 6),
			"hover": _button_style(Color(0.125, 0.14, 0.17, 1), AMBER, 6, 10, 6),
			"pressed": _button_style(Color(0.07, 0.078, 0.095, 1), AMBER_BRIGHT, 6, 10, 6),
			"disabled": _button_style(BG_INSET, BORDER_SOFT, 6, 10, 6),
			"focus": _button_style(Color(0, 0, 0, 0), AMBER, 6, 10, 6),
			"font": TEXT,
			"font_hover": AMBER_BRIGHT,
			"font_pressed": AMBER,
			"font_disabled": TEXT_DIM,
			"font_size": 13,
		}
	)
	theme.set_stylebox("panel", "PopupMenu", panel_style(Color(0.055, 0.062, 0.08, 0.99), BORDER, 6, 1, 4))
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


static func _set_input_styles(theme: Theme) -> void:
	theme.set_color("font_color", "CheckBox", TEXT)
	theme.set_color("font_hover_color", "CheckBox", AMBER_BRIGHT)
	theme.set_color("font_pressed_color", "CheckBox", AMBER)
	theme.set_color("font_disabled_color", "CheckBox", TEXT_DIM)
	theme.set_font_size("font_size", "CheckBox", 13)
	theme.set_stylebox("normal", "LineEdit", _button_style(BG_INSET, BORDER, 6, 10, 6))
	theme.set_stylebox("focus", "LineEdit", _button_style(BG_INSET, AMBER, 6, 10, 6))
	theme.set_stylebox("read_only", "LineEdit", _button_style(BG_INSET, BORDER_SOFT, 6, 10, 6))
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	theme.set_color("caret_color", "LineEdit", AMBER)
	theme.set_color("selection_color", "LineEdit", Color(0.95, 0.7, 0.32, 0.35))
	theme.set_font_size("font_size", "LineEdit", 15)


static func _set_scrollbar_styles(theme: Theme) -> void:
	var track := panel_style(Color(0.055, 0.062, 0.08, 0.85), Color(0, 0, 0, 0), 3, 0, 3)
	var grabber := panel_style(Color(0.28, 0.31, 0.38, 1), Color(0, 0, 0, 0), 3, 0, 3)
	var grabber_hover := panel_style(Color(0.45, 0.48, 0.56, 1), Color(0, 0, 0, 0), 3, 0, 3)
	var grabber_pressed := panel_style(AMBER, Color(0, 0, 0, 0), 3, 0, 3)
	for type_name in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", type_name, track)
		theme.set_stylebox("scroll_focus", type_name, track)
		theme.set_stylebox("grabber", type_name, grabber)
		theme.set_stylebox("grabber_highlight", type_name, grabber_hover)
		theme.set_stylebox("grabber_pressed", type_name, grabber_pressed)
