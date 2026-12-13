extends SceneTree

## U3 (18 Nov review): the bill desk's status line beside TABLE showed
## "SELECT A BILL TO P…" at 720 while a bill was already selected. With a bill
## selected and nothing done yet, the line is empty; a message after an action
## is shown, and whole in its hover.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_bill_status_720")
	var app: Node = await h.fresh("government")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		app._open_legislation()
		await h.frames(4)
		var status: Label = app.find_child("LegislationPanel", true, false).find_child("LegislationStatus", true, false)
		t.truth(app._selected_bill_id != "", "%d: sanity: a bill is selected" % size.y)
		t.equal(status.text, "", "%d: with a bill selected and nothing done, no stale prompt (%s)" % [size.y, status.text])
		app._set_legislation_status("Withdrawal refused: no bill is before the chamber")
		await h.frames(2)
		t.equal(status.tooltip_text, status.text, "%d: a message after an action is shown, whole in its hover" % size.y)
		t.truth(status.text != "", "%d: and not blank" % size.y)
		app._go_to_desk("map")
		await h.frames(2)
	h.finish()
	quit(t.finish())
