class_name OptionsPanel
extends Overlay

## Display, sound, autosave and the key list. Every control writes straight to
## `Settings` (master volume and mute to `Ambience`, through the same control
## the header uses). The key list is read from the live InputMap.

const SettingsScript = preload("res://scripts/settings.gd")
const KEY_ROWS := [
	["pause", "Start or stop the clock"],
	["next_decision", "Go to the next waiting decision"],
	["save", "Save into the current slot"],
	["load", "Choose a save to load"],
	["back", "Close a desk, or open this menu"],
	["explain", "Read the focused control's hint"],
]


static func open(host: Node) -> OptionsPanel:
	var panel := OptionsPanel.new()
	panel.set_title("Options")
	var settings := host.get_node("/root/Settings")

	panel._section("Display")
	var fullscreen := CellToggle.new()
	fullscreen.name = "Fullscreen"
	fullscreen.text = "Fullscreen"
	fullscreen.custom_minimum_size = Vector2(400, 32)
	fullscreen.button_pressed = bool(settings.get_value("display/fullscreen"))
	fullscreen.toggled.connect(func(on: bool) -> void: settings.set_value("display/fullscreen", on))
	panel.body.add_child(fullscreen)
	var calm := CellToggle.new()
	calm.name = "ReducedMotion"
	calm.text = "Reduce motion"
	calm.custom_minimum_size = Vector2(400, 32)
	calm.button_pressed = bool(settings.get_value("display/reduced_motion"))
	calm.toggled.connect(func(on: bool) -> void: settings.set_value("display/reduced_motion", on))
	panel.body.add_child(calm)
	# Dropdowns, never arrow cycles: selectors are dropdowns.
	var scale := OptionButton.new()
	scale.name = "UiScale"
	scale.custom_minimum_size = Vector2(400, 32)
	scale.tooltip_text = "Interface scale"
	for value: float in SettingsScript.UI_SCALES:
		scale.add_item("Interface %d%%" % roundi(value * 100.0))
		if is_equal_approx(value, float(settings.get_value("display/ui_scale"))):
			scale.select(scale.item_count - 1)
	scale.item_selected.connect(func(index: int) -> void: settings.set_value("display/ui_scale", SettingsScript.UI_SCALES[index]))
	panel.body.add_child(scale)
	panel._note("Bigger scales need a bigger window, so the game picks the largest one that fits.")
	var text_size := OptionButton.new()
	text_size.name = "TextSize"
	text_size.custom_minimum_size = Vector2(400, 32)
	text_size.tooltip_text = "Size of reports, situations, the codex and the paper"
	for value: float in SettingsScript.TEXT_SIZES:
		text_size.add_item("Reading text %d%%" % roundi(value * 100.0))
		if is_equal_approx(value, float(settings.get_value("display/text_size"))):
			text_size.select(text_size.item_count - 1)
	text_size.item_selected.connect(func(index: int) -> void: settings.set_value("display/text_size", SettingsScript.TEXT_SIZES[index]))
	panel.body.add_child(text_size)
	var scheme := OptionButton.new()
	scheme.name = "ColorScheme"
	scheme.custom_minimum_size = Vector2(400, 32)
	scheme.tooltip_text = "Colours of the panels, text and buttons"
	for id: String in UiPalette.ORDER:
		scheme.add_item("Colours: %s" % UiPalette.NAMES[id])
		if id == String(settings.get_value("display/color_scheme")):
			scheme.select(scheme.item_count - 1)
	scheme.item_selected.connect(func(index: int) -> void: settings.set_value("display/color_scheme", UiPalette.ORDER[index]))
	panel.body.add_child(scheme)

	panel._section("Sound")
	var master := SoundControl.new()
	master.tooltip_text = "Master volume"
	panel.body.add_child(master)
	panel._slider("MusicVolume", "Music and ambience", "audio/music", settings)
	panel._slider("EffectsVolume", "Effects", "audio/effects", settings)

	panel._section("Gameplay")
	var autosave := CellToggle.new()
	autosave.name = "Autosave"
	autosave.text = "Autosave at the start of each month"
	autosave.custom_minimum_size = Vector2(400, 32)
	autosave.button_pressed = bool(settings.get_value("gameplay/autosave"))
	autosave.toggled.connect(func(on: bool) -> void: settings.set_value("gameplay/autosave", on))
	panel.body.add_child(autosave)
	panel._toggle("PauseOnSituation", "Stop the clock for every situation", "gameplay/pause_on_situation", settings)
	(panel.body.get_child(panel.body.get_child_count() - 1) as Control).tooltip_text = "With this off, major situations follow their own setting below."
	for row: Array in NewsLevels.KINDS:
		# What can lapse is never quiet.
		var stops: Array = NewsLevels.STOPS if row[0] == "vote" else NewsLevels.STOPS.slice(0, 2)
		panel._levels("%sStops" % String(row[0]).capitalize(), row[1], stops, "messages/%s" % row[0], settings,
			"This sets what the clock does on a day like this. Whatever needs your decision will still be waiting in Needs you.")
	panel._toggle("PauseOnMonth", "Stop the clock at the end of each month", "gameplay/pause_on_month", settings)
	panel._toggle("PaperEachMonth", "Open the newspaper each month", "gameplay/paper_each_month", settings)
	panel._toggle("GuideNewCampaigns", "Offer the guided first year in new campaigns", "guide/default", settings)
	panel._levels("TouchesLevel", "My figures", NewsLevels.TOUCHES, "news/touches", settings,
		"The Touches you panel on the dashboard shows what this month did to your own figures, and Big changes only leaves out the small ones. You will always see the decisions that need you.")
	panel._levels("WorldLevel", "World news", NewsLevels.WORLD, "news/world", settings, "The World strip runs along the bottom of the dashboard with the month's headlines from home and abroad.")

	# The version sits at the right end of the Controls heading, so the panel
	# does not grow for it.
	panel._section("Controls")
	var heading: Label = panel.body.get_child(panel.body.get_child_count() - 1)
	var heading_row := HBoxContainer.new()
	heading_row.custom_minimum_size.x = 400
	panel.body.remove_child(heading)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading_row.add_child(heading)
	var version := Label.new()
	version.name = "VersionNote"
	version.theme_type_variation = &"Muted"
	version.set_meta("keep_case", true)
	version.text = GameVersion.text()
	heading_row.add_child(version)
	panel.body.add_child(heading_row)
	panel._key_row("speeds", "%s – %s" % [Keys.label("speed_1"), Keys.label("speed_5")], "Set the clock speed")
	for row in KEY_ROWS:
		panel._key_row(row[0], Keys.label(row[0]), row[1])
	panel._key_row("find", Keys.every("find"), "Find anything by name")

	var done := CellButton.new()
	done.name = "DoneButton"
	done.text = "Done"
	done.custom_minimum_size = Vector2(100, 40)
	done.pressed.connect(panel.close)
	# Bug-report aid shares Done's row: no new line.
	var saves := CellButton.new()
	saves.name = "SavesFolderButton"
	saves.text = "Saves"
	saves.tooltip_text = "Open the folder with your saves, settings and log: " + BugReport.saves_folder_text()
	saves.custom_minimum_size = Vector2(130, 40)
	saves.pressed.connect(BugReport.open_saves_folder)
	var copy := CellButton.new()
	copy.name = "CopyInfoButton"
	copy.text = "Copy info"
	copy.tooltip_text = "Copy the version and system details, to paste into a bug report"
	copy.custom_minimum_size = Vector2(160, 40)
	copy.pressed.connect(func() -> void: BugReport.copy_build_info(host.get_window().size))
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = 400
	for button: Control in [saves, copy, done]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
	panel.body.add_child(row)
	host.add_child(panel)
	done.grab_focus.call_deferred()
	return panel


