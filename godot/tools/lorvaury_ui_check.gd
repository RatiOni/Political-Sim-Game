extends SceneTree

## The Lorvaury maps in the playable dashboard (22 Nov 2026 brief), driven by
## real input pushed through the window: a drag pans without selecting, a
## click selects a region or a country, the wheel zooms about the cursor, the
## terrain view switches, the Brodets flood works and the Haldovo pit stand in
## their regions, and a saved game loads back onto the same maps. Each step
## prints CHECK ok/FAIL and takes a screenshot.
## Usage (windowed):
##   Godot --path godot --script res://tools/lorvaury_ui_check.gd -- --out=DIR --size=1280x720

var out := ""
var size := Vector2i(1280, 720)
var app: Node
var map: ArdeniaMap
var failures := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--size="):
			var p := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(p[0]), int(p[1]))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	failures += 0 if ok else 1
	print("CHECK %s  %s" % ["ok  " if ok else "FAIL", what])


func _shot(name: String) -> void:
	for _i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "%s/ui_%s_%dx%d.png" % [out, name, size.x, size.y]
	root.get_texture().get_image().save_png(path)
	print("shot ", path)


func _button(at: Vector2, pressed: bool, index := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.pressed = pressed
	e.position = at
	e.global_position = at
	root.push_input(e)
	await process_frame


func _move(at: Vector2, relative: Vector2, held := true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.relative = relative
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e)
	await process_frame


func _click(at: Vector2) -> void:
	await _move(at, Vector2.ZERO, false)
	await _button(at, true)
	await _button(at, false)


func _drag(from: Vector2, by: Vector2) -> void:
	await _move(from, Vector2.ZERO, false)
	await _button(from, true)
	for k in 6:
		await _move(from + by * (k + 1) / 6.0, by / 6.0)
	await _button(from + by, false)


func _wheel(at: Vector2, up: bool) -> void:
	await _move(at, Vector2.ZERO, false)
	await _button(at, true, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN)
	await _button(at, false, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN)


func _city(name: String) -> Vector2:
	for c in map._geo.cities:
		if c["name"] == name:
			return c["point"]
	return Vector2(-1, -1)


## Where a domestic map point is drawn on the screen.
func _screen(point: Vector2) -> Vector2:
	return map.get_global_transform_with_canvas() * map.map_to_local(point)


func _run() -> void:
	root.get_window().size = size
	root.size = size
	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = "contextual"
	flow.pending_seed = 424242
	app = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.autosave_slot = ""
	root.add_child(app)
	for _i in 60:
		await process_frame
	await create_timer(2.0).timeout
	map = app.find_child("ArdeniaMap", true, false)
	map.set_process(false)
	map.set_dusk(false)
	await _domestic()
	await _world()
	await _save_load()
	print("UI CHECKS: %s" % ("all ok" if failures == 0 else "%d failed" % failures))
	quit(0 if failures == 0 else 1)


func _domestic() -> void:
	app._map_modes.choose("political")
	await _shot("1_domestic_political")
	var before: String = app.selected_region_id
	var focus: Vector2 = map._focus
	var centre := _screen(map._region_centres()["sela"])
	await _drag(centre, Vector2(60, 25))
	_check(app.selected_region_id == before, "a drag on the domestic map selects nothing (still %s)" % before)
	_check(map._focus != focus or map.tile_px == ArdeniaMap.LEVELS[0], "and pans the map, or the whole country already fits")
	for id in ["lower_kesla", "mining_basin", "vetrenka"]:
		await _click(_screen(map._region_centres()[id]))
		_check(app.selected_region_id == id, "a click on %s selects it (%s)" % [id, app.selected_region_id])
	await _shot("2_domestic_vetrenka_selected")
	var tavri := _city("Tavri")
	var at := _screen(tavri)
	var px := map.tile_px
	await _wheel(at, true)
	await _wheel(at, true)
	_check(map.tile_px > px, "the wheel zooms the domestic map in (%d -> %d px tiles)" % [px, map.tile_px])
	var under := map.local_to_map(map.get_global_transform_with_canvas().affine_inverse() * at)
	_check(under.distance_to(tavri) < 0.03, "about the cursor: Tavri stays under it (%.3f off)" % under.distance_to(tavri))
	await _shot("3_domestic_kesla_mouth")
	app._map_modes.choose("physical")
	await _shot("4_domestic_terrain_kesla_mouth")
	# The flood works at Brodets and the pit at Haldovo stand in their regions.
	var props: Dictionary = map.vetrenka_props
	for spec in [["lower_kesla", ["works", "depot"]], ["mining_basin", ["factory_idle", "housing"]]]:
		var region: int = map._geo.region_ids.find(spec[0])
		var found := {}
		for cell: Vector2i in props:
			if TileBaker.region_at_tile(map._tiles, cell) == region:
				found[String(props[cell])] = true
		for kind: String in spec[1]:
			_check(found.has(kind), "%s carries its %s on the map" % [spec[0], kind])
	while map.tile_px != ArdeniaMap.LEVELS[0]:
		map.zoom_out()
	await _click(_screen(map._region_centres()["mining_basin"]))
	await _shot("5_domestic_terrain_basin")


func _world() -> void:
	app._set_scope("world")
	var world: WorldMap = app.find_child("WorldMap", true, false)
	world.set_process(false)
	world._material.set_shader_parameter("dusk", 0.0)
	app._world_views.select(WorldMap.VIEWS.find("political"))
	world.set_view("political")
	await _shot("6_world_overview")
	var label := func(id: String) -> Vector2:
		var p: Array = world._entries[id]["label"]
		return world.get_global_transform_with_canvas() * (world._origin + Vector2(float(p[0]), float(p[1])) * world._scale)
	await _click(label.call("marisca"))
	_check(world.selected_id == "marisca", "a click selects Marisca (%s)" % world.selected_id)
	var target: Vector2 = label.call("ardenia")
	var world_point := (world.get_global_transform_with_canvas().affine_inverse() * target - world._origin) / world._scale
	await _wheel(target, true)
	await _wheel(target, true)
	await _wheel(target, true)
	var after := (world.get_global_transform_with_canvas().affine_inverse() * target - world._origin) / world._scale
	_check(after.distance_to(world_point) < 2.0, "the wheel zooms the world about the cursor (%.2f px off)" % after.distance_to(world_point))
	# Zoomed in, a drag pans the world (at the overview the world already fills the panel).
	var picked := world.selected_id
	var origin := world._origin
	await _drag(world.get_global_rect().get_center(), Vector2(-80, 30))
	_check(world._origin != origin, "a drag pans the zoomed world map")
	_check(world.selected_id == picked, "and changes no selection (still %s)" % picked)
	app._world_views.select(WorldMap.VIEWS.find("physical"))
	world.set_view("physical")
	await _shot("7_world_terrain_aster_sea")
	var vetrenka := WorldProjection.to_world(map._region_centres()["vetrenka"])
	var screen := world.get_global_transform_with_canvas() * (world._origin + vetrenka * world._scale)
	_check(world.country_at(world.get_global_transform_with_canvas().affine_inverse() * screen) == "vetrenka", "Vetrenka is its own target on the world map")
	app._set_scope("ardenia")


func _save_load() -> void:
	var saved: Dictionary = app._game.save("lorvaury_check")
	_check(saved.get("ok", false), "the game saves (%s)" % saved.get("error", "ok"))
	var loaded: Dictionary = app._game.load("lorvaury_check")
	_check(loaded.get("ok", false), "and loads (%s)" % loaded.get("error", "ok"))
	app.apply_snapshot(app._game.snapshot())
	for _i in 10:
		await process_frame
	_check(app._game._state.regions.size() == 12, "with its twelve regions")
	var tavri := _city("Tavri")
	_check(map.region_at(map.map_to_local(tavri)) == "kelvet", "on the same map (Tavri in Kelvet)")
	await _click(_screen(map._region_centres()["lower_kesla"]))
	_check(app.selected_region_id == "lower_kesla", "and the loaded map still takes clicks")
	await _shot("8_after_load")
	if saved.get("ok", false):
		DirAccess.remove_absolute(String(saved["path"]))
