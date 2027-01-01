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
