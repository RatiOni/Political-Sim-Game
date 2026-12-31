class_name UiPalette
extends RefCounted

## The dashboard's colours, one table per colour scheme (amber
## for warning). `apply` swaps the scheme: it sets the vars below and writes
## the shared theme (`theme/ardenia_theme.tres`) through `THEME_SLOTS`, so the
## theme and these vars cannot disagree. The .tres keeps the Terminal values
## for the editor; test_color_schemes fails if it drifts from the table.
## The map's own palette and the pixel pictures are not part of a scheme.

const DEFAULT := "terminal"
const ORDER: Array[String] = ["terminal", "burgundy"]
const NAMES := {"terminal": "Terminal", "burgundy": "Burgundy"}

## Terminal: a Third Bloc-style control-room terminal. Near-black glass,
## outlined panels, cream ink, amber for the live thing and for a warning, red
## for alarm.
## Burgundy: the outside review's mockup (warm brown-red ground, brass gold),
## with the roles the mockup never drew derived to match, and warning amber.
const SCHEMES := {
	"terminal": {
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
		"TEXT": Color(0.90, 0.88, 0.81),
		"PROSE": Color(0.82, 0.80, 0.74),
		"SECTION": Color(0.80, 0.79, 0.73),
		"TEXT_DIM": Color(0.72, 0.71, 0.65), # raised (news read too faint)
		"TEXT_FAINT": Color(0.52, 0.52, 0.48),
		"QUIET_TEXT": Color(0.62, 0.62, 0.57),
		"DANGER_TEXT": Color(0.92, 0.55, 0.47),
		"DANGER_TEXT_HOVER": Color(1.0, 0.70, 0.62),
		"GOLD": Color(0.89, 0.60, 0.23), # amber, the accent: selected, focused, live
		"GOLD_LIGHT": Color(0.96, 0.78, 0.45),
		"GOLD_BRIGHT": Color(1.0, 0.88, 0.62),
		"GOLD_DARK": Color(0.55, 0.36, 0.13),
		"GOOD": Color(0.56, 0.66, 0.38),
		"WARN": Color(0.90, 0.60, 0.23), # the same amber to the eye; a hair off GOLD so `recolour` can tell them apart
		"BAD": Color(0.87, 0.37, 0.30), # lifted to read on button grounds (accessibility, 24 Dec)
	},
	"burgundy": {
		"WINDOW": Color("#1f1517"),
		"PANEL": Color("#241a1c"),
		"BUTTON": Color("#2b1f22"),
		"RAISED": Color("#33252a"),
		"NAV": Color("#271c1f"),
		"NAV_HOVER": Color("#3a2a24"),
		"PRIMARY": Color("#3a2617"),
		"PRIMARY_HOVER": Color("#4c321c"),
		"DANGER": Color("#2e1714"),
		"DANGER_HOVER": Color("#42201a"),
		"EDGE": Color("#866068"),
		"BUTTON_EDGE": Color("#8a666c"),
		"DISABLED_EDGE": Color("#3b2a2e"),
		"QUIET_EDGE": Color("#9a8478"),
		"DANGER_EDGE": Color("#9a463a"),
		"RULE": Color("#4a2d33"), # the mockup's hairline
		"GRABBER": Color("#5a4044"),
		"TRACK": Color("#3a2a2d"),
		"TEXT": Color("#e9dcc8"),
		"PROSE": Color("#ddd0bc"),
		"SECTION": Color("#d8cab5"),
		"TEXT_DIM": Color("#a89a86"),
		"TEXT_FAINT": Color("#968876"),
		"QUIET_TEXT": Color("#b0a090"),
		"DANGER_TEXT": Color("#e89a88"),
		"DANGER_TEXT_HOVER": Color("#f5b8a8"),
		"GOLD": Color("#b98a4a"), # brass
		"GOLD_LIGHT": Color("#e7c27a"),
		"GOLD_BRIGHT": Color("#f3d79c"),
		"GOLD_DARK": Color("#7a5a32"),
		"GOOD": Color("#93ad6c"),
		"WARN": Color("#e0a040"), # amber
		"BAD": Color("#d4705a"),
	},
}

