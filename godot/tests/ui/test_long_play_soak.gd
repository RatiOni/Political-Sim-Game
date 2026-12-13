extends SceneTree

## Long play, headless: 24 months at full speed with every desk and screen
## opened along the way. The report was that the UI "stutters and
## bugs out after long play"; this is the regression gate for that, and for
## splitting app.gd. It fails on a script error, a slow frame, nodes that
## pile up, or a dashboard that changes size.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

const MONTHS := 24
const SLOW_FRAME_MS := 250.0
## Nodes may vary as rows come and go; a steady climb is a leak.
const NODE_GROWTH_LIMIT := 1.25
const DESKS := ["budget", "legislation", "diplomacy", "records", "cabinet"]


func _initialize() -> void:
	_run.call_deferred()


func _sizes(app: Node) -> Dictionary:
	var out := {}
	for name in ["Header", "NationalPanel", "MapPanel", "RegionBrief", "NeedsPanel", "TouchesPanel", "MonthlyReport"]:
		var c: Control = app.find_child(name, true, false)
		if c != null and c.is_visible_in_tree():
			out[name] = c.size
	return out


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_long_play_soak")
	var app: Node = await h.fresh()
	var game: Node = root.get_node("NativeGame")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	var baseline_sizes := _sizes(app)
	var baseline_nodes := 0
	var slowest := 0.0
	var errors_before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var month := 0
	var day := 0
	while month < MONTHS:
		var started := Time.get_ticks_usec()
		var result: Dictionary = game.advance_day()
		if result.has("snapshot"):
			app.apply_snapshot(result["snapshot"])
		await process_frame
		var ms := (Time.get_ticks_usec() - started) / 1000.0
		day += 1
		if result.get("month_rolled", false):
			month += 1
			# Answer anything waiting so the campaign keeps moving, as a player would.
			for overlay in get_nodes_in_group(Overlay.GROUP):
				overlay.close()
			# Visit a desk each month, and the overlays now and then.
			await app._go_to_desk(DESKS[month % DESKS.size()])
			await h.frames(2)
			await app._go_to_desk(DESKS[month % DESKS.size()])
			await h.frames(1)
			if month % 6 == 0:
				app._open_codex()
				await h.frames(2)
				for overlay in get_nodes_in_group(Overlay.GROUP):
					overlay.close()
				await h.frames(1)
			# Desks build their rows on first open; count once every desk has been seen.
			if month == DESKS.size() + 1:
				baseline_nodes = app.get_tree().get_node_count()
			var sizes := _sizes(app)
			for name in baseline_sizes:
				if sizes.has(name) and not sizes[name].is_equal_approx(baseline_sizes[name]):
					t.truth(false, "%s changed size in month %d (%s -> %s)" % [name, month, baseline_sizes[name], sizes[name]])
					baseline_sizes[name] = sizes[name]
		else:
			slowest = maxf(slowest, ms)
	var nodes := app.get_tree().get_node_count()
	t.truth(month == MONTHS, "the campaign ran %d months" % month)
	t.truth(slowest < SLOW_FRAME_MS, "no ordinary day took more than %.0f ms (slowest %.1f ms)" % [SLOW_FRAME_MS, slowest])
	t.truth(nodes <= baseline_nodes * NODE_GROWTH_LIMIT, "nodes stay level over two years (%d -> %d)" % [baseline_nodes, nodes])
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - errors_before
	t.truth(orphans < 200, "no pile of orphaned nodes (%d)" % orphans)
	t.truth(app.get_combined_minimum_size().x <= 1280.0, "the window never had to grow (%.0f)" % app.get_combined_minimum_size().x)
	h.finish()
	quit(t.finish())
