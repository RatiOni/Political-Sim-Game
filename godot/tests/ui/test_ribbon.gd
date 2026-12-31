extends SceneTree

## The ribbon-cutting: a finished programme gets a short ceremony over the map
## (glide, scaffold, building, lights, date stamp, back). It changes nothing in
## the game, waits for the map, and a load replays nothing.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var t = TestSupportScript.new()
var h
var app: Node
var game: Node
var map: ArdeniaMap
var stage: Node
var cues: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	h = AppHarness.new(self, "test_ribbon")
	var first: Node = await h.fresh("government")
	_boot(first)
	game = root.get_node("NativeGame")
	await _test_nothing_at_the_start()
	await _test_watching()
	await _test_keeping_pace()
	await _test_skipping()
	await _test_two_at_once()
	await _test_waits_for_the_map()
	await _test_old_news()
	await _test_reduced_motion()
	await _test_a_load_replays_nothing()
	h.finish()
	quit(t.finish())


func _boot(dashboard: Node) -> void:
	app = dashboard
	app._paused = true
	map = app.get_node("%ArdeniaMap")
	stage = app._stage
	app.sfx_cued.connect(func(cue: String) -> void: cues.append(cue))


func _test_nothing_at_the_start() -> void:
	await h.frames(5)
	t.truth(stage.features.has("ribbon"), "the stage loads the ribbon feature")
	t.truth(not stage.busy(), "a new campaign has nothing to cut a ribbon on")


func _test_watching() -> void:
	# The player zoomed out: the ceremony works from there, it does not redraw the map closer.
	map.zoom_out()
	map.zoom_out()
	var home := _view()
	t.equal(map.tile_px, ArdeniaMap.LEVELS[0], "sanity: the player is zoomed out")
	cues.clear()
	await _finish([["zavost", "industrial_recovery"]])
	var ceremony := _ceremony()
	t.truth(ceremony != null, "a finished programme gets its ceremony")
	if ceremony == null:
		return
	var painted := [0]
	(ceremony.get_child(0) as Control).draw.connect(func() -> void: painted[0] += 1)
	t.truth(app._clock_held(), "the ceremony holds the clock")
	var state: Dictionary = game._state.to_dict()
	var cell := _cell("zavost", "industrial_recovery")
	t.truth(map.construction.get(cell, [""])[0] == "scaffold", "the new building starts in scaffolding")
	t.equal(map.tile_px, ArdeniaMap.LEVELS[0], "the ceremony leaves the zoom alone")
	t.equal(ceremony.stamp, RegionHistory.month_year(app.snapshot["date"], game._state.turn), "the stamp names the month and year")
	while is_instance_valid(ceremony) and ceremony._t < 3.6:
		await process_frame
	t.truth(_ceremony() == ceremony and not map.construction.has(cell), "it fades over the finished building, not a scaffold")
	await _until_idle()
	t.truth(painted[0] > 0, "the close-up is painted")
	t.truth(not app._clock_held(), "the clock is free after it")
	t.equal(game._state.to_dict(), state, "watching changes nothing")
	t.equal(_view(), home, "the view is where the player left it")
	t.equal(cues.count("confirm"), 1, "the stamp lands with one sound")


func _test_keeping_pace() -> void:
	# The closest level, looking at a far corner, so the camera has a way to go.
	map.zoom_in()
	map.zoom_in()
	map.centre_on(Vector2.ZERO)
	var start: Vector2 = _view()[1]
	await _finish([["sela", "industrial_recovery"]])
	var ceremony := _ceremony()
	t.truth(ceremony != null, "sanity: a ceremony to glide with")
	if ceremony == null:
		return
	var site := map.programme_point("sela", "industrial_recovery")
	var at_draw: Array[Vector2] = []
	(ceremony.get_child(0) as Control).draw.connect(func() -> void: at_draw.append(map.map_to_local(site)))
	var worst := 0.0
	var until := Time.get_ticks_msec() + 700
	while Time.get_ticks_msec() < until:
		await process_frame
		if not at_draw.is_empty():
			worst = maxf(worst, at_draw[-1].distance_to(map.map_to_local(site)))
	t.truth((_view()[1] as Vector2).distance_to(start) > 0.02, "sanity: the camera travels")
	t.truth(worst < 0.5, "the close-up is drawn where the map is, not a frame behind (%.1f px)" % worst)
	_escape()
	await h.frames(3)


func _test_skipping() -> void:
	var home := _view()
	await _finish([["vashtera", "public_works"]])
	t.truth(_ceremony() != null, "the next programme gets a ceremony too")
	var state: Dictionary = game._state.to_dict()
	await create_timer(0.4).timeout  # the map has painted the scaffold by now
	var with_scaffold: int = map.ascii._last_key
	_escape()
	t.truth(map.ascii._last_key != with_scaffold, "a skip repaints the ground at once: no scaffold is left on it")
	await h.frames(3)
	t.truth(not stage.busy() and not app._clock_held(), "Escape skips it")
	t.equal(game._state.to_dict(), state, "skipping changes nothing either")
	t.equal(_view(), home, "and the view is back at once")
	t.truth(not map.construction.has(_cell("vashtera", "public_works")), "with the building standing")


func _test_two_at_once() -> void:
	await _finish([["sela", "clinic_network"], ["zavost", "public_works"]])
	var first := _ceremony()
	t.truth(first != null and stage.busy(), "two finishing at once: the first ceremony plays")
	_escape()
	await h.frames(3)
	var second := _ceremony()
	t.truth(second != null and second != first, "and the next one follows")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(root.size) / 2.0
	root.push_input(click)
	await h.frames(3)
	t.truth(not stage.busy(), "a click skips it too, and the stage is free")