## Where each role lands in the theme. Stylebox rows: [type, style, property,
## role]; colour rows: [type, colour name, role]. A slot's own alpha is kept.
const THEME_STYLES := [
	["App", "panel", "bg_color", "WINDOW"],
	["PanelContainer", "panel", "bg_color", "PANEL"],
	["PanelContainer", "panel", "border_color", "EDGE"],
	["Plate", "panel", "bg_color", "WINDOW"],
	["Plate", "panel", "border_color", "EDGE"],
	["Button", "normal", "bg_color", "BUTTON"],
	["Button", "normal", "border_color", "BUTTON_EDGE"],
	["Button", "hover", "bg_color", "RAISED"],
	["Button", "hover", "border_color", "GOLD"],
	["Button", "pressed", "bg_color", "GOLD"],
	["Button", "pressed", "border_color", "GOLD_LIGHT"],
	["Button", "disabled", "bg_color", "WINDOW"],
	["Button", "disabled", "border_color", "DISABLED_EDGE"],
	["Button", "focus", "border_color", "GOLD_LIGHT"],
	["HSeparator", "separator", "color", "RULE"],
	["VScrollBar", "scroll", "bg_color", "WINDOW"],
	["VScrollBar", "grabber", "bg_color", "GRABBER"],
	["VScrollBar", "grabber_highlight", "bg_color", "GOLD"],
	["NavButton", "normal", "bg_color", "NAV"],
	["NavButton", "normal", "border_color", "GOLD_DARK"],
	["NavButton", "hover", "bg_color", "NAV_HOVER"],
	["NavButton", "hover", "border_color", "GOLD_LIGHT"],
	["PrimaryButton", "normal", "bg_color", "PRIMARY"],
	["PrimaryButton", "normal", "border_color", "GOLD"],
	["PrimaryButton", "hover", "bg_color", "PRIMARY_HOVER"],
	["PrimaryButton", "hover", "border_color", "GOLD_LIGHT"],
	["DangerButton", "normal", "bg_color", "DANGER"],
	["DangerButton", "normal", "border_color", "DANGER_EDGE"],
	["DangerButton", "hover", "bg_color", "DANGER_HOVER"],
	["DangerButton", "hover", "border_color", "BAD"],
	["QuietButton", "hover", "bg_color", "RAISED"],
	["QuietButton", "hover", "border_color", "QUIET_EDGE"],
	["TabContainer", "tab_selected", "bg_color", "RAISED"],
	["TabContainer", "tab_selected", "border_color", "GOLD"],
	["TabContainer", "tab_unselected", "bg_color", "PANEL"],
	["TabContainer", "tab_hovered", "bg_color", "RAISED"],
	["TabContainer", "tab_hovered", "border_color", "GOLD_LIGHT"],
	["TabContainer", "panel", "bg_color", "PANEL"],
]
const THEME_COLORS := [
	["Headline", "font_color", "TEXT"],
	["BigFigure", "font_color", "TEXT"],
	["Prose", "font_color", "PROSE"],
	["Masthead", "font_color", "TEXT"],
	["Label", "font_color", "TEXT"],
	["Muted", "font_color", "TEXT_DIM"],
	["Section", "font_color", "SECTION"],
	["Title", "font_color", "TEXT"],
	["Metric", "font_color", "TEXT"],
	["Button", "font_color", "TEXT"],
	["Button", "font_disabled_color", "TEXT_FAINT"], # disabled text still reads (cell buttons already used it)
	["Button", "font_hover_color", "GOLD_LIGHT"],
	["Button", "font_pressed_color", "WINDOW"],
	["Button", "font_focus_color", "GOLD_LIGHT"],
	["NavButton", "font_color", "TEXT"],
	["PrimaryButton", "font_color", "GOLD_LIGHT"],
	["PrimaryButton", "font_hover_color", "GOLD_BRIGHT"],
	["DangerButton", "font_color", "DANGER_TEXT"],
	["DangerButton", "font_hover_color", "DANGER_TEXT_HOVER"],
	["QuietButton", "font_color", "QUIET_TEXT"],
	["TabContainer", "font_selected_color", "TEXT"],
	["TabContainer", "font_unselected_color", "TEXT_DIM"],
	["TabContainer", "font_hovered_color", "GOLD_LIGHT"],
]
## Colour overrides a refresh re-maps from the old scheme to the new one.
const OVERRIDE_NAMES: Array[StringName] = [&"font_color", &"font_hover_color",
	&"font_pressed_color", &"font_focus_color", &"font_disabled_color", &"font_outline_color"]
const STYLE_NAMES: Array[StringName] = [&"panel", &"normal", &"hover", &"pressed", &"focus", &"disabled"]

static var current := DEFAULT

