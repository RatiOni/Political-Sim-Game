class_name EpilogueScreen
extends Overlay

## March 2005, after the third general election: what became of the republic. The scene across the top, then
## the title, the summary, every term's grade in a row and the record. Play
## continues afterwards; closing the screen is the acknowledgement.

const SCENE_SCRIPT := "res://scripts/ui/ascii/epilogue_scene.gd"
const SCENE_SIZE := Vector2(640, 288)
const WIDTH := 760.0
## L11's record (promises, course, leaders, the party) scrolls inside a box of
## fixed height, so the screen never grows with it and Continue stays put.
const RECORD_HEIGHT := 130.0  # serif prose is taller: 20 px given back so Continue stays on screen at 720
const RECORD_HEIGHT_WIDE := 230.0
## A promise's title is cut here, so its line fits 60 characters.
const TITLE_CHARS := 40


## `lines` are the epilogue lines by id; left empty, the catalogue's.
## `words` are its section lines (epilogue.json "sections"); left empty, the catalogue's.
static func open(host: Node, epilogue: Dictionary, lines: Dictionary = {}, words: Dictionary = {}) -> EpilogueScreen:
	var screen := EpilogueScreen.new()
	screen.set_title("EPILOGUE / %s" % str(epilogue.get("year", 2005)))
	screen.body.custom_minimum_size.x = WIDTH
	if ResourceLoader.exists(SCENE_SCRIPT):
		var scene: Control = load(SCENE_SCRIPT).new()
		scene.name = "EpilogueScene"
		scene.custom_minimum_size = SCENE_SIZE
		scene.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		scene.call("set_epilogue", plain_arcs(epilogue))
		screen.body.add_child(scene)
	screen.body.add_child(EndingParts.label(String(epilogue.get("title", "")).to_upper(), &"Title"))
	screen.body.add_child(EndingParts.label(String(epilogue.get("summary", "")), &"", true))
	# U10: what became of the long stories, one line each, kept together.
	var told := arc_lines(epilogue, lines if not lines.is_empty() else catalogue_lines())
	if not told.is_empty():
		var block := VBoxContainer.new()
		block.name = "ArcLines"
		block.add_theme_constant_override("separation", 2)
		for i in told.size():
			var line := EndingParts.label(told[i], &"", true)
			line.name = "ArcLine%d" % i
			block.add_child(line)
		screen.body.add_child(block)
	# L11: what the player kept and broke, where the country went, the people
	# dealt with most, the party's fate. A section shows only when both its data
	# and its words are there: nothing is invented.
	var sections := record(epilogue, words if not words.is_empty() else catalogue_sections(), PlanCourseView.bearing_names())
	if not sections.is_empty():
		var view_h := host.get_viewport().get_visible_rect().size.y if host.is_inside_tree() else 1080.0
		screen.body.add_child(_record_box(sections, RECORD_HEIGHT if view_h <= 800.0 else RECORD_HEIGHT_WIDE))
	var grades: Array = epilogue.get("grades", [])
	if not grades.is_empty():
		screen.body.add_child(EndingParts.label("TERMS   %s" % "  ".join(PackedStringArray(grades)), &"Section"))
	var stats: Dictionary = epilogue.get("stats", {})
	screen.body.add_child(EndingParts.label("TERMS %d   ·   IN GOVERNMENT %d   ·   ELECTIONS WON %d   ·   AVERAGE %.0f%%" % [
		int(stats.get("terms", 0)), int(stats.get("terms_governing", 0)), int(stats.get("elections_won", 0)),
		float(stats.get("average_score", 0.0)) * 100.0], &"Muted"))
	var row := EndingParts.continue_row(screen.close)
	if host.has_meta("replay"):  # the replay's button (ui/stage/features/replay.gd)
		host.get_meta("replay").offer(row, screen, epilogue)
	screen.body.add_child(row)
	host.add_child(screen)
	screen.find_child("ContinueButton", true, false).grab_focus.call_deferred()
	return screen


## An arc's status: a plain word today, {status, line_id} with L11.
static func arc_status(entry: Variant) -> String:
	return String((entry as Dictionary).get("status", "")) if entry is Dictionary else String(entry)


