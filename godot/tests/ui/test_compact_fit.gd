extends SceneTree

## At 1280x720 nothing overflows the window (which would scroll the header
## away), and opening a desk never resizes the dashboard around it.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _fits(t, app: Node, what: String) -> void:
	t.truth(app.get_combined_minimum_size().y <= 720.0, "%s fits 720 high (%.0f)" % [what, app.get_combined_minimum_size().y])


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_compact_fit")
	var app: Node = await h.fresh()
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	_fits(t, app, "the dashboard")
	var report: Control = app.find_child("MonthlyReport", true, false)
	var report_h := report.custom_minimum_size.y

	# The guide card docks in the report's band; the report's text reflows beside it.
	var report_rect := report.get_global_rect()
	var card: GuideCard = app._guide.card
	card.show_step("1 Mar 1993", "Shall I walk you through the first year? I ran the handover; I know where the floorboards are loose.", null, true)
	await h.frames(3)
	var panel: Control = card.find_child("GuideCardPanel", true, false)
	var card_rect := panel.get_global_rect()
	t.truth(card.is_docked() and absf(card_rect.end.x - report_rect.end.x) <= 8.0 and absf(card_rect.end.y - report_rect.end.y) <= 8.0, "at 720 the card docks in the report's band (%s in %s)" % [card_rect, report_rect])
	var text: Control = report.find_child("Scroll", true, false)
	t.truth(not text.get_global_rect().intersects(card_rect), "the report's text sits beside the card, not under it (%s vs %s)" % [text.get_global_rect(), card_rect])
	t.equal(report.get_global_rect(), report_rect, "and the report keeps its size")
	t.truth(app.get_combined_minimum_size().y <= 720.0, "the dashboard still fits")
	card.hide_card()
	await h.frames(2)
	t.truth(not report.find_child("GuideDock", true, false).visible, "with the card gone the report takes its full width back")

	app._select_region("vetrenka")
	await h.frames(2)
	var standing: Label = app.find_child("RegionId", true, false)
	var standing_h := standing.size.y
	t.truth(standing.get_line_count() <= standing.max_lines_visible, "a long region standing wraps whole instead of eliding (%s)" % standing.text)
	app._select_region("kostrel")
	await h.frames(2)
	t.equal(standing.size.y, standing_h, "and holds its height for a short one")
	app._select_region("vetrenka")
	app._open_region_panel()
	await h.frames(3)
	_fits(t, app, "the region dossier")
	t.equal(report.custom_minimum_size.y, report_h, "the dossier leaves the monthly report its size")
	app._close_region_panel()
	await h.frames(2)

	app._open_legislation()
	await h.frames(3)
	app._set_legislation_status("A very long message about a motion that would once have wrapped onto four lines and pushed the whole desk down past the bottom of the window.")
	await h.frames(2)
	_fits(t, app, "the legislation desk with a long status")
	var status: Label = app.find_child("LegislationStatus", true, false)
	t.truth(status.get_line_count() <= 1 or status.clip_text, "the status keeps to one line")
	t.equal(report.custom_minimum_size.y, report_h, "a desk leaves the monthly report its size")

	app._close_legislation()
	app._open_budget()
	await h.frames(4)
	_fits(t, app, "the budget desk")
	var budget_tabs: TabContainer = app.find_child("BudgetTabs", true, false)
	budget_tabs.current_tab = 2
	await process_frame
	_fits(t, app, "the budget desk on OVER TIME")
	budget_tabs.current_tab = 0
	await process_frame
	var scroll: Control = app.find_child("EnvelopeScroll", true, false)
	var rows: Container = app.find_child("BudgetRows", true, false)
	var row_h: float = rows.get_child(0).size.y + 2.0
	t.truth(scroll.size.y >= 3.0 * row_h, "at 720 the budget shows at least three lines (%.0f px, %.0f a row)" % [scroll.size.y, row_h])
	var summary: Label = app.find_child("BudgetSummary", true, false)
	t.truth(summary.autowrap_mode == TextServer.AUTOWRAP_OFF and summary.clip_text, "at 720 the summary keeps to one line")
	app._close_budget()

	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(2)
	t.equal(report.custom_minimum_size.y, 196.0, "wide, the report keeps its full height")
	app._open_budget()
	await h.frames(3)
	var spend: Label = app.find_child("SpendFigure", true, false)
	t.truth(spend.text.begins_with("SPENDING") and spend.text.contains(","), "the desk's figures are this year's, grouped like the left column (%s)" % spend.text)
	h.finish()
	quit(t.finish())
