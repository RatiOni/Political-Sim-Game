extends SceneTree
## The 177-seat chamber as the player sees it: the dashboard's seat strip and
## the legislation desk's parliament room, in government and in opposition.
## Windowed, a few seconds; it quits itself. Set APPDATA to a scratch folder.
## Usage: --script res://tools/chamber_capture.gd -- --out=C:/path [--size=1920x1080]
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
	root.get_texture().get_image().save_png("%s/chamber_%s_%dx%d.png" % [out, name, size.x, size.y])
	print("shot ", name)


func _app(role: String) -> Node:
	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = role
	flow.pending_seed = 424242
	var app: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.save_slot = "zz_chamber_capture"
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
	for role in ["government", "opposition"]:
		var app: Node = await _app(role)
		var total := 0
		for f in app._game._state.country.factions:
			total += f.seats
		print("%s: %d seats" % [role, total])
		await _shot("%s_dashboard" % role)
		if role == "government":
			await app._go_to_desk("legislation")
			for _i in range(12):
				await process_frame
			await _shot("government_parliament")
		app.queue_free()
		await process_frame
	for suffix in ["", ".tmp", ".bak"]:
		var path := "user://saves/zz_chamber_capture.json%s" % suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	quit(0)
