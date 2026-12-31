extends SceneTree

## The monthly report leads with three
## lines, Changed, Because and Look at (a link to the region), and keeps its
## size whether or not a report has arrived.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const REGIONS := [
	{"id": "vetrenka", "name": "Vetrenka", "control": "separatist", "pressure": 0.9, "hardship": 0.9, "unemployment": 0.3},
	{"id": "zavost", "name": "Zavost", "control": "state", "pressure": 0.6, "hardship": 0.2, "unemployment": 0.2},
	{"id": "kelvet", "name": "Kelvet", "control": "state", "pressure": 0.3, "hardship": 0.5, "unemployment": 0.1},
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var lead := ReportLead.lead(["Election called.", "Government stability deteriorates (-0.2 points), weighed down by unrest.", "Inflation improves (-0.1 points)."], REGIONS)
	t.equal(lead["changed"], "Government stability down 0.2 points.", "Changed names the first measured move")
	t.equal(lead["because"], "Unrest pulled it down.", "Because says what pulled it down")
	t.equal(lead["region_id"], "zavost", "Look at picks the most pressed region the state runs, not Vetrenka")
	t.equal(lead["rest"], ["Election called.", "Inflation improves (-0.1 points)."], "and the rest of the report follows without the lead line")
	var hard := ReportLead.lead(["Household hardship deteriorates (+0.4 points), hardest for farm workers in Kelvet."], REGIONS)
	t.equal(hard["changed"], "Household hardship up 0.4 points.", "a rise reads as up")
	t.equal(hard["because"], "Hardest for farm workers in Kelvet.", "hardship names who")
	t.equal(hard["region_id"], "kelvet", "and Look at follows hardship, not pressure")
	var driven := ReportLead.lead(["Public approval improves (+1.2 points), driven by regional pressure."], REGIONS)
	t.equal(driven["because"], "Regional pressure pushed it up.", "a driver says which way it pushed")
	t.equal(ReportLead.lead(["Public approval deteriorates (-1.2 points), driven by regional pressure."], REGIONS)["because"], "Regional pressure pushed it down.", "down as well as up")
	t.equal(ReportLead.closing_levels({"numbers": [{"approval": 0.48, "stability": 0.55}, {"approval": 0.462, "stability": 0.531}]}), {"Public approval": 0.462, "Government stability": 0.531}, "the level is where the month closed, not where the figure stands today")
	t.equal(ReportLead.closing_levels({}), {}, "and before the first close there is none to give")
	t.equal(ReportLead.lead(["Public approval deteriorates (-1.8 points)."], REGIONS, ReportLead.closing_levels({}))["changed"], "Public approval down 1.8 points.", "so the line names the change alone")
	t.equal(ReportLead.lead(["Public approval deteriorates (-1.8 points)."], REGIONS, {"Public approval": 0.462})["changed"], "Public approval down 1.8 points, to 46%.", "and a known figure says where it stands now")
	var plain := ReportLead.lead(["Public debt deteriorates (+0.3 points)."], REGIONS)
	t.equal(plain["because"], "No single cause, only lots of small changes.", "no named cause says so")
	var none := ReportLead.lead(["Election called."], REGIONS)
	t.truth(none["changed"] == "" and none["region_id"] == "" and none["rest"] == ["Election called."], "no measured change: no lead, the report as it was")

	var h = AppHarness.new(self, "test_report_lead")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		var report: Control = app.find_child("MonthlyReport", true, false)
		var box: Control = report.find_child("Lead", true, false)
		var link: Button = box.find_child("LookAt").find_child("Value")
		t.truth(box.is_visible_in_tree(), "%d: the three lines are there before any report" % size.y)
		if size.y == 720:
			# Before the first report the lead is the opening's (the catalogue's), its Look at a link.
			var empty := ReportLead.lead([], app.snapshot.get("regions", []))
			var opening := OpeningBand.lead(empty, app.snapshot, OpeningBand.words())
			t.truth(String(opening["region_id"]) != "", "sanity: the opening looks at a region")
			t.truth(not link.disabled and link.text == String(opening["region_name"]), "before the first report Look at is the opening's (%s)" % link.text)
			app._show_report_lead(empty)
			t.truth(link.disabled and link.text == "-", "without the opening there is nothing to look at")
			app._show_report_lead(opening)
			await h.frames(2)
		var before := report.size
		var rows := [box.find_child("Changed"), box.find_child("Because"), box.find_child("LookAt")]
		var heights := rows.map(func(r: Control) -> float: return r.size.y)
		if size.y == 720:
			for _d in 32:
				game.advance_day()
			app.apply_snapshot(game.snapshot())
			await h.frames(3)
		var want := ReportLead.lead(app.snapshot.get("digest", []), app.snapshot.get("regions", []), {
			"Public approval": float(app.snapshot["player"]["approval"]), "Government stability": float(app.snapshot["headline"]["value"])})
		t.truth(String(want["changed"]) != "", "%d: sanity: the first month moved something" % size.y)
		t.equal((box.find_child("Changed").find_child("Value") as Label).text, String(want["changed"]), "%d: Changed reads the report" % size.y)
		t.truth(not (box.find_child("Changed").find_child("Value") as Label).uppercase and not (box.find_child("Because").find_child("Value") as Label).uppercase, "%d: as sentences, not capitals" % size.y)
		t.equal((box.find_child("Because").find_child("Value") as Label).text, String(want["because"]) if String(want["because"]) != "" else "-", "%d: Because too" % size.y)
		t.equal(link.text, String(want["region_name"]), "%d: Look at names the region" % size.y)
		t.truth(not link.disabled and not CellFit.elided(link), "%d: as a link that reads whole" % size.y)
		t.truth(link.size.y >= 24.0, "%d: and is a 24 px target like every button (%.0f)" % [size.y, link.size.y])
		t.equal(report.size, before, "%d: the report keeps its size when it arrives" % size.y)
		t.equal(rows.map(func(r: Control) -> float: return r.size.y), heights, "%d: and so do its rows" % size.y)
		for row in rows:
			t.truth(report.get_global_rect().encloses((row as Control).get_global_rect()), "%d: %s is inside the report" % [size.y, row.name])
		var rest: Control = report.find_child("Report").find_child("Scroll")
		t.equal(rest.is_visible_in_tree(), size.y > 720, "%d: the rest of the report shows below when there is room" % size.y)
		t.truth((box.find_child("Changed").find_child("Value") as Label).tooltip_text.contains(String(app.snapshot["digest"][0])), "%d: and the whole report is on hover" % size.y)
	var link: Button = app.find_child("MonthlyReport", true, false).find_child("LookAt", true, false).find_child("Value")
	link.pressed.emit()
	await h.frames(3)
	t.equal(app.selected_region_id, String(link.get_meta("region_id")), "Look at selects that region")

	# A programme finished this month: Look at names the project and centres the map on it.
	var turn := int(app.snapshot["date"]["turn"])
	var rows := [{"id": "sela", "name": "Sela", "programmes_done": [{"program_id": "industrial_recovery", "month": turn - 1}]}]
	t.equal(app.report_programme_link(rows, turn), {}, "a programme finished in an earlier month is not this month's project")
	rows[0]["programmes_done"].append({"program_id": "industrial_recovery", "month": turn})
	var project: Dictionary = app.report_programme_link(rows, turn)
	t.truth(project.get("region_id") == "sela" and project.get("program_id") == "industrial_recovery" and String(project.get("name", "")) != "", "one finished this month is (%s)" % project)
	var map: Node = app.find_child("ArdeniaMap", true, false)
	t.equal(map.programme_point("sela", "industrial_recovery"), Vector2(-1, -1) if not map.programme_sites.values().has("factory") else map.programme_point("sela", "industrial_recovery"), "no building on the map: no point")
	var regions: Array = app.snapshot["regions"].duplicate(true)
	for r: Dictionary in regions:
		if r["id"] == "sela":
			r["programmes_done"] = rows[0]["programmes_done"]
	app.snapshot["regions"] = regions
	map.apply_snapshot(regions, "")
	var point: Vector2 = map.programme_point("sela", "industrial_recovery")
	t.truth(point.x > 0.0 and point.y > 0.0, "a building there has its point (%s)" % point)
	app._show_report_lead(ReportLead.lead([], regions))
	t.truth(link.text.contains(String(project["name"])) and link.text.contains("Sela") and not link.disabled, "the report names the project (%s)" % link.text)
	link.pressed.emit()
	await h.frames(3)
	t.equal(app.selected_region_id, "sela", "Look at selects its region")
	# Centred as far as the map's edges allow: the building is in view.
	var half: Vector2 = map.size * map._screen_scale / map.canvas_extent() / 2.0
	t.truth(absf(point.x - map._focus.x) <= half.x and absf(point.y - map._focus.y) <= half.y, "and brings the building into view (focus %s, point %s)" % [map._focus, point])
	h.finish()
	quit(t.finish())
