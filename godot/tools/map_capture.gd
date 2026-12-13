extends SceneTree

## Shoots the Ardenia map alone at each zoom level, day and night, then the
## world map, for visual review. Windowed so the art renders.
## Usage: --resolution 1600x960 --script res://tools/map_capture.gd -- --out=DIR

var out := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if out == "":
		push_error("map_capture: pass -- --out=<directory>")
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
	var map := ArdeniaMap.new()
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(map)
	for _i in 8:
		await process_frame
	# Hold the light where the shots put it, not where the clock is.
	map.set_process(false)
	for night in [false, true]:
		map.set_dusk(night)
		for px in ArdeniaMap.LEVELS:
			map._user_zoomed = true
			map._set_level(px)
			await _shot("map_%d_%s" % [px, "night" if night else "day"])
	# The physical view: the ground alone, no wash or neighbour tints.
	map.set_dusk(false)
	map.set_map_mode(MapModes.PHYSICAL)
	for px in [ArdeniaMap.OVERVIEW, ArdeniaMap.DETAIL]:
		map._set_level(px)
		await _shot("map_%d_physical" % px)
	# The political view: Ardenia and its neighbours each in their own colour.
	map.set_map_mode(MapModes.POLITICAL)
	for px in [ArdeniaMap.OVERVIEW, ArdeniaMap.DETAIL]:
		map._set_level(px)
		await _shot("map_%d_political" % px)
	# Trains on the rail, close in, with the clock run on so they are spread.
	map.set_map_mode("pressure")
	map._set_level(ArdeniaMap.DETAIL)
	map.trains._time = 30.0
	await _shot("map_8_trains")
	# Building work round Vashtera: scaffolding going up, rubble coming down.
	map._set_level(ArdeniaMap.OVERVIEW)
	var until := Time.get_ticks_msec() + 600000
	for y in range(46, 56):
		for x in range(70, 84):
			map.construction[Vector2i(x, y)] = ["scaffold" if y < 51 else "rubble", until]
	map.ascii._last_key = 0
	map.ascii.refresh()
	await _shot("map_4_construction")
	map.construction.clear()
	map.ascii._last_key = 0
	map.ascii.refresh()
	# New towns: every region at a modest population, then grown.
	map.set_map_mode(MapModes.PHYSICAL)
	map._set_level(ArdeniaMap.DETAIL)
	for pop in [700.0, 1300.0]:
		var rows := []
		for id in map._geo.region_ids:
			rows.append({"id": id, "population": pop, "development": 0.5})
		map.apply_snapshot(rows, "")
		await create_timer(GrowthPainter.FLIP_SECONDS + 0.3).timeout
		map.construction.clear()
		map.ascii._last_key = 0
		map.ascii.refresh()
		await _shot("map_8_towns_%d" % int(pop))
	# Programme buildings: every programme finished in every region.
	var done := ProgrammeSites.BUILDING.keys().map(func(id: String) -> Dictionary: return {"program_id": id, "month": 1})
	var built := []
	for id in map._geo.region_ids:
		built.append({"id": id, "population": 700.0, "development": 0.5, "unemployment": 0.1, "programmes_done": done})
	map.apply_snapshot(built, "")
	await create_timer(GrowthPainter.FLIP_SECONDS + 0.3).timeout
	map.construction.clear()
	map.ascii._last_key = 0
	map.ascii.refresh()
	await _shot("map_8_programmes")
	map.set_map_mode("pressure")
	# Dusk halfway: the light fades, it does not switch.
	map.set_map_mode("pressure")
	map._set_level(ArdeniaMap.OVERVIEW)
	map._shade(0.5)
	await _shot("map_4_dusk_half")
	map.queue_free()
	# The world map, drawn in the same style.
	var world := WorldMap.new()
	world.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(world)
	world.select_country("krasova")
	await _shot("world_political")
	world.set_view("relations")
	await _shot("world_relations")
	quit(0)
