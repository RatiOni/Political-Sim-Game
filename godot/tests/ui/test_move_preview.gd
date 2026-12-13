extends SceneTree

## A THIS MONTH choice previews before it spends.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


## The open preview, by type among the open overlays. Not by name: a new one
## opened while the last is still fading out is renamed by the engine, which
## made this test fail under load.
func _preview() -> MovePreview:
	for node in get_nodes_in_group(Overlay.GROUP):
		if node is MovePreview:
			return node
	return null


## Wait for the thing itself, frame by frame, up to `limit` frames.
func _until(check: Callable, limit := 300) -> bool:
	for _i in limit:
		if check.call():
			return true
		await process_frame
	return check.call()


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_move_preview")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	game._state.player.political_capital = 60.0
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	var moves: Array = app.snapshot.get("this_month", [])
	t.truth(not moves.is_empty(), "sanity: the month offers choices")
	var move: Dictionary = moves[0]
	var pc: float = game._state.player.political_capital

	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(2)
		app._this_month._rows[0].pressed.emit()
		var opened: bool = await _until(func() -> bool: return _preview() != null)
		var preview := _preview()
		t.truth(opened and preview != null, "%d: a click opens the preview" % size.y)
		if preview == null:
			continue
		t.near(game._state.player.political_capital, pc, 0.0001, "%d: and spends nothing" % size.y)
		var text := ""
		for label in preview.find_children("*", "Label", true, false):
			text += (label as Label).text + "\n"
		t.truth(text.to_lower().contains(String(move["label"]).to_lower()), "%d: it names the choice" % size.y)
		t.truth(text.to_lower().contains(CostLabel.text(move).to_lower()), "%d: and its cost (%s)" % [size.y, CostLabel.text(move)])
		var not_now: Button = preview.find_child("NotNow", true, false)
		var do_it: Button = preview.find_child("DoIt", true, false)
		# Layout lands after the preview exists: wait for the button's own width.
		await _until(func() -> bool: return do_it.size.x >= do_it.get_combined_minimum_size().x and do_it.size.x > 0.0)
		t.truth(not CellFit.elided(not_now) and not CellFit.elided(do_it), "%d: both buttons read whole (%s)" % [size.y, do_it.text])
		var frame: Control = preview.find_child("OverlayScroll", true, false)
		t.truth(frame.get_global_rect().end.y <= float(size.y), "%d: inside the window" % size.y)
		not_now.pressed.emit()
		t.truth(await _until(func() -> bool: return _preview() == null), "%d: Not now closes it" % size.y)
		t.near(game._state.player.political_capital, pc, 0.0001, "%d: still nothing spent" % size.y)

	app._this_month._rows[0].pressed.emit()
	t.truth(await _until(func() -> bool: return _preview() != null), "a third click opens it again")
	if _preview() != null:
		(_preview().find_child("DoIt", true, false) as Button).pressed.emit()
	t.truth(await _until(func() -> bool: return game._state.player.political_capital < pc), "Do it takes the move and spends its cost")
	t.truth(await _until(func() -> bool: return _preview() == null), "and closes the preview")
	h.finish()
	quit(t.finish())
