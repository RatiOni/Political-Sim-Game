extends SceneTree
## The legislation and opposition desks with their filled main action, at one
## size, for review. Windowed, a few seconds; it quits itself.
## Usage: --script res://tools/main_action_capture.gd -- --out=C:/path [--size=1920x1080]
var out := ""
var size := Vector2i(1920, 1080)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--size="):
			var p := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(p[0]), int(p[1]))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%dx%d.png" % [out, name, size.x, size.y])
	print("shot ", name)


func _app(role: String) -> Node:
	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = role
	flow.pending_seed = 424242
	var app: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.save_slot = "zz_main_action_capture"
	app.autosave_slot = ""
	root.add_child(app)
	for _i in range(30):
		await process_frame
	if app.get("_guide") != null:
		app._guide.turn_off()
	return app


func _run() -> void:
	root.get_window().size = size
	root.size = size
	var app: Node = await _app("contextual")
	await app._go_to_desk("legislation")
	for _i in range(10):
		await process_frame
	await _shot("legislation")
	app.queue_free()
	await process_frame
	app = await _app("opposition")
	app._open_opposition()
	for _i in range(10):
		await process_frame
	await _shot("opposition")
	for suffix in ["", ".tmp", ".bak"]:
		var path := "user://saves/zz_main_action_capture.json%s" % suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	quit(0)