## One line per arc, in the epilogue's own order, from the catalogue's lines
## (keyed epilogue_<arc>_<status>, or the arc's own line_id). An arc with no
## line is left out: the epilogue never invents one.
static func arc_lines(epilogue: Dictionary, lines: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var arcs: Dictionary = epilogue.get("arcs", {})
	for arc: String in arcs:
		var entry: Variant = arcs[arc]
		var line_id := "epilogue_%s_%s" % [arc, arc_status(entry)]
		if entry is Dictionary and String((entry as Dictionary).get("line_id", "")) != "":
			line_id = String(entry["line_id"])
		var line := String(lines.get(line_id, ""))
		if line != "":
			out.append(line)
	return out


## The record's sections, each {name, column (0 left, 1 right), heading, lines},
## from the epilogue keys and the catalogue's section words.
static func record(epilogue: Dictionary, words: Dictionary, bearings: Dictionary) -> Array:
	var out: Array = []
	var promises: Dictionary = epilogue.get("promises", {})
	var said: Array[String] = []
	for key in ["kept", "broken"]:
		var p: Variant = promises.get(key)
		var pattern := String(words.get("promise_" + key, ""))
		if p is Dictionary and pattern != "":
			said.append(pattern.format({"title": _cut(String(p.get("title", "")), TITLE_CHARS), "year": str(p.get("year", ""))}))
	if not said.is_empty():
		out.append({"name": "Promises", "column": 0, "heading": "", "lines": said})
	var party: Variant = epilogue.get("party")
	if party is Dictionary and String(words.get("party_seats", "")) != "":
		var fate: Array[String] = [String(words["party_seats"]).format({"party": String(party.get("name", "")),
			"seats_start": str(party.get("seats_start", 0)), "seats_end": str(party.get("seats_end", 0))})]
		var result := String(party.get("last_result", "none"))
		var result_key := "party_no_election" if result == "none" else "party_" + result
		if String(words.get(result_key, "")) != "":
			fate.append(String(words[result_key]))
		var side_key := "party_government" if bool(party.get("in_government", false)) else "party_opposition"
		if String(words.get(side_key, "")) != "":
			fate.append(String(words[side_key]))
		out.append({"name": "Party", "column": 0, "heading": "", "lines": fate})
	var course: Array = epilogue.get("course", [])
	if not course.is_empty() and String(words.get("course_heading", "")) != "":
		var rows: Array[String] = []
		for b: Dictionary in course:
			var name := String(bearings.get(String(b.get("id", "")), {}).get("name", b.get("name", b.get("id", ""))))
			rows.append("%s: %s" % [name, String(b.get("reading", ""))])
		out.append({"name": "Course", "column": 1, "heading": String(words["course_heading"]), "lines": rows})
	var leaders: Array = epilogue.get("leaders", [])
	if not leaders.is_empty() and String(words.get("leaders_heading", "")) != "" and String(words.get("leader_row", "")) != "":
		var rows: Array[String] = []
		for l: Dictionary in leaders.slice(0, 3):
			var dealings := int(l.get("dealings", 0))
			var pattern := String(words.get("leader_row_one", words["leader_row"])) if dealings == 1 else String(words["leader_row"])
			rows.append(pattern.format({"name": String(l.get("name", "")), "dealings": str(dealings)}))
			var last: Variant = l.get("last")
			if last is Dictionary and String(words.get("leader_last", "")) != "":
				rows.append(String(words["leader_last"]).format({"label": String(last.get("label", "")), "year": str(last.get("year", ""))}))
		out.append({"name": "Leaders", "column": 1, "heading": String(words["leaders_heading"]), "lines": rows})
	return out


static func _record_box(sections: Array, height: float) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "EndingRecord"
	scroll.custom_minimum_size = Vector2(0, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	scroll.add_child(columns)
	var sides: Array[VBoxContainer] = []
	for i in 2:
		var side := VBoxContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 2)
		columns.add_child(side)
		sides.append(side)
	for s: Dictionary in sections:
		var side := sides[int(s["column"])]
		var block := VBoxContainer.new()
		block.name = "Record" + String(s["name"])
		block.add_theme_constant_override("separation", 0)
		if String(s["heading"]) != "":
			block.add_child(EndingParts.label(String(s["heading"]), &"Section"))
		for line: String in s["lines"]:
			block.add_child(EndingParts.label(line, &"", true))
		side.add_child(block)
	return scroll


static func _cut(text: String, chars: int) -> String:
	return text if text.length() <= chars else text.substr(0, chars - 1) + "…"


## The section words from catalogs/epilogue.json ("sections").
static func catalogue_sections() -> Dictionary:
	var content := ContentRepository.load_all()
	if content.has("error"):
		return {}
	return content.get("catalogs", {}).get("epilogue", {}).get("sections", {})


## The lines from catalogs/epilogue.json; none while it is absent.
static func catalogue_lines() -> Dictionary:
	var content := ContentRepository.load_all()
	if content.has("error"):
		return {}
	return content.get("catalogs", {}).get("epilogue", {}).get("lines", {})


## The epilogue with each arc as its plain status, as the scene reads it.
static func plain_arcs(epilogue: Dictionary) -> Dictionary:
	var arcs := {}
	for arc: String in epilogue.get("arcs", {}):
		arcs[arc] = arc_status(epilogue["arcs"][arc])
	var out := epilogue.duplicate()
	out["arcs"] = arcs
	return out
