extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	# The word must agree with the figure beside it, which is rounded to a whole percent.
	t.equal(NativeGameScript._stability_label(0.548), NativeGameScript._stability_label(0.55), "55% reads the same however it rounds")
	t.equal(NativeGameScript._stability_label(0.544), NativeGameScript._stability_label(0.54), "and 54% stays below the line")
	t.equal(NativeGameScript._stability_label(0.75), "Solid", "thresholds are unchanged")
	quit(t.finish())
