extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	t.equal(InitiativeLook.KINDS, InitiativeSim.KINDS, "the look covers exactly the kinds the sim runs")
	var colours := {}
	var marks := {}
	for kind in InitiativeLook.KINDS:
		colours[InitiativeLook.colour(kind).to_html()] = true
		marks[InitiativeLook.mark(kind)] = true
		t.truth(InitiativeLook.mark(kind).length() == 2, "%s has a two-letter mark" % kind)
		t.truth(InitiativeLook.style(kind) in ["solid", "dashed", "double", "cut", "fork"], "%s has a known thread style" % kind)
	t.equal(colours.size(), InitiativeLook.KINDS.size(), "every kind has its own colour")
	t.equal(marks.size(), InitiativeLook.KINDS.size(), "and its own mark")
	t.equal(InitiativeLook.style("sanction"), "cut", "a sanction is a cut thread")
	t.equal(InitiativeLook.style("play_off"), "fork", "playing powers off forks")
	t.equal(InitiativeLook.colour("nonsense"), UiPalette.TEXT_DIM, "an unknown kind is dim, not a crash")
	t.equal(InitiativeLook.mark("nonsense"), "??", "and marked as unknown")
	quit(t.finish())
