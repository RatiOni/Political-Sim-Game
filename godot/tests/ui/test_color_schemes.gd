extends SceneTree

## Switchable colour schemes. Terminal (today's colours,
## the default) and Burgundy (the review mockup's), picked in Options. The
## theme file and UiPalette's tables must not drift apart, every scheme keeps
## its text readable, and a switch reaches controls already on screen.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const THEME := "res://theme/ardenia_theme.tres"
## Text that must read (WCAG AA, 4.5:1) on each background it sits on.
const READ_ON := {
	"WINDOW": ["TEXT", "PROSE", "SECTION", "TEXT_DIM", "TEXT_FAINT", "GOLD", "GOLD_LIGHT", "GOOD", "WARN", "BAD"],
	"PANEL": ["TEXT", "PROSE", "SECTION", "TEXT_DIM", "TEXT_FAINT", "GOLD", "GOLD_LIGHT", "GOOD", "WARN", "BAD"],
	"BUTTON": ["TEXT", "GOLD_LIGHT", "QUIET_TEXT", "TEXT_FAINT", "BAD"],
	"GOLD": ["WINDOW"], # a pressed button's dark ink on the accent
	"PRIMARY": ["GOLD_LIGHT"],
	"DANGER": ["DANGER_TEXT"],
	"TRACK": ["TEXT_DIM"],  # a chart's empty-state line
}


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
	var terminal: Dictionary = UiPalette.SCHEMES["terminal"]
	var burgundy: Dictionary = UiPalette.SCHEMES["burgundy"]
	t.equal(UiPalette.DEFAULT, "terminal", "Terminal is the default")
	t.equal(terminal.keys(), burgundy.keys(), "both schemes name the same roles")

	# 1. The .tres on disk is the Terminal table, slot for slot, and every
	# colour in it belongs to a slot, so neither can change alone.
	var disk := ResourceLoader.load(THEME, "", ResourceLoader.CACHE_MODE_IGNORE) as Theme
	var mapped := {}
	for row in UiPalette.THEME_STYLES:
		var box := disk.get_stylebox(row[1], row[0])
		mapped["%d/%s" % [box.get_instance_id(), row[2]]] = true
		t.truth(_same(box.get(row[2]), terminal[row[3]]), "theme %s/%s %s is Terminal %s" % [row[0], row[1], row[2], row[3]])
	for row in UiPalette.THEME_COLORS:
		mapped["%s/%s" % [row[0], row[1]]] = true
		t.truth(_same(disk.get_color(row[1], row[0]), terminal[row[2]]), "theme %s %s is Terminal %s" % [row[0], row[1], row[2]])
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
	t.equal(unmapped, [] as Array[String], "every colour in the theme is written by a scheme")
	t.truth(not mapped.has("Label/font_outline_color"), "sanity: an unlisted slot is not counted")

	# 2. Contrast in every scheme.
	for scheme in UiPalette.ORDER:
		var roles: Dictionary = UiPalette.SCHEMES[scheme]
		for ground in READ_ON:
			for ink in READ_ON[ground]:
				var ratio := _contrast(roles[ink], roles[ground])
				t.truth(ratio >= 4.5, "%s: %s reads on %s (%.2f:1)" % [scheme, ink, ground, ratio])
		# A disabled control is read too: its theme colour, on every ground it sits on.
		for row in UiPalette.THEME_COLORS:
			if row[1] == "font_disabled_color":
				for ground in ["WINDOW", "PANEL", "BUTTON"]:
					var faint := _contrast(roles[row[2]], roles[ground])
					t.truth(faint >= 4.5, "%s: disabled %s text reads on %s (%.2f:1)" % [scheme, row[0], ground, faint])
		# The paused date at the bottom of its pulse: GOLD faded toward WINDOW.
		var dimmed: Color = (roles["WINDOW"] as Color).lerp(roles["GOLD"], ClockDisplay.PULSE_LOW)
		t.truth(_contrast(dimmed, roles["WINDOW"]) >= 4.5, "%s: the pulsing date still reads at its dimmest (%.2f:1)" % [scheme, _contrast(dimmed, roles["WINDOW"])])
		var edge := _contrast(roles["EDGE"], roles["WINDOW"])
		t.truth(edge >= 3.0, "%s: frame lines show on the room (%.2f:1)" % [scheme, edge])
		var unique := {}
		for role in roles:
			unique[(roles[role] as Color).to_html(false)] = true
		t.truth(unique.size() == roles.size(), "%s: every role has its own colour, so a switch maps back" % scheme)

		# Terminal's accent and warning look alike; a switch must still tell them apart.
		for role: String in ["GOLD", "WARN"]:
			for other in UiPalette.ORDER:
				t.truth(_same(UiPalette.recolour(roles[role], scheme, other), UiPalette.SCHEMES[other][role]), "%s: %s stays %s when the scheme changes to %s" % [scheme, role, role, other])
	t.truth(terminal["GOLD"].h < 0.15 and terminal["GOLD"].h > 0.05, "Terminal's accent is amber")

	# 3. Remap: a role's colour moves to the same role; anything else stays.
	t.truth(_same(UiPalette.recolour(terminal["TEXT_DIM"], "terminal", "burgundy"), burgundy["TEXT_DIM"]), "remap moves a role to the same role")
	t.equal(UiPalette.recolour(Color(0.1, 0.7, 0.9, 0.5), "terminal", "burgundy"), Color(0.1, 0.7, 0.9, 0.5), "and leaves a colour that is no role alone")
	t.near(UiPalette.recolour(Color(burgundy["BAD"], 0.4), "burgundy", "terminal").a, 0.4, 0.001, "keeping its alpha")

	# 4. apply() on a copy of the theme writes the scheme and falls back on nonsense.
	var copy := disk.duplicate(true) as Theme
	t.equal(UiPalette.apply("burgundy", copy), "burgundy", "Burgundy applies")
	t.truth(_same(UiPalette.TEXT, burgundy["TEXT"]) and _same(UiPalette.EDGE, burgundy["EDGE"]), "the palette vars are Burgundy's")
	t.truth(_same(copy.get_color("font_color", "Muted"), burgundy["TEXT_DIM"]), "and so is the theme's muted text")
	t.equal(copy.get_stylebox("panel", "Plate").get("bg_color").a, disk.get_stylebox("panel", "Plate").get("bg_color").a, "a slot keeps its own alpha")
	t.equal(UiPalette.apply("no-such-scheme", copy), "terminal", "an unknown scheme falls back to Terminal")
	t.truth(_same(copy.get_color("font_color", "Muted"), terminal["TEXT_DIM"]) and _same(UiPalette.TEXT, terminal["TEXT"]), "and writes Terminal back")

	# 5. In the game: the default, the Options dropdown, and a live switch.
	var h = AppHarness.new(self, "test_color_schemes")
	var app: Node = await h.fresh("government")
	var settings: Node = root.get_node("Settings")
	t.equal(String(settings.get_value("display/color_scheme")), "terminal", "a new player starts on Terminal")
	var options := OptionsPanel.open(app)
	await h.frames(2)
	var picker := options.find_child("ColorScheme", true, false) as OptionButton
	t.truth(picker != null and picker.get_script() == null, "Options offers the scheme as a plain dropdown")
	t.equal(picker.item_count if picker else 0, UiPalette.ORDER.size(), "one item per scheme")
	t.equal(picker.get_item_text(picker.selected) if picker else "", "Colours: Terminal", "showing the scheme in force")
	var date: Label = app.find_child("DateLabel", true, false)
	var muted := Label.new()
	muted.theme_type_variation = &"Muted"
	app.add_child(muted)
	t.truth(_same(date.get_theme_color("font_color"), terminal["GOLD"]), "sanity: the date is Terminal gold")
	picker.select(UiPalette.ORDER.find("burgundy"))
	picker.item_selected.emit(picker.selected)
	await h.frames(3)
	t.equal(String(settings.get_value("display/color_scheme")), "burgundy", "picking Burgundy saves it")
	t.truth(_same(muted.get_theme_color("font_color"), burgundy["TEXT_DIM"]), "themed text turns Burgundy")
	t.truth(_same(date.get_theme_color("font_color"), burgundy["GOLD"]), "and a colour fixed when the screen was built follows")
	var needs := app.find_child("NeedsPanel", true, false) as Control
	if needs != null:
		var frame := needs.get_theme_stylebox("panel") as StyleBoxFlat
		t.truth(_same(frame.bg_color, burgundy["PANEL"]), "a box drawn in code turns Burgundy too")
	options.close()
	await h.frames(2)
	# A saved scheme reaches a screen built after it: the next launch, or a new
	# campaign (the recoloured theme was freed with the old screen).
	app = await h.fresh("government")
	await h.frames(3)
	var app_box := (app as Control).get_theme_stylebox("panel", &"App") as StyleBoxFlat
	t.truth(_same(app_box.bg_color, burgundy["WINDOW"]), "a fresh screen opens in the saved Burgundy (%s)" % app_box.bg_color.to_html(false))
	date = app.find_child("DateLabel", true, false)
	muted = Label.new()
	muted.theme_type_variation = &"Muted"
	app.add_child(muted)
	await h.frames(2)
	t.truth(_same(muted.get_theme_color("font_color"), burgundy["TEXT_DIM"]), "its themed text is Burgundy too")
	settings.set_value("display/color_scheme", "terminal")
	await h.frames(3)
	t.truth(_same(muted.get_theme_color("font_color"), terminal["TEXT_DIM"]) and _same(date.get_theme_color("font_color"), terminal["GOLD"]), "and switching back restores Terminal")
	muted.queue_free()
	h.finish()
	quit(t.finish())
