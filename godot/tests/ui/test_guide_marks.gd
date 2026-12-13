extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var marks := GuideMarks.new()
	marks.set_target(Rect2(100, 100, 80, 30))  # before the tree, as the card does
	root.add_child(marks)
	await process_frame
	t.equal(marks.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the marks never take a click meant for the target")
	var seen := {}
	for i in 60:
		marks._process(0.05)
		seen[marks.level()] = true
	t.truth(seen.size() >= 3 and seen.size() <= 4, "the pulse steps through a few levels, never a smooth fade")
	for level in seen:
		t.truth(level >= 0.55, "the marks never fade below readable")
	quit(t.finish())
