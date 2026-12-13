extends SceneTree

## Renders a first session for visual review: the menu settled, the dashboard,
## the clock running, each desk, the pause menu, options, the save list and a
## month later. Windowed (not headless) so text and art actually render.
## Usage: --script res://tools/ux_capture.gd -- --out=C:/path [--size=1280x720]
## (Godot's own --resolution was not applied to the root here; --size is.)

const SLOT := "zz_ux_capture"

var out := ""
var size := Vector2i(1920, 1080)
var step := 0
var app: Node
## Converted surfaces that lost their colour (see `_colour_check`).
var grey: Array[String] = []
## A converted picture fails when its saturation falls under this share of
## its source's, or it shows more than HUE_LOSS fewer hue families.
const SAT_KEEP := 0.6
const HUE_LOSS := 2
## ...or its mean saturation is under this at all: a grey picture.
const SAT_MIN := 0.18


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				size = Vector2i(int(parts[0]), int(parts[1]))
	if out == "":
		push_error("ux_capture: pass -- --out=<directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _shot(name: String) -> void:
	step += 1
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%02d_%s.png" % [out, step, name])
	print("shot %02d %s" % [step, name])


## Every visible converted picture under `under`, compared with its own
## source (the converter hidden for one frame): mean saturation and hue
## families (twelve hue buckets holding at least 1% of the coloured pixels).
func _colour_check(tag: String, under: Node) -> void:
	for node in under.find_children("AsciiConvert", "", true, false):
		var cover := node as CanvasItem
		var surface := cover.get_parent() as Control
		if surface == null or not surface.is_visible_in_tree():
			continue
		var scale := root.get_final_transform().get_scale()
		var box := surface.get_global_rect()
		var area := Rect2i(Rect2(box.position * scale, box.size * scale)).intersection(Rect2i(Vector2i.ZERO, root.size))
		if area.size.x < 8 or area.size.y < 8:
			continue
		await RenderingServer.frame_post_draw
		var converted := _stats(root.get_texture().get_image().get_region(area))
		cover.visible = false
		await process_frame
		await RenderingServer.frame_post_draw
		var source := _stats(root.get_texture().get_image().get_region(area))
		cover.visible = true
		var ok: bool = converted[0] >= SAT_MIN and converted[0] >= source[0] * SAT_KEEP and converted[1] >= source[1] - HUE_LOSS
		print("colour %s: converted sat %.2f hues %d | source sat %.2f hues %d%s" % [tag, converted[0], converted[1], source[0], source[1], "" if ok else "  GREY"])
		if not ok:
			grey.append(tag)


## [mean saturation, hue families] of an image, sampled every 3 pixels.
func _stats(img: Image) -> Array:
	var sat := 0.0
	var n := 0
	var buckets := PackedInt32Array()
	buckets.resize(12)
	var coloured := 0
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			var c := img.get_pixel(x, y)
			sat += c.s
			n += 1
			if c.s > 0.2 and c.v > 0.15:
				buckets[int(c.h * 12.0) % 12] += 1
				coloured += 1
	var families := 0
	for b in buckets:
		families += 1 if coloured > 0 and b >= coloured * 0.01 else 0
	return [sat / maxf(n, 1.0), families]


func _close_overlays() -> void:
	for node in get_nodes_in_group(Overlay.GROUP):
		(node as Overlay).close()
	await _frames(3)


func _run() -> void:
	root.get_window().size = size
	root.size = size
	var menu: Node = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(240)
	await _shot("menu")
	await _colour_check("menu", menu)
	OptionsPanel.open(menu)
	await create_timer(0.4).timeout  # past Overlay.OPEN_S at any frame rate
	await _shot("options_from_menu")
	menu.queue_free()
	await _frames(2)

	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = "contextual"
	flow.pending_seed = 424242
	app = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.save_slot = SLOT
	app.autosave_slot = ""
	root.add_child(app)
	await _frames(12)
	await _shot("dashboard_paused")
	# A region opened: its town picture in the right column.
	app._select_region("vetrenka")
	await _frames(12)
	await _shot("region_vetrenka")
	app._open_region_panel()
	await _frames(12)
	await _shot("region_dossier_vetrenka")
	app._close_region_panel()
	await _frames(4)
	app._leave_region_focus()
	await _frames(4)
	app._toggle_pause()
	app._set_speed(3)
	await _frames(4)
	await _shot("dashboard_running_speed_3")
	app._toggle_pause()
	for desk in ["budget", "legislation", "diplomacy", "records"]:
		await app._go_to_desk(desk)
		await _frames(8)
		await _shot("desk_%s" % desk)
		await _colour_check("desk_%s" % desk, app)
	await app._go_to_desk("records")
	app._open_pause_menu()
	await create_timer(0.4).timeout  # past Overlay.OPEN_S at any frame rate
	await _shot("pause_menu")
	await _close_overlays()
	SaveDialog.open(app, "load", true)
	await create_timer(0.4).timeout  # past Overlay.OPEN_S at any frame rate
	await _shot("load_dialog")
	await _close_overlays()
	# Advance the days directly: _process would sit still behind the guide's
	# opening offer, which holds the clock.
	for _i in range(32):
		app._apply_day_result(app._game.advance_day())
		await _frames(1)
	await _frames(4)
	await _shot("after_one_month")
	for suffix in ["", ".tmp", ".bak"]:
		var path := "user://saves/%s.json%s" % [SLOT, suffix]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if not grey.is_empty():
		push_error("ux_capture: converted pictures lost their colour: %s" % ", ".join(grey))
		quit(1)
		return
	quit(0)
