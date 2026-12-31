extends SceneTree

## Election night on the real dashboard: it opens after an election and at no
## other time, the politics desk waits for it, and watching, skipping or going
## without it leave the same game.

const T = preload("res://scripts/native/testing/test_support.gd")
const Harness = preload("res://tests/ui/app_harness.gd")
const Moment = preload("res://scripts/ui/stage/election_night/moment.gd")
const MapView = preload("res://scripts/ui/stage/election_night/map.gd")
const Board = preload("res://scripts/ui/stage/election_night/board.gd")


class Other extends Control:
	signal finished

	func skip() -> void:
		finished.emit()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = Harness.new(self, "test_election_night")
	var watched: Dictionary = await _watched(t, h)
	await _loaded_into_new(t, h)
	_rows_hold_still(t)
	await _skipped(t, h, watched)
	await _without(t, h, watched)
	await _reduced_motion(t, h)
	await _behind_another(t, h)
	await _paper_follows(t, h)
	await _early_colour(t)
	h.finish()
	quit(t.finish())


func _watched(t, h) -> Dictionary:
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.tick(3)
	t.truth(_night(app) == null, "an ordinary day has no election night")
	var cues: Array[String] = []
	app.sfx_cued.connect(func(cue: String) -> void: cues.append(cue))
	await _election(h, app)
	var night = _night(app)
	t.truth(night != null, "an election opens the count")
	if night == null:
		return {}
	var state: GameState = app._game._state
	var before: Dictionary = state.to_dict()
	t.truth(cues.has("election_result"), "with the election sound")
	t.truth(app._clock_held(), "the clock waits")
	t.truth(not is_instance_valid(app._politics_desk), "the politics desk waits for the count")
	t.truth(night.total() > 0 and night.declared() < night.total(), "not every region has declared at once")
	var first: int = night.declared()
	night.advance(3.0)
	var later: int = night.declared()
	t.truth(later > first and later < night.total(), "regions declare one after another")
	night.advance(60.0)
	t.truth(night.complete() and night.declared() == night.total(), "and all of them in the end")
	t.equal(state.to_dict(), before, "watching changes nothing")
	var national := ", %d%% turnout" % roundi(100.0 * state.election_history[-1].turnout)
	t.truth(night._result.text.contains(national), "the result gives the national turnout (%s)" % night._result.text)
	t.truth(await _built(night._map), "the map is built within a few frames")
	t.truth(night._map._edges.values().all(func(e: PackedVector2Array) -> bool: return e.size() >= 8),
		"every region has its border on the map")
	await _fits(t, h, app, night, Vector2i(1920, 1080))
	await _fits(t, h, app, night, Vector2i(1280, 720))
	night.skip()
	await h.frames(8)
	t.truth(_night(app) == null, "continue closes it")
	await _leave_the_table(h)
	t.truth(is_instance_valid(app._politics_desk), "then the table, and the politics desk opens as before")
	t.equal(state.to_dict(), before, "closing changes nothing")

	app._do_save()
	t.truth(app._do_load(), "the game with the election saves and loads")
	await h.frames(8)
	t.truth(int(app.snapshot.stage.election_night.get("count", 0)) > 0, "the loaded game still holds that election")
	t.truth(not _count_waiting(app), "but loading it never replays the count")
	return before


## A new campaign has counted nothing yet: loading an election into it must not
## play that election.
func _loaded_into_new(t, h) -> void:
	var app: Node = await h.fresh("government")
	await h.tick(3)
	t.truth(app._do_load(), "the save with an election loads into a new campaign")
	await h.frames(8)
	t.truth(int(app.snapshot.stage.election_night.get("count", 0)) > 0 and not _count_waiting(app),
		"and its count is not played")


## Before anything is counted the party rows stay where the parties sit.
func _rows_hold_still(t) -> void:
	var board = Board.new([{"id": "right", "name": "Right", "colour": Color.RED, "mine": false},
		{"id": "left", "name": "Left", "colour": Color.BLUE, "mine": false}], 177)
	board.show_count({"right": 0, "left": 0}, {"right": 0.0, "left": 0.0})
	board.snap()
	t.equal([board._slot["right"], board._slot["left"]], [0.0, 1.0], "rows with nothing counted do not move")
	board.free()


func _skipped(t, h, watched: Dictionary) -> void:
	var app: Node = await h.fresh("government")
	await h.tick(3)  # the same days as the first campaign
	await _election(h, app)
	var night = _night(app)
	t.truth(night != null, "a second campaign gets its own count")
	if night == null:
		return
	night.skip()
	t.truth(night.complete(), "the first skip shows the final result")
	await h.frames(2)
	t.truth(_night(app) == night, "and stays on it")
	night.skip()
	await h.frames(8)
	t.truth(_night(app) == null, "the second closes it")
	t.equal(app._game._state.to_dict(), watched, "skipping gives the same game as watching")


func _without(t, h, watched: Dictionary) -> void:
	var app: Node = await h.fresh("government")
	app._stage.features.erase("election_night")
	await h.tick(3)
	await _election(h, app)
	t.truth(_night(app) == null, "no feature, no count")
	await _leave_the_table(h)
	t.truth(is_instance_valid(app._politics_desk), "and the politics desk follows the table")
	t.equal(app._game._state.to_dict(), watched, "the same game as if it were never there")


func _reduced_motion(t, h) -> void:
	var app: Node = await h.fresh("government")
	var settings: Node = root.get_node("Settings")
	settings.set_value("display/reduced_motion", true)
	await _election(h, app)
	var night = _night(app)
	t.truth(night != null and night.complete() and night.declared() == night.total(),
		"reduced motion shows the final result at once")
	settings.set_value("display/reduced_motion", false)


