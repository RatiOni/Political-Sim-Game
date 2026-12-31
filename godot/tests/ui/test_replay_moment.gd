extends SceneTree

## The replay moment: opened from the Record desk or the ending, on its own map,
## with dated captions and the seat strip. Watching or skipping it changes
## nothing, and it never plays by itself.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const EPILOGUE := {"year": 2005, "title": "The long republic", "summary": "Ardenia came through.",
	"grades": ["B"], "stats": {"terms": 1, "terms_governing": 1, "elections_won": 1, "average_score": 0.6},
	"arcs": {"vetrenka": "settled"}}
const NAMES := {"lib": "Liberals", "nat": "Nationals", "agr": "Agrarians", "sela": "Sela"}

var t = TestSupportScript.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_captions()
	_test_rows()
	await _test_motion()
	await _test_buildings()
	await _test_in_the_game()
	quit(t.finish())


static func _month(turn: int, pressure: float, ruling: String, coalition: Array, war := false, vetrenka := "") -> Dictionary:
	return {"turn": turn, "year": 1993, "month": turn + 1,
		"regions": {"sela": [pressure, 800.0, 0.3, 0.1, 0.5, "state"]},
		"insurgency": 0.0, "civil_war": war, "vetrenka_status": vetrenka,
		"seats": {"lib": 90, "nat": 87}, "ruling": ruling, "coalition": coalition}


func _test_captions() -> void:
	var months: Array = [
		_month(1, 0.65, "lib", ["lib"]),  # already restless at the start: not news
		_month(2, 0.45, "lib", ["lib", "agr"]),
		_month(3, 0.65, "lib", ["lib", "agr"]),
		_month(4, 0.55, "lib", ["lib", "agr"]),  # still restless
		_month(5, 0.65, "nat", ["nat"]),  # the election month, redrawn once the government is formed
		_month(6, 0.3, "nat", ["nat"]),
		_month(7, 0.3, "nat", ["nat"], true),
		_month(8, 0.3, "nat", ["nat"], false, "settled"),
		_month(9, 0.3, "nat", ["nat", "agr"], false, "settled"),
		_month(10, 0.3, "nat", ["nat"], false, "settled"),
	]
	var snap := ReplayView.election_turns([{"turn": 5, "was_snap": true}])
	var said := ReplayView.captions(months, snap, NAMES)
	t.equal(said, [
		[],
		["Into the coalition: Agrarians"],
		["Unrest in Sela"],
		[],
		["Snap election", "New government: Nationals"],
		[],
		["Civil war breaks out"],
		["The civil war ends", "Vetrenka comes back as autonomous"],
		["Into the coalition: Agrarians"],
		["Out of the coalition: Agrarians"],
	], "captions say what happened, once, and only when it happens")
	t.equal(ReplayView.captions(months.slice(4, 6), ReplayView.election_turns([{"turn": 5, "was_snap": false}]), NAMES)[0],
		["General election"], "a general election is named as one")
	var later := [_month(4, 0.3, "lib", ["lib"]), _month(5, 0.3, "nat", ["nat"]), _month(6, 0.3, "nat", ["nat", "agr"])]
	t.equal(ReplayView.captions(later, snap, NAMES).slice(1), [["Snap election", "New government: Nationals"], ["Into the coalition: Agrarians"]],
		"each month shows its own government: a later partner is not credited to the election")


