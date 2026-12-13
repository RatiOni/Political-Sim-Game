extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(GradeStamp.ink_for("A"), UiPalette.GOLD, "A is gold")
	t.equal(GradeStamp.ink_for("C"), UiPalette.TEXT, "C is cream")
	t.equal(GradeStamp.ink_for("E"), UiPalette.TEXT_DIM, "E is dim")
	t.truth(GradeStamp.ink_for("E") != UiPalette.BAD, "a poor grade is never alarm red")

	var stamp := GradeStamp.new()
	stamp.set_grade("A")  # before the tree, as the term report does
	root.add_child(stamp)
	t.equal(stamp.get_combined_minimum_size(), Vector2(112, 112), "the stamp is a fixed 112x112")
	t.equal(stamp.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the stamp never takes input")

	stamp.set_grade("B")
	var b := stamp.cells()
	stamp.set_grade("B")
	t.equal(stamp.cells(), b, "the same grade wears the same way")
	stamp.set_grade("A")
	var a := stamp.cells()
	stamp.set_grade("E")
	t.truth(a != stamp.cells(), "A and E are different stamps")
	quit(t.finish())
