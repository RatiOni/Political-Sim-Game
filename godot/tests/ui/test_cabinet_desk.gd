extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _press(h, keycode: Key, shift := false) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.shift_pressed = shift
		key.pressed = pressed
		root.push_input(key)
	await h.frames(1)


func _texts(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree():
			out += (label as Label).text + "\n"
	return out


## The selected minister's file: a big portrait of that minister, the figures
## as rows, and nothing cut or past the desk's edge, for every post.
func _file(t, h, app: Node, desk: CabinetDesk, tag: String, wide: bool) -> void:
	var portfolios: Array = app.snapshot["cabinet"]["portfolios"]
	var list: Control = desk.find_child("List", true, false)
	var file: Control = desk.find_child("File", true, false)
	var pictures: Array = []
	for row in portfolios:
		desk.select(String(row["portfolio"]))
		await h.frames(3)
		var who: Dictionary = row["incumbent"]
		var post := "%s %s" % [tag, row["portfolio"]]
		var incumbent: Control = desk.find_child("Incumbent", true, false)
		var face: DossierPortrait = incumbent.find_child("Face", true, false)
		var line: Control = desk.find_child("Row_%s" % row["portfolio"], true, false).get_parent()
		t.truth(face.picture() != null and face.picture() == (line.find_child("Face", false, false) as DossierPortrait).picture(), "%s: the portrait is the selected minister's, as in the row" % post)
		t.truth(face.size.x > (line.find_child("Face", false, false) as Control).size.x * 2.0, "%s: and much the bigger (%.0f)" % [post, face.size.x])
		pictures.append(face.picture())
		t.equal((incumbent.find_child("FileName", true, false) as Label).text, String(who["name"]), "%s: named" % post)
		t.truth(_texts(incumbent).contains(String(who["faction_name"])) and _texts(incumbent).contains(String(who["trait"])), "%s: with party and trait" % post)
		for pair in [["FileCompetence", "effective_competence"], ["FileLoyalty", "loyalty"], ["FileAmbition", "ambition"]]:
			var bar: StatBar = incumbent.find_child(pair[0], true, false)
			t.equal(bar.figure_text, CabinetDesk._figure(who[pair[1]]), "%s: %s" % [post, pair[0]])
			t.truth(bar.shows_gauge(), "%s: %s has room for its gauge" % [post, pair[0]])
		var draw: Button = desk.find_child("DrawShortlistButton", true, false)
		t.truth(not CellFit.elided(draw), "%s: the shortlist's cost reads whole (%s)" % [post, draw.text])
	t.truth(pictures[0] != pictures[1], "%s: another minister, another picture" % tag)
	if wide:
		t.truth(file.global_position.x >= list.get_global_rect().end.x, "%s: the file stands beside the list" % tag)
	else:
		t.truth(file.global_position.y >= list.get_global_rect().end.y, "%s: the file stands under the list" % tag)
	_inside(t, desk, tag)
	# The longest name a minister can have still reads whole in the list.
	var model: Dictionary = app.snapshot["cabinet"].duplicate(true)
	for row in model["portfolios"]:
		row["incumbent"]["name"] = "Katarina Lindqvist"
	desk.refresh(model, app.snapshot["factions"], not wide)
	await h.frames(3)
	t.truth(desk.find_children("Row_*", "Button", true, false).all(func(b: Button) -> bool: return not CellFit.elided(b)), "%s: the longest name reads whole" % tag)
	# A vacant post: no face, said in words, in the same room.
	var room: float = (desk.find_child("Incumbent", true, false) as Control).size.y
	model["portfolios"][0]["incumbent"] = null
	desk.refresh(model, app.snapshot["factions"], not wide)
	desk.select(String(portfolios[0]["portfolio"]))
	await h.frames(3)
	var empty: Control = desk.find_child("Incumbent", true, false)
	t.truth(not empty.find_child("Face", true, false) is DossierPortrait and _texts(empty).contains("has no minister"), "%s: a vacant post says so" % tag)
	t.truth(absf(empty.size.y - room) <= 4.0, "%s: and keeps its room (%.0f, %.0f)" % [tag, empty.size.y, room])
	app._refresh_cabinet()
	await h.frames(3)


func _inside(t, desk: Control, tag: String) -> void:
	var edge := desk.get_global_rect()
	for c: Control in desk.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and (c is Label or c is BaseButton or c is StatBar or c is DossierPortrait):
			var r := c.get_global_rect()
			t.truth(r.position.x >= edge.position.x and r.end.x <= edge.end.x, "%s: %s is inside the desk's sides (%s in %s)" % [tag, c.name, r, edge])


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
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = size
		app._resize_layout()
		await h.frames(4)
		await _file(t, h, app, desk, "%d" % size.y, size.y == 1080)
	desk.select(String(first["portfolio"]))
	await h.frames(2)
	rows = desk.find_child("PortfolioRows", true, false).get_children()
	var text := _texts(desk)
	if first["incumbent"] is Dictionary:
		t.truth(text.contains(String(first["incumbent"]["name"])), "rows name the incumbent")

	# Each ministry shows its load as a bar and a figure.
	var first_row: Node = rows[0]
	t.truth(first_row.find_child("LoadBar", true, false) != null, "each portfolio shows its ministry's load")
	t.truth(String((first_row.find_child("LoadFigure", true, false) as Label).text).ends_with("%"), "as a figure too")

	# Draw a shortlist for the selected portfolio, then appoint from it. At 1280x720
	# the cards are more than the desk has room for, so it scrolls rather than
	# growing the window.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	var scroll: ScrollContainer = desk.find_child("CabinetScroll", true, false)
	var draw: Button = desk.find_child("DrawShortlistButton", true, false)
	t.truth(draw != null and not draw.disabled, "a shortlist can be drawn (%s)" % String(first.get("issue_reason", "")))
	t.truth(app.get_combined_minimum_size().y <= 720.0 and (scroll == null or (scroll.scroll_vertical == 0 and scroll.get_v_scroll_bar().max_value <= scroll.size.y)), "before a shortlist the desk fits 1280x720, unscrolled")
	var row_width: float = (desk.find_child("PortfolioRows", true, false) as Control).size.x
	var capital_before: float = game._state.player.political_capital
	draw.grab_focus()  # drawn by keyboard: the focus is on Draw as it disables itself
	draw.pressed.emit()
	await h.frames(5)
	# Three currencies: cabinet moves are gated by the ministry's capacity, not paid in PC.
	t.truth(game._state.player.political_capital >= capital_before, "drawing it no longer costs political capital")
	var cards: Array = desk.find_child("Candidates", true, false).get_children()
	t.equal(cards.size(), 3, "three candidates are offered")
	t.truth(app.get_combined_minimum_size().y <= 720.0, "with a shortlist drawn the window keeps its size (%.0f)" % app.get_combined_minimum_size().y)
	var view: Rect2 = scroll.get_global_rect() if scroll != null else Rect2(Vector2.ZERO, root.size)
	t.truth(cards.all(func(card: Node) -> bool: return view.encloses((card.find_child("AppointButton", true, false) as Button).get_global_rect())),
		"and every Appoint is in view")
	t.equal((desk.find_child("PortfolioRows", true, false) as Control).size.x, row_width, "and the rows keep their width")
	t.truth(scroll != null, "the desk scrolls below its title")
	if scroll == null:
		h.finish()
		quit(t.finish())
		return
	# Draw is now disabled with the focus on it: Tab goes on from there, not back to the top.
	t.truth(draw.disabled and draw.has_focus(), "sanity: Draw keeps the focus once disabled")
	var favour: OptionButton = desk.find_child("FavourChoice", true, false)
	var next_stop: Control = favour if not favour.disabled else cards[0].find_child("AppointButton", true, false)
	await _press(h, KEY_TAB)
	t.truth(root.gui_get_focus_owner() == next_stop, "Tab after a draw goes on to the next control (%s)" % root.gui_get_focus_owner())
	draw.grab_focus()
	await _press(h, KEY_TAB, true)
	var back: Control = root.gui_get_focus_owner()
	t.truth(back != null and draw.is_greater_than(back) and back.name != "CloseCabinetButton", "and Shift+Tab goes back to the one before it (%s)" % back)
	# The day's refresh must not move the player's place.
	scroll.scroll_vertical = 40
	var drawn_row := desk.find_child("PortfolioRows", true, false).get_child(0).get_instance_id()
	app.apply_snapshot(game.snapshot())
	await h.frames(5)
	t.truth(desk.find_child("PortfolioRows", true, false).get_child(0).get_instance_id() != drawn_row, "sanity: the refresh rebuilt the desk")
	t.equal(scroll.scroll_vertical, 40, "a refresh keeps the player's place")
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(4)
	t.truth(scroll.get_v_scroll_bar().max_value <= scroll.size.y, "at 1920x1080 it all shows without scrolling")
	_inside(t, desk, "1080, a shortlist")
	var tops: Array = desk.find_children("AppointButton", "Button", true, false).map(func(b: Control) -> float: return b.global_position.y)
	t.truth(tops.size() == 3 and tops.max() == tops.min(), "the three cards' buttons are level (%s)" % [tops])
	t.truth(not (desk.find_child("LoyaltyReasons", true, false) as Control).visible, "the shortlist takes the reasons' place")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	var appoint: Button = desk.find_child("Candidates", true, false).get_children()[0].find_child("AppointButton", true, false)
	var chosen: String = String(appoint.get_meta("candidate_id"))
	appoint.pressed.emit()
	await h.frames(3)
	var after: Dictionary = game.snapshot()["cabinet"]["portfolios"][0]
	t.equal(String(after["incumbent"]["id"]), chosen, "appointing installs the candidate")
	t.truth(desk.find_child("DrawShortlistButton", true, false).disabled, "and the post cannot be reshuffled again at once")
	t.truth(String((desk.find_child("CabinetStatus", true, false) as Label).text) != "", "the reason is shown")

	t.truth(app.get_combined_minimum_size().y <= 720.0 and scroll.get_v_scroll_bar().max_value <= scroll.size.y, "after appointing the desk still fits 1280x720")
	t.truth(not (desk.find_child("LoyaltyReasons", true, false) as Control).visible, "with no room for the loyalty reasons")
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(4)
	t.truth((desk.find_child("LoyaltyReasons", true, false) as Control).visible, "which show at 1920x1080 once the shortlist is gone")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)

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