func _test_rows() -> void:
	var today: Array = [
		{"id": "vetrenka", "name": "Vetrenka", "pressure": 0.9, "control": "state", "insurgency": 0.9, "vetrenka_status": "settled",
			"programmes_done": [{"program_id": "public_works", "month": 2}, {"program_id": "rail_spur", "month": 9}],
			"active_program": {"program_id": "x"}, "decision_state": {"a": 1}},
		{"id": "sela", "name": "Sela", "pressure": 0.9, "control": "state", "programmes_done": [], "active_program": null, "decision_state": {}},
	]
	var month := {"turn": 3, "insurgency": 0.5, "civil_war": false, "vetrenka_status": "talks_failed",
		"regions": {"vetrenka": [0.4, 500.0, 0.2, 0.1, 0.3, "separatist"], "sela": [0.2, 600.0, 0.4, 0.05, 0.7, "state"]}}
	var rows := ReplayView.region_rows(today, month)
	var east: Dictionary = rows[0]
	var sela: Dictionary = rows[1]
	t.equal([east["pressure"], east["population"], east["control"], east["insurgency"], east["vetrenka_status"]],
		[0.4, 500.0, "separatist", 0.5, "talks_failed"], "the month's figures over today's row")
	t.equal([sela["pressure"], sela["insurgency"], sela["vetrenka_status"]], [0.2, 0.0, ""], "Vetrenka's war is Vetrenka's")
	t.equal((east["programmes_done"] as Array).map(func(p: Dictionary) -> String: return p["program_id"]), ["public_works"],
		"only the programmes finished by then")
	t.equal([east["active_program"], east["decision_state"]], [null, {}], "nothing running and no decision marks")
	t.equal(today[0]["pressure"], 0.9, "today's rows are left alone")
	var seats := ReplayView.seat_rows([{"id": "lib", "seats": 10, "in_coalition": false, "why": {"loyalty": [1]}}],
		{"seats": {"lib": 90}}, ["lib"])
	t.equal([seats[0]["seats"], seats[0]["in_coalition"], seats[0]["why"]], [90, true, {}], "the month's seats and government")


func _game() -> Node:
	var game: Node = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	return game


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## Two recorded months with the second far more populous: the towns spread over a
## moment, or stand there at once with Reduced motion. No scaffolding either way.
func _test_motion() -> void:
	var game := _game()
	ReplayRecord.record(game._state)
	var today: Dictionary = game.snapshot()
	var months: Array = ReplayRecord.months(game._state).duplicate(true)
	var grown: Dictionary = months[0].duplicate(true)
	grown["turn"] += 1
	for id: String in grown["regions"]:
		grown["regions"][id][1] *= 2.0
	months.append(grown)
	var dashboard := ArdeniaMap.new()
	dashboard.size = Vector2(640, 420)
	root.add_child(dashboard)
	var settings: Node = root.get_node("Settings")
	for reduced in [false, true]:
		settings.set_value("display/reduced_motion", reduced)
		var view := ReplayView.new(months, today["regions"], today["factions"], [], dashboard)
		view.size = Vector2(1280, 720)
		root.add_child(view)
		while view.shown < 0:
			await process_frame
		await _frames(2)  # the first month's towns land
		var tag := "reduced motion" if reduced else "normal motion"
		t.truth(view.map.lines_builds == 0 and view.map.routes_builds == 0 and view.map.polygons.is_empty()
			and view.map.lines_rect.texture != null, "%s: borrows the dashboard's ground instead of baking its own" % tag)
		t.equal(view.map.routes_rect.texture, dashboard.routes_rect.texture, "%s: and its roads, at the same level" % tag)
		t.truth(view.map.ascii.material != dashboard.ascii.material and view.map.ascii._data != dashboard.ascii._data
			and (dashboard.ascii.material as ShaderMaterial).get_shader_parameter("cells") == dashboard.ascii._data,
			"%s: and paints on its own copy" % tag)
		var west := Rect2i(0, 0, AsciiTerrain.PAD.x, view.map.ascii._base.get_height())
		t.truth(view.map.ascii._base != dashboard.ascii._base
			and view.map.ascii._base.get_region(west).get_data() == dashboard.ascii._base.get_region(west).get_data(),
			"%s: west of the frame it shows the dashboard's neighbours, on its own copy" % tag)
		var cells := view.map.growth_layer.get_used_cells().size()
		view.advance(100.0)
		t.equal(view.shown, 1, "%s: on to the second month" % tag)
		await _frames(1)  # the towns follow a frame behind the month
		t.truth(view.map.construction.is_empty(), "%s: no scaffolding" % tag)
		var spreading := view.map.growth_tween != null and view.map.growth_tween.is_running()
		if reduced:
			t.truth(not spreading and view.map.growth_layer.get_used_cells().size() > cells, "reduced motion: the bigger towns are there at once")
		else:
			t.truth(spreading, "normal motion: the towns spread over a moment")
		view.free()
	settings.set_value("display/reduced_motion", false)

	# The dashboard at its closest zoom: the replay shows a smaller level, with that level's roads.
	while dashboard.tile_px < ArdeniaMap.DETAIL:
		dashboard.zoom_in()
	var zoomed := ReplayView.new(months, today["regions"], today["factions"], [], dashboard)
	zoomed.size = Vector2(1280, 720)
	root.add_child(zoomed)
	while zoomed.shown < 0:
		await process_frame
	t.truth(zoomed.map.tile_px < dashboard.tile_px, "zoomed dashboard: the replay fits a smaller level")
	var roads := zoomed.map.routes_rect.texture
	t.truth(zoomed.map.routes_builds == 0 and roads != null
		and Vector2i(roads.get_size()) == MapLines.canvas_size(zoomed.map.tile_px),
		"zoomed dashboard: and borrows that level's roads and railways")
	t.equal(dashboard.tile_px, ArdeniaMap.DETAIL, "leaving the dashboard zoomed")
	zoomed.free()
	dashboard.free()
	game.free()


