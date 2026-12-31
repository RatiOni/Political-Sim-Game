extends SceneTree

## L1 on its surfaces (placement spec 2026-11-18-people-and-causes-placement,
## sections 2 and 5): a figure whose snapshot row carries its reasons (`why`)
## opens the cause list; a row without reasons is left as it was.
## - Dashboard party list: each such row becomes a focus stop over its own
##   legend row; Tab reaches it, Enter pins the list, Escape closes it with the
##   focus back on the row, and nothing on the dashboard changes size.
## - Politics card: the mood line opens the list; a bloc's list leads with who
##   leads it (L2); the card keeps its height.
## - Cabinet desk: the loyalty column and the file's loyalty meter open the
##   same list; the column keeps its width.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const MAX_TABS := 160

var h


func _initialize() -> void:
	_run.call_deferred()


## An explain() for a figure standing at `now` points.
func _explain(now: int) -> Dictionary:
	return {"start": {"value": now - 3, "day": "1993-03"}, "causes": [
		{"amount": 4, "day": "1994-03", "label": "You gave them Finance"},
		{"amount": -1, "day": "1994-01", "label": "A vote in the Chamber"}], "drift": 0, "earlier": 0, "now": now}


func _why(row: Dictionary) -> Dictionary:
	return {"loyalty": _explain(roundi(float(row.get("loyalty", 0.0)) * 100.0)), "support": _explain(roundi(float(row.get("support", 0.0)) * 100.0))}


## The snapshot without any reasons, whether or not the engine sends them (it
## does once the cause ledger lands): the "without" half of each check.
func _strip(snap: Dictionary) -> Dictionary:
	var out: Dictionary = snap.duplicate(true)
	for row: Dictionary in out.get("factions", []):
		row.erase("why")
	for row: Dictionary in out.get("domestic", {}).get("counterparts", []):
		row.erase("why")
	for row: Dictionary in out.get("cabinet", {}).get("portfolios", []):
		if row.get("incumbent") is Dictionary:
			(row["incumbent"] as Dictionary).erase("why")
	return out


func _sizes(app: Node) -> Dictionary:
	var out := {}
	for name in ["Header", "NationalPanel", "MapPanel", "RegionBrief", "NeedsPanel", "TouchesPanel", "MonthlyReport"]:
		var c: Control = app.find_child(name, true, false)
		if c != null and c.is_visible_in_tree():
			out[name] = c.get_global_rect()
	return out


func _stops(strip: Node) -> Array:
	return strip.get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with("PartyRow_") and not c.is_queued_for_deletion())


func _press(keycode: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = keycode
	down.physical_keycode = keycode
	down.pressed = true
	root.push_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)
	await h.frames(1)


func _tab_reaches(target: Control) -> bool:
	var first: Control = null
	for _i in MAX_TABS:
		await _press(KEY_TAB)
		var now := root.gui_get_focus_owner()
		if now == target:
			return true
		if now == null or now == first:
			return false
		if first == null:
			first = now
	return false


