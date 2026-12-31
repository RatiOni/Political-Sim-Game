extends SceneTree

## The square on the dashboard: shown when a movement appears or grows sharply,
## once its question has arrived; skipping changes nothing; a load replays
## nothing; the crowd stays on Vashtera's picture while the movement lasts.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const M = preload("res://scripts/native/sim/movements_sim.gd")
const Crowd = preload("res://scripts/ui/stage/square_crowd.gd")
const Square = preload("res://scripts/native/presentation/stage/square.gd")
const Picture = preload("res://scripts/ui/stage/square_picture.gd")

var h
var app: Node
var game: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	h = AppHarness.new(self, "test_square_moment")
	await _test_appears(t)
	await _test_skip_changes_nothing(t)
	await _test_load_and_growth(t)
	await _test_choices(t)
	_test_crowd_blocks(t)
	await _test_leaving(t)
	h.finish()
	quit(t.finish())


func _fresh() -> void:
	app = await h.fresh("government")
	game = root.get_node("NativeGame")


## A movement as MovementsSim founds one, without waiting out the months.
func _found(region: String, group: String) -> Dictionary:
	var state: GameState = game._state
	var demand := M.pick_demand(state, region, group)
	var key := "%s:%s" % [region, group]
	var notes: Array[String] = []
	M._found(state, M.data(state), key, {"region_id": region, "group_id": group, "value": 0.6}, demand, notes)
	return M.live(state)[-1]


func _show() -> void:
	app.apply_snapshot(game.snapshot())
	await h.frames(3)


## The moment on screen (a finished one fading out no longer counts).
func _moment() -> Control:
	var frame = app._stage._current
	return null if frame == null else frame.moment


## Days pass until `day_index`, or until a moment holds the clock.
func _run_to(day_index: int) -> void:
	for i in 40:
		if int(game._state.day_index) >= day_index or app._clock_held():
			return
		await h.tick(1)


func _press(name: String) -> void:
	var button := _moment().find_child(name, true, false) as Button
	button.pressed.emit()
	await h.frames(3)


func _gone() -> bool:
	return not app._stage.busy() and not app._clock_held()


func _test_appears(t) -> void:
	await _fresh()
	await _show()
	t.truth(app._stage.features.has("square"), "the square is wired into the stage")
	t.truth(not app._stage.busy(), "no movement, no moment")
	var m := _found("zavost", "urban_workers")
	await _show()
	t.truth(not app._stage.busy(), "it waits for the movement's question to arrive")
	await _run_to(int(game._state.day_index) + 5)
	var moment := _moment()
	t.truth(moment != null and app._clock_held(), "then the square is shown and holds the clock")
	if moment == null:
		return
	t.truth(game._state.pending_situations.any(func(s): return s.event_id == "movement_formed"), "with the question on the desk")
	var view: DeskView = moment.view
	var today: Dictionary = Square.read_model(game._state).movements[0]
	t.equal(int(view.data.get("heads", 0)), Square.heads(float(today.shown)), "with today's crowd")
	t.truth(String(view.data.get("banner", "")) != "", "under its banner")
	var speak := moment.find_child("SpeakButton", true, false) as Button
	var concede := moment.find_child("ConcedeButton", true, false) as Button
	t.truth(speak != null and not speak.disabled and concede != null and not concede.disabled, "speak and concede are open")
	await h.frames(2)
	for node_name in ["SpeakButton", "ConcedeButton", "WaitButton"]:
		t.truth(not CellFit.elided(moment.find_child(node_name, true, false) as Button), "%s shows whole" % node_name)
	t.truth(not bool(view.data.get("still", true)), "the crowd stirs")
	var settings := root.get_node("Settings")
	var was: bool = settings.get_value("display/reduced_motion")
	settings.set_value("display/reduced_motion", true)
	await _show()
	t.truth(bool(view.data.get("still", false)), "and stands still with reduced motion")
	settings.set_value("display/reduced_motion", was)


func _test_skip_changes_nothing(t) -> void:
	# The square shown and skipped, against the same campaign without it.
	var ends: Array = []
	for with_square in [true, false]:
		await _fresh()
		if not with_square:
			app._stage.features.erase("square")
		await _show()
		_found("zavost", "urban_workers")
		await _show()
		var start := int(game._state.day_index)
		await _run_to(start + 5)
		if with_square:
			t.truth(_moment() != null, "the square is up")
			var before: Dictionary = game._state.to_dict()
			var esc := InputEventAction.new()
			esc.action = "back"
			esc.pressed = true
			root.push_input(esc)
			await h.frames(20)
			t.truth(_gone(), "Escape closes it")
			t.equal(game._state.to_dict(), before, "and changes nothing")
		await _run_to(start + 12)
		ends.append(game._state.to_dict())
	t.equal(ends[0], ends[1], "watching and skipping it leaves the same game as never seeing it")


