extends "res://tests/framework/test_case.gd"
## Visual token contract tests (Phase 0): generated UiTokens constants match the
## accepted palette and typography values from data/visual/style/*.json.

const UiTokens = preload("res://src/ui/ui_tokens.gd")


func test_style_version_and_materials_match_palette() -> void:
	assert_eq(UiTokens.STYLE_VERSION, "black-plate-charter-v1")
	assert_eq(UiTokens.MATERIAL_SOOT, Color("#0b0d11"))
	assert_eq(UiTokens.MATERIAL_GRAPHITE, Color("#141a22"))
	assert_eq(UiTokens.MATERIAL_IRON, Color("#2b323d"))
	assert_eq(UiTokens.MATERIAL_STEEL, Color("#7d8a99"))
	assert_eq(UiTokens.MATERIAL_VELLUM, Color("#e9dec6"))
	assert_eq(UiTokens.MATERIAL_BRASS, Color("#c89a4d"))
	assert_eq(UiTokens.MATERIAL_EMBER, Color("#e3812f"))
	assert_eq(UiTokens.SURFACE_INK, Color("#1b1610"))
	assert_eq(UiTokens.SURFACE_INKWELL, Color("#0e1218"))


func test_faction_plates_arcane_and_ui_accents_match_palette() -> void:
	assert_eq(UiTokens.FACTION_GOVERNMENT_DEEP, Color("#11273f"))
	assert_eq(UiTokens.FACTION_GOVERNMENT_MID, Color("#2e5b86"))
	assert_eq(UiTokens.FACTION_GOVERNMENT_LIGHT, Color("#7fb3dd"))
	assert_eq(UiTokens.FACTION_GOVERNMENT_ARCANE, Color("#c8ecf2"))
	assert_eq(UiTokens.FACTION_GOVERNMENT_UI, Color("#8cc7ef"))
	assert_eq(UiTokens.FACTION_MILITARY_DEEP, Color("#1e261f"))
	assert_eq(UiTokens.FACTION_MILITARY_UI, Color("#e07070"))
	assert_eq(UiTokens.FACTION_MILITARY_ARCANE, Color("#ffe08a"))
	assert_eq(UiTokens.FACTION_INDUSTRY_DEEP, Color("#2c1a12"))
	assert_eq(UiTokens.FACTION_INDUSTRY_MID, Color("#d27a2e"))
	assert_eq(UiTokens.FACTION_INDUSTRY_LIGHT, Color("#f3b45f"))
	assert_eq(UiTokens.FACTION_INDUSTRY_ARCANE, Color("#6ad4f0"))
	assert_eq(UiTokens.FACTION_INDUSTRY_UI, Color("#f59e5b"))
	assert_eq(UiTokens.FACTION_COMMERCE_DEEP, Color("#0e2928"))
	assert_eq(UiTokens.FACTION_COMMERCE_UI, Color("#f2d975"))
	assert_eq(UiTokens.FACTION_COMMERCE_ARCANE, Color("#9fe8b8"))
	assert_eq(UiTokens.FACTION_UNDERWORLD_DEEP, Color("#1d1324"))
	assert_eq(UiTokens.FACTION_UNDERWORLD_UI, Color("#b49bf2"))
	assert_eq(UiTokens.FACTION_UNDERWORLD_ARCANE, Color("#c693ff"))


func test_semantic_tokens_match_palette() -> void:
	assert_eq(UiTokens.SEMANTIC_READY, Color("#65b98c"))
	assert_eq(UiTokens.SEMANTIC_WARD, Color("#5fd6d0"))
	assert_eq(UiTokens.SEMANTIC_DEBT, Color("#ffb85c"))
	assert_eq(UiTokens.SEMANTIC_COMMAND, Color("#e88f70"))
	assert_eq(UiTokens.SEMANTIC_LEVERAGE, Color("#c2a3fa"))
	assert_eq(UiTokens.SEMANTIC_BUFF, Color("#7fea9e"))
	assert_eq(UiTokens.SEMANTIC_DANGER, Color("#d24b40"))
	assert_eq(UiTokens.SEMANTIC_PIN, Color("#a27bd0"))
	assert_eq(UiTokens.SEMANTIC_LIFE_LOSS, Color("#d8ccff"))


func test_font_families_files_and_typography_minimums_match_typography() -> void:
	assert_eq(UiTokens.FONT_BARLOW_CONDENSED, "Barlow Condensed")
	assert_eq(UiTokens.FONT_IBM_PLEX_SANS, "IBM Plex Sans")
	assert_eq(UiTokens.FONT_IBM_PLEX_MONO, "IBM Plex Mono")
	assert_eq(UiTokens.FONT_SOURCE_SERIF_4, "Source Serif 4")
	assert_eq(UiTokens.FONT_BARLOW_CONDENSED_SEMIBOLD_FILE, "res://assets/fonts/BarlowCondensed-SemiBold.woff2")
	assert_eq(UiTokens.FONT_SOURCE_SERIF_4_SEMIBOLD_ITALIC_FILE, "res://assets/fonts/SourceSerif4-SemiBoldItalic.woff2")
	assert_eq(UiTokens.FONT_SIZE_CARD_NAME_BOARD, 9.0)
	assert_eq(UiTokens.FONT_SIZE_CARD_NAME_HAND, 8.5)
	assert_eq(UiTokens.FONT_SIZE_CARD_NAME_ZOOM_MIN, 30.0)
	assert_eq(UiTokens.FONT_SIZE_CARD_NAME_ZOOM_MAX, 32.0)
	assert_eq(UiTokens.FONT_SIZE_CARD_NAME_AUTO_SHRINK_FLOOR, 24.0)
	assert_eq(UiTokens.FONT_SIZE_PT_BOARD, 10.0)
	assert_eq(UiTokens.FONT_SIZE_PT_HAND, 9.0)
	assert_eq(UiTokens.FONT_SIZE_KEYWORD_CHIP_BOARD, 7.5)
	assert_eq(UiTokens.FONT_SIZE_RULES_REMINDER_ZOOM, 14.0)
	assert_eq(UiTokens.FONT_SIZE_FLAVOUR_ZOOM, 12.5)
	assert_eq(UiTokens.MIN_TEXT_PX, 7.0)
	assert_eq(UiTokens.MIN_RULES_PX, 12.0)
	assert_eq(UiTokens.RULES_TARGET_PX, 14.0)
	assert_eq(UiTokens.RULES_LINE_HEIGHT, 1.35)
	assert_eq(UiTokens.CONTRAST_PRIMARY, 7.0)
	assert_eq(UiTokens.CONTRAST_SECONDARY, 4.5)


func test_faction_color_helper_maps_shades_and_falls_back_to_steel() -> void:
	assert_eq(UiTokens.faction_color("government"), UiTokens.FACTION_GOVERNMENT_UI)
	assert_eq(UiTokens.faction_color("military", "deep"), UiTokens.FACTION_MILITARY_DEEP)
	assert_eq(UiTokens.faction_color("industry", "arcane"), UiTokens.FACTION_INDUSTRY_ARCANE)
	assert_eq(UiTokens.faction_color("commerce", "brass"), UiTokens.FACTION_COMMERCE_BRASS)
	assert_eq(UiTokens.faction_color("underworld", "ui"), UiTokens.FACTION_UNDERWORLD_UI)
	assert_eq(UiTokens.faction_color("unknown"), UiTokens.MATERIAL_STEEL)
	assert_eq(UiTokens.faction_color("government", "not_a_shade"), UiTokens.MATERIAL_STEEL)
