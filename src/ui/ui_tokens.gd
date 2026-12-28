class_name UiTokens
extends RefCounted
## GENERATED FILE - DO NOT EDIT.
## Source: data/visual/style/palette.json (sha256 a3569e8cba81205f760bf529dbfe0bc26a4a2c2a04263f800b0e7f5b2557cfd2)
## Source: data/visual/style/typography.json (sha256 ea8ee2f82592cf44bd49c2b1858a3d5a7c43f873d824c7f4c34892c452632d8a)
## Regenerate: python tools/build_visual_tokens.py
## Pure visual constants and lookups only; no rules, state, or scene dependencies.

const STYLE_VERSION: String = "black-plate-charter-v1"

# Materials
const MATERIAL_SOOT: Color = Color("#0b0d11")
const MATERIAL_GRAPHITE: Color = Color("#141a22")
const MATERIAL_IRON: Color = Color("#2b323d")
const MATERIAL_STEEL: Color = Color("#7d8a99")
const MATERIAL_VELLUM: Color = Color("#e9dec6")
const MATERIAL_BRASS: Color = Color("#c89a4d")
const MATERIAL_EMBER: Color = Color("#e3812f")
const MATERIAL_PARCHMENT_SHADOW: Color = Color("#c8b89a")
const MATERIAL_BRASS_LIGHT: Color = Color("#ebc77f")
const MATERIAL_EMBER_LIGHT: Color = Color("#ffb65f")

# Surfaces
const SURFACE_INK: Color = Color("#1b1610")
const SURFACE_VELLUM_INK: Color = Color("#17130e")
const SURFACE_INKWELL: Color = Color("#0e1218")
const SURFACE_INKWELL_TEXT: Color = Color("#ede5d6")
const SURFACE_SCRIM: Color = Color("#080b10")

# Faction plates, arcane accents, and UI signal accents
const FACTION_GOVERNMENT_DEEP: Color = Color("#11273f")
const FACTION_GOVERNMENT_MID: Color = Color("#2e5b86")
const FACTION_GOVERNMENT_LIGHT: Color = Color("#7fb3dd")
const FACTION_GOVERNMENT_ARCANE: Color = Color("#c8ecf2")
const FACTION_GOVERNMENT_UI: Color = Color("#8cc7ef")
const FACTION_GOVERNMENT_BRASS: Color = Color("#c89a4d")
const FACTION_GOVERNMENT_WAX_RED: Color = Color("#a6372f")
const FACTION_GOVERNMENT_VELLUM: Color = Color("#e7dcc4")
const FACTION_MILITARY_DEEP: Color = Color("#1e261f")
const FACTION_MILITARY_MID: Color = Color("#5a6a4e")
const FACTION_MILITARY_LIGHT: Color = Color("#aeb89a")
const FACTION_MILITARY_ARCANE: Color = Color("#ffe08a")
const FACTION_MILITARY_UI: Color = Color("#e07070")
const FACTION_MILITARY_GUNMETAL: Color = Color("#3b434c")
const FACTION_MILITARY_SIGNAL_VERMILION: Color = Color("#c44a32")
const FACTION_MILITARY_KHAKI: Color = Color("#c9b98e")
const FACTION_INDUSTRY_DEEP: Color = Color("#2c1a12")
const FACTION_INDUSTRY_MID: Color = Color("#d27a2e")
const FACTION_INDUSTRY_LIGHT: Color = Color("#f3b45f")
const FACTION_INDUSTRY_ARCANE: Color = Color("#6ad4f0")
const FACTION_INDUSTRY_UI: Color = Color("#f59e5b")
const FACTION_INDUSTRY_SOOT: Color = Color("#13161a")
const FACTION_INDUSTRY_STEEL: Color = Color("#6f7b87")
const FACTION_INDUSTRY_BLUEPRINT_CYAN: Color = Color("#86c7d9")
const FACTION_INDUSTRY_HAZARD_CHALK: Color = Color("#e9dec6")
const FACTION_COMMERCE_DEEP: Color = Color("#0e2928")
const FACTION_COMMERCE_MID: Color = Color("#2f8a80")
const FACTION_COMMERCE_LIGHT: Color = Color("#7ec9bd")
const FACTION_COMMERCE_ARCANE: Color = Color("#9fe8b8")
const FACTION_COMMERCE_UI: Color = Color("#f2d975")
const FACTION_COMMERCE_BRASS: Color = Color("#c89a4d")
const FACTION_COMMERCE_BURGUNDY: Color = Color("#7a2e3a")
const FACTION_COMMERCE_LEDGER_CREAM: Color = Color("#e8dcc2")
const FACTION_UNDERWORLD_DEEP: Color = Color("#1d1324")
const FACTION_UNDERWORLD_MID: Color = Color("#7a3f78")
const FACTION_UNDERWORLD_LIGHT: Color = Color("#c39ad0")
const FACTION_UNDERWORLD_ARCANE: Color = Color("#c693ff")
const FACTION_UNDERWORLD_UI: Color = Color("#b49bf2")
const FACTION_UNDERWORLD_COPPER: Color = Color("#c57c49")
const FACTION_UNDERWORLD_GASLIGHT_GOLD: Color = Color("#d8b45e")
const FACTION_UNDERWORLD_SOOT: Color = Color("#0d0b10")
const FACTION_UNDERWORLD_BONE_PAPER: Color = Color("#d9cdbb")

