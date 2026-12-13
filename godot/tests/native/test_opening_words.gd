extends SceneTree

## Day one's bottom band is never empty frames (visual polish item 9): an
## opening report in the monthly report's three rows, opening wire lines and
## world-strip lines, true on 1 March 1993 in either role.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ROW := 40
const LINE := 64
## Words that would make a line true for only one role, or restate a figure.
const UNTRUE := ["your government", "you govern", "in opposition", "%"]


static func _bad(catalog: Dictionary, regions: Array) -> Array:
	var out := []
	var report: Dictionary = catalog.get("report", {})
	for key in ["changed", "because"]:
		if String(report.get(key, "")).is_empty() or String(report[key]).length() > ROW:
			out.append("report.%s" % key)
	if not regions.has(String(report.get("look_at_region", ""))):
		out.append("report.look_at_region")
	for section in ["wire", "world"]:
		var lines: Array = catalog.get(section, [])
		if lines.size() < 2:
			out.append("%s: too few" % section)
		for line in lines:
			if String(line).length() > LINE or UNTRUE.any(func(w: String) -> bool: return String(line).containsn(w)):
				out.append("%s: %s" % [section, line])
	return out


## Lorvaury's Ardenia is low country (round 11): no line puts anyone in hills.
const RELIEF := "(?i)\\b(highlands?|uplands?|mountains?|hills?|foothills?|valleys?)\\b"


static func _relief(catalog: Dictionary) -> Array:
	var re := RegEx.create_from_string(RELIEF)
	var out := []
	for section in ["wire", "world"]:
		for line in catalog.get(section, []):
			if re.search(String(line)) != null:
				out.append(String(line))
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var regions: Array = content["catalogs"]["regions_and_programs"]["region_profiles"].keys()
	t.equal(_bad(content["catalogs"].get("opening", {}), regions), [], "the opening report, wire and world lines are there, fit and hold in either role")
	t.equal(_bad({"report": {"changed": "x", "because": "y", "look_at_region": "atlantis"}, "wire": ["Your government falls."]}, regions),
		["report.look_at_region", "wire: too few", "wire: Your government falls.", "world: too few"], "a bad region, a one-role line or a thin list is caught")
	t.equal(_relief(content["catalogs"].get("opening", {})), [], "no opening line puts Vasca's men in hills or highlands")
	t.equal(_relief({"wire": ["Loyalists hold the Anera highlands."], "world": []}), ["Loyalists hold the Anera highlands."], "and the check finds one")
	quit(t.finish())
