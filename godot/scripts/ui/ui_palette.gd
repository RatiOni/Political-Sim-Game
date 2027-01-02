class_name UiPalette
extends RefCounted

## The dashboard's colours, one table of roles. The shared theme
## (`theme/ardenia_theme.tres`) repeats these values; test_palette fails if the
## two drift apart. The map's own palette and the pixel pictures are not part of it.

## A Third Bloc-style control-room terminal. Near-black glass,
## outlined panels, cream ink, amber for the live thing and for a warning, red
## for alarm.
const ROLES := {
	"WINDOW": Color(0.043, 0.051, 0.043), # the room
	"PANEL": Color(0.051, 0.059, 0.051), # panel glass
	"BUTTON": Color(0.085, 0.095, 0.085),
	"RAISED": Color(0.09, 0.10, 0.09), # hovered rows
	"NAV": Color(0.075, 0.085, 0.075),
	"NAV_HOVER": Color(0.12, 0.11, 0.08),
	"PRIMARY": Color(0.16, 0.11, 0.05),
	"PRIMARY_HOVER": Color(0.26, 0.17, 0.07),
	"DANGER": Color(0.10, 0.05, 0.04),
	"DANGER_HOVER": Color(0.20, 0.07, 0.05),
	"EDGE": Color(0.39, 0.40, 0.37), # frame lines
	"BUTTON_EDGE": Color(0.42, 0.43, 0.40),
	"DISABLED_EDGE": Color(0.18, 0.19, 0.17),
	"QUIET_EDGE": Color(0.55, 0.55, 0.50),
	"DANGER_EDGE": Color(0.62, 0.25, 0.20),
	"RULE": Color(0.24, 0.25, 0.23),
	"GRABBER": Color(0.30, 0.31, 0.29),
	"TRACK": Color(0.16, 0.17, 0.15), # empty gauge cells
	"TEXT": Color(0.95, 0.93, 0.87),
	"PROSE": Color(0.89, 0.87, 0.81),
	"SECTION": Color(0.87, 0.86, 0.80),
	"TEXT_DIM": Color(0.79, 0.78, 0.72), # raised: news read too faint
	"TEXT_FAINT": Color(0.60, 0.60, 0.56),
	"QUIET_TEXT": Color(0.70, 0.70, 0.65),
	"DANGER_TEXT": Color(0.92, 0.55, 0.47),
	"DANGER_TEXT_HOVER": Color(1.0, 0.70, 0.62),
	"GOLD": Color(0.89, 0.60, 0.23), # amber, the accent: selected, focused, live
	"GOLD_LIGHT": Color(0.96, 0.78, 0.45),
	"GOLD_BRIGHT": Color(1.0, 0.88, 0.62),
	"GOLD_DARK": Color(0.55, 0.36, 0.13),
	"GOOD": Color(0.56, 0.66, 0.38),
	"WARN": Color(0.90, 0.60, 0.23), # the same amber to the eye; a hair off GOLD so `recolour` can tell them apart
	"BAD": Color(0.87, 0.37, 0.30), # lifted to read on button grounds (accessibility)
	"SKY": Color("#7cb3e8"), # the state and its political capital
	"COIN": Color("#d9cc66"), # money
	"LAW": Color("#b79ae6"), # parliament, law, cabinet
	"WORLD": Color("#5cc2bc"), # other countries
	"LAND": Color("#6fcf97"), # the regions and what you can do there
	"PRESS": Color("#e58fb0"), # the report, the papers, the record
}

## Two roles, told apart by weight and not by hue. Both are amber:
## - WARN, amber: this wants you. A decision waiting, a deadline, a warning, and
##   the one main action on a screen (a solid amber block).
## - GOLD, the accent: where you are and where you can go.
##   The selected tab, the open desk and the chosen speed (tinted and underlined,
##   quieter than the main action), links, hover and focus.
## Green and red stay better and worse. Dates and sentences are plain ink.
## Each subject has a colour of its own (SKY, COIN, LAW, WORLD, LAND, PRESS), worn
## by its menu entry, its panel's frame and its headings alike, so a panel is
## known by colour before it is read. The heading still says the same in words.