# Semantic tokens
const SEMANTIC_READY: Color = Color("#65b98c")
const SEMANTIC_WARD: Color = Color("#5fd6d0")
const SEMANTIC_DEBT: Color = Color("#ffb85c")
const SEMANTIC_COMMAND: Color = Color("#e88f70")
const SEMANTIC_LEVERAGE: Color = Color("#c2a3fa")
const SEMANTIC_BUFF: Color = Color("#7fea9e")
const SEMANTIC_DANGER: Color = Color("#d24b40")
const SEMANTIC_PIN: Color = Color("#a27bd0")
const SEMANTIC_LIFE_LOSS: Color = Color("#d8ccff")

# Typography families
const FONT_BARLOW_CONDENSED: String = "Barlow Condensed"
const FONT_IBM_PLEX_SANS: String = "IBM Plex Sans"
const FONT_IBM_PLEX_MONO: String = "IBM Plex Mono"
const FONT_SOURCE_SERIF_4: String = "Source Serif 4"

# Font files (runtime res:// paths)
const FONT_BARLOW_CONDENSED_SEMIBOLD_FILE: String = "res://assets/fonts/BarlowCondensed-SemiBold.woff2"
const FONT_BARLOW_CONDENSED_BOLD_FILE: String = "res://assets/fonts/BarlowCondensed-Bold.woff2"
const FONT_IBM_PLEX_SANS_REGULAR_FILE: String = "res://assets/fonts/IBMPlexSans-Regular.woff2"
const FONT_IBM_PLEX_SANS_SEMIBOLD_FILE: String = "res://assets/fonts/IBMPlexSans-SemiBold.woff2"
const FONT_IBM_PLEX_MONO_MEDIUM_FILE: String = "res://assets/fonts/IBMPlexMono-Medium.woff2"
const FONT_IBM_PLEX_MONO_SEMIBOLD_FILE: String = "res://assets/fonts/IBMPlexMono-SemiBold.woff2"
const FONT_SOURCE_SERIF_4_SEMIBOLD_FILE: String = "res://assets/fonts/SourceSerif4-SemiBold.woff2"
const FONT_SOURCE_SERIF_4_SEMIBOLD_ITALIC_FILE: String = "res://assets/fonts/SourceSerif4-SemiBoldItalic.woff2"

# Typography role sizes
const FONT_SIZE_CARD_NAME_BOARD: float = 9.0
const FONT_SIZE_CARD_NAME_HAND: float = 8.5
const FONT_SIZE_CARD_NAME_ZOOM_MIN: float = 30.0
const FONT_SIZE_CARD_NAME_ZOOM_MAX: float = 32.0
const FONT_SIZE_CARD_NAME_AUTO_SHRINK_FLOOR: float = 24.0
const FONT_SIZE_PT_BOARD: float = 10.0
const FONT_SIZE_PT_HAND: float = 9.0
const FONT_SIZE_PT_ZOOM: float = 30.0
const FONT_SIZE_KEYWORD_CHIP_BOARD: float = 7.5
const FONT_SIZE_KEYWORD_CHIP_HAND: float = 7.0
const FONT_SIZE_KEYWORD_CHIP_ZOOM: float = 13.0
const FONT_SIZE_CARD_MICROCOPY_MIN: float = 7.0
const FONT_SIZE_RULES_REMINDER_ZOOM: float = 14.0
const FONT_SIZE_RULES_REMINDER_MIN: float = 12.0
const FONT_SIZE_FLAVOUR_ZOOM: float = 12.5
const FONT_SIZE_BOARD_CHROME_LABEL_MIN: float = 10.0
const FONT_SIZE_BOARD_CHROME_LABEL_ZONE_HEADER_MIN: float = 10.0
const FONT_SIZE_BOARD_CHROME_LABEL_ZONE_HEADER_MAX: float = 11.0
const FONT_SIZE_BOARD_BODY_BODY_MIN: float = 13.0
const FONT_SIZE_BOARD_BODY_BODY_MAX: float = 14.0
const FONT_SIZE_BOARD_BODY_STATUS_MIN: float = 12.0
const FONT_SIZE_BOARD_BODY_STATUS_MAX: float = 13.0
const FONT_SIZE_NUMERALS_LIFE_MIN: float = 22.0
const FONT_SIZE_NUMERALS_LIFE_MAX: float = 24.0
const FONT_SIZE_NUMERALS_COUNT_MIN: float = 11.0
const FONT_SIZE_NUMERALS_COUNT_MAX: float = 13.0
const FONT_SIZE_CHARTER_TITLE_MIN: float = 18.0
const FONT_SIZE_CHARTER_TITLE_MAX: float = 34.0

