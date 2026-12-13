extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _col(w: WireLog, i: int) -> Color:
	return (w.get_child(i) as Label).get_theme_color("font_color")


func _run() -> void:
	var t = TestSupportScript.new()
	var w := WireLog.new()
	root.add_child(w)
	w.show_rows(["Old news."], "none")
	w.show_rows(["Old news.", "Fresh news."], "none")
	t.equal(w.get_child_count(), 2, "two rows")
	t.equal(_col(w, 1), UiPalette.TEXT, "a fresh row is bright at t=0")
	t.equal(_col(w, 0), UiPalette.TEXT_DIM, "the older row rests")
	w._process(0.3)
	var mid := _col(w, 1)
	t.truth(mid != UiPalette.TEXT and mid != UiPalette.TEXT_DIM, "it steps down in between")
	w._process(1.2)
	t.equal(_col(w, 1), UiPalette.TEXT_DIM, "and rests after a second")
	quit(t.finish())
