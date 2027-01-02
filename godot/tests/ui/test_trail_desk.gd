extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_trail_desk")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	game._state.player.political_capital = 120.0
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await _at_size(t, h, app, game, size)
	quit(t.finish())


func _at_size(t, h, app: Node, game: Node, size: Vector2i) -> void:
	var tag := "%dx%d" % [size.x, size.y]
	root.size = size
	app._resize_layout()
	await h.frames(3)
	app._open_records()
	await h.frames(3)
	# Measured with the desk open: the map and a desk have different minimums, so
	# opening any desk changes it. What must not change it is the commitments.
	var dashboard_min: Vector2 = app.get_combined_minimum_size()
	var panel: Control = app.find_child("RecordsPanel", true, false)
	var list: Control = app.find_child("TrailList", true, false)
	t.truth(list != null and list.is_visible_in_tree(), "%s: the Record desk shows a commitments list" % tag)
	t.equal(list.find_children("TrailRow*", "PanelContainer", true, false).size(), 0, "%s: no commitments, no rows" % tag)
	# The second pass already has a withdrawn bill on file, so its list leads.
	var settled: int = app.snapshot["trail"]["settled"].size()
	t.equal(settled, 1 if size.y == 720 else 0, "%s: what is settled so far" % tag)
	t.equal(list.get_index() < app._charts["standing"].get_index(), settled > 0, "%s: an empty list waits below the charts, one with a past leads" % tag)
	var width_before := panel.size.x

	# Table a bill through the real game call: a row appears, waiting for the vote.
	var result: Dictionary = game.propose_law("minimum_wage_act")
	t.truth(result.get("ok", false), "%s: the bill is tabled" % tag)
	app.apply_snapshot(game.snapshot())
	app._refresh_records()
	await h.frames(3)
	var rows := list.find_children("TrailRow*", "PanelContainer", true, false)
	t.equal(rows.size(), 1, "%s: one row for one commitment" % tag)
	t.equal(list.get_index(), 0, "%s: and the list heads the desk" % tag)
	var row: Control = rows[0]
	t.truth(String(app.snapshot["trail"]["open"][0]["status_label"]) != "" and _texts(row).contains("Waiting for the vote"), "%s: it says it is waiting for the vote" % tag)
	var row_height := row.size.y
	t.truth(row_height <= 44.0, "%s: a row is at most 44 high (%.0f)" % [tag, row_height])
	if size.y < 850:
		t.truth(row_height <= 28.0 + 2.0, "%s: at 720 a row is one line (%.0f)" % [tag, row_height])
	t.equal(panel.size.x, width_before, "%s: adding a commitment leaves the desk width alone" % tag)
	t.equal(app.get_combined_minimum_size(), dashboard_min, "%s: and the dashboard's size alone" % tag)

	# A long title elides instead of widening the row or the desk.
	var snap: Dictionary = app.snapshot.duplicate(true)
	snap["trail"]["open"][0]["title"] = "A very long commitment title that keeps going and going well past any sensible width for a row"
	app.apply_snapshot(snap)
	app._refresh_records()
	await h.frames(3)
	t.equal(list.find_children("TrailRow*", "PanelContainer", true, false)[0].size.y, row_height, "%s: a long title does not change the row's height" % tag)
	t.equal(panel.size.x, width_before, "%s: or the desk's width" % tag)
	t.equal(app.get_combined_minimum_size(), dashboard_min, "%s: or the dashboard" % tag)

	# A status change does not resize anything either.
	snap["trail"]["open"][0]["status"] = "lagging"
	snap["trail"]["open"][0]["status_label"] = "Behind"
	snap["trail"]["open"][0]["share"] = 0.2
	snap["trail"]["open"][0]["share_text"] = "20%"
	app.apply_snapshot(snap)
	app._refresh_records()
	await h.frames(3)
	t.equal(list.find_children("TrailRow*", "PanelContainer", true, false)[0].size.y, row_height, "%s: a status change keeps the row's height" % tag)
	t.equal(app.get_combined_minimum_size(), dashboard_min, "%s: and the dashboard's size" % tag)

	# Opening a row shows the trail as sentences; wide shows them, 720 shows status and share first then the sentences on open.
	row = list.find_children("TrailRow*", "PanelContainer", true, false)[0]
	row.gui_input.emit(_click())
	await h.frames(3)
	var view: Control = list.find_child("TrailView", true, false)
	t.truth(view != null and view.is_visible_in_tree(), "%s: opening a row shows its trail" % tag)
	t.truth(_texts(view).contains("You tabled"), "%s: in sentences" % tag)
	t.equal(panel.size.x, width_before, "%s: opening a row leaves the desk width alone" % tag)
	t.equal(app.get_combined_minimum_size(), dashboard_min, "%s: and the dashboard" % tag)
	app._close_records()
	game.withdraw_law()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)


func _texts(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


func _click() -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	return e
