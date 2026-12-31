extends SceneTree

## Not a test: times how the window answers clicks (smoothness, 24 Dec). Needs
## a real window, a quiet machine and a scratch APPDATA (it writes saves):
##   godot --path godot --script res://tests/ui/smoothness_probe.gd [-- --reduced]
## Per action: the handler's own time, the time to the first drawn frame and the
## longest gap between frames over the watch window. It calls only what the
## game had before the smoothness work, so it gives "before" numbers too.

const AppHarness = preload("res://tests/ui/app_harness.gd")
const WATCH_USEC := 500_000


func _initialize() -> void:
	_run.call_deferred()


func _time(label: String, action: Callable, watch_usec := WATCH_USEC) -> void:
	await RenderingServer.frame_post_draw
	var t0 := Time.get_ticks_usec()
	action.call()
	var handler := (Time.get_ticks_usec() - t0) / 1000.0
	var first := -1.0
	var worst := 0.0
	var last := t0
	while Time.get_ticks_usec() - t0 < watch_usec:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if first < 0.0:
			first = (now - t0) / 1000.0
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	print("%-28s | handler %7.1f ms | first frame %7.1f ms | longest gap %7.1f ms" % [label, handler, first, worst])


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var h = AppHarness.new(self, "smoothness_probe")
	var app: Node = await h.fresh()
	if OS.get_cmdline_user_args().has("--reduced"):
		root.get_node("Settings").set_value("display/reduced_motion", true)
	await h.frames(30)
	await _time("idle", func() -> void: pass)
	for desk in ["budget", "legislation", "diplomacy", "records", "world", "cabinet"]:
		await _time("open %s" % desk, func() -> void: app._go_to_desk(desk))
		await _time("close %s" % desk, func() -> void: app._go_to_desk(desk))
	await _time("world map", func() -> void: app._set_scope("world"))
	await _time("ardenia map", func() -> void: app._set_scope("ardenia"))
	var regions: Array = app.snapshot.get("regions", [])
	for i in 2:
		var id := String(regions[i].get("id", ""))
		await _time("select region %s" % id, func() -> void:
			app._select_region(id)
			app.get_node("%ArdeniaMap").select_region(id))
	await _time("open dossier", func() -> void: app._open_region_panel())
	app._close_region_panel()
	await app._go_to_desk("budget")
	await h.frames(10)
	var sliders: Array = app.find_child("BudgetPanel", true, false).find_children("*", "HSlider", true, false)
	if not sliders.is_empty():
		var slider: HSlider = sliders[0]
		for step in [0.6, 0.4, 0.7]:
			await _time("budget slider to %.1f" % step, func() -> void:
				slider.value = lerpf(slider.min_value, slider.max_value, step))
	app._budget.reset_draft()
	await app._go_to_desk("budget")
	await app._go_to_desk("legislation")
	await h.frames(10)
	var propose: Button = app.find_child("ProposeBillButton", true, false)
	await _time("table a bill%s" % (" (disabled)" if propose.disabled else ""), func() -> void: propose.pressed.emit())
	await app._go_to_desk("legislation")
	await _time_days(app, h, 40)
	app.queue_free()
	await h.frames(5)
	await _time_menu(h)
	h.finish()
	quit(0)


## Every day is one click's worth of work; the month close is the heavy one.
func _time_days(app: Node, h, days: int) -> void:
	var worst := 0.0
	var close := 0.0
	app._paused = false
	for _i in range(days):
		# A situation or a vote may have stopped the clock: clear it first.
		for window in get_nodes_in_group(Overlay.GROUP):
			window.close()
		if app._desk_open():
			app._close_open_desk()
		app._paused = false
		var before := int(app.snapshot.get("date", {}).get("month", 0))
		var t0 := Time.get_ticks_usec()
		app._clock_elapsed = 999.0
		app._process(0.0)
		await h.frames(1)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		if int(app.snapshot.get("date", {}).get("month", 0)) != before:
			close = maxf(close, ms)
		else:
			worst = maxf(worst, ms)
	app._paused = true
	print("%-28s | ordinary day worst %7.1f ms | month close worst %7.1f ms" % ["%d days" % days, worst, close])


func _time_menu(h) -> void:
	change_scene_to_file("res://scenes/menu.tscn")
	await h.frames(30)
	var menu: Node = current_scene
	await _time("menu to campaign", func() -> void: menu._begin_campaign("normal", "none"), 4_000_000)
