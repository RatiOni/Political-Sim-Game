extends SceneTree

## Before/after captures for the two-map rebuild (2026-11-21 brief): the real
## dashboard of a fresh campaign (seed 424242, contextual role, daylight, no
## selection), the domestic map and the world map in their main views at fit,
## then fixed close-ups. Close-ups are centred on named places (cities, country
## labels) so the same place is framed before and after even where it moved.
## Usage (windowed; shaders need a renderer):
##   Godot --path godot --script res://tools/maps_compare_capture.gd -- --out=DIR --size=1280x720 --tag=before

var out := ""
var tag := "shot"
var size := Vector2i(1280, 720)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
		elif arg.begins_with("--size="):
			var p := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(p[0]), int(p[1]))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name: String) -> void:
	for _i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "%s/%s_%s_%dx%d.png" % [out, tag, name, size.x, size.y]
	root.get_texture().get_image().save_png(path)
	print("shot ", path)


func _city(map: ArdeniaMap, name: String) -> Vector2:
	for c in map._geo.cities:
		if String(c["name"]) == name:
			return Vector2(c["point"])
	push_error("no city " + name)
	return Vector2(0.5, 0.5)


## The middle of a region when the map has it, otherwise `fallback`.
func _region_or(map: ArdeniaMap, id: String, fallback: Vector2) -> Vector2:
	var centres := map._region_centres()
	return centres[id] if centres.has(id) else fallback


func _close(map: ArdeniaMap, point: Vector2, steps: int, name: String) -> void:
	while map.tile_px != ArdeniaMap.LEVELS[0]:
		map.zoom_out()
	for _i in steps:
		map.zoom_in()
	map.centre_on(point)
	await _shot(name)


func _run() -> void:
	root.get_window().size = size
	root.size = size
	root.gui_disable_input = true
	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = "contextual"
	flow.pending_seed = 424242
	var app: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.autosave_slot = ""
	root.add_child(app)
	for _i in 60:
		await process_frame
	await create_timer(2.0).timeout
	var map: ArdeniaMap = app.find_child("ArdeniaMap", true, false)
	map.set_process(false)
	map.set_dusk(false)
	for mode in ["physical", "political", "pressure", "parties"]:
		app._map_modes.choose(mode)
		await _shot("d_%s" % mode)
	app._map_modes.choose("physical")
	var sela := _city(map, "Sela")
	var tavri := _city(map, "Tavri")
	await _close(map, _city(map, "Vetrenka"), 2, "dc_vetrenka_harbour")
	await _close(map, _city(map, "Selvara"), 2, "dc_selvara_bay")
	await _close(map, tavri, 2, "dc_tavri_estuary")
	await _close(map, (_city(map, "Vashtera") + _city(map, "Karsen")) / 2.0, 1, "dc_capital_upper_kesla")
	await _close(map, _region_or(map, "lower_kesla", (sela + tavri) / 2.0), 2, "dc_lower_kesla")
	await _close(map, _region_or(map, "mining_basin", sela + Vector2(-0.03, 0.12)), 2, "dc_mining_basin")
	while map.tile_px != ArdeniaMap.LEVELS[0]:
		map.zoom_out()
	app._set_scope("world")
	var world: WorldMap = app.find_child("WorldMap", true, false)
	world.set_process(false)
	world._material.set_shader_parameter("dusk", 0.0)
	for v in ["physical", "political"]:
		app._world_views.select(WorldMap.VIEWS.find(v))
		world.set_view(v)
		await _shot("w_%s" % v)
	app._world_views.select(WorldMap.VIEWS.find("physical"))
	world.set_view("physical")
	var marisca: Array = world._entries["marisca"]["label"]
	world.zoom_at(world._origin + Vector2(float(marisca[0]) - 60.0, float(marisca[1])) * world._scale, 2.5)
	await _shot("wc_strait")
	world.zoom_at(Vector2(size) / 2.0, 0.1)
	var ardenia: Array = world._entries["ardenia"]["label"]
	var turaz: Array = world._entries["turaz"]["label"]
	var mid := (Vector2(float(ardenia[0]), float(ardenia[1])) + Vector2(float(turaz[0]), float(turaz[1]))) / 2.0
	world.zoom_at(world._origin + mid * world._scale, 1.8)
	await _shot("wc_both_seas")
	quit(0)
