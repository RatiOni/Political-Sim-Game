extends SceneTree

## A desk's room is never cropped (the chamber's
## corners and edges were once cut off): the whole 640 x 420 authoring space lands
## inside the frame, letterboxed on a narrow panel and widened on a wide one.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var view := DeskView.new()
	view.painter = RoomParliament.paint
	view.data = {"factions": [], "bill": "", "division": false, "ayes": 0.5}
	root.add_child(view)
	for frame in [Vector2(480, 420), Vector2(560, 420), Vector2(700, 420), Vector2(1200, 420), Vector2(500, 700)]:
		view.size = frame
		await process_frame
		await process_frame
		var top_left: Vector2 = view.at(Vector2.ZERO)
		var bottom_right: Vector2 = view.at(DeskView.SPACE)
		var inside: bool = top_left.x >= 0.0 and top_left.y >= 0.0 and bottom_right.x <= frame.x + 1.0 and bottom_right.y <= frame.y + 1.0
		t.truth(inside, "%s: the whole chamber fits (%s..%s)" % [frame, top_left, bottom_right])
		var fills: bool = is_equal_approx(bottom_right.x - top_left.x, frame.x) or absf(bottom_right.y - top_left.y - frame.y) <= 1.0
		t.truth(fills, "%s: and fills the frame one way" % frame)
	view.size = Vector2(480, 420)
	await process_frame
	await process_frame
	t.truth(view.left >= 0.0 and view.right <= 640.0, "a narrow frame shows no backdrop beyond the core")
	view.size = Vector2(1200, 420)
	await process_frame
	await process_frame
	t.truth(view.left < 0.0 and view.right > 640.0, "a wide frame shows backdrop either side")
	t.truth(is_zero_approx(view.top) and is_equal_approx(view.bottom, 420.0), "a wide frame shows nothing above or below the core")
	# A tall frame (the desks at 1920x1080) shows ceiling above the core and
	# floor below it, to the frame's edges, so no band is left black.
	view.size = Vector2(500, 700)
	await process_frame
	await process_frame
	t.truth(view.top < 0.0 and view.bottom > 420.0, "a tall frame shows ceiling and floor beyond the core (%.1f..%.1f)" % [view.top, view.bottom])
	t.truth(absf(view.at(Vector2(0, view.top)).y) <= 1.0 and absf(view.at(Vector2(0, view.bottom)).y - 700.0) <= 1.0, "and they reach the frame's top and bottom edges")
	view.queue_free()
	for room in [RoomTreasury, RoomParliament, RoomForeign, RoomRecords, RoomSituation, RoomOpposition]:
		for frame in [Vector2(768, 675), Vector2(300, 473), Vector2(200, 900)]:
			var tall := DeskView.new()
			tall.painter = room.paint
			tall.data = room.data_from({})
			tall.size = frame
			root.add_child(tall)
			await process_frame
			await process_frame
			t.truth(tall.top < 0.0 and tall.bottom > 420.0, "%s paints a %s frame with ceiling and floor showing" % [room.resource_path.get_file(), frame])
			tall.queue_free()
	# The records room's drawer a hair open, just after it starts and just before
	# it shuts: a shape too thin to triangulate. The gate fails this file on the
	# engine's ERROR line, so painting those two moments is the check.
	var records := DeskView.new()
	records.painter = RoomRecords.paint
	records.data = RoomRecords.data_from({})
	records.size = Vector2(768, 675)
	root.add_child(records)
	records.set_process(false)
	await process_frame
	var painted := [0]
	records.draw.connect(func() -> void: painted[0] += 1)
	for clock: float in [0.0025, PI / 0.22 - 0.0025]:
		records._clock = clock
		records.queue_redraw()
		await process_frame
	t.equal(painted[0], 2, "the records room was painted at both ends of the drawer's slide")
	records.queue_free()
	quit(t.finish())