## Programme buildings are placed again only in a month that changes what they
## stand for: towns growing alone leave them be.
func _test_buildings() -> void:
	var game := _game()
	ReplayRecord.record(game._state)
	var today: Dictionary = game.snapshot()
	var first: Dictionary = ReplayRecord.months(game._state)[0].duplicate(true)
	var months: Array = []
	for i in 4:
		var month := first.duplicate(true)
		month["turn"] += i
		months.append(month)
	for i in [1, 2, 3]:
		months[i]["regions"]["sela"][1] *= 1.5  # the towns grow
	months[3]["regions"]["sela"][5] = "limited"  # and the region changes hands
	var rows: Array = today["regions"].duplicate(true)
	for row: Dictionary in rows:
		if row["id"] == "sela":
			row["programmes_done"] = [{"program_id": "public_works", "month": months[2]["turn"]}]
	var dashboard := ArdeniaMap.new()
	dashboard.size = Vector2(640, 420)
	root.add_child(dashboard)
	var view := ReplayView.new(months, rows, today["factions"], [], dashboard)
	view.size = Vector2(1280, 720)
	root.add_child(view)
	while view.shown < 0:
		await process_frame
	view.set_process(false)  # stepped by hand from here
	await _frames(2)
	var mark := Vector2i(-9, -9)
	var expect := {1: ["towns grow", false], 2: ["a programme finishes", true], 3: ["a region changes hands", true]}
	for i in expect:
		view.map.programme_sites = {mark: "mark"}
		view.show_month(i)
		await _frames(2)
		t.equal(not view.map.programme_sites.has(mark), expect[i][1], "%s: buildings placed again: %s" % [expect[i][0], expect[i][1]])
		if i == 2:
			t.truth(not view.map.programme_sites.is_empty(), "and the finished programme's building stands")
	view.free()
	dashboard.free()
	game.free()


func _view() -> ReplayView:
	for frame: Node in get_nodes_in_group(Overlay.GROUP):
		for child: Node in frame.get_children():
			if child is ReplayView:
				return child
	return null


func _close_overlays() -> void:
	for node: Node in get_nodes_in_group(Overlay.GROUP):
		node.close()


func _escape() -> void:
	var esc := InputEventAction.new()
	esc.action = "back"
	esc.pressed = true
	root.push_input(esc)


