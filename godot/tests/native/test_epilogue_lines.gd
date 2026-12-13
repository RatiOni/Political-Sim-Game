extends SceneTree

## The epilogue names how each arc ended (L11 spec 230e6316): one line per status
## the arcs can store, "unresolved" included, each a sentence of 60 characters
## or fewer.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const LONGEST := 60
## Section patterns (W8, L11 spec) and the longest value each field takes.
const LONGEST_FIELD := {"title": 40, "year": 4, "name": 16, "dealings": 2, "label": 30,
	"party": 22, "seats_start": 3, "seats_end": 3}
const SECTIONS := {"promise_kept": ["title", "year"], "promise_broken": ["title", "year"], "course_heading": [],
	"leaders_heading": [], "leader_row": ["name", "dealings"], "leader_row_one": ["name"], "leader_last": ["label", "year"],
	"party_seats": ["party", "seats_start", "seats_end"], "party_won": [], "party_lost": [], "party_held": [],
	"party_no_election": [], "party_government": [], "party_opposition": []}
const STATUSES := {"vasca": ["captured", "dead", "exiled", "isolated", "unresolved"],
	"vetrenka": ["settled", "talks_failed", "retaken", "routed", "partitioned", "partitioned_contested", "unresolved"]}


static func _missing(lines: Dictionary) -> Array:
	var out := []
	for arc in STATUSES:
		for status in STATUSES[arc]:
			var line := String(lines.get("epilogue_%s_%s" % [arc, status], ""))
			if line.is_empty() or line.length() > LONGEST or not line.ends_with("."):
				out.append("%s_%s" % [arc, status])
	return out


static func _bad_sections(sections: Dictionary) -> Array:
	var out := []
	var token := RegEx.create_from_string("[{]([a-z_]+)[}]")
	for key in SECTIONS:
		var line := String(sections.get(key, ""))
		var fields := token.search_all(line).map(func(m: RegExMatch) -> String: return m.get_string(1))
		var filled := line
		for field in fields:
			filled = filled.replace("{%s}" % field, "x".repeat(int(LONGEST_FIELD.get(field, 99))))
		if line.is_empty() or filled.length() > LONGEST or fields != SECTIONS[key]:
			out.append(key)
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var lines: Dictionary = ContentRepository.load_all()["catalogs"].get("epilogue", {}).get("lines", {})
	t.equal(_missing(lines), [], "every arc end has a line")
	t.equal(lines.size(), 12, "and no stray lines")
	t.truth(SecuritySim.TERMINAL.all(func(s: String) -> bool: return STATUSES["vetrenka"].has(s)), "every Vetrenka end the security code stores is listed")
	t.equal(_missing({"epilogue_vasca_dead": "x".repeat(LONGEST + 1)}).size(), 12, "a long or missing line is caught")
	var sections: Dictionary = ContentRepository.load_all()["catalogs"].get("epilogue", {}).get("sections", {})
	t.equal(_bad_sections(sections), [], "every ending section has its pattern, its fields, and fits filled")
	t.equal(_bad_sections({"promise_kept": "Kept: {title} in {month}."}).size(), SECTIONS.size(), "a wrong field or missing section is caught")
	quit(t.finish())
