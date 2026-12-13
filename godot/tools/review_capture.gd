extends SceneTree
## Dashboard and the Vetrenka brief at one size, for the 14 Nov review.
## Usage: --script res://tools/review_capture.gd -- --out=C:/path --size=1280x720
var out := ""
var size := Vector2i(1280, 720)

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
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func _run() -> void:
	root.get_window().size = size
	root.size = size
	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = "contextual"
	flow.pending_seed = 424242
	var app: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.save_slot = "zz_review_capture"
	app.autosave_slot = ""
	root.add_child(app)
	for _i in range(60):
		await process_frame
	await _shot("dashboard")
	app._select_region("vetrenka")
	for _i in range(12):
		await process_frame
	await _shot("vetrenka")
	app._leave_region_focus()
	for _i in range(40):
		app._apply_day_result(app._game.advance_day())
		await process_frame
	await _shot("dashboard_later")
	quit(0)