func _section(text: String) -> void:
	var heading := Label.new()
	heading.theme_type_variation = &"Section"
	heading.text = text
	body.add_child(heading)


func _key_row(id: String, key_text: String, what: String) -> void:
	var row := HBoxContainer.new()
	var key := Label.new()
	key.custom_minimum_size.x = 90
	key.text_overrun_behavior = 3
	key.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	key.text = key_text
	var desc := Label.new()
	desc.name = "KeyRow_%s" % id
	desc.text_overrun_behavior = 3
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.custom_minimum_size.x = 310
	desc.text = what
	row.add_child(key)
	row.add_child(desc)
	body.add_child(row)


func _toggle(node_name: String, text: String, key: String, settings: Node) -> void:
	var toggle := CellToggle.new()
	toggle.name = node_name
	toggle.text = text
	toggle.custom_minimum_size = Vector2(400, 32)
	toggle.button_pressed = bool(settings.get_value(key))
	toggle.toggled.connect(func(on: bool) -> void: settings.set_value(key, on))
	body.add_child(toggle)


## A News dropdown: items read "My figures: big changes only"; the setting keeps the id.
func _levels(node_name: String, label: String, levels: Array, key: String, settings: Node, hint: String) -> void:
	var pick := OptionButton.new()
	pick.name = node_name
	pick.custom_minimum_size = Vector2(400, 32)
	pick.tooltip_text = hint
	for level: Array in levels:
		pick.add_item("%s: %s" % [label, level[1]])
		if level[0] == String(settings.get_value(key)):
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(index: int) -> void: settings.set_value(key, levels[index][0]))
	body.add_child(pick)


func _note(text: String) -> void:
	var note := Label.new()
	note.theme_type_variation = &"Muted"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(400, 0)
	note.text = text
	body.add_child(note)


func _slider(node_name: String, text: String, key: String, settings: Node) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.text_overrun_behavior = 3
	label.custom_minimum_size.x = 220
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var slider := CellSlider.new()
	slider.name = node_name
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = float(settings.get_value(key))
	slider.value_changed.connect(func(v: float) -> void: settings.set_value(key, v))
	row.add_child(label)
	row.add_child(slider)
	body.add_child(row)
