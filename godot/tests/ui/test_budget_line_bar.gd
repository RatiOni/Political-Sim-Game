extends SceneTree

## The budget gauge: target and actual are separate, and neither they nor the
## trend ever change its size.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _press(bar: BudgetLineBar, pressed: bool, x: float) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = Vector2(x, 12)
	bar._gui_input(event)


func _run() -> void:
	var t = TestSupportScript.new()
	var bar := BudgetLineBar.new()
	root.add_child(bar)
	bar.size = Vector2(300, 30)
	bar.value = 0.2
	bar.actual = 0.1
	await process_frame
	t.truth(is_equal_approx(bar.ratio, 0.2 / BudgetLineBar.SCALE), "the target sets the slider position")
	t.truth(not bar.show_readout, "the page prints the figure, not the gauge")

	var fixed := bar.size
	for state in [[0.0, ""], [0.4, "up"], [0.9, "down"], [0.2, ""]]:
		bar.actual = state[0]
		bar.trend = state[1]
		await process_frame
		t.equal(bar.size, fixed, "size holds at actual %s, trend '%s'" % state)
	t.truth(is_equal_approx(bar.value, 0.2), "actual and trend leave the target alone")
	bar.value = 0.3
	t.truth(is_equal_approx(bar.actual, 0.2), "the target leaves actual alone")
	bar.value = 0.9
	t.truth(is_equal_approx(bar.value, BudgetLineBar.SCALE), "the target stops at the bar's full width")

	var ended: Array = []
	bar.drag_ended.connect(func(moved: bool) -> void: ended.append(moved))
	bar.value = 0.2
	_press(bar, true, 40.0)
	_press(bar, false, 40.0)
	t.truth(bar.value < 0.2, "a press sets the target from x")
	t.equal(ended, [true], "the release reports the target moved")
	_press(bar, true, 40.0)
	_press(bar, false, 40.0)
	t.equal(ended, [true, false], "a press on the same spot reports no move")

	bar.editable = false
	var locked := bar.value
	_press(bar, true, 200.0)
	t.truth(is_equal_approx(bar.value, locked), "a locked bar ignores the mouse")
	var fresh := BudgetLineBar.new()
	root.add_child(fresh)
	fresh.actual = 0.1
	t.equal(fresh.pulse, 0.0, "the first figure is not a month landing")
	fresh.actual = 0.1
	t.equal(fresh.pulse, 0.0, "the same figure again does not pulse")
	fresh.actual = 0.12
	t.equal(fresh.pulse, 1.0, "money landing pulses the band")
	t.equal(BudgetLineBar.band(8, 5.0, 10, "up"), 1, "rising: a cell between actual and target is banded")
	t.equal(BudgetLineBar.band(12, 5.0, 10, "up"), 0, "rising: a cell past the target is not")
	t.equal(BudgetLineBar.band(3, 5.0, 10, "up"), 0, "rising: a filled cell is not")
	t.equal(BudgetLineBar.band(8, 12.0, 5, "down"), -1, "falling: a cell it is leaving is banded")
	t.equal(BudgetLineBar.band(3, 12.0, 5, "down"), 0, "falling: a cell below the target is not")
	t.equal(BudgetLineBar.band(8, 12.0, 5, ""), 0, "settled: no band")
	quit(t.finish())
