extends SceneTree
## The situation screen's lapse block as built, for
## review. With --event=tallest, every arrivable event waits and the one whose
## default takes the most lines is shown.
## Usage: --script res://tools/lapse_options_capture.gd -- --out=C:/path [--event=tallest] [--size=1280x720]
var out := ""
var event_id := "tallest"
var size := Vector2i(1280, 720)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--event="):
			event_id = arg.trim_prefix("--event=")
		elif arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				size = Vector2i(int(parts[0]), int(parts[1]))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _show(app: Node, id: String) -> EffectText:
	app._close_all_desks()
	app._selected_event_id = id
	app._situation_open = true
	app._refresh_situation()
	app._resize_layout()
	await _frames(4)
	return app.find_child("SituationPanel", true, false).find_child("SituationDefault", true, false)


func _run() -> void:
	root.get_window().size = size
	root.size = size
	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = "contextual"
	flow.pending_seed = 424242
	var app: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.save_slot = "zz_lapse_capture"
	app.autosave_slot = ""
	root.add_child(app)
	await _frames(40)
	if app.get("_guide") != null:
		app._guide.turn_off()
	var game: Node = root.get_node("NativeGame")
	var notes: Array[String] = []
	var ids: Array[String] = []
	for event: Dictionary in EventsSim.catalog():
		if (event_id == "tallest" and EventsSim.is_playable(event)) or String(event.get("id", "")) == event_id:
			EventsSim._arrive(game._state, event, "", notes)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	for r in app.snapshot.get("situations", []):
		ids.append(String(r["event_id"]))
	var best := ids[0] if not ids.is_empty() else event_id
	var most := -1
	for id in ids:
		var lines := (await _show(app, id)).get_line_count()
		if lines > most:
			most = lines
			best = id
	var lapse := await _show(app, best)
	await _frames(8)
	print("REPORT %s %dx%d lines=%d of %d h=%.0f text=%s" % [best, size.x, size.y, lapse.get_line_count(), lapse.max_lines_visible, lapse.size.y, lapse.plain()])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/lapse_%s_%dx%d.png" % [out, best, size.x, size.y])
	quit(0)
