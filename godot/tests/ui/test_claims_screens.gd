extends SceneTree

## L10 claims on the opposition desk and the shadow programme in Records: claim
## rows in the engine's words with how far each is built, the government's
## counter line only in the month it moves, and your programme beside the
## government's, names and never ids. Empty before anything is claimed or passed.
## Rules and figures come from the engine.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const NO_CLAIM := "No claim yet"

var h
var app: Node
var state: GameState


func _initialize() -> void:
	_run.call_deferred()


func _show() -> void:
	app.apply_snapshot(app._game.snapshot())
	await h.frames(3)


func _panel() -> Control:
	return app.find_child("OppositionPanel", true, false)


func _label(node_name: String) -> Label:
	return _panel().find_child(node_name, true, false)


func _bar(slot: int) -> StatBar:
	return _panel().find_child("ClaimBar%d" % slot, true, false)


func _sizes() -> Array:
	var out: Array = [_panel().size, _label("CounterLine").size]
	for slot in [1, 2, 3]:
		out.append_array([_label("ClaimName%d" % slot).size, _bar(slot).size])
	return out


func _desk() -> void:
	app._close_all_desks()
	app.find_child("LegislationButton", true, false).pressed.emit()
	await _show()


## Records, on its Plan and course view.
func _plan(t, tag: String) -> Control:
	app._close_all_desks()
	await app._go_to_desk("records")
	await h.frames(3)
	var panel: Control = app.find_child("RecordsPanel", true, false)
	var rect := panel.get_global_rect()
	var view: OptionButton = panel.find_child("RecordsView", true, false)
	view.select(1)
	view.item_selected.emit(1)
	await h.frames(3)
	t.equal(panel.get_global_rect(), rect, "%s: the plan view keeps the desk's size" % tag)
	var plan: Control = panel.find_child("PlanCourse", true, false)
	for column in ["YourProgramme", "GovernmentProgramme"]:
		var box: Control = plan.find_child(column, true, false)
		t.truth(box != null and box.get_global_rect().position.x >= panel.get_global_rect().position.x
			and box.get_global_rect().end.x <= panel.get_global_rect().end.x, "%s: %s fits across the desk" % [tag, column])
	return plan


func _texts(plan: Control, column: String) -> Array:
	return plan.find_child(column, true, false).find_children("*", "Label", true, false).map(
		func(l: Label) -> String: return l.text)


func _window(size: Vector2i) -> void:
	root.size = size
	app._resize_layout()
	await h.frames(2)


