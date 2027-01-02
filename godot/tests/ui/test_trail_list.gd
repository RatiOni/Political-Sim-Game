extends SceneTree

## The COMMITMENTS list against the snapshot contract, with hand-built rows
## (test_trail_desk drives the game's own trail).

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


static func _row(id: int, status: String, label: String, title := "Minimum Wage Increase Act") -> Dictionary:
	return {"id": id, "kind": "law", "title": title, "status": status, "status_label": label,
		"claim": "Covered workers earn 18% more.", "share": 0.62, "share_text": "62%", "review_turn": 30,
		"review_text": "Review in 9 months.", "opened_text": "Mar 1993",
		"who": [{"kind": "group", "id": "urban_workers", "name": "Urban wage earners"}],
		"where": [{"id": "anera", "name": "Anera", "share": 0.31, "text": "31%"}, {"id": "sela", "name": "Sela", "share": 0.8, "text": "80%"}],
		"groups": [], "sentences": ["You tabled the Minimum Wage Increase Act in March 1993.", "It passed in May."],
		"obstacles": [], "reactions": [],
		"hover": {"share": [{"text": "Anera 31%, the least reached.", "tone": -1}], "claim": [{"text": "Claim frozen when it was tabled.", "tone": 0}]},
		"settled_turn": -1}


func _rects(app: Node) -> Array:
	var out: Array = []
	for n in ["Header", "NationalPanel", "MonthlyReport"]:
		out.append((app.find_child(n, true, false) as Control).get_global_rect())
	return out


func _rows(list: Node) -> Array:
	return list.get_children().filter(func(c: Node) -> bool: return c is TrailRow)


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