func _test_in_the_game() -> void:
	var h = AppHarness.new(self, "test_replay_moment")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	var stage: Node = app.get("_stage")
	var button := app.find_child("ReplayButton", true, false) as Button
	t.truth(button != null and button.disabled, "nothing recorded yet: the Record desk's Replay rests")
	var ending := EpilogueScreen.open(app, EPILOGUE)
	t.truth(ending.find_child("WatchReplayButton", true, false) == null, "and the ending offers none")
	ending.close()
	await h.frames(3)

	for i in 3:
		NativeGameScript.next_month(game._state)
	app.apply_snapshot(game.snapshot())
	await h.frames(3)
	_close_overlays()
	app._paused = true
	await h.frames(3)
	t.truth(not button.disabled, "recorded months open it")
	t.truth(not stage.busy(), "and nothing plays by itself")

	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	await app._go_to_desk("records")
	await h.frames(3)
	var desk: Control = app.find_child("RecordsPanel", true, false)
	var header: Control = desk.find_child("Header", true, false)
	t.truth(header.get_combined_minimum_size().x <= desk.size.x, "the Record desk's title row still fits at 1280x720")
	t.truth(not CellFit.elided(button), "with Replay whole")
	var before: Dictionary = (game._state as GameState).to_dict()
	var dashboard: ArdeniaMap = app.get_node("%ArdeniaMap")
	var painted: Dictionary = dashboard.regions.duplicate(true)
	var rebuilt: Array = []
	game.state_changed.connect(func(_snapshot: Dictionary) -> void: rebuilt.append(true))
	button.pressed.emit()
	await h.frames(3)
	t.equal(rebuilt.size(), 0, "opening it rebuilds nothing")
	var view := _view()
	t.truth(view != null and Overlay.any_open(self), "Replay plays over the desk and holds the clock")
	if view == null:
		h.finish()
		return
	t.equal(view.shown, 0, "from the first recorded month")
	var skip := view.find_child("ReplaySkip", true, false) as Button
	t.equal(skip.text, "Skip", "it can be skipped")
	var months := ReplayRecord.months(game._state)
	view.advance(1000.0)
	t.equal(view.shown, months.size() - 1, "through to the last month")
	t.equal(skip.text, "Close", "where it offers to close")
	t.equal(view.map.regions["sela"]["pressure"], months[-1]["regions"]["sela"][0], "showing what was recorded")
	skip.pressed.emit()
	await h.frames(3)
	t.truth(not Overlay.any_open(self), "closing it frees the clock")
	t.equal((game._state as GameState).to_dict(), before, "watching changes nothing")
	t.equal(dashboard.regions, painted, "and the dashboard's map is left alone")

	button.pressed.emit()
	await h.frames(2)
	t.truth(_view() != null, "it plays again")
	_escape()
	await h.frames(3)
	t.truth(not Overlay.any_open(self), "Escape skips it")
	t.equal((game._state as GameState).to_dict(), before, "skipping changes nothing either")

	ending = EpilogueScreen.open(app, EPILOGUE)
	await h.frames(2)
	var watch := ending.find_child("WatchReplayButton", true, false) as Button
	t.truth(watch != null, "with months recorded, the ending offers the replay")
	if watch != null:
		t.truth(not CellFit.elided(watch), "its name whole")
		watch.pressed.emit()
		await h.frames(3)
		view = _view()
		t.truth(view != null and not (is_instance_valid(ending) and ending.is_in_group(Overlay.GROUP)),
			"the ending steps aside for it")
		view.skip()
		await h.frames(3)
		var back := get_nodes_in_group(Overlay.GROUP).filter(func(n: Node) -> bool: return n is EpilogueScreen)
		t.equal(back.size(), 1, "and comes back after")
	_close_overlays()
	await h.frames(3)
	app._reset_desks()
	t.truth(button.disabled, "a load or a new campaign forgets the old record")
	h.finish()