# Typography minimums
const MIN_TEXT_PX: float = 7.0
const MIN_RULES_PX: float = 12.0
const RULES_TARGET_PX: float = 14.0
const RULES_LINE_HEIGHT: float = 1.35
const CONTRAST_PRIMARY: float = 7.0
const CONTRAST_SECONDARY: float = 4.5

# Faction shade lookup table
const FACTION_COLOR_TABLE: Dictionary = {
	"government":
	{
		"deep": FACTION_GOVERNMENT_DEEP,
		"mid": FACTION_GOVERNMENT_MID,
		"light": FACTION_GOVERNMENT_LIGHT,
		"arcane": FACTION_GOVERNMENT_ARCANE,
		"ui": FACTION_GOVERNMENT_UI,
		"brass": FACTION_GOVERNMENT_BRASS,
		"wax_red": FACTION_GOVERNMENT_WAX_RED,
		"vellum": FACTION_GOVERNMENT_VELLUM,
	},
	"military":
	{
		"deep": FACTION_MILITARY_DEEP,
		"mid": FACTION_MILITARY_MID,
		"light": FACTION_MILITARY_LIGHT,
		"arcane": FACTION_MILITARY_ARCANE,
		"ui": FACTION_MILITARY_UI,
		"gunmetal": FACTION_MILITARY_GUNMETAL,
		"signal_vermilion": FACTION_MILITARY_SIGNAL_VERMILION,
		"khaki": FACTION_MILITARY_KHAKI,
	},
	"industry":
	{
		"deep": FACTION_INDUSTRY_DEEP,
		"mid": FACTION_INDUSTRY_MID,
		"light": FACTION_INDUSTRY_LIGHT,
		"arcane": FACTION_INDUSTRY_ARCANE,
		"ui": FACTION_INDUSTRY_UI,
		"soot": FACTION_INDUSTRY_SOOT,
		"steel": FACTION_INDUSTRY_STEEL,
		"blueprint_cyan": FACTION_INDUSTRY_BLUEPRINT_CYAN,
		"hazard_chalk": FACTION_INDUSTRY_HAZARD_CHALK,
	},
	"commerce":
	{
		"deep": FACTION_COMMERCE_DEEP,
		"mid": FACTION_COMMERCE_MID,
		"light": FACTION_COMMERCE_LIGHT,
		"arcane": FACTION_COMMERCE_ARCANE,
		"ui": FACTION_COMMERCE_UI,
		"brass": FACTION_COMMERCE_BRASS,
		"burgundy": FACTION_COMMERCE_BURGUNDY,
		"ledger_cream": FACTION_COMMERCE_LEDGER_CREAM,
	},
	"underworld":
	{
		"deep": FACTION_UNDERWORLD_DEEP,
		"mid": FACTION_UNDERWORLD_MID,
		"light": FACTION_UNDERWORLD_LIGHT,
		"arcane": FACTION_UNDERWORLD_ARCANE,
		"ui": FACTION_UNDERWORLD_UI,
		"copper": FACTION_UNDERWORLD_COPPER,
		"gaslight_gold": FACTION_UNDERWORLD_GASLIGHT_GOLD,
		"soot": FACTION_UNDERWORLD_SOOT,
		"bone_paper": FACTION_UNDERWORLD_BONE_PAPER,
	},
}


static func faction_color(faction: String, shade: String = "ui") -> Color:
	var shades: Dictionary = FACTION_COLOR_TABLE.get(faction, {})
	var color: Color = shades.get(shade, MATERIAL_STEEL)
	return color
