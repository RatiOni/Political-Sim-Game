class_name SemanticStyleRole
extends RefCounted

## Style tokens a glyph cell stores instead of colours. Each role resolves to
## a colour that already exists in `UiPalette` or `MapPalette.DAY`; this file
## invents no colour of its own, it only names which existing one a cell means.

enum {
	BG, PANEL, RAISED, EDGE, TRACK,
	TEXT, DIM, FAINT,
	ACCENT, ACCENT_DARK, GOOD, WARN, ALARM,
	DEEP_SEA, SEA, WAVE, SHALLOWS, SAND, GRASS, GRASS_DARK, FARM,
	FOREST, FOREST_DARK, TRUNK, HILL, ROCK, ROCK_DARK, ROCK_LIGHT, SNOW,
	RIVER, ROAD, CEASEFIRE, LIT, INK,
	COUNT,
}

const NAMES := [
	"bg", "panel", "raised", "edge", "track",
	"text", "dim", "faint",
	"accent", "accent_dark", "good", "warn", "alarm",
	"deep_sea", "sea", "wave", "shallows", "sand", "grass", "grass_dark", "farm",
	"forest", "forest_dark", "trunk", "hill", "rock", "rock_dark", "rock_light", "snow",
	"river", "road", "ceasefire", "lit", "ink",
]

static var _colors := PackedColorArray()


## Every role's colour, resolved once from the existing palettes.
static func colors() -> PackedColorArray:
	if _colors.is_empty():
		var d := MapPalette.DAY
		_colors = PackedColorArray([
			UiPalette.WINDOW, UiPalette.PANEL, UiPalette.RAISED, UiPalette.EDGE, UiPalette.TRACK,
			UiPalette.TEXT, UiPalette.TEXT_DIM, UiPalette.TEXT_FAINT,
			UiPalette.GOLD, UiPalette.GOLD_DARK, UiPalette.GOOD, UiPalette.WARN, UiPalette.BAD,
			d[MapPalette.DEEP_SEA], d[MapPalette.SEA], d[MapPalette.WAVE], d[MapPalette.SHALLOWS],
			d[MapPalette.SAND], d[MapPalette.GRASS], d[MapPalette.GRASS_DARK], d[MapPalette.FARM],
			d[MapPalette.FOREST], d[MapPalette.FOREST_DARK], d[MapPalette.TRUNK], d[MapPalette.HILL],
			d[MapPalette.ROCK], d[MapPalette.ROCK_DARK], d[MapPalette.ROCK_LIGHT], d[MapPalette.SNOW],
			d[MapPalette.RIVER], d[MapPalette.ROAD], d[MapPalette.CEASEFIRE], d[MapPalette.LIT], d[MapPalette.INK],
		])
		_colors.resize(COUNT + PICTURE_SLOTS * SLOT_SIZE)
	return _colors


## Pictures converted from art (`GlyphImage`) carry that art's own colours:
## each picture on screen owns one slot of SLOT_SIZE roles, filled from its
## source image. The UI roles above stay as they are.
const PICTURE_SLOTS := 3
const SLOT_SIZE := 64


static func slot_base(slot: int) -> int:
	return COUNT + slot * SLOT_SIZE


## Replaces a picture slot's colours. Views showing that slot must be marked
## dirty by the caller (the converter does this for the grid it writes).
static func set_slot(slot: int, palette: PackedColorArray) -> void:
	var c := colors()
	var base := slot_base(slot)
	for i in mini(palette.size(), SLOT_SIZE):
		c[base + i] = palette[i]
	_colors = c


static func color(role: int) -> Color:
	return colors()[role]


## A cell's ink: the role colour scaled toward its background by intensity
## (0..255). Intensity never brightens past the token, so the palette stays shut.
static func ink(fg: int, bg: int, intensity: int) -> Color:
	var c := colors()
	return c[bg].lerp(c[fg], clampf(intensity / 255.0, 0.0, 1.0))