const WINDOW: Color = ROLES["WINDOW"]
const PANEL: Color = ROLES["PANEL"]
const RAISED: Color = ROLES["RAISED"]
const EDGE: Color = ROLES["EDGE"]
const TRACK: Color = ROLES["TRACK"]
const TEXT: Color = ROLES["TEXT"]
const TEXT_DIM: Color = ROLES["TEXT_DIM"]
const TEXT_FAINT: Color = ROLES["TEXT_FAINT"]
const GOLD: Color = ROLES["GOLD"]
const GOLD_DARK: Color = ROLES["GOLD_DARK"]
const GOOD: Color = ROLES["GOOD"]
const WARN: Color = ROLES["WARN"]
const BAD: Color = ROLES["BAD"]

## Party colours in the content are web hex (`#3b7dd8`) and look wrong beside
## VGA tiles. Snap each to the nearest of a party-safe set taken from the same
## 32 colours, so the assembly reads as part of the same picture.
static var PARTY := PackedColorArray([
	Color8(232, 184, 56),   # gold
	Color8(56, 112, 176),   # river blue
	Color8(208, 40, 40),    # red
	Color8(108, 152, 64),   # grass
	Color8(176, 64, 48),    # roof rust
	Color8(148, 136, 124),  # pale rock
	Color8(168, 148, 72),   # farm ochre
	Color8(112, 100, 92),   # rock
])


## Nearest party colour to a `#rrggbb` string, by squared RGB distance.
## Unknown or empty input falls back to pale rock rather than black, so a
## faction with no authored colour still reads as a faction.
static func party_color(hex: String) -> Color:
	return PARTY[_nearest_index(hex, {})]


## Distinct colour per party, in the order given.
##
## Nearest-match alone is not enough: Ardenia authors two reds (`#d9534f`
## Social Democrats, `#c0392b` Workers' Front) that snap to the same VGA
## entry and then read as one bloc in the chamber. Each party takes its
## nearest colour that is still free, so the assembly is always countable.
static func party_colors(hexes: Array) -> Array:
	var taken := {}
	var out: Array = []
	for hex in hexes:
		var index := _nearest_index(String(hex), taken)
		taken[index] = true
		out.append(PARTY[index])
	return out


static func _nearest_index(hex: String, taken: Dictionary) -> int:
	var want := Color(hex) if hex.is_valid_html_color() else Color(PARTY[5])
	var best := -1
	var best_d := INF
	for i in PARTY.size():
		if taken.has(i):
			continue
		var c := PARTY[i]
		var d := (c.r - want.r) ** 2 + (c.g - want.g) ** 2 + (c.b - want.b) ** 2
		if d < best_d:
			best_d = d
			best = i
	# More parties than colours: fall back to reuse rather than crash.
	return best if best >= 0 else 5


## Colour for a 0..1 reading where higher is better (approval, reach). It
## judges the whole percent on show, as the engine's stability word does.
static func good_scale(value: float) -> Color:
	value = roundf(value * 100.0) / 100.0
	if value >= 0.55:
		return GOOD
	return WARN if value >= 0.35 else BAD


## Colour for a reading where higher is worse (unemployment, debt), against
## the thresholds the caller considers ordinary and alarming.
static func risk_scale(value: float, ordinary: float, alarming: float) -> Color:
	if value <= ordinary:
		return GOOD
	return WARN if value <= alarming else BAD


## Asked here, not of TerminalFrame: Overlay naming TerminalFrame closes a loop of
## scripts that Godot cannot release, and it can crash as it quits.
## The colour of a role by its name.
static func hue(role: String) -> Color:
	return ROLES[role]


## The subject `node` belongs to: its own or its nearest parent's "subject", or "".
static func subject_of(node: Node) -> String:
	while node != null:
		if node.has_meta("subject"):
			return String(node.get_meta("subject"))
		node = node.get_parent()
	return ""


static func is_heading(label: Label) -> bool:
	return label.theme_type_variation in [&"Title", &"Section"] and label.autowrap_mode == TextServer.AUTOWRAP_OFF and not label.get_meta("keep_case", false)
