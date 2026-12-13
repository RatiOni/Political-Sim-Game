extends SceneTree

## A converted picture as it was (all-glyph print, top) above the same picture
## as pixel art with a light glyph accent (bottom), for sign-off.
## Usage: --script res://tools/surface_compare.gd -- --out=DIR --surface=NAME
## NAME is "menu" or a desk room (treasury, parliament, foreign, records,
## situation, opposition). Writes <NAME>.png and <NAME>_zoom.png (2x centre).

const MENU := Vector2(800, 450)
const ROOM := Vector2(900, 400)

var out := ""
var surface := "menu"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--surface="):
			surface = arg.trim_prefix("--surface=")
	if out == "":
		push_error("surface_compare: pass -- --out=<directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _make(look: String) -> Control:
	if surface == "menu":
		var menu := MenuBackdrop.new()
		menu.look = look
		return menu
	var room := DeskView.new()
	room.look = look
	room.painter = (load("res://scripts/ui/desk/room_%s.gd" % surface) as GDScript).paint
	return room


func _run() -> void:
	var panel := MENU if surface == "menu" else ROOM
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(int(panel.x) + 40, int(panel.y * 2.0) + 60)
	var back := ColorRect.new()
	back.color = UiPalette.WINDOW
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var y := 20.0
	for look in ["printed", "accent"]:
		var view := _make(look)
		view.position = Vector2(20, y)
		view.size = panel
		root.add_child(view)
		y += panel.y + 20.0
	for _i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	shot.save_png("%s/%s.png" % [out, surface])
	var w := int(panel.x * 0.4)
	var zoom := shot.get_region(Rect2i(Vector2i(20 + int(panel.x * 0.3), 20), Vector2i(w, int(panel.y * 2.0) + 20)))
	zoom.resize(zoom.get_width() * 2, zoom.get_height() * 2, Image.INTERPOLATE_NEAREST)
	zoom.save_png("%s/%s_zoom.png" % [out, surface])
	print("surface_compare: ", surface)
	quit(0)
