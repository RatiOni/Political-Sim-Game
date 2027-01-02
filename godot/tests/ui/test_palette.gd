extends SceneTree

## The theme file and UiPalette's table must not drift apart, every text colour
## stays readable, and the colour choice is gone from Options.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const THEME := "res://theme/ardenia_theme.tres"
## Text that must read (WCAG AA, 4.5:1) on each background it sits on.
const READ_ON := {
	"WINDOW": ["TEXT", "PROSE", "SECTION", "TEXT_DIM", "TEXT_FAINT", "GOLD", "GOLD_LIGHT", "GOOD", "WARN", "BAD"],
	"PANEL": ["TEXT", "PROSE", "SECTION", "TEXT_DIM", "TEXT_FAINT", "GOLD", "GOLD_LIGHT", "GOOD", "WARN", "BAD"],
	"BUTTON": ["TEXT", "GOLD_LIGHT", "QUIET_TEXT", "TEXT_FAINT", "BAD"],
	"GOLD": ["WINDOW"], # a pressed button's dark ink on the accent
	"PRIMARY": ["GOLD_LIGHT", "GOLD"], # where you are: accent ink on its tint
	"WARN": ["WINDOW"], # the main action: dark ink on amber
	# A solid heading bar's dark words, and the same colour as words on the ground.
	"BAD": ["WINDOW"],
	"SKY": ["WINDOW", "PANEL"],
	"COIN": ["WINDOW", "PANEL"],
	"LAW": ["WINDOW", "PANEL"],
	"WORLD": ["WINDOW", "PANEL"],
	"LAND": ["WINDOW", "PANEL"],
	"PRESS": ["WINDOW", "PANEL"],
	"DANGER": ["DANGER_TEXT"],
	"TRACK": ["TEXT_DIM"],  # a chart's empty-state line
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
	["PrimaryButton", "normal", "bg_color", "WARN"],
	["PrimaryButton", "normal", "border_color", "WARN"],
	["PrimaryButton", "hover", "bg_color", "GOLD_LIGHT"],
	["PrimaryButton", "hover", "border_color", "GOLD_LIGHT"],
	["PrimaryButton", "focus", "border_color", "WINDOW"],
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
	["PrimaryButton", "font_color", "WINDOW"],
	["PrimaryButton", "font_hover_color", "WINDOW"],
	["PrimaryButton", "font_focus_color", "WINDOW"],
	["DangerButton", "font_color", "DANGER_TEXT"],
	["DangerButton", "font_hover_color", "DANGER_TEXT_HOVER"],
	["QuietButton", "font_color", "QUIET_TEXT"],
	["TabContainer", "font_selected_color", "TEXT"],
	["TabContainer", "font_unselected_color", "TEXT_DIM"],
	["TabContainer", "font_hovered_color", "GOLD_LIGHT"],
]


func _initialize() -> void:
	_run.call_deferred()


static func _lum(c: Color) -> float:
	var lin := func(v: float) -> float: return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)


static func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.002 and absf(a.g - b.g) < 0.002 and absf(a.b - b.b) < 0.002


func _run() -> void:
	var t = T.new()
	var roles: Dictionary = UiPalette.ROLES

	# 1. The .tres on disk is the palette, slot for slot, and every
	# colour in it belongs to a slot, so neither can change alone.
	var disk := ResourceLoader.load(THEME, "", ResourceLoader.CACHE_MODE_IGNORE) as Theme
	var mapped := {}
	for row in THEME_STYLES:
		var box := disk.get_stylebox(row[1], row[0])
		mapped["%d/%s" % [box.get_instance_id(), row[2]]] = true
		t.truth(_same(box.get(row[2]), roles[row[3]]), "theme %s/%s %s is %s" % [row[0], row[1], row[2], row[3]])
	for row in THEME_COLORS:
		mapped["%s/%s" % [row[0], row[1]]] = true
		t.truth(_same(disk.get_color(row[1], row[0]), roles[row[2]]), "theme %s %s is %s" % [row[0], row[1], row[2]])
	# A box shared by two types (focus, the scrollbar grabber) counts once.
	var unmapped: Array[String] = []
	for type in disk.get_type_list():
		for name in disk.get_color_list(type):
			if not mapped.has("%s/%s" % [type, name]):
				unmapped.append("%s/%s" % [type, name])
		for name in disk.get_stylebox_list(type):
			var box := disk.get_stylebox(name, type)
			for prop in ["bg_color", "border_color", "color"]:
				# A border of width 0 is never drawn, whatever its colour.
				var drawn: bool = prop != "border_color" or (box is StyleBoxFlat and (box as StyleBoxFlat).border_width_left + (box as StyleBoxFlat).border_width_top + (box as StyleBoxFlat).border_width_right + (box as StyleBoxFlat).border_width_bottom > 0)
				if prop in box and drawn and (box.get(prop) as Color).a > 0.0 and not mapped.has("%d/%s" % [box.get_instance_id(), prop]):
					unmapped.append("%s/%s/%s" % [type, name, prop])
	t.equal(unmapped, [] as Array[String], "every colour in the theme is a palette role")
	t.truth(not mapped.has("Label/font_outline_color"), "sanity: an unlisted slot is not counted")

	# 2. Contrast.
	for ground in READ_ON:
		for ink in READ_ON[ground]:
			var ratio := _contrast(roles[ink], roles[ground])
			t.truth(ratio >= 4.5, "%s reads on %s (%.2f:1)" % [ink, ground, ratio])
	# A disabled control is read too: its theme colour, on every ground it sits on.
	for row in THEME_COLORS:
		if row[1] == "font_disabled_color":
			for ground in ["WINDOW", "PANEL", "BUTTON"]:
				var faint := _contrast(roles[row[2]], roles[ground])
				t.truth(faint >= 4.5, "disabled %s text reads on %s (%.2f:1)" % [row[0], ground, faint])
	# The paused date at the bottom of its pulse: TEXT faded toward WINDOW.
	var dimmed: Color = (roles["WINDOW"] as Color).lerp(roles["TEXT"], ClockDisplay.PULSE_LOW)
	t.truth(_contrast(dimmed, roles["WINDOW"]) >= 4.5, "the pulsing date still reads at its dimmest (%.2f:1)" % _contrast(dimmed, roles["WINDOW"]))
	var edge := _contrast(roles["EDGE"], roles["WINDOW"])
	t.truth(edge >= 3.0, "frame lines show on the room (%.2f:1)" % edge)
	t.truth(roles["GOLD"].h < 0.15 and roles["GOLD"].h > 0.05, "the accent is amber")

	# 3. A player who had picked Burgundy starts cleanly, and the next save drops the key.
	var settings: Node = root.get_node("Settings")
	var old := ConfigFile.new()
	old.set_value("display", "color_scheme", "burgundy")
	old.set_value("display", "text_size", 1.15)
	old.save(settings.path)
	settings.load_from_disk()
	t.equal(settings.get_value("display/text_size"), 1.15, "the rest of an old settings file is kept")
	settings.set_value("display/text_size", 1.0)
	old = ConfigFile.new()
	old.load(settings.path)
	t.truth(old.has_section_key("display", "text_size") and not old.has_section_key("display", "color_scheme"), "the old colour choice is gone once settings are saved")
	var h = AppHarness.new(self, "test_palette")
	var app: Node = await h.fresh("government")
	var options := OptionsPanel.open(app)
	await h.frames(2)
	t.truth(options.find_child("TextSize", true, false) != null and options.find_child("ColorScheme", true, false) == null, "Options offers no colour choice")
	h.finish()
	quit(t.finish())
