extends SceneTree

## Zooming must not stop the game: a level's lines and routes are painted once,
## and the other levels' are painted in the background before they are asked for.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _rows(geo: MapGeometry, trouble: bool) -> Array:
	return geo.region_ids.map(func(id: String) -> Dictionary:
		return {"id": id, "population": 400.0, "development": 0.5, "pressure": 0.8 if trouble else 0.2, "control": "full", "insurgency": 0.2, "civil_war": trouble})


func _map() -> ArdeniaMap:
	var map := (load("res://scenes/map/ardenia_map.tscn") as PackedScene).instantiate() as ArdeniaMap
	map.size = Vector2(1500, 900)
	root.add_child(map)
	return map


func _tour(map: ArdeniaMap) -> void:
	for step in [map.zoom_out, map.zoom_out, map.zoom_in, map.zoom_in]:
		step.call()


func _painted_all(map: ArdeniaMap) -> void:
	var idle := 0
	while idle < 3:
		await process_frame
		idle = idle + 1 if map._ahead.is_empty() else 0


func _run() -> void:
	var t = TestSupportScript.new()
	var geo := MapGeometry.load_world()
	var map := _map()
	map.apply_snapshot(_rows(geo, false), "")
	_tour(map)
	var builds := [map.lines_builds, map.routes_builds]
	_tour(map)
	t.equal([map.lines_builds, map.routes_builds], builds, "going back to a level paints nothing again")
	map.free()

	map = _map()
	map.apply_snapshot(_rows(geo, false), "")
	builds = [map.lines_builds, map.routes_builds]
	await _painted_all(map)
	t.equal(map._pictures.size(), 12, "three levels, day and night, lines and routes are all painted ahead")
	_tour(map)
	t.equal([map.lines_builds, map.routes_builds], builds, "so the first zoom waits for none of them")
	map.zoom_out()
	var now := MapLines.routes(geo, MapPalette.DUSK, map.tile_px, map._covered, map._locked_rails, map._tiles)
	t.truth(map.routes_night.texture.get_image().get_data() == now.get_data(), "a picture painted ahead is the one the zoom would have painted")

	var calm: PackedByteArray = map.routes_rect.texture.get_image().get_data()
	builds = [map.lines_builds, map.routes_builds]
	map.apply_snapshot(_rows(geo, true), "")
	t.equal([map.lines_builds, map.routes_builds], builds, "new barricades do not stop the game to repaint the roads")
	await _painted_all(map)
	t.truth(map.routes_rect.texture.get_image().get_data() != calm, "they show on the roads once painted in the background")
	map.zoom_in()
	now = MapLines.routes(geo, MapPalette.DAY, map.tile_px, map._covered, map._locked_rails, map._tiles)
	t.truth(map.routes_rect.texture.get_image().get_data() == now.get_data(), "and the other levels follow them")
	map.free()

	map = _map()
	await process_frame
	t.truth(not map._ahead.is_empty(), "sanity: a new map is painting in the background")
	map.free()
	t.truth(true, "closing the map in the middle of it is safe")
	quit(t.finish())
