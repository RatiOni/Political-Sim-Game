extends SceneTree

## At 1920x1080 text and frames once did not fit. The
## header, the THIS MONTH costs, the budget's fiscal figures, the diplomacy
## orientation lines and the guide card each fit at full width.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _fits(label: Label) -> bool:
	var font := label.get_theme_font("font")
	var need := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	return need <= label.size.x + 0.5


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_wide_fit")
	var app: Node = await h.fresh()
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(4)

	var header: Control = app.find_child("Header", true, false)
	t.truth(header.get_combined_minimum_size().x <= header.size.x, "the header fits its row at 1920 (%.0f of %.0f)" % [header.get_combined_minimum_size().x, header.size.x])
	t.truth((app as Control).get_combined_minimum_size().x <= 1920.0, "and the screen is no wider than the window")
	var next: Button = app.find_child("NextButton", true, false)
	t.equal(next.custom_minimum_size.x, app.NEXT_WIDTH_WIDE, "wide, Next has room for its date")

	var bar: Control = app.find_child("MapModeBar", true, false)
	t.truth(bar.get_combined_minimum_size().x <= bar.get_parent().size.x, "the map's mode buttons fit their row at 1920")
	var first := String(bar.get_child(0).name)
	if MapModes.MODES.has("physical"):
		t.equal(first, "Mode_physical", "TERRAIN leads the mode buttons")
		t.equal((bar.get_child(0) as Button).text, "TERRAIN", "and is labelled TERRAIN")
	else:
		t.equal(first, "Mode_pressure", "without the terrain mode, PRESSURE leads")

	var costs: Array = app.find_child("ThisMonthPanel", true, false).find_children("Cost", "Label", true, false)
	var shown := 0
	for cost in costs:
		if (cost as Label).text != "":
			shown += 1
			t.truth(_fits(cost), "a move's cost is shown whole (%s)" % (cost as Label).text)
	t.truth(shown > 0, "the opening month offers moves with costs")

	await app._go_to_desk("budget")
	await h.frames(3)
	for figure in ["RevenueFigure", "SpendFigure", "FreeFigure"]:
		var label: Label = app.find_child(figure, true, false)
		t.truth(label.is_visible_in_tree() and _fits(label), "%s reads whole at 1920 (%s)" % [figure, label.text])
	var chart: Control = app.find_child("ChartTypeChoice", true, false)
	t.equal(String(chart.get_parent().name), "Header", "the chart choice sits in the desk's title row")

	await app._go_to_desk("diplomacy")
	await h.frames(3)
	var powers: GridContainer = app.find_child("OrientationPowers", true, false)
	t.truth(powers.get_child_count() > powers.columns * 2, "orientation lists the powers")
	var cell_lines := powers.get_children().filter(func(c: Node) -> bool: return c is Label).map(func(c: Label) -> int: return c.get_line_count())
	t.truth(cell_lines.all(func(n: int) -> bool: return n == 1), "each power takes one line (%s)" % str(cell_lines))

	await app._go_to_desk("map")
	await h.frames(3)
	var card: CanvasLayer = app._guide.card
	t.truth(card.is_docked(), "the guide card docks in the report band at 1920 too")
	var report: Control = app.find_child("MonthlyReport", true, false)
	var panel: Control = card._panel
	if panel.is_visible_in_tree():
		t.truth(panel.get_global_rect().end.x <= report.get_global_rect().end.x + 0.5, "and stays inside the report's frame")
		var front: Control = app._front_page_button
		t.truth(not panel.get_global_rect().intersects(front.get_global_rect()), "without covering the front-page button")

	app._select_region("vetrenka")
	app._open_region_panel()
	await h.frames(3)
	t.truth((app as Control).get_combined_minimum_size().y <= 1080.0, "the region dossier fits 1080 high (%.0f)" % (app as Control).get_combined_minimum_size().y)

	# At 1280x720 Next keeps its narrow width.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	t.equal(next.custom_minimum_size.x, app.NEXT_WIDTH, "compact, Next keeps its narrow width")
	t.truth((app as Control).get_combined_minimum_size().x <= 1280.0, "and the screen fits 1280")

	h.finish()
	quit(t.finish())