static var WINDOW: Color = SCHEMES[DEFAULT]["WINDOW"]
static var PANEL: Color = SCHEMES[DEFAULT]["PANEL"]
static var RAISED: Color = SCHEMES[DEFAULT]["RAISED"]
static var EDGE: Color = SCHEMES[DEFAULT]["EDGE"]
static var TRACK: Color = SCHEMES[DEFAULT]["TRACK"]
static var TEXT: Color = SCHEMES[DEFAULT]["TEXT"]
static var TEXT_DIM: Color = SCHEMES[DEFAULT]["TEXT_DIM"]
static var TEXT_FAINT: Color = SCHEMES[DEFAULT]["TEXT_FAINT"]
static var GOLD: Color = SCHEMES[DEFAULT]["GOLD"]
static var GOLD_DARK: Color = SCHEMES[DEFAULT]["GOLD_DARK"]
static var GOOD: Color = SCHEMES[DEFAULT]["GOOD"]
static var WARN: Color = SCHEMES[DEFAULT]["WARN"]
static var BAD: Color = SCHEMES[DEFAULT]["BAD"]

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


## Switch to `scheme` (unknown names fall back to the default): the vars, the
## theme, and every control already on screen. Returns the scheme in force.
static func apply(scheme: String, theme: Theme = null, tree: SceneTree = null) -> String:
	var want := scheme if SCHEMES.has(scheme) else DEFAULT
	var before := current
	var roles: Dictionary = SCHEMES[want]
	current = want
	WINDOW = roles["WINDOW"]
	PANEL = roles["PANEL"]
	RAISED = roles["RAISED"]
	EDGE = roles["EDGE"]
	TRACK = roles["TRACK"]
	TEXT = roles["TEXT"]
	TEXT_DIM = roles["TEXT_DIM"]
	TEXT_FAINT = roles["TEXT_FAINT"]
	GOLD = roles["GOLD"]
	GOLD_DARK = roles["GOLD_DARK"]
	GOOD = roles["GOOD"]
	WARN = roles["WARN"]
	BAD = roles["BAD"]
	if theme != null:
		write_theme(theme, want)
	if tree != null and before != want:
		refresh_tree(tree, before, want)
	return want


## Write a scheme's colours into the theme's slots, keeping each slot's alpha.
static func write_theme(theme: Theme, scheme: String) -> void:
	var roles: Dictionary = SCHEMES[scheme]
	for row in THEME_STYLES:
		var box := theme.get_stylebox(row[1], row[0])
		var old: Color = box.get(row[2])
		box.set(row[2], Color(roles[row[3]] as Color, old.a))
	for row in THEME_COLORS:
		var old := theme.get_color(row[1], row[0])
		theme.set_color(row[1], row[0], Color(roles[row[2]] as Color, old.a))


## The same role's colour in `to` for a colour taken from `from`; a colour
## that is no role of `from` (a party colour, a lerp) comes back unchanged.
static func recolour(colour: Color, from: String, to: String) -> Color:
	var old: Dictionary = SCHEMES[from]
	for role in old:
		var c: Color = old[role]
		if absf(c.r - colour.r) < 0.002 and absf(c.g - colour.g) < 0.002 and absf(c.b - colour.b) < 0.002:
			return Color(SCHEMES[to][role] as Color, colour.a)
	return colour


## Controls built under the old scheme carry its colours in overrides and
## code-made boxes. Re-map those, let a node re-map its own cached colours
## (`_scheme_changed(from, to)`), and redraw everything drawn in code.
static func refresh_tree(tree: SceneTree, from: String, to: String) -> void:
	var pending: Array[Node] = [tree.root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		pending.append_array(node.get_children(true))
		if node is Control:
			_remap_control(node as Control, from, to)
		if node is ColorRect:
			(node as ColorRect).color = recolour((node as ColorRect).color, from, to)
		if node.has_method(&"_scheme_changed"):
			node.call(&"_scheme_changed", from, to)
		if node is CanvasItem:
			(node as CanvasItem).queue_redraw()


static func _remap_control(control: Control, from: String, to: String) -> void:
	for key in OVERRIDE_NAMES:
		if control.has_theme_color_override(key):
			control.add_theme_color_override(key, recolour(control.get_theme_color(key), from, to))
	for key in STYLE_NAMES:
		if control.has_theme_stylebox_override(key):
			var box := control.get_theme_stylebox(key) as StyleBoxFlat
			if box != null:
				box.bg_color = recolour(box.bg_color, from, to)
				box.border_color = recolour(box.border_color, from, to)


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
static func is_heading(label: Label) -> bool:
	return label.theme_type_variation in [&"Title", &"Section"] and label.autowrap_mode == TextServer.AUTOWRAP_OFF and not label.get_meta("keep_case", false)
