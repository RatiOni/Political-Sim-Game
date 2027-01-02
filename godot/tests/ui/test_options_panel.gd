extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const KEY_ACTIONS := ["pause", "next_decision", "save", "load", "back", "explain"]


func _initialize() -> void:
	_run.call_deferred()


func _seen(scroll: ScrollContainer) -> bool:
	var focus := root.gui_get_focus_owner()
	return focus != null and scroll.get_global_rect().grow(1.0).encloses(focus.get_global_rect())


func _run() -> void:
	var t = TestSupportScript.new()
	var settings: Node = root.get_node("Settings")
	var saved_path: String = settings.path
	settings.path = "user://test_options_settings.cfg"
	root.size = Vector2i(1280, 720)  # the smallest window: Options has to scroll
	root.content_scale_size = root.size
	var host := Control.new()
	root.add_child(host)
	var panel := OptionsPanel.open(host)
	for i in 4:
		await process_frame
	t.truth(Overlay.any_open(self), "options open as an overlay")

	# The keyboard focus is on screen from the start and after every Tab.
	var scroll: ScrollContainer = panel.find_child("OverlayScroll", true, false)
	t.truth(scroll.get_v_scroll_bar().visible, "at 720 the panel scrolls")
	t.truth(root.gui_get_focus_owner() == panel.find_child("Fullscreen", true, false), "the focus starts on the first setting")
	t.truth(_seen(scroll), "and it is on screen")
	var hidden := 0
	var deepest := 0
	for i in FocusRing.stops(panel).size():
		FocusRing.step(panel, true, true)
		await process_frame
		await process_frame
		deepest = maxi(deepest, scroll.scroll_vertical)
		if not _seen(scroll):
			hidden += 1
	t.equal(hidden, 0, "no Tab stop is off screen")
	t.truth(deepest > 0 and scroll.scroll_vertical < deepest, "the panel follows the focus down and back up")

	var autosave: CellToggle = panel.find_child("Autosave", true, false)
	autosave.button_pressed = not bool(settings.get_value("gameplay/autosave"))
	t.equal(settings.get_value("gameplay/autosave"), autosave.button_pressed, "the autosave switch is the setting")
	var music: CellSlider = panel.find_child("MusicVolume", true, false)
	music.value = 0.3
	t.near(float(settings.get_value("audio/music")), 0.3, 0.0001, "the music slider is the setting")
	var scale: OptionButton = panel.find_child("UiScale", true, false)
	t.truth(scale != null and scale.get_script() == null, "the interface scale is a plain dropdown, not an arrow cycle")
	t.equal(scale.item_count, 3, "three interface scales are offered")
	var text_size: OptionButton = panel.find_child("TextSize", true, false)
	t.truth(text_size != null and text_size.item_count >= 2, "and so is the reading text size")

	for action in KEY_ACTIONS:
		var row: Label = (panel.find_child("KeyRow_%s" % action, true, false) as Label).get_parent().get_child(0)
		t.truth(row != null and row.text.contains(Keys.label(action)), "the key list shows the real key for %s" % action)
	# Find has two keys and the list names both; an action with one reads as its label.
	var found: Label = (panel.find_child("KeyRow_find", true, false) as Label).get_parent().get_child(0)
	t.truth(found.text.contains(Keys.label("find")) and found.text.ends_with("or /"), "the key list names both Find keys (%s)" % found.text)
	t.equal(Keys.every("pause"), Keys.label("pause"), "a single key reads as itself")

	(panel.find_child("DoneButton", true, false) as Button).pressed.emit()
	await process_frame
	t.truth(not Overlay.any_open(self), "Done closes the options")
	DirAccess.remove_absolute(settings.path)
	settings.path = saved_path
	settings.load_from_disk()
	quit(t.finish())
