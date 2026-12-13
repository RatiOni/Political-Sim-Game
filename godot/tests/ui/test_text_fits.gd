extends SceneTree

## Desk header tabs and Close, and table name cells, must never
## be cut ("[ POLITI…]", "[ CL…]", "[ KRA…]"). Checked at 1280x720 and 1920x1080.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _header_buttons(desk: Node) -> Array:
	var header := desk.find_child("Header", true, false)
	if header == null:
		return []
	return header.get_children().filter(func(c: Node) -> bool: return c is Button and (c as Control).is_visible_in_tree())


func _check_header(t, desk: Node, what: String, tag: String) -> void:
	var buttons := _header_buttons(desk)
	t.truth(not buttons.is_empty(), "%s: %s has header buttons" % [tag, what])
	for b in buttons:
		t.truth(not CellFit.elided(b), "%s: %s header shows %s whole (%.0f of %.0f)" % [tag, what, CellFit.full_text(b), CellFit.label_width(b), b.size.x])


func _run() -> void:
	var t = T.new()
	# The helper itself: a cut label is seen as cut, a whole one as whole.
	var probe := CellButton.new()
	probe.text = "Politics"
	probe.custom_minimum_size = Vector2(40, 28)
	root.add_child(probe)
	await process_frame
	t.truth(CellFit.elided(probe), "sanity: a 40px Politics button is cut")
	CellFit.fit(probe)
	await process_frame
	t.truth(not CellFit.elided(probe), "sanity: fitted, it is whole")
	probe.queue_free()

	var h = AppHarness.new(self, "test_text_fits")
	var app: Node = await h.fresh("government")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var tag := "%d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(3)
		for desk in [["legislation", "LegislationPanel"], ["budget", "BudgetPanel"], ["diplomacy", "DiplomacyPanel"],
				["records", "RecordsPanel"], ["world", "WorldPanel"], ["cabinet", "CabinetDesk"]]:
			await app._go_to_desk(desk[0])
			await h.frames(3)
			var node: Node = app.find_child(desk[1], true, false)
			if node == null:
				node = app.get("_world_desk") if desk[0] == "world" else app.get("_cabinet")
			_check_header(t, node, desk[0], tag)
			if desk[0] == "diplomacy":
				var names: Array = app.find_children("OpenTarget_*", "Button", true, false)
				t.truth(names.size() >= 4, "%s: the orientation table names every power" % tag)
				for b in names:
					t.truth((b as Button).text.strip_edges() != "" and not CellFit.elided(b), "%s: power %s is read whole" % [tag, (b as Button).text])
			if desk[0] == "world":
				var followers: Array = node.find_children("Followers", "Label", true, false)
				t.truth(not followers.is_empty(), "%s: each power's followers have their own line" % tag)
				var right: float = (node as Control).get_global_rect().end.x
				for l in followers:
					t.truth((l as Control).get_global_rect().end.x <= right + 0.5 and (l as Label).tooltip_text == (l as Label).text, "%s: inside the desk, whole on hover" % tag)
			await app._go_to_desk(desk[0])
			await h.frames(2)
		app._open_politics()
		await h.frames(6)
		_check_header(t, app._politics_desk, "politics", tag)
		app._politics_overlay.close()
		await h.frames(4)

	var line: String = app._isf_line({"reviews_held": 1, "reviews_total": 6, "passed": 1, "failed": 0, "deficit_target": 0.05, "inflation_target": 0.12}, {})
	t.truth(line.contains("deficit under 5.0%") and line.contains("inflation under 12.0%"), "a figure never wraps away from its words")
	app.snapshot["background_action"] = {"label": "Redraft the Pending Bill", "cost": 6.0, "eligible": true, "blurb": "x"}
	app._refresh_background_action()
	await h.frames(2)
	var button: Control = app.find_child("BackgroundAction", true, false)
	t.truth(not CellFit.elided(button), "the background action's button is whole (%s)" % CellFit.full_text(button))
	t.equal((app.find_child("BackgroundActionName", true, false) as Label).text, "Redraft the Pending Bill", "and its name is on its own line")
	h.finish()
	quit(t.finish())
