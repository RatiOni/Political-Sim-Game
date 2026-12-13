extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_reading_settings")
	var app: Node = await h.fresh()
	var settings: Node = root.get_node("Settings")
	var game: Node = root.get_node("NativeGame")

	# Options offers the new rows.
	var options := OptionsPanel.open(app)
	await h.frames(2)
	for name in ["TextSize", "PauseOnSituation", "PauseOnMonth", "PaperEachMonth"]:
		t.truth(options.find_child(name, true, false) != null, "options offers %s" % name)
	options.close()
	await h.frames(2)

	# Reading text: prose grows, controls do not.
	var report: Label = app.find_child("ReportText", true, false)
	var base := report.get_theme_font_size("font_size")
	var button_size: Vector2 = (app.find_child("BudgetButton", true, false) as Control).size
	settings.set_value("display/text_size", 1.3)
	await h.frames(2)
	t.truth(report.get_theme_font_size("font_size") > base, "the monthly report's text grows (%d -> %d)" % [base, report.get_theme_font_size("font_size")])
	t.equal((app.find_child("BudgetButton", true, false) as Control).size, button_size, "header controls keep their size")
	var codex := Codex.open(app, app._codex_sections())
	await h.frames(2)
	t.truth((codex.find_child("EntryBody", true, false) as Label).get_theme_font_size("font_size") > base, "a screen opened later reads large too")
	codex.close()
	settings.set_value("display/text_size", 1.0)
	await h.frames(2)
	t.equal(report.get_theme_font_size("font_size"), base, "and returns to normal")

	# Month end: paused when asked, and the paper opens when asked.
	settings.set_value("gameplay/pause_on_month", true)
	app._paused = false
	game.next_month(game._state)
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	t.truth(app._paused, "the clock stops at the month's end when asked to")
	settings.set_value("gameplay/pause_on_month", false)
	settings.set_value("gameplay/paper_each_month", true)
	game.next_month(game._state)
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	var open: Array = get_nodes_in_group(Overlay.GROUP)
	t.truth(open.size() == 1 and open[0] is FrontPage, "the paper opens each month when asked to")
	open[0].close()
	await h.frames(2)
	settings.set_value("gameplay/paper_each_month", false)

	# A new situation pauses only if asked to (the default).
	settings.set_value("gameplay/pause_on_situation", false)
	app._paused = false
	var s := Situation.new()
	s.event_id = "bank_run"
	s.arrived_turn = game._state.turn
	s.deadline_day_index = game._state.day_index + 2 * 30
	game._state.pending_situations.append(s)
	app.apply_snapshot(game.snapshot())
	t.truth(not app._paused, "a situation does not stop the clock when told not to")
	settings.set_value("gameplay/pause_on_situation", true)
	h.finish()
	quit(t.finish())