func _run() -> void:
	var t = T.new()
	_test_the_view_alone(t)
	h = AppHarness.new(self, "test_claims_screens")
	app = await h.fresh("opposition")
	state = app._game._state
	await _window(Vector2i(1280, 720))
	t.truth(state.opposition.claims.is_empty() and state.enacted_laws.is_empty(), "sanity: nothing claimed, nothing passed")

	# Nothing yet: three open slots, no counter, and the government's shortlist alone.
	await _desk()
	for slot in [1, 2, 3]:
		t.equal(_label("ClaimName%d" % slot).text, NO_CLAIM, "slot %d is open" % slot)
		t.truth(_bar(slot).value < 0.0 and _bar(slot).figure_text == "", "slot %d draws no bar" % slot)
	t.equal(_label("CounterLine").text, "", "no counter before the government moves")
	var sizes := _sizes()
	var plan: Control = await _plan(t, "empty")
	t.truth(_texts(plan, "YourProgramme").has("No claim yet."), "your side says nothing is claimed")
	var government := _texts(plan, "GovernmentProgramme")
	var shortlist := OppositionSim.ranked_bills(state)
	t.truth(not shortlist.is_empty(), "sanity: the government is weighing something")
	for bill_id in shortlist:
		t.truth(government.has(LawActions.catalog_law(bill_id).name) and not government.has(bill_id), "%s is named" % bill_id)
	t.truth(government.has("No law passed yet."), "and no law is passed")

	# Two claims: the heavier first, each with the engine's label and figures.
	var signals := MonthlyMoves.all_signals(state)
	var ids: Array = signals.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return signals[a] > signals[b])
	var strong := String(ids[0])
	var weak := String(ids[1])
	OppositionSim.note_claim(state, weak)
	for i in 3:
		OppositionSim.note_claim(state, strong)
	state.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	await _desk()
	var rows: Array = app.snapshot["opposition"]["claims"]
	t.equal(rows.map(func(r: Dictionary) -> String: return r["signal"]), [strong, weak], "sanity: heaviest first")
	for slot in [1, 2]:
		var row: Dictionary = rows[slot - 1]
		t.equal(_label("ClaimName%d" % slot).text, row["label"], "slot %d names the issue" % slot)
		t.near(_bar(slot).value, float(row["weight"]), 1e-9, "slot %d's bar is how far it is built" % slot)
		t.equal(_bar(slot).figure_text, "%d%%" % roundi(float(row["weight"]) * 100.0), "slot %d's figure too" % slot)
		t.truth(_bar(slot).shows_gauge(), "slot %d draws its gauge (%s wide)" % [slot, _bar(slot).size.x])
		t.truth(_bar(slot).tooltip_text.contains("%d%% strong" % roundi(float(row["salience"]) * 100.0)),
			"slot %d's hover says how strong the problem is (%s)" % [slot, _bar(slot).tooltip_text])
	t.equal(_label("ClaimName3").text, NO_CLAIM, "the third slot stays open")
	t.equal(_label("CounterLine").text, "", "still no counter")
	t.equal(_sizes(), sizes, "nothing changed size")
	for slot in [1, 2, 3]:
		t.truth(_bar(slot).get_global_rect().end.x <= _panel().get_global_rect().end.x, "slot %d's bar fits across the desk" % slot)

	# The month the government moves: its own line, from that month's digest.
	state.turn = OppositionSim.COUNTER_CADENCE - 1
	app._game.next_month(state)
	await _desk()
	var line := OppositionSim.words("claims.counter", {"issue": OppositionSim.claim_issue(strong)})
	t.equal(_label("CounterLine").text, line, "the government's move on the strongest claim is shown")
	t.equal(_sizes(), sizes, "and nothing changed size")
	app._game.next_month(state)
	await _desk()
	t.equal(_label("CounterLine").text, "", "and the month after, the line is gone")
	t.truth(_bar(1).tooltip_text.contains("fades each month"), "a claim's hover says it fades")

	# A long pledge, your own old law, and the bill now before parliament.
	state.opposition.pledges.append({"bill_id": "central_bank_independence_act", "status": "pledged", "campaigns": 0})
	# One nobody has passed yet: the government passes laws of its own in the months above.
	var taken := state.enacted_laws.map(func(l: Law) -> String: return l.id)
	var mine: Law = LawActions.catalog_laws().filter(func(l: Law) -> bool:
		return l.id != "central_bank_independence_act" and not taken.has(l.id))[0]
	mine.proposed_by = state.player.faction_id
	state.enacted_laws.append(mine)
	var weighed := OppositionSim.ranked_bills(state)
	t.truth(weighed.size() >= 2, "sanity: the government has more than one bill in view")
	var pending := LawActions.catalog_law(weighed[0])
	state.opposition.government_bill = pending
	await _desk()

	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await _window(size)
		var tag := "%d" % size.y
		plan = await _plan(t, tag)
		var yours := _texts(plan, "YourProgramme")
		for row: Dictionary in app.snapshot["opposition"]["claims"]:
			t.truth(yours.has(row["label"]), "%s: your side lists %s" % [tag, row["signal"]])
			var listed: Label = plan.find_child("Claim_%s" % row["signal"], true, false)
			t.truth(listed != null and listed.mouse_filter == Control.MOUSE_FILTER_PASS, "%s: and hovering it says it in full" % tag)
		government = _texts(plan, "GovernmentProgramme")
		var law := LawActions.catalog_law("minimum_wage_act")
		t.truth(government.has(law.name) and not government.has(law.id), "%s: a passed law is named" % tag)
		t.truth(not government.has("No law passed yet."), "%s: and the empty line is gone" % tag)
		t.truth(not government.has(mine.name), "%s: your own law is not the government's (%s in %s; passed %s; you %s)" % [tag, mine.name, government,
			state.enacted_laws.map(func(l: Law) -> String: return "%s/%s" % [l.id, l.proposed_by]), state.player.faction_id])
		t.truth(not government.has(pending.name), "%s: the bill before parliament is not still being weighed" % tag)
		t.truth(government.has(LawActions.catalog_law(weighed[1]).name), "%s: the next one is" % tag)
		var name := LawActions.catalog_law("central_bank_independence_act").name
		var pledged: Array = plan.find_child("YourProgramme", true, false).find_children("*", "Label", true, false).filter(
			func(l: Label) -> bool: return l.text == name)
		t.truth(pledged.size() == 1, "%s: your pledge is listed" % tag)
		if pledged.size() == 1:
			var l: Label = pledged[0]
			var wide := l.get_theme_font("font").get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			t.truth(wide <= l.size.x, "%s: its whole name shows (%.0f of %.0f)" % [tag, wide, l.size.x])
			t.equal(l.mouse_filter, Control.MOUSE_FILTER_PASS, "%s: and hovering it says it too" % tag)

	# A claim that lapses leaves its slot empty again.
	state.opposition.claims.erase(weak)
	await _desk()
	t.equal(_label("ClaimName2").text, NO_CLAIM, "a lapsed claim empties its slot")
	t.truth(_bar(2).value < 0.0 and _bar(2).figure_text == "", "and its bar")

	h.finish()
	quit(t.finish())


## The view on its own: in government there is no shadow programme; out of
## office the newest six laws show and the rest are counted.
func _test_the_view_alone(t) -> void:
	var view := PlanCourseView.new()
	root.add_child(view)
	view.refresh({"plan_course": {"plan": [{"objective_id": "jobs", "name": "Jobs", "state": "active", "serving": []}], "course": []}})
	t.truth(view.find_child("ShadowColumns", true, false) == null, "in government there is no shadow programme")
	var laws: Array = []
	for i in 8:
		laws.append({"id": "law_%d" % i, "name": "Law %d" % i})
	view.refresh({"plan_course": {"plan": [{"objective_id": "", "name": "", "state": "platform", "serving": [],
		"shadow": {"claims": [], "government_shortlist": [], "government_laws": laws}}], "course": []}})
	var texts := _texts(view, "GovernmentProgramme")
	t.truth(texts.has("Law 7") and texts.has("Law 2") and not texts.has("Law 1"), "the newest six laws show (%s)" % [texts])
	t.truth(texts.has("and 2 earlier") and texts.has("No bill in view."), "the older are counted; no bill in view")
	t.truth(not texts.has("law_7"), "never an id")
	view.free()
