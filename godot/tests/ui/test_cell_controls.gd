extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var box := VBoxContainer.new()
	root.add_child(box)

	var toggle := CellToggle.new()
	toggle.text = "Autosave"
	box.add_child(toggle)
	var seen := [false]
	toggle.toggled.connect(func(on: bool) -> void: seen[0] = on)
	toggle.button_pressed = true
	t.truth(seen[0], "a cell toggle reports toggled like a CheckButton")

	var cycle := CellCycle.new()
	for s in ["A", "B", "C"]:
		cycle.add_item(s)
	box.add_child(cycle)
	var picked := [-1]
	cycle.item_selected.connect(func(i: int) -> void: picked[0] = i)
	cycle.pressed.emit()
	t.equal(cycle.selected, 1, "pressing a cycle advances it")
	t.equal(picked[0], 1, "and reports the new index")
	cycle.select(2)
	cycle.pressed.emit()
	t.equal(cycle.selected, 0, "and wraps at the end")

	cycle.clear()
	t.equal(cycle.item_count, 0, "clear empties the cycle")
	t.equal(cycle.selected, -1, "and deselects")
	for s in ["A", "B", "C", "D"]:
		cycle.add_item(s)
	cycle.add_item("E")
	cycle.set_item_metadata(1, {"k": 7})
	t.equal(cycle.get_item_metadata(1), {"k": 7}, "metadata round-trips")
	t.truth(cycle.get_item_metadata(0) == null, "metadata defaults to null")
	cycle.set_item_disabled(1, true)
	cycle.set_item_disabled(2, true)
	t.truth(cycle.is_item_disabled(1) and not cycle.is_item_disabled(0), "disabled flag is per item")
	cycle.select(0)
	cycle.pressed.emit()
	t.equal(cycle.selected, 3, "stepping forward skips disabled items")
	cycle.select(3)
	cycle._gui_input(_key("ui_left"))
	t.equal(cycle.selected, 0, "and stepping back skips them too")
	picked[0] = -1
	cycle.select(0)
	t.equal(picked[0], -1, "select emits nothing")
	cycle.select(1)
	t.equal(cycle.ink(), UiPalette.TEXT_FAINT, "a disabled selected item inks faint")
	for i in cycle.item_count:
		cycle.set_item_disabled(i, true)
	cycle.select(0)
	cycle.pressed.emit()
	t.equal(cycle.selected, 0, "all disabled: stepping does nothing")

	var slider := CellSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	box.add_child(slider)
	slider.value = 0.5
	var size_before := slider.get_combined_minimum_size()
	slider.value = 0.95
	t.equal(slider.get_combined_minimum_size(), size_before, "a slider never resizes with its value")

	var ended := []
	slider.drag_ended.connect(func(c: bool) -> void: ended.append(c))
	slider.size = Vector2(300, 24)
	slider.value = 0.0
	slider._gui_input(_mouse(true, 200.0))
	slider._gui_input(_mouse(false, 200.0))
	t.equal(ended, [true], "drag_ended(true) after a click that moves the value")
	slider._gui_input(_mouse(true, 200.0))
	slider._gui_input(_mouse(false, 200.0))
	t.equal(ended, [true, false], "drag_ended(false) when the value did not move")
	slider.editable = false
	var before := slider.value
	slider._gui_input(_key("ui_right"))
	slider._gui_input(_mouse(true, 20.0))
	t.equal(slider.value, before, "a non-editable slider ignores input")

	var button := CellButton.new()
	button.text = "Resume"
	box.add_child(button)
	var w := button.get_combined_minimum_size()
	button.text = "Exit to main menu"
	t.equal(button.get_combined_minimum_size(), w, "a cell button's size is fixed, not its text's")
	button.set_meta("active", true)
	t.equal(button.ink(), UiPalette.GOLD, "an active cell button inks gold")
	var narrow := CellCycle.new()
	narrow.add_item("Administrative mission — 10 PC")
	var font := narrow.get_theme_default_font()
	var fitted := narrow.fitted_text(font, 13, 120.0)
	t.truth(fitted.begins_with("< ADMIN") and fitted.ends_with("…>"), "a too-wide cycle trims its item, not to an empty bracket")
	quit(t.finish())


func _key(action: String) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	return e


func _mouse(down: bool, x: float) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = Vector2(x, 10)
	return e