func _title(panel: Control) -> String:
	return (panel.find_child("Title", true, false) as Label).text if panel != null else ""


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_cause_surfaces")
	h.allow(600.0)
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)

	# 1. The dashboard's party list.
	var strip: SeatStrip = app._seat_strip()
	var plain: Dictionary = _strip(app.snapshot)
	app.apply_snapshot(plain)
	await h.frames(2)
	t.equal(_stops(strip).size(), 0, "without reasons in the snapshot no party row is a focus stop")
	var before := _sizes(app)
	var strip_rect := strip.get_global_rect()
	var with_why: Dictionary = plain.duplicate(true)
	for row: Dictionary in with_why["factions"]:
		row["why"] = _why(row)
	app.apply_snapshot(with_why)
	await h.frames(3)
	var stops := _stops(strip)
	t.equal(stops.size(), strip._rows.size(), "with reasons, each party row is a focus stop (%d)" % stops.size())
	t.equal(strip.get_global_rect(), strip_rect, "the strip keeps its place and size")
	t.equal(_sizes(app), before, "and so does the dashboard")
	for i in strip._rows.size():
		var stop: Control = strip.get_node_or_null("PartyRow_%s" % String(strip._rows[i]["id"]))
		t.truth(stop != null and stop.get_rect().is_equal_approx(strip.row_rect(i)), "%s: the stop covers its own row" % strip._rows[i]["name"])
		t.truth(stop != null and stop.focus_mode == Control.FOCUS_ALL and stop.mouse_filter == Control.MOUSE_FILTER_PASS, "%s: a focus stop that lets the wheel through" % strip._rows[i]["name"])
	var first_stop: Control = strip.get_node("PartyRow_%s" % String(strip._rows[0]["id"]))
	var first_now := int((strip._rows[0]["why"] as Dictionary)["loyalty"]["now"])

	# Mouse: pointing shows the list, leaving hides it.
	first_stop.mouse_entered.emit()
	t.equal(_title(CauseList.shown()), "Loyalty %d" % first_now, "pointing at a party row shows why its loyalty stands there")
	first_stop.mouse_exited.emit()
	await h.frames(1)
	t.truth(CauseList.shown() == null, "and leaving hides it")

	# Keyboard: Tab reaches the row, Enter pins, Escape closes, the focus returns.
	t.truth(await _tab_reaches(first_stop), "Tab reaches a party row")
	await _press(KEY_ENTER)
	t.equal(_title(CauseList.pinned()), "Loyalty %d" % first_now, "Enter pins its list")
	t.equal(_sizes(app), before, "a pinned list moves nothing on the dashboard")
	t.truth(app._clock_held(), "and holds the clock")
	await _press(KEY_ESCAPE)
	await h.frames(2)
	t.truth(CauseList.pinned() == null, "Escape closes it")
	t.equal(root.gui_get_focus_owner(), first_stop, "and the focus is back on the row")
	t.truth(not app._desk_open() and get_nodes_in_group(Overlay.GROUP).is_empty(), "the same Escape opened nothing else")
	t.equal(_sizes(app), before, "and the dashboard is as it was")

	# Inside the window at both sizes, for the first and the last row.
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		var window := Rect2(Vector2.ZERO, Vector2(root.size))
		for index in [0, strip._rows.size() - 1]:
			var stop: Control = strip.get_node("PartyRow_%s" % String(strip._rows[index]["id"]))
			CauseList.pin(stop)
			await h.frames(1)
			var rect := CauseList.pinned().get_global_rect()
			t.truth(window.encloses(rect), "%d: row %d's list is inside the window (%s)" % [size.y, index, rect])
			t.truth(not rect.intersects(stop.get_global_rect()), "%d: beside its row, not over it" % size.y)
			CauseList.unpin()
			await h.frames(1)
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)

	# 2. The Cabinet desk: the loyalty column and the minister's file.
	await app._go_to_desk("cabinet")
	await h.frames(3)
	var cabinet: Control = app.find_child("CabinetPanel", true, false)
	var cabinet_rect := cabinet.get_global_rect()
	var plain_cells: Array = cabinet.find_children("Loyalty", "Label", true, false)
	t.truth(not plain_cells.is_empty() and plain_cells.all(func(c: Label) -> bool: return not c.has_meta("cause_list") and c.focus_mode == Control.FOCUS_NONE),
		"without reasons the loyalty column is plain text")
	var cabinet_why: Dictionary = with_why.duplicate(true)
	var ministers := 0
	for row: Dictionary in cabinet_why["cabinet"]["portfolios"]:
		if row.get("incumbent") is Dictionary:
			row["incumbent"]["why"] = _why(row["incumbent"])
			ministers += 1
	t.truth(ministers > 0, "sanity: the cabinet has ministers (%d)" % ministers)
	app.apply_snapshot(cabinet_why)
	await h.frames(3)
	var cells: Array = cabinet.find_children("Loyalty", "Label", true, false).filter(func(c: Label) -> bool: return c.has_meta("cause_list"))
	t.equal(cells.size(), ministers, "with reasons, each minister's loyalty opens its list")
	for cell: Label in cells:
		t.equal(cell.custom_minimum_size.x, float(CabinetDesk.COLUMNS[1][1]), "the loyalty column keeps its width")
	t.equal(cabinet.get_global_rect(), cabinet_rect, "and the desk keeps its size")
	var meter: Control = cabinet.find_child("Incumbent", true, false).find_child("FileLoyalty", true, false)
	t.truth(cabinet._selected_row().get("incumbent") is Dictionary, "sanity: the selected post has a minister")
	t.truth(meter != null and meter.has_meta("cause_list"), "the selected minister's loyalty meter opens the same list")
	if not cells.is_empty():
		CauseList.pin(cells[0])
		await h.frames(1)
		t.truth(_title(CauseList.pinned()).begins_with("Loyalty "), "a minister's list is titled by the figure (%s)" % _title(CauseList.pinned()))
		t.equal(cabinet.get_global_rect(), cabinet_rect, "pinned, the desk still keeps its size")
		CauseList.unpin()
		await h.frames(1)
	app._close_all_desks()
	app._resize_layout()
	app.apply_snapshot(plain)
	await h.frames(3)
	t.equal(_stops(strip).size(), 0, "a snapshot without reasons takes the party stops away again")
	h.finish()

	# 3. The Politics card: the mood line; a bloc's list leads with its leader.
	var state: GameState = Fixtures._state()
	var factions: Array = []
	for f in state.country.factions:
		factions.append({"id": f.id, "seats": f.seats})
	var model: Dictionary = _strip({"domestic": DomesticPolitics.read_model(state)})["domestic"]
	for row: Dictionary in model.get("counterparts", []):
		row.erase("leader")
	var desk := DomesticPoliticsDesk.new()
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.apply_snapshot(model, factions)
	await process_frame
	var people: Node = desk.find_child("Counterparts", true, false)
	var plain_heights: Array = people.get_children().map(func(c: Control) -> float: return c.size.y)
	var plain_mood: Label = people.get_child(0).find_child("PersonMood", true, false)
	t.truth(not plain_mood.has_meta("cause_list") and plain_mood.tooltip_text == plain_mood.text, "without reasons the mood line is plain, with its own tooltip")
	var told: Dictionary = model.duplicate(true)
	var bloc := -1
	var party := -1
	for i in (told["counterparts"] as Array).size():
		var row: Dictionary = told["counterparts"][i]
		row["why"] = _why(row)
		if String(row.get("wing_id", "")) != "":
			row["leader"] = {"id": "leader_%d" % i, "bloc_id": row["wing_id"], "name": row["name"], "stance": "land before markets", "memory": []}
			bloc = i if bloc < 0 else bloc
		else:
			party = i if party < 0 else party
	t.truth(bloc >= 0 and party >= 0, "sanity: the model has a bloc and a party negotiator")
	desk.apply_snapshot(told, factions)
	await process_frame
	await process_frame
	t.equal(people.get_children().map(func(c: Control) -> float: return c.size.y), plain_heights, "with reasons every card keeps its height")
	for i in people.get_child_count():
		var mood: Label = people.get_child(i).find_child("PersonMood", true, false)
		t.truth(mood.has_meta("cause_list") and mood.focus_mode == Control.FOCUS_ALL, "%s: the mood line opens the list" % told["counterparts"][i]["id"])
	var bloc_mood: Label = people.get_child(bloc).find_child("PersonMood", true, false)
	CauseList.pin(bloc_mood)
	await process_frame
	var bloc_row: Dictionary = told["counterparts"][bloc]
	t.equal(_title(CauseList.pinned()), "Loyalty %d" % int(bloc_row["why"]["loyalty"]["now"]), "a bloc's list is titled by its loyalty")
	var lead: Label = CauseList.pinned().find_child("Lead", true, false)
	t.truth(lead != null and lead.text == "Led by %s" % bloc_row["name"], "and leads with who leads it (%s)" % (lead.text if lead != null else "none"))
	var stance: Label = CauseList.pinned().find_child("LeadMore", true, false)
	t.truth(stance != null and stance.text == "land before markets" and stance.max_lines_visible == CauseList.LEAD_LINES, "then the stance on its own wrapping line")
	CauseList.unpin()
	await process_frame
	CauseList.pin(people.get_child(party).find_child("PersonMood", true, false))
	await process_frame
	t.truth(CauseList.pinned() != null and CauseList.pinned().find_child("Lead", true, false) == null, "a party negotiator's list has no lead line")
	CauseList.unpin()
	t.equal(DomesticPoliticsDesk.lead_line({"name": "A", "leader": {"name": "Mara Veska", "stance": "land before markets"}}), "Led by Mara Veska\nland before markets", "the lead names the leader, then the stance on its own line")
	t.equal(DomesticPoliticsDesk.lead_line({"name": "A"}), "", "and is empty without a leader")
	desk.queue_free()
	await process_frame
	quit(t.finish())
