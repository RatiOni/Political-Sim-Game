extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Harness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _back() -> InputEventAction:
	var e := InputEventAction.new()
	e.action = "back"
	e.pressed = true
	return e


func _run() -> void:
	var t = T.new()
	var h = Harness.new(self, "test_politics_escape")
	var app: Node = await h.fresh()
	var domestic: Dictionary = app.snapshot.get("domestic", {}).duplicate(true)
	domestic["formation"] = {"title": "Choose a government", "count": "", "turnout": 0.6, "options": [], "can_decline": false}
	app.snapshot["domestic"] = domestic
	await h.frames(3)
	var overlay = app._politics_overlay
	t.truth(is_instance_valid(overlay), "a pending formation opens the politics desk")
	overlay._input(_back())
	await h.frames(3)
	t.truth(app._politics_overlay == overlay and overlay.is_in_group(Overlay.GROUP), "Escape leaves it open while the formation is pending, the same window, no reopen")

	domestic = domestic.duplicate(true)
	domestic["formation"] = {}
	app.snapshot["domestic"] = domestic
	overlay._input(_back())
	await h.frames(3)
	t.truth(app._politics_overlay == null and not overlay.is_in_group(Overlay.GROUP), "once nothing is pending Escape closes it")
	await h.frames(3)
	t.truth(app._politics_overlay == null, "and it stays closed")
	h.finish()
	quit(t.finish())
