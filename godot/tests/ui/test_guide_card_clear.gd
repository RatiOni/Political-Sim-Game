extends SceneTree

## The guide's welcome offer never covers the budget's vote buttons at 720,
## and an unanswered offer retires once its first month is over.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_guide_card_clear")
	h.guided = true
	var app: Node = await h.fresh()
	# At 1920 the offer docks in the report band; the report's first lines read whole beside it.
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(6)
	t.truth(app._guide.card.is_showing() and app._guide.card.is_docked(), "wide, the offer docks in the report band")
	t.truth(app.get_combined_minimum_size().x <= 1920.0, "and the dashboard still fits 1920 (%.0f)" % app.get_combined_minimum_size().x)
	var report_lead: Node = app.find_child("MonthlyReport", true, false).find_child("Lead")
	for row_name in ["Changed", "Because"]:
		var value: Label = report_lead.find_child(row_name).find_child("Value")
		var need := value.get_theme_font("font").get_string_size(value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, value.get_theme_font_size("font_size")).x
		t.truth(value.text.length() > 10 and need <= value.size.x + 1.0, "the report's %s line reads whole beside the offer ('%s', %.0f of %.0f px)" % [row_name, value.text, need, value.size.x])
	for button_name in ["FrontPageButton", "FindButton", "CodexButton"]:
		var beside: Button = app.find_child(button_name, true, false)
		t.truth(beside.is_visible_in_tree() and not CellFit.elided(beside), "%s shows whole there too" % button_name)
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	t.equal(app._guide.mode(), "offered", "a new campaign offers the guide")
	await app._go_to_desk("budget")
	await h.frames(4)
	var bar: Control = app.find_child("BudgetPanel", true, false).find_child("ActionBar", true, false)
	var panel: Control = app._guide.card._panel
	t.truth(app._guide.card.is_showing(), "the offer is up over the budget")
	t.truth(not panel.get_global_rect().intersects(bar.get_global_rect()),
		"at 720 it leaves Table, Call vote and Withdraw clear (card %s, bar %s)" % [panel.get_global_rect(), bar.get_global_rect()])
	var band: Control = app.find_child("WireBand", true, false)
	t.truth(band == null or not band.is_visible_in_tree() or not panel.get_global_rect().intersects(band.get_global_rect()), "nor the world ticker")
	var snap: Dictionary = app._game.snapshot()
	app._guide.on_snapshot(snap)
	t.equal(app._guide.mode(), "offered", "within its first month the offer stays")
	var later: Dictionary = snap.duplicate(true)
	later["date"]["month"] = int(snap["date"]["month"]) + 1
	app._guide.on_snapshot(later)
	t.equal(app._guide.mode(), "off", "a month on, an unanswered offer retires")
	await h.frames(2)
	t.truth(not app._guide.card.is_showing(), "and its card goes")
	h.finish()
	quit(t.finish())
