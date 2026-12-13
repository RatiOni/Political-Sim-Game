extends SceneTree

var out := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if out.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var flow := root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = "contextual"
	flow.pending_seed = 424242
	var app = load("res://scenes/main.tscn").instantiate()
	app.autosave_slot = ""
	root.add_child(app)
	for i in 16:
		await process_frame
	var map: ArdeniaMap = app.find_child("ArdeniaMap", true, false)
	map.set_process(false)
	map.set_dusk(false)
	for mode in MapModes.MODES:
		app._map_modes.choose(mode)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		assert(img.get_size() == Vector2i(1280, 720))
		assert(img.save_png(out.path_join(mode + ".png")) == OK)
		print("CAPTURE 1280x720 ", mode)
	app._map_modes.choose("physical")
	map.zoom_in()
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(out.path_join("terrain-detail.png")) == OK)
	map.zoom_out()
	map.select_region("vetrenka")
	map.hovered_id = "vashtera"
	map.set_dusk(true)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("selection-night.png"))
	app._set_scope("world")
	var world: WorldMap = app.find_child("WorldMap", true, false)
	world.set_process(false)
	world._material.set_shader_parameter("dusk", 0.0)
	for lens in ["political", "physical"]:
		world.set_view(lens)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(out.path_join("world-" + lens + ".png")) == OK)
	world.set_view("political")
	var east := (Vector2(world._entries["temirsk"]["label"][0], world._entries["temirsk"]["label"][1])
		+ Vector2(world._entries["ulgar"]["label"][0], world._entries["ulgar"]["label"][1])
		+ Vector2(world._entries["hanlin"]["label"][0], world._entries["hanlin"]["label"][1])) / 3.0
	world.zoom_at(world._origin + east * world._scale, 2.2)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(out.path_join("world-east-frontiers.png")) == OK)
	quit(0)
