extends SceneTree

## Nothing is built in the reed marsh (the factories west of
## Tavri looked as if they stood in the water). An estate or a programme
## building on a marsh pool is drawn as water, and one between pools seems to
## float, so both keep to dry ground.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const FACTORY := 25
## How far (tiles) from Tavri its works may stand and still be Tavri's.
const TAVRI_REACH := 14


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	root.size = Vector2i(1920, 1080)
	var map := ArdeniaMap.new()
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(map)
	for _i in 8:
		await process_frame
	var geo: MapGeometry = map._geo
	var tiles: Dictionary = map._tiles
	var base: Image = map.ascii._base
	var marsh := {}
	var pools := 0
	var built := {}
	for y in TileBaker.GRID.y:
		for x in TileBaker.GRID.x:
			var cell := Vector2i(x, y)
			var ground := base.get_pixelv(cell + AsciiTerrain.PAD)
			if ground.b8 != 0:
				built[cell] = ground.b8
			if MapDetails.is_home(tiles, cell) and MapDetails.in_marsh(cell):
				marsh[cell] = true
				pools += 1 if ground.r8 == MapDetails.KIND_SHALLOWS else 0
	t.truth(marsh.size() > 0 and pools > 0, "the country has reed marsh with pools in it (%d cells, %d pools)" % [marsh.size(), pools])

	t.truth(built.size() > 0, "estates stand on the map (%d buildings)" % built.size())
	var wet := built.keys().filter(func(cell: Vector2i) -> bool:
		return marsh.has(cell) or MapLines.AROUND.any(func(side: Vector2i) -> bool: return marsh.has(cell + side)))
	t.equal(wet, [], "none of them in the marsh or against it")

	var tavri := Vector2i(-100, -100)
	for city in geo.cities:
		if String(city["name"]) == "Tavri":
			tavri = MapDetails.cell_of(city["point"])
	var works := built.keys().filter(func(cell: Vector2i) -> bool:
		return built[cell] == FACTORY and Vector2(cell - tavri).length() <= TAVRI_REACH)
	t.truth(works.size() in range(4, 9), "Tavri keeps its works, a cluster and not a grid (%d)" % works.size())
	var under := map._label_cells()
	t.truth(not under.is_empty(), "the regions are named at this size")
	t.equal(works.filter(func(cell: Vector2i) -> bool: return under.has(cell)), [], "and no region's name is written over them")

	var kelvet := geo.region_ids.find("kelvet")
	var reach := marsh.keys().filter(func(cell: Vector2i) -> bool:
		return maxi(absi(cell.x - tavri.x), absi(cell.y - tavri.y)) in range(ProgrammeSites.NEAR, ProgrammeSites.FAR + 1))
	t.truth(not reach.is_empty(), "the marsh reaches the ground round Tavri where programmes build")
	t.truth(not ProgrammeSites.ring(kelvet, geo, tiles).is_empty(), "there is dry ground there too")
	# An estate is drawn over what shares its plot: Lower Kesla's freight yard
	# disappeared under one.
	var estates := MapDetails.estate_plots()
	t.truth(built.keys().all(func(cell: Vector2i) -> bool: return estates.has(cell)), "every building there is an estate plot")
	for region in geo.region_ids.size():
		var ring := ProgrammeSites.ring(region, geo, tiles)
		t.equal(ring.filter(func(cell: Vector2i) -> bool: return marsh.has(cell)), [] as Array[Vector2i], "no programme in %s builds in the marsh" % geo.region_ids[region])
		t.equal(ring.filter(func(cell: Vector2i) -> bool: return estates.has(cell)), [] as Array[Vector2i], "or on an estate (%s)" % geo.region_ids[region])
	quit(t.finish())
