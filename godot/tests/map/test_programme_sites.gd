extends SceneTree

## Programme buildings (living map, step 4): each finished regional programme
## leaves its own building by the region's city, a new one goes up in
## scaffolding, and a factory falls idle under high unemployment.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _done(ids: Array) -> Array:
	return ids.map(func(id: String) -> Dictionary: return {"program_id": id, "month": 1})


func _city(geo: MapGeometry, region_id: String) -> Vector2i:
	for city in geo.cities:
		if String(city["region"]) == region_id:
			return Vector2i(Vector2(city["point"]) * Vector2(TileBaker.GRID))
	return Vector2i(-100, -100)


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(MapSprites.SPRITES.size(), 31, "fifteen programme sprites appended (six, then ten more)")
	t.equal(AsciiTerrain.overlay_code("clinic"), 31, "the clinic is the first of the ten")
	t.equal(AsciiTerrain.overlay_code("housing"), 40, "and housing the last")
	t.equal(AsciiTerrain.overlay_code("works"), 30, "public works has its own building")
	t.equal(AsciiTerrain.overlay_code("office"), 27, "each has its overlay")

	var map := ArdeniaMap.new()
	root.add_child(map)
	await process_frame
	var geo: MapGeometry = map._geo
	var tiles: Dictionary = map._tiles
	var id: String = geo.region_ids[1]
	var none := ProgrammeSites.sites([{"id": id}], geo, tiles, {})
	t.equal(none.size(), 0, "no finished programme, no building")
	var all := ProgrammeSites.sites([{"id": id, "unemployment": 0.05, "programmes_done": _done(ProgrammeSites.BUILDING.keys())}], geo, tiles, {})
	t.equal(all.size(), ProgrammeSites.BUILDING.size(), "one building per finished programme")
	t.truth(all.values().has("factory") and all.values().has("barracks") and all.values().has("customs"), "each programme leaves its own kind")
	var idle := ProgrammeSites.sites([{"id": id, "unemployment": 0.3, "programmes_done": _done(["industrial_recovery"])}], geo, tiles, {})
	t.equal(idle.values(), ["factory_idle"], "high unemployment leaves the factory idle")
	var many := ProgrammeSites.sites([{"id": id, "programmes_done": _done(["public_works", "public_works", "public_works", "public_works", "public_works"])}], geo, tiles, {})
	t.equal(many.size(), ProgrammeSites.PER_KIND, "repeat programmes stop at PER_KIND buildings")
	var odd := ProgrammeSites.sites([{"id": id, "programmes_done": _done(["no_such_programme"])}], geo, tiles, {})
	t.equal(odd.size(), 0, "an unknown programme builds nothing")
	var rebels := ProgrammeSites.sites([{"id": id, "control": "separatist", "programmes_done": _done(["public_works"])}], geo, tiles, {})
	t.equal(rebels.size(), 0, "separatist ground builds nothing")
	var first: Vector2i = ProgrammeSites.ring(1, geo, tiles)[0]
	var moved := ProgrammeSites.sites([{"id": id, "programmes_done": _done(["public_works"])}], geo, tiles, {first: true})
	t.truth(not moved.has(first) and moved.size() == 1, "a town's cell is left alone")
	for cell in all:
		t.truth(TileBaker.region_at_tile(tiles, cell) == 1, "%s sits in its own region" % cell)
	var streams := MapDetails.river_cells()
	var wet_ring := false
	for dy in range(-ProgrammeSites.FAR, ProgrammeSites.FAR + 1):
		for dx in range(-ProgrammeSites.FAR, ProgrammeSites.FAR + 1):
			var near: Vector2i = _city(geo, id) + Vector2i(dx, dy)
			wet_ring = wet_ring or (streams.has(near) and TileBaker.region_at_tile(tiles, near) == 1)
	t.truth(wet_ring, "a lesser river runs through the ring round this city")
	t.truth(all.keys().all(func(c: Vector2i) -> bool: return not streams.has(c)), "and no building stands in it")

	var rows := []
	for rid in geo.region_ids:
		rows.append({"id": rid, "population": 800.0, "development": 0.5})
	map.apply_snapshot(rows, "")
	t.equal(map.programme_sites.size(), 0, "nothing built before any programme ends")
	rows[1] = {"id": id, "population": 800.0, "development": 0.5, "programmes_done": _done(["administrative_deployment"])}
	map.apply_snapshot(rows, "")
	t.equal(map.programme_sites.size(), 1, "a finished programme puts its building on the map")
	var cell: Vector2i = map.programme_sites.keys()[0]
	t.equal(map.construction.get(cell, [""])[0], "scaffold", "and it goes up in scaffolding")
	map.construction.clear()
	t.equal(map.ascii.overlay_image().get_pixelv(cell + AsciiTerrain.PAD).b8, 27, "then stands as an office hall")
	quit(t.finish())
