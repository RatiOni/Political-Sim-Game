extends SceneTree

## The character-cell test screen: six panels drawn entirely in glyphs.
##
## Interactive:  --path godot --script res://tools/glyph_testbed.gd
## Capture:      ... --resolution 1920x1080 --script res://tools/glyph_testbed.gd -- --out=C:/dir
## Measure too:  ... -- --out=C:/dir --perf
## Exact size:    ... -- --size=1280x720  (physical px; --resolution is scaled by the desktop DPI)
## Simulated DPR: ... -- --dpr=1.5   (canvas scale; cells stay on physical pixels)

const STATIC_FRAMES := 240
const ANIM_FRAMES := 480

var out := ""
var perf := false
var dpr := 1.0
var want_size := Vector2i.ZERO
var main_grid: GlyphGrid
var main_view: GlyphGridView
var portrait_view: GlyphGridView
var table_view: GlyphGridView
var smoke: GlyphDemo.Smoke
var step_usec := 0
var _measuring := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg == "--perf":
			perf = true
		elif arg.begins_with("--dpr="):
			dpr = float(arg.trim_prefix("--dpr="))
		elif arg.begins_with("--size="):
			# Physical pixels, whatever the desktop scale does to --resolution.
			var wh := arg.trim_prefix("--size=").split("x")
			want_size = Vector2i(int(wh[0]), int(wh[1]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_factor = dpr
	_build()
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		_run.call_deferred()


func _build() -> void:
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	main_grid = GlyphGrid.for_tier(GlyphGrid.Tier.OPERATIONS, GlyphBank.cell_aspect())
	GlyphDemo.build_main(main_grid)
	smoke = GlyphDemo.Smoke.new(GlyphDemo.inner(GlyphDemo.SMOKE))
	smoke.step(main_grid)
	main_view = _view(host, main_grid)
	main_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_view = _view(host, GlyphDemo.build_portrait())
	portrait_view.draw_letterbox = false
	table_view = _view(host, GlyphDemo.build_table())
	table_view.draw_letterbox = false


static func _view(host: Control, grid: GlyphGrid) -> GlyphGridView:
	var v := GlyphGridView.new()
	host.add_child(v)
	v.setup(grid)
	return v


func _process(delta: float) -> bool:
	_place(portrait_view, GlyphDemo.PORTRAIT)
	_place(table_view, GlyphDemo.TABLE)
	if smoke.anim.advance(delta) > 0:
		var t0 := Time.get_ticks_usec()
		smoke.step(main_grid)
		step_usec += Time.get_ticks_usec() - t0
	return false


## Nested surfaces sit inside their panel on the main grid, at their own
## tier's screen cell size. Placement is recomputed every frame (cheap) so a
## window resize keeps them aligned.
func _place(view: GlyphGridView, panel: Rect2i) -> void:
	main_view.update_now()
	var logical := Vector2(root.size) / dpr
	var cell := GlyphGrid.tier_cell(view.grid.tier, GlyphBank.cell_aspect(), logical, dpr)
	var rect := main_view.cells_to_local(GlyphDemo.inner(panel))
	if view.fixed_cell != cell or view.position != rect.position or view.size != rect.size:
		view.fixed_cell = cell
		view.position = rect.position
		view.size = rect.size


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	if want_size != Vector2i.ZERO:
		root.size = want_size
	await _frames(20)
	var tag := "%dx%d" % [root.size.x, root.size.y] + ("_dpr%.1f" % dpr if dpr != 1.0 else "")
	await _capture(tag)
	if perf:
		await _measure(tag)
	quit(0)


func _capture(tag: String) -> void:
	smoke.anim.playing = false
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/testbed_%s.png" % [out, tag])
	_crop(img, _phys(portrait_view, Rect2(Vector2.ZERO, portrait_view.size)), "%s/portrait_4x_%s.png" % [out, tag])
	_crop(img, _phys(main_view, main_view.cells_to_local(GlyphDemo.inner(GlyphDemo.MAP))), "%s/map_4x_%s.png" % [out, tag])
	_crop(img, _phys(main_view, main_view.cells_to_local(GlyphDemo.inner(GlyphDemo.SMOKE))), "%s/smoke_4x_%s.png" % [out, tag])
	_crop(img, _phys(main_view, main_view.cells_to_local(GlyphDemo.inner(GlyphDemo.EDGES))), "%s/edges_4x_%s.png" % [out, tag])
	print("captured ", tag)
	smoke.anim.playing = true


func _phys(view: Control, local: Rect2) -> Rect2i:
	var xf := view.get_viewport().get_final_transform() * view.get_global_transform_with_canvas()
	return Rect2i(Rect2(xf * local.position, local.size * xf.get_scale()).abs())


static func _crop(img: Image, rect: Rect2i, path: String) -> void:
	rect = rect.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var part := img.get_region(rect)
	part.resize(rect.size.x * 4, rect.size.y * 4, Image.INTERPOLATE_NEAREST)
	part.save_png(path)


func _measure(tag: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var result := {"resolution": tag, "cells_total": main_grid.cols * main_grid.rows + portrait_view.grid.cols * portrait_view.grid.rows + table_view.grid.cols * table_view.grid.rows}
	smoke.anim.playing = false
	result["static"] = await _sample(STATIC_FRAMES, vp)
	smoke.anim.playing = true
	step_usec = 0
	var f0 := smoke.anim.frame
	result["animating"] = await _sample(ANIM_FRAMES, vp)
	var steps := maxi(smoke.anim.frame - f0, 1)
	result["animating"]["smoke_steps"] = steps
	result["animating"]["smoke_step_ms"] = step_usec / 1000.0 / steps
	# Worst case: every row of every surface re-recorded every frame.
	smoke.anim.playing = false
	result["full_redraw"] = await _sample(120, vp, true)
	var text := JSON.stringify(result, "  ")
	print(text)
	var f := FileAccess.open("%s/perf_%s.json" % [out, tag], FileAccess.WRITE)
	f.store_string(text)


func _sample(frames: int, vp: RID, force_all := false) -> Dictionary:
	await _frames(10)
	for v in [main_view, portrait_view, table_view]:
		v.cells_drawn = 0
		v.rows_drawn = 0
	var cells := 0
	var rows := 0
	var busiest := 0
	var cpu := 0.0
	var gpu := 0.0
	var t0 := Time.get_ticks_usec()
	for _i in frames:
		if force_all:
			for v in [main_view, portrait_view, table_view]:
				v.grid.mark_all_dirty()
		await process_frame
		var n := 0
		var rws := 0
		for v in [main_view, portrait_view, table_view]:
			n += v.cells_drawn
			rws += v.rows_drawn
			v.cells_drawn = 0
			v.rows_drawn = 0
		cells += n
		rows += rws
		busiest = maxi(busiest, n)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var wall := (Time.get_ticks_usec() - t0) / 1000.0
	return {
		"frames": frames,
		"frame_ms_wall": wall / frames,
		"render_cpu_ms": cpu / frames,
		"render_gpu_ms": gpu / frames,
		"cells_drawn_per_frame": float(cells) / frames,
		"rows_redrawn_per_frame": float(rows) / frames,
		"busiest_frame_cells": busiest,
	}