func _test_load_and_growth(t) -> void:
	await _fresh()
	await _show()
	var m := _found("zavost", "urban_workers")
	await _show()
	await _run_to(int(game._state.day_index) + 5)
	if _moment() == null:
		t.truth(false, "the square is up before the growth checks")
		return
	await _press("WaitButton")
	await h.frames(20)
	t.truth(_gone(), "Wait closes it")
	await _show()
	t.truth(not app._stage.busy(), "not again for the same crowd")
	var seen := float(m.size)
	m["size"] = seen * 1.19
	await _show()
	t.truth(not app._stage.busy(), "growth just short of a fifth is not sharp")
	m["size"] = seen * 1.21
	await _show()
	t.truth(app._stage.busy() and _moment() != null, "growth past a fifth shows it again")
	await _press("WaitButton")
	await h.frames(20)
	# A save loaded with a movement already asked: nothing replays.
	app._reset_desks()
	await _show()
	t.truth(not app._stage.busy(), "a load replays nothing")
	# Loaded before the question arrives: it was never shown, so it still is.
	await _fresh()
	await _show()
	_found("zavost", "urban_workers")
	app._reset_desks()
	await _show()
	await _run_to(int(game._state.day_index) + 5)
	t.truth(_moment() != null, "a question still on its way brings the square after a load")


func _test_choices(t) -> void:
	await _fresh()
	await _show()
	var m := _found("zavost", "urban_workers")
	await _show()
	await _run_to(int(game._state.day_index) + 5)
	if _moment() == null:
		t.truth(false, "the square is up before the choices")
		return
	var moment := _moment()
	await h.frames(2)  # the picture paints
	var capital: float = game._state.player.political_capital
	var size := float(m.size)
	var before := int(moment.view.get_meta("figures", 0))
	await _press("SpeakButton")
	t.near(game._state.player.political_capital, capital - Square.SPEAK_COST, 1e-9, "speaking costs political capital")
	t.near(float(m.size), size * (1.0 - Square.SPEAK_SHRINK), 1e-12, "and thins the crowd by a tenth")
	t.truth((moment.find_child("SpeakButton", true, false) as Button).disabled, "once only")
	t.truth(bool(moment.view.data.speaking), "the picture shows you out there")
	var after := int(moment.view.get_meta("figures", 0))
	t.truth(after > 0 and after * 5 <= before * 4, "and at least a fifth of the figures leave (%d to %d)" % [before, after])
	await _press("ConcedeButton")
	await h.frames(20)
	t.equal(String(m.answer), "meet", "conceding answers Meet")
	t.truth(not game._state.pending_situations.any(func(s): return s.event_id == "movement_formed") and _gone(),
		"takes the question off the desk and closes the square")
	app._open_region_panel()
	await h.frames(3)
	t.truth(int(app._region_view.get_meta("square_blocks", 0)) > 0, "Vashtera's picture draws the crowd")
	t.equal(Crowd.rows_for(app._region_view).size(), 1, "for the movement")
	M._end(game._state, M.data(game._state), m, "abandoned", "")
	await _show()
	await h.frames(3)
	t.equal(Crowd.rows_for(app._region_view).size(), 0, "until the movement is over")
	t.equal(int(app._region_view.get_meta("square_blocks", -1)), 0, "and then draws none")


func _test_crowd_blocks(t) -> void:
	var small := [{"shown": 0.01, "banner": "HELP FAMILIES"}]
	var large := [{"shown": 0.08, "banner": "HELP FAMILIES"}]
	t.equal(Crowd.blocks([], 200, 130, 1.0, false), [], "no movement, no crowd on the picture")
	t.truth(Crowd.blocks(large, 200, 130, 1.0, false).size() > Crowd.blocks(small, 200, 130, 1.0, false).size(),
		"a bigger movement draws a bigger crowd")
	t.equal(Crowd.blocks(large, 200, 130, 1.0, true), Crowd.blocks(large, 200, 130, 7.0, true), "reduced motion holds it still")
	t.truth(Crowd.blocks(large, 200, 130, 1.0, false) != Crowd.blocks(large, 200, 130, 7.0, false), "otherwise it stirs")


## Spoken to, at least a fifth of the figures leave both pictures, at the
## smallest crowd and the largest.
func _test_leaving(t) -> void:
	var view := DeskView.new()
	view.painter = Picture.paint
	root.add_child(view)
	view.size = Vector2(640, 420)
	for size in [0.0, 1.0]:
		var figures: Array[int] = []
		var on_picture: Array[int] = []
		for spoken in [false, true]:
			view.data = {"heads": Square.heads(size), "spoken": spoken, "banner": "", "daylight": 1.0, "still": true}
			await h.frames(2)
			figures.append(int(view.get_meta("figures", 0)))
			var row := {"shown": size, "banner": "HELP FAMILIES", "spoken": spoken}
			on_picture.append(Crowd.blocks([row], 200, 130, 1.0, true).filter(
				func(b: Array) -> bool: return b[1] == RegionLife.SKIN.darkened(0.3)).size())
		for counts: Array[int] in [figures, on_picture]:
			t.truth(counts[0] == Square.heads(size) and counts[1] * 5 <= counts[0] * 4,
				"of %d figures a fifth or more leave (%d stay)" % [counts[0], counts[1]])
	view.queue_free()
