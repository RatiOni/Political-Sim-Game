extends SceneTree

## Living map step 4 review shots: one region with finished programmes, the
## same map without, close in on that region's city.
## Usage: --script res://tools/programme_capture.gd -- --size=1280x720 --out=DIR

var out := ""
var size := Vector2i(1920, 1080)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var wh := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(wh[0]), int(wh[1]))
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if out == "":
		push_error("programme_capture: pass -- --out=<directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name: String) -> void:
	for _i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)


func _rows(geo: MapGeometry, done: Array) -> Array:
	var rows := []
	for rid in geo.region_ids:
		rows.append({"id": rid, "population": 800.0, "development": 0.5, "unemployment": 0.06,
				"programmes_done": done if rid == geo.region_ids[1] else []})
	return rows


func _run() -> void:
	root.get_window().size = size
	root.size = size
	var map := ArdeniaMap.new()
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(map)
	for _i in 8:
		await process_frame
	map.set_process(false)
	map.set_dusk(false)
	var geo: MapGeometry = map._geo
	var done := ProgrammeSites.BUILDING.keys() \
			.map(func(id: String) -> Dictionary: return {"program_id": id, "month": 12})
	for night in [false, true]:
		map.set_dusk(night)
		await _pass(map, geo, done, "night" if night else "day")
	quit(0)


## Without and with the finished programmes, at the map's default view.
func _pass(map: ArdeniaMap, geo: MapGeometry, done: Array, light: String) -> void:
	for pass_name in ["without", "with"]:
		map.apply_snapshot(_rows(geo, done if pass_name == "with" else []), "")
		map.construction.clear()
		map.ascii._last_key = 0
		map.ascii.refresh()
		var cells: Array = map.programme_sites.keys()
		var centre := Vector2.ZERO
		if cells.is_empty():
			centre = Vector2(_city(geo, geo.region_ids[1]))
		else:
			for cell in cells:
				centre += Vector2(cell)
			centre /= cells.size()
		map.centre_on(centre / Vector2(TileBaker.GRID))
		# Let the growth painter finish, then draw what stands.
		for _i in 90:
			await process_frame
		map.ascii._last_key = 0
		map.ascii.refresh()
		var name := "programmes_%s_%s_%dx%d" % [pass_name, light, root.size.x, root.size.y]
		await _shot(name)
		_close_up(map.map_to_local(centre / Vector2(TileBaker.GRID)), name + "_close")


func _city(geo: MapGeometry, region_id: String) -> Vector2i:
	for city in geo.cities:
		if String(city["region"]) == region_id:
			return Vector2i(Vector2(city["point"]) * Vector2(TileBaker.GRID))
	return TileBaker.GRID / 2


## The shot's region round `at`, blown up 4x so the buildings can be read.
func _close_up(at: Vector2, name: String) -> void:
	var image := root.get_texture().get_image()
	var half := Vector2i(root.size.y / 8, root.size.y / 12)
	var area := Rect2i(Vector2i(at) - half, half * 2).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var crop := image.get_region(area)
	crop.resize(crop.get_width() * 4, crop.get_height() * 4, Image.INTERPOLATE_NEAREST)
	crop.save_png("%s/%s.png" % [out, name])
