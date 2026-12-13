extends SceneTree
## Each desk room alone, at the frame sizes the desks give it, for review.
## Usage: --script res://tools/room_capture.gd -- --out=C:/path [--sizes=768x675,300x473]
const ROOMS := ["treasury", "parliament", "foreign", "records", "situation", "opposition"]
var out := ""
var sizes: Array[Vector2i] = [Vector2i(768, 675), Vector2i(300, 473)]


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--sizes="):
			sizes.clear()
			for s in arg.trim_prefix("--sizes=").split(","):
				var p := s.split("x")
				sizes.append(Vector2i(int(p[0]), int(p[1])))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _run() -> void:
	for size in sizes:
		root.get_window().size = size
		root.size = size
		for room_name in ROOMS:
			var room := load("res://scripts/ui/desk/room_%s.gd" % room_name) as GDScript
			var view := DeskView.new()
			view.painter = room.paint
			view.data = room.data_from({})
			view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(view)
			for _i in range(20):
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%dx%d.png" % [out, room_name, size.x, size.y])
			print("shot ", room_name, " ", size)
			view.queue_free()
			await process_frame
	quit(0)
