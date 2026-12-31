extends SceneTree

## The Budget desk's LEDGER tab (Awaiting 10a) at the two window sizes: filled from the engine's
## own figures, hidden when the economy carries none, redrawn when one changes, hidden again when
## they go, and never a pixel of change to the desk's size.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const Fixture = preload("res://tests/native/ledger_fixture.gd")

const LEDGER_TAB := 4
const SECTIONS := ["sectors", "debt", "workforce", "underlying", "delivery", "ministries"]


func _initialize() -> void:
	_run.call_deferred()


func _snapshot_with(app: Node, economy: Dictionary) -> Dictionary:
	var snap: Dictionary = app.snapshot.duplicate(true)
	snap["economy"] = economy
	return snap


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_ledger_tab")
	var app: Node = await h.fresh()
	# The figures as the engine writes them, kept before any fixture replaces them.
	var real: Dictionary = (app.snapshot["economy"] as Dictionary).duplicate(true)
	t.truth(not (real.get("figures", {}) as Dictionary).is_empty(), "the real economy carries the figures")
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		await _check(t, h, app, real, "%dx%d" % [size.x, size.y])
	h.finish()
	quit(t.finish())


func _check(t, h, app: Node, real: Dictionary, where: String) -> void:
	await app._go_to_desk("budget")
	await h.frames(4)
	var tabs: TabContainer = app.find_child("BudgetTabs", true, false)
	var desk: Control = app.find_child("BudgetPanel", true, false)
	t.equal(tabs.get_tab_title(LEDGER_TAB), "Ledger", "the fifth tab is the ledger " + where)

	# The room the tabs give their pages with no ledger among them: the ledger must fit it.
	# (Its own scroll has no sideways mode, so it would widen with its content instead.)
	var plain: Dictionary = Fixture.economy()
	plain.erase("figures")
	app.apply_snapshot(_snapshot_with(app, plain))
	await h.frames(3)
	var page := tabs.get_theme_stylebox("panel")
	var room: float = tabs.size.x - page.get_margin(SIDE_LEFT) - page.get_margin(SIDE_RIGHT)

	# The engine's own figures fill the tab: every section, a row per sector, its numbers.
	app.apply_snapshot(_snapshot_with(app, real))
	await h.frames(3)
	tabs.current_tab = LEDGER_TAB
	await h.frames(3)
	var real_body: VBoxContainer = app.find_child("LedgerBody", true, false)
	t.truth(not tabs.is_tab_hidden(LEDGER_TAB), "the engine's figures show the tab " + where)
	for id in SECTIONS:
		t.truth(real_body.find_child("LedgerGrid_%s" % id, false, false) != null, "the engine's %s section is drawn %s" % [id, where])
	var sector_count: int = (real["figures"]["sectors"] as Array).size()
	t.equal(real_body.find_child("LedgerGrid_sectors", false, false).get_child_count(), 5 * (1 + sector_count), "a row for each of the engine's sectors " + where)
	t.equal((real_body.find_child("LedgerGrid_debt", false, false).find_child("Cell_3_1", false, false) as Label).text,
		"%s M" % app._money(real["figures"]["debt"]["service"]), "the interest bill is the engine's " + where)
	t.truth(real_body.get_combined_minimum_size().x <= room, "the engine's figures fit the tab (%.0f of %.0f) %s" % [real_body.get_combined_minimum_size().x, room, where])
	tabs.current_tab = 0

	# An economy with no ledger (a save from before it, no economy): the tab is not there.
	app.apply_snapshot(_snapshot_with(app, plain))
	await h.frames(3)
	t.truth(tabs.is_tab_hidden(LEDGER_TAB), "an economy without a ledger has no ledger tab " + where)
	var desk_size := desk.size

	# A ledger arrives: the tab shows, filled, and the desk keeps its size.
	app.apply_snapshot(_snapshot_with(app, Fixture.economy()))
	await h.frames(3)
	t.truth(not tabs.is_tab_hidden(LEDGER_TAB), "a ledger shows the tab " + where)
	tabs.current_tab = LEDGER_TAB
	await h.frames(3)
	t.equal(desk.size, desk_size, "the desk keeps its size on the ledger tab " + where)
	t.truth(app.get_combined_minimum_size().y <= float(root.size.y) and app.get_combined_minimum_size().x <= float(root.size.x),
		"the window still fits (%s of %s) %s" % [app.get_combined_minimum_size(), root.size, where])
	var body: VBoxContainer = app.find_child("LedgerBody", true, false)
	for id in SECTIONS:
		t.truth(body.find_child("LedgerGrid_%s" % id, false, false) != null, "the %s section is drawn %s" % [id, where])
	var sectors: GridContainer = body.find_child("LedgerGrid_sectors", false, false)
	t.equal(sectors.get_child_count(), 5 * (1 + 5), "sectors: a heading row and five sectors, five columns " + where)
	var industry: Label = sectors.find_child("Cell_0_1", false, false)
	t.equal(industry.text, "32.0%", "a sector's share is its own figure " + where)
	t.truth(industry.tooltip_text.contains("growing 1.8% a year"), "and its hover is the sector's " + where)
	t.truth(sectors.find_child("Cell_0_4", false, false).tooltip_text == industry.tooltip_text, "every cell of a row has the row's hover " + where)
	for text_cell: String in ["Cell_0_0", "Cell_0_4"]:
		var label: Label = sectors.find_child(text_cell, false, false)
		t.truth(label.clip_text and label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS, "%s clips to an ellipsis, so a long name cannot widen the row %s" % [text_cell, where])
	var debt: GridContainer = body.find_child("LedgerGrid_debt", false, false)
	t.equal(debt.get_child_count(), 4 * 2, "debt: four rows of a label and a value " + where)
	t.equal((debt.find_child("Cell_0_1", false, false) as Label).text, "%s M · 64%% of output" % app._money(8200.0), "the debt uses the desk's own money format " + where)
	t.truth(body.get_combined_minimum_size().x <= room, "the ledger fits the tab's width without a sideways scroll (%.0f of %.0f) %s" % [body.get_combined_minimum_size().x, room, where])
	var long_named: Dictionary = Fixture.economy()
	long_named["figures"]["sectors"][0]["name"] = "Shipbuilding and the heavy industry of the northern coast ".repeat(3)
	app.apply_snapshot(_snapshot_with(app, long_named))
	await h.frames(2)
	t.truth(body.get_combined_minimum_size().x <= room, "a long name is clipped, not widening the tab (%.0f of %.0f) %s" % [body.get_combined_minimum_size().x, room, where])
	t.equal(desk.size, desk_size, "nor the desk " + where)

	# A figure changes: the next snapshot redraws the cell.
	var moved: Dictionary = Fixture.economy()
	moved["figures"]["debt"]["service"] = 999.0
	app.apply_snapshot(_snapshot_with(app, moved))
	await h.frames(2)
	t.equal((body.find_child("LedgerGrid_debt", false, false).find_child("Cell_3_1", false, false) as Label).text, "%s M" % app._money(999.0), "a new interest bill is drawn " + where)
	t.equal(desk.size, desk_size, "and the desk still keeps its size " + where)

	# The ledger goes again: the tab hides and the desk lands on the first tab.
	app.apply_snapshot(_snapshot_with(app, plain))
	await h.frames(3)
	t.truth(tabs.is_tab_hidden(LEDGER_TAB), "no ledger hides the tab again " + where)
	t.equal(tabs.current_tab, 0, "and leaves the player on the first tab, not on a hidden one " + where)
	t.equal(body.get_child_count(), 0, "with nothing left drawn " + where)
	app._close_budget()
	await h.frames(2)