func _behind_another(t, h) -> void:
	var app: Node = await h.fresh("government")
	var other := Other.new()
	app._stage.show_moment(other)
	await h.frames(2)
	await _election(h, app)
	t.truth(_night(app) == null, "the count waits for the moment already on screen")
	t.truth(not is_instance_valid(app._politics_desk), "and so does the politics desk")
	other.finished.emit()
	await h.frames(8)
	t.truth(_night(app) != null, "then the count opens")
	t.truth(not is_instance_valid(app._politics_desk), "still before the politics desk")


## A moment on screen as the month turns holds the month paper, which follows it.
func _paper_follows(t, h) -> void:
	var app: Node = await h.fresh("government")
	var settings: Node = root.get_node("Settings")
	settings.set_value("gameplay/paper_each_month", true)
	var other := Other.new()
	app._stage.show_moment(other)
	await h.frames(2)
	var state: GameState = app._game._state
	state.day = Calendar.days_in_month(state.year, state.month)
	app._apply_day_result(app._game.advance_day())
	await h.frames(4)
	var papers := func() -> Array:
		return get_nodes_in_group(Overlay.GROUP).filter(func(n: Node) -> bool: return n is FrontPage)
	t.truth(papers.call().is_empty(), "the month paper waits while a moment is up")
	other.finished.emit()
	await h.frames(8)
	t.truth(not papers.call().is_empty(), "and comes after it")
	settings.set_value("gameplay/paper_each_month", false)


## The map is built over several frames: a colour given early (Skip, reduced
## motion) is still painted.
func _early_colour(t) -> void:
	var map = MapView.new({}, [])
	map.reveal("vashtera", Color.RED, 1.0, "40%")
	map.size = Vector2(900, 600)
	root.add_child(map)
	t.truth(not map.built(), "building does not stall the frame it opens in")
	t.truth(await _built(map), "and the map is built after some frames")
	var tone: Color = map._overlay.get_pixelv(map._cells["vashtera"][0])
	t.truth(tone.r > 0.9 and tone.g < 0.1 and tone.a > 0.5, "with the colour given before it was ready")
	# The last declaration ends at at + WIPE, and (at + WIPE - at) / WIPE can come
	# out a hair under one: no tile may be left in the bright leading edge.
	var edge := func() -> bool:
		return map._cells["vashtera"].any(func(c: Vector2i) -> bool: return map._overlay.get_pixelv(c).a > 0.85)
	map.reveal("vashtera", Color.RED, 0.5, "40%")
	t.truth(edge.call(), "half way, the filling edge is bright")
	map.reveal("vashtera", Color.RED, 1.0 - 1e-12, "40%")
	t.truth(not edge.call(), "a hair under one is all filled")
	map.queue_free()


func _built(map: Control) -> bool:
	for _frame in 900:
		if map.built():
			return true
		await process_frame
	return false


## Nothing off the screen, a map and chamber big enough to read, and no two
## region captions on top of each other.
func _fits(t, h, app: Node, night: Control, window: Vector2i) -> void:
	root.size = window
	app._resize_layout()
	await h.frames(3)
	var screen := Rect2(Vector2.ZERO, Vector2(window)).grow(1.0)
	var button := night.find_child("ElectionNightButton", true, false) as Control
	t.truth(screen.encloses(button.get_global_rect()), "the button is on screen at %s" % window)
	t.truth(night._map.size.x >= 500.0 and night._map.size.y >= 350.0 and screen.encloses(night._map.get_global_rect()),
		"the map has room at %s (%s)" % [window, night._map.size])
	t.truth(night._board.size.y >= 320.0 and screen.encloses(night._board.get_global_rect()),
		"and so has the chamber at %s (%s)" % [window, night._board.size])
	var boxes: Array = night._map.captions().values().map(func(c: Dictionary) -> Rect2: return c["box"])
	var clashes: Array = []
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			if (boxes[i] as Rect2).intersects(boxes[j]):
				clashes.append([boxes[i], boxes[j]])
	t.equal(clashes, [], "region captions stay apart at %s" % window)
	t.truth(boxes.size() == app._game._state.regions.size(), "every region is named at %s" % window)
	var longest := ""
	for party: Dictionary in night._parties.values():
		longest = party["name"] if String(party["name"]).length() > longest.length() else longest
	var line: String = night.TURNOUT % [night.NO_MAJORITY % [longest, 177, 177], 100]
	var label: Label = night._result
	var width := label.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x
	t.truth(width > 0.0 and width <= label.size.x, "the longest result line fits at %s (%.0f of %.0f)" % [window, width, label.size.x])


## The first scheduled election of a new campaign, reached the way the clock
## reaches it.
func _election(h, app: Node) -> void:
	var state: GameState = app._game._state
	state.turn = 47
	state.year = 1997
	state.month = 2
	state.day = 28
	state.active_budget.year = state.year  # or the save check refuses the jump
	app._apply_day_result(app._game.advance_day())
	await h.frames(8)


## A government to form sets the morning-after table before the desk list.
func _leave_the_table(h) -> void:
	for frame: Node in get_nodes_in_group(Overlay.GROUP):
		if frame.get("moment") != null and frame.moment.name == &"CoalitionTable":
			frame.close()
	await h.frames(8)


func _count_waiting(app: Node) -> bool:
	return _night(app) != null or app._stage._queue.any(func(m: Control) -> bool: return m.get_script() == Moment)


func _night(app: Node) -> Control:
	var frame = app._stage._current
	if frame != null and frame.moment.get_script() == Moment:
		return frame.moment
	return null
