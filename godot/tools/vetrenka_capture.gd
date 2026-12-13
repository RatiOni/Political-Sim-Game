extends SceneTree

## Vetrenka's visible states with the zoom fix (V6): for each vetrenka_status,
## the props by Vetrenka's city at each zoom level, the default view (where a
## lone prop must still read) named "default".
## Usage: --script res://tools/vetrenka_capture.gd -- --size=1920x1080 --out=DIR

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
		push_error("vetrenka_capture: pass -- --out=<directory>")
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
	var city := Vector2.ZERO
	for c in geo.cities:
		if String(c["region"]) == "vetrenka":
			city = Vector2(c["point"])
			break
	for status in VetrenkaProps.PROPS.keys():
		var rows := []
		for rid in geo.region_ids:
			var row := {"id": rid, "population": 800.0, "development": 0.5, "unemployment": 0.06}
			if rid == "vetrenka":
				row["vetrenka_status"] = status
			rows.append(row)
		map.apply_snapshot(rows, "")
		map.ascii._last_key = 0
		map.ascii.refresh()
		var label: String = status if status != "" else "default"
		for px in ArdeniaMap.LEVELS:
			map._zoom_to(px, null)
			map.centre_on(city)
			for _i in 30:
				await process_frame
			map.ascii._last_key = 0
			map.ascii.refresh()
			var tag := "default" if px == map.default_tile_px() else "level%d" % px
			var name := "vetrenka_%s_%s_%dx%d" % [label, tag, size.x, size.y]
			await _shot(name)
			_close_up(map.map_to_local(city), name + "_close")
	quit(0)


## The shot round Vetrenka's city, blown up 4x so the props can be read.
func _close_up(at: Vector2, name: String) -> void:
	var image := root.get_texture().get_image()
	var half := Vector2i(root.size.y / 8, root.size.y / 12)
	var area := Rect2i(Vector2i(at) - half, half * 2).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var crop := image.get_region(area)
	crop.resize(crop.get_width() * 4, crop.get_height() * 4, Image.INTERPOLATE_NEAREST)
	crop.save_png("%s/%s.png" % [out, name])