func _test_waits_for_the_map() -> void:
	app._set_scope("world")
	await _finish([["sela", "school_building"]])
	map.construction.clear()  # the map's own 24 s of scaffolding has run out
	var state: Dictionary = game._state.to_dict()
	t.truth(_ceremony() == null and not app._clock_held(), "with the map off screen the ceremony waits")
	app._set_scope("ardenia")
	await h.frames(3)
	t.truth(_ceremony() != null, "and plays when the map is back")
	t.truth(map.construction.get(_cell("sela", "school_building"), [""])[0] == "scaffold", "raising the building out of its own scaffold")
	_escape()
	await h.frames(3)
	t.equal(game._state.to_dict(), state, "ignoring it changes nothing")


func _test_old_news() -> void:
	map.centre_on(Vector2.ZERO)
	var home: Vector2 = _view()[1]
	app._set_scope("world")
	await _finish([["vashtera", "school_building"]])
	await _months(2)
	cues.clear()
	app._set_scope("ardenia")
	await h.frames(6)
	t.truth(not stage.busy() and not app._clock_held(), "a finish two months old ends at once")
	t.truth((_view()[1] as Vector2).distance_to(home) < 0.001, "without borrowing the view")
	await _until_idle()
	t.truth(not cues.has("confirm"), "and without a sound")
	app._set_scope("world")
	await _finish([["anera", "public_works"]])
	await _months(1)
	app._set_scope("ardenia")
	await h.frames(3)
	t.truth(_ceremony() != null, "a finish one month old still gets its ceremony")
	_escape()
	await h.frames(3)


func _test_reduced_motion() -> void:
	var settings := root.get_node("Settings")
	settings.set_value("display/reduced_motion", true)
	await h.frames(3)
	map.centre_on(Vector2.ZERO)
	var home := _view()
	await _finish([["zavost", "clinic_network"]])
	var ceremony := _ceremony()
	t.truth(ceremony != null, "reduced motion still shows the ceremony")
	if ceremony != null:
		var there := _view()
		t.truth(not map.construction.has(_cell("zavost", "clinic_network")), "with the building already standing")
		t.truth(Rect2(Vector2.ZERO, map.size).has_point(map.map_to_local(map.programme_point("zavost", "clinic_network"))),
			"the view cuts to the site")
		await create_timer(0.6).timeout
		t.equal(_view(), there, "and nothing moves")
		await _until_idle()
		t.equal(_view(), home, "then cuts back")
	settings.set_value("display/reduced_motion", false)


func _test_a_load_replays_nothing() -> void:
	await _finish([["kelvet", "clinic_network"]])  # this very month: a replay would play it
	_escape()
	await h.frames(3)
	app._do_save()
	# A new campaign and then a load: reset() has to forget the new campaign's baseline.
	var dashboard: Node = await h.fresh("government")
	_boot(dashboard)
	await h.frames(3)
	t.truth(app._do_load(), "the save loads")
	t.truth(not stage.busy(), "a load replays no old ribbon-cuttings")  # a replay would be queued by now
	t.truth(_done_count() > 0, "sanity: the save holds finished programmes")
	# Continue from the title screen: the first snapshot a dashboard sees is its baseline.
	app.queue_free()
	await h.frames(3)
	_boot(_continue_app())
	t.truth(_done_count() > 0 and not stage.busy(), "nor does Continue")
	await h.frames(5)
	await _finish([["kelvet", "public_works"]])
	t.truth(_ceremony() != null, "but a programme that finishes after it gets one")
	_escape()
	await h.frames(3)


## The dashboard as the title screen's Continue opens it, on this test's slot.
func _continue_app() -> Node:
	var flow := root.get_node("GameFlow")
	flow.start_mode = "continue"
	flow.continue_slot = h.slot
	var next: Node = (load(AppHarness.MAIN) as PackedScene).instantiate()
	next.autosave_slot = ""
	root.add_child(next)  # _ready has loaded the save by the time this returns
	flow.start_mode = "new"
	flow.continue_slot = ""
	h.app = next
	if next.get("_guide") != null:
		next._guide.turn_off()
	return next


func _done_count() -> int:
	var count := 0
	for id in game._state.regions:
		count += (game._state.regions[id] as RegionState).programmes_done.size()
	return count


func _ceremony() -> Control:
	return stage._current.moment if stage._current != null else null


## The dashboard map's view: its level and the point in the middle.
func _view() -> Array:
	return [map.tile_px, map.local_to_map(map.size / 2.0)]


func _cell(region_id: String, program_id: String) -> Vector2i:
	return Vector2i((map.programme_point(region_id, program_id) * Vector2(TileBaker.GRID)).floor())


func _escape() -> void:
	var esc := InputEventAction.new()
	esc.action = "back"
	esc.pressed = true
	root.push_input(esc)


func _until_idle() -> void:
	for i in 60:
		if not stage.busy():
			break
		await create_timer(0.2).timeout
	await create_timer(0.3).timeout  # the fade out


## Puts each [region, programme] one month from its end and runs the month out.
func _finish(pairs: Array) -> void:
	for pair in pairs:
		var program := RegionState.RegionalProgram.new()
		program.region_id = pair[0]
		program.program_id = pair[1]
		program.id = "%s:%s:%d" % [pair[1], pair[0], game._state.turn]
		program.duration = 6
		program.months_active = 5
		game._state.regional_programs.append(program)
	await _months(1)


## Runs `count` months out, letting the dashboard and the stage take the news.
func _months(count: int) -> void:
	for _month in count:
		var turn: int = game._state.turn
		for i in 40:
			if game._state.turn != turn:
				break
			game.advance_day()
		await h.frames(4)
