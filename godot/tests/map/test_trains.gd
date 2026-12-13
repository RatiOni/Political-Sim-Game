extends SceneTree

## Trains on the living map: every open rail line carries
## trains, a closed one carries none, developed lines carry more, and each
## train shuttles end to end along the drawn rail.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(MapTrains.count(0.1, 0.3), 1, "a short line in a poor region runs one train")
	t.equal(MapTrains.count(0.6, 0.7), 4, "a long developed line runs more")
	var out := MapTrains.front(1.0, 0.0, 0.5 / MapTrains.SPEED)
	t.truth(is_equal_approx(out.x, 0.5) and out.y > 0.0, "halfway out, heading out")
	var back := MapTrains.front(1.0, 0.0, 1.5 / MapTrains.SPEED)
	t.truth(is_equal_approx(back.x, 0.5) and back.y < 0.0, "halfway back, heading home")

	var map := ArdeniaMap.new()
	root.add_child(map)
	await process_frame
	var rails: Array[int] = []
	for i in map._geo.routes.size():
		if map._geo.routes[i]["kind"] == "rail":
			rails.append(i)
	t.truth(rails.size() >= 2, "the map has rail lines to run on")
	var poor := func(_p: Vector2) -> float: return 0.1
	var rich := func(_p: Vector2) -> float: return 0.9
	map.trains.rebuild(map._geo, {}, poor)
	var open := map.trains.trains.size()
	t.truth(open >= rails.size(), "every open line carries a train")
	map.trains.rebuild(map._geo, {}, rich)
	t.truth(map.trains.trains.size() > open, "developed lines carry more")
	map.trains.rebuild(map._geo, {rails[0]: true}, poor)
	t.truth(map.trains.trains.size() < open and map.trains.trains.size() > 0, "a closed line loses its trains, the others keep theirs")
	var all_closed := {}
	for i in rails:
		all_closed[i] = true
	map.trains.rebuild(map._geo, all_closed, poor)
	t.equal(map.trains.trains.size(), 0, "with every line closed nothing runs")
	# Only a barricade closes a line; an undeveloped one still runs
	# (no trains at game start).
	# Cut the far end: both lines leave Vashtera, so its cell is shared.
	var far: Array = TileBaker.line_tiles(map._geo.routes[rails[0]]["points"])
	var cut := {far[far.size() - 1]: "barricade"}
	t.truth(MapTrains.closed(map._geo, cut).has(rails[0]), "a barricade on the line closes it")
	t.truth(not MapTrains.closed(map._geo, cut).has(rails[1]), "a line with no barricade stays open")
	var upgraded := {}
	for cell in TileBaker.line_tiles(map._geo.routes[rails[0]]["points"]):
		upgraded[cell] = "paved"
	t.truth(MapTrains.closed(map._geo, upgraded).is_empty(), "a road upgrade does not close the rail")
	map.trains.rebuild(map._geo, MapTrains.closed(map._geo, {}), poor)
	t.equal(map.trains.trains.size(), open, "undeveloped lines still run their trains")
	# Through the map: a 1993 overlay gates every line, the track still runs.
	map._cover_routes({}, all_closed)
	t.truth(map._locked_rails.is_empty() and map.trains.trains.size() >= rails.size(), "at game start the map lays track and runs trains")
	map._cover_routes(cut, all_closed)
	t.truth(map._locked_rails.has(rails[0]) and not map._locked_rails.has(rails[1]), "a barricade closes only its own line on the map")
	# Big enough to see at the default 8 px tiles.
	t.truth(MapTrains.CAR_TILES >= 2.0, "a car is at least two tiles long")
	var train: Array = map.trains.trains[0]
	var path: PackedVector2Array = train[0]
	var at := MapTrains.point_at(path, train[1], 0.0)
	t.truth(at.distance_to(path[0]) < 0.0001, "a train starts on its own rail")
	await process_frame
	t.truth(map.trains._time > 0.0, "the trains move with the clock")
	quit(t.finish())
