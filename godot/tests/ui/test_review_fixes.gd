extends SceneTree

## Readability defects from the UI review of 8294f68, each at 1280x720 and
## 1920x1080: the clock's date, the newspaper at 720, This Month's two-line
## choices, whole budget names and lock labels, Options inside the window, and
## a toggle that never shows its box alone.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const LONG := "Go to Anera before it spreads into the other mining towns"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	# A toggle too narrow for its words keeps a few of them, never the box alone.
	var narrow := CellToggle.new()
	narrow.text = "Stop the clock for every situation"
	narrow.custom_minimum_size = Vector2(140, 28)
	root.add_child(narrow)
	await process_frame
	var font := narrow.get_theme_font("font", "Label")
	var px := narrow.get_theme_font_size("font_size", "Label")
	var drawn := narrow.fitted_text(font, px, narrow.size.x - 16.0)
	t.truth(drawn.begins_with("[ ] STOP") and drawn.ends_with("…"), "a narrow toggle keeps its first words (%s)" % drawn)
	t.equal(narrow.tooltip_text, narrow.text, "and its whole label is on hover")
	narrow.queue_free()

	var h = AppHarness.new(self, "test_review_fixes")
	var app: Node = await h.fresh("government")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var tag := "%d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(3)
		var compact: bool = app._is_compact()

		var next: Button = app._next_button
		var date := String(app.snapshot.get("agenda", {}).get("next", {}).get("date_text", ""))
		t.truth(date != "" and next.text.ends_with(date) and not CellFit.elided(next), "%s: the clock names the date it runs to, whole (%s)" % [tag, next.text])

		var paper: Button = app._front_page_button
		t.truth(paper.is_visible_in_tree(), "%s: the newspaper can be reached" % tag)
		t.equal(paper.get_parent() == app._nav_row, compact, "%s: from the destinations at 720, the dispatch column when wide" % tag)

		app._this_month.show_items([{"id": "anera", "label": LONG, "currency": "pc", "cost": 6.0}])
		await h.frames(2)
		var title: Label = app._this_month._rows[0].find_child("Title", true, false)
		t.truth(title.autowrap_mode != TextServer.AUTOWRAP_OFF and title.get_visible_line_count() >= 2, "%s: a long choice reads on two lines (%d)" % [tag, title.get_visible_line_count()])
		t.truth(app._this_month._rows[0].size.y >= 2.0 * title.get_line_height(), "%s: and its row is tall enough for both (%.0f)" % [tag, app._this_month._rows[0].size.y])

		await app._go_to_desk("budget")
		await h.frames(4)
		var budget: Node = app.find_child("BudgetPanel", true, false)
		var names: Array = budget.find_children("LineName", "Label", true, false)
		var locks: Array = budget.find_children("LockToggle_*", "Button", true, false)
		t.truth(names.size() >= 8 and locks.size() == names.size(), "%s: every budget line has a name and a lock" % tag)
		for label in names:
			t.truth(not CellFit.elided(label), "%s: budget line %s is named whole" % [tag, (label as Label).text])
		for lock in locks:
			t.truth(not CellFit.elided(lock), "%s: its lock says LOCK (%s)" % [tag, CellFit.full_text(lock)])
		await app._go_to_desk("budget")
		await h.frames(2)

		var options: OptionsPanel = OptionsPanel.open(app)
		await h.frames(4)
		var frame: Control = options.find_child("OverlayScroll", true, false)
		t.truth(frame.get_global_rect().size.y <= float(size.y) - Overlay.WINDOW_GAP + 1.0, "%s: Options stays inside the window (%.0f)" % [tag, frame.size.y])
		var pause_toggle: Button = options.find_child("PauseOnSituation", true, false)
		t.truth(not CellFit.elided(pause_toggle), "%s: every option is labelled (%s)" % [tag, CellFit.full_text(pause_toggle)])
		options.close()
		await h.frames(8)
	h.finish()
	quit(t.finish())
