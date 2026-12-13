extends SceneTree

## Every road runs over land and joins the network (the
## road between Kelvet and Orvena once ran into the sea). Rivers are bridged, so
## only open sea and shallows count against a road.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


## Points every half-tile along the smoothed line, so straight roads are
## checked between their ends too.
func _dense(points: PackedVector2Array) -> PackedVector2Array:
	var line := MapLines.smooth(points)
	var out := PackedVector2Array()
	var step := 0.5 / float(TileBaker.GRID.x)
	for i in line.size() - 1:
		var n := maxi(1, ceili(line[i].distance_to(line[i + 1]) / step))
		for k in n:
			out.append(line[i].lerp(line[i + 1], float(k) / n))
	out.append(line[line.size() - 1])
	return out


## Within this many tiles of a town (a shore town is snapped onto the water)
## or one tile of another line, a road end counts as joined.
const AT_TOWN := 2.5
const AT_LINE := 1.0


func _joined(end: Vector2, places: Array[Vector2], lines: Array, own: int) -> bool:
	var tile := 1.0 / float(TileBaker.GRID.x)
	for p in places:
		if end.distance_to(p) <= AT_TOWN * tile:
			return true
	for j in lines.size():
		if j == own:
			continue
		for p in _dense(lines[j]):
			if end.distance_to(p) <= AT_LINE * tile:
				return true
	return false


func _run() -> void:
	var t = TestSupportScript.new()
	var tiles := TileBaker.load_tiles()
	var lines: Array = []
	for road in MapDetails.ROADS:
		lines.append(PackedVector2Array(road))
	for i in lines.size():
		var wet := 0
		for p in _dense(lines[i]):
			if MapDetails.kind_at(tiles, MapDetails.cell_of(p)) <= MapDetails.KIND_SHALLOWS:
				wet += 1
		t.equal(wet, 0, "byroad %d stays on land" % i)
	# Every road end is at a town or on another line (a
	# road out of Vashtera once stopped in open country).
	var geo := MapGeometry.load_world()
	for route in geo.routes:
		if route["kind"] == "road":
			lines.append(route["points"])
	var places: Array[Vector2] = []
	for city in geo.cities:
		places.append(Vector2(city["point"]))
	for town in MapDetails.TOWNS:
		places.append(town["point"])
	for i in lines.size():
		var line: PackedVector2Array = lines[i]
		for end in [line[0], line[line.size() - 1]]:
			t.truth(_joined(end, places, lines, i), "road %d ends at a town or a junction (%s)" % [i, end])
	# The check itself: a stub out of Vashtera into open country is caught, a
	# road reaching Karsen is not.
	var town := func(name: String) -> Vector2:
		for city in geo.cities:
			if city["name"] == name:
				return city["point"]
		return Vector2(-1, -1)
	var vashtera: Vector2 = town.call("Vashtera")
	var stub := PackedVector2Array([vashtera, vashtera + Vector2(0.04, -0.10)])
	t.truth(not _joined(stub[1], places, [stub], 0), "a road stopping in open country is caught")
	t.truth(_joined(town.call("Karsen"), places, [stub], 0), "a road reaching Karsen is joined")
	# The check itself: a line drawn straight out to sea is caught.
	var out_to_sea := _dense(PackedVector2Array([Vector2(0.2749, 0.5386), Vector2(0.05, 0.6)]))
	var caught := false
	for p in out_to_sea:
		caught = caught or MapDetails.kind_at(tiles, MapDetails.cell_of(p)) <= MapDetails.KIND_SHALLOWS
	t.truth(caught, "a road run out to sea would be caught")
	quit(t.finish())
