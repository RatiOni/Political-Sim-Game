extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_desk_layout")
	var app: Node = await h.fresh()
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	# A frame between resizing and opening a desk, as any real player has:
	# both in one frame, with the region brief hidden, never finishes the
	# engine's layout pass (follow-up logged on the board).
	await h.frames(2)
	await app._go_to_desk("budget")
	await h.frames(8)
	var scroll: Control = app.find_child("EnvelopeScroll", true, false)
	var view: Rect2 = scroll.get_global_rect()
	var rows := app.find_child("BudgetRows", true, false).get_children()
	t.equal(rows.size(), 12, "the budget has twelve lines")
	t.truth(app.find_child("SpendingChart", true, false).is_visible_in_tree(), "at 1920 the spending chart shows above the lines")
	var close: Button = app.find_child("BudgetPanel", true, false).find_child("CloseBudgetButton", true, false)
	var font := close.get_theme_font("font", "Label")
	var label_w := font.get_string_size(ButtonSkin.label_text(close), HORIZONTAL_ALIGNMENT_LEFT, -1, close.get_theme_font_size("font_size", "Label")).x
	t.truth(label_w <= ButtonSkin._avail(close), "the close button says its whole label (%s)" % ButtonSkin.label_text(close))
	for row in rows:
		var r: Rect2 = (row as Control).get_global_rect()
		t.truth(r.end.y <= view.end.y + 1.0, "%s is on screen without scrolling (%.0f > %.0f)" % [row.name, r.end.y, view.end.y])
	var room: Control = app.find_child("BudgetPanel", true, false).find_child("Room", true, false)
	var column: Control = room.get_parent().get_child(0)
	var share := column.size.x / (column.size.x + room.size.x)
	t.truth(share >= 0.58 and share <= 0.66, "the desk gives its controls three fifths, its room the rest (controls %.0f%%)" % (share * 100.0))

	# At 1280x720 the desk fits the window and shows several lines.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(8)
	var header: Control = app.find_child("OfficeLabel", true, false)
	t.truth(header.get_global_rect().position.y >= 0.0, "the header is not pushed off the top (%.0f)" % header.get_global_rect().position.y)
	view = scroll.get_global_rect()
	var shown := 0
	for row in rows:
		if (row as Control).get_global_rect().end.y <= view.end.y + 1.0:
			shown += 1
	t.truth(shown >= 3, "at least three lines show without scrolling (%d)" % shown)
	t.truth(app.get_global_rect().end.y <= 720.0 + 1.0 and app.size.y <= 721.0, "the dashboard fits the window (%.0f)" % app.size.y)
	h.finish()
	quit(t.finish())
