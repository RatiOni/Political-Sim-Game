extends SceneTree

## L5 on the Record desk (placement spec section 4): a dropdown with two
## views, Commitments (the default on every visit) and Plan and course. The
## plan labels each objective by its state; each bearing prints the read
## model's reading, puts its mark at p, takes no focus itself, and its
## [ WHY ] pins what moved it. Both sizes keep the desk's size.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const PLAN := [
	{"objective_id": "jobs", "name": "Put the towns back to work", "state": "active", "score_start": 0.6, "score_now": 0.5,
		"serving": [{"kind": "law", "id": "minimum_wage_act", "name": "Minimum Wage Act", "status": "on_track"}]},
	{"objective_id": "order", "name": "Restore order in the west", "state": "achieved", "score_start": 0.7, "score_now": 0.2, "serving": []}]
const COURSE := [
	{"id": "market_state", "p": 66.0, "lean": 32, "pole": "state", "reading": "32 toward state",
		"movers": [{"label": "Minimum Wage Act", "amount": -0.2, "share": 60}, {"label": "Telecom sale", "amount": 0.1, "share": 40}]},
	{"id": "centre_regions", "p": 50.0, "lean": 0, "pole": "", "reading": "Even, centre and regions", "movers": []},
	{"id": "concert_krasova", "p": 20.0, "lean": 60, "pole": "the Concert", "reading": "60 toward the Concert",
		"movers": [{"label": "Concert share", "amount": 0.3, "share": 100}]}]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	t.equal(PlanCourseView.state_word("active"), "Active", "the active objective reads Active")
	t.equal(PlanCourseView.state_word("partly_achieved"), "Partly Achieved", "a closed one reads its outcome")
	var movers := PlanCourseView.mover_rows(COURSE[0]["movers"])
	t.truth(String(movers[0]["text"]).strip_edges().begins_with("−60%") and String(movers[1]["text"]).strip_edges().begins_with("+40%"), "movers print signed shares (%s)" % [movers])

	var h = AppHarness.new(self, "test_plan_course")
	var app: Node = await h.fresh("government")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(2)
		app.apply_snapshot(app.snapshot.merged({"plan_course": {"plan": PLAN, "course": COURSE}}, true))
		await app._go_to_desk("records")
		await h.frames(3)
		var tag := "%d" % size.y
		var panel: Control = app.find_child("RecordsPanel", true, false)
		var view: OptionButton = panel.find_child("RecordsView", true, false)
		t.equal(view.item_count, 2, "%s: the Record desk offers two views" % tag)
		t.equal(view.selected, 0, "%s: and opens on Commitments" % tag)
		var trail: Control = panel.find_child("TrailList", true, false)
		var plan: Control = panel.find_child("PlanCourse", true, false)
		t.truth(trail.is_visible_in_tree() and not plan.is_visible_in_tree(), "%s: Commitments shows the trail" % tag)
		var rect := panel.get_global_rect()
		view.select(1)
		view.item_selected.emit(1)
		await h.frames(3)
		t.truth(plan.is_visible_in_tree() and not trail.is_visible_in_tree(), "%s: Plan and course shows the plan instead" % tag)
		t.equal(panel.get_global_rect(), rect, "%s: and the desk keeps its size" % tag)
		t.equal((plan.find_child("Plan_jobs", true, false).find_child("PlanState", true, false) as Label).text, "Active", "%s: the active objective is labelled Active" % tag)
		t.equal((plan.find_child("Plan_order", true, false).find_child("PlanState", true, false) as Label).text, "Achieved", "%s: a closed one by its outcome" % tag)
		t.truth(plan.find_child("Serving_minimum_wage_act", true, false) != null, "%s: an objective lists what serves it" % tag)
		for bearing: Dictionary in COURSE:
			var row: Control = plan.find_child("Bearing_%s" % bearing["id"], true, false)
			t.truth(row != null, "%s: the %s bearing is shown" % [tag, bearing["id"]])
			if row == null:
				continue
			t.equal((row.find_child("BearingReading", true, false) as Label).text, String(bearing["reading"]), "%s: its reading is the read model's" % tag)
			var line: Control = row.find_child("BearingLine", true, false)
			t.truth(line.focus_mode == Control.FOCUS_NONE and line.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s: the line is no slider" % tag)
			t.truth(absf(line.mark_x() - line.size.x * float(bearing["p"]) / 100.0) < 0.5, "%s: the mark sits at p" % tag)
			var why: Button = row.find_child("BearingWhy", true, false)
			t.equal(why.disabled, (bearing["movers"] as Array).is_empty(), "%s: WHY is open only when something moved it" % tag)
		var first_why: Button = plan.find_child("Bearing_market_state", true, false).find_child("BearingWhy", true, false)
		first_why.pressed.emit()
		await h.frames(1)
		var pinned := CauseList.pinned()
		t.truth(pinned != null and pinned.find_children("Row*", "Label", true, false).size() == 2, "%s: WHY pins what moved the bearing" % tag)
		CauseList.unpin()
		await h.frames(1)
		# A new visit opens on Commitments again.
		app._close_all_desks()
		await app._go_to_desk("records")
		await h.frames(2)
		t.equal(view.selected, 0, "%s: a new visit opens on Commitments" % tag)
		t.truth(trail.is_visible_in_tree() and not plan.is_visible_in_tree(), "%s: with the trail shown" % tag)
		app._close_all_desks()
		app._resize_layout()
	h.finish()
	quit(t.finish())
