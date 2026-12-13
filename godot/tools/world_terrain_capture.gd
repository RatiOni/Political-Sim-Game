extends SceneTree

var out := "res://.scratch/world-terrain-review"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var world := WorldMap.new()
	world.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(world)
	world.set_process(false)
	world._material.set_shader_parameter("dusk", 0.0)
	DirAccess.make_dir_recursive_absolute(out)
	for lens in ["political", "physical"]:
		world.set_view(lens)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		assert(shot.get_size() == Vector2i(1280, 720))
		assert(shot.save_png(out.path_join(lens + ".png")) == OK)
	world.select_country("ardenia")
	world._set_hover("krasova")
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(out.path_join("selection.png")) == OK)
	var home_label: Array = world._entries["ardenia"]["label"]
	world.zoom_at(world._origin + Vector2(home_label[0], home_label[1]) * world._scale, 2.5)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(out.path_join("zoom.png")) == OK)
	world._zoom = 1.0
	world._pan = Vector2.ZERO
	world._layout()
	var east := (Vector2(world._entries["temirsk"]["label"][0], world._entries["temirsk"]["label"][1])
		+ Vector2(world._entries["ulgar"]["label"][0], world._entries["ulgar"]["label"][1])
		+ Vector2(world._entries["hanlin"]["label"][0], world._entries["hanlin"]["label"][1])) / 3.0
	world.zoom_at(world._origin + east * world._scale, 2.2)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(out.path_join("east-frontiers.png")) == OK)
	world.queue_free()
	await process_frame
	quit(0)
