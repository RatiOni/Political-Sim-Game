extends SceneTree

## Routes bend through their waypoints, the frontier follows the traced
## outline on land only, and the home mask lights Ardenia and the sea while
## dimming foreign ground.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(0.1, 0.02), Vector2(0.3, 0.2), Vector2(0.31, 0.5)])
	var curve := MapLines.smooth(pts)
	t.truth(curve.size() > pts.size(), "a curve has more points than its waypoints")
	var through := true
	for p in pts:
		var near := INF
		for q in curve:
			near = minf(near, p.distance_to(q))
		through = through and near < 0.0001
	t.truth(through, "the curve passes through every waypoint")
	t.equal(MapLines.smooth(PackedVector2Array([Vector2.ZERO, Vector2.ONE])).size(), 2, "a straight two-point route is left alone")

	var tiles := TileBaker.load_tiles()
	var foreign := func(r: int) -> bool: return r == MapBaker.FOREIGN_REGION
	var runs := MapLines.frontier(tiles, foreign)
	t.truth(not runs.is_empty(), "the land frontier is drawn")
	var total := 0
	for run in runs:
		total += run.size()
	t.truth(total < MapLines.national().size(), "the coast is left out of the frontier")

	var mask := MapLines.home_mask(tiles)
	var per := mask.get_width() / TileBaker.GRID.x
	var home := Vector2i(-1, -1)
	var away := Vector2i(-1, -1)
	var sea := Vector2i(-1, -1)
	var kinds: PackedByteArray = tiles["kinds"]
	for y in TileBaker.GRID.y:
		for x in TileBaker.GRID.x:
			var r := TileBaker.region_at_tile(tiles, Vector2i(x, y))
			var k := kinds[y * TileBaker.GRID.x + x]
			if r == MapBaker.FOREIGN_REGION and k == MapDetails.KIND_FOREST and away.x < 0 and y < 10:
				away = Vector2i(x, y)
			if r < MapBaker.FOREIGN_REGION and k == MapDetails.KIND_FARM and home.x < 0:
				home = Vector2i(x, y)
			if k == MapDetails.KIND_SEA and sea.x < 0:
				sea = Vector2i(x, y)
	t.equal(mask.get_pixelv(home * per).r8, 255, "Ardenian farmland is home")
	t.equal(mask.get_pixelv(away * per).r8, 0, "foreign forest is dimmed")
	t.equal(mask.get_pixelv(sea * per).r8, 255, "the sea keeps its own flag")
	quit(t.finish())