func _run() -> void:
	var t = T.new()
	t.equal(TrailList.order([{"kind": "law"}, {"kind": "promise"}], false).map(func(r: Dictionary) -> String: return r["kind"]), ["promise", "law"], "out of office, promises come first")
	t.equal(TrailList.order([{"kind": "law"}, {"kind": "promise"}], true).map(func(r: Dictionary) -> String: return r["kind"]), ["law", "promise"], "in office, the given order stands")
	t.equal(TrailRow.colour("broken"), UiPalette.BAD, "broken is red")
	t.equal(TrailRow.colour("on_track"), UiPalette.GOOD, "on track is green")
	t.equal(TrailRow.colour("pending"), UiPalette.TEXT_DIM, "waiting is plain")
	t.equal(TrailRow.claim_and_review({"claim": "Workers earn 18% more.", "review_text": "After the vote"}), "Workers earn 18% more. After the vote.", "claim and review read as two sentences")
	t.equal(TrailRow.claim_and_review({"claim": "Workers earn 18% more.", "review_text": ""}), "Workers earn 18% more.", "and an empty review adds nothing")

	var h = AppHarness.new(self, "test_trail_list")
	var app: Node = await h.fresh("government")
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var tag := "%d" % size.y
		var small: bool = size.y == 720
		root.size = size
		app._resize_layout()
		await h.frames(3)
		var before := _rects(app)
		var snap: Dictionary = app.snapshot.duplicate(true)
		snap["trail"] = {"open": [], "settled": [], "open_count": 0, "limit": 12, "changed": [], "in_government": true}
		app.apply_snapshot(snap)
		app._open_records()
		await h.frames(3)
		var panel: Control = app.find_child("RecordsPanel", true, false)
		var list: TrailList = app.find_child("TrailList", true, false)
		t.truth(list != null and list.is_visible_in_tree() and list.get_index() > app._charts["standing"].get_index(), "%s: with nothing committed the charts lead the Record desk" % tag)
		t.equal(_rows(list).size(), 0, "%s: no commitments, no rows" % tag)
		t.truth(_texts(list).contains("Nothing committed yet"), "%s: and it says so" % tag)
		var width := panel.size.x

		snap = snap.duplicate(true)
		snap["trail"]["open"] = [_row(1, "pending", "Waiting for the vote")]
		snap["trail"]["settled"] = [_row(2, "kept", "Kept", "Press Freedom Act")]
		snap["trail"]["open_count"] = 1
		app.apply_snapshot(snap)
		app._refresh_records()
		await h.frames(3)
		var rows := _rows(list)
		t.equal(rows.size(), 2, "%s: an open row and a settled row" % tag)
		t.equal(list.get_index(), 0, "%s: and the desk opens on them" % tag)
		t.truth(_texts(list).contains("COMMITMENTS  /  1 of 12") and _texts(list).contains("Settled"), "%s: under their headings" % tag)
		var row: TrailRow = rows[0]
		var height := row.size.y
		t.equal(height, TrailRow.ROW_HEIGHT_COMPACT if small else TrailRow.ROW_HEIGHT, "%s: a row has its fixed height (%.0f)" % [tag, height])
		t.equal(row.find_child("TrailClaim", true, false) != null, not small, "%s: the claim line shows only when there is room" % tag)
		t.truth(_texts(row).contains("Waiting for the vote") and _texts(row).contains("62%"), "%s: status and share on the row" % tag)
		var hover: Array = row.get_meta("effect_hover", ["", "", []])
		t.truth(String(hover[1]).contains("18% more") and (hover[2] as Array).size() == 2, "%s: the hover has the claim and how the share was read" % tag)
		t.equal(panel.size.x, width, "%s: a commitment leaves the desk width alone" % tag)
		t.equal(_rects(app), before, "%s: and the dashboard" % tag)

		snap = snap.duplicate(true)
		snap["trail"]["open"][0]["title"] = "A very long commitment title that keeps going and going well past any sensible width for a row of this desk"
		snap["trail"]["open"][0]["status"] = "lagging"
		snap["trail"]["open"][0]["status_label"] = "Behind"
		app.apply_snapshot(snap)
		app._refresh_records()
		await h.frames(3)
		row = _rows(list)[0]
		t.equal(row.size.y, height, "%s: a long title and a status change keep the row's height" % tag)
		t.equal((row.find_child("TrailStatus", true, false) as Label).get_theme_color("font_color"), UiPalette.WARN, "%s: behind is amber" % tag)
		t.equal(panel.size.x, width, "%s: and the desk's width" % tag)

		row.gui_input.emit(_click())
		await h.frames(3)
		var view: Control = list.find_child("TrailView", true, false)
		t.truth(view != null and view.get_index() == _rows(list)[0].get_index() + 1, "%s: a click opens the trail under its row" % tag)
		t.truth(view != null and _texts(view).contains("You tabled") and _texts(view).contains("Anera"), "%s: in sentences, with each region" % tag)
		t.truth(view != null and not _texts(view).contains("In the way") and not _texts(view).contains("Reactions"), "%s: empty sections stay hidden" % tag)
		t.equal(_rects(app), before, "%s: opening it moves nothing on the dashboard" % tag)
		_rows(list)[0].gui_input.emit(_click())
		await h.frames(3)
		t.equal(list.find_child("TrailView", true, false), null, "%s: a second click closes it" % tag)

		app._close_records()
		await h.frames(2)
		app._open_records_at(2)
		await h.frames(3)
		view = list.find_child("TrailView", true, false)
		t.truth(app._records_open and view != null, "%s: a link opens the Record desk on that commitment" % tag)
		app._open_records_at(2)
		await h.frames(2)
		t.truth(list.find_child("TrailView", true, false) != null, "%s: and a second link keeps it open" % tag)
		app._close_records()
		await h.frames(2)

	var extras := LegislationExtras.new()
	root.add_child(extras)
	var asked: Array[int] = []
	extras.trail_requested.connect(func(id: int) -> void: asked.append(id))
	extras.show_repeal([{"id": "minimum_wage_act", "name": "Minimum Wage Increase Act", "cost": 8.0, "eligible": true, "trail_id": 7},
		{"id": "press_freedom_act", "name": "Press Freedom Act", "cost": 8.0, "eligible": true, "trail_id": 0}])
	var link: Button = extras.find_child("CommitmentLink_minimum_wage_act", true, false)
	t.truth(link != null and extras.find_child("CommitmentLink_press_freedom_act", true, false) == null, "a law with a commitment links to it, one without does not")
	if link != null:
		link.pressed.emit()
	t.equal(asked, [7] as Array[int], "the link names its commitment")
	extras.queue_free()
	h.finish()
	quit(t.finish())
