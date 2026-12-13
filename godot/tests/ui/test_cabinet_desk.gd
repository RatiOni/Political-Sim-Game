extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _texts(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree():
			out += (label as Label).text + "\n"
	return out


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_cabinet_desk")
	var app: Node = await h.fresh()
	var game: Node = root.get_node("NativeGame")
	game.next_month(game._state)
	game._state.player.political_capital = 60.0
	app.apply_snapshot(game.snapshot())

	# Reached from the legislation desk, and with K.
	app._open_legislation()
	await h.frames(2)
	var open_button: Button = app.find_child("CabinetButton", true, false)
	t.truth(open_button != null and open_button.is_visible_in_tree(), "the legislation desk offers the cabinet")
	open_button.pressed.emit()
	await h.frames(3)
	var desk: Control = app.find_child("CabinetPanel", true, false)
	t.truth(desk != null and desk.is_visible_in_tree(), "it opens the cabinet desk")
	t.equal(app._open_desk_name(), "cabinet", "as a desk of its own")

	var portfolios: Array = game.snapshot()["cabinet"]["portfolios"]
	var rows: Array = desk.find_child("PortfolioRows", true, false).get_children()
	t.equal(rows.size(), portfolios.size(), "one row per portfolio")
	var first: Dictionary = portfolios[0]
	var text := _texts(desk)
	if first["incumbent"] is Dictionary:
		t.truth(text.contains(String(first["incumbent"]["name"])), "rows name the incumbent")

	# Each ministry shows its load as a bar and a figure.
	var first_row: Node = rows[0]
	t.truth(first_row.find_child("LoadBar", true, false) != null, "each portfolio shows its ministry's load")
	t.truth(String((first_row.find_child("LoadFigure", true, false) as Label).text).ends_with("%"), "as a figure too")

	# Draw a shortlist for the selected portfolio, then appoint from it.
	var draw: Button = desk.find_child("DrawShortlistButton", true, false)
	t.truth(draw != null and not draw.disabled, "a shortlist can be drawn (%s)" % String(first.get("issue_reason", "")))
	var capital_before: float = game._state.player.political_capital
	draw.pressed.emit()
	await h.frames(3)
	# Three currencies: cabinet moves are gated by the ministry's capacity, not paid in PC.
	t.truth(game._state.player.political_capital >= capital_before, "drawing it no longer costs political capital")
	var cards: Array = desk.find_child("Candidates", true, false).get_children()
	t.equal(cards.size(), 3, "three candidates are offered")
	var appoint: Button = cards[0].find_child("AppointButton", true, false)
	var chosen: String = String(appoint.get_meta("candidate_id"))
	appoint.pressed.emit()
	await h.frames(3)
	var after: Dictionary = game.snapshot()["cabinet"]["portfolios"][0]
	t.equal(String(after["incumbent"]["id"]), chosen, "appointing installs the candidate")
	t.truth(desk.find_child("DrawShortlistButton", true, false).disabled, "and the post cannot be reshuffled again at once")
	t.truth(String((desk.find_child("CabinetStatus", true, false) as Label).text) != "", "the reason is shown")

	# With a shortlist open, the desk still fits 1280x720.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	draw = desk.find_child("DrawShortlistButton", true, false)
	t.truth(app.size.y <= 721.0, "the desk fits 1280x720 (%.0f)" % app.size.y)

	# Close and key.
	app._go_to_desk("cabinet")
	await h.frames(2)
	t.equal(app._open_desk_name(), "", "its own destination closes it")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	key.pressed = true
	app._unhandled_key_input(key)
	await h.frames(2)
	t.equal(app._open_desk_name(), "cabinet", "K opens it")
	h.finish()
	quit(t.finish())
