extends SceneTree

## The old hand-pixelled town above the printed one (the same scene in
## characters), at the dossier panel's size, for side-by-side review.
## Usage: --script res://tools/town_compare.gd -- --out=DIR [--region=id] [--day] [--revolt]
## --revolt uses a region the state has lost (development 5%, reach 4%,
## pressure 90%, unemployment 22%), as Vetrenka stands at the 1993 start.
## Writes town_<region>_<day|night>.png and a 3x zoom of its centre.

const PANEL := Vector2(1540, 465)

var out := ""
var region_id := "zavost"
var day := false
var revolt := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--region="):
			region_id = arg.trim_prefix("--region=")
		elif arg == "--day":
			day = true
		elif arg == "--revolt":
			revolt = true
	if out == "":
		push_error("town_compare: pass -- --out=<directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _region() -> Dictionary:
	if revolt:
		return {"id": region_id, "development": 0.05, "state_reach": 0.04, "pressure": 0.9,
			"unemployment": 0.22, "insurgency": 0.0, "population_share": 0.08, "control": "state"}
	return {"id": region_id, "development": 0.62, "state_reach": 0.6, "pressure": 0.22,
		"unemployment": 0.12, "insurgency": 0.0, "population_share": 0.12, "control": "state"}


func _run() -> void:
	root.size = Vector2i(1580, 990)
	DayCycle._offset = fposmod((0.0 if day else 0.5) - DayCycle.phase() + DayCycle._offset, 1.0)
	var back := ColorRect.new()
	back.color = UiPalette.WINDOW
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var y := 20.0
	for look in ["pixel", "accent"]:
		var view := RegionView.new()
		view.look = look
		view.custom_minimum_size = Vector2.ZERO
		view.position = Vector2(20, y)
		view.size = PANEL
		root.add_child(view)
		view.show_region(_region())
		y += PANEL.y + 20.0
	for _i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var tag := "%s_%s%s" % [region_id, "day" if day else "night", "_revolt" if revolt else ""]
	shot.save_png("%s/town_%s.png" % [out, tag])
	var zoom := shot.get_region(Rect2i(Vector2i(560, 20), Vector2i(460, 950)))
	zoom.resize(zoom.get_width() * 2, zoom.get_height() * 2, Image.INTERPOLATE_NEAREST)
	zoom.save_png("%s/town_%s_zoom.png" % [out, tag])
	print("town_compare: ", tag)
	quit(0)
