extends SceneTree

## A desk's room squeezed to a sliver must paint nothing rather than scale to
## ~0 and ask its painter for hundreds of thousands of repeats (which ran the
## game out of memory: "Parameter mem is null" from room_treasury._span).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var calls := [0]
	var view := DeskView.new()
	view.painter = func(_v: DeskView, _t: float, _d: Dictionary) -> void: calls[0] += 1
	root.add_child(view)
	view.size = Vector2(900, 1)
	await process_frame
	await process_frame
	t.equal(calls[0], 0, "a one-pixel-high room is not painted")
	t.truth(view.right - view.left < 5000.0, "and its visible span stays sane (%.0f)" % (view.right - view.left))
	view.size = Vector2(900, 300)
	await process_frame
	await process_frame
	t.truth(calls[0] > 0, "a normal room paints")
	t.truth(view.right - view.left < 5000.0, "over a sane span (%.0f)" % (view.right - view.left))
	quit(t.finish())
