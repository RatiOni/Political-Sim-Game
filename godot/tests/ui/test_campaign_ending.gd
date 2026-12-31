extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


class Held extends Control:
	signal finished

const REPORT := {"turn": 48, "year": 1997, "role": "government", "grade": "B", "score": 0.62,
	"headline": "A government that held its ground",
	"reasons": ["Approval ended above an ordinary government's.", "Households were steadier than most.", "Stability held."]}
const EPILOGUE := {"year": 2050, "title": "The long republic", "summary": "Ardenia came through.",
	"grades": ["B", "C", "A"], "stats": {"terms": 3, "terms_governing": 2, "elections_won": 2, "average_score": 0.6},
	"arcs": {"vasca": "exiled", "vetrenka": "settled"}}


func _initialize() -> void:
	_run.call_deferred()


func _texts(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


func _overlays() -> Array:
	return get_nodes_in_group(Overlay.GROUP)


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_campaign_ending")
	var app: Node = await h.fresh()
	t.truth(_overlays().is_empty(), "a fresh campaign opens on no report")

	# A new term report arrives: it is shown once, with its grade and reasons.
	app.apply_snapshot(app.snapshot.merged({"latest_term_report": REPORT, "term_reports": [REPORT]}, true))
	await h.frames(2)
	t.truth(_overlays().size() == 1 and _overlays()[0] is TermReport, "a new term report opens its screen")
	var text := _texts(_overlays()[0])
	var stamp: Node = _overlays()[0].find_child("GradeStamp", true, false)
	t.truth(stamp != null and (String(stamp.get("grade")) == "B" if stamp.get("grade") != null else (stamp as Label).text == "B"), "the grade")
	t.truth(text.contains("A government that held its ground"), "the headline")
	for reason in REPORT["reasons"]:
		t.truth(text.contains(reason), "reason: %s" % reason)
	t.truth(app._clock_held(), "the clock holds over it")
	(_overlays()[0].find_child("ContinueButton", true, false) as Button).pressed.emit()
	await h.frames(2)
	app.apply_snapshot(app.snapshot)
	await h.frames(2)
	t.truth(_overlays().is_empty(), "the same report is not shown twice")

	# The epilogue: shown until acknowledged, then never again.
	var acknowledged := [false]
	app.apply_snapshot(app.snapshot.merged({"epilogue": EPILOGUE, "epilogue_seen": false}, true))
	await h.frames(2)
	t.truth(_overlays().size() == 1 and _overlays()[0] is EpilogueScreen, "reaching 2050 opens the epilogue")
	text = _texts(_overlays()[0])
	t.truth(text.to_upper().contains("THE LONG REPUBLIC") and text.contains("Ardenia came through."), "its title and summary")
	t.truth(text.contains("B  C  A"), "every term's grade in a row")
	t.truth(text.contains("2") and text.to_upper().contains("ELECTIONS WON"), "the record")
	(_overlays()[0].find_child("ContinueButton", true, false) as Button).pressed.emit()
	await h.frames(2)
	t.truth(bool(app.snapshot.get("epilogue_seen", false)) or bool(root.get_node("NativeGame").snapshot().get("epilogue_seen", false)) or _overlays().is_empty(),
		"closing it is the acknowledgement")
	app.apply_snapshot(app.snapshot.merged({"epilogue": EPILOGUE, "epilogue_seen": true}, true))
	await h.frames(2)
	t.truth(_overlays().is_empty(), "an acknowledged epilogue stays closed, and play continues")

	# U10 (and L11's shape): the epilogue says what became of Vasca and
	# Vetrenka, one line each, in the catalogue's words. It never invents one.
	# The longest catalogue line stands in for an outcome: prose is set in the
	# serif, where a row of 60 capital Ws is wider than any real sentence (ruled change).
	var longest := ""
	for written: String in EpilogueScreen.catalogue_lines().values():
		longest = written if written.length() > longest.length() else longest
	t.truth(longest.length() >= 45, "sanity: the catalogue's longest line is a long one (%s)" % longest)
	var lines := {"epilogue_vasca_exiled": "Vasca went into exile.", "epilogue_vetrenka_settled": "Vetrenka came back.",
		"epilogue_vasca_dead": "Vasca died.", "epilogue_vetrenka_retaken": longest}
	t.equal(EpilogueScreen.arc_lines(EPILOGUE, lines), ["Vasca went into exile.", "Vetrenka came back."], "one line per arc, in the epilogue's order")
	t.equal(EpilogueScreen.arc_lines(EPILOGUE, {"epilogue_vetrenka_settled": "Vetrenka came back."}), ["Vetrenka came back."], "an arc with no line is left out")
	t.equal(EpilogueScreen.arc_lines(EPILOGUE.merged({"arcs": {}}, true), lines), [], "no arcs, no lines")
	var l11: Dictionary = EPILOGUE.merged({"arcs": {"vasca": {"status": "dead", "line_id": "epilogue_vasca_dead"},
		"vetrenka": {"status": "retaken", "line_id": "epilogue_vetrenka_retaken"}}}, true)
	t.equal(EpilogueScreen.arc_lines(l11, lines), ["Vasca died.", longest], "L11's arcs carry their own line id")
	t.equal(EpilogueScreen.arc_status("exiled"), "exiled", "an arc's status as a plain word")
	t.equal(EpilogueScreen.arc_status({"status": "dead", "line_id": "epilogue_vasca_dead"}), "dead", "or inside L11's entry")
	t.equal(EpilogueScreen.plain_arcs(l11)["arcs"], {"vasca": "dead", "vetrenka": "retaken"}, "the scene still gets each arc as its plain status")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		var told: EpilogueScreen = EpilogueScreen.open(app, l11, lines)
		await h.frames(4)
		var window := Rect2(Vector2.ZERO, Vector2(root.size))
		var shown: Array = told.find_children("ArcLine*", "Label", true, false)
		t.equal(shown.map(func(l: Label) -> String: return l.text), ["Vasca died.", longest], "%d: the screen names both outcomes" % size.y)
		for label: Label in shown:
			t.truth(label.get_line_count() == 1 and window.encloses(label.get_global_rect()), "%d: each on one line inside the window (%s)" % [size.y, label.get_global_rect()])
		t.truth(window.encloses((told.find_child("ContinueButton", true, false) as Control).get_global_rect()), "%d: and Continue is still on screen" % size.y)
		told.queue_free()
		await h.frames(2)
	var silent: EpilogueScreen = EpilogueScreen.open(app, EPILOGUE, {"epilogue_other_thing": "Not this campaign's."})
	await h.frames(2)
	t.equal(silent.find_children("ArcLine*", "Label", true, false).size(), 0, "with no line for an outcome the screen says nothing about it")
	silent.queue_free()
	await h.frames(2)

	# The record: the engine's keys and the catalogue's section words.
	var words := {"promise_kept": "Kept: {title}, {year}.", "promise_broken": "Broken: {title}, {year}.",
		"course_heading": "Where the country went", "leaders_heading": "The people you dealt with most",
		"leader_row": "{name}: {dealings} dealings with you.", "leader_row_one": "{name}: one dealing with you.",
		"leader_last": "Last: {label}, {year}.", "party_seats": "{party}: from {seats_start} seats to {seats_end}.",
		"party_won": "Gained seats at the last election.", "party_lost": "Lost seats at the last election.",
		"party_held": "Held its seats at the last election.", "party_no_election": "No election was held.",
		"party_government": "In government at the end.", "party_opposition": "In opposition at the end."}
	var full: Dictionary = l11.merged({
		"promises": {"kept": {"title": "Minimum Wage Act", "kind": "law", "year": 1995, "verdict": "kept"},
			"broken": {"title": "W".repeat(55), "kind": "promise", "year": 1999, "verdict": "broken"}},
		"course": [{"id": "market_state", "name": "Market or state", "p": 66.0, "lean": 32, "pole": "state", "reading": "32 toward state"}],
		"leaders": [{"id": "l1", "bloc_id": "sd_works", "name": "Zora Kalinek", "stance": "x", "dealings": 3, "last": {"kind": "kept", "label": "You kept a promise to them", "year": 1998}},
			{"id": "l2", "bloc_id": "nc_line", "name": "Lukas Kasza", "stance": "x", "dealings": 1, "last": null}],
		"party": {"name": "Liberal Democrats", "seats_start": 130, "seats_end": 142, "in_government": true, "last_result": "won"}}, true)
	var sections: Array = EpilogueScreen.record(full, words, {"market_state": {"name": "Market or state"}})
	var by_name := {}
	for s: Dictionary in sections:
		by_name[s["name"]] = s
	t.equal(by_name["Promises"]["lines"][0], "Kept: Minimum Wage Act, 1995.", "the kept promise, in the catalogue's words")
	t.truth(String(by_name["Promises"]["lines"][1]).length() <= 60 and String(by_name["Promises"]["lines"][1]).contains("\u2026"), "a long title is cut, the line stays within 60 (%s)" % by_name["Promises"]["lines"][1])
	t.equal(by_name["Party"]["lines"], ["Liberal Democrats: from 130 seats to 142.", "Gained seats at the last election.", "In government at the end."], "the party's fate in three lines")
	t.equal(by_name["Course"]["lines"], ["Market or state: 32 toward state"], "the course, bearing by bearing")
	t.equal(by_name["Leaders"]["lines"], ["Zora Kalinek: 3 dealings with you.", "Last: You kept a promise to them, 1998.", "Lukas Kasza: one dealing with you."], "the people dealt with most, one dealing in the singular")
	var none: Dictionary = full.merged({"party": (full["party"] as Dictionary).merged({"last_result": "none", "in_government": false}, true)}, true)
	t.equal((EpilogueScreen.record(none, words, {}).filter(func(s: Dictionary) -> bool: return s["name"] == "Party")[0] as Dictionary)["lines"],
		["Liberal Democrats: from 130 seats to 142.", "No election was held.", "In opposition at the end."], "no election, and out of government")
	t.equal(EpilogueScreen.record(full, {}, {}), [], "without the words, no section: nothing is invented")
	t.equal(EpilogueScreen.record(EPILOGUE, words, {}), [], "an old epilogue without L11's keys shows no record")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(2)
		var ending: EpilogueScreen = EpilogueScreen.open(app, full, lines, words)
		await h.frames(4)
		var window := Rect2(Vector2.ZERO, Vector2(root.size))
		var box: Control = ending.find_child("EndingRecord", true, false)
		t.truth(box != null and box is ScrollContainer, "%d: the record sits in its own scrolling box" % size.y)
		t.equal(box.size.y, EpilogueScreen.RECORD_HEIGHT if size.y <= 800 else EpilogueScreen.RECORD_HEIGHT_WIDE, "%d: at its fixed height" % size.y)
		for part in ["RecordPromises", "RecordParty", "RecordCourse", "RecordLeaders"]:
			t.truth(box.find_child(part, true, false) != null, "%d: with %s" % [size.y, part])
		t.truth(window.encloses((ending.find_child("ContinueButton", true, false) as Control).get_global_rect()), "%d: Continue is still on screen (%s)" % [size.y, (ending.find_child("ContinueButton", true, false) as Control).get_global_rect()])
		ending.queue_free()
		await h.frames(2)

	# A verdict that falls due under a moment opens when it ends, not a day later.
	var held := Held.new()
	app._stage.show_moment(held)
	await h.frames(2)
	app.apply_snapshot(app.snapshot.merged({"latest_term_report": REPORT.merged({"turn": 96}, true), "term_reports": [REPORT]}, true))
	await h.frames(2)
	t.truth(not _overlays().any(func(n: Node) -> bool: return n is TermReport), "a verdict waits behind a moment")
	held.finished.emit()
	await h.frames(4)
	t.truth(_overlays().any(func(n: Node) -> bool: return n is TermReport), "and opens when the moment ends")
	h.finish()
	quit(t.finish())
